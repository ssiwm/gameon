extends Node
## Test headless Stalkera (REVIEW_PLAN.md R1): mierzy trzy zachowania, które GDD §8.5 opisuje regułami.
##
##   godot --headless --path . -- --host --stalkertest --autoquit=300 [--stalkeronly=hits|edges|lairs|arc]
##
## `--stalkeronly`: tylko jedna część — punkty 1–9, 10, 11 albo 12.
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
##    Schylenie (ST4.1): pod litą skałą 48 px strefa trafień sięga stropu, pod kratą i w otwartym miejscu całego modelu, a pod niższą
##    skałą schodzi najwyżej o DUCK.
## 10. Krawędzie grafu (ST2c, stalker_climb.gd): po jednej każdego rodzaju ruchu z tej mapy — czas równy długości / 60 px/s i koniec dokładnie
##    w celu; nowy cel odwołuje ją, póki stoi na podłożu startu, a po oderwaniu dochodzi do końca; seria strzałów z przesuwającym się celem
##    nie trzyma go na rancie; kula w locie zatrzymuje dopiero po lądowaniu, a na podporze od razu; cios nie zaczyna się w trakcie ruchu;
##    zaśnięcie w powietrzu odstawia go na cel. Strażnik z punktu 8 porównuje każdą klatkę wspinaczki z torem i czasem modelu.
## 11. Kryjówki (ST2b, stalker_lair.gd): dla wielu losowych ustawień 1–3 ludzi punkt wyjścia nigdy nie jest w kadrze ani bliżej niż 300 px,
##    a ściana bliżej niż 120 px; pobudka w grze zaczyna się tam, a ze ściany — po ≥ 1,0 s, w których nic nie widać; w fazie niepokoju śpiący
##    przenosi się z kadru; w odejściu ani jednej zapowiedzi obok gracza, sen dopiero poza kadrem albo w murze, a hałas zawraca go z miejsca;
##    śpiącego nie dotykają kule. Punkty 1–10 mierzą go z `lair_on = false`: budzi się i zasypia tam, gdzie stoi.
## 12. Łuk spotkania (ST3): dwa pełne trafienia śrutem rzucają go na kolana, a potem przez COWER_IMMUNE s ogień już nie; każda broń poza cichą
##    kuszą robi to celnym ogniem w 0,2–1,2 s, a jeden pocisk nigdy; pełny kubełek nie przerywa zapowiedzi; okno reakcji na cios na trzech trudnościach (prawdziwy gracz biegnie po r s); w uciekającego biegiem nie zamachuje się wcale;
##    po cichu obwąchuje człowieka w ciemności i idzie dalej, a w świetle (własna latarka, snop kolegi) bije; dwa pudła kończą spotkanie:
##    odchodzi, hałas < 90 go nie zawraca ani nie budzi, a po odpoczynku znów tak; nasłuch 4 s, potem te same miejsca szukania bez względu na
##    to, gdzie stoi gracz, i odejście, z którego zawraca go dopiero nowy hałas.
##
## Mapa 1.3 (ma Stalkera, długi pas wody i błoto). Zwykli wrogowie i gniazda są usuwani, bot i Dyrektor grozy stoją —
## każdy obcy hałas zmieniłby cel Stalkera. Wynik: linie [STALKER-TEST] i kod wyjścia (0 = OK) — nadaje się do CI.

const Weather := preload("res://scripts/weather.gd")
const Stalker := preload("res://scripts/stalker.gd")
const Climb := preload("res://scripts/stalker_climb.gd")
const Lair := preload("res://scripts/stalker_lair.gd")
const Nav := preload("res://scripts/nav.gd")
const Surfaces := preload("res://scripts/surfaces.gd")
const Guns := preload("res://scripts/weapons.gd")           ## nie „Weapons”: testy dziedziczące po tym skrypcie mają własną stałą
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
var _watch := {"st": -1, "pos": Vector2.ZERO, "placed": -1, "bait": -1, "edge_n": -1, "edge_u": 0.0, "frames": 0, "bad": 0, "first": "", "hist": {}}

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
	stalker.lair_on = false
	get_tree().physics_frame.connect(_watch_state)
	await get_tree().create_timer(0.3).timeout
	var ground := _longest_run(["dirt", "concrete"])
	check("pas zwykłego gruntu do pomiarów (%d kafli)" % int(ground.get("len", 0)), int(ground.get("len", 0)) >= 16)
	if int(ground.get("len", 0)) >= 16:
		var only := ""
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--stalkeronly="):
				only = a.trim_prefix("--stalkeronly=")
		if only in ["", "hits"]:
			await _weather_hunt()
			await _measure_fire(ground)
			await _measure_after_hit(ground)
			await _measure_lunge(ground)
			await _measure_bait(ground)
			await _measure_bot_bait(ground)
			await _measure_bot_dodge(ground)
			await _measure_lit(ground)
			await _measure_duck(ground)
			await _measure_terrain(ground)
		if only in ["", "edges"]:
			await _measure_edges()
		if only in ["", "lairs"]:
			await _measure_lairs()
		if only in ["", "arc"]:
			await _measure_arc(ground)
	get_tree().physics_frame.disconnect(_watch_state)
	info("klatki wg stanu: %s" % str(_watch["hist"]))
	check("stan zgodny z ruchem w każdej klatce (%d klatek, naruszeń %d%s)" % [int(_watch["frames"]), int(_watch["bad"]),
		(", pierwsze: " + String(_watch["first"])) if int(_watch["bad"]) > 0 else ""], int(_watch["bad"]) == 0 and int(_watch["frames"]) > 600)
	_finish()

## Para kolejnych klatek fizyki w tym samym stanie (bez ingerencji testu): zapowiedź, zatrzymanie, cofnięcie, nasłuch i sen — Stalker stoi;
## polowanie, barykada i czatowanie — droga najwyżej tyle, ile daje prędkość stanu; wspinaczka — miejsce dokładnie z toru krawędzi
## (stalker_climb.gd `Plan.at`), a postęp najwyżej CLIMB_SPEED (w locie równo tyle). Wyjście ze ściany to taki sam tor, odejście — tor albo marsz
## tempem czatowania. Śpiący przenosi się tylko między kryjówkami, w fazie niepokoju. Do tego `winding` tylko w zapowiedzi i cel wzroku
## tylko u obudzonego.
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
			Stalker.St.LURK, Stalker.St.WITHDRAW, Stalker.St.SEARCH:
				limit += Stalker.LURK_SPEED * m * dt
			Stalker.St.DORMANT:
				limit = INF if stalker.lair_on and NoiseMgr.level >= NoiseMgr.UNEASY_THRESHOLD - 1.0 else limit
		var d := pos.distance_to(w["pos"])
		var why := ""
		if s in [Stalker.St.CLIMB, Stalker.St.EMERGE] or (s == Stalker.St.WITHDRAW and stalker._edge != null):
			why = _edge_fault(pos, dt)
		elif d > limit:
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
	w["edge_n"] = int(stalker._edge_n) if stalker._edge != null else -1
	w["edge_u"] = float(stalker._edge_u)

## Klatka wspinaczki niezgodna z modelem krawędzi: miejsce poza torem, postęp za szybki albo (w locie) inny niż CLIMB_SPEED. "" = zgodna.
func _edge_fault(pos: Vector2, dt: float) -> String:
	var e: Climb.Plan = stalker._edge
	if e == null:
		return "climb bez krawędzi"
	var u: float = stalker._edge_u
	if pos.distance_to(e.at(u)) > 0.01:
		return "climb (%s): %.2f px poza torem" % [Climb.MOVE_NAMES[e.move], pos.distance_to(e.at(u))]
	if int(_watch["edge_n"]) != int(stalker._edge_n):
		return ""
	var u0: float = _watch["edge_u"]
	var v := (u - u0) * e.px / dt
	if v > Stalker.CLIMB_SPEED + 0.1 or (e.flying(u0) and v < Stalker.CLIMB_SPEED - 0.1):
		return "climb (%s): postęp %.1f px/s%s" % [Climb.MOVE_NAMES[e.move], v, " w locie" if e.flying(u0) else ""]
	return ""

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

## Miejsce dla stojącego Stalkera, nad którym jest [strop ze skały `rock` px, najbliższy pomost albo skała `any` px] wg warunku; INF — brak.
func _roof_spot(ok: Callable) -> Vector2:
	var t := float(level.TILE)
	for r in range(4, level._map.size()):
		for c in range(2, (level._map[r] as String).length() - 2):
			if not level._is_solid(c, r):
				continue
			var feet := Vector2(c * t + t * 0.5, r * t)
			var free := true
			for dc in [-1, 0, 1]:
				free = free and level._is_solid(c + dc, r) and not level._is_solid(c + dc, r - 1) and not level._is_solid(c + dc, r - 2)
				free = free and level.rock_headroom(feet.x + dc * t, feet.y, 90.0) == level.rock_headroom(feet.x, feet.y, 90.0)
			if free and ok.call(level.rock_headroom(feet.x, feet.y, 90.0), level.headroom(feet.x, feet.y, 90.0)):
				return level.to_global(feet)
	return Vector2.INF

func _hurt_height() -> float:
	return ((stalker.get_meta("hurt_shape") as CollisionShape2D).shape as RectangleShape2D).size.y

## ST4.1: strefa trafień schylonego (`_duck_tick`) na prawdziwej mapie.
func _measure_duck(ground: Dictionary) -> void:
	_sleep()
	_place_player(ground["a"])
	for case in [["pod skałą 48 px", func(rock: float, _any: float) -> bool: return rock == 48.0, 48.0],
			["pod kratą niższą niż on, skała wysoko", func(rock: float, any: float) -> bool: return rock >= 64.0 and any < 48.0, Stalker.HURT_H],
			["w otwartym miejscu", func(rock: float, any: float) -> bool: return rock >= 90.0 and any >= 90.0, Stalker.HURT_H],
			["pod skałą 32 px", func(rock: float, _any: float) -> bool: return rock == 32.0, Stalker.HURT_H - Stalker.DUCK]]:
		var at := _roof_spot(case[1])
		if not is_finite(at.x):
			info("schylenie: mapa nie ma miejsca „%s”" % case[0])
			continue
		_place_stalker(at)
		_wake(at + Vector2(4.0, 0.0))
		NoiseMgr.level = 95.0
		await _frames(0.2)
		var got := _hurt_height()
		check("schylenie: %s — strefa trafień %.1f px (ma być %.1f)" % [case[0], got, case[2]], stalker.awake and is_equal_approx(got, case[2]))
		_sleep()
		await _frames(0.1)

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
	stalker._slow = 0.0
	stalker._retreat_timer = 0.0
	stalker._listen = 0.0
	stalker._windup = 0.0
	stalker._windup_target = null
	stalker.winding = false
	stalker._arrived = false
	stalker._in_wall = 0
	stalker._forget_arc()
	stalker._drop_path()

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
	bot.global_position = s0 + Vector2(10.0 + player.brain.BOT_BAIT_PX * 0.5, 0)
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
	bot.global_position = Vector2(bot.brain._bot_target_pos.x, p0.y)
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

# ---------------------------------------------------------------- 10. krawędzie grafu (ST2c)

## Po jednej krawędzi na rodzaj ruchu (`Climb.Move` → `Plan`): rozmiar najczęstszy na tej mapie, droga z jej początku prowadzi prosto nią,
## a pod stopami nie ma wody ani błota (czas krawędzi liczy się wtedy przy pełnej prędkości wspinaczki).
func _pick_edges() -> Dictionary:
	var nav: AStar2D = level.nav
	var groups := {}
	for id in nav.get_point_ids():
		var from := nav.get_point_position(id)
		for nb in nav.get_point_connections(id):
			var kind: int = nav.edge_kind(id, nb)
			if kind == Nav.Edge.WALK:
				continue
			var to := nav.get_point_position(nb)
			var bits := Climb.scan(kind, from, to, Callable(level, "cell_shape"))
			var key := Vector4i(Climb.move_of(kind, from, to, bits), roundi(absf(to.x - from.x)), roundi(from.y - to.y), bits)
			if not groups.has(key):
				groups[key] = []
			(groups[key] as Array).append([kind, from, to, bits])
	var keys := groups.keys()
	keys.sort_custom(func(x: Vector4i, y: Vector4i) -> bool: return (groups[x] as Array).size() > (groups[y] as Array).size())
	var out := {}
	for key: Vector4i in keys:
		if out.has(key.x):
			continue
		for e: Array in groups[key]:
			var path: Array = nav.find_path(e[1], e[2])
			if path.size() != 2 or int(path[1].kind) != int(e[0]) or (path[1].pos as Vector2).distance_to(e[2]) > 0.5 \
					or float(Surfaces.of(level.surface_at(e[1]))["speed"]) < 1.0 or float(Surfaces.of(level.surface_at(e[2]))["speed"]) < 1.0:
				continue
			out[key.x] = Climb.plan(e[0], e[1], e[2], e[3])
			break
	return out

## Czeka klatki fizyki, aż `cond` będzie prawdą (najwyżej `limit` s); `each` co klatkę.
func _until(cond: Callable, limit: float, each := Callable()) -> bool:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var t := 0.0
	while t < limit and is_inside_tree():
		if bool(cond.call()):
			return true
		if each.is_valid():
			each.call()
		await get_tree().physics_frame
		t += dt
	return bool(cond.call())

## Stalker na początku krawędzi, obudzony hałasem na jej końcu; wraca, gdy krawędź się zaczęła.
func _on_edge(e: Climb.Plan) -> bool:
	_sleep()
	await _frames(0.05)
	_place_stalker(e.from)
	_wake(e.to)
	return await _until(func() -> bool: return stalker._edge != null, 0.3)

func _loud() -> void:
	NoiseMgr.level = 95.0

func _measure_edges() -> void:
	var edges := _pick_edges()
	var names := edges.keys().map(func(m: int) -> String: return Climb.MOVE_NAMES[m])
	check("rodzaje ruchu po krawędziach tej mapy: %s" % ", ".join(PackedStringArray(names)), edges.size() == Climb.EDGE_MOVES)
	player.set_physics_process(false)
	_place_player(Vector2(-3000, -3000))
	# czas i koniec każdej krawędzi; potem to samo z celem przestawianym co klatkę (seria strzałów)
	for mv: int in edges:
		var e: Climb.Plan = edges[mv]
		var want := int(round(e.sec * Engine.physics_ticks_per_second))
		var took := [0, 0]
		var ended := [Vector2.INF, Vector2.INF]
		for pass_i in 2:
			if not await _on_edge(e):
				continue
			var n: int = stalker._edge_n
			var st := {"frames": 1, "flip": false}
			var each := func() -> void:
				_loud()
				st["frames"] = int(st["frames"]) + 1
				if pass_i == 1:
					st["flip"] = not bool(st["flip"])
					NoiseMgr.add_noise(HIT_NOISE, e.to + Vector2(3.0 if bool(st["flip"]) else -3.0, 0.0))
			await _until(func() -> bool: return stalker._edge == null or int(stalker._edge_n) != n, e.sec + 1.0, each)
			took[pass_i] = int(st["frames"])
			ended[pass_i] = stalker.global_position
		check("krawędź %s (%.0f px w bok, %.0f w górę): %d klatek z %d, pod ostrzałem %d; koniec %.1f / %.1f px od celu" % [Climb.MOVE_NAMES[mv],
			absf(e.to.x - e.from.x), e.from.y - e.to.y, int(took[0]), want, int(took[1]), (ended[0] as Vector2).distance_to(e.to), (ended[1] as Vector2).distance_to(e.to)],
			absi(int(took[0]) - want) <= 1 and absi(int(took[1]) - want) <= 1 and (ended[0] as Vector2).distance_to(e.to) < 0.01 \
			and (ended[1] as Vector2).distance_to(e.to) < 0.01)
	await _measure_edge_cancel(edges)
	await _measure_edge_hits(edges)
	await _measure_edge_swing(edges)
	await _measure_edge_sleep(edges)
	_measure_edge_view(edges)
	player.set_physics_process(true)
	_sleep()
	await _frames(0.2)

## Nowy cel za plecami: przed oderwaniem krawędź przepada i Stalker zostaje na swoim podłożu, po oderwaniu dochodzi najpierw do jej końca.
func _measure_edge_cancel(edges: Dictionary) -> void:
	for mv: int in [Climb.Move.MANTLE, Climb.Move.LOWER]:
		var e: Climb.Plan = edges.get(mv)
		if e == null:
			continue
		var back := _walk_neighbour(e)
		if back == Vector2.INF:
			info("krawędź %s: brak miejsca za plecami do odwołania" % Climb.MOVE_NAMES[mv])
			continue
		await _on_edge(e)
		await _frames(0.05)
		var early: bool = stalker._edge != null and not stalker._edge.committed(stalker._edge_u)
		NoiseMgr.add_noise(HIT_NOISE, back)
		var off := [0.0]
		await _frames(0.4, func(_t: float, _dt: float) -> void:
			_loud()
			off[0] = maxf(off[0], absf(stalker.global_position.y - e.from.y)))
		var dropped: bool = stalker._edge == null and stalker.global_position.distance_to(back) < 1.0
		await _on_edge(e)
		var n: int = stalker._edge_n
		await _until(func() -> bool: return stalker._edge == null or stalker._edge.committed(stalker._edge_u), 2.0, _loud)
		NoiseMgr.add_noise(HIT_NOISE, back)
		var last := [Vector2.INF]
		await _until(func() -> bool: return stalker._edge == null or int(stalker._edge_n) != n, e.sec + 1.0, func() -> void: _loud())
		last[0] = stalker.global_position
		check("krawędź %s: nowy cel przed oderwaniem odwołuje ją (wcześnie %s, przepadła %s, w pionie %.1f px), po oderwaniu dochodzi do końca (%.1f px od celu)" % [
			Climb.MOVE_NAMES[mv], early, dropped, float(off[0]), (last[0] as Vector2).distance_to(e.to)],
			early and dropped and float(off[0]) < 0.5 and (last[0] as Vector2).distance_to(e.to) < 0.01)

## Klient na złym łączu (bez czekania, zegar liczony w pętli): co dziesiąta paczka ginie, część spóźnia się o 0,12 s, a znacznik czasu ma
## rozrzut ±8 ms. Postęp krawędzi nie może się cofnąć, krawędź pokazana do końca nie może wrócić, a obraz ma iść za serwerem.
func _measure_edge_view(edges: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var runs := 0
	var back := 0.0
	var again := 0
	var missed := 0
	var lag := 0.0
	for mv: int in edges:
		var e: Climb.Plan = edges[mv]
		for k in 12:
			runs += 1
			stalker._edge_n += 1
			stalker._edge_buf = []
			stalker._edge_show(0.0)
			var inbox: Array = []
			var send := -0.3
			var entries := 0
			var last: Climb.Plan = null
			var u := 0.0
			for f in range(-18, int((e.sec + 0.5) * 60.0)):
				var now := f / 60.0
				if now >= send:
					send += 0.05
					stalker._edge = e if now >= 0.0 and now < e.sec else null
					stalker._edge_u = clampf(now / e.sec, 0.0, 1.0)
					if rng.randf() > 0.1:
						inbox.append([now + 0.02 + (0.12 if rng.randf() < 0.15 else rng.randf() * 0.03), now + rng.randf_range(-0.008, 0.008), stalker.edge_pack()])
				while not inbox.is_empty() and float(inbox[0][0]) <= now:
					var got: Array = inbox.pop_front()
					stalker._edge_note(got[1], got[2])
				stalker._edge_show(now - 0.1)
				if stalker._edge_shown != null:
					if stalker._edge_shown != last:
						entries += 1
					elif stalker._edge_shown_u < u:
						back = maxf(back, (u - stalker._edge_shown_u) * e.sec)
					u = stalker._edge_shown_u
					lag = maxf(lag, absf(u * e.sec - (now - 0.1)))
				last = stalker._edge_shown
			again += maxi(entries - 1, 0)
			missed += 1 if entries == 0 else 0
	stalker._edge = null
	stalker._edge_u = 0.0
	stalker._edge_buf = []
	stalker._edge_show(NAN)
	check("krawędzie u klienta na złym łączu: %d przejść, cofnięcie %.3f s, powrotów po końcu %d, niepokazanych %d, najdalej od serwera %.2f s" % [runs, back, again, missed, lag],
		back == 0.0 and again == 0 and missed == 0 and lag <= 0.15)

## Sąsiedni kafel na poziomie startu, po stronie przeciwnej do ruchu.
func _walk_neighbour(e: Climb.Plan) -> Vector2:
	var nav: AStar2D = level.nav
	for side: float in [-e.dir, e.dir]:
		var at := e.from + Vector2(side * Climb.TILE, 0.0)
		var path: Array = nav.find_path(e.from, at)
		if path.size() == 2 and int(path[1].kind) == Nav.Edge.WALK and (path[1].pos as Vector2).distance_to(at) < 0.5:
			return at
	return Vector2.INF

## Pełny kubełek równowagi (ST3.5) w trakcie krawędzi: oderwany od podłoża kończy ruch i klęka dopiero u celu, a póki stoi na starcie — klęka od
## razu tam, gdzie stoi (także na dojściu po ziemi przed szerszą krawędzią, `Plan.x0`), i po chwili przechodzi krawędź od początku. Nigdy nie
## klęczy w powietrzu ani z dłońmi na rancie.
func _measure_edge_hits(edges: Dictionary) -> void:
	for row: Array in [[Climb.Move.LEAP, true], [Climb.Move.LOWER, true], [Climb.Move.MANTLE, true], [Climb.Move.MANTLE, false]]:
		var e: Climb.Plan = edges.get(row[0])
		if e == null:
			continue
		var off: bool = row[1]
		await _on_edge(e)
		if off:
			await _until(func() -> bool: return stalker._edge == null or stalker._edge.committed(stalker._edge_u), 3.0, _loud)
		else:
			await _frames(0.05)
		var started: bool = stalker._edge != null and stalker._edge.committed(stalker._edge_u) == off
		var n: int = stalker._edge_n
		_floor_hit()
		var st := {"wait": 0, "hang": 0}
		var each := func() -> void:
			_loud()
			st["wait"] = int(st["wait"]) + 1
			st["hang"] = int(st["hang"]) + int(stalker.st == Stalker.St.COWER and stalker._edge != null)
		await _until(func() -> bool: return stalker.st == Stalker.St.COWER, 2.0, each)
		var wait := int(st["wait"])
		var at: Vector2 = stalker.global_position
		var stands := e.to if off else e.from
		await _frames(Stalker.COWER_TIME - 0.1, func(_t: float, _dt: float) -> void: each.call())
		var still: bool = stalker.st == Stalker.St.COWER and stalker.global_position.distance_to(at) < 0.01
		await _until(func() -> bool: return stalker._edge == null and stalker.global_position.distance_to(e.to) < 0.01, e.sec + 2.0, _loud)
		check("pełny kubełek %s (%s): klęka po %d klatkach, %.1f px od %s, %.1f s bez ruchu %s, z krawędzią w toku %d klatek, kończy %.1f px od celu (krawędź %s)" % [
			"po oderwaniu" if off else "jeszcze na podłożu", Climb.MOVE_NAMES[row[0]], wait, at.distance_to(stands), "celu" if off else "startu",
			Stalker.COWER_TIME - 0.1, still, int(st["hang"]), stalker.global_position.distance_to(e.to), "ta sama" if int(stalker._edge_n) == n else "od nowa"],
			started and still and int(st["hang"]) == 0 and at.distance_to(stands) < (0.01 if off else 1.0 + e.x0) and absf(at.y - stands.y) < 0.01 \
			and (int(stalker._edge_n) == n) == off and (off or wait <= 2) \
			and stalker.global_position.distance_to(e.to) < 0.01)
		await _frames(0.05)

## Cios, który sam napełnia kubełek równowagi (wybuch granatu).
func _floor_hit() -> void:
	stalker.take_hit({"type": "blast", "amount": 60.0, "pos": stalker.global_position + Vector2(0, -30), "dir": Vector2.LEFT, "w": 2, "shooter": 1})

## Gracz stoi u celu krawędzi: przez cały właściwy ruch Stalker nie zaczyna ciosu, zaczyna dopiero na podłożu.
func _measure_edge_swing(edges: Dictionary) -> void:
	var e: Climb.Plan = edges.get(Climb.Move.THROUGH)
	if e == null:
		return
	_place_player(e.to)
	player.hp = player.max_hp()
	await _on_edge(e)
	var st := {"acting": 0, "bad": 0}
	var began := await _until(func() -> bool: return stalker.winding and (stalker._edge == null or not stalker._edge.acting(stalker._edge_u)), e.sec + 1.5, func() -> void:
		_loud()
		if stalker._edge != null and stalker._edge.acting(stalker._edge_u):
			st["acting"] = int(st["acting"]) + 1
			if stalker.winding:
				st["bad"] = int(st["bad"]) + 1)
	check("gracz u celu krawędzi: zapowiedzi w trakcie ruchu %d (%d klatek), po staniu na podłożu zaczyna cios %s, %.1f px od celu" % [
		int(st["bad"]), int(st["acting"]), began, stalker.global_position.distance_to(e.to)],
		int(st["bad"]) == 0 and int(st["acting"]) > 20 and began and stalker.global_position.distance_to(e.to) < 1.0)
	_sleep()
	_place_player(Vector2(-3000, -3000))
	await _frames(0.1)

## Zaśnięcie (Uwaga spadła, restart, hala Żyły) w powietrzu: stoi u celu krawędzi, a nie w locie; przed oderwaniem zostaje, gdzie stał.
func _measure_edge_sleep(edges: Dictionary) -> void:
	var e: Climb.Plan = edges.get(Climb.Move.LEAP)
	if e == null:
		return
	await _on_edge(e)
	await _until(func() -> bool: return stalker._edge == null or stalker._edge.flying(stalker._edge_u), 3.0, _loud)
	var mid: Vector2 = stalker.global_position
	_sleep()
	await _frames(0.05)
	var air_at: Vector2 = stalker.global_position
	await _on_edge(e)
	await _frames(0.05)
	_sleep()
	await _frames(0.05)
	var ground_y: float = stalker.global_position.y
	check("zaśnięcie w locie odstawia na cel (z %.0f px nad nim, %.1f px od celu), na rancie zostaje na podłożu (%.1f px w pionie)" % [e.to.y - mid.y,
		air_at.distance_to(e.to), ground_y - e.from.y], mid.distance_to(e.to) > 4.0 and air_at.distance_to(e.to) < 0.01 and absf(ground_y - e.from.y) < 0.01)

# ---------------------------------------------------------------- 11. kryjówki: wyjście i odejście (ST2b)

class Human extends Node2D:
	var is_bot := false
	var dead := false

const LAIR_CASES := 240                ## losowych ustawień ludzi na mapie
const LAIR_WAKES := 10                 ## pobudek w grze

func _measure_lairs() -> void:
	player.set_physics_process(false)
	player.hp = 6
	player._invuln = 1000.0                          # liczą się zapowiedzi, nie ciosy
	_sleep()
	stalker.lair_on = true
	await _frames(0.1)
	await _lair_choice()
	await _lair_wakes()
	await _lair_wall()
	await _lair_uneasy()
	await _lair_leave()
	_sleep()
	stalker.lair_on = false
	player._invuln = 0.0
	player.set_physics_process(true)
	await _frames(0.1)

## Węzły, do których Stalker dochodzi z legowiska: tam stawiamy ludzi.
func _lair_spots() -> Array:
	var nav: Nav = level.nav
	return Lair.flood(nav, [nav.nearest_id(stalker._home)], INF).keys()

## Wybór bez gry: 1–3 ludzi w losowych miejscach, śpiący w losowym miejscu (albo w ścianie). Reguły uczciwości i czas wyboru.
func _lair_choice() -> void:
	var nav: Nav = level.nav
	var spots := _lair_spots()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var hows := {}
	var bad: Array[String] = []
	var near := INF
	var wall_near := INF
	var slow := 0.0
	var exits := {}
	for i in LAIR_CASES:
		var team: Array = []
		var at: Vector2 = nav.get_point_position(spots[rng.randi() % spots.size()])
		for k in 1 + i % 3:
			var h := Human.new()
			h.global_position = at if k == 0 else nav.get_point_position(nav.get_closest_point(at + Vector2(rng.randf_range(-260.0, 260.0), 0.0)))
			team.append(h)
		var here: Vector2 = nav.get_point_position(spots[rng.randi() % spots.size()])
		var s := Lair.scene(level, team, at)
		var in_wall := Lair.wall_side(s, here) if i % 4 == 0 else 0
		var t0 := Time.get_ticks_usec()
		var w := Lair.wake(s, here, in_wall, stalker._home, -1.0 if i % 2 == 0 else 1.0)
		slow = maxf(slow, float(Time.get_ticks_usec() - t0) / 1000.0)
		var how := String(w["how"])
		hows[how] = int(hows.get(how, 0)) + 1
		var d := s.near(w["at"])
		if how == "wall":
			wall_near = minf(wall_near, d)
			if d < Lair.WALL_R or not Lair.wall_ok(s, w["at"], int(w["wall"])):
				bad.append("%s %s: %.0f px" % [how, w["at"], d])
		elif how != "dark":
			near = minf(near, d)
			if d < Lair.CLEAR_R or s.seen(w["at"]) or int(w["wall"]) != 0:
				bad.append("%s %s: %.0f px, w kadrze %s" % [how, w["at"], d, s.seen(w["at"])])
		var e := Lair.exit(s, at)                            # odchodzi sprzed samego gracza
		var out := String(e.get("how", "none"))
		exits[out] = int(exits.get(out, 0)) + 1
		if (out == "away" and s.seen(e["at"])) or (out == "wall" and not Lair.wall_ok(s, e["at"], int(e["wall"]))):
			bad.append("wyjście %s %s" % [out, e["at"]])
		for h: Human in team:
			h.free()
	check("kryjówka przy %d ustawieniach ludzi: %s, najbliżej %.0f px (ściana %.0f px), najdłuższy wybór %.1f ms; odejścia %s%s" % [LAIR_CASES, str(hows), near,
		wall_near, slow, str(exits), (", błędy: " + "; ".join(bad.slice(0, 3))) if not bad.is_empty() else ""],
		bad.is_empty() and not hows.has("dark") and not exits.has("none") and near >= Lair.CLEAR_R)

## Pobudka w grze: w pierwszej klatce jest poza kadrem, daleko, i poluje na hałas przy graczu.
func _lair_wakes() -> void:
	var nav: Nav = level.nav
	var spots := _lair_spots()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bad: Array[String] = []
	var near := INF
	var walls := 0
	for i in LAIR_WAKES:
		_sleep()
		_place_player(nav.get_point_position(spots[rng.randi() % spots.size()]))
		_place_stalker(player.global_position + Vector2(40.0, 0.0))                       # śpi obok gracza: do 1.7.899 wstawał w kadrze
		await _frames(0.05)
		_wake(player.global_position)
		await _until(func() -> bool: return stalker.awake, 0.2)
		var at: Vector2 = stalker.global_position
		var wall: bool = stalker._edge != null and stalker._edge.walled()
		walls += int(wall)
		near = minf(near, at.distance_to(player.global_position))
		var ok: bool = stalker.hunting() and (at.distance_to(player.global_position) >= Lair.WALL_R if wall
			else at.distance_to(player.global_position) >= Lair.CLEAR_R and not Lair.frame(player.global_position, level).has_point(at))
		if not ok:
			bad.append("gracz %s, on %s" % [player.global_position, at])
	check("pobudka obok gracza, %d razy: wychodzi poza kadrem (najbliżej %.0f px, ze ściany %d)%s" % [LAIR_WAKES, near, walls,
		(", błędy: " + "; ".join(bad.slice(0, 3))) if not bad.is_empty() else ""], bad.is_empty())

## Ściana przy podłodze, do której dochodzi, z miejscem dla gracza 130–260 px od niej na tym samym poziomie: {at, wall, player}.
func _lair_wall_site() -> Dictionary:
	var nav: Nav = level.nav
	var s := Lair.scene(level, [], stalker._home)
	for id: int in _lair_spots():
		var at := nav.get_point_position(id)
		var side := Lair.wall_side(s, at)
		if side == 0 or not Lair.wall_room(s, id, side):
			continue
		for px: float in [200.0, 160.0, 240.0]:
			var p := at - Vector2(px * float(side), 0.0)
			if nav.get_point_position(nav.get_closest_point(p)).distance_to(p) < 9.0 and not nav.find_path(at, p).is_empty():
				return {"at": at, "wall": side, "player": p}
	return {}

## Wyjście ze ściany na oczach gracza: OUT_WARN s bez ciała i oczu, potem wychodzi i staje przed ścianą; pełny kubełek w trakcie rzuca go na kolana
## dopiero po wyjściu.
func _lair_wall() -> void:
	var site := _lair_wall_site()
	check("mapa ma ścianę do wyjścia przy graczu", not site.is_empty())
	if site.is_empty():
		return
	_sleep()
	_place_player(site["player"])
	_place_stalker(site["at"])
	stalker._in_wall = site["wall"]
	await _frames(0.05)
	_wake(player.global_position)
	await _until(func() -> bool: return stalker.st == Stalker.St.EMERGE, 0.2)
	var st := {"t": 0.0, "seen": -1.0, "eyes": -1.0, "hit": false, "stop": 0}
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var out := await _until(func() -> bool: return stalker.st != Stalker.St.EMERGE, Climb.OUT_T + 0.5, func() -> void:
		_loud()
		st["t"] = float(st["t"]) + dt
		if float(st["seen"]) < 0.0 and float(stalker._reveal()) > 0.0:
			st["seen"] = st["t"]
		if float(st["eyes"]) < 0.0 and float(stalker.view_info()["eye_a"]) > 0.0:
			st["eyes"] = st["t"]
		if not bool(st["hit"]) and float(st["t"]) > 1.6:
			st["hit"] = true
			_floor_hit())
	var at: Vector2 = stalker.global_position
	check("wyjście ze ściany %.0f px od gracza: widać go po %.2f s, oczy po %.2f s, trwa %.2f s z wybuchem w trakcie, staje %.1f px od miejsca, potem %s" % [
		(site["at"] as Vector2).distance_to(player.global_position), float(st["seen"]), float(st["eyes"]), float(st["t"]), at.distance_to(site["at"]), Stalker.ST_NAMES[stalker.st]],
		out and float(st["seen"]) >= 1.0 and float(st["eyes"]) >= 1.0 and absf(float(st["t"]) - Climb.OUT_T) <= 0.05 and at.distance_to(site["at"]) < 1.0 \
		and stalker.st == Stalker.St.COWER)
	_sleep()
	await _frames(0.1)

## Uwaga 45 (szept): śpiący w kadrze gracza przenosi się tam, skąd wyjdzie, i dalej śpi. Kule i wybuchy przez niego przechodzą.
func _lair_uneasy() -> void:
	_sleep()
	_place_stalker(player.global_position + Vector2(40.0, 0.0))
	await _frames(0.05)
	var shape := stalker.get_node("CollisionShape2D") as CollisionShape2D
	var res: Dictionary = stalker.take_hit({"amount": 11.0, "pos": stalker.global_position, "dir": Vector2.LEFT, "w": 2, "shooter": 1})
	check("śpiącego nie dotykają kule: wynik %s, kształt wyłączony %s" % [str(res), shape.disabled], res.is_empty() and shape.disabled)
	var from: Vector2 = stalker.global_position
	NoiseMgr.add_noise(45.0, player.global_position)
	await _frames(Stalker.LAIR_EVERY + 0.2, func(_t: float, _dt: float) -> void: NoiseMgr.level = 45.0)
	var s := Lair.scene(level, [player], player.global_position)
	var ok: bool = not stalker.awake and (s.hidden(stalker.global_position) or (int(stalker._in_wall) != 0 and s.near(stalker.global_position) >= Lair.WALL_R))
	check("faza niepokoju: śpiący %.0f px od gracza przenosi się %.0f px od niego, dalej śpi" % [from.distance_to(player.global_position),
		stalker.global_position.distance_to(player.global_position)], ok)
	_sleep()
	await _frames(0.1)

## Odejście: gracz przykleja się do niego przez 2 s (żadnej zapowiedzi), potem zostaje. Stalker zasypia poza kadrem albo w ścianie. Drugi raz:
## po sekundzie odejścia hałas zawraca go z miejsca.
func _lair_leave() -> void:
	var site := _lair_wall_site()
	if site.is_empty():
		return
	for k in 3:                                                    # 0: daleko od ściany, 1: przy ścianie, 2: zawrócony
		_sleep()
		await _frames(0.05)
		var side := float(site["wall"])
		var at: Vector2 = (site["at"] as Vector2) - Vector2(side * (30.0 if k == 1 else 190.0), 0.0)
		var nav: Nav = level.nav
		at = nav.get_point_position(nav.get_closest_point(at))
		_place_player(at + Vector2(side * -12.0, 0.0))
		stalker.lair_on = false
		_place_stalker(at)
		_wake(at)
		await _frames(0.1)
		stalker.lair_on = true
		_placed += 1
		stalker._windup = 0.0
		stalker.winding = false
		NoiseMgr.level = 25.0
		var st := {"t": 0.0, "wind": 0, "hunt": 0, "how": "", "last": Stalker.St.HUNT, "edge": false}
		var dt := 1.0 / float(Engine.physics_ticks_per_second)
		var each := func() -> void:
			if stalker.awake:
				st["t"] = float(st["t"]) + dt
				st["wind"] = int(st["wind"]) + int(stalker.winding)
				st["hunt"] = int(st["hunt"]) + int(float(st["t"]) > 0.05 and (stalker.hunting() or NoiseMgr.hunting()))
				st["edge"] = bool(st["edge"]) or (stalker._edge != null and stalker._edge.walled())
				if float(st["t"]) < 2.0 and k < 2 and not bool(st["edge"]):
					_place_player(stalker.global_position + Vector2(side * -10.0, 0.0))
		if k == 2:
			await _until(func() -> bool: return float(st["t"]) >= 1.0, 2.0, each)
			var from: Vector2 = stalker.global_position
			var was: bool = stalker.leaving
			NoiseMgr.add_noise(60.0, player.global_position)
			await _frames(0.05)
			check("hałas zawraca odchodzącego: odchodził %s, poluje %s (%s), %.1f px od miejsca, zapowiedzi w odejściu %d" % [was, stalker.hunting(),
				Stalker.ST_NAMES[stalker.st], stalker.global_position.distance_to(from), int(st["wind"])],
				was and stalker.hunting() and stalker.st == Stalker.St.HUNT and stalker.global_position.distance_to(from) < 8.0 and int(st["wind"]) == 0)
			continue
		var slept := await _until(func() -> bool: return not stalker.awake, Stalker.LEAVE_MAX + 1.0, each)
		var view := Lair.frame(player.global_position, level)
		var gone: bool = int(stalker._in_wall) != 0 or not view.has_point(stalker.global_position)
		check("odejście %s: zasypia po %.1f s %s, zapowiedzi %d, „poluje” %d klatek" % ["sprzed ściany" if k == 1 else "ze środka korytarza", float(st["t"]),
			"w ścianie" if int(stalker._in_wall) != 0 else ("poza kadrem" if gone else "W KADRZE"), int(st["wind"]), int(st["hunt"])],
			slept and gone and int(st["wind"]) == 0 and int(st["hunt"]) == 0 and float(st["t"]) > Stalker.HESITATION and float(st["t"]) < Stalker.LEAVE_MAX)

# ---------------------------------------------------------------- 12. łuk spotkania (ST3)

## s od startu zapowiedzi: reakcja, która jeszcze ratuje gracza stojącego 12 px od Stalkera, i spóźniona — EASY, NORMAL, HARD. Zmierzone granice
## (prawdziwy gracz rusza z miejsca): 0,49 / 0,26 / 0,21 s (z 6 px 0,45 / 0,21 / 0,16 s).
const WINDOWS := [[0.42, 0.58], [0.20, 0.33], [0.15, 0.27]]

func _measure_arc(ground: Dictionary) -> void:
	player._invuln = 0.0
	check("prędkości bez zmian: polowanie %.0f, czatowanie %.0f, wspinaczka %.0f px/s" % [Stalker.HUNT_SPEED, Stalker.LURK_SPEED, Stalker.CLIMB_SPEED],
		Stalker.HUNT_SPEED == 88.0 and Stalker.LURK_SPEED == 55.0 and Stalker.CLIMB_SPEED == 60.0)
	_arc_guns()
	await _arc_poise(ground)
	await _arc_windows(ground)
	await _arc_choice(ground)
	await _arc_quiet(ground)
	await _arc_menace(ground)
	await _arc_search(ground)
	_sleep()
	stalker.lair_on = false
	player.flashlight = false
	player.set_physics_process(true)
	await _frames(0.1)

## Stalker w `at` budzi się tam, gdzie stoi; potem działa z kryjówkami (`lair`): odchodzi i szuka.
func _rise(at: Vector2, noise_at: Vector2, lair := false) -> void:
	_sleep()
	stalker.lair_on = false
	await _frames(0.05)
	_place_stalker(at)
	_wake(noise_at)
	await _until(func() -> bool: return stalker.awake, 0.2)
	stalker.lair_on = lair

## Ogień broń po broni (ST3.5): czas do pełnego kubełka, gdy z GUN_DIST px wchodzi cały ładunek, w tempie broni (z jednym nabojem — w tempie
## przeładowania). Liczony wprost na kubełku, bez czekania klatek. Cicha kusza go nie zatrzyma, szyna i granat robią to od razu.
const GUN_DIST := 45.0
const GUN_ONCE := ["widmo1", "gniew4"]
const GUN_NEVER := ["ciegno6"]
func _arc_guns() -> void:
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var said: PackedStringArray = []
	var bad: PackedStringArray = []
	for d in Guns.defs():
		if d.kind == Guns.Kind.MELEE:
			continue
		stalker._poise = 0.0
		stalker._poise_due = false
		stalker._poise_lock = 0.0
		var type: String = {Guns.Kind.BEAM: "beam", Guns.Kind.FLAME: "fire", Guns.Kind.RAIL: "rail", Guns.Kind.LAUNCHER: "blast"}.get(d.kind, "bullet")
		var amount: float = d.blast_damage * 0.5 if type == "blast" else d.damage * d.falloff(GUN_DIST)      # wybuch na brzegu promienia
		var pace: float = maxf(d.cooldown, d.reload_time) if d.mag == 1 else d.cooldown
		var t := 0.0
		var next := 0.0
		var shots := 0
		while t < 4.0 and not stalker._poise_due:
			if t >= next - 0.0001:
				next += pace
				shots += 1
				stalker._poise_frame = -1                                    # każdy strzał w innej klatce
				for k in maxi(1, d.pellets):
					stalker._add_poise(amount * (Stalker.POISE_FIRE if type == "fire" else 1.0), type == "bullet")
				if stalker._poise_due:
					break
			stalker._poise = maxf(0.0, stalker._poise - Stalker.POISE_LEAK * dt)
			t += dt
		var full: bool = stalker._poise_due
		said.append("%s %s" % [d.name, "%.2f s (%d)" % [t, shots] if full else "nigdy"])
		var ok := not full if d.key in GUN_NEVER else (full and shots == 1 if d.key in GUN_ONCE else full and shots > 1 and t >= 0.2 and t <= 1.2)
		if not ok:
			bad.append(d.name)
	stalker._poise = 0.0
	stalker._poise_due = false
	stalker._poise_frame = -1
	check("celny ogień z %.0f px do klęku: %s%s" % [GUN_DIST, ", ".join(said), "" if bad.is_empty() else "; źle: " + ", ".join(bad)], bad.is_empty())

## Śrut (ST3.5): PELLET-8 w swoim tempie rzuca go na kolana drugim trafieniem na COWER_TIME s (po pierwszym napiera), a w odporności ten sam
## ogień już nie. Pełny kubełek nie odwołuje zapowiedzi: cios pada, a on klęka w klatce po nim.
func _arc_poise(ground: Dictionary) -> void:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(24, 0)
	var gun := Guns.def(Guns.index_of("srut8"))
	var shot := func() -> void:
		for k in gun.pellets:
			stalker.take_hit({"type": "bullet", "amount": gun.damage, "pos": stalker.global_position + Vector2(0, -30), "dir": Vector2.LEFT, "w": 3, "shooter": 1})
	_place_player(s0 + Vector2(FIRE_DIST, 0))
	await _rise(s0, player.global_position)
	var down := func() -> bool: return stalker.st == Stalker.St.COWER
	var shots := 0
	var half := false
	while shots < 5 and not bool(down.call()):
		shot.call()
		shots += 1
		await _frames(0.05)
		half = half or (shots == 1 and stalker.pressed and not bool(down.call()))
		await _until(down, gun.cooldown - 0.05, _loud)
	var at: Vector2 = stalker.global_position
	var st := {"t": 0.0, "off": 0.0}
	await _until(func() -> bool: return stalker.st != Stalker.St.COWER, 3.0, func() -> void:
		_loud()
		st["t"] = float(st["t"]) + 1.0 / float(Engine.physics_ticks_per_second)
		st["off"] = maxf(float(st["off"]), stalker.global_position.distance_to(at)))
	var again := 0
	for k in 3:
		shot.call()
		again += int(await _until(down, gun.cooldown, _loud))
	stalker._poise_lock = 0.0
	_floor_hit()
	var after := await _until(down, 0.1, _loud)
	check("PELLET-8 co %.1f s: po pierwszym trafieniu napiera %s, na kolanach po %d na %.2f s (drgnął o %.1f px), w odporności %d razy, po niej znowu %s" % [
		gun.cooldown, half, shots, float(st["t"]), float(st["off"]), again, after],
		half and shots == 2 and float(st["t"]) >= 1.6 and float(st["off"]) < 0.01 and again == 0 and after)
	_place_player(s0 + Vector2(10, 0))
	player.hp = 6
	player._invuln = 0.0
	await _rise(s0, player.global_position)
	await _until(func() -> bool: return stalker.winding, 1.5, _loud)
	var left := float(stalker._windup)
	_floor_hit()
	var took := {"t": 0.0}
	await _until(func() -> bool: return not stalker.winding, 1.5, func() -> void:
		_loud()
		took["t"] = float(took["t"]) + 1.0 / float(Engine.physics_ticks_per_second))
	check("pełny kubełek w zapowiedzi: cios pada po swoim czasie (%.2f s z %.2f), gracz trafiony %s, zaraz potem %s" % [float(took["t"]), left, int(player.hp) < 6,
		Stalker.ST_NAMES[stalker.st]], absf(float(took["t"]) - left) < 0.04 and int(player.hp) < 6 and stalker.st == Stalker.St.COWER)

## Cios do czytania (ST3.2): gracz stoi, a po `react` s od startu zapowiedzi biegnie od Stalkera. true — uciekł.
func _escapes(ground: Dictionary, react: float) -> bool:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(60, 0)
	_place_player(s0 + Vector2(12, 0))
	_sleep()
	await _frames(0.2)                                      # gracz staje na podłożu
	player.hp = 6
	player._invuln = 0.0
	await _rise(s0, player.global_position)
	await _until(func() -> bool: return stalker.winding, 1.5, _loud)
	var st := {"t": 0.0, "run": false}
	await _until(func() -> bool: return not stalker.winding, 1.5, func() -> void:
		_loud()
		if float(st["t"]) >= react and not bool(st["run"]):
			st["run"] = true
			Input.action_press("move_right")
		st["t"] = float(st["t"]) + 1.0 / float(Engine.physics_ticks_per_second))
	Input.action_release("move_right")
	return bool(st["run"]) and int(player.hp) == 6

func _arc_windows(ground: Dictionary) -> void:
	player.set_physics_process(true)
	var lvl := Difficulty.level
	for l in 3:
		Difficulty.level = l
		var quick: bool = await _escapes(ground, WINDOWS[l][0])
		var late: bool = await _escapes(ground, WINDOWS[l][1])
		check("okno reakcji %s: po %.2f s ucieka %s, po %.2f s %s" % [Difficulty.NAMES[l], WINDOWS[l][0], quick, WINDOWS[l][1], late], quick and not late)
	Difficulty.level = lvl

## Wybór ciosu (ST3.2): biegnącego, którego i tak nie dosięgnie, goni bez zamachu i zamachuje się, gdy ten stanie. W kogoś, kto przez niego
## przebiega, uderza — ucieczka o włos zostaje w grze.
func _arc_choice(ground: Dictionary) -> void:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(24, 0)
	var runs := []
	for toward in [false, true]:
		_place_player(s0 + Vector2(70.0 if toward else 0.0, 0))
		_sleep()
		await _frames(0.15)
		player.hp = 6
		player._invuln = 0.0
		var key := "move_left" if toward else "move_right"
		Input.action_press(key)
		await _frames(0.2)                                  # pełna prędkość
		await _rise(player.global_position + Vector2(-58.0 if toward else -13.0, 0), player.global_position)
		stalker._attack_timer = 0.12                        # w grze podchodzi z daleka, więc prędkość celu już zna
		var st := {"wind": 0}
		var count := func(_t: float, _dt: float) -> void:
			_loud()
			NoiseMgr.add_noise(0.1, player.global_position)
			st["wind"] = int(st["wind"]) + int(stalker.winding)
		if toward:
			await _until(func() -> bool: return stalker.winding, 0.6, func() -> void: count.call(0.0, 0.0))
			runs.append(stalker.winding)
		else:
			await _frames(0.8, count)
			runs.append(int(st["wind"]))
		Input.action_release(key)
		if not toward:
			runs.append(await _until(func() -> bool: return stalker.winding, 1.0, func() -> void: count.call(0.0, 0.0)))
	check("biegnącego goni bez zamachu (%d klatek zapowiedzi w 0,8 s), gdy ten stanie — zamachuje się %s; w przebiegającego przez niego też %s" % runs,
		int(runs[0]) == 0 and bool(runs[1]) and bool(runs[2]))

## Czatowanie (ST3.4, Uwaga 40): droga prowadzi przez kucającego gracza. W ciemności go obwąchuje i idzie dalej, bez zapowiedzi; z własną latarką
## (świeci w drugą stronę) i w snopie kolegi dostaje cios.
func _arc_quiet(ground: Dictionary) -> void:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(24, 0)
	var p0 := s0 + Vector2(60, 0)
	var mate: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if p.is_bot:
			mate = p
	player.set_physics_process(false)
	var out := {}
	for how: String in ["dark", "own", "mate"]:
		_place_player(p0)
		player.hp = 6
		player._invuln = 0.0
		player.crouching = true
		player.aim_dir = Vector2.RIGHT
		player.flashlight = how == "own"
		if mate != null:
			mate.global_position = p0 + Vector2(70, 0) if how == "mate" else Vector2(-4000, -4000)
			mate.aim_dir = Vector2.LEFT
			mate.flashlight = how == "mate"
		await _rise(s0, p0 + Vector2(45, 0))
		var st := {"wind": 0, "sniff": 0, "runs": 0, "was": false, "d": 0.0, "look": true}
		await _until(func() -> bool: return stalker.global_position.x > p0.x + 30.0 or stalker.winding, 5.0, func() -> void:
			NoiseMgr.level = 40.0
			var now: bool = stalker.st == Stalker.St.SNIFF
			st["sniff"] = int(st["sniff"]) + int(now)
			st["runs"] = int(st["runs"]) + int(now and not bool(st["was"]))
			st["was"] = now
			if now:
				st["d"] = stalker.global_position.distance_to(p0)
				st["look"] = bool(st["look"]) and signf(stalker.look.x) == signf(p0.x - stalker.global_position.x))
		st["wind"] = int(stalker.winding)
		st["past"] = stalker.global_position.x - p0.x
		out[how] = st
	player.flashlight = false
	player.crouching = false
	if mate != null:
		mate.flashlight = false
		mate.global_position = Vector2(-4000, -4000)
	var dark: Dictionary = out["dark"]
	var sniff := int(dark["sniff"]) / float(Engine.physics_ticks_per_second)
	check("po cichu w ciemności: zapowiedzi %d, obwąchuje %d raz przez %.2f s z %.0f px (głowa do gracza %s) i idzie dalej (%+.0f px za nim)" % [int(dark["wind"]),
		int(dark["runs"]), sniff, float(dark["d"]), dark["look"], float(dark["past"])], int(dark["wind"]) == 0 and int(dark["runs"]) == 1 \
		and absf(sniff - Stalker.SNIFF_TIME) <= 0.05 and bool(dark["look"]) and float(dark["past"]) >= 30.0)
	check("po cichu w świetle: z własną latarką zapowiedź %d (obwąchań %d), w snopie kolegi %d (%d)" % [int(out["own"]["wind"]), int(out["own"]["runs"]),
		int(out["mate"]["wind"]), int(out["mate"]["runs"])], mate != null and int(out["own"]["wind"]) == 1 and int(out["own"]["runs"]) == 0 \
		and int(out["mate"]["wind"]) == 1 and int(out["mate"]["runs"]) == 0)

## Groźba (ST3.1): dwa pudła i odchodzi; przy Uwadze 85 i świeżym hałasie nie zawraca, zasypia i śpi dalej. Huk, który już trwał, go nie budzi — dopiero
## nowy, po ciszy. Bez huku wstaje po odpoczynku, a skok skryptowy misji budzi go od razu.
func _arc_menace(ground: Dictionary) -> void:
	var s0: Vector2 = (ground["a"] as Vector2) + Vector2(60, 0)
	_place_player(s0 + Vector2(10, 0))
	player.hp = 6
	player._invuln = 0.0
	var each := func() -> void: NoiseMgr.level = 85.0
	await _rise(s0, player.global_position, true)
	var swings := 0
	var far: float = Stalker.REACH_STAND + Stalker.REACH_SLACK + Stalker.LUNGE + 14.0
	while swings < 5 and await _until(func() -> bool: return stalker.winding or stalker.leaving, 4.0, each) and not stalker.leaving:
		swings += 1
		await _until(func() -> bool: return float(stalker._windup) <= 0.08, 1.0, each)
		_place_player(stalker.global_position + Vector2(far, 0))
		await _until(func() -> bool: return not stalker.winding, 0.5, each)
		await _frames(0.05, func(_t: float, _dt: float) -> void: each.call())
		if not stalker.leaving:
			_place_player(stalker.global_position + Vector2(10, 0))
	var gone: bool = stalker.leaving and stalker.resting and stalker._leave_why == "menace"
	var st := {"wind": 0, "hunt": 0, "n": 0}
	var slept := await _until(func() -> bool: return not stalker.awake, Stalker.LEAVE_MAX + 1.0, func() -> void:
		each.call()
		st["n"] = int(st["n"]) + 1
		if int(st["n"]) % 15 == 0:
			NoiseMgr.add_noise(0.1, player.global_position)
		st["wind"] = int(st["wind"]) + int(stalker.winding)
		st["hunt"] = int(st["hunt"]) + int(stalker.hunting() or NoiseMgr.hunting()))
	check("dwa pudła (%d) i odchodzi z pełną groźbą %s; Uwaga 85 i nowy hałas go nie zawracają: zapowiedzi %d, polowania %d klatek, zasnął %s" % [swings, gone,
		int(st["wind"]), int(st["hunt"]), slept], swings == 2 and gone and slept and int(st["wind"]) == 0 and int(st["hunt"]) == 0 and is_zero_approx(stalker.menace))
	var rest0 := float(stalker._rest)
	await _frames(0.5, func(_t: float, _dt: float) -> void: each.call())
	var calm: bool = not stalker.awake
	var ran := rest0 - float(stalker._rest)
	await _frames(0.2, func(_t: float, _dt: float) -> void: _loud())
	var old_loud: bool = not stalker.awake                       # ten sam zgiełk, w którym odszedł
	NoiseMgr.level = 70.0
	await _frames(0.05)
	NoiseMgr.add_noise(25.0, player.global_position)
	await _frames(0.05)
	check("odpoczynek: śpi przy Uwadze 85 %s (zostało %.0f s, ubywa %.2f s w 0,5 s) i w zgiełku, który już trwał %s; nowy huk 95 go budzi %s" % [calm, rest0, ran,
		old_loud, stalker.awake], calm and rest0 > 30.0 and absf(ran - 0.5) < 0.05 and old_loud and stalker.awake)
	for how: String in ["time", "spike"]:
		_sleep()
		await _frames(0.05)
		_place_stalker(s0)
		stalker.resting = true
		stalker._rest = 0.3 if how == "time" else 30.0
		each.call()
		await _frames(0.2, func(_t: float, _dt: float) -> void: each.call())
		var early: bool = stalker.awake
		if how == "spike":
			NoiseMgr.script_spike(70.0, player.global_position)
		await _frames(0.2, func(_t: float, _dt: float) -> void: each.call())
		check("%s: wcześniej śpi %s, potem budzi się przy Uwadze 85 %s" % ["po odpoczynku" if how == "time" else "skok skryptowy misji w odpoczynku", not early, stalker.awake],
			not early and stalker.awake and not stalker.resting)

## Nasłuch i szukanie (ST3.3): w źródle hałasu 4 s nasłuchuje, potem obchodzi 2–3 miejsca tempem czatowania, w każdym węszy SEARCH_SNIFF s, i odchodzi.
## Miejsca są te same, gdziekolwiek stoi gracz. Uwaga, przy której odszedł, go nie zawraca — dopiero nowy hałas.
func _arc_search(ground: Dictionary) -> void:
	var goal: Vector2 = ((ground["a"] as Vector2) + (ground["b"] as Vector2)) * 0.5
	var nav: Nav = level.nav
	goal = nav.get_point_position(nav.nearest_id(goal))
	var dt := 1.0 / float(Engine.physics_ticks_per_second)
	var found := []
	for k in 2:
		_place_player(goal + Vector2(-900.0 if k == 0 else 900.0, -700.0))
		await _rise(goal + Vector2(-20, 0), goal, true)
		var hold := func() -> void: NoiseMgr.level = 50.0
		await _until(func() -> bool: return stalker.st == Stalker.St.LISTEN, 2.0, hold)
		if k == 1:
			stalker._listen = 0.1
		var st := {"listen": 0.0, "sniffs": [], "t": 0.0, "growl": INF}
		await _until(func() -> bool: return stalker.st == Stalker.St.SEARCH, 5.0, func() -> void:
			hold.call()
			st["growl"] = minf(float(st["growl"]), float(stalker._growl_timer))
			st["listen"] = float(st["listen"]) + dt)
		found.append((stalker._search as Array).duplicate())
		if k == 1:
			break
		var stood := {"n": 0.0, "left": int((stalker._search as Array).size())}
		var went := await _until(func() -> bool: return stalker.leaving, 14.0, func() -> void:
			hold.call()
			st["growl"] = minf(float(st["growl"]), float(stalker._growl_timer))
			st["t"] = float(st["t"]) + dt
			if float(stalker._search_t) > 0.0:
				stood["n"] = float(stood["n"]) + dt
			if (stalker._search as Array).size() < int(stood["left"]):
				stood["left"] = (stalker._search as Array).size()
				(st["sniffs"] as Array).append(snappedf(float(stood["n"]), 0.01))
				stood["n"] = 0.0)
		(st["sniffs"] as Array).append(snappedf(float(stood["n"]), 0.01))
		var n := (found[0] as Array).size()
		check("nasłuch %.1f s, potem szuka w %d miejscach przez %.1f s (węszy po %s s) i odchodzi %s („%s”)" % [float(st["listen"]), n, float(st["t"]), str(st["sniffs"]),
			went, stalker._leave_why], absf(float(st["listen"]) - Stalker.LISTEN_TIME) <= 0.1 and n >= 2 and n <= 3 and went and stalker._leave_why == "search" \
			and (st["sniffs"] as Array).size() == n and (st["sniffs"] as Array).all(func(v: float) -> bool: return absf(v - Stalker.SEARCH_SNIFF) <= 0.05))
		check("nasłuchuje i szuka bez warczenia: słychać samo węszenie (do warknięcia zawsze co najmniej %.2f s)" % float(st["growl"]), float(st["growl"]) >= 0.98)
		NoiseMgr.level = 72.0
		await _frames(0.3, func(_t: float, _dt: float) -> void: NoiseMgr.level = 72.0)
		var quiet: bool = not stalker.hunting()
		NoiseMgr.add_noise(5.0, goal)
		await _frames(0.05)
		check("po szukaniu Uwaga 72 bez nowego hałasu go nie zawraca (%s), a nowy hałas tak (%s)" % [quiet, stalker.hunting()], quiet and stalker.hunting())
	var d := (found[0] as Array).map(func(p: Vector2) -> int: return roundi(p.distance_to(goal)))
	check("miejsca szukania takie same przy graczu z lewej i z prawej: %s (%s px od hałasu)" % [str(found[0]), str(d)], not (found[0] as Array).is_empty() and found[0] == found[1])
