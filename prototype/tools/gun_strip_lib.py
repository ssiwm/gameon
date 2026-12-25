"""Wspólne narzędzia generatora broni w częściach (gun_strip.py, STRIP_VIEW_PLAN.md): cięcie modelu gry na bryły zewnętrzne, bryły z kodu
(toczone, płaskie, druty, sprężyny), narzędzia widoku i zapis `gunstrip_<klucz>.glb` + `.json`. Broń ma własny plik `gun_strip_<klucz>.py`
z cięciami, wnętrzem, przesunięciem OFF i układem LAYOUT.

Układ pracy: milimetry jak GUNS w gun_meshy.py — x wzdłuż lufy (wylot +), y w lewo, z w górę, oś lufy z = 0."""
import json
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

PROTO = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
ART = os.path.join(PROTO, "art", "char3d")
DST = os.path.join(ART, "strip")
bpy.ops.wm.read_factory_settings(use_empty=True)
COL = bpy.context.scene.collection
MAT = {}
TOOLS = {}


def mat(name):
    if name not in MAT:
        MAT[name] = bpy.data.materials.new(name)
    return MAT[name]


def load(path, off, ext='ext'):
    """Model gry w układzie pracy: podzespół → siatka (`body` — korpus). Materiał `ext` widok zamienia na tekstury tej broni,
    `ext_<id>` — części z montażu `gunpart_<id>.glb`."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    out = {}
    for o in [o for o in new if o.type == 'MESH']:
        mw = o.matrix_world.copy()
        o.parent = None
        o.data.transform(Matrix.Translation(off) @ Matrix.Scale(1000, 4) @ mw)
        o.matrix_world = Matrix.Identity(4)
        out[o.name.split('__')[1] if '__' in o.name else 'body'] = o
        bm = bmesh.new()                                        # glTF dzieli wierzchołki na szwach UV — sklejone, inaczej każdy szew to „otwór”
        bm.from_mesh(o.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.005)
        bm.to_mesh(o.data)
        bm.free()
        if 'custom_normal' in o.data.attributes:
            o.data.attributes.remove(o.data.attributes['custom_normal'])
    for o in [o for o in new if o.type != 'MESH']:
        bpy.data.objects.remove(o)
    for o in out.values():                                      # tekstury zostają w modelu 4K — tu sama geometria
        for i in range(len(o.data.materials)):
            o.data.materials[i] = mat(ext)
    return out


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



def split(ob, name, box, fill='blued', planes=(), inner=None):
    """Wycina z `ob` ściany w bryle (x0,x1,y0,y1,z0,z1; |y| gdy y0 >= 0) albo spełniające test `box(środek)` do osobnej siatki i zatyka otwory
    po obu stronach materiałem `fill` (`inner` — inny materiał po stronie `ob`; "" — bez zatykania). `planes` — cięcia przed podziałem."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for co, no in planes:
        g = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=g, plane_co=co, plane_no=no, dist=1e-4)
    hit = box
    if not callable(box):
        x0, x1, y0, y1, z0, z1 = box

        def hit(c):
            y = abs(c.y) if y0 >= 0 else c.y
            return x0 <= c.x <= x1 and y0 <= y <= y1 and z0 <= c.z <= z1
    sel = [f for f in bm.faces if hit(f.calc_center_median())]
    me2 = ob.data.copy()
    bm2 = bm.copy()
    bmesh.ops.delete(bm2, geom=[f for f in bm2.faces if not hit(f.calc_center_median())], context='FACES')
    bmesh.ops.delete(bm, geom=sel, context='FACES')
    for b, me, fl in ((bm, ob.data, fill if inner is None else inner), (bm2, me2, fill)):
        if fl == '':
            continue
        if fl not in me.materials:
            me.materials.append(mat(fl))
        i = list(me.materials).index(MAT[fl])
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


def weld(o, caps=(), dist=0.03):
    """Skleja szwy po cięciach z gun_meshy.py: usuwa zatyczki leżące w płaszczyznach `caps` [(oś 0–2, wartość), …] i łączy wierzchołki."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bad = [f for f in bm.faces if any(all(abs(v.co[ax] - at) < 0.03 for v in f.verts) for ax, at in caps)]
    bmesh.ops.delete(bm, geom=bad, context='FACES')
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bm.to_mesh(o.data)
    bm.free()
    return o


def islands(bm):
    """Rozłączne kawałki siatki: [(ściany, pole, bbox dół, bbox góra)], największy pierwszy; szwy UV i cieniowania nie dzielą."""
    ids, up = {}, []
    for v in bm.verts:
        ids[v] = len(up)
        up.append(len(up))

    def root(i):
        while up[i] != i:
            up[i] = up[up[i]]
            i = up[i]
        return i
    at = {}
    for v in bm.verts:
        k = tuple(round(c, 2) for c in v.co)
        if k in at:
            up[root(ids[v])] = root(at[k])
        else:
            at[k] = ids[v]
    for f in bm.faces:
        for v in f.verts[1:]:
            up[root(ids[v])] = root(ids[f.verts[0]])
    out = {}
    for f in bm.faces:
        out.setdefault(root(ids[f.verts[0]]), []).append(f)
    res = []
    for fs in out.values():
        co = [v.co for f in fs for v in f.verts]
        res.append((fs, sum(f.calc_area() for f in fs), Vector([min(c[i] for c in co) for i in range(3)]), Vector([max(c[i] for c in co) for i in range(3)])))
    return sorted(res, key=lambda r: -r[1])


def shed(o, test, back=None):
    """Zdejmuje z `o` luźne kawałki, dla których `test(pole, bbox dół, bbox góra)` jest prawdą: do `back` albo na śmietnik."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    fs = [f for g, a, lo, hi in islands(bm) if test(a, lo, hi) for f in g]
    if not fs:
        bm.free()
        return
    keep = set(fs)
    if back:
        b2 = bmesh.new()
        b2.from_mesh(o.data)
        b2.faces.ensure_lookup_table()
        idx = {f.index for f in keep}
        bmesh.ops.delete(b2, geom=[f for f in b2.faces if f.index not in idx], context='FACES')
        me = o.data.copy()
        b2.to_mesh(me)
        x = bpy.data.objects.new('shed', me)
        COL.objects.link(x)
        join(back.name, back, x)
    bmesh.ops.delete(bm, geom=fs, context='FACES')
    bm.to_mesh(o.data)
    bm.free()


def smooth(o, angle=42.0):
    """Gładkie cieniowanie z ostrymi krawędziami od `angle` stopni."""
    bpy.context.view_layer.objects.active = o
    for x in bpy.data.objects:
        x.select_set(x == o)
    bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
    for md in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)
    return o


def solidify(o, t, m):
    """Blacha grubości `t` do środka; wnętrze i brzegi z materiału `m`."""
    me = o.data
    if m not in me.materials:
        me.materials.append(mat(m))
    bpy.context.view_layer.objects.active = o
    md = o.modifiers.new('s', 'SOLIDIFY')
    md.thickness = t
    md.offset = -1.0
    md.use_even_offset = False
    md.material_offset = list(me.materials).index(MAT[m])
    md.material_offset_rim = md.material_offset
    bpy.ops.object.modifier_apply(modifier='s')
    return o


def copy(o):
    c = o.copy()
    c.data = o.data.copy()
    COL.objects.link(c)
    return c


def drop(o):
    bpy.data.objects.remove(o)


def move(d, *obs):
    """Przesuwa siatki o wektor `d` (mm)."""
    for o in obs:
        o.data.transform(Matrix.Translation(d))
    return obs[0]


def poly(pts, axes=(0, 2)):
    """Test punktu w wieloboku [(x, z), …] — do `split`."""
    def hit(c):
        x, z = c[axes[0]], c[axes[1]]
        ins = False
        for i in range(len(pts)):
            (x0, z0), (x1, z1) = pts[i - 1], pts[i]
            if (z0 > z) != (z1 > z) and x < (x1 - x0) * (z - z0) / (z1 - z0) + x0:
                ins = not ins
        return ins
    return hit


# --------------------------------------------------------------- bryły z kodu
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


def pins(name, x, z, r, half, m='bright'):
    return revolve(name, [(-half, r * 0.7), (-half, r), (half, r), (half, r * 0.7)], (x, 0, z), m, seg=22, bev=0.2, axis='Y', close=False)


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


def ribbon(name, path, w, th, m):
    """Taśma sprężyny spiralnej: `path` — [(y, z), …] wokół osi X, szerokość `w` wzdłuż osi, grubość `th`."""
    bm = bmesh.new()
    rings = []
    for i, (y, z) in enumerate(path):
        r = math.hypot(y, z)
        ny, nz = y / r * th / 2, z / r * th / 2
        rings.append([bm.verts.new(p) for p in ((-w / 2, y - ny, z - nz), (w / 2, y - ny, z - nz), (w / 2, y + ny, z + nz), (-w / 2, y + ny, z + nz))])
    for a, b_ in zip(rings, rings[1:]):
        for k in range(4):
            bm.faces.new((a[k], a[(k + 1) % 4], b_[(k + 1) % 4], b_[k]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    return obj(name, bm, m, smooth=60)


def join(name, *obs):
    for x in bpy.data.objects:
        x.select_set(x in obs)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    obs[0].name = name
    return obs[0]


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


# --------------------------------------------------------------- narzędzia widoku (początek układu = punkt pracy, środek węzła zostaje w 0)
def tool(name, o, at):
    """Narzędzie `o` zbudowane wokół punktu pracy `at` (mm) — w grze początek węzła leży w tym punkcie."""
    o.name = 'tool_' + name
    TOOLS['tool_' + name] = Vector(at)


def make_tools(rod_len=170, bore=1.0):
    """Narzędzia pracy: wycior (`rod_len` — długość pręta za szczotką, mm; `bore` — ile razy grubsza jest sama szczotka), szczotka, flanela, oliwiarka."""
    random.seed(83)
    rod = revolve('t', [(-14, 0.8), (-13, 1.6), (-11, 2.4), (-9, 2.4), (rod_len, 2.4), (rod_len + 1, 3.6), (rod_len + 6, 3.6), (rod_len + 7, 2.6)], (0, 0, 0), 'bright', seg=20, bev=0.0, close=False)
    grip = revolve('t', [(rod_len + a, r_) for a, r_ in ((7, 4.0), (10, 7.0), (26, 7.6), (52, 6.4), (74, 7.4), (80, 6.0), (81, 2.0))], (0, 0, 0), 'wood', seg=28, bev=0.0, close=False)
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
    if bore != 1.0:
        wire.data.transform(Matrix.Diagonal((1.5, bore, bore, 1)))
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
    make_oiler()


def make_oiler():
    """Oliwiarka z igłą: punkt pracy na końcu igły, puszka wyżej i w bok."""
    nd = tube('t', [Vector((0, 0, 0)), Vector((3, 0, 5)), Vector((10, 0, 14)), Vector((20, 0, 26)), Vector((26, 0, 34))], 0.55, 'bright', seg=10)
    noz = revolve('t', [(0, 1.0), (2, 2.2), (8, 3.0), (9, 5.6), (12, 5.8), (13, 4.4)], (0, 0, 0), 'brass', seg=26, bev=0.0, axis='Z', close=False)
    can = revolve('t', [(13, 4.4), (15, 9.0), (18, 10.8), (22, 11.2), (66, 11.2), (68, 10.4), (69, 9.6)], (0, 0, 0), 'can', seg=40, bev=0.0, axis='Z', close=False)
    for o_ in (noz, can):
        o_.data.transform(Matrix.Translation((26, 0, 34)) @ Matrix.Rotation(math.radians(37), 4, 'Y'))
    tool('oil', join('t', nd, noz, can), (0, 0, 0))


# --------------------------------------------------------------- zapis
def tools_grinder():
    """Narzędzia broni białej: tarcza szlifierki, osełka i pilnik; punkt pracy na obwodzie tarczy. Zwraca promień tarczy [mm]."""
    RW = 62.0
    c = (0, 0, -RW)
    w = [revolve('t', [(-13, 10), (-13, RW - 1.2), (-11.8, RW), (11.8, RW), (13, RW - 1.2), (13, 10)], c, 'stone', seg=120, bev=0.0, axis='Y'),
         revolve('t', [(-13.6, 21), (-13.6, 40), (-13, 40), (-13, 21)], c, 'paper', seg=64, bev=0.0, axis='Y'),
         revolve('t', [(-19, 6), (-19, 20), (-17, 23), (-13, 24), (13, 24), (19, 20), (19, 6)], c, 'blued', seg=64, bev=0.3, axis='Y'),
         revolve('t', [(-27, 5.5), (-27, 7), (27, 7), (27, 5.5)], c, 'bright', seg=40, bev=0.2, axis='Y', close=False),
         revolve('t', [(-25, 7), (-25, 12.6), (-24, 13.4), (-20, 13.4), (-19, 13.4), (-19, 7)], c, 'steel', seg=6, bev=0.3, axis='Y')]
    for a in (20, 140, 260):                                         # nadruk etykiety: po nim widać obrót
        q = prism('t', [(-9, 25), (9, 25), (13, 36), (-13, 36)], -14.0, -13.55, 'hull', bev=0.0)
        q.data.transform(Matrix.Translation(c) @ Matrix.Rotation(math.radians(a), 4, 'Y'))
        w.append(q)
    # „disc”, nie „wheel”: import Godota zamienia węzeł z końcówką „_wheel” na koło pojazdu
    tool('disc', join('t', *w), (0, 0, 0))
    st = [prism('t', [(-75, -25), (75, -25), (75, 5), (-75, 5)], -19.0, -11.2, 'stone', bev=0.9), prism('t', [(-75, -25), (75, -25), (75, 5), (-75, 5)], -11.2, -3.4, 'hone', bev=0.9)]
    tool('stone', join('t', *st), (0, 0, 0))
    f = [prism('t', [(-128, -13), (-122, -17), (70, -19), (74, -17), (74, 3), (70, 5), (-122, 3), (-128, -1)], -8.6, -3.6, 'steel', bev=0.4),
         prism('t', [(72, -14), (100, -9.5), (100, -4.5), (72, 0)], -7.6, -4.6, 'steel', bev=0.3),
         revolve('t', [(86, 5), (88, 8.5), (94, 9.5), (112, 8.6), (140, 11.6), (166, 11.8), (178, 8.6), (182, 3)], (0, -6.1, -7), 'handle', seg=32, bev=0.0, close=False),
         revolve('t', [(84, 7.2), (84, 9.9), (95, 9.9), (95, 7.2)], (0, -6.1, -7), 'brass', seg=32, bev=0.2)]
    for i in range(58):                                              # nacięcia pilnika
        x = -116 + i * 3.2
        f.append(prism('t', [(x, -16.4), (x + 1.1, -16.4), (x + 7.1, 2.2), (x + 6.0, 2.2)], -8.95, -8.4, 'bright', bev=0.0))
    tool('file', join('t', *f), (0, 0, 0))
    return RW


def P(at, label, tag, order, yaw=0, **kw):
    """Wpis układu: at — środek części po rozłożeniu, label — nazwa (EN), tag — podpis względem środka, order — kolejność rozbiórki."""
    return dict(at=list(at), yaw=yaw, label=label, tag=list(tag), order=order, **kw)


def no_uv(o):
    """Pole [mm²] ścian, które mają teksturę modelu gry, ale zerowe UV — nowa ściana po cięciu dostała zły materiał."""
    me = o.data
    ext = {i for i, m in enumerate(me.materials) if m and (m.name == 'ext' or m.name.startswith('ext_'))}
    if not ext:
        return 0.0
    uv = me.uv_layers[0].data if len(me.uv_layers) else None
    out = 0.0
    for p in me.polygons:
        if p.material_index in ext and p.area > 1.0:
            q = [uv[i].uv for i in p.loop_indices] if uv else []
            if not q or max((a - q[0]).length for a in q) < 1e-6:
                out += p.area
    return out


def export(key, layout, off):
    """UV tylko dla brył zewnętrznych, środek węzła w środku części, układ gry; GLB bez tekstur i JSON z układem."""
    game = Matrix.Scale(0.001, 4) @ Matrix.Translation(-off)
    parts = {}
    tot = 0
    for o in [o for o in bpy.data.objects if o.type == 'MESH']:
        lost = no_uv(o)
        assert lost < 25, ('ściany z teksturą modelu bez UV (czarne plamy w grze)', o.name, round(lost))
        if 'wear' not in o.data.color_attributes:
            paint(o)
        o.data.color_attributes.active_color = o.data.color_attributes['wear']          # po złączeniu brył aktywny atrybut się gubi
        while len(o.data.uv_layers):                                  # UV potrzebne tylko bryłom zewnętrznym (tekstury 4K); reszta ma szum w układzie części
            if any(m.name == 'ext' or m.name.startswith('ext_') for m in o.data.materials):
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
            o.matrix_world = Matrix.Translation(game @ c)
            parts[o.name] = {'mid': [round(c.x, 2), round(c.z, 2), round(-c.y, 2)], 'size': [round(s[0], 2), round(s[2], 2), round(s[1], 2)]}
        o.data.calc_loop_triangles()
        t = len(o.data.loop_triangles)
        tot += t
        print('PART %-18s %6d tr  %s' % (o.name, t, parts.get(o.name, 'narzędzie')))
    os.makedirs(DST, exist_ok=True)
    glb = os.path.join(DST, 'gunstrip_%s.glb' % key)
    bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', export_image_format='NONE', export_yup=True, export_vertex_color='ACTIVE',
                              export_all_vertex_colors=False, export_tangents=False)
    data = dict(layout)
    for n, d in data['parts'].items():
        assert n in parts, n
        d.update(parts[n])
    assert not [n for n in parts if n not in data['parts']], [n for n in parts if n not in data['parts']]
    with open(os.path.join(DST, 'gunstrip_%s.json' % key), 'w', encoding='utf-8', newline='\n') as f:
        f.write('{\n')
        for k in [k for k in data if k != 'parts']:
            f.write(' %s: %s,\n' % (json.dumps(k), json.dumps(data[k])))
        f.write(' "parts": {\n')
        f.write(',\n'.join('  %s: %s' % (json.dumps(n), json.dumps(d)) for n, d in data['parts'].items()))
        f.write('\n }\n}\n')
    print('SUMA', len(parts), 'czesci', tot, 'trojkatow', os.path.getsize(glb) // 1024, 'KB')
