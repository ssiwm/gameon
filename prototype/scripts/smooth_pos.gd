extends RefCounted
## Płynny obraz rzeczy, które rusza krok fizyki (tylko widok).
##
## Symulacja idzie 60 razy na sekundę, a ekran odświeża się 50–240 razy. Widok czytał surowe `global_position`, więc przy 144 kl./s 58% klatek
## stało w miejscu, a reszta skakała o cały krok — razem z całym kadrem, bo kamera jest dzieckiem gracza. Tu położenie i kąt liczą się między
## dwoma ostatnimi krokami fizyki (`Engine.get_physics_interpolation_fraction()`), jak od dawna w pociskach (projectile.gd `vis_pos`) i granatach.
## Cena: obraz jest spóźniony o najwyżej jeden krok (1/60 s).
##
## Czego pilnować:
## - Rozgrywka nie może dostać wygładzonej pozycji: w kroku fizyki każda funkcja oddaje surową wartość i nie rusza zapisu drogi.
## - Rzeczy, które się dotykają (dłoń i skrzynia, pasażer i pokład, światło i jego lampa), muszą brać położenie z jednego źródła — obie stąd
##   albo obie surowe. Wygładzona i surowa obok siebie drgają o cały krok.
## - Stan z ostatniego kroku wyprzedza obraz: w kroku lądowania ciało już stoi na ziemi, a obraz jest jeszcze do 10 px nad nią. Dlatego animacja
##   pyta o ziemię `grounded`, a nie `is_on_floor()` (player.gd `_anim_grounded`, enemy.gd `view_info`).
## - Tylko węzły ruszane w kroku fizyki. Ruszany w `_process` (wabik Mimika, oczy w ciemności) jest już płynny, a tu by się spóźniał i drgał.
## - Pytać co klatkę: pierwsze pytanie i pytanie po przerwie dłuższej niż GAP kroków oddają surową pozycję.
##
## Zapis leży w metadanych węzła, więc znika razem z nim: nie ma pamięci po usuniętych ani stanu, który trzeba by zerować na końcu sesji.

const KEY := &"smooth_pos"
## px drogi na krok: dalej to przeniesienie (odrodzenie, zmiana mapy, wyjście ze ściany, tunel, nurkowanie), a nie ruch, i obraz od razu jest na
## miejscu. Nic w grze tak nie pędzi: spadający gracz i wrogowie 620 px/s = 10 px na krok, głaz i skrzynia do ok. 20, kwas pod koniec 3 s
## lotu 26, szarża Wołka i odrzut od wybuchu ok. 4, drezyna 2. Krótsze przeniesienia zgłasza `snap`.
const SNAP_PX := 32.0
const SNAP_RAD := 0.6              ## rad na krok: większy obrót to przestawienie (zwrot postaci, celowanie bota co 45°), nie obracanie się
const GAP := 8                     ## kroków bez pytania: dawniej zapamiętana pozycja nic już nie mówi o ruchu (rzecz była poza kadrem, pauza)

## Dwa ostatnie kroki jednego węzła: pozycja, kąt i inne liczby, każde ze swoim numerem kroku (o kąt pyta się rzadziej).
class Track:
	var prev := Vector2.ZERO
	var cur := Vector2.ZERO
	var step := -1000
	var from := -1000                  ## krok, w którym zaczyna się pokazywana droga: przy obrazie wolniejszym niż 60 kl./s to kilka kroków wstecz
	var air := -1000                   ## ostatni krok, który zastał ciało w powietrzu (`mark_ground`)
	var ground := -1000                ## ostatni krok, który zastał je na ziemi …
	var touch := -1000                 ## … i pierwszy z tego stania
	var turn_prev := 0.0
	var turn_cur := 0.0
	var turn_step := -1000
	var nums := {}                     ## nazwa → [poprzednia, bieżąca, krok] (`value`)

static func _track(n: Node) -> Track:
	if n.has_meta(KEY):
		return n.get_meta(KEY)
	var t := Track.new()
	n.set_meta(KEY, t)
	return t

## Widoczna pozycja węzła (px świata) w tej klatce obrazu.
static func of(n: Node2D) -> Vector2:
	var pos := n.global_position
	if Engine.is_in_physics_frame():
		return pos
	var t := _track(n)
	var step := Engine.get_physics_frames()
	var k := step - t.step
	if k > 0:
		# k = 1 (obraz szybszy niż 60 Hz): dokładnie poprzednia pozycja; kilka kroków w jednej klatce: ostatni z nich, licząc drogę po równo
		var d := (pos - t.cur) / float(k)
		var moved := k > GAP or d.length_squared() > SNAP_PX * SNAP_PX
		t.prev = pos if moved else pos - d
		t.from = step if moved else t.step
		t.cur = pos
		t.step = step
	elif pos != t.cur:
		# ktoś przestawił węzeł między krokami (paczka z sieci, odrodzenie, test)
		if pos.distance_squared_to(t.cur) > SNAP_PX * SNAP_PX:
			t.prev = pos
			t.from = step
		t.cur = pos
	return t.prev.lerp(t.cur, Engine.get_physics_interpolation_fraction())

## Początek kroku fizyki ciała, zanim się ruszy: czy stoi na ziemi. Zapis dla `grounded`.
static func mark_ground(b: CharacterBody2D) -> void:
	var t := _track(b)
	var step := Engine.get_physics_frames()
	if not b.is_on_floor():
		t.air = step
		return
	if t.ground <= t.air:
		t.touch = step
	t.ground = step

## Czy ciało stoi na ziemi w obrazie.
static func grounded(b: CharacterBody2D) -> bool:
	var stands := b.is_on_floor()
	if Engine.is_in_physics_frame():
		return stands
	var t := _track(b)
	var step := Engine.get_physics_frames()
	if stands and t.air < step - GAP:
		return true                        # stoi od dawna, jak prawie każdy wróg: pokazywana droga sięga najwyżej GAP kroków wstecz
	if t.step != step:
		of(b)                              # początek pokazywanej drogi (`from`) po nowym kroku
	if stands:
		return t.air <= t.from             # ląduje razem z obrazem, czyli dopiero gdy stało przez całą pokazywaną drogę
	# Oderwało się dopiero w tej drodze. Zejście z krawędzi widać o krok później, a skok od razu — chyba że tej ziemi nie było jeszcze widać, bo ciało
	# stało na niej jeden krok (schodki w biegu, skok wciśnięty przed lądowaniem): bez niej lot liczyłby się dalej, bez ugięcia kolan i nowego odbicia.
	return t.ground > t.from and (b.velocity.y >= 0.0 or t.touch > t.from)

## Widoczny kąt węzła (rad, `global_rotation`): skrzynia, beczka, łuska, flara w locie, koła i dźwignia drezyny.
static func angle(n: Node2D) -> float:
	return turn(n, n.global_rotation)

## Kąt `now`, który krok fizyki trzyma poza węzłem (celowanie gracza), wygładzony tak samo i zapisany przy węźle `n`.
static func turn(n: Node, now: float) -> float:
	if Engine.is_in_physics_frame():
		return now
	var t := _track(n)
	var step := Engine.get_physics_frames()
	var k := step - t.turn_step
	if k > 0 or now != t.turn_cur:
		var d := angle_difference(t.turn_cur, now) / float(maxi(k, 1))
		if k > GAP or absf(d) > SNAP_RAD:
			t.turn_prev = now
		elif k > 0:
			t.turn_prev = now - d
		t.turn_cur = now
		t.turn_step = step
	return now if t.turn_prev == now else lerp_angle(t.turn_prev, now, Engine.get_physics_interpolation_fraction())

## Liczba `now`, którą krok fizyki trzyma w zmiennej, a obraz zamienia na drogę w świecie (postęp krawędzi Stalkera, zanurzenie Żyły, czoło jej fali),
## wygładzona tak samo i zapisana przy węźle `n` pod nazwą `key`. Zmiana na krok mniejsza niż `lo` albo większa niż `hi` to nowy początek, a nie ruch.
## Zegarom póz (zapowiedź ciosu, przeładowanie) dolicza się `ahead`, bo spóźnione rozminęłyby się z ciosem.
static func value(n: Node, key: StringName, now: float, lo: float, hi: float) -> float:
	if Engine.is_in_physics_frame():
		return now
	var t := _track(n)
	var step := Engine.get_physics_frames()
	var v: Array = t.nums.get(key, [])
	if v.is_empty():
		t.nums[key] = [now, now, step]
		return now
	var k := step - int(v[2])
	if k > 0 or now != float(v[1]):
		var d := (now - float(v[1])) / float(maxi(k, 1))
		if k > GAP or d < lo or d > hi:
			v[0] = now
		elif k > 0:
			v[0] = now - d
		v[1] = now
		v[2] = step
	return lerpf(float(v[0]), now, Engine.get_physics_interpolation_fraction())

## Ile sekund symulacji minęło od ostatniego kroku fizyki do tej klatki. O tyle obraz posuwa zegar pozy, który odlicza krok fizyki (zamach, przeładowanie,
## zapowiedź ciosu wroga): bez tego ciało płynie, a ręce stoją między krokami. Naprzód, a nie z krokiem opóźnienia jak pozycja: cios przychodzi w swoim
## kroku, więc spóźniony zamach nadrabiałby go w tej klatce skokiem. Skala czasu jest bieżąca, taka jak w następnym kroku, więc stop-klatka nie cofa zamachu.
static func ahead() -> float:
	return 0.0 if Engine.is_in_physics_frame() else Engine.get_physics_interpolation_fraction() * Engine.time_scale / Engine.physics_ticks_per_second

## Węzeł właśnie przeniesiono, a nie przesunięto: obraz ma od razu stać na nowym miejscu. Potrzebne tylko tam, gdzie przeniesienie bywa krótsze niż
## SNAP_PX (odrodzenie obok ciała) — dłuższe poznaje `of`.
static func snap(n: Node) -> void:
	if n.has_meta(KEY):
		(n.get_meta(KEY) as Track).step = -1000
		(n.get_meta(KEY) as Track).nums.clear()
		snap_turn(n)

## Tylko kąt: strzał dociąga broń w obrazie na linię, po której leci kula (player.gd `snap_aim`).
static func snap_turn(n: Node) -> void:
	if n.has_meta(KEY):
		(n.get_meta(KEY) as Track).turn_step = -1000
