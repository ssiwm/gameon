"""Kość żuchwy Ślepca (`jaw`, dziecko Head; raport Slepiec-AAA D3, wariant C autora, 1.7.1051). Rusza nią blind_motion.gd.

    python -X utf8 prototype/tools/rig_jaw.py [WEJŚCIE.glb WYJŚCIE.glb]     (z korzenia repo; domyślnie prototype/art/enemy3d/slepiec.glb w miejscu)

Ostatni krok przed importem: rig_secondary.py → bake_enemy_ao.py --only=slepiec → rig_jaw.py → import → tex_vram.py → import.
Łata GLB wprost, bez Blendera: siatka, normalne, UV i tekstury zostają co do bajta, zmieniają się tylko wagi, lista kości i pozy wiązania.
Auto-rig dał żuchwie wagi szyi, dlatego przy każdym pochyleniu głowy odstawała od czaszki. Granice (piksele rzutu z boku, `side`) wyznaczone
ręcznie na modelu z Meshy; pas między pewną żuchwą a pewną głową i szyją wypełnia rozkład harmoniczny. Inny model wymaga nowych granic.
"""
import json
import os
import struct
import sys

import numpy as np

GAME = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "enemy3d", "slepiec.glb")
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}
PX = 0.2766 * 1.15 / 700                       # m modelu na piksel rzutu, którego środek (350, 350) to punkt (0,0024; 1,6617)
HINGE = (395, 472)                             # zawias żuchwy w rzucie
LIPS = ([400, 415, 430, 460, 500, 540, 585], [458, 465, 479, 509, 544, 564, 583])     # środek szpary ust
SPREAD = 1500                                  # przebiegi rozkładu harmonicznego


def read(path):
    d = open(path, "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    return json.loads(d[20:20 + n]), d[28 + n:]


def accessor(j, b, i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    t = np.dtype(TYPES[a["componentType"]])
    c = WIDTH[a["type"]]
    at = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = v.get("byteStride", 0) or t.itemsize * c
    raw = np.frombuffer(b[at:at + stride * (a["count"] - 1) + t.itemsize * c], np.uint8)
    idx = np.arange(a["count"])[:, None] * stride + np.arange(t.itemsize * c)[None]
    return raw[idx].copy().view(t).reshape(a["count"], c)


def jaw_weights(P, tris):
    """Waga żuchwy każdego wierzchołka (0–1)."""
    u, v = side(P)
    same = np.unique(np.round(P * 2e4).astype(int), axis=0, return_inverse=True)[1].ravel()      # szwy UV: jedno miejsce, jedna waga
    n = same.max() + 1
    line = np.interp(u, *LIPS)
    far = (u < 368) | (v < 440) | (v > 760)
    skull = (v < line - 1) & (u > 415) | (v < 458)
    neck = (u < 412) & (v > 625) | (u < 385) & (v > 540)
    fixed = np.full(n, np.nan)
    fixed[same[(u > 422) & (v > line + 1) & (v < 712)]] = 1.0
    fixed[same[skull | neck | far]] = 0.0
    e = np.unique(np.sort(same[np.vstack([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])], 1), axis=0)
    e = e[e[:, 0] != e[:, 1]]
    deg = np.maximum(np.bincount(e.ravel(), minlength=n), 1)
    free = np.isnan(fixed)
    w = np.where(free, 0.5, fixed)
    for _ in range(SPREAD):
        near = np.bincount(e[:, 0], w[e[:, 1]], n) + np.bincount(e[:, 1], w[e[:, 0]], n)
        w = np.where(free, near / deg, w)
    w = w[same]
    w[w < 0.02] = 0.0
    return w


def side(P):
    return (P[:, 0] - 0.0024) / PX + 350, 350 - (P[:, 1] - 1.6617) / PX


def main(src, dst):
    j, b = read(src)
    skin = j["skins"][0]
    names = [j["nodes"][x]["name"] for x in skin["joints"]]
    if "jaw" in names:
        sys.exit("rig_jaw: %s ma już kość żuchwy" % src)
    head = names.index("mixamorig:Head")
    prim = j["meshes"][0]["primitives"][0]
    at = prim["attributes"]
    P = accessor(j, b, at["POSITION"])
    w = jaw_weights(P, accessor(j, b, prim["indices"]).reshape(-1, 3).astype(int))
    joints = accessor(j, b, at["JOINTS_0"]).astype(int)
    weights = accessor(j, b, at["WEIGHTS_0"]).astype(float)
    if weights.max() > 1.5:
        weights /= weights.max()
    # żuchwa wchodzi na miejsce najsłabszej kości, reszta dzieli się pozostałą wagą
    for i in np.nonzero(w)[0]:
        k = int(np.argmin(weights[i]))
        weights[i, k] = 0.0
        joints[i, k] = len(names)
        rest = weights[i].sum()
        weights[i] *= (1.0 - w[i]) / rest if rest > 1e-6 else 0.0
        weights[i, k] = w[i]
    bind = accessor(j, b, skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    head_rest = np.linalg.inv(bind[head].astype(float))
    jaw_rest = head_rest.copy()
    jaw_rest[:3, 3] = [(HINGE[0] - 350) * PX + 0.0024, 1.6617 - (HINGE[1] - 350) * PX, 0.0]
    bind = np.vstack([bind, np.linalg.inv(jaw_rest)[None]]).astype(np.float32)
    j["nodes"].append({"name": "jaw", "translation": (np.linalg.inv(head_rest) @ jaw_rest)[:3, 3].tolist()})
    j["nodes"][skin["joints"][head]].setdefault("children", []).append(len(j["nodes"]) - 1)
    skin["joints"].append(len(j["nodes"]) - 1)

    fresh = {at["JOINTS_0"]: (joints.astype(np.uint8), "VEC4", 5121, 34962),
             at["WEIGHTS_0"]: ((weights / weights.sum(1, keepdims=True)).astype(np.float32), "VEC4", 5126, 34962),
             skin["inverseBindMatrices"]: (bind.transpose(0, 2, 1).reshape(-1, 16), "MAT4", 5126, None)}
    old = {j["accessors"][i]["bufferView"] for i in fresh}
    if any(a["bufferView"] in old for i, a in enumerate(j["accessors"]) if i not in fresh):
        sys.exit("rig_jaw: wagi dzielą bufor z innymi danymi")
    data = {}                                  # numer bufora → nowe bajty; reszta przepisana bez zmian
    for i, (arr, kind, comp, target) in fresh.items():
        view = j["accessors"][i]["bufferView"]
        j["accessors"][i] = {"bufferView": view, "componentType": comp, "count": len(arr), "type": kind}
        j["bufferViews"][view] = {"buffer": 0, **({"target": target} if target else {})}
        data[view] = arr.tobytes()
    out = bytearray()
    for i, v in enumerate(j["bufferViews"]):
        raw = data.get(i)
        if raw is None:
            raw = b[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]
        out += b"\0" * (-len(out) % 4)
        v["byteOffset"], v["byteLength"] = len(out), len(raw)
        out += raw
    out += b"\0" * (-len(out) % 4)
    j["buffers"][0]["byteLength"] = len(out)
    js = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode()
    js += b" " * (-len(js) % 4)
    with open(dst, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(out)) + struct.pack("<I4s", len(js), b"JSON") + js)
        f.write(struct.pack("<I4s", len(out), b"BIN\0") + out)
    print("rig_jaw: %d wierzchołków żuchwy, %d w przejściu, %d kości" % ((w > 0.5).sum(), ((w > 0.02) & (w < 0.98)).sum(), len(names) + 1))


if __name__ == "__main__":
    files = sys.argv[1:3] if len(sys.argv) > 2 else [GAME, GAME]
    main(*files)
