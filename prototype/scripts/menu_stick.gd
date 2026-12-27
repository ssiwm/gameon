extends RefCounted
## Lewy drążek pada jako kierunki menu: z wychylenia robi pojedyncze kroki, jak D-pad, a przytrzymany powtarza je. Sam licznik — odczyt
## osi, wybór panelu i zdarzenia są w `input_setup.gd`, więc test podaje wychylenia bez pada.
##
## Krok pada przy ON, następny kierunek dopiero po spadku tej osi poniżej OFF: drżący drążek i przejście po skosie nie dają drugiego kroku.

const ON := 0.55                     ## wychylenie dające krok (oś z większym wychyleniem wygrywa)
const OFF := 0.35                    ## poniżej kierunek jest puszczony
const FIRST_S := 0.4                 ## przytrzymanie do pierwszego powtórzenia
const NEXT_S := 0.12                 ## odstęp następnych

var _dir := Vector2i.ZERO            ## trzymany kierunek
var _t := 0.0                        ## s do powtórzenia
var _wait := false                   ## czeka na puszczenie drążka (panel otworzył się przy wychylonym)

## Wychylenie `v` po `delta` s (zegar rzeczywisty). Zwraca krok (jedna oś, ±1) albo Vector2i.ZERO. `repeats(kierunek)` mówi, czy panel
## powtarza przytrzymany kierunek — zakładki nie, żeby jedno przytrzymanie nie przeleciało przez wszystkie.
func step(v: Vector2, delta: float, repeats: Callable) -> Vector2i:
	if _wait:
		if v.length() >= OFF:
			return Vector2i.ZERO
		_wait = false
	if _dir != Vector2i.ZERO:
		if v.dot(Vector2(_dir)) >= OFF:
			_t -= delta
			if _t > 0.0 or not repeats.call(_dir):
				return Vector2i.ZERO
			_t = NEXT_S
			return _dir
		_dir = Vector2i.ZERO
	var across := absf(v.x) > absf(v.y)
	if (absf(v.x) if across else absf(v.y)) < ON:
		return Vector2i.ZERO
	_dir = Vector2i(int(signf(v.x)), 0) if across else Vector2i(0, int(signf(v.y)))
	_t = FIRST_S
	return _dir

## Następny krok dopiero po puszczeniu drążka: gracz wszedł do panelu, idąc.
func wait_release() -> void:
	_dir = Vector2i.ZERO
	_wait = true

## To samo, gdy to wychylenie dało już krok; drążek dopiero odchylany zostaje w grze.
func wait_if_stepping() -> void:
	if _dir != Vector2i.ZERO:
		wait_release()

func reset() -> void:
	_dir = Vector2i.ZERO
	_wait = false
