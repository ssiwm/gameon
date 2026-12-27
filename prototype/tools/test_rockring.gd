extends SceneTree
## Test stropu, boków, podłogi i krawędzi przekroju z modeli (`scripts/rockring3d.gd`, `GDD.md` §23.3):
## (1) wyłączona (dev `--norockskin`) zostawia płaskie kafle: brak przyciętych kafli, brak węzłów, moduły z dysku nawet się nie wczytują,
## (2) pliki: komplet modułów każdego pasa z trzema teksturami i dwiema siatkami (`skin`, `cap`), budżet trójkątów, szwy sąsiednich modułów
##     szczelne; model tylko się cofa: nic w otworze (y) ani przed płaszczyzną przekroju (z), i nie głębiej niż wycięcie w kaflu (`CUT`), bo na
##     dnie wyłomu widać by było równą krawędź kafla; `cap` leży dokładnie w płaszczyznach cięcia; poziomy uproszczenia, których używa gra,
##     mają cały brzeg,
## (3) obrys: krawędzie odcinka idą po kolei, każda ma otwartą komórkę i bryłę; w narożniku odcinki stykają się w jednym punkcie mapy i wzoru,
##     a ścięcie (`bend`) przenosi ich końce w to samo miejsce świata — pas jest szczelny; wolny koniec schodzi do linii kafla, a klin pod nim
##     nie wychodzi za przekątną narożnika na sąsiedni pas,
## (4) przekrój bez dziur: każdy punkt wycięty z kafla (`boxes`) zasłania `cap` albo odłupana powierzchnia za nim, a tuż przy linii kafla,
##     gdzie pas cofa się na całej głębokości, skała ściany tła (`Rockskin3D`), a za płytą nawisu 1.1 skała jaskini (`Caveskin3D`),
## (5) budowa: w żadną otwartą komórkę nic nie wchodzi, cienie włączone, odcinek ma moduły na całej długości, a przekrój jest w kawałkach —
##     jedna siatka na całą mapę rysowałaby się cała w każdym kadrze i w każdym cieniu,
## (6) ślady na przekroju (pęknięcia, zacieki) nie wiszą na odłupanej krawędzi,
## (7) przy kaflach, które zmieniają się w czasie gry (zawał, strefa kopania), nie ma pasów: skała z modeli powstaje raz, we wspólnej części
##     świata (`view3d.gd`, krok `rock`), a za cofniętym pasem widać by było szparę nad zasypanym kaflem.
## (8) peron przy torze drezyny (1.2): pas podłogi także na kaflach koryta, skruszona krawędź na jego brzegu, a tam, gdzie stają postacie,
##     stopa nie wisi wyżej niż 4 cm nad betonem.
## (9) ściany po zawale (`Rockring3D.fall_segments`, od 1.7.937): dokładnie te krawędzie, które zawał zamyka bryłą (1.1: bok (231, 29–33),
##     1.2: bok (65, 35–38) i strop (66–71, 41)) i krawędzie przy zawale, które przed nim nie miały pasa (strop (66, 41) i (71, 41)), z końcami
##     jak przy reszcie pasów; przy zawale żadna krawędź z materiałem nie zostaje bez pasa poza `WANT_BARE`; przycięte są tylko kafle, które
##     nie były już pod pasem; przekrój bez dziur i nic w otworze w wierszach po zawale, wszystko pod jednym węzłem `RockFall`; przy tych
##     samych wierszach nic.
## (10) krawędzie szybów i włazów (1.7.938): pas podłogi, a przy podłodze także pas boku szybu, dochodzi do RIM od krawędzi i gaśnie do
##     linii kafla (BUTT); kafel narożny ma tam pełny brzeg, za nim jest przycięty; dokładnie `WANT_LIP` i `WANT_WALL_LIP` (przy kracie
##     włazu 1.2 bok zostaje płaski); żaden kafel podłogi nad krawędzią otworu nie zostaje płaski.
## (11) betonowe szyby 1.3 (`Rockring3D.shaft_cells`, 1.7.938): boki trzech szybów z pasów betonu od tunelu do wylotu (`WANT_SHAFT`,
##     SHAFT_EDGES krawędzi więcej niż z `no_shafts`, w 1.1 i 1.2 żadnej), wzór pozostałych pasów bez zmian (każda krawędź w tym samym
##     miejscu wzoru), mur w tle zostaje (komórki szybów poza skórą), płyta muru zachodzi pod beton (`plates`) dalej, niż beton cofa się
##     przy ścianie tła.
## (12) pomosty oparte o pas boku (1.7.938): `WANT_DECKS` styków; pas pod końcem pokładu płytszy (`Rockring3D.deck_k`, shader `decks`):
##     pokład najdalej DECK_GAP od skały i betonu, najwyżej 4 pomosty na moduł, parametry węzłów zgodne z odcinkiem; warga przekroju zostaje.
## (13) dwa wolne końce na jednej linii (1.3: szyb 38–43, prawy bok w kolumnie 43, styk wierszy 29/30 — koniec betonowego boku szybu i
##     początek skalnego boku tunelu; `WANT_FLAPS`): postrzępiony brzeg za końcem leży w shaderze wyżej niż zejście sąsiada (`FLAP_Z`),
##     więc w zakładzie nie migocze; kod shadera z `material` z podstawionymi stałymi, kompiluje się.
## godot --headless --path prototype -s tools/test_rockring.gd      → ma wypisać PASS
const Level3D := preload("res://scripts/level3d.gd")
const Decal3D := preload("res://scripts/decal3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const Rockring3D := preload("res://scripts/rockring3d.gd")
const Cave3D := preload("res://scripts/cave3d.gd")
const RockskinTest := preload("res://tools/test_rockskin.gd")
const NichesTest := preload("res://tools/test_niches.gd")
const T := Level3D.T
const ZF := Level3D.DEPTH_FRONT
const MAX_TRIS := 12500                    ## trójkątów na moduł (skin + cap); w kadrze gry ok. 3 moduły stropu i 3 podłogi
const STEP := 0.09                         ## m: siatka punktów sprawdzających przekrój
const BACK_DEPTH := 0.36                   ## m: najdalej tyle od linii kafla widać przez pas skałę ściany tła
var _frames := 0
var _fail := 0
## (9) [strona, pierwsza krawędź, ostatnia, koniec 0, koniec 1] ścian po zawale
const WANT_FALL := {"z1_m1": [[2, Vector2i(231, 29), Vector2i(231, 33), 4, 4]],
	"z1_m2": [[0, Vector2i(66, 41), Vector2i(71, 41), 0, 0], [2, Vector2i(65, 35), Vector2i(65, 38), 0, 4]], "z1_m3": []}
## Krawędzie przy zawale bez pasa w żadnej wersji, choć mają materiał (do 1.7.948 podłoga (66, 38) w 1.2: jeden kafel między pasem sprzed zawału
## a nową ścianą; od kiedy zawał zasypuje też kol. 66, takich nie ma).
const WANT_BARE := {}
## (10) krawędzie szybów i włazów: [krawędź na końcu odcinka, koniec (0 — początek, 1 — koniec)] podłogi i boków
const WANT_LIP := {"z1_m1": [[Vector3i(217, 33, 3), 1], [Vector3i(222, 33, 3), 0]],
	"z1_m2": [[Vector3i(158, 29, 3), 0], [Vector3i(214, 39, 3), 1], [Vector3i(217, 39, 3), 0]], "z1_m3": []}
const WANT_WALL_LIP := {"z1_m1": [[Vector3i(147, 10, 2), 0], [Vector3i(192, 10, 1), 1], [Vector3i(218, 34, 1), 1], [Vector3i(221, 34, 2), 0]], "z1_m2": [], "z1_m3": []}
## (11) boki betonowych szybów: [strona, pierwsza krawędź, ostatnia, koniec 0, koniec 1]
const WANT_SHAFT := {"z1_m1": [], "z1_m2": [], "z1_m3": [[1, Vector2i(95, 35), Vector2i(95, 27), 2, 0], [1, Vector2i(152, 35), Vector2i(152, 27), 2, 0],
	[2, Vector2i(43, 27), Vector2i(43, 29), 0, 0], [2, Vector2i(100, 27), Vector2i(100, 35), 0, 2], [2, Vector2i(157, 27), Vector2i(157, 35), 0, 2]]}
const SHAFT_EDGES := 35
## (12) końce pomostów opartych o pas boku i najdalsza szpara między pokładem a pasem
const WANT_DECKS := {"z1_m1": 9, "z1_m2": 15, "z1_m3": 13}
const DECK_GAP := 0.035
## (13) styki dwóch wolnych końców: [strona, ostatnia krawędź jednego odcinka, pierwsza drugiego] (po kolei); wymagane — reszta do wypisu
const WANT_FLAPS := {"z1_m3": [[2, Vector2i(43, 29), Vector2i(43, 30)]]}
var _crates := {}                          ## skrzynie bieżącej mapy (`Rockskin3D._crates` przegląda całą mapę)

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("FAIL  " + msg)
		_fail += 1

func _process(_dt: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	var maps := {}
	for id in ["z1_m1", "z1_m2", "z1_m3"]:
		maps[id] = RockskinTest.map_of(id)
	Rockskin3D.off = true
	_check_off(maps)
	Rockskin3D.off = false
	_check(Rockring3D.on(), "brak plików pasów w " + Rockring3D.DIR)
	if _fail == 0:
		for m: String in Rockring3D.STRIPS:
			if m != "T":                                       # peron przy torze: te same pliki co podłoga z betonu
				for strip: String in Rockring3D.STRIPS[m]:
					_check_files(strip, m == "C")
		for id: String in maps:
			_check_map(id, maps[id])
		_check_platform(maps["z1_m2"])
		_check_shafts(maps)
		_check_flap_shader()
	Level3D.set_skin({})
	Shell3D.set_niches({}, [])
	Shell3D.set_shells([], [])
	Shell3D.rock_rects = []
	Shell3D.cave_cells = {}
	Rockskin3D.set_zones([], [])
	print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true

## (1) skała wyłączona (`--norockskin`).
func _check_off(maps: Dictionary) -> void:
	for id: String in maps:
		var rows: Array = maps[id]["MAP"]
		var front: Array = maps[id]["FRONT"]
		_check(Rockring3D.boxes(rows, front).is_empty(), "%s: przycięte kafle mimo wyłączenia" % id)
		var root := Node3D.new()
		Rockring3D.build(root, rows, front)
		_check(root.get_child_count() == 0, "%s: węzły pasów mimo wyłączenia" % id)
		root.free()
	_check(Rockring3D._parts.is_empty(), "moduły wczytane mimo wyłączenia (pamięć)")

## (2) komplet plików jednego pasa. Strop i boki: skała nad linią kafla (y ≥ 0), podłoga: pod nią (y ≤ 0).
func _check_files(strip: String, concrete: bool) -> void:
	var into := -1.0 if strip.ends_with("floor") else 1.0
	var tris := 0
	for col: String in Rockring3D.COLS:
		var key := strip + "_" + col
		for suffix in ["_albedo.jpg", "_osn.png", "_orm.jpg"]:
			_check(ResourceLoader.exists(Rockring3D.DIR + "rs_" + key + suffix), "brak tekstury rs_" + key + suffix)
		var part := Rockring3D.parts(key)
		_check(not part.is_empty() and (part["skin"] as Mesh).get_surface_count() == 1, "moduł %s: brak siatki skin albo cap" % key)
		if part.is_empty():
			continue
		var arr := (part["skin"] as Mesh).surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var lo := Vector3.ONE * INF
		var hi := -lo
		for p in v:
			lo = lo.min(p)
			hi = hi.max(p)
		var y0 := minf(lo.y * into, hi.y * into)
		var y1 := maxf(lo.y * into, hi.y * into)
		_check(lo.x < 0.0 and hi.x > Rockring3D.MOD, "moduł %s: x %.2f…%.2f nie zachodzi na sąsiadów" % [key, lo.x, hi.x])
		_check(y0 > -0.002 and y1 < float(Rockring3D.CUT[strip]), "moduł %s: głębokość %.3f…%.3f m (skała w otworze albo głębiej niż wycięcie w kaflu %.2f)" % [key, y0, y1, Rockring3D.CUT[strip]])
		_check(hi.z < ZF + 0.002 and lo.z < (-1.5 if concrete else -2.4), "moduł %s: z %.2f…%.2f (przed przekrojem albo za krótki)" % [key, lo.z, hi.z])
		var cv: PackedVector3Array = part["v"]
		var cn: PackedVector3Array = part["n"]
		var bad := 0
		for i in cv.size():
			var front := absf(cv[i].z - ZF) < 0.001 and cn[i].z > 0.999                # normalne po kompresji importu
			var face := concrete and absf(cv[i].y) < 0.001 and -cn[i].y * into > 0.999
			bad += 0 if front or face else 1
		_check(bad == 0, "moduł %s: %d wierzchołków cap poza płaszczyznami cięcia" % [key, bad])
		var n := ((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() + (part["i"] as PackedInt32Array).size()) / 3
		_check(n <= MAX_TRIS, "moduł %s: %d trójkątów, budżet %d" % [key, n, MAX_TRIS])
		tris += n
		var loss := RockskinTest.lod_loss(part["skin"], Rockring3D.LOD_CROOF if strip == "croof" else Rockskin3D.LOD)
		_check(loss == "", "moduł %s: skin, %s" % [key, loss])
		loss = RockskinTest.lod_loss(part["cap"], 1.0)
		_check(loss == "", "moduł %s: cap, %s" % [key, loss])
	var leaks := PackedStringArray()
	for i in Rockring3D.COLS.size():
		var miss := _seam(strip, Rockring3D.COLS[i], Rockring3D.COLS[(i + 1) % Rockring3D.COLS.size()])
		if miss > 0:
			leaks.append("%s|%s %d cm²" % [Rockring3D.COLS[i], Rockring3D.COLS[(i + 1) % Rockring3D.COLS.size()], miss * 4])
	_check(leaks.is_empty(), "pas %s: dziury w płaszczyźnie przekroju na szwach modułów: %s" % [strip, ", ".join(leaks)])
	print("pas %s: %d trójkątów w %d modułach" % [strip, tris, Rockring3D.COLS.size()])

## (8) ta sama mapa z korytem toru, jak w grze (`view3d.gd` liczy je z położenia drezyny).
func _check_platform(consts: Dictionary) -> void:
	var trench := {"row": 51, "c0": 14, "c1": 277}
	Shell3D.rail_trench = trench
	_check_map("z1_m2 z torem", consts)
	Shell3D.rail_trench = trench                                   # `_check_marks` buduje mapę bez koryta
	var cells := {}
	for g: Dictionary in Rockring3D.segments(consts["MAP"], consts["FRONT"]):
		for e: Vector3i in g["edges"]:
			var k := Rockring3D.solid_of(e)
			_check((g["mat"] == "T") == Shell3D.in_trench(k.x, k.y), "peron: kafel %s w pasie %s" % [k, g["mat"]])
			if g["mat"] == "T":
				cells[k] = true
				_check(int(g["side"]) == Rockring3D.Side.FLOOR, "peron: pas %d na kaflu %s" % [g["side"], k])
	_check(cells.size() == 264, "peron: pas na %d kaflach z 264" % cells.size())
	Shell3D.rail_trench = {}
	var deep := 0.0
	for col: String in Rockring3D.COLS:
		var best := {}                                             # co 13 cm wzdłuż peronu najwyższy punkt pod stopą na linii gry (z = 0)
		var part := Rockring3D.parts("cfloor_" + col)
		for v: PackedVector3Array in [(part["skin"] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX], part["v"]]:
			for p in v:
				if absf(p.z + Rockring3D.TRACK_DZ) < 0.06:
					var b := floori(p.x / 0.13)
					best[b] = maxf(best.get(b, -INF), p.y * Rockring3D.WALK)
		for b: int in best:                                         # stopa ma 26 cm: wisi na wyższym z dwóch sąsiednich pól
			deep = minf(deep, maxf(best[b], best.get(b + 1, best[b])))
	print("peron: stopa najwyżej %.1f cm nad betonem" % (-deep * 100.0))
	_check(deep > -0.04, "peron: stopa wisi %.1f cm nad betonem" % (-deep * 100.0))

## Punkty płaszczyzny przekroju (co 2 cm, ±0,4 m od szwu) bez pokrycia modułem `l` po lewej i `r` po prawej. Mapy pokazują tylko część szwów,
## a na szwie okresu (d|a) siatki obu stron różnią się i duży trójkąt potrafił wypaść z obu modułów.
func _seam(strip: String, l: String, r: String) -> int:
	var sg := -1.0 if strip.ends_with("floor") else 1.0
	var grid := {}
	var n := 0
	for ix in range(-39, 40, 2):
		for iy in range(6 if sg < 0.0 else int(BACK_DEPTH * 100.0) + 1, int(float(Rockring3D.CUT[strip]) * 100.0), 2):
			var q := Vector2i(ix, iy * int(sg))
			var b := Vector2i(floori(float(q.x) / 50.0), floori(float(q.y) / 50.0))
			if not grid.has(b):
				grid[b] = []
			(grid[b] as Array).append(q)
			n += 1
	var cover := {}
	for m: Array in [[l, -Rockring3D.MOD], [r, 0.0]]:
		var part := Rockring3D.parts(strip + "_" + String(m[0]))
		if part.is_empty():
			return 0
		var arr := (part["skin"] as Mesh).surface_get_arrays(0)
		for mesh: Array in [[arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_INDEX]], [part["v"], part["i"]]]:
			var v: PackedVector3Array = mesh[0]
			var idx: PackedInt32Array = mesh[1]
			var dx := Vector3(float(m[1]), 0.0, 0.0)
			for t in range(0, idx.size(), 3):
				var a := v[idx[t]] + dx
				var b := v[idx[t + 1]] + dx
				var c := v[idx[t + 2]] + dx
				if maxf(a.x, maxf(b.x, c.x)) > -0.4 and minf(a.x, minf(b.x, c.x)) < 0.4:
					_cover(a, b, c, grid, cover)
	return n - cover.size()

## (3)–(6) jedna mapa.
func _check_map(id: String, consts: Dictionary) -> void:
	var rows: Array = consts["MAP"]
	var front: Array = consts["FRONT"]
	RockskinTest.setup(consts)
	_crates = Rockskin3D._crates(rows)
	var segs := Rockring3D.segments(rows, front)
	_check(segs.size() >= 4, "%s: tylko %d odcinków pasów" % [id, segs.size()])
	_check(is_same(Rockring3D.segments(rows, front), segs), "%s: odcinki liczone drugi raz dla tej samej mapy" % id)
	var boxes := Rockring3D.boxes(rows, front)
	var root := Node3D.new()
	Rockring3D.build(root, rows, front)
	_check_path(id, rows, segs, boxes)
	_check_section(id, consts, root, segs, boxes)
	_check_marks(id, rows, boxes)
	_check_lips(id, consts, segs, boxes)
	_check_decks(id, segs, root)
	_check_flaps(id, segs)
	for g in segs:                                             # (7)
		for e: Vector3i in g["edges"]:
			_check(not Rockskin3D.in_zone(e.x, e.y), "%s: pas przy kaflu %s, który zasypie zawał albo odsłoni kopanie" % [id, e])
	root.free()
	_check_fall(id, consts)

## (9) ściany po zawale: pasy tylko na krawędziach, które zawał zamyka bryłą, w wierszach po zawale.
func _check_fall(id: String, consts: Dictionary) -> void:
	var rows: Array = consts["MAP"]
	var front: Array = consts["FRONT"]
	_check(Rockring3D.fall_segments(rows, rows, front).is_empty(), "%s: ściany po zawale bez zawału" % id)
	var after: Array = (load("res://scripts/level.gd") as GDScript).call("blocked_rows", rows, consts.get("COLLAPSE", []))
	var before_crates := _crates
	_crates = Rockskin3D._crates(after)
	var fall := Rockring3D.fall_segments(rows, after, front)
	var got: Array = []
	for g: Dictionary in fall:
		var ed: Array = g["edges"]
		got.append([int(g["side"]), Vector2i((ed[0] as Vector3i).x, (ed[0] as Vector3i).y), Vector2i((ed[-1] as Vector3i).x, (ed[-1] as Vector3i).y), int(g["e0"]), int(g["e1"])])
	var want: Array = WANT_FALL.get(id.get_slice(" ", 0), [])     # „z1_m2 z torem” (8): ta sama mapa
	_check(got == want, "%s: ściany po zawale %s zamiast %s" % [id, got, want])
	if not fall.is_empty():
		var fb := {}
		Rockring3D.cut(after, fall, fb)
		var bb := Rockring3D.boxes(rows, front)
		for k: Vector2i in fb:
			_check(Rockring3D._open(rows, before_crates, k.x, k.y) or not bb.has(k), "%s: po zawale przycięty kafel %s, który był już pod pasem" % [id, k])
		var root := Node3D.new()
		Rockring3D.build_fall(root, fall)
		_check(root.get_child_count() == 1 and root.get_child(0).name == "RockFall" and root.get_child(0).get_child_count() > 0,
				"%s: ściany po zawale nie pod jednym węzłem RockFall" % id)
		if root.get_child_count() == 1:
			_check_path(id + " po zawale", after, fall, fb)
			_check_section(id + " po zawale", consts, root.get_child(0), fall, fb, after)
		root.free()
	# przy zawale każda krawędź z materiałem ma pas sprzed zawału albo po nim (strop (66, 41) i (71, 41) w 1.2 nie dostał żadnego)
	var have := {}
	for g: Dictionary in Rockring3D.segments(rows, front) + fall:
		for e: Vector3i in g["edges"]:
			have[e] = true
	var bare: Array = []
	for a: Dictionary in Rockskin3D.plan(front, rows):
		var shut := {}
		for o: Vector2i in a["cells"]:
			if Rockring3D._open(rows, before_crates, o.x, o.y) and not _open(after, o):
				shut[o] = true
		for o: Vector2i in a["cells"]:
			if shut.is_empty() or Rockskin3D.in_zone(o.x, o.y) or not _open(after, o) or not Rockring3D._near(shut, o):
				continue
			for side: int in Rockring3D.Side.values():
				var e := Vector3i(o.x, o.y, side)
				var k := Rockring3D.solid_of(e)
				var m := "" if _open(after, k) else Rockring3D._mat(after, k)
				if m != "" and (m != "T" or side == Rockring3D.Side.FLOOR) and not have.has(e):
					bare.append(e)
	bare.sort()
	_check(bare == WANT_BARE.get(id.get_slice(" ", 0), []), "%s: przy zawale krawędzie bez pasa %s" % [id, bare])
	_crates = before_crates
	Shell3D.set_strata(rows)                                   # `fall_segments` ustawia warstwy wierszy po zawale

func _open(rows: Array, k: Vector2i) -> bool:
	return Rockring3D._open(rows, _crates, k.x, k.y)

func _xf(g: Dictionary) -> Transform3D:
	var o: Vector2 = g["o"]
	return Transform3D(Rockring3D._basis(int(g["side"])), Vector3(o.x, o.y, 0.0))

## (3) obrys i szczelność narożników.
func _check_path(id: String, rows: Array, segs: Array[Dictionary], boxes: Dictionary) -> void:
	var corners := 0
	var text := PackedStringArray()
	for i in segs.size():
		var g := segs[i]
		var edges: Array = g["edges"]
		var first: Vector3i = edges[0]
		var last: Vector3i = edges[-1]
		text.append("%s %d (%d,%d)–(%d,%d) %d/%d" % [g["strip"], g["side"], first.x, first.y, last.x, last.y, g["e0"], g["e1"]])
		var fwd := _xf(g).basis.x
		for j in edges.size():
			var e: Vector3i = edges[j]
			_check(e == Vector3i(first.x + roundi(fwd.x) * j, first.y - roundi(fwd.y) * j, first.z), "%s: odcinek %d: krawędź %s nie po kolei" % [id, i, e])
			_check(_open(rows, Vector2i(e.x, e.y)) and not _open(rows, Rockring3D.solid_of(e)), "%s: krawędź %s bez bryły albo w bryle" % [id, e])
			_check(boxes.has(Rockring3D.solid_of(e)), "%s: kafel za krawędzią %s nie jest przycięty" % [id, e])
		var seg := Vector4(0.0, float(g["len"]), float(g["e0"]), float(g["e1"]))
		var into := -1.0 if int(g["side"]) == Rockring3D.Side.FLOOR else 1.0
		for at_end in 2:                                           # wolny koniec: cały przekrój w linii kafla
			if int(seg.z if at_end == 0 else seg.w) == Rockring3D.End.FREE:
				var q := Rockring3D.bend(Vector3(seg.x if at_end == 0 else seg.y, 0.6 * into, 0.4), seg)
				_check(absf(q.y) < 0.001, "%s: odcinek %d: wolny koniec %.3f m od linii kafla" % [id, i, q.y])
		if int(g["e1"]) != Rockring3D.End.INNER and int(g["e1"]) != Rockring3D.End.OUTER:
			continue
		corners += 1
		if i + 1 >= segs.size() or int(segs[i + 1]["e0"]) != int(g["e1"]):
			_check(false, "%s: odcinek %d: narożnik bez drugiego ramienia" % [id, i])
			continue
		var h := segs[i + 1]
		_check(absf(float(g["s"]) + float(g["len"]) - float(h["s"])) < 0.001, "%s: wzór rwie się w narożniku za odcinkiem %d" % [id, i])
		var seg2 := Vector4(0.0, float(h["len"]), float(h["e0"]), float(h["e1"]))
		var gap := 0.0
		for y in [0.0, 0.2, 0.45, 0.8]:
			for z in [-2.0, 0.0, 1.1]:
				var a := _xf(g) * Rockring3D.bend(Vector3(seg.y, float(y) * into, float(z)), seg)
				var b := _xf(h) * Rockring3D.bend(Vector3(0.0, float(y) * into, float(z)), seg2)
				gap = maxf(gap, a.distance_to(b))
		_check(gap < 0.001, "%s: narożnik za odcinkiem %d rozchodzi się o %.3f m" % [id, i, gap])
	for i in segs.size():
		_check_wedge(id, i, segs[i])
	print("%s: odcinków %d, narożników %d, przyciętych kafli %d: %s" % [id, segs.size(), corners, boxes.size(), ", ".join(text)])

## Nietknięta płaszczyzna przekroju odcinka razem z klinem wolnego końca (`_cap`) kończy się na przekątnej narożnika: dalej leży odłupana
## skała drugiego ramienia, a płaski klin zasłaniał ją prostokątem. Głębiej niż połowa krótkiego odcinka ramiona i tak na siebie zachodzą.
func _check_wedge(id: String, i: int, g: Dictionary) -> void:
	var s0 := float(g["s"])
	var len := float(g["len"])
	var strip: String = g["strip"]
	var acc := [PackedVector3Array(), PackedVector3Array(), PackedInt32Array()]
	for j in range(floori((s0 - Rockring3D.RAG) / Rockring3D.MOD), floori((s0 + len + Rockring3D.RAG) / Rockring3D.MOD) + 1):
		var ofs := float(j) * Rockring3D.MOD - s0
		Rockring3D._cap(acc, Rockring3D.parts(strip + "_" + String(Rockring3D.COLS[posmod(j, Rockring3D.COLS.size())])), Transform3D(Basis.IDENTITY, Vector3(ofs, 0.0, 0.0)),
			Vector4(-ofs, len - ofs, float(g["e0"]), float(g["e1"])), float(Rockring3D.CUT[strip]) * (-1.0 if int(g["side"]) == Rockring3D.Side.FLOOR else 1.0))
	var far := 0.0
	for p: Vector3 in acc[0]:
		if absf(p.y) > minf(Rockring3D.MITRE, 0.5 * len):
			continue
		for at_end in 2:
			var e := int(g["e1"] if at_end == 1 else g["e0"])
			if e == Rockring3D.End.INNER or e == Rockring3D.End.OUTER:
				far = maxf(far, (p.x - len if at_end == 1 else -p.x) - absf(p.y) * (1.0 if e == Rockring3D.End.INNER else -1.0))
	_check(far < 0.03, "%s: odcinek %d: przekrój wychodzi %.2f m za przekątną narożnika" % [id, i, far])

## (4) i (5): trójkąty w świecie (jak po shaderze) → punkty wycięte z kafli zasłonięte, komórki wnętrza wolne.
## `rows_open` — wiersze, w których komórki są otwarte (po zawale); ściana tła zawsze z `consts` (powstaje raz, z wierszy sprzed zawału).
func _check_section(id: String, consts: Dictionary, root: Node3D, segs: Array[Dictionary], boxes: Dictionary, rows_open: Array = []) -> void:
	var rows: Array = rows_open if not rows_open.is_empty() else consts["MAP"]
	var cover := {}                                                # Vector2i punktu siatki → true
	var need := {}
	for k: Vector2i in boxes:
		var o := Vector2(float(k.x) * T, -float(k.y + 1) * T)
		var nx := int(T / STEP)
		for iy in nx:
			for ix in nx:
				var p := Vector2(float(ix) + 0.5, float(iy) + 0.5) * STEP
				if not (boxes[k] as Array).any(func(b: Rect2) -> bool: return b.grow(0.001).has_point(p)):
					var w := o + p
					need[Vector2i(roundi(w.x / 0.01), roundi(w.y / 0.01))] = k
	_check(need.size() > 500, "%s: tylko %d punktów wyciętych" % [id, need.size()])
	var grid := {}                                                 # kubełek 0,5 m → punkty
	for q: Vector2i in need:
		var b := Vector2i(floori(float(q.x) / 50.0), floori(float(q.y) / 50.0))
		if not grid.has(b):
			grid[b] = []
		(grid[b] as Array).append(q)
	var mods := 0
	var tris := 0
	var inside := 0
	var worst := ""
	var length := {}                                               # strip|side|s → m pokryte modułami
	for n in root.get_children():
		var mi := n as MeshInstance3D
		_check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and mi.layers == 1, "%s: %s — warstwy %d, cień %d" % [id, mi.name, mi.layers, mi.cast_shadow])
		_check(String(mi.name).begins_with("RockRing"), "%s: dwa węzły o tej samej nazwie (silnik przemianował jeden na %s)" % [id, mi.name])
		var cap := String(mi.name).begins_with("RockRingCap_")
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var seg := Vector4(-1e3, 1e3, 3.0, 3.0)
		if cap:
			v = mi.transform * v
			var wide := (mi.transform * mi.mesh.get_aabb()).size.x
			_check(wide < Rockring3D.CHUNK + Rockring3D.MOD + 1.0, "%s: %s — kawałek przekroju szeroki na %.0f m" % [id, mi.name, wide])
		else:
			mods += 1
			var s: Variant = mi.get_instance_shader_parameter("seg")
			if s != null:
				seg = s
		var lo := seg.x - (Rockring3D._over(int(seg.z)) if int(seg.z) != Rockring3D.End.FREE else 0.0)
		var hi := seg.y + (Rockring3D._over(int(seg.w)) if int(seg.w) != Rockring3D.End.FREE else 0.0)
		for t in range(0, idx.size(), 3):                          # trójkąty przycięte do odcinka (w grze robi to `discard`) i odkształcone
			var poly := PackedVector3Array([v[idx[t]], v[idx[t + 1]], v[idx[t + 2]]])
			var x0 := minf(poly[0].x, minf(poly[1].x, poly[2].x))
			var x1 := maxf(poly[0].x, maxf(poly[1].x, poly[2].x))
			if not cap:
				if x1 <= lo or x0 >= hi:
					continue
				if x0 < lo:
					poly = Rockring3D._clip_x(poly, lo, 1.0)
				if x1 > hi:
					poly = Rockring3D._clip_x(poly, hi, -1.0)
				for i in poly.size():
					poly[i] = mi.transform * Rockring3D.bend(poly[i], seg)
			tris += 1
			for i in range(1, poly.size() - 1):
				_cover(poly[0], poly[i], poly[i + 1], grid, cover)
		for i in v.size():
			if not cap:
				if v[i].x < lo or v[i].x > hi:
					continue
				v[i] = mi.transform * Rockring3D.bend(v[i], seg)
			# skała w otwartej komórce: głębiej niż 1 cm od jej brzegów i przed ścianą tła
			if v[i].z > ZF + 0.002:
				inside += 1
				worst = "%s %s przed przekrojem" % [mi.name, v[i]]
			elif v[i].z > -2.2:
				var c := floori(v[i].x / T)
				var r := floori(-v[i].y / T)
				var f := Vector2(v[i].x - float(c) * T, -v[i].y - float(r) * T)
				if minf(minf(f.x, T - f.x), minf(f.y, T - f.y)) > 0.012 and _open(rows, Vector2i(c, r)):
					inside += 1
					worst = "%s %s w komórce (%d, %d)" % [mi.name, v[i], c, r]
	_check(inside == 0, "%s: %d wierzchołków skały w otworze albo przed przekrojem, np. %s" % [id, inside, worst])
	var wall := _wall_fields(consts["MAP"], consts)
	var behind := {}                                               # za płytą nawisu: skała wnętrza jaskini (`Caveskin3D`, `Cave3D._fill`)
	if not consts.get("CAVES", []).is_empty():
		_cave_cover(consts, grid, behind)
	var holes := 0
	for q: Vector2i in need:
		if not cover.has(q) and not (_to_open(rows, q) < BACK_DEPTH and behind.has(q)) and not (_to_open(rows, q) < BACK_DEPTH and wall.any(func(f: Rect2) -> bool: return f.has_point(Vector2(q) * 0.01))):
			holes += 1
			worst = "(%.2f, %.2f) w kaflu %s" % [float(q.x) * 0.01, float(q.y) * 0.01, need[q]]
	_check(holes == 0, "%s: dziury w przekroju: %d z %d punktów, np. %s" % [id, holes, need.size(), worst])
	for g: Dictionary in segs:
		length[g["strip"]] = float(length.get(g["strip"], 0.0)) + float(g["len"])
	print("%s: modułów %d, trójkątów %d tys., punktów przekroju %d, pasy %s m" % [id, mods, tris / 1000, need.size(), length])

## Punkty przekroju, za którymi leży skała jaskini w wychodni.
func _cave_cover(consts: Dictionary, grid: Dictionary, behind: Dictionary) -> void:
	var root := Node3D.new()
	Cave3D.build(root, consts["CAVES"], consts["MAP"])
	var tris := PackedVector3Array()
	var lods := {}
	for sfs: Array in Cave3D._cache_skin:
		for sf: Dictionary in sfs:
			for m: Dictionary in sf["mods"]:
				tris.append_array(NichesTest.skin_tris(sf, m, lods))
	for i in consts["CAVES"].size():
		tris.append_array((root.get_node("Cave%d" % i) as MeshInstance3D).mesh.get_faces())
	root.free()
	for t in range(0, tris.size(), 3):
		if (tris[t + 1] - tris[t]).cross(tris[t + 2] - tris[t]).z < 0.0:      # przodem do kamery
			_cover(tris[t], tris[t + 1], tris[t + 2], grid, behind)

## Pola modułów ściany tła (jak w `test_rockskin.gd`).
func _wall_fields(rows: Array, consts: Dictionary) -> Array[Rect2]:
	var root := Node3D.new()
	Rockskin3D.build(root, rows, consts["FRONT"], consts.get("NICHES", []))
	var out: Array[Rect2] = []
	for n in root.get_children():
		if n is MeshInstance3D:
			out.append(RockskinTest.field(n))
	root.free()
	return out

## Odległość (m) punktu siatki od najbliższej otwartej komórki.
func _to_open(rows: Array, q: Vector2i) -> float:
	var p := Vector2(q) * 0.01
	var k := Vector2i(floori(p.x / T), floori(-p.y / T))
	var d := INF
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var o := k + Vector2i(dx, dy)
			if _open(rows, o):
				d = minf(d, Rockskin3D._dist(p, Rect2(float(o.x) * T, -float(o.y + 1) * T, T, T)))
	return d

## Punkty siatki zasłonięte trójkątem w rzucie na płaszczyznę przekroju.
func _cover(a: Vector3, b: Vector3, c: Vector3, grid: Dictionary, cover: Dictionary) -> void:
	var x0 := minf(a.x, minf(b.x, c.x))
	var x1 := maxf(a.x, maxf(b.x, c.x))
	var y0 := minf(a.y, minf(b.y, c.y))
	var y1 := maxf(a.y, maxf(b.y, c.y))
	var den := (b.y - c.y) * (a.x - c.x) + (c.x - b.x) * (a.y - c.y)
	if absf(den) < 1e-9:
		return
	for gx in range(floori(x0 * 2.0), floori(x1 * 2.0) + 1):
		for gy in range(floori(y0 * 2.0), floori(y1 * 2.0) + 1):
			var pts: Variant = grid.get(Vector2i(gx, gy))
			if pts == null:
				continue
			for q: Vector2i in pts:
				var px := float(q.x) * 0.01
				var py := float(q.y) * 0.01
				if px < x0 or px > x1 or py < y0 or py > y1 or cover.has(q):
					continue
				var l1 := ((b.y - c.y) * (px - c.x) + (c.x - b.x) * (py - c.y)) / den
				var l2 := ((c.y - a.y) * (px - c.x) + (a.x - c.x) * (py - c.y)) / den
				if l1 >= -0.001 and l2 >= -0.001 and l1 + l2 <= 1.001:
					cover[q] = true

## (6) ślady na przekroju; kafle z pasem bez nadgryzionej krawędzi starego typu (`RockMat3D._erode_bits`).
func _check_marks(id: String, rows: Array, boxes: Dictionary) -> void:
	Level3D.set_skin({}, boxes)
	var root := Node3D.new()
	Level3D.build_level(root, rows)
	Decal3D.build_decals(root, rows)
	Wetland3D.build_liquid_props(root, rows)
	var over := 0
	for n in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mi := n as MultiMeshInstance3D
		for i in mi.multimesh.instance_count:
			var o := mi.multimesh.get_instance_transform(i).origin
			if String(mi.name).begins_with("Decals_") and o.z > 0.0:
				over += 1 if boxes.has(Vector2i(floori(o.x / T), floori(-o.y / T))) else 0
	_check(over == 0, "%s: %d śladów na odłupanej krawędzi przekroju" % [id, over])
	for k: Vector2i in boxes:
		_check(RockMat3D._erode_bits(rows, k.x, k.y, {}) == 0, "%s: kafel %s przycięty i nadgryziony naraz" % [id, k])
	root.free()
	Level3D.set_skin({})

## (10) krawędzie szybów i włazów: koniec BUTT na linii kafla, pełny brzeg kafla narożnego, żaden kafel nad krawędzią otworu płaski.
func _check_lips(id: String, consts: Dictionary, segs: Array[Dictionary], boxes: Dictionary) -> void:
	var rows: Array = consts["MAP"]
	var got: Array = []
	var walls: Array = []
	var rim := Rockring3D.RIM
	for g: Dictionary in segs:
		var ed: Array = g["edges"]
		var d := float(Rockring3D.CUT[g["strip"]])
		for end in 2:
			if not bool(g.get("lip%d" % end, false)):
				continue
			var e: Vector3i = ed[0] if end == 0 else ed[-1]
			(got if int(g["side"]) == Rockring3D.Side.FLOOR else walls).append([e, end])
			_check(int(g["e%d" % end]) == Rockring3D.End.BUTT, "%s: krawędź otworu %s bez BUTT" % [id, e])
			var seg := Vector4(0.0, float(g["len"]), float(g["e0"]), float(g["e1"]))
			var into := -1.0 if String(g["strip"]).ends_with("floor") else 1.0
			for z: float in [-2.3, 0.0, 0.6, 1.05]:
				for y: float in [0.1, 0.25]:
					var q := Rockring3D.bend(Vector3(seg.x if end == 0 else seg.y, y * into, z), seg)
					_check(absf(q.y) < 0.001, "%s: koniec przy otworze %s %.3f m od linii kafla" % [id, e, q.y])
			var inside := Vector2.ZERO                                 # punkt pełnego brzegu i punkt tuż za nim (m od lewego dolnego rogu kafla)
			var cut_in := Vector2.ZERO
			match e.z:
				Rockring3D.Side.FLOOR:
					inside = Vector2(rim * 0.5 if end == 0 else T - rim * 0.5, T - rim * 0.5)
					cut_in = Vector2(rim + 0.05 if end == 0 else T - rim - 0.05, T - d * 0.5)
				Rockring3D.Side.LEFT:
					inside = Vector2(T - rim * 0.5, rim * 0.5 if end == 0 else T - rim * 0.5)
					cut_in = Vector2(T - d * 0.5, rim + 0.05 if end == 0 else T - rim - 0.05)
				Rockring3D.Side.RIGHT:
					inside = Vector2(rim * 0.5, T - rim * 0.5 if end == 0 else rim * 0.5)
					cut_in = Vector2(d * 0.5, T - rim - 0.05 if end == 0 else rim + 0.05)
			var k := Rockring3D.solid_of(e)
			var rest: Array = boxes.get(k, [])
			_check(rest.any(func(b: Rect2) -> bool: return b.has_point(inside)), "%s: kafel %s bez pełnego brzegu przy otworze" % [id, k])
			_check(not rest.any(func(b: Rect2) -> bool: return b.has_point(cut_in)), "%s: kafel %s nieprzycięty za brzegiem" % [id, k])
	got.sort()
	walls.sort()
	var key := id.get_slice(" ", 0)
	_check(got == WANT_LIP.get(key, []), "%s: krawędzie otworów %s zamiast %s" % [id, got, WANT_LIP.get(key, [])])
	_check(walls == WANT_WALL_LIP.get(key, []), "%s: boki przy otworach %s zamiast %s" % [id, walls, WANT_WALL_LIP.get(key, [])])
	var have := {}
	for g: Dictionary in segs:
		for e: Vector3i in g["edges"]:
			have[e] = true
	var missing: Array = []                                        # narożnik zewnętrzny podłoga → bok poza strefami bez pasa
	for a: Dictionary in Rockskin3D.plan(consts["FRONT"], rows):
		for o: Vector2i in a["cells"]:
			if Rockskin3D.in_zone(o.x, o.y):
				continue
			var e := Vector3i(o.x, o.y, Rockring3D.Side.FLOOR)
			var k := Rockring3D.solid_of(e)
			if _open(rows, k) or not Rockring3D._mat(rows, k) in ["R", "C"]:
				continue
			for step: int in [-1, 1]:
				var l: Array = Rockring3D._link(rows, _crates, e, step)
				if int(l[1]) == -1 and not Rockskin3D.in_zone((l[0] as Vector3i).x, (l[0] as Vector3i).y) and not have.has(e):
					missing.append(e)
	_check(missing.is_empty(), "%s: płaskie kafle nad krawędzią otworu %s" % [id, missing])
	print("%s: krawędzie otworów %s, boki %s" % [id, got, walls])

## Położenie krawędzi we wzorze: krawędź → [m wzdłuż wzoru, pas] (początek odcinka przy krawędzi szybu leży RIM dalej, `lip0`).
func _edge_pos(segs: Array[Dictionary]) -> Dictionary:
	var out := {}
	for g: Dictionary in segs:
		var es: Array = g["edges"]
		var s := float(g["s"]) - (Rockring3D.RIM if bool(g.get("lip0", false)) else 0.0)
		for j in es.size():
			out[es[j]] = [s + float(j) * T, g["strip"]]
	return out

## (11) boki betonowych szybów: pasy od tunelu do wylotu, wzór reszty pasów w miejscu, mur w tle, płyty muru pod betonem.
func _check_shafts(maps: Dictionary) -> void:
	for id: String in maps:
		var consts: Dictionary = maps[id]
		var rows: Array = consts["MAP"]
		var front: Array = consts["FRONT"]
		RockskinTest.setup(consts)
		_crates = Rockskin3D._crates(rows)
		Rockskin3D._plan.erase("segments")
		Rockring3D.no_shafts = true
		var base := Rockring3D.segments(rows, front)
		_check(Rockring3D.plates(rows, front).is_empty(), "%s: płyty muru poszerzone bez pasów szybów" % id)
		Rockskin3D._plan.erase("segments")
		Rockring3D.no_shafts = false
		var segs := Rockring3D.segments(rows, front)
		var pb := _edge_pos(base)
		var pn := _edge_pos(segs)
		var moved := 0
		for e: Vector3i in pb:
			if not pn.has(e) or absf(float(pn[e][0]) - float(pb[e][0])) > 0.001 or pn[e][1] != pb[e][1]:
				moved += 1
		_check(moved == 0, "%s: %d krawędzi pasów zmieniło miejsce we wzorze przez szyby" % [id, moved])
		var fresh := {}
		for e: Vector3i in pn:
			if not pb.has(e):
				fresh[e] = true
		var want_n := SHAFT_EDGES if id == "z1_m3" else 0
		_check(fresh.size() == want_n, "%s: %d krawędzi szybów zamiast %d" % [id, fresh.size(), want_n])
		var skin := Rockskin3D.cells(front, rows)
		var want_pl := {}
		var got: Array = []
		for g: Dictionary in segs:
			var es: Array = g["edges"]
			if not es.any(func(e: Vector3i) -> bool: return fresh.has(e)):
				continue
			var e0: Vector3i = es[0]
			var e1: Vector3i = es[-1]
			got.append([int(g["side"]), Vector2i(e0.x, e0.y), Vector2i(e1.x, e1.y), int(g["e0"]), int(g["e1"])])
			_check(g["mat"] == "C" and g["strip"] == "croof", "%s: bok szybu %s z pasa %s" % [id, e0, g["strip"]])
			for e: Vector3i in es:
				if fresh.has(e):
					var k := Vector2i(e.x, e.y)
					_check(not skin.has(k), "%s: komórka szybu %s w skórze skały (mur w tle zniknie)" % [id, k])
					_check(Shell3D.back_wall_at(rows, k.x, k.y), "%s: komórka szybu %s bez muru w tle" % [id, k])
					want_pl[k] = Vector2(Rockring3D.PLATE_IN, 0.0) if e.z == Rockring3D.Side.LEFT else Vector2(0.0, Rockring3D.PLATE_IN)
			var s0 := float(g["s"])                                    # beton przy ścianie tła płytszy niż zakład płyty muru
			var s1 := s0 + float(g["len"])
			var worst := 0.0
			for i in range(floori(s0 / Rockring3D.MOD), floori(s1 / Rockring3D.MOD) + 1):
				var part := Rockring3D.parts("croof_" + String(Rockring3D.COLS[posmod(i, Rockring3D.COLS.size())]))
				var seg := Vector4(s0 - float(i) * Rockring3D.MOD, s1 - float(i) * Rockring3D.MOD, float(g["e0"]), float(g["e1"]))
				for p: Vector3 in (part["skin"] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					if p.z >= -2.15 and p.z <= -2.05 and p.x >= seg.x and p.x <= seg.y:
						worst = maxf(worst, Rockring3D.bend(p, seg).y)
			_check(worst < Rockring3D.PLATE_IN - 0.02, "%s: beton szybu %s cofa się przy ścianie tła o %.2f m, płyta muru zachodzi %.2f m" % [id, e0, worst, Rockring3D.PLATE_IN])
		got.sort()
		_check(got == WANT_SHAFT[id], "%s: boki szybów %s zamiast %s" % [id, got, WANT_SHAFT[id]])
		var pl := Rockring3D.plates(rows, front)
		_check(pl == want_pl, "%s: płyty muru %s zamiast %s" % [id, pl, want_pl])
		if id == "z1_m3":
			for k: Vector2i in [Vector2i(97, 30), Vector2i(154, 30), Vector2i(40, 27)]:
				_check(not skin.has(k) and Shell3D.back_wall_at(rows, k.x, k.y), "%s: w środku szybu %s nie ma muru w tle" % [id, k])
		print("%s: szyby — krawędzi %d, odcinków %d, płyt muru %d" % [id, fresh.size(), got.size(), pl.size()])

## (13) wolne końce dwóch odcinków przy sobie (ta sama strona, sąsiednie krawędzie): brzeg za końcem nad zejściem sąsiada.
func _check_flaps(id: String, segs: Array[Dictionary]) -> void:
	var ends: Array = []                                       # [strona, krawędź] wolnych końców
	for g in segs:
		var es: Array = g["edges"]
		if int(g["e0"]) == Rockring3D.End.FREE:
			ends.append(es[0])
		if int(g["e1"]) == Rockring3D.End.FREE:
			ends.append(es[-1])
	var got: Array = []
	for a in ends.size():
		for b in range(a + 1, ends.size()):
			var ea: Vector3i = ends[a]
			var eb: Vector3i = ends[b]
			if ea.z == eb.z and absi(ea.x - eb.x) + absi(ea.y - eb.y) == 1:
				var p := [Vector2i(ea.x, ea.y), Vector2i(eb.x, eb.y)]
				p.sort()
				got.append([ea.z, p[0], p[1]])
	got.sort()
	for w: Array in WANT_FLAPS.get(id, []):
		_check(got.has(w), "%s: brak styku dwóch wolnych końców %s" % [id, w])
	print("%s: styki wolnych końców %s" % [id, got])

## (13) shader modułu przy końcu odcinka (wariant ENDS, jak w grze z `material`): brzeg za wolnym końcem — x przed początkiem przy
## FREE na początku, za końcem przy FREE na końcu — wyżej o co najmniej 1,5 mm; podstawione stałe, shader się kompiluje (pusta lista
## uniformów to błąd kompilacji, nawet bez okna).
func _check_flap_shader() -> void:
	var fz := Rockring3D.FLAP_Z
	_check(fz.y - fz.x >= 0.0015, "brzeg za wolnym końcem tylko %.1f mm nad zejściem sąsiada (migotanie)" % ((fz.y - fz.x) * 1000.0))
	var sh := Rockring3D.material("roof_" + String(Rockring3D.COLS[0]), "roof", true).shader
	var c := "vec2(%.4f, %.4f)" % [fz.x, fz.y]
	_check(not sh.code.contains("FLAPZ_C") and sh.code.contains("past ? %s.y : %s.x" % [c, c]), "shader pasów bez podniesionego brzegu za wolnym końcem (stała FLAP_Z niepodstawiona)")
	_check(sh.code.contains("bool past = (seg.z < 0.5 && v_p.x < seg.x) || (seg.w < 0.5 && v_p.x > seg.y);"), "shader pasów: brzeg za wolnym końcem liczony nie po tej stronie końca")
	_check(not sh.get_shader_uniform_list().is_empty(), "shader pasów (ENDS) się nie kompiluje")

## (12) pomosty oparte o pas boku: pas pod końcem pokładu płytszy, parametry węzłów zgodne z odcinkiem.
func _check_decks(id: String, segs: Array[Dictionary], root: Node3D) -> void:
	_check(Rockring3D.DECK_Z.y + Level3D.deck_half("-") < Level3D.DEPTH_FRONT - 0.05, "pomosty: spłycenie sięga wargi przekroju")
	var want := {}                                                 # nazwa węzła → [decks, deck_z]
	var n := 0
	var worst := 0.0
	var at := ""
	for j in segs.size():
		var g := segs[j]
		var dl: Array = g.get("decks", [])
		n += dl.size()
		if dl.is_empty():
			continue
		_check(int(g["side"]) == Rockring3D.Side.LEFT or int(g["side"]) == Rockring3D.Side.RIGHT, "%s: pomost na pasie strony %d" % [id, g["side"]])
		var s0 := float(g["s"])
		var s1 := s0 + float(g["len"])
		for i in range(floori((s0 - Rockring3D._over(int(g["e0"]))) / Rockring3D.MOD), floori((s1 + Rockring3D._over(int(g["e1"]))) / Rockring3D.MOD) + 1):
			var seg := Vector4(s0 - float(i) * Rockring3D.MOD, s1 - float(i) * Rockring3D.MOD, float(g["e0"]), float(g["e1"]))
			var near: Array[Vector2] = []
			for dk: Vector2 in dl:
				if seg.x + dk.x > -1.0 and seg.x + dk.x < Rockring3D.MOD + 1.0:
					near.append(dk)
			if near.is_empty():
				continue
			_check(near.size() <= 4, "%s: %d pomostów na jednym module odcinka %d" % [id, near.size(), j])
			var dv := Vector4(1e4, 1e4, 1e4, 1e4)
			var dz := 0.0
			for q in mini(near.size(), 4):
				dv[q] = seg.x + near[q].x
				dz = maxf(dz, near[q].y)
			want["RockRing_%d_%s_%d" % [j, g["strip"], i]] = [dv, dz]
			var part := Rockring3D.parts(String(g["strip"]) + "_" + String(Rockring3D.COLS[posmod(i, Rockring3D.COLS.size())]))
			for p: Vector3 in (part["skin"] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				for dk: Vector2 in near:
					if absf(p.x - seg.x - dk.x) <= Rockring3D.DECK_HH and absf(p.z) <= dk.y:
						var q := Rockring3D.bend(Vector3(p.x, p.y * Rockring3D.deck_k(p, dv, dz), p.z), seg)
						if q.y > worst:
							worst = q.y
							at = "%s %.2f m" % [(g["edges"] as Array)[0], dk.x]
	_check(n == WANT_DECKS[id.get_slice(" ", 0)], "%s: %d styków pomostów z pasem zamiast %d" % [id, n, WANT_DECKS[id.get_slice(" ", 0)]])
	_check(worst < DECK_GAP, "%s: koniec pokładu %.1f cm od pasa (%s)" % [id, worst * 100.0, at])
	var seen := 0
	for c in root.get_children():
		var w: Variant = want.get(String(c.name))
		var dv: Variant = (c as GeometryInstance3D).get_instance_shader_parameter("decks") if c is GeometryInstance3D else null
		if w == null:
			_check(dv == null or (dv as Vector4).x > 1e3, "%s: węzeł %s ma pomosty, których odcinek nie ma" % [id, c.name])
			continue
		seen += 1
		_check(dv is Vector4 and (dv as Vector4).is_equal_approx(w[0]), "%s: węzeł %s pomosty %s zamiast %s" % [id, c.name, dv, w[0]])
		_check(is_equal_approx(float((c as GeometryInstance3D).get_instance_shader_parameter("deck_z")), float(w[1])), "%s: węzeł %s głębokość pomostu" % [id, c.name])
	_check(seen == want.size(), "%s: %d z %d modułów z pomostami zbudowanych" % [id, seen, want.size()])
	print("%s: pomosty — styków %d, modułów %d, koniec pokładu najdalej %.1f cm od pasa (%s)" % [id, n, want.size(), worst * 100.0, at])
