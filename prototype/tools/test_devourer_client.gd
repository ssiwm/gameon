extends SceneTree
## Obraz porwania u klientów (raport Zerca-AAA etap 2, uwagi krytyka): po każdym zatrzymaniu Żercy ofiara leży za nim i nie przechodzi na drugą stronę, choć
## spóźnione paczki cofają jego obraz; dołączający przy stojącym Żercy widzi ją po właściwej stronie; po posiłku, zanim dojdzie zwolnienie, nic nie
## pokazuje schowanego. Trzy procesy, oba klienty przez relay (test_enemy_motion_proxy.py: 75 ms w każdą stronę i utrata pakietów).
##   … -s tools/test_devourer_client.gd -- --host --nobot --mission=z1_m1 --port=N --devsig=PLIK      (PLIK powstaje, gdy ma dołączyć `late`)
##   … -s tools/test_devourer_client.gd -- --join=127.0.0.1 --port=M --devrole=stay|late
const LEGS := 10
const LEG_PX := 70.0

var _role := "host"
var _sig := ""
var _failed := false

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--devrole="): _role = a.substr(10)
		if a.begins_with("--devsig="): _sig = a.substr(9)
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[DEVOURER-CLIENT] %s %s  %s" % [_role, "PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

func _humans(own: bool) -> Array:
	return get_nodes_in_group("players").filter(func(p) -> bool: return not p.is_bot and p.is_multiplayer_authority() == own and not p.is_queued_for_deletion())

func _devourer() -> Node2D:
	for e in get_nodes_in_group("enemies"):
		if e.get("kind") == "zerca" and not e.is_queued_for_deletion():
			return e
	return null

func _run() -> void:
	var m := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	if not await _until(func() -> bool: return not _humans(true).is_empty() and not _humans(false).is_empty(), 40.0):
		_check(false, "obaj gracze w grze")
	elif _role == "host":
		await _host_side()
	else:
		await _client_side()
	print("[DEVOURER-CLIENT] ==== %s %s ====" % [_role, "FAIL" if _failed else "PASS"])
	root.get_node("Audio").quit_game(1 if _failed else 0)

func _host_side() -> void:
	root.get_node("Director").set_process(false)
	for e in get_nodes_in_group("enemies"): e.queue_free()
	var v: Node2D = _humans(false)[0]
	if not await _until(func() -> bool: return v.dead, 20.0):
		_check(false, "klient leży")
		return
	await create_timer(0.3).timeout
	var at := v.global_position
	root.get_node("Director").spawn_at(["zerca"], at + Vector2(-20.0, 0.0), at)
	if not await _until(func() -> bool: return _devourer() != null and _devourer()._sp == 1 and v.taken, 8.0):
		_check(false, "Żerca porywa klienta")
		return
	var z := _devourer()
	var base := z.global_position
	for i in LEGS:                                      # na zmianę w prawo i w lewo; ostatni raz w lewo
		var to := base + Vector2(LEG_PX if i % 2 == 0 else 0.0, 0.0)
		z._beh.carry_t = 0.0
		if not await _until(func() -> bool: _hold(z, to); return absf(z.global_position.x - to.x) <= 10.0, 4.0):
			_check(false, "odcinek %d" % i)
			return
		await _until(func() -> bool: _hold(z, to); return false, 1.6)       # zapas na klatkę przyciętą u klienta
	FileAccess.open(_sig, FileAccess.WRITE).close()
	var stay := z.global_position
	var n := [0]
	if not await _until(func() -> bool: _hold(z, stay); z._beh.carry_t = 5.0; return _humans(false).size() == 2, 60.0):
		_check(false, "drugi klient dołącza")
		return
	await _until(func() -> bool: _hold(z, stay); z._beh.carry_t = 5.0; return false, 9.0)          # klient wczytuje jeszcze mapę
	z._beh.carry_t = 19.95
	_check(await _until(func() -> bool: return z._sp == 2, 2.0), "po posiłku Żerca się chowa")
	await create_timer(3.0).timeout
	z._beh._empty_t = 90.0                              # długo nie czuł krwi: odchodzi i u klientów (1.7.1069)
	root.get_node("Director")._cleanup(_humans(false))
	await create_timer(3.0).timeout
	_check(_devourer() == null, "Żerca odszedł")

func _hold(z: Node2D, to: Vector2) -> void:
	z._beh._way_queue = []
	z._beh._way_i = 0
	z._beh._way_nav = z._beh._nav_key()
	z._beh.lair = to

## Początek porwania u ofiary na złym łączu (etap 3): leży tam, gdzie leżała, aż Żerca ją chwyci, potem rusza szarpnięciem, bez przeskoku.
func _snatch(v: Node2D, z: Node2D, lay: Vector2, heard: Dictionary) -> void:
	var held := 0.0
	var top := 0.0
	var calm := 0.0                                      # s od ostatniej przyciętej klatki
	var seen := 0
	var was: Vector2 = lay
	var last := Time.get_ticks_usec()
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 1200000 and is_instance_valid(z):
		var at: Vector2 = v.view_pos()
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1e6
		calm = 0.0 if maxf(dt, root.get_process_delta_time()) > 0.05 else calm + dt
		if calm > 0.15:                                     # po przycięciu (trzy procesy naraz) obraz nadrabia ok. 20 px w jednej krótkiej klatce: to nie przeskok
			top = maxf(top, at.distance_to(was) / maxf(dt * 60.0, 1.0))
			seen += int(at != was)
		last = now
		if at.distance_to(lay) < 1.5: held = (Time.get_ticks_usec() - t0) / 1e6
		was = at
		for f: String in _voices(): heard[f] = true          # krzyk porwania trwa tyle, co ta próba
		await process_frame
	_check(held > 0.1 and top < 5.0, "chwyt: ofiara leży na miejscu %.2f s, potem najwyżej %.1f px na klatkę 60 kl./s (klatek w ruchu %d)" % [held, top, seen])

## Głosy Żercy, które słychać (etap 5).
func _voices() -> Array:
	var out: Array = []
	for p: AudioStreamPlayer2D in root.get_node("Audio")._pos_pool:
		if p.playing and not p.has_meta("fade") and String(p.get_meta("fam", "")).begins_with("zerca"):
			out.append(String(p.get_meta("fam", "")))
	return out

func _client_side() -> void:
	var late := _role == "late"
	root.get_node("Audio")._enabled = true                 # bez okna dźwięk jest wyłączony, a liczą się zdarzenia
	if not late:
		var me: Node2D = _humans(true)[0]
		await create_timer(0.6).timeout
		me._go_down()
	var pick := func() -> Node2D:
		for p in get_nodes_in_group("players"):
			if p.taken: return p
		return null
	var lay := [Vector2.INF]
	if not await _until(func() -> bool:
			var got: bool = pick.call() != null and _devourer() != null and _devourer()._sp == 1
			if not late and not got: lay[0] = (_humans(true)[0] as Node2D).view_pos()
			return got, 30.0):
		_check(false, "widzi porwanie")
		return
	var v: Node2D = pick.call()
	var z := _devourer()
	var heard := {}
	if not late: await _snatch(v, z, lay[0], heard)
	var from := z.global_position.x                     # miejsce poprzedniego postoju
	var last := from
	var still := 0.0                                    # s gry: przycięta klatka to dla obrazu najwyżej 0,13 s, choć zegar pokazuje więcej
	var run := 0.0                                      # s gry od ruszenia z poprzedniego postoju: obrót trwa DRAG_TURN
	var stops := 0
	var wrong := 0
	var back := 0.0                                     # najdłuższe cofnięcie obrazu Żercy przy zatrzymaniu (px)
	var top := from
	var way := -1.0 if late else 0.0                    # host zostawia go po drodze w lewo
	var bled := 0
	var leak := 0
	var hid := 0.0
	var loud := 0                                       # klatki z głosem Żercy po schowaniu (0,2 s na wyciszenie)
	var gone := 0.0
	var trail: Array = []                               # do opisu błędu: Żerca co 0,1 s
	var hitch := 0.0
	var t0 := Time.get_ticks_msec()
	var now := t0
	while Time.get_ticks_msec() - t0 < 90000:
		await process_frame
		var dt := (Time.get_ticks_msec() - now) / 1000.0
		now = Time.get_ticks_msec()
		hitch = maxf(hitch, dt)
		var game := root.get_process_delta_time()
		if not is_instance_valid(v) or not is_instance_valid(z) or not v.is_inside_tree(): break
		if v.is_multiplayer_authority(): v.bleed_left = 90.0
		v.view_pos()
		for f: String in _voices():
			if z._sp != 2: heard[f] = true
		gone = gone + dt if z._sp == 2 else 0.0
		loud += int(gone > 0.2 and not _voices().is_empty())
		if z._sp == 2:
			if v.taken:
				bled += 1
				hid += game
				leak += int(v.drag_carrier() != null or not v.taken_hidden() or (hid > 0.35 and v.drag_face() != 0.0))      # poza ciągniętego gaśnie przez DRAG_BLEND
			elif bled > 0 or Time.get_ticks_msec() - t0 > 3000:
				break
			continue
		var x := z.global_position.x
		if trail.size() < (now - t0) / 100: trail.append(roundi(x))
		if absf(x - from) > 25.0 and still < 0.1:
			if signf(x - from) != way: top = 0.0
			way = signf(x - from)
			top = maxf(top, (x - from) * way)
		still = still + game if absf(x - last) < 0.01 else 0.0
		run = run + game if absf(x - from) > 1.0 else 0.0
		last = x
		if still > 0.6 and way != 0.0 and (late or absf(x - from) > 25.0):
			if not late and run < v.DRAG_TURN + 0.1: continue       # jeszcze zawraca
			var side: float = (v.view_pos().x - x) * -way
			if not late or Time.get_ticks_msec() - t0 > 700:       # dołączający: od razu po wejściu w obraz ciągniętego (DRAG_BLEND)
				stops += 1
				if not late: back = maxf(back, top - (x - from) * way)
				if v.drag_face() != way or side < 9.0:
					wrong += 1
					if wrong <= 3: print("[DEVOURER-CLIENT] %s: źle na postoju %d: droga %+.0f, zwrot %+.0f, ofiara %.1f px za nim; Żerca %.1f, poprzedni postój %.1f, obrót %.2f s, najdłuższa klatka %.0f ms, ślad %s" % [
						_role, stops, way, v.drag_face(), side, x, from, run, hitch * 1000.0, trail.slice(-24)])
				from = x
				top = 0.0
				if late: from = x - 30.0
			elif not late:
				from = x
	if late:
		_check(stops > 0 and wrong == 0, "dołączający przy stojącym Żercy: ofiara leży za nim (klatek %d, źle %d)" % [stops, wrong])
	else:
		_check(stops >= LEGS - 2 and wrong == 0, "po każdym zatrzymaniu ofiara leży za Żercą (postojów %d, źle %d, obraz cofnął się do %.1f px)" % [stops, wrong, back])
	_check((heard.has("zerca_take") and heard.has("zerca_sniff")) if not late else not heard.has("zerca_take"), "słychać %s" % [heard.keys()])
	_check(loud == 0, "schowany milknie (klatek z głosem %d)" % loud)
	if bled == 0: print("[DEVOURER-CLIENT] %s: schowania przed zwolnieniem nie sprawdzono, obie wiadomości przyszły razem" % _role)
	else: print("[DEVOURER-CLIENT] %s: schowany przed zwolnieniem przez %d klatek" % [_role, bled])
	_check(is_instance_valid(z) and z._sp == 2 and leak == 0, "schowany po posiłku: nic nie pokazuje, gdzie jest (klatek z przeciekiem %d)" % leak)
	_check(await _until(func() -> bool: return _devourer() == null, 8.0), "Żerca odszedł: nie ma go też u klienta")
