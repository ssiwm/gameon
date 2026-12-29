extends SceneTree
## Dobór grafiki do karty przy pierwszym uruchomieniu (scripts/gpu_probe.gd, Settings.fit_graphics): z czasu sceny odniesienia i rozmiaru ekranu
## wychodzi najładniejsze ustawienie, które mieści się w budżecie (RTX 3080 aż do 4K HIGH 100%, każda słabsza co najwyżej to samo, każdy szczebel
## drabiny tańszy od poprzedniego), a wynik bez sensu niczego nie zmienia; liczy się najszybszy odcinek pomiaru; karta zintegrowana, OpenGL, gra bez
## okna i gra, która w trakcie pomiaru padła, zostają przy stałej regule; wybór gracza w trakcie pomiaru i zapisane ustawienia wygrywają
## z pomiarem; druga gra włączona w trakcie pomiaru (prawdziwy drugi proces) mierzy sama, a gdy jej się nie uda, nie nadpisuje wyniku pierwszej; pusty
## plik ustawień to pierwsze uruchomienie; las pod menu w pełnej wersji tylko na karcie, która go utrzyma; pola dziennika; flaga `--gpufit`.
##   godot --headless --path prototype -s tools/test_gfx_fit.gd     → ostatni wiersz: PASS / FAIL

const LOG_DIR := "user://_test_gfx_fit"
const RTX_3080 := 1.4                   ## ms sceny odniesienia na tej karcie
const SPREAD := 1.05                    ## tyle razy dłuższy wynik nie może jeszcze zmienić wyboru; w pomiarach z zimnej karty rozrzut był poniżej 2%
const SCREENS := [Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440), Vector2i(5120, 1440), Vector2i(3840, 2160)]

var _fails := 0

func _check(name: String, ok: bool) -> void:
	print("[GFX-FIT] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1

func _initialize() -> void:
	(_measure if "--measure" in OS.get_cmdline_user_args() else _run).call_deferred()

## Dopiero po starcie: te skrypty używają autoloadów, których przy kompilacji skryptu `-s` jeszcze nie ma (stąd load, nie preload).
func _run() -> void:
	var probe: GDScript = load("res://scripts/gpu_probe.gd")
	var settings: Node = root.get_node("Settings")
	DirAccess.remove_absolute(probe.MARK)                    # po przebiegu przerwanym w połowie
	_ladder(probe, settings)
	_best(probe)
	_who(probe, settings)
	_mark(probe)
	_player(probe, settings)
	_saved(settings)
	_two_games(probe, settings)
	_empty_file(settings)
	_menu(probe, settings)
	_journal(probe, settings)
	_dev(probe, settings)
	_material(probe)
	await _second_game(probe)
	print("%s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)

# ---------------------------------------------------------------- wybór

func _ladder(probe: GDScript, settings: Node) -> void:
	var ladder: Array = probe.LADDER
	_check("RTX 3080 dostaje HIGH 100%% na każdym ekranie, także przy wyniku o %d%% gorszym" % roundi((SPREAD - 1.0) * 100.0),
		SCREENS.all(func(px: Vector2i) -> bool: return probe.pick(RTX_3080 * SPREAD, px) == ladder[0]))
	_check("szczeble drabiny są w ustawieniach gry", ladder.all(func(s: Array) -> bool: return s[0] < settings.QUALITY_NAMES.size() and settings.RENDER_SCALE_LIST.has(s[1])))
	var cheaper := true
	for px: Vector2i in SCREENS:
		for i in range(1, ladder.size()):
			cheaper = cheaper and probe.mission_ms(1.0, ladder[i][0], ladder[i][1], px) < probe.mission_ms(1.0, ladder[i - 1][0], ladder[i - 1][1], px)
	_check("każdy szczebel jest tańszy od poprzedniego na każdym ekranie", cheaper)
	var fits := true
	var falls := true
	var seen := {}
	for px: Vector2i in SCREENS:
		var last := 0
		for n in range(100, 1501, 5):                       # karta 1–15 razy wolniejsza
			var ref := RTX_3080 * n / 100.0
			var at := ladder.find(probe.pick(ref, px))
			seen[at] = true
			fits = fits and (at == ladder.size() - 1 or probe.mission_ms(ref, ladder[at][0], ladder[at][1], px) <= probe.BUDGET_MS)
			fits = fits and (at == 0 or probe.mission_ms(ref, ladder[at - 1][0], ladder[at - 1][1], px) > probe.BUDGET_MS)
			falls = falls and at >= last
			last = at
	_check("wybór mieści się w budżecie, a ładniejszy szczebel już nie", fits)
	_check("wolniejsza karta nigdy nie dostaje ładniejszego szczebla", falls)
	_check("wychodzi każdy szczebel: %d z %d" % [seen.size(), ladder.size()], seen.size() == ladder.size())
	var full_hd := Vector2i(1920, 1080)
	_check("karta 5 razy wolniejsza w 1080p nie dostaje HIGH, 15 razy wolniejsza dostaje najniższy szczebel",
		probe.pick(RTX_3080 * 5.0, full_hd)[0] < 2 and probe.pick(RTX_3080 * 15.0, full_hd) == ladder[-1])
	_check("wynik bez sensu niczego nie wybiera", [0.0, -1.0, NAN, INF, -INF].all(func(ms: float) -> bool: return probe.pick(ms, full_hd).is_empty()))
	_check("absurdalnie wolna karta: najniższy szczebel, absurdalnie szybka: najwyższy", probe.pick(1.0e9, full_hd) == ladder[-1] and probe.pick(1.0e-6, full_hd) == ladder[0])
	var ref := RTX_3080 * 4.0
	_check("nieznany ekran liczy się jak 1080p", probe.pick(ref, Vector2i.ZERO) == probe.pick(ref, full_hd) and probe.pick(ref, Vector2i(-1, -1)) == probe.pick(ref, full_hd))

func _best(probe: GDScript) -> void:
	var ms := PackedFloat32Array()
	for i in 40:                                             # karta wchodzi na pełne zegary
		ms.append(7.0 - 0.1 * i)
	for i in 60:
		ms.append(1.0 + 0.01 * (i % 5) + (6.0 if i % 9 == 0 else 0.0))     # pełne zegary, co dziewiąty odczyt przerwany cudzą pracą
	for i in 240:
		ms.append(1.6)                                       # inny program zajął kartę na resztę pomiaru
	_check("liczy się najszybszy odcinek pomiaru (%.3f)" % probe.best(ms), absf(probe.best(ms) - 1.0) < 0.03)
	ms.clear()
	for frame in 20:                                         # najmniej rysowań w klatce, a dwa pierwsze czekają jeszcze na odświeżenie ekranu
		for i: int in probe.DRAWS_MIN:
			ms.append([16.0, 3.0, 1.4][mini(i, 2)])
	_check("czekanie na ekran nie udaje pracy karty (%.3f)" % probe.best(ms), absf(probe.best(ms) - 1.4) < 0.01)
	ms.clear()
	for i in 80:                                             # druga gra bez limitu klatek zajęła całą kartę
		ms.append(1.4 if i % 10 == 3 else 30.0 + i % 7)
	_check("druga gra na całej karcie nie udaje słabej karty (%.3f)" % probe.best(ms), absf(probe.best(ms) - 1.4) < 0.01)
	_check("gdy żaden odczyt nie może być prawdziwy, wyniku nie ma", _result(probe, 300.0) == 0.0 and _result(probe, 30.0) == 30.0)
	_check("za krótki pomiar liczy się taki, jaki jest, a pusty daje 0", absf(probe.best(PackedFloat32Array([3.0, 2.0, 2.5])) - 2.0) < 0.001 and probe.best(PackedFloat32Array()) == 0.0)

## Wynik, który dostaje gra, gdy każdy odczyt trwa `ms`.
func _result(probe: GDScript, ms: float) -> float:
	var node: Node = probe.new()
	var out := [-1.0]
	node._ms.resize(probe.WINDOW)
	node._ms.fill(ms)
	node.measured.connect(func(ref: float) -> void: out[0] = ref)
	node._finish()
	node.free()
	return out[0]

# ---------------------------------------------------------------- kogo i kiedy mierzymy

func _who(probe: GDScript, settings: Node) -> void:
	_check("mierzy się karta z własną pamięcią w Forward+", probe.measurable(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "forward_plus"))
	_check("zintegrowana, procesor udający kartę i OpenGL: nie", not probe.measurable(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "forward_plus")
		and not probe.measurable(RenderingDevice.DEVICE_TYPE_CPU, "forward_plus") and not probe.measurable(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "gl_compatibility"))
	_check("gra bez okna: nie", not probe.works())
	_check("zanim jest wynik: zintegrowana MEDIUM 75%, reszta HIGH 100%", settings.first_run_graphics(RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU) == [1, settings.RENDER_SCALE_LIST.find(0.75)]
		and settings.first_run_graphics(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU) == [2, 0])

func _can(probe: GDScript) -> bool:
	return probe.measurable(RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "forward_plus")

## Znacznik na dysku leży dokładnie tyle, ile trwa pomiar.
func _mark(probe: GDScript) -> void:
	var node: Node = probe.new()
	root.add_child(node)
	var lies := FileAccess.file_exists(probe.MARK)
	node._process(0.0)
	var early := node._job != null
	node._process(0.0)
	_check("shadery sceny odniesienia kompilują się dopiero po pierwszym obrazie gry", not early and node._job != null)
	if node._job != null:
		load("res://scripts/bg_work.gd").stop(node._job)
	node.free()
	_check("znacznik leży w trakcie pomiaru, a znika razem z tym ekranem", lies and not FileAccess.file_exists(probe.MARK) and _can(probe))
	node = probe.new()
	root.add_child(node)
	node._finish()
	_check("… albo wcześniej, z końcem pomiaru", not FileAccess.file_exists(probe.MARK) and _can(probe))
	node.free()
	node = probe.new()
	root.add_child(node)
	var scan := FileAccess.open(probe.MARK, FileAccess.READ)      # antywirus: na Windows otwartego pliku nie da się skasować
	node.free()
	scan.close()
	_check("znacznik, którego nie dało się skasować, nie udaje awarii", _can(probe))
	DirAccess.remove_absolute(probe.MARK)

## Drugi proces z `_second_game`: gra w trakcie pomiaru. Kończy ją test, a gdyby sam padł, to ona po minucie.
func _measure() -> void:
	var node: Node = load("res://scripts/gpu_probe.gd").new()
	root.add_child(node)
	node.set_process(false)
	create_timer(60.0).timeout.connect(quit)

## Awaria w trakcie pomiaru nie może wracać przy każdym starcie, więc znacznik po niej wyklucza następny pomiar. Znacznik gry, która działa, nie:
## tę gracz może zamknąć, zanim zapisze wynik, i słaba karta zostałaby na zawsze przy HIGH 100%.
func _second_game(probe: GDScript) -> void:
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", "res://tools/test_gfx_fit.gd", "--", "--measure"])
	var until := Time.get_ticks_msec() + 60000
	while not FileAccess.file_exists(probe.MARK) and Time.get_ticks_msec() < until:
		await create_timer(0.1).timeout
	await create_timer(0.3).timeout
	_check("druga gra właśnie mierzy: ta mierzy sama, a znacznik tamtej zostaje", OS.is_process_running(pid) and FileAccess.file_exists(probe.MARK) and _can(probe)
		and FileAccess.file_exists(probe.MARK))
	OS.kill(pid)
	until = Time.get_ticks_msec() + 20000
	while _can(probe) and Time.get_ticks_msec() < until:      # system zwalnia plik chwilę po śmierci procesu
		await create_timer(0.1).timeout
	_check("tamta padła w trakcie pomiaru: następny start już nie mierzy, kolejny też nie", not _can(probe) and not _can(probe) and FileAccess.file_exists(probe.MARK))
	DirAccess.remove_absolute(probe.MARK)

func _reset(settings: Node, wait: bool) -> void:
	settings.quality_idx = 2
	settings.render_scale_idx = 0
	settings.gfx_ref = 0.0
	settings.gfx_pick = ""
	settings.gfx_wait = wait
	settings.gfx_start = false

func _player(probe: GDScript, settings: Node) -> void:
	probe.screen = Vector2i(1920, 1080)
	var ref := RTX_3080 * 5.0
	var step: Array = probe.pick(ref, probe.screen)
	var told := [0]
	settings.changed.connect(func() -> void: told[0] += 1)
	_reset(settings, true)
	settings.fit_graphics(ref)
	_check("wynik pomiaru ustawia jakość i skalę (%s) i mówi o tym reszcie gry" % settings.gfx_name(), settings.quality_idx == step[0] and is_equal_approx(settings.render_scale(), step[1])
		and settings.gfx_pick == settings.gfx_name() and settings.gfx_ref == ref and not settings.gfx_wait and told[0] == 1)
	settings.fit_graphics(ref * 3.0)
	_check("drugi wynik już nic nie zmienia", settings.gfx_ref == ref and settings.quality_idx == step[0])
	for by: String in ["cycle_quality", "cycle_render_scale"]:
		_reset(settings, true)
		settings.call(by)
		var mine: String = settings.gfx_name()
		settings.fit_graphics(ref)
		_check("gracz zmienił grafikę w trakcie pomiaru (%s): zostaje %s" % [by, mine], settings.gfx_name() == mine and settings.gfx_pick == "" and settings.gfx_ref == 0.0)
	_reset(settings, true)
	settings.fit_graphics(0.0)
	_check("karty nie dało się zmierzyć: zostaje stała reguła", settings.gfx_name() == "HIGH" and settings.gfx_pick == "" and not settings.gfx_wait)
	_reset(settings, false)
	settings.fit_graphics(ref)
	_check("bez pierwszego uruchomienia pomiar niczego nie zmienia", settings.gfx_name() == "HIGH" and settings.gfx_pick == "")
	probe.screen = Vector2i.ZERO

## Plik ustawień (w headless gra go nie czyta i nie pisze, więc tu same funkcje, które z niego i do niego przepisują).
func _saved(settings: Node) -> void:
	_reset(settings, false)
	var old := ConfigFile.new()
	settings._to_file(old)
	_check("bez doboru w pliku nie ma po nim śladu", not old.has_section("gfx"))
	old.set_value("game", "quality", 1)
	old.set_value("game", "render_scale", 2)
	settings._from_file(old)
	_check("zapisane ustawienia zostają takie, jakie są", settings.gfx_name() == "MEDIUM 75%" and settings.gfx_pick == "" and not settings.first_run and not settings.gfx_wait)
	_reset(settings, false)
	settings.quality_idx = 0
	settings.gfx_ref = 7.5
	settings.gfx_pick = "MEDIUM 75%"                        # gracz zszedł potem na LOW
	var cf := ConfigFile.new()
	settings._to_file(cf)
	_reset(settings, false)
	settings._from_file(cf)
	_check("następne uruchomienie pamięta wynik, wybór gry i zmianę gracza", settings.gfx_ref == 7.5 and settings.gfx_pick == "MEDIUM 75%" and settings.gfx_name() == "LOW")

## Dwie gry naraz przy pierwszym uruchomieniu (host i klient na jednym komputerze) zapisują te same ustawienia. Obie mierzą kartę, a obowiązuje wynik
## tej, która zapisała go pierwsza, razem z tym, co gracz zdążył w niej zmienić.
func _two_games(probe: GDScript, settings: Node) -> void:
	var path := LOG_DIR + "/settings.cfg"
	var saves: GDScript = load("res://scripts/save_file.gd")
	var saved := func() -> String:
		var cf := ConfigFile.new()
		cf.load(path)
		return "%s %s %s" % [cf.get_value("game", "quality"), cf.get_value("game", "render_scale"), cf.get_value("gfx", "pick", "-")]
	DirAccess.make_dir_recursive_absolute(LOG_DIR)
	settings.first_run = true
	var mark := FileAccess.open(probe.MARK, FileAccess.WRITE)
	mark.close()
	var fresh := func() -> void:
		_reset(settings, false)
		settings.gfx_start = true
	fresh.call()
	settings._save_global(path)
	_check("pierwszy zapis kasuje znacznik po przerwanym pomiarze, więc po skasowaniu ustawień gra zmierzy od nowa", saved.call() == "2 0 -" and not FileAccess.file_exists(probe.MARK))
	_reset(settings, true)
	settings.gfx_start = true
	probe.screen = Vector2i(1920, 1080)
	settings.fit_graphics(RTX_3080 * 15.0, path)
	probe.screen = Vector2i.ZERO
	settings._save_global(path)
	var fitted: String = saved.call()
	fresh.call()
	settings.captions = not settings.captions
	settings._save_global(path)
	var other := ConfigFile.new()
	other.load(path)
	_check("druga gra bez wyniku pomiaru zapisuje swoje ustawienia, a dobranej grafiki nie rusza (%s)" % saved.call(), fitted == "0 0 LOW" and saved.call() == fitted
		and other.get_value("game", "captions") == settings.captions)
	settings.captions = not settings.captions
	for by: Array in [["cycle_quality", "1 0 LOW"], ["cycle_render_scale", "2 2 LOW"]]:
		fresh.call()
		settings.call(by[0])
		settings.call(by[0])
		settings._save_global(path)
		_check("… chyba że gracz sam ją w niej zmienił (%s: %s)" % [by[0], saved.call()], saved.call() == by[1])
	other.load(path)
	other.set_value("game", "vol_master", 0.35)
	saves.write(other, path)
	var loud: float = settings.volume["master"]
	_reset(settings, true)
	settings.gfx_start = true
	settings.fit_graphics(RTX_3080, path)
	_check("druga kończy pomiar, gdy gracz zmienił już w pierwszej skalę i głośność: przejmuje je (%s, %.2f)" % [settings.gfx_name(), settings.volume["master"]],
		settings.gfx_name() == "HIGH 75%" and settings.gfx_pick == "LOW" and is_equal_approx(settings.volume["master"], 0.35) and not settings.gfx_start)
	settings._save_global(path)
	other.load(path)
	_check("… i niczego w pliku nie cofa (%s)" % saved.call(), saved.call() == "2 2 LOW" and is_equal_approx(other.get_value("game", "vol_master"), 0.35))
	settings.volume["master"] = loud
	settings._apply_volume("master")
	settings.first_run = false
	_reset(settings, false)
	saves.erase(path)
	DirAccess.remove_absolute(LOG_DIR)

## Komputer zgasł zaraz po pierwszym zapisie: na dysku został plik bez treści (0 B albo same zera), a kopii jeszcze nie ma.
func _empty_file(settings: Node) -> void:
	var path := LOG_DIR + "/settings.cfg"
	var saves: GDScript = load("res://scripts/save_file.gd")
	DirAccess.make_dir_recursive_absolute(LOG_DIR)
	var reads := func(main: Variant, copy: Variant) -> bool:      # null — pliku nie ma
		for pair: Array in [[path, main], [path + saves.BAK, copy]]:
			DirAccess.remove_absolute(pair[0])
			if pair[1] != null:
				var f := FileAccess.open(pair[0], FileAccess.WRITE)
				f.store_buffer(pair[1])
				f.close()
		saves.reset_for_test()
		return settings._read_saved(ConfigFile.new(), path)
	var none := PackedByteArray()
	var zeros := PackedByteArray()
	zeros.resize(300)
	var volume := "[game]\nvol_master=0.35\n".to_utf8_buffer()
	_check("pusty plik ustawień bez kopii to pierwsze uruchomienie, tak samo jak brak pliku", not reads.call(none, null) and not reads.call(zeros, null) and not reads.call(null, null))
	_check("plik gracza, choćby z jednym kluczem, i dobra kopia pustego to ustawienia", reads.call(volume, null) and reads.call(none, volume) and reads.call(null, volume))
	saves.erase(path)
	saves.reset_for_test()
	DirAccess.remove_absolute(LOG_DIR)

# ---------------------------------------------------------------- las pod menu

func _menu(probe: GDScript, settings: Node) -> void:
	var full: Callable = load("res://scripts/menu_stage.gd").full_forest
	var full_hd := Vector2i(1920, 1080)
	var fit := func(slower: float) -> void:                  # stan po doborze do karty tyle razy wolniejszej
		_reset(settings, true)
		probe.screen = full_hd
		settings.fit_graphics(RTX_3080 * slower)
		probe.screen = Vector2i.ZERO
	fit.call(1.0)
	_check("las menu: RTX 3080 ma pełny na każdym ekranie", SCREENS.all(full))
	fit.call(2.6)
	_check("las menu: karta 2,6 razy wolniejsza dostaje w 1080p %s, ale las uproszczony (pełny zająłby %.1f ms)" % [settings.gfx_pick, probe.menu_ms(settings.gfx_ref, 0.85, full_hd)],
		settings.gfx_pick == "HIGH" and not full.call(full_hd))
	settings.cycle_render_scale()
	_check("las menu: gracz sam zmienił grafikę, więc według jakości (%s)" % settings.gfx_name(), full.call(full_hd))
	_reset(settings, false)
	_check("las menu: karta bez pomiaru, więc według jakości", full.call(full_hd))
	settings.quality_idx = 0
	_check("las menu: w LOW zawsze uproszczony", not full.call(full_hd))
	_reset(settings, false)

# ---------------------------------------------------------------- dziennik, flaga dev, scena odniesienia

func _rows(settings: Node, change: Callable) -> Array[Dictionary]:
	var SessionLog: GDScript = load("res://scripts/session_log.gd")
	SessionLog.enabled = true
	SessionLog.dir = LOG_DIR
	SessionLog.reset_for_test()
	SessionLog._write("boot", {})                            # plik otwiera się przy pierwszym wierszu
	change.call()
	for i in ceili(SessionLog.PERF_EVERY / 0.02) + 2:       # pierwsza klatka po starcie do próbki nie wchodzi
		SessionLog.frame(0.02, "z1_m2")
	var path: String = SessionLog.path
	SessionLog.reset_for_test()
	SessionLog.enabled = false
	SessionLog.dir = SessionLog.DIR
	var out: Array[Dictionary] = [{}, {}]
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var row: Dictionary = JSON.parse_string(line)
		var at := ["system", "perf"].find(row["ev"])
		if at >= 0:
			out[at] = row
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(LOG_DIR)
	_reset(settings, false)
	return out

func _journal(probe: GDScript, settings: Node) -> void:
	_reset(settings, false)
	var plain := _rows(settings, func() -> void: pass)
	_check("dziennik bez doboru: bez pól gfx_*", (plain[0].keys() + plain[1].keys()).all(func(k: String) -> bool: return not k.begins_with("gfx")) and not plain[1].is_empty())
	settings.quality_idx = 1
	settings.gfx_ref = 3.5
	settings.gfx_pick = "MEDIUM"
	var kept := _rows(settings, func() -> void: pass)
	_check("dziennik: wynik, wybór gry, gracz go nie ruszył", is_equal_approx(kept[0].get("gfx_ref", 0.0), 3.5) and kept[0].get("gfx_pick") == "MEDIUM" and kept[0].get("gfx_own") == false and not kept[1].has("gfx"))
	settings.quality_idx = 0
	settings.gfx_ref = 3.5
	settings.gfx_pick = "MEDIUM"
	var own := _rows(settings, func() -> void: settings.quality_idx = 2)
	_check("dziennik: gracz zmienił przed otwarciem pliku (gfx_own) i jeszcze raz w trakcie (gfx w perf)", own[0].get("gfx_own") == true and own[1].get("gfx") == "HIGH")
	var est: float = snappedf(probe.mission_ms(3.5, 2, 1.0, DisplayServer.window_get_size()), 0.1)
	_check("dziennik: przewidywany koszt przy obecnych ustawieniach (%.1f ms)" % est, is_equal_approx(own[1].get("gfx_est", -1.0), est))

func _dev(probe: GDScript, settings: Node) -> void:
	var dev: GDScript = load("res://scripts/dev/dev_gpu.gd")
	dev.apply(PackedStringArray(["--host", "--gpufitness"]))
	_check("bez flagi: nic", not settings.first_run and probe.slow == 1.0 and not probe.verbose)
	dev.apply(PackedStringArray(["--gpufit"]))
	_check("--gpufit: pierwsze uruchomienie na tej karcie i tym ekranie", settings.first_run and probe.verbose and probe.slow == 1.0 and probe.screen == Vector2i.ZERO)
	dev.apply(PackedStringArray(["--gpufit=2.5,2560x1440"]))
	_check("--gpufit=2.5,2560x1440: karta 2,5 razy wolniejsza i inny ekran", probe.slow == 2.5 and probe.screen == Vector2i(2560, 1440))
	settings.first_run = false
	probe.slow = 1.0
	probe.screen = Vector2i.ZERO
	probe.verbose = false

## Materiał sceny odniesienia ma mieć ten sam shader co blacha i drewno w lesie pod menu: na nowym komputerze kompiluje się wtedy raz.
func _material(probe: GDScript) -> void:
	var warm: GDScript = load("res://scripts/pipe_warm.gd")
	var dress: GDScript = load("res://scripts/range3d/range_dress.gd")
	_check("scena odniesienia i las menu mają wspólny shader", warm.look_one(probe._prepare()) == warm.look_one(dress.material("steel")))
