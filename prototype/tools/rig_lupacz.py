"""Rig i klipy Łupacza. Uruchom z katalogu repozytorium (Blender 5.2):
blender -b -P prototype/tools/rig_lupacz.py -- art_src/enemies/meshy/lupacz_predator_v3.glb katalog_wynikowy [--variant=predator|shell|fur]
Wejście po prep_lupacz_v3.py (predator) albo prep_enemy3d.py (shell/fur): przód +X, stopy na Z=0, długość X = 1.90346.
Jednostki punktów szkieletu odpowiadają źródłu Meshy. Kształt i ruch eksportujemy razem w metrach.

Warianty (`VARIANTS`): „predator” (od 1.7.864, domyślny) — drapieżny Łupacz v3 (Wariant D „Węgiel i Zawalisko”, `lupacz_predator_v3.glb`):
masywne garbate barki, potężne przedramiona i długie pazury, bryły węgla i jedna lampa z tyłu, pełny PBR z wypieczonym AO w ORM;
płyty `Plate0` (hełm i kark), `Plate1` (środkowe głazy węgla), `Plate2` (tylne bryły z lampą).
„shell” (1.7.682–1.7.863) — łysy kret bez oczu w skorupie z łupka (`lupacz_shell_retopped.glb`).
„fur” (1.7.647–1.7.681) — pierwszy model w futrze (`lupacz_retopped.glb`), bez płyt.
"""
from pathlib import Path
import colorsys
import math
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

UNIT = 1.65 / 1.90346
FPS = 24
TAU = math.tau
AX = Vector((1, 0, 0))
AY = Vector((0, 1, 0))
AZ = Vector((0, 0, 1))
_args = sys.argv[sys.argv.index('--') + 1:]
source, destination = map(Path, [a for a in _args if not a.startswith('--')][:2])
destination.mkdir(exist_ok=True, parents=True)
VARIANT_NAME = next((a.split('=')[1] for a in _args if a.startswith('--variant=')), 'predator')

# Punkty szkieletu, wagi i zasięg ruchu łap dla każdej siatki. `spine`: (kość, rodzic, głowa, ogon); `front` / `hind`: bark, łokieć,
# nadgarstek, czubek pazura (strona +y); `axis`: kości tułowia wzdłuż osi x; `limb`: progi wag nóg; `reach`: mnożnik drogi przednich
# łap w ciosie i kopaniu (krótsze łapy), `stride`: mnożnik kroku. Wartości „shell” zmierzone z przekrojów siatki (2026-11-25).
VARIANTS = {
    'fur': {
        'spine': [('Hips','Root',(-.46,0,.47),(-.27,0,.58)), ('Spine','Hips',(-.27,0,.58),(.02,0,.72)), ('Chest','Spine',(.02,0,.72),(.30,0,.79)),
                  ('Neck','Chest',(.30,0,.79),(.51,0,.80)), ('Head','Neck',(.51,0,.80),(.93,0,.56)), ('Tail','Hips',(-.47,0,.42),(-.72,0,.24)),
                  ('TailEnd','Tail',(-.72,0,.24),(-.93,.015,.18))],
        'front': [(.24,.285,.66),(.17,.368,.365),(.435,.327,.106),(.665,.330,.040)],
        'hind': [(-.37,.280,.56),(-.13,.352,.325),(-.245,.345,.096),(-.035,.370,.040)],
        'axis': [(-.90,'TailEnd'),(-.65,'Tail'),(-.39,'Hips'),(-.12,'Spine'),(.18,'Chest'),(.42,'Neck'),(.64,'Head')],
        'tail_clamp': (.51, -.49),
        'limb': {'lateral': (.065,.27), 'low': (.38,.75), 'x_in': (-.61,-.38), 'x_out': (.66,.86), 'front_mix': (.002,.15),
                 'upper_front': (.23,.52), 'upper_hind': (.21,.47), 'wrist_front': .425, 'wrist_hind': -.245, 'paw_z': (.075,.195), 'paw_x': (.12,.045)},
        'reach': 1.0, 'stride': 1.0, 'plates': False,
    },
    'shell': {
        'spine': [('Hips','Root',(-.45,0,.36),(-.25,0,.42)), ('Spine','Hips',(-.25,0,.42),(.05,0,.46)), ('Chest','Spine',(.05,0,.46),(.38,0,.48)),
                  ('Neck','Chest',(.38,0,.48),(.58,0,.48)), ('Head','Neck',(.58,0,.48),(.96,0,.52)), ('Tail','Hips',(-.52,0,.30),(-.74,0,.17)),
                  ('TailEnd','Tail',(-.74,0,.17),(-.95,0,.10))],
        'front': [(.26,.24,.38),(.23,.29,.20),(.40,.30,.07),(.62,.31,.03)],
        'hind': [(-.37,.21,.35),(-.20,.25,.20),(-.30,.25,.075),(-.14,.26,.03)],
        'axis': [(-.90,'TailEnd'),(-.68,'Tail'),(-.42,'Hips'),(-.15,'Spine'),(.20,'Chest'),(.48,'Neck'),(.66,'Head')],
        'tail_clamp': (.30, -.55),
        # podbrzusze z tułowiem (1.7.853, z przekrojów siatki): łapa tylko w swoim paśmie x (`x_in`–`hind_x` tylna, `front_x`–`x_out`
        # przednia) i od wewnętrznej krawędzi łapy w y (`lateral`), pod spodem bez względu na y tylko stopy poniżej `sole_z`; wpływ łapy
        # rośnie od krawędzi skorupy na drodze `shell_fade`; podział między kości łapy z odległości od jej odcinków (`split_k`)
        'limb': {'lateral': (.11,.18), 'low': (.24,.40), 'x_in': (-.60,-.46), 'x_out': (.70,.80), 'hind_x': (-.10,.00), 'front_x': (.04,.16),
                 'sole_z': (.11,.15), 'shell_fade': .08, 'split_k': 8},
        'reach': .62, 'stride': .75, 'plates': True,
        # skorupa: ciemny, chłodny łupek (jasność < SHELL_V albo niebieskawy odcień) nad krawędzią `skirt` i przed szyją;
        # grzbiet ponad `top` zawsze; podział na płyty po x (zad | środek | kark)
        'shell': {'skirt': .26, 'x': (-.66, .52), 'top': .62, 'top_x': .42, 'v': .36, 'split': (-.25, .12)},
    },
    'predator': {
        # Drapieżny Łupacz v3 (1.7.864, zmierzone z przekrojów siatki lupacz_predator_v3.glb): masywne garbate barki,
        # długie potężne przedramiona, bryły antracytu i jedna mosiężna lampa centralnie na tylnym zwalisku (Plate2).
        'spine': [('Hips','Root',(-.26,0,.46),(-.04,0,.56)), ('Spine','Hips',(-.04,0,.56),(.22,0,.66)), ('Chest','Spine',(.22,0,.66),(.49,0,.72)),
                  ('Neck','Chest',(.49,0,.72),(.68,0,.70)), ('Head','Neck',(.68,0,.70),(.95,0,.66)), ('Tail','Hips',(-.36,0,.34),(-.53,0,.22)), ('TailMid','Tail',(-.53,0,.22),(-.715,0,.15)),
                  ('TailEnd','TailMid',(-.715,0,.15),(-.95,0,.13))],
        'front': [(.39,.30,.72),(.33,.43,.42),(.55,.45,.185),(.75,.47,.035)],
        'hind': [(-.14,.21,.48),(.02,.27,.29),(-.18,.24,.115),(.035,.29,.035)],
        'axis': [(-.80,'TailEnd'),(-.63,'TailMid'),(-.43,'Tail'),(-.30,'Hips'),(-.02,'Spine'),(.28,'Chest'),(.56,'Neck'),(.74,'Head')],
        'tail_clamp': (.42, -.22),
        'limb': {'lateral': (.14,.22), 'low': (.52,.72), 'x_in': (-.32,-.22), 'x_out': (.78,.90), 'hind_x': (.04,.12), 'front_x': (.16,.26),
                 'sole_z': (.12,.18), 'shell_fade': .10, 'split_k': 8},
        'reach': .85, 'stride': .88, 'plates': True, 'keep_pbr': True,
        # Pancerz z brył węgla i hełmu: podział geometryczny nad pasem żeber i barków (zad+lampa | środkowe głazy | hełm+kark).
        'shell': {'mode': 'geom', 'x': (-.44, .67), 'split': (-.07, .29),
                  'rear_z': .60, 'mid_z': .68, 'front_z': .82, 'front_y': .30},
    },
}
V = VARIANTS[VARIANT_NAME]

def vec(x, y, z):
    return Vector((x, y, z)) * UNIT

def ease(t):
    t = max(0.0, min(1.0, t))
    return t*t*(3.0-2.0*t)

def ramp(value, low, high):
    return ease((value-low)/(high-low))

def curve(t, keys):
    for (a, av), (b, bv) in zip(keys, keys[1:]):
        if t <= b:
            return av + (bv-av)*ramp(t, a, b)
    return keys[-1][1]

def angles(pitch=0, yaw=0, roll=0):
    return (Quaternion(AZ, math.radians(yaw)) @ Quaternion(AY, math.radians(pitch))
            @ Quaternion(AX, math.radians(roll))).to_matrix().to_4x4()

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(source))
body = next(o for o in bpy.context.scene.objects if o.type == 'MESH')
body.name = 'Lupacz'
if not V.get('keep_pbr', False):
    for material in body.data.materials:
        shader = next(n for n in material.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        # Na grafitowym futrze szeroki matowy odblask. Kredowe pazury wyróżnia ich albedo.
        for name, value in [('Metallic', 0.0), ('Roughness', 0.87), ('Specular IOR Level', 0.22)]:
            socket = shader.inputs[name]
            for link in list(socket.links):
                material.node_tree.links.remove(link)
            socket.default_value = value
        for node in material.node_tree.nodes:
            if node.type == 'NORMAL_MAP':
                node.inputs['Strength'].default_value = 0.7
body.data.transform(Matrix.Diagonal((UNIT, UNIT, UNIT, 1.0)) @ body.matrix_world)
body.parent = None
body.matrix_world = Matrix.Identity(4)
skel = bpy.data.armatures.new('Szkielet Łupacza')
arm = bpy.data.objects.new('Lupacz_Rig', skel)
bpy.context.scene.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
arm.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
parts = {}
def bone(name, parent, head, tail, deform=True):
    b = skel.edit_bones.new(name)
    b.head, b.tail = vec(*head), vec(*tail)
    if parent:
        b.parent = skel.edit_bones[parent]
    b.use_deform = deform
    parts[name] = parent

bone('Root', None, (0,0,0), (0,0,.16), False)
for name, parent, head, tail in V['spine']:
    bone(name, parent, head, tail)

legs = []
for suffix, sign in [('R',-1),('L',1)]:
    for front in (True, False):
        if front:
            pts = V['front']
            ids = ['UpperArm','Forearm','Forepaw']
        else:
            pts = V['hind']
            ids = ['Thigh','Shin','Hindpaw']
        pts=[(x,y*sign,z) for x,y,z in pts]
        chain=[n+'.'+suffix for n in ids]
        parent='Chest' if front else 'Hips'
        for i,name in enumerate(chain):
            bone(name,parent,pts[i],pts[i+1])
            parent=name
        legs.append((front,sign,chain, [vec(*p) for p in pts]))

bpy.ops.object.mode_set(mode='OBJECT')
mod = body.modifiers.new('Szkielet','ARMATURE')
mod.object = arm
mod.use_deform_preserve_volume = False
body.parent = arm
groups = {name:body.vertex_groups.new(name=name) for name in parts if name!='Root'}
axis_keys = V['axis']

def coincident_groups(mesh):
    """Grupy współpołożonych wierzchołków. Import glTF nie scala szwów UV (każdy bliźniak ma własne krawędzie), tolerancja jak
    w `enemy_mesh_repair.weld_seams`: 1e-6 rozmiaru siatki. Topologii nie zmieniamy — `weld_seams` przed podziałem na płyty
    przesunąłby granice `Plate0..2` i maski pancerza."""
    import numpy as np
    co = np.array([v.co[:] for v in mesh.vertices])
    tolerance = max(float(np.ptp(co, axis=0).max()) * 1e-6, 1e-9)
    _, inverse, counts = np.unique(np.round(co / tolerance).astype(np.int64), axis=0, return_inverse=True, return_counts=True)
    found = {}
    for index, key in enumerate(inverse.ravel()):
        if counts[key] > 1:
            found.setdefault(int(key), []).append(index)
    return list(found.values())

# Bliźniaki szwów UV (ENEMY_POLISH_PLAN.md E3, 1.7.857): do 1.7.856 `shell_dist` rozchodził się po krawędziach osobno dla każdego
# bliźniaka, więc dostawały różne wagi łap i szwy `Body` rozjeżdżały się w ruchu (124 szwy > 1 mm, do 118 mm w kontakcie ciosu).
twins = coincident_groups(body.data)
print('SEAM twin groups:', len(twins))

# ---------------------------------------------------------------- skorupa: powierzchnie płyt (warianty „shell” i „predator”)
# W „shell” ściana należy do skorupy, gdy ma kolor łupka nad krawędzią `skirt`; w „predator” — gdy leży w strefie geometrycznej
# brył węgla, lampy i hełmu nad barkami i żebrami. Płyty dzieli x: zad (Plate2) | środek (Plate1) | kark z hełmem (Plate0).
# Materiały „Plate0–2” to kopie materiału ciała (ta sama tekstura) — w Godocie osobne powierzchnie siatki, które `enemy3d.gd`
# przełącza w surowe ciało po rozbiciu płyty (enemy_mole.gd, maska `shell`).
shell_vertices = set()
if V['plates']:
    import numpy as np
    cfg = V['shell']
    base = body.data.materials[0]
    polys = body.data.polygons
    if cfg.get('mode') == 'geom':
        shell = []
        s0, s1 = cfg['split']
        for f in polys:
            c = f.center / UNIT
            if not (cfg['x'][0] < c.x < cfg['x'][1]):
                shell.append(False)
                continue
            if c.x < s0:
                shell.append(c.z > cfg['rear_z'])
            elif c.x < s1:
                shell.append(c.z > cfg['mid_z'])
            else:
                shell.append(c.z > cfg['front_z'] and abs(c.y) < cfg['front_y'])
    else:
        bsdf = next(n for n in base.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        img = bsdf.inputs['Base Color'].links[0].from_node.image
        W, H = img.size
        px = np.array(img.pixels[:], dtype=np.float32).reshape(H, W, 4)
        uv = body.data.uv_layers.active.data
        def looks_like_slate(f):
            u = sum(uv[i].uv.x for i in f.loop_indices) / f.loop_total
            v = sum(uv[i].uv.y for i in f.loop_indices) / f.loop_total
            r, g, b = px[min(H-1, max(0, int(v % 1.0 * H))), min(W-1, max(0, int(u % 1.0 * W))), :3]
            h, s, val = colorsys.rgb_to_hsv(float(r), float(g), float(b))
            return val < cfg['v'] or (.45 < h < .75 and s > .05)
        shell = []
        for f in polys:
            c = f.center / UNIT
            inside = cfg['x'][0] < c.x < cfg['x'][1] and c.z > cfg['skirt']
            shell.append(inside and (looks_like_slate(f) or (c.z > cfg['top'] and c.x < cfg['top_x'])))
    neighbours = [[] for _ in polys]
    by_edge = {}
    for f in polys:
        for key in f.edge_keys:
            by_edge.setdefault(key, []).append(f.index)
    for faces in by_edge.values():
        for a in faces:
            neighbours[a].extend(b for b in faces if b != a)
    for _ in range(4):
        shell = [(sum(shell[n] for n in neighbours[i]) * 2 > len(neighbours[i])) if neighbours[i] else shell[i] for i in range(len(polys))]
    for i in range(3):
        m = base.copy()
        m.name = 'Plate%d' % i
        body.data.materials.append(m)
    base.name = 'Body'
    counts = [0, 0, 0, 0]
    for f in polys:
        if not shell[f.index]:
            f.material_index = 0
            counts[0] += 1
            continue
        x = f.center.x / UNIT
        plate = 2 if x < cfg['split'][0] else (1 if x < cfg['split'][1] else 0)
        f.material_index = 1 + plate
        counts[1 + plate] += 1
        shell_vertices.update(f.vertices)
    print('SHELL faces body/plate0/plate1/plate2:', counts)

def body_weights(x,z):
    tz, tx = V['tail_clamp']
    coord=max(x,tx) if z>tz and x<tx else x
    if VARIANT_NAME == 'predator' and x < tx:
        # Łagodne przejście od nasady ogona do zadu, bez ciągnięcia lampy przy zwijaniu.
        coord = x + (tx - x) * ramp(z, .34, tz)
    if coord<=axis_keys[0][0]: return {axis_keys[0][1]:1.0}
    for (a,left),(b,right) in zip(axis_keys,axis_keys[1:]):
        if coord<=b:
            f=ramp(coord,a,b)
            return {left:1-f,right:f}
    return {'Head':1.0}

L = V['limb']

shell_dist = None
if 'shell_fade' in L and shell_vertices:
    # Odległość po krawędziach siatki od skorupy (jednostki źródła): skóra tuż pod krawędzią płyt idzie z tułowiem jak skorupa, a łapa
    # przejmuje ją dopiero w `shell_fade` — do 1.7.851 krawędź skorupy nad ramieniem graniczyła ze skórą ramienia i w chodzie
    # rozciągała się z 8 do ponad 100 mm (bark za przednią łapą), w kopaniu do 160 mm. Bliźniaki szwów łączą krawędzie zerowej
    # długości, więc odległość przechodzi przez szew.
    import numpy as np
    co = np.array([v.co[:] for v in body.data.vertices]) / UNIT
    ed = np.array([e.vertices[:] for e in body.data.edges])
    length = np.linalg.norm(co[ed[:, 0]] - co[ed[:, 1]], axis=1)
    if twins:
        welds = np.array([(group[0], other) for group in twins for other in group[1:]], dtype=ed.dtype).reshape(-1, 2)
        ed = np.concatenate([ed, welds])
        length = np.concatenate([length, np.zeros(len(welds))])
    shell_dist = np.full(len(co), np.inf)
    shell_dist[list(shell_vertices)] = 0.0
    for _ in range(200):
        before = shell_dist.copy()
        np.minimum.at(shell_dist, ed[:, 0], shell_dist[ed[:, 1]] + length)
        np.minimum.at(shell_dist, ed[:, 1], shell_dist[ed[:, 0]] + length)
        if np.array_equal(before, shell_dist):
            break

def limb_split(points, p, k):
    """Udziały kości łapy (górna, dolna, stopa) z odwrotności odległości punktu od trzech odcinków łańcucha (jednostki źródła)."""
    inv = []
    for a, b in zip(points, points[1:]):
        a, b = Vector(a), Vector(b)
        ab = b - a
        t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
        inv.append(1.0 / max((a + ab * t - p).length, .01) ** k)
    total = sum(inv)
    return tuple(v / total for v in inv)

final={}
for vertex in body.data.vertices:
    x,y,z=vertex.co / UNIT
    side='R' if y<0 else 'L'
    lateral=ramp(abs(y),*L['lateral'])
    low=1-ramp(z,*L['low'])
    if 'sole_z' in L:
        # Spód tułowia (podbrzusze, pachwiny, pierś pod szyją) i boki między łapami idą z kręgosłupem. Do 1.7.851 dolny próg z
        # (.15–.34) dawał wierzchołkom brzucha przy osi ~93% wagi podudzi i przedramion, rozdzielonych na lewą i prawą łapę: w chodzie,
        # ataku i kuli skóra brzucha ciągnęła się za łapami w błony (rozciąganie krawędzi do ×16–43).
        limb=low*(lateral+(1-lateral)*(1-ramp(z,*L['sole_z'])))
        hind_w=ramp(x,*L['x_in'])*(1-ramp(x,*L['hind_x']))
        if VARIANT_NAME=='predator' and x<.16:
            # Tylna pięta i wewnętrzna strona goleni mają iść z łapą aż do fałdu pachwiny.
            heel=ramp(abs(y),.116,.147)*(1-ramp(z,.25,.435))
            heel*=ramp(x,-.34,-.277)*(1-ramp(x,.135,.16))
            hind_w=max(hind_w,heel)
            limb=max(limb,heel)
        front_w=ramp(x,*L['front_x'])*(1-ramp(x,*L['x_out']))
    else:
        limb=low*(lateral+(1-lateral)*(1-ramp(z,.15,.34)))
        limb*=ramp(x,*L['x_in'])*(1-ramp(x,*L['x_out']))
        front_w=ramp(x,*L['front_mix'])
        hind_w=1-front_w
    if vertex.index in shell_vertices:
        limb=0.0                                     # skorupa jest sztywna z tułowiem — krawędź nad łapą nie idzie za łapą
    elif shell_dist is not None:
        limb*=ramp(float(shell_dist[vertex.index]),0.0,L['shell_fade'])
    weights={k:v*(1-limb*(front_w+hind_w)) for k,v in body_weights(x,z).items()}
    for front, influence in [(True,limb*front_w),(False,limb*hind_w)]:
        if influence < .0001: continue
        names = ('UpperArm','Forearm','Forepaw') if front else ('Thigh','Shin','Hindpaw')
        if 'split_k' in L:
            # Podział między kości łapy wg odległości od jej odcinków (bark–łokieć, łokieć–nadgarstek, nadgarstek–pazur): grzbiet dłoni
            # przed nadgarstkiem idzie z dłonią, a nie z przedramieniem (dawny podział po z ciągnął go za przedramieniem — ×4–9 w chodzie).
            split = limb_split(V['front'] if front else V['hind'], Vector((x, abs(y), z)), L['split_k'])
        else:
            wrist = L['wrist_front'] if front else L['wrist_hind']
            upper=ramp(z,*(L['upper_front'] if front else L['upper_hind']))
            paw=(1-ramp(z,*L['paw_z']))*ramp(x,wrist-L['paw_x'][0],wrist+L['paw_x'][1])
            split = (upper,(1-upper)*(1-paw),(1-upper)*paw)
        for n,w in zip(names,split):
            weights[n+'.'+side]=influence*w
    keep=sorted([(v,k) for k,v in weights.items() if v>.00001], reverse=True)[:4]
    total=sum(v for v,k in keep)
    final[vertex.index]={k:v/total for v,k in keep}

# Bliźniaki szwów UV dostają średnią wag i normalizację do 4 wpływów (szwy `Body` <= 1 mm w ruchu, `test_enemy_surface.gd`).
for group in twins:
    mean={}
    for index in group:
        for k,v in final[index].items():
            mean[k]=mean.get(k,0.0)+v/len(group)
    for index in group:
        final[index]=mean
for index,weights in final.items():
    keep=sorted([(v,k) for k,v in weights.items() if v>.00001], reverse=True)[:4]
    total=sum(v for v,k in keep)
    for v,k in keep:
        groups[k].add([index],v/total,'REPLACE')

# Dopasowanie dwukościowe trzyma palce na podłożu w podporze i zachowuje długość łapy.
rest = {k:skel.bones[k].matrix_local.copy() for k in parts}
ident = Matrix.Identity(4)
REACH = {}                                            # (klip, kość) → największy wyprost łapy: odległość celu / długość łapy
BAKING = ['']                                         # klip w trakcie wypieku

def solve_leg(out, chain, points, target, toe_angle, toe_yaw):
    upper,lower,paw=chain
    p0,p1,p2,_=points
    parent=parts[upper]
    start=out[parent] @ rest[parent].inverted() @ p0
    axis=(target-start).normalized()
    l1=(p1-p0).length
    l2=(p2-p1).length
    key=(BAKING[0],upper)
    REACH[key]=max(REACH.get(key,0.0),(target-start).length/(l1+l2))   # > 0,999: cel poza zasięgiem, stopa nie dosięga ziemi
    length=max(abs(l1-l2)+1e-5,min((target-start).length,l1+l2-.001))
    foot=start+axis*length
    along=(l1*l1-l2*l2+length*length)/(2*length)
    pole=(p1-p0) - (p2-p0).normalized()*(p1-p0).dot((p2-p0).normalized())
    perp=(pole-axis*pole.dot(axis)).normalized()
    knee=start+axis*along+perp*math.sqrt(max(0.0,l1*l1-along*along))
    for name,base,tip,oldbase,oldtip in [(upper,start,knee,p0,p1),(lower,knee,foot,p1,p2)]:
        rot=(oldtip-oldbase).rotation_difference(tip-base).to_matrix().to_4x4()
        rot @= rest[name].to_quaternion().to_matrix().to_4x4()
        rot.translation=base
        out[name]=rot
    out[paw]=angles(toe_angle,toe_yaw) @ rest[paw].to_quaternion().to_matrix().to_4x4()
    out[paw].translation=foot

def gait(t,offset,stance=.61,stride=None,lift=2.0):
    phase=(t+offset)%1.0
    stride=V['stride'] if stride is None else stride
    extent=.175*stride
    if phase < stance:
        return extent-2*extent*phase/stance,0.0,0.0,0.0
    f=(phase-stance)/(1-stance)
    s=math.sin(math.pi*f)
    return -extent+2*extent*ease(f),.118*stride*s**lift,.047*stride*s,(-15*math.sin(TAU*f))

ATTACK_FRAMES = 32
# Klatka, następnie przesunięcie bioder (x, y, z), pochylenie bioder,
# pochylenie, skręt i przechył klatki piersiowej, pochylenie i skręt głowy.
# 4: przysiad, 12–14: uniesienie na zadzie, 19: cios, 21: wyhamowanie.
ATTACK_BODY = [
    (0,  (   0,     0,     0,   0,   0,   0,   0,   0,   0)),
    (4,  (-.09,  .035, -.075,   8,   6,  -5,  -5,  -7,   5)),
    (12, (-.12,  .040, -.018, -26, -28, -24, -22,  27,  14)),
    (14, (-.10,  .045, -.018, -25, -27, -25, -23,  25,  12)),
    (19, ( .33, -.055, -.020,   7,  12,  25,  18, -17, -18)),
    (21, ( .36, -.065, -.037,   8,  12,  28,  16, -18, -18)),
    (25, ( .17, -.016, -.056,   4,   6,  11,   7,  -5,  -9)),
    (32, (   0,     0,     0,   0,   0,   0,   0,   0,   0)),
]
# Ścieżki nadgarstków w przestrzeni podłoża względem pozycji spoczynkowej.
# Dodatnia wartość poprzeczna oznacza ruch na zewnątrz odpowiedniego barku.
# Pozycja, potem pochylenie i odchylenie pazurów w stopniach.
ATTACK_STRIKE_PAW = [
    (0,  (   0,    0,     0,   0,   0)),
    (4,  (   0,    0,     0,   0,   0)),
    (9,  (-.22,  .24,   .80, -40,  28)),
    (13, (-.29,  .14,  1.25, -56,  18)),
    (15, (-.082, .17,  1.18, -36,  24)),
    (17, ( .59,  .12,   .82, -11,  10)),
    (18, ( .77,  .04,   .48,  5.5, -10)),
    (19, ( .76, -.08,   .25,  16, -28)),
    (21, ( .48, -.20,   .08,  15, -46)),
    (24, ( .41, -.17,  .015,   3, -28)),
    (27, ( .17,  .02,   .13, -10,   3)),
    (30, ( .00,  .00,   .00,   0,   0)),
    (32, (   0,    0,     0,   0,   0)),
]
ATTACK_BRACE_PAW = [
    (0,  (   0,    0,    0,   0,   0)),
    (5,  (   0,    0,    0,   0,   0)),
    (12, (-.08,  .06,  .48,  19,  10)),
    (14, ( .04,  .04,  .44,  15,   7)),
    (16, ( .15,  .075, .25,  10,   6)),
    (18, ( .25,  .10,    0,   0,   6)),
    (25, ( .25,  .10,    0,   0,   6)),
    (29, ( .16,  .04,  .10, -10,   3)),
    (32, (   0,    0,    0,   0,   0)),
]

# 100 próbek roboczych. Czas w grze wynika z DIG_EVERY i numeru ruchu.
DIG_FRAMES = 100
DIG_HIT = .42
# Faza, przesunięcie nadgarstka do przodu, w górę, obrót palców, odwiedzenie.
DIG_PAW=[
    (.11,(-.238,.002,0,.045)),
    (.20,(-.20,.135,-12,.105)),
    (.30,(-.055,.33,-32,.129)),
    (.37,(.149,.33,-28,.075)),
    (.42,(.221,.266,-13,.02)),
    (.46,(.206,.196,3,.001)),
    (.55,(.135,.098,17,-.025)),
    (.64,(.042,.035,6,-.005)),
    (.73,(-.012,.002,0,.032)),
    (.88,(-.105,.002,0,.045)),
    (1.11,(-.238,.002,0,.045))]
CURL_FRAMES = 14                                     # 0,58 s przy 24 kl./s — zapowiedź kuli trwa 0,6 s (enemy_mole.gd ROLL_WINDUP)
CURL_LIFT = .10                                      # podniesienie bioder w kłębku: zwinięty ryj nie wchodzi w podłoże
BELLY_FRAMES = 24

def dig_paw(f):
    f%=1.
    if f<.11: f+=1.
    # Hermite z ograniczeniem stycznych dla monotonicznych przedziałów.
    def slope(i,n):
        if i==0 or i==len(DIG_PAW)-1: return -.51 if n==0 else 0
        a,b,c=DIG_PAW[i-1:i+2]
        p=(b[1][n]-a[1][n])/(b[0]-a[0])
        q=(c[1][n]-b[1][n])/(c[0]-b[0])
        return 2*p*q/(p+q) if p*q>0 else 0
    for i,((a,u),(b,v)) in enumerate(zip(DIG_PAW,DIG_PAW[1:])):
        if f<=b:
            s=(f-a)/(b-a)
            return tuple(u[n]+(v[n]-u[n])*ease(s)+(b-a)*s*(1-s)*((1-s)*slope(i,n)-s*slope(i+1,n)) for n in range(4))

def attack_pose(frame, keys):
    for (start, pose_a), (end, pose_b) in zip(keys, keys[1:]):
        if frame <= end:
            blend = ramp(frame, start, end)
            return tuple(a + (b-a)*blend for a, b in zip(pose_a, pose_b))
    return keys[-1][1]


# Odległość/cykl w px, czas podparcia, fazy lądowań PR, PL, TR, TL.
GAITS={
    'walk':(8,.60,(.25,.75,.0,.50)),
    'trot':(12,.39,(.035,.535,.50,.0)),
    'bound':(20,.24,(.42,.51,.0,.085)),
}
def step(action,t,front,sign):
    travel,stance,touch=GAITS[action]
    phase=(t-touch[(0 if front else 2)+(sign>0)])%1.
    v=travel*1.90346/20
    bias=-.112 if front else .023
    half=stance*v*.5
    if phase<stance:
        return bias+half-v*phase,0.,0.,0.
    # Hermite z prędkością gruntu na obu końcach. Krótki wyprost za ciałem i zejście wstecz.
    u=(phase-stance)/(1-stance)
    s=math.sin(math.pi*u)
    sweep=2*half*ease(u)-v*(1-stance)*u*(1-u)*(1-2*u)*math.exp(-6*u*(1-u))
    h={'walk':.099,'trot':.144,'bound':.200}[action]*(1 if front else .83)
    return bias-half+sweep,h*s*(1+.18*math.cos(math.pi*u)),(.034 if front else .019)*s,-13*s*math.cos(math.pi*u)


def build_pose(action,t):
    wave=math.sin(TAU*t)
    dx=dy=dz=0.0
    chest_pitch=chest_yaw=chest_roll=head_pitch=head_yaw=0.0
    pelvis_pitch=tail_yaw=tail_tilt=0.0
    tail_yaw=3.4*wave
    if action=='idle':
        breathe=math.sin(TAU*t-.4)
        sample=math.exp(-((t-.34)/.087)**2)+.55*math.exp(-((t-.49)/.047)**2)
        dz=-.018+.009*breathe
        dy=.015*wave
        chest_pitch=2-1.6*wave
        head_pitch=7+9*sample-10*math.exp(-((t-.75)/.105)**2)
        head_yaw=9*math.sin(TAU*t-.7)
        chest_roll=1.5*math.sin(TAU*t+.6)
        tail_yaw=3*math.sin(TAU*t-.7)
    elif action=='sleep':
        dz=-.097+.009*wave
        chest_pitch=11-1.6*wave
        head_pitch=22+2*wave
        head_yaw=-7
        tail_tilt=6
    elif action=='turn':
        # Nos prowadzi obrót, łapy przestawiają się parami po przekątnej.
        dz=-.042*math.sin(math.pi*t)
        head_yaw=14*math.sin(TAU*t)
        chest_yaw=6*math.sin(TAU*t)
        tail_yaw=-11*math.sin(math.pi*t)
    elif action=='fall':
        chest_pitch=5+3*t
        head_pitch=8-9*t
        tail_tilt=6-10*t
    elif action=='land':
        dz=-.086*math.sin(math.pi*t)**2
        chest_pitch=6*math.sin(math.pi*min(t*1.6,1))
        head_pitch=4*math.sin(math.pi*t)
        tail_tilt=-6*math.sin(math.pi*t)
    elif action in GAITS:
        if action=='walk':
            dz=-.036-.012*math.cos(2*TAU*(t-.12))
            dy=-.029*math.cos(TAU*(t-.36))
            chest_roll=3.5*math.cos(TAU*(t-.38))
            chest_yaw=-4.5*math.sin(TAU*t)
            chest_pitch=2.2+1.9*math.cos(2*TAU*(t-.37))
            pelvis_pitch=-1.1*math.cos(2*TAU*(t-.27))
            head_pitch=4-.8*chest_pitch+1.5*math.sin(2*TAU*(t-.05))
            tail_yaw=7*math.sin(TAU*t-.8)
        elif action=='trot':
            dz=-.006-.034*math.cos(2*TAU*(t-.19))
            chest_roll=4*math.cos(TAU*(t-.13))
            dy=-.018*math.cos(TAU*(t-.18))
            chest_yaw=-3.8*math.cos(TAU*t)
            chest_pitch=2.6+2.3*math.sin(2*TAU*(t-.12))
            pelvis_pitch=-1.6*math.sin(2*TAU*(t-.07))
            head_pitch=3-.85*chest_pitch
            tail_yaw=6*math.sin(TAU*t-.7)
        else:
            dz=.004-.070*math.cos(TAU*(t-.16))
            pelvis_pitch=4.8*math.sin(TAU*(t-.27))
            chest_pitch=1.6+6.6*math.sin(TAU*(t-.38))
            chest_roll=2.6*math.sin(TAU*(t-.45))
            chest_yaw=3*math.sin(TAU*(t-.24))
            head_pitch=3.5-.85*(pelvis_pitch+chest_pitch)
            tail_yaw=4*math.sin(TAU*t-.35)
            tail_tilt=6+6*math.sin(TAU*t-1)
        head_yaw=-.73*chest_yaw
    elif action in ('cling','grip'):
        if action=='cling':
            dz=-.076+.008*wave
            chest_pitch=2+1.5*wave
            head_pitch=4*math.sin(TAU*t+.5)
            chest_roll=2.4*wave
            head_yaw=-5*wave
        else:
            pull=math.exp(-((t-.25)/.105)**2)+.64*math.exp(-((t-.73)/.15)**2)
            dx=-.035-.06*pull
            dz=-.018-.085*pull
            pelvis_pitch=-18+3*pull
            chest_pitch=-20+6*pull
            head_pitch=18+7*pull
            chest_roll=4.5*wave
            head_yaw=-6*wave
            tail_tilt=18
    elif action=='attack':
        attack_frame = t * ATTACK_FRAMES
        (dx, dy, dz, pelvis_pitch, chest_pitch, chest_yaw, chest_roll,
         head_pitch, head_yaw) = attack_pose(attack_frame, ATTACK_BODY)
        dx *= V['reach']; dy *= V['reach']; dz *= V['reach']        # wypad tułowia w zasięgu krótszych tylnych łap
        tail_yaw = -.65 * chest_yaw
    elif action=='dig':
        phase=t-DIG_HIT
        dx=.020+.048*math.cos(2*TAU*(phase-.065))
        dz=-.064-.022*math.cos(2*TAU*(phase-.102))
        dy=.023*math.cos(TAU*(phase-.03))
        pelvis_pitch=-2.5+1.4*math.sin(2*TAU*phase)
        chest_pitch=8+4*math.cos(2*TAU*(phase-.07))
        chest_yaw=13*math.cos(TAU*(phase+.035))
        chest_roll=5*math.cos(TAU*(phase-.045))
        head_pitch=21+9*math.cos(2*TAU*(phase+.018))
        head_yaw=-.9*chest_yaw
        tail_yaw=-8*math.cos(TAU*(phase-.12))
        tail_tilt=6+3*math.sin(2*TAU*(phase-.09))
    elif action=='curl':
        # Pancerna kula (LUPACZ_PLAN.md L4): w 0,6 s zapowiedzi zwija się w kłębek — ryj pod brzuch, zad i ogon pod siebie, łapy
        # podciągnięte; grzbiet z płytami robi kopułę. Ostatnia klatka to poza toczenia (enemy3d.gd obraca całość wokół środka kuli).
        k=ease(t)
        if VARIANT_NAME == 'predator':
            # Przód chowa się przed tyłem. Nie zmieniaj obwiedni końcowej kuli.
            dz=-0.08*k
            pelvis_pitch=-42*k
            chest_pitch=54*k
            head_pitch=82*ease(t/.78)
            tail_tilt=-138*ramp(t,.15,1)
        else:
            dz=CURL_LIFT*k
            pelvis_pitch=-38*k
            chest_pitch=46*k
            head_pitch=72*k
            tail_tilt=-75*k
        tail_yaw=0.0
    elif action=='belly_up':
        # Po zderzeniu leży na grzbiecie (enemy3d.gd odwraca model): łapy młócą powietrze, łeb się szarpie — pętla.
        chest_pitch=-6+3*math.sin(2*TAU*t)
        head_pitch=-14+10*math.sin(2*TAU*t+.8)
        head_yaw=22*math.sin(TAU*t)
        chest_roll=7*math.sin(TAU*t)
        tail_yaw=14*math.sin(2*TAU*t)
    elif action=='emerge':
        dx=curve(t,[(0,-1.64),(.12,-1.52),(.27,-1.34),(.40,-1.16),(.55,-.78),(.77,-.38),(.92,-.06),(1,0)])
        dz=curve(t,[(0,-.19),(.32,-.19),(.46,-.11),(.62,-.022),(.76,-.065),(.92,.022),(1,0)])
        chest_pitch=curve(t,[(0,12),(.20,10),(.39,-6),(.53,-12),(.68,5),(.83,2),(1,0)])
        head_pitch=curve(t,[(0,14),(.24,10),(.46,-13),(.61,-9),(.83,6),(1,0)])
        chest_roll=5*math.sin(TAU*t*1.6)*math.sin(math.pi*t)
        tail_yaw=9*math.sin(TAU*t*1.7)*math.sin(math.pi*t)
    rig={}
    def add(name, tilt=0, yaw=0, roll=0, offset=None):
        p=parts[name]
        base=(rig[p] @ rest[p].inverted() if p else ident) @ rest[name]
        mat=angles(tilt,yaw,roll) @ base
        mat.translation=base.translation + (offset if offset is not None else Vector((0,0,0)))
        rig[name]=mat
    add('Root',offset=vec(dx,0,0))
    pelvis_roll = (-.12 if action == 'attack' else -.4) * chest_roll
    add('Hips',pelvis_pitch,roll=pelvis_roll,offset=vec(0,dy,dz))
    add('Spine',chest_pitch*.45,yaw=chest_yaw*.45,roll=chest_roll*.45)
    add('Chest',chest_pitch*.55,yaw=chest_yaw*.55,roll=chest_roll*.55)
    add('Neck',head_pitch*.45,yaw=head_yaw*.50)
    add('Head',head_pitch*.55,yaw=head_yaw*.50)
    tail_lift = max(0.0, -pelvis_pitch) * (.85 if VARIANT_NAME == 'predator' else .30) if action == 'attack' else 0.0
    if 'TailMid' in parts:
        # Rozłóż skręt na trzy stawy w osi ogona, żeby końcówka chowała się pod brzuchem.
        add('Tail',tilt=tail_lift+tail_tilt*.45,yaw=tail_yaw*.55)
        add('TailMid',tilt=tail_tilt*.38,yaw=tail_yaw*.30)
        add('TailEnd',tilt=tail_lift*.35+tail_tilt*.30,yaw=tail_yaw*.35)
    else:
        add('Tail',tilt=tail_lift+tail_tilt*.55,yaw=tail_yaw*.55)
        add('TailEnd',tilt=tail_lift*.35+tail_tilt*.45,yaw=tail_yaw*.65)
    for front,sign,chain,pts in legs:
        fx=fy=fz=toe=toe_yaw=0.0
        if action=='turn':
            u=2*t-(0 if front==(sign<0) else 1)
            if 0<u<1:
                fz=.098*math.sin(math.pi*u)
                fy=.046*math.sin(math.pi*u)
                fx=-.045*math.sin(TAU*u)
        elif action=='fall':
            fx=(-.09+.13*t if front else .09)
            fz=(.18-.16*t if front else .15-.07*t)
            toe=-12*(1-t)
        elif action in GAITS:
            fx,fz,fy,toe=step(action,t,front,sign)
        elif action=='cling':
            fx=(-.09 if front else .02)+sign*.10
            fy=.035
        elif action=='grip':
            if front:
                fx=.206-dx
                fy=-.21+.014*wave
                fz=.64+.04*sign-.015*pull
                toe=24
                toe_yaw=-25
            else:
                fx=-dx
        elif action=='attack':
            if front:
                keys = ATTACK_STRIKE_PAW if sign < 0 else ATTACK_BRACE_PAW
                fx, fy, fz, toe, toe_yaw = attack_pose(attack_frame, keys)
                fx *= V['reach']; fy *= V['reach']; fz *= V['reach']       # krótsze łapy skorupiaka: ta sama droga w skali łapy
            # Tylne łapy odpychają ciało, a przeciwległy nadgarstek łapie ciężar przed ciosem.
            fx -= dx
        elif action=='dig':
            if front:
                fx,fz,toe,fy=dig_paw(t+(0 if sign<0 else .5))
                toe_yaw=-5*math.cos(TAU*(t-DIG_HIT))
            else:
                # Podparcie przeciwległej łapy od 60 ms przed ciosem.
                phase=(t-.30-(.50 if sign<0 else 0))%1.
                v=11*1.90346/20
                stance=.52
                fx=.018+v*(.5*stance-phase)
                if phase>=stance:
                    u=(phase-stance)/(1-stance)
                    fx+=v*ease(u)
                    fz=.122*math.sin(math.pi*u)
                    fy=.026*math.sin(math.pi*u)
                    toe=-10*math.sin(TAU*u)
            fx-=dx
        elif action=='curl':
            k=ease(t)                                        # przednie łapy pod pierś, tylne pod brzuch — wszystkie w kłębku
            if VARIANT_NAME == 'predator':
                k=ease(t/.86) if front else ramp(t,.10,1)
                fx=(-.44 if front else .34)*k
                fz=(.46 if front else .34)*k
                fy=-.09*k
                toe=(-65 if front else -45)*k
            else:
                fx=(-.20 if front else .22)*k
                fz=(.16 if front else .14)*k
                fy=-.04*k
                toe=(-50 if front else -35)*k
        elif action=='belly_up':
            offset=(0.0 if sign<0 else .5) if front else (.25 if sign<0 else .75)
            # Dwa nierówne szarpnięcia, krótkie zawahanie pomiędzy nimi.
            fx,fz,fy,toe=gait(2*t+.09*math.sin(TAU*t),offset)                    # dwa szybkie cykle na pętlę, wyżej niż w chodzie — młóci powietrze
            fx*=1.24; fz=fz*2.2+.085
        elif action=='emerge':
            offset=(.01 if sign<0 else .43) if front else (.56 if sign<0 else .08)
            if front and sign<0 and t < .58:
                fx=curve(t,[(0,.12),(.16,.41),(.30,.40),(.42,.25),(.58,-.10)])
                fz=curve(t,[(0,.18),(.17,.27),(.31,.135),(.43,.035),(.58,.009)])
                toe=curve(t,[(0,-28),(.20,-32),(.36,-4),(.49,12),(.58,0)])
            else:
                fx,fz,fy,toe=gait(1.85*t,offset)
                fade=math.sin(math.pi*min(1,t))**.65
                fx*=fade; fz*=fade; fy*=fade; toe*=fade
                if front and sign<0:
                    # Łapa zakotwiczona na krawędzi przechodzi płynnie do kroku.
                    pull=ramp(t,.58,.72)
                    fx=-.10*(1-pull)+fx*pull
                    fz=.009*(1-pull)+fz*pull
                    fy*=pull; toe*=pull
        # Czubek pazura obracanego w dół nadal opiera się o ziemię.
        fz=max(fz,.245*math.sin(math.radians(toe)))-(.0005 if front and (action in GAITS or action in ("idle","cling","dig","turn","land","sleep","fall")) else .010 if front else 0.0)
        target=pts[2]+vec(dx+fx,sign*fy,fz)
        solve_leg(rig,chain,pts,target,toe,sign*toe_yaw)
    return rig

# ---------------------------------------------------------------- odpadające płyty (raport Lupacz-AAA etap 2b, 1.7.1073)
# Siedem kształtów `break1..7` (numer = maska rozbitych płyt: bit 0 kark, 1 środek, 2 zad) na tej samej siatce, bez nowych trójkątów: bryły rozbitych
# płyt zapadają się do odartego grzbietu, błony rozpiętej na skórze dookoła. Granice płyt idą dolinami między głazami (`BREAK_CREASE`), więc każdy głaz
# odpada w całości i w całości zostaje. Od krawędzi całej sąsiadki skóra schodzi w dół tyle metrów, ile ma na siatce, więc nic się nie naciąga; drugi
# kanał UV mówi, gdzie jest ta ściana (view: `raw_side` w enemy3d.gd), bo ma zostać kamieniem, a nie mięsem. Pas skóry `BREAK_RING` m wokół idzie razem
# z bryłami: bez niego paski i brzegi zostawały jako kolce. Kształt liczy się po położeniu, nie po indeksie, więc bliźniaki szwów zostają razem.
BREAK_RING = .05
BREAK_RIB = (.013, .115)        # m: wysokość i odstęp żeber pod mięsem
BREAK_HOLD = (3.0, .3)          # jak mocno trzyma swoje miejsce ściana sąsiadki | reszta grzbietu
BREAK_CREASE = .2               # waga wklęsłości przy szukaniu granicy płyt (reszta: jak nisko leży)
BREAK_SEEDS = ((.34, 9), (.03, .17), (-9, -.16))      # m, x modelu: te ściany na pewno należą do płyty 0 | 1 | 2
BREAK_SPAN = ((.24, 9), (-.16, .36), (-9, .03))       # dalej płyta nie sięga

def break_shapes(mesh):
    import heapq
    import numpy as np
    co = np.array([v.co[:] for v in mesh.vertices])
    _, key = np.unique(np.round(co / 2e-5).astype(np.int64), axis=0, return_inverse=True)
    key = key.ravel()
    m = int(key.max()) + 1
    base = np.zeros((m, 3))
    base[key] = co
    edges = np.unique(np.sort(key[np.array([e.vertices[:] for e in mesh.edges])], axis=1), axis=0)
    edges = edges[edges[:, 0] != edges[:, 1]]
    src, dst = np.concatenate([edges[:, 0], edges[:, 1]]), np.concatenate([edges[:, 1], edges[:, 0]])
    length = np.linalg.norm(base[src] - base[dst], axis=1)
    tri = np.array([key[list(f.vertices)] for f in mesh.polygons])
    mat = np.array([f.material_index for f in mesh.polygons])

    # sąsiedztwo ścian przez wspólną krawędź (także przez szew UV): [ściana, ściana, krawędź]
    fe = np.sort(np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]]), axis=1)
    fi = np.tile(np.arange(len(tri)), 3)
    rows = {}
    for (a, b), f in zip(fe.tolist(), fi.tolist()):
        rows.setdefault((a, b), []).append(f)
    pairs = [(f, g, a, b) for (a, b), fs in rows.items() for i, f in enumerate(fs) for g in fs[i + 1:]]

    # ściany brył, które reguła `shell` zostawiła ciału (przód głazu za `front_y`): wyspy ciała zamknięte w skorupie
    link = [[] for _ in tri]
    for f, g, a, b in pairs:
        link[f].append(g)
        link[g].append(f)
    seen = mat > 0
    for f0 in range(len(tri)):
        if seen[f0]:
            continue
        isle, stack = [f0], [f0]
        seen[f0] = True
        while stack:
            for g in link[stack.pop()]:
                if not seen[g]:
                    seen[g] = True
                    isle.append(g)
                    stack.append(g)
        if len(isle) < 200:
            near = [int(mat[g]) for f in isle for g in link[f] if mat[g] > 0]
            if near:
                mat[isle] = max(set(near), key=near.count)

    def owners():
        own = np.zeros((3, m), bool)
        for b in range(3):
            own[b][tri[mat == b + 1].ravel()] = True
        return own
    own = owners()

    def spread(d, limit=60):
        for _ in range(limit):
            n = d.copy()
            np.minimum.at(n, src, d[dst] + length)
            if np.array_equal(n, d):
                break
            d = n
        return d

    def region(broken):
        gone = own[broken].any(axis=0)
        kept = own[[b for b in range(3) if b not in broken]].any(axis=0)
        return (spread(np.where(gone & ~kept, 0.0, np.inf)) < BREAK_RING) & ~kept, kept

    # 1. grzbiet bez wszystkich płyt: błona rozpięta na skórze dookoła
    free, _ = region([0, 1, 2])
    s = free[src]
    a, b = src[s], dst[s]
    n = np.bincount(a, minlength=m)[:, None].clip(1)
    p, prev, om, rho = base.copy(), base.copy(), 1.0, .9985
    for k in range(2500):
        q = np.stack([np.bincount(a, p[b, i], m) for i in range(3)], axis=1) / n
        om = 1.0 if k == 0 else 1.0 / (1.0 - rho * rho * (.5 if k == 1 else om * .25))      # przyspieszenie Czebyszewa
        p, prev = np.where(free[:, None], om * (q - prev) + prev, base), p
    floor, full = p, free

    # 2. granice płyt w dolinach między bryłami, a nie na równym x: zalewanie od szczytów, każda ściana do tej bryły, z której dojdzie się do niej
    #    najwyższą i najmniej wklęsłą drogą
    high = np.linalg.norm(base - floor, axis=1)
    cen = base[tri].mean(axis=1)
    nrm = np.cross(base[tri[:, 1]] - base[tri[:, 0]], base[tri[:, 2]] - base[tri[:, 0]])
    nrm /= np.linalg.norm(nrm, axis=1)[:, None].clip(1e-12)
    fh = high[tri].mean(axis=1)
    link = [[] for _ in tri]
    for f, g, _, _ in pairs:
        if mat[f] and mat[g]:
            w = cen[g] - cen[f]
            cost = BREAK_CREASE * max(0.0, float((nrm[f] - nrm[g]) @ w) / max(float(np.linalg.norm(w)), 1e-9)) - min(fh[f], fh[g])
            link[f].append((g, cost))
            link[g].append((f, cost))
    x = cen[:, 0]
    heap = [(-9.0, int(f), b) for b in range(3) for f in np.nonzero((mat > 0) & (x > BREAK_SEEDS[b][0]) & (x < BREAK_SEEDS[b][1]))[0]]
    heapq.heapify(heap)
    done = np.zeros(len(tri), bool)
    while heap:
        c, f, b = heapq.heappop(heap)
        if done[f] or not BREAK_SPAN[b][0] < x[f] < BREAK_SPAN[b][1]:
            continue
        done[f] = True
        mat[f] = 1 + b
        for g, cost in link[f]:
            if not done[g]:
                heapq.heappush(heap, (max(c, cost), int(g), b))
    mesh.polygons.foreach_set('material_index', mat.astype(np.int32))
    print('BREAK faces body/plate0/plate1/plate2:', np.bincount(mat, minlength=4).tolist())
    own = owners()

    # 3. ściana sąsiadki: od jej krawędzi skóra schodzi po najbliższej drodze do odartego grzbietu, tyle samo metrów, ile ma na siatce, więc nic
    #    się nie naciąga. `side`: 0 przy krawędzi, 1 u podnóża — w tym pasie shader zostawia kamień (UV2), mięso zaczyna się dopiero niżej.
    foot_at = floor[full]
    ft = foot_at.astype(np.float32)
    def wall(kept, free):
        hit = np.nonzero(kept & np.isin(np.arange(m), dst[free[src]]))[0]
        gap = np.linalg.norm(foot_at[None, :, :] - base[hit][:, None, :], axis=2)
        foot, fall = np.zeros((m, 3)), np.ones(m)
        foot[hit], fall[hit] = foot_at[gap.argmin(axis=1)], gap.min(axis=1).clip(.005)
        left, near = np.full(m, -np.inf), np.full(m, -1)                       # ile jeszcze metrów ściany pod wierzchołkiem: najwięcej z wszystkich dróg od krawędzi
        left[hit], near[hit] = fall[hit], hit
        for _ in range(80):
            n = left.copy()
            np.maximum.at(n, src, left[dst] - length)
            won = np.isfinite(n[src]) & (left[dst] - length >= n[src]) & (n[src] > left[src]) & free[src]
            if not won.any():
                break
            near = near.copy()
            left = left.copy()
            near[src[won]], left[src[won]] = near[dst[won]], n[src[won]]
        ok = free & (near >= 0)
        at = near.clip(0)
        r = np.where(ok, 1.0 - left / fall[at], np.inf)
        whose = np.where(ok, own[2][at] * 2 - own[0][at] * 1, 0)                  # która sąsiadka: 2 zad, −1 kark, 0 środek
        cross = (r[src] < 1) & (r[dst] < 1) & (whose[src] != whose[dst])           # wielka ściana głazu od jednej sąsiadki do drugiej: na grzbiet, nie mostem
        r[src[cross]] = 2.0
        return ok, r, base[at], foot[at]

    def settle(broken):
        free, kept = region(broken)
        ok, r, top, bot = wall(kept, free)
        on = ok & (r < 1.0)
        want = np.where(on[:, None], top + (bot - top) * r.clip(0, 1)[:, None], floor)
        hold = np.where(on, BREAK_HOLD[0], BREAK_HOLD[1])[:, None]
        s = free[src]
        a, b = src[s], dst[s]
        n = np.bincount(a, minlength=m)[:, None].clip(1)
        p = np.where(free[:, None], want, base)
        loose = np.nonzero(free & ~on)[0]
        for k in range(600):
            if k % 40 == 39:                                              # do powierzchni grzbietu, a nie do swojego miejsca na niej: reszta skóry rozkłada się równo między ścianą a brzegiem
                pt = p[loose].astype(np.float32)
                gap = (pt ** 2).sum(1)[:, None] + (ft ** 2).sum(1)[None, :] - 2 * pt @ ft.T
                near = np.argpartition(gap, 4, axis=1)[:, :4]
                w = 1.0 / (np.take_along_axis(gap, near, axis=1).clip(0) + 1e-5)
                want[loose] = (foot_at[near] * w[:, :, None]).sum(1) / w.sum(1)[:, None]
            q = np.stack([np.bincount(a, p[b, i], m) for i in range(3)], axis=1) / n
            p = np.where(free[:, None], (q + hold * want) / (1.0 + hold), base)
        return p

    fn = np.cross(floor[tri[:, 1]] - floor[tri[:, 0]], floor[tri[:, 2]] - floor[tri[:, 0]])
    nrm = np.zeros((m, 3))
    for i in range(3):
        np.add.at(nrm, tri[:, i], fn)
    nrm /= np.linalg.norm(nrm, axis=1)[:, None].clip(1e-9)
    deep = np.clip(spread(np.where(full, np.inf, 0.0)) / .07, 0, 1)            # przy brzegu rany żeber nie ma
    rib = np.maximum(0, np.sin(floor[:, 0] * TAU / BREAK_RIB[1] + 1.4 * np.abs(floor[:, 1]) / .1)) ** 2 * BREAK_RIB[0]
    floor = floor + nrm * (rib * deep)[:, None]
    body.shape_key_add(name='Basis', from_mix=False)
    for mask in range(1, 8):
        p = floor if mask == 7 else settle([b for b in range(3) if mask >> b & 1])
        shape = body.shape_key_add(name='break%d' % mask, from_mix=False)
        shape.data.foreach_set('co', p[key].astype(np.float32).ravel())
        shape.value = 0.0
        now, was = np.linalg.norm(p[edges[:, 0]] - p[edges[:, 1]], axis=1), np.linalg.norm(base[edges[:, 0]] - base[edges[:, 1]], axis=1)
        print('BREAK', mask, 'najdłuższa krawędź %.3f m, rozciągnięte > 3x i > 3 cm: %d, > 5x i > 3 cm: %d' % (now[now > was * 2].max(initial=0), ((now > was * 3) & (now > .03)).sum(), ((now > was * 5) & (now > .03)).sum()))

    # 4. UV2: odległość od przedniej (x) i tylnej (y) sąsiadki w wysokościach ściany / 2; 1 — nie ma jej
    side = np.ones((m, 2))
    for b in range(3):
        free, kept = region([b])
        both = wall(kept, free)[1]
        for i, o in ((0, b - 1), (1, b + 1)):
            if 0 <= o < 3:
                ok, r, _, _ = wall(own[o], free & ~own[o])
                r = np.where((r < 1) & (both >= 1), both, r)
                side[:, i] = np.where(ok & own[b] & ~own[o], np.minimum(side[:, i], (r / 2).clip(0, 1)), side[:, i])
                side[own[b] & own[o], i] = 0
    uv2 = mesh.uv_layers.new(name='side', do_init=False)
    at = side[key[np.array([l.vertex_index for l in mesh.loops])]]
    at[:, 1] = 1 - at[:, 1]                                                    # eksport glTF odwraca V
    uv2.data.foreach_set('uv', at.astype(np.float32).ravel())
    mesh.uv_layers.active_index = 0

if VARIANT_NAME == 'predator':
    break_shapes(body.data)

scene=bpy.context.scene
scene.render.fps=FPS
arm.animation_data_create()
CLIPS = [('idle',72), ('sleep',96), ('walk',60), ('trot',60), ('bound',60),
         ('turn',12), ('fall',12), ('land',8), ('cling',48), ('grip',36),
         ('emerge',48), ('attack',ATTACK_FRAMES), ('dig',DIG_FRAMES),
         ('curl',CURL_FRAMES), ('belly_up',BELLY_FRAMES)]
for clip, duration in CLIPS:
    BAKING[0]=clip
    action=bpy.data.actions.new(clip)
    arm.animation_data.action=action
    last={}
    for frame in range(duration+1):
        matrices=build_pose(clip,frame/duration)
        for name,parent in parts.items():
            local_rest=rest[parent].inverted() @ rest[name] if parent else rest[name]
            local_pose=matrices[parent].inverted() @ matrices[name] if parent else matrices[name]
            loc,quat,scale=(local_rest.inverted() @ local_pose).decompose()
            if name in last: quat.make_compatible(last[name])
            last[name]=quat.copy()
            pb=arm.pose.bones[name]
            pb.rotation_mode='QUATERNION'
            pb.location=loc
            pb.rotation_quaternion=quat
            pb.keyframe_insert('location',frame=frame,group=name)
            pb.keyframe_insert('rotation_quaternion',frame=frame,group=name)
    track=arm.animation_data.nla_tracks.new()
    track.name=clip
    strip=track.strips.new(clip,0,action)
    strip.name=clip
    track.mute=True
BAKING[0]=''
for clip, _ in CLIPS:
    print('REACH '+clip+':', ' '.join(f"{bone}={value:.3f}" for (c,bone),value in sorted(REACH.items()) if c==clip))
arm.animation_data.action=None
for pb in arm.pose.bones:
    pb.matrix_basis=Matrix.Identity(4)
arm.animation_data.action=bpy.data.actions['curl']
scene.frame_set(CURL_FRAMES)
deps = bpy.context.evaluated_depsgraph_get()
ev = body.evaluated_get(deps)
cm = ev.to_mesh()
cpts = [ev.matrix_world @ v.co for v in cm.vertices]
cx0, cx1 = min(p.x for p in cpts), max(p.x for p in cpts)
cz0, cz1 = min(p.z for p in cpts), max(p.z for p in cpts)
print(f"CURL_BALL_M: x=[{cx0:.3f},{cx1:.3f}] z=[{cz0:.3f},{cz1:.3f}] center=({(cx0+cx1)/2:.3f},{(cz0+cz1)/2:.3f}) r={max(cx1-cx0,cz1-cz0)/2:.3f}")
ev.to_mesh_clear()

scene.frame_start,scene.frame_end=0,max(n for _, n in CLIPS)
arm.animation_data.action=bpy.data.actions['idle']
scene.frame_set(0)
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
body.select_set(True)
bpy.context.view_layer.objects.active=arm
for im in bpy.data.images:
    if im.type=='IMAGE' and not im.packed_file:
        im.pack()
bpy.context.preferences.filepaths.save_version = 0
bpy.ops.wm.save_as_mainfile(filepath=str(destination/'lupacz.blend'))
settings=dict(filepath=str(destination/'lupacz.glb'),export_format='GLB',use_selection=True,export_animations=True,
              export_animation_mode='ACTIONS',export_image_format='JPEG',export_jpeg_quality=92,
              export_apply=False,export_skins=True,export_all_influences=False)
bpy.ops.export_scene.gltf(**settings)
print('LUPACZ',VARIANT_NAME,len(body.data.vertices),'vertices,',len(arm.data.bones),'bones, clips:',[a.name for a in bpy.data.actions])
