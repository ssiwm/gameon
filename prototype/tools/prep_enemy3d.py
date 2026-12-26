"""Przygotowuje model wroga 3D (rig z Tripo) do renderu w czasie rzeczywistym w widoku 3D gry (`enemy3d.gd`).

Uruchomienie (z korzenia repo, Blender w PATH): python prototype/tools/prep_enemy3d.py [--only=wolek,slepiec]
albo bezpośrednio: blender -b --factory-startup -P prototype/tools/prep_enemy3d.py -- SRC.glb DST.glb [--faces=6000] [--tex=1024] [--anim]
Co robi: usuwa śmieciowe siatki (bez wag kości), scala geometryczne szwy UV, upraszcza siatkę (Decimate), normalizuje maks. cztery wagi,
zmniejsza tekstury do --tex px i eksportuje GLB. --surface-weights: przelicza wagi ciała po jego powierzchni; materiał 1 = tasak prawej dłoni (Rzeźnik).
Wołek i Rzeźnik używają --hero: enemy_hero_mesh.py odtwarza powierzchnię, UV i PBR z pełnego źródła zamiast samej decymacji.
Skala zostaje natywna (pozy w `enemy3d.gd` używają stałych z tego samego modelu, co wypiek 2D w `concept/monster_tripo_bake.py`); wysokość
dopasowuje gra w czasie działania. --uvkeep: decymacja respektuje granice wysp UV (modele z TRELLIS-a; wymaga większej liczby trójkątów). --anim: zachowuje animacje z pliku (Trzosek — klipy wilka Quaterniusa przeniesione `retarget_quad.py`).
--clean (`CLEAN`, ENEMY_POLISH_PLAN.md E8): usuwa oderwane fragmenty i przenosi normalne narożników z pełnej siatki źródła po scaleniu i Decimate.
--smooth=RODZAJ (`SMOOTH`): po Decimate wygładza podział wag między kośćmi łańcucha (szyja Trzoska), żeby skinning nie zgniatał skóry w jednym pasie.
--cut-limbs (`LIMB_CUT`, raport Skoczek-AAA V1): wycina trójkąty-mostki między kończynami i części, które po nich odpadają, i zamyka otwory.
Po przebudowie (i krokach `rig_*.py`) AO w ORM i formaty tekstur Wołka dokłada `bake_enemy_ao.py` (ENEMY_POLISH_PLAN.md E6), potem cykl importu.
"""
import glob
import math
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
SRC = os.path.join(ROOT, "art_src", "enemies", "tripo")
OUT = os.path.join(ROOT, "prototype", "art", "enemy3d")

# rodzaj: (plik źródłowy, animacja z pliku, obrót wokół pionu dla modeli statycznych bez rigu lub None, liczba trójkątów, tekstura px)
# Modele statyczne (Ćma, gniazdo, Żyła) są animowane deformacją wierzchołków w shaderze (`enemy3d.gd`), więc dostają układ jak w wypieku
# `concept/static_tripo_bake.py`: obrót ROT_Z, postawienie na podłodze (z = 0) i wyśrodkowanie w x, y.
UVKEEP = {"kaplan", "rzeznik", "zerca", "slepiec", "podsluchacz", "stalker", "nest"}         ## rodzaje z atlasem z TRELLIS-a lub Meshy: decymacja z `--uvkeep`
# rodzaje z wtórnym ruchem (`rig_secondary.py`): wynik idzie do art_src/enemies_f4/<rodzaj>_base.glb, a łańcuchy dokłada rig_secondary.py
SECONDARY = {"kaplan", "rzeznik", "stalker", "podsluchacz", "slepiec", "wolek"}   # E7: włosy i przepaska Stalkera, uszy, łachman Ślepca; przepaska Wołka (Wolek-AAA A4)
SURFACE_WEIGHTS: set = set()                ## (Rzeźnik v1 z TRELLIS-a; v2 ma wagi z `rig_trellis.py`)
HERO = {"wolek"}
MOTH = {"cma"}                              ## własny podział trójkątów, nowe UV i wypiek ze źródła (`moth_mesh.py`)
CHAINS = {"rzeznik"}                        ## po łańcuchach fartucha: siatka bez strzępów i łańcuchy na ciele (`rzeznik_chains.py`, raport Rzeznik-AAA etap 6)
# stare siatki Tripo (ENEMY_POLISH_PLAN.md E8): zbudowane przed `weld_seams`, więc Decimate rozcinał je na wyspach UV (5–11 tys. otwartych
# krawędzi, szczeliny w skórze Skoczka). Teraz bez oderwanych fragmentów (`drop_fragments`) i z normalnymi źródła (`transfer_normals`)
# Trzosek (raport reports/trzosek-model-2026-12-20, 1.7.928): `--clean` od przebudowy 20k, bez niego narożniki dziedziczyły normalne Decimate
CLEAN = {"skoczek", "vein", "trzosek"}
# rodzaj: (łańcuch kości, kości obszaru, przebiegi, siła) dla `smooth_chain_weights` — Trzosek: szyja z klipów wilka zgina się ostro w upadku,
# trafieniu i ataku; 8 × 0,5 to o ok. 30 % mniej krawędzi szyi ściśniętych poniżej 60 % długości (mocniej już nie pomaga, tylko zmienia kształt)
SMOOTH = {
    "trzosek": (("tripo::Spine_2", "tripo::Spine_3", "tripo::Spine_4", "tripo::Head_0", "tripo::Head_1", "tripo::Head_2", "bone_12"),
                ("tripo::Spine_3", "tripo::Spine_4", "tripo::Head_0", "tripo::Head_1", "bone_12"), 8, 0.5),
}
# Skoczek (raport Skoczek-AAA V1): przednie golenie z Tripo miały poniżej kolana wagi dłoni, a nad nim wagi uda — w ruchu rozciągały się
# w długie płaskie ostrza od dłoni do kolana. Gra stawia IK tylko dłonie i tylne stopy, więc golenie wypadają, a otwór przy kolanie się zamyka.
LIMB_CUT = {"skoczek"}

KINDS = {
    "wolek": ("wolek_01_rig.glb", False, None, 40000, 2048),
    # elity F4 (TRELLIS 2 → rig_trellis.py): szkieletowane statyczne siatki z art_src/enemies_f4
    # Kapłan v2 (ANIM_QUALITY_PLAN.md A6c): Meshy image-to-3D + auto-rig → rig_trellis.py --joints --claws (stawy z Meshy, nasze wagi, pazury)
    "kaplan": ("../../enemies_f4/kaplan_rig.glb", False, None, 30000, 2048),
    # Rzeźnik v2 (A6c): Meshy image-to-3D + auto-rig, tasak z osobnego modelu Meshy w pazurach prawej dłoni (`rig_trellis.py --attach`)
    "rzeznik": ("../../enemies_f4/rzeznik_rig.glb", False, None, 36000, 2048),
    # Żerca v2 (ANIM_QUALITY_PLAN.md A6d): Meshy image-to-3D + auto-rig → rig_trellis.py --preset=crawler --joints --claws (16 kości pazurów)
    "zerca": ("../../enemies_f4/zerca_rig.glb", False, None, 30000, 2048),
    # Ślepiec v2 (ANIM_QUALITY_PLAN.md A6e): koncept Flux → Meshy image-to-3D + auto-rig → rig_trellis.py --joints --claws (16 kości pazurów)
    "slepiec": ("../../enemies_f4/slepiec_rig.glb", False, None, 30000, 2048),
    # Podsłuchacz v2 (ANIM_QUALITY_PLAN.md A6f): koncept Flux → Meshy image-to-3D + auto-rig → rig_trellis.py --joints --claws (16 kości pazurów)
    "podsluchacz": ("../../enemies_f4/podsluchacz_rig.glb", False, None, 30000, 2048),
    # Stalker v2 (ANIM_QUALITY_PLAN.md A6g): koncept Flux → Meshy image-to-3D + auto-rig → rig_trellis.py --joints --claws --claw-min=0.03 (20 kości)
    "stalker": ("../../enemies_f4/stalker_rig.glb", False, None, 30000, 2048),
    "skoczek": ("skoczek_01_rig.glb", False, None, 6000, 1024),
    # Trzosek: klipy wilka (retarget_quad.py) na rigu z Tripo; 20 tys. trójkątów (było 6 tys.: obrys głowy i łap kanciasty, odchyłka od źródła
    # p99 5,0 → 1,8 mm), tekstury zostają 1024 px — 2048 w kamerze gry i w zbliżeniu 4K nie daje nic (raport trzosek-model-2026-12-20)
    "trzosek": ("trzosek_01_clips.glb", True, None, 20000, 1024),
    # Ćma: 14 cm rozpiętości, w grze kilka–kilkanaście pikseli, a rój to do kilkudziesięciu sztuk — najwyżej 2000 trójkątów i 512 px (6000 i 1024
    # kosztowały GPU roju ok. 3–4× więcej, ANIM_QUALITY_PLAN.md A6i). Podział trójkątów, UV i wypiek: `moth_mesh.py` (raport Cma-AAA etap 4)
    "cma": ("cma_01.glb", False, -90.0, 2000, 512),
    # Gniazdo v2 (ANIM_QUALITY_PLAN.md A6i): koncept Flux → Meshy image-to-3D (statyczne, bez rigu), pory z bursztynowym żarem
    "nest": ("../meshy/nest_v2.glb", False, 0.0, 16000, 2048),
    "vein": ("vein_01.glb", False, -90.0, 14000, 2048),
    # Pijawki tu nie ma: siatkę, szkielet i ogon robi `rig_leech.py` wprost ze źródła leech_01.glb (raport Pijawka-AAA etap 2)
}


def run_in_blender():
    import bpy
    sys.path.insert(0, HERE)
    from enemy_mesh_repair import (cap_cut_holes, cut_limb_bridges, drop_fragments, normalize_weights, skin_by_surface_distance,
                                   smooth_chain_weights, transfer_normals, weld_seams)

    argv = sys.argv[sys.argv.index("--") + 1:]
    src, dst = argv[0], argv[1]
    faces = int(next((a.split("=")[1] for a in argv if a.startswith("--faces=")), 6000))
    tex = int(next((a.split("=")[1] for a in argv if a.startswith("--tex=")), 1024))
    anim = "--anim" in argv
    uvkeep = "--uvkeep" in argv
    surface_weights = "--surface-weights" in argv
    clean = "--clean" in argv
    smooth = next((SMOOTH[a.split("=")[1]] for a in argv if a.startswith("--smooth=")), None)
    cut_limbs = "--cut-limbs" in argv
    rot = next((float(a.split("=")[1]) for a in argv if a.startswith("--rot=")), None)      # model statyczny: obrót wokół pionu (°)
    if "--hero" in argv:
        from enemy_hero_mesh import prepare
        prepare(src, dst, faces, tex)
        return
    if "--moth" in argv:
        from moth_mesh import prepare
        prepare(src, dst, faces, tex, -90.0 if rot is None else rot)
        return

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    if rot is None:
        for o in list(bpy.data.objects):
            if o.type == "MESH" and len(o.vertex_groups) == 0:
                bpy.data.objects.remove(o, do_unlink=True)
        body = max((o for o in bpy.data.objects if o.type == "MESH"), key=lambda o: len(o.data.vertices))
    else:
        meshes = [o for o in bpy.data.objects if o.type == "MESH"]
        body = max(meshes, key=lambda o: len(o.data.vertices))
        for o in meshes:
            if o is not body:
                bpy.data.objects.remove(o, do_unlink=True)
    bpy.context.view_layer.objects.active = body

    source = None
    rim = None
    if clean:
        drop_fragments(body)
    if cut_limbs:
        rim, rim_tolerance, _ = cut_limb_bridges(body)
    if clean:
        # kopia pełnej siatki z normalnymi z pliku (przed scaleniem): z niej `transfer_normals` po Decimate
        source = body.copy()
        source.data = body.data.copy()
        source.modifiers.clear()
        bpy.context.scene.collection.objects.link(source)

    # Osobne indeksy UV nie są osobnymi kawałkami ciała. Bez scalenia Decimate
    # otwiera tysiące szczelin; UV nadal żyją osobno na narożnikach ścian.
    weld_seams(body)
    if rim:
        cap_cut_holes(body, rim, rim_tolerance)
    if surface_weights:
        arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        skin_by_surface_distance(body, arm, {1: "mixamorig:RightHand"})

    def reduce_mesh(obj, budget):
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("dec", "DECIMATE")
        obj.data.calc_loop_triangles()
        mod.ratio = min(1.0, budget / max(len(obj.data.loop_triangles), 1))
        if uvkeep:
            mod.delimit = {"UV"}
        while obj.modifiers[0] != mod:
            bpy.ops.object.modifier_move_up(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=mod.name)

    if surface_weights:
        # Pełny tasak ma więcej trójkątów niż ciało. Wspólna proporcja
        # zużywała połowę budżetu na ostrze: 25k dla ciała, 5k dla tasaka.
        prop_material = body.data.materials[1]
        bpy.ops.object.select_all(action="DESELECT")
        body.select_set(True)
        bpy.context.view_layer.objects.active = body
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.mesh.separate(type="MATERIAL")
        bpy.ops.object.mode_set(mode="OBJECT")
        parts = [o for o in bpy.context.selected_objects if o.type == "MESH"]
        if len(parts) != 2:
            raise RuntimeError("Rzeźnik wymaga oddzielnego materiału ciała i tasaka")
        for part in parts:
            is_prop = part.data.materials[part.data.polygons[0].material_index] == prop_material
            reduce_mesh(part, faces // 6 if is_prop else faces - faces // 6)
            if not is_prop: body = part
        bpy.ops.object.select_all(action="DESELECT")
        for part in parts: part.select_set(True)
        bpy.context.view_layer.objects.active = body
        bpy.ops.object.join()
    else:
        reduce_mesh(body, faces)
    body.data.validate()
    if source is not None:
        transfer_normals(body, source)
        bpy.data.objects.remove(source, do_unlink=True)
    if smooth is not None:
        print("SMOOTH", smooth_chain_weights(body, *smooth))
    if body.vertex_groups:
        normalize_weights(body)
    print("FACES", len(body.data.polygons))

    if rot is not None:
        from mathutils import Matrix
        r = Matrix.Rotation(math.radians(rot), 3, "Z")
        pts = [r @ (body.matrix_world @ v.co) for v in body.data.vertices]
        body.parent = None
        body.matrix_world = Matrix.Identity(4)
        zmin = min(p.z for p in pts)
        cx = (min(p.x for p in pts) + max(p.x for p in pts)) / 2
        cy = (min(p.y for p in pts) + max(p.y for p in pts)) / 2
        for v, p in zip(body.data.vertices, pts):
            v.co = (p.x - cx, p.y - cy, p.z - zmin)
        body.data.update()
        print("SIZE", max(p.x for p in pts) - min(p.x for p in pts), max(p.y for p in pts) - min(p.y for p in pts), max(p.z for p in pts) - zmin)

    mat = body.data.materials[0]
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Metallic"].default_value = 0.0
    for i in list(bpy.data.images):
        if i.size[0] > tex or i.size[1] > tex:
            i.scale(tex, tex)
        print("IMG", i.name, tuple(i.size))

    bpy.ops.export_scene.gltf(filepath=dst, export_format="GLB", export_image_format="JPEG", export_jpeg_quality=88,
                              export_animations=anim, export_apply=False)
    print("OK", dst)


def main():
    only = next((a.split("=")[1].split(",") for a in sys.argv[1:] if a.startswith("--only=")), list(KINDS))
    exe = os.environ.get("BLENDER")
    if not exe and os.name == "nt":
        found = sorted(glob.glob(r"C:\Program Files\Blender Foundation\Blender *\blender.exe"))
        exe = found[-1] if found else None
    exe = exe or shutil.which("blender")
    if not exe:
        raise SystemExit("Nie znaleziono Blendera (ustaw BLENDER=ścieżka)")
    os.makedirs(OUT, exist_ok=True)
    for k in only:
        f, anim, rot, faces, tex = KINDS[k]
        dst = os.path.join(ROOT, "art_src", "enemies_f4", k + "_base.glb") if k in SECONDARY else os.path.join(OUT, k + ".glb")
        cmd = [exe, "-b", "--factory-startup", "--python-exit-code", "1", "-P", os.path.abspath(__file__), "--", os.path.join(SRC, f), dst,
               "--faces=%d" % faces, "--tex=%d" % tex]
        if anim:
            cmd.append("--anim")
        if k in UVKEEP:
            cmd.append("--uvkeep")
        if k in SURFACE_WEIGHTS:
            cmd.append("--surface-weights")
        if k in HERO:
            cmd.append("--hero")
        if k in MOTH:
            cmd.append("--moth")
        if k in CLEAN:
            cmd.append("--clean")
        if k in SMOOTH:
            cmd.append("--smooth=%s" % k)
        if k in LIMB_CUT:
            cmd.append("--cut-limbs")
        if rot is not None:
            cmd.append("--rot=%s" % rot)
        print(">>", k)
        subprocess.run(cmd, check=True)
        if k in SECONDARY:
            subprocess.run([exe, "-b", "--factory-startup", "--python-exit-code", "1", "-P", os.path.join(HERE, "rig_secondary.py"), "--", k], check=True)
        if k in CHAINS:
            subprocess.run([sys.executable, "-X", "utf8", os.path.join(HERE, "rzeznik_chains.py")], check=True)


if __name__ == "__main__":
    try:
        import bpy  # noqa: F401
    except ImportError:
        main()
    else:
        run_in_blender()
