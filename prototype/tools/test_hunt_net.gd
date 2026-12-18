extends SceneTree
## U1/U4: dwa procesy ENet na z1_m1 bez bota. Klient przerywa zamach na hosta.
## ST0.2: klient dostaje stan (`st`), cel wzroku i licznik przerwań (`bait_seq`) z `_sync`. ST1: także kulę (`hit_seq`) i spowolnienie
## (`slow`, bit 9 `state_bits`) w kontrakcie widoku — z nich klient rysuje sprężynę, ranę mazi i naparcie pod ogniem.

var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[HUNT-NET] %s  %s" % ["PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 30000
	while not condition.call():
		if Time.get_ticks_msec() >= deadline:
			return false
		await process_frame
	return true

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var noise := root.get_node("NoiseMgr")
	var hud := current_scene.get_node("UI/HUD")
	var players := current_scene.get_node("Players")
	var server := "--host" in OS.get_cmdline_user_args()
	var joined := await _until(func(): return players.get_child_count() == 2)
	_check(joined, "dwóch graczy")
	if joined:
		var st := current_scene.get_node("Level/Stalker")
		if server:
			await create_timer(1.0).timeout
			var host := players.get_node("1")
			noise.script_spike(92.0, host.global_position)
			await create_timer(1.5).timeout
			_check(not noise.hunting() and not current_scene.mission.stalker_woke, "przed celem cisza")
			st._emerge(host.global_position + Vector2(6, 0), 92.0)
			st._try_begin_windup()
			st._windup = 4.0
			st._windup_duration = 4.0
			st._windup_target = host
			st.winding = true
			_check(await _until(func(): return noise.lure_taken), "przyjęcie Q klienta")
			await create_timer(1.0).timeout
			for p in players.get_children():
				if p != host:
					var stats: Dictionary = current_scene.mission._stat(p)
					_check(stats.saves == 1 and stats.lures == 1 and st.baits == 1, "jeden ratunek, jedno przerwanie i jeden wabik")
			_check(st.bait_seq == 1 and st.st != st.St.WINDUP, "licznik przerwań w kontrakcie widoku i koniec zamachu (ST0.2)")
			st.take_hit({"pos": st.global_position + Vector2(0, -30), "dir": Vector2.LEFT})      # ST1: kula — klient dostaje `hit_seq` i spowolnienie
			_check(st.hit_seq == 1 and bool(st.view_info()["slow"]), "kula i spowolnienie u serwera (ST1)")
			await create_timer(0.5).timeout
			st._pass_t = 0.01
			await create_timer(2.0).timeout
			_check(not noise.hunting() and not noise.lure_taken, "odwrót kończy alarm")
		else:
			_check(await _until(func(): return noise.level > 70.0), "hałas z serwera")
			await create_timer(0.25).timeout
			_check(hud._noise_state.text != "HUNTED", "brak fałszywego alarmu")
			_check(await _until(func(): return st.winding and hud._noise_state.text == "HUNTED"), "alarm i zamach")
			_check(await _until(func(): return st.st == st.St.WINDUP and st.look.z > 0.5), "stan zamachu i cel wzroku z serwera (ST0.2)")
			var baited: int = st.bait_seq
			var me := players.get_node(str(root.multiplayer.get_unique_id()))
			me._try_overcharge()
			_check(await _until(func(): return noise.lure_taken and noise.stale_at(me.global_position) and noise.last_q_actor == "P2"), "przyjęcie i pamięć miejsca")
			_check(await _until(func(): return st.bait_seq == baited + 1 and st.st != st.St.WINDUP), "licznik przerwań +1 i koniec zamachu u klienta (ST0.2)")
			_check(await _until(func(): return st.hit_seq == 1 and bool(st.view_info()["slow"]) and int(st.view_info()["hit_seq"]) == 1),
				"kula i spowolnienie z serwera w kontrakcie widoku klienta (ST1)")
			_check(await _until(func(): return st.pass_state == st.Pass.LEAVE and not noise.lure_taken and hud._noise_state.text != "HUNTED"), "odwrót bez alarmu")
	print("[HUNT-NET] ==== %s ====" % ("FAIL" if _failed else "PASS"))
	root.get_node("Audio").quit_game(1 if _failed else 0)
