"""Tekstury wyposażenia strzelnicy: `prototype/art/world3d/range/rk_<nazwa>_{albedo,normal,orm}.png|jpg` (czyta je `range_dress.gd`).

Uruchomienie (z korzenia repo, zwykły Python z numpy, Pillow i scipy):
    python prototype/tools/range_tex.py [--src=art_src/world/polyhaven/tex] [--size=1024]

Skany CC0 z Poly Haven przeliczone na barwy strzelnicy (`green_metal_rust` — szafa i oprawy, `rusty_metal_02` — biała farba na stali,
`rusty_metal_sheet` — goła blacha kulochwytu, `rough_wood` — kantówka, `wood_table_worn` — sklejka, `concrete_wall_006` — beton stropu i drobna
faktura ścian) i liczone: płyta wiórowo-cementowa (wygłuszenie: splątane pasma wełny drzewnej), płótno worków, piasek i ocynk. Kafelkują się
w obu osiach; skala w metrach jest w `range_dress.gd` (`TEX`). `--only=sand,zinc` liczy tylko wybrane.
Po zmianie: import, `tools/tex_vram.py`, import.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OPT = dict(a[2:].split("=", 1) for a in sys.argv[1:] if a.startswith("--") and "=" in a)
SRC = OPT.get("src", os.path.join(ROOT, "art_src", "world", "polyhaven", "tex"))
SIZE = int(OPT.get("size", "1024"))
OUT = os.path.join(ROOT, "prototype", "art", "world3d", "range")
rng = np.random.default_rng(1987)


def load(tid, kind, gray=False):
    im = Image.open(os.path.join(SRC, tid, f"{tid}_{kind}_2k.jpg")).convert("L" if gray else "RGB").resize((SIZE, SIZE), Image.LANCZOS)
    return np.asarray(im, np.float32) / 255.0


def save(name, alb, nrm, orm):
    for kind, a in (("albedo", alb), ("normal", nrm), ("orm", orm)):
        Image.fromarray((np.clip(a, 0.0, 1.0) * 255.0 + 0.5).astype(np.uint8)).save(os.path.join(OUT, f"rk_{name}_{kind}.jpg"), quality=93, subsampling=0)
    print(name, "albedo", np.round(alb.reshape(-1, 3).mean(0), 3), "szorstkość", round(float(orm[..., 1].mean()), 2))


def luma(a):
    return (a @ np.array([0.30, 0.59, 0.11], np.float32))[..., None]


def tone(a, sat, mul, gamma=1.0):
    """Nasycenie, mnożnik barwy i kontrast wokół średniej."""
    g = luma(a)
    a = g + (a - g) * sat
    m = a.reshape(-1, 3).mean(0)
    return np.clip(m + (a - m) * gamma, 0.0, 1.0) * np.asarray(mul, np.float32)


def scan(name, tid, sat, mul, gamma=1.0, rough=1.0, metal=1.0):
    if os.path.exists(os.path.join(SRC, tid, f"{tid}_arm_2k.jpg")):
        arm = load(tid, "arm")
    else:                                          # skan bez paczki ARM: osobne mapy albo rdza z barwy (rdza matowa, reszta to farba)
        d = load(tid, "diff")
        rust = np.clip((d[..., 0] - d[..., 2]) * 2.2, 0.0, 1.0)
        rgh = load(tid, "rough", True) if os.path.exists(os.path.join(SRC, tid, f"{tid}_rough_2k.jpg")) else 0.42 + 0.5 * rust
        arm = np.dstack([1.0 - 0.25 * rust, rgh, np.zeros_like(rust)])
    has = os.path.exists(os.path.join(SRC, tid, f"{tid}_nor_gl_2k.jpg"))
    nrm = load(tid, "nor_gl") if has else normal(ndimage.gaussian_filter(load(tid, "disp", True), 0.7, mode="wrap"), 14.0)
    arm[..., 1] = np.clip(arm[..., 1] * rough, 0.0, 1.0)
    arm[..., 2] *= metal
    save(name, tone(load(tid, "diff"), sat, mul, gamma), nrm, arm)


def normal(h, k):
    """Mapa normalnych (OpenGL) z wysokości h w pikselach, z zawijaniem."""
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * k
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * k
    n = np.dstack([-gx, gy, np.ones_like(h)])
    return n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5


def wrap_line(draw, pts, fill, width):
    for ox in (-SIZE, 0, SIZE):
        for oy in (-SIZE, 0, SIZE):
            q = pts + (ox, oy)
            if q[:, 0].max() > -8 and q[:, 0].min() < SIZE + 8 and q[:, 1].max() > -8 and q[:, 1].min() < SIZE + 8:
                draw.line([tuple(p) for p in q], fill=fill, width=width, joint="curve")


def woodwool():
    """Płyta wiórowo-cementowa: pasma wełny drzewnej 3–4 mm w zaczynie, kafel 0,6 m."""
    hgt, col = Image.new("F", (SIZE, SIZE), 0.0), Image.new("RGB", (SIZE, SIZE), (58, 54, 48))
    dh, dc = ImageDraw.Draw(hgt), ImageDraw.Draw(col)
    n = 5200
    for i in range(n):
        t = i / n
        p, a, bend = rng.uniform(0, SIZE, 2), rng.uniform(0, 2 * np.pi), rng.normal(0.0, 0.05)
        pts = [p]
        for _ in range(int(rng.integers(8, 22))):
            a += bend + rng.normal(0.0, 0.03)
            pts.append(pts[-1] + 9.0 * np.array([np.cos(a), np.sin(a)]))
        pts, w = np.array(pts), int(rng.integers(4, 8))
        g = rng.uniform(0.72, 1.0) * (0.45 + 0.55 * t)
        c = np.array([176, 166, 146]) * g * (1.0 if rng.random() > 0.12 else 0.8) + rng.normal(0, 4, 3)
        wrap_line(dc, pts, tuple(int(np.clip(v, 0, 255)) for v in c), w)
        wrap_line(dh, pts, float(0.15 + 0.85 * t), w)
        wrap_line(dh, pts, float(0.19 + 0.85 * t), max(w - 3, 1))
    h = np.asarray(hgt, np.float32)
    h = ndimage.gaussian_filter(h, 0.8, mode="wrap")
    ao = np.clip(1.0 - 2.2 * (ndimage.gaussian_filter(h, 9.0, mode="wrap") - h), 0.25, 1.0)
    alb = ndimage.gaussian_filter(np.asarray(col, np.float32) / 255.0, (0.6, 0.6, 0.0), mode="wrap") * (0.55 + 0.45 * ao[..., None])
    stain = ndimage.gaussian_filter(rng.normal(0, 1, (SIZE, SIZE)), SIZE * 0.09, mode="wrap")
    alb *= (0.92 + 0.10 * stain / np.abs(stain).max())[..., None]
    save("woodwool", alb, normal(h, 5.0), np.dstack([ao, np.full_like(h, 0.95), np.zeros_like(h)]))


def sack():
    """Płótno worków z piaskiem: splot 4 mm o nierównej nitce, kafel 0,25 m."""
    n = 64
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE * n
    wob = [ndimage.gaussian_filter(rng.normal(0, 1, (SIZE, SIZE)).astype(np.float32), 14, mode="wrap") for _ in range(2)]
    x, y = x + 9.0 * wob[0], y + 9.0 * wob[1]
    ix, iy = np.floor(x), np.floor(y)
    fx, fy = x - ix - 0.5, y - iy - 0.5
    over = ((ix + iy) % 2) == 0
    thick = 0.8 + 0.35 * rng.random((n * 2 + 8, 2)).astype(np.float32)
    a = np.sqrt(np.clip(1.0 - (2.0 * fx / thick[(ix % n).astype(int), 0]) ** 2, 0, 1)) * (0.72 + 0.28 * np.cos(np.pi * fy))      # osnowa
    b = np.sqrt(np.clip(1.0 - (2.0 * fy / thick[(iy % n).astype(int), 1]) ** 2, 0, 1)) * (0.72 + 0.28 * np.cos(np.pi * fx))      # wątek
    h = np.where(over, np.maximum(a, 0.55 * b), np.maximum(b, 0.55 * a))
    ao = np.clip(0.35 + 0.75 * h, 0, 1)
    dirt = ndimage.gaussian_filter(rng.normal(0, 1, (SIZE, SIZE)), SIZE * 0.07, mode="wrap")
    dirt = 0.5 + 0.5 * dirt / np.abs(dirt).max()
    fib = rng.normal(0, 0.035, (SIZE, SIZE))
    alb = np.array([0.40, 0.345, 0.25], np.float32) * ((0.55 + 0.5 * h + fib) * (0.78 + 0.3 * dirt))[..., None]
    save("sack", alb, normal(ndimage.gaussian_filter(h, 0.8, mode="wrap"), 3.2), np.dstack([ao, np.full_like(h, 0.94), np.zeros_like(h)]))


def noise(sigma, a=0.0, b=1.0):
    """Gładki szum z zawijaniem o rozmiarze plam `sigma` (część kafla), przeskalowany do a…b."""
    n = ndimage.gaussian_filter(rng.normal(0, 1, (SIZE, SIZE)).astype(np.float32), SIZE * sigma, mode="wrap")
    n = (n - n.min()) / (n.max() - n.min())
    return a + (b - a) * n


def high(a, sigma):
    return a - ndimage.gaussian_filter(a, (sigma, sigma) + (0,) * (a.ndim - 2), mode="wrap")


def concrete():
    """Beton stropu i belek z szalunku z desek 0,2 m: skan `concrete_wall_006` bez rudego odcienia, uskoki i mleczko na stykach desek; kafel 2 m."""
    d = load("concrete_wall_006", "diff")
    h = load("concrete_wall_006", "disp", True)
    n = 10
    y, x = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32) / SIZE
    row = np.floor(y * n).astype(int) % n
    f = y * n - np.floor(y * n)
    step = rng.uniform(-1.0, 1.0, n)[row]
    grain = np.stack([ndimage.gaussian_filter(rng.normal(0, 1, (SIZE, SIZE)), (1.0, 45.0), mode="wrap") for _ in range(1)])[0]
    grain /= np.abs(grain).max()
    edge = np.minimum(f, 1.0 - f) / n * 2.0 * 1000.0                                              # mm od styku desek
    fin = np.exp(-(edge / 2.2) ** 2) * noise(0.02, 0.25, 1.0)
    end = np.abs(((x - rng.random(n)[row] + 0.5) % 1.0) - 0.5) * 2000.0
    fin = np.maximum(fin, np.exp(-(end / 2.2) ** 2) * noise(0.02, 0.1, 0.8))
    hh = 9.0 * high(h, 40) + 0.55 * step + 0.30 * grain + 1.1 * fin
    a = tone(d, 0.30, (1.0, 0.99, 0.96), 0.85)
    a = a - 0.65 * (ndimage.gaussian_filter(a, (90, 90, 0), mode="wrap") - a.reshape(-1, 3).mean(0))      # duże plamy skanu powtarzały się co 2 m
    a = a / a.reshape(-1, 3).mean(0) * np.array([0.37, 0.36, 0.34])
    a = a * (1.0 + 0.07 * step + 0.05 * grain - 0.12 * fin)[..., None] * noise(0.08, 0.86, 1.12)[..., None]
    ao = np.clip(1.0 + 1.4 * high(h, 12), 0.55, 1.0)
    save("concrete", a, normal(ndimage.gaussian_filter(hh, 0.8, mode="wrap"), 2.6), np.dstack([ao, np.clip(0.84 + 0.1 * grain, 0, 1), np.zeros_like(ao)]))


def detail():
    """Drobna faktura na wypalone ściany i posadzkę (z bliska mają 180 pikseli na metr): x i y normalnej, w B jasność wokół 0,5; kafel 0,9 m."""
    d = luma(load("concrete_wall_006", "diff"))[..., 0]
    h = high(load("concrete_wall_006", "disp", True), 24)
    pits = ndimage.gaussian_filter((rng.random((SIZE, SIZE)) > 0.9994).astype(np.float32), 1.6, mode="wrap")
    g = ndimage.gaussian_filter(rng.normal(0, 1, (SIZE, SIZE)).astype(np.float32), 1.1, mode="wrap")
    nrm = normal(14.0 * h - 10.0 * pits + 0.35 * g, 2.0)
    b = 0.5 + 2.1 * high(d, 20) + 0.05 * g - 1.6 * pits
    Image.fromarray((np.clip(np.dstack([nrm[..., 0], nrm[..., 1], b]), 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "rk_detail.png"))


def target():
    """Arkusz tarczy 45 × 60 cm: kremowy papier, czarne pole, pierścienie 1–10 z cyframi, zagięcia po złożeniu na cztery i zabrudzone brzegi."""
    k, w, h = 2, 1536, 2048
    im = Image.new("RGB", (w * k, h * k), (222, 213, 188))
    d = ImageDraw.Draw(im)
    cx, cy, ring = w * k * 0.5, h * k * 0.45, w * k * 0.045
    font = ImageFont.truetype(os.path.join(ROOT, "prototype", "art", "fonts", "IBMPlexSansCondensed-SemiBold.ttf"), int(ring * 0.62))
    ink, pap = (22, 21, 20), (222, 213, 188)
    for i in range(10, 0, -1):
        r = i * ring
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=ink if i <= 6 else pap, outline=pap if i <= 6 else ink, width=3 * k)
    d.line((cx - ring * 0.35, cy, cx + ring * 0.35, cy), fill=pap, width=2 * k)
    d.line((cx, cy - ring * 0.35, cx, cy + ring * 0.35), fill=pap, width=2 * k)
    for i in range(1, 10):                                                      # cyfra pierścienia w czterech kierunkach
        r = (10 - i + 0.5) * ring
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            d.text((cx + dx * r, cy + dy * r), str(i), font=font, fill=pap if 10 - i < 6 else ink, anchor="mm")
    small = ImageFont.truetype(os.path.join(ROOT, "prototype", "art", "fonts", "IBMPlexMono-Medium.ttf"), int(ring * 0.5))
    for i in range(5):                                                          # tabelka wyników u dołu
        y = h * k * (0.945 - 0.0 * i)
        d.rectangle((w * k * (0.12 + 0.155 * i), y - ring * 0.42, w * k * (0.12 + 0.155 * i + 0.14), y + ring * 0.42), outline=ink, width=2 * k)
        d.text((w * k * (0.135 + 0.155 * i), y), str(i + 1), font=small, fill=ink, anchor="lm")
    a = np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255.0
    n = lambda s: (lambda q: (q - q.mean()) / q.std())(ndimage.gaussian_filter(rng.normal(0, 1, (h, w)).astype(np.float32), s))
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    fold = np.exp(-(np.abs(x - w * 0.503 - 3 * n(60)) / 5.0)) + np.exp(-(np.abs(y - h * 0.498 - 3 * n(60)) / 5.0))
    edge = np.clip(1.0 - np.minimum.reduce([x, y, w - 1 - x, h - 1 - y]) / 90.0 + 0.25 * n(24), 0, 1)
    a *= (1.0 + 0.018 * n(1.2) + 0.018 * n(70) - 0.10 * np.clip(fold, 0, 1))[..., None]
    a *= 1.0 - edge[..., None] * np.array([0.08, 0.13, 0.22])
    hh = 0.25 * n(1.5) + 2.2 * n(90) * 3.0 + 1.8 * np.clip(fold, 0, 1)
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "rk_target_albedo.jpg"), quality=93, subsampling=0)
    Image.fromarray((np.clip(normal(hh, 0.8), 0, 1) * 255 + 0.5).astype(np.uint8)).resize((w // 2, h // 2), Image.LANCZOS).save(os.path.join(OUT, "rk_target_normal.jpg"), quality=93)


def sand():
    """Piasek wału: ziarno, drobne zmarszczki i przesiany pył z ołowiem; kafel 1 m."""
    g = rng.normal(0, 1, (SIZE, SIZE)).astype(np.float32)
    fine, mid = ndimage.gaussian_filter(g, 0.9, mode="wrap"), ndimage.gaussian_filter(rng.normal(0, 1, (SIZE, SIZE)), 5.0, mode="wrap")
    fine, mid = fine / fine.std(), mid / mid.std()
    big = noise(0.03, -1.0, 1.0)
    peb = ndimage.maximum_filter((rng.random((SIZE, SIZE)) > 0.9997).astype(np.float32), footprint=np.hypot(*np.mgrid[-4:5, -4:5]) < 4.2, mode="wrap")
    h = 0.5 * fine + 0.8 * mid + 9.0 * big + 2.5 * ndimage.gaussian_filter(peb, 1.2, mode="wrap")
    alb = np.array([0.40, 0.355, 0.285], np.float32) * (0.95 + 0.07 * fine + 0.02 * mid + 0.05 * big)[..., None]
    alb = alb * (1.0 - peb[..., None]) + peb[..., None] * np.array([0.30, 0.28, 0.25]) * noise(0.004, 0.6, 1.3)[..., None]
    ao = np.clip(0.92 + 0.10 * mid, 0.5, 1.0)
    save("sand", alb, normal(h, 0.55), np.dstack([ao, np.full_like(ao, 0.96), np.zeros_like(ao)]))


def felt():
    """Filc na ławie i w szafie: zbite włókna, przetarcia i ślady oleju; kafel 0,4 m."""
    f = sum(ndimage.gaussian_filter(rng.normal(0, 1, (SIZE, SIZE)).astype(np.float32), s, mode="wrap") * k for s, k in (((0.7, 3.5), 3.0), ((3.5, 0.7), 3.0), ((2.0, 2.0), 3.0)))
    f /= f.std()
    worn, oil = noise(0.08), noise(0.05) ** 5
    alb = np.array([0.135, 0.165, 0.105], np.float32) * (0.82 + 0.13 * f + 0.55 * worn ** 2)[..., None] * (1.0 - 0.6 * oil)[..., None]
    save("felt", alb, normal(f, 0.55), np.dstack([np.clip(0.9 + 0.08 * f, 0, 1), 0.96 - 0.35 * oil, np.zeros_like(f)]))


def zinc():
    """Blacha ocynkowana kanału: kryształy cynku 1–3 cm, smugi i biały nalot; kafel 0,6 m."""
    p = rng.uniform(0, SIZE, (900, 2))
    q = np.vstack([p + (ox, oy) for ox in (-SIZE, 0, SIZE) for oy in (-SIZE, 0, SIZE)])
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    w = 5.0 * (noise(0.01) - 0.5), 5.0 * (noise(0.01) - 0.5)
    k = cKDTree(q).query(np.dstack([y + w[0], x + w[1]]).reshape(-1, 2))[1].reshape(SIZE, SIZE) % 900
    v = rng.uniform(-1, 1, 900)[k]
    dust = noise(0.02) ** 2                  # metaliczność prawie stała: w tunelu nie ma odbić, więc czysty metal wychodził czarnymi chmurami
    alb = np.array([0.45, 0.46, 0.465]) * (1.0 + 0.045 * v + 0.08 * dust)[..., None]
    save("zinc", alb, normal(ndimage.gaussian_filter(0.4 * v, 1.0, mode="wrap"), 1.0), np.dstack([np.ones_like(v), np.clip(0.46 + 0.07 * v + 0.12 * dust, 0, 1), 0.52 - 0.08 * dust]))


os.makedirs(OUT, exist_ok=True)
JOBS = {
    "green": lambda: scan("green", "green_metal_rust", 0.75, (1.05, 1.0, 0.95), 1.1),
    "white": lambda: scan("white", "rusty_metal_02", 0.30, (1.02, 1.0, 0.94), 0.30),
    "steel": lambda: scan("steel", "rusty_metal_sheet", 0.42, (0.74, 0.72, 0.70), 1.15, rough=0.9),
    "timber": lambda: scan("timber", "rough_wood", 1.0, (1.20, 1.02, 0.80), 1.0),
    "ply": lambda: scan("ply", "wood_table_worn", 0.62, (1.45, 1.35, 1.15), 0.8, rough=1.1),
    "woodwool": woodwool, "sack": sack, "concrete": concrete, "detail": detail, "sand": sand, "zinc": zinc, "felt": felt, "target": target,
}
for name in OPT["only"].split(",") if "only" in OPT else JOBS:
    rng = np.random.default_rng([1987, list(JOBS).index(name)])      # ta sama tekstura niezależnie od kolejności
    JOBS[name]()
