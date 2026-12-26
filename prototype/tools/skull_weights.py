"""Czaszka i żuchwa w całości na kości głowy (raport Zerca-AAA, Etap 4). Auto-rig Meshy dał pyskowi Żercy średnio 0,30 wagi `Head`, a resztę rozłożył na
barki i szyję: czaszka zmieniała kształt przy każdym ruchu łap, a oczy, które idą sztywno z kością głowy, wychodziły z oczodołów. Tu czaszka dostaje samą
kość głowy, a szyja płynne przejście (wagi harmoniczne po krawędziach siatki). Bryła, UV i tekstury zostają. Można uruchamiać wiele razy (drugi raz nic
nie zmienia). Po zmianie cykl importu: `--import`, `python tools/tex_vram.py`, `--import`.

    python tools/skull_weights.py [zerca] [--check]
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np

ART = Path(__file__).resolve().parent.parent / "art" / "enemy3d"
## `cut`: prosta kark–gardło w przekroju bocznym (m modelu, x — przód, y — góra); `band`: pas przejścia po obu jej stronach; `snout`: od tego x (i powyżej
## tego y) wszystko jest już pyskiem, także żuchwa zwisająca przed mostkiem
CUT = {"zerca": {"cut": ((0.02, 1.66), (0.19, 1.50)), "band": (-0.07, 0.06), "snout": (0.24, 1.30)}}
DTYPE = {5126: "<f4", 5123: "<u2", 5121: "u1", 5125: "<u4"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def load(path):
    raw = bytearray(path.read_bytes())
    size = struct.unpack("<I", raw[12:16])[0]
    return raw, json.loads(raw[20:20 + size]), 28 + size


def view(raw, doc, base, index):
    acc = doc["accessors"][index]
    buf = doc["bufferViews"][acc["bufferView"]]
    wide = WIDE[acc["type"]]
    kind = np.dtype(DTYPE[acc["componentType"]])
    assert buf.get("byteStride", kind.itemsize * wide) == kind.itemsize * wide, "przeplatane dane"
    at = base + buf.get("byteOffset", 0) + acc.get("byteOffset", 0)
    return np.frombuffer(raw, kind, acc["count"] * wide, at).reshape(-1, wide)


def share(points, faces, spec):
    """Waga głowy 0..1 dla każdego wierzchołka: 1 w czaszce, 0 w tułowiu, między nimi harmoniczna."""
    (x0, y0), (x1, y1) = spec["cut"]
    along = np.array([x1 - x0, y1 - y0]) / np.hypot(x1 - x0, y1 - y0)
    ahead = (points[:, 0] - x0) * -along[1] + (points[:, 1] - y0) * along[0]
    snout = (points[:, 0] > spec["snout"][0]) & (points[:, 1] > spec["snout"][1])
    skull = (ahead > spec["band"][1]) & (points[:, 1] > spec["snout"][1]) | snout
    free = ~skull & (ahead > spec["band"][0]) & (points[:, 1] > spec["snout"][1])
    _, weld = np.unique(np.round(points, 5), axis=0, return_inverse=True)      # szwy UV: te same punkty liczą się razem
    weld = weld.reshape(-1)
    edges = np.unique(np.sort(np.concatenate([weld[faces[:, [0, 1]]], weld[faces[:, [1, 2]]], weld[faces[:, [2, 0]]]]), axis=1), axis=0)
    count = weld.max() + 1
    value = np.zeros(count)
    value[weld[skull]] = 1.0
    moves = np.zeros(count, bool)
    moves[weld[free]] = True
    degree = np.maximum(np.bincount(edges.ravel(), minlength=count), 1)
    for _ in range(4000):
        total = np.bincount(edges[:, 0], value[edges[:, 1]], count) + np.bincount(edges[:, 1], value[edges[:, 0]], count)
        new = np.where(moves, total / degree, value)
        if np.abs(new - value).max() < 1e-6:
            break
        value = new
    return value[weld], skull


def run(kind, check):
    path = ART / (kind + ".glb")
    raw, doc, base = load(path)
    prim = doc["meshes"][0]["primitives"][0]
    points = view(raw, doc, base, prim["attributes"]["POSITION"]).astype(float)
    joints = view(raw, doc, base, prim["attributes"]["JOINTS_0"])
    weights = view(raw, doc, base, prim["attributes"]["WEIGHTS_0"])
    faces = view(raw, doc, base, prim["indices"]).reshape(-1, 3).astype(int)
    names = [doc["nodes"][j]["name"] for j in doc["skins"][0]["joints"]]
    head = names.index("mixamorig:Head")
    part, skull = share(points, faces, CUT[kind])
    now = (weights * (joints == head)).sum(1) / weights.sum(1)
    if check:
        ok = bool(now[skull].min() > 0.999)
        print("%s: waga głowy na czaszce od %.3f (%d wierzchołków) %s" % (kind, now[skull].min(), skull.sum(), "OK" if ok else "BŁĄD"))
        return ok
    if now[skull].min() > 0.999:
        print(kind, "— czaszka już na kości głowy, bez zmian")
        return True
    full = np.zeros((len(points), len(names)))
    for k in range(4):
        np.add.at(full, (np.arange(len(points)), joints[:, k]), weights[:, k])
    full /= full.sum(1, keepdims=True)
    touched = part > 1e-4
    row = full[touched] * (1.0 - part[touched, None])
    row[:, head] += part[touched]
    order = np.argsort(-row, axis=1)[:, :4]
    best = np.take_along_axis(row, order, 1)
    best /= best.sum(1, keepdims=True)
    joints_new, weights_new = joints.copy(), weights.copy()
    joints_new[touched] = np.where(best > 0.0, order, 0)
    weights_new[touched] = best
    for name, data in (("JOINTS_0", joints_new), ("WEIGHTS_0", weights_new)):
        acc = doc["accessors"][prim["attributes"][name]]
        at = base + doc["bufferViews"][acc["bufferView"]].get("byteOffset", 0) + acc.get("byteOffset", 0)
        blob = data.tobytes()
        raw = raw[:at] + blob + raw[at + len(blob):]
    path.unlink()                                  # kopie projektu bywają twardymi dowiązaniami: nowy plik zamiast nadpisania
    path.write_bytes(raw)
    print("%s: czaszka %d wierzchołków (waga głowy była od %.2f, średnio %.2f), przejście %d" %
          (kind, skull.sum(), now[skull].min(), now[skull].mean(), int((touched & ~skull).sum())))
    return True


if __name__ == "__main__":
    kinds = [a for a in sys.argv[1:] if not a.startswith("--")] or list(CUT)
    if not all([run(k, "--check" in sys.argv) for k in kinds]):
        sys.exit(1)
