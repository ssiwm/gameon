"""Generator 6 dodatków 3D PBR+ORM postaci graczy (HEADS & BACKS) z remeshowanych modeli Meshy-7:
    prototype/art/char3d/acc_head_{goggles,headlamp,nvg}.glb
    prototype/art/char3d/acc_back_{radio,flares,lantern}.glb

Uruchomienie:
    blender -b -P prototype/tools/gen_char_acc.py

Konwencje układu współrzędnych w Blenderze (Z w górę, +X przód, +Y lewa strona):
- Dodatki HEADS: układ głowy wokół kości `mixamorig:Head` (czubek/czoło hełmu x≈+0,115, z≈+0,115); elastyczny pasek
  ciasno otacza profil hełmu (zero szpary na skroniach) i wpina się bezpośrednio w uszka gogli/lampy/NVG.
- Dodatki BACKS: układ plecaka/butli za kością `mixamorig:Spine2` (tył plecaka x≈0, środek pleców y=0, z=0),
  każdy z realnym mocowaniem (paski/karabińczyk) i przesunięciem omijającym krzyż medyka oraz warkocz.
"""
import math
import os
import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
MESHY_DIR = os.path.join(REPO, "art_src", "char_acc", "meshy")
OUT_DIR = os.path.join(os.path.dirname(HERE), "art", "char3d")
TEX_SIZE = 1024


def _clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _mesh_obj(name, bm, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mat)
    return ob


def _gltf_ao_group():
    ng = bpy.data.node_groups.get("glTF Material Output")
    if ng is None:
        ng = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
        ng.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    return ng


def _solid_pbr_mat(name, base_rgba, rough=0.82, metal=0.0):
    """Prosty, spójny materiał PBR dla dodatkowych pasków/anteny/karabińczyka z 16×16 ORM (zgodny z PALETTE_SHADER i tex_vram)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bs = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bs.inputs["Base Color"].default_value = base_rgba
    orm = bpy.data.images.new(name + "_orm", 16, 16)
    orm.colorspace_settings.name = "Non-Color"
    orm.pixels[:] = [0.92, rough, metal, 1.0] * 256
    orm.pack()
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = orm
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tx.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Green"], bs.inputs["Roughness"])
    nt.links.new(sep.outputs["Blue"], bs.inputs["Metallic"])
    ao_g = nt.nodes.new("ShaderNodeGroup")
    ao_g.node_tree = _gltf_ao_group()
    nt.links.new(sep.outputs["Red"], ao_g.inputs["Occlusion"])
    return mat


def _helmet_strap(mat, zc=0.0, width=0.022, thick=0.0045, rx=0.120, ry=0.108, a0_deg=24.0, seg=40, crown_strap=False):
    """Elastyczny pasek ciasno obejmujący jednostkową czaszę hełmu wokół (0, 0, zc) — bez odstających „rogów”,
    dopasowywany per-postać 3D skalą w `char3d.gd` (`ACC_FIT`) dokładnie do zmierzonych wymiarów hełmu/kaptura."""
    bm = bmesh.new()
    rings = []
    start = math.radians(a0_deg)
    end = math.radians(360.0 - a0_deg)
    for i in range(seg + 1):
        a = start + (end - start) * i / seg
        ca, sa = math.cos(a), math.sin(a)
        rear_k = max(0.0, -ca)
        # gładki owal przylegający ciasno do skorupy hełmu (końce schodzą do wewnątrz w obudowę gogli/lampy!)
        end_tuck = 1.0 - 0.04 * (max(0.0, ca) ** 3)
        r_x = (rx + 0.003 * rear_k) * end_tuck
        r_y = ry * end_tuck
        z_drop = -0.015 * rear_k
        c_out = Vector((r_x * ca, r_y * sa, zc + z_drop))
        c_in = Vector(((r_x - thick) * ca, (r_y - thick) * sa, zc + z_drop))
        hw = width * 0.5
        rings.append([
            bm.verts.new(c_out + Vector((0, 0, -hw))),
            bm.verts.new(c_out + Vector((0, 0, hw))),
            bm.verts.new(c_in + Vector((0, 0, hw))),
            bm.verts.new(c_in + Vector((0, 0, -hw))),
        ])
    for ra, rb in zip(rings, rings[1:]):
        for k in range(4):
            bm.faces.new((ra[k], rb[k], rb[(k + 1) % 4], ra[(k + 1) % 4]))
    bm.faces.new((rings[0][3], rings[0][2], rings[0][1], rings[0][0]))
    bm.faces.new((rings[-1][0], rings[-1][1], rings[-1][2], rings[-1][3]))
    if crown_strap:
        c_rings = []
        hw_c = width * 0.38
        for i in range(21):
            t = i / 20.0
            phi = math.radians(14.0 + 152.0 * t)
            x_c = (rx * 0.98) * math.cos(phi)
            z_c = zc + 0.098 * math.sin(phi) - 0.008 * (1.0 - math.sin(phi))
            n_out = Vector((math.cos(phi), 0.0, math.sin(phi))).normalized()
            p_o = Vector((x_c, 0.0, z_c))
            p_i = p_o - n_out * thick
            c_rings.append([
                bm.verts.new(p_o + Vector((0, -hw_c, 0))),
                bm.verts.new(p_o + Vector((0, hw_c, 0))),
                bm.verts.new(p_i + Vector((0, hw_c, 0))),
                bm.verts.new(p_i + Vector((0, -hw_c, 0))),
            ])
        for ra, rb in zip(c_rings, c_rings[1:]):
            for k in range(4):
                bm.faces.new((ra[k], rb[k], rb[(k + 1) % 4], ra[(k + 1) % 4]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _mesh_obj("strap", bm, mat)


def _cyl_mesh(name, r1, r2, length, loc, rot_xyz, mat, seg=12):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r1, radius2=r2, depth=length)
    R = Matrix.Rotation(math.radians(rot_xyz[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot_xyz[1]), 4, "Y") @ Matrix.Rotation(math.radians(rot_xyz[0]), 4, "X")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(loc) @ R, verts=bm.verts)
    return _mesh_obj(name, bm, mat)


def _box_mesh(name, size, loc, rot_xyz, mat, bevel=0.003):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=Vector(size), verts=bm.verts)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect="EDGES")
    R = Matrix.Rotation(math.radians(rot_xyz[2]), 4, "Z") @ Matrix.Rotation(math.radians(rot_xyz[1]), 4, "Y") @ Matrix.Rotation(math.radians(rot_xyz[0]), 4, "X")
    bmesh.ops.transform(bm, matrix=Matrix.Translation(loc) @ R, verts=bm.verts)
    return _mesh_obj(name, bm, mat)


def _import_meshy(name, target_dim, axis="y", yaw_deg=90.0, pitch_deg=0.0, roll_deg=0.0, offset=(0, 0, 0), depth_scale=1.0):
    """Importuje remeshowany model Meshy-7, ustawia skalę, orientację i nazwy tekstur PBR pod tex_vram.py."""
    src = os.path.join(MESHY_DIR, name + ".glb")
    if not os.path.exists(src):
        raise FileNotFoundError("Brak modelu Meshy: " + src)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=src)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.parent = None
    for x in new:
        if x != ob:
            bpy.data.objects.remove(x, do_unlink=True)
    ob.name = name
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    # Skaluj do docelowego rozmiaru fizycznego (przed obrotem: Meshy ma szerokość w X, głębokość w Y, wysokość w Z)
    vs = [v.co for v in ob.data.vertices]
    lo = Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi = Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    c = (lo + hi) * 0.5
    sz = hi - lo
    ref = {"x": sz.x, "y": sz.y, "z": sz.z, "w": sz.x, "d": sz.y, "h": sz.z}[axis]
    k = target_dim / max(ref, 1e-4)
    S = Matrix.Diagonal((k, k * depth_scale, k, 1.0))
    R = (Matrix.Rotation(math.radians(yaw_deg), 4, "Z")
         @ Matrix.Rotation(math.radians(pitch_deg), 4, "Y")
         @ Matrix.Rotation(math.radians(roll_deg), 4, "X"))
    ob.data.transform(Matrix.Translation(offset) @ R @ S @ Matrix.Translation(-c))
    # Przeskaluj tekstury Meshy 2K → 1024px WebP i nazwij jawnie pod tex_vram.py + glTF AO
    for mt in ob.data.materials:
        if mt is None or mt.node_tree is None:
            continue
        nt = mt.node_tree
        bs = next((n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"), None)
        if bs is None:
            continue
        for sk_name, suf in (("Base Color", "_albedo"), ("Roughness", "_orm")):
            for lk in bs.inputs[sk_name].links:
                fn = lk.from_node
                tex = fn if fn.type == "TEX_IMAGE" else (fn.inputs["Color"].links[0].from_node if fn.type == "SEPARATE_COLOR" and fn.inputs["Color"].links else None)
                if tex is not None and tex.type == "TEX_IMAGE" and tex.image:
                    im = tex.image
                    im.name = name + suf
                    if im.size[0] > TEX_SIZE or im.size[1] > TEX_SIZE:
                        im.scale(min(TEX_SIZE, im.size[0]), min(TEX_SIZE, im.size[1]))
                    if suf == "_orm":
                        # Upewnij się, że kanał R ma AO (Meshy ORM ma R=1 lub AO) i jest podpięty do glTF Occlusion
                        ao_g = nt.nodes.new("ShaderNodeGroup")
                        ao_g.node_tree = _gltf_ao_group()
                        if fn.type == "SEPARATE_COLOR":
                            nt.links.new(fn.outputs["Red"], ao_g.inputs["Occlusion"])
        for n in nt.nodes:
            if n.type == "NORMAL_MAP":
                for lk in n.inputs["Color"].links:
                    tex = lk.from_node
                    if tex.type == "TEX_IMAGE" and tex.image:
                        im = tex.image
                        im.name = name + "_normal"
                        if im.size[0] > TEX_SIZE or im.size[1] > TEX_SIZE:
                            im.scale(min(TEX_SIZE, im.size[0]), min(TEX_SIZE, im.size[1]))
    return ob


def _export_acc(name):
    os.makedirs(OUT_DIR, exist_ok=True)
    dst = os.path.join(OUT_DIR, name + ".glb")
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        use_selection=True,
        export_image_format="WEBP",
        export_image_quality=88,
        export_animations=False,
        export_apply=True,
    )
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in objs)
    print("OK %s tris=%d size=%dKB" % (dst, tris, os.path.getsize(dst) // 1024))


def build_goggles():
    _clear_scene()
    # Autentyczne gogle wojskowe 1987: wycentrowane na jednostkowej czaszy (0,0,0), pasek ciasno wpuszczony w oprawkę bez odstających „uszu”
    _import_meshy("acc_head_goggles", target_dim=0.144, axis="w", yaw_deg=90.0, pitch_deg=-10.0,
                  offset=(0.114, 0.0, 0.008), depth_scale=1.00)
    strap_mat = _solid_pbr_mat("acc_goggles_strap", (0.14, 0.15, 0.11, 1.0), rough=0.88, metal=0.0)
    buckle_mat = _solid_pbr_mat("acc_goggles_buckle", (0.18, 0.19, 0.19, 1.0), rough=0.38, metal=0.85)
    _helmet_strap(strap_mat, zc=0.0, width=0.020, thick=0.0040, rx=0.114, ry=0.102, a0_deg=38.0)
    for sgn in (-1.0, 1.0):
        _box_mesh("buckle_" + ("L" if sgn > 0 else "R"), (0.012, 0.005, 0.024), (0.018, sgn * 0.100, -0.002), (0, 0, sgn * 10), buckle_mat, bevel=0.0015)
    _export_acc("acc_head_goggles")


def build_headlamp():
    _clear_scene()
    # Lampa czołowa 1987 wycentrowana na jednostkowej czaszy (0,0,0) + ciasny pasek 360° z górną taśmą i tylnym zasobnikiem
    _import_meshy("acc_head_headlamp", target_dim=0.060, axis="h", yaw_deg=90.0, pitch_deg=4.0,
                  offset=(0.120, 0.0, 0.012))
    strap_mat = _solid_pbr_mat("acc_headlamp_strap", (0.11, 0.12, 0.10, 1.0), rough=0.86, metal=0.0)
    pack_mat = _solid_pbr_mat("acc_headlamp_pack", (0.09, 0.10, 0.09, 1.0), rough=0.58, metal=0.25)
    _helmet_strap(strap_mat, zc=0.0, width=0.019, thick=0.0040, rx=0.115, ry=0.102, a0_deg=14.0, crown_strap=True)
    _box_mesh("rear_pack", (0.022, 0.048, 0.036), (-0.116, 0.0, -0.012), (0, -10, 0), pack_mat, bevel=0.004)
    _export_acc("acc_head_headlamp")


def build_nvg():
    _clear_scene()
    # Autentyczne PNV-57E na jednostkowej czaszy (0,0,0): ciemne tubusy + solidny stalowy wspornik czołowy + smukła uprząż 360° (zero odstających „uszu” w K3!)
    _import_meshy("acc_head_nvg", target_dim=0.118, axis="w", yaw_deg=90.0, pitch_deg=-4.0,
                  offset=(0.128, 0.0, 0.014))
    strap_mat = _solid_pbr_mat("acc_nvg_strap", (0.08, 0.08, 0.08, 1.0), rough=0.86, metal=0.0)
    pack_mat = _solid_pbr_mat("acc_nvg_pack", (0.10, 0.11, 0.10, 1.0), rough=0.60, metal=0.35)
    mount_mat = _solid_pbr_mat("acc_nvg_mount", (0.14, 0.15, 0.15, 1.0), rough=0.36, metal=0.86)
    _helmet_strap(strap_mat, zc=0.0, width=0.020, thick=0.0038, rx=0.114, ry=0.101, a0_deg=14.0, crown_strap=True)
    # Stalowa płyta montażowa i ramię łączące pasek na czole z tubusami NVG (koniec „oczu ślimaka” bez mocowania!)
    _box_mesh("nvg_shroud", (0.012, 0.044, 0.046), (0.113, 0.0, 0.004), (0, -8, 0), mount_mat, bevel=0.002)
    _box_mesh("nvg_arm", (0.028, 0.022, 0.016), (0.122, 0.0, 0.010), (0, -4, 0), mount_mat, bevel=0.002)
    _box_mesh("nvg_battery", (0.018, 0.046, 0.036), (-0.112, 0.0, -0.010), (0, -10, 0), pack_mat, bevel=0.0035)
    _export_acc("acc_head_nvg")


def build_radio():
    _clear_scene()
    # Radiostacja R-107 z płaszczyzną montażu na x=0: solidne 2 taśmy mocujące + pogrubiona antena bez zrywania aliasingiem w dystansie!
    _import_meshy("acc_back_radio", target_dim=0.185, axis="h", yaw_deg=-90.0,
                  offset=(-0.036, 0.0, 0.0))
    ant_mat = _solid_pbr_mat("acc_radio_ant", (0.09, 0.09, 0.09, 1.0), rough=0.40, metal=0.85)
    tip_mat = _solid_pbr_mat("acc_radio_tip", (0.10, 0.10, 0.10, 1.0), rough=0.62, metal=0.10)
    strap_mat = _solid_pbr_mat("acc_radio_strap", (0.14, 0.12, 0.09, 1.0), rough=0.86, metal=0.0)
    buckle_mat = _solid_pbr_mat("acc_radio_buckle", (0.24, 0.25, 0.26, 1.0), rough=0.36, metal=0.88)
    for dz in (-0.045, 0.042):
        _box_mesh("radio_strap_" + ("hi" if dz > 0 else "lo"), (0.115, 0.126, 0.018), (0.015, 0.0, dz), (0, 0, 0), strap_mat, bevel=0.002)
        _box_mesh("radio_buckle_" + ("hi" if dz > 0 else "lo"), (0.008, 0.024, 0.024), (-0.048, 0.0, dz), (0, 0, 0), buckle_mat, bevel=0.0015)
    _cyl_mesh("whip_base", 0.0095, 0.0075, 0.034, (-0.038, 0.036, 0.105), (4, -5, 0), ant_mat, seg=10)
    _cyl_mesh("whip_rod", 0.0062, 0.0034, 0.54, (-0.060, 0.056, 0.385), (4, -5, 0), ant_mat, seg=10)
    _cyl_mesh("whip_tip", 0.0040, 0.0032, 0.018, (-0.084, 0.076, 0.652), (4, -5, 0), tip_mat, seg=8)
    _export_acc("acc_back_radio")


def build_flares():
    _clear_scene()
    # Ładownica z 3 flarami z bazą montażową na y=0 (boczna ścianka plecaka/butli) + 2 opaski parciane głęboko wpuszczone w bok plecaka
    _import_meshy("acc_back_flares", target_dim=0.142, axis="h", yaw_deg=-90.0, roll_deg=-2.0,
                  offset=(-0.012, 0.014, 0.0))
    strap_mat = _solid_pbr_mat("acc_flares_strap", (0.15, 0.12, 0.08, 1.0), rough=0.84, metal=0.0)
    for dz in (-0.036, 0.032):
        _box_mesh("flare_strap_" + ("hi" if dz > 0 else "lo"), (0.068, 0.082, 0.016), (0.012, -0.016, dz), (0, 0, 0), strap_mat, bevel=0.002)
    _export_acc("acc_back_flares")


def build_lantern():
    _clear_scene()
    # Lampa sztormowa 1987 ciasno na bocznej kieszeni plecaka / obejmie butli: pasek i karabińczyk wchodzą bezpośrednio w bok (+Y/+X), 0 mm szczeliny!
    _import_meshy("acc_back_lantern", target_dim=0.168, axis="h", yaw_deg=-90.0, pitch_deg=1.5,
                  offset=(0.006, -0.012, -0.098))
    steel_mat = _solid_pbr_mat("acc_lantern_steel", (0.26, 0.27, 0.28, 1.0), rough=0.35, metal=0.90)
    strap_mat = _solid_pbr_mat("acc_lantern_strap", (0.16, 0.11, 0.07, 1.0), rough=0.80, metal=0.0)
    _box_mesh("mount_strap", (0.095, 0.075, 0.022), (0.036, 0.028, 0.002), (0, 0, -8), strap_mat, bevel=0.003)
    _cyl_mesh("d_ring", 0.013, 0.013, 0.008, (0.006, -0.004, -0.006), (0, 90, 0), steel_mat, seg=12)
    _cyl_mesh("carabiner", 0.0045, 0.0045, 0.030, (0.006, -0.010, -0.020), (0, 4, 0), steel_mat, seg=10)
    _export_acc("acc_back_lantern")


if __name__ == "__main__":
    build_goggles()
    build_headlamp()
    build_nvg()
    build_radio()
    build_flares()
    build_lantern()
    print("ALL 6 MESHY PBR ACCESSORIES GENERATED")
