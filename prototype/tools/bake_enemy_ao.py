"""AO wrogów 3D w kanale R tekstur ORM i stratne tekstury Wołka (ENEMY_POLISH_PLAN.md E6).

Uruchomienie (z korzenia repo): python prototype/tools/bake_enemy_ao.py [--only=kaplan,trzosek] [--force] [--samples=128] [--dir=KATALOG]
Sprawdzenie bez zmian:          python prototype/tools/bake_enemy_ao.py --check
Kiedy: po każdej przebudowie GLB wroga (prep_enemy3d.py, rig_trellis.py, rig_secondary.py, retarget_quad.py), potem cykl importu
(`godot --headless --path prototype --import` → `python prototype/tools/tex_vram.py` → `--import`).

Modele z Meshy, Tripo i TRELLIS-a miały w ORM płaskie AO (R ≈ 0,997): wnęki pod pachą, między palcami i pod szczęką świeciły jak reszta
ciała. Blender (Cycles na CPU) wypieka AO geometrii w pozie spoczynkowej szkieletu do obrazu w UV każdego materiału z mapą ORM, z obu stron
powierzchni (4–22% trójkątów Meshy i Tripo ma normalną do środka ciała — gra rysuje je od tyłu) i bierze jaśniejszą. W GLB zmieniają
się tylko obrazy: ORM = (AO, G, B) jako JPEG 92, materiał dostaje `occlusionTexture` na tę samą teksturę. Siatka, wagi, szkielet i klipy
zostają bajt w bajt — eksport z Blendera przeliczyłby je od nowa (pazury z `rig_trellis.py`, sprężyny z `rig_secondary.py`, klipy Trzoska).
Teksele poza wyspami UV dostają AO z najbliższych wysp (piramida), żeby mniejsze mipy, które gra widzi z daleka, nie ciemniały od pustego tła.
Znacznik `asset.extras.enemy_ao` chroni przed drugim przebiegiem (ponowne JPEG psułoby G i B); `--force` go pomija.

- Wołek ma AO ze źródła (`enemy_hero_mesh.py`): tylko albedo i ORM jako JPEG 92, mapa normalnych bezstratnie w WebP (`EXT_texture_webp`,
  jak modele postaci) — JPEG daje bloki w normalnych, a PNG nie mieści pliku w 6,5 MB.
- Stalker (STALKER_PLAN.md ST5): po wypieku AO materiał skóry od nowa — chropowatość w G, maska warstwy wody w B i ciemne albedo włosów
  i przepaski. Liczy to `enemy_skin.py` z AO, wag kości i tekstur źródłowych `art_src/enemies_f4/stalker_base.glb`.
- Trzosek (raport Trzosek-AAA V4): mokre mięśnie, suche kolce i ścięgna w G, B puste, a w mapie normalnych dodane włókna. Z tekstur 4096 px modelu
  z Tripo (`enemy_skin.py` `MUSCLE`), więc drugi przebieg daje to samo; kolor bez zmian. Mapa normalnych bezstratnie w WebP (`EXT_texture_webp`,
  jak Wołek, od przebudowy modelu 20 tys. trójkątów): JPEG 95 dawał w zbliżeniu bloki 8 × 8 na włóknach 2–3 px.
- Żyła (raport Zyla-AAA): `rig_vein.py` oddaje obrazy bez strat (PNG); mapa normalnych idzie bezstratnie do WebP jak u Trzoska, kolor do JPEG 95.
  Od Etapu 4 skóra z `enemy_skin.py` `HIDE`: mokre mięso, suchy pancerz, zęby i oczy w G, warstwa wody w B, włókna w normalnych.
- Gniazdo Żyły (raport Zyla-AAA, Etap 7): `enemy_skin.py` `NEST` — mięso, płyty i pory w materiale i barwach bossa, więc także nowe albedo.
- Ślepiec (raport Slepiec-AAA, Etap 4): `enemy_skin.py` `GHOUL` — mokre mięso, sucha i ciemniejsza czaszka, pazury jak brudny róg, matowe szmaty; zmienia też
  albedo (biel czaszki przepalała się w latarce).
- Żerca (raport Zerca-AAA, Etap 4): `enemy_skin.py` `HUSK` — sucha skóra trupa, lepka we wnękach, brudna czaszka; sznur przy udzie i dziąsła bez żółtych łat.
- Pijawka (raport Pijawka-AAA, Etap 4): `enemy_skin.py` `LEECH` — śluz, płyty, dziąsła i zęby osobno w G, warstwa wody w B, zmarszczki w normalnych
  i spokojniejszy kolor z ciemnym grzbietem. Kolor JPEG 95, normalne bezstratnie w WebP jak u Żyły. Na końcu drugie UV (`flow_uv`): kąt wokół
  kręgosłupa i odległość wzdłuż niego dla wody ściekającej po wynurzeniu; samo UV bez wypieku: `--only=leech --flow-uv`.
- Kapłan (raport Kaplan-AAA, Etap 3): `enemy_skin.py` `ROBE` — matowa szata, wilgotna skóra, rzemienie, kości i kula osobno w G, a B jest też mapą dla
  ran (`body_wounds.gd` `CLOTH`). ORM w JPEG 95, bo B tnie rany na brzegu szaty. Kolor i normalne bez zmian.
- Wypisuje proponowaną siłę AO (`ao_strength` w SPEC `enemy3d.gd`): albedo z generatorów ma już część cienia we wnękach, więc AO dokłada
  tylko brakującą część ściemnienia (`_strength`).
- Łupacz ma AO ze źródła od modelu v3 (Meshy, `prep_lupacz_v3.py`, 1.7.864): bez wypieku, tylko w `--check`; Mimik nie ma własnego
  GLB (model gracza).
"""
import io
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import glob

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "prototype", "art", "enemy3d")

## rodzaje z wypiekanym AO (płaskie R w ORM); Wołek — tylko formaty tekstur
AO_KINDS = ["rzeznik", "kaplan", "slepiec", "podsluchacz", "stalker", "zerca", "skoczek", "trzosek", "cma", "nest", "vein", "leech"]
FORMAT_KINDS = ["wolek"]
SOURCE_AO_KINDS = ["lupacz"]   ## AO ze źródła modelu: bez wypieku, sprawdzane w `--check`
AO_DIST = 0.10            ## zasięg promieni AO jako ułamek największego wymiaru modelu (wnęki dłoni, pach, kaptura i fałd, bez cienia całego tułowia)
JPEG_Q = 92
FLAT_R = 0.97             ## średnie R powyżej = płaskie AO (`--check`)
SKIN_DIR = os.path.join(ROOT, "art_src", "enemies_f4")   ## źródła tekstur dla `enemy_skin.py`: `<rodzaj>_base.glb`
## `--check` modeli z `enemy_skin.RECIPES`: zakres mediany chropowatości skóry (teksele z wodą, B > 0,3) i udziału tych tekseli w obrazie
SKIN_OK = {"stalker": {"rough": (0.25, 0.40), "share": (0.35, 0.70)}}
## …i modeli z `enemy_skin.MUSCLE`: mediana chropowatości obrazu, udział suchych tekseli (G > 0,5) i średnie nachylenie mapy normalnych (°; źródło 3,4)
MUSCLE_OK = {"trzosek": {"rough": (0.25, 0.35), "dry": (0.03, 0.20), "tilt": (7.0, 16.0)}}
## …i z `enemy_skin.HIDE`: mediana chropowatości pod wodą (B > 0,3) i na sucho, udział obu w obrazie, nachylenie normalnych (°; źródło 1,0)
HIDE_OK = {"vein": {"rough": (0.24, 0.34), "share": (0.65, 0.88), "chitin": (0.55, 0.72), "dry": (0.10, 0.30), "tilt": (5.0, 12.0)}}
## …i z `enemy_skin.NEST`: to samo dla gniazda (źródło 9,2°) oraz stosunek zieleni do czerwieni porów (liniowo; żółte lampki z Meshy: 0,40)
NEST_OK = {"nest": {"rough": (0.24, 0.34), "share": (0.50, 0.75), "chitin": (0.55, 0.72), "dry": (0.22, 0.42), "tilt": (9.6, 16.0), "pore": (0.08, 0.25)}}
## …i z `enemy_skin.GHOUL`: mięso pod wodą i czaszka ze szmatą na sucho (jak wyżej), nachylenie normalnych (źródło 6,0°) i najjaśniejsza kość
## (95. percentyl jasności tekseli czaszki, liniowo; model z Meshy miał 0,59 i w latarce przepalał się do bieli)
GHOUL_OK = {"slepiec": {"rough": (0.24, 0.35), "share": (0.30, 0.50), "chitin": (0.75, 0.92), "dry": (0.33, 0.53), "tilt": (7.5, 12.5), "bone": (0.12, 0.32)}}
## …i z `enemy_skin.ROBE` (Kapłan): skóra (B > 0,15) i tkanina (B < 0,045): mediana chropowatości i udział w obrazie, udział ozdób (B 0,07–0,11)
ROBE_OK = {"kaplan": {"rough": (0.36, 0.52), "share": (0.15, 0.40), "cloth": (0.84, 0.95), "dry": (0.50, 0.80), "charm": (0.008, 0.05)}}
## …i z `enemy_skin.HUSK`: chropowatość skóry (B < 0,3 i całość), nachylenie normalnych (źródło 8,3°) i udział żółtych tekseli (O12; z Meshy 1,4%)
HUSK_OK = {"zerca": {"rough": (0.34, 0.50), "tilt": (8.6, 13.0), "gold": (0.0, 0.001)}}
## …i z `enemy_skin.LEECH`: mediana chropowatości pod wodą (B > 0,5) i na sucho (B < 0,3), udział obu w obrazie, nachylenie normalnych (°; źródło 1,5)
LEECH_OK = {"leech": {"rough": (0.18, 0.32), "share": (0.22, 0.50), "plate": (0.40, 0.55), "dry": (0.25, 0.60), "tilt": (5.0, 14.0)}}
NORMAL_STEP = (2.0, 2.0, 8.0)   ## `_leech`: krok zapisu mapy normalnych
GLB_MAX = 6.5 * 1024 * 1024   ## limit pliku modeli z bezstratną mapą normalnych (`--check`: Wołek, Żyła, gniazdo, Pijawka, Ślepiec, Żerca)


# ---------------------------------------------------------------- GLB

def read_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    magic, _version, _length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise SystemExit("%s: to nie GLB" % path)
    json_len, _json_type = struct.unpack_from("<II", data, 12)
    doc = json.loads(data[20:20 + json_len])
    bin_data = b""
    off = 20 + json_len
    if off < len(data):
        bin_len, _bin_type = struct.unpack_from("<II", data, off)
        bin_data = data[off + 8:off + 8 + bin_len]
    return doc, bin_data


def view_bytes(doc, bin_data, index):
    view = doc["bufferViews"][index]
    start = view.get("byteOffset", 0)
    return bin_data[start:start + view["byteLength"]]


def image_bytes(doc, bin_data, image_index):
    return view_bytes(doc, bin_data, doc["images"][image_index]["bufferView"])


def write_glb(path, doc, bin_data, replace):
    """Zapisuje GLB z podmienionymi widokami bufora (`replace`: indeks widoku → bajty); reszta danych bez zmian, tylko nowe przesunięcia."""
    out = bytearray()
    views = doc["bufferViews"]
    for i in sorted(range(len(views)), key=lambda i: views[i].get("byteOffset", 0)):
        chunk = replace.get(i, view_bytes(doc, bin_data, i))
        while len(out) % 8:
            out.append(0)
        views[i]["byteOffset"] = len(out)
        views[i]["byteLength"] = len(chunk)
        views[i]["buffer"] = 0
        out += chunk
    while len(out) % 4:
        out.append(0)
    doc["buffers"] = [{"byteLength": len(out)}]
    js = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(out)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(out), 0x004E4942))
        f.write(out)


def texture_image(doc, texture_index):
    tex = doc["textures"][texture_index]
    if "source" in tex:
        return tex["source"]
    for ext in tex.get("extensions", {}).values():
        if "source" in ext:
            return ext["source"]
    raise SystemExit("tekstura %d bez obrazu" % texture_index)


def orm_materials(doc):
    """[(indeks materiału, nazwa, indeks tekstury ORM, indeks obrazu ORM, indeks obrazu albedo lub None)]"""
    out = []
    for i, m in enumerate(doc.get("materials", [])):
        pbr = m.get("pbrMetallicRoughness", {})
        if "metallicRoughnessTexture" not in pbr:
            continue
        t = pbr["metallicRoughnessTexture"]["index"]
        alb = texture_image(doc, pbr["baseColorTexture"]["index"]) if "baseColorTexture" in pbr else None
        out.append((i, m.get("name", "mat%d" % i), t, texture_image(doc, t), alb))
    return out


# ---------------------------------------------------------------- Blender

def run_in_blender():
    import bmesh
    import bpy
    import numpy as np

    argv = sys.argv[sys.argv.index("--") + 1:]
    src, job_path = argv[0], argv[1]
    with open(job_path, encoding="utf-8") as f:
        job = json.load(f)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    for o in bpy.data.objects:
        if o.type == "ARMATURE":
            o.data.pose_position = "REST"      # klipy z pliku (Trzosek) nie mogą wyginać siatki do wypieku
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.context.view_layer.update()
    deps = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in meshes:                           # wymiar z wierzchołków po skinningu (obwiednia obiektu bywa o 60% za duża)
        ev = o.evaluated_get(deps)
        me = ev.to_mesh()
        co = np.empty(len(me.vertices) * 3, dtype=np.float32)
        me.vertices.foreach_get("co", co)
        m = np.array(ev.matrix_world, dtype=np.float32)
        co = co.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3]
        pts.append(co)
        ev.to_mesh_clear()
    pts = np.concatenate(pts)
    height = float((np.percentile(pts, 99.5, axis=0) - np.percentile(pts, 0.5, axis=0)).max())
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = int(job["samples"])
    scene.cycles.seed = 0
    scene.world = bpy.data.worlds.new("ao")
    scene.world.light_settings.distance = height * float(job["dist"])
    bake = scene.render.bake
    bake.use_selected_to_active = False
    bake.use_clear = False                     # teksele poza wyspami UV zostają z wypełnienia znacznikiem (maska pokrycia)
    bake.margin = int(job["margin"])
    bake.margin_type = "EXTEND"
    targets = {}
    marks = {}
    for name, (w, h) in job["materials"].items():
        mat = bpy.data.materials.get(name)
        if mat is None:
            raise SystemExit("brak materiału %s w %s" % (name, src))
        img = bpy.data.images.new("ao_" + name, width=w, height=h, float_buffer=True)
        img.colorspace_settings.name = "Non-Color"
        mark = np.zeros((h * w, 4), dtype=np.float32)
        mark[:, 1] = 1.0                       # znacznik: wypiek AO wpisuje szarość, więc R ≠ G tylko poza wyspami UV
        mark[:, 3] = 1.0
        marks[name] = mark.ravel()
        node = mat.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = img
        mat.node_tree.nodes.active = node
        targets[name] = img
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:                               # ogon Pijawki bierze skórę z kawałka atlasu ciała: wypiek ma tam cień ciała, nie ogona
        o.hide_render = o.name.startswith("tail")
    users = [o for o in meshes if any(s.material is not None and s.material.name in targets for s in o.material_slots) and not o.hide_render]
    for o in users:
        o.select_set(True)
        for s in o.material_slots:                 # wypiek wymaga obrazu w każdym materiale zaznaczonych siatek
            if s.material is not None and s.material.name not in targets:
                node = s.material.node_tree.nodes.new("ShaderNodeTexImage")
                node.image = bpy.data.images.new("ao_skip", width=8, height=8, float_buffer=True)
                s.material.node_tree.nodes.active = node
        # Normalne z geometrii: własne normalne glTF nie odwracają się z trójkątami, a drugi przebieg ich wymaga.
        bpy.context.view_layer.objects.active = o
        if o.data.has_custom_normals:
            bpy.ops.mesh.customdata_custom_splitnormals_clear()
    bpy.context.view_layer.objects.active = users[0]
    print("BAKE AO", os.path.basename(src), "height %.3f" % height, "dist %.4f" % scene.world.light_settings.distance,
          [(n, tuple(i.size)) for n, i in targets.items()], flush=True)

    def bake_pass():
        for name, img in targets.items():
            img.pixels.foreach_set(marks[name])
        bpy.ops.object.bake(type="AO")
        out = {}
        for name, img in targets.items():
            w, h = img.size
            px = np.empty(w * h * 4, dtype=np.float32)
            img.pixels.foreach_get(px)
            out[name] = px.reshape(h, w, 4)[::-1, :, :2].copy()      # Blender: wiersz 0 na dole
        return out

    # Siatki z Meshy i Tripo mają część trójkątów z normalną do środka ciała (gra rysuje je od tyłu, shader odwraca normalną).
    # Promienie AO z takiego trójkąta trafiały w ciało — czarne płaty. Dwa przebiegi (normalne jak w pliku i odwrócone) i jaśniejszy
    # z nich: strona, którą widać z zewnątrz.
    front = bake_pass()
    for o in users:
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.to_mesh(o.data)
        bm.free()
        o.data.update()
    back = bake_pass()
    for name in targets:
        a, b = front[name], back[name]
        flipped = b[:, :, 0] > a[:, :, 0] + 0.05
        cov = np.abs(a[:, :, 0] - a[:, :, 1]) < 1e-4
        print("PASS", name, "odwrócone %.3f" % float((flipped & cov).sum() / max(cov.sum(), 1)), flush=True)
        a[:, :, 0] = np.where(cov, np.maximum(a[:, :, 0], b[:, :, 0]), a[:, :, 0])
        a[:, :, 1] = np.where(cov, a[:, :, 0], a[:, :, 1])
        np.save(job["out"][name], a)
    print("OK", flush=True)


# ---------------------------------------------------------------- obrazy

def _fill(ao, covered):
    """Teksele poza wyspami: AO z najbliższych wysp przez piramidę (push-pull) — mipy nie ciemnieją od tła."""
    import numpy as np
    levels = [(ao * covered, covered.astype(np.float32))]
    while min(levels[-1][0].shape) > 1:
        v, w = levels[-1]
        h2, w2 = (v.shape[0] + 1) // 2, (v.shape[1] + 1) // 2
        pv = np.zeros((h2 * 2, w2 * 2), np.float32)
        pw = np.zeros_like(pv)
        pv[:v.shape[0], :v.shape[1]] = v
        pw[:w.shape[0], :w.shape[1]] = w
        levels.append((pv.reshape(h2, 2, w2, 2).sum((1, 3)), pw.reshape(h2, 2, w2, 2).sum((1, 3))))
    v, w = levels[-1]
    est = np.where(w > 0, v / np.maximum(w, 1e-6), 1.0)
    for v, w in reversed(levels[:-1]):
        up = np.repeat(np.repeat(est, 2, 0), 2, 1)[:v.shape[0], :v.shape[1]]
        est = np.where(w > 0, v / np.maximum(w, 1e-6), up)
    return np.where(covered, ao, est)


def _strength(ao, covered, albedo):
    """Siła AO: jaką część ściemnienia wnęk (AO < 0,7) albedo już ma względem odsłoniętej skóry (AO > 0,95)."""
    import numpy as np
    lum = albedo @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    occ = covered & (ao < 0.7)
    opn = covered & (ao > 0.95)
    if occ.sum() < 200 or opn.sum() < 200:
        return 1.0, 0.0, 1.0
    ao_occ = float(ao[occ].mean())
    d_alb = max(0.0, 1.0 - float(lum[occ].mean()) / max(float(lum[opn].mean()), 1e-4))
    s = (1.0 - ao_occ - d_alb) / max(1.0 - ao_occ, 1e-4)
    return min(1.0, max(0.25, s)), d_alb, ao_occ


def _skin(kind, doc, bin_data, orm):
    """Materiał z `enemy_skin.py`: ORM z nową chropowatością (G) i maską warstwy wody (B) oraz albedo, oba z tekstur źródłowych modelu."""
    import numpy as np
    import enemy_skin
    base, base_bin = read_glb(os.path.join(SKIN_DIR, kind + "_base.glb"))
    _mi, _name, _t, orm_i, alb_i = orm_materials(base)[0]

    def source(i):
        return np.asarray(_decode(image_bytes(base, base_bin, i)).convert("RGB")).astype(np.float32) / 255.0
    rough, wet, alb, masks, covered = enemy_skin.paint(kind, doc, bin_data, orm[:, :, 0], source(orm_i)[:, :, 1], source(alb_i))
    orm[:, :, 1] = _fill(rough.astype(np.float32), covered)
    orm[:, :, 2] = _fill(wet.astype(np.float32), covered)
    for name, m in masks.items():
        sel = covered & (m > 0.8)
        print("SKÓRA", kind, "%-6s %4.1f%% wysp, chropowatość %.3f" % (name, 100.0 * sel.sum() / covered.sum(), float(np.median(rough[sel]))))
    return orm, np.stack([_fill(alb[:, :, i].astype(np.float32), covered) for i in range(3)], 2)


def _muscle(kind, doc, bin_data, orm):
    """Mokre mięśnie z `enemy_skin.py`: ORM z nową chropowatością (B puste — metaliczności model nie ma) i mapa normalnych z włóknami."""
    import numpy as np
    import enemy_skin
    base, base_bin = read_glb(os.path.join(ROOT, "art_src", enemy_skin.MUSCLE[kind]["source"]))
    mi, _name, _t, orm_i, alb_i = orm_materials(base)[0]
    nrm_i = texture_image(base, base["materials"][mi]["normalTexture"]["index"])

    def source(i):
        return np.asarray(_decode(image_bytes(base, base_bin, i)).convert("RGB")).astype(np.float32) / 255.0
    rough, normal, masks, covered = enemy_skin.paint_muscle(kind, doc, bin_data, orm[:, :, 0], source(nrm_i), source(orm_i)[:, :, 1], source(alb_i))
    orm[:, :, 1] = _fill(rough.astype(np.float32), covered)
    orm[:, :, 2] = 0.0
    for name, m in masks.items():
        sel = covered & (m > 0.8)
        print("SKÓRA", kind, "%-6s %4.1f%% wysp, chropowatość %.3f" % (name, 100.0 * sel.sum() / covered.sum(), float(np.median(rough[sel]))))
    return orm, np.stack([_fill(normal[:, :, i].astype(np.float32), covered) for i in range(3)], 2)


def _hide(kind, doc, bin_data, orm):
    """Mięso, pancerz, zęby i oczy z `enemy_skin.py`: ORM z chropowatością (G) i warstwą wody (B) oraz mapa normalnych z włóknami."""
    import numpy as np
    import enemy_skin
    base, base_bin = read_glb(os.path.join(ROOT, "art_src", enemy_skin.HIDE[kind]["source"]))
    mi, _name, _t, _orm_i, alb_i = orm_materials(base)[0]
    nrm_i = texture_image(base, base["materials"][mi]["normalTexture"]["index"])

    def source(i):
        return np.asarray(_decode(image_bytes(base, base_bin, i)).convert("RGB")).astype(np.float32) / 255.0
    rough, wet, normal, masks, covered = enemy_skin.paint_hide(kind, doc, bin_data, orm[:, :, 0], source(nrm_i), source(alb_i))
    orm[:, :, 1] = _fill(rough.astype(np.float32), covered)
    orm[:, :, 2] = _fill(wet.astype(np.float32), covered)
    for name, m in masks.items():
        sel = covered & (m > 0.8)
        print("SKÓRA", kind, "%-6s %4.1f%% wysp, chropowatość %.3f, woda %.2f" % (name, 100.0 * sel.sum() / covered.sum(), float(np.median(rough[sel])), float(np.median(wet[sel]))))
    return orm, np.stack([_fill(normal[:, :, i].astype(np.float32), covered) for i in range(3)], 2)


def _nest(kind, doc, bin_data, orm):
    """Gniazdo z `enemy_skin.py`: ORM jak u Żyły, mapa normalnych z włóknami i albedo w jej barwach."""
    import numpy as np
    import enemy_skin
    base, base_bin = read_glb(os.path.join(ROOT, "art_src", enemy_skin.NEST[kind]["source"]))
    mi, _name, _t, _orm_i, alb_i = orm_materials(base)[0]
    nrm_i = texture_image(base, base["materials"][mi]["normalTexture"]["index"])

    def source(i):
        return np.asarray(_decode(image_bytes(base, base_bin, i)).convert("RGB")).astype(np.float32) / 255.0
    rough, wet, normal, alb, masks, covered = enemy_skin.paint_nest(kind, doc, bin_data, orm[:, :, 0], source(nrm_i), source(alb_i))
    orm[:, :, 1] = _fill(rough.astype(np.float32), covered)
    orm[:, :, 2] = _fill(wet.astype(np.float32), covered)
    for name, m in masks.items():
        sel = covered & (m > 0.8)
        print("SKÓRA", kind, "%-6s %4.1f%% wysp, chropowatość %.3f, woda %.2f" % (name, 100.0 * sel.sum() / covered.sum(), float(np.median(rough[sel])), float(np.median(wet[sel]))))
    normal, alb = (np.stack([_fill(v[:, :, i].astype(np.float32), covered) for i in range(3)], 2) for v in (normal, alb))
    # Normalne w parzystych krokach 8 bitów (najwyżej 0,5° różnicy): bezstratny WebP mniejszy o 0,6 MB, model mieści się w GLB_MAX
    return orm, np.round(np.clip(normal, 0.0, 1.0) * 127.5) * 2.0 / 255.0, alb


def _ghoul(kind, doc, bin_data, orm):
    """Ślepiec z `enemy_skin.py`: mięso, czaszka, pazury i szmaty w ORM (G, B), relief ścięgien w normalnych i nowe albedo."""
    import numpy as np
    import enemy_skin
    base, base_bin = read_glb(os.path.join(ROOT, "art_src", enemy_skin.GHOUL[kind]["source"]))
    mi, _name, _t, orm_i, alb_i = orm_materials(base)[0]
    nrm_i = texture_image(base, base["materials"][mi]["normalTexture"]["index"])

    def source(i):
        return np.asarray(_decode(image_bytes(base, base_bin, i)).convert("RGB")).astype(np.float32) / 255.0
    rough, wet, normal, alb, masks, covered = enemy_skin.paint_ghoul(kind, doc, bin_data, orm[:, :, 0], source(nrm_i), source(orm_i)[:, :, 1], source(alb_i))
    orm[:, :, 1] = _fill(rough.astype(np.float32), covered)
    orm[:, :, 2] = _fill(wet.astype(np.float32), covered)
    for name, m in masks.items():
        sel = covered & (m > 0.8)
        print("SKÓRA", kind, "%-6s %4.1f%% wysp, chropowatość %.3f, woda %.2f" % (name, 100.0 * sel.sum() / covered.sum(), float(np.median(rough[sel])), float(np.median(wet[sel]))))
    normal, alb = (np.stack([_fill(v[:, :, i].astype(np.float32), covered) for i in range(3)], 2) for v in (normal, alb))
    return orm, np.round(np.clip(normal, 0.0, 1.0) * 127.5) * 2.0 / 255.0, alb      # parzyste kroki 8 bitów jak w gnieździe: mniejszy WebP


def _robe(kind, doc, bin_data, orm):
    """Kapłan z `enemy_skin.py`: tkanina, skóra i ozdoby w ORM (G i B; B jest też mapą dla ran). Kolor i normalne bez zmian."""
    import numpy as np
    import enemy_skin
    base, base_bin = read_glb(os.path.join(ROOT, "art_src", enemy_skin.ROBE[kind]["source"]))
    _mi, _name, _t, orm_i, alb_i = orm_materials(base)[0]

    def source(i):
        return np.asarray(_decode(image_bytes(base, base_bin, i)).convert("RGB")).astype(np.float32) / 255.0
    rough, wet, masks, covered = enemy_skin.paint_robe(kind, doc, bin_data, orm[:, :, 0], source(orm_i)[:, :, 1], source(alb_i))
    orm[:, :, 1] = _fill(rough.astype(np.float32), covered)
    orm[:, :, 2] = _fill(wet.astype(np.float32), covered)
    for name, m in masks.items():
        sel = covered & (m > 0.8)
        print("SKÓRA", kind, "%-6s %4.1f%% wysp, chropowatość %.3f, woda %.2f" % (name, 100.0 * sel.sum() / covered.sum(), float(np.median(rough[sel])), float(np.median(wet[sel]))))
    return orm


def _husk(kind, doc, bin_data, orm):
    """Żerca z `enemy_skin.py`: sucha skóra i czaszka w ORM (G, B), relief w normalnych i albedo bez żółtych łat."""
    import numpy as np
    import enemy_skin
    base, base_bin = read_glb(os.path.join(ROOT, "art_src", enemy_skin.HUSK[kind]["source"]))
    mi, _name, _t, _orm_i, alb_i = orm_materials(base)[0]
    nrm_i = texture_image(base, base["materials"][mi]["normalTexture"]["index"])

    def source(i):
        return np.asarray(_decode(image_bytes(base, base_bin, i)).convert("RGB")).astype(np.float32) / 255.0
    rough, wet, normal, alb, masks, covered = enemy_skin.paint_husk(kind, doc, bin_data, orm[:, :, 0], source(nrm_i), source(alb_i))
    orm[:, :, 1] = _fill(rough.astype(np.float32), covered)
    orm[:, :, 2] = _fill(wet.astype(np.float32), covered)
    for name, m in masks.items():
        sel = covered & (m > 0.8)
        print("SKÓRA", kind, "%-6s %4.1f%% wysp, chropowatość %.3f, warstwa %.2f" % (name, 100.0 * sel.sum() / covered.sum(), float(np.median(rough[sel])), float(np.median(wet[sel]))))
    normal, alb = (np.stack([_fill(v[:, :, i].astype(np.float32), covered) for i in range(3)], 2) for v in (normal, alb))
    return orm, np.round(np.clip(normal, 0.0, 1.0) * 255.0 / NORMAL_STEP) * NORMAL_STEP / 255.0, alb


def _leech(kind, doc, bin_data, orm):
    """Śluz, płyty, dziąsła i zęby z `enemy_skin.py`: ORM z chropowatością (G) i warstwą wody (B), mapa normalnych i albedo."""
    import numpy as np
    import enemy_skin
    # kolor i normalne z samego modelu, a nie ze źródła Tripo: `rig_leech.py` przemalował w atlasie oba boki (pełna rozdzielczość, tu dopiero maleją)
    mi, _name, _t, _orm_i, alb_i = orm_materials(doc)[0]
    nrm_i = texture_image(doc, doc["materials"][mi]["normalTexture"]["index"])

    def source(i):
        return np.asarray(_decode(image_bytes(doc, bin_data, i)).convert("RGB")).astype(np.float32) / 255.0
    rough, wet, normal, alb, masks, covered = enemy_skin.paint_leech(kind, doc, bin_data, orm[:, :, 0], source(nrm_i), source(alb_i))
    orm[:, :, 1] = _fill(rough.astype(np.float32), covered)
    orm[:, :, 2] = _fill(wet.astype(np.float32), covered)
    for name, m in masks.items():
        sel = covered & (m > 0.8)
        print("SKÓRA", kind, "%-6s %4.1f%% wysp, chropowatość %.3f, woda %.2f" % (name, 100.0 * sel.sum() / covered.sum(), float(np.median(rough[sel])), float(np.median(wet[sel]))))
    normal, alb = (np.stack([_fill(v[:, :, i].astype(np.float32), covered) for i in range(3)], 2) for v in (normal, alb))
    # drobne pory nie kompresują się bez strat: X i Y co 2, Z co 8 poziomów (gra i tak liczy Z z X i Y — BC5) dają mapę o 1/4 mniejszą; krok to 0,9°
    return orm, np.round(normal * 255.0 / NORMAL_STEP) * NORMAL_STEP / 255.0, alb


def add_flow_uv(kind, force):
    """Drugie UV Pijawki (`enemy_skin.flow_uv`) dopisane na końcu GLB; reszta pliku bez zmian. Idzie po wypieku tekstur."""
    import enemy_skin
    path = os.path.join(OUT, kind + ".glb")
    doc, bin_data = read_glb(path)
    todo = [i for i, m in enumerate(doc["meshes"]) if "TEXCOORD_1" not in m["primitives"][0]["attributes"]]
    if not todo and not force:
        print("%s: drugie UV już jest" % kind)
        return
    for i in range(len(doc["meshes"])):
        raw = enemy_skin.flow_uv(doc, bin_data, i).tobytes()
        at = doc["meshes"][i]["primitives"][0]["attributes"]
        if "TEXCOORD_1" in at:                                             # powtórka: ten sam widok bufora
            view = doc["bufferViews"][doc["accessors"][at["TEXCOORD_1"]]["bufferView"]]
            bin_data = bin_data[:view["byteOffset"]] + raw + bin_data[view["byteOffset"] + view["byteLength"]:]
            continue
        bin_data += b"\0" * (-len(bin_data) % 8)
        doc["bufferViews"].append({"buffer": 0, "byteOffset": len(bin_data), "byteLength": len(raw), "target": 34962})
        doc["accessors"].append({"bufferView": len(doc["bufferViews"]) - 1, "componentType": 5126, "count": len(raw) // 8, "type": "VEC2"})
        at["TEXCOORD_1"] = len(doc["accessors"]) - 1
        bin_data += raw
    write_glb(path, doc, bin_data, {})
    print("%s: drugie UV zapisane, rozmiar %d" % (kind, os.path.getsize(path)))


def _tilt(px):
    """Średnie nachylenie mapy normalnych w stopniach."""
    import numpy as np
    n = px * 2.0 - 1.0
    return float(np.degrees(np.arctan2(np.hypot(n[:, :, 0], n[:, :, 1]), np.maximum(n[:, :, 2], 1e-3))).mean())


def _jpeg(img, quality=JPEG_Q):
    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=quality, optimize=True, subsampling=0 if quality > JPEG_Q else -1)
    return buf.getvalue()


def _decode(raw):
    from PIL import Image
    return Image.open(io.BytesIO(raw))


def _webp_lossless(doc, image_index, img):
    """Obraz `image_index` jako bezstratny WebP: bajty do podmiany widoku, a tekstury z tym obrazem dostają `EXT_texture_webp`."""
    buf = io.BytesIO()
    img.convert("RGB").save(buf, format="WEBP", lossless=True, method=6)
    doc["images"][image_index]["mimeType"] = "image/webp"
    for t in doc["textures"]:
        if t.get("source") == image_index:
            t.setdefault("extensions", {})["EXT_texture_webp"] = {"source": t.pop("source")}
    for key in ("extensionsUsed", "extensionsRequired"):
        names = doc.setdefault(key, [])
        if "EXT_texture_webp" not in names:
            names.append("EXT_texture_webp")
    return buf.getvalue()


# ---------------------------------------------------------------- przebieg

def _blender():
    exe = os.environ.get("BLENDER")
    if not exe and os.name == "nt":
        found = sorted(glob.glob(r"C:\Program Files\Blender Foundation\Blender *\blender.exe"))
        exe = found[-1] if found else None
    exe = exe or shutil.which("blender")
    if not exe:
        raise SystemExit("Nie znaleziono Blendera (ustaw BLENDER=ścieżka)")
    return exe


def bake_kind(kind, samples, force):
    import numpy as np
    from PIL import Image
    path = os.path.join(OUT, kind + ".glb")
    doc, bin_data = read_glb(path)
    extras = doc.setdefault("asset", {}).setdefault("extras", {})
    if "enemy_ao" in extras and not force:
        print("%s: już po wypieku (%s), pomijam — --force wypieka od nowa" % (kind, extras["enemy_ao"]))
        return
    if "enemy_ao" in extras and kind in LEECH_OK:
        raise SystemExit("%s: skóra powstaje z tekstur modelu, więc drugi wypiek nałożyłby ją na siebie. Najpierw `rig_leech.py`, potem wypiek." % kind)
    mats = orm_materials(doc)
    tmp = tempfile.mkdtemp(prefix="enemy_ao_")
    try:
        job = {"samples": samples, "dist": AO_DIST, "margin": 0, "materials": {}, "out": {}}
        sizes = {}
        for mi, name, _t, img_i, _alb in mats:
            w, h = _decode(image_bytes(doc, bin_data, img_i)).size
            sizes[name] = (w, h)
            job["materials"][name] = [w, h]
            job["out"][name] = os.path.join(tmp, "m%d.npy" % mi)
        job["margin"] = max(4, max(w for w, _ in sizes.values()) // 128)
        job_path = os.path.join(tmp, "job.json")
        with open(job_path, "w", encoding="utf-8") as f:
            json.dump(job, f)
        subprocess.run([_blender(), "-b", "--factory-startup", "--python-exit-code", "1", "-P", os.path.abspath(__file__), "--", path, job_path],
                       check=True)
        replace = {}
        report = {}
        for mi, name, t, img_i, alb_i in mats:
            px = np.load(job["out"][name])
            covered = np.abs(px[:, :, 0] - px[:, :, 1]) < 1e-4
            ao = _fill(np.clip(px[:, :, 0], 0.0, 1.0), covered)
            orm = np.asarray(_decode(image_bytes(doc, bin_data, img_i)).convert("RGB")).astype(np.float32) / 255.0
            orm[:, :, 0] = ao
            if kind in SKIN_OK:
                orm, skin_alb = _skin(kind, doc, bin_data, orm)
                replace[doc["images"][alb_i]["bufferView"]] = _jpeg(Image.fromarray(np.round(np.clip(skin_alb, 0.0, 1.0) * 255.0).astype(np.uint8)))
                doc["images"][alb_i]["mimeType"] = "image/jpeg"
            if kind in ROBE_OK:
                orm = _robe(kind, doc, bin_data, orm)
            if kind in MUSCLE_OK or kind in HIDE_OK or kind in NEST_OK or kind in GHOUL_OK or kind in LEECH_OK or kind in HUSK_OK:
                if kind in NEST_OK or kind in GHOUL_OK or kind in HUSK_OK:
                    orm, normal, skin_alb = (_nest if kind in NEST_OK else (_husk if kind in HUSK_OK else _ghoul))(kind, doc, bin_data, orm)
                    replace[doc["images"][alb_i]["bufferView"]] = _jpeg(Image.fromarray(np.round(np.clip(skin_alb, 0.0, 1.0) * 255.0).astype(np.uint8)), 95)
                    doc["images"][alb_i]["mimeType"] = "image/jpeg"
                elif kind in LEECH_OK:
                    orm, normal, leech_alb = _leech(kind, doc, bin_data, orm)
                    replace[doc["images"][alb_i]["bufferView"]] = _jpeg(Image.fromarray(np.round(np.clip(leech_alb, 0.0, 1.0) * 255.0).astype(np.uint8)), 95)
                else:
                    orm, normal = (_muscle if kind in MUSCLE_OK else _hide)(kind, doc, bin_data, orm)
                nrm_i = texture_image(doc, doc["materials"][mi]["normalTexture"]["index"])
                # bezstratnie (WebP, jak Wołek): włókna mają 2–3 px, a JPEG nawet w jakości 95 dawał w normalnych bloki 8 × 8 widoczne w zbliżeniu
                replace[doc["images"][nrm_i]["bufferView"]] = _webp_lossless(doc, nrm_i, Image.fromarray(np.round(np.clip(normal, 0.0, 1.0) * 255.0).astype(np.uint8)))
            if alb_i is not None and doc["images"][alb_i].get("mimeType") == "image/png":
                alb_png = _decode(image_bytes(doc, bin_data, alb_i))
                if alb_png.mode == "RGB" or (alb_png.mode == "RGBA" and alb_png.getextrema()[3][0] == 255):      # przezroczystość zostaje w PNG
                    replace[doc["images"][alb_i]["bufferView"]] = _jpeg(alb_png.convert("RGB"), 95)
                    doc["images"][alb_i]["mimeType"] = "image/jpeg"
            raw = _jpeg(Image.fromarray(np.round(orm * 255.0).astype(np.uint8)), 95 if kind in ROBE_OK else JPEG_Q)      # Kapłan: B bez podpróbkowania, bo tnie rany na brzegu szaty
            replace[doc["images"][img_i]["bufferView"]] = raw
            doc["images"][img_i]["mimeType"] = "image/jpeg"
            doc["materials"][mi]["occlusionTexture"] = {"index": t}
            s, d_alb, ao_occ = 1.0, 0.0, 1.0
            if alb_i is not None:
                alb = _decode(image_bytes(doc, bin_data, alb_i)).convert("RGB").resize(sizes[name], Image.BILINEAR)
                s, d_alb, ao_occ = _strength(ao, covered, np.asarray(alb).astype(np.float32) / 255.0)
            report[name] = {"ao_mean": round(float(ao[covered].mean()), 3), "ao_p5": round(float(np.percentile(ao[covered], 5)), 3),
                            "cover": round(float(covered.mean()), 3), "albedo_dark": round(d_alb, 3), "ao_occ": round(ao_occ, 3),
                            "strength": round(s, 2), "rough_mean": round(float(orm[:, :, 1][covered].mean()), 3)}
        extras["enemy_ao"] = {"samples": samples, "dist": AO_DIST, "tool": "bake_enemy_ao.py"}
        write_glb(path, doc, bin_data, replace)
        print("WYNIK", kind, json.dumps(report, ensure_ascii=False), "rozmiar", os.path.getsize(path))
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def format_kind(kind, force):
    """Wołek: albedo i ORM jako JPEG, mapa normalnych bezstratnie w WebP (EXT_texture_webp)."""
    from PIL import Image
    path = os.path.join(OUT, kind + ".glb")
    doc, bin_data = read_glb(path)
    extras = doc.setdefault("asset", {}).setdefault("extras", {})
    if "enemy_ao" in extras and not force:
        print("%s: tekstury już przepisane (%s), pomijam" % (kind, extras["enemy_ao"]))
        return
    normal_imgs = {texture_image(doc, m["normalTexture"]["index"]) for m in doc.get("materials", []) if "normalTexture" in m}
    replace = {}
    for i, im in enumerate(doc["images"]):
        img = _decode(image_bytes(doc, bin_data, i)).convert("RGB")
        if i in normal_imgs:
            buf = io.BytesIO()
            img.save(buf, format="WEBP", lossless=True, method=6)
            replace[im["bufferView"]] = buf.getvalue()
            im["mimeType"] = "image/webp"
        else:
            replace[im["bufferView"]] = _jpeg(img)
            im["mimeType"] = "image/jpeg"
    for t in doc["textures"]:
        if t.get("source") in normal_imgs:
            t.setdefault("extensions", {})["EXT_texture_webp"] = {"source": t.pop("source")}
    for key in ("extensionsUsed", "extensionsRequired"):
        names = doc.setdefault(key, [])
        if "EXT_texture_webp" not in names:
            names.append("EXT_texture_webp")
    extras["enemy_ao"] = {"formats": "jpeg%d+webp_lossless" % JPEG_Q, "tool": "bake_enemy_ao.py"}
    write_glb(path, doc, bin_data, replace)
    print("WYNIK", kind, "rozmiar", os.path.getsize(path))


def check():
    """Bez zmian: AO nie płaskie, skóry z `enemy_skin.py` na miejscu, Wołek, Żyła, gniazdo, Pijawka i Ślepiec w JPEG + WebP bez strat i w limicie rozmiaru. Kod 1 przy błędzie."""
    import numpy as np
    bad = []
    for kind in AO_KINDS + SOURCE_AO_KINDS:
        doc, bin_data = read_glb(os.path.join(OUT, kind + ".glb"))
        for _mi, name, _t, img_i, _alb in orm_materials(doc):
            orm = np.asarray(_decode(image_bytes(doc, bin_data, img_i)).convert("RGB")).astype(np.float32) / 255.0
            r = float(orm[:, :, 0].mean())
            line = "%s/%s: R %.3f" % (kind, name, r)
            if r > FLAT_R:
                bad.append(line + " — płaskie AO")
            if kind in HIDE_OK or kind in NEST_OK or kind in GHOUL_OK:
                wet = orm[:, :, 2] > 0.3
                dry = orm[:, :, 2] < 0.15
                v = {"rough": float(np.median(orm[:, :, 1][wet])) if wet.any() else 1.0, "share": float(wet.mean()),
                     "chitin": float(np.median(orm[:, :, 1][dry])) if dry.any() else 0.0, "dry": float(dry.mean()),
                     "tilt": _tilt(np.asarray(_decode(image_bytes(doc, bin_data, texture_image(doc, doc["materials"][_mi]["normalTexture"]["index"])))
                                              .convert("RGB")).astype(np.float32) / 255.0)}
                line += " mięso G %.3f (%.0f%% obrazu), pancerz G %.3f (%.0f%%), normalne %.1f°" % (v["rough"], 100.0 * v["share"], v["chitin"],
                                                                                                100.0 * v["dry"], v["tilt"])
                ok = HIDE_OK.get(kind) or NEST_OK.get(kind) or GHOUL_OK[kind]
                if "pore" in ok:
                    alb = np.asarray(_decode(image_bytes(doc, bin_data, _alb)).convert("RGB")).astype(np.float32) / 255.0
                    lin = np.where(alb <= 0.04045, alb / 12.92, ((alb + 0.055) / 1.055) ** 2.4)
                    hot = lin[:, :, 0] > 0.5
                    v["pore"] = float(np.median(lin[:, :, 1][hot] / lin[:, :, 0][hot])) if hot.any() else 1.0
                    line += " pory G/R %.2f" % v["pore"]
                if "bone" in ok:
                    import enemy_skin
                    v["bone"] = enemy_skin.bone_peak(doc, bin_data, _decode(image_bytes(doc, bin_data, _alb)))
                    line += " kość p95 %.2f" % v["bone"]
                if not all(ok[k][0] <= v[k] <= ok[k][1] for k in ok):
                    bad.append(line + " — poza %s; brak `enemy_skin.py` po wypieku?" % ok)
            if kind in LEECH_OK:
                wet, dry = orm[:, :, 2] > 0.5, orm[:, :, 2] < 0.3
                v = {"rough": float(np.median(orm[:, :, 1][wet])) if wet.any() else 1.0, "share": float(wet.mean()),
                     "plate": float(np.median(orm[:, :, 1][dry])) if dry.any() else 0.0, "dry": float(dry.mean()),
                     "tilt": _tilt(np.asarray(_decode(image_bytes(doc, bin_data, texture_image(doc, doc["materials"][_mi]["normalTexture"]["index"])))
                                              .convert("RGB")).astype(np.float32) / 255.0)}
                line += " śluz G %.3f (%.0f%% obrazu), płyty G %.3f (%.0f%%), normalne %.1f°" % (v["rough"], 100.0 * v["share"], v["plate"],
                                                                                             100.0 * v["dry"], v["tilt"])
                ok = LEECH_OK[kind]
                if not all(ok[k][0] <= v[k] <= ok[k][1] for k in ok):
                    bad.append(line + " — poza %s; brak `enemy_skin.py` po wypieku?" % ok)
            if kind in ROBE_OK:
                b = orm[:, :, 2]
                flesh, cloth, charm = b > 0.15, b < 0.045, (b > 0.07) & (b < 0.11)
                v = {"rough": float(np.median(orm[:, :, 1][flesh])) if flesh.any() else 1.0, "share": float(flesh.mean()),
                     "cloth": float(np.median(orm[:, :, 1][cloth])) if cloth.any() else 0.0, "dry": float(cloth.mean()), "charm": float(charm.mean())}
                line += " skóra G %.3f (%.0f%% obrazu), tkanina G %.3f (%.0f%%), ozdoby %.1f%%" % (v["rough"], 100.0 * v["share"], v["cloth"],
                                                                                              100.0 * v["dry"], 100.0 * v["charm"])
                ok = ROBE_OK[kind]
                if not all(ok[k][0] <= v[k] <= ok[k][1] for k in ok):
                    bad.append(line + " — poza %s; brak `enemy_skin.py` po wypieku?" % ok)
            if kind in HUSK_OK:
                import enemy_skin
                v = {"rough": float(np.median(orm[:, :, 1])), "gold": enemy_skin.gold_share(_decode(image_bytes(doc, bin_data, _alb))),
                     "tilt": _tilt(np.asarray(_decode(image_bytes(doc, bin_data, texture_image(doc, doc["materials"][_mi]["normalTexture"]["index"])))
                                              .convert("RGB")).astype(np.float32) / 255.0)}
                line += " skóra G %.3f, żółte łaty %.2f%%, normalne %.1f°" % (v["rough"], 100.0 * v["gold"], v["tilt"])
                ok = HUSK_OK[kind]
                if not all(ok[k][0] <= v[k] <= ok[k][1] for k in ok):
                    bad.append(line + " — poza %s; brak `enemy_skin.py` po wypieku?" % ok)
            if kind in SKIN_OK:
                wet = orm[:, :, 2] > 0.3
                g = float(np.median(orm[:, :, 1][wet])) if wet.any() else 1.0
                line += " skóra G %.3f, pod wodą %.0f%% obrazu" % (g, 100.0 * wet.mean())
                ok = SKIN_OK[kind]
                if not (ok["rough"][0] <= g <= ok["rough"][1] and ok["share"][0] <= wet.mean() <= ok["share"][1]):
                    bad.append(line + " — poza %s; brak `enemy_skin.py` po wypieku?" % ok)
            if kind in MUSCLE_OK:
                g, dry = float(np.median(orm[:, :, 1])), float((orm[:, :, 1] > 0.5).mean())
                tilt = _tilt(np.asarray(_decode(image_bytes(doc, bin_data, texture_image(doc, doc["materials"][_mi]["normalTexture"]["index"])))
                                        .convert("RGB")).astype(np.float32) / 255.0)
                line += " mięśnie G %.3f, suche %.0f%% obrazu, normalne %.1f°" % (g, 100.0 * dry, tilt)
                ok = MUSCLE_OK[kind]
                if not all(ok[k][0] <= v <= ok[k][1] for k, v in (("rough", g), ("dry", dry), ("tilt", tilt))):
                    bad.append(line + " — poza %s; brak `enemy_skin.py` po wypieku?" % ok)
            print(line)
    for kind in ("wolek", "vein", "nest", "leech", "slepiec", "zerca"):
        path = os.path.join(OUT, kind + ".glb")
        doc, bin_data = read_glb(path)
        size = os.path.getsize(path)
        if kind in LEECH_OK and not all("TEXCOORD_1" in m["primitives"][0]["attributes"] for m in doc["meshes"]):
            bad.append("%s: brak drugiego UV (woda po wynurzeniu): `--only=%s --flow-uv`" % (kind, kind))
        print("%s: %s, %.2f MB" % (kind, [im.get("mimeType") for im in doc["images"]], size / 1048576.0))
        if size > GLB_MAX:
            bad.append("%s.glb %.2f MB > 6,5 MB" % (kind, size / 1048576.0))
        normal_imgs = {texture_image(doc, m["normalTexture"]["index"]) for m in doc["materials"] if "normalTexture" in m}
        if not normal_imgs:
            bad.append("%s: brak mapy normalnych" % kind)
        for i, im in enumerate(doc["images"]):
            raw = image_bytes(doc, bin_data, i)
            if i in normal_imgs and not (im.get("mimeType") == "image/webp" and raw[12:16] == b"VP8L"):
                bad.append("%s: mapa normalnych nie jest bezstratnym WebP" % kind)
            if i not in normal_imgs and im.get("mimeType") != "image/jpeg":
                bad.append("%s: obraz %s nie jest JPEG" % (kind, im.get("name")))
    for b in bad:
        print("BŁĄD", b)
    print("[ENEMY-AO] %s" % ("FAIL" if bad else "PASS"))
    return 1 if bad else 0


def main():
    global OUT
    args = sys.argv[1:]
    OUT = next((os.path.abspath(a.split("=", 1)[1]) for a in args if a.startswith("--dir=")), OUT)   # próba na kopiach GLB
    if "--check" in args:
        sys.exit(check())
    only = next((a.split("=")[1].split(",") for a in args if a.startswith("--only=")), AO_KINDS + FORMAT_KINDS)
    samples = int(next((a.split("=")[1] for a in args if a.startswith("--samples=")), 128))
    force = "--force" in args
    for kind in only:
        if kind in FORMAT_KINDS:
            format_kind(kind, force)
        elif kind in AO_KINDS:
            if "--flow-uv" not in args:
                bake_kind(kind, samples, force)
            if kind in LEECH_OK:
                add_flow_uv(kind, force or "--flow-uv" in args)
        else:
            raise SystemExit("%s: poza zakresem E6 (Łupacz — osobny PR modelu)" % kind)


if __name__ == "__main__":
    try:
        import bpy  # noqa: F401
    except ImportError:
        main()
    else:
        run_in_blender()
