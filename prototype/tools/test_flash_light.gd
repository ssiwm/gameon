extends SceneTree
## Światło błysku w widoku 3D (view3d.gd `_scan_lights`, lights.gd `GameLight`): widok szuka świateł co 0,5 s, a błysk lufy trwa 0,06–0,12 s i światło
## wybuchu 0,45 s, więc do 1.7.1071 większość pojedynczych strzałów nie oświetlała niczego, a wybuch świecił z opóźnieniem. Prawdziwa mapa bez okna:
##  - każdy pojedynczy strzał, wybuch, zapalnik granatu i włączenie latarki świeci w scenie najpóźniej w klatce po zapaleniu, w każdej fazie przeglądu;
##  - błysk ma własny limit (`brief`), więc nie gasi lampy z krawędzi kadru, a po błysku nie zostaje po nim światło;
##  - koszt przeglądu;
##  - kable lamp misji (lamp_cords3d.gd, 1.7.1150): każda lampa wisi na kablu od prawdziwego stropu do klosza, także w hali z płytą dachu wyżej
##    niż dół kafla i na długim kablu; rozbujana wybuchem buja się razem z kablem, wolniej na dłuższym, i wraca na miejsce.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_flash_light.gd -- --host --nobot --mission=z1_m2 --view3dheadless --port=24927
##   → ostatni wiersz: [FLASH-LIGHT] PASS / FAIL (n)
const SHOTS := 24
var _fails := 0
var _v: Node
var _p: Node2D
var _vfx: GDScript                             ## wczytane po starcie: `preload` kompiluje je, zanim istnieją autoloady
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[FLASH-LIGHT] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	(load("res://scripts/sprites.gd") as GDScript).set("newitem", true)          # jak w grze z oknem: bez tego lampy nie mają modelu klosza (`_cords`)
	var m := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)
	_run()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

## Światło 3D tego źródła świeci w scenie.
func _lit(l: Node2D) -> bool:
	var pair: Array = (_v.get("_lights") as Dictionary).get(l.get_instance_id(), [])
	return not pair.is_empty() and is_instance_valid(pair[1]) and (pair[1] as Light3D).visible and (pair[1] as Light3D).light_energy > 0.0

## Zapala (`on`), a potem liczy klatki, zanim światło widać; −1 = nie zaświeciło przez `span` klatek. Koniec: `l` zgasło albo minął `span`.
func _latency(l: Node2D, span: int) -> int:
	for i in span:
		await process_frame
		if not is_instance_valid(l):
			return -1
		if _lit(l):
			return i + 1
	return -1

func _sum(lat: Array[int]) -> String:
	var seen := lat.filter(func(x: int) -> bool: return x >= 0)
	return "%d z %d, najpóźniej w klatce %d" % [seen.size(), lat.size(), seen.max() if not seen.is_empty() else -1]

func _good(lat: Array[int]) -> bool:
	return lat.all(func(x: int) -> bool: return x >= 0 and x <= 2)

## Lampy (światła bez `brief`), które świecą teraz w scenie.
func _steady() -> Dictionary:
	var out := {}
	for id: int in (_v.get("_lights") as Dictionary):
		var src = _v.get("_lights")[id][0]
		if is_instance_valid(src) and src.get("brief") != true and _lit(src):
			out[id] = true
	return out

## Model klosza lampy w scenie albo null.
func _lamp_model(lamp: Node2D) -> Node3D:
	for ch in lamp.get_children():
		var it: Array = (_v.get("_items") as Dictionary).get(ch.get_instance_id(), [])
		if not it.is_empty():
			return it[1]
	return null

## Uchwyt klosza (środek wierzchu bryły) we współrzędnych modelu.
func _lamp_grip(model: Node3D) -> Vector3:
	var box := AABB()
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var xf := (n as Node3D).transform
		var par := n.get_parent() as Node3D
		while par != null and par != model:
			xf = par.transform * xf
			par = par.get_parent() as Node3D
		var b := xf * (n as MeshInstance3D).get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	return Vector3(box.get_center().x, box.end.y, box.get_center().z)

func _cords() -> void:
	const PX := 1.8 / 22.0
	var t_m := 16.0 * PX
	var cords: MultiMeshInstance3D = _v.get("_lamp_cords")
	var lamps := get_nodes_in_group("mission_lamps")
	_ok(cords != null and lamps.size() == 6 and cords.multimesh.instance_count == lamps.size(), "każda lampa misji ma kabel (%d lamp)" % lamps.size())
	if cords == null:
		return
	var lv := get_first_node_in_group("level")
	# [kafel, w którym wisi lampa, spód stropu (m)]: w pompowni dwie na długich kablach pod płytą dachu (wiersz 16, 0,25 m grubości) i trzecia
	# tuż pod zadaszeniem wejścia (wiersz 21)
	var hall: Array = [[227, 21, -16.0 * t_m - 0.25], [236, 21, -16.0 * t_m - 0.25], [217, 22, -21.0 * t_m - 0.25]]
	_p.set_physics_process(false)
	_p.global_position = Vector2(230.0 * 16.0, 26.0 * 16.0)
	_p.set("velocity", Vector2.ZERO)
	await _frames(40)
	var rest := {}
	for h: Array in hall:
		var lamp: Node2D = lv.call("mission_lamp_at", h[0], h[1])
		var model := _lamp_model(lamp) if lamp != null else null
		_ok(model != null, "lampa (%d, %d) ma model" % [h[0], h[1]])
		if model == null:
			continue
		var id := lamp.get_instance_id()
		var ends: PackedVector3Array = cords.call("ends", id)
		var grip := model.global_transform * _lamp_grip(model)
		rest[id] = [model, _lamp_grip(model), grip]
		_ok(ends[0].y > float(h[2]) and ends[0].y < float(h[2]) + 0.1, "lampa (%d, %d): kabel zaczyna się w stropie (%.2f m, strop %.2f m)" % [h[0], h[1], ends[0].y, float(h[2])])
		_ok(ends[1].y < grip.y and ends[1].y > grip.y - 0.1 and absf(ends[1].x - grip.x) < 0.02 and absf(ends[1].z - grip.z) < 0.12,
			"lampa (%d, %d): kabel kończy się w uchwycie klosza (%.3f m od jego wierzchu)" % [h[0], h[1], ends[1].distance_to(grip)])
	# wybuch na posadzce: lampy się bujają, a uchwyt zostaje na kablu w każdej klatce
	_v.call("kick_lamps", Vector2(231.0 * 16.0, 25.0 * 16.0), 96.0, 1.0)
	var apart := 0.0
	var far := {}
	var turns := {}
	var was := {}
	var ticks := 0
	while int(_v.call("swaying_lamps")) > 0 and ticks < 60 * 20:
		await process_frame
		ticks += 1
		for id: int in rest:
			var r: Array = rest[id]
			var grip: Vector3 = (r[0] as Node3D).global_transform * (r[1] as Vector3)
			var ends: PackedVector3Array = cords.call("ends", id)
			var near := Geometry3D.get_closest_point_to_segment(Vector3(grip.x, grip.y, ends[1].z), ends[0], ends[1])
			apart = maxf(apart, Vector2(near.x - grip.x, near.y - grip.y).length())
			var dx: float = grip.x - (r[2] as Vector3).x
			far[id] = maxf(float(far.get(id, 0.0)), absf(dx))
			if absf(dx) > 0.004 and signf(dx) != float(was.get(id, 0.0)):
				turns[id] = int(turns.get(id, 0)) + 1
				was[id] = signf(dx)
	_ok(rest.size() == 3 and far.values().all(func(x: float) -> bool: return x > 0.03), "wybuch rozbujał lampy hali (wychylenia uchwytu %s m)" % str(far.values().map(func(x: float) -> float: return snappedf(x, 0.01))))
	_ok(apart < 0.03, "uchwyt klosza zostaje na kablu przez całe bujanie (najdalej %.3f m)" % apart)
	_ok(ticks > 60 and ticks < 60 * 20, "lampy się uspokajają (%.1f s)" % (ticks / 60.0))
	await _frames(2)
	var back := 0.0
	for id: int in rest:
		back = maxf(back, ((rest[id][0] as Node3D).global_transform * (rest[id][1] as Vector3)).distance_to(rest[id][2]))
	_ok(back < 0.001, "po bujaniu każda wraca na miejsce (%.4f m)" % back)
	print("[FLASH-LIGHT] zwroty wahadeł: %s" % str(turns.values()))

func _run() -> void:
	await _frames(120)
	_vfx = load("res://scripts/vfx.gd")
	var lights: GDScript = load("res://scripts/lights.gd")
	_v = _vfx.get("view3d")
	for q in get_nodes_in_group("players"):
		if not bool(q.get("is_bot")):
			_p = q
	if _v == null or _p == null:
		_ok(false, "brak widoku 3D albo gracza")
		quit(1)
		return
	for e in get_nodes_in_group("enemies"):
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var wv: Node2D = _p.get("view")
	var flash: Node2D = wv.get("_flash_light")
	# w spokoju przegląd idzie co 0,5 s: migotanie lamp spoza limitu nie może go wymuszać co klatkę
	var scans := 0
	for i in 180:
		await process_frame
		scans += 1 if is_equal_approx(float(_v.get("_scan_t")), 0.5) else 0
	_ok(scans <= 9, "bez błysków przegląd co 0,5 s (%d w 180 klatkach)" % scans)
	# pojedyncze strzały w różnych chwilach przeglądu (co 0,5 s = 30 klatek)
	var shots: Array[int] = []
	var lost := 0
	for i in SHOTS:
		await _frames(37 + (i * 7) % 30)
		var before := _steady()
		wv.call("_on_shot", int(_p.get("weapon")))
		shots.append(await _latency(flash, 8))
		for id: int in before:
			lost += 0 if _steady().has(id) or not is_instance_id_valid(id) else 1
	_ok(_good(shots), "pojedynczy strzał oświetla otoczenie (%s)" % _sum(shots))
	_ok(lost == 0, "błysk nie gasi lamp w kadrze (zgasło %d)" % lost)
	await _frames(40)
	_ok(not (_v.get("_lights") as Dictionary).has(flash.get_instance_id()), "po strzale światło 3D błysku znika przy przeglądzie")
	# wybuch: światło stawia Vfx.explosion obok gracza
	var blasts: Array[int] = []
	for i in 10:
		await _frames(35 + (i * 7) % 30)
		var known := get_nodes_in_group("game_lights")
		_vfx.call("explosion", _p.get_parent(), _p.global_position + Vector2(40, -10), 64.0, false)
		for l in get_nodes_in_group("game_lights"):
			if not known.has(l):
				blasts.append(await _latency(l, 27))
				break
	_ok(blasts.size() == 10 and _good(blasts), "wybuch świeci od razu (%s)" % _sum(blasts))
	# latarka po chwili przerwy
	var beam: Node2D = _p.get("_beam")
	var torch: Array[int] = []
	for i in 6:
		_p.set("flashlight", false)
		await _frames(35 + (i * 7) % 30)
		_p.set("battery", 100.0)
		_p.set("flashlight", true)
		torch.append(await _latency(beam, 40))
	_ok(_good(torch), "latarka świeci od razu po włączeniu (%s)" % _sum(torch))
	# migające źródło (zapalnik granatu): każde mignięcie po przerwie dłuższej niż przegląd
	var fuse: Node2D = lights.call("make_light", lights.call("radial"), 1.6, Color.RED, 0.0, false)
	_p.get_parent().add_child(fuse)
	fuse.global_position = _p.global_position + Vector2(20, -8)
	var blinks: Array[int] = []
	for i in 6:
		fuse.energy = 0.0
		await _frames(35 + (i * 7) % 30)
		fuse.energy = 0.9
		blinks.append(await _latency(fuse, 8))
	fuse.free()
	_ok(_good(blinks), "zapalnik miga w scenie (%s)" % _sum(blinks))
	# łup po walce: szesnaście świecących znajdziek przy graczu nie gasi lampy ani latarki kolegi dalej w kadrze (limit MAX_LIGHTS)
	var lv := get_first_node_in_group("level")
	var was := get_nodes_in_group("pickups")
	var mid := Vector2((_v.get("_cam_a") as Node3D).global_position.x / (1.8 / 22.0), _p.global_position.y)      # odległość liczy się od środka kadru
	var side := signf(mid.x - _p.global_position.x + 0.01)
	for i in 16:
		lv.call("spawn_item", "scrap", 0, mid + Vector2(side * (30.0 + 4.0 * i), -8.0), 5)
	var lamp: Node2D = lights.call("make_light", lights.call("radial"), 4.0, Color.WHITE, 0.6, false)
	_p.get_parent().add_child(lamp)
	lamp.global_position = mid + Vector2(-side * 190.0, -20.0)
	await _frames(90)
	var pile := get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return not was.has(n) and n.get("_glow") != null)
	var glowing := pile.filter(func(n: Node) -> bool: return _lit(n.get("_glow"))).size()
	_ok(pile.size() == 16 and _lit(lamp), "łup w środku kadru (%d) nie gasi lampy w kadrze" % pile.size())
	_ok(glowing >= 8, "znajdźki dalej świecą (%d)" % glowing)
	lamp.free()
	for n in pile:
		n.queue_free()
	await _frames(2)
	var t0 := Time.get_ticks_usec()
	for i in 200:
		_v.call("_scan_lights")
	print("[FLASH-LIGHT] przegląd świateł: %.3f ms (%d źródeł, %d w scenie)" % [float(Time.get_ticks_usec() - t0) / 200000.0, get_nodes_in_group("game_lights").size(), (_v.get("_lights") as Dictionary).size()])
	await _cords()
	_ok(_errors.list.is_empty(), "bez błędów skryptów %s" % str(_errors.list.slice(0, 3)))
	print("[FLASH-LIGHT] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").call("quit_game")
