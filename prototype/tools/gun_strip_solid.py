"""Działania na bryłach dla generatora broni w częściach (gun_strip.py): model gry będący jedną zamkniętą powłoką dzieli się na części, wyjmując
z niego to, co leży w bryle tnącej (`take`), i drążąc otwory (`carve`). Do tego bryły tnące i kształty z kodu: walce, przekroje, gwinty."""
from mathutils.bvhtree import BVHTree  # noqa: F401  (biorą go stąd generatory)

from gun_strip_lib import *


def volume(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    v = bm.calc_volume(signed=True)
    bm.free()
    return v


def solid(o, c, op, keep=False):
    """Działanie `op` z bryłą `c`; nowe ściany dostają materiał bryły tnącej. Nieudane (zła objętość) powtarza innym sposobem liczenia."""
    was, cut = volume(o), volume(c)
    slots = [m.name for m in o.data.materials]
    for m in [m.name for m in c.data.materials if m.name not in slots]:
        o.data.materials.append(mat(m))
        slots.append(m)
    c2 = copy(c)
    at = [slots.index(c.data.materials[f.material_index].name) for f in c.data.polygons]      # wspólna lista materiałów: numer ściany znaczy to samo w obu bryłach
    c2.data.materials.clear()                                    # zeruje numery ścian — dlatego numery dopiero po niej
    for m in slots:
        c2.data.materials.append(mat(m))
    c2.data.polygons.foreach_set('material_index', at)
    src = o.data.copy()
    for how in ({'solver': 'MANIFOLD'}, {'solver': 'EXACT'}, {'solver': 'EXACT', 'use_self': True}):
        for x in bpy.data.objects:
            x.select_set(x == o)
        bpy.context.view_layer.objects.active = o
        md = o.modifiers.new('c', 'BOOLEAN')
        md.object = c2
        md.operation = op
        for k, v in how.items():
            setattr(md, k, v)
        bpy.ops.object.modifier_apply(modifier='c')
        now = volume(o)
        gone = {'INTERSECT': now, 'UNION': now - was}.get(op, was - now)
        if -30 < gone < min(cut, was) + 30 and not (op == 'INTERSECT' and not o.data.polygons):
            break
        o.data = src.copy()
    else:
        raise RuntimeError('działanie na bryłach: %s %s' % (o.name, op))
    bm = bmesh.new()                                             # ściany z otworami w środku psują kolejne działania i cieniowanie
    bm.from_mesh(o.data)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(o.data)
    bm.free()
    drop(c2)
    if not keep:
        drop(c)
    return o


def close(o):
    """Zatyka dziury powłoki (po cięciach gun_meshy.py): działania na bryłach potrzebują zamkniętego wnętrza."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for f in {f for e in bm.edges if len(e.link_faces) > 2 for f in e.link_faces if f.calc_area() < 0.05}:
        bm.faces.remove(f)
    bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    for step in range(4):                                        # brzegi stykające się w jednym punkcie: drobne ściągnięte do punktu, większe zamknięte wachlarzem ścian
        rest = {e for e in bm.edges if e.is_boundary}
        while rest:
            part, todo = set(), [rest.pop()]
            while todo:
                e = todo.pop()
                part.add(e)
                near = {x for v in e.verts for x in v.link_edges if x in rest}
                rest -= near
                todo += near
            vs = list({v for e in part for v in e.verts})
            mid = sum((v.co for v in vs), Vector()) / len(vs)
            if sum(e.calc_length() for e in part) < 6.0:
                bmesh.ops.pointmerge(bm, verts=vs, merge_co=mid)
                break
            c = bm.verts.new(mid)
            for e in part:
                bm.faces.new((e.verts[0], e.verts[1], c))
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bm.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(o.data)
    print('ZAMKNIETE', o.name, 'brzeg', sum(e.is_boundary for e in bm.edges), 'wielokrotne', sum(len(e.link_faces) > 2 for e in bm.edges))
    bm.free()
    return o


def flaps(o):
    """Zdejmuje luźne trójkąty wiszące na jednej krawędzi (trzecia ściana przy niej): po nich `close` nie daje zamkniętej bryły."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    while True:
        bad = [f for f in bm.faces if any(len(e.link_faces) > 2 for e in f.edges) and sum(e.is_boundary for e in f.edges) >= len(f.edges) - 1]
        if not bad:
            break
        bmesh.ops.delete(bm, geom=bad, context='FACES')
    bm.to_mesh(o.data)
    bm.free()
    return o


def unwall(o, small=4000.0):
    """Usuwa ścianki działowe w środku powłoki: podzespoły z gun_meshy.py mają postrzępione zatyczki, które po sklejeniu zostają wewnątrz.
    Płat ścian między krawędziami trzech i więcej ścian jest działowy, gdy z żadnej jego strony nie widać świata."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    tree = BVHTree.FromBMesh(bm)
    dirs = [Vector((math.cos(a) * math.sqrt(1 - h * h), math.sin(a) * math.sqrt(1 - h * h), h)) for h, a in ((-1 + (i + 0.5) / 32, i * 2.399963) for i in range(64))]
    left, gone = set(bm.faces), []
    while left:
        part, todo = [], [left.pop()]
        while todo:
            f = todo.pop()
            part.append(f)
            for e in f.edges:
                if len(e.link_faces) == 2:
                    for g in e.link_faces:
                        if g in left:
                            left.remove(g)
                            todo.append(g)
        if sum(f.calc_area() for f in part) > small or not any(len(e.link_faces) > 2 for f in part for e in f.edges):
            continue
        seen = False
        for f in sorted(part, key=lambda f: -f.calc_area())[:6]:
            c = f.calc_center_median()
            for side in (1, -1):
                seen = seen or any(d.dot(f.normal) * side > 0.05 and tree.ray_cast(c + f.normal * side * 0.02, d)[0] is None for d in dirs)
        if not seen:
            gone += part
    bmesh.ops.delete(bm, geom=gone, context='FACES')
    bm.to_mesh(o.data)
    bm.free()
    return o


def carve(o, *cutters):
    for c in cutters:
        solid(o, c, 'DIFFERENCE')
    return o


def take(o, name, c, inner=None):
    """Wyjmuje z `o` część zawartą w bryle `c`; `inner` — materiał ściany, która zostaje w `o` (domyślnie jak w `c`)."""
    was = volume(o)
    out = copy(o)
    out.name = name
    solid(out, c, 'INTERSECT', True)
    if inner:
        c.data.materials[0] = mat(inner)
    solid(o, c, 'DIFFERENCE')
    a, b = volume(out), volume(o)
    assert a >= 0 and b > 0 and abs(a + b - was) < 0.01 * was + 60, (name, was, a, b)      # nieudane działanie zostawia w części całą bryłę tnącą
    return out


def cyl(r, x0, x1, z=0.0, y=0.0, m='bore', seg=48, r1=None):
    """Walec wzdłuż lufy (`r1` — promień na końcu `x1`)."""
    return revolve('cut', [(x0, r), (x1, r if r1 is None else r1)], (0, y, z), m, seg=seg, bev=0, close=False)


def cross(r, x, z, half, m='bright', seg=26):
    """Walec w poprzek broni."""
    return revolve('cut', [(-half, r), (half, r)], (x, 0, z), m, seg=seg, bev=0, axis='Y', close=False)


def block(x0, x1, y0, y1, z0, z1, m='bore'):
    return prism('cut', [(x0, z0), (x0, z1), (x1, z1), (x1, z0)], y0, y1, m, bev=0)


def plate(name, pts, x0, x1, m, bev=0.4):
    """Bryła o przekroju poprzecznym [(y, z), …], wyciągnięta wzdłuż lufy od `x0` do `x1`."""
    o = prism(name, [(-y, z) for y, z in pts], x0, x1, m, bev=bev)
    o.data.transform(Matrix.Rotation(math.radians(-90), 4, 'Z'))
    return o


def finish(o, bev=0.4):
    """Fazowanie po cięciach — tak samo jak w `prism`."""
    bpy.context.view_layer.objects.active = o
    for x in bpy.data.objects:
        x.select_set(x == o)
    bevel(o, bev)
    return smooth(o, 30)


def loft(name, sections, m):
    """Bryła przez przekroje poprzeczne [(x, [(y, z), …]), …] o tej samej liczbie punktów."""
    bm = bmesh.new()
    rings = [[bm.verts.new((x, y, z)) for y, z in pts] for x, pts in sections]
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[-1])
    o = obj(name, bm, m)
    bm = bmesh.new()                                             # `recalc_face_normals` myli się przy wklęsłym obrysie, a działania na bryłach wymagają ścian na zewnątrz
    bm.from_mesh(o.data)
    if bm.calc_volume(signed=True) < 0:
        o.data.flip_normals()
    bm.free()
    return o


def around(x, r, z=0.0, n=48, wave=None):
    """Okrąg jako przekrój do `loft`; `wave(i)` — dodatek do promienia punktu `i`."""
    return x, [((r + (wave(i) if wave else 0.0)) * math.cos(2 * math.pi * i / n), z + (r + (wave(i) if wave else 0.0)) * math.sin(2 * math.pi * i / n)) for i in range(n)]


def tube_x(name, outer, inner, m, z=0.0, seg=60, bev=0.3):
    """Rura: profil zewnętrzny [(x, r), …] i wewnętrzny (oba od tyłu do przodu)."""
    return revolve(name, outer + inner[::-1], (0, 0, z), m, seg=seg, bev=bev)


def thread(x0, x1, r, step=1.6, deep=0.9):
    n = int((x1 - x0) / step * 2)
    return [(x0 + (x1 - x0) * i / n, r - (deep if i % 2 else 0.0)) for i in range(n + 1)]
