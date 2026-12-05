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
import random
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


def stripe_mat(name, a=(0.72, 0.52, 0.04), b=(0.025, 0.025, 0.022), period=0.09):
    """Ukośne pasy ostrzegawcze (żółte i czarne) na mapie tile; `period` — metry na parę pasów."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes["Principled BSDF"]
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "tile"
    w = nt.nodes.new("ShaderNodeTexWave")
    w.wave_type = "BANDS"
    w.bands_direction = "DIAGONAL"
    w.wave_profile = "SAW"
    w.inputs["Scale"].default_value = 2.0 * math.pi / (10.0 * period)
    w.inputs["Distortion"].default_value = 0.0
    nt.links.new(uv.outputs["UV"], w.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = "CONSTANT"
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (*a, 1.0)
    ramp.color_ramp.elements[1].position = 0.5
    ramp.color_ramp.elements[1].color = (*b, 1.0)
    nt.links.new(w.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bs.inputs["Base Color"])
    bs.inputs["Roughness"].default_value = 0.7
    m["metal"] = 0.0
    return m


def glass_mat(name, rgb, alpha, rough=0.08):
    """Szkło albo płyn (formalina): półprzezroczysty materiał bez wypieku — węzły grup `glass*` idą do GLB z własnym materiałem."""
    m = cmat(name, rgb, rough, 0.0)
    m.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = alpha
    try:
        m.surface_render_method = "BLENDED"
    except AttributeError:
        m.blend_method = "BLEND"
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


def prop(group, path, height, loc, rot_z=0.0, fit="z", tint=None, faces=3000, gap=None, rot=None, parts=None, turn=None):
    """Rekwizyt z GLB: złączony, przeskalowany do `height` (m) wzdłuż osi `fit` (None — skala źródła: skany Poly Haven i bronie gry
    są w metrach), podstawą (środek x/y, dół z) w `loc`, uproszczony do ok. `faces` ścian. Jego własne UV staje się mapą „tile”
    (tekstura rekwizytu idzie do wypieku bez zmian).
    `rot` (stopnie x, y, z): obrót źródła przed pomiarem (np. karabin położony na boku). `parts`: {fragment nazwy węzła: (dx, dy)} —
    część rozłożonej broni odsunięta o tyle metrów po obrocie i opuszczona na wspólny spód (magazynek, zamek obok karabinu).
    `turn`: {fragment nazwy węzła: (punkt, oś, stopnie)} — część obrócona wokół punktu źródła (pokrętło imadła).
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
        tu = next((v for key, v in (turn or {}).items() if key in o.name), None)
        if tu is not None:
            at = Matrix.Translation(tu[0])
            me.transform(at @ Matrix.Rotation(math.radians(tu[2]), 4, tu[1]) @ at.inverted())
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


def vice(loc, faces):
    """Imadło (skan Poly Haven) podstawą na blacie. W skanie drążek pokrętła zwisa 8,6 cm poniżej podstawy (imadło na krawędzi stołu) —
    postawione najniższym punktem wisiało nad blatem. Drążek odchylony w lewo (70° od pionu), środek podstawy w `loc` x."""
    ob = prop("body", "art_src/world/polyhaven/bench_vice_01.glb", None, loc, faces=faces,
              turn={"vice_bar": ((-0.002, 0.0, 0.0775), "Y", 70.0)})
    base = [v.co.x for v in ob.data.vertices if v.co.z < 0.01]
    ob.location.x -= (min(base) + max(base)) * 0.5
    return ob


def cut(group, path, width, lo_b, hi_b, faces=12000):
    """Wycinek bryły z Meshy (maszyna albo aparatura, której nie ma w skanach CC0): źródło przeskalowane jak dawny model stanowiska
    (szerokość `width` m, środek x i y, spód z = 0 — ten sam układ co `prep_items3d.py`), z niego zostają tylko ściany w całości
    wewnątrz pudełka `lo_b`–`hi_b` (m), uproszczone do ok. `faces`. Tekstura źródła idzie do wypieku jak u rekwizytu."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, path))
    new = [o for o in bpy.data.objects if o not in before]
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    mats = []
    for o in new:
        if o.type != "MESH":
            continue
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        me.transform(o.matrix_world)
        if me.uv_layers:
            me.uv_layers[0].name = "tile"
            while len(me.uv_layers) > 1:
                me.uv_layers.remove(me.uv_layers[1])
        base = len(mats)
        mats += list(me.materials)
        tmp = bmesh.new()
        tmp.from_mesh(me)
        for f in tmp.faces:
            f.material_index += base
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
    for o in new:
        bpy.data.objects.remove(o)
    bm.verts.ensure_lookup_table()
    co = np.array([v.co[:] for v in bm.verts])
    lo, hi = co.min(axis=0), co.max(axis=0)
    k = width / (hi[0] - lo[0])
    co = (co - np.array([(lo[0] + hi[0]) * 0.5, (lo[1] + hi[1]) * 0.5, lo[2]])) * k
    for v, c in zip(bm.verts, co):
        v.co = Vector(c)
    inside = np.all((co >= np.array(lo_b)) & (co <= np.array(hi_b)), axis=1)
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.nonzero(~inside)[0]], context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    me = bpy.data.meshes.new("cut")
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        if m is not None and "metal" not in m:
            m["metal"] = 0.0
        me.materials.append(m)
    ob = bpy.data.objects.new(group, me)
    bpy.context.scene.collection.objects.link(ob)
    if len(me.polygons) > faces:
        dec = ob.modifiers.new("dec", "DECIMATE")
        dec.ratio = faces / float(len(me.polygons))
    GROUPS.setdefault(group, []).append(ob)
    return ob


def blob(group, size, loc, mat, seed, rot=None):
    """Bryła o nieregularnym obrysie (preparat w słoju): ikosfera z kilkoma wybrzuszeniami, półosie `size` (m)."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0)
    ob = bpy.context.active_object
    me = ob.data
    bpy.data.objects.remove(ob)
    rng = random.Random(seed)
    lobes = [(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized(), rng.uniform(0.2, 0.5)) for _ in range(5)]
    for v in me.vertices:
        n = v.co.normalized()
        r = 1.0 + sum(a * max(0.0, n.dot(d)) ** 3 for d, a in lobes)
        v.co = Vector((n.x * size[0] * r, n.y * size[1] * r, n.z * size[2] * r))
    _box_uv(me, loc)
    return _obj(group, me, loc, mat, rot, 0.0, 1)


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
    glass = [o for o in objs if o.name.startswith("glass")]      # szyby i płyn: bez atlasu i wypieku, z własnym materiałem
    objs = [o for o in objs if o not in glass]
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
    for ob in glass:
        ob.data.transform(Matrix.Scale(k, 4))
        ob.location = ob.location * k
        tris += sum(len(p.vertices) - 2 for p in ob.data.polygons)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs + glass:
        ob.select_set(True)
    path = os.path.join(OUT, name + ".glb")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=False, export_yup=True,
                              export_image_format="JPEG", export_jpeg_quality=90, export_animations=False)
    print("SAVED", name, os.path.getsize(path) // 1024, "kB", tris, "tris", [o.name for o in objs + glass])


# ------------------------------------------------------------------ szafki osobiste

LOCKER_BACK = 3.73 * PX                                          # tył rzędu szafek z Meshy (z = −3,73 px w Godocie)
BOOTS_H = 0.21                                                   # m — para butów w szafce i pod ławką (model ciała MPFB 1,85 m dawał 0,26 m wys.
                                                                 # i 0,30 m dł. — przy szafce wyglądały za duże; teraz ok. 0,25 m dł.)
LOCKER_W, LOCKER_N = 0.476, 4                                    # szerokość szafki [m] i liczba szafek (I6: po jednej na gracza)


def build_locker_row():
    """Rząd czterech szafek wojskowych 1,9 × 1,85 m z blachy malowanej na oliwkowo (WORKSHOP_HANDS_PLAN.md I6: po jednej na gracza P1–P4):
    żaluzje, zamki, wizytówki z numerami 06–09 (kryptonim gracza dokłada gra, station_state3d.gd). Wszystkie zamknięte — gra otwiera szafkę
    gracza, który przy niej pracuje. W każdej półka, drążek i haczyki; drobiazgi tylko ze skanów (LOCKER_PLAN.md L0: bez modeli z art_src/gear).
    Drzwi to osobne węzły `door_0` … `door_3`, wszystkie na lewym zawiasie."""
    paint = tile_mat("paint", "green_metal_rust", tile=1.1, tint=(0.82, 0.84, 0.74), rough_k=1.1)
    inner = tile_mat("inner", "green_metal_rust", tile=0.8, tint=(0.74, 0.76, 0.66), rough_k=1.2)
    slot = cmat("slot", (0.015, 0.015, 0.014), 0.95)
    steel = cmat("steel", (0.42, 0.41, 0.38), 0.42, 0.9)
    stencil = cmat("stencil", (0.72, 0.7, 0.6), 0.85)
    card = paper_mat("card", (0.8, 0.76, 0.62), lines=26.0)
    sheet = paper_mat("sheet", (0.44, 0.42, 0.36), lines=44.0)
    photo = cmat("photo", (0.24, 0.21, 0.18), 0.5)
    plinth = cmat("plinth", (0.05, 0.05, 0.045), 0.85)
    W, H, D, N = LOCKER_W, 1.85, 0.45, LOCKER_N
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
    # wnętrza: półka na czapkę, drążek, haczyki; drobiazgi ze skanów
    zl, zh = TOE + RAIL + 0.01, H - 0.014 - RAIL                  # światło otworu drzwi
    for i in range(N):
        xc = x0 + (i + 0.5) * W
        xm0, xm1 = xc - W * 0.5 + 0.014, xc + W * 0.5 - 0.014
        box("body", (xm1 - xm0, D - 0.03, 0.01), (xc, yb - D * 0.5 + 0.01, 1.52), inner, bevel=0.002)
        box("body", (xm1 - xm0, 0.012, 0.03), (xc, yf + 0.04, 1.505), inner, bevel=0.002)     # zagięta krawędź półki
        cyl("body", 0.008, xm1 - xm0, (xc, yb - D * 0.5, 1.47), steel, rot=(0.0, 90.0, 0.0))    # na środku głębi — kurtki bokiem (L3)
        for hx in (-0.13, 0.13):
            cyl("body", 0.005, 0.06, (xc + hx, yb - 0.035, 1.38), steel, rot=(90.0, 0.0, 0.0))
            cyl("body", 0.005, 0.025, (xc + hx, yb - 0.065, 1.39), steel)
    xc = [x0 + (i + 0.5) * W for i in range(N)]
    # LOCKER_PLAN.md L0: tylko skany Poly Haven i bryły — maska na półce w szafkach P1 i P3, buty na dnie w P2 i P4, zdjęcia na plecach
    for i in range(N):                                              # buty na dnie każdej szafki (dolna połowa nie jest pusta)
        prop("body", "art_src/clothes/male_scav_boots.glb", BOOTS_H, (xc[i] + 0.02 * (1 - 2 * (i % 2)), yb - 0.25, TOE + T), rot_z=-6.0 + 9.0 * (i % 2), faces=6000, gap=0.025)
    for i in range(N):
        box("body", (0.08, 0.002, 0.105), (xc[i] + 0.1 - 0.05 * (i % 2), yb - 0.0095, 1.2 + 0.03 * (i % 2)), photo, bevel=0.0, rot=(0.0, -4.0 + 7.0 * (i % 2), 0.0))
    # LOCKER_PLAN.md L3: kurtki na wieszakach wstawia gra (station_state3d.gd `_hang_jackets`, art/items3d/hung_*.glb z tools/hang_garments.py) —
    # w atlasie szafki tekstura kurtki była rozmyta; tu tylko drążek (wyżej), buty i zdjęcia
    # drzwi: płyta z zagiętymi brzegami, żaluzje u góry i u dołu, zamek, wizytówka, numer szablonem; lewy zawias, wszystkie zamknięte
    DW, DH, DT = W - 0.034, zh - zl - 0.006, 0.022
    for i in range(N):
        g, num = "door_%d" % i, "%02d" % (6 + i)
        hx = x0 + i * W + (0.014 if i == 0 else 0.017)
        pivot(g, (hx, yf - 0.002, zl + 0.003), 0.0)
        cx, fy = DW * 0.5, -DT * 0.5                                 # środek płyty w układzie zawiasu; lico na y = −DT
        box(g, (DW, DT, DH), (cx, fy, DH * 0.5), paint, bevel=0.004)
        box(g, (DW - 0.06, 0.012, DH - 0.06), (cx, 0.006, DH * 0.5), inner, bevel=0.002)     # od wewnątrz: płaszcz
        box(g, (0.05, 0.016, DH - 0.12), (DW - 0.06, 0.015, DH * 0.5), inner, bevel=0.002)   # usztywnienie przy zamku
        for zc in (DH - 0.17, 0.17):                                # żaluzje: ciemne szczeliny pod skośnymi listkami
            for k in range(6):
                z = zc + (k - 2.5) * 0.022
                box(g, (DW - 0.16, 0.002, 0.009), (cx, -DT - 0.0003, z), slot, bevel=0.0)
                box(g, (DW - 0.16, 0.006, 0.012), (cx, -DT - 0.003, z + 0.004), paint, bevel=0.0015, segs=2, rot=(-35.0, 0.0, 0.0))
        for z in (0.12, DH * 0.5, DH - 0.12):                       # zawiasy na krawędzi
            cyl(g, 0.0065, 0.07, (0.0, -DT * 0.5, z), steel)
        zx = DW - 0.045
        box(g, (0.05, 0.004, 0.16), (zx, -DT - 0.002, DH * 0.52), steel, bevel=0.0015)           # szyld zamka
        box(g, (0.022, 0.026, 0.11), (zx, -DT - 0.016, DH * 0.52), steel, bevel=0.004)           # podnoszony uchwyt
        box(g, (0.016, 0.012, 0.03), (zx, -DT - 0.008, DH * 0.52 - 0.11), steel, bevel=0.002)    # skobel
        box(g, (0.11, 0.004, 0.06), (cx, -DT - 0.002, DH - 0.31), steel, bevel=0.0015)            # ramka wizytówki
        box(g, (0.096, 0.002, 0.046), (cx, -DT - 0.0045, DH - 0.31), card, bevel=0.0)
        text(g, num, 0.075, (cx, -DT - 0.0006, DH - 0.43), stencil)
    for i in range(N):                                              # grafik od wewnątrz drzwi każdej szafki
        box("door_%d" % i, (0.21, 0.002, 0.29), (DW * 0.5, 0.0135, DH * 0.7), sheet, bevel=0.0, rot=(0.0, 2.0 - 4.0 * (i % 2), 0.0))
    return [_join(g) for g in ["body"] + ["door_%d" % i for i in range(N)]]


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
    prop("body", "art_src/clothes/male_scav_boots.glb", BOOTS_H, (0.3, yc - 0.02, 0.157), rot_z=8.0, faces=6000, gap=0.035)
    box("body", (0.34, 0.24, 0.035), (-0.32, yc - 0.01, SH + 0.0175), towel, bevel=0.012, segs=4)
    box("body", (0.33, 0.23, 0.03), (-0.315, yc - 0.005, SH + 0.05), towel, bevel=0.012, segs=4, rot=(0.0, 0.0, 4.0))
    prop("body", "art_src/gear/canteen.glb", 0.2, (0.05, yc + 0.05, SH), rot_z=-25.0)
    return [_join("body")]


# ------------------------------------------------------------------ stół konserwacji

CLEAN_BACK = 0.52                                                # tył stołu (z = −6,3 px w Godocie; bryła z Meshy sięgała −6,87 z płótnem)


def build_clean_bench():
    """Stół konserwacji 1,75 m: dębowa rama na kantówkach, blat obity blachą z zagiętą krawędzią, półka z desek. Na blacie płótno
    z kołyską na broń (od I1 bez wtopionego karabinu — leży tam broń gracza, station_state3d.gd), wyciory, szczotki, oliwiarki i puszki, narzędzia, imadło
    i lampka na ramieniu; pod blatem skrzynka luf i kanister. Rekwizyty ze skanów Poly Haven w naturalnej skali."""
    oak = tile_mat("oak", "wood_table_worn", tile=1.3, tint=(0.56, 0.52, 0.47))
    plank = tile_mat("plank", "wood_table_worn", tile=0.9, tint=(0.62, 0.58, 0.52), rough_k=1.1)
    sheet = tile_mat("sheet", "rusty_metal_sheet", tile=0.8, tint=(0.48, 0.48, 0.46), rough_k=0.9)
    canvas = tile_mat("canvas", "denim_fabric", tile=0.3, tint=(0.3, 0.29, 0.24), nor=0.7, mono=True)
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
    # (płótno sięga od imadła po szczotki: na nim leżą rozłożone podzespoły, clean_table.gd `CANVAS`)
    box("body", (1.02, 0.52, 0.004), (-0.09, yc - 0.07, TOP + 0.002), canvas, bevel=0.0015, segs=2)
    # karabin (model z gry, x od −0,35 do 0,53 m) chwytem na płótnie, kolba i łoże na klockach; magazynek i zamek obok
    GX = -0.25                                                    # przesunięcie: x świata = x broni − 0,09 − 0,16
    for gx, h in ((-0.29, 0.028), (0.27, 0.092)):                 # spód kolby i łoża nad spodem chwytu
        cx = gx + GX
        box("body", (0.05, 0.11, h - 0.012), (cx, yc + 0.02, TOP + 0.004 + (h - 0.012) * 0.5), plank, bevel=0.003)
        for sy in (-1, 1):                                        # policzki wycięcia V
            box("body", (0.05, 0.025, 0.035), (cx, yc + 0.02 + sy * 0.032, TOP + 0.004 + h - 0.004), plank, bevel=0.003,
                rot=(sy * 30.0, 0.0, 0.0))
    # Bez wtopionego karabinu (WORKSHOP_HANDS_PLAN.md I1): w kołysce leży broń gracza, który pracuje przy stole — z jego montażem,
    # rozładowana, przy czyszczeniu rozłożona (clean_table.gd; podstawa broni w (−0,16, yc + 0,02, TOP + 0,004)).
    # narzędzia czyszczenia — osobne węzły, które clean_table.gd podnosi z blatu (SERVICE_WORK_PLAN.md E1); początek węzła w roboczym końcu
    # (wycior: czubek z mosiężną szczotką, szczotka: włosie, szmatka: środek spodu, oliwiarka: środek podstawy, dzióbek w −x), trzonki w +x
    yf = yc - D * 0.5
    pivot("tool_rod", (-0.2, yf + 0.04, TOP + 0.0075))
    cyl("tool_rod", 0.0045, 0.5, (0.27, 0.0, 0.0), steel, rot=(0.0, 90.0, 0.0), n=12, bevel=0.0)
    cyl("tool_rod", 0.0075, 0.045, (0.0225, 0.0, 0.0), brass, rot=(0.0, 90.0, 0.0), n=14, bevel=0.0015)
    cyl("tool_rod", 0.0125, 0.1, (0.57, 0.0, 0.0), plank, rot=(0.0, 90.0, 0.0), n=14, bevel=0.004)
    pivot("tool_brush", (0.52, yc - 0.08, TOP + 0.008))
    box("tool_brush", (0.042, 0.016, 0.016), (0.0, 0.0, 0.0), bristle, bevel=0.002)
    box("tool_brush", (0.17, 0.014, 0.008), (0.065, 0.0, 0.01), plank, bevel=0.003)
    pivot("tool_rag", (0.5, yc - 0.18, TOP))
    box("tool_rag", (0.12, 0.085, 0.012), (0.0, 0.0, 0.006), rag, bevel=0.005, segs=4, rot=(0.0, 0.0, 8.0))
    box("tool_rag", (0.085, 0.07, 0.01), (0.008, 0.006, 0.016), rag, bevel=0.004, segs=4, rot=(0.0, 2.0, -14.0))
    pivot("tool_oiler", (0.68, yc + 0.03, TOP))
    prop("tool_oiler", "art_src/world/polyhaven/small_oil_can_01.glb", None, (0.0, 0.0, 0.0), rot_z=180.0, faces=2500)
    cyl("body", 0.0042, 0.62, (0.2, yf + 0.018, TOP + 0.0045), brass, rot=(0.0, 90.0, 0.0), n=10, bevel=0.0)          # zapasowy wycior przy krawędzi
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
    prop("body", "art_src/world/polyhaven/lubricant_spray.glb", None, (0.4, yb - 0.12, TOP), rot_z=0.0, faces=2500, tint=(0.55, 0.52, 0.42))
    prop("body", "art_src/world/polyhaven/cleaner_tin_01.glb", None, (0.75, yb - 0.12, TOP), rot_z=35.0, faces=2500)
    prop("body", "art_src/world/polyhaven/screwdrivers_02.glb", None, (0.66, yc - 0.24, TOP), rot_z=80.0, faces=3000)
    prop("body", "art_src/world/polyhaven/tongue_groove_pliers.glb", None, (0.78, yc - 0.12, TOP), rot_z=-30.0, faces=2500)
    prop("body", "art_src/world/polyhaven/measuring_tape_01.glb", None, (0.25, yb - 0.12, TOP), rot_z=15.0, faces=1500)
    vice((-W * 0.5 + 0.17, yc - 0.12, TOP), 5000)
    prop("body", "art_src/world/polyhaven/desk_lamp_arm_01.glb", None, (-0.62, yb - 0.08, TOP), rot_z=200.0, faces=4000,
         tint=(0.22, 0.27, 0.2))                                                          # lampka w oliwkowym lakierze, nie pomarańczowa
    box("body", (0.2, 0.16, 0.03), (0.86, yc + 0.06, TOP + 0.015), rag, bevel=0.012, segs=4, rot=(0.0, 0.0, 22.0))      # szmaty
    box("body", (0.16, 0.12, 0.022), (0.82, yc + 0.02, TOP + 0.04), rag, bevel=0.01, segs=4, rot=(4.0, -3.0, -15.0))
    # pod blatem: skrzynka na lufy i kanister z olejem
    prop("body", "art_src/world/polyhaven/wooden_military_crate.glb", 0.7, (-0.35, yc + 0.02, 0.252), fit="x", rot_z=0.0, faces=3000)
    prop("body", "art_src/world/polyhaven/metal_jerrycan.glb", None, (0.45, yc + 0.03, 0.252), rot_z=-90.0, faces=3000,
         tint=(0.42, 0.5, 0.3))
    return [_join(g) for g in ("body", "tool_rod", "tool_brush", "tool_rag", "tool_oiler")]


PH = "art_src/world/polyhaven/"
ITEMS = "prototype/art/items3d/"


def _legs(group, cx, yc, W, D, h, L, mat, inset=0.03, foot=None):
    """Cztery nogi stołu o przekroju L×L, wysokie na `h`, wsunięte o `inset` od krawędzi blatu; `foot` — materiał stopek."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            p = (cx + sx * (W * 0.5 - inset), yc + sy * (D * 0.5 - inset))
            box(group, (L, L, h), (p[0], p[1], h * 0.5), mat, bevel=min(0.005, L * 0.1))
            if foot is not None:
                box(group, (L + 0.025, L + 0.025, 0.008), (p[0], p[1], 0.004), foot, bevel=0.002)


def _rails(group, cx, yc, W, D, z, h, t, mat, inset=0.03):
    """Oskrzynia: cztery listwy na wysokości `z` (środek), wysokie na `h`, grube na `t`, między nogami."""
    for sx in (-1, 1):
        box(group, (t, D - 2 * inset, h), (cx + sx * (W * 0.5 - inset), yc, z), mat, bevel=0.002)
    for sy in (-1, 1):
        box(group, (W - 2 * inset, t, h), (cx, yc + sy * (D * 0.5 - inset), z), mat, bevel=0.002)


# ------------------------------------------------------------------ pirotechnika

PYRO_BACK = 6.18 * PX                                            # osłona w płaszczyźnie tyłu bryły z Meshy (z = −6,18 px w Godocie)


def build_pyro_bench():
    """Stół pirotechnika 1,22 m: blat z blachy na ramie z kątowników, półka, z tyłu osłona przeciwodłamkowa z pasem ostrzegawczym
    na przedłużonych nogach. Na blacie szpula lontu na stojaku, tacki z granatami (modele z gry), spłonki na filcu, puszki prochu,
    granat trzonkowy, kombinerki i lampka (przedni pas filcu wolny — przedmioty karty, PYRO_CLARITY_PLAN.md D6); na półce skrzynki amunicyjne i skrzynia (Poly Haven)."""
    plate = tile_mat("plate", "metal_plate", tile=0.9, tint=(1.15, 1.15, 1.1), metal=0.85)
    frame = tile_mat("frame", "green_metal_rust", tile=0.9, tint=(0.36, 0.38, 0.35), rough_k=1.1, mono=True)
    shield = tile_mat("shield", "rusty_metal_sheet", tile=1.0, tint=(0.5, 0.5, 0.48), rough_k=0.95)
    wood = tile_mat("wood", "wood_table_worn", tile=0.8, tint=(0.62, 0.55, 0.45))
    cord = tile_mat("cord", "denim_fabric", tile=0.06, tint=(0.8, 0.45, 0.22), mono=True, nor=1.2)
    felt = tile_mat("felt", "denim_fabric", tile=0.3, tint=(0.36, 0.42, 0.3), mono=True, nor=0.6)
    stripes = stripe_mat("stripes")
    steel = cmat("steel", (0.45, 0.44, 0.42), 0.38, 0.9)
    copper = cmat("copper", (0.6, 0.33, 0.2), 0.35, 0.9)
    W, D, TOP, cx = 1.22, 0.66, 0.72, 0.18
    yb = PYRO_BACK - 0.01
    yc = yb - D * 0.5
    L, SH = 0.045, 0.58                                            # przekrój nóg, wysokość osłony nad blatem
    for sx in (-1, 1):                                             # tylne nogi przedłużone do góry osłony
        for sy in (-1, 1):
            h = TOP - 0.012 + (SH if sy > 0 else 0.0)
            p = (cx + sx * (W * 0.5 - 0.03), yc + sy * (D * 0.5 - 0.03))
            box("body", (L, L, h), (p[0], p[1], h * 0.5), frame, bevel=0.003)
            box("body", (0.07, 0.07, 0.008), (p[0], p[1], 0.004), steel, bevel=0.002)
    _rails("body", cx, yc, W, D, TOP - 0.037, 0.04, 0.035, frame)
    _rails("body", cx, yc, W, D, 0.165, 0.04, 0.035, frame)
    box("body", (W, D, 0.012), (cx, yc, TOP - 0.006), plate, bevel=0.002)
    box("body", (W - 0.06, D - 0.06, 0.006), (cx, yc, 0.188), plate, bevel=0.0015)
    ys = yb + 0.004                                                # osłona za nogami: blacha, rama z płaskownika z nitami, pas ostrzegawczy
    box("body", (W - 0.01, 0.006, SH), (cx, ys, TOP + SH * 0.5), shield, bevel=0.0015)
    box("body", (W - 0.11, 0.002, 0.07), (cx, ys - 0.004, TOP + SH - 0.075), stripes, bevel=0.0)
    for z in (TOP + 0.022, TOP + SH - 0.014):
        box("body", (W - 0.09, 0.008, 0.028), (cx, ys - 0.007, z), frame, bevel=0.002)
        for k in range(7):
            cyl("body", 0.006, 0.006, (cx - W * 0.42 + k * W * 0.14, ys - 0.012, z), steel, rot=(90.0, 0.0, 0.0), n=10, bevel=0.0015)
    # filc wysunięty do przodu: na nim leżą przedmioty zakładki karty (PYRO_CLARITY_PLAN.md D6, station_state3d.gd PYRO_FRONT — przedni pas
    # blatu wolny od rekwizytów od x −0,2 do 0,45 m)
    box("body", (0.66, 0.3, 0.004), (cx - 0.04, yc - 0.15, TOP + 0.002), felt, bevel=0.0015, segs=2, rot=(0.0, 0.0, 1.0))
    # szpula lontu na stojaku z desek, odcinek lontu na blacie
    xs, ysp = cx - W * 0.5 + 0.17, yb - 0.15
    box("body", (0.24, 0.12, 0.016), (xs, ysp, TOP + 0.008), wood, bevel=0.003)
    for dx in (-0.1, 0.1):
        box("body", (0.016, 0.1, 0.24), (xs + dx, ysp, TOP + 0.13), wood, bevel=0.003)
    zs = TOP + 0.2
    cyl("body", 0.008, 0.25, (xs, ysp, zs), steel, rot=(0.0, 90.0, 0.0), n=12)
    for dx in (-0.075, 0.075):
        cyl("body", 0.088, 0.012, (xs + dx, ysp, zs), wood, rot=(0.0, 90.0, 0.0), n=28, bevel=0.002)
    cyl("body", 0.072, 0.138, (xs, ysp, zs), cord, rot=(0.0, 90.0, 0.0), n=28, bevel=0.006)
    cyl("body", 0.0035, 0.34, (xs + 0.14, ysp - 0.16, TOP + 0.0075), cord, rot=(0.0, 90.0, -35.0), n=8, bevel=0.0)

    def tray(x, y, nx, ny, cell, model, h, rz=0.0):
        tw, td = nx * cell + 0.02, ny * cell + 0.02
        box("body", (tw, td, 0.01), (x, y, TOP + 0.005), wood, bevel=0.002)
        for sy in (-1, 1):
            box("body", (tw, 0.012, 0.045), (x, y + sy * (td * 0.5 - 0.006), TOP + 0.0225), wood, bevel=0.002)
        for sx in (-1, 1):
            box("body", (0.012, td, 0.045), (x + sx * (tw * 0.5 - 0.006), y, TOP + 0.0225), wood, bevel=0.002)
        for i in range(1, nx):
            box("body", (0.006, td - 0.02, 0.035), (x - tw * 0.5 + 0.01 + i * cell, y, TOP + 0.0175), wood, bevel=0.001)
        for i in range(nx):
            for j in range(ny):
                prop("body", ITEMS + model + ".glb", h, (x - tw * 0.5 + 0.01 + (i + 0.5) * cell, y - td * 0.5 + 0.01 + (j + 0.5) * cell, TOP + 0.01),
                     rot_z=rz + 37.0 * (i + 2 * j), faces=700)
    tray(cx + 0.02, yc + 0.03, 4, 2, 0.085, "frag", 0.1)
    tray(cx + 0.36, yb - 0.17, 3, 2, 0.1, "smoke", 0.12, rz=15.0)
    for k in range(6):                                             # spłonki na filcu, za rzędem przedmiotów
        cyl("body", 0.0036, 0.045, (cx - 0.3 + k * 0.02, yc - 0.02, TOP + 0.0076), copper, rot=(90.0, 0.0, 0.0), n=10, bevel=0.0)
    prop("body", PH + "can_rusted.glb", None, (cx + W * 0.5 - 0.1, yc - 0.12, TOP), rot_z=40.0, faces=1500)
    prop("body", PH + "can_rusted.glb", 0.11, (cx + W * 0.5 - 0.24, yc - 0.2, TOP), rot_z=-70.0, faces=1500)
    # granat trzonkowy z przedniego pasa przeniesiony za tackę z granatami, lupa zdjęta (pas dla przedmiotów karty)
    prop("body", PH + "stick_grenade.glb", None, (cx - 0.12, yb - 0.08, TOP), rot=(0.0, 90.0, 0.0), rot_z=4.0, faces=1500)
    prop("body", PH + "tongue_groove_pliers.glb", None, (cx - W * 0.5 + 0.12, yc - 0.18, TOP), rot_z=60.0, faces=2000)
    prop("body", PH + "desk_lamp_arm_01.glb", None, (cx + W * 0.5 - 0.09, yb - 0.07, TOP), rot_z=160.0, faces=4000, tint=(0.22, 0.27, 0.2))
    # półka: skrzynki amunicyjne, skrzynia, puszka
    for k in range(2):
        prop("body", PH + "ammo_box.glb", None, (cx - W * 0.5 + 0.12 + k * 0.11, yc, 0.191), rot_z=0.0, faces=1500)
    prop("body", PH + "wooden_military_crate.glb", 0.5, (cx + 0.12, yc + 0.02, 0.191), fit="x", faces=3000)
    prop("body", PH + "can_rusted.glb", None, (cx + W * 0.5 - 0.12, yc - 0.1, 0.191), rot_z=110.0, faces=1500)
    return [_join("body")]


EXPL_BACK = 6.24 * PX


def build_expl_locker():
    """Szafa na materiały wybuchowe 1,12 × 1,8 m z blachy malowanej na czerwono, z pasem ostrzegawczym. Oba skrzydła otwarte
    (węzły `door_l`, `door_r`, romb ostrzegawczy z „!” na licu, lista na lewym od środka); w środku drewniane półki ze skrzynkami
    amunicyjnymi, granatami, ładunkami, minami i flarami (modele z gry i skany Poly Haven)."""
    red = tile_mat("red", "green_metal_rust", tile=1.0, tint=(0.72, 0.12, 0.08), mono=True, rough_k=1.05)
    inner = tile_mat("inner", "green_metal_rust", tile=0.8, tint=(0.5, 0.36, 0.32), mono=True, rough_k=1.1)   # od środka czerwona minia
    board = tile_mat("board", "wood_table_worn", tile=0.8, tint=(0.6, 0.55, 0.48))
    stripes = stripe_mat("stripes")
    steel = cmat("steel", (0.42, 0.41, 0.38), 0.42, 0.9)
    yellow = cmat("yellow", (0.72, 0.5, 0.04), 0.6)
    black = cmat("black", (0.02, 0.02, 0.02), 0.6)
    sheet = paper_mat("sheet", (0.5, 0.48, 0.4), lines=40.0)
    W, H, D, LEG, T = 1.12, 1.80, 0.48, 0.10, 0.015
    yb = EXPL_BACK
    yf = yb - D
    ym = yb - D * 0.5
    for sx in (-1, 1):
        box("body", (T, D, H - LEG), (sx * (W * 0.5 - T * 0.5), ym, LEG + (H - LEG) * 0.5), red)
        box("body", (0.004, D - 0.03, H - LEG - 0.04), (sx * (W * 0.5 - T - 0.002), ym + 0.01, LEG + (H - LEG) * 0.5), inner, bevel=0.0)
        for sy in (-1, 1):
            box("body", (0.05, 0.05, LEG + 0.02), (sx * (W * 0.5 - 0.03), ym + sy * (D * 0.5 - 0.03), (LEG + 0.02) * 0.5), red, bevel=0.002)
    box("body", (W + 0.008, D + 0.008, 0.016), (0.0, ym, H - 0.008), red, bevel=0.004)
    box("body", (W, D, T), (0.0, ym, LEG + T * 0.5), red)
    box("body", (W - 2 * T, 0.01, H - LEG - 0.03), (0.0, yb - 0.005, LEG + (H - LEG) * 0.5), inner)
    box("body", (W, 0.01, H - LEG), (0.0, yb + 0.001, LEG + (H - LEG) * 0.5), red, bevel=0.002)
    TR = 0.09                                                      # rama frontu: górna belka z pasem ostrzegawczym
    box("body", (W, 0.02, TR), (0.0, yf + 0.01, H - 0.016 - TR * 0.5), red)
    box("body", (W - 0.08, 0.002, TR - 0.03), (0.0, yf - 0.001, H - 0.016 - TR * 0.5), stripes, bevel=0.0)
    box("body", (W, 0.02, 0.05), (0.0, yf + 0.01, LEG + 0.025), red)
    for sx in (-1, 1):
        box("body", (0.025, 0.02, H - LEG), (sx * (W * 0.5 - 0.0125), yf + 0.01, LEG + (H - LEG) * 0.5), red)
    zl, zh = LEG + 0.05, H - 0.016 - TR
    for z in (LEG + T + 0.01, 0.5, 0.88, 1.26):                    # półki z desek
        box("body", (W - 2 * T - 0.01, D - 0.04, 0.02), (0.0, ym + 0.01, z), board, bevel=0.002)
    # skrzydła: płyta z płaszczem od środka, zawiasy, romb ostrzegawczy z „!”, rygiel na prawym, lista na lewym
    DW, DH = W * 0.5 - 0.02, zh - zl - 0.006
    for g, s, ang in (("door_l", 1.0, -112.0), ("door_r", -1.0, 112.0)):
        pivot(g, (-s * (W * 0.5 - 0.012), yf - 0.002, zl + 0.003), ang)
        c = s * DW * 0.5
        box(g, (DW, 0.02, DH), (c, -0.01, DH * 0.5), red, bevel=0.004)
        box(g, (DW - 0.06, 0.012, DH - 0.06), (c, 0.006, DH * 0.5), inner, bevel=0.002)
        for z in (0.15, DH * 0.5, DH - 0.15):
            cyl(g, 0.008, 0.08, (0.0, -0.01, z), steel)
        box(g, (0.15, 0.003, 0.15), (c, -0.0215, DH * 0.62), yellow, bevel=0.0, rot=(0.0, 45.0, 0.0))
        text(g, "!", 0.12, (c, -0.0235, DH * 0.62), black)
        box(g, (0.025, 0.03, 0.14), (s * (DW - 0.04), -0.035, DH * 0.5), steel, bevel=0.004)
    box("door_r", (0.022, 0.012, DH * 0.8), (-(DW - 0.04), -0.026, DH * 0.5), steel, bevel=0.003)
    box("door_l", (0.2, 0.002, 0.28), (DW * 0.5, 0.0135, DH * 0.6), sheet, bevel=0.0)
    # zawartość: dno — skrzynia i miny; półka 1 — skrzynki amunicyjne i ładunki; 2 — granaty; 3 — flary, fosfor, granaty trzonkowe
    yi = ym + 0.01
    z0, z1, z2, z3 = LEG + T + 0.02, 0.51, 0.89, 1.27
    prop("body", PH + "wooden_military_crate.glb", 0.55, (-0.22, yi, z0), fit="x", faces=3000)
    for k in range(2):
        prop("body", ITEMS + "mine.glb", 0.1, (0.18 + k * 0.19, yi - 0.05, z0), rot_z=20.0 + 50.0 * k, faces=1500)
    for k in range(3):
        prop("body", PH + "ammo_box.glb", None, (-0.4 + k * 0.105, yi, z1), rot_z=0.0, faces=1200)
    for k in range(2):
        prop("body", ITEMS + "charge.glb", 0.15, (0.12 + k * 0.2, yi - 0.03, z1), rot_z=-10.0 + 25.0 * k, faces=1500)
    for k in range(6):
        prop("body", ITEMS + "frag.glb", 0.1, (-0.44 + k * 0.08, yi - 0.08, z2), rot_z=40.0 * k, faces=700)
    for k in range(4):
        prop("body", ITEMS + "smoke.glb", 0.12, (0.1 + k * 0.1, yi + 0.02, z2), rot_z=30.0 * k, faces=700)
    prop("body", ITEMS + "flare_box.glb", 0.2, (-0.32, yi, z3), rot_z=8.0, faces=2000)
    for k in range(3):
        prop("body", ITEMS + "phos.glb", 0.15, (-0.06 + k * 0.09, yi - 0.05, z3), rot_z=50.0 * k, faces=700)
    for k in range(2):
        prop("body", PH + "stick_grenade.glb", None, (0.32, yi - 0.08 + k * 0.08, z3), rot=(0.0, 90.0, 0.0), rot_z=3.0 * k, faces=1200)
    return [_join(g) for g in ("body", "door_l", "door_r")]


# ------------------------------------------------------------------ prasa elaboracyjna

PRESS_BACK = 4.64 * PX
PRESS_SRC = "art_src/world/meshy/reload_bench.glb"


def build_reload_bench():
    """Stół elaboracyjny 1,1 m z blatem na wysokości 1 m: dębowa rama, blat z bali, półka z desek. Prasa jednostopniowa i dozownik
    prochu z wagą to wycinki bryły z Meshy (`cut`); na blacie bloki z łuskami, puszki spłonek; na półce dzbany prochu, karton
    i puszki. Przedni pas blatu i półki zostaje wolny na pudełka R4 (`PRESS_TOP`, `PRESS_SHELF`)."""
    oak = tile_mat("oak", "wood_table_worn", tile=1.3, tint=(0.95, 0.78, 0.6))
    plank = tile_mat("plank", "wood_table_worn", tile=0.9, tint=(0.95, 0.8, 0.64), rough_k=1.1)
    brass = cmat("brass", (0.78, 0.6, 0.3), 0.32, 0.55)           # łuski: mniej metalu — bez odbić otoczenia pełny metal w grze gaśnie
    jug = cmat("jug", (0.04, 0.045, 0.05), 0.45)
    label = paper_mat("label", (0.62, 0.55, 0.38), lines=20.0)
    tinred = cmat("tinred", (0.42, 0.08, 0.05), 0.5, 0.6)
    tingreen = cmat("tingreen", (0.12, 0.2, 0.14), 0.5, 0.6)
    W, D, TOP, cx = 1.10, 0.66, 12.2 * PX, 0.02
    SHELF = 2.8 * PX
    yb = PRESS_BACK - 0.01
    yc = yb - D * 0.5
    _legs("body", cx, yc, W, D, TOP - 0.06, 0.08, oak, inset=0.06)
    _rails("body", cx, yc, W, D, TOP - 0.12, 0.12, 0.035, oak, inset=0.06)
    _rails("body", cx, yc, W, D, 0.18, 0.06, 0.04, oak, inset=0.06)
    for k in range(5):
        box("body", (W - 0.2, (D - 0.14) / 5 - 0.01, 0.02), (cx, yc + (k - 2) * (D - 0.14) / 5, SHELF - 0.01), plank, bevel=0.003)
    for k in range(4):
        box("body", (W, D / 4 - 0.004, 0.06), (cx, yc + (k - 1.5) * D / 4, TOP - 0.03), oak, bevel=0.006)
    WS = 15.9 * PX                                                 # szerokość bryły źródła w modelu stanowiska (prep_items3d.py)
    cut("body", PRESS_SRC, WS, (-8.6 * PX, -6 * PX, 12.3 * PX), (-3.35 * PX, 6 * PX, 21 * PX), faces=14000)
    cut("body", PRESS_SRC, WS, (3.0 * PX, -6 * PX, 12.3 * PX), (7.6 * PX, 6 * PX, 21 * PX), faces=10000)

    def block(x, y, nx, ny, filled):
        bw, bd = nx * 0.022 + 0.016, ny * 0.022 + 0.016
        box("body", (bw, bd, 0.03), (x, y, TOP + 0.015), plank, bevel=0.003)
        for i in range(nx):
            for j in range(ny):
                if (i * 7 + j * 3) % 11 < filled:
                    cyl("body", 0.0062, 0.05, (x - bw * 0.5 + 0.008 + (i + 0.5) * 0.022, y - bd * 0.5 + 0.008 + (j + 0.5) * 0.022, TOP + 0.042),
                        brass, n=10, bevel=0.0008)
    block(-0.15, yb - 0.17, 10, 5, 9)
    block(0.09, yb - 0.12, 6, 5, 5)
    for k, m in enumerate((tinred, tingreen, tinred)):            # puszki spłonek
        cyl("body", 0.034, 0.02, (0.1 + k * 0.075, yb - 0.3, TOP + 0.01 + 0.0), m, n=24, bevel=0.002)
    # półka: dzbany prochu z etykietą, karton, puszki
    for k in range(2):
        x = 0.2 + k * 0.16
        cyl("body", 0.065, 0.2, (x, yb - 0.2, SHELF + 0.1), jug, n=24, bevel=0.012)
        cyl("body", 0.067, 0.08, (x, yb - 0.2, SHELF + 0.09), label, n=24, bevel=0.0)
        cyl("body", 0.024, 0.035, (x, yb - 0.2, SHELF + 0.215), jug, n=16, bevel=0.003)
    for k, (r, h, m) in enumerate(((0.06, 0.1, tingreen), (0.055, 0.13, tinred), (0.065, 0.09, jug), (0.05, 0.12, tingreen))):   # puszki prochu
        x = -0.4 + k * 0.135
        cyl("body", r, h, (x, yb - 0.17, SHELF + h * 0.5), m, n=24, bevel=0.004)
        cyl("body", r + 0.0015, h * 0.45, (x, yb - 0.17, SHELF + h * 0.48), label, n=24, bevel=0.0)
        cyl("body", r * 0.96, 0.012, (x, yb - 0.17, SHELF + h + 0.006), cmat("cap%d" % k, (0.3, 0.3, 0.28), 0.4, 0.8), n=24, bevel=0.002)
    prop("body", PH + "can_rusted.glb", None, (0.42, yc - 0.18, SHELF), rot_z=30.0, faces=1500)
    return [_join("body")]


AMMO_BACK = 4.59 * PX


def build_ammo_shelf():
    """Regał magazynowy 1,76 × 1,76 m z kątowników perforowanych i blach półek (dwa przęsła, krzyżulce z tyłu). Na półkach skrzynki
    amunicyjne, skrzynie i kartony (Poly Haven), pudełka nabojów z gry i puszki."""
    galv = tile_mat("galv", "metal_plate", tile=0.8, tint=(1.3, 1.34, 1.34), metal=0.8)
    shelfm = tile_mat("shelfm", "green_metal_rust", tile=1.0, tint=(0.42, 0.45, 0.44), mono=True, rough_k=1.05)
    hole = cmat("hole", (0.02, 0.02, 0.02), 0.9)
    W, H, D = 1.76, 1.76, 0.55
    yb = AMMO_BACK - 0.005
    yf = yb - D
    yc = yb - D * 0.5
    LV = (0.10, 0.46, 0.82, 1.18, 1.54)
    for x in (-W * 0.5 + 0.02, 0.0, W * 0.5 - 0.02):              # słupki z kątownika perforowanego
        sx = 0.0 if x == 0.0 else math.copysign(1.0, x)
        for y, sy in ((yf + 0.002, 1.0), (yb - 0.002, -1.0)):
            box("body", (0.04, 0.004, H), (x, y, H * 0.5), galv, bevel=0.001)
            box("body", (0.004, 0.04, H), (x + sx * 0.018, y + sy * 0.018, H * 0.5), galv, bevel=0.001)
        for k in range(34):
            box("body", (0.008, 0.002, 0.022), (x, yf - 0.0005, 0.06 + k * 0.05), hole, bevel=0.0)
    for bx in (-W * 0.25, W * 0.25):
        for z in LV:
            box("body", (W * 0.5 - 0.03, D - 0.01, 0.003), (bx, yc, z), shelfm, bevel=0.001)
            for y in (yf + 0.003, yb - 0.003):
                box("body", (W * 0.5 - 0.03, 0.003, 0.035), (bx, y, z - 0.016), shelfm, bevel=0.001)
        dx, dz = W * 0.5 - 0.06, LV[2] - LV[0]                     # krzyżulce z płaskownika na plecach przęsła
        a = math.degrees(math.atan2(dz, dx))
        for s in (-1, 1):
            box("body", (math.hypot(dx, dz), 0.003, 0.025), (bx, yb - 0.006, (LV[0] + LV[2]) * 0.5), galv, bevel=0.0, rot=(0.0, s * a, 0.0))
    z0, z1, z2, z3, z4 = [z + 0.0015 for z in LV]
    prop("body", PH + "wooden_military_crate.glb", 0.74, (-0.44, yc, z0), fit="x", faces=3000)
    prop("body", PH + "cardboard_box_01.glb", 0.36, (0.24, yc, z0), fit="x", rot_z=3.0, faces=2500)
    prop("body", PH + "cardboard_box_01.glb", 0.3, (0.64, yc + 0.03, z0), fit="x", rot_z=-6.0, faces=2500)
    for bx in (-0.62, -0.36, -0.1, 0.16, 0.42, 0.68):              # skrzynki amunicyjne bokiem do przodu, druga warstwa w głębi
        prop("body", PH + "ammo_box.glb", None, (bx, yf + 0.09, z1), rot_z=90.0 + (bx * 7.0) % 4.0, faces=1200)
    for bx in (-0.5, -0.24, 0.3, 0.56):
        prop("body", PH + "ammo_box.glb", None, (bx, yb - 0.12, z1), rot_z=90.0, faces=800)
    for k in range(4):
        prop("body", ITEMS + "ammo.glb", 0.17, (-0.74 + k * 0.2, yc, z2), rot_z=-8.0 + 6.0 * k, faces=1500)
    prop("body", PH + "cardboard_box_01.glb", 0.4, (0.42, yc, z2), fit="x", rot_z=90.0, faces=2500)
    prop("body", PH + "cardboard_box_01.glb", 0.36, (-0.42, yc, z3), fit="x", rot_z=-2.0, faces=2500)
    for k in range(5):
        prop("body", PH + "can_rusted.glb", None, (0.14 + k * 0.15, yc - 0.06 + 0.06 * (k % 2), z3), rot_z=50.0 * k, faces=1000)
    for bx in (-0.66, -0.4, -0.14):
        prop("body", PH + "ammo_box.glb", None, (bx, yc, z4), rot_z=90.0, faces=1200)
    prop("body", PH + "wooden_military_crate.glb", 0.66, (0.44, yc, z4), fit="x", faces=3000)
    return [_join("body")]


# ------------------------------------------------------------------ pracownia

LAB_BACK = 5.77 * PX
LAB_SRC = "art_src/world/meshy/lab_desk.glb"


def build_lab_desk():
    """Stalowe biurko 1,28 m z kontenerem szuflad i gumową matą. Oscyloskop i zestaw mierników to wycinek bryły z Meshy (`cut`),
    obok mikroskop i multimetr (Poly Haven), notatki z lupą, przewody; pod blatem skrzynia, puszka i słój. Przedni pas blatu zostaje
    wolny na słoje i geodę R4 (`LAB_TOP`, `LAB_GEODE`)."""
    paint = tile_mat("paint", "green_metal_rust", tile=1.0, tint=(1.2, 1.28, 1.26), mono=True, rough_k=1.05)
    rubber = tile_mat("rubber", "denim_fabric", tile=0.3, tint=(0.42, 0.5, 0.45), mono=True, nor=0.5)
    steel = cmat("steel", (0.45, 0.44, 0.42), 0.38, 0.9)
    sheet = paper_mat("sheet", (0.5, 0.48, 0.42), lines=46.0)
    card = paper_mat("card", (0.72, 0.68, 0.56), lines=16.0)
    red = cmat("wire_r", (0.4, 0.05, 0.04), 0.5)
    black = cmat("wire_k", (0.03, 0.03, 0.03), 0.5)
    glassd = cmat("jar", (0.12, 0.1, 0.07), 0.25)
    W, D, TOP, cx = 1.28, 0.82, 9.9 * PX, 0.06
    yb = LAB_BACK - 0.01
    yc = yb - D * 0.5
    yf = yc - D * 0.5
    PW = 0.42                                                      # kontener szuflad po prawej
    xp = cx + W * 0.5 - PW * 0.5 - 0.01
    for sy in (-1, 1):                                             # lewe nogi z profilu, poprzeczka przy podłodze
        box("body", (0.04, 0.04, TOP - 0.03), (cx - W * 0.5 + 0.04, yc + sy * (D * 0.5 - 0.04), (TOP - 0.03) * 0.5), paint, bevel=0.003)
    box("body", (0.03, D - 0.1, 0.03), (cx - W * 0.5 + 0.04, yc, 0.12), paint, bevel=0.002)
    box("body", (W - PW - 0.06, 0.02, 0.09), (cx - PW * 0.5 - 0.02, yb - 0.04, TOP - 0.075), paint, bevel=0.002)
    box("body", (PW, D - 0.02, TOP - 0.06), (xp, yc + 0.01, (TOP - 0.06) * 0.5 + 0.03), paint, bevel=0.004)
    box("body", (PW - 0.02, D - 0.06, 0.03), (xp, yc + 0.02, 0.015), steel, bevel=0.002)
    zt, nd = TOP - 0.065, 3
    for k in range(nd):                                            # szuflady kontenera: lico, uchwyt, wizytówka
        h = (zt - 0.05) / nd
        z = 0.05 + h * (k + 0.5)
        box("body", (PW - 0.03, 0.016, h - 0.012), (xp, yf + 0.008, z), paint, bevel=0.003)
        box("body", (0.14, 0.022, 0.014), (xp, yf - 0.006, z + h * 0.18), steel, bevel=0.004)
        box("body", (0.07, 0.002, 0.035), (xp, yf - 0.0005, z - h * 0.15), card, bevel=0.0)
    box("body", (0.5, 0.016, 0.06), (cx - 0.2, yf + 0.03, TOP - 0.05), paint, bevel=0.003)    # płytka szuflada pod blatem
    box("body", (0.12, 0.02, 0.012), (cx - 0.2, yf + 0.014, TOP - 0.05), steel, bevel=0.003)
    box("body", (W, D, 0.03), (cx, yc, TOP - 0.015), paint, bevel=0.004)
    box("body", (W - 0.06, D - 0.06, 0.004), (cx, yc, TOP + 0.002), rubber, bevel=0.0015, segs=2)
    cut("body", LAB_SRC, 17.8 * PX, (-8.2 * PX, -1.2 * PX, 10.0 * PX), (3.9 * PX, 6.5 * PX, 19.0 * PX), faces=24000)   # oscyloskop, mierniki, radio
    prop("body", PH + "vintage_microscope.glb", None, (cx + 0.4, yb - 0.3, TOP + 0.004), rot_z=200.0, faces=5000)
    prop("body", PH + "retro_multimeter.glb", None, (cx + 0.53, yb - 0.12, TOP + 0.004), rot_z=-25.0, faces=4000)
    box("body", (0.21, 0.297, 0.001), (cx + 0.42, yf + 0.2, TOP + 0.0045), sheet, bevel=0.0, rot=(0.0, 0.0, 8.0))
    box("body", (0.21, 0.297, 0.001), (cx + 0.38, yf + 0.22, TOP + 0.0055), sheet, bevel=0.0, rot=(0.0, 0.0, -5.0))
    prop("body", PH + "magnifying_glass_01.glb", None, (cx + 0.44, yf + 0.16, TOP + 0.006), rot=(90.0, 0.0, 0.0), rot_z=-40.0, faces=1500)
    for k, m in enumerate((red, black, red)):                       # przewody pomiarowe na macie
        cyl("body", 0.0028, 0.4, (cx - 0.05 + k * 0.012, yb - 0.38 + k * 0.03, TOP + 0.0068), m, rot=(0.0, 90.0, 18.0 + 11.0 * k), n=8, bevel=0.0)
    # pod blatem
    prop("body", PH + "wooden_military_crate.glb", 0.42, (cx - W * 0.5 + 0.3, yb - 0.32, 0.0), fit="x", rot_z=-4.0, faces=3000)
    prop("body", PH + "can_rusted.glb", None, (cx - 0.1, yf + 0.2, 0.0), rot_z=60.0, faces=1500)
    cyl("body", 0.07, 0.24, (cx - 0.18, yb - 0.12, 0.12), glassd, n=24, bevel=0.015)
    cyl("body", 0.05, 0.03, (cx - 0.18, yb - 0.12, 0.255), cmat("lid", (0.25, 0.22, 0.18), 0.6), n=20, bevel=0.004)
    return [_join("body")]


SPEC_BACK = 3.97 * PX


def build_specimen_case():
    """Gablota na preparaty 0,8 × 1,9 m ze stali malowanej na szaroniebiesko: cztery półki ze słojami w formalinie (płyn półprzezroczysty,
    w nim preparat, pokrywka, etykieta), oszklone skrzydła otwarte na boki (węzły `door_l`, `door_r`; szyby w `glass_l`, `glass_r`)."""
    paint = tile_mat("paint", "green_metal_rust", tile=1.0, tint=(0.66, 0.76, 0.8), mono=True, rough_k=1.05)
    inner = tile_mat("inner", "green_metal_rust", tile=0.8, tint=(0.15, 0.17, 0.18), mono=True, rough_k=1.1)
    steel = cmat("steel", (0.42, 0.41, 0.38), 0.42, 0.9)
    lid = cmat("lid", (0.16, 0.15, 0.13), 0.5, 0.6)
    cork = cmat("cork", (0.42, 0.3, 0.2), 0.85)
    flesh = [cmat("flesh_a", (0.6, 0.5, 0.4), 0.45), cmat("flesh_b", (0.48, 0.4, 0.3), 0.5), cmat("flesh_c", (0.58, 0.42, 0.36), 0.45)]
    label = paper_mat("label", (0.66, 0.62, 0.5), lines=12.0)
    pane = glass_mat("pane", (0.8, 0.86, 0.88), 0.14, 0.05)
    liquids = [glass_mat("liq_a", (0.78, 0.56, 0.16), 0.62, 0.1), glass_mat("liq_b", (0.8, 0.74, 0.42), 0.48, 0.1),
               glass_mat("liq_c", (0.42, 0.36, 0.2), 0.72, 0.1)]
    W, H, D, BASE, T = 0.80, 1.90, 0.44, 0.10, 0.018
    yb = SPEC_BACK
    yf = yb - D
    ym = yb - D * 0.5
    for sx in (-1, 1):
        box("body", (T, D, H - BASE), (sx * (W * 0.5 - T * 0.5), ym, BASE + (H - BASE) * 0.5), paint)
    box("body", (W + 0.01, D + 0.01, 0.02), (0.0, ym, H - 0.01), paint, bevel=0.004)
    box("body", (W - 0.02, D - 0.03, BASE), (0.0, ym + 0.01, BASE * 0.5), inner, bevel=0.003)
    box("body", (W, D, 0.014), (0.0, ym, BASE + 0.007), paint)
    box("body", (W - 2 * T, 0.01, H - BASE - 0.02), (0.0, yb - 0.005, BASE + (H - BASE) * 0.5), inner)
    box("body", (W, 0.006, H - BASE), (0.0, yb + 0.002, BASE + (H - BASE) * 0.5), paint, bevel=0.002)
    box("body", (W, 0.02, 0.06), (0.0, yf + 0.01, H - 0.05), paint)
    for sx in (-1, 1):
        box("body", (0.022, 0.02, H - BASE), (sx * (W * 0.5 - 0.011), yf + 0.01, BASE + (H - BASE) * 0.5), paint)
    LV = (BASE + 0.014, 0.46, 0.82, 1.18, 1.54)
    for z in LV[1:]:
        box("body", (W - 2 * T, D - 0.03, 0.012), (0.0, ym + 0.01, z - 0.006), paint, bevel=0.002)
    rng = random.Random(87)
    for li, z in enumerate(LV):
        top = (LV[li + 1] - 0.012 if li + 1 < len(LV) else H - 0.08) - 0.05
        for row, (yy, rmax) in enumerate(((yb - 0.12, 0.05), (yf + 0.14, 0.075))):
            x = -W * 0.5 + T + 0.015
            while True:
                r = rng.uniform(0.032, rmax)
                if x + 2 * r > W * 0.5 - T - 0.01:
                    break
                h = rng.uniform(max(0.1, 2.0 * r), min(0.3, top - z))
                jx, jy = x + r, yy + rng.uniform(-0.02, 0.02)
                cyl("glass", r, h, (jx, jy, z + h * 0.5), liquids[rng.randrange(3)], n=20, bevel=0.006)
                cyl("body", r * 0.9 if rng.random() < 0.6 else r * 0.55, 0.02, (jx, jy, z + h + 0.01), lid if rng.random() < 0.7 else cork, n=20, bevel=0.003)
                blob("body", (r * 0.6, r * 0.5, h * 0.28), (jx, jy, z + h * 0.42), flesh[rng.randrange(3)], rng.randrange(1000),
                     rot=(0.0, 0.0, rng.uniform(0, 360)))
                if row == 1:
                    box("body", (r * 0.9, 0.002, min(0.05, h * 0.3)), (jx, jy - r - 0.002, z + h * 0.62), label, bevel=0.0)
                x += 2 * r + rng.uniform(0.008, 0.03)
    # skrzydła: rama z płaskownika i poprzeczka, szyba (osobny węzeł glass_*), uchwyt; otwarte prawie do boków gabloty
    DW, DH = W * 0.5 - 0.012, H - BASE - 0.13
    for side, s, ang in (("l", 1.0, -165.0), ("r", -1.0, 165.0)):
        g = "door_" + side
        hinge = (-s * (W * 0.5 - 0.008), yf - 0.004, BASE + 0.03)
        pivot(g, hinge, ang)
        pivot("glass_" + side, hinge, ang)
        c = s * DW * 0.5
        for z in (0.0175, DH - 0.0175, DH * 0.5):
            box(g, (DW, 0.022, 0.035), (c, -0.011, z), paint, bevel=0.003)
        for xx in (s * 0.0175, s * (DW - 0.0175)):
            box(g, (0.035, 0.022, DH), (xx, -0.011, DH * 0.5), paint, bevel=0.003)
        for z in (0.2, DH - 0.2):
            cyl(g, 0.007, 0.07, (0.0, -0.011, z), steel)
        box(g, (0.016, 0.02, 0.12), (s * (DW - 0.02), -0.032, DH * 0.5), steel, bevel=0.004)
        for z0, z1 in ((0.035, DH * 0.5 - 0.0175), (DH * 0.5 + 0.0175, DH - 0.035)):
            box("glass_" + side, (DW - 0.07, 0.004, z1 - z0), (c, -0.011, (z0 + z1) * 0.5), pane, bevel=0.0)
    return [_join(g) for g in ("body", "door_l", "door_r", "glass", "glass_l", "glass_r")]


# ------------------------------------------------------------------ ława rusznikarza

GS_BACK = 6.02 * PX


def build_gunsmith_bench():
    """Ciężka ława rusznikarza 1,54 m (blat 1,07 m): nogi z kantówki, krzyżulce z pręta, gruby blat obity blachą. W głębi na filcu
    pusty filc (od I1 bez wtopionego Śrutu-8), imadło (Poly Haven) na lewo, narzędzia po prawej; na półce skrzynka narzędziowa, skrzynka amunicyjna
    i pojemnik z częściami. Przedni pas zostaje wolny na broń i część R4 (`BENCH_TOP`, `BENCH_PART`)."""
    dark = tile_mat("dark", "wood_table_worn", tile=1.3, tint=(0.4, 0.33, 0.28))
    plank = tile_mat("plank", "wood_table_worn", tile=0.9, tint=(0.5, 0.43, 0.36), rough_k=1.1)
    plate = tile_mat("plate", "rusty_metal_sheet", tile=0.8, tint=(0.52, 0.52, 0.5), rough_k=0.9)
    felt = tile_mat("felt", "denim_fabric", tile=0.3, tint=(0.3, 0.36, 0.26), mono=True, nor=0.6)
    binm = tile_mat("bin", "green_metal_rust", tile=0.6, tint=(0.4, 0.44, 0.38), rough_k=1.05)
    steel = cmat("steel", (0.45, 0.44, 0.42), 0.38, 0.9)
    W, D, TOP = 1.54, 0.80, 13.1 * PX
    yb = GS_BACK - 0.01
    yc = yb - D * 0.5
    _legs("body", 0.0, yc, W, D, TOP - 0.07, 0.09, dark, inset=0.07)
    _rails("body", 0.0, yc, W, D, TOP - 0.07 - 0.06, 0.12, 0.04, dark, inset=0.07)
    _rails("body", 0.0, yc, W, D, 0.17, 0.07, 0.045, dark, inset=0.07)
    for k in range(5):
        box("body", (W - 0.22, (D - 0.18) / 5 - 0.01, 0.022), (0.0, yc + (k - 2) * (D - 0.18) / 5, 0.216), plank, bevel=0.003)
    dx, dz = W - 0.2, TOP - 0.45                                   # krzyżulce z pręta na plecach
    a = math.degrees(math.atan2(dz, dx))
    for s in (-1, 1):
        cyl("body", 0.006, math.hypot(dx, dz), (0.0, yb - 0.05, 0.21 + dz * 0.5), steel, rot=(0.0, 90.0 + s * a, 0.0), n=8, bevel=0.0)
    box("body", (W, D, 0.07), (0.0, yc, TOP - 0.039), dark, bevel=0.008)
    box("body", (W + 0.004, D + 0.004, 0.004), (0.0, yc, TOP - 0.002), plate, bevel=0.001, segs=1)
    box("body", (W + 0.004, 0.004, 0.05), (0.0, yc - D * 0.5 - 0.002, TOP - 0.025), plate, bevel=0.001, segs=1)
    box("body", (1.16, 0.26, 0.004), (0.1, yb - 0.17, TOP + 0.002), felt, bevel=0.0015, segs=2)
    # Bez wtopionego Śrutu-8 na filcu (I1): na ławie w imadle stoi broń pracującego gracza albo broń z nową częścią (station_state3d.gd).
    # BENCH_WORLD_PLAN.md B1b: blat bez narzędzi — w ujęciu ławy z bliska wypiekane w atlas całej ławy (2K na 1,5 m mebla, siatki ścięte do
    # 1,5–4 tys. ścian) były rozmyte i kanciaste, a piłka przy imadle zasłaniała pistolet. Narzędzia wiszą na tablicy (`tool_pegboard`),
    # imadło to osobny model z własnym atlasem (`bench_vice`).
    # półka: skrzynka narzędziowa, skrzynka amunicyjna, otwarty pojemnik z częściami, wiertarka ręczna
    SH = 0.227
    prop("body", PH + "metal_toolbox.glb", None, (-0.45, yc, SH), rot_z=0.0, faces=4000)
    prop("body", PH + "ammo_box.glb", None, (-0.12, yc + 0.05, SH), rot_z=0.0, faces=1200)
    bx, by, bw, bd, bh = 0.32, yc, 0.36, 0.3, 0.14
    box("body", (bw, bd, 0.006), (bx, by, SH + 0.003), binm, bevel=0.0015)
    for sy in (-1, 1):
        box("body", (bw, 0.006, bh), (bx, by + sy * (bd * 0.5 - 0.003), SH + bh * 0.5), binm, bevel=0.0015)
    for sx in (-1, 1):
        box("body", (0.006, bd, bh), (bx + sx * (bw * 0.5 - 0.003), by, SH + bh * 0.5), binm, bevel=0.0015)
    rng = random.Random(5)
    for k in range(14):                                            # części w pojemniku: sprężyny, kołki, tuleje
        p = (bx + rng.uniform(-0.14, 0.14), by + rng.uniform(-0.1, 0.1), SH + rng.uniform(0.07, 0.12))
        r = (rng.uniform(0, 180), rng.uniform(0, 180), 0.0)
        if k % 3 == 0:
            ring("body", rng.uniform(0.012, 0.02), 0.004, p, steel, rot=r)
        else:
            cyl("body", rng.uniform(0.005, 0.012), rng.uniform(0.04, 0.1), p, steel, rot=r, n=10)
    box("body", (bw - 0.02, bd - 0.02, 0.01), (bx, by, SH + 0.07), binm, bevel=0.0)
    prop("body", PH + "vintage_hand_drill.glb", None, (0.62, yc - 0.05, SH), rot=(0.0, 90.0, 0.0), rot_z=80.0, faces=2500)
    return [_join("body")]


GS_W, GS_D = 1.54, 0.80                                        # ława rusznikarza: szerokość i głębia [m]


def build_bench_vice():
    """Imadło ławy rusznikarza (skan Poly Haven, naturalna wielkość, bez upraszczania siatki) w tym samym miejscu co dawniej w modelu ławy —
    osobny model z własnym atlasem (BENCH_WORLD_PLAN.md B1b): w ujęciu ławy jest tuż przy broni. Ustawiany w grze z przesunięciem ławy."""
    yc = GS_BACK - 0.01 - GS_D * 0.5
    vice((-GS_W * 0.5 + 0.17, yc + 0.1, 13.1 * PX), 60000)
    return [_join("body")]


def pegboard_mat(name):
    """Płyta pilśniowa perforowana: brąz z otworami co 25 mm (siatka na mapie UV „tile” w metrach), lekki szum."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    uv = nt.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "tile"
    sc = nt.nodes.new("ShaderNodeVectorMath")
    sc.operation = "SCALE"
    sc.inputs["Scale"].default_value = 40.0
    nt.links.new(uv.outputs["UV"], sc.inputs[0])
    fr = nt.nodes.new("ShaderNodeVectorMath")
    fr.operation = "FRACTION"
    nt.links.new(sc.outputs["Vector"], fr.inputs[0])
    sub = nt.nodes.new("ShaderNodeVectorMath")
    sub.operation = "SUBTRACT"
    sub.inputs[1].default_value = (0.5, 0.5, 0.0)
    nt.links.new(fr.outputs["Vector"], sub.inputs[0])
    ln = nt.nodes.new("ShaderNodeVectorMath")
    ln.operation = "LENGTH"
    nt.links.new(sub.outputs["Vector"], ln.inputs[0])
    nz = nt.nodes.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 30.0
    nt.links.new(uv.outputs["UV"], nz.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.17
    ramp.color_ramp.elements[0].color = (0.03, 0.025, 0.02, 1.0)
    ramp.color_ramp.elements[1].position = 0.2
    ramp.color_ramp.elements[1].color = (0.17, 0.11, 0.065, 1.0)      # ciemny brąz pilśni — pod lampą roboczą jasny świecił na żółto
    nt.links.new(ln.outputs["Value"], ramp.inputs["Fac"])
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.35
    nt.links.new(ramp.outputs["Color"], mix.inputs[6])
    nt.links.new(nz.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.85
    m["metal"] = 0.0
    return m


def build_tool_pegboard():
    """Tablica narzędzi nad ławą rusznikarza (BENCH_WORLD_PLAN.md B1b): płyta perforowana w drewnianej ramie na ścianie, na kołkach narzędzia
    ze skanów Poly Haven w naturalnej wielkości (bez skalowania i bez upraszczania siatki): piłka do metalu (0,50 m) u góry, młotek
    ślusarski (0,30 m), klucz do rur (0,41 m), klucz nastawny (0,25 m), płasko-oczkowy (0,34 m), szczypce nastawne (0,24 m), komplet
    wkrętaków, a z prawej półeczka z puszką oleju i sprayem. Zastępuje model koncepcyjny `tools_wall` (narzędzia kilka razy za duże).
    Ustawiana w grze z przesunięciem ławy (ten sam początek układu)."""
    board = pegboard_mat("pegboard")
    wood = tile_mat("frame", "wood_table_worn", tile=0.6, tint=(0.42, 0.34, 0.26))
    steel = cmat("peg", (0.5, 0.5, 0.48), 0.4, 0.9)
    BW, BH, Z0 = 1.2, 0.62, 1.30
    Y = GS_BACK + 0.03                                              # lico płyty tuż za tylną krawędzią ławy, przy ścianie
    box("body", (BW, 0.008, BH), (0.0, Y + 0.004, Z0 + BH * 0.5), board, bevel=0.001, segs=1)
    for sz in (-1, 1):                                              # rama z listew
        box("body", (BW + 0.04, 0.02, 0.03), (0.0, Y - 0.002, Z0 + BH * 0.5 + sz * (BH * 0.5 + 0.005)), wood, bevel=0.003)
    for sx in (-1, 1):
        box("body", (0.03, 0.02, BH + 0.04), (sx * (BW * 0.5 + 0.005), Y - 0.002, Z0 + BH * 0.5), wood, bevel=0.003)
    F = Y - 0.002                                                   # przód płyty
    tools = [                                                       # [plik, x środka, z spodu, obrót przed pomiarem, grubość w y]
        ["rusted_hacksaw", -0.25, 1.78, None, 0.033],
        ["cross_pein_hammer", -0.49, 1.36, None, 0.024],
        ["pipe_wrench", -0.35, 1.34, None, 0.034],
        ["adjustable_wrench", -0.21, 1.40, None, 0.031],
        ["combination_wrench", -0.08, 1.36, (90.0, 0.0, 0.0), 0.022],
        ["tongue_groove_pliers", 0.05, 1.38, (90.0, 0.0, 0.0), 0.014],
        ["screwdrivers_02", 0.2, 1.36, (90.0, 0.0, 0.0), 0.027],
    ]
    for t in tools:
        prop("body", PH + t[0] + ".glb", None, (t[1], F - float(t[4]) * 0.5 - 0.004, t[2]), rot=t[3], faces=60000)
    for x, z in [(-0.49, 1.67), (-0.35, 1.75), (-0.21, 1.66), (-0.08, 1.70), (0.05, 1.63), (0.2, 1.64), (-0.42, 1.90), (-0.08, 1.90)]:
        cyl("body", 0.0028, 0.05, (x, F - 0.025, z), steel, rot=(90.0, 0.0, 0.0), n=8, bevel=0.0)    # kołki
    box("body", (0.28, 0.11, 0.014), (0.42, F - 0.055, 1.45), wood, bevel=0.002)                  # półeczka
    prop("body", PH + "oil_tin.glb", None, (0.36, F - 0.06, 1.457), rot_z=-20.0, faces=60000)
    prop("body", PH + "lubricant_spray.glb", None, (0.49, F - 0.055, 1.457), rot_z=30.0, faces=60000)
    return [_join("body")]


SCRAP_BACK = 4.14 * PX


def build_scrap_bin():
    """Wózek na złom 0,8 m: wanna z blachy na podwoziu z kółkami, uchwyt z rury, klapa odchylona do tyłu, wanna z górką złomu
    (rury, blachy, pierścienie, śruby, klucze i puszka z Poly Haven)."""
    rust = tile_mat("rust", "rusty_metal_sheet", tile=0.9, tint=(0.5, 0.48, 0.44))
    galv = tile_mat("galv", "metal_plate", tile=0.7, tint=(1.2, 1.24, 1.24), metal=0.8)
    pipe = tile_mat("pipe", "rusty_metal_sheet", tile=0.3, tint=(0.6, 0.55, 0.5), metal=0.6)
    dark = tile_mat("dark", "rusty_metal_sheet", tile=0.4, tint=(0.3, 0.27, 0.24))
    rubber = cmat("rubber", (0.03, 0.03, 0.03), 0.85)
    steel = cmat("steel", (0.42, 0.41, 0.38), 0.42, 0.9)
    W, D, Z0, Z1, T = 0.80, 0.58, 0.22, 0.76, 0.012
    yb = SCRAP_BACK - 0.01
    yc = yb - D * 0.5
    HZ = Z1 - Z0
    for sy in (-1, 1):
        box("body", (W, T, HZ), (0.0, yc + sy * (D * 0.5 - T * 0.5), Z0 + HZ * 0.5), rust)
        box("body", (W + 0.02, 0.025, 0.02), (0.0, yc + sy * (D * 0.5 + 0.002), Z1 - 0.005), rust, bevel=0.004)
    for sx in (-1, 1):
        box("body", (T, D, HZ), (sx * (W * 0.5 - T * 0.5), yc, Z0 + HZ * 0.5), rust)
        box("body", (0.025, D + 0.02, 0.02), (sx * (W * 0.5 + 0.002), yc, Z1 - 0.005), rust, bevel=0.004)
    box("body", (W, D, T), (0.0, yc, Z0 + T * 0.5), rust)
    for x in (-0.22, 0.22):                                        # przetłoczenia na licu
        box("body", (0.035, 0.012, HZ - 0.06), (x, yc - D * 0.5 - 0.005, Z0 + HZ * 0.5), rust, bevel=0.004)
    box("body", (W - 0.03, D - 0.03, 0.01), (0.0, yc, Z1 - 0.09), dark, bevel=0.0)
    for sy in (-1, 1):                                             # podwozie i kółka
        box("body", (W - 0.04, 0.04, 0.03), (0.0, yc + sy * (D * 0.5 - 0.06), Z0 - 0.015), galv, bevel=0.003)
        for sx in (-1, 1):
            wx, wy = sx * (W * 0.5 - 0.1), yc + sy * (D * 0.5 - 0.06)
            box("body", (0.05, 0.008, 0.12), (wx, wy - 0.03, Z0 - 0.07), galv, bevel=0.002)
            box("body", (0.05, 0.008, 0.12), (wx, wy + 0.03, Z0 - 0.07), galv, bevel=0.002)
            cyl("body", 0.08, 0.036, (wx, wy, 0.08), rubber, rot=(90.0, 0.0, 0.0), n=24, bevel=0.006)
            cyl("body", 0.04, 0.04, (wx, wy, 0.08), galv, rot=(90.0, 0.0, 0.0), n=16, bevel=0.003)
    hx = W * 0.5 + 0.1                                             # uchwyt z rury po prawej
    cyl("body", 0.014, D - 0.12, (hx, yc, Z1 + 0.06), galv, rot=(90.0, 0.0, 0.0), n=12)
    for sy in (-1, 1):
        cyl("body", 0.012, 0.16, (W * 0.5 + 0.05, yc + sy * (D * 0.5 - 0.07), Z1 + 0.0), galv, rot=(0.0, 52.0, 0.0), n=10)
    ang = -15.0                                                    # klapa odchylona do tyłu
    LH = 0.42
    a = math.radians(-ang)
    lc = (0.0, yb + 0.01 + LH * 0.5 * math.sin(a), Z1 + 0.01 + LH * 0.5 * math.cos(a))
    box("body", (W + 0.02, 0.012, LH), lc, rust, bevel=0.003, rot=(ang, 0.0, 0.0))
    for x in (-0.25, 0.25):
        box("body", (0.03, 0.012, LH - 0.04), (x, lc[1] - 0.01 * math.cos(a), lc[2] + 0.01 * math.sin(a)), rust, bevel=0.003, rot=(ang, 0.0, 0.0))
    rng = random.Random(11)
    for k in range(28):                                            # górka złomu nad wanną
        p = (rng.uniform(-0.32, 0.32), yc + rng.uniform(-0.2, 0.2), Z1 - 0.04 + rng.uniform(0.0, 0.16))
        r = (rng.uniform(50, 130), rng.uniform(-30, 30), rng.uniform(0, 180))
        kind = k % 5
        if kind == 0:
            cyl("body", rng.uniform(0.015, 0.035), rng.uniform(0.18, 0.42), p, pipe, rot=r, n=14)
        elif kind == 1:
            box("body", (rng.uniform(0.1, 0.25), rng.uniform(0.08, 0.2), 0.006), p, rust, bevel=0.002, rot=r)
        elif kind == 2:
            ring("body", rng.uniform(0.03, 0.06), 0.009, p, steel, rot=r)
        elif kind == 3:
            box("body", (rng.uniform(0.2, 0.4), 0.03, 0.03), p, galv, bevel=0.002, rot=r)
        else:
            cyl("body", 0.008, 0.09, p, steel, rot=r, n=8)
            cyl("body", 0.016, 0.012, p, steel, rot=r, n=6, bevel=0.002)
    prop("body", PH + "pipe_wrench.glb", None, (0.1, yc - 0.05, Z1 + 0.02), rot=(80.0, 0.0, 0.0), rot_z=30.0, faces=2000)
    prop("body", PH + "can_rusted.glb", None, (-0.22, yc + 0.08, Z1 - 0.02), rot=(30.0, 0.0, 0.0), rot_z=60.0, faces=1200)
    prop("body", PH + "combination_wrench.glb", None, (0.24, yc + 0.1, Z1 + 0.04), rot=(10.0, 0.0, 0.0), rot_z=-40.0, faces=1000)
    prop("body", PH + "adjustable_wrench.glb", None, (-0.05, yc + 0.14, Z1 + 0.03), rot=(90.0, 0.0, 0.0), rot_z=10.0, faces=1200)
    return [_join("body")]


PARTS_BACK = 4.25 * PX


def build_parts_cabinet():
    """Szafka na drobne części 0,78 × 1,4 m na rozstawionych nóżkach: 72 szufladki z białego tworzywa z wizytówkami, trzy wysunięte
    (śruby i sprężyny w środku)."""
    paint = tile_mat("paint", "green_metal_rust", tile=1.0, tint=(0.78, 0.88, 0.8), mono=True, rough_k=1.05)
    inner = cmat("inner", (0.04, 0.04, 0.04), 0.9)
    plastic = cmat("plastic", (0.68, 0.68, 0.64), 0.45)
    card = paper_mat("card", (0.78, 0.74, 0.6), lines=14.0)
    steel = cmat("steel", (0.45, 0.44, 0.42), 0.38, 0.9)
    W, H, D, LEG, T = 0.78, 1.40, 0.34, 0.18, 0.015
    yb = PARTS_BACK
    yf = yb - D
    ym = yb - D * 0.5
    for sx in (-1, 1):
        box("body", (T, D, H - LEG), (sx * (W * 0.5 - T * 0.5), ym, LEG + (H - LEG) * 0.5), paint)
        for sy in (-1, 1):
            box("body", (0.03, 0.03, LEG + 0.02), (sx * (W * 0.5 - 0.05), ym + sy * (D * 0.5 - 0.05), (LEG + 0.02) * 0.5 + 0.004), steel,
                bevel=0.003, rot=(sy * 9.0, -sx * 9.0, 0.0))
    box("body", (W + 0.01, D + 0.01, 0.02), (0.0, ym, H - 0.01), paint, bevel=0.004)
    box("body", (W, D, 0.02), (0.0, ym, LEG + 0.01), paint)
    box("body", (W, 0.01, H - LEG), (0.0, yb - 0.005, LEG + (H - LEG) * 0.5), paint)
    box("body", (W - 2 * T, 0.004, H - LEG - 0.04), (0.0, yf + 0.004, LEG + (H - LEG) * 0.5), inner, bevel=0.0)
    NC, NR = 6, 12
    x0, z0 = -W * 0.5 + T + 0.006, LEG + 0.03
    dw, dh = (W - 2 * T - 0.012) / NC, (H - LEG - 0.06) / NR
    out = {(1, 9): 0.07, (3, 5): 0.12, (4, 2): 0.05}
    rng = random.Random(3)
    for i in range(NC):
        for j in range(NR):
            x, z = x0 + (i + 0.5) * dw, z0 + (j + 0.5) * dh
            o = out.get((i, j), 0.0)
            yd = yf - o
            box("body", (dw - 0.008, 0.012, dh - 0.01), (x, yd - 0.004, z), plastic, bevel=0.0015, segs=2)
            box("body", (dw * 0.42, 0.002, dh * 0.26), (x, yd - 0.0105, z + dh * 0.16), card, bevel=0.0)
            box("body", (dw * 0.3, 0.012, 0.01), (x, yd - 0.014, z - dh * 0.2), plastic, bevel=0.003)
            if o > 0.0:
                for sx in (-1, 1):
                    box("body", (0.004, o + 0.02, dh - 0.02), (x + sx * (dw * 0.5 - 0.008), yd + o * 0.5 + 0.004, z), plastic, bevel=0.0)
                box("body", (dw - 0.016, o + 0.02, 0.004), (x, yd + o * 0.5 + 0.004, z - dh * 0.5 + 0.012), plastic, bevel=0.0)
                for k in range(5):
                    cyl("body", 0.004, 0.025, (x + rng.uniform(-0.03, 0.03), yd + rng.uniform(0.01, o), z - dh * 0.5 + 0.02),
                        steel, rot=(rng.uniform(70, 110), 0.0, rng.uniform(0, 180)), n=8, bevel=0.0)
    return [_join("body")]


MODELS = {
    "clean_bench": build_clean_bench,
    "locker_row": build_locker_row,
    "locker_bench": build_locker_bench,
    "pyro_bench": build_pyro_bench,
    "expl_locker": build_expl_locker,
    "reload_bench": build_reload_bench,
    "ammo_shelf": build_ammo_shelf,
    "lab_desk": build_lab_desk,
    "specimen_case": build_specimen_case,
    "gunsmith_bench": build_gunsmith_bench,
    "bench_vice": build_bench_vice,
    "tool_pegboard": build_tool_pegboard,
    "scrap_bin": build_scrap_bin,
    "parts_cabinet": build_parts_cabinet,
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
