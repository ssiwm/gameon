extends RefCounted
## Ruchy Stalkera po krawędziach nawigacji (STALKER_PLAN.md ST2.5): stopień, podciągnięcie na krawędź, wyjście przez deski, krok nad
## dziurą, skok, zejście, zeskok i opuszczenie się przez deski. Wspólne dla serwera (tor ciała, stalker.gd), widoku (biodra, stopy
## i dłonie, enemy3d.gd `_climb_pose`) i testów — same dane i funkcje, bez węzłów.
##
## Do 1.7.898 ciało jechało po krawędzi stałą prędkością po łamanej (w górę, w bok, w dół) i szło w powietrzu. Czas krawędzi zostaje
## ten sam (`length` przy prędkości wspinaczki), zmienia się tylko tor i poza: przyczajenie, odbicie, spadanie z przyspieszeniem.
##
## Układ ruchu: początek w stopach na starcie, x w stronę celu, h w górę (px). Czas w tabelach to sekundy przy SPEED. Krawędź składa się
## z dojścia i odejścia marszem po płaskim oraz z właściwego ruchu między `t0` i `t1` — tylko on ma własną pozę.
##
## Wszystkie pozycje w tabelach są bezwzględne (od miejsca startu), więc podpory stoją w świecie niezależnie od tego, jak gładko obraz
## odtwarza pozycję ciała (sieć, 144 kl./s).
##
## Tym samym modelem idą dwa ruchy przez litą ścianę (ST2.3–ST2.4, `through_wall`): wyjście z muru po pobudce i wejście w niego na sen.
## Nie są krawędziami grafu — zaczyna je stalker.gd, a miejsce wybiera stalker_lair.gd. Ciało widać tylko po stronie powietrza
## (enemy3d.gd `_phase_update`, rdzeń przed licem muru `Plan.face_x`).

const Nav := preload("res://scripts/nav.gd")
const TILE := 16.0
const SPEED := 60.0                    ## px/s: prędkość, przy której płynie czas tabel (stalker.gd CLIMB_SPEED)
const HIP := 29.3                      ## px: biodra nad stopami w marszu (stojąc prosto 32)
const GRIP := 4.5                      ## px: nadgarstek nad powierzchnią, którą trzymają palce

enum Move { STEP, MANTLE, THROUGH, STRIDE, LEAP, DOWN, LOWER, SINK, CATCH, OUT, IN }
const MOVE_NAMES: PackedStringArray = ["step", "mantle", "through", "stride", "leap", "down", "lower", "sink", "catch", "out", "in"]
const EDGE_MOVES := 9                  ## tyle pierwszych ruchów to krawędzie grafu, dalej są ruchy przez ścianę

const WALL_OUT := 4                    ## `Plan.kind` ruchów przez ścianę: za ostatnim Nav.Edge
const WALL_IN := 5
const WALL_FACE := 8.0                 ## px od środka kafla przed murem (tu staje po wyjściu) do jego lica
const WALL_SUNK := 18.0                ## px za licem: tu mieści się całe ciało z rękami
const WALL_STAND := 18.0               ## px przed licem: stąd wchodzi — bliżej pochylona głowa byłaby w murze, zanim położy na nim dłonie
const OUT_T := 2.45                    ## s wyjścia: zapowiedź, pazury przez mur, głowa i barki, krok na podłogę
const OUT_WARN := 1.0                  ## s zapowiedzi: do tej chwili z muru nic nie wystaje, słychać pękanie i sypie się pył
const OUT_HEAD := 1.35                 ## s: głowa przeszła przez lico — oczy, krzyk
const IN_T := 1.30                     ## s wejścia: dłonie na murze, ciało w mur, na końcu wsuwają się pazury
const IN_COMMIT := 0.25                ## s: do tej chwili hałas jeszcze go zawróci

## Opis krawędzi (`scan`), liczony raz na serwerze i wysyłany klientom: bity 0–1 — kolumna krawędzi półki licząc od startu (0: półka
## nad głową), B_FACE — pod krawędzią jest lita ściana, B_OVER — po drodze stoi przeszkoda na wysokość kafla, B_DECK — skok w dół przez
## własny pomost: deski startu biegną aż nad cel, B_GAP — przed półką brakuje kafla podłogi.
const B_FACE := 4
const B_OVER := 8
const B_DECK := 16
const B_GAP := 32

## Długość krawędzi w px: dawna łamana toru, więc przy tej samej prędkości krawędź trwa tyle samo co przedtem.
static func length(kind: int, from: Vector2, to: Vector2) -> float:
	if kind >= WALL_OUT:
		return (OUT_T if kind == WALL_OUT else IN_T) * SPEED
	if kind == Nav.Edge.JUMP:
		var top := minf(from.y, to.y) - TILE
		return from.y - top + absf(to.x - from.x) + to.y - top
	return absf(to.x - from.x) + absf(to.y - from.y)

## Opis krawędzi z kafli mapy. `cell` (c, r) → zajęta część kafla (level.gd `cell_shape`: 1 — bryła, ułamek — pomost, 0 — pusto).
static func scan(kind: int, from: Vector2, to: Vector2, cell: Callable) -> int:
	var c0 := floori(from.x / TILE)
	var n := absi(floori(to.x / TILE) - c0)
	var dir := 1 if to.x >= from.x else -1
	var r := roundi(to.y / TILE)                       # wiersz, którego wierzch jest podłogą celu
	var bits := 0
	if kind == Nav.Edge.JUMP:
		if to.y < from.y:
			var rim := 0
			while rim < n and float(cell.call(c0 + dir * rim, r)) <= 0.0:
				rim += 1
			bits = mini(rim, 3)
			if float(cell.call(c0 + dir * rim, r)) >= 1.0:
				bits |= B_FACE
			if rim == 2 and float(cell.call(c0 + dir, roundi(from.y / TILE))) <= 0.0:
				bits |= B_GAP
		elif to.y - from.y > 24.0:
			var floor_r := roundi(from.y / TILE)
			var deck := 0
			while deck < n and float(cell.call(c0 + dir * (deck + 1), floor_r)) > 0.0:
				deck += 1
			if deck == n:
				bits |= B_DECK
		var stand := mini(r, roundi(from.y / TILE)) - 1
		for i in range(1, n):
			if float(cell.call(c0 + dir * i, stand)) >= 1.0:
				bits |= B_OVER
	elif kind == Nav.Edge.FALL and float(cell.call(c0, roundi(from.y / TILE))) >= 1.0:
		bits |= B_FACE
	return bits

static func bits_over(bits: int) -> bool:
	return bits & B_OVER != 0

static func move_of(kind: int, from: Vector2, to: Vector2, bits: int) -> int:
	if kind >= WALL_OUT:
		return Move.OUT if kind == WALL_OUT else Move.IN
	var up := from.y - to.y
	var dx := absf(to.x - from.x)
	if kind == Nav.Edge.DROP or bits & B_DECK != 0:
		return Move.SINK
	if kind == Nav.Edge.JUMP:
		if up > 24.0:
			return Move.THROUGH if bits & 3 == 0 else (Move.MANTLE if bits & B_GAP == 0 else Move.CATCH)
		if up > 4.0:
			return Move.STEP
		if up > -4.0:
			return Move.STRIDE if dx < 40.0 else Move.LEAP
		if dx > 24.0:
			return Move.LEAP
	return Move.DOWN if up > -24.0 else Move.LOWER

## Wartość kolumny `col` w chwili `t` z kluczy [t, a, b, …] (rosnących w czasie): krzywa sześcienna bez przestrzeleń (PCHIP), więc między
## dwoma równymi kluczami wartość stoi, a zmiana zwrotu ma prędkość zero. `ends` — krzywa wchodzi i wychodzi z rozpędem (tor ciała).
class Keys:
	static func curve(keys: Array, col: int, t: float, ends := false) -> float:
		var n := keys.size()
		if t <= float(keys[0][0]):
			return float(keys[0][col])
		if t >= float(keys[n - 1][0]):
			return float(keys[n - 1][col])
		var i := 0
		while t >= float(keys[i + 1][0]):
			i += 1
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		var dt := float(b[0]) - float(a[0])
		var d := (float(b[col]) - float(a[col])) / dt
		var m0 := d if ends else 0.0
		var m1 := m0
		if i > 0:
			var p: Array = keys[i - 1]
			var hp := float(a[0]) - float(p[0])
			m0 = _harmonic((float(a[col]) - float(p[col])) / hp, d, hp, dt)
		if i + 2 < n:
			var q: Array = keys[i + 2]
			var hq := float(q[0]) - float(b[0])
			m1 = _harmonic(d, (float(q[col]) - float(b[col])) / hq, dt, hq)
		var s := (t - float(a[0])) / dt
		var s2 := s * s
		var s3 := s2 * s
		return (2.0 * s3 - 3.0 * s2 + 1.0) * float(a[col]) + (s3 - 2.0 * s2 + s) * dt * m0 \
			+ (3.0 * s2 - 2.0 * s3) * float(b[col]) + (s3 - s2) * dt * m1

	static func _harmonic(d0: float, d1: float, h0: float, h1: float) -> float:
		if d0 * d1 <= 0.0:
			return 0.0
		var w0 := 2.0 * h1 + h0
		var w1 := h1 + 2.0 * h0
		return (w0 + w1) / (w0 / d0 + w1 / d1)

static func curve(keys: Array, col: int, t: float, ends := false) -> float:
	return Keys.curve(keys, col, t, ends)

## Krawędź w toku: skąd, dokąd, jaki ruch i tor ciała. Serwer tworzy ją w chwili wejścia, klient z paczki `_sync`.
class Plan extends Keys:
	var id := 0                        ## klient: nagłówek paczki — po nim poznaje tę samą krawędź w kolejnych
	var kind := 0
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var bits := 0
	var move := 0
	var dir := 1.0                     ## strona świata, w którą jest zwrócony ruch
	var px := 1.0                      ## `length`
	var sec := 1.0                     ## czas całej krawędzi przy SPEED
	var t0 := 0.0                      ## początek i koniec właściwego ruchu (przed i po nim: marsz po płaskim)
	var t1 := 1.0
	var x0 := 0.0                      ## px dojścia marszem przed ruchem
	var x := 0.0                       ## px w poziomie we właściwym ruchu
	var h := 0.0                       ## px w pionie (w górę dodatnio)
	var root: Array = []               ## klucze [t od t0, x od x0, h]: tor stóp ciała (pozycja serwera)
	var commit := 0.0                  ## s od t0: do tej chwili stoi na podłożu startu i może jeszcze zawrócić
	var fly := Vector2(INF, INF)       ## s od t0: początek i koniec lotu bez żadnej podpory
	var face := NAN                    ## px od startu do lica muru, przez który przechodzi (OUT, IN); NAN — nie przechodzi przez ścianę

	func walled() -> bool:
		return not is_nan(face)

	## x lica muru w świecie (px) i strona świata, po której jest przed nim powietrze.
	func face_x() -> float:
		return from.x + dir * face

	func air() -> float:
		return dir if move == Move.OUT else -dir

	## Pozycja ciała (px świata) przy postępie `u` 0…1.
	func at(u: float) -> Vector2:
		var t := u * sec
		if t < t0:
			return from + Vector2(dir * minf(t * SPEED, x0), 0.0)
		if t >= t1:
			return to - Vector2(dir * maxf((sec - t) * SPEED, 0.0), 0.0)
		var r := rel(t - t0)
		return from + Vector2(dir * (x0 + r.x), -r.y)

	## Tor ciała we właściwym ruchu: (x od x0, h), `c` s od t0.
	func rel(c: float) -> Vector2:
		return Vector2(curve(root, 1, c, true), curve(root, 2, c, true))

	## Czas właściwego ruchu (s od t0); długość właściwego ruchu: `len()`.
	func time(u: float) -> float:
		return u * sec - t0

	func len() -> float:
		return t1 - t0

	## Właściwy ruch (własna poza widoku); poza nim idzie marszem po płaskim.
	func acting(u: float) -> bool:
		return u * sec >= t0 and u * sec < t1

	## W locie: bez oparcia, więc kula go nie zatrzyma ani nie spowolni.
	func flying(u: float) -> bool:
		var c := u * sec - t0
		return c >= fly.x and c < fly.y

	## Oderwał się od podłoża startu: krawędź musi dojść do końca.
	func committed(u: float) -> bool:
		return u * sec > t0 + commit

static func plan(kind: int, from: Vector2, to: Vector2, bits: int, facing := 1.0) -> Plan:
	var p := Plan.new()
	p.kind = kind
	p.from = from
	p.to = to
	p.bits = bits
	p.move = move_of(kind, from, to, bits)
	p.dir = signf(to.x - from.x) if absf(to.x - from.x) > 0.5 else (1.0 if facing >= 0.0 else -1.0)
	p.px = maxf(length(kind, from, to), 1.0)
	p.sec = p.px / SPEED
	p.x = absf(to.x - from.x)
	p.h = from.y - to.y
	p.t1 = p.sec
	match p.move:
		Move.STEP, Move.MANTLE when bits & B_GAP == 0:
			# dojście do kafla przed krawędzią; po wejściu ewentualnie kafel marszem
			p.x0 = maxf(float((bits & 3) - 1) * TILE, 0.0)
			p.t0 = p.x0 / SPEED
			p.t1 = p.sec - maxf(p.x - p.x0 - TILE, 0.0) / SPEED
			p.x = minf(p.x - p.x0, TILE)
		Move.THROUGH:
			p.t1 = p.sec - maxf(p.x - TILE, 0.0) / SPEED          # wychodzi nad miejscem startu, resztę przechodzi po deskach
			p.x = minf(p.x, TILE)
		Move.SINK:
			# nad cel dochodzi marszem po deskach, dopiero tam opuszcza się przez nie
			p.x0 = p.x
			p.t0 = p.x0 / SPEED
			p.x = 0.0
		Move.OUT:
			p.face = WALL_SUNK
		Move.IN:
			p.face = WALL_STAND
	_root(p)
	return p

## Ruch przez litą ścianę, która stoi po stronie `side` (−1 / +1) kafla ze środkiem w `foot` (tuż przed nią).
static func through_wall(kind: int, foot: Vector2, side: int) -> Plan:
	var deep := foot + Vector2(float(side) * (WALL_FACE + WALL_SUNK), 0.0)
	return plan(kind, deep, foot, 0) if kind == WALL_OUT else plan(kind, wall_stand(foot, side), deep, 0)

## Skąd wchodzi w tę ścianę.
static func wall_stand(foot: Vector2, side: int) -> Vector2:
	return foot + Vector2(float(side) * (WALL_FACE - WALL_STAND), 0.0)

## Opuszczanie po krawędzi przed zeskokiem i amortyzacja po nim (s), przyspieszenie w locie (px/s²; w tej skali ciążenie to 120).
const LOWER_T := 0.22
const PERCH_T := 0.30                  ## s przed zeskokiem: od tylu przykuca na rancie z dłonią na krawędzi
const ABSORB_T := 0.22
const FALL_G := 180.0
const FALL_V := 60.0
const LEAP_G := 200.0
const HANG := 46.0                     ## px: tak nisko pod deskami zwisa na rękach, zanim je puści
const HANG_V := 80.0

static func _fall_t(px: float, v0: float, g: float) -> float:
	return (sqrt(v0 * v0 + 2.0 * g * maxf(px, 0.0)) - v0) / g

static func _root(p: Plan) -> void:
	var T := p.len()
	match p.move:
		Move.STEP when p.bits & B_GAP != 0:
			# długi krok w górę nad kaflem bez podłogi
			p.root = [[0.0, 0.0, 0.0], [0.18, 2.5, 0.0], [0.36, 8.0, 0.0], [0.54, 14.5, 2.5], [0.72, 20.5, 9.0], [0.90, 25.5, 14.5], [1.04, 28.5, 16.0], [T, p.x, 16.0]]
			p.commit = 0.30
		Move.STEP:
			p.root = [[0.0, 0.0, 0.0], [0.20, 2.5, 0.0], [0.38, 5.0, 2.0], [0.52, 8.0, 7.5], [0.70, 12.0, 14.0], [0.86, 14.5, 16.0], [T, p.x, 16.0]]
			p.commit = 0.20
		Move.CATCH:
			# skok z krawędzi nad brakującym kaflem, chwyt za rant i podciągnięcie (od 0,57 s jak MANTLE, 16 px dalej)
			p.root = [[0.0, 0.0, 0.0], [0.14, 2.5, 0.0], [0.26, 6.5, 0.5], [0.36, 11.5, 4.5], [0.46, 15.5, 6.5], [0.58, 17.0, 6.0], [0.70, 18.2, 9.0], [0.80, 19.2, 13.5],
				[0.92, 20.8, 17.5], [1.10, 24.5, 23.0], [1.26, 28.0, 28.5], [1.40, 30.2, 32.0], [T, p.x, 32.0]]
			p.commit = 0.20
			p.fly = Vector2(0.28, 0.42)
		Move.MANTLE:
			p.root = [[0.0, 0.0, 0.0], [0.18, 0.5, 0.0], [0.32, 1.5, 2.0], [0.50, 3.0, 12.5], [0.62, 4.4, 17.0], [0.80, 8.0, 22.5], [0.97, 11.8, 28.5],
				[1.12, 14.0, 32.0], [T, p.x, 32.0]]
			p.commit = 0.18
		Move.THROUGH:
			var k := p.x / 16.0
			p.root = [[0.0, 0.0, 0.0], [0.26, 0.5 * k, 0.0], [0.36, 1.2 * k, 3.0], [0.50, 3.0 * k, 13.0], [0.66, 6.0 * k, 25.0], [0.80, 9.5 * k, 31.0],
				[0.92, 12.0 * k, 32.0], [T, p.x, 32.0]]
			p.commit = 0.20
		Move.STRIDE:
			if bits_over(p.bits):
				p.root = [[0.0, 0.0, 0.0], [0.16, 1.2, 0.0], [0.36, 7.0, 3.0], [0.55, 15.0, 12.0], [0.68, 20.0, 11.0], [0.83, 26.0, 1.0], [0.90, 28.5, 0.0], [T, p.x, 0.0]]
				p.commit = 0.20
			else:
				p.root = [[0.0, 0.0, 0.0], [0.20, 5.0, 0.0], [0.50, 15.0, 2.0], [0.80, 25.0, 0.0], [T, p.x, 0.0]]
				p.commit = 0.10
		Move.LEAP:
			# wybicie z krawędzi startu, lot po paraboli, lądowanie przed środkiem kafla celu
			var top := 11.0 if p.h > -4.0 else 6.0
			var v0 := sqrt(2.0 * LEAP_G * top)
			var tf := v0 / LEAP_G + sqrt(2.0 * (top - p.h) / LEAP_G)
			var tp := maxf(T - tf - ABSORB_T - 0.04, 0.2)
			p.commit = tp
			p.fly = Vector2(tp, tp + tf)
			p.root = [[0.0, 0.0, 0.0], [tp * 0.6, 4.0, 0.0], [tp, 6.0, 0.0]]
			for i in range(1, 7):
				var t := tf * float(i) / 6.0
				p.root.append([tp + t, 6.0 + (p.x - 10.0) * float(i) / 6.0, v0 * t - 0.5 * LEAP_G * t * t])
			p.root.append([T, p.x, p.h])
		Move.DOWN:
			# dłuższa krawędź (zejście liczone jak skok w dół): najpierw chwila nad stopniem
			var w := maxf(T - 0.62, 0.0)
			var k := minf(T, 0.62) / 0.533
			p.commit = w + 0.10 * k
			p.root = [[0.0, 0.0, 0.0], [w + 0.10 * k, 3.5, 0.0], [w + 0.25 * k, 9.0, -5.0], [w + 0.38 * k, 13.0, -13.0], [w + 0.46 * k, 15.0, -16.0],
				[T, p.x, -16.0]]
		Move.LOWER:
			var tf := _fall_t(-p.h - 9.0, FALL_V, FALL_G)
			var tp := maxf(T - LOWER_T - tf - ABSORB_T * 0.6, 0.14)
			p.commit = tp
			p.fly = Vector2(tp + LOWER_T, tp + LOWER_T + tf)
			p.root = [[0.0, 0.0, 0.0], [minf(tp * 0.8, 0.22), 5.0, 0.0], [tp, 6.0, 0.0], [tp + LOWER_T * 0.55, 9.5, -3.0], [tp + LOWER_T, 12.0, -9.0]]
			for i in range(1, 6):
				var t := tf * float(i) / 5.0
				p.root.append([tp + LOWER_T + t, 12.0 + (p.x - 12.0) * float(i) / 5.0, -9.0 - FALL_V * t - 0.5 * FALL_G * t * t])
			p.root.append([maxf(T, tp + LOWER_T + tf + 0.01), p.x, p.h])
		Move.SINK:
			var down := -p.h
			if down <= HANG + 4.0:
				# podłoga w zasięgu: opuszcza się do końca na rękach
				p.commit = 0.10
				p.root = [[0.0, 0.0, 0.0], [0.12, 0.0, 0.0], [T * 0.40, 0.0, -0.28 * down], [T * 0.66, 0.0, -0.72 * down], [T * 0.94, 0.0, -down], [T, 0.0, -down]]
				return
			var tf := _fall_t(down - HANG, HANG_V, FALL_G)
			var tr := maxf(T - tf - ABSORB_T, 0.56)                  # chwila puszczenia desek
			var lo := minf(tr, 0.62)
			p.commit = 0.12
			p.fly = Vector2(tr, tr + tf)
			p.root = [[0.0, 0.0, 0.0], [0.14, 0.0, 0.0], [0.27, 0.0, -11.0], [lo * 0.68, 0.0, -HANG + 14.0]]
			if tr > lo + 0.05:
				p.root.append([lo, 0.0, -HANG + 3.0])
			p.root.append([tr, 0.0, -HANG])
			for i in range(1, 5):
				var t := tf * float(i) / 4.0
				p.root.append([tr + t, 0.0, -HANG - HANG_V * t - 0.5 * FALL_G * t * t])
			p.root.append([maxf(T, tr + tf + 0.01), 0.0, -down])
		Move.OUT:
			# od pierwszej chwili jest w murze: nic go nie odwoła ani nie zatrzyma (`commit`, `fly`)
			p.commit = -1.0
			p.fly = Vector2(0.0, INF)
			p.root = [[0.0, 0.0, 0.0], [OUT_WARN, 0.0, 0.0], [1.42, 5.0, 0.0], [1.62, 9.5, 0.0], [1.86, 15.5, 0.0], [2.06, 19.6, 0.0], [2.28, 23.6, 0.0], [T, p.x, 0.0]]
		Move.IN:
			p.commit = IN_COMMIT
			p.fly = Vector2(IN_COMMIT, INF)
			p.root = [[0.0, 0.0, 0.0], [0.20, 3.0, 0.0], [0.44, 9.5, 0.0], [0.64, 17.0, 0.0], [0.86, 25.5, 0.0], [1.08, 32.5, 0.0], [T, p.x, 0.0]]

## Ruch kończyn i tułowia dla widoku. `hip`: [t, x, h, pochylenie °, głowa (hk), skręt barków °]; stopy [t, x, h, zgięcie palcami w dół °]
## (kostka jak w spoczynku, więc h to wysokość podeszwy); dłonie [t, w, x, h, rx, rh]: w = 1 — nadgarstek w punkcie świata (x, h),
## w = 0 — wolna ręka (rx, rh) px od barku. Pierwsza dłoń to ta po stronie nogi tylnej (na przemian, jak w marszu).
class Act:
	var hip: Array = []
	var foot: Array = [[], []]         ## noga prowadząca, noga tylna
	var hand: Array = [[], []]
	var hand_z := 10.0                 ## px w bok od osi ciała, gdy dłoń trzyma
	var gate := Vector2(0.0, INF)      ## s: kiedy ciało widać po obu stronach przekraczanej powierzchni (enemy3d.gd `phase_gate`)
	var gate_h := NAN                  ## h wierzchu tej powierzchni; NAN — krawędź jej nie przekracza
	var cues: Array = []               ## [t, nazwa, x, h, siła]: zdarzenia dźwięku i pyłu, rosnąco w czasie
	var end_crouch := false            ## kończy w przysiadzie pod deskami: wstaje wolniej
	var open := false                  ## dłonie niczego nie trzymają: pazury rozczapierzone (wyjście ze ściany)
	var palm: Array[Vector3] = [Vector3(1.0, -0.35, 0.0), Vector3(1.0, -0.35, 0.0)]      ## kierunek palców dłoni, która trzyma: x w stronę ruchu, y w górę

const FREE := Vector2(5.0, -13.0)      ## px od barku: wolna ręka, zwisa trochę przed ciałem

## Ręka, która od `t0` sięga, od `on` do `off` trzyma punkt (x, h), a do `t1` wraca do swobodnej pozycji. `free`: skąd sięga, `back`: dokąd
## puszcza (px od barku).
static func _grip(keys: Array, t0: float, on: float, off: float, t1: float, x: float, h: float, free := FREE, over := 5.0, back := FREE) -> void:
	if keys.is_empty() and t0 > 0.0:
		keys.append([0.0, 0.0, x, h + over, free.x, free.y])
	keys.append([t0, 0.0, x, h + over, free.x, free.y])
	keys.append([lerpf(t0, on, 0.65), 0.75, x, h + over * 0.8, free.x, free.y])
	keys.append([on, 1.0, x, h, free.x, free.y])
	keys.append([off, 1.0, x, h, back.x, back.y])
	keys.append([t1, 0.0, x, h + over * 0.6, back.x, back.y])

static func _loose(free := FREE) -> Array:
	return [[0.0, 0.0, 0.0, 0.0, free.x, free.y], [0.01, 0.0, 0.0, 0.0, free.x, free.y]]

## Start stopy: stoi tam, gdzie była; uniesiona w kroku dochodzi do ziemi.
static func _from(at: Vector2) -> Array:
	return [[0.0, at.x, maxf(at.y, 0.0), 0.0], [0.06, at.x, 0.0, 0.0]]

## Tabele ruchu dla widoku. `lead` i `trail`: stopy w chwili startu ruchu (x od stóp ciała, h nad podłożem; `choose_lead` wybiera nogę).
## Liczby wynikają z długości kości (staw biodrowy 2,9 px pod biodrami, noga 25,5 px, ręka 17 px do nadgarstka): stopa mija staw biodrowy
## co najmniej 8 px od niego, więc kolano nie składa się w tył, a podpora stoi w zasięgu nogi. Pilnuje tego `test_enemy_motion.gd`.
static func act(p: Plan, lead: Vector2, trail: Vector2) -> Act:
	var a := Act.new()
	var T := p.len()
	var face := p.bits & B_FACE != 0
	var over := p.bits & B_OVER != 0
	var L: Array = _from(lead)
	var S: Array = _from(trail)
	var R := 8.0                                                  # krawędź półki od stóp ciała w chwili startu ruchu
	match p.move:
		Move.STEP when p.bits & B_GAP != 0:
			a.gate_h = p.h
			a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [0.18, 3.0, 28.2, 25.0, 0.85, 0.0], [0.36, 9.0, 27.5, 31.0, 0.9, 0.0], [0.54, 15.5, 30.0, 34.0, 0.9, 0.0],
				[0.72, 21.5, 36.5, 31.0, 0.85, 0.0], [0.90, 26.5, 43.0, 24.0, 0.8, 0.0], [1.06, 29.5, 45.2, 19.0, 0.8, 0.0], [T, p.x, 16.0 + HIP, 17.0, 0.8, 0.0]]
			R = 24.0
			L = [[0.0, lead.x, lead.y, 0.0], [0.03, lead.x, lead.y, 4.0], [0.16, lerpf(lead.x, 6.0, 0.6), 7.0, 22.0], [0.30, 13.0, 15.0, 4.0], [0.42, R - 1.0, 21.0, -8.0],
				[0.50, R + 4.0, 19.0, -4.0], [0.57, R + 5.0, 16.0, 0.0], [T, R + 5.0, 16.0, 0.0]]
			S.append_array([[0.44, trail.x, 0.0, 0.0], [0.55, lerpf(trail.x, 9.0, 0.4), 3.5, 38.0], [0.70, 11.0, 11.5, 40.0], [0.84, 20.0, 19.5, 22.0], [0.96, 29.0, 20.5, 6.0],
				[1.08, R + 11.0, 16.0, 0.0], [T, R + 11.0, 16.0, 0.0]])
			a.hand = _swing(T)
			a.cues = [[0.57, "foot", R + 5.0, 16.0, 0.9], [1.08, "foot", R + 11.0, 16.0, 0.6]]
		Move.STEP:
			a.gate_h = p.h if p.bits & 3 else NAN
			a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [0.16, 0.8, 30.6, 22.0, 0.85, 0.0], [0.30, 2.6, 31.6, 28.0, 0.9, 0.0], [0.42, 5.5, 33.0, 32.0, 0.9, 0.0],
				[0.56, 9.0, 37.0, 31.0, 0.85, 0.0], [0.72, 12.2, 42.6, 26.0, 0.8, 0.0], [0.90, 14.8, 45.2, 20.0, 0.8, 0.0], [T, p.x, 16.0 + HIP, 17.0, 0.8, 0.0]]
			L = [[0.0, lead.x, lead.y, 0.0], [0.03, lead.x, lead.y, 4.0], [0.15, minf(lerpf(lead.x, 3.5, 0.7), 3.5), 8.5, 18.0], [0.26, R - 1.5, 18.2, -4.0],
				[0.33, R + 2.0, 19.0, -4.0], [0.40, R + 5.0, 16.0, 0.0], [T, R + 5.0, 16.0, 0.0]]
			S.append_array([[0.33, trail.x, 0.0, 0.0], [0.49, lerpf(trail.x, 3.0, 0.6), 8.0, 46.0], [0.64, 5.5, 19.5, 24.0], [0.78, 12.5, 20.5, 6.0], [0.92, 19.0, 16.0, 0.0],
				[T, 19.0, 16.0, 0.0]])
			a.hand = _swing(T)
			a.cues = [[0.40, "foot", R + 5.0, 16.0, 0.7], [0.92, "foot", 19.0, 16.0, 0.5]]
		Move.MANTLE:
			a.gate_h = p.h
			a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [0.16, 0.8, 27.0, 32.0, 1.0, 6.0], [0.30, 1.5, 30.0, 48.0, 1.0, 8.0], [0.49, 2.6, 42.8, 76.0, 0.95, 4.0],
				[0.61, 4.2, 47.4, 76.0, 0.9, 0.0], [0.80, 8.0, 53.0, 52.0, 0.85, -4.0], [0.97, 11.8, 58.2, 32.0, 0.8, -2.0], [1.12, 14.0, 61.0, 21.0, 0.8, 0.0],
				[T, p.x, 32.0 + HIP, 17.0, 0.8, 0.0]]
			L.append_array([[0.17, lead.x, 0.0, 0.0], [0.29, minf(lerpf(lead.x, 1.5, 0.7), 2.5), 8.5, 24.0], [0.42, 1.5, 20.0, 10.0], [0.53, 3.5, 30.5, -28.0],
				[0.59, 8.0, 33.4, -14.0], [0.65, R + 5.0, 32.0, 0.0], [T, R + 5.0, 32.0, 0.0]])
			if face:
				# tylna noga odpycha się od ściany pod krawędzią
				S.append_array([[0.22, trail.x, 0.0, 0.0], [0.35, lerpf(trail.x, 2.0, 0.7), 7.5, 20.0], [0.46, 4.0, 18.0, -60.0], [0.63, 4.0, 18.0, -60.0],
					[0.73, 4.5, 27.0, 12.0], [0.83, 7.5, 37.0, 24.0], [0.95, 13.0, 37.5, 8.0], [1.10, 19.0, 32.0, 0.0], [T, 19.0, 32.0, 0.0]])
			else:
				S.append_array([[0.24, trail.x, 0.0, 0.0], [0.45, -1.0, 11.5, 45.0], [0.62, 0.0, 21.0, 50.0], [0.76, 2.5, 31.0, 40.0], [0.85, 6.5, 37.5, 24.0],
					[0.96, 13.0, 37.5, 8.0], [1.10, 19.0, 32.0, 0.0], [T, 19.0, 32.0, 0.0]])
			_grip(a.hand[0], 0.02, 0.16, 0.50, 0.72, R + 6.0, 32.0 + GRIP)
			_grip(a.hand[1], 0.06, 0.22, 0.52, 0.76, R + 3.0, 32.0 + GRIP)
			a.cues = [[0.16, "claw", R + 6.0, 32.0, 1.0], [0.22, "claw", R + 3.0, 32.0, 0.8], [0.65, "foot", R + 5.0, 32.0, 0.8], [1.10, "foot", 19.0, 32.0, 0.6]]
			if face:
				a.cues.insert(2, [0.46, "scrape", R, 18.0, 0.8])
		Move.CATCH:
			R = 24.0
			a.gate_h = p.h
			a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [0.13, 2.5, 24.0, 38.0, 0.8, 0.0], [0.25, 8.0, 30.5, 40.0, 0.9, 0.0], [0.36, 13.0, 36.5, 44.0, 1.0, 4.0],
				[0.46, 16.0, 37.5, 50.0, 1.0, 6.0], [0.57, 17.2, 35.5, 56.0, 1.0, 8.0], [0.76, 18.6, 42.8, 76.0, 0.95, 4.0], [0.88, 20.2, 47.4, 76.0, 0.9, 0.0],
				[1.08, 24.2, 53.2, 52.0, 0.85, -4.0], [1.25, 27.9, 58.2, 32.0, 0.8, -2.0], [1.40, 30.2, 61.0, 21.0, 0.8, 0.0], [T, p.x, 32.0 + HIP, 17.0, 0.8, 0.0]]
			L.append_array([[0.08, lead.x, 0.5, 10.0], [0.20, lerpf(lead.x, 5.0, 0.75), 6.0, 28.0], [0.32, 12.0, 10.0, 4.0], [0.44, 17.5, 11.0, -10.0], [0.57, 18.0, 9.0, 18.0],
				[0.69, 17.5, 20.0, 10.0], [0.80, 19.5, 30.5, -28.0], [0.86, R, 33.4, -14.0], [0.92, R + 5.0, 32.0, 0.0], [T, R + 5.0, 32.0, 0.0]])
			S.append_array([[0.23, trail.x, 0.0, 0.0], [0.32, trail.x + 1.5, 2.5, 42.0], [0.42, 9.0, 8.0, 50.0]])
			if face:
				S.append_array([[0.54, 17.0, 10.0, -20.0], [0.64, 20.0, 15.0, -60.0], [0.90, 20.0, 18.0, -60.0], [1.00, 20.5, 27.0, 12.0], [1.10, 23.5, 37.0, 24.0],
					[1.22, 29.0, 37.5, 8.0], [1.37, R + 11.0, 32.0, 0.0], [T, R + 11.0, 32.0, 0.0]])
			else:
				S.append_array([[0.57, 14.0, 7.5, 45.0], [0.72, 15.0, 11.5, 45.0], [0.89, 16.0, 21.0, 50.0], [1.03, 18.5, 31.0, 40.0], [1.12, 22.5, 37.5, 24.0],
					[1.23, 29.0, 37.5, 8.0], [1.37, R + 11.0, 32.0, 0.0], [T, R + 11.0, 32.0, 0.0]])
			_grip(a.hand[0], 0.08, 0.42, 0.77, 0.99, R + 6.0, 32.0 + GRIP, Vector2(6.0, -7.0))
			_grip(a.hand[1], 0.12, 0.47, 0.79, 1.03, R + 3.0, 32.0 + GRIP, Vector2(6.0, -7.0))
			a.cues = [[0.26, "push", 5.0, 0.0, 0.7], [0.42, "claw", R + 6.0, 32.0, 1.0], [0.47, "claw", R + 3.0, 32.0, 0.8], [0.92, "foot", R + 5.0, 32.0, 0.8],
				[1.37, "foot", R + 11.0, 32.0, 0.6]]
			if face:
				a.cues.insert(3, [0.64, "scrape", R, 15.0, 0.8])
		Move.THROUGH:
			a.gate_h = p.h
			a.gate = Vector2(0.23, INF)
			var k := p.x / 16.0
			a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [0.19, -2.0, 12.0, 84.0, 0.9, 0.0], [0.26, -1.5, 12.5, 86.0, 1.0, 0.0], [0.36, 0.5 * k, 20.0, 76.0, 1.05, 4.0],
				[0.50, 2.5 * k, 37.0, 68.0, 1.0, 4.0], [0.66, 6.0 * k, 49.0, 52.0, 0.9, 0.0], [0.80, 9.5 * k, 55.5, 37.0, 0.85, 0.0], [0.95, 12.5 * k, 60.0, 23.0, 0.8, 0.0],
				[T, p.x, 32.0 + HIP, 17.0, 0.8, 0.0]]
			var lx := lerpf(6.0, 12.0, k)
			var sx := lerpf(-4.0, 19.0, k)
			var ts := lerpf(0.94, 1.14, k)
			L.append_array([[0.385, lead.x, 0.0, 0.0], [0.49, lerpf(lead.x, lx, 0.3), 13.0, 42.0], [0.60, lerpf(lead.x, lx, 0.7), 26.5, 26.0], [0.68, lx - 1.0, 34.0, 4.0],
				[0.75, lx, 32.0, 0.0], [T, lx, 32.0, 0.0]])
			S.append_array([[0.42, trail.x, 0.0, 0.0], [0.56, lerpf(trail.x, sx, 0.2), 14.0, 50.0], [ts - 0.20, lerpf(trail.x, sx, 0.5), 31.0, 34.0],
				[ts - 0.10, lerpf(trail.x, sx, 0.8), 37.0, 12.0], [ts, sx, 32.0, 0.0], [T, sx, 32.0, 0.0]])
			_grip(a.hand[0], 0.10, 0.31, 0.55, 0.76, 11.0, 32.0 + GRIP, Vector2(7.0, -5.0))
			_grip(a.hand[1], 0.14, 0.35, 0.57, 0.80, 8.0, 32.0 + GRIP, Vector2(7.0, -5.0))
			a.cues = [[0.31, "claw", 11.0, 32.0, 1.0], [0.35, "claw", 8.0, 32.0, 0.8], [0.75, "foot", lx, 32.0, 0.8], [ts, "foot", sx, 32.0, 0.6]]
		Move.STRIDE:
			if over:
				# przeszkoda na wysokość kafla: staje na niej prowadzącą nogą i schodzi drugą
				a.gate_h = TILE
				a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [0.16, 1.2, 29.6, 24.0, 0.85, 0.0], [0.36, 7.0, 31.6, 32.0, 0.9, 0.0], [0.55, 15.0, 42.5, 25.0, 0.7, 0.0],
					[0.68, 20.0, 41.5, 22.0, 0.6, 0.0], [0.83, 26.0, 31.0, 24.0, 0.7, 0.0], [T, p.x, HIP, 17.0, 0.8, 0.0]]
				L = [[0.0, lead.x, lead.y, 0.0], [0.03, lead.x, lead.y, 4.0], [0.15, minf(lerpf(lead.x, 3.5, 0.7), 3.5), 8.5, 18.0], [0.26, R - 1.0, 17.8, -4.0],
					[0.37, R + 7.0, 16.0, 0.0], [0.80, R + 7.0, 16.0, 0.0], [0.92, 23.0, 14.0, 38.0], [T, 34.0, 0.5, 6.0]]
				S.append_array([[0.29, trail.x, 0.0, 0.0], [0.46, lerpf(trail.x, 5.0, 0.65), 10.0, 46.0], [0.62, 14.0, 20.0, 20.0], [0.72, 24.0, 13.0, 6.0], [0.83, 30.0, 0.0, 0.0],
					[T, 30.0, 0.0, 0.0]])
				a.cues = [[0.37, "foot", R + 7.0, 16.0, 0.7], [0.83, "foot", 30.0, 0.0, 0.9]]
			else:
				a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [0.25, 7.0, 27.0, 23.0, 0.7, 0.0], [0.55, 16.5, 25.0, 25.0, 0.8, 0.0], [0.80, 25.0, 27.5, 22.0, 0.8, 0.0], [T, p.x, HIP, 17.0, 0.8, 0.0]]
				L = [[0.0, lead.x, lead.y, 0.0], [0.03, lead.x, lead.y, 4.0], [0.22, 5.0, 6.0, -4.0], [0.40, 19.0, 5.0, -10.0], [0.55, 28.0, 0.0, 0.0], [T, 28.0, 0.0, 0.0]]
				S.append_array([[0.37, trail.x, 0.0, 0.0], [0.50, lerpf(trail.x, 8.0, 0.35), 4.5, 50.0], [0.64, 8.0, 7.5, 46.0], [0.84, 24.0, 5.0, 10.0], [T, 37.0, 0.5, 0.0]])
				a.cues = [[0.55, "foot", 28.0, 0.0, 0.8]]
			a.hand = _swing(T)
		Move.LEAP:
			_act_leap(a, p, T, lead, L, S)
		Move.DOWN:
			a.gate_h = 0.0
			var w := maxf(T - 0.62, 0.0)
			var k := minf(T, 0.62) / 0.533
			a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [w + 0.10 * k, 4.0, 26.0, 25.0, 0.4, 0.0], [w + 0.25 * k, 10.0, 18.0, 28.0, 0.5, 0.0], [w + 0.37 * k, 13.5, 11.0, 28.0, 0.7, 0.0],
				[w + 0.46 * k, 15.0, 9.0, 26.0, 0.8, 0.0], [T, p.x, -16.0 + HIP - 2.5, 20.0, 0.8, 0.0]]
			L = [[0.0, lead.x, lead.y, 0.0]]
			if w > 0.12:
				L.append_array([[0.06, lead.x, 0.0, 0.0], [w, lead.x, 0.0, 0.0]])
			L.append_array([[w + 0.14 * k, lerpf(lead.x, 12.0, 0.6), 4.0, -6.0], [w + 0.24 * k, 14.5, -4.0, 14.0], [w + 0.34 * k, 18.0, -16.0, 0.0], [T, 18.0, -16.0, 0.0]])
			S.append_array([[w + 0.27 * k, trail.x, 0.0, 0.0], [w + 0.40 * k, lerpf(trail.x, 6.0, 0.7), -2.0, 46.0], [T, 12.0, -12.5, 30.0]])      # kończy w wykroku, marsz ją dostawia
			a.hand = _swing(T)
			a.cues = [[w + 0.34 * k, "foot", 18.0, -16.0, 0.9]]
		Move.LOWER:
			_act_lower(a, p, T, lead, trail, L, S)
		Move.SINK:
			_act_sink(a, p, T, lead, trail, L, S)
		Move.OUT:
			_act_out(a, p, T, lead, trail, L, S)
		Move.IN:
			_act_in(a, p, T, lead, trail, L, S)
	a.foot = [L, S]
	return a

## Ze ściany: w głębi muru zbiera się do wyjścia, pazury przebijają lico, między nimi głowa i barki, na końcu krok na podłogę. Zdarzenia
## `crack` (pył i okruchy z lica), `breach` (część ciała przez mur) i `emerge` (jeden dźwięk na całe wyjście) leżą na licu muru.
static func _act_out(a: Act, p: Plan, T: float, lead: Vector2, trail: Vector2, L: Array, S: Array) -> void:
	a.open = true
	a.hand_z = 8.0
	a.palm = [Vector3(1.0, -0.15, 0.0), Vector3(1.0, -0.3, 0.0)]
	a.hip = [[0.0, 0.0, 27.0, 40.0, 0.9, 0.0], [0.92, 1.0, 26.0, 54.0, 1.0, 8.0], [1.20, 2.6, 25.4, 62.0, 1.0, 10.0], [1.42, 6.2, 25.0, 64.0, 1.0, 2.0],
		[1.62, 10.2, 24.8, 60.0, 0.95, -6.0], [1.86, 15.8, 25.4, 48.0, 0.9, -8.0], [2.06, 19.8, 26.8, 36.0, 0.85, -4.0], [2.28, 23.6, 28.4, 24.0, 0.8, 0.0],
		[T, p.x, HIP, 17.0, 0.8, 0.0]]
	L.append_array([[1.34, lead.x, 0.0, 0.0], [1.50, lerpf(lead.x, 30.0, 0.28), 4.5, 26.0], [1.70, lerpf(lead.x, 30.0, 0.80), 6.0, 2.0], [1.84, 30.0, 0.0, 0.0], [T, 30.0, 0.0, 0.0]])
	S.append_array([[0.98, trail.x, 0.0, 0.0], [1.10, lerpf(trail.x, 6.0, 0.5), 3.0, 14.0], [1.24, 6.0, 0.0, 0.0], [1.92, 6.0, 0.0, 0.0], [2.04, 10.0, 4.5, 36.0],
		[2.18, 17.5, 5.0, 12.0], [2.30, 21.5, 0.0, 0.0], [T, 21.5, 0.0, 0.0]])
	a.hand[0] = [[0.0, 1.0, 5.0, 34.0, FREE.x, FREE.y], [OUT_WARN, 1.0, 8.0, 35.5, FREE.x, FREE.y], [1.11, 1.0, 20.5, 37.5, FREE.x, FREE.y], [1.30, 1.0, 21.5, 36.5, FREE.x, FREE.y],
		[1.50, 1.0, 24.0, 35.0, FREE.x, FREE.y], [1.75, 1.0, 29.5, 33.0, FREE.x, FREE.y], [1.97, 0.5, 33.0, 31.0, FREE.x, FREE.y], [2.22, 0.0, 34.0, 30.0, FREE.x, FREE.y]]
	a.hand[1] = [[0.0, 1.0, 5.0, 27.0, FREE.x, FREE.y], [1.10, 1.0, 8.0, 27.5, FREE.x, FREE.y], [1.21, 1.0, 19.5, 28.0, FREE.x, FREE.y], [1.42, 1.0, 21.0, 27.0, FREE.x, FREE.y],
		[1.66, 1.0, 24.0, 25.5, FREE.x, FREE.y], [1.90, 0.5, 27.5, 25.0, FREE.x, FREE.y], [2.16, 0.0, 30.0, 25.0, FREE.x, FREE.y]]
	var f := p.face
	a.cues = [[0.0, "emerge", f, 32.0, 1.0], [0.06, "crack", f, 34.0, 0.4], [0.42, "crack", f, 42.0, 0.55], [0.74, "crack", f, 28.0, 0.75], [1.04, "breach", f, 36.5, 0.55],
		[1.14, "breach", f, 28.0, 0.45], [OUT_HEAD, "breach", f, 36.0, 1.0], [1.84, "foot", 30.0, 0.0, 0.9], [2.30, "foot", 21.5, 0.0, 0.6]]

## W ścianę: kładzie dłonie na murze (jedną nad głową, drugą przy biodrze), wchodzi w niego barkiem i głową, a ostatnie znikają pazury dłoni,
## która została z tyłu. `sink` — jeden dźwięk na całe wejście, `seep` — pył, który mur oddaje.
static func _act_in(a: Act, p: Plan, T: float, lead: Vector2, trail: Vector2, L: Array, S: Array) -> void:
	a.hand_z = 7.0
	a.palm = [Vector3(0.25, 1.0, 0.0), Vector3(-0.35, 1.0, 0.0)]
	a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [0.20, 3.0, 28.6, 28.0, 1.0, 8.0], [0.44, 9.5, 27.4, 42.0, 1.0, 9.0], [0.64, 17.0, 26.6, 48.0, 1.0, 4.0],
		[0.86, 25.5, 26.8, 44.0, 0.95, -4.0], [1.08, 32.5, 28.0, 32.0, 0.9, -2.0], [T, p.x, 28.6, 20.0, 0.8, 0.0]]
	L.append_array([[0.08, lead.x, 0.0, 0.0], [0.20, lerpf(lead.x, 14.0, 0.45), 5.0, 24.0], [0.31, lerpf(lead.x, 14.0, 0.9), 4.5, 0.0], [0.39, 14.0, 0.0, 0.0],
		[0.80, 14.0, 0.0, 0.0], [0.92, 20.0, 6.0, 40.0], [1.04, 31.0, 6.0, 12.0], [1.14, 36.0, 0.0, 0.0], [T, 36.0, 0.0, 0.0]])
	S.append_array([[0.42, trail.x, 0.0, 0.0], [0.54, lerpf(trail.x, 29.0, 0.25), 6.0, 44.0], [0.70, lerpf(trail.x, 29.0, 0.72), 7.0, 14.0], [0.84, 29.0, 0.0, 0.0], [T, 29.0, 0.0, 0.0]])
	var x := p.face - 3.4                                         # nadgarstek dłoni płasko na licu muru
	a.hand[0] = [[0.0, 0.0, x, 44.0, FREE.x, FREE.y], [0.12, 0.75, x - 1.5, 46.0, FREE.x, FREE.y], [0.21, 1.0, x, 47.0, FREE.x, FREE.y], [0.46, 1.0, x, 47.0, FREE.x, FREE.y],
		[0.60, 1.0, 20.0, 45.5, FREE.x, FREE.y], [0.76, 1.0, 29.5, 41.0, FREE.x, FREE.y], [0.92, 0.5, 36.0, 35.0, FREE.x, FREE.y], [1.10, 0.0, 40.0, 31.0, FREE.x, FREE.y]]
	a.hand[1] = [[0.0, 0.0, x, 28.0, FREE.x, FREE.y], [0.18, 0.75, x - 1.5, 31.0, FREE.x, FREE.y], [0.27, 1.0, x, 31.5, FREE.x, FREE.y], [0.78, 1.0, x, 31.5, FREE.x, FREE.y],
		[0.92, 1.0, 17.0, 32.5, FREE.x, FREE.y], [1.04, 1.0, 21.5, 33.0, FREE.x, FREE.y], [1.17, 1.0, 28.0, 32.0, FREE.x, FREE.y], [T, 0.6, 32.0, 30.0, FREE.x, FREE.y]]
	a.cues = [[0.21, "claw", p.face, 47.0, 0.5], [0.27, "claw", p.face, 31.5, 0.4], [0.34, "sink", p.face, 38.0, 1.0], [0.70, "seep", p.face, 34.0, 0.7], [1.08, "seep", p.face, 32.0, 1.0]]

## Wolne ręce w kroku: ręka po stronie nogi tylnej idzie w przód razem z nogą prowadzącą, potem odwrotnie.
static func _swing(T: float) -> Array:
	var out := []
	for sg in [1.0, -1.0]:
		out.append([[0.0, 0.0, 0.0, 0.0, FREE.x, FREE.y], [T * 0.32, 0.0, 0.0, 0.0, 2.5 + 6.0 * sg, -13.0 + 0.8 * sg], [T * 0.74, 0.0, 0.0, 0.0, 2.5 - 5.5 * sg, -13.0 - 0.8 * sg],
			[T, 0.0, 0.0, 0.0, FREE.x, FREE.y]])
	return out

## Klucze kończyny w locie: tor ciała + przesunięcie [ułamek lotu, dx, dh, zgięcie].
static func _airborne(p: Plan, keys: Array, ofs: Array) -> void:
	for o in ofs:
		var t := lerpf(p.fly.x, p.fly.y, float(o[0]))
		var r := p.rel(t)
		keys.append([t, r.x + float(o[1]), r.y + float(o[2]), float(o[3])])

## Biodra w locie: [ułamek lotu, dx, obniżenie względem stania prosto, pochylenie, głowa].
static func _hip_air(p: Plan, keys: Array, ofs: Array) -> void:
	for o in ofs:
		var t := lerpf(p.fly.x, p.fly.y, float(o[0]))
		var r := p.rel(t)
		keys.append([t, r.x + float(o[1]), r.y + 32.0 - float(o[2]), float(o[3]), float(o[4]), 0.0])

static func _act_leap(a: Act, p: Plan, T: float, lead: Vector2, L: Array, S: Array) -> void:
	var over := p.bits & B_OVER != 0
	var tp := p.fly.x
	var tc := p.fly.y
	a.gate_h = TILE if over else NAN
	var tuck := 12.0 if over else 6.0
	a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [tp * 0.55, 1.0, 21.0, 38.0, 0.5, 0.0], [tp - 0.09, 3.0, 19.0, 44.0, 0.7, 0.0]]
	_hip_air(p, a.hip, [[0.0, 2.0, 5.0, 34.0, 0.8], [0.25, 1.0, 3.0, 30.0, 0.8], [0.5, 0.0, 3.0, 30.0, 0.7], [0.75, -1.0, 5.0, 26.0, 0.7], [1.0, -2.0, 6.0, 24.0, 0.8]])
	var deep := p.h < -24.0
	if deep:
		a.hip.append_array([[tc + 0.08, p.x - 2.0, p.h + 12.2, 82.0, 0.85, 0.0], [tc + 0.15, p.x - 1.5, p.h + 12.4, 82.0, 0.85, 0.0], [T, p.x, p.h + 18.0, 52.0, 0.85, 0.0]])
	else:
		a.hip.append_array([[tc + 0.10, p.x - 2.5, p.h + 16.0, 46.0, 0.9, 0.0], [T, p.x, p.h + 21.0, 36.0, 0.85, 0.0]])
	# stopa prowadząca dochodzi do krawędzi, potem obie odrywają się jedna po drugiej
	L.append_array([[0.07, lead.x, 0.0, 0.0], [minf(tp * 0.45, 0.19), lerpf(lead.x, 4.5, 0.6), 3.5, 8.0], [minf(tp * 0.7, 0.30), 4.5, 0.0, 0.0], [tp - 0.02, 4.5, 0.0, 0.0]])
	_airborne(p, L, [[0.22, 5.0, tuck, 10.0], [0.5, 8.0, tuck + 2.0, -10.0], [0.8, 7.0, 2.0, -8.0]])
	L.append_array([[tc, p.x + 2.0, p.h, 0.0], [T, p.x + 2.0, p.h, 0.0]])
	S.append([tp + 0.01, float(S[1][1]), 0.0, 0.0])
	_airborne(p, S, [[0.28, -7.0, tuck, 44.0], [0.55, -6.0, tuck + 2.0, 26.0], [0.85, -4.0, 2.5, 6.0]])
	S.append_array([[tc + 0.05, p.x - 7.0, p.h, 0.0], [maxf(T, tc + 0.06), p.x - 7.0, p.h, 0.0]])
	a.hand[0] = _loose(Vector2(2.0, -12.0))
	if deep:
		a.hand[1].append([0.0, 0.0, p.x + 7.5, p.h + GRIP + 6.0, 3.0, -12.0])
		_grip(a.hand[1], tc - 0.12, tc + 0.07, tc + 0.17, T + 0.04, p.x + 7.5, p.h + GRIP, Vector2(7.0, -10.0), 7.0)
	else:
		a.hand[1] = _loose(Vector2(6.0, -11.0))
	a.cues = [[tp, "push", 4.5, 0.0, 0.6], [tc, "land", p.x, p.h, clampf((6.0 - p.h) / 40.0, 0.3, 1.0)]]

## Zeskok z krawędzi: krok za rant z ugiętej nogi, lot, przyklęk po lądowaniu. Gdy krawędź trwa dłużej (duży spadek), przykuca na rancie
## z dłonią na krawędzi i wychyla się, żeby zajrzeć w dół — gracz pod nim widzi najpierw głowę i oczy.
static func _act_lower(a: Act, p: Plan, T: float, lead: Vector2, trail: Vector2, L: Array, S: Array) -> void:
	var tp := p.commit
	var tl := p.fly.x
	var tc := p.fly.y
	a.gate_h = 0.0
	var perch := tp >= PERCH_T                                    # jest czas przykucnąć na krawędzi, z dłonią na rancie
	var sx := 4.0 if perch else trail.x                          # stopa, która zostaje na rancie do końca
	a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0]]
	if perch:
		a.hip.append([minf(tp * 0.75, 0.32), 0.0, 11.8, 80.0, 0.35, 0.0])
		if tp > 0.6:
			a.hip.append([minf(tp - 0.16, 0.75), 1.5, 11.4, 88.0, 0.05, 9.0])        # wychyla się i patrzy w dół
			if tp > 1.1:
				a.hip.append([tp - 0.16, 2.0, 11.2, 92.0, 0.0, -9.0])
		a.hip.append_array([[tp - 0.05, 3.0, 12.0, 82.0, 0.2, 0.0], [tp + 0.07, 7.5, 16.5, 58.0, 0.4, 0.0]])
	else:
		a.hip.append_array([[tp * 0.6, 3.0, 25.0, 34.0, 0.4, 0.0], [tp, 6.5, 20.5, 44.0, 0.4, 0.0]])
	a.hip.append([tl, maxf(sx + 9.5, 12.5), 10.5, 42.0, 0.6, 0.0])
	_hip_air(p, a.hip, [[0.35, 1.0, 11.0, 32.0, 0.7], [0.7, 0.0, 6.5, 24.0, 0.8], [1.0, -1.0, 6.5, 26.0, 0.8]])
	var deep := p.h < -40.0
	if deep:
		a.end_crouch = true
		a.hip.append_array([[tc + 0.08, p.x - 2.0, p.h + 12.2, 82.0, 0.85, 0.0], [maxf(T, tc + 0.1), p.x - 1.5, p.h + 12.4, 82.0, 0.85, 0.0]])
	else:
		a.hip.append_array([[tc + 0.09, p.x - 0.5, p.h + 15.0, 48.0, 0.9, 0.0], [maxf(T, tc + 0.1), p.x, p.h + 16.5, 46.0, 0.9, 0.0]])
	# stopa na rancie puszcza go dopiero, gdy biodra są już przed nią; prowadząca sięga w dół
	if perch:
		S.append_array([[0.18, trail.x, 0.0, 0.0], [0.24, lerpf(trail.x, sx, 0.6), 1.5, 4.0], [0.30, sx, 0.0, 0.0]])
	S.append([tl - 0.05, sx, 0.0, 0.0])
	_airborne(p, S, [[0.06, sx + 1.0 - 12.0, 8.0, 42.0], [0.35, -6.0, 8.0, 42.0], [0.6, -5.8, 6.5, 30.0], [0.8, -5.5, 4.0, 16.0], [0.92, -5.2, 1.5, 6.0]])
	S.append_array([[tc + 0.02, p.x - 5.0, p.h, 0.0], [maxf(T, tc + 0.03), p.x - 5.0, p.h, 0.0]])
	var lx := lead.x
	if perch and absf(lead.x + 5.0) > 2.0:
		lx = -5.0
		L.append_array([[0.07, lead.x, 0.0, 0.0], [0.13, lerpf(lead.x, lx, 0.5), 2.5, 4.0], [0.20, lx, 0.0, 0.0]])
	L.append_array([[maxf(tp - 0.06, float(L[L.size() - 1][0]) + 0.01), lx, 0.0, 0.0], [tp + 0.06, lerpf(lx, 11.0, 0.6), 1.0, 8.0], [tp + 0.14, 16.0, -1.5, 10.0]])
	_airborne(p, L, [[0.0, 5.0, 0.0, 20.0], [0.35, 4.8, 0.8, 14.0], [0.6, 4.6, 1.0, 10.0], [0.8, 4.5, 0.8, 5.0], [0.92, 4.5, 0.3, 2.0]])
	L.append_array([[tc, p.x + 4.5, p.h, 0.0], [maxf(T, tc + 0.01), p.x + 4.5, p.h, 0.0]])
	if perch:
		_grip(a.hand[0], 0.14, 0.32, tp - 0.04, tp + 0.16, 8.0, GRIP)
		a.cues.append([0.32, "claw", 8.0, 0.0, 0.6])
	else:
		a.hand[0] = _loose(Vector2(1.0, -12.0))
	if deep:
		a.hand[1].append([0.0, 0.0, p.x + 7.5, p.h + GRIP + 7.0, 4.0, -13.0])
		_grip(a.hand[1], tc - 0.10, tc + 0.07, maxf(T, tc + 0.09), T + 0.1, p.x + 7.5, p.h + GRIP, Vector2(7.0, -10.0), 7.0)
	else:
		a.hand[1] = _loose(Vector2(6.0, -12.0))
	a.cues.append([tc, "land", p.x, p.h, clampf(-p.h / 90.0, 0.35, 1.0)])

## Przez deski w dół: dłonie na deskach, najpierw obie nogi, potem reszta ciała. Płytko — staje na podłodze, głębiej — zwisa i puszcza.
static func _act_sink(a: Act, p: Plan, T: float, lead: Vector2, trail: Vector2, L: Array, S: Array) -> void:
	a.gate_h = 0.0
	var down := -p.h
	if down <= HANG + 4.0:
		a.end_crouch = true
		var m := T * 0.64
		var g := minf(T * 0.28, 0.20)                              # dłonie na deskach: dopiero w przysiadzie ręka do nich sięga
		a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [g * 0.5, -0.6, 21.5, 48.0, 0.6, 0.0], [g, -1.6, 11.8, 80.0, 0.5, 0.0], [T * 0.40, -2.0, 10.0, 80.0, 0.5, 0.0],
			[m, -2.0, p.h + 29.5, 72.0, 0.6, 0.0], [T * 0.94, -2.0, p.h + 12.0, 84.0, 0.8, 0.0], [T, -2.0, p.h + 12.0, 84.0, 0.8, 0.0]]
		L.assign([[0.0, lead.x, lead.y, 0.0], [g * 0.7, lead.x, 0.0, 4.0], [T * 0.34, 5.0, -9.0, 24.0], [T * 0.50, 5.0, p.h * 0.64, 16.0], [m, 5.0, p.h, 0.0], [T, 5.0, p.h, 0.0]])
		S.assign([[0.0, trail.x, trail.y, 0.0], [g, trail.x, 0.0, 4.0], [T * 0.44, -4.0, -6.0, 30.0], [T * 0.62, -4.5, p.h * 0.6, 24.0], [T * 0.82, -5.0, p.h, 0.0], [T, -5.0, p.h, 0.0]])
		_grip(a.hand[0], 0.0, g, T * 0.76, T * 0.96, 9.0, GRIP, FREE, 5.0, Vector2(7.0, -6.0))
		_grip(a.hand[1], 0.0, g + 0.03, T * 0.70, T * 0.92, 6.5, GRIP, FREE, 5.0, Vector2(7.0, -6.0))
		a.cues = [[g, "claw", 9.0, 0.0, 0.8], [m, "foot", 5.0, p.h, 0.7], [T * 0.82, "foot", -5.0, p.h, 0.6]]
		return
	var tr := p.fly.x
	var tc := p.fly.y
	var lo := minf(tr, 0.62)
	a.hip = [[0.0, 0.0, HIP, 17.0, 0.8, 0.0], [0.10, -0.6, 21.5, 48.0, 0.6, 0.0], [0.20, -1.6, 11.8, 80.0, 0.5, 0.0], [0.28, -2.0, 10.0, 78.0, 0.45, 0.0],
		[lo * 0.68 + 0.03, -1.0, -2.0, 46.0, 0.3, 0.0]]
	if tr > lo + 0.05:
		a.hip.append([lo, 0.0, -HANG + 33.0, 18.0, 0.2, 0.0])
	a.hip.append([tr, 0.0, -HANG + 30.0, 10.0, 0.2, 0.0])
	_hip_air(p, a.hip, [[0.5, 0.0, 4.0, 14.0, 0.5], [1.0, -1.0, 7.0, 24.0, 0.8]])
	a.hip.append_array([[tc + 0.09, -1.5, p.h + 15.0, 50.0, 0.9, 0.0], [maxf(T, tc + 0.1), -1.0, p.h + 17.0, 44.0, 0.9, 0.0]])
	for i in 2:
		var at := lead if i == 0 else trail
		var side := 4.0 if i == 0 else -3.5
		var t_off := 0.14 if i == 0 else 0.20
		var keys: Array = [[0.0, at.x, at.y, 0.0], [minf(t_off, 0.05), at.x, 0.0, 0.0], [t_off, at.x, 0.0, 0.0], [t_off + 0.11, side, -7.0 + 1.0 * i, 24.0],
			[t_off + 0.22, side * 0.8, -16.5 + 1.5 * i, 28.0], [lerpf(t_off + 0.22, lo, 0.55), side * 0.5, -31.0 + 2.0 * i, 32.0]]
		if tr > lo + 0.05:
			keys.append([lo, side * 0.4, -HANG + 2.0 + 2.0 * i, 36.0])
		keys.append_array([[tr, side * 0.5, -HANG + 1.0 + 3.0 * i, 36.0], [lerpf(tr, tc, 0.6), side, p.rel(lerpf(tr, tc, 0.6)).y + 1.5, 14.0],
			[tc + 0.02 * float(i), side * 1.3, p.h, 0.0], [maxf(T, tc + 0.03), side * 1.3, p.h, 0.0]])
		if i == 0:
			L.assign(keys)
		else:
			S.assign(keys)
	# dłonie puszczają deski i opadają do lądowania
	_grip(a.hand[0], 0.0, 0.20, tr, tr + 0.14, 7.0, GRIP, FREE, 5.0, Vector2(6.0, 2.0))
	_grip(a.hand[1], 0.0, 0.23, tr - 0.04, tr + 0.12, 5.0, GRIP, FREE, 5.0, Vector2(6.0, 2.0))
	for i in 2:
		a.hand[i].append([maxf(tc + 0.06, tr + 0.2), 0.0, 0.0, 0.0, 3.0 + 4.0 * i, -11.5])
	a.cues = [[0.20, "claw", 7.0, 0.0, 0.8], [tc, "land", 0.0, p.h, clampf(down / 90.0, 0.35, 1.0)]]

## Która stopa idzie pierwsza (0 — pierwsza z podanych, 1 — druga). Stoi ta dalej z przodu, o ile mieści się przed krawędzią; stopa, która
## wisi już za krawędzią albo w ścianie, zaczyna ruch. Nad brakującym kaflem odbija się zawsze z tej bliżej krawędzi.
static func choose_lead(p: Plan, a: Vector2, a_down: bool, b: Vector2, b_down: bool) -> int:
	if p.move == Move.SINK:
		return 0 if a.x > b.x else 1                              # przednia schodzi przodem, tylna tyłem: nogi się nie krzyżują
	if p.move == Move.LOWER and p.commit >= PERCH_T:
		return 0 if a.x < b.x else 1                              # na rancie zostaje przednia, tylna dostawia się i pierwsza sięga w dół
	var lim := INF
	if p.move in [Move.STEP, Move.MANTLE] and p.bits & B_GAP == 0:
		lim = 4.0
	elif p.move in [Move.DOWN, Move.LOWER, Move.LEAP, Move.STRIDE]:
		lim = 7.0
	if (a.x > lim) != (b.x > lim):
		return 0 if a.x > lim else 1
	return 0 if a.x + (6.0 if a_down else 0.0) < b.x + (6.0 if b_down else 0.0) else 1
