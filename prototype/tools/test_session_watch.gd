extends SceneTree
## Dziennik widzi przestoje, awarie i błędy, a tester odsyła jeden plik (session_log.gd, run_mark.gd, error_tap.gd, report_pack.gd):
## `freeze` — klatka 1,3 s daje dokładnie jeden wiersz z miejscem, fazą i różnicą liczników, klatki pod planszą żadnego, zmiana mapy w środku
## klatki nie udaje miejsca w misji, limit działa, Alt+Tab, uśpienie i powrót do menu mają `cause` (chyba że klatkę zjadła zmierzona praca gry),
## a `perf` mówi, gdzie był najdłuższy skok, i nie liczy pauzy jako klatki; znacznik pracy — czyste wyjście nic nie zostawia, porzucony daje opis
## awarii i kopię logu silnika (całą, także gdy druga gra zabrała plik w trakcie), żywy drugi proces nic, uszkodzony nie robi błędu; `error` —
## jeden wiersz na różny błąd, z licznikiem, także z innego wątku; paczka — da się otworzyć, ma komplet, nie ma danych osobowych i przeżywa
## przebudowę menu oraz zamknięcie gry w trakcie pakowania.
## Na końcu prawdziwa gra w osobnym procesie: zgłasza podłożoną awarię, w wierszu `system` mówi, że to gra debug ze źródeł (raporty liczą
## płynność takich dzienników osobno), i po czystym wyjściu nie zostawia własnego znacznika.
##   godot --headless --path prototype -s tools/test_session_watch.gd     → ostatni wiersz: [WATCH-TEST] PASS / FAIL
## „ERROR: [WATCH-TEST] …” w logu jest celowe: sprawdza, że logger naprawdę wisi na silniku.

const BASE := "user://watchtest"
const RUN_MARK := "res://scripts/run_mark.gd"

## Gra z żywym znacznikiem w osobnym procesie: mały projekt z samym run_mark.gd wstaje w ułamku sekundy, cała gra potrzebuje kilkunastu.
## Argumenty: katalog znacznika, nazwa, sekundy do czystego wyjścia.
const HOLD := """extends SceneTree
var _n := 0
func _initialize() -> void:
	var mark: GDScript = load("res://run_mark.gd")
	var a := OS.get_cmdline_user_args()
	mark.begin(a[0], {"start": a[1], "map": "z1_m3"})
	var t := Timer.new()
	t.wait_time = 0.1
	t.autostart = true
	t.timeout.connect(func() -> void:
		_n += 1
		mark.note({"n": _n})
		print("%s row %d" % [a[1], _n])
		if _n >= int(a[2]) * 10:
			mark.finish()
			quit())
	root.add_child(t)
"""

class FakeMission extends Node:
	var kind := "nests"
	var phase := 1

class FakeScene extends Node2D:
	var mission: Node

class FakePlayer extends Node2D:
	var is_bot := false

class FakeView extends Node:
	var map := "menu"
	func shown_map() -> String:
		return map

class FakeLevel extends Node2D:
	var map_id := "z1_m1"

var SessionLog: GDScript
var RunMark: GDScript
var ErrorTap: GDScript
var ReportPack: GDScript
var _view: FakeView
var _fails := 0
var _pipes := PackedInt64Array([10, 20, 30, 40, 50, 100 << 20, 1000])


func _check(name: String, ok: bool, info := "") -> void:
	print("[WATCH-TEST] %s  %s%s" % ["PASS" if ok else "FAIL", name, "" if ok or info == "" else "  — " + info])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	SessionLog = load("res://scripts/session_log.gd")
	RunMark = load(RUN_MARK)
	ErrorTap = load("res://scripts/error_tap.gd")
	ReportPack = load("res://scripts/report_pack.gd")
	_rm_tree(BASE)
	ProjectSettings.set_setting(RunMark.LOG_SETTING, BASE + "/logs/godot.log")      # tylko w tym procesie: log silnika podkłada test
	await _freezes()
	_who_played()
	await _errors()
	_marks()
	await _live_process()
	await _pack()
	_real_game()
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	_rm_tree(BASE)
	print("[WATCH-TEST] %s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- przestoje

func _begin(sub: String) -> void:
	SessionLog.reset_for_test()
	RunMark.reset_for_test()
	SessionLog.enabled = true
	SessionLog.dir = "%s/%s" % [BASE, sub]
	SessionLog.start()


func _rows(ev: String) -> Array:
	var out := []
	for l in _text(SessionLog.path).split("\n", false):
		var row: Variant = JSON.parse_string(l)
		if row is Dictionary and row["ev"] == ev:
			out.append(row)
	return out


## Klatki obrazu: widok 3D woła frame() z `_process`, czyli po sygnale process_frame, na którym wisi tick().
func _frames(n: int, map: String, loading := false) -> void:
	for i in n:
		await process_frame
		_view.map = map
		SessionLog.frame(0.0167, map, loading)


## Długa klatka; mapa zmienia się od razu, frame() dowiaduje się o niej dopiero po klatce.
func _long(ms: int, map: String, loading := false) -> void:
	_view.map = map
	OS.delay_msec(ms)
	await _frames(1, map, loading)


func _freezes() -> void:
	var autoloads := root.get_children()          # reżyser i reszta pytaliby podstawionego gracza o rzeczy, których nie ma
	for n in autoloads:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	var scene := FakeScene.new()
	scene.mission = FakeMission.new()
	scene.add_child(scene.mission)
	_view = FakeView.new()
	_view.name = "View3D"
	scene.add_child(_view)
	root.add_child(scene)
	var bot := FakePlayer.new()
	bot.is_bot = true
	var me := FakePlayer.new()
	me.position = Vector2(640.4, 368.0)
	for p in [bot, me]:
		p.add_to_group("players")
		scene.add_child(p)
	current_scene = scene
	SessionLog.fake_counters = func() -> PackedInt64Array: return _pipes.duplicate()
	_begin("freeze")
	await process_frame
	OS.delay_msec(300)                          # powstaje scena główna
	await process_frame
	_view.map = "z1_m2"
	SessionLog.frame(0.133, "z1_m2")            # tyle najwyżej podaje silnik
	_check("klatka, w której powstała scena główna, nie wchodzi do próbki perf", SessionLog._ft.is_empty() and SessionLog._perf_t == 0.0, str(SessionLog._ft))
	await _long(260, "z1_m2")
	var boot := _rows("freeze")
	_check("pierwszy obraz po starcie: wiersz z cause = boot", boot.size() == 1 and boot[0].get("cause") == "boot", str(boot))
	await _frames(5, "z1_m2")

	_pipes[3] += 7                              # w trakcie długiej klatki: 7 potoków przy rysowaniu, 2 siatki, 64 MB i 12 węzłów
	_pipes[1] += 2
	_pipes[5] += 64 << 20
	_pipes[6] += 12
	await _long(1300, "z1_m2")
	_pipes[3] += 90                             # potoki z następnej, krótkiej klatki nie należą do przestoju
	await _frames(5, "z1_m2")
	var got := _rows("freeze").filter(func(r: Dictionary) -> bool: return not r.has("cause") and float(r["ms"]) >= 1000.0)      # wolna maszyna dokłada własne
	_check("klatka 1,3 s: dokładnie jeden wiersz freeze", got.size() == 1, str(got))
	var f: Dictionary = got[0] if not got.is_empty() else {}
	_check("freeze: czas, mapa, faza i miejsce gracza przy tym komputerze", float(f.get("ms", 0)) >= 1290.0 and float(f.get("ms", 0)) < 3000.0
		and f.get("map") == "z1_m2" and f.get("phase") == "BOSS" and f.get("pos") == [640.0, 368.0] and f.has("n") and f.has("up") and f.has("t"), str(f))
	_check("freeze: różnica liczników z tej klatki", f.get("pipes") == {"draw": 7.0, "mesh": 2.0} and f.get("vram") == 64.0 and f.get("nodes") == 12.0, str(f))

	await _frames(1, "z1_m2", true)
	var before := _rows("freeze").size()
	for i in 3:
		await _long(260, "z1_m2", true)
	await _long(260, "z1_m2")                   # ta klatka zaczęła się jeszcze pod planszą
	_check("klatki pod planszą wczytywania: ani jednego wiersza", _rows("freeze").size() == before)

	await _long(300, "z1_m3")                   # dołączający: mapa przychodzi od serwera, zanim wejdzie plansza
	f = _rows("freeze").back()
	_check("mapa zmieniona w trakcie klatki: skąd i dokąd, bez miejsca i fazy", f.get("map") == "z1_m3" and f.get("from") == "z1_m2" and not f.has("pos")
		and not f.has("phase") and not f.has("cause"), str(f))
	await _long(300, "z1_m3")
	f = _rows("freeze").back()
	_check("następna klatka na nowej mapie ma już miejsce", f.get("map") == "z1_m3" and not f.has("from") and f.has("pos"), str(f))

	SessionLog._on_focus()
	await _long(260, "z1_m2")
	_check("Alt+Tab: cause = focus", _last_cause() == "focus", _last_cause())
	_draw_for(300)                              # rysowanie bez potoków: przełączanie pełnego ekranu też je wstrzymuje
	SessionLog._on_focus()
	await _frames(1, "z1_m2")
	_check("Alt+Tab wstrzymuje rysowanie: cause = focus", _last_cause() == "focus", str(_rows("freeze").back()))
	_pipes[3] += 40
	_draw_for(600)
	SessionLog._on_focus()
	await _frames(1, "z1_m2")
	f = _rows("freeze").back()
	_check("Alt+Tab w trakcie kompilacji potoków: to nadal zacięcie, z during", not f.has("cause") and f.get("during") == "focus" and f.get("pipes") == {"draw": 40.0}, str(f))
	SessionLog._on_focus()
	SessionLog.v3d_us += 600000
	await _long(610, "z1_m2")
	f = _rows("freeze").back()
	_check("Alt+Tab w trakcie długiego skryptu widoku 3D: to nadal zacięcie", not f.has("cause") and f.get("during") == "focus" and f.get("v3d") == 600.0, str(f))
	SessionLog._focus_us = -SessionLog.FOCUS_NEAR_US
	SessionLog._tick_us -= 40 * 1000000
	await _frames(1, "z1_m2")
	_check("uśpiony komputer: cause = sleep", _last_cause() == "sleep", _last_cause())
	current_scene = null
	await _long(260, "menu")
	_check("powrót z sesji: cause = scene", _last_cause() == "scene", _last_cause())
	current_scene = scene
	await _frames(5, "z1_m2")

	# próbka `perf`: miejsce i chwila najdłuższej klatki; pauza (węzły stoją, silnik nie) nie jest klatką
	SessionLog._ft.clear()
	SessionLog._max_ms = 0.0
	me.position = Vector2(900, 200)
	await _long(400, "z1_m2")
	var at: float = _now_t()
	me.position = Vector2(20, 20)
	for i in 60:
		await process_frame
		OS.delay_msec(20)
	SessionLog.frame(0.125, "z1_m2")
	SessionLog._perf_t = SessionLog.PERF_EVERY
	await _frames(1, "z1_m2")
	var perf: Dictionary = _rows("perf").back() if not _rows("perf").is_empty() else {}
	_check("perf: max bez pauzy, max_pos i max_t najdłuższej klatki", float(perf.get("max", 0)) >= 399.0 and float(perf.get("max", 0)) < 1100.0
		and perf.get("max_pos") == [900.0, 200.0] and absf(float(perf.get("max_t", -99)) - at) <= 0.3, "%s, chwila %.1f" % [str(perf), at])
	await _long(400, "z1_m3")
	SessionLog._perf_t = SessionLog.PERF_EVERY
	await _frames(1, "z1_m3")
	perf = _rows("perf").back()
	_check("perf: najdłuższa klatka ze zmianą mapy nie ma miejsca", float(perf.get("max", 0)) >= 399.0 and not perf.has("max_pos"), str(perf))
	await _changed_setup()

	# limit: tyle przestojów nie zmieści się w teście, więc cofamy zegar poprzedniej klatki
	for i in SessionLog.FREEZE_LIMIT + 10:
		SessionLog._tick_us -= 300000
		SessionLog.tick()
	var real := _rows("freeze").filter(func(r: Dictionary) -> bool: return not r.has("cause"))
	_check("limit wierszy freeze w sesji", real.size() == SessionLog.FREEZE_LIMIT, str(real.size()))
	for i in SessionLog.FREEZE_ODD_LIMIT + 10:
		SessionLog._on_focus()
		SessionLog._tick_us -= 300000
		SessionLog.tick()
	_check("osobny limit wierszy z cause", _rows("freeze").size() == SessionLog.FREEZE_LIMIT + SessionLog.FREEZE_ODD_LIMIT, str(_rows("freeze").size()))

	var t0 := Time.get_ticks_usec()
	SessionLog.fake_counters = Callable()
	for i in 2000:
		SessionLog.tick()
	print("[WATCH-TEST] koszt tick(): %.1f µs na klatkę" % (float(Time.get_ticks_usec() - t0) / 2000.0))
	var path: String = SessionLog.path
	SessionLog._file = null
	SessionLog._write("next", {})
	_check("dwa dzienniki otwarte w tej samej sekundzie: osobne pliki", SessionLog.path != path and _text(path) != "", SessionLog.path)
	SessionLog.reset_for_test()
	current_scene = null
	scene.free()
	for n in autoloads:
		n.process_mode = Node.PROCESS_MODE_INHERIT

	# prawdziwy widok 3D: po połączeniu na ekranie jest jeszcze lobby, a poziom trzyma pod nim domyślną mapę
	var view: Node = load("res://scripts/view3d.gd").new()
	view._level = FakeLevel.new()
	view._hold = true
	var maps := [view.shown_map()]
	var peer := ENetMultiplayerPeer.new()
	peer.create_server(24936)
	root.multiplayer.multiplayer_peer = peer
	maps.append(view.shown_map())
	view._hold = false
	maps.append(view.shown_map())
	view._curtain = load("res://scripts/load_curtain.gd").new()
	view._curtain._up = true
	view._curtain_key = view.PRE_CURTAIN_KEY
	view._pre_map = "z1_m2"
	maps.append(view.shown_map())
	peer.close()
	root.multiplayer.multiplayer_peer = null
	_check("view3d: „menu” bez sesji i do przyjścia mapy, potem mapa sesji, a pod planszą docelowa", maps == ["menu", "menu", "z1_m1", "z1_m2"], str(maps))
	view._curtain.free()
	view._level.free()
	view.free()


## Klient nie ma wiersza `mission_start`, a jego `system` powstaje, zanim gracz odpowie na pytanie o mikrofon: odpowiedź widać w próbkach `perf`.
func _changed_setup() -> void:
	var voice := root.get_node("Voice")
	var settings := root.get_node("Settings")
	var keep := [voice.enabled, voice.status, voice.sens, settings.fps_idx]
	var seen := []
	for on: bool in [false, true, false]:
		voice.enabled = on or keep[0]
		voice.status = "ON"
		voice.sens = 2
		settings.fps_idx = keep[3] if not on else (keep[3] + 1) % settings.FPS_LIST.size()
		SessionLog._perf_t = SessionLog.PERF_EVERY
		await _frames(1, "z1_m2")
		var perf: Dictionary = _rows("perf").back()
		seen.append([perf.get("mic", ""), perf.has("fps_cap"), perf.has("window")])
	voice.enabled = keep[0]
	voice.status = keep[1]
	voice.sens = keep[2]
	settings.fps_idx = keep[3]
	_check("perf: mikrofon i limit klatek tylko wtedy, gdy są inne niż w wierszu system", seen == [["", false, false], ["HIGH", true, false], ["", false, false]]
		and _rows("system")[0]["mic"] == "OFF", str(seen))
	var was: Dictionary = SessionLog._setup          # okna i vsync bez ekranu nie przełączymy: inny jest wiersz `system`, a nie gra
	SessionLog._setup = {"window": [1, 1], "fullscreen": not was["fullscreen"], "vsync": "?", "fps_cap": -1, "cpu_awake": not was["cpu_awake"], "mic": "?"}
	SessionLog._perf_t = SessionLog.PERF_EVERY
	await _frames(1, "z1_m2")
	var all: Dictionary = _rows("perf").back()
	var want: Dictionary = JSON.parse_string(JSON.stringify(was))          # w dzienniku liczby są ułamkami
	_check("perf: każde pole, które gracz może zmienić po starcie", want.keys().all(func(k: String) -> bool: return SessionLog._setup.has(k) and all.get(k) == want[k]),
		str(want) + " " + str(all))
	SessionLog._setup = was


## Postać można założyć albo zmienić w menu już po wierszu `system`: próba ma tę, która w niej gra.
func _who_played() -> void:
	_begin("who")
	var chars := root.get_node("Characters")
	var keep: String = chars.active_id
	for id: String in ["aa", "bb"]:
		chars.active_id = id
		SessionLog.mission_start({})
	chars.active_id = keep
	var seen := _rows("mission_start").map(func(r: Dictionary) -> String: return str(r.get("char", "?")))
	_check("mission_start: postać, która gra w tej próbie", seen == ["aa", "bb"], str(seen))


## Klatka, w której silnik rysuje przez `ms`.
func _draw_for(ms: int) -> void:
	SessionLog._on_draw()
	OS.delay_msec(ms)
	SessionLog._on_drawn()


func _last_cause() -> String:
	var r := _rows("freeze")
	return str(r.back().get("cause", "")) if not r.is_empty() else ""


func _now_t() -> float:
	return float(Time.get_ticks_msec() - SessionLog._t0) / 1000.0


# ---------------------------------------------------------------- błędy

func _errors() -> void:
	_begin("errors")
	for i in 3:
		push_error("[WATCH-TEST] celowy błąd")
	await process_frame
	await process_frame
	var hooked := _rows("error").filter(func(r: Dictionary) -> bool: return String(r["text"]).contains("celowy błąd"))
	_check("push_error trafia do dziennika raz, z licznikiem i miejscem", hooked.size() == 1 and hooked[0]["n"] == 3.0
		and String(hooked[0]["file"]).ends_with("test_session_watch.gd") and hooked[0]["line"] > 0 and not hooked[0].has("engine"), str(hooked))
	JSON.parse_string("[WATCH-TEST")            # błąd silnika wywołany ze skryptu: miejsce w skrypcie i funkcja silnika
	await process_frame
	await process_frame
	var inner := _rows("error").filter(func(r: Dictionary) -> bool: return String(r.get("engine", "")).contains("parse_string"))
	_check("błąd silnika: miejsce w skrypcie, a w `engine` funkcja silnika", inner.size() == 1 and String(inner[0]["file"]).ends_with("test_session_watch.gd")
		and String(inner[0]["engine"]).contains("json.cpp:"), str(_rows("error")))

	# z innego wątku, w trakcie zapisu z głównego: ten sam błąd 2500 razy
	var tap: Object = SessionLog._tap
	var none: Array[ScriptBacktrace] = []
	var th := Thread.new()
	th.start(func() -> void:
		for i in 2500:
			tap._log_error("_process", "res://scripts/x.gd", 12, "Invalid access to property 'a' on a base object of type 'Nil'.", "", false, 2, none))
	while th.is_alive():
		await process_frame
	th.wait_to_finish()
	tap._log_error("_process", "res://scripts/x.gd", 99, "warning", "", false, 1, none)
	await process_frame
	await process_frame
	var path: String = SessionLog.path
	SessionLog.finish()
	var rows := _file_rows(path, "error").filter(func(r: Dictionary) -> bool: return r.get("file") == "res://scripts/x.gd")
	_check("błąd z innego wątku: kilka wierszy, a ostatni ma pełny licznik", rows.size() >= 1 and rows.size() <= 5 and rows.back()["n"] == 2500.0
		and rows.back()["kind"] == "script" and rows.back()["line"] == 12.0, str(rows))
	SessionLog.reset_for_test()

	var t2: Object = ErrorTap.new()
	for i in 60:
		t2._log_error("f", "core/x.cpp", i, "Condition is true.", "Condition is true.", false, 0, none)
	for i in 5:
		t2._log_error("f", "core/variant/variant_utility.cpp", 1023, "Cannot open file %d" % i, "", false, 0, none)
	var all: Array = t2.drain("z1_m1", true)
	_check("50 różnych błędów, reszta we wspólnym wpisie", all.size() == 51 and all.back()["kind"] == "more" and all.back()["n"] == 15, "%d %s" % [all.size(), str(all.back())])
	var t3: Object = ErrorTap.new()
	for i in 5:
		t3._log_error("push_error", "core/variant/variant_utility.cpp", 1023, "Cannot open file %d" % i, "", false, 0, none)
	t3._log_error("push_error", "core/variant/variant_utility.cpp", 1023, "Other", "", false, 0, none)
	_check("bez miejsca w skrypcie (wersja release) błędy rozróżnia treść, nie liczby w niej", t3.drain("z1_m1").size() == 2)
	var t4: Object = ErrorTap.new()
	for map in ["z1_m1", "z1_m2"]:
		for i in 10:
			t4._log_error("_tick", "res://scripts/a.gd", 5, "x", "", false, 2, none)
		t4.drain(map)
	t4._log_error("_tick", "res://scripts/a.gd", 5, "x", "", false, 2, none)
	all = t4.drain("menu", true)
	_check("wiersz przy wyjściu ma mapę błędu, nie menu", all.size() == 1 and all[0]["n"] == 21 and all[0]["map"] == "z1_m1", str(all))


# ---------------------------------------------------------------- znacznik pracy

func _put(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _own() -> String:
	return "run_%d.json" % OS.get_process_id()


func _marks() -> void:
	var dir := BASE + "/marks"
	RunMark.reset_for_test()
	_check("pierwsze uruchomienie: nic do zgłoszenia", RunMark.begin(dir, {"start": "a", "map": "menu"}).is_empty() and FileAccess.file_exists(dir + "/" + _own()))
	RunMark.note({"map": "z1_m1", "phase": "OBJECTIVE"})
	RunMark.note({"map": "z1_m1", "phase": "OBJECTIVE"})
	_check("znacznik: zapis tylko przy zmianie", _text(dir + "/" + _own()).split("\n", false).size() == 2)
	RunMark.finish()
	_check("czyste wyjście: znacznik znika, następny start nic nie zgłasza", _list(dir).is_empty() and RunMark.begin(dir, {}).is_empty() and RunMark.notice() == "", str(_list(dir)))
	RunMark.reset_for_test()

	var began := int(Time.get_unix_time_from_system()) - 95
	_put(dir + "/2026-01-03_18-00-00.jsonl", '{"ev":"system","t":0.0}\n')
	_put(dir + "/run_99999999.json", '{"build":"1.7.1+abc","start":"2026-01-03T18:00:00","unix":%d,"map":"menu"}\n' % began
		+ '{"build":"1.7.1+abc","start":"2026-01-03T18:00:00","unix":%d,"log":"2026-01-03_18-00-00.jsonl","map":"z1_m2","phase":"BOSS"}\n{"build":"1.7' % began)
	_put(BASE + "/logs/godot.log", "[RUN] 1 2026-01-04T10:00:00\n")
	_put(BASE + "/logs/godot2026-01-03T19.00.00.log", "Godot Engine\n[RUN] 99999999 2026-01-03T18:00:00\nCrashHandlerException: Program crashed with signal 11\n")
	_put(BASE + "/logs/godot2026-01-03T18.00.00.log", "Godot Engine\n[RUN] 99999999 2025-01-03T18:00:00\n")      # ten sam numer procesu, inny start
	var got: Array = RunMark.begin(dir, {})
	var c: Dictionary = got[0] if got.size() == 1 else {}
	_check("porzucony znacznik: opis awarii z ostatniego całego wiersza", c.get("build") == "1.7.1+abc" and c.get("map") == "z1_m2" and c.get("phase") == "BOSS"
		and c.get("log") == "2026-01-03_18-00-00.jsonl" and absf(float(c.get("up", 0)) - 95.0) <= 5.0 and c.get("how") == "crash", str(got))
	_check("kopia logu silnika tamtego uruchomienia obok dzienników", _text(dir + "/" + str(c.get("engine_log", "?"))).contains("Program crashed"))
	_check("stopka menu mówi o awarii", RunMark.notice() != "")
	RunMark.reset_for_test()
	_check("ta sama awaria nie zgłasza się drugi raz", RunMark.begin(dir, {}).is_empty())
	RunMark.reset_for_test()
	_check("log następnej gry nie wchodzi do kopii", not c.has("shared") and not _text(dir + "/" + str(c.get("engine_log", "?"))).contains("[RUN] 1 "), str(c))

	var tap: Object = ErrorTap.new()
	OS.add_logger(tap)
	_put(dir + "/run_99999991.json", "")
	_put(dir + "/run_99999992.json", "{\"map\":\"z1")
	_put(dir + "/run_99999993.json", "[1, 2]\n\n{\"map\":[1],\"phase\":{\"a\":1},\"unix\":\"x\",\"log\":7,\"start\":null}\n")
	var junk := FileAccess.open(dir + "/run_99999994.json", FileAccess.WRITE)
	junk.store_buffer(PackedByteArray([0, 255, 195, 10, 128, 0, 0, 13, 10, 200]))
	junk.close()
	_put(dir + "/run_99999995.json", "{\"done\":true}\n")          # czyste wyjście, tylko plik się nie usunął
	_put(dir + "/run_abc.json", "{}")
	got = RunMark.begin(dir, {})
	OS.remove_logger(tap)
	_check("uszkodzone znaczniki: awaria bez szczegółów i bez błędów, `done` pominięty", got.size() == 5 and tap.drain("", true).is_empty(), "%s %s" % [str(got), str(tap.drain("", true))])
	RunMark.reset_for_test()

	for i in RunMark.KEEP + 6:
		_put(dir + "/crash_2025-01-%02d_10-00-00_5.json" % (i + 1), "{}")
		_put(dir + "/crash_2025-01-%02d_10-00-00_5.log" % (i + 1), "x")
	_put(dir + "/run_99999996.json", "{}")
	RunMark.begin(dir, {})
	var kept := _list(dir).filter(func(f: String) -> bool: return f.begins_with("crash_") and f.ends_with(".json"))
	_check("na dysku zostaje najwyżej %d awarii, najnowsze" % RunMark.KEEP, kept.size() == RunMark.KEEP and not "crash_2025-01-01_10-00-00_5.json" in kept, str(kept.size()))
	RunMark.reset_for_test()


## Dwie gry naraz: znacznik działającego procesu zostaje w spokoju, a po jego zabiciu jest awarią. Druga gra zabiera przy starcie wspólny log silnika,
## więc kopia ma mieć i początek zabitej (sprzed startu drugiej), i to, co wypisała potem.
func _live_process() -> void:
	var dir := ProjectSettings.globalize_path(BASE + "/live")
	var mini := ProjectSettings.globalize_path(BASE + "/mini")
	DirAccess.make_dir_recursive_absolute(dir)
	# katalog użytkownika małego projektu wewnątrz katalogu testu — nic nie zostaje na dysku
	var user := OS.get_user_data_dir().trim_prefix(OS.get_data_dir() + "/") + "/watchtest/mini_user"
	_put(mini + "/project.godot", "config_version=5\n[application]\nconfig/name=\"hold\"\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name=\"%s\"\n" % user
		+ "run/flush_stdout_on_print=true\n")
	_put(mini + "/run_mark.gd", FileAccess.get_file_as_string(RUN_MARK))
	_put(mini + "/hold.gd", HOLD)
	ProjectSettings.set_setting(RunMark.LOG_SETTING, BASE + "/mini_user/logs/godot.log")
	var game := ["--headless", "--path", mini, "-s", "hold.gd", "--"]
	var pid := OS.create_process(OS.get_executable_path(), game + [dir, "first", "90"])
	var mark := "%s/run_%d.json" % [dir, pid]
	var until := Time.get_ticks_msec() + 60000
	while not FileAccess.file_exists(mark) and Time.get_ticks_msec() < until:
		await create_timer(0.1).timeout
	await create_timer(0.3).timeout
	var up := FileAccess.file_exists(mark)
	var got: Array = RunMark.begin(dir, {})
	_check("żywy drugi proces: żadnej awarii, jego znacznik zostaje", up and got.is_empty() and FileAccess.file_exists(mark), "%s %s" % [str(up), str(got)])
	RunMark.reset_for_test()
	var out := []
	OS.execute(OS.get_executable_path(), game + [dir + "/second", "second", "2"], out, true)
	var before := _last_row(str(out[0]), "second")
	await create_timer(1.5).timeout
	OS.kill(pid)
	until = Time.get_ticks_msec() + 20000
	got = []
	while got.is_empty() and Time.get_ticks_msec() < until:          # system zwalnia plik chwilę po śmierci procesu
		await create_timer(0.1).timeout
		got = RunMark.begin(dir, {})
		RunMark.reset_for_test()
	_check("ten sam proces zabity: awaria z jego mapą", got.size() == 1 and got[0]["map"] == "z1_m3", str(got))
	var c: Dictionary = got[0] if not got.is_empty() else {}
	var text := _text(dir + "/" + str(c.get("engine_log", "?")))
	var rows := text.split("another game started here")
	_check("log zabrany przez drugą grę: kopia ma obie części i mówi o tym", c.get("shared", false) and before > 0 and rows.size() == 2
		and rows[0].contains("[RUN] %d first" % pid) and _last_row(rows[0], "first") > 0 and _last_row(rows[1], "first") > _last_row(rows[0], "first") + 10
		and not text.contains(char(0)), "%s, wiersze %d → %d" % [str(c), _last_row(rows[0], "first"), _last_row(rows[rows.size() - 1], "first")])
	ProjectSettings.set_setting(RunMark.LOG_SETTING, BASE + "/logs/godot.log")


## Numer ostatniego wiersza „<nazwa> row N” w tekście (0 — nie ma).
func _last_row(text: String, name: String) -> int:
	var at := text.rfind(name + " row ")
	return text.substr(at + name.length() + 5, 6).to_int() if at >= 0 else 0


# ---------------------------------------------------------------- paczka zgłoszenia

const SECRETS := ["Kowalski", "192.168.1.77", "83.12.200.5", "76561198012345678", "109775241234567890", "2001:db8", "fe80::1", "moj-host", "Nick Gracza",
	"Brien", "Chris"]

func _pack() -> void:
	var dir := BASE + "/pack"
	_rm_tree(BASE + "/logs")
	_begin("pack")
	SessionLog.note("last_row", {"text": "C:\\Users\\Kowalski\\AppData  C:/Users/Kowalski/x 'C:/Users/Kowalski' ok"})
	var now_file: String = String(SessionLog.path).get_file()
	for i in range(1, 9):
		_put(dir + "/2025-01-0%d_10-00-00.jsonl" % i, '{"ev":"pos","pos":[104,368],"v":0.12345678901234567}\n')
	_put(dir + "/crash_2025-01-02_12-00-00_7.json", '{"log":"2025-01-02_10-00-00.jsonl"}\n')
	_put(dir + "/crash_2025-01-02_12-00-00_7.log", "log awarii /home/Kowalski/.local\n")
	_put(BASE + "/logs/godot.log", "[STEAM] initialized (app 480), user Nick Gracza\n[NET] hosting on Steam lobby 109775241234567890\npeer 76561198012345678 192.168.1.77:8910\n"
		+ "WARNING: Rejected invalid peer ID claim from Steam ID 76561198012345678.\n"
		+ "via 83.12.200.5, 2001:db8:0:0:0:0:0:1 fe80::1 GPU driver 32.0.15.6094 build 1.7.1117 10:11:12\n"
		+ "[SESSION] log: C:/Users/O'Brien/AppData/x\nC:\\Users\\O'Brien\nD:/Users/Chris' PC/x\n")
	var holes := FileAccess.open(BASE + "/logs/godot2025-01-01T10.00.00.log", FileAccess.WRITE)      # dwie gry w jednym logu zostawiają zera
	holes.store_buffer("before\n".to_utf8_buffer())
	holes.store_buffer(PackedByteArray([0, 0, 0, 0]))
	holes.store_buffer("after C:\\\\Users\\\\Kowalski\\\\x\n".to_utf8_buffer())
	holes.close()
	var big := FileAccess.open(BASE + "/logs/godot2025-01-02T10.00.00.log", FileAccess.WRITE)
	big.store_line("first line")
	var chunk := "żółw %s\n" % "x".repeat(200)
	for i in 25000:
		big.store_string(chunk)
	big.store_line("last line")
	big.close()
	_put(BASE + "/settings.cfg", "[net]\n\nlast_join_ip=\"moj-host.example.com\"\n\n[game]\n\nquality=2\n")

	var src: Dictionary = ReportPack.sources()
	src["settings"] = BASE + "/settings.cfg"
	src["out"] = BASE + "/out"
	src["home"] = "C:/Users/O'Brien"
	var r: Dictionary = ReportPack.build(src)
	var zip := ZIPReader.new()
	var opened: bool = r["ok"] and zip.open(r["path"]) == OK
	_check("paczka powstała i da się otworzyć", opened, str(r))
	if not opened:
		return
	var names := Array(zip.get_files()).filter(func(n: String) -> bool: return not n.ends_with("/"))
	var want := ["info.txt", "settings.cfg", "logs/godot.log", "logs/godot2025-01-01T10.00.00.log", "logs/godot2025-01-02T10.00.00.log",
		"sessions/crash_2025-01-02_12-00-00_7.json", "sessions/crash_2025-01-02_12-00-00_7.log", "sessions/" + now_file, "sessions/2025-01-02_10-00-00.jsonl",
		"sessions/2025-01-05_10-00-00.jsonl", "sessions/2025-01-06_10-00-00.jsonl", "sessions/2025-01-07_10-00-00.jsonl", "sessions/2025-01-08_10-00-00.jsonl"]
	names.sort()
	want.sort()
	_check("zawartość: 5 najnowszych dzienników, dziennik awarii, logi, ustawienia i opis", names == want, str(names))
	var all := ""
	for n in names:
		all += zip.read_file(n).get_string_from_utf8()
	var leaks := SECRETS.filter(func(s: String) -> bool: return all.contains(s))
	_check("w paczce nie ma adresów, kont, lobby ani nazwy użytkownika", leaks.is_empty(), str(leaks))
	_check("wersja, silnik i sprzęt w info.txt", zip.read_file("info.txt").get_string_from_utf8().contains(String(ProjectSettings.get_setting("application/config/version")))
		and all.contains("CPU: ") and all.contains("GPU: "))
	_check("otwarty dziennik wchodzi w całości do tej chwili", zip.read_file("sessions/" + now_file).get_string_from_utf8().contains("last_row"))
	_check("maska nie rusza liczb, wersji i godzin", all.contains("[104,368]") and all.contains("0.12345678901234567") and all.contains("32.0.15.6094 build 1.7.1117 10:11:12")
		and all.contains("quality=2") and all.contains("<user>' ok") and all.contains("<user>/AppData/x"))
	var hole_text: String = zip.read_file("logs/godot2025-01-01T10.00.00.log").get_string_from_utf8()
	_check("log z zerami w środku czyta się do końca", hole_text.begins_with("before") and hole_text.contains("after"), hole_text)
	var big_text: String = zip.read_file("logs/godot2025-01-02T10.00.00.log").get_string_from_utf8()
	_check("ogromny log wchodzi bez środka", big_text.begins_with("first line") and big_text.strip_edges().ends_with("last line") and big_text.contains("bytes cut")
		and big_text.length() < 5 << 20, str(big_text.length()))
	zip.close()

	# przez wątek, jak z przycisku; stopka po awarii gaśnie dopiero po udanym pakowaniu
	RunMark.crashed = true
	ReportPack.dir = BASE + "/out2"
	ReportPack.start()
	var frames := 0
	var res := {}
	var until := Time.get_ticks_msec() + 30000
	while res.is_empty() and Time.get_ticks_msec() < until:
		await process_frame
		frames += 1
		res = ReportPack.poll()
	_check("pakowanie w wątku: gra rysuje dalej, plik gotowy, stopka gaśnie", res.get("ok", false) and frames >= 2 and FileAccess.file_exists(res["path"])
		and not RunMark.crashed, "%d klatek, %s" % [frames, str(res)])
	await _button()
	_put(BASE + "/blocked", "x")                # „katalog” jest plikiem: zapis się nie uda
	src["out"] = BASE + "/blocked"
	r = ReportPack.build(src)
	_check("nieudane pakowanie: wynik z błędem zamiast paczki", not r["ok"] and r["error"] != "", str(r))
	ReportPack.dir = ReportPack.DIR
	SessionLog.reset_for_test()


## Przycisk w menu: karta znika i powstaje od nowa w trakcie pakowania (zmiana języka, koniec sesji), menu jest zamknięte, gdy plik jest gotowy,
## a gra kończy się w połowie pakowania.
func _button() -> void:
	var Btn: GDScript = load("res://scripts/report_button.gd")
	var b: Control = Btn.new()
	root.add_child(b)
	var idle: String = b.say.text
	b._on_pressed()
	b.free()                                    # w tej samej klatce: czekanie na wątek wieszało tu grę
	b = Btn.new()
	b.hide()
	root.add_child(b)
	var busy: String = b.button.text
	var until := Time.get_ticks_msec() + 30000
	while not ReportPack.finished() and Time.get_ticks_msec() < until:
		await process_frame
	for i in 3:
		await process_frame
	_check("menu przebudowane i zamknięte w trakcie pakowania: przycisk pracuje dalej, wynik czeka", ReportPack.finished() and busy == tr("SAVING…") and b.button.text == busy
		and b.say.text == idle, "%s / %s / %s" % [busy, b.button.text, b.say.text])
	b.show()
	for i in 2:
		await process_frame
	_check("menu otwarte ponownie: nazwa gotowego pliku", b.say.text.contains("DeadAir87_report_") and b.button.text == tr("REPORT A PROBLEM") and not ReportPack.busy(), b.say.text)
	b.free()

	var ok := 0
	for i in 5:                                 # zamknięcie gry: opis sterownika karty czeka w kolejce RenderingServer na główny wątek
		ReportPack.start()
		if root.tree_exiting.is_connected(ReportPack.join):
			ReportPack.join()
			ok += int(ReportPack.poll().get("ok", false))
	_check("zamknięcie gry w trakcie pakowania czeka na plik i nie wisi", ok == 5 and not root.tree_exiting.is_connected(ReportPack.join), str(ok))


# ---------------------------------------------------------------- prawdziwa gra

## Podpięcie w main.gd i czyste wyjście (`--autoquit` → Audio.quit_game): podłożona awaria trafia do dziennika, własny znacznik znika.
func _real_game() -> void:
	var dir := ProjectSettings.globalize_path(BASE + "/game")
	_put(dir + "/run_99999999.json", '{"build":"old","start":"x","map":"z1_m1","phase":"EXTRACT"}\n')
	var out := []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--", "--sessionlog=" + dir, "--autoquit=1"], out, true)
	var logs := _list(dir).filter(func(f: String) -> bool: return f.ends_with(".jsonl"))
	var crash := _file_rows(dir + "/" + logs[0], "crash_prev") if logs.size() == 1 else []
	_check("gra zgłasza awarię poprzedniego uruchomienia w nowym dzienniku", crash.size() == 1 and crash[0]["build"] == "old" and crash[0]["phase"] == "EXTRACT", str(crash))
	var system := _file_rows(dir + "/" + logs[0], "system") if logs.size() == 1 else []
	_check("wiersz system: gra debug, ze źródeł", system.size() == 1 and system[0].get("debug") == true and system[0].get("source") == true, str(system))
	var number := str(system[0].get("build")) if system.size() == 1 else ""
	_check("skrót commita ma tyle znaków co w paczce (export_build.sh)", not number.contains("+") or number.get_slice("+", 1).length() == 9, number)
	var left := _list(dir).filter(func(f: String) -> bool: return f.begins_with("run_"))
	_check("czyste wyjście z gry nie zostawia znacznika", code == 0 and logs.size() == 1 and left.is_empty(), "kod %d, %s" % [code, str(_list(dir))])
	if code != 0 or logs.size() != 1:
		print(String(out[0]).right(3000) if not out.is_empty() else "(bez wyjścia)")


# ---------------------------------------------------------------- pomocnicze

func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _file_rows(path: String, ev: String) -> Array:
	return Array(_text(path).split("\n", false)).map(func(l: String) -> Variant: return JSON.parse_string(l)).filter(
		func(r: Variant) -> bool: return r is Dictionary and r["ev"] == ev)


func _list(dir: String) -> Array:
	return Array(DirAccess.get_files_at(dir))


func _rm_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null:
		return
	d.include_hidden = true
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_rm_tree(path.path_join(sub))
	DirAccess.remove_absolute(path)
