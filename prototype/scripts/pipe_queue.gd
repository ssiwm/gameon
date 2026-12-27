extends Node
## Potoki karty graficznej kompilowane w tle, gdy obraz idzie dalej (pod planszą robi to pipe_warm.gd).
##
## Na nowym komputerze sterownik kompiluje oświetlony shader 1,5–4 s. Pierwszy taki rysunek w grze zatrzymywał obraz na cały ten czas:
## ława rusznikarza 4,5 s, wejście na strzelnicę 4,6 s, karta prasy 3,1 s. Tu te same potoki powstają w wątkach silnika, zanim będą potrzebne.
##
## Pomiar 2026-12-27 (RTX 3080): płaci się za każdą parę „shader, zwykły albo wygaszany”. Drugi układ wierzchołków, inne wygładzanie krawędzi
## widoku albo sonda odbić z tym samym shaderem to już ok. 10 ms, więc jedno zamówienie na parę wystarcza.
##
## Zasady (57 shaderów mapy 1.1 na zimno: mediana klatki 16,7 ms, p99 17,6 ms):
## - wystarcza niewidoczny wzorzec (jeden trójkąt) daleko od kamer: silnik zleca potoki węzła, gdy ten powstaje, a nie, gdy go rysuje;
## - jeden oświetlony shader to do pięciu zadań w puli wątków. Kilka shaderów naraz zajmowało ją całą, a klatka, która też potrzebuje puli,
##   stała wtedy 0,3–4 s. Następny wzorzec wchodzi więc dopiero, gdy sonda (`_probe_free`) naliczy dość wolnych wątków (`need`);
## - shader wczytuje się w wątku pomocniczym (z dysku 20–85 ms), a materiał powstaje dopiero, gdy silnik skończył jego SPIR-V: wcześniej
##   główny wątek czekałby na tę kompilację;
## - wzorce znikają na końcu, gdy pula jest pusta: zwolnienie w trakcie kompilacji czeka na jej koniec.

const PipeWarm := preload("res://scripts/pipe_warm.gd")

const AHEAD := 4                                 ## tyle shaderów wczytanych na zapas
const SETTLE_MS := 350                           ## tyle po wczytaniu silnik kończy SPIR-V shadera, gdy pula jest zajęta
const MIN_THREADS := 8                           ## przy mniejszej puli kompilacja w tle zajęłaby ją całą: plansza czeka na kolejkę (`blocks`)
const PIPES := 5                                 ## najwięcej potoków jednego wzorca
const CLOSE_MS := 250                            ## tyle zamykanie czeka na pulę, zanim da znać (`close`)
const FAR := Vector3(0.0, 9000.0, 0.0)           ## tu stoją wzorce: poza zasięgiem kamer i świateł

static var hold := false                         ## plansza buduje świat: nic nowego nie wchodzi (view3d.gd)
static var closed := false                       ## gra się zamyka (`close`)
static var rush := false                         ## plansza czeka na kolejkę: następny wzorzec wchodzi przy mniejszej liczbie wolnych wątków
static var forced := false                       ## dev: kolejka działa także bez karty (pipe_guard.gd, test_pipe_queue.gd)
static var _node: Node = null                    ## jedyna kolejka, dziecko korzenia: przeżywa zmianę sceny
static var _seen := {}                           ## skrót wzorca → true: każdy raz na uruchomienie gry

signal emptied                                   ## wszystko skompilowane

var _todo: Array[Dictionary] = []                ## {what, fades: [bool, …]} albo {mat, fades}, {make} — jeszcze nietknięte
var _busy := {}                                  ## wczytywany właśnie shader: wpis z `task`
var _ready_list: Array[Dictionary] = []          ## wczytane: wpis z `mat` albo `shader` i `at`
var _samples: Array[Node3D] = []
var _total := 0                                  ## zamówień od ostatniego opróżnienia
var _t0 := 0                                     ## ms: początek tej partii
var _threads := OS.get_processor_count()

var _group := -1                                 ## sonda w toku
var _group_at := 0
var _hits := {}
var _hits_m := Mutex.new()
var _calm_at := 0                                ## początek ostatniej sondy, która zastała pulę wolną
var _calm := 0                                   ## ile takich z rzędu
var _drawn := -1                                 ## `Engine.get_frames_drawn()` w chwili ostatniej czynności: silnik zleca kompilację dopiero, gdy rysuje

## Zamówienie: lista [co, wygaszany] albo samo „co”: treść shadera, wygląd materiału standardowego („std …”, PipeWarm.look_one), gotowy
## Material (z następnymi przebiegami) albo funkcja (nie lambda: rozpoznaje ją nazwa), która zwraca węzeł 3D (Label3D). `front` — przed tym,
## co już czeka.
static func feed(list: Array, front := false) -> void:
	if not works():
		return
	var add: Array[Dictionary] = []
	var by := {}                                      # „co” → wpis: zwykły i wygaszany z jednego wczytania
	for o: Variant in list:
		var fade: bool = o is Array and (o as Array).size() > 1 and o[1]
		var what: Variant = o[0] if o is Array else o
		if what is Material:
			var m: Material = what
			while m != null:
				_order(add, by, PipeWarm.look_one(m), fade, {"mat": m})
				m = m.next_pass
		elif what is Callable:
			_order(add, by, String((what as Callable).get_method()), fade, {"make": what})
		else:
			_order(add, by, what, fade, {"what": what})
	if add.is_empty():
		return
	var n := _get_node()
	if n._total == 0:
		n._t0 = Time.get_ticks_msec()
	n._total += add.size()
	if front:
		add.append_array(n._todo)
		n._todo = add
	else:
		n._todo.append_array(add)
	n.set_process(true)

static func _order(add: Array[Dictionary], by: Dictionary, key: String, fade: bool, e: Dictionary) -> void:
	var k := key.md5_text() + ("~" if fade else "")
	if _seen.has(k):
		return
	_seen[k] = true
	if by.has(key):
		by[key]["fades"].append(fade)
		return
	e["fades"] = [fade]
	by[key] = e
	add.append(e)

## Czy zamówienie (jak w `feed`) już przyszło: dev (pipe_guard.gd).
static func ordered(key: String, fade: bool) -> bool:
	return _seen.has(key.md5_text() + ("~" if fade else ""))

## Czy jest co kompilować: silnik na karcie graficznej (headless i tryb zgodności nie mają potoków).
static func works() -> bool:
	return forced or RenderingServer.get_rendering_device() != null and RenderingServer.get_current_rendering_method() == "forward_plus"

## Wzorce, które czekają albo się kompilują.
static func left() -> int:
	return _node.count() if is_instance_valid(_node) else 0

## Plansza ma poczekać na kolejkę: na tym procesorze kompilacja w trakcie gry zatrzymywałaby obraz.
static func blocks(threads := OS.get_processor_count()) -> bool:
	return left() > 0 and threads < MIN_THREADS

## Ile wolnych wątków z `threads` musi być, żeby wszedł następny wzorzec.
static func need(threads: int, hurry := false) -> int:
	if threads < MIN_THREADS:
		return maxi(threads - 1, 1)
	return mini(PIPES + 1, threads) if hurry else maxi(threads / 2, PIPES + 2)

## Przed zamknięciem programu (audio_director.gd `quit_game`): kolejka staje, a zadania o niskim priorytecie schodzą z puli. Silnik dokańcza
## w nich szybsze wersje potoków. Pulę zamyka dopiero, gdy każdy wątek zgłosi bezczynność, a wątku, który zasnął przy niepustej kolejce tych
## zadań, nikt już nie budzi (Godot 4.7.2, WorkerThreadPool RUNLEVEL_PRE_EXIT_LANGUAGES): proces gry zostawał w pamięci na zawsze.
## `late` jest wołane raz, gdy trwa to dłużej niż CLOSE_MS.
static func close(late := Callable()) -> void:
	closed = true
	if is_instance_valid(_node):
		_node._todo.clear()
	var t0 := Time.get_ticks_msec()
	var last := WorkerThreadPool.add_task(func() -> void: pass, false, "koniec gry")      # ta kolejka jest po kolei: znacznik rusza ostatni
	while not WorkerThreadPool.is_task_completed(last):
		if late.is_valid() and Time.get_ticks_msec() - t0 > CLOSE_MS:
			late.call()
			late = Callable()
		await (Engine.get_main_loop() as SceneTree).process_frame
	WorkerThreadPool.wait_for_task_completion(last)

static func _get_node() -> Node:
	if not is_instance_valid(_node):
		_node = new()
		_node.name = "PipeQueue"
		_node.process_mode = Node.PROCESS_MODE_ALWAYS
		_node.process_priority = -4096                # sonda na początku klatki: kończy się, zanim silnik użyje puli do rysowania
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_node)
	return _node

func count() -> int:
	return _todo.size() + _ready_list.size() + (0 if _busy.is_empty() else 1) + _samples.size()

func _exit_tree() -> void:
	_wait_all()

func _wait_all() -> void:
	if not _busy.is_empty():
		WorkerThreadPool.wait_for_task_completion(_busy["task"])
		_busy = {}
	if _group >= 0:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1

func _process(_delta: float) -> void:
	_collect()
	if hold or closed or _drawn == Engine.get_frames_drawn() and DisplayServer.get_name() != "headless":
		return                                        # także okno zwinięte do paska: nic się nie rysuje, więc nic się nie kompiluje
	var free := _probe_free()
	if free < 0:
		return                                        # sonda jeszcze trwa
	if free < need(_threads, rush):
		_probe()
		return
	var now := Time.get_ticks_msec()
	if _busy.is_empty() and _ready_list.size() < AHEAD and not _todo.is_empty():
		_load(_todo.pop_front())
		_drawn = Engine.get_frames_drawn()
	elif not _ready_list.is_empty() and (now - int(_ready_list[0]["at"]) >= SETTLE_MS or _calm_at > int(_ready_list[0]["at"])):
		_show(_ready_list[0])
		_drawn = Engine.get_frames_drawn()
	elif _todo.is_empty() and _busy.is_empty() and _ready_list.is_empty() and _calm >= 5:
		_finish()
	else:
		_probe()

## Shader wchodzi do wątku pomocniczego. Własny: nowy obiekt, wspólny dla gry (PipeWarm.shader) dopiero, gdy jest gotowy. Co gra już ma,
## od razu czeka na wzorzec. Bez karty (`forced`) wątku nie ma: atrapa renderera nie znosi tworzenia zasobów z dwóch wątków naraz.
func _load(e: Dictionary) -> void:
	e["at"] = 0
	if e.has("mat") or e.has("make"):
		_ready_list.append(e)
		return
	var what: String = e["what"]
	var std := what.begins_with("std") or what.begins_with("orm")
	if std and (PipeWarm.kept(what) != null or forced):
		e["mat"] = PipeWarm.kept(what) if PipeWarm.kept(what) != null else PipeWarm.slim(PipeWarm.parse_look(what))
	elif not std and (PipeWarm.made(what) != null or forced):
		e["shader"] = PipeWarm.shader(what)
	if e.has("shader") or e.has("mat"):
		_ready_list.append(e)
		return
	if std:
		var m: Material = PipeWarm.parse_look(what)
		e["mat"] = m
		# silnik buduje shadery zmienionych materiałów na końcu klatki w głównym wątku; wątek pomocniczy musi zacząć pierwszy
		var started := [false]
		e["task"] = WorkerThreadPool.add_task(_build_std.bind(m, started), true, "potok std")
		var t0 := Time.get_ticks_usec()
		while not started[0] and Time.get_ticks_usec() - t0 < 2000:
			OS.delay_usec(10)
	else:
		var sh := Shader.new()
		e["shader"] = sh
		e["task"] = WorkerThreadPool.add_task(_build_own.bind(sh, what), true, "potok")
	_busy = e

static func _build_own(sh: Shader, code: String) -> void:
	sh.code = code
	sh.get_rid()

## Jedyna metoda dostępna ze skryptu, która buduje shader materiału standardowego bez tworzenia samego materiału w silniku (ten czekałby
## w głównym wątku na SPIR-V).
static func _build_std(m: Material, started: Array) -> void:
	started[0] = true
	m.inspect_native_shader_code()

func _collect() -> void:
	if _busy.is_empty() or not WorkerThreadPool.is_task_completed(_busy["task"]):
		return
	WorkerThreadPool.wait_for_task_completion(_busy["task"])
	if _busy.has("mat"):
		PipeWarm.keep(_busy["mat"])
	_busy["at"] = Time.get_ticks_msec()
	_ready_list.append(_busy)
	_busy = {}

## Jeden wzorzec naraz: wersja wygaszana to drugi, tak samo długi komplet potoków.
func _show(e: Dictionary) -> void:
	var fade: bool = (e["fades"] as Array).pop_front()
	var s: Node3D
	if e.has("make"):
		s = (e["make"] as Callable).call()
	else:
		if e.has("shader"):
			var own := ShaderMaterial.new()
			own.shader = PipeWarm.adopt(e["shader"])
			e.erase("shader")
			e["mat"] = own
		s = PipeWarm.sample(PipeWarm.slim(e["mat"]), fade)
	s.position = FAR
	add_child(s)
	_samples.append(s)
	if (e["fades"] as Array).is_empty():
		_ready_list.pop_front()

func _finish() -> void:
	for s in _samples:
		s.queue_free()
	_samples.clear()
	set_process(false)
	print("[PIPE-QUEUE] %d shaderów w tle, %.1f s" % [_total, (Time.get_ticks_msec() - _t0) / 1000.0])
	_total = 0
	emptied.emit()

## Ile wątków puli było wolnych w chwili sondy; −1: sonda trwa. Sonda to krótka praca grupowa: liczy, ile różnych wątków ją podjęło.
func _probe_free() -> int:
	if _group < 0:
		_probe()
		return -1
	if not WorkerThreadPool.is_group_task_completed(_group):
		return -1
	WorkerThreadPool.wait_for_group_task_completion(_group)
	_group = -1
	var free := _hits.size()
	if free >= _threads - 2:
		_calm_at = _group_at
		_calm += 1
	else:
		_calm = 0
	return free

func _probe() -> void:
	_hits = {}
	_group_at = Time.get_ticks_msec()
	_group = WorkerThreadPool.add_group_task(_hit, _threads, _threads, true, "wolne wątki")

func _hit(_i: int) -> void:
	_hits_m.lock()
	_hits[OS.get_thread_caller_id()] = true
	_hits_m.unlock()
	OS.delay_usec(1000)
