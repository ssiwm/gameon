extends Node
## Test headless AI zwykłych wrogów i hałasu (ENEMY_PLAN.md F0): każda poprawka z fazy 0 ma tu asercję.
##
##   godot --headless --path . -- --host --enemytest --autoquit=40
##
## Mapa 1.3 (jak testy Stalkera). Testy fizyczne stawiają własną geometrię (podłoga i ściana jako `StaticBody2D` na warstwie 1) daleko poza mapą,
## żeby nic ze świata gry ich nie zakłócało. Wynik: linie [ENEMY-TEST] i kod wyjścia (0 = OK) — nadaje się do CI.

const Layers := preload("res://scripts/layers.gd")
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const Enemy := preload("res://scripts/enemy.gd")
const EnemyMotion := preload("res://scripts/enemy_motion.gd")
const Player := preload("res://scripts/player.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Lights := preload("res://scripts/lights.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Combat := preload("res://scripts/combat.gd")
const Hurtbox := preload("res://scripts/hurtbox.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const Bruiser := preload("res://scripts/enemy_bruiser.gd")
const Codex := preload("res://scripts/codex.gd")
const Blind := preload("res://scripts/enemy_blind.gd")
const Pack := preload("res://scripts/enemy_pack.gd")
const Nav := preload("res://scripts/nav.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const Vfx := preload("res://scripts/vfx.gd")
const FAR_X := 30000.0                ## px: obszar testów fizycznych poza mapą

var main: Node2D
var level: Node2D
var player: CharacterBody2D
var failed := 0
var total := 0

func check(label: String, ok: bool, detail := "") -> void:
	total += 1
	if not ok:
		failed += 1
	print("[ENEMY-TEST] %s  %s%s" % ["PASS" if ok else "FAIL", label, ("  (" + detail + ")") if detail != "" else ""])

func run(m: Node2D) -> void:
	main = m
	level = m.level
	await get_tree().create_timer(1.0).timeout
	player = m.get_node("Players").get_node_or_null("1")
	check("mapa ma gracza", player != null)
	if player == null:
		_finish()
		return
	Director.set_process(false)
	for arg in OS.get_cmdline_user_args():      # szybki przebieg: same testy Ślepca (ok. 40 s) albo jedna ich grupa, np. `--enemyonly=slepiec:mind`
		if arg.begins_with("--enemyonly=slepiec"):
			await _slepiec_all(arg.get_slice(":", 1) if ":" in arg else "")
			_finish()
			return
		if arg == "--enemyonly=mimik":                # sam Mimik (ok. 10 s)
			for one: Callable in [_test_mimic, _test_mimic_grab, _test_mimic_morph, _test_mimic_run_up, _test_mimic_echo, _test_mimic_downed]:
				await one.call()
			_finish()
			return
		if arg == "--enemyonly=lupacz":               # same testy Łupacza (cios, zderzenie ciał, skorupa i lampa, pancerna kula)
			await _test_mole_swipe()
			await _test_mole_strike()
			await _test_mole_clash()
			await _test_mole_shell()
			await _test_mole_wounds()
			await _test_mole_break()
			await _test_mole_roll()
			_finish()
			return
		if arg == "--enemyonly=kaplan":               # same testy Kapłana (krzyk, dystans, wezwania, niski strop)
			await _test_priest()
			await _test_priest_stance()
			await _test_priest_summon()
			await _test_priest_headroom()
			_finish()
			return
		if arg == "--enemyonly=arena":                # próg o kafel w pościgu i arena Rzeźnika w pompowni (ok. 1 min)
			await _test_butcher_pit()
			await _test_low_step()
			await _test_butcher_arena()
			_finish()
			return
		if arg in ["--enemyonly=death", "--enemyonly=restart"]:
			if arg.ends_with("death"):
				await _test_death_voice()
				await _test_death_net()
			else:
				await _test_restart_clean()
			_finish()
			return
	_test_noise_validation()
	_test_noise_same_frame()
	_test_sound_budget()
	_test_scaled_damage()
	await _test_forced_hit()
	_test_blood_look()
	await _test_run_clear()
	await _test_wall_between()
	await _test_summoned()
	await _test_view_contract()
	await _test_facing()
	_test_defs()
	await _test_boss_base()
	await _test_ai_states()
	await _test_alert()
	await _test_target_hysteresis()
	await _test_target_weights()
	await _test_hear_error()
	await _test_pack_shout()
	await _test_pack_morale()
	await _test_windup_interrupt()
	await _test_skoczek_ambush()
	await _test_skoczek_stir()
	await _test_skoczek_fight()
	await _test_mole_swipe()
	await _test_mole_strike()
	await _test_mole_clash()
	await _test_mole_shell()
	await _test_mole_wounds()
	await _test_mole_break()
	await _test_mole_roll()
	await _test_director()
	await _test_pincer()
	await _test_director_composition()
	await _test_behaviors()
	await _test_elite_foundation()
	await _test_priest()
	await _test_priest_stance()
	await _test_priest_summon()
	await _test_priest_headroom()
	await _test_squeeze()
	await _test_butcher()
	await _test_butcher_etap1()
	await _test_butcher_etap2()
	await _test_butcher_etap3()
	await _test_butcher_pit()
	await _test_low_step()
	await _test_butcher_arena()
	await _test_butcher_grates()
	await _test_wolek_shaft()
	await _test_elite_placement()
	await _test_elite_log()
	await _test_mimic()
	await _test_mimic_grab()
	await _test_mimic_morph()
	await _test_mimic_run_up()
	await _test_mimic_echo()
	await _test_mimic_downed()
	await _test_devourer()
	await _test_wolek_throw_vertical()
	await _test_wolek_crate_grab()
	await _slepiec_all()
	await _test_trzosek_step()
	await _test_trzosek_aim()
	await _test_trzosek_bite()
	await _test_trzosek_queue()
	await _test_trzosek_sides()
	await _test_trzosek_wave()
	await _test_trzosek_flight()
	await _test_trzosek_voice()
	await _test_trzosek_weight()
	await _test_trzosek_bound()
	await _test_trzosek_leader()
	await _test_trzosek_gone()
	await _test_return_home_stuck()
	await _test_trzosek_feed()
	await _test_listener()
	await _test_death_voice()
	await _test_death_net()
	await _test_listener_voice()
	await _test_listener_stealth()
	await _test_restart_clean()
	await _test_wolek_boulder()
	await _test_wolek_rhythm()
	await _test_ledge_fall()
	await _test_reed_cover()
	await _test_moth_swarm()
	await _test_sleep_sound()
	await _test_heed()
	_finish()

# ---------------------------------------------------------------- nasłuch (IDLE_PLAN.md A5, I4)

## Hałas poniżej progu (bieg 0,25) blisko śpiącego: nasłuch w stronę źródła (`view_info["heed"]`), bez przebudzenia, śladu i obrotu ciała;
## ten sam hałas dalej niż zasięg nasłuchu — nic; głośny w zasięgu słyszenia — budzi jak dotąd (nasłuch go nie zastępuje). Po HEED_HOLD głowa wraca.
func _test_heed() -> void:
	var base := Vector2(FAR_X + 16000.0, -6500.0)
	var e := _spawn("trzosek", base)
	e.set_physics_process(false)
	var face0: float = e._facing
	var hear: float = float(e._def["hear"]) * Difficulty.m("enemy_hear")
	var n0 := Enemy.stat_heeds
	NoiseMgr.last_noise_pos = base + Vector2(-0.3 * hear, -10.0)
	NoiseMgr.last_noise_amount = NoiseMgr.N_RUN_PER_SEC * 0.5
	NoiseMgr.noise_serial += 1
	e._check_wake()
	var h: Vector3 = e.view_info()["heed"]
	check("nasłuch: cichy bieg obok śpiącego obraca mu głowę w stronę źródła, nie budzi, nie daje śladu ani obrotu ciała",
			not e.active and not e._has_lead and e._facing == face0 and h.z > 0.5 and h.x < 0.0 and Enemy.stat_heeds == n0 + 1,
			"aktywny=%s ślad=%s facing %.0f→%.0f heed %s" % [e.active, e._has_lead, face0, e._facing, h])
	e._present_tick(Enemy.HEED_HOLD + 0.1)
	check("nasłuch: po HEED_HOLD głowa wraca", (e.view_info()["heed"] as Vector3).z < 0.5)
	NoiseMgr.last_noise_pos = base + Vector2(Enemy.HEED_MULT * hear, 0.0)
	NoiseMgr.noise_serial += 1
	e._check_wake()
	check("nasłuch: cichy hałas dalej niż zasięg nasłuchu — nic", (e.view_info()["heed"] as Vector3).z < 0.5 and Enemy.stat_heeds == n0 + 1 and not e.active)
	NoiseMgr.last_noise_pos = base + Vector2(0.4 * hear, 0.0)        # bez drogi dźwięku (pusty obszar testu): stłumiony ×SOUND_MUFFLE — za zasięgiem przebudzenia
	NoiseMgr.last_noise_amount = 3.0
	NoiseMgr.noise_serial += 1
	e._check_wake()
	h = e.view_info()["heed"]
	check("nasłuch: głośny, ale stłumiony hałas (za zasięgiem przebudzenia, w zasięgu nasłuchu) obraca głowę, nie budzi",
			not e.active and h.z > 0.5 and h.x > 0.0, "aktywny=%s heed %s" % [e.active, h])
	NoiseMgr.last_noise_pos = base + Vector2(16.0, 0.0)
	NoiseMgr.noise_serial += 1
	e._check_wake()
	check("nasłuch: głośny hałas w zasięgu słyszenia budzi jak dotąd", e.active)
	e._present_tick(0.016)
	check("nasłuch: obudzony nie nasłuchuje", (e.view_info()["heed"] as Vector3).z < 0.5)
	e.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- odgłos snu (IDLE_PLAN.md I3)

## Śpiący gra odgłos snu tylko z bliska słuchacza (ściszany do zera na SLEEP_SOUND_R), obudzony i Mimik (przebranie) milczą,
## a dwaj sąsiedzi z tej samej watahy nie startują w tej samej chwili (ziarno z nazwy).
func _test_sleep_sound() -> void:
	check("odgłos snu: pełna głośność przy wrogu, cisza od SLEEP_SOUND_R",
			is_zero_approx(Enemy.sleep_fade_db(0.0)) and Enemy.sleep_fade_db(Enemy.SLEEP_SOUND_R * 0.5) < -6.0
			and is_inf(Enemy.sleep_fade_db(Enemy.SLEEP_SOUND_R)), "połowa %.1f dB" % Enemy.sleep_fade_db(Enemy.SLEEP_SOUND_R * 0.5))
	for i in 2:
		await get_tree().process_frame                        # poprzedni test przeniósł gracza, a słuchacz idzie za nim dopiero w klatce obrazu
	var ear := Audio.listener_pos()
	var near := _spawn("trzosek", ear + Vector2(0.0, -4000.0))
	var far := _spawn("trzosek", ear + Vector2(Enemy.SLEEP_SOUND_R + 40.0, -4000.0))
	var mim := _spawn("mimik", ear + Vector2(30.0, -4000.0))
	await get_tree().physics_frame
	near.global_position = ear + Vector2(Enemy.SLEEP_SOUND_R * 0.5, 0.0)         # tik odgłosu bez fizyki: tylko odległość od słuchacza
	mim.global_position = ear + Vector2(-Enemy.SLEEP_SOUND_R * 0.5, 0.0)
	far.global_position = ear + Vector2(Enemy.SLEEP_SOUND_R + 40.0, 0.0)
	var n0 := Enemy.stat_sleep_sounds
	near._sleep_sound(0.0)
	far._sleep_sound(0.0)
	var first: Array = [near._sleep_snd_t, far._sleep_snd_t]
	var first_differs: bool = not is_equal_approx(float(first[0]), float(first[1]))
	near._sleep_sound(30.0)
	var n_near := Enemy.stat_sleep_sounds - n0
	far._sleep_sound(30.0)
	mim._sleep_sound(30.0)
	mim._sleep_sound(30.0)
	var n_rest := Enemy.stat_sleep_sounds - n0 - n_near
	near.active = true
	near._sleep_sound(30.0)
	var n_awake := Enemy.stat_sleep_sounds - n0 - n_near - n_rest
	check("odgłos snu: śpiący blisko gra, daleki, obudzony i Mimik milczą; sąsiedzi z rozjechanym pierwszym odgłosem",
			n_near == 1 and n_rest == 0 and n_awake == 0 and first_differs,
			"blisko %d, daleko+Mimik %d, obudzony %d, pierwsze %.2f / %.2f s" % [n_near, n_rest, n_awake, float(first[0]), float(first[1])])
	for e in [near, far, mim]:
		e.queue_free()
	# jedzący (TRZOSEK_REST_PLAN.md T3): przy ciele gra `eat` zamiast snu, gęściej (EAT_SOUND_GAP), w tym samym kole; obudzony milknie
	var man: Script = load("res://scripts/audio_manifest.gd")
	var keys_ok := true
	for i in 3:
		keys_ok = keys_ok and (man.PATHS as Dictionary).has("trzosek_eat_%d" % (i + 1))
	var voice: Array = load("res://scripts/enemy_defs.gd").voice("trzosek", "eat")
	check("odgłos jedzenia: głos `eat` Trzoska i trzy warianty trzosek_eat w banku", keys_ok and voice.size() >= 2 and String(voice[0]) == "trzosek_eat" and int(voice[1]) == 3, str(voice))
	var cp: Node2D = load("res://scripts/corpse.gd").new()
	level.add_child(cp)
	cp.global_position = ear + Vector2(Enemy.SLEEP_SOUND_R * 0.5, -4000.0)
	var eater := _spawn("trzosek", ear + Vector2(Enemy.SLEEP_SOUND_R * 0.5 + 5.0, -4000.0))
	eater.set_feed(cp, eater.global_position, -1.0)
	await get_tree().physics_frame
	eater.set_physics_process(false)                                             # tik odgłosu bez fizyki: tylko odległość od słuchacza
	eater.global_position = ear + Vector2(Enemy.SLEEP_SOUND_R * 0.5 + 5.0, 0.0)
	eater._feed_spot = eater.global_position
	var s0 := Enemy.stat_sleep_sounds
	var e0 := Enemy.stat_eat_sounds
	eater._sleep_sound(0.0)
	var first_gap: float = eater._sleep_snd_t
	eater._sleep_sound(30.0)
	var gap: float = eater._sleep_snd_t
	eater._sleep_sound(30.0)
	var n_eat := Enemy.stat_eat_sounds - e0
	eater.active = true
	eater._sleep_sound(30.0)
	check("odgłos jedzenia: jedzący gra `eat` (nie sen), odstęp z EAT_SOUND_GAP, obudzony milknie",
			n_eat == 2 and Enemy.stat_sleep_sounds == s0 and Enemy.stat_eat_sounds - e0 == 2 and first_gap <= Enemy.EAT_SOUND_GAP.y
			and gap >= Enemy.EAT_SOUND_GAP.x and gap <= Enemy.EAT_SOUND_GAP.y and Enemy.EAT_SOUND_GAP.y < Enemy.SLEEP_SOUND_GAP.y,
			"jedzenie %d, sen %d, odstęp %.2f s (pierwszy %.2f)" % [Enemy.stat_eat_sounds - e0, Enemy.stat_sleep_sounds - s0, gap, first_gap])
	for e in [eater, cp]:
		e.queue_free()

# ---------------------------------------------------------------- rój ćm (od 1.7.442)

## Ćma (enemy_moth.gd): nie widzi światła przez ścianę; rój budzi tylko ćmy; nurkuje na latarkę i ją obsiada (krótszy snop, szybsza bateria, hałas
## trzepotu, bez obrażeń); zgaszona latarka strząsa rój; flara ściąga go z latarki i trzyma przy sobie, ale nie spala; zabita przy twarzy sypie pyłem (hałas); gniazda z mapy.
func _test_moth_swarm() -> void:
	var MothB := load("res://scripts/enemy_moth.gd")
	var y := -14000.0
	var x0 := FAR_X + 29000.0
	var others: Array = []
	for o in get_tree().get_nodes_in_group("players"):
		if o != player:
			o.set_physics_process(false)
			others.append(o)
	var orig := player.global_position
	var orig_hp: int = player.hp
	player.set_physics_process(false)
	player.flashlight = false
	Lights.flashes.clear()
	var noises := {}
	var on_noise := func(_a: float, _p: Vector2, tag: String) -> void: noises[tag] = int(noises.get(tag, 0)) + 1
	NoiseMgr.noise_added.connect(on_noise)

	# ściana między latarką a ćmą: śpi dalej
	player.global_position = Vector2(x0, y)
	player.aim_dir = Vector2.RIGHT
	var wall := _block(Vector2(x0 + 100.0, y - 40.0), Vector2(24.0, 400.0))
	var hidden := _spawn("cma", Vector2(x0 + 200.0, y - 20.0))
	NoiseMgr.add_noise(1.0, player.global_position)
	player.flashlight = true
	for i in 6:
		await get_tree().physics_frame
	check("ćma: latarka za ścianą jej nie budzi", not hidden.active)
	check("ćma: po hałasie może wrócić do rzadszego tiku", hidden._seen_serial == NoiseMgr.noise_serial)
	player.flashlight = false
	hidden.queue_free()
	wall.queue_free()

	# rój budzi tylko ćmy
	var sx := x0 + 3000.0
	var swarm: Array = []
	for k in 3:
		swarm.append(_spawn("cma", Vector2(sx + 10.0 * float(k - 1), y - 60.0)))
	var pack := _spawn("trzosek", Vector2(sx + 30.0, y - 20.0))
	pack.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.global_position = Vector2(sx + 130.0, y)
	player.aim_dir = (Vector2(sx, y - 60.0) - player.global_position).normalized()
	player.flashlight = true
	player.battery = Player.BATTERY_MAX
	var MB: GDScript = MothB
	for i in 4 + ceili(float(MB.STIR_S) * 60.0):
		await get_tree().physics_frame
	check("ćma: cały rój budzi się od latarki, falą do %.1f s" % float(MB.STIR_S), swarm.all(func(m) -> bool: return m.active))
	check("ćma: obudzony rój nie budzi Trzoska pod gniazdem", not pack.active)
	pack.queue_free()

	# nurkowanie z zapowiedzią i obsiadanie latarki
	var wound := false
	var t := 0.0
	while t < 8.0 and int(player.moth_cover) < 2:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		player.aim_dir = Vector2.LEFT
		wound = wound or swarm.any(func(m) -> bool: return is_instance_valid(m) and m.winding)
	check("ćma: przed nurkowaniem zapowiedź (winding)", wound)
	check("ćma: rój obsiada latarkę (%d ćm po %.1f s)" % [player.moth_cover, t], int(player.moth_cover) >= 2)
	await get_tree().create_timer(0.3).timeout
	player._moth_cover_t = 0.0                                 # liczy się co chwilę: świeża liczba z tej samej klatki co `sat` niżej
	player._update_moth_cover()
	var cover: int = player.moth_cover
	check("ćma: przesłonięty snop krótszy i ciemniejszy (×%.2f, zasięg %.0f px)" % [player.beam_mult, player._beam.range_px],
		is_equal_approx(player.beam_mult, 1.0 - Player.MOTH_BEAM_CUT * float(cover)) and player._beam.range_px < Lights.FLASHLIGHT_M * Lights.PX_PER_M - 1.0)
	var sat := swarm.filter(func(m) -> bool: return int(m._sp) == MothB.SP_CLING)
	check("ćma: siedząca podaje klientom, na czyjej latarce siedzi (`host_id` w bitach stanu)", sat.size() == cover
		and sat.all(func(m) -> bool: return int(m._beh.net_bits()) == int(player.display_id) and m._beh.host_player() == player))
	sat[0]._beh.host_id = int(player.display_id) + 1
	player._moth_cover_t = 0.0
	player._update_moth_cover()
	check("ćma: na cudzej latarce nie przesłania mojej, choć jest tuż obok", int(player.moth_cover) == cover - 1)
	sat[0]._beh.host_id = int(player.display_id)
	player._moth_cover_t = 0.0
	player._update_moth_cover()
	var disp := int(player.display_id)                         # numer 1–4, inny u każdego człowieka i bota
	player.display_id = 3
	sat[0]._beh._attach(player)
	check("ćma: gospodarza rozpoznaje po `display_id`", int(sat[0]._beh.net_bits()) == 3 and sat[0]._beh.host_player() == player)
	player.display_id = disp
	sat[0]._beh._attach(player)
	player._moth_cover_t = 0.0
	player._update_moth_cover()
	var b0: float = player.battery
	player._update_flashlight(1.0)
	check("ćma: bateria drenuje się szybciej (−%.2f s za 1 s)" % (b0 - player.battery), is_equal_approx(b0 - player.battery, 1.0 + Player.MOTH_DRAIN * float(cover)))
	await get_tree().create_timer(1.6).timeout
	check("ćma: trzepot na latarce to hałas (%d zdarzeń „moth”)" % int(noises.get("moth", 0)), int(noises.get("moth", 0)) >= 1)
	check("ćma: nie gryzie — HP gracza bez zmian", int(player.hp) == orig_hp, "%d → %d" % [orig_hp, player.hp])

	# zgaszona latarka strząsa rój
	player.flashlight = false
	await get_tree().create_timer(MothB.CLING_LINGER + 0.4).timeout
	check("ćma: zgaszona latarka strząsa rój", swarm.all(func(m) -> bool: return int(m._sp) != MothB.SP_CLING) and int(player.moth_cover) == 0
		and swarm.all(func(m) -> bool: return int(m._beh.net_bits()) == 0))

	# flara ściąga rój z latarki i trzyma go przy sobie — od 1.7.444 nie spala (zabija tylko cios wręcz)
	player.flashlight = true
	t = 0.0
	while t < 8.0 and int(player.moth_cover) < 1:
		await get_tree().physics_frame
		t += 1.0 / 60.0
	var flare := Node2D.new()
	flare.add_to_group("flares")
	level.add_child(flare)
	flare.global_position = player.global_position + Vector2(-160.0, 0.0)
	t = 0.0
	while t < 8.0 and not swarm.all(func(m) -> bool: return m.global_position.distance_to(flare.global_position) < 40.0):
		await get_tree().physics_frame
		t += 1.0 / 60.0
	check("ćma: flara ściąga cały rój z latarki (%.1f s)" % t, int(player.moth_cover) == 0 and swarm.all(func(m) -> bool: return m.global_position.distance_to(flare.global_position) < 40.0))
	await get_tree().create_timer(1.5).timeout
	check("ćma: flara nie spala — rój żyje i krąży przy płomieniu", swarm.all(func(m) -> bool: return m.alive and m.global_position.distance_to(flare.global_position) < 40.0))
	flare.queue_free()

	# odporność: kula, śrut, ogień, wybuch, płomień, promień — nic; ciało poza warstwą celów (pociski przelatują), nie jest celem botów
	var m0 = swarm[0]
	var hp0: float = m0.hp
	var res_all := []
	for ty in ["bullet", "fire", "explosion", "flame", "beam", "rail"]:
		res_all.append(m0.take_hit({"amount": 9999.0, "dir": Vector2.RIGHT, "pos": m0.global_position, "shooter": 0, "type": ty, "ignite": 3.0}))
	m0.take_bullet(m0.global_position + Vector2(-10.0, 0.0), 9999.0)
	check("ćma: kula, ogień, wybuch, płomień i promień jej nie ranią", m0.alive and is_equal_approx(m0.hp, hp0) and float(m0._burn) == 0.0
		and res_all.all(func(r) -> bool: return not bool((r as Dictionary).get("hit", false))), "hp %.1f burn %.1f" % [m0.hp, float(m0._burn)])
	var c0: Vector2 = Combat.center_of(m0)
	var rq := PhysicsRayQueryParameters2D.create(c0 + Vector2(-30.0, 0.0), c0 + Vector2(30.0, 0.0), Layers.SHOT_TARGET)
	rq.collide_with_areas = true
	var rh: Dictionary = m0.get_world_2d().direct_space_state.intersect_ray(rq)
	var hit_moth: bool = not rh.is_empty() and (rh["collider"] == m0 or (rh["collider"] as Node).get_parent() == m0)
	check("ćma: pocisk przez nią przelatuje (poza warstwą celów, także strefa trafień)", (int(m0.collision_layer) & Layers.SHOT_TARGET) == 0 and not hit_moth)
	check("ćma: nie jest celem broni (is_threat — boty, naprowadzanie)", not m0.is_threat())

	# cios wręcz przy latarce: maczeta zdejmuje kilka ćm naraz, pył najwyżej raz na cios
	t = 0.0
	while t < 10.0 and int(player.moth_cover) < 2:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		player.aim_dir = Vector2.LEFT
	var on_lamp := swarm.filter(func(m) -> bool: return m.alive and int(m._sp) == MothB.SP_CLING).size()
	await get_tree().create_timer(0.5).timeout
	noises.erase("moth_dust")
	var org: Vector2 = player.global_position + Vector2(0, -9)
	var dbg := swarm.map(func(m) -> String: return "sp%d d%.1f a%.0f vis%s" % [int(m._sp), (Combat.center_of(m) - org).length(), rad_to_deg(player.aim_dir.angle_to(Combat.center_of(m) - org)), m.visible])
	player.weapons._server_melee(player.global_position + Vector2(0, -9), player.aim_dir, Weapons.MACZETA, player.player_id)
	var killed := swarm.filter(func(m) -> bool: return not m.alive).size()
	check("ćma: maczeta zdejmuje rój z latarki jednym ciosem (%d z %d na szkle)" % [killed, on_lamp], on_lamp >= 2 and killed >= on_lamp, str(dbg))
	check("ćma: zabite przy twarzy sypią pyłem raz na cios (hałas)", int(noises.get("moth_dust", 0)) == 1, str(noises.get("moth_dust", 0)))
	var near := _spawn("cma", MothB.lamp_pos(player) + Vector2(-3.0, 0.0))
	near.active = true
	await get_tree().physics_frame
	player.weapons._server_melee(player.global_position + Vector2(0, -9), player.aim_dir, Weapons.KILOF, player.player_id)
	check("ćma: kilof też ją zabija", not near.alive)
	var dusty := _spawn("cma", MothB.lamp_pos(player) + Vector2(-3.0, -30.0))
	dusty.active = true
	await get_tree().physics_frame
	var dres: Dictionary = dusty.take_hit({"amount": 5.0, "dir": Vector2.LEFT, "pos": dusty.global_position, "shooter": 0, "type": "melee"})
	var dfx: Dictionary = EnemyDefs.DEFS["cma"]["death_fx"]
	check("ćma: trafienie bez krwi (pyłek, Mat.DUST — bez wprawy), śmierć bez mięsa, wstrząsu i pauzy",
		int(dres.get("mat", -1)) == Arsenal.Mat.DUST and int(dfx.get("gibs", 11)) == 0 and float(dfx.get("shake", 3.0)) == 0.0 and float(dfx.get("hitstop", 1.0)) == 0.0
		and int(dfx.get("pollen", 0)) > 0 and String((dfx.get("sound", [""]) as Array)[0]) == "moth_crack", str(dres))
	dusty.queue_free()

	# gniazdo: jeden trzepot na gniazdo, złom dopiero za ostatnią ćmę; latarka zgaszona, bo na wolnym komputerze zdążyłyby na niej usiąść
	player.flashlight = false
	var nest_ms: Array = []
	for k in 3:
		var nm := _spawn("cma", MothB.lamp_pos(player) + Vector2(-3.0 - float(k), -40.0))
		nm.set_meta("nest", 9001)
		nm.active = true
		nest_ms.append(nm)
	await get_tree().process_frame
	await get_tree().process_frame
	var voices := nest_ms.filter(func(m) -> bool: return m.alive and m._beh._gain[0] > 0.0).size()
	check("ćma: trzepot gra jedna ćma gniazda, nie każda (%d z 3)" % voices, voices == 1)
	var serial0: int = level._pickup_serial
	nest_ms[0].take_hit({"amount": 5.0, "dir": Vector2.LEFT, "pos": nest_ms[0].global_position, "shooter": 0, "type": "melee"})
	nest_ms[1].take_hit({"amount": 5.0, "dir": Vector2.LEFT, "pos": nest_ms[1].global_position, "shooter": 0, "type": "melee"})
	var mid_drop: int = level._pickup_serial - serial0
	await get_tree().process_frame
	await get_tree().process_frame
	check("ćma: głos gniazda przejmuje żywa ćma", nest_ms[2]._beh._gain[0] > 0.0)
	nest_ms[2].take_hit({"amount": 5.0, "dir": Vector2.LEFT, "pos": nest_ms[2].global_position, "shooter": 0, "type": "melee"})
	# rozbite gniazdo: złom i bateria 4,5 V (BATTERY_PLAN.md B1) — dwie znajdźki, żadnej przed ostatnią ćmą
	var nest_kinds: Array = []
	for i in range(serial0 + 1, int(level._pickup_serial) + 1):
		var it: Node = level.get_node_or_null("Item%d" % i)
		if it != null:
			nest_kinds.append(String(it.kind))
	nest_kinds.sort()
	check("ćma: złom i bateria tylko za rozbite gniazdo (%d przed ostatnią, po: %s)" % [mid_drop, str(nest_kinds)],
		mid_drop == 0 and nest_kinds == ["battery", "scrap"])
	for nm in nest_ms:
		nm.queue_free()
	player.flashlight = true

	# gniazda z mapy: znaczniki blisko siebie łączą się, każde gniazdo ma co najmniej `swarm` ćm
	var spots: Array = level.moth_swarm_spots([Vector2(-5000.0, 200.0), Vector2(-4936.0, 200.0), Vector2(-4000.0, 200.0)])
	var swarm_n := int(EnemyDefs.value("cma", "swarm"))
	check("ćma: dwa bliskie znaczniki = jedno gniazdo; razem 2 gniazda po %d ćm" % swarm_n, spots.size() == 2 * swarm_n and swarm_n >= 12, "%d punktów" % spots.size())
	var map_moths := get_tree().get_nodes_in_group("moths").filter(func(m) -> bool: return String(m.name).begins_with("Cma"))
	var nests_seen := {}
	for m in map_moths:
		nests_seen[int(m.get_meta("nest", 0))] = int(nests_seen.get(int(m.get_meta("nest", 0)), 0)) + 1
	check("ćma: mapa ma gniazda po co najmniej %d ćm (%d ćm, gniazda %s)" % [swarm_n, map_moths.size(), str(nests_seen)],
		not map_moths.is_empty() and not nests_seen.has(0) and nests_seen.values().all(func(c) -> bool: return int(c) >= swarm_n))
	var hung := map_moths.filter(func(m) -> bool: return level._is_solid(int(m.global_position.x / 16.0), int((m.global_position.y - 4.0) / 16.0)))
	check("ćma: każda ćma gniazda wisi pod sufitem (%d z %d)" % [hung.size(), map_moths.size()], hung.size() == map_moths.size())

	# budzi ją tylko światło, a po restarcie misji śpi czysta i dalej przelatuje przez kładki
	player.flashlight = false
	var calm := _spawn("cma", Vector2(sx - 900.0, y - 60.0))
	await get_tree().physics_frame
	calm.hear_scream(calm.global_position + Vector2(40.0, 0.0))
	calm.answer_alarm(calm.global_position + Vector2(40.0, 0.0), 40.0, 520.0, 0.0)
	var crier := _spawn("podsluchacz", calm.global_position + Vector2(60.0, 0.0))
	crier._beh.scream()
	await get_tree().create_timer(0.7).timeout               # fala alarmu dochodzi do 60 px w ułamku sekundy
	crier.queue_free()
	check("ćma: krzyk gracza i alarm Podsłuchacza jej nie budzą", not calm.active)
	calm.wake("light")
	calm._beh._attach(player)
	calm.reset_enemy()
	check("ćma: po restarcie misji śpi, nie siedzi na latarce i przelatuje przez kładki", not calm.active and int(calm._sp) == 0
		and int(calm._beh.net_bits()) == 0 and calm._beh._lt.is_empty() and not calm.get_collision_mask_value(Layers.PLATFORM_BIT))
	calm.queue_free()

	NoiseMgr.noise_added.disconnect(on_noise)
	for m in swarm:
		m.queue_free()
	near.queue_free()
	player.flashlight = false
	player.global_position = orig
	player.set_physics_process(true)
	for o in others:
		o.set_physics_process(true)
	await get_tree().physics_frame

# ---------------------------------------------------------------- trzcina jako kryjówka (od 1.7.306)

## Kucający w trzcinie przy cieczy (`level.in_reeds`) jest widoczny z 0,3 zasięgu wzroku (CROUCH_SIGHT × REED_SIGHT), kucający poza nią z 0,6,
## stojący — w trzcinie czy nie — z pełnego. Strefy trzcin leżą na brzegach ciągów cieczy mapy 1.3 (te same miejsca co kępy w widoku 3D).
func _test_reed_cover() -> void:
	var cells: Dictionary = level._reed_cells
	check("trzcina: mapa 1.3 ma strefy trzcin przy cieczach", cells.size() >= 4, "%d komórek" % cells.size())
	var in_oil := cells.keys().filter(func(k: Vector2i) -> bool: return level._ch(k.x, k.y) == "O")
	check("trzcina: przy oleju nie rośnie (od 1.7.473)", in_oil.is_empty(), "%d komórek w oleju" % in_oil.size())
	if cells.is_empty():
		return
	var cell: Vector2i = cells.keys()[0]
	var reed_pos := Vector2(float(cell.x) * 16.0 + 8.0, float(cell.y) * 16.0 - 1.0)
	var e := _spawn("trzosek", Vector2(FAR_X + 27500.0, -13000.0))
	e.set_physics_process(false)
	var orig := player.global_position
	var orig_crouch: bool = player.crouching
	player.set_physics_process(false)
	var outside := orig
	if level.in_reeds(outside):
		outside = Vector2(FAR_X + 27000.0, -13000.0)
	player.global_position = reed_pos
	player.crouching = true
	var m_reed: float = e._sight_mult(player)
	var in_r: bool = player.in_reeds()
	player.crouching = false
	var m_stand: float = e._sight_mult(player)
	player.global_position = outside
	player.crouching = true
	var m_crouch: float = e._sight_mult(player)
	player.crouching = orig_crouch
	player.global_position = orig
	player.set_physics_process(true)
	e.queue_free()
	await get_tree().physics_frame
	check("trzcina: kucający w trzcinie widoczny z 0,3 zasięgu (%.2f), w niej stoi: %s" % [m_reed, str(in_r)], in_r and is_equal_approx(m_reed, Enemy.CROUCH_SIGHT * Enemy.REED_SIGHT))
	check("trzcina: stojącego nie kryje (%.2f), kucający poza nią 0,6 (%.2f)" % [m_stand, m_crouch], is_equal_approx(m_stand, 1.0) and is_equal_approx(m_crouch, Enemy.CROUCH_SIGHT))

# ---------------------------------------------------------------- zejście z krawędzi kładki (playtest 1.7.308: „Wołek zawiesza się na skraju kładki”)

## Krawędź FALL z końca kładki prowadzi do węzła w sąsiedniej kolumnie niżej. Szeroki Wołek dochodzi do kolumny tego węzła, a wciąż stoi na rogu
## kładki — sterowanie „w stronę węzła” kazało mu wtedy zawracać co klatkę (drżenie na krawędzi bez końca). Teraz idzie w kierunku krawędzi, aż spadnie.
## Test na prawdziwej kładce mapy 1.3 (pierwsza krawędź FALL z kafla stojącego na kładce): Wołek obudzony na końcu kładki, gracz niżej, za krawędzią.
func _test_ledge_fall() -> void:
	var nav = level.get("nav")
	var found := false
	var src := Vector2i.ZERO
	var dst := Vector2i.ZERO
	for key in nav._edge:
		if int(nav._edge[key]) != Nav.Edge.FALL:
			continue
		var a: Vector2i = nav.cell_of_id(int(key) >> 20)
		var b: Vector2i = nav.cell_of_id(int(key) & ((1 << 20) - 1))
		if nav._platform.call(a.x, a.y + 1) and b.y - a.y >= 2:
			src = a
			dst = b
			found = true
			break
	check("krawędź kładki: mapa 1.3 ma zejście z kładki (FALL)", found)
	if not found:
		return
	var top: Vector2 = nav.cell_floor(src)
	var below: Vector2 = nav.cell_floor(dst)
	var orig := player.global_position
	player.set_physics_process(false)
	player.global_position = below + Vector2(signf(below.x - top.x) * 40.0, -2.0)
	var e := _spawn("wolek", top + Vector2(0.0, -0.5))
	await get_tree().physics_frame
	e.wake()
	var y0: float = e.global_position.y
	var low := y0
	for i in 40:                                               # 4 s: dojście do końca kładki (≤ 1 kafel) i zejście
		await get_tree().create_timer(0.1).timeout
		low = maxf(low, e.global_position.y)
	check("krawędź kładki: Wołek schodzi z końca kładki do gracza niżej (spadł o %.0f px, kładka → %.0f px niżej)" % [low - y0, below.y - top.y], low - y0 >= 12.0)
	e.queue_free()
	player.global_position = orig
	player.set_physics_process(true)
	await get_tree().physics_frame

## Połączony klient bez sieci (NoiseMgr.is_server() = false) dla kodu, który u klienta liczy sam.
class ClientPeer extends MultiplayerPeerExtension:
	func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
		return MultiplayerPeer.CONNECTION_CONNECTED
	func _get_unique_id() -> int:
		return 2
	func _is_server() -> bool:
		return false
	func _poll() -> void:
		pass
	func _get_available_packet_count() -> int:
		return 0
	func _close() -> void:
		pass

# ---------------------------------------------------------------- Podsłuchacz: pole ochronne, fala alarmu, limit krzyków (ENEMY_PLAN.md F3.8)

## Cicha droga (raport Podsluchacz-AAA, decyzje autora 2026-12-23): maczeta w plecy zabija czuwającego bez krzyku, a część Podsłuchaczy z mapy śpi.
func _test_listener_stealth() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var y := -14500.0
	var strip := _floor(FAR_X + 26000.0, FAR_X + 26900.0, y)
	var at := Vector2(FAR_X + 26400.0, y)
	var orig: Vector2 = player.global_position
	var cut := func(e: Node2D, dir: Vector2) -> Dictionary:
		return e.take_hit({"amount": 1.0, "dir": dir, "pos": e.global_position, "shooter": int(player.player_id), "type": "melee", "backstab": true})
	var l := _spawn("podsluchacz", at)
	await get_tree().physics_frame
	# nie wie o graczu: nie obraca się za nim (do 1.7.1026 patrzył zawsze na najbliższego, więc w grze solo nie dało się zajść go od tyłu)
	l._facing = 1.0
	l._target = null
	l._has_lead = false
	player.global_position = at + Vector2(-600.0, 0.0)
	for i in 4:
		await get_tree().physics_frame
	check("Podsłuchacz/plecy: nieświadomy gracza nie obraca się za nim", l._facing > 0.0 and l._target == null, "zwrot=%.0f cel=%s" % [l._facing, l._target])
	l.set_physics_process(false)
	var front: Dictionary = cut.call(l, Vector2.LEFT)
	check("Podsłuchacz/plecy: maczeta z przodu rani zwyczajnie i budzi zapowiedź krzyku", l.alive and not bool(front["killed"]) and l.winding, str(front))
	var back: Dictionary = cut.call(l, Vector2.RIGHT)
	check("Podsłuchacz/plecy: maczeta w plecy zabija po cichu, także w zapowiedzi", not l.alive and bool(back["killed"]) and bool(back["silent"]) and l._beh.screams == 0, str(back))
	l.queue_free()
	# w środku krzyku: pole nie chroni pleców przed maczetą, ale alarm już poszedł
	l = _spawn("podsluchacz", at)
	l.set_physics_process(false)
	l._facing = 1.0
	l._beh.scream()
	var held: bool = l._beh.shield_t > 0.0 and l._beh.screams == 1
	back = cut.call(l, Vector2.RIGHT)
	check("Podsłuchacz/plecy: w krzyku pole ich nie osłania", held and not l.alive and bool(back["silent"]), str(back))
	l.queue_free()
	# zwrot: model obraca się 0,3 s, więc przez pierwszą połowę plecy są tam, gdzie je jeszcze widać
	l = _spawn("podsluchacz", at)
	l.set_physics_process(false)
	l._facing = 1.0
	l._beh._track_turn(1.0 / 60.0)
	l._facing = -1.0
	l._beh._track_turn(1.0 / 60.0)
	var early: bool = l._is_behind(Vector2.RIGHT) and not l._is_behind(Vector2.LEFT)
	l._facing = 1.0                                          # gracz przeskoczył nad nim i wrócił: ciało nie doszło do połowy obrotu
	l._beh._track_turn(1.0 / 60.0)
	early = early and l._is_behind(Vector2.RIGHT) and not l._is_behind(Vector2.LEFT)
	l._facing = -1.0
	for i in 11:
		l._beh._track_turn(1.0 / 60.0)
	check("Podsłuchacz/plecy: tuż po zwrocie liczą się plecy z obrazu, po połowie obrotu już nowe, szybki zwrot tam i z powrotem ich nie przenosi", early and l._is_behind(Vector2.LEFT) and not l._is_behind(Vector2.RIGHT))
	l.queue_free()
	# trafiony przez kogoś, kogo nie widzi: odrzut nie obraca go tyłem, odwraca się w stronę strzału i krzyczy
	player.global_position = at + Vector2(-600.0, 0.0)
	var wrong := []
	for blow: String in ["kula", "harpun", "wybuch", "kula po krzyku"]:
		for side: float in [-1.0, 1.0]:                        # po której stronie stoi strzelec
			for face: float in [-1.0, 1.0]:
				l = _spawn("podsluchacz", at)
				l.set_physics_process(false)
				l._facing = face
				l._beh._body = face
				if blow == "kula po krzyku":
					l._beh.scream()
					for i in 100:                              # pole i wydech za nim
						l._phys_tick(1.0 / 60.0)
						l._update_facing()
					l._beh.scream_cd = 0.0
				if blow == "wybuch":
					l.take_bullet(at + Vector2(side * 40.0, 0.0), 1.0)
				else:
					l.take_hit({"amount": 1.0, "dir": Vector2(-side, 0.0), "pos": l.global_position, "shooter": int(player.player_id), "type": "bullet", "knock": 200.0 if blow == "harpun" else 60.0})
				for i in 20:
					l._phys_tick(1.0 / 60.0)
					l._update_facing()
				if l._facing != side or l._is_behind(Vector2(-side, 0.0)) or not l.winding or l._target != null:
					wrong.append("%s: strzelec=%.0f stał=%.0f zwrot=%.0f zapowiedź=%s" % [blow, side, face, l._facing, l.winding])
				l.queue_free()
	check("Podsłuchacz/plecy: po strzale spoza wzroku stoi twarzą do strzelca (kula, harpun, wybuch, kula po krzyku, obie strony)", wrong.is_empty(), str(wrong))
	# cała droga ciosu na serwerze, tą samą idzie cios klienta (`_melee_request`): stożek, plecy z miejsca gracza, bez hałasu trafienia
	l = _spawn("podsluchacz", at)
	l.set_physics_process(false)
	l._facing = 1.0
	l._beh._body = 1.0
	await get_tree().physics_frame
	var noises: int = NoiseMgr.noise_serial
	player.weapons._server_melee(at + Vector2(-14.0, -9.0), Vector2.RIGHT, Weapons.MACZETA, int(player.player_id))
	check("Podsłuchacz/plecy: cios z broni gracza stojącego za nim zabija i nie hałasuje", not l.alive and NoiseMgr.noise_serial == noises, "żyje=%s hałas %d → %d" % [l.alive, noises, NoiseMgr.noise_serial])
	l.queue_free()
	check("Podsłuchacz/plecy: tylko on ma tę słabość", Defs.DEFS.keys().filter(func(k): return Defs.DEFS[k].has("backstab_kill") or Defs.DEFS[k].has("nap")) == ["podsluchacz"])

	# sen
	var s := _spawn("podsluchacz", at)
	var pal := _spawn("trzosek", at + Vector2(60.0, 0.0))
	s._beh.nap()
	for i in 3:
		await get_tree().physics_frame
	check("Podsłuchacz/sen: śpi — stan, widok i boty go nie ruszają", s.ai_name() == "sleep" and not s.active and s._beh.anim("sleep", false) == "sleep" and not s.is_threat(), s.ai_name())
	NoiseMgr.add_noise(0.3, at + Vector2(60.0, -4.0), "step")
	for i in 3:
		await get_tree().physics_frame
	check("Podsłuchacz/sen: cichy krok go nie budzi", not s.active)
	pal.wake("hit")
	check("Podsłuchacz/sen: pobudka wilka obok go nie budzi", not s.active)
	pal.reset_enemy()
	pal.set_physics_process(false)
	s.set_physics_process(false)
	NoiseMgr.add_noise(2.0, at + Vector2(-30.0, -4.0), "shot")          # bez ścieżki w teście słyszana odległość ×3 = 90 px
	s._phys_tick(1.0 / 60.0)
	check("Podsłuchacz/sen: hałas go budzi, ale nie budzi watahy — od tego jest krzyk", s.active and s.wake_cause == "noise" and not pal.active, "%s wilk=%s" % [s.wake_cause, pal.active])
	var idle_t := 0.0
	while idle_t < 3.0 and not s.winding:
		s._phys_tick(1.0 / 60.0)
		idle_t += 1.0 / 60.0
	check("Podsłuchacz/sen: po pobudce ok. %.1f s otrząsania, potem zapowiedź krzyku" % s._beh.GROGGY, s.winding and absf(idle_t - s._beh.GROGGY) < 0.1, "%.2f s" % idle_t)
	# trafiony albo podmuchem zbudzony też się najpierw otrząsa; w tym czasie wstaje, odwraca się dopiero pod koniec i ma plecy
	player.global_position = at + Vector2(-60.0, 0.0)
	for blow: String in ["kula", "wybuch"]:
		s.reset_enemy()
		s._facing = 1.0
		s._beh._body = 1.0
		if blow == "kula":
			s.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": s.global_position, "shooter": int(player.player_id), "type": "bullet"})
		else:
			s.take_bullet(at + Vector2(-40.0, 0.0), 1.0)
		var calm: bool = s.active and not s.winding and s.wake_cause == "hit"
		var turn_at := -1.0
		idle_t = 0.0
		while idle_t < 3.0 and not s.winding:
			s._phys_tick(1.0 / 60.0)
			s._update_facing()
			idle_t += 1.0 / 60.0
			if turn_at < 0.0 and s._facing < 0.0:
				turn_at = idle_t
		check("Podsłuchacz/sen: %s go budzi, zapowiedź dopiero po otrząśnięciu, zwrot pod koniec" % blow, calm and s.winding and absf(idle_t - s._beh.GROGGY) < 0.1
			and absf(turn_at - (s._beh.GROGGY - s._beh.GROGGY_TURN)) < 0.1, "zapowiedź %.2f s, zwrot %.2f s" % [idle_t, turn_at])
	for from_back in [false, true]:
		s.reset_enemy()
		s._facing = 1.0
		s._beh._body = 1.0
		s.wake("noise")
		s._phys_tick(1.0 / 60.0)
		cut.call(s, Vector2.RIGHT if from_back else Vector2.LEFT)
		check("Podsłuchacz/sen: otrząsa się — maczeta %s" % ("w plecy zabija" if from_back else "z przodu tylko rani i nie przyspiesza krzyku"), s.alive != from_back and not s.winding)
	s._beh.post(-1.0)
	s._facing = 1.0
	s.reset_enemy()
	check("Podsłuchacz/sen: restart kładzie go z powrotem, w tę samą stronę co na początku", not s.active and s.ai_name() == "sleep" and not s.winding and s._facing < 0.0)
	# u klienta działa sam znak restartu, przed następną paczką stanu
	s.active = true
	s._set_ai_state(s.Ai.LISTEN)
	s._behavior_fx("reset")
	check("Podsłuchacz/sen: znak restartu kładzie go także u klienta", not s.active and s.ai_name() == "sleep")
	# snop latarki budzi, ale tylko w zasięgu (8 m); zza niego gracz może świecić po pokoju
	var lamp_was: bool = player.flashlight
	var aim_was: Vector2 = player.aim_dir
	player.set_physics_process(false)
	player.flashlight = true
	player.aim_dir = Vector2.RIGHT
	var by_light := []
	for gap: float in [150.0, 95.0]:
		s.reset_enemy()
		player.global_position = s.global_position - Vector2(gap, 0.0)
		s._flash_check_ms = 0
		s._phys_tick(1.0 / 60.0)
		by_light.append([s.active, s.wake_cause if s.active else ""])
	check("Podsłuchacz/sen: snop latarki z 95 px budzi, ze 150 px jeszcze nie", by_light == [[false, ""], [true, "light"]], str(by_light))
	player.flashlight = lamp_was
	player.aim_dir = aim_was
	player.set_physics_process(true)
	s.reset_enemy()
	var asleep: Dictionary = cut.call(s, Vector2.LEFT)
	check("Podsłuchacz/sen: śpiącego maczeta zabija po cichu z każdej strony", not s.alive and bool(asleep["silent"]))
	s.queue_free()
	pal.queue_free()
	strip.queue_free()

	# kto śpi: stała liczba, miejsca z ziarna mapy, host i klient tak samo
	var seen := {}
	for sd in 60:
		for i in Defs.nappers("podsluchacz", 8, sd):
			seen[i] = true
	check("Podsłuchacz/sen: 3 z 8, 1 z 3, jedyny na mapie czuwa; to samo ziarno — ci sami, różne trafiają we wszystkich",
		Defs.nappers("podsluchacz", 8, 5).size() == 3 and Defs.nappers("podsluchacz", 3, 5).size() == 1 and Defs.nappers("podsluchacz", 1, 5).is_empty()
		and Defs.nappers("podsluchacz", 8, 5) == Defs.nappers("podsluchacz", 8, 5) and seen.size() == 8, str(seen.size()))
	player.global_position = orig
	await get_tree().physics_frame

## Głos śmierci (od 1.7.252 do 1.7.1045 nie grał u większości wrogów): każdy rodzaj z wpisem `voice.death` kona raz, swoim głosem, a jego zapowiedź
## się urywa; sąsiad ryczy dalej. U klienta tak samo z paczki `_sync`, a dołączający nie słyszy dawno zabitych. Bez hałasu dla wrogów.
func _test_death_voice() -> void:
	var y := -13500.0
	var strip := _floor(FAR_X + 27000.0, FAR_X + 27400.0, y)
	var ear: Vector2 = Audio._listener_pos
	var spot := Vector2(FAR_X + 27200.0, y)
	var own: MultiplayerAPI = NoiseMgr._api()
	var api := SceneMultiplayer.new()
	api.multiplayer_peer = ClientPeer.new()
	var bad := []
	var kinds := []
	for k: String in EnemyDefs.DEFS:
		var v: Array = EnemyDefs.voice(k, "death")
		if v.is_empty():
			continue
		kinds.append(k)
		var from: Array = EnemyDefs.voice(k, "attack")
		for case: String in ["serwer", "klient", "dołącza"]:
			var e := _spawn(k, spot)
			await get_tree().physics_frame
			e.set_physics_process(false)
			e.set_process(false)
			e.summoned = true                                      # bez łupu
			if case == "serwer":
				e._present_tick(1.0 / 60.0)                             # żył choć jedną klatkę obrazu
			for p: AudioStreamPlayer2D in Audio._pos_pool:
				p.stop()
			Audio._last_ms.clear()
			Audio._listener_pos = spot
			if not from.is_empty() and case != "dołącza":
				e._voice("attack")
				Audio._last_ms.clear()
				Audio.play_variant_at(String(from[0]), int(from[1]), spot, Audio.BUS_WORLD, 0.0, 1.0, 0.0, 1)      # ryk sąsiada
			if k in ["mimik", "kaplan", "zerca", "podsluchacz"] and case == "serwer":
				e._scream_fx()                                          # zabity w krzyku (Mimik tuż po demaskacji)
			elif k == "lupacz" and case == "serwer":
				e._beh.fx("plate0")                                  # kula łamie płytę i zabija
			var noise: int = NoiseMgr.noise_serial
			if case == "serwer":
				e._die()
			else:
				NoiseMgr._mp = api
				if "_snd_hit" in e._beh:
					e._beh._snd_hit = -1                                   # Podsłuchacz: klient przed pierwszą paczką
				if case == "klient":
					e._sync(spot, e.hp, true, true, false, 0, -1, 1.0, 0.0, 0.0, true, -1, 0)
					e._present_tick(1.0 / 60.0)
				for i in 2:
					e._sync(spot, 0.0, true, false, false, 0, -1, 1.0, 0.0, 0.0, true, -1, 1)
			e._present_tick(1.0 / 60.0)
			NoiseMgr._mp = own
			if k in ["mimik", "kaplan", "zerca", "podsluchacz"]:
				Audio._last_ms.clear()
				e._scream_fx()                                          # krzyk idzie pewnym pakietem i przychodzi po śmierci
			elif k == "lupacz":
				Audio._last_ms.clear()
				e._beh.fx("plate0")
			var cries := 0
			var roars := []
			var over := []
			for p: AudioStreamPlayer2D in Audio._pos_pool:
				if not p.playing or p.has_meta("fade"):
					continue
				if p.get_meta("fam", "") == e._beh.voice_fam(String(v[0])) and int(p.get_meta("owner", 0)) == e.get_instance_id():
					cries += 1
				elif int(p.get_meta("owner", 0)) == e.get_instance_id():
					over.append(p.get_meta("fam", ""))
				if not from.is_empty() and p.get_meta("fam", "") == String(from[0]):
					roars.append(int(p.get_meta("owner", 0)))
			var want_roars := [] if from.is_empty() or case == "dołącza" else [1]
			if cries != (0 if case == "dołącza" else 1) or roars != want_roars or not over.is_empty() or NoiseMgr.noise_serial != noise:
				bad.append("%s/%s: %d× śmierć, ryki %s, naraz %s, hałas %d" % [k, case, cries, roars, over, NoiseMgr.noise_serial - noise])
			e.queue_free()
			await get_tree().physics_frame
	Audio._listener_pos = ear
	strip.queue_free()
	check("głos śmierci: %s — raz, własny ryk, krzyk i pisk urwane, spóźnione milczą, sąsiad ryczy dalej, dołączający go nie słyszy, bez hałasu" % ", ".join(kinds), bad.is_empty() and kinds.size() >= 9, "; ".join(bad))

## Śmierć w sieci: idzie pakietem z potwierdzeniem, spóźniony żywy stan sprzed śmierci nie wskrzesza, stan po restarcie misji wskrzesza;
## zabity, zanim gracz dołączył, znika bez krwi, dźwięku i upadku.
func _test_death_net() -> void:
	var y := -13500.0
	var strip := _floor(FAR_X + 27000.0, FAR_X + 27400.0, y)
	var spot := Vector2(FAR_X + 27200.0, y)
	var srv := _spawn("wolek", spot)
	var cl := _spawn("wolek", spot)
	var late := _spawn("wolek", spot)
	for e in [srv, cl, late]:
		e.summoned = true
		e.set_physics_process(false)
		e.set_process(false)
	await get_tree().physics_frame
	var cfg: Dictionary = (srv.get_script() as Script).get_rpc_config().get(&"_fell", {})
	srv.active = true
	var before: Array = srv._state()
	srv._die()
	var dead: Array = srv._state()
	srv.reset_enemy()
	var again: Array = srv._state()
	again[Enemy.STATE_T] = float(dead[Enemy.STATE_T]) + 0.05
	var own: MultiplayerAPI = NoiseMgr._api()
	var api := SceneMultiplayer.new()
	api.multiplayer_peer = ClientPeer.new()
	NoiseMgr._mp = api
	cl.callv("_sync", before)
	cl._fell(dead)
	var fell: bool = not cl.alive and not cl.view_info()["gone"]
	cl.callv("_sync", before)
	var stays: bool = not cl.alive and not cl.visible
	cl.callv("_sync", again)
	var back: bool = cl.alive and cl.visible
	cl._fell(dead)
	var up_still: bool = cl.alive and cl.visible
	for p: AudioStreamPlayer2D in Audio._pos_pool:
		p.stop()
	Audio._last_ms.clear()
	var ear: Vector2 = Audio._listener_pos
	Audio._listener_pos = spot
	late.set_fallen(dead)
	late.set_fallen(dead)
	var gone: bool = not late.alive and not late.visible and late.view_info()["gone"] and late._flash <= 0.0
	var loud := Audio._pos_pool.filter(func(p: AudioStreamPlayer2D) -> bool: return p.playing).map(func(p: AudioStreamPlayer2D) -> String: return "%s/%s" % [p.get_meta("fam", ""), int(p.get_meta("owner", 0)) == late.get_instance_id()])
	late.callv("_sync", again)
	var up: bool = late.alive and not late.view_info()["gone"]
	NoiseMgr._mp = own
	Audio._listener_pos = ear
	check("śmierć w sieci: pakiet z potwierdzeniem", int(cfg.get("transfer_mode", -1)) == MultiplayerPeer.TRANSFER_MODE_RELIABLE, str(cfg))
	check("śmierć w sieci: spóźniony żywy stan nie wskrzesza, restart misji wskrzesza", fell and stays and back, "%s %s %s" % [fell, stays, back])
	check("śmierć w sieci: spóźniona śmierć sprzed restartu nie zabija wskrzeszonego", up_still)
	check("śmierć w sieci: zabity przed dołączeniem znika po cichu, restart misji go przywraca", gone and loud.is_empty() and up, "%s %s %s" % [gone, loud, up])
	for e in [srv, cl, late, strip]:
		e.queue_free()
	await get_tree().physics_frame

## Własne głosy Podsłuchacza (raport Podsluchacz-AAA, etap 5): usłyszał → wdech tuż przed krzykiem → krzyk; trafienie w pole i w ciało brzmi inaczej,
## zabity w zapowiedzi urywa wdech, oddech czuwania słychać tylko z bliska.
func _test_listener_voice() -> void:
	var y := -13500.0
	var strip := _floor(FAR_X + 26000.0, FAR_X + 26900.0, y)
	var l := _spawn("podsluchacz", Vector2(FAR_X + 26400.0, y))
	await get_tree().physics_frame
	l.set_physics_process(false)
	l.set_process(false)
	var ear: Vector2 = Audio._listener_pos
	Audio._listener_pos = l.global_position
	var heard := func(fam: String) -> bool:                       # czy rodzina gra od ostatniego pytania
		var yes := false
		for p: AudioStreamPlayer2D in Audio._pos_pool:
			if p.playing and p.get_meta("fam", "") == "podsluchacz_" + fam and not p.has_meta("fade"):
				yes = true
				p.stop()
		Audio._last_ms.erase("podsluchacz_" + fam)
		return yes
	var tick := func(ai: int, wind: float) -> void:
		l._set_ai_state(ai)
		l.winding = wind > 0.0
		l._windup = wind
		l._present_tick(1.0 / 60.0)
	for fam in ["listen", "catch", "inhale", "alarm", "field", "hurt", "death"]:
		heard.call(fam)
	tick.call(Enemy.Ai.LISTEN, 0.0)
	tick.call(Enemy.Ai.WINDUP, 0.9)
	var catch_first: bool = heard.call("catch") and not heard.call("inhale")
	tick.call(Enemy.Ai.WINDUP, 0.7)
	var inhale: bool = heard.call("inhale") and not heard.call("catch")
	tick.call(Enemy.Ai.WINDUP, 0.5)
	check("Podsłuchacz/głos: „usłyszał” na początku zapowiedzi, jeden wdech dopiero 0,73 s przed krzykiem", catch_first and inhale and not heard.call("inhale"))
	l._scream_fx()
	tick.call(Enemy.Ai.SCREAM, 0.0)
	var cry: AudioStreamPlayer2D = _listener_player("alarm")
	check("Podsłuchacz/głos: krzyk stałej wysokości, więc trwa tyle co pole", cry != null and cry.pitch_scale == 1.0)
	check("Podsłuchacz/głos: krzyk własny, nie wspólny z Mimikiem", heard.call("alarm") and not heard.call("scream"))
	tick.call(Enemy.Ai.LISTEN, 0.0)
	tick.call(Enemy.Ai.WINDUP, 0.72)
	var breath_in: AudioStreamPlayer2D = _listener_player("inhale")
	var whole: bool = breath_in != null and breath_in.pitch_scale == 1.0 and not breath_in.has_meta("rise")      # od początku pliku
	l._scream_fx()
	check("Podsłuchacz/głos: wdech stałej wysokości, a krzyk go ucina", whole and not heard.call("inhale") and heard.call("alarm"))
	heard.call("catch")
	# o głosie decyduje strefa trafienia, a nie stan z tej samej klatki: kula stłumiona tuż przed końcem pola dzwoni, cios wręcz przez pole boli
	var tones := []
	for c in [[Enemy.HIT_FIELD, Enemy.Ai.SCREAM], [Enemy.HIT_FIELD, Enemy.Ai.LISTEN], [0, Enemy.Ai.LISTEN], [0, Enemy.Ai.SCREAM]]:
		l._hit_frame = -1
		l._note_hit(1.0, c[0])
		tick.call(c[1], 0.0)
		tones.append("field" if heard.call("field") else "")
		tones.append("hurt" if heard.call("hurt") else "")
	check("Podsłuchacz/głos: trafienie w pole dzwoni, trafienie w ciało i cios wręcz przez pole bolą", tones == ["field", "", "field", "", "", "hurt", "", "hurt"], str(tones))
	# restart misji ucisza jego krzyk, a drugi Podsłuchacz 200 px dalej krzyczy dalej
	l._scream_fx()
	Audio._last_ms.erase("podsluchacz_alarm")
	Audio.play_variant_at("podsluchacz_alarm", 2, l.global_position + Vector2(200.0, 0.0), Audio.BUS_WORLD)
	l._beh.fx("reset")
	var still := []
	for p: AudioStreamPlayer2D in Audio._pos_pool:
		if p.playing and p.get_meta("fam", "") == "podsluchacz_alarm" and not p.has_meta("fade"):
			still.append(roundi(p.global_position.x - l.global_position.x))
	check("Podsłuchacz/głos: restart urywa krzyk tego jednego", still == [200], str(still))
	heard.call("alarm")
	# zasłonięte źródło: odtwarzacz stoi na drodze dźwięku, daleko od Podsłuchacza, a i tak milknie razem z nim
	var walled := func() -> void:
		var grid: RefCounted = level.sound_grid
		Audio._routes.clear()
		Audio._routes_ear = grid.cell(level.to_local(Audio._listener_pos))
		Audio._routes_ver = int(grid.version)
		Audio._routes[grid.cell(level.to_local(l.global_position))] = [l.global_position + Vector2(300.0, 0.0), 40.0]
		Audio._occl[Vector2i(round(l.global_position.x / Audio.OCCL_CELL), round(l.global_position.y / Audio.OCCL_CELL))] = 3
	walled.call()
	l._scream_fx()
	var far_cry: AudioStreamPlayer2D = _listener_player("alarm")
	var moved: bool = far_cry != null and far_cry.global_position.distance_to(l.global_position) > 200.0
	l._beh.fx("reset")
	check("Podsłuchacz/głos: krzyk słyszany drogą zza ściany też urywa się z restartem", moved and not heard.call("alarm"))
	var said := []
	var note := func(text: String, _pos: Vector2, _prio: int) -> void: said.append(text)
	Audio.caption.connect(note)
	for wall in [true, false]:
		Audio._occl.clear()
		if wall:
			walled.call()
		Audio._last_caption.erase("[Breath through teeth]")
		l._beh._snd_breath = 0.0
		tick.call(Enemy.Ai.LISTEN, 0.0)
		said.append(heard.call("listen"))
	Audio.caption.disconnect(note)
	check("Podsłuchacz/głos: oddech zza pełnej ściany bez napisu, bez ściany z napisem", said == [true, "[Breath through teeth]", true], str(said))
	var breathe := func() -> void:
		l._beh._snd_breath = 0.0
		tick.call(Enemy.Ai.LISTEN, 0.0)
	for i in 600:
		tick.call(Enemy.Ai.LISTEN, 0.0)
	var breath: bool = heard.call("listen")
	var far_px: float = l._beh.BREATH_R * (1.0 - l._beh.BREATH_MIN)
	Audio._listener_pos = l.global_position + Vector2(far_px - 10.0, 0.0)
	breathe.call()
	var edge: bool = heard.call("listen")
	Audio._listener_pos = l.global_position + Vector2(far_px + 10.0, 0.0)
	for i in 600:
		tick.call(Enemy.Ai.LISTEN, 0.0)
	check("Podsłuchacz/głos: oddech czuwania słychać z bliska, dalej niż %d px już nie" % int(far_px), breath and edge and not heard.call("listen"))
	Audio._listener_pos = l.global_position
	breathe.call()
	tick.call(Enemy.Ai.WINDUP, 0.9)
	check("Podsłuchacz/głos: usłyszał — urywa oddech", not heard.call("listen") and heard.call("catch"))
	tick.call(Enemy.Ai.LISTEN, 0.0)
	check("Podsłuchacz/głos: spóźniony wdech rusza od środka, resztka wcale", l._beh.inhale_from(0.72) == 0.0 and is_equal_approx(l._beh.inhale_from(0.4), 0.33) and l._beh.inhale_from(0.1) < 0.0)
	Audio._listener_pos = l.global_position
	l._ring = 0.0
	walled.call()
	tick.call(Enemy.Ai.WINDUP, 0.6)
	l.alive = false
	l._present_tick(1.0 / 60.0)
	Audio._occl.clear()
	Audio._routes.clear()
	check("Podsłuchacz/głos: zabity w zapowiedzi za ścianą — głos śmierci i urwany wdech", heard.call("death") and not heard.call("inhale"))
	l.queue_free()
	await _listener_voice_client(y, heard)
	Audio._listener_pos = ear
	strip.queue_free()
	await get_tree().physics_frame

## Grający (nie wyciszany) odtwarzacz rodziny `podsluchacz_*` albo null.
func _listener_player(fam: String) -> AudioStreamPlayer2D:
	for p: AudioStreamPlayer2D in Audio._pos_pool:
		if p.playing and p.get_meta("fam", "") == "podsluchacz_" + fam and not p.has_meta("fade"):
			return p
	return null

## Te same głosy u klienta, ze stanu z paczek `_sync` (zawodnych) i z krzyku (pewny pakiet, więc bywa później niż śmierć).
func _listener_voice_client(y: float, heard: Callable) -> void:
	var own: MultiplayerAPI = NoiseMgr._api()
	var api := SceneMultiplayer.new()
	api.multiplayer_peer = ClientPeer.new()
	var got := {}
	for case: String in ["trafienia", "wdech", "resztka", "krzyk", "martwy", "spóźniony"]:
		var c := _spawn("podsluchacz", Vector2(FAR_X + 26400.0, y))
		await get_tree().physics_frame
		c.set_physics_process(false)
		c.set_process(false)
		Audio._listener_pos = c.global_position             # po każdym `await`: gra w tle ustawia tu gracza
		for fam in ["listen", "catch", "inhale", "alarm", "field", "hurt", "death"]:
			heard.call(fam)
		NoiseMgr._mp = api
		c._view_hit_seq = -1
		c._beh._snd_hit = -1
		var pack := func(ai: int, wind: float, hits: int, zone := 0, alive := true, bits := 0) -> void:
			c._sync(c.global_position, 30.0 if alive else 0.0, true, alive, wind > 0.0, 0, ai, 1.0, wind, 0.9, true, bits, hits, 1, -1.0, zone)
			c._present_tick(1.0 / 60.0)
		c._present_tick(1.0 / 60.0)                           # klatka przed pierwszą paczką
		match case:
			"trafienia":                                          # dołącza po trzech trafieniach, potem dwa w jednej paczce
				pack.call(Enemy.Ai.LISTEN, 0.0, 3)
				var old: bool = heard.call("hurt") or heard.call("field")
				pack.call(Enemy.Ai.LISTEN, 0.0, 5, Enemy.HIT_FIELD)
				got[case] = [old, heard.call("field"), heard.call("hurt")]
			"wdech":                                              # paczki od 0,9 do 0,4 s zginęły
				pack.call(Enemy.Ai.WINDUP, 0.4, 0)
				var mid := _listener_player("inhale")
				var once: bool = mid != null and mid.has_meta("rise") and heard.call("inhale")      # `rise`: start w środku pliku
				pack.call(Enemy.Ai.WINDUP, 0.35, 0)
				got[case] = [once, heard.call("inhale")]
			"resztka":
				pack.call(Enemy.Ai.WINDUP, 0.1, 0)
				got[case] = [heard.call("inhale")]
			"krzyk":                                              # dołącza w środku krzyku: cisza zamiast krzyku od nowa i zamiast oddechu
				c._beh._snd_breath = 0.01                              # oddech właśnie miał zabrzmieć
				for i in 5:
					pack.call(Enemy.Ai.SCREAM, 0.0, 0, 0, true, 100)
				got[case] = [heard.call("alarm"), heard.call("inhale"), heard.call("listen")]
			"martwy":
				pack.call(Enemy.Ai.LISTEN, 0.0, 4, 0, false)
				got[case] = [heard.call("death")]
			"spóźniony":                                          # zapowiedź, śmierć, a dopiero po niej krzyk wysłany przed śmiercią
				pack.call(Enemy.Ai.WINDUP, 0.5, 0)
				pack.call(Enemy.Ai.LISTEN, 0.0, 1, 0, false)
				c._scream_fx()
				got[case] = [heard.call("inhale"), heard.call("death"), heard.call("alarm"), c._ring > 0.0]
		NoiseMgr._mp = own
		c.queue_free()
	check("Podsłuchacz/głos u klienta: stare trafienia milczą, dwa w paczce to jeden głos, spóźniony wdech raz, resztka wcale, krzyk i śmierć sprzed dołączenia bez głosu, krzyk po śmierci nie gra",
		got == {"trafienia": [false, true, false], "wdech": [true, false], "resztka": [false], "krzyk": [false, false, false], "martwy": [false], "spóźniony": [false, true, false, false]}
		and NoiseMgr.is_server(), str(got))

## Krzyk Podsłuchacza: pole ochronne (−90%) przez `shield.time` od krzyku, zapowiedź nadal do zabicia, fala przywołania (dalsi budzą się później), kolejne krzyki sięgają bliżej,
## po `scream.max` milknie, a kierunek patrzenia i flaga `alert`/`shield` idą z serwera do widoku. (Dwa Podsłuchacze na mapie 1.2 stoją 416 px od siebie — dalej niż słuch 238 px,
## więc krzyk jednego nie uruchamia drugiego; test pilnuje tej odległości.)
func _test_listener() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var cfg: Dictionary = Defs.DEFS["podsluchacz"]
	check("Podsłuchacz/dane: pole ochronne pochłania 90%, krzyk ma zasięg, limit i falę", is_equal_approx(float(cfg["shield"]["reduce"]), 0.9) and float(cfg["shield"]["time"]) > 1.0 and int(cfg["scream"]["max"]) == 3 and float(cfg["scream"]["wave"]) > 0.0)
	var y := -12500.0
	var strip := _floor(FAR_X + 26000.0, FAR_X + 26900.0, y)
	var x0 := FAR_X + 26400.0
	var l := _spawn("podsluchacz", Vector2(x0, y))
	var near := _spawn("trzosek", Vector2(x0 + 60.0, y))               # śpi, 60 px (słyszana odległość ×3 = 180)
	var far := _spawn("trzosek", Vector2(x0 - 120.0, y))               # śpi, 120 px (360)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("Podsłuchacz/słuch: krzyk (hałas 14) nie sięga drugiego Podsłuchacza z mapy 1.2 (416 px > słuch)", l._noise_reach(14.0, 1.4) < 416.0, "%.0f px" % l._noise_reach(14.0, 1.4))

	# zapowiedź: tylko usłyszał (bez celu) → dłuższa o `blind`; z celem → zwykła
	l.set_physics_process(false)
	l._target = null
	l._beh.begin_scream()
	var blind_w: float = l._windup
	l._windup = 0.0
	l.winding = false
	l._target = player
	l._beh.begin_scream()
	var seen_w: float = l._windup
	check("Podsłuchacz/zapowiedź: bez celu dłuższa o `blind` (×1,3) niż z celem", seen_w > 0.1 and absf(blind_w / seen_w - 1.3) < 0.01, "%.2f / %.2f" % [blind_w, seen_w])
	check("Podsłuchacz/pole: przed krzykiem nie ma pola ochronnego", l._beh.shield_t == 0.0 and not bool(l.view_info()["shield"]))
	l._set_ai_state(l._derive_ai_state())
	check("Podsłuchacz/widok: zapowiedź → stan windup i oczy (`alert`)", l.ai_name() == "windup" and bool(l.view_info()["alert"]), l.ai_name())
	var hp0: float = l.hp
	l.take_hit({"amount": 10.0, "dir": Vector2.RIGHT, "pos": l.global_position, "shooter": int(player.player_id), "type": "bullet"})
	check("Podsłuchacz/pole: w zapowiedzi trafienie zadaje pełne obrażenia (da się zabić)", absf((hp0 - l.hp) - 10.0) < 0.01, "%.1f" % (hp0 - l.hp))
	l.hp = l.get("_max_hp")
	l._windup = 0.0
	l.winding = false
	l._target = null

	# hałas niedosłyszany: sam zwrot głowy i uszu, bez śladu, celu i zapowiedzi; głośny — ślad, a nie „prawie usłyszał”
	l._target = null
	l._has_lead = false
	l._heed_t = 0.0
	l._lose_t = 99.0
	l._beh.scream_cd = 5.0
	l._seen_serial = NoiseMgr.noise_serial
	NoiseMgr.add_noise(0.3, l.global_position + Vector2(40.0, -4.0), "step")      # drogą dźwięku 120 px (bez przejścia ×3)
	l._beh.tick_special(1.0 / 60.0)
	l._present_tick(1.0 / 60.0)
	check("Podsłuchacz/nasłuch: cichy hałas zwraca głowę, ale nie daje śladu ani zapowiedzi", l._heed_t > 1.0 and not l._has_lead and not l.winding, "heed=%.2f lead=%s" % [l._heed_t, l._has_lead])
	l._heed_t = 0.0
	NoiseMgr.add_noise(2.0, l.global_position + Vector2(60.0, -4.0), "shot")
	l._beh.tick_special(1.0 / 60.0)
	check("Podsłuchacz/nasłuch: głośny hałas daje ślad, a nie „prawie usłyszał”", l._heed_t == 0.0 and l._has_lead, "heed=%.2f lead=%s" % [l._heed_t, l._has_lead])
	l._windup = 0.0
	l.winding = false
	l._has_lead = false
	l._heed_t = 0.0
	NoiseMgr.add_noise(2.0, l.global_position + Vector2(100.0, -4.0), "shot")      # w linii 100 px, ale drogą dźwięku 300 (bez przejścia ×3)
	l._beh.tick_special(1.0 / 60.0)
	check("Podsłuchacz/nasłuch: strzał za ścianą liczy się drogą dźwięku — ani śladu, ani zwrotu głowy", l._heed_t == 0.0 and not l._has_lead, "heed=%.2f lead=%s d=%.0f" % [l._heed_t, l._has_lead, l._listen_d])
	# między granicą alarmu a granicą nasłuchu i cichy krok: też drogą dźwięku, nie w linii prostej
	var edge: float = (l._noise_reach(2.0, 1.4) + l._heed_reach(2.0)) * 0.5
	NoiseMgr.add_noise(2.0, l.global_position + Vector2(edge, -4.0), "shot")
	l._beh.tick_special(1.0 / 60.0)
	check("Podsłuchacz/nasłuch: strzał za ścianą zza granicy alarmu nie obraca głowy", l._heed_t == 0.0 and not l._has_lead, "%.0f px, droga %.0f, heed=%.2f" % [edge, l._listen_d, l._heed_t])
	await get_tree().physics_frame                    # w tej samej klatce głośniejszy hałas zasłania cichszy
	await get_tree().physics_frame
	NoiseMgr.add_noise(0.3, l.global_position + Vector2(80.0, -4.0), "step")
	l._beh.tick_special(1.0 / 60.0)
	check("Podsłuchacz/nasłuch: cichy krok za ścianą nie obraca głowy", l._heed_t == 0.0 and absf(l._listen_d - 240.0) < 3.0, "droga %.0f, heed=%.2f" % [l._listen_d, l._heed_t])
	# restart w środku krzyku: gaśnie nasłuch, pole i zapowiedź, a widok dostaje znak, żeby żywy model porzucił klip
	l._heed_t = 1.5
	l._beh.scream_cd = 0.0
	l._beh.scream()
	l._set_ai_state(l._derive_ai_state())
	var resets0 := int(l.view_info()["resets"])
	l._ring = 0.5
	var ringing: bool = l._ring > 0.0
	l.reset_enemy()
	var after: Dictionary = l.view_info()
	check("Podsłuchacz/restart: w krzyku gasi nasłuch, pole, falę i zapowiedź i daje znak widokowi", ringing and l._ring == 0.0 and l._heed_t == 0.0 and not bool(after["shield"]) and not bool(after["winding"]) and int(after["resets"]) == resets0 + 1 and l.ai_name() == "listen", "%s resets %d → %d" % [l.ai_name(), resets0, int(after["resets"])])
	# u klienta działa sam znak (`_behavior_fx`), bez `reset_enemy`
	l._heed_t = 1.5
	l._view_windup_remaining = 0.4
	l.winding = true
	l._set_ai_state(l.Ai.SCREAM)
	l._behavior_fx("reset")
	check("Podsłuchacz/restart: znak wystarcza klientowi przed następną paczką stanu", l._heed_t == 0.0 and l._view_windup_remaining == 0.0 and not l.winding and l.ai_name() == "listen", l.ai_name())

	# krzyk: pole, fala, zasięg
	l._beh.scream_cd = 0.0
	l._beh.scream()
	check("Podsłuchacz/krzyk: uruchamia pole ochronne i liczy krzyk", l._beh.shield_t > 1.0 and l._beh.screams == 1 and l._beh.alerted, "%.2f / %d" % [l._beh.shield_t, l._beh.screams])
	l._set_ai_state(l._derive_ai_state())
	check("Podsłuchacz/widok: w polu stan scream, `shield` i `alert` w view_info, boty nie strzelają", l.ai_name() == "scream" and bool(l.view_info()["shield"]) and bool(l.view_info()["alert"]) and not l.is_threat())
	l._facing = -signf(player.global_position.x - l.global_position.x)
	var held: float = l._facing
	l._target = player
	l._update_facing()
	check("Podsłuchacz/krzyk: w trakcie krzyku nie obraca się za graczem (serwer, więc i dołączający)", l._facing == held and l._beh.server_facing())
	l._target = null
	check("Podsłuchacz/fala: tuż po krzyku nikt jeszcze nie reaguje (głos ma czas dojść)", not near.active and not far.active)
	hp0 = l.hp
	var info := {"amount": 10.0, "dir": Vector2.RIGHT, "pos": l.global_position, "shooter": int(player.player_id), "type": "bullet"}
	var res: Dictionary = l.take_hit(info.duplicate())
	check("Podsłuchacz/pole: trafienie 10 → 1 HP (−90%) i szary hitmarker (mat 1)", absf((hp0 - l.hp) - 1.0) < 0.01 and int(res["mat"]) == 1, "%.2f mat=%s" % [hp0 - l.hp, res.get("mat")])
	check("Podsłuchacz/pole: widok wie, że kulę stłumiło pole", l.hit_zone & l.HIT_FIELD != 0)
	var copy = load("res://scripts/enemy_listener.gd").new(l)
	copy.apply_net_bits(l._beh.net_bits())
	check("Podsłuchacz/pole: dołączający dostaje resztę czasu pola", l._beh.shield_t > 0.5 and absf(copy.shield_t - l._beh.shield_t) <= 0.011, "%.2f / %.2f" % [copy.shield_t, l._beh.shield_t])
	# klient (NoiseMgr na chwilę z peerem klienta): cztery zgubione paczki (0,2 s) nie zatrzymują pola, spóźniona o 30 i o 200 ms nie cofa go
	# w górę, nowy krzyk ustawia je od nowa
	var own: MultiplayerAPI = NoiseMgr._api()
	var api := SceneMultiplayer.new()
	api.multiplayer_peer = ClientPeer.new()
	NoiseMgr._mp = api
	var as_client: bool = not NoiseMgr.is_server()
	copy.apply_net_bits(45)
	var fell := []
	for i in 12:
		copy.present(1.0 / 60.0)
		fell.append(copy.shield_t)
	NoiseMgr._mp = own
	for late in [28, 45]:
		copy.apply_net_bits(late)
		fell.append(copy.shield_t)
	var down := true
	for i in range(1, fell.size()):
		down = down and fell[i] <= fell[i - 1]
	copy.apply_net_bits(140)
	check("Podsłuchacz/pole: u klienta reszta pola tylko maleje, także bez paczek", as_client and NoiseMgr.is_server() and down and absf(fell[13] - 0.25) < 0.01 and copy.shield_t == 1.4, "%.2f → %.2f, klient %s" % [fell[13], copy.shield_t, as_client])
	hp0 = l.hp
	l.take_bullet(l.global_position, 10.0)
	check("Podsłuchacz/pole: pocisk bota (take_bullet) też −90%", absf((hp0 - l.hp) - 1.0) < 0.01, "%.2f" % (hp0 - l.hp))
	hp0 = l.hp
	var melee := info.duplicate()
	melee["type"] = "melee"
	melee["amount"] = 4.0
	await get_tree().physics_frame                       # trafienia z jednej klatki fizyki sumują strefy
	l.take_hit(melee)
	check("Podsłuchacz/pole: cios w zwarciu nie jest dla widoku trafieniem w pole", l.hit_zone & l.HIT_FIELD == 0)
	check("Podsłuchacz/pole: cios w zwarciu przechodzi przez pole w całości (FUN_PLAN.md P1.4)", absf((hp0 - l.hp) - 4.0) < 0.01, "%.2f" % (hp0 - l.hp))
	await get_tree().create_timer(0.35).timeout
	check("Podsłuchacz/fala: bliższy wrogi budzi się pierwszy (po ≈ 0,2–0,4 s), dalszy jeszcze nie musiał", near.active and near._has_lead, "near=%s far=%s" % [near.active, far.active])
	await get_tree().create_timer(0.9).timeout
	check("Podsłuchacz/fala: po chwili cała okolica w zasięgu jest obudzona i idzie na krzyk", far.active and far._has_lead)
	l.set_physics_process(true)
	await get_tree().create_timer(1.6).timeout
	check("Podsłuchacz/pole: po `shield.time` (1,4 s) pole znika — stan listen, boty znów strzelają", l._beh.shield_t == 0.0 and l.ai_name() == "listen" and l.is_threat(), "%.2f %s" % [l._beh.shield_t, l.ai_name()])
	l.set_physics_process(false)
	l._beh.shield_t = 0.0
	l._set_ai_state(l._derive_ai_state())
	hp0 = l.hp
	l.take_hit(info.duplicate())
	check("Podsłuchacz/pole: bez pola trafienie 10 → 10 HP", absf((hp0 - l.hp) - 10.0) < 0.01 and l.is_threat(), "%.2f" % (hp0 - l.hp))

	# kolejny krzyk: zasięg ×0,6 (420 → 252), więc dalszy (360) już nie słyszy
	var far2 := _spawn("trzosek", Vector2(x0 - 120.0, y - 0.5))
	var near2 := _spawn("trzosek", Vector2(x0 + 60.0, y - 0.5))
	await get_tree().physics_frame
	l.hp = l.get("_max_hp")
	l._beh.scream_cd = 0.0
	l._beh.scream()
	await get_tree().create_timer(1.0).timeout
	check("Podsłuchacz/zasięg: drugi krzyk sięga 60% promienia — bliski budzi się, dalszy (360 > 252) nie", near2.active and not far2.active and l._beh.screams == 2, "near=%s far=%s n=%d" % [near2.active, far2.active, l._beh.screams])

	# limit krzyków
	l._beh.screams = 3
	l._beh.scream_cd = 0.0
	l._beh.shield_t = 0.0
	l._windup = 0.0
	l._beh.begin_scream()
	check("Podsłuchacz/limit: po 3 krzykach milknie (zapowiedź się nie zaczyna)", l._windup == 0.0 and not l.winding)
	l._beh.calm_t = 20.0
	l._target = null
	l.set_physics_process(true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("Podsłuchacz/limit: po 12 s spokoju licznik się zeruje", l._beh.screams == 0, str(l._beh.screams))

	# kierunek patrzenia: serwer liczy go z celu / śladu, nie z lokalnego gracza
	l.set_physics_process(false)
	l._target = null
	l._has_lead = true
	l._last_known = l.global_position + Vector2(80.0, 0.0)
	l._update_facing()
	var f_lead: float = l._facing
	l._last_known = l.global_position + Vector2(-80.0, 0.0)
	l._update_facing()
	var f_lead2: float = l._facing
	l._target = player
	l._update_facing()
	check("Podsłuchacz/patrzenie: ślad po prawej → +1, po lewej → −1, cel (gracz daleko po lewej) ma pierwszeństwo przed śladem", f_lead > 0.0 and f_lead2 < 0.0 and l._facing < 0.0, "%.0f / %.0f / %.0f" % [f_lead, f_lead2, l._facing])
	# paczka z pierwszej klatki zapowiedzi i krzyku niesie już właściwy stan (wysyła ją `tick_special`)
	l._beh.reset()
	l._windup = 0.0
	l.winding = false
	l._set_ai_state(Enemy.Ai.LISTEN)
	l._target = player
	l._perceive_t = 1.0
	l._beh.tick_special(1.0 / 60.0)
	var sent_wind: int = l.sent_ai
	l._windup = 0.001
	l._beh.tick_special(1.0 / 60.0)
	check("Podsłuchacz/sieć: zapowiedź i krzyk wysłane razem ze swoim stanem", sent_wind == Enemy.Ai.WINDUP and l.sent_ai == Enemy.Ai.SCREAM, "%d / %d" % [sent_wind, l.sent_ai])
	var client := _spawn("podsluchacz", Vector2(x0 + 300.0, y))
	client.set_physics_process(false)
	client._update_sprite(0.0)
	var fresh: bool = client.active and client._ai == Enemy.Ai.LISTEN and (client._spr.is_empty() or (client._spr[0] as AnimatedSprite2D).modulate == Color.WHITE)
	client.reset_enemy()
	check("Podsłuchacz/klient: przed pierwszą paczką i po restarcie czuwa, nie śpi", fresh and client.active and client._ai == Enemy.Ai.LISTEN, "%s %d" % [client.active, client._ai])
	client._sync(client.global_position, client.hp, true, true, false, 0, Enemy.Ai.SCREAM, -1.0)
	check("Podsłuchacz/klient: stan scream z `_sync` → `shield` w widoku, kierunek z serwera", bool(client.view_info()["shield"]) and client._net_face < 0.0 and client._beh.server_facing())

	# zabity w zapowiedzi nie krzyczy (kontra: zdążyć przed krzykiem)
	var dl := _spawn("podsluchacz", Vector2(x0 + 500.0, y))
	var sleeper := _spawn("trzosek", Vector2(x0 + 560.0, y))
	await get_tree().physics_frame
	dl._windup = 0.3
	dl.winding = true
	dl.take_hit({"amount": 500.0, "dir": Vector2.RIGHT, "pos": dl.global_position, "shooter": int(player.player_id), "type": "bullet"})
	await get_tree().create_timer(1.0).timeout
	check("Podsłuchacz/zapowiedź: zabity przed krzykiem nie krzyczy (nic się nie budzi, brak pola)", not dl.alive and dl._beh.screams == 0 and not sleeper.active and dl._beh.shield_t == 0.0, "żywy=%s krzyki=%d budzi=%s" % [dl.alive, dl._beh.screams, sleeper.active])
	dl.queue_free()
	sleeper.queue_free()
	for n in [l, near, far, near2, far2, client, strip]:
		n.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- Głaz Wołka (ENEMY_PLAN.md F3.9)

## Rytm walki Wołka (raport Wolek-AAA 2026-12-18, etap 2): równowaga zamiast chwiania od każdej kuli (L1), rozpęd i poślizg szarży (L3),
## odrzut gracza trafionego szarżą (L2), ryk przy „zauważył cię”, którego kula nie przerywa (L4), i otrząśnięcie na końcu ogłuszenia (A5).
## Osobne testy Rzeźnika (etap 2, 1.7.941) są w `_test_butcher_etap2`.
func _test_wolek_rhythm() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var y := -5600.0
	var x0 := FAR_X + 13000.0
	var strip := _floor(x0 - 300.0, x0 + 700.0, y)
	var w := _spawn("wolek", Vector2(x0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	w.active = true
	w._beh.charge_cd = 99.0
	w._beh.throw_cd = 99.0
	w._beh.boulder_cd = 99.0
	var cfg: Dictionary = Defs.DEFS["wolek"]["poise"]
	var shot := func() -> Dictionary:
		return {"amount": 8.0, "dir": Vector2.RIGHT, "pos": w.global_position, "shooter": int(player.player_id), "type": "bullet"}
	w.take_hit(shot.call())
	var per := maxf(8.0 - float(Defs.DEFS["wolek"]["armor"]), 8.0 * 0.4)
	check("Wołek/równowaga: kula M-83 bez ogłuszenia go nie chwieje (stagger 0), kubełek rośnie o obrażenia po pancerzu (%.0f)" % per,
		w._stagger == 0.0 and is_equal_approx(w._poise, per) and w._sp == 0, "stagger %.2f poise %.1f sp %d" % [w._stagger, w._poise, w._sp])
	var breaks0: int = Enemy.stat_poise_breaks
	var n := 1
	while w._sp == 0 and n < 20:
		w.take_hit(shot.call())
		n += 1
	check("Wołek/równowaga: seria %d kul (%.0f ≥ %.0f) → zachwianie (stan 4 na `daze`), kubełek pusty, potem spokój" % [n, per * n, float(cfg["max"])],
		w._sp == 4 and n == ceili(float(cfg["max"]) / per) and w._poise == 0.0 and is_equal_approx(w._poise_lock, float(cfg["daze"]) + float(cfg["immune"]))
		and Enemy.stat_poise_breaks == breaks0 + 1 and is_equal_approx(w._beh.sp_t, float(cfg["daze"])), "sp %d n %d lock %.2f" % [w._sp, n, w._poise_lock])
	w.take_hit(shot.call())
	check("Wołek/równowaga: w czasie spokoju kule nie napełniają kubełka", w._poise == 0.0)
	# wyciek: po 1 s bez trafień kubełek traci `leak`
	w._sp = 0
	w._poise_lock = 0.0
	w._poise = 20.0
	await get_tree().create_timer(0.5).timeout
	check("Wołek/równowaga: kubełek wycieka %.0f/s" % float(cfg["leak"]), w._poise < 20.0 - float(cfg["leak"]) * 0.4 and w._poise > 20.0 - float(cfg["leak"]) * 0.7, "%.1f" % w._poise)
	# szarża: pancerz pędu — kubełek pełny, ale bez zachwiania; pierwsza kula po szarży go przelewa
	w.hp = w._max_hp
	w._poise = 0.0
	w._sp = 2
	w._beh.sp_t = 99.0
	w._beh.sp_dir = 1.0
	w._beh.charge_hit = true
	for i in 8:
		w.take_hit(shot.call())
	check("Wołek/równowaga: w szarży kule go nie zatrzymują (stan 2, kubełek pełny)", w._sp == 2 and is_equal_approx(w._poise, float(cfg["max"])), "sp %d poise %.1f" % [w._sp, w._poise])
	w._sp = 0
	w.take_hit(shot.call())
	check("Wołek/równowaga: pierwsza kula po szarży przelewa pełny kubełek", w._sp == 4)
	# zapowiedź rzutu głazem przerwana zachwianiem: bez rzutu, krótsza przerwa
	w._sp = 3
	w._beh.sp_boulder = true
	w._beh.boulder_cd = 0.0
	w._poise_lock = 0.0
	w._poise = float(cfg["max"]) - 1.0
	w.take_hit(shot.call())
	check("Wołek/równowaga: zachwianie przerywa zapowiedź rzutu (stan 4, bez głazu, przerwa)", w._sp == 4 and not w._beh.sp_boulder and w._beh.boulder_cd > 0.0, "sp %d boulder %s cd %.1f" % [w._sp, w._beh.sp_boulder, w._beh.boulder_cd])
	# mocne ogłuszenie (strzelba, maczeta) chwieje jak dawniej
	w._sp = 0
	w._poise_lock = 99.0
	w.take_hit({"amount": 8.0, "dir": Vector2.RIGHT, "pos": w.global_position, "shooter": int(player.player_id), "type": "bullet", "stun": 0.5})
	check("Wołek/równowaga: mocne ogłuszenie (≥ %.1f s) dalej chwieje" % Enemy.WINDUP_INTERRUPT_STUN, w._stagger >= 0.6, "%.2f" % w._stagger)
	w._stagger = 0.0
	w._poise_lock = 0.0
	w._poise = 0.0
	w.hp = w._max_hp

	# L3: rozpęd i poślizg
	var full: float = float(Defs.DEFS["wolek"]["speed"]) * Difficulty.m("enemy_speed") * float(Defs.DEFS["wolek"]["charge"]["mult"])
	w.global_position = Vector2(x0, y)
	w.velocity = Vector2.ZERO
	w._sp = 1
	w._beh.sp_t = 0.0
	w._beh.sp_dir = 1.0
	w._beh.charge_hit = true
	for i in 3:
		await get_tree().physics_frame
	check("Wołek/szarża: start z rozpędu (< 50% pełnej prędkości w pierwszych klatkach)", w._sp == 2 and absf(w.velocity.x) > 0.0 and absf(w.velocity.x) < full * 0.5, "sp %d vx %.0f / %.0f" % [w._sp, w.velocity.x, full])
	check("Wołek/szarża: kontakt gra klip zapowiedzi na kostkach (`charge_paw`, potem galop modelu)", w.visual_attack_action == "charge_paw", w.visual_attack_action)
	await get_tree().create_timer(0.3).timeout
	check("Wołek/szarża: po `charge.accel` pełna prędkość", w._sp == 2 and absf(w.velocity.x) > full * 0.97, "vx %.0f / %.0f" % [w.velocity.x, full])
	w._beh.sp_t = 0.0
	for i in 3:
		await get_tree().physics_frame
	var skid_x: float = w.global_position.x
	check("Wołek/szarża: koniec szarży → poślizg (stan 5) z hamowaniem, nie stop w miejscu", w._sp == 5 and w.velocity.x > 0.0 and w.velocity.x < full, "sp %d vx %.0f" % [w._sp, w.velocity.x])
	await get_tree().create_timer(0.6).timeout
	var slid: float = w.global_position.x - skid_x
	check("Wołek/szarża: poślizg kończy się postojem po kilkunastu px (stan 0)", w._sp == 0 and slid > 10.0 and slid < 45.0, "sp %d, %.1f px" % [w._sp, slid])

	# L2: trafiony szarżą gracz odlatuje (reakcja „blast”), Wołek hamuje zamiast przebiec przez niego
	var keep_pos: Vector2 = player.global_position
	var keep_hp: int = player.hp
	player.hp = 5
	player._invuln = 0.0
	w._beh.charge_cd = 99.0
	w.global_position = Vector2(x0 + 200.0, y)
	player.global_position = Vector2(x0 + 230.0, y)
	w.velocity = Vector2.ZERO
	w._sp = 2
	w._beh.charge_t = 99.0
	w._beh.sp_t = 1.0
	w._beh.sp_dir = 1.0
	w._beh.charge_hit = false
	var kicked := 0.0
	for i in 40:
		await get_tree().physics_frame
		kicked = maxf(kicked, float(player._kick))
		if w._beh.charge_hit:
			break
	check("Wołek/szarża: trafiony gracz dostaje odrzut %.0f px/s w kierunku szarży i reakcję „blast”" % float(Defs.DEFS["wolek"]["charge"]["knock"]),
		w._beh.charge_hit and kicked > float(Defs.DEFS["wolek"]["charge"]["knock"]) * 0.85 and player.hp < 5 and Char3D.HIT_KINDS[player.hit_kind] == "blast" and player.last_hit_source == "wolek",
		"hit %s kick %.0f hp %d kind %s src %s" % [w._beh.charge_hit, kicked, player.hp, Char3D.HIT_KINDS[player.hit_kind], player.last_hit_source])
	check("Wołek/szarża: po trafieniu hamuje (poślizg), a nie biegnie dalej", w._sp == 5, "sp %d" % w._sp)
	player.global_position = keep_pos
	player.hp = keep_hp
	player._kick = 0.0
	player._invuln = 0.0
	await get_tree().create_timer(0.6).timeout

	# A5: otrząśnięcie na końcu ogłuszenia
	w._beh.sp_dir = 1.0
	w._beh._crash()
	var rec := float(Defs.DEFS["wolek"]["charge"]["recover"])
	var stun := float(Defs.DEFS["wolek"]["charge"].get("crash_stun", Bruiser.CRASH_STUN))
	check("Wołek/ogłuszenie: na początku bez otrząśnięcia", w._sp == 4 and w.visual_attack_action != "shake" and not w._beh.recover_cued)
	await get_tree().create_timer(stun - rec + 0.1).timeout
	check("Wołek/ogłuszenie: ostatnie %.1f s to otrząśnięcie (gest `shake`), dalej stan 4" % rec, w._sp == 4 and w.visual_attack_action == "shake" and w._beh.recover_cued, "sp %d akcja %s" % [w._sp, w.visual_attack_action])
	await get_tree().create_timer(rec).timeout
	check("Wołek/ogłuszenie: po otrząśnięciu wraca do walki", w._sp == 0)

	# L4: ryk przy „zauważył cię” — kula go nie przerywa
	var w2 := _spawn("wolek", Vector2(x0 + 500.0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	w2._lead_at(w2.global_position + Vector2(-60.0, 0.0))
	w2.wake()
	await get_tree().physics_frame
	check("Wołek/ryk: obudzony staje w alercie ~0,7 s z gestem `roar`", w2.ai_name() == "alert" and w2._alert > 0.5 and w2.visual_attack_action == "roar", "%s %.2f %s" % [w2.ai_name(), w2._alert, w2.visual_attack_action])
	var left: float = w2._alert
	w2.take_hit({"amount": 8.0, "dir": Vector2.RIGHT, "pos": w2.global_position, "shooter": int(player.player_id), "type": "bullet"})
	check("Wołek/ryk: kula nie przerywa ryku (Trzosek przerywa)", w2._alert > 0.0 and is_equal_approx(w2._alert, left), "%.2f" % w2._alert)

	# etap 3 (A2/A3): zapowiedź szarży na kostkach i osobny głos każdej zapowiedzi — wybór z `_sp`, który zna każdy peer
	w._sp = 1
	w._beh.sp_t = 0.5
	w._beh.sp_duration = 0.7
	var charge_view: String = String(w.view_info().get("motion_action", ""))
	var charge_voice: String = w._beh.windup_voice()
	w._sp = 3
	w._beh.sp_boulder = false
	var throw_voice: String = w._beh.windup_voice()
	w._sp = 0
	var smash_voice: String = w._beh.windup_voice()
	check("Wołek/zapowiedzi: szarża — klip `charge_paw` i prychnięcie, rzut — stęk, cios — ryk (osobne głosy)",
		charge_view == "charge_paw" and charge_voice == "charge" and throw_voice == "throw" and smash_voice == "attack"
		and Defs.voice("wolek", "charge")[0] == "wolek_snort" and Defs.voice("wolek", "throw")[0] == "wolek_strain" and Defs.voice("wolek", "daze")[0] == "wolek_hurt",
		"%s %s %s %s" % [charge_view, charge_voice, throw_voice, smash_voice])

	# Rzeźnik (od Etapu 2 Rzeznik-AAA): własna zapowiedź `charge_butcher`, rozpęd/poślizg/odrzut/otrząśnięcie/równowaga z własnych pól `DEFS["rzeznik"]` — odizolowane od rzutów i `charge_paw` Wołka
	var r := _spawn("rzeznik", Vector2(x0 - 200.0, y))
	await get_tree().physics_frame
	r._sp = 1
	r._beh.sp_t = 0.5
	r._beh.sp_duration = 1.0
	check("Rzeźnik: własna zapowiedź szarży `charge_butcher`, głos `charge` (nie miesza się z `charge_paw` Wołka)", r.view_info().get("motion_action") == "charge_butcher" and r._beh.windup_voice() == "charge" and r._beh.charge_clip() == "charge_butcher")
	r._sp = 0
	r._beh.charge_t = 0.0
	check("Rzeźnik: własne pola rozpędu, poślizgu, odrzutu, otrząśnięcia i równowagi (bez rzutów Wołka)",
		r._beh.charge_ramp() < 0.5 and r._beh._c("skid", 0.0) > 0.0 and r._beh._c("knock", 0.0) > 0.0 and r._beh._c("recover", 0.0) > 0.0 and Defs.DEFS["rzeznik"].has("poise") and not bool(Defs.DEFS["rzeznik"].get("throws", true)))
	r._beh._end_charge()
	check("Rzeźnik: koniec szarży przechodzi w poślizg (stan 5)", r._sp == 5)
	for node in [w, w2, r, strip]:
		node.queue_free()
	await get_tree().physics_frame

## Wołek bez skrzyni w pobliżu rzuca głazem (0,5 HP = ukryte „stłuczenie” gracza, dwa głazy = serce), z przerwą zależną od trudności; skrzynia obok ma pierwszeństwo.
func _test_wolek_boulder() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var cfg: Dictionary = Defs.DEFS["wolek"]["boulder"]
	check("głaz/dane: 0,5 HP, trzy przerwy malejące z trudnością (łatwy > normalny > trudny)", is_equal_approx(float(cfg["dmg"]), 0.5) and cfg["cd"].size() == 3 and float(cfg["cd"][0]) > float(cfg["cd"][1]) and float(cfg["cd"][1]) > float(cfg["cd"][2]))
	check("głaz/trudność: przerwa z tabeli dla EASY / NORMAL / HARD, poza zakresem przycięta",
		Bruiser.boulder_cooldown(cfg, Difficulty.Level.EASY) == float(cfg["cd"][0]) and Bruiser.boulder_cooldown(cfg, Difficulty.Level.NORMAL) == float(cfg["cd"][1]) and Bruiser.boulder_cooldown(cfg, Difficulty.Level.HARD) == float(cfg["cd"][2]) and Bruiser.boulder_cooldown(cfg, 9) == float(cfg["cd"][2]))
	var y := -13500.0
	var strip := _floor(FAR_X + 27000.0, FAR_X + 27600.0, y)
	var x0 := FAR_X + 27100.0
	var w := _spawn("wolek", Vector2(x0, y))
	w.set_physics_process(false)
	var dummy := Node2D.new()
	level.add_child(dummy)
	await get_tree().physics_frame
	await get_tree().physics_frame
	w._beh.charge_cd = 99.0
	w._beh.throw_cd = 0.0
	w._beh.boulder_cd = 0.0
	dummy.global_position = Vector2(x0 + 120.0, y)
	check("głaz/wybór: brak skrzyni w pobliżu → zapowiedź rzutu głazem (nie skrzynią)", w._beh.tick_phase(0.016, dummy) and w._sp == 3 and w._beh.sp_boulder and w._beh.sp_crate == null, "sp=%d boulder=%s" % [w._sp, w._beh.sp_boulder])
	check("głaz/zapowiedź: krótsza niż rzut skrzynią (0,6 s × trudność)", w._beh.sp_t < Bruiser.THROW_WINDUP * Difficulty.m("enemy_windup") and w._beh.sp_t > 0.3, "%.2f" % w._beh.sp_t)
	w._sp = 0
	w._beh.sp_boulder = false
	w.winding = false
	w._beh.boulder_cd = 3.0
	check("głaz/cooldown: w czasie przerwy nie rzuca", not w._beh.tick_phase(0.016, dummy) and w._sp == 0)
	w._beh.boulder_cd = 0.0
	dummy.global_position = Vector2(x0 + 300.0, y)
	check("głaz/zasięg: cel dalej niż 220 px → bez rzutu", not w._beh.tick_phase(0.016, dummy) and w._sp == 0)
	dummy.global_position = Vector2(x0 + 120.0, y)
	var crate := _crate_at(Vector2(x0 + 18.0, y - 7.0))       # w miejscu chwytu (`grab.dx`) — bez podejścia (stan 6, `_test_wolek_crate_grab`)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("głaz/pierwszeństwo: skrzynia obok → rzut skrzynią, nie głazem", w._beh.tick_phase(0.016, dummy) and w._sp == 3 and not w._beh.sp_boulder and w._beh.sp_crate != null, "boulder=%s" % w._beh.sp_boulder)
	w._sp = 0
	w._beh.sp_crate = null
	w.winding = false
	w._beh.throw_cd = 5.0
	check("głaz/pierwszeństwo: skrzynia obok, ale na cooldownie → nie zastępuje jej głazem", not w._beh.tick_phase(0.016, dummy) and w._sp == 0)
	crate.queue_free()
	await get_tree().physics_frame
	w._beh.throw_cd = 0.0
	var wall := _block(Vector2(x0 + 60.0, y - 30.0), Vector2(6.0, 120.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("głaz/ściana: mur na linii rzutu → bez rzutu", not w._beh.tick_phase(0.016, dummy) and w._sp == 0)
	wall.queue_free()
	await get_tree().physics_frame

	# rzut: pocisk powstaje, przerwa wg trudności
	var prev: int = Difficulty.level
	var n0 := get_tree().get_nodes_in_group("boulders").size()
	var ok := true
	var detail := ""
	for lvl in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		Difficulty.set_level(lvl)
		w._sp = 3
		w._beh.sp_boulder = true
		w._beh.sp_dir = 1.0
		w._beh.sp_t = 0.0
		w._beh.boulder_cd = 0.0
		w._beh.tick_phase(0.016, dummy)
		ok = ok and w._sp == 0 and not w._beh.sp_boulder and is_equal_approx(w._beh.boulder_cd, float(cfg["cd"][int(lvl)]))
		detail += "%d: %.1f  " % [int(lvl), w._beh.boulder_cd]
	Difficulty.set_level(prev)
	check("głaz/rzut: pocisk powstaje, a przerwa po rzucie to 8 / 5 / 3,2 s dla łatwego / normalnego / trudnego", ok and get_tree().get_nodes_in_group("boulders").size() == n0 + 3, detail)
	for b in get_tree().get_nodes_in_group("boulders"):
		b.queue_free()
	await get_tree().physics_frame

	# trafienie: 0,5 HP → stłuczenie; drugie → realne serce; leczenie zeruje
	var hp_keep: int = player.hp
	player.hp = 3
	player.chip = 0.0
	player._invuln = 0.0
	player.deliver_chip(0.5, player.global_position + Vector2(40.0, 0.0), "boulder")
	check("głaz/gracz: pierwsze trafienie nie zabiera serca, tylko 0,5 stłuczenia i daje krótką niewrażliwość", player.hp == 3 and is_equal_approx(player.chip, 0.5) and player._invuln > 0.0 and player._invuln < 0.5, "hp=%d chip=%.1f inv=%.2f" % [player.hp, player.chip, player._invuln])
	player.deliver_chip(0.5, player.global_position + Vector2(40.0, 0.0), "boulder")
	check("głaz/gracz: w niewrażliwości kolejne trafienie jest ignorowane", player.hp == 3 and is_equal_approx(player.chip, 0.5))
	player._invuln = 0.0
	var seq0: int = player.hit_seq
	player.deliver_chip(0.5, player.global_position + Vector2(40.0, 0.0), "boulder")
	check("głaz/gracz: drugie trafienie = 1 realny HP, stłuczenie zerowe", player.hp == 2 and player.chip == 0.0, "hp=%d chip=%.1f" % [player.hp, player.chip])
	check("reakcja 3D (A1): stłuczenie zamienione w serce to dokładnie jedno trafienie (hit_seq +1, rodzaj bullet, z prawej)",
		player.hit_seq == seq0 + 1 and Char3D.HIT_KINDS[player.hit_kind] == "bullet" and player.hit_from == 1, "hit_seq +%d %s from %d" % [player.hit_seq - seq0, Char3D.HIT_KINDS[player.hit_kind], player.hit_from])
	player._invuln = 0.0
	player.deliver_chip(0.5, player.global_position + Vector2(40.0, 0.0), "boulder")
	player.apply_heal(1)
	check("głaz/gracz: leczenie zeruje stłuczenie", player.hp == 3 and player.chip == 0.0, "hp=%d chip=%.1f" % [player.hp, player.chip])
	player._invuln = 0.0

	# lot głazu: trafia gracza (chip), ściana go zatrzymuje
	var BoulderScript := load("res://scripts/boulder.gd")
	var b = BoulderScript.new()
	level.add_child(b)
	b.global_position = player.global_position + Vector2(0.0, -10.0)
	b.vel = Vector2.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("głaz/lot: głaz w punkcie trafienia gracza zadaje 0,5 i znika", is_equal_approx(player.chip, 0.5) and not is_instance_valid(b), "chip=%.1f" % player.chip)
	player.chip = 0.0
	player._invuln = 0.0
	var wall2 := _block(Vector2(x0 + 400.0, y - 30.0), Vector2(6.0, 120.0))
	var b2 = BoulderScript.new()
	level.add_child(b2)
	b2.global_position = Vector2(x0 + 340.0, y - 30.0)
	b2.vel = Vector2(400.0, 0.0)
	await get_tree().create_timer(0.35).timeout
	check("głaz/lot: ściana zatrzymuje głaz (znika bez obrażeń)", not is_instance_valid(b2) or b2.is_queued_for_deletion(), "")
	player.hp = hp_keep
	player.chip = 0.0
	for n in [w, dummy, wall2, strip]:
		n.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- Dyrektor: skład grup wg czasu i napięcia (ENEMY_PLAN.md F3.10)

## Okna czasu i napięcia w tabelach zestawów, tabele map, skala `dread`, licznik czasu fazy celu.
func _test_director_composition() -> void:
	var D := Director
	var W := D.window_factor
	check("skład/okno: początek 180 s z narastaniem 60 s — 0 w 180, 0,5 w 210, 1 w 240", W.call(180.0, [180.0, INF], 60.0) == 0.0 and absf(W.call(210.0, [180.0, INF], 60.0) - 0.5) < 0.001 and W.call(240.0, [180.0, INF], 60.0) == 1.0)
	check("skład/okno: początek 0 = od zawsze, koniec spada liniowo po `fade` (1 do końca, 0,5 w połowie, 0 po)", W.call(0.0, [0.0, 100.0], 50.0) == 1.0 and W.call(100.0, [0.0, 100.0], 50.0) == 1.0 and absf(W.call(125.0, [0.0, 100.0], 50.0) - 0.5) < 0.001 and W.call(150.0, [0.0, 100.0], 50.0) == 0.0)
	var e := [10.0, ["a"], {"time": [180.0, INF], "tension": [0.2, INF]}]
	check("skład/waga: czas i napięcie mnożą się (za wcześnie = 0, za cicho = 0, oba spełnione = pełna waga, bez kontekstu = sama waga)",
		D.entry_weight(e, {"time": 100.0, "tension": 0.5}) == 0.0 and D.entry_weight(e, {"time": 400.0, "tension": 0.05}) == 0.0 and D.entry_weight(e, {"time": 400.0, "tension": 0.5}) == 10.0 and D.entry_weight(e, {}) == 10.0 and D.entry_weight([7.0, ["a"]], {"time": 1.0}) == 7.0)
	var early := {"time": 0.0, "tension": 0.0}
	var late := {"time": 800.0, "tension": 0.6}
	var odds_early: Array = D.group_odds(D.GROUPS, early)
	var odds_late: Array = D.group_odds(D.GROUPS, late)
	var sum_late := 0.0
	for o in odds_late:
		sum_late += float(o)
	check("skład/domyślna: na starcie i w ciszy tylko pary Trzosków (100%)", float(odds_early[0]) == 100.0 and D.pick_group(D.GROUPS, 0.0, early) == ["trzosek", "trzosek"] and D.pick_group(D.GROUPS, 0.999, early) == ["trzosek", "trzosek"], str(odds_early))
	check("skład/domyślna: po 13 min przy hałasie wszystkie zestawy możliwe (też Wołek i 2 Ślepce), szanse sumują się do 100%", absf(sum_late - 100.0) < 0.5 and D.pick_group(D.GROUPS, 0.999, late) == ["zerca"] and not odds_late.has(0.0), str(odds_late))
	var quiet_late: Array = D.group_odds(D.GROUPS, {"time": 800.0, "tension": 0.0})
	check("skład/napięcie: w ciszy (napięcie 0) nawet po 13 min tylko Trzoski — Ślepce i Wołek wymagają hałasu (wagi 0)", float(quiet_late[3]) == 0.0 and float(quiet_late[4]) == 0.0 and float(quiet_late[5]) == 0.0 and float(quiet_late[2]) == 0.0, str(quiet_late))
	var mid := {"time": 300.0, "tension": 0.3}
	var m1: Array = D.group_odds(D.GROUPS_BY_MAP["z1_m1"], mid)
	var m2: Array = D.group_odds(D.GROUPS_BY_MAP["z1_m2"], mid)
	var m2_ślepiec := 0.0
	for i in D.GROUPS_BY_MAP["z1_m2"].size():
		if "slepiec" in D.GROUPS_BY_MAP["z1_m2"][i][1]:
			m2_ślepiec += float(m2[i])
	var m1_ślepiec := false
	for g in D.GROUPS_BY_MAP["z1_m1"]:
		m1_ślepiec = m1_ślepiec or ("slepiec" in g[1])
	check("skład/mapy: 1.1 nie ma Ślepców, 1.2 (głośna) ma ich wyraźnie (> 20% po 5 min przy hałasie)", not m1_ślepiec and m2_ślepiec > 20.0, "m2 ślepiec %.1f%%" % m2_ślepiec)
	check("skład/mapy: 1.1 po 5 min bez Wołka (wchodzi po 8 min)", float(m1[3]) == 0.0 and float(D.group_odds(D.GROUPS_BY_MAP["z1_m1"], {"time": 700.0, "tension": 0.3})[3]) > 0.0, str(m1))

	# każda tabela: w całej siatce czas × napięcie jest z czego losować, a na starcie tylko pierwszy zestaw (podstawa)
	var Defs := load("res://scripts/enemy_defs.gd")
	var tables: Dictionary = {"domyślna": D.GROUPS}
	for m in D.GROUPS_BY_MAP:
		tables[m] = D.GROUPS_BY_MAP[m]
	var empty_at := []
	var not_mobile := []
	var early_extra := []
	for name in tables:
		var t: Array = tables[name]
		for ti in range(0, 1201, 30):
			for te in 15:
				if D.group_odds(t, {"time": float(ti), "tension": 0.05 * float(te)}).max() <= 0.0:
					empty_at.append("%s %d/%d" % [name, ti, te])
		var o0: Array = D.group_odds(t, early)
		for i in range(1, o0.size()):
			if float(o0[i]) > 0.0:
				early_extra.append("%s #%d" % [name, i])
		for g in t:
			for k in g[1]:
				var d: Dictionary = Defs.DEFS[String(k)]
				if float(d["speed"]) <= 0.0 or d.get("hang", false) or d.get("moth", false) or d.get("behavior", "") == "mimic" or d.get("fly", false):
					not_mobile.append(String(k))
	check("skład/tabele: w całej siatce czas × napięcie każda tabela ma z czego losować", empty_at.is_empty(), str(empty_at.slice(0, 5)))
	check("skład/tabele: na starcie (czas 0, cisza) wszystkie tabele dają tylko pierwszy zestaw", early_extra.is_empty(), str(early_extra))
	check("skład/tabele: wędrować mogą tylko ruchome rodzaje (bez wiszących, stojących, latających i Mimika)", not_mobile.is_empty(), str(not_mobile))

	# czas × dread; licznik czasu fazy celu
	var keep_t: float = D._run_t
	var keep_tension: float = D.tension
	var keep_level: int = Difficulty.level
	D._run_t = 300.0
	D.tension = 0.4
	Difficulty.set_level(Difficulty.Level.EASY)
	var c_easy: Dictionary = D.build_ctx()
	Difficulty.set_level(Difficulty.Level.HARD)
	var c_hard: Dictionary = D.build_ctx()
	Difficulty.set_level(keep_level)
	check("skład/trudność: czas składu = czas fazy × dread (łatwy 180 s, trudny 450 s), napięcie i spokój z Dyrektora",
		absf(float(c_easy["time"]) - 300.0 * 0.6) < 0.01 and absf(float(c_hard["time"]) - 300.0 * 1.5) < 0.01 and is_equal_approx(float(c_hard["tension"]), 0.4) and c_hard.has("quiet"), "%.0f / %.0f" % [c_easy["time"], c_hard["time"]])
	D._run_t = 123.0
	D.reset()
	check("skład/czas: reset (nowa misja, wipe) zeruje licznik czasu fazy celu", D._run_t == 0.0)

	# integracja: `_spawn_group` losuje z kontekstem, loguje skład i stawia wędrowców (na realnej mapie, przy graczu)
	var spawned_before: int = D._roamers.size()
	D._run_t = 700.0
	D.tension = 0.5
	var keep_pos: Vector2 = player.global_position
	var nav_ids: Array = level.nav.get_point_ids()
	player.global_position = level.nav.get_point_position(nav_ids[nav_ids.size() / 2]) + Vector2(0.0, -4.0)
	# punkt środka siatki na 1.3 leży w hali Żyły — człowiek jest w niej dopiero po wyważeniu bramy (DESTRUCTION_CONTENT_PLAN.md W2), więc drzwi
	# drewniane i metalowe wyważone jak w `--maptest`; przy zamkniętej bramie dyrektor słusznie nie ma skąd dojść
	var dopen: Array = level.open_doors_for_check()
	# miejsce losuje `_pick_spot` (PICK_TRIES losowych punktów siatki): seria prób bez trafienia zdarza się rzadko, ale zdarza (CI #855) —
	# test sprawdza, że funkcja stawia grupę, więc daje jej do trzech losowań
	for _try in 3:
		D._spawn_group([player])
		await get_tree().physics_frame
		if D._roamers.size() > spawned_before:
			break
	level.close_doors_after_check(dopen)
	check("skład/spawn: `_spawn_group` z kontekstem stawia grupę wędrowców (na punkcie siatki 380–640 px od gracza)", D._roamers.size() > spawned_before, "%d, gracz kol. %d r. %d" % [D._roamers.size() - spawned_before, int(player.global_position.x / 16.0), int(player.global_position.y / 16.0)])
	player.global_position = keep_pos
	for n in D._roamers.duplicate():
		D._despawn(n)
	D._roamers.clear()
	D._groups.clear()
	D._run_t = keep_t
	D.tension = keep_tension
	D._run_t = keep_t
	D.tension = keep_tension
	await get_tree().physics_frame

# ---------------------------------------------------------------- podział enemy.gd na zachowania rodzajów (ENEMY_PLAN.md F2c / F3.1c)

## Każdy rodzaj z `behavior` w danych ma klasę zachowania, nieznane / puste zachowanie daje bezpieczną bazę, a rdzeń (`enemy.gd`) nie rozgałęzia się już po nazwie rodzaju.
func _test_behaviors() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var Base := load("res://scripts/enemy_behavior.gd")
	var bad := []
	var kinds_with := {}
	for k in Defs.DEFS:
		var b := String(Defs.DEFS[k].get("behavior", ""))
		if b != "":
			kinds_with[k] = b
			if not Base.BEHAVIORS.has(b) or not ResourceLoader.exists(String(Base.BEHAVIORS[b])):
				bad.append("%s→%s" % [k, b])
	check("zachowania: każdy `behavior` z enemy_defs.gd ma klasę (BEHAVIORS)", bad.is_empty(), str(bad))
	check("zachowania: rodzaje z własną mechaniką mają zachowanie (11 rodzajów)", kinds_with.size() == 11 and kinds_with.get("lupacz") == "mole"
		and kinds_with.get("podsluchacz") == "listener" and kinds_with.get("wolek") == "bruiser" and kinds_with.get("slepiec") == "blind" and kinds_with.get("trzosek") == "pack", str(kinds_with))
	var unknown = Base.create("nie_ma_takiego", null)
	var empty = Base.create("", null)
	check("zachowania: pusta i nieznana nazwa → baza z domyślnymi hakami (bez błędu)", unknown != null and empty != null and unknown.damage_mult() == 1.0 and unknown.threat_ok() and not unknown.tick_special(0.1) and unknown.derive_pre() == -1 and empty.returns_home() and not empty.holds_still())
	var made := true
	for b in Base.BEHAVIORS:
		var inst = Base.create(String(b), null)
		made = made and inst != null and inst.get_script().resource_path == String(Base.BEHAVIORS[b])
	check("zachowania: fabryka tworzy każdą zarejestrowaną klasę", made)
	var src := FileAccess.get_file_as_string("res://scripts/enemy.gd")
	var branches := 0
	for pat in ['kind == "', 'kind != "']:
		var from := 0
		while true:
			var i := src.find(pat, from)
			if i < 0:
				break
			branches += 1
			from = i + 1
	check("zachowania: rdzeń enemy.gd nie rozgałęzia się po nazwie rodzaju (żadnego `kind == \"…\"`)", branches == 0, "%d wystąpień" % branches)
	var w := _spawn("wolek", Vector2(FAR_X + 28000.0, -14000.0))
	var t := _spawn("trzosek", Vector2(FAR_X + 28100.0, -14000.0))
	w.set_physics_process(false)
	t.set_physics_process(false)
	check("zachowania: węzeł wroga tworzy zachowanie wg danych (Wołek: bruiser, Trzosek: pack)", w._beh.get_script().resource_path.ends_with("enemy_bruiser.gd") and t._beh.get_script().resource_path.ends_with("enemy_pack.gd"))
	w.queue_free()
	t.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- F4a: fundament elit (flaga elite, klucz downs, ogłuszenie gracza)

## Ogłuszenie gracza (Kapłan): trwa zadany czas, blokuje kolejne ogłuszenie na STUN_IMMUNITY s po nim, nie działa na leżącego; Dyrektor liczy elity i okna `downs`.
func _test_elite_foundation() -> void:
	var keep_hp: int = player.hp
	player.dead = false
	player.stun_t = 0.0
	player._stun_immune = 0.0
	player.apply_stun(0.8)
	check("stun gracza: ogłuszenie 0,8 s ustawia stan i niewrażliwość na kolejne (0,8 + 3 s)", player.is_stunned() and is_equal_approx(player.stun_t, 0.8) and is_equal_approx(player._stun_immune, 0.8 + player.STUN_IMMUNITY), "%.2f / %.2f" % [player.stun_t, player._stun_immune])
	player.stun_t = 0.0
	player.apply_stun(2.0)
	check("stun gracza: w czasie niewrażliwości kolejny stun jest ignorowany", not player.is_stunned())
	player._stun_immune = 0.0
	player.dead = true
	player.apply_stun(1.0)
	check("stun gracza: leżącego nie ogłusza", not player.is_stunned())
	player.dead = false
	player._stun_immune = 0.0
	player.apply_stun(0.0)
	check("stun gracza: zerowy czas nic nie robi", not player.is_stunned())
	player.stun_t = 0.0
	player._stun_immune = 0.0
	player.hp = keep_hp

	var D := Director
	var Defs := load("res://scripts/enemy_defs.gd")
	var consistent := true
	for k in Defs.elite_kinds():
		consistent = consistent and Defs.is_elite(String(k))
	check("elity: `elite_kinds` zwraca tylko rodzaje z flagą, zwykłe rodzaje nie są elitami", consistent and not Defs.is_elite("trzosek") and not Defs.is_elite("wolek") and not Defs.is_elite("nie_ma"))
	var with_elite := [10.0, ["wolek", "trzosek"]]
	var without := [10.0, ["trzosek", "trzosek"]]
	var full := {"elites": 1, "elite_kinds": ["wolek"]}
	var free := {"elites": 0, "elite_kinds": ["wolek"]}
	check("elity: przy zajętym limicie zestawy z elitą odpadają (waga 0), zwykłe zostają", D.entry_weight(with_elite, full) == 0.0 and D.entry_weight(without, full) == 10.0 and D.entry_weight(with_elite, free) == 10.0 and D.MAX_ELITES == 1)
	var after_down := [10.0, ["trzosek"], {"downs": [1, INF]}]
	var early_only := [10.0, ["trzosek"], {"downs": [0, 1]}]
	check("elity: okno `downs` — zestaw dopiero po pierwszym upadku, a okno [0,1] wyłącza się od drugiego",
		D.entry_weight(after_down, {"downs": 0}) == 0.0 and D.entry_weight(after_down, {"downs": 1}) == 10.0 and D.entry_weight(after_down, {"downs": 4}) == 10.0 and D.entry_weight(early_only, {"downs": 1}) == 10.0 and D.entry_weight(early_only, {"downs": 2}) == 0.0)
	var squad := [10.0, ["trzosek"], {"team": [2, INF]}]
	check("elity: okno `team` — zestaw tylko dla drużyny (człowiek z botem albo z ludźmi), nie dla samotnego",
		D.entry_weight(squad, {"team": 1}) == 0.0 and D.entry_weight(squad, {"team": 2}) == 10.0 and D.entry_weight(squad, {"team": 4}) == 10.0 and D.entry_weight(squad, {}) == 10.0)
	var ctx: Dictionary = D.build_ctx()
	check("elity: kontekst Dyrektora ma upadki, wielkość drużyny, liczbę żywych elit i rodzaje elit", ctx.has("downs") and int(ctx.get("team", 0)) == get_tree().get_nodes_in_group("players").size() and ctx.has("elites") and ctx.has("elite_kinds") and int(ctx["elites"]) == D.count_elites() and int(ctx["elites"]) == 0, str(ctx))
	var gt := ctx.duplicate()
	gt["time"] = 900.0
	gt["tension"] = 0.5
	check("elity: istniejące tabele bez elit działają jak dotąd przy pełnym kontekście", float(D.group_odds(D.GROUPS, gt)[0]) > 0.0 and absf(float(D.group_odds(D.GROUPS, gt).reduce(func(a, b): return a + b)) - 100.0) < 0.5)
	await get_tree().physics_frame

# ---------------------------------------------------------------- F4b: Kapłan (elita wsparcia: krzyk ze stunem, leczenie Trzosków)

func _test_priest() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var cfg: Dictionary = Defs.DEFS["kaplan"]
	check("Kapłan/dane: 350 HP, elita, zachowanie priest, fala 7 m (110 px, tyle co próg zapowiedzi), stun 0,8 s, cios w zwarciu za 1",
		float(cfg["hp"]) == 350.0 and bool(cfg["elite"]) and cfg["behavior"] == "priest" and is_equal_approx(float(cfg["priest"]["radius"]), 110.0) and is_equal_approx(float(cfg["priest"]["stun"]), 0.8) and int(cfg["damage"]) == 1 and Defs.elite_kinds().has("kaplan"))
	var y := -15000.0
	var strip := _floor(FAR_X + 29000.0, FAR_X + 29600.0, y)
	var x0 := FAR_X + 29300.0
	var k := _spawn("kaplan", Vector2(x0, y))
	k.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	k.active = true
	var keep_pos: Vector2 = player.global_position
	var keep_dead: bool = player.dead
	player.dead = false
	player.stun_t = 0.0
	player._stun_immune = 0.0
	k._beh.scream_cd = 0.0
	k._beh.heal_t = 99.0
	player.global_position = Vector2(x0 + 104.0, y)                          # w polu zapowiedzi (110 px)
	check("Kapłan/zapowiedź: gracz bliżej niż 110 px → zapowiedź krzyku (stan special, oczy, pierścień o promieniu fali)",
		not k._beh.tick_phase(0.016, player) and k._sp == 1 and k.winding and is_equal_approx(float(k.view_info()["tele"]), 110.0) and bool(k.view_info()["alert"]), "sp=%d tele=%s" % [k._sp, str(k.view_info()["tele"])])
	check("Kapłan/zapowiedź: w trakcie stoi w miejscu, tick przejmuje ruch (true)", k._beh.tick_phase(0.016, player))
	player.global_position = Vector2(x0 + 140.0, y)                          # wyszedł z pierścienia w trakcie zapowiedzi
	k._beh.tele_t = 0.0
	k._beh.tick_phase(0.016, player)
	check("Kapłan/krzyk: gracz, który wyszedł z pierścienia (140 px > 110 px), nie jest ogłuszony, krzyk kończy zapowiedź i wchodzi w przerwę 8 s",
		not player.is_stunned() and k._sp == 0 and not k.winding and k._beh.scream_cd > 7.0 and float(k.view_info()["tele"]) == 0.0, "stun=%s sp=%d cd=%.1f" % [player.is_stunned(), k._sp, k._beh.scream_cd])
	k._beh.scream_cd = 0.0
	player.global_position = Vector2(x0 + 60.0, y)
	k._beh.tick_phase(0.016, player)
	k._beh.tele_t = 0.0
	k._beh.tick_phase(0.016, player)
	check("Kapłan/krzyk: gracz w fali (60 px) dostaje stun 0,8 s", player.is_stunned() and is_equal_approx(player.stun_t, 0.8), "%.2f" % player.stun_t)
	await _priest_wail_floors(k, x0, y)
	player.stun_t = 0.0
	player._stun_immune = 0.0
	k._beh.scream_cd = 5.0
	player.global_position = Vector2(x0 + 40.0, y)
	check("Kapłan/przerwa: w czasie przerwy krzyku nie zaczyna zapowiedzi", not k._beh.tick_phase(0.016, player) and k._sp == 0)
	player.global_position = Vector2(x0 + 10.0, y)
	# łapa dopiero po powrocie z gestu krzyku (przegląd ruchu E2: klip `claw` w trakcie powrotu `ritual` szarpał dłonie o 0,7–1,2 m)
	var blocked: bool = k._beh.gesture_t > 0.0 and not k._beh.may_attack()
	check("Kapłan/zwarcie: w czasie powrotu z gestu krzyku nie bije łapą", blocked and k._beh.gesture_t > EnemyMotion.recovery("ritual") - 0.1, "%.2f" % k._beh.gesture_t)
	k._beh.tick_phase(EnemyMotion.recovery("ritual") + 0.01, player)
	check("Kapłan/zwarcie: gdy krzyk jest w przerwie, bije łapą; zapowiedź gra klip `claw`", k._beh.gesture_t == 0.0 and k._beh.may_attack() and (func():
		k._cd = 0.0
		k._try_begin_attack(player)
		return k._windup > 0.0 and k.winding and k.view_info().get("motion_action") == "claw" and k._beh.attack_action() == "claw").call())
	k._windup = 0.0
	k._windup_target = null
	k.winding = false
	k._beh.scream_cd = 0.0
	check("Kapłan/zwarcie: gdy krzyk jest gotowy, nie bije", not k._beh.may_attack())
	k._beh.scream_cd = 5.0
	# dystans: nie cofa się, do `hold` stoi, dalej zostawia pościg
	k.velocity = Vector2(5.0, 0.0)
	var near_hold: bool = k._beh.chase_hold(player, Vector2(60.0, 0.0), 42.0)
	var near_v: float = k.velocity.x
	k.velocity = Vector2(5.0, 0.0)
	var mid_hold: bool = k._beh.chase_hold(player, Vector2(140.0, 0.0), 42.0)
	var mid_v: float = k.velocity.x
	var far_hold: bool = k._beh.chase_hold(player, Vector2(260.0, 0.0), 42.0)
	check("Kapłan/dystans: gracz 60 i 140 px → stoi, nie cofa się, 260 px → pościg rdzenia", near_hold and near_v == 0.0 and mid_hold and mid_v == 0.0 and not far_hold, "%s %.0f / %s %.0f / %s" % [near_hold, near_v, mid_hold, mid_v, far_hold])
	# próg 145 px (przegląd ruchu E6: gracz widzi Kapłana w kadrze, ok. 160 px w bok); stojący rusza dopiero za 145 + 12 px
	# (bez kroku i postoju na zmianę co tik przy oddalającym się graczu)
	k._beh.holding = false
	var at_hold: bool = k._beh.chase_hold(player, Vector2(143.0, 0.0), 42.0)
	var in_slack: bool = k._beh.chase_hold(player, Vector2(152.0, 0.0), 42.0)
	var past_slack: bool = k._beh.chase_hold(player, Vector2(160.0, 0.0), 42.0)
	var back_in: bool = k._beh.chase_hold(player, Vector2(150.0, 0.0), 42.0)
	check("Kapłan/dystans: próg 140–150 px i zapas — staje na 143 px, stoi dalej na 152 px, rusza za 157 px i idący nie staje na 150 px",
		at_hold and in_slack and not past_slack and not back_in and float(Defs.DEFS["kaplan"]["priest"]["hold"]) >= 140.0 and float(Defs.DEFS["kaplan"]["priest"]["hold"]) <= 150.0,
		"%s %s %s %s" % [at_hold, in_slack, past_slack, back_in])
	# rozpęd (przegląd ruchu E7): pościg rdzenia daje pełną prędkość w jednym tiku, a Kapłan w szacie przyspiesza o `accel` px/s²;
	# na progu hamuje tak samo, zamiast stawać w klatce
	k._beh._vx = 0.0
	k._beh.holding = false
	k.velocity = Vector2(42.0, 0.0)
	k._beh.before_slide(0.1)
	var start_v: float = k.velocity.x
	k._beh._vx = 42.0
	k._beh.holding = true
	k.velocity = Vector2.ZERO
	k._beh.before_slide(0.1)
	var stop_v: float = k.velocity.x
	k._beh._vx = 42.0
	k._beh.holding = false
	k.velocity = Vector2(-42.0, 0.0)
	k._beh.before_slide(0.1)
	var turn_v: float = k.velocity.x
	check("Kapłan/rozpęd: rusza, staje i zawraca z przyspieszeniem `accel` (0,1 s → 30 px/s zmiany), nie w jednym tiku",
		is_equal_approx(start_v, 30.0) and is_equal_approx(stop_v, 12.0) and is_equal_approx(turn_v, 12.0), "%.1f %.1f %.1f" % [start_v, stop_v, turn_v])
	k._beh._vx = 0.0
	k.velocity = Vector2.ZERO
	# gotowy krzyk: podchodzi w pole zapowiedzi (`close` 80 px < `trigger` 110 px), gracz 110–145 px nie stoi już poza zasięgiem fali
	k._beh.scream_cd = 0.0
	k._beh.holding = true
	var ready_mid: bool = k._beh.chase_hold(player, Vector2(150.0, 0.0), 42.0)
	var ready_close: bool = k._beh.chase_hold(player, Vector2(78.0, 0.0), 42.0)
	k._beh.scream_cd = 5.0
	var cd_back: bool = k._beh.chase_hold(player, Vector2(78.0, 0.0), 42.0)
	check("Kapłan/dystans: z gotowym krzykiem idzie na gracza ze 150 px (także stojąc na progu) i staje na 80 px w polu zapowiedzi; w przerwie krzyku nie cofa się",
		not ready_mid and ready_close and cd_back and float(Defs.DEFS["kaplan"]["priest"]["close"]) < float(Defs.DEFS["kaplan"]["priest"]["trigger"]), "%s %s %s" % [ready_mid, ready_close, cd_back])
	check("Kapłan/chód: arkusz z animacją `walk` — w ruchu widok 3D dostaje chód, nie pozę spoczynku",
		(func():
			var sheet := Sprites.enemy_sheet(String(Defs.DEFS["kaplan"].get("sheet", "kaplan")))
			var body := k.get_node_or_null("Body") as AnimatedSprite2D
			return Sprites.has(sheet) and body != null and body.sprite_frames != null and body.sprite_frames.has_animation("walk")).call())

	# leczenie Trzosków: tylko ranni, tylko Trzoski (pack), tylko w zasięgu, nie ponad maks.
	player.global_position = Vector2(x0 + 400.0, y)
	var hurt := _spawn("trzosek", Vector2(x0 - 60.0, y))
	var whole := _spawn("trzosek", Vector2(x0 - 40.0, y))
	var far_t := _spawn("trzosek", Vector2(x0 - 300.0, y))
	var blind := _spawn("slepiec", Vector2(x0 + 50.0, y))
	for t in [hurt, whole, far_t, blind]:
		t.set_physics_process(false)
		t.active = true
	await get_tree().physics_frame
	hurt.hp = 10.0
	far_t.hp = 10.0
	blind.hp = 20.0
	k._beh.heal_t = 0.0
	k._beh.scream_cd = 5.0
	k._beh.summon_t = 5.0
	k._beh.gesture_t = 0.4
	k.visual_attack_action = ""
	k._beh._tick_heal(0.016)
	var healed_in_gesture: float = hurt.hp
	check("Kapłan/leczenie: w trakcie innego gestu leczy bez gestu `bless` (nie przerywa powrotu dłoni)",
		healed_in_gesture > 10.0 and k.visual_attack_action == "" and k._beh.bless_t <= 0.0, "%.2f %s" % [healed_in_gesture, k.visual_attack_action])
	hurt.hp = 10.0
	k._beh.gesture_t = 0.0
	k._beh.heal_t = 0.0
	k._beh._tick_heal(0.016)
	var max_hp: float = hurt._max_hp
	check("Kapłan/leczenie: ranny Trzosek w zasięgu +10% maks. HP, cały bez zmian, daleki i Ślepiec nie leczeni",
		absf(hurt.hp - (10.0 + max_hp * 0.10)) < 0.01 and whole.hp == whole._max_hp and far_t.hp == 10.0 and blind.hp == 20.0, "hurt=%.2f/%.1f far=%.1f" % [hurt.hp, max_hp, far_t.hp])
	check("Kapłan/leczenie: gest `bless` przy leczeniu, a następny dopiero po przerwie", k.visual_attack_action == "bless" and k._beh.bless_t > 2.0, "%s %.1f" % [k.visual_attack_action, k._beh.bless_t])
	check("Kapłan/leczenie: wiązka do leczonego widoczna w view_info (beams, 0,6 s)", (k.view_info()["beams"] as PackedVector2Array).size() == 1 and k._heal_fx_t > 0.5)
	hurt.hp = hurt._max_hp - 0.5
	k._beh.heal_t = 0.0
	k._beh._tick_heal(0.016)
	check("Kapłan/leczenie: nie przekracza maksymalnego HP", hurt.hp == hurt._max_hp, "%.2f" % hurt.hp)
	k._sp = 1
	k._beh.heal_t = 0.0
	hurt.hp = 5.0
	k._beh.tick_phase(0.016, player)
	check("Kapłan/leczenie: w zapowiedzi krzyku nie leczy", hurt.hp == 5.0)
	k._sp = 0
	k.winding = false

	# śmierć: Trzoski w pobliżu tracą morale, leczenie ustaje
	var fear0: float = whole._beh.fear
	k._beh.on_death()
	check("Kapłan/śmierć: Trzosek w pobliżu traci morale (jak po śmierci kolegi), daleki nie", is_equal_approx(whole._beh.fear - fear0, whole._beh.FEAR_PER_DEATH) and far_t._beh.fear == 0.0, "%.2f / %.2f" % [whole._beh.fear, far_t._beh.fear])

	# Dyrektor: elita w zestawie, limit jednej elity
	var D := Director
	check("Kapłan/Dyrektor: żywa elita liczy się do limitu — zestaw z Kapłanem odpada, bez żywej elity wraca",
		(func():
			var ctx: Dictionary = D.build_ctx()
			ctx["time"] = 900.0
			ctx["tension"] = 0.5
			var entry: Array = []
			for g in D.GROUPS:
				if "kaplan" in g[1]:
					entry = g
			var w_with: float = D.entry_weight(entry, ctx)
			return not entry.is_empty() and D.count_elites() == 1 and w_with == 0.0 and D.entry_weight(entry, {"time": 900.0, "tension": 0.5, "elites": 0, "elite_kinds": ["kaplan"]}) > 0.0).call())
	check("Kapłan/mapa: litera A w mapach stawia Kapłana (znacznik i odprawa)", level.THREAT_CHARS.get("A") == "kaplan")
	player.global_position = keep_pos
	player.dead = keep_dead
	player.stun_t = 0.0
	player._stun_immune = 0.0
	for n in [k, hurt, whole, far_t, blind, strip]:
		n.queue_free()
	await get_tree().physics_frame

## Kapłan stoi przodem do gracza, nie ucieka, a seria trafień nie zagłusza krzyku (ELITE_PLACEMENT_PLAN.md K2).
## Krzyk Kapłana a podłoga i strop (decyzja autora 2026-12-26): przez grunt nie ogłusza i nie zaczyna zapowiedzi, przez otwartą przestrzeń,
## z półki, ze stopnia i przez kładkę z desek — jak dotąd.
func _priest_wail_floors(k: Node2D, x0: float, y: float) -> void:
	var wail := func(at: Vector2) -> Array:
		player.global_position = at
		player.stun_t = 0.0
		player._stun_immune = 0.0
		k._sp = 0
		k.winding = false
		k._beh.gesture_t = 0.0
		var starts: bool = k._beh._player_in_trigger()
		k._beh._scream()
		var hit: bool = player.is_stunned()
		player.stun_t = 0.0
		player._stun_immune = 0.0
		return [starts, hit]
	var deck := _block(Vector2(x0 + 30.0, y - 60.0), Vector2(160.0, 16.0))      # strop nad Kapłanem, nad nim gracz
	await get_tree().physics_frame
	await get_tree().physics_frame
	var over: Array = wail.call(Vector2(x0 + 20.0, y - 68.0))
	var level_with: Array = wail.call(Vector2(x0 + 60.0, y))
	deck.global_position = Vector2(x0 + 100.0, y - 60.0)                      # półka zaczyna się 20 px dalej, gracz stoi na jej brzegu
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ledge: Array = wail.call(Vector2(x0 + 24.0, y - 68.0))
	deck.global_position = Vector2(x0 + 80.0, y - 8.0)                        # stopień 16 px
	await get_tree().physics_frame
	await get_tree().physics_frame
	var step: Array = wail.call(Vector2(x0 + 60.0, y - 16.0))
	deck.global_position = Vector2(x0 + 30.0, y - 60.0)
	deck.collision_layer = 16                                                  # kładka z desek
	await get_tree().physics_frame
	await get_tree().physics_frame
	var planks: Array = wail.call(Vector2(x0 + 20.0, y - 68.0))
	deck.queue_free()
	var curb := _block(Vector2(x0 + 30.0, y - 13.0), Vector2(4.0, 26.0))      # niski murek przed graczem na stopniu: krzyk idzie z ust ponad nim
	await get_tree().physics_frame
	await get_tree().physics_frame
	var over_curb: Array = wail.call(Vector2(x0 + 60.0, y - 10.0))
	curb.queue_free()
	var under: Array = wail.call(Vector2(x0 + 20.0, y + 40.0))                # piętro niżej, pod podłogą Kapłana
	await get_tree().physics_frame
	check("Kapłan/krzyk: przez strop i podłogę nie ogłusza ani nie zaczyna zapowiedzi", over == [false, false] and under == [false, false], "%s %s" % [over, under])
	check("Kapłan/krzyk: na tym samym poziomie, na brzegu półki, na stopniu, przez deski i nad niskim murkiem ogłusza jak dotąd",
		level_with == [true, true] and ledge == [true, true] and step == [true, true] and planks == [true, true] and over_curb == [true, true], "%s %s %s %s %s" % [level_with, ledge, step, planks, over_curb])
	player.global_position = Vector2(x0 + 60.0, y)

func _test_priest_stance() -> void:
	var y := -15000.0
	var x0 := FAR_X + 29300.0
	var strip := _floor(FAR_X + 28000.0, FAR_X + 30600.0, y)
	var keep_pos: Vector2 = player.global_position
	var keep_dead: bool = player.dead
	player.dead = false
	var k := _spawn("kaplan", Vector2(x0, y))
	await get_tree().physics_frame
	k._beh.heal_t = 99.0
	k._beh.scream_cd = 99.0
	k._facing = 1.0
	player.global_position = Vector2(x0 - 300.0, y)
	for i in 10:
		player.velocity = Vector2.ZERO
		await get_tree().physics_frame
	check("Kapłan/postawa: śpiący nie obraca się do gracza", k._facing == 1.0 and not k.active)
	k.wake()
	k._alert = 0.0
	var walked := false
	for i in 60:                                                           # gracz daleko z lewej: Kapłan idzie ku niemu i patrzy, dokąd idzie
		player.global_position = Vector2(x0 - 300.0, y)
		player.velocity = Vector2.ZERO
		await get_tree().physics_frame
		walked = walked or (k.velocity.x < -1.0 and k._facing < 0.0)
	check("Kapłan/postawa: idzie ku graczowi przodem", walked, "vx=%.0f facing=%.0f" % [k.velocity.x, k._facing])
	var start_x: float = k.global_position.x
	var px: float = start_x - 90.0
	for i in 120:                                                          # gracz 90 px obok: Kapłan zostaje na miejscu, przodem
		player.global_position = Vector2(px, y)
		player.velocity = Vector2.ZERO
		await get_tree().physics_frame
	# hamuje z rozpędu `accel` (E7) — dojeżdża najwyżej drogę hamowania ku graczowi, nigdy od niego
	var brake: float = pow(float(k._def["speed"]), 2.0) / (2.0 * float(EnemyDefs.DEFS["kaplan"]["priest"]["accel"])) + 3.0
	check("Kapłan/postawa: gracz na 90 px — nie cofa się, staje w drodze hamowania i patrzy na niego",
		k.global_position.x - start_x < 0.5 and start_x - k.global_position.x < brake and k._facing < 0.0 and not k._is_behind(Vector2(1.0, 0.0)), "dx=%.1f facing=%.0f" % [k.global_position.x - start_x, k._facing])
	check("Kapłan/postawa: widok bierze kierunek z serwera", k._beh.server_facing())
	k.hp = 100000.0
	k._max_hp = 100000.0
	k._beh.scream_cd = 0.0
	var began := false
	for i in 30:                                                           # seria: co 6 fizycznych klatek ok. 0,1 s, jak M-83
		player.global_position = Vector2(px, y)
		player.velocity = Vector2.ZERO
		if i % 6 == 0:
			k.take_hit({"amount": 8.0, "dir": Vector2(1, 0), "shooter": 1, "w": Weapons.M83, "type": "bullet", "pos": k.global_position})
		await get_tree().physics_frame
		began = began or k._sp == 1
	check("Kapłan/postawa: seria trafień nie chwieje go i nie blokuje zapowiedzi krzyku", began and k._stagger <= 0.0, "sp=%d stagger=%.2f" % [k._sp, k._stagger])
	k._sp = 0
	k.winding = false
	player.global_position = keep_pos
	player.dead = keep_dead
	player.stun_t = 0.0
	player._stun_immune = 0.0
	for n in [k, strip]:
		n.queue_free()
	await get_tree().physics_frame

## Wzywanie Trzosków (ELITE_PLACEMENT_PLAN.md K3): gest, punkt poza kadrem, odstęp, limit, przerwanie, bez XP i łupu, śmierć i restart.
func _test_priest_summon() -> void:
	var y := -15000.0
	var x0 := FAR_X + 29300.0
	var keep_dead: bool = player.dead
	var keep_pos: Vector2 = player.global_position
	player.dead = false
	player.global_position = player._spawn_point            # prawdziwa mapa: punkt wezwania z grafu nawigacji
	var strip := _floor(FAR_X + 28000.0, FAR_X + 30600.0, y)
	var k := _spawn("kaplan", Vector2(x0, y))
	k.set_physics_process(false)
	await get_tree().physics_frame
	k.active = true
	var b = k._beh
	b.scream_cd = 99.0
	b.heal_t = 99.0
	var lvl0: int = Difficulty.level
	var caps := []
	for lv in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		Difficulty.level = lv
		caps.append(b.summon_cap())
	Difficulty.level = lvl0
	check("Kapłan/wzywanie: limit żywych wezwanych EASY 3, NORMAL 4, HARD 6", caps == [3, 4, 6], str(caps))
	k._target = null
	k._has_lead = false
	b.summon_t = 0.0
	b.tick_phase(0.016, null)
	check("Kapłan/wzywanie: bez celu i śladu nie wzywa", k._sp == 0 and b.summon_t > 0.0)
	k._target = player
	player.dead = true
	b.summon_t = 0.0
	b.tick_phase(0.016, null)
	check("Kapłan/wzywanie: gdy wszyscy leżą, nie zaczyna gestu", k._sp == 0 and b.summon_t > 0.0 and b.waves == 0)
	player.dead = false
	b.summon_t = 0.0
	b.tick_phase(0.016, null)
	player.dead = true
	b.tele_t = 0.0
	b.tick_phase(0.016, null)
	check("Kapłan/wzywanie: upadek w trakcie gestu — bez fali, licznik stoi, ponowna próba po 3 s", k._sp == 0 and b.waves == 0 and b.alive_minions().is_empty() and is_equal_approx(b.summon_t, 3.0), "fale=%d t=%.1f" % [b.waves, b.summon_t])
	player.dead = false
	k._target = player
	b.summon_t = 0.0
	b.tick_phase(0.016, player)
	var info: Dictionary = k.view_info()
	check("Kapłan/wzywanie: gest przejmuje ruch, gra klip `summon`, bez pierścienia krzyku", k._sp == b.SP_SUMMON and k.winding and info.get("motion_action") == "summon" and float(info["tele"]) == 0.0 and b.tick_phase(0.016, player))
	b.tele_t = 0.0
	b.tick_phase(0.016, player)
	for i in 12:                                                        # `_pick_spot` losuje punkty: w grze następna próba idzie po `summon.retry` s
		if not b.alive_minions().is_empty():
			break
		b._finish_summon()
	var first: Array = b.alive_minions().duplicate()
	var spots_ok := first.size() == 2
	for m in first:
		var dist: float = (m as Node2D).global_position.distance_to(player.global_position)
		spots_ok = spots_ok and dist >= 300.0 and dist <= 720.0
	check("Kapłan/wzywanie: po geście 2 Trzoski poza kadrem, kontakt `summon`, odstęp 14 s", spots_ok and k.visual_attack_action == "summon" and b.waves == 1 and k._sp == 0 and not k.winding and is_equal_approx(b.summon_t, 14.0), "%d t=%.1f" % [first.size(), b.summon_t])
	var flags := not first.is_empty()
	for m in first:
		flags = flags and m.summoned and m.omniscient and m.kind == "trzosek" and m.active
	check("Kapłan/wzywanie: wezwani jak Trzoski bossa (bez XP i łupu, wiedzą, gdzie są gracze, obudzeni)", flags)
	b.waves = 3
	b.spawn_wave(Vector2(x0 + 300.0, y))
	check("Kapłan/wzywanie: od trzeciego wezwania 3 Trzoski, przycięte do limitu 4", b.alive_minions().size() == 4, str(b.alive_minions().size()))
	b.summon_t = 0.0
	b.tick_phase(0.016, player)
	check("Kapłan/wzywanie: przy limicie nie zaczyna gestu i czeka", k._sp == 0 and b.summon_t > 0.0)
	b.alive_minions()[0].take_bullet(k.global_position, 9999.0)
	b.summon_t = 0.0
	k.hp = 300.0
	b.tick_phase(0.016, player)
	k.hp -= 30.0
	b.tick_phase(0.016, player)
	check("Kapłan/wzywanie: 30 obrażeń w trakcie gestu go nie przerywa", k._sp == b.SP_SUMMON)
	k.hp -= 30.0
	var waves0: int = b.waves
	b.tick_phase(0.016, player)
	check("Kapłan/wzywanie: 60 obrażeń przerywa gest, następne po 6 s", k._sp == 0 and not k.winding and b.waves == waves0 and is_equal_approx(b.summon_t, 6.0), "sp=%d t=%.1f" % [k._sp, b.summon_t])
	var left: Array = b.alive_minions().duplicate()
	b.on_death()
	var none_yet := not left.is_empty()
	for m in left:
		none_yet = none_yet and m.alive
	# padają po kolei w 0,1–0,5 s od śmierci Kapłana, bliżsi pierwsi (przegląd ruchu E7) — nie wszyscy w jednej klatce
	var t_dead := {}
	var waited := 0.0
	while waited < 0.8 and t_dead.size() < left.size():
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		for m in left:
			if not t_dead.has(m) and (not is_instance_valid(m) or not m.alive):
				t_dead[m] = waited
	var all_dead := t_dead.size() == left.size()
	var times: Array = t_dead.values()
	times.sort()
	var spread_ok: bool = all_dead and float(times[0]) >= 0.04 and float(times[0]) <= 0.2 and float(times[-1]) >= 0.4 and float(times[-1]) <= 0.6
	check("Kapłan/wzywanie: śmierć Kapłana zabija wezwanych po kolei w 0,1–0,5 s, nie w tej samej klatce",
		none_yet and all_dead and spread_ok and b.alive_minions().is_empty(), "%s %s %s" % [none_yet, all_dead, str(times)])
	b.waves = 0
	b.spawn_wave(Vector2(x0 + 300.0, y))
	var prefix: String = b._minion_prefix()
	k.reset_enemy()
	await get_tree().physics_frame
	check("Kapłan/wzywanie: restart usuwa wezwanych i zeruje liczniki", b.minions.is_empty() and b.waves == 0 and is_equal_approx(b.summon_t, 6.0) and level.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with(prefix)).is_empty())
	player.dead = keep_dead
	player.global_position = keep_pos
	for n in [k, strip]:
		n.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- Kapłan pod niską kładką (model 44 px, ciało 32 px)

## Kapłan ma model 3,6 m (44 px), a ciało 32 px — nawigacja wpuszczała go pod kładki 2 kafle nad podłogą (spód 29 px) i deski szły modelowi
## przez pierś (1.1, jaskinia). Kolumna z mniejszą ilością miejsca niż `headroom` działa na niego jak ściana, Trzosek przechodzi dalej;
## Dyrektor nie stawia tam grupy z Kapłanem. Na prawdziwej mapie testu (1.3): pierwsza kolumna pod niską kładką z płaskim podejściem.
func _test_priest_headroom() -> void:
	var need := float(EnemyDefs.tall_need("kaplan"))
	check("Kapłan/strop: omija niskie miejsca (`tall` avoid) i potrzebuje 44 px nad stopami (wysokość modelu)", EnemyDefs.tall_mode("kaplan") == "avoid" and is_equal_approx(need, 44.0), str(need))
	var edge := _low_edge(need, 6)
	check("Kapłan/strop: mapa testu ma niską kładkę z płaskim podejściem", not edge.is_empty())
	if edge.is_empty():
		return
	var low: Vector2 = edge[0]
	var start: Vector2 = edge[1]
	var dir: float = edge[2]
	check("Kapłan/strop: level.headroom — pod kładką mniej niż 44 px, w podejściu 44", float(level.headroom(low.x, low.y, need)) < need
		and float(level.headroom(start.x, start.y, need)) >= need, "pod %.1f px w %s" % [float(level.headroom(low.x, low.y, need)), str(low)])
	check("Kapłan/strop: Director.room_ok — Kapłan nie pod kładką, w podejściu tak; same Trzoski wszędzie; Kapłan drugi w grupie też liczony",
		not Director.room_ok(level, ["kaplan"], low) and Director.room_ok(level, ["kaplan"], start) and Director.room_ok(level, ["trzosek", "trzosek"], low)
		and not Director.room_ok(level, ["trzosek", "kaplan"], low - Vector2(14.0, 0.0)))
	var reach := {}
	for kind in ["kaplan", "trzosek"]:
		var e := _spawn(kind, start)
		e.set_physics_process(false)
		var dt := 1.0 / 60.0
		var under := 0.0                                                        # najmniej miejsca nad stopami po drodze
		for f in 150:
			e.velocity.x = dir * 60.0
			e._headroom_guard(dt)
			e._apply_gravity(dt)
			e._slide()
			under = minf(under if f > 0 else need, float(level.headroom(e.global_position.x + dir * 6.0, e.global_position.y, need)))
			await get_tree().physics_frame
		reach[kind] = [(e.global_position.x - low.x) * dir, under]
		e.queue_free()
	var kr: Array = reach["kaplan"]
	var tr: Array = reach["trzosek"]
	check("Kapłan/strop: idzie do niskiej kładki i staje przed nią — przód ciała nie wchodzi pod deski",
		float(kr[1]) >= need and float(kr[0]) > -24.0 and float(kr[0]) < 0.0, "przed kolumną %.1f px, najmniej miejsca %.1f px" % [-float(kr[0]), float(kr[1])])
	check("Kapłan/strop: Trzosek tą samą drogą przechodzi pod kładką", float(tr[0]) > 8.0, "%.1f px za brzegiem" % float(tr[0]))
	var k := _spawn("kaplan", low)
	k.set_physics_process(false)
	for f in 4:
		k._apply_gravity(1.0 / 60.0)
		k._slide()
		await get_tree().physics_frame
	k.velocity.x = -dir * 60.0
	k._headroom_guard(1.0 / 60.0)
	check("Kapłan/strop: już pod kładką (spadł, pchnięty) może spod niej wyjść", absf(k.velocity.x) > 1.0 and float(level.headroom(k.global_position.x, k.global_position.y, need)) < need)
	k.queue_free()
	await get_tree().physics_frame

## Pierwsza (od lewej) kolumna mapy testu, w której stoi się na litym gruncie, ciało (2 kafle) się mieści, ale nad stopami jest mniej niż
## `below` px (domyślnie `need`), z płaskim podejściem `run` kafli z co najmniej `need` px nad stopami. [stopy pod kładką, stopy na początku
## podejścia, kierunek ku kładce].
func _low_edge(need: float, run: int, below := -1.0) -> Array:
	if below <= 0.0:
		below = need
	var rows: int = level._map.size()
	var cols: int = (level._map[0] as String).length()
	var t := float(level.TILE)
	var stand := func(c: int, r: int) -> bool:
		return level._is_solid(c, r) and not level._is_solid(c, r - 1) and not level._is_solid(c, r - 2) and not level._is_platform_cell(c, r - 1)
	for r in range(3, rows):
		for c in range(run + 1, cols - run - 1):
			var feet := float(r) * t
			if not stand.call(c, r) or float(level.headroom((float(c) + 0.5) * t, feet, need)) >= below:
				continue
			for dir in [-1, 1]:
				var ok := true
				for j in range(1, run + 1):
					var cc: int = c - dir * j
					if not stand.call(cc, r) or float(level.headroom((float(cc) + 0.5) * t, feet, need)) < need:
						ok = false
						break
				if ok:
					return [Vector2((float(c) + 0.5) * t, feet), Vector2((float(c - dir * (run - 1)) + 0.5) * t, feet), float(dir)]
	return []

## Przeciskanie wysokich (CLEARANCE_PLAN.md D1, D2, D4) na niskiej kładce mapy testu: Wołek (`tall` squeeze) wchodzi pod nią, a jego strefa
## trafień ma wysokość prześwitu (pocisk nad schylonym przelatuje), po wyjściu znów `hurt_h`; rozbieg szarży pod kratę 2 kafle nad podłogą —
## Wołek się mieści (CHARGE_DUCK), Rzeźnik nie; Rzeźnik w szarży pod nią uderza w belkę i się ogłusza (`_sp` 4) przed jej kolumną.
func _test_squeeze() -> void:
	var dt := 1.0 / 60.0
	check("schylanie/dane: Rzeźnik, Wołek, Podsłuchacz i Żerca się przeciskają (`tall` squeeze), potrzeba = hurt_h",
		["rzeznik", "wolek", "podsluchacz", "zerca"].all(func(k): return EnemyDefs.tall_mode(k) == "squeeze" and is_equal_approx(EnemyDefs.tall_need(k), float(EnemyDefs.value(k, "hurt_h")))))
	var need := float(EnemyDefs.tall_need("wolek"))
	var edge := _low_edge(44.0, 6, need)
	check("schylanie: mapa testu ma kładkę niższą niż Wołek (%.0f px) z podejściem na 44 px" % need, not edge.is_empty())
	if edge.is_empty():
		return
	var low: Vector2 = edge[0]
	var start: Vector2 = edge[1]
	var dir: float = edge[2]
	var w := _spawn("wolek", low)
	w.set_physics_process(false)
	for f in 4:
		w._apply_gravity(dt)
		w._slide()
		await get_tree().physics_frame
	w._squeeze_tick()
	var hs := w.get_meta("hurt_shape") as CollisionShape2D
	var h_low := (hs.shape as RectangleShape2D).size.y
	var room := float(w.room_over_body(need))
	var size_y := float((EnemyDefs.DEFS["wolek"]["size"] as Vector2).y)
	check("schylanie/Wołek: pod kładką strefa trafień na wysokość prześwitu (D4)", h_low < need - 1.0 and is_equal_approx(h_low, maxf(room, size_y))
		and is_equal_approx(hs.position.y, -h_low * 0.5), "strefa %.1f px, prześwit %.1f px" % [h_low, room])
	w.global_position = start
	w._squeeze_tick()
	var h_free := (hs.shape as RectangleShape2D).size.y
	check("schylanie/Wołek: po wyjściu spod kładki strefa znów %.0f px (hurt_h)" % need, is_equal_approx(h_free, need), "%.1f px" % h_free)
	w.queue_free()
	var run := absf(low.x - start.x) + 16.0
	var wk := _spawn("wolek", start)
	var rz := _spawn("rzeznik", start)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var deck := float(level.headroom(low.x, low.y, 80.0))
	check("schylanie/szarża: rozbieg pod kładkę %.1f px — Wołek się mieści, Rzeźnik nie (CHARGE_DUCK × wysokość modelu)" % deck,
		wk._beh._run_clear(dir, run) and not rz._beh._run_clear(dir, run))
	wk.queue_free()
	rz.queue_free()
	await get_tree().physics_frame
	var br := _spawn("rzeznik", start)
	br.active = true
	br._sp = 2
	br._beh.sp_dir = dir
	br._beh.sp_t = 1.2
	br._beh.charge_hit = true
	var crashed := false
	var at := INF
	for f in 90:
		await get_tree().physics_frame
		if br._sp == 4:
			crashed = true
			at = (br.global_position.x - low.x) * dir
			break
	check("schylanie/szarża: Rzeźnik w szarży pod kładkę uderza w belkę i się ogłusza przed jej kolumną (D2)", crashed and at < 0.0,
		"sp=%d, %.1f px od kolumny kładki" % [br._sp, at])
	br.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- F4c: Rzeźnik (miniboss: sparametryzowany Wołek, szarża przez barykady)

func _test_butcher() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var cfg: Dictionary = Defs.DEFS["rzeznik"]
	check("Rzeźnik/dane: 400 HP, elita, pancerz 4, szarża 1,0 s zapowiedzi / 1,4 s i co najmniej 288 px / ×3,2 / przerwa 9 s, bez rzutów, łamie barykady, odporny na ogłuszenie",
		float(cfg["hp"]) == 400.0 and bool(cfg["elite"]) and float(cfg["armor"]) == 4.0 and cfg["behavior"] == "bruiser" and not bool(cfg["throws"]) and bool(cfg["breaks_barricades"]) and bool(cfg["stun_resist"])
		and is_equal_approx(float(cfg["charge"]["windup"]), 1.0) and is_equal_approx(float(cfg["charge"]["time"]), 1.4) and is_equal_approx(float(cfg["charge"]["run"]), 288.0) and is_equal_approx(float(cfg["charge"]["mult"]), 3.2) and is_equal_approx(float(cfg["charge"]["cd"]), 9.0) and Defs.elite_kinds().has("rzeznik"))
	var y := -16000.0
	var strip := _floor(FAR_X + 30000.0, FAR_X + 30900.0, y)
	var x0 := FAR_X + 30100.0
	var r := _spawn("rzeznik", Vector2(x0, y))
	r.set_physics_process(false)
	var dummy := Node2D.new()
	level.add_child(dummy)
	await get_tree().physics_frame
	await get_tree().physics_frame
	r.active = true
	r._beh.charge_cd = 0.0
	r._beh.throw_cd = 0.0
	_ground(r)
	dummy.global_position = Vector2(x0 + 200.0, y)
	check("Rzeźnik/szarża: cel 200 px na tym samym poziomie → zapowiedź 1,0 s (stan special, winding)", r._beh.tick_phase(0.016, dummy) and r._sp == 1 and r.winding and is_equal_approx(r._beh.sp_t, 1.0 * Difficulty.m("enemy_windup")), "sp=%d t=%.2f" % [r._sp, r._beh.sp_t])
	r._beh.sp_t = 0.0
	r._beh.tick_phase(0.016, dummy)
	var speed_expect: float = 60.0 * Difficulty.m("enemy_speed") * 3.2
	var dur_expect: float = maxf(1.4, 288.0 / speed_expect) + 0.28 * (1.0 - Bruiser.CHARGE_START) * 0.5
	check("Rzeźnik/szarża: po zapowiedzi pędzi 1,4 s, a wolniejszy tyle, żeby przebiec 288 px (+ kompensacja rozpędu), z prędkością ×3,2 (dane `charge`, nie stałe Wołka)", r._sp == 2 and is_equal_approx(r._beh.sp_t, dur_expect), "sp=%d t=%.3f vs %.3f" % [r._sp, r._beh.sp_t, dur_expect])
	r._beh.charge_t = 0.5
	r._beh.tick_phase(0.016, dummy)
	check("Rzeźnik/szarża: prędkość w szarży po rozpędzie = prędkość × mnożnik trudności × 3,2", absf(r.velocity.x - speed_expect) < 0.01, "%.1f vs %.1f" % [r.velocity.x, speed_expect])
	r._beh.sp_t = 0.0
	r._beh.tick_phase(0.016, dummy)
	check("Rzeźnik/szarża: po niej poślizg (stan 5) i przerwa 9 s (× trudność)", r._sp == 5 and is_equal_approx(r._beh.charge_cd, 9.0 * Difficulty.m("enemy_cd")), "sp=%d cd=%.2f" % [r._sp, r._beh.charge_cd])
	r._beh.sp_t = 0.0
	r._beh.tick_phase(0.016, dummy)
	check("Rzeźnik/szarża: koniec poślizgu wraca do stanu 0", r._sp == 0)
	# bez rzutów: skrzynia obok i cel w zasięgu rzutu, szarża zablokowana cooldownem
	var crate := _crate_at(Vector2(x0 + 10.0, y - 7.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	r._beh.charge_cd = 99.0
	r._beh.boulder_cd = 0.0
	dummy.global_position = Vector2(x0 + 140.0, y)
	check("Rzeźnik/bez rzutów: skrzynia obok i cel w zasięgu rzutu — nie rzuca ani skrzynią, ani głazem", not r._beh.tick_phase(0.016, dummy) and r._sp == 0)
	crate.queue_free()
	# odporność na ogłuszenie i odrzut
	r.velocity = Vector2.ZERO
	r._windup = 0.5
	r._windup_target = dummy
	r.winding = true
	r.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": r.global_position, "shooter": int(player.player_id), "type": "bullet", "stun": 1.0, "knock": 200.0})
	check("Rzeźnik/odporność: mocne ogłuszenie nie przerywa zapowiedzi i nie chwieje (stagger 0), odrzut ≤ 5% (≤ 10 px/s przy 200)", r._windup == 0.5 and r._stagger == 0.0 and absf(r.velocity.x) <= 10.0, "windup=%.2f stagger=%.2f vx=%.1f" % [r._windup, r._stagger, r.velocity.x])
	r._windup = 0.0
	r.winding = false
	r._windup_target = null

	# barykada: szarża przebija zamurowane przejście, Wołek o nie się rozbija
	var wall = level.BREAKABLE.new()
	wall.name = "TestWallR"
	wall.rows = 3
	wall.position = Vector2(x0 + 400.0, y)
	level.add_child(wall)
	var br := _spawn("rzeznik", Vector2(x0 + 330.0, y))
	br.active = true
	br._sp = 2
	br._beh.sp_dir = 1.0
	br._beh.sp_t = 1.2
	br._beh.charge_hit = true
	var wall2 = level.BREAKABLE.new()
	wall2.name = "TestWallW"
	wall2.rows = 3
	wall2.position = Vector2(x0 + 800.0, y)
	level.add_child(wall2)
	var wk := _spawn("wolek", Vector2(x0 + 730.0, y))
	wk.active = true
	wk._sp = 2
	wk._beh.sp_dir = 1.0
	wk._beh.sp_t = 1.2
	wk._beh.charge_hit = true
	await get_tree().create_timer(1.0).timeout
	check("Rzeźnik/barykada: szarża rozbija zamurowane przejście i nie ogłusza się o nie", (not is_instance_valid(wall) or wall.hp <= 0.0) and br._sp != 4, "hp=%s sp=%d" % [str(wall.hp) if is_instance_valid(wall) else "rozbita", br._sp])
	check("Rzeźnik/barykada: zwykły Wołek o taką samą ścianę się rozbija (ogłuszony, ściana cała)", is_instance_valid(wall2) and wall2.hp == wall2.max_hp() and wk._sp == 4, "hp=%s sp=%d" % [str(wall2.hp) if is_instance_valid(wall2) else "?", wk._sp])
	check("Rzeźnik/mapa: litera U w mapach stawia Rzeźnika, Dyrektor ma Rzeźnika w tabelach", level.THREAT_CHARS.get("U") == "rzeznik" and (func():
		for g in Director.GROUPS:
			if g[1] == ["rzeznik"]:
				return true
		return false).call())
	for n in [r, br, wk, dummy, wall, wall2, strip]:
		if is_instance_valid(n):
			n.queue_free()
	await get_tree().physics_frame

## Rzeźnik — Etap 1 (raport Rzeznik-AAA 2026-12-21): przepychanie beczek i rozbijanie skrzyń w zwykłym marszu (L1),
## odstęp od gracza, cios tylko z przodu i utrzymanie zwrotu po odbiciu w zderzeniu `sp=4` (L2) oraz kesz poziomu (P1).
## Wołek (wspólny `enemy_bruiser.gd`) zostaje bez zmian.
func _test_butcher_etap1() -> void:
	var dt := 1.0 / Engine.physics_ticks_per_second
	var y := -16500.0
	var x0 := FAR_X + 30100.0
	var strip := _floor(x0 - 150.0, x0 + 1150.0, y)
	var keep_pos: Vector2 = player.global_position
	var keep_hp: int = player.hp
	var keep_dead: bool = player.dead
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.dead = false
	player.hp = 5
	player._invuln = 0.0

	# Izolacja Wołka: żadna zmiana Rzeźnika nie zmienia zachowania Wołka
	var wk := _spawn("wolek", Vector2(x0 - 80.0, y))
	wk.set_physics_process(false)
	await get_tree().physics_frame
	wk._sp = 4
	check("Rzeźnik/E1 izolacja Wołka: Wołek bez shove_props, stop_gap=3, front_gap=-1, bez holds_facing w sp=4",
		not bool(EnemyDefs.DEFS["wolek"].get("shove_props", false))
		and is_equal_approx(wk._beh.stop_gap(), 3.0)
		and is_equal_approx(wk._beh.front_gap(player), -1.0)
		and not wk._beh.holds_facing(),
		"stop=%.1f front=%.1f holds=%s" % [wk._beh.stop_gap(), wk._beh.front_gap(player), wk._beh.holds_facing()])
	wk.queue_free()

	# L1a: wolna beczka na drodze Rzeźnika — przepycha ją w marszu bez wybuchu i bez obrażeń
	var b1: RigidBody2D = PROP_SCRIPT.new()
	b1.kind = "barrel"
	level.add_child(b1)
	b1.global_position = Vector2(x0 + 24.0, y)
	var r1 := _spawn("rzeznik", Vector2(x0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	r1.omniscient = true
	r1.active = true
	r1._beh.charge_cd = 99.0
	player.global_position = Vector2(x0 + 180.0, y)
	var t := 0.0
	while t < 1.8 and r1.global_position.x < x0 + 52.0:
		await get_tree().physics_frame
		t += dt
	check("Rzeźnik/E1 L1 beczka: przepycha beczkę w zwykłym marszu bez uszkodzenia i wybuchu",
		r1.global_position.x >= x0 + 50.0 and b1.global_position.x > x0 + 55.0 and not b1.exploded and is_equal_approx(b1.hp, b1.max_hp()),
		"rx=%.1f bx=%.1f hp=%.0f/%.0f expl=%s" % [r1.global_position.x - x0, b1.global_position.x - x0, b1.hp, b1.max_hp(), b1.exploded])
	r1.queue_free()
	b1.queue_free()
	await get_tree().physics_frame

	# L1b: beczka zaklinowana o ścianę — po ≥0,25 s odrzucona łukiem za Rzeźnika bez obrażeń dla gracza (`thrown_t == 0`)
	var xw := x0 + 340.0
	var wall_b := _block(Vector2(xw, y - 30.0), Vector2(16.0, 60.0))
	var b2: RigidBody2D = PROP_SCRIPT.new()
	b2.kind = "barrel"
	level.add_child(b2)
	b2.global_position = Vector2(xw - 15.0, y)
	var r2 := _spawn("rzeznik", Vector2(xw - 42.0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	r2.omniscient = true
	r2.active = true
	r2._beh.charge_cd = 99.0
	player.global_position = Vector2(xw + 60.0, y)
	var min_by := y
	var tossed := false
	var hurt_thrown := false
	var flipped_back := false
	t = 0.0
	while t < 1.6:
		await get_tree().physics_frame
		t += dt
		min_by = minf(min_by, b2.global_position.y)
		if b2.linear_velocity.y < -180.0 and b2.linear_velocity.x < -60.0:
			tossed = true
		if b2.thrown_t > 0.0:
			hurt_thrown = true
		if r2._facing < 0.0 or r2._view_facing < 0.0:
			flipped_back = true
	check("Rzeźnik/E1 L1 zaklinowana beczka: przerzucona łukiem za Rzeźnika bez wybuchu, bez thrown_t i bez obrotu tyłem",
		tossed and min_by < y - 36.0 and b2.global_position.x < r2.global_position.x - 10.0 and not flipped_back and not hurt_thrown and not b2.exploded and is_equal_approx(b2.hp, b2.max_hp()),
		"tossed=%s h=%.1f px bx-rx=%.1f flip=%s expl=%s" % [tossed, y - min_by, b2.global_position.x - r2.global_position.x, flipped_back, b2.exploded])
	r2.queue_free()
	b2.queue_free()
	wall_b.queue_free()
	await get_tree().physics_frame

	# L1c: skrzynia na drodze — Rzeźnik rozbija ją w zwykłym marszu
	var c1: RigidBody2D = PROP_SCRIPT.new()
	c1.kind = "crate"
	level.add_child(c1)
	c1.global_position = Vector2(x0 + 460.0, y)
	var r3 := _spawn("rzeznik", Vector2(x0 + 432.0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	r3.omniscient = true
	r3.active = true
	r3._beh.charge_cd = 99.0
	player.global_position = Vector2(x0 + 580.0, y)
	t = 0.0
	while t < 1.5 and not c1.exploded:
		await get_tree().physics_frame
		t += dt
	for _i in 15:
		await get_tree().physics_frame
	check("Rzeźnik/E1 L1 skrzynia: rozbija skrzynię na drodze w zwykłym marszu",
		c1.exploded and r3.global_position.x > x0 + 448.0, "expl=%s rx=%.1f" % [c1.exploded, r3.global_position.x - (x0 + 432.0)])
	# Bezpieczeństwo usuniętego węzła `_shove_prop`/`_shove_exc` (bez błędu skryptu), replikacja bitu 2 `net_bits`,
	# czyszczenie `_shoving` przy wejściu w `sp != 0` / uśpienie oraz brak obrotu od beczki podczas `winding` lub od tyłu
	r3._beh._shoving = true
	var nb_shv: int = r3._beh.net_bits()
	r3._beh._shoving = false
	r3._beh.apply_net_bits(nb_shv)
	var net_shv_ok: bool = (nb_shv & 2) != 0 and r3._beh._shoving and r3._beh.server_facing()
	r3._sp = 1
	r3._beh.tick_prelude(dt)
	var sp_clears_shv: bool = not r3._beh._shoving and (r3._beh.net_bits() & 2) == 0
	r3._sp = 0
	r3._beh._shoving = true
	r3.active = false
	r3._beh.tick_prelude(dt)
	var sleep_clears_shv: bool = not r3._beh._shoving
	r3.active = true
	# Beczka dotykająca pleców w `winding` albo przy marszu w przeciwną stronę nie nadpisuje `_facing`
	var b_back: RigidBody2D = PROP_SCRIPT.new()
	b_back.kind = "barrel"
	level.add_child(b_back)
	b_back.global_position = Vector2(r3.global_position.x - 18.0, y)
	await get_tree().physics_frame
	r3.set_physics_process(false)
	r3._facing = 1.0
	r3.winding = true
	r3.velocity = Vector2(-50.0, 0.0)
	r3._beh.before_slide(dt)
	r3._slide()
	r3._beh.after_slide()
	var wind_safe: bool = r3._facing > 0.0 and not r3._beh._shoving
	r3.winding = false
	r3._facing = 1.0
	r3.velocity = Vector2(50.0, 0.0)
	r3._beh.before_slide(dt)
	r3.velocity = Vector2(-50.0, 0.0)
	r3._slide()
	r3._beh.after_slide()
	var rear_safe: bool = r3._facing > 0.0 and not r3._beh._shoving
	b_back.queue_free()
	var log := ScriptErrors.new()
	OS.add_logger(log)
	var ghost_p := RigidBody2D.new()
	level.add_child(ghost_p)
	r3._beh._shove_prop = ghost_p
	r3._beh._shove_exc = ghost_p
	r3._beh._shove_cd = dt * 0.5
	r3._beh._shove_t = 0.2
	ghost_p.free()
	r3._beh.tick_prelude(dt)
	r3._beh.after_slide()
	OS.remove_logger(log)
	check("Rzeźnik/E1 L1 bezpieczeństwo shove_props: brak błędu po zwolnieniu, bit 2 net_bits, czyszczenie w sp/śnie, brak obrotu w winding i od tyłu",
		log.n == 0 and net_shv_ok and sp_clears_shv and sleep_clears_shv and wind_safe and rear_safe,
		"błędów %d net=%s sp=%s sleep=%s wind=%s rear=%s" % [log.n, net_shv_ok, sp_clears_shv, sleep_clears_shv, wind_safe, rear_safe])
	r3.queue_free()
	c1.queue_free()
	await get_tree().physics_frame

	# L2a + L2b: odstęp `stop_gap=16`, `frontal` — brak ciosu za plecy, trafienie z przodu działa
	var r4 := _spawn("rzeznik", Vector2(x0 + 620.0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	r4.omniscient = true
	r4.active = true
	r4._beh.charge_cd = 99.0
	player.global_position = Vector2(x0 + 686.0, y)
	player.hp = 5
	player._invuln = 0.0
	var min_gap := INF
	t = 0.0
	while t < 2.5 and not r4.winding:
		await get_tree().physics_frame
		t += dt
		min_gap = minf(min_gap, absf(player.global_position.x - r4.global_position.x))
	var wound_ok: bool = r4.winding and r4._facing > 0.0
	var sf_wind: bool = r4._beh.server_facing()
	# Gracz przechodzi za plecy Rzeźnika w trakcie zapowiedzi (w promieniu `reach=22`, ale z tyłu)
	player.global_position = Vector2(r4.global_position.x - 14.0, y)
	var flipped_in_wind := false
	t = 0.0
	while t < 1.2 and r4.winding:
		await get_tree().physics_frame
		t += dt
		if r4._facing < 0.0:
			flipped_in_wind = true
	for _i in 4:
		await get_tree().physics_frame
	check("Rzeźnik/E1 L2 odstęp i frontal: zatrzymuje się ≥15 px od gracza, zapowiedź trzyma zwrot i nie rani za plecami",
		wound_ok and sf_wind and min_gap >= 14.5 and not flipped_in_wind and player.hp == 5,
		"wound=%s sf=%s min_gap=%.1f flipped=%s hp=%d" % [wound_ok, sf_wind, min_gap, flipped_in_wind, player.hp])
	# Po pudle za plecami (`|dx| <= stop_gap = 16 px`) nie stoi tyłem przez całe ~1,8 s cooldownu — po krótkim wygaszeniu wymachu obraca się ku graczowi
	var turned_t := -1.0
	t = 0.0
	while t < 0.8:
		await get_tree().physics_frame
		t += dt
		if r4._facing < 0.0 and r4._view_facing < 0.0 and r4._beh.server_facing():
			turned_t = t
			break
	check("Rzeźnik/E1 L2 zwrot po pudle w stop_gap: odwraca się przodem do gracza po wygaszeniu wymachu (nie stoi tyłem przez cooldown)",
		turned_t > 0.2 and turned_t < 0.8 and r4._cd > 0.5, "zwrot po %.2f s, cd=%.2f s, face=%.0f view=%.0f" % [turned_t, r4._cd, r4._facing, r4._view_facing])
	# Cios z przodu nadal trafia
	r4._cd = 0.0
	r4._facing = 1.0
	r4._view_facing = 1.0
	player.global_position = Vector2(r4.global_position.x + 18.0, y)
	player.hp = 5
	player._invuln = 0.0
	t = 0.0
	while t < 2.0 and player.hp == 5:
		await get_tree().physics_frame
		t += dt
	check("Rzeźnik/E1 L2 cios z przodu: przy dx=18 px (reach=22) cios trafia gracza", player.hp < 5, "hp=%d po %.2f s" % [player.hp, t])
	r4.queue_free()
	await get_tree().physics_frame

	# L2c: zderzenie szarży `sp=4` (w ścianę oraz w belkę `_low_at` z natychmiastowym odbiciem `-40 px/s` przed `_slide`) —
	# `holds_facing` i `server_facing` nie pozwalają `_update_facing` odwrócić Rzeźnika tyłem
	var wall_c := _block(Vector2(x0 + 910.0, y - 30.0), Vector2(16.0, 60.0))
	var r5 := _spawn("rzeznik", Vector2(x0 + 860.0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	r5.active = true
	r5._facing = 1.0
	r5._view_facing = 1.0
	r5._beh.sp_dir = 1.0
	r5._beh.sp_t = 1.0
	r5._beh.charge_hit = true
	r5._sp = 2
	var crashed_c := false
	var kept_face := true
	for _f in 30:
		await get_tree().physics_frame
		if r5._sp == 4:
			crashed_c = true
			kept_face = kept_face and r5._facing > 0.0 and r5._view_facing > 0.0 and r5._beh.holds_facing() and r5._beh.server_facing()
	# Bezpośrednia próba odbicia w tej samej klatce co `_crash()` (jak `_low_at()` przed `_slide()` i `_update_facing()`):
	r5.set_physics_process(false)
	r5._phys_x = r5.global_position.x
	r5._last_x = r5.global_position.x
	var x_before_rebound := r5.global_position.x
	r5._beh.sp_dir = 1.0
	r5._beh._crash()
	r5._slide()
	r5._update_facing()
	r5._update_sprite(dt)
	var rebound_dx := r5.global_position.x - x_before_rebound
	kept_face = kept_face and r5._facing > 0.0 and r5._view_facing > 0.0 and r5._beh.holds_facing() and r5._beh.server_facing()
	check("Rzeźnik/E1 L2 sp=4: po zderzeniu ze ścianą i odbiciu (vx<0) utrzymuje zwrot przodem do przeszkody",
		crashed_c and kept_face and r5._sp == 4 and rebound_dx < -0.5,
		"crashed=%s kept=%s sp=%d rebound_dx=%.2f face=%.0f view=%.0f" % [crashed_c, kept_face, r5._sp, rebound_dx, r5._facing, r5._view_facing])
	wall_c.queue_free()

	# P1: kesz węzła poziomu `_lvl_cache` zwraca te same wyniki co `level.headroom` / `level.wall_dist`
	var h_got: float = r5.headroom_at(0.0, 60.0)
	var h_exp: float = float(level.headroom(r5.global_position.x, r5.global_position.y, 60.0))
	var w_got: float = r5.wall_at(1.0, 2.0, 20.0, 40.0)
	var w_exp: float = float(level.wall_dist(r5.global_position.x, r5.global_position.y, 2.0, 20.0, 1.0, 40.0))
	check("Rzeźnik/E1 P1 kesz poziomu: `_lvl_cache` zapamiętuje poziom i daje identyczny wynik sond",
		r5._lvl_cache == level and is_equal_approx(h_got, h_exp) and is_equal_approx(w_got, w_exp),
		"h=%.1f/%.1f w=%.1f/%.1f" % [h_got, h_exp, w_got, w_exp])
	r5.queue_free()
	strip.queue_free()
	player.global_position = keep_pos
	player.hp = keep_hp
	player.dead = keep_dead
	player._invuln = 0.0
	player.set_physics_process(true)
	await get_tree().physics_frame

## Etap 2 Rzeźnika (raport Rzeznik-AAA 2026-12-21): pełna szarża (`accel`, `skid`, `knock`, `recover`, `hit_r=18`, `charge_butcher`),
## `poise` mimo `stun_resist` (zachwianie poza szarżą i z `take_bullet`, pancerz w `sp=2`, pojedynczy strzał dalej nie przerywa),
## alert `butcher_roar` (nie przerywany od razu przez `charge_cd=0` ani `take_bullet`), kierunek klienta w `fx_dir` oraz izolacja Wołka.
func _test_butcher_etap2() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var rd: Dictionary = Defs.DEFS["rzeznik"]
	var wd: Dictionary = Defs.DEFS["wolek"]
	var rc: Dictionary = rd["charge"]
	check("Rzeźnik/E2 dane i izolacja Wołka: własna szarża/poise/alert Rzeźnika, Wołek bez zmian",
		String(rc["clip"]) == "charge_butcher" and is_equal_approx(float(rc["accel"]), 0.28) and is_equal_approx(float(rc["skid"]), 0.55)
		and is_equal_approx(float(rc["knock"]), 260.0) and is_equal_approx(float(rc["recover"]), 0.45) and is_equal_approx(float(rc["hit_r"]), 18.0)
		and is_equal_approx(float(rd["alert"]), 0.75) and String(rd["alert_gesture"]) == "butcher_roar"
		and is_equal_approx(float((rd["poise"] as Dictionary)["max"]), 70.0)
		and String((wd["charge"] as Dictionary)["clip"]) == "charge_paw" and is_equal_approx(float((wd["poise"] as Dictionary)["max"]), 30.0)
		and String(wd["alert_gesture"]) == "roar")

	var y := -16900.0
	var strip := _floor(FAR_X + 30500.0, FAR_X + 31800.0, y)
	var x0 := FAR_X + 30700.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var keep_pos: Vector2 = player.global_position
	var keep_hp: int = player.hp
	var keep_dead: bool = player.dead
	player.set_physics_process(false)
	player.dead = false
	player.hp = 6
	player._invuln = 0.0

	# 1. Alert `butcher_roar`: nie ucina go `charge_cd = 0` ani wybuch beczki (`take_bullet` zachowuje `_alert` przy `poise`)
	var r := _spawn("rzeznik", Vector2(x0, y))
	r.set_physics_process(false)
	var dummy := Node2D.new()
	level.add_child(dummy)
	await get_tree().physics_frame
	await get_tree().physics_frame
	r.active = true
	r._beh.charge_cd = 0.0
	r._begin_alert()
	dummy.global_position = Vector2(x0 + 180.0, y)
	var started_in_alert: bool = r._beh.tick_phase(dt, dummy)
	var alert_before: float = r._alert
	r.take_bullet(r.global_position + Vector2(20.0, 0.0), 10.0)
	var alert_act := String(r.view_info().get("attack_action", ""))
	check("Rzeźnik/E2 alert butcher_roar: nie ucina go natychmiastowa szarża i `take_bullet` nie zeruje `_alert`",
		not started_in_alert and r._sp == 0 and alert_before > 0.5 and r._alert > 0.5 and alert_act == "butcher_roar",
		"started=%s sp=%d alert=%.2f->%.2f act=%s" % [started_in_alert, r._sp, alert_before, r._alert, alert_act])
	r._alert = 0.0

	# 2. Szarża: rozpęd `accel`, trafienie na promieniu `hit_r=18` (>16), odrzut `knock=260` i przejście w poślizg `sp=5` z `holds_facing`/`server_facing`
	_ground(r)
	r._beh.charge_cd = 0.0
	r._beh.tick_phase(dt, dummy)
	r._beh.sp_t = 0.0
	r._beh.tick_phase(dt, dummy)
	r._beh.tick_phase(dt, dummy)
	var sp2_face_ok: bool = r._sp == 2 and r._beh.holds_facing() and r._beh.server_facing()
	var vx_start: float = absf(r.velocity.x)
	var v_full: float = 60.0 * Difficulty.m("enemy_speed") * 3.2
	for _i in 20:
		r._beh.tick_phase(dt, dummy)
	var vx_full: float = absf(r.velocity.x)
	player.global_position = Vector2(r.global_position.x + 17.0, y)
	player.hp = 6
	player._invuln = 0.0
	player._kick = 0.0
	r._beh.after_phase_move()
	var hit_skid_ok: bool = player.hp < 6 and player._kick > 150.0 and r._sp == 5 and r._beh.holds_facing() and r._beh.server_facing()
	var v_skid0: float = absf(r._beh.skid_v0)
	r._beh.tick_phase(0.25, dummy)
	var v_skid_mid: float = absf(r.velocity.x)
	check("Rzeźnik/E2 szarża: rozpęd %.0f→%.0f, trafienie z 17 px (hit_r=18) daje odrzut %.0f i poślizg sp=5 (%.0f→%.0f)" % [vx_start, vx_full, player._kick, v_skid0, v_skid_mid],
		sp2_face_ok and vx_start < v_full * 0.55 and absf(vx_full - v_full) < 1.0 and hit_skid_ok and v_skid_mid < v_skid0 * 0.75)

	# 3. Otrząśnięcie `recover` (`shake`) na końcu ogłuszenia `sp=4`
	r._beh.sp_dir = 1.0
	r._beh._crash()
	r._beh.sp_t = 0.44
	var seq_before := int(r.view_info().get("attack_seq", 0))
	r._beh.tick_phase(dt, dummy)
	var vi_rec: Dictionary = r.view_info()
	check("Rzeźnik/E2 recover: ostatnie 0,45 s ogłuszenia `sp=4` gra gest `shake` i trzyma zwrot",
		r._beh.recover_cued and String(vi_rec.get("attack_action", "")) == "shake" and int(vi_rec.get("attack_seq", 0)) > seq_before and r._beh.holds_facing() and r._beh.server_facing(),
		"cued=%s act=%s seq=%d>%d" % [r._beh.recover_cued, String(vi_rec.get("attack_action", "")), int(vi_rec.get("attack_seq", 0)), seq_before])

	# 4. Równowaga `poise` mimo `stun_resist`:
	# 4a. Pojedyncze trafienie ze stunem dalej nie chwieje i nie przerywa zapowiedzi
	r._sp = 0
	r._poise = 0.0
	r._poise_lock = 0.0
	r._windup = 0.5
	r._windup_target = dummy
	r.winding = true
	r.take_hit({"amount": 15.0, "dir": Vector2.RIGHT, "pos": r.global_position, "shooter": int(player.player_id), "type": "bullet", "stun": 1.0, "knock": 200.0})
	var single_ok: bool = r._sp == 0 and r._windup == 0.5 and r._stagger == 0.0 and r._poise >= 10.9
	# 4b. Beczka (`take_bullet`, 45) + seria (30) przekraczają 70 → `poise_break` (sp=4, daze=0,9 s, przerywa zapowiedź, odporność daze+immune=5,9 s)
	r.take_bullet(r.global_position + Vector2(20.0, 0.0), 45.0)
	r.take_hit({"amount": 30.0, "dir": Vector2.RIGHT, "pos": r.global_position, "shooter": int(player.player_id), "type": "bullet"})
	var poise_daze_ok: bool = r._sp == 4 and is_equal_approx(r._beh.sp_duration, 0.9) and not r.winding and r._windup == 0.0 and r._poise_lock >= 5.8
	# 4c. W biegu szarży `sp=2` pełna równowaga NIE przerywa szarży (pęd jest pancerzem)
	r._sp = 2
	r._poise = 0.0
	r._poise_lock = 0.0
	r.hp = 400.0
	r.take_hit({"amount": 120.0, "dir": Vector2.LEFT, "pos": r.global_position, "shooter": int(player.player_id), "type": "bullet"})
	var armor_charge_ok: bool = r._sp == 2
	# 4d. W ogłuszeniu po zderzeniu `sp=4` (`crash_stun=1,6 s`) `poise_break` odmawia: nie skraca ogłuszenia do 0,9 s i nie zużywa `_poise_lock`
	r._beh.sp_dir = 1.0
	r._beh._crash()
	r._poise = 70.0
	r._poise_lock = 0.0
	r.take_hit({"amount": 20.0, "dir": Vector2.LEFT, "pos": r.global_position, "shooter": int(player.player_id), "type": "bullet"})
	var crash_keep_ok: bool = r._sp == 4 and r._beh.sp_t >= 1.5 and r._poise_lock == 0.0
	# 4e. Przełamanie równowagi podczas `Ai.ALERT` (`butcher_roar`, np. EASY `1,1 s`) zeruje `_alert`, więc po `daze` nie wraca w alert
	r._sp = 0
	r._alert = 1.1
	r._poise = 60.0
	r._poise_lock = 0.0
	r.take_hit({"amount": 30.0, "dir": Vector2.LEFT, "pos": r.global_position, "shooter": int(player.player_id), "type": "bullet"})
	var alert_break_ok: bool = r._sp == 4 and r._alert == 0.0 and r._poise_lock >= 5.8
	check("Rzeźnik/E2 poise + stun_resist: pojedynczy strzał nie przerywa, seria/beczka ≥70 zachwiewa (sp=4, 0,9 s, immune 5 s), szarża sp=2 i crash sp=4 odporne, alert wyzerowany",
		single_ok and poise_daze_ok and armor_charge_ok and crash_keep_ok and alert_break_ok,
		"single=%s daze=%s charge_armor=%s crash_keep=%s alert_break=%s sp=%d sp_t=%.2f alert=%.2f lock=%.1f" % [single_ok, poise_daze_ok, armor_charge_ok, crash_keep_ok, alert_break_ok, r._sp, r._beh.sp_t, r._alert, r._poise_lock])

	# 5. Kierunek efektów `fx_dir` po stronie klienta: bierze replikowane `_net_face`, nie nieaktualne `_facing`
	r._facing = 1.0
	r._net_face = -1.0
	r._view_facing = -1.0
	var srv_d: float = r._beh.fx_dir(false)
	var cli_d: float = r._beh.fx_dir(true)
	r._net_face = 0.0
	r._view_facing = -1.0
	var cli_fb: float = r._beh.fx_dir(true)
	check("Rzeźnik/E2 fx_dir klient vs serwer: serwer bierze _facing (+1), klient _net_face (-1) i zapasowo _view_facing (-1)",
		srv_d == 1.0 and cli_d == -1.0 and cli_fb == -1.0, "srv=%.0f cli=%.0f fb=%.0f" % [srv_d, cli_d, cli_fb])

	dummy.queue_free()
	r.queue_free()
	strip.queue_free()
	player.global_position = keep_pos
	player.hp = keep_hp
	player.dead = keep_dead
	player._invuln = 0.0
	player.set_physics_process(true)
	await get_tree().physics_frame

## Etap 3 Rzeźnika (raport Rzeznik-AAA 2026-12-21): kontrakt ciosu `cleave` (`attack_seq` + `attack_action`) u hosta i klienta,
## efekty `EnemyFx.cleave` i `chop` wywołane wprost (bez widoku 3D) bez błędów skryptu, przekazanie zdarzenia `chop` z modelu przez widok oraz strefy trafień `hit_zone`/`hit_at` (`HIT_HEAD`, `HIT_HEAVY`) przy zachowaniu `stun_resist`
## i pełnej izolacji Wołka.
func _test_butcher_etap3() -> void:
	var EnemyFx := load("res://scripts/enemy_fx.gd")
	var Enemy3D := load("res://scripts/enemy3d.gd")
	var hz: Dictionary = (Enemy3D.SPEC["rzeznik"] as Dictionary).get("hit_zones", {})
	var whz: Dictionary = (Enemy3D.SPEC["wolek"] as Dictionary).get("hit_zones", {})
	check("Rzeźnik/E3 dane i izolacja: SPEC hit_zones Rzeźnika aktywne, Wołek bez zmian, EnemyFx.CLEAVE_REACH/SHAKE gotowe",
		hz.has("head") and hz.has("heavy") and whz.has("head") and is_equal_approx(float((whz["head"] as Array)[0]), 26.0)
		and float(EnemyFx.CLEAVE_REACH) >= 20.0 and float(EnemyFx.CLEAVE_SHAKE.x) > 0.0)

	var y := -16920.0
	var strip := _floor(FAR_X + 30500.0, FAR_X + 31400.0, y)
	var x0 := FAR_X + 30800.0
	var r := _spawn("rzeznik", Vector2(x0, y))
	r.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	r.active = true
	r._facing = 1.0
	r._view_facing = 1.0

	# 1. `visual_attack("")` wysyła `"cleave"` z rosnącym `attack_seq` i replikuje się przez `_visual_attack` u klienta
	var seq0: int = int(r.view_info().get("attack_seq", 0))
	r.visual_attack("")
	var vi_c: Dictionary = r.view_info()
	var host_cleave_ok: bool = int(vi_c.get("attack_seq", 0)) == seq0 + 1 and String(vi_c.get("attack_action", "")) == "cleave"
	r._visual_attack(seq0 + 2, "cleave")
	var cli_cleave_ok: bool = r.visual_attack_seq == seq0 + 2 and r.visual_attack_action == "cleave"
	# 2. `EnemyFx.cleave` i `chop` (w kadrze i poza nim, dla betonu/metalu/ziemi/wody) nie zgłaszają żadnego błędu skryptu
	var log_err := ScriptErrors.new()
	OS.add_logger(log_err)
	for surf in ["concrete", "metal", "dirt", "water"]:
		EnemyFx.cleave(level, r.global_position + Vector2(EnemyFx.CLEAVE_REACH, 0.0), 1.0, surf)
		EnemyFx.chop(level, r.global_position + Vector2(EnemyFx.CLEAVE_REACH, 0.0), 1.0, surf, true)
	EnemyFx.chop(level, r.global_position + Vector2(-EnemyFx.CLEAVE_REACH, 0.0), -1.0, "concrete", false)
	await get_tree().process_frame
	OS.remove_logger(log_err)
	check("Rzeźnik/E3 cleave kontrakt i EnemyFx: attack_seq→cleave (host+klient) oraz EnemyFx.cleave i chop bez błędów skryptu",
		host_cleave_ok and cli_cleave_ok and log_err.n == 0,
		"host=%s cli=%s errs=%d" % [host_cleave_ok, cli_cleave_ok, log_err.n])

	# 2b. Na krawędzi pomostu ostrze za nią tnie powietrze (`chop_lands`); w środku podłogi i na skrzyni (bez kafla pod wrogiem) uderza
	var edge := Vector2.INF
	for row in range(2, 60):
		for col in range(2, 200):
			var mid := Vector2((col + 0.5) * 16.0, row * 16.0)
			if edge == Vector2.INF and level.has_floor(mid) and level.has_floor(mid - Vector2(16.0, 0.0)) and [16.0, 32.0, 48.0].all(func(dx: float) -> bool: return not level.has_floor(mid + Vector2(dx, 0.0))) \
					and level.headroom(mid.x, mid.y, 48.0) >= 48.0:
				edge = mid
	var air := edge + Vector2(32.0, 0.0)              # wróg stoi tu na skrzyni: kafla pod nim nie ma
	var over := edge + Vector2(20.5, 0.0)             # oś 12,5 px za krawędzią (0,5 px przed końcem ciała): ciało jeszcze stoi na podłodze
	check("Rzeźnik/E3 cios na krawędzi: za nią bez uderzenia w grunt, na podłodze i na rekwizycie z uderzeniem",
		edge != Vector2.INF and not EnemyFx.chop_lands(level, edge, edge + Vector2(20.0, 0.0)) and EnemyFx.chop_lands(level, edge, edge - Vector2(14.0, 0.0))
		and not level.has_floor(air) and EnemyFx.chop_lands(level, air, air + Vector2(4.0, 0.0)) and EnemyFx.chop_lands(null, edge, edge)
		and not EnemyFx.chop_lands(level, over, over + Vector2(20.0, 0.0))
		and is_equal_approx(EnemyFx.CHOP_STAND, (EnemyDefs.DEFS["rzeznik"]["size"] as Vector2).x * 0.5),
		"krawędź=%s" % edge)
	# 2c. Zdarzenie modelu `chop` przechodzi przez widok (`view3d._enemy_fx`): miejsce od stóp i kierunek ciosu, choć ciało już się odwróciło
	var view: Node = (load("res://scripts/view3d.gd") as GDScript).new()
	var fake := ChopModel.new()
	EnemyFx.stat_chop = []
	view._enemy_fx(fake, r, true, false)
	var got: Array = EnemyFx.stat_chop
	check("Rzeźnik/E3 widok: zdarzenie `chop` → EnemyFx.chop w miejscu ostrza, w stronę ciosu",
		got.size() == 3 and (got[0] as Vector2).is_equal_approx(r.global_position + Vector2(20.0, 0.0)) and float(got[1]) == 1.0, str(got))
	# 2d. Świst idzie w stronę ciosu z modelu, choć ciało 2D już się odwróciło; model utworzony po ciosie nie odgrywa go od nowa (inni bez zmian)
	var body: AnimatedSprite2D = r.get_node("Body")
	var ways: Array = []
	for face in [1.0, -1.0]:
		fake._face = face
		body.flip_h = face > 0.0
		EnemyFx.stat_cleave = []
		view._cleave_fx(fake, r)
		ways.append(EnemyFx.stat_cleave.size() == 3 and float(EnemyFx.stat_cleave[1]) == face and (EnemyFx.stat_cleave[0] as Vector2).is_equal_approx(r.global_position + Vector2(face * EnemyFx.CLEAVE_REACH, 0.0)))
	var fresh := {"alive": true, "wind": false}
	var hit_now := {"attack_seq": 3, "attack_action": "cleave"}
	check("Rzeźnik/E3 widok: świst w stronę ciosu z modelu, a cios sprzed utworzenia modelu nie gra drugi raz",
		ways == [true, true] and not view.attack_began(hit_now, fresh, false) and view.attack_began(hit_now, {"wind": false, "attack_seq": 2}, false)
		and not view.attack_began(hit_now, {"wind": false, "attack_seq": 3}, false) and view.attack_began({"attack_seq": 3, "attack_action": "smash"}, fresh, false)
		and view.attack_began({}, {"wind": true}, false) and not view.attack_began({}, {"wind": true}, true), "strony=%s" % [ways])
	# 2e. Cios z dala (model bez pozy: nie zna zwrotu, a zegar klipu stoi) nie gra i nie czeka na podejście gracza; inne ciosy bez zmian
	var was := {"wind": false, "attack_seq": 2}
	check("Rzeźnik/E3 widok: cios `cleave` spoza zasięgu pozy (90 m) nie gra, inne wrogi bez zmian",
		not view.attack_began(hit_now, was, false, false) and view.attack_began(hit_now, was, false, true)
		and not view.attack_began(hit_now, {"wind": false, "attack_seq": 2, "near": false}, false, true)          # kamera weszła w zasięg w klatce trafienia
		and view.attack_began({"attack_seq": 3, "attack_action": "smash"}, {"wind": false, "attack_seq": 2, "near": false}, false, false))
	fake.free()
	view.free()

	# 3. Strefy trafień na serwerze i replikacja `_sync` klienta (przy zachowaniu `stun_resist` — brak `_stagger`)
	r.hp = 400.0
	r._poise = 0.0
	r._poise_lock = 99.0
	r._stagger = 0.0
	r.take_hit({"amount": 8.0, "dir": Vector2.RIGHT, "pos": Vector2(r.global_position.x - 10.0, r.head_y() - 2.0), "shooter": int(player.player_id), "type": "bullet"})
	var vi_hd: Dictionary = r.view_info()
	var head_ok: bool = (int(vi_hd.get("hit_zone", 0)) & Enemy.HIT_HEAD) != 0 and absf((vi_hd.get("hit_at", Vector2.ZERO) as Vector2).y - (r.head_y() - 2.0 - r.global_position.y)) < 6.0 and r._stagger == 0.0
	await get_tree().physics_frame
	r.take_hit({"amount": 8.0, "dir": Vector2.RIGHT, "pos": Vector2(r.global_position.x - 10.0, r.global_position.y - 16.0), "shooter": int(player.player_id), "type": "bullet"})
	var body_ok: bool = int(r.view_info().get("hit_zone", -1)) == 0
	await get_tree().physics_frame
	r.take_bullet(r.global_position + Vector2(20.0, 0.0), 12.0)
	var heavy_ok: bool = (int(r.view_info().get("hit_zone", 0)) & Enemy.HIT_HEAVY) != 0 and r._stagger == 0.0
	# Replikacja 17-argumentowego `_sync` zapisuje strefę i punkt dla widoku klienta
	r._sync(r.global_position, r.hp, true, true, false, 0, Enemy.Ai.CHASE, 1.0, 0.0, 0.0, true, 0, r.hit_seq + 1, -1, -1.0, Enemy.HIT_HEAD | Enemy.HIT_HEAVY, Vector2(-8.0, -34.0))
	var sync_ok: bool = r._view_hit_zone == (Enemy.HIT_HEAD | Enemy.HIT_HEAVY) and r._view_hit_at.is_equal_approx(Vector2(-8.0, -34.0))
	check("Rzeźnik/E3 strefy trafień + stun_resist + sieć: głowa (HIT_HEAD), tułów (0), wybuch (HIT_HEAVY), `_sync` klienta, stagger=0",
		head_ok and body_ok and heavy_ok and sync_ok,
		"head=%s body=%s heavy=%s sync=%s stag=%.2f" % [head_ok, body_ok, heavy_ok, sync_ok, r._stagger])

	r.queue_free()
	strip.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- F4d: Żerca (zamaskowany porywacz leżących graczy)

func _test_devourer() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var cfg: Dictionary = Defs.DEFS["zerca"]
	check("Żerca/dane: 300 HP, elita, zachowanie devourer, 20 s do „zjedzenia”, węch 520 px, niesie ×0,6",
		float(cfg["hp"]) == 300.0 and bool(cfg["elite"]) and cfg["behavior"] == "devourer" and is_equal_approx(float(cfg["devour"]["time"]), 20.0) and is_equal_approx(float(cfg["devour"]["sense"]), 520.0) and is_equal_approx(float(cfg["devour"]["carry_speed"]), 0.6) and Defs.elite_kinds().has("zerca"))
	var y := -17000.0
	var strip := _floor(FAR_X + 31000.0, FAR_X + 31900.0, y)
	var x0 := FAR_X + 31200.0
	var keep_pos: Vector2 = player.global_position
	var keep_dead: bool = player.dead
	var keep_hp: int = player.hp
	var keep_spawn: Vector2 = player._spawn_point
	player._spawn_point = Vector2(x0 - 600.0, y)

	# stan „zabrany” w graczu: wykrwawianie stoi, pozycja narzucona, nie da się go podnieść
	player.dead = true
	player.taken = false
	player.bleed_left = 6.0
	player.global_position = Vector2(x0 + 100.0, y)
	player.apply_take(true, Vector2(x0 + 140.0, y - 4.0), 20.0)
	player._down_physics(2.0)
	check("zabrany: pozycja narzucona przez Żercę, wykrwawianie wstrzymane (6 s → 6 s), czas do kary widoczny",
		player.taken and is_equal_approx(player.taken_t, 20.0) and is_equal_approx(player.bleed_left, 6.0) and player.global_position.distance_to(Vector2(x0 + 140.0, y - 4.0)) < 1.0, "bleed=%.1f pos=%s" % [player.bleed_left, str(player.global_position)])
	player.request_revive()
	check("zabrany: nie da się go podnieść, dopóki Żerca żyje", player.dead and player.taken)
	player.apply_take(false, player.global_position)
	check("zabrany: puszczony (Żerca zabity) znów leży z resztą swojego czasu (6 s), można go podnieść", not player.taken and player.dead and is_equal_approx(player.bleed_left, 6.0), "bleed=%.1f" % player.bleed_left)
	player.bleed_left = 1.0
	player.apply_take(true, Vector2(x0, y - 4.0), 20.0)
	player.apply_take(false, player.global_position)
	var saved_low: float = player.bleed_left
	player.bleed_left = 9.0
	player.apply_take(true, Vector2(x0, y - 4.0), 20.0)
	player.apply_take(false, player.global_position)
	check("zabrany: porwany z 1 s do wykrwawienia ma po uwolnieniu 6 s (tyle, żeby dobiec i podnieść), porwany z 9 s zachowuje 9 s",
		is_equal_approx(saved_low, 6.0) and is_equal_approx(player.bleed_left, 9.0), "%.1f / %.1f" % [saved_low, player.bleed_left])
	player.apply_take(true, Vector2(x0, y - 4.0), 20.0)
	player.apply_devour()
	check("kara po 20 s: gracz wraca na start misji (pozycja startu, żyje z 1 HP), nie jest już zabrany", not player.dead and not player.taken and player.hp == 1 and player.global_position.distance_to(player._spawn_point) < 1.0, "dead=%s hp=%d" % [player.dead, player.hp])
	player.apply_devour()
	check("kara: bez porwania `apply_devour` nic nie robi", not player.taken and not player.dead)

	# zamaskowany Żerca: niewidoczny, nietrafialny, nie reaguje na żywych
	var z := _spawn("zerca", Vector2(x0 + 110.0, y))
	await get_tree().process_frame
	await get_tree().physics_frame
	await get_tree().physics_frame
	z.set_physics_process(false)
	player.dead = false
	player.global_position = Vector2(x0 + 100.0, y)
	var hs = z.get_meta("hurt_shape") if z.has_meta("hurt_shape") else null
	check("Żerca/maska: na starcie zamaskowany — niewidoczny, strefa trafień wyłączona, boty go nie widzą, nie bije, view_info.hidden",
		z._sp == 2 and z._beh.is_hidden() and not z.visible and hs != null and bool(hs.disabled) and not z.is_threat() and not z._beh.may_attack() and bool(z.view_info()["hidden"]), "sp=%d vis=%s hurt_off=%s" % [z._sp, z.visible, str(hs.disabled) if hs != null else "?"])
	z.active = true
	var vx_before: float = z.velocity.x
	check("Żerca/maska: żywy gracz tuż obok nic nie zmienia — przejmuje tik, nie ma celu ani śladu, stoi", z._beh.tick_special(0.016) and z._target == null and not z._has_lead and z._sp == 2 and absf(z.velocity.x - vx_before) < 1.0)

	# wyczuwa leżącego, skrada się, porwanie = ujawnienie
	player.dead = true
	player.taken = false
	player.bleed_left = 8.0
	player.global_position = Vector2(x0 + 60.0, y)
	z._beh.scan_t = 0.0
	var handled: bool = z._beh.tick_special(0.016)
	check("Żerca/węch: leżący gracz w pobliżu (po trasie < 520 px, w świecie testu tłumienie ×3) → skrada się (ślad na ofiarę), nadal ukryty", handled and z._beh.prey == null and z._sp == 2 and z._has_lead and z._last_known.distance_to(player.global_position) < 2.0, "lead=%s sp=%d" % [str(z._last_known), z._sp])
	z.global_position = Vector2(x0 + 50.0, y)
	z._beh.scan_t = 0.0
	z._beh.tick_special(0.016)
	await get_tree().process_frame
	await get_tree().process_frame
	check("Żerca/porwanie: przy ofierze (< 14 px) porywa ją i **ujawnia się** — widoczny, trafialny, stan special, ofiara zabrana z czasem 20 s",
		z._beh.prey == player and player.taken and z._sp == 1 and not z._beh.is_hidden() and z.visible and not bool(hs.disabled) and player.taken_t > 19.0 and bool(z.view_info()["carrying"]) and not bool(z.view_info()["hidden"]) and z.is_threat(), "taken=%s sp=%d vis=%s" % [player.taken, z._sp, z.visible])
	check("Żerca/widok: ujawnione porwanie ma jawny kontakt snatch", z.visual_attack_seq > 0 and z.view_info()["attack_action"] == "snatch")
	var bleed_before: float = player.bleed_left
	z._beh.lair = Vector2(x0 + 400.0, y)
	z._beh.tick_phase(1.0, null)
	check("Żerca/niesie: ciągnie ofiarę ku domowi, wykrwawianie stoi, czas do kary maleje (20 → 19 s)", z._beh.prey == player and absf(player.bleed_left - bleed_before) < 0.01 and absf(player.taken_t - 19.0) < 0.2 and z.velocity.x > 0.0, "t=%.1f vx=%.0f" % [player.taken_t, z.velocity.x])
	# legowisko wybierane przy porwaniu: daleko od żywych (nie przy dawnym domu Żercy)
	var keep_pos2: Vector2 = player.global_position
	player.dead = false
	player.global_position = Vector2(x0 - 200.0, y)
	z.global_position = Vector2(x0, y)
	var lair_a: Vector2 = z._beh._pick_lair()
	player.global_position = Vector2(x0 + 200.0, y)
	var lair_b: Vector2 = z._beh._pick_lair()
	player.global_position = keep_pos2
	player.dead = true
	check("Żerca/legowisko: ciągnie ofiarę od żywego gracza (gracz po lewej → legowisko ≥ 300 px w prawo, po prawej → w lewo), nie zostaje przy domu", lair_a.x > x0 + 300.0 and lair_b.x < x0 - 300.0, "%.0f / %.0f (Żerca %.0f)" % [lair_a.x, lair_b.x, x0])
	z._beh.tick_phase(30.0, null)
	await get_tree().process_frame
	await get_tree().process_frame
	check("Żerca/kara: po 20 s ofiara wraca na start (żyje, nie zabrana), a Żerca po posiłku znów się chowa", z._beh.prey == null and not player.taken and not player.dead and player.hp == 1 and z._sp == 2 and not z.visible, "dead=%s sp=%d vis=%s" % [player.dead, z._sp, z.visible])
	# ratunek: zabity Żerca puszcza ofiarę
	player.dead = true
	player.bleed_left = 1.0
	player.global_position = Vector2(x0 + 50.0, y)
	z.global_position = Vector2(x0 + 50.0, y)
	z._beh.cand = null
	z._beh.scan_t = 0.0
	z._beh.tick_special(0.016)
	var was_taken: bool = player.taken
	z._beh.on_death()
	check("Żerca/ratunek: zabity w trakcie porwania puszcza ofiarę (leży, miał 1 s do wykrwawienia, ma 6 s)", was_taken and not player.taken and player.dead and is_equal_approx(player.bleed_left, 6.0) and z._beh.prey == null, "was=%s taken=%s bleed=%.1f" % [was_taken, player.taken, player.bleed_left])
	# prawdziwa fizyka: porwanie i faktyczne ciągnięcie ofiary (Żerca przesuwa się, ofiara razem z nim)
	var z2 := _spawn("zerca", Vector2(x0 - 300.0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.dead = true
	player.taken = false
	player.bleed_left = 20.0
	player.global_position = Vector2(x0 - 290.0, y)
	var start_x: float = z2.global_position.x
	await get_tree().create_timer(1.6).timeout
	check("Żerca/ciągnie: po porwaniu faktycznie się przemieszcza i zabiera ofiarę ze sobą (Δx > 40 px w 1,6 s), a nie stoi nad nią",
		z2._beh.prey == player and player.taken and z2.global_position.x - start_x > 40.0 and absf(player.global_position.x - z2.global_position.x) < 30.0, "Δx=%.0f ofiara-Żerca=%.0f sp=%d" % [z2.global_position.x - start_x, player.global_position.x - z2.global_position.x, z2._sp])
	z2._beh.on_death()
	z2.queue_free()
	player.taken = false
	# odporność na zatrzymywanie: strzały nie blokują ruchu Żercy (brak chwiania, odrzut ×0,05)
	var zr := _spawn("zerca", Vector2(x0 + 700.0, y))
	zr.set_physics_process(false)
	await get_tree().physics_frame
	zr.velocity = Vector2(57.0, 0.0)
	zr.take_hit({"amount": 8.0, "dir": Vector2.LEFT, "pos": zr.global_position, "shooter": int(player.player_id), "type": "bullet", "stun": 0.5, "knock": 200.0})
	zr.take_bullet(zr.global_position + Vector2(40.0, 0.0), 8.0)
	check("Żerca/odporność: strzały go nie zatrzymują — brak chwiania (stagger 0), odrzut ≤ 5% (dwa trafienia: prędkość 57 → > 40 px/s)", zr._stagger == 0.0 and zr.velocity.x > 40.0, "stagger=%.2f vx=%.1f" % [zr._stagger, zr.velocity.x])
	zr.queue_free()
	# trafiony w ukryciu (wybuch) — ujawnia się
	z._beh._hide()
	z._beh.on_hit(false)
	check("Żerca/maska: trafiony w ukryciu (np. wybuch) ujawnia się", z._sp == 0 and not z._beh.is_hidden())
	# żywy człowiek na nogach nie jest ofiarą
	player.dead = false
	z._beh.cand = null
	z._beh.scan_t = 0.0
	check("Żerca/węch: gracz na nogach nie jest ofiarą (ujawniony Żerca nie przejmuje ruchu)", not z._beh.tick_phase(0.016, null))

	# Dyrektor: dopiero po pierwszym upadku
	var entry: Array = []
	for g in Director.GROUPS:
		if g[1] == ["zerca"]:
			entry = g
	check("Żerca/Dyrektor: zestaw z Żercą dopiero po pierwszym upadku (downs ≥ 1) i po 6 min; marker V w mapach",
		not entry.is_empty() and Director.entry_weight(entry, {"time": 900.0, "downs": 0}) == 0.0 and Director.entry_weight(entry, {"time": 900.0, "downs": 1}) > 0.0 and Director.entry_weight(entry, {"time": 100.0, "downs": 3}) == 0.0 and level.THREAT_CHARS.get("V") == "zerca")

	var solo_ok := true
	var n_tab := 0
	for table in [Director.GROUPS] + Director.GROUPS_BY_MAP.values():
		for g in table:
			if "zerca" in g[1]:
				n_tab += 1
				solo_ok = solo_ok and Director.entry_weight(g, {"time": 900.0, "downs": 1, "team": 1}) == 0.0 and Director.entry_weight(g, {"time": 900.0, "downs": 1, "team": 2}) > 0.0
	check("Żerca/Dyrektor: w żadnej tabeli nie przychodzi do gracza bez drużyny (nikt by go nie odbił), do dwojga tak", solo_ok and n_tab == 3, "tabel z Żercą: %d" % n_tab)

	player.dead = keep_dead
	player.taken = false
	player.taken_t = 0.0
	player.hp = keep_hp
	player._spawn_point = keep_spawn
	player.global_position = keep_pos
	for n in [z, strip]:
		n.queue_free()
	await get_tree().physics_frame

func _finish() -> void:
	print("[ENEMY-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

# ---------------------------------------------------------------- hałas

## Zgłoszenie klienta (RPC `_report`) jest walidowane: ujemne, NaN i gigantyczne wartości nie mogą zmienić Uwagi.
func _test_noise_validation() -> void:
	check("hałas od klienta: ujemna wartość odrzucona", NoiseMgr.sane_amount(-100.0) == 0.0)
	check("hałas od klienta: NaN odrzucony", NoiseMgr.sane_amount(NAN) == 0.0)
	check("hałas od klienta: nieskończoność odrzucona", NoiseMgr.sane_amount(INF) == 0.0)
	check("hałas od klienta: gigantyczna wartość przycięta", NoiseMgr.sane_amount(1.0e9) == NoiseMgr.MAX_REPORT)
	check("hałas od klienta: zwykły strzał bez zmian", is_equal_approx(NoiseMgr.sane_amount(2.5), 2.5))
	var p := NoiseMgr.sane_pos(Vector2(1.0e9, -1.0e9))
	check("hałas od klienta: pozycja przycięta do mapy", absf(p.x) < 1.0e6 and absf(p.y) < 1.0e6, str(p))
	check("hałas od klienta: pozycja NaN zastąpiona", NoiseMgr.sane_pos(Vector2(NAN, 0.0)).is_finite())

## W jednej klatce fizyki zostaje najgłośniejsze zdarzenie — cichy krok po strzale nie przesłania strzału.
func _test_noise_same_frame() -> void:
	NoiseMgr.safe_zone = false
	NoiseMgr.last_noise_amount = 0.0
	var shot := Vector2(111.0, 22.0)
	var step := Vector2(333.0, 44.0)
	var serial0: int = NoiseMgr.noise_serial
	NoiseMgr.add_noise(2.0, shot, "test")
	NoiseMgr.add_noise(0.25, step, "test")
	check("ten sam tik: strzał nie jest nadpisany krokiem", NoiseMgr.last_noise_pos == shot and is_equal_approx(NoiseMgr.last_noise_amount, 2.0),
		"pozycja %s, głośność %.2f" % [NoiseMgr.last_noise_pos, NoiseMgr.last_noise_amount])
	check("ten sam tik: serial rośnie tylko za zapisane zdarzenie", NoiseMgr.noise_serial == serial0 + 1)
	NoiseMgr.add_noise(5.0, step, "test")
	check("ten sam tik: głośniejsze zdarzenie nadpisuje", NoiseMgr.last_noise_pos == step and is_equal_approx(NoiseMgr.last_noise_amount, 5.0))
	NoiseMgr.level = 0.0
	NoiseMgr.stalker_awake = false

## Budżet A* słuchania hałasu: SOUND_BUDGET trasy na klatkę fizyki, nadmiar czeka.
func _test_sound_budget() -> void:
	var granted := 0
	for i in Enemy.SOUND_BUDGET + 4:
		if Enemy._sound_slot():
			granted += 1
	check("budżet słuchania: dokładnie SOUND_BUDGET w jednej klatce", granted == Enemy.SOUND_BUDGET, "%d z %d" % [granted, Enemy.SOUND_BUDGET])

# ---------------------------------------------------------------- walka

## Ataki specjalne (lądowanie skoczka, szarża Wołka, ćma) skalują się trudnością jak zwykły cios.
func _test_scaled_damage() -> void:
	var e := _spawn("trzosek", Vector2(FAR_X, -4000.0))
	var prev: int = Difficulty.level
	Difficulty.set_level(Difficulty.Level.NORMAL)
	var normal: int = e._scaled_damage(2)
	Difficulty.set_level(Difficulty.Level.EASY)
	var easy: int = e._scaled_damage(2)
	var easy_min: int = e._scaled_damage(1)
	Difficulty.set_level(prev)
	check("obrażenia specjalne: normalny poziom bez zmian", normal == 2, str(normal))
	check("obrażenia specjalne: łatwy poziom mniejszy", easy < normal, str(easy))
	check("obrażenia specjalne: minimum 1", easy_min >= 1)
	e.queue_free()

## `deliver_hit(force)` omija niewrażliwość po trafieniu (kara za nieudane QTE Pijawki), zwykłe trafienie jej nie omija.
func _test_forced_hit() -> void:
	player.hp = 5
	player._invuln = 0.5
	var seq0: int = player.hit_seq
	player.deliver_hit(1, player.global_position + Vector2(10, 0), "test")
	check("niewrażliwość: zwykłe trafienie jest ignorowane", player.hp == 5, "hp %d" % player.hp)
	check("reakcja 3D (A1): odrzucone trafienie nie zmienia hit_seq", player.hit_seq == seq0)
	player.deliver_hit(1, player.global_position + Vector2(10, 0), "test", true)
	check("niewrażliwość: wymuszone trafienie przechodzi", player.hp == 4, "hp %d" % player.hp)
	check("reakcja 3D (A1): przyjęte trafienie — hit_seq +1, cios z prawej", player.hit_seq == seq0 + 1 and player.hit_from == 1 and Char3D.HIT_KINDS[player.hit_kind] == "melee")
	# rodzaj ze źródła rozstrzyga serwer: wybuch z lewej
	player._invuln = 0.0
	player.deliver_hit(1, player.global_position + Vector2(-30, -4), "blast")
	check("reakcja 3D (A1): wybuch z lewej — rodzaj blast, strona −1", Char3D.HIT_KINDS[player.hit_kind] == "blast" and player.hit_from == -1 and player.hit_seq == seq0 + 2)
	# friendly fire: seria w czasie FF_COOLDOWN to najwyżej jedna reakcja
	player._ff_cd = 0.0
	var seq1: int = player.hit_seq
	for i in 6:
		player.deliver_ff(player.global_position + Vector2(-50, 0), 0)
	check("reakcja 3D (A1): seria friendly fire dodaje najwyżej 1 (rodzaj ff)", player.hit_seq - seq1 == 1 and Char3D.HIT_KINDS[player.hit_kind] == "ff", "+%d" % (player.hit_seq - seq1))
	player._ff_cd = 0.0
	player._kick = 0.0
	player._invuln = 0.0
	player.hp = 5
	await get_tree().physics_frame

## Zamiast widoku 3D: opisy wybuchów cząsteczek (`Vfx.burst_fx`).
class BurstSpy extends Node:
	var cfgs: Array[Dictionary] = []
	func spawn_burst(_pos: Vector2, cfg: Dictionary) -> void: cfgs.append(cfg)
	func mirror_debris(_b: Node, _size: Vector2, _color: Color) -> void: pass
	func mirror_gib(_b: Node, _kind: int, _size: float) -> void: pass
	func mirror_blood(_pos: Vector2, _radius: float, _acid := false) -> void: pass

## Krople krwi oświetla scena, a ich kolor (liniowy) jest ciemną czerwienią. Do 1.7.972 krew z trafień, kapanie rannego i brama hali Żyły
## były jasnoróżowe i świeciły w ciemności.
func _test_blood_look() -> void:
	var was_view: Node = Vfx.view3d
	var was_quality: int = Settings.quality_idx
	var was_reduce: bool = Settings.reduce_fx
	var was_hp: int = player.hp
	var spy := BurstSpy.new()
	main.add_child(spy)
	Vfx.view3d = spy
	Settings.quality_idx = 1                          # kapanie rannego jest od MEDIUM; plamy na podłodze (HIGH) tu niepotrzebne
	Settings.reduce_fx = false
	var at: Vector2 = player.global_position + Vector2(40.0, -10.0)
	var sources := {
		"trafiony wróg": func() -> void: Vfx.hit(level, at, Vector2.RIGHT, Arsenal.Mat.FLESH, false, true),
		"szczątki": func() -> void: Vfx.gibs(level, at, Color(0.5, 0.1, 0.1), 2),
		"trafiony gracz": func() -> void: player.deliver_hit(1, player.global_position + Vector2(10, 0), "test", true),
		"kapanie rannego": func() -> void:
			player.hp = 1
			player._drip_t = 0.0
			player._update_damage(0.01),
		"brama hali Żyły": func() -> void: level._vein_gate_rpc(level.map_id, level.vein_gate_closed, false),       # stan bramy bez zmian
	}
	for source: String in sources:
		spy.cfgs.clear()
		(sources[source] as Callable).call()
		var bad := spy.cfgs.filter(func(cfg: Dictionary) -> bool:
			var c: Color = cfg["color"]
			return not bool(cfg.get("shaded", false)) or c.r > 0.2 or c.r < maxf(c.g, c.b) * 8.0)
		check("krew (%s): ciemnoczerwone krople w świetle sceny, nie różowe i nie świecące" % source, spy.cfgs.size() >= 1 and bad.is_empty(),
			"wybuchów %d, złe %s" % [spy.cfgs.size(), str(bad.map(func(cfg: Dictionary) -> String: return "%s shaded=%s" % [cfg["color"], cfg.get("shaded", false)]))])
	Vfx.view3d = was_view
	Settings.quality_idx = was_quality
	Settings.reduce_fx = was_reduce
	player.hp = was_hp
	player._invuln = 0.0
	spy.queue_free()

# ---------------------------------------------------------------- fizyka (własna geometria)

## Podłoga: prostokąt z górną krawędzią na `y`, od `x0` do `x1`, warstwa 1 (to, co widzą promienie wrogów).
func _floor(x0: float, x1: float, y: float) -> StaticBody2D:
	return _block(Vector2((x0 + x1) * 0.5, y + 4.0), Vector2(x1 - x0, 8.0))

func _block(center: Vector2, size: Vector2) -> StaticBody2D:
	var b := StaticBody2D.new()
	b.collision_layer = 1
	b.collision_mask = 0
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = size
	cs.shape = r
	b.add_child(cs)
	b.global_position = center
	level.add_child(b)
	return b

func _spawn(kind: String, pos: Vector2) -> CharacterBody2D:
	var e := ENEMY_SCENE.instantiate() as CharacterBody2D
	e.kind = kind
	level.add_child(e)
	e.global_position = pos
	e._home = pos                                          # `_ready` zapamiętał pozycję sprzed przestawienia — dom to miejsce testu, nie początek układu
	e._remote_pos = pos
	e._phys_x = pos.x
	e._last_x = pos.x
	return e

## Wróg z wyłączoną fizyką, któremu test sam woła `tick_phase`, staje na podłodze (`is_on_floor`): szarżę zaczyna tylko z ziemi (1.7.1152).
func _ground(e: CharacterBody2D) -> void:
	e.velocity = Vector2(0.0, 30.0)
	e.move_and_slide()
	e.velocity = Vector2.ZERO

## Rzeźnik w szybie przy pompowni 1.2: stąd nie dojdzie pieszo do domu i może wyskoczyć; z podłogi pompowni dojdzie, więc półka dalej chroni gracza.
## Od 1.7.833 wyskakuje tak samo Wołek (szyb do drezyny — `_test_wolek_shaft`).
func _test_butcher_pit() -> void:
	var m2: Array = load("res://scripts/maps/z1_m2.gd").MAP
	var solid := func(c: int, r: int) -> bool:
		if r < 0 or r >= m2.size() or c < 0 or c >= (m2[0] as String).length():
			return true
		return "#CM~misO".contains((m2[r] as String)[c])
	var plat := func(c: int, r: int) -> bool:
		if r < 0 or r >= m2.size() or c < 0 or c >= (m2[0] as String).length():
			return false
		return "=-".contains((m2[r] as String)[c])
	var nav := Nav.new()
	nav.build((m2[0] as String).length(), m2.size(), solid, plat)
	var home := Vector2(3768.0, 416.0)                      # kol. 235, środek toru szarży (1.7.1150)
	var u := _spawn("rzeznik", Vector2(FAR_X + 31500.0, -15000.0))
	var w := _spawn("wolek", Vector2(FAR_X + 31800.0, -15000.0))
	u.set_physics_process(false)
	w.set_physics_process(false)
	await get_tree().physics_frame
	check("Rzeźnik/szyb: z kratownicy w szybie (kol. 208) nie dojdzie pieszo do domu", not u._beh.walk_ok(nav, Vector2(3336.0, 448.0), home))
	check("Rzeźnik/szyb: z wejścia do pompowni dojdzie pieszo do domu przez zachodni cokół, więc nie wyskakuje na półkę", u._beh.walk_ok(nav, Vector2(3480.0, 416.0), home))
	check("Rzeźnik/szyb: wyskok mają Rzeźnik i Wołek (od 1.7.833), Trzosek skacze sam", bool(EnemyDefs.DEFS["rzeznik"]["climbs_out"]) and bool(EnemyDefs.DEFS["wolek"].get("climbs_out", false)) and not EnemyDefs.DEFS["trzosek"].has("climbs_out"))
	check("Wołek/szyb: z wejścia do pompowni dojdzie pieszo na miejsce Rzeźnika, więc półka chroni gracza i przed nim", w._beh.walk_ok(nav, Vector2(3480.0, 416.0), home))
	for n in [u, w]:
		n.queue_free()
	await get_tree().physics_frame

## Próg o kafel w pościgu na wprost (enemy.gd `_low_step`, 1.7.1150): kto nie skacze, przeskakuje próg mapy, a nie pcha go bez końca. Skrzynia i beczka
## to nie próg, mur na dwa kafle i próg pod niskim stropem też nie. Na własnej geometrii, w obie strony, każdy rodzaj bez skoku, który chodzi po ziemi.
func _test_low_step() -> void:
	var y := -17000.0
	var x0 := FAR_X + 33000.0
	var keep: Vector2 = player.global_position
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	var strip := _floor(x0 - 200.0, x0 + 1400.0, y)
	var step := _block(Vector2(x0 + 104.0, y - 8.0), Vector2(48.0, 16.0))       # cokół jak w pompowni: 3 kafle na 1
	var wall := _block(Vector2(x0 + 408.0, y - 16.0), Vector2(16.0, 32.0))      # mur na dwa kafle
	var low := _block(Vector2(x0 + 608.0, y - 8.0), Vector2(16.0, 16.0))        # próg, nad którym brakuje miejsca na ciało
	var roof := _block(Vector2(x0 + 608.0, y - 40.0), Vector2(48.0, 16.0))
	var prop: RigidBody2D = PROP_SCRIPT.new()
	prop.kind = "barrel"
	level.add_child(prop)
	prop.global_position = Vector2(x0 + 800.0, y)
	prop.freeze = true
	for i in 3:
		await get_tree().physics_frame
	var kinds: Array = EnemyDefs.DEFS.keys().filter(func(k: String) -> bool: return not bool(EnemyDefs.DEFS[k]["leap"]) and k != "cma" and k != "lupacz")
	check("próg/dane: bez skoku chodzą po ziemi Wołek, Podsłuchacz, Kapłan i Rzeźnik (%s)" % ", ".join(kinds), ["wolek", "podsluchacz", "kaplan", "rzeznik"].all(func(k: String) -> bool: return kinds.has(k)))
	for k: String in kinds:
		var e := _spawn(k, Vector2(x0, y))
		e.set_physics_process(false)
		var half: float = (EnemyDefs.DEFS[k]["size"] as Vector2).x * 0.5
		var seen := []
		for spot: Array in [[x0 + 80.0 - half - 1.0, 1.0], [x0 + 128.0 + half + 1.0, -1.0], [x0 + 400.0 - half - 1.0, 1.0], [x0 + 600.0 - half - 1.0, 1.0],
				[prop.global_position.x - 7.0 - half - 1.0, 1.0], [x0, 1.0]]:
			e.global_position = Vector2(float(spot[0]), y)
			seen.append(bool(e._low_step(float(spot[1]))))
		check("próg/%s: przeskakuje kafel z obu stron; mur na dwa kafle, próg pod niskim stropem, beczka i pusta podłoga to nie próg" % k, seen == [true, true, false, false, false, false], str(seen))
		e.queue_free()
	# pościg na żywo: gracz na podłodze za cokołem, wróg go widzi — dawniej stał przed cokołem i go pchał. Podsłuchacz nie goni, a Kapłan staje
	# dalej od gracza, już na cokole, więc liczy się wejście na niego całym środkiem ciała.
	for k: String in kinds:
		if float(EnemyDefs.DEFS[k]["speed"]) <= 0.0:
			continue
		for dir: float in [1.0, -1.0]:
			var e := _spawn(k, Vector2(x0 + 104.0 - dir * 90.0, y))
			player.global_position = Vector2(x0 + 104.0 + dir * 100.0, y)
			await get_tree().physics_frame
			e.omniscient = true
			e.active = true
			if e._beh.get("charge_cd") != null:
				e._beh.charge_cd = 99.0
			var t := 0.0
			var top := y
			while t < 4.0 and (e.global_position.x - (x0 + 104.0)) * dir < 10.0:
				await get_tree().physics_frame
				t += get_physics_process_delta_time()
				player._invuln = 99.0
				top = minf(top, e.global_position.y)
			check("próg/%s: w pościgu na wprost wchodzi na cokół i idzie dalej w %s" % [k, "prawo" if dir > 0.0 else "lewo"],
				(e.global_position.x - (x0 + 104.0)) * dir >= (-15.0 if k == "kaplan" else 10.0) and top < y - 15.0,
				"%.1f s, %.0f px za środkiem cokołu, najwyżej %.0f px nad podłogą" % [t, (e.global_position.x - (x0 + 104.0)) * dir, y - top])
			e.queue_free()
			await get_tree().physics_frame
	# szarża gotowa, gracz daleko za cokołem: zamach zaczyna się dopiero z ziemi albo z wierzchu cokołu. Do 1.7.1151 zaczynał go w locie nad progiem
	# (promień rozbiegu szedł wtedy nad cokołem), opadał z powrotem przed cokół, wpadał w niego po kroku i ogłuszał się sam.
	for k: String in ["wolek", "rzeznik"]:
		for dir: float in [1.0, -1.0]:
			var e := _spawn(k, Vector2(x0 + 104.0 - dir * 60.0, y))
			player.global_position = Vector2(x0 + 104.0 + dir * 170.0, y)
			await get_tree().physics_frame
			e.omniscient = true
			e.active = true
			e._alert = 0.0
			e._beh.charge_cd = 0.0
			if e._beh.get("throw_cd") != null:
				e._beh.throw_cd = 99.0
				e._beh.boulder_cd = 99.0
			var t := 0.0
			var air := false
			var stunned := false
			var ran := false
			while t < 6.0 and not stunned and (e.global_position.x - (x0 + 104.0)) * dir < 60.0:
				var before: int = e._sp
				var grounded: bool = e.is_on_floor()
				await get_tree().physics_frame
				t += get_physics_process_delta_time()
				player._invuln = 99.0
				air = air or (before == 0 and e._sp == 1 and not grounded)
				ran = ran or e._sp == 2
				stunned = e._sp == 4
			check("próg/%s: szarża z cokołu w %s, nie w locie nad progiem ani w cokół" % [k, "prawo" if dir > 0.0 else "lewo"], ran and not air and not stunned,
				"szarżował %s, zamach w locie %s, ogłuszony %s, po %.1f s %.0f px za środkiem cokołu" % [ran, air, stunned, t, (e.global_position.x - (x0 + 104.0)) * dir])
			e.queue_free()
			await get_tree().physics_frame
	for n in [strip, step, wall, low, roof, prop]:
		n.queue_free()
	player._invuln = 0.0
	player.global_position = keep
	player.set_physics_process(true)
	await get_tree().physics_frame

## Arena Rzeźnika w pompowni 1.2 (ELITE_PLACEMENT_PLAN.md E2, 1.7.1150): nad torem szarży nie ma nic, pod czym musiałby się schylać — ani kafli, ani lamp,
## a zamach tasakiem mieści się nad nim cały; cokół zatrzymuje szarżę i ogłusza, zamiast go ranić; przez cokół przechodzi do gracza na drugą stronę.
func _test_butcher_arena() -> void:
	var M2 := load("res://scripts/maps/z1_m2.gd")
	var rows: Array = M2.MAP
	var need := 58.0                                        # tasak nad głową (cleave)
	var bad: Array = []
	for c in range(223, 240):
		var free := 0
		while free < 9 and not "#CM~misO=-".contains((rows[25 - free] as String)[c]):
			free += 1
		if free * 16.0 < need:
			bad.append([c, free])
	check("arena: nad torem szarży (kol. 223–239) wszędzie mieści się zamach tasakiem (%.0f px)" % need, bad.is_empty(), str(bad))
	var low_lamps: Array = []
	for r in range(17, 26):
		for c in range(223, 240):
			if (rows[r] as String)[c] == "I" and (26 - r) * 16.0 < need:
				low_lamps.append([c, r])
	check("arena: lampy nad torem wiszą wyżej niż zamach", low_lamps.is_empty(), str(low_lamps))
	check("arena: cokoły wysokie na kafel po obu stronach toru, na wschodnim generator", ["C", "C"] == [(rows[25] as String)[221], (rows[25] as String)[222]]
		and ["C", "C", "C"] == [(rows[25] as String)[240], (rows[25] as String)[241], (rows[25] as String)[242]] and (rows[24] as String)[241] == "G" and (rows[24] as String)[221] == "b")
	var sl := _m2_slice(222, 12)
	var geo: StaticBody2D = sl["geo"]
	var grates: StaticBody2D = sl["grates"]
	var spot: Callable = sl["spot"]
	var nav_before = level.nav
	var orig := player.global_position
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	# szarża w cokół: zderzenie i ogłuszenie przy jego licu
	for dir: float in [1.0, -1.0]:
		var br := _spawn("rzeznik", spot.call(232, 25))
		br.active = true
		br._sp = 2
		br._beh.sp_dir = dir
		br._beh.sp_t = 1.4
		br._beh.charge_hit = true
		var face: float = (spot.call(240, 25) as Vector2).x - 8.0 if dir > 0.0 else (spot.call(222, 25) as Vector2).x + 8.0
		var crashed := false
		for i in 120:
			await get_tree().physics_frame
			if br._sp == 4:
				crashed = true
				break
		check("arena: szarża w %s kończy się na cokole i ogłusza Rzeźnika" % ("prawo" if dir > 0.0 else "lewo"), crashed and absf(absf(face - br.global_position.x) - 10.0) < 8.0,
			"sp=%d, %.1f px od lica cokołu" % [br._sp, absf(face - br.global_position.x)])
		br.queue_free()
		await get_tree().physics_frame
	# cały tor na każdym poziomie trudności, spod przeciwnego cokołu i z jego szczytu: na łatwym Rzeźnik jest wolniejszy i do 1.7.1152 stawał przed cokołem
	var level0: int = Difficulty.level
	for lv: int in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		Difficulty.set_level(lv)
		var west: float = (spot.call(222, 25) as Vector2).x + 8.0       # lica cokołów od strony toru
		var east: float = (spot.call(240, 25) as Vector2).x - 8.0
		var runs: Array = []                                           # [Rzeźnik, lico, o które ma stanąć, skąd rusza]
		for from: Array in [[Vector2(west + 13.5, (spot.call(223, 25) as Vector2).y), 1.0, "spod zachodniego"], [spot.call(222, 24), 1.0, "z zachodniego"],
				[Vector2(east - 13.5, (spot.call(239, 25) as Vector2).y), -1.0, "spod wschodniego"], [spot.call(241, 24), -1.0, "ze wschodniego"]]:
			var br := _spawn("rzeznik", from[0])
			br.active = true
			br._sp = 1                                                 # koniec zapowiedzi: czas szarży liczy gra, nie test
			br._beh.sp_t = 0.05
			br._beh.sp_dir = from[1]
			br._beh.charge_hit = true
			runs.append([br, east if float(from[1]) > 0.0 else west, from[2]])
		var short: Array = []
		for i in 150:
			await get_tree().physics_frame
			if runs.all(func(r: Array) -> bool: return r[0]._sp in [0, 4, 5]):
				break
		for r: Array in runs:
			var off := absf(float(r[1]) - (r[0] as Node2D).global_position.x)
			if r[0]._sp != 4 or off > 18.0:
				short.append("%s: stan %d, %.0f px od lica" % [r[2], r[0]._sp, off])
			r[0].queue_free()
		check("arena: poziom %s — szarża przez cały tor, spod cokołu i z jego szczytu, kończy się na drugim cokole i ogłusza Rzeźnika" % ["łatwy", "normalny", "trudny"][lv], short.is_empty(), str(short))
		await get_tree().physics_frame
	Difficulty.set_level(level0)
	# pościg: przez wschodni cokół do gracza przy bramie (bije go już z cokołu, kafel wyżej) i z powrotem na tor
	for case: Array in [[[235, 25], [244, 25], "na wschodni cokół do gracza przy bramie"], [[244, 25], [232, 25], "od bramy przez cokół z powrotem na tor"]]:
		var to: Vector2 = spot.call(case[1][0], case[1][1])
		var res: Array = await _slice_chase("rzeznik", spot.call(case[0][0], case[0][1]), to, 5.0)
		var gap := (res[2] as Vector2) - to
		var at: Vector2i = sl["tile"].call(res[2])
		check("arena: Rzeźnik idzie %s i ma go w zasięgu (w 5 s)" % case[2], absf(gap.x) < 34.0 and absf(gap.y) < 17.0,
			"%.1f s, %.0f px od gracza, stoi na (%d, %d) 1.2" % [res[1], gap.length(), at.x, at.y])
	level.nav = nav_before
	player._invuln = 0.0
	player.global_position = orig
	player.set_physics_process(true)
	geo.queue_free()
	grates.queue_free()
	await get_tree().physics_frame

## Rzeźnik na kratach szybu przy pompowni 1.2 (playtest 2026-11-18: stał na skraju kraty, a gracz był poziom niżej). Kawałek 1.2 (kol. 190–214,
## rz. 25–40: grunt przy szybie, zygzak krat `=`, długa krata piwnicy i dno) stoi w powietrzu nad mapą 1.3 z własną nawigacją podmienioną na czas
## testu. Przyczyny: zejście z krawędzi (FALL) szerokim ciałem — w pierwszych pikselach spadku celował w środek kolumny i kładka łapała go z powrotem;
## zeskok przez kratę (DROP) przy ścianie szybu — nie mógł stanąć bliżej niż 5 px od środka kafla; krata piwnicy za przerwą 2 kafli niżej — tylko skokiem.
func _test_butcher_grates() -> void:
	var sl := _m2_slice(190, 25)
	var nav = sl["nav"]
	var geo: StaticBody2D = sl["geo"]
	var grates: StaticBody2D = sl["grates"]
	var nav_before = level.nav
	level.nav = nav
	var spot: Callable = sl["spot"]
	var orig := player.global_position
	player.set_physics_process(false)
	await get_tree().physics_frame
	var u := _spawn("rzeznik", Vector2(FAR_X + 31500.0, -15000.0))
	u.set_physics_process(false)
	await get_tree().physics_frame
	var speed: float = float(EnemyDefs.DEFS["rzeznik"]["speed"]) * Difficulty.m("enemy_speed")
	check("Rzeźnik/kraty: z kraty w szybie na długą kratę piwnicy (przerwa 2 kafli, 2 kafle niżej) zejdzie z rozbiegu",
		u.walk_off_ok(nav, spot.call(207, 33), spot.call(204, 35), speed))
	check("Rzeźnik/kraty: tej samej przerwy nie przejdzie wąski wróg bez skoku (Podsłuchacz, 12 px) — spadłby w szczelinę",
		not _kind_walk_off("podsluchacz", nav, spot.call(207, 33), spot.call(204, 35)))
	check("Rzeźnik/kraty: zejście z rozbiegu nie zaczyna się w połowie kładki (obok jest dalsza podłoga)",
		not u.walk_off_ok(nav, spot.call(208, 33), spot.call(204, 35), speed))
	check("Rzeźnik/kraty: z kraty w szybie dojdzie pieszo na kratę piwnicy (walk_ok, bez wyskoku)", u._beh.walk_ok(nav, spot.call(207, 33), spot.call(198, 35)))
	u.queue_free()
	await get_tree().physics_frame
	# pościg na żywo: [rodzaj, start 1.2, gracz 1.2, opis]
	for case in [
		["rzeznik", [213, 25], [200, 39], "Rzeźnik/kraty: z gruntu przy szybie zygzakiem krat na dno piwnicy (zejścia z krawędzi i zeskoki przez kratę)"],
		["rzeznik", [208, 29], [200, 39], "Rzeźnik/kraty: z kraty przy ścianie szybu zeskakuje przez kratę na dno"],
		["rzeznik", [208, 33], [198, 35], "Rzeźnik/kraty: z kraty w szybie na długą kratę piwnicy poziom niżej"],
		["wolek", [213, 25], [200, 39], "Wołek/kraty: ta sama droga na dno piwnicy"],
		["trzosek", [213, 25], [200, 39], "Trzosek/kraty: ta sama droga na dno piwnicy (skacze)"],
	]:
		var to: Vector2 = spot.call(case[2][0], case[2][1])
		player.global_position = to
		var res: Array = await _slice_chase(String(case[0]), spot.call(case[1][0], case[1][1]), to, 12.0)
		var at: Vector2i = sl["tile"].call(res[2])
		check("%s (w 12 s)" % case[3], res[0], "%.1f s, %.0f px od gracza, stoi na (%d, %d) 1.2" % [res[1], (res[2] as Vector2).distance_to(to), at.x, at.y])
	level.nav = nav_before
	player._invuln = 0.0
	player.global_position = orig
	player.set_physics_process(true)
	geo.queue_free()
	grates.queue_free()
	await get_tree().physics_frame

## Wołek przy szybie do drezyny 1.2 (playtest 2026-12-10): śpi na słupku gruntu między szybem a bunkrem (kol. 278–279), obudzony szedł do gracza
## za szybem, spadał na pierwszą kratę 2 kafle pod gruntem i stał pod krawędzią — nie skacze, a głaz nie miał prostej linii nad rogiem gruntu.
## Od 1.7.833 z kraty wyskakuje (`climbs_out`, pieszo nie wróci na swoje miejsce), a głaz leci łukiem znad głowy, gdy prostą zasłania róg (`_throw_clear`).
func _test_wolek_shaft() -> void:
	var sl := _m2_slice(262, 20)
	var nav = sl["nav"]
	var geo: StaticBody2D = sl["geo"]
	var grates: StaticBody2D = sl["grates"]
	var nav_before = level.nav
	level.nav = nav
	var spot: Callable = sl["spot"]
	var orig := player.global_position
	player.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var home: Vector2 = spot.call(278, 25)
	var edge: Vector2 = spot.call(270, 25)                    # gracz na gruncie 2 kafle przed szybem (zrzut z gry: kol. 269,9)
	var grate: Vector2 = spot.call(272, 27) + Vector2(2.0, 0.0)   # pierwsza krata, Wołek oparty o zachodnią ścianę szybu (połowa ciała 10 px)
	var w := _spawn("wolek", grate)
	w._home = home
	w.set_physics_process(false)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("Wołek/szyb drezyny: z pierwszej kraty pieszo nie wróci na słupek przy bunkrze (uwięziony — może wyskoczyć)", not w._beh.walk_ok(nav, grate, home))
	var dummy := Node2D.new()
	level.add_child(dummy)
	dummy.global_position = edge
	var space := w.get_world_2d().direct_space_state
	var straight := space.intersect_ray(PhysicsRayQueryParameters2D.create(grate + Vector2(0.0, -26.0), edge + Vector2(0.0, -10.0), 1)).is_empty()
	w._beh.charge_cd = 99.0
	w._beh.throw_cd = 0.0
	w._beh.boulder_cd = 0.0
	w._beh.climb_check_t = 99.0                                  # sam rzut, bez planu wyskoku
	check("Wołek/szyb drezyny: z kraty do gracza na krawędzi prostą zasłania róg gruntu, a łuk głazu znad głowy go mija → zapowiedź rzutu",
		not straight and w._beh.tick_phase(0.016, dummy) and w._sp == 3 and w._beh.sp_boulder, "prosta wolna: %s, sp=%d" % [straight, w._sp])
	var hp_keep: int = player.hp
	player.global_position = edge
	player.hp = 3
	player.chip = 0.0
	player._invuln = 0.0
	w._beh.sp_t = 0.0
	w._beh.tick_phase(0.016, dummy)
	var flew := 0.0
	while flew < 1.0 and is_equal_approx(player.chip, 0.0) and player.hp == 3:
		await get_tree().physics_frame
		flew += get_physics_process_delta_time()
	check("Wołek/szyb drezyny: głaz z kraty trafia gracza na krawędzi (0,5 stłuczenia), nie rozbija się o róg gruntu", is_equal_approx(player.chip, 0.5), "chip %.1f, hp %d po %.2f s" % [player.chip, player.hp, flew])
	for b in get_tree().get_nodes_in_group("boulders"):
		b.queue_free()
	player.hp = hp_keep
	player.chip = 0.0
	player._invuln = 0.0
	for n in [w, dummy]:
		n.queue_free()
	await get_tree().physics_frame
	# pościg na żywo: obudzony na słupku idzie do gracza za szybem, spada na kratę i wyskakuje na grunt
	var res: Array = await _slice_chase("wolek", home, edge, 12.0)
	var at: Vector2i = sl["tile"].call(res[2])
	check("Wołek/szyb drezyny: ze słupka przez szyb do gracza na gruncie po drugiej stronie (wyskok z kraty, w 12 s)", res[0],
		"%.1f s, %.0f px od gracza, stoi na (%d, %d) 1.2" % [res[1], (res[2] as Vector2).distance_to(edge), at.x, at.y])
	res = await _slice_chase("wolek", grate, edge, 12.0, home)
	at = sl["tile"].call(res[2])
	check("Wołek/szyb drezyny: już na kracie pod krawędzią (dom na słupku) — wyskakuje na grunt do gracza (w 12 s)", res[0],
		"%.1f s, %.0f px od gracza, stoi na (%d, %d) 1.2" % [res[1], (res[2] as Vector2).distance_to(edge), at.x, at.y])
	level.nav = nav_before
	player._invuln = 0.0
	player.global_position = orig
	player.set_physics_process(true)
	geo.queue_free()
	grates.queue_free()
	await get_tree().physics_frame

## Wycinek 1.2 (kol. c0…c0+24, rz. r0…r0+15) w powietrzu nad mapą 1.3 od kolumny 60 (tam wiersze 0–15 to samo powietrze): kolizje gruntu `#CM~misO`
## i krat `=-` (jednostronne) oraz własna nawigacja — testujący podmienia nią `level.nav` na czas testu. `spot`: stopy na kafelku 1.2 (kolumna, wiersz)
## → pozycja; `tile`: pozycja → kafel 1.2 (do opisów).
var _slice_nav: AStar2D              ## nawigacja ostatniego wycinka

func _m2_slice(c0: int, r0: int) -> Dictionary:
	var m2: Array = load("res://scripts/maps/z1_m2.gd").MAP
	const W := 25
	const H := 16
	const OC := 60
	var cell := func(c: int, r: int) -> String:
		if c < OC or c >= OC + W or r < 0 or r >= H:
			return "."
		return (m2[r0 + r] as String)[c0 + c - OC]
	var solid := func(c: int, r: int) -> bool:
		return "#CM~misO".contains(cell.call(c, r))
	var plat := func(c: int, r: int) -> bool:
		return "=-".contains(cell.call(c, r))
	var nav := Nav.new()
	nav.build(OC + W + 2, H + 1, solid, plat)
	_slice_nav = nav
	var geo := StaticBody2D.new()
	geo.collision_layer = 1
	geo.collision_mask = 0
	var grates := StaticBody2D.new()
	grates.collision_layer = Layers.PLATFORM
	grates.collision_mask = 0
	for r in H:
		for c in range(OC, OC + W):
			if solid.call(c, r) or plat.call(c, r):
				var cs := CollisionShape2D.new()
				var rect := RectangleShape2D.new()
				var is_plat: bool = plat.call(c, r)
				rect.size = Vector2(16.0, 4.0 if is_plat else 16.0)
				cs.shape = rect
				cs.position = Vector2(c * 16.0 + 8.0, r * 16.0 + (2.0 if is_plat else 8.0))
				cs.one_way_collision = is_plat
				(grates if is_plat else geo).add_child(cs)
	level.add_child(geo)
	level.add_child(grates)
	var spot := func(c: int, r: int) -> Vector2:
		return Vector2((c - c0 + OC) * 16.0 + 8.0, (r - r0 + 1) * 16.0)
	var tile := func(p: Vector2) -> Vector2i:
		return Vector2i(int(p.x / 16.0) - OC + c0, int((p.y - 1.0) / 16.0) + r0)
	return {"nav": nav, "geo": geo, "grates": grates, "spot": spot, "tile": tile}

## Pościg na żywo w wycinku `_m2_slice`: wróg `kind` budzi się w `from`, gracz (bez fizyki, nietykalny) stoi w `to`; co sekundę świeży ślad,
## gdy wróg go nie widzi (gracz „strzela”). `home` — miejsce snu wroga, jeśli inne niż start. Zwraca [doszedł — na poziomie gracza, w zasięgu ataku;
## czas s; pozycja wroga].
## Wrogowie z mapy na ten czas stoją: obudzeni rozbijali barykadę, a wtedy poziom wracał do nawigacji całej mapy i jej hałas odciągał badanego.
func _slice_chase(kind: String, from: Vector2, to: Vector2, limit: float, home := Vector2.INF) -> Array:
	var others := get_tree().get_nodes_in_group("enemies").filter(func(n: Node) -> bool: return n.get("kind") != null and n.has_method("take_hit") and n.is_physics_processing())
	for n in others:
		n.set_physics_process(false)
	level.nav = _slice_nav
	player.global_position = to
	var e := _spawn(kind, from)
	if home.is_finite():
		e._home = home
	await get_tree().physics_frame
	e.wake()
	var t := 0.0
	var reached := func() -> bool:
		return absf(e.global_position.y - to.y) < 4.0 and absf(e.global_position.x - to.x) < 32.0
	while t < limit and not reached.call():
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		player._invuln = 99.0
		if e._target == null and fmod(t, 1.0) < get_physics_process_delta_time():
			e._lead_at(to)
	var out := [reached.call(), t, e.global_position]
	e.queue_free()
	await get_tree().physics_frame
	for n in others:
		if is_instance_valid(n):
			n.set_physics_process(true)
	return out

## `walk_off_ok` dla rodzaju bez żywego wroga w scenie (dane z `enemy_defs.gd`, prędkość pościgu).
func _kind_walk_off(kind: String, nav, a: Vector2, b: Vector2) -> bool:
	var e := _spawn(kind, Vector2(FAR_X + 31700.0, -15000.0))
	e.set_physics_process(false)
	var ok: bool = e.walk_off_ok(nav, a, b, float(EnemyDefs.DEFS[kind]["speed"]) * Difficulty.m("enemy_speed"))
	e.queue_free()
	return ok

## Znaczniki elit w kampanii (ELITE_PLACEMENT_PLAN.md E1–E2): miejsca, leczenie Kapłana, zapas amunicji na Rzeźnika, beczki, cicha droga przez obóz i jaskinię.
func _test_elite_placement() -> void:
	var m1: Array = load("res://scripts/maps/z1_m1.gd").MAP
	var m2: Array = load("res://scripts/maps/z1_m2.gd").MAP
	var marks := func(rows: Array, ch: String) -> Array:
		var out: Array = []
		for r in rows.size():
			for c in (rows[r] as String).length():
				if (rows[r] as String)[c] == ch:
					out.append([c, r])
		return out
	check("elity/mapy: Kapłan tylko w jaskini 1.1, Rzeźnik tylko w pompowni 1.2", marks.call(m1, "A") == [[170, 18]] and marks.call(m2, "U") == [[235, 25]] and marks.call(m1, "U").is_empty() and marks.call(m2, "A").is_empty())
	for id in ["z1_m3", "z1_b1"]:
		var rows: Array = load("res://scripts/maps/%s.gd" % id).MAP
		check("elity/mapy: %s bez znaczników elit" % id, marks.call(rows, "A").is_empty() and marks.call(rows, "U").is_empty() and marks.call(rows, "V").is_empty())
	var heal_r: float = float(EnemyDefs.DEFS["kaplan"]["priest"]["heal_r"])
	var healed := 0
	for t in marks.call(m1, "T"):
		if int(t[1]) == 18 and absf(float(int(t[0]) - 170)) * 16.0 <= heal_r:
			healed += 1
	check("elity/mapy: Kapłan sięga leczeniem Trzoska na półce (resztę wzywa)", healed >= 1, "w zasięgu: %d" % healed)
	var butcher_hp: float = float(EnemyDefs.DEFS["rzeznik"]["hp"]) * float(load("res://scripts/maps/z1_m2.gd").ENEMY_HP)
	var m83: Dictionary = {"dmg": 8.0, "ammo": 180.0}
	check("elity/mapy: Rzeźnika na 1.2 NORMAL da się zabić zapasem startowym M-83", butcher_hp / (float(m83["dmg"]) - float(EnemyDefs.DEFS["rzeznik"]["armor"])) <= float(m83["ammo"]), "HP %.0f" % butcher_hp)
	check("elity/mapy: w pompowni są beczki — przy Rzeźniku i przed zachodnim cokołem", (m2[25] as String)[233] == "o" and (m2[25] as String)[220] == "o")
	check("elity/mapy: wybór Rzeźnika nie zmienia liczby wrogów na parterze (bez Wołka w pompowni)", marks.call(m2, "W").filter(func(p: Array) -> bool: return int(p[1]) == 25 and int(p[0]) >= 217 and int(p[0]) <= 246).is_empty())
	# cicha droga przez obóz i jaskinię (MAPS_PLAN.md M1a): na kucaka wróg budzi się z połowy `wake_near`, a skok i spadek liczą się jak marsz wyprostowany
	var solid := func(c: int, r: int) -> bool:
		if r < 0 or r >= m1.size() or c < 0 or c >= (m1[0] as String).length():
			return true
		return "#CM~misO".contains((m1[r] as String)[c])
	var plat := func(c: int, r: int) -> bool:
		if r < 0 or r >= m1.size() or c < 0 or c >= (m1[0] as String).length():
			return false
		return "=-".contains((m1[r] as String)[c])
	var nav := Nav.new()
	nav.build((m1[0] as String).length(), m1.size(), solid, plat)
	var foes: Array = []
	for r in m1.size():
		for c in range(77, 197):
			var ch := (m1[r] as String)[c]
			if ch == "T" or ch == "A":
				foes.append([Vector2(c * 16 + 8, (r + 1) * 16), float(EnemyDefs.DEFS["trzosek" if ch == "T" else "kaplan"]["wake_near"])])
	var safe := func(p: Vector2, walking: bool) -> bool:
		for f in foes:
			if (f[0] as Vector2).distance_to(p) < float(f[1]) * (0.5 if walking else 1.0):
				return false
		return true
	var from: int = nav.nearest_id(Vector2(77 * 16 + 8, 23 * 16))
	var goal: int = nav.nearest_id(Vector2(196 * 16 + 8, 23 * 16))
	var seen := {from: true}
	var queue: Array = [from]
	while not queue.is_empty():
		var a: int = queue.pop_front()
		for b in nav.get_point_connections(a):
			if seen.has(b):
				continue
			var walking: bool = nav.edge_kind(a, b) == nav.Edge.WALK
			if safe.call(nav.get_point_position(a), walking) and safe.call(nav.get_point_position(b), walking):
				seen[b] = true
				queue.append(b)
	check("elity/mapy: przez obóz i jaskinię nadal prowadzi cicha droga z Kapłanem na miejscu", seen.has(goal))

## Dziennik elit i Dyrektora (ELITE_PLACEMENT_PLAN.md E0): spawn, przebudzenie, zabicie z rozbiciem obrażeń, stan przy końcu misji, blokady Dyrektora.
func _test_elite_log() -> void:
	const LOG_DIR := "user://test_elite_log"
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "elite"})
	Director.reset()
	Director.note_blocks(2.0, true, true, false, false)
	Director.note_blocks(3.0, false, false, false, false)
	var stats: Dictionary = Director.block_stats()
	check("dziennik elit: blokady Dyrektora liczone osobno, `open` tylko bez blokad", int(stats["relax"]) == 2 and int(stats["breath"]) == 2 and int(stats["stress"]) == 0 and int(stats["open"]) == 3)
	var pos := Vector2(FAR_X + 31000.0, 0.0)
	var k := _spawn("kaplan", pos)
	var u := _spawn("rzeznik", pos + Vector2(400.0, 0.0))
	await get_tree().process_frame
	k.wake()
	k._beh._scream()
	k._beh.spawn_wave(pos + Vector2(200.0, 0.0))
	k.take_hit({"amount": 10.0, "dir": Vector2.RIGHT, "shooter": 7, "w": Weapons.M83, "type": "bullet", "pos": k.global_position})
	k.take_bullet(k.global_position + Vector2(-10.0, 0.0), 20.0)
	k.take_hit({"amount": 9999.0, "dir": Vector2.RIGHT, "shooter": 7, "w": Weapons.M83, "type": "bullet", "pos": k.global_position})
	await get_tree().process_frame
	check("dziennik elit: zwykły wróg nie ma wiersza stanu elity", _spawn("trzosek", pos + Vector2(800.0, 0.0)).elite_row().is_empty())
	main.mission.log_end("quit")
	var rows: Array = []
	for line in FileAccess.get_file_as_string(SessionLog.path).split("\n"):
		if line != "":
			rows.append(JSON.parse_string(line))
	var elite: Array = rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "elite")
	var of := func(what: String, kind: String) -> Dictionary:
		for r in elite:
			if r["what"] == what and r["kind"] == kind:
				return r
		return {}
	check("dziennik elit: spawn Kapłana i Rzeźnika w trakcie próby", not of.call("spawn", "kaplan").is_empty() and not of.call("spawn", "rzeznik").is_empty(), str(elite.size()))
	check("dziennik elit: przebudzenie Kapłana z hałasem", of.call("wake", "kaplan").has("noise"))
	check("dziennik elit: krzyk z liczbą ogłuszonych i wezwanie z liczbą Trzosków", of.call("scream", "kaplan").has("stunned") and int(of.call("summon", "kaplan").get("n", 0)) == 2)
	var kill: Dictionary = of.call("kill", "kaplan")
	check("dziennik elit: zabicie — kto, czym, po ilu sekundach, rozbicie obrażeń", not kill.is_empty() and int(kill.get("by", 0)) == 7 and kill.get("weapon") == "m83" and kill.has("after") and (kill.get("dmg", {}) as Dictionary).has("m83") and (kill.get("dmg", {}) as Dictionary).has("blast"), str(kill))
	var end: Dictionary = rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "mission_end").back()
	var alive: Array = (end.get("elites", []) as Array).filter(func(r: Dictionary) -> bool: return r["kind"] == "rzeznik")
	check("dziennik elit: `mission_end` ma przeżyłą elitę z HP i blokady Dyrektora", not alive.is_empty() and int(alive[0]["hp"]) > 0 and (end.get("director", {}) as Dictionary).has("breath"), str(end.get("elites")))
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	SessionLog.dir = SessionLog.DIR
	for f in DirAccess.get_files_at(LOG_DIR):
		DirAccess.remove_absolute("%s/%s" % [LOG_DIR, f])
	DirAccess.remove_absolute(LOG_DIR)
	for e in [k, u]:
		if is_instance_valid(e):
			e.queue_free()
	await get_tree().process_frame

# ---------------------------------------------------------------- Mimik (MIMIC_PLAN.md M0–M2)

## Snop latarki demaskuje po LIGHT_REVEAL_S ciągłego światła (sprawdzenia co 0,2 s), krótka ciemność nie zeruje licznika, dłuższa tak; inni wrogowie
## budzą się od razu. Dziennik `mimic_reveal` z przyczyną, odległością, wołaniami i czasem światła. Etykieta przebrania w kolorze udawanego gracza,
## pusta po demaskacji. Wołanie tylko, gdy ktoś jest w zasięgu słuchu, ale nie przy nim.
func _test_mimic() -> void:
	var pos := Vector2(FAR_X + 33000.0, 0.0)
	var m := _spawn("mimik", pos)
	var t := _spawn("trzosek", pos + Vector2(300.0, 0.0))
	for e in [m, t]:
		e.set_physics_process(false)
	await get_tree().process_frame
	var b = m._beh
	var light := func(lit: bool) -> bool:          # jedno sprawdzenie światła 0,2 s po poprzednim
		b._lit_ms = Time.get_ticks_msec() - 200
		return b.light_wakes(lit)
	var woke_at := -1
	for i in 10:
		if light.call(true):
			woke_at = i + 1
			break
	check("Mimik: snop latarki demaskuje dopiero po ~1,5 s (8. sprawdzenie co 0,2 s)", woke_at == 8, "po %d sprawdzeniach" % woke_at)
	b.reset()
	for i in 5:
		light.call(true)
	light.call(false)
	light.call(false)
	var kept: float = b.lit_s
	var after_gap: bool = light.call(true) or light.call(true) or light.call(true)
	check("Mimik: 0,4 s ciemności nie zeruje licznika światła", kept >= 0.9 and after_gap, "licznik %.1f s" % kept)
	b.reset()
	for i in 6:
		light.call(true)
	for i in 3:
		light.call(false)
	check("Mimik: 0,6 s ciemności zeruje licznik światła", is_zero_approx(b.lit_s) and not light.call(true), "licznik %.1f s" % b.lit_s)
	check("Mimik: inni wrogowie budzą się od pierwszego snopu", t._beh.light_wakes(true) and not t._beh.light_wakes(false))
	check("Mimik: podejście budzi z bliska jak dotąd (mnożnik 1)", is_equal_approx(b.near_mult(), 1.0))
	# w zwarciu staje przed graczem, nie w nim, a cios dalej sięga (zgoda autora 2026-12-26)
	var was_at: Vector2 = player.global_position
	var steps: Array = []
	for dx in [-12.0, -9.0, 9.0, 12.0]:
		player.global_position = m.global_position + Vector2(dx, 0.0)
		m._chase(player, 95.0, 0.016)
		steps.append(signf(m.velocity.x))
	m.velocity = Vector2.ZERO
	var turn: Array = []
	for q in [[-8.0, false], [8.0, false], [-13.0, false], [-13.0, true]]:      # gracz za plecami w zwarciu; dalej zwrot bierze z ruchu, w zamachu zawsze z celu
		player.global_position = m.global_position + Vector2(q[0], 0.0)
		m.active = true
		m._target = player
		m.winding = q[1]
		m._windup_target = player if q[1] else null
		m._phys_x = m.global_position.x
		m._update_facing()
		turn.append(m._facing)
	# w zamachu patrzy na tego, kogo uderzy, także gdy kolega podszedł bliżej z drugiej strony (runda 2 krytyka, etap 7)
	var mate := SecondPlayer.new()
	level.add_child(mate)
	mate.global_position = m.global_position + Vector2(-7.0, 0.0)
	player.global_position = m.global_position + Vector2(11.0, 0.0)
	m._windup_target = player
	m._target = mate
	m._update_facing()
	turn.append(m._facing)
	m._windup_target = null
	m._target = null
	mate.queue_free()
	check("Mimik/walka: stojąc w zwarciu i w zamachu patrzy na gracza, także za plecami", turn == [-1.0, 1.0, 1.0, -1.0, 1.0], str(turn))
	var brake: Array = []
	var pv: Vector2 = player.velocity
	for q in [[11.0, 0.0], [-11.0, 0.0], [9.0, 0.0], [11.0, 90.0], [11.0, -90.0]]:      # stoi, stoi po lewej, już w zwarciu, ucieka, biegnie na niego
		player.global_position = m.global_position + Vector2(q[0], 0.0)
		player.velocity = Vector2(q[1], 0.0)
		m.velocity = Vector2(110.0 * signf(q[0]), 0.0)
		b.begin_attack(player)
		brake.append(roundi(m.velocity.x))
	check("Mimik/walka: pierwszy zamach z biegu nie wjeżdża w gracza, a uciekającego goni", brake == [40, -40, 0, 110, 40], str(brake))
	m.velocity = Vector2.ZERO
	player.velocity = pv
	m.reset_enemy()
	player.global_position = was_at
	check("Mimik/walka: podchodzi na 10 px i staje, w zasięgu ciosu", steps == [-1.0, 0.0, 0.0, 1.0] and b.stop_gap() < float(m._def["reach"]), str(steps))
	# etykieta i widok
	var label: String = b.disguise_label()
	var col: Color = b.disguise_color()
	var bot: Node = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			bot = p
	var col_ok: bool = col == Player.BOT_COLOR if bot != null and label == String(bot.label()) else Player.BODY_COLORS.has(col)
	check("Mimik: etykieta przebrania jak imię gracza, w kolorze udawanego", label != "" and col_ok and m.bar_state().get("label_col") == col, "%s %s" % [label, col])
	var vi: Dictionary = m.view_info()
	check("Mimik: widok dostaje przebranie i snop (`disguised`, `lit`)", vi.get("disguised") == true and vi.has("lit"), str(vi.get("disguised")))
	# wołanie
	m.global_position = player.global_position + Vector2(160.0, 0.0)
	b.lure_t = 0.0
	var calls0: int = b.calls
	b.tick_asleep(0.1)
	var called: int = b.calls - calls0
	m.global_position = player.global_position + Vector2(2000.0, 0.0)
	b.lure_t = 0.0
	b.tick_asleep(0.1)
	check("Mimik: woła z zasięgu słuchu, z daleka nie", called == 1 and b.calls == calls0 + 1 and b.lure_t > 0.0, "%d, %d" % [called, b.calls - calls0])
	m.global_position = pos
	# dziennik demaskacji
	const LOG_DIR := "user://test_mimic_log"
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "mimic"})
	b.lit_s = 1.6
	m.wake("light")
	var m2 := _spawn("mimik", pos + Vector2(600.0, 0.0))
	m2.set_physics_process(false)
	await get_tree().process_frame
	m2.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "shooter": 1, "w": Weapons.M83, "type": "bullet", "pos": m2.global_position})
	await get_tree().process_frame
	var rows: Array = []
	for line in FileAccess.get_file_as_string(SessionLog.path).split("\n"):
		if line != "":
			rows.append(JSON.parse_string(line))
	var rev: Array = rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "mimic_reveal")
	var of := func(cause: String) -> Dictionary:
		for r in rev:
			if r["cause"] == cause:
				return r
		return {}
	var r_light: Dictionary = of.call("light")
	check("dziennik Mimika: demaskacja latarką z czasem światła, wołaniami, odległością i przebraniem", not r_light.is_empty()
			and float(r_light.get("lit", 0.0)) >= 1.5 and int(r_light.get("calls", -1)) == 1 and int(r_light.get("dist", -1)) > 0
			and r_light.get("disguise") == "stand" and r_light.has("pos"), str(r_light))
	check("dziennik Mimika: demaskacja trafieniem (`cause` hit), jeden wpis na Mimika", not of.call("hit").is_empty() and rev.size() == 2, str(rev.size()))
	check("Mimik: po demaskacji bez etykiety i bez przebrania w widoku", m.bar_state().get("label") == "" and m.view_info().get("disguised") == false)
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	SessionLog.dir = SessionLog.DIR
	for f in DirAccess.get_files_at(LOG_DIR):
		DirAccess.remove_absolute("%s/%s" % [LOG_DIR, f])
	DirAccess.remove_absolute(LOG_DIR)
	for e in [m, m2, t]:
		e.queue_free()
	await get_tree().process_frame

## Chwyt z przebrania (MIMIC_PLAN.md M6): przemiana chwyta tego, kto stoi przy nim, trzyma GRAB_S i bije na początku i na końcu; kolejny cios
## jest zwykły. Uwolnienie: cios wręcz chwyconego (jego strzał nie), ogłuszenie, GRAB_FREE_DMG od innych (bot), śmierć Mimika. Dziennik `mimic_grab`.
func _test_mimic_grab() -> void:
	const LOG_DIR := "user://test_mimic_grab_log"
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "mimic_grab"})
	var saved_pos := player.global_position
	var saved_hp := int(player.hp)
	player.set_physics_process(false)
	player.hp = 5
	player._invuln = 0.0
	var m := _spawn("mimik", player.global_position + Vector2(12.0, 0.0))
	m.set_physics_process(false)
	await get_tree().process_frame
	var b = m._beh
	var dmg: int = m._scaled_damage(b.GRAB_DMG)
	m.wake("search")
	var ready_clip: String = b.attack_action()
	var ready_view: String = String(m.view_info().get("motion_action", ""))
	m._resolve_attack()
	check("Mimik/chwyt: przemiana chwyta stojącego przy nim (klip przemiany `morph`, `_sp` chwytu w widoku, obrażenia na początku)",
			player.grabbed and b.grab_victim == player and b.grabs == 1 and player.hp == 5 - dmg and ready_clip == "morph"
			and ready_view == "morph" and m.visual_attack_action == "morph" and int(m.view_info()["sp"]) == b.SP_HOLD,
			"grabbed %s hp %d klip %s/%s/%s sp %d" % [player.grabbed, player.hp, ready_clip, ready_view, m.visual_attack_action, int(m.view_info()["sp"])])
	# zwrot w chwycie (raport Mimik-AAA B1): obraz patrzy na ofiarę, choćby wcześniej szedł w drugą stronę; klient bierze go z `_sync`
	m._view_facing = 1.0
	await get_tree().process_frame
	await get_tree().process_frame
	check("Mimik/chwyt: przez cały chwyt patrzy na ofiarę (zwrot serwera w obrazie)", b.server_facing() and m._facing < 0.0 and m._view_facing < 0.0,
			"serwer %+.0f, obraz %+.0f" % [m._facing, m._view_facing])
	b.morph_t = 0.0                                  # przemiana minęła (tik serwera wyłączony) — obrażenia bez mnożnika M7
	var ticks := 0
	while b.grab_victim != null and ticks < 40:
		b.tick_phase(0.05, player)
		ticks += 1
	check("Mimik/chwyt: trzyma ok. 1,5 s, na końcu drugi cios i puszcza", not player.grabbed and player.hp == 5 - 2 * dmg and m._sp == 0
			and absf(ticks * 0.05 - b.GRAB_S) < 0.06 and m._cd >= b.GRAB_AFTER_CD - 0.001, "%d tików, hp %d" % [ticks, player.hp])
	m._cd = 0.0
	b.grab_ready = 1.0
	var hold_clip: String = b.attack_action()
	var bits_on: int = b.net_bits()
	b.grab_ready = 0.0
	var bits_off: int = b.net_bits()
	b.apply_net_bits(bits_on)
	var told: bool = b._view_grab
	b.apply_net_bits(bits_off)
	b._was = 0
	check("Mimik/chwyt: klient wie z migawki, czy następny cios będzie chwytem", bits_on & 1 == 1 and bits_off & 1 == 0 and told and not b._view_grab)
	check("Mimik/chwyt: chwyt po przemianie klipem `grab_hold`", hold_clip == "grab_hold", hold_clip)
	check("Mimik/chwyt: tylko pierwszy cios — kolejny zwykły (klip `jab`)", not b.strike(player) and b.attack_action() == ""
			and EnemyMotion.action("mimik") == "jab" and not player.grabbed)
	var grab := func() -> void:
		player.hp = 5
		player._invuln = 0.0
		m.hp = m._max_hp
		m.global_position = player.global_position + Vector2(12.0, 0.0)
		b.grab_ready = 1.0
		b.strike(player)
	var hit := func(amount: float, shooter: int, type: String, stun := 0.0) -> void:
		m.take_hit({"amount": amount, "dir": Vector2.RIGHT, "pos": m.global_position, "shooter": shooter, "type": type, "stun": stun, "w": Weapons.M83})
	var me := int(player.player_id)
	grab.call()
	var held: bool = player.grabbed
	hit.call(30.0, me, "bullet")
	var shot_holds: bool = player.grabbed
	hit.call(5.0, me, "melee")
	check("Mimik/chwyt: strzał chwyconego nie zrywa, jego cios wręcz tak", held and shot_holds and not player.grabbed and b.grab_victim == null)
	grab.call()
	hit.call(0.5, me + 77, "bullet", 0.5)
	check("Mimik/chwyt: ogłuszenie (strzelba, harpun) zrywa chwyt", not player.grabbed)
	var helper := me + 77
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			helper = int(p.player_id)
	grab.call()
	hit.call(12.0, helper, "bullet")
	var after_one: bool = player.grabbed
	hit.call(12.0, helper, "bullet")
	check("Mimik/chwyt: 20 obrażeń od kolegi albo bota zrywa chwyt, 12 jeszcze nie", after_one and not player.grabbed)
	grab.call()
	hit.call(999.0, helper, "bullet")
	check("Mimik/chwyt: śmierć Mimika puszcza chwyconego", not m.alive and not player.grabbed and b.grab_victim == null)
	await get_tree().process_frame
	check("Mimik/śmierć: widok zostawia go po przemianie (`since_reveal` ≥ 0; −1 to restart)", float(m.view_info().get("since_reveal", -1.0)) >= 0.0, str(m.view_info().get("since_reveal")))
	var rows: Array = []
	for line in FileAccess.get_file_as_string(SessionLog.path).split("\n"):
		if line != "":
			rows.append(JSON.parse_string(line))
	var hows: Array = rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "mimic_grab").map(func(r: Dictionary) -> String: return "%s:%s:%d" % [r["how"], r["freed"], int(r["dmg"])])
	check("dziennik `mimic_grab`: kto, czy uwolniony, czym, ile obrażeń", hows == ["time:false:%d" % (2 * dmg), "melee:true:%d" % dmg, "stun:true:%d" % dmg,
			"team:true:%d" % dmg, "death:false:%d" % dmg], str(hows))
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	SessionLog.dir = SessionLog.DIR
	for f in DirAccess.get_files_at(LOG_DIR):
		DirAccess.remove_absolute("%s/%s" % [LOG_DIR, f])
	DirAccess.remove_absolute(LOG_DIR)
	# chwyt z pełnego zasięgu (raport Mimik-AAA etap 1): ciało stoi w miejscu — dosunięte zabierało ratującemu zasięg maczety; sięgają ręce modelu
	var fy := -5200.0
	var floor_a := _floor(FAR_X + 36000.0, FAR_X + 36200.0, fy)
	var wall_a := _block(Vector2(FAR_X + 36040.0, fy - 30.0), Vector2(4.0, 60.0))
	var moved := 0.0
	var aims: Array = []
	for at: Array in [[100.0, 24.0], [100.0, -24.0], [100.0, 10.0], [196.0, 24.0]]:      # pole, pole, z bliska, krawędź
		var g := _spawn("mimik", Vector2(FAR_X + 36000.0 + float(at[0]), fy - 1.0))
		g.wake("search")
		g._windup = 0.0
		g._windup_target = null
		player.hp = 5
		player._invuln = 0.0
		player.grabbed = false
		g._beh._morph_hit = false
		g._beh.morph_t = 0.0
		for _i in 4:
			await get_tree().physics_frame
		g.velocity = Vector2.ZERO
		g.global_position.x = FAR_X + 36000.0 + float(at[0])      # zdążył podejść do gracza
		player.global_position = g.global_position + Vector2(float(at[1]), 0.0)
		g._beh._begin_grab(player)
		var x0: float = g.global_position.x
		for _i in 24:
			await get_tree().physics_frame
		moved = maxf(moved, absf(g.global_position.x - x0))
		aims.append(absf((g.view_info()["hold_to"] as Vector2).x - float(at[1])) < 1.0)
		g.queue_free()
		await get_tree().process_frame
	check("Mimik/chwyt: w chwycie ciało nie zmienia miejsca, obraz dostaje rzeczywiste miejsce ofiary",
			moved < 0.5 and not false in aims, "ruch %.2f px, %s" % [moved, aims])
	wall_a.queue_free()
	# wyjście ofiary z gry w trakcie chwytu: puszcza bez błędu skryptu
	var log := ScriptErrors.new()
	OS.add_logger(log)
	var lost := _spawn("mimik", Vector2(FAR_X + 36100.0, fy - 1.0))
	lost.set_physics_process(false)
	var stuck := 0
	for how in 3:
		var ghost := Node2D.new()
		main.add_child(ghost)
		lost._beh.grab_victim = ghost
		lost._sp = lost._beh.SP_HOLD
		ghost.free()
		match how:
			0: lost._beh.tick_phase(1.0 / 60.0, null)
			1: lost._beh.reset()
			2: lost._beh.on_death()
		lost.view_info()
		stuck += int(lost._sp == lost._beh.SP_HOLD)
	OS.remove_logger(log)
	check("Mimik/chwyt: ofiara wychodzi z gry w trakcie — puszcza, bez błędu skryptu", log.n == 0 and stuck == 0, "błędów %d, trzyma dalej %d" % [log.n, stuck])
	lost.queue_free()
	floor_a.queue_free()
	m.queue_free()
	player.global_position = saved_pos
	player.hp = saved_hp
	player.grabbed = false
	player._invuln = 0.0
	player.velocity = Vector2.ZERO
	player.set_physics_process(true)
	await get_tree().process_frame

## Przemiana (MIMIC_PLAN.md M7): demaskacja to MORPH_S zapowiedzi z klipem `morph`, w tym czasie obrażenia × MORPH_DMG; potem zryw LOPE_S
## z prędkością LOPE_SPEED i powrót do zwykłej. Widok dostaje czas od demaskacji; dołączający widzi Mimika już po przemianie.
## Echo krzyku (MIMIC_PLAN.md M8): krzyk gracza budzi innych wrogów, przebranego Mimika nie — ten po ok. 0,5 s odpowiada echem, raz na krzyk,
## niżej niż najniższy krzyk gracza; z daleka nic, obudzony słyszy krzyk jak każdy, demaskacja odwołuje czekające echo. Dziennik `mimic_echo`.
func _test_mimic_echo() -> void:
	const LOG_DIR := "user://test_mimic_echo_log"
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "mimic_echo"})
	var pos := Vector2(FAR_X + 35000.0, 0.0)
	var m := _spawn("mimik", pos)
	var t := _spawn("trzosek", pos + Vector2(-40.0, 0.0))     # w promieniu watahy (140 px): jego obudzenie nie budzi przebranego
	for e in [m, t]:
		e.set_physics_process(false)
	await get_tree().process_frame
	var b = m._beh
	var src := pos + Vector2(-90.0, 0.0)                        # poza mapą droga dźwięku × SOUND_MUFFLE: 270 px z 400
	t.hear_scream(src)
	m.hear_scream(src)
	var delay: float = b.echo_t
	check("Mimik/echo: krzyk budzi innych (%s), przebranego Mimika nie — także z watahą obok" % t.wake_cause, t.active and t.wake_cause == "scream" and not m.active)
	check("Mimik/echo: echo czeka ok. 0,5 s (%.2f s)" % delay, absf(delay - b.ECHO_DELAY) <= b.ECHO_JITTER + 0.001)
	m.hear_scream(src)
	check("Mimik/echo: drugi krzyk w czasie oczekiwania nie dokłada echa", is_equal_approx(b.echo_t, delay))
	b._tick_echo(delay * 0.6)
	var early: int = b.echoes
	b._tick_echo(delay * 0.6)
	var vi: Dictionary = m.view_info()
	var pitch := float(b.last_echo.get("pitch", 1.0))
	check("Mimik/echo: po czasie jedno echo, nie wcześniej (%d → %d)" % [early, b.echoes], early == 0 and b.echoes == 1 and b.echo_t < 0.0)
	check("Mimik/echo: niższe niż najniższy krzyk gracza (%.2f < 0,74), stojący bez tłumienia, widok dostaje `echo`" % pitch,
			pitch < 0.8 - 0.06 - 0.01 and pitch > 0.6 and b.last_echo.get("lying") == false and float(vi.get("echo", 0.0)) > 0.9)
	b._tick_echo(1.0)
	check("Mimik/echo: raz na krzyk", b.echoes == 1)
	m.hear_scream(pos + Vector2(-m.SCREAM_LURE_R * 2.0, 0.0))
	check("Mimik/echo: krzyk spoza 25 m bez echa", b.echo_t < 0.0)
	m.hear_scream(src)
	m.wake("hit")
	b._tick_echo(1.0)
	check("Mimik/echo: demaskacja odwołuje czekające echo", b.echoes == 1 and b.echo_t < 0.0)
	m._has_lead = false
	m.hear_scream(src)
	check("Mimik/echo: obudzony słyszy krzyk jak każdy wróg (ślad, bez echa)", m._has_lead and b.echo_t < 0.0 and b.echoes == 1)
	var rows: Array = []
	for line in FileAccess.get_file_as_string(SessionLog.path).split("\n"):
		if line != "":
			rows.append(JSON.parse_string(line))
	var ech: Array = rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "mimic_echo")
	check("dziennik Mimika: `mimic_echo` z przebraniem i drogą dźwięku, bez `mimic_reveal` od krzyku", ech.size() == 1 and ech[0].get("disguise") == "stand"
			and int(ech[0].get("dist", 0)) >= 85 and ech[0].has("from") and rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "mimic_reveal" and r["cause"] == "scream").is_empty(), str(ech))
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	SessionLog.dir = SessionLog.DIR
	for f in DirAccess.get_files_at(LOG_DIR):
		DirAccess.remove_absolute("%s/%s" % [LOG_DIR, f])
	DirAccess.remove_absolute(LOG_DIR)
	for e in [m, t]:
		e.queue_free()
	await get_tree().process_frame

## Powalony kolega (MIMIC_PLAN.md M9): solo bez wymuszenia stoi (co-op dopiero od 2 ludzi); wymuszony leży — `_sp` = SP_DOWNED, niskie ciało,
## grupa celów podnoszenia, widok `as_downed` bez etykiety, plakietka powalonego z kryptonimem i odliczaniem, które rusza przy podejściu;
## przebranie nie zmienia się przy człowieku obok; dłuższe światło, stłumione echo; podpowiedź „revive”, podnoszenie — po 0,3 s demaskacja
## (`revive`) i chwyt podnoszącego, bot go nie podnosi; dziennik `mimic_disguise` i `mimic_reveal` z `downed`.
func _test_mimic_downed() -> void:
	const LOG_DIR := "user://test_mimic_downed_log"
	const MIMIC := preload("res://scripts/enemy_mimic.gd")
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "mimic_downed"})
	var pos := Vector2(FAR_X + 36000.0, 0.0)
	var m := _spawn("mimik", pos)
	m.set_physics_process(false)
	await get_tree().process_frame
	var b = m._beh
	MIMIC.set_forced(-1)
	check("Mimik/powalony: sam (1 człowiek) bez wymuszenia stoi — co-op dopiero od 2 ludzi", not b.want_downed() and b._humans() == 1)
	MIMIC.set_forced(1)
	var p0: Vector2 = player.global_position
	player.global_position = pos + Vector2(120.0, 0.0)                    # człowiek blisko: przebranie się nie zmienia
	b._mode_t = 0.0
	b._tick_mode(0.1)
	var kept: bool = not b.downed
	player.global_position = p0
	b._mode_t = 0.0
	b._tick_mode(0.1)
	var hurt: RectangleShape2D = m._hit_shape
	check("Mimik/powalony: przy człowieku bliżej niż 300 px się nie kładzie, z dala tak (`_sp` = %d, strefa trafień %.0f px)" % [m._sp, hurt.size.y],
			kept and b.downed and m._sp == MIMIC.SP_DOWNED and is_equal_approx(hurt.size.y, MIMIC.LYING.y) and b.lying())
	m.global_position = player.global_position + Vector2(18.0, 0.0)
	b.present(0.1)
	var vi: Dictionary = m.view_info()
	var ds: Dictionary = m.bar_state().get("down", {})
	check("Mimik/powalony: widok `as_downed` z modelem postaci, bez etykiety, w grupie celów podnoszenia", vi.get("as_downed") == true
			and String(vi.get("outfit_model", "")).begins_with("res://art/char3d/mpfb/") and m.bar_state().get("label") == "" and m.is_in_group(MIMIC.DOWNED_GROUP), str(vi.get("outfit_model")))
	var full: float = Player.BLEED_TIME * Difficulty.m("bleed")
	for _i in 10:
		b.present(0.1)
	var t1: float = b.down_timer
	check("Mimik/powalony: plakietka powalonego z kryptonimem i odliczaniem od %.0f s przy podejściu (%.1f s)" % [full, t1], bool(ds.get("dead", false))
			and String(ds.get("name", "")) != "" and int(ds.get("timer", 0)) >= int(full) - 1 and absf(t1 - (full - 1.1)) < 0.05, str(ds))
	for _i in 200:
		b.present(0.1)
	check("Mimik/powalony: odliczanie staje na 0 s (prawdziwy by się odrodził)", is_zero_approx(b.down_timer) and int(m.bar_state()["down"]["timer"]) == 0)
	check("Mimik/powalony: światło jak u leżącego (2,5 s), przejście tuż nad nim, nie obok", is_equal_approx(b.near_mult(), b.OVER_PX / float(m._def["wake_near"])))
	# podnoszenie
	var bot: Node = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			bot = p
	var bot_ok := true
	if bot != null:
		var bp: Vector2 = bot.global_position
		bot.global_position = m.global_position + Vector2(-18.0, 0.0)
		bot_ok = bot._revive_target() == null
		bot.global_position = bp
	var hint: String = player.revive_hint()
	check("Mimik/powalony: podpowiedź podnoszenia z kryptonimem udawanego, bot go nie podnosi", player._revive_target() == m and hint.contains(b.down_name()) and bot_ok, hint)
	player.full_reset(true, true)
	player.global_position = m.global_position + Vector2(-18.0, 0.0)
	player._handle_revive(0.2, true)
	var early: bool = not m.active and b.fake_revive > 0.0
	player._handle_revive(0.15, true)
	check("Mimik/powalony: po 0,2 s podnoszenia jeszcze leży (pasek nad nim), po 0,35 s demaskacja `revive`", early and m.active and m.wake_cause == "revive"
			and m._sp == 0 and not b.downed and not b.lying(), "%s %s" % [m.active, m.wake_cause])
	b.present(0.1)
	var vi2: Dictionary = m.view_info()
	check("Mimik/powalony: wstaje z pozy powalonego (`rise`), poza grupą, bez plakietki", float(vi2.get("rise", -1.0)) >= 0.0 and vi2.get("from_corpse") == true and vi2.get("rise_down") == true
			and not m.is_in_group(MIMIC.DOWNED_GROUP) and (m.bar_state()["down"] as Dictionary).is_empty() and player._revive_target() == null)
	# strefa trafień (zgoda autora 2026-12-26): przez pierwszą połowę wstawania tam, gdzie widać ciało, czyli przy ziemi
	var low: Array = [hurt.size.y]
	var side: float = m._facing
	var heads: Array = []
	for dx in [-12.0, 0.0, 9.0]:                    # głowa leży za plecami; strzał z góry w środek ciała i w stopy to nie trafienie w głowę
		var zone: int = m._hit_zone_of({"type": "bullet", "pos": m.global_position + Vector2(dx * side, -5.0)})
		heads.append(zone & Enemy.HIT_HEAD != 0)
	var crit: Array = []
	for dx in [-12.0, 9.0]:
		crit.append(Combat.apply(m, {"amount": 0.1, "crit_mult": 2.0, "type": "bullet", "dir": Vector2.DOWN, "pos": m.global_position + Vector2(dx * side, -5.0), "shooter": 1})["crit"])
	m._phys_x = m.global_position.x + 5.0 * side    # odrzut w tył
	m._update_facing()
	var held: bool = m._facing == side
	b.tick_prelude(0.36)
	low.append(hurt.size.y)
	var rose := LagComp.now()
	b.tick_prelude(0.02)
	low.append(hurt.size.y)
	b._zone_at = rose                               # test idzie szybciej niż zegar: strzały liczone 0,1 s przed zmianą strefy i tuż po niej
	m._hist.clear()
	m._hist.add(rose - 0.2, m.global_position, Hurtbox.standing(MIMIC.LYING))
	m._hist.add(rose - 0.01, m.global_position, Hurtbox.standing(MIMIC.LYING))
	m._hist.add(rose + 0.01, m.global_position, Hurtbox.standing(b._stand_hurt))
	var back: Array = [m.lag_rect(rose - 0.1).size, m.lag_rect(rose - 0.001).size, m.lag_rect(rose + 0.005).size]
	m._hist.clear()
	check("Mimik/powalony: strzał klienta liczony w przeszłość trafia w całe leżące ciało, a po wstaniu w całe stojące",
			back == [MIMIC.LYING + Vector2(2.0, 2.0), MIMIC.LYING + Vector2(2.0, 2.0), b._stand_hurt + Vector2(2.0, 2.0)], str(back))
	check("Mimik/powalony: wstający ma głowę na końcu ciała, nie w stopach; odrzut go nie obraca", heads == [true, false, false] and crit == [true, false] and held, "%s %s %s" % [heads, crit, held])
	check("Mimik/powalony: strefa trafień leży do połowy wstawania (0,375 s), potem stoi", low == [MIMIC.LYING.y, MIMIC.LYING.y, b._stand_hurt.y], str(low))
	var grabbed: bool = b.strike(null)
	check("Mimik/powalony: przemiana chwyta podnoszącego", grabbed and b.grab_victim == player and bool(player.grabbed))
	b._release("", false)
	player.full_reset(true, true)
	player.global_position = p0
	# restart: znów leży (wymuszenie), bez wymuszenia wstaje do stojącego
	m.reset_enemy()
	check("Mimik/powalony: restart kładzie go z powrotem", not m.active and b.downed and m._sp == MIMIC.SP_DOWNED)
	# restart w pierwszej połowie wstawania i restart leżącego, gdy już nie ma kogo udawać powalonego: stojący ma strefę stojącego
	var after: Array = []
	for woken in [true, false]:
		MIMIC.set_forced(1)
		m.reset_enemy()
		if woken:
			m.wake("near")
		after.append(hurt.size.y)
		MIMIC.set_forced(0)
		m.reset_enemy()
		after.append(hurt.size.y)
	check("Mimik/powalony: restart zmienia go w stojącego razem ze strefą trafień", after == [MIMIC.LYING.y, b._stand_hurt.y, MIMIC.LYING.y, b._stand_hurt.y], str(after))
	MIMIC.set_forced(1)
	m.reset_enemy()
	MIMIC.set_forced(0)
	b._mode_t = 0.0
	m.global_position = pos
	b._tick_mode(0.1)
	b.present(0.1)
	check("Mimik/powalony: koniec co-op — wraca do przebrania stojącego, z etykietą", not b.downed and m._sp == 0 and m.view_info().get("as_downed") == false
			and String(m.bar_state().get("label", "")) != "" and is_equal_approx((m._hit_shape as RectangleShape2D).size.y, b._stand_hurt.y))
	MIMIC.set_forced(-1)
	var rows: Array = []
	for line in FileAccess.get_file_as_string(SessionLog.path).split("\n"):
		if line != "":
			rows.append(JSON.parse_string(line))
	var dis: Array = rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "mimic_disguise")
	var rev: Array = rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "mimic_reveal" and r.get("cause") == "revive")
	check("dziennik Mimika: `mimic_disguise` (downed, stand) i `mimic_reveal` z `revive` / `downed`", dis.size() == 2 and dis[0].get("disguise") == "downed"
			and dis[1].get("disguise") == "stand" and rev.size() == 1 and rev[0].get("disguise") == "downed", "%s / %s" % [str(dis), str(rev)])
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	SessionLog.dir = SessionLog.DIR
	for f in DirAccess.get_files_at(LOG_DIR):
		DirAccess.remove_absolute("%s/%s" % [LOG_DIR, f])
	DirAccess.remove_absolute(LOG_DIR)
	m.queue_free()
	await get_tree().process_frame

## Cały dobieg zrywem z fizyką: przy pierwszym zamachu i po nim Mimik stoi przed graczem, nie w nim.
func _test_mimic_run_up() -> void:
	var y := -4200.0
	var strip := _floor(FAR_X, FAR_X + 400.0, y)
	var keep := player.global_position
	player.set_physics_process(false)
	var rows: Array = []
	for start: float in [70.0, 76.0, 83.0]:
		player.global_position = Vector2(FAR_X + 60.0 + start, y)
		player.velocity = Vector2.ZERO
		player._invuln = 0.0
		var m := _spawn("mimik", Vector2(FAR_X + 60.0, y))
		m.active = true
		m.omniscient = true
		m._target = player
		m._beh.lope_t = 1.5
		var least := INF
		var swung := false
		for i in 120:
			await get_tree().physics_frame
			least = minf(least, absf(player.global_position.x - m.global_position.x))
			swung = swung or m.winding
			if swung and not m.winding:
				break
		rows.append([swung, snappedf(least, 0.1)])
		m.queue_free()
		player.full_reset(true, true)
	player.global_position = keep
	player.set_physics_process(true)
	strip.queue_free()
	check("Mimik/walka: dobiega zrywem i staje przed graczem (≥ 8 px), nie w nim", rows.all(func(r: Array) -> bool: return r[0] and r[1] >= 8.0 and r[1] < 14.0), str(rows))
	await get_tree().process_frame

func _test_mimic_morph() -> void:
	var pos := Vector2(FAR_X + 34000.0, 0.0)
	var m := _spawn("mimik", pos)
	var joiner := _spawn("mimik", pos + Vector2(600.0, 0.0))
	joiner.active = true                               # zdemaskowany, zanim widok go zobaczył (dołączający do sesji)
	for e in [m, joiner]:
		e.set_physics_process(false)
	await get_tree().process_frame
	await get_tree().process_frame
	var b = m._beh
	var hit := func(amount: float) -> float:
		var hp0: float = m.hp
		m.take_hit({"amount": amount, "dir": Vector2.RIGHT, "pos": m.global_position, "shooter": 1, "type": "bullet", "w": Weapons.M83})
		return hp0 - float(m.hp)
	var plain: float = hit.call(8.0)
	m.wake("light")
	await get_tree().process_frame
	var vi: Dictionary = m.view_info()
	check("Mimik/przemiana: zapowiedź 0,9 s bez celu, klip `morph` w symulacji i widoku", is_equal_approx(m._windup_duration, b.MORPH_S)
			and m.winding and b.attack_action() == "morph" and vi.get("motion_action") == "morph", "%.2f s, %s/%s" % [m._windup_duration, b.attack_action(), vi.get("motion_action")])
	var morphing: float = hit.call(8.0)
	check("Mimik/przemiana: obrażenia ×1,25 w czasie przemiany", plain > 0.0 and is_equal_approx(morphing, plain * b.MORPH_DMG), "%.2f / %.2f" % [morphing, plain])
	check("Mimik/przemiana: widok dostaje czas od demaskacji, stojący nie wstaje ze zwłok", float(vi.get("since_reveal", -1.0)) >= 0.0
			and float(vi.get("since_reveal", 9.0)) < 0.2 and float(vi.get("rise", 0.0)) < 0.0 and vi.get("from_corpse") == false, str(vi.get("since_reveal")))
	# koniec przemiany (raport Mimik-AAA B1): obraz odwraca się do gracza w zasięgu chwytu, dalszego ignoruje; symulacja bez zmian
	var keep := player.global_position
	player.set_physics_process(false)
	var turned: Array = []
	for dx in [-20.0, 20.0, -60.0]:
		player.global_position = m.global_position + Vector2(dx, 0.0)
		b.morph_t = 0.1
		turned.append(b.view_facing())
	b.morph_t = 0.8
	player.global_position = m.global_position + Vector2(-20.0, 0.0)
	turned.append(b.view_facing())
	# obok stoi ktoś za ścianą: obraz patrzy na tego, kogo serwer chwyci, nie na bliższego
	var mur := _block(m.global_position + Vector2(-6.0, -20.0), Vector2(2.0, 60.0))
	player.global_position = m.global_position + Vector2(-10.0, 0.0)
	b.morph_t = 0.1
	await get_tree().physics_frame
	await get_tree().physics_frame
	b.morph_t = 0.1
	turned.append(b.view_facing())
	mur.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	b.morph_t = 0.1
	player.global_position = m.global_position + Vector2(-20.0, 0.0)
	var mid_bits: int = b.net_bits()
	b.morph_t = b.MORPH_S
	player.global_position = keep
	player.set_physics_process(true)
	check("Mimik/przemiana: pod koniec odwraca się do gracza w zasięgu chwytu", turned == [-1.0, 1.0, 0.0, 0.0, 0.0], str(turned))
	check("Mimik/przemiana: dołączający widzi go już po przemianie", float(joiner.view_info().get("since_reveal", -1.0)) > 10.0)
	# klient dołącza w połowie przemiany powalonego: faza, przebranie, zapowiedź i ten, kogo zaraz chwyci, jak na serwerze (uwagi 2 i 9 krytyka)
	var own: MultiplayerAPI = NoiseMgr._api()
	var api := SceneMultiplayer.new()
	api.multiplayer_peer = ClientPeer.new()
	var late := _spawn("mimik", pos + Vector2(900.0, 0.0))
	late.set_physics_process(false)
	late.set_process(false)
	NoiseMgr._mp = api
	late._present_tick(0.016)
	var before: float = late.view_info()["since_reveal"]
	late._sync(late.global_position, 50.0, true, true, true, 0, -1, 1.0, 0.5, 0.9, true, (mid_bits & ~12) | 2 << 2, 0)
	late._present_tick(0.0)
	var lv: Dictionary = late.view_info()
	late._sync(late.global_position, 50.0, true, true, true, 0, -1, 1.0, 0.4, 0.9, true, 2 | 2 << 2, 0)
	late._present_tick(0.1)
	var lv2: Dictionary = late.view_info()
	var done := _spawn("mimik", pos + Vector2(1200.0, 0.0))
	done.set_physics_process(false)
	done.set_process(false)
	done._present_tick(0.016)
	done._sync(done.global_position, 50.0, true, true, false, 0, -1, 1.0, 0.0, 0.0, true, 0, 0)
	done._present_tick(0.016)
	var dv: Dictionary = done.view_info()
	# klient znał leżącego, zgubił paczki i widzi go dopiero w chwycie: bez wstawania od nowa (runda 2 krytyka, P2)
	var gap := _spawn("mimik", pos + Vector2(1500.0, 0.0))
	gap.set_physics_process(false)
	gap.set_process(false)
	var unmet: bool = gap.view_info()["hidden"]
	gap._sync(gap.global_position, 50.0, false, true, false, b.SP_DOWNED, -1, 1.0, 0.0, 0.0, true, 0, 0)
	gap._present_tick(0.016)
	var lay: bool = gap.view_info()["as_downed"]
	gap._sync(gap.global_position, 50.0, true, true, false, b.SP_HOLD, -1, 1.0, 0.0, 0.0, true, 2 << 2, 0)
	gap._present_tick(0.016)
	var gv: Dictionary = gap.view_info()
	gap.queue_free()
	# klient: strefa trafień wstaje w tej samej chwili co u serwera, także gdy zgubił początek przemiany; stojący nie kładzie się wcale
	var rise: Array = []
	var ybody: Node2D = load("res://scripts/corpse.gd").new()
	ybody.outfit = "patrol"
	for was in [1, 2, 0]:
		var up := _spawn("mimik", pos + Vector2(1500.0, 0.0))
		up.set_physics_process(false)
		up.set_process(false)
		for left in [0.0, 0.89, 0.54, 0.51]:            # s do końca przemiany (0,9 s); 0 — jeszcze przebrany
			up._sync(up.global_position, 50.0, left > 0.0, true, left > 0.0, [0, b.SP_CORPSE, b.SP_DOWNED][was] if left == 0.0 else 0, -1, 1.0, left, 0.9, true, (2 | was << 2) if left > 0.0 else 0, 0)
			if was == 1 and left == 0.0:
				up._beh.y_body = ybody                  # klient zna ciało `Y` z mapy
			up._present_tick(0.0)                       # klatka klienta stoi (przycięcie): czas od demaskacji bierze z kolejnych paczek
			rise.append(up._hit_shape.size.y < 6.0)
		up.queue_free()
	ybody.free()
	var lagged: Array = []
	var lag_was: float = LagComp._vt_lag
	var lb = late._beh
	for q in [[0.0, 0.4], [0.1, 0.05], [0.1, 0.4], [0.1, 0.475], [0.1, 0.64], [0.1, 0.75]]:      # od połowy wstawania odrabia: koniec w RISE_S jak u hosta
		lb._rise_lag = q[0]
		lb._view_since = q[1]
		lagged.append(snappedf(lb._rise_t(), 0.001))
	# opóźnienie obrazu rośnie w trakcie wstawania: czas ani strefa trafień się nie cofają (runda 2 krytyka, etap 7)
	var jit := _spawn("mimik", pos + Vector2(1500.0, 0.0))
	jit.set_physics_process(false)
	jit.set_process(false)
	jit._sync(jit.global_position, 50.0, false, true, false, b.SP_DOWNED, -1, 1.0, 0.0, 0.9, true, 0, 0)
	jit._present_tick(0.0)
	var goes: Array = []
	var zones: Array = []
	for i in 54:
		LagComp._vt_lag = 0.055 if i < 26 else (0.25 if i < 44 else 0.02)
		jit._sync(jit.global_position, 50.0, true, true, true, 0, -1, 1.0, 0.9 - i / 60.0, 0.9, true, 2 | 2 << 2, 0)
		jit._present_tick(0.0)
		goes.append(jit._beh._rise_t())
		zones.append(jit._hit_shape.size.y < 6.0)
	jit.queue_free()
	LagComp._vt_lag = lag_was
	var forward: bool = range(1, goes.size()).all(func(i: int) -> bool: return goes[i] >= goes[i - 1])
	check("Mimik/przemiana: skok opóźnienia łącza nie cofa wstawania ani strefy trafień", forward and zones.count(true) in [26, 27] and zones.rfind(true) == zones.count(true) - 1,
			"naprzód %s, leży %d klatek" % [forward, zones.count(true)])
	NoiseMgr._mp = own
	check("Mimik/przemiana: klient, strefa trafień zwłok i powalonego leży do połowy wstawania", rise == [true, true, true, false, true, true, true, false, false, false, false, false], str(rise))
	check("Mimik/przemiana: klient spóźnia wstawanie z ziemi o tyle, o ile miejsce na obrazie (najwyżej 0,1 s), i odrabia to do końca", lagged == [0.4, 0.0, 0.3, 0.375, 0.6, 0.75], str(lagged))
	check("Mimik/przemiana: klient, który zgubił jej początek, widzi od razu gotowego Mimika w chwycie; przed pierwszą paczką nie widzi nic",
			unmet and lay and not gv["hidden"] and float(gv["rise"]) < 0.0 and float(gv["since_reveal"]) > b.MORPH_S, "%s %s %s %s" % [unmet, lay, gv["rise"], gv["since_reveal"]])
	# gniazdo → demaskacja → powrót do domu → znów udaje zwłoki: strefa trafień leży tam, gdzie widać ciało (runda 2 krytyka, P4)
	var back := _spawn("mimik", pos + Vector2(1800.0, 0.0))
	back.set_physics_process(false)
	back.set_process(false)
	var cp: Node2D = load("res://scripts/corpse.gd").new()
	cp.outfit = "patrol"
	main.add_child(cp)
	cp.global_position = back.global_position
	back._beh.become_corpse(cp)
	var zone := [back._hit_shape.size.y]
	back.wake("near")
	back._present_tick(0.016)
	back._beh.tick_prelude(0.4)
	zone.append(back._hit_shape.size.y)
	back.global_position += Vector2(12.0, -9.0)      # wrócił „do domu” z dopuszczalnym odchyleniem i zasnął
	back._patrolled = true
	back._home_t = 99.0
	back._return_home(60.0, 0.016)
	back._present_tick(0.016)
	zone.append(back._hit_shape.size.y)
	var off: float = back.global_position.distance_to(cp.global_position)
	var asleep: bool = not back.active
	back.queue_free()
	cp.queue_free()
	check("Mimik/zwłoki: po powrocie do przebrania strefa trafień znów leży, dokładnie pod widocznym ciałem", asleep and zone[0] < 6.0 and zone[1] > 16.0 and zone[2] < 6.0 and off < 0.1, "%s, %.1f px" % [zone, off])
	check("Mimik/przemiana: dołączający w jej trakcie widzi tę samą fazę, wstającego powalonego i klip przemiany; po niej — gotowego Mimika",
			before < 0.0 and absf(float(lv["since_reveal"]) - 0.4) < 0.02 and float(lv["rise"]) > 0.4 and lv["rise_down"] == true and lv["motion_action"] == "morph"
			and absf(float(lv2["since_reveal"]) - 0.5) < 0.02 and float(dv["since_reveal"]) > 10.0 and mid_bits >> 4 != 0 and (lv["hold_to"] as Vector2).is_finite(),
			"%s / %.2f rise %.2f %s %s / %.2f / %.1f, bity %d" % [before, lv["since_reveal"], lv["rise"], lv["rise_down"], lv["motion_action"], lv2["since_reveal"], dv["since_reveal"], mid_bits])
	late.queue_free()
	done.queue_free()
	var slow: float = b.speed_mult()
	b.tick_prelude(b.MORPH_S + 0.05)
	var lope: float = b.speed_mult()
	var after: float = hit.call(8.0)
	check("Mimik/przemiana: po przemianie zryw 110 px/s i zwykłe obrażenia", is_equal_approx(slow, 1.0) and is_equal_approx(lope * float(m._def["speed"]), b.LOPE_SPEED)
			and is_equal_approx(after, plain) and is_equal_approx(b.lope_t, b.LOPE_S), "%.2f / %.2f" % [lope, after])
	b.tick_prelude(b.LOPE_S + 0.05)
	check("Mimik/przemiana: po 1,5 s zrywu zwykła prędkość", is_equal_approx(b.speed_mult(), 1.0))
	b.reset()
	check("Mimik/przemiana: restart zeruje przemianę i zryw", b.morph_t == 0.0 and b.lope_t == 0.0 and is_equal_approx(b.damage_mult(), 1.0))
	for e in [m, joiner]:
		e.queue_free()
	await get_tree().process_frame

## Wołek rozpędza się tylko tam, gdzie ma podłogę pod całym rozbiegiem (i ścianę sprawdzoną na pełnym dystansie).
func _test_run_clear() -> void:
	var y := -3000.0
	var full := _floor(FAR_X, FAR_X + 400.0, y)
	var cut := _floor(FAR_X + 1000.0, FAR_X + 1120.0, y)         # podłoga kończy się 120 px od startu — dalej przepaść
	var wall := _block(Vector2(FAR_X + 2250.0, y - 30.0), Vector2(4.0, 60.0))
	var strip := _floor(FAR_X + 2000.0, FAR_X + 2400.0, y)
	var w1 := _spawn("wolek", Vector2(FAR_X + 40.0, y))
	var w2 := _spawn("wolek", Vector2(FAR_X + 1040.0, y))
	var w3 := _spawn("wolek", Vector2(FAR_X + 2040.0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("rozbieg Wołka: ciągła podłoga — wolno", w1._beh._run_clear(1.0, 200.0))
	check("rozbieg Wołka: przepaść na trasie — nie rozpędza się", not w2._beh._run_clear(1.0, 200.0))
	check("rozbieg Wołka: ściana dalej niż 200 px — też blokuje (pełny dystans)", not w3._beh._run_clear(1.0, 260.0))
	check("rozbieg Wołka: ściana poza dystansem — nie blokuje", w3._beh._run_clear(1.0, 150.0))
	for n in [w1, w2, w3, full, cut, wall, strip]:
		n.queue_free()

## Cios wręcz nie przechodzi przez ścianę, ale poziomy promień nie blokuje celu stojącego na stopniu.
func _test_wall_between() -> void:
	var y := -3500.0
	var strip := _floor(FAR_X, FAR_X + 300.0, y)
	var wall := _block(Vector2(FAR_X + 80.0, y - 30.0), Vector2(4.0, 60.0))
	var e := _spawn("trzosek", Vector2(FAR_X + 40.0, y))
	var behind := Node2D.new()
	var before := Node2D.new()
	var above := Node2D.new()
	level.add_child(behind)
	level.add_child(before)
	level.add_child(above)
	behind.global_position = Vector2(FAR_X + 120.0, y)
	before.global_position = Vector2(FAR_X + 60.0, y)
	above.global_position = Vector2(FAR_X + 120.0, y - 20.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("cios wręcz: ściana między wrogiem a celem blokuje", e._wall_between(behind))
	check("cios wręcz: cel przed ścianą nie jest zasłonięty", not e._wall_between(before))
	check("cios wręcz: cel na innym poziomie nie jest sprawdzany promieniem", not e._wall_between(above))
	for n in [e, behind, before, above, strip, wall]:
		n.queue_free()

# ---------------------------------------------------------------- przywołani

func _kill_xp(summoned: bool) -> int:
	var e := _spawn("trzosek", Vector2(FAR_X + 5000.0, -2000.0))
	e.summoned = summoned
	var xp0: int = Profile.xp
	e.take_hit({"amount": 9999.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": int(player.player_id), "type": "bullet"})
	var gained: int = Profile.xp - xp0
	e.queue_free()
	return gained

## Potomstwo bossów nie daje XP (zwykły Trzosek tak) — a boss oznacza przywołanych flagą, nie nazwą.
func _test_summoned() -> void:
	var normal := _kill_xp(false)
	var summoned := _kill_xp(true)
	check("XP: zwykły Trzosek daje XP", normal > 0, "+%d" % normal)
	check("XP: przywołany nie daje XP", summoned == 0, "+%d" % summoned)
	var boss := get_tree().get_first_node_in_group("boss")
	check("mapa ma bossa z potomstwem", boss != null and boss.has_method("_spawn_brood"))
	if boss != null and boss.has_method("_spawn_brood"):
		boss._spawn_brood("BroodTest", Vector2(FAR_X + 6000.0, -2000.0))
		var kid := level.get_node_or_null("BroodTest")
		check("potomstwo Żyły jest oznaczone jako przywołane", kid != null and bool(kid.summoned))
		if kid != null:
			kid.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- kontrakt widoku (ENEMY_PLAN.md F1)

const VIEW_KEYS := ["kind", "alive", "winding", "sp", "flash"]

## Każdy wróg, który ma model 3D (Stalker, Żyła, gniazda, zwykli), podaje `view_info()` z kompletem kluczy — view3d.gd czyta tylko to.
## Stan specjalny Wołka (`sp`) przechodzi przez `_sync` do klienta, a błysk trafienia to jawna flaga, nie kolor sprite'a.
func _test_view_contract() -> void:
	var Enemy3D := load("res://scripts/enemy3d.gd")
	var seen := 0
	var bad := []
	for g in ["enemies", "boss", "nests"]:
		for n in get_tree().get_nodes_in_group(g):
			var k = n.get("kind")
			if n.has_method("view_info"):
				var info: Dictionary = n.view_info()
				seen += 1
				for key in VIEW_KEYS:
					if not info.has(key):
						bad.append("%s bez klucza %s" % [n.name, key])
				if not Enemy3D.has_model(String(info.get("kind", ""))):
					bad.append("%s: rodzaj %s bez modelu" % [n.name, info.get("kind")])
			elif k != null and Enemy3D.has_model(String(k)):
				bad.append("%s (%s) ma model 3D, ale nie ma view_info" % [n.name, k])
	check("kontrakt widoku: wszyscy wrogowie z modelem mają komplet kluczy (%d węzłów)" % seen, seen > 0 and bad.is_empty(), ", ".join(bad))
	var kinds := {}
	for g in ["enemies", "boss", "nests"]:
		for n in get_tree().get_nodes_in_group(g):
			if n.has_method("view_info"):
				kinds[String(n.view_info()["kind"])] = true
	check("kontrakt widoku: mapa 1.3 pokrywa Stalkera, Żyłę i gniazdo", kinds.has("stalker") and kinds.has("vein") and kinds.has("nest"), str(kinds.keys()))

	var server := _spawn("wolek", Vector2(FAR_X + 7000.0, -2000.0))
	var client := _spawn("wolek", Vector2(FAR_X + 7100.0, -2000.0))
	server._sp = 2                                         # szarża
	server._flash = 0.1
	var info_s: Dictionary = server.view_info()
	check("kontrakt widoku: serwer podaje sp i błysk", int(info_s["sp"]) == 2 and bool(info_s["flash"]) and info_s["kind"] == "wolek")
	# klient dostaje to, co serwer wysyła w `_sync` (kolejność argumentów jak w `_send_state`)
	client._sync(server.global_position, server.hp, true, true, false, server._sp)
	check("kontrakt widoku: klient widzi stan specjalny Wołka z `_sync`", int(client.view_info()["sp"]) == 2, str(client.view_info()))
	client._sync(server.global_position, server.hp, true, true, false)
	check("kontrakt widoku: koniec szarży zeruje sp u klienta", int(client.view_info()["sp"]) == 0)
	server._flash = 0.0
	check("kontrakt widoku: błysk gaśnie razem z `_flash`", not bool(server.view_info()["flash"]))
	# A6: licznik trafień dla widoku — każde trafienie w osobnej klatce to krok, także w trakcie błysku; śrut w jednej klatce to jeden krok
	var seq0 := int(server.view_info()["hit_seq"])
	await get_tree().physics_frame
	server.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "type": "bullet"})            # strzał od lewej (kula leci w prawo)
	await get_tree().physics_frame
	server.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "type": "bullet"})
	var info_h: Dictionary = server.view_info()
	check("kontrakt widoku: dwa trafienia w jednym błysku to dwa kroki hit_seq, strona od lewej",
		int(info_h["hit_seq"]) == seq0 + 2 and int(info_h["hit_from"]) == -1 and bool(info_h["flash"]), str(info_h))
	await get_tree().physics_frame
	for i in 6:
		server.take_hit({"amount": 0.5, "dir": Vector2.LEFT, "type": "bullet", "pellets": 6})
	check("kontrakt widoku: śrut w jednej klatce to jeden krok, strona od prawej",
		int(server.view_info()["hit_seq"]) == seq0 + 3 and int(server.view_info()["hit_from"]) == 1)
	await get_tree().physics_frame
	server.take_bullet(server.global_position + Vector2(-40.0, 0.0), 1.0)
	check("kontrakt widoku: wybuch otoczenia (take_bullet) też liczy, strona od lewej",
		int(server.view_info()["hit_seq"]) == seq0 + 4 and int(server.view_info()["hit_from"]) == -1)
	client._sync(server.global_position, server.hp, true, true, false, 0, -1, 0.0, 0.0, 0.0, true, -1, 9, 1)
	check("kontrakt widoku: klient bierze hit_seq i hit_from z `_sync`", int(client._view_hit_seq) == 9 and int(client._view_hit_from) == 1)
	client._sync(server.global_position, server.hp, true, true, false)
	check("kontrakt widoku: paczka bez licznika (starszy nadawca) go nie zeruje", int(client._view_hit_seq) == 9)
	# Wolek-AAA A6 i V1: strefa trafień (głowa z `head_y`, ciężkie: śrut, szyna, wybuch, mocne ogłuszenie) i punkt trafienia względem stóp
	var gp := server.global_position
	await get_tree().physics_frame
	server.take_hit({"amount": 0.5, "dir": Vector2.RIGHT, "type": "bullet", "pos": Vector2(gp.x - 9.0, server.head_y() - 1.0)})
	var iz: Dictionary = server.view_info()
	check("strefy: kula w głowę — bit głowy, bez ciężkiego; punkt względem stóp",
		int(iz["hit_zone"]) == server.HIT_HEAD and (iz["hit_at"] as Vector2).y < -float(server._hurt_h()) * 0.7 and (iz["hit_at"] as Vector2).x < 0.0, str(iz))
	await get_tree().physics_frame
	server.take_hit({"amount": 0.5, "dir": Vector2.RIGHT, "type": "bullet", "pos": gp + Vector2(-9.0, -10.0)})
	check("strefy: kula w tułów — bez bitów", int(server.view_info()["hit_zone"]) == 0, str(server.view_info()))
	await get_tree().physics_frame
	for i in 6:
		server.take_hit({"amount": 0.2, "dir": Vector2.LEFT, "type": "bullet", "pellets": 6, "heavy": true, "pos": gp + Vector2(9.0, -10.0 - 3.0 * float(i))})
	check("strefy: śrut — ciężkie w tej samej klatce", int(server.view_info()["hit_zone"]) & server.HIT_HEAVY != 0)
	server.take_hit({"amount": 0.2, "dir": Vector2.LEFT, "type": "bullet", "pellets": 6, "heavy": true, "pos": Vector2(gp.x + 9.0, server.head_y() - 2.0)})
	check("strefy: śrucina w głowę w tej samej klatce dokłada bit głowy", int(server.view_info()["hit_zone"]) == server.HIT_HEAD | server.HIT_HEAVY)
	await get_tree().physics_frame
	server.take_hit({"amount": 0.5, "dir": Vector2.UP, "type": "blast", "pos": gp + Vector2(30.0, 4.0)})
	var ib: Dictionary = server.view_info()
	check("strefy: wybuch — ciężkie bez głowy, rana na boku od wybuchu w połowie wysokości",
		int(ib["hit_zone"]) == server.HIT_HEAVY and (ib["hit_at"] as Vector2).x > 0.0 and absf((ib["hit_at"] as Vector2).y + float(server._hurt_h()) * 0.5) < 0.5, str(ib))
	await get_tree().physics_frame
	server.take_hit({"amount": 0.5, "dir": Vector2.RIGHT, "type": "melee", "stun": 0.6, "pos": gp + Vector2(-9.0, -12.0)})
	check("strefy: mocne ogłuszenie (maczeta) — ciężkie", int(server.view_info()["hit_zone"]) == server.HIT_HEAVY)
	await get_tree().physics_frame
	server.take_bullet(gp + Vector2(-40.0, 0.0), 0.5)
	check("strefy: wybuch otoczenia (take_bullet) — ciężkie, bok od wybuchu",
		int(server.view_info()["hit_zone"]) == server.HIT_HEAVY and (server.view_info()["hit_at"] as Vector2).x < 0.0)
	check("strefy: zdrowie dla widoku 0..1", float(server.view_info()["hp_frac"]) > 0.0 and float(server.view_info()["hp_frac"]) < 1.0)
	client._sync(server.global_position, server.hp, true, true, false, 0, -1, 0.0, 0.0, 0.0, true, -1, 11, 1, -1.0, server.HIT_HEAD, Vector2(-3.0, -28.0))
	check("strefy: klient bierze strefę i punkt trafienia z `_sync`",
		int(client._view_hit_zone) == server.HIT_HEAD and client._view_hit_at == Vector2(-3.0, -28.0))      # test jest hostem: `view_info` poda pola serwera
	server.queue_free()
	client.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- kierunek patrzenia (ENEMY_PLAN.md F1b)

## `_facing` (cios w plecy) liczy symulacja z ruchu — bez warstwy animacji: wróg bez `_spr` i bez `_process` nadal wie, w którą stronę patrzy.
func _test_facing() -> void:
	var e := _spawn("trzosek", Vector2(FAR_X + 8000.0, -2000.0))
	e._spr.clear()                                        # żadnego zegara animacji
	e.set_process(false)                                  # i żadnego `_update_sprite`
	await get_tree().physics_frame
	e.global_position.x += 12.0
	await get_tree().physics_frame
	check("kierunek patrzenia: ruch w prawo → patrzy w prawo (bez warstwy animacji)", e._facing > 0.0, str(e._facing))
	e.global_position.x -= 12.0
	await get_tree().physics_frame
	check("kierunek patrzenia: ruch w lewo → patrzy w lewo", e._facing < 0.0, str(e._facing))
	# cios w plecy: atakujący stoi za wrogiem (cios leci w tę samą stronę, w którą wróg patrzy)
	check("cios w plecy: z tyłu (kierunek zgodny ze zwrotem)", e._is_behind(Vector2.LEFT))
	check("cios w plecy: z przodu (kierunek przeciwny do zwrotu)", not e._is_behind(Vector2.RIGHT))
	e.active = true                                       # świadomy: cios w plecy ×1,5, bez natychmiastowego zabicia (GATE0_PLAN.md E2 M3, od 1.7.814)
	var front: Dictionary = e.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": int(player.player_id), "type": "melee", "backstab": true})
	check("maczeta: cios z przodu świadomego wroga — zwykłe obrażenia, głośno", e.alive and not bool(front.get("killed", false))
		and absf(float(front.get("dealt", 0.0)) - 1.0) < 0.01 and not bool(front.get("silent", true)), str(front))
	var back: Dictionary = e.take_hit({"amount": 1.0, "dir": Vector2.LEFT, "pos": e.global_position, "shooter": int(player.player_id), "type": "melee", "backstab": true})
	check("maczeta: cios w plecy świadomego wroga ×%.1f, nie zabija" % e.BACKSTAB_AWARE_MULT, e.alive and not bool(back.get("killed", false))
		and absf(float(back.get("dealt", 0.0)) - e.BACKSTAB_AWARE_MULT) < 0.01, str(back))
	e.active = false                                      # nieświadomy (śpi albo jeszcze nie zauważył): jedno ciche cięcie, z każdej strony
	var asleep: Dictionary = e.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": int(player.player_id), "type": "melee", "backstab": true})
	check("maczeta: cios w nieświadomego wroga (także z przodu) zabija po cichu", bool(asleep.get("killed", false)) and not e.alive and bool(asleep.get("silent", false)), str(asleep))
	e.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- dane rodzajów (ENEMY_PLAN.md F2)

const STAT_KEYS := ["hp", "speed", "damage", "windup", "reach", "cooldown", "leap", "hear", "wake_near", "sight", "color", "size", "knock", "knock_mult", "head"]

func _test_mole_swipe() -> void:
	var pos := Vector2(FAR_X + 28000.0, -7200.0)
	var floor_body := _floor(pos.x - 50.0, pos.x + 50.0, pos.y)
	var e := _spawn("lupacz", pos)
	e.set_physics_process(false)
	var model := preload("res://scripts/enemy3d.gd").new()
	level.add_child(model)
	var built := model.setup("lupacz")
	check("Łupacz: model i klipy z GLB do wyjścia, ruchu, ataku, kopania i zaparcia", built and model._qhas("emerge") and model._qhas("idle")
		and model._qhas("walk") and model._qhas("attack") and model._qhas("dig") and model._qhas("cling") and is_equal_approx(model._qlen("attack"), 32.0 / 24.0))
	if built:
		model.pose(1.0 / 60.0, "special", false, Color.WHITE, 0.0, 1, true, 0.0, -EnemyDefs.Mole.Dig.UP)
		var dig_ok: bool = model._ap.assigned_animation == "dig" and model._tilt.basis.get_euler().z > 0.1
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check("Łupacz: kopanie (ujemne `_sp`) gra pętlę `dig` z ciałem pochylonym ku rampie, potem wraca do spoczynku",
			dig_ok and model._ap.assigned_animation == "idle" and model._tilt.basis.is_equal_approx(Basis.IDENTITY))
		# tunel pod dowolnym kątem (LUPACZ_PLAN.md L6 §4): przechył z osi tunelu wokół środka ciała, grabnięcie klipu w chwili ciosu, pchnięcie po nim
		var Mole = EnemyDefs.Mole
		var len_dig: float = model._qlen("dig")
		var mid := Vector3(0.0, 5.0 * model.PX, 0.0)
		model.motion_context({"shell": 7, "dig_dir": Vector2(1.0, -1.0).normalized(), "dig_stroke": 0.0, "dig_n": 1, "dig_every": Mole.DIG_EVERY})
		model.pose(1.0 / 60.0, "special", false, Color.WHITE, 0.0, 1, true, 0.0, -Mole.Dig.FLAT)
		var up45: float = model._tilt.basis.get_euler().z
		var pivot_ok: bool = (model._tilt.transform * mid).is_equal_approx(mid)          # środek ciała zostaje na osi tunelu
		var rake: float = model._ap.current_animation_position / len_dig
		var rake_ok: bool = is_equal_approx(rake, 0.92)
		# Klip przesuwa biodra wzdłuż osi +X szkieletu. Dodatkowy ruch całego modelu zerwałby podporę łap.
		var hips := model._sk.find_bone("Hips")
		var hip_at_contact := model._gp(hips).origin.x
		model.motion_context({"shell": 7, "dig_dir": Vector2(1.0, -1.0).normalized(), "dig_stroke": 0.05, "dig_n": 1, "dig_every": Mole.DIG_EVERY})
		model.pose(1.0 / 60.0, "special", false, Color.WHITE, 0.0, 1, true, 0.0, -Mole.Dig.FLAT)
		var surge := model._gp(hips).origin.x - hip_at_contact
		pivot_ok = pivot_ok and (model._tilt.transform * mid).is_equal_approx(mid)
		var clip_step: float = fposmod(model._ap.current_animation_position - 0.92 * len_dig, len_dig)
		model.motion_context({"shell": 7, "dig_dir": Vector2(-1.0, 0.0), "dig_stroke": 0.3, "dig_n": 2, "dig_every": Mole.DIG_EVERY})
		model.pose(1.0 / 60.0, "special", false, Color.WHITE, 0.0, 1, true, 0.0, -Mole.Dig.FLAT)
		var eased: float = model._tilt.basis.get_euler().z
		model.motion_context({"shell": 7, "dig_dir": Vector2(0.0, 1.0), "dig_stroke": 0.3, "dig_n": 2, "dig_every": Mole.DIG_EVERY})
		for i in 90:
			model.pose(1.0 / 60.0, "special", false, Color.WHITE, 0.0, 1, true, 0.0, -Mole.Dig.FLAT)
		var down: float = model._tilt.basis.get_euler().z
		# stopy na ścianie pod brzuchem (enemy_mole.gd `dig_floor`): ściana 9 px od środka ciała — model zsuwa się o 4 px wzdłuż swojej osi
		# „w dół”; ściana bliżej niż stopy albo brak ściany (−1) — bez zsunięcia
		var sinks: Array[Vector3] = []
		for fl in [9.0, 3.0, -1.0]:
			model.motion_context({"shell": 7, "dig_dir": Vector2(1.0, -1.0).normalized(), "dig_stroke": 0.3, "dig_n": 2, "dig_every": Mole.DIG_EVERY, "dig_floor": fl})
			for i in 90:
				model.pose(1.0 / 60.0, "special", false, Color.WHITE, 0.0, 1, true, 0.0, -Mole.Dig.FLAT)
			sinks.append(model._tilt.transform * mid - mid)
		var belly: Vector3 = model._tilt.basis * Vector3.DOWN
		check("Łupacz: tunel — stopy na ścianie pod brzuchem: ściana 9 px → zsunięcie %.2f px wzdłuż osi „w dół” (%.2f), ściana 3 px %.2f px, bez ściany %.2f px" % [
			sinks[0].length() / model.PX, sinks[0].normalized().dot(belly), sinks[1].length() / model.PX, sinks[2].length() / model.PX],
			absf(sinks[0].length() / model.PX - 4.0) < 0.1 and sinks[0].normalized().dot(belly) > 0.99 and sinks[1].length() / model.PX < 0.05
			and sinks[2].length() / model.PX < 0.05)
		# spoczynek, chód i cios w wyrobisku (1.7.853): model leży na powierzchni pod ciałem albo przy ścianie, której się trzyma, zamiast
		# wracać do poziomu; w ciosie staje dęba, więc pochyla się najwyżej o ATTACK_PITCH_MAX
		var leans: Array[float] = []
		var rest_sink := 0.0
		var clips: Array[String] = []
		for cs in [["idle", {"surf": Vector2(1.0, -1.0).normalized()}, 0], ["walk", {"surf": Vector2(1.0, 1.0).normalized()}, 0],
				["special", {"dig_dir": Vector2(0.5, -0.866), "cling": true}, -Mole.Dig.CLING], ["windup", {"surf": Vector2(1.0, -1.0).normalized(), "winding": true, "windup_duration": 0.6, "windup_remaining": 0.3}, 0]]:
			var speed := 18.0 if cs[0] == "walk" else 0.0
			var ctx: Dictionary = (cs[1] as Dictionary).duplicate()
			ctx.merge({"shell": 7, "dig_floor": 9.0})
			for i in 90:
				model.motion_context(ctx)
				model.pose(1.0 / 60.0, String(cs[0]), false, Color.WHITE, 0.0, 1, true, 0.0, int(cs[2]), false, speed)
			leans.append(model._tilt.basis.get_euler().z)
			clips.append(String(model._ap.assigned_animation))
			if rest_sink == 0.0:
				rest_sink = (model._tilt.transform * mid - mid).length() / model.PX
		check("Łupacz: wyrobisko — spoczynek na zboczu %.2f rad (zsunięcie %.2f px), chód w dół %.2f, przy ścianie %.2f (klip %s), cios %.2f" % [
			leans[0], rest_sink, leans[1], leans[2], clips[2], leans[3]],
			absf(leans[0] - PI * 0.25) < 0.02 and absf(rest_sink - 4.0) < 0.1 and absf(leans[1] + PI * 0.25) < 0.02 and absf(leans[2] - PI / 3.0) < 0.03
			and clips == (["idle", "walk", "cling", "attack"] as Array[String]) and absf(leans[3] - 0.7) < 0.02)
		model.motion_context({"shell": 7})
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check("Łupacz: tunel — przechył do osi (45° w górę %.2f rad), obrót wokół środka ciała, grabnięcie w chwili ciosu (klatka %.2f cyklu), ruch bioder wzdłuż osi (%.4f m), stały punkt obrotu (%s), klip w rytmie pazura (+%.3f s), wygładzanie (%.2f → 0), szyb w dół do granicy (%.2f), potem spoczynek" % [
			up45, rake, surge, str(pivot_ok), clip_step, eased, down],
			is_equal_approx(up45, PI * 0.25) and pivot_ok and rake_ok and surge > 0.001 and is_equal_approx(clip_step, 0.5 * 0.05 / Mole.DIG_EVERY * len_dig)
			and eased > 0.0 and eased < up45 and is_equal_approx(down, model.DIG_PITCH_MAX.x) and model._tilt.basis.is_equal_approx(Basis.IDENTITY))
	var saved_pos := player.global_position
	var saved_hp := int(player.hp)
	player.set_physics_process(false)
	player.global_position = pos + Vector2.RIGHT * 10.0
	player.hp = 5
	player._invuln = 0.0
	e.active = true
	e._try_begin_attack(player)
	var duration: float = e._windup
	check("Łupacz: zamach zapowiedziany, bez obrażeń", e.winding and duration >= Enemy.MIN_WINDUP and player.hp == 5)
	if built:
		model.motion_context({"winding": true, "windup_duration": duration, "windup_remaining": 0.0})
		model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
		check("Łupacz: oczekiwanie na pakiet trafienia kończy się przed klatką 19", model.motion_phase() == "anticipation"
			and model._ap.current_animation_position < EnemyDefs.Mole.CONTACT)
	e._tick_server(duration * 0.68)
	e._beh.tick_prelude(0.0)
	check("Łupacz: uniesiona sylwetka przyjmuje pociski przed kontaktem", e._hurt_h() >= 18.0 and player.hp == 5)
	e._tick_server(e._windup + 0.0001)
	check("Łupacz: jedno trafienie po zamachu, przerwa na podparcie", e.visual_attack_seq == 1 and e.visual_attack_action == "swipe"
		and player.hp == 5 - e._scaled_damage(2) and e._beh.holds_still())
	if built:
		model.motion_context(e.view_info())
		model.trigger("attack", "swipe")
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check("Łupacz: zdarzenie obrażeń pokazuje klatkę 19 zatwierdzonego klipu", model.motion_phase() == "contact" and model._ap.assigned_animation == "attack"
			and is_equal_approx(model._ap.current_animation_position, EnemyDefs.Mole.CONTACT))
	# Cel przechodzi przez wroga już po rozpoczęciu zamachu.
	e._cd = 0.0
	e._beh.tick_prelude(1.0)
	e._try_begin_attack(player)
	var before := int(player.hp)
	player._invuln = 0.0
	player.global_position = e.global_position + Vector2.LEFT * 10.0
	e._tick_server(e._windup + 0.0001)
	check("Łupacz: cios chybia po przejściu za plecy", player.hp == before and e.visual_attack_seq == 2)
	e._cd = 0.0
	e._beh.tick_prelude(1.0)
	e._try_begin_attack(player)
	player.global_position.x -= 30.0
	e._tick_server(e._windup + 0.0001)
	check("Łupacz: odskok poza zasięg pazurów pozwala uniknąć ciosu", player.hp == before and e.visual_attack_seq == 3)
	e._hist.clear()
	e._hist.add(1.0, pos, Hurtbox.standing(Vector2(e._hit_shape.size.x, 19.0)))
	e._hist.add(1.2, pos, Hurtbox.standing(Vector2(e._hit_shape.size.x, 12.0)))
	var rewound: Rect2 = e.lag_rect(1.0)
	check("Łupacz: strzał klienta w uniesiony bark trafia według sylwetki w chwili strzału", rewound.has_point(pos + Vector2(8.0, -18.0))
		and not e.lag_rect(1.2).has_point(pos + Vector2(8.0, -18.0)))
	e.queue_free()
	model.queue_free()
	floor_body.queue_free()
	player.global_position = saved_pos
	player.hp = saved_hp
	player._invuln = 0.0
	player.velocity = Vector2.ZERO
	player.set_physics_process(true)
	await get_tree().physics_frame

## Cios Łupacza trafia tylko to, czego dotyka łapa (1.7.853, enemy_mole.gd `strike`): zamach z bliska, potem gracz przesuwa się tuż przed
## klatką kontaktu. Pozycje „obok łapy” raniły do 1.7.852 (reguła 22,5 px w bok i 18 px w pionie). Widok wychyla się i wypada tam, gdzie
## serwer sprawdza łapę, a migawka niesie kierunek ciosu do klientów.
func _test_mole_strike() -> void:
	var Mole: GDScript = EnemyDefs.Mole
	var pos := Vector2(FAR_X + 28400.0, -7200.0)
	var floor_body := _floor(pos.x - 60.0, pos.x + 60.0, pos.y)
	var saved_pos := player.global_position
	var saved_hp := int(player.hp)
	player.set_physics_process(false)
	var e := _spawn("lupacz", pos)
	e.set_physics_process(false)
	e.active = true
	await get_tree().physics_frame
	var far: Array[String] = []
	for side: float in [1.0, -1.0]:
		for cs in [[19.5, 0.0, false], [17.0, 0.0, true], [16.0, 0.0, true], [14.0, -12.0, true], [13.0, -17.0, false]]:
			_mole_reset(e)
			player.global_position = pos + Vector2(side * float(cs[0]), float(cs[1]))
			e._try_begin_attack(player)
			if (e._windup > 0.0) != bool(cs[2]):
				far.append("%s: zamach %s" % [player.global_position - pos, e._windup > 0.0])
	check("Łupacz/cios: zamach zaczyna się tylko z odległości, z której łapa dosięgnie", far.is_empty(), "; ".join(far))
	var bad: Array[String] = []
	for side: float in [1.0, -1.0]:
		# [przesunięcie stóp gracza w chwili kontaktu, trafia]
		for cs in [[Vector2(16.0, 0.0), true], [Vector2(19.0, 0.0), true], [Vector2(20.5, 0.0), false], [Vector2(22.4, 0.0), false],
				[Vector2(16.0, -5.0), true], [Vector2(16.0, -10.0), false], [Vector2(14.0, -17.0), false], [Vector2(0.0, -14.0), false], [Vector2(-12.0, 0.0), false]]:
			_mole_reset(e)
			player.global_position = pos + Vector2(side * 16.0, 0.0)
			e._try_begin_attack(player)
			player.hp = 5
			player._invuln = 0.0
			var off: Vector2 = cs[0]
			player.global_position = pos + Vector2(side * off.x, off.y)
			e._tick_server(e._windup + 0.0001)
			if (int(player.hp) < 5) != bool(cs[1]):
				bad.append("%s %s: %s" % [side, off, "trafił" if int(player.hp) < 5 else "chybił"])
	check("Łupacz/cios: rani przy dotyku łapy, chybia w powietrzu (krok w tył, skok, nad grzbietem, za plecami)", bad.is_empty(), "; ".join(bad))
	# kierunek: na równym poziomo, do gracza wyżej w górę; zostaje do końca podparcia, także gdy cel się przesunie
	_mole_reset(e)
	player.global_position = pos + Vector2(16.0, 0.0)
	e._try_begin_attack(player)
	var flat_dir: Vector2 = e._beh.strike_dir
	_mole_reset(e)
	player.global_position = pos + Vector2(14.0, -12.0)
	e._try_begin_attack(player)
	var up_dir: Vector2 = e._beh.strike_dir
	var bits: int = e._beh.net_bits()
	player.global_position = pos + Vector2(40.0, 0.0)
	e._tick_server(e._windup + 0.0001)
	var kept: Vector2 = e._beh.strike_dir
	var info: Dictionary = e.view_info()
	e._beh.apply_net_bits(bits)
	var net: Vector2 = e._beh.view_dir
	e._beh.tick_prelude(Mole.RECOVERY + 0.01)
	check("Łupacz/cios: kierunek na równym %s, do gracza wyżej %.2f rad, stały do końca podparcia, w migawce z dokładnością %.3f rad" % [flat_dir, up_dir.angle(), absf(net.angle_to(up_dir))],
		flat_dir.is_equal_approx(Vector2.RIGHT) and up_dir.angle() < -0.3 and kept == up_dir and absf(net.angle_to(up_dir)) < 0.013
		and (info.get("strike", Vector2.ZERO) as Vector2).is_equal_approx(up_dir) and e._beh.strike_dir == Vector2.ZERO)
	# ściana i deski między łapą a graczem zatrzymują cios
	var wall := _block(pos + Vector2(10.5, -14.0), Vector2(1.0, 28.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var through: bool = e._beh._paw_hits(_at(pos + Vector2(16.0, 0.0)), Vector2.RIGHT, Mole.STRIKE_REACH)
	wall.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("Łupacz/cios: nie przechodzi przez ścianę", not through and e._beh._paw_hits(_at(pos + Vector2(16.0, 0.0)), Vector2.RIGHT, Mole.STRIKE_REACH))
	# widok: wychylenie w kierunku ciosu i wypad do ciała gracza w klatce kontaktu
	var model := preload("res://scripts/enemy3d.gd").new()
	level.add_child(model)
	if model.setup("lupacz"):
		var mid := Vector3(0.0, 5.0 * model.PX, 0.0)
		var outs: Array[float] = []
		var pitch := 0.0
		for cs in [[Vector2.RIGHT, INF], [Vector2.RIGHT, 1.0], [up_dir, INF]]:
			model._dig_shown = false
			for i in 49:
				model.motion_context({"shell": 7, "strike": cs[0], "clash_gap": cs[1], "winding": true, "windup_duration": 0.8, "windup_remaining": 0.8 * (1.0 - i / 48.0)})
				model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
			outs.append((model._tilt.transform * mid - mid).length() / model.PX)
			pitch = model._tilt.basis.get_euler().z
		check("Łupacz/cios: wypad modelu w klatce kontaktu %.1f px w pustkę, %.1f px do gracza 1 px przed bryłą, wychylenie %.2f rad" % [outs[0], outs[1], pitch],
			absf(outs[0] - Mole.STRIKE_LUNGE) < 0.1 and outs[1] > 3.0 and outs[1] < 4.5 and absf(pitch + up_dir.angle()) < 0.08)
	model.queue_free()
	e.queue_free()
	floor_body.queue_free()
	player.global_position = saved_pos
	player.hp = saved_hp
	player._invuln = 0.0
	player.velocity = Vector2.ZERO
	player.set_physics_process(true)
	await get_tree().physics_frame

func _at(feet: Vector2) -> Node2D:
	player.global_position = feet
	return player

func _mole_reset(e: CharacterBody2D) -> void:
	e._cd = 0.0
	e._windup = 0.0
	e._windup_target = null
	e.winding = false
	e._stagger = 0.0
	e.velocity = Vector2.ZERO
	e._beh.tick_prelude(10.0)

## Styk ciał (1.7.853, body_clash.gd): Łupacz staje przed stojącym graczem i bije stamtąd; biegnący gracz zatrzymuje się na pancerzu, a kto
## napiera, przeciska się; kto spadnie na grzbiet, zsuwa się z niego. Prawdziwy ruch obu stron (klawiatura, `move_and_slide`).
func _test_mole_clash() -> void:
	var pos := Vector2(FAR_X + 28800.0, -7200.0)
	var floor_body := _floor(pos.x - 260.0, pos.x + 260.0, pos.y)
	var saved_pos := player.global_position
	var saved_hp := int(player.hp)
	player.hp = 5
	player.velocity = Vector2.ZERO
	var e := _spawn("lupacz", pos)
	e._beh.roll_on = false
	# 1. Łupacz dochodzi do stojącego gracza
	player.global_position = pos + Vector2(60.0, 0.0)
	player._invuln = 100.0
	player.set_physics_process(true)
	e._lead_at(player.global_position)
	e.wake("test")
	var gap := INF
	var swings := 0
	for i in 420:
		await get_tree().physics_frame
		player._invuln = 100.0
		gap = minf(gap, float(e._beh._clash_hit()[0]))
		if e.visual_attack_seq > swings:
			swings = e.visual_attack_seq
		if swings >= 2:
			break
	check("Łupacz/kolizja: staje przed graczem (najmniejszy odstęp %.1f px) i stamtąd bije (%d ciosy)" % [gap, swings], gap > -0.6 and swings >= 2)
	# 2. gracz biegnie na śpiącego
	e.set_physics_process(false)
	e._windup = 0.0
	e.winding = false
	e.global_position = pos
	player.global_position = pos + Vector2(-70.0, 0.0)
	player.velocity = Vector2.ZERO
	var deep := INF
	var stop_t := 0.0
	var t := 0.0
	var passed := -1.0
	Input.action_press("move_right")
	while t < 4.0 and passed < 0.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		var g := float(e._beh._clash_hit()[0])
		if player.global_position.x < pos.x - 12.0:
			if stop_t < 0.2:
				deep = minf(deep, g)                         # potem napierający zaczyna się przeciskać (player.gd CLASH_PRESS)
			if g < 1.0:
				stop_t += get_physics_process_delta_time()
		if player.global_position.x > pos.x + 16.0:
			passed = t
	Input.action_release("move_right")
	check("Łupacz/kolizja: biegnący gracz zatrzymuje się na pancerzu (%.2f s, odstęp %.1f px), napierający przeciska się (%.2f s)" % [stop_t, deep, passed],
		stop_t > 0.2 and deep > -0.6 and passed > 0.0)
	# 3. gracz spada na grzbiet
	player.global_position = pos + Vector2(2.0, -50.0)
	player.velocity = Vector2.ZERO
	var rode := 0
	for i in 150:
		await get_tree().physics_frame
		if player._on_shell:
			rode += 1
	var away := absf(player.global_position.x - pos.x)
	check("Łupacz/kolizja: gracz, który spadł na grzbiet (%d tików na pancerzu), zsuwa się obok (%.0f px) i staje na ziemi" % [rode, away],
		rode > 3 and away > 12.0 and player.is_on_floor() and absf(player.global_position.y - pos.y) < 1.0)
	e.queue_free()
	floor_body.queue_free()
	player.global_position = saved_pos
	player.hp = saved_hp
	player._invuln = 0.0
	player.velocity = Vector2.ZERO
	await get_tree().physics_frame

## Skorupa Łupacza (1.7.681): trzy płyty łupka zjadają kule (×0,3 dla płyty, nic dla ciała), płyta od strony strzelca, rozbita odsłania
## tercję ciała, brzuch przy zapowiedzi ciosu ×1,5, kilof rozbija płytę jednym ciosem, wybuch zrywa wszystkie, ogień przechodzi,
## restart przywraca skorupę, maska płyt w migawce. Seria z M-83 w przód: magazynek nie wystarcza.
func _test_mole_shell() -> void:
	var Mole: GDScript = EnemyDefs.Mole
	var pos := Vector2(FAR_X + 29000.0, -7200.0)
	var floor_body := _floor(pos.x - 60.0, pos.x + 60.0, pos.y)
	var e := _spawn("lupacz", pos)
	e.set_physics_process(false)
	e.active = true
	e._facing = 1.0
	var beh = e._beh
	var shooter := int(player.player_id)
	var m83: float = Weapons.def(Weapons.M83).damage
	var front := pos + Vector2(8.0, -7.0)                     # przód ciała na wysokości grzbietu (ogień od przodu)
	var shot := func(at: Vector2, amount: float, type := "bullet", w := Weapons.M83) -> Dictionary:
		var inf := Combat.make_info(w, amount, at, Vector2.LEFT, shooter, type)
		return Combat.apply(e, inf)
	check("skorupa: płyty po stronie z punktu trafienia (przód — kark, środek, tył — zad)",
		Mole.plate_at(front, pos, 1.0) == 0 and Mole.plate_at(pos + Vector2(0, -7), pos, 1.0) == 1 and Mole.plate_at(pos + Vector2(-8, -7), pos, 1.0) == 2
		and Mole.plate_at(front, pos, -1.0) == 2)
	var hp0: float = e.hp
	var noise0: float = NoiseMgr.level
	var r1: Dictionary = shot.call(front, m83)
	check("skorupa: kula w całą płytę — ciało bez obrażeń, płyta −30%%, iskry i rykoszet o łupek (%.1f HP płyty)" % beh.plates[0],
		is_equal_approx(e.hp, hp0) and is_equal_approx(beh.plates[0], Mole.PLATE_HP - m83 * Mole.SHELL_BULLET) and int(r1.get("mat", -1)) == Arsenal.Mat.SLATE)
	check("skorupa: rykoszet hałasuje (Uwaga %.1f → %.1f)" % [noise0, NoiseMgr.level], NoiseMgr.level > noise0)
	var n := 1
	while beh.plates[0] > 0.0 and n < 60:
		shot.call(front, m83)
		n += 1
	check("skorupa: płyta karku pęka po %d kulach M-83 (60 HP ÷ 2,4 = 25), chwianie" % n, n == 25 and beh.intact() == 2 and e._stagger >= Mole.PLATE_STAGGER - 0.001)
	var r2: Dictionary = shot.call(front, m83)
	check("skorupa: rozbita płyta odsłania kark — pełne obrażenia kuli (%.1f)" % float(r2.get("dealt", 0.0)), is_equal_approx(float(r2.get("dealt", 0.0)), m83) and int(r2.get("mat", -1)) != Arsenal.Mat.SLATE)
	var mag: int = Weapons.def(Weapons.M83).mag
	var kills_at := n + int(ceil((hp0 - m83) / m83)) + 1
	check("skorupa: seria M-83 w przód potrzebuje %d kul — więcej niż magazynek (%d), dziś 9" % [kills_at, mag], kills_at > mag)
	# brzuch przy zapowiedzi ciosu
	e.hp = hp0
	e._windup = 0.5
	e._windup_duration = 0.8
	var r3: Dictionary = shot.call(pos + Vector2(0.0, -16.0), m83)
	check("skorupa: brzuch uniesiony do ciosu bierze ×1,5 i krytyk (%.1f)" % float(r3.get("dealt", 0.0)), is_equal_approx(float(r3.get("dealt", 0.0)), m83 * Mole.BELLY_MULT) and bool(r3.get("crit", false)))
	var low: Dictionary = shot.call(pos + Vector2(0.0, -7.0), m83)
	check("skorupa: przy zamachu kula w środkową płytę dalej odbita", is_equal_approx(float(low.get("dealt", -1.0)), 0.0))
	e._windup = 0.0
	# kilof i maczeta
	var pick: float = Weapons.def(Weapons.KILOF).damage
	var p1: float = beh.plates[1]
	shot.call(pos + Vector2(0.0, -7.0), 20.0, "melee", Weapons.MACZETA)
	check("skorupa: maczeta tylko rysuje płytę (−%.1f)" % (p1 - beh.plates[1]), is_equal_approx(p1 - beh.plates[1], 20.0 * Mole.SHELL_BULLET))
	var hp1: float = e.hp
	shot.call(pos + Vector2(0.0, -7.0), pick, "melee", Weapons.KILOF)
	check("skorupa: kilof łupie płytę jednym ciosem, ciało całe", beh.plates[1] <= 0.0 and is_equal_approx(e.hp, hp1) and beh.intact() == 1)
	# ogień przechodzi
	var hp2: float = e.hp
	shot.call(pos + Vector2(-8.0, -7.0), 6.0, "fire")
	check("skorupa: ogień przechodzi przez płytę zadu", e.hp < hp2 and beh.plates[2] > 0.0)
	# migawka
	check("skorupa: maska płyt w migawce (%d)" % beh.net_bits(), beh.net_bits() == 4)
	beh._lost_at = [-999, -999, -999]                      # płyty pękły dawno, a nie przed chwilą (`LOST_FRAMES`)
	beh.apply_net_bits(7)
	check("skorupa: klient odtwarza płyty z migawki", beh.intact() == 3)
	beh.apply_net_bits(4)
	# wybuch: zrywa wszystko, ciało połowę
	e.hp = hp0
	var r4: Dictionary = shot.call(pos + Vector2(0.0, -6.0), 40.0, "blast")
	check("skorupa: wybuch zrywa ostatnią płytę, ciało dostaje połowę (%.1f)" % float(r4.get("dealt", 0.0)), beh.intact() == 0 and is_equal_approx(float(r4.get("dealt", 0.0)), 20.0))
	check("skorupa: rozbity zad tłucze lampę benzynową — grzbiet płonie (%.1f s)" % float(e._burn), float(e._burn) > 0.0)
	e._burn = 0.0
	beh.fx("ore")                                           # komunikat o urobku z płyty (u każdego peera) — bez błędu
	check("skorupa: łup bez nabojów i baterii z trupa", float(EnemyDefs.DEFS["lupacz"].get("ammo", 0.0)) == 0.0 and float(EnemyDefs.DEFS["lupacz"].get("battery", 0.0)) == 0.0)
	var r5: Dictionary = shot.call(pos + Vector2(0.0, -6.0), 10.0, "blast")
	check("skorupa: bez płyt wybuch w pełni", is_equal_approx(float(r5.get("dealt", 0.0)), 10.0))
	beh.reset()
	check("skorupa: restart przywraca trzy płyty", beh.intact() == 3 and beh.net_bits() & 0xFFFF == 7)
	# model 3D ze skorupą (1.7.682): trzy powierzchnie płyt; rozbita płyta (bit maski zgaszony) — surowe ciało (`raw`)
	var model := preload("res://scripts/enemy3d.gd").new()
	level.add_child(model)
	if model.setup("lupacz"):
		model.motion_context({"shell": 5, "grounded": true})
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		var raws: Array = []
		for i in 3:
			raws.append(float((model._plate_mats.get(i, ShaderMaterial.new()) as ShaderMaterial).get_shader_parameter("raw_amt")))
		check("skorupa: model ma trzy powierzchnie płyt, rozbita środkowa jako surowe ciało (%s)" % str(raws),
			model._plate_mats.size() == 3 and raws == [0.0, 1.0, 0.0])
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check("skorupa: lampa na zadzie świeci przy całej płycie zadu", model._back_lamp != null and model._back_lamp.visible)
		model.motion_context({"shell": 3, "grounded": true})
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check("skorupa: rozbity zad — lampa dogasa, nie znika w jednej klatce", model._back_lamp != null and model._back_lamp.visible)
		check("skorupa: klosz znika razem z odpadłą bryłą, nie wisi w powietrzu", not model._back_glow.visible)
		var lamp_run := func(anim: String, shell: int) -> Array:      # [s do zgaśnięcia, największy skok energii na klatkę 60 Hz jako część pełnej]
			var last: float = model._back_lamp.light_energy
			var jump := 0.0
			var steps := 0
			while model._back_lamp.visible and steps < 180:
				model.motion_context({"shell": shell, "grounded": true})
				model.pose(1.0 / 60.0, anim, false, Color.WHITE)
				jump = maxf(jump, absf(model._back_lamp.light_energy - last))
				last = model._back_lamp.light_energy
				steps += 1
			return [steps / 60.0, jump / model.BACK_LAMP_ENERGY]
		var sil_lit := float((model._mats[0] as ShaderMaterial).get_shader_parameter("sil"))
		var broke: Array = lamp_run.call("idle", 3)
		check("skorupa: rozbity zad — lampa gaśnie przez %.2f s bez skoków (największy %.2f)" % broke, broke[0] >= 0.6 and broke[0] < 1.5 and broke[1] < 0.25)
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check("skorupa: bez lampy ciało ma słabe światło własne (%.2f, z lampą %.2f)" % [float((model._mats[0] as ShaderMaterial).get_shader_parameter("sil")), sil_lit],
			float((model._mats[0] as ShaderMaterial).get_shader_parameter("sil")) > 0.15 and sil_lit < 0.1)
		model.motion_context({"shell": 7, "grounded": true})
		for i in 40:
			model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check("skorupa: odrośnięty zad — lampa znów świeci, ciało bez światła własnego", model._back_level == 1.0
			and float((model._mats[0] as ShaderMaterial).get_shader_parameter("sil")) < 0.1)
		model.die()
		var died: Array = lamp_run.call("death", 7)
		check("skorupa: po śmierci lampa gaśnie przez %.2f s bez skoków (największy %.2f)" % died, died[0] >= 0.6 and died[0] < 1.5 and died[1] < 0.25)
		check("skorupa: zwłoki z całą lampą nie rozświetlają się po jej zgaśnięciu (%.2f)" % float((model._mats[0] as ShaderMaterial).get_shader_parameter("sil")),
			float((model._mats[0] as ShaderMaterial).get_shader_parameter("sil")) < 0.1)
		model.revive()
		model.motion_context({"shell": 7, "grounded": true, "sp": Mole.SP_BELLY})
		for i in 30:
			model.motion_context({"shell": 7, "grounded": true, "sp": Mole.SP_BELLY})
			model.pose(1.0 / 60.0, "special", false, Color.WHITE, 0.0, 1, true, 0.0, Mole.SP_BELLY)
		var belly_e: float = model._back_lamp.light_energy
		check("skorupa: na grzbiecie lampa oświetla brzuch (energia %.2f, sil %.2f)" % [belly_e, float((model._mats[0] as ShaderMaterial).get_shader_parameter("sil"))],
			model._back_up > 0.9 and float((model._mats[0] as ShaderMaterial).get_shader_parameter("sil")) > 0.15)
		model.die()
		var peak := 0.0                                                # zabity na grzbiecie: lampa tylko słabnie, bez drugiego rozbłysku
		var dim := INF
		for i in 90:
			model.motion_context({"shell": 7, "grounded": true})
			model.pose(1.0 / 60.0, "death", false, Color.WHITE)
			dim = minf(dim, model._back_lamp.light_energy)
			peak = maxf(peak, model._back_lamp.light_energy - dim)
		check("skorupa: zabity na grzbiecie — bez drugiego rozbłysku (najwyżej +%.2f)" % peak, peak < 0.2 * model.BACK_LAMP_ENERGY and not model._back_lamp.visible)
		model.revive()
		model.motion_context({"shell": 3, "grounded": true})
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		model.burrow_gone()
		model._back_level = 0.75
		model.burrow_gone()
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check("skorupa: wynurza się ze zgaszoną rozbitą lampą", not model._back_lamp.visible)
		model.revive()
		model.motion_context({"shell": 7, "grounded": true})
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		check("skorupa: restart misji — lampa świeci od pierwszej klatki", model._back_level == 1.0)
		var turned: Array = []                                        # spod ziemi (chwyt, wynurzenie) wychodzi od razu przodem, także gdy zanurzał się tyłem do ofiary
		for flip in [true, false]:
			for i in 40:
				model.pose(1.0 / 60.0, "idle", not flip, Color.WHITE)
			while model.burrow_sink(1.0 / 60.0):
				pass
			model.motion_context({"shell": 7, "grounded": true})
			model.pose(1.0 / 60.0, "idle", flip, Color.WHITE)
			turned.append(model._face)
		check("skorupa: spod ziemi od pierwszej klatki przodem do ofiary (%s)" % str(turned), turned == [-1.0, 1.0])
		var late := preload("res://scripts/enemy3d.gd").new()          # dołączający: rozbita płyta przyszła z pierwszym stanem
		level.add_child(late)
		if late.setup("lupacz"):
			late.motion_context({"shell": 3, "grounded": true})
			late.pose(1.0 / 60.0, "idle", false, Color.WHITE)
			check("skorupa: dołączający widzi rozbitą lampę zgaszoną od razu", not late._back_lamp.visible)
		late.queue_free()
		model.motion_context({"shell": 7, "grounded": true})
		check("skorupa: restart — wszystkie płyty znów z łupka", float((model._plate_mats[1] as ShaderMaterial).get_shader_parameter("raw_amt")) == 0.0)
	else:
		check("skorupa: model Łupacza się buduje", false)
	model.queue_free()
	var kept: Array = beh.plates.duplicate()
	beh.plates[2] = 0.0
	var joined: Dictionary = Director.roamer_state(e)
	beh.plates = kept
	check("skorupa: dołączający dostaje stan płyt razem z wrogiem (bity %d)" % (int(joined.get("beh_bits", -1)) & 7), int(joined.get("beh_bits", -1)) & 7 == 3)
	# efekty: zanurzenie gasi ogień na ciele, pył i okruchy w ciemnym kolorze skały (jasny świecił w ciemności)
	var was_view: Node = Vfx.view3d
	var spy := MoleSpy.new()
	add_child(spy)
	Vfx.view3d = spy
	beh.fx("under")
	beh.fx("gwarn:%d:%d:0" % [roundi(pos.x), roundi(pos.y)])
	beh.fx("grab")
	beh.rock_dust(pos, 1.0)
	e._crash_fx()
	var sunk: bool = spy.put_out == [e]
	var glow: float = spy.brightest
	var clouds: int = spy.bursts
	spy.put_out.clear()
	Vfx.burning(e, 3.0)
	var burnt: bool = e.has_node("_BurnLight")
	beh.reset()
	var reset_out: bool = burnt and not e.has_node("_BurnLight") and spy.put_out == [e]
	Vfx.burning(e, 3.0)
	e._die()
	var died_out: bool = not e.has_node("_BurnLight") and spy.put_out == [e, e]
	var far := _spawn("lupacz", pos + Vector2(40.0, 0.0))            # u klienta: śmierć przychodzi stanem z serwera, bez `_die`
	far.set_physics_process(false)
	far._sync(far.global_position, 72.0, true, true, false)
	Vfx.burning(far, 3.0)
	var far_burnt: bool = far.has_node("_BurnLight")
	far._sync(far.global_position, 0.0, true, false, false)
	check("skorupa: u klienta śmierć też od razu gasi ogień i jego światło", far_burnt and not far.alive and not far.has_node("_BurnLight") and spy.put_out == [e, e, far])
	far.queue_free()
	Vfx.view3d = was_view
	check("skorupa: zanurzenie gasi ogień na ciele", sunk)
	check("skorupa: śmierć i restart od razu gaszą ogień razem ze światłem (także poza kadrem)", reset_out and died_out)
	check("skorupa: pył i okruchy w kolorze skały (najjaśniejszy %.2f z %d)" % [glow, clouds], clouds >= 4 and glow < 0.2)
	spy.queue_free()
	e.queue_free()
	floor_body.queue_free()
	await get_tree().physics_frame

## Rozbite płyty naprawdę odpadają (raport Lupacz-AAA etap 2b): bryła znika w kilku klatkach, zostaje odarty grzbiet, odrasta powoli, a pierwszy stan
## (dołączający), wyjście spod ziemi i restart pokazują od razu właściwy kształt. Reszta ciała i kształt przy całych płytach bez zmian.
func _test_mole_break() -> void:
	var model := preload("res://scripts/enemy3d.gd").new()
	level.add_child(model)
	if not model.setup("lupacz") or model._breaks.size() != 8:
		check("odpadanie: model ma siedem kształtów grzbietu", false)
		model.queue_free()
		return
	var mesh: MeshInstance3D = model._mesh
	var shown := func() -> Dictionary:                              # maska → udział kształtu
		var out := {}
		for m in range(1, 8):
			var w: float = mesh.get_blend_shape_value(model._breaks[m])
			if w > 0.001:
				out[m] = snappedf(w, 0.01)
		return out
	var st := {"shell": 7, "grounded": true, "washes": 0, "hit_seq": 0, "hit_zone": 0, "hit_at": Vector2.ZERO, "hp_frac": 1.0, "alive": true}
	var run := func(shell: int, frames: int) -> Dictionary:
		st["shell"] = shell
		for i in frames:
			model.motion_context(st)
			model.pose(1.0 / 60.0, "special" if st.has("sp") and int(st["sp"]) != 0 else "idle", false, Color.WHITE, 0.0, 1, true, 0.0, int(st.get("sp", 0)))
		return shown.call()
	var whole: Dictionary = run.call(7, 2)
	var one: Dictionary = run.call(5, 8)                             # środek odpada: 0,07 s, z zapasem 8 klatek
	var sum_max := 0.0
	st["shell"] = 1                                                  # i zad: jeden kształt przechodzi w drugi, nigdy suma ponad 1
	for i in 8:
		model.motion_context(st)
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		var sum := 0.0
		for w: float in (shown.call() as Dictionary).values():
			sum += w
		sum_max = maxf(sum_max, sum)
	var two: Dictionary = shown.call()
	check("odpadanie: przy całych płytach żadnego kształtu, po rozbiciu od razu właściwy (%s, %s, %s)" % [whole, one, two],
		whole.is_empty() and one == {2: 1.0} and two == {6: 1.0} and sum_max < 1.02)
	var early: Dictionary = run.call(7, 6)
	var late: Dictionary = run.call(7, 40)
	check("odpadanie: płyta odrasta powoli, na koniec grzbiet cały (%s → %s)" % [early, late], early.has(6) and float(early[6]) > 0.6 and late.is_empty())
	model.burrow_gone()
	var out: Dictionary = run.call(3, 1)
	model.burrow_gone()
	check("odpadanie: wynurza się od razu z właściwym grzbietem (%s)" % out, out == {4: 1.0})
	# próbki ran i otoczka zwłok idą za kształtem: odarty grzbiet jest niższy, a przy całych płytach nic się nie zmienia
	run.call(7, 1)
	var data: Dictionary = model._wound_data()
	var top := func() -> float:
		var y := -INF
		for bind: Array in model._skin_binds(data):
			for p: Vector3 in bind[2]:
				y = maxf(y, (model._sk.get_bone_global_rest(int(bind[0])) * p).y)
		return y
	var y_full: float = top.call()
	# szwy: bliźniaki z tego samego miejsca (szew UV, granica płyty i ciała) idą razem w każdym kształcie, więc przy całej sąsiadce nie ma szpary
	var ats: Array = data["ats"]
	var first := {}
	var gap := 0.0
	var twins := 0
	for v in (ats[0] as PackedVector3Array).size():
		var key := Vector3i((ats[0][v] as Vector3) * 100000.0)
		if not first.has(key):
			first[key] = v
			continue
		twins += 1
		for m in range(1, 8):
			gap = maxf(gap, (ats[m][v] as Vector3).distance_to(ats[m][first[key]]))
	check("odpadanie: brak szpar między bryłą a grzbietem w siedmiu kształtach (%.2f mm, %d par)" % [gap * 1000.0, twins], twins > 1000 and gap <= 0.001)
	# sąsiadka cała zostaje w całości, a skóra przy niej nie zwisa płachtą
	var moved := 0.0
	var sheet := 0.0
	var arrays := []
	var from := 0
	for s in mesh.mesh.get_surface_count():
		var arr: Array = mesh.mesh.surface_get_arrays(s)
		var plate := String(mesh.mesh.surface_get_material(s).resource_name).trim_prefix("Plate") if mesh.mesh.surface_get_material(s) != null else ""
		var size: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		arrays.append([from, arr[Mesh.ARRAY_INDEX], int(plate) if plate.is_valid_int() else -1, size])
		from += size
	for m in range(1, 8):
		for part: Array in arrays:
			if int(part[2]) >= 0 and m & (1 << int(part[2])) == 0:
				for v in range(int(part[0]), int(part[0]) + int(part[3]), 3):
					moved = maxf(moved, (ats[m][v] as Vector3).distance_to(ats[0][v]))
			var idx: PackedInt32Array = part[1]
			for t in range(0, idx.size(), 3):
				for k in 3:
					var a: int = int(part[0]) + idx[t + k]
					var b: int = int(part[0]) + idx[t + (k + 1) % 3]
					var now := (ats[m][a] as Vector3).distance_to(ats[m][b])
					if now > sheet and now > 2.0 * (ats[0][a] as Vector3).distance_to(ats[0][b]):
						sheet = now
	check("odpadanie: cała sąsiadka się nie rusza, a najdłuższa naciągnięta krawędź jest krótka (%.1f mm, %.2f m)" % [moved * 1000.0, sheet],
		arrays.size() == 4 and moved < 0.001 and sheet > 0.0 and sheet < 0.21)
	run.call(0, 1)
	var y_bare: float = top.call()
	check("odpadanie: kula w odarty grzbiet trafia w mięso, nie w powietrze po płycie (%.2f → %.2f)" % [y_full, y_bare], y_bare < y_full - 0.2)
	# mięso widać dopiero, gdy bryła się zapadła, a ściana całej sąsiadki zostaje kamieniem
	var raw := func(i: int) -> float: return float((model._plate_mats[i] as ShaderMaterial).get_shader_parameter("raw_amt"))
	model.burrow_gone()
	run.call(7, 1)
	run.call(3, 1)
	var raw_early: float = raw.call(2)
	run.call(3, 6)
	var side: Vector2 = (model._plate_mats[2] as ShaderMaterial).get_shader_parameter("raw_side")
	check("odpadanie: kamień nie robi się czerwony, zanim odpadnie (%.2f → %.2f, ściana %s)" % [raw_early, raw.call(2), side], raw_early < 0.05 and raw.call(2) == 1.0 and side == Vector2(1.0, 0.0))
	# ogień po lampie pali się na odartym zadzie
	var fire: float = model.to_local(model.back_point()).y
	model.burrow_gone()
	run.call(7, 1)
	var lamp: float = model.to_local(model.back_point()).y
	check("odpadanie: ogień schodzi na odarty zad (%.2f → %.2f m)" % [lamp, fire], fire < lamp - 0.12 * model._scale and fire > 0.35 * model._scale)
	# restart misji: żywy ma cały pancerz od pierwszej klatki, martwy też
	run.call(0, 8)
	st["washes"] = 1
	var alive_again: Dictionary = run.call(7, 1)
	check("odpadanie: restart — żywy od razu z całym pancerzem i kamieniem (%s)" % alive_again, alive_again.is_empty() and raw.call(0) == 0.0 and raw.call(2) == 0.0 and model._back_glow.visible)
	run.call(0, 8)
	# rana na mięsie idzie za skórą, gdy odpadnie sąsiadka
	model.burrow_gone()
	run.call(6, 1)
	model._clear_pins()
	var v_wall := -1
	for v in range(0, (ats[0] as PackedVector3Array).size(), 5):
		if (ats[1][v] as Vector3).distance_to(ats[3][v]) > 0.12 and (ats[1][v] as Vector3).distance_to(ats[0][v]) > 0.05:
			v_wall = v
			break
	var bone := -1
	for bind: Array in data["binds"]:
		if (bind[7] as PackedInt32Array).has(v_wall):
			bone = int(bind[0])
	if bone < 0:
		for bind: Array in data["binds"]:
			if model._sk.get_bone_name(int(bind[0])) == "Chest":
				bone = int(bind[0])
	var bind_tr: Transform3D = data["bind_of"][bone]
	model._pins._list.append({"bone": bone, "at": bind_tr * (ats[1][v_wall] as Vector3), "down": Vector3.DOWN, "out": Vector3.BACK, "r": 0.1, "r0": 0.1, "k": 1.0, "run": 0.0, "to": 0.0, "v": v_wall, "bind": bind_tr.basis})
	run.call(4, 8)
	var slid: float = ((model._pins._list[0] as Dictionary)["at"] as Vector3).distance_to(bind_tr * (ats[3][v_wall] as Vector3)) if model._pins.count() == 1 else INF
	check("odpadanie: rana przy sąsiadce schodzi ze skórą, gdy i ona odpadnie (%.3f m od skóry)" % slid, v_wall >= 0 and slid < 0.001)
	run.call(6, 1)
	check("odpadanie: rana znika, gdy w jej miejscu odrośnie kamień (ran: %d), a ściana sąsiadki nie krwawi" % model._pins.count(),
		model._pins.count() == 0 and (model._plate_mats[1] as ShaderMaterial).shader.code.contains("raw / raw_amt"))
	model._clear_pins()
	# otoczka: odarty na grzbiecie i zwłoki leżą na sobie, a nie na płytach, których już nie ma
	var lowest := func() -> float:                                  # najniższy z wierzchołków skóry (co 5.) nad podłogą
		var y := INF
		var to: Transform3D = model.global_transform.affine_inverse() * model._sk.global_transform
		for row: Array in model._skin_binds(data):
			for p: Vector3 in to * model._sk.get_bone_global_pose(int(row[0])) * (row[2] as PackedVector3Array):
				y = minf(y, p.y)
		return y
	st["sp"] = EnemyDefs.Mole.SP_BELLY
	run.call(0, 40)
	var on_back: float = lowest.call()
	var flipped: bool = model._tilt.basis.y.y < -0.8
	st["sp"] = 0
	run.call(0, 20)
	var burst := st.duplicate()                                     # wybuch: płyty pękają w tej samej chwili co śmierć
	model.burrow_gone()
	run.call(7, 1)
	burst["shell"] = 0
	burst["alive"] = false
	model.plates_now(burst)
	model.die(1.0)
	var fitted: int = model._hull_mask
	for i in 200:
		model.motion_context(burst)
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var corpse: float = lowest.call()
	check("odpadanie: bez płyt leży na grzbiecie i na zwłokach skóra dotyka podłogi (%.3f, %.3f m)" % [on_back, corpse], fitted == 7 and flipped and absf(on_back) < 0.05 and absf(corpse) < 0.05)
	model.revive()
	st["shell"] = 7
	check("odpadanie: wskrzeszony od razu cały (%s, otoczka %d)" % [run.call(7, 1), model._hull_mask], (shown.call() as Dictionary).is_empty() and model._hull_mask == 0)
	model.queue_free()
	# klient: starszy stan nie przywraca płyty, która właśnie pękła
	var c := _spawn("lupacz", Vector2(FAR_X + 29000.0, -7200.0))
	c.set_physics_process(false)
	await get_tree().physics_frame
	var bits: int = c._beh.net_bits()
	c._beh.fx("plate1")
	c._beh.apply_net_bits(bits)
	var held: bool = c._beh.plates[1] <= 0.0 and c._beh.plates[0] > 0.0
	for i in 20:
		await get_tree().physics_frame
	c._beh.apply_net_bits(bits)
	check("odpadanie: spóźniony stan z sieci nie wskrzesza na chwilę pękniętej płyty", held and c._beh.plates[1] > 0.0)
	c.queue_free()
	st["sp"] = 0
	st["shell"] = 0
	var late_model := preload("res://scripts/enemy3d.gd").new()
	level.add_child(late_model)
	late_model.setup("lupacz")
	late_model.motion_context(st)
	late_model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	check("odpadanie: dołączający od razu widzi odarty grzbiet", late_model._mesh.get_blend_shape_value(late_model._breaks[7]) == 1.0)
	late_model.queue_free()
	await get_tree().physics_frame

## Trafienia i rany Łupacza (raport Lupacz-AAA etap 2): płyta, ciało i miękkie miejsce dają trzy różne materiały i strefy; rana tylko w ciele albo na mięsie
## po rozbitej płycie, na całej płycie odprysk; odrośnięta płyta zabiera swoje rany, restart zmywa wszystko także żywemu; klient krwawi raz na trafienie.
func _test_mole_wounds() -> void:
	var pos := Vector2(FAR_X + 30000.0, -7200.0)
	var floor_body := _floor(pos.x - 60.0, pos.x + 60.0, pos.y)
	var e := _spawn("lupacz", pos)
	e.set_physics_process(false)
	e.active = true
	e._facing = 1.0
	var beh = e._beh
	var shooter := int(player.player_id)
	var shot := func(at: Vector2, amount: float, type := "bullet") -> int:
		return int(Combat.apply(e, Combat.make_info(Weapons.M83, amount, at, Vector2.LEFT, shooter, type)).get("mat", -1))
	var front := pos + Vector2(8.0, -7.0)
	e._flash = 0.0
	var m_plate: int = shot.call(front, 5.0)
	var z_plate: int = e.hit_zone
	var f_plate: float = e._flash
	await get_tree().physics_frame
	beh.plates = PackedFloat32Array([0.0, 60.0, 60.0])
	var m_body: int = shot.call(front, 5.0)
	var z_body: int = e.hit_zone
	await get_tree().physics_frame
	e._windup = 0.1
	e.winding = true
	var m_soft: int = shot.call(pos + Vector2(4.0, -15.0), 5.0)
	var z_soft: int = e.hit_zone
	e._windup = 0.0
	e.winding = false
	check("rany Łupacza: płyta, ciało i miękkie miejsce mają osobny materiał i strefę (%s, %s)" % [[m_plate, m_body, m_soft], [z_plate, z_body, z_soft]],
		m_plate == Arsenal.Mat.SLATE and m_body == Arsenal.Mat.FLESH and m_soft == Arsenal.Mat.SOFT
		and z_plate & 24 == e.HIT_PLATE and z_body & 24 == 0 and z_soft & 24 == e.HIT_BELLY)
	check("rany Łupacza: kula w płytę nie daje błysku ran", f_plate == 0.0)
	await get_tree().physics_frame
	# śrut: ta sama klatka, płyta i ciało — liczy się ciało, w obu kolejnościach
	beh.plates = PackedFloat32Array([0.0, 60.0, 60.0])
	var mixed: Array = []
	for order in [[front, pos + Vector2(-8.0, -7.0)], [pos + Vector2(-8.0, -7.0), front]]:
		for at: Vector2 in order:
			shot.call(at, 1.0)
		mixed.append([e.hit_zone & 24, e.hit_at.x > 0.0])
		await get_tree().physics_frame
	check("rany Łupacza: śrut w płytę i w ciało naraz to rana w ciele (%s)" % str(mixed), mixed == [[0, true], [0, true]])
	# model
	var model := preload("res://scripts/enemy3d.gd").new()
	level.add_child(model)
	model.global_position = Vector3(0.0, 0.0, 0.0)
	if not model.setup("lupacz"):
		check("rany Łupacza: model się buduje", false)
		return
	var seq := [0]
	var st := {"shell": 7, "grounded": true, "washes": 0, "hit_seq": 0, "hit_zone": 0, "hit_at": Vector2.ZERO, "hp_frac": 1.0, "alive": true}
	var feed := func(at: Vector2, zone: int) -> void:
		seq[0] += 1
		st.merge({"hit_seq": seq[0], "hit_zone": zone, "hit_at": at}, true)
		model.motion_context(st)
		model.track_hits(st)
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	for i in 30:
		model.motion_context(st)
		model.track_hits(st)
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var back := [Vector2(6.0, -9.0), Vector2(0.0, -10.0), Vector2(-5.0, -9.0)]
	for at: Vector2 in back:
		feed.call(at, 8)
	var chip_n: int = model._mole.chips.size()
	var hit_plates: Array = model._mole.chips.map(func(c: Dictionary) -> int: return int(c["plate"]))
	var want: Array = back.map(func(at: Vector2) -> int: return EnemyDefs.Mole.plate_at(at, Vector2.ZERO, model._face))
	check("rany Łupacza: kule w całe płyty — odprysk na tej płycie, którą trafiono (%s, ma być %s), zero ran" % [str(hit_plates), str(want)], hit_plates == want and chip_n == 3 and model._pins.count() == 0)
	var on := {}
	for c: Dictionary in model._mole.chips:
		on[int(c["plate"])] = true
	st["shell"] = 7 & ~(1 << int(on.keys()[0]))
	model.motion_context(st)
	check("rany Łupacza: pęknięta płyta traci swoje odpryski", model._mole.chips.all(func(c: Dictionary) -> bool: return int(c["plate"]) != int(on.keys()[0])))
	# rana przy całych płytach idzie w ciało (powierzchnia 0), a w odsłonięte mięso — na płytę
	st["shell"] = 7
	model.motion_context(st)
	for at: Vector2 in back:
		feed.call(at, 0)
	var stone: int = model._pins._list.filter(func(w: Dictionary) -> bool: return w.has("plate")).size()
	var dry := true
	for i in model._plate_mats:
		dry = dry and int((model._plate_mats[i] as ShaderMaterial).get_shader_parameter("pin_n")) == 0
	check("rany Łupacza: przy całych płytach rany są w ciele (%d), żadna na kamieniu, płyty bez krwi" % model._pins.count(), model._pins.count() >= 1 and stone == 0 and dry)
	st["shell"] = 3
	for i in 90:
		model.motion_context(st)
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var dark: bool = not model._back_lamp.visible
	st["shell"] = 7
	st["washes"] = 1
	model.motion_context(st)
	model.track_hits(st)
	model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	check("rany Łupacza: restart misji od razu zapala lampę żywemu", dark and model._back_level == 1.0)
	check("rany Łupacza: restart misji zmywa rany i odpryski żywemu", model._pins.count() == 0 and model._mole.chips.is_empty())
	st["shell"] = 0
	model.motion_context(st)
	for at: Vector2 in back:
		feed.call(at, 0)
	var flesh: Array = model._pins._list.filter(func(w: Dictionary) -> bool: return w.has("plate"))
	var all_n: int = model._pins.count()
	var r_full := float(((model._wound_mats[0] as ShaderMaterial).get_shader_parameter("pin_at") as Array)[0].w) if model._wound_mats.size() > 0 else 0.0
	st["hp_frac"] = 0.1
	model.track_hits(st)
	model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var r_low := float(((model._wound_mats[0] as ShaderMaterial).get_shader_parameter("pin_at") as Array)[0].w)
	check("rany Łupacza: mięso po rozbitych płytach ma rany (%d z %d), przy małym zdrowiu większe (%.3f → %.3f m)" % [flesh.size(), all_n, r_full, r_low], flesh.size() >= 1 and r_low > r_full * 1.2)
	check("rany Łupacza: ranny dyszy i zwiesza łeb", model.low_hp > 0.9)
	st["shell"] = 7
	model.motion_context(st)
	check("rany Łupacza: odrośnięte płyty zabierają swoje rany (%d → %d)" % [all_n, model._pins.count()], model._pins.count() == all_n - flesh.size())
	model._clear_pins()
	st["hp_frac"] = 1.0
	var bones := func() -> Array: return model._pins._list.map(func(w: Dictionary) -> String: return model._sk.get_bone_name(int(w["bone"])))
	feed.call(Vector2(9.0, -10.0), 16)               # po uniku: wychylony łeb, bez zamachu
	var face: Array = bones.call()
	check("rany Łupacza: strzał w wychylony łeb zostawia ranę na łbie %s" % str(face), face.size() == 1 and face[0] in ["Head", "Neck"])
	model._clear_pins()
	model._burrow_clip = "attack"
	feed.call(Vector2(4.0, -15.0), 16)               # zamach: kula na wysokości łba
	var gut: Array = bones.call()
	check("rany Łupacza: strzał w miękkie miejsce w zamachu zostawia ranę w tułowiu, nie na łbie ani łapie %s" % str(gut), gut.size() == 1 and gut[0] in ["Hips", "Spine", "Chest"])
	# jedyna porysowana płyta pęka: ślad znika też z materiału, a cios, który ją rozbił, nie rysuje sąsiedniej
	model._clear_pins()
	feed.call(Vector2(6.0, -9.0), 8)
	var marked := int((model._mole.chips[0] as Dictionary)["plate"]) if model._mole.chips.size() == 1 else -1
	var on_mat := int((model._plate_mats[marked] as ShaderMaterial).get_shader_parameter("chip_n")) if marked >= 0 else 0
	st["shell"] = 7 & ~(1 << maxi(marked, 0))
	feed.call(Vector2(6.0, -9.0), 8)
	var left_n := 0
	for i in model._plate_mats:
		left_n += int((model._plate_mats[i] as ShaderMaterial).get_shader_parameter("chip_n"))
	check("rany Łupacza: rozbita płyta gubi odprysk także na obrazie, sąsiednia go nie dostaje (%d, %d → %d)" % [marked, on_mat, left_n], marked >= 0 and on_mat == 1 and left_n == 0 and model._mole.chips.is_empty())
	model._mole_sp = EnemyDefs.Mole.SP_ROLL            # w kuli serwer liczy trafienie na całą płytę, choć pod kulą jest rozbita
	var in_ball: int = model._chip_plate(Vector2(6.0, -9.0))
	model._mole_sp = 0
	check("rany Łupacza: w kuli odprysk dostaje cała płyta, poza kulą rozbita go nie ma (%d)" % in_ball, in_ball >= 0 and in_ball != marked and model._chip_plate(Vector2(6.0, -9.0)) == -1)
	model._mole.chips.clear()
	st["shell"] = 7
	model.motion_context(st)
	# kula w połowie obrotu, w pierwszej klatce zamachu i leżenia: liczy się stan z tej klatki, a nie poza z poprzedniej
	model._face = -0.6 * model._face_goal
	var turning := [model._chip_plate(Vector2(6.0 * model._face_goal, -9.0)), model._chip_plate(Vector2(-6.0 * model._face_goal, -9.0))]
	model._face = model._face_goal
	check("rany Łupacza: w połowie obrotu odprysk na tej płycie, którą liczy serwer %s" % str(turning), turning == [0, 2])
	var first := []
	for now: Dictionary in [{"sp": EnemyDefs.Mole.SP_BELLY}, {"winding": true, "windup_duration": 0.79, "windup_remaining": 0.7}, {}]:
		model._clear_pins()
		model._burrow_clip = "idle"
		var hit_st := st.duplicate()
		hit_st.merge(now)
		seq[0] += 1
		hit_st.merge({"hit_seq": seq[0], "hit_zone": 16, "hit_at": Vector2(4.0, -8.0 if now.has("sp") else -15.0)}, true)
		model.motion_context(hit_st)
		model.track_hits(hit_st)
		first.append(bones.call())
	st["hit_seq"] = seq[0]
	model.motion_context(st)
	check("rany Łupacza: pierwsza klatka na grzbiecie i w zamachu — rana nie wędruje na łeb, po uniku tak %s" % str(first),
		first[0].size() == 1 and not first[0][0] in ["Head", "Neck"] and first[1].size() == 1 and first[1][0] in ["Hips", "Spine", "Chest"] and first[2].size() == 1 and first[2][0] in ["Head", "Neck"])
	# zanurzenie: rana i odprysk schodzą z ciałem pod grunt
	model._chip_plate(Vector2(6.0, -9.0))
	model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var marks := func() -> Array:
		var chip_y := INF
		for i in model._plate_mats:
			if int((model._plate_mats[i] as ShaderMaterial).get_shader_parameter("chip_n")) > 0:
				chip_y = ((model._plate_mats[i] as ShaderMaterial).get_shader_parameter("chip_at") as PackedVector4Array)[0].y
		return [float(((model._wound_mats[0] as ShaderMaterial).get_shader_parameter("pin_at") as Array)[0].y), chip_y]
	var above: Array = marks.call()
	for i in 6:
		model.burrow_sink(1.0 / 60.0)
	var under: Array = marks.call()
	model.revive()
	model._clear_pins()
	for i in 30:
		model.motion_context(st)
		model.track_hits(st)
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	check("rany Łupacza: przy zanurzeniu rana i odprysk schodzą z ciałem (%s → %s)" % [str(above), str(under)], under[0] < above[0] - 0.3 and under[1] < above[1] - 0.3)
	# śrut: płyta i brzuch w jednej klatce — pełny rozbryzg i plaśnięcie mimo rykoszetu, raz na strzał
	Vfx._soft_snd_ms = -100000
	Vfx.hit(level, pos, Vector2.LEFT, Arsenal.Mat.SLATE, false, true)
	Vfx.hit(level, pos, Vector2.LEFT, Arsenal.Mat.SOFT, false, true)
	check("rany Łupacza: śrucina w płytę nie zabiera rozbryzgu tej w brzuchu", Time.get_ticks_msec() - Vfx._soft_snd_ms < 500)
	# siła reakcji: płyta < ciało < brzuch, także na grzbiecie, gdzie zwija się wokół rany
	var swing := func(zone: int, at: Vector2, sp: int) -> float:
		for i in 60:
			model.motion_context(st)
			model.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, sp)
		seq[0] += 1
		st.merge({"hit_seq": seq[0], "hit_zone": zone, "hit_at": at}, true)
		model.track_hits(st)
		var top := 0.0
		for i in 20:
			model.motion_context(st)
			model.pose(1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, sp)
			top = maxf(top, absf(model._hr_x.y))
		return top
	var kicks := [swing.call(8, Vector2(0.0, -10.0), 0), swing.call(0, Vector2(6.0, -7.0), 0), swing.call(16, Vector2(6.0, -7.0), 0), swing.call(16, Vector2(0.0, -8.0), EnemyDefs.Mole.SP_BELLY)]
	check("rany Łupacza: płyta ledwie nim rusza, brzuch kuli go mocniej niż ciało, na grzbiecie też %s" % str(kicks), kicks[0] > 0.0 and kicks[0] < 0.5 * kicks[1] and kicks[2] > 1.4 * kicks[1] and kicks[3] > 1.4 * kicks[1])
	# para z pyska: tylko ranny, w marszu i na postoju; we śnie i zwinięty nie
	var puffs := func(hp: float, anim: String, sp: int) -> int:
		st["hp_frac"] = hp
		model.track_hits(st)
		model.take_fx()
		var n := 0
		for i in 300:
			model.motion_context(st)
			model.pose(1.0 / 60.0, anim, false, Color.WHITE, 0.0, 1, true, 0.0, sp)
			for ev: Dictionary in model.take_fx():
				n += int(String(ev["ev"]) == "breath")
		return n
	var steam := [puffs.call(1.0, "idle", 0), puffs.call(1.0, "walk", 0), puffs.call(0.3, "idle", 0), puffs.call(0.3, "walk", 0), puffs.call(0.15, "walk", 0), puffs.call(0.15, "sleep", 0), puffs.call(0.15, "idle", EnemyDefs.Mole.SP_CURL)]
	check("rany Łupacza: paruje tylko ranny, także w marszu, im słabszy, tym częściej; we śnie i w kuli nie %s" % str(steam),
		steam[0] == 0 and steam[1] == 0 and steam[2] >= 2 and steam[3] >= 2 and steam[4] > steam[3] and steam[5] == 0 and steam[6] == 0)
	var nose := func(hp: float) -> float:
		st["hp_frac"] = hp
		model.track_hits(st)
		var y := 0.0
		for i in 120:
			model.motion_context(st)
			model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
			if i >= 60:
				y += model.mouth_world().y / 60.0
		return y
	var high: float = nose.call(1.0)
	var droop: float = high - nose.call(0.1)
	check("rany Łupacza: ranny trzyma pysk niżej (o %.3f m)" % droop, droop > 0.02)
	var late := preload("res://scripts/enemy3d.gd").new()             # dołącza w środku walki: stan bez śladów po dawnych kulach
	level.add_child(late)
	late.setup("lupacz")
	var join_st := {"shell": 6, "grounded": true, "washes": 2, "hit_seq": 9, "hit_zone": 0, "hit_at": Vector2(6.0, -7.0), "hp_frac": 0.2, "alive": true}
	late.motion_context(join_st)
	late.track_hits(join_st)
	late.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	check("rany Łupacza: dołączający widzi rannego z rozbitą płytą, bez rany, odprysku i szarpnięcia z niczego",
		late._pins.count() == 0 and late._mole.chips.is_empty() and late.hit_reacts == 0 and late.low_hp > 0.5 and float((late._plate_mats[0] as ShaderMaterial).get_shader_parameter("raw_amt")) == 1.0)
	late.queue_free()
	model.queue_free()
	# klient: trafienie w ciało błyska raz, spadek zdrowia od ognia i kula w płytę — wcale
	var c := _spawn("lupacz", pos + Vector2(30.0, 0.0))
	c.set_physics_process(false)
	var was_view: Node = Vfx.view3d
	var spy := MoleSpy.new()
	add_child(spy)
	Vfx.view3d = spy
	var sync := func(hp: float, n: int, zone: int) -> Array:       # [błysk, obłoki krwi u klienta]
		c._flash = 0.0
		var b0 := spy.bursts
		c._sync(c.global_position, hp, true, true, false, 0, -1, 1.0, 0.0, 0.0, true, 7, n, 1, -1.0, zone, Vector2(4.0, -8.0))
		return [c._flash > 0.0, spy.bursts - b0]
	sync.call(72.0, 0, 0)
	var seen := [sync.call(66.0, 1, 0), sync.call(60.0, 1, 0), sync.call(60.0, 2, 8), sync.call(50.0, 3, 16)]
	check("rany Łupacza: klient błyska raz na trafienie w ciało, nie od ognia ani od kuli w płytę, i nie dubluje krwi (%s)" % str(seen), seen == [[true, 0], [false, 0], [false, 0], [true, 0]])
	spy.put_out.clear()
	c._beh.apply_net_bits(c._beh.net_bits())
	var same := spy.put_out.size()
	c._beh.apply_net_bits(c._beh.net_bits() ^ (1 << 16))
	check("rany Łupacza: restart misji gasi ogień także u klienta", same == 0 and spy.put_out == [c])
	Vfx.view3d = was_view
	spy.queue_free()
	c.queue_free()
	e.queue_free()
	floor_body.queue_free()
	await get_tree().physics_frame

## Zamiast widoku 3D: kogo zgaszono i jak jasne były obłoki pyłu i okruchów (kolor cząstek jest liniowy).
class MoleSpy extends Node:
	var rubble3d: Node = self                       # część widoku od brył (`mirror_chunk`)
	var put_out: Array = []
	var bursts := 0
	var brightest := 0.0
	func mirror_extinguish(host: Node2D) -> void: put_out.append(host)
	func mirror_burning(_host: Node2D, _seconds: float) -> void: pass
	func mirror_blood(_a: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null, _e: Variant = null) -> void: pass
	func spawn_burst(_at: Vector2, cfg: Dictionary) -> void:
		bursts += 1
		brightest = maxf(brightest, (cfg["color"] as Color).get_luminance())
	func mirror_debris(_b: Node, _sz: Variant, col: Variant) -> void:
		brightest = maxf(brightest, (col as Color).get_luminance())
	func mirror_chunk(_b: Node, _mat: Variant, _sz: Variant, _seed: Variant) -> void: pass

## Pancerna kula Łupacza (LUPACZ_PLAN.md L4): warunki (poziom, odległość, rozbieg, płyty, przerwa), zwinięcie 0,6 s, toczenie 180 px/s, trafienie
## gracza (1 serce, odrzut, ogłuszenie, raz na toczenie), przeskok to unik, kula w toczeniu trafia płytę (×0,15), deski rozbija, próg 6 px przetacza,
## ściana — leży na grzbiecie 2 s z brzuchem ×1,5, przepaść — spada bez ogłuszenia; dziennik `mole_roll` i `mole_hit` z „roll”; model: klipy `curl`
## i `belly_up`, obrót kłębka wg drogi, przewrót na grzbiet.
func _test_mole_roll() -> void:
	const LOG_DIR := "user://test_mole_roll"
	var Mole: GDScript = EnemyDefs.Mole
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.mission_start({"map": level.map_id, "test": "mole_roll"})
	var y := -9000.0
	var x0 := FAR_X + 32000.0
	var made: Array = []
	made.append(_floor(x0 - 200.0, x0 + 500.0, y))
	var e := _spawn("lupacz", Vector2(x0, y))
	made.append(e)
	var dummy := Node2D.new()
	level.add_child(dummy)
	made.append(dummy)
	await get_tree().physics_frame
	await get_tree().physics_frame
	e.active = true
	var beh = e._beh
	check("kula: po wczytaniu przerwa %.1f s, zanim się zwinie" % beh.roll_cd, is_equal_approx(beh.roll_cd, Mole.ROLL_FIRST))
	beh.roll_cd = 0.0
	var ready := func(at: Vector2) -> bool:
		dummy.global_position = at
		var ok: bool = beh._roll_ready(dummy)
		return ok
	check("kula: cel 120 px na tym samym poziomie — zwija się; za blisko (30), za daleko (250) i 20 px wyżej — nie",
		ready.call(Vector2(x0 + 120.0, y)) and ready.call(Vector2(x0 - 120.0, y)) and not ready.call(Vector2(x0 + 30.0, y))
		and not ready.call(Vector2(x0 + 250.0, y)) and not ready.call(Vector2(x0 + 120.0, y - 20.0)))
	beh.plates[0] = 0.0
	var two: bool = ready.call(Vector2(x0 + 120.0, y))
	beh.plates[1] = 0.0
	check("kula: zwija się przy 2 całych płytach, przy 1 nie (D7)", two and not ready.call(Vector2(x0 + 120.0, y)))
	beh.plates = PackedFloat32Array([Mole.PLATE_HP, Mole.PLATE_HP, Mole.PLATE_HP])
	var wall := _block(Vector2(x0 + 60.0, y - 20.0), Vector2(8.0, 40.0))
	await get_tree().physics_frame
	var walled: bool = ready.call(Vector2(x0 + 120.0, y))
	wall.queue_free()
	var gap := _floor(x0 + 600.0, x0 + 700.0, y)                # osobna wyspa podłogi za przepaścią
	made.append(gap)
	await get_tree().physics_frame
	e.global_position = Vector2(x0 + 400.0, y)
	e._phys_x = e.global_position.x
	await get_tree().physics_frame
	var chasm: bool = ready.call(Vector2(x0 + 560.0, y))
	e.global_position = Vector2(x0, y)
	e._phys_x = x0
	check("kula: ściana na rozbiegu i przepaść przed nim — nie zwija się", not walled and not chasm)
	dummy.global_position = Vector2(x0 + 120.0, y)
	check("kula: zwinięcie — stan specjalny, %.2f s (0,6 × trudność), stoi" % beh.roll_t, beh.tick_phase(0.016, dummy) and e._sp == Mole.SP_CURL
		and is_equal_approx(beh.roll_t, Mole.ROLL_WINDUP * Difficulty.m("enemy_windup")) and e.velocity.x == 0.0 and not beh.is_hidden())
	beh.roll_t = 0.0
	beh.tick_phase(0.016, dummy)
	beh.tick_phase(0.016, dummy)
	check("kula: po zwinięciu toczy się %.0f px/s na wprost" % e.velocity.x, e._sp == Mole.SP_ROLL and is_equal_approx(e.velocity.x, Mole.ROLL_SPEED) and beh.rolls == 1)
	var shooter := int(player.player_id)
	var m83: float = Weapons.def(Weapons.M83).damage
	var hp0: float = e.hp
	var r1: Dictionary = Combat.apply(e, Combat.make_info(Weapons.M83, m83, e.global_position + Vector2(-8.0, -4.0), Vector2.RIGHT, shooter, "bullet"))
	var worn: float = Mole.PLATE_HP * 3.0 - (beh.plates[0] + beh.plates[1] + beh.plates[2])
	check("kula: w toczeniu kula od tyłu trafia płytę — ciało całe, płyta −%.2f (×0,15), łupek" % worn,
		is_equal_approx(e.hp, hp0) and is_equal_approx(worn, m83 * Mole.ROLL_SHELL) and int(r1.get("mat", -1)) == Arsenal.Mat.SLATE)
	e._sp = 0
	check("kula: przerwa — zaraz po toczeniu nie zwija się znowu", (func() -> bool:
		beh._end_roll("time")
		return beh.roll_cd > 7.0 and not beh._roll_ready(dummy)).call())
	e.queue_free()
	made.erase(e)

	# trafienie gracza: 1 serce, odrzut w stronę toczenia, ogłuszenie, raz na toczenie
	var saved_pos := player.global_position
	var saved_hp := int(player.hp)
	player.global_position = Vector2(x0 + 150.0, y - 1.0)
	player.velocity = Vector2.ZERO
	player.hp = 5
	player._invuln = 0.0
	player._stun_immune = 0.0
	var m := _spawn("lupacz", Vector2(x0 + 40.0, y))
	made.append(m)
	await get_tree().physics_frame
	m.active = true
	m._cd = 99.0
	m._beh.roll_cd = 0.0
	m._beh._begin_curl(player)
	var t := 0.0
	while t < 2.0 and m._beh.roll_hits.is_empty():
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	var hit_x: float = player.global_position.x
	var hp_hit: int = player.hp
	var stun_hit: float = player.stun_t
	await get_tree().create_timer(0.4).timeout
	var dmg_expect: int = m._scaled_damage(Mole.ROLL_DMG)
	check("kula: trafia gracza po %.2f s — −%d serce (HP %d), ogłuszenie %.2f s" % [t, 5 - hp_hit, hp_hit, stun_hit],
		m._beh.roll_hits.size() == 1 and hp_hit == 5 - dmg_expect and stun_hit > Mole.ROLL_STUN - 0.1)
	check("kula: odrzut w stronę toczenia (%.0f px w 0,4 s), drugi raz w tym toczeniu nie bije (HP %d)" % [player.global_position.x - hit_x, player.hp],
		player.global_position.x - hit_x > 8.0 and player.hp == hp_hit)
	m.queue_free()
	made.erase(m)
	# przeskok: stopy 20 px nad drogą kuli — unik
	player.set_physics_process(false)
	player.global_position = Vector2(x0 + 150.0, y - 20.0)
	player.hp = 5
	player._invuln = 0.0
	var jm := _spawn("lupacz", Vector2(x0 + 40.0, y))
	made.append(jm)
	await get_tree().physics_frame
	jm.active = true
	jm._cd = 99.0
	jm._beh.roll_cd = 0.0
	jm._beh._begin_curl(player)
	await get_tree().create_timer(Mole.ROLL_WINDUP * Difficulty.m("enemy_windup") + 0.9).timeout
	check("kula: gracz w skoku nad nią — przetacza się pod nim bez trafienia (x %.0f, HP %d)" % [jm.global_position.x, player.hp],
		jm.global_position.x > x0 + 170.0 and jm._beh.roll_hits.is_empty() and player.hp == 5)
	jm.queue_free()
	made.erase(jm)
	player.global_position = saved_pos
	player.hp = saved_hp
	player.set_physics_process(true)

	# tory równolegle (z dala od gracza): ściana, deski, próg 6 px, przepaść
	var lane := func(i: int) -> Vector2:
		return Vector2(x0 + 2000.0 + 900.0 * i, y)
	var moles: Array = []
	var targets: Array = []
	for i in 4:
		var at: Vector2 = lane.call(i)
		made.append(_floor(at.x - 60.0, at.x + (110.0 if i == 3 else 400.0), at.y))
	var crash_wall := _block(lane.call(0) + Vector2(160.0, -24.0), Vector2(10.0, 48.0))
	made.append(crash_wall)
	var planks = level.BREAKABLE.new()
	planks.name = "TestPlanksRoll"
	planks.mat_id = "planks"
	planks.rows = 3
	planks.position = lane.call(1) + Vector2(120.0, 0.0)
	level.add_child(planks)
	made.append(planks)
	made.append(_block(lane.call(2) + Vector2(230.0, -3.0), Vector2(340.0, 6.0)))        # stopień 6 px od x+60
	made.append(_floor(lane.call(3).x + 100.0, lane.call(3).x + 400.0, y + 60.0))      # dno 60 px niżej
	await get_tree().physics_frame
	for i in 4:
		var mm := _spawn("lupacz", lane.call(i))
		made.append(mm)
		var tg := Node2D.new()
		level.add_child(tg)
		tg.global_position = lane.call(i) + Vector2(150.0, 0.0)
		made.append(tg)
		moles.append(mm)
		targets.append(tg)
	await get_tree().physics_frame
	for i in 4:
		moles[i].active = true
		moles[i]._cd = 99.0
		moles[i]._beh.roll_cd = 0.0
		moles[i]._beh._begin_curl(targets[i])
	var wall_ok := false
	var belly_hit := {}
	t = 0.0
	while t < 4.0:
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		if moles[0]._sp == Mole.SP_BELLY and belly_hit.is_empty():
			wall_ok = true
			var hpb: float = moles[0].hp
			belly_hit = Combat.apply(moles[0], Combat.make_info(Weapons.M83, m83, moles[0].global_position + Vector2(0.0, -6.0), Vector2.LEFT, shooter, "bullet"))
			belly_hit["hp"] = hpb - moles[0].hp
			belly_hit["plates"] = moles[0]._beh.intact()
			belly_hit["t"] = moles[0]._beh.roll_t
	check("kula: ściana — zderzenie, leży na grzbiecie %.1f s; kula w brzuch ×1,5 i krytyk (%.1f HP), płyty nie chronią (%s)" % [float(belly_hit.get("t", -1.0)), float(belly_hit.get("hp", 0.0)), str(belly_hit.get("plates", -1))],
		wall_ok and moles[0]._beh.crashes == 1 and is_equal_approx(float(belly_hit.get("hp", 0.0)), m83 * Mole.BELLY_UP_MULT) and bool(belly_hit.get("crit", false))
		and int(belly_hit.get("plates", 0)) == 3 and float(belly_hit.get("t", 0.0)) > Mole.BELLY_S - 0.1)
	check("kula: po %.0f s wstaje (stan %d)" % [Mole.BELLY_S, moles[0]._sp], moles[0]._sp != Mole.SP_BELLY)
	check("kula: deski na drodze rozbija i toczy się dalej (x %.0f za deskami %.0f, zderzeń %d)" % [moles[1].global_position.x, lane.call(1).x + 120.0, moles[1]._beh.crashes],
		(not is_instance_valid(planks) or planks.hp <= 0.0) and moles[1]._beh.crashes == 0 and moles[1].global_position.x > lane.call(1).x + 140.0)
	check("kula: próg 6 px przetacza (x %.0f, %.0f px nad dołem, zderzeń %d)" % [moles[2].global_position.x, y - moles[2].global_position.y, moles[2]._beh.crashes],
		moles[2]._beh.crashes == 0 and moles[2].global_position.x > lane.call(2).x + 120.0 and moles[2].global_position.y < y - 4.0)
	check("kula: przepaść — spada i kończy toczenie bez ogłuszenia (y %+.0f, stan %d, zderzeń %d)" % [moles[3].global_position.y - y, moles[3]._sp, moles[3]._beh.crashes],
		moles[3].global_position.y > y + 50.0 and moles[3]._beh.crashes == 0 and moles[3]._sp != Mole.SP_BELLY and moles[3]._stagger <= 0.2)

	# model: zwinięcie, toczenie (obrót wg drogi), leżenie na grzbiecie
	var model := preload("res://scripts/enemy3d.gd").new()
	level.add_child(model)
	made.append(model)
	if model.setup("lupacz"):
		var pose := func(sp: int, dt := 1.0 / 60.0) -> void:
			model.pose(dt, "special", false, Color.WHITE, 0.0, 1, true, 0.0, sp)
		check("kula/model: klipy `curl` i `belly_up` w GLB", model._qhas("curl") and model._qhas("belly_up"))
		pose.call(Mole.SP_CURL)
		var curl_a := String(model._ap.assigned_animation)
		pose.call(Mole.SP_ROLL)
		var b0: Basis = model._tilt.basis
		model.global_position.x += 0.4
		pose.call(Mole.SP_ROLL)
		var ang: float = model._tilt.basis.get_euler().z
		check("kula/model: zwinięcie gra `curl`, toczenie obraca kłębek w przód wg drogi (%.2f rad)" % ang, curl_a == "curl" and String(model._ap.assigned_animation) == "curl"
			and b0.is_equal_approx(Basis.IDENTITY) and ang < -0.5)
		pose.call(Mole.SP_BELLY)
		pose.call(Mole.SP_BELLY, 0.3)
		check("kula/model: zderzenie — `belly_up` i model na grzbiecie (oś Y %.2f)" % model._tilt.basis.y.y, String(model._ap.assigned_animation) == "belly_up" and model._tilt.basis.y.y < -0.9)
		pose.call(0)
		check("kula/model: po wstaniu zwykła poza", model._tilt.basis.is_equal_approx(Basis.IDENTITY) and String(model._ap.assigned_animation) != "belly_up")
	else:
		check("kula/model: model Łupacza się buduje", false)

	SessionLog.mission_end({"result": "test"})
	var rows: Array = []
	for line in FileAccess.get_file_as_string(SessionLog.path).split("\n"):
		if line != "":
			rows.append(JSON.parse_string(line))
	var ends: Array = rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "mole_roll").map(func(r: Dictionary) -> String: return String(r["end"]))
	var hits: Array = rows.filter(func(r: Dictionary) -> bool: return r["ev"] == "mole_hit" and r["by"] == "roll")
	check("kula: dziennik — mole_roll z końcem (%s), mole_hit „roll” (%d)" % [str(ends), hits.size()], ends.has("crash") and ends.has("drop") and ends.has("time") and hits.size() == 1)
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	SessionLog.dir = SessionLog.DIR
	for f in DirAccess.get_files_at(LOG_DIR):
		DirAccess.remove_absolute("%s/%s" % [LOG_DIR, f])
	DirAccess.remove_absolute(LOG_DIR)
	for n in made:
		if is_instance_valid(n):
			n.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame

## Wartości sprzed przeniesienia do `enemy_defs.gd` (SUPPLY_DROP, AMMO_DROP, HEALTH_DROP, KILL_XP, Scrap.DROP, VOICES): przeniesienie nie zmienia balansu.
const GOLDEN := {
	"lupacz": {"xp": 4, "scrap": 4, "supply": 0.0, "ammo": 0.0, "health": 0.0, "voice": ["lupacz_swing", 3, -3.0, 1.0]},     # 1.7.682: bez nabojów — łup z płyt skorupy
	"trzosek": {"xp": 2, "scrap": 2, "supply": 0.0, "ammo": 0.22, "health": 0.0, "voice": ["trzosek_attack", 3, -6.0, 1.0]},
	"cma": {"xp": 1, "scrap": 0, "supply": 0.0, "ammo": 0.0, "health": 0.0, "voice": []},            # rój od 1.7.442 (było 3 / 4); od 1.7.445 12 ćm w gnieździe, złom tylko za gniazdo (`nest_scrap`)
	"skoczek": {"xp": 5, "scrap": 5, "supply": 0.08, "ammo": 0.25, "health": 0.0, "voice": ["skoczek_attack", 3, -5.0, 1.0]},     # 1.7.927: własny głos (raport Skoczek-AAA S1), było trzosek_attack o 0,8 niżej
	"mimik": {"xp": 10, "scrap": 10, "supply": 0.4, "ammo": 0.3, "health": 0.0, "voice": ["mimik_swing", 3, -4.0, 1.0]},     # etap 5 Mimik-AAA: własny głos, było slepiec_attack
	"slepiec": {"xp": 6, "scrap": 5, "supply": 0.1, "ammo": 0.3, "health": 0.0, "voice": ["slepiec_swing", 3, -4.0, 1.0]},     # etap 5 Slepiec-AAA: charkot zamachu, było slepiec_attack
	"podsluchacz": {"xp": 4, "scrap": 4, "supply": 0.15, "ammo": 0.15, "health": 0.0, "voice": []},
	"wolek": {"xp": 12, "scrap": 6, "supply": 0.35, "ammo": 0.6, "health": 0.75, "voice": ["wolek_attack", 2, -3.0, 1.0]},
	"kaplan": {"xp": 40, "scrap": 15, "supply": 0.5, "ammo": 0.5, "health": 1.0, "voice": ["kaplan_swing", 3, -4.0, 1.0]},     # etap 4 Kaplan-AAA: własny zamach, było slepiec_attack
	"rzeznik": {"xp": 40, "scrap": 25, "supply": 0.6, "ammo": 0.7, "health": 1.0, "voice": ["rzeznik_heave", 2, -0.5, 1.0]},     # etap 5 Rzeznik-AAA: stęk zamachu, było rzeznik_roar
	"zerca": {"xp": 30, "scrap": 20, "supply": 0.3, "ammo": 0.3, "health": 0.5, "voice": ["trzosek_attack", 3, -4.0, 0.7]},     # zapowiedź: dawny głos z wyboru autora (Zerca-AAA etap 5)
}

## Jedno źródło danych rodzaju: komplet pól, wartości jak przed przeniesieniem, głosy istnieją w manifeście dźwięku, każdy rodzaj ma model 3D.
func _test_defs() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var Manifest := load("res://scripts/audio_manifest.gd")
	var Enemy3D := load("res://scripts/enemy3d.gd")
	var problems := []
	for k in Defs.DEFS:
		var d: Dictionary = Defs.DEFS[k]
		for key in STAT_KEYS:
			if not d.has(key):
				problems.append("%s bez pola %s" % [k, key])
		if not Enemy3D.SPEC.has(k):
			problems.append("%s bez wpisu SPEC (model 3D)" % k)
		if not GOLDEN.has(k):
			problems.append("%s: brak wzorca w teście" % k)
		for ev in ["attack", "alert", "death", "scream", "warn", "sleep", "eat", "charge", "throw", "daze", "recover", "guard", "bite", "snap", "shriek", "hiss", "crash", "cut", "skid", "climb", "listen", "catch", "inhale", "field", "hurt", "swing", "skull", "sniff", "feast", "free"]:
			var v: Array = Defs.voice(k, ev)
			if v.is_empty():
				continue
			for i in range(1, int(v[1]) + 1):
				if not Manifest.PATHS.has("%s_%d" % [v[0], i]):
					problems.append("%s/%s: brak dźwięku %s_%d" % [k, ev, v[0], i])
	check("dane rodzajów: komplet pól, model 3D i dźwięki głosów (%d rodzajów)" % Defs.DEFS.size(), problems.is_empty(), ", ".join(problems))
	var diffs := []
	for k in GOLDEN:
		var g: Dictionary = GOLDEN[k]
		for key in ["xp", "scrap", "supply", "ammo", "health"]:
			if not is_equal_approx(Defs.value(k, key), float(g[key])):
				diffs.append("%s.%s = %s (było %s)" % [k, key, Defs.value(k, key), g[key]])
		if g["voice"] != Defs.voice(k, "attack"):
			diffs.append("%s.voice attack = %s (było %s)" % [k, Defs.voice(k, "attack"), g["voice"]])
	check("dane rodzajów: drop, XP, złom i głos bez zmian względem starych tabel", diffs.is_empty(), ", ".join(diffs))
	check("dane rodzajów: elity mają własny krzyk (Kapłan, Żerca), ryk szarży (Rzeźnik) i ostrzeżenie Żercy",
		Defs.voice("kaplan", "scream")[0] == "kaplan_scream" and Defs.voice("zerca", "scream")[0] == "zerca_take" and Defs.voice("zerca", "warn")[0] == "zerca_warn" and Defs.voice("rzeznik", "charge")[0] == "rzeznik_charge")
	var codex_missing := []
	for k in Defs.elite_kinds():
		var found := false
		for row in Codex.ENEMIES:
			if row[0] == k:
				found = true
				if row.size() < 8 or not ResourceLoader.exists(String(row[7])):
					codex_missing.append("%s: brak portretu" % k)
		if not found:
			codex_missing.append("%s: brak wpisu w kodeksie" % k)
	check("kodeks: każda elita ma wpis i portret z wycinka konceptu", codex_missing.is_empty(), ", ".join(codex_missing))
	check("dane rodzajów: nieznany rodzaj nic nie daje", Defs.xp("nie_ma") == 0 and Defs.value("nie_ma", "ammo") == 0.0 and Defs.voice("nie_ma", "death").is_empty())
	check("dane rodzajów: Enemy.KINDS to ta sama tabela (kodeks, HUD, testy)", Enemy.KINDS == Defs.DEFS)
	check("dane rodzajów: Podsłuchacz nie ma głosu ciosu, Ćma milczy", Defs.voice("podsluchacz", "attack").is_empty() and not Defs.voice("podsluchacz", "death").is_empty() and Defs.voice("cma", "death").is_empty())

# ---------------------------------------------------------------- bossowie: wspólna podstawa (ENEMY_PLAN.md F2b)

## Żyła i Pijawka dziedziczą `boss_base.gd`: ten sam stan, HP skalowane tym samym wzorem, przywołani Trzoski tą samą drogą.
func _test_boss_base() -> void:
	var Base := load("res://scripts/boss_base.gd")
	var Leech := load("res://scripts/leech.gd")
	var boss := get_tree().get_first_node_in_group("boss")
	check("boss: Żyła dziedziczy boss_base.gd", boss != null and boss.get_script().get_base_script() == Base)
	check("boss: Pijawka dziedziczy boss_base.gd", Leech.get_base_script() == Base)
	var m: float = Difficulty.m("boss_hp")
	check("boss: HP skalowane liczbą ludzi (1 → baza, 3 → baza + 2 dodatki)",
		is_equal_approx(Base.scaled_hp(750.0, 250.0, 1), 750.0 * m) and is_equal_approx(Base.scaled_hp(750.0, 250.0, 3), 1250.0 * m) and is_equal_approx(Base.scaled_hp(750.0, 250.0, 0), 750.0 * m))
	check("boss: Pijawka %.0f + %.0f za każdego dodatkowego człowieka" % [Leech.BASE_HP, Leech.HP_PER_EXTRA_HUMAN],
		is_equal_approx(Leech.hp_for(1), Leech.BASE_HP * m) and is_equal_approx(Leech.hp_for(3), (Leech.BASE_HP + 2.0 * Leech.HP_PER_EXTRA_HUMAN) * m))
	check("boss: śpiąca Żyła ma pełne HP z `_init` (750)", is_equal_approx(boss.hp, 750.0) and is_equal_approx(boss.max_hp, 750.0) and boss.state == Base.State.DORMANT)

	# potomstwo Żyły: lista żywych tylko na serwerze, sprzątanie po prefiksie
	boss._spawn_brood("BroodT9", Vector2(FAR_X + 9000.0, -2000.0))
	var kid := level.get_node_or_null("BroodT9")
	check("boss: potomstwo Żyły jest przywołane, wie gdzie są gracze i trafia na listę serwera", kid != null and bool(kid.summoned) and bool(kid.omniscient) and boss._brood.has(kid))
	boss._clear_brood()
	await get_tree().physics_frame
	check("boss: `_clear_brood` usuwa potomstwo i czyści listę", level.get_node_or_null("BroodT9") == null and boss._brood.is_empty())

	# Pijawka stworzona w teście (mapa 1.3 jej nie ma): ta sama droga przywoływania, zabicie i sprzątanie po prefiksie LeechSpawn
	var lc: Node = Leech.new()
	level.add_child(lc)
	lc.global_position = Vector2(FAR_X + 10000.0, -2000.0)
	check("boss: Pijawka ma pełne HP z `_init` (%.0f)" % Leech.BASE_HP, is_equal_approx(lc.hp, Leech.BASE_HP) and lc.state == Base.State.DORMANT)
	lc._spawn_minion("LeechSpawnT9", Vector2(FAR_X + 10100.0, -2000.0))
	var mn := level.get_node_or_null("LeechSpawnT9")
	check("boss: Trzosek Pijawki jest przywołany i na liście serwera", mn != null and bool(mn.summoned) and lc._minions.has(mn))
	lc._kill_summoned(lc._minions)
	check("boss: `_kill_summoned` zabija przywołanych", mn != null and not mn.alive)
	lc._clear_minions()
	await get_tree().physics_frame
	check("boss: `_clear_minions` usuwa Trzoski Pijawki", level.get_node_or_null("LeechSpawnT9") == null and lc._minions.is_empty())
	lc.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- stan AI (ENEMY_PLAN.md F3)

var _ai_log: Array = []                       ## kolejne stany AI obserwowanego wroga (sygnał ai_changed)

func _on_ai_changed(_from: int, to: int) -> void:
	_ai_log.append(to)

func _ai_state_name(e: Node, kind_wanted: String) -> bool:
	return e.ai_name() == kind_wanted

## Jawny stan AI: odpowiada temu, co wróg faktycznie robi. Scenariusz na własnej podłodze: sen → ślad → śledztwo → szukanie → powrót → sen;
## potem gracz w zasięgu wzroku → pościg → zapowiedź ciosu; panika; martwy; klient dostaje stan z `_sync`.
func _test_ai_states() -> void:
	var y := -4500.0
	var strip := _floor(FAR_X + 11000.0, FAR_X + 11600.0, y)
	var e := _spawn("trzosek", Vector2(FAR_X + 11100.0, y))
	e.ai_changed.connect(_on_ai_changed)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("stan AI: śpiący wróg → sleep", e.ai_name() == "sleep", e.ai_name())
	e._lead_at(e.global_position + Vector2(40.0, 0.0))          # ślad tuż obok: dojdzie prosto, bez nawigacji po mapie gry
	e.active = true
	var t := 0.0
	while t < 2.0 and e.ai_name() != "investigate":
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	check("stan AI: aktywny ze śladem i bez celu → investigate", _ai_log.has(Enemy.Ai.INVESTIGATE), str(_ai_log))
	t = 0.0
	while t < 3.0 and not _ai_log.has(Enemy.Ai.SEARCH):
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	check("stan AI: po dojściu na ślad → search (rozgląda się)", _ai_log.has(Enemy.Ai.SEARCH), str(_ai_log))
	t = 0.0
	while t < 9.0 and e.ai_name() != "sleep":
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	check("stan AI: po poszukiwaniach → return → znów sleep", _ai_log.has(Enemy.Ai.RETURN) and e.ai_name() == "sleep", str(_ai_log))

	# pościg i zapowiedź ciosu: prawdziwy gracz stawiany obok wroga na podłodze testowej
	var hp0: int = player.hp
	player.hp = 5
	player.global_position = Vector2(FAR_X + 11200.0, y - 2.0)
	player.velocity = Vector2.ZERO
	_ai_log.clear()
	e.active = true
	t = 0.0
	while t < 4.0 and not (_ai_log.has(Enemy.Ai.CHASE) and _ai_log.has(Enemy.Ai.WINDUP)):
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	check("stan AI: gracz w zasięgu wzroku → chase, a w zasięgu ciosu → windup", _ai_log.has(Enemy.Ai.CHASE) and _ai_log.has(Enemy.Ai.WINDUP), str(_ai_log))
	player.global_position = Vector2(-4000.0, -4000.0)             # gracz wraca poza scenę (jak w testach Stalkera)
	player.hp = hp0
	e._panic = 1.0
	e._windup = 0.0
	e._target = null
	await get_tree().physics_frame
	check("stan AI: panika → panic", e.ai_name() == "panic", e.ai_name())
	var client := _spawn("trzosek", Vector2(FAR_X + 11300.0, y))
	client._sync(e.global_position, e.hp, true, true, false, 0, Enemy.Ai.CHASE)
	check("stan AI: klient odtwarza stan z `_sync` i podaje go w view_info", client.view_info()["ai"] == Enemy.Ai.CHASE and client.ai_name() == "chase")
	client._sync(e.global_position, e.hp, true, true, false)
	check("stan AI: `_sync` bez pola stanu (starszy nadawca) go nie zmienia", client.ai_name() == "chase")
	e.take_hit({"amount": 9999.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "bullet"})
	check("stan AI: martwy → dead", e.ai_name() == "dead" and not e.alive)

	# rodzaje o własnej pętli: ćma, podsłuchacz, skoczek wiszący
	var moth := _spawn("cma", Vector2(FAR_X + 11400.0, y - 20.0))
	var listener := _spawn("podsluchacz", Vector2(FAR_X + 11450.0, y))
	var hanger := _spawn("skoczek", Vector2(FAR_X + 11500.0, y - 30.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("stan AI: nieobudzona ćma i wiszący skoczek → hang, podsłuchacz → listen", moth.ai_name() == "hang" and hanger.ai_name() == "hang" and listener.ai_name() == "listen",
		"%s / %s / %s" % [moth.ai_name(), hanger.ai_name(), listener.ai_name()])
	moth.active = true
	await get_tree().physics_frame
	check("stan AI: obudzona ćma → fly", moth.ai_name() == "fly")
	for n in [e, client, moth, listener, hanger, strip]:
		n.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- reakcja „zauważył” (ENEMY_PLAN.md F3.1b)

## Trzosek obudzony hałasem staje na ~0,4 s i patrzy na źródło, zanim ruszy; czas skaluje trudność, przywołani i trafieni nie stoją, reakcja ma cooldown.
func _test_alert() -> void:
	var y := -5000.0
	var strip := _floor(FAR_X + 12000.0, FAR_X + 12600.0, y)
	var Defs := load("res://scripts/enemy_defs.gd")
	check("alert: Trzosek ma pole `alert` ≈ 0,4 s, Wołek 0,7 s z rykiem (od 1.7.892), Ślepiec bez reakcji", is_equal_approx(Defs.value("trzosek", "alert"), 0.4) and is_equal_approx(Defs.value("wolek", "alert"), 0.7) and Defs.value("slepiec", "alert") == 0.0)
	var e := _spawn("trzosek", Vector2(FAR_X + 12100.0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var x0: float = e.global_position.x
	e._lead_at(e.global_position + Vector2(-60.0, 0.0))        # źródło po lewej, blisko (bez nawigacji po mapie gry)
	e.wake()
	await get_tree().physics_frame
	check("alert: obudzony Trzosek od razu w stanie alert", e.ai_name() == "alert" and e._alert > 0.25 and bool(e.view_info()["alert"]), "%s, %.2f s" % [e.ai_name(), e._alert])
	check("alert: odwrócony ku źródłu hałasu", e._facing < 0.0, str(e._facing))
	await get_tree().create_timer(0.2).timeout
	check("alert: w trakcie reakcji stoi w miejscu", e.ai_name() == "alert" and absf(e.global_position.x - x0) < 2.0, "%s, Δx %.1f" % [e.ai_name(), e.global_position.x - x0])
	await get_tree().create_timer(0.6).timeout
	check("alert: po reakcji rusza (śledztwo ku źródłu)", e.ai_name() != "alert" and e.global_position.x < x0 - 2.0, "%s, Δx %.1f" % [e.ai_name(), e.global_position.x - x0])

	# czas reakcji: trudność skaluje jak zapowiedź ciosu, rozrzut ±15%
	var prev: int = Difficulty.level
	var times := {}
	for lvl in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		Difficulty.set_level(lvl)
		var sum := 0.0
		for i in 30:                                                   # rozrzut ±15% — uśredniamy, żeby poziomy trudności nie zachodziły na siebie losowo
			e._alert = 0.0
			e._alert_cd = 0.0
			e._begin_alert()
			sum += e._alert
		times[lvl] = sum / 30.0
	Difficulty.set_level(prev)
	check("alert: łatwy dłuższy niż normalny, normalny dłuższy niż trudny", times[Difficulty.Level.EASY] > times[Difficulty.Level.NORMAL] and times[Difficulty.Level.NORMAL] > times[Difficulty.Level.HARD], str(times))
	check("alert: normalny w granicach 0,4 s ±15%", times[Difficulty.Level.NORMAL] >= 0.34 and times[Difficulty.Level.NORMAL] <= 0.46)

	# cooldown, przywołany, inny rodzaj
	e._alert = 0.0
	e._alert_cd = 3.0
	e._begin_alert()
	check("alert: w czasie cooldownu nie powtarza reakcji", e._alert == 0.0)
	e._alert_cd = 0.0
	e.summoned = true
	e._begin_alert()
	check("alert: przywołany przez bossa nie staje", e._alert == 0.0)
	var w := _spawn("slepiec", Vector2(FAR_X + 12300.0, y))
	w._begin_alert()
	check("alert: rodzaj bez pola `alert` (Ślepiec) nie staje", w._alert == 0.0)

	# trafienie przerywa reakcję i budzenie od trafienia jej nie daje
	e.summoned = false
	e._alert = 0.0
	e._alert_cd = 0.0
	e._begin_alert()
	e.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": int(player.player_id), "type": "bullet"})
	check("alert: trafienie przerywa reakcję", e._alert == 0.0 and e._alert_cd > 0.0)
	var sleeper := _spawn("trzosek", Vector2(FAR_X + 12450.0, y))
	await get_tree().physics_frame
	sleeper.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": sleeper.global_position, "shooter": int(player.player_id), "type": "bullet"})
	check("alert: śpiący trafiony budzi się od razu do walki, bez reakcji", sleeper.active and sleeper._alert == 0.0, "aktywny=%s alert=%.2f" % [sleeper.active, sleeper._alert])

	# klient: stan i kierunek odwrotu z `_sync`
	var client := _spawn("trzosek", Vector2(FAR_X + 12550.0, y))
	client._sync(client.global_position, client.hp, true, true, false, 0, Enemy.Ai.ALERT, -1.0)
	check("alert: klient odtwarza stan i kierunek z `_sync`", bool(client.view_info()["alert"]) and client._net_face == -1.0)
	for n in [e, w, sleeper, client, strip]:
		n.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- wybór celu (ENEMY_PLAN.md F3.5)

## Histereza celu: wróg trzyma dotychczasowy cel, dopóki inny gracz nie jest wyraźnie bliżej (< 70% odległości); utrata wzroku zmienia cel od razu.
## Dwóch graczy: człowiek i bot z sesji testowej, zamrożeni na własnej podłodze; wróg zamrożony, `_perceive` wołany ręcznie.
func _test_target_hysteresis() -> void:
	check("cel: reguła przełączenia — 69% punktów przełącza, 71% nie", Enemy._prefer_new_target(100.0, 69.0) and not Enemy._prefer_new_target(100.0, 71.0))
	var bot: Node = null
	for p in get_tree().get_nodes_in_group("players"):
		if p != player:
			bot = p
	if bot == null:
		check("cel: sesja testowa ma drugiego gracza (bota)", false)
		return
	var y := -5500.0
	var strip := _floor(FAR_X + 13000.0, FAR_X + 13800.0, y)
	var x0 := FAR_X + 13400.0
	var e := _spawn("trzosek", Vector2(x0, y))
	e.set_physics_process(false)
	var frozen := []
	for p in [player, bot]:
		p.set_physics_process(false)
		p.velocity = Vector2.ZERO
		frozen.append(p)
	# punkty celu = odległość × waga; bot waży 1,3 (człowiek 1,0); odizolowany (nikt w 150 px) ×0,9 obaj
	player.global_position = Vector2(x0 + 100.0, y)
	bot.global_position = Vector2(x0 - 95.0, y)
	await get_tree().physics_frame
	await get_tree().physics_frame
	e._perceive_t = 0.0
	e._perceive(0.2)
	check("cel: człowiek 100 px wygrywa z botem 95 px (bot nie jest wabikiem)", e._target == player, str(e._target))
	bot.global_position = Vector2(x0 - 65.0, y)                       # bot 65 px: punkty 76 vs człowiek 90 → 84% — za mało, żeby przełączyć
	e._perceive_t = 0.0
	e._perceive(0.2)
	check("cel: bliższy bot, ale niewyraźnie lepszy, nie przejmuje celu (histereza)", e._target == player, str(e._target))
	bot.global_position = Vector2(x0 - 40.0, y)                       # bot 40 px: 52 vs 100 (nie odizolowani, bo 140 px od siebie) → 52% — wyraźnie lepszy
	e._perceive_t = 0.0
	e._perceive(0.2)
	check("cel: wyraźnie lepszy cel (bot 40 px) przejmuje cel", e._target == bot, str(e._target))
	player.global_position = Vector2(x0 + 30.0, y)                    # człowiek 30 px: 30 vs bot 52 → 58%
	e._perceive_t = 0.0
	e._perceive(0.2)
	check("cel: człowiek tuż obok (58% punktów bota) przejmuje cel z powrotem", e._target == player, str(e._target))
	bot.global_position = Vector2(x0 - 20.0, y)                       # bot 20 px: 26 vs człowiek 30 → 87% — brak migania
	e._perceive_t = 0.0
	e._perceive(0.2)
	check("cel: powrót nie następuje przy 87% punktów (brak migania)", e._target == player, str(e._target))
	player.global_position = Vector2(x0 + 600.0, y)                   # dotychczasowy cel poza zasięgiem wzroku — zmiana od razu, bez histerezy
	e._perceive_t = 0.0
	e._perceive(0.2)
	check("cel: dotychczasowy cel poza wzrokiem → przejmuje widoczny", e._target == bot, str(e._target))
	var leaving := Node2D.new()
	e._target = leaving
	leaving.free()                               # klient odłączył się między kolejnymi sprawdzeniami wzroku
	e._perceive(0.01)
	check("cel: po rozłączeniu gracza AI dostaje null już w następnym tiku", typeof(e._target) == TYPE_NIL)
	for p in frozen:
		p.set_physics_process(true)
	player.global_position = Vector2(-4000.0, -4000.0)
	bot.global_position = Vector2(-4100.0, -4000.0)
	e.queue_free()
	strip.queue_free()
	await get_tree().physics_frame

## Wagi celu: człowiek bije bota, latarka i ogień przyciągają (latarka nie ślepca), ranny i odizolowany są łatwiejszym łupem; minimalna zapowiedź ciosu.
func _test_target_weights() -> void:
	var bot: Node = null
	for p in get_tree().get_nodes_in_group("players"):
		if p != player:
			bot = p
	if bot == null:
		check("waga celu: sesja testowa ma drugiego gracza (bota)", false)
		return
	var e := _spawn("trzosek", Vector2(FAR_X + 19000.0, -9000.0))
	var s := _spawn("slepiec", Vector2(FAR_X + 19100.0, -9000.0))
	e.set_physics_process(false)
	s.set_physics_process(false)
	player.global_position = Vector2(FAR_X + 19500.0, -9000.0)
	bot.global_position = Vector2(FAR_X + 19000.0, -8000.0)             # daleko od człowieka: obaj odizolowani
	var wounded0: int = player.hp
	player.hp = 3
	player.flashlight = false
	player.w_firing = false
	var base: float = e._target_weight(player)
	check("waga celu: odizolowany człowiek ×0,9, bot ×1,3 × 0,9", is_equal_approx(base, Enemy.TARGET_ISOLATED_W) and is_equal_approx(e._target_weight(bot), Enemy.TARGET_BOT_W * Enemy.TARGET_ISOLATED_W),
		"%.3f / %.3f" % [base, e._target_weight(bot)])
	player.flashlight = true
	check("waga celu: latarka obniża wagę (wróg ją woli), ślepiec jej nie widzi", is_equal_approx(e._target_weight(player), base * Enemy.TARGET_LIGHT_W) and is_equal_approx(s._target_weight(player), base))
	player.flashlight = false
	player.w_firing = true
	check("waga celu: strzelający jest chętniej wybierany", is_equal_approx(e._target_weight(player), base * Enemy.TARGET_FIRING_W))
	player.w_firing = false
	player.hp = 1
	check("waga celu: ranny (1 serce) jest chętniej wybierany", is_equal_approx(e._target_weight(player), base * Enemy.TARGET_WOUNDED_W))
	player.hp = 3
	bot.global_position = Vector2(FAR_X + 19520.0, -9000.0)           # bot tuż obok człowieka: nikt nie jest odizolowany
	check("waga celu: razem z drużyną (nie odizolowany) bez bonusu", is_equal_approx(e._target_weight(player), 1.0) and is_equal_approx(e._target_weight(bot), Enemy.TARGET_BOT_W))
	player.hp = wounded0
	player.global_position = Vector2(-4000.0, -4000.0)
	bot.global_position = Vector2(-4100.0, -4000.0)

	# minimalna zapowiedź ciosu po trudności
	check("zapowiedź: Trzosek 0,28 s — normalny bez zmian, łatwy dłuższy, trudny nie krócej niż MIN_WINDUP",
		is_equal_approx(Enemy.windup_time(0.28, 1.0), 0.28) and Enemy.windup_time(0.28, 1.3) > 0.28 and is_equal_approx(Enemy.windup_time(0.28, 0.8), Enemy.MIN_WINDUP),
		"%.3f / %.3f / %.3f" % [Enemy.windup_time(0.28, 1.0), Enemy.windup_time(0.28, 1.3), Enemy.windup_time(0.28, 0.8)])
	check("zapowiedź: dłuższa zapowiedź (Wołek 0,6 s) nie jest skracana do minimum", is_equal_approx(Enemy.windup_time(0.6, 0.8), 0.48))
	e.queue_free()
	s.queue_free()
	await get_tree().physics_frame


# ---------------------------------------------------------------- lokalizacja hałasu z błędem (ENEMY_PLAN.md F3.2)

## Wróg słyszy hałas z błędem poziomym: z bliska prawie dokładnie, na granicy zasięgu do `hear_error` px (cichy 1,5× bardziej); ślepiec dokładniej, wołek gorzej.
func _test_hear_error() -> void:
	var off := Enemy.heard_offset
	check("błąd słuchu: tuż przy źródle zero", off.call(64.0, 0.0, 200.0, 3.0, 1.0) == 0.0)
	check("błąd słuchu: na granicy zasięgu głośny = pełny błąd, w obie strony", is_equal_approx(off.call(64.0, 200.0, 200.0, 3.0, 1.0), 64.0) and is_equal_approx(off.call(64.0, 200.0, 200.0, 3.0, -1.0), -64.0))
	check("błąd słuchu: pół zasięgu = pół błędu", is_equal_approx(off.call(64.0, 100.0, 200.0, 3.0, 1.0), 32.0))
	check("błąd słuchu: cichy (0,5) myli się 1,5× bardziej niż głośny", is_equal_approx(off.call(64.0, 200.0, 200.0, 0.5, 1.0), 96.0))
	check("błąd słuchu: za zasięgiem nie rośnie ponad pełny błąd", is_equal_approx(off.call(64.0, 900.0, 200.0, 3.0, 1.0), 64.0))
	var Defs := load("res://scripts/enemy_defs.gd")
	check("błąd słuchu: ślepiec dokładniejszy, wołek mniej dokładny niż domyślny",
		Defs.value("slepiec", "hear_error") < Enemy.HEAR_ERROR and Defs.value("wolek", "hear_error") > Enemy.HEAR_ERROR and Defs.value("trzosek", "hear_error") == 0.0)

	var e := _spawn("trzosek", Vector2(FAR_X + 14000.0, -6000.0))
	e.set_physics_process(false)
	var src := Vector2(FAR_X + 14100.0, -6000.0)
	var lo := 0.0
	var hi := 0.0
	var same_y := true
	for i in 300:
		var p: Vector2 = e._heard_pos(src, 150.0, 200.0, 3.0)
		lo = minf(lo, p.x - src.x)
		hi = maxf(hi, p.x - src.x)
		same_y = same_y and p.y == src.y
	var bound := Enemy.HEAR_ERROR * 0.75
	check("błąd słuchu: 300 losowań w granicach ±48 px, obie strony, bez błędu w pionie", lo >= -bound - 0.01 and hi <= bound + 0.01 and lo < -bound * 0.5 and hi > bound * 0.5 and same_y, "%.1f … %.1f" % [lo, hi])
	e.queue_free()

	# wiring na prawdziwej mapie: wróg śpi w punkcie grafu nawigacji, hałas w drugim punkcie obok — ślad jest w pobliżu źródła, nie dokładnie w nim
	var nav = level.get("nav")
	var pa := Vector2.ZERO
	var pb := Vector2.ZERO
	var found := false
	if nav != null:
		for ida in nav.get_point_ids():
			var a: Vector2 = nav.get_point_position(ida)
			for idb in nav.get_point_ids():
				var b: Vector2 = nav.get_point_position(idb)
				if absf(b.y - a.y) < 1.0 and absf(b.x - a.x) > 100.0 and absf(b.x - a.x) < 140.0:
					pa = a
					pb = b
					found = true
					break
			if found:
				break
	check("błąd słuchu: mapa 1.3 ma dwa sąsiednie punkty nawigacji do testu", found)
	if found:
		var sleeper := _spawn("trzosek", level.to_global(pa))
		sleeper.set_physics_process(false)
		NoiseMgr.last_noise_pos = level.to_global(pb)
		NoiseMgr.last_noise_amount = 3.0
		NoiseMgr.noise_serial += 1
		sleeper._check_wake()
		var dx: float = sleeper._last_known.x - NoiseMgr.last_noise_pos.x
		check("błąd słuchu: śpiący budzi się od hałasu, ślad w granicach błędu i na tej samej wysokości",
			sleeper.active and absf(dx) <= Enemy.HEAR_ERROR + 0.5 and is_equal_approx(sleeper._last_known.y, NoiseMgr.last_noise_pos.y),
			"aktywny=%s, Δx=%.1f, y %.1f vs %.1f" % [sleeper.active, dx, sleeper._last_known.y, NoiseMgr.last_noise_pos.y])
		sleeper.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- wiedza grupy (ENEMY_PLAN.md F3.4a)

func _idle_ally(e: Node) -> void:
	e.set_physics_process(false)
	e.active = true
	e._ai = Enemy.Ai.RETURN                   # aktywny, nic niewidzący, wraca do domu
	e._has_lead = false
	e._target = null
	e._alert = 0.0
	e._alert_cd = 0.0

## Trzosek, który zauważył gracza, daje znać kolegom z watahy w zasięgu: aktywni i nic niewidzący dostają ślad i reakcję „zauważył"; śpiący, inny rodzaj,
## inne piętro, za daleko, mający już cel i przywołani — nie.
func _test_pack_shout() -> void:
	var y := -7000.0
	var strip := _floor(FAR_X + 15000.0, FAR_X + 15900.0, y)
	var x0 := FAR_X + 15400.0
	var a := _spawn("trzosek", Vector2(x0, y))
	var b := _spawn("trzosek", Vector2(x0 - 150.0, y))
	var c := _spawn("trzosek", Vector2(x0 - 100.0, y))                  # śpi
	var d := _spawn("slepiec", Vector2(x0 - 120.0, y))                  # inny rodzaj
	var up := _spawn("trzosek", Vector2(x0 - 100.0, y - 100.0))         # inne piętro
	var far := _spawn("trzosek", Vector2(x0 + 400.0, y))                # za daleko
	var busy := _spawn("trzosek", Vector2(x0 - 60.0, y))                # ma już cel
	var minion := _spawn("trzosek", Vector2(x0 - 80.0, y))              # przywołany
	for e in [a, b, d, up, far, busy, minion]:
		_idle_ally(e)
	c.set_physics_process(false)
	busy._target = player
	minion.summoned = true
	var spot := Vector2(x0 + 200.0, y)
	a._beh.shout_sighting(spot)
	check("wataha: kolega w zasięgu dostaje ślad w miejscu gracza i reakcję „zauważył”", b._has_lead and b._last_known.is_equal_approx(spot) and b.ai_name() == "alert", "lead=%s ai=%s" % [b._has_lead, b.ai_name()])
	check("wataha: śpiący kolega nie dostaje śladu (budzi go wake())", not c._has_lead and not c.active)
	check("wataha: inny rodzaj, inne piętro i za daleko nie słyszą", not d._has_lead and not up._has_lead and not far._has_lead)
	check("wataha: kolega, który ma już cel, i przywołany bossa nie zmieniają śladu", not busy._has_lead and not minion._has_lead)
	check("wataha: krzykacz ma cooldown", a._beh.share_cd > 2.5, str(a._beh.share_cd))
	b._has_lead = false
	b._ai = Enemy.Ai.RETURN
	b._alert = 0.0
	a._beh.shout_sighting(spot)
	check("wataha: w czasie cooldownu drugi krzyk nic nie robi", not b._has_lead)

	# ścieżka percepcji: krzykacz widzi gracza po raz pierwszy → kolega poza zasięgiem wzroku (400 px od gracza) dostaje ślad
	a._beh.share_cd = 0.0
	a._ai = Enemy.Ai.RETURN
	a._target = null
	b._has_lead = false
	b._ai = Enemy.Ai.RETURN
	b._alert = 0.0
	b._alert_cd = 0.0
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.global_position = Vector2(x0 + 150.0, y)
	await get_tree().physics_frame
	await get_tree().physics_frame
	a._perceive_t = 0.0
	a._perceive(0.2)
	check("wataha: pierwszy kontakt wzrokowy w `_perceive` daje znać koledze, który gracza nie widzi", a._target == player and b._has_lead and absf(b._last_known.x - player.global_position.x) < 2.0,
		"cel=%s lead=%s" % [a._target, b._has_lead])
	player.set_physics_process(true)
	player.global_position = Vector2(-4000.0, -4000.0)
	for n in [a, b, c, d, up, far, busy, minion, strip]:
		n.queue_free()
	await get_tree().physics_frame

## Morale watahy w tempie zwykłej walki (zabójstwo co ~1–2 s): dwie zwykłe śmierci jej nie łamią, trzecia w ciągu ~3 s już tak; przewodnik i kolega
## w ciągu 2 s rozbijają resztę, przy powolnym zabijaniu (co 3,5 s) strach zdąży opaść. Przewodnik to od 1.7.916 wilk z flagą `leader`.
## Przed 1.7.440 zanik 0,12/s pozwalał rozbić watahę tylko przy trzech śmierciach w 0,17 s.
func _test_pack_morale() -> void:
	var at := Vector2(FAR_X + 24000.0, -11500.0)
	var pack: Array = []
	for i in 4:
		var t := _spawn("trzosek", at + Vector2(i * 30.0, 0.0))
		_idle_ally(t)
		pack.append(t)
	var kill := func(t: Node) -> void:
		t._beh.on_death()
		t.alive = false
	var wait := func(s: float) -> void:
		for t in pack:
			if t.alive: t._beh.tick_prelude(s)
	# zwykłe śmierci, co 1,5 s
	kill.call(pack[3])
	wait.call(1.5)
	kill.call(pack[2])
	check("wataha/morale: dwie zwykłe śmierci w 1,5 s jeszcze nie łamią watahy", pack[0]._panic == 0.0 and pack[1]._panic == 0.0 and pack[0]._beh.fear > 0.6, "strach %.2f" % pack[0]._beh.fear)
	wait.call(1.5)
	kill.call(pack[1])
	check("wataha/morale: trzecia śmierć 1,5 s później — ostatni ucieka (panika)", pack[0]._panic > 0.0 and pack[0]._beh.fear == 0.0, "panika %.2f" % pack[0]._panic)
	for t in pack:
		t.queue_free()
	await get_tree().physics_frame

	# przewodnik + kolega
	for gap in [2.0, 3.5]:
		pack.clear()
		for i in 4:
			var t := _spawn("trzosek", at + Vector2(i * 30.0, 0.0))
			_idle_ally(t)
			pack.append(t)
		pack[0]._beh.leader = true
		kill.call(pack[0])
		wait.call(gap)
		kill.call(pack[3])                                  # zwykły kolega
		var broke: bool = pack[1]._panic > 0.0 and pack[2]._panic > 0.0
		if gap < 3.0:
			check("wataha/morale: przewodnik i kolega w ciągu 2 s rozbijają resztę", broke, "strach %.2f / %.2f" % [pack[1]._beh.fear, pack[2]._beh.fear])
		else:
			check("wataha/morale: przewodnik i kolega co 3,5 s — strach zdążył opaść, wataha walczy", not broke and pack[1]._beh.fear > 0.9, "strach %.2f" % pack[1]._beh.fear)
		for t in pack:
			t.queue_free()
		await get_tree().physics_frame

# ---------------------------------------------------------------- uczciwe zapowiedzi (ENEMY_PLAN.md F3.6)

func _hit_info(e: Node, stun: float) -> Dictionary:
	return {"amount": 1.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": int(player.player_id), "type": "bullet", "stun": stun}

## Zasadzka Skoczka (raport Skoczek-AAA L3): nie spada na kładkę nad głową gracza — linia wzroku przechodzi przez deski, lądowanie nie.
## Czeka, aż gracz wyjdzie spod kładki; kładka pod stopami gracza i kładka obok drogi spadania nie przeszkadzają.
func _test_skoczek_ambush() -> void:
	var y := -6500.0
	var x := FAR_X + 16900.0
	var strip := _floor(x - 200.0, x + 200.0, y)
	var orig := player.global_position
	var hanger := _spawn("skoczek", Vector2(x, y - 70.0))
	hanger.set_physics_process(false)                    # tylko `tick_hanging` — bez budzenia hałasem, światłem i bliskością
	var plank := _plank(x, y - 30.0, 80.0)
	player.global_position = Vector2(x + 4.0, y)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.global_position = Vector2(x + 4.0, y)
	check("Skoczek/zasadzka: linia wzroku przez kładkę wolna (deski nie zasłaniają)", hanger._clear_line(player))
	check("Skoczek/zasadzka: kładka między nim a graczem — lądowanie nie doleci", not hanger._beh.lands_on(player))
	hanger._beh.tick_hanging(0.1)
	check("Skoczek/zasadzka: nad graczem pod kładką dalej wisi, bez poruszenia", hanger._hanging and not hanger._beh.drop_attack and hanger._beh.stir_t < 0.0)
	plank.queue_free()
	var side := _plank(x + 35.0, y - 30.0, 40.0)         # kładka x+15…x+55: pion pod Skoczkiem wolny, skos do gracza ją przecina
	player.global_position = Vector2(x + 34.0, y)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.global_position = Vector2(x + 34.0, y)
	check("Skoczek/zasadzka: kładka w linii do gracza (po skosie) też zatrzymuje", not hanger._beh.lands_on(player))
	side.queue_free()
	var under := _plank(x, y - 30.0, 80.0)               # gracz stoi na kładce pod Skoczkiem
	player.global_position = Vector2(x + 4.0, y - 30.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	player.global_position = Vector2(x + 4.0, y - 30.0)
	check("Skoczek/zasadzka: kładka pod stopami gracza się nie liczy", hanger._beh.lands_on(player))
	hanger._beh.tick_hanging(0.0)
	hanger._beh.tick_hanging(0.8)
	hanger._beh.tick_hanging(0.2)
	check("Skoczek/zasadzka: gracz pod nim na kładce → poruszenie, puszczenie i spadek", not hanger._hanging and hanger._beh.drop_attack)
	player.global_position = orig
	for n in [hanger, under, strip]:
		n.queue_free()
	await get_tree().physics_frame

## Poruszenie przed zasadzką Skoczka (raport Skoczek-AAA L1, etap 1): strefa 70 px, 0,5–0,7 s sygnału, puszczenie, gdy gracz jest pod nim albo stoi,
## najpierw dłonie (LETGO), potem spadek w pion z poprawką ≤ 20 px/s do miejsca gracza z chwili puszczenia. Kto idzie dalej, mija go; kto się cofnie,
## uspokaja go. Bliskość wiszącego nie budzi. Na końcu prawdziwy spadek: gracz, który przeszedł, bez obrażeń, gracz stojący pod nim — trafiony.
func _test_skoczek_stir() -> void:
	var y := -6500.0
	var x := FAR_X + 17400.0
	var strip := _floor(x - 300.0, x + 300.0, y)
	var orig := player.global_position
	var Amb := load("res://scripts/enemy_ambusher.gd")
	var prev: int = Difficulty.level
	var times := {}
	for lvl in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		Difficulty.set_level(lvl)
		times[lvl] = Amb.stir_time(Difficulty.m("enemy_windup"))
	Difficulty.set_level(prev)
	check("Skoczek/poruszenie: czas 0,7 / 0,6 / 0,5 s (łatwy / normalny / trudny)", is_equal_approx(times[Difficulty.Level.EASY], 0.7)
		and is_equal_approx(times[Difficulty.Level.NORMAL], 0.6) and is_equal_approx(times[Difficulty.Level.HARD], 0.5), str(times))
	var h := _spawn("skoczek", Vector2(x, y - 70.0))
	h.set_physics_process(false)
	var b = h._beh
	var at := func(dx: float, vx: float) -> void:
		player.global_position = Vector2(x + dx, y)
		player.velocity = Vector2(vx, 0.0)
	at.call(-120.0, 95.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	at.call(-120.0, 95.0)
	b.tick_hanging(0.1)
	check("Skoczek/poruszenie: gracz 120 px od niego — spokój", b.stir_t < 0.0 and h._hanging)
	check("Skoczek/poruszenie: wiszącego nie budzi bliskość (`near_mult` 0)", b.near_mult() == 0.0)
	at.call(-65.0, 95.0)
	b.tick_hanging(0.0)
	check("Skoczek/poruszenie: gracz wchodzi w strefę (65 px) — poruszenie, dalej wisi, bit dla klienta", b.stir_t >= 0.0 and h._hanging and b.net_bits() & 1 == 1)
	var d := {}
	b.view_extra(d)
	check("Skoczek/poruszenie: widok dostaje `stir` i kierunek głowy do gracza", bool(d["stir"]) and (d["look"] as Vector3).z > 0.5 and (d["look"] as Vector3).x < 0.0, str(d["look"]))
	at.call(-50.0, 95.0)
	b.tick_hanging(0.7)
	check("Skoczek/poruszenie: po czasie gracz 50 px przed nim w ruchu — jeszcze nie puszcza", h._hanging and b.letgo_t < 0.0)
	at.call(-20.0, 95.0)
	b.tick_hanging(0.02)
	check("Skoczek/poruszenie: gracz pod nim (20 px) — dłonie puszczają, cel spadku = gracz z tej chwili", h._hanging and b.letgo_t > 0.0 and is_equal_approx(b.drop_x, x - 20.0) and b.net_bits() & 2 == 2)
	at.call(10.0, 95.0)
	b.tick_hanging(0.1)
	check("Skoczek/poruszenie: przez LETGO stopy jeszcze trzymają", h._hanging and not b.drop_attack)
	b.tick_hanging(0.1)
	check("Skoczek/poruszenie: po LETGO spada (pobudka `ambush`, lot jako zapowiedź)", not h._hanging and b.drop_attack and h.winding and h.wake_cause == "ambush")
	h.global_position.x = x
	check("Skoczek/lot: poprawka do miejsca gracza najwyżej 20 px/s, zwrot zamrożony", b.tick_phase(0.016, player) and is_equal_approx(h.velocity.x, -20.0) and b.holds_facing(), str(h.velocity.x))
	h.queue_free()

	# wycofanie: gracz wychodzi ze strefy — po LOSE_T spokój i przerwa przed kolejnym poruszeniem; stojący w strefie dostaje zrzut przed siebie
	var h2 := _spawn("skoczek", Vector2(x, y - 70.0))
	h2.set_physics_process(false)
	var b2 = h2._beh
	await get_tree().physics_frame
	at.call(-60.0, 95.0)
	b2.tick_hanging(0.0)
	at.call(-100.0, -95.0)
	b2.tick_hanging(0.3)
	check("Skoczek/poruszenie: gracz cofa się za strefę — jeszcze chwilę poruszony", b2.stir_t >= 0.0)
	b2.tick_hanging(0.2)
	check("Skoczek/poruszenie: po 0,4 s bez gracza się uspokaja", b2.stir_t < 0.0 and h2._hanging)
	at.call(-55.0, 0.0)
	b2.tick_hanging(0.5)
	check("Skoczek/poruszenie: po uspokojeniu 1 s przerwy, zanim znów się poruszy", b2.stir_t < 0.0)
	b2.tick_hanging(0.6)
	b2.tick_hanging(0.0)
	check("Skoczek/poruszenie: po przerwie gracz w strefie — znów poruszony", b2.stir_t >= 0.0)
	b2.tick_hanging(0.7)
	check("Skoczek/poruszenie: gracz stoi 55 px od niego — puszcza strop przed nim", b2.letgo_t > 0.0 and is_equal_approx(b2.drop_x, x - 55.0))
	h2.queue_free()

	# prawdziwy spadek: przechodzący mija go, stojący pod nim jest w zasięgu lądowania (gracz na czas testu niewrażliwy, serca wracają)
	var keep_hp: int = player.hp
	for case in ["walk", "stand"]:
		player._invuln = 10.0
		var h3 := _spawn("skoczek", Vector2(x, y - 70.0))
		await get_tree().physics_frame
		h3.set_physics_process(false)
		var b3 = h3._beh
		var px := -70.0
		at.call(px, 95.0 if case == "walk" else 0.0)
		if case == "stand":
			px = -4.0
			at.call(px, 0.0)
		b3.tick_hanging(0.0)
		h3.set_physics_process(true)
		var landed := false
		for i in 120:
			if case == "walk":
				px += 95.0 / 60.0
			at.call(px, 95.0 if case == "walk" else 0.0)
			await get_tree().physics_frame
			if not h3._hanging and h3.is_on_floor() and not b3.drop_attack:
				landed = true
				break
		var dist := absf(h3.global_position.x - (x + px))
		if case == "walk":
			check("Skoczek/spadek: przechodzący gracz go mija (lądowanie ≥ 16 px od gracza)", landed and dist >= 16.0, "%s, %.1f px" % [landed, dist])
		else:
			check("Skoczek/spadek: gracz stojący pod nim w zasięgu lądowania (< 16 px)", landed and dist < 16.0, "%s, %.1f px" % [landed, dist])
		check("Skoczek/spadek: ląduje w pionie (≤ 12 px od miejsca na stropie)", absf(h3.global_position.x - x) <= 12.0, "%.1f px" % (h3.global_position.x - x))
		h3.queue_free()
		await get_tree().physics_frame
	player.global_position = orig
	player.velocity = Vector2.ZERO
	player.hp = keep_hp
	player._invuln = 0.0
	strip.queue_free()
	await get_tree().physics_frame

## Walka Skoczka na ziemi (raport Skoczek-AAA L2 i A2, etap 2): staje na długość łap, z 40–60 px doskakuje z przysiadu (pazury w locie, jeden cios,
## ugięcie po lądowaniu bez sunięcia), z bliska, z daleka i nad dziurą nie skacze. Po 2–3 ciosach albo po mocnym trafieniu skacze pod strop
## (najwyżej UP_RISE.y px nad stopami), wisi tam w spokoju, głuchy na hałas walki z UP_DEAF, najwyżej UP_MAX razy na życie.
func _test_skoczek_fight() -> void:
	var y := -5800.0
	var x := FAR_X + 23500.0
	var strip := _floor(x - 200.0, x + 200.0, y)
	var roof := _block(Vector2(x, y - 68.0), Vector2(160.0, 16.0))             # spód stropu 60 px nad podłogą: zwis 46 px nad stopami
	var gap_a := _floor(x + 300.0, x + 420.0, y)                               # osobny pas z dziurą 20 px na drodze doskoku, bez stropu
	var gap_b := _floor(x + 440.0, x + 600.0, y)
	var high_floor := _floor(x + 640.0, x + 760.0, y)
	var high := _block(Vector2(x + 700.0, y - 108.0), Vector2(80.0, 16.0))     # strop 100 px nad podłogą: za wysoko na kryjówkę
	var orig := player.global_position
	var keep_hp: int = player.hp
	var keep_light: bool = player.flashlight
	player.flashlight = false                                                  # snop prosto w wiszącego budzi go — tu sprawdzamy tylko hałas
	var s := _spawn("skoczek", Vector2(x - 25.0, y))
	s.set_physics_process(false)
	s._hanging = false
	s.active = true
	var b = s._beh
	var at := func(dx: float) -> void:
		player.global_position = Vector2(x + dx, y)
		player.velocity = Vector2.ZERO
	var ground := func(px: float) -> void:
		s.global_position = Vector2(px, y - 1.0)
		s.velocity = Vector2(0.0, 60.0)
		s.move_and_slide()
	at.call(25.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	ground.call(x - 25.0)
	at.call(25.0)
	check("Skoczek/walka: staje na długość łap (stop_gap 9,5 px przy zasięgu 13), 2–3 ciosy do powrotu pod strop",
		is_equal_approx(b.stop_gap(), 9.5) and b.stop_gap() < float(s._def["reach"]) and b.up_after() in [2, 3], "%.1f / %d" % [b.stop_gap(), b.up_after()])
	check("Skoczek/doskok: gracz 50 px przed nim — doskok", s.is_on_floor() and b.reaches(player, false) and b._leap_next)
	at.call(5.0)
	check("Skoczek/doskok: gracz 30 px — bez doskoku (podchodzi)", not b.reaches(player, false))
	at.call(45.0)
	check("Skoczek/doskok: gracz 70 px — bez doskoku", not b.reaches(player, false))
	at.call(-15.0)
	check("Skoczek/doskok: w zasięgu łap zwykły cios", b.reaches(player, true) and not b._leap_next)
	ground.call(x + 410.0)
	at.call(460.0)
	check("Skoczek/doskok: dziura na drodze — bez doskoku", s.is_on_floor() and not b.reaches(player, false))
	check("Skoczek/strop: bez stropu nad nim nie ma miejsca zwisu", is_nan(b.ceiling_spot()))
	b.strikes = b.up_after()
	check("Skoczek/strop: po ciosach bez stropu walczy dalej, licznik od nowa", not b.tick_phase(0.016, null) and b.phase == b.Phase.NONE and b.strikes == 0)
	ground.call(x + 700.0)
	check("Skoczek/strop: strop 100 px nad podłogą — za wysoko", is_nan(b.ceiling_spot()))
	ground.call(x)
	var spot: float = b.ceiling_spot()
	check("Skoczek/strop: strop 60 px nad podłogą — zwis 46 px nad stopami (spód kafla + 14 jak `_hang_pos`)", is_equal_approx(spot, y - 46.0), "%.1f" % (spot - y))

	# prawdziwy doskok z 50 px: przysiad (zapowiedź), lot z kontaktem pazurów, ugięcie po lądowaniu
	ground.call(x - 25.0)
	at.call(25.0)
	s._cd = 0.0
	b._leap_cd = 0.0
	b.strikes = 0
	s._target = player
	player.hp = 5
	var seq0: int = player.hit_seq
	var wound := false
	var held := true
	var leap_v := Vector2.INF
	var land_frames := 0
	var land_vx := 0.0
	var land_dx := NAN
	s.set_physics_process(true)
	for i in 150:
		at.call(25.0)                                                          # gracz stoi w miejscu
		player._invuln = 0.0                                                   # drugi cios z jednego doskoku byłby widać
		await get_tree().physics_frame
		if s.winding and b._leap_armed:
			wound = true
			held = held and b.holds_facing() and s._facing > 0.0
		if b.phase == b.Phase.LEAP and leap_v == Vector2.INF:
			leap_v = s.velocity
		if b.phase == b.Phase.LAND:
			if land_frames == 0:
				land_dx = player.global_position.x - s.global_position.x
			land_frames += 1
			land_vx = maxf(land_vx, absf(s.velocity.x))
		elif land_frames > 0:
			break
	s.set_physics_process(false)
	check("Skoczek/doskok: przysiad jak zapowiedź ciosu, zwrot zamrożony", wound and held)
	check("Skoczek/doskok: lot do gracza (wybicie 150 px/s)", leap_v != Vector2.INF and leap_v.x > 60.0 and leap_v.y < -120.0 and leap_v.y > -151.0, str(leap_v))
	check("Skoczek/doskok: pazury w locie — jeden cios", player.hit_seq - seq0 == 1 and b._leap_hit, "+%d" % (player.hit_seq - seq0))
	check("Skoczek/doskok: ląduje na długość łap przed graczem (nie w nim), ugięcie ok. 0,12 s bez sunięcia", land_dx > 6.0 and land_dx < 13.0 and land_frames >= 6 and land_frames <= 9 and land_vx == 0.0,
		"%.1f px, %d kl., vx %.1f" % [land_dx, land_frames, land_vx])
	check("Skoczek/doskok: doskok liczy się jako cios, następny po LEAP_CD", b.strikes == 1 and b._leap_cd > 1.5 and not b.reaches(player, false))

	# powrót pod strop po ciosach: skok w pion, bit dla klienta, zwis bez celu, spokój i głuchota
	ground.call(x)
	at.call(25.0)
	s._windup = 0.0
	s.winding = false
	b.strikes = b.up_after()
	var bit := false
	var view_climb := false
	s.set_physics_process(true)
	for i in 60:
		await get_tree().physics_frame
		bit = bit or b.net_bits() & 4 == 4
		var dd := {}
		b.view_extra(dd)
		view_climb = view_climb or bool(dd.get("climb", false))
		if s._hanging:
			break
	s.set_physics_process(false)
	check("Skoczek/powrót: po %d ciosach skacze pod strop (bit dla klienta, widok `climb`)" % b.up_after(), bit and view_climb)
	check("Skoczek/powrót: wisi w miejscu zwisu, uśpiony, bez celu", s._hanging and not s.active and absf(s.global_position.y - (y - 46.0)) < 0.6 and s._target == null and b.ups == 1 and b.strikes == 0,
		"%s %s %.1f" % [s._hanging, s.active, s.global_position.y - y])
	check("Skoczek/powrót: chwilę spokoju i głuchoty na hałas", b._calm_t > 1.0 and b._deaf_t > 1.3 and b.noise_wake_delay(s.global_position) > 1.3)
	s.set_physics_process(true)
	NoiseMgr.add_noise(8.0, s.global_position + Vector2(20.0, 46.0), "test")
	for i in 3:
		await get_tree().physics_frame
	check("Skoczek/powrót: hałas walki w oknie głuchoty nie budzi go ani teraz, ani później", s._hanging and not s.active and s._wake_in == 0.0)
	b._deaf_t = 0.0
	NoiseMgr.add_noise(8.0, s.global_position + Vector2(20.0, 46.0), "test")
	for i in 3:
		await get_tree().physics_frame
		if s.active:
			break
	check("Skoczek/powrót: po głuchocie hałas budzi jak dotąd (spadek w pion)", s.active and s.wake_cause == "noise" and b.drop_attack, s.wake_cause)
	for i in 60:
		await get_tree().physics_frame
		if not b.drop_attack and s.is_on_floor():
			break
	s.set_physics_process(false)

	# mocne trafienie: ogłuszenie ≥ 0,4 s albo ≥ 14 obrażeń wysyła pod strop; pobudka nie odsyła go z powrotem; najwyżej UP_MAX powrotów
	ground.call(x)
	b.phase = b.Phase.NONE
	b._want_up = false
	s.velocity = Vector2.ZERO
	s.take_hit(_hit_info(s, 0.1))
	check("Skoczek/trafienie: słabe trafienie nie odsyła pod strop", not b._want_up)
	check("Skoczek/odskok: słabe trafienie bez odskoku", s.velocity.y == 0.0, str(s.velocity.y))
	s.take_hit(_hit_info(s, 0.5))
	check("Skoczek/trafienie: ogłuszenie 0,5 s — pod strop przy najbliższej okazji", b._want_up)
	check("Skoczek/odskok: mocne trafienie na ziemi — odskok w tył od strzału (A4, %.0f px/s w górę, %.0f px/s w tył), faza z bitem 4 migawki" % [b.HOP_UP, b.HOP_BACK],
		is_equal_approx(s.velocity.y, -b.HOP_UP) and is_equal_approx(s.velocity.x, b.HOP_BACK) and b.phase == b.Phase.HOP and b.net_bits() & 16 != 0, str(s.velocity))
	check("Skoczek/odskok: w locie zwrot z serwera (model nie obraca się tyłem do strzelca)", b.server_facing() and b.holds_facing())
	b.phase = b.Phase.LEAP
	s.velocity = Vector2(80.0, -150.0)
	s.take_hit(_hit_info(s, 0.5))
	var leap_vy: float = s.velocity.y
	b.phase = b.Phase.NONE
	b.drop_attack = true
	s.velocity = Vector2(0.0, 40.0)
	s.take_hit(_hit_info(s, 0.5))
	var drop_vy: float = s.velocity.y
	b.drop_attack = false
	check("Skoczek/odskok: w locie doskoku i spadku bez odskoku", is_equal_approx(leap_vy, -150.0) and is_equal_approx(drop_vy, 40.0), "%.0f / %.0f" % [leap_vy, drop_vy])
	var pull := _hit_info(s, 0.5)
	pull["pull"] = 120.0
	s.velocity = Vector2.ZERO
	s.take_hit(pull)
	check("Skoczek/odskok: linka harpuna ciągnie go do strzelca bez odskoku", b.phase == b.Phase.NONE and s.velocity.y == 0.0 and s.velocity.x < 0.0, str(s.velocity))
	s.velocity = Vector2.ZERO
	s._windup = 0.0
	s.winding = false
	check("Skoczek/trafienie: z ziemi skok pod strop", b.tick_phase(0.016, null) and b.phase == b.Phase.CLIMB and not b._want_up)
	b._attach()
	b._want_up = true
	b.strikes = 2
	s.wake("hit")
	check("Skoczek/trafienie: zrzucony ze stropu kulą nie wraca od razu", s.active and b.drop_attack and not b._want_up and b.strikes == 0 and b.ups == 2)
	b.drop_attack = false
	ground.call(x)
	b.phase = b.Phase.NONE
	var big := _hit_info(s, 0.0)
	big["amount"] = 15.0
	s.take_hit(big)
	check("Skoczek/trafienie: 15 obrażeń naraz też odsyła", b._want_up and s.alive)
	# odskok w fizyce: w tył od strzału, krótko w powietrzu, potem ugięcie jak po doskoku (powrotów pod strop już nie ma: UP_MAX)
	ground.call(x)
	b.phase = b.Phase.NONE
	var hop_x: float = s.global_position.x
	s.set_physics_process(true)
	s.take_hit(_hit_info(s, 0.5))
	var hop_air := 0
	var hop_land := false
	for i in 40:
		await get_tree().physics_frame
		if b.phase == b.Phase.HOP:
			hop_air += 1
		elif b.phase == b.Phase.LAND:
			hop_land = true
			break
	var hop_dx: float = s.global_position.x - hop_x
	s.set_physics_process(false)
	check("Skoczek/odskok: w fizyce %.1f px w tył, %d klatek w locie, potem ugięcie" % [hop_dx, hop_air], hop_land and hop_dx >= 5.0 and hop_dx <= 16.0 and hop_air >= 8 and hop_air <= 18)
	b.phase = b.Phase.NONE
	s.velocity = Vector2.ZERO
	b.strikes = b.up_after()
	check("Skoczek/powrót: po %d powrotach walczy już na ziemi" % b.UP_MAX, not b.tick_phase(0.016, null) and b.phase == b.Phase.NONE)

	# głos (etap 3, S1): własna rodzina zamiast głosu Trzoska; zapowiedź spadku to wrzask, ciosu i doskoku — klekot; spadek idzie do klientów
	# bitem 3 migawki; syk raz na początku poruszenia pod stropem (`present`, u każdego peera)
	var fam := {"attack": ["skoczek_attack", 3], "shriek": ["skoczek_shriek", 2], "hiss": ["skoczek_hiss", 3], "death": ["skoczek_death", 2]}
	var voiced := true
	for ev in fam:
		var vo: Array = EnemyDefs.voice("skoczek", ev)
		voiced = voiced and vo.size() == 4 and String(vo[0]) == String(fam[ev][0]) and Audio.variant(String(vo[0]), int(vo[1])) == int(fam[ev][1]) - 1
	check("Skoczek/głos: własna rodzina — syk, wrzask, klekot, pisk (wszystkie warianty w manifeście)", voiced)
	check("Skoczek/głos: stukot pazurów i chrzęst lądowania w manifeście", Audio.variant("skoczek_step", 5) == 4 and Audio.variant("skoczek_land", 2) == 1)
	b.drop_attack = true
	var drop_voice: String = b.windup_voice()
	var drop_bits: int = b.net_bits()
	b.drop_attack = false
	check("Skoczek/głos: zapowiedź spadku — wrzask, ciosu i doskoku — klekot; spadek w bicie 3 migawki",
		drop_voice == "shriek" and b.windup_voice() == "attack" and drop_bits & 8 != 0 and b.net_bits() & 8 == 0, "%s / %d" % [drop_voice, drop_bits])
	b.apply_net_bits(8)
	var client_drop: bool = b._drop_bit
	b.apply_net_bits(0)
	check("Skoczek/głos: klient czyta spadek z migawki", client_drop and not b._drop_bit)
	var washed := _spawn("skoczek", s.global_position)
	washed.set_physics_process(false)
	check("Skoczek/restart: licznik zmywania ran idzie w migawce i nie rusza reszty bitów", _wash_net(washed))
	washed.queue_free()
	s.active = false
	b.stir_t = 0.0
	b._hissed = false
	b.present(0.016)
	var hiss_on: bool = b._hissed
	b.stir_t = -1.0
	b.present(0.016)
	check("Skoczek/głos: syk na początku poruszenia, po uspokojeniu gotów na następny", hiss_on and not b._hissed)
	s.active = true
	player.global_position = orig
	player.velocity = Vector2.ZERO
	player.hp = keep_hp
	player._invuln = 0.0
	player.flashlight = keep_light
	for n in [s, strip, roof, gap_a, gap_b, high_floor, high]:
		n.queue_free()
	await get_tree().physics_frame

## Kładka jednokierunkowa jak `=` / `-` z mapy (level.gd: warstwa Layers.PLATFORM, deska 4 px pod wierzchem kafla), wierzch na `top`.
func _plank(cx: float, top: float, w: float) -> StaticBody2D:
	var b := StaticBody2D.new()
	b.collision_layer = 16
	b.collision_mask = 0
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(w, 4.0)
	cs.shape = r
	cs.one_way_collision = true
	b.add_child(cs)
	b.global_position = Vector2(cx, top + 2.0)
	level.add_child(b)
	return b

## Mocne ogłuszenie (≥ 0,4 s) przerywa zwykły cios w trakcie zapowiedzi i daje wrogowi przerwę; słabe trafienie, zapowiedzi specjalne Wołka,
## krzyk Podsłuchacza i przemiana Mimika (bez celu ciosu) nie są przerywane.
func _test_windup_interrupt() -> void:
	var y := -7500.0
	var strip := _floor(FAR_X + 16000.0, FAR_X + 16600.0, y)
	var jumper := _spawn("skoczek", Vector2(FAR_X + 16500.0, y))
	jumper.set_physics_process(false)
	jumper._beh.land_hit()
	check("Skoczek/widok: lądowanie zasadzki ma jawny kontakt pounce", jumper.visual_attack_seq == 1 and jumper.view_info()["attack_action"] == "pounce")
	jumper.queue_free()
	var e := _spawn("trzosek", Vector2(FAR_X + 16100.0, y))
	e.set_physics_process(false)
	e._windup = 0.3
	e._windup_target = player
	e.winding = true
	e.take_hit(_hit_info(e, 0.1))
	check("zapowiedź: słabe trafienie jej nie przerywa", e._windup > 0.0 and e.winding and e._windup_target == player)
	e.take_hit(_hit_info(e, 0.5))
	check("zapowiedź: ogłuszenie 0,5 s przerywa cios (bez zapowiedzi, bez celu)", e._windup == 0.0 and not e.winding and e._windup_target == null)
	check("zapowiedź: po przerwaniu przerwa przed kolejnym ciosem", e._cd >= 0.5, str(e._cd))
	check("widok: ogłuszenie podczas aktywnego błysku nie wysyła zdarzenia ciosu", e.visual_attack_seq == 0)
	e._windup_target = null
	e._resolve_attack()
	check("widok: chybiony rozstrzygnięty cios ma jawne zdarzenie", int(e.view_info()["attack_seq"]) == 1)
	e._visual_attack(7, "throw")
	e._visual_attack(3, "charge")
	check("widok: obserwator ignoruje spóźniony numer zdarzenia", e.visual_attack_seq == 7)
	check("widok: starszy numer nie zmienia rodzaju ataku", e.view_info()["attack_action"] == "throw")
	var w := _spawn("wolek", Vector2(FAR_X + 16200.0, y))
	w.set_physics_process(false)
	w._windup = 0.3
	w._windup_target = player
	w.winding = true
	w._sp = 1                                              # zapowiedź szarży
	w.take_hit(_hit_info(w, 0.8))
	check("zapowiedź: szarża Wołka (stan specjalny) nie jest przerywana", w._windup > 0.0 and w.winding)
	var l := _spawn("podsluchacz", Vector2(FAR_X + 16300.0, y))
	l.set_physics_process(false)
	l._windup = 0.5
	l._windup_target = player
	l.winding = true
	l.take_hit(_hit_info(l, 0.8))
	check("zapowiedź: krzyk Podsłuchacza nie jest przerywany ogłuszeniem", l._windup > 0.0)
	var m := _spawn("mimik", Vector2(FAR_X + 16400.0, y))
	m.set_physics_process(false)
	m._windup = 0.35
	m._windup_target = null
	m.winding = true
	m._interrupt_windup()
	check("zapowiedź: przemiana Mimika (bez celu ciosu) nie jest przerywana", m._windup > 0.0 and m.winding)
	for n in [e, w, l, m, strip]:
		n.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- Dyrektor: grupy wędrowców (ENEMY_PLAN.md F3.7)

## Tabela zestawów, limit grup, sprzątanie uśpionych poza polem widzenia. Dyrektor stoi (`set_process(false)`), metody woła test.
func _test_director() -> void:
	var D := Director
	var table: Array = D.GROUPS
	var legacy := [[60.0, ["trzosek", "trzosek"]], [25.0, ["trzosek", "trzosek", "trzosek"]], [15.0, ["slepiec"]]]        # stary format wpisów (bez okien) działa jak dotąd
	check("dyrektor: tabela bez okien jak dotąd — 0,59 → 2 Trzoski, 0,61 → 3, 0,86 → Ślepiec",
		D.pick_group(legacy, 0.0) == ["trzosek", "trzosek"] and D.pick_group(legacy, 0.59) == ["trzosek", "trzosek"] and D.pick_group(legacy, 0.61).size() == 3
		and D.pick_group(legacy, 0.84).size() == 3 and D.pick_group(legacy, 0.86) == ["slepiec"] and D.pick_group(legacy, 0.999) == ["slepiec"])
	check("dyrektor: wagi względne (nie muszą dawać 100)", D.pick_group([[1.0, ["a"]], [3.0, ["b"]]], 0.1) == ["a"] and D.pick_group([[1.0, ["a"]], [3.0, ["b"]]], 0.3) == ["b"])
	var copy: Array = D.pick_group(table, 0.0)
	copy.append("x")
	check("dyrektor: zwrócony zestaw to kopia (tabela się nie psuje)", D.pick_group(table, 0.0).size() == 2)
	check("dyrektor: mapa bez własnej tabeli dostaje domyślną, mapa z własną — swoją", D.groups_for("nieznana") == D.GROUPS and D.groups_for("z1_m3") == D.GROUPS_BY_MAP["z1_m3"])
	var Defs := load("res://scripts/enemy_defs.gd")
	var bad := []
	var tables: Array = [D.GROUPS]
	for m in D.GROUPS_BY_MAP:
		tables.append(D.GROUPS_BY_MAP[m])
	for t in tables:
		for g in t:
			for k in g[1]:
				if not Defs.has(String(k)):
					bad.append(String(k))
	check("dyrektor: każdy rodzaj w tabelach zestawów istnieje w enemy_defs.gd", bad.is_empty(), str(bad))

	# limit grup: liczą się grupy z żywym członkiem na liście
	var r0 := D._roamers.duplicate()
	var g0 := D._groups.duplicate()
	D._roamers.assign(["R1", "R2", "R3"])
	D._groups.assign([["R1", "R2"], ["R3"]])
	check("dyrektor: dwie grupy z żywymi członkami → live_groups = 2 (= MAX_GROUPS, nowej nie wolno)", D.live_groups() == 2 and D.live_groups() >= D.MAX_GROUPS)
	D._roamers.erase("R3")
	check("dyrektor: grupa bez żywych znika z liczenia → 1 (nowa wolno)", D.live_groups() == 1 and D._groups.size() == 1)
	D._roamers.clear()
	check("dyrektor: bez wędrowców → 0 grup", D.live_groups() == 0 and D._groups.is_empty())
	D._roamers.assign(r0)
	D._groups.assign(g0)

	# sprzątanie uśpionych: po ROAMER_IDLE_DESPAWN s poza polem widzenia znikają; blisko, w linii wzroku i aktywni zostają
	var y := -8000.0
	var strip := _floor(FAR_X + 17000.0, FAR_X + 18200.0, y)
	var wall := _block(Vector2(FAR_X + 17500.0, y - 30.0), Vector2(4.0, 60.0))
	var left := FAR_X + 17100.0
	var hidden := _spawn("trzosek", Vector2(left, y))            # za ścianą, 500 px od gracza
	var close := _spawn("trzosek", Vector2(FAR_X + 17900.0, y))  # 100 px od gracza
	var seen := _spawn("trzosek", Vector2(FAR_X + 18150.0, y))   # 350 px? bliżej niż SPAWN_DIST_MIN — blisko
	var awake := _spawn("trzosek", Vector2(left + 20.0, y))      # aktywny — nie znika
	for e in [hidden, close, seen, awake]:
		e.set_physics_process(false)
		e.add_to_group("roamers")
		e.active = false
	awake.active = true
	hidden.name = "RoamerT1"
	close.name = "RoamerT2"
	seen.name = "RoamerT3"
	awake.name = "RoamerT4"
	D._roamers.assign(["RoamerT1", "RoamerT2", "RoamerT3", "RoamerT4"])
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.global_position = Vector2(FAR_X + 17800.0, y)
	await get_tree().physics_frame
	await get_tree().physics_frame
	D._cleanup([player], 20.0)
	check("dyrektor: przed ROAMER_IDLE_DESPAWN nikt nie znika", D._roamers.size() == 4, str(D._roamers))
	D._cleanup([player], 30.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("dyrektor: uśpiony za ścianą (> 380 px, bez linii wzroku) po 50 s znika", level.get_node_or_null("RoamerT1") == null and not D._roamers.has("RoamerT1"))
	check("dyrektor: uśpiony blisko gracza, uśpiony w zasięgu i aktywny zostają",
		level.get_node_or_null("RoamerT2") != null and level.get_node_or_null("RoamerT3") != null and level.get_node_or_null("RoamerT4") != null and D._roamers.size() == 3, str(D._roamers))
	D._roamers.assign(r0)
	D._groups.assign(g0)
	D._idle.clear()
	player.set_physics_process(true)
	player.global_position = Vector2(-4000.0, -4000.0)
	for n in [close, seen, awake, strip, wall]:
		if is_instance_valid(n):
			n.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- Dyrektor: kleszcze (ENEMY_PLAN.md F3.4)

## Nowa grupa wędrowców wychodzi z przeciwnej strony niż poprzednia (drużyna atakowana z dwóch stron bez przenikania wrogów przez gracza);
## gdy po tamtej stronie nie ma miejsca, po PINCER_TRIES próbach wolno z dowolnej.
func _test_pincer() -> void:
	var D := Director
	check("kleszcze: bez poprzedniej grupy (avoid 0) wolno z każdej strony", D.pincer_side_ok(0.0, 300.0, 0) and D.pincer_side_ok(0.0, -300.0, 0))
	check("kleszcze: poprzednia grupa z prawej (+1) → wolno tylko z lewej", D.pincer_side_ok(1.0, -300.0, 0) and not D.pincer_side_ok(1.0, 300.0, 0))
	check("kleszcze: poprzednia grupa z lewej (−1) → wolno tylko z prawej", D.pincer_side_ok(-1.0, 300.0, 0) and not D.pincer_side_ok(-1.0, -300.0, 0))
	check("kleszcze: po PINCER_TRIES próbach wolno z tej samej strony (brak miejsca po drugiej)", D.pincer_side_ok(1.0, 300.0, D.PINCER_TRIES) and not D.pincer_side_ok(1.0, 300.0, D.PINCER_TRIES - 1))

	var y := -9500.0
	var near := Vector2(FAR_X + 20000.0, y)
	var r0 := D._roamers.duplicate()
	var a := _spawn("trzosek", near + Vector2(400.0, 0.0))             # poprzednia grupa: 400 px na prawo
	var b := _spawn("trzosek", near + Vector2(500.0, 0.0))
	var far := _spawn("trzosek", near + Vector2(-2000.0, 0.0))         # daleko po lewej: poza PINCER_R, nie liczy się
	var dead := _spawn("trzosek", near + Vector2(-300.0, 0.0))         # martwy: nie liczy się
	for e in [a, b, far, dead]:
		e.set_physics_process(false)
	a.name = "RoamerP1"
	b.name = "RoamerP2"
	far.name = "RoamerP3"
	dead.name = "RoamerP4"
	dead.alive = false
	D._roamers.assign(["RoamerP1", "RoamerP2", "RoamerP3", "RoamerP4"])
	check("kleszcze: żywi wędrowcy z prawej w PINCER_R → strona +1 (daleki i martwy się nie liczą)", D._roamer_side(level, near) == 1.0, str(D._roamer_side(level, near)))
	a.global_position = near + Vector2(10.0, 0.0)                      # tuż pod graczem: |średnia| < PINCER_MIN_DX
	b.global_position = near + Vector2(-20.0, 0.0)
	check("kleszcze: wędrowcy tuż pod graczem nie wyznaczają strony", D._roamer_side(level, near) == 0.0)
	D._roamers.clear()
	check("kleszcze: bez wędrowców strona 0", D._roamer_side(level, near) == 0.0)
	D._roamers.assign(r0)
	for n in [a, b, far, dead]:
		n.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- Wołek: rzut w górę i w dół; Ślepiec: przeszukiwanie i rzut na dźwięk

const PROP_SCRIPT := preload("res://scripts/prop.gd")

func _crate_at(pos: Vector2) -> RigidBody2D:
	var pr: RigidBody2D = PROP_SCRIPT.new()
	pr.kind = "crate"
	level.add_child(pr)
	pr.global_position = pos
	pr.freeze = true                                       # skrzynia stoi w miejscu (bez fizyki), test sprawdza tylko decyzję Wołka
	return pr

## Wołek z skrzynią przy sobie zaczyna rzut także wobec gracza na półce nad nim i w dole pod nim (do THROW_DY_MAX), a poza zakresem albo za ścianą nie.
func _test_wolek_throw_vertical() -> void:
	var y := -10000.0
	var strip := _floor(FAR_X + 21000.0, FAR_X + 21208.0, y)                   # półka Wołka kończy się 8 px przed nim (krawędź), żeby rzut w dół nie przechodził przez podłogę
	var strip2 := _floor(FAR_X + 21260.0, FAR_X + 21500.0, y + 100.0)         # niższy poziom po drugiej stronie krawędzi
	var x0 := FAR_X + 21200.0
	var w := _spawn("wolek", Vector2(x0, y))
	w.set_physics_process(false)
	var crate := _crate_at(Vector2(x0 + 18.0, y - 7.0))     # w miejscu chwytu (`grab.dx`): zapowiedź od razu, bez podejścia (stan 6)
	var dummy := Node2D.new()                              # cel: wystarczy pozycja (`_bruiser_tick` czyta tylko `global_position`)
	level.add_child(dummy)
	await get_tree().physics_frame
	await get_tree().physics_frame
	w._beh.throw_cd = 0.0
	w._beh.charge_cd = 99.0                                    # bez szarży — sprawdzamy sam rzut
	dummy.global_position = Vector2(x0 + 120.0, y - 100.0)  # półka 100 px nad nim, 120 px w bok
	check("Wołek: gracz na półce 100 px nad nim → zaczyna rzut skrzynią", w._beh.tick_phase(0.016, dummy) and w._sp == 3, "sp=%d" % w._sp)
	w._sp = 0
	w.winding = false
	w._beh.throw_cd = 0.0
	dummy.global_position = Vector2(x0 + 120.0, y + 100.0)  # 100 px niżej (po drugiej stronie podłogi pomiarowej — tylko pozycja, bez fizyki)
	check("Wołek: gracz 100 px niżej (na niższym poziomie za krawędzią) → też rzut", w._beh.tick_phase(0.016, dummy) and w._sp == 3, "sp=%d" % w._sp)
	w._sp = 0
	w.winding = false
	w._beh.throw_cd = 0.0
	dummy.global_position = Vector2(x0 + 20.0, y - 90.0)    # prawie nad nim (ax < 60) na półce
	check("Wołek: gracz prawie nad nim (ax < 60) na półce → rzut", w._beh.tick_phase(0.016, dummy) and w._sp == 3, "sp=%d" % w._sp)
	w._sp = 0
	w.winding = false
	w._beh.throw_cd = 0.0
	dummy.global_position = Vector2(x0 + 120.0, y - 300.0)  # za wysoko (> THROW_DY_MAX)
	check("Wołek: za wysoko (300 px) → bez rzutu", not w._beh.tick_phase(0.016, dummy) and w._sp == 0)
	w._beh.throw_cd = 0.0
	dummy.global_position = Vector2(x0 + 400.0, y - 60.0)   # za daleko w poziomie
	check("Wołek: za daleko w poziomie → bez rzutu", not w._beh.tick_phase(0.016, dummy) and w._sp == 0)
	w._beh.throw_cd = 5.0
	dummy.global_position = Vector2(x0 + 120.0, y - 100.0)
	check("Wołek: w czasie cooldownu rzutu nie zaczyna", not w._beh.tick_phase(0.016, dummy) and w._sp == 0)
	w._beh.throw_cd = 0.0
	var wall := _block(Vector2(x0 + 60.0, y - 80.0), Vector2(6.0, 120.0))     # ściana na linii rzutu
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("Wołek: ściana na linii rzutu → bez rzutu", not w._beh.tick_phase(0.016, dummy) and w._sp == 0)
	for n in [w, crate, dummy, wall, strip, strip2]:
		n.queue_free()
	await get_tree().physics_frame

## Etap 4 (raport Wolek-AAA L5): po skrzynię Wołek podchodzi (stan 6) tempem chodu na `grab.dx` px od jej środka, bez przestrzelenia, i dopiero tam zaczyna
## zapowiedź (stan 3) — zwrócony ku skrzyni, a od `grab.turn` zapowiedzi ku celowi; lot skrzyni i głazu zaczyna się z dłoni (`grab.crate` / `grab.rock`),
## przy murze tuż przed nim — z osi ciała. Rezygnuje, gdy nie dojdzie w `grab.time` s (i pomija tę skrzynię przez `grab.skip` s), gdy skrzynia zniknie
## albo stoi na niej gracz; pełna równowaga przerywa podejście. Rzeźnik (bez pola `grab`) zostaje przy dawnym zachowaniu.
func _test_wolek_crate_grab() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var g: Dictionary = Defs.DEFS["wolek"]["grab"]
	var gdx := float(g["dx"])
	var y := -18500.0
	var strip := _floor(FAR_X + 40000.0, FAR_X + 40600.0, y)
	var x0 := FAR_X + 40200.0
	var w := _spawn("wolek", Vector2(x0, y))
	w.set_physics_process(false)
	var crate := _crate_at(Vector2(x0 + 56.0, y))
	var dummy := Node2D.new()
	level.add_child(dummy)
	dummy.global_position = Vector2(x0 + 200.0, y)
	for i in 3:
		await get_tree().physics_frame
	w._beh.charge_cd = 99.0
	w._beh.throw_cd = 0.0
	w._beh.boulder_cd = 99.0
	w._facing = -1.0
	check("chwyt/start: skrzynia 56 px przed nim → podejście (stan 6), bez obwódki i bez nazwy skrzyni w kontrakcie",
		w._beh.tick_phase(0.016, dummy) and w._sp == 6 and not w.winding and w.throw_crate_name == "" and w._beh.sp_crate == crate and w._beh.grab_side == -1.0,
		"sp=%d side=%.0f" % [w._sp, w._beh.grab_side])
	w.active = true                                            # w walce (fazę specjalną liczy tylko aktywny wróg)
	check("chwyt/start: podejście to faza specjalna AI (SPECIAL)", w._derive_ai_state() == Enemy.Ai.SPECIAL, Enemy.AI_NAMES[w._derive_ai_state()])

	# podejście tempem chodu, bez przestrzelenia miejsca chwytu
	var speed := float(Defs.DEFS["wolek"]["speed"]) * Difficulty.m("enemy_speed")
	var spot := x0 + 56.0 - gdx
	var max_v := 0.0
	var max_x := -INF
	var t := 0.0
	var dt := 1.0 / 60.0
	while t < 3.0 and w._sp == 6:
		await get_tree().physics_frame
		if not w._beh.tick_phase(dt, dummy):
			break
		max_v = maxf(max_v, absf(w.velocity.x))
		w._apply_gravity(dt)
		w._slide()
		w._update_facing()
		max_x = maxf(max_x, w.global_position.x)
		t += dt
	var arrive := t
	check("chwyt/podejście: dochodzi i zaczyna zapowiedź rzutu skrzynią z nazwą skrzyni (W5)", w._sp == 3 and w.winding and w.throw_crate_name == String(crate.name) and not w._beh.sp_boulder,
		"sp=%d t=%.2f" % [w._sp, t])
	check("chwyt/podejście: staje %.0f px od środka skrzyni (±0,5 px — dłonie w jej środku), nie wchodzi dalej" % gdx, absf(w.global_position.x - spot) <= Bruiser.GRAB_ARRIVE + 0.05 and max_x <= spot + 0.5,
		"x-spot=%.1f max=%.1f" % [w.global_position.x - spot, max_x - spot])
	check("chwyt/podejście: tempem zwykłego chodu (nie szybciej) i w czasie krótszym niż limit", max_v <= speed * 1.01 and arrive < float(g["time"]) and arrive > (56.0 - gdx) / speed * 0.95,
		"v=%.1f/%.1f t=%.2f" % [max_v, speed, arrive])
	check("chwyt/podejście: idąc patrzy na skrzynię", w._facing == 1.0)
	check("chwyt/zapowiedź: zwrot liczy serwer (`server_facing`), a na początku patrzy na skrzynię", w._beh.server_facing() and w._beh.look_at_point() == crate.global_position)

	# zwrot ku celowi za plecami w połowie zapowiedzi
	dummy.global_position = Vector2(x0 - 150.0, y)
	w._beh.sp_dir = -1.0
	w._beh.sp_t = w._beh.sp_duration * (1.0 - float(g["turn"]) * 0.5)
	w._update_facing()
	var face_early: float = w._facing
	w._beh.sp_t = w._beh.sp_duration * (1.0 - float(g["turn"]) - 0.05)
	w._update_facing()
	check("chwyt/zwrot: cel za plecami — do `grab.turn` zapowiedzi zwrócony ku skrzyni, potem ku celowi", face_early == 1.0 and w._facing == -1.0, "early=%.0f late=%.0f" % [face_early, w._facing])
	check("chwyt/zwrot: klient zna zwrot z `_sync` (kierunek serwera w obrazie)", w._beh.server_facing())

	# punkt wyrzutu z dłoni: skrzynia i głaz
	var f_r: Vector2 = w._beh._throw_from(1.0, false)
	var f_l: Vector2 = w._beh._throw_from(-1.0, false)
	var b_r: Vector2 = w._beh._throw_from(1.0, true)
	var pc: Vector2 = g["crate"]
	var pr: Vector2 = g["rock"]
	check("chwyt/wyrzut: skrzynia z dłoni (`grab.crate`) w obie strony, głaz z prawej dłoni (`grab.rock`)",
		f_r.distance_to(w.global_position + pc) < 0.01 and f_l.distance_to(w.global_position + Vector2(-pc.x, pc.y)) < 0.01 and b_r.distance_to(w.global_position + pr) < 0.01,
		"%s %s %s" % [f_r - w.global_position, f_l - w.global_position, b_r - w.global_position])
	w._beh.sp_dir = 1.0
	dummy.global_position = Vector2(x0 + 200.0, y)
	w._beh.sp_t = 0.001
	w._beh.tick_phase(0.016, dummy)
	check("chwyt/wyrzut: rzut przenosi skrzynię do dłoni i nadaje jej lot", w._sp == 0 and crate.thrown_t > 0.0 and (crate.get("_throw_pos") as Vector2).distance_to(w.global_position + pc) < 0.01,
		"%s" % [(crate.get("_throw_pos") as Vector2) - w.global_position])
	var wall := _block(w.global_position + Vector2(16.0, -20.0), Vector2(4.0, 40.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("chwyt/wyrzut: mur tuż przed dłonią → rzut znad głowy z osi ciała (jak dawniej)", w._beh._throw_from(1.0, false).distance_to(w.global_position + Vector2(0.0, -26.0)) < 0.01)
	wall.queue_free()
	crate.queue_free()
	await get_tree().physics_frame

	# nie doszedł w `grab.time` s (stoi w miejscu — przeszkoda): rezygnuje i pomija tę skrzynię
	var c2 := _crate_at(Vector2(w.global_position.x + 50.0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	w._beh.throw_cd = 0.0
	w.winding = false
	dummy.global_position = Vector2(w.global_position.x + 180.0, y)
	w._beh.tick_phase(0.016, dummy)
	var began: bool = w._sp == 6
	t = 0.0
	while t < float(g["time"]) + 0.3 and w._sp == 6:
		w._beh.tick_phase(dt, dummy)                         # bez `_slide` — nie rusza się z miejsca
		t += dt
	check("chwyt/limit: utknął → po `grab.time` s rezygnuje, przerwa rzutu ≥ 1 s, ta skrzynia pominięta przez `grab.skip` s",
		began and w._sp == 0 and w._beh.sp_crate == null and absf(t - float(g["time"])) < 0.05 and w._beh.throw_cd >= 1.0 and w._beh.skip_crate == c2 and is_equal_approx(w._beh.skip_t, float(g["skip"])),
		"began=%s sp=%d t=%.2f cd=%.2f" % [began, w._sp, t, w._beh.throw_cd])
	check("chwyt/limit: pominiętej skrzyni nie wybiera, póki trwa `grab.skip`", w._beh._find_crate() == null)
	w._beh.skip_t = 0.0
	check("chwyt/limit: po `grab.skip` znów ją widzi", w._beh._find_crate() == c2)

	# gracz na skrzyni: Wołek jej nie podnosi; skrzynia zajęta w trakcie podejścia — rezygnuje bez pomijania
	var orig := player.global_position
	player.global_position = c2.global_position + Vector2(0.0, -14.0)
	check("chwyt/gracz: na skrzyni stoi gracz → nie wybiera jej", w._beh._find_crate() == null)
	player.global_position = orig
	w._beh.throw_cd = 0.0
	w._beh.tick_phase(0.016, dummy)
	began = w._sp == 6
	player.global_position = c2.global_position + Vector2(0.0, -14.0)
	var took: bool = w._beh.tick_phase(dt, dummy)
	player.global_position = orig
	check("chwyt/gracz: gracz wskoczył na skrzynię w trakcie podejścia → rezygnuje (bez pomijania skrzyni)", began and not took and w._sp == 0 and w._beh.skip_t == 0.0)

	# cel znika z oczu (idzie po skrzynię plecami do gracza): podejście trwa z celem z chwili decyzji, a bez żywego celu — rezygnuje
	w._beh.throw_cd = 0.0
	w._beh.tick_phase(0.016, dummy)
	began = w._sp == 6
	var kept: bool = w._beh.tick_phase(dt, null) and w._sp == 6
	var aim_kept: bool = w._beh._throw_target(null) == dummy
	w._beh.sp_target = null
	took = w._beh.tick_phase(dt, null)
	check("chwyt/cel: gracz zniknął z oczu w trakcie podejścia → idzie dalej z zapamiętanym celem; bez niego rezygnuje",
		began and kept and aim_kept and not took and w._sp == 0, "began=%s kept=%s aim=%s took=%s" % [began, kept, aim_kept, took])

	# skrzynia znika w trakcie podejścia
	w._beh.throw_cd = 0.0
	w._beh.tick_phase(0.016, dummy)
	began = w._sp == 6
	c2.exploded = true
	took = w._beh.tick_phase(dt, dummy)
	c2.exploded = false
	check("chwyt/skrzynia: rozbita w trakcie podejścia → rezygnuje", began and not took and w._sp == 0 and w._beh.sp_crate == null)

	# równowaga (L1) przerywa podejście
	w._beh.throw_cd = 0.0
	w._beh.tick_phase(0.016, dummy)
	began = w._sp == 6
	var broke: bool = w._beh.poise_break(0.8)
	check("chwyt/równowaga: pełna równowaga w podejściu → zachwiany (stan 4), skrzynia puszczona, przerwa rzutu",
		began and broke and w._sp == 4 and w._beh.sp_crate == null and w._beh.throw_cd >= Bruiser.THROW_CD * Difficulty.m("enemy_cd") * 0.5 - 0.01)
	w._sp = 0
	w.winding = false

	# skrzynia za wysoko (poza `grab.dy`): obraz nie chwyta jej z gruntu, więc jej nie wybiera
	c2.global_position = Vector2(c2.global_position.x, y - float(g["dy"]) - 4.0)
	check("chwyt/poziom: skrzynia ponad `grab.dy` px nad stopami → nie wybiera jej", w._beh._find_crate() == null)

	# Rzeźnik: bez pola `grab` (nie rzuca), zwrot z ruchu
	var r := _spawn("rzeznik", Vector2(x0 - 150.0, y))
	r.set_physics_process(false)
	await get_tree().physics_frame
	r._sp = 3
	check("chwyt/Rzeźnik: bez pola `grab` — zwrot z ruchu, wyrzut jak dawniej (10 px przed osią)",
		not Defs.DEFS["rzeznik"].has("grab") and not r._beh.server_facing() and not is_finite(r._beh.look_at_point().x) and r._beh._throw_from(1.0).distance_to(r.global_position + Vector2(10.0, -26.0)) < 0.01)
	r._sp = 0
	for n in [w, c2, dummy, strip, r]:
		n.queue_free()
	await get_tree().physics_frame

## Ślepiec: po dojściu na ślad przeszukuje okolicę zamiast stać, a głośny dźwięk blisko uruchamia zapowiedź i rzut w jego stronę.
func _test_slepiec_mechanics() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var cfg: Dictionary = Defs.DEFS["slepiec"]["lunge"]
	check("Ślepiec: rzut na dźwięk — głośny i blisko tak, cichy albo za daleko (> 300 px) nie, rodzaj bez pola `lunge` nie",
		Blind.lunge_triggers(cfg, 3.0, 100.0) and not Blind.lunge_triggers(cfg, 0.6, 100.0) and Blind.lunge_triggers(cfg, 3.0, 250.0) and not Blind.lunge_triggers(cfg, 3.0, 400.0) and not Blind.lunge_triggers({}, 9.0, 10.0))
	var y := -10500.0
	var strip := _floor(FAR_X + 22000.0, FAR_X + 23000.0, y)
	var x0 := FAR_X + 22500.0
	var e := _spawn("slepiec", Vector2(x0, y))
	await get_tree().physics_frame
	await get_tree().physics_frame

	# przeszukiwanie: aktywny ze śladem 5 px obok chodzi po okolicy (± sweep), zamiast stać, i po `search` s rezygnuje
	e.active = true
	e._lead_at(e.global_position + Vector2(5.0, 0.0))
	var lo := x0
	var hi := x0
	var t := 0.0
	while t < 3.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		lo = minf(lo, e.global_position.x)
		hi = maxf(hi, e.global_position.x)
	var amp: float = Defs.DEFS["slepiec"]["sweep"]
	check("Ślepiec: przeszukuje okolicę śladu (w 3 s przeszedł ponad 40 px, nie dalej niż ±sweep od śladu)", hi - lo > 40.0 and lo >= x0 + 5.0 - amp - 12.0 and hi <= x0 + 5.0 + amp + 12.0, "%.0f … %.0f (ślad %.0f, ±%.0f)" % [lo, hi, x0 + 5.0, amp])
	check("Ślepiec: w trakcie szukania stan search", e.ai_name() == "search", e.ai_name())
	t = 0.0
	while t < 5.0 and e._has_lead:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	check("Ślepiec: po czasie szukania (6 s, dłuższym niż domyślne 3,5 s) rezygnuje ze śladu", not e._has_lead, "has_lead=%s po łącznie ≈ %.1f s" % [e._has_lead, 3.0 + t])

	# rzut na głośny dźwięk 100 px na prawo (bez nawigacji po mapie: wołamy wprost `_maybe_lunge`)
	e._beh.lunge_cd = 0.0
	e._target = null
	e.global_position.x = x0
	var src := Vector2(x0 + 100.0, y)
	e._lead_at(src)
	e._beh.maybe_lunge(src, 100.0, 3.0)
	check("Ślepiec: głośny dźwięk 100 px obok → zapowiedź (alert) i oczy w widoku", e.ai_name() == "alert" and bool(e.view_info()["alert"]) and e._beh.lunge_wind > 0.0, "%s / %.2f" % [e.ai_name(), e._beh.lunge_wind])
	var x_wind: float = e.global_position.x
	await get_tree().create_timer(0.15).timeout
	check("Ślepiec: w zapowiedzi stoi w miejscu", absf(e.global_position.x - x_wind) < 2.0 and e.ai_name() == "alert")
	t = 0.0
	while t < 1.2 and e._beh.lunge_t <= 0.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	var x_start: float = e.global_position.x
	check("Ślepiec: po zapowiedzi pędzi (stan lunge)", e.ai_name() == "lunge" and e._beh.lunge_t > 0.0, e.ai_name())
	await get_tree().create_timer(0.3).timeout
	var v: float = (e.global_position.x - x_start) / 0.3
	check("Ślepiec: w rzucie jest szybszy niż w chodzie (> 1,5 × 70 px/s)", v > 105.0, "%.0f px/s" % v)
	t = 0.0
	while t < 2.0 and e._beh.lunge_t > 0.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	check("Ślepiec: rzut kończy się za źródłem dźwięku i wraca do normalnego stanu", e._beh.lunge_t <= 0.0 and e.global_position.x >= x0 + 90.0 and e.ai_name() != "lunge", "x=%.0f, %s" % [e.global_position.x, e.ai_name()])
	e._beh.maybe_lunge(src, 100.0, 3.0)
	check("Ślepiec: cooldown rzutu (6 s) blokuje kolejny", e._beh.lunge_wind == 0.0 and e._beh.lunge_cd > 4.0, str(e._beh.lunge_cd))
	e._beh.lunge_cd = 0.0
	e.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": int(player.player_id), "type": "bullet"})
	e._beh.maybe_lunge(src, 100.0, 3.0)
	e.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": int(player.player_id), "type": "bullet"})
	check("Ślepiec: trafiony w zapowiedzi rzutu nie stoi (zapowiedź przerwana)", e._beh.lunge_wind == 0.0)
	for n in [e, strip]:
		n.queue_free()
	await get_tree().physics_frame

## Rzut Ślepca na dźwięk przez prawdziwe `_listen()` (nie tylko `_maybe_lunge`) na realnych punktach nawigacji mapy 1.3: rozgrzana M-83 (≥ 1,0) uruchamia zapowiedź,
## zimna lufa (0,6) i cichy krok tylko prowadzą do źródła. (Playtest pokazał, że próg 2,0 nie reagował na domyślną M-83 — stąd test na kanale słuchu.)
func _test_slepiec_listen() -> void:
	var nav = level.get("nav")
	var pa := Vector2.ZERO
	var pb := Vector2.ZERO
	var found := false
	if nav != null:
		for ida in nav.get_point_ids():
			var a: Vector2 = nav.get_point_position(ida)
			for idb in nav.get_point_ids():
				var b: Vector2 = nav.get_point_position(idb)
				if absf(b.y - a.y) < 1.0 and absf(b.x - a.x) > 80.0 and absf(b.x - a.x) < 110.0:
					pa = a
					pb = b
					found = true
					break
			if found:
				break
	check("Ślepiec/słuch: mapa 1.3 ma dwa sąsiednie punkty nawigacji do testu", found)
	if not found:
		return
	var thresholds := [[0.6, false], [1.2, true], [3.5, true]]       # zimna M-83, rozgrzana M-83, strzelba
	for th in thresholds:
		var e := _spawn("slepiec", level.to_global(pa))
		e.set_physics_process(false)
		e.active = true
		NoiseMgr.last_noise_pos = level.to_global(pb)
		NoiseMgr.last_noise_amount = float(th[0])
		NoiseMgr.noise_serial += 1
		e._listen()
		check("Ślepiec/słuch: strzał o głośności %.1f %s rzut (przez `_listen`)" % [th[0], "uruchamia" if th[1] else "nie uruchamia"],
			(e._beh.lunge_wind > 0.0) == bool(th[1]) and e._has_lead, "wind=%.2f lead=%s ai=%s" % [e._beh.lunge_wind, e._has_lead, e.ai_name()])
		e.queue_free()
	await get_tree().physics_frame

# ---------------------------------------------------------------- Ślepiec uwięziony za krawędzią/stopniem (playtest: „stoi na krawędzi bez ruchu")

## Na prawdziwej mapie 1.3 pierwszy Ślepiec (kol. 51, rząd 26) stoi na wyspie: po lewej szyb, po prawej metalowy blok jeden kafel wysoki (kol. 55). Wróg, który nie skacze,
## dotąd nie pokonywał nawet takiego stopnia, więc idąc na ślad za blokiem stał w miejscu. Teraz stopień o 1 kafel pokonuje małym przeskokiem.
func _test_slepiec_step() -> void:
	var e := level.get_node_or_null("Slepiec1") as CharacterBody2D
	check("stopień: mapa 1.3 ma Ślepca na wyspie (Slepiec1)", e != null and String(e.kind) == "slepiec")
	if e == null:
		return
	var t := float(level.TILE)
	var start := Vector2(51.0 * t + t * 0.5, 27.0 * t)
	e.global_position = start
	e.velocity = Vector2.ZERO
	e._home = start
	e.active = true
	e._lead_at(Vector2(60.0 * t + t * 0.5, 27.0 * t))                  # 5 kafli za blokiem na kol. 55
	var tt := 0.0
	while tt < 6.0 and e.global_position.x < 57.0 * t:
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
	check("stopień: Ślepiec wchodzi na metalowy blok o 1 kafel i idzie dalej za ślad (nie stoi pod nim)", e.global_position.x > 56.0 * t, "x = %.0f kafli %.1f po %.1f s, blocked=%s" % [e.global_position.x, e.global_position.x / t, tt, e._blocked])

## Skok po grafie jest tak wysoki, jak trzeba (`jump_v`, raport Trzosek-AAA L4): stopień — szczyt 22 px, skrzynka i przerwa na jeden kafel — 32 px,
## półka i szersza przerwa — 42 px. Do 1.7.907 rodzaje z `leap` robiły 42 px (3,4 m) nad wszystkim. Trzosek przechodzi tu przez blok 1.3 ze Ślepca
## (jeden kafel; graf prowadzi górą, z kolumny na kolumnę za blokiem), a potem wchodzi na jego wierzch jak na stopień.
func _test_trzosek_step() -> void:
	var t := float(level.TILE)
	var floor_y := 26.0 * t
	var start := Vector2(51.0 * t + t * 0.5, floor_y)
	var e := _spawn("trzosek", start)
	await get_tree().physics_frame
	e.active = true
	e._lead_at(Vector2(60.0 * t + t * 0.5, floor_y))
	var tt := 0.0
	var top := 0.0
	var air := 0.0
	while tt < 6.0 and e.global_position.x < 57.0 * t:
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
		top = maxf(top, floor_y - e.global_position.y)
		air += 0.0 if e.is_on_floor() else get_physics_process_delta_time()
	check("stopień: Trzosek przeskakuje blok o 1 kafel niskim skokiem (stopy najwyżej 35 px nad podłogą, nie 44)", e.global_position.x > 56.0 * t and top >= t and top <= 35.0,
		"x = %.1f kafli, szczyt %.1f px, w powietrzu %.2f s z %.2f s" % [e.global_position.x / t, top, air, tt])
	e.queue_free()
	await get_tree().physics_frame
	var E := load("res://scripts/enemy.gd") as GDScript
	var o := Vector2(100.0, 320.0)
	var v := [E.jump_v(o, o + Vector2(t, -t), 88.0, 10.0), E.jump_v(o, o + Vector2(2.0 * t, 0.0), 75.0, 10.0), E.jump_v(o, o + Vector2(-2.0 * t, 2.0 * t), 88.0, 10.0),
		E.jump_v(o, o + Vector2(2.0 * t, 0.0), 40.0, 10.0), E.jump_v(o, o + Vector2(3.0 * t, 0.0), 88.0, 10.0), E.jump_v(o, o + Vector2(t, -2.0 * t), 88.0, 10.0)]
	check("stopień: skok z grafu dobrany do krawędzi (stopień 200, blok i przerwa 240, za wolno na blok 275, szeroka przerwa i półka 275)",
		v == [E.STEP_HOP_V, E.OVER_HOP_V, E.OVER_HOP_V, E.JUMP_V, E.JUMP_V, E.JUMP_V], str(v))
	var w := _spawn("trzosek", start)
	await get_tree().physics_frame
	w.active = true
	w._lead_at(Vector2(54.0 * t + t * 0.5, floor_y - t))
	tt = 0.0
	top = 0.0
	while tt < 3.0 and not (w.is_on_floor() and w.global_position.y < floor_y - t * 0.5):
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
		top = maxf(top, floor_y - w.global_position.y)
	check("stopień: Trzosek wchodzi na blok o 1 kafel małym przeskokiem (stopy najwyżej 25 px nad podłogą)", w.is_on_floor() and absf(w.global_position.y - (floor_y - t)) < 1.5 and top <= 25.0,
		"(%.1f, %.1f), szczyt %.1f px, po %.2f s" % [w.global_position.x / t, w.global_position.y / t, top, tt])
	w.queue_free()
	await get_tree().physics_frame

## Zwrot Trzoska w zapowiedzi (raport Trzosek-AAA L2, enemy_pack.gd): gracz mija wilka, gdy do ciosu zostało więcej niż AIM_LOCK — zwrot idzie za nim
## i cios trafia; mija go w ostatniej 0,1 s — wilk rzuca się tam, gdzie celował, a cios za plecy nie trafia (`front_only`).
func _test_trzosek_aim() -> void:
	var y := -9500.0
	var x := FAR_X + 29000.0
	var strip := _floor(x - 200.0, x + 200.0, y)
	var hp0: int = player.hp
	var orig := player.global_position
	player.set_physics_process(false)
	for late in [false, true]:
		player.hp = 5
		player._invuln = 0.0
		player.global_position = Vector2(x + 18.0, y)
		var e := _spawn("trzosek", Vector2(x, y))
		e.active = true
		var t := 0.0
		while t < 2.0 and not e.winding:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
		var face0: float = e._facing
		var moved := false
		var face1 := face0
		var served := true                              # w zapowiedzi model bierze kierunek z serwera, nie z ruchu
		while t < 3.0 and e.winding:
			face1 = e._facing
			served = served and e._beh.server_facing()
			if not moved and e._windup <= (Pack.AIM_LOCK - 0.03 if late else Pack.AIM_LOCK + 0.08):
				moved = true
				player._invuln = 0.0
				player.global_position.x = e.global_position.x - 14.0
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
		if late:
			check("Trzosek/zwrot: gracz za plecami w ostatniej 0,1 s — wilk gryzie tam, gdzie celował, serce zostaje", moved and face0 > 0.0 and face1 > 0.0 and player.hp == 5,
				"zwrot %+.0f → %+.0f, hp %d" % [face0, face1, player.hp])
			check("Trzosek/pudło: zęby w powietrzu (`snap`), bez susa w tył", e.visual_attack_action == "snap" and not e._beh.hopping and e._beh.retreat <= Pack.SKID_T, e.visual_attack_action)
		else:
			check("Trzosek/zwrot: gracz przebiega obok w zapowiedzi — wilk obraca się za nim i trafia", moved and face0 > 0.0 and face1 < 0.0 and player.hp == 4,
				"zwrot %+.0f → %+.0f, hp %d" % [face0, face1, player.hp])
			check("Trzosek/zwrot: przez całą zapowiedź model bierze kierunek z serwera", served)
		e.queue_free()
		await get_tree().physics_frame
	player.hp = hp0
	player._invuln = 0.0
	player.global_position = orig
	player.set_physics_process(true)
	strip.queue_free()
	await get_tree().physics_frame

## Kłapnięcie Trzoska z doskoku (raport Trzosek-AAA L1 i A3, 1.7.913, enemy_pack.gd): staje STOP px przed graczem, w ostatniej AIM_LOCK rzuca się do
## CONTACT, po trafieniu trzyma HOLD_T i odskakuje ok. HOP_PX w tył przodem do ofiary; nigdy nie jest bliżej niż NEAREST, a rytm jednego wilka
## (ok. 1,3 s) zostaje. Nad krawędź i w ścianę nie skacze; gracz, który w niego wejdzie, spycha go tyłem, wciąż przodem do siebie.
func _test_trzosek_bite() -> void:
	var y := -9500.0
	var x := FAR_X + 30000.0
	var hp0: int = player.hp
	var orig := player.global_position
	var dt := 1.0 / Engine.physics_ticks_per_second          # nie `get_physics_process_delta_time()`: pauza trafienia z poprzedniej próby ją skraca
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.hp = 5
	player._invuln = 0.0
	player.remove_meta(Pack.TURN)
	var strip := _floor(x - 300.0, x + 300.0, y)
	player.global_position = Vector2(x + 110.0, y)
	var e := _spawn("trzosek", Vector2(x, y))
	e.active = true
	var r := {"start": NAN, "lock": NAN, "contact": NAN, "near": INF, "away": false, "held": 0.0, "hop": 0.0, "next": NAN, "air": false}
	var t := 0.0
	var since := NAN
	var cx := 0.0
	while t < 5.0 and is_nan(float(r.next)):
		await get_tree().physics_frame
		t += dt
		var gap: float = player.global_position.x - e.global_position.x
		r.near = minf(float(r.near), absf(gap))
		r.away = bool(r.away) or (e.ai_name() != "alert" and gap * e._facing < 0.0)
		r.air = bool(r.air) or not e.is_on_floor() and t > 0.1 and not e._beh.bounding
		if e.winding and is_nan(float(r.start)):
			r.start = gap
		if e.winding and e._windup <= Pack.AIM_LOCK and is_nan(float(r.lock)):
			r.lock = gap
		if e.visual_attack_seq == 1 and is_nan(since):
			since = 0.0
			r.contact = gap
			cx = e.global_position.x
		elif not is_nan(since):
			since += dt
			if since <= Pack.HOLD_T - 0.02:
				r.held = maxf(float(r.held), absf(e.global_position.x - cx))
			r.hop = maxf(float(r.hop), cx - e.global_position.x)
			if e.visual_attack_seq == 2:
				r.next = since
	check("Trzosek/kłapnięcie: z biegu hamuje i staje %.0f px przed graczem, rzuca się do %.0f px i trafia" % [Pack.STOP, Pack.CONTACT],
		absf(float(r.lock) - Pack.STOP) <= 1.5 and absf(float(r.contact) - Pack.CONTACT) <= 1.0 and player.hp == 4 and e.visual_attack_action == "bite",
		"zapowiedź z %.1f px, przed wypadem %.1f, w kontakcie %.1f, hp %d, %s" % [r.start, r.lock, r.contact, player.hp, e.visual_attack_action])
	check("Trzosek/kłapnięcie: nigdy bliżej niż %.0f px" % Pack.NEAREST, float(r.near) >= Pack.NEAREST - 0.5, "najbliżej %.1f px" % r.near)
	check("Trzosek/odskok: zęby trzymają %.2f s, potem jeden sus ok. %.0f px w tył, cały czas przodem do ofiary i po ziemi" % [Pack.HOLD_T, Pack.HOP_PX],
		float(r.held) <= 0.6 and absf(float(r.hop) - Pack.HOP_PX) <= 3.0 and not r.away and not r.air, "przytrzymanie %.1f px, sus %.1f px, tyłem %s, w powietrzu %s" % [r.held, r.hop, r.away, r.air])
	check("Trzosek/rytm: następny kontakt jednego wilka po ok. 1,3 s, jak przed 1.7.913", float(r.next) >= 1.15 and float(r.next) <= 1.5, "%.2f s" % r.next)
	# gracz wchodzi w wilka: ten cofa się przodem do niego
	e._beh._turn_rest = 9.0
	while e.winding or e._beh.retreat > 0.0:
		await get_tree().physics_frame
	player.global_position.x = e.global_position.x + 5.0
	var away := false
	var fast := 0.0
	for i in 15:
		var was: float = e.global_position.x
		await get_tree().physics_frame
		await get_tree().physics_frame
		fast = maxf(fast, absf(e.global_position.x - was) / (2.0 * dt))
		away = away or e._facing < 0.0
	var gap1: float = player.global_position.x - e.global_position.x
	check("Trzosek/odstęp: gracz w jego ciele — wilk cofa się na co najmniej %.0f px, przodem do niego, wolniej niż bieg gracza" % Pack.NEAREST,
		gap1 >= Pack.NEAREST - 0.6 and not away and fast <= Pack.BACK_V + 25.0, "odstęp %.1f px, tyłem %s, najszybciej %.0f px/s" % [gap1, away, fast])
	# zęby są z przodu: biegnący, który minął już łeb, nie obrywa; przed łbem i stojący przy barku tak
	var lands: Array = []
	for c in [[1.0, 95.0], [Pack.TEETH + 1.0, 95.0], [1.0, 0.0]]:
		player.global_position = e.global_position + Vector2(e._facing * float(c[0]), 0.0)
		player.velocity = Vector2(-e._facing * float(c[1]), 0.0)
		lands.append(e.hit_lands(player))
	player.velocity = Vector2.ZERO
	check("Trzosek/kłapnięcie: kto przebiegł już za łeb, nie obrywa; przed łbem i stojący przy barku tak", lands == [false, true, true], str(lands))
	e.queue_free()
	strip.queue_free()
	await get_tree().physics_frame
	# krawędź i ściana tuż za wilkiem
	for wall in [false, true]:
		var place := _floor(x - (300.0 if wall else 5.0), x + 300.0, y)
		var block: Node2D = _block(Vector2(x - 12.0, y - 24.0), Vector2(8.0, 48.0)) if wall else null
		player.hp = 5
		player._invuln = 0.0
		player.remove_meta(Pack.TURN)
		player.global_position = Vector2(x + 18.0, y)
		var w := _spawn("trzosek", Vector2(x, y))
		w.active = true
		t = 0.0
		while t < 3.0 and w.visual_attack_seq == 0:
			await get_tree().physics_frame
			t += dt
		var at: float = w.global_position.x
		var back := 0.0
		var dy := 0.0
		for i in 34:
			await get_tree().physics_frame
			back = maxf(back, at - w.global_position.x)
			dy = maxf(dy, absf(w.global_position.y - y))
		if wall:
			check("Trzosek/odskok: ściana tuż za nim — cofa się najwyżej do niej i nie wyskakuje", w.visual_attack_action == "bite" and back <= 8.0 and dy < 1.0, "%.1f px w tył, %.1f px w górę" % [back, dy])
		else:
			check("Trzosek/odskok: krawędź tuż za nim — zostaje na podłodze", w.visual_attack_action == "bite" and back <= 4.0 and dy < 1.0 and w.is_on_floor(), "%.1f px w tył, %.1f px w pionie" % [back, dy])
		w.queue_free()
		place.queue_free()
		if block != null:
			block.queue_free()
		await get_tree().physics_frame
	player.hp = hp0
	player._invuln = 0.0
	player.global_position = orig
	player.set_physics_process(true)

## Kolejka watahy (raport Trzosek-AAA L3.1, enemy_pack.gd): wspólny zegar kłapnięć na gracza (para co TURN_PAIR, trzy i więcej co TURN_PACK), czekający
## w odstępach SLOT, po pudle nie wcześniej niż po TURN_PACK; co drugie kłapnięcie wyprzedza ofiarę, która od RUSH_T s biegnie wprost na wilka.
func _test_trzosek_queue() -> void:
	var y := -9500.0
	var x := FAR_X + 31000.0
	var hp0: int = player.hp
	var orig := player.global_position
	var dt := 1.0 / Engine.physics_ticks_per_second          # nie `get_physics_process_delta_time()`: pauza trafienia z poprzedniej próby ją skraca
	var cd := Difficulty.m("enemy_cd")
	var strip := _floor(x - 400.0, x + 400.0, y)
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.global_position = Vector2(x, y)
	for n in [2, 3]:
		player.remove_meta(Pack.TURN)
		var pack: Array = []
		for i in n:
			var w := _spawn("trzosek", Vector2(x - 60.0 - i * 16.0, y))
			w.active = true
			pack.append(w)
		var seen: Array = []
		for w in pack:
			seen.append(0)
		var hits: Array = []
		var t := 0.0
		var pairs := 0
		var close := 0
		var near := INF
		while t < (6.5 if n == 2 else 5.5) * cd:          # co najmniej cztery ciosy
			await get_tree().physics_frame
			t += dt
			player.hp = 5
			player._invuln = 0.0
			for i in n:
				var w: Node2D = pack[i]
				if not w._beh.circling:                        # trzeci obiega gracza przez głąb sceny (`_test_trzosek_sides`)
					near = minf(near, absf(w.global_position.x - player.global_position.x))
				if w.visual_attack_seq > int(seen[i]):
					seen[i] = w.visual_attack_seq
					hits.append(Pack.clock)
			if hits.size() > 0:
				for i in n:
					for j in range(i + 1, n):
						pairs += 1
						close += 1 if absf(pack[i].global_position.x - pack[j].global_position.x) < 8.0 else 0
		var least := INF
		var most := 0.0
		for i in range(1, hits.size()):
			least = minf(least, float(hits[i]) - float(hits[i - 1]))
			most = maxf(most, float(hits[i]) - float(hits[i - 1]))
		var want := maxf((Pack.TURN_PAIR if n == 2 else Pack.TURN_PACK) * cd, Pack.TURN_MIN)
		check("wataha/zegar: %d wilki gryzą na zmianę co ok. %.2f s" % [n, want],
			hits.size() >= 4 and least >= want * Pack.TURN_JITTER.x - 0.05 and most <= want * Pack.TURN_JITTER.y + 0.5,
			"%d ciosów, odstępy %.2f–%.2f s" % [hits.size(), least, most])
		check("wataha/kolejka: %d wilki stoją w odstępach, nie jeden w drugim ani w graczu" % n, float(close) / maxf(pairs, 1.0) <= 0.35 and near >= Pack.NEAREST - 0.5,
			"bliżej niż 8 px przez %.0f%% czasu, najbliżej gracza %.1f px" % [100.0 * close / maxf(pairs, 1.0), near])
		for w in pack:
			w.queue_free()
		await get_tree().physics_frame
	# miejsce w kolejce, przerwa po pudle i wyprzedzanie — bez fizyki
	player.remove_meta(Pack.TURN)
	var row: Array = []
	for dx in [-30.0, -18.0, -44.0, 22.0]:
		var w := _spawn("trzosek", Vector2(x + dx, y))
		w.set_physics_process(false)
		w.active = true
		w._target = player
		row.append(w)
	await get_tree().physics_frame
	var places: Array = []
	for w in row:
		places.append(w._beh._place(player, player.global_position - w.global_position))
	check("wataha/kolejka: miejsce = ilu kolegów po tej samej stronie ma bliżej", places == [1, 0, 2, 0], str(places))
	var a: Node2D = row[1]
	var runs := func(w: Node2D) -> bool:             # true = wchodzi albo dobiega, false = czeka na swoim miejscu
		return not w._beh.chase_hold(player, player.global_position - w.global_position, 88.0)
	var order: Array = [runs.call(row[2]), runs.call(row[0])]
	row[2].alive = false                               # wchodzący zginął w drodze
	order.append_array([runs.call(row[0]), int(player.get_meta(Pack.TURN)[1]) == row[0].get_instance_id()])
	check("wataha/zegar: po śmierci wchodzącego następny rusza od razu", order == [true, false, true, true], str(order))
	row[2].alive = true
	player.remove_meta(Pack.TURN)
	row[2].global_position.x = x - 400.0
	order = [runs.call(row[2]), player.has_meta(Pack.TURN), runs.call(row[0])]
	row[2].global_position.x = x - 44.0
	check("wataha/zegar: wilk dobiegający z daleka nie rezerwuje kolejki tym, którzy już stoją", order == [true, false, true], str(order))
	a._windup_target = player
	a._facing = -1.0                                   # ofiara za plecami: zęby w powietrzu
	player.set_meta(Pack.TURN, [Pack.clock + Pack.TURN_PAIR * cd, a.get_instance_id(), Pack.clock])
	var act: String = a._beh.attack_action()
	var q: Array = player.get_meta(Pack.TURN)
	check("wataha/zegar: po pudle kolejka wolna wcześniej, ale nie od razu (ofiara zdąży wylądować)", act == "snap" and not a._beh.hopping and int(q[1]) == 0
		and absf(float(q[0]) - Pack.clock - maxf(Pack.TURN_PACK * cd, Pack.TURN_MIN)) < 0.01, "%s, następny za %.2f s" % [act, float(q[0]) - Pack.clock])
	a._facing = 1.0
	check("Trzosek/kłapnięcie: ofiara przed nim w zasięgu — `bite` i odskok", a._beh.attack_action() == "bite" and a._beh.hopping)
	a._windup_target = null
	for w in [row[0], row[2], row[3]]:
		w.queue_free()
	await get_tree().physics_frame
	var lead: Array = []
	a.global_position = Vector2(x - 40.0, y)
	a.velocity = Vector2.ZERO
	for c in [[true, Pack.RUSH_T * 2.0, -95.0], [false, Pack.RUSH_T * 2.0, -95.0], [true, Pack.RUSH_T * 0.5, -95.0], [true, Pack.RUSH_T * 2.0, 95.0], [true, Pack.RUSH_T * 2.0, 0.0]]:      # zgaduje, s biegu, prędkość ofiary
		player.remove_meta(Pack.TURN)
		a._beh.guess = c[0]
		a._beh._rush = c[1]
		player.velocity = Vector2(c[2], 0.0)
		lead.append(a._beh.reaches(player, false))
	player.velocity = Vector2(-95.0, 0.0)
	a._beh.guess = true
	a._beh._rush = 0.3
	var early: Array = []
	for free_in in [1.0, 0.2]:                         # kolejka wolna za tyle s: pierwszy kontakt wypadłby za wcześnie, drugi już nie
		player.set_meta(Pack.TURN, [Pack.clock + free_in, 0, 0.0])
		early.append(a._beh.reaches(player, false))
	check("Trzosek/wyprzedzanie: też czeka na swoją kolej w zegarze watahy", early == [false, true], str(early))
	player.velocity = Vector2.ZERO
	check("Trzosek/wyprzedzanie: z 40 px zaczyna tylko na ofiarę, która od %.1f s biegnie wprost na niego, i tylko gdy zgaduje" % Pack.RUSH_T, lead == [true, false, false, false, false], str(lead))
	a.queue_free()
	await get_tree().physics_frame
	# ten sam bieg gracza przez wilka: bez zgadywania zęby zamykają się za nim, ze zgadywaniem w nim
	var acts: Array = []
	for g in [false, true]:
		player.remove_meta(Pack.TURN)
		player.hp = 5
		player._invuln = 0.0
		player.velocity = Vector2.ZERO
		player.global_position = Vector2(x + 110.0, y)
		var w := _spawn("trzosek", Vector2(x, y))
		w.active = true
		var t := 0.0
		while t < 2.0 and w.ai_name() != "chase":
			await get_tree().physics_frame
			t += dt
		while t < 4.0 and w.visual_attack_seq == 0:
			w._beh.guess = g
			player.velocity = Vector2(-95.0, 0.0)
			player.global_position.x -= 95.0 * dt
			await get_tree().physics_frame
			t += dt
		acts.append("%s hp %d" % [w.visual_attack_action, player.hp])
		w.queue_free()
		await get_tree().physics_frame
	player.velocity = Vector2.ZERO
	check("Trzosek/wyprzedzanie: przebiegający obrywa tylko od wilka, który zgadł jego bieg", acts == ["snap hp 5", "bite hp 4"], str(acts))
	player.remove_meta(Pack.TURN)
	player.hp = hp0
	player._invuln = 0.0
	player.global_position = orig
	player.set_physics_process(true)
	strip.queue_free()
	await get_tree().physics_frame

## Strony ofiary (raport Trzosek-AAA L3 i V1, 1.7.914, enemy_pack.gd): z czterech wilków nadbiegających z jednej strony po każdej stają dwa, a kto jest
## trzeci, obiega stojącą ofiarę na wylot — jeden naraz, bez gryzienia i bez zajmowania kolejki. Gryzą wszystkie, z obu stron, a czekający robi co
## chwilę krok albo pozorowany doskok, przodem do ofiary. Nikt nie obiega ofiary w biegu, w powietrzu ani takiej, za którą nie ma podłogi albo stoi
## ściana, ani gdy po drugiej stronie są już dwa.
func _test_trzosek_sides() -> void:
	var y := -9500.0
	var x := FAR_X + 33000.0
	var hp0: int = player.hp
	var orig := player.global_position
	var dt := 1.0 / Engine.physics_ticks_per_second
	var strip := _floor(x - 300.0, x + 300.0, y)
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.global_position = Vector2(x, y)
	player.remove_meta(Pack.TURN)
	var pack: Array = []
	for i in 4:
		var w := _spawn("trzosek", Vector2(x + 60.0 + i * 17.0, y))
		w.active = true
		pack.append(w)
	var seen := [0, 0, 0, 0]
	var still := [0.0, 0.0, 0.0, 0.0]
	var from: Array = []                                 # strona każdego ciosu
	var r := {"n": 0, "crowd": 0, "both": 0, "round": 0, "most": 0, "bad": 0, "still": 0.0, "away": 0, "wait": 0, "arc": false, "steps": 0}
	var t := 0.0
	while t < 10.0:
		await get_tree().physics_frame
		t += dt
		player.hp = 5
		player._invuln = 0.0
		var left := 0
		var right := 0
		var going := 0
		for i in 4:
			var w: Node2D = pack[i]
			var dx: float = w.global_position.x - x
			if w.visual_attack_seq > int(seen[i]):
				seen[i] = w.visual_attack_seq
				from.append(signf(dx))
			if w._beh.circling:
				going += 1
				r.arc = bool(r.arc) or w._beh.arcing and absf(dx) < Pack.NEAREST * 0.5 and w.view_info()["arcing"]
				if w.winding or w._beh.entering:
					r.bad += 1
				still[i] = 0.0
				continue
			left += 1 if dx < 0.0 else 0
			right += 1 if dx > 0.0 else 0
			if w.ai_name() == "chase" and w._beh.face_off and not w._beh.entering:
				r.wait += 1
				r.away += 1 if dx * w._facing > 0.0 else 0
				if absf(w.velocity.x) < 1.0:
					still[i] = float(still[i]) + dt
					r.still = maxf(float(r.still), float(still[i]))
				else:
					r.steps += 1 if float(still[i]) > 0.2 else 0
					still[i] = 0.0
			else:
				still[i] = 0.0
		r.most = maxi(int(r.most), going)
		r.round += going
		if t > 4.0:
			r.n += 1
			r.crowd += 1 if maxi(left, right) > Pack.SIDE_MAX else 0
			r.both += 1 if left > 0 and right > 0 else 0
	var part := func(k: String) -> float:
		return float(r[k]) / maxf(float(r.n), 1.0)
	check("wataha/strony: od 4. sekundy najwyżej dwa wilki po jednej stronie i ktoś po obu", float(part.call("crowd")) <= 0.3 and float(part.call("both")) >= 0.85,
		"tłok %.0f%%, obie strony %.0f%% czasu" % [100.0 * float(part.call("crowd")), 100.0 * float(part.call("both"))])
	check("wataha/obieg: przez głąb sceny za ofiarą, jeden naraz, bez gryzienia i bez kolejki", int(r.round) > 0 and bool(r.arc) and int(r.most) == 1 and int(r.bad) == 0,
		"klatek obiegu %d, naraz %d, z ciosem %d, w głębi za ofiarą %s" % [r.round, r.most, r.bad, r.arc])
	check("wataha/zmiana: w 10 s gryzą wszystkie cztery i z obu stron", seen.min() >= 1 and from.has(-1.0) and from.has(1.0), "ciosy wilków %s" % str(seen))
	check("wataha/czekanie: co chwilę krok albo doskok, cały czas przodem do ofiary", float(r.still) <= Pack.FIDGET_GAP.y + 0.9 and int(r.steps) >= 4 and float(r.away) <= 0.03 * float(r.wait),
		"najdłuższy postój %.2f s, ruszeń %d, tyłem %d z %d klatek" % [r.still, r.steps, r.away, r.wait])
	for w in pack:
		w.queue_free()
	await get_tree().physics_frame
	# kiedy wolno obiec ofiarę — bez fizyki
	player.remove_meta(Pack.TURN)
	var row: Array = []
	for dx in [40.0, 57.0, 74.0, -40.0, -57.0]:
		var w := _spawn("trzosek", Vector2(x + dx, y))
		w.active = true
		w._target = player
		row.append(w)
	await get_tree().physics_frame
	await get_tree().physics_frame
	for w in row:
		w.set_physics_process(false)
		w._target = player
	var a: Node2D = row[2]
	a.global_position = Vector2(x + 74.0, y)
	a._beh._circle_at = 0.0
	var may := func() -> bool:
		return a._beh._may_circle(player, player.global_position - a.global_position)
	var full: bool = may.call()
	row[4]._target = null
	var one: bool = may.call()
	row[0]._beh.circling = true
	var busy: bool = may.call()
	row[0]._beh.circling = false
	player.velocity = Vector2(95.0, 0.0)
	var running: bool = may.call()
	player.velocity = Vector2.ZERO
	var wall := _block(Vector2(x - 34.0, y - 24.0), Vector2(8.0, 48.0))
	await get_tree().physics_frame
	var walled: bool = may.call()
	wall.queue_free()
	strip.queue_free()
	var short := _floor(x - 20.0, x + 300.0, y)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var edge: bool = may.call()
	check("wataha/obieg: tylko gdy za stojącą ofiarą jest podłoga i miejsce, a nikt inny nie obiega", one and not full and not busy and not running and not walled and not edge,
		"wolne %s; dwa wilki za nią %s, inny obiega %s, biegnie %s, ściana %s, krawędź %s" % [one, full, busy, running, walled, edge])
	for n in row + [short]:
		n.queue_free()
	player.remove_meta(Pack.TURN)
	player.hp = hp0
	player._invuln = 0.0
	player.global_position = orig
	player.set_physics_process(true)
	await get_tree().physics_frame

## Pobudka falą (raport Trzosek-AAA L7, 1.7.914): sąsiad wstaje po odległość / WAVE_V + 0,05–0,15 s, a z hałasu, który słyszą wszystkie, pierwszy zrywa
## się najbliższy źródła. Do 1.7.913 cała wataha wstawała w jednej klatce. Zasięg pobudki bez zmian; inne rodzaje wstają od razu.
func _test_trzosek_wave() -> void:
	var y := -9500.0
	var x := FAR_X + 34000.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var strip := _floor(x - 200.0, x + 400.0, y)
	var at := [0.0, 50.0, 100.0, 135.0]
	var noise0: float = NoiseMgr.level
	for loud in [false, true]:
		var pack: Array = []
		for dx in at:
			pack.append(_spawn("trzosek", Vector2(x + float(dx), y)))
		await get_tree().physics_frame
		await get_tree().physics_frame
		if loud:
			NoiseMgr.last_noise_pos = Vector2(x - 10.0, y)
			NoiseMgr.last_noise_amount = 45.0
			NoiseMgr.noise_serial += 1
		else:
			pack[0].wake("light")
		var up := [NAN, NAN, NAN, NAN]
		var t := 0.0
		while t < 0.8:
			for i in 4:
				if is_nan(float(up[i])) and pack[i].active:
					up[i] = t
			await get_tree().physics_frame
			t += dt
		var ok: bool = float(up[0]) <= 2.0 * dt
		for i in range(1, 4):
			var run: float = float(at[i]) / Pack.WAVE_V
			ok = ok and float(up[i]) >= run + Pack.WAVE_T.x - 2.0 * dt and float(up[i]) <= run + Pack.WAVE_T.y + 3.0 * dt and float(up[i]) > float(up[i - 1])
		check("wataha/pobudka: %s — fala od najbliższego, ostatni najpóźniej po 0,65 s" % ("hałas słyszany przez wszystkie" if loud else "pierwszy obudzony światłem"), ok, "%.2f / %.2f / %.2f / %.2f s" % up)
		for w in pack:
			w.queue_free()
		await get_tree().physics_frame
	NoiseMgr.level = noise0
	var e := _spawn("trzosek", Vector2(x, y))
	var other := _spawn("slepiec", Vector2(x + 300.0, y))
	e.set_physics_process(false)
	e.wake_in(0.5)
	e.wake_in(0.2, "noise")
	e.wake_in(0.4)
	var soonest: float = e._wake_in
	e.reset_enemy()
	check("wataha/pobudka: liczy się najwcześniejsza zapowiedź, restart ją odwołuje, a inne rodzaje wstają bez zwłoki",
		is_equal_approx(soonest, 0.2) and e._wake_in == 0.0 and not e.active and other._beh.sibling_wake_delay(100.0) == 0.0 and other._beh.noise_wake_delay(Vector2.ZERO) == 0.0, "%.2f s" % soonest)
	for n in [e, other, strip]:
		n.queue_free()
	await get_tree().physics_frame

## Ciąg pomieszczeń o wysokości 4 kafli ze ścianami grubości kafla, daleko na prawo od mapy, z własnym grafem nawigacji podmienionym na czas testu.
## `widths` — szerokości w kaflach razem ze ścianami. Zwraca ciało, dawny graf i `spot` (pokój, kafel od jego lewej ściany) → stopy na podłodze.
func _den(widths: Array) -> Dictionary:
	const C0 := 1900
	const R0 := 10
	var cols := 0
	var x0: Array = []
	for w in widths:
		x0.append(C0 + cols)
		cols += int(w)
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var boxes := [Rect2i(C0, R0, cols, 1), Rect2i(C0, R0 + 5, cols, 1)]
	for i in widths.size():
		boxes.append(Rect2i(int(x0[i]), R0, 1, 6))
		boxes.append(Rect2i(int(x0[i]) + int(widths[i]) - 1, R0, 1, 6))
	for b in boxes:
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(b.size) * 16.0
		cs.shape = rect
		cs.position = (Vector2(b.position) + Vector2(b.size) * 0.5) * 16.0
		body.add_child(cs)
	level.add_child(body)
	var nav := Nav.new()
	nav.build(C0 + cols + 1, R0 + 7, func(c: int, r: int) -> bool: return boxes.any(func(b: Rect2i) -> bool: return b.has_point(Vector2i(c, r))), func(_c: int, _r: int) -> bool: return false)
	var was = level.nav
	level.nav = nav
	return {"body": body, "nav": was, "spot": func(room: int, c: int) -> Vector2: return Vector2((int(x0[room]) + c) * 16.0 + 8.0, (R0 + 5) * 16.0)}

## Ucieczka (raport Trzosek-AAA L5, 1.7.914): przy załamanym morale każdy wilk biegnie do innej kryjówki co najmniej FLEE_R od źródła, nie mija go i nie
## stoi pod ścianą; bez wyjścia odwraca się i po CORNER_T s atakuje. Płonący w ślepym pokoju miota się tam i z powrotem, a zapędzony przez Stalkera
## szczerzy kły do końca strachu. Do 1.7.913 uciekający biegł na wprost, do pierwszej ściany, i czekał pod nią na koniec paniki.
func _test_trzosek_flight() -> void:
	var hp0: int = player.hp
	var orig := player.global_position
	var dt := 1.0 / Engine.physics_ticks_per_second
	var den := _den([50, 14, 14, 14])
	var spot: Callable = den["spot"]
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.global_position = spot.call(1, 3)               # z graczem siedzi tylko wilk w rogu
	player.remove_meta(Pack.TURN)
	await get_tree().physics_frame
	var src: Vector2 = spot.call(0, 5)
	var run: Array = []
	for c in [8, 9, 10]:
		var w := _spawn("trzosek", spot.call(0, c))
		w._flee_src = src
		run.append(w)
	var corner := _spawn("trzosek", spot.call(1, 8))
	corner._target = player
	var fire := _spawn("trzosek", spot.call(2, 6))
	var fear := _spawn("trzosek", spot.call(3, 8))
	fear._flee_src = spot.call(3, 3)
	for w in run + [corner, fire, fear]:
		w.active = true
		w.hp = 1000.0
		w._panic = 2.4
	fire._ignite(2.0)
	fire._panic = 2.4
	fear._beh._dread = Pack.Dread.STALKER
	var goals: Array = []
	var near := INF                                        # najbliżej źródła w czasie ucieczki
	var ends: Array = []
	var stuck := 0.0
	var r := {"corner_at": NAN, "fight_at": NAN, "bite_at": NAN, "face": true, "flips": 0, "fire_bite": false, "fear_corner": 0.0, "fear_bite": false, "rest": true}
	var flail := 0.0
	var t := 0.0
	while t < 4.2:
		player.hp = 5
		player._invuln = 0.0
		await get_tree().physics_frame
		t += dt
		if t < 2.3:
			for w in run:
				near = minf(near, w.global_position.distance_to(src))
				if w._beh.flight == Pack.Flight.RUN and absf(w.velocity.x) < 20.0 and w.is_on_floor():
					stuck += dt
			ends = run.map(func(w: Node2D) -> int: return int(w.global_position.distance_to(src)))
		if goals.is_empty() and run.all(func(w: Node2D) -> bool: return w._beh.flee_goal != Vector2.INF):
			for w in run:
				goals.append(w._beh.flee_goal)
		if corner._beh.flight == Pack.Flight.CORNER:
			if is_nan(float(r.corner_at)):
				r.corner_at = t
			elif t > float(r.corner_at) + 0.1:
				r.face = bool(r.face) and corner._facing < 0.0
		elif not is_nan(float(r.corner_at)) and is_nan(float(r.fight_at)) and corner._panic <= 0.0:
			r.fight_at = t
		if corner.visual_attack_seq > 0 and is_nan(float(r.bite_at)):
			r.bite_at = t
		if fire._beh.flight == Pack.Flight.FLAIL and fire._burn > 0.0:
			if flail != 0.0 and fire._beh._flail_dir != flail:
				r.flips += 1
			flail = fire._beh._flail_dir
		r.fire_bite = bool(r.fire_bite) or fire._burn > 0.0 and fire.winding
		if fear._beh.flight == Pack.Flight.CORNER:
			r.fear_corner = float(r.fear_corner) + dt
		r.fear_bite = bool(r.fear_bite) or fear._panic > 0.0 and fear.winding
	var far := INF
	var apart := INF
	for i in goals.size():
		far = minf(far, (goals[i] as Vector2).distance_to(src))
		for j in i:
			apart = minf(apart, (goals[i] as Vector2).distance_to(goals[j]))
	check("wataha/ucieczka: każdy do innej kryjówki, co najmniej %.0f px od źródła" % Pack.FLEE_R, goals.size() == 3 and far >= Pack.FLEE_R and apart >= Pack.FLEE_HUDDLE,
		"cele najbliżej %.0f px od źródła, odstęp %.0f px" % [far, apart])
	check("wataha/ucieczka: biegną bez postoju i nie zbliżają się do źródła, po 2,3 s są daleko", near >= 45.0 and stuck <= 0.15 and ends.min() >= Pack.CORNER_R,
		"najbliżej %.0f px, postój w biegu %.2f s, na koniec %s px" % [near, stuck, str(ends)])
	var held: float = float(r.fight_at) - float(r.corner_at)
	check("wataha/róg: bez wyjścia staje przodem do gracza i po %.1f–%.1f s rusza do ataku" % [Pack.CORNER_T.x, Pack.CORNER_T.y],
		bool(r.face) and held >= Pack.CORNER_T.x - dt and held <= Pack.CORNER_T.y + 3.0 * dt and not is_nan(float(r.bite_at)) and float(r.bite_at) > float(r.fight_at),
		"w rogu od %.2f s, walczy od %.2f, cios w %.2f" % [r.corner_at, r.fight_at, r.bite_at])
	check("wataha/ogień: w ślepym pokoju miota się tam i z powrotem, nie gryzie", int(r.flips) >= 2 and not r.fire_bite, "nawrotów %d" % r.flips)
	check("wataha/Stalker: w rogu szczerzy kły do końca strachu, nie atakuje", float(r.fear_corner) > Pack.CORNER_T.y + 0.3 and not r.fear_bite, "w rogu %.2f s" % r.fear_corner)
	check("wataha/ucieczka: po panice stan i trasa wyczyszczone", (run + [corner, fire, fear]).all(func(w: Node2D) -> bool: return w._panic <= 0.0 and w._beh.flight == Pack.Flight.NONE and w._beh.flee_goal == Vector2.INF))
	for n in run + [corner, fire, fear, den["body"]]:
		n.queue_free()
	level.nav = den["nav"]
	player.remove_meta(Pack.TURN)
	player.hp = hp0
	player._invuln = 0.0
	player.global_position = orig
	player.set_physics_process(true)
	await get_tree().physics_frame

## Dźwięki Trzoska (raport Trzosek-AAA S2–S3): ostrzegawczy warkot jako alert i w postawie, zęby w ciele i w powietrzu w klatce kontaktu u każdego
## peera (raz na cios), warkot w postawie jeden na całą watahę co GROWL_GAP s.
func _test_trzosek_voice() -> void:
	var y := -9500.0
	var at := Vector2(FAR_X + 32000.0, y)
	var fam: Array = []
	for ev in ["alert", "guard", "bite", "snap", "attack"]:
		var v: Array = EnemyDefs.voice("trzosek", ev)
		fam.append(String(v[0]) if not v.is_empty() else "")
	check("Trzosek/dźwięk: warkot w alercie i postawie, zęby w ciele i w powietrzu, szczek w zapowiedzi",
		fam == ["trzosek_growl", "trzosek_growl", "trzosek_bite", "trzosek_snap", "trzosek_attack"], str(fam))
	var pair: Array = []
	for i in 2:
		var w := _spawn("trzosek", at + Vector2(i * 20.0, 0.0))
		w.set_physics_process(false)
		w.active = true
		pair.append(w)
	var a: Node2D = pair[0]
	a._visual_attack(a.visual_attack_seq + 1, "snap")          # zdarzenie ciosu, jak u klienta
	check("Trzosek/dźwięk: głos kontaktu z rodzaju ciosu", a._beh.contact_voice() == "snap" and a._voiced_attack != a.visual_attack_seq)
	a._present_tick(0.016)
	check("Trzosek/dźwięk: kontakt zabrzmiał raz", a._voiced_attack == a.visual_attack_seq)
	for w in pair:
		w._beh.face_off = true
	Pack._growl_ms = Time.get_ticks_msec() - 10
	a._beh.present(0.016)
	var next: int = Pack._growl_ms
	pair[1]._beh.present(0.016)
	check("Trzosek/dźwięk: warkot w postawie — jeden głos na watahę, potem %.1f–%.1f s ciszy" % [Pack.GROWL_GAP.x, Pack.GROWL_GAP.y],
		next - Time.get_ticks_msec() >= int(Pack.GROWL_GAP.x * 1000.0) - 60 and Pack._growl_ms == next, "następny za %d ms" % (next - Time.get_ticks_msec()))
	Pack._growl_ms = 0
	a.winding = true
	a._beh.present(0.016)
	check("Trzosek/dźwięk: w zapowiedzi nie warczy (szczeka)", Pack._growl_ms == 0)
	for w in pair:
		w.queue_free()
	await get_tree().physics_frame
	# poszczekiwanie i skowyt (S4, 1.7.914): raz na watahę, sam dźwięk
	var noise0: float = NoiseMgr.level
	var serial0: int = NoiseMgr.noise_serial
	var pack: Array = []
	for dx in [0.0, 60.0, 120.0, 900.0]:                 # ostatni sam, poza zasięgiem głosu
		var w := _spawn("trzosek", at + Vector2(dx, -600.0))
		_idle_ally(w)
		pack.append(w)
	var cries := func() -> Array:
		return pack.map(func(w: Node2D) -> String: return "%s%d" % [w._beh.cry, w._beh.cry_seq])
	for w in pack:
		if w != pack[1]:
			w._beh.shout_sighting(at)
	var early: Array = cries.call()
	for w in pack:
		w._beh.tick_awake(Pack.YAP_WAIT + 0.01)
	var yaps: Array = cries.call()
	check("Trzosek/dźwięk: kto daje znać kolegom, poszczekuje %.2f s później — raz na watahę, samotny nie" % Pack.YAP_WAIT, early == ["0", "0", "0", "0"] and yaps == ["yap1", "0", "0", "0"]
		and int(pack[0].view_info()["cry_seq"]) == 1 and String(pack[0].view_info()["cry"]) == "yap", "%s → %s" % [early, yaps])
	for w in [pack[3], pack[2]]:
		w._beh.on_death()
		w.alive = false
	pack[0]._beh.fear = 0.9
	pack[1]._beh.fear = 0.9
	var last := _spawn("trzosek", at + Vector2(90.0, -600.0))
	_idle_ally(last)
	last._beh.on_death()                                # ginie trzeci: reszta ucieka, skowyczy jeden
	last.alive = false
	var yelps: Array = pack.slice(0, 2).map(func(w: Node2D) -> int: return 1 if w._beh.cry == "yelp" else 0)
	check("Trzosek/dźwięk: załamane morale — jeden skowyt na watahę", pack[0]._panic > 0.0 and pack[1]._panic > 0.0 and yelps[0] + yelps[1] == 1, str(cries.call()))
	check("Trzosek/dźwięk: głosy watahy nie robią hałasu w NoiseMgr", NoiseMgr.level <= noise0 and NoiseMgr.noise_serial == serial0)
	var bits := true
	for b in 8:
		pack[1]._beh.apply_net_bits(b)
		var vi: Dictionary = pack[1].view_info()
		bits = bits and pack[1]._beh.net_bits() == b and bool(vi["arcing"]) == (b & 2 != 0) and bool(vi["at_prey"]) == (b & 4 != 0)
	check("wataha/sieć: zwrot z bliska, obieg i wejście na swoją kolej dochodzą do klienta i do widoku", bits)
	for w in pack + [last]:
		w.queue_free()
	await get_tree().physics_frame

## Dobieg susami (raport Trzosek-AAA L6, 1.7.916): w paśmie BOUND_FAR przed ofiarą wilk przysiada na BOUND_COIL s i skacze 30–50 px szybciej, niż
## biegnie; w locie kula rani, ale nie hamuje. Pod niskim stropem, za uciekającym i tuż przed ofiarą nie skacze. Przytrzymanego serią reszta mija,
## szybsza o SPUR. Do 1.7.915 każda kula hamowała biegnącego czterokrotnie, a koledzy ustawiali się za nim w kolejce.
func _test_trzosek_bound() -> void:
	var y := -9500.0
	var x := FAR_X + 35000.0
	var orig := player.global_position
	var dt := 1.0 / Engine.physics_ticks_per_second
	var strip := _floor(x - 400.0, x + 1200.0, y)
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.remove_meta(Pack.TURN)
	var full: float = 88.0 * Difficulty.m("enemy_speed")
	var hp0: int = player.hp
	var run := func(mode: String) -> Dictionary:
		player.hp = 5
		player._invuln = 0.0
		player.velocity = Vector2.ZERO
		player.global_position = Vector2(x + 210.0, y)
		player.remove_meta(Pack.TURN)
		var roof: Node2D = _block(Vector2(x + 100.0, y - 19.0 - 8.0), Vector2(500.0, 16.0)) if mode == "roof" else null
		var e := _spawn("trzosek", Vector2(x, y))
		e.hp = 1000.0
		await get_tree().physics_frame
		e.active = true
		var r := {"n": 0, "coil": 0.0, "px": [], "v": [], "near": INF, "kept": true, "hurt": 0.0, "top": 0.0, "bite": 0}
		var t := 0.0
		var coil := 0.0
		var from := NAN
		while t < 4.0 and e.visual_attack_seq == 0:
			if mode == "flee":
				player.velocity.x = 95.0
				player.global_position.x = minf(player.global_position.x + 95.0 * dt, e.global_position.x + 100.0)      # ucieka, a wilk stale ma go w paśmie susów
			await get_tree().physics_frame
			t += dt
			if e._beh._bound_off < INF:
				coil += dt
				r.coil = maxf(float(r.coil), coil)
			elif e._beh.bounding:
				if is_nan(from):
					from = e.global_position.x
					r.n += 1
					(r.v as Array).append(absf(e.velocity.x))
				if mode == "shot" and coil > 0.0 and not e.is_on_floor():
					var was: float = e.velocity.x
					var hp: float = e.hp
					e.take_hit({"amount": 5.0, "dir": Vector2.LEFT, "pos": e.global_position + Vector2(8.0, -8.0), "shooter": int(player.player_id), "type": "bullet", "knock": 55.0})
					coil = 0.0
					await get_tree().physics_frame
					t += dt
					r.hurt += hp - e.hp
					r.kept = bool(r.kept) and is_equal_approx(e.velocity.x, was) and e._facing > 0.0
				r.top = maxf(float(r.top), y - e.global_position.y)
			else:
				if not is_nan(from) and e.is_on_floor():
					(r.px as Array).append(e.global_position.x - from)
					r.near = minf(float(r.near), absf(player.global_position.x - e.global_position.x))
					from = NAN
				coil = 0.0
		r.bite = e.visual_attack_seq
		r.t = t
		e.queue_free()
		if roof != null:
			roof.queue_free()
		await get_tree().physics_frame
		return r
	var free: Dictionary = await run.call("free")
	var px: Array = free.px
	check("Trzosek/sus: w paśmie %d px przysiada na %.2f s i skacze 30–50 px z prędkością do %.1f × biegu" % [int(Pack.BOUND_FAR), Pack.BOUND_COIL, Pack.BOUND_K],
		int(free.n) >= 1 and absf(float(free.coil) - Pack.BOUND_COIL) <= 0.035 and not px.is_empty() and float(px.min()) >= 28.0 and float(px.max()) <= 52.0 and float((free.v as Array).max()) <= full * Pack.BOUND_K + 1.0
		and float((free.v as Array).max()) > full and float(free.top) >= 9.0 and float(free.top) <= 14.0, "%d susy, przysiad %.2f s, %s px, %s px/s, szczyt %.1f px" % [free.n, free.coil, px, free.v, free.top])
	check("Trzosek/sus: ląduje przed ofiarą, nie w niej, i kłapie", float(free.near) >= Pack.STOP and int(free.bite) == 1, "najbliżej %.0f px, kłapnięcie po %.2f s" % [free.near, free.t])
	var shot: Dictionary = await run.call("shot")
	check("Trzosek/sus: kula w locie rani, ale nie hamuje ani nie odwraca", float(shot.hurt) >= 5.0 and shot.kept, "rany %.0f, tor bez zmian %s" % [shot.hurt, shot.kept])
	var roof: Dictionary = await run.call("roof")
	check("Trzosek/sus: pod niskim stropem biegnie zwyczajnie", int(roof.n) == 0 and int(roof.bite) == 1, "%d susów" % roof.n)
	var flee: Dictionary = await run.call("flee")
	check("Trzosek/sus: za uciekającym nie skacze", int(flee.n) == 0, "%d susów" % flee.n)
	# seria trzyma jednego
	player.hp = 5
	player.velocity = Vector2.ZERO
	player.global_position = Vector2(x + 190.0, y)
	player.remove_meta(Pack.TURN)
	var a := _spawn("trzosek", Vector2(x + 30.0, y))
	var b := _spawn("trzosek", Vector2(x, y))
	for w in [a, b]:
		w.hp = 1000.0
	await get_tree().physics_frame
	for w in [a, b]:
		w.active = true
	var t := 0.0
	var shots := 0.0
	var spur := Vector2.ONE                                  # x — trzymany, y — wolny
	var passed := NAN
	while t < 2.0 and is_nan(passed):
		if t >= shots and a._target == player and b._target == player:
			a.take_hit({"amount": 1.0, "dir": Vector2.LEFT, "pos": a.global_position + Vector2(8.0, -8.0), "shooter": int(player.player_id), "type": "bullet", "knock": 55.0})
			shots = t + 0.12
		await get_tree().physics_frame
		t += dt
		spur = spur.max(Vector2(a._beh.speed_mult(), b._beh.speed_mult()))
		if b.global_position.x > a.global_position.x + 6.0:
			passed = t
	check("wataha/sus: gdy seria trzyma jednego, drugi przyspiesza o %d%% i go mija" % roundi((Pack.SPUR - 1.0) * 100.0), not is_nan(passed) and spur.is_equal_approx(Vector2(1.0, Pack.SPUR)), "minął po %.2f s, prędkość × %s" % [passed, spur])
	for n in [a, b, strip]:
		n.queue_free()
	player.hp = hp0
	player.global_position = orig
	player._invuln = 0.0
	player.set_physics_process(true)
	await get_tree().physics_frame

## Przewodnik watahy (raport Trzosek-AAA L8, 1.7.916): środkowy z grupy od trzech wilków, tak samo u każdego gracza; pierwszy wstaje na hałas, choć stoi
## dalej, nawołuje za kolegę, a w widoku mówi o tym kontrakt. Siła, strefa trafień i prędkość jak u innych.
func _test_trzosek_leader() -> void:
	var at := func(cols: Array, row := 0.0) -> Array: return cols.map(func(c: float) -> Vector2: return Vector2(c * 16.0, row))
	var camp: Array = at.call([121.0, 101.0, 108.0, 105.0, 116.0])
	var two: Array = at.call([10.0, 14.0])
	var rows: Array = at.call([10.0, 12.0]) + at.call([11.0], 160.0) + at.call([30.0, 37.0, 45.0])
	check("wataha/przewodnik: środkowy z grupy od trzech, para i piętro niżej się nie liczą", Pack.leaders(camp) == [2] and Pack.leaders(two) == [] and Pack.leaders(rows) == [4] and Pack.leaders([]) == [],
		"%s %s %s" % [Pack.leaders(camp), Pack.leaders(two), Pack.leaders(rows)])
	var y := -9500.0
	var x := FAR_X + 36500.0
	var dt := 1.0 / Engine.physics_ticks_per_second
	var strip := _floor(x - 200.0, x + 600.0, y)
	var names: Array = Director.spawn_at(["trzosek", "wolek", "trzosek", "trzosek"], Vector2(x, y), Vector2(x, y))
	var lead: Array = names.map(func(n: String) -> bool:
		var w: Node = level.get_node(n)
		return String(w.kind) == "trzosek" and bool(w.view_info()["leader"]))
	check("wataha/przewodnik: wędrowcy dyrektora też go mają, jednego", lead == [false, false, true, false], str(lead))
	for n in names:
		Director._roamers.erase(n)
		level.get_node(n).queue_free()
	await get_tree().physics_frame
	var noise0: float = NoiseMgr.level
	var pack: Array = []
	for dx in [0.0, 45.0, 90.0, 130.0]:
		pack.append(_spawn("trzosek", Vector2(x + dx, y)))
	pack[2]._beh.leader = true
	var same: bool = pack[2]._hurt_h() == pack[0]._hurt_h() and pack[2].hp == pack[0].hp and pack[2]._beh.speed_mult() == pack[0]._beh.speed_mult()
	await get_tree().physics_frame
	await get_tree().physics_frame
	NoiseMgr.last_noise_pos = Vector2(x - 10.0, y)
	NoiseMgr.last_noise_amount = 45.0
	NoiseMgr.noise_serial += 1
	var up := [NAN, NAN, NAN, NAN]
	var t := 0.0
	while t < 0.8:
		for i in 4:
			if is_nan(float(up[i])) and pack[i].active:
				up[i] = t
		await get_tree().physics_frame
		t += dt
	check("wataha/przewodnik: na hałas wstaje pierwszy, choć stoi dalej, a reszta falą od niego", float(up[2]) <= 3.0 * dt and [0, 1, 3].all(func(i: int) -> bool: return float(up[i]) > float(up[2]) + 0.1 and float(up[i]) <= 0.7) and same,
		"%.2f / %.2f / %.2f / %.2f s" % up)
	NoiseMgr.level = noise0
	for w in pack:
		w.set_physics_process(false)
		_idle_ally(w)
		w._beh.yap_cd = 0.0
		w._beh.share_cd = 0.0
	pack[0]._beh.shout_sighting(Vector2(x - 100.0, y))
	for w in pack:
		w._beh.tick_awake(Pack.YAP_WAIT + 0.01)
	var cries: Array = pack.map(func(w: Node2D) -> int: return w._beh.cry_seq)
	check("wataha/przewodnik: gracza zauważył kolega, a nawołuje przewodnik", cries == [0, 0, 1, 0], str(cries))
	pack[2].reset_enemy()
	check("wataha/przewodnik: po restarcie dalej prowadzi", pack[2]._beh.leader and not pack[0]._beh.leader)
	for n in pack + [strip]:
		n.queue_free()
	await get_tree().physics_frame

## Model wroga z jednym zdarzeniem uderzenia tasaka (`_test_butcher_etap3`).
class ChopModel extends Node3D:
	var kind := "rzeznik"
	var _face := 1.0
	func take_fx() -> Array:
		return [{"ev": "chop", "dx": 20.0, "dir": 1.0}]

class ScriptErrors extends Logger:
	var n := 0
	func _log_error(_fn: String, _file: String, _line: int, _code: String, _why: String, _notify: bool, type: int, _stack: Array[ScriptBacktrace]) -> void:
		n += int(type == ERROR_TYPE_SCRIPT)

## Cel znika w trakcie pościgu albo zapowiedzi (gracz wychodzi z sesji, ktoś rozbija barykadę): zachowanie watahy liczy dalej bez błędu skryptu.
## Przypisanie usuniętego węzła do zmiennej z typem przerywa funkcję w każdej klatce aż do wyboru nowego celu (1.7.913–1.7.916).
func _test_trzosek_gone() -> void:
	var y := -9500.0
	var x := FAR_X + 35000.0
	var strip := _floor(x - 200.0, x + 200.0, y)
	var e := _spawn("trzosek", Vector2(x, y))
	await get_tree().physics_frame
	e.active = true
	var log := ScriptErrors.new()
	OS.add_logger(log)
	for field in ["_target", "_windup_target", "_claw_wall"]:
		e._ai = e.Ai.WINDUP if field == "_windup_target" else e.Ai.CHASE
		e._windup = 0.2 if field == "_windup_target" else 0.0
		e.winding = field == "_windup_target"
		var ghost := StaticBody2D.new()
		main.add_child(ghost)
		ghost.global_position = e.global_position + Vector2(40.0, 0.0)
		e.set(field, ghost)
		ghost.free()
		e._beh.before_slide(1.0 / 60.0)
		e._beh._eyes_on()
		e._beh._boards_px()
		e.set(field, null)
	e.winding = false
	OS.remove_logger(log)
	check("Trzosek: cel albo barykada znika w trakcie pościgu i zapowiedzi — bez błędu skryptu", log.n == 0, "błędów %d" % log.n)
	# barykada ze skrzynią obok: skrzynia też jest w grupie „enemies” i w siatce sąsiadów, ale nie jest wilkiem
	var wall = level.BREAKABLE.new()
	wall.rows = 3
	wall.position = Vector2(x + 20.0, y)
	level.add_child(wall)
	var crate := _crate_at(Vector2(x - 10.0, y - 7.0))
	var mate := _spawn("trzosek", Vector2(x - 4.0, y))
	for w in [e, mate]:
		w.set_physics_process(false)
		w.active = true
		w._ai = w.Ai.CHASE
		w._claw_wall = wall
		w._beh.boards = Pack.Boards.NONE
	await get_tree().physics_frame
	var errs := log.n
	var near_crate: bool = crate in e._near(e.global_position, Pack.BOARDS_R * 2.0)
	OS.add_logger(log)
	e._beh.boards = e._beh._boards_role()
	mate._beh.boards = mate._beh._boards_role()
	OS.remove_logger(log)
	check("Trzosek/barykada: skrzynia obok nie psuje podziału łap — jeden drapie wysoko, drugi kopie, bez błędu skryptu",
		near_crate and log.n == errs and e._beh.boards == Pack.Boards.HIGH and mate._beh.boards == Pack.Boards.LOW, "błędów %d, role %d i %d, skrzynia w sąsiadach %s" % [log.n - errs, e._beh.boards, mate._beh.boards, near_crate])
	for n in [wall, crate, mate]:
		n.queue_free()
	e.queue_free()
	strip.queue_free()
	await get_tree().physics_frame

## Masa Trzoska (raport Trzosek-AAA A4–A6, 1.7.915, enemy_pack.gd): rusza przez ponad 0,1 s, a nie w jednej klatce; gdy gracz go przeskoczy, sunie jeszcze
## ok. 8 px i zaczyna obrót, zanim stanie; odrzut broni zostaje w prędkości i nie odwraca go tyłem.
func _test_trzosek_weight() -> void:
	var y := -9500.0
	var x := FAR_X + 33000.0
	var hp0: int = player.hp
	var orig := player.global_position
	var strip := _floor(x - 400.0, x + 600.0, y)
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.hp = 5
	player._invuln = 0.0
	player.remove_meta(Pack.TURN)
	player.global_position = Vector2(x + 190.0, y)
	Pack._bound_free = INF                                  # bieg i skok na stopień bez susów (`_test_trzosek_bound`)
	var e := _spawn("trzosek", Vector2(x, y))
	await get_tree().physics_frame
	e.active = true
	var full: float = float(e._def["speed"]) * Difficulty.m("enemy_speed")
	var r := {"start": 0.0, "gain": 0.0, "launch": false, "over": 0.0, "brake": 0.0, "skid": false, "veer": false, "turn_v": NAN, "back": NAN}
	var t := 0.0
	var v := 0.0
	var dt := get_physics_process_delta_time()
	while t < 3.0 and player.global_position.x - e.global_position.x > 60.0:
		await get_tree().physics_frame
		t += dt
		r.gain = maxf(float(r.gain), (e.velocity.x - v) / dt)
		r.launch = bool(r.launch) or int(e.view_info()["mass"]) == Pack.Mass.LAUNCH
		if e.velocity.x > 1.0 and e.velocity.x < full * 0.97:
			r.start += dt
		v = e.velocity.x
		dt = get_physics_process_delta_time()
	check("Trzosek/masa: rozpęd do %.0f px/s trwa 0,10–0,20 s, najwyżej %.0f px/s², wybicie widać" % [full, Pack.ACCEL],
		v >= full * 0.97 and float(r.start) >= 0.1 and float(r.start) <= 0.2 and float(r.gain) <= Pack.ACCEL * 1.05 and r.launch, "%.2f s, %.0f px/s², %s" % [r.start, r.gain, r.launch])
	var from: float = e.global_position.x
	player.global_position.x = from - 60.0                 # gracz przeskoczył nad wilkiem
	t = 0.0
	while t < 1.0 and is_nan(float(r.back)):
		await get_tree().physics_frame
		t += dt
		r.over = maxf(float(r.over), e.global_position.x - from)
		r.brake = maxf(float(r.brake), (v - e.velocity.x) / dt if e.velocity.x > 0.0 else 0.0)
		r.skid = bool(r.skid) or int(e.view_info()["mass"]) == Pack.Mass.SKID
		r.veer = bool(r.veer) or e._beh.veering and e._beh.server_facing()
		if e._facing < 0.0 and is_nan(float(r.turn_v)):
			r.turn_v = e.velocity.x
		if e.velocity.x < -full * 0.9:
			r.back = t
		v = e.velocity.x
		dt = get_physics_process_delta_time()
	check("Trzosek/masa: gracz przeskakuje wilka — ten sunie jeszcze 5–11 px, hamuje najwyżej %.0f px/s² i wraca w pełnym biegu" % Pack.SKID,
		float(r.over) >= 5.0 and float(r.over) <= 11.0 and float(r.brake) <= Pack.SKID * 1.05 and r.skid and not is_nan(float(r.back)),
		"%.1f px, %.0f px/s², z powrotem po %.2f s" % [r.over, r.brake, r.back])
	check("Trzosek/masa: obrót zaczyna się jeszcze w poślizgu, a klient dostaje zwrot z serwera", float(r.turn_v) > 0.0 and float(r.turn_v) <= Pack.TURN_V + 1.0 and r.veer, "przy %.0f px/s" % r.turn_v)
	# seria z karabinu w biegnącego na gracza
	player.global_position.x = e.global_position.x - 190.0
	e.hp = 1000.0
	var away := false
	var kept := INF
	var cringe := false
	for shot in 6:
		v = e.velocity.x
		e.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": e.global_position + Vector2(-8.0, -8.0), "shooter": int(player.player_id), "type": "bullet", "knock": 55.0})
		for i in 7:
			await get_tree().physics_frame
			away = away or e._facing > 0.0
			cringe = cringe or int(e.view_info()["mass"]) == Pack.Mass.CRINGE
			if i == 1:
				kept = minf(kept, e.velocity.x - v)                 # krok po trafieniu odrzut jeszcze w nim jest
	check("Trzosek/masa: odrzut kuli zostaje w prędkości, wilk kuli się i ani na chwilę nie odwraca się tyłem do strzelca", not away and kept >= 25.0 and cringe and e._beh.down_t <= 0.0,
		"tyłem %s, odrzut po kroku %.0f px/s, skulony %s" % [away, kept, cringe])
	e.queue_free()
	strip.queue_free()
	await get_tree().physics_frame
	await _trzosek_down(x, y)
	await _trzosek_coil(x, y)
	var w := _spawn("trzosek", Vector2(x, y))
	w.set_physics_process(false)
	var bits := true
	for b in 256:
		w._beh.apply_net_bits(b)
		w._beh.apply_pose_bits(b)
		var vi: Dictionary = w.view_info()
		bits = bits and w._beh.net_bits() == b and bool(vi["coil"]) == (b & 8 != 0) and bool(vi["down"]) == (b & 16 != 0) and w._beh.veering == (b & 32 != 0) and int(vi["mass"]) == b >> 6
	check("Trzosek/sieć: przysiad, przewrócenie, obrót w poślizgu i masa dochodzą do klienta i do widoku", bits)
	check("Trzosek/restart: licznik zmywania ran idzie w migawce i nie rusza reszty bitów", _wash_net(w))
	w.queue_free()
	Pack._bound_free = 0.0
	player.hp = hp0
	player._invuln = 0.0
	player.global_position = orig
	player.set_physics_process(true)
	await get_tree().physics_frame

## Ciężkie trafienie (A6): przewraca na DOWN_T, przerywa zapowiedź, leżący nie gryzie i nie odwraca się; w powietrzu najpierw spada. Maczeta
## i jedna śrucina SPREAD-12 nie przewracają, dwie śruciny jednego strzału i wybuch tak.
func _trzosek_down(x: float, y: float) -> void:
	var strip := _floor(x - 300.0, x + 300.0, y)
	var me := int(player.player_id)
	player._invuln = 0.0
	player.remove_meta(Pack.TURN)
	player.global_position = Vector2(x + 18.0, y)
	var e := _spawn("trzosek", Vector2(x, y))
	e.active = true
	e.hp = 1000.0
	var t := 0.0
	while t < 2.0 and not e.winding:
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	var began: bool = e.winding
	var buck := {"amount": 4.0, "dir": Vector2.LEFT, "pos": e.global_position + Vector2(8.0, -8.0), "shooter": me, "type": "bullet", "pellets": 8, "stun": 0.5, "knock": 45.0, "heavy": true}
	for i in 4:
		e.take_hit(buck)
	var at: float = e.global_position.x
	var lay := 0.0
	var bit := false
	var turned := false
	var shown := true
	var dt := get_physics_process_delta_time()
	while lay < 2.0 and e._beh.down_t > 0.0:
		bit = bit or e.winding
		turned = turned or e._facing < 0.0
		shown = shown and bool(e.view_info()["down"])
		await get_tree().physics_frame
		lay += dt
		dt = get_physics_process_delta_time()
	var slid: float = at - e.global_position.x
	check("Trzosek/ciężkie trafienie: śrut z bliska przerywa zapowiedź i kładzie go na %.2f s; leżąc nie gryzie i nie odwraca się" % Pack.DOWN_T,
		began and not bit and not turned and shown and absf(lay - Pack.DOWN_T) <= 0.05, "zapowiedź %s, leżał %.2f s, gryzł %s, odwrócił się %s" % [began, lay, bit, turned])
	check("Trzosek/ciężkie trafienie: sunie po ziemi za odrzutem", slid >= 8.0 and slid <= 60.0, "%.0f px" % slid)
	t = 0.0
	var seq: int = e.visual_attack_seq
	player._invuln = 0.0
	while t < 3.0 and e.visual_attack_seq == seq:
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	check("Trzosek/ciężkie trafienie: zrywa się i gryzie dalej", e.visual_attack_seq > seq, "po %.2f s" % t)
	e.set_physics_process(false)
	var falls: Array = []
	var spread := {"amount": 7.0, "dir": Vector2.LEFT, "pos": e.global_position + Vector2(8.0, -8.0), "shooter": me, "type": "bullet", "pellets": 5, "heavy": true}
	for c in [[spread], [spread, spread], [{"amount": 22.0, "dir": Vector2.LEFT, "pos": e.global_position, "shooter": me, "type": "melee", "knock": 60.0}], []]:
		e._beh.down_t = 0.0
		e._beh._volley_end = 0.0
		await get_tree().physics_frame
		if c.is_empty():
			e.take_bullet(e.global_position + Vector2(30.0, 0.0), 1.0)
		for info in c:
			e.take_hit(info)
		falls.append(e._beh.down_t > 0.0)
	check("Trzosek/ciężkie trafienie: jedna śrucina i maczeta nie przewracają, dwie śruciny jednego strzału i wybuch tak", falls == [false, true, false, true], str(falls))
	e.queue_free()
	var air := _spawn("trzosek", Vector2(x - 100.0, y - 70.0))
	air.active = true
	air.hp = 1000.0
	await get_tree().physics_frame
	air.take_hit(buck)
	var held := true
	t = 0.0
	while t < 2.0 and not air.is_on_floor():
		held = held and is_equal_approx(air._beh.down_t, Pack.DOWN_T)
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	check("Trzosek/ciężkie trafienie: trafiony w powietrzu najpierw spada, potem leży całe %.2f s" % Pack.DOWN_T, held and t > 0.1 and air._beh.down_t > Pack.DOWN_T - 0.05, "spadał %.2f s" % t)
	air.queue_free()
	strip.queue_free()
	await get_tree().physics_frame

## Skok (A5): przysiad co najmniej 3 klatki przed wybiciem, z biegu bez utraty prędkości i bez obcierania się o stopień; oparty o stopień z miejsca
## przysiada raz i skacze.
func _trzosek_coil(x: float, y: float) -> void:
	var t1 := float(level.TILE)
	var strip := _floor(x - 300.0, x + 400.0, y)
	var edge: float = x + 76.0
	var block := _block(Vector2(edge + t1 * 5.0, y - t1 * 0.5), Vector2(t1 * 10.0, t1))
	player.global_position = Vector2(edge + t1 * 8.0, y - t1)
	for run in [true, false]:
		player._invuln = 0.0
		player.remove_meta(Pack.TURN)
		var e := _spawn("trzosek", Vector2(x - 10.0 if run else edge - 6.0, y))
		await get_tree().physics_frame
		e.omniscient = true                                     # krawędź stopnia zasłania mu gracza, a graf nawigacji tu nie sięga
		e.active = true
		var coil := 0.0
		var before := 0.0                                       # ile przysiadał tuż przed wybiciem
		var slow := INF
		var wall := 0
		var top := 0.0
		var t := 0.0
		var up := NAN
		while t < 3.0 and e.global_position.x < edge + 40.0:
			await get_tree().physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			if e._beh.coiled:
				coil += 1.0 / Engine.physics_ticks_per_second
				slow = minf(slow, e.velocity.x)
			elif e.is_on_floor():
				coil = 0.0
			if not e.is_on_floor() and is_nan(up) and top > 0.5:
				up = t
				before = coil
			wall += int(e.is_on_wall())
			top = maxf(top, y - e.global_position.y)
		var there: bool = absf(y - t1 - e.global_position.y) < 8.0
		if run:
			check("Trzosek/skok: w biegu przysiada co najmniej 0,05 s przed wybiciem, nie zwalnia i nie dotyka stopnia", there and before >= 0.049 and slow > 80.0 * Difficulty.m("enemy_speed") and wall == 0 and top <= 25.0,
				"przysiad %.2f s, najwolniej %.0f px/s, %d klatek przy ścianie, szczyt %.1f px" % [before, slow, wall, top])
		else:
			check("Trzosek/skok: z miejsca, oparty o stopień, przysiada raz i skacze", there and before >= 0.049 and before <= 0.2, "przysiad %.2f s, na górze po %.2f s" % [before, t])
		e.queue_free()
		await get_tree().physics_frame
	block.queue_free()
	await _trzosek_stairs(edge, y, false)
	await _trzosek_stairs(edge, y, true)
	strip.queue_free()
	await get_tree().physics_frame

## Schody: pięć stopni po kaflu co dwa kafle. Wilk skacze ze stopnia na stopień, nie uderza piersią w krawędź i nie zawraca w powietrzu —
## na wprost za graczem dwa stopnie wyżej (`graph` = false) i po trasie z grafu (węzły jak z nav.gd).
func _trzosek_stairs(edge: float, y: float, graph: bool) -> void:
	var t1 := float(level.TILE)
	var blocks: Array[Node] = []
	for i in 5:
		var left := edge + i * t1 * 2.0
		blocks.append(_block(Vector2((left + edge + t1 * 18.0) * 0.5, y - t1 * (i + 0.5)), Vector2(edge + t1 * 18.0 - left, t1)))
	var foot := func(px: float) -> float: return y - t1 * clampf(floorf((px - edge) / (t1 * 2.0)) + 1.0, 0.0, 5.0)
	var e := _spawn("trzosek", Vector2(edge - 60.0, y))
	player.remove_meta(Pack.TURN)
	player.global_position = Vector2(edge + t1 * 16.0, y - t1 * 5.0)
	await get_tree().physics_frame
	e.omniscient = true
	e.active = true
	if graph:
		var path: Array = []
		for c in range(-4, 17):
			var px := edge + (c + 0.5) * t1
			var at := Vector2(px, foot.call(px))
			path.append({"pos": at, "kind": Nav.Edge.JUMP if not path.is_empty() and path[-1].pos.y - at.y > 1.0 else Nav.Edge.WALK})
		e._path = path
		e._path_i = 1
		e._path_goal = player.global_position
		e._repath = 99.0
		e._level_t = 1.0
	var t := 0.0
	var wall := 0
	var back := 0.0
	var from := NAN
	var last: float = e.global_position.x
	while t < 6.0 and e.global_position.x < edge + t1 * 9.0:
		player._invuln = 0.0
		if not graph:
			player.global_position = Vector2(e.global_position.x + 62.0, foot.call(e.global_position.x + 62.0))
			player.velocity = Vector2.ZERO
			e._level_t = 0.0                                        # tu nie ma grafu: dwa stopnie wyżej dłużej niż 0,35 s kazałyby mu go szukać
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		wall += int(e.is_on_wall())
		back = maxf(back, last - e.global_position.x)
		last = e.global_position.x
		if is_nan(from) and last >= edge - 16.0:
			from = t
	var v := t1 * 10.0 / maxf(t - from, 0.01)
	check("Trzosek/skok: pięć stopni pod rząd (%s) bez uderzenia w krawędź i bez cofania" % ("z grafu" if graph else "na wprost"), t < 6.0 and wall == 0 and back <= 0.05 and v >= 0.7 * 88.0 * Difficulty.m("enemy_speed"),
		"%d klatek przy ścianie, cofnął się o %.1f px, średnio %.0f px/s" % [wall, back, v])
	e.queue_free()
	for b in blocks:
		b.queue_free()
	await get_tree().physics_frame

## Na mapie 1.3 szyb po lewej stronie wyspy Ślepca: wróg słyszący strzał z drugiej strony szybu dochodzi do krawędzi, ale stawał na niej w miejscu (krawędź zejścia FALL
## kończyła marsz 3 px od środka węzła, czyli dokładnie na krawędzi). Teraz schodzi w szyb i idzie dalej ścieżką.
func _test_slepiec_shaft() -> void:
	var Defs := load("res://scripts/enemy_defs.gd")
	var cfg: Dictionary = Defs.DEFS["slepiec"]
	check("Ślepiec: 100 HP, 2 obrażenia, skacze (nie jest ‚lalką do bicia’)", float(cfg["hp"]) >= 100.0 and int(cfg["damage"]) == 2 and bool(cfg["leap"]))
	var e := level.get_node_or_null("Slepiec1") as CharacterBody2D
	if e == null:
		check("szyb: mapa 1.3 ma Ślepca na wyspie (Slepiec1)", false)
		return
	var t := float(level.TILE)
	e.global_position = Vector2(51.0 * t + 8.0, 27.0 * t - 1.0)
	e.velocity = Vector2.ZERO
	e._home = e.global_position
	e.active = false
	await get_tree().physics_frame
	e.take_hit({"amount": 1.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "bullet"})
	e._lead_at(Vector2(34.0 * t, 40.0 * t - 8.0))                            # ślad na dnie szybu, po drugiej stronie (przed deskami `%` w kol. 31, D2)
	var tt := 0.0
	var y_max := 0.0
	var x_min := e.global_position.x
	while tt < 8.0 and y_max < 33.0 * t:
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
		y_max = maxf(y_max, e.global_position.y)
		x_min = minf(x_min, e.global_position.x)
	check("szyb: Ślepiec słyszący strzał z tamtej strony szybu schodzi w szyb, zamiast stać na krawędzi", y_max >= 33.0 * t, "najniżej y = %.1f kafla, x_min = %.1f, po %.1f s" % [y_max / t, x_min / t, tt])
	e.active = false
	e.global_position = Vector2(51.0 * t + 8.0, 27.0 * t - 1.0)
	e.velocity = Vector2.ZERO
	await get_tree().physics_frame

func _slepiec_all(only := "") -> void:
	for part in ["mechanics", "listen", "step", "shaft", "crash", "gap", "hurt", "mind", "brake"]:
		if only == "" or part in only.split("+"):
			await call("_test_slepiec_" + part)

## Jedna szarża Ślepca z miejsca na dźwięk `src`: co się wydarzyło do jej końca i końca ogłuszenia (czas z sumy `delta`).
func _blind_charge(e: CharacterBody2D, src: Vector2) -> Dictionary:
	e.active = true
	e._target = null
	e._beh.lunge_cd = 0.0
	e._lead_at(src)
	e._beh.maybe_lunge(src, absf(src.x - e.global_position.x), 3.0)
	var r := {"ran": false, "anim": true, "crash": false, "stun": 0.0, "far": 0.0, "at": 0.0, "face": 0.0, "noise": false, "end": "", "top": e.global_position.x, "slow": INF}
	var serial: int = NoiseMgr.noise_serial
	var t := 0.0
	while t < 4.0:
		var was: float = e.global_position.x
		var runs: bool = e._ai == e.Ai.LUNGE
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		if runs and e._sp != 4 and e._beh.lunge_t > 0.0:
			r.slow = minf(float(r.slow), absf(e.global_position.x - was) / dt)      # najwolniejszy krok szarży przed uderzeniem
		r.top = maxf(float(r.top), e.global_position.x)
		if e._ai == e.Ai.LUNGE:
			r.ran = true
			r.anim = bool(r.anim) and String(e.view_info().get("anim", "")) == "run"
		if NoiseMgr.noise_serial != serial:
			serial = NoiseMgr.noise_serial
			r.noise = bool(r.noise) or NoiseMgr.last_noise_pos.distance_to(e.global_position) < 60.0
		if e._sp == 4:
			if not bool(r.crash):
				r.crash = true
				r.at = e.global_position.x
			r.stun += dt
			r.far = maxf(float(r.far), absf(e.global_position.x - float(r.at)))
			r.face = e._view_facing
		elif bool(r.ran) and e._beh.lunge_t <= 0.0:
			break
	r.end = e.ai_name()
	return r

## Szarża w ścianę (raport Slepiec-AAA L1, 1.7.990, enemy_blind.gd `_crash`): rozpędzony wpada na mur, odbija się i stoi ogłuszony `lunge.crash` s, przodem do
## muru i bez hałasu dla reszty hordy. Hałas tuż przed murem też kończy się uderzeniem (`overrun`); mur dalej za źródłem, próg o kafel i start tuż przy
## murze — nie. Widok dostaje w szarży „run” (A3): arkusz 2D nie ma takiej animacji i do 1.7.970 model grał marsz.
func _test_slepiec_crash() -> void:
	var y := -10500.0
	var x := FAR_X + 38000.0
	var strip := _floor(x - 300.0, x + 400.0, y)
	var wall := _block(Vector2(x + 130.0, y - 32.0), Vector2(20.0, 64.0))      # lico ściany x + 120, styk ciała x + 114
	var stun: float = float((load("res://scripts/enemy_defs.gd").DEFS["slepiec"]["lunge"] as Dictionary)["crash"])
	var e := _spawn("slepiec", Vector2(x, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var r := await _blind_charge(e, Vector2(x + 105.0, y))
	check("Ślepiec/ściana: szarża na hałas 9 px przed murem kończy się uderzeniem i ogłuszeniem %.1f s" % stun,
		r.crash and absf(float(r.stun) - stun) < 0.05 and absf(float(r.at) - (x + 114.0)) < 2.0, str(r))
	var full: float = float(e._def["speed"]) * Difficulty.m("enemy_speed") * float((e._def["lunge"] as Dictionary)["mult"])
	check("Ślepiec/ściana: przed murem nie hamuje, uderza w pełnym biegu", float(r.slow) > full * 0.95, "najwolniej %.0f px/s z %.0f" % [r.slow, full])
	check("Ślepiec/ściana: odbija się o 3–10 px, zostaje przodem do muru i potem szuka", float(r.far) >= 3.0 and float(r.far) <= 10.0 and float(r.face) > 0.0 and e._sp == 0 and String(r.end) in ["search", "investigate"], str(r))
	check("Ślepiec/ściana: uderzenie nie robi hałasu dla hordy", not r.noise)
	check("Ślepiec/szarża: widok dostaje animację „run” przez całą szarżę", r.ran and r.anim)
	check("Ślepiec/szarża: poza szarżą widok bierze animację z arkusza", not e.view_info().has("anim"))
	e.global_position = Vector2(x, y)
	r = await _blind_charge(e, Vector2(x + 80.0, y))
	check("Ślepiec/ściana: mur 34 px za źródłem — staje za źródłem bez uderzenia", r.ran and not r.crash and float(r.top) < x + 100.0, str(r))
	e.global_position = Vector2(x + 106.0, y)
	r = await _blind_charge(e, Vector2(x + 118.0, y))
	check("Ślepiec/ściana: start 8 px od muru — za krótki rozbieg na uderzenie", not r.crash, str(r))
	e.global_position = Vector2(x, y)
	e._beh.lunge_cd = 0.0
	e._lead_at(Vector2(x + 105.0, y))
	e._beh.maybe_lunge(Vector2(x + 105.0, y), 105.0, 3.0)
	var t := 0.0
	while t < 3.0 and e._sp != 4:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	e._beh.lunge_cd = 0.0
	e._beh.maybe_lunge(Vector2(x - 60.0, y), 170.0, 3.0)
	check("Ślepiec/ściana: ogłuszony nie zaczyna kolejnej szarży", e._sp == 4 and e._beh.lunge_wind == 0.0)
	await _slepiec_bits(e, Vector2(x - 200.0, y))
	wall.queue_free()
	await get_tree().physics_frame
	var step := _block(Vector2(x + 130.0, y - 8.0), Vector2(20.0, 16.0))        # próg o kafel
	e._sp = 0
	e._beh.reset()
	e.global_position = Vector2(x, y)
	r = await _blind_charge(e, Vector2(x + 160.0, y))
	check("Ślepiec/ściana: próg o kafel to nie ściana — bez uderzenia", r.ran and not r.crash, str(r))
	for n in [e, strip, step]:
		n.queue_free()
	await get_tree().physics_frame

## Bity stanu Ślepca dla klientów (raport Slepiec-AAA L1). `e` — ogłuszony na serwerze. Druga sztuka gra klienta: dostaje paczki tak, jak podaje je
## `_sync`, a pozę dopiero z `apply_pose_bits`, gdy obraz dojdzie do chwili paczki. Stan z paczki jest wtedy ok. 0,1 s dalej i nie może wyprzedzać obrazu.
func _slepiec_bits(e: CharacterBody2D, at: Vector2) -> void:
	check("Ślepiec/bity: ogłuszony wysyła samo ogłuszenie, bez szarży", e._sp == 4 and e._beh.net_bits() & 3 == 1, "bity %d" % e._beh.net_bits())
	e._ai = e.Ai.LUNGE                                                        # paczka w tiku uderzenia wychodzi przed przeliczeniem `_ai`
	check("Ślepiec/bity: w tiku uderzenia też nie niosą szarży", e._beh.net_bits() & 3 == 1, "bity %d" % e._beh.net_bits())
	var c := _spawn("slepiec", at)
	c.set_physics_process(false)
	c._beh.lunge_t = 0.5
	c._ai = c.Ai.ALERT
	check("Ślepiec/bity: szarża od pierwszego tiku, zanim `_ai` się przeliczy", c._beh.net_bits() & 3 == 2, "bity %d" % c._beh.net_bits())
	c._beh.lunge_t = 0.0
	c._beh.apply_pose_bits(2)
	c._sp = 4                                                                 # paczka z uderzeniem już jest, obraz jeszcze biegnie
	c._ai = c.Ai.WINDUP
	c._net_face = 1.0                                                         # zwrot też z chwili obrazu: w bitach dalej patrzy w lewo
	check("Ślepiec/klient: obraz biegnie — „run”, bez ogłuszenia i ze zwrotem z tej chwili, choć paczka jest dalej",
		String(c.view_info().get("anim", "")) == "run" and int(c.view_info()["sp"]) == 0 and c._beh.view_facing() < 0.0 and c._beh.slams == 0)
	c._beh.apply_pose_bits(1 | 1024)
	c._beh.apply_pose_bits(1 | 1024)
	c._net_face = -1.0
	c._ai = c.Ai.ALERT
	await get_tree().process_frame
	check("Ślepiec/klient: obraz przy ścianie — ogłuszenie, zwrot z bitów (nie z nowszej paczki) i jedno uderzenie",
		int(c.view_info()["sp"]) == 4 and not c.view_info().has("anim") and c._beh.view_facing() > 0.0 and c._view_facing > 0.0 and c._beh.slams == 1, "uderzeń %d, zwrot %+.0f" % [c._beh.slams, c._view_facing])
	c._sp = 0                                                                 # w paczce już wstał
	check("Ślepiec/klient: ogłuszenie trwa na obrazie do końca", int(c.view_info()["sp"]) == 4)
	c._beh.reset()
	c._beh.slams = 0
	c._beh.apply_pose_bits(1)
	check("Ślepiec/klient: dołączający w trakcie ogłuszenia widzi je bez uderzenia", int(c.view_info()["sp"]) == 4 and c._beh.slams == 0)
	c._beh.reset()
	var shown: Array = []                                                     # pierwsze 0,1 s po dołączeniu: paczki biegu i uderzenia już są, obraz dopiero do nich dochodzi
	for step: Array in [["paczka", 2, 0], ["paczka", 1, 4], ["obraz", 2, 4], ["obraz", 1, 4]]:
		c._sp = int(step[2])
		if step[0] == "paczka":
			c._beh.apply_net_bits(int(step[1]))
		else:
			c._beh.apply_pose_bits(int(step[1]))
		shown.append(int(c.view_info()["sp"]))
	check("Ślepiec/klient: wróg pojawia się w biegu tuż przed ścianą — bieg, potem jedno ogłuszenie, nie dwa", shown == [0, 0, 0, 4] and c._beh.slams == 1, "%s, uderzeń %d" % [shown, c._beh.slams])
	c.queue_free()
	await get_tree().physics_frame

## Odstęp Ślepca (raport Slepiec-AAA L2, 1.7.990): szarża kończy się przed graczem, nie za nim (hamując w zamachu przenikał go); po szarży i ciosach stoi ≥ 8 px od środka gracza (pazury sięgają 14 px), przodem do niego, i dalej trafia;
## gracz wchodzący w niego dostaje krok w tył, ale nie z krawędzi podłogi.
func _test_slepiec_gap() -> void:
	var y := -10500.0
	var x := FAR_X + 39000.0
	var hp0: int = player.hp
	var orig := player.global_position
	var strip := _floor(x - 200.0, x + 300.0, y)
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	player.global_position = Vector2(x + 90.0, y)
	var e := _spawn("slepiec", Vector2(x, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	e.active = true
	e._lead_at(player.global_position)
	e._beh.maybe_lunge(player.global_position, 90.0, 3.0)
	var hits := 0
	var near := INF
	var back := false
	var t := 0.0
	while t < 5.0:
		player.hp = 5
		player._invuln = 0.0
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if player.hp < 5:
			hits += 1
		if hits > 0:
			near = minf(near, absf(player.global_position.x - e.global_position.x))
			back = back or e._view_facing < 0.0 or e.global_position.x > player.global_position.x
	check("Ślepiec/odstęp: po pierwszym ciosie najbliżej ≥ 8 px od środka gracza, przed nim, przodem i dalej trafia", hits >= 2 and near >= 8.0 and not back,
		"trafień %d, najbliżej %.1f px, za graczem albo tyłem %s" % [hits, near, back])
	player.global_position.x = e.global_position.x + 3.0                      # gracz wszedł w niego
	t = 0.0
	while t < 0.4:
		player.hp = 5
		player._invuln = 0.0
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	check("Ślepiec/odstęp: gracz wchodzi w niego — ustępuje krok w tył, przodem do gracza", absf(player.global_position.x - e.global_position.x) >= 8.0 and e._view_facing > 0.0,
		"%.1f px, zwrot %+.0f" % [player.global_position.x - e.global_position.x, e._view_facing])
	await _slepiec_runner(e, Vector2(x, y))
	await _slepiec_blunder(e, Vector2(x, y))
	await _slepiec_settled(e, Vector2(x, y))
	await _slepiec_nearer(e, Vector2(x, y))
	_slepiec_front(e, Vector2(x, y))
	await _slepiec_cross(e, Vector2(x, y))
	await _slepiec_two(e, Vector2(x, y))
	await _slepiec_pair(e, Vector2(x, y))
	e.global_position = Vector2(x - 196.0, y)                                # za plecami krawędź podłogi
	player.global_position.x = e.global_position.x + 3.0
	t = 0.0
	while t < 0.6:
		player.hp = 5
		player._invuln = 0.0
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	check("Ślepiec/odstęp: nie cofa się z krawędzi podłogi", e.is_on_floor() and e.global_position.y < y + 2.0 and e.global_position.x > x - 201.0, str(e.global_position - Vector2(x, y)))
	var log := ScriptErrors.new()
	OS.add_logger(log)
	var ghost := StaticBody2D.new()                                          # gracz wychodzi z sesji w trakcie zapowiedzi
	main.add_child(ghost)
	for field in ["_target", "_windup_target"]:
		e.winding = field == "_windup_target"
		if ghost == null or not is_instance_valid(ghost):
			ghost = StaticBody2D.new()
			main.add_child(ghost)
		e.set(field, ghost)
		ghost.free()
		e._beh.before_slide(1.0 / 60.0)
		e._beh.look_at_point()
		e.set(field, null)
	e.winding = false
	OS.remove_logger(log)
	check("Ślepiec/odstęp: cel znika w trakcie walki — bez błędu skryptu", log.n == 0, "błędów %d" % log.n)
	for n in [e, strip]:
		n.queue_free()
	player.hp = hp0
	player.global_position = orig
	player.set_physics_process(true)
	await get_tree().physics_frame

## Gracz ucieka przed szarżą. Do 1.7.970 Ślepiec przebiegał przez niego i bił go od przodu. Teraz cały czas jest za nim, a cios z biegu (`_press_v`) dalej sięga.
func _slepiec_runner(e: CharacterBody2D, at: Vector2) -> void:
	e.global_position = at
	e.velocity = Vector2.ZERO
	e._windup = 0.0
	e.winding = false
	e._cd = 0.0
	e._target = null
	e._beh.reset()
	player.global_position = at + Vector2(80.0, 0.0)
	e._beh.maybe_lunge(player.global_position, 80.0, 3.0)
	var ahead := false
	var hit := false
	var t := 0.0
	var fled := 0.0
	while t < 1.6 and not hit:
		player.hp = 5
		player._invuln = 0.0
		if e.winding and fled < 70.0:                                         # zrywa się, gdy Ślepiec już się zamachuje
			player.global_position.x += 95.0 / Engine.physics_ticks_per_second
			fled += 95.0 / Engine.physics_ticks_per_second
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		hit = player.hp < 5
		ahead = ahead or e.global_position.x > player.global_position.x
	check("Ślepiec/odstęp: uciekającego gracza szarża dogania od tyłu, nie przez niego, a cios z biegu sięga", hit and not ahead,
		"trafiony %s po %.2f s, przebiegł przez niego %s" % [hit, t, ahead])

## Szarża wpada na gracza, którego jeszcze nie wyczuła: stoi, kuca albo biegnie naprzeciw; sześć odległości, bo wzrok sprawdzany co 0,12 s
## (17–23 px szarży) raz trafiał przed graczem, a raz już za nim. Kucającego wyczuwa z 12–20 px, więc bez `_someone_near` przebiegał przez niego.
func _slepiec_blunder(e: CharacterBody2D, at: Vector2) -> void:
	for how: String in ["stoi", "kuca", "biegnie naprzeciw"]:
		var through := 0
		var hits := 0
		for k in 6:
			e.global_position = at
			e.velocity = Vector2.ZERO
			e._windup = 0.0
			e.winding = false
			e._cd = 0.0
			e._target = null
			e._perceive_t = 0.0
			e._beh.reset()
			var far := (70.0 if how != "biegnie naprzeciw" else 120.0) + 5.0 * k
			player.global_position = at + Vector2(far, 0.0)
			player.crouching = how == "kuca"
			e._beh.maybe_lunge(at + Vector2(far + 40.0, 0.0), 80.0, 3.0)
			var t := 0.0
			var ahead := false
			var hit := false
			while t < 1.8 and not hit:
				player.hp = 5
				player._invuln = 0.0
				if how == "biegnie naprzeciw" and e._beh.lunge_t > 0.0 and not e.winding:
					player.global_position.x -= 95.0 / Engine.physics_ticks_per_second
				await get_tree().physics_frame
				t += 1.0 / Engine.physics_ticks_per_second
				hit = player.hp < 5
				ahead = ahead or e.global_position.x > player.global_position.x
			through += int(ahead)
			hits += int(hit)
		check("Ślepiec/odstęp: gracz %s na drodze szarży — staje przed nim i bije od przodu, z każdej odległości" % how, through == 0 and hits == 6,
			"przebiegł przez niego %d razy na 6, trafił %d" % [through, hits])
	player.crouching = false

## Dobiegł do gracza i stoi w zamachu PRESS_STILL s, a ten odchodzi, zanim minie PRESS: pęd szarży już przepadł i nie zrywa go z miejsca.
func _slepiec_settled(e: CharacterBody2D, at: Vector2) -> void:
	e.global_position = at
	e.velocity = Vector2.ZERO
	e._windup = 0.0
	e.winding = false
	e._cd = 0.0
	e._target = null
	e._perceive_t = 0.0
	e._beh.reset()
	player.global_position = at + Vector2(80.0, 0.0)
	e._beh.maybe_lunge(player.global_position, 80.0, 3.0)
	var t := 0.0
	var stood := NAN                # x, w którym stanął
	var still := 0.0
	var early := false              # gracz odszedł, zanim minął PRESS
	var moved := 0.0
	while t < 1.8 and (is_nan(stood) or e.winding):
		player.hp = 5
		player._invuln = 0.0
		var was: float = e.global_position.x
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if not e.winding:
			continue
		if not is_nan(stood):
			moved = maxf(moved, absf(e.global_position.x - stood))
			continue
		still = still + 1.0 / Engine.physics_ticks_per_second if absf(e.global_position.x - was) < 0.05 else 0.0
		if still > e._beh.PRESS_STILL + 0.01:
			stood = e.global_position.x
			early = e._windup_duration - e._windup < e._beh.PRESS - 0.02
			player.global_position.x += 30.0
	check("Ślepiec/zamach z szarży: gdy już stanął przed graczem, nie zrywa się drugi raz za odchodzącym", early and moved < 1.0, "gracz odszedł w oknie dobiegu %s, ruszył się o %.1f px" % [early, moved])

## Ma już na celu dalszego gracza, a bliżej, na drodze szarży, kuca drugi (wyczuwalny z 12–20 px): sześć odległości, jak w `_slepiec_blunder`.
func _slepiec_nearer(e: CharacterBody2D, at: Vector2) -> void:
	var through := 0
	for k in 6:
		e.global_position = at
		e.velocity = Vector2.ZERO
		e._windup = 0.0
		e.winding = false
		e._cd = 0.0
		e._target = null
		e._perceive_t = 0.0
		e._beh.reset()
		var other := SecondPlayer.new()                                          # stoi dalej, od początku szarży na celu
		main.add_child(other)
		other.global_position = at + Vector2(130.0 + 5.0 * k, 0.0)
		player.global_position = at + Vector2(70.0 + 5.0 * k, 0.0)
		player.crouching = true
		e._beh.maybe_lunge(at + Vector2(170.0, 0.0), 120.0, 3.0)
		var t := 0.0
		var ahead := false
		var locked := false
		while t < 1.6 and not e.winding:
			player.hp = 5
			player._invuln = 0.0
			if e._beh.lunge_t > 0.0 and e._target == null:
				e._target = other
				if not locked:
					locked = true
					e._perceive_t = 0.12 - 0.02 * k                              # chwila następnego sprawdzenia wzroku: w każdej próbie inna
			await get_tree().physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			ahead = ahead or e.global_position.x > player.global_position.x
		through += int(ahead)
		e._target = null
		e._windup_target = null
		other.free()
	player.crouching = false
	e._target = null
	e._perceive_t = 0.0
	check("Ślepiec/odstęp: ma na celu dalszego gracza, a bliżej na drodze szarży kuca drugi — staje przed nim", through == 0, "przebiegł przez niego %d razy na 6" % through)

## Odległość do ofiary dla modelu (`prey`, enemy3d.gd `claw_stop`): liczy się gracz przed nim. Drugi, bliżej za plecami, wyłączał ją i pazury
## przechodziły przez tego z przodu. Zegar postoju z poprzedniej walki (`_press_still`) też nie przechodzi do następnej.
func _slepiec_front(e: CharacterBody2D, at: Vector2) -> void:
	var facing: float = e._view_facing
	var home: Vector2 = player.global_position
	e.global_position = at
	var other := SecondPlayer.new()
	main.add_child(other)
	other.add_to_group("players")                                                # tylko na czas tych trzech odczytów, bez klatki po drodze
	var got: Array[float] = []
	for way: float in [1.0, -1.0]:
		e._view_facing = way
		player.global_position = at + Vector2(9.0 * way, 0.0)
		other.global_position = at + Vector2(-6.0 * way, 0.0)
		got.append(float(e._beh._prey_px()) * way)
	player.global_position = at + Vector2(6.0, 0.0)
	other.global_position = at + Vector2(6.0, 60.0)
	got.append(float(e._beh._prey_px()))
	other.remove_from_group("players")
	other.free()
	e._view_facing = facing
	player.global_position = home
	check("Ślepiec/pazury: mierzy do gracza przed sobą, choć drugi stoi bliżej za plecami", absf(got[0] - 9.0) < 0.1 and absf(got[1] - 9.0) < 0.1 and got[2] == INF,
		"przed nim %.1f i %.1f px (oba 9), sam za plecami: %s" % got)
	e._beh._press_still = 1.0
	e._beh.reset()
	check("Ślepiec/zamach z szarży: zegar postoju nie zostaje po poprzedniej walce", e._beh._press_still == 0.0, "%.2f s" % e._beh._press_still)

## Drugi gracz w próbach celu i zwrotu. Poza grupą `players`: reszta gry oczekuje w niej pełnego gracza.
class ClawPrey extends Node2D:
	var dead := false
	var hp := 5
	var far := false          ## gra na innym komputerze: zdrowie zmieni się dopiero u niego
	func deliver_hit(amount: int, _from: Vector2, _source := "", _force := false, _kind := "") -> void:
		if not far:
			hp -= amount
			dead = hp <= 0

class SecondPlayer extends Node2D:
	var dead := false
	var crouching := false
	var is_bot := false
	var flashlight := false
	var w_firing := false
	var hp := 5

## Dwóch graczy po obu stronach: w zamachu patrzy na tego, kogo bije, choć celem został już drugi.
func _slepiec_two(e: CharacterBody2D, at: Vector2) -> void:
	e.global_position = at
	e.velocity = Vector2.ZERO
	e._windup = 0.0
	e.winding = false
	e._cd = 0.0
	e._beh.reset()
	e._target = player
	player.global_position = at + Vector2(10.0, 0.0)
	var other := SecondPlayer.new()
	main.add_child(other)
	other.global_position = at + Vector2(-9.0, 0.0)
	var t := 0.0
	var hit := false
	var swapped := false
	while t < 1.0 and not hit:
		player.hp = 5
		player._invuln = 0.0
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		if e.winding and not swapped:
			swapped = true
			e._perceive_t = 9.0                                                  # sprawdzanie wzroku nie przywróci pierwszego
			e._target = other
		hit = player.hp < 5
	e._target = null
	e._perceive_t = 0.0
	other.queue_free()
	check("Ślepiec/zamach: drugi gracz za plecami staje się celem w trakcie zamachu — cios dalej trafia pierwszego", swapped and hit)

## Gracz przebiega przez Ślepca w zamachu. Na początku zamachu Ślepiec zdąży się obrócić i trafia przodem; w ostatniej chwili (`AIM_LOCK`) zwrot już stoi
## i cios za plecy nie trafia. Bez `front_only` serwer zadawał obrażenia, gdy model stał jeszcze tyłem.
func _slepiec_cross(e: CharacterBody2D, at: Vector2) -> void:
	for late: bool in [false, true]:
		e.global_position = at
		e.velocity = Vector2.ZERO
		e._windup = 0.0
		e.winding = false
		e._cd = 0.0
		e._beh.reset()
		e._target = player
		player.global_position = at + Vector2(10.0, 0.0)
		var t := 0.0
		var crossed := false
		var hit := false
		var way := 0.0
		while t < 1.5 and not hit and not (crossed and not e.winding):
			player.hp = 5
			player._invuln = 0.0
			await get_tree().physics_frame
			t += 1.0 / Engine.physics_ticks_per_second
			if e.winding and not crossed and (not late or e._windup <= e._beh.AIM_LOCK - 0.04):
				crossed = true
				player.global_position.x = e.global_position.x - 9.0
			hit = player.hp < 5
			if e.winding or hit:
				way = e._facing
		if late:
			check("Ślepiec/zamach: gracz przebiegł za plecy tuż przed ciosem — bez trafienia i bez obrotu", crossed and not hit and way > 0.0, "przebiegł %s, trafiony %s, zwrot %+.0f" % [crossed, hit, way])
		else:
			check("Ślepiec/zamach: gracz przebiegł na początku zamachu — obraca się i trafia przodem", crossed and hit and way < 0.0, "przebiegł %s, trafiony %s, zwrot %+.0f" % [crossed, hit, way])

## Dwóch Ślepców przy jednym graczu (A6): stoją obok siebie, nie jeden w drugim, i obaj dalej sięgają.
func _slepiec_pair(e: CharacterBody2D, at: Vector2) -> void:
	var o := _spawn("slepiec", at + Vector2(-30.0, 0.0))
	await get_tree().physics_frame
	player.global_position = at + Vector2(40.0, 0.0)
	e.global_position = at + Vector2(-20.0, 0.0)
	var hits := {e: 0, o: 0}
	for k: CharacterBody2D in [e, o]:
		k.velocity = Vector2.ZERO
		k._windup = 0.0
		k.winding = false
		k._cd = 0.0
		k._beh.reset()
		k.active = true
		k._target = player
	var apart := INF
	var t := 0.0
	var was := {e: 0.0, o: 0.0}
	while t < 5.0:
		player.hp = 5
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		for k: CharacterBody2D in [e, o]:
			player._invuln = 0.0
			if float(was[k]) > 0.0 and k._windup <= 0.0 and not k.winding and k.hit_lands(player):
				hits[k] += 1
			was[k] = k._windup
		if t > 2.0:
			apart = minf(apart, absf(e.global_position.x - o.global_position.x))
	check("Ślepiec/para: przy graczu stoją ≥ 2,5 px od siebie i obaj trafiają", apart >= 2.5 and int(hits[e]) >= 2 and int(hits[o]) >= 2, "odstęp %.1f px, trafienia %d i %d" % [apart, hits[e], hits[o]])
	o.queue_free()

## Trafiony bez hałasu (raport Slepiec-AAA L4, 1.7.990, enemy_blind.gd `took_hit`): czuwający bez śladu rusza w stronę strzału; ze śladem idzie dalej swoją drogą;
## `silent` (obrażenia bez kierunku ataku) nic nie zmienia.
func _test_slepiec_hurt() -> void:
	var y := -10500.0
	var x := FAR_X + 40000.0
	var strip := _floor(x - 300.0, x + 300.0, y)
	var e := _spawn("slepiec", Vector2(x, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var hit := {"amount": 1.0, "dir": Vector2.RIGHT, "pos": Vector2(x, y - 14.0), "shooter": 0, "type": "bullet"}      # kula leci w prawo, strzelec z lewej
	e.active = true
	e._has_lead = false
	e._target = null
	e._beh.took_hit(hit.merged({"silent": true}), 1.0)
	check("Ślepiec/trafiony: obrażenia `silent` nie dają śladu", not e._has_lead)
	e.take_hit(hit)
	check("Ślepiec/trafiony: bez śladu szuka tam, skąd przyszła kula (nie szarżuje)", e._has_lead and e._last_known.x < x - 30.0 and e._last_known.x > x - 170.0 and e._beh.lunge_wind == 0.0,
		"ślad %.0f px" % (e._last_known.x - x))
	e._lead_at(Vector2(x + 120.0, y))
	e.take_hit(hit)
	check("Ślepiec/trafiony: ze śladem trzyma się swojego", e._last_known.x == x + 120.0)
	for n in [e, strip]:
		n.queue_free()
	await get_tree().physics_frame

## Nasłuch Ślepca (raport Slepiec-AAA etap 2, 1.7.1005): `mind` w widoku mówi, co ma w głowie. Po cichym dźwięku staje na chwilę i dopiero rusza, w przeszukiwaniu idzie
## i staje na przemian, ale obchodzi tyle samo co przy ciągłym chodzeniu (60% prędkości), więc trudność się nie zmienia. U klienta to samo z `net_bits`.
func _test_slepiec_mind() -> void:
	const Mind := preload("res://scripts/blind_motion.gd").Mind
	var y := -10500.0
	var x := FAR_X + 41000.0
	var strip := _floor(x - 400.0, x + 400.0, y)
	var e := _spawn("slepiec", Vector2(x, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var mind := func() -> int: return int(e.view_info().get("mind", -1))
	e.active = true
	e._has_lead = false
	check("Ślepiec/nasłuch: bez śladu nic nie ma w głowie", mind.call() == Mind.REST)
	var n: int = int(e.view_info()["hear"])
	var src := Vector2(x - 150.0, y)
	e._lead_at(src)
	e._beh.on_heard_noise(src, 150.0, 0.6)
	var info: Dictionary = e.view_info()
	check("Ślepiec/nasłuch: cichy dźwięk z lewej → licznik +1, strona, bez zapowiedzi szarży", int(info["hear"]) == (n + 1) % 4 and float(info["way"]) < 0.0 and int(info["up"]) == 0 and int(info["mind"]) == Mind.GO and not bool(info["alert"]), str(info))
	var t := 0.0
	var stood := 0.0
	while t < 1.0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if stood == 0.0 and absf(e.global_position.x - x) > 1.5:
			stood = t
	check("Ślepiec/nasłuch: najpierw staje, potem rusza (0,2–0,45 s)", stood >= 0.2 and stood <= 0.45, "%.2f s" % stood)
	var x1: float = e.global_position.x
	for i in 6:                                # seria cichych dźwięków nie zatrzymuje go co klatkę
		e._beh.on_heard_noise(src, 100.0, 0.6)
		for k in 5:
			await get_tree().physics_frame
	check("Ślepiec/nasłuch: seria cichych dźwięków go nie zatrzymuje", x1 - e.global_position.x > 15.0, "%.0f px w 0,5 s" % (x1 - e.global_position.x))

	# głośny dźwięk zza pleców w marszu: hamuje, od razu odwraca się do źródła i przez resztę zapowiedzi stoi przodem do niego
	for side: float in [1.0, -1.0]:
		e._beh.reset()
		e._target = null
		e.velocity = Vector2.ZERO
		e.global_position = Vector2(x, y)
		e._facing = side
		e._lead_at(Vector2(x + side * 300.0, y))
		for i in 40:
			await get_tree().physics_frame
		var moving: float = absf(e.velocity.x)
		var loud: Vector2 = e.global_position - Vector2(side * 200.0, 0.0)
		e._lead_at(loud)
		e._beh.on_heard_noise(loud, 200.0, 3.0)
		var late := 0                             # tików zapowiedzi tyłem do źródła
		var all := 0
		while e._beh.lunge_wind > 0.0 and all < 60:
			await get_tree().physics_frame
			all += 1
			late += 1 if e._facing == side else 0
		check("Ślepiec/zapowiedź z marszu, dźwięk zza pleców (%+.0f): odwraca się w ≤ 0,08 s i tak zostaje" % side, moving > 40.0 and all >= 10 and late <= 5 and e._facing == -side,
			"%.0f px/s, tyłem %d z %d tików" % [moving, late, all])

	# w szarży i w zapowiedzi cichy dźwięk niczego nie zmienia
	for i in 6:
		await get_tree().physics_frame
	n = e._beh.hear_n
	var way: float = e._beh.hear_way
	var speed0: float = absf(e.velocity.x)
	e._beh._hark_cd = 0.0
	e._beh.on_heard_noise(e.global_position - Vector2(way * 100.0, 0.0), 100.0, 0.6)
	await get_tree().physics_frame
	check("Ślepiec/szarża: cichy dźwięk za plecami jej nie hamuje ani nie obraca mu głowy", e._beh.lunge_t > 0.0 and absf(e.velocity.x) >= speed0 - 0.5 and speed0 > 100.0
		and e._beh.hear_n == n and e._beh.hear_way == way and e._beh.hark_t == 0.0, "%.0f → %.0f px/s" % [speed0, absf(e.velocity.x)])
	e._beh.reset()
	e.velocity = Vector2.ZERO
	e._beh.maybe_lunge(e.global_position + Vector2(150.0, 0.0), 150.0, 3.0)
	way = 1.0
	e._beh.hear_way = way
	e._beh.on_heard_noise(e.global_position - Vector2(100.0, 0.0), 100.0, 0.6)
	check("Ślepiec/zapowiedź: cichy dźwięk z drugiej strony nie odwraca mu głowy od celu szarży", e._beh.lunge_wind > 0.0 and e._beh.hear_way == way)
	e._beh.reset()

	# przeszukiwanie: całe `search` s, w lewo i w prawo od śladu
	e.global_position = Vector2(x, y)
	e.velocity = Vector2.ZERO
	e._facing = 1.0
	e._sweep_dir = 1.0
	e._home = Vector2(x - 60.0, y)
	e._patrolled = true
	e._lead_at(Vector2(x + 4.0, y))
	t = 0.0
	while t < 1.0 and e.ai_name() != "search":
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	var went := 0.0
	var harks := 0.0
	var stops := 0
	var astray := 0                            # tików ruchu tyłem do kierunku marszu
	var was := -1
	var last: float = e.global_position.x
	t = 0.0
	while e._has_lead and t < 8.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		var step: float = e.global_position.x - last
		last = e.global_position.x
		went += absf(step)
		astray += 1 if absf(step) > 0.05 and signf(step) != e._facing else 0
		harks += dt if mind.call() == Mind.HARK else 0.0
		stops += 1 if mind.call() == Mind.HARK and was != Mind.HARK else 0
		was = mind.call()
	var want: float = float(e._def["speed"]) * Difficulty.m("enemy_speed") * 0.6
	check("Ślepiec/szukanie: przez całe %.0f s przechodzi tyle co bez postojów (±5%%)" % float(e._def["search"]), t > 5.8 and absf(went / t / want - 1.0) <= 0.05, "%.1f px/s, przedtem %.1f (%.2f s)" % [went / t, want, t])
	check("Ślepiec/szukanie: przed zawróceniem staje i nasłuchuje, widok o tym wie", stops >= 2 and harks >= 1.2 and harks <= 2.6, "%d postoje, razem %.2f s" % [stops, harks])
	# zgubił ślad: stoi, zanim wróci do domu za plecami
	e._home = e.global_position - Vector2(e._facing * 90.0, 0.0)      # nie obok: zasnąłby na miejscu
	t = 0.0
	last = e.global_position.x
	var stand := 0.0
	while t < 3.0:
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		var step: float = e.global_position.x - last
		last = e.global_position.x
		astray += 1 if absf(step) > 0.05 and signf(step) != e._facing else 0
		if stand == 0.0 and t > 0.3 and absf(step) > 0.2:
			stand = t
	check("Ślepiec/zgubił ślad: stoi ok. 1,3 s, dopiero potem rusza do domu", stand >= 1.2 and stand <= 1.9 and mind.call() == Mind.REST, "%.2f s" % stand)
	check("Ślepiec/marsz: ani razu nie idzie tyłem (zawraca w miejscu)", astray == 0, "%d tików" % astray)
	# szukanie kończy się w trakcie nasłuchu: stoi dalej, bez szarpnięcia i bez kroku tyłem
	e._home = Vector2(x - 200.0, y)
	e.active = true
	e._beh.reset()
	e.velocity = Vector2.ZERO
	e.global_position = Vector2(x, y)
	e._phys_x = x                              # przeniesienie to nie krok: nie obraca go
	e._facing = 1.0
	e._sweep_dir = 1.0
	e._lead_at(Vector2(x + 4.0, y))
	t = 0.0
	while t < 6.0 and not (e._beh._pausing and absf(e.velocity.x) < 0.5):
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	last = e.global_position.x
	e._search_t = 99.0
	var jerk := 0.0
	for i in 40:
		await get_tree().physics_frame
		jerk = maxf(jerk, absf(e.velocity.x))
	check("Ślepiec/zgubił ślad w trakcie nasłuchu: stoi, bez szarpnięcia", t < 6.0 and not e._has_lead and jerk < 1.0 and absf(e.global_position.x - last) < 0.1, "%.0f px/s, %.1f px" % [jerk, e.global_position.x - last])
	# kierunek zmienia się pod koniec zwrotu: czeka cały drugi zwrot
	e._beh.reset()
	e.velocity = Vector2.ZERO
	e.global_position = Vector2(x, y)
	e._phys_x = x
	e._facing = 1.0
	e._lead_at(Vector2(x - 200.0, y))
	t = 0.0
	while t < 1.0 and not (e._facing < 0.0 and e._beh._stop_t < 0.06):
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	e._lead_at(Vector2(x + 200.0, y))
	last = e.global_position.x
	stand = 0.0
	while stand < 1.0 and absf(e.global_position.x - last) < 0.1:
		await get_tree().physics_frame
		stand += get_physics_process_delta_time()
	check("Ślepiec/zwrot: nowy kierunek pod koniec zwrotu — odwraca się do końca, zanim ruszy", t < 1.0 and stand >= 0.29 and stand <= 0.4 and e._facing > 0.0, "%.2f s" % stand)
	e._beh.reset()
	e._claw_wall = strip                        # drapie barykadę
	e._beh.on_heard_noise(Vector2(x - 100.0, y), 100.0, 0.6)
	check("Ślepiec/barykada: cichy dźwięk nie przerywa drapania", e._beh.hark_t == 0.0)
	e._claw_wall = null
	e._lead_at(Vector2(x, y))
	e._beh.lost_t = 1.0
	await get_tree().physics_frame
	check("Ślepiec/zgubił ślad: nowy dźwięk przerywa postój", e._beh.lost_t == 0.0)
	e._beh.reset()

	# klient: te same bity
	var c := _spawn("slepiec", Vector2(x - 300.0, y))
	c.set_physics_process(false)
	c._beh.apply_pose_bits((Mind.COIL << 2) | (3 << 5) | (0 << 7) | (2 << 8) | 1024)
	info = c.view_info()
	check("Ślepiec/klient: zapowiedź, licznik, strona i piętro dźwięku z bitów pozy", int(info["mind"]) == Mind.COIL and bool(info["alert"]) and int(info["hear"]) == 3 and float(info["way"]) < 0.0 and int(info["up"]) == 1, str(info))
	e.active = true                            # wrócił do domu i zasnął
	e._beh.lunge_cd = 0.0
	e._lead_at(Vector2(x + 160.0, y))
	e._beh.maybe_lunge(Vector2(x + 160.0, y), 160.0, 3.0)
	check("Ślepiec/nasłuch: głośny dźwięk → zapowiedź w widoku", mind.call() == Mind.COIL and bool(e.view_info()["alert"]), "stan %d, żywy %s, obudzony %s, cel %s, wind %.2f, cd %.2f" % [mind.call(), e.alive, e.active, e._target, e._beh.lunge_wind, e._beh.lunge_cd])
	for k in [e, c, strip]:
		k.queue_free()
	await get_tree().physics_frame

## Szarża hamuje przed źródłem dźwięku zamiast stanąć w jednej klatce (raport Slepiec-AAA A3), nigdy nie sięga dalej niż bez hamowania, a przy murze
## nie hamuje. Bije na zmianę obiema rękami i zna odległość do gracza, na którym pazury mają stanąć (A4).
func _test_slepiec_brake() -> void:
	const Mind := preload("res://scripts/blind_motion.gd").Mind
	var y := -10500.0
	var x := FAR_X + 42500.0
	var strip := _floor(x - 400.0, x + 400.0, y)
	var e := _spawn("slepiec", Vector2(x, y))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var full: float = float(e._def["speed"]) * Difficulty.m("enemy_speed") * float((e._def["lunge"] as Dictionary)["mult"])
	for c: Array in [["do źródła", 80.0], ["do końca czasu", 290.0]]:
		e.active = true
		e.global_position = Vector2(x, y)
		e._target = null
		e._beh.lunge_cd = 0.0
		var src := Vector2(x + float(c[1]), y)
		e._lead_at(src)
		e._beh.maybe_lunge(src, float(c[1]), 3.0)
		var t := 0.0
		while t < 1.5 and e._beh.lunge_t <= 0.0:
			await get_tree().physics_frame
			t += get_physics_process_delta_time()
		t = 0.0
		var v := full
		var top := 0.0
		var drop := 0.0
		var skid := 0.0
		var early := false
		while t < 1.5 and e._beh.lunge_t > 0.0:
			var at: float = e.global_position.x
			await get_tree().physics_frame
			var dt := get_physics_process_delta_time()
			t += dt
			var now: float = (e.global_position.x - at) / dt
			top = maxf(top, now)
			if t > 0.1:
				drop = maxf(drop, v - now)
			v = now
			if int(e.view_info()["mind"]) == Mind.SKID:
				skid += dt
				early = early or src.x - e.global_position.x > 20.0 and e._beh.lunge_t > 0.2
		check("Ślepiec/hamowanie, %s: pełna prędkość jak dotąd, potem hamuje 0,06–0,25 s" % c[0], absf(top - full) < 3.0 and skid >= 0.06 and skid <= 0.25 and not early, "%.0f px/s (dawniej %.0f), hamuje %.2f s" % [top, full, skid])
		check("Ślepiec/hamowanie, %s: bez zatrzymania w jednej klatce" % c[0], drop <= full * 0.45, "największy spadek %.0f px/s w kroku" % drop)
		check("Ślepiec/hamowanie, %s: nie sięga dalej niż dawniej" % c[0], e.global_position.x <= minf(src.x + 4.0, x + full * float((e._def["lunge"] as Dictionary)["time"]) + 2.0), "x +%.0f px" % (e.global_position.x - x))
		# nikogo nie wyczuł: przy źródle staje i nasłuchuje, zamiast od razu iść dalej; gdy nie dobiegł, idzie do niego bez zrywu
		var harks := 0.0
		var spurt := 0.0
		var end: float = e.global_position.x
		t = 0.0
		while t < 0.8:
			var at: float = e.global_position.x
			await get_tree().physics_frame
			var dt := get_physics_process_delta_time()
			t += dt
			var now: float = absf(e.global_position.x - at) / dt
			spurt = maxf(spurt, now - absf(v))
			v = now
			harks += dt if int(e.view_info()["mind"]) == Mind.HARK and now < 1.0 else 0.0
		var there := float(c[1]) < 200.0
		check("Ślepiec/hamowanie, %s: potem %s, bez zrywu" % [c[0], "staje i nasłuchuje ≥ 0,55 s" if there else "idzie dalej do źródła"], spurt < 12.0 and (harks >= 0.55 and absf(e.global_position.x - end) < 8.0 if there else e.global_position.x - end > 30.0), "stoi %.2f s, zryw %.0f px/s, dalej o %.1f px" % [harks, spurt, absf(e.global_position.x - end)])

	# cios na zmianę: zamach i cios tą samą ręką, następny drugą
	var hands: Array[String] = []
	for i in 3:
		e.winding = true
		var wind: String = String(e.view_info()["motion_action"])
		e.visual_attack(e._beh.attack_action())
		e.winding = false
		e.view_info()                                                        # klatka przerwy między ciosami, jak w grze
		check("Ślepiec/cios %d: zamach i cios tą samą ręką" % (i + 1), wind == e.visual_attack_action, "%s, %s" % [wind, e.visual_attack_action])
		hands.append(wind)
	check("Ślepiec/cios: na zmianę prawą i lewą", hands[0] != hands[1] and hands[0] == hands[2], str(hands))
	await _slepiec_hand_net(e, Vector2(x - 300.0, y))
	await _slepiec_blood(e, Vector2(x - 300.0, y))
	await _slepiec_far_wall(e, Vector2(x - 100.0, y), full)
	await _slepiec_regain(e, Vector2(x, y), full, 120.0)
	await _slepiec_regain(e, Vector2(x, y), full, 0.0)
	for k in [e, strip]:
		k.queue_free()
	await get_tree().physics_frame

## Ręka zamachu u klienta: dołączający nie zna licznika ciosów, więc do pierwszego bierze parzystość z migawki (bit 11), a w trakcie zamachu ręka
## się nie zmienia, choć cios (licznik) dochodzi przed końcem zapowiedzi na obrazie.
func _slepiec_hand_net(e: CharacterBody2D, at: Vector2) -> void:
	var c := _spawn("slepiec", at)
	c.set_physics_process(false)
	var same := true
	var got: Array[String] = []
	for i in 4:
		e._beh.reset()
		c._beh.reset()
		c.visual_attack_seq = 0
		c._beh.apply_net_bits(e._beh.net_bits())
		e.winding = true
		c.winding = true
		got.append(String(c.view_info()["motion_action"]))
		same = same and got[-1] == String(e.view_info()["motion_action"])
		e.winding = false
		c.winding = false
		e.view_info()
		c.view_info()
		e.visual_attack(e._beh.attack_action())
	check("Ślepiec/klient: dołączający widzi zamach tą samą ręką co serwer", same and got[0] != got[1], str(got))
	c.view_info()
	c.winding = true
	var before := String(c.view_info()["motion_action"])
	c.visual_attack_seq = 1 if before == "claw" else 2
	var during := String(c.view_info()["motion_action"])
	c.winding = false
	c.view_info()
	c.winding = true
	check("Ślepiec/klient: ręka nie zmienia się w trakcie zamachu, dopiero w następnym", during == before and String(c.view_info()["motion_action"]) != before, "%s, %s" % [before, during])
	c.queue_free()
	await get_tree().physics_frame

## Krew na pazurach (raport Slepiec-AAA etap 4, 1.7.1028): rozstrzyga serwer — tylko cios, który zabrał zdrowie, i tylko na tej dłoni, która biła.
## Restart zeruje ją i zmienia licznik `life`, po którym widok zmywa rany; klient dostaje jedno i drugie w bitach stanu.
func _slepiec_blood(e: CharacterBody2D, at: Vector2) -> void:
	var home := player.global_position
	var hp0: int = player.hp
	player.set_physics_process(false)
	e.set_physics_process(false)
	e.global_position = at
	e._view_facing = 1.0
	e._facing = 1.0
	await get_tree().physics_frame
	var claws := func() -> Array: return e.view_info()["claws"]
	var hit := func(pp: Node2D, dx: float, safe := 0.0) -> Array:            # krew [prawa, lewa] po jednym ciosie prawą po restarcie
		e._beh.reset()
		e.visual_attack_seq = 0
		pp.global_position = at + Vector2(dx, 0.0)
		if pp == player:
			player.hp = 5
			player._invuln = safe
		e._windup_target = pp
		e._resolve_attack()
		return claws.call()
	var near: Array = hit.call(player, 10.0)
	var hand := 1 if String(e.visual_attack_action) == "claw_l" else 0
	var first := [1, 0] if hand == 0 else [0, 1]
	check("Ślepiec/krew: celny cios zostawia ją na dłoni, która biła", near == first and player.hp < 5, "%s, %s" % [near, e.visual_attack_action])
	var edge: Array = hit.call(player, float(e._def["reach"]) + 5.0)
	check("Ślepiec/krew: trafienie z końca zasięgu też", edge == first and player.hp < 5, "%s z %.0f px" % [edge, float(e._def["reach"]) + 5.0])
	var safe: Array = hit.call(player, 10.0, 9.0)
	check("Ślepiec/krew: gracz nietykalny po ciosie — pazury czyste", safe == [0, 0] and player.hp == 5, str(safe))
	var miss: Array = hit.call(player, float(e._def["reach"]) + 12.0)
	var behind: Array = hit.call(player, -14.0)
	check("Ślepiec/krew: pudło i gracz za plecami — pazury czyste", miss == [0, 0] and behind == [0, 0] and player.hp == 5, "%s, %s" % [miss, behind])
	var prey := ClawPrey.new()
	main.add_child(prey)
	prey.hp = 1
	var down: Array = hit.call(prey, 10.0)
	check("Ślepiec/krew: cios, który powala, też ją zostawia", down == first and prey.dead, str(down))
	prey.hp = 5
	prey.dead = false
	prey.far = true
	prey.set_multiplayer_authority(7)
	var far: Array = hit.call(prey, 10.0)
	check("Ślepiec/krew: gracz z innego komputera (zdrowie zna jego właściciel) — liczy się trafienie", far == first and prey.hp == 5, str(far))
	prey.queue_free()

	for i in 8:
		player.hp = 5
		player._invuln = 0.0
		player.global_position = at + Vector2(10.0, 0.0)
		e._windup_target = player
		e._resolve_attack()
	var c := _spawn("slepiec", at + Vector2(-60.0, 0.0))
	c.set_physics_process(false)
	c._beh.apply_net_bits(e._beh.net_bits())
	var seen: Dictionary = c.view_info()
	check("Ślepiec/krew: najwyżej 3 na dłoń, a dołączający widzi to samo", claws.call() == [3, 3] and seen["claws"] == [3, 3] and int(seen["life"]) == int(e.view_info()["life"]), "%s, klient %s" % [claws.call(), seen["claws"]])
	var life := int(seen["life"])
	e._beh.reset()
	c._beh.apply_pose_bits(e._beh.net_bits())
	seen = c.view_info()
	check("Ślepiec/krew: restart zmywa ją i zmienia `life`, także u klienta", seen["claws"] == [0, 0] and int(seen["life"]) != life and claws.call() == [0, 0], "%s, life %d → %d" % [seen["claws"], life, seen["life"]])
	c.queue_free()
	e.visual_attack_seq = 0
	e._cd = 0.0
	e.set_physics_process(true)
	player.hp = hp0
	player._invuln = 0.0
	player.global_position = home
	player.set_physics_process(true)
	await get_tree().physics_frame

## Mur tuż za końcem szarży: nie dobiegnie do niego, więc hamuje jak na pustym, zamiast biec całym pędem i stanąć w jednej klatce.
func _slepiec_far_wall(e: CharacterBody2D, at: Vector2, full: float) -> void:
	const Mind := preload("res://scripts/blind_motion.gd").Mind
	var reach := full * float((e._def["lunge"] as Dictionary)["time"])
	var wall := _block(at + Vector2(reach + 6.0 + 12.0 + 10.0, -32.0), Vector2(20.0, 64.0))      # styk ciała 12 px za najdalszym miejscem szarży
	e._beh.reset()
	e._has_lead = false
	e.velocity = Vector2.ZERO
	e.global_position = at
	await get_tree().physics_frame
	e.active = true
	e._target = null
	var src := at + Vector2(reach + 12.0, 0.0)
	e._lead_at(src)
	e._beh.maybe_lunge(src, reach + 12.0, 3.0)
	var skid := 0.0
	var drop := 0.0
	var v := 0.0
	var ran := false
	var hit := false
	var t := 0.0
	while t < 2.5 and not (ran and e._beh.lunge_t <= 0.0):
		var was: float = e.global_position.x
		await get_tree().physics_frame
		var dt := get_physics_process_delta_time()
		t += dt
		var now: float = (e.global_position.x - was) / dt
		drop = maxf(drop, v - now)
		v = now
		ran = ran or e._beh.lunge_t > 0.0
		hit = hit or e._sp == 4
		skid += dt if int(e.view_info()["mind"]) == Mind.SKID else 0.0
	check("Ślepiec/hamowanie: mur 12 px za końcem szarży — hamuje, zamiast stanąć w jednej klatce", ran and not hit and skid >= 0.06 and drop <= full * 0.45,
		"hamuje %.2f s, największy spadek %.0f px/s, uderzył %s" % [skid, drop, hit])
	wall.queue_free()
	await get_tree().physics_frame

## Wyczuł kogoś, gdy już hamował: pęd wraca przez kilka klatek. Skok z 30 na 168 px/s w jednej wyglądał jak szarpnięcie.
func _slepiec_regain(e: CharacterBody2D, at: Vector2, full: float, room: float) -> void:
	const Mind := preload("res://scripts/blind_motion.gd").Mind
	var hp0: int = player.hp
	var orig := player.global_position
	player.set_physics_process(false)
	player.velocity = Vector2.ZERO
	e._windup = 0.0
	e.winding = false
	e._cd = 0.0
	e._beh.reset()
	e._beh.lunge_cd = 0.0
	e._has_lead = false
	e.velocity = Vector2.ZERO
	e.global_position = at
	e.active = true
	e._target = null
	e._lead_at(at + Vector2(100.0, 0.0))
	e._beh.maybe_lunge(at + Vector2(100.0, 0.0), 100.0, 3.0)
	var jump := 0.0
	var drop := 0.0
	var top := 0.0
	var low := INF
	var v := 0.0
	var met := false
	var t := 0.0
	while t < 2.0 and not e.winding:
		player.hp = 5
		player._invuln = 0.0
		if not met and int(e.view_info()["mind"]) == Mind.SKID and absf(e.velocity.x) < full * 0.5:
			met = true
			player.global_position = e.global_position + Vector2(90.0, 0.0)
			e._target = player
			e._perceive_t = 10.0                                             # trzyma cel, nie sprawdza zasięgu wzroku
			e._beh.lunge_t = 0.4
			e._beh.lunge_pos.x += room                                         # 120: miejsce na cały rozpęd; 0: jak w grze, szarża kończy się na źródle po kilku klatkach
			low = absf(e.velocity.x)
			v = low
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if met:
			jump = maxf(jump, absf(e.velocity.x) - v)
			if not e.winding:
				drop = maxf(drop, v - absf(e.velocity.x))
			v = absf(e.velocity.x)
			top = maxf(top, v)
	if room > 0.0:
		check("Ślepiec/hamowanie: wyczuł gracza w trakcie — wraca do pełnego pędu przez kilka klatek", met and top > full * 0.95 and jump <= full * 0.45,
			"z %.0f do %.0f px/s, największy skok %.0f" % [low, top, jump])
	else:
		check("Ślepiec/hamowanie: wyczuł gracza tuż przed źródłem — przechodzi w pościg bez szarpnięcia", met and jump <= full * 0.45 and drop <= full * 0.2,
			"z %.0f do %.0f px/s, największy skok w górę %.0f, w dół %.0f" % [low, top, jump, drop])
	e._target = player
	e._beh.skids = true
	e._beh._pace(1.0 / 60.0)
	check("Ślepiec/hamowanie: z celem nie zostaje mu nasłuch po hamowaniu", not e._beh.skids)
	e._target = null
	player.hp = hp0
	player.global_position = orig
	player.set_physics_process(true)
	await get_tree().physics_frame

## Dom, do którego nie da się dojść (wysoki mur), nie trzyma wroga obudzonego w nieskończoność: po RETURN_STUCK_TIME s bez ruchu dom przenosi się na miejsce postoju i wróg zasypia.
## Jedzący Trzosek (TRZOSEK_REST_PLAN.md T2, enemy.gd `set_feed`): na stanowisku przy zwłokach je (`feeding`, view_info `feed` / `fed`), w symulacji
## i w widoku patrzy na ciało; obudzony zrywa się w reakcji „zauważył” i przestaje jeść (krew na pysku zostaje); po wipe'ie wraca na stanowisko
## ze zwrotem ku ciału; obudzony bez celu wraca do domu co do piksela i znów je; ciało dalej leży do przeszukania (bez kolizji, cel [E]).
func _test_trzosek_feed() -> void:
	var y := -12500.0
	var strip := _floor(FAR_X + 25000.0, FAR_X + 25400.0, y)
	var cp: Node2D = load("res://scripts/corpse.gd").new()
	cp.name = "FeedTestCorpse"
	cp.position = Vector2(FAR_X + 25200.0, y)
	level.add_child(cp)
	var spot := Vector2(FAR_X + 25200.0 - 4.8, y)
	var e := _spawn("trzosek", Vector2(FAR_X + 25240.0, y))
	e.set_feed(cp, spot, -1.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check("jedzący: na stanowisku przy ciele, je", bool(e.feeding()) and absf(e.global_position.x - spot.x) < 0.5 and bool(cp.fed),
		"Δx %.1f, je %s, ciało fed %s" % [e.global_position.x - spot.x, e.feeding(), cp.fed])
	var vi: Dictionary = e.view_info()
	check("jedzący: widok dostaje feed i fed, model patrzy na ciało", bool(vi.get("feed")) and bool(vi.get("fed")) and e._facing < 0.0 and e._view_facing < 0.0,
		"feed %s, fed %s, zwrot %+.0f / widok %+.0f" % [vi.get("feed"), vi.get("fed"), e._facing, e._view_facing])
	e._lead_at(e.global_position + Vector2(80.0, 0.0))            # hałas z drugiej strony niż ciało
	e.wake()
	await get_tree().physics_frame
	vi = e.view_info()
	check("jedzący: obudzony — alert, odwrócony ku hałasowi, przestaje jeść, krew na pysku zostaje", e.ai_name() == "alert" and e._facing > 0.0
		and not bool(vi.get("feed")) and bool(vi.get("fed")), "%s, zwrot %+.0f, feed %s, fed %s" % [e.ai_name(), e._facing, vi.get("feed"), vi.get("fed")])
	await get_tree().create_timer(1.0).timeout
	check("jedzący: po reakcji odchodzi od ciała", absf(e.global_position.x - spot.x) > 4.0 and not bool(e.feeding()), "Δx %.1f" % (e.global_position.x - spot.x))
	e._home = e.global_position                                      # dom przeniesiony (jak po utknięciu) — wipe i tak wraca do ciała
	e.reset_enemy()
	await get_tree().physics_frame
	check("jedzący: wipe — znów na stanowisku, zwrot ku ciału, je", bool(e.feeding()) and e._facing < 0.0 and absf(e.global_position.x - spot.x) < 0.5,
		"Δx %.1f, zwrot %+.0f, je %s" % [e.global_position.x - spot.x, e._facing, e.feeding()])
	# obudzony bez celu, 11 px od stanowiska: dochodzi co do piksela i zasypia — znów je
	e.global_position = spot + Vector2(11.0, 0.0)
	e._remote_pos = e.global_position
	e.active = true
	e._has_lead = false
	e._target = null
	e._patrolled = true
	var t := 0.0
	while t < 6.0 and e.active:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	await get_tree().physics_frame
	check("jedzący: wraca do domu i znów je, łbem ku ciału", not e.active and bool(e.feeding()) and e._facing < 0.0,
		"aktywny %s po %.1f s, Δx %.1f, zwrot %+.0f" % [e.active, t, e.global_position.x - spot.x, e._facing])
	check("jedzący: ciało dalej leży do przeszukania", bool(cp.present()) and not bool(cp.searched) and cp.is_in_group(load("res://scripts/interact.gd").GROUP))
	for n in [e, cp, strip]:
		n.queue_free()
	await get_tree().physics_frame

func _test_return_home_stuck() -> void:
	var y := -11500.0
	var strip := _floor(FAR_X + 24000.0, FAR_X + 24400.0, y)
	var x0 := FAR_X + 24100.0
	var wall := _block(Vector2(x0 + 22.0, y - 40.0), Vector2(6.0, 80.0))       # mur 5 kafli wysoki między wrogiem a domem
	var e := _spawn("slepiec", Vector2(x0, y))
	e._home = Vector2(x0 + 40.0, y)                                         # dom za murem, w zasięgu prostego marszu (|dx| < 48 → bez nawigacji po mapie gry)
	await get_tree().physics_frame
	await get_tree().physics_frame
	e.active = true
	e._has_lead = false
	e._target = null
	var t := 0.0
	while t < 10.0 and e.active:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	check("powrót do domu: dom za wysokim murem przenosi się na miejsce postoju, a wróg zasypia (nie stoi obudzony w nieskończoność)",
		not e.active and absf(e._home.x - x0) < 16.0, "aktywny=%s, dom Δx=%.0f po %.1f s" % [e.active, e._home.x - x0, t])
	for n in [e, wall, strip]:
		n.queue_free()
	await get_tree().physics_frame

## Restart misji z żywym wrogiem: każdy rodzaj, któremu zostają rany (SPEC `wounds` bez `heal`), ma po nim czyste ciało u hosta i u klienta; ta sama paczka
## z kulą sprzed restartu nie rani, następna kula już tak, świeżą raną. Uleczony do pełna (Kapłan) zachowuje rany, poza Rzeźnikiem.
func _test_restart_clean() -> void:
	var Model: GDScript = load("res://scripts/enemy3d.gd")
	var y := -13500.0
	var strip := _floor(FAR_X + 27500.0, FAR_X + 27900.0, y)
	var own: MultiplayerAPI = NoiseMgr._api()
	var api := SceneMultiplayer.new()
	api.multiplayer_peer = ClientPeer.new()
	var bad := []
	var kinds := []
	for k: String in EnemyDefs.DEFS:
		var cfg: Dictionary = (Model.SPEC.get(k, {}) as Dictionary).get("wounds", {})
		if cfg.is_empty() or cfg.has("heal"):
			continue
		kinds.append(k)
		var e := _spawn(k, Vector2(FAR_X + 27700.0, y))
		var c := _spawn(k, Vector2(FAR_X + 27700.0, y))              # „klient”: dostaje stan bitami z migawki
		await get_tree().physics_frame
		for n in [e, c]:
			n.set_physics_process(false)
			n.set_process(false)
		var m: Node3D = Model.new()
		var mc: Node3D = Model.new()
		for v: Node3D in [m, mc]:
			level.add_child(v)
			v.setup(k)
		var show := func() -> Array:
			var info: Dictionary = e.view_info()
			var bits: int = e._beh.net_bits()
			NoiseMgr._mp = api
			c._beh.apply_net_bits(bits)
			c._beh.apply_pose_bits(bits)
			var far_info: Dictionary = c.view_info()
			NoiseMgr._mp = own
			for key in ["hit_seq", "hit_at", "hit_from", "hit_zone", "hp_frac", "alive"]:
				far_info[key] = info[key]
			if k == "mimik":
				far_info["disguised"] = info["disguised"]            # `active` idzie w tej samej paczce `_sync` co `hit_seq`
			if k in ["podsluchacz", "kaplan"]:
				far_info["resets"] = info["resets"]                  # ich licznik idzie osobnym zdarzeniem (`_test_listener`, `test_kaplan_net.gd`)
			var out := []
			for pair in [[m, info], [mc, far_info]]:
				(pair[0] as Node3D).motion_context(pair[1])
				(pair[0] as Node3D).track_hits(pair[1])
				var pins: RefCounted = pair[0].get("_pins")
				out.append((pair[0].get("_wounds") as Array).size() + (int(pins.count()) if pins != null else 0))
				var grow: Variant = (pair[0].get("_mats")[0] as ShaderMaterial).get_shader_parameter("wound_grow")
				out.append(snappedf(float(grow), 0.01) if pins == null and grow != null else 1.0)
			return out
		var shoot := func(share: float) -> void:
			if k == "lupacz":
				e._beh.plates = PackedFloat32Array([0.0, 0.0, 0.0])      # w całą płytę kula nie rani, więc strzał idzie w odsłonięte ciało
			e._hit_frame = -1
			e.hp = e._max_hp
			e.take_hit({"amount": e._max_hp * share, "dir": Vector2(-1.0, 0.0), "pos": e.global_position + Vector2(4.0, -float(e._hurt_h()) * 0.6), "shooter": 1, "type": "bullet"})
		show.call()
		shoot.call(0.7)
		var hurt: Array = show.call()
		e.hp = e._max_hp
		var healed: Array = show.call()
		shoot.call(0.7)
		e.reset_enemy()                                              # kula i restart między dwiema paczkami
		m.set("_fresh", 0.0)
		var clean: Array = show.call()
		for v: Node3D in [m, mc]:
			v.set("_fresh", 0.0)                                         # Podsłuchacz: chwila po restarcie bez ran
		shoot.call(0.1)
		var again: Array = show.call()
		if int(hurt[0]) < 1 or int(hurt[2]) < 1 or int(clean[0]) != 0 or int(clean[2]) != 0 or float(clean[1]) != 1.0 or float(clean[3]) != 1.0 \
				or int(again[0]) != 1 or int(again[2]) != 1 or (k != "rzeznik" and (int(healed[0]) < 1 or int(healed[2]) < 1)):
			bad.append("%s: rany %s, uleczony %s, restart %s, nowa kula %s" % [k, hurt, healed, clean, again])
		for n in [e, c, m, mc]:
			n.queue_free()
		await get_tree().physics_frame
	strip.queue_free()
	check("restart misji z żywym wrogiem: %s — czyste ciało u hosta i klienta, kula sprzed restartu nie rani, następna tak" % ", ".join(kinds), bad.is_empty() and kinds.size() >= 6, "; ".join(bad))
	var w := _spawn("wolek", Vector2(FAR_X + 27700.0, y - 400.0))
	w._sp = 3
	w._beh.sp_boulder = true
	w._beh._shoving = true
	var mixed: int = w._beh.net_bits()
	w._beh.apply_net_bits(mixed)
	var kept: bool = mixed & 3 == 3 and w._beh.sp_boulder and w._beh._shoving
	check("Wołek/restart: licznik zmywania ran idzie w migawce i nie rusza reszty bitów", kept and _wash_net(w), "bity %d" % mixed)
	w.queue_free()

## Restart misji u serwera podnosi `washes` (widok zmywa rany), a klient czyta tę samą wartość z migawki; cztery restarty z rzędu, każdy inny niż poprzedni.
func _wash_net(e: Node2D) -> bool:
	var ok := true
	for i in 4:
		var was := int(e.view_info()["washes"])
		e.reset_enemy()
		var pack: bool = "boards" in e._beh                  # sąsiednie bity Trzoska: deski, które rozdrapuje
		if pack:
			e._beh.boards = 2
		var now := int(e.view_info()["washes"])
		var bits: int = e._beh.net_bits()
		e._beh.washes = was
		if pack:
			e._beh.boards = 0
		e._beh.apply_net_bits(bits)
		e._beh.apply_pose_bits(bits)
		ok = ok and (not pack or int(e._beh.boards) == 2)
		ok = ok and now != was and int(e.view_info()["washes"]) == now and e._beh.net_bits() == bits
	return ok
