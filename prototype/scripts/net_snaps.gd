extends RefCounted
## Bufor stanów obiektu, którego ruch liczy serwer (wróg, Stalker, Żyła, skrzynia), dla płynnego obrazu u klienta. Poprawka po
## przeglądzie animacji 2026-12-08 (P0 wygładził zdalnych graczy, ten bufor robi to samo dla obiektów serwera).
##
## Serwer wysyła stan co 0,05 s (Żyła co 0,1 s i przy zdarzeniach). Klient przyciągał obiekt do ostatniej paczki ułamkiem drogi na tik
## fizyki (0,25–0,4), więc obiekt szedł zrywami: szybko tuż po paczce, prawie stał przed następną. Teraz każdy stan niesie znacznik czasu
## serwera (`LagComp.snap_t()`), a obraz pokazuje drogę w chwili `LagComp.view_t()`. Ta chwila jest wspólna dla wszystkich obiektów
## i spóźniona o odstęp paczek i rozrzut łącza. Między stanami pozycja idzie liniowo, po ostatnim jest przewidywana najwyżej EXTRAP s.
##
## Ktoś ustawił `_remote_pos` wprost (restart, dom, stanowisko jedzącego, wyjście Stalkera z ciemności, test)? Wtedy ostatni stan
## w buforze nie zgadza się z nim: bufor zaczyna od nowa i obraz staje od razu w nowym miejscu.

const BUF := 12                        ## stanów w buforze (ok. 0,6 s przy 20 Hz)
const EXTRAP := 0.1                    ## s: najdłuższe przewidywanie ruchu, gdy paczka się spóźnia (dalej obiekt czeka)
const SNAP_PX := 64.0                  ## px: większy skok między stanami to przeniesienie, bez przeciągania przez mapę
const PAUSE := 0.2                     ## s: dłuższa przerwa między stanami (wróg śpi daleko, skrzynia leży)
const PAUSE_LEAD := 0.05               ## s: po przerwie ruch zaczyna się tyle przed nowym stanem, a nie od chwili poprzedniego

var _buf: Array = []                   ## [[t serwera, pozycja, kąt], …]

## Nowy stan z serwera. `t` < 0: paczka bez znacznika (stan wstawiony lokalnie), bufor go pomija.
func push(t: float, pos: Vector2, rot := 0.0) -> void:
	if t < 0.0:
		return
	LagComp.note_snap(t)
	if not _buf.is_empty():
		var last: Array = _buf[_buf.size() - 1]
		var dt := t - float(last[0])
		if dt <= 0.0:
			last[1] = pos                                  # kilka paczek z tej samej chwili (Żyła: zdarzenia): liczy się ostatnia
			last[2] = rot
			return
		if (last[1] as Vector2).distance_to(pos) > SNAP_PX:
			_buf.clear()
		elif dt > PAUSE:
			_buf.append([t - PAUSE_LEAD, last[1], last[2]])
	_buf.append([t, pos, rot])
	while _buf.size() > BUF:
		_buf.pop_front()

## Pozycja do pokazania teraz. `fallback`: ostatnia pozycja z sieci albo ustawiona wprost (`_remote_pos`); `fallback_rot` tak samo
## dla kąta (skrzynia, beczka), NAN — obiekt bez obrotu. `extrap` false: stanów już nie będzie (wróg zginął), obraz staje na ostatnim
## zamiast przewidywać ruch — zwłoki leżałyby do 0,1 s drogi za miejscem śmierci.
func pos(fallback: Vector2, fallback_rot := NAN, extrap := true) -> Vector2:
	if not _valid(fallback, fallback_rot):
		return fallback
	var t := LagComp.view_t()
	return _at(t if extrap else minf(t, float(_buf[_buf.size() - 1][0])), 1) as Vector2

## Kąt do pokazania teraz; te same `fallback` co w `pos`.
func rot(fallback: Vector2, fallback_rot: float) -> float:
	if not _valid(fallback, fallback_rot):
		return fallback_rot
	return float(_at(LagComp.view_t(), 2))

func clear() -> void:
	_buf.clear()

func _valid(fallback: Vector2, fallback_rot: float) -> bool:
	if _buf.is_empty():
		return false
	var last: Array = _buf[_buf.size() - 1]
	if not (last[1] as Vector2).is_equal_approx(fallback) or not (is_nan(fallback_rot) or is_equal_approx(float(last[2]), fallback_rot)):
		_buf.clear()                                       # `_remote_pos` ustawiony wprost: przeniesienie
		return false
	return _buf.size() >= 2 and not is_nan(LagComp.view_t())

## Wartość pola `k` (1 pozycja, 2 kąt) w chwili `t` zegara serwera.
func _at(t: float, k: int) -> Variant:
	var n := _buf.size()
	var last: Array = _buf[n - 1]
	if t >= float(last[0]):
		var prev: Array = _buf[n - 2]
		var u := 1.0 + minf(t - float(last[0]), EXTRAP) / maxf(float(last[0]) - float(prev[0]), 0.001)
		return _mix(prev[k], last[k], u)
	for i in range(n - 1, 0, -1):                          # od końca: zwykle t leży między dwoma ostatnimi stanami
		var a: Array = _buf[i - 1]
		if t >= float(a[0]):
			var b: Array = _buf[i]
			return _mix(a[k], b[k], (t - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001))
	return _buf[0][k]

static func _mix(a: Variant, b: Variant, u: float) -> Variant:
	if a is Vector2:
		return (a as Vector2).lerp(b as Vector2, u)
	return float(a) + angle_difference(float(a), float(b)) * u
