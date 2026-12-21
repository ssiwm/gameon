"""Ciągła siatka i skinning humanoidów; moduł pomocniczy generatorów Blendera.

UV pozostają na narożnikach ścian. Odległość po powierzchni zapobiega
przypisywaniu fartucha/nóg do dłoni stojącej blisko ciała w pozycji spoczynkowej.
Nie wymaga bibliotek poza bpy, bmesh i numpy dostarczanymi z Blenderem.
"""
import heapq

import bmesh
import numpy as np


def weld_seams(body):
    """Scal geometryczne szwy przed Decimate; zachowaj wyspy UV i materiały."""
    points = np.array([v.co[:] for v in body.data.vertices])
    tolerance = max(float(np.ptp(points, axis=0).max()) * 1e-6, 1e-9)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=tolerance)
    bm.to_mesh(body.data)
    bm.free()
    body.data.validate()
    body.data.update()


def drop_fragments(body, min_volume=0.001):
    """Usuń oderwane fragmenty (ENEMY_POLISH_PLAN.md E8): spójne składowe po scaleniu pozycji, których prostopadłościan otaczający
    ma mniej niż `min_volume` objętości prostopadłościanu całej siatki, np. odłamek za tylną nogą Skoczka. Osobne, ale duże części
    (kończyna Skoczka przenikająca tułów) zostają. Działa przed `weld_seams` i bez niego (składowe liczone z pozycji). Zwraca liczbę
    usuniętych ścian."""
    points = np.array([v.co[:] for v in body.data.vertices])
    tolerance = max(float(np.ptp(points, axis=0).max()) * 1e-6, 1e-9)
    _, weld = np.unique(np.round(points / tolerance).astype(np.int64), axis=0, return_inverse=True)
    weld = weld.reshape(-1)
    parent = np.arange(int(weld.max()) + 1)

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for polygon in body.data.polygons:
        ids = [int(weld[i]) for i in polygon.vertices]
        root = find(ids[0])
        for other in ids[1:]:
            r = find(other)
            if r != root:
                parent[r] = root
    roots = np.array([find(int(w)) for w in weld])
    whole = float(np.prod(np.maximum(np.ptp(points, axis=0), 1e-9)))
    drop = set()
    for root in np.unique(roots):
        part = points[roots == root]
        volume = float(np.prod(np.maximum(np.ptp(part, axis=0), 1e-9)))
        if volume < whole * min_volume:
            drop.add(int(root))
            print("FRAGMENT", len(part), "wierzchołków, środek", np.round(part.mean(axis=0), 3).tolist(),
                  "rozmiar", np.round(np.ptp(part, axis=0), 3).tolist())
    if not drop:
        return 0
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.verts.ensure_lookup_table()
    faces = [f for f in bm.faces if int(roots[f.verts[0].index]) in drop]
    bmesh.ops.delete(bm, geom=faces, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(body.data)
    bm.free()
    body.data.validate()
    body.data.update()
    return len(faces)


def _limb(bone_name):
    """Kończyna kości Mixamo: „Left arm”, „Right leg” albo None (tułów, głowa, bark)."""
    name = bone_name.split(":")[-1]
    for side in ("Left", "Right"):
        if name.startswith(side) and "Shoulder" not in name:
            if name.endswith(("Arm", "ForeArm", "Hand")):
                return side + " arm"
            if name.endswith(("UpLeg", "Leg", "Foot", "ToeBase")):
                return side + " leg"
    return None


def vertex_limbs(body, min_share=0.25):
    """Kończyna każdego wierzchołka: ta z największą sumą wag, jeśli ma co najmniej `min_share`; inaczej None (tułów)."""
    names = {g.index: g.name for g in body.vertex_groups}
    out = []
    for vertex in body.data.vertices:
        share = {}
        for g in vertex.groups:
            limb = _limb(names[g.group])
            if limb is not None:
                share[limb] = share.get(limb, 0.0) + g.weight
        best = max(share, key=share.get, default=None)
        out.append(best if best is not None and share[best] >= min_share else None)
    return out


def cut_limb_bridges(body):
    """Usuń trójkąty-mostki między kończynami i to, co po nich odpada (raport Skoczek-AAA V1). Mostek to ściana, której wierzchołki należą
    do dwóch różnych kończyn: w ruchu kości idą w różne strony i taka ściana rozciąga się w długie płaskie ostrze. U Skoczka z Tripo to
    pierścienie przy kolanach: przednia goleń z pazurami ma poniżej pierścienia wagi dłoni (auto-rig przypiął ją do najbliższej ręki), a nad nim
    wagi uda. Prawa goleń to osobna skorupa (dawna „przenikająca kończyna” z E8), lewa jest zrośnięta z kolanem. Gra stawia IK tylko dłonie
    i tylne stopy, więc takie golenie nie mają własnej kości — po wycięciu mostków zostaje jedna duża składowa ciała, a mniejsze części
    (golenie) idą precz. Zwraca pozycje wierzchołków na brzegu cięcia (do `cap_cut_holes`) i liczbę usuniętych ścian."""
    limbs = vertex_limbs(body)
    me = body.data
    bridge = [len({limbs[i] for i in p.vertices} - {None}) > 1 for p in me.polygons]
    points = np.array([v.co[:] for v in me.vertices])
    tolerance = max(float(np.ptp(points, axis=0).max()) * 1e-6, 1e-9)
    _, weld = np.unique(np.round(points / tolerance).astype(np.int64), axis=0, return_inverse=True)
    weld = weld.reshape(-1)
    parent = np.arange(int(weld.max()) + 1)

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    for p, is_bridge in zip(me.polygons, bridge):
        if is_bridge:
            continue
        ids = [int(weld[i]) for i in p.vertices]
        r = find(ids[0])
        for other in ids[1:]:
            q = find(other)
            if q != r:
                parent[q] = r
    face_root = [find(int(weld[p.vertices[0]])) for p in me.polygons]
    sizes = {}
    for p, is_bridge, r in zip(me.polygons, bridge, face_root):
        if not is_bridge:
            sizes[r] = sizes.get(r, 0) + 1
    keep = max(sizes, key=sizes.get)
    drop = {p.index for p, is_bridge, r in zip(me.polygons, bridge, face_root) if is_bridge or r != keep}
    kept_verts = {i for p in me.polygons if p.index not in drop for i in p.vertices}
    rim = {tuple(np.round(points[i] / tolerance).astype(np.int64)) for p in me.polygons if p.index in drop for i in p.vertices
           if i in kept_verts}
    for r, n in sorted(sizes.items(), key=lambda item: -item[1]):
        if r != keep:
            print("LIMB PART", n, "ścian")
    print("LIMB BRIDGES", sum(bridge), "mostków, usunięto", len(drop), "ścian, brzeg cięcia", len(rim), "wierzchołków")
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.faces[i] for i in sorted(drop)], context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    me.validate()
    me.update()
    return rim, tolerance, len(drop)


def cap_cut_holes(body, rim, tolerance):
    """Zamknij otwory po `cut_limb_bridges` (po `weld_seams`, kiedy brzeg cięcia jest jedną pętlą): wypełnij pętle otwartych krawędzi, których
    oba końce leżą na brzegu cięcia, i nadaj nowym ścianom UV i materiał sąsiadów — zaślepka ma kolor skóry z brzegu, a nie piksel z rogu
    tekstury. Inne otwarte brzegi siatki (zostawione przez Tripo) zostają bez zmian. Zwraca liczbę nowych ścian."""
    me = body.data
    bm = bmesh.new()
    bm.from_mesh(me)

    def on_rim(v):
        return tuple(np.round(np.array(v.co[:]) / tolerance).astype(np.int64)) in rim

    edges = [e for e in bm.edges if e.is_boundary and on_rim(e.verts[0]) and on_rim(e.verts[1])]
    before = set(bm.faces)
    bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    new = [f for f in bm.faces if f not in before]
    if new:
        bmesh.ops.triangulate(bm, faces=new)
        new = [f for f in bm.faces if f not in before]
        uv = bm.loops.layers.uv.active
        for f in new:
            old = [g for v in f.verts for g in v.link_faces if g not in new]
            if old:
                f.material_index = old[0].material_index
            for loop in f.loops:
                src = next((l for l in loop.vert.link_loops if l.face not in new), None)
                if src is not None and uv is not None:
                    loop[uv].uv = src[uv].uv
    print("CAP", len(edges), "krawędzi brzegu,", len(new), "nowych ścian")
    bm.to_mesh(me)
    bm.free()
    me.validate()
    me.update()
    return len(new)


def transfer_normals(body, source):
    """Normalne narożników z pełnej siatki źródła (Data Transfer, najbliższa ściana z interpolacją; ENEMY_POLISH_PLAN.md E8).
    Scalenie szwów i Decimate nie wygładzają wtedy ostrych krawędzi źródła ani nie łamią cieniowania na dawnych granicach wysp UV.
    `source` — kopia siatki sprzed scalenia, w tym samym układzie co `body` (bez modyfikatorów)."""
    import bpy
    body.data.shade_smooth()
    mod = body.modifiers.new("normals", "DATA_TRANSFER")
    mod.object = source
    mod.use_object_transform = True
    mod.use_loop_data = True
    mod.data_types_loops = {"CUSTOM_NORMAL"}
    mod.loop_mapping = "POLYINTERP_NEAREST"
    bpy.context.view_layer.objects.active = body
    while body.modifiers[0] != mod:
        bpy.ops.object.modifier_move_up(modifier=mod.name)
    bpy.ops.object.modifier_apply(modifier=mod.name)


def smooth_chain_weights(body, chain, region, iterations, factor):
    """Wygładza podział wag między kośćmi łańcucha `chain` (np. kręgi szyi i głowy) po sąsiadach na powierzchni: zgięcie rozkłada się
    na dłuższy odcinek skóry zamiast łamać się w jednym pasie trójkątów (skinning liniowy zgniata go wtedy do kilkunastu procent długości).
    Suma wag łańcucha w każdym wierzchołku zostaje, więc wagi żuchwy, uszu i łap się nie zmieniają; siła rośnie z udziałem kości `region`
    (0 poza nim). Wołać po Decimate i przed `normalize_weights`. Zwraca liczbę zmienionych wierzchołków."""
    names = [g.name for g in body.vertex_groups]
    present = [n for n in chain if n in names]
    cols = [names.index(n) for n in present]
    reg = [names.index(n) for n in present if n in region]
    if len(cols) < 2 or not reg:
        raise RuntimeError("Brak kości łańcucha w grupach wierzchołków: %s" % (chain,))
    nv = len(body.data.vertices)
    w = np.zeros((nv, len(names)))
    for vertex in body.data.vertices:
        for g in vertex.groups:
            w[vertex.index, g.group] = g.weight
    edges = np.empty(len(body.data.edges) * 2, dtype=np.int64)
    body.data.edges.foreach_get("vertices", edges)
    edges = edges.reshape(-1, 2)
    total = w[:, cols].sum(1)
    inside = total > 1e-6
    part = np.where(inside[:, None], w[:, cols] / np.maximum(total, 1e-12)[:, None], 0.0)
    strength = factor * np.clip(w[:, reg].sum(1) / 0.5, 0.0, 1.0)
    # sąsiedzi tylko spoza łańcucha się nie liczą (np. czubek żuchwy bez kręgów): średnia z wierzchołków, które mają wagi łańcucha
    a, b = edges[:, 0], edges[:, 1]
    keep = inside[a] & inside[b]
    a, b = a[keep], b[keep]
    count = np.bincount(np.concatenate((a, b)), minlength=nv).astype(float)
    for _ in range(iterations):
        acc = np.zeros_like(part)
        np.add.at(acc, a, part[b])
        np.add.at(acc, b, part[a])
        mean = np.where(count[:, None] > 0, acc / np.maximum(count, 1.0)[:, None], part)
        part = part + strength[:, None] * (mean - part)
    new = part * total[:, None]
    changed = 0
    for index in np.nonzero(inside & (strength > 0))[0]:
        for j, col in enumerate(cols):
            value = float(new[index, j])
            if value > 1e-6:
                body.vertex_groups[col].add([int(index)], value, "REPLACE")
            elif w[index, col] > 0:
                body.vertex_groups[col].remove([int(index)])
        changed += 1
    return changed


def normalize_weights(body):
    """Decimate interpoluje wagi: ogranicz i normalizuj po jego zastosowaniu."""
    for vertex in body.data.vertices:
        weights = sorted(((g.group, g.weight) for g in vertex.groups if g.weight > 1e-7),
                         key=lambda item: -item[1])[:4]
        total = sum(weight for _, weight in weights)
        if total <= 0:
            raise RuntimeError("Wierzchołek bez wag: %s" % vertex.index)
        for group in list(vertex.groups):
            body.vertex_groups[group.group].remove([vertex.index])
        for group, weight in weights:
            body.vertex_groups[group].add([vertex.index], weight / total, "REPLACE")


def skin_by_surface_distance(body, arm, rigid_materials=None):
    """Deterministyczny skinning po połączonej powierzchni, maks. cztery kości.

Pięć nasion na odcinek kości, Dijkstra po krawędziach i miękki spadek wpływu.
Luźne detale bez ścieżki używają odległości przestrzennej z karą. Rekwizyt
może mieć jawne przypisanie materiał -> kość i nie łączy grafu z ciałem.
"""
    rigid_materials = rigid_materials or {}
    points = np.array([(body.matrix_world @ v.co)[:] for v in body.data.vertices])
    height = float(np.ptp(points, axis=0).max())
    rigid = {}
    used = set()
    for polygon in body.data.polygons:
        bone_name = rigid_materials.get(polygon.material_index)
        for index in polygon.vertices:
            if bone_name is None:
                used.add(index)
            else:
                rigid[index] = bone_name
    if not used or used.intersection(rigid):
        raise RuntimeError("Brak ciała albo wspólne wierzchołki ciała i rekwizytu")
    used = np.array(sorted(used), dtype=np.int64)
    adjacency = [{} for _ in points]
    for edge in body.data.edges:
        a, b = edge.vertices
        if a in rigid or b in rigid:
            continue
        length = float(np.linalg.norm(points[a] - points[b]))
        adjacency[a][b] = length
        adjacency[b][a] = length
    names, segments = [], []
    for bone in arm.data.bones:
        if bone.name.endswith(":Root"):
            continue
        a = np.array(arm.matrix_world @ bone.head_local)
        b = np.array(arm.matrix_world @ bone.tail_local)
        # glTF nie zapisuje końców liści; importer przedłuża Hand o całe
        # przedramię. Do wag użyj długości z rig_trellis, bez zmiany inverse bind.
        if bone.name.endswith(("Hand", "ToeBase")):
            length = height * (0.08 if bone.name.endswith("Hand") else 0.04)
            b = a + (b - a) / max(float(np.linalg.norm(b - a)), 1e-9) * length
        names.append(bone.name)
        segments.append((a, b))
    distances = np.empty((len(points), len(names)))
    for k, (a, b) in enumerate(segments):
        ab = b - a
        t = np.clip(((points - a) @ ab) / max(float(ab @ ab), 1e-12), 0.0, 1.0)
        spatial = np.linalg.norm(points - a - t[:, None] * ab, axis=1)
        surface = np.full(len(points), np.inf)
        queue = []
        for fraction in (0.0, 0.25, 0.5, 0.75, 1.0):
            sample = a + ab * fraction
            nearest = int(used[np.argmin(np.sum((points[used] - sample) ** 2, axis=1))])
            cost = float(np.linalg.norm(points[nearest] - sample))
            if cost < surface[nearest]:
                surface[nearest] = cost
                heapq.heappush(queue, (cost, nearest))
        while queue:
            distance, index = heapq.heappop(queue)
            if distance > surface[index] + 1e-12:
                continue
            for neighbour, length in adjacency[index].items():
                candidate = distance + length
                if candidate < surface[neighbour]:
                    surface[neighbour] = candidate
                    heapq.heappush(queue, (candidate, neighbour))
        distances[:, k] = np.where(np.isfinite(surface), surface, spatial + height * 0.25)
    weights = 1.0 / (distances + height * 0.025) ** 4
    for group in list(body.vertex_groups):
        body.vertex_groups.remove(group)
    groups = [body.vertex_groups.new(name=name) for name in names]
    for index in range(len(points)):
        if index in rigid:
            groups[names.index(rigid[index])].add([index], 1.0, "REPLACE")
            continue
        keep = np.argsort(-weights[index])[:4]
        values = weights[index, keep]
        values /= values.sum()
        for group, weight in zip(keep, values):
            groups[group].add([index], float(weight), "REPLACE")
    print("SURFACE WEIGHTS", len(points), "vertices,", len(names), "bones")
