"""Drezyna 3D z brył (zamiast modeli z Tripo): korpus z latarnią, dźwignia i koło — `prototype/art/items3d/handcar*.glb`.

Uruchomienie (z korzenia repo):
    blender -b --factory-startup -P prototype/tools/handcar3d.py -- [--only=body,lever,wheel] [--tex=1024] [--preview=KATALOG] [--out=KATALOG]

Dlaczego bryły, a nie generator: gra wymaga pokładu 7,2 × 0,63 m (dla czterech graczy), na wysokości peronu (`DECK_TOP`), z przegubem
dźwigni, latarnią i kołami w ustalonych punktach. Model z Tripo (wózek bagażowy) trzeba było ściskać i ciąć — atlas 1024² na 18 m²
dawał ok. 130 tekseli na metr, rozciągniętych do 3×, a w zbliżeniach shorta (do 790 px ekranu na metr) wychodziło rozmycie.
Tu każda deska, ceownik i śruba to osobna bryła z fazowaniem, a tekstury CC0 z Poly Haven (`art_src/world/polyhaven/tex/`:
`rough_wood` na drewno, `rusty_metal_04` na stal) powtarzają się w skali metrycznej (UV rzutowane pudełkowo w metrach), więc
gęstość tekseli nie zależy od wielkości bryły: drewno ok. 1700, stal ok. 1000 tekseli na metr przy teksturach 1024 px.

Układ jak w `prep_items3d.py`: jednostka = 1 piksel świata gry, X wzdłuż toru, front ku −Y Blendera (= +Z w Godocie, ku kamerze),
Z w górę. Wymiary z `handcar.gd` i `view3d.gd` (czytane ze źródła), więc model zgadza się z symulacją 2D:
  * korpus — początek w środku długości, z = 0 na wysokości spodu korpusu (`handcar.gd`: sprite korpusu 2 px nad torem), y = 0 w osi
    `TRACK_ZC`; deski leżą między kołami obu szyn (koła są wyższe od pokładu: bliższe widać w całości, dalsze nad deskami);
  * dźwignia — początek w osi przegubu (`LEVER_PIVOT`), trzony rączek kończą się tulejami w punkcie `GRIP` (drążki dokłada view3d.gd);
  * koło — początek w osi, y = 0 w środku bieżni, obrzeże po wewnętrznej stronie toru (+Y); koło dalszej szyny (`RAIL_Z[1]`)
    view3d.gd obraca o 180° wokół pionu (handcar.gd meta `rail`).
"""
import math
import os
import random
import re
import sys
import tempfile

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "art_src", "world", "polyhaven", "tex")
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OPT = dict(a[2:].split("=", 1) for a in argv if a.startswith("--") and "=" in a)
ONLY = set(OPT["only"].split(",")) if "only" in OPT else {"body", "lever", "wheel"}
TEX = int(OPT.get("tex", "1024"))
PREVIEW = OPT.get("preview", "")
OUT = OPT.get("out", os.path.join(ROOT, "prototype", "art", "items3d"))      # --out=KATALOG: próbny wynik poza grą

PX = 1.8 / 22.0                                  # m na piksel świata (Level3D.PX)


def _gd_consts(path, extra=None):
    """Stałe `const NAME := wyrażenie` ze skryptu GDScript (liczby, Vector2, listy) — model ma się zgadzać z symulacją."""
    env = {"Vector2": lambda a, b: (a, b), "PX": PX}
    env.update(extra or {})
    out = {}
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^const (\w+)\s*:?=\s*([^#]+?)\s*(##.*)?$", line.rstrip())
            if not m:
                continue
            try:
                out[m.group(1)] = eval(m.group(2), {"__builtins__": {}}, {**env, **out})
            except Exception:
                pass
    return out


HC = _gd_consts(os.path.join(ROOT, "prototype", "scripts", "handcar.gd"))
V3 = _gd_consts(os.path.join(ROOT, "prototype", "scripts", "view3d.gd"))
HALF_W = HC["HALF_W"] * PX                       # 3,6 m: połowa długości pokładu
DECK_TOP = HC["DECK_TOP"] * PX                   # 0,438 m: góra pokładu nad torem (= peron)
BODY_Z = 2.0 * PX                                # spód korpusu nad torem (handcar.gd `body.position`)
PIVOT_Z = -HC["LEVER_PIVOT"][1] * PX             # 1,227 m: oś przegubu dźwigni nad torem
GRIP_X, GRIP_Z = HC["GRIP"][0] * PX, -HC["GRIP"][1] * PX      # drążek rączki względem przegubu
LANTERN_X, LANTERN_Z = HC["LANTERN"][0] * PX, -HC["LANTERN"][1] * PX
WHEEL_R = HC["WHEEL_R"] * PX                     # promień bieżni
WHEEL_X = (HC["HALF_W"] - 13.0) * PX             # koła: handcar.gd `_setup_hd` (±(HALF_W − 13) px)
RAIL_H = V3["RAIL_H"]                            # m: główka szyny nad dnem koryta
WHEEL_Y = -(V3["RAIL_Z"][0] - V3["TRACK_ZC"])    # bliższa szyna względem osi toru (Blender y, front ku −Y)
WHEEL_Y2 = -(V3["RAIL_Z"][1] - V3["TRACK_ZC"])   # dalsza szyna
AXLE_Z = RAIL_H + WHEEL_R                        # oś koła nad torem
FLANGE_R = WHEEL_R + 0.025                       # obrzeże
TREAD_HW = 0.03                                  # pół szerokości bieżni

# pokład (m, nad torem / w głąb): deski między obrzeżami kół bliższej i dalszej szyny
PLANK_T = 0.045
Z_PLANK = DECK_TOP - PLANK_T
SILL_H = 0.09
Z_SILL = Z_PLANK - SILL_H
Y_DECK_F = WHEEL_Y + TREAD_HW + 0.025 + 0.01     # deski: 1 cm za obrzeżem koła
Y_DECK_B = WHEEL_Y2 - TREAD_HW - 0.025 - 0.01    # deski: 1 cm przed obrzeżem koła dalszej szyny
Y_SILL_F, Y_SILL_B = Y_DECK_F + 0.015, Y_DECK_B - 0.015
END_T = 0.12                                     # belki czołowe na końcach pokładu

random.seed(87)


# ------------------------------------------------------------------ materiały

def _gltf_out():
    g = bpy.data.node_groups.get("glTF Material Output")
    if g is None:
        g = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        g.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    return g


_IMG = {}


def _img(tid, kind):
    """Tekstura Poly Haven zmniejszona do TEX (zapis do pliku tymczasowego — eksporter bierze plik, nie piksele z pamięci)."""
    key = (tid, kind)
    if key in _IMG:
        return _IMG[key]
    src = os.path.join(SRC, tid, "%s_%s_2k.jpg" % (tid, kind))
    im = bpy.data.images.load(src)
    if im.size[0] > TEX:
        im.scale(TEX, TEX)
        tdir = os.path.join(tempfile.gettempdir(), "handcar3d_%d" % TEX)
        os.makedirs(tdir, exist_ok=True)
        tmp = os.path.join(tdir, "%s_%s.jpg" % (tid, kind))           # nazwa pliku = nazwa tekstury wyciąganej przez Godota
        im.filepath_raw = tmp
        im.file_format = "JPEG"
        bpy.context.scene.render.image_settings.quality = 92
        im.save()
        bpy.data.images.remove(im)
        im = bpy.data.images.load(tmp)
    im.name = "%s_%s" % (tid, kind)
    im.colorspace_settings.name = "sRGB" if kind == "diff" else "Non-Color"
    _IMG[key] = im
    return im


def mat_pbr(name, tid, tint):
    """Materiał z teksturami kafelkowymi: kolor × `tint` (glTF baseColorFactor), ARM (okluzja, chropowatość, metal), normalne."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    diff = nt.nodes.new("ShaderNodeTexImage")
    diff.image = _img(tid, "diff")
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    nt.links.new(diff.outputs["Color"], mix.inputs["A"])
    mix.inputs["B"].default_value = (tint[0], tint[1], tint[2], 1.0)
    nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    arm = nt.nodes.new("ShaderNodeTexImage")
    arm.image = _img(tid, "arm")
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(arm.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    go = nt.nodes.new("ShaderNodeGroup")
    go.node_tree = _gltf_out()
    nt.links.new(sep.outputs["Red"], go.inputs["Occlusion"])
    nrm = nt.nodes.new("ShaderNodeTexImage")
    nrm.image = _img(tid, "nor_gl")
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def mat_flat(name, color, rough, metal):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    return m


MAT = {}


def mats():
    if not MAT:
        MAT["wood_a"] = mat_pbr("wood_a", "rough_wood", (0.92, 0.86, 0.78))
        MAT["wood_b"] = mat_pbr("wood_b", "rough_wood", (0.80, 0.74, 0.66))
        MAT["steel"] = mat_pbr("steel", "rusty_metal_04", (0.62, 0.62, 0.64))
        MAT["iron"] = mat_pbr("iron", "rusty_metal_04", (0.42, 0.40, 0.38))
        MAT["tread"] = mat_flat("tread", (0.38, 0.37, 0.36), 0.42, 0.85)       # bieżnia i obrzeże wytarte o szynę do gołej stali
        MAT["glass"] = mat_flat("glass", (0.62, 0.42, 0.16), 0.05, 0.0)
    return MAT


# ------------------------------------------------------------------ bryły

class Part:
    """Bryła w metrach (bmesh) + materiał + rzutowanie UV: `tile` m na powtórzenie tekstury, `grain` = oś świata wzdłuż słojów (v)."""

    def __init__(self, bm, mat, tile=1.0, grain=None, smooth=35.0):
        self.bm, self.mat, self.tile, self.grain, self.smooth = bm, mat, tile, grain, smooth


def _bm_box(x0, x1, y0, y1, z0, z1, bevel=0.0, segs=1):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((x0 + (v.co.x + 0.5) * (x1 - x0), y0 + (v.co.y + 0.5) * (y1 - y0), z0 + (v.co.z + 0.5) * (z1 - z0)))
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.verts[:] + bm.edges[:], offset=bevel, segments=segs, affect="EDGES", profile=0.5, clamp_overlap=True)
    return bm


def box(mat, x0, x1, y0, y1, z0, z1, bevel=0.0, segs=1, **kw):
    return Part(_bm_box(x0, x1, y0, y1, z0, z1, bevel, segs), mat, **kw)


def _xf(bm, m):
    bmesh.ops.transform(bm, matrix=m, verts=bm.verts)


def cyl(mat, p0, p1, r, segs=16, r2=None, bevel=0.0, **kw):
    """Walec (stożek przy `r2`) od p0 do p1."""
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r if r2 is None else r2, depth=d.length)
    if bevel > 0.0:
        rim = [e for e in bm.edges if len(e.link_faces) == 2 and abs(e.link_faces[0].normal.dot(e.link_faces[1].normal)) < 0.5]
        bmesh.ops.bevel(bm, geom=rim, offset=bevel, segments=1, affect="EDGES", profile=0.5, clamp_overlap=True)
    rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
    _xf(bm, Matrix.Translation((p0 + p1) * 0.5) @ rot)
    return Part(bm, mat, **kw)


def bar(mat, p0, p1, w, d, bevel=0.003, **kw):
    """Płaskownik z p0 do p1 w płaszczyźnie XZ: szerokość `w` (w płaszczyźnie), grubość `d` (w głąb, y)."""
    p0, p1 = Vector(p0), Vector(p1)
    ax = p1 - p0
    L = ax.length
    bm = _bm_box(-L * 0.5, L * 0.5, -d * 0.5, d * 0.5, -w * 0.5, w * 0.5, bevel)
    a = math.atan2(ax.z, ax.x)
    _xf(bm, Matrix.Translation((p0 + p1) * 0.5) @ Matrix.Rotation(-a, 4, "Y"))
    return Part(bm, mat, **kw)


def prism(mat, poly_xz, y0, y1, bevel=0.003, **kw):
    """Wielokąt w płaszczyźnie XZ wyciągnięty w głąb od y0 do y1 (np. zwężający się płaskownik dźwigni)."""
    bm = bmesh.new()
    a = [bm.verts.new((x, y0, z)) for x, z in poly_xz]
    b = [bm.verts.new((x, y1, z)) for x, z in poly_xz]
    n = len(poly_xz)
    bm.faces.new(a[::-1])
    bm.faces.new(b)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=bm.verts[:] + bm.edges[:], offset=bevel, segments=1, affect="EDGES", profile=0.5, clamp_overlap=True)
    return Part(bm, mat, **kw)


def lathe(mat_of, prof_ry, segs=48, **kw):
    """Bryła obrotowa wokół osi Y z zamkniętego profilu (r, y); `mat_of(i)` — materiał i-tego odcinka profilu."""
    bm = bmesh.new()
    n = len(prof_ry)
    ring = []
    for k in range(segs):
        a = 2.0 * math.pi * k / segs
        ring.append([bm.verts.new((r * math.cos(a), y, r * math.sin(a))) for r, y in prof_ry])
    mats_used = []
    for k in range(segs):
        r0, r1 = ring[k], ring[(k + 1) % segs]
        for i in range(n):
            j = (i + 1) % n
            f = bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
            f.material_index = i
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    p = Part(bm, None, **kw)
    p.mat_of = mat_of
    p.nseg = n
    return p


def hexhead(mat, c, axis, r, h, **kw):
    c, axis = Vector(c), Vector(axis).normalized()
    return cyl(mat, c, c + axis * h, r, segs=6, **kw)


# ------------------------------------------------------------------ UV i składanie

def _uv(bm, part, off):
    uvl = bm.loops.layers.uv.verify()
    t = part.tile
    for f in bm.faces:
        n = f.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for lp in f.loops:
            c = lp.vert.co
            if part.grain is None:
                u, v = [(c.y, c.z), (c.x, c.z), (c.x, c.y)][ax]
            else:
                g = part.grain                                   # oś słojów → v
                others = [i for i in range(3) if i != ax]
                if g in others:
                    other = [i for i in others if i != g][0]
                    u, v = c[other], c[g]
                else:                                            # czoło deski (słoje w głąb ściany)
                    u, v = c[others[0]], c[others[1]]
            lp[uvl].uv = (u / t + off[0], v / t + off[1])


def build(name, parts):
    """Składa bryły w jeden obiekt (jedna siatka, powierzchnie wg materiałów)."""
    me = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(obj)
    allm = []
    out = bmesh.new()
    for p in parts:
        off = (random.random(), random.random())
        _uv(p.bm, p, off)
        if getattr(p, "mat_of", None) is not None:
            idx = []
            for i in range(p.nseg):
                m = p.mat_of(i)
                if m not in allm:
                    allm.append(m)
                idx.append(allm.index(m))
            for f in p.bm.faces:
                f.material_index = idx[f.material_index]
        else:
            if p.mat not in allm:
                allm.append(p.mat)
            mi = allm.index(p.mat)
            for f in p.bm.faces:
                f.material_index = mi
        tmp = bpy.data.meshes.new("tmp")
        p.bm.to_mesh(tmp)
        p.bm.free()
        out.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    out.to_mesh(me)
    out.free()
    for m in allm:
        me.materials.append(m)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35.0))
    obj.select_set(False)
    return obj


# ------------------------------------------------------------------ korpus

def body():
    M = mats()
    P = []
    zt = DECK_TOP
    x_in = HALF_W - END_T
    # deski poprzeczne (słoje w głąb, y): różne szerokości, minimalne przechyły i nierówności
    n = int(round(2.0 * x_in / 0.155))
    pitch = 2.0 * x_in / n
    tops = []
    for i in range(n):
        xc = -x_in + pitch * (i + 0.5)
        w = pitch - 0.014 + random.uniform(-0.006, 0.004)
        dz = random.uniform(-0.002, 0.002)
        y0 = Y_DECK_F + random.uniform(0.0, 0.008)
        y1 = Y_DECK_B - random.uniform(0.0, 0.008)
        p = box(M["wood_a"] if random.random() < 0.6 else M["wood_b"], xc - w * 0.5, xc + w * 0.5, y0, y1, Z_PLANK + dz, zt + dz,
                bevel=0.005, segs=2, tile=0.6, grain=1)
        _xf(p.bm, Matrix.Translation((xc, 0, zt)) @ Matrix.Rotation(random.uniform(-0.004, 0.004), 4, "Y") @ Matrix.Translation((-xc, 0, -zt)))
        P.append(p)
        tops.append((xc, w, zt + dz))
    # belki czołowe (drewno, słoje w głąb)
    for s in (-1.0, 1.0):
        P.append(box(M["wood_b"], min(s * x_in, s * HALF_W), max(s * x_in, s * HALF_W), Y_DECK_F, Y_DECK_B, Z_SILL, zt,
                     bevel=0.008, segs=2, tile=0.6, grain=1))
        for zz in (Z_SILL + 0.035, zt - 0.035):                 # śruby zamkowe w czole belki
            for yy in (Y_DECK_F + 0.09, Y_DECK_B - 0.09):
                P.append(cyl(M["iron"], (s * HALF_W, yy, zz), (s * (HALF_W + 0.007), yy, zz), 0.016, segs=10, r2=0.011))
    # podłużnice: ceowniki (środnik pionowy, półki do środka pokładu)
    for y_web, inward in ((Y_SILL_F, 1.0), (Y_SILL_B, -1.0)):
        ya, yb = sorted((y_web, y_web + inward * 0.008))
        P.append(box(M["steel"], -x_in, x_in, ya, yb, Z_SILL, Z_PLANK, bevel=0.002))
        yc, yd = sorted((y_web, y_web + inward * 0.06))
        P.append(box(M["steel"], -x_in, x_in, yc, yd, Z_PLANK - 0.008, Z_PLANK, bevel=0.002))
        P.append(box(M["steel"], -x_in, x_in, yc, yd, Z_SILL, Z_SILL + 0.008, bevel=0.002))
    # poprzecznice pod deskami
    for xx in (-3.0, -1.75, -0.55, 0.55, 1.75, 3.0):
        P.append(box(M["steel"], xx - 0.025, xx + 0.025, Y_SILL_F + 0.06, Y_SILL_B - 0.06, Z_PLANK - 0.06, Z_PLANK, bevel=0.002))
    # śruby w środniku przedniej podłużnicy i gwoździe desek nad podłużnicami
    k = int((2.0 * x_in - 0.3) / 0.4)
    for i in range(k + 1):
        xx = -x_in + 0.15 + i * (2.0 * x_in - 0.3) / k
        P.append(hexhead(M["iron"], (xx, Y_SILL_F, Z_SILL + SILL_H * 0.5), (0, -1, 0), 0.011, 0.008))
    for xc, w, ztop in tops:
        for yy in (Y_SILL_F + 0.03, Y_SILL_B - 0.03):
            for dx in (-0.25 * w, 0.25 * w):
                P.append(cyl(M["iron"], (xc + dx, yy, ztop - 0.001), (xc + dx, yy, ztop + 0.0025), 0.0065, segs=8))
    # maźnice pod podłużnicami (oś koła przechodzi pod półką ceownika), widełki i pokrywy po obu stronach, oś od koła do koła
    for s in (-1.0, 1.0):
        xa = s * WHEEL_X
        for yc in (Y_SILL_F + 0.03, Y_SILL_B - 0.03):
            P.append(box(M["iron"], xa - 0.075, xa + 0.075, yc - 0.045, yc + 0.045, AXLE_Z - 0.06, Z_SILL, bevel=0.012, segs=2))
            P.append(box(M["iron"], xa - 0.105, xa + 0.105, yc - 0.05, yc + 0.05, Z_SILL - 0.01, Z_SILL, bevel=0.002))
            for dx in (-0.085, 0.085):
                P.append(hexhead(M["iron"], (xa + dx, yc - 0.05, Z_SILL - 0.005), (0, -1, 0), 0.009, 0.006))
        for y_web, out in ((Y_SILL_F, -1.0), (Y_SILL_B, 1.0)):
            ya, yb = sorted((y_web, y_web + out * 0.012))
            P.append(prism(M["steel"], [(xa - 0.20, Z_PLANK - 0.004), (xa + 0.20, Z_PLANK - 0.004), (xa + 0.11, AXLE_Z - 0.075),
                                        (xa - 0.11, AXLE_Z - 0.075)], ya, yb, bevel=0.003))   # widełki maźnicy na zewnątrz środnika
            for dx, zz in ((-0.15, Z_SILL + 0.045), (0.15, Z_SILL + 0.045), (-0.075, AXLE_Z - 0.045), (0.075, AXLE_Z - 0.045)):
                P.append(hexhead(M["iron"], (xa + dx, y_web + out * 0.012, zz), (0, out, 0), 0.011, 0.008))
            yc, yd = sorted((y_web + out * 0.012, y_web + out * 0.03))
            P.append(box(M["iron"], xa - 0.06, xa + 0.06, yc, yd, AXLE_Z - 0.05, AXLE_Z + 0.05, bevel=0.008))   # pokrywa maźnicy
        P.append(cyl(M["steel"], (xa, WHEEL_Y + 0.05, AXLE_Z), (xa, WHEEL_Y2 - 0.05, AXLE_Z), 0.03, segs=16))
    # wieża pompy: dwa kozły z płaskowników, łożyska i wałek przegubu
    zp = PIVOT_Z
    for yy in (-0.115, 0.115):
        for s in (-1.0, 1.0):
            P.append(bar(M["steel"], (s * 0.40, yy, zt + 0.006), (s * 0.05, yy, zp - 0.05), 0.05, 0.02))
            P.append(box(M["steel"], s * 0.40 - 0.07, s * 0.40 + 0.07, yy - 0.03, yy + 0.03, zt, zt + 0.012, bevel=0.002))
            for dx in (-0.045, 0.045):
                P.append(hexhead(M["iron"], (s * 0.40 + dx, yy, zt + 0.012), (0, 0, 1), 0.01, 0.007))
        P.append(bar(M["steel"], (-0.27, yy, zt + 0.3), (0.27, yy, zt + 0.3), 0.04, 0.016))
        P.append(bar(M["steel"], (-0.26, yy, zt + 0.3), (0.0, yy, zp - 0.12), 0.03, 0.014))
        P.append(bar(M["steel"], (0.26, yy, zt + 0.3), (0.0, yy, zp - 0.12), 0.03, 0.014))
        sy = 1.0 if yy > 0 else -1.0
        P.append(box(M["iron"], -0.075, 0.075, yy - 0.016, yy + 0.016, zp - 0.07, zp + 0.035, bevel=0.008))
        P.append(cyl(M["iron"], (0, yy - sy * 0.016, zp), (0, yy + sy * 0.03, zp), 0.052, segs=20, bevel=0.004))
    P.append(cyl(M["steel"], (0, -0.155, zp), (0, 0.155, zp), 0.02, segs=12))
    # latarnia na słupie przy lewym końcu
    xl = LANTERN_X
    zg = LANTERN_Z
    hz0 = zg - 0.21
    P.append(cyl(M["iron"], (xl, 0, zt), (xl, 0, zt + 0.014), 0.065, segs=16))
    P.append(cyl(M["steel"], (xl, 0, zt), (xl, 0, hz0 - 0.02), 0.022, segs=12))
    P.append(bar(M["steel"], (xl, 0.0, zt + 0.45), (xl - 0.22, 0.0, zt + 0.004), 0.03, 0.012))
    hz1 = zg + 0.19
    P.append(box(M["iron"], xl - 0.17, xl + 0.17, -0.145, 0.145, hz0 - 0.022, hz0, bevel=0.005))
    P.append(box(M["iron"], xl - 0.15, xl + 0.15, -0.12, 0.12, hz0, hz1, bevel=0.008, segs=2))
    for dx, dy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):                 # narożne listwy obudowy
        P.append(box(M["steel"], xl + dx * 0.15 - 0.014, xl + dx * 0.15 + 0.014, dy * 0.12 - 0.014, dy * 0.12 + 0.014,
                     hz0, hz1, bevel=0.004))
    roof = cyl(M["iron"], (0, 0, 0), (0, 0, 0.10), 0.23, segs=4, r2=0.07)
    _xf(roof.bm, Matrix.Translation((xl, 0, hz1)) @ Matrix.Rotation(math.radians(45.0), 4, "Z"))
    P.append(roof)
    P.append(cyl(M["iron"], (xl, 0, hz1 + 0.09), (xl, 0, hz1 + 0.16), 0.04, segs=12))
    P.append(cyl(M["iron"], (xl, 0, hz1 + 0.16), (xl, 0, hz1 + 0.21), 0.07, segs=12, r2=0.012))
    for dx in (-0.11, 0.11):                                             # kabłąk do noszenia
        P.append(box(M["steel"], xl + dx - 0.009, xl + dx + 0.009, -0.009, 0.009, hz1 + 0.01, hz1 + 0.24, bevel=0.003))
    P.append(box(M["steel"], xl - 0.119, xl + 0.119, -0.009, 0.009, hz1 + 0.225, hz1 + 0.242, bevel=0.003))
    P.append(cyl(M["iron"], (xl, -0.12, zg), (xl, -0.14, zg), 0.105, segs=24, bevel=0.003))       # oprawa soczewki
    P.append(cyl(M["glass"], (xl, -0.135, zg), (xl, -0.146, zg), 0.086, segs=24))                 # soczewka ku kamerze
    for s in (-1.0, 1.0):
        P.append(cyl(M["glass"], (xl + s * 0.15, 0, zg), (xl + s * 0.16, 0, zg), 0.055, segs=16))
    for p in P:                                                          # z = 0 na spodzie korpusu (2 px nad torem)
        _xf(p.bm, Matrix.Translation((0, 0, -BODY_Z)))
    return build("handcar", P)


# ------------------------------------------------------------------ dźwignia

def lever():
    M = mats()
    P = []
    L = GRIP_X + 0.065
    for y0, y1 in ((-0.05, -0.03), (0.03, 0.05)):                       # dwa zwężające się płaskowniki
        P.append(prism(M["steel"], [(-L, -0.045), (0.0, -0.08), (L, -0.045), (L, 0.045), (0.0, 0.08), (-L, 0.045)], y0, y1, bevel=0.003))
        for xx in (-1.0, -0.62, -0.22, 0.22, 0.62, 1.0):                # nity
            yy = y0 if y0 < 0 else y1
            sy = -1.0 if y0 < 0 else 1.0
            P.append(cyl(M["iron"], (xx, yy, 0.0), (xx, yy + sy * 0.005, 0.0), 0.009, segs=8, r2=0.006))
    for xx in (-1.0, -0.62, 0.62, 1.0):                                  # przekładki między płaskownikami
        hh = 0.08 - 0.035 * abs(xx) / L
        P.append(box(M["iron"], xx - 0.025, xx + 0.025, -0.03, 0.03, -hh + 0.008, hh - 0.008, bevel=0.003))
    P.append(cyl(M["iron"], (0, -0.09, 0), (0, 0.09, 0), 0.085, segs=24, bevel=0.005))            # piasta na wałku przegubu
    P.append(cyl(M["steel"], (0, -0.097, 0), (0, 0.097, 0), 0.034, segs=16))
    for s in (-1.0, 1.0):
        x = s * GRIP_X
        P.append(cyl(M["iron"], (x, 0, -0.05), (x, 0, 0.055), 0.036, segs=16, bevel=0.004))       # gniazdo trzonu w końcu belki
        P.append(cyl(M["steel"], (x, 0, 0.05), (x, 0, GRIP_Z - 0.035), 0.022, segs=12))           # trzon rączki
        P.append(cyl(M["iron"], (x, -0.07, GRIP_Z), (x, 0.07, GRIP_Z), 0.044, segs=16, bevel=0.004))   # tuleja drążka (view3d.gd)
        P.append(cyl(M["iron"], (x, 0, GRIP_Z - 0.06), (x, 0, GRIP_Z - 0.03), 0.03, segs=12))
    return build("handcar_lever", P)


# ------------------------------------------------------------------ koło

def wheel():
    M = mats()
    P = []
    r_in = WHEEL_R - 0.035
    # profil (r, y): czoło zewnętrzne (ku kamerze, −y), bieżnia, obrzeże po stronie toru (+y), wnętrze wieńca
    prof = [(r_in, -TREAD_HW + 0.004), (WHEEL_R - 0.006, -TREAD_HW), (WHEEL_R, -TREAD_HW + 0.006), (WHEEL_R, TREAD_HW),
            (WHEEL_R + 0.012, TREAD_HW + 0.006), (FLANGE_R, TREAD_HW + 0.014), (FLANGE_R - 0.002, TREAD_HW + 0.024),
            (r_in + 0.01, TREAD_HW + 0.026), (r_in, TREAD_HW + 0.02)]
    polish = {1, 2, 3, 4}                                                 # fazka, bieżnia i bok obrzeża (styk z szyną)
    P.append(lathe(lambda i: M["tread"] if i in polish else M["iron"], prof, segs=56))
    P.append(cyl(M["iron"], (0, -0.055, 0), (0, 0.06, 0), 0.062, segs=24, bevel=0.006))            # piasta
    P.append(hexhead(M["iron"], (0, -0.055, 0), (0, -1, 0), 0.034, 0.016))                       # nakrętka osi
    P.append(cyl(M["steel"], (0, -0.071, 0), (0, -0.079, 0), 0.02, segs=12))
    P.append(cyl(M["steel"], (0, 0.06, 0), (0, 0.075, 0), 0.03, segs=16))
    for i in range(6):                                                    # sześć szprych (handcar.gd WHEEL_W_MAX liczy z sześcioma)
        a = 2.0 * math.pi * i / 6.0 + math.pi / 6.0
        d = Vector((math.cos(a), 0.0, math.sin(a)))
        p = cyl(M["iron"], d * 0.05 + Vector((0, -0.01, 0)), d * (r_in + 0.008), 0.017, segs=10)
        # przekrój owalny: spłaszczenie w głąb (y)
        c = d * ((0.05 + r_in) * 0.5)
        _xf(p.bm, Matrix.Translation(c) @ Matrix.Diagonal((1.0, 0.65, 1.0, 1.0)) @ Matrix.Translation(-c))
        P.append(p)
    return build("handcar_wheel", P)


# ------------------------------------------------------------------ eksport i podgląd

def export(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    obj.scale = (1.0 / PX,) * 3
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_image_format="JPEG", export_jpeg_quality=90, export_animations=False)
    me = obj.data
    me.calc_loop_triangles()
    lo = [min(v.co[i] for v in me.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in me.vertices) for i in range(3)]
    print("HANDCAR3D", os.path.basename(path), "tris", len(me.loop_triangles), "bbox px",
          [round(a, 2) for a in lo], [round(b, 2) for b in hi], "materials", [m.name for m in me.materials])
    obj.scale = (PX,) * 3                                                  # z powrotem w metry (podgląd)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)


def preview(objs, out_dir):
    """Podgląd zestawu (EEVEE, kamera 3/4 i z boku jak w grze) — tylko kształt; w grze cieniuje go shader Godota."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 1600, 900
    world = bpy.data.worlds.new("w")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.06, 0.07, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    sc.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.0
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    sc.collection.objects.link(sun)
    fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "AREA"))
    fill.data.energy = 400.0
    fill.data.size = 3.0
    fill.location = (2.5, -4.0, 2.5)
    sc.collection.objects.link(fill)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    os.makedirs(out_dir, exist_ok=True)

    def look(loc, at, lens, name):
        cam.location = loc
        d = Vector(at) - Vector(loc)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens
        sc.render.filepath = os.path.join(out_dir, name)
        bpy.ops.render.render(write_still=True)

    look((-5.2, -5.6, 2.6), (-0.6, 0.0, 0.55), 30, "hc3d_34.png")
    look((0.0, -9.0, 1.3), (0.0, 0.0, 0.75), 45, "hc3d_side.png")
    look((2.4, -1.3, 0.62), (2.55, -0.2, 0.15), 35, "hc3d_wheel.png")
    look((-2.1, -1.9, 2.2), (-3.2, 0.0, 1.9), 40, "hc3d_lantern.png")
    look((0.9, -1.5, 1.25), (0.0, 0.0, 0.9), 35, "hc3d_pump.png")


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    built = {}
    if "body" in ONLY:
        built["body"] = body()
        export(built["body"], os.path.join(OUT, "handcar.glb"))
    if "lever" in ONLY:
        built["lever"] = lever()
        export(built["lever"], os.path.join(OUT, "handcar_lever.glb"))
    if "wheel" in ONLY:
        built["wheel"] = wheel()
        export(built["wheel"], os.path.join(OUT, "handcar_wheel.glb"))
    if PREVIEW and len(built) == 3:
        # zestaw jak w grze: korpus 2 px nad torem, dźwignia na przegubie (wychylona), koła na obu szynach (dalsze obrócone obrzeżem do środka)
        built["body"].location = (0, 0, BODY_Z)
        built["lever"].location = (0, 0, PIVOT_Z)
        built["lever"].rotation_euler = (0, 0.2, 0)
        built["wheel"].location = (WHEEL_X, WHEEL_Y, AXLE_Z)
        for x, y, rz in ((-WHEEL_X, WHEEL_Y, 0.0), (WHEEL_X, WHEEL_Y2, math.pi), (-WHEEL_X, WHEEL_Y2, math.pi)):
            w2 = built["wheel"].copy()
            bpy.context.scene.collection.objects.link(w2)
            w2.location = (x, y, AXLE_Z)
            w2.rotation_euler = (0, 0, rz)
        rails = []
        for yy in (WHEEL_Y, WHEEL_Y2):
            for zz0, zz1, hw in ((0.0, RAIL_H * 0.25, 0.0425), (RAIL_H * 0.25, RAIL_H, 0.0225)):
                p = box(mats()["steel"], -4.5, 4.5, yy - hw, yy + hw, zz0, zz1)
                rails.append(p)
        build("rails", rails)
        preview(list(built.values()), PREVIEW)


main()
