extends RefCounted
## Strop, boki, podłoga i krawędź przekroju podziemi z modeli — razem z `Rockskin3D` (wyjątek R0 w `GDD.md` §23.3), od 1.7.929 na stałe.
## Obrys wnętrza w pasach `FRONT` z kluczem `"skin": true` dostaje pasy z `tools/rockskin/` (`rock_gen.py --kind`): odłupana warga
## przekroju, strop i boki z uskokami, podłoga z płyt skalnych i ubitego miału. Dev `--noring`: sama ściana tła, jak w 1.7.900 (A/B).
## Tylko widok: kolizja, wzrok wrogów i nawigacja idą z siatki mapy. Skała wyłącznie się cofa, więc nic nie wchodzi w otwór ani przed przekrój.
##
## Pas ma x wzdłuż obrysu, y = 0 na linii kafla i z świata. Obrys czytany z mapy biegnie ze skałą zawsze po lewej (lewy bok w górę, strop w prawo,
## prawy bok w dół), więc boki to ten sam pas obrócony, bez odbić lustrzanych. Wzór idzie przez narożnik bez przerwy: oba ramiona kończą się tym
## samym przekrojem, a shader wierzchołków ścina je do przekątnej (wewnętrzny narożnik wydłuża, zewnętrzny skraca). Wolny koniec pasa schodzi
## do linii kafla i postrzępiony nachodzi na sąsiedni płaski kafel. Kafle pod pasem są przycięte (`boxes` → `Level3D.set_skin`).
## Przy krawędzi szybu i włazu (narożnik zewnętrzny podłogi z bokiem, 1.7.938) pas dochodzi do RIM od krawędzi i gaśnie do linii kafla (BUTT),
## jak posadzka przy otworze (`Floor3D.LIP`): kafel narożny zostawał płaski i przecinał podłogę prostym szwem. Betonowe szyby nad obszarem
## (`shaft_cells`, 1.3) dostają pasy boków aż pod wylot, mur w ich tle zostaje; końce pomostów opartych o pas leżą na spłyconym pasie (`decks`).
##
## GLB modułu ma dwie siatki: `skin` (odłupane powierzchnie, trzy wypalone tekstury) i `cap` (nietknięta płaszczyzna przekroju). `cap` ma materiał
## sąsiednich kafli (projekcja w świecie), więc na złączu nie ma szwu. W środku odcinka jest to siatka z pliku, a przy końcach przycięta i złożona
## w siatki po CHUNK m: jedna na całą mapę rysowała się cała w każdym kadrze i w każdym cieniu (1.2: do 0,3 ms, z pięcioma flarami 0,56 ms).

const Level3D := preload("res://scripts/level3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const LoadSlice := preload("res://scripts/load_slice.gd")
const T := Level3D.T
const DIR := Rockskin3D.DIR
const COLS := Rockskin3D.COLS
const MOD := Rockskin3D.MOD

enum Side { ROOF, LEFT, RIGHT, FLOOR }     ## strona otwartej komórki: strop, bryła z lewej, bryła z prawej, podłoga
enum End { FREE, INNER, OUTER, THROUGH, BUTT }   ## koniec odcinka: postrzępiony na płaskim kaflu, narożnik wewnętrzny / zewnętrzny, wpuszczony w sąsiednią skałę, dosunięty do ściany albo (RIM od niej) do krawędzi szybu i włazu

const STRIPS := {"R": ["roof", "floor"], "C": ["croof", "cfloor"], "T": ["", "cfloor"]}   ## materiał kafla → pas stropu i boków, pas podłogi; "T" — beton peronu przy torze
const CUT := {"roof": 0.82, "floor": 0.27, "croof": 0.82, "cfloor": 0.27}   ## m: tyle kafla znika pod pasem (głębiej niż najgłębszy wyłom)
const CAP_OVER := 1.12                     ## tyle razy głębiej sięga `cap` modułu: zakład na kaflu, bo jego brzeg nie jest równy
const CAP_STEP := 0.12                     ## m: bok trójkąta `cap` — między wierzchołkami jego brzeg idzie prosto, więc stopień zejścia zostaje za nim tyle w tyle
const MITRE := 2.0                         ## m: od tylu od narożnika pas zaczyna się ścinać (na krótkim odcinku najwyżej połowa długości)
const TAPER := 1.3                         ## m: najdalej na tym odcinku wolny koniec schodzi do linii kafla
const STEPS := [Vector2(0.0, 0.0), Vector2(0.07, 0.20), Vector2(0.34, 0.27), Vector2(0.46, 0.58), Vector2(0.80, 0.66), Vector2(0.92, 1.0)]
										   ## zejście łamanymi stopniami: (m od końca, część głębokości) — gładka krzywa wyglądała jak fala
const PHASE := [0.7, 2.1]
const RAG := 0.75                          ## m: najdalej tyle postrzępiony koniec nachodzi na sąsiedni kafel
const THROUGH := 0.95                      ## m: o tyle pas wchodzi w skałę sąsiedniego pasa w narożniku podłogi ze ścianą
const SEAM_OVER := 0.01                    ## m: zakład w narożniku (trójkąty na linii cięcia różnią się o parę mm)
const FLAP_Z := Vector2(0.004, 0.006)      ## m: zejście wolnego końca leży tyle nad kaflem (x), a postrzępiony brzeg za końcem (y) wyżej: dwa wolne końce
										   ## na jednej linii (1.3, szyb 38–43, prawy bok w kolumnie 43, wiersze 29/30: beton szybu i skała tunelu) migotały w zakładzie
const CHUNK := 16.0                        ## m: bok pola, z którego przycięte `cap` trafiają do jednej siatki
const RIM := 0.08                          ## m: przy krawędzi szybu i włazu tyle kafla narożnego zostaje w pełnej wysokości (jak `Floor3D.LIP`): pas gaśnie
										   ## tu do linii kafla (BUTT), z boku nie widać wycięcia, a krata włazu opiera się na pełnym brzegu
const LOD_CROOF := 0.14                    ## jak `Rockskin3D.LOD`: drugi poziom uproszczenia betonowego stropu gubi brzegi wyłomów, więc gra nie może po niego sięgnąć
const TRACK_DZ := Level3D.TRENCH_Z0 - Level3D.DEPTH_FRONT   ## m: pas peronu ("T") leży tyle głębiej — skruszona krawędź wypada na brzegu koryta
const WALK := 0.5                          ## część głębokości, która zostaje w pasie, po którym idą postacie na peronie: bez tego stopa wisiała miejscami ponad 5 cm nad wyłomem
const WALK_Z := Vector4(0.50, 0.66, 0.98, 1.06)   ## m (układ pasa): tam zaczyna się i kończy spłycenie WALK; sama krawędź (z 1,1) zostaje pełna
const DECK_FLAT := 0.08                    ## część głębokości pasa boku pod końcem pomostu (`decks`): pokład wisiał do 38 cm od wyłomu, teraz ok. 3 cm
const DECK_HH := 0.16                      ## m: pół grubości najgrubszego pokładu (`Level3D.DECK_H` "=" · T / 2 = 0,157)
const DECK_X := Vector2(0.05, 0.35)        ## m za DECK_HH wzdłuż pasa: pełne spłycenie, koniec przejścia
const DECK_Z := Vector2(0.05, 0.30)        ## m za pół głębokością pokładu (`Level3D.deck_half`) w głąb: pełne spłycenie, koniec (warga przekroju zostaje)
const PLATE_IN := 0.3                      ## m: o tyle płyta muru w tle szybu (`plates`) zachodzi pod przycięty kafel boku (beton cofa się tu najwyżej o 0,24 m)
## Mnożnik albedo: ton sąsiednich płaskich kafli, zmierzony na zrzutach bez światła (skała przekroju 0,151; jej ton to `Rockskin3D.TONE` / 0,66).
const TONE := {"roof": Vector3(1.40, 1.65, 1.96), "floor": Vector3(1.27, 1.50, 1.77), "croof": Vector3.ONE, "cfloor": Vector3.ONE, "track": Vector3.ONE, "slabfloor": Vector3.ONE}

static var _parts := {}                    ## "roof_a" → {"skin": Mesh, "cap": Mesh i jego tablice "v", "n", "i"}
static var _shaders := {}
static var _made := {}                     ## materiał kafla → czy są na dysku moduły jego pasów
static var no_shafts := "--noshafts" in OS.get_cmdline_user_args()   ## dev i test: boki betonowych szybów płaskie, jak do 1.7.937 (`shaft_cells`)

static func on() -> bool:
	return Rockskin3D.on() and not "--noring" in OS.get_cmdline_user_args() and ResourceLoader.exists(DIR + "rs_roof_a.glb")

# ---------------------------------------------------------------- obrys z siatki mapy

static func _open(rows: Array, crates: Dictionary, c: int, r: int) -> bool:
	return not Level3D.is_solid_ch(Level3D._ch(rows, c, r)) or crates.has(Vector2i(c, r))

## Kafel bryły za krawędzią `e` (x, y — otwarta komórka, z — `Side`).
static func solid_of(e: Vector3i) -> Vector2i:
	match e.z:
		Side.ROOF: return Vector2i(e.x, e.y - 1)
		Side.LEFT: return Vector2i(e.x - 1, e.y)
		Side.RIGHT: return Vector2i(e.x + 1, e.y)
	return Vector2i(e.x, e.y + 1)

## Materiał kafla, który może dostać pas: "R" skała przekroju i płyty nawisu, "C" beton, "T" beton peronu nad torem, "" — zostaje płaski
## (grunt, ciecz, budynek 3D).
static func _mat(rows: Array, k: Vector2i) -> String:
	if Shell3D.bld_cells.has(k):
		return ""
	var ch := Level3D._ch(rows, k.x, k.y)
	var m := ""
	if ch == "#" and Shell3D.rock_at(k.x, k.y):
		m = "R"
	elif ch == "C" and not Level3D.is_roof_cell(rows, k.x, k.y):
		m = "C"
	if Shell3D.in_trench(k.x, k.y):
		m = "T" if m == "C" else ""
	if m != "" and not _made.has(m):
		_made[m] = ResourceLoader.exists(DIR + "rs_%s_a.glb" % STRIPS[m][1])
	return m if m != "" and _made[m] else ""

## Sąsiednia krawędź obrysu: `step` 1 — następna, −1 — poprzednia. Zwraca [krawędź, narożnik (0 prosto, 1 wewnętrzny, −1 zewnętrzny)].
static func _link(rows: Array, crates: Dictionary, e: Vector3i, step: int) -> Array:
	var c := e.x
	var r := e.y
	if e.z == Side.ROOF or e.z == Side.FLOOR:                    # w prawo; skała nad komórką (strop) albo pod nią (podłoga)
		var up := -1 if e.z == Side.ROOF else 1
		if not _open(rows, crates, c + step, r):
			return [Vector3i(c, r, Side.RIGHT if step > 0 else Side.LEFT), 1]
		if not _open(rows, crates, c + step, r + up):
			return [Vector3i(c + step, r, e.z), 0]
		return [Vector3i(c + step, r + up, Side.LEFT if step > 0 else Side.RIGHT), -1]
	# boki: lewy idzie w górę, prawy w dół
	var dy := -step if e.z == Side.LEFT else step
	var out := -1 if e.z == Side.LEFT else 1
	var ahead := Side.ROOF if dy < 0 else Side.FLOOR
	if not _open(rows, crates, c, r + dy):
		return [Vector3i(c, r, ahead), 1]
	if not _open(rows, crates, c + out, r + dy):
		return [Vector3i(c, r + dy, e.z), 0]
	return [Vector3i(c + out, r + dy, Side.FLOOR if dy < 0 else Side.ROOF), -1]

## Odcinki pasów: {strip, mat, side, edges (krawędzie po kolei), o (m, początek), len, s (m wzdłuż wzoru), e0, e1 (`End`), decks (`_decks`)};
## przy krawędzi szybu i włazu także lip0 / lip1 (koniec RIM od krawędzi). Dla mapy z `Rockskin3D.prepare` liczone raz.
static func segments(rows: Array, front: Array) -> Array[Dictionary]:
	var plan: Dictionary = Rockskin3D._plan if Rockskin3D.planned(front, rows) else {}
	if plan.has("segments"):
		return plan["segments"]
	var out: Array[Dictionary] = []
	var crates := Rockskin3D._crates(rows)
	var list := Rockskin3D.plan(front, rows)
	var all := Rockskin3D.all_cells(list)
	for a: Dictionary in list:
		var mats := {}                                             # krawędź → materiał
		for o: Vector2i in a["cells"]:
			# strefa kopania i zawał: ich skała kończy się równo z kaflem, więc nad nią i pod nią kafel zostaje płaski (cofnięty odsłoniłby szparę)
			if Rockskin3D.in_zone(o.x, o.y):
				continue
			for side: int in Side.values():
				var e := Vector3i(o.x, o.y, side)
				var k := solid_of(e)
				var m := _mat(rows, k) if not _open(rows, crates, k.x, k.y) else ""
				if m != "" and (m != "T" or side == Side.FLOOR):
					mats[e] = m
		var lead := {}                                             # boki betonowych szybów nad obszarem: wzór pasa liczony od obszaru, nie od wylotu
		if not no_shafts:
			for o: Vector2i in shaft_cells(rows, crates, a, all):
				for side: int in [Side.LEFT, Side.RIGHT]:
					var e := Vector3i(o.x, o.y, side)
					var k := solid_of(e)
					if not _open(rows, crates, k.x, k.y) and _mat(rows, k) == "C":
						mats[e] = "C"
						lead[e] = true
		for floor_only: bool in [false, true]:
			_chains(rows, crates, mats, floor_only, float(int(a["ph"])) * MOD, out, all, lead)
	for q: Array in Shell3D.rock_rects:                          # płyta nawisu (`cave3d.gd`): spód, wnęka i oba końce; po wierzchu się chodzi — zostaje płaski
		var mats := {}
		var above := {}                                            # końce płyty kończą się RIM pod jej wierzchem, jak bok szybu przy podłodze (`_lip`)
		for c in range(int(q[0]), int(q[2]) + 1):
			above[Vector2i(c, int(q[1]) - 1)] = true
			for r in range(int(q[1]), int(q[3]) + 1):
				var k := Vector2i(c, r)
				if _open(rows, crates, c, r) or _mat(rows, k) != "R":
					continue
				for e: Vector3i in [Vector3i(c, r + 1, Side.ROOF), Vector3i(c + 1, r, Side.LEFT), Vector3i(c - 1, r, Side.RIGHT)]:
					if _open(rows, crates, e.x, e.y):
						mats[e] = "R"
		_chains(rows, crates, mats, false, 1.5 * MOD, out, above)
	for g: Dictionary in out:
		g["decks"] = _decks(rows, g)
	plan["segments"] = out
	return out

## Betonowe szyby nad obszarem `a`: otwarte komórki nad jego wierzchem (`tops`) z murem w tle, w górę do wylotu. Obszar kończy się na murze
## (`Rockskin3D._spread`), więc ich boki z betonu zostawały płaskie, a pas stropu tunelu kończył się jednym kaflem pod szybem (1.3: szyby
## 95–100 i 152–157 od wiersza 26, górna część szybu 38–43). `all` — komórki wszystkich obszarów (`Rockskin3D.all_cells`).
static func shaft_cells(rows: Array, crates: Dictionary, a: Dictionary, all: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var tops: Dictionary = a["tops"]
	for c: int in tops:
		var k := Vector2i(c, int(tops[c]) - 1)
		while k.y >= 0 and _open(rows, crates, k.x, k.y) and not all.has(k) and not Rockskin3D.in_zone(k.x, k.y) \
				and Shell3D.back_wall_at(rows, k.x, k.y) and not Shell3D.back_rock(k.x, k.y) and not Shell3D.bld_cells.has(k) and not Shell3D.bld_back.has(k):
			out.append(k)
			k.y -= 1
	return out

## Końce pomostów opartych o pas boku odcinka `g`: Vector2(m od początku odcinka do środka grubości pokładu, pół głębokości pokładu w m).
## Pas jest pod nimi płytszy (shader `decks`, `deck_k`): pokład stał do 38 cm od wyłomu skały, w szybach 1.3 do 16 cm od betonu.
static func _decks(rows: Array, g: Dictionary) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var es: Array = g["edges"]
	var a0 := RIM if bool(g.get("lip0", false)) else 0.0         # początek odcinka przesunięty od krawędzi szybu
	for j in es.size():
		var e: Vector3i = es[j]
		if e.z != Side.LEFT and e.z != Side.RIGHT:
			continue
		var ch := Level3D._ch(rows, e.x, e.y)
		if not Level3D.is_platform_ch(ch) or Level3D.step_cells.has(Vector2i(e.x, e.y)):
			continue
		var hh := float(Level3D.DECK_H[ch]) * T * 0.5
		# lewy bok idzie w górę (wierzch kafla na końcu krawędzi), prawy w dół (na jej początku); pokład zaczyna się 1 cm nad wierzchem kafla
		var d := float(j + 1) * T + 0.01 - hh if e.z == Side.LEFT else float(j) * T - 0.01 + hh
		out.append(Vector2(d - a0, Level3D.deck_half(ch)))
	return out

## Płyty muru w tle komórek z pasem boku poza skórą skały (betonowe szyby, `shaft_cells`): Vector2i → Vector2(m w lewo, m w prawo), o tyle płyta
## zachodzi pod przycięty kafel boku (`Level3D.set_skin`). Bez skały w tle między brzegiem płyty a cofniętym betonem zostawała szpara do 24 cm.
static func plates(rows: Array, front: Array) -> Dictionary:
	var out := {}
	if not on():
		return out
	var skin := Rockskin3D.cells(front, rows)
	for g: Dictionary in segments(rows, front):
		for e: Vector3i in g["edges"]:
			var k := Vector2i(e.x, e.y)
			if (e.z != Side.LEFT and e.z != Side.RIGHT) or skin.has(k) or Shell3D.cave_cells.has(k) or not Shell3D.back_wall_at(rows, k.x, k.y):
				continue
			out[k] = (out.get(k, Vector2.ZERO) as Vector2) + (Vector2(PLATE_IN, 0.0) if e.z == Side.LEFT else Vector2(0.0, PLATE_IN))
	return out

## Ściany po zawale: krawędzie obszarów skóry otwarte w `before`, a zamknięte bryłą w `after` (1.1: bok (231, 29–33); 1.2: bok (65, 35–38)
## i strop (67–70, 41)). Pasy całej mapy powstają raz z wierszy sprzed zawału (krok `rock`), więc taka ściana była płaskim bokiem kafla,
## jaśniejszym od skały wokół. Do tego krawędzie tuż przy zawale, które były bryłą, ale pasa przed zawałem nie dostały: ich narożnik
## zewnętrzny wychodził na otwarty jeszcze zawał (1.2: strop (66, 41) i (71, 41)); po zawale leżą w linii albo w narożniku
## wewnętrznym między pasem sprzed zawału a nową ścianą. Puste bez skóry albo przy tych samych wierszach. Ustawia warstwy skały
## (`Shell3D.set_strata`) dla `after`.
static func fall_segments(before: Array, after: Array, front: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not on() or is_same(before, after) or before.is_empty():
		return out
	var striped := {}                                                # krawędzie pasów sprzed zawału (wspólne dla obu wersji)
	Shell3D.set_strata(before)
	for g: Dictionary in segments(before, front):
		for e: Vector3i in g["edges"]:
			striped[e] = true
	Shell3D.set_strata(after)
	var was := Rockskin3D._crates(before)
	var crates := Rockskin3D._crates(after)
	for a: Dictionary in Rockskin3D.plan(front, before):
		var shut := {}                                               # komórki obszaru zamknięte zawałem
		for o: Vector2i in a["cells"]:
			if _open(before, was, o.x, o.y) and not _open(after, crates, o.x, o.y):
				shut[o] = true
		if shut.is_empty():
			continue
		var mats := {}
		for o: Vector2i in a["cells"]:
			if Rockskin3D.in_zone(o.x, o.y) or not _open(after, crates, o.x, o.y):
				continue
			for side: int in Side.values():
				var e := Vector3i(o.x, o.y, side)
				var k := solid_of(e)
				if _open(after, crates, k.x, k.y) or striped.has(e):
					continue                                         # dalej otwarta albo pas już ma
				if not _open(before, was, k.x, k.y) and not _near(shut, o) and not _near(shut, k):
					continue                                         # bryła bez pasa z dala od zawału: powód sprzed zawału zostaje
				var m := _mat(after, k)
				if m != "" and (m != "T" or side == Side.FLOOR):
					mats[e] = m
		var n0 := out.size()
		for floor_only: bool in [false, true]:
			_chains(after, crates, mats, floor_only, float(int(a["ph"])) * MOD, out)   # bez krawędzi szybów: przy zawałach ich nie ma
		for g: Dictionary in out.slice(n0):
			g["decks"] = _decks(after, g)
		var built := striped.duplicate()
		for g: Dictionary in out.slice(n0):
			for e: Vector3i in g["edges"]:
				built[e] = true
		for g: Dictionary in out.slice(n0):                          # wpuszczony w pas, którego nie ma (do 1.7.948 w 1.2: podłoga (66, 38) na jednym kaflu): dosunięty
			var es: Array = g["edges"]
			for end: Array in [["e0", es[0], -1], ["e1", es[-1], 1]]:
				if int(g[end[0]]) == End.THROUGH and not built.has(_link(after, crates, end[1], end[2])[0]):
					g[end[0]] = End.BUTT
	return out

## Czy `k` albo któraś z ośmiu sąsiednich komórek jest w `cells`.
static func _near(cells: Dictionary, k: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if cells.has(k + Vector2i(dx, dy)):
				return true
	return false

## Pasy ścian po zawale (`fall_segments`) pod jednym węzłem `RockFall` w `root` (wersja świata po zawale).
static func build_fall(root: Node3D, segs: Array[Dictionary]) -> void:
	if segs.is_empty():
		return
	var top := Node3D.new()
	top.name = "RockFall"
	root.add_child(top)
	await build_segs(top, segs)

## Łańcuchy krawędzi tego samego materiału: strop z bokami albo sama podłoga. `ph` — przesunięcie wzoru (m), jak w `Rockskin3D.areas`.
## `lips` — komórki obszarów, przy których podłodze są krawędzie szybów i włazów (`_lip`, tylko w `segments`). `lead` — krawędzie boków szybów (`shaft_cells`): łańcuch, który się od nich
## zaczyna, liczy wzór od pierwszej krawędzi obszaru wstecz, więc pasy obszaru leżą tam, gdzie bez szybów (inaczej strop wschodniej hali 1.3
## przesuwał się o 10,5 m).
static func _chains(rows: Array, crates: Dictionary, mats: Dictionary, floor_only: bool, ph: float, out: Array[Dictionary], lips := {}, lead := {}) -> void:
	var mine := {}
	var prev := {}                                                 # krawędź → poprzednia i następna (`_link`)
	var next := {}
	for e: Vector3i in mats:
		if (e.z == Side.FLOOR) == floor_only:
			mine[e] = mats[e]
			prev[e] = _link(rows, crates, e, -1)
			next[e] = _link(rows, crates, e, 1)
	# narożnik zewnętrzny z płaskim kaflem: kafel narożny zostaje płaski, bo odłupany odsłoniłby pustkę od strony tamtego boku — chyba że to
	# krawędź szybu albo włazu (`_lip`): wtedy pas kończy się RIM przed nią, a brzeg kafla zostaje w pełnej wysokości
	var todo: Array = mine.keys()
	while not todo.is_empty():
		var e: Vector3i = todo.pop_back()
		if not mine.has(e):
			continue
		for l: Array in [prev[e], next[e]]:
			if int(l[1]) == -1 and mine.get(l[0], "") != mine[e] and not (not lips.is_empty() and _lip(rows, e, l[0], mine[e], lips)):
				mine.erase(e)
				todo.append(prev[e][0])                                  # po niej mogą odpaść tylko sąsiadki
				todo.append(next[e][0])
				break
	var done := {}
	for e0: Vector3i in mine.keys():
		if done.has(e0):
			continue
		var first := e0
		while true:                                                # początek łańcucha (obrys zamknięty nie występuje: podłoga ma osobny pas)
			var p: Array = prev[first]
			if mine.get(p[0], "") != mine[first] or p[0] == e0:
				break
			first = p[0]
		var chain: Array[Dictionary] = []
		var e := first
		var corner := 0
		while true:
			done[e] = true
			if chain.is_empty() or corner != 0:
				chain.append({"strip": STRIPS[mine[e]][1 if floor_only else 0], "mat": mine[e], "side": e.z, "edges": [], "e0": End.INNER if corner == 1 else End.OUTER, "e1": End.FREE})
			(chain[-1]["edges"] as Array).append(e)
			var n: Array = next[e]
			if mine.get(n[0], "") != mine[e] or done.has(n[0]):
				break
			corner = int(n[1])
			if corner != 0:
				chain[-1]["e1"] = End.INNER if corner == 1 else End.OUTER
			e = n[0]
		chain[0]["e0"] = _free_end(rows, crates, mats, first, -1)
		chain[-1]["e1"] = _free_end(rows, crates, mats, e, 1)
		# po regule narożnika koniec łańcucha ma narożnik zewnętrzny tylko przy krawędzi szybu albo włazu (`_lip`)
		var lip0 := int(prev[first][1]) == -1
		var lip1 := int(next[e][1]) == -1
		if lip0:
			chain[0]["e0"] = End.BUTT
		if lip1:
			chain[-1]["e1"] = End.BUTT
		var n_lead := 0                                            # krawędzie szybu na początku łańcucha, przed pierwszą krawędzią obszaru
		var n_all := 0
		var anchor := first
		for g: Dictionary in chain:
			for x: Vector3i in g["edges"]:
				if n_all == n_lead and lead.has(x):
					n_lead += 1
				elif n_all == n_lead:
					anchor = x
				n_all += 1
		var s := float(first.x) * T + ph
		if n_lead > 0 and n_lead < n_all:
			s = float(anchor.x) * T + ph - float(n_lead) * T
		var total := 0.0
		for g: Dictionary in chain:
			g["len"] = float((g["edges"] as Array).size()) * T
			g["o"] = _origin((g["edges"] as Array)[0])
			g["s"] = s + total
			total += float(g["len"])
		if lip0:                                                   # o i s razem: moduły zostają w miejscu, pas kończy się RIM od krawędzi
			var g0: Dictionary = chain[0]
			g0["o"] = (g0["o"] as Vector2) + _dir(int(g0["side"])) * RIM
			g0["s"] = float(g0["s"]) + RIM
			g0["len"] = float(g0["len"]) - RIM
			g0["lip0"] = true
		if lip1:
			chain[-1]["len"] = float(chain[-1]["len"]) - RIM
			chain[-1]["lip1"] = true
		if total >= 2.0 * T:                                       # na pojedynczym kaflu zostałyby same dociągnięte końce
			out.append_array(chain)

## Krawędź szybu albo włazu: krawędź `e` materiału `m` w narożniku zewnętrznym z krawędzią `s`. Podłoga przy boku w dół — pas podłogi dochodzi do
## RIM od krawędzi (1.2: właz kraty (215–216, 40), szyb pod stropem hali; 1.1: szyb służbowy 218–221). Bok szybu przy podłodze w górę — to samo
## dla boku, ale nie przy kracie ani pomoście: o pełny brzeg kafla opiera się pokład. Tylko przy podłodze w obszarze skóry (`cells`; wylot
## szybu na powierzchnię zostaje jak był), bez toru i stref kopania (ich kafel zostaje płaski).
static func _lip(rows: Array, e: Vector3i, s: Vector3i, m: String, cells: Dictionary) -> bool:
	if m == "T" or Rockskin3D.in_zone(s.x, s.y) or not cells.has(Vector2i(s.x, s.y)):
		return false
	var side_s := s.z == Side.LEFT or s.z == Side.RIGHT
	if e.z == Side.FLOOR:
		return side_s
	return s.z == Side.FLOOR and not Level3D.is_platform_ch(Level3D._ch(rows, e.x, e.y))

## Kierunek obrysu krawędzi strony `side` (m, układ widoku 3D): lewy bok w górę, prawy w dół, strop i podłoga w prawo.
static func _dir(side: int) -> Vector2:
	match side:
		Side.LEFT: return Vector2(0.0, 1.0)
		Side.RIGHT: return Vector2(0.0, -1.0)
	return Vector2(1.0, 0.0)

## Koniec łańcucha za krawędzią `e`: prosto obok płaskiego kafla, przy ścianie bez pasa albo w narożniku podłogi z bokiem, który pas ma.
static func _free_end(rows: Array, crates: Dictionary, mats: Dictionary, e: Vector3i, step: int) -> int:
	var l := _link(rows, crates, e, step)
	if int(l[1]) != 1:
		return End.FREE
	return End.THROUGH if mats.has(l[0]) else End.BUTT

## Początek krawędzi (m, układ widoku 3D) zgodnie z kierunkiem obrysu.
static func _origin(e: Vector3i) -> Vector2:
	match e.z:
		Side.ROOF: return Vector2(float(e.x) * T, -float(e.y) * T)
		Side.LEFT: return Vector2(float(e.x) * T, -float(e.y + 1) * T)
		Side.RIGHT: return Vector2(float(e.x + 1) * T, -float(e.y) * T)
	return Vector2(float(e.x) * T, -float(e.y + 1) * T)

static func _basis(side: int) -> Basis:
	match side:
		Side.LEFT: return Basis(Vector3.BACK, PI * 0.5)             # x w górę, skała (y) w lewo
		Side.RIGHT: return Basis(Vector3.BACK, -PI * 0.5)           # x w dół, skała w prawo
	return Basis.IDENTITY

## Kafle przycięte pod pasem: Vector2i → Array[Rect2] (reszta bryły, m od lewego dolnego rogu kafla) dla `Level3D.build_level`.
## Przekątny kafel wewnętrznego narożnika traci róg, bo cofnięte pasy odsłaniają go z obu stron.
static func boxes(rows: Array, front: Array) -> Dictionary:
	var out := {}
	if not on():
		return out
	cut(rows, segments(rows, front), out)
	return out

## Wycięcia pod odcinkami `segs` dopisane do `out` (kafel już przycięty traci resztę ze swoich prostokątów). `rows` — wiersze, w których
## kafle pod pasem są bryłą.
static func cut(rows: Array, segs: Array[Dictionary], out: Dictionary) -> void:
	var gone := {}                                                 # kafel → wycięte prostokąty
	var take := func(k: Vector2i, q: Rect2) -> void:
		if not gone.has(k):
			gone[k] = []
		(gone[k] as Array).append(q)
	for g: Dictionary in segs:
		var d := float(CUT[g["strip"]])
		var ed: Array = g["edges"]
		for j in ed.size():
			var e: Vector3i = ed[j]
			var a0 := RIM if j == 0 and bool(g.get("lip0", false)) else 0.0           # brzeg kafla przy krawędzi szybu zostaje w pełnej wysokości
			var a1 := RIM if j == ed.size() - 1 and bool(g.get("lip1", false)) else 0.0
			match e.z:
				Side.ROOF: take.call(solid_of(e), Rect2(a0, 0.0, T - a0 - a1, d))
				Side.LEFT: take.call(solid_of(e), Rect2(T - d, a0, d, T - a0 - a1))
				Side.RIGHT: take.call(solid_of(e), Rect2(0.0, a1, d, T - a0 - a1))
				Side.FLOOR: take.call(solid_of(e), Rect2(a0, T - d, T - a0 - a1, d))
		if int(g["e1"]) == End.INNER:
			var last: Vector3i = (g["edges"] as Array)[-1]
			if last.z == Side.ROOF:
				take.call(Vector2i(last.x + 1, last.y - 1), Rect2(0.0, 0.0, d, d))
			elif last.z == Side.LEFT:
				take.call(Vector2i(last.x - 1, last.y - 1), Rect2(T - d, 0.0, d, d))
	for k: Vector2i in gone:
		if not Level3D.is_solid_ch(Level3D._ch(rows, k.x, k.y)):
			continue
		var rest: Array[Rect2] = [Rect2(0.0, 0.0, T, T)]
		if out.has(k):
			rest.assign(out[k])
		for q: Rect2 in gone[k]:
			var next: Array[Rect2] = []
			for b in rest:
				next.append_array(_minus(b, q))
			rest = next
		out[k] = rest

## Prostokąt `b` bez prostokąta `q` (najwyżej cztery kawałki).
static func _minus(b: Rect2, q: Rect2) -> Array[Rect2]:
	var i := b.intersection(q)
	if not i.has_area():
		return [b]
	var out: Array[Rect2] = []
	for p: Rect2 in [Rect2(b.position.x, b.position.y, b.size.x, i.position.y - b.position.y), Rect2(b.position.x, i.end.y, b.size.x, b.end.y - i.end.y),
			Rect2(b.position.x, i.position.y, i.position.x - b.position.x, i.size.y), Rect2(i.end.x, i.position.y, b.end.x - i.end.x, i.size.y)]:
		if p.size.x > 0.001 and p.size.y > 0.001:
			out.append(p)
	return out

# ---------------------------------------------------------------- modele

## Pasy pod węzłem `root` (po `Level3D.build_level` z przyciętymi kaflami).
static func build(root: Node3D, rows: Array, front: Array) -> void:
	if not on():
		return
	await build_segs(root, segments(rows, front))

## Moduły odcinków `segs` pod `root`.
static func build_segs(root: Node3D, segs: Array[Dictionary]) -> void:
	var mats := {}
	var caps := {}                                                 # Vector3i(pole x, pole y, 1 — beton) → [wierzchołki, normalne, indeksy]
	var tile := {"R": RockMat3D.rock_material(), "C": RockMat3D.concrete_material(), "T": RockMat3D.concrete_material()}
	for j in segs.size():
		var g := segs[j]
		var strip: String = g["strip"]
		var s0 := float(g["s"])
		var s1 := s0 + float(g["len"])
		var o: Vector2 = g["o"]
		var bas := _basis(int(g["side"]))
		var track: bool = g["mat"] == "T"
		for i in range(floori((s0 - _over(int(g["e0"]))) / MOD), floori((s1 + _over(int(g["e1"]))) / MOD) + 1):
			await LoadSlice.breath()
			var key := strip + "_" + String(COLS[posmod(i, COLS.size())])
			var part := parts(key)
			if part.is_empty():
				continue
			var xf := Transform3D(bas, Vector3(o.x, o.y, TRACK_DZ if track else 0.0) + bas * Vector3(float(i) * MOD - s0, 0.0, 0.0))
			var seg := Vector4(s0 - float(i) * MOD, s1 - float(i) * MOD, float(g["e0"]), float(g["e1"]))
			var ends := seg.x > -MITRE - 0.3 or seg.y < MOD + MITRE + 0.3   # moduł w środku odcinka: wariant bez ścinania i bez `discard`
			var mk := key + ("_end" if ends else "") + ("_t" if track else "")
			if not mats.has(mk):
				mats[mk] = material(key, strip, ends)
				if track:
					(mats[mk] as ShaderMaterial).set_shader_parameter("walk", WALK)
			var mi := MeshInstance3D.new()
			mi.name = "RockRing_%d_%s_%d" % [j, strip, i]                # numer odcinka: ten sam moduł wraca w sąsiednich
			mi.mesh = part["skin"]
			mi.material_override = mats[mk]
			mi.transform = xf
			mi.lod_bias = LOD_CROOF if strip == "croof" else Rockskin3D.LOD
			var near: Array[Vector2] = []                              # końce pomostów w zasięgu modułu (x modułu = seg.x + m od początku odcinka)
			for dk: Vector2 in g.get("decks", []):
				if seg.x + dk.x > -1.0 and seg.x + dk.x < MOD + 1.0:
					near.append(dk)
			if not near.is_empty():
				if near.size() > 4:
					push_warning("Rockring3D: ponad 4 pomosty na module %s" % mi.name)
				var dv := Vector4(1e4, 1e4, 1e4, 1e4)
				var dz := 0.0
				for n in mini(near.size(), 4):
					dv[n] = seg.x + near[n].x
					dz = maxf(dz, near[n].y)
				mi.set_instance_shader_parameter("decks", dv)
				mi.set_instance_shader_parameter("deck_z", dz)
			if ends:
				mi.set_instance_shader_parameter("seg", seg)
				mi.extra_cull_margin = 1.0
			root.add_child(mi)
			if not ends:
				_cap_node(root, part["cap"], tile[g["mat"]], xf, "%d_%s_%d" % [j, strip, i])
				continue
			var mid := xf * Vector3(MOD * 0.5, 0.0, 0.0)
			var at := Vector3i(floori(mid.x / CHUNK), floori(mid.y / CHUNK), 0 if g["mat"] == "R" else 1)
			if not caps.has(at):
				caps[at] = [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
			_cap(caps[at], part, xf, seg, float(CUT[strip]) * (-1.0 if int(g["side"]) == Side.FLOOR else 1.0))
	for at: Vector3i in caps:
		await LoadSlice.breath()
		if not (caps[at][2] as PackedInt32Array).is_empty():
			_cap_node(root, _cap_mesh(caps[at]), tile["C" if at.z == 1 else "R"], Transform3D.IDENTITY, "%d_%d_%d" % [at.x, at.y, at.z])

## O ile pas wychodzi poza odcinek na końcu danego rodzaju (m).
static func _over(e: int) -> float:
	return RAG if e == End.FREE else (THROUGH if e == End.THROUGH else SEAM_OVER)

## Siatki modułu: `skin` do narysowania i trójkąty `cap` do złożenia.
static func parts(key: String) -> Dictionary:
	if not _parts.has(key):
		var path := DIR + "rs_%s.glb" % key
		var out := {}
		if ResourceLoader.exists(path):
			var inst := (load(path) as PackedScene).instantiate()
			for n in inst.find_children("*", "MeshInstance3D", true, false):
				var mesh := (n as MeshInstance3D).mesh
				if String(n.name).begins_with("cap"):
					var arr := mesh.surface_get_arrays(0)
					out["cap"] = mesh
					out["v"] = arr[Mesh.ARRAY_VERTEX]
					out["n"] = arr[Mesh.ARRAY_NORMAL]
					out["i"] = arr[Mesh.ARRAY_INDEX]
				else:
					out["skin"] = mesh
			inst.free()
		if not (out.has("skin") and out.has("v")):
			push_warning("Rockring3D: brak modułu " + path)
			out = {}
		_parts[key] = out
	return _parts[key]

## Część głębokości `d` m od wolnego końca na głębokości sceny `z` (jak `taper` w shaderze); `ph` — inny rysunek stopni na każdym końcu.
static func taper(d: float, z: float, ph: float) -> float:
	var u := minf(d + 0.16 * sin(2.3 * z + ph) + 0.08 * sin(5.3 * z + 2.0 * ph), 3.0 * d)
	for i in range(1, STEPS.size()):
		var a: Vector2 = STEPS[i - 1]
		var b: Vector2 = STEPS[i]
		if u < b.x:
			return lerpf(a.y, b.y, maxf(u - a.x, 0.0) / (b.x - a.x))
	return 1.0

## Odkształcenie punktu pasa jak w shaderze (bez uniesienia końca): ścięcie do przekątnej narożnika i zejście wolnego końca do linii kafla.
static func bend(p: Vector3, seg: Vector4) -> Vector3:
	var k := 1.0
	for i in 2:
		var e := int(seg.z if i == 0 else seg.w)
		if e == End.FREE or e == End.BUTT:
			k *= taper(p.x - seg.x if i == 0 else seg.y - p.x, p.z, PHASE[i])
	return Vector3(p.x + mitre(p.x, seg) * p.y, p.y * k, p.z)

## Spłycenie pasa przy końcach pomostów jak w shaderze (`decks`, przed `bend`): mnożnik głębokości punktu `p` modułu; `dv` — x modułu środków
## pokładów (1e4 — brak), `dz` — największa pół głębokość pokładu.
static func deck_k(p: Vector3, dv: Vector4, dz: float) -> float:
	var dd := minf(minf(absf(p.x - dv.x), absf(p.x - dv.y)), minf(absf(p.x - dv.z), absf(p.x - dv.w)))
	var nd := (1.0 - smoothstep(DECK_HH + DECK_X.x, DECK_HH + DECK_X.y, dd)) * (1.0 - smoothstep(dz + DECK_Z.x, dz + DECK_Z.y, absf(p.z)))
	return lerpf(1.0, DECK_FLAT, nd)

## Ścięcie do przekątnej narożnika w miejscu `x` odcinka: o tyle razy głębokość przesuwa się punkt wzdłuż pasa.
static func mitre(x: float, seg: Vector4) -> float:
	var m := minf(MITRE, 0.5 * (seg.y - seg.x))
	var g := 0.0
	for i in 2:
		var d := x - seg.x if i == 0 else seg.y - x                 # m od końca, dodatnie w głąb odcinka
		var e := int(seg.z if i == 0 else seg.w)
		if e == End.INNER or e == End.OUTER:
			g += (-1.0 if i == 0 else 1.0) * (1.0 if e == End.INNER else -1.0) * maxf(1.0 - d / m, 0.0)
	return g

## Nietknięta płaszczyzna przekroju modułu: trójkąty przycięte do odcinka, odkształcone jak skóra i dopisane do `acc` (wierzchołki, normalne,
## indeksy). `h` — grubość wycięcia w kaflu (ze znakiem): pod wolnym końcem, gdzie pas zwęża się do linii kafla, resztę wycięcia zamyka klin.
static func _cap(acc: Array, part: Dictionary, xf: Transform3D, seg: Vector4, h: float) -> void:
	var v: PackedVector3Array = part["v"]
	var n: PackedVector3Array = part["n"]
	var idx: PackedInt32Array = part["i"]
	var lo := seg.x - (_over(int(seg.z)) if int(seg.z) != End.FREE else 0.0)
	var hi := seg.y + (_over(int(seg.w)) if int(seg.w) != End.FREE else 0.0)
	var vs: PackedVector3Array = acc[0]
	var ns: PackedVector3Array = acc[1]
	var ids: PackedInt32Array = acc[2]
	var flat := xf * v                                             # dalej niż MITRE od końców odcinka `bend` nic nie zmienia
	var moved := PackedInt32Array()                                # wierzchołek modułu → numer w `vs`
	moved.resize(v.size())
	moved.fill(-1)
	for t in range(0, idx.size(), 3):
		var a := v[idx[t]]
		var b := v[idx[t + 1]]
		var c := v[idx[t + 2]]
		var x0 := minf(a.x, minf(b.x, c.x))
		var x1 := maxf(a.x, maxf(b.x, c.x))
		if x1 <= lo or x0 >= hi:
			continue
		if x0 >= lo and x1 <= hi:
			for k in 3:
				var i := idx[t + k]
				if moved[i] < 0:
					moved[i] = vs.size()
					vs.append(flat[i] if v[i].x > seg.x + MITRE and v[i].x < seg.y - MITRE else xf * bend(v[i], seg))
					ns.append(xf.basis * n[i])
				ids.append(moved[i])
			continue
		var poly := PackedVector3Array([a, b, c])
		if x0 < lo:
			poly = _clip_x(poly, lo, 1.0)
		if x1 > hi:
			poly = _clip_x(poly, hi, -1.0)
		if poly.size() < 3:
			continue
		var nw := xf.basis * n[idx[t]]
		for i in range(1, poly.size() - 1):
			ids.append_array(PackedInt32Array([vs.size(), vs.size() + i, vs.size() + i + 1]))
		for p in poly:
			vs.append(xf * bend(p, seg))
			ns.append(nw)
	for i in 2:                                                    # kliny wolnych końców, które leżą w polu tego modułu
		var e := int(seg.z if i == 0 else seg.w)
		if e != End.FREE and e != End.BUTT:
			continue
		var x := seg.x if i == 0 else seg.y
		if x < 0.0 or x >= MOD:
			continue
		var dir := 1.0 if i == 0 else -1.0
		var sg := signf(h)
		var full := absf(h) * CAP_OVER
		const PARTS := 26                                          # co 5 cm: klin idzie za stopniami
		for j in PARTS:
			var d0 := TAPER * float(j) / float(PARTS)
			var d1 := TAPER * float(j + 1) / float(PARTS)
			var q := PackedVector3Array()
			for dk: Vector2 in [Vector2(d0, 0.0), Vector2(d1, 0.0), Vector2(d1, 1.0), Vector2(d0, 1.0)]:
				var y := full if dk.y > 0.5 else maxf(0.86 * full * taper(maxf(dk.x - CAP_STEP, 0.0), Level3D.DEPTH_FRONT, PHASE[i]) - 0.01, 0.0)
				var at := x + dir * dk.x                              # na krótkim odcinku klin sięga narożnika: bez ścięcia wchodził na sąsiedni pas
				q.append(xf * Vector3(at + mitre(at, seg) * sg * y, sg * y, Level3D.DEPTH_FRONT))
			var nz := xf.basis * Vector3.BACK
			for tri: Array in [[0, 1, 2], [0, 2, 3]]:
				var p0 := q[tri[0]]
				var p1 := q[tri[1]]
				var p2 := q[tri[2]]
				if (p1 - p0).cross(p2 - p0).dot(nz) > 0.0:             # przód w Godocie: zgodnie z ruchem wskazówek zegara
					var sw := p1
					p1 = p2
					p2 = sw
				ids.append_array(PackedInt32Array([vs.size(), vs.size() + 1, vs.size() + 2]))
				vs.append_array(PackedVector3Array([p0, p1, p2]))
				ns.append_array(PackedVector3Array([nz, nz, nz]))
	acc[0] = vs
	acc[1] = ns
	acc[2] = ids

## Wielokąt przycięty do półprzestrzeni x ≥ at (`keep` 1) albo x ≤ at (−1).
static func _clip_x(poly: PackedVector3Array, at: float, keep: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := (a.x - at) * keep
		var db := (b.x - at) * keep
		if da >= 0.0:
			out.append(a)
		if da * db < 0.0:
			out.append(a.lerp(b, da / (da - db)))
	return out

static func _cap_mesh(acc: Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = acc[0]
	arr[Mesh.ARRAY_NORMAL] = acc[1]
	arr[Mesh.ARRAY_INDEX] = acc[2]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

static func _cap_node(root: Node3D, mesh: Mesh, mat: Material, xf: Transform3D, id: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "RockRingCap_" + id
	mi.mesh = mesh
	mi.material_override = mat
	mi.transform = xf
	root.add_child(mi)

## Kod GLSL stopni `STEPS` (wartość i pochodne w zmiennej `u`).
static func _steps_code() -> String:
	var out := ""
	for i in range(1, STEPS.size()):
		var a: Vector2 = STEPS[i - 1]
		var b: Vector2 = STEPS[i]
		var k := (b.y - a.y) / (b.x - a.x)
		out += "\tif (u < %.4f) { return vec3(%.4f + %.4f * (u - %.4f), %.4f * du); }\n" % [b.x, a.y, k, a.x, k]
	return out

## Materiał modułu z wypalonymi teksturami (także tor `track3d.gd` i posadzki `floor3d.gd`).
static func material(key: String, strip: String, ends: bool) -> ShaderMaterial:
	if not _shaders.has(ends):
		_shaders[ends] = PipeWarm.shader(SHADER.replace("//ENDS", "#define ENDS" if ends else "").replace("MITRE_C", str(MITRE))\
				.replace("RAG_C", str(RAG)).replace("THROUGH_C", str(THROUGH)).replace("OVER_C", str(SEAM_OVER)) \
				.replace("WALK_Z", "vec4(%.2f, %.2f, %.2f, %.2f)" % [WALK_Z.x, WALK_Z.y, WALK_Z.z, WALK_Z.w]).replace("PHASE_0", str(PHASE[0])).replace("PHASE_1", str(PHASE[1])).replace("//STEPS", _steps_code()) \
				.replace("DECKX_C", "vec2(%.4f, %.4f)" % [DECK_HH + DECK_X.x, DECK_HH + DECK_X.y]).replace("DECKZ_C", "vec2(%.4f, %.4f)" % [DECK_Z.x, DECK_Z.y]) \
				.replace("DECKFLAT_C", "%.4f" % DECK_FLAT).replace("FLAPZ_C", "vec2(%.4f, %.4f)" % [FLAP_Z.x, FLAP_Z.y]))
	var m := ShaderMaterial.new()
	m.shader = _shaders[ends]
	m.set_shader_parameter("alb_tex", load(DIR + "rs_%s_albedo.jpg" % key))
	m.set_shader_parameter("osn_tex", load(DIR + "rs_%s_osn.png" % key))
	m.set_shader_parameter("orm_tex", load(DIR + "rs_%s_orm.jpg" % key))
	m.set_shader_parameter("tone", TONE[strip])
	m.set_shader_parameter("into", 1.0 if strip.ends_with("floor") else -1.0)
	return m

const SHADER := """
shader_type spatial;
render_mode cull_back, diffuse_burley;
//ENDS
// Tekstury wypalone do UV modułu (`tools/rockskin/rock_bake.py`), jak w `Rockskin3D.SHADER`.
uniform sampler2D alb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D osn_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // normalna w przestrzeni obiektu
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // R — AO, G — szorstkość, B — wilgoć
uniform vec3 tone = vec3(1.0);
uniform float into = -1.0;        // kierunek y w głąb otworu: −1 strop i boki, 1 podłoga
uniform float ao_light = 0.25;
uniform float walk = 1.0;         // część głębokości w pasie chodzenia (`Rockring3D.WALK`)
instance uniform vec4 decks = vec4(10000.0);   // x modułu środków końców pomostów opartych o pas (`Rockring3D._decks`), 1e4 — brak
instance uniform float deck_z = 0.0;           // m: pół głębokości najgłębszego z nich
#ifdef ENDS
instance uniform vec4 seg = vec4(-1000.0, 1000.0, 3.0, 3.0);   // początek i koniec odcinka (m, x modułu), rodzaje końców (`Rockring3D.End`)
instance uniform float z_from = -100.0;   // m: bliżej ściany tła nic się nie rysuje (posadzka przed niecką, `floor3d.gd`)
varying vec3 v_p;                 // położenie przed odkształceniem: x wzdłuż wzoru, y, z

// hasz z liczb całkowitych jak w `Level3D.ROCK_SHADER`: z sin() szum pękał prostą kreską na granicy komórek
float hash(vec2 p) { ivec2 q = ivec2(p); uint n = uint(q.x) * 1597334677u ^ uint(q.y) * 3812015801u; n = (n ^ (n >> 15u)) * 2246822519u; n ^= n >> 13u; return float(n & 16777215u) / 16777215.0; }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// część głębokości `d` m od wolnego końca i jej pochodne po d i z (`Rockring3D.taper`)
vec3 taper(float d, float z, float ph) {
	float u = d + 0.16 * sin(2.3 * z + ph) + 0.08 * sin(5.3 * z + 2.0 * ph);
	vec2 du = vec2(1.0, 0.368 * cos(2.3 * z + ph) + 0.424 * cos(5.3 * z + 2.0 * ph));
	if (3.0 * d < u) { u = 3.0 * d; du = vec2(3.0, 0.0); }
	if (u <= 0.0) { return vec3(0.0); }
//STEPS
	return vec3(1.0, 0.0, 0.0);
}

// koniec `e` w odległości `d` (m, dodatnie w głąb odcinka); `sg` −1 początek, 1 koniec. Ta sama funkcja co `Rockring3D.bend`.
// g — ścięcie narożnika i pochodna po x; k — część głębokości i pochodne po x, z
void end_at(float d, float z, float e, float sg, float m, inout vec2 g, inout vec3 k) {
	if (e > 0.5 && e < 2.5) {
		float t = sg * (e < 1.5 ? 1.0 : -1.0);
		if (d < m) { g += vec2(t * (1.0 - d / m), t * sg / m); }
	} else if (e < 0.5 || e > 3.5) {
		vec3 s = taper(d, z, sg < 0.0 ? PHASE_0 : PHASE_1);
		k = vec3(k.x * s.x, k.y * s.x - k.x * sg * s.y, k.z * s.x + k.x * s.z);
	}
}

void ends(vec3 p, out vec2 g, out vec3 k) {
	float m = min(MITRE_C, 0.5 * (seg.y - seg.x));
	g = vec2(0.0);
	k = vec3(1.0, 0.0, 0.0);
	end_at(p.x - seg.x, p.z, seg.z, -1.0, m, g, k);
	end_at(seg.y - p.x, p.z, seg.w, 1.0, m, g, k);
}

// ile (m) pas wychodzi poza koniec `e`: postrzępiony brzeg leży na płaskim kaflu, ale nie na jego nadgryzionej wardze (z > 0,3)
float over(float e, float seed) {
	if (e > 0.5 && e < 2.5) { return OVER_C; }
	if (e > 2.5 && e < 3.5) { return THROUGH_C; }
	if (e > 3.5) { return 0.02; }
	float n = 0.65 * vnoise(v_p.xz * 1.9 + seed) + 0.35 * vnoise(v_p.xz * 6.3 + seed);
	return RAG_C * smoothstep(0.25, 0.85, n) * (1.0 - smoothstep(0.3, 0.75, v_p.z));
}
#endif

void vertex() {
	VERTEX.y *= mix(1.0, walk, smoothstep(WALK_Z.x, WALK_Z.y, VERTEX.z) * (1.0 - smoothstep(WALK_Z.z, WALK_Z.w, VERTEX.z)));
	vec4 dd = abs(vec4(VERTEX.x) - decks);      // pod końcem pomostu pas płytszy (`Rockring3D.deck_k`); warga przekroju zostaje pełna
	float nd = (1.0 - smoothstep(DECKX_C.x, DECKX_C.y, min(min(dd.x, dd.y), min(dd.z, dd.w)))) * (1.0 - smoothstep(deck_z + DECKZ_C.x, deck_z + DECKZ_C.y, abs(VERTEX.z)));
	VERTEX.y *= mix(1.0, DECKFLAT_C, nd);
#ifdef ENDS
	vec2 g;
	vec3 k;
	ends(VERTEX, g, k);
	v_p = VERTEX;
	VERTEX.x += g.x * VERTEX.y;
	bool past = (seg.z < 0.5 && v_p.x < seg.x) || (seg.w < 0.5 && v_p.x > seg.y);   // brzeg za wolnym końcem: nad zejściem sąsiedniego pasa
	VERTEX.y = VERTEX.y * k.x + into * (past ? FLAPZ_C.y : FLAPZ_C.x) * (1.0 - k.x);   // nad sąsiednim kaflem: bez migotania płaszczyzn
#endif
}

void fragment() {
#ifdef ENDS
	if (v_p.x < seg.x - over(seg.z, 3.0) || v_p.x > seg.y + over(seg.w, 41.0) || v_p.z < z_from) { discard; }
#endif
	vec3 n = texture(osn_tex, UV).rgb * 2.0 - 1.0;
#ifdef ENDS
	vec2 g;
	vec3 k;
	ends(v_p, g, k);
	float a = 1.0 + g.y * v_p.y;
	n = vec3(n.x, a * n.y - g.x * n.x, a * n.z);                              // kofaktor jakobianu ścięcia …
	n = vec3(k.x * n.x - k.y * v_p.y * n.y, n.y, k.x * n.z - k.z * v_p.y * n.y);   // … i zejścia do linii kafla
#endif
	vec3 o = texture(orm_tex, UV).rgb;
	ALBEDO = texture(alb_tex, UV).rgb * tone;
	NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * n, 0.0)).xyz);
	ROUGHNESS = o.g;
	AO = o.r;
	AO_LIGHT_AFFECT = ao_light;
}
"""
