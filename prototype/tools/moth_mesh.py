"""Siatka Ćmy (raport Cma-AAA etap 4): ten sam model co dotąd (`art_src/enemies/tripo/cma_01.glb`), ale trójkąty idą tam, gdzie widać kształt.

Wywołuje `prep_enemy3d.py` (`--moth`); samodzielnie: blender -b --factory-startup -P prototype/tools/moth_mesh.py -- SRC.glb DST.glb [--faces=2000] [--tex=512] [--rot=-90]
Zwykła decymacja (1000 trójkątów z 57 tys.) gubiła łuk skrzydeł, czułki i głowę, a atlas Tripo z setkami wysp rozmazywał się w ostre smugi, bo krawędzie
szły w poprzek wysp. Tutaj tułów, głowa i czułki dostają osobny budżet, siatka nowe UV z kilkunastoma dużymi wyspami, a kolor, normalne i ORM są
wypieczone z pełnego źródła. Układ osi, wielkość i środek jak w `prep_enemy3d.py` (rozpiętość w x, stoi na z = 0): od nich zależy zawias skrzydeł.
"""
import math
import os
import sys

BODY_X = 0.030          ## |x| do tej wartości to tułów, głowa i czułki (jednostki źródła; rozpiętość 0,222)
SHARE = (0.42, 0.48, 0.10)   ## części budżetu trójkątów: skrzydła, tułów z głową, czułki
FEELER_Z = 0.146        ## czułki: tułów powyżej tej wysokości
SMOOTH = 60             ## przebiegi wygładzania błony
BAKE = 2                ## wypiek w dwukrotnej wielkości, potem zmniejszenie (gładkie krawędzie wzoru)
CAGE = 0.006


def prepare(src, dst, faces=2000, tex=512, rot=-90.0):
    import bmesh
    import bpy
    from mathutils import Matrix
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    from enemy_mesh_repair import weld_seams

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    high = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    for o in list(bpy.data.objects):
        if o is not high and o.type == "MESH":
            bpy.data.objects.remove(o, do_unlink=True)
    r = Matrix.Rotation(math.radians(rot), 4, "Z") @ high.matrix_world
    high.parent = None
    high.matrix_world = Matrix.Identity(4)
    high.data.transform(r)
    co = [v.co for v in high.data.vertices]
    mid = [(min(c[i] for c in co) + max(c[i] for c in co)) / 2 for i in range(3)]
    high.data.transform(Matrix.Translation((-mid[0], -mid[1], -min(c.z for c in co))))

    low = high.copy()
    low.data = high.data.copy()
    bpy.context.scene.collection.objects.link(low)
    weld_seams(low)

    # Wypukłości żyłek i plam na błonie przenosi mapa normalnych; bez wygładzenia (tylko w grubości, y) Decimate oddaje im trójkąty z obrysu skrzydła.
    membrane = low.vertex_groups.new(name="membrane")
    for v in low.data.vertices:
        w = min(max((abs(v.co.x) - BODY_X) / 0.012, 0.0), 1.0)
        if w > 0.0:
            membrane.add([v.index], w, "REPLACE")
    bpy.context.view_layer.objects.active = low
    sm = low.modifiers.new("membrane", "SMOOTH")
    sm.vertex_group = "membrane"
    sm.use_x = sm.use_z = False
    sm.factor = 0.5
    sm.iterations = SMOOTH
    bpy.ops.object.modifier_apply(modifier=sm.name)
    low.vertex_groups.clear()

    def part(p):
        return 0 if abs(p.x) >= BODY_X else (1 if p.z < FEELER_Z else 2)

    def reduce_part(which, budget):
        """Decymacja samej części: reszta siatki stoi, więc styk tułowia i skrzydeł się nie rozrywa."""
        bpy.ops.object.select_all(action="DESELECT")
        low.select_set(True)
        bpy.context.view_layer.objects.active = low
        bpy.ops.object.mode_set(mode="EDIT")
        bm = bmesh.from_edit_mesh(low.data)
        bm.select_mode = {"FACE"}
        n = 0
        for f in bm.faces:
            pick = part(f.calc_center_median()) == which
            f.select_set(pick)
            n += len(f.verts) - 2 if pick else 0
        bmesh.update_edit_mesh(low.data)
        bpy.ops.mesh.decimate(ratio=min(1.0, budget / max(n, 1)))
        bpy.ops.object.mode_set(mode="OBJECT")

    def count():
        low.data.calc_loop_triangles()
        return len(low.data.loop_triangles)

    # dwa przejścia: przy samym styku pierwsza decymacja zostawia gęsty pas, bo druga część jeszcze nie jest uproszczona
    # „ratio” liczy się od krawędzi, więc wynik trochę mija budżet: trzecie przejście dociąga go od góry
    for k in (6.0, 1.6, 1.0):
        for i in range(3):
            reduce_part(i, faces * SHARE[i] * k)
    while count() > faces:
        over = faces / count()
        bpy.context.view_layer.objects.active = low
        m = low.modifiers.new("dec", "DECIMATE")
        m.ratio = over * 0.998
        bpy.ops.object.modifier_apply(modifier=m.name)
    low.data.validate()

    # nowe UV: skrzydła to po jednej wyspie na stronę, futro kilka większych
    while low.data.uv_layers:
        low.data.uv_layers.remove(low.data.uv_layers[0])
    low.data.uv_layers.new(name="UVMap")
    if low.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    low.data.polygons.foreach_set("use_smooth", [True] * len(low.data.polygons))
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(72), island_margin=0.006, area_weight=0.6)
    bpy.ops.object.mode_set(mode="OBJECT")

    old = high.data.materials[0]
    img = {}
    for n in old.node_tree.nodes:
        if n.type == "TEX_IMAGE":
            img[n.image.name.split("_")[0]] = n.image
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = 8
    sc.cycles.seed = 0
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = CAGE
    sc.render.bake.max_ray_distance = CAGE * 2.5
    sc.render.bake.margin_type = "EXTEND"

    mat = bpy.data.materials.new("cma")
    mat.use_nodes = True
    mat.use_backface_culling = True         # jak dotąd: skrzydła mają obie strony w siatce, a jeden tryb cull to jeden wariant potoku
    low.data.materials.clear()
    low.data.materials.append(mat)
    tree = mat.node_tree
    bsdf = next(n for n in tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Metallic"].default_value = 0.0

    def bake(name, source, srgb):
        out = bpy.data.images.new(name, tex * BAKE, tex * BAKE, alpha=False)
        out.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
        node = tree.nodes.new("ShaderNodeTexImage")
        node.image = out
        tree.nodes.active = node
        # Z odległości gry ćma ma kilkanaście pikseli i czyta mipmapy 8–16 px: puste tło atlasu przyciemniało i nabłyszczało wtedy skrzydła. Kolor i ORM
        # rozciągnięte na cały atlas; normalne mają pod spodem neutralne tło
        sc.render.bake.margin = 8 * BAKE if source is None else tex * BAKE
        bpy.ops.object.select_all(action="DESELECT")
        high.select_set(True)
        low.select_set(True)
        bpy.context.view_layer.objects.active = low
        if source is None:
            bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
        else:
            t = old.node_tree
            surface = next(n for n in t.nodes if n.type == "OUTPUT_MATERIAL").inputs["Surface"]
            was = surface.links[0].from_socket
            tn = t.nodes.new("ShaderNodeTexImage")
            tn.image = source
            em = t.nodes.new("ShaderNodeEmission")
            t.links.new(tn.outputs["Color"], em.inputs["Color"])
            t.links.new(em.outputs["Emission"], surface)
            bpy.ops.object.bake(type="EMIT")
            t.links.new(was, surface)
        out.scale(tex, tex)
        out.pack()
        return node

    color = bake("Color", img["Color"], True)
    orm = bake("ORM", img["ORM"], False)
    normal = bake("Normal", None, False)
    tree.links.new(color.outputs["Color"], bsdf.inputs["Base Color"])
    sep = tree.nodes.new("ShaderNodeSeparateColor")
    tree.links.new(orm.outputs["Color"], sep.inputs["Color"])
    tree.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    nm = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(normal.outputs["Color"], nm.inputs["Color"])
    tree.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    # AO z kanału R: eksporter glTF bierze je z grupy o tej nazwie
    group = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    group.interface.new_socket("Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gn = tree.nodes.new("ShaderNodeGroup")
    gn.node_tree = group
    tree.links.new(sep.outputs["Red"], gn.inputs["Occlusion"])

    bpy.data.objects.remove(high, do_unlink=True)
    low.name = low.data.name = "cma"
    parts = [part(p.center) for p in low.data.polygons]
    print("FACES", count(), "skrzydła, tułów, czułki:", [parts.count(i) for i in range(3)])
    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=92,
                              export_animations=False, export_apply=False)
    print("OK", dst)


if __name__ == "__main__":
    a = sys.argv[sys.argv.index("--") + 1:]
    opt = dict(x[2:].split("=") for x in a if x.startswith("--"))
    prepare(a[0], a[1], int(opt.get("faces", 2000)), int(opt.get("tex", 512)), float(opt.get("rot", -90.0)))
