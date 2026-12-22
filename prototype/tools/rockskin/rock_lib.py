"""Skała podziemi: wspólne funkcje generatora (`rock_gen.py`) i wypieku (`rock_bake.py`).

Rodzaje pasów (`KIND`): ściana tła oraz pasy obrzeża — strop i boki (`roof`) i podłoga (`floor`) ze skały, strop i boki (`croof`)
i podłoga (`cfloor`) z wyszczerbionego betonu. Pas obrzeża ma x wzdłuż obrysu wnętrza, y = 0 na linii kafla i z świata gry (przekrój na ZF).

Pole odległości = koperta + lista operacji w ustalonej kolejności:
  SUB  – odprysk: wycięcie wypukłego wielościanu (płaszczyzna przełomu, ścianki rozchylone na zewnątrz, dno),
  ADD  – wypukły blok: wystający fragment calizny albo okruch urobku,
  FISS – szczelina w kształcie V wzdłuż spękania (szerokość maleje z głębokością pod powierzchnią),
  CORE – nienaruszalny rdzeń: skała głębiej niż zadany zapas pod kopertą wraca (bez niej zdarzały się wnęki po 2 m),
  FILL – podłoga: ubity miał wypełnia zagłębienia do falującego poziomu.
Pole liczone jest w przestrzeni lekko pofalowanej (`warp`): płaszczyzny przełomów wyginają się o kilka stopni jak w naturze, a krawędzie
zostają ostre. Te same operacje działają na siatce wokseli (geometria) i dokładnie w punktach tekseli (wypiek): normalna to gradient
aktywnej płaszczyzny, więc krawędzie fasetek w teksturze są ostre, a odpryski mniejsze od woksela też widać.

Ściana powtarza się co PERIOD w osi x: każdy szum ma całkowitą liczbę komórek na okres, a operacje przy brzegu okresu mają kopie po drugiej
stronie (`rock_gen.py` `push`). Cztery moduły obok siebie to ciągła ściana, a kadr gry (ok. 26 m) nie pokazuje powtórzenia.
"""
import math

import numpy as np
from numba import njit, prange

PERIOD = 32.04                                     # m: okres ściany; wielokrotność woksela (0,03 m) i czterech modułów
M32 = np.int64(0xFFFFFFFF)
SUB, ADD, FISS, CORE, FILL = 0, 1, 2, 3, 4
MAXP = 16
L_BASE, L_JOINT, L_FRESH, L_STEP, L_FISS, L_KNOB, L_RUB, L_MUCK = 1, 2, 3, 4, 5, 6, 7, 8
LAB_NAMES = {1: "baza", 2: "spękanie", 3: "świeży przełom", 4: "ścianka odprysku", 5: "szczelina", 6: "blok", 7: "urobek", 8: "miał"}
KIND = {"wall": 0, "roof": 1, "floor": 2, "croof": 3, "cfloor": 4, "crag": 5}   # crag: skała na powierzchni z bloków (`crag_layout.py`), bez koperty
ZF = 1.1                                           # m: płaszczyzna przekroju = `Level3D.DEPTH_FRONT`
ZF_LOOSE = 0.04                                    # m: koperta wystaje tyle przed przekrój; równo docina ją generator (pofalowanie ma ±3,3 cm)
BLOCKS = 27                                        # bloków stropu na okres (średnio co 1,19 m): `_step`
WARP_A = np.array([0.050, 0.016], np.float64)      # amplituda pofalowania (m, ±połowa)
WARP_C = np.array([0.36, 0.105], np.float64)       # długość fali (m)
WMAX = float(0.5 * WARP_A.sum())                   # największe przesunięcie na oś
WARP_K = {"wall": 1.0, "roof": 0.5, "floor": 0.4, "croof": 0.35, "cfloor": 0.3, "crag": 0.55}   # pas jest prawie płaski: pełne falowanie wyglądało jak plastelina


def hash3(ix, iy, iz, seed):
    h = (ix * np.int64(0x8DA6B343) + iy * np.int64(0xD8163841) + iz * np.int64(0xCB1AB31F)
         + np.int64((int(seed) * 0x9E3779B1) & 0xFFFFFFFF)) & M32
    h ^= h >> 13
    h = (h * np.int64(0x5BD1E995)) & M32
    h ^= h >> 15
    return (h & np.int64(0xFFFFFF)).astype(np.float32) * np.float32(1.0 / 16777216.0)


@njit(cache=True)
def _sd(seed):
    return (seed * 0x9E3779B1) & 0xFFFFFFFF


@njit(cache=True)
def _h(ix, iy, iz, s):
    h = (ix * 0x8DA6B343 + iy * 0xD8163841 + iz * 0xCB1AB31F + s) & 0xFFFFFFFF
    h ^= h >> 13
    h = (h * 0x5BD1E995) & 0xFFFFFFFF
    h ^= h >> 15
    return (h & 0xFFFFFF) * (1.0 / 16777216.0)


@njit(cache=True)
def _vn3(x, y, z, cx, cy, cz, s):
    """Szum wartości o komórce (cx, cy, cz), okresowy w x co PERIOD; zakres ±0,5."""
    n = max(1, int(round(PERIOD / cx)))
    gx, gy, gz = x * n / PERIOD, y / cy, z / cz
    fx, fy, fz = math.floor(gx), math.floor(gy), math.floor(gz)
    ix, iy, iz = int(fx) % n, int(fy), int(fz)
    i1 = (ix + 1) % n
    u, v, w = gx - fx, gy - fy, gz - fz
    u, v, w = u * u * (3 - 2 * u), v * v * (3 - 2 * v), w * w * (3 - 2 * w)
    a, b = _h(ix, iy, iz, s), _h(i1, iy, iz, s)
    c, d = _h(ix, iy + 1, iz, s), _h(i1, iy + 1, iz, s)
    e, f = _h(ix, iy, iz + 1, s), _h(i1, iy, iz + 1, s)
    g, h = _h(ix, iy + 1, iz + 1, s), _h(i1, iy + 1, iz + 1, s)
    x00, x10, x01, x11 = a + (b - a) * u, c + (d - c) * u, e + (f - e) * u, g + (h - g) * u
    y0, y1 = x00 + (x10 - x00) * v, x01 + (x11 - x01) * v
    return y0 + (y1 - y0) * w - 0.5


@njit(cache=True)
def _vn1(x, y, z, cell, s):
    return _vn3(x, y, z, cell, cell, cell, s)


@njit(cache=True)
def _vng1(x, y, z, cell, s):
    """Szum wartości z gradientem (pochodna `warp`)."""
    n = max(1, int(round(PERIOD / cell)))
    kx = n / PERIOD
    gx, gy, gz = x * kx, y / cell, z / cell
    fx, fy, fz = math.floor(gx), math.floor(gy), math.floor(gz)
    ix, iy, iz = int(fx) % n, int(fy), int(fz)
    i1 = (ix + 1) % n
    p, q, r = gx - fx, gy - fy, gz - fz
    u, v, w = p * p * (3 - 2 * p), q * q * (3 - 2 * q), r * r * (3 - 2 * r)
    du, dv, dw = 6 * p * (1 - p) * kx, 6 * q * (1 - q) / cell, 6 * r * (1 - r) / cell
    a, b = _h(ix, iy, iz, s), _h(i1, iy, iz, s)
    c, d = _h(ix, iy + 1, iz, s), _h(i1, iy + 1, iz, s)
    e, f = _h(ix, iy, iz + 1, s), _h(i1, iy, iz + 1, s)
    g, h = _h(ix, iy + 1, iz + 1, s), _h(i1, iy + 1, iz + 1, s)
    k1, k2, k3 = b - a, c - a, e - a
    k4, k5, k6 = a - b - c + d, a - c - e + g, a - b - e + f
    k7 = -a + b + c - d + e - f - g + h
    val = a + k1 * u + k2 * v + k3 * w + k4 * u * v + k5 * v * w + k6 * w * u + k7 * u * v * w - 0.5
    return (val, du * (k1 + k4 * v + k6 * w + k7 * v * w), dv * (k2 + k5 * w + k4 * u + k7 * w * u),
            dw * (k3 + k6 * u + k5 * v + k7 * u * v))


@njit(parallel=True, cache=True)
def _vnoise(P, cx, cy, cz, seed):
    n = P.shape[0]
    out = np.empty(n, np.float32)
    s = _sd(seed)
    for i in prange(n):
        out[i] = _vn3(float(P[i, 0]), float(P[i, 1]), float(P[i, 2]), cx, cy, cz, s)
    return out


@njit(cache=True)
def _vnoise_small(P, cx, cy, cz, seed):
    out = np.empty(P.shape[0], np.float32)
    s = _sd(seed)
    for i in range(P.shape[0]):
        out[i] = _vn3(float(P[i, 0]), float(P[i, 1]), float(P[i, 2]), cx, cy, cz, s)
    return out


def vnoise(P, cell, seed):
    """Szum w punktach P; `cell` liczba albo (cx, cy, cz). Małe porcje bez puli wątków: synchronizacja rdzeni kosztuje więcej niż liczenie."""
    c = (float(cell),) * 3 if np.isscalar(cell) else tuple(float(v) for v in cell)
    return (_vnoise if len(P) > 4000 else _vnoise_small)(np.ascontiguousarray(P), c[0], c[1], c[2], int(seed))


def fbm(P, cell, seed, oct=3):
    c = np.array((cell,) * 3 if np.isscalar(cell) else cell, np.float64)
    s, a, tot = 0.0, 1.0, 0.0
    for o in range(oct):
        s = s + a * vnoise(P, c / 2 ** o, seed + 17 * o)
        tot += a
        a *= 0.5
    return s / tot


def nrm(v):
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)


def basis(a):
    """Dwa wektory prostopadłe do a (a: (m,3) albo (3,))."""
    one = a.ndim == 1
    a2 = np.atleast_2d(a).astype(np.float32)
    ref = np.where(np.abs(a2[:, 1:2]) < 0.9, np.array([[0, 1, 0]], np.float32), np.array([[1, 0, 0]], np.float32))
    e1 = nrm(np.cross(ref, a2))
    e2 = np.cross(a2, e1)
    return (e1[0], e2[0]) if one else (e1, e2)


# ---------- pofalowanie przestrzeni ----------
@njit(parallel=True, cache=True)
def _warp(P, S, A, C):
    n = P.shape[0]
    out = np.empty((n, 3), np.float32)
    for i in prange(n):
        x, y, z = float(P[i, 0]), float(P[i, 1]), float(P[i, 2])
        for a in range(3):
            w = 0.0
            for o in range(len(A)):
                w += A[o] * _vn1(x, y, z, C[o], _sd(S + 701 + 10 * o + a))
            out[i, a] = P[i, a] + w
    return out


@njit(parallel=True, cache=True)
def _warp_jt(P, G, S, A, C):
    """Gradient w przestrzeni rzeczywistej: J^T g, gdzie J = I + dw/dP; znormalizowany."""
    n = P.shape[0]
    out = np.empty((n, 3), np.float32)
    for i in prange(n):
        x, y, z = float(P[i, 0]), float(P[i, 1]), float(P[i, 2])
        g0, g1, g2 = float(G[i, 0]), float(G[i, 1]), float(G[i, 2])
        r0, r1, r2 = g0, g1, g2
        for a in range(3):
            ga = g0 if a == 0 else (g1 if a == 1 else g2)
            for o in range(len(A)):
                _, dx, dy, dz = _vng1(x, y, z, C[o], _sd(S + 701 + 10 * o + a))
                m = A[o] * ga
                r0 += m * dx
                r1 += m * dy
                r2 += m * dz
        ln = math.sqrt(r0 * r0 + r1 * r1 + r2 * r2) + 1e-12
        out[i, 0], out[i, 1], out[i, 2] = r0 / ln, r1 / ln, r2 / ln
    return out


def warp(P, cfg):
    return _warp(np.ascontiguousarray(P, np.float32), int(cfg["seed"]), WARP_A * WARP_K[cfg.get("kind", "wall")], WARP_C)


def warp_jt(P, G, cfg):
    return _warp_jt(np.ascontiguousarray(P, np.float32), np.ascontiguousarray(G, np.float32), int(cfg["seed"]),
                    WARP_A * WARP_K[cfg.get("kind", "wall")], WARP_C)


# ---------- koperta ściany ----------
@njit(cache=True)
def _clip01(v):
    return 0.0 if v < 0.0 else (1.0 if v > 1.0 else v)


@njit(cache=True)
def _zs(x, y, S, rel):
    """Głębokość koperty (m; +z ku kamerze): wybrzuszenia 5,5 / 2,4 / 1,15 m i ława przy podłodze; `rel` skaluje relief.
    Strop, boki i wnęki dociąga do ściany shader gry (`rockskin3d.gd`), więc koperta nie zna kształtu wnętrza."""
    z = 0.62 * _vn1(x, y, 0.0, 5.5, _sd(S + 1)) + 0.52 * _vn1(x, y, 0.0, 2.4, _sd(S + 2)) + 0.26 * _vn1(x, y, 0.0, 1.15, _sd(S + 3))
    return 0.42 + rel * (z + 0.40 * _clip01(1.0 - y / 0.8) ** 2)


@njit(cache=True)
def _ss(a, b, x):
    t = _clip01((x - a) / (b - a))
    return t * t * (3 - 2 * t)


@njit(cache=True)
def _prof(z, kind):
    """Pas obrzeża w przekroju: (średnia głębokość, amplituda wybrzuszeń, największa głębokość) w m od linii kafla. Przy płaszczyźnie gry
    (z = 0) płytko, bo tam stoją i wiszą postacie; głębiej na wardze przekroju i przy ścianie tła."""
    lip, back = _ss(0.30, 1.0, z), _ss(-0.6, -1.7, z)
    if kind == 1:
        return 0.012 + 0.076 * lip + 0.056 * back, 0.02 + 0.17 * lip + 0.13 * back, 0.08 + 0.54 * lip + 0.20 * back
    if kind == 2:
        return 0.007 + 0.004 * lip + 0.015 * back, 0.012 + 0.010 * lip + 0.04 * back, 0.05 + 0.10 * lip + 0.08 * back
    if kind == 3:
        return 0.0, 0.0, 0.07 + 0.33 * lip
    return 0.0, 0.0, 0.05 + 0.085 * lip


@njit(cache=True)
def _block(i, u, S):
    """Blok `i` stropu: wysokość (m nad linią kafla) w miejscu `u` (w szerokościach bloku) i jego lewa granica."""
    k, n = i % BLOCKS, (i + 1) % BLOCKS
    lo = i + 0.6 * (_h(k, 0, 0, _sd(S + 36)) - 0.5)
    hi = i + 1 + 0.6 * (_h(n, 0, 0, _sd(S + 36)) - 0.5)
    tilt = 0.20 * (_h(k, 2, 0, _sd(S + 36)) - 0.5)
    return max(0.15 * _h(k, 1, 0, _sd(S + 36)) + tilt * (u - 0.5 * (lo + hi)) * PERIOD / BLOCKS, 0.0), lo, hi


@njit(cache=True)
def _step(x, z, S, kind):
    """Uskoki stropu ze skały (m nad linią kafla): kolejne bloki trzymają się na różnej wysokości, lekko przechylone, a granice idą skosem
    w głąb. Kamera stoi na wysokości stropu i widzi jego sylwetkę, czyli najniższe miejsca, więc uskok musi iść przez całą szerokość chodnika:
    bez nich strop wyglądał na ucięty od linijki. Na wardze przekroju gasną, bo tam rysunek dają wyłomy."""
    k = 1.0 - _ss(0.30, 0.80, z)
    if kind != 1 or k <= 0.0:
        return 0.0
    u = (x + 0.20 * z + 0.30 * _vn1(x, 0.0, z, 0.9, _sd(S + 35))) * BLOCKS / PERIOD
    i = int(math.floor(u))
    v, lo, hi = _block(i, u, S)
    if u < lo:
        i -= 1
        v, lo, hi = _block(i, u, S)
    elif u >= hi:
        i += 1
        v, lo, hi = _block(i, u, S)
    w = 0.035 * BLOCKS / PERIOD                    # połowa szerokości uskoku: 3,5 cm
    if u - lo < w:
        v += (_block(i - 1, u, S)[0] - v) * 0.5 * (1.0 - (u - lo) / w)
    elif hi - u < w:
        v += (_block(i + 1, u, S)[0] - v) * 0.5 * (1.0 - (hi - u) / w)
    return k * v


@njit(cache=True)
def _dep(x, z, S, rel, kind):
    """Głębokość koperty pasa obrzeża pod linią kafla (m, nie mniej niż zero)."""
    b, a, _ = _prof(z, kind)
    n = 0.62 * _vn1(x, 0.0, z, 5.5, _sd(S + 1)) + 0.52 * _vn1(x, 0.0, z, 2.4, _sd(S + 2)) + 0.26 * _vn1(x, 0.0, z, 1.15, _sd(S + 3))
    return max(b + rel * a * n, 0.0) + _step(x, z, S, kind)


@njit(cache=True)
def _fill_y(x, z, S):
    """Poziom miału na podłodze (m; ujemny): w pasie chodzenia 1–4 cm pod linią kafla. Na wardze przekroju zsypał się: schodzi głębiej niż
    wyłomy, bo gładkie lustro miału dawało tam krawędź prostą jak od linijki."""
    n = 0.6 * _vn1(x, 0.0, z, 1.7, _sd(S + 21)) + 0.4 * _vn1(x, 0.0, z, 0.55, _sd(S + 22))
    return -(0.026 + 0.034 * n + 0.42 * _ss(0.35, 0.95, z) + 0.030 * _ss(-0.6, -1.7, z))


@njit(cache=True)
def _base1(x, y, z, S, rel, kind):
    if kind == 5:                                  # skała na powierzchni: samo powietrze, bryłę składają bloki (ADD)
        return 50.0, 0.0, 0.0, 1.0
    h = 0.006
    if kind > 0:                                   # pas obrzeża: strop (skała nad y) albo podłoga (skała pod y), przycięte płaszczyzną przekroju
        sg = -1.0 if kind == 1 or kind == 3 else 1.0
        dep = _dep(x, z, S, rel, kind)
        gx = (_dep(x + h, z, S, rel, kind) - _dep(x - h, z, S, rel, kind)) / (2 * h)
        gz = (_dep(x, z + h, S, rel, kind) - _dep(x, z - h, S, rel, kind)) / (2 * h)
        k = math.sqrt(1 + gx * gx + gz * gz)
        v = (sg * y + dep) / k
        f = z - (ZF + ZF_LOOSE)
        if f > v:
            return f, 0.0, 0.0, 1.0
        return v, gx / k, sg / k, gz / k
    gx = (_zs(x + h, y, S, rel) - _zs(x - h, y, S, rel)) / (2 * h)
    gy = (_zs(x, y + h, S, rel) - _zs(x, y - h, S, rel)) / (2 * h)
    k = math.sqrt(1 + gx * gx + gy * gy)
    return (z - _zs(x, y, S, rel)) / k, -gx / k, -gy / k, 1.0 / k


@njit(parallel=True, cache=True)
def _base(P, S, rel, kind):
    n = P.shape[0]
    val = np.empty(n, np.float32)
    g = np.empty((n, 3), np.float32)
    for i in prange(n):
        val[i], g[i, 0], g[i, 1], g[i, 2] = _base1(float(P[i, 0]), float(P[i, 1]), float(P[i, 2]), S, rel, kind)
    return val, g


def base_eval(P, cfg, grad=False):
    """Wartość koperty (i gradient) w punktach przestrzeni pofalowanej; ujemne = skała."""
    val, g = _base(np.ascontiguousarray(P, np.float32), int(cfg["seed"]), float(cfg["relief"]), KIND[cfg.get("kind", "wall")])
    return (val, g) if grad else val


def depth_max(q, S, kind):
    """Największa głębokość pasa obrzeża w punkcie q (m od linii kafla) i sam uskok stropu w tym miejscu — dla `rock_gen.py`. Głębokość jest
    zaokrąglona do float32: od ostatnich cyfr zależą dalsze losowania, a gotowe pasy mają dać się odtworzyć co do bitu."""
    k = KIND[kind]
    return float(np.float32(_prof(float(q[2]), k)[2])), float(_step(float(q[0]), float(q[2]), S, k))


@njit(cache=True)
def _core_dep(x, z, S, kind):
    """Rdzeń pasa obrzeża: najgłębsze miejsce (m pod linią kafla), z falowaniem. Na wardze wychodzi na wierzch w najgłębszych wyłomach, więc ma
    tam własny relief; gładki dawał krawędź przekroju prostą jak od linijki przez ponad metr."""
    lim = (1.07 if kind == 1 else 1.15) * _prof(z, kind)[2] * (1.0 + 0.10 * _vn1(x, 0.0, z, 1.4, _sd(S + 31)))
    return lim + _step(x, z, S, kind) + _ss(0.30, 1.0, z) * (0.034 * _vn1(x, 0.0, z, 0.52, _sd(S + 32)) + 0.022 * _vn1(x, 0.0, z, 0.19, _sd(S + 33)))


def core_max(kind):
    """Najgłębszy możliwy punkt rdzenia na wardze (m pod linią kafla)."""
    k = KIND[kind]
    return 1.10 * (1.07 if k == 1 else 1.15) * float(_prof(ZF, k)[2]) + 0.034 + 0.022


@njit(parallel=True, cache=True)
def _core_grad(P, S, kind):
    h = 0.006
    sg = -1.0 if kind == 1 or kind == 3 else 1.0
    out = np.empty((P.shape[0], 3), np.float32)
    for i in prange(P.shape[0]):
        x, z = float(P[i, 0]), float(P[i, 2])
        gx = (_core_dep(x + h, z, S, kind) - _core_dep(x - h, z, S, kind)) / (2 * h)
        gz = (_core_dep(x, z + h, S, kind) - _core_dep(x, z - h, S, kind)) / (2 * h)
        k = math.sqrt(1 + gx * gx + gz * gz)
        out[i, 0], out[i, 1], out[i, 2] = gx / k, sg / k, gz / k
    return out


@njit(parallel=True, cache=True)
def _fill_grad(P, S):
    h = 0.006
    out = np.empty((P.shape[0], 3), np.float32)
    for i in prange(P.shape[0]):
        x, z = float(P[i, 0]), float(P[i, 2])
        gx = (_fill_y(x + h, z, S) - _fill_y(x - h, z, S)) / (2 * h)
        gz = (_fill_y(x, z + h, S) - _fill_y(x, z - h, S)) / (2 * h)
        k = math.sqrt(1 + gx * gx + gz * gz)
        out[i, 0], out[i, 1], out[i, 2] = -gx / k, 1.0 / k, -gz / k
    return out


# ---------- operacje ----------
class Ops:
    """Lista operacji; `pid` = numer oryginału, gdy operacja jest kopią po drugiej stronie okresu (ten sam odcień i losowe cechy)."""

    def __init__(self):
        self.rows = []

    def add(self, typ, c, planes, lo, hi, grid=True, prm=(0.0, 0.0, 0.0, 0.0), pid=-1):
        assert len(planes) <= MAXP
        k = len(self.rows)
        self.rows.append((typ, np.asarray(c, np.float32), planes, np.asarray(lo, np.float32), np.asarray(hi, np.float32),
                          grid, np.asarray(prm, np.float32), k if pid < 0 else pid))
        return k

    def __len__(self):
        return len(self.rows)

    def pack(self):
        K = len(self.rows)
        o = dict(T=np.zeros(K, np.int8), C=np.zeros((K, 3), np.float32), N=np.zeros((K, MAXP, 3), np.float32),
                 O=np.full((K, MAXP), 1e9, np.float32), L=np.zeros((K, MAXP), np.int8), NP=np.zeros(K, np.int8),
                 LO=np.zeros((K, 3), np.float32), HI=np.zeros((K, 3), np.float32), G=np.zeros(K, bool),
                 PRM=np.zeros((K, 4), np.float32), ID=np.zeros(K, np.int32))
        for k, (typ, c, planes, lo, hi, grid, prm, pid) in enumerate(self.rows):
            o["T"][k], o["C"][k], o["LO"][k], o["HI"][k], o["G"][k], o["PRM"][k], o["ID"][k] = typ, c, lo, hi, grid, prm, pid
            o["NP"][k] = len(planes)
            for i, (n, off, lab) in enumerate(planes):
                o["N"][k, i], o["O"][k, i], o["L"][k, i] = n, off, lab
        return o


@njit(cache=True)
def _fiss(x, y, z, c, J, prm, cur):
    """Szczelina V: (wartość, strona) albo (-1e9, 0), gdy punkt poza zasięgiem."""
    w0, dep, Rd, sd = float(prm[0]), float(prm[1]), float(prm[2]), int(prm[3])
    X, Y, Z = x - c[0], y - c[1], z - c[2]
    dist = J[0] * X + J[1] * Y + J[2] * Z
    rad = math.sqrt(max(X * X + Y * Y + Z * Z - dist * dist, 0.0))
    dist += 0.05 * _vn1(x, y, z, 0.45, _sd(sd)) + 0.02 * _vn1(x, y, z, 0.13, _sd(sd + 1))
    strip = dep < 0.0                              # pas obrzeża: szczelina gaśnie przed przekrojem (liczy się jak powierzchnia, więc cięłaby go bez końca)
    w = w0 * _clip01(1.0 + cur / abs(dep)) * _clip01((Rd - rad) / (0.3 * Rd))
    if strip:
        w *= _clip01((ZF - 0.05 - z) / 0.18)
    if w <= 0.0:
        return -1e9, 0
    return -(abs(dist) - 0.5 * w), (1 if dist < 0 else 0)


@njit(cache=True)
def _apply1(x, y, z, t, c, N, O, npl, prm, v):
    """Operacja w punkcie: (zmienia?, nowa wartość, aktywna płaszczyzna)."""
    if t == FISS:
        cand, a = _fiss(x, y, z, c, N[0], prm, v)
        return cand > v, cand, a
    if t == CORE:                                  # przy podłodze zapas maleje do zera: za tylną krawędzią kafla podłogi nie zostaje szpara
        kind = int(prm[0])
        if kind > 0:                               # pas obrzeża: głębokość liczona od linii kafla
            cand = _core_dep(x, z, int(prm[3]), kind) + float(prm[1]) + (-y if kind == 1 or kind == 3 else y)
            cand = max(cand, z - (ZF + ZF_LOOSE))
        else:
            cand = _base1(x, y, z, int(prm[3]), float(prm[2]), 0)[0] + float(prm[1]) * (0.05 + 0.95 * _clip01(y / 0.7))
        return cand < v, cand, 0
    if t == FILL:
        cand = max(y - _fill_y(x, z, int(prm[3])), z - (ZF + ZF_LOOSE))
        return cand < v, cand, 0
    X, Y, Z = x - c[0], y - c[1], z - c[2]
    lim = -v if t == SUB else v
    best, arg = -1e9, 0
    for j in range(npl):
        q = N[j, 0] * X + N[j, 1] * Y + N[j, 2] * Z - O[j]
        if q > best:
            best, arg = q, j
            if best >= lim:
                return False, 0.0, 0
    return True, (-best if t == SUB else best), arg


@njit(cache=True)
def _grid_row(d, OWN, OPL, WX, WY, WZ, i, j0, j1, k0, k1, t, c, N, O, npl, prm, lo, hi, kid):
    cnt = 0
    for j in range(j0, j1):
        for k in range(k0, k1):
            x, y, z = float(WX[i, j, k]), float(WY[i, j, k]), float(WZ[i, j, k])
            if x < lo[0] or x > hi[0] or y < lo[1] or y > hi[1] or z < lo[2] or z > hi[2]:
                continue
            u, v, a = _apply1(x, y, z, t, c, N, O, npl, prm, float(d[i, j, k]))
            if u:
                d[i, j, k] = v
                OWN[i, j, k] = kid
                OPL[i, j, k] = a
                cnt += 1
    return cnt


@njit(parallel=True, cache=True)
def _grid_op_par(d, OWN, OPL, WX, WY, WZ, i0, i1, j0, j1, k0, k1, t, c, N, O, npl, prm, lo, hi, kid):
    cnt = 0
    for i in prange(i0, i1):
        cnt += _grid_row(d, OWN, OPL, WX, WY, WZ, i, j0, j1, k0, k1, t, c, N, O, npl, prm, lo, hi, kid)
    return cnt


@njit(cache=True)
def _grid_op_small(d, OWN, OPL, WX, WY, WZ, i0, i1, j0, j1, k0, k1, t, c, N, O, npl, prm, lo, hi, kid):
    cnt = 0
    for i in range(i0, i1):
        cnt += _grid_row(d, OWN, OPL, WX, WY, WZ, i, j0, j1, k0, k1, t, c, N, O, npl, prm, lo, hi, kid)
    return cnt


def grid_op(*a):
    i0, i1, j0, j1, k0, k1 = a[6:12]
    return (_grid_op_par if (i1 - i0) * (j1 - j0) * (k1 - k0) > 60000 else _grid_op_small)(*a)


@njit(cache=True)
def _cell_ops(ks, LO, HI, org, cell, dims, comp, ncell):
    """CSR: dla każdej niepustej komórki lista operacji (w kolejności ks), których prostopadłościan ją przecina."""
    cnt = np.zeros(ncell + 1, np.int64)
    start = np.zeros(ncell + 1, np.int64)
    lst = np.empty(0, np.int32)
    fill = cnt[:-1].copy()
    for pas in range(2):
        if pas == 1:
            for i in range(ncell):
                start[i + 1] = start[i] + cnt[i]
            lst = np.empty(start[ncell], np.int32)
            fill = start[:-1].copy()
        for q in range(len(ks)):
            k = ks[q]
            a0 = max(int(math.floor((LO[k, 0] - org[0]) / cell)), 0)
            a1 = max(int(math.floor((LO[k, 1] - org[1]) / cell)), 0)
            a2 = max(int(math.floor((LO[k, 2] - org[2]) / cell)), 0)
            b0 = min(int(math.floor((HI[k, 0] - org[0]) / cell)), dims[0] - 1)
            b1 = min(int(math.floor((HI[k, 1] - org[1]) / cell)), dims[1] - 1)
            b2 = min(int(math.floor((HI[k, 2] - org[2]) / cell)), dims[2] - 1)
            for i in range(a0, b0 + 1):
                for j in range(a1, b1 + 1):
                    base = (i * dims[1] + j) * dims[2]
                    for l in range(a2, b2 + 1):
                        ci = comp[base + l]
                        if ci < 0:
                            continue
                        if pas == 0:
                            cnt[ci] += 1
                        else:
                            lst[fill[ci]] = k
                            fill[ci] += 1
    return start, lst


@njit(parallel=True, cache=True)
def _eval_cells(P, order, cs, ce, ostart, olist, T, C, N, O, NP, LO, HI, PRM, val, own, opl):
    for ci in prange(len(cs)):
        for a in range(cs[ci], ce[ci]):
            i = order[a]
            x, y, z = float(P[i, 0]), float(P[i, 1]), float(P[i, 2])
            v, ow, pl = float(val[i]), own[i], opl[i]
            for b in range(ostart[ci], ostart[ci + 1]):
                k = olist[b]
                if x < LO[k, 0] or x > HI[k, 0] or y < LO[k, 1] or y > HI[k, 1] or z < LO[k, 2] or z > HI[k, 2]:
                    continue
                u, nv, arg = _apply1(x, y, z, T[k], C[k], N[k], O[k], int(NP[k]), PRM[k], v)
                if u:
                    v, ow, pl = nv, k, arg
            val[i], own[i], opl[i] = v, ow, pl


class PIndex:
    """Punkty posortowane po komórkach przestrzeni; wybór punktów w prostopadłościanie i listy operacji na komórkę."""

    def __init__(self, P, cell=0.12):
        self.P = P
        self.cell = float(cell)
        self.org = (P.min(0) - 1e-3).astype(np.float64)
        ci = np.floor((P - self.org) / self.cell).astype(np.int64)
        self.dims = ci.max(0) + 1
        key = (ci[:, 0] * self.dims[1] + ci[:, 1]) * self.dims[2] + ci[:, 2]
        self.order = np.argsort(key, kind="stable")
        self.skey = key[self.order]
        ch = np.flatnonzero(np.diff(self.skey)) + 1
        self.cs = np.concatenate([[0], ch]).astype(np.int64)
        self.ce = np.concatenate([ch, [len(key)]]).astype(np.int64)
        self.comp = np.full(int(np.prod(self.dims)), -1, np.int64)
        self.comp[self.skey[self.cs]] = np.arange(len(self.cs))

    def query(self, lo, hi):
        a = np.maximum(np.floor((lo - self.org) / self.cell).astype(np.int64), 0)
        b = np.minimum(np.floor((hi - self.org) / self.cell).astype(np.int64), self.dims - 1)
        if np.any(b < a):
            return np.zeros(0, np.int64)
        ii, jj = np.meshgrid(np.arange(a[0], b[0] + 1), np.arange(a[1], b[1] + 1), indexing="ij")
        base = (ii.ravel() * self.dims[1] + jj.ravel()) * self.dims[2]
        s = np.searchsorted(self.skey, base + a[2], "left")
        e = np.searchsorted(self.skey, base + b[2], "right")
        ln = e - s
        tot = int(ln.sum())
        if tot == 0:
            return np.zeros(0, np.int64)
        idx = np.repeat(s - np.concatenate([[0], np.cumsum(ln)[:-1]]), ln) + np.arange(tot)
        sel = self.order[idx]
        q = self.P[sel]
        return sel[np.all(q >= lo, 1) & np.all(q <= hi, 1)]


def eval_ops(ops, pidx, ks, val, own, opl):
    """Kolejne operacje ks na polu (val, own, opl) w punktach pidx.P (przestrzeń pofalowana). Zmienia tablice w miejscu."""
    st, lst = _cell_ops(np.asarray(ks, np.int64), ops["LO"], ops["HI"], pidx.org, pidx.cell, pidx.dims, pidx.comp, len(pidx.cs))
    _eval_cells(pidx.P, pidx.order, pidx.cs, pidx.ce, st, lst, ops["T"], ops["C"], ops["N"], ops["O"], ops["NP"], ops["LO"], ops["HI"],
                ops["PRM"], val, own, opl)
    return val, own, opl


def eval_points(Pw, ops, cfg, pidx=None, ks=None):
    """Dokładne pole w punktach przestrzeni pofalowanej: wartość, właściciel (operacja, -1 = koperta), płaszczyzna."""
    val = base_eval(Pw, cfg).astype(np.float32)
    own = np.full(len(Pw), -1, np.int32)
    opl = np.zeros(len(Pw), np.int8)
    if pidx is None:
        pidx = PIndex(Pw)
    return eval_ops(ops, pidx, np.arange(len(ops["T"])) if ks is None else ks, val, own, opl)


def owner_normal(Pw, own, opl, ops, cfg):
    """Gradient pola (na zewnątrz skały, w przestrzeni pofalowanej) z aktywnej płaszczyzny; koperta: gradient funkcji."""
    g = np.zeros((len(Pw), 3), np.float32)
    lab = np.zeros(len(Pw), np.int8)
    b = own < 0
    if b.any():
        g[b] = base_eval(Pw[b], cfg, grad=True)[1]
        lab[b] = L_BASE
    o = np.flatnonzero(~b)
    if len(o):
        k = own[o]
        t = ops["T"][k]
        n = ops["N"][k, opl[o]]
        fis = t == FISS                                # szczelina: gradient = -sign(dist) J; opl = 1 gdy dist < 0
        sg = np.where(fis, np.where(opl[o] == 1, 1.0, -1.0), np.where(t == SUB, -1.0, 1.0)).astype(np.float32)
        n = np.where(fis[:, None], ops["N"][k, 0], n)
        g[o] = n * sg[:, None]
        lab[o] = np.where(fis, L_FISS, ops["L"][k, opl[o]])
        co = t == CORE
        if co.any():
            kn = KIND[cfg["kind"]]
            g[o[co]] = _core_grad(Pw[o[co]], int(cfg["seed"]), kn) if kn > 0 else base_eval(Pw[o[co]], cfg, grad=True)[1]
        fi = t == FILL
        if fi.any():
            g[o[fi]] = _fill_grad(Pw[o[fi]], int(cfg["seed"]))
            lab[o[fi]] = L_MUCK
    return g, lab
