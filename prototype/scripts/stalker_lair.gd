extends RefCounted
## Kryjówki Stalkera (STALKER_PLAN.md ST2.3–ST2.4): skąd wychodzi po pobudce i dokąd odchodzi, gdy Uwaga spadnie; do tego miejsca, które
## obchodzi w szukaniu (ST3.3). Same zapytania o graf, kafle mapy i kadry ludzi — bez stanu i bez węzłów. Wołane rzadko (pobudka, początek
## odejścia albo szukania), nie co klatkę.
##
## Zasada uczciwości: pojawia się tylko tam, dokąd sam by doszedł ze swojego miejsca albo z legowiska (`reach`), więc drzwi i barykada dalej
## kupują czas — nie wyrasta za nimi. Nikt nie widzi, jak się pojawia: miejsce leży poza kadrem każdego człowieka i co najmniej CLEAR_R od
## niego. Wyjątkiem jest lita ściana: wychodzi z niej na oczach, ale z długą zapowiedzią (stalker_climb.gd `Move.OUT`).

const Nav := preload("res://scripts/nav.gd")

const TILE := 16.0
const HALF_VIEW := Vector2(200.0, 112.5)   ## px: pół kadru przy najszerszym zbliżeniu kamery (640 × 360 / Settings.CAM_ZOOM[0])
const CAM_UP := 35.0                       ## px: kamera gracza nad jego stopami (player.tscn)
const FRAME_PAD := Vector2(24.0, 60.0)     ## px za krawędzią kadru: ręce i włosy na boki, wysokość ciała w pionie
const CLEAR_R := 300.0                     ## px od człowieka: bliżej nie pojawia się znikąd
const WALL_R := 120.0                      ## px od człowieka: bliżej nie wychodzi ze ściany
const SPOT_MIN := 380.0                    ## px od drużyny w poziomie: punkt wyjścia, ten sam w trybie przechodzącym (stalker.gd `pick_emerge_point`)…
const SPOT_MAX := 640.0
const SPOT_DY := 96.0                      ## …i w pionie: to samo piętro
const PATH_MAX := 1000.0                   ## px drogi do drużyny: dalej pobudka nie ma sensu
const WALL_PATH := 700.0                   ## …a ze ściany jeszcze bliżej
const WALL_DEPTH := 2                      ## kafle w głąb ściany: ciało razem z rękami
const WALL_TALL := 4                       ## kafle w górę ściany: ciało ma 54 px
const WALL_FREE := 3                       ## kafle wolnego miejsca przed ścianą: wychodzi i wchodzi pochylony, a sufitem i tak przenika
const LEAVE_PATH := 900.0                  ## px drogi: dalej odejścia nie szuka
const LEAVE_WALL := 64.0                   ## px: o tyle dalszą ścianę woli od miejsca poza kadrem
const LEAVE_R := 48.0                      ## px od człowieka: w ścianę tuż przy nim nie wchodzi
const AVOID_R := 72.0                      ## px: odchodząc, omija ludzi z tej odległości, jeśli ma którędy…
const AVOID_COST := 9.0                    ## …bo droga obok nich liczy się tyle razy drożej
const SEARCH_MIN := 60.0                   ## px drogi od źródła hałasu do miejsc, które obchodzi w szukaniu…
const SEARCH_MAX := 120.0
const SEARCH_APART := 40.0                 ## …i najmniejszy odstęp między nimi

## Kto patrzy i skąd: żywi ludzie, kadry wszystkich ludzi i człowiek, do którego prowadzi ostatni hałas.
class Scene:
	var lvl: Node2D
	var nav: Nav
	var cell := Callable()                 ## level.gd `cell_shape`
	var cols := 0
	var humans: Array = []                 ## stopy żywych ludzi (px)
	var views: Array[Rect2] = []
	var team := Vector2.ZERO               ## człowiek najbliżej źródła hałasu; bez żywych ludzi samo źródło

	## Odległość najbliższego żywego człowieka.
	func near(at: Vector2) -> float:
		var d := INF
		for p: Vector2 in humans:
			d = minf(d, p.distance_to(at))
		return d

	## Czy miejsce jest w czyimś kadrze (z zapasem na ciało).
	func seen(at: Vector2) -> bool:
		for r in views:
			if r.has_point(at):
				return true
		return false

	## Nikt nie zobaczy, że się tu pojawia.
	func hidden(at: Vector2) -> bool:
		return not seen(at) and near(at) >= CLEAR_R

static func scene(lvl: Node2D, players: Array, noise_at: Vector2) -> Scene:
	var s := Scene.new()
	s.lvl = lvl
	s.nav = lvl.nav
	s.cell = Callable(lvl, "cell_shape")
	s.cols = s.nav.cols if s.nav != null else 0
	s.team = noise_at
	var best := INF
	for p in players:
		if p.is_bot:
			continue
		var at: Vector2 = (p as Node2D).global_position
		s.views.append(frame(at, lvl))                      # także martwego: kamera zostaje przy ciele
		if p.dead:
			continue
		s.humans.append(at)
		if at.distance_to(noise_at) < best:
			best = at.distance_to(noise_at)
			s.team = at
	return s

## Najszerszy kadr człowieka stojącego w `at` (px świata) z zapasem na ciało Stalkera: cudzego zbliżenia kamery serwer nie zna. Kamera staje na
## granicach mapy, więc przy jej końcu widać dalej w jedną stronę; w walce z Żyłą pokazuje całą halę.
static func frame(at: Vector2, lvl: Node2D) -> Rect2:
	var b: Rect2 = lvl.bounds
	var c := at - Vector2(0.0, CAM_UP)
	if b.size.x > HALF_VIEW.x * 2.0:
		c.x = clampf(c.x, b.position.x + HALF_VIEW.x, b.end.x - HALF_VIEW.x)
	if b.size.y > HALF_VIEW.y * 2.0:
		c.y = clampf(c.y, b.position.y + HALF_VIEW.y, b.end.y - HALF_VIEW.y)
	var r := Rect2(c - HALF_VIEW, HALF_VIEW * 2.0)
	if (lvl.arena_view as Rect2).has_area() and lvl.in_vein_arena(at):
		r = r.merge(lvl.arena_view)
	return r.grow_individual(FRAME_PAD.x, 0.0, FRAME_PAD.x, FRAME_PAD.y)      # stopy pod kadrem: głowa sięga wyżej

## Lita ściana tuż przy stopach w `feet` (węzeł grafu): −1 / +1 — strona świata, 0 — brak. Musi pomieścić ciało (WALL_DEPTH × WALL_TALL
## kafli), a przed nią ma być WALL_FREE kafli miejsca. Kraniec mapy to nie ściana.
static func wall_side(s: Scene, feet: Vector2) -> int:
	var c := floori(feet.x / TILE)
	var r := roundi(feet.y / TILE)
	for k in range(1, WALL_FREE + 1):
		if float(s.cell.call(c, r - k)) > 0.0:
			return 0
	for side in [-1, 1]:
		if wall_ok(s, feet, side):
			return side
	return 0

static func wall_ok(s: Scene, feet: Vector2, side: int) -> bool:
	var c := floori(feet.x / TILE)
	var r := roundi(feet.y / TILE)
	var far := c + side * WALL_DEPTH
	if far < 0 or far >= s.cols or r - WALL_TALL < 0:
		return false
	for d in range(1, WALL_DEPTH + 1):
		for k in range(1, WALL_TALL + 1):
			if float(s.cell.call(c + side * d, r - k)) < 1.0:
				return false
	return true

## Jest skąd wejść w ścianę po stronie `side` węzła `id`: kafel dalej od niej podłoga biegnie dalej (stalker_climb.gd WALL_STAND).
static func wall_room(s: Scene, id: int, side: int) -> bool:
	var back := id - side
	return s.nav.has_point(back) and s.nav.are_points_connected(id, back) and s.nav.edge_kind(id, back) == Nav.Edge.WALK

## Koszt drogi (px, jak w A* grafu) od węzłów `from` albo (`back`) do nich, najdalej `limit`: {węzeł → koszt}. Najkrótsza krawędź ma kafel,
## więc kolejka z kubełkami co kafel daje to samo co Dijkstra. `extra` (pozycja) → mnożnik drogi, `stop` (węzeł, pozycja, koszt) → koniec.
static func flood(nav: Nav, from: Array, limit: float, back := false, extra := Callable(), stop := Callable()) -> Dictionary:
	var cost := {}
	var done := {}
	var buckets: Array[PackedInt32Array] = [PackedInt32Array()]
	for id: int in from:
		if id >= 0 and nav.has_point(id):
			cost[id] = 0.0
			buckets[0].append(id)
	var i := 0
	while i < buckets.size():
		for id in buckets[i]:
			if done.has(id):
				continue
			done[id] = true
			var c: float = cost[id]
			var at := nav.get_point_position(id)
			if stop.is_valid() and bool(stop.call(id, at, c)):
				return cost
			for nb in (nav.incoming(id) if back else nav.get_point_connections(id)):
				if done.has(nb):
					continue
				var to := nav.get_point_position(nb)
				var step := at.distance_to(to) * float(Nav.COST[nav.edge_kind(nb, id) if back else nav.edge_kind(id, nb)])
				if extra.is_valid():
					step *= float(extra.call(to))
				var nc := c + step
				if nc > limit or nc >= float(cost.get(nb, INF)):
					continue
				cost[nb] = nc
				var k := int(nc / TILE)
				while buckets.size() <= k:
					buckets.append(PackedInt32Array())
				buckets[k].append(nb)
		i += 1
	return cost

## Punkt wyjścia SPOT_MIN–SPOT_MAX px od `c` na tym samym piętrze, ≥ CLEAR_R od każdego człowieka: najpierw po stronie `back` (za plecami
## drużyny), potem z przodu. `ok` (węzeł, pozycja) — warunek wołany tylko dla lepszych kandydatów. null — nie ma gdzie.
static func spot(nav: AStar2D, c: Vector2, back: float, humans: Array, ok: Callable) -> Variant:
	for side: float in [back, -back]:
		var best: Variant = null
		var best_score := INF
		for id in nav.get_point_ids():
			var pos := nav.get_point_position(id)
			var dx := (pos.x - c.x) * side
			var dy := absf(pos.y - c.y)
			if dx < SPOT_MIN or dx > SPOT_MAX or dy > SPOT_DY:
				continue
			var clear := true
			for p: Vector2 in humans:
				if p.distance_to(pos) < CLEAR_R:
					clear = false
					break
			if not clear:
				continue
			var score := dy * 2.0 + absf(dx - (SPOT_MIN + SPOT_MAX) * 0.5)
			if score < best_score and bool(ok.call(id, pos)):
				best_score = score
				best = pos
		if best != null:
			return best
	return null

## Skąd wychodzi po pobudce: {how, at (stopy; przy ścianie węzeł przed nią), wall (strona ściany albo 0)}. Śpi w `here`; `wall` ≠ 0 — w ścianie
## przy węźle `here`. `home` — legowisko, `back` — strona za plecami drużyny. `how`:
##   "wall" — ze ściany: tej, w której śpi, a gdy nie ma punktu poza kadrem — najbliższej drużynie;
##   "here" — stąd, gdzie śpi: nikt go nie widzi i ma blisko;
##   "spot" — z punktu jak w trybie przechodzącym;
##   "far"  — z najbliższego drużynie miejsca poza kadrem (drużyna za drzwiami albo za barykadą, ciasna mapa);
##   "dark" — tam, gdzie jest: mapa bez grafu albo cała w kadrach.
static func wake(s: Scene, here: Vector2, wall: int, home: Vector2, back: float) -> Dictionary:
	if s.nav == null or s.nav.get_point_count() == 0:
		return {"how": "dark", "at": here, "wall": 0}
	var from := s.nav.nearest_id(here)
	var cost := flood(s.nav, [s.nav.nearest_id(s.team)], PATH_MAX, true)              # ile ma do drużyny z każdego miejsca w okolicy
	if wall != 0 and cost.has(from) and s.near(here) >= WALL_R and wall_ok(s, here, wall):
		return {"how": "wall", "at": here, "wall": wall}
	if wall == 0 and cost.has(from) and s.hidden(here):
		return {"how": "here", "at": here, "wall": 0}
	var reach := flood(s.nav, [from, s.nav.nearest_id(home)], INF)
	var at: Variant = spot(s.nav, s.team, back, s.humans, func(id: int, pos: Vector2) -> bool: return cost.has(id) and reach.has(id) and not s.seen(pos))
	if at != null:
		return {"how": "spot", "at": at, "wall": 0}
	var best := WALL_PATH
	var found := {}
	for id: int in cost:
		if float(cost[id]) < best and reach.has(id):
			var pos := s.nav.get_point_position(id)
			if s.near(pos) >= WALL_R:
				var side := wall_side(s, pos)
				if side != 0:
					best = cost[id]
					found = {"how": "wall", "at": pos, "wall": side}
	if not found.is_empty():
		return found
	best = INF
	for id: int in reach:
		var pos := s.nav.get_point_position(id)
		var d := float(cost.get(id, PATH_MAX + pos.distance_to(s.team)))
		if d < best and s.hidden(pos):
			best = d
			found = {"how": "far", "at": pos, "wall": 0}
	if not found.is_empty():
		return found
	return {"how": "dark", "at": here if wall == 0 else s.nav.get_point_position(from), "wall": 0}

## Miejsca do przeszukania wokół `at` (ST3.3): 2 albo 3 węzły SEARCH_MIN–SEARCH_MAX px drogi stąd, na przemian po obu stronach; [] — nie ma
## dokąd iść (półka, mała wnęka). Zależą tylko od miejsca i ziarna, nigdy od graczy: szuka po omacku, nie wie, gdzie są.
static func search_points(nav: Nav, at: Vector2, seed_n: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if nav == null or nav.get_point_count() == 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_n
	var from := nav.nearest_id(at)
	var ring: Array[Vector2] = []
	var cost := flood(nav, [from], SEARCH_MAX)
	for id: int in cost:
		if float(cost[id]) >= SEARCH_MIN:
			ring.append(nav.get_point_position(id))
	var x0 := nav.get_point_position(from).x
	var side := 1.0 if rng.randf() < 0.5 else -1.0
	for k in rng.randi_range(2, 3):
		var free := ring.filter(func(p: Vector2) -> bool: return out.all(func(q: Vector2) -> bool: return q.distance_to(p) >= SEARCH_APART))
		if free.is_empty():
			break
		var ahead := free.filter(func(p: Vector2) -> bool: return (p.x - x0) * side > 0.0)
		var pool: Array = ahead if not ahead.is_empty() else free
		out.append(pool[rng.randi() % pool.size()])
		side = -side
	return out

## Dokąd odchodzi z `here`: najbliższa drogą ściana albo miejsce poza wszystkimi kadrami (ta sama postać wyniku co `wake`, `how` „wall” /
## „away”); {} — nie ma dokąd. Gdy z obu stron stoją ludzie, przechodzi obok nich.
static func exit(s: Scene, here: Vector2) -> Dictionary:
	if s.nav == null or s.nav.get_point_count() == 0:
		return {}
	var found := _exit(s, here, func(at: Vector2) -> float: return AVOID_COST if s.near(at) < AVOID_R else 1.0)
	return found if not found.is_empty() else _exit(s, here, Callable())

static func _exit(s: Scene, here: Vector2, avoid: Callable) -> Dictionary:
	var found := {}
	flood(s.nav, [s.nav.nearest_id(here)], LEAVE_PATH, false, avoid, func(id: int, at: Vector2, c: float) -> bool:
		if found.has("away") and c > float(found["away_cost"]) + LEAVE_WALL:
			return true
		if not found.has("away") and not s.seen(at):
			found["away"] = {"how": "away", "at": at, "wall": 0}
			found["away_cost"] = c
			if c <= 0.0:
				return true                                              # już go nie widać
		if s.near(at) >= LEAVE_R:
			var side := wall_side(s, at)
			if side != 0 and wall_room(s, id, side):
				found["wall"] = {"how": "wall", "at": at, "wall": side}
				return true
		return false)
	return found.get("wall", found.get("away", {}))
