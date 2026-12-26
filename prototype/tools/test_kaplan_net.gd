extends SceneTree
## Kapłan w sieci (raport Kaplan-AAA): trzy procesy ENet na z1_m1 bez bota.
##  - restart misji w krzyku, zapowiedzi i leczeniu: u klienta wszystko gaśnie w tej samej klatce i nie wraca;
##  - wezwanie (etap 2): klient widzi, że trafienia przygaszają dłonie, i dostaje zdarzenie przerwania;
##  - Kapłan-wędrowiec Dyrektora: restart zabiera klientowi także Trzoski, które wezwał;
##  - trzeci proces (`--late`) dołącza, gdy wezwani żyją: dostaje ich czuwających, z zastanym zdrowiem, bez udawanego trafienia, a kolejna fala
##    ich nie powiela. Do 1.7.1063 gryzły go niewidzialne. Potem widzi wezwanie, które trwa.
## Klient potwierdza sprawdzony krok kryptonimem „ackN” (`callsign`, replikowany), a host czeka na potwierdzenie zamiast na zegar
## (wzór: `test_leech_net.gd`). Uruchamia `test_net_session.sh`.

const WHO := "Kaplan1"
const ROAMER := "KaplanWedrowiec"
const MINIONS := 2                ## `summon.count` pierwszej i drugiej fali
const HURT := 5.0

var _failed := false
var _players: Node
var _me: Node
var _wolf := ""                    ## Trzosek z mapy: przeżywa restart, więc spóźniona wiązka miałaby do kogo iść

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[KAPLAN-NET] %s  %s" % ["PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 40.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= end:
			return false
		await physics_frame
	return true

func _find(who: String) -> Node2D:
	for n in get_nodes_in_group("enemies"):
		if String(n.name) == who and not n.is_queued_for_deletion():
			return n as Node2D
	return null

func _summoned(who: String) -> Array:
	return get_nodes_in_group("enemies").filter(func(n: Node) -> bool: return String(n.name).begins_with("PriestSpawn_%s_" % who) and n.get("alive") and not n.is_queued_for_deletion())

func _ack(n: int) -> void:
	_me.callsign = "ack%d" % n

## Czy któryś klient potwierdził krok `n` albo dalszy.
func _acked(n: int) -> bool:
	return _players.get_children().any(func(p: Node) -> bool: return p != _me and String(p.callsign).begins_with("ack") and int(String(p.callsign).substr(3)) >= n)

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	_players = current_scene.get_node("Players")
	var id := func() -> String: return str(root.multiplayer.get_unique_id())
	var joined := await _until(func() -> bool: return _players.get_child_count() >= 2 and _players.has_node(id.call()) and _find(WHO) != null, 60.0)
	_check(joined, "gracze i Kapłan na mapie")
	if joined:
		_me = _players.get_node(id.call())
		if "--late" in OS.get_cmdline_user_args():
			await _late()
		elif "--host" in OS.get_cmdline_user_args():
			await _host(_find(WHO))
		else:
			await _client(_find(WHO))
	print("[KAPLAN-NET] %s" % ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)

func _host(e: Node2D) -> void:
	var dir := root.get_node("Director")
	dir.set_process(false)
	_wolf = String(get_nodes_in_group("enemies").filter(func(n: Node) -> bool: return n.get("kind") == "trzosek" and n.get("alive"))[0].name)
	_check(await _until(_acked.bind(1), 60.0), "host: klient gotowy")
	# krzyk, leczenie i zapowiedź kolejnego krzyku naraz, aż klient je zobaczy
	var shown := [0]
	_check(await _until(func() -> bool:
		e.active = true
		e._beh.heal_t = 99.0
		e._sp = 1
		e.winding = true
		e._beh.tele_t = 0.5
		e._beh.tele_duration = 0.7
		if Time.get_ticks_msec() - int(shown[0]) > 250:
			shown[0] = Time.get_ticks_msec()
			_flood(e)
		return _acked(2)), "host: klient widzi krzyk, wiązki i zapowiedź")
	_flood(e)                                          # tuż przed restartem: u klienta nie może zagrać po nim
	e.visual_attack("ritual")
	e._net_timer = 0.0
	e._send_state(1.0)                                 # stan z zapowiedzią w tej samej klatce: idzie innym kanałem i dochodzi po restarcie
	e.reset_enemy()
	_check(await _until(_acked.bind(3)), "host: klient sprawdził restart")
	# wędrowiec Dyrektora wzywa Trzoski i znika przy restarcie
	var at: Vector2 = e.global_position + Vector2(60, 0)
	dir._spawn_roamer.rpc(ROAMER, "kaplan", at, at)
	_find(ROAMER)._beh.spawn_wave(at)
	_check(await _until(_acked.bind(4)), "host: klient widzi wezwanych wędrowca")
	dir.reset()
	_check(await _until(_acked.bind(5)), "host: klient sprawdził restart wędrowca")
	# wezwanie: dwa trafienia przygaszają dłonie, trzecie je przerywa
	_channel(e, 30.0)
	_check(await _until(func() -> bool:
		e.active = true
		if e._sp == 2 and e._beh.channel_hp - e.hp < 30.0:
			_shoot(e, 35.0)
		return _acked(6)), "host: klient widzi przygaszone wezwanie")
	_shoot(e, 60.0)
	_check(await _until(_acked.bind(7)) and e._sp == 0, "host: klient widzi przerwanie wezwania")
	# wezwani, których zastanie dołączający
	e.active = true
	e._beh.scream_cd = 999.0
	e._beh.summon_t = 999.0
	e._beh.heal_t = 999.0
	e._beh.spawn_wave(e.global_position + Vector2(24, 0))
	_hold_brood()
	_check(await _until(_acked.bind(8)), "host: klient widzi wezwanych")
	var waves := [false]
	_check(await _until(func() -> bool:
		_hold_brood()
		if _acked(9) and not waves[0]:
			waves[0] = true
			e._beh.spawn_wave(e.global_position + Vector2(48, 0))
		return _acked(10), 90.0), "host: dołączający sprawdził zastanych i następną falę (%d wezwanych)" % _summoned(WHO).size())
	_channel(e, 30.0)
	_check(await _until(_acked.bind(11)), "host: dołączający widzi trwające wezwanie")

func _channel(e: Node2D, sec: float) -> void:
	e.active = true
	e._beh.scream_cd = 999.0
	e._beh.heal_t = 999.0
	e._sp = 2
	e.winding = true
	e._beh.tele_t = sec
	e._beh.tele_duration = sec
	e._beh.channel_hp = e.hp
	e._beh.channel_hurt = 0

func _shoot(e: Node2D, amount: float) -> void:
	e.take_hit({"amount": amount, "dir": Vector2.RIGHT, "pos": e.global_position + Vector2(-4, -24), "shooter": 1, "type": "bullet"})

func _flood(e: Node2D) -> void:
	e._scream_fx.rpc()
	e._heal_fx.rpc(PackedStringArray([_wolf]))

## Wezwani stoją ranni i dalej rozsyłają stan, jak w grze.
func _hold_brood() -> void:
	for m in _summoned(WHO):
		m.set_physics_process(false)
		m.active = true
		m.hp = HURT
		m._send_state(1.0 / 60.0)

## Czy ten gracz usłyszał głos z rodziny `fam`.
func _spoke(fam: String) -> bool:
	return (root.get_node("Audio")._last_ms as Dictionary).has(fam)

## Czy zaśpiew jeszcze gra i nie cichnie.
func _chants(e: Node2D) -> bool:
	return root.get_node("Audio").owner_plays("kaplan_chant", e.get_instance_id())

func _busy(e: Node2D) -> Array:
	var info: Dictionary = e.view_info()
	return [(info["beams"] as PackedVector2Array).size() > 0, float(e._ring) > 0.0, bool(info["winding"]), float(info["tele"]) > 0.0]

func _client(e: Node2D) -> void:
	_ack(1)
	_check(await _until(func() -> bool: return not false in _busy(e)), "klient: widzi wiązkę, falę i krąg zapowiedzi")
	var n := int(e.view_info()["resets"])
	_ack(2)
	var turned := await _until(func() -> bool: return int(e.view_info()["resets"]) != n)
	var first := _busy(e)
	var later := [false, false, false, false]
	for i in 40:
		await physics_frame
		var now := _busy(e)
		for k in 4:
			later[k] = later[k] or now[k]
	_check(turned and not true in first and not true in later, "klient: po restarcie misji od razu bez wiązki, fali, gestu i kręgu %s i nic nie wraca %s" % [first, later])
	_ack(3)
	_check(await _until(func() -> bool: return _find(ROAMER) != null and _summoned(ROAMER).size() == MINIONS), "klient: widzi wędrowca z wezwanymi (%d)" % _summoned(ROAMER).size())
	_ack(4)
	_check(await _until(func() -> bool: return _find(ROAMER) == null and _summoned(ROAMER).is_empty(), 10.0), "klient: po restarcie bez wędrowca i jego wezwanych (%d)" % _summoned(ROAMER).size())
	var audio := root.get_node("Audio")
	audio._listener.global_position = e.global_position + Vector2(60, 0)      # gracz stoi przy wejściu, poza zasięgiem słyszenia; sprawdzamy sieć, nie odległość
	_ack(5)
	_check(await _until(func() -> bool: return _chants(e)), "klient: słyszy zaśpiew wezwania (%.0f px)" % audio._listener.global_position.distance_to(e.global_position))
	_check(await _until(func() -> bool:
		var info: Dictionary = e.view_info()
		return bool(info["winding"]) and info["motion_action"] == "summon" and float(info["channel_hurt"]) > 0.4), "klient: wezwanie przygasa od trafień (%.2f)" % float(e.view_info()["channel_hurt"]))
	_ack(6)
	_check(await _until(func() -> bool: return e.visual_attack_action == "summon_break") and await _until(func() -> bool: return not bool(e.view_info()["winding"])), "klient: dostaje zdarzenie przerwania, a zapowiedź gaśnie")
	_check(await _until(func() -> bool: return _spoke("kaplan_break") and not _chants(e), 3.0), "klient: słyszy złamany zaśpiew, a wezwanie milknie")
	_ack(7)
	_check(await _until(func() -> bool: return _summoned(WHO).size() == MINIONS), "klient: widzi wezwanych (%d)" % _summoned(WHO).size())
	_ack(8)
	await create_timer(1.0).timeout                    # potwierdzenie zdąży dojść przed wyjściem

func _late() -> void:
	var got := await _until(func() -> bool: return _summoned(WHO).size() >= MINIONS, 20.0)
	var asleep := _summoned(WHO).filter(func(m: Node) -> bool: return not m.active).size()
	var hit := 0
	for i in 45:                                       # ok. 15 paczek stanu
		for m in _summoned(WHO):
			hit += int(float(m._flash) > 0.0)
		await physics_frame
	var hp := _summoned(WHO).map(func(m: Node) -> float: return snappedf(float(m.hp), 0.1))
	_check(got and hp.size() == MINIONS and hp.all(func(h: float) -> bool: return is_equal_approx(h, HURT)), "dołączający: widzi wezwanych z zastanym zdrowiem (%s)" % str(hp))
	_check(asleep == 0 and hit == 0, "dołączający: czuwają od pierwszej klatki (śpi %d), bez udawanego trafienia (%d)" % [asleep, hit])
	_ack(9)
	var more := await _until(func() -> bool: return _summoned(WHO).size() > MINIONS, 20.0)
	for i in 20:
		await physics_frame
	var names := {}
	for m in _summoned(WHO):
		names[String(m.name).trim_prefix("PriestSpawn_%s_" % WHO)] = true
	_check(more and _summoned(WHO).size() == 2 * MINIONS and names.size() == 2 * MINIONS, "dołączający: następna fala bez powtórzeń (%s)" % str(names.keys()))
	_ack(10)
	var e := _find(WHO)
	_check(await _until(func() -> bool: return bool(e.view_info()["winding"]) and e.view_info()["motion_action"] == "summon"), "dołączający: widzi wezwanie, które trwa")
	_ack(11)
	await create_timer(1.0).timeout
