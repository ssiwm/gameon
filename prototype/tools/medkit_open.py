"""Otwarta apteczka polowa (rekwizyt na ziemi przy opatrywaniu) z zamkniętego modelu — `art/items3d/medkit_open.glb`.

Uruchomienie (z prototype/):
    blender -b --factory-startup -P tools/medkit_open.py -- [--out=PLIK.glb]

Źródło: `art/items3d/medkit.glb`. Skala, początek układu i orientacja zostają bez zmian (jednostka ok. 2,23 cm przy szerokości 0,32 m,
dno na y = 0, front z zatrzaskami ku +Z Godota = −Y Blendera), więc gra wczytuje oba modele z tym samym mnożnikiem.
  * MedkitBox — korpus od dna do szczeliny pod wiekiem (`SEAM`: ciemna linia nad wywiniętym rantem korpusu), wykładzina i zawiasy;
  * MedkitLid — wieko z uchwytem, obrócone o `OPEN_DEG` wokół zawiasu przy tylnej ścianie; w środku karta i pasek z ampułkami;
  * MedkitContents — przegroda, rolki bandaża, opatrunki w kopertach, saszetka, butelki.
Zatrzaski siedzą na szczelinie i są z nią przecięte: dźwignia zostaje na korpusie, zaczep na wieku.

Materiały: `medkit_shell` (skorupa z UV źródła, bez tekstur — gra podstawia materiał z medkit.glb), `medkit_inner` (emalia i blacha),
`medkit_cloth` (tkanina i papier), `medkit_dark` (szkło). Kolor wierzchołków trzech ostatnich to odcień elementu i przyciemnienie ku dnu.
Napis „АПТЕЧКА” ma w źródle osobny materiał; tu dostaje UV z czerwonego krzyża atlasu, żeby skorupa była jedną powierzchnią.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import tessellate_polygon

HERE = os.path.dirname(os.path.abspath(__file__))
ITEMS = os.path.normpath(os.path.join(HERE, "..", "art", "items3d"))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OPT = dict(a[2:].split("=", 1) for a in argv if a.startswith("--") and "=" in a)
SRC = os.path.join(ITEMS, "medkit.glb")
OUT = OPT.get("out", os.path.join(ITEMS, "medkit_open.glb"))

SEAM = 7.42                                      # wysokość szczeliny między rantem korpusu a wiekiem
OPEN_DEG = 108.0
HINGE = Vector((0.0, 3.72, SEAM))                # oś zawiasu: tuż za rantem tylnej ściany
# wnętrze w rzucie z góry: (połowa szerokości, front, tył); przy krawędzi 0,12 (2,7 mm) od skorupy, w głębi węziej, bo ściany są wgniecione
RIM = (6.95, -2.64, 3.48)
FLOOR = (6.82, -2.55, 3.38)
CEIL = (6.72, -2.42, 3.25)
FLOOR_Z = 4.2                                    # dno wkładki, na której stoi zawartość
LATCH_Y = -2.95                                  # przed tą płaszczyzną są już tylko zatrzaski
CEIL_Z = 8.21                                    # spód blachy wieka (najniższy punkt skorupy: 8,34)
CLEAR = 0.03                                     # najmniejszy odstęp wykładziny od skorupy
HANDLE_Z, HANDLE_CUT = 8.6, 460                  # uchwyt (771 trójkątów) po otwarciu jest z tyłu, więc schodzi z niego tyle trójkątów

SHELL, INNER, CLOTH, DARK = range(4)
MATERIALS = [                                    # nazwa, kolor (liniowo), chropowatość, metaliczność
    ("medkit_shell", (0.46, 0.46, 0.44), 0.72, 0.0),
    ("medkit_inner", (0.26, 0.24, 0.20), 0.62, 0.0),
    ("medkit_cloth", (0.52, 0.48, 0.38), 0.92, 0.0),
    ("medkit_dark", (0.055, 0.024, 0.010), 0.22, 0.0),
]
WHITE = (1.0, 1.0, 1.0)
OLIVE = (0.30, 0.34, 0.22)
PAPER = (0.80, 0.66, 0.46)
INK = (0.22, 0.21, 0.20)
RED = (0.62, 0.05, 0.05)
STEEL = (0.75, 0.78, 0.85)


class Part:
    """Siatka składana z brył: wspólne wierzchołki w bryle, a normalna, UV i kolor na narożniku ściany."""

    def __init__(self, name):
        self.name = name
        self.verts, self.faces, self.mats = [], [], []
        self.nrm, self.uvs, self.cols = [], [], []

    def add(self, verts, faces, mat, tint=WHITE, xf=None, nrm=None, uvs=None, smooth=40.0, shade=True):
        """`faces` nawinięte na zewnątrz; `nrm` i `uvs` na narożnik (bez `nrm`: wygładzenie do kąta `smooth`)."""
        vs = [Vector(v) for v in verts]
        if nrm is None:
            nrm = corner_normals(vs, faces, smooth)
        if xf is not None:
            rot = xf.to_3x3()
            vs = [xf @ v for v in vs]
            nrm = [rot @ n for n in nrm]
        base = len(self.verts)
        self.verts += vs
        k = 0
        for f in faces:
            self.faces.append([base + i for i in f])
            self.mats.append(mat)
            for i in f:
                self.nrm.append(nrm[k].normalized())
                self.uvs.append(uvs[k] if uvs else (0.0, 0.0))
                # im głębiej w korpusie, tym ciemniej: zastępuje brakującą mapę okluzji
                ao = min(1.0, max(0.35, 0.35 + 0.65 * (vs[i].z - FLOOR_Z) / (SEAM + 0.4 - FLOOR_Z))) if shade else 1.0
                self.cols.append((tint[0] * ao, tint[1] * ao, tint[2] * ao, 1.0))
                k += 1

    def transform(self, m):
        rot = m.to_3x3()
        self.verts = [m @ v for v in self.verts]
        self.nrm = [(rot @ n).normalized() for n in self.nrm]

    def build(self, mats):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(self.verts, [], self.faces, shade_flat=False)
        for m in mats:
            me.materials.append(m)
        me.polygons.foreach_set("material_index", self.mats)
        uv = me.uv_layers.new(name="UVMap")
        uv.data.foreach_set("uv", [c for p in self.uvs for c in p])
        col = me.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        col.data.foreach_set("color", [c for p in self.cols for c in p])
        me.normals_split_custom_set(self.nrm)
        me.update()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def corner_normals(vs, faces, smooth):
    lim = math.cos(math.radians(smooth))
    fn, link = [], {}
    for fi, f in enumerate(faces):
        n = Vector()
        for a, b in zip(f, f[1:] + f[:1]):
            n += vs[a].cross(vs[b])
        fn.append(n)                             # długość = pole, więc suma waży ściany polem
        for i in f:
            link.setdefault(i, []).append(fi)
    out = []
    for fi, f in enumerate(faces):
        own = fn[fi].normalized()
        for i in f:
            out.append(sum((fn[g] for g in link[i] if fn[g].normalized().dot(own) > lim), Vector()).normalized())
    return out


# ── bryły ────────────────────────────────────────────────────────────────
def rounded_rect(hw, y0, y1, r, seg=4):
    """Obrys przeciwnie do zegara patrząc z góry."""
    pts = []
    for cx, cy, a0 in ((hw - r, y1 - r, 0), (-hw + r, y1 - r, 90), (-hw + r, y0 + r, 180), (hw - r, y0 + r, 270)):
        for k in range(seg + 1):
            a = math.radians(a0 + 90.0 * k / seg)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def loft(rings, cap0=False, cap1=True):
    """Pasy ścian między kolejnymi pierścieniami (od dołu, przeciwnie do zegara patrząc z góry → normalne na zewnątrz)."""
    n = len(rings[0])
    verts = [p for r in rings for p in r]
    faces = []
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append([k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i])
    if cap0:
        faces.append(list(range(n))[::-1])
    if cap1:
        faces.append(list(range((len(rings) - 1) * n, len(rings) * n)))
    return verts, faces


def lathe(profile, n, cap0=False, cap1=True):
    return loft([[(r * math.cos(math.tau * i / n), r * math.sin(math.tau * i / n), z) for i in range(n)] for r, z in profile], cap0, cap1)


def box(x0, x1, y0, y1, z0, z1, bottom=False):
    return loft([[(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)] for z in (z0, z1)], bottom, True)


def flat(polys, z):
    """Wielokąty na suficie wieka: `polys` przeciwnie do zegara z góry, nawinięte tak, by patrzyły w dół."""
    verts, faces = [], []
    for p in polys:
        faces.append(list(range(len(verts), len(verts) + len(p)))[::-1])
        verts += [(x, y, z) for x, y in p]
    return verts, faces


def rect(x0, x1, y0, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


# ── skorupa ze źródła ────────────────────────────────────────────────────
def load_shell():
    """Siatka źródła: skorupa z normalnymi w warstwie `nrm` i przednia strona napisu z UV w czerwieni krzyża."""
    bpy.ops.import_scene.gltf(filepath=SRC)
    ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    me = ob.data
    normals = [Vector(n.vector) for n in me.corner_normals]
    bm = bmesh.new()
    bm.from_mesh(me)
    uvl = bm.loops.layers.uv.active
    nl = bm.loops.layers.float_vector.new("nrm")
    for lp, n in zip((lp for f in bm.faces for lp in f.loops), normals):
        lp[nl] = n
    to_uv = cross_uv(bm, uvl)
    text = bm.copy()
    bmesh.ops.delete(text, geom=[f for f in text.faces if f.material_index == 0 or f.normal.x < 0.9], context="FACES")
    bmesh.ops.remove_doubles(text, verts=text.verts[:], dist=1e-4)
    bmesh.ops.dissolve_limit(text, angle_limit=math.radians(5.0), verts=text.verts[:], edges=text.edges[:])
    bmesh.ops.triangulate(text, faces=text.faces[:])
    text.verts.index_update()
    letters = ([v.co.copy() for v in text.verts], [[v.index for v in f.verts] for f in text.faces],
               [to_uv(v.co) for f in text.faces for v in f.verts])
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index == 1], context="FACES")
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-4)
    # modyfikator z grupą wierzchołków upraszcza sam uchwyt; UV i warstwa `nrm` przechodzą razem z siatką
    ratio = 1.0 - HANDLE_CUT / len(bm.faces)
    bm.to_mesh(me)
    group = ob.vertex_groups.new(name="uchwyt")
    group.add([v.index for v in me.vertices if v.co.z > HANDLE_Z], 1.0, "REPLACE")
    dec = ob.modifiers.new("uchwyt", "DECIMATE")
    dec.ratio, dec.vertex_group, dec.use_collapse_triangulate = ratio, group.name, True
    bm = bmesh.new()
    bm.from_mesh(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh())
    bpy.data.objects.remove(ob)
    return bm, letters


def cross_uv(bm, uvl):
    """Odwzorowanie napisu (ściana boczna, współrzędne y–z) na wycinek trójkąta w środku czerwonego krzyża z frontu."""
    tree = BVHTree.FromBMesh(bm)
    hit = tree.ray_cast(Vector((0.0, -6.0, 4.6)), Vector((0.0, 1.0, 0.0)))
    bm.faces.ensure_lookup_table()
    f = bm.faces[hit[2]]
    uv = [lp[uvl].uv.copy() for lp in f.loops]
    mid = (uv[0] + uv[1] + uv[2]) / 3.0
    span = min((p - mid).length for p in uv)
    return lambda co: tuple(mid + Vector((co.y, co.z - 4.21)) * (span * 0.12))


def half(bm, upper):
    """Część skorupy nad albo pod szczeliną oraz obrysy cięcia."""
    b = bm.copy()
    bmesh.ops.bisect_plane(b, geom=b.verts[:] + b.edges[:] + b.faces[:], dist=1e-5, plane_co=(0, 0, SEAM), plane_no=(0, 0, 1),
                           clear_outer=not upper, clear_inner=upper)
    nxt = {}
    for e in b.edges:
        if e.is_boundary and all(abs(v.co.z - SEAM) < 1e-4 for v in e.verts):
            for v in e.verts:
                nxt.setdefault(v, []).append(e.other_vert(v))
    if any(len(n) != 2 for n in nxt.values()):
        raise SystemExit("cięcie nie jest zamkniętym obrysem — zmień SEAM")
    start = min(nxt, key=lambda v: (v.co.x, v.co.y))
    loop, prev, cur = [start], None, start
    while True:
        a, c = nxt[cur]
        prev, cur = cur, (a if a is not prev else c)
        if cur is start:
            break
        loop.append(cur)
    if len(loop) != len(nxt):
        raise SystemExit("cięcie ma więcej niż jeden obrys — zmień SEAM")
    return b, [(v.co.x, v.co.y) for v in loop]


def add_shell(part, b):
    uvl, nl = b.loops.layers.uv.active, b.loops.layers.float_vector["nrm"]
    bmesh.ops.triangulate(b, faces=[f for f in b.faces if len(f.verts) > 3])
    b.verts.index_update()
    part.add([v.co for v in b.verts], [[v.index for v in f.verts] for f in b.faces], SHELL, shade=False,
             nrm=[lp[nl].copy() for f in b.faces for lp in f.loops], uvs=[tuple(lp[uvl].uv) for f in b.faces for lp in f.loops])


def add_rim(part, outer, inner, up):
    """Krawędź blachy: pierścień między obrysem skorupy a obrysem wnętrza (z przekrojem zatrzasków)."""
    pts = [Vector((x, y, SEAM)) for x, y in outer + inner]
    tris = tessellate_polygon([pts[:len(outer)], pts[len(outer):]])
    faces = []
    for t in tris:
        a, b, c = (pts[i] for i in t)
        area = (b - a).cross(c - a).z
        if abs(area) > 1e-7:
            faces.append(list(t) if (area > 0.0) == up else list(t)[::-1])
    start = len(part.cols)
    part.add(pts, faces, INNER, shade=False)
    for k, i in enumerate((i for f in faces for i in f), start):
        if pts[i].y < LATCH_Y:                   # przekrój zatrzasków to goła blacha, ciemniejsza od emalii
            part.cols[k] = (0.4, 0.4, 0.42, 1.0)


def add_lining(part, tree, rim, deep, z, r):
    """Wykładzina od krawędzi do dna (albo sufitu wieka); normalne do środka, każdy punkt po wewnętrznej stronie skorupy."""
    inner = rounded_rect(*rim, r)
    rings = [[(x, y, SEAM) for x, y in inner], [(x, y, z) for x, y in rounded_rect(*deep, r)]]
    for ring in rings:
        for p in ring:
            hit = tree.find_nearest(Vector(p))
            if (Vector(p) - hit[0]).dot(hit[1]) > 0.0 or hit[3] < CLEAR:
                raise SystemExit("wykładzina wychodzi przez skorupę przy %s (odstęp %.3f)" % (tuple(round(c, 2) for c in p), hit[3]))
    verts, faces = loft(rings)                   # pierścienie z góry na dół: ściany patrzą do środka, dno w górę
    if z > SEAM:
        faces = [f[::-1] for f in faces]         # wieko: z dołu do góry, sufit w dół
    part.add(verts, faces, INNER, shade=z < SEAM)
    return inner


# ── wyposażenie ──────────────────────────────────────────────────────────
def roll(part, r, length, xf, both=False, n=13):
    """Rolka bandaża: ściętą krawędź i zagłębiony rdzeń widać na czole, warstwy zaznacza kolor pierścieni."""
    h = length * 0.5
    verts, faces = lathe([(r, -h), (r, h - 0.1), (r - 0.1, h)], n, both, False)
    part.add(verts, faces, CLOTH, xf=xf)
    for s in ((1.0, -1.0) if both else (1.0,)):
        m = xf if s > 0.0 else xf @ Matrix.Rotation(math.pi, 4, "X")
        for prof, tint in (([(r - 0.1, h), (r * 0.62, h - 0.03)], (0.86, 0.85, 0.82)), ([(r * 0.62, h - 0.03), (r * 0.26, h - 0.1)], (0.70, 0.68, 0.64)),
                           ([(r * 0.26, h - 0.1), (r * 0.2, h - 0.6)], (0.30, 0.29, 0.27))):
            verts, faces = lathe(prof, n, False, tint[0] < 0.5)
            part.add(verts, faces, CLOTH, tint, m)


def packet(part, w, d, h, xf, tint):
    """Miękka koperta albo saszetka stojąca na dnie: pełna w środku, z płasko zgrzaną górą."""
    rings = []
    for z, kw, kd in ((0.0, 0.94, 0.7), (h * 0.35, 1.0, 1.0), (h * 0.78, 0.99, 0.75), (h * 0.9, 0.97, 0.16), (h, 0.97, 0.12)):
        rings.append([(x, y, z) for x, y in rounded_rect(w * kw * 0.5, -d * kd * 0.5, d * kd * 0.5, d * kd * 0.35, 1)])
    verts, faces = loft(rings)
    part.add(verts, faces, CLOTH, tint, xf)


def bottle(part, x, y, z, r, h, turn):
    n = 10
    xf = Matrix.Translation((x, y, z)) @ Matrix.Rotation(turn, 4, "Z")
    verts, faces = lathe([(r, 0.0), (r, h * 0.68), (r * 0.82, h * 0.77), (r * 0.42, h * 0.82), (r * 0.42, h * 0.86)], n, False, False)
    part.add(verts, faces, DARK, xf=xf, shade=False)
    verts, faces = lathe([(r + 0.03, h * 0.22), (r + 0.03, h * 0.56), (r - 0.01, h * 0.575)], n, False, False)
    part.add(verts, faces, CLOTH, PAPER, xf)
    verts, faces = lathe([(r * 0.54, h * 0.835), (r * 0.54, h * 0.97), (r * 0.44, h)], n, True, True)
    part.add(verts, faces, INNER, STEEL, xf)


def build_contents():
    p = Part("MedkitContents")
    add = lambda vf, mat, tint=WHITE, xf=None: p.add(*vf, mat, tint, xf)
    at = lambda x, y, z, rx=0.0, rz=0.0: Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(rz), 4, "Z") @ Matrix.Rotation(math.radians(rx), 4, "X")
    add(box(1.05, 1.17, -2.62, 3.46, FLOOR_Z, 7.1), INNER)                                    # przegroda, końce schowane w wykładzinie
    # lewa komora: rolka na złożonej gazie, dwie rolki stojące, saszetka
    add(box(-6.4, -2.3, -2.4, 0.15, FLOOR_Z, 5.5), CLOTH, (0.9, 0.9, 0.88))
    roll(p, 1.4, 4.0, Matrix.Translation((-4.35, -1.1, 6.9)) @ Matrix.Rotation(math.radians(90.0), 4, "Y"), True)
    roll(p, 1.45, 4.0, at(-5.1, 1.85, FLOOR_Z + 2.0, rz=11.0))
    roll(p, 1.3, 4.35, at(-2.1, 1.9, FLOOR_Z + 2.175))
    packet(p, 2.7, 1.3, 4.7, at(-0.55, -1.35, FLOOR_Z, rx=5.0, rz=-6.0), OLIVE)
    # prawa komora: opatrunki ustawione jak w kartotece, za nimi kartonik, z boku butelki
    for y, h, rx, rz, tint in ((-1.75, 3.9, 4.0, 2.0, WHITE), (-0.75, 4.4, 5.0, -2.0, PAPER), (0.25, 4.15, 3.0, 1.0, WHITE), (1.2, 4.75, 4.0, -1.0, OLIVE)):
        packet(p, 3.3, 0.95, h, at(2.95, y, FLOOR_Z, rx, rz), tint)
    add(box(1.35, 4.5, 2.05, 3.2, FLOOR_Z, 8.05), CLOTH, PAPER)
    bottle(p, 5.75, -1.45, FLOOR_Z, 0.95, 4.3, 0.2)
    bottle(p, 5.75, 0.95, FLOOR_Z, 0.95, 4.3, 0.5)
    return p


def add_lid_kit(p):
    """Wnętrze wieka przed otwarciem: sufit patrzy w dół, przednia krawędź wieka (−y) po otwarciu jest u góry."""
    z = CEIL_Z
    add = lambda vf, mat, tint=WHITE: p.add(*vf, mat, tint, shade=False)
    # karta z krzyżem i linijkami tekstu
    x0, x1, y0, y1 = -5.9, -1.3, -1.75, 2.55
    add(flat([rect(x0, x1, y0, y1)], z - 0.05), CLOTH)
    c, a, b = (-4.75, -0.65), 0.24, 0.72
    add(flat([rect(c[0] - a, c[0] + a, c[1] - b, c[1] + b), rect(c[0] - b, c[0] - a, c[1] - a, c[1] + a),
              rect(c[0] + a, c[0] + b, c[1] - a, c[1] + a)], z - 0.09), CLOTH, RED)
    lines = [(-3.7, -1.7, -1.2), (-3.7, -2.1, -0.7), (-3.7, -1.9, -0.2), (-5.5, -1.7, 0.6), (-5.5, -2.3, 1.1), (-5.5, -1.9, 1.6), (-5.5, -3.1, 2.1)]
    add(flat([rect(a0, a1, y - 0.09, y + 0.09) for a0, a1, y in lines], z - 0.09), CLOTH, INK)
    # ampułki pod gumowym paskiem
    r, xs = 0.33, [0.75 + 1.1 * i for i in range(5)]
    for x in xs:
        verts, faces = lathe([(r, -1.45), (r, 0.75), (r * 0.4, 1.05), (r * 0.36, 1.5)], 6, True, True)
        # oś ampułki wzdłuż y, szyjka ku −y (po otwarciu w górę)
        p.add(verts, faces, DARK, xf=Matrix.Translation((x, 0.4, z - r - 0.02)) @ Matrix.Rotation(math.radians(90.0), 4, "X"), shade=False)
    prof = [(xs[0] - 0.75, 0.05)]
    for x in xs:
        prof += [(x - 0.42, 0.05), (x - 0.26, 2 * r + 0.07), (x + 0.26, 2 * r + 0.07), (x + 0.42, 0.05)]
    prof.append((xs[-1] + 0.75, 0.05))
    y0, y1, n = 0.35, 1.15, len(prof)
    verts = [(x, y0, z - w) for x, w in prof] + [(x, y1, z - w) for x, w in prof] + [(x, y0, z) for x, w in prof] + [(x, y1, z) for x, w in prof]
    faces = []
    for i in range(n - 1):
        faces.append([i, n + i, n + i + 1, i + 1])                       # wierzch paska (w dół)
        faces.append([2 * n + i, i, i + 1, 2 * n + i + 1])               # brzeg od frontu
        faces.append([n + i, 3 * n + i, 3 * n + i + 1, n + i + 1])       # brzeg od zawiasu
    p.add(verts, faces, CLOTH, OLIVE, shade=False)


def add_hinges(p):
    for x in (-4.2, 4.2):
        verts, faces = lathe([(0.17, -0.8), (0.17, 0.8)], 6, True, True)
        p.add(verts, faces, INNER, STEEL, Matrix.Translation((x, HINGE.y, HINGE.z)) @ Matrix.Rotation(math.radians(90.0), 4, "Y"), shade=False, smooth=70.0)
        p.add(*box(x - 0.8, x + 0.8, 3.45, 3.72, SEAM - 1.0, SEAM - 0.05, True), INNER, STEEL, shade=False)      # skrzydełko na korpusie


def make_materials():
    out = []
    for name, col, rough, metal in MATERIALS:
        m = bpy.data.materials.new(name)
        m.use_backface_culling = True            # bez tego eksport ustawia doubleSided
        nt = m.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        bsdf.inputs["Base Color"].default_value = (*col, 1.0)
        bsdf.inputs["Roughness"].default_value = rough
        bsdf.inputs["Metallic"].default_value = metal
        m.diffuse_color = (*col, 1.0)
        if name != "medkit_shell":
            # kolor wierzchołków × kolor materiału: w glTF COLOR_0 i baseColorFactor
            vc = nt.nodes.new("ShaderNodeVertexColor")
            vc.layer_name = "Col"
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type, mix.blend_type = "RGBA", "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            sock = [s for s in mix.inputs if s.type == "RGBA"]
            sock[1].default_value = (*col, 1.0)
            nt.links.new(vc.outputs["Color"], sock[0])
            nt.links.new(next(s for s in mix.outputs if s.type == "RGBA"), bsdf.inputs["Base Color"])
        out.append(m)
    return out


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm, letters = load_shell()
    tree = BVHTree.FromBMesh(bm)
    body, lid = Part("MedkitBox"), Part("MedkitLid")

    b, outline = half(bm, False)
    add_shell(body, b)
    verts, faces, uvs = letters
    body.add(verts, faces, SHELL, uvs=uvs, shade=False)
    add_rim(body, outline, add_lining(body, tree, RIM, FLOOR, FLOOR_Z, 0.6), True)
    add_hinges(body)

    b, outline = half(bm, True)
    add_shell(lid, b)
    add_rim(lid, outline, add_lining(lid, tree, RIM, CEIL, CEIL_Z, 0.6), False)
    add_lid_kit(lid)
    lid.transform(Matrix.Translation(HINGE) @ Matrix.Rotation(math.radians(-OPEN_DEG), 4, "X") @ Matrix.Translation(-HINGE))

    for o in list(bpy.data.materials):
        bpy.data.materials.remove(o)
    for im in list(bpy.data.images):
        bpy.data.images.remove(im)
    mats = make_materials()
    total = 0
    for p in (body, lid, build_contents()):
        ob = p.build(mats)
        tris = sum(len(f) - 2 for f in p.faces)
        total += tris
        print("%-15s %5d trójkątów, x %.2f..%.2f, y %.2f..%.2f, z %.2f..%.2f" % (ob.name, tris, *(
            fn(v[i] for v in p.verts) for i in range(3) for fn in (min, max))))
    print("razem %d trójkątów" % total)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_yup=True, export_apply=False, export_animations=False, export_skins=False,
                              export_morph=False, export_vertex_color="MATERIAL", export_all_vertex_colors=False)
    print("zapisano", OUT)


main()
