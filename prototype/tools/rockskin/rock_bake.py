"""Skała ścian podziemi, krok 2: podział pasa na moduły i wypiek tekstur do UV.

Wejście: strip.npz z `rock_gen.py` + skany Poly Haven (CC0) rock_face (stare ściany spękań) i rock_face_03 (świeże przełomy).
Wyjście: 4 kolumny (a–d po 8,01 m) × 3 rzędy (0–2 od podłogi): rs_<k><r>.glb + _albedo.jpg (sRGB), _osn.png (normalna w przestrzeni obiektu),
_orm.jpg (R = AO, G = szorstkość, B = wilgoć).

UV: trójkąty widoczne od frontu leżą na stronie rzutowanej wprost (tyle samo tekseli na piksel ekranu bez względu na nachylenie, bez szwów),
a strome i zasłonięte pakuje xatlas na stronie obok. Sąsiednie moduły zachodzą na siebie o kilka cm, więc między nimi nie ma szpar.

Na teksel: rzut na powierzchnię siatki, potem 2 kroki Newtona na dokładnym polu (wszystkie operacje, też mikroodpryski 9 i 5 cm, których nie ma
w siatce) → normalna aktywnej płaszczyzny: ostre krawędzie fasetek niezależnie od woksela. Warstwy materiału: skan w układzie spękań → ton
strefowy i bloku → naloty żelaziste i manganowe → jaśniejsze świeże przełomy → rysy z obwódką → brud we wnękach → starte krawędzie → pył na
półkach → zacieki i mokra podstawa. Liczone w podwójnej rozdzielczości i uśredniane.

Pasy obrzeża (`rock_gen.py --kind roof|floor|croof|cfloor`) mają jeden rząd: rs_<rodzaj>_<k>.*. Strona frontowa jest rzutowana skośnie (strop
i boki z dołu, podłoga z góry), bo tak widzi je kamera. Nietknięta płaszczyzna przekroju (w betonie też lico płyty) jest w GLB osobną siatką `cap`
bez tekstur: gra daje jej materiał sąsiednich kafli, więc na złączu nie ma szwu. Miał na podłodze: skan Poly Haven gravel_road, kamyki z operacji.
Beton: skan rough_concrete, ziarna kruszywa liczone w bryle (przełom odsłania przekrój tych samych ziaren), a w odłupanych miejscach pręty
zbrojenia (`rebars`): osobne rurki w tej samej siatce, z jednolitymi polami tekstury dla każdego kierunku ścianki, więc bez dodatkowego materiału.

Skała na powierzchni (`--kind crag`): moduły cr_<układ>_<kolumna><rząd>.* po ok. 8 × 4,3 m z początkiem w kotwicy układu; tekstura każdego ma
rozmiar według jego pola (`--density` px/m). Trójkąty, których kamera gry nie zobaczy z żadnego miejsca, odpadają (`seen`). Zamiast pyłu i rdzy
wyrobiska: mech i ziemia na półkach, porosty na starych licach, ciemne zacieki, ziemia przy gruncie.

Użycie: python rock_bake.py <katalog z strip.npz> <katalog wyjściowy> --scans <katalog ze skanami> [--only a0,b0] [--detail 0.8]
"""
import argparse
import glob
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from numba import njit, prange
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree
import trimesh
import xatlas

import rock_lib as R
from crag_layout import LAYOUTS

COLS = 4
MOD = R.PERIOD / COLS                              # szerokość modułu (m) = `Rockskin3D.MOD`
ROWS = ((-0.12, 4.25), (4.25, 8.20), (8.20, 12.10))  # rzędy (m od podłogi) = `Rockskin3D.ROWS`
LAP = 0.08                                         # zakładka sąsiednich modułów (m)
TW, TH = 2048, 744                                 # tekstura modułu
PAD = 4                                            # margines strony frontowej (teksele)
PAD_SIDE = 3                                       # odstęp wysp na stronie bocznej (teksele)
SIDE = 704                                         # bok strony xatlas (teksele)
SS = 2                                             # nadpróbkowanie wypieku
NZ_FRONT = 0.2                                     # strona frontowa: nachylenie do kamery co najmniej takie
COVER = 0.2                                        # … i najwyżej taka część trójkąta zasłonięta od frontu (zasłonięty skrawek widać tylko pod kątem)

ap = argparse.ArgumentParser()
ap.add_argument("work")
ap.add_argument("out")
ap.add_argument("--scans", required=True)
ap.add_argument("--only", default="")
ap.add_argument("--detail", type=float, default=0.8)
ap.add_argument("--density", type=float, default=0.0)   # `crag`: teksele na metr strony frontowej, bez tego `DENSITY` układu (kadr gry w 1440p: 88 px/m)
A = ap.parse_args()
t0 = time.time()


def log(msg):
    print(f"[{time.time() - t0:6.1f} s] {msg}", flush=True)


@njit(parallel=True, cache=True)
def _tri(G, P, x0, y0, z0, V):
    """Próbkowanie siatki trójliniowo (poza siatką: brzeg)."""
    nx, ny, nz = G.shape
    out = np.empty(P.shape[0], np.float32)
    for i in prange(P.shape[0]):
        x = min(max((P[i, 0] - x0) / V, 0.0), nx - 1.001)
        y = min(max((P[i, 1] - y0) / V, 0.0), ny - 1.001)
        z = min(max((P[i, 2] - z0) / V, 0.0), nz - 1.001)
        a, b, c = int(x), int(y), int(z)
        u, v, w = x - a, y - b, z - c
        c00 = G[a, b, c] * (1 - w) + G[a, b, c + 1] * w
        c01 = G[a, b + 1, c] * (1 - w) + G[a, b + 1, c + 1] * w
        c10 = G[a + 1, b, c] * (1 - w) + G[a + 1, b, c + 1] * w
        c11 = G[a + 1, b + 1, c] * (1 - w) + G[a + 1, b + 1, c + 1] * w
        out[i] = (c00 * (1 - v) + c01 * v) * (1 - u) + (c10 * (1 - v) + c11 * v) * u
    return out


@njit(parallel=True, cache=True)
def _bil(I, su, sv):
    """Próbkowanie obrazu (H, W, C) dwuliniowo z zawijaniem."""
    H, W, C = I.shape
    out = np.empty((len(su), C), np.float32)
    for i in prange(len(su)):
        x, y = su[i], sv[i]
        fx, fy = math.floor(x), math.floor(y)
        u, v = x - fx, y - fy
        a, b = int(fx) % W, int(fy) % H
        a1, b1 = (a + 1) % W, (b + 1) % H
        for c in range(C):
            out[i, c] = (I[b, a, c] * (1 - u) + I[b, a1, c] * u) * (1 - v) + (I[b1, a, c] * (1 - u) + I[b1, a1, c] * u) * v
    return out


@njit(parallel=True, cache=True)
def _stones(P, cell, sd):
    """Kruszywo: najbliższe ziarno z komórek wokół punktu → (odległość / promień, skrót ziarna, kierunek od środka)."""
    out = np.empty((P.shape[0], 5), np.float32)
    for i in prange(P.shape[0]):
        x, y, z = P[i, 0] / cell, P[i, 1] / cell, P[i, 2] / cell
        a, b, c = int(math.floor(x)), int(math.floor(y)), int(math.floor(z))
        best, bid, bx, by, bz = 9.0, 0.0, 0.0, 1.0, 0.0
        for da in range(-1, 2):
            for db in range(-1, 2):
                for dc in range(-1, 2):
                    u, v, w = a + da, b + db, c + dc
                    r = 0.22 + 0.34 * R._h(u, v, w, sd + 3) ** 1.5
                    ex = x - (u + 0.2 + 0.6 * R._h(u, v, w, sd))
                    ey = y - (v + 0.2 + 0.6 * R._h(u, v, w, sd + 1))
                    ez = z - (w + 0.2 + 0.6 * R._h(u, v, w, sd + 2))
                    sx, sy = 0.8 + 0.5 * R._h(u, v, w, sd + 4), 0.8 + 0.5 * R._h(u, v, w, sd + 5)
                    q = math.sqrt((ex * sx) ** 2 + (ey * sy) ** 2 + (ez / (0.5 * (sx + sy))) ** 2) / r
                    if q < best:
                        best, bid, bx, by, bz = q, R._h(u, v, w, sd + 6), ex / r, ey / r, ez / r
        out[i, 0], out[i, 1], out[i, 2], out[i, 3], out[i, 4] = best, bid, bx, by, bz
    return out


@njit(cache=True)
def _raster(tri, fid, bary):
    """Trójkąty (piksele) → numer trójkąta i współrzędne barycentryczne w środkach tekseli."""
    Ht, Wt = fid.shape
    for t in range(tri.shape[0]):
        ax, ay, bx, by, cx, cy = tri[t, 0, 0], tri[t, 0, 1], tri[t, 1, 0], tri[t, 1, 1], tri[t, 2, 0], tri[t, 2, 1]
        x0 = max(int(math.floor(min(ax, bx, cx) - 0.5)), 0)
        x1 = min(int(math.ceil(max(ax, bx, cx) + 0.5)), Wt - 1)
        y0 = max(int(math.floor(min(ay, by, cy) - 0.5)), 0)
        y1 = min(int(math.ceil(max(ay, by, cy) + 0.5)), Ht - 1)
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-12:
            continue
        for yy in range(y0, y1 + 1):
            for xx in range(x0, x1 + 1):
                px, py = xx + 0.5, yy + 0.5
                l1 = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / den
                l2 = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / den
                if l1 >= -1e-6 and l2 >= -1e-6 and l1 + l2 <= 1 + 1e-6:
                    fid[yy, xx] = t
                    bary[yy, xx, 0] = l1
                    bary[yy, xx, 1] = l2


@njit(cache=True)
def _covered(tri, z, W, H, eps):
    """Jaka część każdego trójkąta (rzut od frontu, piksele) leży za innym: zasłonięty nie może dzielić strony frontowej."""
    buf = np.full((H, W), -1e9, np.float32)
    num = np.zeros(tri.shape[0], np.float32)
    bad = np.zeros(tri.shape[0], np.float32)
    for pas in range(2):
        for t in range(tri.shape[0]):
            ax, ay, bx, by, cx, cy = tri[t, 0, 0], tri[t, 0, 1], tri[t, 1, 0], tri[t, 1, 1], tri[t, 2, 0], tri[t, 2, 1]
            x0 = max(int(math.floor(min(ax, bx, cx) - 0.5)), 0)
            x1 = min(int(math.ceil(max(ax, bx, cx) + 0.5)), W - 1)
            y0 = max(int(math.floor(min(ay, by, cy) - 0.5)), 0)
            y1 = min(int(math.ceil(max(ay, by, cy) + 0.5)), H - 1)
            den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            if abs(den) < 1e-12:
                continue
            for yy in range(y0, y1 + 1):
                for xx in range(x0, x1 + 1):
                    px, py = xx + 0.5, yy + 0.5
                    l1 = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / den
                    l2 = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / den
                    if l1 < 0.0 or l2 < 0.0 or l1 + l2 > 1.0:
                        continue
                    zz = z[t, 0] * l1 + z[t, 1] * l2 + z[t, 2] * (1 - l1 - l2)
                    if pas == 0:
                        if zz > buf[yy, xx]:
                            buf[yy, xx] = zz
                    else:
                        num[t] += 1
                        if buf[yy, xx] - zz > eps:
                            bad[t] += 1
    return bad / np.maximum(num, 1.0)


@njit(cache=True)
def _seen(tri, z, W, H, eps, out):
    """Trójkąty z choćby jednym odsłoniętym pikselem w rzucie `tri` (piksele) z głębokością `z` dostają out = 1."""
    buf = np.full((H, W), -1e9, np.float32)
    for pas in range(2):
        for t in range(tri.shape[0]):
            if pas == 1 and out[t]:
                continue
            ax, ay, bx, by, cx, cy = tri[t, 0, 0], tri[t, 0, 1], tri[t, 1, 0], tri[t, 1, 1], tri[t, 2, 0], tri[t, 2, 1]
            den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
            if abs(den) < 1e-9:
                continue
            x0, x1 = max(int(min(ax, bx, cx)), 0), min(int(max(ax, bx, cx)) + 1, W - 1)
            y0, y1 = max(int(min(ay, by, cy)), 0), min(int(max(ay, by, cy)) + 1, H - 1)
            for yy in range(y0, y1 + 1):
                for xx in range(x0, x1 + 1):
                    px, py = xx + 0.5, yy + 0.5
                    l1 = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / den
                    l2 = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / den
                    if l1 < -0.02 or l2 < -0.02 or l1 + l2 > 1.02:
                        continue
                    zz = z[t, 0] * l1 + z[t, 1] * l2 + z[t, 2] * (1 - l1 - l2)
                    if pas == 0:
                        if zz > buf[yy, xx]:
                            buf[yy, xx] = zz
                    elif den > 0.0 and buf[yy, xx] - zz < eps:
                        out[t] = 1


def seen(v, f):
    """Z ilu kierunków (z 35) widać każdy trójkąt skały na powierzchni z kamery gry: 22,5 m przed pasem gry, kadr 29 × 16,4 m, oko 2,2 m nad środkiem kadru, a kadr
    chodzi za graczem. Rzuty równoległe z kierunków zakresu kamery. −1: nie widać go wcale, ani nie sąsiaduje z widocznym (na krawędziach siatki
    nie ma więc dziur)."""
    num = np.zeros(len(f), np.int64)
    s = 45.0                                       # px/m
    for ax in np.linspace(-0.70, 0.70, 7):
        for ay in np.linspace(-0.40, 0.50, 5):
            w = np.array([ax, ay, 1.0]) / math.sqrt(ax * ax + ay * ay + 1.0)
            u = np.cross([0.0, 1.0, 0.0], w)
            u /= np.linalg.norm(u)
            q = v @ np.stack([u, np.cross(w, u), w]).T
            out = np.zeros(len(f), np.uint8)
            lo, hi = q.min(0), q.max(0)
            _seen(((q[:, :2] - lo[:2]) * s)[f], q[:, 2][f], int((hi[0] - lo[0]) * s) + 2, int((hi[1] - lo[1]) * s) + 2, 0.03, out)
            num += out
    near = np.zeros(len(v), bool)
    near[f[num > 0]] = True
    return np.where(near[f].any(1), num, -1)


def srgb2lin(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def lin2srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


Z = np.load(os.path.join(A.work, "strip.npz"))
d = Z["d"]
WETG = Z["wet"].astype(np.float32)
X0, Y0, Z0, V = [float(v) for v in Z["org"]]
S = int(Z["seed"])
ops = {k[3:]: Z[k] for k in Z.files if k.startswith("op_")}
CRC, CRN, CRR, CRW = Z["CRC"], Z["CRN"], Z["CRR"], Z["CRW"]
MIC0, MIC1 = [int(v) for v in Z["mic"]]
KIND = str(Z["kind"]) if "kind" in Z.files else "wall"
CRAG = KIND == "crag"
RING = KIND not in ("wall", "crag")
ROOF = KIND in ("roof", "croof")
CONC = KIND in ("croof", "cfloor")
ROT = None                                         # obrót do układu strony frontowej: wiersze = oś u, oś v, kierunek do kamery
if RING:
    TH, SIDE, ang = {"roof": (512, 512, 40.0), "floor": (448, 448, 35.0), "croof": (448, 448, 40.0), "cfloor": (320, 320, 35.0)}[KIND]
    sa, ca = math.sin(math.radians(ang)) * (-1.0 if ROOF else 1.0), math.cos(math.radians(ang))
    ROT = np.array([[1, 0, 0], [0, ca, -sa], [0, sa, ca]], np.float32)
    ROWS = ((-9.0, 9.0),)
    Z_CUT = -2.5 if ROOF else -2.9                 # m: dalej pas chowa się za ścianą tła
    Z_WALL = -2.35 if ROOF else -2.5               # m: ściana tła jako przesłona dla AO
AX = float(Z["anchor"]) if CRAG else 0.0            # x kotwicy układu w siatce: początek modeli
NAME = f"cr_{Z['layout']}_" if CRAG else "rs_"
UNDER = False                                      # `crag` pod ziemią (zawał w sztolni): naloty wyrobiska zamiast mchu i porostów
if CRAG:
    LAY = LAYOUTS[str(Z["layout"])][0]
    UNDER = getattr(LAY, "UNDER", False)
    A.density = A.density or LAY.DENSITY
JF = R.nrm(Z["J0"].astype(np.float32))             # osie rzutu skanu = systemy spękań
verts, faces, normals = Z["verts"], Z["faces"], Z["normals"]
nx, ny, nz = d.shape
CFG = {"seed": S, "relief": float(Z["relief"]), "kind": KIND}
nrm = R.nrm
log(f"siatka pola {d.shape}, {len(faces)} trójkątów, operacji {len(ops['T'])}, rys {len(CRC)}")


def samp(grid, p):
    return _tri(grid, p, X0, Y0, Z0, V)


def clear(q):
    """Odległość do najbliższej przesłony (AO): pole skały i podłoga gry, a przy pasie obrzeża ściana tła."""
    if CRAG:                                       # wokół skały na powierzchni jest otwarte powietrze: poza siatką dolicza odległość od niej
        lo, hi = np.array([X0, Y0, Z0]), np.array([X0 + (nx - 1) * V, Y0 + (ny - 1) * V, Z0 + (nz - 1) * V])
        away = np.linalg.norm(np.maximum(np.maximum(lo - q, q - hi), 0.0), axis=1).astype(np.float32)
        return np.minimum(samp(d, q) + away, np.maximum(q[:, 1], 0.0))
    if not RING:
        return np.minimum(samp(d, q), np.maximum(q[:, 1], 0.0))
    out = -q[:, 1] + Y0 if ROOF else q[:, 1] - (Y0 + (ny - 1) * V)          # siatka pola ma tylko 9–10 cm powietrza: dalej dolicza odległość
    away = np.maximum(np.maximum(out, q[:, 2] - (Z0 + (nz - 1) * V)), 0.0)
    return np.minimum(samp(d, q) + away, np.maximum(q[:, 2] - Z_WALL, 0.0))


# ---------- siatki pomocnicze ----------
ds = ndimage.gaussian_filter(d, 0.6)
G = [np.ascontiguousarray(g, dtype=np.float32) for g in np.gradient(ds)]
lap1 = (ndimage.laplace(ds) / (V * V)).astype(np.float32)
del ds
lap2 = (ndimage.laplace(ndimage.gaussian_filter(d, 2.5)) / (V * V)).astype(np.float32)
drip = WETG.copy()
dec = math.exp(-V / 0.7)
for j in range(ny - 2, -1, -1):
    np.maximum(drip[:, j, :], drip[:, j + 1, :] * dec, out=drip[:, j, :])
log("siatki pomocnicze: gradient, krzywizna, zacieki")


def half(a):
    """Skan o połowę mniejszy (średnia 2×2): gęstość próbek wypieku jest ok. 3 razy mniejsza od skanu, bez tego ziarno by migotało."""
    h, w = a.shape[0] // 2 * 2, a.shape[1] // 2 * 2
    a = a[:h, :w]
    return (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) * 0.25


def scan(name, kind):
    f = glob.glob(os.path.join(A.scans, "**", f"{name}_{kind}.*"), recursive=True)
    if not f:
        sys.exit(f"brak skanu {name}_{kind} w {A.scans}")
    return Image.open(f[0])


SC = []
SCANS = (("rock_face", 2.38), ("rock_face_03", 2.70)) + ((("gravel_road", 2.00),) if KIND == "floor" else ())
for name, tile in (("rough_concrete", 1.23),) if CONC else SCANS:
    alb = srgb2lin(np.asarray(scan(name, "diff").convert("RGB")).astype(np.float32) / 255.0)
    lm = alb.mean(2, keepdims=True)
    alb = (alb + (lm - alb) * 0.22) * (0.095 / lm.mean())
    nor = np.asarray(scan(name, "nor_gl").convert("RGB")).astype(np.float32) / 127.5 - 1.0
    rou = np.asarray(scan(name, "rough").convert("L")).astype(np.float32) / 255.0
    aos = np.asarray(scan(name, "ao").convert("L")).astype(np.float32) / 255.0
    hgt = np.asarray(scan(name, "disp")).astype(np.float32)
    hgt = (hgt - hgt.mean()) / (hgt.std() + 1e-6)
    chans = np.stack([alb[..., 0], alb[..., 1], alb[..., 2], nor[..., 0], nor[..., 1], nor[..., 2], rou, aos, hgt], 2)
    SC.append((np.ascontiguousarray(half(chans), np.float32), tile))
    log(f"skan {name}: {alb.shape[1]} px / {tile} m")


def scan_one(p, n, src, key):
    """Trójpłaszczyznowo w stałym układzie spękań. Każdy odprysk i blok (`key`) ma własne miejsce w skanie: kafel 2,4–2,7 m powtarzał się inaczej
    dziesięć razy w kadrze gry, a granica obrazu wypada na krawędzi przełomu, więc jej nie widać."""
    m = len(p)
    out = np.zeros((m, 9), np.float32)
    nd = np.zeros((m, 3), np.float32)
    pw = p + 0.4 * np.stack([R.vnoise(p, 2.6, S + 331 + i) for i in range(3)], 1)
    ou = R.hash3(key, np.int64(21), np.int64(0), S + 504)
    ov = R.hash3(key, np.int64(22), np.int64(0), S + 505)
    wk = np.abs(n @ JF.T) ** 6
    wk /= wk.sum(1, keepdims=True)
    for k in range(3):
        a = JF[k]
        e1, e2 = R.basis(a)
        sel_all = np.flatnonzero(wk[:, k] > 0.03)
        for j, (ch, tile) in enumerate(SC):
            sel = sel_all[src[sel_all] == j]
            if len(sel) == 0:
                continue
            H, W = ch.shape[:2]
            su = ((pw[sel] @ e1 + 1.7 * k + 0.9 * j) / tile + ou[sel]) * W - 0.5
            sv = ((pw[sel] @ e2 + 0.6 * k + 1.3 * j) / tile + ov[sel]) * H - 0.5
            acc = _bil(ch, su.astype(np.float64), sv.astype(np.float64))
            w = wk[sel, k]
            out[sel] += w[:, None] * acc
            tz = np.maximum(acc[:, 5], 0.2)
            nd[sel] += w[:, None] * ((acc[:, 3] / tz)[:, None] * e1 - (acc[:, 4] / tz)[:, None] * e2)
    tot = np.maximum(np.where(wk > 0.03, wk, 0).sum(1, keepdims=True), 1e-6)
    return out / tot, nd / tot


def scan_sample(p, n, src, key):
    """Skan nie ma okresu ściany, więc ostatni metr okresu przechodzi w obraz z początku: brzegi okresu pasują do siebie."""
    if CRAG:                                       # bez okresu
        return scan_one(p, n, src, key)
    q = p.copy()
    q[:, 0] = np.mod(q[:, 0], R.PERIOD)
    out, nd = scan_one(q, n, src, key)
    w = smooth(R.PERIOD - 1.0, R.PERIOD, q[:, 0])
    ii = np.flatnonzero(w > 0)
    if len(ii):
        o2, n2 = scan_one(q[ii] - np.array([R.PERIOD, 0, 0], np.float32), n[ii], src[ii], key[ii])
        out[ii] += (o2 - out[ii]) * w[ii, None]
        nd[ii] += (n2 - nd[ii]) * w[ii, None]
    return out, nd


def crack_field(p, pidx):
    """Rysy w teksturze: odległość do falującej płaszczyzny spękania → linia i obwódka."""
    line = np.zeros(len(p), np.float32)
    halo = np.zeros(len(p), np.float32)
    for i in range(len(CRC)):
        J, Rd = CRN[i], float(CRR[i])
        ext = Rd * np.sqrt(np.clip(1 - J ** 2, 0, 1)) + 0.12
        for sh in (0.0, R.PERIOD, -R.PERIOD) if not CRAG else (0.0,):
            c = CRC[i] + np.array([sh, 0, 0], np.float32)
            ii = pidx.query(c - ext, c + ext)
            if len(ii) == 0:
                continue
            q = p[ii]
            r = q - c
            dist = r @ J
            rad = np.linalg.norm(r - dist[:, None] * J, axis=1)
            dist = np.abs(dist + 0.035 * R.vnoise(q, 0.5, S + 611 + i) + 0.012 * R.vnoise(q, 0.12, S + 911 + i)
                          + 0.004 * R.vnoise(q, 0.035, S + 1211 + i))
            fade = np.clip((Rd - rad) / (0.35 * Rd), 0, 1) * (0.45 + 0.55 * smooth(-0.25, 0.1, R.vnoise(q, 0.6, S + 1511 + i)))
            wl = 0.0022 * CRW[i]
            line[ii] = np.maximum(line[ii], fade * (1 - smooth(wl * 0.5, wl * 1.6, dist)))
            halo[ii] = np.maximum(halo[ii], fade * (1 - smooth(0.004, 0.05, dist)))
    return line, halo


BAR_R, BAR_Y = 0.011, 0.052                        # pręty zbrojenia: promień i otulina do osi pręta podłużnego (m)
BAR_PX = 8                                         # bok pola tekstury jednej ścianki pręta (teksele)
BAR_Z = (0.98, 0.70, 0.42, 0.14)                   # pręty podłużne; poprzeczne co PERIOD / 120 (26,7 cm), tuż nad nimi


def bar_axis(i, t, along):
    """Punkty osi pręta: podłużny `i` w x = t albo poprzeczny `i` w z = t. Lekkie wygięcie ma okres pasa."""
    k = 2 * math.pi / R.PERIOD
    if along:
        wob = 0.006 * np.sin(5 * k * t + 1.7 * i) + 0.004 * np.sin(17 * k * t + 2.9 * i)
        return np.stack([t, BAR_Y + 0.6 * wob, BAR_Z[i] + wob], 1).astype(np.float32)
    wob = 0.007 * np.sin(2.1 * t + 2.3 * i)
    return np.stack([i * R.PERIOD / 120 + wob, np.full(len(t), BAR_Y + 2 * BAR_R), t], 1).astype(np.float32)


def rebars(x0, x1):
    """Odsłonięte odcinki prętów w module: (wierzchołki, normalne, trójkąty, numer pola tekstury wierzchołka). Schowane w betonie nie powstają."""
    V3, N3, F3, K3 = [], [], [], []
    th = np.radians(30 + 60 * np.arange(6))

    def tube(q, along, at_cut):
        e1 = np.array([0, 1, 0], np.float32)
        e2 = np.array([0, 0, 1], np.float32) if along else np.array([1, 0, 0], np.float32)
        ring = [q + BAR_R / math.cos(math.pi / 6) * (math.cos(a) * e1 + math.sin(a) * e2) for a in np.radians(60 * np.arange(7))]
        for j in range(6):                             # ścianka j: normalna pod kątem 30° + 60°·j
            nrm_j = math.cos(th[j]) * e1 + math.sin(th[j]) * e2
            base = sum(len(v) for v in V3)
            V3.append(np.concatenate([ring[j], ring[j + 1]]))
            N3.append(np.tile(nrm_j.astype(np.float32), (2 * len(q), 1)))
            K3.append(np.full(2 * len(q), j + (0 if along else 6)))
            m = len(q)
            for a in range(m - 1):
                t = np.array([[a, a + 1, m + a], [a + 1, m + a + 1, m + a]]) + base
                p0, p1, p2 = (np.concatenate([ring[j], ring[j + 1]])[t[0] - base])
                F3.append(t if float(np.cross(p1 - p0, p2 - p0) @ nrm_j) > 0 else t[:, ::-1])
        if at_cut:                                     # pręt ucięty płaszczyzną przekroju: zaślepka
            base = sum(len(v) for v in V3)
            V3.append(np.stack([r[-1] for r in ring[:6]]))
            N3.append(np.tile(np.array([[0, 0, 1]], np.float32), (6, 1)))
            K3.append(np.full(6, 12))
            f = np.array([[0, a, a + 1] for a in range(1, 5)]) + base
            p0, p1, p2 = V3[-1][0], V3[-1][1], V3[-1][2]
            F3.append(f if float(np.cross(p1 - p0, p2 - p0)[2]) > 0 else f[:, ::-1])

    for along in (True, False):
        n = range(len(BAR_Z)) if along else range(int(math.floor(x0 / (R.PERIOD / 120))), int(math.ceil(x1 / (R.PERIOD / 120))) + 1)
        st = 0.06
        for i in n:
            t = np.arange(x0, x1 + 1e-6, st) if along else np.append(np.arange(-1.2, 1.085, st), 1.085)
            q = bar_axis(i, t, along)
            if not along and not (x0 <= i * R.PERIOD / 120 < x1):
                continue
            out = samp(d, q) > -BAR_R
            if along:                                  # pręt przerwany korozją: bez tego jedna pomarańczowa linia przez cały kadr
                out &= R.fbm(np.stack([np.mod(t, R.PERIOD), np.full(len(t), 7.3 * i), np.zeros(len(t))], 1).astype(np.float32), 1.5, S + 751, 2) > -0.02
            out = ndimage.binary_dilation(out)         # końce wchodzą w beton
            lab, cnt = ndimage.label(out)
            for r in range(1, cnt + 1):
                ii = np.flatnonzero(lab == r)
                if len(ii) < 4:                        # krótsze od 18 cm wyglądały jak śmieci
                    continue
                keep = ii[(ii - ii[0]) % 2 == 0]       # co 12 cm
                if keep[-1] != ii[-1]:
                    keep = np.append(keep, ii[-1])
                tube(q[keep], along, not along and ii[-1] == len(t) - 1)
    if not V3:
        return None
    return np.concatenate(V3).astype(np.float32), np.concatenate(N3).astype(np.float32), np.concatenate(F3), np.concatenate(K3)


def bar_patches(kind):
    """Pola tekstury prętów (BAR_PX × 13·BAR_PX × 3): ścianki podłużnych 0–5, poprzecznych 6–11, ucięty koniec 12."""
    g = np.random.default_rng(S + 741).uniform(0.7, 1.35, (BAR_PX, 13 * BAR_PX, 1)).astype(np.float32)
    if kind == "albedo.jpg":
        img = lin2srgb(np.array([0.072, 0.045, 0.032], np.float32) * g)
    elif kind == "orm.jpg":
        img = np.broadcast_to(np.array([0.8, 0.82, 0.0], np.float32), (BAR_PX, 13 * BAR_PX, 3))
    else:
        a = np.radians(30 + 60 * np.arange(6))
        nor = np.concatenate([np.stack([0 * a, np.cos(a), np.sin(a)], 1), np.stack([np.sin(a), np.cos(a), 0 * a], 1), [[0.0, 0.0, 1.0]]])
        img = np.repeat(nor, BAR_PX, 0)[None] * 0.5 + 0.5
        img = np.broadcast_to(img, (BAR_PX, 13 * BAR_PX, 3))
    return (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)


def concrete(p, na, salb, srou, shgt, aos, wet):
    """Przełom betonu: zaczyn ze skanu, ziarna kruszywa (przekrój brył z `_stones`), dziury po ziarnach, rdza przy prętach. Zwraca (albedo, szorstkość, normalna)."""
    q = p.copy()
    q[:, 0] = np.mod(q[:, 0], R.PERIOD)
    lum = salb.mean(1, keepdims=True)
    paste = (lum + (salb - lum) * 0.5) * np.array([2.45, 2.48, 2.50], np.float32)   # jak płaski beton gry (luminancja 0,235), minus brud we wnękach
    paste *= (1.0 + 0.30 * R.fbm(p, 0.8, S + 701, 3) + 0.16 * R.fbm(p, 0.11, S + 702, 2))[:, None]
    alb, n, rough = paste, na, np.clip(srou * 0.9 + 0.12, 0.6, 1.0)
    pal = np.array([[0.31, 0.30, 0.28], [0.115, 0.112, 0.110], [0.22, 0.165, 0.13], [0.20, 0.197, 0.192], [0.25, 0.22, 0.175]], np.float32)
    for cell, sd in ((0.042, 711), (0.021, 721)):      # grube kruszywo i drobne
        st = _stones(q.astype(np.float32), cell, R._sd(S + sd))
        h = st[:, 1]
        m = smooth(1.0, 0.82, st[:, 0] + 0.10 * R.vnoise(p, 0.02, S + sd + 5))[:, None]
        hole = (np.mod(h * 37.0, 1.0) < 0.16)[:, None]      # ziarno wypadło: ciemne gniazdo
        col = pal[(np.mod(h * 11.0, 1.0) * 4.999).astype(np.int64)] * (0.8 + 0.45 * np.mod(h * 23.0, 1.0))[:, None]
        col = np.where(hole, alb * 0.5, col)
        alb = alb + (col - alb) * m * 0.85
        out = nrm(st[:, 2:5] + 1e-6)
        out = out - (out * n).sum(1, keepdims=True) * n
        n = nrm(n + out * (m * np.where(hole, -0.7, 0.42) * smooth(0.15, 0.9, st[:, 0])[:, None]))
        rough = rough + (0.72 - rough) * (m[:, 0] * ~hole[:, 0]) * 0.6
    if ROOF:                                           # rdza z odsłoniętego zbrojenia
        t = p[:, 0]
        dist = np.full(len(p), 9.0, np.float32)
        for i in range(len(BAR_Z)):
            a = bar_axis(i, t, True)
            dist = np.minimum(dist, np.hypot(p[:, 1] - a[:, 1], p[:, 2] - a[:, 2]))
        stp = R.PERIOD / 120
        i = np.round(t / stp)
        dist = np.minimum(dist, np.hypot(t - i * stp, p[:, 1] - BAR_Y - 2 * BAR_R))
        rust = smooth(0.11, 0.015, dist + 0.05 * R.fbm(p, 0.16, S + 731, 2)) * smooth(-0.25, 0.3, R.fbm(p, 0.7, S + 732, 2))
        alb = alb + (np.array([0.150, 0.082, 0.046], np.float32) * (lum / 0.095).clip(0.6, 1.5) - alb) * (0.55 * rust)[:, None]
    alb = alb * (0.42 + 0.58 * aos)[:, None]
    return alb, rough, n


def painted(p, alb, rough, line, aos):
    """Farba na skale według układu (`Tor.paint`): starta na krawędziach i w nierównościach. Zwraca (albedo, szorstkość)."""
    lay = LAYOUTS[str(Z["layout"])][0]
    if getattr(lay, "ARROW", None) is None:
        return alb, rough
    q = p - np.array([AX, 0.0, 0.0], np.float32)
    dist = lay.paint(q) + 0.010 * R.fbm(p, 0.05, S + 871, 2)
    m = smooth(0.050, 0.038, dist) * smooth(-0.55, -0.15, R.fbm(p, 0.10, S + 872, 3) + 0.8 * (aos - 0.75)) * (1.0 - line)
    return alb + (np.array([0.34, 0.040, 0.026], np.float32) - alb) * (0.88 * m)[:, None], rough + (0.72 - rough) * m


def outdoor(p, na, ng, alb, lum, shgt, joint, aos, ao, conv, rough):
    """Naloty skały na powierzchni: mech i ziemia na półkach, porosty na starych licach, ciemne zacieki, ziemia przy gruncie. Zwraca (albedo, szorstkość,
    ile mchu i ziemi przykrywa rysunek skały)."""
    lm = (lum[:, 0] / 0.095).clip(0.5, 1.6)
    # zacieki: pionowe, tylko na stromych licach, mocniejsze pod okapami
    steep = smooth(0.55, 0.15, np.abs(ng[:, 1]))
    st = smooth(0.02, 0.30, R.vnoise(p, (0.22, 3.4, 0.22), S + 811) + 0.6 * R.fbm(p, 2.3, S + 812, 2)) * steep
    alb = alb * (1.0 - 0.34 * st)[:, None]
    # porosty: przekroje kul rozsianych w bryle, więc na każdej ścianie są okrągłe plamy; dwie wielkości i trzy barwy
    old = np.clip(0.25 + joint, 0, 1) * smooth(-0.05, 0.25, R.fbm(p, 1.9, S + 821, 3)) * smooth(0.35, 0.75, ao)
    pal = np.array([[0.235, 0.245, 0.205], [0.180, 0.200, 0.150], [0.255, 0.215, 0.105]], np.float32)
    for cell, sd, part in ((0.19, 831, 0.34), (0.085, 841, 0.40)):
        s = _stones(p.astype(np.float32), cell, R._sd(S + sd))
        r = s[:, 0] + 0.35 * R.vnoise(p, 0.022, S + sd + 5) + 0.25 * R.vnoise(p, 0.06, S + sd + 6)
        m = smooth(1.0, 0.86, r) * (s[:, 1] < part) * old * (0.55 + 0.45 * smooth(0.35, 0.9, r)) * smooth(-1.6, 0.6, shgt)
        kind = np.minimum((np.mod(s[:, 1] * 53.0, 1.0) * 2.25).astype(np.int64), 2)
        alb = alb + (pal[kind] * (0.8 + 0.35 * lm)[:, None] - alb) * (0.62 * m)[:, None]
    # mech i ziemia: tam, gdzie woda stoi, a słońce nie sięga
    lay = smooth(0.30, 0.80, 0.65 * na[:, 1] + 0.35 * ng[:, 1])
    big = R.fbm(p, 1.7, S + 851, 3)
    fine = R.fbm(p, 0.11, S + 852, 3)
    low = smooth(2.6, 0.2, p[:, 1])
    moss = smooth(0.34, 0.62, 0.62 * lay + 0.22 * big + 0.20 * fine + 0.30 * (1.0 - aos) + 0.14 * low - 0.18 * conv) * smooth(-0.35, 0.05, ng[:, 1])
    earth = smooth(0.52, 0.80, 0.80 * lay - 0.25 * big + 0.12 * fine + 0.12 * (1.0 - aos)) * smooth(0.45, 0.8, ng[:, 1])
    earth = np.maximum(earth, 0.75 * smooth(0.42, 0.04, p[:, 1] + 0.22 * R.fbm(p, 0.6, S + 853, 3)))
    tint = 1.0 + 0.55 * R.fbm(p, 0.35, S + 854, 2) + 0.5 * R.fbm(p, 0.03, S + 855, 2)
    alb = alb + (np.array([0.070, 0.054, 0.036], np.float32) * tint.clip(0.4, 1.8)[:, None] * (0.5 + 0.5 * aos)[:, None] - alb) * (0.80 * earth)[:, None]
    green = np.where((big > 0.12)[:, None], np.array([0.060, 0.068, 0.026], np.float32), np.array([0.042, 0.053, 0.022], np.float32))
    alb = alb + (green * tint.clip(0.4, 1.9)[:, None] * (0.45 + 0.55 * aos)[:, None] - alb) * (0.90 * moss)[:, None]
    soft = np.maximum(moss, 0.8 * earth)
    return alb, rough + (0.96 - rough) * soft, soft, moss


SIDE_K, RARE = (0.55, 0.28, 0.08), 6               # `crag`: gęstość strony bocznej względem frontowej: ściany widoczne z wielu kierunków, z najwyżej RARE i z żadnego


def layout(sv, sf, sn, cnt=None):
    """UV modułu w pikselach tekstury (TW × TH). Zwraca wierzchołki, normalne, trójkąty, UV, gęstość, udział strony bocznej, gęstość boku.
    cnt — wynik `seen` dla trójkątów (`crag`)."""
    global TW, TH, SIDE
    if CRAG:                                       # tekstura według pola modułu
        n = np.cross(sv[sf[:, 1]] - sv[sf[:, 0]], sv[sf[:, 2]] - sv[sf[:, 0]])
        ar = np.linalg.norm(n, axis=1) + 1e-12
        TH = int(math.ceil((np.ptp(sv[:, 1]) * A.density + 2 * PAD) / 4)) * 4
        fr = int(math.ceil((np.ptp(sv[:, 0]) * A.density + 4 * PAD) / 4)) * 4
        plan = [(1, s) for s in range(TH // 2, TH, 48)] + [(q, s) for q in (1, 2, 3) for s in range(TH if q == 1 else int(0.65 * TH), TH + 1, 64)]   # (stron, bok)
        plan = [(q, s // 4 * 4) for q, s in plan if s >= 64]
        pages, SIDE = plan.pop(0)
        TW = fr + pages * SIDE
    else:
        plan, pages = [], 1
    fw = TW - pages * SIDE - 2 * PAD               # strona frontowa razem z marginesem
    pv = sv if ROT is None else (sv @ ROT.T).astype(np.float32)
    lo, hi = pv.min(0), pv.max(0)
    res = BAR_PX + 2 if CONC and ROOF else 0       # dolny pasek tekstury: pola prętów zbrojenia
    D = min((fw - 2 * PAD) / (hi[0] - lo[0]), (TH - 2 * PAD - res) / (hi[1] - lo[1]))
    fuv = np.stack([(pv[:, 0] - lo[0]) * D + PAD, (hi[1] - pv[:, 1]) * D + PAD], 1)
    n = np.cross(pv[sf[:, 1]] - pv[sf[:, 0]], pv[sf[:, 2]] - pv[sf[:, 0]])
    ar = np.linalg.norm(n, axis=1) + 1e-12
    front = n[:, 2] / ar >= NZ_FRONT
    fi = np.flatnonzero(front)
    bad = _covered((fuv[sf[fi]] * SS).astype(np.float64), pv[sf[fi]][:, :, 2].astype(np.float64), fw * SS, TH * SS, 0.012)
    front[fi[bad > COVER]] = False
    if CRAG:                                       # drobne wyspy ścian stojących prawie bokiem wracają na stronę frontową
        adj = trimesh.graph.face_adjacency(sf)
        adj = adj[~front[adj].any(1)]
        lab = np.full(len(sf), -1)
        lab[~front] = trimesh.graph.connected_component_labels(adj, node_count=len(sf))[~front]
        small = np.bincount(lab[~front], ar[~front] * 0.5, minlength=lab.max() + 1) < 0.012
        lean = (~front) & small[lab] & (n[:, 2] / ar > 0.07)
        li = np.flatnonzero(lean)
        if len(li):
            hid = _covered((fuv[sf[li]] * SS).astype(np.float64), pv[sf[li]][:, :, 2].astype(np.float64), fw * SS, TH * SS, 0.012)
            front[li[hid <= COVER]] = True
    ff, fs = sf[front], sf[~front]
    u1 = np.unique(ff)
    m1 = np.full(len(sv), -1, np.int64)
    m1[u1] = np.arange(len(u1))
    u2 = np.unique(fs)
    m2 = np.full(len(sv), -1, np.int64)
    m2[u2] = np.arange(len(u2))
    sp, st = sv[u2], m2[fs].astype(np.uint32)
    parts = [(st, 1.0)]                            # (trójkąty, gęstość względem strony frontowej)
    if CRAG:
        n = np.maximum(cnt, 0).astype(np.float64)   # wygładzone po sąsiadach: pojedyncze trójkąty innej klasy rwały stronę boczną na strzępy
        for _ in range(4):
            vs, vc = np.zeros(len(sv)), np.zeros(len(sv))
            for c in range(3):
                np.add.at(vs, sf[:, c], n)
                np.add.at(vc, sf[:, c], 1.0)
            n = (vs / np.maximum(vc, 1.0))[sf].mean(1)
        n = n[~front]
        parts = [(st[g], q) for g, q in ((n > RARE, SIDE_K[0]), ((n > 1) & (n <= RARE), SIDE_K[1]), (n <= 1, SIDE_K[2])) if g.any()]
    k = 1.0
    while True:                                    # strona boczna: ta sama gęstość, a gdy się nie mieści – o kilka procent mniejsza
        atlas = xatlas.Atlas()
        for t, q in parts:
            atlas.add_mesh(sp * q, t, sn[u2])
        co = xatlas.ChartOptions()
        co.max_cost = 6.0
        po = xatlas.PackOptions()
        po.resolution = SIDE
        po.texels_per_unit = D * k
        po.padding = PAD_SIDE if not CRAG else 2
        po.bilinear = not CRAG                    # `crag`: dużo małych wysp, a tło i tak wypełnia najbliższy teksel wyspy
        atlas.generate(co, po)
        if atlas.atlas_count <= pages and atlas.width <= SIDE and atlas.height <= TH:
            break
        if plan:                                   # najpierw większa strona boczna, potem druga, dopiero na końcu rzadsza
            pages, SIDE = plan.pop(0)
            TW = fr + pages * SIDE
            continue
        k *= 0.96
        if k < 0.3:
            sys.exit("strona boczna nie mieści się w teksturze")
    v3, n3, uvp, tri, base = [sv[u1]], [sn[u1]], [fuv[u1]], [m1[ff]], len(u1)
    for i in range(len(parts)):
        vmap, ind, uv = atlas[i]
        v3.append(sp[vmap])
        n3.append(sn[u2][vmap])
        pg = np.asarray(atlas.get_mesh_vertex_assignment(i)[0], np.float32) if pages > 1 else 0.0
        ofs = np.zeros((len(vmap), 2), np.float32)
        ofs[:, 0] = TW - pages * SIDE + pg * SIDE
        uvp.append(uv * np.array([atlas.width, atlas.height], np.float32) + ofs)
        tri.append(ind.astype(np.int64) + base)
        base += len(vmap)
    v3, n3, uvp, tri = np.concatenate(v3), np.concatenate(n3), np.concatenate(uvp).astype(np.float64), np.concatenate(tri)
    if CRAG:                                       # xatlas pomija trójkąty poniżej ok. 1 mm (strona −1, UV rzędu 1e9)
        lost = (uvp[:, 0] > TW) | (uvp[:, 1] > TH)
        if lost.any():                             # cała drobina dostaje jeden punkt: rogi z różnych wysp zamalowałyby pół tekstury
            uvp[lost] = uvp[~lost][cKDTree(v3[~lost]).query(v3[lost])[1]]
            t = tri[lost[tri].any(1)]
            lab = trimesh.graph.connected_component_labels(np.concatenate([t[:, :2], t[:, 1:]]), node_count=len(v3))
            for q in np.unique(lab[lost]):
                m = np.flatnonzero(lab == q)
                uvp[m[lost[m]]] = uvp[m[np.argmin(lost[m])]]
        el = np.linalg.norm(uvp[tri] - uvp[tri[:, [1, 2, 0]]], axis=2).max(1)
        big = el > 3.0 * D * np.linalg.norm(v3[tri] - v3[tri[:, [1, 2, 0]]], axis=2).max(1) + 3.0
        if big.any():
            sys.exit(f"{big.sum()} trójkątów rozciągniętych na teksturze, najdłuższy {el[big].max():.0f} px")
    return v3, n3, tri, uvp, D, float(ar[~front].sum() / ar.sum()), D * k, atlas.chart_count, len(ff)


def bake(tag, sv, sf, sn, xofs, cap=None, cnt=None):
    """Wypiek modułu w układzie pasa; model zapisuje od lewego brzegu modułu (xofs). Zwraca liczbę trójkątów: wszystkich i na stronie frontowej.
    cap = (wierzchołki, normalne, trójkąty) nietkniętych płaszczyzn pasa obrzeża."""
    v3, n3, tri, uvp, D, side, D2, charts, nfront = layout(sv, sf, sn, cnt)
    Ht, Wt = TH * SS, TW * SS
    fid = np.full((Ht, Wt), -1, np.int32)
    bary = np.zeros((Ht, Wt, 2), np.float32)
    _raster(uvp[tri] * SS, fid, bary)
    ok = fid >= 0
    F = fid[ok]
    l1, l2 = bary[ok][:, 0:1], bary[ok][:, 1:2]
    tv, tn = v3[tri[F]], n3[tri[F]]
    p = (tv[:, 0] * l1 + tv[:, 1] * l2 + tv[:, 2] * (1 - l1 - l2)).astype(np.float32)
    nl = nrm(tn[:, 0] * l1 + tn[:, 1] * l2 + tn[:, 2] * (1 - l1 - l2)).astype(np.float32)
    del tv, tn, bary, l1, l2
    log(f"[{tag}] {TW}×{TH}, {len(tri)} trójkątów, {len(v3)} wierzchołków, front {D:.0f} px/m, bok {side * 100:.0f}% pola w {charts} wyspach po {D2:.0f} px/m, "
        f"próbek {len(p) / 1e6:.1f} M ({ok.mean() * 100:.0f}% tekstury)")
    # ---------- rzut na siatkę ----------
    for _ in range(3):
        g = nrm(np.stack([samp(G[0], p), samp(G[1], p), samp(G[2], p)], 1))
        p = (p - np.clip(samp(d, p), -0.05, 0.05)[:, None] * g).astype(np.float32)
    ng = nrm(np.stack([samp(G[0], p), samp(G[1], p), samp(G[2], p)], 1)).astype(np.float32)
    flip = (ng * nl).sum(1) < 0
    ng[flip] = nl[flip]
    # ---------- dokładne pole (operacje w przestrzeni pofalowanej) ----------
    for _ in range(2):
        pw = R.warp(p, CFG)
        val, own, opl = R.eval_points(pw, ops, CFG)
        ga, _ = R.owner_normal(pw, own, opl, ops, CFG)
        ga = R.warp_jt(p, ga, CFG)
        p = (p - np.clip(val, -0.02, 0.02)[:, None] * ga).astype(np.float32)
    pw = R.warp(p, CFG)
    pwi = R.PIndex(pw)
    val, own, opl = R.eval_points(pw, ops, CFG, pwi, ks=np.arange(MIC0))
    base_own, base_opl = own.copy(), opl.copy()
    val, own, opl = R.eval_ops(ops, pwi, np.arange(MIC0, MIC1), val, own, opl)
    na, _ = R.owner_normal(pw, own, opl, ops, CFG)
    na = R.warp_jt(p, na, CFG)
    if RING:                                       # kamyk w miale ma własny kolor, mikroodprysk skały nie
        peb = R.owner_normal(pw, own, opl, ops, CFG)[1] == R.L_RUB
        base_own[peb], base_opl[peb] = own[peb], opl[peb]
    own, opl = base_own, base_opl                  # materiał bierze odcień z większej operacji, mikroodprysk daje tylko kształt
    _, lab = R.owner_normal(pw, own, opl, ops, CFG)
    del pwi, pw
    pidx = R.PIndex(p)
    # strome ścianki, których siatka nie trafia dokładnie: płynne przejście do normalnej siatki (bez „zebry”)
    bad = np.abs(val) > 0.015
    tw = smooth(0.0, 0.45, (na * nl).sum(1)) * smooth(0.015, 0.006, np.abs(val))
    na = nrm(nl * 0.6 + ng * 0.4 + 1e-6) * (1.0 - tw)[:, None] + na * tw[:, None]
    na = nrm(na).astype(np.float32)
    lab = np.where(bad & (own >= 0), R.L_FRESH, lab)
    # ---------- AO z pola siatki; podłoga gry (y = 0) też zasłania ----------
    occ = np.zeros(len(p), np.float32)
    occs = np.zeros(len(p), np.float32)
    wt = 0.0
    for h, w in ((0.02, 0.9), (0.04, 0.9), (0.08, 0.8), (0.16, 0.65), (0.3, 0.5), (0.55, 0.35), (1.1, 0.25)):
        q = p + ng * h
        o = w * np.clip((h - clear(q)) / h, 0, 1)
        occ += o
        if h <= 0.08:
            occs += o
        wt += w
    ao = np.clip(1.0 - 1.5 * occ / wt, 0.08, 1.0)
    aos = np.clip(1.0 - 1.7 * occs / 2.6, 0.0, 1.0)
    wet = samp(drip, p - ng * (1.5 * V))
    c1 = samp(lap1, p - ng * 0.005)
    c2 = samp(lap2, p - ng * 0.01)
    k0 = np.maximum(own, 0)
    key = np.where(own >= 0, ops["ID"][k0], -1).astype(np.int64)   # kopie po obu stronach okresu mają ten sam odcień
    fresh = np.isin(lab, (R.L_FRESH, R.L_STEP, R.L_RUB))
    osz = np.where(own >= 0, ops["PRM"][k0, 0], 2.0)               # wielkość bloku / odprysku
    osz = np.where((own >= 0) & (ops["T"][k0] == R.FISS), 1.0, osz)
    muck = lab == R.L_MUCK
    src = np.zeros(len(p), np.int64) if CONC else np.where(muck, 2, fresh.astype(np.int64))
    sc, ndet = scan_sample(p, ng, src, key)
    if muck.any():                                 # miał: drugi obraz skanu z innego miejsca, żeby kafel 2 m się nie powtarzał
        ii = np.flatnonzero(muck)
        o2, n2 = scan_sample(p[ii] + np.array([0.0, 0.0, 3.1], np.float32), ng[ii], src[ii], key[ii] + 7)
        wm = smooth(-0.06, 0.06, R.fbm(p[ii], 0.9, S + 561, 2) + 0.03 * (o2[:, 8] - sc[ii, 8]))[:, None]
        sc[ii] += (o2 - sc[ii]) * wm
        ndet[ii] += (n2 - ndet[ii]) * wm
    salb, srou, sao, shgt = sc[:, 0:3], sc[:, 6], sc[:, 7], sc[:, 8]
    line, halo = crack_field(p, pidx)
    # ---------- materiał ----------
    h1 = R.hash3(key, np.int64(11), np.int64(0), S + 501)
    h2 = R.hash3(key, np.int64(12), np.int64(0), S + 502)
    h3 = R.hash3(key, np.int64(13), np.int64(0), S + 503)
    lum = salb.mean(1, keepdims=True)
    alb = salb.copy()
    amp = np.clip(osz / 1.2, 0.15, 1.0)            # małe odpryski: prawie ten sam ton co otoczenie
    zone = R.fbm(p, 6.0, S + 511, 2)[:, None]
    grey = np.clip(0.5 + 1.6 * zone, 0, 1)
    alb = alb * (1.0 + (0.16 * amp * (h1 - 0.5))[:, None])
    gl = alb.mean(1, keepdims=True)
    alb = alb + (gl - alb) * (0.45 * grey)
    alb *= 1.0 - 0.10 * grey * ((h2 < 0.5) * amp)[:, None]
    joint = np.where(lab == R.L_JOINT, 1.0, np.where(lab == R.L_KNOB, 0.6, np.where(lab == R.L_BASE, 0.5, 0.0))).astype(np.float32)
    stain_n = R.fbm(p, (0.9, 1.5, 0.9), S + 521, 3) + 0.25 * (h3 - 0.5)
    rust = joint * smooth(0.02, 0.22, stain_n) * (h2 > 0.3)
    rust_col = np.array([0.175, 0.078, 0.031], np.float32) * (lum / 0.095).clip(0.5, 1.6)
    alb = alb + (rust_col - alb) * (0.27 * rust)[:, None]
    if CRAG and not UNDER:                         # na deszczu nalot żelazisty jest rzadszy
        alb = salb * (1.0 + (0.16 * amp * (h1 - 0.5))[:, None]) * 0.5 + alb * 0.5
        alb = alb + (alb.mean(1, keepdims=True) - alb) * 0.38
    mang = joint * smooth(0.12, 0.3, R.fbm(p, 0.45, S + 531, 3)) * (h3 > 0.6)
    alb *= (1.0 - 0.55 * mang)[:, None]
    fr = fresh.astype(np.float32)[:, None]
    fg = alb.mean(1, keepdims=True)
    alb = alb + ((fg + (alb - fg) * 0.75) * 1.08 - alb) * fr
    alb = alb + (np.array([0.10, 0.052, 0.024], np.float32) * (lum / 0.095).clip(0.5, 1.5) - alb) * (0.4 * halo)[:, None]
    alb *= (1.0 - 0.8 * line)[:, None]
    alb *= np.where(lab == R.L_FISS, 0.5, 1.0)[:, None]
    alb *= (0.5 + 0.5 * aos)[:, None]
    conv = np.clip(c1 / 40.0, 0, 1) * 0.6 + np.clip(c2 / 12.0, 0, 1) * 0.4
    alb *= (1.0 + 0.22 * conv)[:, None]
    up = smooth(0.25, 0.85, na[:, 1])
    dust_n = smooth(-0.2, 0.25, R.fbm(p, 0.8, S + 541, 3) - 0.35 * shgt / 3.0)
    foot = smooth(0.9, 0.1, p[:, 1]) if not RING else np.zeros(len(p), np.float32)   # pył i wilgoć przy podstawie ściany
    dust = np.clip(up * (0.35 + 0.65 * dust_n) + 0.10 + 0.35 * foot, 0, 1) * (1.0 - smooth(0.2, 0.6, wet))
    if CRAG and not UNDER:                         # deszcz spłukuje pył: zostaje trochę w szczelinach
        dust *= 0.25
    dust_col = np.array([0.205, 0.172, 0.132], np.float32) * (0.85 + 0.3 * lum / 0.095).clip(0.8, 1.2)
    if KIND == "floor":                            # wilgotna podłoga: pył ciemniejszy niż na ścianach, ton jak płaska skała przekroju
        dust_col = dust_col * np.array([0.66, 0.68, 0.72], np.float32)
    alb = alb + (dust_col - alb) * (0.42 * dust)[:, None]
    if muck.any():                                 # ubity miał: skan bez pomarańczowej barwy, w łatach jaśniejszy i ciemniejszy
        m = salb.mean(1, keepdims=True)
        soil = (m + (salb - m) * 0.45) * np.array([0.70, 0.66, 0.60], np.float32) * (1.08 + 0.8 * R.fbm(p, 1.6, S + 571, 3)[:, None])
        alb = np.where(muck[:, None], soil * (0.5 + 0.5 * aos)[:, None], alb)
        dust = np.where(muck, 0.35 * dust, dust)
    if CONC:                                       # beton: własny kolor, szorstkość i ziarna zamiast warstw skały
        alb, srou, na = concrete(p, na, salb, srou, shgt, aos, wet)
        fresh, dust = np.zeros(len(p), bool), 0.15 * dust
    streak = smooth(-0.1, 0.25, R.vnoise(p, (0.13, 1.3, 0.13), S + 551))
    base_wet = 0.75 * smooth(0.35, 0.0, p[:, 1]) if not RING and not CRAG else 0.0
    if KIND == "floor":                            # wilgotne plamy w zagłębieniach podłogi
        base_wet = 0.85 * smooth(0.10, 0.24, R.fbm(p, 2.7, S + 581, 3)) * smooth(0.010, 0.035, -p[:, 1])
    W = np.clip(wet * (0.35 + 0.65 * streak) + base_wet, 0, 1)
    sat = alb.mean(1, keepdims=True)
    alb = (sat + (alb - sat) * (1.0 + 0.35 * W)[:, None]) * (1.0 - 0.5 * W[:, None])
    alb = np.clip(alb, 0.01, 0.85)
    rough = np.clip(srou * 0.9 + 0.08, 0.35, 1.0)
    keep = 1.0
    if CRAG and not UNDER:
        alb, rough, soft, moss = outdoor(p, na, ng, alb, lum, shgt, joint, aos, ao, conv, rough)
        alb, rough = painted(p, alb, rough, line, aos)
        alb = np.clip(alb, 0.01, 0.85)
        keep = 1.0 - 0.8 * soft                     # pod mchem i ziemią nie widać rysunku skały, za to są kępki
        g = np.stack([R.fbm(p + np.eye(3, dtype=np.float32)[i] * 0.006, 0.045, S + 861, 2) - R.fbm(p, 0.045, S + 861, 2) for i in range(3)], 1) / 0.006
        na = nrm(na + (0.35 * soft)[:, None] * (ng - na) - (0.030 * moss + 0.012 * soft)[:, None] * g)
    nfin = nrm(na + (A.detail * keep * (1.0 - 0.6 * W))[:, None] * ndet)
    rough = np.where(fresh, rough * 0.92, rough)
    rough = rough + (0.95 - rough) * dust * 0.8
    rough = rough + (0.26 - rough) * W
    aofin = np.clip(ao * (0.55 + 0.45 * sao) * (1.0 - 0.5 * line), 0, 1)
    log(f"[{tag}] |d| mediana {np.median(np.abs(val)) * 1000:.2f} mm, 99% {np.percentile(np.abs(val), 99) * 1000:.1f} mm, zastępcza normalna "
        f"{bad.mean() * 100:.1f}%; albedo {alb.mean(0).round(3)}, AO {aofin.mean():.2f}, mokre {np.mean(W > 0.3) * 100:.0f}%, pył {np.mean(dust > 0.3) * 100:.0f}%")
    # ---------- zmniejszenie do tekstury, dosunięcie wysp i zapis ----------
    cnt = ok.reshape(TH, SS, TW, SS).sum((1, 3)).astype(np.float32)
    full = cnt > 0

    def down(vals):
        img = np.zeros((Ht, Wt, 3), np.float32)
        img[ok] = vals
        return img.reshape(TH, SS, TW, SS, 3).sum((1, 3)) / np.maximum(cnt, 1)[..., None]

    _, (iy, ix) = ndimage.distance_transform_edt(~full, return_indices=True)
    nimg = nrm(down(nfin))
    maps = {"albedo.jpg": lin2srgb(down(alb)), "osn.png": nimg * 0.5 + 0.5, "orm.jpg": down(np.stack([aofin, rough, W], 1))}
    bars = rebars(xofs, xofs + MOD) if CONC and ROOF else None
    for k, img in maps.items():
        im8 = (np.clip(img[iy, ix], 0, 1) * 255 + 0.5).astype(np.uint8)
        if bars is not None:
            im8[TH - BAR_PX:, :13 * BAR_PX] = bar_patches(k)
        kw = dict(quality=95, subsampling=0) if k.endswith("jpg") else dict(optimize=True)
        Image.fromarray(im8).save(os.path.join(A.out, f"{NAME}{tag}_{k}"), **kw)
    if bars is not None:
        bv, bn, bf, bk = bars
        jit = np.random.default_rng(S + int(round(xofs * 100))).uniform(-0.25, 0.25, (len(bv), 2)) * BAR_PX   # nierówna rdza wzdłuż pręta
        tri = np.concatenate([tri, bf + len(v3)])
        v3, n3 = np.concatenate([v3, bv]), np.concatenate([n3, bn])
        uvp = np.concatenate([uvp, np.stack([(bk + 0.5) * BAR_PX, np.full(len(bk), TH - 0.5 * BAR_PX)], 1) + jit])
        log(f"[{tag}] pręty zbrojenia: {len(bf)} trójkątów")
    uvt = np.stack([uvp[:, 0] / TW, 1.0 - uvp[:, 1] / TH], 1)      # trimesh odwraca V przy zapisie glTF
    if uvt.min() < 0.0 or uvt.max() > 1.0:         # import Godota kompresuje UV zakresem siatki: jeden zły wierzchołek psuje wszystkie
        sys.exit(f"[{tag}] UV poza teksturą: {uvt.min(0)}…{uvt.max(0)}")
    org = np.array([xofs, 0, 0], np.float32) + np.array(getattr(LAY, "ORG", (0, 0, 0)) if CRAG else (0, 0, 0), np.float32)
    mesh = trimesh.Trimesh(vertices=v3 - org, faces=tri, vertex_normals=n3, process=False,
                           visual=trimesh.visual.TextureVisuals(uv=uvt, material=trimesh.visual.material.PBRMaterial(name="rock")))   # bez obrazka zastępczego w GLB
    if cap is not None:
        cv, cn, cf = cap
        flat = trimesh.Trimesh(vertices=cv - np.array([xofs, 0, 0], np.float32), faces=cf, vertex_normals=cn, process=False,
                               visual=trimesh.visual.TextureVisuals(material=trimesh.visual.material.PBRMaterial(name="cap")))
        both = trimesh.Scene()
        both.add_geometry(mesh, geom_name="skin", node_name="skin")
        both.add_geometry(flat, geom_name="cap", node_name="cap")
        mesh = both
    if CRAG and hasattr(LAY, "part"):              # osobne kamienie na wspólnych teksturach, każdy wokół swojego środka
        lab, mesh = LAY.part((v3 - org)[tri].mean(1)), trimesh.Scene()
        for k in np.unique(lab):
            used, ind = np.unique(tri[lab == k], return_inverse=True)
            p = v3[used] - org
            geo = trimesh.Trimesh(vertices=(p - 0.5 * (p.min(0) + p.max(0))) * LAY.SIZE / float(np.ptp(p, axis=0).max()), faces=ind.reshape(-1, 3), vertex_normals=n3[used], process=False,
                                  visual=trimesh.visual.TextureVisuals(uv=uvt[used], material=trimesh.visual.material.PBRMaterial(name="rock")))
            mesh.add_geometry(geo, geom_name=f"chunk_{k:02d}", node_name=f"chunk_{k:02d}")
    mesh.export(os.path.join(A.out, f"{NAME}{tag}.glb"))
    return len(tri), int(nfront)


def split_cap(sv, sf):
    """Pas obrzeża: (siatka odłupana: normalne i trójkąty, nietknięte płaszczyzny: wierzchołki, normalne, trójkąty)."""
    on = [(np.abs(sv[:, 2] - R.ZF) < 1e-5, (0.0, 0.0, 1.0))]
    if KIND in ("croof", "cfloor"):
        on.append((np.abs(sv[:, 1]) < 1e-5, (0.0, -1.0 if ROOF else 1.0, 0.0)))
    rest = np.ones(len(sf), bool)
    cv, cn, cf, k = [], [], [], 0
    for flag, nor in on:
        f = flag[sf].all(1) & rest
        rest &= ~f
        used, ind = np.unique(sf[f], return_inverse=True)
        cv.append(sv[used])
        cn.append(np.tile(np.array([nor], np.float32), (len(used), 1)))
        cf.append(ind.reshape(-1, 3) + k)
        k += len(used)
    f = sf[rest]
    fn = np.cross(sv[f[:, 1]] - sv[f[:, 0]], sv[f[:, 2]] - sv[f[:, 0]])   # normalne bez wpływu płaszczyzn: cień i rzut mają krawędź, nie zaokrąglenie
    vn = np.zeros((len(sv), 3))
    for c in range(3):
        np.add.at(vn, f[:, c], fn)
    return nrm(vn).astype(np.float32), f, (np.concatenate(cv), np.concatenate(cn), np.concatenate(cf))


os.makedirs(A.out, exist_ok=True)
cen = verts[faces].mean(1)
ext = np.stack([verts[faces][:, :, 0].min(1), verts[faces][:, :, 0].max(1)], 1)
only = set(A.only.split(",")) if A.only else None
if CRAG:
    num = seen(verts, faces) if not hasattr(LAY, "part") else np.full(len(faces), 1 << 20)      # luźny kamień leży dowolną stroną do kamery
    keep = num >= 0
    log(f"z kamery gry widać {np.mean(num > 0) * 100:.0f}% z {len(faces)} trójkątów, zostaje {keep.mean() * 100:.0f}%, rzadko widocznych {np.mean(num[keep] <= RARE) * 100:.0f}%")
    lab = trimesh.graph.connected_component_labels(trimesh.graph.face_adjacency(faces), node_count=len(faces))
    hi = np.full(lab.max() + 1, -9.0)
    np.maximum.at(hi, lab, verts[faces][:, :, 1].max(1))
    if UNDER:                                      # płyta pod kamieniami leży pod podłogą sztolni
        keep &= verts[faces][:, :, 1].max(1) > LAY.GROUND + 0.06
    keep &= (hi[lab] > (0.13 if not UNDER else 0.02)) & (np.bincount(lab)[lab] > 8)   # bez garbów płyty gruntu ledwo nad ziemią i okruchów w środku bryły
    faces, cen, ext, num = faces[keep], cen[keep], ext[keep], num[keep]
    x0, x1, y0, y1 = cen[:, 0].min(), cen[:, 0].max(), cen[:, 1].min(), cen[:, 1].max()
    COLS, n = max(round((x1 - x0) / 8.0), 1), max(round((y1 - y0) / 5.7), 1)
    MOD, LAP = (x1 - x0) / COLS, 0.0               # moduły dzielą wierzchołki na styku, więc nie zachodzą na siebie
    ROWS = [(y0 + (y1 - y0) * k / n, y0 + (y1 - y0) * (k + 1) / n) for k in range(n)]
    ROWS[-1] = (ROWS[-1][0], 1e9)
    cen = cen - np.array([x0, 0.0, 0.0], np.float32)
    cen[:, 0] = np.clip(cen[:, 0], 0.0, x1 - x0 - 1e-3)
total = 0
for r, (ya, yb) in enumerate(ROWS):
    for c in range(COLS):
        tag = "abcd"[c] + str(r) if not RING else f"{KIND}_{'abcd'[c]}"
        if only and tag not in only:
            continue
        sel = (cen[:, 0] >= c * MOD - LAP) & (cen[:, 0] < (c + 1) * MOD + LAP) & (cen[:, 1] >= ya - (LAP if r else 0.0)) & (cen[:, 1] < yb + LAP)
        if RING:                                       # każdy trójkąt, który sięga modułu: na szwie okresu siatka z obu stron jest inna i duże trójkąty
            sel |= (ext[:, 1] > c * MOD - 0.02) & (ext[:, 0] < (c + 1) * MOD + 0.02)   # płaszczyzny przekroju, brane po środku, zostawiały dziurę
        if not sel.any():
            continue
        used = np.unique(faces[sel])
        remap = np.full(len(verts), -1, np.int64)
        remap[used] = np.arange(len(used))
        sv = verts[used]
        sf, sn, cap = remap[faces[sel]], normals[used], None
        if RING:
            sf = sf[(sv[sf][:, :, 2] > Z_CUT).any(1)]
            sn, sf, cap = split_cap(sv, sf)
            keep = np.unique(sf)
            remap = np.full(len(sv), -1, np.int64)
            remap[keep] = np.arange(len(keep))
            sv, sn, sf = sv[keep], sn[keep], remap[sf]
            log(f"[{tag}] nietknięte płaszczyzny: {len(cap[2])} trójkątów")
        n, nf = bake(tag, sv, sf, sn, c * MOD if not CRAG else AX, cap, num[sel] if CRAG else None)
        total += n
        log(f"[{tag}] zapisano: {n} trójkątów ({nf} na stronie frontowej), x {sv[:, 0].min():.2f}…{sv[:, 0].max():.2f}, "
            f"y {sv[:, 1].min():.2f}…{sv[:, 1].max():.2f}, z {sv[:, 2].min():.2f}…{sv[:, 2].max():.2f}")
log(f"gotowe: {total} trójkątów w {A.out}")
