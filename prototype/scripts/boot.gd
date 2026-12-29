extends Control
## Pierwszy obraz gry w gotowej paczce (project.godot `run/main_scene.template`): tło, tytuł i muzyka menu zaraz po starcie silnika. Scenę główną
## z ok. 290 skryptami wczytuje w tym czasie wątek. Do 1.7.1126 przez całe to wczytywanie (ok. 6 s) stała nieruchoma plansza silnika, a okno nie
## odpowiadało systemowi (audyt kodu z 2026-12-27, punkt 6).
##
## Wątek jest własny (bg_work.gd), nie z puli silnika. W puli każde `preload` sceny w skrypcie (gracz, wróg, boss) to osobne zadanie. Gdy zaczął
## je inny wątek puli, czekał na blokadę skryptów, a ten, który ją trzymał, czekał na scenę: gra zostawała na tym obrazie na zawsze (2026-12-29:
## 6 startów z 22 na dwóch wątkach procesora i 1 z 77 na szesnastu).
##
## Przejścia do menu nie widać: tło i tytuł to te same węzły w tych samych miejscach (menu_backdrop.gd, menu_title.gd), a mgła, najazd, migotanie
## i muzyka idą dalej. Klatka, w której powstaje scena główna, trwa ok. 1–2 s, dlatego tytuł przybiera wygląd z menu już przed nią: w tym czasie
## stoi gotowy obraz, a nie impuls w pół drogi. Potem dochodzi reszta menu.
##
## Przy pierwszym uruchomieniu gra mierzy tu też kartę graficzną i dobiera do niej ustawienia (gpu_probe.gd): las pod menu i kolejka shaderów powstają
## już pod wybraną jakość. Dziennik sesji rusza razem z tym obrazem, żeby awaria w trakcie pomiaru albo wczytywania też zostawiła ślad (run_mark.gd).
##
## Uruchomienie ze źródeł, narzędzia i testy idą prosto do `main.tscn`; ten ekran ze źródeł: `godot --path prototype res://scenes/boot.tscn`.
## Skrypt ma zostać lekki: wszystko, co wczyta przez `preload`, opóźnia pierwszy obraz (`tools/test_boot_scene.gd`).

const Backdrop := preload("res://scripts/menu_backdrop.gd")
const Title := preload("res://scripts/menu_title.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const SessionLog := preload("res://scripts/session_log.gd")
const GpuProbe := preload("res://scripts/gpu_probe.gd")
const BgWork := preload("res://scripts/bg_work.gd")
const MAIN := "res://scenes/main.tscn"

## Bez okna scena główna wczytuje się wprost: sterownik obrazu `headless` nie znosi zasobów tworzonych w dwóch wątkach naraz.
static var threaded := DisplayServer.get_name() != "headless"

var _scene: Backdrop
var _root: Control                   ## treść w jednostkach makiety, jak w main_menu.gd
var _title: Title
var _probe: GpuProbe = null          ## pomiar karty, tylko przy pierwszym uruchomieniu

func _ready() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		load("res://scripts/dev/dev_gpu.gd").apply()           # zanim wątek zacznie czytać skrypty: potem `load` stoi tu, aż skończy
	if not threaded or BgWork.request(MAIN) != OK:
		set_process(false)
		get_tree().change_scene_to_file.call_deferred(MAIN)
		return
	Settings.gfx_wait = Settings.first_run and GpuProbe.works()
	SessionLog.start()                                         # po zleceniu wątku: przy wyjściu znacznik pracy ma zniknąć dopiero wtedy, gdy wątek skończy
	theme = UiTheme.get_theme()
	_scene = Backdrop.new()
	add_child(_scene)
	_root = Control.new()
	add_child(_root)
	_title = Title.new()
	_title.tuning = true
	_root.add_child(_title)
	get_viewport().size_changed.connect(_fit)
	_fit()
	Audio.music_set_menu(true)
	if Settings.gfx_wait:
		_probe = GpuProbe.new()
		_probe.measured.connect(Settings.fit_graphics)
		Audio.quitting.connect(_probe.unmark)                  # proces żyje potem jeszcze kilka sekund, aż wątek skończy, a gracz może go zabić
		add_child(_probe)

func _fit() -> void:
	var vp := get_viewport_rect().size
	size = vp
	_root.scale = Vector2.ONE * minf(vp.x / 1280.0, vp.y / 720.0)
	_scene.fit(vp)

func _process(_delta: float) -> void:
	if Engine.get_frames_drawn() > 0:
		SessionLog.mark("boot_s")
	var state := BgWork.status(MAIN)
	if state == ResourceLoader.THREAD_LOAD_IN_PROGRESS or _probe != null and _probe.holds():
		return
	if _title.tuning:
		_title.tuning = false                                  # scena główna wchodzi klatkę później
		return
	set_process(false)
	if state == ResourceLoader.THREAD_LOAD_LOADED:
		get_tree().change_scene_to_packed(BgWork.take(MAIN))
	else:
		get_tree().change_scene_to_file(MAIN)                  # wątek zawiódł: jeszcze raz wprost, z błędem w logu silnika
