"""Siatka Rzeźnika bez strzępów i z prawdziwymi łańcuchami (raport Rzeznik-AAA etap 6).

Uruchomienie (z korzenia repo): python prototype/tools/rzeznik_chains.py [--src=PLIK] [--dst=PLIK]
Zwykle woła go `prep_enemy3d.py --only=rzeznik` po `rig_secondary.py`; potem `bake_enemy_ao.py --only=rzeznik` i cykl importu.
Domyślnie czyta i nadpisuje prototype/art/enemy3d/rzeznik.glb. Po wypieku AO albo na siatce z łańcuchami kończy się błędem: najpierw prep.

Generator (Meshy) nie domknął łańcuchów i sznurówek z obrazu źródłowego: zostały po nich płaskie skrawki, które wisiały w powietrzu przy piersi,
pasie i nadgarstkach, oraz dziury na mankietach. Skrypt:
1. usuwa oderwane kawałki i trójkąty wiszące na dwóch brzegach, zaszywa dziury (UV z trójkąta obok) i wygładza ich okolicę;
2. kładzie na ciele sztywne ogniwa: pierś między klamrami, biodra od węzła z przodu do węzła z tyłu, po pętli na nadgarstkach. Każde ogniwo ma
   jeden zestaw wag, więc idzie za ciałem i fartuchem na sprężynach, a samo się nie gnie. Wagi są wygładzone wzdłuż łańcucha: skóra pod sąsiednimi
   ogniwami potrafi należeć do innych kości (klamra przy barku, rozcięcie między nogami) i w szarży rozrywała łańcuch na 18 cm;
3. maluje kafel zardzewiałej stali (`TILE`) w pustym rogu atlasu: kolor, ORM i normalne.
Wynik jest powtarzalny: żadna pętla nie idzie po zbiorze (`set`) elementów BMesh, bo ich kolejność zależy od adresów w pamięci.
"""
import io
import json
import math
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
GLB = os.path.join(ROOT, "prototype", "art", "enemy3d", "rzeznik.glb")
ATLAS = 2048
TILE = (187, 1329, 176)          ## x, y (od góry) i bok kafla stali w px atlasu; wokół zostaje co najmniej 8 px pustego tła
TILE_PAD = 4                     ## px marginesu wewnątrz kafla: mipmapy nie wciągają tła
FRAGMENT = 400                   ## mniejsze oderwane kawałki (wierzchołki) to resztki; ciało to jedna część
UV_STRETCH = 2.0                 ## najwyżej tyle razy gęstość tekstury łaty odbiega od mediany ciała
PATCH_RADIUS = 0.03              ## m: tyle od brzegu dawnej dziury sięga wygładzenie
LINK_WIDTH, LINK_WIRE = 0.033, 0.0056      ## m: szerokość ogniwa i promień pręta (model ma 1,8 m)
PITCH = {"chest": 0.0368, "hip_l": 0.0328, "hip_r": 0.0332, "wrist": 0.0385}  ## m: odstęp środków ogniw w spoczynku
SLACK = {"chest": 0.002, "hip_l": 0.022, "hip_r": 0.019, "wrist": 0.005}    ## m: luz ogniwa w sąsiednim; długość = odstęp + luz + dwa pręty.
                                 ## W ruchu skóra pod biodrami rozciąga łańcuch o ok. 40%, a bez luzu między ogniwami robiły się szczeliny do 16 mm
LINK_SIDES, WIRE_SIDES = 8, 3    ## podział ogniwa i pręta: 48 trójkątów na ogniwo (przy pręcie z 4 boków model przekraczał 40 tys.)
LIFT = {"chest": 0.016, "hip_l": 0.025, "hip_r": 0.024, "wrist": 0.015}     ## m: środek ogniwa nad skórą
END_LIFT, END_RAMP = 0.002, 0.05 ## m: końce otwartych łańcuchów schodzą na tyle nad skórę za pierwszym ogniwem, więc wchodzą w klamrę albo węzeł
SPREAD = {"chest": 6.0, "hip_l": 7.5, "hip_r": 4.5}       ## o tyle ogniw (sigma) rozchodzą się wagi wzdłuż łańcucha, patrz `link_weights`
TO_HIPS = {"hip_r": 0.72}        ## tyle wagi uda bierze miednica: uda obracają się w szarży w przeciwne strony, a mieszanka dwóch mocno obróconych kości
                                 ## spłaszcza ogniwo (przed zmianą do 59% długości). Lewy łańcuch idzie za udem: z wagą miednicy w chodzie znikało
                                 ## pod spodniami pięć ogniw z rzędu
JPEG_Q = 95


def arg(name, default):
    return next((a.split("=", 1)[1] for a in sys.argv if a.startswith(name + "=")), default)


# ---------------------------------------------------------------- Blender: siatka

def in_blender(src, dst):
    import bmesh
    import bpy
    import numpy as np
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    from mathutils.kdtree import KDTree

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    for x in list(bpy.data.objects):
        if x.type == "MESH" and len(x.vertex_groups) == 0:
            bpy.data.objects.remove(x, do_unlink=True)           # kształt kości z importera glTF (Icosphere)
    body = max((x for x in bpy.data.objects if x.type == "MESH"), key=lambda x: len(x.data.vertices))
    arm = next(x for x in bpy.data.objects if x.type == "ARMATURE")
    me, mw = body.data, body.matrix_world.copy()
    if len(me.materials) != 2:
        raise SystemExit("Rzeźnik wymaga materiału ciała i tasaka")

    def tidy():
        bm = bmesh.new()
        bm.from_mesh(me)
        uvl = bm.loops.layers.uv.active

        def skin_verts():
            return [v for v in bm.verts if v.link_faces and v.link_faces[0].material_index == 0]

        def drop_scraps():
            seen, count = set(), 0
            parts = []
            for v in skin_verts():
                if v in seen:
                    continue
                seen.add(v)
                stack, part = [v], []
                while stack:
                    x = stack.pop()
                    part.append(x)
                    for e in x.link_edges:
                        y = e.other_vert(x)
                        if y not in seen:
                            seen.add(y)
                            stack.append(y)
                parts.append(part)
            for part in sorted(parts, key=len, reverse=True)[1:]:
                if len(part) < FRAGMENT:
                    bmesh.ops.delete(bm, geom=part, context="VERTS")
                    count += 1
            return count

        def rims():
            """Pętle brzegów: [[krawędzie]] w kolejności siatki."""
            near = {}
            for e in bm.edges:
                if e.is_boundary and e.link_faces[0].material_index == 0:
                    for v in e.verts:
                        near.setdefault(v, []).append(e)
            seen, out = set(), []
            for v in near:
                if v in seen:
                    continue
                seen.add(v)
                stack, loop = [v], {}
                while stack:
                    x = stack.pop()
                    for e in near[x]:
                        loop[e] = True
                        y = e.other_vert(x)
                        if y not in seen:
                            seen.add(y)
                            stack.append(y)
                out.append(list(loop))
            return out

        bmesh.ops.remove_doubles(bm, verts=skin_verts(), dist=1e-5)
        scraps, flaps = drop_scraps(), 0
        for _ in range(3):
            loose = [f for f in bm.faces if f.material_index == 0 and sum(e.is_boundary for e in f.edges) >= 2]
            flaps += len(loose)
            bmesh.ops.delete(bm, geom=loose, context="FACES")
            scraps += drop_scraps()
        for v in [v for v in bm.verts if not v.link_faces]:
            bm.verts.remove(v)

        holes = rims()
        holes.sort(key=lambda es: -sum((mw @ e.verts[0].co - mw @ e.verts[1].co).length for e in es))
        rim_pts = [mw @ v.co for es in holes for e in es for v in e.verts]
        patch = []
        for es in holes:
            faces = bmesh.ops.holes_fill(bm, edges=es, sides=0)["faces"]
            if not faces:
                faces = [g for g in bmesh.ops.triangle_fill(bm, edges=es, use_beauty=True)["geom"] if isinstance(g, bmesh.types.BMFace)]
            if faces:
                patch += bmesh.ops.triangulate(bm, faces=faces, quad_method="BEAUTY", ngon_method="BEAUTY")["faces"]

        # okolica łat: płetwy po odłamkach wtopione w powierzchnię
        kd = KDTree(len(rim_pts))
        for i, p in enumerate(rim_pts):
            kd.insert(p, i)
        kd.balance()
        soft = {}
        for v in skin_verts():
            d = kd.find(mw @ v.co)[2]
            if d < PATCH_RADIUS:
                soft[v] = (1.0 - d / PATCH_RADIUS) ** 0.5
        for _ in range(8):
            to = {v: v.co.lerp(sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges), 0.5 * w) for v, w in soft.items()}
            for v, co in to.items():
                v.co = co
        bm.normal_update()

        # UV łat: trójkąt rozłożony na płasko przez najdłuższą wspólną krawędź z trójkątem obok. Skala tekstury trzyma się mediany ciała, bo
        # przedłużanie mapy wąskiego trójkąta wyrzucało róg łaty poza atlas (przy klamrze na piersi o 1500 px)
        bm.faces.index_update()
        bm.faces.ensure_lookup_table()
        for f in patch:
            f.material_index = 0
            f.smooth = True
        todo = {f: True for f in patch}

        def uv_area(f):
            a, b, c = (l[uvl].uv for l in list(f.loops)[:3])
            return abs((b - a).cross(c - a)) / 2
        density = float(np.median([math.sqrt(uv_area(f) / f.calc_area()) for f in bm.faces if f.material_index == 0 and f not in todo and f.calc_area() > 1e-9]))

        def unfold(f, g, e):
            a, b = e.verts
            uv = {l.vert: l[uvl].uv.copy() for l in g.loops}
            far = next(v for v in uv if v not in (a, b))
            x, du = b.co - a.co, uv[b] - uv[a]
            size = max(x.length, 1e-9)
            x /= size
            scale = min(max(du.length / size, density / UV_STRETCH), density * UV_STRETCH)
            du = du.normalized() if du.length > 1e-9 else Vector((1.0, 0.0))
            up = Vector((-du.y, du.x)) * (-1.0 if du.cross(uv[far] - uv[a]) > 0 else 1.0)      # druga strona krawędzi niż trójkąt obok
            mid, um = (a.co + b.co) / 2, (uv[a] + uv[b]) / 2
            out = {}
            for v in f.verts:
                q = v.co - mid
                along = q.dot(x)
                out[v] = um + (du * along + up * (q - x * along).length) * scale
            for k in (0, 1):
                lo, hi = min(p[k] for p in out.values()), max(p[k] for p in out.values())
                move = max(0.0, 0.001 - lo) - max(0.0, hi - 0.999)
                for p in out.values():
                    p[k] += move
            return out
        while todo:
            best = None
            for f in todo:
                for e in f.edges:
                    for g in e.link_faces:
                        if g not in todo and g.material_index == 0 and g.calc_area() > 1e-9:
                            k = (e.calc_length(), f.index)
                            if best is None or k > best[0]:
                                best = (k, f, g, e)
            if best is None:
                raise SystemExit("łata bez sąsiada: %d" % len(todo))
            _, f, g, e = best
            uv = unfold(f, g, e)
            for l in f.loops:
                l[uvl].uv = uv[l.vert]
            del todo[f]
        bmesh.ops.remove_doubles(bm, verts=skin_verts(), dist=2e-5)   # wygładzanie zsuwa sąsiadów w jeden punkt; z innymi wagami rozjeżdżałyby się w ruchu
        left = len(rims())
        bm.normal_update()
        bm.to_mesh(me)
        me.update()
        bm.free()
        print("CLEAN", json.dumps({"scraps": scraps, "flaps": flaps, "holes": len(holes), "patch": len(patch), "holes_left": left}))

    def chains():
        rng = np.random.default_rng(87)
        polys = [p for p in me.polygons if p.material_index == 0]
        names = {g.index: g.name for g in body.vertex_groups}
        pos = [mw @ v.co for v in me.vertices]

        def share(v, *keys):
            return sum(g.weight for g in v.groups if any(k in names[g.group] for k in keys))
        arm_w = [share(v, "Arm", "Hand", "Claw", "Grip") for v in me.vertices]
        claw_w = [share(v, "Claw") for v in me.vertices]

        def tree(ok):
            return BVHTree.FromPolygons(pos, [tuple(p.vertices) for p in polys if ok(p.vertices)])
        trunk = tree(lambda vs: max(arm_w[v] for v in vs) < 0.3)

        def ray(tr, p, d):
            hit, n, _f, _d = tr.ray_cast(p, d)
            return (hit, n if n.dot(d) < 0 else -n) if hit else None

        def lay(path, closed, lift, pitch):
            """Ścieżka na skórze → [(środek, kierunek, normalna)] ogniw i ich odstęp."""
            pts, ns, n = [Vector(p) for p, _ in path], [Vector(q) for _, q in path], len(path)

            def smooth(q, k):
                out = []
                for i in range(n):
                    acc, w = Vector(), 0.0
                    for j in range(-k, k + 1):
                        t = (i + j) % n if closed else min(max(i + j, 0), n - 1)
                        g = math.exp(-2.0 * (j / k) ** 2)
                        acc += q[t] * g
                        w += g
                    out.append(acc / w)
                return out
            ns = [v.normalized() for v in smooth(ns, 8)]
            s = smooth(pts, 7)
            s = smooth([s[i] + ns[i] * max((pts[i] - s[i]).dot(ns[i]), 0.0) for i in range(n)], 3)      # wygładzona ścieżka nie schodzi pod skórę
            run = [0.0]
            for i in range(1, n):
                run.append(run[-1] + (s[i] - s[i - 1]).length)
            s = [s[i] + ns[i] * lift for i in range(n)]
            if not closed:
                first = next(i for i in range(n) if run[i] >= pitch / 2)
                last = next(i for i in range(n - 1, -1, -1) if run[-1] - run[i] >= pitch / 2)
                down = [(pts[i] + ns[i] * END_LIFT) - s[i] for i in (first, last)]          # o tyle ogniwo na końcu schodzi do skóry
                for i in range(n):
                    for shift, far in zip(down, (run[i] - run[first], run[last] - run[i])):
                        s[i] = s[i] + shift * (1.0 - min(max(far, 0.0) / END_RAMP, 1.0))
            if closed:
                s.append(s[0])
                ns.append(ns[0])
            d = [0.0]
            for i in range(1, len(s)):
                d.append(d[-1] + (s[i] - s[i - 1]).length)
            count = max(2, round(d[-1] / pitch))
            if closed:
                count += count % 2                               # ogniwa leżą na przemian: w pętli musi być ich parzyście
            out = []
            for k in range(count):
                t = (k + 0.5) * d[-1] / count
                i = min(max(j for j in range(len(d)) if d[j] <= t), len(s) - 2)
                u = (t - d[i]) / max(d[i + 1] - d[i], 1e-9)
                out.append((s[i].lerp(s[i + 1], u), (s[min(i + 3, len(s) - 1)] - s[max(i - 2, 0)]).normalized(), ns[i].lerp(ns[i + 1], u).normalized()))
            return out, d[-1] / count

        def hip(a0, a1, z0, z_mid, z1):
            out = []
            for u in np.linspace(0, 1, 130):
                a = math.radians(a0 + (a1 - a0) * u)
                z = z0 + (z1 - z0) * u + (z_mid - (z0 + z1) / 2) * (4 * u * (1 - u)) ** 0.85
                d = Vector((math.cos(a), math.sin(a), 0))
                out.append(ray(trunk, Vector((-0.03, 0, z)) + d * 1.5, -d))
            return [r for r in out if r]
        runs = []
        chest = [ray(trunk, Vector((1.2, y, 1.265 - 0.150 * (1 - ((y - 0.004) / 0.154) ** 2))), Vector((-1, 0, 0))) for y in np.linspace(-0.150, 0.158, 60)]
        runs.append(("chest", lay([r for r in chest if r], False, LIFT["chest"], PITCH["chest"])))
        runs.append(("hip_l", lay(hip(2, 187, 0.838, 0.640, 0.888), False, LIFT["hip_l"], PITCH["hip_l"])))
        runs.append(("hip_r", lay(hip(-4, -168, 0.838, 0.705, 0.888), False, LIFT["hip_r"], PITCH["hip_r"])))
        for side, name in ((1, "Left"), (-1, "Right")):
            hand = tree(lambda vs: min(arm_w[v] for v in vs) > 0.7 and all(pos[v].y * side > 0.35 for v in vs) and max(claw_w[v] for v in vs) < 0.05)
            a, b = (arm.matrix_world @ arm.data.bones["mixamorig:" + name + k].head_local for k in ("ForeArm", "Hand"))
            ax = (b - a).normalized()
            c, e1 = a.lerp(b, 0.93), ax.orthogonal().normalized()
            e2 = ax.cross(e1)
            path = []
            for u in range(90):
                d = e1 * math.cos(2 * math.pi * u / 90) + e2 * math.sin(2 * math.pi * u / 90)
                path.append(ray(hand, c + d * 0.22, -d))
            if None in path:
                raise SystemExit("nadgarstek %s: promień minął rękę" % name)
            runs.append(("wrist_" + name.lower(), lay(path, True, LIFT["wrist"], PITCH["wrist"])))

        bm = bmesh.new()
        bm.from_mesh(me)
        uvl, dl = bm.loops.layers.uv.active, bm.verts.layers.deform.active
        inv = mw.inverted()
        used = sorted({v for p in polys for v in p.vertices})
        kd = KDTree(len(used))
        for v in used:
            kd.insert(pos[v], v)
        kd.balance()

        def link_weights(name, centers):
            """Wagi ogniw [[(kość, waga)]]. Pętla na nadgarstku siedzi na samym przedramieniu: z wagami dłoni i pazurów ogniwa zgniatały się w zamachu
            do 42% długości. Reszta: średnia trzech najbliższych wierzchołków skóry, część wagi ud przeniesiona na miednicę (`TO_HIPS`), wygładzona
            wzdłuż łańcucha i ścięta do czterech kości. Ścięcie odejmuje piątą wagę od wszystkich, więc kość znika płynnie, a nie skokiem między
            sąsiednimi ogniwami."""
            index = {g.name.replace("mixamorig:", "").replace("mixamorig_", ""): g.index for g in body.vertex_groups}
            if name.startswith("wrist"):
                return [[(index[name.split("_")[1].capitalize() + "ForeArm"], 1.0)]] * len(centers)
            raw = np.zeros((len(centers), len(body.vertex_groups)))
            for i, c in enumerate(centers):
                pool = [ix for _co, ix, _d in kd.find_n(c, 24) if arm_w[ix] <= 0.5][:3]
                if not pool:
                    raise SystemExit("ogniwo %s %d bez skóry pod spodem" % (name, i))
                for ix in pool:
                    for g in me.vertices[ix].groups:
                        raw[i, g.group] += g.weight / len(pool)
            for thigh in ("LeftUpLeg", "RightUpLeg"):
                part = raw[:, index[thigh]] * TO_HIPS.get(name, 0.0)
                raw[:, index[thigh]] -= part
                raw[:, index["Hips"]] += part
            k = np.arange(len(centers))
            mix = np.exp(-0.5 * ((k[:, None] - k[None]) / SPREAD[name]) ** 2)
            w = mix / mix.sum(1, keepdims=True) @ raw
            w = np.maximum(w - np.sort(w, 1)[:, -5][:, None], 0.0)
            w /= w.sum(1, keepdims=True)
            return [[(int(g), float(row[g])) for g in np.nonzero(row)[0]] for row in w]
        x0, y0, size = TILE
        made = []
        report = {}
        for name, (links, step) in runs:
            length = step + SLACK["wrist" if name.startswith("wrist") else name] + 2 * LINK_WIRE
            report[name] = len(links)
            weights = link_weights(name, [c for c, _t, _n in links])
            for i, (c, t, n) in enumerate(links):
                n = (n - t * n.dot(t)).normalized()
                roll = math.radians(38 if i % 2 else -38) + rng.uniform(-0.12, 0.12)
                n2 = n * math.cos(roll) + t.cross(n) * math.sin(roll)
                b2 = t.cross(n2)
                bend = LINK_WIDTH / 2 - LINK_WIRE
                half = length / 2 - LINK_WIRE - bend
                rings = []
                for j in range(LINK_SIDES):
                    a = 2 * math.pi * (j + 0.5) / LINK_SIDES
                    ca, sa = math.cos(a), math.sin(a)
                    ring = []
                    for m in range(WIRE_SIDES):
                        q = 2 * math.pi * (m + 0.5) / WIRE_SIDES
                        r = bend + math.cos(q) * LINK_WIRE
                        ring.append(bm.verts.new(inv @ (c + t * (ca * r + (half if ca > 0 else -half)) + b2 * (sa * r) + n2 * (math.sin(q) * LINK_WIRE))))
                    rings.append(ring)
                for ring in rings:
                    for v in ring:
                        for g, w in weights[i]:
                            v[dl][g] = w
                u0, v0 = rng.uniform(0, 0.35, 2)
                for j in range(LINK_SIDES):
                    for m in range(WIRE_SIDES):
                        j2, m2 = (j + 1) % LINK_SIDES, (m + 1) % WIRE_SIDES
                        f = bm.faces.new((rings[j][m], rings[j2][m], rings[j2][m2], rings[j][m2]))
                        f.smooth = True
                        f.material_index = 0
                        made.append(f)
                        for l, (jj, mm) in zip(f.loops, ((j, m), (j + 1, m), (j + 1, m + 1), (j, m + 1))):
                            tu = (u0 + 0.6 * jj / LINK_SIDES) * (size - 2 * TILE_PAD) + TILE_PAD
                            tv = (v0 + 0.25 * mm / WIRE_SIDES) * (size - 2 * TILE_PAD) + TILE_PAD
                            l[uvl].uv = ((x0 + tu) / ATLAS, 1.0 - (y0 + tv) / ATLAS)
        bmesh.ops.recalc_face_normals(bm, faces=made)            # każde ogniwo to zamknięta bryła: normalne na zewnątrz
        bmesh.ops.triangulate(bm, faces=made)
        bm.normal_update()
        bm.to_mesh(me)
        me.update()
        bm.free()
        print("CHAINS", json.dumps(report), "trójkąty", sum(report.values()) * LINK_SIDES * WIRE_SIDES * 2)

    tidy()
    chains()
    print("FACES", len(me.polygons))
    bpy.ops.object.select_all(action="DESELECT")
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="AUTO", export_animations=False, export_apply=False)


# ---------------------------------------------------------------- kafel stali

def steel():
    """(kolor, ORM, normalne) kafla zardzewiałej stali jako tablice 0..1, wiersze od góry."""
    import numpy as np
    k = TILE[2]
    rng = np.random.default_rng(87)

    def noise(f):
        g = rng.random((f + 1, f + 1))
        g[-1], g[:, -1] = g[0], g[:, 0]
        t = np.linspace(0, f, k, endpoint=False)
        i = t.astype(int)
        u = t - i
        u = u * u * (3 - 2 * u)
        a = g[i][:, i] * (1 - u) + g[i][:, i + 1] * u
        b = g[i + 1][:, i] * (1 - u) + g[i + 1][:, i + 1] * u
        return a * (1 - u[:, None]) + b * u[:, None]
    n1 = noise(6) * 0.55 + noise(17) * 0.3 + noise(44) * 0.15
    n2 = noise(9) * 0.5 + noise(29) * 0.5
    n3 = noise(60)
    rust = np.clip((n1 - 0.50) * 6, 0, 1)
    wear = np.clip((n2 - 0.6) * 7, 0, 1) * (1 - rust)
    r, w = rust[..., None], wear[..., None]
    color = (np.array([0.20, 0.205, 0.215]) * (0.75 + 0.5 * n2[..., None]) * (1 - r)
             + np.array([0.27, 0.135, 0.07]) * (0.6 + 0.8 * n3[..., None]) * r + w * np.array([0.20, 0.20, 0.21]))
    orm = np.stack([np.full((k, k), 0.9), np.clip(0.56 + 0.30 * rust - 0.12 * wear + 0.1 * (n3 - 0.5), 0.2, 0.95), np.clip(0.9 - 0.75 * rust, 0, 1)], -1)
    h = (n1 * 0.6 + n3 * 0.4) * (0.3 + rust)
    gy, gx = np.gradient(h)
    normal = np.stack([-gx * 3, gy * 3, np.ones_like(h)], -1)    # wiersze od góry, a +Y mapy normalnych idzie w górę
    normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
    return np.clip(color, 0, 1), orm, normal * 0.5 + 0.5


def paint(path):
    import numpy as np
    from PIL import Image
    import bake_enemy_ao as glb
    doc, bin_data = glb.read_glb(path)
    mat = doc["materials"][0]
    pbr = mat["pbrMetallicRoughness"]
    slots = (pbr["baseColorTexture"], pbr["metallicRoughnessTexture"], mat["normalTexture"])
    x, y, k = TILE
    replace = {}
    for slot, tile in zip(slots, steel()):
        i = glb.texture_image(doc, slot["index"])
        im = Image.open(io.BytesIO(glb.image_bytes(doc, bin_data, i))).convert("RGB")
        if im.size != (ATLAS, ATLAS):
            raise SystemExit("atlas ciała ma %s, a kafel stali liczony jest dla %d px" % (im.size, ATLAS))
        im.paste(Image.fromarray(np.round(tile * 255).astype(np.uint8)), (x, y))
        out = io.BytesIO()
        im.save(out, "JPEG", quality=JPEG_Q, subsampling=0, optimize=True)
        replace[doc["images"][i]["bufferView"]] = out.getvalue()
        doc["images"][i]["mimeType"] = "image/jpeg"
    doc["asset"].setdefault("extras", {})["rzeznik_chains"] = {"tool": "rzeznik_chains.py"}
    glb.write_glb(path, doc, bin_data, replace)


def main():
    sys.path.insert(0, HERE)
    import bake_enemy_ao as glb
    src, dst = os.path.abspath(arg("--src", GLB)), os.path.abspath(arg("--dst", arg("--src", GLB)))
    extras = glb.read_glb(src)[0].get("asset", {}).get("extras", {})
    if "enemy_ao" in extras or "rzeznik_chains" in extras:
        raise SystemExit("%s: siatka już po wypieku AO albo z łańcuchami — najpierw `prep_enemy3d.py --only=rzeznik`" % src)
    tmp = dst + ".tmp.glb"
    try:
        subprocess.run([glb._blender(), "-b", "--factory-startup", "--python-exit-code", "1", "-P", os.path.abspath(__file__), "--", src, tmp], check=True)
        paint(tmp)
        os.replace(tmp, dst)
    finally:
        if os.path.exists(tmp):
            os.remove(tmp)
    print("OK", dst, os.path.getsize(dst))


if __name__ == "__main__":
    try:
        import bpy  # noqa: F401
    except ImportError:
        main()
    else:
        in_blender(*sys.argv[sys.argv.index("--") + 1:][:2])
