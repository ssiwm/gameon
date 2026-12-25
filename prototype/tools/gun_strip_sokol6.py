"""FALCON-6 (karabin mikrorakiet 13 mm na komorze AK) w częściach (gun_strip.py): cięcia modelu `gun_sokol6.glb`, części z montażu i wnętrze z kodu.

Model gry sklejony z podzespołów jest jedną zamkniętą powłoką — części powstają działaniami na bryłach (`gun_strip_solid.py`), a zespół
spustowy, żerdź i zaczep magazynka daje `gun_strip_ak.py` (przesunięte o `D`). Rakieta nie ma łuski, więc zamek nie ma pazura: jest donośnik
taśmy. Bęben kryje taśmę 40 rakiet na szpuli ze sprężyną, noktowizor rozkłada się na optykę, wzmacniacz obrazu i reflektor podczerwieni.
Broń nie ma gniazda lufy, więc układ nie ma `swap` (wymianę innych części pokazuje zwykły montaż).
Układ pracy jak GUNS["sokol6"] w gun_meshy.py: x = 0 przy stopce kolby, oś lufy z = 0; prawy bok broni (okno, bezpiecznik) to y < 0."""
from gun_strip_ak import *
from gun_strip_solid import *

OFF = Vector((290, 0, -150))
MUZ = 950.0
D = Vector((29.5, 0, 0))                                         # komora M-83 → komora tej broni
SZ, LZ = 115.0, 74.6                                             # osie celownika i reflektora podczerwieni
BORE = 6.9
X, Z = (1, 0, 0), (0, 0, 1)
CZ = -14.8                                                       # oś rakiety na wargach


def rad(c, z=0.0):
    return math.hypot(c.y, c.z - z)


def belly(x):
    """Spód komory: w modelu lekko opada ku kolbie."""
    return -40.0 + (x - 251.6) * 0.039


# --------------------------------------------------------------- bryły zewnętrzne z modelu gry
base = load(os.path.join(ART, "fp", "gun_sokol6.glb"), OFF)
rim = split(base['body'], 'rim', lambda c: 504.9 < c.x < 511 and c.z > 88 and rad(c, SZ) < 36, fill='')      # przednia krawędź obiektywu została przy korpusie
sight = close(weld(join('sight', base['optic'], rim), caps=((0, 505.0),)))
gun = unwall(weld(join('frame', base['body'], base['muzzle'], base['mag'], base['trigger']), caps=((0, 848.0), (2, -32.0), (2, 47.0))))
# spód komory z kabłąkiem i bęben: tam podzespoły gry stykały się postrzępionymi krawędziami — odcięte płaszczyznami, zanim ruszą działania na bryłach
LOW, P1 = Vector((-0.0223, 0, 1.0)), Vector((404, 0, -31.7))
under = split(gun, 'guard', lambda c: 334.9 < c.x < 536 and (c - P1).dot(LOW) < 0, fill='steel', inner='park', planes=[(P1, LOW), ((334.9, 0, 0), X)])
mag = split(under, 'mag_tube', lambda c: c.x > 414.4 or (c.x - 411.8) * 26 + (c.z + 84) * -8.2 > 0 and c.z < -84, fill='blued', inner='steel', planes=[((414.4, 0, 0), X)])
drop(split(mag, 'junk', lambda c: c.z > -33.2, fill='blued', planes=[((0, 0, -33.2), Z)]))
for o in (gun, mag):
    close(o)


def keyhole(x0, x1, z, r=23.4, y=16.6, low=60.0):
    """Tubus celownika z obudową reflektora pod nim: to, co obejmują pierścienie montażu."""
    a = math.degrees(math.acos(y / r))
    pts = [(y, low)] + [(r * math.cos(math.radians(t)), z + r * math.sin(math.radians(t))) for t in [-a + (180 + 2 * a) * i / 40 for i in range(41)]] + [(-y, low)]
    return plate('key', pts, x0, x1, 'slate', bev=0)


def optic(o, tag, z, lamp, eye, ring, front, rings, foot, bar, filt, cap=None, turret=None):
    """Celownik na części: muszla oczna, pierścień ostrości, tubus, obiektyw, filtr reflektora, montaż. `z`, `lamp` — osie tubusu i reflektora
    (z, promień), `rings` — pierścienie montażu [(x od, x do), …], `foot` — szyna (x od, x do, góra), `bar` — góra belki montażu."""
    o.name = 'scope' + tag
    x0, x1 = rings[0][0], rings[-1][1]
    take(o, 'eyecup' + tag, cyl(60, 200, eye, z, m='paint'))
    take(o, 'focus_ring' + tag, cyl(60, eye - 1, ring, z, m='paint'))
    cut = prism('cut', [(foot[0], 40), (foot[0], foot[2]), (x0, foot[2]), (x0, bar), (x1, bar), (x1, foot[2]), (foot[1], foot[2]), (foot[1], 40)], -45, 45, 'blued', bev=0)
    m = [take(o, 'mount' + tag, carve(cut, cyl(lamp[1], x0 - 30, x1 + 40, lamp[0], m='slate')))]
    for a, b in rings:
        c = carve(block(a, b, -45, 45, bar - 0.01, 180, 'blued'), keyhole(a - 5, b + 5, z, low=bar - 20))
        m.append(take(o, 'r', c))
    join('mount' + tag, *m)
    if turret:
        take(o, 'turret_cap' + tag, revolve('cut', [(turret[1], turret[2]), (turret[1] + 40, turret[2])], (turret[0], 0, 0), 'paint', seg=48, bev=0, axis='Z', close=False))
    r = lamp[1] + 1.0
    pts = [(r * math.cos(2 * math.pi * i / 48), min(filt[2], lamp[0] + r * math.sin(2 * math.pi * i / 48))) for i in range(48)]
    take(o, 'ir_filter' + tag, plate('cut', pts, filt[0], filt[1], 'bore', bev=0))
    take(o, 'objective' + tag, cyl(60, front, 660, z, m='paint'))
    if cap:
        take(o, 'battery_cap' + tag, cyl(lamp[1], cap[0], cap[1], lamp[0], m='blued'))
    return o


scope = optic(sight, '', SZ, (LZ, 13.5), 281.3, 313.9, 493.6, ((345.7, 369.9), (420.7, 444.9)),
              (330, 470, 58.4), LZ, (474.2, 505, 87.7), cap=(325, 345.6), turret=(401.7, 140.4, 17.5))
cut = cyl(60, 869.6, 960, m='park')
brake = solid(copy(gun), cut, 'INTERSECT', True)                 # pierwsze działanie porządkuje nachodzące na siebie płaty modelu — objętości się nie bilansują (`take`)
brake.name = 'brake'
solid(gun, cut, 'DIFFERENCE')
neck = take(gun, 'neck', cyl(17.5, 857.3, 870.6, m='steel'))
drop(take(gun, 'junk', cyl(12.2, 597, 858, -1.0)))                 # lufa modelu, widoczna w szczelinach łoża: jest z kodu
carve(gun, cyl(15.2, 515, 551, m='bore'), cyl(11.4, 545, 600, m='bore'))
sight_base = take(gun, 'sight_base', block(830.6, 858, -40, 40, -27.2, 80, 'steel'))
take(gun, 'hg_nut', cyl(26.9, 822.2, 831.6, m='steel'))


def sleeve(x0, xm, x1, r=27.9, w=26.8, h=33.5):
    """Obrys łoża: przy komorze prostokątny dół i półokrągła góra pod celownikiem, od `xm` rura."""
    n = 96
    rear = []
    for i in range(n):
        a = 2 * math.pi * i / n
        c, s = abs(math.cos(a)), math.sin(a)
        q = r if s > 0.62 else min(w / max(c, 1e-6), h / max(-s, 1e-6) if s < 0 else 1e9)
        rear.append((q * math.cos(a), q * s))
    _, ring = around(0, r, 0.0, n)
    return loft('cut', [(x0, rear), (xm, rear)] + ([(xm + 0.2, ring), (x1, ring)] if x1 else []), 'blued')


handguard = take(gun, 'handguard', sleeve(551.3, 585, 823.0))
take(gun, 'hg_ring', sleeve(544.2, 552.0, None))
legs = take(gun, 'bipod_leg_r', block(584, 860, -45, 45, -90, -25.8, 'steel'))
take(legs, 'bipod_yoke', block(811, 862, -13.2, 13.2, -80, -20, 'steel'))
take(legs, 'bipod_leg_l', block(560, 870, 0, 60, -95, -10, 'steel'))
take(gun, 'sight_rear', block(505, 583, -12, 12, 49.3, 66, 'blued'))
catch_tip = split(under, 'catch_tip', lambda c: c.x > 398 and c.z < -66.6, fill='steel', planes=[((0, 0, -66.6), Z)])
trigger = split(under, 'trigger', lambda c: 337 < c.x < 366 and abs(c.y) < 7 and -69.0 < c.z < belly(c.x) - 0.4, fill='steel',
                planes=[((351, 0, belly(351) - 0.4), Vector((-0.039, 0, 1.0))), ((0, 0, -69.0), Z)])
grip = take(gun, 'grip', prism('cut', [(225, -175), (225, -110), (252, -60), (252, belly(252) - 1.8), (336, belly(336) - 1.8), (336, -175)], -45, 45, 'handle', bev=0))
stock = take(gun, 'stock', block(-10, 251.8, -45, 45, -135, 40, 'wood'), 'park')
buttplate = take(stock, 'buttplate', block(-10, 10.6, -45, 45, -135, 40, 'park'), 'wood')
LEVER = [(309.5, -6), (311.5, 6.4), (341, 6.6), (355, 20.2), (409, 20.2), (409, 23.5), (433, 21), (433, 8.4), (405, 1.4), (385, 0.6), (330, -18), (318, -19.6), (311.5, -15)]
selector = take(gun, 'selector', carve(prism('cut', LEVER, -60, -25.8, 'steel', bev=0), block(300, 440, -27.8, -20, 7.4, 40, 'steel')), 'park')
handle = take(gun, 'handle', block(504, 523.4, -60, -25.9, 8.0, 28.6, 'park'))
button = take(gun, 'button', prism('cut', [(258.2, 19.0), (266.2, 29.2), (262, 36), (248, 26), (248, 19)], -13, 13, 'park', bev=0), 'bore')
shed(gun, lambda a, lo, hi: lo.x > 596)                         # skrawki po wyjętym łożu i dwójnogu
cover = take(gun, 'cover', block(245, 523.4, -36, 36, 7.5, 47.3 + 6, 'park'))

# pokrywa: blacha z oknem wyrzutowym (w modelu zaślepia je namalowane suwadło)
arch = [(-23.6, -5), (-23.6, 23.4), (-17.8, 25.6), (-13.6, 28.5), (-13.6, 38.5), (-10.2, 41.6), (-6.5, 43.6)]
hollow = plate('cut', arch + [(-y, z) for y, z in arch[::-1]], 250, 540, 'park', bev=0)
carve(hollow, prism('cut', [(230, -10), (257.2, -10), (257.2, 11), (285.0, 45), (285.0, 70), (230, 70)], -50, 50, 'park', bev=0))
carve(cover, hollow, prism('cut', [(425.6, 0), (425.6, 22), (428.6, 27.6), (433.4, 32.6), (440, 35.8), (447, 36.9), (540, 36.9), (540, 0)], -50, -5, 'park', bev=0))
# komora: wanna z szynami, okno magazynka i szczelina spustu, gniazdo na suwadło w podstawie celownika
carve(gun, prism('cut', [(260, -36.2), (260, 20), (519.5, 20), (519.5, -27.4)], -22.8, 22.8, 'park', bev=0), block(417.5, 497, -14.6, 14.6, -45, -20, 'park'),
      block(337.5, 366, -4.2, 4.2, -50, -25, 'park'), cyl(11.6, 512, 566, 26.5, m='bore'))
for y in (-1, 1):
    rail = prism('rail', [(262, 3.4), (262, 5.4), (424, 5.4), (424, 3.4)], *sorted((y * 18.6, y * 23.2)), 'park', bev=0.3)
    low = prism('rail', [(420, -6.8), (420, -4.8), (520, -4.8), (520, -6.8)], *sorted((y * 17.6, y * 23.2)), 'park', bev=0.3)
    gun = join('frame', gun, rail, low)

# --------------------------------------------------------------- suwadło, zamek, donośnik taśmy
ZG, S = 26.5, 15.6
top = revolve('carrier', [(384 + S, 10.4), (503 + S, 10.4)], (0, 0, ZG), 'park', seg=48, bev=0.6, close=False)
low = prism('low', [(x + S, z) for x, z in ((384, 3), (384, 25), (503, 25), (503, -4), (440, -4), (432, 3), (408, 3), (398, -1))], -14.0, 14.0, 'park', bev=1.0)
for o in (top, low):
    boolean(o, revolve('cut', [(372, 7.4), (473 + S, 7.4)], (0, 0, ZG), 'park', seg=32, bev=0, close=False))
boolean(low, revolve('cut', [(422 + S, 10.9), (530, 10.9)], (0, 0, 0), 'park', seg=40, bev=0, close=False))
boolean(low, prism('cut', [(x + S, z) for x, z in ((444, -9), (460, -9), (475, 5), (475, 7.2), (463, 7.2), (455, 1))], -17, -9, 'park', bev=0))        # krzywka rygli
rails = [prism('rail', [(388 + S, 7.4), (388 + S, 16.0), (503 + S, 16.0), (503 + S, 7.4)], a, b, 'park', bev=0.7) for a, b in ((-18.0, -12.0), (12.0, 17.6))]
root = prism('root', [(505.0, 9.0), (505.0, 25.0), (520.4, 25.0), (520.4, 9.0)], -26.4, -11.0, 'park', bev=1.0)
cup = revolve('cup', [(510, 9.8), (524, 9.2), (528, 10.4), (556, 10.4), (556.8, 9.6), (556.8, 8.2), (538, 7.4), (538, 1.0)], (0, 0, ZG), 'steel', seg=44, bev=0.3, close=False)      # kubek gazowy: spycha go ciąg silnika
join('carrier', top, low, *rails, root, cup, handle)
b = revolve('bolt', [(x + S, r) for x, r in ((424, 3.2), (424, 6.4), (426, 7.2), (459, 7.2), (463, 10.4), (512, 10.4), (514.4, 9.6), (514.4, 7.4), (510.4, 7.0), (510.4, 1.8), (452, 1.8), (451, 3.2))],
            (0, 0, 0), 'bright', seg=52, bev=0.3)
lugs = [prism('lug', [(x + S, z) for x, z in p], y0, y1, 'bright', bev=0.9) for p, y0, y1 in (
    (((498, -9), (510, -9), (510, 2), (502, 2), (498, -1.4)), -16.6, -8.6), (((498, -6.4), (510, -6.4), (510, 6.4), (501, 6.4), (498, 2.6)), 8.6, 16.6),
    (((468, 7), (487, 7), (487, 15), (481, 17), (472, 14.6)), -5.0, 5.0))]
join('bolt', b, *lugs)
revolve('firing_pin', [(x + S, r) for x, r in ((419, 3.0), (419, 4.4), (429, 4.4), (430, 3.1), (450, 3.1), (453, 2.4), (500, 2.4), (507, 1.7), (514, 1.3), (515, 0.5))], (0, 0, 0), 'bright', seg=26,
        bev=0.15, close=False)
pawl = prism('pawl', [(446, -14.6), (451, -17.6), (459, -16.4), (470, -12.6), (483, -12.0), (486.4, -9.4), (483, -6.0), (468, -6.4), (455, -9.6)], 13.6, 18.4, 'steel', bev=0.8, holes=((481.0, -9.2, 1.9),))
tooth = prism('tooth', [(447, -16.6), (451, -19.6), (457, -18.4), (456, -13.0), (450, -13.0)], 6.8, 15.0, 'steel', bev=0.7)
pin = pins('p', 481.0, -9.2, 1.8, 4.6)
pin.data.transform(Matrix.Translation((0, 16.4, 0)))
join('feed_pawl', pawl, tooth, pin)
tube('pawl_spring', [Vector((462, 19.6, -19)), Vector((474, 19.6, -13))] + coil((481, 19.6, -9.2), (481, 22.4, -9.2), 3.4, 3.4, 0.4, 18) + [Vector((470, 22.4, -3.4)), Vector((462, 22.4, -3.4))], 0.5, 'spring', seg=8)
BC, tip = Vector((260.6, 0, 24.6)), Vector((0.79, 0, -0.61))
recoil(Vector((23.6, 0, 2.5)), join('button', button, tube('b', [BC + tip * 1.0, BC + tip * 17.0], 5.0, 'park', seg=24)))
fire_group(D, trigger, auto=True)
ax = revolve('axle', [(-26.0, 8.4), (-24.6, 8.4), (-24.4, 5.2), (14.8, 5.2), (15.4, 4.4)], (322.3, 0, -5.9), 'steel', seg=28, bev=0.3, axis='Y', close=False)
st = prism('stop', [(317, -10), (327, -10), (335, -18), (337, -14.6), (328, -1), (317, -1.4)], 1.0, 6.0, 'steel', bev=0.6)
join('selector', selector, ax, st)
furniture(D, Vector((13.0, 0, 3.6)), kit=False)
mag_catch(Vector((37.6, 0, -4.0)), catch_tip)

# --------------------------------------------------------------- lufa z otworami gazowymi, dysza, muszka
bar = tube_x('barrel', [(514, 14.2), (516, 14.8), (546, 14.8), (548, 11.0), (596, 11.0), (598, 10.2), (858, 10.2), (869.4, 12.0)] + thread(870.4, 884, 12.8) + [(885.4, 11.6)],
             [(514, 9.0), (516, BORE + 0.2), (885.4, BORE + 0.2)], 'park', bev=0)
for i in range(7):                                               # rakieta rusza wolno: gazy silnika uchodzą bokami rury
    carve(bar, cross(2.3, 640 + 24 * i, 0, 20, 'bore', 18), revolve('cut', [(-20, 2.3), (20, 2.3)], (652 + 24 * i, 0, 0), 'bore', seg=18, bev=0, axis='Z', close=False))
carve(neck, cyl(10.0, 850, 880, m='steel'))
dark = revolve('dark', [(516, BORE), (884, BORE)], (0, 0, 0), 'bore', seg=36, bev=0, close=False)
join('barrel', neck, bar)
drop(dark)
carve(brake, cyl(12.9, 860, 886.5, m='bore'), revolve('cut', [(886, 12.9), (893, 8.6), (900, 8.6)], (0, 0, 0), 'bore', seg=48, bev=0, close=False))
yoke_pin = revolve('bipod_pin', [(-30.0, 3.0), (-29.6, 5.6), (-26.4, 5.6), (-26.0, 2.9), (24.0, 2.9), (24.2, 2.2), (29.0, 2.2), (29.4, 1.6)], (841.0, 0, -37.5), 'bright', seg=26, bev=0.2, axis='Y', close=False)

# --------------------------------------------------------------- wnętrze noktowizora i reflektora
eyecup, ring = bpy.data.objects['eyecup'], bpy.data.objects['focus_ring']
objective, filt, bcap = bpy.data.objects['objective'], bpy.data.objects['ir_filter'], bpy.data.objects['battery_cap']


def glass(x, r, z, s=1):
    """Szkło z powłoką w ciemnej stopniowanej oprawie; `x` — brzeg szkła, `s` — strona wypukłości."""
    q = r * 0.83
    seat = tube_x('seat', [(x - 1.5, r + 0.1), (x + 1.5, r + 0.1)], [(x - 1.5, q - 0.4), (x + 1.5, q - 0.4)], 'paint', z=z, seg=48, bev=0)
    lip = tube_x('lip', [(x - 2.6, q + 1.6), (x + 2.6, q + 1.6)], [(x - 2.6, q), (x + 2.6, q)], 'blued', z=z, seg=48, bev=0)
    return join('glass', seat, lip, lens(x, q, z, 'coat', s * 0.135 * q))


def lens(x, r, z, m='lens', t=1.0):
    """Soczewka wypukła ku +x (`t` < 0 — ku −x); `t` × 3,2 mm to strzałka wypukłości."""
    n = 7
    pr = [(x + t * 3.2 * (1 - (i / n) ** 2), max(0.3, r * i / n)) for i in range(n + 1)]
    return revolve('lens', pr + [(x - math.copysign(1.6, t), r), (x - math.copysign(1.6, t), r * 0.3)], (0, 0, z), m, seg=48, bev=0, close=False)


carve(eyecup, cyl(18.6, 238, 290, SZ, m='paint'))
carve(ring, cyl(19.6, 275, 320, SZ, m='paint'))
join('focus_ring', ring, glass(294, 19.7, SZ, -1), tube_x('ret', [(296, 19.8), (299, 19.8)], [(296, 17.4), (299, 17.4)], 'blued', z=SZ))
carve(scope, cyl(19.8, 305, 330, SZ), cyl(23.6, 468, 500, SZ), cyl(8.8, 335, 404, LZ), cyl(9.2, 455, 480, LZ))
carve(objective, cyl(23.6, 480, 520, SZ))
join('objective', objective, glass(496.5, 23.7, SZ), tube_x('ret', [(502.6, 23.8), (505.4, 23.8)], [(502.6, 21.2), (505.4, 21.2)], 'blued', z=SZ))
carve(bcap, cyl(8.8, 341.5, 350, LZ))
carve(filt, cyl(9.4, 470, 496.0, LZ))
tube_i = tube_x('image_tube', [(352, 15.0), (354, 17.4), (362, 17.4), (362.4, 16.0), (372, 16.0), (372.4, 17.6), (376, 17.6), (376.4, 15.6), (398, 15.6), (398.4, 17.6), (402, 17.6), (402.4, 16.0), (420, 16.0),
                               (420.4, 18.6), (434, 18.6), (436, 17.0)], [(352, 12.0), (436, 12.0)], 'can', z=SZ, seg=48)
bands = [tube_x('band', [(x, 17.7), (x + 2.2, 17.7)], [(x, 15.0), (x + 2.2, 15.0)], 'copper', z=SZ) for x in (373.0, 399.0)]
potted = prism('pot', [(377.4, SZ + 13), (377.4, SZ + 19.4), (397, SZ + 19.4), (397, SZ + 13)], -7.0, 7.0, 'follower', bev=0.8)       # zasilacz wysokiego napięcia
wire = tube('wire', [Vector((380, -6, SZ + 17)), Vector((374, -10, SZ + 18)), Vector((368, -13, SZ + 13)), Vector((362, -14, SZ + 10))], 0.8, 'hull', seg=8)
join('image_tube', tube_i, *bands, potted, wire, lens(353.6, 12.4, SZ, t=-0.8), lens(434.4, 12.4, SZ, t=0.8))
bulb = revolve('glass', [(476, 2.0), (477, 4.2), (482, 6.6), (486, 6.9), (490, 5.4), (492.4, 2.0)], (0, 0, LZ), 'lens', seg=32, bev=0, close=False)
cap_ = revolve('cap', [(458, 1.6), (459, 3.0), (461.4, 3.4), (462, 5.0), (474, 5.0), (474.6, 8.6), (476.6, 8.6), (477, 4.0)], (0, 0, LZ), 'brass', seg=32, bev=0.2, close=False)
join('ir_bulb', bulb, cap_)
cell = revolve('cell', [(350, 6.4), (350.6, 8.2), (394, 8.2), (394.6, 7.2), (394.6, 3.0), (397, 2.8), (397.2, 1.6)], (0, 0, LZ), 'yellow', seg=36, bev=0.2, close=False)
ends = [revolve('e', [(a, 8.3), (a + 0.4, 8.35), (a + 5, 8.35), (a + 5.4, 8.3)], (0, 0, LZ), 'bright', seg=36, bev=0, close=False) for a in (350.4, 388.6)]
join('battery', cell, *ends)

# --------------------------------------------------------------- bęben: oś wzdłuż lufy, pochylona o 9,2 stopnia
HUB, TILT = Vector((467.5, 0, -138.5)), math.radians(9.2)
DRUM = Matrix.Translation(HUB) @ Matrix.Rotation(-TILT, 4, 'Y')


def on_axis(o):
    """Bryła zbudowana wokół osi X w zerze → na oś bębna."""
    o.data.transform(DRUM)
    return o


def lips(name, o, dx=0.0):
    """Szyjka z wargami na jedną rakietę."""
    lip = prism('lips', [(419, -40), (420, -14), (424, -8.8), (484, -7.2), (488, -11), (490, -40)], -11.4, 11.4, 'blued', bev=1.0)
    boolean(lip, prism('cut', [(423, -60), (423, 6), (500, 6), (500, -11), (486, -14), (486, -60)], -5.0, 5.0, 'blued', bev=0))
    boolean(lip, revolve('cut', [(423, 7.2), (486, 7.2)], (0, 0, CZ), 'blued', seg=36, bev=0, close=False))
    boolean(lip, block(423, 486, -7.2, 7.2, -60, CZ, 'blued'))
    return join(name, o, move(Vector((dx, 0, 0)), lip))


drum_cover = take(mag, 'drum_cover', on_axis(cyl(92.4, -60, -24.5, m='paint', seg=96)))
carve(mag, on_axis(cyl(86.0, -40, 27.4, m='paint', seg=96)), block(423, 486, -7.4, 7.4, -70, -20, 'paint'))
carve(drum_cover, on_axis(cyl(86.0, -31.0, -10, m='paint', seg=96)))
# wkładka z kodu: ściana, dno z otworem na oś i spiralna prowadnica taśmy (wypiek modelu gry nie ma wnętrza)
liner = tube_x('liner', [(-24.0, 86.4), (27.6, 86.4)], [(-24.0, 84.4), (27.6, 84.4)], 'park', seg=96, bev=0)
back = tube_x('back', [(25.4, 86.0), (27.6, 86.0)], [(25.4, 7.0), (27.6, 7.0)], 'park', seg=96, bev=0)
boss = tube_x('boss', [(21.0, 12.0), (26.0, 12.0)], [(21.0, 7.0), (26.0, 7.0)], 'steel', seg=40)
K = 150
rail = [((82.0 - 46.0 * i / K) * math.cos(1.2 + 2 * math.pi * 2.6 * i / K), (82.0 - 46.0 * i / K) * math.sin(1.2 + 2 * math.pi * 2.6 * i / K)) for i in range(K + 1)]
mag = join('mag_tube', mag, on_axis(join('in', liner, back, boss, move(Vector((23.4, 0, 0)), ribbon('rail', rail, 5.0, 1.2, 'steel')))))
lips('mag_tube', mag)


def disc(x0, x1, r, m):
    """Tarcza szpuli z sześcioma otworami."""
    o = cyl(r, x0, x1, m=m, seg=64)
    carve(o, cyl(5.0, x0 - 5, x1 + 5, m=m, seg=28), *[cyl(9.0, x0 - 5, x1 + 5, 38.5 * math.sin(a), 38.5 * math.cos(a), m, 24) for a in [math.radians(30 + 60 * i) for i in range(6)]])
    return finish(o, 0.6)


hub = tube_x('hub', [(-24, 28), (24, 28)], [(-24, 25.4), (24, 25.4)], 'park', seg=56)
arm = tube_x('arm', [(-28, 7.6), (28, 7.6)], [(-28, 5.0), (28, 5.0)], 'steel', seg=32)
hook = prism('hook', [(8, 50), (8, 58), (-4, 58), (-4, 55.4), (5, 55.4), (5, 50)], -3.0, 3.0, 'steel', bev=0.5)                      # zaczep końca taśmy
on_axis(join('drum_rotor', disc(-27.4, -24.4, 53.0, 'park'), disc(24.4, 27.4, 53.0, 'park'), hub, arm, hook))
N = 230
sp = [((8.4 + 15.6 * (i / N) ** 0.9) * math.cos(2 * math.pi * 5.6 * i / N), (8.4 + 15.6 * (i / N) ** 0.9) * math.sin(2 * math.pi * 5.6 * i / N)) for i in range(N + 1)]
on_axis(ribbon('drum_spring', [(2.0, 0.6), (5.8, 0.2)] + sp, 17.0, 0.9, 'blued'))
sh_ = revolve('shaft', [(-29, 2.0), (-29, 4.8), (27, 4.8), (28, 6.8), (35.6, 6.8), (36.4, 5.0)], (0, 0, 0), 'steel', seg=30, bev=0.3, close=False)
wing = prism('wing', [(34.6, -13), (34.6, 13), (39.0, 23), (41.4, 23), (41.4, -23), (39.0, -23)], -1.7, 1.7, 'steel', bev=0.8, holes=((38.4, 14.5, 1.6),))
join('drum_key', on_axis(join('k', sh_, wing)))


def rocket(seg=40, fine=True):
    """Mikrorakieta 13 mm denkiem w zerze, w stronę +x: cztery skośne dysze w denku, spłonka, oliwkowy korpus, czerwony czubek."""
    out = [revolve('b', [(1.6, 6.45), (33, 6.5), (33.6, 6.2)], (0, 0, 0), 'can', seg=seg, bev=0, close=False),
           revolve('p', [(0, 2.6), (0, 5.8), (0.6, 6.4), (1.8, 6.5), (3.6, 6.5), (3.8, 6.3)], (0, 0, 0), 'brass', seg=seg, bev=0, close=False),
           revolve('n', [(33.2, 6.3), (37, 6.0), (41, 5.0), (44.6, 3.2), (46.8, 1.4), (47.4, 0.4)], (0, 0, 0), 'hull', seg=seg, bev=0, close=False)]
    if fine:
        out += [revolve('r', [(30.4, 6.55), (30.4, 6.7), (32.8, 6.7), (32.8, 6.55)], (0, 0, 0), 'copper', seg=seg, bev=0), revolve('c', [(-0.15, 1.2), (0.4, 1.9)], (0, 0, 0), 'copper', seg=20, bev=0, close=False)]
        for i in range(4):
            a = math.radians(45 + 90 * i)
            out.append(revolve('d', [(-0.12, 1.25), (0.5, 1.25)], (0, 4.1 * math.cos(a), 4.1 * math.sin(a)), 'bore', seg=14, bev=0, close=False))
    return join('g', *out)


move(Vector((429.0, 0, CZ)), rocket()).name = 'cartridge'
small = rocket(16, False)
clip = tube_x('clip', [(12, 7.0), (19, 7.0)], [(12, 6.4), (19, 6.4)], 'steel', seg=16, bev=0)
link = join('link', small, clip, block(13, 18, 6.2, 9.4, -2.2, 2.2, 'steel'))
belt, a, r = [], math.radians(78), 77.4
for i in range(39):                                              # taśma od wylotu bębna do szpuli
    q = copy(link)
    q.data.transform(Matrix.Translation((-23.4, r * math.cos(a), r * math.sin(a))) @ Matrix.Rotation(a + math.radians(95), 4, 'X'))
    belt.append(q)
    step = 14.8 / r
    a += step
    r -= 14.2 * step / (2 * math.pi)
drop(link)
on_axis(join('belt', *belt))

# --------------------------------------------------------------- części z montażu
big = close(load(os.path.join(ART, "gunpart_f6_belt.glb"), OFF, 'ext_f6_belt')['body'])
carve(big, prism('cut', [(380, -20), (380, -75), (435.6, -75), (436.8, -62), (445.8, -33), (446.6, -20)], -60, 60, 'paint', bev=0), block(380, 560, -60, 60, -35.2, -20, 'blued'))
shed(big, lambda a, lo, hi: a < 400)
lips('mag_belt', big, 10.0)
seek = close(load(os.path.join(ART, "gunpart_f6_seeker.glb"), OFF, 'ext_f6_seeker')['body'])
S2 = 125.6
optic(seek, '_seeker', S2, (77.0, 14.6), 280.0, 311.6, 594.6, ((364.4, 381.8), (420.4, 438.2)), (355, 452, 58.2), 68.0, (541.4, 575, 99.0))
for n, c in (('eyecup', cyl(16.6, 246, 290, S2, m='paint')), ('focus_ring', cyl(17.6, 275, 320, S2, m='paint')), ('objective', cyl(27.6, 585, 625, S2 + 1.0, m='paint'))):
    carve(bpy.data.objects[n + '_seeker'], c)
carve(bpy.data.objects['scope_seeker'], cyl(17.8, 300, 330, S2))
join('objective_seeker', bpy.data.objects['objective_seeker'], glass(598, 27.7, S2 + 1.0))
join('focus_ring_seeker', bpy.data.objects['focus_ring_seeker'], glass(292, 17.7, S2, -1))
move(Vector((40, 0, S2 - SZ)), copy(bpy.data.objects['image_tube'])).name = 'image_tube_seeker'
salvo = close(load(os.path.join(ART, "gunpart_f6_salvo.glb"), OFF, 'ext_f6_salvo')['body'])
carve(salvo, block(840, 858.2, -60, 60, -70, 80, 'park'), cyl(16.6, 850, 870, m='bore'), cyl(12.9, 860, 888, m='bore'))
shed(salvo, lambda a, lo, hi: a < 600)
salvo.name = 'brake_salvo'
for o in [o for o in bpy.data.objects if o.type == 'MESH' and any(m.name.startswith('ext') for m in o.data.materials)]:
    shed(o, lambda a, lo, hi: a < (400 if o.name == 'mag_tube' else 170))
    smooth(o)
make_tools(430, 1.35)

# --------------------------------------------------------------- układ widoku (mm; x wzdłuż lufy, y w górę)
W = {"with": "frame"}
M = {"with": "mag_tube"}
O = {"with": "scope"}


def V(var, base, *a, **kw):
    """Część wariantu z montażu `var` w miejscu fabrycznej `base`; `piece` — podpis z układu, a nie nazwa z montażu."""
    return P(*a, opt=var, base=base, **kw)


LAYOUT = {
    "key": "sokol6",
    "origin": [290.0, 150.0],
    "bore": [516.0, 948.0], "muzzle": MUZ,                       # komora i wylot dyszy (nagar, wycior)
    "lips": [452.0, -9.0],
    "tag_scale": 0.82, "tool_scale": 1.6,
    "view": [-50.0, -392.0, 1290.0, 362.0], "field_view": [-30.0, -400.0, 1240.0, 314.0],
    "action": {"parts": ["carrier", "bolt", "firing_pin"], "travel": 92.0, "spring": "recoil_spring"},
    "work": [["rod", "barrel"], ["brush", "carrier"], ["brush", "brake"], ["rag", "scope"], ["rag", "frame"]],
    "oil": ["carrier", "bolt", "feed_pawl"],
    "field_work": [["rod", "barrel"], ["brush", "carrier"], ["rag", "frame"]],
    "field_oil": ["carrier", "recoil_spring"],
    # wymiana w pozostałych gniazdach (strip_slot.gd): bęben z taśmą, celownik z montażem na szynie, dysza wylotowa
    "swaps": {
        "feed": {"kind": "drop", "part": "mag_tube", "view": [20.0, -450.0, 1000.0, 170.0], "dir": [20.0, -130.0], "old": [-292.0, -120.0], "new": [350.0, -110.0],
                 "rock": [506.0, -14.0, 14.0], "tags": {"mag_tube": [0, 146], "mag_belt": [-150, -10]}},
        "optic": {"kind": "rail", "part": "scope", "view": [-80.0, -140.0, 920.0, 310.0], "dir": [0.0, 44.0], "old": [-262.0, 110.0], "new": [262.0, 110.0],
                  "gone": [-560.0, 0.0], "come": [660.0, 0.0], "inside": ["battery", "ir_bulb"],
                  "tags": {"scope": [0, -76], "scope_seeker": [0, -80]}},
        "action": {"kind": "thread", "part": "brake", "view": [620.0, -220.0, 1240.0, 170.0], "dir": [80.0, 0.0], "old": [110.0, -92.0], "new": [120.0, 92.0], "turn": 2.0,
                   "tags": {"brake": [0, -34], "brake_salvo": [0, -50]}},
    },
    "parts": {
        # --- góra: noktowizor i reflektor podczerwieni
        "eyecup": P((147.0, 290.0), "EYECUP", (0, -52), 11, **W),
        "focus_ring": P((233.0, 290.0), "FOCUS RING", (0, 38), 12, 30, **W),
        "image_tube": P((331.0, 290.0), "IMAGE INTENSIFIER", (0, -30), 14, **W),
        "scope": P((497.0, 284.0), "NIGHT SIGHT", (0, -52), 10, soot=0.3, **W),
        "turret_cap": P((625.0, 318.0), "TURRET CAP", (0, -18), 13, **W),
        "objective": P((687.0, 290.0), "FRONT LENS", (0, 38), 13, 222, **W),
        "ir_filter": P((761.0, 300.0), "IR FILTER", (0, -24), 15, **W),
        "ir_bulb": P((829.0, 300.0), "IR LAMP", (0, 20), 16, **W),
        "battery": P((896.0, 300.0), "BATTERY", (0, -20), 18, **W),
        "battery_cap": P((967.0, 300.0), "BATTERY CAP", (0, 24), 17, **W),
        "mount": P((1085.0, 288.0), "SCOPE MOUNT", (0, -60), 9, **W),
        "sight_rear": P((1205.0, 300.0), "REAR SIGHT", (0, -20), 40, **W),
        # --- pokrywa, żerdź, suwadło, zamek
        "cover": P((120.0, 180.0), "RECEIVER COVER", (0, -34), 19, soot=0.6, **W),
        "recoil_guide": P((366.0, 184.0), "SPRING GUIDE", (0, -28), 20, soot=0.4, field=[360.0, 214.0], ftag=[0, -28], flabel="RECOIL SPRING"),
        "recoil_spring": P((556.0, 190.0), "RECOIL SPRING", (0, -18), 21, soot=0.5, wear="springs", **{"with": "recoil_guide"}),
        "carrier": P((730.0, 184.0), "BOLT CARRIER", (0, -34), 22, soot=1.0, field=[640.0, 214.0], ftag=[0, -34]),
        "bolt": P((880.0, 184.0), "BOLT", (0, -28), 23, soot=1.0, field=[830.0, 214.0], ftag=[0, -28]),
        "firing_pin": P((986.0, 188.0), "FIRING PIN", (0, -16), 24, soot=0.7, **{"with": "bolt"}),
        "feed_pawl": P((1078.0, 186.0), "FEED PAWL", (0, -20), 25, soot=0.5, **W),
        "pawl_spring": P((1144.0, 186.0), "FEEDER SPRING", (0, 18), 26, **W),
        # --- oś broni: od stopki do dyszy
        "buttplate": P((-22.0, 16.0), "BUTT PLATE", (22, 72), 45, **W),
        "stock": P((118.0, 16.0), "STOCK", (20, -58), 44, tone=0.62, **W),
        "frame": P((440.0, 56.0), "RECEIVER", (-90, 28), 0, soot=0.8, field=[424.0, 20.0], ftag=[-150, -64], rub=[-60.0, 4.0, 70.0, 12.0]),
        "barrel": P((820.0, 70.0), "BARREL", (-60, 26), 31, soot=1.0, wear="barrel", **W),
        "brake": P((1062.0, 70.0), "EXHAUST NOZZLE", (0, -34), 6, soot=1.0, **W),
        "hg_ring": P((640.0, -6.0), "HANDGUARD RING", (0, -44), 30, 55, **W),
        "handguard": P((800.0, -8.0), "HANDGUARD", (0, -40), 29, soot=0.3, **W),
        "hg_nut": P((962.0, -8.0), "HANDGUARD NUT", (0, -38), 28, 55, **W),
        "sight_base": P((1030.0, -10.0), "FRONT SIGHT", (0, -58), 27, **W),
        "bipod_yoke": P((1094.0, -6.0), "BIPOD YOKE", (0, -26), 8, **W),
        "bipod_pin": P((1182.0, -6.0), "BIPOD PIN", (0, 18), 7, 60, **W),
        "bipod_leg_r": P((726.0, -94.0), "BIPOD LEGS", (-58, -30), 8, ztag=[0, -28], **W),
        "bipod_leg_l": P((990.0, -94.0), "", (0, -26), 8, 180, twin="bipod_leg_r", **W),
        # --- zespół spustowy i drobnica
        "selector": P((336.0, -36.0), "SAFETY", (0, -30), 41, soot=0.4, **W),
        "hammer": P((440.0, -42.0), "HAMMER", (0, -32), 34, soot=0.6, **W),
        "hammer_spring": P((502.0, -42.0), "HAMMER SPRING", (0, 26), 35, **W),
        "trigger": P((556.0, -40.0), "TRIGGER", (0, -36), 37, **W),
        "disconnector": P((290.0, -112.0), "DISCONNECTOR", (0, -24), 38, **W),
        "disconnector_spring": P((344.0, -110.0), "DISC. SPRING", (0, 16), 39, **W),
        "auto_sear": P((390.0, -112.0), "AUTO SEAR", (0, -28), 36, **W),
        "mag_catch": P((460.0, -118.0), "MAG CATCH", (56, -32), 42, **W),
        "catch_spring": P((518.0, -112.0), "CATCH SPRING", (0, 18), 43, 40, **W),
        "pin_wire": P((290.0, -186.0), "PIN WIRE", (0, -22), 32, **W),
        "hammer_pin": P((362.0, -180.0), "PINS", (0, -26), 33, 70, ztag=[0, -14], **W),
        "trigger_pin": P((362.0, -192.0), "", (0, -14), 33, 70, twin="hammer_pin", **W),
        "sear_pin": P((390.0, -186.0), "", (0, -14), 33, 70, twin="hammer_pin", **W),
        "guard": P((190.0, -110.0), "TRIGGER GUARD", (0, 34), 46, **W),
        "stock_screws": P((190.0, -194.0), "STOCK SCREWS", (0, -26), 47, **W),
        "grip": P((36.0, -190.0), "PISTOL GRIP", (0, -72), 49, **W),
        "grip_screw": P((118.0, -190.0), "GRIP SCREW", (0, -54), 48, **W),
        "grip_nut": P((118.0, -112.0), "GRIP NUT", (0, 14), 50, 30, **W),
        # --- bęben: taśma rakiet na szpuli
        "mag_tube": P((1160.0, -232.0), "DRUM BODY", (0, 110), 1, 60, soot=0.4, field=[1090.0, -180.0], ftag=[-150, 0], flabel="BELT DRUM"),
        "drum_cover": P((973.0, -203.0), "DRUM COVER", (0, 87), 2, 60, soot=0.3, **M),
        "belt": P((778.0, -206.0), "ROCKET BELT", (12, 88), 3, 60, **M),
        "drum_rotor": P((632.0, -208.0), "BELT REEL", (0, -68), 4, 60, soot=0.3, **M),
        "drum_spring": P((532.0, -212.0), "DRUM SPRING", (0, -34), 5, 60, **M),
        "drum_key": P((296.0, -290.0), "WINDING KEY", (0, 30), 6, -50, **M),
        "cartridge": P((170.0, -300.0), "13 MM ROCKET", (0, -20), 2, field=[420.0, -200.0], ftag=[0, -20]),
        # --- części z montażu
        "mag_belt": V("f6_belt", "mag_tube", (1090.0, -196.0), "BELT DRUM", (-150, 0), 1, 60, soot=0.4, field=[1090.0, -190.0], ftag=[-170, 0], drops=["drum_cover", "belt", "drum_rotor", "drum_spring", "drum_key"],
                      move={"bipod_leg_l": [726.0, -160.0], "bipod_leg_r": [726.0, -104.0]}),
        "brake_salvo": V("f6_salvo", "brake", (1062.0, 70.0), "TRIPLE NOZZLE", (0, -48), 6, soot=1.0, **W),
        "scope_seeker": V("f6_seeker", "scope", (525.0, 284.0), "NIGHT SIGHT", (0, -52), 10, soot=0.3, drops=["battery_cap", "turret_cap"], **W),
        "eyecup_seeker": V("f6_seeker", "eyecup", (147.0, 290.0), "EYECUP", (0, -52), 11, piece=True, **W),
        "focus_ring_seeker": V("f6_seeker", "focus_ring", (233.0, 290.0), "FOCUS RING", (0, 38), 12, 30, piece=True, **W),
        "image_tube_seeker": V("f6_seeker", "image_tube", (331.0, 290.0), "IMAGE INTENSIFIER", (0, -30), 14, piece=True, **W),
        "objective_seeker": V("f6_seeker", "objective", (715.0, 290.0), "FRONT LENS", (0, 38), 13, 222, piece=True, **W),
        "ir_filter_seeker": V("f6_seeker", "ir_filter", (775.0, 300.0), "IR FILTER", (0, -24), 15, piece=True, **W),
        "mount_seeker": V("f6_seeker", "mount", (1085.0, 288.0), "SCOPE MOUNT", (0, -60), 9, piece=True, **W),
    },
}
