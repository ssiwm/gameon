"""Bryły zestawów modeli z kodu (`range_kit.py` — strzelnica, `menu_kit.py` — radiostacja w menu). Uruchamiane w Blenderze.

`Part` to jedna część zestawu: pudełka, walce, profile, rury, śruby i worki zbierane do wspólnej siatki. Krawędzie są sfazowane i jaśniejsze
(barwa wierzchołka: przetarta farba, starte drewno), a UV leżą w metrach wzdłuż najdłuższego boku. Tekstur w pliku nie ma: nazwa materiału to
klucz tabeli materiałów w skrypcie gry. Układ jak w Godocie (x w prawo, y w górę, z ku widzowi) — eksport zamienia osie.
"""
import math
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

BASE, EDGE = 0.72, 1.0                              # barwa wierzchołka: lico i starta krawędź (skrypt gry mnoży albedo przez 1 / BASE)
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


def finish_all():
    """Obiekty wszystkich części; zwraca liczbę trójkątów."""
    return sum(p.finish()[1] for p in Part.all)


def export(path):
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_apply=False, export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False, export_tangents=False, export_materials="EXPORT")
