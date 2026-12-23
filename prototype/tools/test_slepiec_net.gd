extends SceneTree
## Ślepiec w sieci (raport Slepiec-AAA L1, 1.7.990): dwa procesy ENet na z1_m2 bez bota. Host zwabia go hałasem pod ścianę, a klient patrzy na model:
## poza szarży zaczyna się razem z ruchem, a uderzenie i ogłuszenie przychodzą, gdy obraz jest przy ścianie. Obraz klienta jest ok. 0,1 s za serwerem,
## więc stan wzięty prosto z paczki pokazywał uderzenie w powietrzu, do 17 px przed murem. Czasy z zegara serwera (`LagComp.view_t`), bo na zajętym
## komputerze obraz idzie wolniej niż klatki. Uruchamia `test_net_session.sh`.

const WHO := "Slepiec1"
const TRIES := 3
const HEAD_START := 4.0       ## s: host czeka, aż klient wczyta mapę i zobaczy Ślepca w spoczynku; inaczej test zaczynał się w środku szarży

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
	await create_timer(HEAD_START).timeout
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
	await create_timer(3.0).timeout

func _client(e: Node2D) -> void:
	var wall := _wall(e.global_position, -1.0)
	var clock := root.get_node("LagComp")
	var home := e.global_position.x
	var stood := 0.0          # s pozy szarży, zanim ruszył z miejsca
	var from := NAN
	var ran := 0
	var rest := 0             # klatek w miejscu, zanim ruszył
	var gap := INF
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
		if String(info.get("anim", "")) == "run":
			ran += 1
			if is_nan(from):
				from = clock.view_t()
			if absf(x - home) < 1.0:
				stood = clock.view_t() - from
	_check(rest >= 10, "klient: patrzył już przed szarżą (%d klatek w miejscu)" % rest)
	_check(ran >= 10, "klient: widzi pozę szarży (%d klatek)" % ran)
	_check(stood <= 0.04, "klient: poza szarży razem z ruchem (w miejscu %.3f s, ≤ 0,04)" % stood)
	_check(gap <= 5.0, "klient: ogłuszenie i pył przy ścianie (przód ciała %.1f px od niej, ≤ 5)" % gap)
	from = clock.view_t()
	await _until(func(): return int(e.view_info()["sp"]) != 4, 6.0)
	var t: float = clock.view_t() - from
	_check(t >= 0.75 and t <= 1.1, "klient: ogłuszony %.2f s (0,75–1,1)" % t)
	_check(int(e._beh.slams) == 1, "klient: łomot i pył uderzenia dokładnie raz (%d)" % int(e._beh.slams))
