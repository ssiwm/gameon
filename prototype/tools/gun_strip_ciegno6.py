"""SINEW-6 (kusza podwodna z kołowrotkiem) w częściach (gun_strip.py): cięcia modelu `gun_ciegno6.glb`, części z montażu i wnętrze z kodu.

Lufy tu nie ma: bełt leży w stalowej szynie na belce (gniazdo „barrel” — ona się ściera), a w gnieździe na końcu trzyma go zaczep mechanizmu.
Napędzają go lateksowe cięgna przewleczone na wylot przez głowicę (gniazdo „springs”), za które ciągną druty z obu boków belki. Linka z kołowrotka
wraca z bełtem. Na ławie wymienia się grot (`swap.part`; gniazdo `special`: SWAP_SLOT w strip_view.gd).
Układ pracy jak GUNS["ciegno6"] w gun_meshy.py: x = 0 na stopce kolby, oś bełtu z = 0; prawy bok broni to y < 0."""
import bmesh
from mathutils.geometry import barycentric_transform
from gun_strip_solid import *

OFF = Vector((170, 0, -150))
RC = (344.0, -92.0)                                              # oś kołowrotka
SP, TP = (232.0, -20.0), (244.0, -42.0)                          # osie zaczepu i spustu


def box(name, x0, x1, y0, y1, z0, z1, m, bev=0.4):
    return prism(name, [(x0, z0), (x0, z1), (x1, z1), (x1, z0)], y0, y1, m, bev=bev)


def turned(prof, m, c=(0, 0, 0), seg=40, axis='X', bev=0):
    """Bryła toczona o pełnym środku."""
    return revolve('t', [(prof[0][0], 0.3)] + list(prof) + [(prof[-1][0], 0.3)], c, m, seg=seg, bev=bev, axis=axis, close=False)


def ring(prof_out, prof_in, m, c=(0, 0, 0), seg=40, axis='X'):
    return revolve('r', prof_out + prof_in[::-1], c, m, seg=seg, bev=0, axis=axis)


def curve(pts, n=8):
    """Gładka krzywa (Catmull–Rom) przez punkty."""
    p = [Vector(a) for a in pts]
    p = [p[0] * 2 - p[1]] + p + [p[-1] * 2 - p[-2]]
    out = []
    for a, b, c, d in zip(p, p[1:], p[2:], p[3:]):
        for i in range(n):
            t = i / n
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return out + [p[-2]]


def screw(p0, p1, r, m='steel', head=1.8):
    """Wkręt od łba `p0` do ostrza `p1`: łeb ze szczeliną, gwint, szpic."""
    p0, p1 = Vector(p0), Vector(p1)
    L = (p1 - p0).length
    o = turned([(0, r * head * 0.86), (0.5, r * head), (r * 0.9, r * head), (r * 1.7, r)] + thread(r * 2.0, L - r * 2, r, 1.5, 0.28 * r) + [(L, 0.4)], m, seg=22)
    boolean(o, prism('cut', [(-1, -r * 0.24), (-1, r * 0.24), (r * 0.6, r * 0.24), (r * 0.6, -r * 0.24)], -r * 3, r * 3, m, bev=0))
    o.data.transform(Matrix.Translation(p0) @ (p1 - p0).to_track_quat('X', 'Z').to_matrix().to_4x4())
    return o


def flat(o):
    """Cienka blacha: ściany cieniowane płasko (wygładzone normalne na wklęsłym obrysie z otworami dają plamy)."""
    for p in o.data.polygons:
        p.use_smooth = False
    return o


def reskin(o, src, bad, fold):
    """Ściany `bad` (ślady cięgien wypieczone w teksturze i gładkie łaty po cięciach) dostają teksturę z czystego odcinka `src`; `fold` przenosi punkt na ten odcinek."""
    sm = src.data
    sm.calc_loop_triangles()
    vs = [v.co.copy() for v in sm.vertices]
    ok = [t for t in sm.loop_triangles if sm.materials[t.material_index].name.startswith('ext')]
    tree = BVHTree.FromPolygons(vs, [tuple(t.vertices) for t in ok])
    suv = sm.uv_layers.active.data
    bm = bmesh.new()
    bm.from_mesh(o.data)
    for _ in range(4):
        long = {e for f in bm.faces if bad(f, o.data.materials[f.material_index].name) for e in f.edges if e.calc_length() > 10.0}
        if not long:
            break
        bmesh.ops.subdivide_edges(bm, edges=list(long), cuts=1)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    uv = bm.loops.layers.uv.active
    ext = next(i for i, m in enumerate(o.data.materials) if m.name.startswith('ext'))
    n = 0
    for f in bm.faces:
        if not bad(f, o.data.materials[f.material_index].name):
            continue
        hit = tree.find_nearest(fold(f.calc_center_median()))
        t = ok[hit[2]]
        a, b, c = (vs[i] for i in t.vertices)
        ua, ub, uc = (suv[i].uv.copy() for i in t.loops)
        for l in f.loops:
            q = fold(l.vert.co)
            q = q - (q - a).dot(t.normal) * t.normal
            l[uv].uv = barycentric_transform(q, a, b, c, ua.to_3d(), ub.to_3d(), uc.to_3d()).to_2d()
        f.material_index = ext
        n += 1
    bm.to_mesh(o.data)
    bm.free()
    print('RESKIN', o.name, n)


# --------------------------------------------------------------- bełt, gniazdo, kabłąk prowadzący
base = load(os.path.join(ART, "fp", "gun_ciegno6.glb"), OFF)
drop(base['trigger'])                                            # język spustu jest z kodu, razem z ramieniem w obudowie
gun, rig = base['body'], base['bands']
gun.name = 'frame'
shed(gun, lambda a, lo, hi: a < 1000)                            # końce cięgien i węzły drutu, odcięte od podzespołu „bands”
gun, rig = close(flaps(weld(gun))), close(flaps(weld(rig)))      # osobno: sklejone na płaszczyznach cięć mają ściany działowe
belly = take(rig, 'belly', block(590, 990, -25.3, 25.3, -54.85, -40, 'wood'))      # spód belki trafił w modelu gry do cięgien
print('OBJ', volume(gun), volume(rig), volume(belly))
fins = take(gun, 'fins', block(277.0, 373.4, -11.4, 11.4, -3.8, 14, 'steel'), 'wood')
rod = take(gun, 'rod', cyl(5.25, 241.2, 1041, m='steel'), 'wood')
hoop = take(gun, 'hoop', block(941.3, 950.6, -20, 20, -2.7, 12, 'steel'), 'wood')
drop(take(gun, 'junk', block(150.4, 191.2, -9.4, 9.4, 0.8, 12, 'steel'), 'wood'))                                                # szyna karbowana jest z kodu
socket = take(gun, 'socket', prism('cut', [(191.2, 1.0), (222, 0.9), (231, -2.2), (241.2, -3.4), (241.2, 12), (191.2, 12)], -9.4, 9.4, 'steel', bev=0), 'wood')
carve(socket, cyl(4.9, 200, 250, m='bore'))
tail = turned([(204, 3.2), (206, 4.5), (241.6, 4.5)], 'bright', seg=36)
carve(tail, block(212.4, 220.4, -10, 10, -10, -1.4, 'bright'))   # wrąb pod zaczep
stub = turned([(1040.6, 3.0)] + thread(1041, 1054, 3.4, 1.3, 0.7) + [(1055, 2.4)], 'bright', seg=28)
join('harpoon', rod, fins, tail, stub)
legs = [tube('l', [Vector((946, s * 15.6, -7.5)), Vector((946, s * 15.6, 0.4))], 1.9, 'steel', seg=12) for s in (-1, 1)]
carve(hoop, block(930, 960, -10.5, 10.5, -6, 3.0, 'steel'))      # strzępy stopek po wyjęciu bełtu
join('hoop', hoop, *legs)

# --------------------------------------------------------------- druty cięgien, wsporniki, obudowa spustu, kabłąk, kołowrotek
housing = take(gun, 'housing', block(217.5, 287.8, -45, 45, -54.9, -27.6, 'steel'), 'wood')
wires = [take(gun, 'wire_%s' % k, block(249.4, 694.4, *sorted((s * 25.5, s * 60)), -48, 0, 'steel'), 'wood') for k, s in (('r', -1), ('l', 1))]
for o in wires:
    shed(o, lambda a, lo, hi: hi.x - lo.x < 60)
for o, s in zip(wires, (-1, 1)):
    fork = take(rig, 'fork', block(599.9, 694.4, *sorted((s * 25.9, s * 60)), -48, 0, 'steel'))
    join(o.name, o, fork)
drop(rig)
shed(gun, lambda a, lo, hi: a < 400)
carve(gun, *[block(235.0, 249.5, *sorted((s * 25.1, s * 60)), -27.7, -10, 'wood') for s in (-1, 1)])
for k, s in (('r', -1), ('l', 1)):                               # wspornik drutu: szpulka na wkręcie
    turned([(s * 12.0, 1.0), (s * 13.4, 2.4)] + [(s * (14 + 0.8 * i), 2.7 - (0.5 if i % 2 else 0)) for i in range(12)] + [(s * a, r_) for a, r_ in ((25.0, 2.7), (25.1, 5.0), (27.4, 5.0), (28.0, 3.0), (33.4, 3.0), (34.0, 4.6), (35.6, 4.6), (36.2, 3.6))],
           'steel', (242.6, 0, -20.4), 24, 'Y').name = 'post_' + k
grip = take(gun, 'grip', prism('cut', [(127.6, -40.3), (217.5, -40.3), (217.5, -200), (90, -200), (90, -51.4), (127.6, -51.4)], -45, 45, 'wood', bev=0))
guard = take(gun, 'guard', block(217.4, 284.6, -45, 45, -100, -54.9, 'steel'))
for i, m in enumerate(guard.data.materials):
    if m.name.startswith('wood'):
        guard.data.materials[i] = mat('steel')
reel = take(gun, 'reel', block(284.6, 392, -45, 45, -140, -54.9, 'brass'), 'wood')
carve(gun, block(392, 990, -60, 60, -140, -54.85, 'wood'))       # linka i strzemię głowicy z modelu
carve(reel, block(376.4, 400, -45, 45, -135, -64, 'brass'))
ST = [(RC[0] + q * math.cos(math.radians(a)), RC[1] + q * math.sin(math.radians(a))) for q, al in ((34.6, range(-75, -9, 5)), (60.0, range(-10, -76, -5))) for a in al]
carve(reel, prism('cut', ST, -45, 45, 'brass', bev=0))           # kikut linki
foot = take(reel, 'reel_foot', prism('cut', [(280, -50), (400, -50), (400, -66), (377.6, -66), (377.6, -58.7), (312, -58.7), (312, -66), (280, -66)], -45, 45, 'brass', bev=0))
foot = join('reel_foot', foot, box('p', 291, 382, -11.4, 11.4, -55.2, -51.4, 'brass', 0.6))
ARM = [(RC[0] + 14.5 * math.cos(math.radians(a)), RC[1] + 14.5 * math.sin(math.radians(a))) for a in range(-52, 143, 15)] + [(319 + 10 * math.cos(math.radians(a)), -124 + 10 * math.sin(math.radians(a))) for a in range(142, 309, 15)]
bar = take(reel, 'bar', cross(7.6, 319.0, -124.0, 45, 'brass', 36))
arms = [take(reel, 'arm', prism('cut', ARM, *sorted((s * 17.9, s * 60)), 'brass', bev=0)) for s in (-1, 1)]
join('crank', bar, *arms)
for s in (-1, 1):                                                # obrzeża szpuli, które zostały za płaszczyzną ramion
    carve(reel, block(290, 400, *sorted((s * 18.3, s * 60)), -140, -60, 'brass'))
shed(bpy.data.objects['crank'], lambda a, lo, hi: a < 60)
carve(reel, cross(12.6, *RC, 40, 'brass', 48))
shed(reel, lambda a, lo, hi: a < 300)
carve(bpy.data.objects['crank'], cross(4.1, *RC, 24.0, 'bore', 32))

# --------------------------------------------------------------- belka, kolba, głowica
butt = take(gun, 'butt_pad', block(-8, 22.8, -60, 60, -80, 40, 'paint'), 'wood')
stock = take(gun, 'stock', block(-8, 108.0, -60, 60, -90, 40, 'wood'))
UPPER = [(695, 31.6, -10.4), (720, 32, -15), (756, 33.5, -24), (800, 35.4, -32.4), (850, 35.5, -35.6), (900, 32.6, -28.6), (928, 28.0, -20.6), (943, 18, -16), (945, 8, -15.5)]
LOWER = [(695, 31.4, -33.6), (720, 32.8, -39), (756, 35, -48.5), (800, 34.5, -59), (850, 30.8, -63.4), (900, 27.4, -57), (928, 24.0, -47.6), (942, 14.5, -40.6), (945, 6, -39.5)]
RB = 7.3


def loop(pts, dx=0.0, dy=0.0, dz=0.0, cx=0.0):
    """Cięgno przewleczone przez głowicę: prawy bok, poprzek, lewy bok. `cx` — przesunięcie poprzeczki."""
    a = [Vector((x + dx + cx * (i >= len(pts) - 2), y + dy * min(1.0, (len(pts) - 1 - i) / 3.0), z + dz * min(1.0, (len(pts) - 1 - i) / 3.0))) for i, (x, y, z) in enumerate(pts)]
    c = curve([Vector((p.x, -p.y, p.z)) for p in a] + a[::-1], 7)
    return c


for s in (-1, 1):
    carve(gun, block(560, 1045, *sorted((s * 25.45, s * 70)), -80, 20, 'wood'))
for pts in (UPPER, LOWER):
    for o in (gun, belly):
        carve(o, tube('cut', loop(pts), RB + 0.7, 'wood', seg=24))
nose = take(belly, 'nose', block(915.0, 1010, -60, 60, -80, 20, 'wood'))
head = take(gun, 'head', block(915.0, 1010, -60, 60, -80, 20, 'wood'))
for z, r in ((-15.5, 9.6), (-39.5, 9.4)):
    carve(head, cross(r, 945.0, z, 40, 'bore', 40))
shed(head, lambda a, lo, hi: a < 500)
carve(gun, block(189.0, 285.0, -10.6, 10.6, -60, 12, 'wood'), block(290.6, 382.4, -11.8, 11.8, -60, -51.0, 'wood'), block(272, 380, -12.5, 12.5, -3.4, 14, 'wood'))      # ostatni: resztki lotek nad belką
for o in (gun, head):
    carve(o, block(241.0, 1045, -5.0, 5.0, -10.6, 9, 'wood'), block(241.0, 1045, -7.6, 7.6, -3.7, 9, 'wood'))      # rowek szyny i resztka bełtu nad belką
    carve(o, *[cyl(3.7, 890, 936, -27.4, s * 14.0, 'bore', 24) for s in (-1, 1)])
carve(gun, cyl(4.4, 90, 152, -23.0, m='bore', seg=24), cross(6.2, 140, -23, 16, 'bore', 24))
carve(stock, cyl(4.4, 20, 120, -23.0, m='bore', seg=24), cyl(8.2, 15, 32, -23.0, m='bore', seg=30))
carve(gun, cross(5.4, 170, -32, 14, 'bore', 24), revolve('cut', [(-60, 3.4), (-24, 3.4)], (170, 0, 0), 'bore', seg=24, bev=0, axis='Z', close=False))
carve(grip, revolve('cut', [(-108, 3.4), (-30, 3.4)], (170, 0, 0), 'bore', seg=24, bev=0, axis='Z', close=False))
carve(housing, block(210, 295, -23.6, 23.6, -52.0, -20, 'steel'), block(225.0, 253.0, -4.6, 4.6, -60, -40, 'steel'))
for o in (gun, stock, grip, head):
    shed(o, lambda a, lo, hi: a < 500)
gun, head = join('frame', gun, belly), join('head', head, nose)


def fold(p):
    """Odbicia wzdłuż belki: odcinek 400–600 mm ma czystą teksturę drewna."""
    k = (p.x - 400.0) % 400.0
    return Vector((400.0 + (k if k < 200.0 else 400.0 - k), p.y, p.z))


src = copy(gun)
side = lambda f, m: not m.startswith('bore') and abs(f.normal.x) < 0.94 and (abs(f.calc_center_median().y) > 7.7 or f.calc_center_median().z < -11.0)
reskin(gun, src, lambda f, m: f.calc_center_median().x > 612 and side(f, m), fold)
reskin(head, src, lambda f, m: side(f, m) and (m.startswith('wood') or f.calc_center_median().x < 938), fold)
drop(src)

# --------------------------------------------------------------- okucia z kodu
join('butt_screws', screw((13, 0, 4), (46, 0, 4), 2.6), screw((13, 0, -50), (46, 0, -50), 2.6))
join('stock_bolt', turned([(24.4, 6.2), (25, 7.0), (30, 7.0), (30.6, 6.2)], 'steel', (0, 0, -23), 6), turned([(30.4, 7.6), (32, 7.6)], 'steel', (0, 0, -23), 30),
     turned([(31, 3.8), (112, 3.8)] + thread(112, 148, 3.8, 1.6, 0.6) + [(149, 2.8)], 'steel', (0, 0, -23), 28),
     carve(turned([(-14, 5.0), (-13.2, 5.9), (13.2, 5.9), (14, 5.0)], 'brass', (140, 0, -23), 32, 'Y'), cyl(3.7, 125, 155, -23, m='bore')))
dowels = [turned([(892, 2.6), (893.4, 3.5), (933, 3.5), (934.4, 2.6)], 'textolite', (0, s * 14.0, -27.4), 24) for s in (-1, 1)]
join('head_pins', *dowels)
join('grip_screw', screw((170, 0, -106), (170, 0, -28), 3.1, 'steel', 1.9))
carve(turned([(-13.4, 4.2), (-12.8, 5.1), (12.8, 5.1), (13.4, 4.2)], 'brass', (170, 0, -32), 30, 'Y'), revolve('cut', [(-50, 3.0), (-10, 3.0)], (170, 0, 0), 'bore', seg=20, bev=0, axis='Z', close=False)).name = 'grip_nut'
join('foot_screws', *[screw((x, 0, -61.6), (x, 0, -34), 2.6) for x in (294.6, 380.0)])
join('guard_screw', screw((281.0, 0, -63.0), (281.0, 0, -44.0), 2.0))
join('ribs_screws', *[screw((x, 0, 1.6), (x, 0, -16), 1.9) for x in (158.0, 184.0)])
rb = [box('b', 150.6, 191.0, -8.0, 8.0, -0.4, 1.8, 'steel', 0.4)]
rb += [box('g', 152.4 + 2.5 * i, 153.8 + 2.5 * i, -7.4, 7.4, 1.4, 3.6, 'steel', 0.25) for i in range(15)]
join('sight_rib', *rb)

# szyna: koryto na bełt, gniazda wkrętów
rail = prism('barrel', [(242.0, -10.4), (242.0, -3.9), (988.4, -3.9), (988.4, -10.4)], -4.9, 4.9, 'steel', bev=0.4)
carve(rail, cyl(5.35, 230, 1000, m='bright', seg=64))
rs = []
for x in (262, 420, 580, 740, 900):
    carve(rail, turned([(-12, 1.9), (-8.0, 1.9), (-5.4, 3.6), (-3, 3.6)], 'steel', (x, 0, 0), 22, 'Z'))
    rs.append(screw((x, 0, -5.9), (x, 0, -17), 1.7, 'bright', 1.9))
for x in (262, 420, 580, 740, 900):
    carve(gun, revolve('cut', [(-19, 1.8), (-9, 1.8)], (x, 0, 0), 'bore', seg=16, bev=0, axis='Z', close=False))
join('barrel', rail, *rs)

# strzemię linki pod głowicą
arc = [Vector((936.0 - 13.0 * math.sin(a), 17.6 * math.cos(a), -58.4 - 5.4 * math.sin(a))) for a in (math.pi * i / 24 for i in range(25))]
join('line_hook', tube('h', [Vector((937, 17.6, -47))] + arc + [Vector((937, -17.6, -47))], 2.1, 'steel', seg=14))

# --------------------------------------------------------------- mechanizm spustowy
sear = prism('sear', [(212.8, -9), (213.0, -2.2), (219.4, -2.0), (221.0, -8.6), (227, -12.6), (238, -13.4), (257, -17.4), (262, -20.4), (260, -26), (250, -26.4), (238, -27.2), (227.6, -27), (218, -19)], -4.0, 4.0, 'steel', bev=0.8, holes=((SP[0], SP[1], 2.5),))
join('sear', sear, ring([(-6.4, 5.2), (6.4, 5.2)], [(-6.4, 2.5), (6.4, 2.5)], 'steel', (SP[0], 0, SP[1]), 30, 'Y'))
turned([(-5.2, 2.6), (-4.6, 3.3), (4.6, 3.3), (5.2, 2.6)], 'bright', (260.6, 0, -29.4), 28, 'Y').name = 'roller'
blade = prism('trigger', [(228.6, -55), (230.4, -47), (237, -37.4), (250, -35.6), (255.4, -32.6), (264, -34.0), (263, -39), (254, -47), (248.6, -55), (243.8, -62.6), (241.6, -70), (243.2, -77.6), (246.8, -82.8), (243.4, -86), (237.4, -80), (231.2, -68.6)], -3.9, 3.9, 'steel', bev=1.1, holes=((TP[0], TP[1], 2.5),))
join('trigger', blade, ring([(-6.4, 5.0), (6.4, 5.0)], [(-6.4, 2.5), (6.4, 2.5)], 'steel', (TP[0], 0, TP[1]), 30, 'Y'))
for n, p in (('sear_pin', SP), ('trigger_pin', TP)):
    turned([(-12.4, 1.8), (-11.8, 2.4), (11.8, 2.4), (12.4, 1.8)], 'bright', (p[0], 0, p[1]), 24, 'Y').name = n
tube('sear_spring', coil((224.4, 0, -29), (224.4, 0, -50), 3.2, 7, 1.0, 20), 0.55, 'spring', seg=8)
tube('trigger_spring', coil((259.6, 0, -40), (259.6, 0, -51.6), 2.7, 6, 1.0, 20), 0.5, 'spring', seg=8)
PL = [(192, -0.6), (192, -13), (206, -27), (221.4, -33), (221.4, -52), (283.6, -52), (283.6, -13), (242, -11.4), (222, -10.8), (222, -0.6)]
for k, s in (('r', -1), ('l', 1)):
    p = prism('plate_' + k, PL, *sorted((s * 7.6, s * 9.8)), 'steel', bev=0, holes=((SP[0], SP[1], 2.6), (TP[0], TP[1], 2.6), (270.0, -26.0, 3.6), (206.0, -12.0, 2.2), (277.0, -39.0, 2.6), (226.4, -39.0, 2.6)))
    flat(p)
sf = [turned([(-13, 2.4), (-12.4, 3.4), (-4, 3.4), (-3.6, 2.2), (0.4, 2.2), (0.8, 3.4), (12.4, 3.4), (13, 2.4)], 'steel', (270, 0, -26), 28, 'Y'),
      revolve('m', [(9.6, 3.42), (9.6, 3.6), (11.2, 3.6), (11.2, 3.42)], (270, 0, -26), 'hull', seg=28, bev=0, axis='Y')]
join('safety', *sf)
join('safety_detent', tube('k', coil((270, 0, -33), (270, 0, -45), 1.9, 6, 1.0, 16), 0.42, 'spring', seg=7), turned([(-32.8, 0.9), (-32.2, 1.7), (-31.3, 2.0), (-30.4, 1.7), (-29.8, 0.9)], 'bright', (270, 0, 0), 20, 'Z'))
hs = []
for x in (226.4, 277.0):
    hs.append(carve(turned([(-23.6, 3.4), (-23.0, 4.0), (-20.6, 4.0), (-20.4, 2.4), (14, 2.4)] + [(14.6 + 0.8 * i, 2.4 - (0.5 if i % 2 else 0)) for i in range(11)] + [(23.2, 1.8)], 'steel', (x, 0, -39), 24, 'Y'),
                    block(x - 0.6, x + 0.6, -30, -22.4, -50, -30, 'steel')))
join('housing_screws', *hs)

# --------------------------------------------------------------- wnętrze kołowrotka i linka
Y = (RC[0], 0, RC[1])
thr = [(13.4 + 0.75 * i, 3.9 - (0.6 if i % 2 else 0)) for i in range(9)]
ax = turned([(-y, r) for y, r in thr[::-1]] + [(-13, 3.9), (13, 3.9)] + thr, 'bright', Y, 28, 'Y')
nuts = [ring([(y - 1.6, 6.6), (y + 1.6, 6.6)], [(y - 1.6, 3.7), (y + 1.6, 3.7)], 'steel', Y, 6, 'Y') for y in (-18.0, 18.0)]
join('reel_axle', ax, *nuts)
join('drag_washers', *[ring([(1.0 + 1.5 * i, r), (2.3 + 1.5 * i, r)], [(1.0 + 1.5 * i, 4.4), (2.3 + 1.5 * i, 4.4)], m, Y, 40, 'Y') for i, (r, m) in enumerate(((11.6, 'brass'), (11.0, 'paint'), (11.6, 'steel'), (11.0, 'paint'), (11.6, 'brass'), (11.0, 'paint'), (11.6, 'steel')))])
tube('drag_spring', coil((RC[0], -6.8, RC[1]), (RC[0], 0.6, RC[1]), 7.4, 3.6, 0.8, 26), 0.95, 'spring', seg=10)
tt = 18
saw = []
for i in range(tt):
    a = 2 * math.pi * i / tt
    saw += [(RC[0] + 9.2 * math.cos(a), RC[1] + 9.2 * math.sin(a)), (RC[0] + 11.9 * math.cos(a + 0.05), RC[1] + 11.9 * math.sin(a + 0.05))]
prism('ratchet', saw, -10.6, -7.8, 'steel', bev=0.2, holes=((RC[0], RC[1], 4.4),))
for k, s in (('r', -1), ('l', 1)):
    ring([(s * 11.2, 12.2), (s * 13.0, 12.2), (s * 13.0, 9.0), (s * 16.4, 9.0)], [(s * 11.2, 4.3), (s * 13.0, 4.3), (s * 13.0, 4.3), (s * 16.4, 4.3)], 'brass', Y, 40, 'Y').name = 'bushing_' + k
A, B = Vector((371.0, 0, -113.4)), Vector((902.0, 0, -61.6))
d = (B - A).normalized()
ln = [tube('l', [A.lerp(B, i / 30) for i in range(31)], 1.25, 'cord', seg=10)]
eye = [B + d * (6.0 - 6.0 * math.cos(a)) + Vector((0, 0, 3.4 * math.sin(a))) for a in (2 * math.pi * i / 20 for i in range(21))]
ln += [tube('e', eye, 1.0, 'cord', seg=8), tube('w', coil(B - d * 16, B + d * 0.5, 1.75, 11, 0.5, 14), 0.75, 'cord', seg=6)]
join('line', *ln)
sw = [ring([(914.0, 2.2), (915, 3.0), (921, 3.0), (922, 2.2)], [(914, 0.4), (922, 0.4)], 'brass', (0, 0, -60.2), 24)]
for x0, x1, h in ((902.6, 914.6, 3.0), (921.4, 936.6, 3.4)):
    n = 28
    sw.append(tube('o', [Vector(((x0 + x1) / 2 + (x1 - x0) / 2 * math.cos(a), 0.0, -60.2 + h * math.sin(a))) for a in (2 * math.pi * i / n for i in range(n + 1))], 0.8, 'steel', seg=8))
join('swivel', *sw)

# --------------------------------------------------------------- cięgna


def bands(name, *runs):
    out = []
    for path, r in runs:
        out.append(tube('b', path, r, 'latex', seg=22))
        for p, q in ((path[0], path[4]), (path[-1], path[-5])):  # koniec związany sznurkiem na trzpieniu drutu
            v = (q - p).normalized()
            out.append(tube('t', coil(p + v * 5.4, p + v * 10.6, r + 0.35, 4.4, 0.3, 22), 0.85, 'cord', seg=7))
            k = turned([(-3.4, r * 0.55), (-2.6, r * 0.86), (0.6, r * 1.06), (2.6, r * 1.08), (4.8, r * 0.98)], 'latex', seg=26)
            k.data.transform(Matrix.Translation(p) @ v.to_track_quat('X', 'Z').to_matrix().to_4x4())
            out.append(k)
    return join(name, *out)


bands('band_upper', (loop(UPPER), RB))
bands('band_lower', (loop(LOWER), RB))
bands('band_double', (loop(UPPER, cx=-4.0), 6.0), (loop(UPPER, dy=13.4, dz=5.0, cx=6.6), 6.0))

# --------------------------------------------------------------- groty i zapasowy bełt
tip = close(flaps(weld(base['tip'])))
carve(tip, cyl(3.5, 1035, 1056, m='bore', seg=24))
tip.name = 'tip'
barb = load(os.path.join(ART, "gunpart_c6_tether.glb"), OFF, 'ext_c6_tether')['body']
shed(barb, lambda a, lo, hi: a < 1000)
barb = close(flaps(weld(barb)))
barb.name = 'tip_barbed'
barb.data.transform(Matrix.Translation((0, 0.2, 3.4)))
carve(barb, cyl(3.5, 1035, 1056, m='bore', seg=24))
ZS = -61.6
t2 = copy(tip)
t2.data.transform(Matrix.Translation((900 - 1040, 0, ZS)))
s2 = [t2, turned([(398, 3.0), (399, 4.6), (900.4, 4.9)], 'steel', (0, 0, ZS), 32), turned([(405, 5.6), (406, 6.4), (416, 6.4), (417, 5.6)], 'steel', (0, 0, ZS), 32)]
join('spare_bolt', *s2)
cl = []
for x in (450.0, 800.0):
    c = plate('c', [(-9.6, -54.6), (-9.6, -62), (-7.4, -66.4), (-5.0, -67.4), (5.0, -67.4), (7.4, -66.4), (9.6, -62), (9.6, -54.6)], x, x + 17, 'steel', bev=0.5)
    carve(c, plate('cut', [(-7.6, -56.6), (-7.6, -62), (-5.2, -65.4), (5.2, -65.4), (7.6, -62), (7.6, -56.6)], x - 2, x + 19, 'steel', bev=0))
    cl.append(c)
for i, c in enumerate(cl):
    c.name = 'clip_%d' % (i + 1)

for o in [o for o in bpy.data.objects if o.type == 'MESH' and any(m.name.startswith('ext') for m in o.data.materials)]:
    shed(o, lambda a, lo, hi: a < 60)
    smooth(o)
make_tools(260, 1.0)

# --------------------------------------------------------------- układ widoku (mm; x wzdłuż broni, y w górę)
W = {"with": "frame"}
H = {"with": "harpoon"}
B_ = {"with": "band_lower"}
T = {"with": "housing"}
R = {"with": "reel"}

LAYOUT = {
    "key": "ciegno6",
    "origin": [170.0, 150.0],
    "bore": [230.0, 1040.0], "muzzle": 1110.0,                   # gniazdo bełtu i grot (osad)
    "lips": [344.0, -92.0],
    "tag_scale": 0.82, "tool_scale": 1.6,
    "view": [-45.0, -378.0, 1145.0, 330.0], "field_view": [-30.0, -350.0, 1180.0, 330.0], "swap_view": [740.0, -200.0, 1300.0, 135.0],
    "action": {"parts": ["harpoon", "tip", "tip_barbed"], "travel": 46.0, "spring": "", "forward": True,
               "check": [[0.1, "strip_click", 8, -7.0], [0.45, "mech_bolt_fwd", 3, -9.0], [0.78, "dry_fire", 0, -10.0]]},
    "work": [["rag", "harpoon"], ["brush", "barrel"], ["brush", "sear"], ["brush", "reel"], ["rag", "frame"]],
    "oil": ["barrel", "sear", "reel_axle"],
    "field_work": [["rag", "harpoon"], ["brush", "reel"], ["rag", "frame"]],
    "field_oil": ["housing", "reel"],
    "swap": {"kind": "screw", "part": "tip", "frame": [-20.0, 0.0], "old": [60.0, -112.0], "new": [70.0, 56.0], "gone": -230.0, "out": {}},
    # wymiana w pozostałych gniazdach (strip_slot.gd): drugi bełt w klipsach pod łożem — nic nie schodzi; guma zsuwa się z głowicy do przodu
    "swaps": {
        "feed": {"kind": "rail", "part": "spare_bolt", "view": [250.0, -330.0, 1120.0, 70.0], "dir": [0.0, -44.0], "old": [0.0, -110.0], "new": [0.0, -110.0],
                 "come": [860.0, 0.0], "gone": [860.0, 0.0], "tags": {"spare_bolt": [0, -40]}},
        "action": {"kind": "draw", "part": "band_upper", "view": [620.0, -270.0, 1420.0, 170.0], "dir": [240.0, 0.0], "tilt": 62, "old": [190.0, -120.0], "new": [310.0, 26.0],
                   "gone": [0.0, -330.0], "come": [560.0, 0.0], "out": {"harpoon": [50.0, 104.0], "tip": [50.0, 104.0], "tip_barbed": [50.0, 104.0]},
                   "tags": {"band_upper": [-180, -10], "band_double": [212, -16]}},
    },
    "parts": {
        # --- góra: bełt, szyna, druty
        "harpoon": P((553.0, 287.0), "HARPOON", (0, 24), 2, soot=0.8, field=[620.0, 276.0], ftag=[0, 34]),
        "tip": P((1062.0, 284.0), "HARPOON TIP", (0, 30), 1, soot=0.6, stag=[0, 40], **H),
        "barrel": P((500.0, 238.0), "GUIDE RAIL", (0, 29), 9, soot=0.7, wear="barrel", **W),
        "hoop": P((905.0, 238.0), "SHAFT GUIDE", (0, 26), 8, 60, **W),
        "line_hook": P((962.0, 236.0), "LINE HOOK", (0, -26), 10, 60, **W),
        "head_pins": P((1088.0, 186.0), "HEAD PINS", (10, -20), 12, 35, **W),
        "wire_r": P((250.0, 188.0), "BAND WIRES", (-60, 24), 5, **B_),
        "wire_l": P((730.0, 188.0), "", (0, 0), 5, twin="wire_r", **B_),
        "post_r": P((1000.0, 184.0), "WIRE POSTS", (-32, -20), 6, 60, **B_),
        "post_l": P((1036.0, 184.0), "", (0, 0), 6, -60, twin="post_r", **B_),
        # --- oś broni
        "butt_pad": P((2.0, 100.0), "BUTT PAD", (18, 60), 40, **W),
        "stock": P((74.0, 100.0), "STOCK", (0, 58), 39, **W),
        "frame": P((558.0, 100.0), "STOCK BEAM", (0, 46), 0, soot=0.5, field=[580.0, 110.0], ftag=[-160, 60], rub=[60.0, 0.0, 220.0, 10.0]),
        "head": P((1042.0, 100.0), "BAND HEAD", (0, 46), 11, **W),
        "band_upper": P((1000.0, 16.0), "RUBBER BANDS", (10, -4), 3, tilt=62, **B_),
        "band_lower": P((1000.0, -88.0), "RUBBER BANDS", (10, -4), 4, tilt=62, wear="springs", field=[900.0, -40.0], ftag=[60, -80]),
        # --- mechanizm spustowy
        "stock_bolt": P((66.0, 24.0), "STOCK BOLT", (0, -20), 38, **W),
        "butt_screws": P((-22.0, 24.0), "PAD SCREWS", (0, -42), 41, **W),
        "sight_rib": P((172.0, 26.0), "SIGHT RIB", (0, 20), 13, 25, **W),
        "ribs_screws": P((224.0, 20.0), "RIB SCREWS", (0, -24), 14, **W),
        "socket": P((290.0, 26.0), "SHAFT SOCKET", (0, 22), 15, soot=0.6, **W),
        "plate_r": P((160.0, -46.0), "MECHANISM PLATES", (10, -36), 24, **T),
        "plate_l": P((262.0, -46.0), "", (0, 0), 24, twin="plate_r", **T),
        "sear": P((380.0, 24.0), "SEAR", (0, 24), 25, soot=0.9, **T),
        "roller": P((446.0, 24.0), "ROLLER", (0, 20), 26, 60, **T),
        "sear_spring": P((500.0, 18.0), "SEAR SPRING", (0, -24), 27, **T),
        "sear_pin": P((352.0, -36.0), "SEAR PIN", (0, -18), 23, 70, **T),
        "trigger": P((566.0, 4.0), "TRIGGER", (0, 42), 28, **T),
        "trigger_spring": P((454.0, -38.0), "TRIGGER SPRING", (0, -22), 29, **T),
        "trigger_pin": P((640.0, 24.0), "TRIGGER PIN", (0, 20), 23, 70, **T),
        "safety": P((722.0, 24.0), "SAFETY", (0, 22), 30, 70, **T),
        "safety_detent": P((796.0, 22.0), "DETENT", (0, 22), 31, **T),
        "housing": P((574.0, -84.0), "TRIGGER HOUSING", (0, 30), 22, soot=0.4, field=[240.0, -170.0], ftag=[0, -70]),
        "housing_screws": P((638.0, -34.0), "HOUSING SCREWS", (-16, 24), 21, 35, **T),
        "guard": P((574.0, -146.0), "TRIGGER GUARD", (0, -34), 20, **T),
        "guard_screw": P((470.0, -100.0), "GUARD SCREW", (0, -22), 19, **T),
        # --- chwyt
        "grip": P((36.0, -150.0), "PISTOL GRIP", (0, -84), 35, **W),
        "grip_screw": P((122.0, -150.0), "GRIP SCREW", (0, -56), 34, **W),
        "grip_nut": P((200.0, -150.0), "GRIP NUT", (0, 18), 36, 50, **W),
        # --- kołowrotek
        "line": P((398.0, -236.0), "REEL LINE", (-60, 24), 15, **R),
        "swivel": P((780.0, -236.0), "SWIVEL", (0, -18), 14, **R),
        "reel_foot": P((738.0, -82.0), "REEL FOOT", (0, 20), 17, **R),
        "foot_screws": P((738.0, -34.0), "FOOT SCREWS", (8, 26), 16, **R),
        "crank": P((640.0, -160.0), "CRANK", (0, -40), 17, 25, **R),
        "reel": P((738.0, -160.0), "REEL DRUM", (0, -52), 16, soot=0.5, field=[480.0, -200.0], ftag=[-90, -40]),
        "bushing_r": P((812.0, -160.0), "BUSHINGS", (15, -32), 18, 60, **R),
        "bushing_l": P((842.0, -160.0), "", (0, 0), 18, -60, twin="bushing_r", **R),
        "ratchet": P((880.0, -164.0), "RATCHET", (0, 25), 19, 30, **R),
        "drag_spring": P((938.0, -164.0), "DRAG SPRING", (0, -30), 20, 60, **R),
        "drag_washers": P((1000.0, -164.0), "DRAG WASHERS", (0, 25), 21, 55, **R),
        "reel_axle": P((1058.0, -164.0), "REEL AXLE", (0, -30), 22, 60, soot=0.5, **R),
        # --- części z montażu
        "tip_barbed": P((1062.0, 268.0), "HARPOON TIP", (2, -56), 1, opt="c6_tether", base="tip", soot=0.6, stag=[0, 54], **H),
        "band_double": P((1000.0, 16.0), "RUBBER BANDS", (10, -4), 3, opt="c6_bands", base="band_upper", tilt=62, **B_),
        "spare_bolt": P((500.0, -284.0), "HARPOON", (0, 24), 7, opt="c6_twin", base="", soot=0.4, **W),
        "clip_1": P((140.0, -290.0), "BOLT CLIPS", (20, -24), 8, 35, opt="c6_twin", base="", piece=True, **W),
        "clip_2": P((180.0, -290.0), "", (0, 0), 8, 35, opt="c6_twin", base="", piece=True, twin="clip_1", **W),
    },
}
