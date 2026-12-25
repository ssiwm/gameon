"""P-83 Wanad w częściach (gun_strip.py): cięcia modelu `gun_p64.glb`, wnętrze z brył z kodu i układ widoku rozłożonego.

Zamek, szkielet, kurek, spust i przyrządy są z modelu gry, więc złożona broń wygląda jak w rękach; lufę, sprężyny, iglicę, zespół spustowy
i magazynek, których model z Meshy nie ma, budują bryły z kodu. Układ pracy jak GUNS["p64"] w gun_meshy.py."""
from gun_strip_lib import *

OFF = Vector((38, 0, -167))
base = load(os.path.join(ART, "fp", "gun_p64.glb"), OFF)

# --------------------------------------------------------------- bryły zewnętrzne z modelu gry
slide = base['bolt']
slide.name = 'slide'
sf = split(slide, 'sight_front', (170, 188, 0, 9, 18.45, 40), planes=[((0, 0, 18.45), (0, 0, 1))])
sr = split(slide, 'sight_rear', (28, 46, 0, 9, 17.5, 40), planes=[((0, 0, 17.5), (0, 0, 1)), ((46, 0, 0), (1, 0, 0))])
tip = split(slide, 'tip', (188.2, 200, 0, 20, -9, 9), fill='bore', planes=[((188.2, 0, 0), (1, 0, 0))])
bpy.data.objects.remove(tip)
frame = base['body']
frame.name = 'frame'
ham = split(frame, 'hammer', (-5, 21.6, 0, 8, -0.8, 20), planes=[((21.6, 0, 0), (1, 0, 0)), ((0, 0, -0.8), (0, 0, 1)), ((0, 0, -8.9), (0, 0, 1))])
bpy.data.objects.remove(split(frame, 'junk', (-5, 200, 0, 40, -8.9, 40)))       # resztki rdzenia zamka i trzonu kurka nad szyną szkieletu
bpy.data.objects.remove(split(slide, 'junk', (0, 156.9, 0, 40, -40, -8.4), planes=[((156.9, 0, 0), (1, 0, 0)), ((0, 0, -8.4), (0, 0, 1))]))
LV = [((0, 8.2, 0), (0, 1, 0)), ((0, -8.2, 0), (0, 1, 0)), ((75.4, 0, 0), (1, 0, 0)), ((40.4, 0, 0), (1, 0, 0)), ((0, 0, -12.0), (0, 0, 1)), ((0, 0, -23.4), (0, 0, 1))]
stop = split(frame, 'slide_stop', (75.4, 106.0, 8.2, 30, -19.6, -12.0), planes=LV)
safe = split(frame, 'safety', (16.0, 40.4, 8.2, 30, -23.4, -12.0))
trg = base['trigger']
trg.name = 'trigger'
plate = base['mag']
plate.name = 'mag_plate'
for o in (slide, sf, sr, frame, ham, stop, safe, trg, plate):
    bpy.context.view_layer.objects.active = o
    for x in bpy.data.objects:
        x.select_set(x == o)
    bpy.ops.object.shade_auto_smooth(angle=math.radians(42))
    for md in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)
for o in (stop, safe):                                          # lustrzana dźwignia z Meshy po drugiej stronie — zostaje prawa (y < 0)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().y > 0], context='FACES')
    bm.to_mesh(o.data)


# --------------------------------------------------------------- wnętrze
# lufa: komora z występem pod kołek, przewód, korona wylotu
b = revolve('barrel', [(90, 5.2), (90, 7.8), (92.5, 8.9), (117, 8.9), (120, 6.9), (184, 6.7), (184.6, 6.95), (190, 6.95), (191, 6.0), (190.4, 4.7), (150, 4.55)],
            (0, 0, 0), 'steel', seg=56, bev=0.3)
bore = revolve('bore', [(90.5, 5.3), (190.2, 4.72)], (0, 0, 0), 'bore', seg=40, bev=0, close=False)
lug = prism('lug', [(93, -5), (115, -5), (114, -17), (108, -19.5), (100, -19.5), (95, -15)], -6.2, 6.2, 'steel', bev=0.7, holes=((106.5, -13.5, 2.6),))
barrel = join('barrel', b, bore, lug)
# lufa wyborowa (p64_match): grubsza, rowkowana wzdłużnie, polerowana, z koroną wpuszczaną
b = revolve('barrel_match', [(90, 5.2), (90, 7.8), (92.5, 9.0), (117, 9.0), (121, 7.9), (189, 7.9), (191, 6.6), (189.6, 4.7), (150, 4.55)], (0, 0, 0), 'bright', seg=72, bev=0.35)
for i in range(8):
    a = 2 * math.pi * (i + 0.5) / 8
    c = revolve('cut', [(126, 0.2), (129, 1.7), (176, 1.7), (179, 0.2)], (0, 8.3 * math.cos(a), 8.3 * math.sin(a)), 'bright', seg=20, bev=0, close=False)
    boolean(b, c)
bore = revolve('bore2', [(90.5, 5.3), (189.4, 4.72)], (0, 0, 0), 'bore', seg=40, bev=0, close=False)
lug = prism('lug2', [(93, -5), (115, -5), (114, -17), (108, -19.5), (100, -19.5), (95, -15)], -6.2, 6.2, 'bright', bev=0.7, holes=((106.5, -13.5, 2.6),))
match = join('barrel_match', b, bore, lug)
# długa lufa (p64_long): ta sama komora, wylot 19,6 mm dalej (gunpart_p64_long.json muzzle x 0,1706 m), z gwintem przy koronie
b = revolve('barrel_long', [(90, 5.2), (90, 7.8), (92.5, 8.9), (117, 8.9), (120, 6.9), (184, 6.7), (184.6, 6.95), (194, 6.95)] +
            [(194.4 + 0.8 * i, 6.95 if i % 2 else 6.35) for i in range(15)] + [(207.4, 6.95), (208.6, 6.0), (208.0, 4.7), (150, 4.55)],
            (0, 0, 0), 'steel', seg=56, bev=0.0)
bore = revolve('bore3', [(90.5, 5.3), (207.8, 4.72)], (0, 0, 0), 'bore', seg=40, bev=0, close=False)
lug = prism('lug3', [(93, -5), (115, -5), (114, -17), (108, -19.5), (100, -19.5), (95, -15)], -6.2, 6.2, 'steel', bev=0.7, holes=((106.5, -13.5, 2.6),))
join('barrel_long', b, bore, lug)
tube('recoil_spring', coil((118, 0, 0), (186, 0, 0), 8.35, 15.5, 1.2), 0.68, 'spring', seg=10)
revolve('firing_pin', [(24, 1.6), (24, 3.1), (31, 3.1), (31, 2.2), (44, 2.2), (44, 3.1), (49, 3.1), (49, 1.7), (73, 1.7), (76, 0.9), (80.5, 0.8), (81, 0.3)], (0, 0, 3.2), 'bright', seg=28, bev=0.15, close=False)
tube('firing_spring', coil((50, 0, 3.2), (72, 0, 3.2), 2.55, 13, 1.0, 18), 0.32, 'spring', seg=8)
prism('extractor', [(74, 1.6), (99, 1.6), (101.5, 3.0), (101.5, 5.2), (98, 5.2), (97, 4.0), (84, 4.4), (80, 5.4), (74, 5.0)], -10.4, -7.0, 'blued', bev=0.35, holes=((84.5, 3.0, 0.9),))
tube('extractor_spring', coil((75, -5.5, 3), (75, 3, 3), 1.5, 7, 1.0, 16), 0.24, 'spring', seg=8)
# zespół spustowy: cięgno, sprężyna skrętna, osie, zaczep, wyrzutnik
bar = [(98, -22), (92, -18.2), (80, -17.2), (56, -17.0), (46, -14.6), (39, -14.4)]
up = [(98.6, -25.6), (90, -21.6), (80, -20.4), (57, -20.3), (50, -21.5), (45, -20.8), (39, -19.4)]
prism('trigger_bar', bar + list(reversed(up)), -10.6, -9.1, 'steel', bev=0.3, holes=((95.4, -21.6, 1.1),))
sp = coil((0, -3.5, 0), (0, 3.5, 0), 3.4, 4.5, 0.6, 20)
sp = [Vector((13, -3.5, -9))] + sp + [Vector((-12, 3.5, -10))]
o = tube('trigger_spring', [p + Vector((97, 0, -24)) for p in sp], 0.5, 'spring', seg=8)
revolve('trigger_pin', [(-11.5, 1.5), (-11.5, 2.1), (11.0, 2.1), (11.5, 1.5)], (95, 0, -22), 'bright', seg=22, bev=0.15, axis='Y', close=False)
prism('sear', [(30, -9.5), (36, -8.0), (39, -11), (37.5, -20), (33, -24.5), (29.5, -22), (31.5, -15)], -5.0, 5.0, 'steel', bev=0.4, holes=((34.6, -18.5, 1.7),))
revolve('sear_pin', [(-10.4, 1.1), (-10.4, 1.6), (9.8, 1.6), (10.4, 1.1)], (34.6, 0, -18.5), 'bright', seg=20, bev=0.15, axis='Y', close=False)
tube('sear_spring', coil((41, 0, -14), (41, 0, -23), 2.1, 6, 1.0, 16), 0.32, 'spring', seg=8)
prism('ejector', [(40, -9), (64, -9), (67.5, -2.6), (69.5, -2.4), (69.5, -11.5), (62, -12.6), (44, -12.6), (40, -11.5)], -4.6, -2.8, 'steel', bev=0.25, holes=((46, -10.8, 1.1),))
hb = prism('hammer_body', [(17, 4), (21.5, 3), (27, -6), (29.5, -13), (28.5, -17.5), (24, -19.5), (19.5, -17.5), (18.6, -12), (19.5, -5), (15.5, 0)], -3.6, 3.6, 'blued', bev=0.6, holes=((24, -14, 2.5),))
ham = join('hammer', ham, hb)
# kurek: oś, żerdź i sprężyna uderzeniowa
revolve('hammer_pin', [(-11.2, 1.7), (-11.2, 2.4), (10.7, 2.4), (11.2, 1.7)], (24, 0, -14), 'bright', seg=22, bev=0.15, axis='Y', close=False)
rod = revolve('strut_r', [(-88, 1.2), (-87, 1.8), (-36, 1.8), (-34, 3.1), (-31, 3.1), (-30, 1.8), (-25, 1.8)], (24, 0, 0), 'steel', seg=20, bev=0.15, axis='Z', close=False)
eye = prism('strut_e', [(24 + 4.2 * math.cos(t), -21.5 + 4.2 * math.sin(t)) for t in (2 * math.pi * i / 28 for i in range(28))], -1.7, 1.7, 'steel', bev=0.3, holes=((24, -21.5, 1.9),))
join('hammer_strut', rod, eye)
tube('mainspring', coil((24, 0, -36), (24, 0, -86), 4.3, 14, 1.2), 0.62, 'spring', seg=10)
# magazynek: pudełko z otworami kontrolnymi, donośnik, sprężyna; oś pochylona jak chwyt
lean = math.radians(17.5)
ML = 98.0


def lean_xf(o):
    o.data.transform(Matrix.Translation((38.5, 0, -106)) @ Matrix.Rotation(lean, 4, 'Y'))


tb = shell('mag_tube', 9.4, 17.0, 5.0, 0, ML, 0.9, 'park')
for i in range(5):
    c = revolve('cut', [(-20, 2.1), (20, 2.1)], (1.0, 0, 22 + i * 13.0), 'park', seg=24, bev=0, axis='Y', close=False)
    boolean(tb, c)
c = prism('cut', [(-20, ML + 5), (-9, ML + 5), (-9, ML - 5), (-20, ML - 9)], -12, 12, 'park', bev=0)      # wykrój warg
boolean(tb, c)
c = prism('cut', [(5, 60), (9, 60), (9, 68), (5, 68)], -12, -8, 'park', bev=0)
boolean(tb, c)
bpy.context.view_layer.objects.active = tb
for x in bpy.data.objects:
    x.select_set(x == tb)
bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
for md in list(tb.modifiers):
    bpy.ops.object.modifier_apply(modifier=md.name)
lean_xf(tb)
fo = prism('mag_follower', [(-14.8, 78), (13, 78), (15, 80), (15, 88), (9, 91.5), (-9, 89.0), (-14.8, 86.5)], -7.4, 7.4, 'follower', bev=0.8, holes=((0, 82.5, 2.4),))
lean_xf(fo)
zz = []
N = 11
for i in range(N * 2 + 1):                                       # sprężyna z drutu gięta w prostokąt, jak w prawdziwym magazynku
    z = 4 + 72 * i / (2 * N)
    s_ = 1 if i % 2 else -1
    zz += [Vector((-12.5 * s_, -5.5, z - 1.4)), Vector((-13.8 * s_, 0, z - 0.7)), Vector((-12.5 * s_, 5.5, z))] if s_ > 0 else \
          [Vector((-12.5 * s_, 5.5, z - 1.4)), Vector((-13.8 * s_, 0, z - 0.7)), Vector((-12.5 * s_, -5.5, z))]
ms = tube('mag_spring', zz, 0.62, 'spring', seg=8)
lean_xf(ms)
# wkręt okładziny, zatrzask magazynka
sc_ = revolve('sc', [(-15.6, 1.0), (-15.6, 4.6), (-13.6, 4.9), (-13.6, 2.2), (-3, 2.0), (-2.4, 1.2)], (38, 0, -70), 'bright', seg=32, bev=0.2, axis='Y', close=False)
c = prism('cut', [(32, -70.6), (44, -70.6), (44, -69.4), (32, -69.4)], -18, -14.7, 'bright', bev=0)
boolean(sc_, c)
sc_.name = 'grip_screw'
prism('mag_catch', [(8, -103), (15, -104.5), (17, -98), (14.5, -84), (11, -84), (12, -96), (8, -98.5)], -5.5, 5.5, 'blued', bev=0.5, holes=((13, -92, 1.3),))
# nabój 9 × 18
case = revolve('case', [(0, 3.0), (0, 4.9), (1.2, 4.95), (1.6, 4.35), (2.6, 4.35), (3.2, 4.95), (18.1, 4.75), (18.1, 4.45)], (0, 0, 0), 'brass', seg=40, bev=0.12, close=False)
bul = revolve('bullet', [(16, 4.4), (18, 4.6), (20, 4.55), (22.5, 4.1), (24.4, 3.0), (25.2, 1.6), (25.4, 0.4)], (0, 0, 0), 'copper', seg=40, bev=0.0, close=False)
cart = join('cartridge', case, bul)
cart.data.transform(Matrix.Translation((66, 0, -8)) @ Matrix.Rotation(-0.12, 4, 'Y'))

make_tools()

# --------------------------------------------------------------- układ widoku (mm: x wzdłuż lufy, y w górę; środek części po rozłożeniu)
# Pełna rozbiórka: każda część osobno; krótka (field): cztery zespoły, jak przy zwykłym czyszczeniu — lufa P-83 jest wciśnięta i zakołkowana
# w szkielecie, więc bez rusznikarza zostaje w nim.
# at — miejsce, yaw — obrót wokół pionu [°], label — nazwa (EN, tłumaczenie w ui.csv), tag — podpis względem środka części, order — kolejność
# rozbiórki, rub — gdzie krąży szmatka (środek i zasięg względem środka części), with — część, z którą jedzie przy krótkiej rozbiórce;
# field — miejsce przy krótkiej rozbiórce; opt — lufa / część z montażu.
LAYOUT = {
    "key": "p64",
    "origin": [38.0, 167.0],                                     # początek układu broni gry w mm układu pracy: x + 38, y − 167
    "bore": [90.0, 191.0], "muzzle": 191.0,                      # komora i wylot (oś y = 0) — nagar i wycior; punkt urządzeń wylotowych
    "lips": [64.0, -24.0],                                       # wargi magazynka: tu nagar gęstnieje
    # sprawdzenie zamka: te części cofają się o skok, sprężyna ściska się na żerdzi
    "action": {"parts": ["slide", "sight_front", "sight_rear", "firing_pin", "firing_spring", "extractor", "extractor_spring"], "travel": 34.0, "spring": "recoil_spring"},
    # prostokąty kadru [x0, y0, x1, y1] z miejscem na podpisy; u dołu zapas na pasek faz
    "view": [-168.0, -204.0, 386.0, 112.0], "field_view": [-40.0, -196.0, 330.0, 96.0], "swap_view": [-72.0, -190.0, 372.0, 118.0],
    "work": [["rod", "barrel"], ["brush", "slide"], ["rag", "frame"], ["rag", "mag_tube"], ["brush", "recoil_spring"]],
    "oil": ["slide", "barrel", "hammer"],
    "field_work": [["rod", "barrel"], ["brush", "slide"], ["rag", "frame"]],
    "field_oil": ["slide", "recoil_spring"],
    # wymiana lufy: korpus w dół i w lewo, zamek z drobnicą w górę, sprężyna w bok, stara lufa pod nową
    "swap": {"frame": [-56.0, -24.0], "slide": [-56.0, 58.0], "recoil_spring": [318.0, 2.0], "new": [186.0, 2.0], "old": [196.0, -72.0]},
    # części z montażu z własnym modelem w grze (gunpart_<id>.glb): miejsce środka, podpis, kolejność; replaces — bryła, którą zastępują,
    # with — część, z którą jadą, swap — miejsce przy wymianie lufy, away — odjeżdża poza kadr, zanim zacznie się rozbiórka
    # wymiana w pozostałych gniazdach (strip_slot.gd): stopka magazynka zsuwa się w dół, tłumik nakręca się na lufę, kabura-kolba wchodzi na chwyt od tyłu
    "swaps": {
        "feed": {"kind": "draw", "part": "mag_plate", "view": [-160.0, -290.0, 290.0, 34.0], "dir": [0.0, -30.0], "old": [-90.0, -44.0], "new": [104.0, -44.0],
                 "gone": [0.0, -240.0], "come": [360.0, 0.0], "tags": {"mag_plate": [0, -18], "p64_ext": [0, -32]}},
        "muzzle": {"kind": "thread", "part": "brake", "view": [40.0, -140.0, 440.0, 90.0], "dir": [44.0, 0.0], "old": [70.0, -40.0], "new": [70.0, 44.0], "turn": 2.0,
                   "gone": [0.0, -200.0], "come": [280.0, 0.0], "tags": {"p64_supp": [0, -28]}},
        "stock": {"kind": "draw", "part": "stock", "view": [-340.0, -290.0, 240.0, 50.0], "dir": [-56.0, 0.0], "old": [-96.0, 0.0], "new": [-96.0, 0.0],
                  "gone": [-360.0, 0.0], "come": [-360.0, 0.0], "tags": {"p64_stock": [0, 92]}},
    },
    "extra": {
        "p64_ext": P((346.0, -138.0), "MAG EXTENSION", (0, -27), 2, replaces=["mag_plate"], **{"with": "mag_tube"}),
        "p64_supp": P((306.0, 92.0), "SUPPRESSOR", (0, -21), 5, soot=1.0, field=[262.0, 62.0], ftag=[0, -21], swap=[288.0, 64.0]),
        "p64_stock": P((-420.0, -150.0), "HOLSTER STOCK", (0, 0), 0, away=True),
    },
    "parts": {
        "slide": P((104.7, 58.0), "SLIDE", (0, -25), 6, soot=1.0, field=[104.7, 62.0], ftag=[0, -26]),
        "sight_front": P((180.0, 88.0), "FRONT SIGHT", (0, 9), 7, 25, **{"with": "slide"}),
        "sight_rear": P((36.0, 88.0), "REAR SIGHT", (0, 10), 7, 25, **{"with": "slide"}),
        "firing_pin": P((-26.0, 60.0), "FIRING PIN", (0, -9), 11, soot=0.7, **{"with": "slide"}),
        "firing_spring": P((-86.0, 60.0), "FIRING PIN SPRING", (0, -9), 12, **{"with": "slide"}),
        "extractor": P((224.0, 58.0), "EXTRACTOR", (0, -9), 13, soot=0.7, **{"with": "slide"}),
        "extractor_spring": P((286.0, 58.0), "EXTRACTOR SPRING", (0, -9), 14, 80, **{"with": "slide"}),
        "barrel": P((190.0, 7.0), "BARREL", (26, -14), 9, soot=1.0, wear="barrel", **{"with": "frame"}),
        "barrel_match": P((190.0, 7.0), "MATCH BARREL", (26, -14), 9, soot=1.0, wear="barrel", opt="p64_match", base="barrel", **{"with": "frame"}),
        "barrel_long": P((198.0, 7.0), "LONG BARREL", (26, -14), 9, soot=1.0, wear="barrel", opt="p64_long", base="barrel", dx=17.6, **{"with": "frame"}),
        "recoil_spring": P((293.0, 12.3), "RECOIL SPRING", (0, -15), 8, soot=0.6, wear="springs", field=[246.0, 14.0], ftag=[0, -16]),
        "cartridge": P((356.0, 12.3), "9 × 18", (0, -12), 5, field=[306.0, 14.0], ftag=[0, -12]),
        "ejector": P((14.0, 9.0), "EJECTOR", (0, -11), 15, **{"with": "frame"}),
        "sear": P((50.0, 8.0), "SEAR", (0, -13), 17, **{"with": "frame"}),
        "sear_pin": P((74.0, 6.0), "SEAR PIN", (0, 9), 16, 70, **{"with": "frame"}),
        "sear_spring": P((98.0, 8.0), "SEAR SPRING", (0, -13), 18, **{"with": "frame"}),
        "slide_stop": P((-38.0, 9.0), "SLIDE STOP", (0, -11), 16, **{"with": "frame"}),
        "frame": P((79.7, -64.0), "FRAME", (56, -34), 0, soot=0.8, rub=[-38.0, -14.0, 14.0, 22.0], field=[79.7, -70.0], ftag=[58, -34]),
        "hammer": P((-38.0, -30.0), "HAMMER", (0, -20), 20, soot=0.5, **{"with": "frame"}),
        "hammer_pin": P((-72.0, -30.0), "HAMMER PIN", (0, -9), 19, 70, **{"with": "frame"}),
        "safety": P((-112.0, -30.0), "SAFETY", (0, -13), 17, **{"with": "frame"}),
        "hammer_strut": P((-44.0, -104.0), "HAMMER STRUT", (0, -42), 21, **{"with": "frame"}),
        "mainspring": P((-84.0, -104.0), "MAINSPRING", (0, -34), 22, **{"with": "frame"}),
        "mag_catch": P((-124.0, -98.0), "MAG CATCH", (0, -17), 27, **{"with": "frame"}),
        "grip_screw": P((-12.0, -78.0), "GRIP SCREW", (0, -12), 26, 55, **{"with": "frame"}),
        "trigger": P((196.0, -40.0), "TRIGGER", (0, -17), 24, **{"with": "frame"}),
        "trigger_pin": P((229.0, -36.0), "TRIGGER PIN", (0, -9), 23, 70, **{"with": "frame"}),
        "trigger_spring": P((283.0, -36.0), "TRIGGER SPRING", (0, -13), 25, 25, **{"with": "frame"}),
        "trigger_bar": P((345.0, -34.0), "TRIGGER BAR", (0, -12), 25, **{"with": "frame"}),
        "mag_tube": P((222.0, -112.0), "MAGAZINE BODY", (-10, -58), 1, soot=0.6, field=[290.0, -76.0], ftag=[4, 56], flabel="MAGAZINE"),
        "mag_spring": P((284.0, -112.0), "MAGAZINE SPRING", (0, -46), 3, **{"with": "mag_tube"}),
        "mag_follower": P((344.0, -84.0), "FOLLOWER", (0, -15), 4, **{"with": "mag_tube"}),
        "mag_plate": P((346.0, -126.0), "FLOOR PLATE", (0, -12), 2, **{"with": "mag_tube"}),
    },
}
