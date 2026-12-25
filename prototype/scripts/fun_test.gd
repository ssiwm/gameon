extends "res://scripts/stalker_test.gd"
## Test headless pakietu P0 z FUN_PLAN.md:
##
##   godot --headless --path . -- --host --funtest --autoquit=60
##
## 1. Ucieczka o włos: zamach Stalkera, który chybi człowieka tuż obok, liczy się raz na CLOSE_CALL_GAP s (licznik Stalkera,
##    `player_stats.escapes`, impuls `Feel.close_call` u lokalnego gracza); chybienie z daleka się nie liczy; MISS_COOLDOWN = ATTACK_COOLDOWN.
## 2. Wabik: udane Q przytrzymuje Stalkera na miejscu wabika — nowy hałas go nie zawraca, dopóki trwa `lure_left`; `break_lure`
##    (snop latarki) zwalnia go; `player_stats.lures` liczy wabik gracza.
## 3. Wyróżnienia: `Mission.awards` (GHOST, MEDIC, BAIT, CLOSE SHAVE, BUTCHER, progi, pojedynka).
## 4. Punkt kontrolny: zniszczone gniazda → faza BOSS zapisuje pozycje; wipe w walce wraca do niej (gniazda zostają zniszczone,
##    próba +1, Żyła śpi i budzi się po CHECKPOINT_GRACE s), a nie na start mapy.
## 5. Następna misja z karty wyniku: po sukcesie `_continue_without_hub` ładuje następną misję kampanii z pominięciem kryjówki.
## P1: 6. hałas wrogów ("enemy") podnosi Uwagę najwyżej z budżetu, krzyk Podsłuchacza ("alarm") bez limitu; 7. Uwaga na 100 przez PEAK_HOLD s
## opada do PEAK_RELEASE i zaczyna się oddech (pół hałasu); 8. pancerz zbija strzał śrutem raz, nie każdą śrucinę;
## 9. skrzynia mocy: dotknięcie daje broń poza slotami z przydziałem naboi, bez przeładowania i zmiany broni, druga skrzynia nie działa,
##    po ostatnim naboju wraca broń ze slotu, a licznik serwera się zeruje.
## P2: 10. cichy cel — premia za Uwagę < 60 przez cały cel, toast przy utracie; 11. sejf — wyważanie trzymanym [E] jest głośne,
##    otwarcie dodaje łup i łoskot, odejście przerywa pracę, restart zamyka sejf.
## Opinia testera 2026-10-29: 12. obrażenia Żyły — wybuch nie jest „z góry”, w zamkniętą paszczę wchodzi BLAST_CLOSED_MULT, pocisk
##    z góry nadal 5%, śrucina waży PELLET_MULT.
## Analiza 1.3 (2026-11-11, 1.7.551): 13. zniszczone gniazdo → odrodzenie po wykrwawieniu przy nim, nie na starcie mapy;
##    14. dwie skrytki (cel poboczny) — znaleziona przed wipe'em w walce z Żyłą nie wraca po restarcie od punktu kontrolnego,
##    nieznaleziona zostaje, obie → cel poboczny zaliczony; 15. Żyła pluje dalej (SPIT_RANGE_FAR), gdy nikt nie stoi w zasięgu
##    jej ataków przez IDLE_FAR s, a wcześniej milczy.
## Mapa 1.3 (gniazda, Żyła, Stalker). Zwykli wrogowie usunięci, bot i Dyrektor stoją. Wynik: linie [FUN-TEST] i kod wyjścia.

const Mission := preload("res://scripts/mission.gd")
const Combat := preload("res://scripts/combat.gd")
const Weapons := preload("res://scripts/weapons.gd")

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[FUN-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func info(label: String) -> void:
	print("[FUN-TEST] INFO  %s" % label)

func _finish() -> void:
	print("[FUN-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func run(m: Node2D) -> void:
	main = m
	level = m.level
	await get_tree().create_timer(1.0).timeout
	player = m.get_node("Players").get_node_or_null("1")
	stalker = level.get_node_or_null("Stalker")
	check("mapa 1.3 ma Stalkera, gracza, gniazda i Żyłę", stalker != null and player != null and m.mission.kind == "nests"
		and get_tree().get_first_node_in_group("boss") != null)
	if stalker == null or player == null:
		_finish()
		return
	_quiet_world()
	await get_tree().create_timer(0.3).timeout
	var ground := _longest_run(["dirt", "concrete"])
	if int(ground.get("len", 0)) >= 16:
		await _close_call(ground)
		await _lure(ground)
	else:
		check("pas gruntu do testu Stalkera", false)
	_awards()
	await _enemy_noise()
	await _peak()
	await _pellet_armor()
	await _power_crate()
	await _silent_run()
	await _strongbox()
	await _nest_fire()
	await _nest_respawn()
	await _stash_first()
	await _checkpoint()
	await _stash_second()
	await _vein_damage()
	await _vein_far_spit()
	await _skip_hub()
	_finish()

## Jak stalker_test._isolate, ale gniazda i Żyła zostają (punkt kontrolny i sukces misji).
func _quiet_world() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e != stalker and not e.is_in_group("nests") and not e.is_in_group("boss"):
			e.queue_free()
	for p in get_tree().get_nodes_in_group("players"):
		if p != player:
			p.set_physics_process(false)
			p.set_process(false)
			p.global_position = Vector2(-4000, -4000)
	Director.set_process(false)

func _stats() -> Dictionary:
	return main.mission._stat(player)

# ---------------------------------------------------------------- 1. ucieczka o włos

## Zamach w toku na gracza stojącego `dist` px od Stalkera; czeka, aż się rozstrzygnie.
func _swing_at(dist: float) -> void:
	_place_stalker(stalker.global_position)
	_place_player(stalker.global_position + Vector2(dist, 0))
	stalker._windup = 0.05
	stalker._windup_duration = 0.05
	stalker._windup_target = player
	stalker.winding = true
	await _ticks(6)

func _close_call(ground: Dictionary) -> void:
	check("pudło nie skraca przerwy przed kolejnym zamachem (MISS_COOLDOWN %.1f = ATTACK_COOLDOWN %.1f)" % [stalker.MISS_COOLDOWN, stalker.ATTACK_COOLDOWN],
		is_equal_approx(stalker.MISS_COOLDOWN, stalker.ATTACK_COOLDOWN))
	var mid: Vector2 = (ground["a"] + ground["b"]) * 0.5
	_wake(mid)
	stalker.awake = true
	_place_stalker(mid)
	player.set_physics_process(false)            # pozycję trzyma test: gracz nie spada ani nie odchodzi w trakcie zamachu
	var before: int = stalker.close_calls
	var esc0: int = int(_stats()["escapes"])
	Feel.close_call = 0.0
	var reach: float = stalker.REACH_STAND + stalker.REACH_SLACK + stalker.LUNGE * Difficulty.m("stalker_lunge")   # od 1.7.813 cios z wypadem (E1 S1)
	await _swing_at(reach + 8.0)
	check("chybienie tuż obok = ucieczka o włos (licznik %d → %d)" % [before, stalker.close_calls], stalker.close_calls == before + 1)
	check("ucieczka na koncie gracza (escapes %d → %d)" % [esc0, int(_stats()["escapes"])], int(_stats()["escapes"]) == esc0 + 1)
	check("impuls efektu u lokalnego gracza (Feel.close_call = %.2f)" % Feel.close_call, Feel.close_call > 0.5)
	stalker._attack_timer = 0.0
	await _swing_at(reach + 8.0)
	check("druga ucieczka w ciągu %.0f s się nie liczy (licznik %d)" % [stalker.CLOSE_CALL_GAP, stalker.close_calls], stalker.close_calls == before + 1)
	stalker._close_at.clear()
	stalker._attack_timer = 0.0
	await _swing_at(reach + stalker.CLOSE_CALL_R + 30.0)
	check("chybienie z daleka nie jest ucieczką (licznik %d)" % stalker.close_calls, stalker.close_calls == before + 1)
	player.set_physics_process(true)

# ---------------------------------------------------------------- 2. wabik

func _lure(ground: Dictionary) -> void:
	var a: Vector2 = ground["a"]
	var b: Vector2 = ground["b"]
	_wake((a + b) * 0.5)
	stalker.awake = true
	_place_stalker((a + b) * 0.5)
	stalker._close_at.clear()
	NoiseMgr.overcharge_charges = 2
	NoiseMgr._q_log.clear()
	var lures0: int = int(_stats()["lures"])
	var ok := NoiseMgr.use_overcharge(a, player)
	await _ticks(3)
	check("udane Q przytrzymuje Stalkera (lure_left %.1f s)" % NoiseMgr.lure_left, ok and NoiseMgr.lure_left > NoiseMgr.LURE_LOCK - 1.0)
	check("Stalker idzie do wabika", stalker.target_pos.distance_to(a) < 2.0)
	check("wabik na koncie gracza (lures %d → %d)" % [lures0, int(_stats()["lures"])], int(_stats()["lures"]) == lures0 + 1)
	NoiseMgr.add_noise(10.0, b)
	await _ticks(3)
	check("w czasie przytrzymania nowy hałas go nie zawraca (cel x=%.0f, wabik x=%.0f)" % [stalker.target_pos.x, a.x], stalker.target_pos.distance_to(a) < 2.0)
	var breaks := []
	var on_light := func() -> void: breaks.append(NoiseMgr.lure_left)
	NoiseMgr.lure_broken_by_light.connect(on_light)
	var flash0: bool = player.flashlight
	var aim0: Vector2 = player.aim_dir
	player.set_physics_process(false)
	_place_player(stalker.global_position + Vector2(-48.0, 0.0))
	player.aim_dir = Vector2(48.0, -11.0).normalized()
	player.flashlight = true
	stalker._lit_cd = 0.0
	await _ticks(3)
	check("snop latarki przerywa wabik i raz podaje powód", breaks == [0.0])
	check("HUD zastępuje sukces i odliczanie informacją o świetle", Msg.has("hud.lure.light") and not Msg.has("hud.lured") and not Msg.has("hud.noise.lured"))
	player.flashlight = false
	NoiseMgr.add_noise(10.0, b)
	await _ticks(3)
	check("po przerwaniu (snop latarki) znów idzie na hałas", NoiseMgr.lure_left <= 0.0 and stalker.target_pos.distance_to(b) < 2.0)
	var second_lure := NoiseMgr.use_overcharge(b, player) and NoiseMgr.lure_left > 0.0
	NoiseMgr.calm()
	check("uspokojenie kończy wabik bez komunikatu o świetle", second_lure and NoiseMgr.lure_left == 0.0 and breaks.size() == 1 and not Msg.has("hud.lure.light"))
	NoiseMgr.lure_left = 0.01
	await _ticks(3)
	for _i in 2:                                         # wabik odlicza czas w _process, a trzy kroki fizyki mogą zmieścić się w jednej klatce
		await get_tree().process_frame
	check("wygaśnięcie wabika nie zgłasza światła", NoiseMgr.lure_left == 0.0 and breaks.size() == 1)
	NoiseMgr.lure_broken_by_light.disconnect(on_light)
	player.flashlight = flash0
	player.aim_dir = aim0
	player.set_physics_process(true)
	_sleep()
	await _ticks(3)

# ---------------------------------------------------------------- 3. wyróżnienia

func _awards() -> void:
	var team := {
		1: {"name": "P1", "kills": 12, "revives": 2, "escapes": 0, "lures": 1, "noise": 80.0},
		2: {"name": "P2", "kills": 30, "revives": 0, "escapes": 3, "lures": 0, "noise": 20.0},
	}
	var got := {}
	for r in Mission.awards(team, true):
		got[r[0]] = r[1]
	check("drużyna: GHOST P2, MEDIC P1, BAIT P1, CLOSE SHAVE P2, BUTCHER P2 (%s)" % str(got),
		got == {"ghost": "P2", "medic": "P1", "bait": "P1", "close_shave": "P2", "butcher": "P2"})
	var flat := {1: {"name": "P1", "kills": 0, "noise": 5.0}, 2: {"name": "P2", "kills": 0, "noise": 5.4}}
	check("bez różnic i zer nie ma wyróżnień", Mission.awards(flat, true).is_empty())
	var solo := {1: {"name": "P1", "kills": 4, "noise": 9.0}}
	var ids_quiet: Array = Mission.awards(solo, false).map(func(r: Array) -> String: return r[0])
	var ids_loud: Array = Mission.awards(solo, true).map(func(r: Array) -> String: return r[0])
	check("pojedynka: GHOST tylko, gdy Stalker spał (%s / %s)" % [str(ids_quiet), str(ids_loud)], ids_quiet == ["ghost", "butcher"] and ids_loud == ["butcher"])

# ---------------------------------------------------------------- 6–8. P1: hałas wrogów, oddech, pancerz a śrut

func _enemy_noise() -> void:
	stalker.set_physics_process(false)
	NoiseMgr.level = 20.0
	NoiseMgr._enemy_budget = NoiseMgr.ENEMY_NOISE_CAP
	var far := player.global_position + Vector2(300, 0)
	for i in 4:
		NoiseMgr.add_noise(7.0, far, "enemy")             # cztery szarże Wołka naraz: 28 surowego hałasu
	var got: float = NoiseMgr.level - 20.0
	check("hałas wrogów z limitem: 4 × 7 → +%.1f Uwagi (budżet %.0f)" % [got, NoiseMgr.ENEMY_NOISE_CAP], got <= NoiseMgr.ENEMY_NOISE_CAP + 0.01 and got > 0.0)
	check("słuch dostaje zdarzenie bez zmian (głośność %.0f, pozycja)" % NoiseMgr.last_noise_amount, is_equal_approx(NoiseMgr.last_noise_amount, 7.0) and NoiseMgr.last_noise_pos.distance_to(far) < 1.0)
	var before: float = NoiseMgr.level
	NoiseMgr.add_noise(14.0, far, "alarm")
	check("krzyk Podsłuchacza bez limitu (+%.1f)" % (NoiseMgr.level - before), NoiseMgr.level - before >= 14.0 * Difficulty.m("noise") - 0.01)
	await get_tree().create_timer(1.0).timeout
	check("budżet się odnawia (%.1f po 1 s)" % NoiseMgr._enemy_budget, NoiseMgr._enemy_budget >= NoiseMgr.ENEMY_NOISE_RATE * 0.8)
	NoiseMgr.level = 0.0

func _peak() -> void:
	NoiseMgr.breath_left = 0.0
	NoiseMgr.level = NoiseMgr.MAX_LEVEL
	NoiseMgr._peak_t = NoiseMgr.PEAK_HOLD - 0.2
	await get_tree().create_timer(0.4).timeout
	check("Uwaga na 100 przez %.0f s opada do %.0f (jest %.1f)" % [NoiseMgr.PEAK_HOLD, NoiseMgr.PEAK_RELEASE, NoiseMgr.level],
		NoiseMgr.level <= NoiseMgr.PEAK_RELEASE + 0.01 and NoiseMgr.level > NoiseMgr.PEAK_RELEASE - 5.0)
	check("zaczyna się oddech (%.1f s)" % NoiseMgr.breath_left, NoiseMgr.breath_left > NoiseMgr.BREATH_TIME - 1.0)
	var before: float = NoiseMgr.level
	NoiseMgr.add_noise(10.0, player.global_position + Vector2(300, 0), "shot:m83")
	var got: float = NoiseMgr.level - before
	check("w oddechu hałas liczy się w połowie (10 → +%.1f)" % got, absf(got - 10.0 * Difficulty.m("noise") * NoiseMgr.BREATH_MULT) < 0.3)
	NoiseMgr.breath_left = 0.0
	NoiseMgr.level = 0.0

func _pellet_armor() -> void:
	var w: Node2D = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
	w.name = "FunWolek"
	w.kind = "wolek"
	w.position = player.global_position + Vector2(400, -4)
	level.add_child(w)
	await _ticks(2)
	w.set_physics_process(false)
	var hp0: float = w.hp
	Combat.apply(w, Combat.make_info(Weapons.SPREAD12, 7.0, w.global_position + Vector2(-4, -6), Vector2.RIGHT, 1, "bullet"))
	var pellet: float = hp0 - w.hp
	check("śrucina SPREAD-12 w Wołka: 7 → %.2f (pancerz 3 dzielony na 5 śrucin)" % pellet, absf(pellet - (7.0 - 3.0 / 5.0)) < 0.01)
	hp0 = w.hp
	Combat.apply(w, Combat.make_info(Weapons.M83, 8.0, w.global_position + Vector2(-4, -6), Vector2.RIGHT, 1, "bullet"))
	check("kula M-83 bez zmian: 8 → %.2f" % (hp0 - w.hp), absf((hp0 - w.hp) - 5.0) < 0.01)
	w.queue_free()

# ---------------------------------------------------------------- 9. skrzynia mocy (P1.3)

func _power_crate() -> void:
	var wc: Node = player.weapons
	var before: int = int(wc.loadout[wc.slot])
	level._add_map_item("FunPower", "power", Weapons.GNIEW4, player.global_position + Vector2(0, 2), 3)
	await get_tree().create_timer(1.2).timeout
	check("skrzynia mocy: broń WRATH-4 w rękach poza slotami (%s, %d naboje)" % [wc.cur().name, wc.mag_of(wc.cur().id)],
		wc.power_active() and wc.cur().id == Weapons.GNIEW4 and wc.mag_of(Weapons.GNIEW4) == 3 and int(player.weapon) == Weapons.GNIEW4)
	check("zestaw bez zmian (slot %d = %s)" % [wc.slot, Weapons.def(int(wc.loadout[wc.slot])).name], int(wc.loadout[wc.slot]) == before)
	check("skrzynia zniknęła", level.get_node_or_null("FunPower") == null or level.get_node("FunPower").is_queued_for_deletion())
	check("bez przeładowania i zmiany broni", not wc.try_reload() and (func() -> bool: wc.select_slot((wc.slot + 1) % 3); return wc.power_active() and int(wc.loadout[wc.slot]) == before).call())
	check("druga broń mocy nie wchodzi, dopóki trwa pierwsza", not wc.server_grant_power(Weapons.SOKOL6, 10))
	var t := 0.0
	while wc.power_active() and t < 8.0:
		if wc.cd <= 0.0 and wc.state == wc.State.READY:
			wc.sim_press = true
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	check("po ostatnim naboju wraca broń ze slotu (%s, po %.1f s)" % [wc.cur().name, t], not wc.power_active() and wc.cur().id == before and int(player.weapon) == before)
	check("licznik serwera wyzerowany, można wziąć następną skrzynię", wc._srv_power_left == 0 and wc._srv_power_w == -1)

# ---------------------------------------------------------------- 10–11. P2: cichy cel, sejf

func _silent_run() -> void:
	var mission: Node = main.mission
	NoiseMgr.level = 10.0
	mission.peak_noise = 10.0
	mission._silent_lost_sent = false
	var base: int = mission.scrap_bonus()
	check("cichy cel liczy się w 1.3 i jest dotrzymany przy szczycie 10", mission.silent_counts() and mission.silent_ok())
	check("premia złomu +%d za cichy cel" % Scrap.BONUS_SILENT, Scrap.BONUS_SILENT > 0)
	NoiseMgr.level = 65.0
	await _ticks(3)
	check("Uwaga 65 w trakcie celu: cichy cel stracony (szczyt %d), toast wysłany" % int(mission.peak_noise), not mission.silent_ok() and mission._silent_lost_sent)
	check("premia złomu spada o %d (%d → %d)" % [Scrap.BONUS_SILENT, base, mission.scrap_bonus()], base - mission.scrap_bonus() == Scrap.BONUS_SILENT)
	NoiseMgr.level = 0.0

func _strongbox() -> void:
	var box: Node2D = (load("res://scripts/strongbox.gd") as GDScript).new()
	box.name = "FunStrongbox"
	box.value = 40
	box.position = level.to_local(player.global_position + Vector2(6, 0))
	level.add_child(box)
	await _ticks(2)
	NoiseMgr.level = 0.0
	NoiseMgr.breath_left = 0.0
	var loot0: int = Scrap.loot
	box.set_worker(int(player.player_id), true)
	await get_tree().create_timer(box.PRY_TIME * 0.5).timeout
	# po 1,5 s: +3/s wyważania (porcjami po 0,5) − 1,5/s zaniku ≈ 2,0–2,25 zależnie od fazy porcji — próg 2,0 zawodził (1,9); bez hałasu byłoby 0
	check("wyważanie trwa i hałasuje (postęp %.2f, Uwaga %.1f)" % [box.progress, NoiseMgr.level], box.progress > 0.3 and box.progress < 1.0 and NoiseMgr.level > 1.0)
	box.set_worker(int(player.player_id), false)
	var p_stop: float = box.progress
	await get_tree().create_timer(0.6).timeout
	check("puszczony [E]: postęp się cofa (%.2f → %.2f)" % [p_stop, box.progress], box.progress < p_stop)
	box.set_worker(int(player.player_id), true)
	await get_tree().create_timer(box.PRY_TIME + 0.4).timeout
	check("sejf otwarty: łup +%d (%d → %d), łoskot (Uwaga %.1f)" % [box.value, loot0, Scrap.loot, NoiseMgr.level],
		box.opened and Scrap.loot - loot0 == box.value and NoiseMgr.level >= box.OPEN_BURST * Difficulty.m("noise") * 0.9)
	box.reset_strongbox()
	check("restart misji zamyka sejf", not box.opened and box.progress == 0.0)
	box.queue_free()
	NoiseMgr.level = 0.0

# ---------------------------------------------------------------- 4. punkt kontrolny

func _checkpoint() -> void:
	var mission: Node = main.mission
	stalker.set_physics_process(false)            # Stalker nie wtrąca się w walkę z Żyłą
	var nests := get_tree().get_nodes_in_group("nests")
	var nest0: Node2D = nests[0]
	_place_player(nest0.global_position + Vector2(0, -8))
	await get_tree().create_timer(1.0).timeout
	var cp: Vector2 = level.vein_checkpoint(0)    # hala Żyły (VEIN_PLAN.md §6.3): stały punkt w przedsionku, nie pozycja gracza
	Scrap.reset_loot()
	Scrap.add_loot(20)                            # łup sprzed walki: zostaje po wipe'ie na bossie (opinia testera 2026-10-29)
	var cands: Array = Scrap.find_candidates()
	var part_id: String = String(cands[0]) if not cands.is_empty() else ""
	if part_id != "":
		Scrap.find_part(part_id)
	for n in nests:
		n.take_bullet(n.global_position + Vector2(-10, 0), 999.0)
	await _ticks(5)
	Scrap.add_loot(7)                             # łup z samej walki: przepada
	player.battery = 10.0
	var boss: Node = get_tree().get_first_node_in_group("boss")
	check("zniszczone gniazda → faza BOSS z punktem kontrolnym", mission.phase == Mission.Phase.BOSS and mission.has_checkpoint())
	check("punkt kontrolny = stałe miejsce w przedsionku hali (%.0f px od niego)" % mission.checkpoint_pos(player).distance_to(cp),
		mission.checkpoint_pos(player).distance_to(cp) < 2.0 and not level.in_vein_arena(cp))
	check("gracz poza halą: Żyła czeka (śpi, nikt nie wszedł)", boss != null and int(boss.state) == 0 and bool(boss.waiting))
	var spawn: Vector2 = level.spawn_for(int(player.display_id))
	check("punkt kontrolny daleko od startu mapy (%.0f px)" % cp.distance_to(spawn), cp.distance_to(spawn) > 120.0)
	var att: int = mission.attempts
	main._solo_falls = 1                          # sam bez bota (settings.cfg gracza): pierwszy upadek byłby wykrwawieniem, a test chce wipe'u
	for c in main.get_node("Players").get_children():
		c.deliver_hit(99, c.global_position, "test")
	await get_tree().create_timer(main.WIPE_DELAY + 0.6).timeout
	var alive := 0
	for n in get_tree().get_nodes_in_group("nests"):
		alive += 1 if n.alive else 0
	check("wipe w walce: znów faza BOSS, próba %d → %d" % [att, mission.attempts], mission.phase == Mission.Phase.BOSS and mission.attempts == att + 1)
	check("gniazda zostały zniszczone (żywe: %d)" % alive, alive == 0)
	check("gracz w punkcie kontrolnym (%.0f px od niego), żywy" % player.global_position.distance_to(cp),
		player.global_position.distance_to(cp) < 24.0 and not player.dead)
	check("Żyła śpi po powrocie", boss != null and int(boss.state) == 0)
	check("łup sprzed walki zostaje (złom %d, część %s znaleziona=%s), z walki przepada" % [Scrap.loot, part_id, str(Scrap.found.has(part_id))],
		Scrap.loot == 20 and (part_id == "" or Scrap.found.has(part_id)))
	check("po wipe'ie pełna bateria latarki (%.0f s)" % player.battery, is_equal_approx(player.battery, player.BATTERY_MAX))
	await get_tree().create_timer(mission.CHECKPOINT_GRACE + 0.5).timeout
	check("Żyła czeka w hali, póki nikt nie wejdzie", boss != null and int(boss.state) == 0 and bool(boss.waiting))
	check("odrodzenie po wykrwawieniu też w punkcie kontrolnym", player._spawn_point.distance_to(cp) < 2.0)
	_place_player(level.vein_entry(0) + Vector2(40, 0))
	await _ticks(4)
	check("wejście do hali budzi Żyłę i zamyka bramę (jedyny człowiek w środku)", boss != null and int(boss.state) == 1 and bool(level.vein_gate_closed))
	check("przy zamkniętej bramie wykrwawiony wstaje za nią (%.0f px od wejścia)" % player._spawn_point.distance_to(level.vein_entry(0)),
		player._spawn_point.distance_to(level.vein_entry(0)) < 2.0)
	level.set_vein_gate(false, false)             # dalsze testy stawiają gracza poza halą (skrytka, dalekie plucie) — bez wciągania
	var vb: Node2D = get_tree().get_first_node_in_group("boss")
	if vb != null:
		vb._anchors.clear()                       # obrażenia i dalekie plucie sprawdzają Żyłę na stojąco (ruch: --veintest)
		vb.move = vb.Move.UP
		vb.sink = 0.0
		vb.emerge_mark = Vector2.INF
		vb.global_position = vb._home
		vb._set_hurt(true)
	for p in get_tree().get_nodes_in_group("players"):
		if p != player:
			p.global_position = Vector2(-4000, -4000)  # bot wciągnięty przez bramę wraca poza mapę (jak w _quiet_world)

# ---------------------------------------------------------------- 12b. płonące gniazdo (1.7.566)

## Plama ognia podpala gniazdo, a ono płonie samo co najmniej BURN_MIN s i traci HP; gracz poza zasięgiem — nic, w zasięgu — pół serca
## (`chip`); po wygaśnięciu gniazdo przestaje parzyć. Na końcu gniazdo wraca do stanu z początku (dalsze części testu go potrzebują).
func _nest_fire() -> void:
	stalker.set_physics_process(false)
	var nest: Node2D = get_tree().get_nodes_in_group("nests")[0]
	var full: int = player.max_hp()
	player.hp = full
	player.chip = 0.0
	_place_player(nest.global_position + Vector2(70, 0))
	await _ticks(2)
	var hp0: float = nest.hp
	level.spawn_fire_patch(nest.global_position + Vector2(0, -1), Weapons.HKM9, 1)
	await get_tree().create_timer(0.4).timeout
	for f in get_tree().get_nodes_in_group("fire_patches"):
		(f as Node).queue_free()                  # dalej gniazdo pali się samo
	check("płonące gniazdo: plama ognia je podpala i rani (HP %.0f → %.0f)" % [hp0, nest.hp], nest.burning() and nest.hp < hp0)
	await get_tree().create_timer(1.3).timeout
	check("płonące gniazdo: gracz 70 px dalej nie jest sparzony (HP %d, stłuczenie %.1f)" % [player.hp, player.chip], player.hp == full and player.chip == 0.0)
	_place_player(nest.global_position + Vector2(10, 0))
	await get_tree().create_timer(1.05).timeout
	var hurt := float(full - int(player.hp)) + float(player.chip)
	check("płonące gniazdo: gracz obok sparzony o pół serca na sekundę (strata %.1f)" % hurt, hurt >= 0.5 and hurt <= 1.0)
	check("płonące gniazdo: płonie samo co najmniej %.0f s po zgaszeniu plamy (HP %.0f)" % [nest.BURN_MIN, nest.hp], nest.burning() and nest.alive)
	_place_player(nest.global_position + Vector2(70, 0))
	await get_tree().create_timer(nest.BURN_MIN - 2.3 + 0.4).timeout
	var hp_out: float = nest.hp
	player.hp = full
	player.chip = 0.0
	_place_player(nest.global_position + Vector2(10, 0))
	await get_tree().create_timer(1.2).timeout
	check("płonące gniazdo: po wygaśnięciu nie płonie, nie traci HP i nie parzy (HP %.0f → %.0f, gracz %d)" % [hp_out, nest.hp, player.hp],
		not nest.burning() and nest.alive and absf(nest.hp - hp_out) < 0.01 and player.hp == full and player.chip == 0.0)
	nest.reset_enemy()
	player.hp = full
	player.chip = 0.0

# ---------------------------------------------------------------- 13. odrodzenie przy gnieździe (1.7.551)

func _nest_respawn() -> void:
	var mission: Node = main.mission
	stalker.set_physics_process(false)            # hałas gniazda nie może sprowadzić Stalkera na gracza w trakcie testu
	var nests := get_tree().get_nodes_in_group("nests")
	var nest: Node2D = nests[nests.size() - 1]
	var left0: int = mission.nests_left
	var full: int = player.max_hp()
	player.hp = full
	player.chip = 0.0
	_place_player(nest.global_position + Vector2(10, 0))
	await _ticks(2)
	nest.take_bullet(nest.global_position + Vector2(-10, 0), 999.0)
	await _ticks(3)
	var hurt0 := float(full - int(player.hp)) + float(player.chip)
	await get_tree().create_timer(nest.BURST_AT + 0.1).timeout
	var hurt := float(full - int(player.hp)) + float(player.chip)
	check("1.3: gniazdo pęka z bryzgiem kwasu po %.2f s — gracz obok najpierw cały (%.1f), potem traci pół serca (%.1f)" % [nest.BURST_AT, hurt0, hurt],
		hurt0 == 0.0 and absf(hurt - nest.ACID_CHIP) < 0.01)
	player.hp = full
	player.chip = 0.0
	var d: float = player._spawn_point.distance_to(nest.global_position)
	check("1.3: zniszczone gniazdo (zostało %d z %d) → odrodzenie po wykrwawieniu przy nim (%.0f px), nie na starcie mapy" % [mission.nests_left, left0, d],
		mission.nests_left == left0 - 1 and mission.phase == Mission.Phase.OBJECTIVE and d < 2.0)

# ---------------------------------------------------------------- 14. skrytki 1.3 (1.7.551)

func _stashes_now() -> Array:
	return get_tree().get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return n.kind == "stash" and not n.is_queued_for_deletion())

func _take_stash(sn: Node2D) -> void:
	_place_player(sn.global_position + Vector2(0, -4))
	await get_tree().create_timer(0.8).timeout

func _stash_first() -> void:
	var mission: Node = main.mission
	var st := _stashes_now()
	var brief: Dictionary = level.briefing("z1_m3")
	check("1.3: %d skrytki na mapie, cel poboczny 0 / %d, odprawa liczy %d" % [st.size(), mission.stash_total, int(brief.get("stashes", 0))],
		st.size() == 2 and mission.stash_total == 2 and int(brief.get("stashes", 0)) == 2 and mission.stashes_found == 0 and mission.has_side() and not mission.side_done())
	if st.is_empty():
		return
	var hint0: String = mission.objective_hint()
	await _take_stash(st[0])
	check("1.3: pierwsza skrytka → 1 / 2, cel poboczny jeszcze nie (podpowiedź: %s)" % hint0,
		mission.stashes_found == 1 and not mission.side_done() and _stashes_now().size() == 1 and "(0 / 2)" in hint0)

func _stash_second() -> void:
	var mission: Node = main.mission
	var st := _stashes_now()
	check("1.3: po restarcie od punktu kontrolnego znaleziona skrytka nie wraca (na mapie %d, znalezione %d)" % [st.size(), mission.stashes_found],
		st.size() == 1 and mission.stashes_found == 1)
	if st.is_empty():
		return
	await _take_stash(st[0])
	check("1.3: obie skrytki → cel poboczny zaliczony (%d / %d)" % [mission.stashes_found, mission.stash_total],
		mission.stashes_found == 2 and mission.side_done())

# ---------------------------------------------------------------- 15. dalekie plucie Żyły (1.7.551)

func _vein_far_spit() -> void:
	var boss: Node2D = get_tree().get_first_node_in_group("boss")
	if boss == null or int(boss.state) != 1:
		check("Żyła przebudzona do testu dalekiego plucia", false)
		return
	var flash0: bool = player.flashlight
	player.flashlight = false                     # snop w paszczę w trakcie zapowiedzi przerwałby plucie
	var spot: Vector2 = boss.global_position + Vector2(-400.0, 0.0)
	_place_player(spot)
	boss._set_atk(boss.Atk.NONE)
	boss._atk_gap = 0.0
	boss._spit_cd = 0.0
	boss._lash_cd = 99.0
	boss._sweep_cd = 99.0
	boss._stun_cd = 99.0
	boss._idle_t = 0.0
	await get_tree().create_timer(1.0).timeout
	var quiet: bool = int(boss.atk) == int(boss.Atk.NONE)
	await get_tree().create_timer(boss.IDLE_FAR - 1.0 + 0.4).timeout
	var target: Vector2 = boss._spit_target
	check("Żyła: gracz 400 px od niej (poza %.0f) — przez pierwszą sekundę cisza=%s, po %.0f s pluje dalej (atak %d, cel %.0f px od gracza)"
		% [boss.SPIT_RANGE, str(quiet), boss.IDLE_FAR, int(boss.atk), target.distance_to(player.global_position)],
		quiet and int(boss.atk) == int(boss.Atk.SPIT) and absf(target.x - spot.x) < 24.0)
	boss._set_atk(boss.Atk.NONE)
	boss._stun_cd = 0.0
	player.flashlight = flash0

# ---------------------------------------------------------------- 12. obrażenia Żyły (opinia testera 2026-10-29)

func _vein_damage() -> void:
	var boss: Node2D = get_tree().get_first_node_in_group("boss")
	if boss == null or int(boss.state) != 1:
		check("Żyła przebudzona do testu obrażeń", false)
		return
	var above: Vector2 = boss.global_position + Vector2(0, -60)
	var deal := func(info: Dictionary, open: bool) -> float:
		boss.hp = boss.max_hp
		boss.maw_open = open
		return float(boss.take_hit(info)["dealt"])
	var blast := Combat.make_info(Weapons.GNIEW4, 80.0, above, Vector2.DOWN, 1, "blast")
	var shell := Combat.make_info(Weapons.GNIEW4, 80.0, above, Vector2.DOWN, 1, "bullet")
	var pellet := Combat.make_info(Weapons.SPREAD12, 7.0, boss.global_position + Vector2(-30, -20), Vector2.RIGHT, 1, "bullet")
	var d_blast_closed: float = deal.call(blast, false)
	var d_blast_open: float = deal.call(blast, true)
	var d_shell_above: float = deal.call(shell, true)
	var d_pellet: float = deal.call(pellet, true)
	boss.hp = boss.max_hp
	boss.maw_open = false
	check("Żyła: wybuch nad nią w zamkniętą paszczę %.1f (35%%), w otwartą %.1f (100%%), pocisk z góry %.1f (5%%), śrucina %.1f (60%%)" % [d_blast_closed, d_blast_open, d_shell_above, d_pellet],
		is_equal_approx(d_blast_closed, 80.0 * boss.BLAST_CLOSED_MULT) and is_equal_approx(d_blast_open, 80.0)
		and is_equal_approx(d_shell_above, 80.0 * boss.CLOSED_MULT) and is_equal_approx(d_pellet, 7.0 * boss.PELLET_MULT))
	await _ticks(2)

# ---------------------------------------------------------------- 5. następna misja bez kryjówki

func _skip_hub() -> void:
	var mission: Node = main.mission
	var boss: Node = get_tree().get_first_node_in_group("boss")
	if boss != null:
		boss.take_bullet(boss.global_position + Vector2(-20, 0), 1.0e9)
	await _ticks(5)
	check("Żyła martwa → ekstrakcja", mission.phase == Mission.Phase.EXTRACT)
	player.set_physics_process(false)
	_place_player(mission.exit_pos)
	await get_tree().create_timer(mission.EXTRACT_TIME + 0.6).timeout
	check("ekstrakcja → SUCCESS", mission.phase == Mission.Phase.SUCCESS)
	player.set_physics_process(true)
	var nxt: String = main._next_campaign_map()
	main._continue_without_hub()
	await get_tree().create_timer(0.5).timeout
	check("[Interakcja] na karcie wyniku → od razu %s, bez kryjówki (mapa %s, faza %d)" % [nxt, level.map_id, mission.phase],
		level.map_id == nxt and mission.kind != "hub" and mission.phase == Mission.Phase.OBJECTIVE)
	check("start nowej misji z mapy, nie z punktu kontrolnego", not player._at_checkpoint)

func _ticks(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame
