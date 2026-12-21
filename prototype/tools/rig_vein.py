"""Przebudowa i szkieletowanie Żyły (bossa misji 1.3 „Gniazdo”) z pełnego źródła Tripo (`vein_01.glb`).

Uruchomienie (z korzenia repo, Blender 5.2 headless):
    blender -b --factory-startup -P prototype/tools/rig_vein.py -- [--faces=32000] [--tex=2048] [--layout=1|2] [--normal-webp] [--out=SCIEZKA] [--preview=PREFIKS]

Co robi (raport reports/zyla-aaa-2026-12-21/Zyla-AAA.md, Etap 2):
1. Wczytuje oryginalne źródło `art_src/enemies/tripo/vein_01.glb` (56 344 tris, 4K PBR — nigdy go nie nadpisuje),
   obraca przodem do kamery (`ROT_Z = -90°`, w Blenderze przód = `-Y`, w Godocie `+Z`), scala szwy UV (`weld_seams`),
   wyśrodkowuje (X, Y) i stawia na podłodze (`Z = 0`).
2. Usuwa płaską, prostokątną płytę błotną z podstawy (~12 tys. ścian), oczyszcza strzępy krawędzi, zachowuje jedną
   spójną bryłę i zamyka spody macek lokalnymi łatami bez rozpinania mostków między sąsiednimi mackami.
3. Dopasowuje tylne końcówki macek i łokcie do twardych granic hali 1.3 (G1):
   - przy `fit = ["height", 58.0]` (`4,745 m`, bez `SPRITE_DROP`) cała siatka w obrocie `±35°` mieści się przed tylną
     ścianą blachy (`Godot Z >= -2,02 m` wobec ściany `-2,10 m`),
   - wysokość zostaje pod pomostem `r22` (`61,18 px`), a pas `r24` (`23..42 px`) ma opanowaną szerokość.
4. Opcjonalnie (`--layout=2`) rzeźbi z dolnej części pancerza mięsisty, żebrowany ogon-bicz z zakrzywionymi kolcami
   chitynowymi, zawinięty przed tylną ścianą hali (`Z >= -2,02 m` przy `±35°`) z ciągłym mapowaniem UV z najlepszych
   kafelków mięsa i chityny oryginalnego 4K atlasu (0 nowych materiałów, 0 nowych tekstur).
5. Upraszcza siatkę korpusu do budżetu `--faces` i przenosi gładkie normalne narożników z pełnej siatki przed
   decymacją (`transfer_normals`, 0 rozjazdów na szwach UV).
6. Buduje czysty szkielet `Skeleton3D` (Układ 1: 31 kości; Układ 2: 36 kości z 5-kostnym ogonem `Tail_0..4`), liczy
   geodezyjne wagi po powierzchni siatki (Dijkstra z separacją żuchwy `Jaw` od górnych kłów `Head`, ramion, 6 macek
   i ogona), wygładza, ogranicza do 4 wag/wierzchołek, normalizuje i mierzy rozciągnięcie krawędzi w skrajnej pozie.
7. Skaluje tekstury do `--tex` px, eksportuje GLB (`export_apply=False`, bez klipów).

Po wygenerowaniu uruchom obowiązkowy pipeline:
    python prototype/tools/bake_enemy_ao.py --only=vein --force
    godot_console --headless --path prototype --import
    python prototype/tools/tex_vram.py
    godot_console --headless --path prototype --import
    python prototype/tools/tex_vram.py --check
"""
import heapq
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
DEFAULT_SRC = os.path.join(ROOT, "art_src", "enemies", "tripo", "vein_01.glb")
DEFAULT_OUT = os.path.join(ROOT, "prototype", "art", "enemy3d", "vein.glb")

PX = 1.8 / 22.0             # metrów na piksel świata gry (`enemy3d.gd` / `Level3D.PX`)
FIT_H_PX = 58.0             # docelowa wysokość w grze [px] bez SPRITE_DROP (spód r22 = 61,18 px)
GAME_H_M = FIT_H_PX * PX    # 4,7455 m
ENEMY_Z_M = 0.30            # płaszczyzna aktora w hali (`view3d.gd` ENEMY_Z)
WALL_Z_M = -2.10            # lico tylnej ściany hali (`building3d.gd`)
WALL_MARGIN_M = 0.08        # min. zapas przed ścianą w maksymalnym obrocie ±35° → Z >= -2,02 m
MAX_YAW_DEG = 35.0          # maks. obrót `VEIN_FACE_YAW` w `enemy3d.gd`


def _arg(argv, name, default=None):
    pref = name + "="
    for a in argv:
        if a.startswith(pref):
            return a.split("=", 1)[1]
    return default


def _sample_vertex_colors(mesh, image):
    """Próbkuje średni kolor RGB z tekstury albedo dla każdego wierzchołka (po UV pętli)."""
    w, h = image.size
    px = np.array(image.pixels[:], dtype=np.float32).reshape((h, w, 4))
    uv_layer = mesh.uv_layers.active.data
    n = len(mesh.vertices)
    col = np.zeros((n, 3), dtype=np.float32)
    cnt = np.zeros(n, dtype=np.int32)
    for poly in mesh.polygons:
        for li in poly.loop_indices:
            vi = mesh.loops[li].vertex_index
            u, v = uv_layer[li].uv
            ix = min(max(int(u * w) % w, 0), w - 1)
            iy = min(max(int(v * h) % h, 0), h - 1)
            col[vi] += px[iy, ix, :3]
            cnt[vi] += 1
    col /= np.maximum(cnt[:, None], 1)
    return col, px


def _find_uv_rect(px, mode):
    """Skanuje 4K teksturę albedo po siatce okien (64×64 na obrazie zmniejszonym 8×) i zwraca (u0, v0, u1, v1)
    najczystszego prostokąta o bogatej fakturze (mięso z żyłami albo chityna pancerza, bez czarnych luk tła)."""
    # Zmniejsz obraz przez krok 8 (4096 -> 512) dla błyskawicznego skanu
    sub = px[::8, ::8, :3]
    sh, sw, _ = sub.shape
    rg = sub[:, :, 0] - sub[:, :, 1]
    val = sub.max(axis=2)
    # Okno 22×22 na 512×512 = 176×176 px w 4K (wystarczająco duże na fakturę żył, a mieści się wewnątrz dużej wyspy UV!)
    win = 22
    step = 4
    best_score = -1e9
    best_rect = (0.45, 0.45, 0.50, 0.50)

    for y0 in range(4, sh - win - 4, step):
        for x0 in range(4, sw - win - 4, step):
            p_rg = rg[y0:y0 + win, x0:x0 + win]
            p_val = val[y0:y0 + win, x0:x0 + win]
            p_r = sub[y0:y0 + win, x0:x0 + win, 0]
            # Odrzuć okna z czarnym tłem / szczelinami między wyspami UV
            if p_val.min() < 0.055:
                continue
            if mode == "flesh":
                # Ciemnoczerwone żywe mięso (bez jasnych zębów i bez ciemnego błota)
                if p_rg.min() < 0.05 or p_val.max() > 0.65:
                    continue
                # Premiuj bogaty kontrast włókien (std) i soczystą czerwień zbliżoną do macek (R ~ 0,24..0,36)
                score = float(p_rg.mean()) * 2.5 + float(p_r.std()) * 4.0 - abs(float(p_r.mean()) - 0.28) * 2.0
            elif mode == "chitin":
                # Szarobrązowa chityna pancerza (niskie rg, umiarkowana jasność, wyraźna tekstura)
                if p_rg.max() > 0.08 or p_val.max() > 0.48 or p_val.mean() < 0.14:
                    continue
                score = float(p_val.std()) * 4.0 - float(np.abs(p_rg).mean()) * 2.0 - abs(float(p_val.mean()) - 0.24) * 1.5
            else:
                # Ciemne mięso do spodów macek
                if p_rg.min() < 0.02 or p_val.max() > 0.28:
                    continue
                score = -abs(float(p_val.mean()) - 0.14) + float(p_rg.mean())
            if score > best_score:
                best_score = score
                best_rect = (x0 / sw, y0 / sh, (x0 + win) / sw, (y0 + win) / sh)

    print(f"[RIG-VEIN] UV patch '{mode}': rect=({best_rect[0]:.3f},{best_rect[1]:.3f})..({best_rect[2]:.3f},{best_rect[3]:.3f}) score={best_score:.3f}")
    return best_rect


def _remove_mud_and_cap(body, v_col, dark_uv):
    """Usuwa płaską prostokątną płytę błotną z podstawy `vein_01.glb` i uszczelnia spody macek
    wyłącznie krótkimi trójkątami (bez rozpinania mostków w powietrzu między sąsiednimi mackami)."""
    pts = np.array([v.co[:] for v in body.data.vertices])
    vn = np.array([v.normal[:] for v in body.data.vertices])
    rg = v_col[:, 0] - v_col[:, 1]
    val = v_col.max(axis=1)
    r_xy = np.sqrt(pts[:, 0] ** 2 + pts[:, 1] ** 2)
    in_core_steep = (r_xy < 0.42) & (np.abs(vn[:, 2]) < 0.55) & (pts[:, 2] > 0.025)

    # Płyta błota + pojedyncze ciemne resztki błota na zewnętrznych końcach (r_xy > 0,52, z < 0,095, ciemne bez czerwieni)
    is_mud = (
        (pts[:, 2] < 0.016)
        | ((pts[:, 2] < 0.045) & (vn[:, 2] < -0.45))
        | ((pts[:, 2] < 0.058) & (~in_core_steep) & ((rg < 0.065) | (val < 0.145)))
        | ((r_xy > 0.52) & (pts[:, 2] < 0.095) & (rg < 0.075) & (val < 0.165))
    )

    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()

    mud_v = set(int(i) for i in np.where(is_mud)[0])
    for _ in range(3):
        add = set()
        for vi in mud_v:
            v = bm.verts[vi]
            for e in v.link_edges:
                ov = e.other_vert(v).index
                if ov not in mud_v and pts[ov, 2] < 0.054 and vn[ov, 2] > 0.50 and rg[ov] < 0.088 and not in_core_steep[ov]:
                    add.add(ov)
        mud_v |= add

    mud_faces = [f for f in bm.faces if sum(1 for v in f.verts if v.index in mud_v) >= 2]
    bmesh.ops.delete(bm, geom=mud_faces, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")

    # Usuń cienkie wiszące języki błota na samym skraju (np. samotny czarny pasek przy lewej macce) i ząbki brzegowe
    for _ in range(8):
        spikes = [f for f in bm.faces if any(len(v.link_faces) == 1 for v in f.verts)]
        pinch_v = [v for v in bm.verts if sum(1 for e in v.link_edges if e.is_boundary) > 2]
        for pv in pinch_v:
            bf = [f for f in pv.link_faces if any(e.is_boundary for e in f.edges)]
            if bf:
                spikes.append(min(bf, key=lambda f: f.calc_center_median().z))
        if not spikes:
            break
        bmesh.ops.delete(bm, geom=list(set(spikes)), context="FACES")
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")

    # Zostaw jedną największą spójną składową
    bm.verts.ensure_lookup_table()
    vis = set()
    comps = []
    for v in bm.verts:
        if v.index in vis:
            continue
        st = [v]
        c = []
        vis.add(v.index)
        while st:
            cur = st.pop()
            c.append(cur)
            for e in cur.link_edges:
                ov = e.other_vert(cur)
                if ov.index not in vis:
                    vis.add(ov.index)
                    st.append(ov)
        comps.append(c)
    comps.sort(key=len, reverse=True)
    if len(comps) > 1:
        bmesh.ops.delete(bm, geom=[v for c in comps[1:] for v in c], context="VERTS")

    # Zamknij osobno każdą grupę brzegową od spodu i USUŃ długie trójkąty-mostki (> 0,11 m),
    # które mogłyby spiąć dwie sąsiednie macki przez powietrze!
    uv_bm = bm.loops.layers.uv.active
    edge_set = {e for e in bm.edges if e.is_boundary}
    n_open_before = len(edge_set)
    groups = 0
    cap_faces = set()
    while edge_set:
        e0 = next(iter(edge_set))
        comp_e = []
        q = [e0]
        seen = {e0}
        while q:
            cur = q.pop()
            comp_e.append(cur)
            edge_set.discard(cur)
            for v in cur.verts:
                for ne in v.link_edges:
                    if ne in edge_set and ne not in seen:
                        seen.add(ne)
                        q.append(ne)
        # Rozpoznaj główną okrągłą podstawę korpusu (r_xy < 0,34): ją zamykamy czystym wachlarzem do środka!
        cverts = list({v for e in comp_e for v in e.verts})
        mean_r = sum(math.hypot(v.co.x, v.co.y) for v in cverts) / max(len(cverts), 1)
        if mean_r < 0.32 and len(comp_e) > 30:
            ctr = sum((v.co for v in cverts), Vector()) / len(cverts)
            ctr.z = min(v.co.z for v in cverts)
            vc = bm.verts.new(ctr)
            for e in comp_e:
                try:
                    nf = bm.faces.new((e.verts[0], e.verts[1], vc))
                    cap_faces.add(nf)
                    for l in nf.loops:
                        l[uv_bm].uv = dark_uv
                except ValueError:
                    pass
        else:
            res = bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=comp_e)
            for g in res.get("geom", []):
                if isinstance(g, bmesh.types.BMFace):
                    # Odrzuć trójkąty-mostki rozpięte między dwiema oddzielnymi mackami (> 0,11 m krawędzi)
                    max_el = max(e.calc_length() for e in g.edges)
                    if max_el > 0.11:
                        bm.faces.remove(g)
                    else:
                        cap_faces.add(g)
                        for l in g.loops:
                            l[uv_bm].uv = dark_uv
        groups += 1

    # Drobne zamknięte dziurki <= 12 krawędzi domknij holes_fill
    small_rem = []
    es2 = {e for e in bm.edges if e.is_boundary}
    while es2:
        e0 = next(iter(es2))
        ce = []
        q = [e0]
        seen = {e0}
        while q:
            cur = q.pop()
            ce.append(cur)
            es2.discard(cur)
            for v in cur.verts:
                for ne in v.link_edges:
                    if ne in es2 and ne not in seen:
                        seen.add(ne)
                        q.append(ne)
        if len(ce) <= 12:
            small_rem.extend(ce)
    if small_rem:
        res2 = bmesh.ops.holes_fill(bm, edges=small_rem, sides=0)
        nfs = [g for g in res2.get("geom", []) if isinstance(g, bmesh.types.BMFace)]
        ngons = [f for f in nfs if len(f.verts) > 3]
        if ngons:
            res3 = bmesh.ops.triangulate(bm, faces=ngons)
            nfs.extend(f for f in res3.get("faces", []) if isinstance(f, bmesh.types.BMFace))
        for f in nfs:
            if f.is_valid:
                for l in f.loops:
                    l[uv_bm].uv = dark_uv

    for f in bm.faces:
        f.smooth = True

    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=list(bm.edges))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))

    # Postaw dokładnie na podłodze Z = 0
    zmin = min(v.co.z for v in bm.verts)
    for v in bm.verts:
        v.co.z -= zmin
        if v.co.z < 0.005:
            v.co.z = 0.0

    open_after = sum(1 for e in bm.edges if e.is_boundary)
    non_man = sum(1 for e in bm.edges if len(e.link_faces) > 2)
    bm.normal_update()
    bm.to_mesh(body.data)
    bm.free()
    body.data.validate()
    body.data.update()
    print(f"[RIG-VEIN] Mud removed: {len(mud_faces)} faces; capped {groups} loops (open {n_open_before} -> {open_after}, non_man={non_man})")


def _fit_hall_bounds(body):
    """Miękko podwija wystające końcówki tylnych macek przed ścianę hali (`Z >= -2,02 m` przy `±35°`)
    oraz opanowuje szerokość łokci w pasie pomostu `r24` (`23..42 px`). Korpus, pancerz i twarz zostają bez zmian."""
    pts = np.array([v.co[:] for v in body.data.vertices])
    H = float(pts[:, 2].max())
    c35 = math.cos(math.radians(MAX_YAW_DEG))
    s35 = math.sin(math.radians(MAX_YAW_DEG))

    avail_back = ENEMY_Z_M - (WALL_Z_M + WALL_MARGIN_M)     # 2,32 m
    d_max = avail_back / GAME_H_M                           # ~0,4889
    d_start = 0.405
    d_span = d_max - d_start

    x_r24_start = 0.375
    x_r24_max = 0.404
    x_r24_span = x_r24_max - x_r24_start

    moved_wall = 0
    moved_r24 = 0
    for v in body.data.vertices:
        x, y, z = v.co.x, v.co.y, v.co.z
        zh = z / H

        if 0.36 < zh < 0.74:
            wy = min((zh - 0.36) / 0.06, (0.74 - zh) / 0.06, 1.0)
            ax = abs(x) / H
            if ax > x_r24_start:
                ax_new = x_r24_start + x_r24_span * math.tanh((ax - x_r24_start) / x_r24_span)
                x = math.copysign((ax + (ax_new - ax) * wy) * H, x)
                moved_r24 += 1

        d = (y * c35 + abs(x) * s35) / H
        if d > d_start:
            d_new = d_start + d_span * math.tanh((d - d_start) / d_span)
            delta_d = (d - d_new) * H
            sx = 1.0 if x >= 0.0 else -1.0
            denom = c35 * c35 + 0.45 * s35 * s35
            step = delta_d / denom
            y -= step * c35
            x -= step * 0.45 * sx * s35
            moved_wall += 1

        v.co.x, v.co.y, v.co.z = x, y, z

    body.data.update()
    pts2 = np.array([v.co[:] for v in body.data.vertices])
    H2 = float(pts2[:, 2].max())
    scale_g = GAME_H_M / H2
    worst = {}
    for deg in (-35, 0, 35):
        th = math.radians(deg)
        yr = pts2[:, 1] * math.cos(th) + pts2[:, 0] * math.sin(th)
        worst[deg] = ENEMY_Z_M - float(yr.max()) * scale_g
    print(f"[RIG-VEIN] Hall fit: adjusted wall={moved_wall}, r24={moved_r24}; "
          f"Godot Z_min @ -35/0/+35deg = {worst[-35]:+.3f} / {worst[0]:+.3f} / {worst[35]:+.3f} m (wall={WALL_Z_M:+.2f} m)")
    assert min(worst.values()) >= WALL_Z_M + 0.04, f"Back wall clip detected: {worst}"
    return H2


def _tail_spline_points(H):
    """6 punktów sterujących mięsistego ogona-bicza (Układ 2) wyrastającego spod dolnego pancerza i owiniętego
    w prawo-przód ściśle przed ścianą hali (`Z >= -2,02 m` przy `±35°`)."""
    raw = [
        (0.00, +0.20, 0.22),
        (+0.22, +0.25, 0.16),
        (+0.45, +0.15, 0.12),
        (+0.59, -0.09, 0.10),
        (+0.51, -0.35, 0.08),
        (+0.31, -0.52, 0.06),
    ]
    return [Vector((p[0] * H, p[1] * H, p[2] * H)) for p in raw]


def _add_sculpted_tail(body, H, flesh_rect, chitin_rect):
    """Rzeźbi mięsisty, żebrowany ogon-bicz z chitynowymi płytkami i zakrzywionymi kolcami (Układ 2)
    z ciągłym mapowaniem UV na bogate kafelki 4K mięsa i chityny z oryginalnego atlasu `vein_01.glb`."""
    ctrl = _tail_spline_points(H)

    def catmull(p0, p1, p2, p3, t):
        t2, t3 = t * t, t * t * t
        return 0.5 * (
            (2.0 * p1)
            + (-p0 + p2) * t
            + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
            + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
        )

    ext = [ctrl[0] + (ctrl[0] - ctrl[1])] + ctrl + [ctrl[-1] + (ctrl[-1] - ctrl[-2])]
    n_rings = 56
    n_sides = 18
    centers = []
    ts = []
    n_seg = len(ctrl) - 1
    for i in range(n_rings):
        u = i / (n_rings - 1)
        s = u * n_seg
        idx = min(int(s), n_seg - 1)
        lt = s - idx
        c = catmull(ext[idx], ext[idx + 1], ext[idx + 2], ext[idx + 3], lt)
        # Subtelne organiczne falowanie krzywej w górę/dół (nie idealnie płaska rurka)
        c.z += 0.012 * H * math.sin(u * math.pi * 3.0) * (1.0 - 0.4 * u)
        centers.append(c)
        ts.append(u)

    bm = bmesh.new()
    bm.from_mesh(body.data)
    uv_bm = bm.loops.layers.uv.active
    n_old_verts = len(bm.verts)

    rings = []
    ring_frames = []
    for i, (c, u) in enumerate(zip(centers, ts)):
        if i == 0:
            tan = (centers[1] - centers[0]).normalized()
        elif i == n_rings - 1:
            tan = (centers[-1] - centers[-2]).normalized()
        else:
            tan = (centers[i + 1] - centers[i - 1]).normalized()
        up = Vector((0.0, 0.0, 1.0))
        side = tan.cross(up)
        side = Vector((1.0, 0.0, 0.0)) if side.length < 1e-4 else side.normalized()
        up_n = side.cross(tan).normalized()
        ring_frames.append((c, tan, side, up_n, u))

        # Grubość mięsistego trzonu: szeroka u nasady (0,086 H), z lekkim zwężeniem i naturalnym szpicem na końcu
        taper = (1.0 - u) ** 0.78
        base_r = H * (0.086 * taper + 0.005 * (1.0 - 0.7 * u))
        # Organiczne pierścienie mięśniowe + wzdłużne wiązki żył/ścięgien
        seg_rib = 1.0 + 0.13 * math.sin(u * math.pi * 22.0) * (1.0 - 0.35 * u)
        ring = []
        for j in range(n_sides):
            ang = 2.0 * math.pi * j / n_sides
            ca, sa = math.cos(ang), math.sin(ang)
            vein_ridge = 1.0 + 0.07 * math.sin(ang * 5.0 + u * 9.0) + 0.05 * math.cos(ang * 3.0 - u * 6.0)
            # Chitynowe płytki na grzbiecie (sa > 0,45): lekkie spłaszczone zgrubienie pancerza
            dorsal_plate = 1.16 if sa > 0.55 else (0.86 if sa < -0.3 else 1.0)
            rx = base_r * seg_rib * vein_ridge * 1.04
            rz = base_r * seg_rib * vein_ridge * dorsal_plate
            pos = c + side * (ca * rx) + up_n * (sa * rz)
            if pos.z < 0.004:
                pos.z = 0.004
            ring.append(bm.verts.new(pos))
        rings.append(ring)

    tail_faces = []
    fu0, fv0, fu1, fv1 = flesh_rect
    cu0, cv0, cu1, cv1 = chitin_rect

    # Ciągłe, kafelkowane UV w obrębie bogatego kafelka 4K (triangle-wave ping-pong dla 0 szwów tekstury!)
    def tri_wave(val):
        p = val % 2.0
        return p if p <= 1.0 else 2.0 - p

    for i in range(n_rings - 1):
        r0, r1 = rings[i], rings[i + 1]
        u0 = ts[i] * 7.0
        u1 = ts[i + 1] * 7.0
        for j in range(n_sides):
            jn = (j + 1) % n_sides
            ang_mid = 2.0 * math.pi * (j + 0.5) / n_sides
            is_dorsal = math.sin(ang_mid) > 0.50
            ru0, rv0, ru1, rv1 = (cu0, cv0, cu1, cv1) if is_dorsal else (fu0, fv0, fu1, fv1)

            va0 = tri_wave(j / float(n_sides) * 2.0)
            va1 = tri_wave((j + 1) / float(n_sides) * 2.0)
            ua0, ua1 = tri_wave(u0), tri_wave(u1)

            uv00 = Vector((ru0 + (ru1 - ru0) * ua0, rv0 + (rv1 - rv0) * va0))
            uv10 = Vector((ru0 + (ru1 - ru0) * ua1, rv0 + (rv1 - rv0) * va0))
            uv11 = Vector((ru0 + (ru1 - ru0) * ua1, rv0 + (rv1 - rv0) * va1))
            uv01 = Vector((ru0 + (ru1 - ru0) * ua0, rv0 + (rv1 - rv0) * va1))

            f1 = bm.faces.new((r0[j], r1[j], r1[jn]))
            f2 = bm.faces.new((r0[j], r1[jn], r0[jn]))
            for l, uv in zip(f1.loops, (uv00, uv10, uv11)):
                l[uv_bm].uv = uv
            for l, uv in zip(f2.loops, (uv00, uv11, uv01)):
                l[uv_bm].uv = uv
            tail_faces.extend((f1, f2))

    # Gładko zamknięta nasada i zaostrzony biczowaty czubek (3 pierścienie stożka zamiast płaskiej pokrywki!)
    c_last, tan_last, side_last, up_last, _ = ring_frames[-1]
    prev_ring = rings[-1]
    for step_k, (dist_k, rad_k) in enumerate(((0.018, 0.0045), (0.038, 0.0020))):
        nxt_ring = []
        cc = c_last + tan_last * (dist_k * H) + up_last * (0.004 * H * (step_k + 1))
        for j in range(n_sides):
            ang = 2.0 * math.pi * j / n_sides
            p = cc + side_last * (math.cos(ang) * rad_k * H) + up_last * (math.sin(ang) * rad_k * H)
            nxt_ring.append(bm.verts.new(p))
        for j in range(n_sides):
            jn = (j + 1) % n_sides
            f1 = bm.faces.new((prev_ring[j], nxt_ring[j], nxt_ring[jn]))
            f2 = bm.faces.new((prev_ring[j], nxt_ring[jn], prev_ring[jn]))
            for f in (f1, f2):
                tail_faces.append(f)
                for l in f.loops:
                    l[uv_bm].uv = Vector(((cu0 + cu1) * 0.5, (cv0 + cv1) * 0.5))
        prev_ring = nxt_ring

    cap_root = bm.verts.new(centers[0])
    cap_tip = bm.verts.new(c_last + tan_last * (0.056 * H) + up_last * (0.012 * H))
    for j in range(n_sides):
        jn = (j + 1) % n_sides
        fr = bm.faces.new((rings[0][jn], rings[0][j], cap_root))
        ft = bm.faces.new((prev_ring[j], prev_ring[jn], cap_tip))
        for f, rect in ((fr, flesh_rect), (ft, chitin_rect)):
            tail_faces.append(f)
            for l in f.loops:
                l[uv_bm].uv = Vector(((rect[0] + rect[2]) * 0.5, (rect[1] + rect[3]) * 0.5))

    # Osobne, zakrzywione kostne kolce wyrastające z grzbietu ogona (8 par/rzędów kolców jak na kopule Żyły!)
    for sp_idx in range(8, n_rings - 8, 5):
        c, tan, side, up_n, u = ring_frames[sp_idx]
        taper = (1.0 - u) ** 0.72
        base_r = H * (0.086 * taper + 0.005)
        sp_h = base_r * 1.15
        sp_r0 = base_r * 0.34
        # 3-pierścieniowy lekko wygięty w tył stożek chitynowy wtopiony u nasady w grzbiet ogona
        sp_rings = []
        base_pt = c + up_n * (base_r * 0.72)
        for ri, (fh, fr, bend) in enumerate(((0.0, 1.0, 0.0), (0.45, 0.52, -0.18), (0.82, 0.18, -0.42))):
            pc = base_pt + up_n * (fh * sp_h) + tan * (bend * sp_h)
            sr = []
            for k in range(6):
                a = 2.0 * math.pi * k / 6.0
                sr.append(bm.verts.new(pc + side * (math.cos(a) * sp_r0 * fr) + tan * (math.sin(a) * sp_r0 * fr * 1.35)))
            sp_rings.append(sr)
        sp_tip = bm.verts.new(base_pt + up_n * sp_h + tan * (-0.55 * sp_h))
        for ri in range(len(sp_rings) - 1):
            r0, r1 = sp_rings[ri], sp_rings[ri + 1]
            for k in range(6):
                kn = (k + 1) % 6
                for f in (bm.faces.new((r0[k], r1[k], r1[kn])), bm.faces.new((r0[k], r1[kn], r0[kn]))):
                    tail_faces.append(f)
                    for l in f.loops:
                        l[uv_bm].uv = Vector((cu0 + (cu1 - cu0) * (0.2 + 0.6 * ri / 2.0), cv0 + (cv1 - cv0) * (k / 6.0)))
        for k in range(6):
            kn = (k + 1) % 6
            f = bm.faces.new((sp_rings[-1][k], sp_rings[-1][kn], sp_tip))
            tail_faces.append(f)
            for l in f.loops:
                l[uv_bm].uv = Vector(((cu0 + cu1) * 0.5, (cv0 + cv1) * 0.5))

    for f in tail_faces:
        f.smooth = True

    bmesh.ops.recalc_face_normals(bm, faces=tail_faces)
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    bm.to_mesh(body.data)
    bm.free()
    body.data.validate()
    body.data.update()

    pts = np.array([v.co[:] for v in body.data.vertices])
    t_pts = pts[n_old_verts:]
    scale_g = GAME_H_M / float(pts[:, 2].max())
    for deg in (-35, 0, 35):
        th = math.radians(deg)
        yr = t_pts[:, 1] * math.cos(th) + t_pts[:, 0] * math.sin(th)
        z_g = ENEMY_Z_M - float(yr.max()) * scale_g
        assert z_g >= WALL_Z_M + 0.04, f"Tail clips wall at {deg}deg: Z={z_g:.3f}m"
    print(f"[RIG-VEIN] Sculpted Layout-2 tail: +{len(t_pts)} verts, +{len(tail_faces)} tris (wall clearance OK)")
    return set(range(n_old_verts, len(pts)))


def _detect_tentacle_chains(pts, H):
    """Wyznacza dokładne punkty 3D (nasada → 2 stawy → czubek) dla 6 łańcuchów macek z oczyszczonej siatki."""
    low = (pts[:, 2] < 0.36 * H) & (np.sqrt(pts[:, 0] ** 2 + pts[:, 1] ** 2) > 0.22 * H)
    ang = np.degrees(np.arctan2(pts[:, 1], pts[:, 0]))
    rad = np.sqrt(pts[:, 0] ** 2 + pts[:, 1] ** 2)
    sectors = [
        ("Tent_FL", (ang >= -155) & (ang < -90)),
        ("Tent_FR", (ang >= -90) & (ang < -25)),
        ("Tent_ML", (ang >= 155) | (ang < -155)),
        ("Tent_MR", (ang >= -25) & (ang < 12)),
        ("Tent_BL", (ang >= 95) & (ang < 155)),
        ("Tent_BR", (ang >= 12) & (ang < 95)),
    ]
    chains = {}
    for name, sm in sectors:
        m = low & sm
        s = pts[m]
        r = rad[m]
        r0 = float(np.percentile(r, 8))
        r1 = float(np.percentile(r, 98))
        chain = []
        for t in (0.0, 0.34, 0.68, 1.0):
            rt = r0 + (r1 - r0) * t
            band = np.abs(r - rt) < 0.055 * H
            p = s[band].mean(axis=0) if band.sum() >= 3 else s[int(np.argmin(np.abs(r - rt)))]
            chain.append(Vector((float(p[0]), float(p[1]), max(float(p[2]), 0.02 * H))))
        chains[name] = chain
    return chains


def _build_armature(pts, H, layout):
    """Buduje czystą hierarchię kości Żyły (Układ 1: 31 kości; Układ 2: 36 kości z 5-kostnym ogonem)."""
    arm_data = bpy.data.armatures.new("VeinRig")
    arm_obj = bpy.data.objects.new("VeinRig", arm_data)
    bpy.context.scene.collection.objects.link(arm_obj)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None, connected=False):
        b = eb.new(name)
        b.head = Vector(head)
        t = Vector(tail)
        if (t - b.head).length < 0.01:
            t = b.head + Vector((0.0, 0.0, 0.05))
        b.tail = t
        if parent is not None:
            b.parent = eb[parent]
            b.use_connect = connected
        return b

    add_bone("Root",  (0.0, 0.0, 0.0),          (0.0, 0.0, 0.12 * H))
    add_bone("Torso", (0.0, 0.02 * H, 0.14 * H), (0.0, 0.01 * H, 0.38 * H), "Root")
    add_bone("Spine", (0.0, 0.01 * H, 0.38 * H), (0.0, -0.02 * H, 0.64 * H), "Torso", connected=True)
    add_bone("Head",  (0.0, -0.02 * H, 0.64 * H), (0.0, -0.22 * H, 0.69 * H), "Spine", connected=True)
    add_bone("Jaw",   (0.0, -0.09 * H, 0.525 * H), (0.0, -0.24 * H, 0.475 * H), "Head")
    add_bone("Eye_L", (-0.048 * H, -0.215 * H, 0.715 * H), (-0.048 * H, -0.275 * H, 0.715 * H), "Head")
    add_bone("Eye_R", (+0.052 * H, -0.215 * H, 0.735 * H), (+0.052 * H, -0.275 * H, 0.735 * H), "Head")

    for side, sgn in (("L", -1.0), ("R", +1.0)):
        p_sh = (sgn * 0.21 * H, -0.01 * H, 0.57 * H)
        p_el = (sgn * 0.37 * H, -0.04 * H, 0.46 * H)
        p_wr = (sgn * 0.32 * H, -0.18 * H, 0.37 * H)
        p_cl = (sgn * 0.22 * H, -0.28 * H, 0.34 * H)
        add_bone(f"Arm_{side}",     p_sh, p_el, "Spine")
        add_bone(f"ForeArm_{side}", p_el, p_wr, f"Arm_{side}", connected=True)
        add_bone(f"Claw_{side}",    p_wr, p_cl, f"ForeArm_{side}", connected=True)

    tent_chains = _detect_tentacle_chains(pts, H)
    for tname, cpts in tent_chains.items():
        add_bone(f"{tname}_0", cpts[0], cpts[1], "Torso")
        add_bone(f"{tname}_1", cpts[1], cpts[2], f"{tname}_0", connected=True)
        add_bone(f"{tname}_2", cpts[2], cpts[3], f"{tname}_1", connected=True)

    if layout == 2:
        tctrl = _tail_spline_points(H)
        for i in range(5):
            parent = "Torso" if i == 0 else f"Tail_{i - 1}"
            add_bone(f"Tail_{i}", tctrl[i], tctrl[i + 1], parent, connected=(i > 0))

    bpy.ops.object.mode_set(mode="OBJECT")
    print(f"[RIG-VEIN] Armature built: {len(arm_data.bones)} bones (layout={layout})")
    return arm_obj, tent_chains


def _seg_dist_and_t(pts, a, b):
    ab = b - a
    l2 = float(np.dot(ab, ab))
    if l2 < 1e-12:
        return np.linalg.norm(pts - a, axis=1), np.zeros(len(pts))
    t = np.clip(((pts - a) @ ab) / l2, 0.0, 1.0)
    proj = a + t[:, None] * ab
    return np.linalg.norm(pts - proj, axis=1), t


def _skin_vein_geodesic(body, arm_obj, H, layout, tail_box_mask):
    """Liczy geodezyjne wagi po powierzchni siatki z anatomiczną separacją żuchwy, ramion, 6 macek i ogona."""
    me = body.data
    pts = np.array([v.co[:] for v in me.vertices], dtype=np.float64)
    n_v = len(pts)

    adj = [[] for _ in range(n_v)]
    for e in me.edges:
        a, b = e.vertices[0], e.vertices[1]
        d = float(np.linalg.norm(pts[a] - pts[b]))
        adj[a].append((b, d))
        adj[b].append((a, d))

    deform_bones = [b for b in arm_obj.data.bones if b.name not in ("Root", "Eye_L", "Eye_R")]
    b_names = [b.name for b in deform_bones]
    b_idx = {nm: i for i, nm in enumerate(b_names)}
    n_b = len(b_names)

    is_tail_v = tail_box_mask if tail_box_mask is not None else np.zeros(n_v, dtype=bool)
    non_tail = ~is_tail_v

    jaw_core = (
        non_tail
        & (pts[:, 2] >= 0.39 * H) & (pts[:, 2] < 0.532 * H)
        & (pts[:, 1] < -0.10 * H)
        & (np.abs(pts[:, 0]) < 0.135 * H)
    )
    upper_mouth = (
        non_tail
        & (pts[:, 2] >= 0.532 * H) & (pts[:, 2] < 0.68 * H)
        & (pts[:, 1] < -0.11 * H)
        & (np.abs(pts[:, 0]) < 0.16 * H)
    )

    ang = np.degrees(np.arctan2(pts[:, 1], pts[:, 0]))
    r_xy = np.sqrt(pts[:, 0] ** 2 + pts[:, 1] ** 2)
    tent_masks = {
        "Tent_FL": non_tail & (pts[:, 2] < 0.38 * H) & (r_xy > 0.18 * H) & (ang >= -155) & (ang < -90),
        "Tent_FR": non_tail & (pts[:, 2] < 0.38 * H) & (r_xy > 0.18 * H) & (ang >= -90) & (ang < -25),
        "Tent_ML": non_tail & (pts[:, 2] < 0.38 * H) & (r_xy > 0.22 * H) & ((ang >= 155) | (ang < -155)),
        "Tent_MR": non_tail & (pts[:, 2] < 0.38 * H) & (r_xy > 0.22 * H) & (ang >= -25) & (ang < 12),
        "Tent_BL": non_tail & (pts[:, 2] < 0.38 * H) & (r_xy > 0.22 * H) & (ang >= 95) & (ang < 155),
        "Tent_BR": non_tail & (pts[:, 2] < 0.38 * H) & (r_xy > 0.22 * H) & (ang >= 12) & (ang < 95),
    }

    dist_mat = np.full((n_v, n_b), 1e6, dtype=np.float32)

    for bi, bone in enumerate(deform_bones):
        nm = bone.name
        if nm.startswith("Tail_"):
            continue
        a = np.array(bone.head_local[:], dtype=np.float64)
        b = np.array(bone.tail_local[:], dtype=np.float64)
        ed, _ = _seg_dist_and_t(pts, a, b)

        if nm == "Jaw":
            allowed = jaw_core
            seed_r = 0.11 * H
        elif nm == "Head":
            # Czaszka, twarz (powyżej dolnej szczęki) oraz cała górna kopuła pancerza (z >= 0,68 H)
            allowed = non_tail & (~jaw_core) & (
                ((pts[:, 2] >= 0.52 * H) & (np.abs(pts[:, 0]) < 0.34 * H))
                | (pts[:, 2] >= 0.68 * H)
            )
            seed_r = 0.26 * H
        elif nm == "Spine":
            # Grzbietowy pancerz i górny tułów (z w 0,36..0,72 H)
            allowed = non_tail & (~jaw_core) & (pts[:, 2] >= 0.36 * H) & (pts[:, 2] <= 0.74 * H) & (r_xy < 0.44 * H)
            seed_r = 0.22 * H
        elif nm == "Torso":
            allowed = non_tail & (~jaw_core) & (pts[:, 2] < 0.40 * H) & (r_xy < 0.34 * H)
            seed_r = 0.22 * H
        elif nm.startswith(("Arm_", "ForeArm_", "Claw_")):
            # Ramiona i naramienniki wyłącznie poniżej górnej kopuły (z <= 0,65 H) i po właściwej stronie
            sgn = -1.0 if nm.endswith("_L") else 1.0
            allowed = non_tail & (~jaw_core) & (pts[:, 2] >= 0.26 * H) & (pts[:, 2] <= 0.65 * H) & (pts[:, 0] * sgn > 0.18 * H) & (pts[:, 1] < 0.16 * H)
            seed_r = 0.13 * H
        elif nm.startswith("Tent_"):
            prefix = nm.rsplit("_", 1)[0]
            allowed = tent_masks[prefix]
            seed_r = 0.12 * H
        else:
            allowed = non_tail
            seed_r = 0.14 * H

        seeds = np.where(allowed & (ed <= seed_r))[0]
        if nm == "Head":
            # Upewnij się, że cała górna kopuła pancerza (z >= 0,74 H) jest bezpośrednim ziarnem Head (sztywna skorupa!)
            dome = np.where(non_tail & (pts[:, 2] >= 0.74 * H))[0]
            seeds = np.unique(np.concatenate([seeds, dome]))
        if len(seeds) == 0:
            cand = np.where(allowed)[0]
            if len(cand):
                seeds = cand[np.argsort(ed[cand])[:12]]

        # Pełna propagacja geodezyjna BEZ sztucznego limitu odległości (eliminuje skoki wag 0% <-> 100%!)
        d_arr = np.full(n_v, 1e6, dtype=np.float64)
        pq = []
        for si in seeds:
            w0 = 0.0 if (nm == "Head" and pts[si, 2] >= 0.74 * H) else float(ed[si])
            d_arr[si] = w0
            heapq.heappush(pq, (w0, int(si)))

        block_mask = is_tail_v | (upper_mouth if nm == "Jaw" else jaw_core if nm == "Head" else np.zeros(n_v, dtype=bool))

        while pq:
            cd, u = heapq.heappop(pq)
            if cd > d_arr[u]:
                continue
            for v, wlen in adj[u]:
                if block_mask[v]:
                    continue
                nd = cd + wlen
                if nd < d_arr[v]:
                    d_arr[v] = nd
                    heapq.heappush(pq, (nd, v))

        dist_mat[:, bi] = d_arr.astype(np.float32)

    sigma = 0.105 * H
    weights = np.zeros((n_v, n_b), dtype=np.float64)
    for vi in range(n_v):
        if is_tail_v[vi]:
            continue
        row = dist_mat[vi]
        dmin = float(row.min())
        if dmin > 1e5:
            weights[vi, b_idx["Torso"]] = 1.0
            continue
        w = np.exp(-((row - dmin) / sigma) ** 2)
        s = w.sum()
        weights[vi] = w / s if s > 1e-12 else 0.0

    # Wyraźna blokada zębów na górnej i dolnej szczęce oraz sztywność kopuły pancerza (z >= 0,76 H)
    jaw_i = b_idx["Jaw"]
    head_i = b_idx["Head"]
    dome_rigid = non_tail & (pts[:, 2] >= 0.76 * H)
    for vi in np.where(upper_mouth | dome_rigid)[0]:
        weights[vi, :] = 0.0
        weights[vi, head_i] = 1.0
    for vi in np.where(jaw_core)[0]:
        z_k = np.clip((pts[vi, 2] - 0.39 * H) / (0.045 * H), 0.0, 1.0)
        x_k = np.clip((0.135 * H - abs(pts[vi, 0])) / (0.04 * H), 0.0, 1.0)
        jk = float(z_k * x_k)
        if jk > 0.65:
            weights[vi, :] = 0.0
            weights[vi, jaw_i] = 1.0
        elif jk > 0.05:
            weights[vi, jaw_i] = max(weights[vi, jaw_i], jk)
            weights[vi, :] /= weights[vi, :].sum()

    # Analityczne, gładkie wagi dla ogona Układu 2
    if layout == 2 and is_tail_v.any():
        t_bones = [b_idx[f"Tail_{i}"] for i in range(5)]
        torso_i = b_idx["Torso"]
        t_segs = [(np.array(arm_obj.data.bones[f"Tail_{i}"].head_local[:]),
                   np.array(arm_obj.data.bones[f"Tail_{i}"].tail_local[:])) for i in range(5)]
        t_vis = np.where(is_tail_v)[0]
        t_pts = pts[t_vis]
        best_d = np.full(len(t_vis), 1e9)
        best_u = np.zeros(len(t_vis))
        for si, (sa, sb) in enumerate(t_segs):
            sd, st = _seg_dist_and_t(t_pts, sa, sb)
            better = sd < best_d
            best_d[better] = sd[better]
            best_u[better] = si + st[better]
        for k, vi in enumerate(t_vis):
            u = float(best_u[k])
            root_blend = max(0.0, 1.0 - u / 0.55)
            w_row = np.zeros(n_b, dtype=np.float64)
            w_row[torso_i] = root_blend * 0.7
            tail_share = 1.0 - w_row[torso_i]
            centers_u = np.array([0.5, 1.5, 2.5, 3.5, 4.5])
            tw = np.exp(-((u - centers_u) / 0.58) ** 2)
            tw /= tw.sum()
            for si, bi in enumerate(t_bones):
                w_row[bi] = tail_share * tw[si]
            weights[vi] = w_row

    # 10 przebiegów wygładzania wag po krawędziach siatki (z zamrożeniem górnych zębów i ogona)
    frozen = upper_mouth | is_tail_v
    for _ in range(10):
        nw = weights.copy()
        for vi in range(n_v):
            if frozen[vi] or not adj[vi]:
                continue
            nb = [u for u, _ in adj[vi] if not is_tail_v[u]]
            if not nb:
                continue
            avg = weights[nb].mean(axis=0)
            nw[vi] = 0.50 * weights[vi] + 0.50 * avg
        weights = nw

    body.vertex_groups.clear()
    vgroups = [body.vertex_groups.new(name=nm) for nm in b_names]
    max_inf = 0
    for vi in range(n_v):
        row = weights[vi]
        top4 = np.argsort(row)[-4:]
        vals = row[top4]
        keep = vals > 1e-4
        top4 = top4[keep]
        vals = vals[keep]
        if len(vals) == 0:
            vgroups[b_idx["Torso"]].add([vi], 1.0, "REPLACE")
            max_inf = max(max_inf, 1)
            continue
        vals = vals / vals.sum()
        max_inf = max(max_inf, len(vals))
        for bi, wv in zip(top4, vals):
            vgroups[int(bi)].add([vi], float(wv), "REPLACE")

    body.parent = arm_obj
    mod = body.modifiers.new("Armature", "ARMATURE")
    mod.object = arm_obj
    print(f"[RIG-VEIN] Geodesic skinning complete: {n_v} verts, {n_b} deform bones, max_inf={max_inf}")


def _apply_test_pose(arm_obj, layout):
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"

    def rot(name, rx=0.0, ry=0.0, rz=0.0):
        pb = arm_obj.pose.bones.get(name)
        if pb:
            pb.rotation_euler = Euler((math.radians(rx), math.radians(ry), math.radians(rz)), "XYZ")

    rot("Spine", rx=-8.0, rz=12.0)
    rot("Head", rx=-10.0)
    rot("Jaw", rx=30.0)
    rot("Arm_L", rx=25.0, rz=-28.0)
    rot("ForeArm_L", rx=22.0, rz=-15.0)
    rot("Claw_L", rx=15.0)
    rot("Arm_R", rx=35.0, rz=32.0)
    rot("ForeArm_R", rx=20.0, rz=18.0)
    rot("Tent_FL_0", rx=18.0, rz=-15.0)
    rot("Tent_FL_1", rx=24.0, rz=-18.0)
    rot("Tent_FR_0", rx=18.0, rz=15.0)
    rot("Tent_MR_0", rx=22.0, rz=12.0)
    rot("Tent_MR_1", rx=20.0)
    if layout == 2:
        rot("Tail_0", rx=15.0, rz=14.0)
        rot("Tail_1", rx=24.0, rz=18.0)
        rot("Tail_2", rx=28.0, rz=15.0)
        rot("Tail_3", rx=20.0, rz=12.0)
    bpy.context.view_layer.update()


def _reset_pose(arm_obj):
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="POSE")
    for pb in arm_obj.pose.bones:
        pb.rotation_euler = Euler((0.0, 0.0, 0.0), "XYZ")
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.context.view_layer.update()


def _audit_pose_stretch(body, arm_obj, layout):
    """Mierzy rozciągnięcie krawędzi siatki między pozą spoczynkową a skrajną pozą testową (wykrywa szpikulce/rozdarcia wag)."""
    rest_pts = np.array([v.co[:] for v in body.data.vertices])
    edges = np.array([[e.vertices[0], e.vertices[1]] for e in body.data.edges], dtype=np.int32)
    rest_len = np.linalg.norm(rest_pts[edges[:, 0]] - rest_pts[edges[:, 1]], axis=1)

    _apply_test_pose(arm_obj, layout)
    deps = bpy.context.evaluated_depsgraph_get()
    eval_obj = body.evaluated_get(deps)
    eval_me = eval_obj.to_mesh()
    posed_pts = np.array([v.co[:] for v in eval_me.vertices])
    eval_obj.to_mesh_clear()

    posed_len = np.linalg.norm(posed_pts[edges[:, 0]] - posed_pts[edges[:, 1]], axis=1)
    valid = rest_len > 0.003
    ratio = posed_len[valid] / rest_len[valid]
    over22 = int((ratio > 2.2).sum())
    over30 = int((ratio > 3.0).sum())
    print(f"[RIG-VEIN] Pose stretch audit: p95={np.percentile(ratio, 95):.3f}x, p99={np.percentile(ratio, 99):.3f}x, "
          f"max={ratio.max():.2f}x, edges>2.2x={over22}, edges>3.0x={over30}")
    if over22 > 0:
        from collections import Counter
        vg = {g.index: g.name for g in body.vertex_groups}
        def _tb(vi):
            gs = body.data.vertices[vi].groups
            return vg[max(gs, key=lambda g: g.weight).group] if gs else "NONE"
        valid_idx = np.where(valid)[0]
        pairs = Counter()
        worst = []
        for idx_k, r_val in zip(valid_idx, ratio):
            if r_val > 2.2:
                a, b = int(edges[idx_k, 0]), int(edges[idx_k, 1])
                ba, bb = _tb(a), _tb(b)
                pairs[tuple(sorted((ba, bb)))] += 1
                worst.append((float(r_val), ba, bb, np.round(rest_pts[a], 3).tolist(), np.round(rest_pts[b], 3).tolist()))
        print(f"[RIG-VEIN] Stretch pairs (>2.2x): {pairs.most_common(10)}")
        worst.sort(reverse=True)
        for item in worst[:8]:
            print(f"[RIG-VEIN]   worst: {item[0]:.2f}x {item[1]}<->{item[2]} a={item[3]} b={item[4]}")
    _reset_pose(arm_obj)


def _scale_images(tex_size):
    for im in bpy.data.images:
        if im.size[0] > tex_size or im.size[1] > tex_size:
            im.scale(tex_size, tex_size)
            im.pack()


def _render_preview(arm_obj, prefix, layout, H):
    os.makedirs(os.path.dirname(os.path.abspath(prefix)), exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 800
    scene.render.resolution_y = 800
    world = bpy.data.worlds.new("PrevW")
    scene.world = world
    world.use_nodes = True
    world.node_tree.nodes.get("Background").inputs[0].default_value = (0.08, 0.09, 0.11, 1.0)
    world.node_tree.nodes.get("Background").inputs[1].default_value = 0.65

    for nm, loc, en in [("PK", (2.0, -3.0, 2.5), 260), ("PF", (-2.4, -1.6, 1.6), 130), ("PB", (0.0, 3.0, 2.0), 160)]:
        ld = bpy.data.lights.new(nm, "POINT")
        ld.energy = en
        lo = bpy.data.objects.new(nm, ld)
        lo.location = loc
        scene.collection.objects.link(lo)

    cam_d = bpy.data.cameras.new("PrevCam")
    cam_d.type = "ORTHO"
    cam_d.ortho_scale = 1.95
    cam_o = bpy.data.objects.new("PrevCam", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o

    def snap(tag, loc, tgt):
        cam_o.location = Vector(loc)
        cam_o.rotation_euler = (Vector(tgt) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{prefix}_{tag}.png"
        bpy.ops.render.render(write_still=True)

    snap("rest_front", (0.0, -3.0, 0.56 * H), (0.0, 0.0, 0.56 * H))
    snap("rest_top", (0.0, -0.01, 3.4), (0.0, 0.0, 0.0))

    _apply_test_pose(arm_obj, layout)
    snap("pose_front", (0.0, -3.0, 0.58 * H), (0.0, 0.0, 0.58 * H))
    snap("pose_side", (2.6, -1.6, 0.55 * H), (0.0, 0.0, 0.52 * H))
    _reset_pose(arm_obj)

    for o in list(bpy.data.objects):
        if o.type in ("LIGHT", "CAMERA"):
            bpy.data.objects.remove(o, do_unlink=True)


def _unify_glb_seam_normals(glb_path):
    """Ujednolica wektory `NORMAL` w wyeksportowanym GLB dla wierzchołków leżących w tej samej pozycji (1e-5 m),
    eliminując pojedyncze rozjazdy normalnych na krawędziach non-manifold i szwach UV (`twin_normal_max_deg == 0.0°`)."""
    import json
    import struct

    with open(glb_path, "rb") as f:
        data = bytearray(f.read())
    jlen = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + jlen])
    bin_off = 20 + jlen + 8
    prim = doc["meshes"][0]["primitives"][0]["attributes"]

    def _span(acc_idx):
        a = doc["accessors"][acc_idx]
        bv = doc["bufferViews"][a["bufferView"]]
        off = bin_off + bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        return off, a["count"] * 3

    p_off, p_cnt = _span(prim["POSITION"])
    n_off, n_cnt = _span(prim["NORMAL"])
    pos = np.frombuffer(data, dtype=np.float32, count=p_cnt, offset=p_off).reshape(-1, 3)
    nrm = np.frombuffer(data, dtype=np.float32, count=n_cnt, offset=n_off).reshape(-1, 3).copy()
    keys = np.round(pos.astype(np.float64) * 100000.0).astype(np.int64)
    _, inv = np.unique(keys, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    acc_n = np.zeros((int(inv.max()) + 1, 3), dtype=np.float64)
    np.add.at(acc_n, inv, nrm.astype(np.float64))
    lens = np.linalg.norm(acc_n, axis=1, keepdims=True)
    ok = lens[:, 0] > 1e-6
    acc_n[ok] /= lens[ok]
    if (~ok).any():
        acc_n[~ok] = [0.0, 1.0, 0.0]
    unified = acc_n[inv].astype(np.float32)
    data[n_off:n_off + n_cnt * 4] = unified.tobytes()
    with open(glb_path, "wb") as f:
        f.write(data)


def main():
    sys.path.insert(0, HERE)
    from enemy_mesh_repair import transfer_normals, weld_seams

    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    src = _arg(argv, "--src", DEFAULT_SRC)
    dst = _arg(argv, "--out", DEFAULT_OUT)
    faces = int(_arg(argv, "--faces", "32000"))
    tex = int(_arg(argv, "--tex", "2048"))
    layout = int(_arg(argv, "--layout", "1"))
    png_export = "--png" in argv        # pozwala zewnętrznemu post-processingowi przepakować normalną do bezstratnego WebP
    preview = _arg(argv, "--preview", None)
    assert layout in (1, 2), f"--layout must be 1 or 2, got {layout}"

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    body = max(meshes, key=lambda o: len(o.data.vertices))
    for o in list(bpy.data.objects):
        if o is not body:
            bpy.data.objects.remove(o, do_unlink=True)

    bpy.context.view_layer.objects.active = body
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    body.data.transform(Matrix.Rotation(math.radians(-90.0), 4, "Z"))
    weld_seams(body)

    pts0 = np.array([v.co[:] for v in body.data.vertices])
    cx = float(pts0[:, 0].min() + pts0[:, 0].max()) * 0.5
    cy = float(pts0[:, 1].min() + pts0[:, 1].max()) * 0.5
    z0 = float(pts0[:, 2].min())
    for v in body.data.vertices:
        v.co -= Vector((cx, cy, z0))
    body.data.update()

    alb_img = next(im for im in bpy.data.images if "Color" in im.name)
    v_col, px = _sample_vertex_colors(body.data, alb_img)
    dark_rect = _find_uv_rect(px, "dark")
    flesh_rect = _find_uv_rect(px, "flesh")
    chitin_rect = _find_uv_rect(px, "chitin")
    dark_uv = Vector(((dark_rect[0] + dark_rect[2]) * 0.5, (dark_rect[1] + dark_rect[3]) * 0.5))

    _remove_mud_and_cap(body, v_col, dark_uv)
    H = _fit_hall_bounds(body)

    body.data.shade_smooth()
    source_ref = body.copy()
    source_ref.data = body.data.copy()
    source_ref.modifiers.clear()
    bpy.context.scene.collection.objects.link(source_ref)

    tail_tris_est = 2500 if layout == 2 else 0
    body_budget = max(8000, faces - tail_tris_est)
    body.data.calc_loop_triangles()
    cur_tris = len(body.data.loop_triangles)
    if body_budget < cur_tris:
        bpy.context.view_layer.objects.active = body
        mod = body.modifiers.new("dec", "DECIMATE")
        mod.ratio = max(0.05, min(1.0, body_budget / float(cur_tris)))
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)

    transfer_normals(body, source_ref)
    bpy.data.objects.remove(source_ref, do_unlink=True)

    tail_vset = set()
    if layout == 2:
        tail_vset = _add_sculpted_tail(body, H, flesh_rect, chitin_rect)

    # Ujednolić normalne narożników po pozycji przestrzennej (klucz 1e-5 m jak `test_enemy_surface.gd` → gwarantowane 0,0° na szwach UV!)
    me = body.data
    me.shade_smooth()
    nv = len(me.vertices)
    pts_n = np.array([v.co[:] for v in me.vertices], dtype=np.float64)
    cn = np.empty(len(me.loops) * 3, dtype=np.float32)
    me.corner_normals.foreach_get("vector", cn)
    cn = cn.reshape(-1, 3)
    lv = np.empty(len(me.loops), dtype=np.int32)
    me.loops.foreach_get("vertex_index", lv)
    keys = np.round(pts_n * 100000.0).astype(np.int64)
    _, inv = np.unique(keys, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    g_norm = np.zeros((int(inv.max()) + 1, 3), dtype=np.float64)
    np.add.at(g_norm, inv[lv], cn)
    lens = np.linalg.norm(g_norm, axis=1, keepdims=True)
    bad = (lens[:, 0] < 1e-6)
    g_norm[~bad] /= lens[~bad]
    if bad.any():
        g_norm[bad] = [0.0, 0.0, 1.0]
    v_norm = g_norm[inv]
    me.normals_split_custom_set_from_vertices([tuple(n) for n in v_norm])

    pts_final = np.array([v.co[:] for v in body.data.vertices])
    H_final = float(pts_final[:, 2].max())
    tail_mask = np.array([i in tail_vset for i in range(len(pts_final))], dtype=bool)

    arm_obj, _ = _build_armature(pts_final[~tail_mask], H_final, layout)
    _skin_vein_geodesic(body, arm_obj, H_final, layout, tail_mask)
    _audit_pose_stretch(body, arm_obj, layout)

    _scale_images(tex)

    if preview:
        _render_preview(arm_obj, preview, layout, H_final)

    os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        export_image_format="AUTO" if png_export else "JPEG",
        export_jpeg_quality=92,
        export_animations=False,
        export_apply=False,
        export_skins=True,
        export_normals=True,
    )
    _unify_glb_seam_normals(dst)

    body.data.calc_loop_triangles()
    sz_mb = os.path.getsize(dst) / 1048576.0
    print(f"[RIG-VEIN] EXPORTED {dst}: tris={len(body.data.loop_triangles)}, bones={len(arm_obj.data.bones)}, "
          f"tex={tex}px, layout={layout}, size={sz_mb:.2f} MB")


if __name__ == "__main__":
    main()
