"""HKM-9 (miotacz ognia na komorze AK) w częściach (gun_strip.py): cięcia modelu `gun_hkm9.glb`, części z montażu i wnętrze z kodu.

Droga paliwa: butla z gazem w zbiorniku wypycha mieszankę rurką syfonową przez zawór zwrotny do zaworu z manometrem, stąd przewód pod osłoną
wraca do gniazda zaworu w komorze. Suwadło cofa iglicę z gniazda, paliwo idzie rurą do wtryskiwacza i zawirowywacza w dyszy, a rurka zapłonowa
i trzy naboje w uchwycie podpalają strumień. Zespół spustowy, żerdź i zaczep daje `gun_strip_ak.py`. Zamiast lufy wymienia się dyszę
(`swap.part`; gniazdo wylotu: SWAP_SLOT w strip_view.gd).
Układ pracy jak GUNS["hkm9"] w gun_meshy.py: x = 0 przy stopce kolby, oś rury z = 0; prawy bok broni (uchwyt, bezpiecznik) to y < 0."""
from gun_strip_ak import *
from gun_strip_solid import *

OFF = Vector((270, 0, -160))
D = Vector((15.0, 0, -16.0))                                     # komora M-83 → komora tej broni
ZG = 10.0                                                        # oś żerdzi i suwadła
ZT, RT = -74.0, 42.0                                             # oś i promień zbiornika


def box(name, x0, x1, y0, y1, z0, z1, m, bev=0.4):
    return prism(name, [(x0, z0), (x0, z1), (x1, z1), (x1, z0)], y0, y1, m, bev=bev)


def turned(prof, m, c=(0, 0, 0), seg=40, axis='X', bev=0):
    """Bryła toczona o pełnym środku."""
    return revolve('t', [(prof[0][0], 0.3)] + list(prof) + [(prof[-1][0], 0.3)], c, m, seg=seg, bev=bev, axis=axis, close=False)


def oring(name, x, r, w, z=0.0, m='paint'):
    """Uszczelka o przekroju `w` na promieniu `r`."""
    return revolve(name, [(x + w * math.cos(a), r + w * math.sin(a)) for a in (2 * math.pi * i / 12 for i in range(12))], (0, 0, z), m, seg=64, bev=0)


def sector(c, r0, a0, a1, r1=44.0):
    """Obrys wycinka pierścienia między kątami."""
    arc = [math.radians(a0 + (a1 - a0) * i / 12) for i in range(13)]
    return [(c[0] + r1 * math.cos(a), c[1] + r1 * math.sin(a)) for a in arc] + [(c[0] + r0 * math.cos(a), c[1] + r0 * math.sin(a)) for a in arc[::-1]]


def reskin(o, x0, x1, z, r0, m='bore', half=42.0):
    """Spód dyszy zlewa się w modelu z nabojem: zasłania go czysty wierzch obrócony o 180°. Ściany cięcia są ciemne, żeby szew nie świecił."""
    dup = copy(o)
    top_ = take(dup, 'skin', plate('cut', sector((0, z), r0 - 0.3, 89.2 - half, 90.8 + half), x0, x1, m, bev=0))
    top_.data.transform(Matrix.Translation((0, 0, z)) @ Matrix.Rotation(math.pi, 4, 'X') @ Matrix.Translation((0, 0, -z)))
    carve(o, plate('cut', sector((0, z), r0, 270 - half, 270 + half, 60.0), x0, x1, m, bev=0))
    drop(dup)
    return join(o.name, o, top_)


# --------------------------------------------------------------- komora i kolba z modelu gry
base = load(os.path.join(ART, "fp", "gun_hkm9.glb"), OFF)
drop(base['trigger'])                                            # strzępy kabłąka; język spustu w modelu to dwie skorupy — oba są z kodu
gun, front = close(flaps(weld(base['body']))), close(flaps(weld(base['front'])))
gun.name = 'frame'
tank = base['tank']
corner = copy(tank)                                              # przedni dolny róg komory trafił w modelu gry do zbiornika
shed(corner, lambda a, lo, hi: hi.x > 494)
shed(tank, lambda a, lo, hi: a < 3000)
tank = close(flaps(weld(tank)))
tank.name = 'tank'
print('OBJ', volume(gun), volume(front), volume(tank))

grip = take(gun, 'grip', prism('cut', [(212, -175), (212, -108), (246, -78), (254, -57.0), (262, -58.0), (316.6, -66.2), (316.6, -78), (311, -88), (311, -175)], -40, 40, 'handle', bev=0))
stock = take(gun, 'stock', block(-10, 246.6, -45, 45, -170, 20, 'wood'), 'park')
buttplate = take(stock, 'buttplate', prism('cut', [(-10, -20), (8.6, -20), (17.4, -140), (17.4, -170), (-10, -170)], -45, 45, 'paint', bev=0), 'wood')
drop(take(gun, 'junk', join('cut', block(319.6, 365.6, -30, 30, -82.4, -56.4, 'steel'))))                                      # język spustu z modelu
drop(take(gun, 'junk', block(367.4, 392, -30, 30, -110, -76.4, 'steel')))                                                       # szpic zaczepu
guard = take(gun, 'guard', prism('cut', [(250, -110), (250, -55.4), (300, -53.6), (344, -50.6), (392, -47.2), (392, -110)], -40, 40, 'steel', bev=0))
carve(guard, block(326, 349, -7.2, 7.2, -62, -40, 'steel'), block(369.2, 384.4, -6.4, 6.4, -95, -40, 'steel'))
shed(guard, lambda a, lo, hi: a < 200)
LEVER = [(297, -12), (297, -30), (308, -39.5), (330, -34), (368, -23.5), (402, -16), (402, 0), (372, -3), (372, -8.5), (320, -14), (312, -13)]   # bez szyny i nitu komory
lever = [take(gun, 'lever', prism('cut', LEVER, *sorted((s * 18.6, s * 60)), 'steel', bev=0), 'park') for s in (-1, 1)]
for o in lever:
    shed(o, lambda a, lo, hi: a < 700)
handle = take(gun, 'handle', block(460, 477, -70, -17.8, -10.5, 0.6, 'park'))
button = take(gun, 'button', block(244, 259.4, -6.8, 6.8, -4.6, 11, 'park'), 'bore')
trunnion = take(gun, 'trunnion', block(474.2, 496, -40, 40, 0.8, 40, 'park'))
cover = take(gun, 'cover', block(255, 474.2, -36, 36, 0.8, 48, 'park'))


def arch(name, pts, x0, x1):
    return plate(name, pts + [(-y, z) for y, z in pts[::-1]], x0, x1, 'park', bev=0)


ROOF = [(-16.4, -5), (-16.4, 0.4), (-13.0, 5), (-11.8, 9), (-11.0, 13), (-8.8, 17), (-5.8, 20.2), (-2, 21.2)]
rear = arch('cut', ROOF, 257, 480)
carve(rear, prism('cut', [(240, -10), (259.2, -10), (259.2, 2), (263, 4.4), (280, 22), (280, 60), (240, 60)], -50, 50, 'park', bev=0))
carve(cover, rear, block(402.4, 480, -40, 40, -5, 12.6, 'park'))
# komora: wanna z szynami, szczelina spustu, gniazdo rury
carve(gun, prism('cut', [(259, -52.4), (259, 20), (473, 20), (473, -40.4), (400, -44.6), (344, -48.4), (300, -51.6)], -16.8, 16.8, 'park', bev=0),
      block(322, 350, -4.4, 4.4, -66, -40, 'park'), block(369.2, 384.4, -6.4, 6.4, -60, -40, 'park'), cyl(10.2, 465, 489, m='bore'), cyl(12.9, 488.6, 500, m='bore'))
for y in (-1, 1):
    gun = join('frame', gun, prism('rail', [(262, -9.6), (262, -7.6), (470, -7.6), (470, -9.6)], *sorted((y * 13.2, y * 17.2)), 'park', bev=0.3))
shed(gun, lambda a, lo, hi: a < 400)
join('frame', gun, corner)

# --------------------------------------------------------------- przód z modelu: osłona, uchwyt nabojów, rurka zapłonowa, dysza
ring = take(front, 'ring', block(490, 503.5, -40, 40, -40, 40, 'park'))
trunnion = join('trunnion', trunnion, ring)
carve(trunnion, cyl(10.2, 465, 489, m='bore'), cyl(12.9, 488.6, 510, m='bore'))
NOZ = 888.5
nozzle = take(front, 'nozzle', cyl(22.75, NOZ, 1010, m='steel', seg=72), 'hull')
carve(front, cyl(20.6, 500, 834, m='blued', seg=72), cyl(13.7, 833, 873.2, m='steel'), cyl(12.9, 873, 900, m='steel'))
pilot = take(front, 'pilot', block(836, 873.3, -20, 20, -45, -13.9, 'steel'))
bracket = take(front, 'bracket', block(873.2, 888.7, -30, 30, -95, 25, 'steel'))
striker = take(front, 'striker', block(938.8, 980, -20, 20, -45, -20, 'paint'))
shells = [take(front, 'shell_%d' % (i + 1), block(888.6, 939, -20, 20, z0, z1, 'hull')) for i, (z0, z1) in enumerate(((-42.4, -15), (-61.8, -42.4), (-95, -61.8)))]
quarter = take(shells[2], 'quarter', plate('cut', sector((-1.45, -71.35), 0.2, 134.8, 225.2), 880, 950, 'hull', bev=0))   # naboje zlewają się ze sobą i z dyszą: cały nabój to cztery obroty czystego boku
for o in shells:
    drop(o)
for i in range(3):
    qs = [copy(quarter) for _ in range(4)]
    for k, o in enumerate(qs):
        o.data.transform(Matrix.Translation((0, 0, -71.35)) @ Matrix.Rotation(math.pi / 2 * k, 4, 'X') @ Matrix.Translation((0, 1.45, 71.35)))
    join('shell_%d' % (i + 1), *qs).data.transform(Matrix.Translation((0, 0, 19.6 * (2 - i))))
drop(quarter)
knob = take(front, 'knob', block(837, 850, -25, 25, -95, -50, 'paint'))
lugs = []
for x0, x1 in ((550.4, 569.8), (701.4, 720.4)):
    lugs.append(take(front, 'lug', carve(block(x0, x1, -18, 18, -40, -10, 'blued'), block(x0 - 1, x1 + 1, -10, 10, -50, 0, 'blued'), cyl(24.3, 540, 730, m='blued', seg=72))))
front.name = 'shroud'
reskin(nozzle, 880, 944, 0, 13.4)
carve(nozzle, cyl(10.4, 880, 904, m='bore'), cyl(12.8, 903, 950, m='bore', seg=64))

# --------------------------------------------------------------- zbiornik: obejmy, zawór, manometr, pokrywa
low = [take(tank, 'low', block(780, 796.6, -40, 40, -25.6, -5, 'blued')), take(tank, 'low', block(796.5, 834, 15.8, 40, -20, -5, 'blued')), take(tank, 'low', block(796.5, 834, -40, -15.8, -20, -5, 'blued'))]
front = join('shroud', front, *low)
carve(front, cyl(20.6, 770, 840, m='blued', seg=72))
shed(front, lambda a, lo, hi: lo.x > 833)
drop(take(tank, 'junk', block(780, 840, -40, 40, -15.0, 10, 'brass')))                                                         # skrawki osłony i rury nad manometrem
GC = (816.0, -35.6)                                              # oś manometru
rough = take(tank, 'rough', block(794, 838, -40, 40, -57.0, -5, 'brass'))
case = take(rough, 'case', cross(20.9, *GC, 17.8, 'brass', 72))


def wedge(a0, a1):
    """Wycinek płaszcza manometru między kątami."""
    return prism('cut', sector(GC, 17.4, a0, a1), -18.4, 18.4, 'bore', bev=0)


rims = []                                                        # wierzch zlewa się z osłoną: zasłania go czysty lewy bok w kilku obrotach
for a0, turn in ((145, 35), (145, 90), (145, 145), (145, 200), (162, -38)):
    dup = copy(case)
    side = take(dup, 'rim', wedge(a0, 200))
    drop(dup)
    side.data.transform(Matrix.Translation((GC[0], 0, GC[1])) @ Matrix.Rotation(math.radians(turn), 4, 'Y') @ Matrix.Translation((-GC[0], 0, -GC[1])))
    rims.append(side)
carve(case, wedge(-55, 55), wedge(55, 165), wedge(200, 238))
stem = take(rough, 'stem', block(806, 828, -9, 9, -62, -50, 'brass'))
drop(rough)                                                      # skrawki osłony
wheel = take(tank, 'wheel', block(829.7, 850, -40, 40, -95, -50, 'paint'))
wheel = join('valve_knob', wheel, knob)               # nie „…_wheel”: import Godota robi z takiej nazwy koło pojazdu
valve = take(tank, 'valve', block(805.0, 829.8, -40, 40, -95, -50, 'brass'))
straps = []
for i, (x0, x1) in enumerate(((550.4, 569.8), (701.4, 720.4))):
    s = take(tank, 'clamp_%d' % (i + 1), carve(block(x0, x1, -60, 60, -160, -20, 'blued'), cyl(RT + 0.4, 540, 730, ZT, m='olive', seg=96)))
    straps.append(join('clamp_%d' % (i + 1), s, lugs[i]))
cap = take(tank, 'tank_cap', block(480, 512.8, -60, 60, -130, -20, 'olive'))


def hollow(tank_, cap_, r, x0, seam):
    """Drąży zbiornik i pokrywę; pokrywa wchodzi w płaszcz gwintowanym kołnierzem."""
    carve(tank_, turned([(seam - 3, r - 2.2), (752, r - 2.2), (766, r - 7), (778, r - 18), (784, 9.4), (810, 9.4)], 'olive', (0, 0, ZT), 72))
    carve(cap_, turned([(x0 + 3, 6), (x0 + 6, r - 16), (x0 + 14, r - 7), (x0 + 22, r - 4), (seam + 2, r - 4)], 'olive', (0, 0, ZT), 72))
    lip = tube_x('lip', [(seam - 3, r - 2.6)] + thread(seam, seam + 13, r - 2.6, 2.2, 0.9), [(seam - 3, r - 5.4), (seam + 13, r - 5.4)], 'steel', z=ZT, seg=72, bev=0)
    return join(cap_.name, cap_, lip)


cap = hollow(tank, cap, RT, 485, 512.8)
oring('tank_seal', 513.6, RT - 1.0, 1.7, ZT)
# butla z gazem na pokrywie: wypycha paliwo
bt = [turned([(536, 3), (537, 9), (541, 14), (547, 15.6), (640, 15.6), (648, 13.6), (654, 8), (657, 5.4), (664, 5.4)], 'slate', (0, 0, -62), 48),
      turned([(662, 7.6), (672, 7.6), (673, 6.6), (678, 4.0), (684, 4.0)], 'brass', (0, 0, -62), 6), tube_x('w', [(664, 9.4), (670, 9.4)], [(664, 7.0), (670, 7.0)], 'steel', z=-62, seg=30, bev=0.4),
      revolve('m', [(604, 15.65), (604, 15.9), (616, 15.9), (616, 15.65)], (0, 0, -62), 'yellow', seg=48, bev=0)]
bt += [revolve('h', [(x, 15.7), (x, 17.2), (x + 6, 17.2), (x + 6, 15.7)], (0, 0, -62), 'steel', seg=48, bev=0.2) for x in (556, 588)]
join('gas_bottle', *bt)
# rurka syfonowa z koszem ssącym
run = [Vector((768, 0, ZT)), Vector((756, 0, -76)), Vector((744, 0, -84)), Vector((734, 0, -92)), Vector((720, 0, -96)), Vector((640, 0, -97)), Vector((566, 0, -97)), Vector((556, 0, -97.3)), Vector((549, 0, -98.8))]
sy = [tube('s', run, 3.4, 'copper', seg=16), turned([(766, 5.4), (767, 8.2), (776, 8.2), (777, 5.4), (780, 4.6)], 'brass', (0, 0, ZT), 6)]
bas = tube_x('b', [(0, 7.0), (2, 8.0), (4, 8.0), (4.6, 7.0), (23, 7.0), (23.6, 8.0), (26, 8.0), (27, 6.6)], [(0, 5.6), (27, 5.6)], 'brass', seg=40, bev=0)
for k in range(5):
    for y in (-1, 1):
        carve(bas, block(6.0 + 3.4 * k, 7.7 + 3.4 * k, *sorted((y * 2.0, y * 12)), -20, 20, 'brass'))
bas = [bas, turned([(1, 5.7), (26, 5.7)], 'follower', seg=32)]
for o in bas:
    o.data.transform(Matrix.Translation((551, 0, -98.4)) @ Matrix.Rotation(math.radians(-12), 4, 'Y') @ Matrix.Rotation(math.pi, 4, 'Z'))
join('siphon', *sy, *bas)
# zawór zwrotny w szyjce: kosz, sprężyna, kulka
cv = [turned([(778, 8.0), (779, 9.0), (785, 9.0), (786, 8.0)], 'brass', (0, 0, ZT), 6), tube_x('t', [(786, 7.6)] + thread(787, 794, 7.8, 1.5, 0.7) + [(795, 7.0)], [(786, 5.4), (795, 5.4)], 'brass', z=ZT, seg=40, bev=0)]
cv += [box('p', 794, 808, *sorted((s * 5.2, s * 6.8)), ZT - 1.6, ZT + 1.6, 'brass', 0.3) for s in (-1, 1)]
cv += [tube('k', coil((795, 0, ZT), (805, 0, ZT), 4.2, 5, 0.6, 18), 0.6, 'spring', seg=8), tube_x('e', [(806.6, 7.0), (809, 7.0)], [(806.6, 2.4), (809, 2.4)], 'brass', z=ZT, seg=36, bev=0.3)]
cv.append(turned([(790 + 4.6 * (1 - math.cos(a)), 4.6 * math.sin(a) + 0.31) for a in (math.pi * i / 14 for i in range(15))], 'bright', (0, 0, ZT), 28))
join('check_valve', *cv)
# zawór: gniazdo, wrzeciono z dławnicą, pokrętło
ZV = -72.6
carve(valve, cyl(9.0, 800, 812, ZV, m='brass'), cyl(6.4, 811, 832, ZV, m='brass'))
carve(wheel, cyl(3.4, 824, 843, ZV, m='brass'))
vs = [turned([(811, 1.6), (814, 4.8), (817, 4.8), (817.6, 3.0), (820, 3.0)] + thread(820, 830, 5.6, 1.5, 0.8) + [(830.4, 3.2), (842, 3.2), (842.6, 2.6)], 'bright', (0, 0, ZV), 36),
      turned([(812.6, 5.0), (812.8, 6.2), (815.6, 6.2), (816, 5.0)], 'paint', (0, 0, ZV), 36), tube_x('n', [(831, 6.0), (836, 6.0)], [(831, 3.3), (836, 3.3)], 'brass', z=ZV, seg=6, bev=0)]
join('valve_stem', *vs)
# manometr: rurka Bourdona, segment zębaty, kółko i wskazówka
for o in (case, *rims):
    carve(o, revolve('cut', [(-13.6, 16.8), (12.4, 16.8)], (GC[0], 0, GC[1]), 'brass', seg=60, bev=0, axis='Y', close=False))
join('gauge', case, stem, *rims)


def about(r, a, y):
    return Vector((GC[0] + r * math.cos(math.radians(a)), y, GC[1] + r * math.sin(math.radians(a))))


tb = tube('b', [about(12.4, -90 - 270 * i / 40, 0) for i in range(41)], 2.3, 'brass', seg=14)
tb.data.transform(Matrix.Diagonal((1, 1.7, 1, 1)))
gm = [tb, turned([(-13.5, 6.4), (-5, 6.4)], 'brass', (GC[0], 0, GC[1] - 8.6), 24, 'Y'), box('s', GC[0] - 4, GC[0] + 4, -4, 4, GC[1] - 16.6, GC[1] - 9.6, 'brass', 0.6)]
gm.append(turned([(-13.4, 15.8), (-11.8, 15.8)], 'steel', (GC[0], 0, GC[1]), 60, 'Y', 0.2))
gm.append(turned([(-8, 1.5), (11, 1.5)], 'bright', (GC[0], 0, GC[1]), 16, 'Y'))
teeth = 22
gear = revolve('g', [(4.2, 0.5), (4.2, 3.8), (6.4, 3.8), (6.4, 0.5)], (GC[0], 0, GC[1]), 'brass', seg=16, bev=0, axis='Y', close=False)
sec = prism('q', [(GC[0] + 1.6, GC[1] - 9)] + [(GC[0] + 1.6 + (7.0 if i % 2 else 6.2) * math.cos(math.radians(30 + 120 * i / teeth)), GC[1] - 9 + (7.0 if i % 2 else 6.2) * math.sin(math.radians(30 + 120 * i / teeth))) for i in range(teeth + 1)],
            4.4, 6.2, 'steel', bev=0)
gm += [gear, sec, tube('l', [about(12.4, 0, 0), about(12.4, 0, 5.0), Vector((GC[0] + 5, 5.4, GC[1] - 7))], 0.7, 'steel', seg=8)]
gm.append(tube('h', [Vector((GC[0] + (1.6 + 0.052 * i) * math.cos(0.5 * i), 7.6, GC[1] + (1.6 + 0.052 * i) * math.sin(0.5 * i))) for i in range(60)], 0.24, 'spring', seg=5))                              # włos spiralny
join('gauge_movement', *gm)

# --------------------------------------------------------------- droga paliwa: przewód, gniazdo z iglicą, rura, wtryskiwacz, zawirowywacz
fl = [tube('f', [Vector(p) for p in ((800, 0, -17), (790, 0, -16.8), (700, 0, -16.8), (600, 0, -16.8), (530, 0, -16.8), (518, 0, -16.9), (510, 0, -17.2))], 2.5, 'copper', seg=14)]
for x, s in ((800, 1), (510, -1)):
    fl.append(turned(sorted([(x - 12 * s, 2.6), (x - 11 * s, 3.4), (x - 2 * s, 3.4), (x, 3.0)]), 'brass', (0, 0, -17), 6))
    fl.append(revolve('b', [(-3.2, 0.3), (-3.2, 3.6), (3.2, 3.6), (3.2, 0.3)], (x + 1.6 * s, 0, -16.6), 'brass', seg=24, bev=0, axis='Y', close=False))
join('fuel_line', *fl)
seat = [tube_x('s', [(474.6, 8.4), (475.4, 10.0), (487.4, 10.0), (488.4, 9.0)], [(474.6, 5.6), (480, 5.2), (485, 3.0), (488.4, 3.0)], 'brass', seg=48, bev=0),
        tube_x('h', [(462, 9.4), (474.4, 9.4)], [(462, 5.4), (474.4, 5.4)], 'brass', seg=6, bev=0.4)]
join('valve_seat', *seat, oring('o', 477.6, 9.6, 0.9), oring('o', 484.4, 9.6, 0.9))
nd = [turned([(424, 3.4), (425, 4.4), (431, 4.4), (432, 3.2), (436, 3.2), (436.6, 4.8), (440, 4.8), (440.6, 3.2), (470, 3.2), (476, 3.0), (486.6, 0.7)], 'bright', seg=36)]
nd += [revolve('p', [(456 + 3.4 * k, 3.25), (456 + 3.4 * k, 4.6), (458.6 + 3.4 * k, 4.6), (458.6 + 3.4 * k, 3.25)], (0, 0, 0), 'paint' if k % 2 else 'brass', seg=36, bev=0) for k in range(3)]
join('needle', *nd)
bar = tube_x('barrel', [(489, 11.4), (490, 12.5)] + [(503, 12.5), (860, 12.5), (NOZ - 0.4, 12.5), (NOZ, 10.1)] + thread(NOZ + 0.4, 902, 10.1, 1.7, 0.8) + [(902.6, 9.2)], [(489, 8.6), (902.6, 8.6)], 'blued', seg=64, bev=0)
nut = tube_x('n', [(504.4, 15.4), (505.2, 16.6), (514.8, 16.6), (515.6, 15.4)], [(504.4, 12.4), (515.6, 12.4)], 'park', seg=6, bev=0)
collar = tube_x('c', [(828, 12.6), (828.8, 14.0), (836.2, 14.0), (837, 12.6)], [(828, 12.4), (837, 12.4)], 'steel', seg=48, bev=0)
boss = turned([(-14.6, 5.0), (-10.8, 5.0)], 'steel', (844.6, 0, 0), 28, 'Z')                                                   # gniazdo rurki zapłonowej
join('barrel', bar, nut, collar, boss)
jt = [tube_x('j', thread(876, 892, 8.4, 1.6, 0.7) + [(892.6, 7.6), (893, 8.4), (899, 8.4), (900, 7.4), (909, 4.0), (910, 3.4)], [(876, 5.2), (898, 5.2), (906, 1.5), (910, 1.5)], 'brass', seg=40, bev=0)]
jt.append(oring('o', 891.4, 7.9, 0.8))
join('jet', *jt)
sw = [tube_x('r', [(912, 9.4), (912.6, 9.9), (924.4, 9.9), (925, 9.4)], [(912, 8.6), (925, 8.6)], 'steel', seg=48, bev=0), turned([(911, 2.0), (913, 3.0), (924, 3.0), (928, 0.8)], 'steel', seg=28)]
for k in range(8):                                               # łopatki skręcone o 55° na długości
    bm = bmesh.new()
    rows = []
    for i in range(7):
        a = math.radians(45 * k + 55 * i / 6)
        t = Vector((0, -math.sin(a), math.cos(a))) * 0.45
        rows.append([bm.verts.new(Vector((912.6 + 11.8 * i / 6, r * math.cos(a), r * math.sin(a))) + t * q) for r, q in ((2.6, -1), (8.8, -1), (8.8, 1), (2.6, 1))])
    for a_, b_ in zip(rows, rows[1:]):
        for j in range(4):
            bm.faces.new((a_[j], a_[(j + 1) % 4], b_[(j + 1) % 4], b_[j]))
    bm.faces.new(rows[0])
    bm.faces.new(rows[-1])
    sw.append(obj('v', bm, 'bright', smooth=50))
join('swirler', *sw)


def mesh_disc(name, x, r, step=3.0):
    """Siatka przeciwogniowa: drut w pierścieniu."""
    out = [tube_x('r', [(x - 2.4, r - 0.4), (x - 2, r), (x + 2, r), (x + 2.4, r - 0.4)], [(x - 2.4, r - 2.2), (x + 2.4, r - 2.2)], 'brass', seg=48, bev=0)]
    n = int((r - 2.4) / step)
    for i in range(-n, n + 1):
        h = math.sqrt((r - 1.6) ** 2 - (i * step) ** 2)
        out.append(tube('w', [Vector((x - 0.4, i * step, -h)), Vector((x - 0.4, i * step, h))], 0.5, 'copper', seg=6))
        out.append(tube('w', [Vector((x + 0.4, -h, i * step)), Vector((x + 0.4, h, i * step))], 0.5, 'copper', seg=6))
    return join(name, *out)


mesh_disc('screen', 946.4, 12.6)

# --------------------------------------------------------------- suwadło, zespół spustowy, okucia
top = revolve('t', [(402, 9.0), (472, 9.0)], (0, 0, ZG), 'park', seg=48, bev=0.6, close=False)
low_ = prism('low', [(402, -8), (402, ZG), (472, ZG), (472, -9), (446, -9), (440, -12), (420, -12), (414, -8)], -11.0, 11.0, 'park', bev=0.8)
for o in (top, low_):
    boolean(o, revolve('cut', [(390, 6.8), (456, 6.8)], (0, 0, ZG), 'park', seg=32, bev=0, close=False))
boolean(low_, revolve('cut', [(420, 5.2), (480, 5.2)], (0, 0, 0), 'bore', seg=32, bev=0, close=False))
runs = [prism('run', [(406, -7.4), (406, -1.4), (470, -1.4), (470, -7.4)], *sorted((s * 10.4, s * 14.6)), 'park', bev=0.6) for s in (-1, 1)]
root = prism('root', [(460.6, -9), (460.6, 0.4), (475.6, 0.4), (475.6, -9)], -18.4, -10.0, 'park', bev=0.8)
join('carrier', top, low_, *runs, root, handle)
BC = Vector((252.6, 0, 3.0))
recoil(Vector((13.0, 0, ZG - 24.0)), join('button', button, tube('b', [BC, BC + Vector((9, 0, 5.0))], 4.0, 'park', seg=24)))
blade = prism('blade', [(330, -52), (347, -52), (344.6, -58), (341.6, -63.4), (341.0, -69), (343.6, -75.4), (348.8, -80.0), (346.6, -82), (339.6, -77.8), (335.0, -70.6), (332.6, -61.6)], -4.0, 4.0, 'steel', bev=1.1)
fire_group(D, blade, auto=False)
ax = revolve('axle', [(-19.8, 5.0), (19.8, 5.0)], (308.0, 0, -26.0), 'steel', seg=28, bev=0.3, axis='Y', close=False)
stop = prism('stop', [(303, -30), (313, -30), (321, -38), (323, -34.6), (314, -21), (303, -21.4)], 1.0, 6.0, 'steel', bev=0.6)
join('selector', *lever, ax, stop)
furniture(Vector((9.0, 0, -23.0)), Vector((15.0, 0, -12.6)))
tip = prism('tip', [(369.6, -72), (381.6, -72), (380.6, -83), (377.8, -89.6), (375.4, -89.0), (373.4, -80)], -5.6, 5.6, 'park', bev=0.8)
mag_catch(Vector((8.6, 0, -11.6)), tip)


# --------------------------------------------------------------- mieszalnik dodatku: ampuła w obejmie (gorąca mieszanka — dwie i podgrzewacz)
def ampoule(y, m):
    return [turned([(404, 2.2), (405, 5.2), (406.6, 6.0), (431, 6.0), (434, 4.4), (437, 1.8), (440, 1.8)], m, (0, y, -35.6), 32), turned([(399, 5.6), (400, 6.6), (405.6, 6.6), (406.2, 5.8)], 'brass', (0, y, -35.6), 32)]


def mixer(name, ys, m):
    w = max(abs(y) for y in ys) + 8.4
    out = [box('a', 390, 401, -w, w, -43.4, -28.0, 'brass', 0.9), box('b', 436, 445, -w, w, -42.4, -28.0, 'brass', 0.9), box('r', 399, 438, -w, -w + 1.8, -38.0, -33.4, 'steel', 0.3), box('r', 399, 438, w - 1.8, w, -38.0, -33.4, 'steel', 0.3)]
    for y in ys:
        out += ampoule(y, m)
    out.append(turned([(444.6, 4.6), (451, 4.6), (451.6, 2.6), (456, 2.6)], 'brass', (0, 0, -35.4), 6))
    out.append(turned([(-28.4, 3.6), (-25.4, 3.6), (-25, 2.4), (-23.4, 2.4)], 'steel', (395.6, 0, 0), 18, 'Z'))
    return join(name, *out)


mixer('mixer', (0.0,), 'yellow')
hot = mixer('mixer_hot', (-7.0, 7.0), 'ruby')
fins = [tube('h', coil((409, y, -35.6), (429, y, -35.6), 6.9, 7, 0.4, 20), 0.6, 'copper', seg=8) for y in (-7.0, 7.0)]
join('mixer_hot', hot, *fins)

# --------------------------------------------------------------- duży zbiornik z montażu, dopasowany do zaworu fabrycznego
big = load(os.path.join(ART, "gunpart_hkm_tank.glb"), OFF, 'ext_hkm_tank')['body']
shed(big, lambda a, lo, hi: a < 9000)
drop(split(big, 'junk', lambda c: c.x < 497.0, fill='olive', planes=[((497.0, 0, 0), (1, 0, 0))]))
big = close(flaps(weld(big)))
big.name = 'tank_big'
RB = 49.6
fit = Matrix.Translation((497, 0, ZT)) @ Matrix.Scale(307.0 / 341.0, 4, (1, 0, 0)) @ Matrix.Translation((-497, 0, 79.6))
big.data.transform(fit)
carve(big, carve(block(490, 560, -60, 60, -60, 10, 'olive'), cyl(RB + 0.5, 480, 570, ZT, m='olive', seg=96)))                    # skrawek rogu komory na płaszczu
for i, x in enumerate((585.0, 740.0)):
    xm = 497 + (x - 497) * 307.0 / 341.0
    s = take(big, 'clamp_%d_big' % (i + 1), carve(block(xm - 9.6, xm + 9.6, -70, 70, -170, -15, 'blued'), cyl(RB + 0.7, xm - 20, xm + 20, ZT, m='olive', seg=96)))
    shed(s, lambda a, lo, hi: a < 200)
capb = copy(bpy.data.objects['tank_cap'])
drop(capb)
capb = load(os.path.join(ART, "fp", "gun_hkm9.glb"), OFF)
for k in [k for k in capb if k != 'tank']:
    drop(capb[k])
capb = capb['tank']
shed(capb, lambda a, lo, hi: a < 3000)
capb = close(flaps(weld(capb)))
drop(take(capb, 'junk', block(512.8, 900, -70, 70, -170, 10, 'olive')))
capb.name = 'tank_cap_big'
capb.data.transform(Matrix.Translation((512.8 - 15.8, 0, ZT)) @ Matrix.Diagonal((1, RB / RT, RB / RT, 1)) @ Matrix.Translation((-512.8, 0, -ZT)))
hollow(big, capb, RB, 469.2, 497.0)
oring('tank_seal_big', 497.8, RB - 1.0, 1.9, ZT)


# --------------------------------------------------------------- dysze z montażu
def head(id_, cut):
    o = close(flaps(weld(load(os.path.join(ART, "gunpart_%s.glb" % id_), OFF, 'ext_' + id_)['body'])))
    h = take(o, 'head', cut)
    drop(o)
    shed(h, lambda a, lo, hi: a < 600)
    return h


def oval(ry, rz, x0, x1, y=0.0, z=0.0):
    return plate('cut', [(y + ry * math.cos(2 * math.pi * i / 72), z + rz * math.sin(2 * math.pi * i / 72)) for i in range(72)], x0, x1, 'steel', bev=0)


long_ = head('hkm_nozzle', oval(24.2, 22.2, 943.6, 1062, 1.3))
long_.data.transform(Matrix.Translation((0, -1.3, 0)))
reskin(long_, 940, 1004, 0.2, 14.2)
carve(long_, cyl(11.0, 930, 960, m='bore'), cyl(13.6, 959, 990, m='bore'))
ext = tube_x('e', [(NOZ, 12.0), (NOZ + 0.8, 12.8), (943.8, 12.8)], [(NOZ, 10.4), (943.8, 10.4)], 'blued', seg=64, bev=0)
hexn = [tube_x('h', [(x, 14.6), (x + 1, 15.8), (x + 9, 15.8), (x + 10, 14.6)], [(x, 12.6), (x + 10, 12.6)], 'park', seg=6, bev=0) for x in (891, 933.6)]
join('nozzle_long', long_, ext, *hexn)
mesh_disc('screen_long', 983.4, 13.5)
gel = head('hkm_gel', turned([(901.4, 25.7), (956, 25.7), (962, 23.4), (976, 23.4), (1022, 25.4)], 'steel', (0, 0, 1.3), 72))
reskin(gel, 896, 976, 1.3, 14.6)
carve(gel, cyl(10.4, 890, 934, m='bore'), cyl(8.0, 930, 1000, m='bore'))
neck = tube_x('n', [(NOZ, 12.6), (NOZ + 1, 14.2), (901.6, 14.2)], [(NOZ, 10.4), (901.6, 10.4)], 'steel', seg=48, bev=0)
join('nozzle_gel', gel, neck)
plate_ = tube_x('p', [(928, 9.6), (928.6, 10.3), (932.4, 10.3), (933, 9.6)], [(928, 2.0), (933, 2.0)], 'brass', seg=48, bev=0)
for k in range(8):
    a = math.pi / 4 * k
    carve(plate_, cyl(1.5, 920, 940, 6.2 * math.sin(a), 6.2 * math.cos(a), m='bore', seg=18))
plate_.name = 'gel_plate'

for o in [o for o in bpy.data.objects if o.type == 'MESH' and any(m.name.startswith('ext') for m in o.data.materials)]:
    shed(o, lambda a, lo, hi: a < 100)
    smooth(o)
make_tools(260, 1.5)

# --------------------------------------------------------------- układ widoku (mm; x wzdłuż broni, y w górę)
W = {"with": "frame"}
M = {"with": "tank"}
N = {"with": "nozzle"}


def V(var, base, *a, **kw):
    """Część wariantu z montażu `var` w miejscu fabrycznej `base`; `piece` — podpis z układu, a nie nazwa z montażu."""
    return P(*a, opt=var, base=base, **kw)


LAYOUT = {
    "key": "hkm9",
    "origin": [270.0, 160.0],
    "bore": [560.0, 990.0], "muzzle": 1000.0,                    # rura i wylot dyszy (osad, szmatka)
    "lips": [470.0, -30.0],
    "tag_scale": 0.82, "tool_scale": 1.6,
    "view": [-50.0, -392.0, 1290.0, 362.0], "field_view": [-30.0, -400.0, 1240.0, 314.0], "swap_view": [190.0, -360.0, 1330.0, 281.0],
    "action": {"parts": ["carrier", "needle"], "travel": 52.0, "spring": "recoil_spring"},
    "work": [["rod", "barrel"], ["brush", "nozzle"], ["rag", "screen"], ["brush", "carrier"], ["rag", "frame"]],
    "oil": ["carrier", "valve_stem", "selector"],
    "field_work": [["brush", "nozzle"], ["brush", "carrier"], ["rag", "frame"]],
    "field_oil": ["carrier", "recoil_spring"],
    "swap": {"kind": "screw", "part": "nozzle", "frame": [-20.0, 0.0], "old": [150.0, -170.0], "new": [150.0, 130.0], "gone": -330.0, "out": {}},
    # wymiana w pozostałych gniazdach (strip_slot.gd): zbiornik z obejmami; mieszalnik pod pokrywą i nośnikiem zaworu
    "swaps": {
        "feed": {"kind": "draw", "part": "tank", "view": [60.0, -390.0, 1160.0, 70.0], "dir": [0.0, -120.0], "old": [-300.0, -150.0], "new": [300.0, -150.0],
                 "tags": {"tank": [0, -78], "tank_big": [0, -84]}},
        "action": {"kind": "open", "steps": 2, "part": "mixer", "view": [130.0, -140.0, 850.0, 220.0], "dir": [0.0, 86.0], "old": [320.0, 116.0], "new": [170.0, 116.0],
                   "gone": [460.0, 0.0], "come": [0.0, 240.0],
                   "out": {"cover": [-104.0, 92.0, 0], "carrier": [-104.0, 48.0, 1], "needle": [-104.0, 48.0, 1], "recoil_guide": [-104.0, 48.0, 1], "recoil_spring": [-104.0, 48.0, 1]},
                   "tags": {"cover": [0, 30], "carrier": [-30, -27], "mixer": [0, 34], "mixer_hot": [0, 54]}},
    },
    "parts": {
        # --- góra: gniazdo z iglicą i mieszalnik; dalej zawór zbiornika
        "trunnion": P((164.0, 290.0), "FRONT TRUNNION", (0, 34), 27, 40, **W),
        "valve_seat": P((236.0, 290.0), "VALVE SEAT", (0, -32), 26, 30, soot=0.5, **W),
        "needle": P((318.0, 290.0), "VALVE NEEDLE", (0, 28), 23, soot=0.4, **{"with": "carrier"}),
        "mixer": P((436.0, 290.0), "FUEL MIXER", (0, -34), 28, **W),
        "fuel_line": P((646.0, 312.0), "FUEL LINE", (0, 24), 25, **W),
        "check_valve": P((560.0, 268.0), "CHECK VALVE", (0, -30), 7, **M),
        "valve_stem": P((700.0, 268.0), "VALVE STEM", (0, 23), 5, **M),
        "valve": P((850.0, 290.0), "TANK VALVE", (0, -34), 6, **M),
        "valve_knob": P((924.0, 290.0), "VALVE WHEEL", (0, 32), 4, 50, **M),
        "gauge": P((1010.0, 290.0), "PRESSURE GAUGE", (0, -40), 3, 172, ztag=[0, 29], **M),
        "gauge_movement": P((1092.0, 290.0), "GAUGE MOVEMENT", (0, 34), 4, 172, **M),
        "swirler": P((1172.0, 290.0), "SWIRLER", (0, -30), 11, 40, soot=0.6, **W),
        "jet": P((1236.0, 290.0), "FUEL JET", (0, 30), 12, 20, soot=0.6, **W),
        # --- pokrywa, żerdź, suwadło; rura paliwowa
        "cover": P((80.0, 196.0), "RECEIVER COVER", (0, 30), 19, soot=0.4, **W),
        "recoil_guide": P((306.0, 200.0), "SPRING GUIDE", (0, 28), 20, soot=0.3, field=[360.0, 214.0], ftag=[0, -28], flabel="RECOIL SPRING"),
        "recoil_spring": P((490.0, 200.0), "RECOIL SPRING", (0, -22), 21, soot=0.4, wear="springs", **{"with": "recoil_guide"}),
        "carrier": P((630.0, 200.0), "VALVE CARRIER", (0, -34), 22, soot=0.8, field=[640.0, 214.0], ftag=[0, -40]),
        "barrel": P((950.0, 200.0), "FUEL PIPE", (-130, 36), 24, soot=0.7, wear="barrel", **W),
        "screen": P((1222.0, 200.0), "FLAME SCREEN", (0, 30), 10, 50, soot=1.0, **N),
        # --- oś broni
        "buttplate": P((-24.0, 26.0), "BUTT PLATE", (22, 84), 45, **W),
        "stock": P((112.0, 26.0), "STOCK", (20, 66), 44, **W),
        "stock_screws": P((262.0, 116.0), "STOCK SCREWS", (0, 26), 43, **W),
        "frame": P((374.0, 70.0), "RECEIVER", (30, 50), 0, soot=0.6, field=[410.0, 40.0], ftag=[-10, -144], rub=[-60.0, 4.0, 70.0, 12.0]),
        "shroud": P((690.0, 90.0), "HEAT SHROUD", (0, 40), 18, soot=0.6, **W),
        "nozzle": P((960.0, 90.0), "FLAME NOZZLE", (0, 44), 9, soot=1.0, field=[1100.0, 54.0], ftag=[0, 44]),
        "bracket": P((1076.0, 60.0), "IGNITER BRACKET", (0, -64), 14, 40, **W),
        "shell_1": P((1160.0, 100.0), "IGNITER CARTRIDGES", (30, 28), 8, ztag=[0, 20], **W),
        "shell_2": P((1160.0, 66.0), "", (0, 0), 8, twin="shell_1", **W),
        "shell_3": P((1160.0, 32.0), "", (0, 0), 8, twin="shell_1", **W),
        "striker": P((1240.0, 66.0), "STRIKER", (0, 22), 13, **W),
        "pilot": P((1240.0, 8.0), "PILOT TUBE", (0, -30), 15, **W),
        # --- zespół spustowy i drobnica
        "selector": P((330.0, -36.0), "SAFETY", (0, 28), 41, soot=0.3, **W),
        "hammer": P((436.0, -40.0), "HAMMER", (0, -32), 34, soot=0.5, **W),
        "hammer_spring": P((500.0, -40.0), "HAMMER SPRING", (0, 26), 35, **W),
        "trigger": P((566.0, -44.0), "TRIGGER", (0, -40), 37, ztag=[0, 32], **W),
        "disconnector": P((290.0, -104.0), "DISCONNECTOR", (0, -24), 38, **W),
        "disconnector_spring": P((344.0, -102.0), "DISC. SPRING", (0, 16), 39, **W),
        "mag_catch": P((404.0, -118.0), "TANK CATCH", (0, -36), 42, **W),
        "catch_spring": P((474.0, -112.0), "CATCH SPRING", (0, -20), 43, 40, **W),
        "pin_wire": P((290.0, -180.0), "PIN WIRE", (0, -22), 32, **W),
        "hammer_pin": P((372.0, -196.0), "PINS", (0, -26), 33, 70, ztag=[0, -14], **W),
        "trigger_pin": P((372.0, -182.0), "", (0, 14), 33, 70, twin="hammer_pin", **W),
        "guard": P((190.0, -110.0), "TRIGGER GUARD", (0, 34), 46, **W),
        "grip": P((36.0, -200.0), "PISTOL GRIP", (0, -72), 49, **W),
        "grip_screw": P((124.0, -200.0), "GRIP SCREW", (0, -54), 48, **W),
        "grip_nut": P((190.0, -200.0), "GRIP NUT", (0, 14), 50, 30, **W),
        "kit": P((380.0, -272.0), "CLEANING KIT", (0, 24), 47, **W),
        # --- zbiornik
        "clamp_1": P((640.0, -110.0), "TANK CLAMPS", (40, -84), 16, 62, **W),
        "clamp_2": P((730.0, -110.0), "", (0, 0), 16, 62, twin="clamp_1", **W),
        "tank": P((1090.0, -230.0), "FUEL TANK", (0, 60), 1, soot=0.3, field=[760.0, -230.0], ftag=[0, -64]),
        "tank_seal": P((900.0, -230.0), "TANK SEAL", (0, 56), 2, 60, **M),
        "tank_cap": P((840.0, -230.0), "TANK CAP", (0, -62), 2, 150, **M),
        "gas_bottle": P((660.0, -270.0), "GAS BOTTLE", (0, -32), 3, **M),
        "siphon": P((1080.0, -110.0), "SIPHON TUBE", (0, 32), 3, **M),
        # --- części z montażu
        "mixer_hot": V("hkm_mix", "mixer", (436.0, 290.0), "FUEL MIXER", (0, -34), 28, 20, **W),
        "tank_big": V("hkm_tank", "tank", (1090.0, -236.0), "FUEL TANK", (0, 68), 1, soot=0.3, field=[760.0, -236.0], ftag=[0, -72]),
        "tank_cap_big": V("hkm_tank", "tank_cap", (826.0, -236.0), "TANK CAP", (0, -70), 2, 150, piece=True, **{"with": "tank_big"}),
        "tank_seal_big": V("hkm_tank", "tank_seal", (892.0, -236.0), "TANK SEAL", (0, 64), 2, 60, piece=True, **{"with": "tank_big"}),
        "clamp_1_big": V("hkm_tank", "clamp_1", (634.0, -110.0), "TANK CLAMPS", (40, -84), 16, 62, piece=True, **W),
        "clamp_2_big": V("hkm_tank", "clamp_2", (730.0, -110.0), "", (0, 0), 16, 62, piece=True, twin="clamp_1_big", **W),
        "nozzle_long": V("hkm_nozzle", "nozzle", (960.0, 90.0), "FLAME NOZZLE", (0, 44), 9, soot=1.0, field=[1120.0, 54.0], ftag=[0, 44], stag=[0, 62]),
        "screen_long": V("hkm_nozzle", "screen", (1222.0, 200.0), "FLAME SCREEN", (0, 30), 10, 50, piece=True, soot=1.0, **{"with": "nozzle_long"}),
        "nozzle_gel": V("hkm_gel", "nozzle", (960.0, 90.0), "FLAME NOZZLE", (0, 48), 9, soot=1.0, field=[1100.0, 54.0], ftag=[0, 48], stag=[0, 66]),
        "gel_plate": V("hkm_gel", "screen", (1222.0, 200.0), "METERING PLATE", (0, 28), 10, 50, piece=True, soot=1.0, **{"with": "nozzle_gel"}),
    },
}
