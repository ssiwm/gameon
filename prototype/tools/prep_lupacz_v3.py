"""Przygotowanie źródłowego modelu Łupacza v3 (Meshy multi-image-to-3d → art_src/enemies/meshy/lupacz_predator_v3.glb).

Uruchomienie (Blender 5.2 headless):
  blender -b --factory-startup -P prototype/tools/prep_lupacz_v3.py -- SRC_MESHY.glb DST_SOURCE.glb

Co robi:
1. Obraca przód na +X, ustawia stopy na Z=0, centruje X/Y i skaluje długość X do 1.90346 (jednostki źródłowe `rig_lupacz.py`).
2. Usuwa artefakt drugiej małej oliwkowej kopułki za hełmem (obniżenie + rzeźba węgla + przemalowanie UV na ciemny antracyt).
3. Delikatnie podnosi cienie węgla (czytelność w ciemnych jaskiniach), przygasza zbyt jasne białe żyłki na barkach (pazury i zęby bez zmian)
   oraz nadaje właściwą metaliczność hełmowi i mosiężnej lampie.
4. Wypieka prawdziwe Ambient Occlusion w Cycles (2048×2048) i pakuje ORM (R=AO, G=Roughness, B=Metallic) z gniazdem `glTF Material Output`,
   skaluje tekstury do 2048×2048 i zapisuje gotowe źródło dla `rig_lupacz.py --variant=predator`.
"""
import colorsys
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

UNIT = 1.65 / 1.90346
SRC_LEN = 1.90346


def rasterize_uv_mask(polys, uv_data, face_indices, size, dilate_px=4):
    """Tworzy maskę binarną UV (size×size) z podanych trójkątów siatki z poszerzeniem o `dilate_px` pikseli."""
    mask = np.zeros((size, size), dtype=bool)
    for fi in face_indices:
        f = polys[fi]
        pts = [(uv_data[li].uv.x % 1.0 * (size - 1), uv_data[li].uv.y % 1.0 * (size - 1)) for li in f.loop_indices]
        if len(pts) < 3:
            continue
        # Triangulacja wachlarzowa (siatka ma trójkąty, ale bezpiecznie dla n-gonów)
        for k in range(1, len(pts) - 1):
            (x0, y0), (x1, y1), (x2, y2) = pts[0], pts[k], pts[k + 1]
            # Omiń trójkąty zawinięte przez granicę UV
            if max(abs(x0 - x1), abs(x1 - x2), abs(x2 - x0), abs(y0 - y1), abs(y1 - y2), abs(y2 - y0)) > size * 0.4:
                continue
            bx0 = max(0, int(math.floor(min(x0, x1, x2))))
            bx1 = min(size - 1, int(math.ceil(max(x0, x1, x2))))
            by0 = max(0, int(math.floor(min(y0, y1, y2))))
            by1 = min(size - 1, int(math.ceil(max(y0, y1, y2))))
            if bx1 < bx0 or by1 < by0:
                continue
            ys, xs = np.mgrid[by0:by1 + 1, bx0:bx1 + 1]
            denom = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
            if abs(denom) < 1e-6:
                continue
            a = ((y1 - y2) * (xs - x2) + (x2 - x1) * (ys - y2)) / denom
            b = ((y2 - y0) * (xs - x2) + (x0 - x2) * (ys - y2)) / denom
            c = 1.0 - a - b
            inside = (a >= -0.02) & (b >= -0.02) & (c >= -0.02)
            mask[by0:by1 + 1, bx0:bx1 + 1] |= inside
    if dilate_px > 0:
        cur = mask.copy()
        for _ in range(dilate_px):
            nxt = cur.copy()
            nxt[1:, :] |= cur[:-1, :]
            nxt[:-1, :] |= cur[1:, :]
            nxt[:, 1:] |= cur[:, :-1]
            nxt[:, :-1] |= cur[:, 1:]
            cur = nxt
        mask = cur
    return mask


def bake_ao_cycles(obj, size=2048, samples=32):
    """Wypieka geometryczne Cycles AO na tymczasowej zespawanej kopii obiektu (zwraca tablicę float32 [H, W] w 0..1)."""
    # Kopia zespawana w szwach UV gwarantuje brak cieni na szwach podczas wypieku
    tmp_mesh = obj.data.copy()
    tmp_obj = bpy.data.objects.new("AO_Bake_Tmp", tmp_mesh)
    bpy.context.scene.collection.objects.link(tmp_obj)
    tmp_obj.matrix_world = obj.matrix_world.copy()

    bm = bmesh.new()
    bm.from_mesh(tmp_mesh)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=1e-5)
    bm.to_mesh(tmp_mesh)
    bm.free()
    tmp_mesh.update()

    ao_img = bpy.data.images.new("Baked_AO", width=size, height=size, alpha=False, float_buffer=False)
    ao_img.colorspace_settings.name = "Non-Color"

    ao_mat = bpy.data.materials.new("AO_Bake_Mat")
    ao_mat.use_nodes = True
    nt = ao_mat.node_tree
    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    em_n = nt.nodes.new("ShaderNodeEmission")
    ao_n = nt.nodes.new("ShaderNodeAmbientOcclusion")
    ao_n.samples = 16
    ao_n.inputs["Distance"].default_value = 0.42  # ok. 0,36 m w metrach gry — głębokie szczeliny węgla i mięśni
    nt.links.new(ao_n.outputs["AO"], em_n.inputs["Color"])
    nt.links.new(em_n.outputs["Emission"], out_n.inputs["Surface"])

    tex_n = nt.nodes.new("ShaderNodeTexImage")
    tex_n.image = ao_img
    nt.nodes.active = tex_n

    tmp_mesh.materials.clear()
    tmp_mesh.materials.append(ao_mat)

    # Ukryj oryginalny obiekt podczas wypieku
    obj.hide_render = True
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = False
    scene.cycles.use_denoising = False
    scene.render.bake.margin = 12
    scene.render.bake.use_clear = True

    bpy.ops.object.select_all(action="DESELECT")
    tmp_obj.select_set(True)
    bpy.context.view_layer.objects.active = tmp_obj
    bpy.ops.object.bake(type="EMIT")

    arr = np.array(ao_img.pixels[:], dtype=np.float32).reshape(size, size, 4)[:, :, 0].copy()

    obj.hide_render = False
    bpy.data.objects.remove(tmp_obj, do_unlink=True)
    bpy.data.meshes.remove(tmp_mesh, do_unlink=True)
    bpy.data.materials.remove(ao_mat, do_unlink=True)
    bpy.data.images.remove(ao_img, do_unlink=True)
    return arr


def main():
    argv = sys.argv[sys.argv.index("--") + 1:]
    src, dst = argv[0], argv[1]
    tex_size = int(next((a.split("=")[1] for a in argv if a.startswith("--tex=")), 2048))
    os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)

    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    body = max(meshes, key=lambda o: len(o.data.vertices))
    for o in meshes:
        if o != body:
            bpy.data.objects.remove(o, do_unlink=True)
    body.name = "Lupacz_V3"

    # 1. Orientacja (+X przód, +Y lewo, +Z góra), stopy na Z=0, długość X = SRC_LEN (1.90346)
    rot = Matrix.Rotation(math.pi / 2.0, 3, "Z")
    pts = np.array([(rot @ (body.matrix_world @ v.co))[:] for v in body.data.vertices])
    lo = pts.min(axis=0)
    hi = pts.max(axis=0)
    scale = SRC_LEN / max(float(hi[0] - lo[0]), 1e-4)
    offset = np.array([(lo[0] + hi[0]) * 0.5, (lo[1] + hi[1]) * 0.5, lo[2]])
    pts_norm = (pts - offset) * scale

    body.parent = None
    body.matrix_world = Matrix.Identity(4)
    for v, p in zip(body.data.vertices, pts_norm):
        v.co = Vector((float(p[0]), float(p[1]), float(p[2])))
    body.data.update()

    # 2. Wykryj i napraw małą drugą oliwkową kopułkę za hełmem (X_m ∈ [-0.02, +0.215], |Y_m| < 0.115, Z_m > 0.72)
    mat = body.data.materials[0]
    nt = mat.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")

    albedo_img = bsdf.inputs["Base Color"].links[0].from_node.image
    if albedo_img.size[0] != tex_size or albedo_img.size[1] != tex_size:
        albedo_img.scale(tex_size, tex_size)
    albedo = np.array(albedo_img.pixels[:], dtype=np.float32).reshape(tex_size, tex_size, 4)

    # Pobierz istniejącą mapę ORM (Metallic/Roughness z glTF) i Normal
    orm_src_img = None
    for n in nt.nodes:
        if n.type == "TEX_IMAGE" and n.image and n.image != albedo_img:
            if n.image.colorspace_settings.name == "Non-Color" and "normal" not in n.image.name.lower():
                # Sprawdź, czy zasila Roughness lub Separate Color
                for out in n.outputs:
                    for lk in out.links:
                        if lk.to_node.type in {"SEPARATE_COLOR", "SEPXYZ", "BSDF_PRINCIPLED"}:
                            orm_src_img = n.image
    normal_img = None
    for n in nt.nodes:
        if n.type == "NORMAL_MAP" and n.inputs["Color"].links:
            src_n = n.inputs["Color"].links[0].from_node
            if src_n.type == "TEX_IMAGE":
                normal_img = src_n.image

    if normal_img is not None:
        if normal_img.size[0] != tex_size or normal_img.size[1] != tex_size:
            normal_img.scale(tex_size, tex_size)
        # Zapisz przeskalowane piksele do świeżego obrazu, żeby glTF nie sięgnął po stary spakowany bufor 4K
        nrm_px = np.array(normal_img.pixels[:], dtype=np.float32)
        nrm_new = bpy.data.images.new("lupacz_v3_normal", width=tex_size, height=tex_size, alpha=False)
        nrm_new.colorspace_settings.name = "Non-Color"
        nrm_new.pixels.foreach_set(nrm_px)
        nrm_new.pack()
        normal_img = nrm_new

    if orm_src_img is not None:
        if orm_src_img.size[0] != tex_size or orm_src_img.size[1] != tex_size:
            orm_src_img.scale(tex_size, tex_size)
        orm_src = np.array(orm_src_img.pixels[:], dtype=np.float32).reshape(tex_size, tex_size, 4)
        rough_ch = orm_src[:, :, 1].copy()
        metal_ch = orm_src[:, :, 2].copy()
    else:
        rough_ch = np.full((tex_size, tex_size), 0.72, dtype=np.float32)
        metal_ch = np.zeros((tex_size, tex_size), dtype=np.float32)

    uv_data = body.data.uv_layers.active.data
    polys = body.data.polygons

    # Klasyfikuj trójkąty regionów w metrach gry (p * UNIT)
    dome2_faces = []
    helmet_faces = []
    lantern_faces = []
    shoulder_faces = []

    for f in polys:
        c = f.center * UNIT  # metry gry
        u0 = sum(uv_data[i].uv.x for i in f.loop_indices) / f.loop_total
        v0 = sum(uv_data[i].uv.y for i in f.loop_indices) / f.loop_total
        r, g, b = albedo[min(tex_size - 1, max(0, int((v0 % 1.0) * tex_size))),
                         min(tex_size - 1, max(0, int((u0 % 1.0) * tex_size))), :3]
        h, s, val = colorsys.rgb_to_hsv(float(r), float(g), float(b))

        # Druga oliwkowa kopułka za głównym hełmem (granica za tylnym rondem hełmu ok. X = 0.255 m)
        if -0.04 < c.x < 0.255 and abs(c.y) < 0.13 and c.z > 0.70:
            if (0.10 < h < 0.32 and s > 0.12) or c.z > 0.82:
                dome2_faces.append(f.index)
        # Główny hełm na karku (Plate0)
        if 0.255 <= c.x < 0.60 and abs(c.y) < 0.24 and c.z > 0.70 and 0.11 < h < 0.30 and s > 0.15:
            helmet_faces.append(f.index)
        # Mosiężna lampa z tyłu (Plate2)
        if -0.34 < c.x < -0.17 and abs(c.y) < 0.09 and 0.54 < c.z < 0.83 and 0.05 < h < 0.18 and s > 0.22:
            lantern_faces.append(f.index)
        # Barki i ramiona z jasnymi białymi żyłkami (bez pazurów Z<0.20 i bez pyska X>0.60)
        if 0.10 < c.x < 0.56 and abs(c.y) > 0.20 and 0.22 < c.z < 0.75:
            shoulder_faces.append(f.index)

    print(f"Regions faces: dome2={len(dome2_faces)} helmet={len(helmet_faces)} lantern={len(lantern_faces)} shoulder={len(shoulder_faces)}")

    # Geometria: spłaszcz i skrusz drugą kopułkę, żeby wyglądała jak ciemna bryłka węgla w szczelinie
    dome2_verts = set()
    for fi in dome2_faces:
        dome2_verts.update(polys[fi].vertices)
    for vi in dome2_verts:
        v = body.data.vertices[vi]
        p = v.co * UNIT  # metry
        # Miękka obwiednia spadku wysokości w strefie kopułki
        tx = 1.0 - min(1.0, abs(p.x - 0.11) / 0.12)
        ty = 1.0 - min(1.0, abs(p.y) / 0.11)
        tz = max(0.0, min(1.0, (p.z - 0.74) / 0.18))
        w = (tx * ty * tz) ** 0.7
        # Deterministyczna fasetka skalna + obniżenie o ~6.5 cm w szczycie
        crag = 0.014 * math.sin(p.x * 58.0 + p.y * 41.0) * math.cos(p.y * 67.0 - p.z * 52.0)
        dz_m = -0.068 * w + crag * w
        v.co.z += dz_m / UNIT
    body.data.update()

    # Maska UV (bez nachodzenia na prawdziwy hełm)
    dome2_mask = rasterize_uv_mask(polys, uv_data, dome2_faces, tex_size, dilate_px=5)
    helmet_mask = rasterize_uv_mask(polys, uv_data, helmet_faces, tex_size, dilate_px=2)
    lantern_mask = rasterize_uv_mask(polys, uv_data, lantern_faces, tex_size, dilate_px=2)
    shoulder_mask = rasterize_uv_mask(polys, uv_data, shoulder_faces, tex_size, dilate_px=2)
    dome2_mask &= ~helmet_mask
    print(f"UV pixels: dome2={dome2_mask.sum()} helmet={helmet_mask.sum()} lantern={lantern_mask.sum()} shoulder={shoulder_mask.sum()}")

    # 3a. Przemaluj drugą kopułkę na matowy antracyt z zachowaniem mikroziarna
    rgb = albedo[:, :, :3].copy()
    lum = 0.2126 * rgb[:, :, 0] + 0.7152 * rgb[:, :, 1] + 0.0722 * rgb[:, :, 2]
    # Węgiel: chłodny grafit (0.07..0.15) zależny od lokalnej luminancji
    coal_l = np.clip(0.055 + 0.35 * lum, 0.05, 0.17)
    rgb[dome2_mask, 0] = coal_l[dome2_mask] * 0.96
    rgb[dome2_mask, 1] = coal_l[dome2_mask] * 1.00
    rgb[dome2_mask, 2] = coal_l[dome2_mask] * 1.07
    rough_ch[dome2_mask] = 0.85
    metal_ch[dome2_mask] = 0.0

    # 3b. Stłum zbyt jasne kredowe żyłki na barkach/przedramionach (zachowaj pazury i zęby 100%)
    mx = rgb.max(axis=2)
    mn = rgb.min(axis=2)
    sat = np.where(mx > 1e-4, (mx - mn) / np.maximum(mx, 1e-4), 0.0)
    chalk = shoulder_mask & (sat < 0.16) & (lum > 0.28)
    # Zmiękcz białe kreski o ~45% w stronę ciemnego łupku
    rgb[chalk] = rgb[chalk] * 0.56 + np.array([0.045, 0.048, 0.052], dtype=np.float32)

    # 3c. Łagodne podniesienie najciemniejszych cieni węgla (czytelność w jaskiniach: Lum ~0.17 -> ~0.205, bez szarości)
    # Operacja w przestrzeni liniowej/sRGB: delikatna krzywa potęgowa tylko na niezerowych pikselach
    valid = lum > 0.015
    rgb_lifted = np.clip(np.power(np.clip(rgb, 0.0, 1.0), 0.91) * 0.98 + 0.012, 0.0, 1.0)
    rgb[valid] = rgb_lifted[valid]

    # 3d. Metaliczność i chropowatość dla hełmu stalowego i mosiężnej lampy
    metal_ch[helmet_mask] = np.maximum(metal_ch[helmet_mask], 0.42)
    rough_ch[helmet_mask] = np.clip(rough_ch[helmet_mask] * 0.78, 0.32, 0.58)
    # Lampa: mosiężna klatka metaliczna, ciepłe szkło gładkie ale nie-metaliczne (jasne/ciepłe -> szkło)
    lantern_glass = lantern_mask & (lum > 0.36)
    lantern_brass = lantern_mask & ~lantern_glass
    metal_ch[lantern_brass] = np.maximum(metal_ch[lantern_brass], 0.68)
    rough_ch[lantern_brass] = np.clip(rough_ch[lantern_brass] * 0.72, 0.28, 0.52)
    metal_ch[lantern_glass] = 0.0
    rough_ch[lantern_glass] = 0.22

    # Zapisz poprawione albedo do świeżego obrazu 2K (czysty bufor pod eksporter glTF)
    albedo[:, :, :3] = rgb
    albedo[:, :, 3] = 1.0
    alb_new = bpy.data.images.new("lupacz_v3_albedo", width=tex_size, height=tex_size, alpha=False)
    alb_new.colorspace_settings.name = "sRGB"
    alb_new.pixels.foreach_set(albedo.ravel())
    alb_new.pack()
    albedo_img = alb_new

    lum_after = (0.2126 * rgb[:, :, 0] + 0.7152 * rgb[:, :, 1] + 0.0722 * rgb[:, :, 2])[valid]
    print(f"Albedo after polish: lum={lum_after.mean():.3f} p10={np.percentile(lum_after, 10):.2f} p90={np.percentile(lum_after, 90):.2f}")

    # 4. Wypiek Cycles AO (2048x2048) -> ORM (R=AO, G=Roughness, B=Metallic)
    print("Baking Cycles AO 2048x2048 (32 samples)...", flush=True)
    ao_arr = bake_ao_cycles(body, size=tex_size, samples=32)
    # Delikatny zakres AO (0.30..1.0), żeby szczeliny miały głębię bez czarnej plamy
    ao_ch = np.clip(0.30 + 0.70 * ao_arr, 0.30, 1.0)
    print(f"Baked AO stats: mean={ao_ch.mean():.3f} p10={np.percentile(ao_ch, 10):.2f} p90={np.percentile(ao_ch, 90):.2f}")

    orm_img = bpy.data.images.new("lupacz_v3_orm", width=tex_size, height=tex_size, alpha=False)
    orm_img.colorspace_settings.name = "Non-Color"
    orm_rgba = np.ones((tex_size, tex_size, 4), dtype=np.float32)
    orm_rgba[:, :, 0] = ao_ch
    orm_rgba[:, :, 1] = np.clip(rough_ch, 0.20, 0.95)
    orm_rgba[:, :, 2] = np.clip(metal_ch, 0.0, 0.95)
    orm_img.pixels.foreach_set(orm_rgba.ravel())
    orm_img.pack()

    # 5. Zbuduj czysty graf materiału PBR pod eksporter glTF (Albedo + ORM[AO/Rough/Metal] + Normal)
    albedo_img.name = "lupacz_v3_albedo"
    if normal_img is not None:
        normal_img.name = "lupacz_v3_normal"
        normal_img.colorspace_settings.name = "Non-Color"
        normal_img.pack()

    nt.nodes.clear()
    out_n = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf_n = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf_n.outputs["BSDF"], out_n.inputs["Surface"])

    alb_n = nt.nodes.new("ShaderNodeTexImage")
    alb_n.image = albedo_img
    nt.links.new(alb_n.outputs["Color"], bsdf_n.inputs["Base Color"])

    orm_n = nt.nodes.new("ShaderNodeTexImage")
    orm_n.image = orm_img
    sep_n = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(orm_n.outputs["Color"], sep_n.inputs["Color"])
    nt.links.new(sep_n.outputs["Green"], bsdf_n.inputs["Roughness"])
    nt.links.new(sep_n.outputs["Blue"], bsdf_n.inputs["Metallic"])

    # Węzeł glTF Material Output do zapisu kanału Occlusion (R) w glTF
    gltf_grp = bpy.data.node_groups.new("glTF Material Output", "ShaderNodeTree")
    gltf_grp.interface.new_socket(name="Occlusion", in_out="INPUT", socket_type="NodeSocketFloat")
    gltf_out = nt.nodes.new("ShaderNodeGroup")
    gltf_out.node_tree = gltf_grp
    nt.links.new(sep_n.outputs["Red"], gltf_out.inputs["Occlusion"])

    if normal_img is not None:
        nrm_n = nt.nodes.new("ShaderNodeTexImage")
        nrm_n.image = normal_img
        nmap_n = nt.nodes.new("ShaderNodeNormalMap")
        nmap_n.inputs["Strength"].default_value = 1.0
        nt.links.new(nrm_n.outputs["Color"], nmap_n.inputs["Color"])
        nt.links.new(nmap_n.outputs["Normal"], bsdf_n.inputs["Normal"])

    # Usuń nieużywane obrazy ze starego importu
    keep = {albedo_img, orm_img, normal_img}
    for im in list(bpy.data.images):
        if im not in keep:
            bpy.data.images.remove(im)

    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body

    bpy.ops.export_scene.gltf(
        filepath=dst,
        export_format="GLB",
        use_selection=True,
        export_image_format="JPEG",
        export_jpeg_quality=92,
        export_animations=False,
    )
    print(f"OK exported {dst} ({os.path.getsize(dst) / 1e6:.2f} MB)")


if __name__ == "__main__":
    main()
