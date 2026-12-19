"""Skała ścian podziemi (`--rockskin`), krok 2: podział pasa na moduły i wypiek tekstur do UV.

Wejście: strip.npz z `rock_gen.py` + skany Poly Haven (CC0) rock_face (stare ściany spękań) i rock_face_03 (świeże przełomy).
Wyjście: 4 kolumny (a–d po 8,01 m) × 3 rzędy (0–2 od podłogi): rs_<k><r>.glb + _albedo.jpg (sRGB), _osn.png (normalna w przestrzeni obiektu),
_orm.jpg (R = AO, G = szorstkość, B = wilgoć).

UV: trójkąty widoczne od frontu leżą na stronie rzutowanej wprost (tyle samo tekseli na piksel ekranu bez względu na nachylenie, bez szwów),
a strome i zasłonięte pakuje xatlas na stronie obok. Sąsiednie moduły zachodzą na siebie o kilka cm, więc między nimi nie ma szpar.

Na teksel: rzut na powierzchnię siatki, potem 2 kroki Newtona na dokładnym polu (wszystkie operacje, też mikroodpryski 9 i 5 cm, których nie ma
w siatce) → normalna aktywnej płaszczyzny: ostre krawędzie fasetek niezależnie od woksela. Warstwy materiału: skan w układzie spękań → ton
strefowy i bloku → naloty żelaziste i manganowe → jaśniejsze świeże przełomy → rysy z obwódką → brud we wnękach → starte krawędzie → pył na
półkach → zacieki i mokra podstawa. Liczone w podwójnej rozdzielczości i uśredniane.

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
import trimesh
import xatlas

import rock_lib as R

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
JF = R.nrm(Z["J0"].astype(np.float32))             # osie rzutu skanu = systemy spękań
verts, faces, normals = Z["verts"], Z["faces"], Z["normals"]
nx, ny, nz = d.shape
CFG = {"seed": S, "relief": float(Z["relief"])}
nrm = R.nrm
log(f"siatka pola {d.shape}, {len(faces)} trójkątów, operacji {len(ops['T'])}, rys {len(CRC)}")


def samp(grid, p):
    return _tri(grid, p, X0, Y0, Z0, V)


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
for name, tile in (("rock_face", 2.38), ("rock_face_03", 2.70)):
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


def scan_one(p, n, fresh, key):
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
            sel = sel_all[fresh[sel_all] == (j == 1)]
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


def scan_sample(p, n, fresh, key):
    """Skan nie ma okresu ściany, więc ostatni metr okresu przechodzi w obraz z początku: brzegi okresu pasują do siebie."""
    q = p.copy()
    q[:, 0] = np.mod(q[:, 0], R.PERIOD)
    out, nd = scan_one(q, n, fresh, key)
    w = smooth(R.PERIOD - 1.0, R.PERIOD, q[:, 0])
    ii = np.flatnonzero(w > 0)
    if len(ii):
        o2, n2 = scan_one(q[ii] - np.array([R.PERIOD, 0, 0], np.float32), n[ii], fresh[ii], key[ii])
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
        for sh in (0.0, R.PERIOD, -R.PERIOD):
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


def layout(sv, sf, sn):
    """UV modułu w pikselach tekstury (TW × TH). Zwraca wierzchołki, normalne, trójkąty, UV, gęstość, udział strony bocznej, gęstość boku."""
    fw = TW - SIDE - 2 * PAD                       # strona frontowa razem z marginesem
    lo, hi = sv.min(0), sv.max(0)
    D = min((fw - 2 * PAD) / (hi[0] - lo[0]), (TH - 2 * PAD) / (hi[1] - lo[1]))
    fuv = np.stack([(sv[:, 0] - lo[0]) * D + PAD, (hi[1] - sv[:, 1]) * D + PAD], 1)
    n = np.cross(sv[sf[:, 1]] - sv[sf[:, 0]], sv[sf[:, 2]] - sv[sf[:, 0]])
    ar = np.linalg.norm(n, axis=1) + 1e-12
    front = n[:, 2] / ar >= NZ_FRONT
    fi = np.flatnonzero(front)
    bad = _covered((fuv[sf[fi]] * SS).astype(np.float64), sv[sf[fi]][:, :, 2].astype(np.float64), fw * SS, TH * SS, 0.012)
    front[fi[bad > COVER]] = False
    ff, fs = sf[front], sf[~front]
    u1 = np.unique(ff)
    m1 = np.full(len(sv), -1, np.int64)
    m1[u1] = np.arange(len(u1))
    u2 = np.unique(fs)
    m2 = np.full(len(sv), -1, np.int64)
    m2[u2] = np.arange(len(u2))
    sp, st = sv[u2], m2[fs].astype(np.uint32)
    k = 1.0
    while True:                                    # strona boczna: ta sama gęstość, a gdy się nie mieści – o kilka procent mniejsza
        atlas = xatlas.Atlas()
        atlas.add_mesh(sp, st, sn[u2])
        co = xatlas.ChartOptions()
        co.max_cost = 6.0
        po = xatlas.PackOptions()
        po.resolution = SIDE
        po.texels_per_unit = D * k
        po.padding = PAD_SIDE
        po.bilinear = True
        atlas.generate(co, po)
        if atlas.atlas_count <= 1 and atlas.width <= SIDE and atlas.height <= TH:
            break
        k *= 0.96
        if k < 0.3:
            sys.exit("strona boczna nie mieści się w teksturze")
    vmap, ind, uv = atlas[0]
    suv = uv * np.array([atlas.width, atlas.height], np.float32) + np.array([TW - SIDE, 0], np.float32)
    v3 = np.concatenate([sv[u1], sp[vmap]])
    n3 = np.concatenate([sn[u1], sn[u2][vmap]])
    uvp = np.concatenate([fuv[u1], suv]).astype(np.float64)
    tri = np.concatenate([m1[ff], ind.astype(np.int64) + len(u1)])
    return v3, n3, tri, uvp, D, float(ar[~front].sum() / ar.sum()), D * k, atlas.chart_count, len(ff)


def bake(tag, sv, sf, sn, xofs):
    """Wypiek modułu w układzie pasa; model zapisuje od lewego brzegu modułu (xofs). Zwraca liczbę trójkątów: wszystkich i na stronie frontowej."""
    v3, n3, tri, uvp, D, side, D2, charts, nfront = layout(sv, sf, sn)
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
    log(f"[{tag}] {len(tri)} trójkątów, {len(v3)} wierzchołków, front {D:.0f} px/m, bok {side * 100:.0f}% pola w {charts} wyspach po {D2:.0f} px/m, "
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
        o = w * np.clip((h - np.minimum(samp(d, q), np.maximum(q[:, 1], 0.0))) / h, 0, 1)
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
    sc, ndet = scan_sample(p, ng, fresh, key)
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
    dust = np.clip(up * (0.35 + 0.65 * dust_n) + 0.10 + 0.35 * smooth(0.9, 0.1, p[:, 1]), 0, 1) * (1.0 - smooth(0.2, 0.6, wet))
    dust_col = np.array([0.205, 0.172, 0.132], np.float32) * (0.85 + 0.3 * lum / 0.095).clip(0.8, 1.2)
    alb = alb + (dust_col - alb) * (0.42 * dust)[:, None]
    streak = smooth(-0.1, 0.25, R.vnoise(p, (0.13, 1.3, 0.13), S + 551))
    W = np.clip(wet * (0.35 + 0.65 * streak) + 0.75 * smooth(0.35, 0.0, p[:, 1]), 0, 1)
    sat = alb.mean(1, keepdims=True)
    alb = (sat + (alb - sat) * (1.0 + 0.35 * W)[:, None]) * (1.0 - 0.5 * W[:, None])
    alb = np.clip(alb, 0.01, 0.85)
    nfin = nrm(na + (A.detail * (1.0 - 0.6 * W))[:, None] * ndet)
    rough = np.clip(srou * 0.9 + 0.08, 0.35, 1.0)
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
    for k, img in maps.items():
        im8 = (np.clip(img[iy, ix], 0, 1) * 255 + 0.5).astype(np.uint8)
        kw = dict(quality=95, subsampling=0) if k.endswith("jpg") else dict(optimize=True)
        Image.fromarray(im8).save(os.path.join(A.out, f"rs_{tag}_{k}"), **kw)
    uvt = np.stack([uvp[:, 0] / TW, 1.0 - uvp[:, 1] / TH], 1)      # trimesh odwraca V przy zapisie glTF
    mesh = trimesh.Trimesh(vertices=v3 - np.array([xofs, 0, 0], np.float32), faces=tri, vertex_normals=n3, process=False,
                           visual=trimesh.visual.TextureVisuals(uv=uvt, material=trimesh.visual.material.PBRMaterial(name="rock")))   # bez obrazka zastępczego w GLB
    mesh.export(os.path.join(A.out, f"rs_{tag}.glb"))
    return len(tri), int(nfront)


os.makedirs(A.out, exist_ok=True)
cen = verts[faces].mean(1)
only = set(A.only.split(",")) if A.only else None
total = 0
for r, (ya, yb) in enumerate(ROWS):
    for c in range(COLS):
        tag = "abcd"[c] + str(r)
        if only and tag not in only:
            continue
        sel = (cen[:, 0] >= c * MOD - LAP) & (cen[:, 0] < (c + 1) * MOD + LAP) & (cen[:, 1] >= ya - (LAP if r else 0.0)) & (cen[:, 1] < yb + LAP)
        used = np.unique(faces[sel])
        remap = np.full(len(verts), -1, np.int64)
        remap[used] = np.arange(len(used))
        sv = verts[used]
        n, nf = bake(tag, sv, remap[faces[sel]], normals[used], c * MOD)
        total += n
        log(f"[{tag}] zapisano: {n} trójkątów ({nf} na stronie frontowej), x {sv[:, 0].min():.2f}…{sv[:, 0].max():.2f}, "
            f"y {sv[:, 1].min():.2f}…{sv[:, 1].max():.2f}, z {sv[:, 2].min():.2f}…{sv[:, 2].max():.2f}")
log(f"gotowe: {total} trójkątów w {A.out}")
