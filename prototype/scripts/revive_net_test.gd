extends Node
## --revivenet, host i jeden klient, --nobot. Obie strony na zmianę ratują i przerywają próbę.
var failed := false

func _check(ok: bool, label: String) -> void:
	failed = failed or not ok
	print("[REVIVE-NET] %s %s" % ["PASS" if ok else "FAIL", label])

func _wait_for(condition: Callable, seconds := 7.0) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < until:
		if condition.call():
			return true
		await get_tree().physics_frame
	return false

func run() -> void:
	Profile.persist = false
	Scrap.persist = false
	if multiplayer.is_server():
		for enemy in get_tree().get_nodes_in_group("enemies"):
			enemy.set_physics_process(false)
	var ready := await _wait_for(func(): return get_tree().get_nodes_in_group("players").size() == 2, 40.0)
	if not ready:
		_check(false, "brak drugiego gracza")
		Audio.quit_game(1)
		return
	var me: Node2D
	var other: Node2D
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_multiplayer_authority():
			me = p
		else:
			other = p
	await get_tree().create_timer(1.0).timeout
	if not multiplayer.is_server():
		me.global_position = other.global_position + Vector2(9, 0)
	await get_tree().create_timer(0.6).timeout
	for host_down in [true, false]:
		if multiplayer.is_server() == host_down:
			me._go_down()
			_check(await _wait_for(func(): return me.revive_progress > 0.0), "widać postęp")
			_check(await _wait_for(func(): return me.revive_progress == 0.0 and me.dead), "przerwanie zeruje postęp")
			_check(await _wait_for(func(): return not me.dead), "wstanie po potwierdzeniu")
			_check(me.hp == me.REVIVE_HP, "zdrowie po ratowaniu")
		else:
			_check(await _wait_for(func(): return other.dead), "widać powalonego")
			var before := Profile.xp
			Input.action_press("interact")
			_check(await _wait_for(func(): return other.revive_progress >= 0.1), "pierwsza próba")
			Input.action_release("interact")
			_check(await _wait_for(func(): return other.revive_progress == 0.0), "anulowanie")
			await get_tree().create_timer(0.3).timeout
			_check(other.dead and Profile.xp == before, "bez nagrody za przerwanie")
			Input.action_press("interact")
			_check(await _wait_for(func(): return is_instance_valid(other) and not other.dead and Profile.xp > before), "serwer potwierdził drugą próbę")
			Input.action_release("interact")
			me._apply_revive_reward(me._revive_seq)
			_check(Profile.xp == before + Profile.XP_REVIVE, "jedna nagroda po powtórzeniu wyniku")
		await get_tree().create_timer(0.75).timeout
	var level := get_tree().get_first_node_in_group("level")
	var gate := ""                                      # wejście do zabicia deskami: pierwsze drzwi wyważone na starcie (1.2: brama hali stacji)
	for wd: Dictionary in level._wall_defs:
		if bool(wd.get("start_open", false)) and gate == "":
			gate = String(wd["name"])
	var spot := level.get_node_or_null("Nail_" + gate) as Node2D
	_check(spot != null, "na mapie jest otwór do zabicia deskami (%s)" % gate)
	if spot != null:
		me.global_position = spot.global_position + Vector2(-20, -1)
		me.velocity = Vector2.ZERO
		if multiplayer.is_server():
			Scrap.add_loot(4)
			level._planks_rpc.rpc(1, 0)
		_check(await _wait_for(func(): return level.plank_stock == 1 and Scrap.loot >= 4), "wspólna deska i złom")
		await get_tree().create_timer(0.5).timeout
		var stock := Scrap.loot
		Input.action_press("interact")
		if multiplayer.is_server():
			_check(await _wait_for(func(): return spot._workers.size() == 2, 1.8), "dwóch graczy przy tej samej desce")
		_check(await _wait_for(func(): return level.boards_of(gate) == 1), "przybito ostatnią deskę")
		await get_tree().create_timer(2.4).timeout
		_check(level.boards_of(gate) == 1 and Scrap.loot == stock and not spot._holding, "trzymanie nie wydaje złomu")
		Input.action_release("interact")
		await get_tree().create_timer(0.5).timeout
	if multiplayer.is_server():
		me._go_down()
		_check(await _wait_for(func(): return me.revive_progress > 0.0), "ratowanie przed rozłączeniem")
		_check(await _wait_for(func(): return get_tree().get_nodes_in_group("players").size() == 1), "klient rozłączony")
		_check(me.dead and me.revive_progress == 0.0, "rozłączenie zeruje postęp")
	else:
		_check(await _wait_for(func(): return other.dead), "ostatnie powalenie")
		Input.action_press("interact")
		_check(await _wait_for(func(): return other.revive_progress > 0.0), "rozłączenie w trakcie ratowania")
	print("[REVIVE-NET] ==== %s" % ("FAIL" if failed else "PASS"))
	Audio.quit_game(1 if failed else 0)
