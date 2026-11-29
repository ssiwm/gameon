"""Wtórny ruch wrogów (ANIM_QUALITY_PLAN.md A6b): dokłada do gotowego modelu łańcuchy kości dla luźnych części i przelicza ich wagi.
Kości łańcuchów prowadzi w grze SpringBoneSimulator3D (`enemy3d.gd`, SPEC `springs`) — sam widok.

    blender -b --factory-startup -P prototype/tools/rig_secondary.py -- kaplan|rzeznik [--preview=PREFIX]

Źródło: `art_src/enemies_f4/<rodzaj>_base.glb` — model po `prep_enemy3d.py` bez łańcuchów (prep zapisuje go tam sam dla rodzajów z `SECONDARY`
i potem uruchamia ten skrypt). Wynik: `prototype/art/enemy3d/<rodzaj>.glb`.

Rodzaje łańcuchów:
- `hang` (przedmiot na sznurku: czaszka, kość) — wierzchołki w elipsoidzie przedmiotu przechodzą na kości łańcucha, brzeg elipsoidy miękko
  wraca do dotychczasowych wag; pierwsza kość to sznurek od pasa;
- `skirt` (dół długiej szaty) — pierścień `count` łańcuchów z bioder; wierzchołki szaty (dalej od kości nóg niż `leg_r`) poniżej `top`
  przechodzą na nie z udziałem rosnącym do `share` w `full`, rozdzielone po kącie między dwa sąsiednie łańcuchy (Kapłan v2);
  z `arc` (rad, względem przodu) to łuk zamiast pierścienia — łańcuchy rozstawione od `arc[0]` do `arc[1]`, poza łukiem udział gaśnie
  w `arc_fade`, a `min_x` bierze tylko wierzchołki przed biodrem (fartuch Rzeźnika v2: 5 łańcuchów z przodu, plecy zostają przy ciele);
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
        # Kapłan v2 (Meshy, wysokość 1,8 m). Czaszka na sznurku po prawej stronie postaci (−Y), u pasa — pomarańczowe wierzchołki
        # tekstury: x 0,05–0,15, y −0,195…−0,108, z 0,77–0,88; sznurek od pasa z ≈ 0,94
        {"kind": "hang", "name": "skull", "parent": "mixamorig:Hips",
         "points": [(0.09, -0.125, 0.94), (0.10, -0.158, 0.885), (0.10, -0.165, 0.79)],
         "centre": (0.10, -0.152, 0.833), "radii": (0.066, 0.062, 0.064), "min_x": 0.035},
        # kość z przodu na środku: x 0,12–0,18, y −0,024…0,024, z 0,75–0,87
        {"kind": "hang", "name": "bone", "parent": "mixamorig:Hips",
         "points": [(0.14, 0.0, 0.93), (0.152, -0.002, 0.875), (0.155, -0.002, 0.755)],
         "centre": (0.153, -0.002, 0.814), "radii": (0.05, 0.04, 0.078), "min_x": 0.11},
        # dół szaty: pierścień łańcuchów wokół osi bioder (`skirt`, punkty na zewnętrznej powierzchni szaty liczone z siatki). Szata jest dłuższa
        # od uda (rąbek z ≈ 0,2, kolano 0,52): w klęku snu biodra schodzą o 0,48 m, więc dół szaty z wagami bioder i ud wchodził 0,24 m
        # w podłogę. Na łańcuchach (pełny udział od `full` w dół) leży na ziemi (enemy3d.gd `_chains_above_floor`), a w chodzie nogi
        # odpychają go kapsułami na kościach ud i goleni (`skirt` w SPEC).
        {"kind": "skirt", "name": "hem", "parent": "mixamorig:Hips", "count": 8, "levels": (0.62, 0.40, 0.17), "top": 0.70, "full": 0.42,
         "share": 1.0, "leg_r": (0.055, 0.085)},
    ],
    "rzeznik": [
        # Rzeźnik v2 (Meshy, wysokość 1,8 m): fartuch — płat przed nogami od pasa (z ≈ 0,85) do poszarpanego rąbka pod kolanami. Łuk
        # łańcuchów tylko z przodu (`arc`), bez tyłu i boków (spodnie zostają przy nogach); `min_x` odcina wszystko za przodem ud.
        {"kind": "skirt", "name": "apron", "parent": "mixamorig:Hips", "count": 5, "arc": (-0.9, 0.9), "levels": (0.74, 0.56, 0.36),
         "top": 0.78, "full": 0.56, "share": 1.0, "leg_r": (0.09, 0.13), "min_x": 0.10},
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
    if chain["kind"] == "skirt":
        return [n for sub in chain["subs"] for n in bone_names(sub)]
    return ["%s_%d" % (chain["name"], i + 1) for i in range(len(chain["points"]) - 1)]


def expand_skirt(ch, body, arm):
    """Pierścień `count` łańcuchów `<name>_<i>` (i od 1, kąt 0 = przód modelu, dalej ku lewej stronie postaci): oś w głowie kości bioder,
    punkt na poziomie z = zewnętrzny brzeg szaty pod tym kątem (90. centyl odległości od osi wierzchołków szaty w paśmie ±2,5 cm i ±15°)."""
    pts = np.array([(body.matrix_world @ v.co)[:] for v in body.data.vertices])
    hip = np.array((arm.matrix_world @ arm.data.bones[ch["parent"]].head_local)[:])
    rel = pts[:, :2] - hip[:2]
    rad = np.linalg.norm(rel, axis=1)
    ang = np.arctan2(rel[:, 1], rel[:, 0])
    legs = leg_distance(pts, arm)
    # dłonie z pazurami wiszą przy szacie na wysokości górnego poziomu: bez nich (wagi rąk) punkt boczny lądował przy dłoni, 0,7 m od osi
    gi = [g.index for g in body.vertex_groups if g.name.endswith(("Arm", "ForeArm", "Hand", "Shoulder")) or "Claw" in g.name]
    on_arm = np.array([any(x.group in gi and x.weight > 0.0 for x in v.groups) for v in body.data.vertices])
    ch["axis"] = hip
    ch["subs"] = []
    for i in range(ch["count"]):
        th = skirt_angle(ch, i)
        dth = np.abs((ang - th + math.pi) % (2.0 * math.pi) - math.pi)
        pts_i = []
        for z in ch["levels"]:
            m = (np.abs(pts[:, 2] - z) < 0.025) & (dth < math.radians(15.0)) & (legs > ch["leg_r"][0]) & ~on_arm
            r = float(np.percentile(rad[m], 90)) if m.sum() >= 3 else 0.15
            pts_i.append((hip[0] + r * math.cos(th), hip[1] + r * math.sin(th), z))
        ch["subs"].append({"kind": "skirt_part", "name": "%s_%d" % (ch["name"], i + 1), "parent": ch["parent"], "points": pts_i, "angle": th})


def skirt_angle(ch, i):
    """Kąt łańcucha `i`: pierścień — równo dookoła; `arc` (fartuch) — od `arc[0]` do `arc[1]` z przodu, skrajne łańcuchy na brzegach łuku."""
    if "arc" in ch:
        a0, a1 = ch["arc"]
        return a0 + (a1 - a0) * i / max(ch["count"] - 1, 1)
    return 2.0 * math.pi * i / ch["count"]


def skirt_split(ch, ang):
    """Podział wierzchołków między sąsiednie łańcuchy po kącie: (indeks niższego łańcucha, udział wyższego, mnożnik zasięgu).
    Pierścień zawija się dookoła; łuk kończy się na skrajnych łańcuchach i wygasa za brzegiem w `arc_fade`."""
    n_sub = ch["count"]
    if "arc" not in ch:
        pos = (ang % (2.0 * math.pi)) / (2.0 * math.pi) * n_sub
        i0 = np.floor(pos).astype(int) % n_sub
        return i0, pos - np.floor(pos), np.ones(len(ang)), True
    a0, a1 = ch["arc"]
    a = (ang + math.pi) % (2.0 * math.pi) - math.pi
    fade = ch.get("arc_fade", math.radians(12.0))
    reach = smoothstep(a0 - fade, a0, a) * (1.0 - smoothstep(a1, a1 + fade, a))
    pos = np.clip((a - a0) / (a1 - a0) * (n_sub - 1), 0.0, n_sub - 1 - 1e-6)
    i0 = np.floor(pos).astype(int)
    return i0, pos - i0, reach, False


def leg_distance(pts, arm):
    """Odległość od najbliższej kości ud i goleni (skóra nóg pod szatą zostaje przy nogach)."""
    d = np.full(len(pts), np.inf)
    for side in ("Left", "Right"):
        for b in ("UpLeg", "Leg"):
            bone = arm.data.bones["mixamorig:%s%s" % (side, b)]
            a = np.array((arm.matrix_world @ bone.head_local)[:])
            e = np.array((arm.matrix_world @ bone.tail_local)[:])
            d = np.minimum(d, seg_dist(pts, a, e)[0])
    return d


def add_bones(arm, chains):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    inv = arm.matrix_world.inverted()
    for ch in [sub for c in chains for sub in (c["subs"] if c["kind"] == "skirt" else [c])]:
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
    w = np.zeros((n, len(body.vertex_groups) + sum(len(bone_names(c)) for c in chains)))
    for v in me.vertices:
        for g in v.groups:
            w[v.index, g.group] = g.weight
    take_total = np.zeros(n)
    new_cols = {}
    # ręce i dłonie nigdy na łańcuchach: w spoczynku dłonie wiszą przy pasie i szacie, a palce przepięte na dół szaty kołysały się z nią
    arm_w = sum(w[:, gi] for gname, gi in groups.items() if gname.endswith(("Arm", "ForeArm", "Hand", "Shoulder")) or "Claw" in gname)
    free = np.where(arm_w > 0.0, 0.0, 1.0)            # nawet śladowa waga ręki (Rzeźnik: < 0,02 przy pazurach) wyklucza wierzchołek
    for ch in chains:
        names = bone_names(ch)
        for name in names:
            g = body.vertex_groups.new(name=name)
            groups[name] = g.index
        p = [np.array(q) for q in ch.get("points", [])]
        if ch["kind"] == "hang":
            c = np.array(ch["centre"])
            r = np.array(ch["radii"])
            e = np.linalg.norm((pts - c) / r, axis=1)                 # 1 = brzeg elipsoidy
            # przedmiot sztywny: pełna waga wewnątrz, krótki brzeg (miękki brzeg rozmazywał przedmiot między kośćmi przy wahnięciu)
            take = (1.0 - smoothstep(0.88, 1.0, e)) * smoothstep(ch["min_x"] - 0.006, ch["min_x"] + 0.006, pts[:, 0])
            # przedmiot w całości na drugiej kości (podział na sznurek i przedmiot rozrywał czaszkę przy wahnięciu);
            # pierwsza kość to sam sznurek — oś wahadła od pasa, bez wierzchołków
            parts = [np.zeros(n), take]
        elif ch["kind"] == "skirt":
            # udział rośnie od `top` do `full` w dół; kąt wierzchołka dzieli wagę między dwa sąsiednie łańcuchy, wysokość — między ich kości
            hip = ch["axis"]
            ang = np.arctan2(pts[:, 1] - hip[1], pts[:, 0] - hip[0])
            n_sub = ch["count"]
            i0, frac, reach, ring = skirt_split(ch, ang)
            robe = smoothstep(ch["leg_r"][0], ch["leg_r"][1], leg_distance(pts, arm))
            foot = sum(w[:, gi] for gname, gi in groups.items() if "Foot" in gname or "Toe" in gname)
            # stopa: chmura podeszwy w enemy3d.gd to wierzchołki z wagą stopy ≥ 0,4 — te zostają; dół szaty przy kostkach z wagą stopy 0,1–0,3
            # (wagi po powierzchni) musi przejść na łańcuchy, bo w klęku mieszanka uda, goleni i stopy schodziła 0,18 m pod podłogę
            take = ch["share"] * smoothstep(ch["top"], ch["full"], pts[:, 2]) * robe * (1.0 - smoothstep(0.3, 0.4, foot)) * reach
            if "min_x" in ch:                       # fartuch: tylko płat przed nogami (spodnie pod nim zostają przy nogach)
                take *= smoothstep(ch["min_x"] - 0.01, ch["min_x"] + 0.01, pts[:, 0] - hip[0])
            k2 = smoothstep(ch["levels"][1] + 0.06, ch["levels"][1] - 0.06, pts[:, 2])
            parts = []
            for j in range(n_sub):
                up = (i0 + 1) % n_sub if ring else i0 + 1
                aw = np.where(i0 == j, 1.0 - frac, 0.0) + np.where(up == j, frac, 0.0)
                parts += [take * aw * (1.0 - k2), take * aw * k2]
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
    for ch in [sub for c in chains for sub in (c["subs"] if c["kind"] == "skirt" else [c])]:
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
    for ch in chains:
        if ch["kind"] == "skirt":
            expand_skirt(ch, body, arm)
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
