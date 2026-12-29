extends SceneTree
## Koszt misji na karcie graficznej przy każdym ustawieniu grafiki — liczby dla `COST` i `MENU_COST` w scripts/gpu_probe.gd. Jedna mapa i jedna
## jakość na uruchomienie (świat buduje się raz, pod jakość z chwili wczytania); całą serię i dopasowanie robi `tools/gfx_fit.py`.
##   godot --path prototype --resolution 1920x1080 --position 0,0 -s tools/bench_gfx_fit.gd -- --mission=z1_m2 --nobot --port=27600 --quality=2
##     [--step=12] [--spots=3] [--at=184:26,28:26] [--sizes=1920x1080,2560x1440,3840x2160] [--fight=12] [--shotweather=rain] [--png=PLIK]
## Tylko z oknem, z profilem QA (override.cfg) i na karcie, z której nic innego nie korzysta.
##
## Przebieg: mapa bez wrogów, przegląd podłóg co `--step` kolumn w 1080p, z niego `--spots` najdroższych miejsc. W każdym: spokój, a potem walka
## (`--fight` obudzonych wrogów i trzy flary), w każdym oknie i z każdą skalą renderu z drabiny. Wiersz `[FIT] {…}` na pomiar. `--mission=menu`: sam
## las pod menu z pełnymi sosnami i cieniami. Pogoda jest bezchmurna, bo losuje ją dopiero kryjówka; deszcz i burza dokładają do 6%.
##
## Czas liczy się z rysowania w pętli bez czekania na ekran, więc karta trzyma pełne zegary. Fizyka i ruch wtedy stoją: lampy i szkielety w kadrze
## trzeba ruszać samemu, inaczej silnik nie rysuje ich cieni ani skóry od nowa i misja wychodzi za tania. Wynik to dolny percentyl, bo cudza praca
## na karcie tylko dodaje. Ostatni wiersz to ta sama karta w tej samej chwili na scenie odniesienia.

const Level3D := preload("res://scripts/level3d.gd")
const GpuProbe := preload("res://scripts/gpu_probe.gd")
const WARM_MS := 250                    ## rysowania przed pomiarem: zegary, historia mgły, wyniki sprzed zmiany okna
const LOW_PART := 0.2                   ## z pomiarów liczy się taki dolny percentyl; ten sam, z którego jest obecne COST
const MOBS := ["trzosek", "wolek", "slepiec", "trzosek", "skoczek", "trzosek"]
const NEAR_M := 16.0                    ## lampy i szkielety w tej odległości od gracza są w kadrze albo świecą do niego

var _main: Node
var _view: Node
var _level: Node
var _me: Node2D
var _settings: Node
var _views: Array[Viewport] = []

func _initialize() -> void:
	_run.call_deferred()

func _arg(key: String, dflt: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + key + "="):
			return a.substr(key.length() + 3)
	return dflt

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	_settings = root.get_node("Settings")
	_settings.quality_idx = int(_arg("quality", "2"))
	_settings.render_scale_idx = 0
	var sizes := Array(_arg("sizes", "1920x1080,2560x1440,3840x2160").split(",")).map(func(t: String) -> Vector2i: return Vector2i(int(t.get_slice("x", 0)), int(t.get_slice("x", 1))))
	if _arg("mission", "") == "menu":
		await _menu(sizes)
	else:
		await _mission(sizes)
	await _reference()
	root.get_node("Audio").quit_game()

func _mission(sizes: Array) -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	await _frames(5)
	_main.host_game()
	await _frames(30)
	_view = root.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.get_script() != null and n.get_script().resource_path.ends_with("/view3d.gd"))[0]
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 240000 and (_view.curtain_up() or Time.get_ticks_msec() - t0 < 4000):
		await process_frame
	_level = get_first_node_in_group("level")
	get_nodes_in_group("enemies").map(func(e: Node) -> void: e.queue_free())
	_me = _main._players.get_node("1")
	_me.set("battery", 999.0)
	_me.set("shot_aim_lock", true)
	_me.set("mouse_aim", false)
	_me.set("flashlight", true)
	_watch([_view._vp_bg, _view._vp_fg, root])
	await _frames(20)
	var spots: Array[Vector2i] = []
	for s in _arg("at", "").split(",", false):
		spots.append(Vector2i(int(s.get_slice(":", 0)), int(s.get_slice(":", 1))))
	if spots.is_empty():
		spots = await _dearest(int(_arg("spots", "3")))
	for phase: String in ["calm", "fight"]:
		for at in spots:
			_stand(at)
			await create_timer(0.6).timeout
			var mobs := await _fight(int(_arg("fight", "12"))) if phase == "fight" else []
			if phase == "fight" and mobs.is_empty():
				continue
			for size: Vector2i in sizes:
				DisplayServer.window_set_size(size)
				for step: Array in GpuProbe.LADDER:
					if step[0] != _settings.quality_idx:
						continue
					_settings.render_scale_idx = _settings.RENDER_SCALE_LIST.find(step[1])
					_settings.changed.emit()
					await _frames(12)
					_say({"phase": phase, "at": [at.x, at.y], "quality": step[0], "scale": step[1], "size": [size.x, size.y], "ms": _measure(),
						"vram": roundi(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0)})
			if _arg("png", "") != "":
				await _frames(6)
				root.get_texture().get_image().save_png("%s_%s_%d_%d.png" % [_arg("png", ""), phase, at.x, at.y])
			_settings.render_scale_idx = 0
			_settings.changed.emit()
			for n: Node in mobs + get_nodes_in_group("flares"):
				if is_instance_valid(n):
					n.queue_free()

func _menu(sizes: Array) -> void:
	var stage: Control = load("res://scripts/menu_stage.gd").new()
	root.add_child(stage)
	stage.fit(root.get_visible_rect().size)
	var forest: SubViewport = stage._forest
	while not forest.shown:
		await process_frame
	_watch([forest, root])
	for size: Vector2i in sizes:
		DisplayServer.window_set_size(size)
		await _frames(30)
		_say({"phase": "menu", "quality": _settings.quality_idx, "scale": forest.size.y / float(size.y), "size": [size.x, size.y], "ms": _measure()})

func _watch(views: Array[Viewport]) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_views = views
	for v in _views:
		RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)

func _say(row: Dictionary) -> void:
	row["map"] = _level.map_id if _level != null else "menu"
	print("[FIT] %s" % JSON.stringify(row))

## Karta na scenie odniesienia, w tej samej chwili i na tych samych zegarach co misja.
func _reference() -> void:
	for v in _views.slice(0, -1):
		(v as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	var probe: Node = GpuProbe.new()
	root.add_child(probe)
	_say({"phase": "ref", "quality": _settings.quality_idx, "ms": await probe.measured})

# ---------------------------------------------------------------- miejsca

func _stand(at: Vector2i) -> void:
	_me.global_position = Vector2(at.x * 16.0 + 8.0, at.y * 16.0 - 2.0)
	_me.velocity = Vector2.ZERO
	if root.get_camera_2d() != null:
		root.get_camera_2d().reset_smoothing()

## Najdroższe miejsca mapy: każda podłoga z wolnym miejscem nad nią co `--step` kolumn, w oknie z wiersza poleceń. Sąsiednie liczą się jako jedno.
func _dearest(count: int) -> Array[Vector2i]:
	var found: Array[Array] = []
	_measure()
	for c in range(4, String(_level._map[0]).length() - 4, int(_arg("step", "12"))):
		for r in range(3, _level._map.size() - 1):
			if not _level._is_solid(c, r) or range(1, 4).any(func(up: int) -> bool: return _level._is_solid(c, r - up)):
				continue
			_stand(Vector2i(c, r))
			await create_timer(0.3).timeout
			found.append([_measure(100), Vector2i(c, r)])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[Vector2i] = []
	for f in found:
		if out.size() < count and out.all(func(o: Vector2i) -> bool: return Vector2(o - f[1]).length() > 14.0):
			out.append(f[1])
	print("[FIT-MAP] %s: %d miejsc, od %.2f do %.2f ms, najdroższe %s" % [_level.map_id, found.size(), found[-1][0], found[0][0], out])
	return out

func _fight(count: int) -> Array:
	var mobs: Array = []
	for i in count:
		var id := "FitMob%d_%d" % [Time.get_ticks_msec(), i]
		_level._add_enemy(id, MOBS[i % MOBS.size()], _me.global_position + Vector2(-250.0 + 500.0 * i / maxi(count - 1, 1), 0.0))
		mobs.append(_level.get_node(id))
	await create_timer(0.5).timeout
	for e in mobs:
		e.wake()
	for i in 3 if count > 0 else 0:
		_level.spawn_flare(_me.global_position + Vector2(-220.0 + 220.0 * i, -30.0), Vector2.ZERO)
	await create_timer(1.5).timeout
	return mobs

# ---------------------------------------------------------------- pomiar

## ms karty na klatkę w tym miejscu: świat, warstwa postaci i okno.
func _measure(warm := WARM_MS) -> float:
	var lamps: Array[Light3D] = []
	var bones: Array[RID] = []
	if _view != null:                                       # w lesie menu jedyny cień daje księżyc, a ten i tak liczy się co klatkę
		var eye := Vector3(_me.global_position.x, -_me.global_position.y, 0.0) * Vector3(Level3D.PX, Level3D.PX, 0.0)
		for l: Light3D in _view._world.find_children("*", "Light3D", true, false):
			if l.is_visible_in_tree() and l.shadow_enabled and not l is DirectionalLight3D and l.light_energy > 0.0 and l.global_position.distance_to(eye) < NEAR_M:
				lamps.append(l)
		for s: Skeleton3D in _view._world.find_children("*", "Skeleton3D", true, false):
			if s.is_visible_in_tree() and s.global_position.distance_to(eye) < NEAR_M and s.get_bone_count() > 0:
				for m: MeshInstance3D in s.find_children("*", "MeshInstance3D", true, false):
					if m.get_skin_reference() != null:
						bones.append(m.get_skin_reference().get_skeleton())
						break
	var ms: Array[float] = []
	var t0 := Time.get_ticks_msec()
	var i := 0
	while ms.size() < 40:
		i += 1
		for l in lamps:
			var turn := Transform3D(Basis(Vector3.BACK, 0.06 * sin(i * 0.09)), Vector3.ZERO) if l is SpotLight3D else Transform3D(Basis(), Vector3(0.002 * sin(i * 0.63 + 0.3), 0.0, 0.0))
			RenderingServer.instance_set_transform(l.get_instance(), Transform3D(turn.basis * l.global_basis, l.global_position + turn.origin))
		for b in bones:
			RenderingServer.skeleton_bone_set_transform(b, 0, RenderingServer.skeleton_bone_get_transform(b, 0))
		RenderingServer.force_draw(false)
		if Time.get_ticks_msec() - t0 >= warm and i > 4:
			ms.append(_views.reduce(func(sum: float, v: Viewport) -> float: return sum + RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid()), 0.0))
	for l in lamps:
		RenderingServer.instance_set_transform(l.get_instance(), l.global_transform)
	ms.sort()
	return snappedf(ms[int(LOW_PART * ms.size())], 0.01)
