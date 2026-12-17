extends Node
## Pełne taktowanie procesora podczas gry (autoload CpuAwake, ustawienie „Full CPU speed”). Na domyślnych planach zasilania Windows
## procesor obniża taktowanie, gdy wątek główny czeka na wyświetlenie obrazu; następna klatka liczy się wtedy ok. 2× dłużej, nie zdąża
## na odświeżenie i znów czeka (pomiar 1.7.885, i9-11900KF, misja 1.2: 95% klatek w 33 ms zamiast 17,5 ms — GAMEPLAY_IMPROVEMENTS_PLAN.md,
## „Taktowanie procesora”). Wątek pomocniczy zajmuje jeden rdzeń pustą pętlą, więc system trzyma pełne taktowanie także między klatkami.
## Pracuje tylko w sesji (misja, kryjówka), w aktywnym oknie i poza pauzą — w menu, w tle i na pauzie nie zużywa prądu.
## Silnik na Windows pomija priorytet wątku (`Thread.PRIORITY_LOW` zostaje zwykłym), więc pętla konkuruje z grą o rdzenie: przy małej
## liczbie wątków procesora ustawienie startuje wyłączone (`Settings.first_run_cpu_awake`).

const SessionLog := preload("res://scripts/session_log.gd")

const SPIN_CHUNK := 4000            ## obrotów pustej pętli między sprawdzeniami żetonu stopu (ok. 20 µs — tyle najwyżej czeka zatrzymanie)

var _thread: Thread
var _stop := Semaphore.new()        ## żeton od wątku głównego kończy pętlę (bez współdzielonej zmiennej)
var _forced := -1                   ## dev `--cpuawake=`: 0 — nigdy, 1 — jak przy włączonym ustawieniu i aktywnym oknie (pomiary A/B z `--perf`); -1 — brak flagi

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS             # pauza solo zatrzymuje wątek, więc węzeł musi ją widzieć
	_forced = forced_by_args(OS.get_cmdline_user_args())
	set_process(_forced != 0 and allowed_env(DisplayServer.get_name(), OS.get_cmdline_args()))

func _process(_delta: float) -> void:
	sync(wanted(Settings.cpu_awake, NoiseMgr.has_network(), DisplayServer.window_is_focused(), get_tree().paused, _forced))
	if running():
		SessionLog.spin_frames += 1

func _exit_tree() -> void:
	sync(false)

func running() -> bool:
	return _thread != null

## Uruchamia albo zatrzymuje wątek. Zatrzymanie czeka na jego koniec (jedno sprawdzenie żetonu, ok. 20 µs).
func sync(on: bool) -> void:
	if on == running():
		return
	if on:
		var t := Thread.new()
		if t.start(_spin.bind(_stop)) != OK:
			set_process(false)                              # system nie dał wątku: nie próbuj co klatkę
			return
		_thread = t
	else:
		_stop.post()
		_thread.wait_to_finish()
		_thread = null
	if OS.is_stdout_verbose():
		print("[CPU-AWAKE] %s" % ("on" if on else "off"))

## Pętla wątku pomocniczego: zajmuje rdzeń, aż wątek główny odda żeton `stop`. Nie dotyka drzewa sceny ani zasobów gry.
static func _spin(stop: Semaphore) -> void:
	OS.set_thread_name("cpu_awake")
	while not stop.try_wait():
		for _i in SPIN_CHUNK:
			pass

## Czy w tym procesie wątek ma sens: nie w testach headless, w narzędziach uruchamianych skryptem ani przy nagrywaniu filmu.
static func allowed_env(display: String, engine_args: PackedStringArray) -> bool:
	if display == "headless":
		return false
	return not ("--write-movie" in engine_args or "-s" in engine_args or "--script" in engine_args)

## Dev `--cpuawake=0` / `--cpuawake=1`; -1 — flagi nie ma. Okno gry uruchomionej ze skryptu pomiarowego zwykle nie jest aktywne,
## więc bez `--cpuawake=1` przebieg `--perf` mierzy grę bez wątku.
static func forced_by_args(user_args: PackedStringArray) -> int:
	for a in user_args:
		if a.begins_with("--cpuawake="):
			return 1 if a.get_slice("=", 1) == "1" else 0
	return -1

## Czy wątek ma teraz pracować: ustawienie gracza, trwa sesja, okno jest aktywne i gra nie stoi na pauzie. Flaga dev 0 wyłącza go
## całkiem, 1 zastępuje ustawienie i aktywne okno — sesja i pauza obowiązują dalej.
static func wanted(setting: bool, in_session: bool, focused: bool, paused: bool, forced := -1) -> bool:
	if forced == 0:
		return false
	if forced == 1:
		return in_session and not paused
	return setting and in_session and focused and not paused
