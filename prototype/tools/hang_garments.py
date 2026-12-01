"""Ubrania na wieszaku do wnętrz szafek (LOCKER_PLAN.md L3): kurtka uszyta na ciele (art_src/clothes, cloth_garments.py — A-poza) zawieszona
na wieszaku bez ciała. Korpus zostaje w kształcie z noszenia (przypięty w całości — symulacja bez ciała zgniatała go w szmatę), rękawy
(osobne panele siatki) obrócone z A-pozy w dół płynnie od szwu pachy i osiadają w krótkiej symulacji na bryle korpusu. Siatka podzielona
przed symulacją (ok. 3 tys. wierzchołków dawało kanciaste fałdy), tkanina bez metalu. Wieszak (ciemne drewno, stalowy hak) i kurtka
w jednym GLB, hak na górze w z = 0.
Jeśli istnieje wersja uszyta na opuszczonych rękach (`<ubranie>_hang.glb`, `cloth_garments.py --hang=14`), ta jest brana zamiast A-pozy — bez
symulacji, rękawy już wiszą wzdłuż boków. Wieszak z profilu barków (`shoulder_profile`): ramiona pod tkaniną, krótsze niż barki, widać tylko hak.

Uruchomienie (z korzenia repo):
    blender -b --factory-startup -P prototype/tools/hang_garments.py -- [--only=male_scav_m65] [--frames=90]
Wynik: art_src/world/hanging/<ubranie>_hung.glb + hanging.json (wysokość od haka do dołu poły, szerokość) oraz kopia do gry
prototype/art/items3d/hung_<ubranie>.glb (station_state3d.gd wiesza je w szafkach z pełną rozdzielczością tekstur; po imporcie tex_vram.py).
"""
import json
import math
import os
import sys

import bpy
import bmesh
from mathutils import Vector
from mathutils.kdtree import KDTree

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "art_src", "clothes")
OUT = os.path.join(ROOT, "art_src", "world", "hanging")
GARMENTS = ["male_scav_m65", "male_medic_emt_jacket", "female_medic_emt_jacket", "male_hazmat_coverall"]
SHOULDER_DROP = 0.06                                         # m od najwyższego punktu — pas barków przypięty do wieszaka
SHOULDER_HALF = 0.16                                         # m — pół rozpiętości ramion wieszaka (węższe niż barki kurtki)
WELD = 0.003                                                 # m — zgrzew wierzchołków na szwach paneli
SLEEVE_HANG = 10.0                                           # ° od pionu — rękaw po opuszczeniu lekko odchylony od boku kurtki
SLEEVE_HANG_SEWN = 6.0                                       # ° — rękaw uszyty na ręce 14° od pionu: bez ręki zwisa bliżej boku
SLEEVE_BLEND = 0.13                                          # m od szwu pachy — na tej długości obrót rękawa narasta od zera
SLEEVE_CX = 0.25                                             # m — wyspa siatki ze środkiem dalej od osi to rękaw (w A-pozie)
SLEEVE_CX_HANG = 0.19                                        # m — to samo przy rękach opuszczonych (przód kurtki ma środek ok. 0,1 m)
HANGER_IN = 0.045                                            # m — oś ramion wieszaka pod wierzchem barków (cały wieszak w kurtce)

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = next((a.split("=", 1)[1].split(",") for a in args if a.startswith("--only=")), None)
FRAMES = int(next((a.split("=", 1)[1] for a in args if a.startswith("--frames=")), "12"))   # krótko: rękawy osiadają na boku kurtki
SUBDIV = int(next((a.split("=", 1)[1] for a in args if a.startswith("--subdiv=")), "1"))      # podział siatki przed symulacją (fałdy zamiast kanciastych zgnieceń)
SMOOTH = int(next((a.split("=", 1)[1] for a in args if a.startswith("--smooth=")), "0"))      # wygładzenie po symulacji (szum zgnieceń)
OUT_DIR = next((a.split("=", 1)[1] for a in args if a.startswith("--out=")), None)          # podgląd do innego katalogu, bez kopii do gry


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load(name):
    global SLEEVE_CX
    src = os.path.join(SRC, name + "_hang.glb")                 # wersja uszyta na opuszczonych rękach (cloth_garments.py --hang)
    if not os.path.exists(src):
        src = os.path.join(SRC, name + ".glb")
    else:
        SLEEVE_CX = SLEEVE_CX_HANG
    print("SRC", src)
    bpy.ops.import_scene.gltf(filepath=src)
    obs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    if len(obs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    h = max(ob.dimensions)
    if h > 3.0:                                                 # przestrzeń MPFB przed skalowaniem do wzrostu (dm) → metry
        ob.scale = (0.1, 0.1, 0.1)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    # rękawy to osobne panele (wyspy siatki) zszyte z korpusem tylko położeniem — rozpoznane przed zgrzewem po środku daleko od osi
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    xs = [v.co.x for v in bm.verts]
    cx = (min(xs) + max(xs)) * 0.5
    seen, torso_pts = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, grp = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop()
            grp.append(g)
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        vs = {v for g in grp for v in g.verts}
        c = sum((v.co for v in vs), Vector()) / len(vs)
        if not (len(grp) > 200 and abs(c.x - cx) > SLEEVE_CX):
            torso_pts += [v.co.copy() for v in vs]
    n0 = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)    # zgrzew szwów: inaczej niezawieszone panele spadają
    bm.to_mesh(ob.data)
    bm.free()
    print("WELD", n0, "->", len(ob.data.vertices))
    for mat in ob.data.materials:                               # tkanina bez metalu: mapa ORM medyków (B = 0) po kompresji VRAM dawała metaliczne
        p = mat.node_tree.nodes.get("Principled BSDF") if mat and mat.use_nodes else None    # refleksy — granat świecił na jasnoniebiesko
        if p is not None:
            for l in list(p.inputs["Metallic"].links):
                mat.node_tree.links.remove(l)
            p.inputs["Metallic"].default_value = 0.0
    # korpus przypięty w całości (kształt jak w noszeniu, bez zgnieceń), rękawy wolne — opadają w symulacji na zgrzanych szwach pach
    kd = KDTree(len(torso_pts))
    for i, co in enumerate(torso_pts):
        kd.insert(co, i)
    kd.balance()
    pin = ob.vertex_groups.new(name="pin")
    ids = [v.index for v in ob.data.vertices if kd.find(v.co)[2] < WELD * 1.5]
    pin.add(ids, 1.0, "REPLACE")
    print("PIN", len(ids), "of", len(ob.data.vertices))
    if SUBDIV > 0 and SLEEVE_CX != SLEEVE_CX_HANG:              # gęstsza siatka (wersja --hang ma już podwójny budżet): ok. 3 tys. wierzchołków dawało kanciaste fałdy rękawów
        sd = ob.modifiers.new("subdiv", "SUBSURF")              # (podział zachowuje UV i interpoluje grupę „pin”)
        sd.subdivision_type = "SIMPLE"
        sd.levels = SUBDIV
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=sd.name)
        print("SUBDIV", len(ob.data.vertices))
    return ob


def lower_sleeves(ob, cx, hang_deg):
    """Rękawy z A-pozy w dół jak przy opuszczonych rękach: obrót wokół środka pachy w płaszczyźnie barków, płynnie od szwu (waga rośnie
    z odległością od szwu do SLEEVE_BLEND) — rękaw zachowuje kształt rury z ciała; symulacja bez ręki w środku zgniatała go w szmatę."""
    gi = ob.vertex_groups["pin"].index
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    dl = bm.verts.layers.deform.active
    free = {v for v in bm.verts if v[dl].get(gi, 0.0) < 0.5}
    for side in (-1, 1):
        sl = [v for v in free if (v.co.x - cx) * side > 0]
        seam = {e.other_vert(v) for v in sl for e in v.link_edges if e.other_vert(v) not in free}
        if not sl or not seam:
            continue
        piv = sum((v.co for v in seam), Vector()) / len(seam)
        kd = KDTree(len(seam))
        for i, v in enumerate(seam):
            kd.insert(v.co, i)
        kd.balance()
        far = [v.co for v in sl if (v.co - piv).length > 0.2]
        d = sum(far, Vector()) / len(far) - piv
        a0 = math.atan2(d.z, d.x)
        a1 = math.atan2(-math.cos(math.radians(hang_deg)), side * math.sin(math.radians(hang_deg)))
        da = (a1 - a0 + math.pi) % (2.0 * math.pi) - math.pi
        print("SLEEVE", side, "z %.0f° -> %.0f°" % (math.degrees(a0), math.degrees(a1)))
        for v in sl:
            t = min(1.0, kd.find(v.co)[2] / SLEEVE_BLEND)
            a = da * t * t * (3.0 - 2.0 * t)
            r = v.co - piv
            c, s_ = math.cos(a), math.sin(a)
            v.co = piv + Vector((r.x * c - r.z * s_, r.y, r.x * s_ + r.z * c))
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()


def torso_collider(ob):
    """Kopia samego korpusu (wierzchołki z „pin”) jako bryła kolizji — rękaw opiera się o bok kurtki, nie przenika go."""
    col = ob.copy()
    col.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(col)
    gi = col.vertex_groups["pin"].index
    bm = bmesh.new()
    bm.from_mesh(col.data)
    dl = bm.verts.layers.deform.active
    bad = [v for v in bm.verts if v[dl].get(gi, 0.0) < 0.99]
    bmesh.ops.delete(bm, geom=bad, context="VERTS")
    bm.to_mesh(col.data)
    bm.free()
    col.modifiers.new("collision", "COLLISION")
    col.collision.thickness_outer = 0.006
    col.collision.cloth_friction = 6.0
    return col


def shoulder_profile(ob, cx, cy):
    """Wierzch barków korpusu (wierzchołki „pin”) w pasie środka grubości: dla odległości od osi najwyższy punkt tkaniny. Kończy się
    na szwie barku — tam, gdzie wierzch spada w rękaw. Pomija stójkę (środek do 0,13 m)."""
    gi = ob.vertex_groups["pin"].index
    pts = [v.co for v in ob.data.vertices if abs(v.co.y - cy) < 0.05 and any(g.group == gi and g.weight > 0.5 for g in v.groups)]
    prof = []
    for k in range(13, 32):                                     # od 0,13 m: stójka (promień dekoltu 0,085 m + kołnierz) wyżej od barków
        xo = k * 0.01
        zs = [p.z for p in pts if abs(abs(p.x - cx) - xo) < 0.008]
        if not zs:
            break
        z = max(zs)
        if prof and prof[-1][1] - z > 0.03:                     # szew barku: dalej już rękaw
            break
        prof.append((xo, z))
    print("SHOULDER", " ".join("%.2f:%.3f" % p for p in prof))
    return prof


def hanger(prof, top_z, cx, cy):
    """Drewniany wieszak pod barkami kurtki: ramiona idą wzdłuż wierzchu barków HANGER_IN pod tkaniną i kończą się przed szwem barku
    (cały w środku kurtki, widać tylko stalowy hak nad stójką)."""
    wood = bpy.data.materials.new("hanger_wood")
    wood.use_nodes = True
    wood.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.075, 0.04, 1)   # ciemny, olejowany buk
    wood.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6
    steel = bpy.data.materials.new("hanger_steel")
    steel.use_nodes = True
    p = steel.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0.55, 0.55, 0.52, 1)
    p.inputs["Metallic"].default_value = 1.0
    p.inputs["Roughness"].default_value = 0.35
    pts = [(0.0, prof[0][1] - HANGER_IN + 0.01)] + [(xo, z - HANGER_IN) for xo, z in prof]   # środek pod stójką nieco wyżej
    pts[-1] = (pts[-1][0] - 0.02, pts[-1][1])                   # koniec ramienia 2 cm przed szwem rękawa
    parts = []
    for s in (-1, 1):
        for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
            a, b = Vector((cx + s * x0, cy, z0)), Vector((cx + s * x1, cy, z1))
            d = b - a
            bpy.ops.mesh.primitive_cube_add(size=1.0)
            seg = bpy.context.active_object
            seg.scale = (d.length + 0.004, 0.022, 0.018 if x1 > 0.06 else 0.022)
            seg.location = (a + b) * 0.5
            seg.rotation_euler = (0, -math.atan2(d.z, d.x), 0)
            seg.data.materials.append(wood)
            parts.append(seg)
    zc = pts[0][1]
    stem_top = top_z + 0.02
    bpy.ops.mesh.primitive_cylinder_add(radius=0.0025, depth=stem_top - zc, location=(cx, cy, (stem_top + zc) * 0.5))
    stem = bpy.context.active_object
    stem.data.materials.append(steel)
    parts.append(stem)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.022, minor_radius=0.0025, location=(cx, cy, stem_top + 0.02), rotation=(math.radians(90), 0, 0))
    hook = bpy.context.active_object
    hook.data.materials.append(steel)
    parts.append(hook)
    return parts


def hang(name):
    reset()
    ob = load(name)
    me = ob.data
    zs = [v.co.z for v in me.vertices]
    zmax = max(zs)
    xs = [v.co.x for v in me.vertices]
    cx = (min(xs) + max(xs)) * 0.5
    ys = [v.co.y for v in me.vertices]
    cy = (min(ys) + max(ys)) * 0.5
    sewn = SLEEVE_CX == SLEEVE_CX_HANG
    prof = shoulder_profile(ob, cx, cy)
    if not sewn:                                                # kurtka z A-pozy: rękawy w dół i osiadanie w symulacji
        lower_sleeves(ob, cx, SLEEVE_HANG)
        col = torso_collider(ob)
        bpy.context.view_layer.objects.active = ob
        cl = ob.modifiers.new("cloth", "CLOTH")
        st = cl.settings
        st.quality = 10
        st.mass = 0.35
        st.tension_stiffness = st.compression_stiffness = 150.0
        st.shear_stiffness = 60.0
        st.bending_stiffness = 6.0
        st.vertex_group_mass = "pin"
        st.air_damping = 2.0
        cs = cl.collision_settings
        cs.collision_quality = 3
        cs.distance_min = 0.004
        cs.use_self_collision = False
        sc = bpy.context.scene
        sc.frame_start, sc.frame_end = 1, FRAMES
        cl.point_cache.frame_start, cl.point_cache.frame_end = 1, FRAMES
        for f in range(1, FRAMES + 1):
            sc.frame_set(f)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=cl.name)
        sc.frame_set(1)
        bpy.data.objects.remove(col, do_unlink=True)
    # uszyta na rękach w dół (--hang): kształt z szycia bez symulacji — rękawy bez ręki w środku rozrywały się na szwie pachy
    if SMOOTH > 0:                                              # wygładzenie szumu zgnieceń bez kurczenia (Laplace z zachowaniem objętości)
        sm = ob.modifiers.new("smooth", "LAPLACIANSMOOTH")
        sm.iterations = SMOOTH
        sm.lambda_factor = 0.6
        sm.use_volume_preserve = True
        sm.use_normalized = True
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier=sm.name)
    zs2 = [v.co.z for v in ob.data.vertices]
    print("SIM", name, "z %.3f..%.3f" % (min(zs2), max(zs2)))
    me.shade_smooth()
    parts = hanger(prof, zmax, cx, cy)
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts + [ob]:
        o.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    zs = [v.co.z for v in ob.data.vertices]
    xs = [v.co.x for v in ob.data.vertices]
    top, bot = max(zs), min(zs)
    for v in ob.data.vertices:                                  # hak na górze w (cx, cy, 0)
        v.co -= Vector((cx, cy, top))
    out = OUT_DIR or OUT
    os.makedirs(out, exist_ok=True)
    path = os.path.join(out, name + "_hung.glb")
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_image_format="JPEG",
                              export_image_quality=90, export_animations=False, export_apply=True)
    if OUT_DIR is None:
        import shutil
        shutil.copyfile(path, os.path.join(ROOT, "prototype", "art", "items3d", "hung_%s.glb" % name))
    print("HUNG", name, "height %.3f width %.3f" % (top - bot, max(xs) - min(xs)))
    return {"height": round(top - bot, 4), "width": round(max(xs) - min(xs), 4)}


def main():
    info_path = os.path.join(OUT, "hanging.json")
    info = json.load(open(info_path)) if os.path.exists(info_path) else {}
    for g in GARMENTS:
        if ONLY and g not in ONLY:
            continue
        info[g] = hang(g)
    os.makedirs(OUT, exist_ok=True)
    with open(info_path, "w") as f:
        json.dump(info, f, indent=1)
    print("DONE-HANG")


main()
