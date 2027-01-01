extends Node
## Testy rozgrywki uruchamiane flagami (`--missiontest`, `--ridetest`, `--leechtest`…, spis: CLAUDE.md i TESTS.md).
## Węzeł dziecko main.gd, tworzony przez dev_cmdline.gd tylko z taką flagą.

const MAIN := preload("res://scripts/main.gd")
const Hints := preload("res://scripts/hints.gd")
const RunLog := preload("res://scripts/run_log.gd")
const MISSION_SCRIPT := preload("res://scripts/mission.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const NavGraph := preload("res://scripts/nav.gd")

var main: MAIN

## Test weryfikujący, czy da się wygrać ciszą: podnosimy hałas do progu
## przebudzenia stalkera, potem NIE strzelamy i czekamy, aż zasnie (GDD §18).
## --stealthtest=DŁUGOŚĆ w sekundach (domyślnie 20).
func _stealth_test_loop(duration: float) -> void:
	var t := 0.0
	var fired := false
	var overcharged := false
	# Test mierzy SAMĄ pętlę ciszy ze stalkerem. Zwykli wrogowie budziliby się
	# od wstrzykniętego hałasu i robili walkę, a to test czego innego — usuwamy
	# ich. Punkty hałasu liczymy od startu (mapa nie ma stałych współrzędnych).
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("kind") != null:
			e.queue_free()
	var hp_start := _total_hp()
	var slept_at := -1.0
	var stalker := main.level.get_node_or_null("Stalker")
	var base: Vector2 = main.level.spawn_for(1)
	var noise_at := base + Vector2(340, 0)
	var q_at := base + Vector2(940, 0)
	while t < duration and is_inside_tree():
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		if fired and slept_at < 0.0 and stalker != null and not stalker.hunting():          # od 1.7.901 najpierw odchodzi, a zasypia dopiero w ukryciu
			slept_at = t
			print("[TEST] stealth: stalker gives up at t=%.1fs noise=%.0f" % [t, NoiseMgr.level])
		if not fired:
			NoiseMgr.add_noise(70.0, noise_at)
			fired = true
			print("[TEST] stealth: injected 70 at x=%.0f, waiting for silence" % noise_at.x)
		elif not overcharged and t >= 3.0:
			var ok := NoiseMgr.use_overcharge(q_at)
			overcharged = true
			print("[TEST] overcharge accepted=%s charges=%d target=x=%.0f" % [str(ok), NoiseMgr.overcharge_charges, q_at.x])
	print("[TEST] stealth result: slept=%s hp_lost=%d (PASS = odpuścił i 0 HP straty)" % [
		"t=%.1fs" % slept_at if slept_at >= 0.0 else "NIE", hp_start - _total_hp()])

func _total_hp() -> int:
	var sum := 0
	for c in main._players.get_children():
		sum += c.hp
	return sum

## Test wipe (GDD §4): po DELAY s zabija jednego wroga i kładzie wszystkich
## graczy (także klientów — przez deliver_hit), potem sprawdza, czy po
## WIPE_DELAY misja wraca do stanu startowego. --wipetest[=DELAY]
func _wipe_test(delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if not multiplayer.is_server():
		return
	var victim := main.level.get_node_or_null("Trzosek1")
	if victim != null:
		victim.take_bullet(victim.global_position + Vector2(-10, 0), 999.0)
	NoiseMgr.add_noise(50.0, Vector2(400, 200))
	for c in main._players.get_children():
		c.deliver_hit(99, c.global_position, "test")
	await _until(func() -> bool: return main.wipe_left > 0.0)          # klient pada w swojej grze, host widzi to po drodze sieciowej w obie strony
	print("[TEST] wipe: all_down=%s wipe_left=%.1f trzosek1_alive=%s noise=%.0f" % [
		str(main._all_down()), main.wipe_left, str(victim.alive if victim else null), NoiseMgr.level])
	var fell: int = main.mission.downs
	await _until(func() -> bool: return main.wipe_left <= 0.0, MAIN.WIPE_DELAY + 1.0)
	await _until(func() -> bool: return main._players.get_children().all(func(c: Node) -> bool: return not c.dead))
	await get_tree().create_timer(0.3).timeout
	var states := []
	for c in main._players.get_children():
		states.append("%s hp=%d dead=%s" % [c.name, c.hp, str(c.dead)])
	print("[TEST] after restart: %s | trzosek1_alive=%s noise=%.0f charges=%d attempt=%d" % [
		", ".join(states), str(victim.alive if victim else null), NoiseMgr.level, NoiseMgr.overcharge_charges,
		main.mission.attempts])
	# klient wstaje u serwera chwilę po starcie nowej próby (mission.gd _reset_downs): bez dodatkowego upadku i bez podniesienia
	var raised := 0
	for st: Dictionary in main.mission.player_stats.values():
		raised += int(st["revived"])
	print("[TEST] restart po wipe: %s (upadki %d → %d, podniesienia %d)" % ["PASS" if main.mission.downs == fell and raised == 0 else "FAIL",
		fell, main.mission.downs, raised])

## Czeka na warunek najwyżej `seconds`; gdy się nie spełni, wynik testu pokaże stan z tej chwili.
func _until(what: Callable, seconds := 3.0) -> void:
	for i in int(seconds / 0.05):
		if what.call():
			return
		await get_tree().create_timer(0.05).timeout

## Test pętli misji: niszczy gniazda, sprawdza otwarcie ekstrakcji i bonus Q,
## przenosi ludzi (tylko hosta — jego autorytet) do flary, czeka na sukces,
## potem nowa misja [Enter] symulowana wprost. --missiontest
## Test pętli misji: gniazda → Żyła → ekstrakcja → sukces → nowa misja.
## Ludzi (tylko hosta — jego autorytet) przenosi do flary. --missiontest
func _mission_test() -> void:
	const PH := ["OBJECTIVE", "BOSS", "EXTRACT", "SUCCESS"]
	await get_tree().create_timer(2.0).timeout
	if not multiplayer.is_server():
		return
	var boss := get_tree().get_first_node_in_group("boss")
	if boss != null:
		boss.take_bullet(boss.global_position + Vector2(-20, 0), 50.0)
		print("[TEST] mission: strzał w śpiącą Żyłę -> hp=%.0f (oczekiwane %.0f, nietykalna)" % [boss.hp, boss.BASE_HP])
	var kp: Node2D = main._players.get_node_or_null("1")
	if kp != null:
		Profile.server_award_kill(int(kp.player_id), "trzosek")      # dziennik sesji: zabójstwo człowieka → players[id].kinds i xp_kills (PROGRESSION_PLAN.md P0.3)
	var q_before := NoiseMgr.overcharge_charges
	for n in get_tree().get_nodes_in_group("nests"):
		n.take_bullet(n.global_position + Vector2(-10, 0), 999.0)
	await get_tree().create_timer(0.3).timeout
	print("[TEST] mission: faza=%s nests_left=%d q=%d->%d" % [PH[main.mission.phase], main.mission.nests_left, q_before, NoiseMgr.overcharge_charges])
	if boss != null and kp != null and not main.level.vein_arena.is_empty():
		kp.global_position = main.level.vein_entry(0)       # hala Żyły (VEIN_PLAN.md E1): walka rusza dopiero z wejściem człowieka
		kp.velocity = Vector2.ZERO
	if boss != null:
		await get_tree().create_timer(3.5).timeout
		var brood := main.level.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Brood"))
		print("[TEST] mission: Żyła hp=%.0f/%.0f potomstwo=%d" % [boss.hp, boss.max_hp, brood.size()])
		if boss.has_method("_hittable") and not boss._hittable():
			boss.move = boss.Move.UP                  # E2: pod podłogą nietrafialna — test zabija ją wynurzoną
			boss.sink = 0.0
		boss.take_bullet(boss.global_position + Vector2(-20, 0), 1.0e9)
		await get_tree().create_timer(0.3).timeout
		var alive_brood := brood.filter(func(n: Node) -> bool: return is_instance_valid(n) and n.alive)
		print("[TEST] mission: po śmierci Żyły faza=%s exit=%s żywe_potomstwo=%d" % [PH[main.mission.phase], main.mission.exit_pos, alive_brood.size()])
	for c in main._players.get_children():
		if not c.is_bot:
			c.global_position = main.mission.exit_pos
	await get_tree().create_timer(main.mission.EXTRACT_TIME + 0.6).timeout
	print("[TEST] mission: faza=%s progress=%.2f time=%.1f downs=%d attempts=%d noise=%.0f" % [
		PH[main.mission.phase], main.mission.extract_progress, main.mission.elapsed, main.mission.downs, main.mission.attempts, NoiseMgr.level])
	main._restart_mission(true)
	await get_tree().create_timer(0.5).timeout
	var alive := 0
	for n in get_tree().get_nodes_in_group("nests"):
		alive += 1 if n.alive else 0
	var left_brood := main.level.get_children().filter(func(n: Node) -> bool: return n.name.begins_with("Brood") and not n.is_queued_for_deletion()).size()
	print("[TEST] mission restart: faza=%s nests_alive=%d attempts=%d Żyła=%s hp=%.0f potomstwo=%d" % [
		PH[main.mission.phase], alive, main.mission.attempts, ["śpi", "czuwa", "martwa"][boss.state] if boss else "-", boss.hp if boss else 0.0, left_brood])

## Symulacja długości walki z Pijawką (--host --mission=z1_b1 --leechsim=CELNOŚĆ,DPS --autoquit=N): nieśmiertelny gracz-przynęta stoi w wodzie przy bossie
## i zadaje DPS × celność tylko wtedy, gdy boss jest wynurzony, oraz w świetle flary (rzucanej co 20 s; liczy się 40%). Czas gry przyspieszony ×4.
## Zwraca czas do śmierci bossa w sekundach gry — to „sufit” dla gracza, który nie ginie i nie marnuje czasu; typowa gra trwa dłużej.
func _leech_sim(acc: float, dps: float) -> void:
	await get_tree().create_timer(1.0).timeout
	Engine.time_scale = 4.0
	var p: Node2D = main._players.get_node_or_null("1")
	for pc in main._players.get_children():
		if pc.is_bot:
			pc.set_physics_process(false)
			pc.global_position = Vector2(100.0, 400.0)
	var lc: Node2D = get_tree().get_first_node_in_group("boss")
	main.mission._start_boss()
	await get_tree().create_timer(0.5).timeout
	var t := 0.0
	var surfaced_t := 0.0
	var lit_t := 0.0
	var ambushes := 0
	var prev_mode: int = lc.mode
	var flare_t := 0.0
	var rate := dps * acc
	while lc.state != lc.State.DEAD and t < 900.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		p.hp = 3
		p.dead = false
		p._invuln = 1.0
		if lc.mode == lc.Mode.SUB or lc.mode == lc.Mode.WIND:
			p.global_position = Vector2(clampf(lc.global_position.x + 20.0, lc.pool_x0 + 40.0, lc.pool_x1 - 40.0), lc.surf_y)
			p.velocity = Vector2.ZERO
		flare_t -= dt
		if flare_t <= 0.0:
			flare_t = 20.0
			main.level.spawn_flare(Vector2(lc.global_position.x + 10.0, lc.surf_y - 30.0), Vector2.ZERO)
		if lc.mode == lc.Mode.UP or lc.mode == lc.Mode.GRAB:
			surfaced_t += dt
			lc.take_hit({"amount": rate * dt, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
		elif lc.revealed:
			lit_t += dt
			lc.take_hit({"amount": rate * dt, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
		if lc.mode == lc.Mode.UP and prev_mode != lc.Mode.UP and prev_mode != lc.Mode.GRAB:
			ambushes += 1
		prev_mode = lc.mode
	Engine.time_scale = 1.0
	print("[LEECH-SIM] celność %.2f, DPS %.0f (%.0f efektywnie): Pijawka %s po %.0f s gry (%.1f min); okna wynurzenia %.0f s (%d), w świetle %.0f s, faza końcowa %d, HP bossa %.0f" % [
		acc, dps, rate, "ginie" if lc.state == lc.State.DEAD else "NIE ginie", t, t / 60.0, surfaced_t, ambushes, lit_t, lc.phase, lc.max_hp])
	Audio.quit_game()

## Czas w bieżącym stanie fali przypływu bossa (test).
func _surge_t_check(b: Node) -> float:
	return float(b._surge_t)

## Test bossa B1 (--host --mission=z1_b1 --leechtest): zanurzona Pijawka dostaje 5% obrażeń, w świetle flary 100%, zasadzka rani gracza
## stojącego w wodzie, a stojący na kładce jest bezpieczny; fazy HP, śmierć → ekstrakcja → sukces; skrzynka z flarami.
func _leech_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[LEECH-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = main._players.get_node_or_null("1")
	var bot: Node2D = null
	for pc in main._players.get_children():
		if pc.is_bot and not pc.is_queued_for_deletion():
			bot = pc
	if bot != null:
		bot.set_physics_process(false)
		bot.global_position = Vector2(100.0, 400.0)
	var lc: Node2D = get_tree().get_first_node_in_group("boss")
	check.call("start: mapa B1, cel boss, Pijawka śpi (stan %d), basen %.0f–%.0f px" % [lc.state, lc.pool_x0, lc.pool_x1],
		main.level.map_id == "z1_b1" and main.mission.kind == "boss" and lc != null and lc.state == lc.State.DORMANT and lc.pool_x1 > lc.pool_x0)
	NoiseMgr.script_spike(75.0, p.global_position)
	NoiseMgr.use_overcharge(p.global_position, p)
	await get_tree().create_timer(0.35).timeout
	check.call("B1: sam hałas i Q nie ogłaszają pościgu ani przyjęcia wabika",
		main.get_node("UI/HUD")._noise_state.text != "HUNTED" and not Msg.has("hud.lured") and not Msg.has("hud.noise.lured")
		and not main.mission.stalker_woke and int(main.mission._stat(p)["lures"]) == 0)
	NoiseMgr.reset_mission()
	var surf: float = lc.surf_y
	# stoimy daleko od basenu, więc walka rusza dopiero po czasie / zbliżeniu — wymuszamy start
	main.mission._start_boss()
	await get_tree().create_timer(0.3).timeout
	check.call("walka: Pijawka obudzona, faza BOSS, HP %.0f (≥ %.0f)" % [lc.hp, lc.BASE_HP], lc.state == lc.State.AWAKE and main.mission.phase == MISSION_SCRIPT.Phase.BOSS and lc.hp >= lc.BASE_HP)
	var bs: Dictionary = main.mission.boss_state()
	check.call("dziennik: stan bossa do mission_end %s" % str(bs), bs.get("kind", "") == "leech" and int(bs.get("hp", -1)) == roundi(lc.hp)
		and int(bs.get("max_hp", -1)) == roundi(lc.max_hp) and int(bs.get("phase", 0)) == 1)
	# Trzoski od fazy 1 (1.7.68): po pierwszym odliczeniu pojawiają się z brzegów; potem je usuwamy, żeby nie psuły pomiarów
	lc._minion_t = 0.05
	await get_tree().create_timer(0.6).timeout
	var early_minions := main.level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("LeechSpawn") and not n.is_queued_for_deletion())
	check.call("faza 1: Trzoski z brzegów już w fazie 1 (%d, co %.0f s, maks. %d)" % [early_minions.size(), lc.MINION_EVERY[0], lc.MINION_MAX[0]], early_minions.size() >= 2 and lc.MINION_EVERY[0] > 0.0)
	for mn in early_minions:
		mn.queue_free()
	lc._minions.clear()
	lc._minion_t = 99999.0
	# obrażenia: zanurzona w ciemności 5%, w świetle flary 100%
	lc.position.x = 69.0 * 16.0
	lc.mode = lc.Mode.SUB
	lc.revealed = false
	var h0: float = lc.hp
	var r1: Dictionary = lc.take_hit({"amount": 100.0, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
	var dealt_dark: float = h0 - lc.hp
	main.level.spawn_flare(lc.global_position + Vector2(10.0, -30.0), Vector2.ZERO)
	await get_tree().create_timer(1.2).timeout
	var h1: float = lc.hp
	var r_lit: Dictionary = lc.take_hit({"amount": 100.0, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
	var dealt_lit: float = h1 - lc.hp
	var lit_revealed: bool = lc.revealed
	lc.mode = lc.Mode.UP                                       # wynurzona: pełne obrażenia
	var h2: float = lc.hp
	lc.take_hit({"amount": 100.0, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
	var dealt_up: float = h2 - lc.hp
	lc.mode = lc.Mode.SUB
	check.call("obrażenia: ciemność %.1f (5%%), cień w świetle flary %.1f (40%%), wynurzona %.1f (100%%), cień ujawniony=%s" % [dealt_dark, dealt_lit, dealt_up, str(lit_revealed)],
		is_equal_approx(dealt_dark, 5.0) and is_equal_approx(dealt_lit, 40.0) and is_equal_approx(dealt_up, 100.0) and lit_revealed)
	check.call("materiał trafienia: ciemna woda plusk (%d), oświetlony cień ciało (%d), nigdy drewno" % [int(r1["mat"]), int(r_lit["mat"])],
		int(r1["mat"]) == Arsenal.Mat.WATER and int(r_lit["mat"]) == Arsenal.Mat.FLESH)
	# zasadzka i chwyt: gracz stoi w wodzie obok Pijawki — zapowiedź, wynurzenie, chwyt
	var ambush := func() -> Dictionary:
		lc.hp = lc.max_hp
		lc.mode = lc.Mode.SUB
		lc._cd = 0.0
		lc._grab_dmg = 0.0
		if p.dead:
			p.dead = false
		p.hp = 3
		p._invuln = 0.0
		lc.position.x = 69.0 * 16.0
		p.global_position = Vector2(lc.global_position.x + 20.0, surf)
		p.velocity = Vector2.ZERO
		var saw_wind := false
		var grabbed_ok := false
		for i in 45:
			await get_tree().create_timer(0.1).timeout
			saw_wind = saw_wind or lc.mode == lc.Mode.WIND
			if lc.mode == lc.Mode.GRAB:
				grabbed_ok = true
				break
		return {"wind": saw_wind, "grab": grabbed_ok}
	var r: Dictionary = await ambush.call()
	var pinned_x: float = p.global_position.x
	await get_tree().create_timer(0.5).timeout
	check.call("zasadzka: zapowiedź=%s, chwyt=%s (ofiara id %d), HP gracza %d, przypięty w miejscu (dx %.1f)" % [str(r["wind"]), str(r["grab"]), lc.grab_victim_id, p.hp, absf(p.global_position.x - pinned_x)],
		bool(r["wind"]) and bool(r["grab"]) and lc.grab_victim_id == p.player_id and p.grabbed and p.hp < 3 and absf(p.global_position.x - pinned_x) < 2.0)
	# QTE: drużyna zadaje 6% maks. HP w oknie → Pijawka puszcza, ofiara żyje
	var hit_before: float = lc.hp
	lc.take_hit({"amount": lc.max_hp * 0.07, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0})
	await get_tree().create_timer(0.4).timeout
	check.call("QTE udane: 7%% HP zadane → Pijawka puściła (tryb %d), gracz wolny=%s i żyje (HP %d)" % [lc.mode, str(not p.grabbed), p.hp], lc.mode == lc.Mode.SUB and not p.grabbed and not p.dead and p.hp > 0 and lc.grab_victim_id == 0)
	# QTE nieudane: bez obrażeń okno mija i ofiara trafia pod wodę (down)
	r = await ambush.call()
	await get_tree().create_timer(lc.GRAB_TIME + 0.8).timeout
	check.call("QTE nieudane: po %.0f s ofiara wciągnięta pod wodę (down=%s), Pijawka wolna (id %d, tryb %d)" % [lc.GRAB_TIME, str(p.dead), lc.grab_victim_id, lc.mode], bool(r["grab"]) and p.dead and not p.grabbed and lc.grab_victim_id == 0 and lc.mode == lc.Mode.SUB)
	# cios chwyconego liczy się podwójnie: 3,5% maks. HP z maczety = 7% → uwolnienie
	p.dead = false
	r = await ambush.call()
	lc.take_hit({"amount": lc.max_hp * 0.035, "pos": lc.global_position, "dir": Vector2.RIGHT, "w": 0, "type": "melee", "shooter": p.player_id})
	await get_tree().create_timer(0.4).timeout
	check.call("QTE: cios chwyconego (maczeta) liczy się podwójnie — uwolniony=%s" % str(not p.grabbed), bool(r["grab"]) and not p.grabbed and lc.mode == lc.Mode.SUB)
	p.dead = false
	p.hp = 3
	# kładka: gracz nad wodą jest poza zasięgiem
	await get_tree().create_timer(2.5).timeout
	p.hp = 3
	p.global_position = Vector2(66.0 * 16.0, 27.0 * 16.0 - 1.0)     # kładka B (rząd 27), cztery kafle nad wodą
	p.velocity = Vector2.ZERO
	lc._cd = 0.0
	await get_tree().create_timer(4.0).timeout
	check.call("wysoka kładka (64 px): gracz nad wodą nietknięty w fazie 1 (HP %d), Pijawka nie wynurza się pod nim (tryb %d)" % [p.hp, lc.mode], p.hp == 3 and lc.mode == lc.Mode.SUB)
	# 1.7.68: niska kładka (32 px nad wodą) i brzeg przy basenie są już w zasięgu zasadzki
	var bitten := func(pos: Vector2) -> bool:
		lc.mode = lc.Mode.SUB
		lc._cd = 0.0
		lc.hp = lc.max_hp
		p.dead = false
		p.hp = 3
		p._invuln = 0.0
		p.grabbed = false
		lc.position.x = clampf(pos.x, lc.pool_x0, lc.pool_x1)
		p.global_position = pos
		p.velocity = Vector2.ZERO
		var hit := false
		for i in 50:
			await get_tree().create_timer(0.1).timeout
			if p.hp < 3 or p.dead:
				hit = true
				break
		lc._release(true) if lc.mode == lc.Mode.GRAB else null
		lc.mode = lc.Mode.SUB
		return hit
	var low_hit: bool = await bitten.call(Vector2(69.0 * 16.0, surf - 32.0))
	await get_tree().create_timer(1.5).timeout
	var shore_hit: bool = await bitten.call(Vector2(lc.pool_x0 - 30.0, surf))
	await get_tree().create_timer(1.5).timeout
	var far_shore: bool = await bitten.call(Vector2(lc.pool_x0 - 120.0, surf))
	check.call("zasięg zasadzki: niska kładka (32 px) ugryziona=%s, brzeg tuż przy basenie ugryziony=%s, dalszy brzeg (120 px) bezpieczny w fazie 1=%s" % [str(low_hit), str(shore_hit), str(not far_shore)], low_hit and shore_hit and not far_shore)
	# odpoczynek od brzegu (opinia testera 2026-10-29): po zasadzce z brzegu Pijawka nie parkuje przy nim, tylko odpływa na środek
	lc._shore_rest = 0.0
	await get_tree().create_timer(1.5).timeout
	var first_bite: bool = await bitten.call(Vector2(lc.pool_x0 - 30.0, surf))
	await get_tree().create_timer(float(lc.UP_TIME[0]) + 0.2).timeout
	p.hp = 3
	p.dead = false
	p._invuln = 0.0
	p.global_position = Vector2(lc.pool_x0 - 30.0, surf)
	p.velocity = Vector2.ZERO
	lc._cd = 0.0
	await get_tree().create_timer(2.0).timeout
	var mid: float = 0.5 * (lc.pool_x0 + lc.pool_x1)
	check.call("po zasadzce z brzegu odpoczynek: gracz na brzegu nietknięty (HP %d), Pijawka odpływa ku środkowi (%.0f px od brzegu, środek %.0f px)" % [p.hp, lc.global_position.x - lc.pool_x0, mid - lc.pool_x0],
		first_bite and p.hp == 3 and not p.dead and lc.global_position.x - lc.pool_x0 > 40.0)
	# …ale drugi punkt zasadzki (faza 3) przy krawędzi gryzie na brzegu także w czasie odpoczynku (decyzja autora 2026-12-23)
	p.hp = 3
	p._invuln = 0.0
	p.global_position = Vector2(lc.pool_x0 - 30.0, surf)
	lc._shore_rest = lc.SHORE_REST
	lc.global_position.x = mid
	lc.mode = lc.Mode.WIND
	lc.second_x = lc.pool_x0
	lc._surface()
	check.call("odpoczynek od brzegu: drugi punkt zasadzki przy krawędzi gryzie gracza na brzegu, bez chwytu (HP %d, tryb %d)" % [p.hp, lc.mode], p.hp == 2 and lc.mode == lc.Mode.UP)
	lc._set_hitbox(false)
	lc.mode = lc.Mode.SUB
	lc._shore_rest = 0.0
	p.hp = 3
	p.dead = false
	p.grabbed = false
	lc.grab_victim_id = 0
	lc._grab_victim = null
	# fala przypływu dopiero od fazy 2: w fazie 1 mimo „gotowego” odliczania stan zostaje idle
	lc._surge_cd = 0.0
	await get_tree().create_timer(1.0).timeout
	check.call("fala przypływu: w fazie 1 jej nie ma (stan %s)" % lc.surge_state, lc.surge_state == "idle" and lc.phase == 1)
	lc._surge_cd = 99999.0
	# regeneracja w ciemności: bez flar zanurzona Pijawka leczy ~1,5% maks. HP/s (do progu fazy), w świetle nie
	for fl in get_tree().get_nodes_in_group("flares"):
		fl.queue_free()
	await get_tree().create_timer(0.3).timeout
	lc.mode = lc.Mode.SUB
	lc._cd = 99.0
	lc.revealed = false
	p.global_position = Vector2(100.0, 400.0)
	lc.hp = lc.max_hp * 0.5
	var reg0: float = lc.hp
	await get_tree().create_timer(3.0).timeout
	var reg_gain: float = lc.hp - reg0
	check.call("regeneracja: zanurzona w ciemności +%.0f HP w 3 s (≈ %.0f oczekiwane)" % [reg_gain, lc.max_hp * lc.REGEN_FRAC * 3.0], reg_gain > lc.max_hp * lc.REGEN_FRAC * 3.0 * 0.6 and reg_gain < lc.max_hp * lc.REGEN_FRAC * 3.0 * 1.4)
	# flara w wodzie gaśnie po 8 s, na brzegu trwa dalej
	main.level.spawn_flare(Vector2(60.0 * 16.0, surf - 30.0), Vector2.ZERO)
	main.level.spawn_flare(Vector2(8.0 * 16.0, surf - 30.0), Vector2.ZERO)
	await get_tree().create_timer(1.5).timeout
	var flares_now := get_tree().get_nodes_in_group("flares")
	var water_life := -1.0
	var shore_life := -1.0
	for fl in flares_now:
		if fl.global_position.x > lc.pool_x0:
			water_life = fl.life
		else:
			shore_life = fl.life
	check.call("flara w wodzie dopala się ≤ 8 s (zostało %.1f), na brzegu jak dawniej (%.1f)" % [water_life, shore_life], water_life > 0.0 and water_life <= 7.0 and shore_life > 20.0)
	for fl in get_tree().get_nodes_in_group("flares"):
		fl.queue_free()
	lc.hp = lc.max_hp
	# fazy HP: faza 2 dosyła Trzoski z brzegów, faza 3 — krzyk (Uwaga na maksimum), kolejne Trzoski i podwójna zasadzka
	var spawns_now := func() -> Array: return main.level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("LeechSpawn") and not n.is_queued_for_deletion())
	lc._hit(lc.max_hp * 0.40, true)
	var ph2: int = lc.phase
	await get_tree().create_timer(0.5).timeout
	var minions2: int = spawns_now.call().size()
	for mn in spawns_now.call():
		mn.set_physics_process(false)                      # test: Trzoski nie biegają (nie przeszkadzają w pomiarach)
		mn.set_process(false)
	NoiseMgr.level = 10.0
	lc._hit(lc.max_hp * 0.30, true)
	var ph3: int = lc.phase
	await get_tree().create_timer(0.5).timeout
	var minions3: int = spawns_now.call().size()
	check.call("fazy: po -40%% HP faza %d (Trzoski z brzegów: %d), po -70%% HP faza %d (krzyk: Uwaga %.0f, Trzoski łącznie %d)" % [ph2, minions2, ph3, NoiseMgr.level, minions3],
		ph2 == 2 and minions2 >= 2 and ph3 == 3 and NoiseMgr.level >= NoiseMgr.MAX_LEVEL - 1.0 and minions3 >= minions2 + 3)
	# punkt kontrolny fazy (GATE0_PLAN.md E4 K1): każde wejście w fazę 2 / 3 zapisuje go; wipe wraca na start mapy, nie do pełnego HP
	check.call("punkt kontrolny fazy: zapisany po fazie %d (wipe = punkt kontrolny %s, pozycje: start mapy %s)" % [main.mission._cp_phase, str(main.mission.has_checkpoint()), str(main.mission._checkpoint.values())],
		main.mission._cp_phase == 3 and main.mission.has_checkpoint() and main.mission._checkpoint.values().all(func(v: Vector2) -> bool: return v == Vector2.INF))
	for mn in spawns_now.call():
		mn.set_physics_process(false)
		mn.set_process(false)
	lc._surge_cd = 99999.0                                  # fala przypływu badana osobno niżej
	# plucie kwasem (faza 2+): gracz na wysokiej kładce, poza zasięgiem zasadzki, dostaje kwasem
	p.dead = false
	p.hp = 3
	p._invuln = 0.0
	p.grabbed = false
	lc.mode = lc.Mode.SUB
	lc._cd = 0.0
	lc.hp = lc.max_hp * 0.30
	lc.position.x = 69.0 * 16.0
	p.global_position = Vector2(66.0 * 16.0, 27.0 * 16.0 - 1.0)
	p.velocity = Vector2.ZERO
	var saw_acid := false
	var saw_spit_wind := false
	var mark_at := Vector2.INF
	for i in 70:
		await get_tree().create_timer(0.1).timeout
		saw_acid = saw_acid or get_tree().get_nodes_in_group("acid").size() > 0
		if lc.mode == lc.Mode.WIND and lc._spit_pending:
			saw_spit_wind = true
			mark_at = lc.spit_mark
		if p.hp < 3:
			break
	check.call("plucie kwasem: gracz na wysokiej kładce w fazie %d — zapowiedź=%s, pocisk=%s, trafiony (HP %d)" % [lc.phase, str(saw_spit_wind), str(saw_acid), p.hp], saw_spit_wind and saw_acid and p.hp < 3)
	check.call("znacznik plucia: zapowiedź ma znacznik pod graczem na kładce (%s, gracz %s)" % [str(mark_at), str(p.global_position)],
		mark_at != Vector2.INF and absf(mark_at.x - p.global_position.x) < 2.0 and absf(mark_at.y - (p.global_position.y + 1.0)) < 2.0)
	await get_tree().create_timer(1.5).timeout
	check.call("znacznik plucia: gaśnie po rozbryzgu", lc.spit_mark == Vector2.INF)
	# kto zejdzie ze znacznika, ten unika: cel ustalony na początku zapowiedzi, bez wyprzedzania
	p.dead = false
	p.hp = 3
	p._invuln = 0.0
	lc.mode = lc.Mode.SUB
	lc._cd = 0.0
	lc._begin_spit(p, 0.3)
	var dodge_mark: Vector2 = lc.spit_mark
	p.global_position += Vector2(48.0, 0.0)
	p.velocity = Vector2.ZERO
	var dodge_danger: float = p.brain._spit_danger_x()
	await get_tree().create_timer(2.0).timeout
	check.call("znacznik plucia: zejście 48 px ze znacznika ratuje przed kwasem (HP %d)" % p.hp, p.hp == 3 and dodge_mark != Vector2.INF and dodge_danger == INF)
	p.global_position -= Vector2(48.0, 0.0)
	lc.mode = lc.Mode.SUB
	lc._begin_spit(p, 5.0)
	check.call("znacznik plucia: bot widzi zagrożenie na znaczniku Pijawki", p.brain._spit_danger_x() == lc.spit_mark.x)
	var sent: Vector2 = lc.spit_mark
	lc._sync(lc.state, lc.hp, lc.max_hp, lc.mode, lc.revealed, lc.phase, lc.global_position.x, -1, 0.0, 0.0, -1.0, Vector2(12.0, 34.0))
	check.call("znacznik plucia: stan przychodzi do klienta w _sync", lc.spit_mark == Vector2(12.0, 34.0))
	lc.spit_mark = sent
	lc._spit_pending = false
	lc._clear_spit_mark()
	lc.mode = lc.Mode.SUB
	# furia: faza 3 poniżej 15% HP
	lc.hp = lc.max_hp * 0.10
	lc.mode = lc.Mode.SUB
	await get_tree().create_timer(0.4).timeout
	check.call("furia: faza 3 poniżej %.0f%% HP (HP %.0f) — aktywna=%s" % [lc.FURY_HP_FRAC * 100.0, lc.hp, str(lc._fury_on)], lc._fury() and lc._fury_on)
	lc.hp = lc.max_hp * 0.30
	lc._fury_on = false
	p.dead = false
	p.hp = 3
	for ac in get_tree().get_nodes_in_group("acid"):
		ac.queue_free()
	# faza 3: podwójna zasadzka — drugi punkt zapowiedzi (kręgi) w innym miejscu basenu
	lc.mode = lc.Mode.SUB
	lc._cd = 0.0
	lc.position.x = 69.0 * 16.0
	p.dead = false
	p.hp = 3
	p._invuln = 0.0
	p.global_position = Vector2(lc.global_position.x + 20.0, surf)
	p.velocity = Vector2.ZERO
	var saw_second := -1.0
	for i in 40:
		await get_tree().create_timer(0.1).timeout
		if lc.mode == lc.Mode.WIND and lc.second_x >= 0.0:
			saw_second = lc.second_x
			break
	check.call("faza 3: podwójna zasadzka — drugi punkt zapowiedzi x=%.0f (pierwszy %.0f)" % [saw_second, lc.global_position.x], saw_second >= 0.0 and absf(saw_second - lc.global_position.x) >= lc.SECOND_STRIKE_MIN_DX - 1.0)
	await get_tree().create_timer(1.2).timeout
	p.dead = false
	p.hp = 3
	lc.mode = lc.Mode.SUB
	lc._grab_victim = null
	lc.grab_victim_id = 0
	p.grabbed = false
	# fala przypływu (faza 3): zapowiedź → fala; poniżej 48 px nad dnem basenu trafia i gasi flary, wysoka kładka jest bezpieczna
	var surge_round := func(pos: Vector2) -> Dictionary:
		p.dead = false
		p.hp = 3
		p._invuln = 0.0
		p.grabbed = false
		lc.mode = lc.Mode.SUB
		lc._cd = 99.0
		lc.hp = lc.max_hp * 0.30
		p.global_position = pos
		p.velocity = Vector2.ZERO
		main.level.spawn_flare(pos + Vector2(10.0, -20.0), Vector2.ZERO)
		lc._surge_cd = 0.05
		var saw_warn := false
		var peak := 0.0
		for i in 90:
			await get_tree().create_timer(0.1).timeout
			saw_warn = saw_warn or lc.surge_state == "warn"
			if lc.surge_state == "on":
				peak = maxf(peak, lc.surge_level())
				if _surge_t_check(lc) > 1.0:
					break
		var hp_now: int = p.hp
		var flares_alive := get_tree().get_nodes_in_group("flares").filter(func(f: Node) -> bool: return is_instance_valid(f) and not f.is_queued_for_deletion() and f.life > 0.5).size()
		for i in 70:                                         # czekamy, aż woda opadnie (stan idle)
			await get_tree().create_timer(0.1).timeout
			if lc.surge_state == "idle":
				break
		for f in get_tree().get_nodes_in_group("flares"):
			f.queue_free()
		return {"warn": saw_warn, "hp": hp_now, "level": peak, "flares": flares_alive}
	var low_round: Dictionary = await surge_round.call(Vector2(51.0 * 16.0, 29.0 * 16.0 - 1.0))
	var high_round: Dictionary = await surge_round.call(Vector2(60.0 * 16.0, 27.0 * 16.0 - 1.0))
	check.call("fala przypływu: zapowiedź=%s, woda %.2f; niska kładka — HP %d, flary %d; wysoka kładka — HP %d, flary %d" % [str(low_round["warn"]), float(low_round["level"]), int(low_round["hp"]), int(low_round["flares"]), int(high_round["hp"]), int(high_round["flares"])],
		bool(low_round["warn"]) and float(low_round["level"]) > 0.9 and int(low_round["hp"]) < 3 and int(low_round["flares"]) == 0 and int(high_round["hp"]) == 3 and int(high_round["flares"]) == 1)
	lc._surge_cd = 99999.0
	p.hp = 3
	p.dead = false
	# skalowanie przez Difficulty: EASY < NORMAL < HARD (HP, regeneracja, Trzoski, przerwy, fala)
	var dstats := {}
	for lv in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		Difficulty.set_level(lv)
		dstats[lv] = {"hp": lc.hp_for(1), "hp2": lc.hp_for(2), "regen": Difficulty.m("boss_regen"), "adds": lc._minion_cap(2), "tide": Difficulty.m("boss_tide"), "cd": lc._dmul(), "every": lc._minion_every(2)}
	Difficulty.set_level(Difficulty.Level.NORMAL)
	var de: Dictionary = dstats[Difficulty.Level.EASY]
	var dn: Dictionary = dstats[Difficulty.Level.NORMAL]
	var dh: Dictionary = dstats[Difficulty.Level.HARD]
	check.call("poziomy trudności: HP %.0f / %.0f / %.0f (EASY/NORMAL/HARD, z 2 ludźmi %.0f / %.0f / %.0f), Trzoski maks. %d / %d / %d, przerwy ×%.2f / ×%.2f / ×%.2f" % [de["hp"], dn["hp"], dh["hp"], de["hp2"], dn["hp2"], dh["hp2"], de["adds"], dn["adds"], dh["adds"], de["cd"], dn["cd"], dh["cd"]],
		float(de["hp"]) < float(dn["hp"]) and float(dn["hp"]) < float(dh["hp"]) and absf(float(dn["hp"]) - lc.BASE_HP) < 0.5 and float(dh["hp"]) >= lc.BASE_HP * 1.3
		and float(de["regen"]) == 0.0 and float(dn["regen"]) < float(dh["regen"])       # EASY bez leczenia pod wodą (E4 K2)
		and int(de["adds"]) < int(dn["adds"]) and int(dn["adds"]) < int(dh["adds"])
		and float(de["tide"]) > float(dn["tide"]) and float(dn["tide"]) > float(dh["tide"])
		and float(de["cd"]) > float(dn["cd"]) and float(dn["cd"]) > float(dh["cd"])
		and float(dh["every"]) < float(dn["every"]) and float(dn["every"]) < float(de["every"]))
	# wipe w fazie 3 → punkt kontrolny fazy: start mapy, Pijawka budzi się po CHECKPOINT_GRACE od fazy 3 z HP na jej progu (E4 K1)
	var att0: int = main.mission.attempts
	main._restart_from_checkpoint()
	await get_tree().create_timer(main.mission.CHECKPOINT_GRACE + 0.6).timeout
	var cp_frac: float = lc.hp / maxf(1.0, lc.max_hp)
	check.call("wipe w fazie 3: próba %d → %d, Pijawka obudzona w fazie %d z HP %.0f%% (próg %.0f%%), faza misji BOSS, gracz na starcie (%.0f, %.0f)" % [att0, main.mission.attempts, lc.phase, cp_frac * 100.0, lc.PHASE_HP[2] * 100.0, p.global_position.x, p.global_position.y],
		main.mission.attempts == att0 + 1 and lc.state == lc.State.AWAKE and lc.phase == 3 and absf(cp_frac - float(lc.PHASE_HP[2])) < 0.02
		and main.mission.phase == MISSION_SCRIPT.Phase.BOSS and main.mission.has_checkpoint() and p.global_position.x < lc.pool_x0)
	for mn in spawns_now.call():
		mn.set_physics_process(false)
		mn.set_process(false)
	lc._surge_cd = 99999.0
	lc._cd = 99.0
	p.dead = false
	p.hp = 3
	# skrzynka z flarami
	NoiseMgr.flares = 1
	var boxes := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "flares")
	var box_ok := false
	if not boxes.is_empty():
		p.global_position = (boxes[0] as Node2D).global_position + Vector2(0, -4)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.8).timeout
		box_ok = NoiseMgr.flares == 3
	check.call("skrzynki z flarami: %d na mapie, podniesienie dodaje 2 (flary %d)" % [boxes.size(), NoiseMgr.flares], boxes.size() >= 3 and box_ok)
	# śmierć → ekstrakcja → sukces; fala, w której zginęła, opada (L18: do 1.7.1013 stała do końca misji)
	lc.surge_state = "on"
	lc._surge_t = 2.0
	lc._hit(lc.max_hp, true)
	var fall_state: String = lc.surge_state
	await get_tree().create_timer(0.5).timeout
	check.call("śmierć Pijawki → ekstrakcja (stan %d, faza misji %d), Trzoski bossa padły (żywych %d)" % [lc.state, main.mission.phase, spawns_now.call().filter(func(n: Node) -> bool: return n.alive).size()],
		lc.state == lc.State.DEAD and main.mission.phase == MISSION_SCRIPT.Phase.EXTRACT and spawns_now.call().filter(func(n: Node) -> bool: return n.alive).is_empty())
	p.global_position = main.mission.exit_pos + Vector2(0, -2)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(main.mission.EXTRACT_TIME + 1.0).timeout
	check.call("fala po śmierci: woda opada (%s → %s, poziom %.2f), bez ostrzeżenia w HUD" % [fall_state, lc.surge_state, lc.surge_level()],
		fall_state == "fall" and lc.surge_state == "idle" and lc.surge_level() == 0.0 and main.get_node("UI/HUD")._tide_boss() == null)
	check.call("ekstrakcja → SUCCESS", main.mission.phase == MISSION_SCRIPT.Phase.SUCCESS)
	print("[LEECH-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test misji 1.1 (--host --mission=z1_m1 --tagtest): sześć nieśmiertelników, ekstrakcja, wipe (nieśmiertelniki wracają),
## sukces i złom. Wrogowie są zamrożeni, żeby test był powtarzalny.
func _tag_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[TAG-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = main._players.get_node_or_null("1")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	var tags_now := func() -> Array: return get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "tag" and not n.is_queued_for_deletion())
	var brief: Dictionary = main.level.briefing("z1_m1")
	var counts: Dictionary = brief["counts"]
	check.call("start: mapa 1.1, cel tags, 6 nieśmiertelników (cel %d, na ziemi %d)" % [main.mission.goal_total, tags_now.call().size()],
		main.level.map_id == "z1_m1" and main.mission.kind == "tags" and main.mission.goal_total == 6 and tags_now.call().size() == 6 and main.mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	check.call("odprawa: tytuł, 6 nieśmiertelników, Trzoski %d, Wołki %d, bez Stalkera i bossa" % [int(counts.get("trzosek", 0)), int(counts.get("wolek", 0))],
		String(brief["title"]) != "" and int(brief["tags"]) == 6 and int(counts.get("trzosek", 0)) >= 8 and int(counts.get("wolek", 0)) >= 2 and not bool(brief["stalker"]) and not bool(brief["boss"]))
	var gallery: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e is CharacterBody2D and e.global_position.y > 37.0 * 16.0)
	var scrap_caches := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "scrap")
	var gallery_nav: Array = main.level.nav.find_path(Vector2(223.0 * 16.0 + 8.0, 34.0 * 16.0), Vector2(244.0 * 16.0 + 8.0, 43.0 * 16.0))
	check.call("podziemia: dolna galeria (wrogów %d, skrytek złomu na mapie %d), droga z sali szybem serwisowym (%d węzłów)" % [gallery.size(), scrap_caches.size(), gallery_nav.size()],
		gallery.size() >= 7 and scrap_caches.size() >= 5 and not gallery_nav.is_empty())
	# przedmioty nie wpadają w ściany: podskok w stronę skały zatrzymuje się przed nią, a przedmiot zaczęty w skale jest wypychany
	main.level.spawn_item("health", 0, Vector2(44.0, 22.0 * 16.0 - 10.0))
	var wall_item := main.level.get_node_or_null("Item%d" % main.level._pickup_serial)
	if wall_item != null:
		wall_item._vel = Vector2(-600.0, -120.0)
	main.level.spawn_item("health", 0, Vector2(16.0, 22.0 * 16.0))
	var stuck_item := main.level.get_node_or_null("Item%d" % main.level._pickup_serial)
	await get_tree().create_timer(1.5).timeout
	var xs_ok: bool = wall_item != null and stuck_item != null and wall_item.global_position.x >= 30.0 and stuck_item.global_position.x >= 30.0 and wall_item._landed and stuck_item._landed
	check.call("przedmioty a ściany: podskok w skałę zatrzymany (x %.0f), przedmiot zaczęty w skale wypchnięty (x %.0f)" % [wall_item.global_position.x if wall_item != null else -1.0, stuck_item.global_position.x if stuck_item != null else -1.0], xs_ok)
	var order: Array = tags_now.call()
	order.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
	var positions: Array = order.map(func(n: Node) -> Vector2: return n.global_position)
	# pierwszy nieśmiertelnik: licznik spada, misja trwa
	p.global_position = positions[0] + Vector2(0, -4)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.8).timeout
	check.call("nieśmiertelnik 1: zostało %d / %d, faza %d" % [main.mission.goal_left, main.mission.goal_total, main.mission.phase], main.mission.goal_left == 5 and main.mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE and tags_now.call().size() == 5)
	# wipe: misja wraca na start, nieśmiertelniki wracają
	main._restart_mission(false)
	await get_tree().create_timer(0.8).timeout
	check.call("wipe: nieśmiertelniki wróciły (%d na ziemi, cel %d/%d, próba %d)" % [tags_now.call().size(), main.mission.goal_left, main.mission.goal_total, main.mission.attempts],
		tags_now.call().size() == 6 and main.mission.goal_left == 6 and main.mission.attempts == 2 and main.mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	# cel poboczny: dwie ukryte skrytki (na półkach poza główną trasą), każda wpada do łupu i zalicza licznik
	var stash_nodes := get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "stash")
	check.call("skrytki: %d na mapie, cel poboczny 0 / %d, odprawa liczy %d" % [stash_nodes.size(), main.mission.stash_total, int(brief.get("stashes", 0))], stash_nodes.size() == 2 and main.mission.stash_total == 2 and int(brief.get("stashes", 0)) == 2 and main.mission.stashes_found == 0)
	var loot_before := Scrap.loot
	for sn in stash_nodes:
		p.global_position = (sn as Node2D).global_position + Vector2(0, -4)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.8).timeout
	check.call("skrytki zebrane: %d / %d, łup +%d, cel poboczny zaliczony=%s" % [main.mission.stashes_found, main.mission.stash_total, Scrap.loot - loot_before, str(main.mission.side_done())],
		main.mission.stashes_found == 2 and Scrap.loot - loot_before == 2 * Scrap.STASH_VALUE and main.mission.side_done())
	for i in 6:
		var near: Array = tags_now.call()
		near.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
		p.global_position = (near[0] as Node2D).global_position + Vector2(0, -4)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.8).timeout
	check.call("6 nieśmiertelników → EXTRACT (zostało %d, faza %d), wyjście przy starcie (x=%.0f)" % [main.mission.goal_left, main.mission.phase, main.mission.exit_pos.x],
		main.mission.goal_left == 0 and main.mission.phase == MISSION_SCRIPT.Phase.EXTRACT and main.mission.exit_pos.x < 400.0)
	p.global_position = main.mission.exit_pos + Vector2(0, -2)
	await get_tree().create_timer(main.mission.EXTRACT_TIME + 1.0).timeout
	check.call("ekstrakcja → SUCCESS, złom: łup skrytek + bonus misji + bonus celu pobocznego (%d)" % Scrap.last_gain,
		main.mission.phase == MISSION_SCRIPT.Phase.SUCCESS and Scrap.last_gain >= 2 * Scrap.STASH_VALUE + Scrap.BONUS_CLEAR + Scrap.BONUS_SIDE)
	check.call("dziennik: cel poboczny 1.1 zaliczony (side=%s)" % str(RunLog.entries.back()["stealth"]), int(RunLog.entries.back()["stealth"]) == 1)
	check.call("dziennik misji: wpis 1.1", not RunLog.entries.is_empty() and String(RunLog.entries.back()["id"]) == "z1_m1")
	main._continue_after_result()
	await get_tree().create_timer(0.6).timeout
	check.call("[Enter] po 1.1 → kryjówka, następna 1.2 (po hubie: %s)" % main.after_hub, main.level.map_id == "z1_hub" and main.after_hub == "z1_m2")
	main._depart_hub()
	await get_tree().create_timer(0.6).timeout
	check.call("wyjście z kryjówki → 1.2 (generatory)", main.level.map_id == "z1_m2" and main.mission.kind == "generators" and main.mission.goal_total == 4)
	print("[TAG-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test przechodzącego Stalkera misji 1.1 (--host --mission=z1_m1 --passtest, MAPS_PLAN.md M1b): czeka poza mapą, przed pierwszym nieśmiertelnikiem
## nie wychodzi, potem przy Uwadze ≥ 80 (HARD: 95) wychodzi za plecami drużyny poza kadrem, idzie na hałas, po czasie się wycofuje i znika; przerwa i ponowne uzbrojenie dopiero po spadku
## Uwagi; wipe go resetuje; poza fazą celu nie wychodzi; odprawa go nie zapowiada.
func _pass_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[PASS-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	const HUNT := 1        # stalker.gd Pass.HUNT
	const LEAVE := 2       # stalker.gd Pass.LEAVE
	var st: Node2D = main.level.get_node_or_null("Stalker")
	check.call("Stalker w trybie przechodzącym czeka poza mapą (niewidoczny, uśpiony)", st != null and st.pass_mode and not st.awake and not st.visible)
	for e in get_tree().get_nodes_in_group("enemies"):          # sam Stalker: zwykli wrogowie budziliby się od hałasu testu
		if e.get("kind") != null:
			e.queue_free()
	var p: Node2D = main._players.get_node_or_null("1")
	p.global_position = Vector2(60.0 * 16.0 + 8.0, 23.0 * 16.0)      # polana (nieśmiertelnik 1)
	p.velocity = Vector2.ZERO
	var shout := func(level_now: float) -> void:
		NoiseMgr.level = level_now
		NoiseMgr.add_noise(0.6, p.global_position)
	await get_tree().create_timer(0.5).timeout
	shout.call(70.0)
	await get_tree().create_timer(0.4).timeout
	check.call("Uwaga 70 (próg 80): nie wychodzi", not st.awake)
	check.call("70% bez pościgu i bez utraty Ducha", main.get_node("UI/HUD")._noise_state.text != "HUNTED" and not main.mission.stalker_woke)
	shout.call(92.0)
	await get_tree().create_timer(0.4).timeout
	check.call("Uwaga 92 przed pierwszym nieśmiertelnikiem: nie wychodzi", not st.awake)
	check.call("92% przed celem bez fałszywego alarmu", not Msg.has("hud.noise.awake") and not main.mission.stalker_woke)
	main.mission.on_tag_taken(p, p.global_position)                    # pierwszy nieśmiertelnik (after_goal = 1)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(92.0)
	await get_tree().create_timer(0.3).timeout
	var dx: float = st.global_position.x - p.global_position.x
	var dy: float = st.global_position.y - p.global_position.y
	check.call("Uwaga 92: wychodzi za plecami drużyny, poza kadrem (dx %.0f, dy %.0f)" % [dx, dy],
		st.awake and st.visible and int(st.pass_state) == HUNT and dx <= -380.0 and dx >= -640.0 and absf(dy) <= 96.0)
	check.call("po wejściu jest pościg i utrata Ducha", main.get_node("UI/HUD")._noise_state.text == "HUNTED" and main.mission.stalker_woke)
	var d0: float = st.global_position.distance_to(p.global_position)
	for i in 4:
		shout.call(92.0)
		await get_tree().create_timer(0.5).timeout
	var d1: float = st.global_position.distance_to(p.global_position)
	check.call("idzie na hałas (%.0f → %.0f px)" % [d0, d1], d1 < d0 - 60.0)
	st._pass_t = 0.05
	await get_tree().create_timer(0.3).timeout
	check.call("odwrót kończy alarm mimo hałasu", main.get_node("UI/HUD")._noise_state.text != "HUNTED")
	check.call("po czasie polowania wycofuje się tam, skąd wyszedł", int(st.pass_state) == LEAVE and st.target_pos == st._pass_from)
	st._pass_t = 0.05
	await get_tree().create_timer(0.3).timeout
	check.call("znika: poza mapą, niewidoczny, przerwa %.0f s" % st._pass_cd,
		not st.awake and not st.visible and int(st.pass_state) == 0 and st._pass_cd > 80.0 and st.global_position == st._home)
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	check.call("w trakcie przerwy nie wychodzi", not st.awake)
	st._pass_cd = 0.0
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	check.call("po przerwie, ale bez spadku Uwagi poniżej progu: nie wychodzi", not st.awake)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(90.0)
	await get_tree().create_timer(0.4).timeout
	check.call("spadek Uwagi i nowy skok: wychodzi znowu", st.awake and int(st.pass_state) == HUNT)
	main._restart_mission(false)
	await get_tree().create_timer(0.8).timeout
	st = main.level.get_node_or_null("Stalker")
	check.call("wipe: znów czeka poza mapą", st != null and not st.awake and int(st.pass_state) == 0 and st._pass_cd == 0.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("kind") != null:
			e.queue_free()
	# HARD: wyższy próg (noise_hard 95), bo hałas rośnie tam o 25% szybciej
	var diff_before: int = Difficulty.level
	Difficulty.level = Difficulty.Level.HARD
	p.global_position = Vector2(60.0 * 16.0 + 8.0, 23.0 * 16.0)
	main.mission.on_tag_taken(p, p.global_position)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(92.0)
	await get_tree().create_timer(0.4).timeout
	check.call("HARD, Uwaga 92 (próg %.0f): nie wychodzi" % st.pass_noise(), not st.awake and st.pass_noise() == 95.0)
	shout.call(97.0)
	await get_tree().create_timer(0.4).timeout
	check.call("HARD, Uwaga 97: wychodzi", st.awake)
	Difficulty.level = diff_before
	st.reset_enemy()
	main.mission.phase = MISSION_SCRIPT.Phase.EXTRACT                 # 1.1 od 1.7.283: powrót przez obudzony las — wychodzi też w ewakuacji
	main.mission.exit_pos = main.level.exits[0]                             # wyjście przy starcie (na zachód od gracza) — „za plecami” to wschód
	p.global_position = Vector2(60.0 * 16.0 + 8.0, 23.0 * 16.0)
	main.mission.on_tag_taken(p, p.global_position)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	var ev_dx: float = st.global_position.x - p.global_position.x
	check.call("ewakuacja (extract w STALKER_PASS): wychodzi za plecami względem wyjścia (wyjście x %.0f, gracz x %.0f, Stalker dx %.0f)" % [main.mission.exit_pos.x, p.global_position.x, ev_dx],
		st.awake and signf(ev_dx) == -signf(main.mission.exit_pos.x - p.global_position.x) and absf(ev_dx) >= 380.0)
	st.reset_enemy()
	# sztolnia (MAPS_PLAN.md §1.6 L2): drużyna wraca pod ziemią na zachód — Stalker wychodzi za nią w tunelu, nie na powierzchni nad nią
	p.global_position = Vector2(130.0 * 16.0 + 8.0, 34.0 * 16.0)
	p.velocity = Vector2.ZERO
	main.mission.on_tag_taken(p, p.global_position)
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	var ad_dx: float = st.global_position.x - p.global_position.x
	check.call("ewakuacja sztolnią: wychodzi za plecami w tunelu (dx %.0f, wiersz %.1f)" % [ad_dx, st.global_position.y / 16.0],
		st.awake and ad_dx >= 380.0 and st.global_position.y > 29.0 * 16.0 and st.global_position.y <= 36.0 * 16.0)
	st.reset_enemy()
	main.mission.phase = MISSION_SCRIPT.Phase.SUCCESS
	NoiseMgr.level = 50.0
	await get_tree().create_timer(0.3).timeout
	shout.call(95.0)
	await get_tree().create_timer(0.4).timeout
	check.call("po sukcesie nie wychodzi", not st.awake)
	var brief: Dictionary = main.level.briefing("z1_m1")
	check.call("odprawa go nie zapowiada (ostrzega alert hałasu)", not bool(brief["stalker"]))
	print("[PASS-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test samouczka ciszy misji 1.1 (--host --mission=z1_m1 --sneaktest): Trzosek śpiący na półce 4 kafle nad ścieżką nie budzi się
## od kucającego gracza pod nim, ale budzi się od wyprostowanego; podpowiedzi quiet i light łapią swoje warunki.
## Wrogowie działają normalnie (nie są zamrożeni).
func _sneak_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[SNEAK-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = main._players.get_node_or_null("1")
	# obóz (MAPS_PLAN.md M1a): wataha śpi w niecce 5 kafli pod zerwanym mostem — kucający na moście jej nie budzi, wyprostowany budzi
	# boty stoją na starcie: idąc za graczem przez nieckę, budziłyby watahę, zanim test zacznie
	var bots: Array = main._players.get_children().filter(func(b: Node) -> bool: return b.is_bot)
	for b in bots:
		b.set_physics_process(false)
	var camp: Array = get_tree().get_nodes_in_group("enemies").filter(func(t: Node) -> bool: return t.get("kind") == "trzosek" and t.global_position.x > 77.0 * 16.0 and t.global_position.x < 141.0 * 16.0)
	camp.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
	check.call("obóz: wataha w niecce (%d), śpi" % camp.size(), camp.size() == 5 and camp.all(func(t: Node) -> bool: return t.active == false))
	var under: Node2D = camp[3]                                   # pod wschodnim mostem, dwa kafle od nieśmiertelnika (droga do niego prowadzi nad camp[4])
	Input.action_press("crouch")
	p.global_position = Vector2(126.0 * 16.0 + 8.0, 18.0 * 16.0)  # płaskowyż za obozem (lita ziemia), ponad 90 px od śpiących
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	Input.action_press("move_left")                               # na kucaka po moście nad watahą (jak gracz, bez teleportu)
	for i in 80:
		if p.global_position.x <= under.global_position.x:
			break
		await get_tree().create_timer(0.05).timeout
	Input.action_release("move_left")
	await get_tree().create_timer(1.0).timeout
	check.call("obóz: kucający na moście nad watahą (dy %.0f px, crouching=%s): śpią" % [under.global_position.y - p.global_position.y, str(p.crouching)],
		p.crouching and camp.all(func(t: Node) -> bool: return t.active == false))
	Input.action_release("crouch")
	await get_tree().create_timer(1.2).timeout
	check.call("obóz: ten sam gracz wyprostowany budzi watahę", under.active == true)
	for t in camp:                                                # obudzona wataha nie goni gracza do jaskini (następny krok testu)
		t.set_process(false)
		t.set_physics_process(false)
	for b in bots:
		b.set_physics_process(true)
	# bród (MAPS_PLAN.md §1.4 W3): Wołek na skarpie 4 kafle nad błotem — na kucaka pod nim śpi, wyprostowany go budzi
	for b in bots:
		b.set_physics_process(false)
	var bank: Array = get_tree().get_nodes_in_group("enemies").filter(func(t: Node) -> bool: return t.get("kind") == "wolek" and t.global_position.x < 40.0 * 16.0)
	check.call("bród: Wołek na skarpie (%d), śpi" % bank.size(), bank.size() == 1 and bank[0].active == false)
	var wk: Node2D = bank[0]
	Input.action_press("crouch")
	p.global_position = Vector2(26.0 * 16.0 + 8.0, 23.0 * 16.0)       # płycizna, ponad 70 px od niego
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	Input.action_press("move_right")
	for i in 120:
		if p.global_position.x >= wk.global_position.x:
			break
		await get_tree().create_timer(0.05).timeout
	Input.action_release("move_right")
	await get_tree().create_timer(0.8).timeout
	check.call("bród: kucający w błocie pod Wołkiem (dy %.0f px, x %.0f / %.0f): śpi" % [p.global_position.y - wk.global_position.y, p.global_position.x, wk.global_position.x],
		p.crouching and p.global_position.x >= wk.global_position.x - 4.0 and wk.active == false)
	Input.action_release("crouch")
	await get_tree().create_timer(1.0).timeout
	check.call("bród: wyprostowany pod skarpą budzi Wołka", wk.active == true)
	wk.set_process(false)
	wk.set_physics_process(false)
	for b in bots:
		b.set_physics_process(true)
	var ledge: Array = get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e.get("kind") == "trzosek" and e.global_position.x > 2424.0 and e.global_position.x < 2724.0)
	ledge.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
	check.call("półki: śpiący Trzosek na półce (%d), nieaktywny" % ledge.size(), ledge.size() >= 1 and ledge[0].active == false)
	var e: Node2D = ledge[0]
	var floor_y: float = e.global_position.y + 64.0
	Input.action_press("crouch")
	p.global_position = Vector2(e.global_position.x - 150.0, floor_y)      # najpierw z daleka: kucanie wymaga stania na podłodze
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	p.global_position = Vector2(e.global_position.x, floor_y)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(1.5).timeout
	check.call("kucający gracz pod półką (dy 64 px, crouching=%s): wróg śpi" % str(p.crouching), p.crouching and e.active == false)
	Input.action_release("crouch")
	await get_tree().create_timer(1.2).timeout
	check.call("ten sam gracz wyprostowany: wróg się budzi", e.active == true)
	# podpowiedzi
	Settings.seen_tips.clear()
	var hh := Hints.new()
	NoiseMgr.level = 30.0
	for en in get_tree().get_nodes_in_group("enemies"):
		if en.get("alive") == true and en.get("active") == true:
			en.set_process(false)
			en.set_physics_process(false)
			en.active = false
	p.global_position = Vector2(300.0, floor_y - 2.0)
	hh._collect(p)
	check.call("podpowiedź quiet: Uwaga 30, nic nie goni", hh._queued.has("quiet"))
	p.global_position = Vector2(223.0 * 16.0 + 8.0, 33.0 * 16.0)       # sala kopalni pod strażnicą
	p.flashlight = false
	hh._collect(p)
	check.call("podpowiedź light: gracz w podziemiach bez latarki", hh._queued.has("light"))
	var hc := Hints.new()                                         # obóz: podpowiedź cichej drogi tylko na podejściu, póki wataha śpi
	p.global_position = Vector2(60.0 * 16.0 + 8.0, 23.0 * 16.0)
	hc._collect(p)
	var camp_far: bool = hc._queued.has("camp")
	p.global_position = Vector2(90.0 * 16.0 + 8.0, 23.0 * 16.0)
	hc._collect(p)
	check.call("podpowiedź camp: na podejściu do obozu tak, na polanie nie (strefa %s)" % str(main.level.hint_zones.get("camp")),
		hc._queued.has("camp") and not camp_far)
	var hf := Hints.new()                                         # bród: porada o wodzie i błocie przy płyciźnie
	p.global_position = Vector2(20.0 * 16.0 + 8.0, 23.0 * 16.0)
	NoiseMgr.level = 20.0
	hf._collect(p)
	check.call("podpowiedź ford: przy płyciźnie (strefa %s)" % str(main.level.hint_zones.get("ford")), hf._queued.has("ford"))
	var hm := Hints.new()                                         # strażnica: lekcja flary pod wieżą, póki ćmy wiszą pod dachem
	p.global_position = Vector2(205.0 * 16.0 + 8.0, 23.0 * 16.0)
	hm._collect(p)
	check.call("podpowiedź moths: pod strażnicą (strefa %s)" % str(main.level.hint_zones.get("moths")), hm._queued.has("moths"))
	print("[SNEAK-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test finału misji 1.1 (--host --mission=z1_m1 --finaletest): po ostatnim nieśmiertelniku wstrząs, zawał rampy (kafle zamieniają się
## w skałę, graf nawigacji traci drogę powrotną, uwięziony gracz ląduje za skałą), wyjście po drugiej stronie, sukces, reset po restarcie.
func _finale_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[FINALE-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = main._players.get_node_or_null("1")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	check.call("dane finału w mapie 1.1: obszar zawału (%d), bez „e” (%d), wyjście „E” przy starcie (%d), grupy finału (%d)" % [main.level.collapse_rects.size(), main.level.exits_alt.size(), main.level.exits.size(), main.level.finale_spawns.size()],
		main.level.collapse_rects.size() == 2 and main.level.exits_alt.is_empty() and main.level.exits.size() == 1 and main.level.exits[0].x < 400.0 and not main.level.finale_spawns.is_empty())
	var hall := Vector2(223.0 * 16.0 + 8.0, 34.0 * 16.0)          # sala pod strażnicą (od 1.7.536 kopalnia odbita: kolumna = 497 − dawna)
	var start: Vector2 = main.level.spawns[0]
	var ramp_pre := Vector2(243.0 * 16.0 + 8.0, 29.0 * 16.0)
	var area := Rect2(232.0 * 16.0, 25.0 * 16.0, 8.0 * 16.0, 9.0 * 16.0)
	var through := func(path: Array) -> bool:           # czy trasa przechodzi przez obszar zawału
		for n in path:
			if area.has_point(n.pos):
				return true
		return false
	check.call("przed zawałem: rampa wolna (%s), droga z sali w górę rampy biegnie przez nią" % main.level._ch(237, 30),
		not main.level._is_solid(237, 30) and through.call(main.level.nav.find_path(hall, ramp_pre)))
	# W5: stempel w sztolni złamany przed finałem — chodnik zasypany (wstrząs finału ma go rozsypać, droga powrotna sztolnią wolna)
	var adit_e := Vector2(150.0 * 16.0 + 8.0, 34.0 * 16.0)
	var adit_w := Vector2(140.0 * 16.0 + 8.0, 34.0 * 16.0)
	var adit_len := func() -> float:
		var ap: Array = main.level.nav.find_path(adit_e, adit_w)
		var d := 0.0
		for k in range(1, ap.size()):
			d += (ap[k].pos as Vector2).distance_to(ap[k - 1].pos as Vector2)
		return d if not ap.is_empty() else -1.0
	var open_len: float = adit_len.call()
	main.level.support_broken("Support1")
	await get_tree().create_timer(main.level.CAVE_DELAY + 0.4).timeout
	var shut_len: float = adit_len.call()
	check.call("W5: stempel sztolni złamany — Rubble1 zawalony (kafel %s), chodnik %.0f px → objazd %.0f px" % [str(main.level._is_solid(146, 33)), open_len, shut_len],
		main.level.supports_total() == 1 and not main.level._opened_walls.has("Rubble1") and main.level._is_solid(146, 33) and open_len > 0.0 and open_len < 300.0 and shut_len > 800.0)
	var tags_now := func() -> Array: return get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "tag" and not n.is_queued_for_deletion())
	for i in 6:
		var near: Array = tags_now.call()
		near.sort_custom(func(a: Node, b: Node) -> bool: return a.global_position.x < b.global_position.x)
		p.global_position = (near[0] as Node2D).global_position + Vector2(0, -4)
		p.velocity = Vector2.ZERO
		await get_tree().create_timer(0.8).timeout
	check.call("ostatni nieśmiertelnik → finał (finale=%s, faza %d), wyjście przy starcie — powrót przez las (x=%.0f)" % [str(main.mission.finale), main.mission.phase, main.mission.exit_pos.x],
		main.mission.finale and main.mission.phase == MISSION_SCRIPT.Phase.EXTRACT and main.mission.exit_pos.x < 400.0 and main.level.exits_alt.is_empty())
	var finale_foes := main.level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Finale"))
	check.call("obudzony las: finał wypuścił grupy na drogę powrotną (%d z %d)" % [finale_foes.size(), main.level.finale_spawns.size()],
		finale_foes.size() == main.level.finale_spawns.size() and finale_foes.size() >= 4)
	# gracz „uwięziony" w obszarze zawału: ma wylądować za skałą (po stronie sali)
	p.global_position = Vector2(237.0 * 16.0, 32.0 * 16.0)
	p.velocity = Vector2.ZERO
	# wróg na dnie wykopu pochylni (od 1.7.550 wykop zasypuje się do gruntu): ginie pod zawałem albo stoi poza skałą
	var pit_foe := finale_foes[0] as Node2D
	pit_foe.global_position = Vector2(248.0 * 16.0 + 8.0, 26.0 * 16.0)
	var prepared = main.level._nav_after                       # graf „po zawale” policzony przy wczytaniu mapy (zawał bez przestoju)
	await get_tree().create_timer(2.6).timeout
	var fresh := NavGraph.new()
	fresh.build((main.level._map[0] as String).length(), main.level._map.size(), main.level._is_solid, main.level._is_platform_cell)
	var p_now: Array = main.level.nav.find_path(hall, main.mission.exit_pos)
	var p_fresh: Array = fresh.find_path(hall, main.mission.exit_pos)
	check.call("zawał: graf nawigacji gotowy z wczytania mapy (%s), trasa jak w grafie zbudowanym od nowa (%d / %d węzłów)" % [str(prepared != null and main.level.nav == prepared), p_now.size(), p_fresh.size()],
		prepared != null and main.level.nav == prepared and p_now.size() == p_fresh.size() and not p_now.is_empty())
	check.call("po zawale: rampa to skała (%s), trasa grafu z sali na rampę nie przechodzi przez zawał (idzie szybem i górą), gracz za skałą (x=%.0f)" % [main.level._ch(237, 30), p.global_position.x],
		main.level._is_solid(237, 30) and not through.call(main.level.nav.find_path(hall, ramp_pre)) and p.global_position.x < 232.0 * 16.0)
	check.call("W5: wstrząs finału rozsypał gruz w sztolni (Rubble1 wolny: %s), chodnik znów krótki (%.0f px), stempel dalej złamany" % [str(main.level._opened_walls.has("Rubble1")), adit_len.call()],
		main.level._opened_walls.has("Rubble1") and not main.level._is_solid(146, 33) and float(adit_len.call()) < 300.0 and float(adit_len.call()) > 0.0
		and main.level.get_node_or_null("Support1") != null and not bool(main.level.get_node("Support1").get("intact")))
	var pit := Rect2(240.0 * 16.0, 23.0 * 16.0, 14.0 * 16.0, 8.0 * 16.0)
	var foe_ok: bool = not is_instance_valid(pit_foe) or pit_foe.get("dead") == true or pit_foe.get("alive") == false or not pit.has_point(pit_foe.global_position + Vector2(0, -4))
	check.call("po zawale: wykop zasypany do gruntu (%s / %s), po wierzchu ścieżka na wschód i z powrotem, wróg z dna wykopu nie stoi w skale (%s)" % [main.level._ch(248, 25), main.level._ch(250, 23), str(foe_ok)],
		main.level._is_solid(248, 25) and main.level._is_solid(250, 23) and not main.level.nav.find_path(Vector2(238.0 * 16.0 + 8.0, 23.0 * 16.0), Vector2(256.0 * 16.0 + 8.0, 23.0 * 16.0)).is_empty()
		and not main.level.nav.find_path(Vector2(256.0 * 16.0 + 8.0, 23.0 * 16.0), main.mission.exit_pos).is_empty() and foe_ok)
	# gracz, który stał na dnie wykopu, nie zostaje w skale: ląduje w miejscu z drogą do wyjścia (wcześniej tylko ±10 px w poziomie)
	var esc: Vector2 = main.level._escape_point(Vector2(248.0 * 16.0 + 8.0, 26.0 * 16.0), pit)
	check.call("po zawale: wypchnięcie z dna wykopu → (%.0f, %.0f), wolne miejsce poza wykopem z drogą do wyjścia" % [esc.x, esc.y],
		main.level._free_at(esc) and not pit.has_point(esc + Vector2(0, -8)) and not main.level.nav.find_path(esc, main.mission.exit_pos).is_empty())
	var back_path: Array = main.level.nav.find_path(hall, main.mission.exit_pos)
	var via_shaft := back_path.any(func(n: Dictionary) -> bool: return (n.pos as Vector2).x < 198.0 * 16.0 and (n.pos as Vector2).y > 23.0 * 16.0 and (n.pos as Vector2).y < 29.0 * 16.0)   # szyb wentylacyjny kol. 193–197
	check.call("po zawale: z sali szybem na powierzchnię i lasem do wyjścia przy starcie (ścieżka %d węzłów, przez szyb=%s)" % [back_path.size(), str(via_shaft)],
		not back_path.is_empty() and via_shaft)
	check.call("radio centrali: linie 0 s / 3 s / 6 s / 9 s i cisza po %.1f s" % main.mission.FINALE_RADIO_END,
		main.mission.radio_line_at(0.0).begins_with("Silent Hour") and main.mission.radio_line_at(3.5).contains("Seismics") and main.mission.radio_line_at(6.5).contains("shaft on the west")
		and main.mission.radio_line_at(6.5, true).contains("Stay out of the pit") and main.mission.radio_line_at(9.5, true).contains("woods")
		and main.mission.radio_line_at(9.5).contains("woods") and main.mission.radio_line_at(main.mission.FINALE_RADIO_END) == "" and main.mission.radio_line_at(-1.0) == "")
	check.call("radio na HUD tylko w finale (clock %.1f, linia '%s')" % [main.mission.finale_clock, main.mission.finale_radio_line().substr(0, 20)], main.mission.finale and main.mission.finale_radio_line() != "")
	p.global_position = main.mission.exit_pos + Vector2(0, -2)
	await get_tree().create_timer(main.mission.EXTRACT_TIME + 1.0).timeout
	check.call("ewakuacja przy nowym wyjściu → SUCCESS", main.mission.phase == MISSION_SCRIPT.Phase.SUCCESS)
	main._restart_mission(true)
	await get_tree().create_timer(0.8).timeout
	check.call("restart: radio zresetowane", main.mission.finale_radio_line() == "" and main.mission.finale_clock == 0.0)
	check.call("restart: grupy finału zniknęły", main.level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("Finale")).is_empty())
	check.call("restart: rampa znów wolna, droga wraca, finał zresetowany (finale=%s)" % str(main.mission.finale),
		not main.level._is_solid(237, 30) and through.call(main.level.nav.find_path(hall, ramp_pre)) and not main.mission.finale and main.mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	check.call("restart: graf „po zawale” przygotowany znowu (następny zawał też bez przestoju)", main.level._nav_after != null)
	check.call("W5 restart: stempel sztolni znów stoi, chodnik wolny", main.level.get_node_or_null("Support1") != null and bool(main.level.get_node("Support1").get("intact"))
		and main.level._opened_walls.has("Rubble1") and float(adit_len.call()) > 0.0 and float(adit_len.call()) < 300.0)
	print("[FINALE-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Test drezyny (--host --mission=z1_m2 --ridetest): generatory → zasilenie, wejście na pokład, pompowanie (gracz jedzie
## razem z platformą), dojazd do końca toru, wyjście → SUCCESS. Wrogowie zamrożeni.
func _ride_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var fails := [0]
	var check := func(label: String, ok: bool) -> void:
		print("[RIDE-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	var p: Node2D = main._players.get_node_or_null("1")
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	var car: AnimatableBody2D = get_tree().get_first_node_in_group("handcar")
	check.call("drezyna istnieje, bez zasilania", car != null and not car.enabled)
	for g in get_tree().get_nodes_in_group("generators"):
		g._start()
	await get_tree().create_timer(0.3).timeout
	check.call("po generatorach: EXTRACT, drezyna zasilona", main.mission.phase == MISSION_SCRIPT.Phase.EXTRACT and car.enabled)
	var x0: float = car.global_position.x
	p.global_position = car.global_position + Vector2(0, -8)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	check.call("gracz stoi na pokładzie (stan: %s)" % car.local_state, car.aboard(p) and car.local_state == "aboard")
	Input.action_press("interact")
	await _ride_test_rhythm(car, p, check)
	await _ride_test_bot(car, check)
	check.call("pompowanie: prędkość %.0f px/s, drezyna ruszyła o %.0f px" % [car.speed, x0 - car.global_position.x], car.speed > 60.0 and car.global_position.x < x0 - 60.0 and p.pumping)
	check.call("gracz jedzie z drezyną (odległość %.0f px)" % absf(p.global_position.x - car.global_position.x), car.aboard(p))
	var t := 0.0
	while not car.arrived and t < 75.0:
		await get_tree().create_timer(0.5).timeout
		t += 0.5
		if int(t * 2) % 10 == 0:
			print("[RIDE-TEST] t=%.0f car.x=%.0f speed=%.0f power=%.1f | p=(%.0f,%.0f) aboard=%s pumping=%s dead=%s" % [t, car.global_position.x, car.speed, car.power, p.global_position.x, p.global_position.y, str(car.aboard(p)), str(p.pumping), str(p.dead)])
	Input.action_release("interact")
	check.call("dojazd do końca toru po %.0f s (x=%.0f, cel %.0f)" % [t, car.global_position.x, car.end_x], car.arrived and absf(car.global_position.x - car.end_x) < 2.0)
	check.call("gracz nadal na pokładzie po całej jeździe", car.aboard(p))
	await get_tree().create_timer(0.5).timeout
	_ride_test_gun(p, false, check)
	check.call("szarpnięcie przy dojeździe (E4): licznik %d, spadek prędkości %.0f px/s" % [int(car.jolt), float(car.jolt_dv)], int(car.jolt) == 1 and float(car.jolt_dv) > 60.0)
	var bot_end: Node2D = _ride_test_bot_node()
	await get_tree().create_timer(0.3).timeout
	if bot_end != null:
		check.call("po dojeździe bot puszcza rączkę (poza %d)" % int(bot_end.work_pose), int(bot_end.work_pose) == 0)
	p.global_position = main.mission.exit_pos + Vector2(0, -2)
	await get_tree().create_timer(main.mission.EXTRACT_TIME + 1.0).timeout
	check.call("wyjście → SUCCESS", main.mission.phase == MISSION_SCRIPT.Phase.SUCCESS)
	print("[RIDE-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])

## Broń z rąk pompującego `p` (tylko z `--char3dheadless`, bez niej nie ma modelu): przy rączce wisi na plecach albo tkwi w kaburze (`away`), po
## puszczeniu wraca do dłoni, a widać ją zawsze dokładnie raz.
func _ride_test_gun(p: Node2D, away: bool, check: Callable) -> void:
	var c3d: Node2D = p.c3d
	if c3d == null:
		if "--char3dheadless" in OS.get_cmdline_user_args():
			check.call("model postaci mimo `--char3dheadless`", false)
		return
	var n := 0
	for g in [[c3d._gun_key, c3d._gun], [c3d._stowed_key, c3d._stowed], ["p64", c3d._sidearm], [c3d._tool_key, c3d._tool]]:
		n += int(g[0] == c3d._gun_key and g[1] != null and g[1].visible)
	check.call("%s: broń %s %s, widać ją %d raz" % ["bot" if p.is_bot else "gracz", c3d._gun_key, "odłożona" if c3d._gun_away >= 1.0 else "w dłoniach" if c3d._gun_away <= 0.0 else "w drodze", n],
		n == 1 and c3d._gun_away == (1.0 if away else 0.0))

func _ride_test_bot_node() -> Node2D:
	for q in main._players.get_children():
		if bool(q.get("is_bot")):
			return q
	return null

## Bot w `--ridetest` (HANDCAR_RIDE_PLAN.md E4): gdy człowiek pompuje przy rączce wschodniej, bot na pokładzie bierze wolną zachodnią —
## stoi przy `pump_spot(-1)` (≤ 1 px), w pozie STAND, przodem do przegubu (na wschód). Miejsca pasażerów (`slot_x`) są poza przegubem.
func _ride_test_bot(car: Node2D, check: Callable) -> void:
	var offs := []
	for i in 3:
		offs.append(float(car.slot_x(i)) - car.global_position.x)
	check.call("miejsca pasażerów poza przegubem i rączkami (%s px)" % str(offs), offs.all(func(o: float) -> bool: return absf(o) >= 25.0 and absf(o) <= 40.0))
	var bot := _ride_test_bot_node()
	if bot == null:
		check.call("bot w sesji (E4)", false)
		return
	var ps := {}
	var t := 0.0
	while t < 10.0:
		await get_tree().create_timer(0.25).timeout
		t += 0.25
		ps = bot.call("_pump_slot")
		if not ps.is_empty() and absf(bot.global_position.x - float(car.pump_spot(int(ps["side"])))) < 1.0:
			break
	bot.call("_char_anim")
	var side := int(ps.get("side", 0))
	check.call("bot przy wolnej rączce (E4): rączka %+d, stopy %.1f px od miejsca, poza %d, zwrot %.0f, po %.1f s" % [side,
		bot.global_position.x - float(car.pump_spot(side)) if side != 0 else NAN, int(bot.work_pose), float(bot.get("_facing")), t],
		side == -1 and absf(bot.global_position.x - float(car.pump_spot(-1))) < 1.0 and int(bot.work_pose) == 2 and float(bot.get("_facing")) > 0.0)
	await get_tree().create_timer(0.5).timeout
	for q: Node2D in [main._players.get_node("1"), bot]:
		_ride_test_gun(q, true, check)
	# Zmiana zajęcia w trakcie jazdy. Nieruchomy względem drezyny wróg na czas próby.
	var rider: Node2D = main._players.get_node("1")
	for facing in [-1.0, 1.0]:
		var one: Array[float] = [facing * 19.0]
		var two: Array[float] = [-19.0, 19.0]
		var edges: Array[float] = [-30.0, 30.0]
		check.call("osłona naprzeciw gracza (%d)" % facing, car._guard_dx(one, facing) == -facing * 30.0)
		check.call("obydwie rączki zajęte (%d)" % facing, car._guard_dx(two, facing) == facing * 36.0)
		check.call("pasażerowie na obu końcach (%d)" % facing, car._guard_dx(edges, facing) == facing * 12.0)
	# Nawet zatrzymany wróg mapy (np. Trzosek19) może się obudzić od hałasu.
	# Na czas pomiaru bot ma widzieć tylko kontrolowane zagrożenie.
	var hidden: Array[Node2D] = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node2D and e.visible:
			hidden.append(e)
			e.hide()
	main.level._add_enemy("RideThreat", "trzosek", car.global_position + Vector2(-110, 0))
	var threat: Node2D = main.level.get_node("RideThreat")
	threat.process_mode = Node.PROCESS_MODE_DISABLED
	threat.active = true
	threat.hp = 10000.0
	var gap := INF
	for danger in [true, false]:
		if not danger:
			threat.active = false
			threat.queue_free()
		var elapsed := 0.0
		while elapsed < 1.4:
			await get_tree().physics_frame
			elapsed += get_physics_process_delta_time()
			if danger:
				threat.global_position = car.global_position + Vector2(-110, 0)
			gap = minf(gap, rider.global_position.x - bot.global_position.x)
		var dx := bot.global_position.x - car.global_position.x
		if danger:
			check.call("bot puszcza drążek i osłania od zachodu (%.1f px)" % dx, not bot.pump_pose_on() and dx <= -25.0)
		else:
			check.call("bot wraca do wolnej rączki (%.1f px)" % dx, bot.pump_pose_on() and absf(bot.global_position.x - float(car.pump_spot(-1))) < 1.0)
	for e in hidden:
		if is_instance_valid(e):
			e.show()
	check.call("odstęp w trakcie osłony i powrotu (min. %.1f px)" % gap, gap >= 35.0)

## Rytm drezyny w `--ridetest` (HANDCAR_RIDE_PLAN.md E0–E1): przez pierwsze 5 s pompowania, klatka fizyki po klatce — koła toczą się bez
## poślizgu, póki nie dojdą do limitu obrotów (stroboskop szprych), i w dobrą stronę; dźwignia robi ok. 1 suw na sekundę przy prędkości
## przelotowej, jej sprite ma kąt z drogi, a koniec belki nie schodzi pod pokład; drążek rączki chodzi między biodrem a piersią postaci.
func _ride_test_rhythm(car: Node2D, p: Node2D, check: Callable) -> void:
	var roll_err := 0.0
	var roll_n := 0
	var w_max := 0.0
	var wrong_dir := 0
	var crossings := 0
	var cross_t := 0.0
	var prev_a := NAN
	var sprite_err := 0.0
	var h_lo := INF
	var h_hi := -INF
	var spd_sum := 0.0
	var spd_n := 0
	var wheel: Node2D = car._hd_wheels[0] if car._hd and not (car._hd_wheels as Array).is_empty() else null
	var lever: Node2D = car._hd_lever if car._hd else null
	var ride0: float = car.ride_x()
	var wa0: float = car._wheel_a
	var t := 0.0
	while t < 5.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		var ride: float = car.ride_x()
		var wa: float = car._wheel_a
		var d_ride := ride - ride0
		var d_w := wa - wa0
		ride0 = ride
		wa0 = wa
		if absf(d_ride) > 0.0001 and car.speed > 1.0:
			# obroty z drogi i prędkości, nie z kroku fizyki: stop-klatka trafienia (feel.gd) skraca krok gry, a drezyna jedzie wtedy wolniej
			w_max = maxf(w_max, absf(d_w) * car.speed / absf(d_ride))
			if d_w * d_ride < 0.0:
				wrong_dir += 1                                 # jedzie na zachód (droga rośnie) → kąt kół rośnie (w 3D przeciwnie do wskazówek)
			if car.speed < car.WHEEL_W_MAX * car.WHEEL_R * 0.9:
				roll_err = maxf(roll_err, absf(d_w * car.WHEEL_R - d_ride))
				roll_n += 1
		var a: float = car.lever_angle()
		if lever != null:
			sprite_err = maxf(sprite_err, absf(lever.rotation - a))
		if t > 2.0:                                            # prędkość przelotowa (rozpęd 0 → 115 px/s trwa ok. 1,4 s)
			spd_sum += car.speed
			spd_n += 1
			if not is_nan(prev_a) and signf(a) != signf(prev_a) and a != 0.0:
				crossings += 1
			cross_t += dt
			for side in [-1, 1]:
				var hr: Vector2 = car.handle_rel(side, Vector2(car.global_position.x, car.global_position.y))
				h_lo = minf(h_lo, hr.y)
				h_hi = maxf(h_hi, hr.y)
		prev_a = a
	var ps: Dictionary = p._pump_slot()
	var spot: float = car.pump_spot(1)
	var st: Array = p._char_anim()                             # wybór animacji jak w obrazie 3D (headless nie ma modelu, więc woła go test)
	check.call("miejsce przy rączce (E3): %s, stopy %.1f px od miejsca, stan %s, zwrot %+.0f" % ["rączka %+d, w głąb %.2f m" % [int(ps["side"]), float(ps["dz"])] if not ps.is_empty() else "brak", p.global_position.x - spot, String(st[0]), p._facing],
		not ps.is_empty() and int(ps["side"]) == 1 and float(ps["dz"]) == 0.0 and absf(p.global_position.x - spot) < 1.0 and String(st[0]) == "idle" and p._facing < 0.0)
	if wheel != null:
		check.call("koła: obrót sprite'a = kąt toczenia (%.3f rad)" % absf(wheel.rotation + car._wheel_a), absf(wheel.rotation + car._wheel_a) < 0.001)
	check.call("koła toczą się bez poślizgu do limitu obrotów (błąd %.4f px w %d klatkach)" % [roll_err, roll_n], roll_n >= 10 and roll_err < 0.01)
	check.call("koła: najwyżej %.1f rad/s (limit %.0f), %d klatek w złą stronę" % [w_max, car.WHEEL_W_MAX, wrong_dir], w_max <= car.WHEEL_W_MAX + 0.01 and wrong_dir == 0)
	var v := spd_sum / maxf(float(spd_n), 1.0)
	var hz := float(crossings) * 0.5 / maxf(cross_t, 0.001)
	check.call("dźwignia: %.2f suwu/s przy %.0f px/s (oczekiwane %.2f, człowiek ok. 1)" % [hz, v, v / car.STROKE_PX], absf(hz - v / car.STROKE_PX) < 0.2 and hz > 0.8 and hz < 1.35)
	if lever != null:                                          # sprite'y HD (bez nich, np. headless, nie ma też dźwigni w obrazie 3D)
		check.call("dźwignia: sprite ma kąt z drogi (różnica %.4f rad)" % sprite_err, sprite_err < 0.001)
	var pivot_h: float = -car.LEVER_PIVOT.y - car.DECK_TOP
	var low: float = pivot_h - 16.2 * sin(car.LEVER_AMP) - 4.0 * cos(car.LEVER_AMP)       # spód końca belki (model 32,4 px, spód 4 px pod osią)
	check.call("dźwignia: koniec belki %.1f px nad pokładem w dolnym położeniu" % low, low > 0.5)
	var m := 1.8 / 22.0
	check.call("drążek rączki: %.2f–%.2f m nad pokładem (biodro–pierś postaci 1,8 m)" % [h_lo * m, h_hi * m], h_lo * m > 0.65 and h_hi * m < 1.5 and h_hi - h_lo > 6.0)

## Test sieciowy drezyny, strona hosta (--host --mission=z1_m2 --ridehost): czeka na klienta, zasila drezynę
## i obserwuje, czy ruszyła od pompowania KLIENTA (host sam nie wsiada).
func _ride_host_test() -> void:
	var waited := 0.0
	while main._players.get_child_count() < 3 and waited < 15.0:      # host + bot + klient
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
	for e in get_tree().get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)
	var car: AnimatableBody2D = get_tree().get_first_node_in_group("handcar")
	var x0: float = car.global_position.x
	for g in get_tree().get_nodes_in_group("generators"):
		g._start()
	for i in 8:
		await get_tree().create_timer(3.0).timeout
		print("[RIDE-HOST] t=%d car.x=%.0f speed=%.0f power=%.1f enabled=%s arrived=%s" % [(i + 1) * 3, car.global_position.x, car.speed, car.power, str(car.enabled), str(car.arrived)])
	var ok: bool = car.global_position.x < x0 - 300.0
	print("[RIDE-HOST] %s (drezyna przejechała %.0f px dzięki pompowaniu klienta)" % ["PASS" if ok else "FAIL", x0 - car.global_position.x])

## Strona klienta (--join=IP --rideclient): po zasileniu drezyny wsiada własnym graczem i pompuje.
func _ride_client_test() -> void:
	var car: AnimatableBody2D = null
	var waited := 0.0
	while waited < 30.0:
		await get_tree().create_timer(0.5).timeout
		waited += 0.5
		car = get_tree().get_first_node_in_group("handcar")
		if car != null and car.enabled:
			break
	if car == null or not car.enabled:
		print("[RIDE-CLIENT] FAIL: drezyna nie została zasilona u klienta")
		return
	var p: Node2D = main._players.get_node_or_null(str(multiplayer.get_unique_id()))
	p.global_position = car.global_position + Vector2(10, -8)
	p.velocity = Vector2.ZERO
	await get_tree().create_timer(0.6).timeout
	Input.action_press("interact")
	for i in 8:
		await get_tree().create_timer(2.5).timeout
		print("[RIDE-CLIENT] t=%.1f car.x=%.0f speed=%.0f aboard=%s pumping=%s | moja pozycja względem drezyny dx=%.0f" % [(i + 1) * 2.5, car.global_position.x, car.speed, str(car.aboard(p)), str(p.pumping), p.global_position.x - car.global_position.x])
	Input.action_release("interact")

## Test map (--maptest): dla każdej misji kampanii sprawdza kształt siatki i że z punktów startu da się dojść (po grafie
## nawigacji, z uwzględnieniem skoków i spadania) do wszystkich celów, wrogów, przedmiotów i wyjść oraz wrócić na start.
## Test mieszczenia się menu pauzy w każdym języku (--uifittest, tools/test_ui_fit.gd): kończy grę kodem 1 przy błędach.
func _ui_fit_test() -> void:
	await get_tree().process_frame
	var fails: int = await load("res://tools/test_ui_fit.gd").new().run(main)
	get_tree().quit(1 if fails > 0 else 0)

## Test Nocnego Dyżuru: przechodzi całą serię (5 × sukces), sprawdza modyfikatory i skalowanie, potem porażkę
## i nową serię. Rekordy w Settings zostają przywrócone. --nightshift --host --shifttest
func _shift_test() -> void:
	await get_tree().create_timer(1.0).timeout
	var best_c: int = Settings.shift_best_cleared
	var best_t: float = Settings.shift_best_time
	var fails := [0]                      # tablica: lambda kopiuje liczby, a tablicę współdzieli
	var check := func(label: String, ok: bool) -> void:
		print("[SHIFT-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])
		if not ok:
			fails[0] += 1
	check.call("start: seria aktywna, misja 1, bez modyfikatorów", NightShift.active and NightShift.stage == 1 and NightShift.mods.is_empty())
	check.call("start: HP wrogów ×1,00", is_equal_approx(NightShift.hp_mult(), 1.0))
	for st in range(1, NightShift.MISSIONS + 1):
		var want: int = NightShift.MODS_PER_MISSION[st - 1]
		check.call("misja %d: %d modyfikatorów (%s), HP ×%.2f" % [st, NightShift.mods.size(), NightShift.mod_names(), NightShift.hp_mult()],
			NightShift.stage == st and NightShift.mods.size() == want and is_equal_approx(NightShift.hp_mult(), 1.0 + NightShift.HP_STEP * (st - 1)))
		main.mission.elapsed = 60.0
		main.mission._success()
		check.call("misja %d: sukces zaliczony (%d)" % [st, main.mission.shift_cleared], main.mission.shift_cleared == st)
		if st < NightShift.MISSIONS:
			main.mission.shift_advance()
			main._restart_mission(true)
	check.call("po 5 misjach: seria ukończona, czas serii 300 s", main.mission.shift_complete() and is_equal_approx(main.mission.shift_time, 300.0))
	main.mission.shift_advance()
	main._restart_mission(true)
	check.call("Enter po serii: nowa seria od misji 1", NightShift.stage == 1 and main.mission.shift_cleared == 0 and main.mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	main.mission.elapsed = 30.0
	main.mission._success()
	main.mission.shift_advance()
	main._restart_mission(true)
	main.mission.elapsed = 12.0
	main.mission.fail_shift()
	check.call("wipe: seria zakończona (FAILED), 1 misja ukończona", main.mission.phase == MISSION_SCRIPT.Phase.FAILED and main.mission.shift_cleared == 1)
	main.mission.shift_advance()
	main._restart_mission(true)
	check.call("Enter po porażce: nowa seria", NightShift.stage == 1 and main.mission.shift_cleared == 0 and main.mission.phase == MISSION_SCRIPT.Phase.OBJECTIVE)
	# modyfikatory: wartości systemowe
	NightShift.mods = ["overload", "famine", "leak", "thin"]
	check.call("modyfikatory: start 50, ammo ×0,5, hałas ×1,5, Stalker 45/15",
		is_equal_approx(NightShift.start_noise(20.0), 50.0) and is_equal_approx(NightShift.ammo_mult(), 0.5)
		and is_equal_approx(NightShift.noise_mult(), 1.5) and is_equal_approx(NightShift.awake_threshold(60.0), 45.0)
		and is_equal_approx(NightShift.sleep_threshold(30.0), 15.0))
	NightShift.mods = []
	Settings.shift_best_cleared = best_c
	Settings.shift_best_time = best_t
	Settings._save()
	print("[SHIFT-TEST] %s (%d błędów)" % ["PASS" if fails[0] == 0 else "FAIL", fails[0]])
