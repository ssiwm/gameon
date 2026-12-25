"""Kilof w częściach (gun_strip.py): trzonek i trzy głowice z modeli gry, czop w oku i kliny z kodu.

Model głowicy z Meshy jest jedną bryłą: stal, a przed nią i za nią kawałek trzonka (kołnierz i koniec wystający z oka). Drewno odcina się od
stali i przechodzi do trzonka, w stali powstaje przelotowe oko, a w nim czop z rzazem na drewniany klin. Każda głowica ma inny koniec trzonka,
więc trzonek i kliny mają odmianę dla każdej z nich: złożona broń wygląda tak jak w rękach, a przy wymianie głowicy odmiany zamieniają się,
gdy oko zakrywa oba końce (`cover`, strip_view.gd `_pose_wedge`).
Szpice szlifuje shader widoku z tablic `edge` (obrys szpica od czubka w głąb, strip_tip.gd): stępienie to spłaszczony czubek.
Układ pracy: x wzdłuż trzonka (głowica +), z = 0 na osi trzonka; szpice w górę i w dół."""
from gun_strip_solid import *

OFF = Vector((0, 0, -85.0))
TIP_N = 48                                                       # próbek obrysu szpica (tablice w shaderze i w strip_tip.gd)
TIP_LEN = 150.0                                                  # mm od czubka
base = load(os.path.join(ART, "fp", "gun_kilof.glb"), OFF)
# odmiana: model głowicy, początek i koniec stali na osi trzonka, liczba szpiców
HEADS = {'': (base['head'], 495.4, 550.9, 2)}
for k, xa, xb, n in (('heavy', 508.2, 583.4, 2), ('seismic', 477.5, 533.4, 1)):
    HEADS['_' + k] = (load(os.path.join(ART, "gunpart_kf_%s.glb" % k), OFF, 'ext_kf_' + k)['body'], xa, xb, n)


def box_of(o):
    v = [x.co for x in o.data.vertices]
    return [min(p[i] for p in v) for i in range(3)], [max(p[i] for p in v) for i in range(3)]


def oval(name, rings, m, n=64, e=2.6):
    """Bryła wzdłuż trzonka z przekrojów [(x, pół szerokości y, środek z, pół wysokości z)]: między elipsą a prostokątem (`e`)."""
    bm = bmesh.new()
    rs = []
    for x, ry, zc, rz in rings:
        r = []
        for i in range(n):
            a = 2 * math.pi * i / n
            c, s = math.cos(a), math.sin(a)
            r.append(bm.verts.new((x, math.copysign(abs(c) ** (2 / e), c) * ry, zc + math.copysign(abs(s) ** (2 / e), s) * rz)))
        rs.append(r)
    for a, b in zip(rs, rs[1:]):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(rs[0])
    bm.faces.new(rs[-1])
    return obj(name, bm, m)


def bare(o, m):
    """Ściany bez miejsca na teksturze (zatyczki po cięciach modelu gry) dostają materiał `m`."""
    o.data.materials.append(mat(m))
    n = len(o.data.materials) - 1
    uv = o.data.uv_layers[0].data
    for f in o.data.polygons:
        if o.data.materials[f.material_index].name.startswith('ext'):
            q = [uv[i].uv for i in f.loop_indices]
            if sum(abs(a.x * b.y - b.x * a.y) for a, b in zip(q, q[1:] + q[:1])) < 1e-12 and max(abs(c) for a in q for c in a) < 1e-6:
                f.material_index = n
    return o


def even(o):
    bpy.context.view_layer.objects.active = o
    for x in bpy.data.objects:
        x.select_set(x == o)
    o.modifiers.new('n', 'WEIGHTED_NORMAL').keep_sharp = True
    bpy.ops.object.modifier_apply(modifier='n')
    return o


def spike(o, top):
    """Obrys szpica w górę: w głąb od czubka [(x od strony trzonka, x od czoła, pół grubości)], co TIP_LEN / (TIP_N − 1) mm."""
    vs, out = o.data.vertices, []
    for i in range(TIP_N):
        z = top - max(0.4, TIP_LEN * i / (TIP_N - 1))
        xs, ys = [], []
        for e in o.data.edges:
            a, b = (vs[k].co for k in e.vertices)
            if (a.z - z) * (b.z - z) <= 0 and a.z != b.z:
                p = a.lerp(b, (z - a.z) / (b.z - a.z))
                xs.append(p.x)
                ys.append(abs(p.y))
        out.append((round(min(xs), 2), round(max(xs), 2), round(max(ys), 2)))
    return out


EDGES, ENDS = {}, {}
for s, (o, xa, xb, tips) in HEADS.items():
    print('GŁOWICA', s or 'zwykła', [round(q, 1) for q in sum(box_of(o), [])], 'objętość', round(volume(o)))
    close(o)
    bare(o, 'wood')
    collar = take(o, 'collar', block(470, xa, -40, 40, -36, 36, 'wood'), 'blued')
    nub = take(o, 'nub', block(xb, 640, -40, 40, -36, 36, 'wood'), 'blued')
    (_, cy0, cz0), (_, cy1, cz1) = box_of(collar)
    (_, ny0, nz0), (nx, ny1, nz1) = box_of(nub)
    print('  kołnierz', [round(q, 1) for q in (cy0, cy1, cz0, cz1)], 'koniec', [round(q, 1) for q in (ny0, ny1, nz0, nz1, nx)])
    c = [((cy1 - cy0) / 2, (cz0 + cz1) / 2, (cz1 - cz0) / 2), ((ny1 - ny0) / 2, (nz0 + nz1) / 2, (nz1 - nz0) / 2)]
    ry = min(c[0][0], c[1][0])
    ring = lambda x, d: (x, ry + d, 0.0, min(c[0][2] - abs(c[0][1]), c[1][2] - abs(c[1][1])) + d)
    solid(o, oval('eye', [ring(xa - 9, -0.3), ring(xb + 9, -0.3)], 'blued'), 'DIFFERENCE')
    o.name = 'head' + s
    top = box_of(o)[1][2]
    EDGES[o.name] = dict(tip=round(top, 2), tips=tips, len=TIP_LEN, rows=spike(o, top))
    smooth(o, 38)
    # czop: od kołnierza do wystającego końca, z rzazem; po drodze przez całe oko
    ten = oval('tenon', [ring(xa - 1.0, -1.2), ring(xa + 6, -1.2), ring(xb - 6, -1.2), ring(xb + 1.0, -1.2)], 'ash')
    kerf = lambda: prism('kerf', [(xb - 34, -0.7), (xb - 34, 0.7), (nx + 5, 3.4), (nx + 5, -3.4)], -40, 40, 'bore', bev=0)
    solid(ten, kerf(), 'DIFFERENCE')
    solid(nub, kerf(), 'DIFFERENCE')
    body = bare(copy(base['body']), 'wood')
    h = join('handle' + s, body, collar, ten, nub)
    smooth(h, 38)
    ENDS[s] = (nx, xb)
    # klin drewniany w rzazie, dwa stalowe w poprzek niego
    w = prism('wedge' + s, [(xb - 30, -0.5), (xb - 30, 0.5), (nx - 1.0, 2.9), (nx + 0.8, 2.5), (nx + 0.8, -2.5), (nx - 1.0, -2.9)], -ry + 3.5, ry - 3.5, 'beech', bev=0.25)
    for i, y in enumerate((-9.5, 9.5)):
        q = prism('t', [(nx - 28, -0.5), (nx - 28, 0.5), (nx - 1.0, 3.1), (nx + 1.4, 3.3), (nx + 1.4, -3.3), (nx - 1.0, -3.1)], -9.5, 9.5, 'iron', bev=0.4)
        q.data.transform(Matrix.Translation((0, y, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X'))
        q.name = 'pin_%s%s' % ('ab'[i], s)
drop(base['body'])

# --------------------------------------------------------------- narzędzia: tarcza, osełka, pilnik, oliwiarka
RW = tools_grinder()
make_oiler()

# --------------------------------------------------------------- układ
def mid(n):
    a, b = box_of(bpy.data.objects[n])
    return [(a[0] + b[0]) / 2, (a[2] + b[2]) / 2]


def S(n, dx, dy, label, tag, order, yaw=0, **kw):
    m = mid(n)
    return P((round(m[0] + dx, 1), round(m[1] + dy, 1)), label, tag, order, yaw, **({} if n.startswith('head') else {'with': 'head'}), **kw)


def kit(s):
    b = lambda n: dict(opt='kf' + s, base=n, piece=True) if s else {}
    nx = ENDS[s][0]
    return {'handle' + s: S('handle' + s, -200, 0, "HANDLE", (0, 48), 9, soot=0.0, tone=0.8, **b('handle')),
            'wedge' + s: S('wedge' + s, 690 - nx, 64, "WOODEN WEDGE", (0, 34), 2, tilt=30, soot=0.0, **b('wedge')),
            'pin_a' + s: S('pin_a' + s, 684 - nx, -46, "", (0, 0), 0, twin='pin_b' + s, tilt=72, soot=0.0, **b('pin_a')),
            'pin_b' + s: S('pin_b' + s, 684 - nx, -84, "STEEL WEDGES", (0, -38), 1, tilt=72, soot=0.0, **b('pin_b'))}


def head(s):
    """Podpis pod dolnym ramieniem, na prawo od niego; `aim` — miejsce na ramieniu, do którego dochodzi kreska."""
    b = dict(opt='kf' + s, base='head') if s else {}
    m, low = mid('head' + s), 118 if s != '_seismic' else 140
    q = [v.co.x for v in bpy.data.objects['head' + s].data.vertices if abs(v.co.z + low) < 6]
    at = [round(max(q) - 4 - m[0], 1), -low]
    tag = [round(at[0] + 46, 1), -low - 44]
    return {'head' + s: S('head' + s, 0, 0, "PICK HEAD", tag, 0, wear="edge", aim=at, stag=[tag[0] + (34 if s == '_seismic' else 14), tag[1]], soot=1.0, **b)}


FIELD = [-156.0, -88.0, 156.0, 88.0]                             # wokół punktu ze strip_tip.gd `focus`
LAYOUT = {
    "key": "kilof",
    "origin": [0.0, 85.0],
    "core": "head",
    "bore": [0.0, 0.0], "muzzle": 0.0, "lips": [0.0, 0.0],
    "view": [-372.0, -290.0, 740.0, 290.0], "field_view": FIELD, "follow": True,
    "action": {"parts": ["head"], "travel": 0.0, "spring": "", "check": [[0.2, "pin_punch", 3, -5.0], [0.6, "strip_click", 8, -6.0]]},
    "ends": [0.16, 0.80, 0.86, 1.0],                             # mało części: więcej czasu na dwa szpice
    "work": [["disc", "head"], ["stone", "head"]], "oil": ["head"], "field_work": [["disc", "head"], ["stone", "head"]], "field_oil": [],
    "split": [0.7, 0.3], "field_ends": [0.0, 1.0, 1.0, 1.0], "whole": True,
    "edge": EDGES, "wheel": RW,
    "finish": {"kf_sharp": "file"},
    "swaps": {
        "head": {"kind": "wedge", "part": "head", "view": [-70.0, -335.0, 1050.0, 278.0], "off": 124.0, "new": 345.0, "come": 420.0, "gone": -640.0,
                 "ends": {k or "base": [round(q, 1) for q in v] for k, v in ENDS.items()},
                 "park": {"wedge": [404.0, 128.0], "pin_a": [404.0, -112.0], "pin_b": [404.0, -146.0]}},
        "edge": {"kind": "edge", "part": "head", "view": FIELD}},
    "tool_sounds": {"stone": ["clean_brush", 3, -4.0, 0.72]},
    "sounds": {"wedge": [["pin_punch", 3, -8.0], ["pin_punch", 3, -5.0]], "pin_a": [["pin_punch", 3, -6.0], ["pin_punch", 3, -4.0]], "pin_b": [["pin_punch", 3, -6.0], ["pin_punch", 3, -4.0]],
               "handle": [["strip_click", 8, -5.0], ["strip_click", 8, -4.0]]},
    "parts": {**{k: v for s in HEADS for k, v in head(s).items()}, **{k: v for s in HEADS for k, v in kit(s).items()}},
}
