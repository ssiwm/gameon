"""SPECTER-1 (karabin szynowy: siedem uzwojeń na rurze z tekstolitu, bateria ośmiu kondensatorów) w częściach (gun_strip.py): cięcia modelu
`gun_widmo1.glb`, części z montażu i wnętrze z kodu.

Podzespoły modelu gry (korpus, uzwojenia, bateria) są zamkniętymi powłokami — części powstają działaniami na bryłach (`gun_strip_solid.py`).
Z kodu: rura z szynami, komora z podajnikiem pocisków, elektronika (przetwornica, płytka, tyrystor, opornik, bezpiecznik, akumulator), puszki
kondensatorów i szyna zbiorcza. „Lufa” tej broni to rura z szynami: przy wymianie najpierw zjeżdżają z niej uzwojenia (`slip`), potem wychodzi z komory.
Układ pracy jak GUNS["widmo1"] w gun_meshy.py: x = 0 przy stopce kolby; prawy bok broni (gałka ładowania) to y < 0."""
import random

from gun_strip_solid import *

OFF = Vector((322, 0, -145))
MUZ = 1150.0
ZT, RT = 1.4, 24.4                                               # oś i promień rury (model: 23,5 w bok, 24,6 w pionie)
X, Z = (1, 0, 0), (0, 0, 1)
COILS = [674.5 + 56.45 * i for i in range(7)]
CANS = [(463.0 + 40.3 * i, s * 23.4) for i in range(4) for s in (-1, 1)]
FAR = 200.0


def hull(name, pts, y0, y1, m='bore'):
    return prism(name, pts, y0, y1, m, bev=0)


def post(r, z0, z1, x, y, m='bore', seg=40):
    """Walec pionowy."""
    return revolve('cut', [(z0, r), (z1, r)], (x, y, 0), m, seg=seg, bev=0, axis='Z', close=False)


def box(name, x0, x1, y0, y1, z0, z1, m, bev=0.5):
    return prism(name, [(x0, z0), (x0, z1), (x1, z1), (x1, z0)], y0, y1, m, bev=bev)


# --------------------------------------------------------------- bryły zewnętrzne z modelu gry
base = load(os.path.join(ART, "fp", "gun_widmo1.glb"), OFF)
gun, pack, mag = (close(unwall(base[k])) for k in ('body', 'coils', 'mag'))
drop(base['trigger'])                                            # język z modelu ma dziury i zadzior — nowy powstaje niżej
gun.name = 'frame'

# przód: tarcza i nakrętka wylotu
front = take(gun, 'brake', block(1040, 1160, -FAR, FAR, -FAR, FAR, 'steel'))
drop(take(front, 'junk', block(1030, 1061.8, -FAR, FAR, -FAR, FAR, 'steel')))
shield = take(front, 'shield', block(1050, 1071.0, -FAR, FAR, -FAR, FAR, 'steel'))
carve(shield, cyl(19.9, 1050, 1080, ZT, m='steel'))
brake = carve(front, cyl(19.9, 1060, 1090.5, ZT, m='steel'), cyl(9.6, 1085, 1160, ZT, m='steel'))
brake.name = 'brake'

# rura modelu zostaje z kodu; kołnierz przy komorze to nakrętka rury
nut = take(gun, 'barrel_nut', cyl(29.6, 575.4, 588.4, ZT, m='steel'))
carve(nut, cyl(RT + 0.1, 560, 600, ZT, m='park'))
drop(take(gun, 'junk', cyl(25.6, 575.2, 640, ZT)))
wood = take(gun, 'handguard', block(674.6, 871, -40, 40, -95, -41.6, 'wood'))
ahead = take(gun, 'harness', block(575.6, 1040, -60, 60, -95, 60, 'copper'))
carve(ahead, block(575, 700, -9, 9, 29.0, 60, 'copper'), block(674.5, 1040, -40, 40, -95, 60, 'copper'))
low = take(gun, 'low', join('cut', block(440, 576, 4.8, 40, -70, -49.2, 'copper'), block(440, 576, -40, -4.8, -70, -49.2, 'copper')))

# tył: kolba, stopka, poduszka, gałka żerdzi
stock = take(gun, 'stock', hull('cut', [(-5, -150), (-5, 60), (272, 60), (272, 21), (281.0, 21), (281.0, -60), (268, -80), (268, -150)], -40, 40, 'steel'), 'park')
butt = take(stock, 'buttplate', block(-10, 38.4, -40, 40, -150, 60, 'paint'), 'steel')
cheek = take(stock, 'cheek', carve(block(84, 226, -30, 30, -30, 50, 'wood'), block(80, 230, -30, 30, -40, 3.0, 'wood'), cyl(10.8, 80, 230, -0.9, m='steel')), 'steel')
button = take(gun, 'button', cyl(7.8, 265, 290.6, 36.0, m='steel'), 'park')
grip = take(gun, 'grip', block(284, 372, -30, 30, -180, -47.7, 'paint'), 'park')
guard = take(gun, 'guard', block(371, 435.6, -13, 13, -92, -47.7, 'steel'), 'park')
stub = take(guard, 'stub', block(378.5, 412, -9, 9, -64, -40, 'steel'))
drop(stub)
shed(guard, lambda a, lo, hi: a < 60 or lo.x > 378 and hi.x < 428)
bracket = take(gun, 'bracket', block(435.6, 575.6, -30, 30, -70, -48.9, 'park'))
rail = take(gun, 'top_rail', block(385, 531, -20, 20, 48.6, 64, 'park'))
handle = take(gun, 'handle', block(516.4, 560, -75, -27.2, 14, 50, 'steel'), 'park')
cover = take(gun, 'cover', hull('cut', [(290.8, 0.6), (437.6, 0.6), (441.4, 21.7), (577, 21.7), (577, 60), (290.8, 60)], -40, 40, 'park'))
plate_ = take(gun, 'nameplate', block(462.4, 536.6, -45, -30.7, -26, 14.6, 'brass'), 'park')
side = take(gun, 'side_plate', block(428.2, 576, -45, -26.7, -60, 21.8, 'park'))

# blachy: pokrywa od spodu i skrzynka komory są puste w środku
carve(cover, block(293.4, 572.4, -23.4, 23.4, -5, 45.4, 'paint'), block(455, 536, -40, -20, 27.0, 34.4, 'paint'))
carve(gun, block(284.4, 427.0, -20.0, 20.0, -43.6, 40, 'paint'), block(425, 571.6, -23.6, 23.6, -45.6, 40, 'paint'), cyl(RT + 0.2, 565, 580, ZT, m='paint'),
      block(388, 412, -4.4, 4.4, -60, -40, 'paint'),
      prism('cut', [(446, -30), (454, -38), (548, -38), (556, -30), (556, 8), (548, 16), (454, 16), (446, 8)], -40, -20, 'paint', bev=0))
gun.name = 'frame'
shed(gun, lambda a, lo, hi: a < 260)

# --------------------------------------------------------------- bateria: koryto z modelu, puszki z kodu
wires = take(mag, 'wires', join('cut', block(440, 640, 4.7, 40, -76.4, -50, 'copper'), block(440, 640, -40, -4.7, -76.4, -50, 'copper'), block(601.4, 640, -4.7, 4.7, -90, -50, 'copper')))
hook = take(mag, 'hook', block(425, 435.6, -13, 13, -90, -50, 'steel'))
guard = join('guard', guard, hook)
strap = take(mag, 'strap', carve(block(420, 630, -60, 60, -133.2, -112.4, 'steel'), block(436.2, 608.8, -38.2, 38.2, -140, -100, 'steel')), 'park')
for x, y in CANS:
    carve(mag, post(20.35, -166.6, -60, x, y, 'park'))
    carve(strap, post(20.35, -166.6, -60, x, y, 'park'))
crate = join('mag_tube', mag, bracket)
shed(crate, lambda a, lo, hi: a < 700)
harness = join('harness', ahead, low, wires)
shed(harness, lambda a, lo, hi: a < 60 or hi.x < 455)


def can(name, x, y):
    """Kondensator: puszka z wywiniętym brzegiem, dekiel z bakelitu, dwie śruby i pasek biegunowości."""
    s = 1 if y > 0 else -1
    body = revolve('b', [(-165.8, 0.5), (-165.8, 17.6), (-164.4, 19.6), (-92.4, 19.6), (-90.6, 18.2), (-88.4, 18.2), (-86.6, 19.6), (-81.2, 19.6), (-79.8, 18.6), (-79.8, 17.0), (-81.4, 16.8), (-81.4, 0.5)],
                   (x, y, 0), 'blue', seg=48, bev=0, axis='Z', close=False)
    lid = revolve('l', [(-81.6, 0.5), (-81.6, 16.7), (-80.6, 16.7), (-80.4, 15.6), (-80.4, 0.5)], (x, y, 0), 'paint', seg=36, bev=0, axis='Z', close=False)
    out = [body, lid]
    for dx in (-7.2, 7.2):
        out.append(revolve('t', [(-80.8, 0.4), (-80.8, 4.6), (-78.6, 4.6), (-78.4, 3.0), (-75.0, 3.0), (-74.6, 2.4), (-74.6, 0.4)], (x + dx, y, 0), 'brass', seg=18, bev=0, axis='Z', close=False))
    n = 5
    a0 = -s * math.radians(90) - 0.16
    strip = [(20.0 * math.cos(a0 + 0.32 * i / n), 20.0 * math.sin(a0 + 0.32 * i / n)) for i in range(n + 1)]
    strip += [(18.9 * math.cos(a0 + 0.32 * i / n), 18.9 * math.sin(a0 + 0.32 * i / n)) for i in range(n, -1, -1)]
    bm = bmesh.new()
    lo, hi = [[bm.verts.new((x + p, y - q, z)) for p, q in strip] for z in (-160.0, -97.0)]
    bm.faces.new(lo)
    bm.faces.new(hi)
    for i in range(len(strip)):
        j = (i + 1) % len(strip)
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    out.append(obj('s', bm, 'ceramic'))
    return join(name, *out)


for i, (x, y) in enumerate(CANS):
    can('cap_%d' % (i + 1), x, y)

# --------------------------------------------------------------- uzwojenia: każde osobno, z puszką złącza na górze
for i, x in enumerate(COILS):
    c = take(pack, 'coil_%d' % (i + 1), block(x - 20.6, x + 20.6, -60, 60, -39.6, 70, 'paint'))
    carve(c, cyl(26.2, x - 40, x + 40, ZT, m='textolite'))
    shed(c, lambda a, lo, hi: a < 120)
drop(pack)

# --------------------------------------------------------------- rura, szyny, wylot
bar = tube_x('barrel', [(522, 22.6), (523.4, RT - 0.4), (524, RT), (1060.6, RT), (1061.4, 19.4)] + thread(1062, 1088, 19.4, 2.0, 1.0) + [(1089.6, 18.2)],
             [(522, 15.4), (1089.6, 15.4)], 'textolite', z=ZT, seg=72, bev=0)
for x in (534, 566):                                             # obejmy styków przy zamku
    bar = join('barrel', bar, tube_x('ring', [(x - 4, RT + 1.0), (x + 4, RT + 1.0)], [(x - 4, RT - 0.4), (x + 4, RT - 0.4)], 'brass', z=ZT, seg=56, bev=0.3))


def inner_rail(name, s, m, h=8.4, bev=0.6):
    """Szyna w rurze: miedziany płaskownik z rowkiem bieżnym i otworami śrub na końcach."""
    a = [(s * 6.0, -h), (s * 13.0, -h + 1.0), (s * 13.0, h - 1.0), (s * 6.0, h), (s * 6.0, 3.6), (s * 7.4, 2.4), (s * 7.4, -2.4), (s * 6.0, -3.6)]
    o = plate(name, [(y, z + ZT) for y, z in (a if s > 0 else a[::-1])], 516, 1086, m, bev=bev)
    for x in (524, 1078):
        carve(o, cross(2.2, x, ZT, 30, 'bore', 18))
    return o


rail_l, rail_r = inner_rail('rail_l', 1, 'busbar'), inner_rail('rail_r', -1, 'busbar')

# --------------------------------------------------------------- komora: zamek, styki, podajnik, pociski
SX = 446.0                                                       # tył pocisku w łódce
br = box('breech', 499, 521, -21, 21, -20, 22, 'steel', 1.2)
carve(br, cyl(6.4, 480, 540, ZT, m='steel'))
for y in (-14.5, 14.5):
    for z in (-14, 16):
        br = join('breech', br, revolve('b', [(520.4, 0.5), (520.4, 3.4), (523.6, 3.4), (523.8, 2.8), (523.8, 0.5)], (0, y, z), 'bright', seg=6, bev=0, close=False))
jaws = []
for s in (-1, 1):
    jaws.append(prism('jaw', [(502, -9), (502, 12), (516, 12), (516, -9)], *sorted((s * 21.2, s * 23.2)), 'busbar', bev=0.4, holes=((509, 6, 2.2), (509, -3, 2.2))))
    jaws.append(prism('lug', [(486, -4), (486, 7), (503, 7), (503, -4)], *sorted((s * 21.2, s * 23.2)), 'busbar', bev=0.4, holes=((491, 1.5, 2.6),)))
jaws.append(box('bridge', 487, 501.6, -21.4, 21.4, 23.2, 25.2, 'ceramic', 0.4))
for s in (-1, 1):
    jaws.append(box('leg', 488, 500, *sorted((s * 20.6, s * 22.4)), 5.0, 25.0, 'ceramic', 0.4))
finish(br, 0.5)
join('contacts', *jaws)
ram = revolve('rammer', [(392, 3.0), (392, 7.4), (393, 8.0), (428, 8.0), (429, 6.0), (482, 6.0), (483, 5.0), (496, 5.0), (497, 4.2), (497, 0.5)], (0, 0, ZT), 'bright', seg=40, bev=0.2, close=False)
tip = revolve('tip', [(488, 5.05), (488, 5.5), (495, 5.5), (495, 5.05)], (0, 0, ZT), 'ceramic', seg=36, bev=0)
arm = prism('arm', [(396, 4), (396, 30), (402, 35.6), (424, 35.6), (424, 4)], -4.0, 4.0, 'steel', bev=0, holes=((410, 36.0 - 9.0, 3.0),))
smooth(arm, 30)
finger = box('finger', 402, 420, -22.0, -3.0, 27.4, 34.0, 'steel', 0.8)
join('rammer', ram, tip, arm, finger)
join('handle', handle, box('bar', 424, 530, -27.0, -22.4, 27.6, 34.0, 'steel', 0.6), box('claw', 420.6, 427, -26.0, -14.0, 27.6, 34.0, 'steel', 0.6))
rod = revolve('rod', [(286, 6.4), (289, 6.4), (290, 3.4), (560, 3.4), (561.4, 2.4), (561.4, 0.5)], (0, 0, 40.0 - 0.6), 'steel', seg=28, bev=0.2, close=False)
rod.data.transform(Matrix.Translation((0, 0, -3.4)))
join('recoil_guide', button, rod)
tube('recoil_spring', coil((291, 0, 36.0), (395, 0, 36.0), 5.9, 22, 1.5, 20), 0.8, 'spring', seg=10)


def slug(name, z):
    """Pocisk: stalowa strzałka w dzielonym sabocie z aluminium, miedziana zwora z tyłu."""
    dart = revolve('d', [(8, 2.0), (38, 2.0), (39, 2.3), (44, 2.0), (52, 0.3)], (SX, 0, z), 'bright', seg=20, bev=0, close=False)
    sab = revolve('s', [(4.6, 0.5), (4.6, 3.9), (18, 3.9), (19, 2.9), (27, 2.9), (28, 3.9), (35, 3.9), (37.6, 2.2)], (SX, 0, z), 'follower', seg=28, bev=0, close=False)
    arm_ = revolve('a', [(0, 0.4), (0, 3.4), (0.6, 4.0), (4.2, 4.0), (4.6, 3.6)], (SX, 0, z), 'copper', seg=28, bev=0, close=False)
    return join(name, dart, sab, arm_)


PITCH = 8.5
for i in range(5):
    slug('cartridge' if i == 0 else 'cartridge_%d' % (i + 1), ZT - 9.4 - PITCH * i)
z0, z1 = -44.6, -3.6
sh = box('slug_clip', SX - 3.4, SX + 55, -5.6, 5.6, z0, z1, 'follower', 0)
carve(sh, block(SX - 1.8, SX + 53.4, -4.3, 4.3, z0 + 1.4, 20, 'follower'))
for k in range(4):
    carve(sh, cross(2.1, SX + 26, z0 + 8 + 8.5 * k, 12, 'follower', 18))
smooth(sh, 30)
fol = box('follower', SX - 1.2, SX + 52.6, -4.1, 4.1, z0 + 1.8, z0 + 3.2, 'follower', 0.3)
fol = join('follower', fol, box('leg', SX + 4, SX + 7, -4.0, 4.0, z0 + 1.5, z0 + 2.4, 'follower', 0.2))
zig = [Vector((SX + 6 + (40 if k % 2 else 0), 0, z0 + 1.5 + 0.55 * k)) for k in range(6)]
spring = tube('clip_spring', zig, 0.45, 'spring', seg=8)
spring.data.transform(Matrix.Translation((0, 0, 0)))

# --------------------------------------------------------------- elektronika w tylnej części komory
core = [box('core', 292, 336, -15, 15, -40, -2, 'blued', 0.5)]
for x0, x1 in ((299, 307), (321, 329)):
    carve(core[0], block(x0, x1, -20, 20, -33, -9, 'blued'))
for k in range(9):                                               # pakiet blach
    core.append(box('lam', 291.7, 336.3, -14.4 + 3.4 * k, -13.7 + 3.4 * k, -40.3, -1.7, 'steel', 0))
w = []
for k in range(7):
    z = -31.4 + 3.4 * k
    w += [Vector((p, q, z + 0.85 * j)) for j, (p, q) in enumerate(((303, -18), (325, -18), (325, 18), (303, 18)))]
core.append(tube('coil', w, 1.7, 'copper', seg=8))
core.append(tube('coil', [p + Vector((0, 0, 1.7)) for p in w[:-2]], 1.5, 'copper', seg=8))
core += [box('lug', 296, 304, -18.6, -15, -8.0, -3.6, 'ceramic', 0.3), box('lug', 324, 332, -18.6, -15, -8.0, -3.6, 'ceramic', 0.3)]
for x in (300, 328):
    core.append(revolve('s', [(-20.4, 0.4), (-20.4, 2.2), (-18.4, 2.2), (-18.4, 0.4)], (x, 0, -5.8), 'brass', seg=14, bev=0, axis='Y', close=False))
join('transformer', *core)

rng = random.Random(87)
pcb = box('pcb', 342, 424, -1.0, 1.0, -41, -2, 'textolite', 0.2)
for x, z in ((345.5, -37.5), (420.5, -37.5), (345.5, -5.5), (420.5, -5.5)):
    carve(pcb, cross(1.7, x, z, 6, 'brass', 16))
el = [finish(pcb, 0.15)]
for k in range(5):                                               # ścieżki
    z = -38 + 7.6 * k + rng.uniform(-1, 1)
    x = 350 + rng.uniform(0, 14)
    el.append(box('t', x, x + rng.uniform(26, 50), -1.25, -0.9, z, z + 0.9, 'copper', 0))
for k in range(9):                                               # oporniki
    x, z = 352 + 7.0 * k, -12.0 if k % 2 else -9.0
    el.append(revolve('r', [(-3.6, 0.3), (-3.6, 1.3), (-2.6, 1.6), (2.6, 1.6), (3.6, 1.3), (3.6, 0.3)], (x, -3.0, z), 'hull' if k % 3 else 'can', seg=14, bev=0, axis='Z', close=False))
for x, z in ((356, -23), (370, -24), (384, -22)):                # tranzystory w metalowych kapeluszach
    el.append(revolve('q', [(-7.2, 0.3), (-7.2, 3.9), (-6.6, 4.4), (-1.9, 4.4), (-1.9, 5.2), (-1.0, 5.2)], (x, 0, z), 'bright', seg=26, bev=0, axis='Y', close=False))
for x, z in ((396, -24), (410, -24)):                            # układy scalone
    el.append(box('ic', x - 4, x + 4, -4.6, -1.4, z - 9, z + 9, 'paint', 0.3))
    el += [box('leg', x + s * 4.6 - 0.5, x + s * 4.6 + 0.5, -2.6, -0.6, z - 8 + 2.6 * j, z - 7 + 2.6 * j, 'bright', 0) for s in (-1, 1) for j in range(7)]
for x in (352, 362, 374):                                        # małe elektrolity
    el.append(revolve('c', [(-39.6, 0.3), (-39.6, 3.6), (-33.6, 3.6), (-33.0, 3.0), (-33.0, 0.3)], (x, -5.0, 0), 'blue', seg=22, bev=0, axis='Z', close=False))
el.append(box('conn', 384, 418, -7.0, -1.2, -40, -35.6, 'ceramic', 0.4))
el += [box('pin', 387 + 5.0 * j, 388.6 + 5.0 * j, -9.4, -6.8, -38.6, -37.0, 'brass', 0) for j in range(6)]
board = join('board', *el)
move(Vector((0, -11.0, 0)), board)

th = [revolve('t', [(0, 0.4), (0, 9.6), (4.6, 9.6), (4.8, 8.4), (6, 8.4), (6.4, 7.6), (7.6, 7.6), (8, 8.4), (9.6, 8.4), (10, 7.6), (11.2, 7.6), (11.6, 8.2), (15, 7.4), (15.4, 4.0), (18.6, 4.0), (19, 3.0), (19, 0.4)],
              (0, 0, 0), 'ceramic', seg=40, bev=0, axis='X', close=False),
      revolve('h', [(-4.4, 0.4), (-4.4, 11.0), (0.2, 11.0), (0.2, 0.4)], (0, 0, 0), 'brass', seg=6, bev=0, close=False),
      revolve('s', [(-19, 0.4), (-19, 3.2)] + [(x, r) for x, r in thread(-18.4, -5.4, 3.8, 1.5, 0.6)] + [(-4.4, 3.8), (-4.4, 0.4)], (0, 0, 0), 'steel', seg=22, bev=0, close=False)]
th.append(tube('w', [Vector((18, 0, 0)), Vector((24, 0, 1)), Vector((31, 0, 5)), Vector((37, 0, 11)), Vector((40, 0, 18))], 2.6, 'copper', seg=12))
th.append(box('eye', 37.4, 43.0, -4.4, 4.4, 17.0, 27.0, 'copper', 0.6))
th.append(tube('g', [Vector((16, 4.6, 0)), Vector((21, 7, 4)), Vector((26, 7, 12)), Vector((29, 7, 20))], 0.9, 'hull', seg=8))
move(Vector((350, 10.0, -14.0)), join('thyristor', *th))

res = [revolve('r', [(0, 3.0), (0, 6.6), (1, 7.2), (47, 7.2), (48, 6.6), (48, 3.0)], (0, 0, 0), 'ceramic', seg=32, bev=0)]
res.append(tube('w', coil((5, 0, 0), (43, 0, 0), 7.35, 17, 0.5, 20), 0.42, 'steel', seg=6))
for x in (2.0, 24.0, 43.0):
    res += [revolve('b', [(x, 7.3), (x, 8.4), (x + 4, 8.4), (x + 4, 7.3)], (0, 0, 0), 'brass', seg=32, bev=0), box('l', x + 0.6, x + 3.4, -1.0, 1.0, 8.0, 14.0, 'brass', 0.2)]
move(Vector((374, 10.0, -30.0)), join('resistor', *res))

foil = [revolve('c', [(0, 0.4), (0, 9.6), (1, 10.4), (45, 10.4), (46, 9.6), (46, 0.4)], (0, 0, 0), 'yellow', seg=40, bev=0, close=False)]      # przeładowanie: zamiast opornika rozładowczego kondensator foliowy
foil += [revolve('e', [(a, 10.42), (a, 10.62), (a + 2.6, 10.62), (a + 2.6, 10.42)], (0, 0, 0), 'paint', seg=40, bev=0) for a in (3.0, 40.0)]
foil += [revolve('s', [(a, 0.4), (a, 8.4), (a + 1.0, 8.4), (a + 1.0, 0.4)], (0, 0, 0), 'ceramic', seg=36, bev=0, close=False) for a in (-0.8, 45.8)]
for x, d in ((-0.8, -1), (46.8, 1)):
    foil.append(tube('l', [Vector((x, 0, 0)), Vector((x + 4 * d, 0, 0)), Vector((x + 6 * d, 0, 2.5)), Vector((x + 6 * d, 0, 15))], 1.3, 'copper', seg=10))
    foil.append(box('eye', x + 6 * d - 1.0, x + 6 * d + 1.0, -4, 4, 14, 24, 'copper', 0.3))
move(Vector((375, 10.0, -29.0)), join('resistor_over', *foil))

fz = [revolve('f', [(4, 0.4), (4, 5.0), (30, 5.0), (30, 0.4)], (0, 0, 0), 'ceramic', seg=28, bev=0, close=False)]
fz += [revolve('c', [(x, 0.4), (x, 5.2), (x + 0.6, 5.7), (x + 6.4, 5.7), (x + 7, 5.2), (x + 7, 0.4)], (0, 0, 0), 'brass', seg=28, bev=0, close=False) for x in (0, 27)]
move(Vector((290, 0, 12.0)), join('fuse', *fz))

bt = []
for k in range(3):
    y = -13.0 + 13.0 * k
    bt.append(revolve('c', [(0, 0.4), (0, 6.0), (0.6, 6.3), (45, 6.3), (45.8, 5.6), (45.8, 2.4), (47.6, 2.2), (47.6, 0.4)], (0, y, 0), 'yellow', seg=30, bev=0, close=False))
    bt += [revolve('e', [(a, 6.32), (a, 6.45), (a + 3.4, 6.45), (a + 3.4, 6.32)], (0, y, 0), 'paint', seg=30, bev=0) for a in (1.0, 41.4)]
bt.append(box('tie', 20, 25, -19.8, 19.8, -6.9, -6.4, 'paint', 0.1))
bt.append(box('tie', 20, 25, -19.8, 19.8, 6.4, 6.9, 'paint', 0.1))
bt += [box('strap', 47.2, 48.0, -15, 2, -2, 2, 'bright', 0.1), box('strap', -0.6, 0.2, -2, 15, -2, 2, 'bright', 0.1)]
move(Vector((334, 0, 12.0)), join('battery', *bt))

# --------------------------------------------------------------- spust
TP = (398.0, -42.0)
sw = [box('m', 404, 424, -4.6, 4.6, -40.5, -30, 'paint', 0.6), box('b', 408.0, 411.6, -1.6, 1.6, -42.0, -40.2, 'hull', 0.2)]
sw += [box('t', x, x + 0.9, -2.2, 2.2, -30.4, -25.0, 'brass', 0.1) for x in (406, 413, 420)]
sw.append(tube('lever', [Vector((423, 0, -41.0)), Vector((410, 0, -42.8)), Vector((403, 0, -43.0))], 0.7, 'spring', seg=8))
join('microswitch', *sw)
pins('trigger_pin', TP[0], TP[1], 2.0, 21.5)
TRIG = [(381, -47), (385, -53), (387.4, -60), (390.4, -67), (396, -73.6), (402, -77.4), (404.6, -76.2), (400.4, -71.6), (397.6, -65.6), (397, -59), (399, -52.6), (403, -47)]
join('trigger', prism('blade', TRIG, -4.4, 4.4, 'park', bev=1.2), prism('root', [(392, -48.4), (393, -39.4), (402, -39.4), (409, -44.6), (408, -48.4)], -3.6, 3.6, 'steel', bev=0.6, holes=((TP[0], TP[1], 2.1),)))
tube('trigger_spring', [Vector((388, 4.6, -47.0)), Vector((393, 4.6, -44))] + coil((TP[0], 4.4, TP[1]), (TP[0], 9.0, TP[1]), 3.6, 3.6, 0.4, 18) + [Vector((403, 9.0, -36)), Vector((407, 9.0, -31))], 0.5, 'spring', seg=8)

# --------------------------------------------------------------- przewody z kodu, śruby
bus = [tube('bus', [Vector(p) for p in ((560, 0, 38.0), (578, 0, 38.0), (600, 0, 36.2), (616, 0, 34.4), (628, 0, 39.0), (640, 0, 46.0), (654, 0, 47.4), (1030, 0, 47.4))], 1.9, 'busbar', seg=12)]
for x in COILS:
    bus.append(box('clip', x - 3.4, x + 3.4, -2.8, 2.8, 45.6, 49.4, 'brass', 0.3))
join('bus', *bus)
ret = [tube('ret', [Vector(p) for p in ((600, 0, -33.4), (628, 0, -39.0), (642, 0, -43.0), (672, 0, -43.4), (1030, 0, -43.4), (1038, 0, -42.6))], 1.7, 'paint', seg=10)]
for x in COILS:
    ret.append(tube('riser', [Vector((x + 24.6, 0, -43.0)), Vector((x + 24.6, 0, -34.0)), Vector((x + 22.8, 0, -26.8))], 1.1, 'busbar', seg=8))
join('return_wire', *ret)


def screw(x, y0, y1, z, r=2.0, head=3.6, m='steel'):
    """Wkręt w poprzek broni, łbem na `y0`."""
    s = 1 if y1 > y0 else -1
    prof = [(y0, 0.4), (y0, head - 0.6), (y0 + s * 0.8, head), (y0 + s * 2.4, head), (y0 + s * 2.4, r)] + [(y0 + s * (2.8 + t), q) for t, q in thread(0, abs(y1 - y0) - 4.4, r, 1.2, 0.4)] + [(y1, r * 0.6), (y1, 0.4)]
    return revolve('sc', prof, (x, 0, z), m, seg=16, bev=0, axis='Y', close=False)


BOLTS = [(298.4, -26.0, 9.4), (429.8, -26.0, 9.4), (440.4, -30.0, -32.6), (561.7, -30.0, -32.6)]                   # za łbami z modelu: pokrywa i płyta boczna
for i, (x, y, z) in enumerate(BOLTS):
    screw(x, y, y + 20, z, 2.0, 3.8).name = 'screw_%d' % (i + 1)
sc = revolve('grip_screw', [(0, 0.4), (0, 4.4), (1, 5.0), (4, 5.0), (4, 2.8), (60, 2.8)] + thread(60.6, 78, 2.8, 1.4, 0.6) + [(79, 1.6), (79, 0.4)], (0, 0, 0), 'steel', seg=20, bev=0, close=False)
sc.data.transform(Matrix.Translation((318, 0, -124)) @ Matrix.Rotation(math.radians(-70), 4, 'Y'))
revolve('stock_bolt', [(262, 0.4), (262, 4.6), (263, 5.4), (267, 5.4), (267, 3.2), (276, 3.2)] + thread(276.6, 298, 3.2, 1.5, 0.6) + [(299, 2.0), (299, 0.4)], (0, 0, -16.0), 'bright', seg=24, bev=0, close=False)

# --------------------------------------------------------------- części z montażu
big = close(load(os.path.join(ART, "gunpart_w1_cap.glb"), OFF, 'ext_w1_cap')['body'])
big.name = 'mag_big'
shed(big, lambda a, lo, hi: a < 400)
fins = close(unwall(load(os.path.join(ART, "gunpart_w1_fast.glb"), OFF, 'ext_w1_fast')['body']))
for i, x in enumerate(COILS):
    c = take(fins, 'coil_%d_fast' % (i + 1), block(x - 20.6, x + (20.8 if i < 6 else 40.0), -60, 60, -38.6, 70, 'paint'))
    carve(c, cyl(26.2, x - 40, x + 40, ZT, m='textolite'))
    shed(c, lambda a, lo, hi: a < 120)
drop(fins)
cage = load(os.path.join(ART, "gunpart_w1_rails.glb"), OFF, 'ext_w1_rails')['body']
shed(cage, lambda a, lo, hi: lo.x > 1040)                       # skrawki tarczy z montażu; zostają dwie listwy
close(cage)
tie = [box('tie', x - 4, x + 4, *sorted((s * 23.0, s * 41.0)), -5.0, 5.0, 'steel', 0.6) for x in (650.0, 1034.0) for s in (-1, 1)]
join('barrel_rails', copy(bar), cage, *tie, inner_rail('hl', 1, 'bright'), inner_rail('hr', -1, 'bright'))
for o in [o for o in bpy.data.objects if o.type == 'MESH' and any(m.name.startswith('ext') for m in o.data.materials)]:
    smooth(o)
make_tools(610, 2.7)

# --------------------------------------------------------------- układ widoku (mm; x wzdłuż lufy, y w górę)
W = {"with": "frame"}
M = {"with": "mag_tube"}
CX = [362.0 + 74.0 * i for i in range(7)]                        # rząd uzwojeń
SW = [(640.0 + 78.0 * i, -190.0) for i in range(7)]              # uzwojenia odłożone przy wymianie rury


def V(var, base, *a, **kw):
    """Część wariantu z montażu `var` w miejscu fabrycznej `base`; `piece` — podpis z układu, a nie nazwa z montażu."""
    return P(*a, opt=var, base=base, **kw)


def coils(tag=""):
    out = {}
    for i in range(7):
        kw = dict(swap=list(SW[6 - i]), slip=6 - i, soot=0.6, **W)
        a = ((CX[i], -140.0), "COILS" if i == 3 else "", (-104, -64), 12 - i, 58)
        if i != 3:
            kw["twin"] = "coil_4" + tag
        else:
            kw.update(stag=[0, -64], ztag=[0, -66])
        out["coil_%d%s" % (i + 1, tag)] = V("w1_fast", "coil_%d" % (i + 1), *a, **(dict(kw, piece=True) if i != 3 else kw)) if tag else P(*a, **kw)
    return out


def cans():
    out = {}
    for i in range(8):
        kw = dict(twin="cap_7") if i != 6 else dict(ztag=[0, -58])
        out["cap_%d" % (i + 1)] = P((388.0 + 47.0 * i, -262.0), "CAPACITORS" if i == 6 else "", (0, 58), 3, soot=0.2, **kw, **M)
    return out


def slugs():
    out = {"cartridge": P((1224.0, 126.0), "STEEL SLUGS", (0, -64), 23, ztag=[0, -18], field=[420.0, -210.0], ftag=[0, -58])}
    for i in range(1, 5):
        out["cartridge_%d" % (i + 1)] = P((1224.0, 126.0 - 11.0 * i), "", (0, 0), 23, twin="cartridge", **{"with": "cartridge"})
    return out


LAYOUT = {
    "key": "widmo1",
    "origin": [322.0, 145.0],
    "bore": [520.0, 1148.0], "muzzle": MUZ,                      # zamek i wylot (nagar, wycior)
    "lips": [470.0, -4.0],
    "tag_scale": 0.82, "tool_scale": 1.6,
    "view": [-50.0, -392.0, 1290.0, 362.0], "field_view": [-30.0, -400.0, 1240.0, 314.0], "swap_view": [205.0, -330.0, 1330.0, 278.0],
    "action": {"parts": ["rammer", "handle"], "travel": 60.0, "spring": "recoil_spring"},
    "work": [["rod", "barrel"], ["brush", "breech"], ["brush", "rammer"], ["rag", "shield"], ["rag", "mag_tube"], ["rag", "frame"]],
    "oil": ["rammer", "recoil_spring", "trigger"],
    "field_work": [["rag", "rammer"], ["brush", "mag_tube"], ["rag", "frame"]], "field_oil": ["rammer", "frame"],
    "swap": {"kind": "coil", "frame": [-50.0, -20.0], "old": [120.0, 190.0], "new": [120.0, 50.0], "gone": 260.0, "out": {}, "clear": 1130.0, "slips": 7},
    # wymiana w pozostałych gniazdach (strip_slot.gd): skrzynka kondensatorów z pasem; uzwojenia zjeżdżają z lufy po kolei, opornik pod pokrywą
    "swaps": {
        "feed": {"kind": "drop", "part": "mag_tube", "view": [20.0, -420.0, 1110.0, 100.0], "dir": [0.0, -124.0], "old": [-316.0, -130.0], "new": [340.0, -84.0],
                 "tags": {"mag_tube": [0, -82], "mag_big": [0, -108]}},
        "action": {"both": [110.0, -400.0, 1540.0, 250.0], "by": {
            "w1_fast": {"kind": "row", "steps": 1, "over": 96.0, "part": "coil_4", "view": [600.0, -400.0, 1540.0, 190.0], "dir": [0.0, 0.0], "clear": 1230.0, "yaw": 58, "old": [700.0, -252.0], "new": [680.0, -140.0],
                        "gone": [-900.0, 0.0], "come": [900.0, 0.0], "row": {"coil_1": [576.0, 0.0, 6], "coil_2": [480.0, 0.0, 5], "coil_3": [384.0, 0.0, 4], "coil_4": [288.0, 0.0, 3], "coil_5": [192.0, 0.0, 2], "coil_6": [96.0, 0.0, 1], "coil_7": [0.0, 0.0, 0]},
                        "out": {"brake": [356.0, 0.0, 0], "shield": [250.0, 0.0, 0], "bus": [230.0, 90.0, 0]},
                        "tags": {"bus": [0, 26], "brake": [0, 38], "coil_4": [404, 0], "coil_4_fast": [404, 14]}},
            "w1_over": {"kind": "open", "steps": 2, "part": "resistor", "view": [90.0, -140.0, 810.0, 240.0], "dir": [0.0, 92.0], "old": [-186.0, 164.0], "new": [-26.0, 164.0],
                        "gone": [-420.0, 0.0], "come": [0.0, 240.0],
                        "out": {"cover": [190.0, 136.0, 0], "top_rail": [190.0, 136.0, 0], "screw_1": [190.0, 136.0, 0, 40.0], "screw_2": [190.0, 136.0, 0, 40.0],
                                "rammer": [190.0, 76.0, 1], "handle": [190.0, 76.0, 1], "recoil_guide": [190.0, 76.0, 1], "recoil_spring": [190.0, 76.0, 1], "battery": [-130.0, 66.0, 1], "thyristor": [-122.0, 72.0, 1]},
                        "tags": {"cover": [40, 40], "rammer": [136, -30], "resistor": [0, 34], "resistor_over": [0, 58]}}}},
    },
    "parts": {
        # --- góra: pokrywa, mechanizm podajnika
        "cover": P((300.0, 304.0), "RECEIVER COVER", (0, -36), 13, soot=0.3, field=[300.0, 262.0], ftag=[0, -38]),
        "top_rail": P((520.0, 310.0), "TOP RAIL", (0, -20), 14, **{"with": "cover"}),
        **{"screw_%d" % (i + 1): P((632.0 + 14.0 * i, 310.0), "COVER SCREWS" if i == 0 else "", (21, -24), 12, -62, **{"with": "cover" if i < 2 else "frame", **(dict(twin="screw_1") if i else dict(ztag=[0, -16]))}) for i in range(4)},
        "recoil_guide": P((860.0, 326.0), "SPRING GUIDE", (0, -20), 16, field=[740.0, 280.0], ftag=[0, -26], flabel="RECOIL SPRING"),
        "recoil_spring": P((782.0, 282.0), "RECOIL SPRING", (0, -20), 17, wear="springs", **{"with": "recoil_guide"}),
        "rammer": P((960.0, 276.0), "RAMMER", (0, -34), 18, soot=0.8, field=[1000.0, 268.0], ftag=[0, -34]),
        "handle": P((1120.0, 312.0), "CHARGING HANDLE", (0, 32), 15, **{"with": "rammer"}),
        "breech": P((900.0, 196.0), "BREECH BLOCK", (0, -36), 20, -50, soot=1.0, **W),
        "contacts": P((1000.0, 196.0), "CONTACTS", (0, -30), 21, -50, soot=0.8, **W),
        "slug_clip": P((1210.0, 214.0), "SLUG CLIP", (0, -34), 22, **W),
        "follower": P((1210.0, 254.0), "FOLLOWER", (0, 16), 24, **W),
        "clip_spring": P((1210.0, 166.0), "MAGAZINE SPRING", (0, -18), 25, **W),
        # --- środek: kolba, komora, elektronika
        "buttplate": P((-22.0, 170.0), "BUTT PLATE", (16, 96), 46, **W),
        "stock": P((130.0, 170.0), "STOCK", (20, -80), 45, **W),
        "cheek": P((130.0, 256.0), "CHEEK REST", (-14, -52), 44, **W),
        "stock_bolt": P((252.0, 74.0), "STOCK BOLT", (0, 22), 47, **W),
        "frame": P((434.0, 196.0), "RECEIVER", (40, 62), 0, soot=0.5, field=[424.0, 40.0], ftag=[-190, -76], rub=[-60.0, 4.0, 70.0, 12.0]),
        "side_plate": P((676.0, 196.0), "SIDE PLATE", (-36, 46), 27, **W),
        "nameplate": P((800.0, 210.0), "NAMEPLATE", (0, -34), 26, **W),
        "transformer": P((330.0, 104.0), "TRANSFORMER", (0, 34), 30, -30, **W),
        "board": P((440.0, 104.0), "CONTROL BOARD", (0, -36), 31, **W),
        "thyristor": P((546.0, 104.0), "THYRISTOR", (0, 34), 32, **W),
        "resistor": P((700.0, 104.0), "BLEED RESISTOR", (0, 28), 33, **W),
        "fuse": P((815.0, 104.0), "MAIN FUSE", (0, -26), 34, **W),
        "battery": P((930.0, 104.0), "BATTERY", (0, 26), 35, -28, **W),
        # --- rura z szynami, uzwojenia
        "barrel": P((612.0, 32.0), "BARREL", (0, 46), 11, soot=1.0, wear="barrel", stag=[0, 40], **W),
        "rail_l": P((612.0, -10.0), "COPPER RAILS", (-160, -45), 19, soot=0.8, ztag=[0, -20], **W),
        "rail_r": P((612.0, -30.0), "", (0, -20), 19, soot=0.8, twin="rail_l", **W),
        "barrel_nut": P((290.0, 30.0), "BARREL NUT", (-16, -46), 10, 50, **W),
        "shield": P((1100.0, 24.0), "FLASH SHIELD", (0, 100), 2, 62, soot=1.0, swap=[1240.0, -130.0], stag=[0, -104], **W),
        "brake": P((960.0, 34.0), "MUZZLE CAP", (0, 38), 1, soot=1.0, swap=[1270.0, 150.0], stag=[0, 38], **W),
        **coils(),
        "bus": P((563.0, -76.0), "BUS BAR", (150, 22), 4, swap=[590.0, 1000.0], **W),
        "return_wire": P((1050.0, -88.0), "RETURN WIRE", (-140, 24), 3, swap=[590.0, -1000.0], **W),
        "handguard": P((1174.0, -134.0), "HANDGUARD", (0, -36), 5, tone=0.7, **W),
        "harness": P((150.0, -256.0), "WIRING HARNESS", (0, -76), 6, **W),
        # --- dół: spust, bateria
        "guard": P((150.0, 20.0), "TRIGGER GUARD", (0, -34), 36, **W),
        "trigger": P((60.0, 10.0), "TRIGGER", (0, -34), 37, **W),
        "trigger_spring": P((150.0, -60.0), "TRIGGER SPRING", (0, 20), 39, **W),
        "trigger_pin": P((220.0, -70.0), "TRIGGER PIN", (0, -20), 38, 70, **W),
        "microswitch": P((150.0, -130.0), "MICROSWITCH", (0, -26), 40, **W),
        "grip": P((30.0, -120.0), "PISTOL GRIP", (0, -74), 42, **W),
        "grip_screw": P((230.0, -140.0), "GRIP SCREW", (0, -50), 41, **W),
        "mag_tube": P((990.0, -226.0), "CAPACITOR CRATE", (0, 76), 7, -24, field=[1000.0, -200.0], ftag=[-160, 0]),
        "strap": P((1180.0, -262.0), "STRAP", (0, -36), 8, -16, **M),
        **cans(),
        **slugs(),
        # --- części z montażu
        "mag_big": V("w1_cap", "mag_tube", (970.0, -198.0), "CAPACITORS", (185, -64), 7, -24, field=[1000.0, -200.0], ftag=[-170, 0], drops=["strap"] + ["cap_%d" % (i + 1) for i in range(8)]),
        **coils("_fast"),
        "resistor_over": V("w1_over", "resistor", (700.0, 104.0), "OVERCHARGE", (0, 30), 33, **W),
        "barrel_rails": V("w1_rails", "barrel", (612.0, 32.0), "BARREL", (0, 46), 11, soot=1.0, wear="barrel", stag=[0, -44], drops=["rail_l", "rail_r"], **W),
    },
}
