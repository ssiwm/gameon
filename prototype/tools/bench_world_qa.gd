extends SceneTree
## Spike czytelności ławy w świecie (BENCH_WORLD_PLAN.md B0): broń z karty ARMS w imadle w ujęciu 3/4, kadr dopasowany do długości broni
## w pasie na lewo od karty (karta z prawej zajmuje `--qa-card` szerokości), dwie lampy — robocza jak dziś (ciepła, nad krawędzią stołu)
## i lampa ujęcia (D5: z boku, chłodniejsza, z kontrą). Dla każdej broni z modelem: fabryczna i z najdłuższymi częściami. Pomiar GPU:
## karta ARMS z podglądem kontra samo ujęcie ławy. Profil, bank i postęp bez zapisu.
## godot --path prototype --resolution 1920x1080 --script tools/bench_world_qa.gd -- --host --mission=z1_hub --qa-dir=KATALOG
##   [--qa-weapons=0,1,2] [--qa-card=0.34] [--qa-perf=3] [--qa-lamps=work,shot]
## Wynik: KATALOG/<broń>_<fab|max>_<lampa>.png, KATALOG/bench_world.json (obrys broni w pasie, kadr, GPU).

const Weapons := preload("res://scripts/weapons.gd")
const Parts := preload("res://scripts/parts.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Char3D := preload("res://scripts/char3d.gd")
const StationShot := preload("res://scripts/station_shot.gd")

const FILL := 0.9                              ## jaką część szerokości pasa zajmuje broń
const FOV := 28.0
const MIN_DIST := 0.7                          ## m — kamera nie bliżej broni (pistolet)
const BENCH_GUN_X := -1.5                      ## station_state3d.gd BENCH_TOP.x [px modelu]

var _dir := ""
var _weapons: Array = []
var _card := 0.34
var _perf := 3.0
var _lamps: Array = ["work", "shot"]
var _key_light: SpotLight3D
var _rim_light: SpotLight3D
var _vignette: CanvasLayer
## Winieta lampy ujęcia (D5): przygaszone brzegi kadru, broń w środku pasa — narzędzia na ścianie nie konkurują z bronią.
const VIGNETTE := """
shader_type canvas_item;
uniform vec2 center = vec2(0.33, 0.48);
uniform float strength = 0.7;
void fragment() {
	vec2 d = (UV - center) * vec2(1.6, 1.9);
	COLOR = vec4(0.0, 0.0, 0.0, strength * smoothstep(0.35, 1.05, length(d)));
}
"""

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--qa-dir="):
			_dir = arg.trim_prefix("--qa-dir=")
		elif arg.begins_with("--qa-weapons="):
			_weapons = Array(arg.trim_prefix("--qa-weapons=").split_floats(",", false)).map(func(v: float) -> int: return int(v))
		elif arg.begins_with("--qa-card="):
			_card = clampf(float(arg.trim_prefix("--qa-card=")), 0.0, 0.6)
		elif arg.begins_with("--qa-perf="):
			_perf = maxf(0.0, float(arg.trim_prefix("--qa-perf=")))
		elif arg.begins_with("--qa-lamps="):
			_lamps = Array(arg.trim_prefix("--qa-lamps=").split(",", false))
	_run.call_deferred()

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_dir + "/" + name + ".png")

## Części o najdłuższym obrysie w każdym gnieździe (tylko z modelem) — broń w najdłuższej konfiguracji.
static func _longest(key: String) -> Array:
	var best := {}
	for part in Parts.of(key):
		var id := String(part["id"])
		if not GunModel.has_model(id):
			continue
		var probe := GunModel.build(key, [id], Char3D.gun_info(key)["muzzle"])
		var len := _bounds(probe).size.x
		probe.free()
		var slot := String(part["slot"])
		if not best.has(slot) or len > float(best[slot][1]):
			best[slot] = [id, len]
	return best.values().map(func(e: Array) -> String: return String(e[0]))

static func _bounds(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = GunModel._xf_in(mi as Node3D, n) * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box

## Ujęcie pracy ławy dopasowane do broni o obrysie `box`: broń zajmuje FILL pasa [0, 1 − karta], środek broni w środku pasa.
func _fit_shot(bench: Node2D, box: AABB, aspect: float) -> Dictionary:
	var band_w := 1.0 - _card
	var th := tan(deg_to_rad(FOV * 0.5))
	var visible := box.size.x / (FILL * band_w)                   # szerokość kadru w płaszczyźnie broni [m]
	var dist := maxf(MIN_DIST, visible / (2.0 * th * aspect))
	var gun_z := float((bench.get("models") as Array)[0][2]) + 1.6 * StationShot.PX
	var shift := (0.5 - band_w * 0.5) * 2.0 * dist * th * aspect    # cel na prawo od broni — broń w środku pasa
	return {"eye_h": 1.07 + box.size.y * 0.5 + 0.35 + 0.08 * dist, "eye_z": gun_z + dist, "fov": FOV,
		"aim_h": 1.07 + box.size.y * 0.5, "aim_v": 0.0, "aim_x": BENCH_GUN_X + shift / StationShot.PX}

func _lamp(kind: String, v3: Node, target: Vector3) -> void:
	var work: SpotLight3D = v3.get("_sp_light")
	if _key_light == null:
		_key_light = SpotLight3D.new()
		_key_light.spot_angle = 34.0
		_key_light.spot_range = 5.0
		_key_light.spot_attenuation = 0.5
		_key_light.light_specular = 0.8
		_key_light.light_volumetric_fog_energy = 0.0
		_key_light.shadow_enabled = true
		_rim_light = SpotLight3D.new()
		_rim_light.spot_angle = 40.0
		_rim_light.spot_range = 4.0
		_rim_light.light_volumetric_fog_energy = 0.0
		var world: Node3D = v3.get("_world")
		world.add_child(_key_light)
		world.add_child(_rim_light)
	var shot := kind == "shot"
	if _vignette == null:
		_vignette = CanvasLayer.new()
		_vignette.layer = 1
		var r := ColorRect.new()
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m := ShaderMaterial.new()
		var s := Shader.new()
		s.code = VIGNETTE
		m.shader = s
		m.set_shader_parameter("center", Vector2((1.0 - _card) * 0.5, 0.48))
		r.material = m
		_vignette.add_child(r)
		root.add_child(_vignette)
	_vignette.visible = shot
	_key_light.visible = shot
	_rim_light.visible = shot
	if work != null:
		work.light_color = Color(1.0, 0.92, 0.82) if shot else Color(1.0, 0.84, 0.62)
		work.visible = true
	if shot:                                                    # D5: klucz z lewej z przodu, chłodna kontra z tyłu z prawej
		_key_light.light_color = Color(0.92, 0.95, 1.0)
		_key_light.light_energy = 1.2
		_key_light.global_position = target + Vector3(-0.9, 0.9, 1.3)
		_key_light.look_at(target, Vector3.UP)
		_rim_light.light_color = Color(0.6, 0.75, 1.0)
		_rim_light.light_energy = 1.4
		_rim_light.global_position = target + Vector3(0.8, 0.6, -0.5)
		_rim_light.look_at(target, Vector3.UP)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("bench_world_qa wymaga renderera i okna (bez --headless).")
		root.get_node("Audio").quit_game(1)
		return
	var profile := root.get_node("Profile")
	var scrap := root.get_node("Scrap")
	profile.persist = false
	scrap.persist = false
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	await create_timer(2.0).timeout
	TranslationServer.set_locale("pl")
	profile.persist = false
	scrap.persist = false
	profile.reset_for_test()
	scrap.bank = 480
	for w in Weapons.COUNT:
		scrap.unlocked[w] = true
	for part_id in Parts.all_ids():
		scrap.parts[part_id] = true
	var player: Node2D
	for actor in get_nodes_in_group("players"):
		if not actor.is_bot and actor.is_multiplayer_authority():
			player = actor
		else:
			actor.process_mode = Node.PROCESS_MODE_DISABLED
	var bench := get_first_node_in_group("workshop") as Node2D
	player.global_position = bench.global_position + Vector2(0, -2)
	await create_timer(0.4).timeout
	player.set_physics_process(false)
	var ui := get_first_node_in_group("workshop_ui")
	var v3 := get_first_node_in_group("view3d")
	if v3 == null:
		for n in root.find_children("*", "", true, false):
			if n.has_method("_place_work_light"):
				v3 = n
				break
	var shot0: Dictionary = (bench.get("shot") as Dictionary).duplicate(true)
	var aspect := float(root.get_visible_rect().size.x) / float(root.get_visible_rect().size.y)
	var report := {"aspect": aspect, "card": _card, "weapons": []}
	ui.open("bench")
	await create_timer(1.0).timeout
	# GPU: karta ARMS z podglądem (dziś) kontra samo ujęcie ławy (karta schowana, podgląd nie renderuje)
	if _perf > 0.0:
		ui._v_bench._select(0)
		await create_timer(1.0).timeout
		report["gpu_card_ms"] = await _gpu(_perf)
	var list: Array = _weapons if not _weapons.is_empty() else range(Weapons.COUNT)
	for w in list:
		var key := String(Weapons.def(w).key)
		if not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % key):
			continue
		var idx: int = ui.LIST.find(w)
		if idx < 0:
			continue
		for cfg in ["fab", "max"]:
			var ids: Array = [] if cfg == "fab" else _longest(key)
			for slot in Parts.slots_of(key):
				profile.set_fit(key, String(slot), "")
			for id in ids:
				scrap.parts[String(id)] = true
				profile.set_fit(key, String(Parts.get_part(String(id))["slot"]), String(id))
			ui._v_bench._select(idx)
			ui._refresh()
			var probe := GunModel.build(key, ids, Char3D.gun_info(key)["muzzle"])
			var box := _bounds(probe)
			probe.free()
			var shot: Dictionary = shot0.duplicate(true)
			shot["work"] = _fit_shot(bench, box, aspect)
			bench.set("shot", shot)
			ui._mount_w = w                                     # tryb pracy bez montażu: karta schowana, kamera w ujęciu ławy
			ui._mount_t = -1.0e9
			ui._work_bar.modulate.a = 0.0
			await create_timer(1.2).timeout
			var target: Vector3 = StationShot.target(bench.global_position, bench.get("models"), shot["work"])
			var entry := {"weapon": key, "cfg": cfg, "parts": ids, "len": box.size.x, "shot": shot["work"]}
			for lamp in _lamps:
				_lamp(String(lamp), v3, target)
				await create_timer(0.3).timeout
				await _shot("%s_%s_%s" % [key, cfg, lamp])
			if _perf > 0.0 and w == list[0] and cfg == "fab":
				report["gpu_bench_ms"] = await _gpu(_perf)
			report["weapons"].append(entry)
			ui._mount_w = -1
			await create_timer(0.3).timeout
	bench.set("shot", shot0)
	var f := FileAccess.open(_dir + "/bench_world.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "\t"))
	f.close()
	print("[BENCH-WORLD-QA] ", JSON.stringify({"gpu_card_ms": report.get("gpu_card_ms", -1), "gpu_bench_ms": report.get("gpu_bench_ms", -1), "shots": report["weapons"].size()}))
	ui._mount_w = -1
	ui.close()
	root.get_node("Audio").quit_game(0)

## Średni czas GPU wszystkich viewportów przez `seconds` s.
func _gpu(seconds: float) -> float:
	var vps: Array[RID] = [root.get_viewport_rid()]
	for n in root.find_children("*", "SubViewport", true, false):
		vps.append((n as SubViewport).get_viewport_rid())
	for rid in vps:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	await create_timer(0.3).timeout
	var total := 0.0
	var frames := 0
	var t0 := Time.get_ticks_msec()
	while (Time.get_ticks_msec() - t0) / 1000.0 < seconds:
		await process_frame
		for rid in vps:
			total += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		frames += 1
	return total / maxf(1.0, float(frames))
