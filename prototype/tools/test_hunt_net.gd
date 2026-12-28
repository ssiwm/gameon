extends SceneTree
## U1/U4: dwa procesy ENet na z1_m1 bez bota. Klient przerywa zamach na hosta.
## ST0.2: klient dostaje stan (`st`), cel wzroku i licznik przerwań (`bait_seq`) z `_sync`. ST1: także kulę (`hit_seq`) i spowolnienie
## (`slow`, bit 9 `state_bits`) w kontrakcie widoku — z nich klient rysuje sprężynę, ranę mazi i naparcie pod ogniem.
## ST2c: po odwrocie host przeprowadza Stalkera przez krawędzie `MOVES` i zaczyna cios w drzwi. Klient buduje z paczki ten sam `Plan` (te same
## kafle, jeden obiekt na krawędź), postęp tylko rośnie od początku do końca, ciało idzie po torze planu, a zamach ma rodzaj i wiek z serwera.
## ST2b: na koniec Stalker jak na mapie z legowiskiem (`pass_mode` wyłączony u obu) wychodzi ze ściany przy hoście, a potem Uwaga spada i odchodzi.
## Klient widzi ten sam ruch przez ścianę, przez OUT_WARN s nie widzi ciała ani oczu, a w odejściu alarm milknie, choć Stalker jeszcze nie śpi.
## ST3: dwa śruty w sekundzie dają klientowi `pressed` (bit 18), wybuch klęknięcie (COWER). Na koniec pełna groźba: odchodzi mimo hałasu 85, a
## klient z `resting` (bit 17) wie, że obudzi go dopiero 90, więc HUD nie straszy.

const Climb := preload("res://scripts/stalker_climb.gd")
const Lair := preload("res://scripts/stalker_lair.gd")
const Nav := preload("res://scripts/nav.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const MOVES := [Climb.Move.MANTLE, Climb.Move.THROUGH, Climb.Move.LEAP, Climb.Move.LOWER]
const EDGE_OFF := 2.0                  ## px: tyle ciało klienta (droga z migawek co 50 ms) może zejść z toru planu
const SWING_AGE := 0.1                 ## s: zamach u hosta zaczął się tyle przed wysłaniem paczki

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
			st._begin_windup(host)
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
			for _shot in 2:                                                  # ST3.5: dwa strzały (osobne klatki fizyki) to ponad pół kubełka
				st.take_hit({"pos": st.global_position + Vector2(0, -30), "dir": Vector2.LEFT, "amount": 11.0, "type": "bullet"})
				await physics_frame
			await physics_frame
			_check(st.pressed and st.st != st.St.COWER, "dwa strzały: naparty, ale nie klęka (ST3.5)")
			await create_timer(0.3).timeout
			st.take_bullet(st.global_position + Vector2(40, -20), 60.0)
			_check(await _until(func(): return st.st == st.St.COWER), "wybuch: klęka (ST3.5)")
			await create_timer(0.5).timeout
			st._pass_t = 0.01
			await create_timer(2.0).timeout
			_check(not noise.hunting() and not noise.lure_taken, "odwrót kończy alarm")
			await _walk_edges(st, noise, current_scene.level, players)
			await _come_and_go(st, noise, current_scene.level, host)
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
			_check(await _until(func(): return bool(st.view_info()["pressed"]) and st.st != st.St.COWER), "naparcie pod ogniem z serwera (bit 18, ST3.5)")
			_check(await _until(func(): return st.st == st.St.COWER), "klęknięcie z serwera (ST3.5)")
			_check(await _until(func(): return st.pass_state == st.Pass.LEAVE and not noise.lure_taken and hud._noise_state.text != "HUNTED"), "odwrót bez alarmu")
			await _watch_edges(st, current_scene.level)
			await _watch_wall(st, noise, hud)
	print("[HUNT-NET] ==== %s ====" % ("FAIL" if _failed else "PASS"))
	root.get_node("Audio").quit_game(1 if _failed else 0)

## Host (ST2c): po jednej krawędzi z `MOVES` z dala od graczy, potem zamach barkiem w drzwi, zaczęty SWING_AGE s wcześniej.
func _walk_edges(st: Node2D, noise: Node, level: Node, players: Node) -> void:
	var done: PackedStringArray = []
	for m: int in MOVES:
		var e := _edge_far(level, m, players)
		if e == null:
			continue
		st._emerge(e.from, 92.0)
		st._pass_t = 60.0
		st._cower_t = 0.0
		st._slow = 0.0
		st._hesitate = 0.4                                    # stoi na starcie, aż przeniesienie dojdzie do klienta: w grze na krawędź się wchodzi
		st._retreat_timer = 0.0
		st.target_pos = e.to
		if await _until(func() -> bool:
				noise.level = 92.0
				return st._edge == null and st.global_position.distance_to(e.to) < 0.5):
			done.append(Climb.MOVE_NAMES[m])
		await create_timer(0.4).timeout
	_check(done.size() == MOVES.size(), "host: krawędzie %s" % ", ".join(done))
	st.smash_move = st.Smash.RAM
	st.smash_age = SWING_AGE
	st.smash_seq += 1
	await create_timer(1.5).timeout

## Host (ST2b): ściana z podłogą dla gracza 96–176 px od niej, gracz hosta staje przy niej, Stalker z niej wychodzi. Potem pełna groźba (ST3.1):
## odchodzi, choć hałas trzyma się na 85, i zasypia.
func _come_and_go(st: Node2D, noise: Node, level: Node, host: Node2D) -> void:
	var nav: Nav = level.nav
	var s := Lair.scene(level, [], Vector2.ZERO)
	var foot := Vector2.INF
	var side := 0
	for id in nav.get_point_ids():
		var at := nav.get_point_position(id)
		var w := Lair.wall_side(s, at)
		if w == 0 or not Lair.wall_room(s, id, w):
			continue
		for px: float in [160.0, 128.0, 96.0, 176.0]:
			var p := at - Vector2(px * float(w), 0.0)
			var q := nav.get_point_position(nav.get_closest_point(p))
			if foot == Vector2.INF and q.distance_to(p) < 1.0 and not nav.find_path(at, q).is_empty():
				foot = at
				side = w
				host.set_physics_process(false)
				host.global_position = q
	_check(foot != Vector2.INF, "host: ściana na mapie (%s)" % foot)
	if foot == Vector2.INF:
		return
	st.pass_mode = false
	st.awake = false
	st.global_position = foot
	noise.level = 0.0
	await create_timer(0.6).timeout
	st.awake = true
	st.target_pos = host.global_position
	st._hesitate = 0.0
	st._stone(Climb.WALL_OUT, foot, side)
	_check(await _until(func() -> bool:
			noise.level = 92.0
			return st._edge == null), "host: wyszedł ze ściany")
	st.menace = 1.0
	var went := await _until(func() -> bool:
			noise.level = 85.0
			return st.leaving)
	_check(went and st._leave_why == "menace" and st.resting and not noise.hunting(), "host: pełna groźba, odchodzi bez alarmu mimo hałasu 85")
	_check(await _until(func() -> bool:
			noise.level = 85.0
			return not st.awake), "host: zasnął mimo hałasu 85")
	await create_timer(1.5).timeout                           # klient kończy swoje sprawdzenia, zanim host zamknie sesję

## Klient (ST2b): wyjście ze ściany, potem odejście.
func _watch_wall(st: Node2D, noise: Node, hud: Node) -> void:
	st.pass_mode = false
	var r := {"u0": -1.0, "u1": -1.0, "back": 0, "early": 0, "warn": 0, "state": false}
	var done := await _until(func() -> bool:
		var vi: Dictionary = st.view_info()
		var e: Climb.Plan = vi["edge"]
		if e == null or e.kind != Climb.WALL_OUT:
			return float(r["u1"]) >= 0.9
		var u := float(vi["edge_u"])
		if float(r["u0"]) < 0.0:
			r["u0"] = u
		r["back"] = int(r["back"]) + int(u < float(r["u1"]) - 0.0001)
		r["u1"] = u
		r["state"] = bool(r["state"]) or st.st == st.St.EMERGE
		if e.time(u) < Climb.OUT_WARN - 0.02:
			r["warn"] = int(r["warn"]) + 1
			r["early"] = int(r["early"]) + int(float(vi["eye_a"]) > 0.0 or (float(st._reveal()) > 0.0 and st.global_position.distance_to(st._local_player_pos()) > 160.0))
		return false)
	_check(done and bool(r["state"]) and float(r["u0"]) <= 0.15 and int(r["back"]) == 0 and int(r["warn"]) > 10 and int(r["early"]) == 0,
		"wyjście ze ściany z paczek: postęp %.2f → %.2f, cofnięć %d, w zapowiedzi %d klatek, coś widać w %d" % [float(r["u0"]), float(r["u1"]), int(r["back"]), int(r["warn"]), int(r["early"])])
	_check(await _until(func() -> bool: return st.leaving and st.awake and not noise.hunting() and hud._noise_state.text != "HUNTED"), "odejście bez alarmu, choć jeszcze nie śpi (bit 16)")
	_check(st.resting and is_equal_approx(st.wake_noise(), st.REST_NOISE) and noise.level > 80.0,
		"odpoczynek z serwera (bit 17): przy hałasie %.0f obudzi go dopiero %.0f" % [noise.level, st.wake_noise()])
	_check(await _until(func() -> bool: return not st.awake and not st.visible), "zasnął")

## Pierwsza krawędź rodzaju `move`, której droga prowadzi prosto nią, co najmniej 260 px od graczy (w zasięgu zacząłby cios).
func _edge_far(level: Node, move: int, players: Node) -> Climb.Plan:
	var nav: AStar2D = level.nav
	for id in nav.get_point_ids():
		var from := nav.get_point_position(id)
		if players.get_children().any(func(p: Node) -> bool: return (p as Node2D).global_position.distance_to(from) < 260.0):
			continue
		for nb in nav.get_point_connections(id):
			var kind: int = nav.edge_kind(id, nb)
			if kind == Nav.Edge.WALK:
				continue
			var to := nav.get_point_position(nb)
			var bits := Climb.scan(kind, from, to, Callable(level, "cell_shape"))
			if Climb.move_of(kind, from, to, bits) != move:
				continue
			var path: Array = nav.find_path(from, to)
			if path.size() == 2 and int(path[1].kind) == kind and (path[1].pos as Vector2).distance_to(to) < 0.5:
				return Climb.plan(kind, from, to, bits)
	return null

## Klient (ST2c): krawędzie z kontraktu widoku klatka po klatce, aż przejdą wszystkie `MOVES`, potem zamach.
func _watch_edges(st: Node2D, level: Node) -> void:
	var blows: int = st.smash_seq
	var seen := {}                                            # rodzaj ruchu → {plan, plans (wejścia w obraz), u0, u1, back, off}
	var on: Array = [null]                                    # krawędź pokazywana w poprzedniej klatce
	var ended := await _until(func() -> bool:
		var vi: Dictionary = st.view_info()
		var e: Climb.Plan = vi["edge"]
		var entered: bool = e != on[0]
		on[0] = e
		if e == null:
			return MOVES.all(func(m: int) -> bool: return seen.has(m))
		var u := float(vi["edge_u"])
		if not seen.has(e.move):
			seen[e.move] = {"plan": e, "plans": 0, "u0": u, "u1": u, "back": 0, "off": 0.0}
		var r: Dictionary = seen[e.move]
		if entered:
			r["plan"] = e
			r["plans"] = int(r["plans"]) + 1
		if u < float(r["u1"]) - 0.0001:
			r["back"] = int(r["back"]) + 1
		r["u1"] = u
		r["off"] = maxf(float(r["off"]), SmoothPos.of(st).distance_to(e.at(u)))      # postęp z `view_info` leży między krokami fizyki, więc ciało też
		return false)
	_check(ended, "klient widzi krawędzie: %s" % ", ".join(PackedStringArray(seen.keys().map(func(m: int) -> String: return Climb.MOVE_NAMES[m]))))
	for m: int in seen:
		var r: Dictionary = seen[m]
		var e: Climb.Plan = r["plan"]
		var mine := Climb.scan(e.kind, e.from, e.to, Callable(level, "cell_shape"))
		_check(int(r["plans"]) == 1 and int(r["back"]) == 0 and float(r["u0"]) <= 0.15 and float(r["u1"]) >= 0.9 and float(r["off"]) <= EDGE_OFF and mine == e.bits,
			"krawędź %s z paczek: wejść w obraz %d, postęp %.2f → %.2f, cofnięć %d, ciało %.2f px od toru, kafle jak u siebie (%d = %d)" % [
			Climb.MOVE_NAMES[m], int(r["plans"]), float(r["u0"]), float(r["u1"]), int(r["back"]), float(r["off"]), e.bits, mine])
	var swung := await _until(func() -> bool: return int(st.view_info()["smash_seq"]) == blows + 1)
	var age := float(st.view_info()["smash_age"])
	_check(swung and int(st.view_info()["smash_move"]) == st.Smash.RAM and age >= SWING_AGE and age <= SWING_AGE + 0.2,
		"zamach w drzwi z serwera: barkiem, wiek %.2f s (u hosta zaczął się %.2f s przed paczką)" % [age, SWING_AGE])
