"""M-83 (układ AKM) w częściach (gun_strip.py): cięcia modelu `gun_m83.glb` i wariantów luf, wnętrze z brył z kodu i układ widoku.

Z modelu gry są wszystkie części, które widać na złożonej broni: komora zamkowa, pokrywa (z wyciętym oknem i pustym wnętrzem), kolba ze
stopką, chwyt, łoże, nakładka, lufa z muszką, kompensator, celownik, bezpiecznik i magazynek. Suwadło, zamek, sprężyny, zespół spustowy,
wnętrze lufy i drobnicę budują bryły z kodu. Lufa krótka i RPK oraz kolba AKMS są pocięte tak samo z `gunpart_m83_*.glb` (materiał `ext_<id>`).
Układ pracy jak GUNS["m83"] w gun_meshy.py: x = 0 na stopce kolby, oś lufy z = 0; prawy bok broni (okno, bezpiecznik) to y < 0."""
from gun_strip_lib import *

OFF = Vector((276, 0, -142))
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
MUZ = 880.0                                                      # punkt, w którym gra zakłada urządzenia wylotowe

# --------------------------------------------------------------- bryły zewnętrzne z modelu gry
base = load(os.path.join(ART, "fp", "gun_m83.glb"), OFF)
# podzespoły gry sklejone z powrotem: szwy gun_meshy.py nie leżą na szczelinach modelu (kolba zabierała 7 mm komory, łoże było w dwóch częściach)
body = weld(join('frame', base['body'], base['bolt'], base['stock']), caps=((0, 242.0),))
front = weld(join('front', base['front'], base['muzzle']), caps=((0, 841.0),))
mag = base['mag']
trigger = base['trigger']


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


def drop(o):
    bpy.data.objects.remove(o)


sight_rear = split(body, 'sight_rear', lambda c: (459 < c.x < 517.5 and c.z > 41.5) or (459 < c.x < 470.0 and c.z > 37.4),
                   planes=[((0, 0, 41.5), Z), ((517.5, 0, 0), X), ((0, 0, 37.4), Z), ((470.0, 0, 0), X), ((459.0, 0, 0), X)])
lever = poly([(284, -23), (284, 4), (320, 17), (394, 17), (394, 1.5), (372, -5), (340, -12.5), (300, -23)])
selector = split(body, 'selector', lambda c: c.y < -18.0 and lever(c), planes=[((0, -18.0, 0), Y)])
shed(selector, lambda a, lo, hi: a < 1000, body)
handle = split(body, 'handle', lambda c: 457 < c.x < 472 and 3 < c.z < 21.5 and c.y < -16.9, planes=[((0, -16.9, 0), Y)])
SLOPE = Vector((-0.78, 0, 0.625))                                # tylny skos pokrywy
button = split(body, 'button', lambda c: c.x < 250.5 and abs(c.y) < 7 and 10 < c.z < 24 and (c - Vector((243.0, 0, 11.0))).dot(SLOPE) > 0.5,
               fill='bore', planes=[((243.4, 0, 11.3), SLOPE)])
cover = split(body, 'cover', lambda c: 235.1 < c.x < 468.8 and c.z > 6.8, fill='', inner='bore', planes=[((0, 0, 6.8), Z), ((235.1, 0, 0), X), ((468.8, 0, 0), X)])
shed(cover, lambda a, lo, hi: lo.x > 375 and hi.y < -2.5)        # okno wyrzutowe: w modelu zaślepia je ścianka z namalowanym suwadłem
stock = split(body, 'stock', lambda c: c.x < 234.9 and not (c.x > 220 and c.z < -108), fill='wood', inner='blued', planes=[((234.9, 0, 0), X)])
buttplate = split(stock, 'buttplate', lambda c: c.x < 9.3, fill='park', inner='wood', planes=[((9.3, 0, 0), X)])
GRIP = Vector((-0.0508, 0, 1.0))
grip = split(body, 'grip', lambda c: 225 < c.x < 305.4 and (c - Vector((276, 0, -37.7))).dot(GRIP) < 0, fill='handle', inner='',
             planes=[((276, 0, -37.7), GRIP), ((305.4, 0, 0), X)])
catch_tip = split(body, 'catch_tip', lambda c: 361.6 < c.x < 373 and c.z < -64.6, planes=[((0, 0, -64.6), Z), ((361.6, 0, 0), X)])
stub = split(body, 'stub', lambda c: c.x > 490.7 and c.z < 12.1, fill='', inner='', planes=[((490.7, 0, 0), X), ((0, 0, 12.1), Z)])


def tub(o):
    """Puste wnętrze komory: półka z modelu gry znika, w jej miejscu brzeg z szynami i wanna z blachy."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if 243 < f.calc_center_median().x < 461 and abs(f.calc_center_median().y) < 16.2 and 3.9 < f.calc_center_median().z < 7.2
                               and f.normal.z > 0.9], context='FACES')
    bm.to_mesh(o.data)
    bm.free()
    rim = prism('rim', [(240, 3.4), (240, 4.9), (466, 4.9), (466, 3.4)], -17.0, 17.0, 'park', bev=0)
    boolean(rim, prism('cut', [(246, 0), (246, 9), (459, 9), (459, 0)], -13.6, 13.6, 'park', bev=0))
    w = prism('w', [(243, -28.0), (243, 4.0), (462, 4.0), (462, -28.0)], -15.6, 15.6, 'park', bev=0)
    bm = bmesh.new()
    bm.from_mesh(w.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z > 0.9], context='FACES')
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(w.data)
    bm.free()
    # czoło komory z gniazdem lufy, spód podstawy celownika i dno nad chwytem — tam, gdzie w modelu gry stykały się części
    front = prism('f', [(478, -28.5), (478, 11.8), (490.6, 11.8), (490.6, -28.5)], -16.2, 16.2, 'park', bev=0.5)
    boolean(front, revolve('cut', [(470, 12.8), (500, 12.8)], (0, 0, 0), 'park', seg=44, bev=0, close=False))
    base = prism('b', [(488, 12.0), (488, 13.2), (534.4, 13.2), (534.4, 12.0)], -12.4, 12.4, 'park', bev=0)
    floor = prism('d', [(240, -30.6), (240, -29.2), (304, -29.2), (304, -30.6)], -14.6, 14.6, 'park', bev=0)
    # spód przy magazynku ma w teksturze gry kolor magazynka
    if 'park' not in o.data.materials:
        o.data.materials.append(mat('park'))
    i = list(o.data.materials).index(MAT['park'])
    for f in o.data.polygons:
        c = f.center
        if 360 < c.x < 452 and -66 < c.z < -28.6 and (c.z > -36 or c.x > 371.2):
            f.material_index = i
    return join(o.name, o, rim, w, front, base, floor)


def cut_front(o, tag, top, tube_x, ring_x, hg_x, upper, rod=(), bipod=None):
    """Przód broni (`o`) na części: nakładka, rura gazowa, łoże, pierścień łoża i lufa. `top` — [(x do, z), …] granica góry i dołu,
    `tube_x` — koniec rury przy komorze gazowej, `ring_x` — pierścień łoża, `hg_x` — koniec łoża, `upper` — nakładka (od, do)."""
    def z_at(x):
        return next(z for lim, z in top if x < lim)
    pl = [((0, 0, z), Z) for _, z in top] + [((x, 0, 0), X) for x in (tube_x, ring_x, hg_x, *upper)]
    for (x0, x1, z) in rod:                                      # wycior pod lufą: w grze przyrośnięty, tu zastąpi go osobna bryła
        drop(split(o, 'rod', lambda c: x0 < c.x < x1 and c.z < z and abs(c.y) < 6, planes=[((x0, 0, 0), X), ((x1, 0, 0), X)]))
    out = {}
    if bipod:
        out['bipod'] = split(o, 'bipod' + tag, bipod[0], planes=bipod[1])
        shed(out['bipod'], lambda a, lo, hi: a < 40)
    up = split(o, 'up', lambda c: c.x < tube_x and c.z > z_at(c.x), fill='', planes=pl)
    out['hg_upper'] = split(up, 'hg_upper' + tag, lambda c: upper[0] < c.x < upper[1], fill='')
    # łoże razem ze swoją przednią ścianką: sterczy poza pierścień (promień 13,6 mm wokół lufy)
    out['hg_lower'] = split(o, 'hg_lower' + tag, lambda c: c.z < z_at(c.x) + 1 and (c.x < hg_x or (c.x < hg_x + 1.6 and math.hypot(c.y, c.z + 2) > 13.6)), fill='')
    drop(split(o, 'ring', lambda c: c.x < ring_x and c.z < z_at(c.x) + 1, fill=''))      # pierścień łoża: w modelu poszarpany, zrobi go kod
    for x in (o, up):
        shed(x, lambda a, lo, hi: a < 60)
    out['tube'] = up
    solidify(out['hg_upper'], 2.4, 'wood')
    return out


def pins(name, x, z, r, half, m='bright'):
    return revolve(name, [(-half, r * 0.7), (-half, r), (half, r), (half, r * 0.7)], (x, 0, z), m, seg=22, bev=0.2, axis='Y', close=False)


def ring(name, x0, x1, zc, r, top):
    """Pierścień łoża z uchem pod nakładkę i kołkiem."""
    a = revolve('a', [(x0, 9.6), (x0, r), (x1, r), (x1, 9.6)], (0, 0, zc), 'blued', seg=44, bev=0.6)
    b = prism('b', [(x0 + 0.6, zc + r - 5), (x0 + 0.6, top), (x1 - 0.6, top), (x1 - 0.6, zc + r - 5)], -8.6, 8.6, 'blued', bev=0.8)
    boolean(b, revolve('cut', [(x0 - 2, 9.6), (x1 + 2, 9.6)], (0, 0, zc), 'blued', seg=44, bev=0, close=False))
    c = pins('c', (x0 + x1) / 2, zc + r - 1.4, 2.1, 10.4, 'blued')
    return join(name, a, b, c)


def trough(o, x1, y, z, zc):
    """Łoże jako koryto do `x1`: zdejmuje pokład, który w modelu gry łączył boki pod nakładką (|y| < `y` powyżej `z`), i postrzępione czoło
    przy pierścieniu; ścianki dostają grubość, a czoło — równy krążek z otworem na lufę (oś `zc`)."""
    drop(split(o, 'junk', lambda c: c.x > 533.0 and ((abs(c.y) < y and c.z > z) or c.z > 13.4 or (c.x > x1 - 4.5 and (c.z > 9.2 or math.hypot(c.y, c.z - zc) < 13.4))), fill='',
               planes=[((533.0, 0, 0), X), ((x1 - 4.5, 0, 0), X), ((0, y, 0), Y), ((0, -y, 0), Y), ((0, 0, 9.2), Z), ((0, 0, 13.4), Z)]))
    solidify(o, 1.8, 'wood')
    w = list(o.data.materials).index(MAT['wood'])                # druga strona ścianek za drewnem z `liner` — nie widać jej z żadnej strony
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == w and all(536 < v.co.x < x1 - 6 and v.co.z < 5 for v in f.verts)], context='FACES')
    bm.to_mesh(o.data)
    bm.free()
    shed(o, lambda a, lo, hi: a < 90)
    disc = revolve('disc', [(x1 - 1.6, 9.7), (x1 - 1.6, 14.6), (x1 + 0.6, 14.6), (x1 + 0.6, 9.7)], (0, 0, zc), 'blued', seg=48, bev=0.4)
    boolean(disc, prism('cut', [(x1 - 9, 9.2), (x1 - 9, 30), (x1 + 9, 30), (x1 + 9, 9.2)], -30, 30, 'blued', bev=0))
    return join(o.name, o, disc)


def liner(o, zc, *segs):
    """Drewno w środku łoża z rowkiem na lufę: `segs` — [(x od, x do, pół szerokości, z dołu, z góry, promień rowka), …]."""
    out = []
    for x0, x1, y, zb, zt, rr in segs:
        b = prism('b', [(x0, zb), (x0, zt), (x1, zt), (x1, zb)], -y, y, 'wood', bev=0)
        boolean(b, prism('cut', [(x0 - 3, zc), (x0 - 3, zt + 5), (x1 + 3, zt + 5), (x1 + 3, zc)], -rr, rr, 'wood', bev=0))
        boolean(b, revolve('cut', [(x0 - 3, rr), (x1 + 3, rr)], (0, 0, zc), 'wood', seg=36, bev=0, close=False))
        out.append(b)
    return join(o.name, o, *out)


def copy(o):
    c = o.copy()
    c.data = o.data.copy()
    COL.objects.link(c)
    return c


F = cut_front(front, '', [(647.8, 12.9), (1e5, 13.9)], 698.4, 659.4, 649.3, (539.2, 647.6),
              rod=((649.3, 659.4, -13.6), (659.4, 740.1, -12.4), (749.9, 811.5, -11.2), (811.5, 820.2, -12.4)))
brake = split(front, 'brake', lambda c: c.x > 836.8, fill='bore', planes=[((836.8, 0, 0), X)])
barrel_ext = front
VAR = {}
for vid, tag in (('m83_short', '_short'), ('m83_rpkbar', '_rpk')):
    src = load(os.path.join(ART, "gunpart_%s.glb" % vid), OFF, 'ext_' + vid)['body']
    if tag == '_short':
        v = cut_front(src, tag, [(652.0, 13.6), (1e5, 14.4)], 664.4, 663.2, 652.0, (537.4, 651.2))
    else:
        def leg(c):
            return (594 < c.x < 882 and c.z < (-27 if 683 < c.x < 700 else -21.4 if c.x > 606.6 else -20.4) and not (886 < c.x)) or (859.4 < c.x < 874.6 and c.z < 9)
        v = cut_front(src, tag, [(592.2, 7.7), (1e5, 11.2)], 646.8, 606.8, 592.6, (530.0, 592.0),
                      bipod=(leg, [((859.4, 0, 0), X), ((874.6, 0, 0), X), ((0, 0, -21.4), Z), ((0, 0, -20.4), Z)]))
    v['barrel'] = src
    if tag == '_rpk':
        drop(split(v['tube'], 'junk', lambda c: c.x < 599 and c.z < 12.4, fill=''))
    VAR[tag] = v
# łoże: tył siedzi w korpusie modelu gry, przód w podzespole lufy
stubs = {t: copy(stub) for t in VAR}
hg_lower = weld(join('hg_lower', F['hg_lower'], stub), caps=((0, 535.0),))
REAR = (492, 534.5, 16.0, -21.0, 10.8, 12.9)
trough(hg_lower, 649.3, 16.9, 6.0, -1.0)
liner(hg_lower, -1.0, REAR, (534.5, 648.0, 16.4, -14.5, 9.0, 10.8))
for t, v in VAR.items():
    join('hg_lower' + t, v['hg_lower'], stubs[t])
trough(VAR['_short']['hg_lower'], 652.0, 14.9, 6.0, -0.3)
trough(VAR['_rpk']['hg_lower'], 592.6, 13.4, 4.0, -6.0)
liner(VAR['_short']['hg_lower'], -0.3, REAR, (534.5, 650.5, 13.6, -13.5, 9.6, 10.8))
liner(VAR['_rpk']['hg_lower'], -6.0, REAR, (534.5, 591.0, 12.6, -20.0, 6.6, 10.8))
ring('hg_ring', 649.7, 659.0, -1.0, 12.4, 13.4)
ring('hg_ring_short', 652.6, 662.6, -0.3, 11.8, 14.0)
ring('hg_ring_rpk', 593.2, 606.2, -6.0, 13.6, 9.6)
# kolba AKMS: bez skrawka komory (komora zostaje cała), sama kolba z zawiasem
akms = load(os.path.join(ART, "gunpart_m83_akms.glb"), OFF, 'ext_m83_akms')['body']
drop(split(akms, 'junk', lambda c: c.x > 230.5 and (abs(c.y) < 17.0 or c.z > -7.5 or c.z < -34.5), fill='park',
           planes=[((230.5, 0, 0), X), ((0, 17.0, 0), Y), ((0, -17.0, 0), Y), ((0, 0, -7.5), Z), ((0, 0, -34.5), Z)]))
akms.name = 'stock_akms'
shed(body, lambda a, lo, hi: a < 60)
shed(mag, lambda a, lo, hi: a < 100)
drop(split(mag, 'junk', lambda c: c.z > -43.0, fill='', planes=[((0, 0, -43.0), Z)]))          # poszarpany brzeg pod korpusem; wargi z kodu
drop(split(mag, 'junk', lambda c: c.z > -68 and c.x < 374.7 - 0.27 * (c.z + 46), fill=''))
drop(split(trigger, 'junk', lambda c: c.x > 325 and c.z > -44, fill='', planes=[((325, 0, 0), X)]))
PN = Vector((0.819, 0, -0.575))                                  # stopka magazynka: skośny rant
mag_plate = split(mag, 'mag_plate', lambda c: (c - Vector((481.5, 0, -210.5))).dot(PN) > 0, fill='park', planes=[((481.5, 0, -210.5), PN)])
solidify(cover, 1.1, 'park')
tub(body)
for o in [o for o in bpy.data.objects if o.type == 'MESH']:
    smooth(o)

# --------------------------------------------------------------- wnętrze: suwadło, zamek, sprężyna powrotna
ZP = 24.0                                                        # oś tłoka i sprężyny powrotnej


top = revolve('carrier', [(352, 10.6), (470, 10.6)], (0, 0, ZP), 'park', seg=48, bev=0.6, close=False)
low = prism('low', [(352, 0), (352, 23), (470, 23), (470, -5), (410, -5), (402, 2), (376, 2), (366, -2)], -12.8, 12.8, 'park', bev=1.0)
for o in (top, low):
    boolean(o, revolve('cut', [(340, 7.4), (441, 7.4)], (0, 0, ZP), 'park', seg=32, bev=0, close=False))
boolean(low, revolve('cut', [(392, 8.7), (480, 8.7)], (0, 0, 0), 'park', seg=32, bev=0, close=False))
boolean(low, prism('cut', [(416, -8), (431, -8), (444, 3.5), (444, 5.5), (434, 5.5), (427, 0)], -14, -8, 'park', bev=0))      # krzywka rygli
rail_r = prism('rail', [(356, 5.2), (356, 13.6), (470, 13.6), (470, 5.2)], -16.2, -11.0, 'park', bev=0.7)
rail_l = prism('rail', [(356, 5.2), (356, 13.6), (470, 13.6), (470, 5.2)], 11.0, 15.6, 'park', bev=0.7)
root = prism('root', [(456.5, 4.4), (456.5, 19.0), (469.6, 19.0), (469.6, 4.4)], -17.4, -10.0, 'park', bev=1.0)
rod = revolve('piston', [(462, 9.8), (473, 9.0), (481, 6.6), (494, 5.0), (684, 5.0), (686, 7.3), (688.6, 7.3), (689.4, 6.3), (691.4, 6.3), (692.2, 7.3), (694.6, 7.3),
                         (695.4, 6.3), (697.4, 6.3), (698.2, 7.3), (707, 7.3), (709, 5.8)], (0, 0, ZP), 'steel', seg=40, bev=0.2, close=False)
join('carrier', top, low, rail_r, rail_l, root, rod, handle)
b = revolve('bolt', [(394, 2.4), (394, 5.0), (396, 5.6), (430, 5.6), (432.5, 8.0), (467, 8.0), (469, 10.4), (484, 10.4), (485.2, 9.4), (485.2, 6.4), (482.4, 6.2), (482.4, 1.4),
                      (420, 1.4), (419, 2.4)], (0, 0, 0), 'bright', seg=48, bev=0.3)
boolean(b, prism('cut', [(462, 3.0), (487, 3.0), (487, 9.5), (462, 9.5)], -13, -4.6, 'bright', bev=0))                     # gniazdo pazura
l1 = prism('lug', [(470, -7), (481.5, -7), (481.5, 1.6), (474, 1.6), (470, -1)], -14.4, -7.0, 'bright', bev=0.8)
l2 = prism('lug', [(470, -5), (481.5, -5), (481.5, 5), (473, 5), (470, 2)], 7.0, 14.4, 'bright', bev=0.8)
l3 = prism('lug', [(438, 5), (456, 5), (456, 12.4), (450, 14.4), (442, 12.0)], -4.2, 4.2, 'bright', bev=0.8)
join('bolt', b, l1, l2, l3)
revolve('firing_pin', [(389, 2.4), (389, 3.4), (397, 3.4), (398, 2.4), (418, 2.4), (420, 1.9), (470, 1.9), (476, 1.3), (486, 1.0), (487, 0.4)], (0, 0, 0), 'bright', seg=24,
        bev=0.15, close=False)
prism('extractor', [(464, 3.8), (479, 3.4), (483, 4.4), (486.4, 4.0), (486.8, 6.4), (482.5, 7.0), (474, 8.8), (464, 8.4)], -10.0, -5.4, 'steel', bev=0.4, holes=((474.5, 6.0, 1.1),))
tube('extractor_spring', coil((455, -7.4, 5.6), (466, -7.4, 5.6), 1.7, 6, 1.0, 16), 0.32, 'spring', seg=8)
revolve('extractor_pin', [(-7.6, 0.8), (-7.6, 1.2), (8.4, 1.2), (8.4, 0.8)], (474.5, -7.4, 0), 'bright', seg=18, bev=0.12, axis='Z', close=False)
foot = prism('foot', [(247, -4), (247, 6.5), (253, 14.5), (258, 22), (260, 29.5), (263, 29.5), (263, -4)], -6.0, 6.0, 'park', bev=0.8)
tongue = prism('tongue', [(247, 5), (243.0, 11.4), (250.6, 21.4), (259, 25), (259, 5)], -4.6, 4.6, 'park', bev=0.6)
stem = revolve('stem', [(260, 6.2), (263, 6.2), (263.6, 2.8), (348, 2.8), (349, 2.2)], (0, 0, ZP), 'steel', seg=28, bev=0.2, close=False)
w1 = tube('w1', [Vector((340, 2.0, ZP)), Vector((424, 2.0, ZP))], 0.95, 'spring', seg=10)
w2 = tube('w2', [Vector((340, -2.0, ZP)), Vector((424, -2.0, ZP))], 0.95, 'spring', seg=10)
cap = revolve('cap', [(420, 3.6), (426, 3.6), (427, 2.6)], (0, 0, ZP), 'steel', seg=24, bev=0.2, close=False)
join('recoil_guide', foot, tongue, stem, w1, w2, cap, button)
tube('recoil_spring', coil((264, 0, ZP), (419, 0, ZP), 5.9, 32, 1.5, 20), 0.75, 'spring', seg=10)

# --------------------------------------------------------------- lufa, rura gazowa, wycior
THREAD = [(838.4 + 0.95 * i, 6.95 if i % 2 else 6.3) for i in range(13)]


def barrel(name, ext, x1, zc, muz, plugs=()):
    """Lufa: komora i część schowana w łożu z kodu (do `x1`), dalej bryła z modelu, na końcu gwint pod urządzenie wylotowe."""
    a = revolve('b', [(470, 6.4), (470, 10.2), (472, 11.3), (489, 11.3), (490, 12.6), (522, 12.6), (523, 11.2), (531, 11.2), (533, 9.7), (560, 9.2), (x1, 8.6), (x1, 4.0), (502, 4.0),
                      (500, 5.4)], (0, 0, zc), 'park', seg=56, bev=0.4)
    d = muz - MUZ
    t = revolve('t', [(833 + d, 6.9)] + [(x + d, r) for x, r in THREAD] + [(850.6 + d, 6.2), (850.6 + d, 4.1), (833 + d, 4.1)], (0, 0, 0), 'steel', seg=36, bev=0)
    c = revolve('c', [(471, 3.95), (850 + d, 3.95)], (0, 0, 0), 'bore', seg=28, bev=0, close=False)
    return join(name, ext, a, t, c, *plugs)


def gas_tube(name, ext, x1, zc, end):
    a = revolve('g', [(533, 8.2), (533, 10.2), (x1, 10.2), (x1, 8.2)], (0, 0, zc), 'park', seg=44, bev=0.3)
    e = revolve('e', [(end - 1.2, 9.4), (end - 0.4, 9.4)], (0, 0, zc), 'bore', seg=32, bev=0, close=False)
    return join(name, a, e, ext)


barrel('barrel', barrel_ext, 662, -1.0, MUZ)
barrel('barrel_short', VAR['_short']['barrel'], 666, -0.3, 765.3)
barrel('barrel_rpk', VAR['_rpk']['barrel'], 610, -6.0, 993.2, (revolve('p', [(858, 9.0), (876, 9.0)], (0, 0, -5.0), 'park', seg=40, bev=0, close=False),))
gas_tube('gas_tube', F['tube'], 649, 24.6, 698.4)
gas_tube('gas_tube_short', VAR['_short']['tube'], 653, 24.6, 664.4)
gas_tube('gas_tube_rpk', VAR['_rpk']['tube'], 594, 21.4, 646.8)
cr = revolve('cleaning_rod', [(500, 1.4), (500, 2.3), (511, 2.3), (511.6, 1.6), (514.4, 1.6), (515, 2.3), (821, 2.3), (822.4, 3.3), (834, 3.3), (835, 2.4)], (0, 0, 0), 'steel', seg=20,
             bev=0.15, close=False)
boolean(cr, prism('cut', [(825, -0.8), (831, -0.8), (831, 0.8), (825, 0.8)], -6, 6, 'steel', bev=0))
cr.data.transform(Matrix.Translation((660, 0, -17.1)) @ Matrix.Rotation(-0.0182, 4, 'Y') @ Matrix.Translation((-660, 0, 0)))
dp = revolve('detent', [(829, 1.0), (829.6, 1.8), (839.4, 1.8), (839.8, 1.2)], (0, 0, -8.6), 'bright', seg=18, bev=0.15, close=False)
ds = tube('ds', coil((819, 0, -8.6), (829.4, 0, -8.6), 1.5, 6, 1.0, 16), 0.3, 'spring', seg=8)
join('detent', dp, ds)
revolve('sight_front', [(24, 2.4), (25, 3.3), (35, 3.3), (35.6, 1.5), (49.6, 1.4), (50, 1.0)], (827.5, 0, 0), 'blued', seg=24, bev=0.2, axis='Z', close=False)

# --------------------------------------------------------------- zespół spustowy: osie w miejscach nitów z modelu
TP, HP, AP = (317.5, -29.0), (355.0, -22.5), (370.0, -15.0)
h = prism('hammer', [(350, -26), (355, -29.6), (360.5, -26), (362, -17), (366, -7), (373, -2), (374, 8), (367, 11.4), (358.5, 8.6), (353, -3), (349, -15)], -5.4, 5.4, 'steel', bev=0.9,
          holes=((HP[0], HP[1], 2.6),))
hub = revolve('hub', [(-10.5, 2.6), (-10.5, 5.4), (10.5, 5.4), (10.5, 2.6)], (HP[0], 0, HP[1]), 'steel', seg=28, bev=0.4, axis='Y')
head = prism('head', [(357.6, -1), (373.2, -1.6), (374, 8), (367, 11.4), (358.6, 8.6)], -7.6, 7.6, 'steel', bev=1.0)
join('hammer', h, hub, head)
cl = coil((HP[0], 6.2, HP[1]), (HP[0], 12.4, HP[1]), 7.0, 3.4, 0.4, 20)
cr2 = coil((HP[0], -12.4, HP[1]), (HP[0], -6.2, HP[1]), 7.0, 3.4, 0.4, 20)
tube('hammer_spring', [Vector((322, -11, -21)), Vector((336, -12.2, -19))] + cr2 + [Vector((350, -5, -10)), Vector((349, 0, -7.6)), Vector((350, 5, -10))] + cl +
     [Vector((336, 12.2, -19)), Vector((322, 11, -21))], 0.95, 'spring', seg=8)
tb = prism('trig_body', [(300, -33.6), (300, -28), (311, -24.4), (327, -23.8), (344, -21), (347, -14.6), (351.6, -14.6), (351, -26), (340, -31), (328, -34.6), (324, -39), (313, -39),
                         (309, -35)], -6.4, 6.4, 'steel', bev=0.7, holes=((TP[0], TP[1], 2.4),))
boolean(tb, prism('cut', [(330, -16), (356, -10), (356, -24), (330, -24)], -2.9, 2.9, 'steel', bev=0))                     # widełki zaczepu
join('trigger', tb, trigger)
prism('disconnector', [(303, -22.6), (303, -18.4), (324, -17.6), (337, -13), (344, -6.4), (349, -8.4), (346, -15), (336, -22), (323, -25), (321, -32.4), (314, -32.4), (311, -25)],
      -2.6, 2.6, 'steel', bev=0.5, holes=((TP[0], TP[1], 2.4),))
tube('disconnector_spring', coil((306.5, 0, -28), (306.5, 0, -18.6), 2.2, 5, 1.0, 16), 0.42, 'spring', seg=8)
au = prism('au', [(363, -20), (369, -21.6), (375.6, -18.6), (378.4, -9), (377.6, 5.4), (373.6, 6.4), (372.2, -5), (366, -9.4), (361.6, -13)], -2.8, 2.8, 'steel', bev=0.5,
           holes=((AP[0], AP[1], 2.2),))
asp = tube('as', [Vector((364, 3.6, -26))] + coil((AP[0], 3.6, AP[1]), (AP[0], 9.6, AP[1]), 4.2, 4, 0.4, 18) + [Vector((379, 9.6, -20))], 0.55, 'spring', seg=8)
join('auto_sear', au, asp)
pins('trigger_pin', *TP, 2.3, 16.2)
pins('hammer_pin', *HP, 2.5, 16.2)
pins('sear_pin', *AP, 2.1, 16.2)
tube('pin_wire', [Vector(p) for p in ((311, 13.4, -26), (313, 13.4, -31.6), (320, 13.4, -32.4), (330, 13.4, -27), (345, 13.4, -25), (350, 13.4, -27.4), (358, 13.4, -27.4), (362, 13.4, -21),
                                      (366, 13.4, -18.6), (374, 13.4, -19), (377, 13.4, -14))], 0.8, 'spring', seg=8)
ax = revolve('axle', [(-18.4, 8.0), (-17.4, 8.0), (-17.0, 5.0), (12.6, 5.0), (13.2, 4.2)], (296, 0, -9), 'steel', seg=28, bev=0.3, axis='Y', close=False)
st = prism('stop', [(291, -13), (301, -13), (309, -21), (311, -17.5), (302, -4), (291, -4.4)], 1.0, 6.0, 'steel', bev=0.6)
join('selector', selector, ax, st)

# --------------------------------------------------------------- kolba, chwyt, magazynek, nabój
s = []
for x, z in ((205.0, -1.4), (222.5, 1.4)):
    o = revolve('s', [(z - 25, 0.7), (z - 23, 1.7), (z - 3, 2.1), (z - 2.4, 3.8), (z, 4.2), (z + 0.4, 3.4)], (x, 0, 0), 'bright', seg=24, bev=0.2, axis='Z', close=False)
    boolean(o, prism('cut', [(x - 6, z - 0.9), (x + 6, z - 0.9), (x + 6, z + 2), (x - 6, z + 2)], -0.7, 0.7, 'bright', bev=0))
    s.append(o)
join('stock_screws', *s)
k = revolve('kit', [(22, 9.0), (22, 10.6), (97, 10.6), (97.6, 9.8), (99, 9.8), (99.6, 10.8), (113, 10.8), (114, 9.4)], (0, 0, -46), 'park', seg=40, bev=0.4, close=False)
for i in range(3):
    boolean(k, prism('cut', [(32 + 20 * i, -48.0), (44 + 20 * i, -48.0), (44 + 20 * i, -44.0), (32 + 20 * i, -44.0)], -14, -8, 'park', bev=0))
k.name = 'kit'
g = revolve('grip_screw', [(-84, 3.2), (-84, 5.4), (-80, 5.8), (-79, 2.7), (-14, 2.7), (-13.4, 2.4), (-2, 2.4), (0, 1.6)], (0, 0, 0), 'bright', seg=26, bev=0.25, axis='Z', close=False)
boolean(g, prism('cut', [(-9, -86), (9, -86), (9, -82.4), (-9, -82.4)], -0.8, 0.8, 'bright', bev=0))
g.data.transform(Matrix.Translation((283, 0, -31)) @ Matrix.Rotation(math.atan(0.32), 4, 'Y'))
prism('grip_nut', [(275, -36.4), (291, -36.4), (291, -32.6), (287.4, -32.6), (287.4, -27.6), (278.6, -27.6), (278.6, -32.6), (275, -32.6)], -7.0, 7.0, 'steel', bev=0.7)

lip = prism('lips', [(375.3, -44), (378.0, -11), (384, -5.4), (436, -3.4), (440.6, -11), (445.4, -44)], -12.4, 12.4, 'park', bev=1.2)
col = prism('col', [(374.6, -46), (373.9, -36), (443.6, -36), (446.2, -46)], -13.1, 13.1, 'park', bev=1.0)
boolean(lip, prism('cut', [(383.5, -14), (383.5, 6), (448, 6), (448, -10), (437, -14)], -5.0, 5.0, 'park', bev=0))
boolean(lip, revolve('cut', [(383.5, 7.6), (437.5, 7.6)], (0, 0, -13.6), 'park', seg=28, bev=0, close=False))
r1 = prism('rl', [(374.6, -21), (380, -21), (380, -11.4), (376.4, -11.4)], -5.4, 5.4, 'park', bev=0.6)
r2 = prism('fl', [(439, -21), (444.8, -19), (444.8, -12.6), (440, -11)], -7.0, 7.0, 'park', bev=0.6)
join('mag_tube', mag, lip, col, r1, r2)


def arc(t):
    """Oś magazynka: 0 — wargi, 1 — stopka (punkt i kierunek)."""
    pts = [(409, -14), (412, -46), (422, -84), (440, -126), (466, -164), (496, -188)]
    u = t * (len(pts) - 1)
    i = min(int(u), len(pts) - 2)
    f = u - i
    p = [Vector((pts[max(0, min(len(pts) - 1, i + j))][0], 0, pts[max(0, min(len(pts) - 1, i + j))][1])) for j in (-1, 0, 1, 2)]
    pos = 0.5 * ((2 * p[1]) + (p[2] - p[0]) * f + (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * f * f + (3 * p[1] - p[0] - 3 * p[2] + p[3]) * f ** 3)
    d = 0.5 * ((p[2] - p[0]) + 2 * (2 * p[0] - 5 * p[1] + 4 * p[2] - p[3]) * f + 3 * (3 * p[1] - p[0] - 3 * p[2] + p[3]) * f * f)
    return pos, d.normalized()


zz = []
N = 13
for i in range(N * 2 + 1):                                       # drut gięty w prostokąt wokół łuku magazynka
    c, d = arc(0.12 + 0.82 * i / (2 * N))
    n = Vector((-d.z, 0, d.x))                                   # w poprzek magazynka (przód–tył)
    q = 1 if i % 2 else -1
    zz += [c + n * (21.5 * q) + Vector((0, -7.6 * q, 0)) - d * 2.0, c + n * (23.6 * q) - d * 0.8, c + n * (21.5 * q) + Vector((0, 7.6 * q, 0))]
tube('mag_spring', zz, 0.8, 'spring', seg=8)
f1 = prism('mag_follower', [(384, -22), (384, -14.5), (391, -11.4), (427, -10.0), (435, -13), (436, -20), (429, -22), (418, -19.4), (401, -19.4)], -8.4, 8.4, 'follower', bev=0.8)
f2 = prism('f2', [(392, -13), (394, -8.4), (424, -7.4), (428, -12)], 0.6, 7.0, 'follower', bev=0.8)
f3 = prism('f3', [(385, -20), (391, -20), (393.6, -50), (389, -50)], -6.6, 6.6, 'follower', bev=0.6)
join('mag_follower', f1, f2, f3)
BD = Vector((33, 0, 47)).normalized()
c0 = Vector((498, 0, -187)) - PN * 5.0
q = [c0 + BD * a + PN * b for a, b in ((-25, -1.0), (25, -1.0), (25, 0.8), (6, 0.8), (5, 2.6), (-5, 2.6), (-6, 0.8), (-25, 0.8))]
prism('mag_lock', [(p.x, p.z) for p in q], -8.6, 8.6, 'steel', bev=0.4)
ct = prism('ct', [(361.6, -37), (373.6, -37), (373.0, -45), (371.0, -63.6), (365.6, -63.6), (363.6, -47)], -5.6, 5.6, 'park', bev=0.7, holes=((367.6, -53, 1.6),))
join('mag_catch', ct, catch_tip)
tube('catch_spring', [Vector((361, -4.6, -44))] + coil((367.6, -4.6, -53), (367.6, 4.6, -53), 3.2, 5, 0.5, 18) + [Vector((361, 4.6, -44))], 0.5, 'spring', seg=8)
case = revolve('case', [(0, 3.4), (0, 5.55), (1.3, 5.6), (1.8, 4.7), (3.0, 4.7), (3.8, 5.6), (30.2, 5.0), (33.0, 4.35), (38.6, 4.3), (38.6, 4.0)], (0, 0, 0), 'brass', seg=40, bev=0.12,
               close=False)
bul = revolve('bullet', [(36, 3.9), (38.4, 3.95), (43, 3.9), (48, 3.3), (52.6, 2.1), (55.0, 1.0), (55.6, 0.4)], (0, 0, 0), 'copper', seg=40, bev=0.0, close=False)
cart = join('cartridge', case, bul)
cart.data.transform(Matrix.Translation((385.4, 0, -13.6)))

make_tools(420)

# --------------------------------------------------------------- układ widoku (mm; x wzdłuż lufy, y w górę)
W = {"with": "frame"}
MAGS = ["mag_tube", "mag_spring", "mag_follower", "mag_plate", "mag_lock"]


def V(var, base, *a, **kw):
    """Część wariantu z montażu `var` w miejscu fabrycznej `base`; `piece` — podpis z układu, a nie nazwa z montażu (`dx` i kolba: z montażu)."""
    return P(*a, opt=var, base=base, **({} if "drops" in kw else {"piece": True}), **kw)


LAYOUT = {
    "key": "m83",
    "origin": [276.0, 142.0],
    "bore": [500.0, 850.6], "muzzle": MUZ,                       # komora i korona lufy (nagar, wycior), punkt urządzeń wylotowych
    "lips": [409.0, -10.0],                                      # wargi magazynka: tu nagar gęstnieje
    "tag_scale": 0.86, "tool_scale": 1.5,
    "view": [-34.0, -326.0, 1062.0, 290.0], "field_view": [-40.0, -300.0, 965.0, 246.0], "swap_view": [150.0, -286.0, 1150.0, 276.0],
    # zamek przy sprawdzeniu: suwadło z tym, co w nim siedzi, cofa się o skok; sprężyna ściska się na żerdzi
    "action": {"parts": ["carrier", "bolt", "firing_pin", "extractor", "extractor_spring", "extractor_pin"], "travel": 92.0, "spring": "recoil_spring"},
    "work": [["rod", "barrel"], ["brush", "carrier"], ["brush", "bolt"], ["rag", "gas_tube"], ["rag", "frame"]],
    "oil": ["carrier", "bolt", "hammer"],
    "field_work": [["rod", "barrel"], ["brush", "carrier"], ["rag", "frame"]],
    "field_oil": ["carrier", "recoil_spring"],
    # wymiana lufy z łożem („front”): `out` — rozejście części zestawu względem lufy, old / new — miejsca zestawów, brake — kompensator na boku
    "swap": {"kind": "front", "frame": [-30.0, 0.0], "old": [130.0, -126.0], "new": [130.0, 74.0], "brake": [1030.0, 206.0],
             "out": {"gas_tube": [0.0, 30.0], "hg_upper": [0.0, 56.0], "hg_lower": [0.0, -34.0], "hg_ring": [0.0, -26.0], "cleaning_rod": [60.0, -24.0], "detent": [0.0, 0.0],
                     "bipod": [0.0, -26.0], "sight_front": [0.0, 0.0], "barrel": [0.0, 0.0]}},
    "extra": {
        "m83_rpk40": P((880.0, -196.0), "MAGAZINE", (104, 60), 1, soot=0.6, replaces=MAGS, field=[870.0, -172.0], ftag=[108, 50], move={"cartridge": [1000.0, -76.0]}),
        "m83_drum75": P((880.0, -190.0), "DRUM MAGAZINE", (108, 60), 1, soot=0.6, replaces=MAGS, field=[870.0, -172.0], ftag=[108, 50], move={"cartridge": [1000.0, -76.0]}),
        "m83_pbs1": P((950.0, -24.0), "SUPPRESSOR", (0, -28), 10, soot=1.0, replaces=["brake"],
                      move={"hg_ring": [812.0, -44.0], "sight_front": [1018.0, 90.0], "detent": [1018.0, 40.0]}, **W),
        "m83_hider": P((1018.0, 62.0), "FLASH HIDER", (0, -22), 10, soot=1.0, replaces=["brake"], **W),
    },
    "parts": {
        "cover": P((306.0, 232.0), "RECEIVER COVER", (0, -28), 5, soot=0.6, field=[290.0, 206.0], ftag=[0, -27]),
        "recoil_guide": P((540.0, 228.0), "SPRING GUIDE", (20, -28), 6, soot=0.4, field=[526.0, 204.0], ftag=[0, -26], flabel="RECOIL SPRING"),
        "recoil_spring": P((738.0, 234.0), "RECOIL SPRING", (0, -18), 7, soot=0.5, wear="springs", **{"with": "recoil_guide"}),
        "gas_tube": P((924.0, 230.0), "GAS TUBE", (0, -26), 12, soot=1.0, field=[770.0, 200.0], ftag=[0, -28]),
        "carrier": P((200.0, 156.0), "BOLT CARRIER", (0, -32), 8, soot=1.0, field=[238.0, 112.0], ftag=[0, -32]),
        "bolt": P((456.0, 156.0), "BOLT", (0, -24), 9, soot=1.0, field=[520.0, 112.0], ftag=[0, -24]),
        "firing_pin": P((580.0, 156.0), "FIRING PIN", (0, -16), 20, soot=0.7, **{"with": "bolt"}),
        "extractor": P((672.0, 158.0), "EXTRACTOR", (0, -16), 22, soot=0.7, **{"with": "bolt"}),
        "extractor_spring": P((738.0, 172.0), "EXTRACTOR SPRING", (0, 12), 23, 70, **{"with": "bolt"}),
        "extractor_pin": P((738.0, 146.0), "EXTRACTOR PIN", (0, -20), 21, **{"with": "bolt"}),
        "sight_rear": P((836.0, 156.0), "REAR SIGHT", (0, -20), 26, **W),
        "hg_upper": P((960.0, 156.0), "UPPER HANDGUARD", (0, -28), 13, soot=0.4, **{"with": "gas_tube"}),
        "buttplate": P((-12.0, 14.0), "BUTT PLATE", (22, 66), 17, **W),
        "stock": P((128.0, 0.0), "STOCK", (30, -58), 15, **W),
        "frame": P((408.0, 44.0), "RECEIVER", (-60, 34), 0, soot=0.8, rub=[-40.0, 0.0, 80.0, 14.0], field=[385.0, -30.0], ftag=[112, -50]),
        "barrel": P((736.0, 74.0), "BARREL", (-60, 26), 25, stag=[104, 66], soot=1.0, wear="barrel", **W),
        "brake": P((1018.0, 62.0), "COMPENSATOR", (0, -24), 10, soot=1.0, muzzle=True, **W),
        "cleaning_rod": P((790.0, 18.0), "CLEANING ROD", (0, -18), 4, soot=0.2, field=[742.0, 112.0], ftag=[0, -18]),
        "sight_front": P((1018.0, -30.0), "FRONT SIGHT", (0, -22), 27, 25, **W),
        "detent": P((1018.0, 12.0), "DETENT PIN", (0, -14), 11, 20, **W),
        "hg_lower": P((692.0, -52.0), "LOWER HANDGUARD", (-24, -38), 14, soot=0.4, **W),
        "hg_ring": P((840.0, -44.0), "HANDGUARD BAND", (0, -26), 24, 30, **W),
        "selector": P((330.0, -62.0), "SELECTOR", (0, -28), 28, soot=0.4, **W),
        "hammer": P((430.0, -66.0), "HAMMER", (0, -32), 31, soot=0.6, **W),
        "hammer_spring": P((490.0, -66.0), "HAMMER SPRING", (0, 26), 32, **W),
        "trigger": P((560.0, -66.0), "TRIGGER", (0, -36), 34, **W),
        "disconnector": P((330.0, -136.0), "DISCONNECTOR", (0, -24), 35, **W),
        "disconnector_spring": P((400.0, -140.0), "DISC. SPRING", (0, 16), 36, **W),
        "auto_sear": P((458.0, -138.0), "AUTO SEAR", (0, -28), 38, **W),
        "sear_pin": P((326.0, -208.0), "AUTO SEAR PIN", (0, -14), 37, 70, **W),
        "hammer_pin": P((406.0, -208.0), "HAMMER PIN", (0, -14), 30, 70, **W),
        "trigger_pin": P((486.0, -208.0), "TRIGGER PIN", (0, -14), 33, 70, **W),
        "pin_wire": P((556.0, -144.0), "PIN WIRE", (0, -22), 29, **W),
        "stock_screws": P((226.0, -120.0), "STOCK SCREWS", (0, -26), 16, **W),
        "kit": P((206.0, -190.0), "CLEANING KIT", (0, -24), 18, 12, **W),
        "grip": P((30.0, -190.0), "PISTOL GRIP", (0, -66), 41, **W),
        "grip_screw": P((106.0, -186.0), "GRIP SCREW", (0, -54), 40, **W),
        "grip_nut": P((106.0, -112.0), "GRIP NUT", (0, 14), 42, 30, **W),
        "mag_catch": P((642.0, -156.0), "MAG CATCH", (0, -32), 39, **W),
        "catch_spring": P((642.0, -224.0), "CATCH SPRING", (0, -18), 40, 40, **W),
        "mag_tube": P((836.0, -194.0), "MAGAZINE BODY", (-20, -118), 1, soot=0.6, field=[870.0, -172.0], ftag=[60, 60], flabel="MAGAZINE"),
        "mag_spring": P((946.0, -194.0), "MAGAZINE SPRING", (0, -118), 3, **{"with": "mag_tube"}),
        "mag_follower": P((1012.0, -94.0), "FOLLOWER", (0, -32), 3, **{"with": "mag_tube"}),
        "mag_lock": P((1012.0, -164.0), "LOCK PLATE", (10, -32), 2, **{"with": "mag_tube"}),
        "mag_plate": P((1036.0, -240.0), "FLOOR PLATE", (0, -40), 2, **{"with": "mag_tube"}),
        "cartridge": P((924.0, -72.0), "7.62 × 39", (0, -14), 2, field=[620.0, -180.0], ftag=[0, -14]),
        # --- krótka lufa: bez wycioru i bez ucha wycioru
        "barrel_short": V("m83_short", "barrel", (680.0, 74.0), "SHORT BARREL", (-60, 26), 25, stag=[126, -36], soot=1.0, wear="barrel", dx=-114.7,
                          drops=["cleaning_rod", "detent", "sight_front"], move={"brake": [860.0, 62.0], "m83_hider": [860.0, 62.0], "m83_pbs1": [934.0, 62.0]}, **W),
        "gas_tube_short": V("m83_short", "gas_tube", (924.0, 230.0), "GAS TUBE", (0, -26), 12, soot=1.0, field=[770.0, 200.0], ftag=[0, -28]),
        "hg_upper_short": V("m83_short", "hg_upper", (960.0, 156.0), "UPPER HANDGUARD", (0, -28), 13, soot=0.4, **{"with": "gas_tube_short"}),
        "hg_lower_short": V("m83_short", "hg_lower", (692.0, -52.0), "LOWER HANDGUARD", (-24, -38), 14, soot=0.4, **W),
        "hg_ring_short": V("m83_short", "hg_ring", (840.0, -44.0), "HANDGUARD BAND", (0, -26), 24, 30, **W),
        # --- lufa RPK z dwójnogiem
        "barrel_rpk": V("m83_rpkbar", "barrel", (794.0, 74.0), "RPK BARREL", (-125, 26), 25, stag=[100, 56], soot=1.0, wear="barrel", dx=113.2,
                        drops=["cleaning_rod", "detent", "sight_front"], move={"brake": [1018.0, 14.0], "m83_hider": [1018.0, 14.0], "m83_pbs1": [936.0, -52.0], "cartridge": [570.0, -204.0]}, **W),
        "gas_tube_rpk": V("m83_rpkbar", "gas_tube", (924.0, 230.0), "GAS TUBE", (0, -26), 12, soot=1.0, field=[770.0, 200.0], ftag=[0, -28]),
        "hg_upper_rpk": V("m83_rpkbar", "hg_upper", (960.0, 156.0), "UPPER HANDGUARD", (0, -28), 13, soot=0.4, **{"with": "gas_tube_rpk"}),
        "hg_lower_rpk": V("m83_rpkbar", "hg_lower", (660.0, -52.0), "LOWER HANDGUARD", (0, -38), 14, soot=0.4, **W),
        "hg_ring_rpk": V("m83_rpkbar", "hg_ring", (776.0, -44.0), "HANDGUARD BAND", (0, -26), 24, 30, **W),
        "bipod_rpk": V("m83_rpkbar", "", (820.0, 6.0), "BIPOD", (0, -36), 11, **W),
        "stock_akms": V("m83_akms", "stock", (110.0, -20.0), "FOLDING STOCK", (46, 84), 15, drops=["buttplate", "stock_screws", "kit"], **W),
    },
}
