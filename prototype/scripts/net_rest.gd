extends RefCounted
## Oszczędne wysyłanie stanu obiektu, którego ruch liczy serwer (wróg, Stalker, skrzynia, drezyna). Audyt 2026-12-25, punkt 2.
##
## Do 1.7.1106 każdy obiekt wysyłał swój stan kilkanaście–dwadzieścia razy na sekundę także wtedy, gdy nic się w nim nie zmieniało: na 1.2 śpiący
## wrogowie (jest ich tam ok. 90) i leżące skrzynie zajmowali ponad 3/4 pakietów hosta (pomiar: tools/net_traffic.sh). Teraz stan bez zmian idzie
## jeszcze REPEAT razy (paczki są zawodne, a ostatnia rozstrzyga, gdzie obiekt stanął), a potem coraz rzadziej: po ok. 1, 2 i dalej co 4 s.
## Zmiana wychodzi od razu, w zwykłym rytmie nadawcy. Dłuższą przerwę między stanami zna bufor obrazu (net_snaps.gd `PAUSE`).
##
## Odstęp w spoczynku jest losowy, żeby obiekty mapy nie nadawały wszystkie w jednej klatce: zegar obrazu klienta (lag_comp.gd `note_snap`)
## dostaje próbki równo przez cały czas. Kto wczytał mapę, na starcie misji albo w jej trakcie, nie czeka na swoją kolej: dostaje stan wszystkiego
## naraz, z potwierdzeniem odbioru (level.gd `send_rest_to`). Do 1.7.1111 każdy obiekt nadawał mu wtedy jedną zwykłą paczkę, a ENet tuż po
## wczytaniu mapy sam je odrzuca (ping skoczył, więc dławi zawodne pakiety): skrzynie i drezyna stały u dołączającego na starych miejscach do 4 s.

const REPEAT := 3                      ## tyle razy powtórzony stan po ostatniej zmianie
const REST := Vector2(1.0, 4.0)        ## s: pierwszy i najdłuższy odstęp paczek w spoczynku (podwaja się)
const SPREAD := 0.3                    ## odstęp bywa krótszy o tyle

var _hash := 0
var _same := -1                        ## ile razy z rzędu poszedł ten sam stan; −1 — jeszcze żaden
var _gap := REST.x
var _next := 0.0                       ## s czasu fizyki: kolejna paczka w spoczynku

## Czy wysłać stan teraz. `state` bez znacznika czasu (ten zmienia się zawsze); skrót zamiast porównania, bo NAN nie jest równy sobie.
func due(state: Array) -> bool:
	var h := state.hash()
	var now := Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)
	if _same < 0 or h != _hash:
		_hash = h
		_same = 0
		_gap = REST.x
	elif _same < REPEAT:
		_same += 1
	elif now < _next:
		return false
	else:
		_gap = minf(_gap * 2.0, REST.y)
	_next = now + _gap * randf_range(1.0 - SPREAD, 1.0)
	return true
