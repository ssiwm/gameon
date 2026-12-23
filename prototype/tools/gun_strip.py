"""Broń w częściach do widoku rozłożonego (STRIP_VIEW_PLAN.md): czyszczenie, oględziny i wymiana lufy z bliska.

Bryły zewnętrzne (zamek, szkielet, kurek, spust, przyrządy…) są wycinane z modelu gry (`art/char3d/fp/gun_<klucz>.glb`), więc złożona broń
wygląda tak samo jak w rękach; wnętrze, którego model z Meshy nie ma (lufa, sprężyny, iglica, zespół spustowy, magazynek), budują bryły z kodu.
Wynik: `art/char3d/strip/gunstrip_<klucz>.glb` — jeden węzeł na część, początek układu węzła w środku części, metry w układzie broni gry —
i `gunstrip_<klucz>.json` z układem części, nazwami i kolejnością (LAYOUT niżej). GLB nie ma tekstur: materiał `ext` gra bierze z modelu
4K, resztę (`steel`, `blued`, `spring`…) z shadera w strip_view.gd. Kolor wierzchołków R = starta krawędź (faza bryły) — shader rozjaśnia ją do gołej stali.
Węzły `tool_*` to małe narzędzia widoku (wycior 9 mm, szczotka, flanela, oliwiarka), początek układu w punkcie pracy.

Uruchomienie (z korzenia repo, ok. 20 s):
    blender -b --factory-startup -P prototype/tools/gun_strip.py -- p64
Po zmianie: godot --headless --path prototype --import, python tools/tex_vram.py --check (CLAUDE.md).

Układ pracy: milimetry jak GUNS["p64"] w gun_meshy.py — x wzdłuż lufy (wylot +), y w lewo, z w górę, oś lufy z = 0."""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

KEY = (sys.argv[sys.argv.index("--") + 1:] or ["p64"])[0]
assert KEY == "p64", "na razie tylko P-83 (pilot)"
PROTO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
SRC = os.path.join(PROTO, "art", "char3d", "fp", "gun_%s.glb" % KEY)
DST = os.path.join(PROTO, "art", "char3d", "strip")
OFF = Vector((38, 0, -167))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
COL = bpy.context.scene.collection
MAT = {}


def mat(name):
    if name not in MAT:
        MAT[name] = bpy.data.materials.new(name)
    return MAT[name]


base = {}
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    mw = o.matrix_world.copy()
    o.parent = None
    o.data.transform(Matrix.Translation(OFF) @ Matrix.Scale(1000, 4) @ mw)
    o.matrix_world = Matrix.Identity(4)
    base[o.name.split('__')[1] if '__' in o.name else 'body'] = o
    bm = bmesh.new()                                            # glTF dzieli wierzchołki na szwach UV — sklejone, inaczej każdy szew to „otwór”
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.005)
    bm.to_mesh(o.data)
    bm.free()
    if 'custom_normal' in o.data.attributes:
        o.data.attributes.remove(o.data.attributes['custom_normal'])
for o in [o for o in bpy.data.objects if o.type != 'MESH']:
    bpy.data.objects.remove(o)
for o in base.values():                                          # tekstury zostają w modelu 4K — tu sama geometria
    for i in range(len(o.data.materials)):
        o.data.materials[i] = mat('ext')


def paint(o, edge=-1, value=0.0):
    """Kolor wierzchołków (na narożnikach ścian): R = 1 na ścianach z materiałem `edge` (faza po fazowaniu), inaczej `value`."""
    me = o.data
    at = me.color_attributes.get('wear') or me.color_attributes.new('wear', 'FLOAT_COLOR', 'CORNER')
    for p in me.polygons:
        v = 1.0 if p.material_index == edge else value
        for li in p.loop_indices:
            if edge < 0 or p.material_index == edge or at.data[li].color[3] < 0.5:
                at.data[li].color = (v, 0.0, 0.0, 1.0)
    me.color_attributes.active_color = at


def bevel(o, width, seg=2):
    """Fazowanie ostrych krawędzi; ściany fazy dostają kolor starcia."""
    me = o.data
    me.materials.append(mat('_edge'))
    ei = len(me.materials) - 1
    md = o.modifiers.new('b', 'BEVEL')
    md.width = width
    md.segments = seg
    md.limit_method = 'ANGLE'
    md.angle_limit = math.radians(28)
    md.material = ei
    bpy.ops.object.modifier_apply(modifier='b')
    paint(o, ei)
    for p in me.polygons:
        if p.material_index == ei:
            p.material_index = 0
    me.materials.pop(index=ei)



def split(ob, name, box, fill='blued', planes=()):
    """Wycina z `ob` ściany w bryle (x0,x1,y0,y1,z0,z1; |y| gdy y0 >= 0) do osobnej siatki i zatyka otwory po obu stronach."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for co, no in planes:
        g = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=g, plane_co=co, plane_no=no, dist=1e-4)
    x0, x1, y0, y1, z0, z1 = box

    def hit(f):
        c = f.calc_center_median()
        y = abs(c.y) if y0 >= 0 else c.y
        return x0 <= c.x <= x1 and y0 <= y <= y1 and z0 <= c.z <= z1
    sel = [f for f in bm.faces if hit(f)]
    me2 = ob.data.copy()
    bm2 = bm.copy()
    bmesh.ops.delete(bm2, geom=[f for f in bm2.faces if not hit(f)], context='FACES')
    bmesh.ops.delete(bm, geom=sel, context='FACES')
    if fill not in ob.data.materials:
        ob.data.materials.append(mat(fill))
    fi = list(ob.data.materials).index(MAT[fill])
    me2.materials.append(mat(fill))
    fi2 = len(me2.materials) - 1
    for b, i in ((bm, fi), (bm2, fi2)):
        ed = [e for e in b.edges if e.is_boundary]
        r = bmesh.ops.holes_fill(b, edges=ed, sides=0)
        for f in r['faces']:
            f.material_index = i
            f.smooth = False
    bm.to_mesh(ob.data)
    bm2.to_mesh(me2)
    o2 = bpy.data.objects.new(name, me2)
    COL.objects.link(o2)
    return o2


# --------------------------------------------------------------- bryły zewnętrzne z modelu gry
slide = base['bolt']
slide.name = 'slide'
sf = split(slide, 'sight_front', (170, 188, 0, 9, 18.45, 40), planes=[((0, 0, 18.45), (0, 0, 1))])
sr = split(slide, 'sight_rear', (28, 46, 0, 9, 17.5, 40), planes=[((0, 0, 17.5), (0, 0, 1)), ((46, 0, 0), (1, 0, 0))])
tip = split(slide, 'tip', (188.2, 200, 0, 20, -9, 9), fill='bore', planes=[((188.2, 0, 0), (1, 0, 0))])
bpy.data.objects.remove(tip)
frame = base['body']
frame.name = 'frame'
ham = split(frame, 'hammer', (-5, 21.6, 0, 8, -0.8, 20), planes=[((21.6, 0, 0), (1, 0, 0)), ((0, 0, -0.8), (0, 0, 1)), ((0, 0, -8.9), (0, 0, 1))])
bpy.data.objects.remove(split(frame, 'junk', (-5, 200, 0, 40, -8.9, 40)))       # resztki rdzenia zamka i trzonu kurka nad szyną szkieletu
bpy.data.objects.remove(split(slide, 'junk', (0, 156.9, 0, 40, -40, -8.4), planes=[((156.9, 0, 0), (1, 0, 0)), ((0, 0, -8.4), (0, 0, 1))]))
LV = [((0, 8.2, 0), (0, 1, 0)), ((0, -8.2, 0), (0, 1, 0)), ((75.4, 0, 0), (1, 0, 0)), ((40.4, 0, 0), (1, 0, 0)), ((0, 0, -12.0), (0, 0, 1)), ((0, 0, -23.4), (0, 0, 1))]
stop = split(frame, 'slide_stop', (75.4, 106.0, 8.2, 30, -19.6, -12.0), planes=LV)
safe = split(frame, 'safety', (16.0, 40.4, 8.2, 30, -23.4, -12.0))
trg = base['trigger']
trg.name = 'trigger'
plate = base['mag']
plate.name = 'mag_plate'
for o in (slide, sf, sr, frame, ham, stop, safe, trg, plate):
    bpy.context.view_layer.objects.active = o
    for x in bpy.data.objects:
        x.select_set(x == o)
    bpy.ops.object.shade_auto_smooth(angle=math.radians(42))
    for md in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)
for o in (stop, safe):                                          # lustrzana dźwignia z Meshy po drugiej stronie — zostaje prawa (y < 0)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().y > 0], context='FACES')
    bm.to_mesh(o.data)


# --------------------------------------------------------------- narzędzia brył
def obj(name, bm, m, smooth=30.0, bev=0.0, seg=2):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    COL.objects.link(o)
    me.materials.append(mat(m))
    bpy.context.view_layer.objects.active = o
    for x in bpy.data.objects:
        x.select_set(x == o)
    paint(o)
    if bev > 0:
        bevel(o, bev, seg)
    bpy.ops.object.shade_auto_smooth(angle=math.radians(smooth))
    for md in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)
    return o


def revolve(name, prof, c, m, seg=40, bev=0.25, axis='X', close=True):
    """Profil [(wzdłuż osi, promień)] obrócony wokół osi przez punkt `c`."""
    bm = bmesh.new()
    rings = []
    for a, r in prof:
        ring = []
        for i in range(seg):
            t = 2 * math.pi * i / seg
            u, v = r * math.cos(t), r * math.sin(t)
            p = {'X': (a, u, v), 'Y': (u, a, v), 'Z': (u, v, a)}[axis]
            ring.append(bm.verts.new(Vector(c) + Vector(p)))
        rings.append(ring)
    pairs = list(zip(rings, rings[1:])) + ([(rings[-1], rings[0])] if close else [])
    for a, b in pairs:
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((a[i], a[j], b[j], b[i]))
    if not close:
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    return obj(name, bm, m, bev=bev)


def prism(name, pts, y0, y1, m, bev=0.4, holes=()):
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in pts]
    b = [bm.verts.new((x, y1, z)) for x, z in pts]
    n = len(pts)
    bm.faces.new(a)
    bm.faces.new(b)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    o = obj(name, bm, m, bev=0.0)
    for hx, hz, hr in holes:
        c = revolve('cut', [(y0 - 5, hr), (y1 + 5, hr)], (hx, 0, hz), m, seg=24, bev=0, axis='Y', close=False)
        boolean(o, c)
    if bev > 0:
        bpy.context.view_layer.objects.active = o
        for x in bpy.data.objects:
            x.select_set(x == o)
        bevel(o, bev)
        bpy.ops.object.shade_auto_smooth(angle=math.radians(30))
        for md in list(o.modifiers):
            bpy.ops.object.modifier_apply(modifier=md.name)
    return o


def boolean(o, c, op='DIFFERENCE'):
    bpy.context.view_layer.objects.active = o
    md = o.modifiers.new('c', 'BOOLEAN')
    md.object = c
    md.operation = op
    md.solver = 'EXACT'
    bpy.ops.object.modifier_apply(modifier='c')
    bpy.data.objects.remove(c)


def tube(name, path, r, m, seg=8, cap=True):
    """Drut o promieniu `r` wzdłuż łamanej (sprężyny, haczyki)."""
    bm = bmesh.new()
    rings = []
    n = len(path)
    up = Vector((0, 0, 1))
    prev = None
    for i, p in enumerate(path):
        d = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        if prev is None:
            s = d.cross(up)
            if s.length < 0.1:
                s = d.cross(Vector((0, 1, 0)))
        else:
            s = prev - d * prev.dot(d)
        s.normalize()
        prev = s
        t = d.cross(s)
        rings.append([bm.verts.new(p + r * (math.cos(a) * s + math.sin(a) * t)) for a in (2 * math.pi * k / seg for k in range(seg))])
    for a, b in zip(rings, rings[1:]):
        for k in range(seg):
            j = (k + 1) % seg
            bm.faces.new((a[k], a[j], b[j], b[k]))
    if cap:
        bm.faces.new(rings[0])
        bm.faces.new(rings[-1])
    return obj(name, bm, m, smooth=60)


def coil(p0, p1, r, turns, dead=1.0, n=22):
    """Sprężyna śrubowa od p0 do p1: zwoje bierne na końcach (dead) leżą ciasno."""
    p0, p1 = Vector(p0), Vector(p1)
    d = (p1 - p0)
    L = d.length
    d.normalize()
    s = d.cross(Vector((0, 1, 0)))
    if s.length < 0.1:
        s = d.cross(Vector((1, 0, 0)))
    s.normalize()
    t = d.cross(s)
    out = []
    N = int(turns * n)
    for i in range(N + 1):
        k = i / n
        e = dead * 0.25 / turns
        if k < dead:
            f = e * k / dead
        elif k > turns - dead:
            f = 1 - e * (turns - k) / dead
        else:
            f = e + (1 - 2 * e) * (k - dead) / (turns - 2 * dead)
        a = 2 * math.pi * k
        out.append(p0 + d * (L * f) + r * (math.cos(a) * s + math.sin(a) * t))
    return out


def join(name, *obs):
    for x in bpy.data.objects:
        x.select_set(x in obs)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    obs[0].name = name
    return obs[0]


# --------------------------------------------------------------- wnętrze
# lufa: komora z występem pod kołek, przewód, korona wylotu
b = revolve('barrel', [(90, 5.2), (90, 7.8), (92.5, 8.9), (117, 8.9), (120, 6.9), (184, 6.7), (184.6, 6.95), (190, 6.95), (191, 6.0), (190.4, 4.7), (150, 4.55)],
            (0, 0, 0), 'steel', seg=56, bev=0.3)
bore = revolve('bore', [(90.5, 5.3), (190.2, 4.72)], (0, 0, 0), 'bore', seg=40, bev=0, close=False)
lug = prism('lug', [(93, -5), (115, -5), (114, -17), (108, -19.5), (100, -19.5), (95, -15)], -6.2, 6.2, 'steel', bev=0.7, holes=((106.5, -13.5, 2.6),))
barrel = join('barrel', b, bore, lug)
# lufa wyborowa (p64_match): grubsza, rowkowana wzdłużnie, polerowana, z koroną wpuszczaną
b = revolve('barrel_match', [(90, 5.2), (90, 7.8), (92.5, 9.0), (117, 9.0), (121, 7.9), (189, 7.9), (191, 6.6), (189.6, 4.7), (150, 4.55)], (0, 0, 0), 'bright', seg=72, bev=0.35)
for i in range(8):
    a = 2 * math.pi * (i + 0.5) / 8
    c = revolve('cut', [(126, 0.2), (129, 1.7), (176, 1.7), (179, 0.2)], (0, 8.3 * math.cos(a), 8.3 * math.sin(a)), 'bright', seg=20, bev=0, close=False)
    boolean(b, c)
bore = revolve('bore2', [(90.5, 5.3), (189.4, 4.72)], (0, 0, 0), 'bore', seg=40, bev=0, close=False)
lug = prism('lug2', [(93, -5), (115, -5), (114, -17), (108, -19.5), (100, -19.5), (95, -15)], -6.2, 6.2, 'bright', bev=0.7, holes=((106.5, -13.5, 2.6),))
match = join('barrel_match', b, bore, lug)
# długa lufa (p64_long): ta sama komora, wylot 19,6 mm dalej (gunpart_p64_long.json muzzle x 0,1706 m), z gwintem przy koronie
b = revolve('barrel_long', [(90, 5.2), (90, 7.8), (92.5, 8.9), (117, 8.9), (120, 6.9), (184, 6.7), (184.6, 6.95), (194, 6.95)] +
            [(194.4 + 0.8 * i, 6.95 if i % 2 else 6.35) for i in range(15)] + [(207.4, 6.95), (208.6, 6.0), (208.0, 4.7), (150, 4.55)],
            (0, 0, 0), 'steel', seg=56, bev=0.0)
bore = revolve('bore3', [(90.5, 5.3), (207.8, 4.72)], (0, 0, 0), 'bore', seg=40, bev=0, close=False)
lug = prism('lug3', [(93, -5), (115, -5), (114, -17), (108, -19.5), (100, -19.5), (95, -15)], -6.2, 6.2, 'steel', bev=0.7, holes=((106.5, -13.5, 2.6),))
join('barrel_long', b, bore, lug)
tube('recoil_spring', coil((118, 0, 0), (186, 0, 0), 8.35, 15.5, 1.2), 0.68, 'spring', seg=10)
revolve('firing_pin', [(24, 1.6), (24, 3.1), (31, 3.1), (31, 2.2), (44, 2.2), (44, 3.1), (49, 3.1), (49, 1.7), (73, 1.7), (76, 0.9), (80.5, 0.8), (81, 0.3)], (0, 0, 3.2), 'bright', seg=28, bev=0.15, close=False)
tube('firing_spring', coil((50, 0, 3.2), (72, 0, 3.2), 2.55, 13, 1.0, 18), 0.32, 'spring', seg=8)
prism('extractor', [(74, 1.6), (99, 1.6), (101.5, 3.0), (101.5, 5.2), (98, 5.2), (97, 4.0), (84, 4.4), (80, 5.4), (74, 5.0)], -10.4, -7.0, 'blued', bev=0.35, holes=((84.5, 3.0, 0.9),))
tube('extractor_spring', coil((75, -5.5, 3), (75, 3, 3), 1.5, 7, 1.0, 16), 0.24, 'spring', seg=8)
# zespół spustowy: cięgno, sprężyna skrętna, osie, zaczep, wyrzutnik
bar = [(98, -22), (92, -18.2), (80, -17.2), (56, -17.0), (46, -14.6), (39, -14.4)]
up = [(98.6, -25.6), (90, -21.6), (80, -20.4), (57, -20.3), (50, -21.5), (45, -20.8), (39, -19.4)]
prism('trigger_bar', bar + list(reversed(up)), -10.6, -9.1, 'steel', bev=0.3, holes=((95.4, -21.6, 1.1),))
sp = coil((0, -3.5, 0), (0, 3.5, 0), 3.4, 4.5, 0.6, 20)
sp = [Vector((13, -3.5, -9))] + sp + [Vector((-12, 3.5, -10))]
o = tube('trigger_spring', [p + Vector((97, 0, -24)) for p in sp], 0.5, 'spring', seg=8)
revolve('trigger_pin', [(-11.5, 1.5), (-11.5, 2.1), (11.0, 2.1), (11.5, 1.5)], (95, 0, -22), 'bright', seg=22, bev=0.15, axis='Y', close=False)
prism('sear', [(30, -9.5), (36, -8.0), (39, -11), (37.5, -20), (33, -24.5), (29.5, -22), (31.5, -15)], -5.0, 5.0, 'steel', bev=0.4, holes=((34.6, -18.5, 1.7),))
revolve('sear_pin', [(-10.4, 1.1), (-10.4, 1.6), (9.8, 1.6), (10.4, 1.1)], (34.6, 0, -18.5), 'bright', seg=20, bev=0.15, axis='Y', close=False)
tube('sear_spring', coil((41, 0, -14), (41, 0, -23), 2.1, 6, 1.0, 16), 0.32, 'spring', seg=8)
prism('ejector', [(40, -9), (64, -9), (67.5, -2.6), (69.5, -2.4), (69.5, -11.5), (62, -12.6), (44, -12.6), (40, -11.5)], -4.6, -2.8, 'steel', bev=0.25, holes=((46, -10.8, 1.1),))
hb = prism('hammer_body', [(17, 4), (21.5, 3), (27, -6), (29.5, -13), (28.5, -17.5), (24, -19.5), (19.5, -17.5), (18.6, -12), (19.5, -5), (15.5, 0)], -3.6, 3.6, 'blued', bev=0.6, holes=((24, -14, 2.5),))
ham = join('hammer', ham, hb)
# kurek: oś, żerdź i sprężyna uderzeniowa
revolve('hammer_pin', [(-11.2, 1.7), (-11.2, 2.4), (10.7, 2.4), (11.2, 1.7)], (24, 0, -14), 'bright', seg=22, bev=0.15, axis='Y', close=False)
rod = revolve('strut_r', [(-88, 1.2), (-87, 1.8), (-36, 1.8), (-34, 3.1), (-31, 3.1), (-30, 1.8), (-25, 1.8)], (24, 0, 0), 'steel', seg=20, bev=0.15, axis='Z', close=False)
eye = prism('strut_e', [(24 + 4.2 * math.cos(t), -21.5 + 4.2 * math.sin(t)) for t in (2 * math.pi * i / 28 for i in range(28))], -1.7, 1.7, 'steel', bev=0.3, holes=((24, -21.5, 1.9),))
join('hammer_strut', rod, eye)
tube('mainspring', coil((24, 0, -36), (24, 0, -86), 4.3, 14, 1.2), 0.62, 'spring', seg=10)
# magazynek: pudełko z otworami kontrolnymi, donośnik, sprężyna; oś pochylona jak chwyt
lean = math.radians(17.5)
ML = 98.0


def lean_xf(o):
    o.data.transform(Matrix.Translation((38.5, 0, -106)) @ Matrix.Rotation(lean, 4, 'Y'))


def rect(w, d, r, z, n=6):
    pts = []
    for cx, cy, a0 in ((d - r, w - r, 0), (-(d - r), w - r, 90), (-(d - r), -(w - r), 180), (d - r, -(w - r), 270)):
        for i in range(n + 1):
            a = math.radians(a0 + 90 * i / n)
            pts.append(Vector((cx + r * math.cos(a), cy + r * math.sin(a), z)))
    return pts


def shell(name, w, d, r, z0, z1, th, m):
    bm = bmesh.new()
    rings = [[bm.verts.new(p) for p in rect(ww, dd, rr, z)] for ww, dd, rr, z in
             ((w, d, r, z0), (w, d, r, z1), (w - th, d - th, r - th, z1), (w - th, d - th, r - th, z0))]
    n = len(rings[0])
    for a, b in zip(rings, rings[1:] + rings[:1]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    return obj(name, bm, m, smooth=40)


tb = shell('mag_tube', 9.4, 17.0, 5.0, 0, ML, 0.9, 'park')
for i in range(5):
    c = revolve('cut', [(-20, 2.1), (20, 2.1)], (1.0, 0, 22 + i * 13.0), 'park', seg=24, bev=0, axis='Y', close=False)
    boolean(tb, c)
c = prism('cut', [(-20, ML + 5), (-9, ML + 5), (-9, ML - 5), (-20, ML - 9)], -12, 12, 'park', bev=0)      # wykrój warg
boolean(tb, c)
c = prism('cut', [(5, 60), (9, 60), (9, 68), (5, 68)], -12, -8, 'park', bev=0)
boolean(tb, c)
bpy.context.view_layer.objects.active = tb
for x in bpy.data.objects:
    x.select_set(x == tb)
bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
for md in list(tb.modifiers):
    bpy.ops.object.modifier_apply(modifier=md.name)
lean_xf(tb)
fo = prism('mag_follower', [(-14.8, 78), (13, 78), (15, 80), (15, 88), (9, 91.5), (-9, 89.0), (-14.8, 86.5)], -7.4, 7.4, 'follower', bev=0.8, holes=((0, 82.5, 2.4),))
lean_xf(fo)
zz = []
N = 11
for i in range(N * 2 + 1):                                       # sprężyna z drutu gięta w prostokąt, jak w prawdziwym magazynku
    z = 4 + 72 * i / (2 * N)
    s_ = 1 if i % 2 else -1
    zz += [Vector((-12.5 * s_, -5.5, z - 1.4)), Vector((-13.8 * s_, 0, z - 0.7)), Vector((-12.5 * s_, 5.5, z))] if s_ > 0 else \
          [Vector((-12.5 * s_, 5.5, z - 1.4)), Vector((-13.8 * s_, 0, z - 0.7)), Vector((-12.5 * s_, -5.5, z))]
ms = tube('mag_spring', zz, 0.62, 'spring', seg=8)
lean_xf(ms)
# wkręt okładziny, zatrzask magazynka
sc_ = revolve('sc', [(-15.6, 1.0), (-15.6, 4.6), (-13.6, 4.9), (-13.6, 2.2), (-3, 2.0), (-2.4, 1.2)], (38, 0, -70), 'bright', seg=32, bev=0.2, axis='Y', close=False)
c = prism('cut', [(32, -70.6), (44, -70.6), (44, -69.4), (32, -69.4)], -18, -14.7, 'bright', bev=0)
boolean(sc_, c)
sc_.name = 'grip_screw'
prism('mag_catch', [(8, -103), (15, -104.5), (17, -98), (14.5, -84), (11, -84), (12, -96), (8, -98.5)], -5.5, 5.5, 'blued', bev=0.5, holes=((13, -92, 1.3),))
# nabój 9 × 18
case = revolve('case', [(0, 3.0), (0, 4.9), (1.2, 4.95), (1.6, 4.35), (2.6, 4.35), (3.2, 4.95), (18.1, 4.75), (18.1, 4.45)], (0, 0, 0), 'brass', seg=40, bev=0.12, close=False)
bul = revolve('bullet', [(16, 4.4), (18, 4.6), (20, 4.55), (22.5, 4.1), (24.4, 3.0), (25.2, 1.6), (25.4, 0.4)], (0, 0, 0), 'copper', seg=40, bev=0.0, close=False)
cart = join('cartridge', case, bul)
cart.data.transform(Matrix.Translation((66, 0, -8)) @ Matrix.Rotation(-0.12, 4, 'Y'))

# --------------------------------------------------------------- narzędzia widoku (początek układu = punkt pracy, środek węzła zostaje w 0)
TOOLS = {}


def tool(name, o, at):
    """Narzędzie `o` zbudowane wokół punktu pracy `at` (mm) — w grze początek węzła leży w tym punkcie."""
    o.name = 'tool_' + name
    TOOLS['tool_' + name] = Vector(at)


import random
random.seed(83)
rod = revolve('t', [(-14, 0.8), (-13, 1.6), (-11, 2.4), (-9, 2.4), (170, 2.4), (171, 3.6), (176, 3.6), (177, 2.6)], (0, 0, 0), 'bright', seg=20, bev=0.0, close=False)
grip = revolve('t', [(177, 4.0), (180, 7.0), (196, 7.6), (222, 6.4), (244, 7.4), (250, 6.0), (251, 2.0)], (0, 0, 0), 'wood', seg=28, bev=0.0, close=False)
bm = bmesh.new()                                                 # drut szczotki: kolczasta spirala z brązu
for i in range(420):
    x = -11 + 26 * i / 420.0
    a = i * 2.399963
    r = 4.9 + random.uniform(-0.25, 0.3)
    d = Vector((random.uniform(-0.12, 0.12), math.cos(a), math.sin(a))).normalized()
    s = Vector((0.16, 0, 0))
    q = d.cross(Vector((1, 0, 0))).normalized() * 0.16
    p0, p1 = Vector((x, 0, 0)) + d * 1.4, Vector((x, 0, 0)) + d * r
    vs = [bm.verts.new(v) for v in (p0 - s, p0 + s, p1 + s, p1 - s, p0 - q, p0 + q, p1 + q, p1 - q)]
    for f in ((0, 1, 2, 3), (3, 2, 1, 0), (4, 5, 6, 7), (7, 6, 5, 4)):
        try:
            bm.faces.new([vs[j] for j in f])
        except ValueError:
            fv = [bm.verts.new(vs[j].co) for j in f]
            bm.faces.new(fv)
me = bpy.data.meshes.new('t')
bm.to_mesh(me)
bm.free()
wire = bpy.data.objects.new('t', me)
COL.objects.link(wire)
me.materials.append(mat('brass'))
paint(wire)
tool('rod', join('t', rod, grip, wire), (0, 0, 0))
# szczotka: trzonek i kępki włosia, punkt pracy na końcach włosia
h = prism('t', [(-16, 13), (-17, 16), (-14, 18), (22, 18.4), (40, 17.2), (70, 17.6), (112, 19), (118, 16.5), (112, 13.8), (70, 13.4), (40, 13.2), (22, 12.6)], -4.6, 4.6, 'handle', bev=1.1)
tufts = bmesh.new()
for ix in range(9):
    for iy in range(3):
        c = Vector((-13 + ix * 3.9, -3.0 + iy * 3.0, 0))
        for k in range(7):
            a = 2 * math.pi * k / 7 + ix
            rr = 0.0 if k == 0 else 0.95
            root = c + Vector((rr * math.cos(a) * 0.8, rr * math.sin(a) * 0.8, 13.2))
            end = c + Vector((rr * math.cos(a) * 1.35 + random.uniform(-0.5, 0.5), rr * math.sin(a) * 1.35 + random.uniform(-0.4, 0.4), random.uniform(-0.6, 0.7)))
            ring = []
            for p, w in ((root, 0.42), (end, 0.3)):
                ring.append([tufts.verts.new(p + Vector((w * math.cos(t), w * math.sin(t), 0))) for t in (0.0, 2.094, 4.189)])
            for j in range(3):
                tufts.faces.new((ring[0][j], ring[0][(j + 1) % 3], ring[1][(j + 1) % 3], ring[1][j]))
            tufts.faces.new(ring[1])
hair = obj('t', tufts, 'bristle', smooth=60)
tool('brush', join('t', h, hair), (0, 0, 0))
# flanela: złożona szmatka, punkt pracy na spodzie
bm = bmesh.new()
N_ = 26
grid = []
for i in range(N_ + 1):
    row = []
    for j in range(N_ + 1):
        u, v = i / N_ - 0.5, j / N_ - 0.5
        e = max(abs(u), abs(v)) * 2
        x = u * 46 * (1 + 0.05 * math.sin(9 * v)) + 1.2 * math.sin(5 * v + 1)
        y = v * 38 * (1 + 0.06 * math.sin(8 * u + 2))
        z = 1.6 + 2.4 * (1 - e ** 4) + 1.1 * math.sin(6 * u + 3 * v) * math.cos(7 * v - 2 * u) + 0.5 * math.sin(19 * u + 5 * v)
        row.append(bm.verts.new((x, y, max(z, 0.6))))
    grid.append(row)
for i in range(N_):
    for j in range(N_):
        bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
rag = obj('t', bm, 'cloth', smooth=80)
md = rag.modifiers.new('s', 'SOLIDIFY')
md.thickness = 1.4
bpy.ops.object.modifier_apply(modifier='s')
paint(rag)
tool('rag', rag, (0, 0, 0))
# oliwiarka z igłą: punkt pracy na końcu igły, puszka wyżej i w bok
nd = tube('t', [Vector((0, 0, 0)), Vector((3, 0, 5)), Vector((10, 0, 14)), Vector((20, 0, 26)), Vector((26, 0, 34))], 0.55, 'bright', seg=10)
noz = revolve('t', [(0, 1.0), (2, 2.2), (8, 3.0), (9, 5.6), (12, 5.8), (13, 4.4)], (0, 0, 0), 'brass', seg=26, bev=0.0, axis='Z', close=False)
can = revolve('t', [(13, 4.4), (15, 9.0), (18, 10.8), (22, 11.2), (66, 11.2), (68, 10.4), (69, 9.6)], (0, 0, 0), 'can', seg=40, bev=0.0, axis='Z', close=False)
for o_ in (noz, can):
    o_.data.transform(Matrix.Translation((26, 0, 34)) @ Matrix.Rotation(math.radians(37), 4, 'Y'))
tool('oil', join('t', nd, noz, can), (0, 0, 0))


# --------------------------------------------------------------- układ widoku (mm: x wzdłuż lufy, y w górę; środek części po rozłożeniu)
# Pełna rozbiórka: każda część osobno; krótka (field): cztery zespoły, jak przy zwykłym czyszczeniu — lufa P-83 jest wciśnięta i zakołkowana
# w szkielecie, więc bez rusznikarza zostaje w nim.
# at — miejsce, yaw — obrót wokół pionu [°], label — nazwa (EN, tłumaczenie w ui.csv), tag — podpis względem środka części, order — kolejność
# rozbiórki, rub — gdzie krąży szmatka (środek i zasięg względem środka części), with — część, z którą jedzie przy krótkiej rozbiórce;
# field — miejsce przy krótkiej rozbiórce; opt — lufa / część z montażu.


def P(at, label, tag, order, yaw=0, **kw):
    return dict(at=list(at), yaw=yaw, label=label, tag=list(tag), order=order, **kw)


LAYOUT = {
    "key": "p64",
    "origin": [38.0, 167.0],                                     # początek układu broni gry w mm układu pracy: x + 38, y − 167
    "bore": [90.0, 191.0, 208.6],                                # komora, wylot, wylot długiej lufy (oś y = 0) — nagar i wycior
    # prostokąty kadru [x0, y0, x1, y1] z miejscem na podpisy; u dołu zapas na pasek faz
    "view": [-168.0, -204.0, 386.0, 112.0], "field_view": [-40.0, -196.0, 330.0, 96.0], "swap_view": [-72.0, -190.0, 372.0, 118.0],
    "work": [["rod", "barrel"], ["brush", "slide"], ["rag", "frame"], ["rag", "mag_tube"], ["brush", "recoil_spring"]],
    "oil": ["slide", "barrel", "hammer"],
    "field_work": [["rod", "barrel"], ["brush", "slide"], ["rag", "frame"]],
    "field_oil": ["slide", "recoil_spring"],
    # wymiana lufy: korpus w dół i w lewo, zamek z drobnicą w górę, sprężyna w bok, stara lufa pod nową
    "swap": {"frame": [-56.0, -24.0], "slide": [-56.0, 58.0], "recoil_spring": [318.0, 2.0], "new": [186.0, 2.0], "old": [196.0, -72.0]},
    # części z montażu z własnym modelem w grze (gunpart_<id>.glb): miejsce środka, podpis, kolejność; replaces — bryła, którą zastępują,
    # with — część, z którą jadą, swap — miejsce przy wymianie lufy, away — odjeżdża poza kadr, zanim zacznie się rozbiórka
    "extra": {
        "p64_ext": P((346.0, -138.0), "MAG EXTENSION", (0, -27), 2, replaces="mag_plate", **{"with": "mag_tube"}),
        "p64_supp": P((306.0, 92.0), "SUPPRESSOR", (0, -21), 5, soot=1.0, field=[262.0, 62.0], ftag=[0, -21], swap=[288.0, 64.0]),
        "p64_stock": P((-420.0, -150.0), "HOLSTER STOCK", (0, 0), 0, away=True),
    },
    "parts": {
        "slide": P((104.7, 58.0), "SLIDE", (0, -25), 6, soot=1.0, field=[104.7, 62.0], ftag=[0, -26]),
        "sight_front": P((180.0, 88.0), "FRONT SIGHT", (0, 9), 7, 25, **{"with": "slide"}),
        "sight_rear": P((36.0, 88.0), "REAR SIGHT", (0, 10), 7, 25, **{"with": "slide"}),
        "firing_pin": P((-26.0, 60.0), "FIRING PIN", (0, -9), 11, soot=0.7, **{"with": "slide"}),
        "firing_spring": P((-86.0, 60.0), "FIRING PIN SPRING", (0, -9), 12, **{"with": "slide"}),
        "extractor": P((224.0, 58.0), "EXTRACTOR", (0, -9), 13, soot=0.7, **{"with": "slide"}),
        "extractor_spring": P((286.0, 58.0), "EXTRACTOR SPRING", (0, -9), 14, 80, **{"with": "slide"}),
        "barrel": P((190.0, 7.0), "BARREL", (26, -14), 9, soot=1.0, wear="barrel", **{"with": "frame"}),
        "barrel_match": P((190.0, 7.0), "MATCH BARREL", (26, -14), 9, soot=1.0, wear="barrel", opt="p64_match", **{"with": "frame"}),
        "barrel_long": P((198.0, 7.0), "LONG BARREL", (26, -14), 9, soot=1.0, wear="barrel", opt="p64_long", **{"with": "frame"}),
        "recoil_spring": P((293.0, 12.3), "RECOIL SPRING", (0, -15), 8, soot=0.6, wear="springs", field=[246.0, 14.0], ftag=[0, -16]),
        "cartridge": P((356.0, 12.3), "9 × 18", (0, -12), 5, field=[306.0, 14.0], ftag=[0, -12]),
        "ejector": P((14.0, 9.0), "EJECTOR", (0, -11), 15, **{"with": "frame"}),
        "sear": P((50.0, 8.0), "SEAR", (0, -13), 17, **{"with": "frame"}),
        "sear_pin": P((74.0, 6.0), "SEAR PIN", (0, 9), 16, 70, **{"with": "frame"}),
        "sear_spring": P((98.0, 8.0), "SEAR SPRING", (0, -13), 18, **{"with": "frame"}),
        "slide_stop": P((-38.0, 9.0), "SLIDE STOP", (0, -11), 16, **{"with": "frame"}),
        "frame": P((79.7, -64.0), "FRAME", (56, -34), 0, soot=0.8, rub=[-38.0, -14.0, 14.0, 22.0], field=[79.7, -70.0], ftag=[58, -34]),
        "hammer": P((-38.0, -30.0), "HAMMER", (0, -20), 20, soot=0.5, **{"with": "frame"}),
        "hammer_pin": P((-72.0, -30.0), "HAMMER PIN", (0, -9), 19, 70, **{"with": "frame"}),
        "safety": P((-112.0, -30.0), "SAFETY", (0, -13), 17, **{"with": "frame"}),
        "hammer_strut": P((-44.0, -104.0), "HAMMER STRUT", (0, -42), 21, **{"with": "frame"}),
        "mainspring": P((-84.0, -104.0), "MAINSPRING", (0, -34), 22, **{"with": "frame"}),
        "mag_catch": P((-124.0, -98.0), "MAG CATCH", (0, -17), 27, **{"with": "frame"}),
        "grip_screw": P((-12.0, -78.0), "GRIP SCREW", (0, -12), 26, 55, **{"with": "frame"}),
        "trigger": P((196.0, -40.0), "TRIGGER", (0, -17), 24, **{"with": "frame"}),
        "trigger_pin": P((229.0, -36.0), "TRIGGER PIN", (0, -9), 23, 70, **{"with": "frame"}),
        "trigger_spring": P((283.0, -36.0), "TRIGGER SPRING", (0, -13), 25, 25, **{"with": "frame"}),
        "trigger_bar": P((345.0, -34.0), "TRIGGER BAR", (0, -12), 25, **{"with": "frame"}),
        "mag_tube": P((222.0, -112.0), "MAGAZINE BODY", (-10, -58), 1, soot=0.6, field=[290.0, -76.0], ftag=[4, 56], flabel="MAGAZINE"),
        "mag_spring": P((284.0, -112.0), "MAGAZINE SPRING", (0, -46), 3, **{"with": "mag_tube"}),
        "mag_follower": P((344.0, -84.0), "FOLLOWER", (0, -15), 4, **{"with": "mag_tube"}),
        "mag_plate": P((346.0, -126.0), "FLOOR PLATE", (0, -12), 2, **{"with": "mag_tube"}),
    },
}
# --------------------------------------------------------------- UV dla brył z kodu, środek węzła w środku części, układ gry
GAME = Matrix.Scale(0.001, 4) @ Matrix.Translation(-OFF)
PARTS = {}
tot = 0
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    if 'wear' not in o.data.color_attributes:
        paint(o)
    o.data.color_attributes.active_color = o.data.color_attributes['wear']          # po złączeniu brył aktywny atrybut się gubi
    while len(o.data.uv_layers):                                  # UV potrzebne tylko bryłom zewnętrznym (tekstury 4K); reszta ma szum w układzie części
        if o.data.materials[0].name == 'ext' or any(m.name == 'ext' for m in o.data.materials):
            break
        o.data.uv_layers.remove(o.data.uv_layers[0])
    if o.name in TOOLS:
        c = TOOLS[o.name]
        o.data.transform(Matrix.Scale(0.001, 4) @ Matrix.Translation(-c))
        o.matrix_world = Matrix.Identity(4)
    else:
        v = [x.co for x in o.data.vertices]
        c = Vector([(min(p[i] for p in v) + max(p[i] for p in v)) / 2 for i in range(3)])
        s = [max(p[i] for p in v) - min(p[i] for p in v) for i in range(3)]
        o.data.transform(Matrix.Scale(0.001, 4) @ Matrix.Translation(-c))
        o.matrix_world = Matrix.Translation(GAME @ c)
        PARTS[o.name] = {'mid': [round(c.x, 2), round(c.z, 2), round(-c.y, 2)], 'size': [round(s[0], 2), round(s[2], 2), round(s[1], 2)]}
    o.data.calc_loop_triangles()
    t = len(o.data.loop_triangles)
    tot += t
    print('PART %-18s %6d tr  %s' % (o.name, t, PARTS.get(o.name, 'narzędzie')))
os.makedirs(DST, exist_ok=True)
glb = os.path.join(DST, 'gunstrip_%s.glb' % KEY)
bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', export_image_format='NONE', export_yup=True, export_vertex_color='ACTIVE',
                          export_all_vertex_colors=False, export_tangents=False)
data = dict(LAYOUT)
for n, d in data['parts'].items():
    assert n in PARTS, n
    d.update(PARTS[n])
assert not [n for n in PARTS if n not in data['parts']], [n for n in PARTS if n not in data['parts']]
with open(os.path.join(DST, 'gunstrip_%s.json' % KEY), 'w', encoding='utf-8', newline='\n') as f:
    f.write('{\n')
    for k in [k for k in data if k != 'parts']:
        f.write(' %s: %s,\n' % (json.dumps(k), json.dumps(data[k])))
    f.write(' "parts": {\n')
    f.write(',\n'.join('  %s: %s' % (json.dumps(n), json.dumps(d)) for n, d in data['parts'].items()))
    f.write('\n }\n}\n')
print('SUMA', len(PARTS), 'czesci', tot, 'trojkatow', os.path.getsize(glb) // 1024, 'KB')
