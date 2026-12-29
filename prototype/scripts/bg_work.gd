extends RefCounted
## Praca w tle na własnych wątkach: wczytywanie sceny głównej (boot.gd), modeli i tekstur (`request`, `status`, `take`, `drop` — jak
## w `ResourceLoader`) i liczenie (`run`, `done`, `finish`, `stop`). Wołać tylko z głównego wątku.
##
## Pula silnika się do tego nie nadaje. `load_threaded_request` i `WorkerThreadPool.add_task` dają zadania niskiego priorytetu: naraz idą najwyżej
## cztery, po kolei, a na nowym komputerze przez pierwsze minuty stoją przed nimi potoki shaderów. `load_threaded_get` czeka, aż kolejka
## dojdzie do zlecenia, więc model, który wczytuje się 70 ms, zatrzymywał obraz na 2,4 s (wejście na strzelnicę, gotowa paczka 1.7.1133), a broń
## na ławie przychodziła po kilku sekundach. Zlecenia niezaczętego nie da się też wziąć zwykłym `load`: silnik trzyma potem zasób na zawsze.
##
## Główny wątek nigdy nie czeka na wątek, tylko na wynik. Wczytany zasób z połączeniami „changed” (klipy ruchu w `*_data.res`) silnik oddaje
## obcemu wątkowi dopiero wtedy, gdy główny opróżni swoją kolejkę komunikatów, więc `wait_to_finish` na żywym wątku zawiesiłoby grę.

const PUMP := "res://default_bus_layout.tres"    ## mały plik: czekanie na niego w puli silnika opróżnia kolejkę komunikatów (`close`)

static var _files := {}                          ## ścieżka → Job
static var _line: Array[Job] = []                ## czego nikt jeszcze nie zaczął, po kolei
static var _busy := 0                            ## wątki w pracy; zmienia się razem z `_line`, więc ostatni nie odejdzie od świeżego zlecenia
static var _crew: Array[Thread] = []             ## … i te, które już skończyły, a nikt ich nie odebrał
static var _mx := Mutex.new()                    ## `_line`, `_busy` oraz `out` i `over` każdej pracy

class Job:
	var work: Callable
	var out: Variant
	var over := false
	var users := 0                               ## plik: ile zleceń czeka na odbiór

## Na 16 wątków procesora cztery, jak zadań niskiego priorytetu w puli, ale nigdy jeden: `load()` poza głównym wątkiem czeka na wszystkie potoki
## materiałów modelu, na nowym komputerze przez kilka sekund. Pula puszcza wtedy następne zadanie, a tu wątek stoi i trzyma wszystko, co jest za nim.
## Atrapa renderera (headless) nie znosi tworzenia zasobów z kilku wątków naraz.
static func crew_max() -> int:
	return 1 if DisplayServer.get_name() == "headless" else clampi(OS.get_processor_count() / 4, 2, 8)

# ---------------------------------------------------------------- pliki

## Zleca wczytanie. Ta sama ścieżka drugi raz to jedno wczytanie i osobny odbiór; plik, który gra już ma, jest gotowy od razu.
static func request(path: String) -> Error:
	if not _files.has(path):
		if not ResourceLoader.exists(path):
			return ERR_FILE_NOT_FOUND
		var job := Job.new()
		_files[path] = job
		if ResourceLoader.has_cached(path):
			_store(job, load(path))
		else:
			job.work = func() -> Resource: return load(path)
			_queue(job)
	_files[path].users += 1
	return OK

static func status(path: String) -> ResourceLoader.ThreadLoadStatus:
	if not _files.has(path):
		return ResourceLoader.THREAD_LOAD_INVALID_RESOURCE
	if not done(_files[path]):
		return ResourceLoader.THREAD_LOAD_IN_PROGRESS
	return ResourceLoader.THREAD_LOAD_FAILED if _files[path].out == null else ResourceLoader.THREAD_LOAD_LOADED

## Odbiera zasób (null — nie wczytał się). Czego nikt nie zaczął, wczytuje tutaj; co wątek właśnie czyta, `load` dostaje od silnika zaraz po nim.
static func take(path: String) -> Resource:
	var job: Job = _files.get(path)
	if job == null:
		return null
	if not done(job):
		_leave_line(job)
		_store(job, load(path))
	drop(path)
	return job.out

## Rezygnuje z odbioru. Czego nikt nie zaczął, tego już nie wczyta; co wątek czyta, przepadnie, gdy skończy.
static func drop(path: String) -> void:
	var job: Job = _files.get(path)
	if job == null:
		return
	job.users -= 1
	if job.users == 0:
		_files.erase(path)
		_leave_line(job)

# ---------------------------------------------------------------- liczenie

## Zleca `work`, funkcję, która nie potrzebuje głównego wątku.
static func run(work: Callable) -> Job:
	var job := Job.new()
	job.work = work
	_queue(job)
	return job

static func done(job: Job) -> bool:
	_mx.lock()
	var over := job.over
	_mx.unlock()
	return over

## Wynik pracy z `run`: niezaczętą robi tutaj, na trwającą czeka.
static func finish(job: Job) -> Variant:
	if _leave_line(job):
		_store(job, job.work.call())
	stop(job)
	return job.out

## Praca niepotrzebna: niezaczętej nikt już nie zrobi, na trwającą czeka, bo czyta dane wołającego.
static func stop(job: Job) -> void:
	if _leave_line(job):
		_store(job, null)
	while not done(job):
		OS.delay_usec(200)

# ---------------------------------------------------------------- wątki

static func _queue(job: Job) -> void:
	_mx.lock()
	_line.append(job)
	var more := _busy < crew_max()
	_busy += int(more)
	_mx.unlock()
	if not more:
		return
	for t: Thread in _crew.filter(func(t: Thread) -> bool: return not t.is_alive()):
		t.wait_to_finish()
		_crew.erase(t)
	var root := (Engine.get_main_loop() as SceneTree).root
	if not root.tree_exiting.is_connected(close):
		root.tree_exiting.connect(close)
	_crew.append(Thread.new())
	_crew.back().start(_work)

## Prawda: praca jeszcze czekała i nikt jej już nie weźmie.
static func _leave_line(job: Job) -> bool:
	_mx.lock()
	var i := _line.find(job)
	if i >= 0:
		_line.remove_at(i)
	_mx.unlock()
	return i >= 0

## Wynik zapisuje się raz: gdy główny wątek odbierze plik w trakcie czytania (`take`), ten, który go czyta, kończy po nim.
static func _store(job: Job, out: Variant) -> void:
	_mx.lock()
	if not job.over:
		job.out = out
		job.over = true
	_mx.unlock()

## Wątek bierze prace po kolei i znika, gdy nie ma następnej.
static func _work() -> void:
	OS.set_thread_name("praca w tle")
	while true:
		_mx.lock()
		var job: Job = _line.pop_front()
		_busy -= int(job == null)
		_mx.unlock()
		if job == null:
			return
		_store(job, job.work.call())

## Koniec gry: porzuca, czego nikt nie zaczął, i czeka na wątki, żeby silnik nie zamykał się pod nimi.
static func close() -> void:
	_mx.lock()
	_line.clear()
	_mx.unlock()
	_files.clear()
	for t in _crew:
		while t.is_alive():
			ResourceLoader.load_threaded_request(PUMP, "", false, ResourceLoader.CACHE_MODE_IGNORE)
			ResourceLoader.load_threaded_get(PUMP)
		t.wait_to_finish()
	_crew.clear()
