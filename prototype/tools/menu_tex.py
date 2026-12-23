#!/usr/bin/env python3
"""Tekstury lasu w menu (`menu_kit.py`, `menu_forest.gd`) w `prototype/art/world3d/menu/`: liść paproci `mk_fern_*` (alfa), ściółka `mk_litter_*` i mech `mk_moss_*`.

    python prototype/tools/menu_tex.py [--preview=PLIK]

Skan Poly Haven `fern_02` to języcznik: liść w jednym kawałku, po powiększeniu wyglądał w menu jak bananowiec. W polskim lesie iglastym rośnie
orlica i narecznica, czyli liść dwukrotnie pierzasty. Rysujemy go z krzywych w czterokrotnym nadpróbkowaniu: oś, listki po obu stronach,
na każdym listku kilkanaście odcinków. Atlas ma dwa liście obok siebie: zielony i zasychający (połowa grudnia).

Ściółka: igły sosny parami, drobne gałązki, łuski szyszek i zbrązowiałe liście brzozy układane warstwami na ciemnej próchnicy — niższe warstwy
ciemniejsze, wysokość z kolejności. Mech: krótkie gwiazdki pędów w kępach. Kafel 2,4 m (ściółka) i 1,2 m (mech), powtarzalny.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "prototype", "art", "world3d", "menu")
OPT = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
W, H, SS = 512, 1024, 3                     # px jednego liścia w atlasie i nadpróbkowanie
rng = np.random.default_rng(1987)


def frond(green):
    """Liść: nasada na dole, czubek u góry. Zwraca (kolor, alfa, wysokość) w nadpróbkowaniu."""
    w, h = W * SS, H * SS
    img = Image.new("RGB", (w, h))
    alpha = Image.new("L", (w, h))
    hgt = Image.new("L", (w, h))
    di, da, dh = ImageDraw.Draw(img), ImageDraw.Draw(alpha), ImageDraw.Draw(hgt)
    base = np.array([46, 66, 24]) if green else np.array([104, 72, 34])
    mid = np.array([92, 104, 44]) if green else np.array([128, 92, 48])

    def leaflet(p, d, ln, wd, col, lift):
        """Odcinek listka: owal o osi `d` od punktu `p`."""
        n = np.array([-d[1], d[0]])
        pts = []
        for t in np.linspace(0, 1, 9):
            pts.append(p + d * ln * t + n * wd * np.sin(np.pi * min(t * 1.08, 1.0)) ** 0.8 * (1.0 - 0.35 * t))
        for t in np.linspace(1, 0, 9):
            pts.append(p + d * ln * t - n * wd * np.sin(np.pi * min(t * 1.08, 1.0)) ** 0.8 * (1.0 - 0.35 * t))
        poly = [tuple(q) for q in pts]
        di.polygon(poly, fill=tuple(int(c) for c in np.clip(col, 0, 255)))
        da.polygon(poly, fill=255)
        dh.polygon(poly, fill=int(lift))

    def axis(t):
        return np.array([w * (0.5 + 0.012 * np.sin(5.0 * t)), h * (0.985 - 0.965 * t)])

    n = 26
    for k in range(n):
        t = 0.13 + 0.86 * (k / (n - 1)) ** 0.93
        env = min((t - 0.05) / 0.22, 1.0) ** 0.7 * (1.0 - t) ** 0.80 * 1.32 + 0.012       # najszerszy w 1/3 wysokości
        for s in (-1, 1):
            ln = w * 0.47 * env * rng.uniform(0.9, 1.05)
            if ln < 6 or (not green and rng.random() < 0.10):
                continue
            p0 = axis(t + 0.004 * s)
            lean = np.radians(rng.uniform(58, 68) - 12 * t)
            d = np.array([s * np.sin(lean), -np.cos(lean)])
            droop = rng.uniform(0.05, 0.16) if green else rng.uniform(0.15, 0.42)
            m = max(5, int(ln / (15.0 * SS / 3.0)))
            tone = rng.uniform(0.82, 1.18)
            prev = p0
            for i in range(m):
                q = i / m
                c = p0 + d * ln * q + np.array([0.0, droop * ln * q * q])
                dd = d + np.array([0.0, 2.0 * droop * q])
                dd /= np.linalg.norm(dd)
                nn = np.array([-dd[1], dd[0]])
                sl = h * 0.0165 * (0.35 + env) * (1.0 - q) ** 0.65 + 2.0
                for z in (-1, 1):
                    e = nn * z * 0.93 + dd * 0.42
                    shade = tone * (0.86 + 0.20 * q) * rng.uniform(0.88, 1.12) * (1.0 if z > 0 else 0.90)
                    leaflet(c, e / np.linalg.norm(e), sl, min(sl * 0.21, 5.2 * SS / 3.0) + 1.0, base * shade, 120 + 60 * q + 25 * (z > 0))
                da.line([tuple(prev), tuple(c)], fill=255, width=max(2, int(SS * 1.6 * (1 - q) + 1)))
                di.line([tuple(prev), tuple(c)], fill=tuple(int(v) for v in mid * tone * 0.9), width=max(2, int(SS * 1.6 * (1 - q) + 1)))
                prev = c
    pts = [tuple(axis(t)) for t in np.linspace(0, 0.985, 60)]
    for a, b, t in zip(pts, pts[1:], np.linspace(1, 0.12, 59)):
        wd = int(SS * 4.2 * t) + 1
        di.line([a, b], fill=tuple(int(v) for v in mid), width=wd)
        da.line([a, b], fill=255, width=wd)
        dh.line([a, b], fill=235, width=wd)
    return np.asarray(img, np.float32) / 255, np.asarray(alpha, np.float32) / 255, np.asarray(hgt, np.float32) / 255


def small(a):
    s = a.reshape(H, SS, W, SS, -1).mean((1, 3))
    return s[..., 0] if s.shape[-1] == 1 else s


def ground(name, size, count, palette, kinds, soil, strength):
    """Kafel dna lasu: `count` elementów rodzaju z `kinds` (nazwa, udział) rysowanych od spodu; zapisuje kolor i normalną."""
    s2 = size * 2
    img, hgt = Image.new("RGB", (s2, s2), soil), Image.new("F", (s2, s2), 0.0)
    di, dh = ImageDraw.Draw(img), ImageDraw.Draw(hgt)
    names, share = [k[0] for k in kinds], np.array([k[1] for k in kinds], float)
    pick = rng.choice(len(names), count, p=share / share.sum())
    m = s2 / 2.4 if name == "litter" else s2 / 1.2                       # px na metr
    for i in range(count):
        q = i / count
        kind = names[pick[i]]
        if kind in ("twig", "leaf") and q > 0.97:
            continue
        x, y, a = rng.uniform(0, s2), rng.uniform(0, s2), rng.uniform(0, 2 * np.pi)
        lay = 0.34 + 0.66 * q                                            # spód w cieniu wierzchu
        base = np.array(palette[kind][rng.integers(len(palette[kind]))], float) * rng.uniform(0.75, 1.2) * lay
        shapes = []
        if kind == "needle":
            ln, wd = rng.uniform(0.040, 0.062) * m, 0.0017 * m
            for da in (0.0, rng.uniform(0.10, 0.35)):
                bend = rng.uniform(-0.12, 0.12)
                p = [(x + ln * t * np.cos(a + da + bend * t), y + ln * t * np.sin(a + da + bend * t)) for t in (0, 0.5, 1)]
                shapes.append(("line", p, wd))
        elif kind == "short":
            ln = rng.uniform(0.012, 0.020) * m
            shapes.append(("line", [(x, y), (x + ln * np.cos(a), y + ln * np.sin(a))], 0.0018 * m))
        elif kind == "twig":
            ln, p, aa = rng.uniform(0.08, 0.30) * m, [(x, y)], a
            for _ in range(6):
                aa += rng.uniform(-0.28, 0.28)
                p.append((p[-1][0] + ln / 6 * np.cos(aa), p[-1][1] + ln / 6 * np.sin(aa)))
            shapes.append(("line", p, rng.uniform(0.003, 0.007) * m))
        elif kind == "leaf":
            ln, wd = rng.uniform(0.022, 0.036) * m, rng.uniform(0.010, 0.016) * m
            d, n = np.array([np.cos(a), np.sin(a)]), np.array([-np.sin(a), np.cos(a)])
            e = [np.array([x, y]) + d * ln * t + n * s * wd * np.sin(np.pi * t ** 0.75) for s, ts in ((1, np.linspace(0, 1, 8)), (-1, np.linspace(1, 0, 8))) for t in ts]
            shapes.append(("poly", [tuple(v) for v in e], 0))
        else:                                                            # gwiazdka mchu
            k0 = rng.integers(6, 9)
            ln = rng.uniform(0.005, 0.009) * m
            for k in range(k0):
                b = a + 2 * np.pi * k / k0
                shapes.append(("line", [(x, y), (x + ln * np.cos(b), y + ln * np.sin(b))], 0.0016 * m))
        reach = 0.32 * m
        for ox in ([0, s2] if x < reach else [0, -s2] if x > s2 - reach else [0]):
            for oy in ([0, s2] if y < reach else [0, -s2] if y > s2 - reach else [0]):
                for what, p, wd in shapes:
                    p2 = [(u + ox, v + oy) for u, v in p]
                    if what == "line":
                        di.line(p2, fill=tuple(int(min(c, 255)) for c in base), width=max(1, int(round(wd))))
                        dh.line(p2, fill=q, width=max(1, int(round(wd))))
                    else:
                        di.polygon(p2, fill=tuple(int(min(c, 255)) for c in base))
                        dh.polygon(p2, fill=q)
    c = np.asarray(img.resize((size, size), Image.LANCZOS), np.float32) / 255
    f = np.asarray(hgt, np.float32).reshape(size, 2, size, 2).mean((1, 3))
    clump = sum(ndimage.gaussian_filter(rng.standard_normal((size, size)), size * k, mode="wrap") * size * k * 3.5 * w for k, w in ((0.018, 1.0), (0.05, 0.8)))
    f2 = ndimage.gaussian_filter(f, 0.7, mode="wrap") + (0.9 if name == "moss" else 0.4) * clump
    c = c * np.clip(1.0 + (0.16 if name == "moss" else 0.18) * clump, 0.5, 1.5)[..., None]
    gx = (np.roll(f2, -1, 1) - np.roll(f2, 1, 1)) * 0.5
    gy = (np.roll(f2, -1, 0) - np.roll(f2, 1, 0)) * 0.5
    n = np.dstack([-gx * strength, gy * strength, np.ones_like(f)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray((np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, f"mk_{name}_albedo.jpg"), quality=92)
    Image.fromarray((np.clip(n * 0.5 + 0.5, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, f"mk_{name}_normal.jpg"), quality=92)
    print(f"mk_{name}: jasność {c.mean():.3f}")
    return c


os.makedirs(OUT, exist_ok=True)
cols, alps, nrms = [], [], []
for g in (True, False):
    c, a, z = frond(g)
    al = small(a)
    col = small(c * a[..., None]) / np.maximum(al, 1e-3)[..., None]
    mean = col[al > 0.6].mean(0)
    idx = ndimage.distance_transform_edt(al < 0.35, return_distances=False, return_indices=True)     # barwa rozlana poza liść: bez ciemnej obwódki w mipmapach
    col = np.where((al < 0.35)[..., None], 0.6 * col[idx[0], idx[1]] + 0.4 * mean, col)
    f = ndimage.gaussian_filter(small(z), 1.2)
    gy, gx = np.gradient(f)
    n = np.dstack([-gx * 5.0, gy * 5.0, np.ones_like(f)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    cols.append(col)
    alps.append(np.clip(al * 1.25, 0, 1))
    nrms.append(n * 0.5 + 0.5)
rgba = np.dstack([np.hstack(cols), np.hstack(alps)])
Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "mk_fern_albedo.png"), optimize=True)
Image.fromarray((np.clip(np.hstack(nrms), 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "mk_fern_normal.jpg"), quality=92)
g1 = ground("litter", 2048, 34000, {"needle": [(126, 86, 48), (104, 68, 38), (146, 106, 62), (88, 66, 44)], "short": [(92, 74, 46), (70, 60, 40)],
            "twig": [(84, 70, 58), (62, 50, 42), (110, 98, 84)], "leaf": [(134, 96, 44), (104, 66, 34), (82, 56, 36)]},
            [("needle", 0.62), ("short", 0.335), ("twig", 0.012), ("leaf", 0.033)], (26, 20, 15), 3.0)
g2 = ground("moss", 1024, 26000, {"star": [(74, 92, 34), (92, 108, 44), (58, 78, 30), (108, 112, 50)], "needle": [(120, 84, 48), (96, 66, 38)]},
            [("star", 0.985), ("needle", 0.015)], (22, 28, 12), 3.4)
if "preview" in OPT:
    bg = np.full((H, 2 * W, 3), 0.55)
    im = bg * (1 - rgba[..., 3:]) + rgba[..., :3] * rgba[..., 3:]
    sheet = np.hstack([im, g1[:H, :H], g2[:H, :H]])
    Image.fromarray((np.clip(sheet, 0, 1) * 255).astype(np.uint8)).save(OPT["preview"], quality=92)
print("mk_fern: pokrycie alfą", [round(float((a > 0.5).mean()), 3) for a in alps])
