extends Node
## Spike R3 (WORKSHOP_IMMERSION_PLAN.md): zrzuty i pomiar ławy rusznikarza — dziś (osobny świat podglądu) albo w świecie Kryjówki
## (`--benchworld`, gun_stage.gd). Otwiera ławę ARMS przy M-83, mierzy czas GPU podglądu i całej klatki (średnia ze 120 klatek), sprawdza
## wybór gniazd (rzut środka gniazda → `slot_at` wraca to samo gniazdo) i robi zrzuty: spoczynek, część pod kursorem, broń obrócona.
## Zapis `Scrap` i `Profile` wyłączony (okno inaczej nadpisałoby prawdziwą postać).
##
##   godot --path prototype --resolution 1600x900 -- --host --nobot --mission=z1_hub --benchshots=C:/tmp/r3 [--benchworld]
##
## Pliki `r3_<studio|world>_<rest|slot|rot>.png`, linie `[R3]`.

const GunStage := preload("res://scripts/gun_stage.gd")
const Parts := preload("res://scripts/parts.gd")
const Weapons := preload("res://scripts/weapons.gd")

var dir := ""
var tag := ""

func _ready() -> void:
	Scrap.persist = false
	Profile.persist = false
	tag = "world" if GunStage.bench_world else "studio"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--benchshots="):
			dir = a.substr("--benchshots=".length())
	DirAccess.make_dir_recursive_absolute(dir)
	_run()

func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, false).timeout

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir.path_join("r3_%s_%s.png" % [tag, name]))
	print("[R3] shot ", tag, "_", name)

## Średni czas GPU [ms] z `frames` klatek: podgląd ławy i cała klatka (główny viewport z widokiem 3D w środku).
func _measure(stage_vp: SubViewport, frames := 120) -> Vector2:
	var rids := [stage_vp.get_viewport_rid(), get_viewport().get_viewport_rid()]
	for r in rids:
		RenderingServer.viewport_set_measure_render_time(r, true)
	for i in 10:
		await RenderingServer.frame_post_draw
	var acc := Vector2.ZERO
	for i in frames:
		await RenderingServer.frame_post_draw
		acc += Vector2(RenderingServer.viewport_get_measured_render_time_gpu(rids[0]), RenderingServer.viewport_get_measured_render_time_gpu(rids[1]))
	return acc / float(frames)

func _run() -> void:
	var p: Node2D = null
	var bench: Node2D = null
	for i in 40:
		await _wait(0.5)
		var v3d: Node = get_tree().current_scene.get_node_or_null("View3D") if get_tree().current_scene else null
		var curtain: CanvasLayer = v3d.get("_curtain") if v3d != null else null
		bench = get_tree().get_first_node_in_group("workshop") as Node2D
		for c in get_tree().get_nodes_in_group("players"):
			if not c.is_bot and c.is_multiplayer_authority():
				p = c
		if p != null and bench != null and (curtain == null or not curtain.visible):
			break
	var ui := get_tree().get_first_node_in_group("workshop_ui")
	if p == null or bench == null or ui == null:
		push_error("[R3] brak gracza, ławy albo panelu")
		get_tree().quit(1)
		return
	Scrap.parts["m83_rpk40"] = true
	Scrap.parts["m83_drum75"] = true
	Scrap.changed.emit()
	p.global_position = bench.global_position + Vector2(0.0, -2.0)
	await _wait(0.5)
	ui.open("bench")
	await _wait(2.0)
	var stage = ui._workbench.stage
	var t: Vector2 = await _measure(stage._vp)
	print("[R3] %s gpu_ms stage=%.3f frame=%.3f vp=%s" % [tag, t.x, t.y, str(stage._vp.size)])
	await _shot("rest")
	# wybór gniazd: środek każdego gniazda na ekranie podglądu → slot_at
	var key := String(Weapons.def(Weapons.M83).key)
	var ok := 0
	var n := 0
	for slot in Parts.slots_of(key):
		var c: Vector2 = stage.slot_screen_position(String(slot))
		n += 1
		var back := String(stage.slot_at(c)) if c.x < INF else ""
		ok += 1 if back == String(slot) else 0
		print("[R3] %s slot %s at %s → %s" % [tag, slot, str(c.round()), back])
	print("[R3] %s pick %d/%d" % [tag, ok, n])
	ui._opt = 1
	ui._refresh()
	await _wait(1.2)
	await _shot("slot")
	stage._yaw = 0.55
	stage._pitch = 0.35
	stage._idle = 0.0
	await _wait(0.2)
	await _shot("rot")
	ui.close()
	print("[R3] PASS")
	get_tree().quit()
