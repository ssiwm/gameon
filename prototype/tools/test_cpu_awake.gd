extends SceneTree
## Test wątku pełnego taktowania procesora (scripts/cpu_awake.gd, ustawienie „Full CPU speed”): w jakim procesie wolno go uruchomić,
## kiedy pracuje, start i zatrzymanie wątku, wartość domyślna według liczby wątków procesora oraz pola `spin` i `cpu_awake`
## w dzienniku sesji. Dziennik idzie do osobnego katalogu, zapis gracza nietknięty.
##   godot --headless --path prototype -s tools/test_cpu_awake.gd     → ostatni wiersz: PASS / FAIL

const LOG_DIR := "user://_test_cpu_awake"
const STOP_MAX_MS := 50.0            ## zatrzymanie czeka na jedno sprawdzenie żetonu (ok. 20 µs); zapas na zajętą maszynę CI

var _fails := 0


func _check(name: String, ok: bool) -> void:
	print("[CPU-AWAKE] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _clear_dir() -> void:
	var d := DirAccess.open(LOG_DIR)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(LOG_DIR)


func _initialize() -> void:
	_run.call_deferred()


## Dopiero po starcie: te skrypty używają autoloadów, których przy kompilacji skryptu `-s` jeszcze nie ma (stąd load, nie preload).
func _run() -> void:
	var Awake: GDScript = load("res://scripts/cpu_awake.gd")
	var SessionLog: GDScript = load("res://scripts/session_log.gd")
	var settings: Node = root.get_node("Settings")
	var none := PackedStringArray()

	_check("zwykła gra w oknie: wolno", Awake.allowed_env("Windows", none))
	_check("headless: nie", not Awake.allowed_env("headless", none))
	_check("narzędzie -s: nie", not Awake.allowed_env("Windows", PackedStringArray(["-s", "tools/x.gd"])))
	_check("narzędzie --script: nie", not Awake.allowed_env("Windows", PackedStringArray(["--script", "tools/x.gd"])))
	_check("nagranie filmu: nie", not Awake.allowed_env("Windows", PackedStringArray(["--write-movie", "a.avi"])))

	_check("bez flagi dev: według ustawienia", Awake.forced_by_args(PackedStringArray(["--host"])) == -1)
	_check("--cpuawake=0 wyłącza", Awake.forced_by_args(PackedStringArray(["--cpuawake=0"])) == 0)
	_check("--cpuawake=1 wymusza", Awake.forced_by_args(PackedStringArray(["--perf=12", "--cpuawake=1"])) == 1)

	_check("sesja, aktywne okno, bez pauzy: pracuje", Awake.wanted(true, true, true, false))
	_check("ustawienie wyłączone: stoi", not Awake.wanted(false, true, true, false))
	_check("menu (bez sesji): stoi", not Awake.wanted(true, false, true, false))
	_check("okno w tle: stoi", not Awake.wanted(true, true, false, false))
	_check("pauza: stoi", not Awake.wanted(true, true, true, true))
	_check("flaga dev 0 wygrywa z ustawieniem", not Awake.wanted(true, true, true, false, 0))
	_check("flaga dev 1 zastępuje ustawienie i aktywne okno", Awake.wanted(false, true, false, false, 1))
	_check("flaga dev 1: menu i pauza nadal zatrzymują", not Awake.wanted(true, false, true, false, 1) and not Awake.wanted(true, true, true, true, 1))

	var min_threads := int(settings.get("CPU_AWAKE_MIN_THREADS"))
	_check("mały procesor: domyślnie wyłączone", not settings.first_run_cpu_awake(min_threads - 1))
	_check("od %d wątków: domyślnie włączone" % min_threads, settings.first_run_cpu_awake(min_threads) and settings.first_run_cpu_awake(16))

	var auto: Node = root.get_node("CpuAwake")
	_check("headless: autoload nie pracuje i nie ma wątku", not auto.is_processing() and not auto.running())

	# wątek naprawdę startuje i kończy się na żądanie (osobny węzeł: autoload w headless stoi)
	var h: Node = Awake.new()
	root.add_child(h)
	_check("nowy węzeł w headless: bez wątku", not h.running() and not h.is_processing())
	h.sync(true)
	var th: Thread = h.get("_thread")
	_check("sync(true): wątek pracuje", h.running() and th != null and th.is_alive())
	OS.delay_msec(30)
	_check("po 30 ms pętla nadal trwa", th.is_alive())
	h.sync(true)
	_check("powtórne sync(true): ten sam wątek", h.get("_thread") == th)
	var t0 := Time.get_ticks_usec()
	h.sync(false)
	var stop_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	_check("sync(false): wątek skończony w %.2f ms" % stop_ms, not h.running() and not th.is_alive() and stop_ms < STOP_MAX_MS)
	h.sync(false)
	_check("powtórne sync(false): nic się nie dzieje", not h.running())
	h.sync(true)
	var th2: Thread = h.get("_thread")
	_check("ponowny start po zatrzymaniu", h.running() and th2 != null and th2.is_alive())
	root.remove_child(h)
	_check("wyjście z drzewa zatrzymuje wątek", not h.running() and not th2.is_alive())
	h.free()

	# dziennik sesji: `spin` to część klatek próbki z pracującym wątkiem, `cpu_awake` to ustawienie
	_clear_dir()
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.reset_for_test()
	var was: bool = settings.cpu_awake
	settings.cpu_awake = true
	for i in 601:                                           # pierwsza klatka po starcie do próbki nie wchodzi
		SessionLog.frame(0.01667, "z1_m2")
		if i < 300:
			SessionLog.spin_frames += 1
	var rows := {}
	var path: String = SessionLog.path
	SessionLog.reset_for_test()
	if path != "":
		for line in FileAccess.get_file_as_string(path).split("\n", false):
			var parsed: Variant = JSON.parse_string(line)
			if parsed is Dictionary and not rows.has(parsed.get("ev")):
				rows[parsed.get("ev")] = parsed
	settings.cpu_awake = was
	SessionLog.enabled = false
	SessionLog.dir = SessionLog.DIR
	_clear_dir()
	var perf: Dictionary = rows.get("perf", {})
	var system: Dictionary = rows.get("system", {})
	_check("wiersz system: ustawienie cpu_awake", system.get("cpu_awake") == true)
	_check("próbka perf: spin = %s (połowa klatek)" % str(perf.get("spin")), absf(float(perf.get("spin", -1.0)) - 0.5) <= 0.01)
	_check("licznik wyzerowany po próbce", SessionLog.spin_frames == 0)

	print("%s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
