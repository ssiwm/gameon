"""SPREAD-12 (strzelba na komorze AK) w częściach (gun_strip.py): cięcia modelu `gun_spread12.glb`, lufy z montażu, bęben i wnętrze z kodu.

Z modelu gry są wszystkie części widoczne na złożonej broni; komora AK bierze zespół spustowy, żerdź i zaczep magazynka z `gun_strip_ak.py`
(przesunięte o `D`). Broń strzela tylko pojedynczo: bez samospustu, za to z zaczepem zamka. Bęben rozkłada się na korpus, pokrywę, koło
z komorami na naboje, sprężynę i kluczyk. Obrzyn i bęben 30 to bryły tej broni (ucięta lufa, skala 1,15), lufa ze zwężeniem i magazynek
8 są cięte z `gunpart_sp12_*.glb` (materiał `ext_<id>`).
Układ pracy jak GUNS["spread12"] w gun_meshy.py: x = 0 przy stopce kolby, oś lufy z = 0; prawy bok broni (okno, bezpiecznik) to y < 0."""
from gun_strip_ak import *

OFF = Vector((303, 0, -142))
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
MUZ = 1000.0                                                     # punkt, w którym gra zakłada urządzenia wylotowe
D = Vector((29.4, 0, 3.0))                                       # komora M-83 → komora tej broni

# --------------------------------------------------------------- bryły zewnętrzne z modelu gry
base = load(os.path.join(ART, "fp", "gun_spread12.glb"), OFF)
# podzespoły gry sklejone z powrotem: szwy gun_meshy.py nie leżą na szczelinach modelu
body = weld(join('frame', base['body'], base['bolt'], base['stock'], base['front'], base['muzzle'], base['mag']), caps=((0, 254.0), (0, 522.0), (0, 945.0), (2, -35.0)))
trigger = base['trigger']

# magazynek: pod skośnym spodem komory, od zaczepu w przód
BELLY = Vector((-0.039, 0, 1.0))
mag = split(body, 'mag', lambda c: 404.7 < c.x < 512 and (c - Vector((404, 0, -30.4))).dot(BELLY) < 0, fill='', planes=[((404, 0, -30.4), BELLY), ((404.7, 0, 0), X)])
front = split(body, 'front', lambda c: c.x > 522.2 and (c.z < 16.5 or c.x > 565.3), fill='', inner='', planes=[((522.2, 0, 0), X), ((0, 0, 16.5), Z), ((565.3, 0, 0), X)])
sight_rear = split(body, 'sight_rear', lambda c: (486 < c.x < 547 and c.z > 43.6) or (486 < c.x < 498.6 and c.z > 43.0),
                   planes=[((0, 0, 43.6), Z), ((547, 0, 0), X), ((0, 0, 43.0), Z), ((498.6, 0, 0), X), ((486, 0, 0), X)])
lever = poly([(309, -19), (309, -1), (314, 4.5), (320, 7), (337, 8), (351, 18.5), (392, 19.5), (392, 21), (419, 21), (419, 15), (423, 8.5), (423, 6), (395, -0.5), (325, -19.5)])
selector = split(body, 'selector', lambda c: c.y < -20.2 and lever(c), planes=[((0, -20.2, 0), Y), ((309, 0, 0), X)])
shed(selector, lambda a, lo, hi: a < 1000, body)
handle = split(body, 'handle', lambda c: 490.5 < c.x < 506.5 and 7 < c.z < 22 and c.y < -20.0, planes=[((0, -20.0, 0), Y)])
SLOPE = Vector((-0.812, 0, 0.584))                               # tylny skos pokrywy
BT, BC = Vector((0.584, 0, 0.812)), Vector((267.5, 0, 18.6))     # guzik żerdzi: kierunek wzdłuż skosu i środek
button = split(body, 'button', lambda c: abs(c.y) < 7.4 and abs((c - BC).dot(BT)) < 7.4 and (c - BC).length < 14 and (c - Vector((261.0, 0, 9.6))).dot(SLOPE) > 0, fill='bore',
               planes=[((261.0, 0, 9.6), SLOPE), ((0, 7.4, 0), Y), ((0, -7.4, 0), Y), (BC + BT * 7.4, BT), (BC - BT * 7.4, BT)])
cover = split(body, 'cover', lambda c: 260.4 < c.x < 497.6 and c.z > 6.5, fill='', inner='bore', planes=[((0, 0, 6.5), Z), ((260.4, 0, 0), X), ((497.6, 0, 0), X)])
# okno wyrzutowe: w modelu zaślepia je namalowane suwadło
WIN = [(417.5, 6), (417.5, 20.5), (421, 26.5), (425.5, 30.6), (431, 32.4), (499, 32.6), (499, 6)]
drop(split(cover, 'win', lambda c: c.y < -5 and poly(WIN)(c), fill='',
           planes=[((x0, 0, z0), (z1 - z0, 0, x0 - x1)) for (x0, z0), (x1, z1) in zip(WIN[:5], WIN[1:6])] + [((0, -5, 0), Y)]))
drop(split(cover, 'junk', lambda c: c.x > 484 and c.z > 43.3 - 0.035 * c.y * c.y, fill='', planes=[((484, 0, 0), X)]))
stock = split(body, 'stock', lambda c: c.x < 257.5 and not (c.x > 240 and c.z < -108), fill='wood', inner='blued', planes=[((257.5, 0, 0), X)])
buttplate = split(stock, 'buttplate', lambda c: c.x < 20.5, fill='park', inner='wood', planes=[((20.5, 0, 0), X)])
grip = split(body, 'grip', lambda c: (273 if c.z > -45 else 240) < c.x < 335.3 and (c - Vector((300, 0, -36.1))).dot(BELLY) < 0, fill='handle', inner='',
             planes=[((300, 0, -36.1), BELLY), ((335.3, 0, 0), X), ((273, 0, 0), X)])
catch_tip = split(body, 'catch_tip', lambda c: 394 < c.x < 402 and c.z < -61.5, planes=[((0, 0, -61.5), Z), ((394, 0, 0), X)])
drop(split(trigger, 'junk', lambda c: (c.x < 341.5 and c.z < -33.4) or (c.x > 351 and c.z > -38) or (c.x < 343 and c.z < -56), fill='', planes=[((351, 0, 0), X)]))
# tylna noga kabłąka: w grze dzielą ją spust i chwyt
drop(split(body, 'junk', lambda c: 320 < c.x < 334 and c.z < -50, fill='', planes=[((334, 0, 0), X)]))
drop(split(body, 'junk', lambda c: 255 < c.x < 276 and -60 < c.z < -36.7 + 0.039 * (c.x - 262), fill=''))      # kołnierz chwytu przed jego krawędzią
leg = prism('leg', [(333.0, -33.0), (333.0, -60.5), (336.0, -65.6), (339.6, -68.2), (341.0, -66.0), (337.4, -63.6), (335.4, -59.6), (335.4, -32.5)], -7.2, 7.2, 'blued', bev=0.5)
brake = split(front, 'brake', lambda c: c.x > 947.4, fill='bore', inner='', planes=[((947.4, 0, 0), X)])


def cut_front(o, tag, rx=693.2, tx=747.0, y=17.6, edge=17.0, wood=17.2):
    """Przód broni (`o`) na części: nasada łoża (do `rx`), nakładka, łoże, rura gazowa (do `tx`); w `o` zostaje lufa z komorą gazową i muszką."""
    out = {'hg_ring': split(o, 'hg_ring' + tag, lambda c: 684 < c.x < rx, fill='', planes=[((684, 0, 0), X), ((rx, 0, 0), X)]),
           'hg_upper': split(o, 'hg_upper' + tag, lambda c: 573.5 < c.x < 684 and c.z > 16.5, fill='', planes=[((573.5, 0, 0), X), ((0, 0, 16.5), Z)]),
           'hg_lower': split(o, 'hg_lower' + tag, lambda c: c.x < 684 and c.z < 16.5, fill=''),
           'tube': split(o, 'tube' + tag, lambda c: c.x < tx and c.z > 16.5, fill='', planes=[((tx, 0, 0), X)]), 'barrel': o}
    drop(split(o, 'junk', lambda c: c.x < 712 and c.z > 11.5, fill='', planes=[((0, 0, 11.5), Z)]))
    for x in (o, out['tube'], out['hg_lower']):
        shed(x, lambda a, lo, hi: a < 60)
    solidify(out['hg_upper'], 2.4, 'wood')
    trough(out['hg_lower'], 684, y, 11.0, 0.0, x0=524.5, end=18.0, edge=edge)
    liner(out['hg_lower'], 0.0, (523.5, 560, wood, -21.0, 12.6, 15.9), (560, 682.5, wood, -12.5, 10.0, 11.6))
    return out


def ring(o):
    """Nasada łoża: skóra z modelu na płytce z otworami na lufę i rurę gazową."""
    n = 7
    w, z0, z1, r = 17.2, -20.6, 42.8, 15.0
    pts = [Vector((sx * (w - r) + r * math.cos(a), 0, cz + r * math.sin(a))) for sx, cz, a0 in ((1, z1 - r, 0), (-1, z1 - r, 90), (-1, z0 + r, 180), (1, z0 + r, 270))
           for a in (math.radians(a0 + 90 * i / n) for i in range(n + 1))]
    p = prism('p', [(v.x, v.z) for v in pts], -3.4, 3.4, 'blued', bev=0.5)
    for zc, rr in ((0.0, 11.9), (28.0, 11.0)):
        boolean(p, revolve('cut', [(-9, rr), (9, rr)], (0, 0, zc), 'blued', seg=40, bev=0, axis='Y', close=False))
    p.data.transform(Matrix.Translation((688.6, 0, 0)) @ Matrix.Rotation(math.radians(-90), 4, 'Z'))
    solidify(o, 1.2, 'blued')
    return join(o.name, o, p)


front.name = 'barrel_ext'
F = cut_front(front, '')
sawn = copy(front)                                               # obrzyn: ta sama lufa ucięta za komorą gazową
drop(split(sawn, 'junk', lambda c: c.x > 850, fill='', planes=[((850, 0, 0), X)]))
ring(F['hg_ring'])

# lufa ze zwężeniem: model z Meshy jest większy — do skali tej broni, a odcinek między komorą gazową i muszką do długości z montażu
CHOKE = 95.2                                                     # o tyle dalej leży wylot niż fabryczny
choke = load(os.path.join(ART, "gunpart_sp12_choke.glb"), OFF, 'ext_sp12_choke')['body']
v = [x.co.z for x in choke.data.vertices if 880 < x.co.x < 985]
zc, k = (min(v) + max(v)) / 2, 0.8846
for x in choke.data.vertices:
    c = x.co
    c.y, c.z = c.y * k, (c.z - zc) * k
    q = 522.2 + (c.x - 549.6) * k
    x0, x1 = 522.2 + (870 - 549.6) * k, 522.2 + (996.7 - 549.6) * k
    end = 947.4 + CHOKE - (1030.5 - 996.7) * k                   # nasada muszki
    c.x = q if q < x0 else x0 + (q - x0) * (end - x0) / (x1 - x0) if q < x1 else end + q - x1
drop(split(choke, 'junk', lambda c: c.x < 522.2 or c.x > 947.4 + CHOKE or (c.x < 573.8 and c.z > 16.5), fill='',
           planes=[((522.2, 0, 0), X), ((947.4 + CHOKE, 0, 0), X), ((0, 0, 16.5), Z), ((573.8, 0, 0), X)]))
C = cut_front(choke, '_choke', rx=690.7, tx=751.5, y=15.0, edge=13.0, wood=14.2)
drop(split(C['hg_ring'], 'junk', lambda c: abs(c.y) < 12.6 and -13 < c.z < 38, fill=''))      # w modelu przechodzą przez nią lufa i rura
ring(C['hg_ring'])

# --------------------------------------------------------------- bęben: oś wzdłuż lufy, pochylona o 14 stopni
AX = Vector((0.970, 0, 0.243)).normalized()
HUB = Vector((458, 0, -112))
DRUM = Matrix.Translation(HUB) @ Matrix.Rotation(-math.atan2(AX.z, AX.x), 4, 'Y')


def along(c):
    """Punkt bębna: [wzdłuż osi od środka, odległość od osi]."""
    v = c - HUB
    return v.dot(AX), (v - AX * v.dot(AX)).length


def dpt(a):
    return HUB + AX * a


drop(split(mag, 'junk', lambda c: (c.z > -36.5 and abs(c.y) < 20) or c.x < 404.9, fill='', planes=[((0, 0, -36.5), Z), ((0, 20, 0), Y), ((0, -20, 0), Y)]))
drum30 = copy(mag)                                               # bęben 30: ten sam z zewnątrz, większy (skala z gun_meshy.py)
drum30.data.transform(Matrix.Translation((455, 0, -35)) @ Matrix.Scale(1.15, 4) @ Matrix.Translation((-455, 0, 35)))
box8 = load(os.path.join(ART, "gunpart_sp12_box8.glb"), OFF, 'ext_sp12_box8')['body']
FLOOR = Vector((-0.412, 0, 0.911))                               # skośny spód magazynka 8


def straight_box(o, z0=-62.0, z1=-122.0):
    """Magazynek 8: przednia ścianka modelu gry jest niżej poszarpana i ucięta — cała część między `z0` i `z1` powtórzona w dół do skośnego spodu."""
    drop(split(o, 'junk', lambda c: c.z > -36.5 or c.x < 404.9, fill='', planes=[((0, 0, -36.5), Z), ((404.9, 0, 0), X)]))
    drop(split(o, 'junk', lambda c: c.z < z1, fill='', planes=[((0, 0, z1), Z)]))
    slab = copy(o)
    drop(split(slab, 'junk', lambda c: c.z > z0, fill='', planes=[((0, 0, z0), Z)]))

    def rim(z):
        x = [v.co for v in slab.data.vertices if abs(v.co.z - z) < 0.01]
        return [(f(c.x for c in x), f(c.y for c in x)) for f in (min, max)]
    (x0, _), (x1, w0), (x2, _), (x3, w1) = *rim(z0), *rim(z1)
    d = Vector(((x2 + x3 - x0 - x1) / 2, 0, z1 - z0))
    for v in slab.data.vertices:                                 # góra powtórki dokładnie w przekroju, na którym kończy się oryginał
        t = (v.co.z - z1) / (z0 - z1)
        m = (x0 + x1) / 2 * t + (x2 + x3) / 2 * (1 - t)
        v.co.x = m + (v.co.x - m) * (1 + t * ((x3 - x2) / (x1 - x0) - 1))
        v.co.y *= 1 + t * (w1 / w0 - 1)
    more = [move(d, copy(slab)), move(d * 2, slab)]
    join(o.name, o, *more)
    drop(split(o, 'junk', lambda c: (c - Vector((471, 0, -220))).dot(FLOOR) < 0, fill='', planes=[((471, 0, -220), FLOOR)]))
    weld(o, dist=0.6)
    x = [v.co for v in o.data.vertices if (v.co - Vector((471, 0, -220))).dot(FLOOR) < 0.02]
    a, b, w = min(x, key=lambda c: c.x), max(x, key=lambda c: c.x), max(c.y for c in x)
    n = FLOOR
    return a.copy(), b.copy(), w, n


a, b, w, n = straight_box(box8)
q = (b - a).normalized()
q.y = 0
plate = [a - q * 1.6 + n * 5.0, a - q * 1.6 - n * 2.4, b + q * 1.6 - n * 2.4, b + q * 1.6 + n * 5.0]
box8 = join('mag_box8', box8, prism('plate', [(p.x, p.z) for p in plate], -w - 1.4, w + 1.4, 'park', bev=1.2))
drum_key = split(mag, 'drum_key', lambda c: along(c)[0] > 33.4 and along(c)[1] < 12.4, fill='steel', planes=[(dpt(33.4), AX)])
drum_cover = split(mag, 'drum_cover', lambda c: along(c)[0] < -21.8, fill='', planes=[(dpt(-21.8), AX)])
solidify(mag, 1.4, 'paint')
solidify(drum_cover, 1.4, 'paint')
shed(drum_cover, lambda a, lo, hi: a < 200)
shed(mag, lambda a, lo, hi: a < 100)
shed(drum30, lambda a, lo, hi: a < 100)
shed(body, lambda a, lo, hi: a < 60)
solidify(cover, 1.1, 'park')


def tub(o):
    """Puste wnętrze komory: zatyczka góry po cięciu pokrywy znika, w jej miejscu brzeg z szynami i wanna z blachy; gniazdo lufy z przodu."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    # także skośna zatyczka między czołem komory i spodem podstawy celownika: tam idą dwie osobne ścianki
    skin = [i for i, m in enumerate(o.data.materials) if m.name == 'ext']
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if (258 < f.calc_center_median().x < 498 and 5.8 < f.calc_center_median().z < 7.2 and f.normal.z > 0.9)
                               or (f.material_index not in skin and max(v.co.x for v in f.verts) > 523 and min(v.co.z for v in f.verts) < 16.4)], context='FACES')
    bm.to_mesh(o.data)
    bm.free()
    rim = prism('rim', [(258.5, 5.0), (258.5, 6.5), (498.5, 6.5), (498.5, 5.0)], -19.5, 19.5, 'park', bev=0)
    boolean(rim, prism('cut', [(268, 0), (268, 12), (490, 12), (490, 0)], -15.8, 15.8, 'park', bev=0))
    w = prism('w', [(260, -34.8), (260, 5.6), (497.5, 5.6), (497.5, -25.6)], -18.3, 18.3, 'park', bev=0)
    bm = bmesh.new()
    bm.from_mesh(w.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z > 0.9], context='FACES')
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(w.data)
    bm.free()
    floor = prism('d', [(259, -35.9), (259, -34.9), (336, -31.9), (336, -32.9)], -18.6, 18.6, 'park', bev=0)
    face = prism('face', [(520.4, -24.6), (520.4, 16.4), (522.2, 16.4), (522.2, -24.6)], -19.0, 19.0, 'park', bev=0)
    under = prism('under', [(521, 15.4), (521, 16.5), (565, 16.5), (565, 15.4)], -14.8, 14.8, 'park', bev=0)
    nose = prism('nose', [(562.6, 15.4), (562.6, 41.0), (564.2, 41.0), (564.2, 15.4)], -14.6, 14.6, 'park', bev=0)
    boolean(nose, revolve('cut', [(550, 10.8), (570, 10.8)], (0, 0, 28.0), 'park', seg=40, bev=0, close=False))
    seat = revolve('seat', [(520.0, 11.6), (520.0, 16.4), (523.2, 16.4), (523.2, 11.6)], (0, 0, 0), 'park', seg=48, bev=0.4)
    dark = revolve('dark', [(520.4, 11.7), (522.8, 11.7)], (0, 0, 0), 'bore', seg=40, bev=0, close=False)
    dark2 = revolve('dark2', [(497.0, 9.0), (497.9, 9.0)], (0, 0, 28.0), 'bore', seg=40, bev=0, close=False)
    return join(o.name, o, rim, w, floor, face, under, nose, seat, dark, dark2)


join('frame', tub(body), leg)
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    smooth(o)

# --------------------------------------------------------------- wnętrze: suwadło, zamek, sprężyna powrotna
ZG = 27.5                                                        # oś tłoka
top = revolve('carrier', [(384, 10.6), (503, 10.6)], (0, 0, ZG), 'park', seg=48, bev=0.6, close=False)
low = prism('low', [(384, 3), (384, 26), (503, 26), (503, -4), (440, -4), (432, 3), (408, 3), (398, -1)], -14.4, 14.4, 'park', bev=1.0)
for o in (top, low):
    boolean(o, revolve('cut', [(372, 7.4), (473, 7.4)], (0, 0, ZG), 'park', seg=32, bev=0, close=False))
boolean(low, revolve('cut', [(422, 10.9), (512, 10.9)], (0, 0, 0), 'park', seg=40, bev=0, close=False))
boolean(low, prism('cut', [(444, -9), (460, -9), (475, 5), (475, 7.2), (463, 7.2), (455, 1)], -17, -9, 'park', bev=0))        # krzywka rygli
rail_r = prism('rail', [(388, 7.4), (388, 16.6), (503, 16.6), (503, 7.4)], -18.2, -12.0, 'park', bev=0.7)
rail_l = prism('rail', [(388, 7.4), (388, 16.6), (503, 16.6), (503, 7.4)], 12.0, 17.6, 'park', bev=0.7)
root = prism('root', [(489.6, 7.6), (489.6, 21.4), (504.6, 21.4), (504.6, 7.6)], -20.8, -11.0, 'park', bev=1.0)
rod = revolve('piston', [(495, 9.8), (506, 9.0), (515, 6.8), (529, 5.4), (724, 5.4), (726, 8.2), (729, 8.2), (730, 7.0), (732.4, 7.0), (733.4, 8.2), (736.4, 8.2), (737.4, 7.0), (739.8, 7.0),
                         (740.8, 8.2), (751, 8.2), (753.4, 6.4)], (0, 0, ZG), 'steel', seg=40, bev=0.2, close=False)
join('carrier', top, low, rail_r, rail_l, root, rod, handle)
b = revolve('bolt', [(424, 3.2), (424, 6.4), (426, 7.2), (459, 7.2), (463, 10.7), (498, 10.7), (500, 13.4), (514, 13.4), (515.4, 12.4), (515.4, 11.5), (512.6, 11.3), (512.6, 1.8), (452, 1.8), (451, 3.2)],
            (0, 0, 0), 'bright', seg=52, bev=0.3)
boolean(b, prism('cut', [(489, 4.0), (518, 4.0), (518, 12.0), (489, 12.0)], -17, -6.6, 'bright', bev=0))                      # gniazdo pazura
l1 = prism('lug', [(500, -9), (512, -9), (512, 2), (504, 2), (500, -1.4)], -17.6, -9.0, 'bright', bev=0.9)
l2 = prism('lug', [(500, -6.4), (512, -6.4), (512, 6.4), (503, 6.4), (500, 2.6)], 9.0, 17.6, 'bright', bev=0.9)
l3 = prism('lug', [(468, 7), (487, 7), (487, 15), (481, 17), (472, 14.6)], -5.0, 5.0, 'bright', bev=0.9)
join('bolt', b, l1, l2, l3)
revolve('firing_pin', [(419, 3.0), (419, 4.4), (429, 4.4), (430, 3.1), (450, 3.1), (453, 2.4), (500, 2.4), (507, 1.7), (518, 1.3), (519, 0.5)], (0, 0, 0), 'bright', seg=26, bev=0.15,
        close=False)
prism('extractor', [(491, 5.0), (508, 4.6), (513, 5.8), (517.0, 5.2), (517.4, 8.2), (512.4, 9.0), (502.6, 11.2), (491, 10.6)], -13.4, -7.4, 'steel', bev=0.5, holes=((503.0, 7.8, 1.3),))
tube('extractor_spring', coil((480, -10.2, 7.6), (493, -10.2, 7.6), 2.1, 6, 1.0, 16), 0.42, 'spring', seg=8)
revolve('extractor_pin', [(-9.4, 1.0), (-9.4, 1.4), (10.4, 1.4), (10.4, 1.0)], (503.0, -10.4, 0), 'bright', seg=18, bev=0.12, axis='Z', close=False)
tip = Vector((0.812, 0, -0.584))                                 # trzpień guzika przez skos pokrywy do stopki żerdzi
recoil(D, join('button', button, tube('b', [BC + tip * 1.0, BC + tip * 19.0], 5.0, 'park', seg=24)))

# --------------------------------------------------------------- lufa, rura gazowa
BORE = 8.2
THREAD = [(949.0 + 1.1 * i, 9.5 if i % 2 else 8.9) for i in range(19)]


def barrel(name, ext, muz):
    """Lufa: komora nabojowa i część pod łożem z kodu, dalej bryła z modelu, na końcu gwint pod osłonę albo urządzenie wylotowe."""
    a = revolve('b', [(500, 11.6), (500, 14.4), (502, 15.0), (521, 15.0), (522.4, 15.8), (532, 15.8), (534, 14.4), (566, 13.8), (640, 12.4), (690, 11.2), (704, 9.8), (704, BORE), (582, BORE), (574, 10.5),
                      (503, 10.5), (502, 11.6)], (0, 0, 0), 'park', seg=60, bev=0.4)
    d = muz - MUZ
    t = revolve('t', [(944 + d, 9.6)] + [(x + d, r) for x, r in THREAD] + [(970.4 + d, 8.9), (970.4 + d, BORE), (944 + d, BORE)], (0, 0, 0), 'steel', seg=40, bev=0)
    c = revolve('c', [(576, BORE - 0.05), (969.8 + d, BORE - 0.05)], (0, 0, 0), 'bore', seg=32, bev=0, close=False)
    return join(name, ext, a, t, c)


def gas_tube(name, ext):
    a = revolve('g', [(566, 9.0), (566, 10.6), (746, 10.6), (746, 9.0)], (0, 0, 28.0), 'park', seg=48, bev=0.3)
    e = revolve('e', [(744.6, 9.1), (745.4, 9.1)], (0, 0, 28.0), 'bore', seg=32, bev=0, close=False)
    return join(name, solidify(ext, 1.0, 'park'), a, e)


barrel('barrel', F['barrel'], MUZ)
gas_tube('gas_tube', F['tube'])
barrel('barrel_choke', C['barrel'], MUZ + CHOKE)
gas_tube('gas_tube_choke', C['tube'])
barrel('barrel_sawn', sawn, 905.0)
for n in ('gas_tube', 'hg_upper', 'hg_lower', 'hg_ring'):
    copy(bpy.data.objects[n]).name = n + '_sawn'
dp = revolve('detent', [(936, 1.0), (936.6, 1.8), (946.4, 1.8), (946.8, 1.2)], (0, 0, -9.8), 'bright', seg=18, bev=0.15, close=False)
ds = tube('ds', coil((926, 0, -9.8), (936.4, 0, -9.8), 1.5, 6, 1.0, 16), 0.3, 'spring', seg=8)
join('detent', dp, ds)
revolve('sight_front', [(29, 2.4), (30, 3.4), (41, 3.4), (41.6, 1.6), (52.6, 1.5), (53, 1.0)], (930.0, 0, 0), 'blued', seg=24, bev=0.2, axis='Z', close=False)

# --------------------------------------------------------------- zespół spustowy, zaczep zamka, bezpiecznik
fire_group(D, trigger, auto=False)
HO = (AP[0] + D.x, AP[1] + D.z)
ho = prism('hold_open', [(391, -17), (397, -19.4), (404, -16), (406.4, -6), (405, 5.2), (399.6, 5.8), (398.4, -4.6), (391.6, -9)], -2.6, 2.6, 'steel', bev=0.6, holes=((HO[0], HO[1], 2.2),))
tab = prism('tab', [(390.4, -30.5), (396.2, -31.5), (397.4, -17), (391.4, -14.5)], -4.6, 4.6, 'steel', bev=0.8)
hs = tube('hs', [Vector((389, 3.4, -20))] + coil((HO[0], 3.4, HO[1]), (HO[0], 9.4, HO[1]), 4.2, 4, 0.4, 18) + [Vector((408, 9.4, -17))], 0.6, 'spring', seg=8)
join('hold_open', ho, tab, hs)
pins('hold_pin', *HO, 2.1, 18.6)
ax = revolve('axle', [(-20.8, 8.4), (-19.8, 8.4), (-19.4, 5.2), (14.8, 5.2), (15.4, 4.4)], (324, 0, -6.5), 'steel', seg=28, bev=0.3, axis='Y', close=False)
st = prism('stop', [(319, -10.5), (329, -10.5), (337, -18.5), (339, -15), (330, -1.5), (319, -1.9)], 1.0, 6.0, 'steel', bev=0.6)
join('selector', selector, ax, st)
furniture(D, Vector((22.6, 0, 5.5)), kit=False)
mag_catch(Vector((29.4, 0, 2.0)), catch_tip)


# --------------------------------------------------------------- bęben: szyjka z wargami, koło z komorami, sprężyna, oś
def tower(name, ext):
    """Szyjka magazynka z wargami (jeden rząd naboi 12/70) i zaczepami."""
    lip = prism('lips', [(407.6, -40), (408.4, -15), (413, -9.6), (470, -7.4), (475, -12), (477.6, -40)], -13.6, 13.6, 'blued', bev=1.2)
    boolean(lip, prism('cut', [(411.5, -16), (411.5, 6), (482, 6), (482, -12), (474.6, -16)], -7.2, 7.2, 'blued', bev=0))
    boolean(lip, revolve('cut', [(411.5, 11.4), (475.4, 11.4)], (0, 0, -18.6), 'blued', seg=36, bev=0, close=False))
    col = prism('col', [(405.4, -42), (405.6, -32), (478.8, -29.4), (480.4, -42)], -14.4, 14.4, 'blued', bev=1.2)
    boolean(col, revolve('cut', [(411.5, 11.4), (475.4, 11.4)], (0, 0, -18.6), 'blued', seg=36, bev=0, close=False))
    r1 = prism('rl', [(404.8, -25), (409.6, -25), (409.6, -15.6), (406.6, -15.6)], -5.4, 5.4, 'blued', bev=0.6)
    r2 = prism('fl', [(474, -25), (479.6, -23), (479.6, -16.6), (475, -15)], -7.0, 7.0, 'blued', bev=0.6)
    return join(name, ext, lip, col, r1, r2)


def on_axis(o):
    """Bryła zbudowana wokół osi X w zerze → na oś bębna."""
    o.data.transform(DRUM)
    return o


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


def sprocket(name, x0, x1, m, n=12, rc=54.5, rp=11.0, rout=62.5):
    """Tarcza koła bębna z wycięciami na naboje."""
    al = math.acos((rc * rc + rout * rout - rp * rp) / (2 * rc * rout))
    be = math.atan2(rout * math.sin(al), rout * math.cos(al) - rc)
    pts = []
    for i in range(n):
        a0 = 2 * math.pi * i / n
        for j in range(11):
            t = -be - (2 * math.pi - 2 * be) * j / 10
            y, z = rc + rp * math.cos(t), rp * math.sin(t)
            pts.append((y * math.cos(a0) - z * math.sin(a0), y * math.sin(a0) + z * math.cos(a0)))
        pts += [(rout * math.cos(a0 + t), rout * math.sin(a0 + t)) for t in (math.pi / n,)]
    p = prism(name, pts, x0, x1, m, bev=0.6, holes=((0, 0, 9.0),))
    p.data.transform(Matrix.Rotation(math.radians(-90), 4, 'Z'))
    return p


tower('mag_box8', box8)
seat = on_axis(revolve('seat', [(31.6, 9.4), (31.6, 13.6), (34.0, 13.6), (34.0, 9.4)], (0, 0, 0), 'steel', seg=44, bev=0.4))
tower('mag_tube', join('mag_tube', mag, seat))
# oparcie zaczepu na pokrywie (w modelu gry prześwituje tam zaczep magazynka)
stop = prism('stop', [(398.4, -34.5), (407.0, -34.5), (417.0, -73.0), (408.6, -73.0)], -12.6, 12.6, 'blued', bev=1.2)
stop30 = copy(stop)
stop30.data.transform(Matrix.Translation((455, 0, -35)) @ Matrix.Scale(1.15, 4) @ Matrix.Translation((-455, 0, 35)))
join('drum_cover', drum_cover, stop)
tower('mag_drum30', join('mag_drum30', drum30, stop30))
d1 = sprocket('d1', -28, -22, 'park')
d2 = sprocket('d2', 20, 26, 'park')
hub = revolve('hub', [(-29, 9.0), (-29, 26), (28, 26), (28, 9.0)], (0, 0, 0), 'paint', seg=56, bev=0.6)
flange = revolve('flange', [(-31, 9.0), (-31, 27), (-29.6, 28), (-28, 28), (-28, 9.0)], (0, 0, 0), 'steel', seg=56, bev=0.4)
ribs = [prism('rib', [(-22, 25), (20, 25), (20, 39), (-22, 39)], -1.6, 1.6, 'paint', bev=0.4) for i in range(6)]
for i, r in enumerate(ribs):
    r.data.transform(Matrix.Rotation(math.radians(15 + 60 * i), 4, 'X'))
on_axis(join('drum_rotor', d1, d2, hub, flange, *ribs))
N = 260
sp = [((7.5 + 16.5 * (i / N) ** 0.9) * math.cos(2 * math.pi * 6.2 * i / N), (7.5 + 16.5 * (i / N) ** 0.9) * math.sin(2 * math.pi * 6.2 * i / N)) for i in range(N + 1)]
hook = [(2.0, 0.6), (5.4, 0.2)]
on_axis(ribbon('drum_spring', hook + sp, 15.0, 0.9, 'blued'))
axl = revolve('drum_axle', [(-39, 3.4), (-39, 9.0), (-34.5, 9.0), (-34.2, 4.2), (14, 4.2), (14.6, 3.4), (22, 3.4), (22.6, 2.6)], (0, 0, 0), 'bright', seg=30, bev=0.3, close=False)
boolean(axl, prism('cut', [(-41, -1.0), (-36.6, -1.0), (-36.6, 1.0), (-41, 1.0)], -12, 12, 'bright', bev=0))
on_axis(axl)
sh_ = revolve('shaft', [(12, 3.6), (12, 5.0), (22, 5.0), (22.4, 6.4), (33, 6.4), (33, 3.6)], (0, 0, 0), 'steel', seg=30, bev=0.3)
join('drum_key', on_axis(sh_), drum_key)
f1 = revolve('f1', [(-30, 6.0), (-30, 9.6), (-28.6, 10.2), (28, 10.2), (30, 9.0), (30, 6.0)], (442, 0, -52), 'follower', seg=40, bev=0.3)
f2 = prism('f2', [(424, -88), (424, -56), (460, -56), (460, -88)], -2.4, 2.4, 'follower', bev=0.8)
f3 = prism('f3', [(420, -96), (420, -82), (464, -82), (464, -96)], -5.6, 5.6, 'follower', bev=1.0)
join('mag_follower', f1, f2, f3)

# nabój 12/70 na wargach
CART = 412.0
case = revolve('case', [(0.6, 3.6), (0, 3.8), (0, 11.0), (1.7, 11.1), (2.2, 10.35), (16.4, 10.3), (16.8, 9.9)], (0, 0, 0), 'brass', seg=48, bev=0.12, close=False)
prim = revolve('prim', [(-0.1, 2.6), (0.7, 3.4)], (0, 0, 0), 'copper', seg=28, bev=0, close=False)
hull = revolve('hull', [(15, 9.6), (16.4, 10.15), (59, 10.05), (62.6, 9.5), (63.6, 8.2), (62.8, 7.0), (60.8, 5.2), (60.2, 2.0)], (0, 0, 0), 'hull', seg=48, bev=0.0, close=False)
for i in range(6):                                               # gwiazdka zawinięcia łuski
    k = prism('k', [(60.0, 0.8), (62.2, 6.6), (63.4, 7.4), (60.0, 7.4)], -0.35, 0.35, 'hull', bev=0)
    k.data.transform(Matrix.Rotation(math.radians(60 * i), 4, 'X'))
    hull = join('hull', hull, k)
move(Vector((CART, 0, -18.6)), join('cartridge', case, prim, hull))
make_tools(560)
bpy.data.objects['tool_rod'].data.transform(Matrix.Diagonal((1, 1.65, 1.65, 1)))       # wycior do lufy 12

# --------------------------------------------------------------- układ widoku (mm; x wzdłuż lufy, y w górę)
W = {"with": "frame"}
M = {"with": "mag_tube"}
DRUMS = ["drum_cover", "drum_rotor", "drum_spring", "drum_axle", "drum_key", "mag_follower"]
FRONT = ["gas_tube", "hg_upper", "hg_lower", "hg_ring"]
TONE = 0.62                                                      # jasne drewno: lampy widoku prześwietlałyby je do żółci


def V(var, base, *a, **kw):
    """Część wariantu z montażu `var` w miejscu fabrycznej `base`; `piece` — podpis z układu, a nie nazwa z montażu (`dx`: z montażu)."""
    return P(*a, opt=var, base=base, **({} if "drops" in kw else {"piece": True}), **kw)


def front_kit(var, tag, barrel_at, dx, name, drops=(), stag=(104, 66), tag_at=(-60, 26), **kw):
    """Zestaw lufy z montażu: lufa, rura gazowa, nakładka, łoże i nasada w miejscach fabrycznych."""
    p = LAYOUT["parts"]
    out = {"barrel" + tag: V(var, "barrel", barrel_at, name, tag_at, 25, stag=list(stag), soot=1.0, wear="barrel", dx=dx, drops=list(drops), **kw, **W)}
    for n in FRONT:
        d = {k: v for k, v in p[n].items() if k not in ("at", "label", "tag", "order", "yaw")}
        if d.get("with") == "gas_tube":
            d["with"] = "gas_tube" + tag
        out[n + tag] = V(var, n, p[n]["at"], p[n]["label"], p[n]["tag"], p[n]["order"], yaw=p[n]["yaw"], **d)
    p.update(out)


LAYOUT = {
    "key": "spread12",
    "origin": [303.0, 142.0],
    "bore": [512.0, 969.8], "muzzle": MUZ,                       # komora i korona lufy (nagar, wycior), punkt urządzeń wylotowych
    "lips": [444.0, -14.0],
    "tag_scale": 0.86, "tool_scale": 1.6,
    "view": [-40.0, -336.0, 1124.0, 318.0], "field_view": [-40.0, -316.0, 1050.0, 290.0], "swap_view": [170.0, -310.0, 1250.0, 296.0],
    "action": {"parts": ["carrier", "bolt", "firing_pin", "extractor", "extractor_spring", "extractor_pin"], "travel": 92.0, "spring": "recoil_spring"},
    "work": [["rod", "barrel"], ["brush", "carrier"], ["brush", "bolt"], ["rag", "gas_tube"], ["rag", "frame"]],
    "oil": ["carrier", "bolt", "hammer"],
    "field_work": [["rod", "barrel"], ["brush", "carrier"], ["rag", "frame"]],
    "field_oil": ["carrier", "recoil_spring"],
    "swap": {"kind": "front", "frame": [-30.0, 0.0], "old": [130.0, -136.0], "new": [130.0, 80.0], "brake": [1130.0, 226.0],
             "out": {"gas_tube": [0.0, 34.0], "hg_upper": [0.0, 62.0], "hg_lower": [0.0, -36.0], "hg_ring": [34.0, 0.0], "detent": [0.0, 0.0], "sight_front": [0.0, 0.0], "barrel": [0.0, 0.0]}},
    "extra": {
        "sp12_ported": P((1010.0, 2.0), "PORTED BRAKE", (0, -24), 10, soot=1.0, replaces=["brake"], **W),
    },
    "parts": {
        "cover": P((244.0, 262.0), "RECEIVER COVER", (0, -30), 5, soot=0.6, field=[212.0, 230.0], ftag=[0, -30]),
        "recoil_guide": P((482.0, 262.0), "SPRING GUIDE", (20, -28), 6, soot=0.4, field=[484.0, 226.0], ftag=[0, -28], flabel="RECOIL SPRING"),
        "recoil_spring": P((678.0, 268.0), "RECOIL SPRING", (0, -18), 7, soot=0.5, wear="springs", **{"with": "recoil_guide"}),
        "gas_tube": P((870.0, 262.0), "GAS TUBE", (0, -28), 12, soot=1.0, field=[756.0, 222.0], ftag=[0, -32]),
        "hg_upper": P((1040.0, 262.0), "UPPER HANDGUARD", (0, -30), 13, soot=0.4, tone=TONE, **{"with": "gas_tube"}),
        "carrier": P((212.0, 178.0), "BOLT CARRIER", (0, -34), 8, soot=1.0, field=[240.0, 126.0], ftag=[0, -34]),
        "bolt": P((484.0, 178.0), "BOLT", (0, -28), 9, soot=1.0, field=[560.0, 126.0], ftag=[0, -28]),
        "firing_pin": P((602.0, 178.0), "FIRING PIN", (0, -16), 20, soot=0.7, **{"with": "bolt"}),
        "extractor": P((696.0, 180.0), "EXTRACTOR", (0, -16), 22, soot=0.7, **{"with": "bolt"}),
        "extractor_spring": P((762.0, 194.0), "EXTRACTOR SPRING", (0, 12), 23, 70, **{"with": "bolt"}),
        "extractor_pin": P((762.0, 166.0), "EXTRACTOR PIN", (0, -20), 21, **{"with": "bolt"}),
        "sight_rear": P((850.0, 180.0), "REAR SIGHT", (0, -22), 26, **W),
        "sight_front": P((928.0, 182.0), "FRONT SIGHT", (0, -24), 27, 25, **W),
        "detent": P((1012.0, 182.0), "DETENT PIN", (0, -14), 11, 20, **W),
        "hg_ring": P((1086.0, 180.0), "HANDGUARD CAP", (-6, -46), 11, 60, **W),
        "buttplate": P((-18.0, 50.0), "BUTT PLATE", (22, 72), 17, **W),
        "stock": P((116.0, 48.0), "STOCK", (30, -58), 15, tone=TONE, **W),
        "frame": P((412.0, 62.0), "RECEIVER", (-90, 42), 0, soot=0.8, rub=[-60.0, 4.0, 70.0, 12.0], field=[401.0, -40.0], ftag=[112, -50]),
        "barrel": P((850.0, 76.0), "BARREL", (-60, 26), 25, stag=[104, 66], soot=1.0, wear="barrel", **W),
        "brake": P((1010.0, 2.0), "THREAD PROTECTOR", (0, -24), 10, soot=1.0, muzzle=True, **W),
        "hg_lower": P((722.0, -6.0), "LOWER HANDGUARD", (0, -38), 14, soot=0.4, tone=TONE, **W),
        "selector": P((880.0, -2.0), "SAFETY", (0, -30), 28, soot=0.4, **W),
        "hammer": P((292.0, -62.0), "HAMMER", (0, -32), 31, soot=0.6, **W),
        "hammer_spring": P((354.0, -62.0), "HAMMER SPRING", (0, 26), 32, **W),
        "trigger": P((424.0, -62.0), "TRIGGER", (0, -36), 34, **W),
        "disconnector": P((500.0, -56.0), "DISCONNECTOR", (0, -24), 35, **W),
        "disconnector_spring": P((560.0, -60.0), "DISC. SPRING", (13, 16), 36, **W),
        "hold_open": P((612.0, -76.0), "BOLT HOLD-OPEN", (0, -30), 38, **W),
        "pin_wire": P((280.0, -146.0), "PIN WIRE", (0, -22), 29, **W),
        "hammer_pin": P((362.0, -146.0), "HAMMER PIN", (0, -14), 30, 70, **W),
        "trigger_pin": P((446.0, -146.0), "TRIGGER PIN", (0, -14), 33, 70, **W),
        "hold_pin": P((538.0, -146.0), "HOLD-OPEN PIN", (0, -14), 37, 70, **W),
        "stock_screws": P((206.0, -72.0), "STOCK SCREWS", (0, -26), 16, **W),
        "grip": P((36.0, -170.0), "PISTOL GRIP", (0, -66), 41, **W),
        "grip_screw": P((116.0, -166.0), "GRIP SCREW", (0, -54), 40, **W),
        "grip_nut": P((116.0, -92.0), "GRIP NUT", (0, 14), 42, 30, **W),
        "mag_catch": P((196.0, -150.0), "MAG CATCH", (0, -34), 39, **W),
        "catch_spring": P((196.0, -232.0), "CATCH SPRING", (0, -18), 40, 40, **W),
        "mag_tube": P((1012.0, -178.0), "DRUM BODY", (0, -118), 1, 60, soot=0.6, field=[890.0, -168.0], ftag=[120, 50], flabel="DRUM MAGAZINE"),
        "drum_cover": P((832.0, -164.0), "DRUM COVER", (0, 94), 2, 60, soot=0.4, **M),
        "drum_rotor": P((664.0, -176.0), "DRUM ROTOR", (0, -76), 4, 60, soot=0.4, **M),
        "drum_spring": P((544.0, -220.0), "DRUM SPRING", (0, -34), 5, 60, **M),
        "drum_axle": P((452.0, -218.0), "DRUM AXLE", (0, -24), 3, 20, **M),
        "drum_key": P((372.0, -218.0), "WINDING KEY", (0, -26), 6, -50, **M),
        "mag_follower": P((290.0, -226.0), "FOLLOWER", (0, -38), 3, soot=0.4, **M),
        "cartridge": P((104.0, -264.0), "12/70", (0, -18), 2, field=[600.0, -190.0], ftag=[0, -20]),
        # --- magazynki z montażu
        "mag_drum30": V("sp12_drum30", "mag_tube", (990.0, -178.0), "DRUM MAGAZINE", (0, -132), 1, 60, soot=0.6, field=[890.0, -168.0], ftag=[130, 50], drops=DRUMS),
        "mag_box8": V("sp12_box8", "mag_tube", (900.0, -180.0), "BOX MAGAZINE", (90, 40), 1, soot=0.6, field=[890.0, -168.0], ftag=[100, 50], drops=DRUMS),
    },
}
front_kit("sp12_sawn", "_sawn", (790.0, 70.0), -95.0, "SAWN BARREL", drops=["sight_front", "detent"])
front_kit("sp12_choke", "_choke", (820.0, 62.0), CHOKE, "CHOKE BARREL", tag_at=(-104, 26))
