"""Przebudowa i szkielet Żyły (boss misji 1.3 „Gniazdo”) z pełnego źródła Tripo `art_src/enemies/tripo/vein_01.glb`.

Uruchomienie (z korzenia repo, Blender 5.2 headless):
    blender -b --factory-startup -P prototype/tools/rig_vein.py -- [--faces=32000] [--tex=2048] [--out=SCIEZKA]
        [--blend=PLIK] [--dump=PLIK.npz]

Kroki (raport Zyla-AAA.md, Etap 2; decyzja autora 2026-12-22: 32 tys. trójkątów, tekstury 2K, układ z ogonem):
1. Źródło (56 344 tris, 4K PBR, nigdy nie nadpisywane): obrót przodem do kamery, scalenie szwów UV, środek na osi, podłoga na Z = 0.
2. Czyszczenie: płyta błota spod nóg, trzy sznury mięsa sklejające dłonie z mackami na podłodze, cienka błona wokół końców nóg.
   Siatka po tym kroku nie ma otwartych krawędzi.
3. Dopasowanie do hali 1.3: przy obrocie ±35° nic nie wchodzi w tylną ścianę ani w pomost.
4. Ogon z własnej geometrii bestii: trzon z jej macki, płyty z kolcem z pleców, kolec z kopuły (`_build_tail`).
5. Decymacja (ciało i ogon osobno) i normalne przeniesione z pełnej siatki.
6. Szkielet: tułów, głowa, żuchwa, ramiona, 11 macek wzdłuż ich prawdziwych osi (`TENTACLES`), ogon. Macki wiszą na `Root`,
   a nie na tułowiu, więc stopy zostają na podłodze, gdy bestia się pochyla; ogon idzie z tułowiem.
7. Wagi: każda macka i ramię to osobna zlewnia geodezyjna (odległość po skórze), więc stykające się macki się nie ciągną.
8. Kontrola rozciągnięcia w pozach z walki (`_audit`) i eksport GLB.

Potem obowiązkowo:
    python prototype/tools/bake_enemy_ao.py --only=vein --force
    godot --headless --path prototype --import
    python prototype/tools/tex_vram.py
    godot --headless --path prototype --import
    python prototype/tools/tex_vram.py --check
"""
import heapq
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
DEFAULT_SRC = os.path.join(ROOT, "art_src", "enemies", "tripo", "vein_01.glb")
DEFAULT_OUT = os.path.join(ROOT, "prototype", "art", "enemy3d", "vein.glb")

PX = 1.8 / 22.0             # metrów na piksel świata gry (`enemy3d.gd` / `Level3D.PX`)
FIT_H_PX = 58.0             # wysokość w grze [px] (spód pomostu r22 = 61,18 px)
GAME_H_M = FIT_H_PX * PX    # 4,7455 m
ENEMY_Z_M = 0.30            # płaszczyzna aktora w hali (`view3d.gd` ENEMY_Z)
WALL_Z_M = -2.10            # lico tylnej ściany hali (`building3d.gd`)
WALL_MARGIN_M = 0.08        # zapas przed ścianą w obrocie ±35° → Z >= -2,02 m
MAX_YAW_DEG = 35.0          # obrót `FACE_YAW` w `vein_motion.gd`

# Sznury mięsa, które sklejają ręce z mackami na podłodze i z tułowiem: wycinany prostopadłościan (środek, połowy boków) [jedn. modelu]
STRANDS = [((-0.430, -0.010, 0.168), (0.055, 0.055, 0.073)), ((-0.338, -0.020, 0.168), (0.055, 0.055, 0.073)),
           ((0.402, -0.090, 0.200), (0.060, 0.060, 0.105)), ((0.290, -0.048, 0.345), (0.035, 0.063, 0.070))]

# Osie macek: (liczba kości, punkty od nasady do końca); przód = -Y, prawa strona modelu = +X. Wyznaczone z grafu geodezyjnego siatki.
TENTACLES = {
    "Tent_A": (4, [(-0.075, -0.240, 0.155), (-0.076, -0.295, 0.111), (-0.098, -0.349, 0.095), (-0.128, -0.413, 0.085), (-0.141, -0.470, 0.071), (-0.149, -0.539, 0.057), (-0.194, -0.592, 0.053), (-0.252, -0.611, 0.051), (-0.323, -0.614, 0.046), (-0.383, -0.617, 0.046), (-0.453, -0.629, 0.049), (-0.510, -0.620, 0.064), (-0.534, -0.567, 0.102)]),   # 0.80
    "Tent_B": (4, [(-0.150, -0.220, 0.300), (-0.195, -0.245, 0.254), (-0.240, -0.272, 0.222), (-0.279, -0.300, 0.170), (-0.297, -0.333, 0.121), (-0.352, -0.345, 0.078), (-0.422, -0.346, 0.063), (-0.483, -0.344, 0.054), (-0.550, -0.318, 0.047), (-0.608, -0.296, 0.039), (-0.676, -0.273, 0.030), (-0.727, -0.240, 0.021), (-0.770, -0.183, 0.009)]),   # 0.82
    "Tent_C": (3, [(-0.210, -0.070, 0.170), (-0.236, -0.086, 0.128), (-0.277, -0.097, 0.114), (-0.325, -0.115, 0.102), (-0.368, -0.124, 0.088), (-0.414, -0.148, 0.082), (-0.460, -0.172, 0.085), (-0.499, -0.182, 0.105), (-0.545, -0.198, 0.125), (-0.584, -0.219, 0.134), (-0.619, -0.257, 0.131), (-0.635, -0.289, 0.105), (-0.640, -0.315, 0.059)]),   # 0.60
    "Tent_D": (4, [(0.010, -0.180, 0.300), (0.024, -0.207, 0.247), (0.043, -0.226, 0.202), (0.083, -0.252, 0.163), (0.118, -0.285, 0.142), (0.150, -0.329, 0.114), (0.139, -0.382, 0.087), (0.152, -0.426, 0.070), (0.207, -0.453, 0.067), (0.254, -0.478, 0.067), (0.306, -0.510, 0.070), (0.345, -0.546, 0.068), (0.379, -0.591, 0.045)]),   # 0.69
    "Tent_E": (4, [(0.100, -0.120, 0.290), (0.188, -0.146, 0.234), (0.253, -0.184, 0.180), (0.316, -0.232, 0.109), (0.405, -0.248, 0.100), (0.509, -0.273, 0.106), (0.615, -0.263, 0.096), (0.684, -0.214, 0.062), (0.704, -0.115, 0.040), (0.652, -0.041, 0.043), (0.549, -0.019, 0.040), (0.463, -0.049, 0.053), (0.376, -0.100, 0.092)]),   # 1.22
    "Tent_F": (3, [(0.340, 0.100, 0.330), (0.389, 0.104, 0.340), (0.431, 0.108, 0.347), (0.479, 0.115, 0.345), (0.519, 0.123, 0.331), (0.562, 0.134, 0.308), (0.599, 0.144, 0.276), (0.623, 0.152, 0.242), (0.637, 0.161, 0.195), (0.641, 0.167, 0.153), (0.649, 0.171, 0.104), (0.668, 0.181, 0.068), (0.700, 0.200, 0.035)]),   # 0.56
    "Tent_G": (2, [(0.300, 0.270, 0.330), (0.320, 0.290, 0.314), (0.336, 0.306, 0.300), (0.352, 0.325, 0.280), (0.361, 0.339, 0.258), (0.370, 0.353, 0.231), (0.381, 0.364, 0.203), (0.390, 0.371, 0.178), (0.396, 0.378, 0.148), (0.398, 0.382, 0.121), (0.400, 0.386, 0.089), (0.400, 0.388, 0.062), (0.400, 0.390, 0.030)]),   # 0.36
    "Tent_H": (2, [(0.130, 0.280, 0.230), (0.160, 0.289, 0.221), (0.185, 0.297, 0.213), (0.213, 0.307, 0.202), (0.220, 0.321, 0.181), (0.211, 0.336, 0.155), (0.200, 0.352, 0.129), (0.191, 0.368, 0.108), (0.186, 0.389, 0.085), (0.194, 0.410, 0.069), (0.210, 0.435, 0.055), (0.224, 0.456, 0.044), (0.240, 0.480, 0.030)]),   # 0.36
    "Tent_I": (3, [(-0.330, 0.250, 0.330), (-0.371, 0.274, 0.305), (-0.404, 0.291, 0.278), (-0.433, 0.308, 0.236), (-0.451, 0.320, 0.195), (-0.468, 0.329, 0.145), (-0.486, 0.333, 0.095), (-0.512, 0.330, 0.058), (-0.557, 0.306, 0.043), (-0.596, 0.283, 0.038), (-0.639, 0.250, 0.037), (-0.672, 0.218, 0.038), (-0.710, 0.180, 0.040)]),   # 0.61
    "Tent_J": (2, [(-0.220, 0.200, 0.240), (-0.250, 0.204, 0.227), (-0.276, 0.210, 0.214), (-0.296, 0.224, 0.193), (-0.304, 0.241, 0.171), (-0.306, 0.264, 0.147), (-0.303, 0.288, 0.123), (-0.304, 0.309, 0.105), (-0.311, 0.335, 0.085), (-0.322, 0.358, 0.070), (-0.339, 0.383, 0.056), (-0.353, 0.405, 0.044), (-0.370, 0.430, 0.030)]),   # 0.38
    "Tent_K": (3, [(-0.380, 0.070, 0.330), (-0.424, 0.068, 0.337), (-0.462, 0.066, 0.339), (-0.504, 0.067, 0.327), (-0.538, 0.069, 0.309), (-0.570, 0.076, 0.280), (-0.592, 0.087, 0.243), (-0.610, 0.097, 0.210), (-0.628, 0.110, 0.172), (-0.643, 0.123, 0.140), (-0.656, 0.142, 0.102), (-0.660, 0.163, 0.070), (-0.660, 0.190, 0.035)]),   # 0.50
}
# Ramię prawe (lewe to odbicie): bark, łokieć, nadgarstek, koniec pazura
ARM = [(0.250, -0.012, 0.680), (0.440, -0.050, 0.550), (0.380, -0.210, 0.440), (0.260, -0.330, 0.400)]
# Ogon: spod pancerza z prawej, nad łukiem nogi F, pod pomostem r24 i przed tylną ścianą, koniec z przodu przy podłodze
TAIL_PATH = [(0.04, 0.20, 0.36), (0.29, 0.31, 0.410), (0.52, 0.22, 0.435), (0.72, 0.08, 0.395),
             (0.84, -0.13, 0.285), (0.83, -0.35, 0.175), (0.69, -0.51, 0.125)]
TAIL_BONES = 6
TAIL_TRIS = 3400
WEIGHT_SMOOTH = 14
BASE_SLACK = 0.10           # ułamek długości macki: tyle jej skóry należy jeszcze do nasady
BASE_R = 0.22               # [jedn. modelu]: jak daleko od początku osi macki szukać jej styku z ciałem
MAX_TEARS = 0               # rozdarte krawędzie w najgorszej pozie kontrolnej (`_audit`)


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


def _dark_uv(px):
    """UV środka najbardziej jednolitego ciemnego okna atlasu: kolor spodu bestii tam, gdzie płyta błota zostawiła dziury."""
    sub = px[::8, ::8, :3]
    val = sub.max(axis=2)
    rg = sub[:, :, 0] - sub[:, :, 1]
    win, best, uv = 22, -1e9, (0.5, 0.5)
    for y in range(4, sub.shape[0] - win - 4, 4):
        for x in range(4, sub.shape[1] - win - 4, 4):
            v, r = val[y:y + win, x:x + win], rg[y:y + win, x:x + win]
            if v.min() < 0.055 or r.min() < 0.02 or v.max() > 0.28:
                continue
            score = -abs(float(v.mean()) - 0.14) + float(r.mean())
            if score > best:
                best, uv = score, ((x + win / 2) / sub.shape[1], (y + win / 2) / sub.shape[0])
    return Vector(uv)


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
    print(f"[RIG-VEIN] Płyta błota: {len(mud_faces)} ścian; zamkniętych pętli {groups} (otwarte krawędzie {n_open_before} → {open_after}, nierozmaitościowe {non_man})")


def _components(bm):
    seen, out = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, comp = [v], []
        seen.add(v)
        while stack:
            a = stack.pop()
            comp.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b not in seen:
                    seen.add(b)
                    stack.append(b)
        out.append(comp)
    return sorted(out, key=len, reverse=True)


def _open_loops(bm):
    left, out = {e for e in bm.edges if e.is_boundary}, []
    while left:
        queue = [left.pop()]
        group = list(queue)
        while queue:
            for v in queue.pop().verts:
                for e in v.link_edges:
                    if e in left:
                        left.discard(e)
                        queue.append(e)
                        group.append(e)
        out.append(group)
    return out


def _drop(bm, faces):
    bmesh.ops.delete(bm, geom=faces, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


def _fan(bm, edges, bulge=0.0):
    """Zamyka pętlę wachlarzem do środka; `bulge` wypycha czubek wzdłuż kikuta o ułamek jego promienia. UV od sąsiedniej ściany,
    więc kolor mięsa zostaje."""
    uvl = bm.loops.layers.uv.active
    verts = {v for e in edges for v in e.verts}
    c = sum((v.co for v in verts), Vector()) / len(verts)
    ring = {e.other_vert(v) for v in verts for e in v.link_edges} - verts
    axis = c - sum((v.co for v in ring), Vector()) / max(len(ring), 1)
    if bulge and ring and axis.length > 1e-6:
        c += axis.normalized() * bulge * sum((v.co - c).length for v in verts) / len(verts)
    tip = bm.verts.new(c)
    for e in edges:
        f0 = e.link_faces[0]
        a, b = next((l.vert, l.link_loop_next.vert) for l in f0.loops if l.edge == e)
        uv = {l.vert: l[uvl].uv.copy() for l in f0.loops}
        try:
            f = bm.faces.new((b, a, tip))
        except ValueError:
            continue
        f.smooth = True
        for l in f.loops:
            l[uvl].uv = uv.get(l.vert, (uv[a] + uv[b]) / 2)


def _cap_open(bm):
    uvl = bm.loops.layers.uv.active
    for edges in _open_loops(bm):
        verts = {v for e in edges for v in e.verts}
        c = sum((v.co for v in verts), Vector()) / len(verts)
        if max((v.co - c).length for v in verts) < 0.05:
            _fan(bm, edges)
            continue
        for f in bmesh.ops.triangle_fill(bm, use_beauty=True, use_dissolve=False, edges=edges)["geom"]:
            if not isinstance(f, bmesh.types.BMFace):
                continue
            if max(e.calc_length() for e in f.edges) > 0.11:      # mostek w powietrzu między dwiema mackami
                bm.faces.remove(f)
                continue
            f.smooth = True
            for l in f.loops:
                near = [k for k in l.vert.link_loops if k.face is not f and k[uvl].uv.length > 0]
                if near:
                    l[uvl].uv = near[0][uvl].uv
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=list(bm.edges))
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))


def _free_limbs(body):
    """Rozcina sznury dłoń–podłoga (inaczej ruch ręki ciągnie macki) i zdejmuje cienką błonę błota wokół końców nóg."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    for center, half in STRANDS:
        before = {e for e in bm.edges if e.is_boundary}
        box = [(c - h, c + h) for c, h in zip(center, half)]
        cut = [f for f in bm.faces if all(lo < x < hi for x, (lo, hi) in zip(f.calc_center_median(), box))]
        _drop(bm, cut)
        for edges in _open_loops(bm):
            if not any(e in before for e in edges):
                _fan(bm, edges, 0.8)
    bmesh.ops.delete(bm, geom=[v for c in _components(bm)[1:] for v in c], context="VERTS")
    film = 0
    for _ in range(4):
        bm.faces.ensure_lookup_table()
        bm.normal_update()
        tree = BVHTree.FromBMesh(bm)
        thin = set()
        for f in bm.faces:
            c = f.calc_center_median()
            if c.z < 0.10 and math.hypot(c.x, c.y) > 0.30:
                hit = tree.ray_cast(c - f.normal * 1e-4, -f.normal, 0.2)
                if hit[0] is not None and hit[3] < 0.013:
                    thin.add(f)
        thin = [f for f in thin if sum(1 for e in f.edges for k in e.link_faces if k in thin and k is not f) >= 2]
        if not thin:
            break
        film += len(thin)
        _drop(bm, thin)
        for _ in range(6):
            loose = [f for f in bm.faces if sum(1 for e in f.edges if e.is_boundary) >= 2]
            if not loose:
                break
            _drop(bm, loose)
        bmesh.ops.delete(bm, geom=[v for c in _components(bm)[1:] for v in c], context="VERTS")
        _cap_open(bm)
    bm.normal_update()
    print(f"[RIG-VEIN] Kończyny rozdzielone: sznurów {len(STRANDS)}, błony {film} ścian, "
          f"otwartych krawędzi {sum(e.is_boundary for e in bm.edges)}")
    bm.to_mesh(body.data)
    bm.free()
    body.data.update()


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
    print(f"[RIG-VEIN] Hala: przesunięte wierzchołki ściana {moved_wall}, pomost r24 {moved_r24}; "
          f"Godot Z_min @ -35/0/+35deg = {worst[-35]:+.3f} / {worst[0]:+.3f} / {worst[35]:+.3f} m (wall={WALL_Z_M:+.2f} m)")
    assert min(worst.values()) >= WALL_Z_M + 0.04, f"Back wall clip detected: {worst}"
    return H2


def _graph(P, E):
    ln = np.linalg.norm(P[E[:, 0]] - P[E[:, 1]], axis=1)
    a, b, w = np.r_[E[:, 0], E[:, 1]], np.r_[E[:, 1], E[:, 0]], np.r_[ln, ln]
    o = np.argsort(a, kind="stable")
    return np.searchsorted(a[o], np.arange(len(P) + 1)), b[o], w[o]


def _label_by_surface(graph, seeds):
    """Zlewnia geodezyjna: każdy wierzchołek dostaje numer najbliższego po powierzchni zbioru ziaren (nie w linii prostej,
    więc stykające się macki nie mieszają sobie wag)."""
    return _surface_flood(graph, seeds)[0]


def _surface_flood(graph, seeds, inside=None):
    """(numer najbliższego zbioru ziaren, odległość do niego po skórze); `inside` — maska wierzchołków, przez które wolno iść."""
    ptr, nb, w = graph
    d = np.full(len(ptr) - 1, np.inf)
    lab = np.full(len(d), -1)
    heap = []
    for i, s in enumerate(seeds):
        for v in s:
            d[v], lab[v] = 0.0, i
            heap.append((0.0, int(v)))
    heapq.heapify(heap)
    while heap:
        x, v = heapq.heappop(heap)
        if x > d[v]:
            continue
        for k in range(ptr[v], ptr[v + 1]):
            u, y = nb[k], x + w[k]
            if y < d[u] and (inside is None or inside[u]):
                d[u], lab[u] = y, lab[v]
                heapq.heappush(heap, (y, int(u)))
    return lab, d


def _nearest_u(P, ax, mask=None):
    """Ułamek długości osi `ax` najbliższy każdemu wierzchołkowi (0 poza maską)."""
    out = np.zeros(len(P))
    idx = np.where(mask)[0] if mask is not None else np.arange(len(P))
    a, b = ax[:-1], ax[1:]
    ab = b - a
    l2 = (ab ** 2).sum(1)
    for lo in range(0, len(idx), 4000):
        p = P[idx[lo:lo + 4000]][:, None, :]
        t = np.clip(((p - a) * ab).sum(2) / l2, 0, 1)
        d = np.linalg.norm(p - (a + t[..., None] * ab), axis=2)
        j = d.argmin(1)
        out[idx[lo:lo + 4000]] = (j + t[np.arange(len(j)), j]) / len(a)
    return out


def _tube_seeds(P, VN, ax, start, count=8):
    """Ziarna wzdłuż osi macki: najbliższe wierzchołki, których normalna patrzy od osi (czyli jej własna skóra, a nie sąsiada)."""
    out = set()
    for p in ax[int(start * len(ax)):]:
        d = P - p
        r = np.linalg.norm(d, axis=1)
        ok = np.where((r < 0.10) & ((d * VN).sum(1) > 0.35 * r))[0]
        out.update(ok[np.argsort(r[ok])[:count]].tolist())
    return sorted(out)


def _label_parts(P, E, VN, H):
    """Etykieta części ciała każdego wierzchołka: „core”, macka albo ramię."""
    names = ["core"] + list(TENTACLES) + ["Arm_L", "Arm_R"]
    r = np.hypot(P[:, 0], P[:, 1] - 0.14)
    core = np.where(
        (P[:, 2] > 0.70 * H)
        | ((P[:, 2] > 0.40 * H) & (np.abs(P[:, 0]) < 0.20))
        | ((P[:, 2] > 0.30 * H) & (np.abs(P[:, 0]) < 0.24) & (P[:, 1] > 0.20))
        | ((r < 0.255) & (P[:, 2] < 0.36) & (P[:, 1] > 0.02) & (np.hypot(VN[:, 0], VN[:, 1]) > 0.75)
           & ((P[:, 0] * VN[:, 0] + (P[:, 1] - 0.14) * VN[:, 1]) > 0.8 * r))
    )[0]
    seeds = [core]
    axes = {k: _resample(np.array(v[1], dtype=float), 60)[0] for k, v in TENTACLES.items()}
    for k in TENTACLES:
        seeds.append(_tube_seeds(P, VN, axes[k], 0.22))
    for sgn in (-1.0, 1.0):
        seeds.append(_tube_seeds(P, VN, _resample(_arm_line(sgn), 40)[0], 0.12, 14))
    taken = {}
    for i, s in enumerate(seeds):           # ziarno należy tylko do jednej części (rdzeń ustępuje mackom)
        for v in s:
            taken[int(v)] = i
    seeds = [[v for v, k in taken.items() if k == i] for i in range(len(seeds))]
    lab = _label_by_surface(_graph(P, E), seeds)
    return np.array(names)[lab], axes


def _arm_line(sgn):
    return np.array([(sgn * x, y, z) for x, y, z in ARM])


def _smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _chain_weights(W, idx, u, bones, col, half=0.30):
    """Wagi wzdłuż łańcucha: kość obejmuje swój odcinek, a zgięcie rozkłada się na `half` długości kości po obu stronach stawu."""
    n = len(bones)
    x = np.clip(u, 0, 1) * n
    left = np.ones(len(idx))
    for i, b in enumerate(bones):
        nxt = _smooth(i + 1 - half, i + 1 + half, x) if i < n - 1 else np.zeros(len(idx))
        W[idx, col[b]] += left * (1 - nxt)
        left = left * nxt


def _weights(P, E, VN, H, bones, tail_u, n_body):
    """Wagi całej siatki. Rdzeń: płynny podział po wysokości; macki i ramiona: zlewnia geodezyjna + łańcuch; ogon: analitycznie.
    Na końcu wygładzanie po sąsiadach z blokadą zębów, żuchwy i kopuły, maks. 4 kości na wierzchołek."""
    col = {b: i for i, b in enumerate(bones)}
    W = np.zeros((len(P), len(bones)))
    body = np.arange(len(P)) < n_body
    eb = E[body[E].all(1)]
    lab = np.full(len(P), "tail", dtype=object)
    lb, axes = _label_parts(P[:n_body], eb, VN[:n_body], H)
    lab[:n_body] = lb
    hz = P[:, 2] / H
    # rdzeń (liczony dla całego ciała: macki i ramiona wchodzą w niego u nasady)
    C = np.zeros_like(W)
    head = _smooth(0.55, 0.73, hz)
    face = (1 - _smooth(-0.14, -0.03, P[:, 1] / H)) * (1 - _smooth(0.13, 0.25, np.abs(P[:, 0]) / H))
    head = head + (_smooth(0.45, 0.56, hz) - head) * face
    spine = _smooth(0.28, 0.46, hz)
    root = 1 - _smooth(0.015, 0.15, hz)     # stopa kolumny zostaje na podłodze, gdy tułów się pochyla
    C[:, col["Head"]] = head
    C[:, col["Spine"]] = (1 - head) * spine
    C[:, col["Torso"]] = (1 - head) * (1 - spine) * (1 - root)
    C[:, col["Root"]] = (1 - head) * (1 - spine) * root
    W[lab == "core"] = C[lab == "core"]
    graph = _graph(P[:n_body], eb)
    near_core = np.zeros(len(P), dtype=bool)
    edge = (lab[eb[:, 0]] == "core") != (lab[eb[:, 1]] == "core")
    near_core[eb[edge].ravel()] = True
    for k, (n, _) in TENTACLES.items():
        idx = np.where(lab == k)[0]
        length = np.linalg.norm(np.diff(axes[k], axis=0), axis=1).sum()
        # Zawinięta macka (Tent_E) wraca końcem pod własną nasadę, więc w linii prostej skóra nasady bywa bliżej końca osi. Dalej wzdłuż
        # łańcucha niż droga po skórze od ciała żaden punkt nie leży.
        base = near_core & (lab == k) & (np.linalg.norm(P - axes[k][0], axis=1) < BASE_R)      # bez stóp, które stykają się z ciałem
        far = _surface_flood(graph, [np.where(base)[0]], (lab == k)[:n_body])[1]
        u = np.minimum(_nearest_u(P, axes[k], lab == k)[idx], far[idx] / length + BASE_SLACK)
        part = np.zeros_like(W)
        _chain_weights(part, idx, u, [f"{k}_{i}" for i in range(n)], col)
        in_body = 1 - _smooth(0.02, 0.15 / length, u)
        W[idx] = part[idx] * (1 - in_body)[:, None] + C[idx] * in_body[:, None]
    for s, sgn in (("L", -1.0), ("R", 1.0)):
        k = "Arm_" + s
        idx = np.where(lab == k)[0]
        line = _arm_line(sgn)
        cut = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
        u = _nearest_u(P, _resample(line, 40)[0], lab == k)[idx] * cut[-1]
        x = np.interp(u, cut, [0, 1, 2, 3])
        part = np.zeros_like(W)
        _chain_weights(part, idx, x / 3.0, [f"Arm_{s}", f"ForeArm_{s}", f"Claw_{s}"], col)
        in_body = (1 - _smooth(0.05, 0.75, x)) * (1 - 0.55 * _smooth(0.24, 0.36, np.abs(P[idx, 0])))    # naramiennik idzie w połowie z ręką
        W[idx] = part[idx] * (1 - in_body)[:, None] + C[idx] * in_body[:, None]
    # żuchwa: wycinek pod górnymi zębami, z płynnym brzegiem
    ax = np.abs(P[:, 0]) / H
    mouth = body & (P[:, 1] < -0.10 * H) & (ax < 0.16) & (lab == "core")
    side = np.zeros(len(P), dtype=int)      # 1 = góra, 2 = dół: po skórze, bo dolne kły sięgają wyżej niż koniec górnych
    side[:n_body] = 1 + _label_by_surface(graph, [np.where(mouth & (hz > 0.575))[0], np.where(mouth & (hz > 0.40) & (hz < 0.485))[0]])
    jaw = mouth & (side == 2) & (hz >= 0.39) & (hz < 0.60) & (ax < 0.135)
    k = np.clip((hz - 0.39) / 0.045, 0, 1) * np.clip((0.135 - ax) / 0.04, 0, 1)
    k = np.where(jaw, np.where(k > 0.65, 1.0, k), 0.0)
    W *= (1 - k)[:, None]
    W[:, col["Jaw"]] += k
    upper = mouth & (side == 1) & (hz >= 0.50) & (hz < 0.68) & (ax < 0.125)
    dome = body & (P[:, 2] >= 0.76 * H)
    W[upper | dome] = 0.0
    W[upper | dome, col["Head"]] = 1.0
    # ogon
    ti = np.where(~body)[0]
    _chain_weights(W, ti, tail_u[ti], [f"Tail_{i}" for i in range(TAIL_BONES)], col, 0.38)
    lower = k > 0.999
    lock = upper | dome | lower | ~body
    # Brzeg żuchwy (kąciki, głąb paszczy, podgardle) wchodzi do wygładzania: krawędź od niej wprost do górnej szczęki albo szyi
    # rozciągała się całym kątem otwarcia.
    rim = eb[lower[eb[:, 0]] != lower[eb[:, 1]]].ravel()
    lock[rim] = False
    a, b = np.r_[E[:, 0], E[:, 1]], np.r_[E[:, 1], E[:, 0]]
    sel = body[a] & body[b]
    a, b = a[sel], b[sel]
    cnt = np.maximum(np.bincount(a, minlength=len(P)), 1)
    for _ in range(WEIGHT_SMOOTH):
        avg = np.stack([np.bincount(a, W[b, j], len(P)) for j in range(W.shape[1])], 1) / cnt[:, None]
        W = np.where(lock[:, None], W, 0.5 * W + 0.5 * avg)
    small = np.sort(W, 1)[:, -4][:, None]
    W = np.where((W < small) | (W < 0.004), 0.0, W)
    W /= W.sum(1, keepdims=True)
    return W, lab


def _curve(ctrl, n):
    """Gładka krzywa (Catmull-Rom) przez punkty `ctrl`, `n` próbek w równych odstępach; zwraca punkty i długość."""
    c = np.asarray(ctrl, dtype=float)
    ext = np.vstack([2 * c[0] - c[1], c, 2 * c[-1] - c[-2]])
    q = []
    for i in range(len(c) - 1):
        p0, p1, p2, p3 = ext[i:i + 4]
        t = np.linspace(0, 1, 24, endpoint=False)[:, None]
        q.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t ** 2 + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    return _resample(np.vstack(q + [c[-1:]]), n)


def _resample(q, n):
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
    t = np.linspace(0, s[-1], n)
    return np.stack([np.interp(t, s, q[:, i]) for i in range(3)], 1), float(s[-1])


def _frames(q):
    """Układ (styczna, bok, grzbiet) w każdym punkcie krzywej; grzbiet to pion rzutowany na przekrój: T × S = U."""
    t = np.gradient(q, axis=0)
    t /= np.linalg.norm(t, axis=1)[:, None]
    up = np.array([0.0, 0.0, 1.0]) - t * t[:, 2:3]
    up /= np.maximum(np.linalg.norm(up, axis=1)[:, None], 1e-6)
    return t, np.cross(up, t), up


def _at(q, u):
    """Wartość tablicy `q` (n × k) w ułamku długości `u` (0–1)."""
    x = np.clip(u, 0, 1) * (len(q) - 1)
    i = np.minimum(x.astype(int), len(q) - 2)
    f = (x - i)[:, None]
    return q[i] * (1 - f) + q[i + 1] * f


def _tail_radius(u):
    """Promień trzonu ogona [jedn. modelu]: gruby przy pancerzu, koniec cienki, ale nie igła (tam siada kolec)."""
    u = np.clip(u, 0, 1)
    return (0.021 + 0.060 * (1.0 - u) ** 0.85) * (0.72 + 0.28 * np.clip(u / 0.16, 0, 1))


def _largest_piece(T, keep):
    """Z wybranych ścian zostawia największy kawałek połączony krawędziami."""
    idx = np.where(keep)[0]
    root = {int(v): int(v) for v in np.unique(T[idx])}

    def find(v):
        while root[v] != v:
            root[v] = root[root[v]]
            v = root[v]
        return v

    for a, b, c in T[idx]:
        root[find(int(b))] = find(int(a))
        root[find(int(c))] = find(int(a))
    piece = np.array([find(int(t)) for t in T[idx, 0]])
    ids, n = np.unique(piece, return_counts=True)
    out = np.zeros(len(T), dtype=bool)
    out[idx[piece == ids[n.argmax()]]] = True
    return out


def _sub_mesh(P, T, UV, keep):
    """Wycinek siatki: ściany `keep`, przenumerowane wierzchołki, UV narożników."""
    t = T[keep]
    used, inv = np.unique(t, return_inverse=True)
    return used, inv.reshape(-1, 3), UV[keep]


def _build_tail(P, T, UV, N, lab, axes):
    """Ogon z własnej geometrii bestii: trzon to nawinięta na nową krzywą macka `Tent_E`, grzbiet to pancerne płyty z kolcem
    zdjęte z jej pleców, czubek to kolec z kopuły. Rzeźba, tekstura i normalne są więc te same co na ciele, bez nowych materiałów.
    Zwraca (wierzchołki, trójkąty, UV narożników, u każdego wierzchołka)."""
    q, length = _curve(TAIL_PATH, 200)
    qt, qs, qu = _frames(q)
    V, F, W, U = [], [], [], []
    base = 0

    def add(p, t, uv, u):
        nonlocal base
        V.append(p); F.append(t + base); W.append(uv); U.append(u)
        base += len(p)

    # --- trzon: przekroje macki E wyprostowane wzdłuż jej osi i nawinięte na krzywą ogona
    ax, _ = _curve(axes["Tent_E"], 200)
    for _ in range(2):                      # oś poprawiona do środków przekrojów (osie z grafu biegną trochę obok środka)
        s = _nearest_u(P, ax, lab == "Tent_E")
        acc = np.zeros_like(ax); cnt = np.zeros(len(ax))
        idx = np.where(lab == "Tent_E")[0]
        k = np.round(s[idx] * (len(ax) - 1)).astype(int)
        np.add.at(acc, k, P[idx]); np.add.at(cnt, k, 1)
        ker = np.exp(-0.5 * (np.arange(-12, 13) / 5.0) ** 2)
        acc = np.stack([np.convolve(acc[:, i], ker, "same") for i in range(3)], 1); cnt = np.convolve(cnt, ker, "same")
        ax2 = np.where(cnt[:, None] > 0, acc / np.maximum(cnt[:, None], 1e-9), ax)
        ax, _ = _resample(0.25 * ax + 0.75 * ax2, 200)
    s = _nearest_u(P, ax, lab == "Tent_E")
    at, as_, au = _frames(ax)
    dist = np.linalg.norm(P - _at(ax, s), axis=1)
    # bez ścian, które spinają początek pętli macki z jej końcem, i bez przyrostów daleko od osi
    keep = np.all(lab[T] == "Tent_E", axis=1) & np.all(s[T] > 0.16, axis=1) & (np.ptp(s[T], axis=1) < 0.08) & np.all(dist[T] < 0.085, axis=1)
    keep = _largest_piece(T, keep)
    used, tri, uv = _sub_mesh(P, T, UV, keep)
    d = P[used] - _at(ax, s[used])
    x, y = (d * _at(as_, s[used])).sum(1), (d * _at(au, s[used])).sum(1)
    r = np.hypot(x, y)
    k = np.round(s[used] * 60).astype(int)
    mean = np.array([np.median(r[np.abs(k - j) <= 2]) if (np.abs(k - j) <= 2).any() else 0.045 for j in range(61)])
    ratio = np.clip(r / np.interp(s[used] * 60, np.arange(61), mean), 0.35, 1.55)
    lo, hi = np.percentile(s[used], [0.5, 98.0])
    u = np.clip((s[used] - lo) / (hi - lo), 0, 1)
    phi = np.arctan2(x, y)
    ratio = np.maximum(ratio, 0.35 + 0.5 * np.clip((u - 0.85) / 0.1, 0, 1))      # koniec nie ostrzy się: siada na nim kolec
    ratio = np.where(np.abs(phi) < 1.35, np.minimum(ratio, 0.96), ratio)        # grzbiet płaski, żeby guzy nie przebijały płyt
    rad = _tail_radius(u) * ratio
    p = _at(q, u) + rad[:, None] * (np.cos(phi)[:, None] * _at(qu, u) + np.sin(phi)[:, None] * _at(qs, u))
    add(p, tri, uv, u)
    n_tube = base

    # --- płyty z grzbietu: środek pleców, dwie sąsiednie płyty na zmianę
    c = P[T].mean(1)
    plates = []
    for zc, hh, hw in ((0.605, 0.112, 0.140), (0.385, 0.106, 0.132)):
        sup = (np.abs((c[:, 2] - zc) / hh)) ** 3 + (np.abs(c[:, 0] / hw)) ** 3
        kp = (sup < 1.0) & (c[:, 1] > 0.30) & (N[:, 1] > -0.2)
        us, tr, uvp = _sub_mesh(P, T, UV, kp)
        pp = P[us]
        a, b = (pp[:, 2] - zc) / hh, pp[:, 0] / hw
        A = np.stack([np.ones_like(a), a, b, a * a, b * b], 1)
        w = np.ones(len(a))
        for _ in range(6):                  # gładkie tło płyty bez kolców (odporne dopasowanie)
            co = np.linalg.lstsq(A * w[:, None], pp[:, 1] * w, rcond=None)[0]
            res = pp[:, 1] - A @ co
            w = 1.0 / (1.0 + (np.maximum(res, 0) / 0.006) ** 2)
        plates.append((a, b, res, tr, uvp, hh))
    pos, i = 0.12, 0
    centers = []
    while pos < 0.93:
        L = 2.45 * float(_tail_radius(np.array(pos))) + 0.018
        uc = pos + 0.5 * L / length
        centers.append((uc, L, i % 2))
        pos += 0.80 * L / length            # 20% zakładki: tył płyty leży na początku następnej
        i += 1
    for uc, L, which in centers:
        a, b, h, tr, uvp, hh = plates[which]
        up = np.clip(uc + a * 0.5 * L / length, 0, 1)
        R = _tail_radius(up)
        sup = np.abs(a) ** 3 + np.abs(b) ** 3
        edge = np.clip((1.0 - sup) / 0.30, 0, 1); edge = edge * edge * (3 - 2 * edge)
        lift = 0.10 + 0.16 * np.clip(a, -1, 1)      # przód płyty tuż nad mięsem, tył odstaje jak dachówka
        rad = R * (0.86 + (0.20 + lift) * edge) + np.clip(h, -0.02, 0.09) * (0.5 * L / hh) * 0.80 * edge
        phi = b * math.radians(82.0)
        p = _at(q, up) + rad[:, None] * (np.cos(phi)[:, None] * _at(qu, up) + np.sin(phi)[:, None] * _at(qs, up))
        add(p, tr, uvp, np.full(len(a), uc))        # jedna wartość u na płytę: chityna jest sztywna, zgina się mięso pod nią
    # --- kolec na końcu: czubek kopuły
    top = P[np.argmax(P[:, 2])]
    kp = (np.hypot(c[:, 0] - top[0], c[:, 1] - top[1]) < 0.055) & (c[:, 2] > top[2] - 0.115)
    us, tr, uvp = _sub_mesh(P, T, UV, kp)
    pp = P[us] - np.array([top[0], top[1], top[2] - 0.115])
    e, f1, f2 = qt[-1], qs[-1], qu[-1]
    k = 1.05
    p = q[-1] - e * 0.050 + k * (pp[:, 2:3] * 1.25 * e + pp[:, 0:1] * f1 * 0.62 + pp[:, 1:2] * f2 * 0.62)
    p += f2 * ((pp[:, 2:3] / 0.115) ** 2) * 0.035        # kolec lekko zagięty do góry
    add(p, tr, uvp, np.full(len(pp), 1.0))
    print(f"[RIG-VEIN] Ogon: długość {length:.2f}, trzon {len(tri)} tris, płyt {len(centers)}, kolec {len(tr)} tris")
    return np.vstack(V), np.vstack(F), np.concatenate(W), np.concatenate(U), n_tube


def _scale_images(tex_size):
    for im in bpy.data.images:
        if im.size[0] > tex_size or im.size[1] > tex_size:
            im.scale(tex_size, tex_size)
            im.pack()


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


def _bone_table(H):
    """Kości: (nazwa, początek, koniec, rodzic) w jednostkach modelu. Kolejność = kolejność w GLB."""
    out = [
        ("Root", (0, 0, 0), (0, 0, 0.12 * H), None),
        ("Torso", (0, 0.10 * H, 0.10 * H), (0, 0.06 * H, 0.36 * H), "Root"),
        ("Spine", (0, 0.06 * H, 0.36 * H), (0, 0.02 * H, 0.62 * H), "Torso"),
        ("Head", (0, 0.02 * H, 0.62 * H), (0, -0.20 * H, 0.69 * H), "Spine"),
        ("Jaw", (0, -0.09 * H, 0.525 * H), (0, -0.24 * H, 0.475 * H), "Head"),
    ]
    for s, sgn in (("L", -1.0), ("R", 1.0)):
        p = _arm_line(sgn)
        for i, (nm, par) in enumerate((("Arm", "Spine"), ("ForeArm", f"Arm_{s}"), ("Claw", f"ForeArm_{s}"))):
            out.append((f"{nm}_{s}", p[i], p[i + 1], par))
    for k, (n, line) in TENTACLES.items():
        p = _joints(np.array(line, dtype=float), n)
        for i in range(n):
            out.append((f"{k}_{i}", p[i], p[i + 1], f"{k}_{i - 1}" if i else "Root"))
    p = _joints(_curve(TAIL_PATH, 200)[0], TAIL_BONES)
    for i in range(TAIL_BONES):
        out.append((f"Tail_{i}", p[i], p[i + 1], f"Tail_{i - 1}" if i else "Torso"))
    return out


def _joints(line, n):
    """Stawy łańcucha: punkty osi w równych odcinkach jej długości (te same podziały co w `_chain_weights`)."""
    return _resample(line, 60)[0][np.round(np.linspace(0, 59, n + 1)).astype(int)]


def _build_armature(table):
    data = bpy.data.armatures.new("VeinRig")
    arm = bpy.data.objects.new("VeinRig", data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    for name, head, tail, parent in table:
        b = data.edit_bones.new(name)
        b.head, b.tail = Vector(head), Vector(tail)
        if parent:
            b.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    print(f"[RIG-VEIN] Szkielet: {len(data.bones)} kości")
    return arm


# Pozy kontrolne: obroty (rx, ry, rz) w stopniach w układzie modelu gry (+X prawo, +Y góra, +Z przód), jak `vein_motion.gd`,
# i przesunięcie kości (x, y, z): nasady macek idą z tułowiem, a stopy zostają (tu: przesunięcie oddane po równo dalszym kościom).
# Zakresy odpowiadają walce, nie wymyślonym skrajnościom: tak daleko kości idą w zapowiedziach i ciosach.
def _poses():
    tent = {f"{k}_{i}": (0.0, 0.0, 0.0) for k, (n, _) in TENTACLES.items() for i in range(n)}
    wave = {b: (6 * math.sin(i * 1.7), 9 * math.cos(i * 1.1), 5 * math.sin(i * 0.9)) for i, b in enumerate(tent)}
    sit = (0.0, -0.075, 0.085)
    held = {}
    for k, (n, _) in TENTACLES.items():
        held[f"{k}_0"] = (0, 0, 0) + sit
        for i in range(1, n if n > 2 else 0):             # dwukostne nogi zginają się w grze kątem, nie przesunięciem (`test_vein_motion.gd`)
            held[f"{k}_{i}"] = (0, 0, 0) + tuple(-c / (n - 1) for c in sit)
    return {
        "spoczynek": {},
        "sen": {**held, "Torso": (0, 0, 0) + sit, "Spine": (15, 0, 0), "Head": (20, 0, 0), "Jaw": (-14, 0, 0), "Arm_L": (12, 0, 9),
                "Arm_R": (12, 0, -9), "ForeArm_L": (10, 0, 0), "ForeArm_R": (10, 0, 0), "Claw_L": (14, 0, 0), "Claw_R": (14, 0, 0)},
        "oslepienie": {"Torso": (-4, 0, 0), "Spine": (-6, 0, 0), "Head": (-9, 0, 4), "Jaw": (31, 0, 0), "Arm_L": (-3, -6, -10),
                       "Arm_R": (-3, 6, 10)},
        "paszcza": {"Jaw": (28, 0, 0), "Head": (-10, 0, 0), "Arm_L": (0, 0, -14), "Arm_R": (0, 0, 14)},
        "smagniecie": {"Spine": (4, 14, 0), "Head": (0, 6, 0), "Arm_R": (-28, 0, 30), "ForeArm_R": (-24, 0, 16),
                       "Claw_R": (-14, 0, 0), "Arm_L": (10, 0, 8)},
        "zamach": {"Torso": (-5, 0, 0), "Spine": (-8, 0, 0), "Head": (-8, 0, 0), "Jaw": (12, 0, 0), "Arm_L": (-24, 0, -26),
                   "Arm_R": (-24, 0, 26), "ForeArm_L": (-18, 0, -10), "ForeArm_R": (-18, 0, 10),
                   **{f"Tail_{i}": (0, 3, 9 - i) for i in range(TAIL_BONES)}},
        "macki": {**wave, "Torso": (6, 4, 0), "Spine": (4, 6, 0), "Head": (6, 0, 4)},
        "ogon": {f"Tail_{i}": (0, -11, 5) for i in range(TAIL_BONES)},
    }


def _pose_mesh(P, W, bones, table, pose):
    """Skinning liniowy w numpy (Blender: +X, +Y tył, +Z góra)."""
    to_bl = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], dtype=float)       # gra → Blender
    world = {}
    out = np.zeros_like(P)
    for name, head, _, parent in table:
        move = pose.get(name, (0, 0, 0))
        rx, ry, rz = (math.radians(a) for a in move[:3])
        cx, sx, cy, sy, cz, sz = math.cos(rx), math.sin(rx), math.cos(ry), math.sin(ry), math.cos(rz), math.sin(rz)
        r = (np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
             @ np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]]))
        r = to_bl @ r @ to_bl.T
        pr, pt = world[parent] if parent else (np.eye(3), np.zeros(3))
        h = np.asarray(head, dtype=float)
        rr = pr @ r
        world[name] = (rr, pr @ h + pt - rr @ h + (to_bl @ np.array(move[3:]) if len(move) > 3 else 0.0))
        j = bones.index(name)
        if W[:, j].any():
            out += W[:, j:j + 1] * (P @ rr.T + world[name][1])
    return out


def _audit(P, E, W, bones, table, lab):
    """Rozciągnięcie krawędzi w pozach z walki. Szpilki i błony to krawędzie dłuższe niż 2,5× (i ponad 2 cm w grze)."""
    rest = np.linalg.norm(P[E[:, 0]] - P[E[:, 1]], axis=1)
    worst = 0
    for name, pose in _poses().items():
        q = _pose_mesh(P, W, bones, table, pose)
        ln = np.linalg.norm(q[E[:, 0]] - q[E[:, 1]], axis=1)
        ratio = ln / np.maximum(rest, 0.003)
        bad = np.where((ratio > 2.5) & (ln > 0.02))[0]
        for i in bad[:6]:
            who = [[(bones[j], round(float(W[v, j]), 2)) for j in np.argsort(-W[v])[:3] if W[v, j] > 0.02] for v in E[i]]
            print(f"[RIG-VEIN]   {np.round(P[E[i, 0]], 2).tolist()}: {rest[i]:.3f} → {ln[i]:.3f}, wagi {who}")
        worst = max(worst, len(bad))
        pairs = {}
        for i in bad:
            key = tuple(sorted((str(lab[E[i, 0]]), str(lab[E[i, 1]]))))
            pairs[key] = pairs.get(key, 0) + 1
        print(f"[RIG-VEIN] poza {name}: p99 {np.percentile(ratio, 99):.2f}×, maks. {ratio.max():.2f}×, rozdarć {len(bad)} "
              f"{sorted(pairs.items(), key=lambda x: -x[1])[:5]}, dół {q[:, 2].min():+.3f}")
    return worst


def _mesh_arrays(me):
    me.calc_loop_triangles()
    P = np.empty(len(me.vertices) * 3); me.vertices.foreach_get("co", P)
    T = np.empty(len(me.loop_triangles) * 3, dtype=np.int64); me.loop_triangles.foreach_get("vertices", T)
    L = np.empty(len(me.loop_triangles) * 3, dtype=np.int64); me.loop_triangles.foreach_get("loops", L)
    uv = np.empty(len(me.loops) * 2); me.uv_layers.active.data.foreach_get("uv", uv)
    P, T = P.reshape(-1, 3), T.reshape(-1, 3)
    N = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
    VN = np.zeros_like(P)
    for i in range(3):
        np.add.at(VN, T[:, i], N)
    N /= np.linalg.norm(N, axis=1)[:, None] + 1e-15
    VN /= np.linalg.norm(VN, axis=1)[:, None] + 1e-15
    E = np.empty(len(me.edges) * 2, dtype=np.int64); me.edges.foreach_get("vertices", E)
    return P, T, uv.reshape(-1, 2)[L].reshape(-1, 3, 2), N, VN, E.reshape(-1, 2)


def _new_object(name, V, F, UV, material):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in V], [], [tuple(int(i) for i in f) for f in F])
    layer = me.uv_layers.new(name="UVMap")
    layer.data.foreach_set("uv", UV.reshape(-1))
    me.materials.append(material)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.shade_smooth()
    return ob


def _decimate(ob, tris):
    ob.data.calc_loop_triangles()
    n = len(ob.data.loop_triangles)
    if tris < n:
        bpy.context.view_layer.objects.active = ob
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = tris / n
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)


def _snapshot(ob):
    ref = ob.copy()
    ref.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(ref)
    return ref


def _check_hall(P, H, what):
    for deg in (-MAX_YAW_DEG, 0.0, MAX_YAW_DEG):
        a = math.radians(deg)
        z = ENEMY_Z_M - float((P[:, 1] * math.cos(a) + P[:, 0] * math.sin(a)).max()) * GAME_H_M / H
        assert z >= WALL_Z_M + 0.04, f"{what}: w tylnej ścianie przy {deg:.0f}° (Z = {z:.2f} m)"
    side = np.abs(P[:, 0]) > 0.49
    top = float(P[side, 2].max()) / H * FIT_H_PX
    assert top < 28.0, f"{what}: bok sięga {top:.1f} px, a pomost r24 zaczyna się na 28 px"


def main():
    sys.path.insert(0, HERE)
    from enemy_mesh_repair import transfer_normals, weld_seams

    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    src, dst = _arg(argv, "--src", DEFAULT_SRC), _arg(argv, "--out", DEFAULT_OUT)
    faces, tex = int(_arg(argv, "--faces", "32000")), int(_arg(argv, "--tex", "2048"))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    body = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    for o in list(bpy.data.objects):
        if o is not body:
            bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.objects.active = body
    body.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    body.data.transform(Matrix.Rotation(math.radians(-90.0), 4, "Z"))
    weld_seams(body)
    p = np.array([v.co[:] for v in body.data.vertices])
    body.data.transform(Matrix.Translation((-(p[:, 0].min() + p[:, 0].max()) / 2, -(p[:, 1].min() + p[:, 1].max()) / 2, -p[:, 2].min())))

    albedo = next(im for im in bpy.data.images if "Color" in im.name)
    color, px = _sample_vertex_colors(body.data, albedo)
    _remove_mud_and_cap(body, color, _dark_uv(px))
    H = _fit_hall_bounds(body)
    _free_limbs(body)

    P, T, UV, N, VN, E = _mesh_arrays(body.data)
    lab, axes = _label_parts(P, E, VN, H)
    V, F, W, tail_u, _ = _build_tail(P, T, UV, N, lab, axes)
    _check_hall(V, H, "ogon")
    tail = _new_object("tail", V, F, W, body.data.materials[0])
    layer = tail.data.attributes.new("tail_u", "FLOAT", "POINT")
    layer.data.foreach_set("value", tail_u.astype(np.float32))
    for ob, budget in ((body, faces - TAIL_TRIS), (tail, TAIL_TRIS)):
        ob.data.shade_smooth()
        ref = _snapshot(ob)
        _decimate(ob, budget)
        transfer_normals(ob, ref)
        bpy.data.objects.remove(ref, do_unlink=True)

    n_body = len(body.data.vertices)
    u = np.zeros(len(tail.data.vertices), dtype=np.float32)
    tail.data.attributes["tail_u"].data.foreach_get("value", u)
    u = np.r_[np.zeros(n_body), u]
    body.data.uv_layers.active.name = "UVMap"
    bpy.ops.object.select_all(action="DESELECT")
    tail.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    if "tail_u" in body.data.attributes:
        body.data.attributes.remove(body.data.attributes["tail_u"])

    P, T, UV, N, VN, E = _mesh_arrays(body.data)
    table = _bone_table(H)
    bones = [b[0] for b in table]
    weights, lab = _weights(P, E, VN, H, bones, u, n_body)
    arm = _build_armature(table)
    for j, b in enumerate(bones):
        g = body.vertex_groups.new(name=b)
        for i in np.where(weights[:, j] > 0)[0]:
            g.add([int(i)], float(weights[i, j]), "REPLACE")
    body.name = body.data.name = "vein"
    body.parent = arm
    body.modifiers.new("Armature", "ARMATURE").object = arm
    if _arg(argv, "--dump"):
        np.savez(_arg(argv, "--dump"), P=P, T=T, UV=UV, E=E, W=weights, lab=lab.astype(str), bones=np.array(bones), H=H)
    torn = _audit(P, E, weights, bones, table, lab)
    assert torn <= MAX_TEARS, f"rozdarte krawędzie w pozach kontrolnych: {torn}"

    _scale_images(tex)
    if _arg(argv, "--blend"):
        bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(_arg(argv, "--blend")))
    os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(
        filepath=dst, export_format="GLB", export_image_format="AUTO", export_jpeg_quality=95, export_image_quality=95,   # normalne zostają w PNG (wypiek AO: WebP)
        export_animations=False, export_apply=False, export_skins=True, export_normals=True)
    _unify_glb_seam_normals(dst)
    print(f"[RIG-VEIN] {dst}: {len(T)} tris, {len(P)} wierzchołków, {len(bones)} kości, {tex} px, "
          f"{os.path.getsize(dst) / 1048576.0:.2f} MB")


if __name__ == "__main__":
    main()
