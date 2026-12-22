#!/usr/bin/env python3
"""Poprawia uproszczone drzewa lasu po decymacji (`pine_cards.py --lite`): odłamki kory w koronie i pnie bez współrzędnych tekstury.

    python prototype/tools/tree_repair.py [--check] [plik.glb …]      # bez plików: tree_pine_* i tree_spruce_* w prototype/art/items3d

Odłamek to pojedynczy trójkąt, w który zwinęła się rurka konaru. Konar jest cienki, więc jego trójkąty są wąskie: promień okręgu wpisanego
nie przekracza kilku centymetrów. Odłamek jest szeroki (do 2 m² na drzewie 20 m) i w lesie wyglądał jak brązowa kartka wisząca w koronie.
Skrypt wycina takie trójkąty wprost z bufora indeksów GLB: reszta pliku (siatka, tekstury, materiały) zostaje bez zmian. Pień ma prawdziwie
szerokie trójkąty i jest pomijany.
Pień `trunk_c` świerka stracił UV (wszystkie wierzchołki w (0, 0)), więc był gładkim słupem w jednym kolorze. Dostaje mapowanie walcowe:
u po obwodzie w lustrzanych połówkach (bez szwu na wspólnych wierzchołkach), v w tej samej skali wzdłuż pnia. Uruchom po `prep_items3d.py`.
"""
import glob
import json
import os
import struct
import sys

import numpy as np

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
MAX_R = 0.28          # jednostki modelu (drzewo ma 100): największy promień okręgu wpisanego w trójkąt konaru, ok. 5 cm na drzewie 20 m
TRUNK_U = 0.7          # szerokość kafla kory na pół obwodu (jak na pniach a i b)
COMP = {5121: "u1", 5123: "<u2", 5125: "<u4", 5126: "<f4"}


def view(j, a):
    """(dtype, przesunięcie w buforze, krok, liczba) akcesora."""
    v = j["bufferViews"][a["bufferView"]]
    n = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
    dt = np.dtype(COMP[a["componentType"]])
    return dt, v.get("byteOffset", 0) + a.get("byteOffset", 0), v.get("byteStride", dt.itemsize * n), n


def wrap(j, p, data):
    """Mapowanie walcowe pnia, jeśli UV są zwinięte w punkt. Zwraca 1, gdy było co poprawić."""
    a = j["accessors"][p["attributes"]["TEXCOORD_0"]]
    dt, off, stride, n = view(j, a)
    uv = np.ndarray((a["count"], 2), dt, bytes(data), off, (stride, dt.itemsize))
    if uv.std(0).max() > 1e-4:
        return 0
    pa = j["accessors"][p["attributes"]["POSITION"]]
    pdt, poff, pstride, _ = view(j, pa)
    pos = np.ndarray((pa["count"], 3), pdt, bytes(data), poff, (pstride, pdt.itemsize)).astype(np.float64)
    h = pos[:, 1]                                                       # oś pnia na danej wysokości: pień bywa krzywy
    bins = np.clip(((h - h.min()) / max(np.ptp(h), 1e-6) * 12).astype(int), 0, 11)
    mid = np.array([pos[bins == b][:, [0, 2]].mean(0) if (bins == b).any() else (0, 0) for b in range(12)])
    c = np.stack([np.interp(h, h.min() + (np.arange(12) + 0.5) * np.ptp(h) / 12, mid[:, k]) for k in range(2)], 1)
    d = pos[:, [0, 2]] - c
    r = float(np.median(np.linalg.norm(d, axis=1)))
    new = np.stack([np.abs(np.arctan2(d[:, 1], d[:, 0])) / np.pi * TRUNK_U, (h - h.min()) / (np.pi * r) * TRUNK_U], 1).astype(dt)
    for i in range(a["count"]):
        data[off + i * stride:off + i * stride + 2 * dt.itemsize] = new[i].tobytes()
    a["min"], a["max"] = [float(x) for x in new.min(0)], [float(x) for x in new.max(0)]
    return 1


def clean(path, check):
    raw = open(path, "rb").read()
    jl = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + jl])
    head = 20 + jl + 8
    data = bytearray(raw[head:])
    cut = kept = wrapped = 0
    for m in j["meshes"]:
        for p in m["primitives"]:
            name = j["materials"][p["material"]]["name"].lower()
            if "trunk" in name:
                wrapped += wrap(j, p, data)
                continue
            if "bark" not in name and "branch" not in name:
                continue
            a = j["accessors"][p["attributes"]["POSITION"]]
            dt, off, stride, n = view(j, a)
            pos = np.ndarray((a["count"], n), dt, bytes(data), off, (stride, dt.itemsize)).astype(np.float64)
            ia = j["accessors"][p["indices"]]
            it, ioff, _, _ = view(j, ia)
            idx = np.frombuffer(bytes(data), it, ia["count"], ioff).reshape(-1, 3)
            v = pos[idx]
            e = [np.linalg.norm(v[:, k] - v[:, (k + 1) % 3], axis=1) for k in range(3)]
            area = 0.5 * np.linalg.norm(np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]), axis=1)
            r = 2.0 * area / np.maximum(sum(e), 1e-9)
            good = r <= MAX_R
            cut += int((~good).sum())
            kept += int(good.sum())
            if not good.all():
                new = idx[good].astype(it).tobytes()
                data[ioff:ioff + len(new)] = new
                ia["count"] = int(good.sum()) * 3
                ia.pop("min", None)
                ia.pop("max", None)
    print(f"{os.path.basename(path)}: odłamków {cut}, konarów {kept}, pni bez UV {wrapped}")
    if cut + wrapped and not check:
        js = json.dumps(j, separators=(",", ":"), ensure_ascii=False).encode()
        js += b" " * (-len(js) % 4)
        body = struct.pack("<II", len(js), 0x4E4F534A) + js + struct.pack("<II", len(data), 0x004E4942) + bytes(data)
        with open(path, "wb") as f:
            f.write(struct.pack("<III", 0x46546C67, 2, 12 + len(body)) + body)
    return cut + wrapped


if __name__ == "__main__":
    files = [a for a in sys.argv[1:] if not a.startswith("--")] or sorted(
        glob.glob(os.path.join(ROOT, "prototype", "art", "items3d", "tree_pine_?.glb")) + glob.glob(os.path.join(ROOT, "prototype", "art", "items3d", "tree_spruce_?.glb")))
    total = sum(clean(f, "--check" in sys.argv) for f in files)
    sys.exit(1 if "--check" in sys.argv and total else 0)
