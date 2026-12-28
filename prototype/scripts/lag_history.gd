extends RefCounted
## Ostatnie KEEP s ruchu jednego celu na serwerze, do kompensacji opóźnienia (lag_comp.gd): gdzie stał, jaką miał strefę trafień i w jakim był
## stanie. Wspólna dla wrogów (enemy.gd), Stalkera i bossów; cel dokłada tylko `lag_rect`, które mówi, co z tego znaczy „da się go trafić”.
##
## Bufor kołowy: tablice powstają przy pierwszym zapisie i już nie rosną. Cel zapisuje tylko wtedy, gdy ma kto pytać (`LagComp.recording`) —
## gra solo i sam host nic za to nie płacą. Bez zapisów każde pytanie dostaje stan bieżący.

const NetSnaps := preload("res://scripts/net_snaps.gd")

const KEEP := 0.5                      ## s historii: z zapasem ponad LagComp.MAX_REWIND
const SLOTS := 36                      ## zapisów: KEEP przy 60 tikach na sekundę i kilka tików nadrabianych w jednej klatce

var _t := PackedFloat64Array()         ## s zegara `LagComp.now()`
var _pos := PackedVector2Array()       ## stopy celu
var _zone: Array[Rect2] = []           ## strefa trafień względem stóp
var _mark := PackedInt32Array()        ## stan celu: 0 — nie do trafienia, inne liczby znaczą to, co ustali cel
var _next := 0                         ## miejsce następnego zapisu
var _n := 0
var _q_at := -1.0                      ## ostatnie pytanie `_find` i odpowiedź: miejsce i strefa pytają o tę samą chwilę
var _q := -1

## Serwer, raz na tik fizyki, gdy cel stoi już tam, gdzie pokaże go paczka z tego tiku.
func note(pos: Vector2, zone: Rect2, mark := 1) -> void:
	add(LagComp.now(), pos, zone, mark)

func add(t: float, pos: Vector2, zone: Rect2, mark := 1) -> void:
	if _t.is_empty():
		_t.resize(SLOTS)
		_pos.resize(SLOTS)
		_zone.resize(SLOTS)
		_mark.resize(SLOTS)
	if _n > 0 and t - _t[_next - 1] > KEEP:                # indeks −1 to ostatnie miejsce bufora
		_n = 0                                             # przerwa w zapisach (bez klientów, uśpiony cel): stare miejsca nie łączą się z nowym
	_t[_next] = t
	_pos[_next] = pos
	_zone[_next] = zone
	_mark[_next] = mark
	_next = (_next + 1) % SLOTS
	_n = mini(_n + 1, SLOTS)
	_q_at = -1.0

## Restart misji: strzał sprzed niego nie trafia w poprzednie miejsce.
func clear() -> void:
	_n = 0
	_q_at = -1.0

func size() -> int:
	return _n

## Gdzie stał w chwili `at`; `now` — gdzie stoi teraz (po ostatnim zapisie). Między zapisami liniowo, a przeniesienie przez mapę jest skokiem,
## jak w obrazie u klienta (net_snaps.gd).
func place(at: float, now: Vector2) -> Vector2:
	var a := _find(at)
	if a < 0:
		return now
	var b := (a + 1) % SLOTS
	if at <= _t[a] or _pos[a].distance_squared_to(_pos[b]) > NetSnaps.SNAP_PX * NetSnaps.SNAP_PX:
		return _pos[a]
	return _pos[a].lerp(_pos[b], (at - _t[a]) / (_t[b] - _t[a]))

## Strefa trafień w chwili `at`; `now` — bieżąca. Zmienia się skokiem: zanurzona i wynurzona to dwa kształty, a nie coś pośrodku.
func zone(at: float, now: Rect2) -> Rect2:
	var i := _find(at)
	return now if i < 0 else _zone[i]

## Stan w chwili `at`; `now` — bieżący.
func mark(at: float, now: int) -> int:
	var i := _find(at)
	return now if i < 0 else _mark[i]

## Czy strzelec widział cel tam, gdzie ten stał w chwili `at`; `now` — czy widać go teraz (1 / 0). Musi go pokazywać i stan z ekranu
## (`LagComp.state_t`), i chwila, z której pochodzi miejsce: pobudka Stalkera i chwyt Łupacza spod ziemi przenoszą cel razem z odsłonięciem, a tam,
## gdzie był schowany, nikt go nie widział.
func shown(at: float, now := 1) -> bool:
	return mark(LagComp.state_t(at), now) != 0 and mark(at, now) != 0

## Punkt trafienia przeniesiony na ciało tam, gdzie cel stoi teraz (`now`): rana wypada w miejscu, w które trafił strzelec.
func on_body(info: Dictionary, now: Vector2) -> Vector2:
	var p: Vector2 = info.get("pos", now)
	return p + now - place(float(info["seen"]), now) if info.has("seen") else p

## Miejsce w buforze zapisu obowiązującego w chwili `at` (dla chwili sprzed historii — najstarszego), −1 — chwila po ostatnim zapisie.
func _find(at: float) -> int:
	if at == _q_at:
		return _q
	_q_at = at
	_q = -1
	if _n == 0 or at >= _t[_next - 1]:
		return _q
	_q = _next - 1
	for i in _n - 1:                                       # od końca: strzał cofa się o kilka zapisów
		_q -= 1
		if at >= _t[_q]:
			break
	_q = posmod(_q, SLOTS)
	return _q
