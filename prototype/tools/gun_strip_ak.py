"""Mechanizm AK dla generatora broni w częściach (gun_strip.py): zespół spustowy, żerdź ze sprężyną powrotną, zaczep magazynka, wkręty i łoże.
Broń na komorze AK (m83, spread12) bierze te same bryły przesunięte o `d` — wymiary są w układzie M-83: oś lufy z = 0, oś spustu (317,5; −29)."""
from gun_strip_lib import *

NO = Vector((0, 0, 0))
TP, HP, AP = (317.5, -29.0), (355.0, -22.5), (370.0, -15.0)      # osie spustu, kurka i samospustu: w miejscach nitów z modelu
ZP = 24.0                                                        # oś tłoka i sprężyny powrotnej


def trough(o, x1, y, z, zc, x0=533.0, end=14.6, edge=13.4):
    """Łoże jako koryto do `x1`: zdejmuje pokład, który w modelu gry łączył boki pod nakładką (|y| < `y` powyżej `z`), i postrzępione czoło
    przy pierścieniu; ścianki dostają grubość, a czoło — równy krążek (promień `end`) z otworem na lufę (oś `zc`). Od `x0` w przód."""
    drop(split(o, 'junk', lambda c: c.x > x0 and ((abs(c.y) < y and c.z > z) or c.z > edge or (c.x > x1 - 4.5 and (c.z > 9.2 or math.hypot(c.y, c.z - zc) < 13.4))), fill='',
               planes=[((x0, 0, 0), (1, 0, 0)), ((x1 - 4.5, 0, 0), (1, 0, 0)), ((0, y, 0), (0, 1, 0)), ((0, -y, 0), (0, 1, 0)), ((0, 0, 9.2), (0, 0, 1)), ((0, 0, edge), (0, 0, 1))]))
    solidify(o, 1.8, 'wood')
    w = list(o.data.materials).index(MAT['wood'])                # druga strona ścianek za drewnem z `liner` — nie widać jej z żadnej strony
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == w and all(x0 + 3 < v.co.x < x1 - 6 and v.co.z < 5 for v in f.verts)], context='FACES')
    bm.to_mesh(o.data)
    bm.free()
    shed(o, lambda a, lo, hi: a < 90)
    disc = revolve('disc', [(x1 - 1.6, 9.7), (x1 - 1.6, end), (x1 + 0.6, end), (x1 + 0.6, 9.7)], (0, 0, zc), 'blued', seg=48, bev=0.4)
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


def recoil(d, button):
    """Żerdź sprężyny powrotnej (stopka, trzpień, prowadnica z drutu) z guzikiem `button` z modelu gry i sama sprężyna."""
    foot = prism('foot', [(247, -4), (247, 6.5), (253, 14.5), (258, 22), (260, 29.5), (263, 29.5), (263, -4)], -6.0, 6.0, 'park', bev=0.8)
    tongue = prism('tongue', [(247, 5), (243.0, 11.4), (250.6, 21.4), (259, 25), (259, 5)], -4.6, 4.6, 'park', bev=0.6)
    stem = revolve('stem', [(260, 6.2), (263, 6.2), (263.6, 2.8), (348, 2.8), (349, 2.2)], (0, 0, ZP), 'steel', seg=28, bev=0.2, close=False)
    w1 = tube('w1', [Vector((340, 2.0, ZP)), Vector((424, 2.0, ZP))], 0.95, 'spring', seg=10)
    w2 = tube('w2', [Vector((340, -2.0, ZP)), Vector((424, -2.0, ZP))], 0.95, 'spring', seg=10)
    cap = revolve('cap', [(420, 3.6), (426, 3.6), (427, 2.6)], (0, 0, ZP), 'steel', seg=24, bev=0.2, close=False)
    g = move(d, join('recoil_guide', foot, tongue, stem, w1, w2, cap))
    s = move(d, tube('recoil_spring', coil((264, 0, ZP), (419, 0, ZP), 5.9, 32, 1.5, 20), 0.75, 'spring', seg=10))
    return join('recoil_guide', g, button), s


def fire_group(d, trigger, auto=True):
    """Kurek, spust z językiem `trigger` z modelu gry, przerywacz, ich sprężyny, osie i drut osi; `auto` — z samospustem (ogień ciągły)."""
    h = prism('hammer', [(350, -26), (355, -29.6), (360.5, -26), (362, -17), (366, -7), (373, -2), (374, 8), (367, 11.4), (358.5, 8.6), (353, -3), (349, -15)], -5.4, 5.4, 'steel', bev=0.9,
              holes=((HP[0], HP[1], 2.6),))
    hub = revolve('hub', [(-10.5, 2.6), (-10.5, 5.4), (10.5, 5.4), (10.5, 2.6)], (HP[0], 0, HP[1]), 'steel', seg=28, bev=0.4, axis='Y')
    head = prism('head', [(357.6, -1), (373.2, -1.6), (374, 8), (367, 11.4), (358.6, 8.6)], -7.6, 7.6, 'steel', bev=1.0)
    out = [join('hammer', h, hub, head)]
    cl = coil((HP[0], 6.2, HP[1]), (HP[0], 12.4, HP[1]), 7.0, 3.4, 0.4, 20)
    cr = coil((HP[0], -12.4, HP[1]), (HP[0], -6.2, HP[1]), 7.0, 3.4, 0.4, 20)
    out.append(tube('hammer_spring', [Vector((322, -11, -21)), Vector((336, -12.2, -19))] + cr + [Vector((350, -5, -10)), Vector((349, 0, -7.6)), Vector((350, 5, -10))] + cl +
                    [Vector((336, 12.2, -19)), Vector((322, 11, -21))], 0.95, 'spring', seg=8))
    tb = prism('trig_body', [(300, -33.6), (300, -28), (311, -24.4), (327, -23.8), (344, -21), (347, -14.6), (351.6, -14.6), (351, -26), (340, -31), (328, -34.6), (324, -39), (313, -39),
                             (309, -35)], -6.4, 6.4, 'steel', bev=0.7, holes=((TP[0], TP[1], 2.4),))
    boolean(tb, prism('cut', [(330, -16), (356, -10), (356, -24), (330, -24)], -2.9, 2.9, 'steel', bev=0))                 # widełki zaczepu
    move(-d, trigger)
    out.append(join('trigger', tb, trigger))
    out.append(prism('disconnector', [(303, -22.6), (303, -18.4), (324, -17.6), (337, -13), (344, -6.4), (349, -8.4), (346, -15), (336, -22), (323, -25), (321, -32.4), (314, -32.4), (311, -25)],
                     -2.6, 2.6, 'steel', bev=0.5, holes=((TP[0], TP[1], 2.4),)))
    out.append(tube('disconnector_spring', coil((306.5, 0, -28), (306.5, 0, -18.6), 2.2, 5, 1.0, 16), 0.42, 'spring', seg=8))
    if auto:
        au = prism('au', [(363, -20), (369, -21.6), (375.6, -18.6), (378.4, -9), (377.6, 5.4), (373.6, 6.4), (372.2, -5), (366, -9.4), (361.6, -13)], -2.8, 2.8, 'steel', bev=0.5,
                   holes=((AP[0], AP[1], 2.2),))
        asp = tube('as', [Vector((364, 3.6, -26))] + coil((AP[0], 3.6, AP[1]), (AP[0], 9.6, AP[1]), 4.2, 4, 0.4, 18) + [Vector((379, 9.6, -20))], 0.55, 'spring', seg=8)
        out.append(join('auto_sear', au, asp))
    out.append(pins('trigger_pin', *TP, 2.3, 16.2))
    out.append(pins('hammer_pin', *HP, 2.5, 16.2))
    if auto:
        out.append(pins('sear_pin', *AP, 2.1, 16.2))
    out.append(tube('pin_wire', [Vector(p) for p in ((311, 13.4, -26), (313, 13.4, -31.6), (320, 13.4, -32.4), (330, 13.4, -27), (345, 13.4, -25), (350, 13.4, -27.4), (358, 13.4, -27.4),
                                                     (362, 13.4, -21), (366, 13.4, -18.6), (374, 13.4, -19), (377, 13.4, -14))], 0.8, 'spring', seg=8))
    move(d, *out)


def furniture(d, ds, kit=True):
    """Wkręty kolby (przesunięte o `ds`), przybornik w kolbie, wkręt i nakrętka chwytu."""
    s = []
    for x, z in ((205.0, -1.4), (222.5, 1.4)):
        o = revolve('s', [(z - 25, 0.7), (z - 23, 1.7), (z - 3, 2.1), (z - 2.4, 3.8), (z, 4.2), (z + 0.4, 3.4)], (x, 0, 0), 'bright', seg=24, bev=0.2, axis='Z', close=False)
        boolean(o, prism('cut', [(x - 6, z - 0.9), (x + 6, z - 0.9), (x + 6, z + 2), (x - 6, z + 2)], -0.7, 0.7, 'bright', bev=0))
        s.append(o)
    move(ds, join('stock_screws', *s))
    if kit:
        k = revolve('kit', [(22, 9.0), (22, 10.6), (97, 10.6), (97.6, 9.8), (99, 9.8), (99.6, 10.8), (113, 10.8), (114, 9.4)], (0, 0, -46), 'park', seg=40, bev=0.4, close=False)
        for i in range(3):
            boolean(k, prism('cut', [(32 + 20 * i, -48.0), (44 + 20 * i, -48.0), (44 + 20 * i, -44.0), (32 + 20 * i, -44.0)], -14, -8, 'park', bev=0))
        k.name = 'kit'
    g = revolve('grip_screw', [(-84, 3.2), (-84, 5.4), (-80, 5.8), (-79, 2.7), (-14, 2.7), (-13.4, 2.4), (-2, 2.4), (0, 1.6)], (0, 0, 0), 'bright', seg=26, bev=0.25, axis='Z', close=False)
    boolean(g, prism('cut', [(-9, -86), (9, -86), (9, -82.4), (-9, -82.4)], -0.8, 0.8, 'bright', bev=0))
    g.data.transform(Matrix.Translation((283, 0, -31)) @ Matrix.Rotation(math.atan(0.32), 4, 'Y'))
    n = prism('grip_nut', [(275, -36.4), (291, -36.4), (291, -32.6), (287.4, -32.6), (287.4, -27.6), (278.6, -27.6), (278.6, -32.6), (275, -32.6)], -7.0, 7.0, 'steel', bev=0.7)
    move(d, g, n)


def mag_catch(d, tip):
    """Zatrzask magazynka z końcówką `tip` z modelu gry i jego sprężyna."""
    ct = prism('ct', [(361.6, -37), (373.6, -37), (373.0, -45), (371.0, -63.6), (365.6, -63.6), (363.6, -47)], -5.6, 5.6, 'park', bev=0.7, holes=((367.6, -53, 1.6),))
    move(d, ct)
    join('mag_catch', ct, tip)
    move(d, tube('catch_spring', [Vector((361, -4.6, -44))] + coil((367.6, -4.6, -53), (367.6, 4.6, -53), 3.2, 5, 0.5, 18) + [Vector((361, 4.6, -44))], 0.5, 'spring', seg=8))
