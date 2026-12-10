"""Szkieletuje statyczny model humanoida z TRELLIS-a (comfy_gen.py model) szkieletem Mixamo (`mixamorig:*`), tak jak modele wrogów z Tripo, żeby `enemy3d.gd` mógł nim
poruszać (IK nóg i rąk, klipy). Blender headless:

    blender -b --factory-startup -P prototype/tools/rig_trellis.py -- SRC.glb DST_rig.glb [--face=-y] [--height=1.8] [--preset=humanoid|brute|crawler] [--joints=RIG.glb] [--claws [--claw-min=0.04] [--claw-pivot=0.0]] [--images=JPEG|AUTO] [--preview=PREFIX] [--attach=PROP.glb --attach-bone=RightHand --attach-length=0.8 --attach-handle=auto|lo|hi --attach-forward=0.12,0,-1 --attach-edge=X,Y,Z]

Co robi: scala siatki, obraca model przodem do +X (jak modele Tripo w grze), skaluje do `--height` m i stawia stopami na z = 0; wykrywa punkty orientacyjne ciała na przekrojach siatki
(biodra, kolana, kostki, barki, nadgarstki z skrajnych punktów rąk), buduje 23 kości Mixamo w tych punktach, scala geometryczne szwy
i liczy wagi przez odległość po powierzchni. `--preview=PREFIX` zapisuje trzy renderowane pozy (spoczynek, krok, ręka w górze) do oceny wag.
Gra liczy pozę przez IK po długościach kości i pozycjach spoczynkowych (nie po osiach lokalnych), więc dokładne role kości nie mają znaczenia.

`--attach` w dłoni z pazurami (`--claws`, 1.7.811): rękojeść leży na osi kanału pięści — okręgów przez kłykieć, staw i czubek każdego palca
zgiętego jak w grze (`GRIP_CURL`, `fist_channel`) — odsunięta od skóry dłoni i wyprostowanych pazurów do styku, ostrze po stronie palca
wskazującego, drewno rękojeści wydłużone do rozpiętości palców i wyśrodkowane na nich; `--attach-forward` działa już tylko w dłoni bez pazurów.
`--claw-pivot` (ułamek H) cofa zawias pazurów poza kciukiem z błony między palcami w głąb dłoni (Rzeźnik: 0.02 — inaczej gruba dłoń nie daje
pazurom objąć rękojeści). Dochodzi kość `mixamorig:<Strona>Grip` (dziecko dłoni, bez wag, oś Y wzdłuż rękojeści ku ostrzu), z której
`enemy3d.gd` `_fit_grip` zamyka pazury na rękojeści.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

BONES = [  # (nazwa, rodzic)
    ("Root", None), ("Hips", "Root"), ("LeftUpLeg", "Hips"), ("LeftLeg", "LeftUpLeg"), ("LeftFoot", "LeftLeg"), ("LeftToeBase", "LeftFoot"),
    ("RightUpLeg", "Hips"), ("RightLeg", "RightUpLeg"), ("RightFoot", "RightLeg"), ("RightToeBase", "RightFoot"),
    ("Spine", "Hips"), ("Spine1", "Spine"), ("Spine2", "Spine1"),
    ("LeftShoulder", "Spine2"), ("LeftArm", "LeftShoulder"), ("LeftForeArm", "LeftArm"), ("LeftHand", "LeftForeArm"),
    ("Neck", "Spine2"), ("Head", "Neck"),
    ("RightShoulder", "Spine2"), ("RightArm", "RightShoulder"), ("RightForeArm", "RightArm"), ("RightHand", "RightForeArm"),
]

# proporcje (ułamek wysokości H): bioder, kolana, kostki, kręgosłup, szyja; barki i nadgarstki bierzemy z siatki
PRESETS = {
    "humanoid": {"hips": 0.52, "knee": 0.27, "ankle": 0.05, "spine": [0.58, 0.66, 0.75], "shoulder": 0.80, "neck": 0.83, "head": 0.88, "hip_w": 0.055, "sh_w": 0.11},
    "brute": {"hips": 0.47, "knee": 0.25, "ankle": 0.05, "spine": [0.55, 0.64, 0.73], "shoulder": 0.78, "neck": 0.82, "head": 0.88, "hip_w": 0.08, "sh_w": 0.17},
    "crawler": {"hips": 0.50, "knee": 0.26, "ankle": 0.05, "spine": [0.56, 0.64, 0.72], "shoulder": 0.76, "neck": 0.82, "head": 0.88, "hip_w": 0.07, "sh_w": 0.13},
}


def arg(name, default=None):
    for a in sys.argv[sys.argv.index("--") + 1:]:
        if a.startswith(name + "="):
            return a.split("=", 1)[1]
    return default


def load_and_normalize(src, face, height):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    # źródło już zrigowane (auto-rig Meshy jako `--joints` i źródło naraz): bez kształtów kości z importera, bez cudzych wag i modyfikatora
    shapes = {pb.custom_shape for o in bpy.context.scene.objects if o.type == "ARMATURE" for pb in o.pose.bones if pb.custom_shape}
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and o not in shapes]
    for o in meshes:
        mw = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = mw
        o.vertex_groups.clear()
        for m in list(o.modifiers):
            o.modifiers.remove(m)
    for o in bpy.context.scene.objects:
        o.select_set(o in meshes)
    bpy.context.view_layer.objects.active = max(meshes, key=lambda m: len(m.data.vertices))
    if len(meshes) > 1:
        bpy.ops.object.join()
    body = bpy.context.view_layer.objects.active
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.data.objects):
        if o is not body:
            bpy.data.objects.remove(o, do_unlink=True)
    # przód: do +X. TRELLIS (glTF +Z do przodu) daje w Blenderze przód w −Y; `--face=-y|+y|-x|+x` mówi, gdzie model patrzy teraz
    pts = np.array([(body.matrix_world @ v.co)[:] for v in body.data.vertices])
    new = normalizer(pts, face, height)(pts)
    for v, p in zip(body.data.vertices, new):
        v.co = Vector(p)
    body.data.update()
    return body, new


def normalizer(pts, face, height):
    """Przekształcenie modelu do układu gry: obrót przodem do +X, skala do `height`, stopy na z = 0, środek obrysu w x, y = 0."""
    rot = Matrix.Rotation(math.radians({"-y": 90.0, "+y": -90.0, "+x": 0.0, "-x": 180.0}[face]), 3, "Z")
    R = np.array(rot)
    r = pts @ R.T
    zmin, zmax = r[:, 2].min(), r[:, 2].max()
    k = height / (zmax - zmin)
    off = np.array([(r[:, 0].min() + r[:, 0].max()) / 2, (r[:, 1].min() + r[:, 1].max()) / 2, zmin])
    return lambda q: (np.asarray(q) @ R.T - off) * k


# auto-rig Meshy (`/openapi/v1/rigging`): 24 kości bez palców; kręgosłup nazwany od góry (Spine nad Spine01 nad Spine02)
MESHY_JOINTS = {"Hips": "Hips", "Spine": "Spine02", "Spine1": "Spine01", "Spine2": "Spine", "Neck": "neck", "Head": "Head"}
for _s in ("Left", "Right"):
    for _b in ("Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase"):
        MESHY_JOINTS[_s + _b] = _s + _b


def joints_from_rig(path, face, height):
    """Stawy z gotowego rigu tej samej siatki (`--joints`, auto-rig Meshy): głowy kości w układzie `load_and_normalize` — normalizacja po obrysie
    siatki z tego pliku, więc pasuje do źródła także przy innej skali i położeniu. Przekroje z `landmarks` zgadują nadgarstek i kostkę z obrysu
    (u Kapłana z Meshy nadgarstek wypadał w środku dłoni, 0,15 m za nisko); auto-rig stawia je na stawach. Wagi i tak liczymy sami."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    arm = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    shapes = {pb.custom_shape for pb in arm.pose.bones if pb.custom_shape}
    pts = np.array([(o.matrix_world @ v.co)[:] for o in bpy.context.scene.objects if o.type == "MESH" and o not in shapes for v in o.data.vertices])
    f = normalizer(pts, face, height)
    heads = {b.name: np.array(arm.matrix_world @ b.head_local) for b in arm.data.bones}
    L = {ours: Vector(f(heads[theirs])) for ours, theirs in MESHY_JOINTS.items()}
    L["Root"] = Vector((L["Hips"].x, L["Hips"].y, 0.0))
    return L


def slice_center(pts, z0, z1, lat_sign=0, lat_min=0.0):
    """Środek (x, y) wierzchołków w pasie wysokości; lat_sign ±1 ogranicza do strony ciała (y)."""
    m = (pts[:, 2] >= z0) & (pts[:, 2] <= z1)
    if lat_sign:
        m &= (pts[:, 1] * lat_sign) >= lat_min
    if m.sum() < 4:
        return None
    return pts[m][:, 0].mean(), pts[m][:, 1].mean()


def landmarks(pts, H, P):
    L = {}
    cxm = pts[:, 0].mean()
    for side, sg in (("Left", 1), ("Right", -1)):
        hip = slice_center(pts, 0.44 * H, 0.50 * H, sg, 0.01 * H) or (cxm, sg * P["hip_w"] * H)
        knee = slice_center(pts, P["knee"] * H - 0.05 * H, P["knee"] * H + 0.05 * H, sg, 0.01 * H) or hip
        ank = slice_center(pts, 0.0, 0.09 * H, sg, 0.01 * H) or hip
        hy = max(abs(hip[1]), P["hip_w"] * H * 0.7) * sg
        L[side + "UpLeg"] = Vector((hip[0], hy, P["hips"] * H - 0.02 * H))
        L[side + "Leg"] = Vector((knee[0], max(abs(knee[1]), abs(hy) * 0.9) * sg, P["knee"] * H))
        L[side + "Foot"] = Vector((ank[0] - 0.02 * H, max(abs(ank[1]), abs(hy) * 0.8) * sg, P["ankle"] * H))
        L[side + "ToeBase"] = Vector((ank[0] + 0.09 * H, L[side + "Foot"].y, 0.02 * H))
        # ręka: nadgarstek z skrajnych bocznych punktów (dłoń) w paśmie od pasa w górę
        m = (pts[:, 2] > 0.30 * H) & (pts[:, 2] < 0.85 * H) & ((pts[:, 1] * sg) > 0)
        lat = pts[m][:, 1] * sg
        thr = lat.max() * 0.8
        hand = pts[m][lat >= thr]
        wrist = Vector(hand.mean(axis=0)) if len(hand) else Vector((cxm, sg * 0.35 * H, 0.5 * H))
        sh = Vector((cxm, sg * min(P["sh_w"] * H, abs(wrist.y) * 0.5), P["shoulder"] * H))
        L[side + "Shoulder"] = Vector((cxm, sg * 0.03 * H, P["shoulder"] * H + 0.01 * H))
        L[side + "Arm"] = sh
        L[side + "Hand"] = wrist
        L[side + "ForeArm"] = sh.lerp(wrist, 0.5) + Vector((-0.02 * H, 0.0, 0.0))
    L["Hips"] = Vector((cxm, 0.0, P["hips"] * H))
    L["Spine"] = Vector((cxm, 0.0, P["spine"][0] * H))
    L["Spine1"] = Vector((cxm, 0.0, P["spine"][1] * H))
    L["Spine2"] = Vector((cxm, 0.0, P["spine"][2] * H))
    L["Neck"] = Vector((cxm, 0.0, P["neck"] * H))
    L["Head"] = Vector((cxm + 0.01 * H, 0.0, P["head"] * H))
    L["Root"] = Vector((cxm, 0.0, 0.0))
    return L


def build_armature(L, H):
    arm_data = bpy.data.armatures.new("Armature")
    arm = bpy.data.objects.new("Armature", arm_data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    children = {}
    for n, p in BONES:
        children.setdefault(p, []).append(n)
    ends = {"Head": Vector((0, 0, 0.1 * H)), "LeftHand": None, "RightHand": None, "LeftToeBase": Vector((0.04 * H, 0, 0)), "RightToeBase": Vector((0.04 * H, 0, 0))}
    for n, p in BONES:
        b = arm_data.edit_bones.new("mixamorig:" + n)
        b.head = L[n]
        kids = [c for c in children.get(n, []) if c not in ("LeftShoulder", "RightShoulder") or n == "Spine2"]
        if n == "Spine2":
            kids = ["Neck"]
        if n in ("Hips",):
            kids = ["Spine"]
        if n == "Root":
            kids = ["Hips"]
        if kids and kids[0] in L:
            tail = L[kids[0]]
        else:
            ext = ends.get(n)
            if n.endswith("Hand"):
                dirv = (L[n] - L[n.replace("Hand", "ForeArm")]).normalized()
                tail = L[n] + dirv * 0.08 * H
            else:
                tail = L[n] + (ext if ext is not None else Vector((0, 0, 0.05 * H)))
        if (tail - b.head).length < 0.01:
            tail = b.head + Vector((0, 0, 0.03 * H))
        b.tail = tail
    for n, p in BONES:
        if p:
            arm_data.edit_bones["mixamorig:" + n].parent = arm_data.edit_bones["mixamorig:" + p]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def skin(body, arm, H):
    # Połącz szwy UV przed liczeniem wag. Klasyfikowanie luźnych wysp atlasu
    # przenosiło kawałki uda/fartucha do ręki. Graf powierzchni zachowuje anatomię.
    from pathlib import Path
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from enemy_mesh_repair import skin_by_surface_distance, weld_seams
    weld_seams(body)
    skin_by_surface_distance(body, arm)
    body.parent = arm
    am = body.modifiers.new("Armature", "ARMATURE")
    am.object = arm


def fix_hands(body, arm, H):
    """Palce i pazury za nadgarstkiem w całości na kość dłoni. Szczelna kopia do wag (voxel H/90) gubi cienkie pazury, więc dostawały wagi
    od najbliższej powierzchni — szaty, uda, biodra — i przy uniesionej ręce zostawały na dole, rozciągnięte w długie „pręty" (Kapłan).
    Wierzchołek idzie na dłoń, gdy leży za nadgarstkiem, blisko przedłużenia kości dłoni (0,22 H) i wyraźnie bliżej niej niż kości tułowia i nóg."""
    pts = np.array([v.co[:] for v in body.data.vertices])
    mw = arm.matrix_world

    def seg_dist(a, b):
        ab = b - a
        t = np.clip(((pts - a) @ ab) / max(float(ab @ ab), 1e-9), 0.0, 1.0)
        return np.linalg.norm(pts - (a + t[:, None] * ab), axis=1)

    other = []
    for bn in arm.data.bones:
        if not any(k in bn.name for k in ("Arm", "Hand", "Shoulder", "Root")):
            other.append(seg_dist(np.array(mw @ bn.head_local), np.array(mw @ bn.tail_local)))
    d_other = np.min(np.array(other), axis=0)
    total = 0
    for side in ("Left", "Right"):
        hb = arm.data.bones["mixamorig:%sHand" % side]
        head = np.array(mw @ hb.head_local)
        dirv = np.array(mw @ hb.tail_local) - head
        dirv = dirv / max(np.linalg.norm(dirv), 1e-9)
        t = (pts - head) @ dirv
        d_hand = seg_dist(head - dirv * 0.02 * H, head + dirv * 0.22 * H)
        sel = np.where((t > -0.02 * H) & (d_hand < 0.10 * H) & (d_hand < 0.8 * d_other))[0]
        name = "mixamorig:%sHand" % side
        g = body.vertex_groups.get(name) or body.vertex_groups.new(name=name)
        idx = set(int(i) for i in sel)
        for vg in body.vertex_groups:
            if vg.name != name:
                vg.remove(list(idx))
        g.add(list(idx), 1.0, "REPLACE")
        total += len(idx)
    print("HANDS fixed verts", total)


def claw_thumb(hand_claws):
    """Indeks kciuka w dłoni: palec, którego nasada leży najdalej od średniej nasad pozostałych (jak `enemy3d.gd` `_find_thumbs`)."""
    bases = [c["base"] for c in hand_claws]
    return max(range(len(bases)), key=lambda k: float(np.linalg.norm(bases[k] - np.mean([bases[m] for m in range(len(bases)) if m != k], axis=0))))


def claw_palm(hand_claws, wrist, sg, H, legacy=False):
    """Kierunek wnętrza dłoni dla `align_roll` pazurów (lokalne Z ku wnętrzu, więc X = oś zginania). Normalna płaszczyzny dłoni:
    kierunek palców (nadgarstek → średnia czubków bez kciuka) × linia kłykci (główna oś nasad palców bez kciuka) — oś X każdego pazura leży
    wtedy wzdłuż linii kłykci i pazur zgina się do wnętrza, nawet gdy w siatce jest zgięty albo wygięty w bok. Strona: wygięcie pazurów
    (od środka ku cięciwie) i nasada kciuka (leży po stronie wnętrza we wszystkich modelach z Meshy), bez wyraźnej wskazówki — ku osi ciała.
    Dawniej wnętrze dłoni dawało samo wygięcie pazurów (do 1.7.830): pazury Stalkera są wygięte w siatce w bok jak wachlarz, więc oś
    zginania stała prawie prostopadle do dłoni (72–88° od obecnej) i palce przy zacisku rozjeżdżały się na boki i krzyżowały; u Podsłuchacza
    była odchylona o 39–47°, u Kapłana, Ślepca, Żercy i w lewej dłoni Rzeźnika o 6–16°. Strona wnętrza wychodzi taka sama jak dawniej we wszystkich
    sześciu modelach (oś odchylona o mniej niż 90°).
    Mniej niż trzy palce albo `legacy`: samo wygięcie pazurów, prosty pazur — ku osi ciała. `legacy` dostaje dłoń z rekwizytem (`--attach`,
    Rzeźnik: tasak w prawej): jej pazury gra dopasowuje do rękojeści (`_fit_grip`), a kanał pięści, w którym leży rękojeść, liczy się z osi
    pazurów — nowa oś (3–5° od dawnej) przesuwała rękojeść o 4 mm i 0,8°, a dostrojony w 1.7.811 zamach unosił wtedy tasak w jednej klatce
    zapowiedzi o 9 px wyżej, w strop (`clip_audit.gd`)."""
    axis = np.array([0.0, -sg, 0.0])
    bend = sum(((c["base"] + c["tip"]) / 2.0 - c["mid"]) for c in hand_claws) if hand_claws else np.zeros(3)
    if len(hand_claws) < 3 or legacy:
        return bend / np.linalg.norm(bend) if np.linalg.norm(bend) > 0.004 * H * max(len(hand_claws), 1) else axis
    thumb = claw_thumb(hand_claws)
    rest = [c for k, c in enumerate(hand_claws) if k != thumb]
    fdir = np.mean([c["tip"] for c in rest], axis=0) - wrist
    fdir /= np.linalg.norm(fdir)
    kb = np.array([c["base"] for c in rest])
    kb = kb - kb.mean(axis=0)
    kb = kb - np.outer(kb @ fdir, fdir)
    spread = np.linalg.eigh(kb.T @ kb)[1][:, -1]
    n = np.cross(fdir, spread)
    if np.linalg.norm(n) < 1e-6:
        return axis
    n /= np.linalg.norm(n)
    rest_bend = sum(((c["base"] + c["tip"]) / 2.0 - c["mid"]) for c in rest)
    thumb_off = hand_claws[thumb]["base"] - np.mean([c["base"] for c in rest], axis=0)
    cue = float((rest_bend + thumb_off) @ n)
    if abs(cue) < 0.004 * H:
        cue = float(axis @ n)
    return n if cue >= 0.0 else -n


def add_claws(body, arm, H, min_len=0.04, max_n=5, pivot=0.0, grip_side=None):
    """Kości pazurów (`--claws`): po dwie na każdy palec, `mixamorig:<Strona>Claw<i>_1` (od kłykcia do połowy) i `_2` (do czubka), dzieci kości dłoni.
    Palce szuka drzewo scaleń poziomic odległości geodezyjnej od nadgarstka: wierzchołki dłoni (waga dłoni i przedramienia > 0,5) wchodzą od
    najdalszych, każdy lokalny szczyt zaczyna składową, a składowa ginie przy złączeniu ze starszą. Palec to składowa dłuższa od `min_len` H
    (garby na grzbiecie dłoni giną od razu); poziom złączenia to kłykieć. Wierzchołki palca przechodzą na jego kości z miękkim przejściem
    przy kłykciu i w połowie. Oś X kości (`roll`) to oś zginania: obrót o dodatni kąt wokół lokalnego X zgina pazur do wnętrza dłoni
    (`enemy3d.gd`, `claws`; kciuk — palec o nasadzie odsuniętej od reszty — gra zgina wokół własnej osi ku pięści, `_find_thumbs`). Wnętrze dłoni: `claw_palm`."""
    import heapq
    mw = body.matrix_world
    pts = np.array([(mw @ v.co)[:] for v in body.data.vertices])
    nv = len(pts)
    adj = [[] for _ in range(nv)]
    for e in body.data.edges:
        a, b = e.vertices
        ln = float(np.linalg.norm(pts[a] - pts[b]))
        adj[a].append((b, ln))
        adj[b].append((a, ln))
    gidx = {g.name: g.index for g in body.vertex_groups}
    W = np.zeros((nv, len(body.vertex_groups)))
    for v in body.data.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    amw = arm.matrix_world
    blend = 0.012 * H
    claws = []
    for side, sg in (("Left", 1.0), ("Right", -1.0)):
        hand = "mixamorig:%sHand" % side
        wrist = np.array(amw @ arm.data.bones[hand].head_local)
        elbow = np.array(amw @ arm.data.bones["mixamorig:%sForeArm" % side].head_local)
        d = (wrist - elbow) / np.linalg.norm(wrist - elbow)
        t = (pts - wrist) @ d
        on_arm = W[:, gidx[hand]] + W[:, gidx["mixamorig:%sForeArm" % side]]
        cand = (on_arm > 0.5) & (t > -0.03 * H) & (np.linalg.norm(pts - wrist, axis=1) < 0.35 * H)
        g = np.full(nv, np.inf)
        heap = []
        for i in np.nonzero(cand & (t < 0.0))[0]:
            g[i] = 0.0
            heap.append((0.0, int(i)))
        heapq.heapify(heap)
        while heap:
            gd, i = heapq.heappop(heap)
            if gd > g[i]:
                continue
            for j, ln in adj[i]:
                if cand[j] and gd + ln < g[j]:
                    g[j] = gd + ln
                    heapq.heappush(heap, (gd + ln, j))
        ok = cand & np.isfinite(g)
        # drzewo scaleń: od najdalszych wierzchołków; składowa pamięta czubek i poziom narodzin
        parent = {}

        def root(i):
            while parent[i] != i:
                parent[i] = parent[parent[i]]
                i = parent[i]
            return i
        birth, tip, dead = {}, {}, []
        for i in sorted(np.nonzero(ok)[0], key=lambda k: -g[k]):
            i = int(i)
            parent[i] = i
            roots = {root(j) for j, _ in adj[i] if j in parent}
            if not roots:
                birth[i], tip[i] = g[i], i
                continue
            elder = max(roots, key=lambda r: birth[r])
            for r in roots:
                if r != elder:
                    dead.append((tip[r], birth[r], g[i], elder))
                    parent[r] = elder
            parent[i] = elder
        fingers = [(tp, b, lv) for tp, b, lv, _ in dead if b - lv > min_len * H]
        print("CLAW %s persistence" % side, sorted((round(float(b - lv), 3) for tp, b, lv, _ in dead), reverse=True)[:8])
        # najstarsza składowa nie ginie: jej kłykieć to najwyższe złączenie z innym palcem
        top = max(birth, key=lambda r: birth[r] if root(r) == r else -1)
        joins = [lv for tp, b, lv, el in dead if b - lv > min_len * H]
        if joins:
            fingers.append((tip[root(top)], birth[root(top)], max(joins)))
        fingers = sorted(fingers, key=lambda f: -(f[1] - f[2]))[:max_n]
        hand_claws = []
        for k, (tp, gt, lv) in enumerate(fingers):
            member = np.zeros(nv, bool)
            member[tp] = True
            stack = [tp]
            while stack:
                i = stack.pop()
                for j, _ in adj[i]:
                    if ok[j] and not member[j] and g[j] > lv + 0.002 * H:
                        member[j] = True
                        stack.append(j)

            def section(level):
                m = member & (np.abs(g - level) < 0.006 * H)
                return pts[m].mean(axis=0) if m.any() else pts[member][np.argmin(np.abs(g[member] - level))]
            gm = (lv + gt) / 2.0
            base, mid, end = section(lv + 0.004 * H), section(gm), pts[tp]
            hand_claws.append({"member": member, "lv": lv, "gm": gm, "base": base, "mid": mid, "tip": end})
            print("CLAW %s%d len %.3f knuckle %.3f verts %d" % (side, k + 1, gt - lv, lv, member.sum()))
        palm = claw_palm(hand_claws, wrist, sg, H, legacy=side == grip_side)
        print("CLAW %s palm %s" % (side, np.round(palm, 3)))
        for k, c in enumerate(hand_claws):
            c.update(name="mixamorig:%sClaw%d" % (side, k + 1), hand=hand, palm=palm, g=g)
        if pivot > 0.0 and len(hand_claws) >= 3:
            # `--claw-pivot`: zawias pazura cofnięty z błony między palcami w głąb dłoni (tam, gdzie u człowieka staw śródręczno-paliczkowy),
            # o `pivot` H wzdłuż pierwszego członu. Kłykieć przy błonie zginał grubą dłoń Rzeźnika tak, że pazury nie sięgały rękojeści tasaka:
            # obejmowały ją na 73–152°, a czubki zostawały pod nią. Z zawiasem 3,6 cm głębiej palce obejmują ją na 173–222°, czubki przed nią.
            # Skóra dłoni przed zawiasem (pas od poziomu zawiasu do błony) idzie z najbliższym palcem — jak kłykcie. Kciuk (nasada najdalej od
            # pozostałych, jak `fist_channel`) zostaje przy błonie.
            thumb = claw_thumb(hand_claws)
            for k, c in enumerate(hand_claws):
                if k == thumb:
                    continue
                u = (c["mid"] - c["base"]) / np.linalg.norm(c["mid"] - c["base"])
                c["root"] = c["base"] - u * pivot * H
                c["lp"] = c["lv"] - pivot * H
            print("CLAW %s pivot %.3f m back from the web (thumb %d kept)" % (side, pivot * H, thumb + 1))
        claws += hand_claws
    if not claws:
        return []
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    inv = amw.inverted()
    for c in claws:
        prev = eb[c["hand"]]
        for seg, (a, b) in enumerate(((c.get("root", c["base"]), c["mid"]), (c["mid"], c["tip"]))):
            bone = eb.new("%s_%d" % (c["name"], seg + 1))
            bone.head, bone.tail = inv @ Vector(a), inv @ Vector(b)
            bone.align_roll(inv.to_3x3() @ Vector(c["palm"]))       # lokalne Z ku wnętrzu dłoni, więc X = oś zginania
            bone.parent = prev
            prev = bone
    bpy.ops.object.mode_set(mode="OBJECT")
    # wagi: kłykieć miękko z dłoni (± blend wokół poziomu złączenia), połowa pazura miękko między kośćmi
    total = np.zeros(nv)
    share = {}
    by_dist = any("root" in c for c in claws)
    claim = np.full(nv, np.inf)
    for c in claws:
        g = c["g"]
        if "root" in c:
            # zawias w dłoni (`--claw-pivot`): pas skóry od zawiasu do błony, najbliżej odcinka zawias → błona tego palca
            ab = c["base"] - c["root"]
            s = np.clip(((pts - c["root"]) @ ab) / float(ab @ ab), 0.0, 1.0)
            dist = np.linalg.norm(pts - (c["root"] + s[:, None] * ab), axis=1)
            near = np.isfinite(g) & (g > c["lp"] - blend) & (g < c["lv"] + blend) & ~c["member"] & (dist < 0.03 * H)
            lo = c["lp"]
        else:
            dist = np.linalg.norm(pts - c["base"], axis=1)
            near = np.isfinite(g) & (np.abs(g - c["lv"]) < blend) & ~c["member"] & (dist < 0.03 * H)
            lo = c["lv"]
        m = c["member"] | near
        d = np.where(c["member"], 0.0, dist)[m]
        w = smoothstep(lo - blend, lo + blend, g[m])
        w2 = smoothstep(c["gm"] - blend, c["gm"] + blend, g[m])
        for i, wi, w2i, di in zip(np.nonzero(m)[0], w, w2, d):
            # wierzchołek przy dwóch kłykciach: bliższy (silniejszy) palec; przy zawiasach w dłoni — bliższy odcinek, skóra palca zawsze jego
            if (di < claim[i] if by_dist else wi > total[i]) and wi > 0.0:
                total[i] = wi
                claim[i] = di
                share[int(i)] = (c["name"], wi, w2i)
    for i, (name, wi, w2i) in share.items():
        for vg in body.vertex_groups:
            cur = next((x.weight for x in body.data.vertices[i].groups if x.group == vg.index), 0.0)
            if cur > 0.0:
                vg.add([i], cur * (1.0 - wi), "REPLACE")
        for seg, ws in ((1, wi * (1.0 - w2i)), (2, wi * w2i)):
            if ws > 1e-4:
                gname = "%s_%d" % (name, seg)
                (body.vertex_groups.get(gname) or body.vertex_groups.new(name=gname)).add([i], float(ws), "REPLACE")
    print("CLAWS bones", 2 * len(claws), "verts", len(share))
    return claws


def smoothstep(a, b, x):
    t = np.clip((np.asarray(x) - a) / (b - a), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def split_islands(body):
    """Siatka z TRELLIS-a to „zupa" ponad tysiąca luźnych kawałków. Kawałek z wagami zmieszanymi między ręką a tułowiem/nogą rozciąga się przy
    każdym ruchu ręki (pazur przyklejony do uda, strzęp szaty ciągnięty za dłonią). Każdy kawałek trafia więc w całości do jednej klasy — ręka lewa,
    ręka prawa albo reszta ciała — tej, która ma w nim większą sumę wag; wpływy pozostałych klas są usuwane."""
    import bmesh
    groups = {g.index: g.name for g in body.vertex_groups}

    def cls(name):
        for side in ("Left", "Right"):
            if any(name == "mixamorig:%s%s" % (side, b) for b in ("Arm", "ForeArm", "Hand")):
                return side
        return "Body"

    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    seen = [False] * len(bm.verts)
    fixed = 0
    verts = body.data.vertices
    for s0 in range(len(bm.verts)):
        if seen[s0]:
            continue
        stack, comp = [s0], []
        seen[s0] = True
        while stack:
            x = stack.pop()
            comp.append(x)
            for e in bm.verts[x].link_edges:
                o = e.other_vert(bm.verts[x]).index
                if not seen[o]:
                    seen[o] = True
                    stack.append(o)
        sums = {"Left": 0.0, "Right": 0.0, "Body": 0.0}
        for i in comp:
            for g in verts[i].groups:
                sums[cls(groups[g.group])] += g.weight
        if sum(1 for v in sums.values() if v > 0.0) < 2 or len(comp) > 0.02 * len(bm.verts):
            continue                                          # duży kawałek (np. ręka zrośnięta z tułowiem) zostaje z płynnymi wagami
        keep = max(sums, key=sums.get)
        for i in comp:
            v = verts[i]
            drop = [g.group for g in v.groups if cls(groups[g.group]) != keep]
            if not drop:
                continue
            best = max((g for g in v.groups if cls(groups[g.group]) == keep), key=lambda g: g.weight, default=None)
            for gi in drop:
                body.vertex_groups[gi].remove([i])
            if best is None:                                  # wierzchołek bez wag w wybranej klasie: dominująca kość kawałka
                tally = {}
                for j in comp:
                    for g in verts[j].groups:
                        if cls(groups[g.group]) == keep:
                            tally[g.group] = tally.get(g.group, 0.0) + g.weight
                body.vertex_groups[max(tally, key=tally.get)].add([i], 1.0, "REPLACE")
            fixed += 1
    bm.free()
    print("ISLANDS fixed verts", fixed)


def skin_by_distance(body, arm, H):
    """Zapasowe wagi, gdy automatyczne (heat) się nie udają (np. siatka z wyspami, łańcuchy): waga kości ∝ 1/(odległość do odcinka kości)⁴ dla trzech najbliższych kości."""
    for vg in list(body.vertex_groups):
        body.vertex_groups.remove(vg)
    names = []
    segs = []
    for b in arm.data.bones:
        if b.name in ("mixamorig:Root",):
            continue
        names.append(b.name)
        segs.append((np.array(arm.matrix_world @ b.head_local), np.array(arm.matrix_world @ b.tail_local)))
    mult = np.array([0.35 if ("Shoulder" in n or "ToeBase" in n) else 1.0 for n in names])
    pts = np.array([v.co[:] for v in body.data.vertices])
    D = np.empty((len(pts), len(names)))
    for j, (a, bb) in enumerate(segs):
        ab = bb - a
        t = np.clip(((pts - a) @ ab) / max(float(ab @ ab), 1e-9), 0.0, 1.0)
        D[:, j] = np.linalg.norm(pts - (a + t[:, None] * ab), axis=1)
    W = (1.0 / (D + 0.01 * H)) ** 4 * mult
    keep = np.argsort(-W, axis=1)[:, :3]
    groups = {n: body.vertex_groups.new(name=n) for n in names}
    for i in range(len(pts)):
        ws = W[i, keep[i]]
        ws = ws / ws.sum()
        for k, w in zip(keep[i], ws):
            if w > 0.02:
                groups[names[k]].add([i], float(w), "REPLACE")
    unweighted = sum(1 for v in body.data.vertices if not v.groups)
    print("WEIGHTS(distance) groups", len(groups), "unweighted", unweighted, "of", len(pts))


GRIP_CURL = (1.4, 1.1)          ## = `enemy3d.gd` CLAW_GRIP: zgięcie pierwszego i drugiego członu pazurów dłoni z rękojeścią (rad)


def _circle(a, b, c):
    """Środek i promień okręgu przez trzy punkty (numpy)."""
    ab, ac = b - a, c - a
    n = np.cross(ab, ac)
    if float(n @ n) < 1e-12:
        return (a + c) / 2.0, float(np.linalg.norm(c - a)) / 2.0
    cc = (np.cross(n, ab) * float(ac @ ac) + np.cross(ac, n) * float(ab @ ab)) / (2.0 * float(n @ n))
    return a + cc, float(np.linalg.norm(cc))


def fist_channel(arm, side, curl=GRIP_CURL):
    """Kanał pięści dłoni z pazurami: pazury zgięte jak w grze (obrót wokół lokalnego X kości o `curl`, po pozie spoczynkowej), dla każdego
    palca poza kciukiem okrąg przez kłykieć, staw i czubek — środki okręgów leżą na osi, wokół której zamykają się palce. Kciuk jak
    w `enemy3d.gd` `_find_thumbs`: nasada najdalej od średniej pozostałych. Zwraca (środek, oś od małego palca ku wskazującemu, opis palców)
    w przestrzeni świata albo None, gdy pazurów mniej niż trzy."""
    mw = arm.matrix_world
    bones = arm.data.bones
    F = {}
    for b in bones:
        if b.name.startswith("mixamorig:%sClaw" % side) and b.name.endswith("_1"):
            b2 = bones.get(b.name[:-2] + "_2")
            if b2 is None:
                continue
            r1, r2 = mw @ b.matrix_local, mw @ b2.matrix_local
            rel = r1.inverted() @ r2
            j = r1 @ Matrix.Rotation(curl[0], 4, "X") @ rel
            tip = j @ Matrix.Rotation(curl[1], 4, "X") @ Vector((0.0, b2.length, 0.0))
            F[b.name[:-2]] = [np.array(r1.translation[:]), np.array(j.translation[:]), np.array(tip[:])]
    if len(F) < 3:
        return None
    base = {n: F[n][0] for n in F}
    thumb = max(F, key=lambda n: float(np.linalg.norm(base[n] - np.mean([base[m] for m in F if m != n], axis=0))))
    others = [n for n in F if n != thumb]
    cent = {n: _circle(*F[n]) for n in others}
    pts = np.array([cent[n][0] for n in others])
    cc = pts.mean(axis=0)
    _, _, vt = np.linalg.svd(pts - cc, full_matrices=False)
    ca = vt[0]
    index = min(others, key=lambda n: float(np.linalg.norm(base[n] - base[thumb])))
    pinky = max(others, key=lambda n: float(np.linalg.norm(base[n] - base[thumb])))
    if float((cent[index][0] - cent[pinky][0]) @ ca) < 0.0:
        ca = -ca
    return cc, ca, {"thumb": thumb, "index": index, "pinky": pinky, "fingers": F, "circles": cent}


def attach_prop(body, arm, L, H, path, bone, length, forward, handle="auto"):
    """Dołącza rekwizyt (np. tasak z osobnego modelu) do kości dłoni: siatka rekwizytu dostaje wagę 1 na tej kości i zostaje scalona z ciałem (jedna siatka, wiele materiałów).
    Uchwyt = węższy koniec modelu (większy rozrzut przekroju na drugim końcu); rekwizyt celuje ostrzem pionowo w dół (lekko do przodu, +X), a cały uchwyt chowa się w pięści.
    W dłoni z pazurami rękojeść idzie na oś kanału pięści (`fist_channel`) zamiast kierunku `forward` i dochodzi kość `<Strona>Grip`."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    for o in bpy.data.objects:
        o.select_set(o in new)
    bpy.context.view_layer.objects.active = new[0]
    if len(new) > 1:
        bpy.ops.object.join()
    prop = bpy.context.view_layer.objects.active
    prop.parent = None
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.data.objects):
        if o not in before and o is not prop:
            bpy.data.objects.remove(o, do_unlink=True)
    pts = np.array([v.co[:] for v in prop.data.vertices])
    c = pts.mean(axis=0)
    u, s, vt = np.linalg.svd(pts - c, full_matrices=False)
    ax = vt[0]
    proj = (pts - c) @ ax
    lo, hi = proj.min(), proj.max()
    span = hi - lo

    def spread(mask):
        q = pts[mask] - c
        q = q - np.outer(q @ ax, ax)
        return float(np.median(np.linalg.norm(q, axis=1))) if mask.sum() else 0.0

    # mediana odległości od osi na 30 % długości z każdej strony: ostrze jest szerokie na całym odcinku, a uchwyt wąski — dyndający łańcuszek
    # przy głowicy (tasak Rzeźnika) to mało wierzchołków, więc mediany nie przesuwa (średnia z samych 12 % końca myliła się właśnie przez łańcuszek)
    s_lo = spread(proj < lo + 0.30 * span)
    s_hi = spread(proj > hi - 0.30 * span)
    handle_at_lo = s_lo < s_hi                         # węższy koniec = uchwyt
    if handle in ("lo", "hi"):                         # jawne nadpisanie (`--attach-handle`), gdy heurystyka się myli
        handle_at_lo = handle == "lo"
    print("ATTACH spread lo/hi", round(s_lo, 4), round(s_hi, 4))
    d = ax if handle_at_lo else -ax                    # kierunek uchwyt → czubek ostrza
    handle_pt = c + ax * (lo if handle_at_lo else hi)
    k = length / span
    target = Vector(forward).normalized()
    rot = Vector(d).rotation_difference(target).to_matrix()
    # obrót wokół osi długości: szeroka płaszczyzna ostrza (najmniejsza oś główna = grubość) ma być zwrócona do kamery gry (±Y), nie krawędzią
    thick = rot @ Vector(vt[2])
    tp = thick - target * thick.dot(target)
    want = Vector((0.0, 1.0, 0.0))
    want = want - target * want.dot(target)
    if tp.length > 1e-6 and want.length > 1e-6:
        if tp.angle(-want) < tp.angle(want):
            want = -want
        rot = tp.rotation_difference(want).to_matrix() @ rot
    # rękojeść: przedziały długości (co 2,5 %) w pierwszej połowie, w których rozpiętość w płaszczyźnie ostrza (oś główna 2) jest mniejsza
    # niż połowa rozpiętości ostrza. Łańcuszek wiszący przy głowicy (tasak z Meshy) jest szeroki, więc do rękojeści nie wchodzi.
    tt = (pts - handle_pt) @ d / span
    wv = (pts - c) @ vt[1]
    blade_r = float(np.ptp(wv[tt > 0.5])) if (tt > 0.5).any() else 0.0
    hmask = np.zeros(len(pts), bool)
    for i in range(20):
        m = (tt >= i / 40) & (tt < (i + 1) / 40)
        if m.sum() >= 3 and float(np.ptp(wv[m])) < 0.5 * blade_r:
            hmask |= m
    handle_c = pts[hmask].mean(axis=0) if hmask.any() else None
    if handle_c is not None:
        print("ATTACH handle t %.3f–%.3f" % (float(tt[hmask].min()), float(tt[hmask].max())))
    edge = arg("--attach-edge")
    if edge and handle_c is not None:
        # krawędź tnąca: rękojeść tasaka leży przy grzbiecie, więc środek ostrza odsunięty od osi rękojeści wskazuje krawędź; obrót o 180°
        # wokół osi długości, gdy patrzy w przeciwną stronę niż `--attach-edge` (Rzeźnik v2: ostrze w przód, krawędź w dół)
        off = pts[tt > 0.5].mean(axis=0) - handle_c
        off = rot @ Vector(off - d * float(off @ d))
        want_e = Vector(tuple(float(x) for x in edge.split(",")))
        want_e = want_e - target * want_e.dot(target)
        if off.dot(want_e) < 0.0:
            rot = Matrix.Rotation(math.pi, 3, target) @ rot
            off = Matrix.Rotation(math.pi, 3, target) @ off
        print("ATTACH edge", tuple(round(x, 3) for x in off.normalized()))
    # granica uchwyt → ostrze z profilu szerokości (mediana odległości od osi w 40 przedziałach licząc od głowicy): pierwszy przedział
    # wyraźnie szerszy od samego uchwytu. W tym punkcie ostrze wychodzi spod pięści, a cały uchwyt chowa się w dłoni i przedramieniu.
    t = (pts - handle_pt) @ d / span
    q = pts - c
    q = q - np.outer(q @ ax, ax)
    dist = np.linalg.norm(q, axis=1)
    bins = [np.median(dist[(t >= i / 40) & (t < (i + 1) / 40)]) if ((t >= i / 40) & (t < (i + 1) / 40)).any() else 0.0 for i in range(40)]
    handle_w = float(np.median([b for b in bins[1:6] if b > 0])) if any(b > 0 for b in bins[1:6]) else 0.0
    junction = next((i / 40 for i in range(4, 40) if bins[i] > 2.0 * handle_w), 0.3)
    print("ATTACH junction", round(junction, 3), "handle_w", round(handle_w, 4))
    grip = Vector(handle_pt) + Vector(d) * junction * span
    wrist = L[bone]
    fist = wrist + Vector((0.02 * H, 0.0, -0.07 * H))        # dół pięści: tu ostrze wychodzi z dłoni
    side = bone.replace("Hand", "")
    ch = fist_channel(arm, side) if handle_c is not None else None
    if ch is not None:
        # dłoń z pazurami (`--claws`, Rzeźnik v2): rękojeść na osi kanału pięści (`fist_channel`, pazury zgięte jak w grze), środek rękojeści
        # w środku kanału, ostrze po stronie palca wskazującego. Wcześniej punkt pięści był stałym ułamkiem członu od linii kłykci, a kierunek
        # z `--attach-forward`: rękojeść leżała o 35° ukośnie i 4 cm od kanału — dwa palce przechodziły przez nią, dwa zamykały się obok.
        cc, ca, info = ch
        hp = pts[hmask]
        hc = hp.mean(axis=0)
        _, _, hv = np.linalg.svd(hp - hc, full_matrices=False)
        ha = hv[0] if float(hv[0] @ d) > 0.0 else -hv[0]               # oś rękojeści ku ostrzu
        axis = Vector(ca)
        rot = Vector(ha).rotation_difference(axis).to_matrix()
        # obrót wokół osi rękojeści: krawędź tnąca jak `--attach-edge` (rękojeść przy grzbiecie, więc środek ostrza odsunięty od osi
        # rękojeści wskazuje krawędź), bez niej płaz ku ±Y (do kamery gry)
        if edge:
            off = pts[tt > 0.5].mean(axis=0) - hc
            have = rot @ Vector(off - ha * float(off @ ha))
            want = Vector(tuple(float(x) for x in edge.split(",")))
        else:
            have = rot @ Vector(vt[1])
            want = Vector((0.0, 0.0, 1.0)) if abs(axis.z) < 0.9 else Vector((1.0, 0.0, 0.0))
        have = (have - axis * have.dot(axis)).normalized()
        want = (want - axis * want.dot(axis)).normalized()
        roll = math.atan2(axis.dot(have.cross(want)), have.dot(want))
        rot = Matrix.Rotation(roll, 3, axis) @ rot
        # drewno rękojeści: przedziały wzdłuż osi (co 1 cm) z 90. percentylem odległości od osi poniżej 1,3 mediany tej miary w zasięgu
        # rękojeści, puste przedziały (długie ściany) też; okucie przy ostrzu, głowica i łańcuszek są wyraźnie szersze. Tasak Rzeźnika miał
        # 15 cm drewna na dłoń z czterema pazurami na 22 cm (kłykcie ± pół odstępu): wskazujący i kciuk leżały na okuciu i piętce ostrza.
        # Krótsze drewno wydłuża się w największej przerwie między wierzchołkami (ostrze odsuwa się od pięści), a środek drewna idzie na środek palców.
        tq = ((pts - hc) @ ha) * k
        rq = np.linalg.norm((pts - hc) - np.outer((pts - hc) @ ha, ha), axis=1) * k
        r90 = {}
        for i in range(int(np.floor(tq.min() / 0.01)), int(np.floor(tq.max() / 0.01)) + 1):
            m = (tq >= i * 0.01) & (tq < (i + 1) * 0.01)
            if m.sum() >= 3:
                r90[i] = float(np.percentile(rq[m], 90))
        th_lo, th_hi = float(tq[hmask].min()), float(tq[hmask].max())
        wood_r = float(np.median([r for i, r in r90.items() if th_lo <= i * 0.01 <= th_hi]))

        def wood(i):
            return i not in r90 or r90[i] < 1.3 * wood_r
        lo_i = hi_i = 0
        while lo_i - 1 >= min(r90) and wood(lo_i - 1):
            lo_i -= 1
        while hi_i + 1 <= max(r90) and wood(hi_i + 1):
            hi_i += 1
        w0, w1 = lo_i * 0.01, (hi_i + 1) * 0.01
        tk = sorted(float((info["fingers"][n][0] - cc) @ ca) for n in info["circles"])
        gap = float(np.mean(np.diff(tk)))
        f0, f1 = tk[0] - gap / 2.0, tk[-1] + gap / 2.0
        stretch = max(0.0, (f1 - f0) - (w1 - w0))
        cut = (w0 + w1) / 2.0
        if stretch > 0.0:
            tin = np.sort(tq[(tq > w0) & (tq < w1)])
            if len(tin) > 1:
                j = int(np.argmax(np.diff(tin)))
                cut = float(tin[j] + tin[j + 1]) / 2.0
            moved = np.nonzero(tq > cut)[0]
            dv = Vector(ha * stretch / k)
            for i in moved:
                prop.data.vertices[int(i)].co += dv
            pts[moved] += ha * stretch / k
        print("ATTACH wood %.3f..%.3f (r90 %.4f), fingers %.3f..%.3f -> stretched %.3f at %.3f" % (w0, w1, wood_r, f0, f1, stretch, cut))
        w1 += stretch
        grip = Vector(hc + ha * ((w0 + w1) / 2.0) / k)
        hl = w1 - w0
        # promień jak w grze (`_solve_grip`): mediana odległości od osi wierzchołków broni między skrajnymi kłykciami (samo drewno)
        tf = ((pts - hc) @ ha) * k - (w0 + w1) / 2.0 + (f0 + f1) / 2.0
        hr = float(np.median(rq[(tf >= tk[0]) & (tf <= tk[-1])]))
        # środek kanału pięści leży w grubej dłoni (rękojeść weszłaby w nią na ok. 2 cm): odsunięcie prostopadle do osi, od skóry dłoni
        # (wierzchołki bez wag pazurów w zasięgu palców), aż skóra dłoni i wyprostowanych pazurów tej dłoni (z luzem `GRIP_CLEAR` gry) zostaje
        # poza rękojeścią — pazur, który dotyka jej już prosty, gra zostawia bez dopasowania (Rzeźnik: mały palec przy samym odsunięciu od dłoni).
        # Pazury zamyka na rękojeści gra (`enemy3d.gd` `_fit_grip`).
        bw = body.matrix_world
        claw_g = {g.index for g in body.vertex_groups if "Claw" in g.name}
        side_g = {g.index for g in body.vertex_groups if "%sClaw" % side in g.name}
        skin, nails = [], []
        for v in body.data.vertices:
            tot = sum(g.weight for g in v.groups)
            if tot <= 0.0:
                continue
            if sum(g.weight for g in v.groups if g.group in claw_g) < 0.5 * tot:
                skin.append((bw @ v.co)[:])
            elif sum(g.weight for g in v.groups if g.group in side_g) >= 0.5 * tot:
                nails.append((bw @ v.co)[:])
        A = np.array(axis[:])

        def across(points):
            q = np.array(points) - cc
            al = q @ A
            q = q[(al > f0 - 0.01 * H) & (al < f1 + 0.01 * H)]
            return q - np.outer(q @ A, A)
        q, qn = across(skin), across(nails)
        near = np.linalg.norm(q, axis=1) < hr + 0.015 * H
        shift = 0.0
        u = np.zeros(3)
        if near.any():
            u = -q[near].mean(axis=0)
            u = u - A * float(u @ A)
            u = u / np.linalg.norm(u)
            depth0 = float((hr - np.linalg.norm(q, axis=1)).max())

            def inside(s):
                palm = float((hr - np.linalg.norm(q - u * s, axis=1)).max())
                claw = float((hr + 0.0015 - np.linalg.norm(qn - u * s, axis=1)).max()) if len(qn) else -1.0
                return palm > 0.0008 * H or claw > 0.0
            while shift < 0.05 * H and inside(shift):
                shift += 0.0005 * H
            print("ATTACH palm: skin inside handle %.4f -> shift %.4f off the palm and straight claws" % (depth0, shift))
        fist = Vector(cc + u * shift + ca * (f0 + f1) / 2.0)
        print("ATTACH fist channel", tuple(round(float(c), 3) for c in cc), "axis", tuple(round(float(c), 3) for c in ca))
        print("ATTACH handle radius %.4f length %.3f, curl circles %s (thumb %s, index %s, pinky %s)" % (
            hr, hl, {n.split("Claw")[1]: round(r, 4) for n, (c_, r) in info["circles"].items()}, info["thumb"], info["index"], info["pinky"]))
        # kość `<Strona>Grip` (bez wag, dziecko dłoni): głowa w środku rękojeści, oś Y wzdłuż rękojeści ku ostrzu, Z ku krawędzi —
        # gra bierze z niej położenie rękojeści przy zamykaniu pazurów (`_fit_grip`)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="EDIT")
        eb = arm.data.edit_bones
        inv = arm.matrix_world.inverted()
        gb = eb.new("mixamorig:%sGrip" % side)
        gb.head, gb.tail = inv @ fist, inv @ (fist + axis * hl)
        gb.align_roll(inv.to_3x3() @ want)
        gb.parent = eb["mixamorig:" + bone]
        bpy.ops.object.mode_set(mode="OBJECT")
    elif any(b.name.startswith("mixamorig:%sClaw" % side) for b in arm.data.bones):
        raise SystemExit("ATTACH: dłoń z pazurami bez wykrytej rękojeści albo z mniej niż trzema pazurami — nie wiem, gdzie położyć uchwyt")
    for v in prop.data.vertices:
        p = rot @ ((Vector(v.co) - grip) * k)
        v.co = p + fist
    prop.data.update()
    vg = prop.vertex_groups.new(name="mixamorig:" + bone)
    vg.add(list(range(len(prop.data.vertices))), 1.0, "REPLACE")
    bpy.ops.object.select_all(action="DESELECT")
    prop.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    print("ATTACH", path, "length", round(span * k, 2), "handle_at_lo", handle_at_lo)


def render_pose(arm, body, prefix, name, H):
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.color_type = "TEXTURE"
    sc.render.resolution_x, sc.render.resolution_y = 900, 900
    if sc.world is None:
        sc.world = bpy.data.worlds.new("w")
    sc.world.color = (0.55, 0.57, 0.6)
    cam = sc.objects.get("cam") or bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    if cam.name not in sc.collection.objects:
        sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = H * 1.25
    d = Vector((1.0, -1.0, 0.1)).normalized()      # widok z przodu-boku
    cam.location = Vector((0, 0, H * 0.5)) + d * H * 3
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = "%s_%s.png" % (prefix, name)
    bpy.ops.render.render(write_still=True)


def main():
    src, dst = sys.argv[sys.argv.index("--") + 1], sys.argv[sys.argv.index("--") + 2]
    face = arg("--face", "-y")
    height = float(arg("--height", 1.8))
    P = PRESETS[arg("--preset", "humanoid")]
    prefix = arg("--preview")
    joints = arg("--joints")
    J = joints_from_rig(joints, face, height) if joints else None
    body, pts = load_and_normalize(src, face, height)
    H = float(pts[:, 2].max())
    L = J or landmarks(pts, H, P)
    for k in ("LeftHand", "LeftArm", "LeftUpLeg", "LeftFoot", "RightHand"):
        print("LM", k, tuple(round(c, 3) for c in L[k]))
    arm = build_armature(L, H)
    skin(body, arm, H)
    if "--claws" in sys.argv:
        grip = arg("--attach-bone", "RightHand") if arg("--attach") else ""
        add_claws(body, arm, H, float(arg("--claw-min", 0.04)),     # Rzeźnik: 0.03 (palec serdeczny i kciuk lewej dłoni 0,033–0,037 H)
                  pivot=float(arg("--claw-pivot", 0.0)),            # Rzeźnik: 0.02 (zawias pazura w dłoni, nie przy błonie)
                  grip_side=grip[:-len("Hand")] if grip.endswith("Hand") else None)
    attach = arg("--attach")
    if attach:
        fwd = tuple(float(x) for x in arg("--attach-forward", "0.12,0,-1").split(","))
        attach_prop(body, arm, L, H, attach, arg("--attach-bone", "RightHand"), float(arg("--attach-length", 0.8)), fwd,
                    arg("--attach-handle", "auto"))
        body = bpy.context.view_layer.objects.active
    if prefix:
        render_pose(arm, body, prefix, "rest", H)
        bpy.context.view_layer.objects.active = arm
        bpy.ops.object.mode_set(mode="POSE")
        pb = arm.pose.bones
        pb["mixamorig:LeftUpLeg"].rotation_mode = "XYZ"
        pb["mixamorig:LeftUpLeg"].rotation_euler = (0, math.radians(-35), 0)
        pb["mixamorig:RightArm"].rotation_mode = "XYZ"
        pb["mixamorig:RightArm"].rotation_euler = (math.radians(80), 0, 0)
        pb["mixamorig:Spine1"].rotation_mode = "XYZ"
        pb["mixamorig:Spine1"].rotation_euler = (0, math.radians(20), 0)
        bpy.context.view_layer.update()
        render_pose(arm, body, prefix, "pose", H)
        bpy.ops.object.mode_set(mode="OBJECT")
        for b in pb:
            b.rotation_euler = (0, 0, 0)
    # `--images=AUTO`: tekstury w formacie źródła (PNG mapy normalnych z Meshy bez strat; JPEG dopiero raz, w prep_enemy3d.py)
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format=arg("--images", "JPEG"), export_jpeg_quality=90, export_animations=False,
                              export_apply=False)
    print("OK", dst)


if __name__ == "__main__":
    main()
