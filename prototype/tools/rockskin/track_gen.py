"""Tor drezyny 1.2: cztery moduły po 7,44 m (12 podkładów) z tłuczniem, podkładami i szynami w jednej siatce i jednym komplecie tekstur.

Tłuczeń z osobnych kamieni kosztował 11 mln trójkątów, więc kamienie żyją tylko tutaj: każdy to wypukły wielościan zrzucony na podsypkę i narysowany
w rzucie z góry z dokładną wysokością, ścianką (normalna) i numerem. Z tego pola powstają tekstury (3,6 mm na teksel, w 4K piksel to ok. 7 mm)
i siatka co 3 cm. Przekrój podsypki od strony kamery to osobne pole kamieni przeciętych płaszczyzną. Szyna to wyciągnięty profil. Na dole czoła
peronu biegnie odłamana opaska betonowa (3 cm przed licem): bez niej pod skruszoną krawędzią zostawał gładki pas.

Układ jak w grze: x wzdłuż toru, y = 0 na dnie koryta (`Level3D.TRENCH_D` pod peronem), z ku kamerze od brzegu peronu (0,22) do przekroju (1,10).
Wysokość główki (0,5 px świata) i osie szyn (`view3d.gd` RAIL_H, RAIL_Z) muszą zostać: stoją na nich koła drezyny.
Moduły a–d są kolejnymi kawałkami jednego pasa okresowego 29,76 m, więc pasują do siebie w tej kolejności, a w kadrze (ok. 28 m) nic nie wraca.

Użycie: python track_gen.py <katalog wyjściowy> --scans art_src/world/polyhaven/tex   (ok. 1 min; środowisko: requirements.txt)
"""
import argparse
import glob
import math
import os
import sys
import time

import numpy as np
import trimesh
from numba import njit
from PIL import Image
from scipy import ndimage

ap = argparse.ArgumentParser()
ap.add_argument("out")
ap.add_argument("--scans", required=True)
ap.add_argument("--seed", type=int, default=87)
A = ap.parse_args()

PX_M = 1.3091 / 16.0                               # m na piksel świata (`Level3D.PX`)
RAIL_TOP = 0.5 * PX_M                              # główka szyny nad dnem koryta
RAIL_Z = (0.98, 0.32)
TIE_N, TIE_P = 12, 0.62                            # podkładów w module, rozstaw (m)
L = TIE_N * TIE_P
MODS = "abcd"
TW, SS = 2048, 3                                   # szerokość tekstury modułu, nadpróbkowanie
TX = L / TW                                        # m na teksel
DX = TX / SS                                       # m na próbkę
NX = TW * len(MODS) * SS                           # próbek w całym okresie
Z0, Z1 = 0.2125, 1.0955                            # podsypka: od miejsca tuż za licem peronu do przekroju
Y0, Y1 = -0.115, 0.040                             # przekrój podsypki
RAIL_B = RAIL_TOP - 0.075                          # spód stopki = wierzch podkładu
# profil szyny (z, y nad stopką): od tyłu po obwodzie do przodu
PROF = np.array([(-0.035, 0.0), (-0.035, 0.007), (-0.009, 0.013), (-0.0055, 0.020), (-0.0055, 0.050), (-0.019, 0.056), (-0.019, 0.069), (-0.013, 0.075),
                 (0.013, 0.075), (0.019, 0.069), (0.019, 0.056), (0.0055, 0.050), (0.0055, 0.020), (0.009, 0.013), (0.035, 0.007), (0.035, 0.0)])
WEB = {2, 3, 4, 11, 12, 13}                        # punkty profilu zasłonięte łubkiem
PLEN = np.concatenate([[0.0], np.cumsum(np.hypot(*np.diff(PROF, axis=0).T))])
F0, F1 = -0.050, 0.185                             # opaska na czole peronu: zakres y tekstury
FACE_Z = 0.22                                      # lico peronu (`Level3D.TRENCH_Z0`)
GAP = 4                                            # tekseli odstępu między polami tekstury
H_BED = int(math.ceil((Z1 - Z0) / TX))
H_CUT = int(math.ceil((Y1 - Y0) / TX))
H_RAIL = int(math.ceil(PLEN[-1] / TX))
R_BED = GAP                                        # pierwszy wiersz każdego pola
R_CUT = R_BED + H_BED + 2 * GAP
R_RAIL = R_CUT + H_CUT + 2 * GAP
H_FACE = int(math.ceil((F1 - F0) / TX))
R_FACE = R_RAIL + H_RAIL + 2 * GAP
TH = (R_FACE + H_FACE + GAP + 3) // 4 * 4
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


def noise(h, w, sy, sx, seed, octaves=3):
    """Szum okresowy wzdłuż x: odchylenie 1, plamy ok. sy × sx próbek."""
    out = np.zeros((h, w), np.float32)
    r = np.random.default_rng(A.seed * 1000 + seed)
    for o in range(octaves):
        cy, cx = max(1.0, sy / 2 ** o), max(1.0, sx / 2 ** o)
        gw, gh = max(4, int(round(w / cx))), int(math.ceil(h / cy)) + 3
        g = r.standard_normal((gh, gw)).astype(np.float32)
        g = np.concatenate([g[:, -2:], g, g[:, :3]], 1)
        yy = np.arange(h, dtype=np.float32) / cy + 1.0
        xx = np.arange(w, dtype=np.float32) * gw / w + 2.0
        tmp = ndimage.map_coordinates(g, np.meshgrid(yy, np.arange(g.shape[1]), indexing="ij"), order=1)
        a = np.floor(xx).astype(int)
        f = xx - a
        f = f * f * (3 - 2 * f)
        out += (tmp[:, a] * (1 - f) + tmp[:, a + 1] * f) * 0.55 ** o
    return (out - out.mean()) / out.std()


def scan(name, kind):
    f = glob.glob(os.path.join(A.scans, "**", f"{name}_{kind}*"), recursive=True)
    if not f:
        sys.exit(f"brak skanu {name}_{kind} w {A.scans}")
    return lin(np.asarray(Image.open(f[0]).convert("RGB")).astype(np.float32) / 255.0)


def pick(img, u, v):
    """Próbka skanu (u, v w kaflach), najbliższy piksel — i tak potem uśredniamy SS × SS."""
    h, w = img.shape[:2]
    return img[np.mod((v * h).astype(np.int64), h), np.mod((u * w).astype(np.int64), w)]


# ---------------------------------------------------------------- kamienie

def rock(s, flat=False):
    """Wypukły kamień o promieniu ok. `s` m: płaszczyzny n·p = d. Leży raczej na boku, rzadko na sztorc."""
    k = 13
    n = rng.standard_normal((k, 3))
    n = np.concatenate([n, [[0, 1, 0], [0, -1, 0], [1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1]]])
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    d = np.concatenate([rng.uniform(0.55, 0.86, k), np.full(6, 0.92)])
    sc = np.array([rng.uniform(0.85, 1.30), rng.uniform(0.55, 0.85), rng.uniform(0.75, 1.10)]) * s
    n = n / sc
    ln = np.linalg.norm(n, axis=1, keepdims=True)
    n, d = n / ln, d / ln[:, 0]
    ya, t = rng.uniform(0, 2 * math.pi), math.radians(min(70.0, abs(rng.normal(0, 24.0))))
    ta = rng.uniform(0, 2 * math.pi)
    ry = np.array([[math.cos(ya), 0, math.sin(ya)], [0, 1, 0], [-math.sin(ya), 0, math.cos(ya)]])
    ax = np.array([math.cos(ta), 0, math.sin(ta)])
    K = np.array([[0, -ax[2], ax[1]], [ax[2], 0, -ax[0]], [-ax[1], ax[0], 0]])
    rt = np.eye(3) + math.sin(t) * K + (1 - math.cos(t)) * K @ K
    return (n @ (rt @ ry).T).astype(np.float32), d.astype(np.float32), float(sc.max())


@njit(cache=True, fastmath=True)
def drop(H, N, ID, cx, cz, R, n, d, num, cap, sink, dx, flat):
    """Kamień w (cx, cz) próbek: opada na podłoże, rysuje się tam, gdzie jest najwyżej. `cap` — do tej wysokości wolno go usypać.
    `flat` — przekrój: kamień stoi w miejscu, a to, co wystaje ponad płaszczyznę cięcia, jest ścięte na płasko."""
    h, w = H.shape
    r = int(R / dx) + 1
    iz, ix = int(cz), int(cx)
    if not flat:
        acc = 0.0
        top = -1e9
        cnt = 0
        for a in (-0.55, -0.2, 0.2, 0.55):
            for b in (-0.55, -0.2, 0.2, 0.55):
                jz = min(max(iz + int(a * r), 0), h - 1)
                v = H[jz, (ix + int(b * r)) % w]
                acc += v
                cnt += 1
                if v > top:
                    top = v
        y0 = 0.6 * acc / cnt + 0.4 * top
        up = 1e9
        for k in range(n.shape[0]):                                # wysokość środka nad spodem
            if n[k, 1] < -0.3:
                up = min(up, d[k] / -n[k, 1])
        if y0 + up * (1.0 - sink) + 0.5 * up > cap[min(max(iz, 0), h - 1), ix % w]:
            return False
        y0 += up * (1.0 - sink)
    else:
        y0 = sink
    for jz in range(max(0, iz - r), min(h, iz + r + 1)):
        pz = (jz - cz) * dx
        for jx in range(ix - r, ix + r + 1):
            px = (jx - cx) * dx
            hi = 1e9
            lo = -1e9
            kk = -1
            for k in range(n.shape[0]):
                q = d[k] - n[k, 0] * px - n[k, 2] * pz
                if n[k, 1] > 1e-4:
                    q /= n[k, 1]
                    if q < hi:
                        hi = q
                        kk = k
                elif n[k, 1] < -1e-4:
                    q /= n[k, 1]
                    if q > lo:
                        lo = q
                elif q < 0.0:
                    hi = -1e9
                    break
            if hi <= lo or kk < 0:
                continue
            y = y0 + hi
            m = jx % w
            cut = flat and y > 0.0
            if cut:
                if y0 + lo > 0.0:
                    continue
                y = 0.0
            if y > H[jz, m]:
                H[jz, m] = y
                ID[jz, m] = num
                if cut:
                    N[jz, m, 0], N[jz, m, 1], N[jz, m, 2] = 0.0, 1.0, 0.0
                else:
                    N[jz, m, 0], N[jz, m, 1], N[jz, m, 2] = n[kk, 0], n[kk, 1], n[kk, 2]
    return True


def grad_n(H):
    """Normalna (x, y w górę, z) z pola wysokości, okresowo wzdłuż x."""
    gx = (np.roll(H, -1, 1) - np.roll(H, 1, 1)) / (2 * DX)
    gz = np.gradient(H, DX, axis=0)
    n = np.stack([-gx, np.ones_like(H), -gz], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def gauss(a, s):
    return ndimage.gaussian_filter(a, s, mode=("nearest", "wrap"))


# ---------------------------------------------------------------- podsypka z góry
NZ = H_BED * SS
zz = (Z0 + (np.arange(NZ) + 0.5) * DX).astype(np.float32)[:, None]
xx = ((np.arange(NX) + 0.5) * DX).astype(np.float32)[None, :]
rail_d = np.minimum(np.abs(zz - RAIL_Z[0]), np.abs(zz - RAIL_Z[1]))     # odległość od osi bliższej szyny
m_lo = noise(NZ, NX, 300, 900, 1, 3)
m_hi = noise(NZ, NX, 60, 60, 2, 4)
H = (-0.074 + 0.018 * sm(0.14, 0.02, zz - Z0) + 0.010 * sm(0.10, 0.0, Z1 - zz) + 0.0045 * m_lo + 0.0016 * m_hi).astype(np.float32)
N = grad_n(H).astype(np.float32)
ID = np.zeros((NZ, NX), np.int32)                  # 0 ziemia, > 0 kamień, −1 drewno, −2 stal
WOOD = np.zeros((NZ, NX, 3), np.float32)
wood_alb = scan("rough_wood", "diff")
wood_lum = wood_alb.mean(2)
wood_lum = (wood_lum - wood_lum.mean()) / wood_lum.std()

ties = []
for i in range(TIE_N * len(MODS)):
    ties.append(dict(x=(i + 0.5) * TIE_P + rng.uniform(-0.03, 0.03), w=rng.uniform(0.145, 0.185), a=rng.uniform(-0.05, 0.05), z0=rng.uniform(0.225, 0.25), z1=rng.uniform(1.03, 1.075),
                     y=RAIL_B - rng.uniform(0.0, 0.006), old=rng.random(), tone=rng.uniform(0.65, 1.2), u=rng.random(), v=rng.random()))
wob = noise(NZ, NX, 40, 40, 3, 3)
for t in ties:
    j0, j1 = int((t["x"] - 0.16) / DX), int((t["x"] + 0.16) / DX)
    jj = np.arange(j0, j1)
    x = (jj + 0.5) * DX - t["x"]
    X, Z = np.meshgrid(x, zz[:, 0], indexing="xy")
    Xr = X - (Z - 0.65) * t["a"]
    ww = wob[:, jj % NX]
    e = np.minimum(0.5 * t["w"] - np.abs(Xr) + 0.0025 * ww, np.minimum(Z - t["z0"], t["z1"] - Z) + 0.006 * ww)
    ins = e > 0
    # skan ma słoje wzdłuż v: obracamy go tak, by szły wzdłuż podkładu
    u, v = Xr / 0.75 + t["u"], Z / 1.1 + t["v"]
    lum = pick(wood_lum, u, v)
    crack = sm(-0.9, -2.0, lum)                                  # pęknięcia suchego drewna
    rot = sm(0.55, 0.95, t["old"]) * sm(0.3, 1.2, noise(NZ, len(jj), 120, 70, 50 + len(WOOD) % 7 + int(t["u"] * 1e4), 3))
    top = t["y"] - 0.014 * np.exp(-np.maximum(e, 0) / 0.007) - 0.006 * crack + 0.0009 * lum - 0.016 * rot
    col = pick(wood_alb, u, v) * np.array([1.12, 0.88, 0.68], np.float32) * t["tone"]
    col = col * (1 - 0.65 * crack)[..., None]
    col = col + (np.array([0.052, 0.038, 0.028], np.float32) * (1 + 0.3 * lum[..., None]) - col) * (0.40 * sm(-0.6, 1.0, -ww) + 0.4 * rot)[..., None]   # impregnat i zgnilizna
    sub, ids, wc = H[:, jj % NX], ID[:, jj % NX], WOOD[:, jj % NX]
    up = ins & (top > sub)
    sub[up], ids[up], wc[up] = top[up], -1, col[up]
    H[:, jj % NX], ID[:, jj % NX], WOOD[:, jj % NX] = sub, ids, wc
    # podkładka stalowa i dwa haki szynowe przy każdej szynie
    for zr in RAIL_Z:
        px, pz = t["x"] + (zr - 0.65) * t["a"], zr
        box = [(0.0, 0.0, 0.055, 0.075, t["y"] + 0.004)]
        for sg in (-1, 1):
            box.append((rng.uniform(-0.032, 0.032), sg * rng.uniform(0.046, 0.052), 0.010, 0.014, t["y"] + rng.uniform(0.018, 0.030)))
        for bx, bz, hx, hz, by in box:
            a0, a1 = int((px + bx - hx) / DX), int((px + bx + hx) / DX)
            b0, b1 = max(0, int((pz + bz - hz - Z0) / DX)), min(NZ, int((pz + bz + hz - Z0) / DX))
            ja = np.arange(a0, a1) % NX
            edge = np.minimum.outer(np.minimum(np.arange(b1 - b0), np.arange(b1 - b0)[::-1]), np.minimum(np.arange(a1 - a0), np.arange(a1 - a0)[::-1])) * DX
            hh = by - 0.004 * np.exp(-edge / 0.003)
            sub = H[b0:b1, ja]
            up = hh > sub
            sub[up] = hh[up]
            H[b0:b1, ja] = sub
            ids = ID[b0:b1, ja]
            ids[up] = -2
            ID[b0:b1, ja] = ids
N = grad_n(gauss(H, (0.8, 0.8))).astype(np.float32)
log(f"podsypka {NX}x{NZ}, podkładów {len(ties)}")

# dokąd wolno usypać: przy peronie wyżej, pod główką i na drodze obrzeży kół niżej; podkłady wystają, co czwarty jest przysypany
cap = -0.031 + 0.020 * sm(0.10, 0.02, zz - Z0) + 0.006 * np.clip(m_lo, -1.5, 1.5)
cap = np.broadcast_to(cap, (NZ, NX)).copy()
for t in ties:
    jj = np.arange(int((t["x"] - 0.14) / DX), int((t["x"] + 0.14) / DX))
    X, Z = np.meshgrid((jj + 0.5) * DX - t["x"], zz[:, 0], indexing="xy")
    near = sm(0.5 * t["w"] + 0.030, 0.5 * t["w"] - 0.012, np.abs(X - (Z - 0.65) * t["a"]))
    low = t["y"] + (0.004 if t["old"] < 0.72 else 0.022) + 0.004 * np.clip(m_lo[:, jj % NX], -1, 1)
    sub = cap[:, jj % NX]
    cap[:, jj % NX] = sub + (np.minimum(sub, low) - sub) * near
cap = np.where(rail_d < 0.034, np.minimum(cap, RAIL_B + 0.012), cap)
cap = np.where((rail_d < 0.085) & (np.abs(zz - 0.65) < 0.33), np.minimum(cap, -0.012), cap)
cap = cap.astype(np.float32)
COL = [np.zeros(3, np.float32)]
PAL = np.array([(0.142, 0.134, 0.124), (0.150, 0.114, 0.085), (0.078, 0.077, 0.078), (0.250, 0.232, 0.204), (0.112, 0.085, 0.067)], np.float32)
PW = (0.42, 0.22, 0.20, 0.07, 0.09)
WARM = [False]


def colour():
    k = rng.choice(len(PAL), p=PW)
    COL.append(PAL[k] * rng.uniform(0.70, 1.18))
    return len(COL) - 1


area = L * len(MODS) * (Z1 - Z0)
put = 0
for s0, s1, dens in ((0.026, 0.038, 420), (0.018, 0.028, 900), (0.011, 0.018, 1500), (0.006, 0.011, 2600)):
    n = int(area * dens)
    for i in range(n):
        pn, pd, R = rock(rng.uniform(s0, s1))
        if drop(H, N, ID, rng.uniform(0, NX), rng.uniform(0, NZ), R, pn, pd, len(COL), cap, 0.42, DX, False):
            colour()
            put += 1
    log(f"kamienie {s0 * 2000:.0f}–{s1 * 2000:.0f} mm: {n} prób, leży {put}")

# zasłonięcie z pola wysokości (gra nie liczy SSAO) i cień szyn
ao = np.ones((NZ, NX), np.float32)
for r, k in ((5, 1.1), (14, 1.3), (40, 1.6)):
    ao *= 1.0 - np.clip((gauss(H, (r, r)) - H) / (r * DX) * k, 0.0, 0.62)
ao *= 1.0 - 0.55 * np.exp(-(rail_d / 0.034) ** 2)
ao *= 0.50 + 0.50 * sm(0.0, 0.22, zz - 0.22)                     # kąt pod licem peronu

detail = scan("rock_face", "diff").mean(2)
detail = detail / gauss(detail, (60, 60))
COL = np.stack(COL)
key = np.maximum(ID, 0)
hu, hv = (key * 0.7548776) % 1.0, (key * 0.5698403) % 1.0
X2, Z2 = np.broadcast_to(xx, H.shape), np.broadcast_to(zz, H.shape)
det = pick(detail, X2 / 0.85 + hu + 0.4 * H, Z2 / 0.85 + hv + 0.6 * H).astype(np.float32)
dirt = np.array([0.060, 0.047, 0.036], np.float32) * (1 + 0.16 * np.clip(m_hi, -2, 2) + 0.16 * np.clip(m_lo, -2, 2))[..., None]
alb = np.where((ID > 0)[..., None], COL[key], dirt) * np.clip(0.35 + 0.65 * det, 0.5, 1.6)[..., None]
alb = np.where((ID == -1)[..., None], WOOD, alb)
rust = np.array([0.098, 0.048, 0.028], np.float32) * np.clip(1 + 0.35 * noise(NZ, NX, 10, 10, 5, 3), 0.4, 1.9)[..., None]
alb = np.where((ID == -2)[..., None], rust, alb)
# pył na wierzchach, rdzawy nalot przy szynach, olej w osi toru, wilgoć w kącie pod peronem
dust = 0.45 * sm(0.72, 0.97, N[..., 1]) * sm(-0.6, 1.3, m_lo) * (ID != -2)
alb += (np.array([0.112, 0.095, 0.076], np.float32) - alb) * dust[..., None]
red = 0.42 * np.exp(-(rail_d / 0.060) ** 2) * sm(-1.2, 0.8, noise(NZ, NX, 120, 500, 6, 3))
alb += (np.array([0.076, 0.042, 0.026], np.float32) - alb) * red[..., None]
oil = 0.70 * sm(0.5, 1.5, noise(NZ, NX, 260, 420, 7, 3)) * sm(0.28, 0.10, np.abs(zz - 0.65))
alb *= (1 - 0.6 * oil)[..., None]
wet = np.clip(0.8 * sm(0.22, 0.02, zz - 0.22) * sm(-0.5, 0.9, noise(NZ, NX, 150, 1200, 8, 2)) * sm(0.0, -0.035, H), 0, 1)
alb *= (1 - 0.45 * wet)[..., None] * (0.45 + 0.55 * ao)[..., None]
rough = np.where(ID == -1, 0.86, np.where(ID == -2, 0.72, 0.90)) - 0.30 * oil - 0.50 * wet
micro = np.stack([np.roll(det, 1, 1) - np.roll(det, -1, 1), np.zeros_like(det), np.gradient(-det, axis=0) * 2], -1)
nor = N + 0.55 * micro * (ID != -1)[..., None]
BED = dict(alb=alb, n=nor, orm=np.stack([ao, rough, np.clip(wet + 0.5 * oil, 0, 1)], -1))
log(f"kamieni {put}, AO {ao.mean():.2f}, albedo {alb.mean((0, 1)).round(3)}")

# ---------------------------------------------------------------- przekrój podsypki (widok od kamery: x, y, głębokość ku +z)
NY = H_CUT * SS
HS = np.full((NY, NX), -0.006, np.float32) + 0.0012 * noise(NY, NX, 14, 14, 20, 3)
NS = grad_n(HS).astype(np.float32)
IS = np.zeros((NY, NX), np.int32)
first = len(COL)
COL = list(COL)
no_cap = np.zeros((1, 1), np.float32)
for s0, s1, dens in ((0.020, 0.036, 700), (0.011, 0.020, 2200), (0.006, 0.011, 4200)):
    for i in range(int(L * len(MODS) * (Y1 - Y0) * dens)):
        pn, pd, R = rock(rng.uniform(s0, s1))
        drop(HS, NS, IS, rng.uniform(0, NX), rng.uniform(0, NY), R, pn, pd, len(COL), no_cap, rng.uniform(-0.012, 0.004), DX, True)
        colour()
COL = np.stack(COL)
yy = (Y1 - (np.arange(NY) + 0.5) * DX)[:, None]      # wiersz 0 — góra
aoS = np.ones((NY, NX), np.float32)
for r, k in ((4, 1.2), (10, 1.2)):
    aoS *= 1.0 - np.clip((gauss(HS, (r, r)) - HS) / (r * DX) * k, 0.0, 0.6)
key = np.maximum(IS, 0)
dS = pick(detail, np.broadcast_to(xx, HS.shape) / 0.85 + (key * 0.7548776) % 1.0, np.broadcast_to(yy, HS.shape) / 0.85 + (key * 0.5698403) % 1.0)
m2 = noise(NY, NX, 40, 160, 21, 3)
albS = np.where((IS > 0)[..., None], COL[key] * 0.80, np.array([0.066, 0.053, 0.042], np.float32) * (1 + 0.2 * np.clip(m2, -2, 2))[..., None])
albS = albS * np.clip(0.35 + 0.65 * dS, 0.5, 1.6)[..., None] * (0.45 + 0.55 * aoS)[..., None]
albS *= (0.55 + 0.45 * sm(Y0, -0.05, yy))[..., None]                                # ku betonowi pod spodem zbity, ciemny miał
nS = np.stack([NS[..., 0], -NS[..., 2], NS[..., 1]], -1)                            # pole leży w (x, −y): głębokość to +z
CUT = dict(alb=albS * 0.95, n=nS, orm=np.stack([aoS, np.full_like(aoS, 0.93), np.zeros_like(aoS)], -1))
log(f"przekrój {NX}x{NY}")

# ---------------------------------------------------------------- szyna: pas rozwiniętego profilu
NR = H_RAIL * SS
sv = (np.arange(NR) + 0.5) / NR * PLEN[-1]
seg = np.clip(np.searchsorted(PLEN, sv, side="right") - 1, 0, len(PROF) - 2)
tan = np.diff(PROF, axis=0)
tan /= np.linalg.norm(tan, axis=1, keepdims=True)
nrow = np.stack([np.zeros(NR), tan[seg][:, 0], -tan[seg][:, 1]], 1)                 # obwód idzie górą od tyłu do przodu: normalna = (t_z w górę, −t_y ku z)
nrow = ndimage.gaussian_filter1d(nrow, 1.2 * SS, axis=0, mode="nearest")
pz = np.interp(sv, PLEN, PROF[:, 0])[:, None]
py = np.interp(sv, PLEN, PROF[:, 1])[:, None]
r1, r2, r3 = noise(NR, NX, 30, 90, 30, 4), noise(NR, NX, 8, 14, 31, 3), noise(NR, NX, 400, 1500, 32, 2)
albR = np.array([0.098, 0.050, 0.030], np.float32) * np.clip(1 + 0.30 * r1 + 0.22 * r2, 0.35, 2.0)[..., None]
scale = sm(0.7, 1.6, r1)                                                            # ciemna zendra
albR += (np.array([0.038, 0.030, 0.026], np.float32) - albR) * (0.7 * scale)[..., None]
shine = sm(0.0655, 0.0715, py + 0.0012 * r1) * sm(-2.0, -0.5, r3 + 0.35 * r1)                                  # wyjeżdżona główka z zaokrągleniami
albR += (np.array([0.300, 0.262, 0.226], np.float32) * (1 + 0.08 * r2)[..., None] - albR) * (0.86 * shine)[..., None]
aoR = np.broadcast_to(0.30 + 0.70 * sm(0.004, 0.060, py), (NR, NX)).copy()
aoR = np.where((py > 0.013) & (py < 0.054), aoR * 0.72, aoR)                        # szyjka pod główką
roughR = 0.78 - 0.40 * shine
nR = np.broadcast_to(nrow[:, None, :], (NR, NX, 3)).copy()
nR[..., 0] += 0.05 * (np.roll(r2, 1, 1) - r2) * 3
joints = [m * L + (rng.integers(3, 9) + 1.0) * TIE_P + rng.uniform(-0.04, 0.04) for m in range(len(MODS))]   # styk między podkładami
PLATE = 0.21
for xj in joints:
    dxj = np.abs((xx - xj + 0.5 * L * len(MODS)) % (L * len(MODS)) - 0.5 * L * len(MODS))
    inpl = (dxj < PLATE) & (py > 0.012) & (py < 0.053)
    edge = np.clip(1 - np.minimum(PLATE - dxj, np.minimum(py - 0.012, 0.053 - py)) / 0.004, 0, 1) * inpl
    albR *= (1 - 0.55 * edge)[..., None]
    aoR = np.where(inpl, np.maximum(aoR, 0.62), aoR)
    for bx in (0.05, 0.155):
        rr = np.hypot(dxj - bx, py - 0.033)
        bolt = sm(0.0135, 0.0115, rr) * (np.abs(pz) < 0.02)
        ring = sm(0.0185, 0.0135, rr) * (1 - bolt) * (np.abs(pz) < 0.02)
        albR *= (1 - 0.6 * ring + 0.5 * bolt)[..., None]
        sx = (xx - xj + 0.5 * L * len(MODS)) % (L * len(MODS)) - 0.5 * L * len(MODS)
        nR[..., 0] += bolt * 0.9 * (sx - np.sign(sx) * bx) / 0.0135
        nR[..., 1] += bolt * 0.9 * (py - 0.033) / 0.0135
    gap = sm(0.0050, 0.0030, dxj)
    albR *= (1 - 0.92 * gap)[..., None]
    aoR = aoR * (1 - 0.8 * gap)
albR = albR * (0.45 + 0.55 * aoR)[..., None]
RAIL = dict(alb=albR.astype(np.float32), n=nR, orm=np.stack([aoR, roughR, np.zeros_like(aoR)], -1))
log(f"szyna {NX}x{NR}, styki {[round(j, 2) for j in joints]}")

# ---------------------------------------------------------------- opaska betonowa na dole czoła peronu (widok od kamery)
NF = H_FACE * SS
fy = (F1 - (np.arange(NF) + 0.5) * DX)[:, None]
knots = np.sort(rng.uniform(0, L * len(MODS), 620))                                 # łamana krawędź: odcinki 1–12 cm
slow = np.interp(knots, np.linspace(0, L * len(MODS), 41), np.append(a := rng.uniform(0.075, 0.140, 40), a[0]))
ky = np.clip(slow + 0.013 * rng.standard_normal(len(knots)), 0.030, 0.158)
for i in rng.integers(0, len(knots) - 12, 30):                                       # większe wyłomy, miejscami prawie do tłucznia
    w = int(rng.integers(3, 12))
    ky[i:i + w] -= rng.uniform(0.02, 0.08) * np.sin(np.linspace(0.5, 2.6, w)) * rng.uniform(0.6, 1.2, w)
PER = L * len(MODS)


def brink(x):
    """Górna krawędź opaski (m nad dnem koryta) w miejscach `x`, okresowo."""
    return np.interp(np.mod(x, PER), np.concatenate([[knots[-1] - PER], knots, [knots[0] + PER]]), np.concatenate([[ky[-1]], ky, [ky[0]]]))


brk = brink(xx[0])[None, :]
f1, f2, f3 = noise(NF, NX, 30, 60, 40, 4), noise(NF, NX, 90, 420, 41, 3), noise(NF, NX, 400, 26, 42, 3)
edge = brk - fy
HF = np.full((NF, NX), -0.010, np.float32)
NFa = np.zeros((NF, NX, 3), np.float32)
IF = np.zeros((NF, NX), np.int32)
first = len(COL)
COL = list(COL)
for s0, s1, dens in ((0.008, 0.015, 3200), (0.004, 0.008, 9000)):                    # kruszywo widoczne tam, gdzie zaprawa odpadła
    for i in range(int(PER * (F1 - F0) * dens)):
        pn, pd, R = rock(rng.uniform(s0, s1))
        drop(HF, NFa, IF, rng.uniform(0, NX), rng.uniform(0, NF), R, pn, pd, len(COL), no_cap, rng.uniform(-0.016, -0.006), DX, True)
        colour()
COL = np.stack(COL)
bare = np.clip(sm(0.75, 1.25, f1 + 0.5 * f2) + sm(0.012, 0.002, edge + 0.004 * f1), 0, 1)   # odparzona zaprawa i świeży przełom przy krawędzi
skin_h = 0.0012 * f2 + 0.0005 * f1 - 0.0016 * np.exp(-(((fy + 0.004) % 0.098) / 0.0022) ** 2)      # ślady desek szalunku co 9,8 cm
HF = skin_h * (1 - bare) + np.maximum(HF, -0.010) * bare - 0.011 * np.exp(-np.maximum(edge, 0) / 0.005)
conc = scan("rough_concrete", "diff")
conc = conc / conc.mean()
cd = pick(conc, np.broadcast_to(xx, HF.shape) / 1.23, np.broadcast_to(fy, HF.shape) / 1.23)
cd = cd + (cd.mean(-1, keepdims=True) - cd) * 0.7                                    # skan jest żółtawy, beton tunelu szary
albF = np.array([0.126, 0.127, 0.126], np.float32) * cd * (1 + 0.14 * np.clip(f2, -2, 2))[..., None]
key = np.maximum(IF, 0)
albF += (np.where((IF > 0)[..., None], COL[key] * 0.95, np.array([0.108, 0.104, 0.097], np.float32)) - albF) * bare[..., None]
soot = np.clip(sm(0.135, 0.030, fy + 0.018 * f2 + 0.010 * f1), 0, 1) * 0.80            # rozbryzg miału i smaru od toru
albF += (np.array([0.046, 0.037, 0.029], np.float32) - albF) * soot[..., None]
drip = 0.50 * sm(0.7, 1.7, f3) * sm(0.02, 0.10, edge)                                 # zacieki spod krawędzi peronu
albF += (np.array([0.060, 0.042, 0.028], np.float32) - albF) * drip[..., None]
aoF = np.ones((NF, NX), np.float32)
for r, k in ((4, 1.0), (12, 1.0)):
    aoF *= 1.0 - np.clip((gauss(HF, (r, r)) - HF) / (r * DX) * k, 0.0, 0.6)
aoF *= 0.55 + 0.45 * sm(-0.035, 0.030, fy)
ledge = fy > brk                                                                     # nad krawędzią: wierzch odłamu, leży poziomo
nF = grad_n(gauss(HF, (0.8, 0.8)))
nF = np.stack([nF[..., 0], -nF[..., 2], nF[..., 1]], -1)
nL = np.stack([0.18 * f1, np.ones_like(f1), 0.25 + 0.18 * f2], -1)
nF = np.where(ledge[..., None], nL / np.linalg.norm(nL, axis=-1, keepdims=True), nF)
albF = np.where(ledge[..., None], np.array([0.112, 0.105, 0.095], np.float32) * np.clip(cd * (1 + 0.2 * f1[..., None]), 0.4, 1.7), albF)
albF = albF * (0.45 + 0.55 * np.where(ledge, 0.85, aoF))[..., None]
FACE = dict(alb=albF, n=nF, orm=np.stack([np.where(ledge, 0.8, aoF), 0.92 - 0.12 * soot, np.zeros_like(aoF)], -1))
log(f"opaska {NX}x{NF}, odpadło {bare.mean() * 100:.0f}%")

# ---------------------------------------------------------------- zmniejszenie, złożenie tekstur i zapis


def down(a, rows):
    b = a[:rows * SS].reshape(rows, SS, NX // SS, SS, 3).astype(np.float32).mean((1, 3))
    return b


sheets = {"alb": None, "n": None, "orm": None}
for k in sheets:
    im = np.zeros((TH, NX // SS, 3), np.float32)
    own = np.zeros(TH, int) - 1
    for r0, rows, f in ((R_BED, H_BED, BED), (R_CUT, H_CUT, CUT), (R_RAIL, H_RAIL, RAIL), (R_FACE, H_FACE, FACE)):
        im[r0:r0 + rows] = down(f[k], rows)
        own[r0:r0 + rows] = np.arange(r0, r0 + rows)
    ix = ndimage.distance_transform_edt(own < 0, return_indices=True, return_distances=False)[0]
    sheets[k] = im[ix]                                           # odstępy: najbliższy wiersz pola, żeby mipmapy nie brały czerni
n = sheets["n"]
sheets["n"] = n / np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-6)

NXM, NZM = 248, 30                                  # oczek siatki podsypki w module
geo = gauss(H, (4, 4))
period = L * len(MODS)


def height(x, z):
    """Wysokość podsypki w punktach siatki (okresowo, więc sąsiednie moduły mają na styku te same wierzchołki)."""
    u = np.mod(x, period) / DX - 0.5
    v = np.clip((z - Z0) / DX - 0.5, 0, NZ - 1)
    return ndimage.map_coordinates(geo, [v, u], order=1, mode="grid-wrap")


def wave(x, k):
    w = 2 * math.pi * x / period
    return 0.0035 * np.sin(5 * w + 2.1 * k) + 0.0018 * np.sin(17 * w + k), 0.0012 * np.sin(7 * w + 1.3 * k)


class Geo:
    def __init__(self):
        self.v, self.n, self.uv, self.f, self.k = [], [], [], [], 0

    def grid(self, P, Nn, UV, flip=False):
        """Siatka (a, b, 3): czworokąty na trójkąty; przód według `Nn`."""
        a, b = P.shape[:2]
        i = np.arange(a * b).reshape(a, b)
        q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
        f = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        p, nn = P.reshape(-1, 3), Nn.reshape(-1, 3)
        c = np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]])
        ok = np.linalg.norm(c, axis=1) > 1e-10
        f, c = f[ok], c[ok]
        bad = (c * nn[f].sum(1)).sum(1) < 0
        f[bad] = f[bad][:, [0, 2, 1]]
        self.v.append(p), self.n.append(nn), self.uv.append(UV.reshape(-1, 2)), self.f.append(f + self.k)
        self.k += len(p)


def vtex(row):
    return 1.0 - row / TH                           # trimesh odwraca V przy zapisie glTF


os.makedirs(A.out, exist_ok=True)
for m, tag in enumerate(MODS):
    x0 = m * L
    g = Geo()
    gx = np.linspace(0, L, NXM + 1)
    gz = np.linspace(Z0, Z1, NZM + 1)
    X, Z = np.meshgrid(gx, gz, indexing="ij")
    Y = height((X + x0).ravel(), Z.ravel()).reshape(X.shape)
    up = np.zeros(X.shape + (3,))
    up[..., 1] = 1.0
    g.grid(np.stack([X, Y, Z], -1), up, np.stack([X / L, vtex(R_BED + (Z - Z0) / TX)], -1))
    # przekrój: od wierzchu podsypki do Y0
    ys = np.stack([Y[:, -1], np.full(NXM + 1, Y0)], 1)
    Xs = np.repeat(gx[:, None], 2, 1)
    fr = np.zeros(Xs.shape + (3,))
    fr[..., 2] = 1.0
    g.grid(np.stack([Xs, ys, np.full(Xs.shape, Z1)], -1), fr, np.stack([Xs / L, vtex(R_CUT + (Y1 - ys) / TX)], -1))
    # opaska na czole peronu: wierzch odłamu od lica ku torowi, potem czoło w dół pod tłuczeń
    top = brink(gx + x0)
    out = 0.026 + 0.004 * np.sin(2 * math.pi * 9 * (gx + x0) / period) + 0.003 * np.sin(2 * math.pi * 31 * (gx + x0) / period)
    zl = np.stack([np.full(NXM + 1, FACE_Z - 0.004), FACE_Z + out - 0.005], 1)
    yl = np.stack([top + 0.003, top], 1)
    Xl = np.repeat(gx[:, None], 2, 1)
    nl = np.zeros(Xl.shape + (3,))
    nl[..., 1] = 1.0
    g.grid(np.stack([Xl, yl, zl], -1), nl, np.stack([Xl / L, vtex(R_FACE + (F1 - np.stack([top + 0.024, top + 0.002], 1)) / TX)], -1))
    yf = np.stack([top, top - 0.008, np.minimum(top - 0.010, 0.035), np.full(NXM + 1, F0 + 0.004)], 1)
    zf = np.stack([FACE_Z + out - 0.005, FACE_Z + out, FACE_Z + out + 0.001, FACE_Z + out + 0.004], 1)
    Xf = np.repeat(gx[:, None], 4, 1)
    nf = np.zeros(Xf.shape + (3,))
    nf[..., 2] = 1.0
    g.grid(np.stack([Xf, yf, zf], -1), nf, np.stack([Xf / L, vtex(R_FACE + (F1 - yf) / TX)], -1))
    # szyny
    xj = joints[m] - x0
    rx = np.unique(np.concatenate([np.linspace(0, L, 13), [xj - PLATE - 0.002, xj - PLATE, xj + PLATE, xj + PLATE + 0.002]]))
    for k, zr in enumerate(RAIL_Z):
        wz, wy = wave(rx + x0, k)
        P = np.zeros((len(rx), len(PROF), 3))
        P[..., 0] = rx[:, None]
        P[..., 1] = RAIL_B + PROF[:, 1] + wy[:, None]
        P[..., 2] = zr + PROF[:, 0] + wz[:, None]
        pl = np.abs(rx - xj) <= PLATE + 1e-6
        for i in WEB:
            P[pl, i, 2] += math.copysign(0.011, PROF[i, 0])
        nv = np.zeros(P.shape)
        pn = np.array([ndimage.gaussian_filter1d(nrow[:, c], 2.0 * SS)[np.clip((PLEN / PLEN[-1] * NR).astype(int), 0, NR - 1)] for c in range(3)]).T
        nv[:] = pn
        UV = np.stack([np.repeat(rx[:, None] / L, len(PROF), 1), np.repeat(vtex(R_RAIL + PLEN / PLEN[-1] * H_RAIL)[None], len(rx), 0)], -1)
        g.grid(P, nv, UV)
    v, nn, uv, f = np.concatenate(g.v), np.concatenate(g.n), np.concatenate(g.uv), np.concatenate(g.f)
    nn = nn / np.linalg.norm(nn, axis=1, keepdims=True)
    mesh = trimesh.Trimesh(vertices=v.astype(np.float32), faces=f, vertex_normals=nn.astype(np.float32), process=False,
                           visual=trimesh.visual.TextureVisuals(uv=uv, material=trimesh.visual.material.PBRMaterial(name="track")))
    sc = trimesh.Scene()
    sc.add_geometry(mesh, geom_name="skin", node_name="skin")
    sc.export(os.path.join(A.out, f"rs_track_{tag}.glb"))
    cut = slice(m * TW, (m + 1) * TW)
    for name, img in (("albedo.jpg", srgb(sheets["alb"][:, cut])), ("osn.png", sheets["n"][:, cut] * 0.5 + 0.5), ("orm.jpg", sheets["orm"][:, cut])):
        kw = dict(quality=95, subsampling=0) if name.endswith("jpg") else dict(optimize=True)
        Image.fromarray((np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(A.out, f"rs_track_{tag}_{name}"), **kw)
    log(f"[{tag}] {len(f)} trójkątów, y {v[:, 1].min():.3f}…{v[:, 1].max():.3f}, z {v[:, 2].min():.3f}…{v[:, 2].max():.3f}, tekstura {TW}x{TH}")
