extends RefCounted
## Skała ścian tła podziemi z modeli (wyjątek R0 w `GDD.md` §23.3) — we wszystkich tunelach kampanii, od 1.7.929 na stałe. Dev `--norockskin`:
## płaskie ściany jak dawniej, do porównań i pomiaru kosztu.
## W pasach `FRONT` z kluczem `"skin": true` płaskie płyty ściany tła (`Level3D.build_level`) zastępują moduły wymodelowanej skały
## z `tools/rockskin/`: 4 kolumny × 3 rzędy, razem 32 × 12 m, powtarzalne w poziomie — kadr ma ok. 29 m, więc powtórki nie widać; w wyższym
## szybie rzędy wracają z innych kolumn (`tier`). Bez plików modułów zostają płyty.
## Tylko widok: kolizja, wzrok wrogów i nawigacja idą z siatki mapy jak dotąd.
##
## Moduły nie znają kształtu wnętrza. Przy stropie, bokach, wnęce i na końcach pasa dociąga je do krawędzi shader wierzchołków według mapy
## pasa (`area_map`): głębokość powierzchni średniej, siła reliefu i ściemnienie styku. Na końcu pasa skała wychodzi przed płyty sąsiedniej
## płaskiej ściany i chowa się za nie na OPEN_OUT m — styk jest poszarpany, a nie prosty. Przy wnęce skała leży za licem ramy (beton,
## w sztolni drewniane odrzwia — `niches3d.gd`) i kończy się pod nią; otwór wycina `_cut` (bez `discard` w shaderze). Grafiti ze ściany tła rzutują na relief węzły `Decal`.

const Level3D := preload("res://scripts/level3d.gd")
const Decal3D := preload("res://scripts/decal3d.gd")
const Liquid3D := preload("res://scripts/liquid3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const LoadSlice := preload("res://scripts/load_slice.gd")
const T := Level3D.T

const DIR := "res://art/world3d/rockskin/"
const COLS := ["a", "b", "c", "d"]
const MOD := 8.01                          ## m: szerokość modułu (`rock_bake.py`: PERIOD / COLS)
const ROWS: Array[Vector2] = [Vector2(-0.12, 4.25), Vector2(4.25, 8.2), Vector2(8.2, 12.1)]   ## m nad podłogą: rzędy modułów (`rock_bake.py` ROWS)
const LAP := 7.85                          ## m: w szybie wyższym niż trzy rzędy drugi i trzeci wracają o tyle wyżej (`tier`)
const Z_OFS := -2.72                       ## m: z początku modułu w świecie
const Z_REF := -0.05                       ## m (układ modułu): średnia głębokość powierzchni skały
const Z_WALL := -2.28                      ## m: powierzchnia przy stropie i bokach — przed tyłem bryły kafla (−DEPTH_BACK), żeby nie było szpary
const Z_OPEN := -2.02                      ## m: na końcu pasa — przed licem płyt ściany tła (−2,1)
const Z_NICHE := -2.28                     ## m: przy ramie wnęki — za jej licem (−2,1), ale przed jej tyłem (−2,4)
const Z_ROOM := -2.16                      ## m: wokół okna — przed czołem pokoju za nim (−2,4), który jest szerszy i wyższy od otworu
const OPEN_DROP := 0.55                    ## m: o tyle skała cofa się za płyty na OPEN_OUT m poza pasem
const OPEN_OUT := 0.5
const OPEN_DEEP := 1.35                    ## m: jeszcze głębiej na kolejnych OPEN_OUT m — za szybem dwóch pasów nie ma płyt, tylko skała drugiego pasa
const OPEN_WOB := 0.8                      ## m: o tyle najdalej linia styku wędruje na sąsiednią ścianę ze skały (do muru styk zostaje prosty)
const MEET_WOB := T - 2.0 * OPEN_OUT       ## jak OPEN_WOB, na styku dwóch obszarów: skała ma zejść za sąsiednią w granicach jednej komórki
const IN_WALL := 1.0                       ## m: od tylu od stropu i boków relief ma pełną głębokość
const IN_OPEN := 1.2                       ## jak IN_WALL, od końca pasa
const IN_NICHE := 0.8                      ## jak IN_WALL, od ramy wnęki
const IN_LAP := 0.7                        ## jak IN_WALL, od linii, na której wzór się powtarza (LAP)
const IN_SIGN := 0.6                       ## jak IN_WALL, od napisu
const RELIEF_WALL := 0.4                   ## siła reliefu przy samym stropie i bokach
const RELIEF_OPEN := 0.5                   ## jak RELIEF_WALL, na końcu pasa
const RELIEF_NICHE := 0.3                  ## jak RELIEF_WALL, przy ramie wnęki
const RELIEF_ROOM := 0.4                   ## jak RELIEF_WALL, wokół okna: najgłębsza szczelina sięga −2,38
const RELIEF_LAP := 0.45                   ## jak RELIEF_WALL, na linii powtórzenia: rzędy nie pasują do siebie, więc styk wygląda jak fuga między ławicami
const RELIEF_SIGN := 0.4                   ## jak RELIEF_WALL, pod napisem: na pełnym reliefie litery rozjeżdżały się w perspektywie i z boku nie dało się ich przeczytać
const ROOM_PAD := 0.15                     ## m: zapas wokół czoła pokoju (filtr mapy pasa)
const ROOM_FRAME := 0.4                    ## m: na tylu od ramy okna skała przechodzi z Z_NICHE na Z_ROOM
const FRAME_IN := 0.12                     ## m: tyle skała zachodzi pod ramę wnęki (ościeże 0,26 m, nadproże 0,38 m; w sztolni stojak 0,28 m od x0 + 0,02, stropnica 0,30 m)
const TONE := Vector3(0.97, 1.15, 1.36)    ## mnożnik albedo: ton i jasność płaskiej skały obok (pomiar w grze 2026-12-19)
const TONE_VAR := 0.09                     ## o tyle jaśnieje i ciemnieje skała wzdłuż tunelu, falami dłuższymi niż kadr: w tunelu 1.2 (360 m) ten sam wzór wraca co 32 m
const DECAL_Z := -2.6                      ## m: środek rzutu grafiti na skałę
const DECAL_PX := 446                      ## szerokość napisu w atlasie dekali silnika (`graffiti_tex`)
const PAINT_GAIN := {"g_patrol7": 3.8}     ## rozjaśnienie farby: czarny szablon ginął między cieniami spękań, więc na skale jest jasny jak żółte napisy
const DECAL_DEPTH := 1.5                   ## m: głębokość rzutu (−3,35…−1,85) — bez rekwizytów przy ścianie (plecy na −1,8)
const SEAM := 0.55                         ## m: pas ściemnienia przy stropie i bokach (jak `RockMat3D._back_seams`)
const RES := 5                             ## tekseli mapy pasa na kafel
const PAD := 2                             ## kolumn mapy pasa poza jego końcami
const NO_SKY := 100.0                      ## m: kanał A mapy obszaru, gdy nad skałą nie ma nieba (`sky_rows`)
const PATCH_MAX := 24                      ## kafli: największa łata gruntu, która przy skale z modeli zamienia się w skałę (`patches`)
const LOD := 0.09                          ## `lod_bias` modułów: w 4K rysuje się pierwszy poziom uproszczenia z importu (połowa trójkątów), w 1080p drugi. Na zrzutach
										   ## w skali 1:1 bez różnicy. Brzegi modułów są na tych poziomach całe (`test_rockskin.gd`).
const LOD_UP := 0.045                      ## jak LOD, rzędy od drugiego w górę (ponad 4 m od podłogi): o jeden poziom prostsze. W wysokiej hali 1.2 skała
										   ## zajmuje cały kadr i w 4K oszczędza to ok. 0,1 ms, a na zrzutach 4K i 1080p obraz jest ten sam.
const NEAR4: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

static var off := false                    ## testy headless (`tools/test_rockskin.gd`): płaskie ściany bez dopisku `--norockskin`
static var zones: Array[Rect2i] = []       ## kafle bieżącej mapy, które zmieniają się w czasie gry (`set_zones`): strefy wydobycia i zawały
static var digs: Array[Rect2i] = []        ## z tego same strefy wydobycia
static var backed: Array[Rect2i] = []      ## strefy wydobycia, za którymi biegnie skała z modeli (`behind_zone`)
static var _plan := {}                     ## dane i wyniki z ostatniego `prepare`: key, rows, front, crates, areas i segments (`Rockring3D`)
static var _meshes := {}                   ## nazwa modułu → Mesh
static var _cuts := {}                     ## nazwa modułu i otwory → ArrayMesh z wyciętą wnęką (powrót na mapę nie wycina jej drugi raz)
static var _paint := {}                    ## ścieżka napisu → zmniejszona tekstura
static var _shader: Shader

static func on() -> bool:
	return not off and not "--norockskin" in OS.get_cmdline_user_args() and ResourceLoader.exists(DIR + "rs_a0.glb")

## Miejsca, w których kafle zmieniają się w czasie gry: strefy wydobycia (`DIG_ZONES`) i zawały (`COLLAPSE`) jako [c0, r0, c1, r1, …]. Przed `cells`.
static func set_zones(dig: Array, fall: Array) -> void:
	_plan = {}
	digs = []
	for z: Array in dig:
		digs.append(_rect(z))
	zones = digs.duplicate()
	for z: Array in fall:
		zones.append(_rect(z))

static func _rect(z: Array) -> Rect2i:
	return Rect2i(int(z[0]), int(z[1]), int(z[2]) - int(z[0]) + 1, int(z[3]) - int(z[1]) + 1)

## Stan statyczny widoku dla siatki `rows`, od którego zależy wszystko poniżej i `Rockring3D`: miejsca zmienne w czasie gry (`set_zones`),
## warstwy skały (`build_level` ustawia je dopiero dla siebie), obszary, łaty gruntu (`patches`) i strefy ze skałą w tle. Po
## `Shell3D.set_niches` i `set_shells`. Drugi raz dla tych samych danych (wersja „po zawale”, powrót na mapę) zostaje gotowy plan.
static func prepare(rows: Array, front: Array, dig: Array, fall: Array) -> void:
	var key := hash([on(), rows, front, dig, fall, Shell3D.niche_cells, Shell3D.rock_rects, Shell3D.rail_trench, Timber3D.tower_skip])
	if _plan.get("key") == key:
		_plan["rows"] = rows
		_plan["front"] = front
		return
	Level3D.skin_rock = {}
	backed = []
	set_zones(dig, fall)
	if not on():
		return
	Shell3D.set_strata(rows)
	_plan = {"key": key, "rows": rows, "front": front, "crates": _crates(rows)}
	var list := areas(front, rows)
	_plan["areas"] = list
	for z in digs:
		if list.any(func(a: Dictionary) -> bool: return inside(a, z.position.x, z.position.y)):
			backed.append(z)
	Level3D.skin_rock = patches(rows, list)

## Czy `front` i `rows` to tablice z ostatniego `prepare` (te same, nie kopie) — wtedy wyniki są w `_plan`.
static func planned(front: Array, rows: Array) -> bool:
	return _plan.has("areas") and is_same(front, _plan["front"]) and is_same(rows, _plan["rows"])

## Obszary mapy (`areas`) policzone w `prepare`, a dla innych danych od nowa.
static func plan(front: Array, rows: Array) -> Array:
	return _plan["areas"] if planned(front, rows) else areas(front, rows)

static func in_zone(c: int, r: int) -> bool:
	for z in zones:
		if z.has_point(Vector2i(c, r)):
			return true
	return false

## Czy skała z modułów biegnie też za strefą wydobycia `z` (kafle) — wtedy wykop nie potrzebuje własnej płaskiej ściany tła.
static func behind_zone(z: Rect2i) -> bool:
	return on() and backed.has(z)

## Obszary skały z wpisów `FRONT` z `"skin": true`: {cells (komórka → true), c0, c1, r0 (wiersz nad najwyższą komórką), r1 (podłoga), tops, ph}.
## Wpisy z tą samą podłogą obok siebie to jeden obszar, w dowolnej kolejności na liście. Do wnętrza pasa dochodzi to, co z niego widać przez
## otwory w stropie: szyby i pomieszczenia wyżej, dopóki ich ściana tła jest skałą — na murze skała się kończy — i strefy wydobycia obok
## (`_join`). Obszar nie schodzi pod podłogę pasa (stopa skały jest w najniższym rzędzie modułów) ani nie wchodzi w sąsiedni pas.
## `tops` — najwyższa komórka każdej kolumny. `ph` — o tyle modułów przesunięty wzór: dwa pasy jeden nad drugim w tym samym kadrze nie mają
## tych samych brył w tych samych kolumnach. Wynik zależy od `Shell3D.set_strata`, `set_niches` i `set_shells` tej samej siatki.
static func areas(front: Array, rows: Array) -> Array:
	var list: Array = front.filter(func(e: Dictionary) -> bool: return bool(e.get("skin", false)))
	list.sort_custom(func(p: Dictionary, q: Dictionary) -> bool:
		return int(p["r1"]) < int(q["r1"]) or (int(p["r1"]) == int(q["r1"]) and int(p["c0"]) < int(q["c0"])))
	var crates := _crates(rows)
	var out: Array = []
	var taken := {}                                              # komórka → jej obszar
	for e: Dictionary in list:
		if out.is_empty() or int(out[-1]["r1"]) != int(e["r1"]) or int(out[-1]["c1"]) + 1 != int(e["c0"]):
			out.append({"cells": {}, "r1": int(e["r1"]), "ph": 2 * out.size()})
		var a: Dictionary = out[-1]
		a["c1"] = int(e["c1"])
		for c in range(int(e["c0"]), int(e["c1"]) + 1):
			for r in range(int(e["r0"]) + 1, int(e["r1"])):
				var k := Vector2i(c, r)
				if not Level3D.is_solid_ch(Level3D._ch(rows, c, r)) or crates.has(k):
					a["cells"][k] = true
					taken[k] = a
	for a: Dictionary in out:
		_spread(rows, a, taken)
	for z in digs:
		_join(rows, out, taken, z)
	for a: Dictionary in out:
		for k: Vector2i in (a["cells"] as Dictionary).keys():     # otwór w podłodze nad niższym obszarem: stopa skały z głazami wisiałaby nad szybem
			if k.y == int(a["r1"]) - 1 and taken.has(k + Vector2i.DOWN) and not in_zone(k.x, k.y + 1):
				a["cells"].erase(k)
				taken[k] = taken[k + Vector2i.DOWN]
				taken[k]["cells"][k] = true
	for a: Dictionary in out:
		var tops := {}
		for k: Vector2i in a["cells"]:
			tops[k.x] = mini(int(tops.get(k.x, k.y)), k.y)
		a["tops"] = tops
		a["c0"] = int(tops.keys().min())
		a["c1"] = int(tops.keys().max())
		a["r0"] = int(tops.values().min()) - 1
	return out

## Rozlanie obszaru `a` przez otwory stropu (`areas`). Pojedynczy wiersz skały pod murem odpada: z muru nad nim i podłogi pod nim zostałby sam brzeg.
static func _spread(rows: Array, a: Dictionary, taken: Dictionary) -> void:
	var cells: Dictionary = a["cells"]
	var more := {}
	var todo: Array = cells.keys()
	while not todo.is_empty():
		var k: Vector2i = todo.pop_back()
		for d: Vector2i in NEAR4:
			var n := k + d
			if taken.has(n) or n.y >= int(a["r1"]):
				continue
			if Shell3D.niche_cells.has(n) or (Shell3D.back_wall_at(rows, n.x, n.y) and Shell3D.back_rock(n.x, n.y)):
				more[n] = true
				taken[n] = a
				todo.append(n)
	for k: Vector2i in more:
		if more.has(k + Vector2i.UP) or more.has(k + Vector2i.DOWN) or cells.has(k + Vector2i.DOWN):
			cells[k] = true
		else:
			taken.erase(k)

## Strefa wydobycia `z` obok skały z modeli: ta sama ściana biegnie dalej za wykopem, jeżeli strefa leży cała w skale (tuż pod powierzchnią
## zostaje płaskie tło z `view3d.gd`). Dochodzi do obszaru, którego dotyka, a gdy jej dno jest niżej niż jego podłoga, tworzy własny —
## stopa skały ma leżeć na dnie wykopu.
static func _join(rows: Array, out: Array, taken: Dictionary, z: Rect2i) -> void:
	var more: Array[Vector2i] = []
	var near := false
	var host := {}
	for c in range(z.position.x, z.end.x):
		for r in range(z.position.y, z.end.y):
			var k := Vector2i(c, r)
			if taken.has(k) or Level3D.is_solid_ch(Level3D._ch(rows, c, r)):
				continue
			if not Shell3D.back_rock(c, r):
				return
			more.append(k)
			for d: Vector2i in NEAR4:
				if taken.has(k + d):
					near = true
					if int(taken[k + d]["r1"]) >= z.end.y:
						host = taken[k + d]
	if not near:
		return
	if host.is_empty():
		host = {"cells": {}, "r1": z.end.y, "ph": 2 * out.size()}
		out.append(host)
	for k in more:
		host["cells"][k] = true
		taken[k] = host

## Czy komórka leży w obszarze skały.
static func inside(a: Dictionary, c: int, r: int) -> bool:
	return (a["cells"] as Dictionary).has(Vector2i(c, r))

## Rząd modułów `n`, licząc od podłogi: x — rząd plików, y — o ile m wyżej niż wypalony, z — przesunięcie kolumn wzoru. Trzy rzędy sięgają
## 12,1 m; w wyższym szybie wracają drugi i trzeci, z innych kolumn, żeby ta sama bryła nie stała nad sobą.
static func tier(n: int) -> Vector3:
	if n < ROWS.size():
		return Vector3(float(n), 0.0, 0.0)
	return Vector3(float(1 + (n - 1) % 2), LAP * float((n - 1) / 2), float((n - 1) / 2))

## Pole rzędu `n` (m nad podłogą).
static func tier_span(n: int) -> Vector2:
	var t := tier(n)
	return ROWS[int(t.x)] + Vector2(t.y, t.y)

## Kafle ściany tła ze skałą z modułów (razem z kaflami skrzyń przy ścianie): `Level3D.build_level` nie stawia tu płyt (`set_skin`).
## Po `Shell3D.set_niches`, `set_strata` i `set_shells`.
static func cells(front: Array, rows: Array) -> Dictionary:
	var out := {}
	if not on():
		return out
	var crates := _crates(rows)
	for a: Dictionary in plan(front, rows):
		for k: Vector2i in a["cells"]:
			if Shell3D.back_wall_at(rows, k.x, k.y) or crates.has(k):
				out[k] = true
	return out

## Łaty gruntu w skale: kafle `#`, które `Shell3D.strata_rock` ma za wierzch gruntu, bo nad nimi jest szyb albo fundament (podłoga szybu
## wejściowego 1.1, strop pod studnią 1.2, ściana między salą a szybem 1.3). Przy skale z modeli brązowy prostokąt wyglądał jak dziura,
## więc grupa do PATCH_MAX kafli, która jej dotyka, też jest skałą. Większe grupy to prawdziwy grunt: rampa, skarpa, podłoga ceglanej galerii.
static func patches(rows: Array, list: Array) -> Dictionary:
	var out := {}
	var seen := {}
	for a: Dictionary in list:
		for k: Vector2i in a["cells"]:
			for d: Vector2i in NEAR4:
				if seen.has(k + d) or not _ground(rows, k + d):
					continue
				var group: Array[Vector2i] = [k + d]
				seen[k + d] = true
				var i := 0
				while i < group.size():
					for e: Vector2i in NEAR4:
						var n := group[i] + e
						if not seen.has(n) and _ground(rows, n):
							seen[n] = true
							group.append(n)
					i += 1
				if group.size() <= PATCH_MAX:
					for n in group:
						out[n] = true
	return out

## Kafel gruntu na mapie. Poza jej krawędzią `_ch` też zwraca `#`, więc bez granicy `patches` szukałoby w nieskończoność.
static func _ground(rows: Array, k: Vector2i) -> bool:
	if k.y < 0 or k.y >= rows.size() or k.x < 0 or k.x >= (rows[k.y] as String).length():
		return false
	return Level3D._ch(rows, k.x, k.y) == "#" and not Shell3D.rock_at(k.x, k.y)

## Kafle skrzyń z modelu: bryła dla fizyki, ale płytsza niż kafel — za nią widać ścianę tła.
static func _crates(rows: Array) -> Dictionary:
	if _plan.has("crates") and is_same(rows, _plan["rows"]):
		return _plan["crates"]
	var out := {}
	for g: Dictionary in Level3D.crate_blocks(rows):
		for c in range(int(g["c0"]), int(g["c1"]) + 1):
			for r in range(int(g["r0"]), int(g["r1"]) + 1):
				out[Vector2i(c, r)] = true
	return out

## Otwory wnęk w pasie (m, układ widoku 3D): obrys ramy zmniejszony o FRAME_IN — brzeg skały chowa się w ramie.
static func holes(a: Dictionary, niches: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for n: Dictionary in niches:
		if not inside(a, int(n["c0"]), int(n["r0"])) or not inside(a, int(n["c1"]), int(n["r1"])):
			continue
		var x0 := float(int(n["c0"])) * T + FRAME_IN
		var x1 := float(int(n["c1"]) + 1) * T - FRAME_IN
		var y0 := -float(int(n["r1"]) + 1) * T
		var y1 := -float(int(n["r0"])) * T - FRAME_IN
		if int(n["r1"]) + 1 == int(a["r1"]):
			y0 -= 1.0                                           # wnęka od podłogi: bez progu ze stopy skały
		out.append(Rect2(x0, y0, x1 - x0, y1 - y0))
	return out

## Czoła pokoi za oknami w pasie (m): pokój wystaje poza otwór, a płaskie płyty zasłaniały go z przodu — tu musi to zrobić skała.
static func rooms(a: Dictionary, niches: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for n: Dictionary in niches:
		var q := Niches3D.room_rect(n)
		if q.has_area() and inside(a, int(n["c0"]), int(n["r0"])) and inside(a, int(n["c1"]), int(n["r1"])):
			out.append(q.grow(ROOM_PAD))
	return out

## Pola napisów na skale (m): `Level3D.skin_decals` po `build_decals`.
static func signs() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for d: Array in Level3D.skin_decals:
		var xf: Transform3D = d[1]
		var s := Vector2(xf.basis.x.length(), xf.basis.y.length())
		out.append(Rect2(Vector2(xf.origin.x, xf.origin.y) - s * 0.5, s))
	return out

## Moduły skały pod węzłem `root` (po `Level3D.build_level` z `set_skin` i po `build_decals`: pod napisami relief jest płytszy).
static func build(root: Node3D, rows: Array, front: Array, niches: Array) -> void:
	if not on():
		return
	var crates := _crates(rows)
	var list := plan(front, rows)
	var rock := all_cells(list)
	var paint := signs()
	var cut: Array[Rect2] = []                                    # otwory wycinają się we wszystkich obszarach: moduły szybu sięgają za sąsiedni pas
	for a: Dictionary in list:
		cut.append_array(holes(a, niches))
	for j in list.size():
		await LoadSlice.breath()
		var a: Dictionary = list[j]
		var tex := ImageTexture.create_from_image(area_map(rows, a, crates, niches, rock, paint))
		var mx := float(int(a["c0"]) - PAD) * T
		var my := -float(int(a["r0"])) * T
		var rect := Vector4(mx, my, 1.0 / (float(int(a["c1"]) - int(a["c0"]) + 1 + 2 * PAD) * T), 1.0 / (float(int(a["r1"]) - int(a["r0"])) * T))
		var yf := -float(int(a["r1"])) * T
		var x0 := float(int(a["c0"])) * T - OPEN_OUT - OPEN_WOB
		var x1 := float(int(a["c1"]) + 1) * T + OPEN_OUT + OPEN_WOB
		var mats := {}
		for i in range(floori(x0 / MOD), floori(x1 / MOD) + 1):
			await LoadSlice.breath()
			var n := 0
			while tier_span(n).x < _height(a, float(i) * MOD, float(i + 1) * MOD) or n == 0:
				var t := tier(n)
				var key := String(COLS[posmod(i + int(a["ph"]) + int(t.z), COLS.size())]) + str(int(t.x))
				var at := Vector3(float(i) * MOD, yf + t.y, Z_OFS)
				n += 1
				var mesh := module_mesh(key) if _used(a, Rect2(at.x, yf + tier_span(n - 1).x, MOD, tier_span(n - 1).y - tier_span(n - 1).x)) else null
				if mesh == null:
					continue
				if not cut.is_empty():
					mesh = _cut(key, mesh, at, cut)
				if not mats.has(key):
					mats[key] = _material(key, tex, rect)
				var mi := MeshInstance3D.new()
				mi.name = "RockSkin_%d_%d_%d" % [j, i, n - 1]             # obszar, kolumna i rząd (`tier`) modułu
				mi.mesh = mesh
				mi.material_override = mats[key]
				mi.position = at
				mi.lod_bias = LOD if n == 1 else LOD_UP              # `n` wskazuje już następny rząd
				root.add_child(mi)

## Czy w polu modułu `q` (m, układ widoku 3D) albo tuż obok leży jakaś komórka obszaru: nad pomieszczeniem bywa lita skała, a wyżej drugie.
static func _used(a: Dictionary, q: Rect2) -> bool:
	var g := q.grow(OPEN_OUT + OPEN_WOB)
	for c in range(floori(g.position.x / T), floori(g.end.x / T) + 1):
		for r in range(floori(-g.end.y / T), floori(-g.position.y / T) + 1):
			if inside(a, c, r):
				return true
	return false

## Grafiti na skale: miejsca i losowanie jak na płaskiej ścianie (`Decal3D.build_decals` przed skałą zapisuje je w `skin_decals`).
static func build_graffiti(root: Node3D) -> void:
	for d: Array in Level3D.skin_decals:
		await LoadSlice.breath()                                # pierwszy raz na uruchomienie: napis z karty, rozpakowany i zmniejszony
		var n := _graffiti(String(d[0]), d[1])
		root.add_child(n)
		d.append(n)                                             # dla zmiany języka (`relocalize`)

## Napis ze ściany tła rzutowany na relief (`xf`: kwadrat o boku 1 m z `Decal3D.build_decals`).
static func _graffiti(nm: String, xf: Transform3D) -> Decal:
	var d := Decal.new()
	d.name = "RockSkinDecal_" + nm
	d.texture_albedo = graffiti_tex(nm)
	d.size = Vector3(xf.basis.x.length(), DECAL_DEPTH, xf.basis.y.length())
	d.upper_fade = Decal3D.DECAL_FADE
	d.lower_fade = Decal3D.DECAL_FADE
	d.normal_fade = 0.1                                          # na bokach brył farba słabnie, ale litery zostają całe
	d.basis = Basis(Vector3.BACK, atan2(xf.basis.y.y, xf.basis.y.x) - PI * 0.5) * Basis(Vector3.RIGHT, PI * 0.5)   # rzut −Y dekala → −Z świata
	if xf.basis.determinant() < 0.0:                             # znak odbity na ścianie (strzałka w lewo) odbija się też na skale
		d.basis = d.basis * Basis.from_scale(Vector3(-1.0, 1.0, 1.0))
	d.position = Vector3(xf.origin.x, xf.origin.y, DECAL_Z)
	return d

## Napis zmniejszony do DECAL_PX. Silnik trzyma tekstury wszystkich węzłów `Decal` w jednym atlasie RGBA8 o bokach 2^n, więc napisy 1024 px
## z `art/world3d/decals` powiększały go o 40 MB w 1.1 i 80 MB w 1.3. Podczas wczytywania są w nim naraz napisy i 167 tekstur efektów (ślady kul,
## krew): komplet 13 napisów mieści się obok nich w 4096 × 2048 px, czyli w atlasie takim jak bez skały, dopiero przy 446 px. Przy 480 px atlas
## podwajał się w 1.2 i 1.3 (+43 MB). Na ścianie to nadal prawie 1 teksel na piksel kadru 4K.
static func graffiti_tex(nm: String) -> Texture2D:
	var path := Decal3D.decal_path(nm)
	if not _paint.has(path):
		var src := load(path) as Texture2D
		var img := src.get_image() if src != null else null
		if img == null or img.is_empty():
			return src
		if img.is_compressed():
			img.decompress()
		img.resize(DECAL_PX, roundi(float(DECAL_PX) * float(img.get_height()) / float(img.get_width())), Image.INTERPOLATE_LANCZOS)
		if PAINT_GAIN.has(nm):
			img.adjust_bcs(PAINT_GAIN[nm], 1.0, 0.0)               # bez barwy: wzmocniony błąd kompresji dawał zielone plamy
		img.generate_mipmaps()
		var tex := ImageTexture.create_from_image(img)
		tex.resource_name = path.get_file()
		_paint[path] = tex
	return _paint[path]

## Zmiana języka w czasie gry: napisy na skale po polsku albo po angielsku (jak `Decal3D.relocalize_decals` na płaskich ścianach).
static func relocalize() -> void:
	for d: Array in Level3D.skin_decals:
		if d.size() > 2 and is_instance_valid(d[2]):
			(d[2] as Decal).texture_albedo = graffiti_tex(String(d[0]))

## Wysokość obszaru (m od podłogi) w najwyższej kolumnie odcinka x0–x1; poza obszarem liczy się jego skrajna kolumna.
static func _height(a: Dictionary, x0: float, x1: float) -> float:
	var h := 0
	for c in range(clampi(floori(x0 / T), int(a["c0"]), int(a["c1"])), clampi(floori(x1 / T), int(a["c0"]), int(a["c1"])) + 1):
		h = maxi(h, int(a["r1"]) - int((a["tops"] as Dictionary).get(c, a["r1"])))
	return float(h) * T

## Rodzaj komórki dla mapy obszaru: 0 — wnętrze (skała z modułów), 1 — bryła (strop, bok), 2 — ściana tła poza obszarem.
static func _kind(rows: Array, a: Dictionary, crates: Dictionary, c: int, r: int) -> int:
	if inside(a, c, r):
		return 0
	return 1 if Level3D.is_solid_ch(Level3D._ch(rows, c, r)) and not crates.has(Vector2i(c, r)) else 2

## Odległość (m) punktu p od prostokąta (0 w środku).
static func _dist(p: Vector2, q: Rect2) -> float:
	return Vector2(maxf(maxf(q.position.x - p.x, p.x - q.end.x), 0.0), maxf(maxf(q.position.y - p.y, p.y - q.end.y), 0.0)).length()

## Komórki wszystkich obszarów razem.
static func all_cells(list: Array) -> Dictionary:
	var out := {}
	for a: Dictionary in list:
		out.merge(a["cells"])
	return out

## Mapa obszaru dla shadera wierzchołków (RES tekseli na kafel, wiersze od r0 do podłogi): R — z powierzchni średniej (m, świat),
## G — siła reliefu, B — ściemnienie przy stropie i bokach. `rock` — komórki wszystkich obszarów (`all_cells`): na styku z drugim obszarem
## nie ma płyt, więc skała szybciej schodzi za sąsiednią i traci relief — inaczej jej stopa wisiała nad niższą podłogą sąsiada jak półka.
## `paint` — pola napisów (`signs`). A — o ile m niżej niż górny brzeg mapy skała się kończy (`sky_rows`).
static func area_map(rows: Array, a: Dictionary, crates: Dictionary, niches: Array, rock: Dictionary, paint: Array[Rect2]) -> Image:
	var cut := holes(a, niches)
	var behind := rooms(a, niches)
	var frames := cut + behind
	var c0 := int(a["c0"]) - PAD
	var r0 := int(a["r0"])
	var r1 := int(a["r1"])
	var nc := int(a["c1"]) - int(a["c0"]) + 1 + 2 * PAD
	var nr := r1 - r0
	var zm := Z_OFS + Z_REF
	var img := Image.create_empty(nc * RES, nr * RES, false, Image.FORMAT_RGBAF)
	var lim := PackedFloat32Array()                              # A każdej kolumny
	for k in sky_rows(rows, a, crates, rock):
		lim.append(NO_SKY if k < 0 else float(r0 - k - 1) * T)
	for c in nc:
		img.fill_rect(Rect2i(c * RES, 0, RES, nr * RES), Color(Z_WALL, RELIEF_WALL, 1.0, lim[c]))   # w głębi bryły: tak jak przy jej brzegu
	var wide := nc + 2
	var kinds := PackedByteArray()
	kinds.resize(wide * (nr + 2))
	for r in nr + 2:
		for c in wide:
			kinds[r * wide + c] = _kind(rows, a, crates, c0 + c - 1, r0 + r - 1)
	var close := PackedByteArray()                               # 1 — wnętrze i komórki tuż obok niego
	close.resize(kinds.size())
	for r in range(1, nr + 1):
		for c in range(1, nc + 1):
			if kinds[r * wide + c] == 0:
				for dr in [-wide, 0, wide]:
					for dc in [-1, 0, 1]:
						close[r * wide + c + dr + dc] = 1
	var laps := PackedFloat32Array()                             # linie, na których wzór się powtarza (m, układ widoku 3D)
	var lap := ROWS[-1].y
	while lap < float(nr) * T:
		laps.append(lap - float(r1) * T)
		lap += LAP
	var step := T / float(RES)
	for r in nr:
		for c in nc:
			var kind := kinds[(r + 1) * wide + c + 1]
			var meet := kind == 2 and rock.has(Vector2i(c0 + c, r0 + r))
			if close[(r + 1) * wide + c + 1] == 0:                 # z dala od wnętrza
				if kind == 2:
					img.fill_rect(Rect2i(c * RES, r * RES, RES, RES), Color(Z_OPEN - OPEN_DROP - OPEN_DEEP, 0.0 if meet else RELIEF_OPEN, 0.0, lim[c]))
				continue
			var wob := OPEN_WOB if kind == 2 and _ragged(c0 + c, r0 + r) else 0.0   # styk wędruje tylko na płaską skałę: na mur skała nie włazi
			var near: Array[Array] = [[], [], []]                 # prostokąty sąsiadów wg rodzaju (m, układ widoku 3D)
			for dr in [-1, 0, 1]:
				for dc in [-1, 0, 1]:
					var k := kinds[(r + 1 + dr) * wide + c + 1 + dc]
					if k == kind or (k == 1 and r0 + r + dr >= r1):   # podłoga: stopa skały i urobek są w modułach
						continue
					near[k].append(Rect2(float(c0 + c + dc) * T, -float(r0 + r + dr + 1) * T, T, T))
					if k == 2 and _ragged(c0 + c + dc, r0 + r + dr):
						wob = OPEN_WOB
			if meet:
				wob = MEET_WOB
			var here := Rect2(float(c0 + c) * T, -float(r0 + r + 1) * T, T, T)
			var edge := not near[1].is_empty() or not near[2].is_empty()
			for q: Rect2 in frames:
				edge = edge or q.intersects(here.grow(IN_NICHE))
			for y in laps:
				edge = edge or (y > here.position.y - IN_LAP and y < here.end.y + IN_LAP)
			var read: Array[Rect2] = []
			for q in paint:
				if q.intersects(here.grow(IN_SIGN)):
					read.append(q)
			edge = edge or not read.is_empty()
			if kind == 0 and not edge:                             # większość pola: pełny relief
				img.fill_rect(Rect2i(c * RES, r * RES, RES, RES), Color(zm, 1.0, 0.0, lim[c]))
				continue
			for j in RES:
				for i in RES:
					var p := Vector2(here.position.x + (float(i) + 0.5) * step, here.end.y - (float(j) + 0.5) * step)
					var d: Array[float] = [INF, INF, INF]
					d[kind] = 0.0
					for k in 3:
						for q: Rect2 in near[k]:
							d[k] = minf(d[k], _dist(p, q))
					var dn := INF
					for q in cut:
						dn = minf(dn, _dist(p, q))
					var dl := INF
					for y in laps:
						dl = minf(dl, absf(p.y - y))
					var s_wall := smoothstep(0.0, IN_WALL, d[1])
					var s_open := smoothstep(0.0, IN_OPEN, d[2])
					var z := zm
					var g := 1.0
					var tot := 2.0 - s_wall - s_open
					if tot > 0.0001:
						var at := p.x + p.y                            # wędrówka styku tak samo wzdłuż boku i wzdłuż stropu
						var out := d[0] - wob * (0.7 * Liquid3D._vn1(at * 0.8, float(c0)) + 0.3 * Liquid3D._vn1(at * 2.6, float(c0) + 5.0))
						var zo := Z_OPEN - OPEN_DROP * clampf(out / OPEN_OUT, 0.0, 1.0) - OPEN_DEEP * clampf(out / OPEN_OUT - 1.0, 0.0, 1.0)
						var s := s_wall * s_open
						z = lerpf((Z_WALL * (1.0 - s_wall) + zo * (1.0 - s_open)) / tot, zm, s)
						g = lerpf((RELIEF_WALL * (1.0 - s_wall) + RELIEF_OPEN * (1.0 - s_open)) / tot, 1.0, s)
						if meet:
							g *= 1.0 - clampf(out / OPEN_OUT, 0.0, 1.0)
					g = minf(g, lerpf(RELIEF_LAP, 1.0, smoothstep(0.0, IN_LAP, dl)))
					for q: Rect2 in read:
						g = minf(g, lerpf(RELIEF_SIGN, 1.0, smoothstep(0.0, IN_SIGN, _dist(p, q))))
					var s_niche := smoothstep(0.0, IN_NICHE, dn)        # na końcu: przy ramie wnęki skała zawsze leży w jej grubości
					var zn := Z_NICHE
					var gn := RELIEF_NICHE
					for q in behind:                                  # a wokół okna przed czołem pokoju
						var s_room := smoothstep(0.0, IN_NICHE, _dist(p, q))
						if s_room < 1.0:
							var s_frame := smoothstep(0.0, ROOM_FRAME, dn)
							zn = lerpf(Z_NICHE, Z_ROOM, s_frame)
							gn = lerpf(RELIEF_NICHE, RELIEF_ROOM, s_frame)
							s_niche = minf(s_niche, s_room)
					img.set_pixel(c * RES + i, r * RES + j, Color(lerpf(zn, z, s_niche), lerpf(gn, g, s_niche), 1.0 - smoothstep(0.0, SEAM, d[1]), lim[c]))
	img.convert(Image.FORMAT_RGBAH)                              # 16 bitów filtruje każda karta, 32 bity — nie każda
	return img

## Wiersz nieba nad skałą w każdej kolumnie mapy obszaru (od c0 − PAD do c1 + PAD), −1 — nad skałą jest strop albo ściana. Moduł ma 4 m, więc
## w szybie pod gołym niebem wystawał ponad grunt jak mur za drzewami, także po bokach szybu (1.7.931, gdy skała zastąpiła cegłę u góry szybów).
## W kolumnie szybu: pierwsza pusta komórka nad jego najwyższą; obok szybu: nad gruntem, w dół albo w górę od tej wysokości.
static func sky_rows(rows: Array, a: Dictionary, crates: Dictionary, rock: Dictionary) -> PackedInt32Array:
	var tops: Dictionary = a["tops"]
	var empty := func(c: int, r: int) -> bool:
		var k := Vector2i(c, r)
		return not rock.has(k) and not crates.has(k) and not Level3D.is_solid_ch(Level3D._ch(rows, c, r)) and not Shell3D.niche_cells.has(k) \
			and not in_zone(c, r) and not Shell3D.back_wall_at(rows, c, r)
	var out := PackedInt32Array()
	for c in range(int(a["c0"]) - PAD, int(a["c1"]) + PAD + 1):
		var r := int(tops.get(clampi(c, int(a["c0"]), int(a["c1"])), int(a["r0"]) + 1))
		while r < int(a["r1"]) and empty.call(c, r):              # obok szybu grunt bywa niżej niż jego wylot
			r += 1
		while r >= 0 and not empty.call(c, r):
			r -= 1
		out.append(r)
	return out

## Czy na ścianę tła poza obszarem skała z modeli może wejść postrzępionym brzegiem: płaska skała i tło strefy kopania; mur zostaje z prostym stykiem.
static func _ragged(c: int, r: int) -> bool:
	return Shell3D.back_rock(c, r) or in_zone(c, r)

static func module_mesh(key: String) -> Mesh:
	if not _meshes.has(key):
		var path := DIR + "rs_%s.glb" % key
		var mesh: Mesh = null
		if ResourceLoader.exists(path):
			var inst := (load(path) as PackedScene).instantiate()
			var found := inst.find_children("*", "MeshInstance3D", true, false)
			if not found.is_empty():
				mesh = (found[0] as MeshInstance3D).mesh
			inst.free()
		if mesh == null:
			push_warning("Rockskin3D: brak modułu " + path)
		_meshes[key] = mesh
	return _meshes[key]

## Moduł `key` w miejscu `at` z otworami wnęk: trójkąty przycięte do krawędzi otworu (prostokąt w xy). Moduł bez otworów wraca bez zmian
## (z LOD-ami z importu); przycięty ma jedną siatkę, z pierwszego poziomu uproszczenia — tego samego, który w 4K mają moduły obok (`LOD`).
static func _cut(key: String, mesh: Mesh, at: Vector3, cut: Array[Rect2]) -> Mesh:
	var bb := mesh.get_aabb()
	var here: Array[Rect2] = []
	for q in cut:
		if q.intersects(Rect2(at.x + bb.position.x, at.y + bb.position.y, bb.size.x, bb.size.y)):
			here.append(Rect2(q.position - Vector2(at.x, at.y), q.size))
	if here.is_empty():
		return mesh
	var id := key + str(here)
	if _cuts.has(id):
		return _cuts[id]
	var src := ImporterMesh.from_mesh(mesh)                      # tylko stąd skrypt dostaje poziomy uproszczenia
	var arr := src.get_surface_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = src.get_surface_lod_indices(0, 0) if src.get_surface_lod_count(0) > 0 else arr[Mesh.ARRAY_INDEX]
	var out := PackedInt32Array()
	var side := PackedInt32Array()                               # wierzchołek → za którymi krawędziami leży, po 4 bity na otwór
	side.resize(v.size())
	for h in here.size():
		var lo := here[h].position
		var hi := here[h].end
		for i in side.size():
			var p := v[i]
			side[i] |= ((1 if p.x <= lo.x else 0) | (2 if p.x >= hi.x else 0) | (4 if p.y <= lo.y else 0) | (8 if p.y >= hi.y else 0)) << (4 * h)
	for t in range(0, idx.size(), 3):
		var ia := idx[t]
		var ib := idx[t + 1]
		var ic := idx[t + 2]
		var both := side[ia] & side[ib] & side[ic]
		var any := side[ia] | side[ib] | side[ic]
		var clear := true                                           # cały za jedną z krawędzi każdego otworu: zostaje bez zmian
		var gone := false                                           # cały w którymś otworze: znika
		for h in here.size():
			clear = clear and (both >> (4 * h)) & 15 != 0
			gone = gone or (any >> (4 * h)) & 15 == 0
		if gone:
			continue
		if clear:
			out.append(ia)
			out.append(ib)
			out.append(ic)
			continue
		var polys: Array[PackedInt32Array] = [PackedInt32Array([ia, ib, ic])]
		for q in here:
			var kept: Array[PackedInt32Array] = []
			for poly in polys:
				var rest := poly
				for e in 4:                                         # część za krawędzią `e` zostaje, reszta idzie do następnej; w otworze znika
					var away := PackedInt32Array()
					var near := PackedInt32Array()
					for i in rest.size():
						var i0 := rest[i]
						var i1 := rest[(i + 1) % rest.size()]
						var d0 := _beyond(v[i0], q, e)
						var d1 := _beyond(v[i1], q, e)
						if d0 >= 0.0:
							away.append(i0)
						if d0 <= 0.0:
							near.append(i0)
						if d0 * d1 < 0.0:
							var k := d0 / (d0 - d1)
							v.append(v[i0].lerp(v[i1], k))
							n.append(n[i0].lerp(n[i1], k).normalized())
							uv.append(uv[i0].lerp(uv[i1], k))
							away.append(v.size() - 1)
							near.append(v.size() - 1)
					if away.size() >= 3:
						kept.append(away)
					rest = near
					if rest.size() < 3:
						break
			polys = kept
		for poly in polys:
			for i in range(1, poly.size() - 1):
				out.append(poly[0])
				out.append(poly[i])
				out.append(poly[i + 1])
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = out
	arr[Mesh.ARRAY_TANGENT] = null                              # shader ma normalne w przestrzeni obiektu
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_cuts[id] = am
	return am

## Odległość punktu na zewnątrz od krawędzi `e` prostokąta (0 lewa, 1 prawa, 2 dolna, 3 górna); ujemna — po stronie otworu.
static func _beyond(p: Vector3, q: Rect2, e: int) -> float:
	match e:
		0: return q.position.x - p.x
		1: return p.x - q.end.x
		2: return q.position.y - p.y
	return p.y - q.end.y

static func _material(key: String, area: Texture2D, rect: Vector4) -> ShaderMaterial:
	if _shader == null:
		_shader = PipeWarm.shader(SHADER)
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("alb_tex", load(DIR + "rs_%s_albedo.jpg" % key))
	m.set_shader_parameter("osn_tex", load(DIR + "rs_%s_osn.png" % key))
	m.set_shader_parameter("orm_tex", load(DIR + "rs_%s_orm.jpg" % key))
	m.set_shader_parameter("area_tex", area)
	m.set_shader_parameter("area_rect", rect)
	m.set_shader_parameter("z_ofs", Z_OFS)
	m.set_shader_parameter("z_ref", Z_REF)
	m.set_shader_parameter("tone", TONE)
	m.set_shader_parameter("tone_var", TONE_VAR)
	return m

const SHADER := """
shader_type spatial;
// diffuse_burley jak reszta skały podziemi (`Level3D.ROCK_SHADER`)
render_mode cull_back, diffuse_burley;
// Tekstury wypalone do UV modułu (`tools/rockskin/rock_bake.py`): trzy odczyty na piksel zamiast dwunastu w skale triplanarnej.
uniform sampler2D alb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D osn_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // normalna w przestrzeni obiektu (RGB = n * 0,5 + 0,5)
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // R — AO, G — szorstkość, B — wilgoć (już w G i albedo)
uniform sampler2D area_tex : filter_linear, repeat_disable;                     // `Rockskin3D.area_map`
uniform vec4 area_rect;           // lewy i górny brzeg mapy pasa (m), 1 / szerokość, 1 / wysokość
uniform float z_ofs = -2.72;
uniform float z_ref = -0.05;
uniform vec3 tone = vec3(1.0);    // `Rockskin3D.TONE`
uniform float tone_var = 0.0;     // `Rockskin3D.TONE_VAR`
uniform float ao_light = 0.25;
uniform float seam_k = 0.55;      // jak `ROCK_SHADER`
varying vec3 v_tone;
varying vec3 v_def;               // xy — nachylenie dodane przez dociągnięcie do krawędzi, z — siła reliefu
varying float v_seam;

vec4 area(vec2 p) { return textureLod(area_tex, (p - area_rect.xy) * vec2(area_rect.z, -area_rect.w), 0.0); }

// normalna po przekształceniu z' = F(x, y) + w * z: kofaktor jakobianu
vec3 bent(vec3 n, vec3 def) { return normalize(vec3(def.z * n.xy - def.xy * n.z, n.z)); }

void vertex() {
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy;
	float rel = VERTEX.z - z_ref;
	const float D = 0.13;
	// pod gołym niebem skała kończy się na linii gruntu (`sky_rows`): wyższe wierzchołki schodzą na nią, nierówno, do 7 cm nad nią
	float over = p.y - area_rect.y - area(p).a - 0.035 * (1.0 + sin(p.x * 5.3) * sin(p.x * 2.1 + 0.7));
	if (over > 0.0) { VERTEX.y -= over; p.y -= over; }
	vec4 a = area(p);
	vec4 ax = area(p + vec2(D, 0.0)) - area(p - vec2(D, 0.0));
	vec4 ay = area(p + vec2(0.0, D)) - area(p - vec2(0.0, D));
	v_def = vec3(vec2(ax.r + ax.g * rel, ay.r + ay.g * rel) / (2.0 * D), a.g);
	v_seam = a.b;
	float w = 0.6 * sin(0.083 * p.x + 1.9 * sin(0.031 * p.x)) + 0.4 * sin(0.27 * p.x + 0.23 * p.y + 1.3);   // fale ok. 76 i 23 m
	v_tone = tone * (1.0 + tone_var * w * vec3(1.25, 1.0, 0.7));   // jaśniejsza skała jest też cieplejsza
	VERTEX.z = a.r - z_ofs + a.g * rel;
	NORMAL = bent(NORMAL, v_def);
}

void fragment() {
	vec3 n = bent(texture(osn_tex, UV).rgb * 2.0 - 1.0, v_def);
	vec3 o = texture(orm_tex, UV).rgb;
	ALBEDO = texture(alb_tex, UV).rgb * v_tone * (1.0 - seam_k * v_seam);
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * n, 0.0)).xyz);
	ROUGHNESS = o.g;
	AO = o.r * (1.0 - 0.7 * v_seam);
	AO_LIGHT_AFFECT = ao_light;
}
"""
