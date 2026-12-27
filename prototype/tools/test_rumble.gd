extends SceneTree
## Wibracje pada (scripts/rumble.gd, feel.gd): mikser liczony na podanym zegarze i zdarzenia prawdziwej gry, z odbiornikiem podstawionym
## zamiast pada — nakładanie, seria, ustawienie, cudze trafienia, pauza, okno w tle, zmiana mapy, rozłączenie.
##   godot --headless --path prototype -s tools/test_rumble.gd      → ostatni wiersz: PASS / FAIL

const Rumble := preload("res://scripts/rumble.gd")
const Actions := preload("res://scripts/actions.gd")
const PORT := 24964

## Tyle ze strzelnicy, ile potrzebuje strzał (weapon_controller.gd `range_sink`).
class RangeSink:
	var shots := 0

	func range_shot(_d: Object, _seed: int, _extra: float) -> void:
		shots += 1

var _fails := 0
var _main: Node
var _feel: Node
var _settings: Node
var _log: Array = []                      ## zlecenia do pada: ["start", pad, słaby, mocny, s] albo ["stop", pad]

func _check(what: String, ok: bool) -> void:
	print("[RUMBLE] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _mixer() -> Rumble:
	var r := Rumble.new()
	_tap(r)
	_log.clear()
	return r

func _tap(r: Rumble) -> void:
	r.start = func(dev: int, weak: float, strong: float, secs: float) -> void: _log.append(["start", dev, weak, strong, secs])
	r.stop = func(dev: int) -> void: _log.append(["stop", dev])

func _run() -> void:
	seed(87)
	_mix()
	_burst()
	_settings = root.get_node("Settings")
	_feel = root.get_node("Feel")
	_tap(_feel.pad_rumble)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	_main.port = PORT
	root.add_child(_main)
	current_scene = _main
	_main.host_game()
	for _i in 300:
		await process_frame
		if _human() != null and _human().is_on_floor():
			break
	await _game()
	_settings.rumble_idx = 0
	Actions.pad_mode = false
	Actions.pad_device = -1
	root.get_node("Audio").set_process(false)
	_main.free()
	await process_frame
	await process_frame
	print("[RUMBLE] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)

func _human() -> Node:
	for p in get_nodes_in_group("players"):
		if not p.is_bot:
			return p
	return null

func _mix() -> void:
	var r := _mixer()
	r.add(0.4, 0.2, 0.5)
	r.add(0.3, 0.6, 0.2)
	r.tick(1000, 2, 1.0)
	_check("nakładające się zdarzenia: większa wartość z każdego silnika, nie suma", _log.size() == 1 and _log[0][1] == 2 and is_equal_approx(_log[0][2], 0.4) and is_equal_approx(_log[0][3], 0.6))
	r.tick(1050, 2, 1.0)
	r.tick(1100, 2, 1.0)
	_check("bez zmiany siły nic nie idzie do pada drugi raz", _log.size() == 1)
	r.tick(1210, 2, 1.0)
	_check("po krótszym zdarzeniu zostaje dłuższe", _log.size() == 2 and is_equal_approx(_log[1][3], 0.2))
	r.tick(1510, 2, 1.0)
	_check("po ostatnim pad milknie", _log[-1] == ["stop", 2])
	r = _mixer()
	r.shot(0.7, 0)
	r.tick(400, 0, 1.0)
	_check("strzał podany tuż przed przycięciem obrazu i tak czuć", _log.size() == 1 and _log[0][0] == "start")
	r = _mixer()
	r.add(0.4, 0.8, 0.5)
	r.tick(0, 0, 0.45)
	_check("słabe ustawienie skaluje oba silniki", _log.size() == 1 and _log[0][3] < 0.4 and _log[0][3] > 0.3)
	r.tick(20, 0, 0.0)
	_check("wyłączone gasi od razu i nic nie wraca", _log[-1] == ["stop", 0])
	r.tick(40, 0, 1.0)
	_check("… także po włączeniu", _log.size() == 2)
	r = _mixer()
	r.add(0.4, 0.8, 0.5)
	r.tick(0, 0, 1.0)
	r.tick(20, 1, 1.0)
	_check("zmiana pada: stary milknie, nowy nie dziedziczy", _log.size() == 2 and _log[1] == ["stop", 0])

## Seria co 0,11 s: między strzałami cisza, sąsiednie strzały różnią się siłą, długa seria słabnie; cięższa broń uderza mocniej.
func _burst() -> void:
	var r := _mixer()
	var next := 0
	for t in range(0, 1400, 5):
		if t >= next and t < 1320:
			r.shot(0.7, t)
			next += 110
		r.tick(t, 0, 1.0)
	var starts := _log.filter(func(e: Array) -> bool: return e[0] == "start")
	var stops := _log.filter(func(e: Array) -> bool: return e[0] == "stop")
	var weak: Array = starts.map(func(e: Array) -> float: return e[2])
	var same := 0
	for i in range(1, weak.size()):
		same += 1 if is_equal_approx(weak[i], weak[i - 1]) else 0
	_check("seria 12 strzałów: 12 osobnych impulsów z ciszą między nimi", starts.size() == 12 and stops.size() == 12)
	_check("seria nie buczy jednym tonem i słabnie (%s)" % [weak], same <= 4 and weak[0] > weak[-2] and weak[0] > weak[-1])
	var rifle: Array = starts[0]
	r = _mixer()
	r.shot(4.0, 0)
	r.tick(0, 0, 1.0)
	_check("strzelba mocniej i dłużej niż karabin", _log[0][3] > rifle[3] + 0.3 and _log[0][4] > rifle[4])

## Najmocniejsze zlecenie z dziennika (silnik mocny, słaby) albo zero.
func _peak() -> Vector2:
	var v := Vector2.ZERO
	for e in _log:
		if e[0] == "start":
			v = v.max(Vector2(e[3], e[2]))
	return v

## Czeka klatkę miksera i oddaje najmocniejsze zlecenie, po czym czyści stan.
func _felt(act: Callable) -> Vector2:
	_feel.rumble_stop()
	_log.clear()
	act.call()
	await process_frame
	await process_frame
	var v := _peak()
	_feel.rumble_stop()
	_log.clear()
	return v

func _hit(p: Node) -> void:
	p.hp = 3
	p._invuln = 0.0
	p.apply_hit(1, p.global_position + Vector2(20, 0))

func _game() -> void:
	var me := _human()
	var vfx: GDScript = load("res://scripts/vfx.gd")
	Actions.pad_mode = true
	Actions.pad_device = 1
	_check("cios: mocny silnik", (await _felt(func() -> void: _hit(me))).x > 0.6)
	# hitstop nie wydłuża wibracji
	Engine.time_scale = 0.06
	_feel.rumble_stop()
	_log.clear()
	var t0 := Time.get_ticks_msec()
	_hit(me)
	while Time.get_ticks_msec() - t0 < 3000 and (_log.is_empty() or _log[-1][0] != "stop"):
		await process_frame
		Engine.time_scale = 0.06
	Engine.time_scale = 1.0
	var took := Time.get_ticks_msec() - t0
	_check("w zwolnionym czasie wibracja trwa tyle samo (%d ms)" % took, took < 1500 and _log[-1] == ["stop", 1])
	var bot: Node = null
	for p in get_nodes_in_group("players"):
		if p.is_bot:
			bot = p
	_check("cios w bota: nic", bot != null and (await _felt(func() -> void: _hit(bot))) == Vector2.ZERO)
	var lvl: Node = get_first_node_in_group("level")
	var near: Vector2 = await _felt(func() -> void: vfx.explosion(lvl, me.global_position + Vector2(30, 0), 80.0))
	var far: Vector2 = await _felt(func() -> void: vfx.explosion(lvl, me.global_position + Vector2(220, 0), 80.0))
	var none: Vector2 = await _felt(func() -> void: vfx.explosion(lvl, me.global_position + Vector2(400, 0), 80.0))
	_check("wybuch słabnie z odległością (%.2f, %.2f, %.2f)" % [near.x, far.x, none.x], near.x > far.x and far.x > 0.0 and none.x == 0.0)
	var wc: Node = me.weapons
	var rifle: Object = (load("res://scripts/weapons.gd") as GDScript).def(0)
	_check("własny strzał", (await _felt(func() -> void: wc._own_shot_fx(rifle, me.global_position, Vector2.RIGHT))).y > 0.1)
	var sink := RangeSink.new()
	var ranged: Vector2 = await _felt(func() -> void:
		wc.range_sink = sink                          # na sam strzał: krok fizyki pytałby strzelnicę też o podparcie
		wc._fire_shot(rifle)
		wc.range_sink = null)
	_check("strzał na strzelnicy", sink.shots == 1 and ranged.y > 0.1)
	_check("cudzy strzał: nic", (await _felt(func() -> void: wc._remote_shot_fx(rifle, me.global_position, Vector2.RIGHT))) == Vector2.ZERO)
	var was: int = wc.state
	wc.state = wc.State.MELEE
	_check("cios, który trafił", (await _felt(func() -> void: root.get_node("Arsenal").hit_confirmed.emit(0, me.global_position))).y > 0.3)
	wc.state = was
	_check("trafienie kulą nie dokłada nic do strzału", (await _felt(func() -> void: root.get_node("Arsenal").hit_confirmed.emit(0, me.global_position))) == Vector2.ZERO)
	_check("Stalker chybił tuż obok", (await _felt(func() -> void: me.apply_close_call())).y > 0.5)
	_settings.rumble_idx = 1
	var weak: Vector2 = await _felt(func() -> void: _hit(me))
	_settings.rumble_idx = 2
	var off: Vector2 = await _felt(func() -> void: _hit(me))
	_settings.rumble_idx = 0
	_check("ustawienie: słabe %.2f, wyłączone %.2f" % [weak.x, off.x], weak.x > 0.2 and weak.x < 0.5 and off == Vector2.ZERO)
	Actions.pad_mode = false
	_check("gracz na klawiaturze: nic", (await _felt(func() -> void: _hit(me))) == Vector2.ZERO)
	Actions.pad_mode = true
	await _stops(me)

## Co gasi trwającą wibrację: pauza, menu w kooperacji, okno w tle, nakładka, rozłączony pad, zmiana mapy.
func _stops(me: Node) -> void:
	var cases := {
		"pauza": [func() -> void: paused = true, func() -> void: paused = false],
		"otwarte menu bez pauzy": [func() -> void: _settings.block_game_input(true), func() -> void: _settings.block_game_input(false)],
		"okno w tle": [func() -> void: _feel.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT), func() -> void: _feel.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)],
		"nakładka Steam": [func() -> void: _feel.overlay_open = true, func() -> void: _feel.overlay_open = false],
		"rozłączony pad": [func() -> void: Input.joy_connection_changed.emit(1, false), func() -> void: Actions.pad_mode = true; Actions.pad_device = 1],
		"nowa mapa": [func() -> void: _main._set_map("z1_hub"), func() -> void: pass],
	}
	for what: String in cases:
		_feel.rumble_stop()
		_log.clear()
		_feel.rumble("down")
		await process_frame
		await process_frame
		var on: bool = not _log.is_empty() and _log[-1][0] == "start"
		(cases[what][0] as Callable).call()
		await process_frame
		await process_frame
		var stopped: bool = not _log.is_empty() and _log[-1][0] == "stop"
		_log.clear()
		_feel.rumble("blast")
		await process_frame
		var silent: bool = what == "nowa mapa" or _log.is_empty()
		(cases[what][1] as Callable).call()
		await process_frame
		_check("%s gasi pad%s" % [what, "" if what == "nowa mapa" else " i nie dopuszcza nowych"], on and stopped and silent)
	me = _human()
	_feel.rumble("blast")
	_check("powalenie kasuje wszystko poza sobą", (await _felt(func() -> void:
		_feel.rumble("quake")
		me._invuln = 0.0
		me.hp = 1
		me.apply_hit(1, me.global_position))).x > 0.9)
