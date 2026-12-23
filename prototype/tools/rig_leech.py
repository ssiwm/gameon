"""Szkielet Pijawki (raport Pijawka-AAA etap 2): pełne źródło Tripo → kręgosłup z segmentów, pierścień szczęk i ogon. Blender headless:

    blender -b --factory-startup -P prototype/tools/rig_leech.py -- art_src/enemies/tripo/leech_01.glb OUT.glb [--faces=32000] [--tex=2048]
        [--segments=12] [--jaws=6] [--tail=22] [--preview=PREFIX]

Oś ciała liczona z siatki (środki przekrojów w płaszczyźnie X–Z), kości `spine_NN` równo wzdłuż osi od tyłu (pod wodą) do głowy, `jaw_N` wokół
paszczy, `tail_NN` w osobnej siatce ogona. Źródło nie ma ogona: to pierścieniowana rura jak odwłok pijawki, zamknięta na końcu, ze skórą z jednego
gładkiego kawałka atlasu (`TAIL_UV`) — zielony grzbiet na zewnątrz zwoju, żółty brzuch przy ofierze. Zęby dostają stałe wagi na cały ząb, więc się
nie wyginają. Metry gry: przód +X, tafla wody z = 0. Źródła nie zmienia.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
for d in (HERE, os.environ.get("GAMEON_TOOLS", "")):
    if d and os.path.exists(os.path.join(d, "enemy_mesh_repair.py")):
        sys.path.insert(0, d)
from enemy_mesh_repair import drop_fragments, transfer_normals, weld_seams  # noqa: E402

SCALE = 66.0 * 1.8 / 22.0 / 0.35            ## źródło ma 0,35 wysokości; w grze 66 px
TAIL_LEN = 6.8                               ## m
TAIL_R = (0.34, 0.10)                       ## m: promień u nasady i przy końcu
TAIL_UV = (0.845, 0.265, 0.905, 0.325)       ## kawałek atlasu (u, v od góry): skóra bez brodawek i fałd, u góry zielona, u dołu żółta
TAIL_SIDES = 20                              ## wierzchołków na obwodzie
TAIL_RINGS = (5, 3)                          ## pierścieni ciała na kafel skóry i przekrojów na pierścień
FLANK_S = (0.10, 0.14, 0.60, 0.64)          ## łata na boku: długość ciała (ułamki osi: brzeg, pełna … pełna, brzeg)…
FLANK_A = (142.0, 160.0)                     ## …i ° od grzbietu: pełna, brzeg na brzuchu; zaczyna się na linii `FLANK_LINE`
FLANK_LINE = ((0.31, 70.0), (0.36, 91.0))    ## (ułamek osi, °): od niej skóra płyt idzie w bok odbita — środkiem płyt, z dala od ich krawędzi
FLANK_SKEW = (1.25, 0.0008)                  ## odbicie ściśnięte i opadające jak fałdy brzucha: bez tego oko widzi symetryczną twarz
NAVEL = {1.0: (0.52, 151.0, 15.0), -1.0: (0.515, 161.0, 17.0)}      ## zielona „źrenica” na brzuchu każdego boku: (ułamek osi, °, skąd skóra — tyle ° dalej)
FLANK_SOFT = 0.05                            ## m: rozmycie kształtu, który niosą normalne wierzchołków łaty; drobniejsze fałdy idą do mapy normalnych
CHEEK = ((-0.25, 0.15), (3.85, 4.15), (0.05, 0.14))     ## płyta na policzku po stronie −Y: x i z (m: brzeg, pełna) oraz promienie, z których bierze się kolor: tu i wzorca
FLANK_PX = (1300, 0.2)                       ## próbek na długość łaty i ° na próbkę w poprzek


def arg(name, default):
    for a in sys.argv[sys.argv.index("--") + 1:]:
        if a.startswith("--" + name + "="):
            return type(default)(a.split("=", 1)[1])
    return default


def smooth01(a, b, x):
    q = np.clip((x - a) / (b - a), 0.0, 1.0)
    return q * q * (3.0 - 2.0 * q)


class Axis:
    """Oś ciała w płaszczyźnie X–Z: łamana, długość łuku i układ lokalny (styczna t, normalna n w płaszczyźnie, y w bok)."""

    def __init__(self, pts):
        self.p = pts
        d = np.linalg.norm(np.diff(pts, axis=0), axis=1)
        self.s = np.concatenate([[0.0], np.cumsum(d)])
        self.len = self.s[-1]

    def at(self, s):
        return np.stack([np.interp(s, self.s, self.p[:, k]) for k in range(3)], -1)

    def frame(self, s):
        h = self.len * 0.01
        t = self.at(np.minimum(s + h, self.len)) - self.at(np.maximum(s - h, 0.0))
        t /= np.linalg.norm(t, axis=-1, keepdims=True)
        n = np.stack([-t[..., 2], np.zeros_like(t[..., 0]), t[..., 0]], -1)       # +n: po stronie grzbietu / w górę
        return t, n

    def project(self, P, m=400):
        """(s, a wzdłuż n, b wzdłuż y) najbliższego punktu osi."""
        ss = np.linspace(0.0, self.len, m)
        C = self.at(ss)
        i = np.empty(len(P), int)
        for k in range(0, len(P), 4096):
            i[k:k + 4096] = np.argmin(((P[k:k + 4096, None, [0, 2]] - C[None][:, :, [0, 2]]) ** 2).sum(-1), axis=1)
        s = ss[i]
        t, n = self.frame(s)
        d = P - self.at(s)
        s = np.clip(s + (d * t).sum(-1), 0.0, self.len)
        return s, (d * n).sum(-1), d[:, 1]


AXIS_SEED = [(0.37, 0.075), (0.21, 0.09), (0.04, 0.14), (-0.09, 0.23), (-0.175, 0.37), (-0.155, 0.53), (-0.065, 0.66), (0.075, 0.785), (0.222, 0.875)]
                                             ## (x, z) w wysokościach modelu, z rzutu z boku: tył na dole → grzbiet → środek paszczy


def fit_axis(P):
    """Źródło stoi jak litera C otwarta ku +X. Zarys z ręki, potem każdy punkt przesuwa się na środek przekroju (połowa między skrajną skórą)."""
    H = P[:, 2].max() - P[:, 2].min()
    q = np.array([(x * H, 0.0, z * H) for x, z in AXIS_SEED])
    k = np.linspace(0, len(q) - 1, 49)
    q = np.stack([np.interp(k, np.arange(len(q)), q[:, j]) for j in range(3)], -1)
    for it in range(12):
        for _ in range(3):
            q[1:-1] = 0.25 * q[:-2] + 0.5 * q[1:-1] + 0.25 * q[2:]
        if it >= 8:
            continue
        t = np.gradient(q, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        n = np.stack([-t[:, 2], np.zeros(len(t)), t[:, 0]], -1)
        for i in range(4, len(q) - 4):
            d = P - q[i]
            w = (np.abs(d @ t[i]) < 0.03 * H) & (np.abs(d @ n[i]) < 0.32 * H)
            if w.sum() > 30:
                h = (d @ n[i])[w]
                q[i] += n[i] * 0.5 * 0.5 * (np.quantile(h, 0.03) + np.quantile(h, 0.97))
    a = Axis(q)
    s = np.linspace(0.0, a.len, 49)
    return Axis(a.at(s))


def positions(me):
    a = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", a)
    return a.reshape(-1, 3).astype(float)


def vertex_colors(body):
    """Kolor podstawowy w wierzchołkach (średnia po narożnikach): dziąsła i zęby poznajemy po kolorze."""
    me = body.data
    nt = me.materials[0].node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    img = bsdf.inputs["Base Color"].links[0].from_node.image
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    px = px.reshape(h, w, 4)[..., :3]
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2) % 1.0
    vi = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", vi)
    c = px[np.minimum((uv[:, 1] * h).astype(int), h - 1), np.minimum((uv[:, 0] * w).astype(int), w - 1)]
    out = np.zeros((len(me.vertices), 3))
    cnt = np.bincount(vi, minlength=len(out))[:, None]
    for k in range(3):
        out[:, k] = np.bincount(vi, c[:, k], minlength=len(out))
    return out / np.maximum(cnt, 1)


def mouth(P, C):
    """Środek, normalna i promień paszczy z czerwonych dziąseł."""
    red = (C[:, 0] > 0.22) & (C[:, 0] > 2.2 * C[:, 1]) & (C[:, 0] > 1.4 * C[:, 2])
    H = P[:, 2].max() - P[:, 2].min()
    red &= (P[:, 2] > P[:, 2].min() + 0.55 * H) & (P[:, 0] > np.median(P[:, 0]))
    q = P[red]
    c = np.median(q, axis=0)
    q = q[np.linalg.norm(q - c, axis=1) < 0.25 * H]
    front = q[q[:, 0] > np.quantile(q[:, 0], 0.4)]
    c = 0.5 * (np.quantile(front, 0.02, axis=0) + np.quantile(front, 0.98, axis=0))
    c[1] = np.median(front[:, 1])
    _u, _s, vt = np.linalg.svd(front - front.mean(0), full_matrices=False)
    n = vt[2] * np.sign(vt[2][0])
    n[1] = 0.0
    n /= np.linalg.norm(n)
    r = np.quantile(np.linalg.norm((front - c) - np.outer((front - c) @ n, n), axis=1), 0.95)
    return c, n, r


def image_of(mat, socket):
    n = next(x for x in mat.node_tree.nodes if x.type == "BSDF_PRINCIPLED").inputs[socket].links[0].from_node
    while n.type != "TEX_IMAGE":
        n = next(i for i in n.inputs if i.is_linked).links[0].from_node
    return n.image


def bilinear(M, y, x):
    y, x = np.clip(y, 0, M.shape[0] - 1.001), np.clip(x, 0, M.shape[1] - 1.001)
    i, j = y.astype(int), x.astype(int)
    f, g = (y - i), (x - j)
    if M.ndim == 3:
        f, g = f[:, None], g[:, None]
    return (M[i, j] * (1 - g) + M[i, j + 1] * g) * (1 - f) + (M[i + 1, j] * (1 - g) + M[i + 1, j + 1] * g) * f


def blur(M, sy, sx):
    for ax, sig in ((0, sy), (1, sx)):
        k = np.exp(-0.5 * (np.arange(-int(3 * sig), int(3 * sig) + 1) / sig) ** 2)
        k /= k.sum()
        pad = [(0, 0), (0, 0)]
        pad[ax] = (len(k) // 2, len(k) // 2)
        M = np.apply_along_axis(lambda v: np.convolve(v, k, "valid"), ax, np.pad(M, pad, mode="edge"))
    return M


def clean_flank(body):
    """Generator źródła wyrzeźbił na obu bokach, przy tafli, ludzkie postacie (tułów, ramiona, dłonie) i „źrenice” na brzuchu. Łata: skóra płyt
    grzbietu przedłużona w bok odbiciem (`FLANK_LINE`), z fałdami, kolorem i połyskiem, na gładkim podkładzie między płytami a brzuchem.
    Zmienia siatkę, normalne i atlas w pamięci — plik źródła zostaje."""
    me = body.data
    P = positions(me)
    ax = fit_axis(P)
    me.calc_loop_triangles()
    T = np.array([t.vertices[:] for t in me.loop_triangles])
    TL = np.array([t.loops[:] for t in me.loop_triangles])
    uv = np.empty(len(me.loops) * 2, np.float32)
    me.uv_layers.active.data.foreach_get("uv", uv)
    uv = uv.reshape(-1, 2).astype(float)
    imgs = [image_of(me.materials[0], k) for k in ("Base Color", "Roughness", "Normal")]
    corner = np.empty(len(me.loops) * 3, np.float32)
    me.corner_normals.foreach_get("vector", corner)
    corner = corner.reshape(-1, 3).astype(float)
    px = []
    for im in imgs:
        a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
        im.pixels.foreach_get(a)
        px.append(a.reshape(im.size[1], im.size[0], 4))
    s, u, b = ax.project(P)
    q, phi, rad = s / ax.len, np.degrees(np.arctan2(b, u)), np.hypot(u, b)
    bm = bmesh.new()                                                          # szwy UV: jeden punkt to kilka wierzchołków, czasem o włos od siebie
    bm.from_mesh(me)
    pairs = bmesh.ops.find_doubles(bm, verts=list(bm.verts), dist=1e-4 * float(np.ptp(P, axis=0).max()))["targetmap"]
    weld = np.arange(len(P))
    for v, to in pairs.items():
        weld[v.index] = to.index
    bm.free()
    _, weld = np.unique(weld, return_inverse=True)
    nw = int(weld.max()) + 1
    one = np.zeros(nw, int)
    one[weld] = np.arange(len(P))
    E = np.unique(np.sort(np.concatenate([weld[T[:, [0, 1]]], weld[T[:, [1, 2]]], weld[T[:, [2, 0]]]]), axis=1), axis=0)
    E = E[E[:, 0] != E[:, 1]]
    deg = np.maximum(np.bincount(E.ravel(), minlength=nw), 1)
    tree = BVHTree.FromPolygons([Vector(p) for p in P], T.tolist())
    ny, step = FLANK_PX
    qs = np.linspace(FLANK_S[0] - 0.05, FLANK_S[3] + 0.05, ny)
    an = np.arange(-60.0, 200.0, step)
    Q, A = np.meshgrid(qs, an, indexing="ij")
    line = np.interp(Q, [k[0] for k in FLANK_LINE], [k[1] for k in FLANK_LINE])
    mirror = smooth01(FLANK_S[0], FLANK_S[1], Q) * (1.0 - smooth01(FLANK_S[2], FLANK_S[3], Q)) * (A >= line) * (1.0 - smooth01(*FLANK_A, A))

    def row(v):
        return (np.asarray(v, float) - qs[0]) / (qs[1] - qs[0])

    def col(v):
        return (np.asarray(v, float) - an[0]) / step

    def at(M, qv, av):
        return bilinear(M, row(qv).ravel(), col(av).ravel()).reshape(np.shape(qv) + M.shape[2:])
    done = np.zeros(px[0].shape[:2], bool)
    folded = set()
    newP = P.copy()
    touched = np.zeros(nw, bool)
    N = np.zeros((nw, 3))
    for side in (1.0, -1.0):
        # skóra boku na siatce (długość ciała, kąt): promień, kolor, połysk
        O = ax.at(qs * ax.len)
        Nn = ax.frame(qs * ax.len)[1]
        R = np.zeros(Q.shape)
        tri = np.zeros(Q.shape, int)
        hit = np.zeros(Q.shape + (3,))
        for i in range(ny):
            f = np.radians(an) * side
            D = np.cos(f)[:, None] * Nn[i] + np.sin(f)[:, None] * np.array([0.0, 1.0, 0.0])
            S = (O[i] + D * 1.7).tolist()
            D = (-D).tolist()
            for j in range(len(an)):
                loc, _n, t, dist = tree.ray_cast(S[j], D[j], 1.7)
                if loc is not None:
                    R[i, j] = 1.7 - dist
                    tri[i, j] = t
                    hit[i, j] = loc
            good = np.nonzero(R[i] > 0.0)[0]                                  # promień przez szczelinę siatki: weź sąsiada
            near = good[np.clip(np.searchsorted(good, np.arange(len(an))), 0, len(good) - 1)]
            R[i], tri[i], hit[i] = R[i, near], tri[i, near], hit[i, near]
        t = tri.ravel()
        a, e, g = P[T[t, 0]], P[T[t, 1]] - P[T[t, 0]], P[T[t, 2]] - P[T[t, 0]]
        h = hit.reshape(-1, 3) - a
        ee, eg, gg, he, hg = (e * e).sum(1), (e * g).sum(1), (g * g).sum(1), (h * e).sum(1), (h * g).sum(1)
        det = np.maximum(ee * gg - eg * eg, 1e-18)
        x, y = np.clip((he * gg - hg * eg) / det, 0, 1)[:, None], np.clip((hg * ee - he * eg) / det, 0, 1)[:, None]
        w = (uv[TL[t, 0]] * (1 - x - y) + uv[TL[t, 1]] * x + uv[TL[t, 2]] * y) % 1.0
        maps = [m[np.minimum((w[:, 1] * m.shape[0]).astype(int), m.shape[0] - 1), np.minimum((w[:, 0] * m.shape[1]).astype(int), m.shape[1] - 1), :3].reshape(Q.shape + (3,)).astype(float)
                for m in px[:2]]
        # łata: odbicie płyt i brzuch bez „źrenicy”
        low = blur(R, 0.018 / (qs[1] - qs[0]), 8.0 / step)
        k = np.clip((A - line) / (FLANK_A[1] - line), 0.0, 1.0)
        qd, ad = Q + FLANK_SKEW[1] * (A - line), line - FLANK_SKEW[0] * (A - line)
        R1 = R * (1 - mirror) + (at(low, Q, line) * (1 - k) + at(low, Q, np.full(Q.shape, FLANK_A[1])) * k + at(R - low, qd, ad)) * mirror
        maps = [m * (1 - mirror[..., None]) + at(m, qd, ad) * mirror[..., None] for m in maps]
        q0, a0, off = NAVEL[side]
        spot = 1.0 - smooth01(0.6, 1.0, np.hypot((Q - q0) / 0.045, (A - a0) / 11.0))
        R1 = R1 * (1 - spot) + at(R1, Q, np.minimum(A + off, an[-1])) * spot
        maps = [m * (1 - spot[..., None]) + at(m, Q, np.minimum(A + off, an[-1])) * spot[..., None] for m in maps]
        mask = np.minimum(1.0, 3.0 * np.maximum(mirror, spot))
        # siatka: dłonie i palce mają podcięcia, więc punkty najpierw rozchodzą się równo po powierzchni
        qv, av = q[one].copy(), (phi * side)[one].copy()
        av = np.where(av < -90.0, av + 360.0, av)
        ok = (qv > qs[0]) & (qv < qs[-1]) & (av > an[0]) & (av < an[-1])
        inside = np.zeros(nw, bool)
        inside[ok] = (at(mask, qv[ok], av[ok]) > 0.0) & (np.abs(rad[one][ok] - at(low, qv[ok], av[ok])) < 0.45)
        for _ in range(1500):
            for val in (qv, av):
                m = (np.bincount(E[:, 0], val[E[:, 1]], minlength=nw) + np.bincount(E[:, 1], val[E[:, 0]], minlength=nw)) / deg
                val[inside] += 0.5 * (m - val)[inside]
        r = at(R1, qv[inside], av[inside])                                     # punkt się przesunął, więc promień bierze z nowego miejsca (poza łatą R1 = źródło)
        n = ax.frame(qv[inside] * ax.len)[1]
        f = np.radians(av[inside]) * side
        pos = np.zeros((nw, 3))
        pos[inside] = ax.at(qv[inside] * ax.len) + r[:, None] * (np.cos(f)[:, None] * n + np.sin(f)[:, None] * np.array([0.0, 1.0, 0.0]))
        k = inside[weld]
        newP[k] = pos[weld[k]]
        # normalne z powierzchni siatki (q, kąt), a nie z trójkątów: pod ręką była dziura na wylot i jej ścianki leżą teraz jedna na drugiej. Wierzchołki dostają
        # tylko łagodny kształt, a fałdy niesie mapa normalnych: po decymacji trójkąty były od nich większe i połysk łamał się na krawędziach w białe zygzaki
        f = np.radians(A) * side
        X = O[:, None] + R1[..., None] * (np.cos(f)[..., None] * Nn[:, None] + np.sin(f)[..., None] * np.array([0.0, 1.0, 0.0]))
        G = np.cross(np.gradient(X, axis=1), np.gradient(X, axis=0)) * side
        G = np.stack([blur(G[..., j], 2.0, 2.0) for j in range(3)], -1)
        if np.median(((X - O[:, None]) * G).sum(-1)) < 0.0:
            G = -G
        G = unit(G)
        soft = unit(np.stack([blur(G[..., j], FLANK_SOFT / ((qs[1] - qs[0]) * ax.len), FLANK_SOFT / (0.8 * np.radians(step))) for j in range(3)], -1))
        N[inside] = unit(at(soft, qv[inside], av[inside]))
        touched |= inside
        near = np.nonzero(inside[weld[T]].all(1))[0]
        t = weld[T[near]]
        area = side * ((qv[t[:, 1]] - qv[t[:, 0]]) * (av[t[:, 2]] - av[t[:, 0]]) - (qv[t[:, 2]] - qv[t[:, 0]]) * (av[t[:, 1]] - av[t[:, 0]]))
        bad = area * np.sign(np.median(area)) < 0.0
        folded |= {me.loop_triangles[i].polygon_index for i in near[bad]}
        print("ŁATA boku %+d: %d wierzchołków, usunięte %d z %d trójkątów (odwrócone)" % (side, int(inside.sum()), int(bad.sum()), len(t)))
        # atlas: każdy teksel przesuniętych trójkątów bierze skórę z siatki powyżej (dawna, rozciągnięta z nimi, dawała smugi jak futro),
        # a mapa normalnych różnicę między fałdami `G` i łagodnymi normalnymi wierzchołków
        for t in np.nonzero(inside[weld[T]].any(1))[0]:
            v = weld[T[t]]
            if np.ptp(av[v]) > 60.0:
                continue
            x, y, gx, gy = texels(uv[TL[t]], done.shape, 0.02)
            if len(gx) == 0:
                continue
            tq = qv[v[0]] * (1 - x - y) + qv[v[1]] * x + qv[v[2]] * y
            ta = av[v[0]] * (1 - x - y) + av[v[1]] * x + av[v[2]] * y
            tw = (at(mask, tq, ta) * np.clip(inside[v[0]] * (1 - x - y) + inside[v[1]] * x + inside[v[2]] * y, 0, 1))[:, None]
            for i in range(2):
                px[i][gy, gx, :3] = at(maps[i], tq, ta)
            c = corner[TL[t]]
            src = tangent(P[T[t]], uv[TL[t]], c, x, y)                    # źródło: mapa normalnych w dawnej pozycji trójkąta → kierunek
            new = tangent(newP[T[t]], uv[TL[t]], np.where(inside[v][:, None], N[v], c), x, y)
            if src is None or new is None:
                continue
            m = px[2][gy, gx, :3] * 2.0 - 1.0
            want = unit((src * m[:, None, :]).sum(-1) * (1 - tw) + unit(at(G, tq, ta)) * tw)
            m = np.einsum("ijk,ij->ik", new, want)
            m[:, 2] = np.maximum(m[:, 2], 0.15)
            px[2][gy, gx, :3] = unit(m) * 0.5 + 0.5
            done[gy, gx] = True
    old = corner
    me.vertices.foreach_set("co", newP.astype(np.float32).ravel())
    # po dziurze zostaje fałda: trzy warstwy w jednym miejscu, środkowa tyłem na wierzch. Bez niej dwie zewnętrzne są tą samą skórą, a zgięcie jej nie rozciąga
    old = old[[i for f in me.polygons if f.index not in folded for i in f.loop_indices]]
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in folded], context="FACES_ONLY")
    bm.to_mesh(me)
    bm.free()
    me.update()
    N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)
    vi = np.empty(len(me.loops), np.int32)
    me.loops.foreach_get("vertex_index", vi)
    me.normals_split_custom_set(np.where(touched[weld[vi]][:, None], N[weld[vi]], old).tolist())
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.delete(bm, geom=[e for e in bm.edges if not e.link_faces], context="EDGES")
    bm.to_mesh(me)
    bm.free()
    me.update()
    match_cheek(P, T, TL, uv, px[0])
    # tło atlasu bierze kolor najbliższej skóry: po decymacji trójkąty wychodzą poza wyspy (ciemne kliny na boku), a mipmapy zaciągają tło
    used = done.copy()
    skip = 0
    for t in TL:
        _x, _y, gx, gy = texels(uv[t], done.shape, 0.0)
        used[gy, gx] = True
        skip += len(gx) == 0
    near = nearest(used)
    print("ATLAS: tło %.0f%%, trójkąty bez teksela %d" % (100.0 * (1.0 - used.mean()), skip))
    for im, m in zip(imgs, px):
        m[..., :3] = m[near[0], near[1], :3]
        im.pixels.foreach_set(m.ravel())
        im.update()


def match_cheek(P, T, TL, uv, col):
    """Na jednym policzku źródło ma żółtą płytę z dwiema ciemnymi brodawkami i zieloną łatą: z daleka to pysk z oczami i nosem. Płyta dostaje kolor
    tej samej płyty z drugiego policzka (stosunek median, więc żyłki i faktura zostają, a brodawki i łata zlewają się z płytą); rzeźba się nie zmienia."""
    H, L = col.shape[:2]
    vc = np.zeros((len(P), 3))
    w = uv[TL.ravel()] % 1.0
    vc[T.ravel()] = col[np.minimum((w[:, 1] * H).astype(int), H - 1), np.minimum((w[:, 0] * L).astype(int), L - 1), :3]
    n = np.zeros_like(P)
    f = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    for k in range(3):
        np.add.at(n, T[:, k], f)
    n = unit(n)
    (x0, x1), (z0, z1), (own, ref) = CHEEK
    side = smooth01(0.1, 0.4, np.abs(n[:, 1])) * smooth01(x0, x1, P[:, 0]) * smooth01(z0, z1, P[:, 2]) * (P[:, 1] * n[:, 1] > 0.0)
    c, _m, r = mouth(P, vc)
    wet = np.nonzero((np.linalg.norm(P - c, axis=1) < 1.3 * r) & ((vc[:, 0] > 1.6 * vc[:, 1]) | (vc.mean(1) > 0.5)))[0]      # dziąsła i zęby zostają
    for i in np.nonzero(side > 0.0)[0]:
        side[i] *= smooth01(0.03, 0.09, np.linalg.norm(P[wet] - P[i], axis=1).min())
    skin = side > 0.0
    here, there = np.nonzero(skin & (P[:, 1] < 0.0))[0], np.nonzero(skin & (P[:, 1] > 0.0))[0]
    gain = np.ones((len(P), 3))
    for i in here:
        a = vc[here[np.linalg.norm(P[here] - P[i], axis=1) < own]]
        d = np.linalg.norm(P[there] - P[i] * [1.0, -1.0, 1.0], axis=1)
        b = vc[there[d < max(ref, d.min() * 1.2)]]
        gain[i] = 1.0 + (np.clip(np.median(b, axis=0) / np.maximum(np.median(a, axis=0), 0.02), 0.2, 3.0) - 1.0) * side[i]
    done = np.zeros((H, L), bool)
    for t in np.nonzero((np.abs(gain[T] - 1.0) > 0.004).any((1, 2)))[0]:
        x, y, gx, gy = texels(uv[TL[t]], (H, L), 0.02)
        new = ~done[gy, gx]                                                   # wspólny brzeg trójkątów: raz
        x, y, gx, gy = x[new], y[new], gx[new], gy[new]
        g = gain[T[t]]
        col[gy, gx, :3] = np.clip(col[gy, gx, :3] * (g[0] * (1 - x - y)[:, None] + g[1] * x[:, None] + g[2] * y[:, None]), 0.0, 1.0)
        done[gy, gx] = True
    print("POLICZEK: %d wierzchołków, kolor × %s" % (len(here), np.median(gain[here], axis=0).round(2)))


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def tangent(p, c, n, x, y):
    """Układ mapy normalnych (kolumny: +U, +V, normalna z wierzchołków) w tekselach trójkąta; None, gdy UV jest zapadnięte."""
    e, g, a, b = p[1] - p[0], p[2] - p[0], c[1] - c[0], c[2] - c[0]
    det = a[0] * b[1] - a[1] * b[0]
    if abs(det) < 1e-12:
        return None
    u, v = (e * b[1] - g * a[1]) / det, (g * a[0] - e * b[0]) / det
    nn = unit(n[0] * (1 - x - y)[:, None] + n[1] * x[:, None] + n[2] * y[:, None])
    t = unit(u - nn * (nn @ u)[:, None])
    s = np.cross(nn, t)
    return np.stack([t, s * np.sign(s @ v)[:, None], nn], -1)


def nearest(used):
    """Dla każdego teksela wiersz i kolumna najbliższego zajętego (skoki o połowę: jump flooding)."""
    H, L = used.shape
    gy, gx = np.meshgrid(np.arange(H), np.arange(L), indexing="ij")
    by, bx = np.where(used, gy, -9 * H), np.where(used, gx, -9 * L)
    best = (by - gy) ** 2 + (bx - gx) ** 2
    step = max(H, L) // 2
    while step:
        for d in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            ny, nx = np.roll(by, (d[0] * step, d[1] * step), (0, 1)), np.roll(bx, (d[0] * step, d[1] * step), (0, 1))
            far = (ny - gy) ** 2 + (nx - gx) ** 2
            k = far < best
            by[k], bx[k], best[k] = ny[k], nx[k], far[k]
        step //= 2
    return by, bx


def texels(c, shape, pad):
    """Teksele trójkąta `c` (UV): współrzędne barycentryczne x, y i miejsca w atlasie."""
    H, L = shape
    c = c % 1.0 * [L, H]
    lo, hi = np.floor(c.min(0)).astype(int) - 1, np.ceil(c.max(0)).astype(int) + 1
    e, g = c[1] - c[0], c[2] - c[0]
    det = e[0] * g[1] - e[1] * g[0]
    if abs(det) < 1e-9 or (hi - lo).max() > 600:                                 # wyspa zawinięta przez krawędź atlasu
        return np.empty(0), np.empty(0), np.empty(0, int), np.empty(0, int)
    gx, gy = np.meshgrid(np.arange(max(lo[0], 0), min(hi[0], L)), np.arange(max(lo[1], 0), min(hi[1], H)))
    hx, hy = gx + 0.5 - c[0][0], gy + 0.5 - c[0][1]
    x, y = (hx * g[1] - hy * g[0]) / det, (hy * e[0] - hx * e[1]) / det
    ok = (x >= -pad) & (y >= -pad) & (x + y <= 1.0 + pad)
    return x[ok], y[ok], gx[ok], gy[ok]


def decimate(o, budget):
    bpy.context.view_layer.objects.active = o
    m = o.modifiers.new("dec", "DECIMATE")
    o.data.calc_loop_triangles()
    m.ratio = min(1.0, budget / max(len(o.data.loop_triangles), 1))
    bpy.ops.object.modifier_apply(modifier=m.name)


def set_groups(o, names, W):
    for n in names:
        if n not in o.vertex_groups:
            o.vertex_groups.new(name=n)
    top = np.argsort(-W, axis=1)[:, :4]
    for v in range(len(W)):
        t = [(j, W[v, j]) for j in top[v] if W[v, j] > 0.004]
        k = sum(w for _j, w in t)
        for j, w in t:
            o.vertex_groups[names[j]].add([v], w / k, "REPLACE")


def chain_weights(s, joints, end):
    """Dwie sąsiednie kości na wierzchołek; przejście płynne od środka do środka kości."""
    c = 0.5 * (np.array(joints) + np.array(list(joints[1:]) + [end]))
    W = np.zeros((len(s), len(joints)))
    i = np.clip(np.searchsorted(c, s) - 1, 0, len(c) - 2)
    f = smooth01(0.0, 1.0, (s - c[i]) / (c[i + 1] - c[i]))
    r = np.arange(len(s))
    W[r, i] = 1.0 - f
    W[r, i + 1] = f
    return W


def build_tail(mat):
    """Ogon w spoczynku: prosta rura wzdłuż −X, +Z na zewnątrz zwoju. Kafel skóry ma długość połowy obwodu, co drugi jest odbity (bez szwów),
    a rowki między pierścieniami wypadają zawsze w tych samych miejscach kafla."""
    def radius(x):
        q = np.clip(x / TAIL_LEN, 0.0, 1.0)
        tip = np.sqrt(np.clip(1.0 - np.clip((x - (TAIL_LEN - 0.16)) / 0.16, 0.0, 1.0) ** 2, 0.0, 1.0))      # zaokrąglony koniec
        return (TAIL_R[0] + (TAIL_R[1] - TAIL_R[0]) * q ** 0.85) * tip

    fine = np.linspace(0.0, TAIL_LEN, 4000)
    base = np.maximum(TAIL_R[0] + (TAIL_R[1] - TAIL_R[0]) * (fine / TAIL_LEN) ** 0.85, 1e-3)
    tiles = np.concatenate([[0.0], np.cumsum(np.diff(fine) / (math.pi * 0.5 * (base[1:] + base[:-1])))])
    per = TAIL_RINGS[0] * TAIL_RINGS[1]
    phase = np.arange(int(math.floor(tiles[-1] * per)) + 1) / per
    x = np.interp(phase, tiles, fine)
    x[-1] = TAIL_LEN - 0.012
    k = (np.arange(len(x)) % TAIL_RINGS[1]) / TAIL_RINGS[1]
    r = radius(x) * np.where(k == 0.0, 0.90, 1.0 + 0.045 * np.sin(math.pi * k))
    ang = 2.0 * math.pi * np.arange(TAIL_SIDES + 1) / TAIL_SIDES                 # 0 — grzbiet; ostatni wierzchołek domyka szew UV
    verts, uvs, faces = [], [], []
    u0, v0, u1, v1 = TAIL_UV
    for i, (xi, ri) in enumerate(zip(x, r)):
        t = phase[i] % 2.0
        t = 2.0 - t if t > 1.0 else t
        for a in ang:
            flat = 1.0 - 0.10 * max(-math.cos(a), 0.0)                           # brzuch lekko spłaszczony
            verts.append((-xi, ri * math.sin(a), ri * math.cos(a) * flat))
            w = 1.0 - abs(1.0 - a / math.pi)                                     # 0 grzbiet, 1 brzuch
            uvs.append((u0 + (u1 - u0) * t, 1.0 - (v0 + (v1 - v0) * w)))
    row = TAIL_SIDES + 1
    for i in range(len(x) - 1):
        for j in range(TAIL_SIDES):
            q = i * row + j
            faces.append((q, q + row, q + row + 1, q + 1))
    verts.append((-TAIL_LEN, 0.0, 0.0))
    uvs.append((0.5 * (u0 + u1), 1.0 - 0.5 * (v0 + v1)))
    for j in range(TAIL_SIDES):
        faces.append(((len(x) - 1) * row + j, len(verts) - 1, (len(x) - 1) * row + j + 1))
    me = bpy.data.meshes.new("tail")
    me.from_pydata(verts, [], faces)
    me.materials.append(mat)
    layer = me.uv_layers.new(name="UVMap")
    for lp in me.loops:
        layer.data[lp.index].uv = uvs[lp.vertex_index]
    me.update()
    nq = np.zeros(len(me.polygons) * 3, np.float32)
    cq = np.zeros(len(me.polygons) * 3, np.float32)
    me.polygons.foreach_get("normal", nq)
    me.polygons.foreach_get("center", cq)
    if float((nq.reshape(-1, 3)[:, 1:] * cq.reshape(-1, 3)[:, 1:]).sum()) < 0.0:
        me.flip_normals()
    for p in me.polygons:
        p.use_smooth = True
    # szew UV na grzbiecie: te same normalne po obu stronach
    n = np.zeros(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("normal", n)
    n = n.reshape(-1, 3)
    first = np.arange(len(x)) * row
    both = n[first] + n[first + TAIL_SIDES]
    n[first] = n[first + TAIL_SIDES] = both / np.linalg.norm(both, axis=1, keepdims=True)
    me.normals_split_custom_set_from_vertices(n.tolist())
    me.calc_loop_triangles()
    o = bpy.data.objects.new("tail", me)
    bpy.context.scene.collection.objects.link(o)
    print("OGON %d trójkątów, %d pierścieni, %.1f kafla skóry" % (len(me.loop_triangles), len(x) // TAIL_RINGS[1], tiles[-1]))
    return o


def tooth_clusters(me, mask):
    par = np.arange(len(mask))

    def f(i):
        while par[i] != i:
            par[i] = par[par[i]]
            i = par[i]
        return i
    for e in me.edges:
        a, b = e.vertices
        if mask[a] and mask[b]:
            par[f(a)] = f(b)
    out = {}
    for i in np.nonzero(mask)[0]:
        out.setdefault(f(i), []).append(i)
    return [v for v in out.values() if len(v) >= 3]


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src, dst = argv[0], argv[1]
    faces, tex, nseg, njaw, ntail = arg("faces", 32000), arg("tex", 2048), arg("segments", 12), arg("jaws", 6), arg("tail", 22)
    preview = arg("preview", "")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    body = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    mw = body.matrix_world.copy()
    body.parent = None
    body.matrix_world = mw
    for o in list(bpy.data.objects):
        if o is not body:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    P = positions(body.data)
    zmin = P[:, 2].min()
    body.data.transform(__import__("mathutils").Matrix.Diagonal((SCALE, SCALE, SCALE, 1.0)) @ __import__("mathutils").Matrix.Translation((0, 0, -zmin)))
    drop_fragments(body)
    if arg("flank", 1):
        clean_flank(body)
    source = body.copy()
    source.data = body.data.copy()
    bpy.context.scene.collection.objects.link(source)
    weld_seams(body)

    P = positions(body.data)
    ax = fit_axis(P)
    c, n, r = mouth(P, vertex_colors(body))
    print("AXIS len %.2f  start %s  koniec %s" % (ax.len, ax.p[0].round(2), ax.p[-1].round(2)))
    print("MOUTH", c.round(3), n.round(3), "r %.3f" % r)
    s, u, b = ax.project(P)
    rad = np.array([np.quantile(np.hypot(u, b)[np.abs(s - k) < ax.len / 40], 0.7) for k in np.linspace(0, ax.len, 25)])
    print("PROMIEŃ", rad.round(2))

    tail = build_tail(body.data.materials[0]) if ntail else None
    body.data.calc_loop_triangles()
    decimate(body, faces - (len(tail.data.loop_triangles) if tail is not None else 0))
    body.data.validate()
    transfer_normals(body, source)
    bpy.data.objects.remove(source, do_unlink=True)
    body.name = body.data.name = "body"
    P = positions(body.data)
    C = vertex_colors(body)
    s, u, b = ax.project(P)

    # szkielet
    arm = bpy.data.objects.new("rig", bpy.data.armatures.new("rig"))
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    root = eb.new("root")
    root.head, root.tail = (0, 0, 0), (0, 0, 0.3)
    s_mouth = float(ax.project(c[None])[0][0])
    joints = np.linspace(0.02 * ax.len, s_mouth - 1.15 * r, nseg)          # ostatnia kość = głowa z całą paszczą
    ends = list(joints[1:]) + [min(s_mouth, ax.len)]
    prev = root
    names = []
    for i, (a, e) in enumerate(zip(joints, ends)):
        q = eb.new("spine_%02d" % i)
        q.head, q.tail = Vector(ax.at(np.array(a))), Vector(ax.at(np.array(e)))
        q.align_roll(Vector((0, 1, 0)))                                      # lokalne Z = bok ciała
        q.parent = prev
        prev = q
        names.append(q.name)
    head = prev
    up = np.cross(n, [0.0, 1.0, 0.0])
    up *= np.sign(up[2])
    for j in range(njaw):
        t = 2 * math.pi * (j + 0.5) / njaw
        d = math.cos(t) * up + math.sin(t) * np.array([0.0, 1.0, 0.0])
        q = eb.new("jaw_%d" % j)
        q.head = Vector(c + d * r * 1.10 - n * r * 0.80)
        q.tail = Vector(c + d * r * 1.10 + n * r * 0.10)
        q.align_roll(Vector(d))                                             # lokalne Z = na zewnątrz
        q.parent = head
        names.append(q.name)
    tnames = []
    prev = root
    for i in range(ntail):
        q = eb.new("tail_%02d" % i)
        q.head, q.tail = (-TAIL_LEN * i / ntail, 0, 0), (-TAIL_LEN * (i + 1) / ntail, 0, 0)
        q.align_roll(Vector((0, 1, 0)))
        q.parent = prev
        prev = q
        tnames.append(q.name)
    bpy.ops.object.mode_set(mode="OBJECT")

    # wagi ciała
    W = np.zeros((len(P), len(names)))
    W[:, :nseg] = chain_weights(s, list(joints), ends[-1])
    dn = (P - c) @ n
    rv = (P - c) - np.outer(dn, n)
    rr = np.linalg.norm(rv, axis=1)
    H = 66.0 * 1.8 / 22.0
    m = smooth01(-0.75 * r, -0.15 * r, dn) * (rr < 2.2 * r) * (P[:, 2] > 0.45 * H)
    th = (np.arctan2(rv[:, 1], rv @ up) / (2 * math.pi) * njaw - 0.5) % njaw
    j0 = np.floor(th).astype(int) % njaw
    f = smooth01(0.15, 0.85, th - np.floor(th))
    row = np.arange(len(P))
    W *= (1.0 - m)[:, None]
    W[row, nseg + j0] += m * (1.0 - f)
    W[row, nseg + (j0 + 1) % njaw] += m * f
    lum = C.mean(1)
    teeth = (lum > 0.30) & (C.max(1) - C.min(1) < 0.45 * C.max(1)) & (np.abs(dn) < 1.0 * r) & (rr < 1.05 * r) & (P[:, 2] > 0.45 * H)
    cl = tooth_clusters(body.data, teeth)
    for t in cl:
        W[t] = W[t].mean(0)
    print("ZĘBY", len(cl), "wierzchołków", int(teeth.sum()))
    set_groups(body, names, W)
    mod = body.modifiers.new("arm", "ARMATURE")
    mod.object = arm
    body.parent = arm
    if tail is not None:
        Q = positions(tail.data)
        st = -Q[:, 0]
        jt = np.array([TAIL_LEN * i / ntail for i in range(ntail)])
        set_groups(tail, tnames, chain_weights(st, list(jt), TAIL_LEN))
        mod = tail.modifiers.new("arm", "ARMATURE")
        mod.object = arm
        tail.parent = arm

    mat = body.data.materials[0]
    next(x for x in mat.node_tree.nodes if x.type == "BSDF_PRINCIPLED").inputs["Metallic"].default_value = 0.0
    orm = image_of(mat, "Roughness")                                         # kolor i normalne zostają w pełnej rozdzielczości: zmniejsza je skóra z `enemy_skin.py`
    if orm.size[0] > tex:
        orm.scale(tex, tex)
    for o in (body, tail):
        if o is not None:
            o.data.calc_loop_triangles()
            print("FACES", o.name, len(o.data.loop_triangles), "wierzchołki", len(o.data.vertices), "maks. wag", max(len(v.groups) for v in o.data.vertices))
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=97, export_animations=False, export_apply=False)
    print("OK", dst, "%.2f MB" % (os.path.getsize(dst) / 1e6))
    if preview:
        bpy.ops.wm.save_as_mainfile(filepath=preview + ".blend")


main()
