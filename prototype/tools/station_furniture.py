"""Meble stanowisk Kryjówki z brył w Blenderze (STATION_ASSETS_PLAN.md, etap 2): szafki, szafy, gabloty i stoły z ostrymi, fazowanymi
krawędziami zamiast brył z Meshy (miękkie krawędzie, drobiazgi zlane z blatem w jedną bryłę z jednym materiałem).

Uruchomienie (z korzenia repo, Blender w PATH):
    python prototype/tools/station_furniture.py [--only=locker_row,locker_bench] [--tex=2048] [--samples=64]
albo bezpośrednio: blender -b --factory-startup -P prototype/tools/station_furniture.py -- [--only=...]

Jak powstaje model:
  * bryły (blacha, kątowniki, deski, okucia) w metrach z fazą krawędzi (modyfikator Bevel) i materiałami z kafelkowanych tekstur CC0
    z Poly Haven (`art_src/world/polyhaven/tex/<id>/`, pobierane przy pierwszym użyciu) albo prostych kolorów (okucia, guma, papier);
  * rekwizyty z naszych źródeł (`art_src/gear`, `art_src/clothes`, skany Poly Haven z `art_src/world/polyhaven/*.glb`) wstawione w meble;
  * wszystko rozwinięte do jednego atlasu (UV0) i wypieczone w Cycles: kolor z okluzją kontaktową, mapa normalnych, ORM
    (okluzja, chropowatość, metal) — jeden materiał na model, bez kafelkowania w grze;
  * ruchome części (drzwi) to osobne węzły z początkiem w osi zawiasu: Godot obraca je wokół osi Y węzła (`station_state3d.gd`).
Wynik: prototype/art/items3d/<nazwa>.glb w jednostkach modelu = 1 piksel świata (0,082 m), stopy w z = 0, środek szerokości w x = 0,
front ku −Y Blendera (= +Z w Godocie, ku kamerze gry), tył mebla tam, gdzie stał tył bryły z Meshy (to samo `MODELS` w skrypcie stanowiska).
Po wypieku: import Godota, `python tools/tex_vram.py`, import jeszcze raz.
"""
import math
import os
import subprocess
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "prototype", "art", "items3d")
TEXSRC = os.path.join(ROOT, "art_src", "world", "polyhaven", "tex")
PX = 0.082                                                       # metry na piksel świata (level3d.gd PX)
TEX_URL = "https://dl.polyhaven.org/file/ph-assets/Textures/jpg/2k/{id}/{id}_{kind}_2k.jpg"
UA = {"User-Agent": "dead-air-87-asset-fetch/1.0"}

if "bpy" not in sys.modules:
    try:
        import bpy  # noqa: F401
    except ImportError:
        os.makedirs(OUT, exist_ok=True)
        r = subprocess.run(["blender", "-b", "--factory-startup", "-P", os.path.abspath(__file__), "--"] + sys.argv[1:])
        sys.exit(r.returncode)

import bmesh  # noqa: E402
import bpy  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = set()
TEX = 2048
SAMPLES = 64
for a in argv:
    if a.startswith("--only="):
        ONLY = set(a[7:].split(","))
    elif a.startswith("--tex="):
        TEX = int(a[6:])
    elif a.startswith("--samples="):
        SAMPLES = int(a[10:])


# ------------------------------------------------------------------ tekstury CC0

def ph_tex(aid):
    """Mapy kolor / normalne GL / ARM 2K tekstury Poly Haven (CC0); pobiera brakujące do art_src/world/polyhaven/tex/<id>/."""
    d = os.path.join(TEXSRC, aid)
    os.makedirs(d, exist_ok=True)
    out = {}
    for kind in ("diff", "nor_gl", "arm"):
        path = os.path.join(d, "%s_%s_2k.jpg" % (aid, kind))
        if not os.path.exists(path):
            with urllib.request.urlopen(urllib.request.Request(TEX_URL.format(id=aid, kind=kind), headers=UA), timeout=60) as r:
                data = r.read()
            with open(path, "wb") as f:
                f.write(data)
            print("FETCH", aid, kind, len(data) // 1024, "kB")
        out[kind] = path
    return out


_TINTED = {}


def tinted(img, tint=None, mono=False):
    """Kopia obrazu koloru zabarwiona mnożnikiem `tint` (po przejściu do szarości przy `mono`). Barwimy piksele, nie węzły:
    wypiek koloru w Cycles pomijał węzeł Mix przed Base Color (2026-11-28)."""
    if tint is None and not mono:
        return img
    key = (img.name, tuple(tint or ()), mono)
    if key in _TINTED:
        return _TINTED[key]
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
    if mono:
        px[:, :3] = (px[:, :3] @ np.array([0.2126, 0.7152, 0.0722], np.float32))[:, None]
    if tint is not None:
        px[:, :3] *= np.array(tint, np.float32)
    out = bpy.data.images.new(img.name + "_t%d" % len(_TINTED), w, h, alpha=False)
    out.colorspace_settings.name = img.colorspace_settings.name
    out.pixels.foreach_set(np.clip(px, 0.0, 1.0).ravel())
    out.pack()
    _TINTED[key] = out
    return out


def _sock(node, name, kind, out=False):
    return next(s for s in (node.outputs if out else node.inputs) if s.name == name and s.type == kind)


def tile_mat(name, aid, tile=1.0, tint=None, metal=None, rough_k=1.0, nor=1.0, mono=False):
    """Materiał z kafelkowanej tekstury Poly Haven na mapie UV „tile” (rzut pudełkowy w metrach, `tile` = metry na kafel);
    `mono` — kolor tekstury do szarości przed zabarwieniem `tint` (np. splot denimu jako oliwkowy ręcznik)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "tile"
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (1.0 / tile, 1.0 / tile, 1.0)
    nt.links.new(uv.outputs["UV"], mp.inputs["Vector"])
    maps = ph_tex(aid)

    def img(kind, noncolor):
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(maps[kind], check_existing=True)
        if noncolor:
            t.image.colorspace_settings.name = "Non-Color"
        nt.links.new(mp.outputs["Vector"], t.inputs["Vector"])
        return t
    d = img("diff", False)
    d.image = tinted(d.image, tint, mono)
    col = d.outputs["Color"]
    nt.links.new(col, b.inputs["Base Color"])
    arm = img("arm", True)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(arm.outputs["Color"], sep.inputs["Color"])
    r = sep.outputs["Green"]
    if rough_k != 1.0:
        mul = nt.nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.use_clamp = True
        mul.inputs[1].default_value = rough_k
        nt.links.new(r, mul.inputs[0])
        r = mul.outputs[0]
    nt.links.new(r, b.inputs["Roughness"])
    if metal is None:
        nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    else:
        b.inputs["Metallic"].default_value = metal
    n = img("nor_gl", True)
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.uv_map = "tile"
    nm.inputs["Strength"].default_value = nor
    nt.links.new(n.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    m["metal"] = 0.0 if metal is None else metal
    return m


def cmat(name, rgb, rough=0.6, metal=0.0):
    """Materiał jednolity (okucia, guma, farba szablonu)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    m["metal"] = metal
    return m


def paper_mat(name, rgb=(0.78, 0.74, 0.6), ink=(0.12, 0.12, 0.14), lines=38.0):
    """Kartka z wierszami „druku” (pasy fali na mapie tile): grafik dyżurów, lista wyposażenia."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "tile"
    w = nt.nodes.new("ShaderNodeTexWave")
    w.wave_type = "BANDS"
    w.bands_direction = "Y"
    w.inputs["Scale"].default_value = lines
    w.inputs["Distortion"].default_value = 0.0
    nt.links.new(uv.outputs["UV"], w.inputs["Vector"])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 60.0
    nt.links.new(uv.outputs["UV"], nz.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.86
    ramp.color_ramp.elements[0].color = (*rgb, 1.0)
    ramp.color_ramp.elements[1].position = 0.9
    ramp.color_ramp.elements[1].color = (*ink, 1.0)
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    nt.links.new(w.outputs["Fac"], mul.inputs[0])
    nt.links.new(nz.outputs["Fac"], mul.inputs[1])
    add = nt.nodes.new("ShaderNodeMath")
    add.operation = "ADD"
    add.inputs[1].default_value = 0.35
    nt.links.new(mul.outputs[0], add.inputs[0])
    nt.links.new(add.outputs[0], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.92
    m["metal"] = 0.0
    return m


# ------------------------------------------------------------------ bryły

GROUPS = {}                                                     # nazwa węzła → [obiekty części w układzie węzła]
PIVOTS = {}                                                     # nazwa węzła → (położenie, obrót z w stopniach)


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _TINTED.clear()
    GROUPS.clear()
    PIVOTS.clear()


def _box_uv(me, offset=(0.0, 0.0, 0.0)):
    """Mapa „tile”: rzut pudełkowy w metrach (oś dominująca normalnej ściany), przesunięty o położenie części — sąsiednie części mają ciągły wzór."""
    uvl = me.uv_layers.new(name="tile")
    ox, oy, oz = offset
    for p in me.polygons:
        n = p.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in p.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            x, y, z = co.x + ox, co.y + oy, co.z + oz
            uvl.data[li].uv = ((y, z) if ax == 0 else (x, z) if ax == 1 else (x, y))


def _obj(group, me, loc, mat, rot, bevel, segs):
    ob = bpy.data.objects.new(group, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    if rot is not None:
        ob.rotation_euler = [math.radians(a) for a in rot]
    if mat is not None:
        me.materials.append(mat)
    if bevel > 0.0:
        bv = ob.modifiers.new("bv", "BEVEL")
        bv.width = bevel
        bv.segments = segs
        bv.limit_method = "ANGLE"
        bv.angle_limit = math.radians(40.0)
    GROUPS.setdefault(group, []).append(ob)
    return ob


def box(group, size, loc, mat, bevel=0.003, segs=3, rot=None):
    """Prostopadłościan `size` (m) o środku w `loc`, z fazą krawędzi."""
    me = bpy.data.meshes.new("box")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    bm.to_mesh(me)
    bm.free()
    _box_uv(me, loc)
    return _obj(group, me, loc, mat, rot, min(bevel, 0.45 * min(size)), segs)


def cyl(group, r, h, loc, mat, rot=None, n=16, bevel=0.0015, r2=None):
    """Walec (oś z przed obrotem) o środku w `loc`; `r2` — stożek ścięty."""
    me = bpy.data.meshes.new("cyl")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=h)
    bm.to_mesh(me)
    bm.free()
    _box_uv(me, loc)
    return _obj(group, me, loc, mat, rot, min(bevel, 0.3 * r), 2)


def ring(group, R, r, loc, mat, rot=None):
    """Pierścień (kabłąk kłódki, ucho haczyka)."""
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=20, minor_segments=8)
    ob = bpy.context.active_object
    me = ob.data
    bpy.data.objects.remove(ob)
    _box_uv(me, loc)
    return _obj(group, me, loc, mat, rot, 0.0, 1)


def text(group, body, size, loc, mat, rot=(90.0, 0.0, 0.0), depth=0.0004):
    """Napis szablonem (numer szafki): płaska siatka z fontu Blendera, domyślnie licem ku −Y."""
    cu = bpy.data.curves.new("txt", "FONT")
    cu.body = body
    cu.size = size
    cu.extrude = depth
    cu.align_x = "CENTER"
    cu.align_y = "CENTER"
    tmp = bpy.data.objects.new("txt", cu)
    bpy.context.scene.collection.objects.link(tmp)
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(tmp.evaluated_get(dg))
    bpy.data.objects.remove(tmp)
    _box_uv(me, loc)
    return _obj(group, me, loc, mat, rot, 0.0, 1)


def prop(group, path, height, loc, rot_z=0.0, fit="z", tint=None, faces=3000, gap=None, rot=None, parts=None):
    """Rekwizyt z GLB: złączony, przeskalowany do `height` (m) wzdłuż osi `fit` (None — skala źródła: skany Poly Haven i bronie gry
    są w metrach), podstawą (środek x/y, dół z) w `loc`, uproszczony do ok. `faces` ścian. Jego własne UV staje się mapą „tile”
    (tekstura rekwizytu idzie do wypieku bez zmian).
    `rot` (stopnie x, y, z): obrót źródła przed pomiarem (np. karabin położony na boku). `parts`: {fragment nazwy węzła: (dx, dy)} —
    część rozłożonej broni odsunięta o tyle metrów po obrocie i opuszczona na wspólny spód (magazynek, zamek obok karabinu).
    `gap` (m): para (buty z pozy postaci stoją w rozkroku) — lewa i prawa połowa dosunięte do siebie na ten odstęp."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, path))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    dg = bpy.context.evaluated_depsgraph_get()
    pre = Matrix.Identity(4)
    if rot is not None:
        pre = (Matrix.Rotation(math.radians(rot[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot[1]), 4, "Y") @
               Matrix.Rotation(math.radians(rot[0]), 4, "X"))
    parts_me = []
    moved = []
    for o in meshes:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(pre @ o.matrix_world)
        if me.uv_layers:
            me.uv_layers[0].name = "tile"
            while len(me.uv_layers) > 1:
                me.uv_layers.remove(me.uv_layers[1])
        off = next((v for key, v in (parts or {}).items() if key in o.name), None)
        if off is not None:
            me.transform(Matrix.Translation((off[0], off[1], 0.0)))
            moved.append(me)
        parts_me.append(me)
    rest = [me for me in parts_me if me not in moved and len(me.vertices)]
    floor = min(min(v.co.z for v in me.vertices) for me in rest) if rest else 0.0
    for me in moved:                                                  # odsunięta część leży na spodzie reszty (np. chwyt karabinu na blacie)
        me.transform(Matrix.Translation((0.0, 0.0, floor - min(v.co.z for v in me.vertices))))
    parts = parts_me
    for o in new:
        bpy.data.objects.remove(o)
    bm = bmesh.new()
    mats = []
    for me in parts:
        base = len(mats)
        mats += list(me.materials)
        tmp = bmesh.new()
        tmp.from_mesh(me)
        for f in tmp.faces:
            f.material_index += base
        tme = bpy.data.meshes.new("t")
        tmp.to_mesh(tme)
        tmp.free()
        bm.from_mesh(tme)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)       # glTF rozcina wierzchołki na szwach UV — bez zszycia upraszczanie rwie siatkę
    me = bpy.data.meshes.new("prop")
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        if tint is not None and m is not None and m.node_tree:
            b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
            src = b.inputs["Base Color"].links[0].from_node if b is not None and b.inputs["Base Color"].links else None
            if src is not None and getattr(src, "image", None) is not None:
                src.image = tinted(src.image, tint)
        if m is not None and "metal" not in m:
            m["metal"] = 0.0
        me.materials.append(m)
    vs = np.array([v.co[:] for v in me.vertices])
    lo, hi = vs.min(axis=0), vs.max(axis=0)
    ax = "xyz".index(fit)
    k = 1.0 if height is None else height / max(hi[ax] - lo[ax], 1e-6)
    if gap is not None:
        c = (lo[0] + hi[0]) * 0.5
        left = vs[:, 0] < c
        shift = ((vs[~left, 0].min() - vs[left, 0].max()) - gap / k) * 0.5
        for v, lft in zip(me.vertices, left):
            v.co.x += shift if lft else -shift
        vs = np.array([v.co[:] for v in me.vertices])
        lo, hi = vs.min(axis=0), vs.max(axis=0)
    me.transform(Matrix.Rotation(math.radians(rot_z), 4, "Z") @ Matrix.Scale(k, 4) @
                 Matrix.Translation((-(lo[0] + hi[0]) * 0.5, -(lo[1] + hi[1]) * 0.5, -lo[2])))
    ob = bpy.data.objects.new(group, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = loc
    if len(me.polygons) > faces:
        dec = ob.modifiers.new("dec", "DECIMATE")
        dec.ratio = faces / float(len(me.polygons))
    GROUPS.setdefault(group, []).append(ob)
    return ob


def pivot(group, loc, rot_z=0.0):
    """Węzeł ruchomy: części grupy podane w jej układzie (oś zawiasu w początku), węzeł stoi w `loc` obrócony o `rot_z` stopni."""
    PIVOTS[group] = (Vector(loc), rot_z)


# ------------------------------------------------------------------ złożenie, atlas, wypiek, eksport

def _join(group):
    sc = bpy.context.scene
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    mats = []
    for ob in GROUPS[group]:
        me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(ob.matrix_world)
        idx = []
        for m in me.materials:
            if m not in mats:
                mats.append(m)
            idx.append(mats.index(m))
        tmp = bmesh.new()
        tmp.from_mesh(me)
        for f in tmp.faces:
            f.material_index = idx[f.material_index] if idx else 0
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    for ob in GROUPS[group]:
        bpy.data.objects.remove(ob)
    me = bpy.data.meshes.new(group)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    ob = bpy.data.objects.new(group, me)
    sc.collection.objects.link(ob)
    if group in PIVOTS:
        loc, rz = PIVOTS[group]
        ob.location = loc
        ob.rotation_euler = (0.0, 0.0, math.radians(rz))
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35.0))
    return ob


def _img(name, noncolor):
    img = bpy.data.images.new(name, TEX, TEX, alpha=False, float_buffer=False)
    if noncolor:
        img.colorspace_settings.name = "Non-Color"
    return img


def _px(img):
    return np.array(img.pixels[:], dtype=np.float32).reshape(TEX, TEX, 4)


def bake_and_export(name, objs):
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.render.bake.margin = 8
    sc.render.bake.use_selected_to_active = False
    if sc.world is None:
        sc.world = bpy.data.worlds.new("w")
    # atlas: wszystkie węzły modelu w jednym UV (edycja wielu obiektów naraz pakuje wyspy razem)
    for ob in objs:
        tile = ob.data.uv_layers.get("tile")
        at = ob.data.uv_layers.new(name="atlas")
        if tile is not None:
            tile.active_render = True                         # obrazy bez węzła UV (rekwizyty) czytają mapę renderu
        ob.data.uv_layers.active = at
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60.0), island_margin=0.004, area_weight=0.0, correct_aspect=True)
    bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    mats = []
    for ob in objs:
        for m in ob.data.materials:
            if m is not None and m not in mats:
                mats.append(m)
    alb, rough, nor, ao, metal = (_img("alb", False), _img("rough", True), _img("nor", True),
                                  _img("ao", True), _img("metal", True))
    targets = {}
    for m in mats:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        uvn = m.node_tree.nodes.new("ShaderNodeUVMap")
        uvn.uv_map = "atlas"
        m.node_tree.links.new(uvn.outputs["UV"], t.inputs["Vector"])
        targets[m] = t

    def bake(img, kind, samples, **kw):
        for m, t in targets.items():
            t.image = img
            m.node_tree.nodes.active = t
        sc.cycles.samples = samples
        bpy.ops.object.bake(type=kind, margin=8, **kw)
        print("BAKE", name, kind)
    bake(alb, "DIFFUSE", 4, pass_filter={"COLOR"})
    bake(rough, "ROUGHNESS", 4)
    bake(nor, "NORMAL", 4, normal_space="TANGENT")
    sc.world.light_settings.distance = 0.12
    bake(ao, "AO", SAMPLES)
    saved = {}                                                   # metal przez emisję (Cycles nie piecze metalu wprost)
    for m in mats:
        b = next((n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if b is None:
            continue
        saved[m] = (tuple(b.inputs["Emission Color"].default_value), b.inputs["Emission Strength"].default_value,
                    [lk.from_socket for lk in b.inputs["Emission Color"].links])
        for lk in list(b.inputs["Emission Color"].links):
            m.node_tree.links.remove(lk)
        v = float(m.get("metal", 0.0))
        b.inputs["Emission Color"].default_value = (v, v, v, 1.0)
        b.inputs["Emission Strength"].default_value = 1.0
    bake(metal, "EMIT", 1)
    # złożenie: okluzja kontaktowa w kolorze (światło lamp w grze jest bezpośrednie, AO z ORM działa tylko na otoczenie) i w ORM
    a = _px(ao)[..., 0]
    c = _px(alb)
    c[..., :3] *= (0.3 + 0.7 * a)[..., None]
    alb.pixels.foreach_set(c.ravel())
    orm = _img("orm", True)
    o = np.ones((TEX, TEX, 4), np.float32)
    o[..., 0] = a
    o[..., 1] = np.maximum(_px(rough)[..., 0], 0.25)
    o[..., 2] = _px(metal)[..., 0]
    orm.pixels.foreach_set(o.ravel())
    for img in (alb, orm, nor):
        img.pack()
    # jeden materiał na model, tylko UV atlasu
    fin = bpy.data.materials.new(name)
    fin.use_nodes = True
    nt = fin.node_tree
    b = nt.nodes["Principled BSDF"]
    ta = nt.nodes.new("ShaderNodeTexImage")
    ta.image = alb
    nt.links.new(ta.outputs["Color"], b.inputs["Base Color"])
    to = nt.nodes.new("ShaderNodeTexImage")
    to.image = orm
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(to.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], b.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], b.inputs["Metallic"])
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = nor
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
    k = 1.0 / PX
    tris = 0
    for ob in objs:
        me = ob.data
        me.materials.clear()
        me.materials.append(fin)
        for p in me.polygons:
            p.material_index = 0
        for uvl in [u for u in me.uv_layers if u.name != "atlas"]:
            me.uv_layers.remove(uvl)
        me.transform(Matrix.Scale(k, 4))
        ob.location = ob.location * k
        tris += sum(len(p.vertices) - 2 for p in me.polygons)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs:
        ob.select_set(True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False, export_yup=True,
                              export_image_format="JPEG", export_jpeg_quality=90, export_animations=False)
    print("SAVED", name, os.path.getsize(path) // 1024, "kB", tris, "tris", [o.name for o in objs])


# ------------------------------------------------------------------ szafki osobiste

LOCKER_BACK = 3.73 * PX                                          # tył rzędu szafek z Meshy (z = −3,73 px w Godocie)


def build_locker_row():
    """Rząd trzech szafek wojskowych 1,43 × 1,85 m z blachy malowanej na oliwkowo: żaluzje, zamki z kłódką, wizytówki z numerami,
    środkowa otwarta (półka, plecak, maska, buty, kartki na drzwiach). Drzwi to osobne węzły `door_l`, `door_m`, `door_r`."""
    paint = tile_mat("paint", "green_metal_rust", tile=1.1, tint=(0.82, 0.84, 0.74), rough_k=1.1)
    inner = tile_mat("inner", "green_metal_rust", tile=0.8, tint=(0.74, 0.76, 0.66), rough_k=1.2)
    slot = cmat("slot", (0.015, 0.015, 0.014), 0.95)
    steel = cmat("steel", (0.42, 0.41, 0.38), 0.42, 0.9)
    brass = cmat("brass", (0.55, 0.42, 0.2), 0.38, 0.9)
    stencil = cmat("stencil", (0.72, 0.7, 0.6), 0.85)
    card = paper_mat("card", (0.8, 0.76, 0.62), lines=26.0)
    sheet = paper_mat("sheet", (0.44, 0.42, 0.36), lines=44.0)
    photo = cmat("photo", (0.24, 0.21, 0.18), 0.5)
    plinth = cmat("plinth", (0.05, 0.05, 0.045), 0.85)
    W, H, D, N = 0.476, 1.85, 0.45, 3
    TOE, T = 0.10, 0.012                                           # cokół, grubość blachy korpusu
    yb = LOCKER_BACK
    yf = yb - D                                                     # lico ramy (−Y = ku kamerze)
    x0 = -W * N * 0.5
    # korpus: boki, wieniec, dno, plecy, cokół, rama frontu
    for i in range(N + 1):
        box("body", (T, D, H - TOE), (x0 + i * W + (T * 0.5 if i == 0 else -T * 0.5 if i == N else 0.0), yb - D * 0.5, TOE + (H - TOE) * 0.5), paint)
    box("body", (W * N + 0.006, D + 0.006, 0.014), (0.0, yb - D * 0.5, H - 0.007), paint, bevel=0.004)
    box("body", (W * N, D, T), (0.0, yb - D * 0.5, TOE + T * 0.5), paint)
    box("body", (W * N, 0.008, H - TOE), (0.0, yb - 0.004, TOE + (H - TOE) * 0.5), paint)
    box("body", (W * N - 0.03, D - 0.05, TOE), (0.0, yb - D * 0.5 + 0.02, TOE * 0.5), plinth, bevel=0.002)
    RAIL = 0.035
    box("body", (W * N, 0.02, RAIL), (0.0, yf + 0.01, H - 0.014 - RAIL * 0.5), paint)
    box("body", (W * N, 0.02, RAIL + 0.01), (0.0, yf + 0.01, TOE + (RAIL + 0.01) * 0.5), paint)
    for i in range(N + 1):
        sw = 0.028 if 0 < i < N else 0.022
        sx = x0 + i * W + (sw * 0.5 if i == 0 else -sw * 0.5 if i == N else 0.0)
        box("body", (sw, 0.02, H - TOE), (sx, yf + 0.01, TOE + (H - TOE) * 0.5), paint)
    # wnętrze środkowej (otwartej): półka na czapkę, drążek, haczyki, rekwizyty
    zl, zh = TOE + RAIL + 0.01, H - 0.014 - RAIL                  # światło otworu drzwi
    xm0, xm1 = -W * 0.5 + 0.014, W * 0.5 - 0.014
    box("body", (xm1 - xm0, D - 0.03, 0.01), (0.0, yb - D * 0.5 + 0.01, 1.52), inner, bevel=0.002)
    box("body", (xm1 - xm0, 0.012, 0.03), (0.0, yf + 0.04, 1.505), inner, bevel=0.002)     # zagięta krawędź półki
    cyl("body", 0.008, xm1 - xm0, (0.0, yb - 0.2, 1.47), steel, rot=(0.0, 90.0, 0.0))
    for hx in (-0.13, 0.13):
        cyl("body", 0.005, 0.06, (hx, yb - 0.035, 1.38), steel, rot=(90.0, 0.0, 0.0))
        cyl("body", 0.005, 0.025, (hx, yb - 0.065, 1.39), steel)
    cyl("body", 0.005, 0.06, (xm1 - 0.03, yb - 0.25, 1.30), steel, rot=(0.0, 90.0, 0.0))
    prop("body", "art_src/gear/backpack.glb", 0.56, (-0.03, yb - 0.17, 0.78), rot_z=180.0, faces=5000)
    prop("body", "art_src/world/polyhaven/old_gas_mask.glb", 0.42, (xm1 - 0.07, yb - 0.26, 0.86), rot_z=-90.0)
    prop("body", "art_src/clothes/male_scav_boots.glb", 0.25, (0.02, yb - 0.24, TOE + T), rot_z=-6.0, faces=6000, gap=0.03)
    prop("body", "art_src/gear/canteen.glb", 0.2, (0.11, yb - 0.2, 1.525), rot_z=20.0)
    prop("body", "art_src/gear/pouch.glb", 0.12, (-0.12, yb - 0.15, 1.525), rot_z=-10.0)
    # drzwi: płyta z zagiętymi brzegami, żaluzje u góry i u dołu, zamek z kłódką, wizytówka, numer szablonem. Skrajne na lewym zawiasie,
    # środkowa na prawym, otwarta na 160° — leży prawie płasko na prawej szafce: nie zasłania wnętrza z bliskiej kamery R1 ani lewych drzwi
    # (kartka stanu R4), a wewnętrzna strona z grafikiem i zdjęciami patrzy w kamerę.
    DW, DH, DT = W - 0.034, zh - zl - 0.006, 0.022
    for i, (g, num, ang, lock, s) in enumerate((("door_l", "06", 0.0, True, 1.0), ("door_m", "07", 160.0, False, -1.0),
                                                ("door_r", "08", 0.0, True, 1.0))):
        hx = x0 + i * W + (0.014 if i == 0 else 0.017) if s > 0 else x0 + (i + 1) * W - 0.017
        pivot(g, (hx, yf - 0.002, zl + 0.003), ang)
        cx, fy = s * DW * 0.5, -DT * 0.5                            # środek płyty w układzie zawiasu; lico na y = −DT
        box(g, (DW, DT, DH), (cx, fy, DH * 0.5), paint, bevel=0.004)
        box(g, (DW - 0.06, 0.012, DH - 0.06), (cx, 0.006, DH * 0.5), inner, bevel=0.002)     # od wewnątrz: płaszcz
        box(g, (0.05, 0.016, DH - 0.12), (s * (DW - 0.06), 0.015, DH * 0.5), inner, bevel=0.002)   # usztywnienie przy zamku
        for zc in (DH - 0.17, 0.17):                                # żaluzje: ciemne szczeliny pod skośnymi listkami
            for k in range(6):
                z = zc + (k - 2.5) * 0.022
                box(g, (DW - 0.16, 0.002, 0.009), (cx, -DT - 0.0003, z), slot, bevel=0.0)
                box(g, (DW - 0.16, 0.006, 0.012), (cx, -DT - 0.003, z + 0.004), paint, bevel=0.0015, segs=2, rot=(-35.0, 0.0, 0.0))
        for z in (0.12, DH * 0.5, DH - 0.12):                       # zawiasy na krawędzi
            cyl(g, 0.0065, 0.07, (0.0, -DT * 0.5, z), steel)
        zx = s * (DW - 0.045)
        box(g, (0.05, 0.004, 0.16), (zx, -DT - 0.002, DH * 0.52), steel, bevel=0.0015)           # szyld zamka
        box(g, (0.022, 0.026, 0.11), (zx, -DT - 0.016, DH * 0.52), steel, bevel=0.004)           # podnoszony uchwyt
        box(g, (0.016, 0.012, 0.03), (zx, -DT - 0.008, DH * 0.52 - 0.11), steel, bevel=0.002)    # skobel
        if lock:
            box(g, (0.042, 0.018, 0.05), (zx, -DT - 0.024, DH * 0.52 - 0.15), brass, bevel=0.005)
            ring(g, 0.012, 0.0028, (zx, -DT - 0.018, DH * 0.52 - 0.122), steel, rot=(0.0, 90.0, 0.0))
        box(g, (0.11, 0.004, 0.06), (cx, -DT - 0.002, DH - 0.31), steel, bevel=0.0015)            # ramka wizytówki
        box(g, (0.096, 0.002, 0.046), (cx, -DT - 0.0045, DH - 0.31), card, bevel=0.0)
        text(g, num, 0.075, (cx, -DT - 0.0006, DH - 0.43), stencil)
    # kartki: grafik i zdjęcia od wewnątrz otwartych drzwi, zdjęcie na plecach szafki nad drążkiem
    box("door_m", (0.21, 0.002, 0.29), (-DW * 0.45, 0.0135, DH * 0.62), sheet, bevel=0.0)
    box("door_m", (0.09, 0.002, 0.12), (-DW * 0.66, 0.0135, DH * 0.36), photo, bevel=0.0, rot=(0.0, 6.0, 0.0))
    box("door_m", (0.08, 0.002, 0.105), (-DW * 0.34, 0.0135, DH * 0.34), photo, bevel=0.0, rot=(0.0, -4.0, 0.0))
    box("body", (0.08, 0.002, 0.105), (0.1, yb - 0.0095, 1.36), photo, bevel=0.0, rot=(0.0, -4.0, 0.0))
    return [_join(g) for g in ("body", "door_l", "door_m", "door_r")]


def build_locker_bench():
    """Ławka szatniowa 1,2 m: trzy deski na stalowej ramie, półka na buty z prętów, na ławce złożony ręcznik i manierka, pod nią buty."""
    wood = tile_mat("wood", "wood_table_worn", tile=1.2, tint=(0.74, 0.68, 0.6))
    frame = tile_mat("frame", "green_metal_rust", tile=0.9, tint=(0.7, 0.72, 0.64), rough_k=1.1)
    steel = cmat("steel", (0.4, 0.39, 0.36), 0.45, 0.9)
    towel = tile_mat("towel", "denim_fabric", tile=0.25, tint=(1.05, 1.1, 0.68), nor=0.8, mono=True)      # wojskowy ręcznik: splot tkaniny, oliwka
    L, SD, SH = 1.2, 0.36, 0.45
    yc = 0.0
    for k in range(3):                                           # deski siedziska ze szczeliną
        box("body", (L, SD / 3 - 0.012, 0.028), (0.0, yc + (k - 1) * SD / 3, SH - 0.014), wood, bevel=0.004)
    for sx in (-L * 0.5 + 0.08, L * 0.5 - 0.08):                 # nogi z kątownika: dwie nogi, poprzeczki, stopki
        for sy in (-SD * 0.5 + 0.03, SD * 0.5 - 0.03):
            box("body", (0.035, 0.035, SH - 0.028), (sx, yc + sy, (SH - 0.028) * 0.5), frame, bevel=0.002)
            box("body", (0.05, 0.05, 0.008), (sx, yc + sy, 0.004), steel, bevel=0.002)
        box("body", (0.03, SD - 0.04, 0.035), (sx, yc, SH - 0.045), frame, bevel=0.002)
        box("body", (0.03, SD - 0.04, 0.025), (sx, yc, 0.14), frame, bevel=0.002)
    box("body", (L - 0.16, 0.03, 0.035), (0.0, yc + SD * 0.5 - 0.03, SH - 0.045), frame, bevel=0.002)
    for k in range(4):                                           # półka na buty z prętów
        cyl("body", 0.007, L - 0.19, (0.0, yc + (k - 1.5) * 0.08, 0.15), steel, rot=(0.0, 90.0, 0.0))
    prop("body", "art_src/clothes/male_scav_boots.glb", 0.25, (0.3, yc - 0.02, 0.157), rot_z=8.0, faces=6000, gap=0.04)
    box("body", (0.34, 0.24, 0.035), (-0.32, yc - 0.01, SH + 0.0175), towel, bevel=0.012, segs=4)
    box("body", (0.33, 0.23, 0.03), (-0.315, yc - 0.005, SH + 0.05), towel, bevel=0.012, segs=4, rot=(0.0, 0.0, 4.0))
    prop("body", "art_src/gear/canteen.glb", 0.2, (0.05, yc + 0.05, SH), rot_z=-25.0)
    return [_join("body")]


# ------------------------------------------------------------------ stół konserwacji

CLEAN_BACK = 0.52                                                # tył stołu (z = −6,3 px w Godocie; bryła z Meshy sięgała −6,87 z płótnem)


def build_clean_bench():
    """Stół konserwacji 1,75 m: dębowa rama na kantówkach, blat obity blachą z zagiętą krawędzią, półka z desek. Na blacie płótno
    z rozłożonym M-83 (model broni z gry: karabin, obok magazynek i zamek), wyciory, szczotki, oliwiarki i puszki, narzędzia, imadło
    i lampka na ramieniu; pod blatem skrzynka luf i kanister. Rekwizyty ze skanów Poly Haven w naturalnej skali."""
    oak = tile_mat("oak", "wood_table_worn", tile=1.3, tint=(0.56, 0.52, 0.47))
    plank = tile_mat("plank", "wood_table_worn", tile=0.9, tint=(0.62, 0.58, 0.52), rough_k=1.1)
    sheet = tile_mat("sheet", "rusty_metal_sheet", tile=0.8, tint=(0.48, 0.48, 0.46), rough_k=0.9)
    canvas = tile_mat("canvas", "denim_fabric", tile=0.3, tint=(0.95, 0.86, 0.64), nor=0.7, mono=True)
    rag = tile_mat("rag", "denim_fabric", tile=0.2, tint=(1.3, 1.25, 1.1), nor=0.9, mono=True)
    steel = cmat("steel", (0.45, 0.44, 0.42), 0.38, 0.9)
    brass = cmat("brass", (0.6, 0.45, 0.22), 0.35, 0.9)
    bristle = cmat("bristle", (0.08, 0.07, 0.06), 0.9)
    W, D, TOP = 1.75, 0.75, 0.78
    yb = CLEAN_BACK
    yc = yb - D * 0.5
    L = 0.075
    for sx in (-1, 1):                                            # nogi, oskrzynia, półka na listwach
        for sy in (-1, 1):
            box("body", (L, L, TOP - 0.05), (sx * (W * 0.5 - 0.07), yc + sy * (D * 0.5 - 0.06), (TOP - 0.05) * 0.5), oak, bevel=0.005)
        box("body", (0.035, D - 0.12, 0.11), (sx * (W * 0.5 - 0.07), yc, TOP - 0.05 - 0.055), oak, bevel=0.004)
        box("body", (0.035, D - 0.12, 0.06), (sx * (W * 0.5 - 0.07), yc, 0.2), oak, bevel=0.004)
    for sy in (-1, 1):
        box("body", (W - 0.2, 0.035, 0.11), (0.0, yc + sy * (D * 0.5 - 0.06), TOP - 0.05 - 0.055), oak, bevel=0.004)
        box("body", (W - 0.2, 0.04, 0.05), (0.0, yc + sy * (D * 0.5 - 0.075), 0.205), oak, bevel=0.004)
    for k in range(5):
        box("body", (W - 0.22, (D - 0.18) / 5 - 0.012, 0.022), (0.0, yc + (k - 2) * (D - 0.18) / 5, 0.241), plank, bevel=0.003)
    box("body", (W, D, 0.045), (0.0, yc, TOP - 0.0255), oak, bevel=0.006)
    box("body", (W + 0.006, D + 0.006, 0.003), (0.0, yc, TOP - 0.0015), sheet, bevel=0.0008, segs=1)
    box("body", (W + 0.006, 0.003, 0.05), (0.0, yc - D * 0.5 - 0.003, TOP - 0.025), sheet, bevel=0.0008, segs=1)   # zagięcie blachy na froncie
    box("body", (W - 0.1, 0.03, 0.03), (0.0, yb - 0.03, TOP + 0.015), steel, bevel=0.002)                      # listwa z tyłu (wyciory nie spadają)
    # płótno i stojak do czyszczenia z dwóch klocków z wycięciem: karabin bokiem do kamery nad blatem, obok magazynek i zamek
    box("body", (0.98, 0.42, 0.004), (-0.18, yc - 0.03, TOP + 0.002), canvas, bevel=0.0015, segs=2, rot=(0.0, 0.0, -2.0))
    # karabin (model z gry, x od −0,35 do 0,53 m) chwytem na płótnie, kolba i łoże na klockach; magazynek i zamek obok
    GX = -0.25                                                    # przesunięcie: x świata = x broni − 0,09 − 0,16
    for gx, h in ((-0.29, 0.028), (0.27, 0.092)):                 # spód kolby i łoża nad spodem chwytu
        cx = gx + GX
        box("body", (0.05, 0.11, h - 0.012), (cx, yc + 0.02, TOP + 0.004 + (h - 0.012) * 0.5), plank, bevel=0.003)
        for sy in (-1, 1):                                        # policzki wycięcia V
            box("body", (0.05, 0.025, 0.035), (cx, yc + 0.02 + sy * 0.032, TOP + 0.004 + h - 0.004), plank, bevel=0.003,
                rot=(sy * 30.0, 0.0, 0.0))
    prop("body", "prototype/art/char3d/gun_m83.glb", None, (-0.16, yc + 0.02, TOP + 0.004), rot_z=0.0, faces=9000,
         parts={"__mag": (0.05, -0.19), "__bolt": (0.22, -0.23)})
    for k, (dx, ln, mat) in enumerate(((0.0, 0.92, steel), (0.03, 0.88, brass))):        # wyciory na płótnie
        cyl("body", 0.0042, ln, (0.12 + dx, yc - 0.2 + k * 0.02, TOP + 0.0045), mat, rot=(0.0, 90.0, 6.0), n=10, bevel=0.0)
    # puszka ze szczotkami i wyciorem: pionowe, czytelne z kamery na wysokości blatu
    cyl("body", 0.045, 0.13, (0.58, yb - 0.3, TOP + 0.065), sheet, n=20, bevel=0.002)
    cyl("body", 0.041, 0.004, (0.58, yb - 0.3, TOP + 0.12), bristle, n=20, bevel=0.0)
    for k, (dx, dy, tilt) in enumerate(((-0.015, 0.01, 8.0), (0.018, -0.008, -10.0), (0.0, 0.02, 3.0), (0.02, 0.018, 14.0))):
        a = math.radians(tilt)
        if k < 3:
            cyl("body", 0.007, 0.22, (0.58 + dx + math.sin(a) * 0.11, yb - 0.3 + dy, TOP + 0.13 + 0.11), plank, rot=(0.0, tilt, 0.0), n=10)
            cyl("body", 0.012, 0.06, (0.58 + dx + math.sin(a) * 0.25, yb - 0.3 + dy, TOP + 0.13 + 0.25), bristle, rot=(0.0, tilt, 0.0), n=12)
        else:
            cyl("body", 0.004, 0.5, (0.58 + dx + math.sin(a) * 0.25, yb - 0.3 + dy, TOP + 0.13 + 0.24), steel, rot=(0.0, tilt, 0.0), n=8, bevel=0.0)
    prop("body", "art_src/world/polyhaven/oil_tin.glb", None, (0.52, yb - 0.16, TOP), rot_z=20.0, faces=2500)
    prop("body", "art_src/world/polyhaven/small_oil_can_01.glb", None, (0.66, yb - 0.24, TOP), rot_z=-60.0, faces=2500)
    prop("body", "art_src/world/polyhaven/lubricant_spray.glb", None, (0.4, yb - 0.12, TOP), rot_z=0.0, faces=2500, tint=(0.55, 0.52, 0.42))
    prop("body", "art_src/world/polyhaven/cleaner_tin_01.glb", None, (0.75, yb - 0.12, TOP), rot_z=35.0, faces=2500)
    prop("body", "art_src/world/polyhaven/screwdrivers_02.glb", None, (0.42, yc - 0.27, TOP), rot_z=80.0, faces=3000)
    prop("body", "art_src/world/polyhaven/tongue_groove_pliers.glb", None, (0.62, yc - 0.05, TOP), rot_z=-30.0, faces=2500)
    prop("body", "art_src/world/polyhaven/measuring_tape_01.glb", None, (0.25, yb - 0.12, TOP), rot_z=15.0, faces=1500)
    prop("body", "art_src/world/polyhaven/bench_vice_01.glb", None, (-W * 0.5 + 0.17, yc - 0.12, TOP), rot_z=0.0, faces=5000)
    prop("body", "art_src/world/polyhaven/desk_lamp_arm_01.glb", None, (-0.62, yb - 0.08, TOP), rot_z=200.0, faces=4000,
         tint=(0.22, 0.27, 0.2))                                                          # lampka w oliwkowym lakierze, nie pomarańczowa
    box("body", (0.2, 0.16, 0.03), (0.86, yc + 0.06, TOP + 0.015), rag, bevel=0.012, segs=4, rot=(0.0, 0.0, 22.0))      # szmaty
    box("body", (0.16, 0.12, 0.022), (0.82, yc + 0.02, TOP + 0.04), rag, bevel=0.01, segs=4, rot=(4.0, -3.0, -15.0))
    # pod blatem: skrzynka na lufy i kanister z olejem
    prop("body", "art_src/world/polyhaven/wooden_military_crate.glb", 0.7, (-0.35, yc + 0.02, 0.252), fit="x", rot_z=0.0, faces=3000)
    prop("body", "art_src/world/polyhaven/metal_jerrycan.glb", None, (0.45, yc + 0.03, 0.252), rot_z=-90.0, faces=3000,
         tint=(0.42, 0.5, 0.3))
    return [_join("body")]


MODELS = {
    "clean_bench": build_clean_bench,
    "locker_row": build_locker_row,
    "locker_bench": build_locker_bench,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in MODELS.items():
        if ONLY and name not in ONLY:
            continue
        reset()
        objs = fn()
        bake_and_export(name, objs)
    print("DONE-FURNITURE")


main()
