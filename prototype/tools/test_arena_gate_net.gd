extends SceneTree
## Krata pompowni 1.2 w sieci (arena_gate.gd, od 1.7.1151; część „krata pompowni” w test_net_session.sh), trzy procesy:
##  - host walczy w hali sam, klient (`stay`) stoi za bramą: krata zostaje w górze; gdy klient wejdzie, opada u obu w tym samym czasie i z dźwiękiem;
##  - klient, który wbiegł pod spadającą kratę, staje u siebie obok niej, a host widzi go w tym samym miejscu; opuszczona zatrzymuje go u niego;
##  - dołączający (`late`) zastaje ją opuszczoną, bez huku z przeszłości; że stoi za bramą, krata idzie w górę u wszystkich, a gdy wejdzie — opada;
##  - po śmierci Rzeźnika podnosi się u wszystkich trzech.
## Host zapisuje plik PREFIKS_shut, gdy krata leży: dopiero wtedy skrypt uruchamia dołączającego. Gracz potwierdza krok kryptonimem „stayN” / „lateN”.
##   godot --headless --path prototype -s tools/test_arena_gate_net.gd -- --host --nobot --mission=z1_m2 --port=N --gatesig=PREFIKS --autoquit=240
##   godot --headless --path prototype -s tools/test_arena_gate_net.gd -- --join=127.0.0.1 --port=N --gaterole=stay|late --autoquit=200
var _failed := false
var _role := "host"
var _sig := ""
var _g: Node2D
var _me: Node2D
var _players: Node
var _audio: Node
var _mark := ""                 ## potwierdzony krok: co klatkę, bo tuż po wejściu gra wpisuje graczowi jego własny kryptonim

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--gaterole="):
			_role = a.trim_prefix("--gaterole=")
		elif a.begins_with("--gatesig="):
			_sig = a.trim_prefix("--gatesig=")
	_audio = root.get_node("Audio")
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[GATE-NET] %s %s  %s" % [_role, "PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 30.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

func _heard(fam: String) -> bool:
	for p: AudioStreamPlayer2D in _audio._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam and not p.has_meta("fade"):
			return true
	return false

func _ack(n: int) -> void:
	_mark = "%s%d" % [_role, n]

func _acked(who: String, n: int) -> bool:
	return _players.get_children().any(func(p: Node) -> bool:
		return p != _me and String(p.callsign).begins_with(who) and int(String(p.callsign).trim_prefix(who)) >= n)

func _put(x: float) -> void:
	_me.global_position = Vector2(x, _g.sill())
	_me.velocity = Vector2.ZERO

func _closed() -> bool:
	return _g.closed

func _open() -> bool:
	return not _g.closed

func _rest() -> bool:
	return _g._still

func _down() -> bool:
	return _g.lift <= 0.0

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	_players = current_scene.get_node("Players")
	var id := func() -> String: return str(root.multiplayer.get_unique_id())
	var ready := await _until(func() -> bool: return _players.has_node(id.call()) and (_role == "host" or root.multiplayer.get_unique_id() != 1), 90.0)
	var level := get_first_node_in_group("level")
	_g = level.get("arena_gate") if level != null else null
	_check(ready and _g != null, "gracz na mapie z kratą")
	if ready and _g != null:
		_me = _players.get_node(id.call())
		_me.set_physics_process(false)
		process_frame.connect(func() -> void:
			if _mark != "" and is_instance_valid(_me) and _me.callsign != _mark:
				_me.callsign = _mark)
		match _role:
			"host":
				await _host()
			"stay":
				await _stay()
			"late":
				await _late()
	print("[GATE-NET] %s %s" % [_role, "FAIL" if _failed else "PASS"])
	quit(1 if _failed else 0)

func _host() -> void:
	root.get_node("Director").set_process(false)
	for e in get_nodes_in_group("enemies"):
		if not e.is_in_group("props"):
			e.set_physics_process(false)
	_put(227.0 * 16.0)
	_check(await _until(_acked.bind("stay", 1), 120.0), "klient jest na mapie, za bramą")
	var foe: Node2D = _g.foe                            # walka rusza dopiero teraz: sam w hali host zamknąłby ją od razu
	foe.active = true
	foe._target = _me
	_check(await _until(_closed, 20.0), "klient wszedł do hali: krata opada")
	_check(root.get_node("NoiseMgr").stalker_hold, "Stalker trzyma się z dala")
	_check(await _until(_acked.bind("stay", 2), 20.0), "klient był pod spadającą kratą")
	var mate: Node2D = _players.get_children().filter(func(p: Node) -> bool: return String(p.callsign).begins_with("stay"))[0]
	var off: float = mate.global_position.x - _g.global_position.x
	_check(off > 9.0 and off < 12.0, "host widzi klienta tuż za kratą (%.1f px od osi)" % off)
	_check(_g.closed and _g._still, "krata dalej opuszczona")
	_g.set_physics_process(false)                        # zostaje, póki dołączający nie powie, co zastał
	FileAccess.open(_sig + "_shut", FileAccess.WRITE).close()
	_check(await _until(_acked.bind("late", 1), 120.0), "dołączający zastał kratę")
	_g.set_physics_process(true)
	_check(await _until(_open, 5.0), "dołączający stoi za bramą: krata idzie w górę")
	_check(await _until(_acked.bind("late", 2), 20.0) and await _until(_closed, 10.0), "dołączający wszedł: krata znowu opada")
	await _until(_rest, 5.0)
	foe.take_hit({"amount": 99999.0, "dir": Vector2.RIGHT, "pos": foe.global_position, "shooter": 1, "type": "bullet"})
	_check(not foe.alive and await _until(_open, 5.0), "Rzeźnik zabity: krata idzie w górę")
	_check(await _until(func() -> bool: return _acked("stay", 3) and _acked("late", 3), 20.0), "wszyscy widzieli wolną drogę")

## Od puszczenia zapadki do progu, liczone krokami fizyki u siebie.
func _fall(run_in: bool) -> void:
	var from := Engine.get_physics_frames()
	await process_frame
	_check(_heard("gate_fall"), "słychać spadek")
	if run_in:
		await _until(func() -> bool: return _g.lift < 45.0, 3.0)
		_me.global_position.x = _g.global_position.x + 3.0
	_check(await _until(_down, 3.0), "krata na progu")
	var t := float(Engine.get_physics_frames() - from) / 60.0
	_check(t > 0.9 and t < 1.15, "spada u mnie %.2f s" % t)
	await process_frame
	_check(_heard("gate_slam"), "słychać huk")
	_check(await _until(_rest, 2.0), "krata leży")

func _rise() -> void:
	var from := Engine.get_physics_frames()
	await process_frame
	_check(_heard("gate_lift"), "słychać wciągarkę")
	_check(await _until(_rest, 8.0), "krata na zapadce")
	var t := float(Engine.get_physics_frames() - from) / 60.0
	_check(t > 4.2 and t < 4.8, "podnosi się u mnie %.2f s" % t)
	_check(_g.lift == _g.raised and _g._shape.disabled, "przejście wolne")

func _stay() -> void:
	_put(212.0 * 16.0)
	_ack(1)
	_check(not await _until(_closed, 3.0), "host walczy w hali, ja stoję za bramą: krata zostaje w górze")
	_put(230.0 * 16.0)
	_check(await _until(_closed, 10.0), "wszedłem: krata opada")
	await _fall(true)
	var off: float = _me.global_position.x - _g.global_position.x
	_check(off > 9.0 and off < 12.0, "wbiegłem pod nią i stoję obok (%.1f px od osi)" % off)
	_check(_me.test_move(Transform2D(0.0, Vector2(_g.global_position.x + 20.0, _g.sill() - 1.0)), Vector2(-30.0, 0.0)), "nie wyjdę z hali")
	await _until(func() -> bool: return false, 0.5)             # host dostaje moje miejsce
	_ack(2)
	_check(await _until(_open, 150.0), "ktoś dołączył za bramą: krata idzie w górę")
	_put(230.0 * 16.0)
	await _rise()
	_check(await _until(_closed, 20.0), "dołączający wszedł: krata opada")
	await _fall(false)
	_check(await _until(_open, 20.0), "Rzeźnik zabity: krata idzie w górę")
	_ack(3)
	await _until(func() -> bool: return false, 2.0)

func _late() -> void:
	_put(212.0 * 16.0)
	_check(await _until(_closed, 10.0), "zastaję kratę opuszczoną")
	_check(_g.lift == 0.0 and _g._still and not _g._shape.disabled, "od razu leży na progu")
	_check(not _heard("gate_fall") and not _heard("gate_slam"), "bez huku z przeszłości")
	for _i in 2:                                          # stan kraty przychodzi z sieci w tej samej klatce, a fizyka widzi jej nowe miejsce od następnego kroku
		await physics_frame
	_check(_me.test_move(Transform2D(0.0, Vector2(_g.global_position.x - 20.0, _g.sill() - 1.0)), Vector2(30.0, 0.0)), "nie wejdę do hali")
	_ack(1)
	_check(await _until(_open, 20.0), "host mnie widzi: krata idzie w górę")
	await _rise()
	_put(232.0 * 16.0)
	_ack(2)
	_check(await _until(_closed, 10.0), "wszedłem: krata opada")
	await _fall(false)
	_check(await _until(_open, 20.0), "Rzeźnik zabity: krata idzie w górę")
	_ack(3)
	await _until(func() -> bool: return false, 2.0)
