"""Blizny Trzoska (raport Trzosek-AAA V1): trzy układy w kanałach R, G i B jednej maski, z której shader (`enemy3d.gd` VARY_FRAG) bierze jeden na wilka.

    python tools/enemy_scars.py            # z prototype/; zapisuje art/enemy3d/trzosek_scars.png
    python tools/enemy_scars.py --check    # tylko porównuje plik z wynikiem przepisu

Wartość w kanale: 0 — zdrowy mięsień, 0,5 — martwy i ciemny, 1 — jasna, gładka blizna. Przejście od 0 do 1 mija po drodze 0,5, więc każda blizna sama
dostaje ciemny brzeg, także w mipmapach i po kompresji.

Blizny rysujemy w metrach modelu na rzucie z boku (z: −0,9 pysk … +0,9 ogon, y: wysokość), a nie w UV: pręga przechodzi przez szwy wysp bez
przerwy. Maluje się tylko to, co z tej strony widać na wierzchu (`OUTER`), więc cięcie na barku nie trafia też na żebra za nim. Każdy bok jest inny.
Po zmianie: import, `tex_vram.py`, import (jak modele, skill blender).
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import bake_enemy_ao as glb  # noqa: E402
import enemy_skin as skin  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
MODEL = ROOT / "art/enemy3d/trzosek.glb"
OUT = ROOT / "art/enemy3d/trzosek_scars.png"
SIZE = 512
OUTER = 0.05                                  # m: tyle pod najbardziej wystającym miejscem boku jeszcze jest na wierzchu
CELL = 0.012                                  # m: oczko mapy głębokości boku

## Układ → lista [bok (+1: widoczny przy zwrocie w prawo, −1: w lewo), rodzaj, ...]
##  "cut": punkty łamanej (z, y), szerokość w m — cięcie z jasnym rdzeniem i ciemnym brzegiem, zwęża się ku końcom;
##  "dead": środek (z, y), promień — płat martwego, ciemnego mięśnia z poszarpanym brzegiem i jasnymi pasmami.
LAYOUTS = [
    # 1: pazury — cztery równoległe cięcia przez żebra, z drugiej strony jedno długie od karku i ślad zębów na udzie
    [
        [1, "cut", [(-0.10, 0.95), (-0.04, 0.80), (0.06, 0.60)], 0.030],
        [1, "cut", [(-0.03, 0.95), (0.04, 0.78), (0.14, 0.59)], 0.036],
        [1, "cut", [(0.05, 0.93), (0.12, 0.77), (0.22, 0.61)], 0.034],
        [1, "cut", [(0.13, 0.90), (0.19, 0.78), (0.27, 0.68)], 0.026],
        [-1, "cut", [(-0.36, 0.88), (-0.18, 0.80), (0.02, 0.66), (0.16, 0.62)], 0.038],
        [-1, "cut", [(0.30, 0.74), (0.37, 0.70), (0.43, 0.62)], 0.028],
        [-1, "cut", [(0.29, 0.66), (0.35, 0.63), (0.39, 0.56)], 0.024],
    ],
    # 2: martwy zad — ciemny płat na udzie i krzyżu z obu stron, jedno cięcie przez bark
    [
        [1, "dead", (0.35, 0.70), 0.19],
        [1, "dead", (0.20, 0.90), 0.10],
        [-1, "dead", (0.36, 0.66), 0.17],
        [-1, "dead", (0.22, 0.88), 0.11],
        [1, "cut", [(-0.26, 0.86), (-0.17, 0.74), (-0.10, 0.60)], 0.032],
        [-1, "cut", [(-0.20, 0.90), (-0.13, 0.76), (-0.12, 0.60)], 0.032],
    ],
    # 3: rozdarty pysk i kark — cięcia od oka po żuchwę, wyrwany bark
    [
        [1, "cut", [(-0.80, 0.86), (-0.72, 0.80), (-0.62, 0.70)], 0.026],
        [1, "cut", [(-0.74, 0.92), (-0.64, 0.85), (-0.54, 0.76)], 0.030],
        [1, "cut", [(-0.52, 0.92), (-0.44, 0.82), (-0.36, 0.72)], 0.034],
        [1, "dead", (-0.14, 0.72), 0.12],
        [-1, "cut", [(-0.84, 0.82), (-0.74, 0.76), (-0.66, 0.66)], 0.028],
        [-1, "cut", [(-0.60, 0.90), (-0.50, 0.80), (-0.42, 0.70)], 0.034],
        [-1, "cut", [(-0.50, 0.94), (-0.40, 0.86), (-0.32, 0.76)], 0.030],
        [-1, "dead", (-0.12, 0.74), 0.13],
    ],
]


def vertex_normals(pos, tris):
    face = np.cross(pos[tris[:, 1]] - pos[tris[:, 0]], pos[tris[:, 2]] - pos[tris[:, 0]])
    out = np.zeros_like(pos)
    for k in range(3):
        np.add.at(out, tris[:, k], face)
    return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-9)


def on_top(p, side):
    """Teksele, które z boku `side` widać na wierzchu: najdalej wysunięte w swoim oczku rzutu, z zapasem OUTER."""
    cells = np.floor(p[:, [2, 1]] / CELL).astype(int)
    cells -= cells.min(0)
    top = np.full(cells.max(0) + 1, -9.0)
    np.maximum.at(top, (cells[:, 0], cells[:, 1]), p[:, 0] * side)
    return p[:, 0] * side >= top[cells[:, 0], cells[:, 1]] - OUTER


def cut(p, points, width):
    """Cięcie: 1 w rdzeniu, przez 0,5 na brzegu do 0. Szerokość maleje ku końcom, brzeg postrzępiony."""
    q = p[:, [2, 1]]
    pts = np.asarray(points, np.float32)
    seg = np.linalg.norm(np.diff(pts, axis=0), axis=1)
    at = np.concatenate([[0.0], np.cumsum(seg)]) / seg.sum()
    best = np.full(len(q), 9.0, np.float32)
    along = np.zeros(len(q), np.float32)
    for i in range(len(seg)):
        a, b = pts[i], pts[i + 1]
        t = np.clip(((q - a) @ (b - a)) / (seg[i] ** 2), 0.0, 1.0)
        d = np.linalg.norm(q - a - t[:, None] * (b - a), axis=1)
        near = d < best
        best[near] = d[near]
        along[near] = (at[i] + t * (at[i + 1] - at[i]))[near]
    ragged = (skin.noise3(p, 55.0, 11) - 0.5) * 0.7 + (skin.noise3(p, 16.0, 12) - 0.5) * 0.5
    w = 0.8 * width * np.maximum(np.sin(np.pi * np.clip(along, 0.02, 0.98)), 0.0) ** 0.6 * (1.0 + ragged)
    fibre = skin.noise3(p, (70.0, 70.0, 26.0), 13)                          # włókna blizny: rdzeń nie jest gładkim paskiem
    return np.clip(1.35 - best / np.maximum(w, 1e-4), 0.0, 1.0) * (0.72 + 0.28 * fibre)


def dead(p, centre, radius):
    """Płat martwego mięśnia: 0,5 z poszarpanym brzegiem i rzadkimi jasnymi pasmami wzdłuż ciała."""
    q = p[:, [2, 1]] - np.asarray(centre, np.float32)
    d = np.linalg.norm(q * np.array([1.0, 1.25], np.float32), axis=1) / radius
    d += (skin.noise3(p, 14.0, 21) - 0.5) * 0.75 + (skin.noise3(p, 42.0, 22) - 0.5) * 0.35
    patch = (1.0 - skin.step(0.72, 1.0, d)) * 0.5
    strand = skin.step(0.70, 0.82, skin.noise3(p, (60.0, 60.0, 9.0), 23)) * (1.0 - skin.step(0.45, 0.8, d))
    return np.maximum(patch, strand * 0.95)


def paint():
    doc, bin_data = glb.read_glb(MODEL)[:2]
    pos, uv, tris, _names, _weights = skin.mesh(doc, bin_data)
    img, covered = skin.raster(uv, tris, np.column_stack([pos, vertex_normals(pos, tris)]).astype(np.float32), SIZE)
    p, n = img[covered][:, :3], img[covered][:, 3:6]
    out = np.zeros((SIZE, SIZE, 3), np.float32)
    for k, layout in enumerate(LAYOUTS):
        v = np.zeros(len(p), np.float32)
        for side, kind, where, size in layout:
            mark = cut(p, where, size) if kind == "cut" else dead(p, where, size)
            v = np.maximum(v, mark * on_top(p, side) * skin.step(-0.05, 0.25, n[:, 0] * side))
        layer = np.zeros((SIZE, SIZE), np.float32)
        layer[covered] = v
        # poza wyspami ten sam kolor co na brzegu wyspy: mipmapy nie wciągają czerni na szwy
        known = covered
        for _ in range(6):
            grown = np.zeros_like(layer)
            count = np.zeros_like(layer)
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                grown += np.roll(np.where(known, layer, 0.0), (dy, dx), (0, 1))
                count += np.roll(known, (dy, dx), (0, 1))
            fresh = ~known & (count > 0)
            layer[fresh] = grown[fresh] / count[fresh]
            known = known | fresh
        out[:, :, k] = layer
    return np.round(np.clip(out, 0.0, 1.0) * 255.0).astype(np.uint8), covered


def main():
    img, covered = paint()
    for k in range(3):
        c = img[:, :, k][covered] / 255.0
        print("[SCARS] układ %d: blizna %.1f%% skóry, martwy mięsień %.1f%%" % (k + 1, 100.0 * (c > 0.75).mean(), 100.0 * ((c > 0.3) & (c <= 0.75)).mean()))
    if "--check" in sys.argv:
        same = OUT.exists() and np.array_equal(np.asarray(Image.open(OUT).convert("RGB")), img)
        print("[SCARS] %s" % ("PASS" if same else "FAIL: uruchom python tools/enemy_scars.py"))
        return 0 if same else 1
    Image.fromarray(img).save(OUT, optimize=True)
    print("[SCARS] zapisane: %s" % OUT.relative_to(ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
