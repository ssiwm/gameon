"""WRATH-4 (granatnik rewolwerowy 40 mm na wzór Milkor MGL) w częściach (gun_strip.py): cięcia modelu `gun_gniew4.glb`, części z montażu i mechanizm z kodu.

Układ pracy jak GUNS["gniew4"] w gun_meshy.py: x = 0 przy stopce kolby, oś lufy z = 0; prawy bok broni to y < 0. Model gry jest jedną zamkniętą
powłoką, więc części powstają działaniami na bryłach: `take` wyjmuje z modelu część zawartą w bryle tnącej, `carve` drąży otwory i komory."""
from mathutils.bvhtree import BVHTree

from gun_strip_lib import *

OFF = Vector((262, 0, -140))
MUZ = 770.0                                                      # wylot, przy którym gra stawia błysk
DZ = -20.8                                                       # oś bębna
PITCH, CH = 34.4, 16.4                                           # komory: odległość osi od osi bębna, promień
TOP = DZ + PITCH                                                 # oś górnej komory i iglicy
SZ = 108.6                                                       # oś kolimatora
BORE = 17.2


# --------------------------------------------------------------- działania na bryłach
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
        gone = now if op == 'INTERSECT' else was - now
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


def rifled(x0, x1, m='steel'):
    """Przewód lufy 40 mm: sześć bruzd skręconych w prawo."""
    n, out = 72, []
    for k in range(13):
        x = x0 + (x1 - x0) * k / 12
        _, pts = around(x, BORE, 0.0, n, lambda i: 0.9 if i % 12 < 6 else 0.0)
        a = math.radians(-50.0 * k / 12)
        out.append((x, [(y * math.cos(a) - z * math.sin(a), y * math.sin(a) + z * math.cos(a)) for y, z in pts]))
    return loft('cut', out, m)


def rad(c, z=0.0):
    return math.hypot(c.y, c.z - z)


# --------------------------------------------------------------- cięcia modelu gry
base = load(os.path.join(ART, "fp", "gun_gniew4.glb"), OFF)
body, barrel, foregrip = base['body'], base['tube'], base['foregrip']
drop(base['trigger'])                                            # spust jest z kodu
shed(body, lambda a, lo, hi: hi.x - lo.x < 14 and hi.z < -80 and lo.x > 325 and hi.x < 345)     # skrawek spustu w kabłąku
body.name = 'frame'
barrel.name = 'barrel'
foregrip.name = 'foregrip'
shed(barrel, lambda a, lo, hi: a < 900 and hi.x < 560)           # skrawki pierścienia, które zostały przy lufie
for o in (body, barrel, foregrip):
    close(o)

drum = take(body, 'drum', block(381.2, 490.0, -70, 70, -79.4, 36.6), 'blued')
stock = take(body, 'stock', prism('cut', [(-10, -130), (-10, 60), (252.4, 60), (296.4, 60), (296.4, -8), (245.6, -8), (245.6, -43.0), (214, -48), (200, -130)], -40, 40, 'bore', bev=0))


def scope_cut(r):
    """Obrys kolimatora: dół to łuk o promieniu `r`, wyżej wszystko z pokrętłami."""
    e = math.sqrt(r * r - (SZ - 95.9) ** 2)
    return [(-46, 95.9), (-e, 95.9)] + [(r * math.cos(math.radians(a)), SZ + r * math.sin(math.radians(a))) for a in range(215, 330, 5)] + [(e, 95.9), (46, 95.9), (46, 170), (-46, 170)]


STEP = [(340, 25.6), (367.6, 25.6), (367.7, 23.95), (383.8, 23.95), (383.9, 25.3), (450.0, 25.3), (450.1, 24.1), (465.8, 24.1), (465.9, 25.8), (512, 25.8)]
scope = take(body, 'scope', loft('cut', [(x, scope_cut(r)) for x, r in STEP], 'paint'))
RAIL = [(-11.6, 60.4), (-11.6, 63.5), (-15.8, 66.4), (-15.8, 68.2), (-12.8, 71.3), (12.8, 71.3), (15.8, 68.2), (15.8, 66.4), (11.6, 63.5), (11.6, 60.4)]
for c in (block(470.6, 520, -30, 30, 60.4, 82), block(352, 369.2, -30, 30, 60.4, 76), plate('cut', [(y * 1.03, z + (0.3 if z > 70 else -0.8 if z < 61 else 0)) for y, z in RAIL], 352, 520, 'blued', bev=0)):
    drop(take(body, 'j', c))                                     # szyna modelu: szyna jest z kodu
mount = take(body, 'mount', block(364, 471.5, -40, 40, 64.3, 97, 'blued'))
drop(take(body, 'j', block(355, 520, -30, 30, 60.2, 97)))
strap_nut = take(body, 'strap_nut', cyl(10.8, 514.5, 540, 48.4, m='steel'))
barrel_catch = take(body, 'barrel_catch', block(518.7, 540, -12, 12, -60, -34, 'steel'))
top_strap = take(body, 'top_strap', block(379.4, 494.8, -20, 20, 36.8, 64, 'steel'))
bottom_strap = take(body, 'bottom_strap', prism('cut', [(366.6, -110), (366.6, -79.2), (377, -79.2), (495.4, -79.2 + 4), (495.4, -110)], -40, 40, 'steel', bev=0))
front_frame = take(body, 'front_frame', block(485, 545, -80, 80, -120, 80, 'steel'))
grip = take(body, 'grip', prism('cut', [(200, -200), (200, -55.6), (307.4, -55.6), (307.4, -90), (304.5, -110), (304.5, -200)], -40, 40, 'paint', bev=0))
guard = take(body, 'guard', prism('cut', [(303, -120), (303, -80), (307.0, -54.7), (350, -54.7), (357, -56.6), (362.2, -61.5), (365.0, -68), (366.2, -75), (366.6, -120)], -40, 40, 'steel', bev=0))
hammer = take(body, 'hammer', prism('cut', [(290, 24.5), (318, 21.6), (343.4, 21.6), (346.5, 27), (349.3, 34), (351.2, 42), (351.4, 70), (290, 70)], -5.5, 5.5, 'steel', bev=0))
PINS = {'pin_strap': (357.0, 31.0, 4.9), 'pin_hammer': (315.7, -23.0, 4.9), 'pin_stock': (266.0, -29.6, 4.9), 'pin_trigger': (330.8, -46.5, 2.7)}
for n_, (x, z, r) in PINS.items():
    take(body, n_, cross(r, x, z, 40), 'bore')
take(front_frame, 'strap_pin_f', cross(2.9, 505.8, -84.6, 40), 'bore')
take(bottom_strap, 'strap_pin_r', cross(3.1, 374.3, -87.6, 40), 'bore')

butt_pad = take(stock, 'butt_pad', block(-10, 21.3, -40, 40, -130, 60, 'paint'), 'paint')
cheek_rest = take(stock, 'cheek_rest', block(78.6, 213.4, -40, 40, -12, 60, 'wood'))
drop(take(stock, 'j', block(33, 300, -40, 40, -12, 60)))         # górna rura: cała z kodu
carve(cheek_rest, cyl(8.3, 60, 230, 8.2, m='wood'))
battery_cap = take(scope, 'battery_cap', block(409.4, 453, -30, 30, 133.8, 170, 'blued'))



# --------------------------------------------------------------- bęben: poszycie z dwóch wycinków modelu, rdzeń z sześcioma komorami z kodu
def ray(tree, x, a, far=62.0):
    """Promień bryły względem osi bębna pod kątem `a` (stopnie)."""
    d = Vector((0, math.cos(math.radians(a)), math.sin(math.radians(a))))
    h = tree.ray_cast(Vector((x, 0, DZ)) + d * far, -d, far)
    return far - h[3] if h[0] else 0.0


def tree_of(o):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    t = BVHTree.FromBMesh(bm)
    bm.free()
    return t


SECTOR = (7, 62)                                             # kąty dwóch żłobków modelu wokół osi bębna


def drum_skin(o):
    """Poszycie bębna. Model ma siedem żłobków w nierównych odstępach, a komór jest sześć: najładniejszy wycinek od żłobka do żłobka
    rozciągnięty do 60 stopni, na przemian z własnym odbiciem, daje obwód powtarzalny co komorę bez szwu na dnie żłobków."""
    t = tree_of(o)
    cuts = [min(range(a - 9, a + 10), key=lambda q: ray(t, 455, q)) for a in SECTOR]
    out = []
    a0, a1 = cuts
    e0, e1 = ray(t, 455, a0), ray(t, 455, a1)
    for flip in (False, True):
        for turn in range(3):
            bm = bmesh.new()
            bm.from_mesh(o.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.x > 0.85 and f.calc_center_median().x > 480 or f.normal.x < -0.85 and f.calc_center_median().x < 384.4 or rad(f.calc_center_median(), DZ) < 24], context='FACES')
            for a, side in ((a0, -1), (a1, 1)):
                n = Vector((0, -math.sin(math.radians(a)), math.cos(math.radians(a)))) * side
                bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, DZ), plane_no=n, dist=1e-4, clear_outer=True)
            mid = 90 + 120 * turn + (60 if flip else 0)
            for v in bm.verts:
                y, z = v.co.y, v.co.z - DZ
                q = (math.degrees(math.atan2(z, y)) % 360 - a0) / (a1 - a0)
                r = math.hypot(y, z)
                r *= 1 + (48.8 / e0 - 1) * ease(1 - q / 0.2) + (48.8 / e1 - 1) * ease(1 - (1 - q) / 0.2)      # równa głębokość żłobków, bez załamania na styku
                a = math.radians(mid - 30 + 60 * (1 - q if flip else q))
                v.co.y, v.co.z = r * math.cos(a), DZ + r * math.sin(a)
            if flip:
                bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
            me = o.data.copy()
            bm.to_mesh(me)
            bm.free()
            x = bpy.data.objects.new('s', me)
            COL.objects.link(x)
            out.append(x)
    drop(o)
    o = join('drum', *out)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.05)
    bm.to_mesh(o.data)
    bm.free()
    return o


def ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def chambers(o, m='steel'):
    """Sześć komór na wylot z podtoczeniem na kryzę granatu."""
    for i in range(6):
        a = math.radians(90 + 60 * i)
        y, z = PITCH * math.cos(a), DZ + PITCH * math.sin(a)
        carve(o, revolve('cut', [(379, 17.1), (384.6, 17.1), (384.7, CH), (484.4, CH), (485.2, CH + 0.6), (490, CH + 0.6)], (0, y, z), m, seg=44, bev=0, close=False))
    return carve(o, cyl(4.3, 370, 500, DZ, m='bore', seg=24), cyl(14.6, 452, 500, DZ, m='bore', seg=40), cyl(15.6, 370, 386.6, DZ, m='bore', seg=40))


drum = drum_skin(drum)
skin = tree_of(drum)
prof = {}                                                    # przekrój rdzenia: co 2 stopnie od grzbietu do dna żłobka, mediana z 12 powtórzeń (promień w szwie poszycia chybia)
for a in range(1, 30, 2):
    rs = sorted(min(ray(skin, x, 90 + 60 * k + a * d) for x in (420, 440, 460, 476, 482)) for k in range(6) for d in (-1, 1))
    prof[a] = rs[5] - 0.8
pts = []
for i in range(180):
    q = math.radians(91 + 2 * i)
    r = prof[min((1 + 2 * i) % 60, 60 - (1 + 2 * i) % 60)]
    pts.append((r * math.cos(q), DZ + r * math.sin(q)))
low = [(y * 0.955, DZ + (z - DZ) * 0.955) for y, z in pts]
core = chambers(loft('core', [(384.2, [(y * 0.93, DZ + (z - DZ) * 0.93) for y, z in pts]), (399, [(y * 0.93, DZ + (z - DZ) * 0.93) for y, z in pts]), (406, pts), (481.6, pts), (485.0, low)], 'park'))
disc = chambers(revolve('disc', [(382.4, 55.4), (384.2, 55.4)], (0, 0, DZ), 'park', seg=72, bev=0, close=False))
hub = revolve('hub', [(484, 14.7), (484, 17.0), (489.4, 17.0), (490, 16.4), (490, 14.7)], (0, 0, DZ), 'steel', seg=44, bev=0)
join('drum', drum, core, disc, hub)

# --------------------------------------------------------------- drążenie: pierścień, lufa, szkielet, kolimator
solid(top_strap, cyl(12.0, 370, 500, 49.0, m='park', seg=64), 'INTERSECT')      # bez resztek mostka szyny
carve(front_frame, cyl(32.9, 501.4, 530, m='steel', seg=64), cyl(BORE + 0.8, 480, 505, m='steel'), cyl(BORE + 0.8, 480, 505, TOP * 0.55, m='steel'), cyl(6.3, 480, 520, 48.4, m='bore', seg=28),
      cyl(3.4, 480, 505, DZ - 0.6, m='bore', seg=20), block(497.4, 511.6, -4.4, 4.4, -96, -81.2, 'bore'), cyl(3.6, 505, 530, -39.5, m='bore', seg=20))
carve(barrel, block(580, 676, -16, 16, -50, -31.7, 'paint'), rifled(495, 800))      # skrawek chwytu pod lufą
muzzle_ring = take(barrel, 'muzzle_ring', block(737.3, 790, -60, 60, -60, 90, 'blued'))
carve(muzzle_ring, cyl(31.3, 730, 754.0, m='bore', seg=56))
carve(body, cyl(8.0, 285, 312, 8.2, seg=36), cyl(7.5, 240, 287, -33.5, seg=36), block(313, 367, -8, 8, -53, 19), block(317, 345.4, -4.8, 4.8, -64, -48), block(320, 351, -5.6, 5.6, 14, 25),
      cyl(2.3, 360, 386, TOP, m='bore', seg=20), cyl(4.4, 354, 373, TOP, seg=24), cyl(4.4, 360, 386, DZ, m='bore', seg=24), cyl(8.4, 356, 386, 49.0, m='bore', seg=32), cyl(5.6, 284, 316, -13.0, seg=24),
      block(357.5, 386, -3.2, 3.2, -84, -60.5), block(364, 386, 5.4, 10.0, -9.4, 1.6))
well = revolve('cut', [(121, 12.0), (142, 12.0)], (430.6, -0.2, 0), 'bore', seg=40, bev=0, axis='Z', close=False)
carve(scope, well)
carve(battery_cap, revolve('cut', [(130, 14.0), (141, 14.0)], (430.6, -0.2, 0), 'steel', seg=40, bev=0, axis='Z', close=False))
carve(grip, prism('cut', [(262, -50), (258, -88), (283, -88), (296, -50)], -8.5, 8.5, 'bore', bev=0))
solid(foregrip, prism('cut', [(588.8, -30), (665.0, -30), (665.0, -37.2), (669, -38.6), (669, -180), (580, -180), (580, -38.2), (588.8, -36.6)], -40, 40, 'paint', bev=0), 'INTERSECT')
carve(foregrip, revolve('cut', [(-180, 5.2), (-152, 5.2), (-151.9, 3.4), (-20, 3.4)], (627, 0, 0), 'bore', seg=28, bev=0, axis='Z', close=False))
carve(cheek_rest, revolve('cut', [(-12, 1.6), (-3.4, 1.6)], (115.6, 0, 0), 'bore', seg=16, bev=0, axis='Z', close=False))
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    smooth(o)


# --------------------------------------------------------------- bryły z kodu: rama i bęben
def tube_x(name, outer, inner, m, z=0.0, seg=60, bev=0.3):
    """Rura: profil zewnętrzny [(x, r), …] i wewnętrzny (oba od tyłu do przodu)."""
    return revolve(name, outer + inner[::-1], (0, 0, z), m, seg=seg, bev=bev)


def thread(x0, x1, r, step=1.6, deep=0.9):
    n = int((x1 - x0) / step * 2)
    return [(x0 + (x1 - x0) * i / n, r - (deep if i % 2 else 0.0)) for i in range(n + 1)]


ten = tube_x('t', [(502.0, 30.8)] + thread(503.4, 519.4, 32.4) + [(521.5, 32.4)], [(502.0, 19.0), (504.0, BORE + 0.95), (521.5, BORE + 0.95)], 'park', bev=0)
join('barrel', bpy.data.objects['barrel'], ten)
nose = tube_x('n', [(735, 30.6), (738, 30.6)] + thread(739, 752, 31.0) + [(753.4, 30.0)], [(735, BORE + 0.95), (753.4, BORE + 0.95)], 'park', bev=0)
join('barrel', bpy.data.objects['barrel'], nose)
s1 = cyl(8.0, 361.0, 380.5, 49.0, m='steel', seg=36)
s2 = revolve('s', [(494, 8.0), (497, 8.0), (497.6, 6.0)] + thread(498, 513.6, 6.0, 1.4, 0.7) + [(514.4, 4.6)], (0, 0, 48.6), 'steel', seg=32, bev=0, close=False)
join('top_strap', bpy.data.objects['top_strap'], s1, s2)
join('strap_nut', bpy.data.objects['strap_nut'], tube_x('n', [(505.4, 8.0), (506, 8.6), (514.6, 8.6)], [(505.4, 5.6), (514.6, 5.6)], 'steel', z=48.4, seg=32))
tongue = prism('t', [(490, -88), (490, -82.4), (508, -81.6), (511, -84.6), (508, -87.8)], -4.0, 4.0, 'steel', bev=0.4, holes=((505.8, -84.6, 2.95),))
join('bottom_strap', bpy.data.objects['bottom_strap'], tongue)
rl = plate('rail', RAIL, 361, 516, 'park', bev=0)
carve(rl, *[block(364.6 + 10.0 * i, 369.8 + 10.0 * i, -20, 20, 68.4, 75, 'park') for i in range(15)], cyl(11.2, 350, 530, 49.0, m='park'), block(350, 402, -20, 20, 50, 62.6, 'park'), block(454, 530, -20, 20, 50, 62.6, 'park'),
      *[revolve('cut', [(50, 2.4), (66.4, 2.4), (66.5, 4.4), (80, 4.4)], (x, 0, 0), 'bore', seg=24, bev=0, axis='Z', close=False) for x in (412, 444)])
finish(rl, 0.45)
scr = []
for x in (412, 444):
    q = revolve('q', [(52.0, 1.6)] + [(52.6 + 0.6 * i, 2.2 if i % 2 else 1.75) for i in range(22)] + [(66.4, 2.2), (66.5, 4.1), (70.2, 4.1), (70.6, 3.7)], (x, 0, 0), 'bright', seg=24, bev=0, axis='Z', close=False)
    scr.append(carve(q, revolve('cut', [(67.8, 2.2), (72, 2.2)], (x, 0, 0), 'bore', seg=6, bev=0, axis='Z', close=False)))
join('rail_screws', *scr)
cp = revolve('c', [(505.6, 1.6), (506, 3.0), (518.8, 3.0)], (0, 0, -39.5), 'steel', seg=22, bev=0.2, close=False)
join('barrel_catch', bpy.data.objects['barrel_catch'], cp)
tube('catch_spring', coil((496, 0, -39.5), (505.4, 0, -39.5), 2.3, 6, 1.0, 16), 0.42, 'spring', seg=7)

ax = revolve('axle', [(361.6, 2.8), (362, 3.8), (369, 3.8), (369.4, 3.2), (371.4, 3.2), (371.8, 4.0), (488.0, 4.0), (488.2, 7.4), (490.0, 7.4), (490.2, 3.2), (500.4, 3.2), (501, 2.4)], (0, 0, DZ - 0.3), 'bright', seg=30, bev=0.2, close=False)
carve(ax, block(499.0, 504, -5, 5, DZ - 0.9, DZ + 0.3, 'bore'), block(455, 461, -1.0, 5, DZ - 0.7, DZ + 0.1, 'bore'))
N = 280
sp = [((5.4 + 8.4 * (i / N) ** 0.9) * math.cos(2 * math.pi * 6.4 * i / N), (5.4 + 8.4 * (i / N) ** 0.9) * math.sin(2 * math.pi * 6.4 * i / N)) for i in range(N + 1)]
ds = ribbon('drum_spring', [(1.6, 0.5), (4.0, 0.2)] + sp, 25.0, 0.6, 'spring')
ds.data.transform(Matrix.Translation((468.6, 0, DZ)))
cap = revolve('spring_cap', [(482.4, 4.4), (482.4, 14.3), (485.4, 14.3), (486.0, 13.7), (486.0, 9.0), (484.6, 8.4), (484.6, 4.4)], (0, 0, DZ), 'steel', seg=44, bev=0.25)
carve(cap, *[revolve('cut', [(480, 1.5), (490, 1.5)], (0, 11.2 * math.cos(a), DZ + 11.2 * math.sin(a)), 'bore', seg=16, bev=0, close=False) for a in (0.6, 0.6 + math.pi)])
star = []
for i in range(6):                                               # koło zapadkowe: sześć zębów, jeden na komorę
    a = 60 * i
    star += [(10.2 * math.cos(math.radians(a)), 10.2 * math.sin(math.radians(a))), (15.0 * math.cos(math.radians(a + 6)), 15.0 * math.sin(math.radians(a + 6))),
             (14.4 * math.cos(math.radians(a + 22)), 14.4 * math.sin(math.radians(a + 22))), (11.6 * math.cos(math.radians(a + 46)), 11.6 * math.sin(math.radians(a + 46)))]
rt = plate('ratchet', [(y, DZ + z) for y, z in star], 381.8, 386.0, 'bright', bev=0)
carve(rt, cyl(4.4, 370, 400, DZ, m='bright', seg=26))
finish(rt, 0.4)
prism('pawl', [(352, -9.0), (351, -4.4), (354, -1.0), (360, -0.6), (372, -2.0), (381.6, -5.0), (381.6, -8.0), (372, -7.4), (362, -8.8)], 6.0, 9.2, 'steel', bev=0.6, holes=((356.0, -5.0, 1.9),))
tube('pawl_spring', coil((364, 7.6, 7.6), (364, 7.6, -1.0), 2.0, 6, 1.0, 16), 0.4, 'spring', seg=7)
prism('cyl_stop', [(359.6, -66.6), (361, -62.6), (366, -62.6), (369, -67), (378, -78.2), (388.6, -78.4), (389.4, -72.6), (393.4, -72.6), (394.2, -80.4), (377, -80.6), (366, -72.4)], -2.8, 2.8, 'steel', bev=0.6, holes=((363.4, -66.2, 1.7),))
tube('stop_spring', coil((372, 0, -83.4), (372, 0, -75.4), 2.1, 6, 1.0, 16), 0.42, 'spring', seg=7)

# --------------------------------------------------------------- mechanizm spustowy
hb = prism('b', [(320, 22.4), (351, 22.4), (357.0, 17.6), (357.4, 8.6), (350.6, 5.6), (337, -7.4), (327, -16.0), (324.4, -24.4), (319.6, -30.6), (311.4, -30.8), (307.4, -24.8), (308.8, -17.0), (316.6, -11.0), (322.6, 0.0), (324, 12.0)], -5.4, 5.4,
           'steel', bev=0.8, holes=((315.7, -23.0, 4.95), (331, -4.0, 2.6)))
join('hammer', bpy.data.objects['hammer'], hb)
st = revolve('s', [(270.6, 1.4), (271, 2.4), (302, 2.4), (302, 4.6), (304, 4.6), (304.4, 2.6), (308.4, 2.6), (309, 1.8)], (0, 0, -13.0), 'bright', seg=22, bev=0.15, close=False)
st.name = 'strut'
tube('hammer_spring', coil((273.6, 0, -13.0), (301.8, 0, -13.0), 3.6, 9, 1.2, 18), 0.62, 'spring', seg=8)
prism('trigger', [(316.6, -53.0), (319.4, -60), (324.2, -67), (327.2, -76), (330.4, -86), (337.8, -92.6), (339.6, -91.0), (334.4, -84.6), (332.4, -78), (332.8, -70), (336.4, -62), (342.0, -54), (344.6, -44.0), (339.6, -38.4), (332, -38.4), (322, -42.6)],
      -4.1, 4.1, 'steel', bev=1.3, holes=((330.8, -46.5, 2.75),))
tube('trigger_spring', coil((323.4, 0, -42.0), (323.4, 0, -31.6), 2.6, 6, 1.0, 16), 0.45, 'spring', seg=7)
prism('sear', [(332, -36.4), (331.4, -32.0), (326.0, -27.8), (327.6, -25.2), (335.6, -26.6), (341, -24.0), (352.6, -25.0), (353.6, -29.0), (342.4, -31.0), (337.4, -36.4)], -3.6, 3.6, 'steel', bev=0.6, holes=((338.8, -28.4, 1.9),))
tube('sear_spring', coil((348.6, 0, -24.2), (348.6, 0, -14.6), 2.3, 6, 1.0, 16), 0.42, 'spring', seg=7)
revolve('firing_pin', [(356.6, 1.4), (357, 3.4), (361.4, 3.4), (361.8, 2.1), (375.6, 2.1), (377.6, 1.4), (380.8, 1.2), (381.6, 0.6)], (0, 0, TOP), 'bright', seg=24, bev=0.12, close=False)
tube('pin_spring', coil((362.2, 0, TOP), (372.6, 0, TOP), 3.0, 6, 1.0, 16), 0.45, 'spring', seg=7)

# --------------------------------------------------------------- chwyty, kolba, kolimator
AX = Vector((276, 0, -58)), Vector((262, 0, -116))               # oś śruby chwytu
gs = revolve('grip_screw', [(0, 1.8)] + [(0.7 + 0.75 * i, 2.7 if i % 2 else 2.1) for i in range(20)] + [(16, 2.3), (52, 2.3), (52.2, 5.2), (57, 5.2), (57.6, 4.6)], (0, 0, 0), 'bright', seg=26, bev=0, close=False)
carve(gs, block(55.6, 60, -8, 8, -0.8, 0.8, 'bore'))
gs.data.transform(Matrix.Translation(AX[0]) @ (AX[1] - AX[0]).to_track_quat('X', 'Z').to_matrix().to_4x4())
tp = tube_x('t', [(24, 7.6), (296.6, 7.6), (297, 7.2), (310.4, 7.2), (311, 6.6)], [(24, 5.6), (311, 5.6)], 'paint', z=8.2, seg=40, bev=0)
lo = tube_x('l', [(244, 7.05), (285.4, 7.05), (286, 6.4)], [(244, 5.2), (286, 5.2)], 'paint', z=-33.5, seg=40, bev=0)
boolean(lo, revolve('cut', [(-20, 4.95), (20, 4.95)], (266.0, 0, -29.6), 'paint', seg=22, bev=0, axis='Y', close=False))
join('stock', bpy.data.objects['stock'], tp, lo)
bat = revolve('battery', [(123.4, 11.0), (123.8, 11.5), (132.6, 11.5), (133.0, 11.0), (133.0, 8.4), (133.8, 8.0), (134.2, 7.4)], (430.6, -0.2, 0), 'bright', seg=44, bev=0.15, axis='Z', close=False)
ring = revolve('r', [(132.2, 11.55), (133.2, 11.55), (133.2, 9.0), (132.2, 9.0)], (430.6, -0.2, 0), 'paint', seg=44, bev=0.1, axis='Z')
join('battery', bat, ring)
for x, r in ((350.6, 18.6), (499.4, 19.0)):
    lens = revolve('lens', [(x - 0.8, r * 0.2), (x - 0.5, r * 0.6), (x, r), (x + 0.4, r), (x + 0.9, r * 0.6), (x + 1.2, r * 0.2)], (0, 0, SZ), 'lens', seg=44, bev=0, close=False)
    join('scope', bpy.data.objects['scope'], lens)
sad = carve(block(589.4, 664.4, -12.4, 12.4, -37.4, -27.6, 'paint'), cyl(31.2, 560, 700, m='paint', seg=96), revolve('cut', [(-60, 3.4), (0, 3.4)], (627, 0, 0), 'bore', seg=24, bev=0, axis='Z', close=False))
join('foregrip', bpy.data.objects['foregrip'], finish(sad, 0.5))
bolt = revolve('foregrip_bolt', [(-160.6, 4.4), (-160.0, 4.9), (-153.0, 4.9), (-152.4, 3.0), (-52, 3.0)] + [(-51.4 + 0.8 * i, 3.1 if i % 2 else 2.4) for i in range(22)] + [(-34.2, 2.0)], (627, 0, 0), 'bright', seg=26, bev=0, axis='Z', close=False)
carve(bolt, block(610, 640, -0.9, 0.9, -164, -158.4, 'bore'))


# --------------------------------------------------------------- granaty 40 mm
def grenade(kind):
    """Granat 40 mm denkiem w zerze, w stronę +x; `kind` — głowica: '' odłamkowa, 'heavy' ciężka, 'cluster' kasetowa."""
    case = revolve('case', [(0.2, 4.6), (0, 5.0), (0, 16.5), (0.6, 16.9), (2.0, 16.9), (2.4, 15.4), (4.4, 15.4), (5.2, 16.0), (38.0, 16.0), (38.8, 15.5)], (0, 0, 0), 'brass', seg=44, bev=0.12, close=False)
    prim = revolve('prim', [(-0.1, 2.8), (0.6, 4.4)], (0, 0, 0), 'copper', seg=24, bev=0, close=False)
    out = [case, prim]
    if kind == 'heavy':
        out += [revolve('b', [(38, 15.2), (43, 15.3), (43.2, 16.0), (74, 16.0), (76, 15.6)], (0, 0, 0), 'can', seg=44, bev=0, close=False),
                revolve('r', [(46, 16.1), (46, 16.3), (56, 16.3), (56, 16.1)], (0, 0, 0), 'hull', seg=44, bev=0),
                revolve('n', [(76, 15.0), (84, 14.0), (91, 11.6), (95.4, 7.4), (96, 5.0)], (0, 0, 0), 'steel', seg=44, bev=0, close=False)]
    elif kind == 'cluster':
        out += [revolve('b', [(38, 15.2), (43, 15.3), (43.2, 16.0), (58, 16.0), (59, 15.2)], (0, 0, 0), 'can', seg=44, bev=0, close=False)]
        for i in range(6):                                       # sześć podpocisków widocznych między żebrami kosza
            a = math.radians(60 * i)
            out.append(revolve('k', [(59, 3.0), (60, 5.6), (74, 5.6), (77, 4.6), (79, 2.0)], (0, 9.6 * math.cos(a), 9.6 * math.sin(a)), 'yellow', seg=20, bev=0, close=False))
        out += [revolve('m', [(58.6, 4.0), (80, 4.0)], (0, 0, 0), 'steel', seg=20, bev=0, close=False),
                revolve('n', [(79, 15.4), (80, 15.9), (84, 15.6), (91, 12.6), (95.4, 7.6), (96, 4.0)], (0, 0, 0), 'can', seg=44, bev=0, close=False),
                revolve('r', [(47, 16.1), (47, 16.3), (52, 16.3), (52, 16.1)], (0, 0, 0), 'yellow', seg=44, bev=0)]
    else:
        out += [revolve('b', [(38, 15.2), (43, 15.3), (43.2, 16.0), (59, 16.0), (60, 15.5)], (0, 0, 0), 'can', seg=44, bev=0, close=False),
                revolve('d', [(43.4, 16.0), (43.4, 16.5), (48, 16.5), (48, 16.0)], (0, 0, 0), 'copper', seg=44, bev=0.15),
                revolve('n', [(60, 15.5), (66, 15.3), (74, 13.9), (82, 11.6), (87, 9.0), (88, 8.2)], (0, 0, 0), 'yellow', seg=44, bev=0, close=False),
                revolve('f', [(87.4, 7.6), (90.4, 7.4), (90.6, 5.0), (94.6, 4.4), (95.4, 3.4)], (0, 0, 0), 'bright', seg=28, bev=0.15, close=False)]
    return join('g', *out)


for kind in ('', 'heavy', 'cluster'):
    one = grenade(kind)
    for i in range(6):
        q = copy(one) if i < 5 else one
        a = math.radians(90 - 60 * i)
        q.data.transform(Matrix.Translation((382.8, PITCH * math.cos(a), DZ + PITCH * math.sin(a))))
        q.name = 'cartridge' + ('_%d' % (i + 1) if i else '') + ('_' + kind if kind else '')

# --------------------------------------------------------------- części z montażu
short = load(os.path.join(ART, "gunpart_g4_short.glb"), OFF, 'ext_g4_short')['body']
shed(short, lambda a, lo, hi: a < 900 and hi.x < 560)
close(short)
carve(short, block(580, 676, -16, 16, -50, -31.7, 'paint'), rifled(495, 800))
short_ring = take(short, 'muzzle_ring_short', block(637.3, 690, -60, 60, -60, 90, 'blued'))
carve(short_ring, cyl(31.3, 630, 654.0, m='bore', seg=56))
nose = tube_x('n', [(635, 30.6), (638, 30.6)] + thread(639, 652, 31.0) + [(653.4, 30.0)], [(635, BORE + 0.95), (653.4, BORE + 0.95)], 'park', bev=0)
ten = tube_x('t', [(502.0, 30.8)] + thread(503.4, 519.4, 32.4) + [(521.5, 32.4)], [(502.0, 19.0), (504.0, BORE + 0.95), (521.5, BORE + 0.95)], 'park', bev=0)
for o in (short, short_ring):
    smooth(o)
join('barrel_short', short, ten, nose)
loader = load(os.path.join(ART, "gunpart_g4_loader.glb"), OFF, 'ext_g4_loader')['body']
loader.name = 'speed_loader'
drop(split(loader, 'j', lambda c: c.x > 577.2 and c.z > -72.6, fill='', planes=[((577.2, 0, 0), (1, 0, 0)), ((0, 0, -72.6), (0, 0, 1))]))      # górna głowica zrośnięta z kawałkiem chwytu
twin = copy(loader)
nose = split(twin, 'n', lambda c: c.x > 577.2, fill='')
drop(twin)
join('speed_loader', loader, move(Vector((0, 0, 31.5)), nose))
smooth(loader)
make_tools(330, 3.4)

# --------------------------------------------------------------- układ widoku (mm; x wzdłuż lufy, y w górę)
W = {"with": "frame"}
D = {"with": "drum"}
B = {"with": "barrel"}
R = {"with": "foregrip"}


def V(var, base, *a, **kw):
    """Część wariantu z montażu `var` w miejscu fabrycznej `base`; `piece` — podpis z układu, a nie nazwa z montażu."""
    return P(*a, opt=var, base=base, **kw)


NAMES = ["cartridge"] + ["cartridge_%d" % i for i in range(2, 7)]


def rounds(kind="", **kw):
    """Sześć granatów głowicami w górę: jeden podpis na cały rząd, przy krótkiej rozbiórce wychodzą razem, w układzie komór."""
    out = {}
    for i, n in enumerate(NAMES):
        main = "cartridge" + kind
        k = dict(kw, base=n) if kind else dict(kw)
        k.update({"twin": main, "with": main} if i else {"ztag": [0, -58]})
        out[n + kind] = P((872.0 + 41.0 * i, -206.0), "" if i else "40 MM GRENADES", (102.0, -62), 1, roll=90, field=[606.0, -166.0], ftag=[102, 62], **k)
    return out


TONE = 0.8
LAYOUT = {
    "key": "gniew4",
    "origin": [262.0, 140.0],
    "bore": [504.0, 768.0], "muzzle": MUZ,                       # komora i korona lufy (nagar, wycior)
    "lips": [386.0, 13.0],
    "tag_scale": 0.86, "tool_scale": 1.6,
    "view": [-42.0, -330.0, 1178.0, 330.0], "field_view": [-30.0, -300.0, 1080.0, 300.0], "swap_view": [110.0, -332.0, 1150.0, 298.0],
    # próba mechanizmu: sprężyna obraca bęben o jedną komorę, kurek odchodzi w tył i spada
    "action": {"parts": ["drum", "axle", "hammer", "firing_pin"], "travel": 0.0, "spring": "", "spin": {"parts": ["drum", "ratchet"] + [n + k for k in ("", "_heavy", "_cluster") for n in NAMES], "deg": 60.0, "y": DZ},
               "cock": {"part": "hammer", "pivot": [315.7, -23.0], "deg": 26.0},
               "check": [[0.08, "strip_click", 8, -5.0], [0.24, "strip_click", 8, -8.0], [0.40, "mech_bolt_fwd", 3, -9.0], [0.78, "dry_fire", 0, -10.0]]},
    "sounds": {"barrel": [["thread_turn", 2, -7.0], ["thread_turn", 2, -7.0]]},      # lufa jest wkręcona w ramę przednią
    "work": [["rod", "barrel"], ["brush", "drum"], ["brush", "hammer"], ["rag", "front_frame"], ["rag", "frame"]],
    "oil": ["axle", "ratchet", "hammer"],
    "field_work": [["rod", "barrel"], ["brush", "drum"], ["rag", "frame"]],
    "field_oil": ["drum", "frame"],
    "swap": {"kind": "screw", "frame": [-40.0, -40.0], "old": [90.0, 205.0], "new": [90.0, 75.0], "gone": 260.0, "out": {}},
    "parts": {
        # --- oś broni: od stopki do wylotu
        "butt_pad": P((-8.0, 10.0), "RECOIL PAD", (16, -84), 45, **W),
        "stock": P((170.0, 10.0), "STOCK", (40, -56), 43, tone=0.9, **W),
        "frame": P((408.0, 10.0), "RECEIVER", (-40, -82), 0, soot=0.8, tone=TONE, field=[330.0, 0.0], ftag=[-150, -84], rub=[6, -8, 34, 18]),
        "drum": P((568.0, 14.0), "CYLINDER", (0, -80), 8, yaw=-36, soot=1.0, tone=0.9, field=[640.0, 14.0], ftag=[0, 84]),
        "front_frame": P((702.0, 14.0), "FRONT FRAME", (0, -92), 21, yaw=-36, soot=0.7, tone=TONE, rub=[0, -20, 10, 30], **W),
        "barrel": P((886.0, 14.0), "BARREL", (-20, -54), 4, stag=[-60, -52], soot=1.0, tone=0.9, wear="barrel", field=[868.0, 14.0], ftag=[-30, -54]),
        "muzzle_ring": P((1042.0, 24.0), "MUZZLE RING", (0, -64), 5, soot=1.0, **B),
        "foregrip": P((1112.0, 20.0), "FOREGRIP", (0, -84), 2, field=[868.0, -180.0], ftag=[0, -88], swap=[640.0, -172.0], stag=[88, -40]),
        # --- góra: kolimator, szyna, łącznik, oś bębna
        "cheek_rest": P((110.0, 160.0), "CHEEK REST", (0, -40), 41, **W),
        "scope": P((318.0, 190.0), "RED DOT SIGHT", (0, -50), 14, **W),
        "battery_cap": P((444.0, 214.0), "BATTERY CAP", (0, 24), 12, 25, **W),
        "battery": P((444.0, 172.0), "BATTERY", (0, -24), 13, **W),
        "mount": P((556.0, 190.0), "SIGHT MOUNT", (0, -34), 15, **W),
        "rail": P((420.0, 284.0), "RAIL", (0, -24), 17, tilt=32, **W),
        "rail_screws": P((660.0, 190.0), "RAIL SCREWS", (0, 26), 16, **W),
        "top_strap": P((616.0, 284.0), "TOP STRAP", (0, -28), 20, tone=TONE, **W),
        "strap_nut": P((734.0, 284.0), "STRAP NUT", (0, -28), 19, -40, **W),
        "axle": P((866.0, 284.0), "CYLINDER AXLE", (0, -24), 6, soot=0.6, **W),
        "ratchet": P((780.0, 190.0), "RATCHET", (0, 32), 7, -62, soot=0.8, **D),
        "drum_spring": P((880.0, 190.0), "CYLINDER SPRING", (0, -32), 10, 28, soot=0.5, wear="springs", **D),
        "spring_cap": P((980.0, 284.0), "SPRING CAP", (0, -28), 9, -56, soot=0.6, **D),
        "barrel_catch": P((1080.0, 284.0), "BARREL CATCH", (0, 20), 22, **W),
        "catch_spring": P((980.0, 190.0), "CATCH SPRING", (0, 18), 23, **W),
        # --- dół: mechanizm spustowy i drobnica
        "guard": P((212.0, -134.0), "TRIGGER GUARD", (0, -36), 27, tone=TONE, **W),
        "grip": P((74.0, -190.0), "PISTOL GRIP", (24, -76), 25, **W),
        "grip_screw": P((180.0, -240.0), "GRIP SCREW", (0, -24), 24, roll=103, **W),
        "hammer": P((310.0, -146.0), "HAMMER", (6, -56), 30, soot=0.9, tone=TONE, **W),
        "trigger": P((384.0, -136.0), "TRIGGER", (0, -37), 33, **W),
        "trigger_spring": P((444.0, -136.0), "TRIGGER SPRING", (0, 18), 34, **W),
        "sear": P((510.0, -136.0), "SEAR", (0, -24), 35, **W),
        "sear_spring": P((570.0, -136.0), "SEAR SPRING", (0, 18), 36, **W),
        "strut": P((640.0, -136.0), "HAMMER STRUT", (0, -20), 31, **W),
        "hammer_spring": P((712.0, -136.0), "HAMMER SPRING", (0, 18), 32, **W),
        "firing_pin": P((784.0, -136.0), "FIRING PIN", (0, -20), 28, soot=0.9, **W),
        "pin_spring": P((848.0, -136.0), "FIRING PIN SPRING", (0, 18), 29, **W),
        "pawl": P((916.0, -136.0), "PAWL", (0, -20), 37, **W),
        "pawl_spring": P((970.0, -136.0), "PAWL SPRING", (0, 18), 38, **W),
        "bottom_strap": P((370.0, -214.0), "BOTTOM STRAP", (0, -26), 18, tone=TONE, **W),
        "strap_pin_f": P((478.0, -222.0), "STRAP PINS", (0, -22), 11, 70, ztag=[0, -14], **W),
        "strap_pin_r": P((478.0, -204.0), "", (0, -40), 11, 70, twin="strap_pin_f", **W),
        "pin_hammer": P((566.0, -204.0), "FRAME PINS", (32, -40), 26, 70, ztag=[0, -18], **W),
        "pin_stock": P((566.0, -224.0), "", (32, -20), 26, 70, twin="pin_hammer", **W),
        "pin_strap": P((630.0, -204.0), "", (-32, -40), 26, 70, twin="pin_hammer", **W),
        "pin_trigger": P((630.0, -224.0), "", (-32, -20), 26, 70, twin="pin_hammer", **W),
        "cyl_stop": P((710.0, -214.0), "CYLINDER STOP", (0, -30), 39, **W),
        "stop_spring": P((790.0, -214.0), "STOP SPRING", (0, 20), 40, **W),
        "foregrip_bolt": P((1084.0, -110.0), "FOREGRIP BOLT", (4, -31), 3, roll=90, swap=[810.0, -170.0], stag=[84, 0], **R),
        **rounds(),
        # --- części z montażu
        **rounds("_heavy", opt="g4_heavy"),
        **rounds("_cluster", opt="g4_cluster"),
        "speed_loader": V("g4_loader", "", (1112.0, 172.0), "SPEED LOADER", (0, -52), 0, field=[1010.0, -170.0], ftag=[0, -56], swap=[470.0, -190.0], stag=[-88, -20]),
        "barrel_short": V("g4_short", "barrel", (836.0, 14.0), "CUT-DOWN TUBE", (0, -54), 4, stag=[-10, -52], soot=1.0, tone=0.9, wear="barrel", dx=-100.0, field=[818.0, 14.0], ftag=[0, -54]),
        "muzzle_ring_short": V("g4_short", "muzzle_ring", (950.0, 24.0), "MUZZLE RING", (22, -64), 5, piece=True, soot=1.0, **{"with": "barrel_short"}),
    },
}
