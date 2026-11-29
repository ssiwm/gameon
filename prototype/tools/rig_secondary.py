"""Wtórny ruch wrogów (ANIM_QUALITY_PLAN.md A6b): dokłada do gotowego modelu łańcuchy kości dla luźnych części i przelicza ich wagi.
Kości łańcuchów prowadzi w grze SpringBoneSimulator3D (`enemy3d.gd`, SPEC `springs`) — sam widok.

    blender -b --factory-startup -P prototype/tools/rig_secondary.py -- kaplan [--preview=PREFIX]

Źródło: `art_src/enemies_f4/<rodzaj>_base.glb` — model po `prep_enemy3d.py` bez łańcuchów (u Kapłana pełne źródło `kaplan_rig.glb`
nie przetrwało, więc wejściem jest gotowy model z gry). Wynik: `prototype/art/enemy3d/<rodzaj>.glb`.

Rodzaje łańcuchów:
- `hang` (przedmiot na sznurku: czaszka, kość) — wierzchołki w elipsoidzie przedmiotu przechodzą na kości łańcucha, brzeg elipsoidy miękko
  wraca do dotychczasowych wag; pierwsza kość to sznurek od pasa;
- `hem` (dół szaty przy nodze) — łańcuch wisi z bioder; wierzchołki szaty tej nogi (dalej od osi goleni niż `leg_r`) poniżej `top`
  oddają mu część wagi (`share`) rosnącą ku dołowi, a reszta zostaje przy nodze — szata częściowo idzie z krokiem, a częściowo wisi
  i się kołysze. Łańcuch jako dziecko uda dostawał każde szarpnięcie IK nogi (wahania do 60° w trzy klatki).

Współrzędne: układ modelu z gry (Blender po imporcie glTF): +X przód, +Y lewa strona postaci, +Z w górę, metry.
`--preview=PREFIX`: rendery kontrolne wag (spoczynek i łańcuchy odchylone o 35°) — PREFIX_rest.png, PREFIX_swing.png.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC_DIR = os.path.join(ROOT, "art_src", "enemies_f4")
OUT_DIR = os.path.join(ROOT, "prototype", "art", "enemy3d")

# Punkty łańcucha: głowa pierwszej kości, potem końce kolejnych. Nazwy kości bez przedrostka `mixamorig:` — gra rozpoznaje je po nazwie
# (SPEC „springs” w enemy3d.gd: korzeń i koniec łańcucha).
CHAINS = {
    "kaplan": [
        # czaszka na sznurku po prawej stronie postaci (−Y), u pasa — wierzchołki z jasnej tekstury: x 0,08–0,19, y −0,20…−0,03, z 0,72–0,86
        {"kind": "hang", "name": "skull", "parent": "mixamorig:Hips",
         "points": [(0.10, -0.13, 0.95), (0.125, -0.135, 0.865), (0.14, -0.14, 0.72)],
         "centre": (0.138, -0.135, 0.795), "radii": (0.062, 0.072, 0.088), "min_x": 0.075},
        # kość z przodu na środku: x 0,12–0,18, y −0,04…0,03, z 0,72–0,85
        {"kind": "hang", "name": "bone", "parent": "mixamorig:Hips",
         "points": [(0.12, -0.005, 0.95), (0.145, -0.008, 0.86), (0.155, -0.008, 0.72)],
         "centre": (0.152, -0.008, 0.785), "radii": (0.042, 0.05, 0.08), "min_x": 0.11},
        # dół szaty: po łańcuchu przy każdej nodze
        {"kind": "hem", "name": "hem_l", "parent": "mixamorig:Hips", "thigh": "mixamorig:LeftUpLeg", "leg": "mixamorig:LeftLeg",
         "points": [(-0.005, 0.15, 0.56), (-0.005, 0.155, 0.34), (-0.005, 0.16, 0.12)], "top": 0.58, "full": 0.30, "share": 0.6, "leg_r": (0.065, 0.095)},
        {"kind": "hem", "name": "hem_r", "parent": "mixamorig:Hips", "thigh": "mixamorig:RightUpLeg", "leg": "mixamorig:RightLeg",
         "points": [(0.005, -0.15, 0.56), (0.005, -0.155, 0.34), (0.005, -0.16, 0.12)], "top": 0.58, "full": 0.30, "share": 0.6, "leg_r": (0.065, 0.095)},
    ],
}


def arg(name, default=None):
    for a in sys.argv[sys.argv.index("--") + 1:]:
        if a.startswith(name + "="):
            return a.split("=", 1)[1]
    return default


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def bone_names(chain):
    return ["%s_%d" % (chain["name"], i + 1) for i in range(len(chain["points"]) - 1)]


def add_bones(arm, chains):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    inv = arm.matrix_world.inverted()
    for ch in chains:
        parent = eb[ch["parent"]]
        for i, name in enumerate(bone_names(ch)):
            if name in eb:
                raise RuntimeError("model ma już kość %s — wejściem ma być model bez łańcuchów (*_base.glb)" % name)
            b = eb.new(name)
            b.head = inv @ Vector(ch["points"][i])
            b.tail = inv @ Vector(ch["points"][i + 1])
            b.parent = parent
            b.use_connect = i > 0
            b.roll = 0.0
            parent = b
    bpy.ops.object.mode_set(mode="OBJECT")


def seg_dist(p, a, b):
    """Odległość punktów p (N×3) od odcinka a–b i położenie rzutu 0..1."""
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(float(ab @ ab), 1e-9), 0.0, 1.0)
    return np.linalg.norm(p - (a + t[:, None] * ab), axis=1), t


def reweight(body, arm, chains):
    me = body.data
    pts = np.array([(body.matrix_world @ v.co)[:] for v in me.vertices])
    n = len(pts)
    groups = {g.name: g.index for g in body.vertex_groups}
    # dotychczasowe wagi: macierz N × liczba grup
    w = np.zeros((n, len(body.vertex_groups) + 16))
    for v in me.vertices:
        for g in v.groups:
            w[v.index, g.group] = g.weight
    take_total = np.zeros(n)
    new_cols = {}
    # ręce i dłonie nigdy na łańcuchach: w spoczynku dłonie wiszą przy pasie i szacie, a palce przepięte na dół szaty kołysały się z nią
    arm_w = sum(w[:, gi] for gname, gi in groups.items() if gname.endswith(("Arm", "ForeArm", "Hand", "Shoulder")))
    free = 1.0 - smoothstep(0.0, 0.02, arm_w)
    for ch in chains:
        names = bone_names(ch)
        for name in names:
            g = body.vertex_groups.new(name=name)
            groups[name] = g.index
        p = [np.array(q) for q in ch["points"]]
        if ch["kind"] == "hang":
            c = np.array(ch["centre"])
            r = np.array(ch["radii"])
            e = np.linalg.norm((pts - c) / r, axis=1)                 # 1 = brzeg elipsoidy
            # przedmiot sztywny: pełna waga wewnątrz, krótki brzeg (miękki brzeg rozmazywał przedmiot między kośćmi przy wahnięciu)
            take = (1.0 - smoothstep(0.88, 1.0, e)) * smoothstep(ch["min_x"] - 0.006, ch["min_x"] + 0.006, pts[:, 0])
            # przedmiot w całości na drugiej kości (podział na sznurek i przedmiot rozrywał czaszkę przy wahnięciu);
            # pierwsza kość to sam sznurek — oś wahadła od pasa, bez wierzchołków
            parts = [np.zeros(n), take]
        else:
            leg = arm.data.bones[ch["leg"]]
            a = np.array((arm.matrix_world @ leg.head_local)[:])
            b = np.array((arm.matrix_world @ leg.tail_local)[:])
            d, _ = seg_dist(pts, a, b)
            robe = smoothstep(ch["leg_r"][0], ch["leg_r"][1], d)
            side = np.sign(pts[:, 1]) == np.sign(p[0][1])
            # waga z dotychczasowego skinningu: ta noga musi przeważać nad drugą (szata między nogami zostaje przy obu)
            mine = w[:, groups[ch["thigh"]]] + w[:, groups[ch["leg"]]]
            other_name = ch["thigh"].replace("Left", "#").replace("Right", "Left").replace("#", "Right")
            other = w[:, groups[other_name]] + w[:, groups[other_name.replace("UpLeg", "Leg")]]
            # szata tej nogi: wierzchołek musi mieć wagę tej nogi (bez niej różnica dawała połowę — tak przeszły palce) i przeważać nad drugą
            own = np.where(side, 1.0, 0.0) * smoothstep(0.05, 0.2, mine) * smoothstep(0.0, 0.3, mine - other + 0.15)
            down = smoothstep(ch["top"], ch["full"], pts[:, 2])
            # wierzchołki ze stopą zostają przy nodze: enemy3d.gd liczy z nich podeszwę (`_prepare_soles`, waga stopy ≥ 0,4), a ich
            # zmiana przesuwała postawienie stóp (poślizg 5 cm w teście ruchu)
            foot = sum(w[:, gi] for gname, gi in groups.items() if "Foot" in gname or "Toe" in gname)
            take = ch["share"] * down * robe * own * (1.0 - smoothstep(0.02, 0.1, foot))
            k2 = smoothstep(p[1][2] + 0.06, p[1][2] - 0.06, pts[:, 2])
            parts = [take * (1.0 - k2), take * k2]
        parts = [part * free for part in parts]
        take = np.minimum(sum(parts), 1.0 - take_total)
        scale = np.where(sum(parts) > 1e-9, take / np.maximum(sum(parts), 1e-9), 0.0)
        for name, part in zip(names, parts):
            new_cols[name] = new_cols.get(name, np.zeros(n)) + part * scale
        take_total += take
        print("CHAIN", ch["name"], "wierzchołki > 0,95: %d, > 0,5: %d, > 0,05: %d" % (int((take > 0.95).sum()), int((take > 0.5).sum()), int((take > 0.05).sum())))
    # stare wagi zmniejszone o to, co przejęły łańcuchy; potem maks. cztery wpływy i normalizacja — tylko w wierzchołkach łańcuchów,
    # reszta siatki zostaje bit w bit jak w bazie
    w *= (1.0 - take_total)[:, None]
    for name, col in new_cols.items():
        w[:, groups[name]] = col
    touched = np.nonzero(take_total > 1e-9)[0]
    if (arm_w[touched] > 0.0).any():
        raise RuntimeError("wierzchołki rąk na łańcuchach: %d" % int((arm_w[touched] > 0.0).sum()))
    for i in touched:
        for g in list(me.vertices[int(i)].groups):
            body.vertex_groups[g.group].remove([int(i)])
    for i in (int(t) for t in touched):
        row = w[i]
        idx = np.argsort(-row)[:4]
        tot = float(row[idx].sum())
        if tot <= 1e-9:
            raise RuntimeError("wierzchołek bez wag: %d" % i)
        for j in idx:
            if row[j] > 1e-6:
                body.vertex_groups[int(j)].add([i], float(row[j] / tot), "REPLACE")


def preview(arm, chains, prefix):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "FLAT"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x = 900
    sc.render.resolution_y = 1000
    sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.3, 0.3, 0.3)
    cam = bpy.data.cameras.new("c")
    cam.type = "ORTHO"
    cam.ortho_scale = 1.1
    co = bpy.data.objects.new("c", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    co.location = (1.6, -2.2, 0.62)
    co.rotation_euler = (math.radians(90), 0, math.radians(36))
    sc.render.filepath = prefix + "_rest.png"
    bpy.ops.render.render(write_still=True)
    for ch in chains:
        for name in bone_names(ch)[:1]:
            pb = arm.pose.bones[name]
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (0.0, 0.0, math.radians(35.0))     # wokół osi kości Z: wahnięcie w bok/przód
    bpy.context.view_layer.update()
    sc.render.filepath = prefix + "_swing.png"
    bpy.ops.render.render(write_still=True)
    for ch in chains:
        for name in bone_names(ch):
            arm.pose.bones[name].rotation_euler = (0.0, 0.0, 0.0)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    kind = argv[0]
    chains = CHAINS[kind]
    src = os.path.join(SRC_DIR, kind + "_base.glb")
    dst = os.path.join(OUT_DIR, kind + ".glb")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    for o in list(bpy.data.objects):
        if o.type == "MESH" and len(o.vertex_groups) == 0:
            bpy.data.objects.remove(o, do_unlink=True)          # kształt kości z importera glTF (Icosphere)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    body = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    add_bones(arm, chains)
    reweight(body, arm, chains)
    pre = arg("--preview")
    if pre:
        preview(arm, chains, pre)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=88,
                              export_animations=False, export_apply=False)
    print("OK", dst)


main()
