"""Posadzka hal (1.2, 1.3, B1, kryjówka): cztery moduły po 6 m z płyt betonowych, każdy z siatką i jednym kompletem tekstur.

Płyty 3 × 2,3 m ze spoinami zalanymi masą, obtłuczone brzegi i narożniki, pęknięcia na co trzeciej płycie, ubytki wylewki z odsłoniętym
kruszywem, łaty, ślady po kotwach maszyn, olej, zacieki i miał pod ścianą. Rzeźba ma do 3 cm i tylko się cofa: na linii kafla stoją postacie.
Próba z siatką co 2 cm i szumem w shaderze kosztowała do 0,9 ms w 4K, więc tu wszystko jest wypalone, a siatka ma parę tysięcy trójkątów.

Układ jak w grze: x wzdłuż hali, y = 0 na linii kafla, z od muru (−2,4) do przekroju (5,6). Moduły a–d są kolejnymi kawałkami jednego pasa
okresowego 24 m, granica modułu wypada w spoinie.

Użycie: python floor_gen.py <katalog wyjściowy> --scans art_src/world/polyhaven/tex   (ok. 2,5 min; środowisko: requirements.txt)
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
from numba import njit
from PIL import Image, ImageDraw
from scipy import ndimage

ap = argparse.ArgumentParser()
ap.add_argument("out")
ap.add_argument("--scans", required=True)
ap.add_argument("--seed", type=int, default=1987)
A = ap.parse_args()

L, MODS = 6.0, "abcd"                              # długość modułu (m)
TW, TH, SX, SZ = 1280, 1140, 2, 3                  # tekstura modułu; nadpróbkowanie (w głąb kadru podłoga jest skrócona, stąd mniej wierszy)
DX = L / (TW * SX)                                 # m na próbkę
NX, NZ = TW * SX * len(MODS), TH * SZ
PER = L * len(MODS)
Z0 = -2.405
Z1 = Z0 + NZ * DX                                  # 5,611: centymetr przed przekrojem (`Level3D.SHELL_Z`)
PX = 3.0                                           # rozstaw spoin poprzecznych
JZ = (-0.80, 1.52, 3.84)                           # spoiny podłużne: żadna nie biegnie pod stopami (z = 0)
WALL = -2.10                                       # lico ściany tylnej (`Building3D.BACK`)
SKIRT = 0.07                                       # m: fartuch pod przednią krawędzią
TRIS = 5200                                        # trójkątów na moduł
t0 = time.time()
rng = np.random.default_rng(A.seed)


def log(msg):
    print(f"[{time.time() - t0:5.1f} s] {msg}", flush=True)


def lin(c):
    c = np.asarray(c, np.float32)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.power(c, 1 / 2.4) - 0.055)


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(m, seed, octaves=3, mz=None):
    """Szum okresowy wzdłuż x: odchylenie 1, plamy ok. `m` metrów (w głąb `mz`)."""
    out = np.zeros((NZ, NX), np.float32)
    r = np.random.default_rng(A.seed * 1000 + seed)
    for o in range(octaves):
        cx, cz = max(1.0, m / DX / 2 ** o), max(1.0, (mz or m) / DX / 2 ** o)
        gw, gh = max(4, int(round(NX / cx))), int(math.ceil(NZ / cz)) + 3
        g = r.standard_normal((gh, gw)).astype(np.float32)
        yy, xs = np.arange(NZ, dtype=np.float32) / cz + 0.5, np.arange(NX, dtype=np.float32) * gw / NX
        a, b = np.floor(yy).astype(int), np.floor(xs).astype(int)
        fy, fx = yy - a, xs - b
        fy, fx = (fy * fy * (3 - 2 * fy))[:, None], fx * fx * (3 - 2 * fx)
        b1 = (b + 1) % gw
        lo, hi = g[a][:, b] * (1 - fx) + g[a][:, b1] * fx, g[a + 1][:, b] * (1 - fx) + g[a + 1][:, b1] * fx
        out += (lo * (1 - fy) + hi * fy) * 0.55 ** o
    return (out - out.mean()) / out.std()


def scan(name):
    f = glob.glob(os.path.join(A.scans, "**", f"{name}_diff*"), recursive=True)
    if not f:
        sys.exit(f"brak skanu {name} w {A.scans}")
    return lin(np.asarray(Image.open(f[0]).convert("RGB")).astype(np.float32) / 255.0)


def pick(img, u, v):
    h, w = img.shape[:2]
    return img[np.mod((v * h).astype(np.int64), h), np.mod((u * w).astype(np.int64), w)]


def gauss(a, s):
    return ndimage.gaussian_filter(a, s, mode=("nearest", "wrap"))


def grad_n(H):
    """Normalna (x, y w górę, z) z pola wysokości, okresowo wzdłuż x."""
    n = np.stack([(np.roll(H, 1, 1) - np.roll(H, -1, 1)) / (2 * DX), np.ones_like(H), -np.gradient(H, DX, axis=0)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


# ---------------------------------------------------------------- kamyki

@njit(cache=True, fastmath=True)
def drop(H, ID, cx, cz, R, n, d, num, y0, dx, flat, wrap_z):
    """Wypukły kamień (płaszczyzny n·p = d) ze środkiem na wysokości `y0`; `flat` — ścięty na y = 0 (kruszywo w przełomie)."""
    h, w = H.shape
    r = int(R / dx) + 1
    iz, ix = int(cz), int(cx)
    for jz in range(iz - r, iz + r + 1):
        if not wrap_z and (jz < 0 or jz >= h):
            continue
        pz = (jz - cz) * dx
        for jx in range(ix - r, ix + r + 1):
            px = (jx - cx) * dx
            hi, lo = 1e9, -1e9
            for k in range(n.shape[0]):
                q = d[k] - n[k, 0] * px - n[k, 2] * pz
                if n[k, 1] > 1e-4:
                    hi = min(hi, q / n[k, 1])
                elif n[k, 1] < -1e-4:
                    lo = max(lo, q / n[k, 1])
                elif q < 0.0:
                    hi = -1e9
                    break
            if hi <= lo:
                continue
            y = y0 + hi
            if flat and y > 0.0:
                if y0 + lo > 0.0:
                    continue
                y = 0.0
            if y > H[jz % h, jx % w]:
                H[jz % h, jx % w] = y
                ID[jz % h, jx % w] = num


def rock(s):
    k = 12
    n = rng.standard_normal((k, 3))
    n = np.concatenate([n, [[0, 1, 0], [0, -1, 0], [1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1]]])
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    d = np.concatenate([rng.uniform(0.58, 0.88, k), np.full(6, 0.94)])
    sc = np.array([rng.uniform(0.8, 1.3), rng.uniform(0.5, 0.8), rng.uniform(0.7, 1.1)]) * s
    n = n / sc
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    return (n / ln).astype(np.float32), (d / ln[:, 0]).astype(np.float32), float(sc.max())


PAL = np.array([(0.200, 0.190, 0.176), (0.150, 0.130, 0.110), (0.098, 0.098, 0.100), (0.290, 0.272, 0.245), (0.160, 0.112, 0.082)], np.float32)
COL = [np.zeros(3, np.float32)]


def colour():
    COL.append(PAL[rng.choice(len(PAL), p=(0.40, 0.22, 0.18, 0.12, 0.08))] * rng.uniform(0.75, 1.2))
    return len(COL) - 1


# kafel przełomu betonu 1,5 m: kruszywo ścięte na równo, zaprawa między nim
AN = int(round(1.5 / DX))
AH, AI = np.full((AN, AN), -0.0035, np.float32), np.zeros((AN, AN), np.int32)
for s0, s1, dens in ((0.009, 0.016, 900), (0.005, 0.009, 4200), (0.003, 0.005, 9000)):
    for i in range(int(2.25 * dens)):
        pn, pd, R = rock(rng.uniform(s0, s1))
        drop(AH, AI, rng.uniform(0, AN), rng.uniform(0, AN), R, pn, pd, len(COL), rng.uniform(-0.011, 0.001), DX, True, True)
        colour()
log(f"kruszywo {AN}x{AN}, {len(COL)} ziaren")

# ---------------------------------------------------------------- płyty i spoiny
zz = (Z0 + (np.arange(NZ) + 0.5) * DX).astype(np.float32)[:, None]
xx = ((np.arange(NX) + 0.5) * DX).astype(np.float32)[None, :]
n08, n30, n03 = noise(0.08, 1, 4), noise(0.30, 2, 3), noise(0.03, 3, 2)
n90, n25 = noise(0.90, 4, 3), noise(2.5, 5, 2)
warp = 0.0016 * n30                                # spoina nie jest od linijki
sx = np.floor((xx + warp) / PX).astype(np.int32)
NSX, NSZ = int(round(PER / PX)), len(JZ) + 1
edges = np.array([-9.0, *JZ, 99.0], np.float32)
zw = zz + 0.0016 * n08 * 0.6
sz = np.clip(np.searchsorted(edges, zw.ravel(), side="right").reshape(zw.shape) - 1, 0, NSZ - 1).astype(np.int32)
fx = (xx + warp) - sx * PX                          # m od lewej spoiny płyty
sx = sx % NSX
dxj = np.minimum(fx, PX - fx)
dzj = np.minimum(zw - edges[sz], edges[sz + 1] - zw)
dj = np.minimum(dxj, dzj)
slab = sz * NSX + sx
NS = NSX * NSZ
rs = np.random.default_rng(A.seed + 5)
drop_y, tilt_x, tilt_z = rs.uniform(0.0005, 0.0075, NS), rs.uniform(-0.0012, 0.0012, NS), rs.uniform(-0.0012, 0.0012, NS)
tone, warm = rs.uniform(0.86, 1.12, NS), rs.uniform(-0.03, 0.04, NS)
H = -(drop_y[slab] + 0.0018) + tilt_x[slab] * (fx - PX / 2) + tilt_z[slab] * np.clip(zz - 0.36, -2, 4) * 0.5
H = (H + 0.0011 * n90 + 0.00035 * n08).astype(np.float32)                              # zatarta ręcznie wylewka
BARE = np.zeros((NZ, NX), np.float32)              # odsłonięte kruszywo
DIRT = np.zeros((NZ, NX), np.float32)              # spoiny i pęknięcia

# obtłuczone brzegi płyt: krótkie wyłomy o ostrym górnym brzegu, w większości spoina zostaje cała
w = 0.052 * np.clip(noise(0.22, 6, 2) - 1.05, 0, 1.5) + 0.012 * np.clip(n08 - 0.9, 0, 2)
e = w + 0.0045 * n03 * (w > 0) - dj
chip = sm(0.0, 0.007, e) * (w > 0)
# odłamane narożniki
for s in range(NS):
    i, k = s % NSX, s // NSX
    for cxs in (0, 1):
        for czs in (0, 1):
            if rs.random() > 0.13 or (k == 0 and czs == 0) or (k == NSZ - 1 and czs == 1):
                continue
            cx, cz = (i + cxs) * PX, edges[k + czs]
            a, b = rs.uniform(0.10, 0.34), rs.uniform(0.08, 0.26)
            jx = np.arange(int((cx - 0.45) / DX), int((cx + 0.45) / DX)) % NX
            jz = slice(max(0, int((cz - 0.4 - Z0) / DX)), min(NZ, int((cz + 0.4 - Z0) / DX)))
            u = np.abs((np.arange(len(jx)) * DX) - 0.45)[None, :]
            v = np.abs(zz[jz] - cz)
            q = (1 - u / a - v / b) * min(a, b) * 0.7 + 0.006 * n08[jz][:, jx] + 0.002 * n03[jz][:, jx]
            me = slab[jz][:, jx] == s
            sunk = rs.uniform(0.003, 0.009)
            lost = rs.random() < 0.45                                                   # kawałek wypadł albo tylko osiadł
            sub, bb, dd = H[jz][:, jx], BARE[jz][:, jx], DIRT[jz][:, jx]
            inn = sm(0.0, 0.006, q) * me
            sub = sub - inn * (0.013 if lost else sunk)
            bb = np.maximum(bb, inn * (1.0 if lost else 0.0))
            crack = np.exp(-(q / 0.0030) ** 2) * me
            sub -= 0.005 * crack
            dd = np.maximum(dd, crack * (0.35 if lost else 0.95))
            for dst, val in ((H, sub), (BARE, bb), (DIRT, dd)):
                tmp = dst[jz]
                tmp[:, jx] = val
                dst[jz] = tmp

# pęknięcia: łamana od brzegu do brzegu płyty, z odnogami; szerokość zmienna, miejscami wykruszona
img = Image.new("L", (NX + 2 * 1400, NZ), 0)
dr = ImageDraw.Draw(img)


def crack_line(p, q, rough, width, depth=0):
    pts = [np.array(p, float), np.array(q, float)]
    amp = rough * np.linalg.norm(pts[1] - pts[0])
    while np.linalg.norm(pts[1] - pts[0]) > 0.030:
        new = [pts[0]]
        for a, b in zip(pts[:-1], pts[1:]):
            t = (b - a) / max(np.linalg.norm(b - a), 1e-6)
            new += [(a + b) / 2 + np.array([-t[1], t[0]]) * rs.normal(0, amp), b]
        pts = new
        amp *= 0.56
    px = [(float(p[0] / DX) + 1400, float((p[1] - Z0) / DX)) for p in pts]
    for i in range(len(px) - 1):
        wd = width * (0.7 + 0.6 * math.sin(i * 0.37 + width) ** 2)
        for off in ((0, NX, -NX)):
            dr.line([(px[i][0] + off, px[i][1]), (px[i + 1][0] + off, px[i + 1][1])], fill=255, width=max(1, int(round(wd))))
    if depth < 2:
        for k in range(rs.integers(0, 3)):
            i = int(rs.integers(len(pts) // 5, max(len(pts) * 4 // 5, len(pts) // 5 + 1)))
            d = (np.array(q, float) - np.array(p, float))
            a = rs.choice([-1, 1]) * rs.uniform(0.6, 1.2)
            d = np.array([d[0] * math.cos(a) - d[1] * math.sin(a), d[0] * math.sin(a) + d[1] * math.cos(a)]) * rs.uniform(0.18, 0.4)
            crack_line(pts[i], pts[i] + d, rough * 1.1, width * 0.7, depth + 1)


for s in range(NS):
    if rs.random() > 0.36:
        continue
    i, k = s % NSX, s // NSX
    x0, x1, za, zb = i * PX, (i + 1) * PX, max(edges[k], WALL - 0.1), min(edges[k + 1], Z1)
    if rs.random() < 0.5:
        p, q = (x0 + rs.uniform(0.15, 0.85) * PX, za), (x0 + rs.uniform(0.15, 0.85) * PX, zb)
    else:
        p, q = (x0, za + rs.uniform(0.2, 0.8) * (zb - za)), (x0 + rs.uniform(0.3, 1.0) * PX, zb if rs.random() < 0.5 else za)
    crack_line(p, q, 0.085, rs.uniform(1.0, 2.1))
cr = np.asarray(img)[:, 1400:1400 + NX] > 0
dc = ndimage.distance_transform_edt(~np.pad(cr, ((0, 0), (40, 40)), mode="wrap")).astype(np.float32)[:, 40:-40] * DX
dc += 0.0010 * n03 * (dc > 0.002)
line = sm(0.0034, 0.0012, dc)
crumb = sm(0.0, 0.004, 0.018 * np.clip(noise(0.14, 7, 2) - 0.9, 0, 1.4) - dc)
H -= 0.0065 * line + 0.005 * crumb * (1 - line)
DIRT = np.maximum(DIRT, 0.95 * line)
BARE = np.maximum(BARE, 0.8 * crumb * (1 - line))

# ubytki wylewki: płaty z ostrym brzegiem, nie pod stopami bardziej niż gdzie indziej
sp = noise(0.60, 8, 3) + 0.22 * noise(0.07, 9, 3) + 0.45 * np.exp(-(dj / 0.12) ** 2)
flake = sm(2.02, 2.08, sp)
ring = sm(1.92, 2.02, sp) * (1 - flake)                                                  # odstająca warstewka wokół ubytku
gone = np.maximum(flake, chip)
ah = np.tile(AH, (NZ // AN + 1, NX // AN + 1))[:NZ, :NX]
ai = np.tile(AI, (NZ // AN + 1, NX // AN + 1))[:NZ, :NX]
under = H - 0.0050 * flake - 0.0105 * chip * sm(0.0, 0.03, e) - 0.0035 * chip + ah * 1.1
H = H * (1 - gone) + under * gone
BARE = np.maximum(BARE, gone)
H = np.where((BARE > 0.5) & (gone < 0.5), H + 0.7 * ah, H)

# spoina: rowek z zaokrąglonym brzegiem, zalany masą nierówno
fill = 0.0075 + 0.0030 * n30 + 0.0012 * n08
jw = 0.0060 + 0.0010 * n08
joint = sm(jw + 0.0045, jw - 0.0015, dj)
H = np.where(dj < 0.02, np.minimum(H, H * (1 - joint) + (-0.0055 - np.clip(fill, 0.002, 0.016)) * joint), H)
DIRT = np.maximum(DIRT, joint)

# łaty: świeższy beton w prostokącie z ręcznie zatartym brzegiem
PATCH = np.zeros((NZ, NX), np.float32)
for cx, cz, hw, hh in ((4.1, 2.6, 0.62, 0.36), (13.6, 4.75, 0.85, 0.42), (19.4, -1.45, 0.50, 0.30), (9.3, 0.62, 0.42, 0.50)):
    q = np.minimum(hw - np.abs(xx - cx), hh - np.abs(zz - cz)) + 0.010 * n30 + 0.003 * n08
    PATCH = np.maximum(PATCH, sm(0.0, 0.010, q))
    DIRT = np.maximum(DIRT, 0.55 * np.exp(-(q / 0.004) ** 2))
DIRT *= 1 - 0.8 * PATCH                            # pęknięcie odbija się przez łatę tylko kreską
H = H * (1 - PATCH) + (-0.0042 + 0.0012 * n30 + 0.0005 * n08 + 0.0004 * np.sin((zz + 0.02 * n90) * 2 * math.pi / 0.11)) * PATCH
BARE *= 1 - PATCH

# ślady po maszynach: cztery ścięte kotwy i rdzawy odcisk podstawy
RUST = np.zeros((NZ, NX), np.float32)
STEEL = np.zeros((NZ, NX), np.float32)
for cx, cz, hw, hh in ((1.5, -1.45, 0.42, 0.26), (7.4, 2.55, 0.50, 0.40), (16.6, 2.35, 0.36, 0.30), (22.3, 4.6, 0.55, 0.35)):
    q = np.minimum(hw - np.abs(xx - cx), hh - np.abs(zz - cz)) + 0.006 * n30
    RUST = np.maximum(RUST, 0.55 * np.exp(-(np.maximum(np.abs(q) - 0.010, 0) / 0.016) ** 2) * sm(-1.2, 0.6, n30))
    for sx_ in (-1, 1):
        for sz_ in (-1, 1):
            d = np.hypot(xx - cx - sx_ * (hw - 0.07), zz - cz - sz_ * (hh - 0.06))
            STEEL = np.maximum(STEEL, sm(0.0125, 0.0105, d))
            RUST = np.maximum(RUST, 0.95 * np.exp(-(d / 0.045) ** 2) * (0.75 + 0.25 * np.clip(n08, -1, 1)))
H = np.where(STEEL > 0.5, -0.0005, H)

# pod ścianą rzeźba gaśnie (mur stoi na linii kafla), za to leży tam miał i okruchy
H = H * sm(WALL - 0.02, WALL + 0.35, zz + 0.04 * n30)
H = np.minimum(H, -0.0004).astype(np.float32)
ID = np.zeros((NZ, NX), np.int32)
first = len(COL)
put = 0
for s0, s1, num in ((0.010, 0.019, 90), (0.005, 0.010, 900), (0.0028, 0.005, 5200)):
    for i in range(num):
        z = WALL + abs(rng.normal(0, 0.16)) if rng.random() < 0.72 else rng.uniform(WALL, Z1)
        x = rng.uniform(0, PER)
        if abs(z) < 0.45 and s0 > 0.004 or z > Z1 - 0.03:
            continue                                                                    # w pasie chodzenia tylko drobiny
        pn, pd, R = rock(rng.uniform(s0, s1))
        cz = (z - Z0) / DX
        drop(H, ID, x / DX, cz, R, pn, pd, len(COL), float(H[min(int(cz), NZ - 1), int(x / DX) % NX]) + R * 0.28, DX, False, False)
        colour()
        put += 1
log(f"płyt {NS}, pęknięcia {cr.mean() * 100:.2f}%, ubytki {BARE.mean() * 100:.1f}%, okruchów {put}, y {H.min():.3f}…{H.max():.3f}")

# ---------------------------------------------------------------- tekstury
ao = np.ones((NZ, NX), np.float32)
for r, k in ((3, 0.9), (9, 1.1), (28, 1.6)):
    ao *= 1.0 - np.clip((gauss(H, (r, r)) - H) / (r * DX) * k, 0.0, 0.6)
conc = scan("rough_concrete")
conc = conc / conc.mean()
X2, Z2 = np.broadcast_to(xx, H.shape), np.broadcast_to(zz, H.shape)
ang, ou, ov = rs.choice(4, NS) * math.pi / 2, rs.random(NS), rs.random(NS)
ca, sa = np.cos(ang).astype(np.float32)[slab], np.sin(ang).astype(np.float32)[slab]
cd = pick(conc, (X2 * ca - Z2 * sa) / 1.6 + ou[slab], (X2 * sa + Z2 * ca) / 1.6 + ov[slab])   # każda płyta czyta inny kawałek skanu
cd = cd + (cd.mean(-1, keepdims=True) - cd) * 0.75
lum = cd.mean(-1)
base = np.array([0.196, 0.195, 0.186], np.float32) * np.stack([1 + warm[slab], np.ones_like(H), 1 - warm[slab]], -1) * tone[slab][..., None]
alb = base * np.clip(0.45 + 0.55 * cd, 0.4, 1.5) * (1 + 0.07 * np.clip(n90, -2, 2) + 0.05 * np.clip(n08, -2, 2))[..., None]
rough = 0.80 + 0.05 * np.clip(n30, -1.5, 1.5)
alb += (np.array([0.235, 0.232, 0.220], np.float32) * (0.75 + 0.25 * lum)[..., None] - alb) * (0.85 * PATCH)[..., None]
alb *= (1 + 0.16 * ring)[..., None]
key = np.maximum(ai, 0)
COL = np.stack(COL)
agg = np.where((ai > 0)[..., None], COL[key], np.array([0.150, 0.143, 0.130], np.float32)) * np.clip(0.5 + 0.5 * lum, 0.5, 1.5)[..., None]
alb += (agg - alb) * BARE[..., None]
rough = rough + (0.94 - rough) * BARE

# chodzone pasy: jaśniejsze i gładsze, kurz siedzi poza nimi
lane = np.exp(-((zz + 0.05 * n90) / 0.62) ** 2) * (0.75 + 0.25 * np.clip(n25, -1, 1))
alb *= (1 + 0.10 * lane)[..., None]
rough -= 0.10 * lane * (1 - BARE)
grime = np.clip(0.45 * np.exp(-((dj + 0.010 * n08) / 0.055) ** 2) + 0.55 * sm(0.4, 2.0, n90 + 0.4 * n08) * (1 - 0.7 * lane), 0, 1)
alb += (np.array([0.082, 0.074, 0.062], np.float32) - alb) * (0.52 * grime)[..., None]
silt = np.clip(1.15 * np.exp(-np.maximum(zz - WALL, 0) / (0.16 + 0.07 * np.clip(n90, -1.6, 2))) + 0.22 * n08 * sm(0.7, 0.1, zz - WALL), 0, 1)   # miał pod ścianą
alb += (np.array([0.096, 0.083, 0.068], np.float32) * (1 + 0.15 * n03)[..., None] - alb) * (0.80 * silt)[..., None]
rough = rough + (0.95 - rough) * np.maximum(silt, 0.4 * grime)
# zacieki po wodzie: ciemniejszy środek, jasny wapienny brzeg
wn = noise(1.1, 10, 4) + 0.25 * n25
tide = np.exp(-((wn - 1.15) / 0.045) ** 2) + 0.5 * np.exp(-((wn - 1.45) / 0.040) ** 2)
alb *= (1 - 0.17 * sm(1.13, 1.22, wn))[..., None]
alb += (np.array([0.300, 0.292, 0.270], np.float32) - alb) * (0.28 * tide * (1 - silt))[..., None]
# olej: plama z rozbryzgiem
OIL = np.zeros((NZ, NX), np.float32)
for cx, cz, r in ((2.5, 2.75, 0.30), (8.2, -1.25, 0.18), (11.2, 2.9, 0.40), (17.7, 4.9, 0.24)):
    d = np.hypot((xx - cx) * 0.8, zz - cz) / r
    OIL = np.maximum(OIL, (0.55 + 0.45 * sm(0.95, 0.3, d)) * sm(1.25, 0.85, d + 0.36 * n30 + 0.07 * n08))
    OIL = np.maximum(OIL, 0.85 * sm(0.0, 0.3, 0.6 * n08 + 0.5 * n03 - 1.2 - 0.8 * np.maximum(d - 1, 0)) * (d < 2.6))
alb *= (1 - 0.70 * OIL)[..., None]
alb += (np.array([0.085, 0.070, 0.050], np.float32) - alb) * (0.10 * OIL)[..., None]
rough = rough - 0.34 * OIL * (1 - BARE)
alb += (np.array([0.118, 0.056, 0.028], np.float32) * (1 + 0.25 * n08)[..., None] - alb) * (0.72 * np.clip(RUST, 0, 1))[..., None]
alb = np.where((STEEL > 0.5)[..., None], np.array([0.105, 0.058, 0.036], np.float32), alb)
# czarne ślady gumy i przeciągania w hali
scuff = sm(1.5, 2.2, noise(0.022, 11, 2, 0.9)) * sm(0.3, 1.3, n90) * 0.35 + sm(1.6, 2.3, noise(1.2, 12, 2, 0.016)) * sm(0.2, 1.2, n25) * 0.35
alb *= (1 - 0.5 * scuff * (1 - BARE))[..., None]
alb += (np.array([0.032, 0.029, 0.026], np.float32) * (1 + 0.2 * n03)[..., None] - alb) * (0.93 * DIRT)[..., None]
rough = rough + (0.93 - rough) * DIRT
alb = np.where((ID > 0)[..., None], COL[np.maximum(ID, 0)] * 0.8, alb)
alb = alb * (0.42 + 0.58 * ao)[..., None]
# wypalone normalne: niski snop robił w próbie ze spoin wypukły sznur, więc najostrzejsze ścianki są złagodzone
Hs = gauss(H, (1.6, 1.1))
det = gauss(lum, (0.8, 0.8))
Hs = Hs + 0.00045 * np.clip(det - 1, -1, 1) * (1 - 0.8 * OIL)
g_x, g_z = (np.roll(Hs, -1, 1) - np.roll(Hs, 1, 1)) / (2 * DX), np.gradient(Hs, DX, axis=0)
st = np.hypot(g_x, g_z)
k = np.where(st > 0.35, (0.35 + 0.40 * np.tanh((st - 0.35) / 0.40)) / np.maximum(st, 1e-6), 1.0)
nor = np.stack([-g_x * k, np.ones_like(H), -g_z * k], -1)
log(f"AO {ao.mean():.2f}, albedo {alb.mean((0, 1)).round(3)}, szorstkość {rough.mean():.2f}")


def down(a):
    a = a.reshape(TH, SZ, NX // SX, SX, 3)
    return a.astype(np.float32).mean((1, 3))


T_ALB = srgb(down(alb))
T_N = down(nor)
T_N = T_N / np.linalg.norm(T_N, axis=-1, keepdims=True) * 0.5 + 0.5
T_ORM = down(np.stack([ao, np.clip(rough, 0.3, 0.97), 0.6 * OIL], -1))

# ---------------------------------------------------------------- siatka: pole co 12 mm, uproszczone
ST = 5
geo = gauss(np.where(ID > 0, -0.0015, H), (3.2, 3.2))           # drobiny i kruszywo są tylko w normalnych
os.makedirs(A.out, exist_ok=True)
gxn = TW * SX // ST
rows_ = np.linspace(0, NZ, NZ // ST + 1)
for m, tag in enumerate(MODS):
    gx = np.arange(gxn + 1) * ST
    X, R = np.meshgrid(gx, rows_, indexing="ij")
    Y = ndimage.map_coordinates(geo, [np.clip(R.ravel() - 0.5, 0, NZ - 1), np.mod(X.ravel() + m * TW * SX - 0.5, NX)], order=1, mode="grid-wrap").reshape(X.shape)
    P = np.stack([X * DX, Y, Z0 + R * DX], -1).reshape(-1, 3).astype(np.float32)
    a, b = X.shape
    i = np.arange(a * b).reshape(a, b)
    q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    F = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]).astype(np.int32)
    P[:, 1] *= 4.0                                  # rzeźba liczy się bardziej niż długość oczek
    v, f = fast_simplification.simplify(P, F, target_reduction=1.0 - TRIS / len(F), agg=7)
    v = v.astype(np.float64)
    v[:, 1] /= 4.0
    for c, lo, hi in ((0, 0.0, L), (2, Z0, Z1)):    # brzegi modułu równo, zakład 4 mm w spoinie sąsiada
        o = 0.004 if c == 0 else 0.0
        v[:, c] = np.where(v[:, c] < lo + 0.006, lo - o, np.where(v[:, c] > hi - 0.006, hi + o, v[:, c]))
    up = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    f = np.where((up[:, 1] < 0)[:, None], f[:, [0, 2, 1]], f)
    f = f[np.abs(up[:, 1]) > 1e-9]
    # fartuch pod przednią krawędzią
    fr = np.nonzero(np.abs(v[:, 2] - Z1) < 1e-6)[0]
    fr = fr[np.argsort(v[fr, 0])]
    low = v[fr].copy()
    low[:, 1] = -SKIRT
    k0 = len(v) + len(fr)
    top_, bot = np.arange(len(v), k0), np.arange(k0, k0 + len(fr))
    nn = np.tile([0.0, 1.0, 0.0], (len(v), 1))
    v2 = np.concatenate([v, v[fr], low])
    nn = np.concatenate([nn, np.tile([0.0, 0.0, 1.0], (2 * len(fr), 1))])
    f = np.concatenate([f, np.stack([top_[:-1], bot[:-1], top_[1:]], 1), np.stack([top_[1:], bot[:-1], bot[1:]], 1)])
    vz = np.where(v2[:, 1] == -SKIRT, v2[:, 2] - SKIRT, v2[:, 2])                       # fartuch czyta ostatnie 7 cm posadzki w odbiciu
    uv = np.stack([v2[:, 0] / L, 1.0 - np.clip((vz - Z0) / (Z1 - Z0), 0.5 / TH, 1 - 0.5 / TH)], -1)
    mesh = trimesh.Trimesh(vertices=v2.astype(np.float32), faces=f, vertex_normals=nn.astype(np.float32), process=False,
                           visual=trimesh.visual.TextureVisuals(uv=uv, material=trimesh.visual.material.PBRMaterial(name="slab")))
    scn = trimesh.Scene()
    scn.add_geometry(mesh, geom_name="skin", node_name="skin")
    scn.export(os.path.join(A.out, f"rs_slabfloor_{tag}.glb"))
    cut = slice(m * TW, (m + 1) * TW)
    for name, im in (("albedo.jpg", T_ALB), ("osn.png", T_N), ("orm.jpg", T_ORM)):
        kw = dict(quality=95, subsampling=0) if name.endswith("jpg") else dict(optimize=True)
        Image.fromarray((np.clip(im[:, cut], 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(A.out, f"rs_slabfloor_{tag}_{name}"), **kw)
    log(f"[{tag}] {len(f)} trójkątów, y {v[:, 1].min():.4f}…{v[:, 1].max():.4f}, tekstura {TW}x{TH}")
