"""Wyposażenie strzelnicy FPP z brył: `prototype/art/world3d/range/range_kit.glb` (węzły po nazwie części; stawia je `range_dress.gd`).

Uruchomienie (z korzenia repo):
    blender -b --factory-startup -P prototype/tools/range_kit.py -- [--out=PLIK.glb] [--preview=PLIK.png]

Do 1.7.961 strzelnica była z gładkich prostopadłościanów. Tu każda deska, kątownik i śruba to osobna bryła z fazką; krawędź jest jaśniejsza
(barwa wierzchołka: przetarta farba, starte drewno), a UV leżą w metrach wzdłuż najdłuższego boku, więc słoje idą po długości deski.
Tekstur w pliku nie ma: nazwa materiału to klucz `range_dress.gd` (`MATS`).

Układ jak w Godocie: x w prawo, y w górę, +z ku strzelcowi (na eksporcie Blender sam zamienia osie). Wymiary, które widzi symulacja
(wysokość blachy, promień, ława, przegrody, arkusz), czytane są z `range_sim.gd`; pilnuje ich `range_test.gd`.
"""
import math
import os
import random
import re
import sys

import bmesh
import bpy
import mathutils
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OPT = dict(a[2:].split("=", 1) for a in argv if a.startswith("--") and "=" in a)
OUT = OPT.get("out", os.path.join(ROOT, "prototype", "art", "world3d", "range", "range_kit.glb"))

SIM = {}
with open(os.path.join(ROOT, "prototype", "scripts", "range3d", "range_sim.gd"), encoding="utf-8") as f:
    for line in f:
        m = re.match(r"^const (\w+)\s*:=\s*([^#]+?)\s*(##.*)?$", line.rstrip())
        if m:
            try:
                SIM[m.group(1)] = eval(m.group(2), {"__builtins__": {}}, {"Vector2": lambda *a: a, "Vector3": lambda *a: a, **SIM})
            except Exception:
                pass
LANE_W, LANE_H = SIM["LANE_W"], SIM["LANE_H"]
BENCH_H, BENCH_Z = SIM["BENCH_H"], SIM["BENCH_Z"]
PLATE_R, PLATE_Y = SIM["PLATE_R"], SIM["PLATE_Y"]
HINGE = PLATE_Y - PLATE_R - 0.03                    # m: oś zawiasu blachy nad podłogą (`range_view._build_plates`)
PAPER, PAPER_SIZE = SIM["PAPER"], SIM["PAPER_SIZE"]
DIV_Z, DIV_Y = SIM["DIVIDER_Z"], SIM["DIVIDER_Y"]

BASE, EDGE = 0.72, 1.0                              # barwa wierzchołka: lico i starta krawędź (`range_dress.gd` mnoży albedo przez 1 / BASE)
rng = random.Random(1987)
MATS = {}
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))      # układ Godota → Blendera


def mat(name):
    if name not in MATS:
        MATS[name] = bpy.data.materials.new(name)
    return MATS[name]


class Part:
    """Jedna część zestawu: bryły zbierane do wspólnej siatki."""

    all = []

    def __init__(self, name):
        self.name, self.bm, self.slots = name, bmesh.new(), []
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.col = self.bm.loops.layers.float_color.new("Color")
        Part.all.append(self)

    def slot(self, name):
        if name not in self.slots:
            self.slots.append(name)
        return self.slots.index(name)

    def _take(self, src, m, xf, long_axis, bevel, tint, smooth, segs=1, flat=None):
        """Przenosi bryłę `src` (układ własny, środek w 0) z fazką, UV w metrach i barwą."""
        src.normal_update()
        old = set()
        if bevel > 0.0:
            es = [e for e in src.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.6]
            old = set(src.faces)
            res = bmesh.ops.bevel(src, geom=es, offset=bevel, offset_type="OFFSET", segments=segs, profile=0.5, affect="EDGES", clamp_overlap=True)
            worn = set(res["faces"])
        else:
            worn = set()
        src.normal_update()
        ofs = Vector((rng.uniform(0.0, 5.0), rng.uniform(0.0, 5.0)))
        t = tint * rng.uniform(0.90, 1.08)
        idx = self.slot(m)
        ul = Vector((0, 0, 0))
        ul[long_axis] = 1.0
        vm = {v: self.bm.verts.new(C @ (xf @ v.co)) for v in src.verts}
        for f0 in src.faces:
            n = f0.normal
            k = max(range(3), key=lambda i: abs(n[i])) if flat is None else flat       # `flat`: jeden rzut UV na całą bryłę
            if k == long_axis:                       # czoło: słoje w poprzek nie mają kierunku
                a, b = [i for i in range(3) if i != k]
            else:
                b = long_axis
                a = 3 - k - b
            try:
                nf = self.bm.faces.new([vm[v] for v in f0.verts])
            except ValueError:
                continue
            nf.material_index = idx
            nf.smooth = smooth
            g = EDGE if f0 in worn else BASE * t
            for lp, l0 in zip(nf.loops, f0.loops):
                p = l0.vert.co
                lp[self.uv].uv = Vector((p[a], p[b])) + ofs
                lp[self.col] = (g, g, g, 1.0)
        src.free()

    def box(self, size, pos, m, rot=(0, 0, 0), bevel=0.003, tint=1.0, segs=1):
        """Prostopadłościan `size` ze środkiem w `pos`; `rot` w stopniach (x, y, z)."""
        b = bmesh.new()
        bmesh.ops.create_cube(b, size=1.0)
        for v in b.verts:
            v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
        self._take(b, m, self.xf(pos, rot), max(range(3), key=lambda i: size[i]), min(bevel, 0.35 * min(size)), tint, False, segs)

    def cyl(self, r, h, pos, m, axis="y", r2=None, seg=20, bevel=0.0, tint=1.0, rot=(0, 0, 0)):
        """Walec o promieniu r (r2 u góry) i wysokości h wzdłuż osi."""
        b = bmesh.new()
        bmesh.ops.create_cone(b, cap_ends=True, segments=seg, radius1=r, radius2=r if r2 is None else r2, depth=h)
        turn = {"x": Matrix.Rotation(math.pi / 2, 4, "Y"), "y": Matrix.Rotation(-math.pi / 2, 4, "X"), "z": Matrix.Identity(4)}[axis]
        bmesh.ops.transform(b, matrix=turn, verts=b.verts)
        self._take(b, m, self.xf(pos, rot), "xyz".index(axis), bevel, tint, True)

    def prism(self, pts, length, pos, m, axis="x", rot=(0, 0, 0), bevel=0.0, tint=1.0):
        """Profil `pts` (w płaszczyźnie prostopadłej do osi: x → (z, y), y → (x, z), z → (x, y)) wyciągnięty na `length`."""
        b = bmesh.new()
        def at(p, s):
            return Vector((s, p[1], p[0])) if axis == "x" else (Vector((p[0], s, p[1])) if axis == "y" else Vector((p[0], p[1], s)))
        lo = [b.verts.new(at(p, -0.5 * length)) for p in pts]
        hi = [b.verts.new(at(p, 0.5 * length)) for p in pts]
        b.faces.new(lo)
        b.faces.new(hi[::-1])
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            b.faces.new((lo[i], hi[i], hi[j], lo[j]))
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        self._take(b, m, self.xf(pos, rot), "xyz".index(axis), bevel, tint, False)

    def tube(self, pts, r, m, seg=8, tint=1.0):
        """Rura albo pręt wzdłuż łamanej `pts`."""
        pts = [Vector(p) for p in pts]
        b = bmesh.new()
        rings, up = [], Vector((0.13, 0.97, 0.21)).normalized()
        for i, p in enumerate(pts):
            d0 = (p - pts[i - 1]).normalized() if i else (pts[1] - p).normalized()
            d1 = (pts[i + 1] - p).normalized() if i + 1 < len(pts) else d0
            d = (d0 + d1).normalized()
            s = d.cross(up).normalized()
            t = s.cross(d).normalized()
            k = 1.0 / max(d.dot(d0), 0.5)
            rings.append([b.verts.new(p + (s * math.cos(a) + t * math.sin(a)) * r * k) for a in (2 * math.pi * j / seg for j in range(seg))])
        for u, w in zip(rings, rings[1:]):
            for j in range(seg):
                b.faces.new((u[j], u[(j + 1) % seg], w[(j + 1) % seg], w[j]))
        b.faces.new(rings[0][::-1])
        b.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(b, faces=b.faces)
        span = [max(p[i] for p in pts) - min(p[i] for p in pts) for i in range(3)]
        self._take(b, m, Matrix.Identity(4), span.index(max(span)), 0.0, tint, True)

    def bolt(self, pos, axis="z", r=0.009, m="steel"):
        """Łeb śruby na podkładce."""
        off = Vector((axis == "x", axis == "y", axis == "z"))
        self.cyl(r * 1.55, 0.003, Vector(pos) + off * 0.0015, m, axis, seg=14, tint=0.9)
        self.cyl(r, r * 0.9, Vector(pos) + off * (0.003 + r * 0.45), m, axis, seg=6, bevel=0.0012, tint=1.1)

    def bag(self, size, pos, rot=(0, 0, 0), sag=0.25, m="sack"):
        """Worek z piaskiem: poduszka z zebranymi końcami i spłaszczonym spodem."""
        b = bmesh.new()
        bmesh.ops.create_uvsphere(b, u_segments=28, v_segments=16, radius=1.0)
        bmesh.ops.transform(b, matrix=Matrix.Rotation(math.pi / 2, 4, "Y"), verts=b.verts)
        ph = [rng.uniform(0, 6.28) for _ in range(6)]
        for v in b.verts:
            x, y, z = v.co
            q = lambda c, e: math.copysign(abs(c) ** e, c)
            end = abs(x) ** 6
            x2, y2, z2 = q(x, 0.8), q(y, 0.62), q(z, 0.62)
            lump = 1.0 + 0.05 * math.sin(3.1 * x + 2.3 * z + ph[0]) + 0.035 * math.sin(6.7 * z + 5.1 * x + ph[1]) + 0.03 * math.sin(9.0 * x + ph[2])
            y2 *= (1.0 - 0.55 * end) * lump * (1.0 - sag * (0.0 if y > 0 else 0.35))
            z2 *= (1.0 - 0.12 * end) * lump
            v.co = Vector((x2 * size[0] * 0.5, max(y2, -0.82) * size[1] * 0.5, z2 * size[2] * 0.5))
        self._take(b, m, self.xf(pos, rot), 0, 0.0, 1.0, True)
        for s in (-1.0, 1.0):                       # zaszyte ucho
            self.box((0.045, 0.012, size[2] * 0.72), Vector(pos) + self.xf((0, 0, 0), rot) @ Vector((s * size[0] * 0.51, 0.0, 0.0)), m, rot, bevel=0.004, tint=0.85)

    @staticmethod
    def xf(pos, rot):
        r = [math.radians(a) for a in rot]
        return Matrix.Translation(Vector(pos)) @ Matrix.Rotation(r[1], 4, "Y") @ Matrix.Rotation(r[0], 4, "X") @ Matrix.Rotation(r[2], 4, "Z")

    def finish(self):
        me = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(me)
        for s in self.slots:
            me.materials.append(mat(s))
        me.set_sharp_from_angle(angle=math.radians(38))
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob, sum(len(p.vertices) - 2 for p in me.polygons)


def angle_iron(p, a, b, pos, length, m="steel", axis="x", t=0.005, flip=(1, 1), rot=(0, 0, 0)):
    """Kątownik a × b (m): półki od naroża `pos`."""
    fx, fy = flip
    pts = [(0, 0), (fx * a, 0), (fx * a, fy * t), (fx * t, fy * t), (fx * t, fy * b), (0, fy * b)]
    p.prism(pts, length, pos, m, axis, rot, bevel=0.001)


# ------------------------------------------------------------------ oprawa lampy: początek na stropie, środek oprawy
def lamp():
    p = Part("lamp")
    L, y = 1.26, -0.115
    prof = [(-0.085, 0.0), (-0.055, 0.062), (0.055, 0.062), (0.085, 0.0), (0.078, 0.0), (0.050, 0.052), (-0.050, 0.052), (-0.078, 0.0)]
    p.prism(prof, L, (0, y, 0), "green", "x", bevel=0.0012)
    for s in (-1, 1):
        p.prism([(-0.087, -0.004), (-0.056, 0.064), (0.056, 0.064), (0.087, -0.004)], 0.012, (s * L * 0.5, y, 0), "green", "x", bevel=0.002)
        p.cyl(0.007, 0.06, (s * 0.42, y + 0.09, 0), "steel", "y", seg=10)
        p.box((0.09, 0.006, 0.05), (s * 0.42, -0.003, 0), "steel", bevel=0.0015)
        for dx in (-0.032, 0.032):
            p.cyl(0.006, 0.006, (s * 0.42 + dx, -0.008, 0), "steel", "y", seg=6)
    p.box((L - 0.02, 0.003, 0.092), (0, y + 0.050, 0), "white", bevel=0.0)                       # odbłyśnik
    for z in (-0.030, 0.030):
        p.cyl(0.0130, L - 0.09, (0, y + 0.020, z), "glow", "x", seg=14)
        for s in (-1, 1):
            p.box((0.024, 0.040, 0.026), (s * (L * 0.5 - 0.03), y + 0.022, z), "white", bevel=0.002)
    for k in range(9):                                                                          # kosz z drutu
        x = (k - 4) * 0.142
        p.tube([(x, y + 0.004, -0.083), (x, y - 0.034, -0.070), (x, y - 0.046, -0.035), (x, y - 0.049, 0.0), (x, y - 0.046, 0.035), (x, y - 0.034, 0.070), (x, y + 0.004, 0.083)], 0.0021, "steel", 6)
    for z, dy in ((-0.070, -0.034), (0.0, -0.051), (0.070, -0.034)):
        p.tube([(-0.60, y + dy, z), (0.60, y + dy, z)], 0.0021, "steel", 6)
    p.tube([(0.60, y + 0.045, 0.0), (0.68, y + 0.048, 0.0), (0.715, y + 0.075, 0.0), (0.72, 0.0, 0.0)], 0.009, "rubber", 8)      # przewód do puszki


# ------------------------------------------------------------------ wygłuszenie: początek w środku, tył na ścianie (z = 0), lico ku +z
def absorber():
    p = Part("absorber")
    W, H, D = 1.20, 1.30, 0.075
    p.box((W - 0.05, H - 0.05, 0.045), (0, 0, 0.028), "woodwool", bevel=0.004)
    for s in (-1, 1):
        p.box((0.055, H, D), (s * (W * 0.5 - 0.0275), 0, D * 0.5), "timber", bevel=0.004)
        p.box((W - 0.112, 0.055, D - 0.004), (0, s * (H * 0.5 - 0.0275), (D - 0.004) * 0.5), "timber", bevel=0.004)
    p.box((W - 0.112, 0.045, 0.020), (0, 0.03, 0.060), "timber", bevel=0.003)
    for sx in (-1, 1):
        for y in (-H * 0.5 + 0.03, -0.32, 0.03, 0.36, H * 0.5 - 0.03):
            p.bolt((sx * (W * 0.5 - 0.0275), y, D), "z", 0.006)
    for x in (-0.28, 0.28):
        for y in (-0.33, 0.36):
            p.cyl(0.026, 0.003, (x, y, 0.052), "steel", "z", seg=18, tint=0.9)
            p.cyl(0.007, 0.007, (x, y, 0.055), "steel", "z", seg=6)


# ------------------------------------------------------------------ przesłona: lico belki stropowej (0,55 m), początek w środku lica
def baffle():
    p = Part("baffle")
    n, w = 5, LANE_W / 5
    for i in range(n):
        x = (i - 2) * w
        p.box((w - 0.012, 0.50, 0.022), (x, 0.02 + rng.uniform(-0.004, 0.004), 0.034), "ply", rot=(0, 0, rng.uniform(-0.25, 0.25)), bevel=0.003)
        for sx in (-1, 1):
            for sy in (-1, 1):
                p.bolt((x + sx * (w * 0.5 - 0.06), 0.02 + sy * 0.20, 0.045), "z", 0.009)
    for y in (0.20, -0.16):
        p.box((LANE_W - 0.02, 0.05, 0.024), (0, y, 0.012), "timber", bevel=0.003)
    p.box((LANE_W - 0.02, 0.060, 0.008), (0, -0.262, 0.050), "steel", bevel=0.002)               # blacha osłaniająca dolny brzeg
    p.box((LANE_W - 0.02, 0.008, 0.19), (0, -0.290, -0.045), "steel", bevel=0.002)
    for i in range(12):
        p.bolt((-LANE_W * 0.5 + 0.25 + i * (LANE_W - 0.5) / 11, -0.262, 0.054), "z", 0.007)


# ------------------------------------------------------------------ stojak blachy: początek na podłodze, lico ku +z; zawias na HINGE
def stand():
    p = Part("stand")
    p.box((0.44, 0.012, 0.34), (0, 0.006, 0), "steel", bevel=0.002)
    for sx in (-1, 1):
        angle_iron(p, 0.04, 0.04, (sx * 0.20, 0.012, 0.0), 0.34, "steel", "z", flip=(-sx, 1))
        for sz in (-1, 1):
            p.bolt((sx * 0.155, 0.012, sz * 0.13), "y", 0.010)
    h = HINGE - 0.02
    p.cyl(0.0225, h, (0, 0.012 + h * 0.5, 0), "steel", "y", seg=20, tint=0.95)
    p.cyl(0.034, 0.05, (0, 0.037, 0), "steel", "y", r2=0.027, seg=20)
    for a in range(4):                                                                          # żebra
        r = (0, 90 * a + 45, 0)
        p.prism([(0.018, 0.0), (0.115, 0.0), (0.115, 0.012), (0.024, 0.13), (0.018, 0.13)], 0.006, (0, 0.012, 0), "steel", "x", rot=r, bevel=0.001)
    p.box((0.085, 0.030, 0.050), (0, HINGE - 0.028, -0.004), "steel", bevel=0.003)                 # głowica z uszami zawiasu
    for sx in (-1, 1):
        p.box((0.008, 0.052, 0.040), (sx * 0.036, HINGE - 0.004, 0), "steel", bevel=0.002)
    p.cyl(0.007, 0.098, (0, HINGE, 0), "steel", "x", seg=12)
    p.cyl(0.011, 0.007, (0.052, HINGE, 0), "steel", "x", seg=6)
    p.cyl(0.011, 0.007, (-0.052, HINGE, 0), "steel", "x", seg=6)
    turns = [(0.030 * math.cos(t * 0.9) * 0.55, HINGE - 0.075 - 0.0052 * t, 0.040 + 0.030 * math.sin(t * 0.9) * 0.55) for t in range(0, 28)]
    p.tube(turns, 0.0028, "steel", 6)                                                             # sprężyna unosząca blachę
    # tabliczka z odległością: pochylona, na dwóch płaskownikach
    for sx in (-1, 1):
        p.box((0.018, 0.17, 0.004), (sx * 0.085, 0.085, 0.176), "steel", rot=(-14, 0, 0), bevel=0.001)
    p.box((0.27, 0.125, 0.004), (0, 0.155, 0.166), "cream", rot=(-14, 0, 0), bevel=0.0015)
    for sx in (-1, 1):
        p.cyl(0.006, 0.006, (sx * 0.085, 0.183, 0.163), "steel", "z", seg=8, rot=(-14, 0, 0))


def plate():
    """Blacha (popper) wokół osi zawiasu; lico ku +z."""
    p = Part("plate")
    cy = PLATE_R + 0.03
    p.cyl(PLATE_R, 0.012, (0, cy, 0), "face", "z", seg=48, bevel=0.0018)
    p.box((0.050, 0.075, 0.012), (0, 0.030, 0), "face", bevel=0.0018)
    p.cyl(0.016, 0.058, (0, 0, 0), "steel", "x", seg=16, bevel=0.0015)
    p.box((0.036, 0.16, 0.010), (0, cy - 0.045, -0.011), "steel", bevel=0.002)                     # żebro z tyłu
    for y in (cy - 0.09, cy + 0.01):
        p.cyl(0.010, 0.006, (0, y, 0.008), "steel", "z", seg=12, bevel=0.002)                       # nity na licu


# ------------------------------------------------------------------ stelaż tarczy: początek na podłodze pod środkiem arkusza (lico z = 0)
def target_frame():
    p = Part("target_frame")
    w, h, cy = PAPER_SIZE[0], PAPER_SIZE[1], PAPER[1]
    top = cy + h * 0.5 + 0.42                                                                  # nad arkuszem tablica z opisem
    for sx in (-1, 1):
        x = sx * (w * 0.5 + 0.055)
        p.box((0.045, top, 0.045), (x, top * 0.5, -0.045), "timber", bevel=0.003)
        p.box((0.055, 0.06, 0.78), (x, 0.03, -0.045), "timber", bevel=0.004)
        p.box((0.045, 0.62, 0.022), (x + sx * 0.034, 0.29, -0.215), "timber", rot=(33, 0, 0), bevel=0.003)
        for y in (0.055, 0.075):
            p.bolt((x + sx * 0.0225, y + 0.02, -0.045), "x", 0.007)
        p.bag((0.40, 0.13, 0.23), (x, 0.115, -0.33), rot=(0, 90 + rng.uniform(-9, 9), 0))
    for y, t in ((0.52, 0.0), (cy - h * 0.5 - 0.055, -0.4), (cy + h * 0.5 + 0.05, 0.3)):
        p.box((w + 0.20, 0.045, 0.022), (0, y, -0.013), "timber", rot=(0, 0, t), bevel=0.003)
        for sx in (-1, 1):
            p.bolt((sx * (w * 0.5 + 0.055), y, -0.002), "z", 0.005)
    p.box((w + 0.055, h + 0.055, 0.010), (0, cy, -0.0075), "card", bevel=0.001)                    # tektura pod arkuszem
    for sx in (-1, 1):
        for sy in (-1, 1):                                                                      # klamry
            q = (sx * (w * 0.5 - 0.035), cy + sy * (h * 0.5 + 0.006), 0.0025)
            p.box((0.034, 0.030, 0.0025), q, "steel", bevel=0.0008)
            p.cyl(0.0035, 0.036, (q[0], q[1] + sy * 0.013, 0.003), "steel", "x", seg=8)
    p.box((1.16, 0.32, 0.014), (0, top - 0.17, 0.0), "cream", bevel=0.003)                          # tablica z opisem i miarą grupy
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.bolt((sx * 0.545, top - 0.17 + sy * 0.125, 0.007), "z", 0.005)


# ------------------------------------------------------------------ tor wózka: początek na podłodze w osi tunelu
def mover_rail():
    p = Part("mover_rail")
    L = LANE_W - 0.24
    for i in range(8):
        p.box((0.11, 0.045, 0.34), (-L * 0.5 + 0.18 + i * (L - 0.36) / 7, 0.0225, 0), "timber", bevel=0.005)
    for sz in (-1, 1):
        z = sz * 0.085
        p.prism([(-0.022, 0), (0.022, 0), (0.022, 0.004), (0.004, 0.008), (0.004, 0.030), (0.011, 0.034), (0.011, 0.042), (-0.011, 0.042), (-0.011, 0.034), (-0.004, 0.030),
                 (-0.004, 0.008), (-0.022, 0.004)], L, (0, 0.045, z), "steel", "x")
        for i in range(8):
            x = -L * 0.5 + 0.18 + i * (L - 0.36) / 7
            for s in (-1, 1):
                p.box((0.030, 0.007, 0.020), (x, 0.0525, z + s * 0.026), "steel", bevel=0.001)
                p.cyl(0.006, 0.008, (x, 0.059, z + s * 0.030), "steel", "y", seg=6)
        for s in (-1, 1):
            p.box((0.014, 0.055, 0.045), (s * (L * 0.5 - 0.01), 0.10, z), "steel", bevel=0.003)
    for s in (-1, 1):
        p.cyl(0.022, 0.05, (s * (L * 0.5 - 0.03), 0.105, 0), "rubber", "x", seg=14, bevel=0.004)
    # napęd: skrzynka z silnikiem, koło linowe i lina
    x = L * 0.5 - 0.06
    p.box((0.24, 0.20, 0.26), (x - 0.02, 0.10, -0.34), "green", bevel=0.006)
    p.cyl(0.062, 0.20, (x - 0.02, 0.145, -0.55), "green", "z", seg=22, bevel=0.004)
    for k in range(7):
        p.cyl(0.067, 0.006, (x - 0.02, 0.145, -0.48 - k * 0.022), "green", "z", seg=22)
    for s in (-1, 1):
        p.cyl(0.052, 0.016, (s * (L * 0.5 - 0.09), 0.125, -0.155), "steel", "y", seg=22, bevel=0.003)
        p.cyl(0.010, 0.125, (s * (L * 0.5 - 0.09), 0.0625, -0.155), "steel", "y", seg=10)
    for z in (-0.105, -0.205):
        p.tube([(-L * 0.5 + 0.09, 0.125, z), (L * 0.5 - 0.09, 0.125, z)], 0.003, "steel", 6)
    p.tube([(x + 0.06, 0.06, -0.45), (x + 0.13, 0.012, -0.55), (x + 0.15, 0.010, -1.1), (x + 0.14, 0.010, -2.0)], 0.009, "rubber", 8)


def mover_cart():
    """Wózek z masztem: początek na podłodze, maszt w osi; zawias na HINGE."""
    p = Part("mover_cart")
    p.box((0.38, 0.022, 0.24), (0, 0.128, 0), "green", bevel=0.003)
    for sz in (-1, 1):
        p.box((0.38, 0.045, 0.012), (0, 0.105, sz * 0.108), "green", bevel=0.003)
        for sx in (-1, 1):
            p.cyl(0.028, 0.018, (sx * 0.125, 0.113, sz * 0.085), "steel", "z", seg=22, bevel=0.003)
            p.cyl(0.034, 0.005, (sx * 0.125, 0.113, sz * 0.073), "steel", "z", seg=22)
            p.cyl(0.010, 0.020, (sx * 0.125, 0.113, sz * 0.112), "steel", "z", seg=6)
    h = HINGE - 0.16
    p.cyl(0.0205, h, (0, 0.139 + h * 0.5, 0), "steel", "y", seg=20)
    for a in range(4):
        p.prism([(0.016, 0.0), (0.080, 0.0), (0.080, 0.010), (0.022, 0.10), (0.016, 0.10)], 0.006, (0, 0.139, 0), "steel", "x", rot=(0, 90 * a + 45, 0), bevel=0.001)
    p.box((0.085, 0.030, 0.050), (0, HINGE - 0.028, -0.004), "steel", bevel=0.003)
    for sx in (-1, 1):
        p.box((0.008, 0.052, 0.040), (sx * 0.036, HINGE - 0.004, 0), "steel", bevel=0.002)
        p.cyl(0.011, 0.007, (sx * 0.052, HINGE, 0), "steel", "x", seg=6)
    p.cyl(0.007, 0.098, (0, HINGE, 0), "steel", "x", seg=12)
    p.box((0.06, 0.03, 0.07), (0, 0.127, -0.15), "steel", bevel=0.003)                             # zaczep liny


# ------------------------------------------------------------------ tablice pod stropem: początek w środku lica tekstu
def board(name, w, h, up):
    """Skrzynka tablicy `w` × `h` (pole tekstu); `up` — odległość środka od stropu."""
    p = Part(name)
    d = 0.10
    p.box((w, h, 0.012), (0, 0, -0.006), "screen", bevel=0.0)
    for s in (-1, 1):
        p.box((0.045, h + 0.09, d + 0.02), (s * (w * 0.5 + 0.0225), 0, -d * 0.5 + 0.01), "green", bevel=0.005)
        p.box((w, 0.045, d + 0.02), (0, s * (h * 0.5 + 0.0225), -d * 0.5 + 0.01), "green", bevel=0.005)
        for sy in (-1, 1):
            p.bolt((s * (w * 0.5 + 0.0225), sy * (h * 0.5 - 0.05), 0.020), "z", 0.006)
    p.box((w + 0.06, h + 0.06, 0.004), (0, 0, -d), "green", bevel=0.0)
    p.box((w + 0.11, 0.004, 0.10), (0, h * 0.5 + 0.052, 0.045), "green", rot=(10, 0, 0), bevel=0.001)      # daszek
    top = up - 0.002
    for s in (-1, 1):
        x = s * (w * 0.5 - 0.18)
        p.box((0.030, top - h * 0.5 - 0.02, 0.005), (x, (top + h * 0.5 + 0.02) * 0.5, -0.045), "steel", bevel=0.001)
        p.box((0.10, 0.006, 0.06), (x, top, -0.045), "steel", bevel=0.0015)
    x = w * 0.5 - 0.40
    p.tube([(x, h * 0.5 + 0.03, -0.06), (x + 0.01, h * 0.5 + 0.09, -0.06), (x + 0.03, (h * 0.5 + up) * 0.5 + 0.05, -0.07), (x + 0.03, up, -0.07)], 0.008, "rubber", 8)


def sign():
    """Tabliczka na dwóch łańcuchach (opis wózka): początek w środku lica, 0,55 m pod stropem."""
    p = Part("sign")
    p.box((1.62, 0.32, 0.016), (0, 0, -0.008), "cream", bevel=0.003)
    p.box((1.62, 0.030, 0.026), (0, 0.145, -0.026), "timber", bevel=0.003)
    p.box((1.62, 0.030, 0.026), (0, -0.145, -0.026), "timber", bevel=0.003)
    for s in (-1, 1):
        for sy in (-1, 1):
            p.bolt((s * 0.76, sy * 0.13, 0.0), "z", 0.005)
        for k in range(11):                                                                    # ogniwa
            y = 0.175 + k * 0.034
            r = 0.012
            ring = [(s * 0.62 + (r * math.cos(t) if k % 2 else 0.0), y + 0.021 * math.sin(t), -0.02 + (0.0 if k % 2 else r * math.cos(t))) for t in (2 * math.pi * j / 10 for j in range(11))]
            p.tube(ring, 0.0028, "steel", 5)


# ------------------------------------------------------------------ ława stanowisk: początek na linii ognia (z = 0) na podłodze
def bench():
    p = Part("bench")
    d = -BENCH_Z
    n = 4
    for i in range(n):                                                                         # blat z desek
        w = d / n
        for x0, x1 in ((-LANE_W * 0.5, -0.9 + 0.35 * (i % 2)), (-0.9 + 0.35 * (i % 2), LANE_W * 0.5)):
            p.box((x1 - x0 - 0.004, 0.038, w - 0.005), ((x0 + x1) * 0.5, BENCH_H - 0.020 - rng.uniform(0.0, 0.002), BENCH_Z + (i + 0.5) * w), "timber", bevel=0.0045)
    angle_iron(p, 0.045, 0.045, (0, BENCH_H - 0.0395, BENCH_Z + 0.012), LANE_W - 0.02, "steel", "x", flip=(1, -1))
    angle_iron(p, 0.045, 0.045, (0, BENCH_H - 0.0395, -0.012), LANE_W - 0.02, "steel", "x", flip=(-1, -1))
    for x in (-2.85, -1.42, 0.0, 1.42, 2.85):                                                     # nogi i stężenia
        for z in (BENCH_Z + 0.03, -0.03):
            p.box((0.045, BENCH_H - 0.045, 0.045), (x, (BENCH_H - 0.045) * 0.5, z), "steel", bevel=0.003)
            p.box((0.10, 0.008, 0.09), (x, 0.004, z), "steel", bevel=0.002)
        p.box((0.030, 0.030, d - 0.10), (x, 0.24, BENCH_Z * 0.5), "steel", bevel=0.002)
    for i in range(5):                                                                         # przód: płyty na nogach
        w = LANE_W / 5
        p.box((w - 0.014, BENCH_H - 0.17, 0.018), ((i - 2) * w, 0.10 + (BENCH_H - 0.17) * 0.5, BENCH_Z - 0.008), "ply", bevel=0.003)
        for sx in (-1, 1):
            for y in (0.16, 0.52, 0.82):
                p.bolt(((i - 2) * w + sx * (w * 0.5 - 0.05), y, BENCH_Z + 0.001), "z", 0.006)
    p.box((LANE_W - 0.05, 0.022, 0.26), (0, 0.262, BENCH_Z * 0.5), "ply", bevel=0.003)              # półka
    for x in SIM["STATIONS"]:                                                                  # filc i worek jako oparcie
        p.box((0.78, 0.006, d - 0.10), (x, BENCH_H + 0.002, BENCH_Z * 0.5 + 0.01), "felt", bevel=0.0015)
    for x, a in ((-2.62, 12.0), (2.66, -20.0)):
        p.bag((0.36, 0.12, 0.21), (x, BENCH_H + 0.050, BENCH_Z * 0.55), rot=(0, a, 0))
        p.bag((0.34, 0.11, 0.20), (x + 0.02, BENCH_H + 0.142, BENCH_Z * 0.55 + 0.01), rot=(0, a + 24.0, 0))


def divider():
    """Przegroda stanowisk: rama z profili, wygłuszenie po obu stronach; początek na podłodze w x = 0, z jak w symulacji."""
    p = Part("divider")
    z0, z1, y0, y1 = DIV_Z[0], DIV_Z[1], DIV_Y[0], DIV_Y[1]
    zc, yc = (z0 + z1) * 0.5, (y0 + y1) * 0.5
    for z in (z0 + 0.0175, z1 - 0.0175):
        p.box((0.035, y1, 0.035), (0, y1 * 0.5, z), "green", bevel=0.004)
        p.box((0.14, 0.008, 0.09), (0, 0.004, z), "green", bevel=0.002)
    for y in (y0 + 0.0175, y1 - 0.0175):
        p.box((0.034, 0.035, z1 - z0 - 0.07), (0, y, zc), "green", bevel=0.004)
    p.box((0.044, y1 - y0 - 0.075, z1 - z0 - 0.075), (0, yc, zc), "woodwool", bevel=0.004)
    p.box((0.040, 0.012, z1 - z0 + 0.01), (0, y1 + 0.004, zc), "rubber", bevel=0.004)
    for s in (-1, 1):
        for z in (zc - 0.26, zc + 0.26):
            for y in (yc - 0.35, yc + 0.35):
                p.cyl(0.024, 0.003, (s * 0.0235, y, z), "steel", "x", seg=16)


# ------------------------------------------------------------------ kulochwyt: lico blachy w płaszczyźnie xy, środek w 0, wysokość `h`
def trap(h):
    """Skośna blacha z pięciu arkuszy: styki pod ceownikami na śrubach, żebra w poprzek; arkusze lekko powyginane od trafień."""
    p = Part("trap")
    n, w = 5, LANE_W / 5
    for i in range(n):
        x = (i - 2) * w
        p.box((w - 0.010, h, 0.012), (x, 0, -0.006 - 0.004 * (i % 2)), "armor", rot=(0, rng.uniform(-0.12, 0.12), 0), bevel=0.002, tint=1.0 - 0.14 * (i % 2))
    for i in range(n + 1):
        x = max(min(-LANE_W * 0.5 + i * w, LANE_W * 0.5 - 0.056), -LANE_W * 0.5 + 0.056)
        p.prism([(-0.055, 0.0), (0.055, 0.0), (0.055, 0.006), (0.032, 0.006), (0.032, 0.040), (-0.032, 0.040), (-0.032, 0.006), (-0.055, 0.006)], h - 0.02, (x, 0, 0), "steel", "y", bevel=0.0015, tint=0.80)
        for k in range(int(h / 0.32)):
            for s in (-1, 1):
                p.bolt((x + s * 0.044, -h * 0.5 + 0.20 + k * 0.32, 0.006), "z", 0.0085)
            p.bolt((x, -h * 0.5 + 0.36 + k * 0.32, 0.040), "z", 0.012)
    for y in (h * 0.5 - 0.05, h * 0.5 - 1.15, h * 0.5 - 2.25):
        for i in range(n):
            p.box((w - 0.115, 0.075, 0.010), ((i - 2) * w, y, 0.005), "steel", bevel=0.002, tint=0.85)
            for s in (-1, 0, 1):
                p.bolt(((i - 2) * w + s * 0.40, y, 0.010), "z", 0.010)


def berm(top, toe):
    """Wał piasku przed blachą: lico od `toe` do `top` (z, y świata) z obwałem, zmarszczkami i lejami po kulach; początek na podłodze w z = `toe`."""
    p = Part("berm")
    d, nx, nu = top - toe, 120, 64
    n = Vector((d.y, -d.x)).normalized()                                                        # normalna lica (z, y)
    if n.y < 0:
        n = -n
    holes = [(rng.gauss(0.15, 1.1), rng.uniform(0.25, 0.92), rng.uniform(0.05, 0.13)) for _ in range(46)]
    b = bmesh.new()
    grid = []
    for j in range(nu + 1):
        u = 1.22 * j / nu
        row = []
        for i in range(nx + 1):
            x = (i / nx - 0.5) * (LANE_W + 0.1)
            q = toe + d * min(u, 1.0)
            h = 0.030 * mathutils.noise.noise(Vector((x * 1.1, u * 3.0, 3.0))) + 0.016 * mathutils.noise.noise(Vector((x * 3.7, u * 9.0, 7.0))) + 0.005 * mathutils.noise.noise(Vector((x * 14.0, u * 30.0, 1.0)))
            h += 0.010 * max(0.0, math.sin(38.0 * u + 1.6 * math.sin(1.3 * x) + 0.8 * math.sin(3.9 * x))) * (1.0 - abs(2.0 * min(u, 1.0) - 1.0))     # osuwające się zmarszczki
            for hx, hu, r in holes:
                t = math.hypot(x - hx, (u - hu) * d.length) / r
                if t < 1.7:
                    h += r * (-0.42 * max(0.0, 1.0 - t * t) + 0.16 * math.exp(-((t - 1.1) / 0.25) ** 2))
            h *= min(1.0, u * 9.0)
            z, y = q.x + n.x * h, q.y + n.y * h
            if u > 1.0:                                                                         # za grzbietem piasek opada ku blasze
                z, y = z - (u - 1.0) * 1.1, y - (u - 1.0) * 0.55
            row.append(b.verts.new((x, y, z - toe.x)))
        grid.append(row)
    for j in range(nu):
        for i in range(nx):
            b.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
    bmesh.ops.recalc_face_normals(b, faces=b.faces)
    if sum(f.normal.y for f in b.faces) < 0:
        bmesh.ops.reverse_faces(b, faces=b.faces)
    p._take(b, "sand", Matrix.Identity(4), 0, 0.0, 1.0, True, flat=1)


def baulk():
    """Podkład przed wałem piasku: początek na podłodze w osi."""
    p = Part("baulk")
    for i in range(3):
        L = LANE_W / 3
        p.box((L - 0.010, 0.155, 0.19), ((i - 1) * L, 0.0775 + rng.uniform(-0.004, 0.004), rng.uniform(-0.008, 0.008)), "timber", rot=(0, rng.uniform(-0.4, 0.4), 0), bevel=0.012, tint=0.7, segs=2)
        for s in (-1, 1):
            p.cyl(0.011, 0.05, ((i - 1) * L + s * (L * 0.5 - 0.16), 0.165, 0.0), "steel", "y", seg=10)


# ------------------------------------------------------------------ instalacje: odcinek 2 m wzdłuż z, początek w środku, ściana na x = 0, ku +x
def conduit():
    p = Part("conduit")
    for y, r, m in ((0.0, 0.0135, "steel"), (-0.055, 0.0095, "steel"), (-0.092, 0.0075, "rubber")):
        p.cyl(r, 2.0, (0.030, y, 0), m, "z", seg=12)
    for z in (-0.62, 0.38):
        p.box((0.006, 0.165, 0.030), (0.013, -0.042, z), "steel", bevel=0.001)
        for y, r in ((0.0, 0.017), (-0.055, 0.013), (-0.092, 0.011)):
            p.cyl(r, 0.022, (0.030, y, z), "steel", "z", seg=12, tint=0.9)
        for y in (0.030, -0.115):
            p.cyl(0.006, 0.006, (0.018, y, z), "steel", "x", seg=6)
    p.cyl(0.019, 0.05, (0.030, 0.0, 0.92), "steel", "z", seg=14, bevel=0.002)


def junction():
    p = Part("junction")
    p.box((0.075, 0.20, 0.16), (0.038, 0, 0), "green", bevel=0.006)
    p.box((0.008, 0.17, 0.13), (0.078, 0, 0), "green", bevel=0.003)
    for sy in (-1, 1):
        for sz in (-1, 1):
            p.cyl(0.005, 0.006, (0.084, sy * 0.070, sz * 0.050), "steel", "x", seg=8)
    p.cyl(0.016, 0.03, (0.040, -0.112, 0.03), "rubber", "y", seg=12)
    p.box((0.002, 0.045, 0.045), (0.0825, 0.03, 0.0), "cream", bevel=0.0)


def duct():
    """Kanał wentylacji ⌀ 0,3 m, odcinek 2 m wzdłuż z: początek na stropie nad osią kanału."""
    p = Part("duct")
    r, y = 0.15, -0.20
    p.cyl(r, 2.0, (0, y, 0), "zinc", "z", seg=36)
    for k in range(13):                                                                        # zwijany szew co 16 cm
        p.cyl(r + 0.0025, 0.007, (0, y, -0.95 + k * 0.158), "zinc", "z", seg=36, tint=1.05)
    for z in (-0.995, 0.995):
        p.cyl(r + 0.022, 0.010, (0, y, z), "zinc", "z", seg=36, bevel=0.0015, tint=0.9)
        for a in range(8):
            t = 2 * math.pi * a / 8
            p.cyl(0.006, 0.016, (math.cos(t) * (r + 0.012), y + math.sin(t) * (r + 0.012), z), "steel", "z", seg=6)
    hoop = [(math.cos(t) * (r + 0.004), y + math.sin(t) * (r + 0.004), -0.35) for t in (math.pi * j / 14 - math.pi for j in range(15))]
    p.tube([(-r - 0.004, -0.0, -0.35)] + hoop + [(r + 0.004, 0.0, -0.35)], 0.006, "steel", 6)
    p.box((0.34, 0.16, 0.012), (0.0, y - r + 0.04, 0.45), "zinc", rot=(90, 0, 0), bevel=0.002)       # kratka wylotu
    for k in range(7):
        p.box((0.30, 0.004, 0.018), (0.0, y - r + 0.030, 0.39 + k * 0.020), "zinc", rot=(35, 0, 0), bevel=0.0, tint=0.6)


# ------------------------------------------------------------------ szafa z bronią (`range_locker.gd`): początek w środku podstawy, front ku +x, szerokość wzdłuż z
def locker(dx, h, w, shelf):
    p = Part("locker")
    t = 0.022
    p.box((0.014, h - 0.10, w - 0.02), (-dx * 0.5 + 0.007, h * 0.5 + 0.03, 0), "cream", bevel=0.0, tint=0.55)      # tył
    for s in (-1, 1):
        p.box((dx, h - 0.06, t), (0, h * 0.5 + 0.03, s * (w * 0.5 - t * 0.5)), "green", bevel=0.004)
        p.box((0.028, h - 0.10, 0.034), (dx * 0.5 - 0.014, h * 0.5 + 0.03, s * (w * 0.5 - 0.017)), "green", bevel=0.003)      # rama frontu
    p.box((dx + 0.02, 0.040, w + 0.02), (0.006, h - 0.020, 0), "green", bevel=0.005)
    p.box((dx - 0.04, 0.060, w - 0.06), (-0.01, 0.030, 0), "steel", bevel=0.003)                    # cokół
    p.box((dx - 0.03, 0.022, w - 0.05), (0, shelf - 0.011, 0), "green", bevel=0.003)
    n = 3
    dh = (shelf - 0.085) / n
    for k in range(n):                                                                         # szuflady
        y = 0.070 + dh * (k + 0.5)
        p.box((0.022, dh - 0.012, w - 0.075), (dx * 0.5 - 0.006, y, 0), "green", bevel=0.004)
        for s in (-1, 1):
            z = s * w * 0.22
            p.tube([(dx * 0.5 + 0.004, y + 0.015, z - 0.055), (dx * 0.5 + 0.030, y + 0.013, z - 0.050), (dx * 0.5 + 0.030, y + 0.013, z + 0.050), (dx * 0.5 + 0.004, y + 0.015, z + 0.055)], 0.005, "steel", 8)
        p.box((0.003, 0.030, 0.075), (dx * 0.5 + 0.0065, y + 0.012, 0), "cream", bevel=0.0005)
        p.box((0.004, 0.038, 0.004), (dx * 0.5 + 0.007, y + 0.012, 0.0395), "steel", bevel=0.0)
        p.box((0.004, 0.038, 0.004), (dx * 0.5 + 0.007, y + 0.012, -0.0395), "steel", bevel=0.0)
    p.box((dx - 0.05, 0.014, w - 0.07), (0, shelf + 0.007, 0), "felt", bevel=0.003)                  # filc pod kolbami
    p.box((0.050, 0.035, w - 0.07), (-0.06, shelf + 0.75, 0), "timber", bevel=0.004)
    p.cyl(0.013, w - 0.24, (0.12, h - 0.075, 0), "glow", "z", seg=14)                                # świetlówka pod stropem
    p.box((0.05, 0.022, w - 0.18), (0.12, h - 0.050, 0), "white", bevel=0.003)
    p.box((0.012, 0.21, 0.98), (dx * 0.5 - 0.004, h + 0.105, 0.08), "green", bevel=0.003)              # listwa pod tabliczką
    p.box((0.052, 0.012, w - 0.07), (-0.058, shelf + 0.773, 0), "felt", bevel=0.002)


def locker_extras(dx, h, w, out, length):
    """Wysięgnik z kloszem nad szafą (ten sam początek co szafa) i wysuwana półka z filcem (początek na wierzchu blachy)."""
    p = Part("gooseneck")
    p.box((0.012, 0.12, 0.09), (-dx * 0.5 - 0.004, h + 0.50, 0), "green", bevel=0.003)
    arc = [(-dx * 0.5 + 0.90 * t, h + 0.50 + 0.17 * math.sin(math.pi * min(1.0, 0.95 * t)), 0.0) for t in (i / 14 for i in range(15))]
    p.tube(arc, 0.010, "green", 10)
    e = Vector(arc[-1])
    p.cyl(0.050, 0.07, (0.70, h + 0.545, 0), "green", "y", r2=0.028, seg=26)
    p.cyl(0.125, 0.075, (0.70, h + 0.475, 0), "green", "y", r2=0.050, seg=30)
    p.cyl(0.030, 0.045, (0.70, h + 0.438, 0), "glow", "y", r2=0.022, seg=16)
    p = Part("tray")
    p.box((out + 0.06, 0.022, length), (0, -0.011, 0), "green", bevel=0.003)
    p.box((out, 0.010, length - 0.06), (0, 0.005, 0), "felt", bevel=0.003)
    p.box((0.020, 0.044, length), ((out + 0.06) * 0.5, 0.010, 0), "green", bevel=0.004)
    p.tube([((out + 0.06) * 0.5 + 0.010, 0.012, -0.12), ((out + 0.06) * 0.5 + 0.034, 0.010, -0.11), ((out + 0.06) * 0.5 + 0.034, 0.010, 0.11), ((out + 0.06) * 0.5 + 0.010, 0.012, 0.12)], 0.005, "steel", 8)
    for s in (-1, 1):
        p.box((out + 0.30, 0.020, 0.016), (-0.15, -0.034, s * (length * 0.5 - 0.04)), "steel", bevel=0.002)


def locker_door(name, h, w, lock):
    """Skrzydło drzwi: zawias w początku (y = 0 u dołu), skrzydło idzie w +x, lico zewnętrzne ku +z. `lock` — z zamkiem i ryglem."""
    p = Part(name)
    p.box((w, h, 0.010), (w * 0.5, h * 0.5, 0.012), "green", bevel=0.003)
    for x in (0.018, w - 0.018):
        p.box((0.036, h - 0.004, 0.026), (x, h * 0.5, -0.004), "green", bevel=0.003)
    for y in (0.018, h * 0.36, h * 0.68, h - 0.018):
        p.box((w - 0.075, 0.036, 0.022), (w * 0.5, y, -0.002), "green", bevel=0.003)
    for y in (0.22, h * 0.5, h - 0.22):                                                          # zawiasy
        p.cyl(0.009, 0.11, (-0.002, y, 0.004), "steel", "y", seg=12, bevel=0.002)
    for k in range(6):                                                                         # szczeliny wentylacji (lico)
        p.box((w * 0.46, 0.007, 0.007), (w * 0.5, h - 0.20 - k * 0.022, 0.018), "green", rot=(35, 0, 0), bevel=0.001, tint=0.75)
        p.box((w * 0.46, 0.007, 0.007), (w * 0.5, 0.31 - k * 0.022, 0.018), "green", rot=(35, 0, 0), bevel=0.001, tint=0.75)
    if not lock:
        return
    p.box((0.036, 0.15, 0.006), (w - 0.055, h * 0.52, 0.020), "steel", bevel=0.002)                   # zamek z klamką
    p.cyl(0.010, 0.030, (w - 0.055, h * 0.54, 0.035), "steel", "z", seg=14)
    p.box((0.095, 0.020, 0.012), (w - 0.090, h * 0.54, 0.052), "steel", bevel=0.004)
    p.cyl(0.0055, h - 0.12, (w - 0.045, h * 0.5, -0.026), "steel", "y", seg=8)                       # rygiel od środka
    p.box((0.20, 0.14, 0.002), (w * 0.44, h * 0.74, 0.0185), "cream", bevel=0.0005)                   # tabliczka


def collar():
    """Blacha wokół kanału wentylacji na licu przesłony: początek na stropie nad osią kanału, tył w z = 0."""
    p = Part("collar")
    p.box((0.46, 0.44, 0.004), (0, -0.225, 0.002), "zinc", bevel=0.001)
    p.cyl(0.172, 0.030, (0, -0.20, 0.018), "zinc", "z", seg=36, bevel=0.003)
    for sx in (-1, 1):
        for y in (-0.03, -0.225, -0.42):
            p.bolt((sx * 0.205, y, 0.004), "z", 0.006)


def brass():
    """Łuski rozsypane na podłodze (7,62 × 39 i kilka śrutowych): pole 1,5 × 0,8 m, początek na podłodze."""
    p = Part("brass")
    for i in range(46):
        x, z, a = rng.gauss(0, 0.36), rng.gauss(0, 0.20), rng.uniform(0, 360)
        big = i % 11 == 0
        r, L = (0.0101, 0.058) if big else (0.0056, 0.0385)
        m = "rubber" if big else "brass"
        rot = (0, a, 0)
        q = lambda d: Vector((x, r, z)) + (p.xf((0, 0, 0), rot) @ Vector((0, 0, d)))
        if big:
            p.cyl(r, L * 0.78, q(L * 0.11), "face", "z", seg=12, tint=0.4, rot=rot)
            p.cyl(r * 1.05, L * 0.22, q(-L * 0.39), "brass", "z", seg=12, rot=rot)
        else:
            p.cyl(r, L * 0.70, q(-L * 0.15), "brass", "z", r2=r * 0.92, seg=10, rot=rot)
            p.cyl(r * 0.92, L * 0.10, q(L * 0.25), "brass", "z", r2=r * 0.72, seg=10, rot=rot)
            p.cyl(r * 0.72, L * 0.18, q(L * 0.39), "brass", "z", seg=10, rot=rot)


def crate():
    """Skrzynka po amunicji pod ścianą za plecami: początek na podłodze."""
    p = Part("crate")
    w, h, d = 0.52, 0.26, 0.34
    for i in range(2):
        for sz in (-1, 1):
            p.box((w, h * 0.5 - 0.004, 0.016), (0, 0.022 + h * (0.25 + 0.5 * i), sz * (d * 0.5 - 0.008)), "timber", bevel=0.003)
        for sx in (-1, 1):
            p.box((0.016, h * 0.5 - 0.004, d - 0.034), (sx * (w * 0.5 - 0.012), 0.022 + h * (0.25 + 0.5 * i), 0), "timber", bevel=0.003)
    for i in range(3):
        p.box((w + 0.01, 0.016, d / 3 - 0.003), (0, 0.030 + h, (i - 1) * d / 3), "timber", bevel=0.003)
    for sx in (-1, 1):
        p.box((0.045, 0.014, d + 0.004), (sx * w * 0.32, 0.045 + h, 0), "timber", bevel=0.003)
        for sz in (-1, 1):
            p.box((0.045, h, 0.014), (sx * w * 0.32, 0.022 + h * 0.5, sz * (d * 0.5 + 0.007)), "timber", bevel=0.003)
        p.box((0.05, 0.024, d), (sx * w * 0.36, 0.012, 0), "timber", bevel=0.003)
        p.tube([(sx * (w * 0.5), 0.20, -0.06), (sx * (w * 0.5 + 0.02), 0.155, -0.05), (sx * (w * 0.5 + 0.024), 0.145, 0.0), (sx * (w * 0.5 + 0.02), 0.155, 0.05), (sx * (w * 0.5), 0.20, 0.06)], 0.007, "sack", 7)
    p.box((0.05, 0.05, 0.006), (0, 0.022 + h * 0.86, d * 0.5 + 0.004), "steel", bevel=0.001)


bpy.ops.wm.read_factory_settings(use_empty=True)
VIEW = {}
with open(os.path.join(ROOT, "prototype", "scripts", "range3d", "range_view.gd"), encoding="utf-8") as f:
    for k, x, y in re.findall(r"^const (TRAP_\w+|BERM_\w+) := Vector2\((-?[\d.]+), (-?[\d.]+)\)", f.read(), re.M):
        VIEW[k] = Vector((float(x), float(y)))
with open(os.path.join(ROOT, "prototype", "scripts", "range3d", "range_locker.gd"), encoding="utf-8") as f:
    src = f.read()
    LOCK = [float(v) for v in re.search(r"^const SIZE := Vector3\(([\d.]+), ([\d.]+), ([\d.]+)\)", src, re.M).groups()]
    SHELF, TRAY_OUT, TRAY_LEN = (float(re.search(rf"^const {k} := ([\d.]+)", src, re.M).group(1)) for k in ("SHELF_Y", "TRAY_OUT", "TRAY_LEN"))

lamp()
absorber()
baffle()
stand()
plate()
target_frame()
mover_rail()
mover_cart()
board("board_drill", 1.8, 1.15, 0.62)
board("board_paper", 1.8, 1.3, 0.75)
sign()
bench()
divider()
trap((VIEW["TRAP_TOP"] - VIEW["TRAP_FOOT"]).length)
berm(VIEW["BERM_TOP"], VIEW["BERM_TOE"])
baulk()
conduit()
junction()
duct()
locker(*LOCK, SHELF)
locker_extras(*LOCK, TRAY_OUT, TRAY_LEN)
locker_door("locker_door", LOCK[1] - 0.10, LOCK[2] * 0.5 - 0.02, True)
locker_door("locker_leaf", LOCK[1] - 0.10, LOCK[2] * 0.25 - 0.01, False)
crate()
collar()
brass()

total = 0
for q in Part.all:
    ob, n = q.finish()
    total += n
    print(f"[kit] {q.name}: {n} trójkątów, {'×'.join(f'{v:.2f}' for v in ob.dimensions)} m, {q.slots}")
print(f"[kit] razem {total} trójkątów")
os.makedirs(os.path.dirname(OUT), exist_ok=True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_tangents=False, export_materials="EXPORT")

if "preview" in OPT:                                 # podgląd: części w rzędach, glina
    sc = bpy.context.scene
    x = y = row = 0.0
    for ob in [o for o in sc.objects if o.type == "MESH"]:
        w, d, h = ob.dimensions
        if x + w > 13.0:
            x, y, row = 0.0, y - row - 0.5, 0.0
        lo = [min((Vector(c)[i] for c in ob.bound_box)) for i in range(3)]
        ob.location = (x - lo[0], 0.0, y - lo[2] - h)
        x += w + 0.35
        row = max(row, h)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type, cam.data.ortho_scale = "ORTHO", 14.0
    cam.location, cam.rotation_euler = (6.5 + 2.4, -8.0, (y - row) * 0.5 + 3.0), (math.radians(70), 0, math.radians(17))
    sc.collection.objects.link(cam)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.rotation_euler = 3.0, (math.radians(50), 0, math.radians(-35))
    sc.collection.objects.link(sun)
    sc.world = bpy.data.worlds.new("w")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.52, 0.55, 1)
    sc.camera = cam
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1900, 1500
    sc.render.image_settings.file_format = "JPEG"
    sc.render.filepath = OPT["preview"]
    bpy.ops.render.render(write_still=True)
