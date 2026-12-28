extends Node
## Test headless hali Żyły (`VEIN_PLAN.md` E1–E2):
##
##   godot --headless --path prototype -- --host --veintest --autoquit=90
##
## E1: dane hali i pusta hala (bez zwykłych wrogów), uśpiona Żyła bez strefy trafień (nie zasłania gniazda), stan CZEKA po ostatnim
## gnieździe, start walki z wejściem człowieka, brama z korzeni (kolizja, wciąganie bota, odrodzenie za bramą), kamera areny
## (kadr hali, zoom), Stalker trzymany z dala do fazy 3, restart od punktu kontrolnego bez wskrzeszania zabitych przed walką,
## krzyk fazy 3 otwiera bramę, śmierć → ekstrakcja.
## E2: cykl wynurzenie → ryk → seria → zanurzenie → przejście pod podłogą → zapowiedź → wynurzenie w innej gardzieli; pod podłogą
## nietrafialna i bez celu dla botów; cios wynurzenia w stojącego na gardzieli; wybór gardzieli przeciw kampieniu i za obrażenia; „ból”.
## Etap 3 AAA: zegary widoku, zdarzenia szybsze od `_sync` i `_sync` spóźniony za nimi (klient), efekty walki (`vein_fx.gd`): znacznik macki
## równy strefie serwera, płyty dopiero w znanym miejscu wynurzenia, restart bez resztek; śmierć pod podłogą.
## Mapa 1.3. Wynik: linie [VEIN-TEST] i kod wyjścia (0 = OK) — nadaje się do CI.

const Mission := preload("res://scripts/mission.gd")
const Combat := preload("res://scripts/combat.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Hurtbox := preload("res://scripts/hurtbox.gd")
const Lights := preload("res://scripts/lights.gd")
const Vfx := preload("res://scripts/vfx.gd")
const VeinFx := preload("res://scripts/vein_fx.gd")

class _ErrLog extends Logger:
	var n := 0
	var msgs: Array[String] = []
	func _log_error(_fn: String, file: String, line: int, code: String, rationale: String, _editor: bool, error_type: int, _bt: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT or error_type == ERROR_TYPE_ERROR:
			n += 1
			if msgs.size() < 8:
				msgs.append("%s:%d %s %s" % [file.get_file(), line, code, rationale])

var main: Node2D
var level: Node2D
var player: CharacterBody2D
var boss: Node2D
var stalker: Node2D
var failed := 0
var total := 0
var _err_log: _ErrLog

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[VEIN-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func info(label: String) -> void:
	print("[VEIN-TEST] INFO  %s" % label)

func _finish() -> void:
	if _err_log != null:
		check("0 błędów skryptu podczas testu (%d: %s)" % [_err_log.n, str(_err_log.msgs)], _err_log.n == 0)
		OS.remove_logger(_err_log)
		_err_log = null
	print("[VEIN-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func _ticks(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame

## Czeka `s` sekund zegara fizyki — tego, którym żyje boss. Zwykły zegar liczy klatki obrazu: pod obciążeniem (CI) fizyka robi najwyżej
## 8 kroków na klatkę i zostaje w tyle, więc test czytał stan sprzed końca ruchu (losowe FAIL).
func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, true).timeout

func _place(p: Node2D, pos: Vector2) -> void:
	p.global_position = pos
	p.velocity = Vector2.ZERO

func _bot() -> Node2D:
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			return p
	return null

func run(m: Node2D) -> void:
	main = m
	level = m.level
	_err_log = _ErrLog.new()
	OS.add_logger(_err_log)
	await _wait(1.0)
	player = m.get_node("Players").get_node_or_null("1")
	boss = get_tree().get_first_node_in_group("boss")
	stalker = level.get_node_or_null("Stalker")
	check("mapa 1.3: gracz, Żyła, Stalker i dane hali (VEIN_ARENA)", player != null and boss != null and stalker != null
		and level.map_id == "z1_m3" and not (level.vein_arena as Dictionary).is_empty())
	if player == null or boss == null or stalker == null:
		_finish()
		return
	Director.set_process(false)
	await _hall_layout()
	await _nests()
	await _wait_and_start()
	await _camera()
	await _stalker_hold()
	await _turn()
	await _movement()
	await _hump()
	await _anchor_choice()
	await _pain()
	await _etap1_fixes()
	await _clocks()
	await _net_order()
	await _effects()
	await _sounds()
	await _checkpoint_restart()
	await _phase3_release()
	await _death()
	_finish()

# ---------------------------------------------------------------- E1: hala

func _hall_layout() -> void:
	var ar: Rect2 = level.arena_rect
	check("hala 400 × 224 px (jest %s), kadr kamery w granicach mapy" % str(ar.size),
		ar.size == Vector2(400, 224) and level.bounds.encloses(level.arena_view))
	check("Żyła na środku hali (x %.0f, środek %.0f)" % [boss.global_position.x, ar.get_center().x],
		level.in_vein_arena(boss.global_position) and absf(boss.global_position.x - ar.get_center().x) < 24.0)
	var nests := get_tree().get_nodes_in_group("nests")
	var hall_nest: Node2D = null
	for n in nests:
		if level.in_vein_arena((n as Node2D).global_position):
			hall_nest = n
	# pomosty r24 obok gardzieli: z nich poza Żyły wie, po której stronie nie rozkładać ogona i rąk (`vein_motion.gd`)
	var home: Vector2 = boss.global_position
	var decks: Array[float] = []
	for at: Vector2 in boss._anchors:
		boss.global_position = at
		decks.append(float(boss.view_info()["deck"]))
	boss.global_position = home
	check("pomost obok gardzieli: zachodnia %.0f, środkowa %.0f, wschodnia %.0f" % decks, decks == [-1.0, 0.0, 1.0])
	check("ostatnie gniazdo stoi w hali obok Żyły", hall_nest != null and absf(hall_nest.global_position.x - boss.global_position.x) < 32.0)
	var foes := []
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.is_in_group("nests") or e.is_in_group("boss") or e == stalker:
			continue
		if level.in_vein_arena((e as Node2D).global_position):
			foes.append(String(e.name))
	check("w hali bez zwykłych wrogów (%s)" % str(foes), foes.is_empty())
	check("uśpiona Żyła bez strefy trafień — nie zasłania gniazda", not bool(boss._hurt_on)
		and (boss.get_node("CollisionShape2D") as CollisionShape2D).disabled)
	var g: Rect2 = level.vein_gate_rect()
	check("brama otwarta na starcie: otwór w ścianie hali przy podłodze", not bool(level.vein_gate_closed) and not _gate_blocks()
		and g.end.y == ar.end.y and g.end.x == ar.position.x)

## Czy w środku otworu bramy stoi bryła terenu (kolizja bramy).
func _gate_blocks() -> bool:
	var q := PhysicsPointQueryParameters2D.new()
	q.position = level.vein_gate_rect().get_center()
	q.collision_mask = 1
	for h in level.get_world_2d().direct_space_state.intersect_point(q):
		if h.get("collider") == level._vein_gate:
			return true
	return false

# ---------------------------------------------------------------- Etap 7 AAA: gniazda

## Ucisza rodzinę i zdejmuje odstęp odtwarzacza (czas rzeczywisty), żeby następny głos świadczył o decyzji `nest.gd`.
func _hush(fam: String) -> void:
	for p: AudioStreamPlayer2D in Audio._pos_pool:
		if p.get_meta("fam", "") == fam:
			p.stop()
	Audio._last_ms.erase(fam)

func _nests() -> void:
	var view: GDScript = load("res://scripts/view3d.gd")
	var model: GDScript = load("res://scripts/enemy3d.gd")
	var bosses := get_tree().get_nodes_in_group("boss")
	var nest: Node2D = null
	var others := true
	for n: Node2D in get_tree().get_nodes_in_group("nests"):
		if level.in_vein_arena(n.global_position):
			nest = n
		else:
			others = others and is_equal_approx(float(view.nest_z(n, bosses)), float(view.ENEMY_Z))
	if nest == null:
		check("gniazda: jedno w hali", false)
		return
	check("gniazdo w hali stoi przed Żyłą (z %.2f m), pozostałe na pasie wrogów" % float(view.nest_z(nest, bosses)),
		float(view.nest_z(nest, bosses)) > float(view.ENEMY_Z) + 0.8 and others)
	var clock := float(nest._pulse_t)
	nest._process(0.5)
	check("gniazdo: puls z zegara gry (%.2f s) i ta sama faza w widoku, bez symulacji to samo tempo" % (float(nest._pulse_t) - clock), is_equal_approx(float(nest._pulse_t) - clock, 0.5)
		and is_equal_approx(float(nest.view_info()["beat"]), float(nest._beat_phase())) and is_equal_approx(float(nest.PULSE_RATE), float(model.NEST_RATE)))
	nest._ignite_fx(0.3)
	var lit: Array = [nest._glow, nest.get_node_or_null("_BurnLight")]
	check("gniazdo: poświata i blask ognia bez cienia własnej bryły i w pasie gniazda",
		lit.all(func(l) -> bool: return l != null and bool(l.no_shadow) and int(l.get_meta("nest", 0)) == nest.get_instance_id()))
	nest._fire_left = 0.0

	# ogień: samo płonięcie u klienta nie szarpie modelem, reset (u serwera i u klienta, także bez różnicy HP) gasi go od razu, a dołączający go widzi
	nest._synced = true
	nest._ignite_fx(3.0)
	nest._charred = 0.4
	nest._flash = 0.0
	nest._sync(nest.hp - 4.0, true, nest._hits, nest._pulse_t, 2.5, 0.4)
	var fire := [is_zero_approx(nest._flash), nest._fire_left > 0.0, is_equal_approx(nest._charred, 0.4)]
	nest._sync(nest.hp, true, nest._hits, nest._pulse_t, 0.0, 0.0)
	fire.append_array([nest._fire_left == 0.0 and nest._charred == 0.0, nest.get_node_or_null("_BurnLight") == null and nest.get_node_or_null("_BurnFlick") == null])
	nest._ignite_fx(3.0)
	nest.reset_enemy()
	fire.append_array([nest._fire_left == 0.0, nest.get_node_or_null("_BurnLight") == null and nest.get_node_or_null("_BurnTimer") == null])
	nest._synced = false
	nest._sync(30.0, true, 0, nest._pulse_t, 2.0, 0.7)
	fire.append_array([nest._fire_left == 2.0 and nest.get_node_or_null("_BurnLight") != null, is_equal_approx(nest._charred, 0.7)])
	nest._ignite_fx(3.0)
	nest._set_alive(false)
	fire.append_array([nest.get_node_or_null("_BurnLight") == null and nest._fire_left == 0.0, not bool(nest._glow.enabled)])
	nest.reset_enemy()
	fire.append(bool(nest._glow.enabled))
	check("gniazdo: ogień bez szarpania, gaśnie z resetem i pęknięciem, dołączający go widzi %s" % str(fire), not fire.has(false))

	# klient odstaje od zegara serwera o sekundę: dogania płynnie, fala ani na moment się nie cofa
	nest.set_process(false)
	var ahead: float = nest._pulse_t + 1.0
	nest._sync(nest.hp, true, nest._hits, ahead, 0.0, 0.0)
	var steps: Array[float] = []
	for k in 300:
		var before: float = nest._pulse_t
		nest._process(1.0 / 60.0)
		steps.append(float(nest._pulse_t) - before)
	nest.set_process(true)
	check("gniazdo: klient dogania zegar serwera bez skoku (brak %.3f s, krok %.4f–%.4f s)" % [ahead + 5.0 - float(nest._pulse_t), steps.min(), steps.max()],
		absf(ahead + 5.0 - float(nest._pulse_t)) < 0.01 and steps.min() > 0.0 and steps.max() < 0.03)

	var was := player.global_position
	var listener: Vector2 = Audio._listener_pos
	var caps: Array[String] = []
	var on_cap := func(text: String, _pos: Vector2, _prio: int) -> void: caps.append(text)
	Audio.caption.connect(on_cap)
	var cap := func(fam: String) -> int: return caps.count(String(Audio.Manifest.CAPTIONS[fam][0]))
	nest.set_process(false)
	# dwa uderzenia obok gracza, jedno poza zasięgiem i powrót: gra z bliska, a napis tylko przy wejściu w zasięg
	var heard: Array[bool] = []
	var shown: Array[int] = []
	for away: float in [100.0, 100.0, nest.PULSE_R + 60.0, 100.0]:
		player.global_position = nest.global_position + Vector2(-away, 0.0)
		Audio._listener_pos = player.global_position
		Audio._last_caption.clear()
		_hush("nest_pulse")
		nest._pulse_ph = 1.0                                    # faza zawsze poniżej 1: następna klatka to nowe uderzenie
		nest._process(0.016)
		heard.append(_voice("nest_pulse") != null)
		shown.append(int(cap.call("nest_pulse")))
	check("gniazdo: puls słychać z bliska %s, napis tylko przy wejściu w zasięg %s" % [str(heard), str(shown)],
		heard == [true, true, false, true] and shown == [1, 1, 1, 2])
	_hush("nest_pulse")
	nest._pulse_ph = 0.0
	nest._process(0.016)
	check("gniazdo: jedno uderzenie na okres poświaty", _voice("nest_pulse") == null)

	# trafienie: słaba śrucina trzaska skorupą, strumień ognia nie; klient wie to z licznika trafień, bo duży ubytek HP bywa z samego płonięcia
	var hits: Array[bool] = []
	nest._synced = true
	for step: Array in [["bullet", 2.5], ["fire", 6.0], ["cli", 2.5, 1], ["cli", 6.0, 0]]:
		_hush("nest_hit")
		if step[0] == "cli":
			nest._sync(nest.hp - float(step[1]), true, nest._hits + int(step[2]), nest._pulse_t, 0.0, 0.0)
		else:
			nest.take_hit({"amount": step[1], "pos": nest.global_position, "type": step[0]})
		hits.append(_voice("nest_hit") != null)
	check("gniazdo: trafienie słychać u serwera i klienta, ognia nie %s" % str(hits), hits == [true, false, true, false])
	nest.reset_enemy()

	# dołączenie w trakcie misji: pierwszy stan (ranne, zniszczone) bez spóźnionego trafienia i pęknięcia, a widok nie odgrywa śmierci
	var late := []
	for state: Array in [[30.0, true], [0.0, false]]:
		for fam in ["nest_hit", "nest_swell"]:
			_hush(fam)
		nest._synced = false
		nest._sync(state[0], state[1], 7, 1.0, 0.0, 0.0)
		late.append_array([_voice("nest_hit") == null and _voice("nest_swell") == null, bool(nest.view_info()["gone"]), is_equal_approx(float(nest._pulse_t), 1.0)])
	check("gniazdo: dołączający widzi stan bez spóźnionych efektów %s" % str(late), late == [true, false, true, true, true, true])
	nest.reset_enemy()

	# pęknięcie (sam obraz i dźwięk, bez zniszczenia): napięcie od razu, wybuch po BURST_AT, dawne pożyczone dźwięki nie grają
	for fam in ["nest_swell", "nest_burst", "flare_ignite"]:
		_hush(fam)
	var was_view: Node = Vfx.view3d
	var spy := NestView.new()
	main.add_child(spy)
	Vfx.view3d = spy
	nest._set_alive(false)
	nest._destroy_fx()
	var asked := [spy.scans]
	var got := [_voice("nest_swell") != null, _voice("nest_burst") != null]
	await get_tree().create_timer(nest.BURST_AT + 0.08).timeout
	got.append_array([_voice("nest_burst") != null, _voice("flare_ignite") != null, cap.call("nest_swell"), cap.call("nest_burst")])
	asked.append(spy.scans)
	# reset misji w czasie nabrzmiewania: całe gniazdo nie może wybuchnąć
	nest._set_alive(true)
	nest._set_alive(false)
	_hush("nest_burst")
	nest._destroy_fx()
	var swell_light: Node = nest._fx_light
	nest._set_alive(true)
	var light_off := not is_instance_valid(swell_light) or swell_light.is_queued_for_deletion()      # od razu: po BURST_AT gaśnie samo
	await get_tree().create_timer(nest.BURST_AT + 0.08).timeout
	check("gniazdo: reset w czasie nabrzmiewania odwołuje pęknięcie i światło", _voice("nest_burst") == null and light_off)
	Vfx.view3d = was_view
	spy.queue_free()
	check("gniazdo: światło nabrzmiewania i błysk kwasu nie czekają na przegląd świateł co 0,5 s %s" % str(asked), asked == [1, 2])
	check("gniazdo: nabrzmiewanie ostrzega %.2f s przed pęknięciem, oba z napisem %s" % [nest.BURST_AT, str(got)], got == [true, false, true, false, 1, 1])
	Audio.caption.disconnect(on_cap)
	Audio._listener_pos = listener
	nest.set_process(true)
	_place(player, was)
	await _ticks(2)
	check("gniazdo po próbach całe", bool(nest.alive) and is_equal_approx(float(nest.hp), nest.MAX_HP))

# ---------------------------------------------------------------- E1: CZEKA i start

var _killed_before := ""
var _killed_during := ""

func _wait_and_start() -> void:
	var mission: Node = main.mission
	# wróg zabity przed walką — restart od punktu kontrolnego nie może go wskrzesić (do 1.7.551 wstawał Wołek 144 px od Żyły)
	var victims := []
	for e in get_tree().get_nodes_in_group("enemies"):
		if not e.is_in_group("nests") and not e.is_in_group("boss") and e != stalker and e.get("alive") == true and e.has_method("take_bullet"):
			victims.append(e)
	if victims.size() >= 2:
		_killed_before = String(victims[0].name)
		_killed_during = String(victims[1].name)
		victims[0].take_bullet(victims[0].global_position + Vector2(-10, 0), 9999.0)
	await _ticks(3)
	_place(player, level.vein_checkpoint(0))
	await _ticks(2)
	for n in get_tree().get_nodes_in_group("nests"):
		n.take_bullet(n.global_position + Vector2(-10, 0), 999.0)
	await _ticks(5)
	check("gniazda zniszczone, gracz w przedsionku: faza BOSS, Żyła CZEKA (śpi)", mission.phase == Mission.Phase.BOSS
		and int(boss.state) == 0 and bool(boss.waiting) and int(boss.nests_left) == 0)
	check("brama otwarta, Stalker nie trzymany, kamera zwykła", not bool(level.vein_gate_closed) and not NoiseMgr.stalker_hold
		and not player.arena_cam_on())
	await _wait(2.0)
	check("bez wejścia Żyła dalej czeka", int(boss.state) == 0)
	var bot := _bot()
	if bot != null:
		_place(bot, level.vein_checkpoint(1))
	_place(player, level.vein_entry(0) + Vector2(48, 0))
	await _ticks(4)
	check("wejście człowieka budzi Żyłę i trzyma Stalkera (stalker_hold)", int(boss.state) == 1 and NoiseMgr.stalker_hold and bool(boss._hurt_on))
	check("jedyny człowiek w hali → brama zamknięta od razu, kolizja w otworze", bool(level.vein_gate_closed))
	await _ticks(2)
	check("brama blokuje otwór (bryła terenu)", _gate_blocks())
	if bot != null:
		check("bot z przedsionka wciągnięty do hali", level.in_vein_arena(bot.global_position))
	else:
		info("bez bota (ustawienia): wciąganie sprawdza tylko gracz")
	check("wykrwawiony wstanie za bramą (%.0f px od wejścia)" % player._spawn_point.distance_to(level.vein_entry(0)),
		player._spawn_point.distance_to(level.vein_entry(0)) < 2.0)
	_place(player, level.vein_checkpoint(0))      # maruder / dołączający za zamkniętą bramą
	await _wait(main.mission.ARENA_PULL_EVERY + 0.3)
	check("żywy za zamkniętą bramą wciągnięty do hali w %.1f s" % main.mission.ARENA_PULL_EVERY, level.in_vein_arena(player.global_position))
	_place(player, level.vein_entry(0) + Vector2(48, 0))

# ---------------------------------------------------------------- E1: kamera areny

func _camera() -> void:
	await get_tree().create_timer(player.ARENA_CAM_T + 0.2).timeout
	var cam: Camera2D = player._camera
	var view: Rect2 = level.arena_view
	var vp: Vector2 = player.get_viewport_rect().size
	var want := minf(Settings.cam_zoom(), minf(vp.x / view.size.x, vp.y / view.size.y))
	var ctr := cam.get_screen_center_position()
	check("kamera areny: kadr hali (środek %s, zoom %.2f, oczekiwany %.2f)" % [str(ctr.round()), cam.zoom.x, want],
		player.arena_cam_on() and is_equal_approx(cam.zoom.x, want) and ctr.distance_to(view.get_center()) < 4.0)
	var half: Vector2 = vp * 0.5 / cam.zoom
	var ar: Rect2 = level.arena_rect
	var play := Rect2(ar.position.x, 288.0 - 48.0, ar.size.x, ar.end.y + 24.0 - 240.0)   # od głów na najwyższej kładce (rząd 18) po pas pod podłogą
	check("cała przestrzeń walki w kadrze (%.0f × %.0f px)" % [half.x * 2.0, half.y * 2.0],
		Rect2(ctr - half, half * 2.0).grow(1.0).encloses(play))
	_place(player, level.vein_entry(0) + Vector2(140, -96))     # gracz w innym miejscu hali — kadr stoi
	await _ticks(3)
	for _i in 2:                                  # kamera liczy się w `_process`; sama fizyka pod obciążeniem go wyprzedza
		await get_tree().process_frame
	check("kadr stały, gdy gracz chodzi po hali", cam.get_screen_center_position().distance_to(view.get_center()) < 4.0)
	_place(player, level.vein_entry(0) + Vector2(48, 0))

# ---------------------------------------------------------------- E1: Stalker

func _stalker_hold() -> void:
	var lvl0 := NoiseMgr.level
	NoiseMgr.level = 95.0
	await _wait(0.4)
	check("hałas 95 w walce przed fazą 3 nie budzi Stalkera ani alarmu", not bool(stalker.awake) and not NoiseMgr.hunting() and not Msg.has("hud.noise.awake"))
	stalker.awake = true                          # obudzony wcześniej (np. przed wejściem do hali)
	stalker.global_position = level.vein_entry(0) + Vector2(-200, 0)
	await _ticks(3)
	check("obudzony wcześniej od razu przestaje polować", not NoiseMgr.hunting())
	var t := 0.0
	while bool(stalker.awake) and t < stalker.LEAVE_HOLD + 1.0:            # w kadrze hali odchodzi, zamiast zniknąć (STALKER_PLAN.md ST2.4)
		await get_tree().physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
	check("obudzony wcześniej wraca do legowiska (%.0f px od niego) po %.1f s" % [stalker.global_position.distance_to(stalker._home), t],
		not bool(stalker.awake) and stalker.global_position.distance_to(stalker._home) < 2.0 and t <= stalker.LEAVE_HOLD + 0.2)
	NoiseMgr.level = lvl0

# ---------------------------------------------------------------- E2: ruch

## Wycisza ataki (cooldowny), żeby test liczył tylko ruch.
func _calm() -> void:
	boss._set_atk(boss.Atk.NONE)
	boss._wave_r = -1.0
	boss.stunned = false
	boss._lash_cd = 99.0
	boss._spit_cd = 99.0
	boss._sweep_cd = 99.0
	boss._atk_gap = 99.0
	boss._brood_t = 99.0
	boss._spits.clear()
	for p in get_tree().get_nodes_in_group("players"):
		p.flashlight = false                      # snop latarki oświetliłby garb w przejściu (E2b) albo oślepił paszczę
	for e in get_tree().get_nodes_in_group("enemies"):
		if String(e.name).begins_with("Brood"):
			e.queue_free()                            # potomstwo gryzie gracza stojącego na gardzieli

func _dealt(open: bool) -> float:
	var hp0: float = boss.hp
	boss.maw_open = open
	var info := Combat.make_info(Weapons.M83, 10.0, boss.global_position + Vector2(-60, -24), Vector2.RIGHT, 1, "bullet")
	var r: Dictionary = boss.take_hit(info)
	var d := float(r.get("dealt", 0.0))
	boss.hp = hp0
	return d

func _movement() -> void:
	_place(player, level.vein_entry(0) + Vector2(4, 0))
	await _ticks(2)
	check("Żyła wynurzona po ryku, zagrożenie dla botów (ruch %d)" % int(boss.move), int(boss.move) == int(boss.Move.UP) and boss.is_threat())
	_calm()
	var a0: int = boss.anchor
	boss._burst_n = boss.BURST
	boss._maw_t = 0.0
	await _ticks(2)
	check("po serii %d ataków zanurza się, paszcza zamknięta" % boss.BURST, int(boss.move) == int(boss.Move.SINK) and not bool(boss.maw_open))
	await _wait(boss.SINK_T + 0.1)
	check("pod podłogą: przejście, poza celami botów, bez strefy trafień", int(boss.move) == int(boss.Move.TRAVEL) and not boss.is_threat()
		and not bool(boss._hurt_on))
	check("pod podłogą kula nic nie robi (%.1f)" % _dealt(true), is_zero_approx(_dealt(true)))
	var from: Vector2 = boss._travel_from
	var to: Vector2 = boss._travel_to
	check("przejście do innej gardzieli (%d → %d), %.1f s (%.1f–%.1f)" % [a0, boss.anchor, boss._travel_dur, boss.TRAVEL_MIN, boss.TRAVEL_MAX],
		boss.anchor != a0 and absf(from.x - to.x) >= 120.0 and boss._travel_dur >= boss.TRAVEL_MIN - 0.01 and boss._travel_dur <= boss.TRAVEL_MAX + 0.01)
	_place(player, to + Vector2(12, 0))           # gracz stoi tam, gdzie wyjdzie
	player.hp = player.max_hp()
	player._invuln = 0.0
	var hp0: int = player.hp
	await _wait(boss._travel_dur * 0.5)
	var mid: float = boss.global_position.x
	check("garb sunie pod podłogą (x %.0f między %.0f a %.0f)" % [mid, from.x, to.x], mid > minf(from.x, to.x) + 8.0 and mid < maxf(from.x, to.x) - 8.0)
	await _wait(boss._travel_dur * 0.5 + 0.1)
	check("zapowiedź wynurzenia: znacznik na gardzieli docelowej, dalej nietrafialna", int(boss.move) == int(boss.Move.EMERGE)
		and boss.emerge_mark == to and not boss.is_threat())
	player._invuln = 0.0
	await _wait(boss.EMERGE_T * Difficulty.m("boss_cd") + 0.1)
	check("wynurzenie rani stojącego na gardzieli (HP %d → %d)" % [hp0, player.hp], player.hp == hp0 - 1)
	check("po wynurzeniu ryk z otwartą paszczą: pełne obrażenia (%.1f)" % _dealt(true),
		int(boss.move) == int(boss.Move.ROAR) and bool(boss.maw_open) and is_equal_approx(_dealt(true), 10.0))
	player.hp = player.max_hp()
	_place(player, level.vein_entry(0) + Vector2(4, 0))
	await _wait(boss.ROAR_T + 0.1)
	check("po ryku znów walczy (seria od zera)", int(boss.move) == int(boss.Move.UP) and int(boss._burst_n) == 0)

# ---------------------------------------------------------------- E2b: obrót, garb

func _turn() -> void:
	_calm()
	var cd := Difficulty.m("boss_cd")
	var bot := _bot()
	if bot != null:
		_place(bot, Vector2(-4000, -4000))
		bot.process_mode = Node.PROCESS_MODE_DISABLED    # strzela też z daleka i zostaje „najgroźniejszym” — boss skręcałby ku niemu
	# kule bota jeszcze w locie trafiają Żyłę i robią z bota „najgroźniejszego” — obrażenia czyścimy dopiero po nich (W2:
	# z drzwiami hali bot stoi inaczej i strzelał tuż przed tym punktem)
	await _wait(0.5)
	boss._up_t = 0.0
	boss._burst_n = 0
	boss._pain.clear()
	boss._dmg_by.clear()
	boss.face = 0.0
	boss._face_goal = 0.0
	_place(player, boss.global_position + Vector2(-40, 0))
	await _wait(boss.TURN_T * cd * 0.5 + 0.15)
	check("między atakami obraca się do najbliższego człowieka (lewo, face %.2f)" % boss.face, is_equal_approx(float(boss.face), -1.0))
	check("paszcza przesunięta w stronę obrotu (x %.1f)" % boss._maw_point().x, boss._maw_point().x < -boss.MAW_SIDE_PX + 0.5)
	boss._begin(boss.Atk.LASH, boss.LASH_WINDUP, boss.global_position + Vector2(40, 0))
	var extra: float = float(boss._atk_t) - boss.LASH_WINDUP * cd
	check("atak na drugą stronę: zapowiedź dłuższa o pełny obrót (+%.2f s, obrót %.2f s)" % [extra, boss.TURN_T * cd],
		absf(extra - boss.TURN_T * cd) < 0.02)
	await _wait(boss.TURN_T * cd + 0.1)
	check("obrót w prawo w %.2f s (face %.2f)" % [boss.TURN_T * cd, boss.face], is_equal_approx(float(boss.face), 1.0))
	player.hp = player.max_hp()
	player._invuln = 0.0
	var hp0: int = player.hp
	boss._atk_t = 0.01
	await _ticks(3)
	check("macka nie trafia gracza za plecami (D6, HP %d → %d)" % [hp0, player.hp], player.hp == hp0)
	_place(player, boss.global_position + Vector2(40, 0))
	await _ticks(2)
	boss._begin(boss.Atk.LASH, boss.LASH_WINDUP, player.global_position)
	check("atak na tę samą stronę bez obrotu (%.2f s)" % boss._atk_t, absf(float(boss._atk_t) - boss.LASH_WINDUP * cd) < 0.02)
	player._invuln = 0.0
	boss._atk_t = 0.01
	await _ticks(3)
	check("macka trafia przed sobą (HP %d → %d)" % [hp0, player.hp], player.hp == hp0 - 1)
	player.hp = player.max_hp()
	_calm()
	boss._up_t = 0.0
	boss._burst_n = 0
	player.hp = player.max_hp()
	player._invuln = 0.0
	_place(player, level.vein_entry(0) + Vector2(4, 0))
	if bot != null:
		bot.process_mode = Node.PROCESS_MODE_INHERIT
	await _ticks(2)

## Trzyma gracza `dx` px od garbu na podłodze, z latarką na garb (gracz idzie za garbem, który sunie 160 px/s).
func _light_hump(dx: float, frames: int) -> void:
	for _i in frames:
		var pt: Vector2 = boss.global_position + Vector2(0, -4)
		_place(player, Vector2(boss.global_position.x + dx, boss.global_position.y))
		player.aim_dir = (pt - (player.global_position + Vector2(0, -9))).normalized()
		await get_tree().physics_frame

func _hump() -> void:
	_calm()
	var bot := _bot()
	if bot != null:
		_place(bot, Vector2(-4000, -4000))
		bot.process_mode = Node.PROCESS_MODE_DISABLED    # strzela też z daleka i zostaje „najgroźniejszym” — boss skręcałby ku niemu
	boss._burst_n = 0
	boss._up_t = 0.0
	boss._begin_sink("test")
	await _wait(boss.SINK_T + 0.1)
	boss._travel_dur = 6.0                        # wolne przejście — kilka prób światła w jednym
	boss._move_t = 6.0
	await _ticks(3)
	var hs: CollisionShape2D = boss.get_meta("hurt_shape")
	check("garb w ciemności: nieoświetlony, bez strefy trafień, kula nic nie robi (%.1f)" % _dealt(true),
		int(boss.move) == int(boss.Move.TRAVEL) and not bool(boss.hump_lit) and hs.disabled and is_zero_approx(_dealt(true)))
	player.flashlight = true
	await _light_hump(-60.0, 12)
	check("snop latarki z 60 px oświetla garb (%s)" % boss._hump_by, bool(boss.hump_lit) and boss._hump_by == "torch")
	var sz: Vector2 = (hs.shape as RectangleShape2D).size
	check("strefa trafień zmniejszona do garbu (%.0f×%.0f) i włączona, ciało ruchu nie" % [sz.x, sz.y],
		sz == boss.HUMP_SIZE and not hs.disabled and (boss.get_node("CollisionShape2D") as CollisionShape2D).disabled)
	var q := PhysicsRayQueryParameters2D.create(boss.global_position + Vector2(-60, -10), boss.global_position + Vector2(60, -10), boss.collision_layer)
	q.collide_with_areas = true
	var hit := Hurtbox.resolve(level.get_world_2d().direct_space_state.intersect_ray(q))
	check("strzał z biodra (10 px nad podłogą) trafia strefę garbu", hit.get("collider") == boss)
	var pain0: int = boss._pain.size()
	var d := _dealt(false)
	check("oświetlony garb: 20%% obrażeń (%.1f z 10), bez reguł paszczy" % d, is_equal_approx(d, 10.0 * boss.HUMP_MULT))
	check("trafienie w garb nie liczy się do „bólu”", boss._pain.size() == pain0)
	player.flashlight = false
	await _light_hump(-60.0, 12)
	check("latarka zgaszona — garb znów w ciemności", not bool(boss.hump_lit))
	level.spawn_flare(boss.global_position + Vector2(-48, -6), Vector2.ZERO)
	await _ticks(2)
	var fl: Node2D = null
	for f in get_tree().get_nodes_in_group("flares"):
		fl = f
	for _i in 12:
		if fl != null:
			fl.global_position = boss.global_position + Vector2(-48, -4)
		_place(player, level.vein_entry(0) + Vector2(4, 0))
		await get_tree().physics_frame
	check("flara 48 px od garbu go oświetla (%s)" % boss._hump_by, bool(boss.hump_lit) and boss._hump_by == "flare")
	for _i in 12:
		if fl != null:
			fl.global_position = boss.global_position + Vector2(-90, -4)
		await get_tree().physics_frame
	check("flara 90 px — za daleko", not bool(boss.hump_lit))
	if fl != null:
		fl.queue_free()
	player.flashlight = true
	await _light_hump(-60.0, 12)
	boss._move_t = 0.01                           # koniec przejścia przy oświetlonym garbie
	await _ticks(3)
	sz = (hs.shape as RectangleShape2D).size
	check("po przejściu: garb zgaszony, strefa wraca do %.0f×%.0f" % [sz.x, sz.y], not bool(boss.hump_lit) and sz == boss.HURT_SIZE)
	player.flashlight = false
	_place(player, level.vein_entry(0) + Vector2(4, 0))
	await _wait(boss.EMERGE_T * Difficulty.m("boss_cd") + boss.ROAR_T + 0.3)
	check("po wynurzeniu strefa trafień pełna i włączona", not hs.disabled and int(boss.move) == int(boss.Move.UP))
	if bot != null:
		bot.process_mode = Node.PROCESS_MODE_INHERIT

func _anchor_choice() -> void:
	var now: float = float(boss._sim_t)
	var save: int = boss.anchor
	boss._dmg_by.clear()
	boss._camp.clear()
	boss._camp[player.name] = [boss._anchors[0], now - float(boss.CAMP_T) - 1.0]
	boss.anchor = 2
	var hits := 0
	for _i in 20:
		hits += 1 if boss._pick_anchor() == 0 else 0
	check("gracz stoi 7 s przy zachodniej gardzieli → Żyła wychodzi tam (%d/20)" % hits, hits == 20)
	boss.anchor = 0
	var same := 0
	for _i in 20:
		same += 1 if boss._pick_anchor() == 0 else 0
	check("nigdy ta sama gardziel dwa razy z rzędu (%d/20)" % same, same == 0)
	boss._camp.clear()
	boss._dmg_by.append([now, int(player.player_id), 50.0])
	_place(player, boss._anchors[2] + Vector2(-6, 0))
	boss.anchor = 1
	var dealer := 0
	for _i in 40:
		dealer += 1 if boss._pick_anchor() == 2 else 0
	info("najwięcej obrażeń przy wschodniej gardzieli: tam %d/40 wyborów (+1, los między dwiema najlepszymi)" % dealer)
	check("bez kampienia i obrażeń — losowo między dwiema pozostałymi", dealer > 0)
	boss._dmg_by.clear()
	boss.anchor = save
	_place(player, level.vein_entry(0) + Vector2(4, 0))
	await _ticks(2)

func _pain() -> void:
	_calm()
	boss._burst_n = 0
	boss._up_t = 0.0
	boss._pain = [[float(boss._sim_t), boss.max_hp * 0.13]]
	await _ticks(2)
	check("„ból” (13%% maks. HP w %.0f s) → zanurza się od razu, przed końcem serii" % boss.PAIN_WINDOW, int(boss.move) == int(boss.Move.SINK))

# ---------------------------------------------------------------- Etap 1 AAA: regresje B1–B9

func _etap1_fixes() -> void:
	_calm()
	boss.move = boss.Move.UP
	boss.sink = 0.0
	boss._sink_vis = 0.0
	boss._up_t = 0.0
	boss._burst_n = 0
	boss.global_position = boss._anchors[1]
	boss.face = -1.0
	boss._face_goal = -1.0
	boss._face_vis = -1.0
	await _ticks(2)

	# B1: _maw_point() bez rozjazdu headless vs okno + latarka z 45 px trafia paszczę 3D + wylot plucia z face
	var mp: Vector2 = boss._maw_point()
	check("B1: _maw_point() w headless = MAW_POS_3D (-30, jest %.0f)" % mp.y, is_equal_approx(mp.y, boss.MAW_POS_3D.y))
	_place(player, boss.global_position + Vector2(-45.0, 0.0))
	player.flashlight = true
	var aim_3d: Vector2 = boss.global_position + Vector2(-10.0, -36.0)
	player.aim_dir = (aim_3d - (player.global_position + Vector2(0.0, -9.0))).normalized()
	await _ticks(2)
	var lit_by: Node = Lights.flashlight_on(boss.global_position + boss._maw_point(), get_tree(), level.get_world_2d().direct_space_state)
	check("B1: latarka z 45 px w paszczę 3D trafia _maw_point() w headless", lit_by == player)
	player.flashlight = false
	_place(player, level.vein_entry(0) + Vector2(4, 0))

	# B2: _floor_below() na kładce r22 zwraca y=352, a opadająca plwocina zatrzymuje się na kładce (i nie na niej, gdy cel na podłodze)
	var plat_pt := Vector2(168.5 * 16.0, 22.0 * 16.0)
	var fb: Vector2 = boss._floor_below(plat_pt)
	check("B2: _floor_below na pomoście r22 (y=352) zwraca 352 (jest %.0f)" % fb.y, is_equal_approx(fb.y, 352.0))
	var hit_plat: Vector2 = boss.SpitGlob.hit_platform(level, Vector2(plat_pt.x, 348.0), Vector2(plat_pt.x, 356.0), 120.0, 352.0)
	var skip_plat: Vector2 = boss.SpitGlob.hit_platform(level, Vector2(plat_pt.x, 348.0), Vector2(plat_pt.x, 356.0), 120.0, 416.0)
	check("B2: plwocina na kładkę trafia r22 (%.0f), a na podłogę przelatuje przez r22" % hit_plat.y,
		hit_plat.is_finite() and is_equal_approx(hit_plat.y, 352.0) and not skip_plat.is_finite())

	# B3 + B5 + B8: atk_side po docelowej stronie w trakcie obrotu + lash_go zwiększa attack_seq
	boss.face = -1.0
	boss._face_goal = -1.0
	boss._face_vis = -1.0
	var seq0: int = int(boss.view_info()["attack_seq"])
	boss._begin(boss.Atk.LASH, boss.LASH_WINDUP, boss.global_position + Vector2(52.0, 0.0))
	check("B5: atk_side = +1 już w 1. klatce obrotu (face=%.2f, atk_side=%.1f)" % [boss.face, boss.atk_side],
		boss.face < 0.0 and is_equal_approx(float(boss.atk_side), 1.0) and is_equal_approx(float(boss.view_info()["atk_side"]), 1.0))
	boss._atk_t = 0.01
	await _ticks(3)
	var vi: Dictionary = boss.view_info()
	check("B3/B8: cios LASH podbija attack_seq (%d→%d) z akcją 'lash'" % [seq0, int(vi["attack_seq"])],
		int(vi["attack_seq"]) > seq0 and String(vi["attack_action"]) == "lash")

	# B6: _light wyłączone w TRAVEL/EMERGE, przygaszone przy zamkniętej paszczy, jasne przy otwartej. Światło liczy `_process` — wołany wprost,
	# bo pod obciążeniem między klatkami obrazu mija kilka klatek fizyki i test czytał wartość sprzed zmiany (losowe FAIL)
	boss._maw_t = 0.0
	boss.maw_open = false
	boss.stunned = false
	boss._set_atk(boss.Atk.NONE)
	boss.move = boss.Move.UP
	boss._sink_vis = 0.0
	boss._process(0.0)
	var e_closed: float = boss._light.energy
	boss.maw_open = true
	boss._process(0.0)
	var e_open: float = boss._light.energy
	boss.move = boss.Move.TRAVEL
	boss._sink_vis = 1.0
	boss._process(0.0)
	var l_travel: bool = boss._light.enabled
	boss.move = boss.Move.EMERGE
	boss._sink_vis = 0.75
	boss._process(0.0)
	var l_emerge: bool = boss._light.enabled
	check("B6: _light zgaszone w TRAVEL/EMERGE (en=%s/%s), zamknięta=%.2f < otwarta=%.2f" % [str(l_travel), str(l_emerge), e_closed, e_open],
		not l_travel and not l_emerge and e_closed <= 0.20 and e_open >= 0.45)

	# B7: fala używa _wave_t (z delta) zgodnie z _wave_r
	boss.move = boss.Move.UP
	boss._sink_vis = 0.0
	boss._begin(boss.Atk.SWEEP, 0.05, boss.global_position + Vector2(-80.0, 0.0))
	await _ticks(12)
	var wr_vis: float = 24.0 + float(boss._wave_t) * boss.SWEEP_SPEED if float(boss._wave_t) >= 0.0 else -1.0
	check("B7: fala _wave_t zgodna z _wave_r (vis=%.1f, sim=%.1f)" % [wr_vis, float(boss._wave_r)],
		wr_vis > 24.0 and absf(wr_vis - float(boss._wave_r)) < 12.0)
	boss._wave_r = -1.0
	boss._wave_t = -1.0

	# B9: SpitGlob bez 2D GameLight, znika po _splash_fx(id) i po uderzeniu gracza
	boss._clear_spits()
	boss.face = 1.0
	boss._face_vis = 1.0
	boss.spit_mark = boss.global_position + Vector2(120.0, 0.0)
	boss._launch_spit(boss.global_position + Vector2(120.0, -8.0))
	await _ticks(1)
	var globs := get_tree().get_nodes_in_group("spit_globs")
	var g0: Node2D = globs[0] if not globs.is_empty() else null
	var has_2d_light := false
	if g0 != null:
		for ch in g0.get_children():
			if ch is Lights.GameLight:
				has_2d_light = true
	var start_ok := g0 != null and g0.position.x > boss.global_position.x + 5.0
	check("B1/B9: SpitGlob startuje z przesunięciem face (%s) i bez zdublowanego 2D GameLight" % str(start_ok),
		g0 != null and start_ok and not has_2d_light)
	if g0 != null:
		boss._splash_fx(g0.position, int(g0.get("spit_id")))
		await _ticks(2)
	check("B9: reliable _splash_fx usuwa SpitGlob o tym samym id (zostało %d)" % get_tree().get_nodes_in_group("spit_globs").size(),
		get_tree().get_nodes_in_group("spit_globs").is_empty())
	# B9: SpitGlob znika też lokalnie przy kontakcie z graczem (jak acid_spit.gd)
	boss._spit_fx(9999, player.global_position + Vector2(0.0, -9.0), Vector2.ZERO, 9999.0)
	await _ticks(2)
	check("B9: SpitGlob znika lokalnie przy trafieniu gracza (zostało %d)" % get_tree().get_nodes_in_group("spit_globs").size(),
		get_tree().get_nodes_in_group("spit_globs").is_empty())
	boss._spits.clear()
	boss.spit_mark = Vector2.INF

	# B4a + B4b + B8: symulacja _sync klienta (wyścig SINK->TRAVEL z hl=true, _flash na garbie, join-in-progress State.DEAD)
	boss.set_physics_process(false)
	boss._hurt_on = true
	boss.hump_lit = false
	boss.move = boss.Move.SINK
	boss.hp = 500.0
	boss._flash = 0.0
	await _ticks(1)
	boss._sync(boss.State.AWAKE, 480.0, boss.max_hp, 0, false, false, 1, 0, Vector2.INF, boss.position,
		boss.Move.TRAVEL, 1.0, Vector2.INF, 0.0, true, -1.0, false, 0.0, 7, Vector2(4, -4), PackedFloat32Array(), boss._step)
	var synced_hseq: int = int(boss.view_info()["hit_seq"])
	await _ticks(2)
	var hs: CollisionShape2D = boss.get_meta("hurt_shape")
	var cs: CollisionShape2D = boss.get_node("CollisionShape2D")
	check("B4a/B8: _sync SINK→TRAVEL z hl=true zachowuje strefę garbu i _flash (hurt_dis=%s col_dis=%s flash=%.2f hseq=%d)" % [
		str(hs.disabled), str(cs.disabled), boss._flash, synced_hseq],
		bool(boss.hump_lit) and not hs.disabled and cs.disabled and boss._flash > 0.0 and synced_hseq == 7)
	_net_move(boss.State.DEAD, boss.Move.UP, 0.0)
	await _ticks(1)
	check("B4b: join-in-progress _sync(State.DEAD) ukrywa bossa i gasi _light (vis=%s light=%s hurt_dis=%s)" % [
		str(boss.visible), str(boss._light.enabled), str(hs.disabled)],
		not boss.visible and not boss._light.enabled and hs.disabled)
	# Przywróć żywy stan po śmierci na garbie — rozmiar strefy trafień musi wrócić do HURT_SIZE (70×66, nie 36×14!)
	boss.global_position = boss._anchors[1]
	_net_move(boss.State.AWAKE, boss.Move.UP)
	await _ticks(1)
	var restored_sz: Vector2 = (hs.shape as RectangleShape2D).size
	check("B4b: po śmierci na garbie i powrocie strefa trafień wraca do HURT_SIZE (jest %s)" % str(restored_sz),
		restored_sz == boss.HURT_SIZE and not hs.disabled)
	boss.set_physics_process(true)
	await _ticks(2)
	_calm()
	boss._up_t = 0.0
	boss._burst_n = 0
	player.hp = player.max_hp()
	player._invuln = 0.0
	_place(player, level.vein_entry(0) + Vector2(4, 0))
	await _ticks(2)

# ---------------------------------------------------------------- Etap 3 AAA: zegary widoku

## Etap 3 zmienia tylko widok: okna, zasięgi i HP muszą zostać te same co przed nim (1.7.945).
const FIGHT := {
	"BASE_HP": 750.0, "MAW_WINDOW": 1.0, "ATK_GAP": 2.0, "ATK_GAP_ENRAGED": 1.5, "LASH_RANGE_X": 64.0, "LASH_SLACK": 6.0, "LASH_RANGE_Y": 70.0, "LASH_WINDUP": 0.75,
	"LASH_CD": 2.6, "SPIT_WINDUP": 0.8, "SPIT_CD": 3.4, "SPIT_GRAVITY": 520.0, "SPIT_HIT_R": 11.0, "SWEEP_RANGE": 170.0, "SWEEP_WINDUP": 0.9,
	"SWEEP_CD": 6.0, "SWEEP_SPEED": 260.0, "SWEEP_HALF": 10.0, "ROAR_T": 0.6, "BURST": 3, "BURST_ENRAGED": 4, "SINK_T": 0.7, "EMERGE_T": 1.2,
	"EMERGE_R": 40.0, "TRAVEL_MIN": 1.5, "TRAVEL_MAX": 2.5, "PAIN_FRAC": 0.12, "TURN_T": 0.3, "LASH_BACK": 16.0, "HUMP_MULT": 0.2,
	"HUMP_SIZE": Vector2(36.0, 14.0), "HURT_SIZE": Vector2(70.0, 66.0),
}

func _clocks() -> void:
	var consts: Dictionary = (boss.get_script() as GDScript).get_script_constant_map()
	var moved: Array[String] = []
	for k: String in FIGHT:
		if consts.get(k) != FIGHT[k]:
			moved.append("%s %s" % [k, str(consts.get(k))])
	check("walka bez zmian: HP, okna, zasięgi i strefy trafień (%d stałych%s)" % [FIGHT.size(), "" if moved.is_empty() else ", inne: " + ", ".join(moved)], moved.is_empty())

	var hp0: float = boss.hp
	# widok dostaje odliczanie do ciosu: w tiku ciosu zegar jest na zerze, zdarzenie jedno, strona zgodna z celem
	var tick := 1.0 / float(Engine.physics_ticks_per_second)
	for a: Array in [["lash", boss.Atk.LASH, boss.LASH_WINDUP], ["spit", boss.Atk.SPIT, boss.SPIT_WINDUP], ["sweep", boss.Atk.SWEEP, boss.SWEEP_WINDUP]]:
		for side: float in [-1.0, 1.0]:
			_calm()
			boss.move = boss.Move.UP
			boss._up_t = 0.0
			boss._burst_n = 0
			boss._maw_t = 0.0
			boss.face = -side
			boss._face_goal = -side
			var seq := int(boss._atk_seq)
			boss._begin(a[1], a[2], boss.global_position + Vector2(side * 50.0, -8.0))
			var vi: Dictionary = boss.view_info()
			var dur := float(vi["windup_dur"])
			var ok_start := is_equal_approx(float(vi["windup_left"]), dur) and is_equal_approx(float(vi["windup_turn"]), boss.TURN_T * Difficulty.m("boss_cd"))
			var left := dur
			var back := false
			var t := 0.0
			while int(boss._atk_seq) == seq and t < 3.0:
				for p in get_tree().get_nodes_in_group("players"):
					p.flashlight = false              # bot z latarką oślepia otwartą paszczę, a strzałami wywołuje „ból”: jedno i drugie przerywa atak
				boss._pain.clear()
				var now := float(boss.view_info()["windup_left"])
				back = back or now > left + 0.0001
				left = now
				await get_tree().physics_frame
				t += boss.get_physics_process_delta_time()      # po trafieniu gracza czas gry na chwilę zwalnia
			vi = boss.view_info()
			check("zegar ciosu %s w %s: zapowiedź %.2f s, cios po %.2f s, tik wcześniej zostało %.3f s, cofanie %s, ciosów %d (%s), strona %+.0f" % [a[0], "lewo" if side < 0.0 else "prawo",
				dur, t, left, str(back), int(vi["attack_seq"]) - seq, vi["attack_action"], vi["strike_side"]],
				ok_start and not back and left <= tick * 2.0 + 0.001 and int(vi["attack_seq"]) == seq + 1 and String(vi["attack_action"]) == String(a[0])
				and float(vi["strike_t"]) <= tick * 2.0 + 0.001 and float(vi["strike_side"]) == side and absf(t - dur) <= tick * 3.0)
	# obraz idzie częściej niż krok fizyki, więc jego zegary mają iść razem z nim (smooth_pos.gd `ahead`); w samym kroku oddają surową wartość
	_calm()
	boss.move = boss.Move.UP
	boss._begin(boss.Atk.SWEEP, boss.SWEEP_WINDUP, boss.global_position + Vector2(50.0, -8.0))
	await get_tree().physics_frame
	var raw_off := absf(float(boss.view_info()["windup_left"]) - float(boss._atk_t))
	var between := 0
	var late := 0.0
	for i in 600:
		await get_tree().process_frame
		if int(boss.atk) == 0:
			break
		var since := Engine.get_physics_interpolation_fraction() * Engine.time_scale * tick
		between += int(since > tick * 0.2)
		late = maxf(late, absf(float(boss.view_info()["windup_left"]) - maxf(float(boss._atk_t) - since, 0.0)))
	check("obraz zamachu idzie też między krokami fizyki: %d takich klatek, spóźnienie do %.4f s; w kroku różnica %.4f s" % [between, late, raw_off],
		between > 0 and late < 0.001 and raw_off < 0.0001)
	# schodząc pod podłogę, model odwraca się przodem do kamery według zanurzenia, więc i ono idzie w obrazie między krokami (`_seen_sink`)
	_calm()
	boss._set_move(boss.Move.SINK, boss.SINK_T)
	var dips := 0
	while int(boss.move) == int(boss.Move.SINK) and boss._sink_vis < 0.8:
		await get_tree().process_frame
		dips += int(boss._sink_vis > 0.1 and float(boss.view_info()["sink"]) < boss._sink_vis - 0.001)
	boss._set_move(boss.Move.UP, 0.0)
	boss.sink = 0.0
	boss._sink_vis = 0.0
	check("zanurzenie w obrazie idzie też między krokami fizyki (%d takich klatek)" % dips, dips > 0)
	await _ticks(1)                                   # dalsze próby czytają zegary tak jak krok fizyki, czyli surowe
	_calm()
	boss.hp = hp0
	boss._wave_t = -1.0
	boss._clear_spits()

	# garb: głębokość rysowania ciągła i rosnąca; paszcza w symulacji dalej schodzi całkiem pod podłogę
	var prev := -0.001
	var step := 0.0
	var mono := true
	for i in 101:
		var d: float = boss.view_depth(float(i) / 100.0)
		mono = mono and d >= prev
		step = maxf(step, d - maxf(prev, 0.0))
		prev = d
	check("garb: model schodzi płynnie do %.0f px (krok najwyżej %.2f px), paszcza do %.0f px" % [prev, step, boss.SINK_DEPTH],
		mono and step < 1.25 and is_equal_approx(prev, boss.HUMP_DEPTH) and is_equal_approx(boss.view_depth(0.0), 0.0) and boss.SINK_DEPTH > boss.HURT_SIZE.y)

	# klient: własny zegar między `_sync` (10 Hz, opóźnienie i drgania); zamach nie może się cofać ani rozjechać z serwerem
	boss.set_physics_process(false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 87
	var worst := 0.0
	var rewind := 0.0
	for run_i in 6:
		boss._reset_view_clock()
		boss.atk = 0
		boss.move = boss.Move.UP
		var dt: float = 1.0 / float([30.0, 60.0, 144.0][run_i % 3])
		var total := 1.4
		var lag := 0.03 if run_i < 3 else 0.08
		var srv := total
		var next := 0.0
		var queue: Array = []
		var own := total
		while srv > 0.0:
			if next <= 0.0:
				queue.append([lag + rng.randf_range(0.0, 0.04), srv])
				next += 0.1
			next -= dt
			srv -= dt
			for q: Array in queue:
				q[0] -= dt
			while not queue.is_empty() and float(queue[0][0]) <= 0.0:
				var c: Array = queue.pop_front()
				boss._sync(boss.State.AWAKE, 500.0, boss.max_hp, boss.Atk.SWEEP, false, false, 1, 0, Vector2.INF, boss.position, boss.Move.UP, 0.0,
					Vector2.INF, 0.0, false, -1.0, false, 1.0, int(boss._hit_seq), Vector2.ZERO, PackedFloat32Array([c[1], total, 0.0, 0.0, 0.0]), boss._step)
			boss._tick_view_clock(dt)
			if int(boss.atk) != 0:
				var left := float(boss.view_info()["windup_left"])
				rewind = maxf(rewind, left - own)
				own = left
				worst = maxf(worst, absf(left - maxf(srv, 0.0)))
	check("klient: odliczanie do ciosu najwyżej %.3f s od serwera (opóźnienie do 0,12 s), nigdy wstecz (%.3f s)" % [worst, rewind], worst <= 0.15 and rewind <= 0.0001)
	# klient: ciało schodzi i wypływa tak płynnie jak na serwerze, choć `sink` przychodzi co 0,1 s
	var cd: float = Difficulty.m("boss_cd")
	for stage: Array in [["zanurzanie", boss.Move.SINK, boss.SINK_T], ["zapowiedź wynurzenia", boss.Move.EMERGE, boss.EMERGE_T * cd]]:
		var dives := int(stage[1]) == int(boss.Move.SINK)
		var goal := func(left: float) -> float:
			var u: float = clampf(left / float(stage[2]), 0.0, 1.0)
			return 1.0 - u if dives else u * 0.35 + 0.65
		for hz: float in [60.0, 144.0]:
			boss._reset_view_clock()
			boss.move = boss.Move.UP if dives else boss.Move.TRAVEL
			boss.sink = 0.0 if dives else 1.0
			boss._sink_vis = boss.sink
			var srv: float = stage[2]
			var next := 0.0
			var queue: Array = []
			var host: float = boss._sink_vis
			var jerk := 0.0
			var ideal := 0.0
			while srv > -0.2:
				if next <= 0.0:
					queue.append([0.05 + rng.randf_range(0.0, 0.03), maxf(srv, 0.0)])
					next += 0.1
				next -= 1.0 / hz
				srv -= 1.0 / hz
				for q: Array in queue:
					q[0] -= 1.0 / hz
				while not queue.is_empty() and float(queue[0][0]) <= 0.0:
					var c: Array = queue.pop_front()
					boss._sync(boss.State.AWAKE, 500.0, boss.max_hp, 0, false, false, 1, 0, Vector2.INF, boss.position, stage[1], goal.call(c[1]),
						Vector2.INF, 0.0, false, -1.0, false, 0.0, int(boss._hit_seq), Vector2.ZERO, PackedFloat32Array([0.0, 0.0, 0.0, c[1], stage[2]]), boss._step)
				var was: float = boss.view_depth(boss._sink_vis)
				boss._tick_client(1.0 / hz)
				jerk = maxf(jerk, absf(boss.view_depth(boss._sink_vis) - was))
				var h: float = goal.call(srv)
				ideal = maxf(ideal, absf(boss.view_depth(h) - boss.view_depth(host)))
				host = h
			check("klient: %s przy %.0f kl./s bez szarpania (najwięcej %.2f px na klatkę, serwer %.2f), na końcu %.2f" % [stage[0], hz, jerk, ideal, boss._sink_vis],
				jerk <= ideal * 1.6 + 0.05 and absf(boss._sink_vis - float(goal.call(0.0))) < 0.02)
	boss.sink = 0.0
	boss._sink_vis = 0.0
	boss.move = boss.Move.UP
	# dołączający w środku zapowiedzi: pierwszy `_sync` ustawia zegar od razu
	boss._reset_view_clock()
	boss.atk = 0
	boss._sync(boss.State.AWAKE, 500.0, boss.max_hp, boss.Atk.LASH, false, false, 1, 0, Vector2.INF, boss.position, boss.Move.UP, 0.0,
		Vector2.INF, 0.0, false, -1.0, false, 1.0, int(boss._hit_seq), Vector2.ZERO, PackedFloat32Array([0.31, 0.75, 0.0, 0.0, 0.0]), boss._step)
	var jv: Dictionary = boss.view_info()
	check("dołączający w zapowiedzi od razu ma właściwą chwilę (zostało %.2f z %.2f s), bez wymyślonego ciosu" % [jv["windup_left"], jv["windup_dur"]],
		is_equal_approx(float(jv["windup_left"]), 0.31) and is_equal_approx(float(jv["windup_dur"]), 0.75) and is_inf(float(jv["strike_t"])))
	boss._reset_view_clock()
	boss._set_atk(boss.Atk.NONE)
	boss.set_physics_process(true)
	_calm()
	boss._up_t = 0.0
	boss._burst_n = 0
	player.hp = player.max_hp()
	player._invuln = 0.0
	await _ticks(2)

## Klient (`_sync` bez symulacji serwera) w zapowiedzi ataku `a`, na etapie ruchu `mv`; `step` = numer etapu, −1 = ten, który klient zna.
func _net_wind(a: int, mv: int, em := Vector2.INF, step := -1) -> void:
	boss._sync(boss.State.AWAKE, 500.0, boss.max_hp, a, false, false, 1, 0, Vector2.INF, boss.global_position, mv, 1.0 if mv == int(boss.Move.TRAVEL) else 0.0,
		em, 1.0, false, -1.0, false, 1.0 if a != 0 else 0.0, int(boss._hit_seq), Vector2.ZERO, PackedFloat32Array([0.04, 0.75, 0.0, 0.02, 2.0]), step if step >= 0 else int(boss._step))

## Klient: zdarzenia idą kanałem niezawodnym i bywają szybsze od `_sync`. Stan ma się zmienić ze zdarzeniem, a `_sync` sprzed niego nie może
## go cofnąć: przedtem cios nie miał rozbłysku, zamach wracał, a przy zapowiedzi wynurzenia ciało i światło skakały.
func _net_order() -> void:
	_calm()
	boss.set_physics_process(false)
	var bad: Array[String] = []
	for c: Array in [["lash_go", boss.Atk.LASH, 1.0], ["sweep_go", boss.Atk.SWEEP, 0.0], ["blinded", boss.Atk.SPIT, 0.0], ["sink", boss.Atk.LASH, 0.0]]:
		var n: int = boss._step + 1
		_net_wind(c[1], boss.Move.UP, Vector2.INF, n)
		var wound: bool = int(boss.atk) == int(c[1]) and int(boss.move) == int(boss.Move.UP)
		boss._event(c[0], c[2], n + 1)
		var state := func() -> bool:
			return int(boss.atk) == 0 and not boss.winding and not boss.spitting and (int(boss.move) == int(boss.Move.SINK)) == (c[0] == "sink") \
				and boss.stunned == (c[0] == "blinded") and boss.maw_open == (c[0] == "blinded")
		var now: bool = state.call()
		_net_wind(c[1], boss.Move.UP, Vector2.INF, n)
		_net_wind(0, boss.Move.UP, Vector2.INF, n - 1)                  # sprzed zapowiedzi: oślepienie zaraz po jej początku
		var held: bool = state.call()
		if c[0] == "sink":
			held = held and is_equal_approx(float(boss.view_info()["move_left"]), boss.SINK_T)
		_net_wind(c[1], boss.Move.UP, Vector2.INF, n + 2)                # następna zapowiedź bez żadnego odstępu
		if not (wound and now and held and int(boss.atk) == int(c[1])):
			bad.append("%s: przedtem %s, od razu %s, po spóźnionym %s, następna zapowiedź %s" % [c[0], str(wound), str(now), str(held), str(int(boss.atk) == int(c[1]))])
	check("klient: cios, oślepienie i zanurzenie kończą zapowiedź od razu, a spóźniony `_sync` jej nie przywraca %s" % str(bad), bad.is_empty())
	# odwrotnie: zdarzenie powtórzone przez ENet, gdy `_sync` pokazał już dalszy etap
	bad.clear()
	for c: Array in [["lash_go", 1.0, boss.Atk.SPIT, boss.Move.UP], ["sweep_go", 0.0, boss.Atk.LASH, boss.Move.UP], ["blinded", 0.0, boss.Atk.LASH, boss.Move.UP],
			["sink", 0.0, 0, boss.Move.TRAVEL], ["emerge_warn", 1.2, 0, boss.Move.ROAR], ["emerge", 0.0, boss.Atk.LASH, boss.Move.UP],
			["spit_fx", 0.0, boss.Atk.LASH, boss.Move.UP], ["lash_windup", 0.7, 0, boss.Move.SINK], ["death", 0.0, boss.Atk.LASH, boss.Move.UP]]:
		for gap: int in ([0, 1] if c[0] == "sink" else [1]):            # przejście nie ma własnego numeru: ten sam etap co zanurzenie
			var n: int = boss._step + 1
			_net_wind(c[2], c[3], Vector2.INF, n + gap)
			boss._strike_t = INF
			boss._wave_t = -1.0
			boss._stop_warn()
			var look := func() -> Dictionary:
				return boss.view_info().merged({"wave": boss._wave_t, "warn": boss._warn_fam})
			var was: Dictionary = look.call()
			if c[0] == "spit_fx":
				boss._spit_fx(9998, boss.global_position + Vector2(0.0, -30.0), Vector2(20.0, 0.0), INF, n)
				boss._clear_spits()
			else:
				boss._event(c[0], c[1], n)
			var after: Dictionary = look.call()
			for k: String in ["state", "move", "atk", "stunned", "maw_open", "sink", "move_left", "windup_left", "strike_t", "attack_seq", "wave", "warn"]:
				if was[k] != after[k]:
					bad.append("%s: %s %s → %s" % [c[0], k, str(was[k]), str(after[k])])
	check("klient: zdarzenie powtórzone po czasie nie cofa późniejszego etapu %s" % str(bad), bad.is_empty())
	# numeracja od nowa (nowa Żyła na serwerze): klient nie może zostać z zamrożonym obrazem
	var kept: int = boss._step
	_net_wind(boss.Atk.LASH, boss.Move.UP, Vector2.INF, 0)
	var waits: bool = int(boss._step) == kept
	boss._sim_t += boss.LATE_SYNC_T + 0.1
	_net_wind(boss.Atk.SPIT, boss.Move.UP, Vector2.INF, 1)
	check("klient: niższe numery etapu pomija najwyżej %.0f s" % boss.LATE_SYNC_T, waits and int(boss._step) == 1 and int(boss.atk) == int(boss.Atk.SPIT))
	# serwer: każda zmiana etapu dostaje wyższy numer niż wszystkie `_sync` sprzed niej
	var steps: Array[int] = [boss._step]
	for f: Callable in [func() -> void: boss._begin(boss.Atk.LASH, 0.5, boss.global_position + Vector2(40.0, 0.0)), func() -> void: boss._resolve_attack(),
			func() -> void: boss._begin_sink("time")]:
		f.call()
		steps.append(int(boss._step))
	check("serwer: zapowiedź, cios i zanurzenie podbijają numer etapu %s" % str(steps), steps == [1, 2, 3, 4])
	var packets: Array[String] = []                       # pierwszy pakiet nowego etapu niesie już otwartą paszczę: z półgotowym klient by ją zamknął
	for f: Callable in [func() -> void:
				boss.emerge_mark = boss.position
				boss.move = boss.Move.EMERGE
				boss._move_t = 0.0
				boss._tick_move(0.01),
			func() -> void:
				boss.state = boss.State.DORMANT
				boss.awaken()]:
		boss.maw_open = false
		boss._maw_t = 0.0
		var old: int = boss._step
		var spy := RpcSpy.new()
		get_tree().set_multiplayer(spy, boss.get_path())
		f.call()
		get_tree().set_multiplayer(null, boss.get_path())
		var sent: Array = spy.calls.filter(func(c: Array) -> bool: return c[0] == &"_sync").map(func(c: Array) -> Array: return [c[1][-1], c[1][4]])
		packets.append("%d %s %s" % [int(boss._step) - old, str(sent.size() > 0 and sent.all(func(s: Array) -> bool: return s[0] == boss._step and s[1])), str(boss.maw_open)])
	check("serwer: wynurzenie i przebudzenie to jeden nowy etap, a każdy ich pakiet ma numer i otwartą paszczę %s" % str(packets), packets == ["1 true true", "1 true true"])
	_net_wind(0, boss.Move.TRAVEL)
	boss._event("emerge_warn", 1.1, boss._step + 1)
	var vi: Dictionary = boss.view_info()
	check("klient: zapowiedź wynurzenia przed `_sync` ma od razu cały zegar (zostało %.2f z %.2f s)" % [vi["move_left"], vi["move_dur"]],
		int(vi["move"]) == int(boss.Move.EMERGE) and is_equal_approx(float(vi["move_left"]), 1.1) and is_equal_approx(float(vi["move_dur"]), 1.1))
	boss._event("emerge", 0.0, boss._step + 1)
	vi = boss.view_info()
	check("klient: wynurzenie przed `_sync` od razu przechodzi w ryk z otwartą paszczą", int(vi["move"]) == int(boss.Move.ROAR) and is_equal_approx(float(vi["move_left"]), boss.ROAR_T)
		and boss.maw_open and is_zero_approx(boss.sink) and not (boss.emerge_mark as Vector2).is_finite())
	# zabita pod podłogą: zwłoki wypływają u klienta, niezależnie od tego, co przyjdzie pierwsze
	var deep: Array[float] = []
	for first: String in ["death", "sync"]:
		_net_wind(0, boss.Move.TRAVEL)
		boss._sink_vis = 1.0
		if first == "death":
			boss._event("death", 0.0, boss._step + 1)
		else:
			_net_move(boss.State.DEAD, boss.Move.UP, 0.0)
		for i in 32:
			boss._tick_sink_vis(1.0 / 60.0, boss._sink_now())
		deep.append(float(boss.view_info()["sink"]))
	check("klient: zabita w przejściu wypływa (zanurzenie %s)" % str(deep), deep == [0.0, 0.0])
	boss._event("death", 0.0, boss._step + 1)
	var falling: bool = boss._fall_t > 0.0
	boss._clear_brood()
	check("restart tuż po śmierci: bez spóźnionego uderzenia zwłok", falling and boss._fall_t <= 0.0)
	_net_move(boss.State.AWAKE, boss.Move.UP)
	boss._reset_view_clock()
	boss._sink_vis = 0.0
	boss.set_physics_process(true)
	await _ticks(2)
	_calm()

## Widok 3D na czas pęknięcia gniazda: liczy prośby o przegląd świateł, reszta efektów tylko nie może się wywrócić.
class NestView extends Node:
	var scans := 0
	func lights_changed() -> void: scans += 1
	func mirror_burning(_host: Node2D, _seconds: float) -> void: pass
	func mirror_extinguish(_host: Node2D) -> void: pass
	func spawn_burst(_at: Vector2, _cfg: Dictionary) -> void: pass
	func mirror_gib(_b: Node, _kind: Variant, _sz: Variant) -> void: pass
	func mirror_blood(_at: Vector2, _r: float, _acid := false) -> void: pass
	func mirror_debris(_b: Node, _sz: Variant, _col: Variant) -> void: pass

## Zamiast widoku 3D: miejsca krwi z `boss.gd: _blood` (px świata).
class BurstSpy extends Node:
	var at: Array[Vector2] = []
	func spawn_burst(pos: Vector2, cfg: Dictionary) -> void:
		if (cfg["color"] as Color).r > (cfg["color"] as Color).g * 4.0:
			at.append(pos)

## Zamiast `enemy3d.gd`: model, któremu zmiana fazy właśnie otworzyła rany.
class WoundedModel extends Node3D:
	var opened: Array = []
	func vein_points() -> Dictionary:
		return {"maw": global_position}
	func take_vein_opened() -> Array:
		var out := opened
		opened = []
		return out

## Zapisuje wywołania RPC bossa zamiast je wysyłać.
class RpcSpy extends MultiplayerAPIExtension:
	var calls: Array = []

	func _rpc(_peer: int, _object: Object, method: StringName, args: Array) -> Error:
		calls.append([method, args])
		return OK

func _fx_slabs(fx: Node3D, kind: String) -> Array:
	return (fx._slab as Array).filter(func(s: Dictionary) -> bool: return s["on"] and s["kind"] == kind)

## Efekty walki na prawdziwym stanie bossa (bez okna): co i gdzie widać, i czy restart sprząta.
func _effects() -> void:
	_calm()
	boss.set_physics_process(false)
	var calm0: bool = Settings.reduce_fx
	var home := player.global_position
	var clip := Vector2(level.arena_rect.position.x, level.arena_rect.end.x)
	var fx: Node3D = VeinFx.new()
	main.add_child(fx)
	fx.setup(boss, 1)
	var run := func(n: int) -> void:
		for i in n:
			fx.sync(1.0 / 60.0, null, clip)
	var lit := func() -> Array:
		return (fx._marks as Dictionary).keys().filter(func(k: String) -> bool: return (fx._marks[k]["node"] as Node3D).visible)
	Settings.reduce_fx = false
	boss._sim_t += 1.0
	_net_move(boss.State.AWAKE, boss.Move.UP)
	run.call(2)

	# macka: znacznik kończy się tam, gdzie serwer przestaje trafiać
	boss.face = 1.0
	boss._face_vis = 1.0
	_net_wind(boss.Atk.LASH, boss.Move.UP)
	run.call(20)
	var mat: ShaderMaterial = fx._marks["lash"]["mat"]
	var span: Vector2 = (mat.get_shader_parameter("span") as Vector2) / VeinFx.PX
	var high: float = float(mat.get_shader_parameter("high")) / VeinFx.PX
	var wrong: Array[String] = []
	for c: Array in [[Vector2(span.y - 1.0, 0.0), true], [Vector2(span.y + 1.0, 0.0), false], [Vector2(20.0, 1.0 - high), true], [Vector2(20.0, -1.0 - high), false]]:
		player.global_position = boss.global_position + (c[0] as Vector2)
		if boss._players_in_reach(boss.LASH_SLACK).has(player) != bool(c[1]):
			wrong.append(str(c[0]))
	player.global_position = home
	check("efekty: znacznik macki pokrywa się ze strefą serwera (%.0f…%.0f px, do %.0f px w górę; niezgodne %s)" % [span.x, span.y, high, str(wrong)],
		wrong.is_empty() and is_equal_approx(span.x, -boss.LASH_BACK) and lit.call() == ["lash"])
	var beat: float = mat.get_shader_parameter("calm")
	Settings.reduce_fx = true
	run.call(1)
	check("efekty: „Reduce Effects” wyłącza pulsowanie znaczników", is_zero_approx(beat) and is_equal_approx(float(mat.get_shader_parameter("calm")), 1.0))
	Settings.reduce_fx = false
	boss._event("lash_go", 1.0, boss._step + 1)
	run.call(1)
	var flash: float = mat.get_shader_parameter("flash")
	boss._strike_t = 1.0
	run.call(30)
	check("efekty: cios rozbłyska od razu ze zdarzeniem (%.2f), potem strefa gaśnie %s" % [flash, str(lit.call())], flash > 0.9 and (lit.call() as Array).is_empty())

	# fala: czoło tam, gdzie liczy je serwer
	boss._event("sweep_go", 0.0, boss._step + 1)
	boss._wave_t = 0.3
	run.call(1)
	var front: float = float((fx._wave_mat as ShaderMaterial).get_shader_parameter("front")) / VeinFx.PX
	check("efekty: czoło fali w miejscu ciosu (%.1f px, serwer %.1f)" % [front, 24.0 + 0.3 * boss.SWEEP_SPEED], fx._wave.visible and absf(front - 24.0 - 0.3 * boss.SWEEP_SPEED) < 0.1)
	boss._wave_t = -1.0
	run.call(30)

	# …i kończy się tam, gdzie serwer przestaje trafiać; przy otwartej bramie także w przedsionku
	clip = Vector2(-INF, INF)
	_net_wind(boss.Atk.SWEEP, boss.Move.UP)
	run.call(20)
	span = ((fx._marks["sweep"]["mat"] as ShaderMaterial).get_shader_parameter("span") as Vector2) / VeinFx.PX
	wrong.clear()
	var hp1: int = player.hp
	for c: Array in [[span.x + 1.0, true], [span.x - 1.0, false], [span.y - 1.0, true], [span.y + 1.0, false]]:
		player.global_position = boss.global_position + Vector2(float(c[0]), 0.0)
		boss._wave_r = 24.0
		boss._wave_hit.clear()
		while boss._wave_r >= 0.0:
			boss._tick_wave(1.0 / float(Engine.physics_ticks_per_second))
		if boss._wave_hit.has(player.name) != bool(c[1]):
			wrong.append("%.0f" % float(c[0]))
	player.global_position = home
	player.hp = hp1
	player._invuln = 0.0
	check("efekty: pas fali kończy się tam, gdzie serwer przestaje trafiać (%.1f…%.1f px; niezgodne %s)" % [span.x, span.y, str(wrong)], wrong.is_empty() and span.y > boss.SWEEP_RANGE)
	var shut: bool = level.vein_gate_closed
	level.vein_gate_closed = true
	var closed: Vector2 = VeinFx.hall_clip(level)
	level.vein_gate_closed = false
	var open: Vector2 = VeinFx.hall_clip(level)
	level.vein_gate_closed = shut
	check("efekty: brama zamknięta tnie falę na ścianie hali, otwarta puszcza ją do przedsionka (%s, %s)" % [str(closed), str(open)],
		closed == Vector2(level.arena_rect.position.x, level.arena_rect.end.x) and open.x == -INF and open.y == level.arena_rect.end.x)
	clip = closed
	_net_wind(0, boss.Move.UP)
	run.call(30)

	# smuga za szponem trwa tyle samo przy każdej liczbie klatek
	var ages: Array[float] = []
	for hz: float in [60.0, 144.0, 240.0]:
		(fx._trail_pts["r"] as Array).clear()
		var claw := {"atk": boss.Atk.LASH, "atk_side": 1.0, "strike_side": 1.0, "face": 1.0, "windup_left": 0.1, "strike_t": INF, "attack_action": ""}
		for i in int(0.4 * hz):
			var tip := Vector3(float(i) / hz * 20.0, 2.0, 0.5)
			fx._tick_claws(1.0 / hz, claw, {"claw_r": tip, "wrist_r": tip + Vector3(0.0, -0.6, 0.0), "claw_l": tip, "wrist_l": tip})
		ages.append(float(fx._trail_pts["r"][0][2]))
	fx._trail_pts["r"].clear()
	check("efekty: smuga za szponem tak samo długa przy 60, 144 i 240 kl./s (%s s)" % str(ages.map(func(a: float) -> String: return "%.3f" % a)),
		ages.min() >= 0.10 and ages.max() <= VeinFx.TRAIL_AGE + 0.001)

	# wynurzenie u klienta: zdarzenie przed `_sync`, który dopiero przynosi miejsce
	_net_wind(0, boss.Move.TRAVEL)
	run.call(5)
	boss._event("emerge_warn", 1.2, boss._step + 1)
	run.call(2)
	var early := _fx_slabs(fx, "emerge").size()
	var glow: bool = fx._light.visible
	var at: Vector2 = boss.global_position + Vector2(90.0, 0.0)
	boss.emerge_mark = at
	run.call(3)
	var lamp: float = fx._light.global_position.x / VeinFx.PX - at.x
	var slabs := _fx_slabs(fx, "emerge")
	var off := 0.0
	for s: Dictionary in slabs:
		off = maxf(off, absf((s["at"] as Vector3).x / VeinFx.PX - at.x))
	check("efekty: podłoga pęka dopiero w znanym miejscu (przed `_sync` %d płyt, światło %s; potem %d płyt do %.0f px i światło %.0f px od gardzieli)" % [early, str(glow), slabs.size(), off, lamp],
		early == 0 and not glow and fx._light.visible and absf(lamp) < 1.0 and slabs.size() == VeinFx.EMERGE_SLABS and off <= boss.EMERGE_R)

	# krew z ran zmiany fazy: jedna struga z każdej rany nad podłogą, a z ran pod nią (faza zmieniona strzałem w garb) żadna
	var was: Node = Vfx.view3d
	var burst := BurstSpy.new()
	var body := WoundedModel.new()
	main.add_child(burst)
	main.add_child(body)
	var feet: Vector3 = fx.position
	body.opened = [[feet + Vector3(0.0, 2.4, 0.4), Vector3.BACK], [feet + Vector3(0.6, 1.2, 0.4), Vector3.RIGHT], [feet + Vector3(0.0, -0.7, 0.4), Vector3.UP]]
	Vfx.view3d = burst
	fx.sync(1.0 / 60.0, body, clip)
	var spilled := burst.at.duplicate()
	fx.sync(1.0 / 60.0, body, clip)
	Vfx.view3d = was
	check("efekty: nowe rany krwawią raz i tylko nad podłogą (%d strugi z 3 ran, potem %d)" % [spilled.size(), burst.at.size() - spilled.size()],
		spilled.size() == 2 and burst.at.size() == 2 and spilled.all(func(p: Vector2) -> bool: return p.y < boss.global_position.y and p.distance_to(boss.global_position) < 40.0))
	burst.queue_free()
	body.queue_free()

	# restart misji w tej chwili: uśpiona bez resztek, a następne wynurzenie pęka od nowa
	boss.state = boss.State.DORMANT
	run.call(1)
	var left := _fx_slabs(fx, "emerge").size() + _fx_slabs(fx, "trail").size() + int(fx._slabs.multimesh.visible_instance_count) + (lit.call() as Array).size()
	var dark: bool = not fx.visible and not fx._light.visible and not fx._maw.visible and not fx._wave.visible and not fx._trail.visible
	boss.state = boss.State.AWAKE
	run.call(1)
	check("efekty: restart gasi wszystko (zostało %d), a następna zapowiedź pęka od nowa (%d płyt)" % [left, _fx_slabs(fx, "emerge").size()],
		left == 0 and dark and fx.visible and _fx_slabs(fx, "emerge").size() == VeinFx.EMERGE_SLABS)
	boss.emerge_mark = Vector2.INF
	boss.move = boss.Move.UP
	run.call(200)
	check("efekty: wyrzucone płyty zapadają się i znikają (%d)" % int(fx._slabs.multimesh.visible_instance_count), int(fx._slabs.multimesh.visible_instance_count) == 0)
	fx.queue_free()
	var warm := VeinFx.warm_nodes(1)
	var full := warm.size() == 4
	for n in warm:
		var mesh: Mesh = (n as MeshInstance3D).mesh if n is MeshInstance3D else (n as MultiMeshInstance3D).multimesh.mesh
		full = full and mesh != null and mesh.get_surface_count() > 0
		n.free()
	check("efekty: rozgrzewka potoków karty obejmuje wszystkie cztery materiały", full)
	Settings.reduce_fx = calm0
	_net_move(boss.State.AWAKE, boss.Move.UP)
	boss._reset_view_clock()
	boss.set_physics_process(true)
	await _ticks(2)
	_calm()
	boss._up_t = 0.0
	boss._burst_n = 0

# ---------------------------------------------------------------- Etap 5 AAA: dźwięki

func _loop_on() -> bool:
	return Audio._pos_loops.has(boss._travel_loop_id())

## Klient: sam `_sync`, bez symulacji serwera.
func _net_move(st: int, mv: int, hp := 500.0, step := -1) -> void:
	boss._sync(st, hp, boss.max_hp, 0, false, false, 1, 0, Vector2.INF, boss.global_position, mv, 1.0 if mv == int(boss.Move.TRAVEL) else 0.0,
		Vector2.INF, 0.0, false, -1.0, false, 0.0, 0, Vector2.ZERO, PackedFloat32Array(), step if step >= 0 else int(boss._step))

## Grający głos rodziny `fam` (bez wyciszanych przez `fade_voices`) albo null.
func _voice(fam: String) -> AudioStreamPlayer2D:
	for p: AudioStreamPlayer2D in Audio._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam and not p.has_meta("fade"):
			return p
	return null

## Czy trafienie zagrało ryk bólu. Odstęp samego odtwarzacza (czas rzeczywisty) pomijamy: liczy się decyzja `boss.gd`.
func _hurt_heard(open: bool) -> bool:
	for p: AudioStreamPlayer2D in Audio._pos_pool:
		if p.get_meta("fam", "") == "zyla_hurt":
			p.stop()
	Audio._last_ms.erase("zyla_hurt")
	_dealt(open)
	return _voice("zyla_hurt") != null

func _sounds() -> void:
	_calm()
	boss.set_physics_process(false)
	await get_tree().create_timer(1.3, true, true).timeout      # ten sam napis najwyżej co 1,2 s
	var caps: Array[String] = []
	var on_cap := func(text: String, _pos: Vector2, _prio: int) -> void: caps.append(text)
	Audio.caption.connect(on_cap)
	var listener: Vector2 = Audio._listener_pos
	Audio._listener_pos = boss.global_position
	var burrow: String = Audio.Manifest.CAPTIONS["zyla_travel_loop"][0]

	# pętla drążenia: serwer (`_set_move`), klient (`_sync`, zdarzenia), śmierć; restart sprawdza `_checkpoint_restart`
	boss._set_move(boss.Move.TRAVEL, 1.0)
	var on_srv := _loop_on()
	await _ticks(1)
	Audio._last_caption.clear()                                 # bez blokady powtórek napis co klatkę wyszedłby na jaw
	Audio._listener_pos = boss.global_position
	await _ticks(3)
	check("dźwięk: jeden napis drążenia na przejście (%d)" % caps.count(burrow), caps.count(burrow) == 1)
	boss._set_move(boss.Move.EMERGE, 1.0)
	check("dźwięk: pętla drążenia gra w przejściu i milknie przy zapowiedzi wynurzenia (serwer)", on_srv and not _loop_on())
	boss._set_move(boss.Move.UP, 0.0)
	_net_move(boss.State.AWAKE, boss.Move.TRAVEL)
	var on_cli := _loop_on()
	_net_move(boss.State.AWAKE, boss.Move.UP)
	var off_cli := not _loop_on()
	_net_move(boss.State.AWAKE, boss.Move.TRAVEL)
	var again := _loop_on()
	_net_move(boss.State.DEAD, boss.Move.TRAVEL, 0.0)
	check("dźwięk: pętla drążenia u klienta idzie za `_sync` (przejście %s, góra %s, śmierć pod podłogą gasi od razu %s)" % [
		str(on_cli), str(off_cli), str(again and not _loop_on())], on_cli and off_cli and again and not _loop_on())
	_net_move(boss.State.AWAKE, boss.Move.TRAVEL)
	again = _loop_on()
	boss._event("emerge_warn", 1.0, boss._step + 1)
	check("dźwięk: zapowiedź wynurzenia szybsza od `_sync` też gasi pętlę u klienta", again and not _loop_on())
	_net_move(boss.State.AWAKE, boss.Move.TRAVEL, 500.0, boss._step - 1)
	var held: bool = not _loop_on() and int(boss.move) == int(boss.Move.EMERGE)
	_net_move(boss.State.AWAKE, boss.Move.TRAVEL, 500.0, boss._step + 1)
	check("sieć: `_sync` spóźniony za zapowiedzią wynurzenia nie włącza pętli drążenia (%s), następne przejście tak (%s)" % [str(held), str(_loop_on())],
		held and _loop_on())
	boss._event("death", 0.0, boss._step + 1)
	_net_move(boss.State.AWAKE, boss.Move.TRAVEL, 500.0, boss._step - 1)
	check("sieć: `_sync` spóźniony za zdarzeniem śmierci nie budzi zwłok ani pętli drążenia (stan %d)" % int(boss.state),
		int(boss.state) == int(boss.State.DEAD) and not boss.visible and not _loop_on())
	_net_move(boss.State.AWAKE, boss.Move.UP)
	await _ticks(2)

	# zapowiedź dźwiękowa kończy się z ciosem na każdej trudności, bez obrotu i z pełnym obrotem
	var level0: int = Difficulty.level
	var late := 0.0
	var gap := 0.0
	var waits := 0
	var under := 0
	var wins: Array[float] = []
	for d in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		Difficulty.level = d
		for w in [["zyla_lash_windup", boss.Atk.LASH, boss.LASH_WINDUP], ["zyla_spit_windup", boss.Atk.SPIT, boss.SPIT_WINDUP],
				["zyla_sweep_windup", boss.Atk.SWEEP, boss.SWEEP_WINDUP], ["zyla_emerge_warn", -1, boss.EMERGE_T]]:
			for i in 4:                                          # strona celu × oba warianty (`Audio.pick` daje je na zmianę)
				boss.face = -1.0
				var win: float = float(w[2]) * Difficulty.m("boss_cd")
				if int(w[1]) >= 0:
					boss._begin(int(w[1]), float(w[2]), boss.global_position + Vector2(-52.0 if i < 2 else 52.0, 0.0))
					win = boss._atk_t
				else:
					boss._warn_snd(w[0], 2, 0.0, win)
				wins.append(win)
				var start := 0.0
				if boss._warn_key != "":
					start = boss._warn_t
					waits += 1
					under += int(_voice("zyla_growl") != null and _voice(w[0]) == null)
					boss._tick_warn(start + 0.001)
				var p := _voice(w[0])
				var end: float = start + p.stream.get_length() / p.pitch_scale if p != null else INF
				late = maxf(late, end - win)
				gap = maxf(gap, win - end)
				boss._stop_warn()
	check("dźwięk: zapowiedź kończy się z ciosem na każdej trudności, także z obrotem (okna %.2f–%.2f s, najwyżej %.0f ms po, %.0f ms przed)" % [
		wins.min(), wins.max(), late * 1000.0, gap * 1000.0], late <= 0.06 and gap <= boss.WARN_GAP + 0.001)
	check("dźwięk: przy długim oknie zapowiedź czeka na swój moment, a do tej chwili gra pomruk (%d z %d)" % [under, waits], waits > 0 and under == waits)
	Difficulty.level = Difficulty.Level.HARD
	boss.face = -1.0
	boss._begin(boss.Atk.LASH, boss.LASH_WINDUP, boss.global_position + Vector2(-52.0, 0.0))
	var played: float = _voice("zyla_lash_windup").pitch_scale if _voice("zyla_lash_windup") != null else 0.0
	check("dźwięk: zapowiedź macki na HARD gra szybciej, do krótszego okna (tempo %.2f)" % played, played > 1.1 and played <= boss.WARN_PITCH_MAX + 0.001)

	# atak przerwany: zapowiedź milknie, a czekająca już nie rusza
	boss._event("blinded", 0.0, boss._step)
	var cut := _voice("zyla_lash_windup") == null
	Difficulty.level = Difficulty.Level.EASY
	boss.face = -1.0
	caps.clear()
	Audio._last_caption.clear()
	boss._begin(boss.Atk.SPIT, boss.SPIT_WINDUP, boss.global_position + Vector2(52.0, 0.0))
	var waited: bool = boss._warn_key != "" and _voice("zyla_growl") != null
	var shown: Array[String] = caps.duplicate()
	boss._event("sink", 0.0, boss._step)
	cut = cut and boss._warn_key == "" and _voice("zyla_growl") == null
	await _wait(0.8)
	check("dźwięk: oślepienie i zanurzenie uciszają zapowiedź przerwanego ataku (grająca i czekająca)", cut and waited and _voice("zyla_spit_windup") == null)
	# restart misji u klienta (samo `_clear_brood` i `_sync`) i zmiana mapy: czekająca zapowiedź nie rusza, grająca milknie
	var silent := func() -> bool: return boss._warn_key == "" and _voice("zyla_growl") == null and _voice("zyla_spit_windup") == null
	var arm := func() -> bool:
		_net_move(boss.State.AWAKE, boss.Move.UP)
		boss.face = -1.0
		boss._begin(boss.Atk.SPIT, boss.SPIT_WINDUP, boss.global_position + Vector2(52.0, 0.0))
		return boss._warn_key != "" and _voice("zyla_growl") != null
	var armed: bool = arm.call()
	boss._clear_brood()
	var by_clear: bool = silent.call()
	armed = arm.call() and armed
	_net_move(boss.State.DORMANT, boss.Move.UP)
	var by_sync: bool = silent.call()
	armed = arm.call() and armed
	boss.state = boss.State.DORMANT
	boss._tick_warn(9.0)
	var asleep := _voice("zyla_spit_windup") == null
	armed = arm.call() and armed
	boss._exit_tree()
	check("dźwięk: restart u klienta i zmiana mapy uciszają zapowiedź (zdarzenie %s, `_sync` %s, uśpiona %s, zmiana mapy %s)" % [str(by_clear), str(by_sync),
		str(asleep), str(silent.call())], armed and by_clear and by_sync and asleep and silent.call())
	_net_move(boss.State.AWAKE, boss.Move.UP)
	check("napisy: zapowiedź z podkładem daje jeden napis, od razu %s" % str(shown), shown.size() == 1 and shown[0] == String(Audio.Manifest.CAPTIONS["zyla_spit_windup"][0]))
	Audio.caption.disconnect(on_cap)
	Difficulty.level = level0
	boss.spit_mark = Vector2.INF
	_calm()

	# ryk bólu: tylko w miękkie, z odstępem, pod prawdziwym krzykiem fazy cicho
	Audio._listener_pos = boss.global_position
	var hp0: float = boss.hp
	boss.phase = 1
	boss.hp = boss.max_hp * 0.9                                 # daleko od progu fazy, żeby jej krzyk nie uciszył ryku
	boss._sim_t += 10.0
	var first := _hurt_heard(true)
	boss._sim_t += boss.HURT_SND_GAP - 0.05
	var soon := _hurt_heard(true)
	boss._sim_t += 0.1
	var later := _hurt_heard(true)
	boss._sim_t += 5.0
	var armor := _hurt_heard(false)
	check("dźwięk: ryk bólu po trafieniu w miękkie, najwyżej co %.2f s, nigdy w pancerz (%s %s %s %s)" % [boss.HURT_SND_GAP, str(first), str(soon),
		str(later), str(armor)], first and not soon and later and not armor)
	boss.hp = boss.max_hp * 0.66 + 0.5
	boss._sim_t += 10.0
	_dealt(true)                                               # prawdziwy próg fazy 2; fazę 3 sprawdza `_phase3_release`
	var scream: bool = int(boss.phase) == 2 and _voice("zyla_phase2") != null
	boss.hp = boss.max_hp * 0.6
	boss._sim_t += 1.8
	var quiet := not _hurt_heard(true)
	boss._sim_t += 0.2
	check("dźwięk: ryk bólu milczy pod krzykiem fazy 2 i wraca po nim (krzyk %s, cisza %s)" % [str(scream), str(quiet)],
		scream and quiet and _hurt_heard(true))
	boss.phase = 1
	boss.enraged = false
	boss.hp = hp0
	boss.maw_open = false
	Audio._listener_pos = listener
	boss.set_physics_process(true)
	await _ticks(2)
	_calm()
	boss._up_t = 0.0
	boss._burst_n = 0

# ---------------------------------------------------------------- E1: punkt kontrolny

func _checkpoint_restart() -> void:
	var mission: Node = main.mission
	var during: Node = level.get_node_or_null(_killed_during)
	if during != null:
		during.take_bullet(during.global_position + Vector2(-10, 0), 9999.0)
	await _ticks(3)
	var att: int = mission.attempts
	boss._travel_from = boss.position              # wipe w trakcie przejścia pod podłogą: restart musi zgasić pętlę drążenia
	boss._travel_to = boss.position
	boss._travel_dur = 30.0
	boss._set_move(boss.Move.TRAVEL, 30.0)
	var burrowing := _loop_on()
	main._solo_falls = 1                          # sam bez bota: pierwszy upadek byłby wykrwawieniem, a test chce wipe'u
	for c in main.get_node("Players").get_children():
		c.deliver_hit(99, c.global_position, "test")
	await _wait(main.WIPE_DELAY + 0.6)
	check("wipe w hali: restart od punktu kontrolnego (próba %d → %d)" % [att, mission.attempts], mission.attempts == att + 1
		and mission.phase == Mission.Phase.BOSS)
	check("dźwięk: restart w trakcie przejścia gasi pętlę drążenia", burrowing and not _loop_on())
	check("gracz w przedsionku (%.0f px od punktu), brama otwarta" % player.global_position.distance_to(level.vein_checkpoint(0)),
		player.global_position.distance_to(level.vein_checkpoint(0)) < 24.0 and not bool(level.vein_gate_closed) and not _gate_blocks())
	check("Żyła znów czeka na wejście, Stalker wolny", int(boss.state) == 0 and bool(boss.waiting) and not NoiseMgr.stalker_hold)
	var before: Node = level.get_node_or_null(_killed_before)
	during = level.get_node_or_null(_killed_during)
	check("zabity przed walką (%s) nie wstał, zabity w walce (%s) wstał" % [_killed_before, _killed_during],
		before != null and before.get("alive") == false and during != null and during.get("alive") == true)
	await get_tree().create_timer(player.ARENA_CAM_T + 0.2).timeout
	check("poza halą kamera wraca do gracza (zoom %.2f)" % player._camera.zoom.x, not player.arena_cam_on()
		and is_equal_approx(player._camera.zoom.x, Settings.cam_zoom()))
	_place(player, level.vein_entry(0) + Vector2(48, 0))
	await _ticks(4)
	check("ponowne wejście: walka i brama od nowa", int(boss.state) == 1 and bool(level.vein_gate_closed) and NoiseMgr.stalker_hold)
	check("po restarcie Żyła znów nad środkową gardzielą, wynurzona (x %.0f)" % boss.global_position.x,
		boss.global_position.distance_to(boss._home) < 1.0 and is_zero_approx(float(boss.sink)) and int(boss.move) != int(boss.Move.TRAVEL))

# ---------------------------------------------------------------- E1: faza 3 i śmierć

func _phase3_release() -> void:
	boss.hp = boss.max_hp * 0.34
	boss.phase = 2
	boss.maw_open = true
	boss.take_bullet(boss.global_position + Vector2(-40, -20), boss.max_hp * 0.02)
	await _ticks(3)
	check("krzyk fazy 3 otwiera bramę i wypuszcza Stalkera", int(boss.phase) == 3 and not bool(level.vein_gate_closed)
		and not NoiseMgr.stalker_hold)
	Audio._listener_pos = boss.global_position
	var quiet := not _hurt_heard(true)
	boss._sim_t += 3.1
	check("dźwięk: ryk bólu milczy pod krzykiem fazy 3 i wraca po nim (cisza %s)" % str(quiet), quiet and _hurt_heard(true))
	check("przy otwartej bramie wykrwawiony znów wstaje w przedsionku", player._spawn_point.distance_to(level.vein_checkpoint(0)) < 2.0)

func _death() -> void:
	var mission: Node = main.mission
	boss._travel_from = boss.position              # zabita w oświetlony garb: najtrudniejszy przypadek, bo model jest wtedy pod podłogą
	boss._travel_to = boss.position
	boss._travel_dur = 30.0
	boss.sink = 1.0
	boss._set_move(boss.Move.TRAVEL, 30.0)
	await _wait(0.4)
	var deep: float = boss.view_info()["sink"]
	boss._set_hump(true)
	var aim: Vector2 = boss.global_position + Vector2(90.0, 0.0)
	boss.spit_mark = boss._floor_below(aim)
	boss._launch_spit(aim)                           # kula w locie w chwili śmierci
	boss.take_bullet(boss.global_position + Vector2(-20, 0), 1.0e9)
	var kept: bool = boss.spit_mark.is_finite() and not boss._spits.is_empty()
	await _ticks(5)
	await _wait(0.6)
	check("zabita w przejściu wypływa spod podłogi (zanurzenie %.2f → %.2f)" % [deep, boss.view_info()["sink"]],
		int(boss.state) == int(boss.State.DEAD) and deep > 0.99 and is_zero_approx(float(boss.view_info()["sink"])))
	await _wait(1.0)
	check("znacznik plucia zostaje dla botów, aż kula zabitej Żyły spadnie (%s), potem znika" % str(kept), kept and boss._spits.is_empty() and not boss.spit_mark.is_finite())
	check("Żyła martwa → ekstrakcja, brama otwarta", mission.phase == Mission.Phase.EXTRACT and not bool(level.vein_gate_closed))
	await get_tree().create_timer(player.ARENA_CAM_T + 0.2).timeout
	check("po walce kamera wraca do gracza", not player.arena_cam_on())
