"""PELLET-8 (pompka na wzór Remingtona 870) w częściach (gun_strip.py): cięcia modelu `gun_srut8.glb`, części z montażu i mechanizm z kodu.

Układ pracy jak GUNS["srut8"] w gun_meshy.py: x = 0 przy stopce kolby, oś lufy z = 0; prawy bok broni (okno, ładownica) to y < 0."""
import numpy as np

from gun_strip_lib import *

OFF = Vector((320, 0, -136))
X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
MUZ = 1100.0                                                     # wylot, przy którym gra stawia błysk
TZ = -37.0                                                       # oś rury magazynka

# --------------------------------------------------------------- bryły zewnętrzne z modelu gry
base = load(os.path.join(ART, "fp", "gun_srut8.glb"), OFF)
body = weld(join('frame', base['body'], base['muzzle'], base['pad'], base['tube']), caps=((0, 1057.0), (2, -15.0), (0, 667.0), (0, 896.0), (0, 24.0)))
saddle, pump = base['saddle'], base['pump']
drop(base['trigger'])                                            # poszarpany skrawek: spust jest z kodu
SEAT = Vector((0.960, 0, 0.280))                                 # skośny tył komory
front = split(body, 'front', lambda c: c.x > 568.6, fill='', planes=[((568.6, 0, 0), X)])
stock = split(body, 'stock', lambda c: (c - Vector((340.8, 0, 0))).dot(SEAT) < 0, fill='wood', inner='', planes=[((340.8, 0, 0), SEAT)])
tang = split(stock, 'tang', lambda c: c.x > 349.5 and c.z < -56.6, fill='', inner='wood', planes=[((349.5, 0, 0), X), ((0, 0, -56.6), Z)])
pad = split(stock, 'pad', lambda c: c.x < 24.0, fill='handle', inner='wood', planes=[((24.0, 0, 0), X)])
swivel = split(stock, 'swivel', lambda c: 90 < c.x < 116 and c.z < -152.6 + 0.33 * (c.x - 100), fill='', inner='wood', planes=[((100, 0, -152.6), (-0.33, 0, 1)), ((90, 0, 0), X), ((116, 0, 0), X)])
sight_rear = split(body, 'sight_rear', lambda c: 404 < c.x < 465 and abs(c.y) < 8.8 and c.z > 16.2, fill='park',
                   planes=[((0, 0, 16.2), Z), ((404, 0, 0), X), ((465, 0, 0), X), ((0, 8.8, 0), Y), ((0, -8.8, 0), Y)])
guard = split(body, 'guard', lambda c: c.z < -55.7 and c.x < 482, fill='', planes=[((0, 0, -55.7), Z), ((482, 0, 0), X)])
weld(join('guard', guard, tang), caps=())
BLADE = [(372.6, -57.6), (392, -57.6), (392, -84.6), (381, -84.6), (376.4, -79), (373.4, -71)]
drop(split(guard, 'j', lambda c: abs(c.y) < (6.6 if c.z < -58.75 else 4.6) and poly(BLADE)(c), fill=''))      # resztki spustu z modelu: spust jest z kodu
shed(body, lambda a, lo, hi: a < 1000 and lo.z > 16, sight_rear)
shed(body, lambda a, lo, hi: a < 1000)                           # resztka podstawy ładownicy na prawym boku


# --------------------------------------------------------------- komora: skorupa z blachy z prawdziwym oknem wyrzutowym
def cut(o, name, hit, planes=()):
    return split(o, name, hit, fill='', planes=planes)


def mirror(o, x0=None):
    """Lustrzane odbicie siatki: w bok (y) albo wzdłuż lufy względem płaszczyzny x = `x0`."""
    for v in o.data.vertices:
        if x0 is None:
            v.co.y = -v.co.y
        else:
            v.co.x = 2 * x0 - v.co.x
    o.data.flip_normals()
    return o


def tidy(o, deg=1.5):
    """Scala płaskie skrawki po cięciach (szwy UV zostają)."""
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(deg), use_dissolve_boundaries=False, verts=bm.verts, edges=bm.edges, delimit={'UV', 'MATERIAL'})
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
    bm.to_mesh(o.data)
    bm.free()
    return o


def rounded(x0, x1, z0, z1, r, n=4):
    """Wierzchołki prostokąta z zaokrąglonymi rogami, w lewo od osi x."""
    out = []
    for cx, cz, a0 in ((x1 - r, z1 - r, 0), (x0 + r, z1 - r, 90), (x0 + r, z0 + r, 180), (x1 - r, z0 + r, 270)):
        out += [(cx + r * math.cos(math.radians(a0 + 90 * i / n)), cz + r * math.sin(math.radians(a0 + 90 * i / n))) for i in range(n + 1)]
    return out


def edges(pts):
    """Płaszczyzny przez boki wieloboku [(x, z), …] — cięcia przed wycięciem okna."""
    return [((x0, 0, z0), (z1 - z0, 0, x0 - x1)) for (x0, z0), (x1, z1) in zip(pts, pts[1:] + pts[:1]) if abs(x1 - x0) + abs(z1 - z0) > 1e-6]


WIN = rounded(477.5, 549.0, -15.0, 10.4, 6.5)                    # okno wyrzutowe
XA, XB, ZA, ZB = 338.0, 566.0, -50.0, 12.0                       # prawy bok do wymiany
INNER = [(-19.6, 3), (-16, 8.5), (-9, 13.2), (0, 15), (9, 13.2), (16, 8.5), (19.6, 3), (19.6, -44), (13.5, -50.5), (-13.5, -50.5), (-19.6, -44)]


def receiver(o):
    """Skorupa komory. Prawy bok modelu pod ładownicą to płaskie łaty: zastępuje go odbicie lewego boku, a fałszywy rowek i napisy lewego boku
    przykrywa czysty kawałek ścianki (x 494–550) powtórzony lustrzanie. Wnętrze modelu (namalowany zamek i podajnik) znika."""
    box = [((XA, 0, 0), X), ((XB, 0, 0), X), ((0, 0, ZA), Z), ((0, 0, ZB), Z)]
    ins = poly(INNER, (1, 2))

    def low(c):                                                  # ku kolbie grzbiet komory się obniża
        return ins(Vector((c.x, c.y, c.z + 8.0 + max(0.0, 400.0 - c.x) * 0.17))) if c.z > -30 else ins(c)
    end = poly([(-21.0, 3.0), (-16.8, 8.8), (-9, 15.6), (0, 17.8), (9, 15.6), (16.8, 8.8), (21.0, 3.0), (21.0, -45.4), (9.6, -56.0), (-9.6, -56.0), (-21.0, -45.4)], (1, 2))
    drop(cut(o, 'j', lambda c: 346 < c.x and (ins(c) if 400 < c.x < 550 else end(c) if c.x > 550 else low(c)), [((550, 0, 0), X)]))
    drop(cut(o, 'j', lambda c: XA < c.x < XB and ZA < c.z < ZB and c.y < -8, box))
    side = copy(o)
    drop(cut(side, 'j', lambda c: not (XA < c.x < XB and ZA < c.z < ZB and c.y > 8)))
    q = [(XA, -43.0), (494.0, -43.0), (494.0, -3.0), (390.0, -3.0), (372.0, -12.0), (XA, -25.0)]
    tile = copy(side)
    drop(cut(tile, 'j', lambda c: not (494 < c.x < 550 and -43 < c.z < -3 and c.y > 15), [((494, 0, 0), X), ((550, 0, 0), X), ((0, 0, -43), Z), ((0, 0, -3), Z)]))
    drop(cut(side, 'j', poly(q), edges(q)))
    more = []
    for i in range(1, 4):                                        # 494 … 438 | 438 … 382 | 382 … 326
        tile = mirror(copy(tile) if i > 1 else tile, 494.0 - 56.0 * (i - 1))
        more.append(tile)
    fill = join('fill', *more)
    drop(cut(fill, 'j', lambda c: not poly(q)(c), edges(q)))
    side = mirror(join('side', side, fill))
    drop(cut(side, 'j', poly(WIN), edges(WIN)))
    o = join('frame', o, side)
    drop(cut(o, 'j', lambda c: 477 < c.x < 547 and abs(c.y) < 13.0 and c.z < -44, [((477, 0, 0), X), ((547, 0, 0), X), ((0, 13.0, 0), Y), ((0, -13.0, 0), Y)]))
    weld(o, dist=0.05)
    shed(o, lambda a, lo, hi: a < 150)
    return o


body = receiver(body)
BACK = Vector((341.0, 0, 0))
drop(cut(body, 'j', lambda c: c.x > 568.0 or (c - BACK).dot(SEAT) < 0, [((568.0, 0, 0), X), (BACK, SEAT)]))      # czoło i tył: ścianki z kodu
solidify(body, 2.0, 'bore')

# --------------------------------------------------------------- przód: osłona lufy, lufa z obejmą, rura magazynka, nakrętka, muszka, hamulec
brake = split(front, 'brake', lambda c: c.x > 1047.8 and c.z > -17, fill='', planes=[((1047.8, 0, 0), X)])
sight_front = split(front, 'sight_front', lambda c: 1006 < c.x < 1043.6 and c.z > 11.6, fill='park', inner='', planes=[((1006, 0, 0), X), ((1043.6, 0, 0), X), ((0, 0, 11.6), Z)])
shield = split(front, 'shield', lambda c: c.x < 957.6 and c.z > -7.4, fill='', planes=[((957.6, 0, 0), X), ((0, 0, -7.4), Z)])


def rad(c, z=0.0):
    return math.hypot(c.y, c.z - z)


cap = split(front, 'cap', lambda c: c.x > 1022.8 and c.z < -15.5 and rad(c, TZ) < 21, fill='', planes=[((1022.8, 0, 0), X), ((0, 0, -15.5), Z)])
post = split(cap, 'post', lambda c: rad(c, TZ) < 9.4 and c.x > 1045, fill='', planes=[((1045.0, 0, 0), X)])
drop(cut(cap, 'j', lambda c: rad(c, TZ) < 14))
join('cap', cap, post)
drop(cut(front, 'j', lambda c: c.x < 957.6 and c.z > -21))
tube_skin = split(front, 'tube_skin', lambda c: 896 < c.x < 1006.4 and c.z < -15.5 and rad(c, TZ) > 14.5, fill='', planes=[((896, 0, 0), X), ((1006.4, 0, 0), X)])
drop(cut(front, 'j', lambda c: c.x < 1006.4 and c.z < -15.5))
drop(cut(front, 'j', lambda c: 1006.4 < c.x and rad(c, TZ) < 14.5))
drop(cut(front, 'j', lambda c: rad(c) < 11.5))
nut = split(pump, 'nut', lambda c: c.x > 887.6, fill='', planes=[((887.6, 0, 0), X)])


HOLES = [602, 621, 638, 655.5, 673, 690, 707, 725, 742, 759, 776.5, 792, 808.5, 825, 841.5, 858, 875.5, 892.5, 910, 928, 947]


def perforate(o, t=1.4):
    """Osłona lufy: wgniecenia modelu wyrównane do obrysu przekroju, a w ich miejscu okrągłe otwory na wylot — cztery rzędy, przez które widać lufę."""
    me = o.data
    me.calc_loop_triangles()
    co = np.array([v.co for v in me.vertices])
    pts = []
    for tr in me.loop_triangles:                                 # próbki co 1,4 mm: same wierzchołki leżą głównie na brzegach wgnieceń
        a, b, c = co[list(tr.vertices)]
        n = int(max(np.linalg.norm(b - a), np.linalg.norm(c - a), np.linalg.norm(c - b)) / 1.4) + 1
        pts += [a + (b - a) * i / n + (c - a) * j / n for i in range(n + 1) for j in range(n + 1 - i)]

    def cell(p):
        an = np.degrees(np.arctan2(p[:, 2], p[:, 1]))
        return (np.clip(((p[:, 0] - 568) / 2).astype(int), 0, 199), np.clip(((np.where(an < -90, an + 360, an) + 30) / 2).astype(int), 0, 120), np.hypot(p[:, 1], p[:, 2]))
    ix, ia, r = cell(np.array(pts))
    raw = np.zeros((200, 121))
    np.maximum.at(raw, (ix, ia), r)
    ix, ia, r = cell(co)
    for i, v in enumerate(me.vertices):                          # obrys: najdalszy punkt w oknie 20 mm x 6 stopni (więcej niż jeden otwór)
        e = raw[max(0, ix[i] - 5):ix[i] + 6, max(0, ia[i] - 1):ia[i] + 2].max()
        if v.co.x > 594 and v.co.z > -4.0 and e - r[i] > 0.12:
            v.co.y, v.co.z = v.co.y * e / r[i], v.co.z * e / r[i]
    weld(o, dist=0.2)
    bm = bmesh.new()
    bm.from_mesh(me)
    for i, x in enumerate(HOLES):
        k = i / (len(HOLES) - 1)
        for a in (8 - 1.5 * k, 58 - 6 * k, 122 + 6 * k, 172 + k):
            if i == 0 and (a < 20 or a > 160):
                continue
            d = Vector((0, math.cos(math.radians(a)), math.sin(math.radians(a))))
            u = Vector((0, -d.z, d.y))
            at = Vector((x, 0, 0)) + d * 17.5

            def polar(p):
                q = p - at
                return Vector((q.x, q.dot(u))).length if q.dot(d) > -6 else 99.0
            fs = [f for f in bm.faces if abs(f.calc_center_median().x - x) < 30 and (polar(f.calc_center_median()) < 9.0 or any(polar(v.co) < 7.0 for v in f.verts))]
            geo = fs + list({e for f in fs for e in f.edges}) + list({v for f in fs for v in f.verts})
            for j in range(12):
                n = math.cos(math.radians(30 * j)) * Vector(X) + math.sin(math.radians(30 * j)) * u
                geo = bmesh.ops.bisect_plane(bm, geom=geo, plane_co=at + n * 4.1, plane_no=n, dist=0.02)['geom']
            fs = [g for g in geo if isinstance(g, bmesh.types.BMFace)]
            bmesh.ops.delete(bm, geom=[f for f in fs if polar(f.calc_center_median()) < 4.05], context='FACES')
    bm.to_mesh(me)
    bm.free()
    tidy(o)
    shed(o, lambda a, lo, hi: a < 60)
    return solidify(o, t, 'park')


drop(cut(shield, 'j', lambda c: rad(c) < 13.2))
shed(shield, lambda a, lo, hi: a < 400)
perforate(shield)

# czółenko: drewno z modelu, zatyczki po cięciach wycięte (wnętrze z kodu)
drop(cut(pump, 'j', lambda c: rad(c) < 19.2 and abs(c.y) < 13 or c.x < 667.1 or c.x > 887.4))
drop(cut(nut, 'j', lambda c: rad(c, TZ) < 14.5))

# --------------------------------------------------------------- ładownica: skóra tulei z modelu, płytka i naboje z kodu
shed(saddle, lambda a, lo, hi: a < 12000)
drop(cut(saddle, 'j', lambda c: c.z > 1.2 or c.z < -37.0, [((0, 0, 1.2), Z), ((0, 0, -37.0), Z)]))
saddle5 = load(os.path.join(ART, "gunpart_s8_carrier.glb"), OFF, 'ext_s8_carrier')['body']      # ładownica na 5 naboi: bez resztek komory
drop(cut(saddle5, 'j', lambda c: c.y > -22.6 or not 368.4 < c.x < 528.0 or c.z > 1.6 or c.z < -35.0, [((0, -22.6, 0), Y), ((368.4, 0, 0), X), ((528.0, 0, 0), X), ((0, 0, 1.6), Z), ((0, 0, -35.0), Z)]))
shed(saddle5, lambda a, lo, hi: a < 60 or hi.x < 372)
pad5 = load(os.path.join(ART, "gunpart_s8_pump.glb"), OFF, 'ext_s8_pump')['body']
tip = load(os.path.join(ART, "gunpart_s8_long.glb"), OFF, 'ext_s8_long')['body']
ext = load(os.path.join(ART, "gunpart_s8_tube.glb"), OFF, 'ext_s8_tube')['body']
drop(cut(ext, 'j', lambda c: c.x < 1022.8 or (rad(c, TZ) < 14 and c.x < 1056.8) or (c.z > -19.0 and rad(c, TZ) > 17.5), [((1022.8, 0, 0), X), ((0, 0, -19.0), Z)]))
drop(cut(brake, 'j', lambda c: c.x < 1060.5 and rad(c) < 12.4, [((1060.5, 0, 0), X)]))
for n, o in (('stock', stock), ('pad', pad), ('swivel', swivel), ('sight_rear', sight_rear), ('sight_front', sight_front), ('shield', shield), ('brake', brake), ('pump', pump), ('pump_nut', nut),
             ('saddle', saddle), ('mag_cap', cap), ('trigger_plate', guard), ('frame', body), ('barrel', front), ('mag_tube_skin', tube_skin), ('saddle_s8', saddle5), ('pad_s8', pad5), ('tip', tip),
             ('mag_ext', ext)):
    o.name = n
    smooth(o)


# --------------------------------------------------------------- wnętrze: komora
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


def block(x0, x1, y0, y1, z0, z1):
    return prism('cut', [(x0, z0), (x0, z1), (x1, z1), (x1, z0)], y0, y1, 'steel', bev=0)


def bore_x(o, r, z, x0, x1, y=0.0, seg=40):
    """Otwór wzdłuż lufy o promieniu `r` w bryle `o`."""
    boolean(o, revolve('cut', [(x0, r), (x1, r)], (0, y, z), 'steel', seg=seg, bev=0, close=False))


face = plate('face', [(-10, -56.9), (-14, -55.2), (-21.6, -46), (-21.6, 4), (-17.5, 9.6), (-9, 16.6), (0, 18.9), (9, 16.6), (17.5, 9.6), (21.6, 4), (21.6, -46), (14, -55.2), (10, -56.9)], 563.5, 568.5, 'steel', bev=0)
bore_x(face, 16.9, 0.0, 550, 580)
bore_x(face, 17.0, TZ, 550, 580)
for y in (-20.2, 16.6):
    boolean(face, block(550, 580, y, y + 3.6, -32, -22.5))        # szczeliny na listwy czółenka
heel = plate('heel', [(-10, -55.0), (-18, -49), (-19.6, -44), (-19.6, -17), (-14, -7), (-7, -2.2), (0, -1.0), (7, -2.2), (14, -7), (19.6, -17), (19.6, -44), (18, -49), (10, -55.0)], 0, 5, 'steel', bev=0)
bore_x(heel, 4.6, -42, -5, 10)
for v in heel.data.vertices:
    v.co.x += 341.2 - 0.29167 * v.co.z
join('frame', body, finish(face), finish(heel))
revolve('stock_bolt', [(268, 2.4), (268, 6.4), (276, 6.4), (276.6, 9.0), (278.6, 9.0), (279, 3.5), (331, 3.5)] + [(332 + 1.1 * i, 3.6 if i % 2 else 3.1) for i in range(17)] + [(351.4, 2.6)], (0, 0, -42), 'bright',
        seg=26, bev=0.15, close=False)
boolean(bpy.data.objects['stock_bolt'], prism('cut', [(260, -0.9 - 42), (270.6, -0.9 - 42), (270.6, 0.9 - 42), (260, 0.9 - 42)], -9, 9, 'bright', bev=0))
prism('ejector', [(478, -7.4), (478, -2.2), (534, -1.2), (539, 2.4), (546.4, 2.4), (546.4, -2.4), (542, -7.4)], 17.6, 19.2, 'park', bev=0.4, holes=((484, -4.8, 1.3), (520, -4.6, 1.3)))
for n, y0 in (('latch_r', -19.6), ('latch_l', 18.0)):
    k = 1 if y0 < 0 else -1
    a = prism('a', [(462, -43.6), (462, -36.4), (476, -34.4), (546, -34.4), (555, -37), (555, -41.4), (520, -41.4), (484, -43.6)], y0, y0 + 1.6, 'park', bev=0.35, holes=((468.6, -40, 1.7),))
    y1 = y0 + (1.4 if k > 0 else -2.0)
    b = prism('b', [(546, -41), (546, -35.4), (555, -37.2), (555, -41)], y1, y1 + 2.2, 'park', bev=0.4)       # ząb, który zatrzymuje nabój
    c = prism('c', [(463, -34.8), (463, -31.6), (474, -31.6), (478, -34.8)], y0, y0 + 1.6, 'park', bev=0.35)
    join(n, a, b, c)

# --------------------------------------------------------------- zamek
bo = plate('bolt', [(-9, -13.4), (-14.2, -10.4), (-14.6, -4), (-14.2, 4), (-11.4, 9.0), (-6, 12.0), (0, 12.8), (6, 12.0), (11.4, 9.0), (14.2, 4), (14.6, -4), (14.2, -10.4), (9, -13.4)], 461, 546, 'bright', bev=0)
boolean(bo, prism('cut', [(455, 4), (455, 16), (497, 16)], -20, 20, 'bright', bev=0))                         # ścięty tył
boolean(bo, block(499.5, 529.5, -8.6, 8.6, 2.0, 16))                                                         # okno bloku ryglowego
boolean(bo, block(478, 521, -9.4, 9.4, -16, -6.4))                                                          # gniazdo suwaka
boolean(bo, block(503, 552, -17, -11.4, -3.2, 3.2))                                                         # rowek pazura
boolean(bo, block(520, 552, 11.0, 17, -7.0, -3.0))                                                          # rowek wyrzutnika
bore_x(bo, 2.9, 0.0, 455, 550, seg=24)
finish(bo, 0.5)
hd = revolve('head', [(545, 3.0), (545, 13.0), (548.0, 13.0), (548.6, 12.4), (548.6, 11.5), (546.8, 11.3), (546.8, 1.4)], (0, 0, 0), 'bright', seg=52, bev=0.2)
boolean(hd, block(540, 552, -17, -11.0, -3.2, 3.2))
join('bolt', bo, hd)
lk = prism('lock_block', [(500, -5.6), (500, 5.0), (507, 11.4), (510.6, 12.6), (526, 12.6), (529, 9.6), (529, -1.6), (522, -5.6)], -8.2, 8.2, 'steel', bev=0)
bore_x(lk, 3.0, 0.0, 490, 540, seg=24)
finish(lk, 0.7)
sl = prism('slide_block', [(479, -30), (479, -16.6), (486, -15.0), (492, -7.6), (507, -7.6), (512, -15.0), (520, -17.4), (520, -25), (514, -30)], -9.0, 9.0, 'steel', bev=0.9)
wing = plate('wing', [(-16.8, -30.6), (-16.8, -22.4), (-12, -18.6), (12, -18.6), (16.8, -22.4), (16.8, -30.6)], 482, 516, 'steel', bev=0.8)
join('slide_block', sl, wing)
revolve('firing_pin', [(455.6, 1.6), (456, 2.7), (474, 2.7), (474.4, 1.9), (532, 1.9), (537, 1.2), (549.4, 1.0), (550, 0.5)], (0, 0, 0), 'bright', seg=24, bev=0.12, close=False)
tube('pin_spring', coil((475, 0, 0), (497, 0, 0), 2.4, 9, 1.0, 16), 0.42, 'spring', seg=7)
xt = prism('x', [(506, -2.6), (506, 2.6), (520, 2.9), (545, 2.9), (550.4, 2.0), (550.4, -2.0), (545, -2.9), (520, -2.9)], -14.8, -12.0, 'steel', bev=0.5)
claw = prism('claw', [(547.4, -2.4), (547.4, 2.4), (550.8, 1.9), (550.8, -1.9)], -13.2, -10.6, 'steel', bev=0.4)
join('extractor', xt, claw)
pl = revolve('p', [(500, 1.5), (505.6, 1.5), (506, 0.9)], (0, -13.0, 0), 'bright', seg=18, bev=0.1, close=False)
ps = tube('s', coil((489, -13.0, 0), (500, -13.0, 0), 1.3, 7, 1.0, 16), 0.3, 'spring', seg=7)
join('extractor_spring', pl, ps)

# --------------------------------------------------------------- lufa, magazynek rurowy, czółenko
BORE, LONG = 9.25, 76.7                                          # LONG — o tyle dalej leży wylot długiej lufy


def tube_x(name, outer, inner, m, z=0.0, seg=60, bev=0.3):
    """Rura: profil zewnętrzny [(x, r), …] i wewnętrzny (oba od tyłu do przodu)."""
    return revolve(name, outer + inner[::-1], (0, 0, z), m, seg=seg, bev=bev)


bb = tube_x('b', [(549.2, 15.6), (550.6, 16.4), (566, 16.4), (567, 16.2), (600, 16.0), (650, 15.5), (700, 14.9), (760, 14.4), (840, 13.8), (900, 13.4), (956, 13.2), (957.4, 13.0), (1047, 13.0), (1047.4, 11.2)],
            [(549.2, 11.4), (551, 10.6), (618, 10.5), (626, BORE), (1047.4, BORE)], 'steel')
boolean(bb, block(551.6, 561.6, -8.8, 8.8, 9, 20))               # gniazdo bloku ryglowego
th = tube_x('t', [(1046.0, 10.6)] + [(1047.0 + 1.1 * i, 11.4 if i % 2 else 10.7) for i in range(12)] + [(1060.2, 10.4)], [(1046.0, BORE), (1060.2, BORE)], 'steel', seg=44, bev=0)
hoop = tube_x('h', [(1006.6, 18.9), (1022.6, 18.9)], [(1006.6, 17.0), (1022.6, 17.0)], 'steel', z=TZ)
lin = revolve('l', [(620, BORE - 0.06), (1059.6, BORE - 0.06)], (0, 0, 0), 'bore', seg=32, bev=0, close=False)
barrel_long = copy(bpy.data.objects['barrel'])
bpy.data.objects['barrel'].name = 'skin'
more = [copy(o) for o in (bb, hoop)]
join('barrel', bpy.data.objects['skin'], bb, th, hoop, lin)
collar = copy(brake)
drop(cut(collar, 'j', lambda c: c.x > 1057.0, [((1057.0, 0, 0), X)]))
end = tube_x('e', [(1046, 12.8), (1174.6, 12.8), (1175.6, 12.0)], [(1046, BORE), (1175.6, BORE)], 'steel')
lin = revolve('l', [(620, BORE - 0.06), (1175.0, BORE - 0.06)], (0, 0, 0), 'bore', seg=32, bev=0, close=False)
join('barrel_long', barrel_long, collar, bpy.data.objects['tip'], *more, end, lin)
for n in ('shield', 'sight_front'):
    copy(bpy.data.objects[n]).name = n + '_long'
join('brake', brake, tube_x('r', [(1047.9, 14.6), (1060.4, 14.6)], [(1047.9, 11.6), (1060.4, 11.6)], 'steel'))

mt = tube_x('m', [(556, 15.8), (557, 16.4), (1006, 16.4), (1007, 16.0)] + [(1008 + 1.2 * i, 16.4 if i % 2 else 15.7) for i in range(12)] + [(1022.4, 15.4)], [(556, 12.9), (1022.4, 12.9)], 'park', z=TZ, bev=0.2)
lin = revolve('l', [(558, 12.84), (1021.6, 12.84)], (0, 0, TZ), 'bore', seg=32, bev=0, close=False)
join('magazine', bpy.data.objects['mag_tube_skin'], mt, lin)
tube('mag_spring', coil((598, 0, TZ), (1012, 0, TZ), 10.6, 33, 1.5, 16), 0.75, 'spring', seg=7)
revolve('mag_follower', [(574, 8.0), (574, 11.4), (575.4, 12.3), (598, 12.3), (598, 11.2), (577, 11.0), (577, 8.0)], (0, 0, TZ), 'follower', seg=44, bev=0.3)
revolve('spring_retainer', [(1012, 6.0), (1012, 12.4), (1021, 12.4), (1021.6, 11.6), (1013.4, 11.4), (1013.4, 6.0)], (0, 0, TZ), 'bright', seg=44, bev=0.2)
ring = tube_x('c', [(1022.9, 17.0), (1043.6, 15.0), (1044.4, 14.6)], [(1022.9, 16.6), (1040, 14.2), (1044.4, 8.8)], 'park', z=TZ, bev=0)
join('mag_cap', bpy.data.objects['mag_cap'], ring)
ring = tube_x('c', [(1022.9, 16.6), (1035.6, 16.6), (1036.4, 19.0), (1056.0, 19.0)], [(1022.9, 15.4), (1056, 13.0)], 'steel', z=TZ, bev=0.3)
join('mag_ext', bpy.data.objects['mag_ext'], ring)

sleeve = tube_x('s', [(664, 17.6), (899, 17.6)], [(664, 16.8), (899, 16.8)], 'steel', z=TZ)
bars = [prism('bar', [(478, -31), (478, -23.4), (662, -23.4), (668, -22), (690, -22), (694, -30), (694, -40), (664, -40), (656, -31)], y, y + 2.0, 'steel', bev=0.4) for y in (-19.4, 17.4)]
for b_ in bars:
    boolean(b_, block(498, 505, -25, 25, -26.0, -20))              # wycięcie na suwak
join('action_bars', sleeve, *bars)
wood = tube_x('w', [(668.2, 26.0), (674, 27.0), (870, 26.0), (887.2, 23.0)], [(668.2, 17.8), (887.2, 17.8)], 'wood', z=TZ)
bore_x(wood, 19.3, 0.0, 600, 950)
join('pump', bpy.data.objects['pump'], wood)
join('pump_nut', bpy.data.objects['pump_nut'], tube_x('n', [(887.8, 19.6), (895.8, 19.6)], [(887.8, 17.7), (895.8, 17.7)], 'steel', z=TZ))

# --------------------------------------------------------------- zespół spustowy
SIDE = [(357.5, -57.2), (357.5, -46), (364, -36), (378, -31.6), (400, -31.6), (408, -38), (424, -40), (446, -38), (462, -38), (476, -48), (476, -57.2)]
HOLES_ = ((367, -37, 2.7), (455, -43.5, 2.7), (392, -40, 1.8), (424, -46, 2.0))
walls = [prism('w', SIDE, y, y + 2.8, 'park', bev=0.7, holes=HOLES_) for y in (-9.6, 6.8)]
floor = prism('f', [(357.5, -58.0), (357.5, -55.2), (476, -55.2), (476, -58.0)], -9.6, 9.6, 'park', bev=0)
boolean(floor, block(369, 392, -3.6, 3.6, -62, -50))
wedge = prism('k', [(350.0, -57.7), (350.4, -56.4), (357.5, -55.2), (361.5, -55.2), (361.5, -69.0), (358.8, -64.4), (355.6, -60.2)], -7.4, 7.4, 'park', bev=0)      # wnętrze ogona płyty
join('trigger_plate', bpy.data.objects['trigger_plate'], *walls, floor, wedge)
hm = prism('hammer', [(417, -50), (423, -52.4), (429.6, -50), (431.6, -44), (441, -14), (450, -5), (455.4, -4.4), (455.4, 4.4), (449, 7.4), (441, 4.6), (432, -6), (422, -34), (412, -39), (411, -43.4)], -5.4, 5.4, 'steel', bev=1.0,
           holes=((424, -46, 2.3),))
hp = revolve('hp', [(-6.6, 1.5), (-6.6, 2.2), (6.6, 2.2), (6.6, 1.5)], (424, 0, -46), 'bright', seg=20, bev=0.15, axis='Y', close=False)
join('hammer', hm, hp)
hs = tube('s', coil((436, 0, -50), (467, 0, -50), 2.9, 9, 1.0, 16), 0.55, 'spring', seg=7)
hp = revolve('p', [(429, 1.0), (430, 2.2), (436, 2.3), (436, 3.3), (437.4, 3.3), (437.6, 1.9), (460, 1.9), (460.6, 1.2)], (0, 0, -50), 'bright', seg=20, bev=0.12, close=False)
join('hammer_spring', hs, hp)
prism('trigger', [(368, -40), (366, -46), (369, -56), (371.6, -65), (376, -75.6), (381, -83.4), (383.6, -83.8), (384.2, -81.6), (381, -74), (378.8, -66), (379, -58), (384, -50), (386, -43), (378, -38.4)], -3.1, 3.1, 'steel', bev=0.9,
      holes=((376, -44.6, 1.9),))
sr = prism('sear', [(387, -45), (386.4, -40.6), (392, -36.6), (398, -37), (410.6, -42.6), (410.6, -46), (399, -44.6), (394, -46)], -3.4, 3.4, 'steel', bev=0.6, holes=((392, -40.6, 1.8),))
prism('sear_spring_seat', [(400, -45), (400, -43.4), (406, -43.4), (406, -45)], -2.0, 2.0, 'steel', bev=0.3)
join('sear', sr, bpy.data.objects['sear_spring_seat'])
tube('sear_spring', coil((402, 0, -54.6), (402, 0, -45.6), 2.2, 6, 1.0, 16), 0.42, 'spring', seg=7)
D1 = [(368, -42), (370, -37.4), (384, -34.4), (404, -34.4), (409, -37.4), (406.4, -40), (400, -38.2), (384, -38.2), (378, -43.4)]
prism('disconnector', D1, 3.6, 5.4, 'steel', bev=0.4, holes=((374, -40.4, 1.5), (395, -36.3, 1.2)))
prism('disconnector_slam', [(368, -42), (370, -37.4), (384, -34.4), (394, -34.4), (394, -38.2), (384, -38.2), (378, -43.4)], 3.6, 5.4, 'bright', bev=0.4, holes=((374, -40.4, 1.5), (388, -36.3, 1.2)))
arms = [prism('a', [(418, -49), (417, -43), (421, -39.6), (428, -39.6), (446, -44.6), (482, -45.4), (482, -49.2), (446, -49.6)], y, y + 1.9, 'steel', bev=0.4, holes=((424, -44.4, 2.1),)) for y in (-11.8, 9.9)]
pan = prism('p', [(476, -49.2), (476, -46.8), (538, -46.0), (546, -47.0), (546, -48.4), (538, -48.4)], -11.8, 11.8, 'steel', bev=0)
boolean(pan, block(502, 560, -4.2, 4.2, -60, -40))
boolean(pan, revolve('cut', [(470, 10.6), (560, 10.6)], (0, 0, -37.6), 'steel', seg=40, bev=0, close=False))
join('shell_lifter', finish(pan, 0.4), *arms)
prism('lifter_dog', [(402, -45), (401, -39), (405, -32.6), (411, -31.4), (420, -33.6), (424.4, -39), (421, -43.4), (412, -42.4), (407, -46)], -13.4, -12.0, 'steel', bev=0.4, holes=((419, -38.6, 1.6),))
dp = revolve('p', [(388, 0.8), (388.4, 1.6), (394, 1.7), (394, 2.5), (395.4, 2.5), (395.6, 1.3), (401, 1.2)], (0, -12.6, -42), 'bright', seg=18, bev=0.1, close=False)
ds = tube('s', coil((373, -12.6, -42), (394, -12.6, -42), 2.0, 9, 1.0, 16), 0.38, 'spring', seg=7)
join('dog_spring', dp, ds)
sf = revolve('safety', [(-11.6, 3.2), (-11, 3.8), (-4.6, 3.8), (-4.2, 2.6), (-1.6, 2.6), (-1.2, 3.8), (3.0, 3.8), (3.4, 3.0), (5.0, 3.0), (5.4, 3.8), (11, 3.8), (11.6, 3.2)], (362.8, 0, -50.6), 'steel', seg=26, bev=0.2, axis='Y',
             close=False)
for n, x, z in (('pin_front', 455, -43.5), ('pin_rear', 367, -37)):
    revolve(n, [(-22.3, 1.8), (-21.9, 2.5), (-14.6, 2.5), (-14.2, 2.0), (-12.8, 2.0), (-12.4, 2.5), (21.9, 2.5), (22.3, 1.8)], (x, 0, z), 'bright', seg=22, bev=0.15, axis='Y', close=False)


# --------------------------------------------------------------- ładownica i naboje 12/70
def shell_12(at):
    """Nabój 12/70: denko w punkcie `at`, łuska w stronę +x."""
    case = revolve('case', [(0.6, 3.6), (0, 3.8), (0, 11.0), (1.7, 11.1), (2.2, 10.35), (16.4, 10.3), (16.8, 9.9)], (0, 0, 0), 'brass', seg=44, bev=0.12, close=False)
    prim = revolve('prim', [(-0.1, 2.6), (0.7, 3.4)], (0, 0, 0), 'copper', seg=24, bev=0, close=False)
    hull = revolve('hull', [(15, 9.6), (16.4, 10.15), (59, 10.05), (62.6, 9.5), (63.6, 8.2), (62.8, 7.0), (60.8, 5.2), (60.2, 2.0)], (0, 0, 0), 'hull', seg=44, bev=0.0, close=False)
    folds = [prism('k', [(60.0, 0.8), (62.2, 6.6), (63.4, 7.4), (60.0, 7.4)], -0.35, 0.35, 'hull', bev=0) for i in range(6)]      # gwiazdka zawinięcia łuski
    for i, k in enumerate(folds):
        k.data.transform(Matrix.Rotation(math.radians(60 * i), 4, 'X'))
    o = join('shell', case, prim, hull, *folds)
    o.data.transform(Matrix.Translation(at))
    return o


def rack(tag, xs, ys, z, plate_, sr_):
    """Ładownica: tuleje z modelu na płytce z kodu; naboje denkiem w górę to osobna część."""
    shells = []
    for x, y in zip(xs, ys):
        q = shell_12((0, 0, 0))
        q.data.transform(Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(90), 4, 'Y'))
        shells.append(q)
    join('spare_shells' + tag, *shells)
    back = prism('b', plate_, -27.6, -22.3, 'paint', bev=0.8)
    sleeves = [revolve('s', [(z - 9.8, sr_ - 0.4), (z - 9.8, 11.4), (z - 47.8, 11.4), (z - 47.8, sr_ - 0.4)], (x, y, 0), 'paint', seg=36, bev=0.3, axis='Z') for x, y in zip(xs, ys)]
    join('saddle' + tag, bpy.data.objects['saddle' + tag], back, *sleeves)


def slab(x0, x1, z0, z1, rl, rr):
    """Obrys płytki: zaokrąglona z tyłu (`rl`) i z przodu (`rr`)."""
    a = rounded(x0, x0 + 2 * rl, z0, z1, rl, 6)
    b = rounded(x1 - 2 * rr - 1, x1, z0, z1, rr, 4)
    return b[:5] + a[7:21] + b[15:]


rack('', (413.0, 443.2, 478.2, 512.2), (-43.2,) * 4, 11.0, slab(377.4, 532.0, -37.4, 1.8, 19.4, 4.0), 14.8)
rack('_s8', (398.6, 426.4, 454.4, 480.8, 507.0), (-45.4, -45.4, -45.3, -44.3, -43.1), 11.5, slab(368.0, 527.6, -36.8, 3.6, 19.0, 4.0), 12.6)
q = shell_12((549.6, 0, 0))
q.name = 'cartridge'
make_tools(620)
bpy.data.objects['tool_rod'].data.transform(Matrix.Diagonal((1, 1.65, 1.65, 1)))       # wycior do lufy 12

# --------------------------------------------------------------- układ widoku (mm; x wzdłuż lufy, y w górę)
W = {"with": "frame"}
G = {"with": "trigger_plate"}
B = {"with": "bolt"}
F = {"with": "barrel"}
C = {"with": "pump"}


def V(var, base, *a, **kw):
    """Część wariantu z montażu `var` w miejscu fabrycznej `base`; `piece` — podpis z układu, a nie nazwa z montażu."""
    return P(*a, opt=var, base=base, **kw)


TONE = 0.62                                                      # przygaszona skóra komory, osłony i lufy: w lampach widoku byłaby biała
LAYOUT = {
    "key": "srut8",
    "origin": [320.0, 136.0],
    "bore": [552.0, 1098.0], "muzzle": MUZ,                      # komora i korona lufy (nagar, wycior)
    "lips": [500.0, -48.0],
    "tag_scale": 0.86, "tool_scale": 1.6,
    "view": [-40.0, -336.0, 1124.0, 318.0], "field_view": [-40.0, -300.0, 1100.0, 300.0], "swap_view": [180.0, -290.0, 1290.0, 335.0],
    # próba zamka: całe czółenko w tył i w przód; nagranie pompki ma oba ruchy
    "action": {"parts": ["bolt", "slide_block", "lock_block", "firing_pin", "pin_spring", "extractor", "extractor_spring", "action_bars", "pump", "pump_nut"], "travel": 75.0, "spring": "",
               "check": [[0.08, "srut8_pump", 2, -6.0], [0.78, "dry_fire", 0, -10.0]]},
    "work": [["rod", "barrel"], ["brush", "bolt"], ["brush", "action_bars"], ["rag", "magazine"], ["rag", "frame"]],
    "oil": ["bolt", "action_bars", "hammer"],
    "field_work": [["rod", "barrel"], ["brush", "bolt"], ["rag", "frame"]],
    "field_oil": ["bolt", "pump"],
    # lufa długiej broni nie ma dokąd zejść w dół: pod nią stoi rura magazynka, więc stara odjeżdża w górę
    "swap": {"kind": "tube", "frame": [-30.0, -60.0], "old": [70.0, 250.0], "new": [70.0, 130.0], "gone": 300.0, "out": {}},
    # wymiana w pozostałych gniazdach (strip_slot.gd): nakrętka rury magazynka (gwint wokół osi rury), siodło z nabojami na boku komory; stopka na wkrętach, rozłącznik w opuszczonym zespole spustu
    "swaps": {
        "feed": {"kind": "thread", "part": "mag_cap", "view": [800.0, -246.0, 1260.0, 70.0], "dir": [56.0, 0.0], "old": [-30.0, -84.0], "new": [118.0, -84.0], "turn": 2.5, "axis": -35.6,
                 "gone": [0.0, -200.0], "come": [300.0, 0.0], "tags": {"mag_cap": [0, -34], "mag_ext": [0, -34]}},
        "stock": {"kind": "rail", "part": "saddle", "view": [170.0, -140.0, 770.0, 210.0], "dir": [0.0, 62.0], "old": [-160.0, 120.0], "new": [160.0, 120.0],
                  "gone": [-460.0, 0.0], "come": [460.0, 0.0], "tags": {"saddle": [0, 50], "saddle_s8": [0, 66]}},
        "action": {"both": [-250.0, -390.0, 800.0, 170.0], "by": {
            "s8_pump": {"kind": "draw", "part": "pad", "view": [-330.0, -370.0, 470.0, 150.0], "dir": [-64.0, 0.0], "old": [-128.0, -112.0], "new": [-90.0, 138.0],
                        "gone": [0.0, -330.0], "come": [-420.0, 0.0], "tags": {"pad": [96, -34], "pad_s8": [-100, -34]}},
            "s8_slam": {"kind": "open", "steps": 2, "part": "disconnector", "view": [300.0, -270.0, 780.0, 10.0], "dir": [0.0, 60.0], "old": [320.0, 52.0], "new": [206.0, 52.0],
                        "gone": [320.0, 0.0], "come": [0.0, -220.0],
                        "out": {"pin_front": [-34.0, -64.0, 0, 60.0], "pin_rear": [-34.0, -64.0, 0, 60.0], "trigger_plate": [0.0, -130.0, 1], "trigger": [0.0, -130.0, 1], "sear": [0.0, -130.0, 1], "sear_spring": [0.0, -130.0, 1], "hammer": [0.0, -130.0, 1], "hammer_spring": [0.0, -130.0, 1], "disconnector": [0.0, -130.0, 1], "disconnector_slam": [0.0, -130.0, 1], "lifter_dog": [0.0, -130.0, 1], "dog_spring": [0.0, -130.0, 1], "shell_lifter": [0.0, -130.0, 1], "safety": [0.0, -130.0, 1]},
                        "tags": {"trigger_plate": [118, -34], "disconnector": [0, -22], "disconnector_slam": [0, -22]}}}},
    },
    "parts": {
        "shield": P((300.0, 284.0), "HEAT SHIELD", (0, -26), 5, soot=0.5, tone=TONE, **F),
        "mag_spring": P((762.0, 284.0), "MAGAZINE SPRING", (0, -24), 9, soot=0.3, wear="springs", field=[560.0, 240.0], ftag=[0, -26]),
        "mag_follower": P((526.0, 284.0), "FOLLOWER", (0, -26), 10, soot=0.4, **{"with": "mag_spring"}),
        "spring_retainer": P((994.0, 284.0), "SPRING RETAINER", (0, 20), 8, 40, **{"with": "mag_spring"}),
        "brake": P((966.0, -204.0), "MUZZLE BRAKE", (0, -28), 6, soot=1.0, **F),
        "sight_front": P((1062.0, -204.0), "FRONT SIGHT", (0, -28), 7, 20, **F),
        "barrel": P((300.0, 199.0), "BARREL", (-60, -16), 4, stag=[-60, -16], soot=1.0, tone=TONE, wear="barrel", field=[535.0, 150.0], ftag=[-60, -16]),
        "magazine": P((830.0, 182.0), "MAGAZINE TUBE", (0, -30), 26, soot=0.6, **W),
        "action_bars": P((270.0, 104.0), "ACTION BARS", (0, -32), 15, soot=0.6, **C),
        "pump": P((630.0, 104.0), "FOREND", (0, -40), 14, soot=0.3, field=[880.0, -185.0], ftag=[0, -44]),
        "pump_nut": P((768.0, 104.0), "FOREND NUT", (0, -36), 25, 35, **C),
        "mag_cap": P((1066.0, 284.0), "MAGAZINE CAP", (-4, -32), 3, soot=0.4, field=[980.0, 236.0], ftag=[0, -34], swap=[1100.0, -170.0]),
        "bolt": P((870.0, 104.0), "BOLT", (0, -28), 16, soot=1.0, field=[180.0, 110.0], ftag=[0, -40]),
        "slide_block": P((970.0, 104.0), "SLIDE BLOCK", (0, -26), 17, soot=0.7, **B),
        "lock_block": P((1062.0, 104.0), "LOCKING BLOCK", (0, -26), 18, soot=0.8, **B),
        "stock": P((165.0, -36.0), "STOCK", (60, -84), 42, tone=0.8, **W),
        "pad": P((-24.0, -62.0), "RECOIL PAD", (24, -92), 40, **W),
        "frame": P((470.0, 6.0), "RECEIVER", (-60, 52), 0, soot=0.8, tone=TONE, field=[440.0, -60.0], ftag=[-160, 76]),
        "sight_rear": P((632.0, 20.0), "REAR SIGHT", (0, -26), 30, **W),
        "firing_pin": P((740.0, 34.0), "FIRING PIN", (0, -16), 19, soot=0.7, **B),
        "pin_spring": P((836.0, 34.0), "FIRING PIN SPRING", (0, 16), 20, 0, **B),
        "extractor": P((918.0, 34.0), "EXTRACTOR", (0, -18), 21, soot=0.7, **B),
        "extractor_spring": P((990.0, 34.0), "EXTRACTOR SPRING", (0, 16), 22, **B),
        "ejector": P((1070.0, 34.0), "EJECTOR", (0, -20), 29, **W),
        "latch_r": P((735.0, -26.0), "RIGHT SHELL LATCH", (0, -22), 27, **W),
        "latch_l": P((885.0, -26.0), "LEFT SHELL LATCH", (0, -22), 28, **W),
        "stock_bolt": P((1030.0, -26.0), "STOCK BOLT", (0, -24), 41, **W),
        "trigger_plate": P((420.0, -112.0), "TRIGGER PLATE", (0, -48), 13, soot=0.4, field=[430.0, -210.0], ftag=[-110, 0]),
        "hammer": P((534.0, -112.0), "HAMMER", (0, -44), 32, soot=0.6, **G),
        "hammer_spring": P((604.0, -98.0), "HAMMER SPRING", (0, 18), 31, **G),
        "trigger": P((664.0, -112.0), "TRIGGER", (0, -36), 33, **G),
        "sear": P((722.0, -112.0), "SEAR", (0, -20), 34, **G),
        "sear_spring": P((772.0, -112.0), "SEAR SPRING", (0, 20), 35, **G),
        "disconnector": P((830.0, -112.0), "DISCONNECTOR", (0, -20), 36, **G),
        "shell_lifter": P((950.0, -112.0), "SHELL LIFTER", (0, -24), 37, soot=0.5, **G),
        "lifter_dog": P((1046.0, -112.0), "LIFTER DOG", (0, 24), 38, **G),
        "dog_spring": P((1092.0, -112.0), "DOG SPRING", (0, -20), 39, **G),
        "swivel": P((100.0, -212.0), "SLING SWIVEL", (0, -34), 43, 20, **W),
        "saddle": P((280.0, -212.0), "SIDE SADDLE", (0, -38), 29, soot=0.3, tone=0.5, **W),
        "spare_shells": P((450.0, -212.0), "SPARE SHELLS", (0, -50), 1, **W),
        "cartridge": P((580.0, -212.0), "12/70", (0, -24), 2, field=[200.0, 220.0], ftag=[0, -24]),
        "safety": P((670.0, -204.0), "SAFETY", (0, -26), 44, 70, **G),
        "pin_front": P((758.0, -204.0), "FRONT PIN", (0, -20), 11, 70, **G),
        "pin_rear": P((856.0, -204.0), "REAR PIN", (0, -20), 12, 70, **G),
        # --- części z montażu
        "mag_ext": V("s8_tube", "mag_cap", (1066.0, 284.0), "TUBE EXTENSION", (-4, -32), 3, soot=0.4, field=[980.0, 236.0], ftag=[0, -34], swap=[1100.0, -170.0]),
        "saddle_s8": V("s8_carrier", "saddle", (280.0, -212.0), "CARRIER", (0, -38), 29, soot=0.3, tone=0.5, **W),
        "spare_shells_s8": V("s8_carrier", "spare_shells", (450.0, -212.0), "SPARE SHELLS", (0, -50), 1, piece=True, **W),
        "pad_s8": V("s8_pump", "pad", (-24.0, -62.0), "RECOIL PAD", (24, -92), 40, piece=True, **W),
        "disconnector_slam": V("s8_slam", "disconnector", (830.0, -112.0), "SLAM-FIRE", (0, -20), 36, **G),
        "barrel_long": V("s8_long", "barrel", (330.0, 199.0), "LONG BARREL", (-60, -16), 4, stag=[-60, -16], soot=1.0, tone=TONE, wear="barrel", dx=LONG, drops=["brake"], field=[555.0, 150.0], ftag=[-60, -16]),
        "shield_long": V("s8_long", "shield", (300.0, 284.0), "HEAT SHIELD", (0, -26), 5, piece=True, soot=0.5, tone=TONE, **{"with": "barrel_long"}),
        "sight_front_long": V("s8_long", "sight_front", (1062.0, -204.0), "FRONT SIGHT", (0, -28), 7, 20, piece=True, **{"with": "barrel_long"}),
    },
}
