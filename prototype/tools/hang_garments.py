"""Ubrania na wieszaku do wnętrz szafek (LOCKER_PLAN.md L3): kurtka uszyta na ciele (art_src/clothes, cloth_garments.py — A-poza) zawieszona
na wieszaku bez ciała. Barki przypięte do ramion wieszaka, reszta opada pod własnym ciężarem w symulacji tkaniny z kolizją własną — rękawy
schodzą z A-pozy wzdłuż boków, poły wiszą pionowo. Wieszak (drewniany, z hakiem) i kurtka w jednym GLB, hak na górze w z = 0.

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

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "art_src", "clothes")
OUT = os.path.join(ROOT, "art_src", "world", "hanging")
GARMENTS = ["male_scav_m65", "male_medic_emt_jacket", "female_medic_emt_jacket", "male_hazmat_coverall"]
SHOULDER_DROP = 0.06                                         # m od najwyższego punktu — pas barków przypięty do wieszaka
SHOULDER_HALF = 0.19                                         # m — pół rozpiętości ramion wieszaka
WELD = 0.003                                                 # m — zgrzew wierzchołków na szwach paneli

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
ONLY = next((a.split("=", 1)[1].split(",") for a in args if a.startswith("--only=")), None)
FRAMES = int(next((a.split("=", 1)[1] for a in args if a.startswith("--frames=")), "90"))


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def load(name):
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, name + ".glb"))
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
    # panele (rękawy, przody, tył, kołnierz) są zszyte tylko położeniem — zgrzew na szwach, inaczej niezawieszone panele spadają
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    n0 = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=WELD)
    bm.to_mesh(ob.data)
    bm.free()
    print("WELD", n0, "->", len(ob.data.vertices))
    return ob


def hanger(top_z, cx, cy):
    """Drewniany wieszak: ramiona łukiem w dół do barków, poprzeczka, stalowy hak nad środkiem (hak na z = top_z + hak)."""
    wood = bpy.data.materials.new("hanger_wood")
    wood.use_nodes = True
    wood.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.36, 0.22, 0.12, 1)
    wood.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.6
    steel = bpy.data.materials.new("hanger_steel")
    steel.use_nodes = True
    p = steel.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0.55, 0.55, 0.52, 1)
    p.inputs["Metallic"].default_value = 1.0
    p.inputs["Roughness"].default_value = 0.35
    parts = []
    for s in (-1, 1):                                           # ramiona: lekko w dół ku końcom
        bpy.ops.mesh.primitive_cube_add(size=1.0)
        a = bpy.context.active_object
        a.scale = (SHOULDER_HALF, 0.012, 0.014)
        a.location = (cx + s * SHOULDER_HALF * 0.5, cy, top_z - 0.018)
        a.rotation_euler = (0, s * math.radians(12.0), 0)
        a.data.materials.append(wood)
        parts.append(a)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.022, minor_radius=0.0025, location=(cx, cy, top_z + 0.04), rotation=(math.radians(90), 0, 0))
    hook = bpy.context.active_object
    hook.data.materials.append(steel)
    parts.append(hook)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.0025, depth=0.03, location=(cx, cy, top_z + 0.004))
    stem = bpy.context.active_object
    stem.data.materials.append(steel)
    parts.append(stem)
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
    pin = ob.vertex_groups.new(name="pin")
    ids = [v.index for v in me.vertices if v.co.z > zmax - SHOULDER_DROP and abs(v.co.x - cx) < SHOULDER_HALF]
    pin.add(ids, 1.0, "REPLACE")
    print("PIN", name, len(ids), "of", len(me.vertices), "zmax %.3f cx %.3f" % (zmax, cx))
    # niewidoczny tors (płaski klin): rękawy opadają po bokach i opierają się o niego, poły wiszą — bez kolizji własnej, która przy
    # nałożonych warstwach (kieszenie, listwy) rozsadzała symulację
    zmin = min(zs)
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    torso = bpy.context.active_object
    torso.scale = (SHOULDER_HALF * 1.7, 0.11, (zmax - zmin) * 0.85)
    torso.location = (cx, cy, zmax - (zmax - zmin) * 0.47)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    torso.modifiers.new("collision", "COLLISION")
    torso.collision.thickness_outer = 0.01
    torso.collision.cloth_friction = 5.0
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
    bpy.data.objects.remove(torso, do_unlink=True)
    zs2 = [v.co.z for v in ob.data.vertices]
    print("SIM", name, "z %.3f..%.3f" % (min(zs2), max(zs2)))
    me.shade_smooth()
    parts = hanger(zmax - 0.01, cx, cy)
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
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + "_hung.glb")
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_image_format="JPEG",
                              export_image_quality=90, export_animations=False, export_apply=True)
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
