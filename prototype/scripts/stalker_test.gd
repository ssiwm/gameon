extends Node
## Test headless Stalkera (REVIEW_PLAN.md R1): mierzy trzy zachowania, które GDD §8.5 opisuje regułami.
##
##   godot --headless --path . -- --host --stalkertest --autoquit=60
##
## 1. Ostrzał: trafienia go spowalniają, ale nie zatrzymują — przy trafieniu co 0,6 s dochodzi do strzelca i zamachuje się.
## 2. Teren: na zwykłym gruncie, w wodzie i w błocie biegnący gracz jest szybszy od Stalkera.
## 3. Po ciosie: o ile się cofa i po jakim czasie zamachuje się znowu (pomiar, bez progu — pytanie do playtestu).
## 4. Bot: zapowiedź zamachu wystarcza mu na odskok — nie stoi w zasięgu ciosu jak cel (GDD §16.3 „reaguje na stalkera”).
## 5. Wypad (GATE0_PLAN.md E1 S1): krok poza zasięg w ostatniej chwili już nie ratuje, ucieczka z początku zapowiedzi tak;
##    trafienie zabiera serca wg trudności (S3).
## 6. Q przerywa zapowiedź (S2): udane Q odwołuje cios, gracz cały, licznik `baits`; „zwietrzałe” Q nie przerywa.
## 7. Bot z Q (S6): Stalker zapowiada cios w człowieka obok bota, drużyna ma 2 ładunki — bot przesterowuje i cios przepada.
## 8. Stan i liczniki (STALKER_PLAN.md ST0): przez cały test stan zgadza się z ruchem w każdej klatce (stoi w zapowiedzi, zatrzymaniu,
##    cofnięciu i nasłuchu; w polowaniu, czatowaniu i wspinaczce nie szybciej niż pozwala stan), `hit_seq` rośnie o 1 na kulę,
##    `bait_seq` z każdym przerwaniem, `lit_seq` raz na oświetlenie (miganie snopem w LIT_GAP s się nie liczy).
## 9. Kontrakt widoku pod ogniem (ST1): kula zwraca materiał mazi (`Arsenal.Mat.GOO`), `view_info` ma `hit_seq` / `hit_at` / `hit_from`
##    i `slow` (bit 9 `state_bits`) — spowolnienie trwa HIT_SLOW_TIME s po ostatniej kuli, potem znika z kontraktu i z bitów.
##
## Mapa 1.3 (ma Stalkera, długi pas wody i błoto). Zwykli wrogowie i gniazda są usuwani, bot i Dyrektor grozy stoją —
## każdy obcy hałas zmieniłby cel Stalkera. Wynik: linie [STALKER-TEST] i kod wyjścia (0 = OK) — nadaje się do CI.

const Weather := preload("res://scripts/weather.gd")
const Stalker := preload("res://scripts/stalker.gd")
const HIT_EVERY := 0.6                ## s między trafieniami w pomiarze ostrzału (rytm spokojnego ognia z P-83)
const HIT_NOISE := 0.5                ## Uwaga jednego takiego strzału (zimna lufa P-83)
const FIRE_TIME := 12.0
const FIRE_DIST := 200.0              ## px między Stalkerem a strzelcem na starcie
const CONTROL_TIME := 2.0

var main: Node2D
var level: Node2D
var player: CharacterBody2D
var stalker: CharacterBody2D
var failed := 0
var total := 0
## Monitor stanu (ST0): próbka na początku każdej klatki fizyki (przed ruchem testu i Stalkera). `_placed` rośnie, gdy test sam przestawia
## Stalkera (teleport, sen) — wtedy para klatek nie jest porównywana.
var _placed := 0
var _watch := {"st": -1, "pos": Vector2.ZERO, "placed": -1, "bait": -1, "frames": 0, "bad": 0, "first": "", "hist": {}}

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[STALKER-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func info(label: String) -> void:
	print("[STALKER-TEST] INFO  %s" % label)

func run(m: Node2D) -> void:
	main = m
	level = m.level
	await get_tree().create_timer(1.0).timeout
	player = m.get_node("Players").get_node_or_null("1")
	stalker = level.get_node_or_null("Stalker")
	check("mapa ma Stalkera i gracza", stalker != null and player != null)
	if stalker == null or player == null:
		_finish()
		return
	_isolate()
	get_tree().physics_frame.connect(_watch_state)
	await get_tree().create_timer(0.3).timeout
	await _weather_hunt()
	var ground := _longest_run(["dirt", "concrete"])
	check("pas zwykłego gruntu do pomiarów (%d kafli)" % int(ground.get("len", 0)), int(ground.get("len", 0)) >= 16)
	if int(ground.get("len", 0)) >= 16:
		await _measure_fire(ground)
		await _measure_after_hit(ground)
		await _measure_lunge(ground)
		await _measure_bait(ground)
		await _measure_bot_bait(ground)
		await _measure_bot_dodge(ground)
		await _measure_lit(ground)
	await _measure_terrain(ground)
	get_tree().physics_frame.disconnect(_watch_state)
	info("klatki wg stanu: %s" % str(_watch["hist"]))
	check("stan zgodny z ruchem w każdej klatce (%d klatek, naruszeń %d%s)" % [int(_watch["frames"]), int(_watch["bad"]),
		(", pierwsze: " + String(_watch["first"])) if int(_watch["bad"]) > 0 else ""], int(_watch["bad"]) == 0 and int(_watch["frames"]) > 600)
	_finish()

## Para kolejnych klatek fizyki w tym samym stanie (bez ingerencji testu): zapowiedź, zatrzymanie, cofnięcie, nasłuch i sen — Stalker stoi;
## polowanie, barykada, czatowanie i wspinaczka — droga najwyżej tyle, ile daje prędkość stanu. Do tego `winding` tylko w zapowiedzi i cel
## wzroku tylko u obudzonego.
func _watch_state() -> void:
	if not is_instance_valid(stalker):
		return
	var w := _watch
	var s: int = stalker.st
	var pos: Vector2 = stalker.global_position
	w["frames"] = int(w["frames"]) + 1
	var hist: Dictionary = w["hist"]
	hist[Stalker.ST_NAMES[s]] = int(hist.get(Stalker.ST_NAMES[s], 0)) + 1
	if int(w["st"]) == s and int(w["placed"]) == _placed and int(w["bait"]) == int(stalker.bait_seq):
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		var m := Difficulty.m("stalker_speed")
		var limit := 0.01
		match s:
			Stalker.St.HUNT, Stalker.St.SMASH:
				limit += Stalker.HUNT_SPEED * m * dt
			Stalker.St.LURK:
				limit += Stalker.LURK_SPEED * m * dt
			Stalker.St.CLIMB:
				limit += Stalker.CLIMB_SPEED * dt
		var d := pos.distance_to(w["pos"])
		var why := ""
		if d > limit:
			why = "%s: %.2f px na klatkę (limit %.2f)" % [Stalker.ST_NAMES[s], d, limit]
		elif (s == Stalker.St.WINDUP) != bool(stalker.winding):
			why = "%s przy winding = %s" % [Stalker.ST_NAMES[s], stalker.winding]
		elif (s == Stalker.St.DORMANT) != (float(stalker.look.z) < 0.5):
			why = "%s z celem wzroku %s" % [Stalker.ST_NAMES[s], str(stalker.look)]
		if why != "":
			w["bad"] = int(w["bad"]) + 1
			if String(w["first"]) == "":
				w["first"] = "klatka %d — %s" % [int(w["frames"]), why]
	w["st"] = s
	w["pos"] = pos
	w["placed"] = _placed
	w["bait"] = int(stalker.bait_seq)

func _finish() -> void:
	print("[STALKER-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

# ---------------------------------------------------------------- przygotowanie sceny

## Zostają tylko gracz i Stalker: reszta świata nie hałasuje i nie wchodzi w zasięg ciosu.
func _isolate() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e != stalker:
			e.queue_free()
	for p in get_tree().get_nodes_in_group("players"):
		if p != player:
			p.set_physics_process(false)
			p.set_process(false)
			p.global_position = Vector2(-4000, -4000)
	Director.set_process(false)

## Najdłuższy poziomy pas kafli o podanych powierzchniach z trzema wolnymi kaflami nad sobą.
## Zwraca {len, a, b}: liczba kafli oraz pozycje stóp na lewym i prawym końcu (świat), albo {} gdy takiego pasa nie ma.
func _longest_run(surfaces: Array) -> Dictionary:
	var rows: Array = level._map
	var best := {}
	for r in range(3, rows.size()):
		var c := 0
		var width := (rows[r] as String).length()
		while c < width:
			if not _walkable(c, r, surfaces):
				c += 1
				continue
			var s := c
			while c < width and _walkable(c, r, surfaces):
				c += 1
			if c - s > int(best.get("len", 0)):
				var t := float(level.TILE)
				best = {"len": c - s, "a": level.to_global(Vector2(s * t + t * 0.5, r * t)), "b": level.to_global(Vector2((c - 1) * t + t * 0.5, r * t))}
	return best

func _walkable(c: int, r: int, surfaces: Array) -> bool:
	if not level._is_solid(c, r) or not level.KINDS.has(level._ch(c, r)) or int(level.KINDS[level._ch(c, r)][2]) != 0:
		return false                     # przegrody (`q`, `%`, `+`) i okna (`|`) są bryłą, ale nie podłogą z tabeli KINDS
	var surf := String(level.KINDS[level._ch(c, r)][1])
	if not surfaces.has(surf if surf != "" else "dirt"):
		return false
	for up in range(1, 4):
		if level._is_solid(c, r - up):
			return false
	return true

func _place_player(pos: Vector2) -> void:
	if player.dead:
		player._do_revive()                            # cios za 2 serca (E1 S3) potrafi położyć gracza w poprzednim pomiarze
	player.global_position = pos
	player.velocity = Vector2.ZERO

## Stalker w `pos`, bez rozpędu, zamachu i przerw — jak tuż po przebudzeniu.
func _place_stalker(pos: Vector2) -> void:
	_placed += 1
	stalker.global_position = pos
	stalker._attack_timer = 0.0
	stalker._hesitate = 0.0
	stalker._stagger_t = 0.0
	stalker._slow = 0.0
	stalker._stagger_cd = 0.0
	stalker._retreat_timer = 0.0
	stalker._listen = 0.0
	stalker._windup = 0.0
	stalker._windup_target = null
	stalker.winding = false
	stalker._arrived = false
	stalker._path_goal = Vector2.INF

## Budzi Stalkera hałasem w `target` (Uwaga 95: faza polowania, pełna prędkość).
func _weather_hunt() -> void:
	var saved := Weather.current
	var hud := main.get_node("UI/HUD")
	for fog in [false, true]:
		_sleep()
		Weather.current = "fog" if fog else "clear"
		var wake := 50.0 if fog else 60.0
		var sleep_at := 20.0 if fog else 30.0
		for point in [[wake - 1.0, false], [wake + 2.0, true], [sleep_at + 2.0, true], [sleep_at, false]]:
			NoiseMgr.level = point[0]
			await _frames(0.1)
			check("pogoda %s, Uwaga %.0f, pościg %s" % [Weather.current, point[0], point[1]],
				NoiseMgr.hunting() == point[1] and (hud._noise_state.text == "HUNTED") == point[1])
		var marks: Array = hud._noise_bar.ticks
		check("progi wskaźnika zgodne z pogodą " + Weather.current,
			is_equal_approx(marks[0][0], sleep_at / 100.0) and is_equal_approx(marks[2][0], wake / 100.0))
	Weather.current = saved
	_sleep()

func _wake(target: Vector2) -> void:
	NoiseMgr.level = 20.0
	NoiseMgr.add_noise(75.0, target)

func _sleep() -> void:
	_placed += 1
	NoiseMgr.level = 0.0
	NoiseMgr.lure_left = 0.0                         # wabik z pomiaru 6 nie może trzymać Stalkera w następnych
	NoiseMgr._q_log.clear()
	NoiseMgr.overcharge_charges = 2
	NoiseMgr.stalker_awake = false
	stalker.awake = false

func _frames(seconds: float, each := Callable()) -> void:
	var t := 0.0
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	while t < seconds and is_inside_tree():
		await get_tree().physics_frame
		t += dt
		if each.is_valid():
			each.call(t, dt)

# ---------------------------------------------------------------- 1. ostrzał

func _measure_fire(ground: Dictionary) -> void:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(24, 0)
	var p0 := s0 + Vector2(FIRE_DIST, 0)
	# bez trafień: punkt odniesienia
	_place_player(p0)
	_place_stalker(s0)
	_wake(p0)
	await _frames(CONTROL_TIME)
	var free_px := stalker.global_position.distance_to(s0)
	check("bez trafień Stalker idzie do źródła hałasu (%.0f px w %.0f s)" % [free_px, CONTROL_TIME], free_px > 100.0)
	# z trafieniem co HIT_EVERY s
	_sleep()
	await _frames(0.2)
	_place_player(p0)
	_place_stalker(s0)
	_wake(p0)
	player.hp = 6                                     # serca ponad MAX_HP (apteczki, STACK_HP): dwa ciosy po 2 serca (E1 S3) nie kładą gracza
	var hp0: int = player.hp
	var noise0 := NoiseMgr.level
	var seq0: int = stalker.hit_seq
	var st := {"next": 0.0, "windups": 0, "was": false, "hits": 0}
	await _frames(FIRE_TIME, func(t: float, _dt: float) -> void:
		if t >= float(st["next"]):
			st["next"] = float(st["next"]) + HIT_EVERY
			st["hits"] = int(st["hits"]) + 1
			var res: Dictionary = stalker.take_hit({"amount": 11.0, "pos": stalker.global_position + Vector2(0, -30), "dir": Vector2.LEFT, "w": 2, "shooter": 1})
			if not st.has("mat"):
				st["mat"] = int(res.get("mat", -1))
			NoiseMgr.add_noise(HIT_NOISE, p0)
		if stalker.winding and not bool(st["was"]):
			st["windups"] = int(st["windups"]) + 1
		st["was"] = stalker.winding)
	var fire_px := stalker.global_position.distance_to(s0)
	check("ostrzał co %.1f s przez %.0f s nie zatrzymuje Stalkera: przeszedł %.0f px z %.0f, zamachów %d, gracz stracił %d HP, Uwaga %.0f -> %.0f" % [
		HIT_EVERY, FIRE_TIME, fire_px, FIRE_DIST, int(st["windups"]), hp0 - int(player.hp), noise0, NoiseMgr.level],
		fire_px >= FIRE_DIST * 0.75 and int(st["windups"]) >= 1)
	check("hit_seq rośnie o 1 na kulę (%d kul, +%d), ostatnia: %s px od stóp, ze strony %+d" % [int(st["hits"]), int(stalker.hit_seq) - seq0,
		str(stalker.hit_at), int(stalker.hit_from)], int(stalker.hit_seq) - seq0 == int(st["hits"]) and int(stalker.hit_from) == 1 \
		and is_equal_approx(float(stalker.hit_at.y), -30.0))
	var vi: Dictionary = stalker.view_info()
	check("kontrakt widoku pod ogniem (ST1): slow %s, bit 9 %s, hit_seq %s = %d, maź %s" % [str(vi.get("slow")), str(stalker.state_bits() & 512 != 0),
		str(vi.get("hit_seq")), int(stalker.hit_seq), str(int(st.get("mat", -1)) == Arsenal.Mat.GOO)],
		bool(vi.get("slow", false)) and stalker.state_bits() & 512 != 0 and int(vi.get("hit_seq", -1)) == int(stalker.hit_seq) and vi.has("hit_at") \
		and vi.has("hit_from") and int(st.get("mat", -1)) == Arsenal.Mat.GOO)
	await _frames(Stalker.HIT_SLOW_TIME + 0.1)
	check("spowolnienie znika %.1f s po ostatniej kuli (slow %s, bit 9 %s)" % [Stalker.HIT_SLOW_TIME, str(stalker.view_info().get("slow")), str(stalker.state_bits() & 512 != 0)],
		not bool(stalker.view_info().get("slow", true)) and stalker.state_bits() & 512 == 0)
	_sleep()
	await _frames(0.2)

# ---------------------------------------------------------------- 2. teren

func _measure_terrain(ground: Dictionary) -> void:
	var rows := [["grunt", ground]]
	for surf in ["water", "mud"]:
		var run := _longest_run([surf])
		if int(run.get("len", 0)) >= 5:
			rows.append([surf, run])
		else:
			info("teren %s: brak pasa do pomiaru na tej mapie" % surf)
	for row in rows:
		var name: String = row[0]
		var run: Dictionary = row[1]
		var a: Vector2 = (run["a"] as Vector2) + Vector2(4, 0)
		var b: Vector2 = (run["b"] as Vector2) - Vector2(4, 0)
		var span := minf(a.distance_to(b), 220.0)
		# Stalker: stała prędkość, więc droga / czas
		_place_player(Vector2(-3000, -3000))
		player.set_physics_process(false)
		_place_stalker(a)
		_wake(a + Vector2(span, 0))
		var ts := maxf(0.4, (span - 8.0) / 110.0)
		await _frames(ts)
		var vs := stalker.global_position.distance_to(a) / ts
		_sleep()
		_place_stalker(Vector2(-6000, -6000))
		# gracz: prędkość szczytowa biegu po tym samym pasie
		player.set_physics_process(true)
		_place_player(a)
		await _frames(0.3)
		var peak := [0.0]
		Input.action_press("move_right")
		await _frames(maxf(0.6, span / 60.0), func(_t: float, _dt: float) -> void:
			if player.global_position.x < b.x:
				peak[0] = maxf(float(peak[0]), absf(player.velocity.x)))
		Input.action_release("move_right")
		check("teren %s: gracz %.0f px/s szybszy od Stalkera %.0f px/s (pas %.0f px)" % [name, float(peak[0]), vs, span], float(peak[0]) > vs + 1.0)
		_sleep()
		await _frames(0.2)

# ---------------------------------------------------------------- 3. po ciosie

func _measure_after_hit(ground: Dictionary) -> void:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(60, 0)
	var p0 := s0 + Vector2(10, 0)
	_place_player(p0)
	await _frames(0.3)
	player.hp = player.max_hp()
	_place_stalker(s0)
	_wake(p0)
	var st := {"hp": int(player.hp), "hit_t": -1.0, "retreat": 0.0, "gap": 0.0, "next_t": -1.0, "was": false, "prev": s0}
	await _frames(8.0, func(t: float, _dt: float) -> void:
		if float(st["hit_t"]) < 0.0 and int(player.hp) < int(st["hp"]):
			st["hit_t"] = t
			st["retreat"] = stalker.global_position.distance_to(st["prev"])
			st["gap"] = stalker.global_position.distance_to(player.global_position)
		elif float(st["hit_t"]) >= 0.0 and float(st["next_t"]) < 0.0 and stalker.winding and not bool(st["was"]):
			st["next_t"] = t
		st["was"] = stalker.winding
		st["prev"] = stalker.global_position)
	check("Stalker stojący przy graczu zadaje cios", float(st["hit_t"]) >= 0.0)
	if float(st["hit_t"]) >= 0.0:
		info("po ciosie: cofnięcie %.0f px, odstęp od gracza %.0f px, następny zamach po %s" % [
			float(st["retreat"]), float(st["gap"]), ("%.1f s" % (float(st["next_t"]) - float(st["hit_t"]))) if float(st["next_t"]) >= 0.0 else "ponad %.0f s" % (8.0 - float(st["hit_t"]))])
	_sleep()
	await _frames(0.2)

# ---------------------------------------------------------------- 5. wypad i obrażenia (GATE0_PLAN.md E1 S1, S3)

## Zapowiedź w gracza stojącego tuż przy Stalkerze; tuż przed ciosem gracz „robi krok” na `step_to` px od Stalkera.
## Zwraca {hit, hp_lost, lunge} — o ile Stalker doskoczył w ciosie.
func _strike_at(ground: Dictionary, step_to: float, step_left := 0.08) -> Dictionary:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(60, 0)
	_place_player(s0 + Vector2(10, 0))
	await _frames(0.2)
	player.hp = player.max_hp()
	player._invuln = 0.0
	_place_stalker(s0)
	_wake(s0 + Vector2(10, 0))
	var st := {"hp": int(player.hp), "stepped": false, "from": Vector2.ZERO, "lunge": 0.0, "done": false}
	await _frames(2.0, func(_t: float, _dt: float) -> void:
		if bool(st["done"]):
			return
		if stalker.winding and not bool(st["stepped"]) and float(stalker._windup) <= step_left:
			st["stepped"] = true
			st["from"] = stalker.global_position
			_place_player(stalker.global_position + Vector2(step_to, 0))
		elif bool(st["stepped"]) and not stalker.winding:
			st["done"] = true
			st["lunge"] = absf(stalker.global_position.x - (st["from"] as Vector2).x))
	_sleep()
	await _frames(0.2)
	return {"hit": int(player.hp) < int(st["hp"]), "hp_lost": int(st["hp"]) - int(player.hp), "lunge": float(st["lunge"]), "stepped": bool(st["stepped"])}

func _measure_lunge(ground: Dictionary) -> void:
	var reach: float = stalker.REACH_STAND + stalker.REACH_SLACK
	var late: Dictionary = await _strike_at(ground, reach + stalker.LUNGE - 6.0)
	check("wypad: krok na %.0f px w ostatniej chwili nie ratuje (bez wypadu zasięg %.0f px) — doskok %.0f px, trafiony %s" % [
		reach + stalker.LUNGE - 6.0, reach, float(late["lunge"]), late["hit"]], bool(late["stepped"]) and bool(late["hit"]))
	check("trafienie Stalkera na NORMAL zabiera %d serca (stracił %d)" % [stalker.hit_damage(), int(late["hp_lost"])],
		stalker.hit_damage() == 2 and int(late["hp_lost"]) == 2)
	var early: Dictionary = await _strike_at(ground, reach + stalker.LUNGE + 14.0)
	check("wypad: ucieczka na %.0f px chybia (trafiony %s)" % [reach + stalker.LUNGE + 14.0, early["hit"]], bool(early["stepped"]) and not bool(early["hit"]))
	var lvl := Difficulty.level
	var dmg := []
	for l in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
		Difficulty.level = l
		dmg.append(stalker.hit_damage())
	Difficulty.level = lvl
	check("serca za trafienie wg trudności EASY / NORMAL / HARD = %s" % str(dmg), dmg == [1, 2, 3])

# ---------------------------------------------------------------- 6. Q przerywa zapowiedź (S2)

## Zapowiedź w gracza; w jej połowie Q daleko od Stalkera. `stale` — drugie Q w tym samym miejscu (zwietrzałe) nie przerywa.
func _bait_once(ground: Dictionary, q_at: Vector2) -> Dictionary:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(60, 0)
	_place_player(s0 + Vector2(10, 0))
	await _frames(0.2)
	player.hp = player.max_hp()
	player._invuln = 0.0
	_place_stalker(s0)
	_wake(s0 + Vector2(10, 0))
	var baits0: int = stalker.baits
	var seq0: int = stalker.bait_seq
	var st := {"hp": int(player.hp), "q": false, "winding_after": true, "ok": false}
	await _frames(2.0, func(_t: float, _dt: float) -> void:
		if stalker.winding and not bool(st["q"]) and float(stalker._windup) <= float(stalker._windup_duration) * 0.5:
			st["q"] = true
			st["ok"] = NoiseMgr.use_overcharge(q_at, player)
			st["winding_after"] = stalker.winding)
	var out := {"q": bool(st["q"]) and bool(st["ok"]), "cancelled": not bool(st["winding_after"]), "hit": int(player.hp) < int(st["hp"]),
		"baits": int(stalker.baits) - baits0, "bait_seq": int(stalker.bait_seq) - seq0, "lure": NoiseMgr.lure_left}
	return out

func _measure_bait(ground: Dictionary) -> void:
	var far: Vector2 = (ground["b"] as Vector2)
	var r: Dictionary = await _bait_once(ground, far)
	check("Q w połowie zapowiedzi przerywa cios: przerwany %s, gracz trafiony %s, licznik +%d, wabik %.0f s" % [
		r["cancelled"], r["hit"], int(r["baits"]), float(r["lure"])], bool(r["q"]) and bool(r["cancelled"]) and not bool(r["hit"]) and int(r["baits"]) == 1)
	NoiseMgr.lure_left = 0.0                          # drugie Q w tym samym miejscu — zwietrzałe (`_q_log` zostaje)
	NoiseMgr.overcharge_charges = 2
	var s: Dictionary = await _bait_once(ground, far)
	check("„zwietrzałe” Q nie przerywa ciosu: przerwany %s, trafiony %s" % [s["cancelled"], s["hit"]], bool(s["q"]) and not bool(s["cancelled"]) and bool(s["hit"]))
	check("bait_seq dla widoku: +%d przy przerwaniu, +%d przy zwietrzałym Q" % [int(r["bait_seq"]), int(s["bait_seq"])], int(r["bait_seq"]) == 1 and int(s["bait_seq"]) == 0)
	_sleep()
	await _frames(0.2)

# ---------------------------------------------------------------- 7. bot z Q (S6)

func _measure_bot_bait(ground: Dictionary) -> void:
	var bot: CharacterBody2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			bot = p
	if bot == null:
		check("bot w drużynie do testu Q", false)
		return
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(60, 0)
	_place_player(s0 + Vector2(10, 0))
	await _frames(0.2)
	player.hp = player.max_hp()
	player._invuln = 0.0
	bot.global_position = s0 + Vector2(10.0 + player.BOT_BAIT_PX * 0.5, 0)
	bot.velocity = Vector2.ZERO
	bot.set_physics_process(true)
	bot.set_process(true)
	NoiseMgr.overcharge_charges = 2
	var charges0 := NoiseMgr.overcharge_charges
	_place_stalker(s0)
	_wake(s0 + Vector2(10, 0))
	var baits0: int = stalker.baits
	var hp0: int = player.hp
	await _frames(1.5)
	check("bot przesterowuje, gdy Stalker zapowiada cios w człowieka obok: przerwane %d, ładunki %d → %d, gracz stracił %d" % [
		int(stalker.baits) - baits0, charges0, NoiseMgr.overcharge_charges, hp0 - int(player.hp)],
		int(stalker.baits) - baits0 >= 1 and NoiseMgr.overcharge_charges < charges0 and int(player.hp) == hp0)
	bot.set_physics_process(false)
	bot.set_process(false)
	bot.global_position = Vector2(-4000, -4000)
	_sleep()
	await _frames(0.2)

# ---------------------------------------------------------------- 8. światło: `lit_seq` (ST0.2)

## Czatuje 110 px od gracza (Stalker trzymany w miejscu, żeby nie doszedł do gracza w czasie pomiaru). Latarka na niego: jedno `lit_seq`
## na ciągłe świecenie i cel na świecącym; mignięcie (zgaszenie i zapalenie w LIT_GAP s) się nie liczy, światło po dłuższej przerwie — tak.
func _measure_lit(ground: Dictionary) -> void:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(150, 0)
	var p0 := s0 + Vector2(-110, 0)
	player.set_physics_process(false)
	_place_player(p0)
	_place_stalker(s0)
	_wake(s0)
	await _frames(0.3)
	var hold := func(_t: float, _dt: float) -> void:
		NoiseMgr.level = 40.0                                 # czatowanie, nie zaśnie
		if stalker.global_position.distance_to(s0) > 0.01:
			_placed += 1
			stalker.global_position = s0
	await _frames(0.3, hold)
	var lit0: int = stalker.lit_seq
	player.aim_dir = (s0 + Vector2(0, -20) - (p0 + Vector2(0, -9))).normalized()
	player.flashlight = true
	stalker._lit_cd = 0.0
	await _frames(0.8, hold)
	var once: int = int(stalker.lit_seq) - lit0
	var toward: bool = stalker.target_pos.distance_to(p0) < 4.0
	player.flashlight = false
	await _frames(0.35, hold)
	player.flashlight = true                                  # mignięcie: 1,15 s od pierwszego zdarzenia (< LIT_GAP)
	await _frames(0.6, hold)
	var blink: int = int(stalker.lit_seq) - lit0
	player.flashlight = false
	await _frames(0.35, hold)
	player.flashlight = true                                  # 2,1 s od pierwszego: nowe oświetlenie
	await _frames(0.5, hold)
	var again: int = int(stalker.lit_seq) - lit0
	check("lit_seq: ciągłe światło +%d (cel na świecącym %s), mignięcie +%d, po przerwie +%d" % [once, toward, blink, again],
		once == 1 and toward and blink == 1 and again == 2)
	player.flashlight = false
	player.set_physics_process(true)
	_sleep()
	await _frames(0.2)

# ---------------------------------------------------------------- 4. bot kontra zamach

## Bot stoi przy dowódcy (tak w grze pada najczęściej), a Stalker podchodzi do niego od zewnętrznej strony i zaczyna zamach
## na bota. Bot ma odskoczyć w czasie zapowiedzi (0,55 s) — wcześniej unik pomijał Stalkera i bot stał jak cel.
func _measure_bot_dodge(ground: Dictionary) -> void:
	var bot: CharacterBody2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			bot = p
	check("bot w drużynie do testu uniku", bot != null)
	if bot == null:
		return
	var p0: Vector2 = (ground["a"] as Vector2) + Vector2(110, 0)
	_place_player(p0)
	player.hp = player.max_hp() - 1                   # ranny dowódca: bot chce go leczyć apteczką i stoi — zapowiedź ciosu ma to przerwać
	bot.global_position = p0
	bot.velocity = Vector2.ZERO
	bot.hp = bot.max_hp()
	bot.set_physics_process(true)
	bot.set_process(true)
	await _frames(0.5)                                 # bot wybiera miejsce przy dowódcy — stawiamy go tam, żeby stał (bez marszu po grafie)
	bot.global_position = Vector2(bot._bot_target_pos.x, p0.y)
	bot.velocity = Vector2.ZERO
	await _frames(0.5)
	var side := signf(bot.global_position.x - player.global_position.x)
	if side == 0.0:
		side = 1.0
	_place_stalker(bot.global_position + Vector2(side * 10.0, 0))
	_wake(bot.global_position)
	var st := {"hp": int(bot.hp), "swings": 0, "was": false}
	await _frames(4.0, func(_t: float, _dt: float) -> void:
		if stalker.winding and not bool(st["was"]) and stalker._windup_target == bot:
			st["swings"] = int(st["swings"]) + 1
		st["was"] = stalker.winding)
	check("bot odskakuje przed zamachem Stalkera: zamachów na bota %d, bot stracił %d HP" % [int(st["swings"]), int(st["hp"]) - int(bot.hp)],
		int(st["swings"]) >= 1 and int(bot.hp) == int(st["hp"]))
	bot.set_physics_process(false)
	bot.set_process(false)
	bot.global_position = Vector2(-4000, -4000)
	player.hp = player.max_hp()
	_sleep()
	await _frames(0.2)
