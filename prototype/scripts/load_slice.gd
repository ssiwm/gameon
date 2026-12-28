extends RefCounted
## Praca pod planszą wczytywania w porcjach. Długi krok budowy świata (pierwszy plan, skała, kafle mapy) oddaje klatkę po ok. 0,1 s pracy:
## plansza żyje, a Windows nie pokazuje „Nie odpowiada”. Budowniczy pyta między elementami:
##
##   await LoadSlice.breath()
##
## Poza budową pod planszą (testy, zrzuty, łatki w grze) porcje są wyłączone i funkcja kończy się w tej samej klatce, jak zwykła.

const WORK_MS := 100                             ## praca na klatkę: sama plansza kosztuje 10–25 ms, więc krótsze porcje wydłużałyby wczytywanie o jedną trzecią
static var work_ms := WORK_MS                    ## … a test, który patrzy na świat w połowie budowy, zmniejsza ją: na szybkim komputerze kryjówka stoi po jednej porcji

static var _frame := Signal()                    ## klatka obrazu (view3d.gd `_build_frame`): wznawia budowę
static var _budget := 0                          ## µs pracy na klatkę; 0 — porcje wyłączone
static var _from := 0                            ## µs: początek pracy w tej klatce
static var _mark := 0                            ## µs: początek pracy kroku w tej klatce
static var _done := 0                            ## µs: praca kroku w poprzednich klatkach

## Budowa rusza: `frame` przychodzi co klatkę. `stop` musi przyjść także po budowie przerwanej w połowie.
static func start(frame: Signal) -> void:
	_frame = frame
	_budget = work_ms * 1000
	wake()

static func stop() -> void:
	_frame = Signal()
	_budget = 0

## Nowa klatka: view3d.gd na początku `_process`.
static func wake() -> void:
	_from = Time.get_ticks_usec()
	_mark = _from

## Porcje włączone: świat powstaje pod planszą.
static func on() -> bool:
	return _budget > 0

## Praca na tę klatkę wyczerpana.
static func due() -> bool:
	return _budget > 0 and Time.get_ticks_usec() - _from > _budget

## Oddaje klatkę, gdy praca na nią jest wyczerpana.
static func breath() -> void:
	if not due():
		return
	await idle()

## Oddaje klatkę bez pytania o budżet: krok czeka na swój wątek (`Front3D._take`). Czekanie nie liczy się do czasu kroku.
static func idle() -> void:
	if _budget <= 0:
		return
	_done += Time.get_ticks_usec() - _mark
	await _frame

## Pomiar kroku: sama praca, bez klatek oddanych po drodze.
static func begin() -> void:
	_done = 0
	_mark = Time.get_ticks_usec()

static func spent_ms() -> float:
	return (_done + Time.get_ticks_usec() - _mark) / 1000.0
