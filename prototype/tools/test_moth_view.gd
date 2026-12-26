extends SceneTree
## Ćma w widoku 3D na prawdziwej mapie 1.1 (raport Cma-AAA etap 1), bez okna:
##  - wszystkie gniazda śpią od startu mapy (w pierwszym kroku fizyki promień przechodził przez skałę); lampa misji wabi tylko obudzone;
##  - obsiadająca ćma trzyma się wylotu prawdziwego reflektora (SpotLight3D), a nie punktu światła 2D: w postoju, w biegu, w kucki i przy celowaniu
##    w górę i w dół; po zgaszeniu latarki przestaje świecić;
##  - zabita na szkle nie skacze i razem z zabitymi w locie opada na grunt, zanim zniknie; martwa leży też na kładce, przez którą żywa przelatuje;
##  - komora strefy kopania ma jeden trzepot na gniazdo, a dźwięk zrywu istnieje.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_moth_view.gd -- --host --nobot --mission=z1_m1 --view3dheadless --port=24931
##   → ostatni wiersz: [MOTH-VIEW] PASS / FAIL (n)
const PX := 1.8 / 22.0
const GLASS_MAX := 0.30        ## m od wylotu do środka ćmy (promień szkła + rozstaw ku kamerze)
var _fails := 0
var _m: Node
var _p: Node2D
var _v: Node
var _nest: Array = []
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT or (type == ErrorType.ERROR_TYPE_ERROR and "scene/" in file and not _trace.is_empty()):          # też błąd silnika wywołany ze skryptu
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[MOTH-VIEW] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _model(e: Node) -> Node3D:
	var pair: Array = (_v.get("_enemies") as Dictionary).get(e.get_instance_id(), [])
	return pair[1] if pair.size() > 1 and is_instance_valid(pair[1]) else null

## Wylot prawdziwego reflektora gracza w scenie (view3d.gd stawia go 0,5 m ku kamerze).
func _spot() -> Vector3:
	for id in _v._lights:
		var pair: Array = _v._lights[id]
		if is_instance_valid(pair[0]) and pair[0] == _p._beam and pair[1] is SpotLight3D:
			return (pair[1] as SpotLight3D).position - Vector3(0.0, 0.0, 0.5)
	return Vector3.INF

func _on_glass() -> Array:
	return _nest.filter(func(e) -> bool: return e.alive and int(e._sp) == 3)

func _hold(keys: Array) -> void:
	for a in ["aim_right", "aim_up", "aim_down", "move_right", "move_left", "crouch"]:
		if a in keys: Input.action_press(a)
		else: Input.action_release(a)

func _place(gap: float) -> void:
	var c := Vector2.ZERO
	for e in _nest: c += e._home / _nest.size()
	var q := PhysicsRayQueryParameters2D.create(c + Vector2(gap, 12.0), c + Vector2(gap, 600.0), 1 | (1 << 4) | (1 << 15))
	var hit: Dictionary = _p.get_world_2d().direct_space_state.intersect_ray(q)
	_p.global_position = (hit["position"] as Vector2) - Vector2(0.0, 0.5)
	_p.velocity = Vector2.ZERO

func _run() -> void:
	while get_nodes_in_group("moths").is_empty() or get_nodes_in_group("players").is_empty():
		await process_frame
	await _frames(60)
	_v = _m.get_node("View3D")
	_p = get_nodes_in_group("players")[0]
	var part := "all"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.trim_prefix("--part=")
	if part == "boot":
		_boot_only()
		_finish()
		return
	if part != "bot":
		await _boot()
	var dead_nest := {}
	for e in get_nodes_in_group("moths"):
		if int(e.get_meta("nest", 0)) == 1: _nest.append(e)
		if String(e.get_meta("chamber", "")) != "":
			dead_nest[e] = true
	if part != "bot":
		_chamber(dead_nest.keys())
	root.get_node("Director").set_process(false)
	for e in get_nodes_in_group("enemies"):
		if not e in _nest: e.queue_free()
	_place(-70.0)
	_hold(["aim_right"])
	_p.flashlight = true
	if part == "bot":
		await _bot()
		_finish()
		return
	for i in 420:
		await process_frame
		if _on_glass().size() == 12: break
	_ok(_on_glass().size() == 12, "cały rój siedzi na latarce (%d z 12)" % _on_glass().size())
	await _frames(20)
	for pose in [["postój", ["aim_right"], 20], ["bieg", ["aim_right", "move_right"], 40], ["w kucki", ["aim_right", "crouch"], 40],
			["celowanie w górę", ["aim_right", "aim_up"], 40], ["celowanie w dół", ["aim_right", "aim_down"], 40]]:
		_hold(pose[1])
		var worst := 0.0
		_p._beam.energy = 0.0                               # dołek migotania w chwili przeglądu świateł
		_v._scan_lights()
		var lit_on := _spot() != Vector3.INF
		for i in int(pose[2]):
			await process_frame
			_p.battery = 180.0
			if i < 5: continue
			var lamp := _spot()
			lit_on = lit_on and lamp != Vector3.INF
			if lamp == Vector3.INF:
				continue
			for e in _on_glass():
				if _model(e) != null: worst = maxf(worst, _model(e).position.distance_to(lamp))
		_ok(worst > 0.0 and worst <= GLASS_MAX, "%s: ćmy trzymają się wylotu reflektora (najdalej %.2f m)" % [pose[0], worst])
		_ok(lit_on, "%s: latarka z rojem nie znika ze sceny" % pose[0])
	_p.flashlight = false
	_hold(["aim_right", "aim_up"])                        # zgaszona i podniesiona: rój ma iść za bronią, a nie zostać pod kątem z chwili zgaszenia
	await _frames(24)
	var a: float = _p.aim_dir.angle()
	var astray := 0.0
	for e in _on_glass(): astray = maxf(astray, _model(e).position.distance_to(_v._torch_at(_p, Vector3(cos(a), -sin(a), 0.0))))
	_ok(absf(angle_difference(_p._beam.global_rotation, a)) < 0.01 and astray > 0.0 and astray <= GLASS_MAX, "zgaszona latarka z rojem dalej idzie za bronią (najdalej %.2f m)" % astray)
	_hold(["aim_right"])
	var glow := 0.0
	for e in _on_glass(): glow = maxf(glow, float(e._beh._lit))
	_ok(_on_glass().size() == 12 and glow < 0.02, "zgaszona latarka: ćmy jeszcze na szkle, ale już nie świecą (%.2f)" % glow)
	_p.flashlight = true
	await _death()
	_p.flashlight = false
	await _revive()
	await _alive_again()
	await _swing()
	await _unseen()
	await _wall()
	_finish()

func _boot() -> void:
	var sight = load("res://scripts/sight.gd")
	var near: Node = null
	var woke := {}
	for e in get_nodes_in_group("moths"):
		if e.active: woke[int(e.get_meta("nest", 0))] = true
		for l in get_nodes_in_group("mission_lamps"):
			if near == null and int(e.get_meta("nest", 0)) < 1000 and e._home.distance_to(l.bulb_pos()) < 420.0 \
					and sight.clear(e.get_world_2d().direct_space_state, e._home, l.bulb_pos()): near = e
	_ok(woke.is_empty(), "wszystkie gniazda śpią od startu (obudzone: %s)" % str(woke.keys()))
	_ok(near != null and near._beh.nearest_light(420.0).is_empty(), "śpiąca ćma, która widzi lampę misji, nie reaguje na nią")
	near.active = true
	var lt: Dictionary = near._beh.nearest_light(420.0)
	near.active = false
	_ok(not lt.is_empty() and (lt["node"] as Node).is_in_group("mission_lamps"), "obudzoną lampa misji wabi")
	# świeżo postawiona nie patrzy na światło w pierwszych krokach fizyki, kiedy promień wzroku przechodzi jeszcze przez skałę nowej mapy
	_p.flashlight = true
	var at: Vector2 = _p._beam.global_position + Vector2(20.0, -20.0)
	get_first_node_in_group("level")._add_enemy("TBoot", "cma", at)
	var fresh: Node = get_first_node_in_group("level").get_node("TBoot")
	await physics_frame
	await physics_frame
	var early: bool = fresh.active
	for i in 6: await physics_frame
	_ok(not early and fresh.active, "nowa ćma patrzy na światło dopiero po wczytaniu kolizji mapy (od razu: %s, potem: %s)" % [early, fresh.active])
	fresh.free()
	_p.flashlight = false

func _chamber(ms: Array) -> void:
	var keys := {}
	for e in ms: keys[int(e.get_meta("nest", 0))] = true
	_ok(ms.size() == 8 and keys.size() == 1, "komora: jeden trzepot na gniazdo (%d ćm, kluczy %d)" % [ms.size(), keys.size()])
	var paths: Dictionary = (load("res://scripts/audio_manifest.gd") as Script).get_script_constant_map()["PATHS"]
	_ok([1, 2, 3].all(func(i: int) -> bool: return paths.has("moth_flutter_%d" % i) and ResourceLoader.exists(String(paths["moth_flutter_%d" % i]))), "dźwięk zrywu gniazda istnieje w 3 wariantach")

## Połowa ginie na szkle, połowa w locie: bez skoku w chwili śmierci, a na ziemi (jedna na kładce) leżą, zanim znikną.
func _death() -> void:
	for i in 300:
		await process_frame
		if _on_glass().size() == 12: break
	for k in 6:
		_nest[k].global_position += Vector2(-10.0 - 4.0 * k - (30.0 if k == 5 else 0.0), -40.0)          # w locie, wysoko
		_nest[k]._beh._detach()
	var shelf: Vector2 = _nest[5].global_position + Vector2(0.0, 20.0)
	var body := _shelf(shelf)
	await _frames(12)
	var floor_y: float = -(_p.global_position.y) * PX
	var last := {}
	for e in _nest:
		last[e] = _model(e).position
		if int(e._sp) == 3:
			e.global_position += Vector2(2.5, 2.9)          # zamach w kroku ciosu: latarka jest już dalej niż w ostatniej klatce obrazu (u klienta: pozycja z sieci)
		e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
	var jump := 0.0
	var low := {}
	var front := 0
	for i in 420:
		await process_frame
		for e in _nest:
			var mo := _model(e)
			if mo == null or bool(mo.get("finished")): continue
			jump = maxf(jump, mo.position.distance_to(last[e]))
			last[e] = mo.position
			low[e] = mo.position.y - (-(shelf.y - 2.0) * PX if e == _nest[5] else floor_y)
			front += int(i > 0 and (mo._mesh as VisualInstance3D).layers & _v.LAYER_ACTORS != 0)
	_ok(jump < 0.08, "zabita ćma nie skacze (najwyżej %.3f m na klatkę)" % jump)
	var high := low.values().filter(func(h) -> bool: return absf(float(h)) > 0.17)
	_ok(low.size() == 12 and high.is_empty(), "wszystkie zabite opadły na grunt, a jedna na kładkę, przez którą żywa przelatuje (najdalej %.2f m)" % float(low.values().reduce(func(a, b): return maxf(a, absf(b)), 0.0)))
	_ok(front == 0, "zabita na szkle wraca do warstwy świata")
	_ok(_nest.all(func(e) -> bool: return bool(_model(e).get("finished"))), "ciała znikają po upadku")
	body.free()

func _shelf(at: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1 << 4
	body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(26.0, 4.0)
	cs.shape = box
	body.add_child(cs)
	_m.add_child(body)
	body.global_position = at
	return body

## Restart misji zaraz po śmierci na szkle: żywa wisi od razu w swoim miejscu, w warstwie świata.
func _revive() -> void:
	for e in _nest: e.reset_enemy()
	var off := 0.0
	var front := 0
	var seen := {}
	for i in 40:
		await process_frame
		for e in _nest:
			if i < 1 or not _model(e).visible or bool(_model(e).get("finished")): continue
			seen[e] = true
			off = maxf(off, _model(e).position.distance_to(_to3(e.global_position, _model(e).position.z)))
			front += int((_model(e)._mesh as VisualInstance3D).layers & _v.LAYER_ACTORS != 0)
	_ok(seen.size() == 12 and off < 0.02 and front == 0, "po restarcie misji każda od pierwszej klatki w obrazie na swoim miejscu (%d z 12, najdalej %.2f m, w warstwie graczy %d)" % [seen.size(), off, front])

func _to3(at: Vector2, z: float) -> Vector3:
	return Vector3(at.x * PX, -at.y * PX, z)

## Restart misji z żywym rojem na szkle: po chwili każda wisi u siebie, w warstwie świata, a klienci dostają stan od razu.
func _alive_again() -> void:
	_place(-70.0)
	_hold(["aim_right"])
	_p.flashlight = true
	for i in 420:
		await process_frame
		if _on_glass().size() == 12: break
	var sat := _on_glass().size()
	await _frames(20)
	_p.flashlight = false
	for e in _nest: e.reset_enemy()
	var told := _nest.all(func(e) -> bool: return e._beh._sleep_sync <= 0.0)
	await _frames(3)
	var off := 0.0
	var front := 0
	for e in _nest:
		off = maxf(off, _model(e).position.distance_to(_to3(e._home, _model(e).position.z)))
		front += int((_model(e)._mesh as VisualInstance3D).layers & _v.LAYER_ACTORS != 0)
	_ok(sat == 12 and told and off < 0.02 and front == 0, "restart z rojem na szkle: każda u siebie, w warstwie świata (na szkle było %d, najdalej %.2f m, w warstwie graczy %d)" % [sat, off, front])

## Cios zabija cały rój z własnej latarki także wtedy, gdy zamach wyniósł ją z rojem za głowę.
func _swing() -> void:
	_p.flashlight = true
	for i in 420:
		await process_frame
		if _on_glass().size() == 12: break
	var sat := _on_glass().size()
	var up: Vector2 = _p.global_position + Vector2(-14.0, -30.0)
	for e in _nest: e.global_position = up
	_p.weapons._server_melee(_p.global_position + Vector2(0.0, -9.0), Vector2.RIGHT, _p.weapons.melee_id, _p.player_id)
	var left := _nest.filter(func(e) -> bool: return e.alive).size()
	_ok(sat == 12 and left == 0, "cios zabija cały rój z własnej latarki, choć zamach wyniósł ją za głowę (zostało %d z %d)" % [left, sat])
	_ok(_nest.all(func(e) -> bool: return e.global_position.is_equal_approx(up)), "zabite na latarce giną tam, gdzie były, więc pył i łup nie wypadają z brzucha gracza")
	_p.flashlight = false
	for e in _nest: e.reset_enemy()
	await _frames(20)

## Zabita poza kadrem leży tam, gdzie zginęła, a nie tam, gdzie widziano ją ostatnio.
func _unseen() -> void:
	var e: Node2D = _nest[0]
	_p.set_physics_process(false)
	_p.global_position += Vector2(700.0, 0.0)
	await _frames(40)
	var hidden: bool = not _model(e).visible
	e.global_position += Vector2(60.0, 0.0)
	e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
	await _frames(6)                                           # model poza kadrem odświeża się co 4 klatki
	var off := absf(_model(e).position.x - e.global_position.x * PX)
	_ok(hidden and not e.alive and off < 0.05, "zabita poza kadrem spada tam, gdzie zginęła (obok o %.2f m)" % off)
	_p.set_physics_process(true)

## Szkło wsunięte w ścianę: grunt pod nią liczy się obok ściany, więc ciało nie zastyga w powietrzu.
func _wall() -> void:
	var e: Node2D = _nest[0]
	var body := _solid([Rect2(0.0, -60.0, 40.0, 120.0), Rect2(-80.0, 30.0, 80.0, 10.0)], Vector2(e._home.x, -9000.0))         # ściana i grunt przed nią
	await physics_frame
	await physics_frame
	var drop: float = _v.corpse_drop(e, body.global_position + Vector2(6.0, 0.0))
	_ok(absf(drop / PX - 30.0) < 1.5, "zabita przy lufie w ścianie spada na grunt przed nią (%.1f px)" % (drop / PX))
	body.free()
	# cienka ściana (8 px), gracz z lewej, a bliższy brzeg i niższy grunt z prawej; nad lewą stroną strop tuż nad ćmą
	body = _solid([Rect2(0.0, -60.0, 8.0, 120.0), Rect2(-80.0, 30.0, 80.0, 10.0), Rect2(8.0, 50.0, 80.0, 10.0), Rect2(-80.0, -70.0, 80.0, 40.0)], Vector2(e._home.x, -9000.0))
	_p.set_physics_process(false)
	_p.global_position = body.global_position + Vector2(-14.0, 14.0)
	await physics_frame
	await physics_frame
	drop = _v.corpse_drop(e, body.global_position + Vector2(5.0, 0.0))
	_ok(absf(drop / PX - 30.0) < 1.5, "ze szkła w cienkiej ścianie spada po stronie gracza (%.1f px)" % (drop / PX))
	drop = _v.corpse_drop(e, body.global_position + Vector2(-20.0, -29.5))
	_ok(absf(drop / PX - 59.5) < 1.5, "zabita pod samym stropem spada na grunt pod sobą (%.1f px)" % (drop / PX))
	drop = _v.corpse_drop(e, body.global_position + Vector2(-20.0, -36.0))
	_ok(absf(drop / PX - 66.0) < 1.5, "zabita na lufie uniesionej w strop spada na ziemię (%.1f px)" % (drop / PX))
	body.free()
	# gruba skała po stronie gracza, wolne miejsce tylko po drugiej
	body = _solid([Rect2(-60.0, -60.0, 64.0, 120.0), Rect2(4.0, 30.0, 80.0, 10.0)], Vector2(e._home.x, -9000.0))
	_p.global_position = body.global_position + Vector2(-70.0, 14.0)
	await physics_frame
	await physics_frame
	drop = _v.corpse_drop(e, body.global_position + Vector2(-2.0, 10.0))
	_ok(absf(drop / PX - 20.0) < 1.5, "gdy po stronie gracza jest sama skała, spada po drugiej (%.1f px)" % (drop / PX))
	body.free()
	_p.set_physics_process(true)

## Bryły terenu `rects` [px] wokół punktu `at`.
func _solid(rects: Array, at: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	for r in rects:
		var cs := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = r.size
		cs.shape = box
		cs.position = r.get_center()
		body.add_child(cs)
	_m.add_child(body)
	body.global_position = at
	return body

## `--part=boot`: sam start innej mapy.
func _boot_only() -> void:
	var woke := {}
	var nests := {}
	for e in get_nodes_in_group("moths"):
		nests[int(e.get_meta("nest", 0))] = true
		if e.active: woke[int(e.get_meta("nest", 0))] = true
	_ok(not nests.is_empty() and woke.is_empty(), "start mapy: wszystkie gniazda śpią (%d, obudzone: %s)" % [nests.size(), str(woke.keys())])

## `--part=bot` (bez `--nobot`): bot z zapaloną latarką stoi obok hosta; rój przesłania tylko tę latarkę, na której siedzi.
func _bot() -> void:
	var bot: Node2D = null
	for p in get_nodes_in_group("players"):
		if p != _p: bot = p
	_ok(bot != null and int(bot.display_id) != int(_p.display_id), "jest bot z własnym `display_id` (%s)" % ("%d, host %d" % [bot.display_id, _p.display_id] if bot != null else "brak"))
	if bot == null: return
	bot.set_physics_process(false)
	bot.flashlight = false
	for i in 420:
		await process_frame
		if _on_glass().size() == 12: break
	bot.global_position = _p.global_position + Vector2(5.0, 0.0)
	bot.flashlight = true
	await _frames(30)
	_ok(int(_p.moth_cover) == 12 and int(bot.moth_cover) == 0 and is_equal_approx(bot.beam_mult, 1.0), "rój na latarce hosta nie przesłania latarki bota obok (%d / %d)" % [_p.moth_cover, bot.moth_cover])
	_p.flashlight = false
	for i in 420:
		await process_frame
		if int(bot.moth_cover) == 12: break
	_ok(int(bot.moth_cover) == 12 and int(_p.moth_cover) == 0 and _on_glass().all(func(e) -> bool: return e._beh.host_player() == bot), "po zgaszeniu przesiada się na latarkę bota (%d)" % bot.moth_cover)
	bot.weapons._server_melee(bot.global_position + Vector2(0.0, -9.0), bot.aim_dir, bot.weapons.melee_id, bot.player_id)
	_ok(_nest.all(func(e) -> bool: return not e.alive), "cios bota zabija cały rój z jego latarki")
	for e in _nest: e.reset_enemy()
	for i in 420:
		await process_frame
		if int(bot.moth_cover) == 12: break
	var sat := int(bot.moth_cover)
	bot._go_down()
	await _frames(20)
	_ok(sat == 12 and int(bot.moth_cover) == 0 and is_equal_approx(bot.beam_mult, 1.0) and _on_glass().is_empty()
		and _nest.all(func(e) -> bool: return e.alive and (_model(e)._mesh as VisualInstance3D).layers & _v.LAYER_ACTORS == 0), "z powalonego gracza rój odlatuje (przesłonięcie %d → %d)" % [sat, bot.moth_cover])
	bot.dead = false
	bot.hp = 100
	for i in 420:
		await process_frame
		if int(bot.moth_cover) == 12: break
	_ok(int(bot.moth_cover) == 12, "po podniesieniu rój siada znowu")
	bot.queue_free()
	_ok(_on_glass().all(func(e) -> bool: return e._beh.host_player() == null), "bot, który właśnie znika, nie trzyma już ćmy")
	await _frames(20)
	_ok(_on_glass().is_empty(), "po zniknięciu bota rój odlatuje")

func _finish() -> void:
	_ok(_errors.list.is_empty(), "bez błędów skryptu %s" % str(_errors.list.slice(0, 3)))
	print("[MOTH-VIEW] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)
