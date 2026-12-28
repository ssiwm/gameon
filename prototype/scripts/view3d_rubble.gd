extends Node
## Przegrody i gruz w widoku 3D (część `view3d.gd`; stan: breakable.gd): uszkodzenia, zawały i stemple, zabite deskami przejścia, kraty szybów, bryły
## pre-fraktury i ich rozgrzewka pod planszą wczytywania (DESTRUCTION_PLAN.md).

const VIEW := preload("res://scripts/view3d.gd")
const View3DMarks := preload("res://scripts/view3d_marks.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Decal3D := preload("res://scripts/decal3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const DamageMask := preload("res://scripts/damage_mask.gd")
const ImpactMarks := preload("res://scripts/impact_marks.gd")
const Vfx := preload("res://scripts/vfx.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const ModelData := preload("res://scripts/model_data.gd")
const StalkerWet := preload("res://scripts/stalker_wet.gd")
const VeinFx := preload("res://scripts/vein_fx.gd")                  ## Żyła: zapowiedzi, fala, wynurzenie i żar paszczy
const MimicDecoy := preload("res://scripts/mimic_decoy.gd")
const MothFx := preload("res://scripts/moth_fx.gd")
const Heap3D := preload("res://scripts/heap3d.gd")
const Pulse3D := preload("res://scripts/pulse3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const LoadSlice := preload("res://scripts/load_slice.gd")

var _view: VIEW               ## właściciel: wspólny stan widoku i pozostałe części

## Gruz po rozbitej ścianie: model `rubble` na podłodze przejścia (w głębi, żeby nie zasłaniał drogi) i dwa wyszczerbione fragmenty muru
## przy stropie — wyrwa zamiast gładkiego otworu. Żyje z geometrią mapy.
## Maska uszkodzeń zniszczalnego elementu (`damage_mask.gd`) jako `material_overlay` modelu: plamy z serwera odciskane przy każdej nowej paczce.
func _damage_overlay(n: Node, mi: MeshInstance3D, w_m: float, h_m: float) -> Dictionary:
	var chip: Array = n.call("mat_def").get("chip", [Color(1.6, 1.35, 1.2), Color(0.3, 0.24, 0.22)])
	var img := DamageMask.create(w_m, h_m)
	var tex := ImageTexture.create_from_image(img)
	var sm := ShaderMaterial.new()
	sm.shader = PipeWarm.shader(DamageMask.OVERLAY_SHADER)
	sm.set_shader_parameter("mask", tex)
	sm.set_shader_parameter("half_size", Vector2(w_m, h_m) * 0.5)
	sm.set_shader_parameter("fresh", Vector3((chip[0] as Color).r, (chip[0] as Color).g, (chip[0] as Color).b))
	sm.set_shader_parameter("deep", Vector3((chip[1] as Color).r, (chip[1] as Color).g, (chip[1] as Color).b))
	mi.material_overlay = sm
	return {"img": img, "tex": tex, "done": 0, "holes_done": 0, "epoch": 0, "w": w_m, "h": h_m}

## Nowe plamy i dziury elementu `n` (od ostatniego odcisku) do maski i jedna aktualizacja tekstury.
func _stamp_damage(n: Node, d: Dictionary) -> void:
	var total := int(n.get("splat_total"))
	var holes_total := int(n.get("hole_total"))
	var epoch := int(n.get("damage_epoch"))
	if epoch != int(d["epoch"]):                  # reset (wipe, punkt kontrolny): maska od zera, potem wszystkie zapamiętane plamy
		(d["img"] as Image).fill(Color(0, 0, 0))
		d["done"] = 0
		d["holes_done"] = 0
		d["epoch"] = epoch
		if total == 0:
			(d["tex"] as ImageTexture).update(d["img"])
			return
	if total == int(d["done"]) and holes_total == int(d["holes_done"]):
		return
	var sp: PackedFloat32Array = n.get("splats")
	var fresh := mini(total - int(d["done"]), sp.size() / 4)
	for k in range(sp.size() / 4 - fresh, sp.size() / 4):
		DamageMask.stamp(d["img"], sp[k * 4], sp[k * 4 + 1], sp[k * 4 + 2] * VIEW.PX, int(sp[k * 4 + 3]), float(d["w"]), float(d["h"]))
	var hl: PackedFloat32Array = n.get("holes")
	var fresh_h := mini(holes_total - int(d["holes_done"]), hl.size() / 3)
	for k in range(hl.size() / 3 - fresh_h, hl.size() / 3):
		DamageMask.stamp_hole(d["img"], hl[k * 3], hl[k * 3 + 1], hl[k * 3 + 2] * VIEW.PX, float(d["w"]), float(d["h"]))
	(d["tex"] as ImageTexture).update(d["img"])
	d["done"] = total
	d["holes_done"] = holes_total

## Bryła przegrody wg materiału (`breakable.gd`): zamurowanie — beton ściany; deski i kratka — sama bryła niewidoczna (przezroczysta,
## bez cienia), widać konstrukcję w poprzek korytarza (`_barricade`, `_grate`) i korytarz za nią.
func _barrier_mat(mat_id: String) -> Material:
	match mat_id:
		"rubble":
			# zawał: rozbity mur z betonu — tekstura muru (Bricks097) robiła z zawału ścianę z cegieł (playtest 1.1, BARRIER_FIX_PLAN.md B0)
			var soil := Level3D.make_pbr("concrete", 0.7, Color(0.24, 0.23, 0.22), 0.95, 1.0, 1.0, false, "stone").duplicate() as StandardMaterial3D
			soil.albedo_color = soil.albedo_color * Color(0.74, 0.72, 0.68)      # rozbity mur za kupą: zwietrzały beton z brudem
			return soil
		"grate", "planks":
			var clear := StandardMaterial3D.new()
			clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			clear.albedo_color = Color(0, 0, 0, 0)
			clear.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			return clear
	return Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone")

const RUBBLE_GRAVEL := 30                  ## drobnego gruzu przy podstawie (MultiMesh)
const RUBBLE_CORE_BACK := 0.6              ## m: początek układu zawału (`tools/rubble_pile_gen.py`) za płaszczyzną przegrody
const RUBBLE_PILE_ROWS := [3, 4, 5]        ## wysokości przejść (rzędy kafli) z gotowym zawałem z symulacji (`tools/rubble_pile_gen.py`; 3 — W5)
const RUBBLE_PILE_VARIANTS := 2            ## wariantów na wysokość
const CAVE_CRACKS_M := 7.0                 ## m: bok dekala pęknięć tylnej ściany nad zawałem (`d_crack_cave.png`)
## Odcienie gruzu (mnożnik barwy): czysty beton, ciemny zawilgocony, zażółcony zaciekiem, szary brudny — kawałki nie są jednym płaskim szarym.
const RUBBLE_TINTS := [Color(1.0, 1.0, 1.0), Color(0.68, 0.67, 0.64), Color(0.92, 0.84, 0.7), Color(0.52, 0.5, 0.48)]

var _rebar_mat: StandardMaterial3D = null
var _tint_cache := {}                      ## "id materiału:odcień" → zabarwiona kopia
static var _pile_cache := {}               ## "zestaw_rzędy_wariant" → {nazwa części → ArrayMesh z materiałami gry}
var _pile_wall_cache := {}                 ## płyta przesunięta do układu przegrody (klucz: zestaw, wariant, wysokość, lico)
var _cave_crack_tex: Texture2D = null

## Pręty zbrojenia z rozbitego betonu: zardzewiała stal.
func _rubble_rebar_mat() -> StandardMaterial3D:
	if _rebar_mat == null:
		_rebar_mat = StandardMaterial3D.new()
		_rebar_mat.albedo_color = Color(0.24, 0.14, 0.09)
		_rebar_mat.roughness = 0.75
		_rebar_mat.metallic = 0.45
	return _rebar_mat

## Kopia materiału `base` zabarwiona odcieniem `k` z `RUBBLE_TINTS` (0 = bez zmian); jedna na parę, wspólna dla wszystkich kup.
func _tinted(base: Material, k: int) -> Material:
	if k <= 0 or not base is StandardMaterial3D:
		return base
	var key := "%d:%d" % [base.get_instance_id(), k]
	if not _tint_cache.has(key):
		var m := (base as StandardMaterial3D).duplicate() as StandardMaterial3D
		m.albedo_color = m.albedo_color * (RUBBLE_TINTS[k % RUBBLE_TINTS.size()] as Color)
		_tint_cache[key] = m
	return _tint_cache[key]

## Drobny gruz przy podstawie: `count` kamyków (bryły skały w skali 5–10 cm) w MultiMesh — jedno wywołanie rysowania na kształt.
func _rubble_gravel(parent: Node3D, rng: RandomNumberGenerator, count: int, half_w: float, y0: float, z_min: float, z_max: float) -> void:
	var rocks := _fracture_meshes("rubble")
	if rocks.is_empty():
		return
	var per := ceili(float(count) / 3.0)
	for k in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = rocks[k % rocks.size()]
		mm.instance_count = per
		for i in per:
			var bs := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3.ONE * rng.randf_range(0.18, 0.34))
			mm.set_instance_transform(i, Transform3D(bs, Vector3(rng.randf_range(-half_w, half_w), y0 + 0.03, rng.randf_range(z_min, z_max))))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Gravel%d" % k
		mmi.multimesh = mm
		mmi.layers = VIEW.LAYER_WORLD
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)

## Zestaw zawału wg stropu nad strefą (`feet` — stopy przegrody w px, `rows` — wysokość w kaflach): skała i ziemia („#”) — kopalnia
## (skalny blok, deski okładziny, ziemia), inaczej budynek (płyta betonu na prętach, cegły).
func _cave_set(feet: Vector2, rows: int) -> String:
	var r := int(roundf(feet.y / 16.0)) - rows - 1
	var c := int(floorf(feet.x / 16.0))
	if r >= 0 and r < _view._rows.size() and c >= 0 and c < String(_view._rows[r]).length() and String(_view._rows[r])[c] == "#":
		return "mine"
	return "concrete"

## Wariant zawału strefy `zone` (`tools/rubble_pile_gen.py`: 0 — górna krawędź płyty przechylona w prawo, 1 — w lewo): z dala od
## stempla, który ją trzymał — jego koniec płyty opadł na podłogę, drugi brzeg został przy stropie. Bez stempla — 0.
func _cave_variant(zone: Node2D) -> int:
	for sp in get_tree().get_nodes_in_group("supports"):
		if String(sp.get("wall_name")) == String(zone.name) and sp is Node2D:
			return 0 if (sp as Node2D).global_position.x < zone.global_position.x else 1
	return 0

## Ziarno układu zawału z położenia przegrody na osi x — to samo przy zawale i w resztkach po odkopaniu (wariant kupy).
static func _cave_seed(x_m: float) -> int:
	return absi(int(roundf(x_m * 100.0)))

## Materiał części zawału z `rubble_pile_*.glb`: beton — `outer` lico (jasny, zwietrzały; gruz w odcieniu `tint`), `inner` przełom,
## `brick` cegły, `rebar` pręty; kopalnia — `rock` / `rock_in` skała (jak strop kopalni), `wood` deski okładziny, `earth` ziemia.
func _pile_mat(id: String, tint: int, wall: bool) -> Material:
	match id:
		"outer":
			return _rubble_slab_mat(false) if wall else _tinted(_rubble_slab_mat(false), tint)
		"brick":
			return _tinted(_rubble_brick_mat(), tint)
		"rebar":
			return _rubble_rebar_mat()
		"rock", "rock_in":
			return _tinted(_rubble_rock_mat(id == "rock_in"), 0 if wall else tint)
		"wood":
			return _view._prop_mat("plank", 0.9, Color(0.62, 0.5, 0.36))
		"earth":
			return _rubble_earth_mat()
	return _rubble_slab_mat(true) if wall else _tinted(_rubble_slab_mat(true), tint)

## Skała zawału w kopalni: ta sama tekstura co skała podziemi nad nią (`RockMat3D.rock_material`), triplanarna w układzie siatki, bez warstwy
## brudu; przełom (`rock_in`) szarszy. Do 1.7.948 tekstura gruntu z powierzchni — żółta płyta w szarej sztolni.
func _rubble_rock_mat(inner: bool) -> StandardMaterial3D:
	var key := "rock_inner" if inner else "rock_outer"
	if not _tint_cache.has(key):
		var m := (Level3D.make_pbr("dig_rock", 0.6, Color(0.27, 0.27, 0.28), 0.95, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
		m.uv1_world_triplanar = false
		m.albedo_color = Color(0.74, 0.70, 0.66) if inner else Color(0.94, 0.87, 0.80)      # ton skały z modeli (`Rockskin3D`) obok
		_tint_cache[key] = m
	return _tint_cache[key]

## Miał pod zawałem w kopalni: drobny żwir w tonie skały.
func _rubble_earth_mat() -> StandardMaterial3D:
	if not _tint_cache.has("earth"):
		var m := (Level3D.make_pbr("dig_gravel", 0.7, Color(0.2, 0.19, 0.18), 1.0, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
		m.uv1_world_triplanar = false
		m.albedo_color = Color(0.78, 0.71, 0.63)
		_tint_cache["earth"] = m
	return _tint_cache["earth"]

## Beton zawału (płyta i gruz): zwietrzałe lico (`inner` = false) i świeży przełom; tekstura triplanarna w układzie siatki (jak bryły
## pre-fraktury), bez warstwy zacieków — w świecie to plamy po ~14 m i gruz w jednej wychodził czarny.
func _rubble_slab_mat(inner: bool) -> StandardMaterial3D:
	var key := "slab_inner" if inner else "slab_outer"
	if not _tint_cache.has(key):
		var m := (Level3D.make_pbr("concrete", 0.8, Color(0.3, 0.29, 0.27), 0.95, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
		m.uv1_world_triplanar = false
		m.albedo_color = Color(0.82, 0.77, 0.69) if inner else Color(0.95, 0.92, 0.86)
		if inner:
			m.normal_scale = 0.5
		_tint_cache[key] = m
	return _tint_cache[key]

## Cegły w gruzie zawału (obraz docelowy: czerwone cegły między szarym betonem): ten sam beton zabarwiony na wypaloną glinę.
func _rubble_brick_mat() -> StandardMaterial3D:
	if not _tint_cache.has("brick"):
		var m := _rubble_slab_mat(false).duplicate() as StandardMaterial3D
		m.albedo_color = Color(0.72, 0.4, 0.3)
		_tint_cache["brick"] = m
	return _tint_cache["brick"]

## Części zawału z symulacji (`art/items3d/rubble_pile_<zestaw>_r<rzędy>_<wariant>.glb`, `tools/rubble_pile_gen.py`): A_* przed
## odkopaniem, B_* po; materiały gry. Pusty słownik bez pliku albo z `--nomodels3d`.
func _rubble_pile(set_id: String, rows: int, variant: int) -> Dictionary:
	var key := "%s_%d_%d" % [set_id, rows, variant]
	if _pile_cache.has(key):
		return _pile_cache[key]
	var out := {}
	var path := Level3D.MODEL_DIR + "rubble_pile_%s_r%d_%d.glb" % [set_id, rows, variant]
	if ResourceLoader.exists(path) and not "--nomodels3d" in OS.get_cmdline_user_args():
		var inst := (load(path) as PackedScene).instantiate()
		for n in inst.find_children("*", "MeshInstance3D", true, false):
			var nm := String(n.name)
			var tint := 0
			if nm.contains("Fall"):
				tint = ([0, 1, 3] if set_id == "mine" else [0, 2, 3])[int(nm.right(1)) % 3]   # gruz w trzech odcieniach (beton: czysty, zaciek, brud)
			elif nm.contains("Brick"):
				tint = [0, 2][int(nm.right(1)) % 2]              # cegły czyste i przykurzone (ciemny „brud” robił z nich czarne)
			var msh := ((n as MeshInstance3D).mesh as ArrayMesh).duplicate() as ArrayMesh
			for si in msh.get_surface_count():
				var src := msh.surface_get_material(si)
				msh.surface_set_material(si, _pile_mat(String(src.resource_name) if src != null else "inner", tint, nm.contains("Wall")))
			out[nm] = msh
		inst.free()
	_pile_cache[key] = out
	return out

## Zawał do przejścia wysokości `h`: [rzędy gotowego zawału (najbliższe), skala w pionie, wariant `variant`].
static func _pile_pick(h: float, variant: int) -> Array:
	var rows := h / Level3D.T
	var best: int = RUBBLE_PILE_ROWS[0]
	for r in RUBBLE_PILE_ROWS:
		if absf(float(r) - rows) < absf(float(best) - rows):
			best = r
	return [best, rows / float(best), variant % RUBBLE_PILE_VARIANTS]

## Części `names` zawału jako dzieci `parent`: węzeł „Pile” z początkiem układu zawału w `at` (podłoga na osi przegrody), skala w pionie `sy`.
func _pile_parts(parent: Node3D, parts: Dictionary, names: Array, at: Vector3, sy: float) -> void:
	var root := Node3D.new()
	root.name = "Pile"
	root.position = at
	root.scale = Vector3(1.0, sy, 1.0)
	parent.add_child(root)
	for nm in names:
		if not parts.has(nm):
			continue
		var p := MeshInstance3D.new()
		p.name = String(nm)
		p.mesh = parts[nm]
		p.layers = VIEW.LAYER_WORLD
		if String(nm).contains("Rebar"):
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(p)

## Pęknięcia tylnej ściany nad zawałem (obraz docelowy; zostają też po odkopaniu): dekal rzutowany na ścianę tła (świat
## z = −DEPTH_BACK + 0,3), tylko geometria świata — nie płyta ani postacie przed nią. `floor_w` — podłoga na osi przegrody w świecie.
func _cave_cracks(parent: Node3D, floor_w: Vector3, h: float) -> void:
	if _cave_crack_tex == null:
		var path := Decal3D.DECAL_DIR + "d_crack_cave.png"
		if not ResourceLoader.exists(path):
			return
		_cave_crack_tex = load(path) as Texture2D
	var dcl := Decal.new()
	dcl.name = "CaveCracks"
	dcl.texture_albedo = _cave_crack_tex
	dcl.size = Vector3(CAVE_CRACKS_M, 0.8, maxf(CAVE_CRACKS_M, h * 1.05))     # x szerokość, y głębokość rzutu, z wysokość (po obrocie)
	dcl.cull_mask = VIEW.LAYER_WORLD
	dcl.upper_fade = Decal3D.DECAL_FADE
	dcl.lower_fade = Decal3D.DECAL_FADE
	dcl.rotation.x = PI * 0.5                                  # rzut wzdłuż −Y dekala → w −Z świata (na ścianę tła)
	parent.add_child(dcl)
	dcl.global_position = floor_w + Vector3(0.0, h * 0.55, -Level3D.DEPTH_BACK + 0.3)

## Zawał (D3, BARRIER_FIX_PLAN.md B0): po złamaniu stempla urwał się fragment stropu nad przejściem — górną krawędzią wisi przy
## stropie nad tylną ścianą, dolną opiera się o podłogę i zamyka przejście od podłogi do stropu; u jego stóp to, co odpadło przy
## urwaniu, ułożone symulacją fizyki (każdy kawałek na czymś leży); na tylnej ścianie pęknięcia. Zestaw wg stropu (`set_id`,
## `_cave_set`): budynek — płyta betonu na prętach i cegły; kopalnia — skalny blok, połamane deski okładziny i ziemia. Płyta to
## siatka `mi` (maska uszkodzeń na niej), reszta to dzieci `mi` — odkopanie zabiera je razem, resztki — `_spawn_cave_remains`.
## Bez pliku zawału zostaje bryła.
func _rubble_heap(mi: MeshInstance3D, h: float, front: float, seed: int, set_id: String, variant: int) -> void:
	mi.set_meta("cave_set", set_id)
	mi.set_meta("cave_variant", variant)
	if Heap3D.on(set_id, h):                                    # sztolnia: zator z modelu skały (`heap3d.gd`)
		mi.mesh = Heap3D.mesh("heap")
		mi.material_override = Heap3D.material("heap")
		mi.scale.x = -1.0 if variant == 1 else 1.0
		_heap_wood(mi, "heap", -Heap3D.ORG)
		light_stop(mi, h)
		_cave_cracks(mi, mi.global_position - Vector3(0.0, h * 0.5, mi.global_position.z), h)
		return
	var pick := _pile_pick(h, variant)
	var parts := _rubble_pile(set_id, int(pick[0]), int(pick[2]))
	var wall_z := front - RUBBLE_CORE_BACK                      # początek układu zawału w układzie przegrody
	if parts.has("A_Wall"):
		var key := "%s_%d_%d:%.3f:%.3f" % [set_id, pick[0], pick[2], h, wall_z]
		if not _pile_wall_cache.has(key):
			var src := parts["A_Wall"] as ArrayMesh
			var dst := ArrayMesh.new()
			var xf := Transform3D(Basis.from_scale(Vector3(1.0, float(pick[1]), 1.0)), Vector3(0.0, -h * 0.5, wall_z))
			for si in src.get_surface_count():
				var st := SurfaceTool.new()
				st.append_from(src, si, xf)
				st.commit(dst)
				dst.surface_set_material(dst.get_surface_count() - 1, src.surface_get_material(si))
			_pile_wall_cache[key] = dst
		mi.mesh = _pile_wall_cache[key]
		mi.material_override = null
	_pile_parts(mi, parts, ["A_Rebar", "A_Wood", "A_Earth", "A_Fall0", "A_Fall1", "A_Fall2", "A_Brick0", "A_Brick1"],
		Vector3(0.0, -h * 0.5, wall_z), float(pick[1]))
	light_stop(mi, h)
	_cave_cracks(mi, mi.global_position - Vector3(0.0, h * 0.5, mi.global_position.z), h)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 3
	_rubble_gravel(mi, rng, RUBBLE_GRAVEL, Level3D.T * 0.9, -h * 0.5, wall_z - 0.3, front + 0.05)

## Połamane drewno obudowy w zawale z modelu (`Heap3D.WOOD`); `at` — podłoga na osi przegrody w układzie `parent`.
func _heap_wood(parent: Node3D, set_name: String, at: Vector3) -> void:
	_view._prop_part(parent, Heap3D.wood(set_name), at, _view._timber_mat(SUPPORT_TINT)).name = "HeapWood"

## Czy mapa ma strefę zawału „^” (`level.gd`): jej modele zostają wtedy w pamięci od wczytania mapy.
func _has_rubble_zone() -> bool:
	var defs: Variant = _view._level.get("_wall_defs") if _view._level != null else null
	return defs is Array and (defs as Array).any(func(wd: Dictionary) -> bool: return String(wd["material"]) == "rubble")

## Zasypane przejście nie przepuszcza światła: niewidoczna przegroda w poprzek korytarza rzuca cień na całą głębokość przekroju. Sama płyta
## opiera się ukosem o strop, więc latarka i lampy świeciły pod nią i przed nią na drugą stronę zawału. Cienka i na osi kafla: gruz po
## stronie światła zostaje oświetlony.
static func light_stop(mi: MeshInstance3D, h: float) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, h, Level3D.DEPTH_BACK + Level3D.DEPTH_FRONT)
	var b := MeshInstance3D.new()
	b.name = "LightStop"
	b.mesh = bm
	b.layers = VIEW.LAYER_WORLD
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	b.position.z = (Level3D.DEPTH_FRONT - Level3D.DEPTH_BACK) * 0.5 - mi.position.z
	mi.add_child(b)

## Po odkopaniu zawału: płyty nie ma — jej płaty leżą płasko za płaszczyzną postaci razem z resztą gruzu (druga symulacja
## w `rubble_pile_*.glb`, części B_*), ze stropu zwisają kikuty prętów (budynek) albo deski okładziny (kopalnia), pęknięcia na tylnej
## ścianie zostają. Węzeł „RubbleRemains” w `_geo` na osi przegrody (`at` = podłoga): odbudowa po wipe'ie go usuwa.
func _spawn_cave_remains(at: Vector3, h: float, seed: int, set_id: String, variant: int) -> void:
	var root := Node3D.new()
	root.name = "RubbleRemains"
	root.position = at
	_view._geo.add_child(root)
	if Heap3D.on(set_id, h):
		root.scale.x = -1.0 if variant == 1 else 1.0
		_view._prop_part(root, Heap3D.mesh("heapdug"), Vector3.ZERO, Heap3D.material("heapdug"))
		_heap_wood(root, "heapdug", Vector3.ZERO)
		_cave_cracks(root, root.global_position, h)
		return
	var pick := _pile_pick(h, variant)
	var front := 0.5                                            # płaszczyzna przegrody w świecie
	_pile_parts(root, _rubble_pile(set_id, int(pick[0]), int(pick[2])),
		["B_Rebar", "B_Wood", "B_Earth", "B_Fall0", "B_Fall1", "B_Fall2", "B_Brick0", "B_Brick1"],
		Vector3(0.0, 0.0, front - RUBBLE_CORE_BACK), float(pick[1]))
	_cave_cracks(root, root.global_position, h)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed + 17
	_rubble_gravel(root, rng, RUBBLE_GRAVEL, Level3D.T * 1.2, 0.0, front - RUBBLE_CORE_BACK - 0.6, 0.2)

const SUPPORT_Z := -0.55                   ## m: oś stempla — za postaciami, przed tylną ścianą tunelu
const SUPPORT_TINT := Color(0.40, 0.355, 0.31)       ## stare drewno kopalniane: szare i zakurzone
const SUPPORT_W := 0.2                     ## m: przekrój belki

## Stempel (D3): pionowa belka do stropu z podciągiem na górze — podciąg sięga nad strefę zawału (`reach` m w stronę przeciwną do `away`),
## bo to ten fragment stropu stempel trzyma. Dzieci: „Beam” (cały, z podciągiem), „Stub” (kikut przy podłodze), „Fallen” (górna część
## leżąca na podłodze po stronie `away`: −1 w lewo, 1 w prawo, z dala od gruzu) i „CapFallen” (podciąg spadł z płytą: jeden koniec
## na podłodze przy stemplu, drugi na gruzie) — złamany pokazuje trzy ostatnie (przełącza `_sync_drawn` wg `intact`).
func _support_model(h: float, away: float, reach := 0.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Support3D"
	var wood := _view._timber_mat(SUPPORT_TINT)
	var beam := Node3D.new()
	beam.name = "Beam"
	root.add_child(beam)
	var post := MeshInstance3D.new()
	post.mesh = Timber3D.timber_box(Vector3(SUPPORT_W, h, SUPPORT_W))
	post.material_override = wood
	post.position = Vector3(0.0, h * 0.5, 0.0)
	post.layers = VIEW.LAYER_WORLD
	beam.add_child(post)
	var cap := MeshInstance3D.new()
	var cap_len := maxf(1.1, reach + 1.0)                          # od 0,5 m za stemplem do 0,5 m za osią strefy zawału
	var cm := Timber3D.timber_box(Vector3(cap_len, 0.14, 0.32))
	cap.mesh = cm
	cap.material_override = wood
	cap.position = Vector3(-away * (cap_len * 0.5 - 0.5) if reach > 0.0 else 0.0, h - 0.07, 0.0)
	cap.layers = VIEW.LAYER_WORLD
	beam.add_child(cap)
	var capf := MeshInstance3D.new()
	capf.name = "CapFallen"
	capf.mesh = cm
	capf.material_override = wood
	capf.layers = VIEW.LAYER_WORLD
	capf.visible = false
	var lift := 0.55 if reach > 0.0 else 0.0                       # koniec nad strefą leży na gruzie
	capf.position = Vector3(cap.position.x, 0.07 + lift * 0.5, 0.15)
	capf.rotation = Vector3(0.0, 0.08 * away, -away * asin(clampf(lift / cap_len, 0.0, 0.9)))
	root.add_child(capf)
	var stub := MeshInstance3D.new()
	var sh := minf(h * 0.3, 0.6)                                   # kikut do kolan, nie do pasa — inaczej wygląda jak cały stempel
	stub.mesh = Timber3D.timber_broken(Vector3(SUPPORT_W, sh, SUPPORT_W), 5)
	stub.material_override = wood
	stub.name = "Stub"
	stub.position = Vector3(0.0, sh * 0.5, 0.0)
	stub.rotation = Vector3(0.0, 0.0, -0.12 * away)
	stub.layers = VIEW.LAYER_WORLD
	stub.visible = false
	root.add_child(stub)
	var fallen := MeshInstance3D.new()
	fallen.mesh = Timber3D.timber_broken(Vector3(SUPPORT_W, h - sh, SUPPORT_W), 6)
	fallen.material_override = wood
	fallen.name = "Fallen"
	fallen.position = Vector3(away * (h - sh) * 0.45, SUPPORT_W * 0.5 + 0.02, 0.2)    # leży po stronie przejścia (`away`), nie w gruzie
	fallen.rotation = Vector3(0.0, 0.25 * away, PI * 0.5 + 0.05 * away)
	fallen.layers = VIEW.LAYER_WORLD
	fallen.visible = false
	root.add_child(fallen)
	return root

## Przegrody w poprzek korytarza (BARRIER_FIX_PLAN.md B2): deski `%` / `:` i kratka `+` zamykają drogę, więc stoją w płaszczyźnie poprzecznej
## do niej (y–z) na środku kafla, na całą głębokość od ściany tła (−DEPTH_BACK) do przodu brył (DEPTH_FRONT) i od podłogi do stropu; bryła
## pod spodem jest przezroczysta. Kamera widzi przód konstrukcji i, z perspektywy, lico od strony gracza. Stany liczy każdy peer z HP
## i plam, które przychodzą z serwera; zerwane deski, odgięte skrzydło i wypadające śruby są tylko w widoku (bez fizyki symulacji).
const BAR_POST := 0.12                      ## m: przekrój słupka barykady
const BAR_BOARD_T := 0.04                   ## m: grubość deski
const BAR_POST_MID := 0.36                  ## środkowy słupek: ułamek głębokości od ściany tła (świat z ≈ −1,1 — za drogą postaci)
const GRATE_CELL := 0.1                     ## m: oczko kratki
const GRATE_FW := 0.06                      ## m: kątownik ramy kratki
const GRATE_SWING := 0.55                   ## rad: skrzydło wyrwane z przodu, odgięte na zawiasach ku stronie ciosów
const GRATE_DROOP := 0.07                   ## rad: opadnięcie przedniego brzegu wyrwanego skrzydła
const GRATE_DENT := 0.15                    ## m: wgięcie płaskowników w miejscu ciosu (od stanu „wgięta”)
const GRATE_SPRUNG := 0.08                  ## rad: skrzydło wgięte — przedni brzeg po wypadnięciu rygla lekko odstaje od ramy

var _orbit_arg := Vector2(NAN, NAN)
## Dev `--shotorbit=YAW,PITCH` (stopnie): kamera świata z ukosa na środek kadru — zrzuty konstrukcji w głąb sceny (`_sync_camera`).
func _shot_orbit() -> Vector2:
	if is_nan(_orbit_arg.x):
		_orbit_arg = Vector2.INF
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--shotorbit="):
				var p := a.substr("--shotorbit=".length()).split(",")
				_orbit_arg = Vector2(float(p[0]), float(p[1]) if p.size() > 1 else 15.0)
	return _orbit_arg

## Połowa głębokości korytarza: przegroda sięga od −tyle do +tyle w układzie swojej bryły.
static func _bar_half() -> float:
	return (Level3D.DEPTH_BACK + Level3D.DEPTH_FRONT) * 0.5

## Strona (−1 / +1 w x), z której idą ciosy albo przybito deski: najbliższy gracz w widoku; bez graczy — z nazwy przegrody.
func _bar_side(n: Node2D) -> float:
	var best := INF
	var s := 0.0
	if _view._players != null:
		for p in _view._players.get_children():
			if p is Node2D and (p as Node2D).visible:
				var dx := (p as Node2D).global_position.x - n.global_position.x
				if absf(dx) < best and absf(dx) > 0.5:
					best = absf(dx)
					s = signf(dx)
	if s != 0.0 and best < 400.0:
		return s
	return -1.0 if absi(String(n.name).hash()) % 2 == 0 else 1.0

var _nail_m: StandardMaterial3D = null
func _nail_mat() -> StandardMaterial3D:
	if _nail_m == null:
		_nail_m = StandardMaterial3D.new()
		_nail_m.albedo_color = Color(0.2, 0.18, 0.16)
		_nail_m.metallic = 0.8
		_nail_m.roughness = 0.55
	return _nail_m

## Deska wzdłuż korytarza (oś z): siatka długością w x, obrócona o 90° wokół y — słoje idą wzdłuż deski, lico deski patrzy w ±x.
## Każda deska z innego kawałka tekstury (`Timber3D.timber_piece`); do 1.7.930 były to klepki podłogi `plank` na pudle.
func _bar_board(parent: Node3D, nm: String, len: float, bh: float, at: Vector3, tilt: float, mat: Material) -> MeshInstance3D:
	var bi := _view._prop_part(parent, Timber3D.timber_piece(Vector3(len, bh, BAR_BOARD_T), (String(parent.name) + nm).hash()), at, mat)
	bi.set_meta("len", len)
	bi.name = nm
	bi.basis = Basis(Vector3.RIGHT, tilt) * Basis(Vector3.UP, PI * 0.5)
	bi.set_meta("rest", bi.transform)
	return bi

## Gwoździe deski w miejscach słupków (`post_z` w układzie przegrody), po dwa łebki na słupek, na licu od strony `side`.
## Meta „post” — numer słupka (0 przedni): zerwana deska zostaje na gwoździach przedniego.
func _bar_nails(bi: MeshInstance3D, bh: float, post_z: Array, side: float, rng: RandomNumberGenerator) -> void:
	var nm := CylinderMesh.new()
	nm.top_radius = 0.012
	nm.bottom_radius = 0.012
	nm.height = 0.006
	nm.radial_segments = 8
	nm.rings = 1
	for i in post_z.size():
		for j in 2:
			var lx := -(float(post_z[i]) - bi.position.z)              # z przegrody → x deski (obrót o +90° wokół y: x → −z)
			var nl := _view._prop_part(bi, nm, Vector3(lx + rng.randf_range(-0.02, 0.02), (float(j) - 0.5) * bh * 0.45, side * (BAR_BOARD_T * 0.5 + 0.002)), _nail_mat())
			nl.name = "Nail%d_%d" % [i, j]
			nl.rotation.x = PI * 0.5
			nl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nl.set_meta("post", i)

## Barykada: trzy słupki zaklinowane między podłogą a stropem (przód, środek za drogą postaci, przy ścianie tła), deski wzdłuż korytarza
## przybite do nich od strony `side` (lico; w otworze `:` od strony gracza, który przybija), gwoździe na każdym słupku, w zabitej barykadzie
## `%` dwa zastrzały „Z” na licu. Każda deska trochę inna (wysokość, odcień, skos, długość) — ciąg z nazwy, u wszystkich ten sam.
## Deski dostają nakładkę uszkodzeń na lico (`_overlay_parts`: maska 2D na pasie wokół drogi postaci — dziury na wylot z D2).
func _barricade(mi: MeshInstance3D, h: float, n: Node2D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(String(n.name).hash())
	var side := _bar_side(n)
	var zf := _bar_half()
	var zb := -zf
	var post_z := [zf - 0.09, zb + (zf - zb) * BAR_POST_MID, zb + 0.08]
	var post_m := Timber3D.timber_material(Color(0.55, 0.46, 0.36), "")
	for i in post_z.size():
		var pm := Timber3D.timber_piece(Vector3(BAR_POST, h, BAR_POST), hash([String(n.name), i]))
		_view._prop_part(mi, pm, Vector3(0.0, 0.0, float(post_z[i])), post_m).name = "Stud%d" % i
	var x := side * (BAR_POST * 0.5 + BAR_BOARD_T * 0.5)
	var y := -h * 0.5 + rng.randf_range(0.03, 0.08)
	var k := 0
	while y < h * 0.5 - 0.12:
		var bh := minf(rng.randf_range(0.17, 0.26), h * 0.5 - y)
		var len := zf * 2.0 - rng.randf_range(0.0, 0.18)
		var bi := _bar_board(mi, "Board%d" % k, len, bh, Vector3(x, y + bh * 0.5, rng.randf_range(-0.06, 0.06)), rng.randf_range(-0.03, 0.03),
			_view._timber_mat(Color(0.62, 0.52, 0.4).lerp(Color(0.85, 0.72, 0.55), rng.randf())))
		bi.set_meta("dmg_part", true)
		_bar_nails(bi, bh, post_z, side, rng)
		y += bh + rng.randf_range(0.025, 0.07)
		k += 1
	if String(n.name).begins_with("Planks"):                     # zastrzały w każdym przęśle: od dołu przy przodzie ku górze w głąb
		for b in 2:
			var z0 := float(post_z[b])
			var z1 := float(post_z[b + 1])
			var dy := h - 0.3
			var br := _bar_board(mi, "Brace%d" % b, sqrt((z1 - z0) * (z1 - z0) + dy * dy), 0.15,
				Vector3(side * (BAR_POST * 0.5 + BAR_BOARD_T + 0.02), 0.0, (z0 + z1) * 0.5), 0.0, _view._timber_mat(Color(0.5, 0.42, 0.32)))
			br.basis = Basis(Vector3.RIGHT, atan2(dy, z0 - z1)) * Basis(Vector3.UP, PI * 0.5)
			br.set_meta("rest", br.transform)
	mi.set_meta("post_z", post_z)
	mi.set_meta("bar_side", side)

## Zerwana deska: połowa desek (z nazwy, u wszystkich ta sama) zostaje na gwoździach przedniego słupka i wisi tylnym końcem w dół (nie schodzi
## pod podłogę — kąt z wysokości gwoździa), reszta odpada. Zwraca, czy deska wisi.
func _tear_board(bi: MeshInstance3D, h: float, front_z: float) -> bool:
	var hs := absi((String(bi.get_parent().name) + String(bi.name)).hash())
	if hs % 5 >= 3:
		return false
	var rest: Transform3D = bi.get_meta("rest")
	var len := float(bi.get_meta("len"))
	var p := Vector3(rest.origin.x, rest.origin.y, front_z)
	var a := minf(1.3, asin(clampf((p.y + h * 0.5 - 0.05) / maxf(len - 0.1, 0.1), 0.0, 1.0)))
	var r := Basis(Vector3.RIGHT, -a) * Basis(Vector3.FORWARD, float(hs % 7 - 3) * 0.02)
	bi.transform = Transform3D(r * rest.basis, p + r * (rest.origin - p))
	bi.set_meta("hang", true)
	for c in bi.get_children():
		if c.has_meta("post"):
			(c as Node3D).visible = int(c.get_meta("post")) == 0          # gwoździe środkowego i tylnego słupka wyrwane razem z deską
	return true

func _untear_board(bi: MeshInstance3D) -> void:
	if bi.has_meta("hang"):
		bi.transform = bi.get_meta("rest")
		bi.remove_meta("hang")
		for c in bi.get_children():
			(c as Node3D).visible = true

## Barykada (DESTRUCTION_PLAN.md D2b, B2; SHOOT_DESTRUCTION_PLAN.md S2): deska stoi, póki stoi pas przegrody na jej wysokości
## (`breakable.band_mask`, pas = kafel od góry) — obraz = symulacja: tam, gdzie deski brak, w 2D jest szczelina dla wzroku, kul i dźwięku.
## Odłupana deska sypie drzazgą i w połowie przypadków wisi na przednim słupku; zastrzały odpadają przy pierwszym utraconym pasie.
## Przybita na nowo (punkt kontrolny, wipe, barykadowanie) wraca na miejsce.
func _sync_barricade(n: Node2D, mi: MeshInstance3D, h: float) -> void:
	var rows := maxi(int(n.get("rows")), 1)
	var want := int(n.call("band_mask")) if bool(n.call("uses_bands")) else (1 << rows) - 1
	var had := int(mi.get_meta("bands", -1))
	if want == had:
		return
	mi.set_meta("bands", want)
	var full := (1 << rows) - 1
	var front_z := float((mi.get_meta("post_z") as Array)[0])
	for c in mi.get_children():
		var nm := String(c.name)
		if nm.begins_with("Brace"):
			var up := want == full
			if (c as Node3D).visible and not up and had >= 0:
				_board_splinter(n, c as Node3D, h)
			(c as Node3D).visible = up
		elif nm.begins_with("Board"):
			var bi := c as MeshInstance3D
			var rest: Transform3D = bi.get_meta("rest") if bi.has_meta("rest") else bi.transform
			var band := clampi(int((h * 0.5 - rest.origin.y) / h * float(rows)), 0, rows - 1)
			if want & (1 << band):
				_untear_board(bi)
				bi.visible = true
			elif bi.visible and not bi.has_meta("hang"):
				if had >= 0 and had & (1 << band):
					_board_splinter(n, bi, h)
					bi.visible = _tear_board(bi, h, front_z)
				else:
					bi.visible = false

## Drzazga 2D (z modelem pre-fraktury desek) z miejsca odłupanej deski — na drodze postaci, na wysokości deski.
func _board_splinter(n: Node2D, part: Node3D, h: float) -> void:
	var at := Vector2(n.global_position.x, n.global_position.y - (h * 0.5 + part.position.y) / Level3D.PX)
	var b := Vfx.debris(_view._level, at, Vector2(randf_range(-40.0, 40.0), randf_range(-60.0, -10.0)), Vector2(6, 4), Color(0.42, 0.3, 0.18), 0.1, 3.0)
	if b != null:
		mirror_chunk(b, "planks", 6.0, randi())

## Rozbita barykada: słupki i wiszące deski zostają (węzeł „RubbleBoards” w `_geo`, sprzątany przy odbudowie przegrody jak gruz).
func _spawn_board_remains(mi: MeshInstance3D, h: float) -> void:
	var root := Node3D.new()
	root.name = "RubbleBoards"
	root.position = mi.position - Vector3(0.0, h * 0.5, 0.0)
	_view._geo.add_child(root)
	var front_z := float((mi.get_meta("post_z", [0.0]) as Array)[0])
	for c in mi.get_children():
		var bi := c as MeshInstance3D
		if bi == null or not bi.visible:
			continue
		if String(c.name).begins_with("Stud"):
			bi.reparent(root, true)
		elif String(c.name).begins_with("Board") and (bi.has_meta("hang") or _tear_board(bi, h, front_z)):
			bi.material_overlay = null
			bi.reparent(root, true)

## Materiały kratki: zardzewiała stal skrzydła (metal + brud „rust”, w układzie części — skrzydło się rusza), ciemniejsze kątowniki, śruby.
func _grate_mats() -> Array:
	var steel := Level3D.make_pbr("metal", 1.6, Color(0.36, 0.3, 0.26), 0.6, 1.0, 0.7, false, "rust").duplicate() as StandardMaterial3D
	steel.uv1_world_triplanar = false
	steel.albedo_color = Color(0.72, 0.5, 0.36)
	var frame := steel.duplicate() as StandardMaterial3D
	frame.albedo_color = Color(0.42, 0.34, 0.3)
	var bolt := steel.duplicate() as StandardMaterial3D
	bolt.albedo_color = Color(0.55, 0.5, 0.46)
	return [steel, frame, bolt]

func _grate_box(parent: Node3D, nm: String, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	var bi := _view._prop_part(parent, b, at, mat)
	bi.name = nm
	return bi

func _grate_bolt_mesh() -> Mesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.016
	c.bottom_radius = 0.016
	c.height = 0.022
	c.radial_segments = 6                               # łeb sześciokątny
	c.rings = 1
	return c

## Skrzydło kratki `pw` (wzdłuż z) × `ph`: oś zawiasów w początku układu (przy ścianie tła), skrzydło w +z. Obrzeże, płaskowniki na sztorc
## w kratkę (oczko GRATE_CELL), trzy zawiasy, śruby: „BoltF*” przy przednim brzegu (rygle do ramy), „BoltT*” u góry, „BoltS*” u dołu.
func _grate_leaf(pw: float, ph: float, mats: Array) -> Node3D:
	var leaf := Node3D.new()
	leaf.name = "Leaf"
	var steel: Material = mats[0]
	var rim := 0.045
	var c := pw * 0.5
	for spec in [["RimB", Vector3(0.012, ph, rim), Vector3(0.0, 0.0, rim * 0.5)], ["RimF", Vector3(0.012, ph, rim), Vector3(0.0, 0.0, pw - rim * 0.5)],
			["RimT", Vector3(0.012, rim, pw), Vector3(0.0, ph * 0.5 - rim * 0.5, c)], ["RimS", Vector3(0.012, rim, pw), Vector3(0.0, -ph * 0.5 + rim * 0.5, c)]]:
		_grate_box(leaf, String(spec[0]), spec[1], spec[2], steel)
	var iw := pw - rim * 2.0
	var ih := ph - rim * 2.0
	var nv := int(round(iw / GRATE_CELL))
	for i in nv - 1:
		_grate_box(leaf, "BarV%d" % i, Vector3(0.032, ih, 0.007), Vector3(0.0, 0.0, rim + iw * float(i + 1) / float(nv)), steel)
	var nh := int(round(ih / GRATE_CELL))
	for j in nh - 1:
		_grate_box(leaf, "BarH%d" % j, Vector3(0.03, 0.007, iw), Vector3(0.0, -ih * 0.5 + ih * float(j + 1) / float(nh), c), steel)
	var bm := _grate_bolt_mesh()
	for k in 3:
		var yy := (float(k) - 1.0) * ph * 0.4
		var hg := _grate_box(leaf, "Hinge%d" % k, Vector3(0.05, 0.12, 0.05), Vector3(0.0, yy, -0.02), mats[1])
		hg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var bf := _view._prop_part(leaf, bm, Vector3(0.0, yy, pw - rim * 0.5), mats[2])
		bf.name = "BoltF%d" % k
		bf.scale = Vector3(1.0, 1.8, 1.0)                         # śruba przez obrzeże: łeb z obu stron skrzydła
		bf.rotation.z = PI * 0.5
	for k in 2:
		for spec in [["BoltT%d", ph * 0.5 - rim * 0.5], ["BoltS%d", -ph * 0.5 + rim * 0.5]]:
			var b := _view._prop_part(leaf, bm, Vector3(0.0, float(spec[1]), pw * (0.3 + 0.4 * float(k))), mats[2])
			b.name = String(spec[0]) % k
			b.scale = Vector3(1.0, 1.8, 1.0)
			b.rotation.z = PI * 0.5
	return leaf

## Kratka w niskim otworze kanału: rama z kątowników (przód, tył przy ścianie tła, nadproże, próg) na całą głębokość korytarza, a w niej
## skrzydło na zawiasach przy ścianie tła, przykręcone ryglami z przodu. Za kratką ciemny korytarz kanału; bryła przezroczysta, cień w kratkę.
func _grate(mi: MeshInstance3D, h: float) -> void:
	var mats := _grate_mats()
	var zf := _bar_half()
	var zb := -zf
	var frame := Node3D.new()
	frame.name = "Frame"
	mi.add_child(frame)
	var fw := GRATE_FW
	for spec in [["FrameF", Vector3(0.05, h, fw), Vector3(0.0, 0.0, zf - fw * 0.5)], ["FrameB", Vector3(0.05, h, fw), Vector3(0.0, 0.0, zb + fw * 0.5)],
			["FrameT", Vector3(0.05, fw, zf * 2.0), Vector3(0.0, h * 0.5 - fw * 0.5, 0.0)], ["FrameS", Vector3(0.05, 0.035, zf * 2.0), Vector3(0.0, -h * 0.5 + 0.0175, 0.0)]]:
		_grate_box(frame, String(spec[0]), spec[1], spec[2], mats[1])
	var pw := zf * 2.0 - fw * 1.2
	var ph := h - fw * 1.2
	var leaf := _grate_leaf(pw, ph, mats)
	leaf.position = Vector3(0.0, 0.0, zb + fw * 0.6)
	mi.add_child(leaf)
	mi.set_meta("grate_state", 0)
	mi.set_meta("grate_size", Vector2(pw, ph))

## Stan kratki z HP: 0 cała, 1 wgięta (> 55% HP; płaskowniki wgniecione w miejscu ostatniego ciosu, wypada rygiel najbliżej niego),
## 2 przedni brzeg wyrwany — skrzydło odgięte na zawiasach ku stronie ciosów (`_bar_side`) i opadnięte, rygle i górne śruby wypadły.
## Wypadające śruby spadają na podłogę (`_grate_bolt_fall`). Powrót HP (wipe, punkt kontrolny) prostuje skrzydło i wkręca śruby.
func _sync_grate(n: Node2D, mi: MeshInstance3D, h: float) -> void:
	var frac := float(n.get("hp")) / maxf(float(n.call("max_hp")), 0.001)
	var want := 0 if frac > 0.995 else (1 if frac > 0.55 else 2)
	var had := int(mi.get_meta("grate_state", 0))
	if want == had:
		return
	mi.set_meta("grate_state", want)
	var leaf := mi.get_node_or_null("Leaf") as Node3D
	if leaf == null:
		return
	if want > 0 and not mi.has_meta("grate_side"):
		mi.set_meta("grate_side", _bar_side(n))
	var sx := float(mi.get_meta("grate_side", 1.0))
	leaf.basis = Basis(Vector3.UP, sx * GRATE_SWING) * Basis(Vector3.RIGHT, GRATE_DROOP) if want >= 2 else Basis(Vector3.UP, sx * GRATE_SPRUNG * float(want))
	var dent := Vector2(INF, INF)                                   # miejsce ostatniego ciosu w układzie skrzydła: (z, y), z na drodze postaci
	var sp: PackedFloat32Array = n.get("splats")
	if sp.size() >= 4:
		dent = Vector2(-mi.position.z - leaf.position.z + (sp[sp.size() - 4] - 0.5) * Level3D.T, (0.5 - sp[sp.size() - 3]) * h)
	var near_bolt := "BoltF%d" % (0 if dent.y > 0.4 else (2 if dent.y < -0.4 else 1))
	for c in leaf.get_children():
		var part := c as Node3D
		if not part.has_meta("rest"):
			part.set_meta("rest", part.position)
		var rest: Vector3 = part.get_meta("rest")
		var nm := String(c.name)
		var k := 0.0
		if nm.begins_with("BarV") and want >= 1 and dent.x != INF:      # pionowe płaskowniki najbliżej ciosu wgniecione (wybrzuszenie)
			k = clampf(1.0 - absf(rest.z - dent.x) / 0.6, 0.0, 1.0)
		part.position = rest + Vector3(-sx * GRATE_DENT * k * k, 0.0, 0.0)     # od strony ciosów w głąb kanału
		var out := (want >= 2 and (nm.begins_with("BoltF") or nm.begins_with("BoltT"))) or (want >= 1 and nm == near_bolt)
		if out and part.visible and want > had:
			part.visible = false
			_grate_bolt_fall(part.global_position, mi.global_position.y - h * 0.5)
		elif not out:
			part.visible = true

## Śruba wyrwana z kratki: spada na podłogę i leży kilka sekund (sama geometria 3D, bez fizyki symulacji).
func _grate_bolt_fall(at: Vector3, floor_y: float) -> void:
	var b := MeshInstance3D.new()
	b.mesh = _grate_bolt_mesh()
	b.material_override = _grate_mats()[2]
	b.layers = VIEW.LAYER_WORLD
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view._world.add_child(b)
	b.global_position = at
	var land := Vector3(at.x + randf_range(-0.25, 0.25), floor_y + 0.012, at.z + randf_range(-0.2, 0.2))
	var tw := b.create_tween()
	tw.tween_property(b, "global_position", land, sqrt(maxf(at.y - floor_y, 0.05) / 4.9)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(b, "rotation", Vector3(randf_range(1.0, 2.0), randf() * TAU, randf_range(-1.0, 1.0)), 0.4)
	tw.tween_interval(8.0)
	tw.tween_callback(b.queue_free)

## Rozbita kratka: rama zostaje w otworze, skrzydło wyrwane z zawiasów leży płasko na podłodze obok niej, po stronie ciosów.
## Węzeł „RubbleGrate” w `_geo`: odbudowa przegrody (wipe, punkt kontrolny) sprząta go razem z gruzem (`_sync_drawn`).
func _spawn_grate_remains(mi: MeshInstance3D, h: float, n: Node2D) -> void:
	var sx := float(mi.get_meta("grate_side", _bar_side(n) if n != null else 1.0))
	var sz: Vector2 = mi.get_meta("grate_size", Vector2(_bar_half() * 2.0, h))
	var root := Node3D.new()
	root.name = "RubbleGrate"
	root.position = mi.position - Vector3(0.0, h * 0.5, 0.0)
	_view._geo.add_child(root)
	var fr := mi.get_node_or_null("Frame") as Node3D
	if fr != null:
		fr.reparent(root, true)
	var leaf := _grate_leaf(sz.x, sz.y, _grate_mats())
	for c in leaf.get_children():
		if String(c.name).begins_with("BoltF") or String(c.name).begins_with("BoltT"):
			(c as Node3D).visible = false
	root.add_child(leaf)
	# na boku (normalna skrzydła ku górze), wysokość skrzydła wzdłuż x po stronie ciosów, lekko skośnie
	leaf.basis = Basis(Vector3.UP, sx * 0.12) * Basis(Vector3.BACK, -sx * PI * 0.5)
	leaf.position = Vector3(sx * (sz.y * 0.5 + 0.15), 0.03, -_bar_half() + 0.15)

## Nakładka uszkodzeń bryły (`_damage_overlay`) także na jej częściach (deski barykady): ta sama maska, przesunięta o położenie części
## (`offset`), więc plama trafienia leży na desce tam, gdzie padł strzał. Deska w poprzek korytarza (B2) bierze maskę na oba lica: szerokość
## kafla 2D wypada na pasie lica wokół drogi postaci (z = 0), wysokość bez zmian. `keep_own = false` — sama bryła bez nakładki (przezroczysta).
func _overlay_parts(mi: MeshInstance3D, keep_own: bool) -> void:
	var sm := mi.material_overlay as ShaderMaterial
	if sm == null:
		return
	for c in mi.get_children():
		if c is MeshInstance3D and c.has_meta("dmg_part"):
			var part := sm.duplicate() as ShaderMaterial
			part.set_shader_parameter("offset", Vector2(c.position.z + mi.position.z, c.position.y))   # x maski = z deski względem drogi postaci
			part.set_shader_parameter("flip", -1.0)                                                       # oś deski: x → −z przegrody
			part.set_shader_parameter("two_sided", 1.0)
			(c as MeshInstance3D).material_overlay = part
	if not keep_own:
		mi.material_overlay = null

func _spawn_rubble(floor_pos: Vector3, wall_h: float) -> void:
	var rb := _view._item_model("rubble")
	if rb != null:
		rb.name = "Rubble"
		rb.scale = Vector3(VIEW.PX, VIEW.PX, VIEW.PX)
		rb.position = Vector3(floor_pos.x, floor_pos.y - 0.02, -0.95)
		rb.rotation.y = 0.3
		_view._geo.add_child(rb)
	var brick := Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone")
	for spec in [[-0.42, 0.34, 0.36, 0.12], [0.36, 0.26, 0.5, -0.1], [-0.1, 0.16, 0.3, 0.05]]:      # x, wysokość, szerokość, obrót
		var bm := BoxMesh.new()
		bm.size = Vector3(float(spec[2]), float(spec[1]), Level3D.DEPTH_BACK * 0.8)
		var mi := MeshInstance3D.new()
		mi.name = "RubbleStub"
		mi.mesh = bm
		mi.material_override = brick
		mi.layers = VIEW.LAYER_WORLD
		mi.position = Vector3(floor_pos.x + float(spec[0]), floor_pos.y + wall_h - float(spec[1]) * 0.5, -Level3D.DEPTH_BACK * 0.5)
		mi.rotation.z = float(spec[3])
		_view._geo.add_child(mi)

# ---------------------------------------------------------------- bryły pre-fraktury i gruz (DESTRUCTION_PLAN.md D0)

const RUBBLE_CAP := 32                      ## leżących brył jednego kształtu (12 kształtów cegły → do 384 w kilkunastu wywołaniach rysowania)
const CHUNK_SETTLE_S := 4.0                 ## po tylu sekundach odłamek ląduje w gruzie, nawet jeśli jeszcze się kołysze
const CHUNK_REST_V := 4.0                   ## px/s: wolniej = leży

static var _frac_cache := {}                ## zestaw (materiał) → [Mesh] z `tools/fracture_gen.py`, materiały podmienione
var _rubble := {}                           ## "zestaw:kształt" → [MultiMeshInstance3D, następny indeks, PackedVector3Array pozycji]

## Bryły pre-fraktury materiału `mat_id` (`art/items3d/fracture_<mat_id>.glb`) z materiałami gry: zewnątrz tekstura materiału, w przekroju
## świeży przełom. Tekstura triplanarna w przestrzeni bryły (świat „pływałby” po lecącym odłamku). Pusta lista = brak zestawu.
func _fracture_meshes(mat_id: String) -> Array:
	if mat_id == "door_wood":
		mat_id = "planks"                                     # drzwi drewniane (DESTRUCTION_CONTENT_PLAN.md W1): drzazgi jak z barykady
	if _frac_cache.has(mat_id):
		return _frac_cache[mat_id]
	var out: Array = Heap3D.stones() if mat_id == "rubble" else []      # gruz zawału: odłamki skały z modeli
	if not out.is_empty():
		_frac_cache[mat_id] = out
		return out
	var path := Level3D.MODEL_DIR + "fracture_%s.glb" % ("rock" if mat_id == "rubble" else mat_id)      # gruz zawału: głaz pocięty na kamienie (B0)
	if ResourceLoader.exists(path) and not "--nomodels3d" in OS.get_cmdline_user_args():
		var outer: StandardMaterial3D
		var inner: StandardMaterial3D
		if mat_id == "planks":
			outer = _view._prop_mat("plank", 0.9, Color(0.78, 0.66, 0.5))           # te same deski co skrzynia (`_make_crate`)
			inner = outer.duplicate() as StandardMaterial3D
			inner.albedo_color = Color(1.45, 1.25, 0.95)        # świeże drewno w złamaniu: jasne, żółtawe
		elif mat_id == "rubble":
			outer = (Level3D.make_pbr("concrete", 0.9, Color(0.24, 0.23, 0.22), 0.95, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
			outer.uv1_world_triplanar = false
			outer.albedo_color = Color(0.5, 0.47, 0.43)         # skała stropu: szarobrązowa, ciemniejsza od płyt
			inner = outer.duplicate() as StandardMaterial3D
			inner.albedo_color = Color(0.58, 0.55, 0.5)         # przełom: jaśniejszy, bez brudu
		else:
			outer = (Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "")).duplicate() as StandardMaterial3D
			outer.uv1_world_triplanar = false
			outer.uv1_scale = Vector3.ONE * Level3D.BRICK_PER_M
			inner = outer.duplicate() as StandardMaterial3D
			inner.albedo_color = Color(1.35, 1.05, 0.9)          # świeży przełom: jaśniejszy i cieplejszy niż ściana z brudem
		inner.normal_scale = 0.5
		var inst := (load(path) as PackedScene).instantiate()
		if Level3D.on_load.is_valid():
			Level3D.on_load.call(path.get_file().get_basename(), inst)
		for n in inst.find_children("chunk_*", "MeshInstance3D", true, false):
			var msh := ((n as MeshInstance3D).mesh as ArrayMesh).duplicate() as ArrayMesh
			for si in msh.get_surface_count():
				var src := msh.surface_get_material(si)
				msh.surface_set_material(si, inner if src != null and String(src.resource_name) == "inner" else outer)
			out.append(msh)
		inst.free()
	_frac_cache[mat_id] = out
	return out

## Wołane z `breakable.crumble`: odłamek ciała `body` jako bryła pre-fraktury (`shape` wybiera kształt z zestawu) o najdłuższym
## wymiarze `sz` px świata; zastępuje ogólną bryłkę z `mirror_debris`. Po wylądowaniu przechodzi do gruzu (`_settle_chunk`).
func mirror_chunk(body: RigidBody2D, mat_id: String, sz: float, shape: int) -> void:
	var meshes := _fracture_meshes(mat_id)
	if meshes.is_empty():
		return                                                # brak zestawu: zostaje bryłka
	var k := shape % meshes.size()
	var msh: Mesh = meshes[k]
	var mi := MeshInstance3D.new()
	mi.mesh = msh
	var sc := sz * VIEW.PX / maxf(msh.get_aabb().get_longest_axis_size(), 0.001)
	mi.scale = Vector3(sc, sc, sc)
	mi.layers = VIEW.LAYER_WORLD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view._world.add_child(mi)
	body.modulate = Color(1, 1, 1, 0)
	var id := body.get_instance_id()
	if _view._casings.has(id) and is_instance_valid(_view._casings[id][1]):
		(_view._casings[id][1] as Node).queue_free()
	_view._casings[id] = [body, mi, randf_range(-0.6, 0.6), float(shape % 7) * 0.9, "%s:%d" % [mat_id, k], Time.get_ticks_msec()]

## Odłamek z pre-fraktury leży (albo leci już `CHUNK_SETTLE_S`): jego bryła przechodzi do `MultiMesh` gruzu (jedno wywołanie rysowania
## na kształt, do `RUBBLE_CAP` — najstarsze znikają), a ciało 2D i model znikają. Gruz żyje z geometrią mapy.
func _settle_chunk(cs: Array) -> void:
	var key := String(cs[4])
	var meshes := _fracture_meshes(key.get_slice(":", 0))
	var r: Array = _rubble.get(key, [])
	if r.is_empty() or not is_instance_valid(r[0]):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[int(key.get_slice(":", 1))]
		mm.instance_count = RUBBLE_CAP
		mm.visible_instance_count = 0
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "RubbleChunks"
		mmi.multimesh = mm
		mmi.layers = VIEW.LAYER_WORLD
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_view._geo.add_child(mmi)
		r = [mmi, 0, PackedVector3Array()]
		r[2].resize(RUBBLE_CAP)
		_rubble[key] = r
	var xf := (cs[1] as Node3D).global_transform
	var mmr := (r[0] as MultiMeshInstance3D).multimesh
	var i := int(r[1]) % RUBBLE_CAP
	mmr.set_instance_transform(i, xf)
	(r[2] as PackedVector3Array)[i] = xf.origin
	r[1] = int(r[1]) + 1
	mmr.visible_instance_count = mini(int(r[1]), RUBBLE_CAP)
	(cs[1] as Node).queue_free()
	(cs[0] as Node).queue_free()

var _destr_warm: Node3D = null              ## rozgrzewka rozbicia przed kamerą świata (`_warm_destruction`); null po zejściu planszy
var _destr_warm_frames := 0
var _destr_warm_key := ""

## Pierwsze rozbicie bez przycięcia (--hitchtest --hitchwall: było ok. 100–150 ms): model gruzu wczytany, a bryła pre-fraktury (sama
## i w `MultiMesh`) i gruz narysowane raz tuż przed kamerą świata, w rozmiarze kilku milimetrów — potoki GPU ich materiałów kompilują
## się pod planszą wczytywania. Raz na mapę i materiał; znika z planszą (bez planszy — po kilku klatkach).
func _warm_destruction(mat_id: String) -> void:
	var key := "%s|%s" % [_view._geo_key, mat_id]
	if _destr_warm_key.contains(key):
		return
	_destr_warm_key += key + ";"
	_destr_warm_root()
	var tiny := Basis.from_scale(Vector3.ONE * 0.004)
	if mat_id == "hitfx":
		# D4: bryłki i drzazgi trafień (cieniowany materiał z kolorem wierzchołków), cieniowany obłoczek pyłu i tekstury śladów po kulach
		# (liczone w GDScript, ok. 2–4 ms każda; w atlasie dekali) — inaczej pierwszy strzał w daną powierzchnię przycina
		for kind in ["chip", "splinter", "shaded", "gore"]:               # ten sam rodzaj węzła co obłoczek (instancje z kolorem), nie zwykła siatka
			await LoadSlice.breath()
			var wp := CPUParticles3D.new()
			wp.mesh = _view._burst_mesh(kind, {"shaded": true})
			wp.amount = 1
			wp.lifetime = 0.5
			wp.initial_velocity_min = 0.0
			wp.initial_velocity_max = 0.0
			wp.gravity = Vector3.ZERO
			wp.scale_amount_min = 0.05
			wp.scale_amount_max = 0.05
			wp.particle_flag_disable_z = kind != "shaded"
			wp.particle_flag_align_y = kind == "gore"
			wp.color_ramp = _view._fade_gradient() if kind == "shaded" else null
			wp.scale_amount_curve = _view._chip_scale_curve() if kind != "shaded" else null
			wp.layers = VIEW.LAYER_ACTORS
			wp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_destr_warm_root().add_child(wp)
		for kind: String in MothFx.KINDS:                                 # łuski i strzępy zabitej Ćmy: w warstwie świata
			var mp := CPUParticles3D.new()
			mp.mesh = _view._burst_mesh(kind, {})
			mp.amount = 1
			mp.lifetime = 0.5
			mp.initial_velocity_min = 0.0
			mp.initial_velocity_max = 0.0
			mp.gravity = Vector3.ZERO
			mp.scale_amount_min = 0.002
			mp.scale_amount_max = 0.002
			mp.anim_offset_max = 1.0
			mp.layers = VIEW.LAYER_WORLD
			mp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_destr_warm_root().add_child(mp)
		for srf in ["concrete", "dirt", "wood", "metal"]:
			await LoadSlice.breath()
			var dcl := Decal.new()
			dcl.texture_albedo = View3DMarks._hole_tex_for(srf)
			dcl.size = Vector3(0.002, 0.002, 0.002)
			_destr_warm_root().add_child(dcl)
		for nm in ImpactMarks.all_names():                    # tekstury śladów z generatora (E1–E2) trafiają do atlasu dekali pod planszą
			await LoadSlice.breath()
			var tx: Dictionary = ImpactMarks.textures(nm)
			if tx.is_empty():
				continue
			var wd := Decal.new()
			wd.texture_albedo = tx["albedo"]
			wd.texture_normal = tx.get("normal")
			wd.texture_orm = tx.get("orm")
			wd.texture_emission = tx.get("emission")
			wd.size = Vector3(0.002, 0.002, 0.002)
			_destr_warm_root().add_child(wd)
		var wet := StalkerWet.water(1)                        # krople i ślina Stalkera (STALKER_PLAN.md ST5.3)
		wet.multimesh.set_instance_transform(0, Transform3D(tiny, Vector3.ZERO))
		wet.multimesh.set_instance_color(0, StalkerWet.WATER)
		wet.multimesh.visible_instance_count = 1
		wet.layers = VIEW.LAYER_WORLD
		_destr_warm_root().add_child(wet)
		# fala krzyku i alarmu, sonar, bańka Podsłuchacza, prześwietlenie skanera: pierwszy krzyk wroga w grze kosztował 20–30 ms klatki
		var xray := _view._cab_box(_destr_warm, Vector3.ONE, Vector3.ZERO, Pulse3D.make_xray(VIEW.SCAN_CALM))
		for pm: MeshInstance3D in [Pulse3D.make_wave(true, VIEW.LAYER_WORLD), Pulse3D.make_wave(false, VIEW.LAYER_WORLD), Pulse3D.make_shield(VIEW.LAYER_WORLD), xray]:
			if pm != xray:
				_destr_warm.add_child(pm)
			pm.transform.basis = tiny
			pm.visible = true
		return
	if mat_id == "rubble" and Heap3D.on("mine", Heap3D.ROWS * Level3D.T):      # zawał z modelu: siatki i tekstury w pamięci karty przed pierwszym zawałem
		for hm: Array in Heap3D.warm():
			_view._prop_part(_destr_warm, hm[0], Vector3(0.0, 0.01, 0.0), hm[1]).transform.basis = tiny
	var meshes := _fracture_meshes(mat_id)
	if not meshes.is_empty():
		var mi := MeshInstance3D.new()
		mi.mesh = meshes[0]
		mi.transform = Transform3D(tiny, Vector3(-0.01, 0.0, 0.0))
		mi.layers = VIEW.LAYER_WORLD
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_destr_warm.add_child(mi)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[0]
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D(tiny, Vector3(0.01, 0.0, 0.0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.layers = VIEW.LAYER_WORLD
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_destr_warm.add_child(mmi)
	if mat_id == "wreck":
		var bx := MeshInstance3D.new()
		bx.mesh = BoxMesh.new()
		bx.material_overlay = VIEW._wreck_mat()
		bx.transform = Transform3D(tiny, Vector3(0.0, 0.01, 0.0))
		bx.layers = VIEW.LAYER_WORLD
		_destr_warm.add_child(bx)
		return
	if mat_id == "vein_fx":
		for n in VeinFx.warm_nodes(VIEW.LAYER_WORLD):               # fala, znaczniki, plwocina i płyty podłogi Żyły
			n.transform = Transform3D(tiny, Vector3.ZERO)
			_destr_warm.add_child(n)
		return
	if mat_id == "hint":
		# duch kilofa przy wejściu strefy wydobycia (1.7.666): sam shader ducha, bez modeli gruzu
		var gm := ShaderMaterial.new()
		gm.shader = Building3D.DoorHint3D.shader()
		gm.set_shader_parameter("fade", 0.01)
		var gb := MeshInstance3D.new()
		gb.mesh = BoxMesh.new()
		gb.material_override = gm
		gb.transform = Transform3D(tiny, Vector3(0.05, 0.01, 0.0))
		gb.layers = VIEW.LAYER_WORLD
		gb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_destr_warm.add_child(gb)
		return
	if mat_id.begins_with("door_"):
		# W3: duch narzędzia (wspólny shader z przezroczystością) i osmalone skrzydło po wybuchu — potoki pod planszą, nie przy pierwszym
		# podejściu, odbudowie drzwi ani wysadzeniu
		var hm := ShaderMaterial.new()
		hm.shader = Building3D.DoorHint3D.shader()
		hm.set_shader_parameter("fade", 0.01)
		var mats := Building3D.door_mats()
		var wood := mat_id == "door_wood"                          # deski skrzydła mają inną siatkę (kolor wierzchołków), więc i potok
		for k: int in 2:
			var bx := MeshInstance3D.new()
			bx.mesh = Timber3D.timber_box(Vector3.ONE) if wood and k == 1 else BoxMesh.new()
			bx.material_override = hm if k == 0 else mats["dleaf_burnt" if wood else String(Building3D.DOOR_KEY.get(mat_id.trim_prefix("door_"), "dmetal")) + "_burnt"]
			bx.transform = Transform3D(tiny, Vector3(0.02 * float(k + 1), 0.01, 0.0))
			bx.layers = VIEW.LAYER_WORLD
			bx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_destr_warm.add_child(bx)
	var rb := _view._item_model("rubble")
	if rb != null:
		rb.scale = Vector3.ONE * VIEW.PX * 0.004
		_destr_warm.add_child(rb)

var _warm_kinds: Array = []                 ## rodzaje wrogów czekające na rozgrzewkę pod planszą (level.gd `late_kinds`)
static var _kinds_done := {}                ## rodzaje już rozgrzane w tym uruchomieniu gry (scena, dane skóry i shader zostają w pamięci)

## Wróg rodzaju, którego nie było na mapie od startu, zatrzymywał obraz na 0,05–0,4 s: wczytanie modelu, dane skóry i shader w jednej klatce.
## Pod planszą powstaje po jednym modelu na klatkę, kilkumilimetrowy przed kamerą świata, i znika razem z nią (`_destr_warm_drop`); na nowym
## komputerze najpierw ten, którego shadery są już gotowe. Na końcu, gdy na mapie jest Mimik, także jego przebranie (`MimicDecoy.warm`).
## True: ta klatka zbudowała model albo na niego czeka, a plansza na nią.
func _warm_next_kind() -> bool:
	for k: String in _warm_kinds.duplicate():
		if _kinds_done.has(k) or not Enemy3D.has_model(k):
			_warm_kinds.erase(k)
			continue
		if not _view._step_ready("late:" + k) or not ModelData.is_ready(Enemy3D.model_file(k), Enemy3D.data_role(k)):
			continue
		_view._step = "late:" + k
		_warm_kinds.erase(k)
		_kinds_done[k] = true
		var e := Enemy3D.new()
		e.life_seed = 87
		if not e.setup(k, Enemy3D.veiled_kind(k)):
			e.free()
			continue
		_view._set_layer(e, VIEW.LAYER_WORLD)
		_destr_warm_root().add_child(e)
		e.call("pose", 0.016, "idle", true, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)      # reszta danych powstaje dopiero przy pierwszej pozie
		e.transform.basis = Basis.from_scale(Vector3.ONE * 0.004)
		return true
	if not _warm_kinds.is_empty():
		return true
	if _view._mimics.is_empty():
		return false
	if not _view._step_ready("late:decoy"):
		return true
	_view._step = "late:decoy"
	return MimicDecoy.warm(_view)

func _destr_warm_root() -> Node3D:
	if _destr_warm == null:
		_destr_warm = Node3D.new()
		_destr_warm.name = "DestructionWarm"
		_destr_warm.position = Vector3(0.0, 0.0, -1.6)
		_view._cam_a.add_child(_destr_warm)
		_destr_warm_frames = 0
	return _destr_warm

func _destr_warm_sync() -> void:
	if _destr_warm == null:
		return
	_destr_warm_frames += 1
	if _destr_warm_frames > 3 and not _view.curtain_up():
		_destr_warm_drop()

func _destr_warm_drop() -> void:
	if _destr_warm != null and is_instance_valid(_destr_warm):
		PipeWarm.hold(_destr_warm)
		_destr_warm.queue_free()
	_destr_warm = null

## Ściana odbudowana (wipe, punkt kontrolny): gruz z jej rozbicia (w pasie `half_w` m wokół `x`) znika.
func _clear_rubble_near(x: float, half_w: float) -> void:
	for key in _rubble:
		var r: Array = _rubble[key]
		if not is_instance_valid(r[0]):
			continue
		var mmr := (r[0] as MultiMeshInstance3D).multimesh
		for i in mini(int(r[1]), RUBBLE_CAP):
			var pos: Vector3 = (r[2] as PackedVector3Array)[i]
			if absf(pos.x - x) < half_w:
				mmr.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), pos))
	for id in _view._casings.keys():                                # bryły jeszcze w ruchu albo przed uśpieniem (do `CHUNK_SETTLE_S`) — też znikają
		var cs: Array = _view._casings[id]
		if cs.size() > 5 and is_instance_valid(cs[1]) and absf((cs[1] as Node3D).position.x - x) < half_w:
			(cs[1] as Node).queue_free()
			if is_instance_valid(cs[0]):
				(cs[0] as Node).queue_free()
			_view._casings.erase(id)
