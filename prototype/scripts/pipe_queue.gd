extends Node
## Shadery kompilowane, zanim są potrzebne. Na nowym komputerze sterownik karty kompiluje jeden oświetlony shader 1,5–4 s, a klatka, która go
## pierwsza rysuje, stoi cały ten czas. Kolejka robi to wcześniej, w dwóch trybach:
## - w tle (`feed`), w menu i w grze: po jednym, tylko na wolnych wątkach procesora. Obraz się nie zatrzymuje, ale część klatek trwa dłużej
##   (menu: połowa do 17 ms, co dwudziesta ponad 30 ms);
## - pod planszą wczytywania (`hurry`): na pełnych obrotach, równolegle z budową świata.
## Zamówienia: pipe_book.gd (co stoi na mapie) i pipe_looks.gd (co pokaże się dopiero w grze).
##
## Jak to działa (Godot 4.7.2, pomiar 2026-12-27, RTX 3080):
## - płaci się za każdą parę „shader, zwykły albo wygaszany”. Inne wygładzanie krawędzi widoku, sonda odbić albo następny układ siatki
##   (PipeWarm.layout_of) z tym samym shaderem to już ok. 10 ms, więc zamówienie jest jedno na parę. Układy, które zna spis, robi od razu:
##   świat pokazuje się cały naraz i pierwsza klatka czekała na sto takich drobiazgów 0,6 s;
## - siatka z materiałem utworzona w wątku (`mesh_create_from_surfaces`) zleca wszystkie potoki tej pary i czeka na nie. Nic nie trzeba
##   rysować. Wersję wygaszaną silnik robi tylko dla węzła w scenie i dopiero, gdy rysuje jakikolwiek widok 3D. Staje na nią wzorzec we własnym
##   widoku kolejki, 16 × 16 px z pustym światem (`_show`), więc powstaje i w menu, i pod planszą, która świata jeszcze nie rysuje;
## - jeden shader to kilka zadań w puli wątków silnika. Kilka shaderów naraz zajmowało ją całą, a klatka, która też potrzebuje puli, stała
##   0,3–4 s. W tle następny rusza więc dopiero, gdy sonda (`Probe`) naliczy dość wolnych wątków (`need`). Pod planszą, dopóki świat się
##   buduje, zostaje `spare` wolnych: tej samej puli używają siatki jaskiń i wczytywane modele;
## - pula bierze zadania po kolei, bez pierwszeństwa. Nawet gdy plansza tylko czeka, następny shader rusza więc dopiero, gdy poprzednie są
##   już w robocie (`_room`): cała załoga naraz ustawiała 60 zadań w kolejce, każdy shader był gotowy po 8–10 s i świat stał bez pracy;
## - materiał powstaje dopiero, gdy silnik skończył SPIR-V shadera (`_settle`): wcześniej czekałby na nie główny wątek. Pod planszą z tego
##   samego powodu najpierw idzie SPIR-V wszystkich shaderów (2–3 s), a potem ich potoki (`_take`). Pomieszane blokowały grę na 18 s;
## - o potokach wzorca silnik nie zawiadamia. Są gotowe, gdy od jego narysowania każdy wątek puli był choć raz wolny (`_settled`): pula bierze
##   zadania po kolei, więc wątek, który ma czas na sondę, skończył to, co wtedy robił. Czekanie, aż wolne będą wszystkie naraz, trwało na nowym
##   komputerze 8 s dłużej: po pierwszym obrazie świata silnik przez ok. 15 s robi na kilku wątkach „szybsze” wersje potoków.

const PipeWarm := preload("res://scripts/pipe_warm.gd")

const AHEAD := 4                                 ## tyle shaderów wczytanych na zapas (tryb w tle)
const SPIRV_MS := 120                            ## tyle silnik kończy ostatnie warianty SPIR-V, gdy pula przeszła już do następnych zadań
const SPIRV_AT_ONCE := 4                         ## tyle shaderów naraz zleca SPIR-V: pula pracuje na pełnych obrotach, a kto poza kolejką potrzebuje jednego, nie czeka za setką
const MIN_THREADS := 8                           ## przy mniejszej puli w tle robi się najwyżej jeden shader naraz (`need`)
const PIPES := 5                                 ## najwięcej potoków jednego shadera
const CLOSE_MS := 250                            ## tyle zamykanie czeka na pulę, zanim da znać (`close`)
const STUCK_MS := 45000                          ## tyle bez żadnego gotowego shadera: sterownik stoi i plansza przestaje na niego czekać (`stuck`)
const CALM_MS := 8000                            ## tyle spokoju wystarcza wzorcom, gdy ktoś trzyma jeden albo dwa wątki puli na stałe (`_settled`)
const BEHIND := Vector3(0.0, 0.0, 100.0)         ## tu stoją wzorce: za plecami kamery ich widoku, więc karta nic nie rysuje

enum Stage { WAITING, LOADING, LOADED, BUILDING, SHOWN }      ## czeka · wątek wczytuje shader · wczytany · wątek czeka na potoki · wzorzec stoi
enum Box { SHADER, MATERIAL, LOOK, PARTS }       ## `box` wpisu: shader z treścią albo materiał standardowy i wygląd, z którego robi go wątek; siatki wzorca

static var hold := false                         ## plansza buduje świat: w tle nic nowego nie rusza (view3d.gd)
static var alone := false                        ## plansza tylko czeka na kolejkę: potoki mogą zająć całą pulę (view3d.gd)
static var closed := false                       ## gra się zamyka (`close`)
static var forced := false                       ## dev: kolejka działa także bez karty (pipe_guard.gd, test_pipe_queue.gd)
static var dry := false                          ## dev: … z prawdziwymi wątkami, które nic nie kompilują (test_pipe_queue.gd)
static var gate := Callable()                    ## dev: … a robota (`box`, `build`) kończy się dopiero, gdy ta funkcja pozwoli (ahead_test.gd)
static var crew := 0                             ## dev: tylu wątków załogi zamiast `crew_max` (test ma iść tak samo na każdym procesorze)
static var _node: Node = null                    ## jedyna kolejka, dziecko korzenia: przeżywa zmianę sceny
static var _seen := {}                           ## klucz zamówienia → wpis z `_items` albo true, gdy gotowe

signal emptied                                   ## wszystko skompilowane

var _items: Array[Dictionary] = []               ## niegotowe, w kolejności kompilacji: {key, fade, stage, urgent, jobs, left} i co: `what`, `shader` albo `make`
var _samples: Array[Node3D] = []
var _studio: SubViewport = null                  ## widok, w którym stoją (`_show`); znika z ostatnim zamówieniem
var _total := 0                                  ## zamówień od ostatniego opróżnienia
var _t0 := 0                                     ## ms: początek tej partii
var _urgent := 0                                 ## ile z `hurry` jeszcze nie jest gotowe
var _urgent_all := 0
var _urgent_t0 := 0
var _moved := 0                                  ## ms: kiedy kolejka ostatnio coś skończyła albo dostała pilne zamówienie
var _batch := 0                                  ## numer partii z `hurry`: robota porzuconej (`let_go`) nie liczy się do postępu następnej
var _steps := 0                                  ## zrobione i wszystkie roboty dla tej partii (wczytanie i potoki albo wzorzec osobno): `progress`
var _steps_all := 0
var _threads := OS.get_processor_count()

var _crew: Array[Thread] = []                    ## wątki, które wczytują shadery i czekają na potoki; znikają z ostatnim zamówieniem
var _flying := 0                                 ## roboty oddane załodze i jeszcze nieodebrane
var _go := Semaphore.new()
var _mx := Mutex.new()                           ## chroni wszystko do końca tego akapitu
var _loads: Array[Array] = []                    ## roboty dla załogi: [wpis, `box`, czy z potokami, numer partii albo 0 (w tle)]; tu same SPIR-V
var _builds: Array[Array] = []
var _loading := 0                                ## pilne SPIR-V w toku: potoki czekają, aż skończą się wszystkie
var _built: Array[Array] = []
var _leave := false                              ## załoga ma skończyć pracę, gdy zabraknie robót (`_dismiss`, `close`)

var _spirv := Semaphore.new()                    ## wolne miejsca z `SPIRV_AT_ONCE`
var _door := Mutex.new()                         ## wątki załogi pytają o miejsce w puli po kolei (`_room`)

var _probe: Probe = null                         ## sonda w toku (główny wątek)
var _probe_after := false                        ## … ruszyła, gdy ostatni wzorzec był już narysowany, więc stoi w kolejce puli za jego potokami
var _rested := {}                                ## wątki puli, które takie sondy zastały wolne, odkąd ten wzorzec stanął
var _busy_at := 0                                ## ms: kiedy stanął albo kiedy sonda ostatnio zastała zajęte więcej niż dwa wątki
var _drawn := -1                                 ## `Engine.get_frames_drawn()`, gdy stanął: silnik zleca jego potoki dopiero, gdy rysuje (`_caught_up`)

# ---------------------------------------------------------------- zamówienia

## Zamówienie w tle: lista [co, wygaszany, układy siatek] albo samo „co”: treść shadera, wygląd materiału standardowego („std …”,
## PipeWarm.look_one), gotowy Material (z następnymi przebiegami) albo funkcja (nie lambda: rozpoznaje ją nazwa), która zwraca węzeł 3D
## (Label3D). Bez układów: sam `PipeWarm.PLAIN`; pusta lista układów: sam kod shadera, bez potoków. `front` — przed wszystkim, co już czeka.
static func feed(list: Array, front := false) -> void:
	if works():
		_get_node()._add(_orders(list), front)

## Zamówienie, na które czeka plansza: rusza od razu na całej załodze, także to, co czekało w tle. Wersje wygaszane i węzły z funkcji (wzorce)
## stają na końcu, gdy załoga rozdała już wszystkie potoki: miejsce w puli zajmuje ten, kto pierwszy, a na resztę czeka budowa świata.
static func hurry(list: Array) -> void:
	if works() and not closed:
		_get_node()._rush(_orders(list))

## Ile pilnych zamówień jeszcze czeka.
static func urgent() -> int:
	return _node._urgent if is_instance_valid(_node) else 0

## Jaka część pilnej pracy jest już zrobiona (0–1); bez pilnych 1.
static func progress() -> float:
	return 1.0 if urgent() == 0 else minf(float(_node._steps) / maxi(_node._steps_all, 1), 1.0)

## Klucze zamówień z listy dla `waits`, bez wzorców: te stają na końcu, a krok budowy świata ma na nie nie czekać.
static func keys(list: Array) -> Array:
	return _orders(list).filter(func(o: Dictionary) -> bool: return not _posed(o)).map(func(o: Dictionary) -> String: return o["key"])

## Czy któreś z zamówień o tych kluczach jeszcze czeka albo się kompiluje.
static func waits(want: Array) -> bool:
	return want.any(func(key: String) -> bool: return _seen.get(key) is Dictionary)

## Czy kolejka od STUCK_MS nic nie skończyła, choć ma co robić.
static func stuck() -> bool:
	return left() > 0 and Time.get_ticks_msec() - _node._moved > STUCK_MS

## Porzuca to, czego nikt teraz nie robi i na co nikt nie czeka: w misji shadery innych map tylko zabierałyby jej procesor.
static func drop() -> void:
	if is_instance_valid(_node):
		_node._drop()

## Nikt już nie czeka na pilne zamówienia: plansza zeszła bez świata, sesja się skończyła albo wczytuje się inna mapa. Roboty w toku kończą się
## w tle, reszta odpada. Zostawione, trzymałyby cały procesor pod menu, a następna plansza czekałaby na shadery cudzej mapy.
static func let_go() -> void:
	hold = false
	alone = false
	if is_instance_valid(_node):
		_node._let_go()

## Czy wszystko z listy jest już skompilowane (pusta lista: nie wiadomo, więc nie).
static func done(list: Array) -> bool:
	return works() and not list.is_empty() and _orders(list).all(func(o: Dictionary) -> bool: return _seen.get(o["key"]) is bool)

## Czy zamówienie (jak w `feed`) już przyszło: dev (pipe_guard.gd).
static func ordered(what: String, fade: bool) -> bool:
	return _seen.has(_key(what, fade))

static func _key(what: String, fade: bool) -> String:
	return what.md5_text() + ("~" if fade else "")

static func _orders(list: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o: Variant in list:
		var fade: bool = o is Array and (o as Array).size() > 1 and o[1]
		var layouts: Array = o[2] if o is Array and (o as Array).size() > 2 else [PipeWarm.PLAIN]
		var what: Variant = o[0] if o is Array else o
		if what is Material:
			var m: Material = what
			while m != null:
				var o1 := {"key": _key(_name(m), fade), "fade": fade}
				if _name(m).begins_with("sh:"):
					o1["shader"] = (m as ShaderMaterial).shader
				else:
					o1["what"] = _name(m)
				out.append(o1)
				m = m.next_pass
		elif what is Callable:
			out.append({"key": _key(String((what as Callable).get_method()), fade), "fade": fade, "make": what})
		else:
			out.append({"key": _key(what, fade) + ("^" if layouts.is_empty() else ""), "fade": fade, "what": what, "layouts": layouts})
	return out

## Wspólny shader (PipeWarm.shader) rozpoznaje jego treść, więc zamówienie przez materiał i przez treść to jedno.
static func _name(m: Material) -> String:
	var sh := (m as ShaderMaterial).shader if m is ShaderMaterial else null
	return sh.code if sh != null and PipeWarm.made(sh.code) == sh else PipeWarm.look_one(m)

## Czy jest co kompilować: silnik na karcie graficznej (headless i tryb zgodności nie mają potoków).
static func works() -> bool:
	return forced or RenderingServer.get_rendering_device() != null and RenderingServer.get_current_rendering_method() == "forward_plus"

## Zamówienia, które czekają albo się kompilują.
static func left() -> int:
	return _node._items.size() if is_instance_valid(_node) else 0

## Ile wolnych wątków z `threads` musi być, żeby w tle ruszył następny shader.
static func need(threads: int) -> int:
	return maxi(threads - 1, 1) if threads < MIN_THREADS else maxi(threads / 2, PIPES + 2)

## Ile wątków z `threads` zostaje wolnych pod planszą, dopóki świat się buduje.
static func spare(threads: int) -> int:
	return clampi(threads / 4, 1, 4)

## Ile wolnych wątków z `threads` musi być pod planszą, żeby ruszyły następne pilne potoki: dwa dla nich i `spare` dla budowy świata. Procesor z dwoma
## wątkami nigdy nie ma trzech wolnych: plansza czekała na każdej mapie, aż kolejka uzna, że stoi (`STUCK_MS`).
static func room(threads: int) -> int:
	return mini(spare(threads) + 2, maxi(threads - 1, 1))

## Najwięcej wątków załogi.
static func crew_max(threads: int) -> int:
	return crew if crew > 0 else clampi(threads - 3, 1, 13)

static func _get_node() -> Node:
	if not is_instance_valid(_node):
		_node = new()
		_node.name = "PipeQueue"
		_node._spirv.post(SPIRV_AT_ONCE)
		_node.process_mode = Node.PROCESS_MODE_ALWAYS
		_node.process_priority = -4096                # sonda na początku klatki: kończy się, zanim silnik użyje puli do rysowania
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_node)
	return _node

func _add(orders: Array[Dictionary], front: bool) -> void:
	var fresh: Array[Dictionary] = []
	for o in orders:
		var old: Variant = _seen.get(o["key"])
		if old is Dictionary:
			old["left"] = false
			if front and old["stage"] == Stage.WAITING and not fresh.has(old):
				_items.erase(old)
				fresh.append(old)
		elif old == null:
			o.merge({"stage": Stage.WAITING, "urgent": false, "jobs": 0, "left": false})
			_seen[o["key"]] = o
			fresh.append(o)
			if _items.is_empty():
				_moved = Time.get_ticks_msec()
				if _total == 0:
					_t0 = _moved
			_total += 1
	if fresh.is_empty():
		return
	if front:
		_items = fresh + _items
	else:
		_items.append_array(fresh)
	set_process(true)

func _rush(orders: Array[Dictionary]) -> void:
	_add(orders, true)
	_moved = Time.get_ticks_msec()                        # od tej chwili ktoś czeka (`stuck`)
	var batch: Array[Dictionary] = []
	for o in orders:
		var e: Variant = _seen.get(o["key"])
		if e is Dictionary and not e["urgent"]:
			e["urgent"] = true
			if _urgent == 0:
				_batch += 1
				_urgent_all = 0
				_urgent_t0 = Time.get_ticks_msec()
				_steps = 0
				_steps_all = 0
			_urgent += 1
			_urgent_all += 1
			_steps_all += int(_posed(e))                      # to, co robi załoga, dolicza `_push`
			if e["stage"] == Stage.WAITING or e["stage"] == Stage.LOADED and not _posed(e):      # wczytywany dostanie potoki w `_collect`
				batch.append(e)
	for e in batch:
		if e["stage"] == Stage.WAITING:
			_push(e, false)
	for e in batch:
		if not _posed(e):
			_push(e, true)

func _drop() -> void:
	for e in _items.duplicate():
		if e["urgent"] or e["stage"] == Stage.SHOWN:
			continue
		if int(e["jobs"]) == 0:
			_forget(e)
		else:
			e["left"] = true                              # wątek trzyma jego SPIR-V: odpada w `_collect`; potoki w toku i tak się skończą

func _forget(e: Dictionary) -> void:
	_items.erase(e)
	_seen.erase(e["key"])
	_total -= 1

func _let_go() -> void:
	for job in _drop_jobs():
		_flying -= 1
		job[0]["jobs"] -= 1
		job[0]["stage"] = Stage.LOADING                   # potoki nie ruszyły: jeśli coś z niego jest w toku, to tylko SPIR-V
	for e in _items:
		e["urgent"] = false
	_urgent = 0
	_drop()

## Wzorzec zamiast wątku: wersja wygaszana i węzeł z funkcji.
static func _posed(e: Dictionary) -> bool:
	return e["fade"] or e.has("make")

# ---------------------------------------------------------------- co klatkę

func _process(_delta: float) -> void:
	_collect()
	if closed:
		return
	if _items.is_empty():
		_finish()
		return
	if hold and _samples.is_empty() and not _tail():
		return
	if _probe != null:
		if not _probe.done():
			return
		var free := _probe.count()
		if free < _threads - 2:
			_busy_at = Time.get_ticks_msec()
		if _probe_after:
			_rested.merge(_probe._hits)
			if not _samples.is_empty() and _settled():
				_clear_samples()
		if (alone or free >= (room(_threads) if _urgent > 0 else need(_threads))) and _next():
			_probe = null
			return
	_probe = Probe.new(_threads)
	_probe_after = _caught_up()

## Jeden krok naprzód: najpierw potoki tego, co wczytane, potem następny shader na zapas. Pod planszą, która buduje świat (`hold`), tylko wzorce,
## na które ona czeka. Fałsz — nie ma nic do zrobienia.
func _next() -> bool:
	var waiting := {}
	var ahead := 0
	var loading := false
	for e in _items:
		if hold and not e["urgent"]:
			continue
		match int(e["stage"]):
			Stage.LOADED:
				if not _posed(e):
					_push(e, true)
					return true
				if _caught_up() and (not e["urgent"] or _tail()):
					_show(e)
					return true
			Stage.LOADING:
				loading = true
				ahead += 1
			Stage.WAITING:
				if waiting.is_empty():
					waiting = e
	if not waiting.is_empty() and not loading and ahead < AHEAD:
		_push(waiting, false)
		return true
	return false

## Czy z pilnych zostały już tylko wzorce: załoga ma w rękach wszystkie swoje roboty.
func _tail() -> bool:
	_mx.lock()
	var taken := _loads.is_empty() and _builds.is_empty()
	_mx.unlock()
	return taken and _items.any(func(e: Dictionary) -> bool: return e["urgent"] and e["stage"] == Stage.LOADED)

## Czy ostatni wzorzec jest już narysowany. Zminimalizowane okno nic nie rysuje: następny czeka, a reszta kolejki idzie dalej.
func _caught_up() -> bool:
	return _drawn != Engine.get_frames_drawn() or DisplayServer.get_name() == "headless"

## Czy wzorce mają już swoje potoki: każdy wątek puli był od ostatniego z nich choć raz wolny.
func _settled() -> bool:
	return _rested.size() >= _threads or Time.get_ticks_msec() - _busy_at > CALM_MS

## Znikają dopiero teraz, bo zwolnienie w trakcie kompilacji czeka na jej koniec.
func _clear_samples() -> void:
	for s in _samples:
		s.queue_free()
	_samples.clear()
	for e in _items.duplicate():
		if e["stage"] == Stage.SHOWN:
			_done(e)

func _done(e: Dictionary) -> void:
	_items.erase(e)
	_seen[e["key"]] = true
	_moved = Time.get_ticks_msec()
	if e["urgent"]:
		_urgent -= 1
		_steps += int(_posed(e))
		if _urgent == 0:
			print("[PIPE-QUEUE] pod planszą %d shaderów, %.1f s" % [_urgent_all, (Time.get_ticks_msec() - _urgent_t0) / 1000.0])

func _finish() -> void:
	set_process(false)
	_dismiss()
	if _studio != null:
		_studio.queue_free()
		_studio = null
	if _total > 0:
		print("[PIPE-QUEUE] gotowe %d shaderów, %.1f s" % [_total, (Time.get_ticks_msec() - _t0) / 1000.0])
	_total = 0
	emptied.emit()

## Wzorzec staje w widoku kolejki, a ten rysuje się raz, z końcem tej klatki: silnik zleca wtedy potoki węzłów, które doszły do scen od ostatniego
## rysowania 3D.
func _show(e: Dictionary) -> void:
	if _studio == null:
		_studio = SubViewport.new()
		_studio.name = "Studio"
		_studio.size = Vector2i(16, 16)
		_studio.own_world_3d = true
		_studio.add_child(Camera3D.new())
		add_child(_studio)
	var s: Node3D = (e["make"] as Callable).call() if e.has("make") else PipeWarm.sample(_material(e["box"]), e["fade"], _layouts(e))
	s.position = BEHIND
	_studio.add_child(s)
	_studio.render_target_update_mode = SubViewport.UPDATE_ONCE
	_samples.append(s)
	e["stage"] = Stage.SHOWN
	_drawn = Engine.get_frames_drawn()
	_rested.clear()
	_busy_at = Time.get_ticks_msec()

static func _layouts(e: Dictionary) -> Array:
	return e.get("layouts", [PipeWarm.PLAIN])

static func _material(box: Array) -> Material:
	if box[Box.SHADER] == null:
		return box[Box.MATERIAL]
	var m := ShaderMaterial.new()
	m.shader = box[Box.SHADER]
	return m

# ---------------------------------------------------------------- załoga

## Robota dla załogi: wczytać shader (`build` = fałsz) albo zlecić i odczekać jego potoki. Obiekt Shader od razu jest wspólny (PipeWarm.shader):
## gdy świat zażąda go w tej chwili, czeka na resztę tej samej kompilacji, a nie zaczyna drugiej. Materiał standardowy robi dopiero wątek:
## utworzony tutaj czekałby na swój shader na końcu tej klatki, w głównym wątku.
func _push(e: Dictionary, build: bool) -> void:
	if not e.has("box"):
		var box := [e.get("shader"), null, "", _layouts(e).map(PipeWarm.blank)]
		if e.has("what"):
			var what: String = e["what"]
			if what.begins_with("std") or what.begins_with("orm"):
				box[Box.MATERIAL] = PipeWarm.kept(what)
				box[Box.LOOK] = what
			else:
				box[Box.SHADER] = PipeWarm.shader(what)
		e["box"] = box
	e["stage"] = Stage.BUILDING if build else Stage.LOADING
	e["jobs"] += 1
	var job := [e, e["box"], build, _batch if e["urgent"] else 0]
	_flying += 1
	if e["urgent"]:
		_steps_all += 1
	if forced and not dry:                            # atrapa renderera nie znosi tworzenia zasobów z dwóch wątków naraz
		_work(job[1], build)
		_built.append(job)
		return
	_mx.lock()
	if build:
		_builds.append(job)
	else:
		_loads.append(job)
		_loading += int(e["urgent"])
	_mx.unlock()
	if _crew.size() < mini(_flying, crew_max(_threads)):
		var t := Thread.new()
		t.start(_crew_loop)
		_crew.append(t)
	_go.post()

func _crew_loop() -> void:
	while true:
		_go.wait()
		var job := _take()
		_mx.lock()
		var leave := _leave
		_mx.unlock()
		if job.is_empty():
			if leave:
				return
			continue                                  # zamówienie porzucone, zanim ktoś je wziął (`_let_go`): załoga czeka na następne
		_work(job[1], job[2])
		_mx.lock()
		_built.append(job)
		if job[3] > 0 and not job[2]:
			_loading -= 1
		_mx.unlock()

## Następna robota: najpierw SPIR-V, a pilne potoki dopiero, gdy żadne pilne SPIR-V nie trwa i pula ma na nie miejsce. Pusta: nic nie zostało.
func _take() -> Array:
	var room := false
	while true:
		_mx.lock()
		var job: Array = []
		var wait := false
		if not _loads.is_empty():
			job = _loads.pop_front()
		elif not _builds.is_empty():
			wait = _builds[0][3] > 0 and (_loading > 0 or not room)
			if not wait:
				job = _builds.pop_front()
		var asked := wait and _loading == 0
		_mx.unlock()
		if not wait:
			return job
		if asked:
			room = _room()
		if not room:
			OS.delay_msec(2)
	return []

## Czy pula ma miejsce na potoki następnego shadera. Pyta jeden wątek naraz, po chwili, w której potoki poprzedniego już do niej trafiły.
## Sonda staje za nimi w kolejce, więc już sama jej odpowiedź mówi, że wszystkie są w robocie.
func _room() -> bool:
	_door.lock()
	OS.delay_msec(3)
	var free := Probe.new(_threads).count()
	_door.unlock()
	return alone or free >= room(_threads)

## W wątku. Materiał dla shadera z treścią powstaje tu i zaraz znika, standardowy zostaje w `box`. Następne układy siatek dopiero po pierwszym:
## sterownik ma już wtedy gotowy shader i nie kompiluje go w kilku wątkach naraz.
func _work(box: Array, build: bool) -> void:
	if dry:
		OS.delay_msec(1)
		while gate.is_valid() and not gate.call(box, build):
			OS.delay_msec(1)
		return
	var sh: Shader = box[Box.SHADER]
	if not build:
		_spirv.wait()
		if sh != null:
			sh.get_rid()
		else:
			if box[Box.MATERIAL] == null:
				box[Box.MATERIAL] = PipeWarm.parse_look(box[Box.LOOK])
			# jedyna metoda dostępna ze skryptu, która buduje shader materiału standardowego bez tworzenia samego materiału w silniku
			(box[Box.MATERIAL] as Material).inspect_native_shader_code()
		if not forced:
			_settle()
		_spirv.post()
		if not forced:
			OS.delay_msec(SPIRV_MS)
		return
	if forced or sh != null and sh.get_mode() != Shader.MODE_SPATIAL:
		return                                        # cząsteczki i mgła: silnik skompilował je w całości przy utworzeniu
	var m := _material(box)
	var parts := (box[Box.PARTS] as Array).map(func(d: Dictionary) -> Dictionary: return d.merged({"material": m.get_rid()}))
	for some: Array in [parts.slice(0, 1), parts.slice(1)]:
		if not some.is_empty():
			RenderingServer.free_rid(RenderingServer.mesh_create_from_surfaces(some))

## Aż pula weźmie wszystko, co silnik zlecił przed chwilą: bierze zadania po kolei, więc gdy po jednym pustym zrobił każdy wątek, tamte już się
## zaczęły. Skończą się w ciągu `SPIRV_MS`.
func _settle() -> void:
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_nothing, _threads, _threads, true, "po SPIR-V"))

func _nothing(_i: int) -> void:
	pass

func _collect() -> void:
	_mx.lock()
	var ready := _built
	_built = []
	_mx.unlock()
	for job in ready:
		_flying -= 1
		_moved = Time.get_ticks_msec()
		if job[3] > 0 and job[3] == _batch:
			_steps += 1
		if job[1][Box.MATERIAL] != null:
			PipeWarm.keep(job[1][Box.MATERIAL])
		var e: Dictionary = job[0]
		e["jobs"] -= 1
		if job[2]:
			_done(e)
		elif e["stage"] == Stage.LOADING:
			if e["left"]:
				_forget(e)
				continue
			e["stage"] = Stage.LOADED
			if e["urgent"] and not _posed(e):
				_push(e, true)

## Załoga bez roboty kończy pracę.
func _dismiss() -> void:
	_send_home()
	for t in _crew:
		t.wait_to_finish()
	_crew.clear()
	_leave = false

func _send_home() -> void:
	_mx.lock()
	_leave = true
	_mx.unlock()
	for t in _crew:
		_go.post()

## Zabiera załodze to, czego jeszcze nie zaczęła.
func _drop_jobs() -> Array[Array]:
	_mx.lock()
	var out := _loads
	for job in _loads:
		_loading -= int(job[3] > 0)
	out.append_array(_builds)
	_loads = []
	_builds = []
	_mx.unlock()
	return out

func _exit_tree() -> void:
	_drop_jobs()
	_dismiss()
	if _probe != null:
		_probe.count()
		_probe = null

## Przed zamknięciem programu (audio_director.gd `quit_game`): kolejka staje, a zadania o niskim priorytecie schodzą z puli. Silnik dokańcza
## w nich szybsze wersje potoków. Pulę zamyka dopiero, gdy każdy wątek zgłosi bezczynność, a wątku, który zasnął przy niepustej kolejce tych
## zadań, nikt już nie budzi (Godot 4.7.2, WorkerThreadPool RUNLEVEL_PRE_EXIT_LANGUAGES): proces gry zostawał w pamięci na zawsze.
## `late` jest wołane raz, gdy trwa to dłużej niż CLOSE_MS.
static func close(late := Callable()) -> void:
	closed = true
	var staff: Array[Thread] = []
	if is_instance_valid(_node):
		_node._drop_jobs()
		staff = _node._crew
		_node._send_home()
	var t0 := Time.get_ticks_msec()
	var last := WorkerThreadPool.add_task(func() -> void: pass, false, "koniec gry")      # ta kolejka jest po kolei: znacznik rusza ostatni
	while not WorkerThreadPool.is_task_completed(last) or staff.any(func(t: Thread) -> bool: return t.is_alive()):
		if late.is_valid() and Time.get_ticks_msec() - t0 > CLOSE_MS:
			late.call()
			late = Callable()
		await (Engine.get_main_loop() as SceneTree).process_frame
	WorkerThreadPool.wait_for_task_completion(last)
	if is_instance_valid(_node):
		_node._items.clear()
		_node._dismiss()

# ---------------------------------------------------------------- sonda

## Ile wątków puli jest wolnych: krótka praca grupowa liczy, ile różnych ją podjęło.
class Probe:
	var _hits := {}
	var _mx := Mutex.new()
	var _group := -1

	func _init(threads: int) -> void:
		_group = WorkerThreadPool.add_group_task(_hit, threads, threads, true, "wolne wątki")

	func done() -> bool:
		return _group < 0 or WorkerThreadPool.is_group_task_completed(_group)

	func count() -> int:
		if _group >= 0:
			WorkerThreadPool.wait_for_group_task_completion(_group)
			_group = -1
		return _hits.size()

	func _hit(_i: int) -> void:
		_mx.lock()
		_hits[OS.get_thread_caller_id()] = true
		_mx.unlock()
		OS.delay_usec(1000)
