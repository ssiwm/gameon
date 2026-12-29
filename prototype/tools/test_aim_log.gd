extends SceneTree
## Celność w dzienniku sesji (session_log.gd `note_shot`, pole `players[id].aim`): prawdziwe strzały z kontrolera broni bez okna, najpierw gospodarza na
## placu wysoko nad mapą, potem klienta w drugim procesie. Każda próba to osobna misja, a liczby pochodzą z zapisanego wiersza `mission_end`.
##  - jeden strzał to najwyżej jedno trafienie: śrut, przebicie, szyna, granat z kasetami, wiązka przez dwóch wrogów; pudło i skrzynia — zero;
##  - słaby punkt: głowa i brzuch Łupacza, też najwyżej raz na strzał; dym, cios, granat ręczny i płomień nie są strzałami; zwłoki bossa się nie liczą;
##  - mysz → pad → klawiatura w trakcie misji, sekundy walki bez długich przerw, upadek ze sposobem celowania, bot poza graczami;
##  - restart misji i koniec sesji zerują liczniki, a pocisk sprzed restartu nie trafia w nowej próbie;
##  - klient, który dołączył w trakcie: „pad” i zmiana na mysz dochodzą do hosta przed strzałem; zły kod i zgłoszenie za kogoś innego są odrzucone.
##   godot --headless --path prototype -s tools/test_aim_log.gd -- --host --mission=z1_m1 --port=N
##   → ostatni wiersz: [AIM-LOG] PASS / FAIL (n). Klienta test uruchamia sam, na tym samym porcie.
const Weapons := preload("res://scripts/weapons.gd")
const Parts := preload("res://scripts/parts.gd")
const Layers := preload("res://scripts/layers.gd")

const DIR := "user://aim_log_test"
const YARD := Vector2(0.0, -6000.0)                 ## px: plac prób wysoko nad mapą, sama podłoga
const MANY := 1.0e6
const STEP := 1.0 / 60.0
const CLIENT_SEC := 150.0                           ## najdłuższy przebieg klienta razem z wczytaniem mapy (wolne CI)

var SessionLog: GDScript                            ## nie `preload`: skrypt woła autoloady, a te wstają po teście
var Actions: GDScript
var Combat: GDScript
var _fails := 0
var _main: Node
var _mission: Node
var _me: Node2D
var _wc: Node
var _spawned: Array[Node] = []
var _serial := 0
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String, info := "") -> void:
	print("[AIM-LOG] %s  %s%s" % ["PASS" if cond else "FAIL", msg, "" if cond or info == "" else "  (%s)" % info])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()

func _until(cond: Callable, sec: float) -> bool:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true

func _human(mine: bool) -> Node2D:
	for q in get_nodes_in_group("players"):
		if not q.is_bot and not q.is_queued_for_deletion() and q.is_multiplayer_authority() == mine:
			return q
	return null

func _run() -> void:
	SessionLog = load("res://scripts/session_log.gd")
	Actions = load("res://scripts/actions.gd")
	Combat = load("res://scripts/combat.gd")
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_main)
	current_scene = _main
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)
	var client := "--client" in OS.get_cmdline_user_args()
	var ready := await _until(func() -> bool:
		_me = _human(true)
		return _me != null and get_first_node_in_group("level") != null and (not client or _human(false) != null), 90.0)
	if ready:
		_wc = _me.get("weapons")
		_mission = _main.get("mission")
		root.get_node("Director").set_process(false)
		for e in get_nodes_in_group("enemies"):
			e.process_mode = Node.PROCESS_MODE_DISABLED
	if client:
		if ready:
			await _as_client()
	else:
		_ok(ready, "gra wystartowała i jest gracz", "zajęty port?")
		if ready:
			await _as_host()
		_ok(_errors.list.is_empty(), "bez błędów skryptów", str(_errors.list.slice(0, 3)))
		print("[AIM-LOG] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").call("quit_game", 0 if _fails == 0 and _errors.list.is_empty() else 1)

# ---------------------------------------------------------------- plac

func _as_host() -> void:
	SessionLog.enabled = true
	SessionLog.dir = DIR
	var floor_body := StaticBody2D.new()
	floor_body.collision_layer = Layers.WORLD
	var cs := CollisionShape2D.new()
	cs.shape = RectangleShape2D.new()
	(cs.shape as RectangleShape2D).size = Vector2(900.0, 20.0)
	floor_body.add_child(cs)
	floor_body.position = YARD + Vector2(0.0, 10.0)
	_main.add_child(floor_body)
	await _until(func() -> bool: return _me.call("is_on_floor"), 10.0)             # w powietrzu broń ma większy rozrzut
	_wc.set_physics_process(false)                      # tiki wiązki i płomienia daje próba
	_stand()
	await _single_shots()
	await _not_shots()
	await _devices()
	await _bot()
	await _resets()
	await _with_client()
	SessionLog.reset_for_test()                         # zwalnia plik (inaczej Windows nie da go skasować)
	for f in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute("%s/%s" % [ProjectSettings.globalize_path(DIR), f])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(DIR))

## Gospodarz stoi na placu i nic nie robi sam: celuje i strzela próba.
func _stand() -> void:
	_me.set_physics_process(false)
	_me.global_position = YARD
	_me.set("velocity", Vector2.ZERO)
	_me.set("aim_dir", Vector2.RIGHT)
	_aim_with("mouse")

func _aim_with(mode: String) -> void:
	_me.set("aim_by_mouse", mode == "mouse")
	Actions.pad_mode = mode == "pad"

func _frames(n: int) -> void:
	for i in n:
		await physics_frame

## Nieruchomy wróg `x` px przed gospodarzem, stopami `y` px pod jego stopami.
func _enemy(kind: String, x: float, y := 0.0, hp := MANY) -> Node2D:
	_serial += 1
	var lvl := get_first_node_in_group("level") as Node2D
	lvl.call("_add_enemy", "AimLog%d" % _serial, kind, lvl.to_local(YARD + Vector2(x, y)))
	var e := lvl.get_node("AimLog%d" % _serial) as Node2D
	_freeze(e)
	e.set("hp", hp)
	e.set("_max_hp", maxf(hp, 1.0))
	_spawned.append(e)
	return e

## Bez własnego ruchu i decyzji, ale nadal do trafienia (PROCESS_MODE_DISABLED zdjąłby ciało z fizyki).
func _freeze(e: Node) -> void:
	e.process_mode = Node.PROCESS_MODE_INHERIT
	e.set_physics_process(false)
	e.set_process(false)

func _crate(x: float) -> void:
	var pr: RigidBody2D = (load("res://scripts/prop.gd") as GDScript).new()
	pr.set("kind", "crate")
	pr.freeze = true
	pr.position = YARD + Vector2(x, -1.0)
	_main.add_child(pr)
	_spawned.append(pr)

func _clear() -> void:
	for n in _spawned + get_nodes_in_group("pickups") + get_nodes_in_group("fire_patches"):
		if is_instance_valid(n):
			n.queue_free()
	_spawned.clear()
	await _frames(2)

## Strzał gospodarza prawdziwą drogą kontrolera, z lotem do końca.
func _shoot(w: int, dir := Vector2.RIGHT, build := 0) -> void:
	_me.set("aim_dir", dir)
	_wc.call("cool")
	_wc.call("_fire_shot", Weapons.def_build(w, build))
	await physics_frame
	while not get_nodes_in_group("projectiles").is_empty():
		await physics_frame

## Spust przytrzymany `sec` s: właściciel i serwer tikają razem, jak w kroku gry (wiązka, płomień).
func _hold(w: int, sec: float) -> void:
	_wc.get("loadout")[0] = w
	_wc.set("slot", 0)
	_wc.get("mags")[w] = Weapons.def(w).mag
	_wc.set("state", 0)
	_wc.set("cd", 0.0)
	_wc.set("sim_fire", true)
	for i in roundi(sec / STEP):
		_wc.call("tick_local", STEP, false)
		_wc.call("_physics_process", STEP)
	_wc.set("sim_fire", false)
	_wc.call("tick_local", STEP, false)
	_wc.call("_physics_process", STEP)

## Jedna misja: `what` strzela, a wynik to wiersz `mission_end` z pliku dziennika.
func _attempt(what: Callable) -> Dictionary:
	_mission.call("log_start")
	await what.call()
	return await _end()

func _end() -> Dictionary:
	_mission.call("log_end", "quit", "test")
	root.get_node("NoiseMgr").call("calm")
	await _clear()
	return _last("mission_end")

func _last(ev: String) -> Dictionary:
	var out := {}
	for l in FileAccess.get_file_as_string(SessionLog.path).split("\n", false):
		var row: Dictionary = JSON.parse_string(l)
		if row["ev"] == ev:
			out = row
	return out

func _aim(row: Dictionary, mode: String, id := 1) -> Dictionary:
	return ((row["players"] as Dictionary).get(str(id), {}) as Dictionary).get("aim", {}).get(mode, {})

## [strzały, trafione, w słaby punkt, zabójstwa]
func _nums(row: Dictionary, mode: String, id := 1) -> Array:
	var a := _aim(row, mode, id)
	return ["shots", "hits", "weak", "kills"].map(func(f: String) -> int: return int(a.get(f, 0)))

# ---------------------------------------------------------------- jeden strzał

func _single_shots() -> void:
	var smoke := 0
	while Weapons.def_build(Weapons.GNIEW4, smoke).payload != "smoke":
		smoke += 1
	var cluster := Weapons.build_of(0, Parts.encode_ids("gniew4", ["g4_cluster"]))
	var lob := Vector2.RIGHT.rotated(deg_to_rad(-10.0))                      # granat uzbraja się po 80 px, spada ok. 155 px dalej
	# [co, broń, części i nabój, kierunek, [wróg, x, y, hp]…, [strzały, trafione, w słaby punkt, zabójstwa], obrażenia ponad]
	for c: Array in [
		["śrut: kilka śrucin w jednym wrogu", Weapons.SRUT8, 0, Vector2.RIGHT, [["wolek", 30.0, 0.0, MANY]], [1, 1, 0, 0], 2.5 * Weapons.def(Weapons.SRUT8).damage],
		["pudło ze śrutu", Weapons.SRUT8, 0, Vector2.LEFT, [["wolek", 30.0, 0.0, MANY]], [1, 0, 0, 0], -1.0],
		["kula przez dwóch wrogów", Weapons.M83, 0, Vector2.RIGHT, [["trzosek", 40.0, 0.0, 1.0], ["trzosek", 70.0, 0.0, 1.0]], [1, 1, 0, 2], 0.0],
		["szyna przez trzech", Weapons.WIDMO1, 0, Vector2.RIGHT, [["trzosek", 40.0, 0.0, 1.0], ["trzosek", 60.0, 0.0, 1.0], ["trzosek", 80.0, 0.0, 1.0]], [1, 1, 0, 3], 0.0],
		["granat: wybuch między dwoma", Weapons.GNIEW4, 0, lob, [["trzosek", 175.0, 0.0, 1.0], ["trzosek", 188.0, 0.0, 1.0]], [1, 1, 0, 2], 0.0],
		["granat z kasetami w jednego", Weapons.GNIEW4, cluster, lob, [["wolek", 170.0, 0.0, MANY]], [1, 1, 0, 0], Weapons.def_build(Weapons.GNIEW4, cluster).blast_damage],
		["kula w głowę", Weapons.M83, 0, Vector2.RIGHT, [["wolek", 40.0, 17.0, MANY]], [1, 1, 1, 0], 0.0],
		["śrut w głowę: słaby punkt też raz", Weapons.SRUT8, 0, Vector2.RIGHT, [["wolek", 30.0, 17.0, MANY]], [1, 1, 1, 0], 2.5 * Weapons.def(Weapons.SRUT8).damage],
		["nabój dymny to nie strzał", Weapons.GNIEW4, smoke, lob, [["wolek", 60.0, 0.0, MANY]], [0, 0, 0, 0], -1.0],
	]:
		var row := await _attempt(func() -> void:
			for e: Array in c[4]:
				_enemy(e[0], e[1], e[2], e[3])
			await _frames(2)
			await _shoot(c[1], c[3], c[2])
			await _frames(25))                                                     # kasety wybuchają do 0,24 s po granacie
		var got := _nums(row, "mouse")
		var dmg := float(_aim(row, "mouse").get("dmg", 0.0))
		var gun: Dictionary = row["weapons"].get(Weapons.def(c[1]).key, {})
		_ok(got == c[5] and dmg > float(c[6]), "%s: %s" % [c[0], c[5]], "%s, obrażenia %d" % [got, dmg])
		_ok(int(gun.get("hits", -1)) == (int(c[5][1]) if int(c[5][0]) > 0 else -1), "…i tyle samo w `weapons`", str(gun))
	var crate := await _attempt(func() -> void:
		_crate(40.0)
		await _frames(2)
		await _shoot(Weapons.M83))
	_ok(_nums(crate, "mouse") == [1, 0, 0, 0] and int(crate["weapons"]["m83"]["dmg"]) > 0, "skrzynia to pudło, choć dostała obrażenia", str(crate["weapons"]))
	var belly := await _attempt(func() -> void:
		var mole := _enemy("lupacz", 40.0, -6.0)
		mole.set("_sp", mole.get("_beh").SP_BELLY)
		await _frames(2)
		await _shoot(Weapons.SRUT8))
	_ok(_nums(belly, "mouse") == [1, 1, 1, 0], "brzuch Łupacza to słaby punkt", str(_nums(belly, "mouse")))

# ---------------------------------------------------------------- co nie jest strzałem

func _not_shots() -> void:
	_mission.call("_stat", _me)                         # wpis gracza jest, więc brak `aim` nie bierze się z braku gracza
	var row := await _attempt(func() -> void:
		_enemy("wolek", 24.0)
		await _frames(2)
		_hold(Weapons.HKM9, 0.5)
		Combat.explode(self, YARD + Vector2(24.0, -10.0), 48.0, 50.0, 1, Weapons.GNIEW4, true, false, "frag")
		_wc.call("cool")
		_wc.call("try_melee")
		for i in 40:
			_wc.call("tick_local", STEP, false))
	var guns: Dictionary = row["weapons"]
	_ok(["maczeta", "hkm9", "frag"].all(func(k: String) -> bool: return int(guns.get(k, {}).get("dmg", 0)) > 0 and not guns[k].has("hits")),
		"maczeta, płomień i granat ręczny ranią, ale nie mają celności", str(guns))
	_ok((row["players"] as Dictionary).has("1") and not row["players"]["1"].has("aim"), "…i gracz bez strzału nie ma pola `aim`", str(row["players"]))
	row = await _attempt(func() -> void:
		_enemy("trzosek", 40.0)
		_enemy("trzosek", 60.0)
		await _frames(2)
		_hold(Weapons.LR7, 1.0))
	var got := _nums(row, "mouse")
	var ticks := int(row["weapons"]["lr7"]["shots"])
	_ok(absi(int(got[0]) - 10) <= 1 and got[1] == got[0] and absi(ticks - int(got[0])) <= 1, "wiązka przez dwóch wrogów: sekunda to ok. 10 strzałów, każdy trafia raz",
		"%s, w weapons.shots %d" % [got, ticks])
	row = await _attempt(func() -> void:
		var nr: int = SessionLog.note_shot(1, "m83", SessionLog.AIM_MOUSE)
		SessionLog.note_shot_hit(nr, 1, "m83", false, 0.0, true))
	_ok(_nums(row, "mouse") == [1, 0, 0, 0], "kula w zwłoki bossa (zabity, bez obrażeń) to pudło", str(_nums(row, "mouse")))
	row = await _attempt(func() -> void:
		var old: int = SessionLog.note_shot(1, "m83", SessionLog.AIM_MOUSE)
		for i in SessionLog.SHOTS_KEPT:
			SessionLog.note_shot(1, "p64", SessionLog.AIM_PAD)
		SessionLog.note_shot_hit(old, 1, "m83", false, 5.0, false))
	_ok(_nums(row, "mouse") == [1, 0, 0, 0] and _nums(row, "pad")[1] == 0, "strzał starszy niż pierścień nie idzie na konto cudzego", str(row["players"]))

# ---------------------------------------------------------------- sposób celowania

func _devices() -> void:
	var t := [0.0]
	var row := await _attempt(func() -> void:
		_enemy("wolek", 40.0)
		await _frames(2)
		var first := Time.get_ticks_msec()
		await _shoot(Weapons.M83)
		await _shoot(Weapons.M83, Vector2.LEFT)
		_aim_with("pad")
		await _shoot(Weapons.M83)
		await _shoot(Weapons.P64)
		_aim_with("keys")
		first = Time.get_ticks_msec() - first
		await _shoot(Weapons.M83, Vector2.LEFT)
		t[0] = first / 1000.0
		Input.action_press("aim_right")                 # drążek przy klawiaturze w ręku: celuje drążek
		SessionLog._aim_last[1] -= 60000                # minuta bez strzału: marsz albo łup
		await _shoot(Weapons.M83)
		Input.action_release("aim_right"))
	_aim_with("mouse")
	_ok(_nums(row, "mouse") == [2, 1, 0, 0] and _nums(row, "pad") == [3, 3, 0, 0] and _nums(row, "keys") == [1, 0, 0, 0],
		"mysz, pad i klawiatura w jednej misji osobno", str(row["players"]["1"]["aim"]))
	var guns: Dictionary = _aim(row, "pad")["guns"]
	_ok(int(guns["m83"]["shots"]) == 2 and int(guns["p64"]["shots"]) == 1 and int(row["weapons"]["m83"]["hits"]) == 3 and int(row["weapons"]["p64"]["hits"]) == 1,
		"…i osobno dla broni", str(guns))
	var s := float(_aim(row, "mouse")["s"]) + float(_aim(row, "pad")["s"]) + float(_aim(row, "keys")["s"])
	_ok(absf(s - 10.0 - t[0]) <= 0.6, "sekundy walki: 5 s przed pierwszym strzałem i 5 z minutowej przerwy, reszta jak na zegarze",
		"%.1f s, strzały trwały %.1f s" % [s, t[0]])
	row = await _attempt(func() -> void:                # wiązka zgłasza zmianę we własnym tiku, nie w `_fire_shot`; ostatni strzał oddał pad
		_enemy("wolek", 40.0)
		await _frames(2)
		_aim_with("keys")
		_hold(Weapons.LR7, 0.3))
	_ok(int(_nums(row, "keys")[0]) >= 2 and row["players"]["1"]["aim"].size() == 1, "wiązka po zmianie na klawiaturę: od pierwszego tiku", str(row["players"]["1"]["aim"]))
	row = await _attempt(func() -> void:
		_aim_with("pad")
		await _shoot(Weapons.P64)
		_me.call("_go_down")
		await _until(func() -> bool: return _last("down").get("who", "") == "P1", 5.0))
	_ok(_last("down").get("aim", "") == "pad", "upadek zna sposób celowania", str(_last("down")))
	_me.call("_respawn", 3)
	_stand()

# ---------------------------------------------------------------- bot

func _bot() -> void:
	var bot: Node2D = null
	for q in get_nodes_in_group("players"):
		if q.is_bot:
			bot = q
	_ok(bot != null, "jest bot")
	if bot == null:
		return
	bot.process_mode = Node.PROCESS_MODE_DISABLED
	bot.global_position = YARD
	var row := await _attempt(func() -> void:
		_enemy("wolek", 40.0)
		await _frames(2)
		bot.weapons.set("cd", 0.0)
		bot.weapons.set("state", 0)
		_ok(bot.weapons.bot_fire(Vector2.RIGHT), "bot strzelił")
		await _shoot(Weapons.M83, Vector2.LEFT))
	_ok(int(row["weapons"]["m83"]["hits"]) == 1 and int(row["weapons"]["m83"]["shots"]) == 2, "strzał bota liczy się w `weapons`", str(row["weapons"]))
	_ok(_nums(row, "mouse") == [1, 0, 0, 0] and not (row["players"] as Dictionary).has(str(bot.player_id)), "…a w celności graczy nie", str(row["players"]))
	bot.global_position = _main.get("level").call("spawn_for", 2)

# ---------------------------------------------------------------- zerowanie

func _resets() -> void:
	var twice := func() -> void:
		_enemy("wolek", 40.0)
		await _frames(2)
		await _shoot(Weapons.M83)
	await _attempt(twice)
	_ok(_nums(await _attempt(twice), "mouse") == [1, 1, 0, 0], "następna misja liczy od zera")
	# restart z kulą w locie: prawdziwy restart po wipe, wróg wraca na swoje miejsce i kula go dosięga
	_mission.call("log_start")
	_enemy("wolek", 150.0)
	await _frames(2)
	_wc.call("cool")
	_wc.call("_fire_shot", Weapons.def(Weapons.CIEGNO6))
	await physics_frame
	_main.call("_restart_mission", false)
	while not get_nodes_in_group("projectiles").is_empty():
		await physics_frame
	var bolt := await _end()
	_ok(int(bolt["weapons"].get("ciegno6", {}).get("dmg", 0)) > 0 and _nums(bolt, "mouse") == [0, 0, 0, 0],
		"bełt sprzed restartu trafia, ale nie w celności nowej próby", str(bolt["weapons"]))
	_stand()
	_mission.call("log_start")
	await _shoot(Weapons.M83)
	SessionLog.reset_session()
	_ok(not SessionLog.recording() and SessionLog._aim.is_empty() and SessionLog._weapons.is_empty(), "koniec sesji: bez misji i bez liczników")
	SessionLog.mission_start({})
	SessionLog.mission_end({"players": {1: {}}})
	_ok(not _last("mission_end")["players"]["1"].has("aim"), "…i następna sesja nie dostaje cudzej celności")

# ---------------------------------------------------------------- dwa procesy

## Klient strzela z padem, aż gospodarz odpowie trafieniem, potem z myszą, wtrącając oszustwa, aż do drugiego trafienia.
func _with_client() -> void:
	var port := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--port="):
			port = a
	var target: Node2D = null
	for e in get_nodes_in_group("enemies"):
		if e.get("kind") == "trzosek":                       # bez String(): gniazda i Stalker nie mają `kind`
			target = e
	_freeze(target)
	_mission.call("log_start")
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "tools/test_aim_log.gd", "--",
		"--join=127.0.0.1", port, "--client"])
	var end := Time.get_ticks_msec() + int(CLIENT_SEC * 1000.0)
	await _until(func() -> bool: return _human(false) != null and bool(_human(false).get("_synced")), CLIENT_SEC)
	var q := _human(false)
	_ok(q != null, "klient dołączył w trakcie misji")
	if q != null:
		await _watch_client(q, target)
	await _until(func() -> bool: return not OS.is_process_running(pid), maxf(5.0, float(end - Time.get_ticks_msec()) / 1000.0))
	if OS.is_process_running(pid):
		OS.kill(pid)
	else:
		_ok(OS.get_process_exit_code(pid) == 0, "klient skończył bez błędu")

func _watch_client(q: Node2D, target: Node2D) -> void:
	var id := int(q.get("player_id"))
	var w: Node = q.get("weapons")
	var own: int = _wc.get("srv_aim")
	var seen: Array[int] = []                           # sposób celowania, który host zna przy kolejnych strzałach klienta
	var shots := func(n: int) -> bool:
		target.set("hp", MANY)
		target.global_position = q.global_position + Vector2(0.0, -5.0) + (q.get("aim_dir") as Vector2) * 40.0
		while seen.size() < int(w.get("srv_shots")):
			seen.append(int(w.get("srv_aim")))
		return seen.size() >= n
	_ok(await _until(shots.bind(4), 60.0) and seen.all(func(m: int) -> bool: return m == SessionLog.AIM_PAD), "klient z padem: host wie to od pierwszego strzału", str(seen))
	var pads := seen.size()
	q.call("deliver_hit", 1, q.global_position, "trzosek")
	await _until(func() -> bool:
		shots.call(0)
		return seen.has(SessionLog.AIM_MOUSE), 60.0)
	var from := seen.find(SessionLog.AIM_MOUSE)
	_ok(from >= pads and await _until(shots.bind(from + 8), 60.0) and seen.slice(from).all(func(m: int) -> bool: return m == SessionLog.AIM_MOUSE),
		"zmiana na mysz w trakcie, a zły kod niczego potem nie psuje", str(seen))
	_ok(int(_wc.get("srv_aim")) == own, "zgłoszenie za gospodarza odrzucone", "%d zamiast %d" % [_wc.get("srv_aim"), own])
	q.call("deliver_hit", 1, q.global_position, "trzosek")
	await _until(func() -> bool: return _human(false) == null, 60.0)
	var row := await _end()
	var pad := _nums(row, "pad", id)
	var mouse := _nums(row, "mouse", id)
	_ok(pad[0] >= pads and pad[1] > 0 and mouse[0] >= 8 and mouse[1] > 0 and _aim(row, "keys", id).is_empty(),
		"w dzienniku celność klienta z padem i z myszą, choć już wyszedł", "pad %s, mysz %s" % [pad, mouse])

## Prawdziwe wejścia: prawy drążek, a potem ruch myszy. Spust trzyma cały czas.
func _as_client() -> void:
	await _until(func() -> bool: return _me.call("is_on_floor"), 10.0)
	var seq := int(_me.get("hit_seq"))
	_stick(1.0)
	await _until(func() -> bool: return Actions.pad_mode, 5.0)
	_wc.set("sim_fire", true)
	await _hit(seq + 1)
	_stick(0.0)
	var motion := InputEventMouseMotion.new()
	motion.position = root.get_final_transform() * (_me.get_global_transform_with_canvas() * Vector2(80.0, -12.0))
	motion.relative = Vector2(20.0, 0.0)
	Input.parse_input_event(motion)
	var fired := [0]
	_wc.connect("shot", func(_w: int) -> void: fired[0] += int(_me.get("aim_by_mouse")))
	await _until(func() -> bool: return fired[0] >= 2, 30.0)
	for mode: int in [-1, 3, 99]:
		_wc.rpc_id(1, "_aim_request", mode)
	_human(false).get("weapons").rpc_id(1, "_aim_request", SessionLog.AIM_KEYS)
	await _hit(seq + 2)

func _stick(x: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = JOY_AXIS_RIGHT_X
	e.axis_value = x
	Input.parse_input_event(e)

## Czeka na trafienie numer `seq` od gospodarza; do tego czasu klient jest zdrowy i wrażliwy.
func _hit(seq: int) -> void:
	await _until(func() -> bool:
		_me.set("hp", _me.call("max_hp"))
		_me.set("_invuln", 0.0)
		return int(_me.get("hit_seq")) >= seq, 90.0)
