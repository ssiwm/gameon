extends SceneTree
## Kapłan w sieci (raport Kaplan-AAA): trzy procesy ENet na z1_m1 bez bota. Klient widzi restart misji w trakcie leczenia: wiązki i fala gasną
## razem z licznikiem restartów. Potem host wzywa Trzoski i rani je, aż wejdzie trzeci proces (`--late`): dołączający dostaje je wszystkie, z zastanym
## zdrowiem — do 1.7.1063 gryzły go niewidzialne. Uruchamia `test_net_session.sh`.

const WHO := "Kaplan1"
const MINIONS := 2                ## `summon.count` pierwszej fali
const HURT := 5.0

var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[KAPLAN-NET] %s  %s" % ["PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 30.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= end:
			return false
		await physics_frame
	return true

func _find() -> Node2D:
	for n in get_nodes_in_group("enemies"):
		if String(n.name) == WHO:
			return n as Node2D
	return null

func _summoned() -> Array:
	return get_nodes_in_group("enemies").filter(func(n: Node) -> bool: return String(n.name).begins_with("PriestSpawn_") and n.get("alive") and not n.is_queued_for_deletion())

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var late := "--late" in OS.get_cmdline_user_args()
	var players := current_scene.get_node("Players")
	var joined := await _until(func(): return is_instance_valid(players) and players.get_child_count() >= 2 and _find() != null, 40.0)
	_check(joined, "gracze i Kapłan na mapie")
	if joined:
		if late:
			await _late()
		elif "--host" in OS.get_cmdline_user_args():
			await _host(_find())
		else:
			await _client(_find())
	print("[KAPLAN-NET] %s" % ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)

func _host(e: Node2D) -> void:
	var came := [false]
	root.multiplayer.peer_connected.connect(func(_id: int) -> void: came[0] = true)
	root.get_node("Director").set_process(false)
	await create_timer(4.0).timeout                    # klient wczytuje mapę
	e.active = true
	e._beh.scream_cd = 99.0
	e._beh.summon_t = 99.0
	e._beh.heal_t = 99.0
	e._scream_fx.rpc()
	for i in 3:                                        # `_heal_fx` nie ma potwierdzenia odbioru
		e._heal_fx.rpc(PackedVector2Array([e.global_position + Vector2(30, 0)]))
		await physics_frame
	await create_timer(0.1).timeout
	e.reset_enemy()
	await create_timer(1.5).timeout
	e.active = true
	e._beh.scream_cd = 999.0
	e._beh.summon_t = 999.0
	e._beh.heal_t = 999.0
	e._beh.spawn_wave(e.global_position + Vector2(24, 0))
	for m in _summoned():
		m.set_physics_process(false)
		m.hp = HURT
	_check(_summoned().size() == MINIONS, "host: wezwał %d Trzoski" % _summoned().size())
	_check(await _until(func(): return came[0], 50.0), "host: trzeci gracz dołącza, gdy wezwani żyją")
	await create_timer(12.0).timeout

func _client(e: Node2D) -> void:
	var n := int(e.view_info().get("resets", -1))
	_check(await _until(func(): return not (e.view_info()["beams"] as PackedVector2Array).is_empty() and float(e._ring) > 0.0, 20.0), "klient: widzi wiązkę i falę")
	var from := Time.get_ticks_msec()
	var turned := await _until(func(): return int(e.view_info().get("resets", -1)) != n, 3.0)
	await physics_frame
	await physics_frame
	var after := Time.get_ticks_msec() - from
	_check(turned and after < 450 and (e.view_info()["beams"] as PackedVector2Array).is_empty() and float(e._ring) == 0.0,
		"klient: po restarcie misji bez wiązki i fali (po %d ms, fala %.2f)" % [after, float(e._ring)])
	_check(await _until(func(): return _summoned().size() == MINIONS, 10.0), "klient: widzi wezwanych (%d)" % _summoned().size())

func _late() -> void:
	var got := await _until(func(): return _summoned().size() >= MINIONS, 8.0)
	await create_timer(0.5).timeout
	var hp := _summoned().map(func(m: Node) -> float: return snappedf(float(m.get("hp")), 0.1))
	_check(got and _summoned().size() == MINIONS and hp.all(func(h: float) -> bool: return is_equal_approx(h, HURT)), "dołączający: widzi wezwanych z zastanym zdrowiem (%s)" % str(hp))
