"""Radiostacja, słup linii i paprocie do lasu w menu: `prototype/art/world3d/menu/menu_kit.glb` (stawia je `menu_forest.gd`).

    blender -b --factory-startup -P prototype/tools/menu_kit.py -- [--out=PLIK.glb]

Do 1.7.962 budka była prostopadłościanem z betonu z płaskim dachem i świecącą płytką zamiast okna. Bryły i konwencje: `kit_parts.py`; nazwa
materiału to klucz `menu_forest.gd: KIT_KEYS`. Budka stoi środkiem w (0, 0), frontem ku +z, tak samo duża jak stara (5,0 × 4,0 × 2,7 m).
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from kit_parts import C, Part, export, finish_all, rng  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OPT = dict(a[2:].split("=", 1) for a in argv if a.startswith("--") and "=" in a)
OUT = OPT.get("out", os.path.join(ROOT, "prototype", "art", "world3d", "menu", "menu_kit.glb"))

BW, BD, BH, PL = 5.0, 4.0, 2.7, 0.30                # m: budka (szerokość, głębokość, wysokość ścian) i cokół
WIN = (-1.1, 1.75, 1.30, 0.80)                      # okno: x środka, y środka, szerokość, wysokość
DOOR = (1.3, 0.92, 2.06)                            # drzwi: x środka, szerokość, wysokość


# ------------------------------------------------------------------ budka
def hut():
    p = Part("hut")
    zf, t = BD * 0.5, 0.26
    p.box((BW + 0.24, PL + 0.6, BD + 0.24), (0, PL * 0.5 - 0.3, 0), "plinth", bevel=0.02)
    y0, y1 = PL, PL + BH
    # front w kawałkach, żeby okno i drzwi miały ościeża w głąb muru
    wx0, wx1 = WIN[0] - WIN[2] * 0.5, WIN[0] + WIN[2] * 0.5
    wy0, wy1 = WIN[1] - WIN[3] * 0.5, WIN[1] + WIN[3] * 0.5
    dx0, dx1, dy1 = DOOR[0] - DOOR[1] * 0.5, DOOR[0] + DOOR[1] * 0.5, PL + DOOR[2]
    for a, b, c, d in ((-BW * 0.5, wx0, y0, y1), (wx1, dx0, y0, y1), (dx1, BW * 0.5, y0, y1), (wx0, wx1, y0, wy0), (wx0, wx1, wy1, y1), (dx0, dx1, dy1, y1)):
        p.box((b - a, d - c, t), ((a + b) * 0.5, (c + d) * 0.5, zf - t * 0.5), "wall", bevel=0.0)
    p.box((BW, BH, t), (0, (y0 + y1) * 0.5, -zf + t * 0.5), "wall", bevel=0.0)
    for s in (-1, 1):
        p.box((t, BH, BD - 2 * t), (s * (BW * 0.5 - t * 0.5), (y0 + y1) * 0.5, 0), "wall", bevel=0.0)
    p.box((BW - 0.3, 0.02, BD - 0.3), (0, PL + 0.01, 0), "timber", bevel=0.0)
    # naroża z pilastrami i gzyms pod okapem
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.box((0.42, BH, 0.42), (sx * (BW * 0.5 - 0.17), (y0 + y1) * 0.5, sz * (BD * 0.5 - 0.17)), "wall", bevel=0.012, tint=0.94)
    p.box((BW + 0.14, 0.14, BD + 0.14), (0, y1 - 0.07, 0), "plinth", bevel=0.012)
    # nadproża i parapet
    p.box((WIN[2] + 0.30, 0.16, 0.05), (WIN[0], wy1 + 0.08, zf + 0.012), "plinth", bevel=0.006)
    p.box((WIN[2] + 0.22, 0.05, 0.24), (WIN[0], wy0 - 0.02, zf - 0.02), "plinth", rot=(5, 0, 0), bevel=0.006)
    p.box((DOOR[1] + 0.34, 0.18, 0.05), (DOOR[0], dy1 + 0.09, zf + 0.012), "plinth", bevel=0.006)
    # okno: rama, krzyż, szyba, krata
    zw = zf - 0.13
    for s in (-1, 1):
        p.box((0.06, WIN[3], 0.07), (WIN[0] + s * (WIN[2] * 0.5 - 0.03), WIN[1], zw), "white", bevel=0.006)
        p.box((WIN[2] - 0.12, 0.06, 0.07), (WIN[0], WIN[1] + s * (WIN[3] * 0.5 - 0.03), zw), "white", bevel=0.006)
    p.box((0.05, WIN[3] - 0.12, 0.06), (WIN[0], WIN[1], zw), "white", bevel=0.005)
    p.box((WIN[2] - 0.12, 0.035, 0.05), (WIN[0], WIN[1] + 0.12, zw), "white", bevel=0.004)
    p.box((WIN[2] - 0.10, WIN[3] - 0.10, 0.006), (WIN[0], WIN[1], zw - 0.012), "glass", bevel=0.0)
    for k in range(7):
        p.cyl(0.008, WIN[3] + 0.06, (WIN[0] - 0.54 + 0.18 * k, WIN[1], zf + 0.035), "steel", "y", seg=8)
    for y in (wy0 + 0.10, wy1 - 0.10):
        p.box((WIN[2] + 0.10, 0.028, 0.008), (WIN[0], y, zf + 0.044), "steel", bevel=0.001)
    # wnętrze widoczne przez szybę: firanka, sylwetka radia i lampka na stole
    p.box((WIN[2] + 0.4, 0.05, 0.6), (WIN[0], wy0 - 0.10, zf - 0.72), "timber", bevel=0.004)
    p.box((0.42, 0.26, 0.26), (WIN[0] + 0.25, wy0 + 0.06, zf - 0.70), "rubber", bevel=0.01)
    p.box((0.16, 0.34, 0.20), (WIN[0] - 0.33, wy0 + 0.10, zf - 0.74), "rubber", bevel=0.01)
    # drzwi stalowe z ościeżnicą
    zd = zf - 0.16
    for s in (-1, 1):
        p.box((0.06, DOOR[2], 0.12), (DOOR[0] + s * (DOOR[1] * 0.5 - 0.03), PL + DOOR[2] * 0.5, zd), "steel", bevel=0.004)
    p.box((DOOR[1], 0.06, 0.12), (DOOR[0], dy1 - 0.03, zd), "steel", bevel=0.004)
    p.box((DOOR[1] - 0.13, DOOR[2] - 0.08, 0.045), (DOOR[0], PL + DOOR[2] * 0.5 - 0.02, zd - 0.01), "green", bevel=0.005)
    for y in (0.35, 1.02, 1.70):
        p.box((DOOR[1] - 0.22, 0.05, 0.016), (DOOR[0], PL + y, zd + 0.020), "green", bevel=0.004)
    for y in (0.30, 1.75):
        p.cyl(0.016, 0.13, (DOOR[0] - DOOR[1] * 0.5 + 0.075, PL + y, zd + 0.03), "steel", "y", seg=10)
    p.tube([(DOOR[0] + 0.30, PL + 1.05, zd + 0.02), (DOOR[0] + 0.30, PL + 1.05, zd + 0.075), (DOOR[0] + 0.17, PL + 1.05, zd + 0.075)], 0.010, "steel", 8)
    # lampa nad drzwiami: oprawa kanałowa na wysięgniku, klosz w koszu z drutu
    lx, ly, lz = DOOR[0], 2.74, zf + 0.30
    p.tube([(lx, ly + 0.02, zf - 0.01), (lx, ly + 0.10, zf + 0.12), (lx, ly + 0.10, lz), (lx, ly + 0.04, lz)], 0.011, "steel", 8)
    p.cyl(0.050, 0.02, (lx, ly + 0.02, zf + 0.01), "steel", "z", seg=16)
    p.cyl(0.150, 0.05, (lx, ly + 0.02, lz), "green", "y", r2=0.035, seg=24)
    p.cyl(0.040, 0.10, (lx, ly - 0.05, lz), "bulb", "y", r2=0.030, seg=14)
    # stopnie i poręcz
    for k, (h, dd) in enumerate(((0.28, 0.42), (0.14, 0.74))):
        p.box((1.30, h + 0.2, dd), (DOOR[0], h * 0.5 - 0.1, zf + 0.10 + dd * 0.5), "plinth", bevel=0.014)
    xr = DOOR[0] + 0.60
    p.tube([(xr, 0.10, zf + 0.76), (xr, 1.02, zf + 0.76), (xr, 1.24, zf + 0.20), (xr, 1.24, zf + 0.02)], 0.019, "steel", 10)
    p.tube([(xr, 0.62, zf + 0.76), (xr, 0.82, zf + 0.12)], 0.013, "steel", 8)
    # licznik i kabel po ścianie
    p.box((0.34, 0.46, 0.16), (0.28, 1.72, zf + 0.08), "green", bevel=0.008)
    p.tube([(0.28, 1.95, zf + 0.06), (0.28, y1 - 0.18, zf + 0.06), (0.16, y1 - 0.12, zf + 0.10), (0.05, y1 + 0.30, zf + 0.16)], 0.014, "rubber", 8)
    # wentylator w bocznej ścianie, komin z daszkiem
    p.box((0.06, 0.44, 0.44), (BW * 0.5 + 0.02, 2.30, -0.6), "steel", bevel=0.006)
    for k in range(5):
        p.box((0.05, 0.05, 0.38), (BW * 0.5 + 0.06, 2.14 + 0.08 * k, -0.6), "steel", rot=(0, 0, 32), bevel=0.002)
    roof(p, y1)


def roof(p, y1):
    """Jednospadowy dach z blachy falistej na krokwiach: okap nad drzwiami, rynna, pas przybity papą, komin i nadbudówka."""
    w, d = BW + 0.76, BD + 1.05
    slope = math.radians(6.0)
    zc = 0.18
    top = y1 + 0.34
    def y_at(z):
        return top - (z - zc) * math.tan(slope)
    for k in range(7):                                                                         # krokwie wystają pod okapem
        x = -w * 0.5 + 0.18 + k * (w - 0.36) / 6
        p.box((0.09, 0.14, d - 0.06), (x, top - 0.115, zc), "timber", rot=(math.degrees(slope), 0, 0), bevel=0.006)
    for z in (zc - d * 0.5 + 0.10, zc - d * 0.17, zc + d * 0.17, zc + d * 0.5 - 0.10):
        p.box((w - 0.04, 0.035, 0.09), (0, y_at(z) - 0.028, z), "timber", rot=(math.degrees(slope), 0, 0), bevel=0.004)
    p.box((BW - 0.04, 0.30, 0.10), (0, y1 + 0.13, BD * 0.5 - 0.20), "timber", bevel=0.006)          # deskowanie szczytu pod blachą
    p.box((BW - 0.04, 0.62, 0.10), (0, y1 + 0.28, -BD * 0.5 + 0.20), "timber", bevel=0.006)
    b = bmesh.new()                                                                          # blacha falista w czterech arkuszach
    n = int(w / 0.0125)
    pitch, amp = 0.105, 0.016
    rows = []
    for z, lift in ((zc - d * 0.5, 0.0), (zc, 0.0), (zc + d * 0.5, 0.0)):
        rows.append([b.verts.new((-w * 0.5 + w * i / n, y_at(z) + amp * math.cos(2 * math.pi * (w * i / n) / pitch) + 0.004 * int(4 * i / n) % 0.008 + lift, z)) for i in range(n + 1)])
    for r0, r1 in zip(rows, rows[1:]):
        for i in range(n):
            b.faces.new((r0[i], r1[i], r1[i + 1], r0[i + 1]))
    ex = bmesh.ops.extrude_face_region(b, geom=b.faces[:])
    for v in [g for g in ex["geom"] if isinstance(g, bmesh.types.BMVert)]:
        v.co.y -= 0.006
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    p._take(b, "sheet", Matrix.Identity(4), 2, 0.0, 1.0, True, flat=1)
    zg = zc + d * 0.5 + 0.055                                                                 # rynna z rurą spustową
    prof = [(-0.055, 0.0), (-0.050, -0.040), (-0.020, -0.062), (0.020, -0.062), (0.050, -0.040), (0.055, 0.0), (0.050, 0.0), (0.045, -0.036), (0.018, -0.055), (-0.018, -0.055), (-0.045, -0.036), (-0.050, 0.0)]
    p.prism([(a, c) for a, c in prof], w, (0, y_at(zg) - 0.005, zg), "steel", "x")
    p.tube([(-w * 0.5 + 0.12, y_at(zg) - 0.05, zg), (-w * 0.5 + 0.12, y_at(zg) - 0.18, zg), (-BW * 0.5 + 0.02, y1 - 0.30, BD * 0.5 + 0.07), (-BW * 0.5 + 0.02, 0.40, BD * 0.5 + 0.07), (-BW * 0.5 - 0.10, 0.26, BD * 0.5 + 0.20)], 0.036, "steel", 12)
    # komin: rura z obejmą i daszkiem
    cx, cz = -1.55, -0.75
    p.cyl(0.085, 1.10, (cx, top + 0.52, cz), "steel", "y", seg=20)
    p.cyl(0.19, 0.03, (cx, y_at(cz) + 0.03, cz), "steel", "y", r2=0.12, seg=20)
    p.cyl(0.17, 0.10, (cx, top + 1.16, cz), "steel", "y", r2=0.02, seg=20)
    for a in range(3):
        an = 2 * math.pi * a / 3
        p.box((0.012, 0.14, 0.012), (cx + 0.08 * math.cos(an), top + 1.08, cz + 0.08 * math.sin(an)), "steel", bevel=0.0)
    # maszcik antenowy na dachu: rura, poprzeczki, odciąg
    ax, az = 1.80, -1.20
    p.cyl(0.028, 3.7, (ax, top + 1.75, az), "steel", "y", seg=12)
    for y, ln in ((3.35, 1.4), (2.75, 1.1), (2.15, 0.9)):
        p.cyl(0.011, ln, (ax, top + y, az), "steel", "x", seg=8)
        p.cyl(0.011, ln * 0.6, (ax, top + y - 0.12, az), "steel", "z", seg=8)
    for a in (0.4, 2.5, 4.6):
        p.tube([(ax, top + 2.5, az), (ax + 1.1 * math.cos(a), y_at(az + 1.1 * math.sin(a)) + 0.02, az + 1.1 * math.sin(a))], 0.004, "steel", 5)
    for x, z in ((-0.25, 1.35), (0.75, -0.4), (-2.2, 0.6)):                                         # kamienie i opona trzymają blachę
        p.box((0.24, 0.12, 0.18), (x, y_at(z) + 0.075, z), "plinth", rot=(6, rng.uniform(0, 90), 0), bevel=0.03)


# ------------------------------------------------------------------ słup linii napowietrznej z poprzeczką i izolatorami (przewody dorabia gra)
def pole():
    p = Part("pole")
    h = 7.2
    b = bmesh.new()
    rings = []
    seg = 14
    for i in range(9):
        y = -0.6 + (h + 0.6) * i / 8
        r = 0.135 - 0.045 * i / 8
        ox, oz = 0.03 * math.sin(i * 1.3), 0.025 * math.cos(i * 0.9)
        rings.append([b.verts.new((ox + r * math.cos(2 * math.pi * k / seg) * (1 + 0.03 * math.sin(k * 2.1)), y, oz + r * math.sin(2 * math.pi * k / seg))) for k in range(seg)])
    for u, w in zip(rings, rings[1:]):
        for k in range(seg):
            b.faces.new((u[k], u[(k + 1) % seg], w[(k + 1) % seg], w[k]))
    b.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    p._take(b, "timber", Matrix.Identity(4), 1, 0.0, 0.85, True)
    p.box((1.90, 0.12, 0.10), (0, h - 0.45, 0.13), "timber", bevel=0.008)
    for s in (-1, 1):
        p.box((0.05, 0.010, 0.86), (s * 0.36, h - 0.76, 0.10), "steel", rot=(0, 90, 0), bevel=0.001)
        p.tube([(s * 0.70, h - 0.50, 0.19), (s * 0.05, h - 1.10, 0.14)], 0.012, "steel", 6)
    p.bolt((0, h - 0.45, 0.18), "z", 0.018)
    for x in (-0.82, -0.30, 0.82):
        p.cyl(0.011, 0.16, (x, h - 0.33, 0.13), "steel", "y", seg=8)
        for y, r in ((0.0, 0.036), (0.045, 0.050), (0.085, 0.030)):
            p.cyl(r, 0.040, (x, h - 0.27 + y, 0.13), "ceramic", "y", r2=r * 0.72, seg=14)
    p.box((0.16, 0.24, 0.012), (0, 1.75, 0.128), "white", bevel=0.002)                              # tabliczka z numerem
    for k in range(3):
        p.cyl(0.142 - 0.004 * k, 0.018, (0.02, 0.9 + 0.5 * k, 0.02), "steel", "y", seg=16)


# ------------------------------------------------------------------ paproć: rozeta liści z tekstury `mk_fern` (lewy liść zielony, prawy zaschnięty)
def fern(name, fronds, size, dry):
    p = Part(name)
    idx = p.slot("fern")
    seg = 7
    a0 = rng.uniform(0, 6.28)
    for k in range(fronds):
        yaw = a0 + 2 * math.pi * k / fronds + rng.uniform(-0.22, 0.22)
        inner = k % 3 == 0
        ln = size * rng.uniform(0.82, 1.08) * (0.85 if inner else 1.0)
        up0 = math.radians(rng.uniform(70, 80) if inner else rng.uniform(52, 66))                  # start stromo, potem łuk ku ziemi
        fall = math.radians(rng.uniform(70, 95) if inner else rng.uniform(82, 112))
        half = ln * 0.235
        brown = rng.random() < dry
        roll = rng.uniform(-0.25, 0.25)
        d, side = Vector((math.cos(yaw), 0, math.sin(yaw))), Vector((-math.sin(yaw), 0, math.cos(yaw)))
        pos = d * 0.03
        rows = []
        for i in range(seg + 1):
            t = i / seg
            an = up0 - fall * t ** 1.35
            if i:
                pos = pos + (d * math.cos(an) + Vector((0, 1, 0)) * math.sin(an)) * (ln / seg)
            nrm = Vector((0, 1, 0)) * math.cos(an) - d * math.sin(an)
            s2 = (side * math.cos(roll * t) + nrm * math.sin(roll * t)).normalized()
            sag = nrm * (-0.13 * half * math.sin(math.pi * min(t + 0.1, 1.0)))                       # boki liścia opadają: przekrój jak daszek
            rows.append((pos - s2 * half + sag, pos, pos + s2 * half + sag, t))
        vs = [[p.bm.verts.new(C @ q) for q in r[:3]] for r in rows]
        g = rng.uniform(0.80, 1.05)
        for i in range(seg):
            for j in range(2):
                f = p.bm.faces.new((vs[i][j], vs[i][j + 1], vs[i + 1][j + 1], vs[i + 1][j]))
                f.material_index = idx
                f.smooth = True
                uv = [(j, i), (j + 1, i), (j + 1, i + 1), (j, i + 1)]
                for lp, (cu, cv) in zip(f.loops, uv):
                    lp[p.uv].uv = ((0.5 if brown else 0.0) + cu * 0.25, rows[cv][3])
                    c = g * (0.62 + 0.38 * rows[cv][3])                                           # nasady w cieniu rozety
                    lp[p.col] = (c, c, c, 1.0)


bpy.ops.wm.read_factory_settings(use_empty=True)
hut()
pole()
fern("fern_a", 13, 0.95, 0.12)
fern("fern_b", 10, 0.75, 0.25)
fern("fern_c", 15, 1.10, 0.45)
fern("fern_d", 7, 0.50, 0.75)
print("[kit] razem", finish_all(), "trójkątów")
for ob in bpy.context.scene.objects:
    print("[kit]", ob.name, sum(len(q.vertices) - 2 for q in ob.data.polygons), "×".join(f"{v:.2f}" for v in ob.dimensions))
os.makedirs(os.path.dirname(OUT), exist_ok=True)
export(OUT)
