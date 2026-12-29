extends SceneTree
## Pierwszy obraz gry w gotowej paczce (boot.gd, audyt kodu z 2026-12-27 punkt 6, 1.7.1127): paczka startuje od niego, a źródła i testy od sceny
## głównej; sam z siebie wczytuje najwyżej LIGHT_KB skryptów ponad autoloady; scena główna wczytuje się w wątku, a obraz w tym czasie żyje (klatki
## idą, impuls przechodzi po linii, gra temat menu); tuż przed nią tytuł ma już wygląd z menu; potem stoi `/root/Main`, którą da się przeładować;
## tło i tytuł są w menu w tym samym miejscu i w tej samej chwili ruchu; bez menu (sesja z linii poleceń) temat cichnie. Pierwsze uruchomienie mierzy
## kartę i ma jej wynik w ustawieniach, zanim powstanie scena główna, a gra z zapisanymi ustawieniami nie mierzy nic (gpu_probe.gd; odczyty zmyślone).
##   godot --headless --path prototype -s tools/test_boot_scene.gd              → ostatni wiersz: PASS / FAIL
##   godot --headless --path prototype -s tools/test_boot_scene.gd -- --quit    → okno zamknięte w trakcie wczytywania: gra czeka na wątek i kończy się czysto
const BOOT := "res://scenes/boot.tscn"
const MAIN := "res://scenes/main.tscn"
const BgWork := preload("res://scripts/bg_work.gd")
const GpuProbe := preload("res://scripts/gpu_probe.gd")
const LIGHT_KB := 120

var _fails := 0
var _quit_part := false
var _main_came := false
var _main_loaded := false

func _check(what: String, ok: bool) -> void:
	print("[BOOT] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1

func _initialize() -> void:
	_quit_part = "--quit" in OS.get_cmdline_user_args()
	Engine.max_fps = 60
	(_close_early if _quit_part else _run).call_deferred()

func _scripts(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and ResourceLoader.has_cached(dir.path_join(f)):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scripts(dir.path_join(d)))
	return out

## Wchodzi na pierwszy obraz tak jak gotowa paczka: scena główna w wątku także bez okna. `first` — jak bez zapisanych ustawień.
func _open(first: bool) -> Node:
	load("res://scripts/boot.gd").threaded = true
	GpuProbe.fake = true
	root.get_node("Settings").first_run = first
	change_scene_to_file(BOOT)
	while current_scene == null or current_scene.scene_file_path != BOOT:
		await process_frame
	return current_scene

func _run() -> void:
	_check("gotowa paczka startuje od pierwszego obrazu, źródła i testy od sceny głównej",
		ProjectSettings.get_setting("application/run/main_scene.template") == BOOT and ProjectSettings.get_setting("application/run/main_scene") == MAIN)
	var before := _scripts("res://scripts")
	var kb := 0.0
	var added: Array[String] = []
	var packed: PackedScene = load(BOOT)
	for p in _scripts("res://scripts"):
		if p not in before:
			added.append(p.get_file())
			kb += FileAccess.get_file_as_bytes(p).size() / 1024.0
	_check("pierwszy obraz jest lekki: ponad autoloady (%d skryptów) %.0f KB %s" % [before.size(), kb, added], packed != null and kb <= LIGHT_KB)

	var audio := root.get_node("Audio")
	audio.set_enabled(true)
	var boot: Node = await _open(true)
	var settings := root.get_node("Settings")
	var probe: Node = boot._probe
	_check("pierwsze uruchomienie: karta się mierzy, a zapis ustawień czeka na wynik", probe != null and settings.gfx_wait)
	if probe != null:
		probe._ms.resize(GpuProbe.WINDOW)
		probe._ms.fill(7.0)                                  # karta pięć razy wolniejsza od RTX 3080
	var fitted := false
	var backdrop: GDScript = load("res://scripts/menu_backdrop.gd")
	var t0 := Time.get_ticks_msec()
	var last := Time.get_ticks_usec()
	var longest := 0
	var frames := 0
	var moved := 0
	var sweep := -1.0
	var rect := Rect2()
	var says := PackedStringArray()
	var music := true
	while is_instance_valid(boot) and boot.is_inside_tree():
		frames += 1
		longest = maxi(longest, Time.get_ticks_usec() - last)
		last = Time.get_ticks_usec()
		var title: Control = boot._title
		if title.tuning and title.sweep_at() != sweep:
			moved += 1
		sweep = title.sweep_at()
		rect = title.get_global_rect()
		if says.is_empty() or says[-1] != title._status.text:
			says.append(title._status.text)
		music = music and audio._menu_on
		fitted = settings.gfx_pick != "" and not settings.gfx_wait
		await process_frame
	var clock: float = backdrop.clock
	_check("scena główna wczytana w wątku: %d klatek w %.1f s, najdłuższa %.0f ms" % [frames, (Time.get_ticks_msec() - t0) / 1000.0, longest / 1000.0], frames >= 30)
	_check("impuls idzie po linii w każdej klatce wczytywania (%d z %d)" % [moved, frames], moved >= frames - 2)
	_check("tuż przed sceną główną tytuł ma wygląd z menu: %s" % " → ".join(says), says == PackedStringArray(["TUNING…", "NO SIGNAL"]))
	_check("temat menu gra od pierwszego obrazu", music)
	_check("grafika dobrana (%s) przed sceną główną" % settings.gfx_pick, fitted and is_equal_approx(settings.gfx_ref, 7.0) and settings.gfx_pick == settings.gfx_name()
		and settings.quality_idx == GpuProbe.pick(7.0, settings.gfx_screen())[0])
	while root.get_node_or_null("Main") == null or not root.get_node("Main").is_node_ready():
		await process_frame
	var main := root.get_node("Main")
	_check("po wczytaniu stoi /root/Main i da się przeładować", current_scene == main and main.scene_file_path == MAIN)
	_check("bez menu (sesja z linii poleceń) temat cichnie", not audio._menu_on)

	# menu buduje się tu jak w main.gd (headless je pomija)
	var menu: Control = load("res://scripts/main_menu.gd").new()
	main.get_node("UI").add_child(menu)
	await process_frame
	_check("tło w menu idzie dalej od tej samej chwili (%.2f → %.2f s)" % [clock, menu._scene._at], clock > 0.0 and menu._scene._at >= clock)
	_check("tytuł w menu stoi tam, gdzie na pierwszym obrazie (%s)" % [rect], rect.has_area() and menu._title_box.get_global_rect().position.is_equal_approx(rect.position)
		and is_equal_approx(menu._title_box.get_global_transform().get_scale().x, minf(menu.size.x / 1280.0, menu.size.y / 720.0)))
	_check("w menu linia bez impulsu, podpis „%s”" % menu._title_box._status.text, not menu._title_box.tuning and menu._title_box._status.text == "NO SIGNAL")
	audio.set_enabled(false)
	_end()

func _close_early() -> void:
	node_added.connect(func(n: Node) -> void: _main_came = _main_came or n.scene_file_path == MAIN)
	root.tree_exiting.connect(func() -> void: _main_loaded = BgWork.status(MAIN) == ResourceLoader.THREAD_LOAD_LOADED)      # zaraz po tym BgWork zapomina zlecenia
	var boot: Node = await _open(false)
	_check("są zapisane ustawienia: karty nikt nie mierzy", boot._probe == null and not root.get_node("Settings").gfx_wait)
	await process_frame
	_check("okno zamknięte w trakcie wczytywania", BgWork.status(MAIN) == ResourceLoader.THREAD_LOAD_IN_PROGRESS)
	root.get_node("Audio").quit_game()

## Sprawdzane na samym końcu, gdy drzewa sceny już nie ma: silnik zwalnia zaraz skrypty.
func _finalize() -> void:
	if _quit_part:
		_check("gra poczekała na wątek i nie otworzyła już sceny głównej",
			_main_loaded and not _main_came)
		_end()

func _end() -> void:
	print("[BOOT] ==== %s ====" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
