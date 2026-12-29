extends SceneTree
## Praca w tle na własnych wątkach (scripts/bg_work.gd), gdy pula silnika jest zajęta, jak na nowym komputerze przez pierwsze minuty gry:
##   godot --headless --path prototype -s tools/test_bg_work.gd              → ostatni wiersz: [BG-WORK] PASS / FAIL (n)
##   godot --headless --path prototype -s tools/test_bg_work.gd -- --quit    → gra kończy się w trakcie pracy: czeka na wątek i wychodzi czysto
##  - zadania niskiego priorytetu zatykają pulę, a zlecenie silnika naprawdę w niej stoi; mimo to przychodzą broń na ławę i do ręki, jej cięcie
##    na części, strój, model wroga z danymi, wyposażenie strzelnicy, przedmiot i grafika komunikatu;
##  - widok zamknięty w trakcie wczytywania niczego po sobie nie zostawia, a nowy obrazek nie zatrzymuje klatki;
##  - prace idą po kolei; plik czyta się raz, także odbierany w trakcie czytania i zlecony przez dwa skrypty; brak pliku, plik uszkodzony,
##    rezygnacja; liczenie dokończone, porzucone i przerwane;
##  - odbiór i zamknięcie nie wieszają gry, gdy wątek czeka na główny (klipy postaci);
##  - żaden skrypt gry nie czyta ani nie liczy w tle w puli silnika, a pliki z art/ zależą tylko od tekstur.

const BgWork := preload("res://scripts/bg_work.gd")
const CLIPS := "res://art/char3d/mpfb/male_scav_player_data.res"      ## wczytany oddaje się obcemu wątkowi dopiero, gdy główny opróżni kolejkę komunikatów
const GUNS := "res://art/char3d/"
const WAIT_MS := 20000                       ## tyle najwyżej czeka na jedną rzecz
const PROMPT_MS := 3000                      ## tyle najwyżej trwa to, co ma stać się od razu: na wolnym komputerze samo wczytanie modelu to 0,5 s
## Kto może korzystać z puli silnika: las pod menu, dźwięki (wszystkie zlecone na starcie), krok pod planszą i sama kolejka shaderów. Nic z tego nie
## ma skryptów: scena ze skryptami potrafi tam zawiesić grę (boot.gd).
const ENGINE_POOL := ["menu_forest.gd", "audio_director.gd", "cave3d.gd", "pipe_queue.gd", "bg_work.gd"]

var _fails := 0
var _reader := Reader.new()

## Pliki „*.probe”: zapisuje, co i w którym wątku czyta. Plik z „wolny” w nazwie czeka na znak, a z „zepsuty” się nie wczytuje.
class Reader extends ResourceFormatLoader:
	var log := []                            ## nazwy plików i prac po kolei; „ (główny)” — czytał główny wątek
	var go := Semaphore.new()
	var _mx := Mutex.new()

	func note(what: String) -> void:
		_mx.lock()
		log.append(what + (" (główny)" if OS.get_thread_caller_id() == OS.get_main_thread_id() else ""))
		_mx.unlock()

	func _get_recognized_extensions() -> PackedStringArray:
		return PackedStringArray(["probe"])

	func _handles_type(_type: StringName) -> bool:
		return true

	func _get_resource_type(path: String) -> String:
		return "Resource" if path.ends_with(".probe") else ""

	func _exists(path: String) -> bool:
		return not path.contains("brak")

	func _load(path: String, _original: String, _sub_threads: bool, _cache: int) -> Variant:
		note(path.get_file().get_basename())
		if path.contains("wolny"):
			go.wait()
		return ERR_FILE_CORRUPT if path.contains("zepsuty") else Resource.new()

func _check(ok: bool, what: String) -> void:
	print("[BG-WORK] %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fails += 1

func _initialize() -> void:
	(_quit_busy if "--quit" in OS.get_cmdline_user_args() else _run).call_deferred()

func _run() -> void:
	ResourceLoader.add_resource_format_loader(_reader, true)
	_sources()
	_leaves()
	await _order()
	await _files()
	await _counting()
	await _waiting_for_main()
	ResourceLoader.remove_resource_format_loader(_reader)
	await _left_behind()
	await _jammed()
	_end()

func _end() -> void:
	print("[BG-WORK] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _until(ready: Callable) -> bool:
	var t0 := Time.get_ticks_msec()
	while not ready.call():
		if Time.get_ticks_msec() - t0 > WAIT_MS:
			return false
		await process_frame
	return true

func _path(name: String) -> String:
	return "res://%s.probe" % name

# ---------------------------------------------------------------- mechanizm

## Zajmuje wątek (bez okna jest jeden) do `_release`.
func _hold() -> Array:
	var gate := Semaphore.new()
	var job := BgWork.run(gate.wait)
	await _until(func() -> bool: return not BgWork._line.has(job))
	return [gate, job]

func _release(held: Array) -> void:
	(held[0] as Semaphore).post()
	BgWork.finish(held[1])

func _idle() -> bool:
	return BgWork._busy == 0

func _order() -> void:
	var held: Array = await _hold()
	BgWork.run(_reader.note.bind("pierwsza"))
	BgWork.request(_path("plik"))
	var last := BgWork.run(_reader.note.bind("ostatnia"))
	_check(_reader.log.is_empty() and BgWork._line.size() == 3, "zajęty wątek: prace czekają w kolejce (%d)" % BgWork._line.size())
	_release(held)
	await _until(BgWork.done.bind(last))
	_check(_reader.log == ["pierwsza", "plik", "ostatnia"], "pliki i liczenie idą po kolei, poza głównym wątkiem: %s" % [_reader.log])
	_check(BgWork.status(_path("plik")) == ResourceLoader.THREAD_LOAD_LOADED and BgWork.take(_path("plik")) != null, "plik czeka na odbiór")
	_check(BgWork.status(_path("plik")) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE and BgWork.take(_path("plik")) == null, "… jeden raz")

func _files() -> void:
	_reader.log.clear()
	var held: Array = await _hold()
	BgWork.request(_path("a"))
	BgWork.request(_path("b"))
	_check(BgWork.status(_path("a")) == ResourceLoader.THREAD_LOAD_IN_PROGRESS, "zlecony plik jest w toku")
	_check(BgWork.take(_path("a")) != null and _reader.log == ["a (główny)"], "niezaczęty odbiór wczytuje od razu, bez czekania na kolejkę: %s" % [_reader.log])
	BgWork.drop(_path("b"))
	_release(held)
	await _until(_idle)
	_check(_reader.log.size() == 1 and BgWork.status(_path("b")) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "pliku, z którego ktoś zrezygnował, nikt nie czyta: %s" % [_reader.log])

	_reader.log.clear()
	BgWork.request(_path("wolny"))
	await _until(func() -> bool: return not _reader.log.is_empty())
	var later := Thread.new()
	later.start(func() -> void:
		OS.delay_msec(100)
		_reader.go.post())
	var slow := BgWork.take(_path("wolny"))
	later.wait_to_finish()
	await _until(_idle)
	_check(slow != null and _reader.log == ["wolny"], "odbiór w trakcie czytania dostaje ten sam plik, bez drugiego czytania: %s" % [_reader.log])

	_reader.log.clear()
	BgWork.request(_path("wspólny"))
	BgWork.request(_path("wspólny"))
	await _until(func() -> bool: return BgWork.status(_path("wspólny")) == ResourceLoader.THREAD_LOAD_LOADED)
	var one := BgWork.take(_path("wspólny"))
	var two := BgWork.take(_path("wspólny"))
	_check(one != null and one == two and _reader.log.size() == 1 and BgWork.take(_path("wspólny")) == null, "dwa zlecenia tego samego pliku: jedno czytanie, dwa odbiory")
	BgWork.request(_path("wspólny"))
	_check(BgWork.status(_path("wspólny")) == ResourceLoader.THREAD_LOAD_LOADED and BgWork.take(_path("wspólny")) == one and _reader.log.size() == 1, "plik, który gra już ma, jest gotowy od razu")

	_check(BgWork.request(_path("brak")) == ERR_FILE_NOT_FOUND and BgWork.status(_path("brak")) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "nie ma takiego pliku: błąd od razu")
	for i in 2:                                            # druga próba czyta plik od nowa
		BgWork.request(_path("zepsuty"))
		await _until(func() -> bool: return BgWork.status(_path("zepsuty")) != ResourceLoader.THREAD_LOAD_IN_PROGRESS)
		_check(BgWork.status(_path("zepsuty")) == ResourceLoader.THREAD_LOAD_FAILED and BgWork.take(_path("zepsuty")) == null, "uszkodzony plik, próba %d: niewczytany, odbiór pusty" % (i + 1))
	_check(_reader.log.count("zepsuty") == 2, "po nieudanym wczytaniu następne zlecenie próbuje od nowa")

	_reader.log.clear()
	BgWork.request(_path("wolny_porzucony"))
	await _until(func() -> bool: return not _reader.log.is_empty())
	BgWork.drop(_path("wolny_porzucony"))
	_check(BgWork.status(_path("wolny_porzucony")) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE, "rezygnacja w trakcie czytania nie czeka na wątek")
	_reader.go.post()
	await _until(_idle)
	_check(BgWork._files.is_empty() and BgWork._line.is_empty(), "nic nie zostaje: plików %d, prac %d" % [BgWork._files.size(), BgWork._line.size()])

func _counting() -> void:
	_reader.log.clear()
	var add := func(a: int, b: int) -> int:
		_reader.note("dodawanie")
		return a + b
	var held: Array = await _hold()
	var early := BgWork.run(add.bind(2, 5))
	_check(BgWork.finish(early) == 7 and _reader.log == ["dodawanie (główny)"], "niezaczęte liczenie kończy główny wątek: %s" % [_reader.log])
	var dropped := BgWork.run(add.bind(1, 1))
	BgWork.stop(dropped)
	_check(BgWork.done(dropped) and dropped.out == null, "porzucone przed startem jest zamknięte, bez wyniku")
	_release(held)
	await _until(_idle)
	_check(_reader.log.size() == 1, "… i nikt go nie liczy: %s" % [_reader.log])
	for how: Callable in [BgWork.finish, BgWork.stop]:
		var go := Semaphore.new()
		var slow := BgWork.run(func() -> int:
			go.wait()
			return 3)
		await _until(func() -> bool: return not BgWork._line.has(slow))
		var later := Thread.new()                          # znak przychodzi, gdy główny już czeka; stała długość pracy mijała, zanim zajęty komputer o nią zapytał
		later.start(func() -> void:
			OS.delay_msec(100)
			go.post())
		how.call(slow)
		_check(BgWork.done(slow) and slow.out == 3, "%s na trwającym liczeniu czeka, aż się skończy" % how.get_method())
		later.wait_to_finish()

## Wczytany zasób z połączeniami „changed” silnik oddaje obcemu wątkowi dopiero, gdy główny opróżni swoją kolejkę komunikatów.
func _waiting_for_main() -> void:
	BgWork.request(CLIPS)
	OS.delay_msec(600)                                     # główny stoi, a plik czyta się kilkadziesiąt ms
	_check(BgWork.status(CLIPS) == ResourceLoader.THREAD_LOAD_IN_PROGRESS, "wątek z klipami postaci czeka na główny")
	var t0 := Time.get_ticks_msec()
	var clips := BgWork.take(CLIPS)
	_check(clips != null and Time.get_ticks_msec() - t0 < PROMPT_MS, "odbiór klipów nie czeka na wątek (%d ms)" % (Time.get_ticks_msec() - t0))
	_check(await _until(_idle), "wątek kończy po najbliższej klatce")
	clips = null
	await process_frame
	BgWork.request(CLIPS)
	OS.delay_msec(600)
	t0 = Time.get_ticks_msec()
	BgWork.close()
	_check(BgWork._crew.is_empty() and BgWork._files.is_empty() and _idle() and Time.get_ticks_msec() - t0 < PROMPT_MS, "zamknięcie gry z takim wątkiem trwa %d ms" % (Time.get_ticks_msec() - t0))
	_check(BgWork.finish(BgWork.run(func() -> int: return 7)) == 7, "po zamknięciu da się zacząć od nowa")

## Wątek jest zajęty, więc nic ze zleconych rzeczy nie zdąży przyjść.
func _left_behind() -> void:
	var held: Array = await _hold()
	var world: GDScript = load("res://scripts/view3d.gd")
	world.perf_live = true
	var view: Node = world.new()
	view._item_ready("medkit")
	(load("res://scripts/gun_model.gd") as GDScript).warm(GUNS + "gun_srut8.glb")
	(load("res://scripts/look_prep.gd") as GDScript).is_ready((load("res://scripts/look.gd") as GDScript).code(1, 1, 0, 0, 0, 1))
	var asked := BgWork._files.size()
	view._exit_tree()
	_check(asked == 4 and BgWork._files.is_empty() and BgWork._line.is_empty(), "widok zamknięty przed końcem wczytywania (przedmiot, broń, strój, twarz: %d) niczego nie zostawia: %s" % [asked, BgWork._files.keys()])
	view.free()
	world.perf_live = false
	var icons: GDScript = load("res://scripts/notify_icons.gd")
	_check(icons.tex("res://art/hud/medkit.png") == null, "nowa grafika komunikatu nie zatrzymuje klatki")
	_release(held)
	await _comes("… i przychodzi, gdy wątek ma czas", func() -> bool: return icons.tex("res://art/hud/medkit.png") != null)

# ---------------------------------------------------------------- zatkana pula silnika

func _jammed() -> void:
	var gate := Semaphore.new()
	var pipes: Array[int] = []
	for i in OS.get_processor_count():
		pipes.append(WorkerThreadPool.add_task(gate.wait, false, "potok"))
	var engine := GUNS + "gun_p64.glb"
	ResourceLoader.load_threaded_request(engine)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1000:
		await process_frame
	_check(ResourceLoader.load_threaded_get_status(engine) == ResourceLoader.THREAD_LOAD_IN_PROGRESS, "pula zatkana: zlecenie silnika stoi za potokami shaderów")

	var guns: GDScript = load("res://scripts/gun_model.gd")
	var pose: GDScript = load("res://scripts/weapon_parts_pose.gd")
	guns.warm(GUNS + "gun_srut8.glb")
	t0 = Time.get_ticks_msec()
	_check(guns.scene(GUNS + "gun_srut8.glb") != null and Time.get_ticks_msec() - t0 < PROMPT_MS, "broń do ręki, o którą gra prosi zaraz po zleceniu (%d ms)" % (Time.get_ticks_msec() - t0))
	await _comes("broń na karcie ławy", guns.is_ready.bind(GUNS + "fp/gun_m83.glb"))
	await _comes("broń pocięta na ruchome kawałki", guns.prepare.bind("hkm9", [], func(g: Node3D) -> void: pose.new().bind(g, "hkm9")))
	_check(not guns._cuts.is_empty() and guns._jobs.is_empty(), "… przez cięcie w tle (siatek: %d)" % guns._cuts.size())

	var prep: GDScript = load("res://scripts/look_prep.gd")
	await _comes("strój w szafce", prep.is_ready.bind((load("res://scripts/look.gd") as GDScript).code(1, 1, 0, 0, 0, 1)))
	var data: GDScript = load("res://scripts/model_data.gd")
	await _comes("wróg z danymi skóry", data.is_ready.bind("res://art/enemy3d/stalker.glb"))
	_check(data._held.has(data.file_of("res://art/enemy3d/stalker.glb", "")), "… dane rozpakowane w tle czekają na model")

	var dress: GDScript = load("res://scripts/range3d/range_dress.gd")
	dress.warm()
	var list: Array = dress._pending.keys()
	t0 = Time.get_ticks_msec()
	var empty := list.filter(func(p: String) -> bool: return dress.res(p) == null)
	_check(list.size() > 20 and empty.is_empty() and Time.get_ticks_msec() - t0 < WAIT_MS, "wejście na strzelnicę zaraz po dojściu do drzwi: %d plików w %d ms %s" % [list.size(), Time.get_ticks_msec() - t0, empty])

	var world: GDScript = load("res://scripts/view3d.gd")
	world.perf_live = true                                 # bez planszy gra wczytuje przedmioty od razu, a tu mają iść w tle jak w misji
	var view: Node = world.new()
	_check(not view._item_ready("medkit"), "nowy przedmiot nie zatrzymuje klatki")
	await _comes("przedmiot na ziemi", view._item_ready.bind("medkit"))
	_check(view._item_scene("medkit") != null, "… i ma model")
	view.free()
	world.perf_live = false
	var icons: GDScript = load("res://scripts/notify_icons.gd")
	await _comes("grafika komunikatu", func() -> bool: return icons.tex("res://art/hud/ammo.png") != null)

	_check(ResourceLoader.load_threaded_get_status(engine) == ResourceLoader.THREAD_LOAD_IN_PROGRESS, "a zlecenie silnika przez cały ten czas stało")
	for i in pipes.size():
		gate.post()
	for id in pipes:
		WorkerThreadPool.wait_for_task_completion(id)
	ResourceLoader.load_threaded_get(engine)
	prep.drain()
	data.drain()
	guns.drain()
	_check(BgWork._files.is_empty() and BgWork._line.is_empty(), "po zamknięciu widoku nic nie czeka na odbiór: %s" % [BgWork._files.keys()])

func _comes(what: String, ready: Callable) -> void:
	var t0 := Time.get_ticks_msec()
	var ok: bool = await _until(ready)
	_check(ok, "%s: %s po %d ms" % [what, "gotowe" if ok else "NIE przyszło", Time.get_ticks_msec() - t0])

# ---------------------------------------------------------------- źródła

func _sources() -> void:
	var all := _scripts("res://scripts")
	var bad := []
	for path: String in all:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			var code := line.get_slice("#", 0)
			if not path.get_file() in ENGINE_POOL and (code.contains("load_threaded_") or code.contains("WorkerThreadPool.")):
				bad.append("%s: %s" % [path.get_file(), code.strip_edges().left(80)])
	_check(all.size() > 200 and bad.is_empty(), "żaden z %d skryptów nie czyta ani nie liczy w tle w puli silnika %s" % [all.size(), bad])

func _scripts(dir: String) -> Array:
	return _files_in(dir, ["gd"], "dev")

func _files_in(dir: String, kinds: Array, skip := "") -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.trim_suffix(".import").get_extension() in kinds and not out.has(dir.path_join(f.trim_suffix(".import"))):
			out.append(dir.path_join(f.trim_suffix(".import")))
	for d in DirAccess.get_directories_at(dir):
		if d != skip:
			out.append_array(_files_in(dir.path_join(d), kinds, skip))
	return out

## Plik X, który zależy od innej sceny, klipów albo materiału D, potrafi zawiesić grę na zawsze: gdy D czyta osobno drugi wątek, oba czekają,
## aż główny opróżni kolejkę komunikatów, a główny w `take(X)` czeka na pierwszy. Bez okna jest jeden wątek, więc widać to tylko tutaj.
func _leaves() -> void:
	var all := _files_in("res://art", ["glb", "gltf", "res", "tres", "tscn", "scn"])
	var bad := []
	for path: String in all:
		for d in ResourceLoader.get_dependencies(path):
			var dep := d.get_slice("::", 2) if d.contains("::") else d
			if not dep.get_extension() in ["png", "jpg", "webp", "exr", "svg"]:
				bad.append("%s → %s" % [path.trim_prefix("res://art/"), dep])
	_check(all.size() > 300 and bad.is_empty(), "żaden z %d plików z art/ nie zależy od niczego poza teksturami %s" % [all.size(), bad.slice(0, 5)])

# ---------------------------------------------------------------- koniec gry w trakcie pracy

func _quit_busy() -> void:
	BgWork.request(CLIPS)
	var last: BgWork.Job
	for i in 5:
		last = BgWork.run(OS.delay_msec.bind(50))
	OS.delay_msec(400)
	_check(BgWork.status(CLIPS) == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not BgWork.done(last), "koniec gry, gdy wątek czeka na główny, a za nim stoją następne prace")
	quit()

## Sprawdzane na samym końcu, gdy drzewa sceny już nie ma.
func _finalize() -> void:
	if "--quit" in OS.get_cmdline_user_args():
		_check(BgWork._crew.is_empty() and BgWork._line.is_empty(), "gra poczekała na wątek, a reszty nikt nie zaczął")
		_end()
