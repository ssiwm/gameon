"""Skała podziemi, krok 1: geometria pasa powtarzalnego w poziomie (PERIOD = 32,04 m). Krok 2: `rock_bake.py`.
Rodzaje (`--kind`): ściana tła (12,2 m wysokości) oraz pasy obrzeża wnętrza: strop i boki (`roof`), podłoga (`floor`) i to samo z betonu
(`croof`, `cfloor`). `crag` to skała na powierzchni (ostaniec, zbocza wychodni 1.1): bez okresu, z bloków z `crag_layout.py`, na których
staje ten sam rysunek przełomów, tylko płytszy i rzadszy.

Powierzchnia powstaje jak przy strzelaniu i obrywce: koperta wyrobiska + kolejne skale odprysków (1,9 m → 19 cm). Każdy odprysk to wycięty
wypukły wielościan: płaszczyzna przełomu (część wzdłuż jednego z trzech systemów spękań, reszta świeży przełom pod losowym kątem), 4–6 ścianek
rozchylonych na zewnątrz i dno nie głębsze niż zadane. Część operacji dokłada wystające bloki. Potem szczeliny V wzdłuż spękań, urobek przy
ociosie i mikroodpryski 9 i 5 cm (tylko do wypieku, głównie na wypukłych krawędziach). Pole na siatce wokseli → marching cubes → decymacja;
lista operacji trafia do npz, żeby wypiek liczył dokładne pole w każdym tekselu.

Okres: liczymy [−XM, PERIOD + XM]; operacje stawiamy tylko w [0, PERIOD), a te przy brzegu dostają kopię przesuniętą o ±PERIOD (`push`).
Marginesy na koniec są przepisane z obrazu okresowego, więc lewy brzeg modułu 0 pasuje do prawego brzegu ostatniego.

Oś z modelu ściany: 0 = tył skały, +z ku kamerze; gra stawia model na `Rockskin3D.Z_OFS`. y = 0 to wierzch podłogi.

Pas obrzeża: x wzdłuż obrysu, y = 0 na linii kafla (strop: skała nad nią, podłoga: pod nią), z jak w grze, przekrój na ZF = 1,1 m. Skała tylko
się cofa: nic nie wychodzi w otwór ani przed przekrój. Na krawędzi przekroju (warga) dochodzą odpryski ukośne do obu powierzchni; szum
wzdłuż krawędzi zostawia między nimi bloki sięgające linii kafla. Podłoga jest płytka (głębokości: `rock_lib._prof`), a w zagłębieniach leży
miał z kamieniami. Płaszczyzna przekroju zostaje idealnie równa: ten kawałek siatki dostaje w grze materiał sąsiednich kafli.
Użycie: python rock_gen.py <katalog roboczy> [--kind wall] [--seed 101] [--tris 190000]   (ściana: ok. 1,5 min, 8 GB RAM; wynik: strip.npz)
"""
import argparse
import math
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from scipy import ndimage
from scipy.spatial import HalfspaceIntersection
from skimage import measure
import fast_simplification

import rock_lib as R

ap = argparse.ArgumentParser()
ap.add_argument("work")
ap.add_argument("--kind", choices=list(R.KIND), default="wall")
ap.add_argument("--seed", type=int, default=0)
ap.add_argument("--tris", type=int, default=0)
ap.add_argument("--relief", type=float, default=0.0)
ap.add_argument("--fiss", type=float, default=5.0)     # szczelin na 180 m² ściany
ap.add_argument("--cracks", type=float, default=90.0)  # rys (tylko tekstura) na 180 m²
ap.add_argument("--voxel", type=float, default=0.0)    # `crag`: szkic z większym wokselem (0.05), bez mikroodprysków
ap.add_argument("--layout", default="")                # `crag`: nazwa układu z `crag_layout.LAYOUTS`
A = ap.parse_args()
CRAG = A.kind == "crag"
RING = A.kind not in ("wall", "crag")              # pas obrzeża
ROOF = A.kind in ("roof", "croof")
CONC = A.kind in ("croof", "cfloor")
SG = -1.0 if ROOF else 1.0                         # zwrot osi y na zewnątrz skały (strop: w dół)
V = (A.voxel or 0.03) if not RING else (0.02 if ROOF else 0.015)   # woksel (m); podłoga jest płytka, więc gęściej
NPER = int(round(R.PERIOD / V))                    # wokseli na okres
MG = int(round(2.22 / V))                          # margines po obu stronach okresu (wokseli)
XM = MG * V
Y0, Y1 = (-0.36, 12.24) if not RING else ((-0.10, 0.94) if ROOF else (-0.345, 0.09))
Z0, Z1 = (-1.20, 1.71) if not RING else (-2.90, 1.26)
AX = 0.0                                           # `crag`: x kotwicy układu w siatce (m)
if CRAG:
    import crag_layout
    LAY, CRAG_SEED = crag_layout.LAYOUTS[A.layout]
    (bx0, bx1), (Y0, Y1), (Z0, Z1) = LAY.box
    AX = math.ceil(-bx0 / V) * V
    NPER, MG = int(math.ceil((bx1 - bx0) / V)), 1  # bez okresu i bez marginesów
ZFRONT = 0.92                                      # urobek nie dalej ku kamerze (m, układ modelu): na podłodze gry to z = −1,8
OCT = (1.9, 1.05, 0.6, 0.34, 0.19)                 # skale odprysków (m)
DENS = (1.0, 1.15, 1.05, 0.75, 0.5)                # odprysków na s² powierzchni
PJ = (0.7, 0.62, 0.52, 0.45, 0.35)                 # udział przełomów wzdłuż spękań
PADD = (0.18, 0.10, 0.0, 0.0, 0.0)                 # udział wystających bloków
TILT = (18, 26, 36, 45, 50)                        # największe odchylenie świeżego przełomu (st.)
DEP = ((0.04, 0.17), (0.04, 0.15), (0.035, 0.13), (0.03, 0.11), (0.03, 0.10))
DMAX = (0.42, 0.60, 0.72, 0.80, 0.85)              # limit głębokości pod kopertą po każdej skali (m, × relief)
MICRO = (0.09, 0.05)                               # mikroodpryski: tylko tekstura
OPEN = 0.04 if not CRAG else max(0.055, 1.5 * V)   # promień otwarcia morfologicznego: usuwa płatki cieńsze niż 8 cm (m)
FABRIC = 0.75                                      # jaka część odprysków ciągnie się wzdłuż łupliwości
FLAT = 0.8                                         # gęstość dodatkowych odprysków na zbyt płaskich miejscach

if CRAG:                                           # zwietrzała skała: rzadsze i płytsze odpryski, więcej wzdłuż ciosu
    OCT = (1.5, 0.85, 0.48, 0.27, 0.16)
    DENS = (0.40, 0.55, 0.42, 0.28, 0.20)
    PJ = (0.8, 0.72, 0.62, 0.5, 0.4)
    PADD = (0.0, 0.0, 0.0, 0.0, 0.0)
    DMAX = (0.22, 0.32, 0.40, 0.45, 0.48)
    FLAT = 0.05
    EDGY = (0.5, 0.14, 0.06, 0.04, 0.03)           # waga płaskiego lica przy losowaniu miejsc: lica bloków zostają duże, kruszą się krawędzie
    INSET = (0.10, 0.24)                           # m: tyle bloku mogą zabrać dwie największe skale (`Crag.cores`)
# pasy obrzeża: mniejsze skale i płaskie łuszczyny (głębokość od 4% szerokości), na największych prawie bez przechyłu — strop pęka warstwami
AMIN = 0.12                                        # najmniejszy zapas głębokości, przy którym odprysk ma sens (część s)
if RING:
    OCT, AMIN = ((1.5, 0.85, 0.48, 0.27, 0.15) if ROOF else (0.9, 0.5, 0.3, 0.17, 0.10)), 0.04
    TILT = (7, 12, 24, 38, 48)
    OPEN = max(0.5 * OPEN, 1.5 * V)
# krawędź przekroju (warga)
EDGE = {"roof": 0.44, "floor": 0.10, "croof": 0.27, "cfloor": 0.09}.get(A.kind, 0.0)   # głębokość po skosie (m)
EDGE_N = (1.6, 2.0, 2.2, 2.2, 2.0)                 # prób na odcinek krawędzi długości s
EDGE_Z = (0.30, 0.80) if ROOF else (0.45, 0.90)    # od tyłu odprysk wargi zamyka spękanie w tym pasie z: nad postaciami strop zostaje cały
REACH = 0.60 if ROOF else 0.12                     # do tylu m od linii kafla odłupany jest przekrój
FACE = 0.32 if ROOF else 0.12                      # największe wcięcie w przekrój (m)
DK = (0.5, 0.72, 0.86, 0.95, 1.0)                  # część największej głębokości po każdej skali
DEEPEST = 0.80 if ROOF else 0.26                   # najgłębszy wyłom w przekroju (m): gra wycina z kafli `Rockring3D.CUT` = 0,82 i 0,27 m

t0 = time.time()
S = A.seed or (CRAG_SEED if CRAG else {"wall": 101, "roof": 211, "floor": 307, "croof": 401, "cfloor": 503}[A.kind])
RELIEF = A.relief or (1.0 if RING or CRAG else 0.65)
TRIS = A.tris or (LAY.TRIS if CRAG else {"wall": 190000, "roof": 40000, "floor": 36000, "croof": 24000, "cfloor": 20000}[A.kind])
DMAX = tuple(v * RELIEF for v in DMAX)
AREA = (NPER * V if CRAG else R.PERIOD) * (Y1 if not RING else 4.6)   # pole w rzucie (m²)
rng = np.random.default_rng(S)
CFG = {"seed": S, "relief": RELIEF, "kind": A.kind}
xs = ((np.arange(NPER + 2 * MG + 1) - MG) * V).astype(np.float32)
ys = (Y0 + np.arange(int(round((Y1 - Y0) / V)) + 1) * V).astype(np.float32)
zs = (Z0 + np.arange(int(round((Z1 - Z0) / V)) + 1) * V).astype(np.float32)
X0 = float(xs[0])
nx, ny, nz = len(xs), len(ys), len(zs)


def log(msg):
    print(f"[{time.time() - t0:6.1f} s] {msg}", flush=True)


assert CRAG or abs(NPER * V - R.PERIOD) < 1e-9
log(f"siatka {nx}x{ny}x{nz} = {nx * ny * nz / 1e6:.1f} M wokseli, woksel {V * 100:.1f} cm, okres {R.PERIOD} m")

# ---------- koperta (w przestrzeni pofalowanej) ----------
d = np.empty((nx, ny, nz), np.float32)
WX, WY, WZ = (np.empty((nx, ny, nz), np.float32) for _ in range(3))
Yg, Zg = np.meshgrid(ys, zs, indexing="ij")
step = max(1, int(4e6 // (ny * nz)))
for i in range(0, nx, step):
    xx = xs[i:i + step]
    P = np.stack(np.broadcast_arrays(xx[:, None, None], Yg[None], Zg[None]), -1).reshape(-1, 3).astype(np.float32)
    Pw = R.warp(P, CFG)
    sh = (len(xx), ny, nz)
    d[i:i + step] = R.base_eval(Pw, CFG).reshape(sh)
    WX[i:i + step], WY[i:i + step], WZ[i:i + step] = (Pw[:, a].reshape(sh) for a in range(3))
del Yg, Zg, P, Pw
log("koperta policzona")
OWN = np.full(d.shape, -1, np.int32)
OPL = np.zeros(d.shape, np.int8)
WET = np.zeros(d.shape, np.float16)


def sync(grid):
    """Marginesy = obraz okresowy środka (różnice rzędu zaokrągleń float32, ale brzegi modułów mają pasować co do bitu)."""
    grid[:MG] = grid[NPER:NPER + MG]
    grid[MG + NPER:] = grid[MG:2 * MG + 1]


def samp(grid, p, order=1):
    return ndimage.map_coordinates(grid, np.stack([(p[:, 0] - X0) / V, (p[:, 1] - Y0) / V, (p[:, 2] - Z0) / V]), order=order, mode="nearest")


def gnormal(P, h):
    g = np.stack([samp(d, P + e * h) - samp(d, P - e * h) for e in np.eye(3, dtype=np.float32)], 1)
    return R.nrm(g).astype(np.float32)


def band():
    """Woksele powierzchni w jednym okresie (indeksy płaskie w całej siatce)."""
    return np.flatnonzero(np.abs(d[MG:MG + NPER]).ravel() < 0.5 * V) + MG * ny * nz


def surface_points(n, h, w=None, fi=None):
    if fi is None:
        fi = band()
    n = int(n)
    if n <= 0 or len(fi) == 0:
        return np.zeros((0, 3), np.float32), np.zeros((0, 3), np.float32)
    sel = rng.choice(fi, size=n, p=None if w is None else w / w.sum())
    ix, iy, iz = np.unravel_index(sel, d.shape)
    P = np.stack([xs[ix], ys[iy], zs[iz]], 1) + rng.uniform(-0.5 * V, 0.5 * V, (n, 3)).astype(np.float32)
    N = gnormal(P, h)
    P = P - samp(d, P)[:, None] * N
    return P.astype(np.float32), N


# ---------- spękania ----------
J0 = R.nrm(np.array([[0.10, -0.22, 0.97], [0.93, 0.12, 0.35], [-0.22, 0.93, 0.29]], np.float32))
if CRAG:                                           # cios prawie prostopadły: ławice poziome, spękania pionowe
    J0 = R.nrm(np.array([[0.08, -0.10, 0.99], [0.98, 0.07, 0.18], [-0.10, 0.99, 0.09]], np.float32))


def joints_at(q):
    a = 0.2 * math.sin(2 * math.pi * q[0] / (R.PERIOD / 3) + 1.3) + 0.5 * float(R.vnoise(q[None].astype(np.float32), 6.0, S + 41)[0])
    ca, sa = math.cos(a), math.sin(a)
    Rz = np.array([[ca, -sa, 0], [sa, ca, 0], [0, 0, 1]], np.float32)
    return J0 @ Rz.T


def rand_perp(n):
    e1, e2 = R.basis(n)
    a = rng.uniform(0, 2 * math.pi)
    return math.cos(a) * e1 + math.sin(a) * e2


def jitter(n, deg):
    th = math.radians(rng.normal(0.0, deg))
    return R.nrm(n + math.tan(th) * rand_perp(n))


# ---------- operacje ----------
ops = R.Ops()
STAT = {"bbox_fail": 0}


def push(typ, c, planes, lo, hi, grid=True, prm=(0.0, 0.0, 0.0, 0.0)):
    """Dopisuje operację i jej kopie po drugiej stronie okresu (te same losowe cechy). Zwraca numery."""
    k = ops.add(typ, c, planes, lo, hi, grid, prm)
    ids = [k]
    m = R.WMAX + V
    if CRAG:
        return ids
    for sh in ((R.PERIOD,) if lo[0] - m < XM else ()) + ((-R.PERIOD,) if hi[0] + m > R.PERIOD - XM else ()):
        dx = np.array([sh, 0.0, 0.0], np.float64)
        ids.append(ops.add(typ, c + dx, planes, lo + dx, hi + dx, grid, prm, pid=k))
    return ids


def bbox(c, planes, margin, inner, most=12.0):
    """Prostopadłościan otaczający wielościan {n·(p−c) <= o}; inner = punkt wewnętrzny względem c."""
    hs = np.array([[n[0], n[1], n[2], -o] for (n, o, _) in planes], np.float64)
    try:
        v = HalfspaceIntersection(hs, np.asarray(inner, np.float64)).intersections
        if not np.all(np.isfinite(v)) or len(v) < 4:
            raise ValueError
        lo, hi = v.min(0), v.max(0)
        if np.any(hi - lo > most):
            raise ValueError
    except Exception:                                  # qhull zgłasza własny typ błędu; taka operacja po prostu odpada
        STAT["bbox_fail"] += 1
        return None
    return c + lo - margin, c + hi + margin


def chip_box(c, n, e1, e2, N, R_, lo_, hi_, margin):
    """Obwiednia odprysku: |x·e1|, |x·e2| <= R_, wzdłuż N od lo_ do hi_ (względem c), nad płaszczyzną przełomu."""
    nN = max(float(n @ N), 0.2)
    pts = []
    for a in (-R_, R_):
        for b in (-R_, R_):
            for u in (lo_, hi_):
                t = (u - a * float(e1 @ N) - b * float(e2 @ N)) / nN
                pts.append(a * e1 + b * e2 + max(t, 0.0) * n)
    pts = np.array(pts, np.float32)
    return c + pts.min(0) - margin, c + pts.max(0) + margin


def apply_grid(ids):
    n = 0
    for k in ids:
        typ, c, planes, lo, hi, _, prm, _ = ops.rows[k]
        m = R.WMAX
        i0, i1 = max(int(math.ceil((lo[0] - m - X0) / V)), 0), min(int(math.floor((hi[0] + m - X0) / V)) + 1, nx)
        j0, j1 = max(int(math.ceil((lo[1] - m - Y0) / V)), 0), min(int(math.floor((hi[1] + m - Y0) / V)) + 1, ny)
        k0, k1 = max(int(math.ceil((lo[2] - m - Z0) / V)), 0), min(int(math.floor((hi[2] + m - Z0) / V)) + 1, nz)
        if i1 <= i0 or j1 <= j0 or k1 <= k0:
            continue
        N_ = np.zeros((R.MAXP, 3), np.float32)
        O_ = np.full(R.MAXP, 1e9, np.float32)
        for i, (nn, o, _) in enumerate(planes):
            N_[i], O_[i] = nn, o
        n += R.grid_op(d, OWN, OPL, WX, WY, WZ, i0, i1, j0, j1, k0, k1, typ, c, N_, O_, len(planes), prm, lo, hi, k)
    return n


def make_chip(q, N, s, tilt, pj, grid=True, depth=(0.06, 0.28), lat=(0.28, 0.56), lim=None, floor=(0.03, 0.14), walls=()):
    Jl = joints_at(q)
    if rng.random() < pj:
        w = np.abs(Jl @ N) ** 2 + 0.12
        j = rng.choice(3, p=w / w.sum())
        n = Jl[j] * (1.0 if Jl[j] @ N >= 0 else -1.0)
        n = jitter(n, 6.0)
        if n @ N < 0.35:
            n = R.nrm(n + (0.35 - n @ N) * 1.5 * N)
        lab_f = R.L_JOINT
    else:
        th = math.radians(min(abs(rng.normal(0.0, 0.55 * tilt)), tilt))
        n = R.nrm(math.cos(th) * N + math.sin(th) * rand_perp(N))
        lab_f = R.L_FRESH
    h = s * rng.uniform(*depth)
    if lim is not None:                                # lim = (normalna koperty, pozostały zapas głębokości)
        Nb, allow = lim
        if allow < AMIN * s:
            return []
        h = min(h, 0.8 * allow / max(float(Nb @ N), 0.3))
    c = q - h * N
    e1, e2 = R.basis(n)
    m = int(rng.integers(4, 7))
    phi0 = rng.uniform(0, 2 * math.pi)
    if rng.random() < FABRIC:                          # wydłużenie wzdłuż łupliwości skały (rozrzut ok. 20 st.)
        fab = np.cross(Jl[0], Jl[2])
        psi, asp = math.atan2(float(fab @ e2), float(fab @ e1)) + rng.normal(0.0, 0.35), rng.uniform(1.3, 2.4)
    else:
        psi, asp = rng.uniform(0, math.pi), rng.uniform(1.0, 1.6)
    flo, fhi = (22, 58) if s > 0.4 else (38, 68)       # drobne odpryski są płytsze i bardziej otwarte
    planes = [(-n, 0.0, lab_f)]
    angs = []
    for i in range(m):
        phi = phi0 + 2 * math.pi * i / m + rng.uniform(-0.3, 0.3)
        t = math.cos(phi) * e1 + math.sin(phi) * e2
        lab = R.L_STEP
        if rng.random() < 0.4:
            cand = Jl - (Jl @ n)[:, None] * n
            ln = np.linalg.norm(cand, axis=1) + 1e-9
            al = (cand @ t) / ln
            jb = int(np.argmax(np.abs(al)))
            if abs(al[jb]) > 0.75 and ln[jb] > 0.5:
                t = cand[jb] / ln[jb] * np.sign(al[jb])
                lab = R.L_JOINT
        ang = phi - psi
        ell = 1.0 / math.sqrt((math.cos(ang) / asp) ** 2 + math.sin(ang) ** 2)
        rr = s * rng.uniform(*lat) * ell / math.sqrt(asp)
        tb = math.tan(math.radians(rng.uniform(flo, fhi)))
        k_ = math.sqrt(1 + tb * tb)
        planes.append(((t - tb * n) / k_, rr / k_, lab))
        angs.append(math.atan2(float(t @ e2), float(t @ e1)))
    angs.sort()
    for i in range(len(angs)):                         # domknięcie: luka kątowa > 150 st. → dodatkowa ścianka
        g = (angs[(i + 1) % len(angs)] - angs[i]) % (2 * math.pi)
        if len(angs) == 1 or g > 2.6:
            am = angs[i] + 0.5 * g
            t = math.cos(am) * e1 + math.sin(am) * e2
            planes.append(((t - 0.36 * n) / 1.063, s * 0.45 / 1.063, R.L_STEP))
    Rc = 1.05 * s                                      # twardy limit szerokości
    for ax in (e1, -e1, e2, -e2):
        planes.append((ax, Rc, R.L_STEP))
    hb = h + s * rng.uniform(*floor)
    tp = 0.4 * s + 0.12
    planes.append((-N, hb - h, R.L_FRESH))             # dno: nie głębiej niż hb pod powierzchnią
    if lim is not None:                                # limit głębokości pod kopertą, płaszczyzna lekko przechylona
        Nj = jitter(Nb, 7.0)
        planes.append((-Nj, max(0.02 * s, allow * rng.uniform(0.75, 1.0) + float(Nj @ (c - q))), R.L_FRESH))
    for nw, pw in walls:                               # dodatkowe ścianki przez zadany punkt
        planes.append((nw, float(nw @ (pw - c)), R.L_JOINT))
    planes.append((N, tp + h, R.L_FRESH))              # góra: ogranicza obszar (powietrze)
    if s > 0.35:
        bb = bbox(c, planes, 0.03 + 0.04 * s, 0.02 * s * n + 0.01 * s * N)
        if bb is None:
            return []
    else:
        bb = chip_box(c, n, e1, e2, N, Rc, -(hb - h), tp + h, 0.03 + 0.04 * s)
    return push(R.SUB, c, planes, bb[0], bb[1], grid, prm=(s, 0.0, 0.0, 0.0))


def make_knob(q, N, s):
    Jl = joints_at(q)
    bury = s * rng.uniform(0.28, 0.48)
    c = q - bury * N
    if samp(d, c[None])[0] > -0.02:
        return []
    planes = []
    js = rng.choice(3, size=2, replace=False)
    nj = jitter(Jl[js[0]], 6.0)
    for sg in (1.0, -1.0):
        planes.append((sg * nj, s * rng.uniform(0.24, 0.55), R.L_JOINT))
    nj = jitter(Jl[js[1]], 8.0) * (1.0 if rng.random() < 0.5 else -1.0)
    planes.append((nj, s * rng.uniform(0.24, 0.5), R.L_JOINT))
    for _ in range(int(rng.integers(5, 8))):
        planes.append((R.nrm(rng.normal(size=3)).astype(np.float32), s * rng.uniform(0.3, 0.55), R.L_KNOB))
    e1, e2 = R.basis(N)
    for ax in (N, -N, e1, -e1, e2, -e2):
        planes.append((ax, s * 0.62, R.L_KNOB))
    bb = bbox(c, planes, 0.1 + 0.3 * s, np.zeros(3))
    return [] if bb is None else push(R.ADD, c, planes, bb[0], bb[1], prm=(s, 0.0, 0.0, 0.0))


def fib(n):
    i = np.arange(n) + 0.5
    phi = np.arccos(1 - 2 * i / n)
    th = math.pi * (1 + 5 ** 0.5) * i
    return np.stack([np.cos(th) * np.sin(phi), np.sin(th) * np.sin(phi), np.cos(phi)], 1).astype(np.float32)


def make_stone(c, s, flat=0.4, grid=True):
    Q, _ = np.linalg.qr(rng.normal(size=(3, 3)))
    a = R.nrm(np.array([0.0, 1.0, 0.0]) + 0.35 * rng.normal(size=3))
    planes = []
    for u in fib(int(rng.integers(10, 14))) @ Q.T.astype(np.float32):
        u = jitter(u, 12.0)
        planes.append((u, 0.5 * s * rng.uniform(0.72, 1.0) * (1 - flat * float(u @ a) ** 2), R.L_RUB))
    bb = (c - 0.95 * s, c + 0.95 * s) if s < 0.06 else bbox(c, planes, 0.02 + 0.3 * s, np.zeros(3))
    return [] if bb is None else push(R.ADD, c, planes, bb[0], bb[1], grid, prm=(s, 0.0, 0.0, 0.0))


def make_fissure(q, N):
    Jl = joints_at(q)
    w = (1.0 - np.abs(Jl @ N) ** 2 + 0.05) * np.array([0.6, 1.0, 1.0])
    J = jitter(Jl[rng.choice(3, p=w / w.sum())], 4.0)
    Rd, w0, dep = rng.uniform(0.8, 2.6), rng.uniform(0.05, 0.085), rng.uniform(0.12, 0.3)
    if RING and not ROOF:                              # płytka podłoga: wąska i płytka rysa
        w0, dep = 0.6 * w0, 0.28 * dep
    ext = np.minimum(Rd * np.sqrt(np.clip(1 - J ** 2, 0, 1)) + w0 + 0.04 + 2 * V, 0.95 * XM)
    return push(R.FISS, q, [(J, 0.0, R.L_FISS)], q - ext, q + ext, prm=(w0, -dep if RING else dep, Rd, float(S * 7 + len(ops))))


def skip(q):
    if CRAG:
        return q[1] < -0.2 or q[2] < Z0 + 0.4
    if RING:
        return q[2] < Z0 + 0.15 or abs(q[1]) > REACH + 0.05
    return q[1] < -0.2 or q[1] > Y1 - 0.12


def ss(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def allowed(k, q, gb, bv, extra):
    """Ile jeszcze można odłupać w punkcie q (m): ściana liczy od koperty, pas obrzeża od linii kafla albo od płaszczyzny przekroju."""
    if CRAG:
        return LAY.depth(q - (AX, 0.0, 0.0), DMAX[k] + extra) + float(bv)
    if not RING:
        return DMAX[k] + extra + float(bv)
    if gb[2] > 0.9:
        return DK[k] * FACE * (1.0 - ss(0.1, REACH, abs(float(q[1])))) + R.ZF_LOOSE + float(bv)
    lim, step = R.depth_max(q, S, A.kind)
    return DK[k] * lim + extra + step + SG * float(q[1])


def mark_wet(q, r, val, inside):
    """Wilgoć w promieniu r od q na powierzchni, także po drugiej stronie okresu; `inside(X, Y, Z)` zawęża obszar."""
    for sh in (0.0, R.PERIOD, -R.PERIOD):
        x = float(q[0]) + sh
        i0, i1 = max(int(math.floor((x - r - X0) / V)), 0), min(int((x + r - X0) / V) + 2, nx)
        j0, j1 = max(int(math.floor((q[1] - r - Y0) / V)), 0), min(int((q[1] + r - Y0) / V) + 2, ny)
        k0, k1 = max(int(math.floor((q[2] - r - Z0) / V)), 0), min(int((q[2] + r - Z0) / V) + 2, nz)
        if i1 <= i0 or j1 <= j0 or k1 <= k0:
            continue
        X, Y, Z = (xs[i0:i1] - x)[:, None, None], (ys[j0:j1] - q[1])[None, :, None], (zs[k0:k1] - q[2])[None, None, :]
        WET[i0:i1, j0:j1, k0:k1][inside(X, Y, Z) & (np.abs(d[i0:i1, j0:j1, k0:k1]) < 2.5 * V)] = val


def place(P, Nn, k, s, padd=None, extra=0.0):
    """Stawia odpryski (i bloki) skali k w punktach P; extra = dodatkowy zapas głębokości. Zwraca (odpryski, bloki)."""
    Pw = R.warp(P, CFG)
    if CRAG:                                       # kopertą jest bryła z bloków sprzed odprysków
        bv = samp(D0, P)
        gb = R.nrm(np.stack([samp(D0, P + e * 0.12) - samp(D0, P - e * 0.12) for e in np.eye(3, dtype=np.float32)], 1)).astype(np.float32)
    else:
        bv, gb = R.base_eval(Pw, CFG, grad=True)
    nch = nkn = 0
    for i in rng.permutation(len(P)):
        q, N = P[i], Nn[i]
        if skip(q) or (CRAG and LAY.keep(q - (AX, 0.0, 0.0), N, s)):
            continue
        if samp(d, q[None])[0] > 0.25 * s:             # powierzchnia już wycięta przez wcześniejszy odprysk tej skali
            continue
        off = min(0.6 * s, 0.08) if RING else 0.6 * s   # powietrze pod stropem i nad podłogą ma w siatce tylko 9–10 cm
        if k > 0 and samp(d, (q + off * N)[None])[0] < (0.55 * off if RING else 0.33 * s):   # dno zagłębienia: bez kolejnych odprysków (inaczej studnie)
            continue
        if rng.random() < (PADD[k] if padd is None else padd):
            ids = make_knob(Pw[i], N, s)
            nkn += len(ids) > 0
        else:
            ids = make_chip(Pw[i], N, s, TILT[k], PJ[k], depth=DEP[k], lim=(gb[i], allowed(k, Pw[i], gb[i], bv[i], extra)))
            nch += len(ids) > 0
        apply_grid(ids)
    return nch, nkn


def edge_pass(k, s):
    """Warga przekroju: odpryski na krawędzi, ukośne do obu powierzchni. Szum wzdłuż krawędzi daje na przemian wyłomy i prawie całe bloki."""
    D = R.nrm(np.array([0.0, SG, 1.0], np.float32))
    n = int(round(EDGE_N[k] * R.PERIOD / s * (0.55 if CONC else 1.0)))
    P = np.stack([rng.uniform(0, R.PERIOD, n), np.zeros(n), np.full(n, R.ZF + R.ZF_LOOSE)], 1).astype(np.float32)
    amp = np.clip(0.5 + 1.7 * R.fbm(P, 2.1 if ROOF else 1.3, S + 61, 2), 0.0, 1.0) ** (1.0 if A.kind == "roof" else 1.6)
    amp = 0.10 + 1.05 * amp if A.kind == "roof" else 1.1 * amp
    t = np.zeros(n, np.float32)
    for _ in range(40):                                # od krawędzi w głąb do powierzchni po wcześniejszych odpryskach
        v = np.maximum(samp(d, P - t[:, None] * D), 0.0)
        t += v
    P = P - t[:, None] * D
    G = gnormal(P, max(1.5 * V, s / 3.0))
    Pw = R.warp(P, CFG)
    made = 0
    for i in range(n):
        allow = DK[k] * EDGE * float(amp[i]) + R.ZF_LOOSE + ((0.3 if ROOF else 0.06) * s if k >= 2 else 0.0) - float(t[i])
        if allow <= 0.0:
            continue
        N = jitter(R.nrm(0.55 * D + 0.45 * G[i]), 12.0)
        wall = jitter(np.array([0.0, 0.0, -1.0], np.float32), 14.0).astype(np.float32)
        pw = np.array([Pw[i, 0], 0.0, rng.uniform(*EDGE_Z)], np.float32)
        if float(wall @ (pw - Pw[i])) < 0.04:          # ścianka wypadła przed punktem odprysku
            continue
        ids = make_chip(Pw[i], N.astype(np.float32), s, TILT[k] + 12, PJ[k], depth=(0.10, 0.36), lat=(0.26, 0.58), lim=(D, allow), floor=(0.02, 0.10),
                        walls=((wall, pw),))
        apply_grid(ids)
        made += len(ids) > 0
    return made


def flat_points(s, dens):
    """Punkty na zbyt płaskich miejscach: dno dużych odprysków na limicie głębokości (inaczej wygląda jak tynk)."""
    fi = band()
    rough = np.abs(ndimage.laplace(ndimage.gaussian_filter(d, 1.2))) * (0.02 / V)
    rough = ndimage.gaussian_filter(rough.astype(np.float32), 0.10 / V).ravel()[fi]
    fi = fi[rough < np.percentile(rough, 35)]
    area = len(fi) * V * V
    P, Nn = surface_points(dens * area / (s * s), max(1.5 * V, s / 2.5), fi=fi)
    return P, Nn, area


def core(under):
    """Rdzeń: skała głębiej niż `under` m pod kopertą (w pasie obrzeża: pod `rock_lib._core_dep`) wraca."""
    k = ops.add(R.CORE, (0.0, 0.0, 0.0), [(np.array([0.0, 1.0, 0.0], np.float32), 0.0, R.L_FRESH)], (-1e3,) * 3, (1e3,) * 3,
                True, prm=(float(R.KIND[A.kind]), under, RELIEF, float(S)))
    return apply_grid([k])


def break_straight():
    """Krawędź przekroju prosta na odcinku ok. pół metra (dno jednego odprysku) wygląda jak ucięta nożem: drobne odpryski ją łamią."""
    kz = int(round((R.ZF - zs[0]) / V)) - 1
    rock = d[:, :, kz] < 0
    jj = np.argmax(rock, 1) if ROOF else ny - 1 - np.argmax(rock[:, ::-1], 1)   # pierwsza skała od strony otworu
    prof = ndimage.median_filter(ys[jj], 3, mode="nearest")
    h = int(round(0.13 / V))                           # odchyłka od cięciwy w trzech punktach odcinka 52 cm
    p = [np.roll(prof, -h * k) for k in (-2, -1, 0, 1, 2)]
    dev = np.max([np.abs(p[k] - (p[0] + (p[4] - p[0]) * 0.25 * k)) for k in (1, 2, 3)], axis=0)
    ok = np.flatnonzero((dev < 0.013) & (xs >= 0.0) & (xs < R.PERIOD))
    D, taken, made = R.nrm(np.array([0.0, SG, 1.0], np.float32)), [], 0
    for i in rng.permutation(ok):
        x = float(xs[i])
        if any(abs(x - t) < 0.17 for t in taken):
            continue
        taken.append(x)
        dep = -SG * float(prof[i])
        s = min(rng.uniform(0.13, 0.27), (DEEPEST - dep) / 0.6)   # odprysk sięga w głąb najwyżej o 0,6 swojej szerokości
        if s < 0.07:
            continue
        allow = 0.42 * s
        q = np.array([[x, float(prof[i]), R.ZF - 0.02]], np.float32)
        N = jitter(R.nrm(0.7 * D + 0.3 * gnormal(q, 2.0 * V)[0]), 16.0)
        ids = make_chip(R.warp(q, CFG)[0], N.astype(np.float32), s, 40.0, 0.35, depth=(0.12, 0.34), lat=(0.26, 0.55), lim=(D, allow), floor=(0.02, 0.10))
        apply_grid(ids)
        made += len(ids) > 0
    return len(ok) / NPER, made


class Crag:
    """Bloki układu (`crag_layout.py`) jako operacje ADD na siatce; współrzędne układu mają x od kotwicy."""
    rng = rng
    made = []

    @staticmethod
    def noise(x, y, cell, seed):
        return float(R.vnoise(np.array([[x + AX, y, 0.0]], np.float32), cell, S + seed)[0]) * 2.0

    @staticmethod
    def solid(x0, x1, y0, y1, z0, z1):
        """Prostopadłościan bez odchyłek: część półki, której odpryski nie mogą zabrać."""
        c, h = np.array([(x0 + x1) / 2 + AX, (y0 + y1) / 2, (z0 + z1) / 2]), np.array([x1 - x0, y1 - y0, z1 - z0]) / 2
        planes = [(sg * e, float(h[a]), R.L_JOINT) for a, e in enumerate(np.eye(3, dtype=np.float32)) for sg in (1.0, -1.0)]
        return apply_grid(push(R.ADD, c, planes, c - h - 0.2, c + h + 0.2, prm=(1.0, 0.0, 0.0, 0.0)))

    @staticmethod
    def block(x0, x1, y0, y1, z0, z1, jit=4.0, skew=0.0, bev=(0.05, 0.2), flat=False, dip=0.0, must=True, clip=None):
        """Blok ciosu: ściany odchylone o kilka stopni, pionowe spękania skręcone, krawędzie i narożniki od frontu ścięte. `flat`: wierzch
        dokładnie poziomy na y1. `dip`: upad ławicy (st.) — blok obrócony w płaszczyźnie kadru wokół swojego środka. `must`=False: blok, z którego
        ścięcia nic nie zostawiły, po prostu odpada (odłamy zawału). `clip`: (lewa, prawa) granica, za którą blok jest odłupany."""
        c, h = np.array([(x0 + x1) / 2 + AX, (y0 + y1) / 2, (z0 + z1) / 2]), np.array([x1 - x0, y1 - y0, z1 - z0]) / 2
        E = np.eye(3, dtype=np.float32)
        th = math.radians(rng.normal(0.0, skew) if skew else 0.0)
        side = np.array([math.cos(th), 0.0, math.sin(th)], np.float32)     # spękania boczne: razem skręcone wokół pionu
        n = {"r": jitter(side, jit * 0.6), "l": jitter(-side, jit * 0.6), "f": jitter(E[2], jit),
             "t": E[1] if flat else jitter(E[1], jit * 0.6), "b": jitter(-E[1], jit * 0.8), "k": -E[2]}
        at = {"r": h[0] * E[0], "l": -h[0] * E[0], "f": h[2] * E[2], "t": h[1] * E[1], "b": -h[1] * E[1], "k": -h[2] * E[2]}
        if dip:
            cd, sd = math.cos(math.radians(dip)), math.sin(math.radians(dip))
            M = np.array([[cd, -sd, 0.0], [sd, cd, 0.0], [0.0, 0.0, 1.0]], np.float32)
            n = {q: M @ v for q, v in n.items()}
            at = {q: M @ v for q, v in at.items()}
        lab = {"t": R.L_BASE, "b": R.L_FRESH}
        planes = [(v, float(v @ at[q]), lab.get(q, R.L_JOINT)) for q, v in n.items()]
        for e in ("ft", "fb", "fr", "fl", "rt", "lt", "ftr", "ftl", "fbr", "fbl"):
            w = rng.uniform(0.6, 1.5, len(e))
            nb = R.nrm(sum(wi * n[q] for wi, q in zip(w, e))).astype(np.float32)
            b = rng.uniform(*bev) * (1.0 if rng.random() > 0.16 else rng.uniform(1.6, 2.8)) * (1.5 if len(e) == 3 else 1.0)
            if flat and "t" in e:
                b = min(b, 0.05)                      # krawędź, za którą chwyta dłoń
            planes.append((nb, float(nb @ sum(at[q] for q in e)) - min(b, 0.55 * float(h.min())), R.L_STEP))
        for lim, sg in zip(clip or (), (-1.0, 1.0)):      # ściana lekko odchylona od pionu, inna w każdym bloku
            v = R.nrm(np.array([sg, 0.10 * math.sin(7.0 * c[1]), 0.16 * math.sin(5.0 * c[2] + c[1])])).astype(np.float32)
            planes.append((v, float(v[0]) * (lim + AX - c[0]), R.L_JOINT))
        bb = bbox(c, planes, 0.25, np.zeros(3), 60.0)
        if bb is None and not must:
            return 0
        if bb is None:
            sys.exit(f"blok bez obwiedni: x {x0:.2f}…{x1:.2f}, y {y0:.2f}…{y1:.2f}, z {z0:.2f}…{z1:.2f}")
        prm = (2.0 * float(h[:2].min()), 0.0, 0.0, 0.0)
        Crag.made.append((c, planes, bb, prm, 0.4 * float(h.min())))
        return apply_grid(push(R.ADD, c, planes, bb[0], bb[1], prm=prm))

    @staticmethod
    def cores():
        """Rdzenie bloków: te same ściany cofnięte o INSET wracają po największych odpryskach, więc masyw nie ma dziur, a ławice zostają czytelne."""
        for c, planes, bb, prm, most in Crag.made:
            apply_grid(push(R.ADD, c, [(n, o - min(rng.uniform(*INSET), most), lab) for n, o, lab in planes], bb[0], bb[1], prm=prm))
        Crag.made = []

    @staticmethod
    def stone(x, y, z, s):
        return apply_grid(make_stone(np.array([x + AX, y, z], np.float32), s))


def redist():
    """Pole po dołożeniu bloków z powrotem jako odległość. W powietrzu daleko od bloków miało wartość koperty, a w skale na styku dwóch bloków
    prawie zero: odpryski brały taki styk za powierzchnię i wycinały bryłę od środka."""
    np.minimum(d, ndimage.distance_transform_edt(d > 0).astype(np.float32) * V + 0.5 * V, out=d)
    np.minimum(d, 0.5 * V - ndimage.distance_transform_edt(d <= 0).astype(np.float32) * V, out=d, where=d <= 0)


if CRAG:
    Crag.solid(-50.0, 50.0, -1.0, getattr(LAY, "GROUND", -0.12), -50.0, 50.0)   # grunt: kamienie u stóp mają na czym leżeć
    LAY.build(Crag)
    redist()
    D0 = d.copy()
    log(f"bloki: {len(ops)} operacji, skała {np.mean(d < 0) * 100:.0f}% siatki")

# ---------- odpryski i bloki: skale od największej ----------
for k, s in enumerate(OCT):
    if CRAG and k == 2:                                # półki po dużych odpryskach masywu: tamte wycinałyby je od spodu
        Crag.cores()
        LAY.ledge_blocks(Crag)
        redist()
        for c, planes, bb, _, _ in Crag.made:         # koperta z półkami, ale bez wcześniejszych odprysków
            i0, i1 = np.searchsorted(xs, (bb[0][0], bb[1][0]))
            j0, j1 = np.searchsorted(ys, (bb[0][1], bb[1][1]))
            k0, k1 = np.searchsorted(zs, (bb[0][2], bb[1][2]))
            np.minimum(D0[i0:i1, j0:j1, k0:k1], d[i0:i1, j0:j1, k0:k1], out=D0[i0:i1, j0:j1, k0:k1])
    if CRAG and k == 4:
        LAY.ledge_solid(Crag)
    ne = edge_pass(k, s) if RING else 0                # pas obrzeża: najpierw warga, potem reszta
    fi = band()
    area = len(fi) * V * V
    wgt = None
    if CRAG:
        lap = (ndimage.laplace(ndimage.gaussian_filter(d, 1.2 * 0.03 / V)) / (V * V)).astype(np.float32)
        wgt = (np.clip(lap.ravel()[fi] * s * 0.5, 0, 2.0) + EDGY[k]).astype(np.float64)
        del lap
    elif k >= 3:
        lap = (ndimage.laplace(ndimage.gaussian_filter(d, 1.2)) / (V * V)).astype(np.float32)
        wgt = (np.clip(lap.ravel()[fi] * s * 0.5, 0, 2.0) + (0.25 if not CONC else 0.004)).astype(np.float64)   # beton: drobne tylko przy wyłomach
        del lap
    if RING:                                           # bez bloków: nie mogą wystawać w otwór
        dk = 0.05 * k if CONC else (1.0 if ROOF else (0.5, 0.4, 0.3, 0.45, 0.6)[k])   # podłoga: zostają płaty litej skały z uskokami
        P, Nn = surface_points(DENS[k] * area / (s * s) * dk, max(1.5 * V, s / 2.5), w=wgt, fi=fi)
        nch, _ = place(P, Nn, k, s, padd=0.0)
        log(f"skala {s:.2f} m: odprysków {nch}, na wardze {ne} (powierzchnia ~{area:.0f} m²)")
    else:
        P, Nn = surface_points(DENS[k] * area / (s * s), max(1.5 * V, s / 2.5), w=wgt, fi=fi)
        nch, nkn = place(P, Nn, k, s)
        log(f"skala {s:.2f} m: odprysków {nch}, bloków {nkn} (powierzchnia ~{area:.0f} m²)")
    if k in (2, 3) and not (RING and not ROOF) and not CONC:
        P, Nn, fa = flat_points(s, FLAT)
        nch, nkn = place(P, Nn, k, s, padd=0.12 if k == 2 and not RING else 0.0, extra=0.06 * s if RING else 0.15 * RELIEF)
        log(f"   płaskie miejsca (~{fa:.0f} m²): odprysków {nch}, bloków {nkn}")
    if k == 2:                                         # rdzeń: potem jeszcze dwie skale drobnych odprysków łamią jego gładkość
        if not CRAG:
            log(f"rdzeń: {core(0.0 if RING else 0.75 * RELIEF)} wokseli")
        nf = int(round(A.fiss * AREA / 180.0)) if not (CRAG and getattr(LAY, "UNDER", False)) else 0      # luźny gruz nie ma szczelin przez wszystkie odłamy
        P, Nn = surface_points(nf * 3, 0.1)
        made = 0
        for q, N in zip(P, Nn):
            if made >= nf:
                break
            if skip(q):
                continue
            ids = make_fissure(R.warp(q[None], CFG)[0], N)
            apply_grid(ids)
            made += 1
            if rng.random() < 0.6:                     # woda z części szczelin
                _, c, planes, _, _, _, prm, _ = ops.rows[ids[0]]
                J, (w0, _, Rd) = planes[0][0], prm[:3]
                rw = min(float(Rd) * rng.uniform(0.4, 0.9), 0.95 * XM)

                def near(X, Y, Z):
                    dist = J[0] * X + J[1] * Y + J[2] * Z
                    return (np.abs(dist) < w0 + 0.05 + 2 * V) & (X * X + Y * Y + Z * Z - dist * dist < rw * rw)
                mark_wet(c, rw, 1.0, near)
        log(f"szczeliny: {made}")

if RING:
    for _ in range(2):
        part, made = break_straight()
        log(f"prosta krawędź przekroju: {part * 100:.0f}% długości, dodatkowych odprysków {made}")
    # drobne odpryski schodziły miejscami głębiej, niż gra wycina z kafla — na dnie wyłomu widać by było jego równą krawędź
    log(f"drugi rdzeń: {core(DEEPEST - R.core_max(A.kind))} wokseli")

# ---------- otwarcie morfologiczne: cienkie płatki i igły odpadają ----------
rock = d < 0
din = ndimage.distance_transform_edt(rock).astype(np.float32) * V
er = din > OPEN
del din
dout = ndimage.distance_transform_edt(~er).astype(np.float32) * V
del er
rem = rock & (dout > OPEN + 0.5 * V)
d[rem] = np.maximum(d[rem], dout[rem] - OPEN)
log(f"otwarcie r={OPEN * 100:.0f} cm: usunięto {rem.sum() / max(rock.sum(), 1) * 100:.2f}% skały ({rem.sum()} wokseli)")
del rock, dout, rem

# ---------- kawałki bez kontaktu z górotworem (wisiałyby w powietrzu) ----------
lab, nl = ndimage.label(d < 0)
if nl > 1:
    cntl = np.bincount(lab.ravel())
    cntl[0] = 0
    big = int(cntl.argmax())
    stay = {big} if not (CRAG and hasattr(LAY, "part")) else {big} | set(np.flatnonzero(cntl * V ** 3 > 0.1).tolist())      # osobne kamienie (`Stones`) mają wisieć
    main = np.isin(lab, list(stay))
    boxes = ndimage.find_objects(lab)
    mg = int(round(0.25 / V))
    for li in np.flatnonzero(cntl):
        if li in stay:
            continue
        sl = tuple(slice(max(b.start - mg, 0), min(b.stop + mg, n)) for b, n in zip(boxes[li - 1], d.shape))
        mb = main[sl]
        if mb.any():
            far = ndimage.distance_transform_edt(~mb).astype(np.float32) * V - 0.5 * V
            d[sl] = np.where(mb, d[sl], np.maximum(d[sl], far))
        else:
            d[sl] = np.maximum(d[sl], mg * V)
    log(f"wiszące kawałki: usunięto {nl - len(stay)} ({int(cntl.sum() - cntl[list(stay)].sum())} wokseli)")
    del main
del lab

# ---------- podłoga: miał w zagłębieniach i kamienie (wierzch nie wyżej niż linia kafla) ----------
MUCK = -1
if A.kind == "floor":
    ids = [ops.add(R.FILL, (0.0, 0.0, 0.0), [(np.array([0.0, 1.0, 0.0], np.float32), 0.0, R.L_MUCK)], (-1e3,) * 3, (1e3,) * 3, True,
                   prm=(0.0, 0.0, 0.0, float(S)))]
    MUCK = ids[0]
    log(f"miał: {apply_grid(ids) / (nx * nz) * 100:.0f}% pola podłogi")
    ns = 0
    for _ in range(int(round(26 * R.PERIOD))):
        sz = 0.06 * (0.24 / 0.06) ** (rng.random() ** 1.6)
        z = rng.uniform(-2.5, 0.8)
        if abs(z) < 0.5 and rng.random() < 0.65:      # w pasie chodzenia wydeptane
            continue
        q = np.array([[rng.uniform(0.0, R.PERIOD), 0.0, z]], np.float32)
        y = -float(samp(d, q)[0])                       # głębokość powierzchni pod punktem (skała albo miał)
        ids = make_stone(np.array([q[0, 0], min(y + 0.08 * sz, -0.42 * sz - 0.004), z], np.float32), sz, flat=0.55)
        apply_grid(ids)
        ns += len(ids) > 0
    log(f"kamienie: {ns}")

# ---------- urobek przy ociosie ----------
nr = 0
jy = int(round((0.06 - Y0) / V)) if not RING else 0
rows = d[:, jy, :] < 0
zf = zs[np.where(rows.any(1), nz - 1 - np.argmax(rows[:, ::-1], 1), 0)]
for _ in range(0 if RING or CRAG else int(round(420 * R.PERIOD / 30.0))):
    s = 0.035 * (0.5 / 0.035) ** (rng.random() ** 1.8)
    x = rng.uniform(0.0, R.PERIOD)
    zw = float(zf[int(round((x - X0) / V))])
    z = min(zw + (rng.random() ** 1.5) * 0.85 - 0.1, ZFRONT - 0.5 * s)
    y = s * rng.uniform(0.08, 0.32) + 0.1 * max(0.0, 1.0 - (z - zw) / 0.5) * rng.random()
    ids = make_stone(np.array([x, y, z], np.float32), s)
    apply_grid(ids)
    nr += len(ids) > 0
log(f"urobek: {nr} okruchów")

# ---------- mikroodpryski (tylko wypiek) ----------
fi = band()
lap = (ndimage.laplace(ndimage.gaussian_filter(d, 1.0)) / (V * V)).astype(np.float32)
cv = lap.ravel()[fi]
del lap
if MUCK >= 0:                                          # na miale zamiast odprysków drobne kamyki
    on = OWN.ravel()[fi] == MUCK
    fmuck, fi, cv = fi[on], fi[~on], cv[~on]
nmic = 0
MIC0 = len(ops)
for k, s in enumerate(MICRO if not A.voxel else ()):
    w = (np.clip(cv * s / 2.0, 0, 3.0) ** 2 + (0.01 if k == 0 else 0.0)).astype(np.float64) + 1e-9
    P, Nn = surface_points(0.30 * len(fi) * V * V / (s * s) * (1.0 if k == 0 else 0.4), max(V, s / 2), w=w, fi=fi)
    Pw = R.warp(P, CFG)
    for i in range(len(P)):
        if not skip(P[i]) and not (CRAG and LAY.keep(P[i] - (AX, 0.0, 0.0), Nn[i], 0.1)):
            nmic += len(make_chip(Pw[i], Nn[i], s, 35.0, 0.3, grid=False, depth=(0.03, 0.11), lat=(0.35, 0.65), floor=(0.01, 0.05))) > 0
log(f"mikroodpryski: {nmic}")
if MUCK >= 0:
    P, _ = surface_points(150 * len(fmuck) * V * V, 0.03, fi=fmuck)
    for q in R.warp(P, CFG):
        sz = rng.uniform(0.022, 0.065)
        make_stone(np.array([q[0], min(q[1] + 0.05 * sz, -0.35 * sz), q[2]], np.float32), sz, flat=0.45, grid=False)
    log(f"kamyki w teksturze: {len(P)}")

# ---------- rysy (tylko tekstura) ----------
nc = int(round(A.cracks * AREA / 180.0))
P, Nn = surface_points(nc * 2, 0.12)
CRC, CRN, CRR, CRW = [], [], [], []
for q, N in zip(P, Nn):
    if len(CRC) >= nc:
        break
    if skip(q):
        continue
    Jl = joints_at(q)
    w = (1.0 - np.abs(Jl @ N) ** 2 + 0.05)
    CRC.append(q)
    CRN.append(jitter(Jl[rng.choice(3, p=w / w.sum())], 4.0))
    CRR.append(rng.uniform(0.4, 2.4))
    CRW.append(rng.uniform(0.6, 1.0))

# ---------- woda: sączenia ----------
P, Nn = surface_points(0 if RING and not ROOF else int(round(14 * AREA / 180.0)), 0.1)   # mokre miejsca podłogi daje wypiek
for q in P:
    r = rng.uniform(0.05, 0.16)
    mark_wet(q, r, 0.8, lambda X, Y, Z: X * X + Y * Y + Z * Z < r * r)
if not CRAG:
    sync(d)
    sync(WET)
if RING:                                               # równe cięcia: płaszczyzna przekroju, a w betonie także lico płyty
    eps = 0.02 * V                                     # zero dokładnie w węźle siatki dawało zdegenerowane trójkąty
    np.maximum(d, (zs - R.ZF - eps)[None, None, :], out=d)
    if CONC:
        np.maximum(d, (SG * ys - eps)[None, :, None], out=d)
PK = ops.pack()
log(f"tył siatki przebity przez odpryski: {np.mean(d[:, :, 0] > 0) * 100:.3f}%; operacji {len(ops)} (na siatce {int(PK['G'].sum())}), "
    f"nieudane obwiednie {STAT['bbox_fail']}")
del WX, WY, WZ, OWN, OPL

# ---------- siatka ----------
dp = np.pad(d, 1, constant_values=0.4)
verts, faces, _, _ = measure.marching_cubes(dp, 0.0, spacing=(V, V, V))
del dp
verts = (verts + np.array([X0 - V, Y0 - V, Z0 - V])).astype(np.float32)
faces = faces.astype(np.int64)
YG = Y0 if not CRAG else getattr(LAY, "GROUND", -0.12) + 0.02                      # `crag`: bez płyty gruntu pod kamieniami
keep = (verts[:, 0] > (-0.5 if not CRAG else X0 + 1e-4)) & (verts[:, 0] < (R.PERIOD + 0.5 if not CRAG else float(xs[-1]) - 1e-4)) & (verts[:, 1] > YG + 1e-4) & (verts[:, 1] < Y1 - 1e-4) & (verts[:, 2] > Z0 + 1e-4)


def compact(v, f):
    used = np.unique(f)
    remap = np.full(len(v), -1, np.int64)
    remap[used] = np.arange(len(used))
    return v[used], remap[f]


def outward(v, f):
    """Jaka część trójkątów patrzy w powietrze (pole 2 cm nad trójkątem dodatnie)."""
    n = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    return float(np.mean(samp(d, (v[f].mean(1) + n * 0.02).astype(np.float32)) > 0))


verts, faces = compact(verts, faces[keep[faces].all(1)])
if outward(verts, faces) < 0.5:
    faces = faces[:, [0, 2, 1]]
log(f"marching cubes: {len(faces)} trójkątów")
pv, pf = fast_simplification.simplify(verts, faces.astype(np.int32), target_reduction=max(0.0, 1.0 - TRIS / len(faces)))
pv, pf = pv.astype(np.float32), pf.astype(np.int64)
if RING:                                               # płaszczyzny cięcia co do joty; nic nie wystaje w otwór ani przed przekrój
    near = np.abs(pv[:, 2] - R.ZF) < 0.25 * V
    pv[near, 2] = R.ZF
    pv[:, 2] = np.minimum(pv[:, 2], R.ZF)
    if CONC:
        pv[np.abs(pv[:, 1]) < 0.25 * V, 1] = 0.0
    log(f"wystaje w otwór: {np.mean(SG * pv[:, 1] > 0) * 100:.1f}% wierzchołków, najwięcej {max((SG * pv[:, 1]).max(), 0) * 100:.1f} cm (dociśnięte)")
    pv[:, 1] = SG * np.minimum(SG * pv[:, 1], 0.0)
    on = pv[:, 2] >= R.ZF - 1e-6                       # pojedyncze wierzchołki brzegu, które decymacja przeciągnęła w głąb płaszczyzny przekroju
    rim = np.zeros(len(pv), bool)
    rim[pf[~on[pf].all(1)]] = True
    deep = rim & on & (-SG * pv[:, 1] > DEEPEST)
    pv[deep, 1] = -SG * DEEPEST
share = outward(pv, pf)
log(f"decymacja: {len(pf)} trójkątów, {share * 100:.1f}% zwróconych na zewnątrz")
if share < (0.9 if not RING else 0.8):                # pas obrzeża ma rzadszą siatkę, więc drobne fałdy częściej mijają pole o 2 cm
    sys.exit("siatka zwrócona do środka skały: wypiek wyszedłby czarny")
fn = np.cross(pv[pf[:, 1]] - pv[pf[:, 0]], pv[pf[:, 2]] - pv[pf[:, 0]])   # długość = podwojone pole: waga większych trójkątów
vn = np.zeros((len(pv), 3))
for c in range(3):
    np.add.at(vn, pf[:, c], fn)
vn = R.nrm(vn).astype(np.float32)
os.makedirs(A.work, exist_ok=True)
out = os.path.join(A.work, "strip.npz")
np.savez(out, kind=np.array(A.kind), anchor=np.float64(AX), layout=np.array(A.layout), d=d, wet=WET, org=np.array([X0, Y0, Z0, V], np.float64), seed=np.int64(S), relief=np.float64(RELIEF), J0=J0,
         mic=np.array([MIC0, len(ops)]), verts=pv, faces=pf, normals=vn, CRC=np.array(CRC, np.float32), CRN=np.array(CRN, np.float32),
         CRR=np.array(CRR, np.float32), CRW=np.array(CRW, np.float32), **{"op_" + k: v for k, v in PK.items()})
i0, i1 = MG, MG + NPER
solid = d[i0:i1] < 0
front = zs[np.where(solid.any(2), nz - 1 - np.argmax(solid[:, :, ::-1], 2), 0)]
for a, b in () if RING or CRAG else ((-0.1, 0.1), (0.1, 0.8), (0.8, 4.0), (4.0, 8.0), (8.0, 12.0)):
    f = front[:, (ys >= a) & (ys < b)]
    log(f"   przód skały na wysokości {a:.1f}–{b:.1f} m: z od {f.min():.2f} do {f.max():.2f}, średnio {f.mean():.2f}")
if RING:                                               # głębokość powierzchni pod linią kafla, patrząc od strony otworu
    lin = np.argmax(solid, 1) if ROOF else ny - 1 - np.argmax(solid[:, ::-1], 1)
    dp = -SG * ys[np.where(solid.any(1), lin, 0)]
    for a, b in ((-2.4, -1.8), (-1.8, -0.6), (-0.6, 0.3), (0.3, 0.7), (0.7, 0.95), (0.95, 1.09)):
        f = dp[:, (zs >= a) & (zs < b)]
        log(f"   z {a:.2f}…{b:.2f}: głębokość od {f.min():.3f} do {f.max():.3f} m, średnio {f.mean():.3f}, 95% do {np.percentile(f, 95):.3f}")
log(f"zapisano {out}")
