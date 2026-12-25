"""Maczeta w częściach (gun_strip.py): głownia i rękojeści z modeli gry, trzpień, przekładki i nity z kodu.

Model z Meshy to głownia, jelec i jednolita rękojeść. Rękojeść dzieli się wzdłuż na dwie okładziny, a między nimi powstaje to, czego model nie
ma: trzpień głowni (do x −40, żeby wszedł także w krótką rękojeść), wkładka przedłużająca go do końca dłuższych rękojeści, dwie przekładki
z fibry i nity z nakrętkami. Każda rękojeść ma nity tam, gdzie jej model (krótka — dwa). Krawędź tnąca nie jest osobną bryłą: szczerby
i świeżą fazę rysuje shader widoku z tablicy `edge` (wysokość krawędzi wzdłuż głowni, strip_blade.gd SHADER).
Układ pracy: x wzdłuż głowni (czubek +), z = 0 na osi nitów."""
from gun_strip_solid import *

OFF = Vector((0, 0, -85.7))
EDGE_N = 64                                                      # próbek krawędzi (tablica w shaderze)
base = load(os.path.join(ART, "fp", "gun_maczeta.glb"), OFF)
GRIPS = {'': (base['grip'], [58, 1, -55]), 'mc_long': (None, [58, -28.5, -115]), 'mc_short': (None, [58, None, -15])}
for k in ('mc_long', 'mc_short'):
    GRIPS[k] = (load(os.path.join(ART, "gunpart_%s.glb" % k), OFF, 'ext_' + k)['body'], GRIPS[k][1])
execu = load(os.path.join(ART, "gunpart_mc_exec.glb"), OFF, 'ext_mc_exec')['body']
L, R = -1.2, 0.8                                                 # płaszczyzny okładzin; między nimi przekładki (na grzbiecie rękojeści widać tylko 2 mm)


def biggest(o, walls=()):
    """Zostaje zewnętrzna powłoka rękojeści (najgrubsza): model ma w środku drugą, mniejszą, z nitami. Krótka rękojeść jest sklejona z dwóch
    kawałków, a jej ścianki poprzeczne (`walls`, pierwsza — sklejenie) łączą obie powłoki: każdy kawałek czyści się i zamyka osobno."""
    src = bmesh.new()
    src.from_mesh(o.data)
    out = []
    for part in ((-1, 1) if walls else (0,)):
        bm = src.copy()
        gone = [f for f in bm.faces if any(all(abs(v.co.x - x) < 0.05 for v in f.verts) for x in walls)
                or part and (f.calc_center_median().x - walls[0]) * part < 0]
        bmesh.ops.delete(bm, geom=gone, context='FACES')
        best = max(islands(bm), key=lambda r: (round(r[3].x - r[2].x), r[3].y - r[2].y))
        keep = set(best[0])
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f not in keep], context='FACES')
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.02)
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        print('RĘKOJEŚĆ', o.name, len(bm.faces), 'ścian, otwarte krawędzie', sum(not e.is_manifold for e in bm.edges))
        c = copy(o)
        bm.to_mesh(c.data)
        bm.free()
        out.append(c)
    src.free()
    drop(o)
    return out


def side(o, name, y, sign):
    """Połowa rękojeści po stronie `sign` płaszczyzny y, zamknięta drewnem."""
    c = copy(o)
    c.name = name
    bm = bmesh.new()
    bm.from_mesh(c.data)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, y, 0), plane_no=(0, -sign, 0), clear_outer=True, dist=1e-4)
    r = bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary], sides=0)
    c.data.materials.append(mat('wood'))
    for f in r['faces']:
        f.material_index = len(c.data.materials) - 1
        f.smooth = False
    bm.to_mesh(c.data)
    bm.free()
    return c


def profile(o, n=60, low=True):
    """Dolny (albo górny) obrys bryły z boku: [(x, z), …] w równych odstępach."""
    vs = [v.co for v in o.data.vertices]
    x0, x1 = min(v.x for v in vs) + 0.2, max(v.x for v in vs) - 0.2
    pick = min if low else max
    out = [None] * (n + 1)
    step = (x1 - x0) / n
    for e in o.data.edges:
        a, b = (o.data.vertices[i].co for i in e.vertices)
        if a.x > b.x:
            a, b = b, a
        for i in range(max(0, math.ceil((a.x - x0) / step)), min(n, math.floor((b.x - x0) / step)) + 1):
            x = x0 + step * i
            z = a.z if b.x == a.x else a.z + (b.z - a.z) * (x - a.x) / (b.x - a.x)
            out[i] = z if out[i] is None else pick(out[i], z)
    return [(x0 + step * i, z) for i, z in enumerate(out) if z is not None]


def even(o):
    """Płaskie ściany z fazą cieniują się równo: normalne ważone polem, bez smug od otworów do rogów."""
    bpy.context.view_layer.objects.active = o
    for x in bpy.data.objects:
        x.select_set(x == o)
    o.modifiers.new('n', 'WEIGHTED_NORMAL').keep_sharp = True
    bpy.ops.object.modifier_apply(modifier='n')
    return o


def plug(x0, x1, ry, z0, z1, m, n=48):
    """Owalny korek wzdłuż głowni: wypełnia gniazdo jelca, w którym model ma drugą powłokę."""
    bm = bmesh.new()
    rings = [[bm.verts.new((x, ry * math.cos(2 * math.pi * i / n), (z0 + z1) / 2 + (z1 - z0) / 2 * math.sin(2 * math.pi * i / n))) for i in range(n)] for x in (x0, x1)]
    for i in range(n):
        bm.faces.new((rings[0][i], rings[0][(i + 1) % n], rings[1][(i + 1) % n], rings[1][i]))
    bm.faces.new(rings[0])
    bm.faces.new(rings[1])
    return obj('t', bm, m)


def rivet(name, x):
    """Nit i nakrętka w osi x: łeb od strony kamery, nakrętka z drugiej."""
    revolve('rivet_' + name, [(-19, 2), (-18.6, 4.6), (-17.4, 6.1), (-16.2, 6.4), (-15.9, 3.4), (6, 3.4), (6.6, 2.6)], (x, 0, 0), 'brass', seg=36, bev=0.2, axis='Y', close=False)
    revolve('nut_' + name, [(18, 2), (17.6, 4.6), (16.4, 6.1), (15.2, 6.4), (14.9, 4.4), (3, 4.4), (2.6, 3.8)], (x, 0, 0), 'brass', seg=36, bev=0.2, axis='Y', close=False)


# --------------------------------------------------------------- głownia z trzpieniem, jelec
TANG = [(-40, -20), (-40, 6), (-33, 11.5), (40, 12.3), (92, 15), (92, -25), (60, -24.5), (10, -19.7)]
EDGES = {}
for o, name in ((base['blade'], 'blade'), (execu, 'blade_exec')):
    vs = [v.co for v in o.data.vertices]
    EDGES[name] = [round(z, 2) for x, z in profile(o, EDGE_N - 1)], round(min(v.x for v in vs), 2), round(max(v.x for v in vs), 2)
    smooth(o, 38)
    t = prism('t', TANG, -2.1, 1.6, 'park', bev=0.5, holes=[(x, 0, 3.7) for x in (58, 1, -15, -28.5)] + [(29.5, -4, 7.5)])
    join(name, o, even(t))
guard = base['body']
guard.name = 'guard'
bm = bmesh.new()
bm.from_mesh(guard.data)
inner = min(islands(bm), key=lambda r: len(r[0]))[0]              # druga powłoka w gnieździe
bmesh.ops.delete(bm, geom=inner, context='FACES')
bm.to_mesh(guard.data)
bm.free()
solid(guard, plug(80.6, 88.6, 17.5, -30.0, 25.0, 'park'), 'UNION')
solid(guard, block(70, 100, -2.9, 2.4, -25.2, 15.2, 'park'), 'DIFFERENCE')
even(smooth(guard, 38))

# --------------------------------------------------------------- rękojeści
for gid, (g, xs) in GRIPS.items():
    s = {'': '', 'mc_long': '_long', 'mc_short': '_short'}[gid]
    pieces = biggest(g, (7.0, 80.0) if gid == 'mc_short' else ())
    whole = copy(pieces[0]) if len(pieces) == 1 else join('t', *[copy(q) for q in pieces])
    lo, hi = profile(whole), profile(whole, low=False)
    drop(whole)
    x0 = lo[0][0]
    for nm, y, sg in (('scale_l', L, -1), ('scale_r', R, 1)):
        hs = [side(q, nm + s, y, sg) for q in pieces]
        for h in hs:
            for x in [x for x in xs if x is not None and min(v.co.x for v in h.data.vertices) < x < max(v.co.x for v in h.data.vertices)]:
                solid(h, revolve('c', [(-30, 6.7), (30, 6.7)], (x, 0, 0), 'wood', seg=36, bev=0, axis='Y', close=False), 'DIFFERENCE')
        h = join(nm + s, *hs)
        h.name = nm + s
        smooth(h, 38)
        ys = sorted((y, y + sg * -1.0))
        even(prism(nm.replace('scale', 'liner') + s, lo + hi[::-1], ys[0], ys[1], 'fibre', bev=0.12, holes=[(x, 0, 3.7) for x in xs if x is not None]))
    if gid != 'mc_short':                                        # wkładka za trzpieniem: tyle, ile brakuje do końca rękojeści
        even(prism('spacer' + s, [(-41.5, -20), (-41.5, 6), (-41.5, 11.5), (x0 + 24, 11), (x0 + 10, 4), (x0 + 10, -20), (x0 + 24, -27), (x0 + 40, -21)], -2.1, 1.6, 'park', bev=0.5, holes=[(xs[2], 0, 3.7)]))
    if gid == '':
        rivet('a', xs[0])
    for nm, x in (('b', xs[1]), ('c', xs[2])):
        if x is not None:
            rivet(nm + s, x)
    for q in pieces:
        drop(q)

# --------------------------------------------------------------- narzędzia: tarcza, osełka, pilnik, oliwiarka
RW = 62.0                                                        # promień tarczy; punkt pracy na jej obwodzie
c = (0, 0, -RW)
w = [revolve('t', [(-13, 10), (-13, RW - 1.2), (-11.8, RW), (11.8, RW), (13, RW - 1.2), (13, 10)], c, 'stone', seg=120, bev=0.0, axis='Y'),
     revolve('t', [(-13.6, 21), (-13.6, 40), (-13, 40), (-13, 21)], c, 'paper', seg=64, bev=0.0, axis='Y'),
     revolve('t', [(-19, 6), (-19, 20), (-17, 23), (-13, 24), (13, 24), (19, 20), (19, 6)], c, 'blued', seg=64, bev=0.3, axis='Y'),
     revolve('t', [(-27, 5.5), (-27, 7), (27, 7), (27, 5.5)], c, 'bright', seg=40, bev=0.2, axis='Y', close=False),
     revolve('t', [(-25, 7), (-25, 12.6), (-24, 13.4), (-20, 13.4), (-19, 13.4), (-19, 7)], c, 'steel', seg=6, bev=0.3, axis='Y')]
for a in (20, 140, 260):                                         # nadruk etykiety: po nim widać obrót
    q = prism('t', [(-9, 25), (9, 25), (13, 36), (-13, 36)], -14.0, -13.55, 'hull', bev=0.0)
    q.data.transform(Matrix.Translation(c) @ Matrix.Rotation(math.radians(a), 4, 'Y'))
    w.append(q)
# „disc”, nie „wheel”: import Godota zamienia węzeł z końcówką „_wheel” na koło pojazdu
tool('disc', join('t', *w), (0, 0, 0))
st = [prism('t', [(-75, -25), (75, -25), (75, 5), (-75, 5)], -19.0, -11.2, 'stone', bev=0.9), prism('t', [(-75, -25), (75, -25), (75, 5), (-75, 5)], -11.2, -3.4, 'hone', bev=0.9)]
tool('stone', join('t', *st), (0, 0, 0))
f = [prism('t', [(-128, -13), (-122, -17), (70, -19), (74, -17), (74, 3), (70, 5), (-122, 3), (-128, -1)], -8.6, -3.6, 'steel', bev=0.4),
     prism('t', [(72, -14), (100, -9.5), (100, -4.5), (72, 0)], -7.6, -4.6, 'steel', bev=0.3),
     revolve('t', [(86, 5), (88, 8.5), (94, 9.5), (112, 8.6), (140, 11.6), (166, 11.8), (178, 8.6), (182, 3)], (0, -6.1, -7), 'handle', seg=32, bev=0.0, close=False),
     revolve('t', [(84, 7.2), (84, 9.9), (95, 9.9), (95, 7.2)], (0, -6.1, -7), 'brass', seg=32, bev=0.2)]
for i in range(58):                                              # nacięcia pilnika
    x = -116 + i * 3.2
    f.append(prism('t', [(x, -16.4), (x + 1.1, -16.4), (x + 7.1, 2.2), (x + 6.0, 2.2)], -8.95, -8.4, 'bright', bev=0.0))
tool('file', join('t', *f), (0, 0, 0))
make_oiler()

# --------------------------------------------------------------- układ
def mid(n):
    v = [x.co for x in bpy.data.objects[n].data.vertices]
    return [(min(p[i] for p in v) + max(p[i] for p in v)) / 2 for i in (0, 2)]


def S(n, dx, dy, label, tag, order, yaw=0, **kw):
    """Część odsunięta od swojego miejsca w broni o (dx, dy); w krótkim ostrzeniu cała broń zostaje złożona (`with`)."""
    m = mid(n)
    return P((round(m[0] + dx, 1), round(m[1] + dy, 1)), label, tag, order, yaw, **({} if n.startswith('blade') else {'with': 'blade'}), **kw)


def pins_row(s, opt, skip=()):
    out = {}
    for i, n in enumerate('abc'):
        if n in skip or (s and n == 'a'):
            continue
        for kind, x, lab in (('rivet', 176, "RIVETS"), ('nut', 356, "RIVET NUTS")):
            kw = dict(tilt=80)
            if opt:
                kw.update(opt=opt, base=kind + '_' + n, piece=True)
            if n != 'a':
                kw['twin'] = kind + '_a'
            m = mid(kind + '_' + n + s)
            out[kind + '_' + n + s] = S(kind + '_' + n + s, x + 44 * i - m[0], 118 - m[1], lab if n == 'a' else "", (44, 34) if n == 'a' else (0, 0), (0 if kind == 'nut' else 3) + i, **kw)
    return out


def grip(s, opt):
    kw = dict(opt=opt) if opt else {}
    p = {'piece': True} if opt else {}
    b = lambda n: dict(base=n, **kw) if opt else {}
    out = {'scale_l' + s: S('scale_l' + s, 0, 122, "SCALE", (0, 40), 6, slabel="GRIP", soot=0.0, **({'drops': ['rivet_b', 'nut_b', 'spacer']} if opt == 'mc_short' else {}), **b('scale_l')),
           'liner_l' + s: S('liner_l' + s, 0, 60, "LINER", (0, 35) if not s else (0, 35), 7, soot=0.0, **b('liner_l'), **p),
           'liner_r' + s: S('liner_r' + s, 0, -62, "", (0, 0), 9, soot=0.0, twin='liner_l' + s, **b('liner_r'), **p),
           'scale_r' + s: S('scale_r' + s, 0, -122, "SCALE", (0, -43), 10, yaw=180, soot=0.0, **b('scale_r'), **p)}
    if opt != 'mc_short':
        out['spacer' + s] = S('spacer' + s, -26 if not s else -34, 0, "TANG SPACER", (0, 28), 11, soot=0.0, **b('spacer'), **p)
    return out


B = dict(soot=1.0)
LAYOUT = {
    "key": "maczeta",
    "origin": [0.0, 85.7],
    "core": "blade",
    "bore": [0.0, 0.0], "muzzle": 0.0, "lips": [0.0, 0.0],       # bez nagaru: brud broni białej to stępienie krawędzi
    "view": [-205.0, -222.0, 585.0, 186.0], "field_view": [-150.0, -122.0, 150.0, 48.0], "follow": True,
    "action": {"parts": ["blade", "blade_exec"], "travel": 0.0, "spring": "", "check": [[0.25, "strip_click", 8, -6.0]]},
    # ostrzenie: tarcza od jelca do czubka, osełka z powrotem; `split` — udział tarczy i osełki w fazie pracy
    "work": [["disc", "blade"], ["stone", "blade"]], "oil": ["blade", "guard"], "field_work": [["disc", "blade"], ["stone", "blade"]], "field_oil": [],
    "split": [0.7, 0.3], "field_ends": [0.0, 1.0, 1.0, 1.0], "whole": True,
    "edge": {n: {"x0": e[1], "x1": e[2], "from": 122.0, "to": round(e[2] - 6.0, 1), "y": e[0]} for n, e in EDGES.items()},
    "wheel": RW,
    "finish": {"mc_honed": "file"},                              # część bez bryły: nowa faza na krawędzi, narzędzie, które ją robi
    "swaps": {
        "stock": {"kind": "hilt", "part": "scale_l", "view": [-190.0, -196.0, 420.0, 166.0], "old": [-16.0, -98.0], "new": [-6.0, 104.0], "gone": -150.0, "come": 170.0,
                  "park": {"rivet": [196.0, -88.0, 34.0], "nut": [310.0, -88.0, 34.0]}},
        "special": {"kind": "hilt", "part": "blade", "view": [-345.0, -212.0, 585.0, 312.0], "old": [40.0, -96.0], "new": [40.0, 104.0], "gone": -190.0, "come": 260.0,
                    "park": {"rivet": [-262.0, 84.0, 34.0], "nut": [-160.0, 84.0, 34.0], "guard": [-154.0, 0.0], "scale_l": [-186.0, 0.0], "scale_r": [-186.0, 0.0], "liner_l": [-186.0, 0.0],
                             "liner_r": [-186.0, 0.0], "spacer": [-186.0, 0.0]}},
        "edge": {"kind": "edge", "part": "blade", "view": [-150.0, -122.0, 150.0, 48.0]}},
    "tool_sounds": {"stone": ["clean_brush", 3, -4.0, 0.72]},
    "sounds": {"rivet_a": [["pin_punch", 3, -6.0], ["pin_punch", 3, -5.0]], "nut_a": [["thread_turn", 2, -7.0], ["thread_turn", 2, -7.0]], "nut_c": [["thread_turn", 2, -9.0], ["thread_turn", 2, -9.0]],
               "scale_l": [["strip_click", 8, -6.0], ["strip_click", 8, -6.0]], "scale_r": [["strip_click", 8, -8.0], ["strip_click", 8, -8.0]],
               "guard": [["strip_click", 8, -5.0], ["strip_click", 8, -5.0]], "spacer": [["strip_click", 8, -11.0], ["strip_click", 8, -11.0]]},
    "parts": {
        "blade": S('blade', 0, 0, "BLADE", (90, 62), 0, wear="edge", ftag=[-106.0, -52.0], stag=[60.0, 46.0], **B),
        "blade_exec": S('blade_exec', 0, 0, "BLADE", (90, 64), 0, opt="mc_exec", base="blade", wear="edge", ftag=[-106.0, -52.0], stag=[60.0, 50.0], **B),
        "guard": S('guard', 24, 62, "GUARD", (0, 50), 12, yaw=52, soot=0.0),
        **grip('', None), **pins_row('', None),
        **grip('_long', 'mc_long'), **pins_row('_long', 'mc_long'),
        **grip('_short', 'mc_short'), **pins_row('_short', 'mc_short', skip=('b',)),
    },
}
