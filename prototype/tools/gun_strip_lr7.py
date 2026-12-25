"""LR-7 (karabin laserowy na komorze AK) w częściach (gun_strip.py): cięcia modelu `gun_lr7.glb`, części z montażu i wnętrze z kodu.

Układ optyczny jak w dalmierzach rubinowych z epoki: pręt i lampa ksenonowa w złoconym odbłyśniku, zwierciadła na końcach rury lasera,
pryzmat przesłony na suwadle (uchwyt przeładowania odciąga go od osi) i stożek z soczewkami, który poszerza wiązkę. Kurek zbija zapłonnik
piezo lampy, prąd idzie z ogniwa przez przetwornicę do kondensatorów w łożu, a dławik impulsu kształtuje błysk. Zespół spustowy, żerdź
i zaczep ogniwa daje `gun_strip_ak.py`. Zamiast lufy wymienia się stożek z soczewkami (`swap.part`; gniazdo wylotu: SWAP_SLOT w strip_view.gd).
Układ pracy jak GUNS["lr7"] w gun_meshy.py: x = 0 przy stopce kolby, oś wiązki z = 0; prawy bok broni (uchwyt, bezpiecznik) to y < 0."""
from gun_strip_ak import *
from gun_strip_solid import *

OFF = Vector((290, 0, -145))
D = Vector((26.0, 0, 0))                                         # komora M-83 → komora tej broni
SZ = 86.0                                                        # oś celownika
ZG = 24.0                                                        # oś żerdzi i suwadła


def box(name, x0, x1, y0, y1, z0, z1, m, bev=0.4):
    return prism(name, [(x0, z0), (x0, z1), (x1, z1), (x1, z0)], y0, y1, m, bev=bev)


def lens(x, r, z, m='lens', t=1.0):
    """Soczewka wypukła ku +x (`t` < 0 — ku −x); `t` × 3,2 mm to strzałka wypukłości."""
    n = 7
    pr = [(x + t * 3.2 * (1 - (i / n) ** 2), max(0.3, r * i / n)) for i in range(n + 1)]
    return revolve('lens', pr + [(x - math.copysign(1.6, t), r), (x - math.copysign(1.6, t), r * 0.3)], (0, 0, z), m, seg=48, bev=0, close=False)


def glass(x, r, z=0.0, s=1, m='coat'):
    """Szkło z powłoką w ciemnej stopniowanej oprawie; `x` — brzeg szkła, `s` — strona wypukłości."""
    q = r * 0.83
    seat = tube_x('seat', [(x - 1.5, r + 0.1), (x + 1.5, r + 0.1)], [(x - 1.5, q - 0.4), (x + 1.5, q - 0.4)], 'paint', z=z, seg=48, bev=0)
    lip = tube_x('lip', [(x - 2.6, q + 1.6), (x + 2.6, q + 1.6)], [(x - 2.6, q), (x + 2.6, q)], 'blued', z=z, seg=48, bev=0)
    return join('glass', seat, lip, lens(x, q, z, m, s * 0.135 * q))


# --------------------------------------------------------------- bryły zewnętrzne z modelu gry
base = load(os.path.join(ART, "fp", "gun_lr7.glb"), OFF)
shed(base['body'], lambda a, lo, hi: a < 2000)
drop(base['trigger'])                                            # język spustu z modelu ma dziury: jest z kodu
gun, flange = close(flaps(weld(base['body']))), close(flaps(weld(base['muzzle'])))
gun.name = 'frame'
print('OBJ', volume(gun), volume(flange))
cone = take(flange, 'cone', cyl(70, 774.4, 960, m='paint'), 'park')
carve(cone, cyl(15.2, 770, 803, m='paint'))
front = take(gun, 'front_ring', block(745.9, 780, -60, 60, -79.0, 60, 'park'))
drop(take(gun, 'junk', block(740, 790, -60, 60, -120, -78.9, 'park')))      # początek kabla z modelu
carve(front, cyl(29.0, 740, 780, m='park'))
join('front_ring', front, carve(flange, cyl(29.0, 740, 780, m='park')))
handguard = take(gun, 'handguard', carve(block(577.4, 745.9, -40, 40, -95, -36, 'wood'), cyl(44.8, 570, 601.8, m='steel'), cyl(39.6, 600, 750, m='steel')))
carve(handguard, block(589, 734, -20.6, 20.6, -66, -30, 'wood'))
radiator = take(gun, 'radiator', block(577.8, 746, -60, 60, -60, 60, 'steel'))
carve(radiator, cyl(29.0, 570, 750, m='steel'))
bracket = take(gun, 'bracket', block(538.6, 578, -30, 30, -95, -17.4, 'park'))
sight_rear = take(gun, 'sight_rear', join('cut', block(505.8, 578, -30, 30, 16.0, 60, 'park'), block(490, 505.8, -30, 30, 41.6, 60, 'park')))

# celownik z montażem
scope = take(gun, 'scope', block(280, 505, -45, 45, 40.4, 130, 'paint'))
foot = take(scope, 'mount', join('cut', block(335, 434, -45, 45, 30, 66.4, 'blued'), block(434, 470, -45, 45, 30, 60.2, 'blued')))
take(scope, 'eyecup', cyl(60, 200, 326.2, SZ, m='paint'))
take(scope, 'focus_ring', cyl(60, 325, 343.4, SZ, m='paint'))
take(scope, 'objective', cyl(60, 431.6, 520, SZ, m='paint'))
hoop = take(scope, 'hoop', carve(block(410.6, 431.8, -45, 45, 60, 130, 'blued'), cyl(15.6, 400, 440, SZ, m='paint')))
join('mount', foot, hoop)
take(scope, 'turret_cap', revolve('cut', [(105.4, 17.0), (140, 17.0)], (373.4, 0, 0), 'paint', seg=48, bev=0, axis='Z', close=False))

# komora i kolba
grip = take(gun, 'grip', prism('cut', [(235, -175), (235, -60), (246, -39.0), (328.6, -39.0), (328.6, -58), (320, -80), (320, -175)], -40, 40, 'handle', bev=0))
catch_tip = take(gun, 'catch_tip', block(383.6, 408, -20, 20, -100, -60.6, 'steel'))
guard = take(gun, 'guard', block(326, 408, -20, 20, -90, -39.2, 'steel'))
carve(guard, block(339, 379.4, -20, 20, -71.6, -30, 'steel'))
shed(guard, lambda a, lo, hi: a < 60)
stock = take(gun, 'stock', block(-10, 224.4, -45, 45, -160, 40, 'steel'), 'park')
buttplate = take(stock, 'buttplate', block(-10, 30.4, -45, 45, -160, 40, 'paint'), 'steel')
cheek = take(stock, 'cheek', carve(block(58, 192, -40, 40, -21, 40, 'wood'), cyl(11.4, 50, 200, -4.0, m='steel')), 'steel')
shed(stock, lambda a, lo, hi: hi.x < 60 or a < 300)
hinge = take(gun, 'hinge', block(224.4, 254.4, -45, 45, -60, 30, 'steel'), 'park')
lever = [take(gun, 'lever', block(306, 424, *sorted((s * 22.3, s * 60)), -17.4, 17, 'steel'), 'park') for s in (-1, 1)]
for o in lever:
    shed(o, lambda a, lo, hi: a < 700)
handle = take(gun, 'handle', block(488, 514, -70, -23.3, 1.0, 18, 'park'))
button = take(gun, 'button', block(255, 271.6, -5, 5, 13.6, 28, 'park'), 'bore')
cover = take(gun, 'cover', block(255, 505.8, -36, 36, 4.6, 48, 'park'))


def arch(name, pts, x0, x1):
    return plate(name, pts + [(-y, z) for y, z in pts[::-1]], x0, x1, 'park', bev=0)


rear = arch('cut', [(-19.4, -5), (-19.4, 17), (-14.6, 20.4), (-12.2, 24), (-11.2, 29), (-9.2, 34), (-6.0, 36.4), (-2.0, 37.4)], 255, 414)
carve(rear, prism('cut', [(240, -10), (264.6, -10), (264.6, 12), (289, 36.6), (289, 70), (240, 70)], -50, 50, 'park', bev=0))
fore = arch('cut', [(-19.4, -5), (-19.4, 12.4), (-9.2, 16), (-9.2, 32), (-6.0, 34.6), (-1.5, 35.8)], 413, 540)
carve(cover, rear, fore, prism('cut', [(419, 17.0), (419, 25), (424, 29.4), (520, 29.4), (520, 17.0)], -50, -4, 'park', bev=0))
# komora: wanna z szynami, okno ogniwa, szczelina spustu, gniazdo rury lasera
carve(gun, prism('cut', [(263, -35.4), (263, 20), (517, 20), (517, -29.4)], -19.8, 19.8, 'park', bev=0), block(408.6, 481, -16.4, 16.4, -45, -20, 'park'),
      block(334, 356, -4.2, 4.2, -50, -25, 'park'), cyl(14.6, 505, 590, m='bore'), cyl(8.0, 505, 590, 24.0, m='bore'))
for y in (-1, 1):
    gun = join('frame', gun, prism('rail', [(266, 1.4), (266, 3.4), (512, 3.4), (512, 1.4)], *sorted((y * 16.4, y * 20.2)), 'park', bev=0.3))
shed(gun, lambda a, lo, hi: a < 400)

# --------------------------------------------------------------- suwadło z przesłoną
top = revolve('t', [(402, 9.4), (506, 9.4)], (0, 0, ZG), 'park', seg=48, bev=0.6, close=False)
low = prism('low', [(402, 6), (402, 24), (506, 24), (506, -11), (474, -11), (468, 4), (424, 4), (414, 0)], -12.6, 12.6, 'park', bev=0.9)
for o in (top, low):
    boolean(o, revolve('cut', [(390, 7.0), (490, 7.0)], (0, 0, ZG), 'park', seg=32, bev=0, close=False))
boolean(low, revolve('cut', [(460, 9.8), (520, 9.8)], (0, 0, 0), 'park', seg=40, bev=0, close=False))                       # gniazdo pryzmatu
boolean(low, prism('cut', [(480, -16), (480, -8), (500, -8), (500, -16)], -20, 20, 'park', bev=0))
runs = [prism('run', [(406, 4.0), (406, 10.6), (506, 10.6), (506, 4.0)], *sorted((s * 11.6, s * 16.2)), 'park', bev=0.6) for s in (-1, 1)]
root = prism('root', [(489, 5.0), (489, 16.0), (505.6, 16.0), (505.6, 5.0)], -25.0, -11.0, 'park', bev=0.8)
join('carrier', top, low, *runs, root, handle)
ring = tube_x('ring', [(474, 9.0), (474.6, 9.6), (503.4, 9.6), (504, 9.0)], [(474, 7.4), (504, 7.4)], 'brass', seg=48, bev=0)
carve(ring, block(480, 498, -20, 20, 2.2, 20, 'brass'))
wedge = prism('p', [(478, -6.2), (500, -6.2), (489, 6.8)], -5.4, 5.4, 'quartz', bev=0.5)                                     # pryzmat dachowy odwraca wiązkę
seat = box('s', 477, 501, -6.4, 6.4, -7.2, -5.6, 'steel', 0.2)
clip = tube('c', [Vector((479, 0, -5.6)), Vector((483.6, 0, 1.0)), Vector((489, 0, 7.6)), Vector((494.4, 0, 1.0)), Vector((499, 0, -5.6))], 0.6, 'spring', seg=8)
join('prism', ring, wedge, seat, clip)

BC = Vector((262.4, 0, 21.0))
recoil(Vector((21.4, 0, 0)), join('button', button, tube('b', [BC, BC + Vector((8, 0, 1.4))], 4.0, 'park', seg=24)))
blade = prism('blade', [(338, -34), (355.6, -34), (354.6, -42), (351.8, -48.6), (351.0, -54), (353.6, -60.4), (358.8, -65.4), (356.6, -67.4), (349.6, -63.2), (345.0, -55.6), (342.6, -46.6)],
              -4.0, 4.0, 'steel', bev=1.1)
fire_group(D, blade, auto=False)
ax = revolve('axle', [(-23.4, 5.0), (23.4, 5.0)], (319.0, 0, -6.0), 'steel', seg=28, bev=0.3, axis='Y', close=False)
stop = prism('stop', [(314, -10), (324, -10), (332, -18), (334, -14.6), (325, -1), (314, -1.4)], 1.0, 6.0, 'steel', bev=0.6)
join('selector', *lever, ax, stop)
furniture(D, Vector((0, 0, 0)), kit=False)
drop(bpy.data.objects['stock_screws'])
move(Vector((-6.0, 0, 0)), bpy.data.objects['grip_screw'], bpy.data.objects['grip_nut'])
mag_catch(Vector((22.6, 0, 0)), catch_tip)
revolve('hinge_pin', [(-54, 0.4), (-54, 3.0), (-53, 3.6), (7.4, 3.6), (7.4, 6.2), (9.0, 6.2), (10.0, 5.2), (10.0, 0.4)], (240, 0, 0), 'bright', seg=28, bev=0.2, axis='Z', close=False)
# zapłonnik: kurek zbija kryształ, impuls zapala lampę
pz = [revolve('b', [(0, 0.4), (0, 7.4), (1, 8.2), (25, 8.2), (26, 7.4), (26, 0.4)], (0, 0, 0), 'ceramic', seg=36, bev=0, close=False),
      revolve('a', [(-6, 0.4), (-6, 3.6), (-5, 4.4), (0.4, 4.4)], (0, 0, 0), 'bright', seg=26, bev=0, close=False),
      revolve('n', [(4, 8.3), (4, 9.6), (5, 10.4), (9, 10.4), (10, 9.6), (10, 8.3)], (0, 0, 0), 'steel', seg=6, bev=0),
      revolve('c', [(26, 0.4), (26, 3.4), (31, 3.4), (31, 0.4)], (0, 0, 0), 'brass', seg=22, bev=0, close=False),
      tube('w', [Vector((30, 0, 0)), Vector((38, 0, 0.4)), Vector((46, 0, 3)), Vector((53, 0, 8)), Vector((58, 0, 15))], 1.5, 'hull', seg=10)]
move(Vector((400, 0, -6)), join('igniter', *pz))

# --------------------------------------------------------------- głowica: rura lasera, pręt, lampa, odbłyśnik, zwierciadła
R = 25.0
bar = tube_x('barrel', [(579, R + 3.4), (587, R + 3.4), (587.6, R), (764.4, R), (765, R + 3.4), (773, R + 3.4)], [(579, 21.6), (773, 21.6)], 'can', seg=72, bev=0.4)
carve(bar, prism('cut', [(606, 3), (606, 40), (730, 40), (730, 3)], -40, 40, 'can', bev=0))                                 # górna klapa zdjęta: widać gniazdo odbłyśnika
sleeve = tube_x('sl', [(588, 21.7), (764, 21.7)], [(588, 20.2), (764, 20.2)], 'follower', seg=60, bev=0)
carve(sleeve, block(604, 732, -40, 40, 2, 40, 'follower'))
studs = []
for x, s in ((579, -1), (773, 1)):
    for a in range(6):
        t = math.radians(30 + 60 * a)
        studs.append(revolve('b', [(x - 0.6 * s, 0.4), (x - 0.6 * s, 1.9), (x + 1.8 * s, 1.9), (x + 2.2 * s, 1.4), (x + 2.2 * s, 0.4)], (0, 25.0 * math.cos(t), 25.0 * math.sin(t)), 'bright', seg=6, bev=0, close=False))
nips = [revolve('n', [(z0, 0.4), (z0, 4.4), (z0 - 3, 4.4), (z0 - 3.4, 3.0), (z0 - 9, 3.0), (z0 - 9, 0.4)], (x, 0, 0), 'brass', seg=6 if z0 > 0 else 22, bev=0, axis='Z', close=False) for x, z0 in ((600, -24.6), (748, -24.6))]
join('barrel', finish(bar, 0.4), sleeve, *studs, *nips)


def ellipse(k, a0, a1, n=30):
    return [(17.6 * k * math.cos(math.radians(a0 + (a1 - a0) * i / n)), 13.4 * k * math.sin(math.radians(a0 + (a1 - a0) * i / n))) for i in range(n + 1)]


ref = plate('r', ellipse(1.0, 180, 360) + ellipse(0.925, 360, 180), 608, 728, 'gold', bev=0)
ribs = [plate('rib', ellipse(1.12, 180, 360) + ellipse(0.98, 360, 180), x - 2, x + 2, 'steel', bev=0) for x in (612, 668, 724)]
join('reflector', smooth(ref, 40), *ribs)
rod = revolve('r', [(598, 0.4), (598, 4.6), (738, 4.6), (738, 0.4)], (0, 0, 0), 'ruby', seg=36, bev=0.2, close=False)
caps = [tube_x('c', [(x, 4.8), (x + 0.6, 6.4), (x + 11.4, 6.4), (x + 12, 4.8)], [(x, 4.4), (x + 12, 4.4)], 'steel', seg=36, bev=0) for x in (594, 730)]
rings = [tube_x('o', [(x, 6.3), (x + 0.8, 6.9), (x + 2.0, 6.9), (x + 2.8, 6.3)], [(x, 6.0), (x + 2.8, 6.0)], 'paint', seg=36, bev=0) for x in (598.6, 734.6)]
join('rod', rod, *caps, *rings)
lamp = [revolve('g', [(604, 0.4), (604, 3.0), (607, 4.4), (729, 4.4), (732, 3.0), (732, 0.4)], (0, 0, 0), 'quartz', seg=32, bev=0, close=False)]
for x, s in ((604, -1), (732, 1)):
    lamp.append(revolve('m', [(x + 12 * s, 4.42), (x + 12 * s, 4.6), (x + 1 * s, 4.6), (x, 3.4), (x - 0.4 * s, 3.4)], (0, 0, 0), 'copper', seg=32, bev=0, close=False))
    lamp.append(revolve('t', [(x, 0.4), (x, 2.2), (x + 12 * s, 2.2), (x + 12.6 * s, 1.6), (x + 12.6 * s, 0.4)], (0, 0, 0), 'bright', seg=20, bev=0, close=False))
lamp.append(tube('w', coil((618, 0, 0), (718, 0, 0), 4.7, 13, 0.5, 20), 0.35, 'bright', seg=6))                              # drut zapłonowy wokół rury
lamp.append(tube('l1', [Vector((592, 0, 0)), Vector((584, 0, 0)), Vector((577, 0, -2)), Vector((572, 0, -8)), Vector((570, 0, -16))], 1.5, 'hull', seg=10))
lamp.append(tube('l2', [Vector((744, 0, 0)), Vector((752, 0, 0)), Vector((759, 0, -2)), Vector((764, 0, -8)), Vector((766, 0, -16))], 1.5, 'paint', seg=10))
join('lamp', *lamp)


def mirror(name, x, s, m):
    """Zwierciadło w oprawie z trzema śrubami justującymi na sprężynach; `s` — strona szkła."""
    out = [tube_x('p', sorted([(x, 20.6), (x + 5 * s, 20.6)]), sorted([(x, 9.0), (x + 5 * s, 9.0)]), 'park', seg=60, bev=0.4),
           tube_x('q', sorted([(x + 11 * s, 20.6), (x + 15 * s, 20.6)]), sorted([(x + 11 * s, 9.0), (x + 15 * s, 9.0)]), 'park', seg=60, bev=0.4),
           tube_x('h', sorted([(x + 13 * s, 12.0), (x + 20 * s, 12.0)]), sorted([(x + 13 * s, 9.4), (x + 20 * s, 9.4)]), 'brass', seg=48, bev=0.3), lens(x + 18 * s, 9.6, 0, m, 0.25 * s)]
    for a in range(3):
        t = math.radians(90 + 120 * a)
        y, z = 16.2 * math.cos(t), 16.2 * math.sin(t)
        out.append(revolve('s', [(x - 7 * s, 0.4), (x - 7 * s, 2.6), (x - 6.4 * s, 3.0), (x - 0.4 * s, 3.0), (x - 0.4 * s, 1.5), (x + 13 * s, 1.5), (x + 13 * s, 0.4)], (0, y, z), 'bright', seg=18, bev=0, close=False))
        out.append(tube('k', coil((x + 5.2 * s, y, z), (x + 10.8 * s, y, z), 2.6, 3, 0.4, 14), 0.4, 'spring', seg=6))
    return join(name, *out)


mirror('mirror_rear', 545, 1, 'coat')
mirror('mirror_front', 792, -1, 'coat')
carve(cone, tube_x('cut', [(780, 17.6), (799, 17.6)], [(780, 15.0), (799, 15.0)], 'paint', seg=48, bev=0))
neg = tube_x('lens_neg', [(778, 15.0), (779, 15.6)] + thread(780, 792, 15.6, 1.8, 0.8) + [(793, 14.6), (798, 14.6)], [(778, 11.6), (798, 11.6)], 'blued', seg=48, bev=0)
join('lens_neg', neg, lens(794, 11.8, 0, 'coat', -0.8), tube_x('r', [(781, 11.8), (783, 11.8)], [(781, 10.0), (783, 10.0)], 'brass', seg=40, bev=0.2))


def big_lens(name, x, r, m='coat'):
    """Soczewka wyjściowa: szkło, oprawa z karbem i pierścień dociskowy."""
    n = 60
    rim = loft('rim', [around(x + d, r, 0, n, lambda i: 0.0 if i % 2 else -0.7) for d in (-5.0, 5.0)], 'park')
    carve(rim, cyl(r - 4.0, x - 9, x + 9, m='park', seg=60))
    keep = tube_x('k', [(x + 2.0, r - 3.8), (x + 5.8, r - 3.8)], [(x + 2.0, r - 6.6), (x + 5.8, r - 6.6)], 'brass', seg=60, bev=0.3)
    for a in (0, 1):
        carve(keep, block(x + 4.4, x + 7, -60, 60, -1.4, 1.4, 'brass') if a else block(x + 4.4, x + 7, -1.4, 1.4, -60, 60, 'brass'))
    return join(name, finish(rim, 0.3), keep, lens(x, r - 3.9, 0, m, 1.7))


big_lens('lens_out', 850, 30.0)

# --------------------------------------------------------------- celownik: soczewki
eyecup, focus, objective = [bpy.data.objects[n] for n in ('eyecup', 'focus_ring', 'objective')]
carve(eyecup, cyl(14.6, 270, 330, SZ, m='paint'))
join('eyecup', eyecup, glass(294, 14.7, SZ, -1))
carve(focus, cyl(14.6, 320, 350, SZ, m='paint'))
carve(scope, cyl(13.6, 340, 440, SZ, m='paint'))
carve(objective, cyl(13.6, 425, 450, SZ, m='paint'), cyl(21.6, 449, 520, SZ, m='paint'))
join('objective', objective, glass(485, 21.7, SZ))
cross_ = [tube_x('r', [(0, 13.0), (4, 13.0)], [(0, 11.4), (4, 11.4)], 'brass', seg=48, bev=0.3), revolve('g', [(1.4, 0.4), (1.4, 11.5), (2.6, 11.5), (2.6, 0.4)], (0, 0, 0), 'quartz', seg=48, bev=0, close=False)]
cross_ += [box('h', 1.1, 2.9, -11.0, 11.0, -0.35, 0.35, 'bore', 0), box('v', 1.1, 2.9, -0.35, 0.35, -11.0, 11.0, 'bore', 0)]
move(Vector((398, 0, SZ)), join('reticle', *cross_))

# --------------------------------------------------------------- elektronika: kondensatory w łożu, dławik, przetwornica, płytka
bank = []
for y in (-10.6, 10.6):
    bank.append(revolve('b', [(594, 0.4), (594, 8.6), (595.6, 10.0), (712, 10.0), (713.2, 9.2), (715, 9.2), (716.2, 10.0), (720, 10.0), (721, 9.2), (721, 8.2), (719.6, 8.0), (719.6, 0.4)], (0, y, 0), 'blue', seg=40, bev=0, close=False))
    bank += [revolve('t', [(719.4, 0.4), (719.4, 3.0), (722.6, 3.0), (723, 2.2), (727, 2.2), (727, 0.4)], (0, y, z), 'brass', seg=16, bev=0, close=False) for z in (-4, 4)]
bank.append(box('bus', 723, 724.4, -13.4, 13.4, 1.6, 6.4, 'busbar', 0.2))
bank += [box('tie', x, x + 6, -21.2, 21.2, *z, 'steel', 0.2) for x in (616, 690) for z in ((-10.9, -10.1), (10.1, 10.9))]
bank += [box('mark', 602, 706, *sorted((y, y - 0.3)), -2.4, 2.4, 'ceramic', 0) for y in (-20.55,)]
move(Vector((0, 0, -55.6)), join('capacitor', *bank))


def choke(name, turns, wire, m, r=13.0):
    """Dławik impulsu: uzwojenie na karkasie z rdzeniem; przeładowany ma płaskownik i więcej miedzi."""
    out = [revolve('k', [(0, 5.0), (0, r + 5.0), (2.4, r + 5.0), (2.4, r - 2.0), (37.6, r - 2.0), (37.6, r + 5.0), (40, r + 5.0), (40, 5.0)], (0, 0, 0), 'textolite', seg=48, bev=0.3),
           revolve('f', [(-5, 0.4), (-5, 4.2), (-4.2, 5.0), (44.2, 5.0), (45, 4.2), (45, 0.4)], (0, 0, 0), 'slate', seg=32, bev=0, close=False)]
    out.append(tube('w', coil((2.8 + wire, 0, 0), (37.2 - wire, 0, 0), r - 2.0 + wire, turns, 0.4, 40), wire, m, seg=10))
    for x, s in ((1.2, -1), (38.8, 1)):
        out.append(box('l', x - 1.0, x + 1.0, -r - 2.6, -r + 3.0, r + 1.0, r + 10.0, 'brass', 0.3))
    return join(name, *out)


move(Vector((420, -1, -13)), choke('coil', 12, 1.35, 'copper'))
over = choke('coil_over', 7, 2.4, 'copper', 14.6)
lam = [tube_x('fin', [(x, 21.4), (x + 1.2, 21.4)], [(x, 14.4), (x + 1.2, 14.4)], 'bright', seg=48, bev=0) for x in (-1.6, 40.4)]
over = join('coil_over', over, *lam, box('plate', -2.0, 42, -9, 9, -24.0, -20.6, 'slate', 0.5))
move(Vector((420, -1, -13)), over)
tr = [box('core', 472, 508, -13, 13, -28, 1.6, 'blued', 0.4)]
for a, b in ((478, 485), (495, 502)):
    carve(tr[0], block(a, b, -20, 20, -22.4, -4.2, 'blued'))
tr += [box('lam', 471.7, 508.3, -12.6 + 3.1 * k, -12.0 + 3.1 * k, -28.3, 1.9, 'steel', 0) for k in range(9)]
tr.append(tube('w', [Vector((p, q, -20.4 + 1.9 * k + 0.47 * j)) for k in range(8) for j, (p, q) in enumerate(((481.4, -15.6), (498.6, -15.6), (498.6, 15.6), (481.4, 15.6)))], 1.0, 'copper', seg=8))
tr.append(box('tape', 480.6, 499.4, -15.8, 15.8, -16.6, -9.4, 'yellow', 0.8))
tr += [revolve('s', [(-16.8, 0.4), (-16.8, 2.0), (-12.6, 2.0), (-12.6, 0.4)], (x, 0, -1.6), 'brass', seg=14, bev=0, axis='Y', close=False) for x in (475, 490, 505)]
join('transformer', *tr)

rng = random.Random(7)
pcb = box('pcb', 0, 78, -1.0, 1.0, -17, 17, 'textolite', 0.2)
for x in (3.6, 74.4):
    for z in (-13.4, 13.4):
        carve(pcb, cross(1.7, x, z, 6, 'brass', 16))
el = [finish(pcb, 0.15)]
for k in range(5):
    x = 7 + rng.uniform(0, 14)
    z = -13 + 6.4 * k + rng.uniform(-1, 1)
    el.append(box('t', x, x + rng.uniform(26, 48), -1.25, -0.9, z, z + 0.9, 'copper', 0))
for k in range(8):
    el.append(revolve('r', [(-3.6, 0.3), (-3.6, 1.3), (-2.6, 1.6), (2.6, 1.6), (3.6, 1.3), (3.6, 0.3)], (9 + 6.4 * k, -3.0, 9.0 if k % 2 else 11.0), 'hull' if k % 3 else 'can', seg=14, bev=0, axis='Z', close=False))
for x, z in ((14, -4), (28, -5)):
    el.append(revolve('q', [(-7.2, 0.3), (-7.2, 3.9), (-6.6, 4.4), (-1.9, 4.4), (-1.9, 5.2), (-1.0, 5.2)], (x, 0, z), 'bright', seg=26, bev=0, axis='Y', close=False))
el.append(box('ic', 38, 58, -4.6, -1.4, -8, 0, 'paint', 0.3))
el += [box('leg', 39 + 2.6 * j, 40 + 2.6 * j, -2.6, -0.6, z, z + 1.2, 'bright', 0) for z in (-9.2, 0.0) for j in range(8)]
for x in (10, 20):
    el.append(revolve('c', [(-16.0, 0.3), (-16.0, 3.4), (-10.8, 3.4), (-10.2, 2.8), (-10.2, 0.3)], (x, -4.6, 0), 'blue', seg=22, bev=0, axis='Z', close=False))
el.append(revolve('trim', [(-6.4, 0.3), (-6.4, 4.4), (-1.0, 4.4), (-1.0, 0.3)], (66, 0, -3), 'blue', seg=8, bev=0, axis='Y', close=False))
el.append(revolve('trim', [(-7.2, 0.3), (-7.2, 2.2), (-6.3, 2.2), (-6.3, 0.3)], (66, 0, -3), 'brass', seg=18, bev=0, axis='Y', close=False))
el.append(box('conn', 40, 66, -7.0, -1.2, 10.4, 15.0, 'ceramic', 0.4))
el += [box('pin', 42 + 4.6 * j, 43.6 + 4.6 * j, -9.2, -6.8, 12.0, 13.6, 'brass', 0) for j in range(5)]
move(Vector((424, 17.0, -13.0)), join('board', *el))
run = [Vector((425, 6, 1)), Vector((455, 8, 2)), Vector((490, 9, -4)), Vector((515, 6, -8)), Vector((534, 4, -12))]
wires = [tube('w', [p + Vector((0, 2.2 * k, 1.2 * (k % 2))) for p in run], 1.1, m, seg=10) for k, m in enumerate(('hull', 'yellow', 'blue'))]
wires += [box('plug', 414, 426, 3.6, 12.8, -2, 4.6, 'ceramic', 0.5), box('plug', 533, 545, 2.0, 11.0, -15, -8.4, 'ceramic', 0.5), tube_x('band', [(470, 0.0), (474, 0.0)], [(470, 0.0), (474, 0.0)], 'paint', seg=6, bev=0)]
drop(wires.pop())
join('harness', *wires)

# --------------------------------------------------------------- ogniwo: puszka z modelu otwarta z boku, w środku akumulatorki
def path(s, bend):
    """Punkt i kąt osi ogniwa w odległości `s` od warg (łuk jak w magazynku AK)."""
    x, z, n = 444.0, -35.0, 24
    for i in range(n):
        t = math.radians(5 + bend * s * (i + 0.5) / n)
        x += math.sin(t) * s / n
        z -= math.cos(t) * s / n
    return Vector((x, 0, z)), math.radians(5 + bend * s)


def band(bend, s0, s1, lo, hi, y0, y1, m):
    """Bryła wzdłuż łuku ogniwa: od `s0` do `s1`, w poprzek od `lo` do `hi`."""
    a, b = [], []
    for i in range(15):
        c, t = path(s0 + (s1 - s0) * i / 14, bend)
        d = Vector((math.cos(t), 0, math.sin(t)))
        a.append(((c + d * lo).x, (c + d * lo).z))
        b.append(((c + d * hi).x, (c + d * hi).z))
    return prism('cut', a + b[::-1], y0, y1, m, bev=0)


def battery(seg=36):
    """Akumulatorek osią wzdłuż x, środkiem w zerze: puszka, koszulka z paskiem, dekiel z biegunem."""
    return [revolve('c', [(-26.2, 0.4), (-26.2, 13.6), (-25.6, 14.6), (22.4, 14.6), (23.4, 13.6), (23.4, 5.0), (26.2, 4.6), (26.2, 0.4)], (0, 0, 0), 'bright', seg=seg, bev=0, close=False),
            revolve('w', [(-23.0, 14.62), (-23.0, 14.95), (10.0, 14.95), (10.0, 14.62)], (0, 0, 0), 'can', seg=seg, bev=0),
            revolve('s', [(10.0, 14.62), (10.0, 14.95), (20.0, 14.95), (20.0, 14.62)], (0, 0, 0), 'yellow', seg=seg, bev=0)]


def lead(x):
    """Bryła tnąca wtyk z kablem: przy puszce od `x`, niżej z dala od jej łuku."""
    return prism('cut', [(x, -44), (x, -69), (503, -69), (503, -106), (530, -106), (560, -175), (820, -175), (820, -44)], -40, 40, 'brass', bev=0)


def end_plug(x, z):
    """Wtyk na końcu kabla, który wchodzi w gniazdo obejmy przedniej."""
    return join('p', revolve('a', [(z - 7, 0.4), (z - 7, 4.6), (z - 5, 5.6), (z + 3, 5.6), (z + 4, 4.4), (z + 4, 0.4)], (x, 0, 0), 'paint', seg=28, bev=0, axis='Z', close=False),
                revolve('b', [(z + 3.6, 0.4), (z + 3.6, 4.0), (z + 11, 4.0), (z + 12, 3.2), (z + 12, 0.4)], (x, 0, 0), 'brass', seg=24, bev=0, axis='Z', close=False))


def cell(o, tag, bend, end, n, step):
    """Dzieli bryłę ogniwa: puszka (`mag…`), klapa boczna, `n` akumulatorków z blaszkami łączącymi."""
    shell_, lid, pack = ('mag_tube', 'cell_cover', 'cells') if tag == '' else ('mag' + tag, 'cell_cover' + tag, 'cells' + tag)
    o.name = shell_
    cap = take(o, lid, band(bend, 14, end, -34.0, 25.0, -60, -16.4, 'steel'))
    carve(o, band(bend, 17, end - 4, -31.6, 23.0, -30, 16.4, 'can'))
    out = []
    for i in range(n):
        c, t = path(33.4 + step * i, bend)
        b = battery()
        side = 1 if i % 2 else -1
        for x in b:
            if side < 0:
                x.data.transform(Matrix.Rotation(math.pi, 4, 'Z'))
            x.data.transform(Matrix.Translation(c) @ Matrix.Rotation(-t, 4, 'Y') @ Matrix.Translation((-4.3, 0, 0)))
        out += b
        if i < n - 1:
            c2, t2 = path(33.4 + step * (i + 0.5), bend)
            tab = box('tab', side * 26.5 - 0.4, side * 26.5 + 0.4, -4.0, 4.0, -step * 0.62, step * 0.62, 'busbar', 0.1)
            tab.data.transform(Matrix.Translation(c2) @ Matrix.Rotation(-t2, 4, 'Y') @ Matrix.Translation((-4.3, 0, 0)))
            out.append(tab)
    join(pack, *out)
    for x in (430, 456):                                         # styki na górze ogniwa
        o = join(shell_, o, box('pole', x, x + 9, -6.5, 6.5, -36.5, -30.6, 'brass', 0.8))
    return o, cap


mag = base['mag']
shed(mag, lambda a, lo, hi: a < 600)
hose = copy(mag)
hose.name = 'cable'
shed(hose, lambda a, lo, hi: a > 9000)
shed(mag, lambda a, lo, hi: a < 9000)
mag = close(flaps(weld(mag)))
drop(take(mag, 'junk', block(380, 404.6, -40, 40, -90, -30, 'blued')))                  # skrawki zaczepu
plug = take(mag, 'plug', lead(487.4))
join('cable', hose, plug, end_plug(758.5, -90.0))
cell(mag, '', 0.194, 171, 5, 30.6)
big = load(os.path.join(ART, "gunpart_lr7_cell.glb"), OFF, 'ext_lr7_cell')['body']
shed(big, lambda a, lo, hi: 2500 < a < 9000)
hose = copy(big)
hose.name = 'cable_big'
shed(hose, lambda a, lo, hi: a > 9000)
shed(big, lambda a, lo, hi: a < 9000)
drop(split(big, 'junk', lambda c: c.x < 404.6, fill='blued', planes=[((404.6, 0, 0), (1, 0, 0))]))
close(flaps(weld(big)))
join('cable_big', hose, take(big, 'plug', lead(489.4)), end_plug(754.0, -98.0))
cell(big, '_big', 0.125, 268, 8, 30.6)

# --------------------------------------------------------------- soczewki z montażu
def head(id_):
    """Głowica z montażu bez postrzępionego kołnierza, który w grze stoi w obejmie."""
    o = flaps(weld(load(os.path.join(ART, "gunpart_%s.glb" % id_), OFF, 'ext_' + id_)['body']))
    drop(split(o, 'junk', lambda c: c.x < 774.4, fill='paint', planes=[((774.4, 0, 0), (1, 0, 0))]))
    return close(flaps(o))


focus_ = head('lr7_lens')
shed(focus_, lambda a, lo, hi: a < 600)
focus_.name = 'cone_focus'
carve(focus_, cyl(47.0, 884.0, 902, m='paint', seg=72), cyl(15.2, 760, 796, m='paint'), cyl(16, 795, 886, r1=44.0, m='paint', seg=64))
big_lens('lens_focus', 893, 46.6)
diff = head('lr7_diffuser')
shed(diff, lambda a, lo, hi: a < 600)
diff.name = 'cone_diff'
dish = []                                                        # płytka rozpraszająca: kwadratowe pryzmaciki w oprawie
dish.append(box('plate', 0, 3.0, -27, 27, -29, 29, 'quartz', 0.4))
for i in range(6):
    for j in range(6):
        y, z = -22.5 + 9.0 * i, -24.0 + 9.6 * j
        bm = bmesh.new()
        base_ = [bm.verts.new((2.9, y + p * 4.2, z + q * 4.5)) for p, q in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        tip_ = bm.verts.new((6.4, y, z))
        bm.faces.new(base_)
        for k in range(4):
            bm.faces.new((base_[k], base_[(k + 1) % 4], tip_))
        dish.append(obj('py', bm, 'quartz', smooth=1.0))
fr = box('fr', -2.0, 5.0, -31, 31, -33, 33, 'paint', 0)
carve(fr, block(-9, 9, -26.6, 26.6, -28.6, 28.6, 'paint'))
move(Vector((874, 0, -1.6)), join('lens_diff', finish(fr, 0.5), *dish))
for o in [o for o in bpy.data.objects if o.type == 'MESH' and any(m.name.startswith('ext') for m in o.data.materials)]:
    if not o.name.startswith('cable'):
        shed(o, lambda a, lo, hi: a < {'grip': 1500, 'mount': 900, 'handguard': 700, 'front_ring': 700}.get(o.name, 120))
    smooth(o)
make_tools(260, 1.5)

# --------------------------------------------------------------- układ widoku (mm; x wzdłuż broni, y w górę)
W = {"with": "frame"}
M = {"with": "mag_tube"}


def V(var, base, *a, **kw):
    """Część wariantu z montażu `var` w miejscu fabrycznej `base`; `piece` — podpis z układu, a nie nazwa z montażu."""
    return P(*a, opt=var, base=base, **kw)


LAYOUT = {
    "key": "lr7",
    "origin": [290.0, 145.0],
    "bore": [560.0, 890.0], "muzzle": 900.0,                     # głowica i wylot stożka (osad, szmatka)
    "lips": [444.0, -35.0],
    "tag_scale": 0.82, "tool_scale": 1.6,
    "view": [-50.0, -392.0, 1290.0, 362.0], "field_view": [-30.0, -400.0, 1240.0, 314.0], "swap_view": [150.0, -330.0, 1270.0, 300.0],
    "action": {"parts": ["carrier", "prism"], "travel": 80.0, "spring": "recoil_spring"},
    "work": [["rag", "rod"], ["rag", "lens_out"], ["brush", "radiator"], ["brush", "carrier"], ["rag", "frame"]],
    "oil": ["carrier", "recoil_guide", "selector"],
    "field_work": [["rag", "cone"], ["brush", "carrier"], ["rag", "frame"]],
    "field_oil": ["carrier", "recoil_spring"],
    "swap": {"kind": "screw", "part": "cone", "frame": [-20.0, 0.0], "old": [150.0, -170.0], "new": [150.0, 130.0], "gone": -330.0, "out": {}},
    # wymiana w pozostałych gniazdach (strip_slot.gd): ogniwo z przewodem; cewka pod pokrywą i nośnikiem migawki
    "swaps": {
        "feed": {"kind": "drop", "part": "mag_tube", "view": [20.0, -450.0, 1190.0, 130.0], "dir": [16.0, -150.0], "old": [-330.0, -130.0], "new": [404.0, -54.0],
                 "rock": [532.0, -34.0, 12.0], "tags": {"mag_tube": [0, 126], "mag_big": [0, 182]}},
        "action": {"kind": "open", "steps": 3, "part": "coil", "view": [140.0, -150.0, 900.0, 270.0], "dir": [0.0, 92.0], "old": [350.0, 140.0], "new": [200.0, 140.0],
                   "gone": [460.0, 0.0], "come": [0.0, 260.0],
                   "out": {"scope": [-92.0, 128.0, 0], "mount": [-92.0, 128.0, 0], "eyecup": [-92.0, 128.0, 0], "focus_ring": [-92.0, 128.0, 0], "objective": [-92.0, 128.0, 0], "reticle": [-92.0, 128.0, 0], "turret_cap": [-92.0, 128.0, 0],
                           "cover": [-104.0, 76.0, 1], "carrier": [-128.0, 52.0, 2], "recoil_guide": [-128.0, 52.0, 2], "recoil_spring": [-128.0, 52.0, 2], "igniter": [-128.0, 52.0, 2], "harness": [-128.0, 52.0, 2]},
                   "tags": {"cover": [-60, 30], "carrier": [-110, 0], "scope": [190, 4], "coil": [0, 46], "coil_over": [0, 66]}},
    },
    "parts": {
        # --- góra: celownik, dalej elektronika
        "eyecup": P((134.0, 292.0), "EYEPIECE", (0, 36), 11, **W),
        "focus_ring": P((184.0, 292.0), "FOCUS RING", (0, -40), 12, 30, ztag=[0, 28], **W),
        "scope": P((262.0, 292.0), "SCOPE TUBE", (0, 38), 10, soot=0.3, **W),
        "reticle": P((326.0, 292.0), "RETICLE", (0, -34), 14, 55, **W),
        "turret_cap": P((364.0, 304.0), "TURRET CAP", (0, 28), 13, **W),
        "objective": P((426.0, 292.0), "FRONT LENS", (0, -44), 13, ztag=[0, 32], **W),
        "mount": P((530.0, 290.0), "SCOPE MOUNT", (-10, 46), 9, **W),
        "sight_rear": P((652.0, 290.0), "REAR SIGHT", (4, 30), 40, **W),
        "board": P((742.0, 290.0), "CONTROL BOARD", (0, -32), 30, **W),
        "transformer": P((820.0, 290.0), "TRANSFORMER", (0, 32), 31, 20, **W),
        "coil": P((886.0, 290.0), "PUMP COIL", (0, -38), 32, 20, **W),
        "igniter": P((960.0, 288.0), "PIEZO IGNITER", (0, 32), 33, **W),
        "harness": P((1068.0, 290.0), "WIRING", (0, -28), 29, **W),
        "capacitor": P((1208.0, 290.0), "FLASH CAPACITORS", (0, 32), 28, 14, **W),
        # --- pokrywa, żerdź, suwadło; dalej wnętrze głowicy
        "cover": P((104.0, 190.0), "RECEIVER COVER", (0, 34), 19, soot=0.5, **W),
        "recoil_guide": P((336.0, 194.0), "SPRING GUIDE", (0, 30), 20, soot=0.4, field=[360.0, 214.0], ftag=[0, -28], flabel="RECOIL SPRING"),
        "recoil_spring": P((518.0, 194.0), "RECOIL SPRING", (0, -22), 21, soot=0.5, wear="springs", **{"with": "recoil_guide"}),
        "carrier": P((672.0, 190.0), "SHUTTER CARRIER", (0, -40), 22, soot=1.0, field=[640.0, 214.0], ftag=[0, -40]),
        "prism": P((768.0, 190.0), "Q-SWITCH PRISM", (0, 30), 23, 18, soot=0.5, **{"with": "carrier"}),
        "mirror_rear": P((840.0, 186.0), "REAR MIRROR", (0, -36), 26, 222, soot=0.4, **W),
        "barrel": P((990.0, 186.0), "LASER TUBE", (0, 44), 21, soot=0.8, wear="barrel", **W),
        "mirror_front": P((1140.0, 186.0), "OUTPUT MIRROR", (0, -36), 25, 140, soot=0.5, **W),
        "lens_neg": P((1214.0, 186.0), "BEAM EXPANDER", (0, 32), 8, 40, soot=0.4, **W),
        # --- oś broni: od stopki do stożka
        "buttplate": P((-22.0, 26.0), "BUTT PLATE", (22, 84), 45, **W),
        "stock": P((112.0, 34.0), "FOLDING STOCK", (30, -66), 44, **W),
        "cheek": P((112.0, 118.0), "CHEEK REST", (0, 34), 43, **W),
        "hinge": P((236.0, 56.0), "STOCK HINGE", (0, -40), 42, **W),
        "hinge_pin": P((236.0, 134.0), "HINGE PIN", (0, -40), 41, **W),
        "frame": P((434.0, 58.0), "RECEIVER", (-90, 28), 0, soot=0.7, field=[424.0, 20.0], ftag=[16, -144], rub=[-60.0, 4.0, 70.0, 12.0]),
        "radiator": P((706.0, 62.0), "HEAT SINK", (0, 56), 27, soot=0.6, **W),
        "front_ring": P((842.0, 44.0), "FRONT CLAMP", (0, -76), 24, 50, soot=0.4, **W),
        "cone": P((960.0, 62.0), "LENS CONE", (0, 60), 5, soot=0.9, field=[940.0, 20.0], ftag=[0, 60]),
        "lens_out": P((1096.0, 62.0), "EXIT LENS", (0, 44), 7, 222, soot=1.0, **{"with": "cone"}),
        # --- pręt, lampa, odbłyśnik; łoże
        "reflector": P((700.0, -36.0), "GILDED REFLECTOR", (0, -28), 24, -8, tilt=40.0, soot=0.5, **W),
        "rod": P((1000.0, -20.0), "RUBY ROD", (0, 20), 23, soot=0.6, **W),
        "lamp": P((1000.0, -72.0), "XENON FLASH LAMP", (0, 19), 22, soot=0.4, **W),
        "bracket": P((612.0, -70.0), "BRACKET", (-14, -44), 26, **W),
        "handguard": P((748.0, -120.0), "HANDGUARD", (0, -40), 25, **W),
        # --- zespół spustowy i drobnica
        "selector": P((330.0, -36.0), "SAFETY", (0, 26), 41, soot=0.4, **W),
        "hammer": P((436.0, -40.0), "HAMMER", (0, -32), 34, soot=0.6, **W),
        "hammer_spring": P((500.0, -40.0), "HAMMER SPRING", (0, 26), 35, **W),
        "trigger": P((556.0, -44.0), "TRIGGER", (0, -40), 37, ztag=[0, 32], **W),
        "disconnector": P((290.0, -104.0), "DISCONNECTOR", (0, -24), 38, **W),
        "disconnector_spring": P((344.0, -102.0), "DISC. SPRING", (0, 16), 39, **W),
        "mag_catch": P((404.0, -118.0), "CELL CATCH", (0, -32), 42, **W),
        "catch_spring": P((474.0, -112.0), "CATCH SPRING", (0, -20), 43, 40, **W),
        "pin_wire": P((290.0, -180.0), "PIN WIRE", (0, -22), 32, **W),
        "hammer_pin": P((372.0, -196.0), "PINS", (0, -26), 33, 70, ztag=[0, -14], **W),
        "trigger_pin": P((372.0, -182.0), "", (0, 14), 33, 70, twin="hammer_pin", **W),
        "guard": P((190.0, -110.0), "TRIGGER GUARD", (0, 34), 46, **W),
        "grip": P((36.0, -200.0), "PISTOL GRIP", (0, -72), 49, **W),
        "grip_screw": P((124.0, -190.0), "GRIP SCREW", (0, -54), 48, **W),
        "grip_nut": P((190.0, -190.0), "GRIP NUT", (0, 14), 50, 30, **W),
        # --- ogniwo
        "mag_tube": P((1190.0, -240.0), "CELL CASE", (0, 112), 1, soot=0.3, field=[1090.0, -200.0], ftag=[0, 112], flabel="POWER CELL"),
        "cell_cover": P((1056.0, -240.0), "CELL COVER", (0, 104), 2, soot=0.2, **M),
        "cells": P((936.0, -224.0), "BATTERY CELLS", (0, 100), 3, **M),
        "cable": P((600.0, -250.0), "PUMP CABLE", (0, 60), 4, **W),
        # --- części z montażu
        "mag_big": V("lr7_cell", "mag_tube", (1194.0, -232.0), "CELL CASE", (0, 156), 1, soot=0.3, drops=[], field=[1090.0, -210.0], ftag=[0, 156]),
        "cell_cover_big": V("lr7_cell", "cell_cover", (1098.0, -240.0), "CELL COVER", (-12, 142), 2, piece=True, soot=0.2, **{"with": "mag_big"}),
        "cells_big": V("lr7_cell", "cells", (1002.0, -246.0), "BATTERY CELLS", (-42, 134), 3, piece=True, **{"with": "mag_big"}),
        "cable_big": V("lr7_cell", "cable", (590.0, -248.0), "PUMP CABLE", (0, 60), 4, piece=True, **W),
        "coil_over": V("lr7_coil", "coil", (886.0, 290.0), "PUMP COIL", (0, -42), 32, 20, ztag=[0, 34], **W),
        "cone_focus": V("lr7_lens", "cone", (966.0, 62.0), "LENS CONE", (0, 66), 5, soot=0.9, field=[960.0, 20.0], ftag=[0, 66], stag=[0, 88]),
        "lens_focus": V("lr7_lens", "lens_out", (1112.0, 62.0), "EXIT LENS", (0, 58), 7, 222, piece=True, soot=1.0, **{"with": "cone_focus"}),
        "cone_diff": V("lr7_diffuser", "cone", (950.0, 62.0), "LENS CONE", (0, 58), 5, soot=0.9, field=[930.0, 20.0], ftag=[0, 58], stag=[0, 80]),
        "lens_diff": V("lr7_diffuser", "lens_out", (1136.0, 62.0), "DIFFUSER PLATE", (0, 48), 7, 222, piece=True, soot=1.0, **{"with": "cone_diff"}),
    },
}
