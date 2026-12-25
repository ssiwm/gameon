extends SceneTree
## Ślepiec w sieci (raport Slepiec-AAA L1, 1.7.990): dwa procesy ENet na z1_m2 bez bota. Host zwabia go hałasem pod ścianę, a klient patrzy na model:
## poza szarży zaczyna się razem z ruchem, a uderzenie i ogłuszenie przychodzą, gdy obraz jest przy ścianie. Obraz klienta jest ok. 0,1 s za serwerem,
## więc stan wzięty prosto z paczki pokazywał uderzenie w powietrzu, do 17 px przed murem. Od 1.7.1005 klient widzi też zapowiedź (`mind`) i stronę
## dźwięku (`way`), a przed szarżą cichy dźwięk: licznik, stronę i piętro, nasłuch w miejscu i zwrot zgodny z ruchem. Czasy z zegara serwera (`LagComp.view_t`), bo na zajętym komputerze obraz idzie wolniej niż klatki. Potem host trzyma Ślepca
## w ogłuszeniu, aż wejdzie trzeci proces (`--late`): dołączający widzi je od pierwszego stanu do końca, bez uderzenia, pyłu i pozy biegu.
## Na początku host zabija jednego śpiącego wroga: ginie też u klienta, a dołączający dostaje go od razu martwego (enemy.gd `_fell`).
## Uruchamia `test_net_session.sh`.

const WHO := "Slepiec1"
const TRIES := 3
const QUIET := 5.0            ## s cichej części: dojście do dźwięku i przeszukiwanie z pierwszym nasłuchem
const QUIET_AT := 30.0        ## px na prawo od domu
const HEAD_START := 4.0       ## s: host czeka, aż klient wczyta mapę i zobaczy Ślepca w spoczynku; inaczej test zaczynał się w środku szarży
const Mind := preload("res://scripts/blind_motion.gd").Mind

var _failed := false

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	print("[SLEPIEC-NET] %s  %s" % ["PASS" if ok else "FAIL", label])
	_failed = _failed or not ok

func _until(condition: Callable, sec := 30.0) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() >= end:
			return false
		await physics_frame
	return true

## Pierwszy z nazwy śpiący wróg mapy poza Ślepcem, ten sam w każdym procesie.
func _victim() -> Node2D:
	var best: Node2D = null
	for n in get_nodes_in_group("enemies"):
		if n.has_method("fallen_state") and not n.is_in_group("roamers") and not String(n.name).begins_with("Slepiec") \
				and (best == null or String(n.name) < String(best.name)):
			best = n as Node2D
	return best

func _find() -> Node2D:
	for n in get_nodes_in_group("enemies"):
		if String(n.name) == WHO:
			return n as Node2D
	return null

## x lica ściany po stronie `dir` na wysokości piersi.
func _wall(at: Vector2, dir: float) -> float:
	var from := at + Vector2(0.0, -20.0)
	var hit: Dictionary = root.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(from, from + Vector2(dir * 400.0, 0.0), 1))
	return (hit["position"] as Vector2).x if not hit.is_empty() else INF

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	if "--late" in OS.get_cmdline_user_args():
		await _late()
		print("[SLEPIEC-NET] %s" % ("FAIL" if _failed else "PASS"))
		quit(1 if _failed else 0)
		return
	var players := current_scene.get_node("Players")
	var joined := await _until(func(): return is_instance_valid(players) and players.get_child_count() == 2 and _find() != null)
	_check(joined, "dwóch graczy i Ślepiec na mapie")
	if joined:
		await create_timer(1.5).timeout
		if "--host" in OS.get_cmdline_user_args():
			await _host(_find())
		else:
			await _client(_find())
	print("[SLEPIEC-NET] %s" % ("FAIL" if _failed else "PASS"))
	quit(1 if _failed else 0)

func _host(e: Node2D) -> void:
	var noise := root.get_node("NoiseMgr")
	var home: Vector2 = e.global_position
	var wall := _wall(home, -1.0)
	var crashed := false
	var came := [false]                    # trzeci proces rusza zaraz po wyjściu drugiego: na zajętym komputerze łączył się, zanim host zaczął słuchać
	root.multiplayer.peer_connected.connect(func(_id: int) -> void: came[0] = true)
	await create_timer(HEAD_START).timeout
	_victim()._die()
	e.active = true
	e._patrolled = true
	noise.add_noise(0.6, home + Vector2(QUIET_AT, -1.0), "shot")
	await create_timer(QUIET).timeout
	_check(e._search_t > 0.5, "host: po cichym dźwięku przeszukuje okolicę (%.1f s)" % e._search_t)
	e._beh.reset()
	e._has_lead = false
	e.velocity = Vector2.ZERO
	e.global_position = home
	e._beh._note(home + Vector2(60.0, -60.0))            # dźwięk piętro wyżej
	await create_timer(0.8).timeout
	for i in TRIES:
		e.global_position = home
		e.active = true
		e._beh.lunge_cd = 0.0
		noise.add_noise(1.2, Vector2(wall + 6.0, home.y - 1.0), "shot")
		if await _until(func(): return e._sp == 4, 4.0):
			crashed = true
			break
		await create_timer(1.0).timeout
	_check(crashed, "host: szarża kończy się uderzeniem w ścianę")
	await _until(func(): return e._sp == 0, 3.0)
	await create_timer(0.4).timeout                      # klient mierzy koniec ogłuszenia (obraz jest 0,1 s później)
	e._sp = 4
	e._beh.crash_t = 60.0
	_check(await _until(func(): return came[0], 50.0), "host: trzeci gracz dołącza w trakcie ogłuszenia")
	await create_timer(12.0).timeout

func _late() -> void:
	_check(await _until(func(): return _find() != null, 30.0), "dołączający: Ślepiec na mapie")
	var e := _find()
	if e == null:
		return
	# od pierwszej paczki ze stanem, bez pomijania klatek: czekanie na pierwsze ogłuszenie przepuszczało to, co było przed nim
	var seen := await _until(func(): return e._beh._first >= 0 or e._beh._seen >= 0, 15.0)
	var odd := 0
	for i in 90:
		var info: Dictionary = e.view_info()
		odd += 1 if int(info["sp"]) != 4 or String(info.get("anim", "")) == "run" else 0
		await physics_frame
	_check(seen and odd == 0, "dołączający: ogłuszony od pierwszej paczki, bez cofnięcia do szarży (innych klatek %d)" % odd)
	var prey := _victim()
	_check(not prey.alive and not prey.visible and prey.view_info()["gone"], "dołączający: %s zabity przed jego wejściem jest martwy, bez upadku" % prey.name)
	_check(int(e._beh.slams) == 0, "dołączający: bez łomotu i pyłu uderzenia sprzed wejścia (%d)" % int(e._beh.slams))

## Cichy dźwięk po prawej (serwer jest ok. 0,1 s dalej niż obraz): licznik i strona, potem marsz bez jednej klatki tyłem i nasłuch w miejscu.
func _quiet(e: Node2D) -> void:
	var clock := root.get_node("LagComp")
	var n := int(e.view_info()["hear"])
	var heard := await _until(func(): return int(e.view_info()["hear"]) != n, 25.0)
	var info: Dictionary = e.view_info()
	_check(heard and float(info["way"]) > 0.0 and int(info["mind"]) != Mind.COIL and not bool(info["alert"]), "klient: cichy dźwięk — licznik i strona, bez zapowiedzi szarży (%d → %d, %+.0f)" % [n, int(info["hear"]), float(info["way"])])
	var from: float = clock.view_t()
	var last := e.global_position.x
	var astray := 0
	var went := 0.0
	var harks := 0
	var crept := 0.0                     # px ruchu w nasłuchu po wyhamowaniu
	var calm := 0
	var seen := {}
	while clock.view_t() - from < QUIET - 0.6:
		await process_frame
		var x := e.global_position.x
		var mind := int(e.view_info()["mind"])
		seen[mind] = true
		if absf(x - last) > 0.05 and absf(x - last) < 8.0:
			went += absf(x - last)
			astray += 1 if signf(x - last) != e._view_facing else 0
		calm = calm + 1 if mind == Mind.HARK else 0
		harks += 1 if mind == Mind.HARK else 0
		if calm > 12:
			crept += absf(x - last)
		last = x
	_check(seen.has(Mind.GO) and seen.has(Mind.SEEK) and harks > 5 and crept <= 1.0, "klient: idzie, szuka i nasłuchuje w miejscu (stany %s, nasłuch %d klatek, ruch w nim %.1f px)" % [seen.keys(), harks, crept])
	_check(went > 40.0 and astray <= 1, "klient: patrzy tam, dokąd idzie (%.0f px, tyłem %d klatek, ≤ 1)" % [went, astray])
	_check(int(info["up"]) == 0 and await _until(func(): return int(e.view_info()["up"]) == 1, 6.0), "klient: dźwięk piętro wyżej podnosi mu twarz (piętro %d → %d)" % [int(info["up"]), int(e.view_info()["up"])])

func _client(e: Node2D) -> void:
	var wall := _wall(e.global_position, -1.0)
	var clock := root.get_node("LagComp")
	var home := e.global_position.x
	var prey := _victim()
	await _quiet(e)
	_check(not prey.alive and not prey.view_info()["gone"], "klient: %s zabity u hosta ginie i u niego" % prey.name)
	await _until(func(): return absf(e.global_position.x - home) < 0.5, 4.0)
	var stood := 0.0          # s pozy szarży, zanim ruszył z miejsca
	var from := NAN
	var ran := 0
	var rest := 0             # klatek w miejscu, zanim ruszył
	var gap := INF
	var coil := 0.0           # s zapowiedzi, zanim ruszył
	var coil_from := NAN
	var crept := 0.0
	var back := 0             # klatek drugiej połowy zapowiedzi, w których model patrzy od dźwięku
	var way := 0.0
	var end := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < end:
		await physics_frame
		var info: Dictionary = e.view_info()
		var x := e.global_position.x
		if ran == 0 and absf(x - home) < 1.0:
			rest += 1
		if int(info["sp"]) == 4:
			gap = x - wall - (e._def["size"] as Vector2).x * 0.5
			break
		if int(info["mind"]) == Mind.COIL:
			if is_nan(coil_from):
				coil_from = clock.view_t()
			coil = clock.view_t() - coil_from
			way = float(info["way"])
			if coil <= 0.18:                       # potem obraz przechodzi już do pierwszej paczki ruchu, a stan bierze z poprzedniej
				crept = maxf(crept, absf(x - home))
			back += 1 if e._view_facing != way and coil > 0.05 else 0
		else:
			coil_from = NAN
		if String(info.get("anim", "")) == "run":
			ran += 1
			if is_nan(from):
				from = clock.view_t()
			if absf(x - home) < 1.0:
				stood = clock.view_t() - from
	_check(coil >= 0.18 and way < 0.0 and crept <= 1.0, "klient: zapowiedź szarży w miejscu (%.2f s, ≥ 0,18; ruch w tym czasie %.1f px, ≤ 1) i strona dźwięku (%+.0f)" % [coil, crept, way])
	_check(back == 0, "klient: w zapowiedzi patrzy w stronę dźwięku (tyłem %d klatek)" % back)
	_check(rest >= 10, "klient: patrzył już przed szarżą (%d klatek w miejscu)" % rest)
	_check(ran >= 10, "klient: widzi pozę szarży (%d klatek)" % ran)
	_check(stood <= 0.04, "klient: poza szarży razem z ruchem (w miejscu %.3f s, ≤ 0,04)" % stood)
	_check(gap <= 5.0, "klient: ogłuszenie i pył przy ścianie (przód ciała %.1f px od niej, ≤ 5)" % gap)
	from = clock.view_t()
	await _until(func(): return int(e.view_info()["sp"]) != 4, 6.0)
	var t: float = clock.view_t() - from
	_check(t >= 0.75 and t <= 1.1, "klient: ogłuszony %.2f s (0,75–1,1)" % t)
	_check(int(e._beh.slams) == 1, "klient: łomot i pył uderzenia dokładnie raz (%d)" % int(e._beh.slams))
