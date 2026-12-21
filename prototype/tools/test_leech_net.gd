extends SceneTree
## Pijawka w sieci (raport Pijawka-AAA etap 1, część „Pijawka” w test_net_session.sh). Host, klient obecny od początku i dwóch dołączających:
##  - zwrot bossa u klienta jest taki jak na serwerze, także gdy najbliższy gracz stoi po drugiej stronie;
##  - chwyt klienta: przypięty, boss zwrócony do niego, trafienie w chwycie daje reakcję (`hit_seq`), cofnięcie po uwolnieniu bez skoku obrazu;
##  - fala: dołączający widzi wysoką wodę, porażka i śmierć w czasie fali kończą ją u klientów razem z paskiem HUD;
##  - dołączający po śmierci nie widzi ciała ani kręgów i nie ma strefy trafień.
## Numer kroku idzie w `max_hp` (STEP0 + krok), bo `_sync` i tak go rozsyła.
##   godot --headless --path prototype -s tools/test_leech_net.gd -- --host --nobot --mission=z1_b1 --port=N --autoquit=120
##   godot --headless --path prototype -s tools/test_leech_net.gd -- --join=127.0.0.1 --port=N --leechrole=stay|tide|dead --autoquit=100
const STEP0 := 2000
const MID := 1112.0
const DECK := 27.0 * 16.0 - 1.0          ## wysoka kładka: poza zasięgiem zasadzki i fali

var _failed := false
var _role := "host"
var _b: Node2D
var _me: Node2D
var _hud: Node
var _players: Node

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--leechrole="):
			_role = a.substr("--leechrole=".length())
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[LEECH-NET] %s %s  %s" % [_role, "PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 40.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

func _wait(sec: float) -> void:
	await create_timer(sec).timeout

func _step() -> int:
	return roundi(float(_b.max_hp)) - STEP0

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	_players = current_scene.get_node("Players")
	_hud = current_scene.get_node("UI/HUD")
	if _role == "host":
		await _host()
	else:
		await _client()
	print("[LEECH-NET] %s %s" % [_role, "FAIL" if _failed else "PASS"])
	root.get_node("Audio").quit_game(1 if _failed else 0)

func _mark(step: int, frac := 0.9) -> void:
	_b.max_hp = float(STEP0 + step)
	_b.hp = _b.max_hp * frac
	_b._send_state(true)

func _wake() -> void:
	_b.awaken()
	_b._cd = 999.0
	_b._minion_t = 9999.0
	_b._surge_cd = 9999.0

## Fala do pełnej wysokości i trzymana (zegar stoi), aż `until` powie dość.
func _hold_tide(until: Callable, sec: float) -> bool:
	_b.phase = 2
	_b._surge_cd = 0.01
	var deadline := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if String(_b.surge_state) == "on":
			_b._surge_t = 1.5
			if until.call():
				return true
		await process_frame
	return false

func _host() -> void:
	_b = get_first_node_in_group("boss")
	_me = _players.get_node("1")
	root.get_node("Director").set_process(false)
	var came := [0]                                    # ilu klientów weszło od początku (kto wyszedł, też się liczy)
	root.multiplayer.peer_connected.connect(func(_id: int) -> void: came[0] += 1)
	_check(await _until(func() -> bool: return _players.get_child_count() == 2), "klient dołączył")
	_me._invuln = 9999.0
	_me.global_position = Vector2(MID, DECK)
	await _wait(1.0)
	current_scene.mission._start_boss()
	await _until(func() -> bool: return int(_b.state) == int(_b.State.AWAKE), 10.0)
	_b._cd = 999.0
	_b._minion_t = 9999.0
	_b._surge_cd = 9999.0
	# zwrot: gracze po prawej, a serwer mówi „w lewo”, potem odwrotnie
	for k in 2:
		_b.mode = _b.Mode.UP
		_b._t_mode = 999.0
		_b.set_process(false)
		_b.position.x = MID
		_me.global_position = Vector2(MID + (60.0 if k == 0 else -60.0), DECK)
		_b._face_left = k == 0
		_mark(1 + k)
		await _wait(1.2)
	_b.set_process(true)
	# chwyt klienta
	var other: Node2D = null
	for p in _players.get_children():
		if p != _me:
			other = p
	_b.mode = _b.Mode.SUB
	_me.global_position = Vector2(MID + 200.0, DECK)
	_mark(3)
	var there := func() -> bool: return absf(other.global_position.x - (MID - 20.0)) < 6.0 and other.global_position.y > _b.surf_y - 8.0
	_check(await _until(there, 15.0), "klient stoi w wodzie obok Pijawki")
	_b.position.x = MID
	_b._cd = 999.0
	_b.mode = _b.Mode.WIND
	_b._t_mode = 0.4
	_b._event.rpc("windup")
	_check(await _until(func() -> bool: return int(_b.mode) == int(_b.Mode.GRAB), 5.0), "klient schwytany")
	await _wait(0.8)
	_b.take_hit({"amount": 1.0, "pos": _b.global_position, "dir": Vector2.RIGHT, "w": 0})
	await _wait(0.6)
	_b._release(true)
	_b._cd = 999.0
	await _wait(1.6)
	# fala: dołączający w trakcie, potem porażka
	_mark(4, 0.6)
	var asked := [false, 0]
	var joined := func() -> bool:
		if not asked[0]:
			asked[0] = true
			print("[LEECH-NET] host tide")
		if _players.get_child_count() >= 3 and asked[1] == 0:
			asked[1] = Time.get_ticks_msec()
		return asked[1] > 0 and Time.get_ticks_msec() - int(asked[1]) > 4000
	_check(await _hold_tide(joined, 90.0), "drugi klient dołączył w czasie fali")
	_b.reset_enemy()
	await _wait(2.0)
	# śmierć w czasie fali
	_wake()
	_mark(5, 0.6)
	var t0 := Time.get_ticks_msec()
	await _hold_tide(func() -> bool: return Time.get_ticks_msec() - t0 > 4500, 12.0)
	_b.mode = _b.Mode.UP
	_b._hit(99999.0, true)
	_check(String(_b.surge_state) == "fall", "śmierć w czasie fali: woda opada")
	await _wait(2.5)
	_check(String(_b.surge_state) == "idle" and _hud._tide_boss() == null, "po śmierci: brak fali i paska HUD")
	var before: int = came[0]
	print("[LEECH-NET] host dead")
	_check(await _until(func() -> bool: return came[0] > before, 70.0), "trzeci klient dołączył po śmierci")
	await _wait(4.0)

func _client() -> void:
	_check(await _until(func() -> bool:
		_b = get_first_node_in_group("boss")
		return _b != null and _b._have_srv and _players.has_node(str(root.multiplayer.get_unique_id())), 30.0), "w grze, stan bossa odebrany")
	if _b == null:
		return
	_me = _players.get_node(str(root.multiplayer.get_unique_id()))
	_me.global_position = Vector2(430.0, _b.surf_y - 1.0) if _role == "stay" else Vector2(1000.0, DECK)
	match _role:
		"stay":
			await _stay()
		"tide":
			await _wait(1.0)
			_check(String(_b.surge_state) == "on" and float(_b.surge_level()) > 0.95 and _hud._tide_boss() != null, "dołączenie w czasie fali: woda wysoko (%s %.2f)" % [_b.surge_state, _b.surge_level()])
			await _wiped()
		"dead":
			await _wait(1.0)
			_check(int(_b.state) == int(_b.State.DEAD) and not _b.visible and bool(_b.view_info()["hidden"]) and _b._shape.disabled and is_zero_approx(float(_b.fx_state()[0])),
				"dołączenie po śmierci: bez ciała, kręgów i strefy trafień (widać %s)" % str(_b.visible))
			_check(_hud._tide_boss() == null, "dołączenie po śmierci: bez paska fali")

func _wiped() -> void:
	_check(await _until(func() -> bool: return int(_b.state) == int(_b.State.DORMANT), 110.0), "porażka doszła")
	await _wait(0.4)
	_check(float(_b.surge_level()) < 0.01 and _hud._tide_boss() == null, "porażka w czasie fali: woda i pasek znikają (%s)" % _b.surge_state)

func _stay() -> void:
	_me._invuln = 0.0
	for k in 2:
		_check(await _until(func() -> bool: return _step() == 1 + k, 40.0), "krok %d" % (1 + k))
		await _wait(0.6)
		_check(bool(_b._face_left) == (k == 0), "zwrot jak na serwerze: %s" % ("w lewo" if k == 0 else "w prawo"))
	await _until(func() -> bool: return _step() == 3, 10.0)
	_me.global_position = Vector2(MID - 20.0, _b.surf_y - 1.0)
	_me.velocity = Vector2.ZERO
	_check(await _until(func() -> bool: return int(_b.mode) == int(_b.Mode.GRAB) and _me.grabbed, 25.0), "schwytany u siebie")
	await _wait(0.4)
	_check(bool(_b._face_left) and _me.global_position.x < _b.global_position.x, "boss zwrócony do ofiary (ofiara %.0f px po lewej)" % (_b.global_position.x - _me.global_position.x))
	var seq := int(_b.view_info()["hit_seq"])
	_check(await _until(func() -> bool: return int(_b.view_info()["hit_seq"]) > seq, 3.0), "trafienie w chwycie: reakcja u klienta")
	await _until(func() -> bool: return int(_b.mode) == int(_b.Mode.SUB), 5.0)
	var last := float(_b.global_position.x) + float(_b._shift)
	var raw_last := float(_b.global_position.x)
	var raw := 0.0
	var worst := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 900:
		await process_frame
		var now := float(_b.global_position.x) + float(_b._shift)
		worst = maxf(worst, absf(now - last))
		last = now
		raw = maxf(raw, absf(_b.global_position.x - raw_last))
		raw_last = _b.global_position.x
	_check(worst <= 6.0 and raw > _b.SHIFT_STEP, "cofnięcie po uwolnieniu bez skoku obrazu (obraz najwyżej %.1f px na klatkę, pozycja %.1f)" % [worst, raw])
	_check(not _me.grabbed, "wolny po uwolnieniu")
	_me.global_position = Vector2(1000.0, DECK)
	_me.velocity = Vector2.ZERO
	await _wiped()
	_check(await _until(func() -> bool: return String(_b.surge_state) == "on", 20.0), "druga fala u klienta")
	_check(await _until(func() -> bool: return int(_b.state) == int(_b.State.DEAD), 20.0), "śmierć doszła")
	await _wait(float(_b.SURGE_FALL) + 0.8)
	_check(float(_b.surge_level()) < 0.01 and _hud._tide_boss() == null, "śmierć w czasie fali: woda i pasek znikają u klienta")
	await _wait(0.6)
	_check(not _b.visible, "po animacji śmierci ciała nie widać")
