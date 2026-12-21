"""Tynk na cegle (kryjówka, B1): moduły 8 × 6,55 m (pięć kafli), każdy z siatką i jednym kompletem tekstur.

`low_a…d` — ściana od podłogi: zielona lamperia do 1,55 m z ciemnym paskiem, wyżej stara farba klejowa; `up_a…d` — wyższe rzędy hali B1, bez
lamperii, z większymi ubytkami i zaciekami. Warstwy jak w prawdziwym murze: farba, gładź, narzut i cegła 2,7 cm pod licem. Tynk odpada
kanciastymi kawałkami, przy brzegach odstaje i pęka. U góry modułu biegnie wieniec żelbetowy: na jego krawędzi stykają się rzędy modułów,
więc kolejny rząd może zaczynać się od innej litery. Na pionowych szwach modułów tynk jest zawsze cały (siatki obu stron mogą się różnić).
Próba z siatką co 3 cm i szumem w shaderze kosztowała do 0,5 ms w 4K, więc tu wszystko jest wypalone.

Układ jak w grze: x wzdłuż ściany, y w górę od podłogi, z = 0 na licu (płaszczyzna, na której wiszą tablice i napisy), rzeźba tylko się cofa.

Użycie: python plaster_gen.py <katalog wyjściowy> --scans art_src/world/polyhaven/tex --wall prototype/art/world3d [--only low|up]   (ok. 5 min; requirements.txt)
"""
import argparse
import glob
import math
import os
import sys
import time

import fast_simplification
import numpy as np
import trimesh
from numba import njit, prange
from PIL import Image, ImageDraw
from scipy import ndimage

ap = argparse.ArgumentParser()
ap.add_argument("out")
ap.add_argument("--scans", required=True)
ap.add_argument("--wall", required=True, help="katalog z wall_albedo/normal/orm.png (cegła gry)")
ap.add_argument("--seed", type=int, default=1987)
ap.add_argument("--only", default="", choices=("", "low", "up"), help="jeden pas zamiast obu")
A = ap.parse_args()

L, MODS = 8.0, "abcd"                              # długość modułu (m)
TW, TH, SS = 1408, 1152, 2                         # tekstura modułu, nadpróbkowanie
DX = L / (TW * SS)                                 # m na próbkę
NX, NY = TW * SS * len(MODS), TH * SS
PER = L * len(MODS)
HH = NY * DX                                       # 6,5455 m: pięć kafli (`Level3D.T`)
BAND = 0.345                                       # m: wieniec u góry modułu
LAMP = 1.55                                        # m: góra lamperii
FACE = -0.0035                                     # m: lico całego tynku; odstający brzeg sięga −0,0005
BRICK = -0.0265
BRICK_PER_M = 0.21                                # jak `Level3D.BRICK_PER_M`; w poziomie 7 powtórzeń na 32 m (4% ciaśniej), żeby pas się zamykał
TRIS = 6000                                        # trójkątów na moduł
t0 = time.time()


def log(msg):
    print(f"[{time.time() - t0:5.1f} s] {msg}", flush=True)


def lin(c):
    c = np.asarray(c, np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4).astype(np.float32)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def rgb(*c):
    return np.array(c, np.float32)


def mix(a, b, k):
    return a + (b - a) * k[..., None]


def gauss(a, s):
    return ndimage.gaussian_filter(a, s, mode=("nearest", "wrap"))


def pick(img, u, v):
    h, w = img.shape[:2]
    return img[np.mod((v * h).astype(np.int64), h), np.mod((u * w).astype(np.int64), w)]


def load(path):
    return np.asarray(Image.open(path).convert("RGB")).astype(np.float32) / 255.0


def scan(name):
    f = glob.glob(os.path.join(A.scans, "**", f"{name}_diff*"), recursive=True)
    if not f:
        sys.exit(f"brak skanu {name} w {A.scans}")
    return lin(load(f[0]))


@njit(cache=True, fastmath=True, parallel=True)
def voronoi(ny, nx, dx, gw, gh, cell_x, cell_y, jx, jy, wx, wy):
    """Najbliższe ziarno siatki `gw` × `gh` (okresowej w x): indeks próbki ziarna i odległość do granicy komórki (m)."""
    sx, sy, ed = np.empty((ny, nx), np.int32), np.empty((ny, nx), np.int32), np.empty((ny, nx), np.float32)
    per = gw * cell_x
    for j in prange(ny):
        for i in range(nx):
            px, py = (i + 0.5) * dx + wx[j, i], (j + 0.5) * dx + wy[j, i]
            ci, cj = int(np.floor(px / cell_x)), int(np.floor(py / cell_y))
            f1, f2, bx, by, b2x, b2y = 1e9, 1e9, 0.0, 0.0, 0.0, 0.0
            for dj in (-1, 0, 1):
                for di in (-1, 0, 1):
                    gi, gj = ci + di, cj + dj
                    k, m = gi % gw, gj % gh
                    qx, qy = (gi + jx[m, k]) * cell_x, (gj + jy[m, k]) * cell_y
                    d = (qx - px) ** 2 + (qy - py) ** 2
                    if d < f1:
                        f2, b2x, b2y = f1, bx, by
                        f1, bx, by = d, qx, qy
                    elif d < f2:
                        f2, b2x, b2y = d, qx, qy
            ln = max(1e-6, np.sqrt((b2x - bx) ** 2 + (b2y - by) ** 2))
            ed[j, i] = (f2 - f1) / (2.0 * ln)
            sx[j, i] = int(np.floor((bx % per) / dx)) % nx
            sy[j, i] = min(ny - 1, max(0, int(by / dx)))
    return sx, sy, ed


class Strip:
    """Pas 32 m jednego rodzaju: wiersz 0 u góry."""

    def __init__(self, seed):
        self.seed = seed
        self.y = (HH - (np.arange(NY) + 0.5) * DX).astype(np.float32)[:, None]
        self.x = ((np.arange(NX) + 0.5) * DX).astype(np.float32)[None, :]
        self.r = np.random.default_rng(seed)

    def noise(self, m, seed, octaves=3, my=None):
        """Szum okresowy wzdłuż x: odchylenie 1, plamy ok. `m` metrów (w pionie `my`)."""
        out = np.zeros((NY, NX), np.float32)
        r = np.random.default_rng(self.seed * 1000 + seed)
        for o in range(octaves):
            cx, cy = max(1.0, m / DX / 2 ** o), max(1.0, (my or m) / DX / 2 ** o)
            gw, gh = max(4, int(round(NX / cx))), int(math.ceil(NY / cy)) + 3
            g = r.standard_normal((gh, gw)).astype(np.float32)
            yy, xs = np.arange(NY, dtype=np.float32) / cy + 0.5, np.arange(NX, dtype=np.float32) * gw / NX
            a, b = np.floor(yy).astype(int), np.floor(xs).astype(int)
            fy, fx = yy - a, xs - b
            fy, fx = (fy * fy * (3 - 2 * fy))[:, None], fx * fx * (3 - 2 * fx)
            b1 = (b + 1) % gw
            lo, hi = g[a][:, b] * (1 - fx) + g[a][:, b1] * fx, g[a + 1][:, b] * (1 - fx) + g[a + 1][:, b1] * fx
            out += (lo * (1 - fy) + hi * fy) * 0.55 ** o
        return (out - out.mean()) / out.std()

    def cells(self, size, seed, wx, wy, stretch=1.0):
        r = np.random.default_rng(self.seed * 1000 + 500 + seed)
        gw, gh = int(round(PER / size)), int(math.ceil(HH / (size * stretch))) + 2
        return voronoi(NY, NX, DX, gw, gh, PER / gw, size * stretch, r.uniform(0.08, 0.92, (gh, gw)), r.uniform(0.08, 0.92, (gh, gw)), wx, wy)


def signed(mask):
    """Odległość (m) od brzegu maski: dodatnia w środku."""
    p = np.pad(mask, ((0, 0), (200, 200)), mode="wrap")
    return ((ndimage.distance_transform_edt(p) - ndimage.distance_transform_edt(~p)) * DX).astype(np.float32)[:, 200:-200]


def cracks(count, width, rng, y0, y1):
    """Pęknięcia konstrukcyjne: łamane od wieńca w dół, z odnogami. Zwraca odległość (m) do najbliższego."""
    pad = 1400
    img = Image.new("L", (NX + 2 * pad, NY), 0)
    dr = ImageDraw.Draw(img)

    def line(p, q, rough, wd, depth=0):
        pts = [np.array(p, float), np.array(q, float)]
        amp = rough * np.linalg.norm(pts[1] - pts[0])
        while np.linalg.norm(pts[1] - pts[0]) > 0.035:
            new = [pts[0]]
            for a, b in zip(pts[:-1], pts[1:]):
                t = (b - a) / max(np.linalg.norm(b - a), 1e-6)
                new += [(a + b) / 2 + np.array([-t[1], t[0]]) * rng.normal(0, amp), b]
            pts, amp = new, amp * 0.56
        px = [(float(a[0] / DX) + pad, float((HH - a[1]) / DX)) for a in pts]
        for i in range(len(px) - 1):
            for off in (0, NX, -NX):
                dr.line([(px[i][0] + off, px[i][1]), (px[i + 1][0] + off, px[i + 1][1])], fill=255, width=max(1, int(round(wd * (0.6 + 0.7 * math.sin(i * 0.31 + wd) ** 2)))))
        if depth < 2:
            for k in range(rng.integers(1, 4)):
                i = int(rng.integers(len(pts) // 6, max(len(pts) * 5 // 6, len(pts) // 6 + 1)))
                d, a = np.array(q, float) - np.array(p, float), rng.choice([-1, 1]) * rng.uniform(0.5, 1.3)
                d = np.array([d[0] * math.cos(a) - d[1] * math.sin(a), d[0] * math.sin(a) + d[1] * math.cos(a)]) * rng.uniform(0.14, 0.34)
                line(pts[i], pts[i] + d, rough * 1.1, wd * 0.7, depth + 1)

    for k in range(count):
        x = (k + rng.uniform(0.15, 0.85)) * PER / count
        ya, yb = rng.uniform(y1 - 0.5, y1), rng.uniform(y0, y0 + 1.6)
        line((x, ya), (x + rng.normal(0, 1.3), yb), 0.075, rng.uniform(*width))
    cr = np.asarray(img)[:, pad:pad + NX] > 0
    return -signed(cr)


def build(kind):
    low = kind == "low"
    s = Strip(A.seed + (0 if low else 77))
    x, y, rng = s.x, s.y, s.r
    n01, n03, n08 = s.noise(0.010, 1, 2), s.noise(0.03, 2, 2), s.noise(0.08, 3, 3)
    n30, n90, n25 = s.noise(0.30, 4, 3), s.noise(0.90, 5, 4), s.noise(2.6, 6, 4)
    top = HH - BAND
    log(f"{kind}: szumy")

    # ------------------------------------------------------------ gdzie odpadł tynk
    f = 0.80 * n25 + 0.42 * n90 + 0.16 * n30
    if low:
        f += 0.95 * np.exp(-y / 0.30) + 0.35 * sm(top - 0.9, top, y) - 0.35 * np.exp(-((y - 2.3) / 0.8) ** 2)
    else:
        f += 0.30 * sm(top - 1.1, top, y) + 0.25 * np.exp(-y / 0.5)
    seam = np.abs(np.mod(x + L / 2, L) - L / 2)                                         # m od szwu modułów
    f -= 2.6 * np.exp(-(seam / 0.26) ** 2)
    w1, w2 = 0.030 * n30 + 0.012 * n08, 0.030 * np.roll(n30, 977, 1) + 0.012 * np.roll(n08, 733, 1)
    big = s.cells(0.21, 1, w1, w2)
    mid = s.cells(0.075, 2, 0.5 * w1, 0.5 * w2)
    tiny = s.cells(0.026, 3, 0.3 * w1, 0.3 * w2)
    q = 0.46 * f[big[1], big[0]] + 0.28 * f[mid[1], mid[0]] + 0.14 * f[tiny[1], tiny[0]] + 0.12 * f + 0.02 * n03
    q -= 6.0 * (seam < 0.05)
    inside = np.broadcast_to(y < top, q.shape)
    tb = float(np.quantile(q[inside], 0.755 if low else 0.70))
    gone = (q > tb) & inside
    gone = ndimage.binary_opening(gone, iterations=3)
    keep = ndimage.binary_opening(~gone, iterations=4)                                    # drobne wyspy tynku nie wiszą na cegle
    gone = ~keep & inside
    db = signed(gone) + 0.0012 * n03 + 0.0006 * n01                                       # > 0: cegła
    ring = 0.020 + 0.022 * np.clip(n30 + 0.6 * n08, -0.9, 2.2)                            # gładź odpada szerzej niż narzut
    coat = ((-db < ring) | ((q + 0.10 * n08 + 0.05 * n03 > tb - 0.10) & (n90 > 0.4))) & inside & (seam > 0.05)
    coat = ndimage.binary_opening(coat, iterations=2)
    dc = signed(coat) + 0.0010 * n03                                                      # > 0: narzut albo cegła
    log(f"{kind}: cegła {gone.mean() * 100:.1f}%, sam narzut {(coat & ~gone).mean() * 100:.1f}%")

    # ------------------------------------------------------------ rzeźba
    near = np.exp(-np.maximum(-dc, 0) / 0.075)                                            # odstający tynk wokół ubytku
    trow = s.noise(0.55, 7, 2, 0.16)                                                      # ślady pacy
    H = FACE + 0.0007 * n90 + 0.00045 * trow + 0.00012 * n08 + 0.0026 * near * np.clip(0.75 + 0.25 * n30, 0.3, 1.0)
    H = np.minimum(H, -0.0006)
    narzut = -0.0078 + 0.0011 * n08 + 0.00075 * n03 + 0.00055 * n01
    cegla = load(os.path.join(A.wall, "wall_albedo.png"))
    wu, wv = np.broadcast_to(x / (PER / 7.0), H.shape), np.broadcast_to((HH - y) * BRICK_PER_M, H.shape)
    wo = pick(load(os.path.join(A.wall, "wall_orm.png")), wu, wv)
    wn = pick(load(os.path.join(A.wall, "wall_normal.png")), wu, wv) * 2 - 1
    joint = sm(0.92, 0.62, wo[..., 0])
    mur = BRICK - 0.0045 * joint + 0.0006 * n08
    k1, k2 = sm(-0.0015, 0.0025, dc), sm(-0.0020, 0.0070, db)                              # gładź łamie się prosto, narzut się kruszy
    H = H * (1 - k1) + narzut * k1
    H = H * (1 - k2) + mur * k2

    # pęknięcia: siatka skurczowa przy ubytkach i na odstającym tynku, kilka długich od wieńca
    net = s.cells(0.62, 4, 0.9 * w1 + 0.05 * n90, 0.9 * w2 + 0.05 * np.roll(n90, 1511, 1), 1.25)[2]
    hair = s.cells(0.15, 5, 0.5 * w1, 0.5 * w2)[2]
    long_ = cracks(7 if low else 9, (0.8, 1.9), rng, 0.5 if low else 0.2, top)
    zone = sm(0.75, 0.10, tb - q) * sm(-0.9, 0.3, n30)
    line = np.maximum(sm(0.0022, 0.0006, net) * zone, sm(0.0022, 0.0002, long_) * (0.55 + 0.45 * sm(-0.6, 0.4, n30)))
    line = np.maximum(line, 0.55 * sm(0.0015, 0.0003, hair) * sm(0.30, 0.04, tb - q) * sm(0.0, 1.0, n90))
    lip = np.exp(-(np.minimum(net, 1.0) / 0.020) ** 2) * zone * (1 - k1)                  # brzegi pęknięć lekko uniesione
    H = np.minimum(H + 0.0012 * lip, np.where(k1 > 0.5, H, -0.0005)) - 0.0040 * line * (1 - k2)
    line *= 1 - k2

    # zaprawione bruzdy po kablach i puszki, dziury po kołkach, jaśniejsze prostokąty po szafkach i plakatach
    FIX, GHOST, HOLE, RUST = (np.zeros((NY, NX), np.float32) for _ in range(4))
    if low:
        for cx, y_, w_ in ((3.15, 1.36, 0.042), (20.7, 1.10, 0.055)):
            e = w_ * (1 + 0.25 * n30 + 0.12 * n08) - np.abs(x - cx + 0.010 * np.roll(n90, 300, 1))
            FIX = np.maximum(FIX, sm(0.0, 0.006, np.minimum(e, y - y_)))
            e = 0.075 + 0.006 * n30 - np.maximum(np.abs(x - cx), np.abs(y - y_))
            FIX = np.maximum(FIX, sm(0.0, 0.006, e))
        for cx, cy, w_, h_ in ((5.6, 2.35, 0.42, 0.30), (11.2, 2.15, 0.30, 0.42), (18.1, 2.55, 0.62, 0.36), (26.4, 2.2, 0.35, 0.48)):
            GHOST = np.maximum(GHOST, sm(-0.006, 0.006, np.minimum(w_ - np.abs(x - cx), h_ - np.abs(y - cy)) + 0.002 * n08))
            for sx in (-1, 1):
                d = np.hypot(x - cx - sx * (w_ - 0.05), y - cy - h_ + 0.05)
                HOLE = np.maximum(HOLE, sm(0.0062, 0.0040, d))
                RUST = np.maximum(RUST, np.exp(-(np.abs(x - cx - sx * (w_ - 0.05) + 0.004 * n30) / 0.008) ** 2) * sm(0.0, 0.01, cy + h_ - 0.05 - y)
                                  * np.exp(-np.maximum(cy + h_ - 0.05 - y, 0) / 0.28))
    for i in range(26):
        cx, cy = rng.uniform(0, PER), rng.uniform(1.7 if low else 0.4, top - 0.4)
        d = np.hypot(np.mod(x - cx + PER / 2, PER) - PER / 2, y - cy)
        HOLE = np.maximum(HOLE, sm(0.0065, 0.0040, d))
        spall = rng.uniform(0.010, 0.026)
        chip = sm(0.0, 0.004, spall + 0.004 * n03 + 0.003 * n08 - d)
        H = np.where(d < 0.06, np.minimum(H, H * (1 - chip) + np.minimum(H, FACE - 0.0035 + 0.0006 * n03) * chip), H)
    FIX *= 1 - k1
    H = H * (1 - FIX) + (FACE + 0.0006 * n30 + 0.0005 * n08 + 0.0004 * n03) * FIX
    H = np.where((k1 < 0.5), H - 0.016 * HOLE, H)
    HOLE *= 1 - k2

    # ------------------------------------------------------------ farba
    paint = np.zeros_like(H)                                                                # 1 — lamperia
    if low:
        paint = sm(-0.0012, 0.0012, LAMP + 0.0022 * n30 + 0.0012 * n08 - y)
        strip = sm(0.0, 0.0020, 0.0125 + 0.0016 * n08 - np.abs(y - LAMP - 0.004 - 0.0024 * np.roll(n30, 411, 1))) * sm(-2.2, -0.6, n30 + 0.8 * n08 + 0.5 * n03)
    else:
        strip = np.zeros_like(H)
    # łuszczenie: kanciaste płatki farby, gęściej przy ubytkach, u dołu i w pasie, o który obijają się meble
    fl = 0.85 * n90 + 0.55 * n30 + 0.9 * near
    if low:
        fl += 0.8 * np.exp(-y / 0.22) + 0.35 * np.exp(-((y - 0.82) / 0.16) ** 2)
    pq = 0.40 * fl[mid[1], mid[0]] + 0.42 * fl[tiny[1], tiny[0]] + 0.18 * fl + 0.12 * n08
    peel_p = sm(-0.010, 0.010, pq - 1.42)                                                   # spod lamperii wychodzi gładź
    peel_w = sm(-0.010, 0.010, pq - 1.72)
    peel = np.where(paint > 0.5, peel_p, peel_w) * (1 - k1) * (1 - FIX)
    old = sm(-0.010, 0.010, pq - 1.27) * (1 - peel) * (paint > 0.5) * (1 - k1)              # starsza, kremowa warstwa na brzegu płatka
    scr = sm(2.0, 2.5, s.noise(0.75, 8, 2, 0.012)) * np.exp(-((y - 0.85) / 0.30) ** 2) * sm(0.3, 1.3, n25 + 0.5 * n90) if low else np.zeros_like(H)
    peel = np.maximum(peel, 0.8 * scr * (1 - k1))
    H = H - 0.00055 * peel * (1 - k1) - 0.0003 * old

    # ------------------------------------------------------------ wieniec
    band = sm(-0.002, 0.002, y - top - 0.004 * np.clip(n30, -1.5, 1.5) * 0.6)
    chipb = sm(0.0, 0.006, 0.050 * np.clip(s.noise(0.20, 9, 3) - 0.95, 0, 1.5) + 0.003 * n03 - (y - top)) * band
    board = np.mod(y - top, BAND / 2)
    Hb = -0.0012 - 0.0011 * np.exp(-(np.minimum(board, BAND / 2 - board) / 0.004) ** 2) - 0.0004 * np.clip(n08, 0, 2) + 0.0002 * n03
    Hb = Hb - 0.010 * chipb * (1 + 0.15 * n03) - 0.010 * sm(0.010, 0.004, HH - y)             # fuga robocza na styku rzędów
    H = H * (1 - band) + Hb * band
    if not low:
        H = H - 0.008 * sm(0.010, 0.004, np.broadcast_to(y, H.shape)) * (1 - k2)
    H = np.minimum(H, -0.0004).astype(np.float32)
    log(f"{kind}: rzeźba {H.min():.4f}…{H.max():.4f} m, łuszczenie {peel.mean() * 100:.1f}%")

    # ------------------------------------------------------------ cień w zagłębieniach
    ao = np.ones_like(H)
    for r, k in ((2.5, 0.8), (7, 0.9), (20, 1.1)):
        ao *= 1.0 - np.clip((gauss(H, (r, r)) - H) / (r * DX) * k, 0.0, 0.55)
    shade = np.zeros_like(H)                                                                # górna krawędź ubytku rzuca krótki cień w dół
    for d in (3, 6, 10, 15, 21):
        up = np.roll(H, d, 0)
        up[:d] = H[:d]
        shade = np.maximum(shade, sm(0.35, 1.5, (up - H) / (d * DX)) * (1 - d / 30))
    shade = gauss(shade, (1.2, 1.2))
    ao = np.clip(ao, 0.2, 1.0)

    # ------------------------------------------------------------ kolory
    conc = scan("rough_concrete")
    conc = conc / conc.mean()
    X, Y = np.broadcast_to(x, H.shape), np.broadcast_to(y, H.shape)
    c1 = pick(conc, X / 2.0, Y / 2.0 + 0.13).mean(-1)                                       # faktura gładzi
    c2 = pick(conc, X / 1.0, Y / 1.0 + 0.41)
    lum2 = c2.mean(-1)
    tone = 1 + 0.10 * np.clip(n25, -2, 2) + 0.07 * np.clip(n90, -2, 2) + 0.03 * np.clip(n30, -2, 2)
    wall = rgb(0.232, 0.212, 0.172) * (tone * np.clip(0.62 + 0.38 * c1, 0.6, 1.3) * (1 + 0.035 * np.clip(trow, -2, 2)))[..., None]
    over = sm(-0.05, 0.05, s.noise(1.9, 10, 4, 1.1) - 0.75)                                  # przemalowane pola innym odcieniem bieli
    wall = mix(wall, wall * rgb(0.93, 1.02, 1.10), over * 0.7)
    wall = mix(wall, wall * rgb(1.16, 1.17, 1.20), GHOST * (1 - paint))
    plain = rgb(0.262, 0.254, 0.236) * (np.clip(0.55 + 0.45 * c1, 0.5, 1.35) * (1 + 0.05 * np.clip(n30, -2, 2)))[..., None]   # goła gładź
    rough = 0.90 + 0.03 * np.clip(n30, -1.5, 1.5)
    alb = wall
    # zacieki: smugi od wieńca i spod pęknięć, brudny dół smugi
    env = np.clip(0.9 * s.noise(1.3, 11, 3, 3.5) + 0.35, 0, 1.6) * np.exp(-np.maximum(top - y, 0) / (1.0 + 0.7 * np.clip(n25, -1, 2)))
    runs = np.clip(sm(0.2, 1.9, s.noise(0.055, 12, 3, 2.6) + 0.5 * s.noise(0.02, 13, 2, 1.6)) * env * (1.15 if low else 1.7), 0, 1)
    runs = np.maximum(runs, np.clip(0.6 * sm(0.4, 2.0, s.noise(0.035, 14, 2, 1.4)) * gauss(line, (70, 3)) * 5, 0, 0.6))
    soot = np.exp(-np.maximum(top - y, 0) / 0.55) * np.clip(0.55 + 0.3 * n90, 0, 1)
    alb = mix(alb, alb * rgb(0.46, 0.40, 0.33), runs)
    alb = mix(alb, alb * rgb(0.42, 0.40, 0.40), 0.75 * soot)
    # plamy po przeciekach z brunatnym brzegiem
    wt = s.noise(1.1, 15, 4, 2.1) + 0.22 * n30 + 0.07 * n08
    torn = sm(-0.9, 1.1, np.roll(n30, 2111, 1) + 0.8 * np.roll(n90, 901, 1))                # brzeg plamy miejscami zanika
    tide = sum(a * np.where(wt > c, np.exp(-(wt - c) / 0.16), np.exp(-((wt - c) / 0.022) ** 2)) for c, a in ((1.30, 1.0), (1.72, 0.7)))
    alb = mix(alb, alb * rgb(0.90, 0.84, 0.74), 0.6 * sm(1.25, 1.8, wt))
    alb = mix(alb, alb * rgb(0.66, 0.54, 0.40), np.clip(0.62 * tide * torn, 0, 1))
    # ogólny brud: ciemniejsze chmury, smugi po myciu i drobne kropki
    alb = alb * (1 - 0.20 * sm(0.1, 2.0, 0.8 * n90 + 0.6 * np.roll(n30, 1300, 1)) - 0.10 * sm(0.8, 2.2, n08) - 0.12 * sm(1.6, 2.6, n03))[..., None]
    # kurz i brud w rysach pacy
    alb = alb * (1 - 0.10 * np.clip(-trow - 0.4, 0, 1.4))[..., None]

    if low:
        gb = 0.55 * s.noise(0.45, 16, 2, 0.021) + 0.50 * s.noise(1.30, 18, 2, 0.047)           # długie, poziome pociągnięcia pędzla
        green = rgb(0.058, 0.082, 0.050) * (1 + 0.13 * np.clip(n90, -2, 2) + 0.08 * np.clip(n25, -2, 2) + 0.030 * np.clip(gb, -2, 2) + 0.05 * np.clip(n30, -2, 2)
                                             + 0.10 * (c1 - 1))[..., None]
        worn = sm(0.2, 1.8, 0.8 * n90 + 0.5 * n30 + 0.5 * gb) * 0.30                          # starta, zmatowiała farba
        green = mix(green, rgb(0.098, 0.112, 0.084) * tone[..., None], worn)
        drip = sm(0.9, 2.1, s.noise(0.030, 19, 2, 0.9)) * np.exp(-(LAMP - y) / 0.8) * sm(-0.2, 1.2, n90)      # brud spływa z paska
        green = green * (1 - 0.35 * drip - 0.16 * sm(0.4, 2.0, n30 + 0.5 * n08))[..., None]
        hand = np.exp(-((y - 1.18 - 0.05 * n90) / 0.22) ** 2) * np.clip(0.4 + 0.5 * n25, 0, 1)
        green = green * (1 - 0.30 * hand)[..., None]
        alb = mix(alb, green, paint)
        alb = mix(alb, rgb(0.016, 0.022, 0.018) * (1 + 0.2 * n08)[..., None], strip)
        rough = rough + (0.42 + 0.22 * worn + 0.05 * np.clip(gb, -2, 2) + 0.12 * hand - rough) * np.maximum(paint, strip)
        alb = mix(alb, rgb(0.235, 0.205, 0.135) * np.clip(0.6 + 0.4 * c1, 0.6, 1.3)[..., None], old)
        rough = rough + (0.7 - rough) * old
    alb = mix(alb, plain * (0.86 if low else 0.80), peel)
    rough = rough + (0.92 - rough) * peel
    cem = rgb(0.128, 0.126, 0.118) * np.clip(0.45 + 0.55 * lum2, 0.4, 1.5)[..., None] * (1 + 0.08 * np.clip(n30, -2, 2))[..., None]
    alb = mix(alb, cem, FIX)
    rough = rough + (0.93 - rough) * FIX
    if low:
        # wilgoć od podłogi: ciemny, zabrudzony pas, nad nim wykwit soli
        hd = 0.30 + 0.16 * np.clip(n90, -1.5, 2.0) + 0.05 * n30 - y
        damp = sm(-0.10, 0.22, hd) * 0.75
        alb = alb * (1 - 0.50 * damp)[..., None]
        salt = np.clip(np.exp(-((hd + 0.04) / 0.045) ** 2) * sm(-0.2, 1.3, n30 + 0.7 * n08) * (0.55 + 0.45 * sm(0, 1, n01)), 0, 1)
        alb = mix(alb, rgb(0.300, 0.295, 0.275), 0.50 * salt)
        rough = rough + (0.95 - rough) * 0.8 * salt
        splash = np.exp(-y / 0.10) * np.clip(0.75 + 0.3 * n08, 0, 1)
        alb = mix(alb, rgb(0.050, 0.044, 0.036), 0.75 * splash)
        rough = rough + (0.9 - rough) * splash
        alb = mix(alb, rgb(0.130, 0.058, 0.026), np.clip(0.75 * RUST * (1 - peel), 0, 1))

    # narzut i cegła
    sand = np.clip(0.35 + 0.65 * lum2 + 0.10 * n01, 0.35, 1.7)
    base = rgb(0.168, 0.148, 0.120) * (sand * (1 + 0.10 * np.clip(n30, -2, 2)))[..., None]
    fresh = np.exp(-np.maximum(dc, 0) / 0.006)                                                # świeży przełom gładzi jest jaśniejszy
    base = mix(base, rgb(0.300, 0.288, 0.262) * np.ones_like(base), 0.65 * fresh)
    alb = mix(alb, base, k1)
    rough = rough + (0.96 - rough) * k1
    br = lin(pick(cegla, wu, wv)) * 0.80
    res = np.clip(sm(0.3, 1.5, 0.8 * n08 + 0.6 * n30 + 1.3 * np.exp(-np.maximum(db, 0) / 0.05)) * np.exp(-np.maximum(db, 0) / 0.35), 0, 1)   # resztki narzutu
    br = mix(br, rgb(0.185, 0.166, 0.138) * sand[..., None], 0.62 * res * (0.45 + 0.55 * joint))
    br = br * (1 + 0.10 * np.clip(n90, -2, 2))[..., None]
    if low:
        br = br * (1 - 0.45 * damp)[..., None]
        br = mix(br, rgb(0.270, 0.262, 0.245), 0.35 * salt)
    br = mix(br, br * rgb(0.60, 0.54, 0.48), 0.8 * runs)
    br = mix(br, br * rgb(0.50, 0.48, 0.48), 0.6 * soot)
    alb = mix(alb, br, k2)
    rough = rough + (np.clip(wo[..., 1], 0.75, 1.0) - rough) * k2
    alb = mix(alb, rgb(0.022, 0.020, 0.018) * np.ones_like(alb), np.clip(0.80 * line * (1 - 0.5 * k1) + 0.95 * HOLE, 0, 1))

    # wieniec: beton z deskowania, rdza z wyłomów
    con = rgb(0.150, 0.148, 0.140) * (np.clip(0.45 + 0.55 * pick(conc, X / 1.6, Y / 1.6).mean(-1), 0.4, 1.5) * (1 + 0.10 * np.clip(n90, -2, 2)
                                      + 0.06 * np.sign(np.mod(y - top, BAND) - BAND / 2)))[..., None]
    con = mix(con, con * rgb(0.55, 0.52, 0.48), np.clip(0.5 * soot + 0.6 * sm(0.5, 2.0, s.noise(0.07, 17, 2, 0.8)), 0, 1))
    con = mix(con, rgb(0.185, 0.180, 0.168) * sand[..., None], chipb * 0.8)
    con = mix(con, rgb(0.120, 0.055, 0.026) * np.ones_like(con), np.clip(0.8 * chipb * sm(0.6, 1.4, n08), 0, 1))
    con = mix(con, rgb(0.03, 0.028, 0.025) * np.ones_like(con), 0.85 * sm(0.012, 0.005, HH - Y))
    alb = mix(alb, con, band)
    rough = rough + (0.92 - rough) * band
    alb = alb * ((0.45 + 0.55 * ao) * (1 - 0.42 * shade))[..., None]
    log(f"{kind}: AO {ao.mean():.2f}, jasność ściany {alb.mean():.3f}, tynk {wall.mean():.3f}, cegła {br.mean():.3f}" + (f", lamperia {green.mean():.3f}" if low else ""))

    # ------------------------------------------------------------ normalne: brzegi złagodzone, żeby niski snop nie robił z nich sznura
    Hs = gauss(H, (1.2, 1.2)) + 0.00040 * np.clip(gauss(c1, (0.8, 0.8)) - 1, -1, 1) * (1 - 0.6 * paint) * (1 - k2) * (1 - band)
    g_x, g_y = (np.roll(Hs, -1, 1) - np.roll(Hs, 1, 1)) / (2 * DX), -np.gradient(Hs, DX, axis=0)
    st = np.hypot(g_x, g_y)
    k = np.where(st > 0.45, (0.45 + 0.75 * np.tanh((st - 0.45) / 0.75)) / np.maximum(st, 1e-6), 1.0)
    b = (k2 * (1 - band)) * sm(0.004, 0.012, db)                                              # w ubytku normalna ze skanu cegły
    nor = np.stack([-g_x * k * (1 - 0.7 * b) + wn[..., 0] / np.maximum(wn[..., 2], 0.2) * b, -g_y * k * (1 - 0.7 * b) + wn[..., 1] / np.maximum(wn[..., 2], 0.2) * b,
                    np.ones_like(H)], -1)

    def down(a):
        return a.reshape(TH, SS, NX // SS, SS, 3).astype(np.float32).mean((1, 3))

    T_ALB, T_N = srgb(down(alb)), down(nor)
    T_N = T_N / np.linalg.norm(T_N, axis=-1, keepdims=True) * 0.5 + 0.5
    T_ORM = down(np.stack([ao * (1 - 0.35 * shade), np.clip(rough, 0.3, 0.98), np.zeros_like(H)], -1))

    # ------------------------------------------------------------ siatka: pole co 11 mm, uproszczone
    ST = 4
    geo = gauss(np.where(k2 > 0.5, BRICK - 0.001, np.where(HOLE > 0.3, FACE, H)), (2.2, 2.2))   # rowki cegły i dziury są tylko w normalnych
    gxn, gyn = TW * SS // ST, NY // ST
    for m, tag in enumerate(MODS):
        gx, gy = np.arange(gxn + 1) * ST, np.arange(gyn + 1) * ST                               # gy od góry
        GX, GY = np.meshgrid(gx, gy, indexing="ij")
        Z = ndimage.map_coordinates(geo, [np.clip(GY.ravel() - 0.5, 0, NY - 1), np.mod(GX.ravel() + m * TW * SS - 0.5, NX)], order=1, mode="grid-wrap").reshape(GX.shape)
        P = np.stack([GX * DX, HH - GY * DX, Z], -1).reshape(-1, 3).astype(np.float32)
        a, b = GX.shape
        i = np.arange(a * b).reshape(a, b)
        qd = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
        F = np.concatenate([qd[:, [0, 1, 2]], qd[:, [0, 2, 3]]]).astype(np.int32)
        P[:, 2] *= 3.0                                                                       # rzeźba liczy się bardziej niż długość oczek
        v, fc = fast_simplification.simplify(P, F, target_reduction=1.0 - TRIS / len(F), agg=7)
        v = v.astype(np.float64)
        v[:, 2] = np.minimum(v[:, 2] / 3.0, -0.0003)
        for c, lo, hi, o in ((0, 0.0, L, 0.003), (1, 0.0, HH, 0.0)):                         # brzegi modułu równo, zakład 3 mm na sąsiada
            v[:, c] = np.where(v[:, c] < lo + 0.006, lo - o, np.where(v[:, c] > hi - 0.006, hi + o, v[:, c]))
        nz = np.cross(v[fc[:, 1]] - v[fc[:, 0]], v[fc[:, 2]] - v[fc[:, 0]])[:, 2]
        fc = np.where((nz < 0)[:, None], fc[:, [0, 2, 1]], fc)[np.abs(nz) > 1e-9]
        uv = np.stack([v[:, 0] / L, np.clip(v[:, 1] / HH, 0.5 / TH, 1 - 0.5 / TH)], -1)
        mesh = trimesh.Trimesh(vertices=v.astype(np.float32), faces=fc, vertex_normals=np.tile(rgb(0, 0, 1), (len(v), 1)), process=False,
                               visual=trimesh.visual.TextureVisuals(uv=uv, material=trimesh.visual.material.PBRMaterial(name="plaster")))
        scn = trimesh.Scene()
        scn.add_geometry(mesh, geom_name="skin", node_name="skin")
        key = f"rs_plaster_{kind}_{tag}"
        scn.export(os.path.join(A.out, key + ".glb"))
        cut = slice(m * TW, (m + 1) * TW)
        for name, im in (("albedo.jpg", T_ALB), ("osn.png", T_N), ("orm.jpg", T_ORM)):
            kw = dict(quality=95, subsampling=0) if name.endswith("jpg") else dict(optimize=True)
            Image.fromarray((np.clip(im[:, cut], 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(A.out, f"{key}_{name}"), **kw)
        log(f"[{kind}_{tag}] {len(fc)} trójkątów, z {v[:, 2].min():.4f}…{v[:, 2].max():.4f}, tekstura {TW}x{TH}")


os.makedirs(A.out, exist_ok=True)
for kind_ in ("low", "up"):
    if A.only in ("", kind_):
        build(kind_)
