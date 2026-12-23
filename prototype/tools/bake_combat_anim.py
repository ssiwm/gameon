"""Autorskie klipy obsługi broni na kanonicznym szkielecie MPFB, bez zmiany modeli.

blender -b --factory-startup -P prototype/tools/bake_combat_anim.py
Wynik: art/char3d/anim/combat_*.glb, combat_motion.gd oraz art_src/animations/combat.blend.
Klipy są nakładkami na lokomocję; nogi zachowują kontakt przez końcowe IK gry.
Pozy kluczowe: przygotowanie → rozpęd → kontakt (45%) → wybieg → powrót.
Zapis .blend zachowuje akcje do dalszego dostrajania przez animatora.
"""
import math
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "prototype/art/char3d/anim"
FPS = 60

# Stopnie w układzie postaci: pochylenie bioder, skręt, kręgosłup, głowa; przesunięcie bioder w metrach.
POSES = {
    "combat_chop": [
        (0, 0, 0, 0, 0, 0, 0), (.12, -3, -5, -2, 2, -.015, .008),
        (.28, -8, -16, -7, 7, -.025, .015), (.38, -2, -5, 2, 3, .008, -.006),
        (.45, 9, 12, 6, -7, .035, -.045), (.56, 11, 15, 7, -8, .035, -.055),
        (.72, 5, 7, 3, -3, .018, -.025), (1, 0, 0, 0, 0, 0, 0),
    ],
    "combat_slash": [
        (0, 0, 0, 0, 0, 0, 0), (.22, -4, -19, -4, 4, -.020, .010),
        (.45, 7, 18, 5, -5, .030, -.025), (.60, 8, 23, 4, -5, .025, -.020),
        (.78, 3, 8, 1, -2, .008, -.010), (1, 0, 0, 0, 0, 0, 0),
    ],
    "combat_reload": [
        (0, 0, 0, 0, 0, 0, 0), (.18, 2, -4, 2, -10, 0, -.008),
        (.38, 2, -7, 3, -14, 0, -.012), (.62, 3, -3, 3, -16, .003, -.012),
        (.80, 2, 1, 1, -10, 0, -.006), (1, 0, 0, 0, 0, 0, 0),
    ],
    "combat_fire_rifle": [(0, 0, 0, 0, 0, 0, 0), (.08, -1.8, -1.2, -.8, 1.3, -.005, -.003), (.3, -.8, -.5, -.4, .6, -.002, -.001), (1, 0, 0, 0, 0, 0, 0)],
    "combat_fire_pistol": [(0, 0, 0, 0, 0, 0, 0), (.08, -1.2, -1, -1.5, 1.2, -.003, -.002), (.3, -.6, -.4, -.8, .5, -.001, -.001), (1, 0, 0, 0, 0, 0, 0)],
    "combat_fire_heavy": [(0, 0, 0, 0, 0, 0, 0), (.08, -3, -1.8, -1.4, 2, -.009, -.005), (.35, -1.2, -.8, -.7, .8, -.003, -.002), (1, 0, 0, 0, 0, 0, 0)],
}
# Tor broni w ciosie: [faza, wartość]. blade — kąt broni nad linią celu (°), aim — jaka część kąta celu obraca tor, hand — rękojeść od prawego barku (m),
# left — wolna lewa dłoń od lewego barku (m), slide — lewa dłoń na trzonku od rękojeści (m). Trafienie w fazie .45; początek i koniec to garda.
# Broń zostaje za przedramieniem, więc nadgarstek zgina się najwyżej o ok. 60°, a dłonie i trzonek mijają hełm.
MOTION = {
    "chop": {
        "blade": [[0, 54], [.12, 56], [.24, 100], [.30, 108], [.36, 64], [.45, -36], [.58, -38], [.74, -20], [1, 54]],
        "aim": [[0, .5], [.24, .15], [.30, .2], [.45, 1], [.62, .9], [1, .5]],
        "hand": [[0, (.30, -.23, .06)], [.12, (.36, .02, -.02)], [.24, (.38, .32, -.05)], [.30, (.38, .34, -.06)], [.36, (.44, .18, -.08)],
                 [.45, (.36, -.24, -.07)], [.58, (.30, -.27, -.05)], [.74, (.31, -.25, -.02)], [1, (.30, -.23, .06)]],
        "slide": [[0, .20], [.12, .24], [.28, .24], [.45, .13], [.65, .13], [1, .20]],
    },
    "slash": {
        "blade": [[0, 52], [.22, 128], [.34, 80], [.45, 14], [.60, -18], [.78, 14], [1, 52]],
        "aim": [[0, 1], [1, 1]],
        "hand": [[0, (.30, -.23, .06)], [.11, (.14, .01, .15)], [.23, (-.07, .24, .20)], [.34, (.26, .20, .11)], [.45, (.48, -.15, .01)], [.60, (.38, -.42, -.02)],
                 [.78, (.30, -.36, .03)], [1, (.30, -.23, .06)]],
        "left": [[0, (.10, -.42, -.08)], [.22, (.27, -.24, -.08)], [.34, (.20, -.32, -.10)], [.45, (.10, -.40, -.13)], [.60, (.08, -.41, -.14)],
                 [.78, (.09, -.42, -.11)], [1, (.10, -.42, -.08)]],
    },
}


def gd(value):
    """Wartość krzywej jako literał GDScript; krotka to Vector3."""
    return f"Vector3({', '.join(f'{v:g}' for v in value)})" if isinstance(value, tuple) else f"{value:g}"


def motion_source():
    out = "extends RefCounted\n## Dane toru broni z tools/bake_combat_anim.py; edytuj generator.\nconst CURVES := {\n"
    for style, curves in MOTION.items():
        out += f'\t"{style}": {{\n'
        for key, keys in curves.items():
            out += f'\t\t"{key}": [' + ", ".join(f"[{t:g}, {gd(v)}]" for t, v in keys) + "],\n"
        out += "\t},\n"
    return out + "}\n"


def bone(arm, short):
    return next(b for b in arm.pose.bones if b.name.endswith(short))


def rotate(pb, axis, degrees):
    m = pb.matrix.copy()
    rot = Matrix.Rotation(math.radians(degrees), 4, axis)
    m = rot @ m
    m.translation = pb.matrix.translation
    pb.matrix = m
    bpy.context.view_layer.update()


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(ROOT / "prototype/art/char3d/mpfb/male_scav.glb"))
arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
for obj in list(bpy.data.objects):
    if obj != arm:
        bpy.data.objects.remove(obj, do_unlink=True)
arm.animation_data_clear()
mesh = bpy.data.meshes.new("clip_anchor")
mesh.from_pydata([(0, 0, 0), (.001, 0, 0), (0, 0, .001)], [], [(0, 1, 2)])
anchor = bpy.data.objects.new("clip_anchor", mesh)
bpy.context.collection.objects.link(anchor)
anchor.parent = arm
for b in arm.data.bones:
    anchor.vertex_groups.new(name=b.name)
anchor.vertex_groups[bone(arm, "Hips").name].add([0, 1, 2], 1, "REPLACE")
anchor.modifiers.new("arm", "ARMATURE").object = arm
OUT.mkdir(parents=True, exist_ok=True)
sc = bpy.context.scene
sc.render.fps = FPS
sc.frame_start = 0
sc.frame_end = FPS

for name, poses in POSES.items():
    action = bpy.data.actions.new(name)
    arm.animation_data_create().action = action
    for u, lean, twist, spine, head, forward, up in poses:
        frame = round(u * FPS)
        sc.frame_set(frame)
        for pb in arm.pose.bones:
            pb.matrix_basis = Matrix.Identity(4)
            pb.rotation_mode = "QUATERNION"
        bpy.context.view_layer.update()
        hips = bone(arm, "Hips")
        m = hips.matrix.copy()
        m.translation += Vector((forward, 0, up))
        hips.matrix = m
        bpy.context.view_layer.update()
        rotate(hips, "Y", lean)
        rotate(hips, "Z", twist * .4)
        for b in ["Spine", "Spine1", "Spine2"]:
            rotate(bone(arm, b), "Y", spine / 3)
            rotate(bone(arm, b), "Z", twist * .2)
        rotate(bone(arm, "Head"), "Y", head)
        for pb in arm.pose.bones:
            pb.keyframe_insert("rotation_quaternion", frame=frame)
            if pb == hips:
                pb.keyframe_insert("location", frame=frame)
    for layer in action.layers:
        for strip in layer.strips:
            for bag in strip.channelbags:
                for fc in bag.fcurves:
                    for k in fc.keyframe_points:
                        k.interpolation = "BEZIER"
                        k.handle_left_type = k.handle_right_type = "AUTO_CLAMPED"
    for obj in bpy.data.objects:
        obj.select_set(obj in (arm, anchor))
    bpy.context.view_layer.objects.active = arm
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", use_selection=True,
                              export_animations=True, export_animation_mode="ACTIVE_ACTIONS",
                              export_force_sampling=True, export_optimize_animation_size=False,
                              export_materials="NONE", export_apply=False)
    action.use_fake_user = True
    print(f"COMBAT OK {name}")

(OUT / "combat_motion.gd").write_text(motion_source(), encoding="utf-8")
source = ROOT / "art_src/animations/combat.blend"
source.parent.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.save_as_mainfile(filepath=str(source))
print("COMBAT SOURCE", source)
