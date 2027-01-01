extends RefCounted
## Budynki 3D z mapy (wariant C: posterunek, Skład i hala Żyły 1.3, hala stacji i pompownia 1.2, kryjówka, hala Pijawki B1; typ w `KINDS`: „bunker” — cały żelbet, „hall” — szkielet z cegłą, „vault” — bunkier w skale, „shed” — hala z blachy; stropy pięter z klucza "floors"). Wpis FRONT z przekrojem i kluczem "build" (`Shell3D.buildings`) dostaje bryłę
## w prawdziwych wymiarach zamiast pudeł kafli 1,31 m: płaski stropodach żelbetowy 0,25 m na górze kafla dachu z żebrami i podciągami
## do dolnej krawędzi kafla (Skoczek dalej wisi „pod sufitem”), attyka, ściany szczytowe 0,4 m z pilastrami, cokołem, okapem i oknami
## w głębi, drzwi w ościeżnicach w pasie gry (skrzydła otwarte na lico zewnętrzne, brama — skrzydło przesuwne na szynie), słupy co 4–6 m (albo w kolumnach z klucza "bays" wpisu) przy ścianie tylnej i w płaszczyźnie przekroju (nie w pasie gry), żelbetowa
## ściana tylna. Wszystko, co przecina płaszczyzna przekroju z = SHELL_Z, ma tam jednolity materiał przekroju (`cut`).
## Tylko widok: kolizja, zniszczenia i pierwszy plan zostają na kaflach mapy. Budowane w warstwie świata, w jednym węźle na budynek.
const Level3D := preload("res://scripts/level3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const DigEntrance3D := preload("res://scripts/dig_entrance3d.gd")
const DoorHint3D := preload("res://scripts/door_hint3d.gd")

const SLAB := 0.25                         ## m: grubość płyty stropodachu (góra = góra kafla dachu, po której się chodzi)
const WALL := 0.4                          ## m: ściany szczytowe
const BACK := 0.3                          ## m: ściana tylna (lico jak dawny mur tła: z = −2,1)
const COL := 0.4                           ## m: przekrój słupa
const BAY := 5.0                           ## m: docelowy rozstaw słupów (na granicach kafli)
const GIRDER := 0.4                        ## m: szerokość podciągu nad słupami
const FLAT := ["wall", "roof"]             ## tekstury ścian bez fazy krawędzi (cegła, blacha): mur składa się z rzędów pudeł po kaflu, a faza na ich
                                           ## styku dawała ciemny rowek co 1,31 m; w betonie zostaje, bo czyta się jak ślad szalunku
const RIB := 0.16                          ## m: szerokość żebra stropu (co kafel)
const EAVE := 0.3                          ## m: okap płyty poza lico ścian szczytowych i tylnej
const FASCIA := 0.45                       ## m: wysokość czoła okapu (od góry płyty w dół)
const PARAPET := [0.55, 0.2]               ## m: attyka — wysokość nad dachem i grubość
const ROOF_GAP := [-1.25, 1.35]            ## m: przerwa w bocznej attyce nad pasem gry (wejście na dach z boku)
const PLINTH := [0.55, 0.06, 0.3]          ## m: cokół — wysokość nad podłogą, wysunięcie, zejście pod grunt
const PILASTER := [0.5, 0.12]              ## m: pilaster na licu zewnętrznym — szerokość, wysunięcie
const DOOR_HW := {"door": 0.95, "gate": 1.4, "window": 0.95, "hole": 0.95}   ## m: połowa szerokości otworu w pasie gry (w osi z)
const JAMB := 0.1                          ## m: ościeżnica stalowa
const LEAF_X := 0.07                       ## m: skrzydło drzwi i bramy od lica zewnętrznego (przed cokołem wysuniętym o PLINTH[1])
const LEAF_T := 0.05                       ## m: grubość skrzydła
const PIL_GAP := 0.06                      ## m: odstęp pilastra od otwartego skrzydła
const RAIL_X := [0.13, 0.21]               ## m: szyna bramy przesuwnej od lica (przed pilastrem wysuniętym o PILASTER[1])
const WIN := [1.0, 2.35, 1.5]              ## m: okno w głębi ściany szczytowej — parapet nad podłogą, nadproże, szerokość
const CUT := 0.012                         ## m: grubość nakładki przekroju przed płaszczyzną SHELL_Z

const RAIL_OCC_Z := 0.8                  ## m: bryła zasłania balustradę antresoli tylko, gdy sięga przed nią (poręcz na z ≈ 0,6)
const CHAMFER := 0.025                     ## m: faza krawędzi brył betonowych (mniejsza przy cienkich elementach)
## Cokół pod maszynę (`Shell3D._plan_building` "plinths"): beton od ściany tylnej do PED_Z — za światłem latarki (z ok. 0,55 m), więc jego przód
## w nim widać. Pudło kafla sięga 1,1 m przed oś gry i z kamery było czarną dziurą w podłodze. U dołu odsadzka, pod górną krawędzią pas
## ostrzegawczy na przodzie i na bokach, aż do PED_BACK: krawędź, na którą się wskakuje i o którą staje szarża.
const PED_Z := 0.42                        ## m: lico przednie
const PED_BACK := -0.9                     ## m: pas ostrzegawczy na bokach sięga do tej głębokości
const PED_FOOT := Vector2(0.14, 0.16)      ## m: odsadzka — wysunięcie i wysokość
const PED_TAPE := Vector3(0.18, 0.12, 0.006)   ## m: pole pasa — długość, wysokość, grubość farby
const PED_TAPE_TOP := 0.05                 ## m: pas zaczyna się tyle pod krawędzią (niżej niż faza)

## Materiały typu budynku: [klucz tekstury (`world_pbr_import.py`: Poly Haven po gradingu gry), powtórzeń na metr, kolor zastępczy, przyciemnienie,
## warstwa brudu (`Level3D.make_pbr`: plamy i zacieki ok. 14 m w rzucie świata, jak na reszcie betonu mapy)].
## Ściany i słupy: warstwy betonowania; płyta i belki: goły beton z panelami; przekrój: gruboziarnisty; cokół: brudny (porównanie 11 kandydatów 2026-11-09).
const KINDS := {
	"bunker": {"wall": ["bld_wall", 0.5, Color(0.30, 0.31, 0.33), 0.9, "stone"], "slab": ["bld_slab", 0.25, Color(0.30, 0.31, 0.33), 0.9, "stone"],
			"back": ["bld_wall", 0.5, Color(0.22, 0.23, 0.24), 0.8, "stone"], "cut": ["bld_cut", 1.0 / 2.4, Color(0.36, 0.35, 0.335), 0.9, ""],
			"plinth": ["bld_plinth", 1.0 / 2.16, Color(0.17, 0.17, 0.18), 0.9, "organic"]},
	# hala (Skład 1.3, hala stacji 1.2): żelbetowy szkielet (słupy, pilastry, strop) z wypełnieniem z cegły — ta sama cegła co mury mapy
	"hall": {"wall": ["wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, "stone"], "col": ["bld_wall", 0.5, Color(0.30, 0.31, 0.33), 0.9, "stone"],
			"slab": ["bld_slab", 0.25, Color(0.30, 0.31, 0.33), 0.9, "stone"], "back": ["wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.85, "stone"],
			"cut": ["bld_cut", 1.0 / 2.4, Color(0.36, 0.35, 0.335), 0.9, ""], "plinth": ["bld_plinth", 1.0 / 2.16, Color(0.17, 0.17, 0.18), 0.9, "organic"]},
	# bunkier w skale (kryjówka, zalana hala B1): materiały jak „hall” (żelbetowy szkielet, ciepła cegła ścian — tu jest bezpiecznie), ale zakopany (`buried`):
	# bez okapu, attyki, cokołu, pilastrów i okien; strop z otworami szybów (kafle wiersza dachu poza murem), słupy z dala od otworów w stropie
	# i w podłodze; kondygnacje to osobne wpisy jeden nad drugim (strop dolnej jest podłogą górnej)
	"vault": {"wall": ["wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, "stone"], "col": ["bld_wall", 0.5, Color(0.30, 0.31, 0.33), 0.9, "stone"],
			"slab": ["bld_slab", 0.25, Color(0.30, 0.31, 0.33), 0.9, "stone"], "back": ["wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.85, "stone"],
			"cut": ["bld_cut", 1.0 / 2.4, Color(0.36, 0.35, 0.335), 0.9, ""], "plinth": ["bld_plinth", 1.0 / 2.16, Color(0.17, 0.17, 0.18), 0.9, "organic"],
			"buried": true},
	# hala z blachy (hala Żyły 1.3, dawny tartak): stalowy szkielet (słupy, podciągi, płatwie zamiast żeber), ściany i dach z rdzawej blachy
	# falistej (ta sama co dachy szop), bez attyki; cokół i przekrój jak w innych budynkach. Klucz części (np. "beam") nadpisuje rolę.
	"shed": {"wall": ["roof", 0.25, Color(0.30, 0.22, 0.20), 0.55, ""], "col": ["metal", 0.4, Color(0.28, 0.30, 0.34), 0.75, "rust"],
			"slab": ["roof", 0.25, Color(0.30, 0.22, 0.20), 0.5, ""], "beam": ["metal", 0.4, Color(0.28, 0.30, 0.34), 0.7, "rust"],
			"back": ["roof", 0.25, Color(0.30, 0.22, 0.20), 0.5, ""], "cut": ["bld_cut", 1.0 / 2.4, Color(0.36, 0.35, 0.335), 0.9, ""],
			"plinth": ["bld_plinth", 1.0 / 2.16, Color(0.17, 0.17, 0.18), 0.9, "organic"], "parapet": false},
}
## Klucz części → rola materiału (rola „col” bez wpisu w typie bierze materiał ścian); części z siatką fazowaną i UV na element (`_box_mesh`) — w `SOLO` każda bryła z własnym przesunięciem tekstury
## (słup, belka, pilaster czytają się jako osobne elementy), reszta w UV świata (kawałki muru wokół otworów łączą się bez szwu).
const ROLE := {"wall": "wall", "col": "col", "slab": "slab", "beam": "slab", "back": "back", "plinth": "plinth"}
const SOLO := ["col", "beam"]

## Materiał roli z UV siatki w metrach (`uv1_scale` = powtórzeń na metr), bez rzutowania triplanarnego.
static func _uv_mat(spec: Array) -> Material:
	var m := _tinted(spec)
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(float(spec[1]), float(spec[1]), 1.0)
	return m

## Kopia materiału z `make_pbr` (wspólna pamięć podręczna) z przyciemnieniem albedo; warstwa brudu („detail” na UV2) zostaje w rzucie świata.
static func _tinted(spec: Array) -> StandardMaterial3D:
	var m := Level3D.make_pbr(String(spec[0]), float(spec[1]), spec[2], 0.95, 1.0, 1.0, false, String(spec[4])).duplicate() as StandardMaterial3D
	var k := float(spec[3])
	m.albedo_color = Color(k, k, k)
	return m

## Wszystkie budynki z ostatniego `Shell3D.set_shells`. Zwraca liczbę skrzynek (test).
static func build(parent: Node3D, rows: Array) -> int:
	var n := 0
	for b: Dictionary in Shell3D.buildings:
		var node := Node3D.new()
		node.name = "Building3D_%d_%d" % [int(b["c0"]), int(b["r0"])]
		parent.add_child(node)
		n += build_one(node, b, rows)
		mark_col_spans(b, rows)
	var walls := {}                                              # ściany tła w materiale budynku poza obrysem (`Shell3D.bld_walls`, piwniczka 1.3)
	for k: Vector2i in Shell3D.bld_walls:
		var kind := String(Shell3D.bld_walls[k])
		if not walls.has(kind):
			walls[kind] = []
		(walls[kind] as Array).append(Transform3D(Basis.from_scale(Vector3(Level3D.T, Level3D.T, 0.3)), Level3D.cell_pos(k.x, k.y) + Vector3(0.0, 0.0, -Level3D.DEPTH_BACK + 0.15)))
	for kind: String in walls:
		var spec: Dictionary = KINDS.get(kind, KINDS["bunker"])
		Level3D._multimesh(parent, BoxMesh.new(), walls[kind], _tinted(spec.get("back", spec["wall"])), false)
		n += (walls[kind] as Array).size()
	Shell3D.set_rail_occluders(parent, rail_occluders(rows))
	return n

## Bryły świata, które mogą stać między balustradą antresoli a kamerą (`Shell3D.set_rail_occluders`): słupy i ściany budynków sięgające przed
## płaszczyznę balustrady (pilastry, ściany szczytowe) i płyty stropu i podłogi wpisów z przekrojem (`Shell3D.shell_bands`). Słupów przekroju
## tu nie ma: rysuje je ta sama kamera graczy co balustradę (`Front3D.build_cut_cols`), więc zasłania ją zwykły test głębi — a tam, gdzie słup
## gaśnie na sylwetce, poręcz za nim ma być widać.
## Balustradę rysuje kamera graczy nad obrazem świata — bez testu tych brył poręcz wypadała przed słupem przekroju.
static func rail_occluders(rows: Array) -> Array:
	var T := Level3D.T
	var out: Array = []
	for b: Dictionary in Shell3D.buildings:
		var p := parts(b, rows)
		for k in ["col", "wall"]:
			for xf: Transform3D in (p[k] as Array):
				var sz := xf.basis.get_scale()
				var bx := AABB(xf.origin - sz * 0.5, sz)
				if bx.end.z > RAIL_OCC_Z:
					out.append(bx)
	for e: Dictionary in Shell3D.shell_bands:
		if bool(e.get("near", false)):
			continue
		for r: int in [int(e["r0"]), int(e["r1"])]:
			out.append(AABB(Vector3(float(int(e["c0"])) * T, -float(r + 1) * T, Level3D.DEPTH_FRONT),
					Vector3(float(int(e["c1"]) - int(e["c0"]) + 1) * T, T, Shell3D.SHELL_Z - Level3D.DEPTH_FRONT)))
	return out

## Słupy budynku `b` przy ścianie tylnej (wysokie skrzynki "col" wewnątrz obrysu, bez cokołów, pilastrów na licu zewnętrznym i słupów przekroju)
## → `Shell3D.bld_col_spans` [x0, x1 (m), r0, r1 (wiersze tła, r1 wyłącznie)]: dekal, w którego środek wchodzi słup, nie jest rysowany.
static func mark_col_spans(b: Dictionary, rows: Array) -> void:
	var T := Level3D.T
	var xa := float(int(b["c0"]) + 1) * T
	var xb := float(int(b["c1"])) * T
	for xf: Transform3D in (parts(b, rows)["col"] as Array):
		var sz := xf.basis.get_scale()
		var x0 := xf.origin.x - sz.x * 0.5
		var x1 := xf.origin.x + sz.x * 0.5
		if sz.y < 1.5 * T or x1 <= xa or x0 >= xb or xf.origin.z > 0.0:      # cokół maszyny (kafel) nie zasłania napisów nad sobą
			continue
		Shell3D.bld_col_spans.append(Vector4(x0, x1, float(int(b["r0"]) + 1), float(int(b["r1"]))))

## Skrzynki budynku `b` jako {materiał: [Transform3D pudła 1×1×1]} — osobno od budowy węzłów, żeby test sprawdził wymiary bez renderu.
static func parts(b: Dictionary, rows: Array) -> Dictionary:
	var T := Level3D.T
	var c0 := int(b["c0"])
	var c1 := int(b["c1"])
	var x0 := float(c0) * T
	var x1 := float(c1 + 1) * T
	var yf := -float(int(b["r1"])) * T                      # podłoga (góra kafla podłogi)
	var yr := -float(int(b["r0"])) * T                      # góra dachu
	var yc := -float(int(b["r0"]) + 1) * T                  # spód kafla dachu: spód żeber i podciągów
	var ys := yr - SLAB                                     # spód płyty
	var zb := -Level3D.DEPTH_BACK
	var zc := Level3D.DEPTH_FRONT if b.get("near", false) else Shell3D.SHELL_Z
	var r0 := int(b["r0"])
	var r1 := int(b["r1"])
	var spec: Dictionary = KINDS.get(String(b["kind"]), KINDS["bunker"])
	var buried := bool(spec.get("buried", false))
	var parapet := not buried and bool(spec.get("parapet", true))
	var solid := func(c: int, r: int) -> bool: return Level3D._ch(rows, c, r) in Shell3D.BLD_CH
	var gaps: Array = []                                    # otwory w stropie (szyby, pomosty w wierszu dachu): [x0, x1]
	for c in range(c0, c1 + 1):
		if not solid.call(c, r0):
			if not gaps.is_empty() and is_equal_approx(float(gaps[-1][1]), float(c) * T):
				gaps[-1][1] = float(c + 1) * T
			else:
				gaps.append([float(c) * T, float(c + 1) * T])
	var in_gap := func(xa: float, xb: float) -> bool:
		for g: Array in gaps:
			if xb > float(g[0]) + 0.001 and xa < float(g[1]) - 0.001:
				return true
		return false
	var spans := func(xa: float, xb: float) -> Array:         # odcinki [xa, xb] bez otworów stropu
		var res: Array = []
		var x := xa
		for g: Array in gaps:
			if float(g[0]) > x:
				res.append([x, minf(float(g[0]), xb)])
			x = maxf(x, float(g[1]))
		if x < xb:
			res.append([x, xb])
		return res
	var out := {"wall": [], "col": [], "slab": [], "beam": [], "back": [], "plinth": [], "steel": [], "leaf": [], "glass": [], "cut": [], "cutcol": [],
			"dwood": [], "dmetal": [], "dsteel": [], "dyel": [], "dblk": []}
	var box := func(key: String, a: Vector3, b2: Vector3) -> void:
		if absf(b2.x - a.x) < 0.001 or absf(b2.y - a.y) < 0.001 or absf(b2.z - a.z) < 0.001:
			return
		(out[key] as Array).append(Timber3D._span_box(a, b2))
		if maxf(a.z, b2.z) >= zc - 0.001 and key != "cut" and key != "cutcol":   # przecięte płaszczyzną przekroju: nakładka z materiałem przekroju
			# (słup przekroju ma ją w `Front3D.build_cut_cols`)
			(out["cut"] as Array).append(Timber3D._span_box(Vector3(a.x, a.y, zc), Vector3(b2.x, b2.y, zc + CUT)))
	# stropodach: płyta z okapem, czoło okapu, attyka (z przerwą w bokach nad pasem gry); w skale sama płyta między ścianami, z otworami
	if buried:
		for sp: Array in spans.call(x0, x1):
			for p in Level3D.floor_pieces(r0, float(sp[0]), float(sp[1])):      # wierzch niżej tam, gdzie leży posadzka z modeli (`floor3d.gd`)
				box.call("slab", Vector3(p.x, ys, zb), Vector3(p.y, yr - p.z, zc))
	else:
		box.call("slab", Vector3(x0 - EAVE, ys, zb - EAVE), Vector3(x1 + EAVE, yr, zc))
	for sx in ([] if buried else [-1.0, 1.0]):
		var xe := x0 - EAVE if sx < 0.0 else x1 + EAVE
		box.call("slab", Vector3(xe, yr - FASCIA, zb - EAVE), Vector3(xe - sx * 0.12, ys, zc))
		for seg in ([[zb - EAVE, ROOF_GAP[0]], [ROOF_GAP[1], zc]] if parapet else []):
			box.call("slab", Vector3(xe, yr, float(seg[0])), Vector3(xe - sx * PARAPET[1], yr + PARAPET[0], float(seg[1])))
	if parapet:
		box.call("slab", Vector3(x0 - EAVE, yr - FASCIA, zb - EAVE), Vector3(x1 + EAVE, yr + PARAPET[0], zb - EAVE + PARAPET[1]))
		box.call("slab", Vector3(x0 - EAVE, yr, zc - PARAPET[1]), Vector3(x1 + EAVE, yr + PARAPET[0], zc))
	elif not buried:                                         # bez attyki: samo czoło okapu z tyłu
		box.call("slab", Vector3(x0 - EAVE, yr - FASCIA, zb - EAVE), Vector3(x1 + EAVE, ys, zb - EAVE + 0.12))
	# słupy i podciągi: linie na granicach kafli co ok. BAY
	var ncols := c1 - c0 + 1
	var nbay := maxi(1, roundi((x1 - x0) / BAY))
	var lines: Array = []
	for bc in b.get("bays", []):                             # wpis z kluczem "bays": słupy na granicach pomieszczeń (lewa krawędź kolumny mapy; x.5 — oś kolumny)
		lines.append(float(bc) * T)
	if b.has("bays"):
		nbay = 0
	for i in range(1, nbay):
		var kk := roundi(float(i) * float(ncols) / float(nbay))
		for dk in [0, 1, -1, 2, -2]:                         # granica kafli bez otworu wnęki po żadnej stronie (słup zasłoniłby wnękę)
			var g: int = kk + dk
			var free := g > 1 and g < ncols - 1
			for r in range(int(b["r0"]) + 1, int(b["r1"])):
				free = free and not Shell3D.niche_cells.has(Vector2i(c0 + g - 1, r)) and not Shell3D.niche_cells.has(Vector2i(c0 + g, r))
			if buried:                                         # w skale: słup nie pod otworem stropu ani nad otworem podłogi (szyb)
				for rr in [r0, r1]:
					free = free and solid.call(c0 + g - 1, rr) and solid.call(c0 + g, rr)
			if free:
				lines.append(x0 + float(g) * T)
				break
	var zin := zb + BACK
	var zw := zin - (Level3D.plaster_cut if buried else 0.0)  # lico muru: za tynkiem z modeli (`plaster3d.gd`) stoi głębiej, a słupy i podciąg do niego dochodzą
	var foot := Level3D.FLOOR_CUT if Level3D.floor_cuts.any(func(q: Vector3) -> bool: return int(q.x) == r1) else 0.0   # słup wchodzi w posadzkę z modeli
	for x: float in lines:
		box.call("col", Vector3(x - COL * 0.5, yf - foot, zw), Vector3(x + COL * 0.5, yc, zin + COL))    # słup przy ścianie tylnej
		if b.get("cut_cols", true):                                  # kryjówka bez niego: przed oboma pokładami stał czarny pas na całą wysokość kadru
			box.call("cutcol", Vector3(x - COL * 0.5, yf - foot, zc - COL), Vector3(x + COL * 0.5, yc, zc))    # słup w płaszczyźnie przekroju (wariant A):
			# buduje go `Front3D.build_cut_cols` w warstwie ścian przekroju — gaśnie na sylwetkach graczy i wrogów jak ściana przekroju
		box.call("beam", Vector3(x - GIRDER * 0.5, yc, zin), Vector3(x + GIRDER * 0.5, ys, zc))         # podciąg w głąb
		for zz in ([zin + COL, zc - COL] if b.get("cut_cols", true) else [zin + COL]):     # wuty pod podciągiem przy słupach
			var zd := 0.45 if zz < 0.0 else -0.45
			box.call("beam", Vector3(x - COL * 0.5, yc - 0.3, minf(zz, zz + zd)), Vector3(x + COL * 0.5, yc, maxf(zz, zz + zd)))
	# podciąg wzdłuż ściany tylnej; w płaszczyźnie przekroju bez podciągu — pas 1,3 m nad salą zasłaniał strop z żebrami
	for sp: Array in spans.call(x0 + WALL, x1 - WALL):
		box.call("beam", Vector3(float(sp[0]), yc, zw), Vector3(float(sp[1]), ys, zin + 0.35))
	# stropy pośrednie (klucz "floors" wpisu: wiersze stropów piętra, pompownia 1.2): jak stropodach — płyta SLAB na górze kafla, podciągi
	# w liniach słupów, żebra co kafel i podciąg przy ścianie tylnej do spodu kafla (kolizja kafla bez zmian), belka przy krawędzi otworu
	# w stropie (wejście na piętro); płyta tylko nad litymi kaflami wiersza (do 1.7.594 strop był pełnym pudłem kafla 1,31 m)
	for fr: int in b.get("floors", []):
		var yt := -float(fr) * T
		var ysl := yt - SLAB
		var yb := -float(fr + 1) * T
		for sp: Array in _floor_spans(b, rows, fr):
			var xa := maxf(float(sp[0]), x0 + WALL)
			var xb2 := minf(float(sp[1]), x1 - WALL)
			for p in Level3D.floor_pieces(fr, xa, xb2):
				box.call("slab", Vector3(p.x, ysl, zin), Vector3(p.y, yt - p.z, zc))
			box.call("beam", Vector3(xa, yb, zin), Vector3(xb2, ysl, zin + 0.35))
			for xe: float in [xa, xb2]:
				if xe > x0 + WALL + 0.001 and xe < x1 - WALL - 0.001:   # krawędź otworu: belka obrzeża
					var d := 0.3 if xe == xa else -0.3
					box.call("beam", Vector3(minf(xe, xe + d), yb, zin + 0.35), Vector3(maxf(xe, xe + d), ysl, zc))
			for x: float in lines:
				if x - GIRDER * 0.5 > xa and x + GIRDER * 0.5 < xb2:
					box.call("beam", Vector3(x - GIRDER * 0.5, yb, zin + COL), Vector3(x + GIRDER * 0.5, ysl, zc))
			for k in range(ceili((xa + 0.5) / T), floori((xb2 - 0.5) / T) + 1):
				var x := float(k) * T
				var near := false
				for lx: float in lines:
					near = near or absf(lx - x) < 0.5
				if not near:
					box.call("beam", Vector3(x - RIB * 0.5, yb, zin + 0.35), Vector3(x + RIB * 0.5, ysl, zc))
	for pl: Array in b.get("plinths", []):
		_pedestal(box, float(int(pl[0])) * T, float(int(pl[1]) + 1) * T, yf, yf + T, zin, foot)
	# żebra stropu co kafel (poza liniami podciągów); klucz "ribs" wpisu: [szerokość, wysokość, o ile m kończą się przed przekrojem] — w kryjówce
	# pełne żebra (1,06 m) stały przed ścianą rzędem czarnych końców jak zęby piły
	var rib: Array = b.get("ribs", [RIB, ys - yc, 0.0])
	for k in range(1, ncols):
		var x := x0 + float(k) * T
		var near := false
		for lx: float in lines:
			near = near or absf(lx - x) < 0.5
		if not near and not in_gap.call(x - RIB, x + RIB):
			box.call("beam", Vector3(x - float(rib[0]) * 0.5, ys - float(rib[1]), zin + 0.35), Vector3(x + float(rib[0]) * 0.5, ys, zc - float(rib[2])))
	# ściana tylna: w wierszach pasa ciągi kafli ze ścianą tła (`Shell3D.back_wall_at` — bez otworów wnęk), nad nimi pełny pas pod płytę
	var xl := x0 + WALL
	var xr := x1 - WALL
	var closed := bool(b.get("closed", false))               # hala zamknięta: ściana tylna wszędzie (wnętrze w mapie bez tła `b`)
	for r in range(int(b["r0"]) + 1, int(b["r1"])):
		var y_hi := ys if r == int(b["r0"]) + 1 else -float(r) * T
		var at := func(cc: int) -> bool:                     # tło, strop piętra i cokół oraz kolumna ściany szczytowej: za murem i za otworem w nim
			# lico ściany tylnej dochodzi do ściany 0,4 m (do 1.7.1150 w rogu za bramą i drzwiami zostawała szpara 0,9 m z widokiem na las)
			return closed or cc == c0 or cc == c1 or Shell3D.back_wall_at(rows, cc, r) or Shell3D.bld_cells.has(Vector2i(cc, r))
		var k := c0
		while k <= c1:
			if not at.call(k):
				k += 1
				continue
			var k1 := k
			while k1 + 1 <= c1 and at.call(k1 + 1):
				k1 += 1
			box.call("back", Vector3(maxf(float(k) * T, xl), -float(r + 1) * T, zb), Vector3(minf(float(k1 + 1) * T, xr), y_hi, zw))
			k = k1 + 1
	# ściany szczytowe z otworami (pas gry) i oknami w głębi
	for side in [-1, 1]:
		var xo := x0 if side < 0 else x1                    # lico zewnętrzne
		var xi := xo - float(side) * WALL                   # lico wewnętrzne
		var holes: Array = []                               # [z0, z1, y0, y1, rodzaj]
		var doors: Array = []
		for o: Dictionary in b["open"]:
			if int(o["side"]) != side:
				continue
			var hw: float = DOOR_HW.get(String(o["kind"]), 0.95)
			var dc := int(b["c0"]) if side < 0 else int(b["c1"])
			var dm := String(door_cols.get(dc, "")) if String(o["kind"]) in ["door", "gate"] else ""   # drzwi do wyważenia (W1): bez skrzydeł na licu
			var h := [-hw, hw, -float(int(o["rb"]) + 1) * T, minf(-float(int(o["rt"])) * T, ys), String(o["kind"]), dm]
			holes.append(h)
			if String(o["kind"]) in ["door", "gate"]:
				doors.append(h)
		# lico zewnętrzne: skrzydła drzwi i bramy, pilastry (przy narożniku tylnym i za skrzydłami) — przedziały z bez nakładania
		# (do 1.7.593 skrzydło wchodziło w pilaster i cokół, a skrzydło bramy hali wystawało 0,5 m za ścianę tylną; przegląd budynków 2026-11-17)
		var taken: Array = []                                 # [z0, z1] zajęte na licu zewnętrznym
		for h: Array in doors:
			for lf: Array in _room(h):
				taken.append([float(lf[0]), float(lf[1])])
		var pil: Array = []
		if not buried:
			var want: Array = [zb + PILASTER[0] * 0.5]
			for h: Array in doors:
				var lo := float(h[0]) - JAMB - 0.35            # bez skrzydła z tej strony: pilaster tuż przy ościeżnicy
				var hi := float(h[1]) + JAMB + 0.35
				for lf: Array in _room(h):
					if float(lf[1]) <= float(h[0]):
						lo = minf(lo, float(lf[0]) - PIL_GAP - PILASTER[0] * 0.5)
					else:
						hi = maxf(hi, float(lf[1]) + PIL_GAP + PILASTER[0] * 0.5)
				want.append_array([lo, hi])
			for z: float in want:
				var a := z - PILASTER[0] * 0.5
				var b2 := z + PILASTER[0] * 0.5
				if a < zb - 0.001 or b2 > zc - COL + 0.001 or _hits(taken, a - 0.02, b2 + 0.02):
					continue
				pil.append(z)
				taken.append([a, b2])
		# okno w odcinku ściany przed pasem gry: w wolnym miejscu za skrzydłami i pilastrami
		var front0: float = ROOF_GAP[1] + 0.2
		taken.sort_custom(func(p: Array, q: Array) -> bool: return float(p[0]) < float(q[0]))
		for t: Array in taken:
			if float(t[1]) > front0 - 0.15 and float(t[0]) < zc - COL:
				front0 = maxf(front0, float(t[1]) + 0.15)
		var wlen := zc - COL - front0
		if wlen >= WIN[2] + 0.8 and not buried:
			var wz := front0 + wlen * 0.5
			holes.append([wz - WIN[2] * 0.5, wz + WIN[2] * 0.5, yf + WIN[0], yf + WIN[1], "deco"])
		# okna pięter (nad stropami pośrednimi): ten sam odcinek przed pasem gry, omijają tylko pilastry (skrzydła są na parterze)
		for fr: int in ([] if buried else b.get("floors", [])):
			var f0: float = ROOF_GAP[1] + 0.2
			for z: float in pil:
				if z + PILASTER[0] * 0.5 > f0 - 0.15 and z - PILASTER[0] * 0.5 < zc - COL:
					f0 = maxf(f0, z + PILASTER[0] * 0.5 + 0.15)
			var fl := zc - COL - f0
			var yw := -float(fr) * T
			if fl >= WIN[2] + 0.8 and yw + WIN[1] < ys - 0.3:
				var wz := f0 + fl * 0.5
				holes.append([wz - WIN[2] * 0.5, wz + WIN[2] * 0.5, yw + WIN[0], yw + WIN[1], "deco"])
		_wall_x(box, "wall", minf(xo, xi), maxf(xo, xi), zb, zc, yf, ys, holes.map(_door_hole))
		for h: Array in holes:
			if h.size() > 5 and String(h[5]) != "":
				_door_frame(box, side, xo, xi, h)         # drzwi do wyważenia: ościeżnica w materiale drzwi zamiast stalowej
			else:
				_frame(box, side, xo, xi, h)
		if buried:
			continue                                         # w skale: lico zewnętrzne niewidoczne, bez cokołu i pilastrów
		var xout := func(d: float) -> float: return xo + float(side) * d     # x w odległości d na zewnątrz lica
		# cokół (bez progów drzwi; skrzydła stoją przed nim), pilastry
		var pz: Array = [zb]
		for h: Array in doors:
			pz.append_array([float(h[0]), float(h[1])])
		pz.append(zc)
		for i in range(0, pz.size(), 2):
			box.call("plinth", Vector3(xo, yf - PLINTH[2], float(pz[i])), Vector3(xout.call(PLINTH[1]), yf + PLINTH[0], float(pz[i + 1])))
		for z: float in pil:
			box.call("col", Vector3(xo, yf + PLINTH[0], z - PILASTER[0] * 0.5), Vector3(xout.call(PILASTER[1]), ys, z + PILASTER[0] * 0.5))
	return out

## Cokół pod maszynę od `xa` do `xb`, od podłogi `y0` (wpuszczony w posadzkę o `foot`) do `y1` — wierzchu kafla, po którym się chodzi.
static func _pedestal(box: Callable, xa: float, xb: float, y0: float, y1: float, zin: float, foot: float) -> void:
	box.call("col", Vector3(xa, y0 - foot, zin), Vector3(xb, y1, PED_Z))      # beton jak słupy hali
	box.call("col", Vector3(xa, y0 - foot, PED_Z), Vector3(xb, y0 + PED_FOOT.y, PED_Z + PED_FOOT.x))
	var yt := y1 - PED_TAPE_TOP
	var n := maxi(2, roundi((xb - xa) / PED_TAPE.x))
	for i in n:
		box.call("dyel" if i % 2 == 0 else "dblk", Vector3(lerpf(xa, xb, float(i) / n), yt - PED_TAPE.y, PED_Z), Vector3(lerpf(xa, xb, float(i + 1) / n), yt, PED_Z + PED_TAPE.z))
	var m := maxi(2, roundi((PED_Z - PED_BACK) / PED_TAPE.x))
	for i in m:
		var z0 := lerpf(PED_Z, PED_BACK, float(i) / m)
		var z1 := lerpf(PED_Z, PED_BACK, float(i + 1) / m)
		for side: Array in [[xa - PED_TAPE.z, xa], [xb, xb + PED_TAPE.z]]:
			box.call("dyel" if i % 2 == 0 else "dblk", Vector3(side[0], yt - PED_TAPE.y, z1), Vector3(side[1], yt, z0))

## Odcinki [x0, x1] litych kafli (`Shell3D.BLD_CH`) stropu pośredniego w wierszu `fr` między ścianami szczytowymi budynku `b`;
## lity kafel przy ścianie szczytowej — odcinek od lica zewnętrznego (przycina go grubość ściany).
static func _floor_spans(b: Dictionary, rows: Array, fr: int) -> Array:
	var T := Level3D.T
	var out: Array = []
	for c in range(int(b["c0"]) + 1, int(b["c1"])):
		if not Level3D._ch(rows, c, fr) in Shell3D.BLD_CH:
			continue
		if not out.is_empty() and is_equal_approx(float(out[-1][1]), float(c) * T):
			out[-1][1] = float(c + 1) * T
		else:
			out.append([float(c) * T, float(c + 1) * T])
	if not out.is_empty():
		if is_equal_approx(float(out[0][0]), float(int(b["c0"]) + 1) * T):
			out[0][0] = float(int(b["c0"])) * T
		if is_equal_approx(float(out[-1][1]), float(int(b["c1"])) * T):
			out[-1][1] = float(int(b["c1"]) + 1) * T
	return out

## Czy przedział [a, b] zachodzi na któryś z `ivs` ([z0, z1]).
static func _hits(ivs: Array, a: float, b: float) -> bool:
	for iv: Array in ivs:
		if b > float(iv[0]) and a < float(iv[1]):
			return true
	return false

## Skrzydła otworu h ([z0, z1, y0, y1, rodzaj]) na licu zewnętrznym jako [z0, z1]: drzwi — dwa skrzydła otwarte płasko na lico po obu
## stronach ościeżnicy; brama — jedno skrzydło przesuwne odsunięte w stronę przekroju (na tył nie ma miejsca: skrzydło 1,4 m wystawało
## za ścianę tylną).
static func _leaves(h: Array) -> Array:
	if h.size() > 5 and String(h[5]) != "":
		return []                                            # drzwi do wyważenia: skrzydło zamknięte w otworze (`door_leaf`), nie na licu
	var z0: float = h[0]
	var z1: float = h[1]
	match String(h[4]):
		"door":
			var w := (z1 - z0) * 0.5
			return [[z0 - JAMB - 0.02 - w, z0 - JAMB - 0.02], [z1 + JAMB + 0.02, z1 + JAMB + 0.02 + w]]
		"gate":
			return [[z1 + JAMB + 0.02, z1 + JAMB + 0.02 + (z1 - z0) + 2.0 * JAMB]]
	return []

## Miejsce zajęte na licu zewnętrznym przez skrzydła otworu h (pilastry i okno je omijają): jak `_leaves`, a przy bramie do wyważenia
## z metalu albo stali — pas obok otworu, gdzie wisi wyrwane skrzydło i biegnie szyna (`door_leaf` „Torn”, W2).
static func _room(h: Array) -> Array:
	if h.size() > 5 and String(h[5]) != "":
		if String(h[4]) == "gate" and String(h[5]) != "wood":
			var z1: float = h[1]
			return [[z1 + DOOR_JW, z1 + DOOR_JW + 0.22 + (z1 - float(h[0]))]]
		return []
	return _leaves(h)

# ---------------------------------------------------------------- drzwi do wyważenia (DESTRUCTION_CONTENT_PLAN.md W0–W2)

## Kolumna wejścia budynku → materiał drzwi (wood / metal / steel) z DOORS mapy; ustawia widok 3D przed `build` (`level.door_defs`).
static var door_cols := {}

const DOOR_P := 0.3                        ## m: ościeżnica wystaje za oba lica ściany (obrys budynku z kamery, spike W0)
const DOOR_JW := 0.16                      ## m: szerokość słupka ościeżnicy (w osi z)
const DOOR_HH := 0.18                      ## m: wysokość nadproża ościeżnicy
const DOOR_KEY := {"wood": "dwood", "metal": "dmetal", "steel": "dsteel"}
static var _door_mats := {}

## Materiały drzwi: drewno, blacha w kolorze minii, ciemna stal zbrojona, pasy ostrzegawcze. Wspólne dla ościeżnic (MultiMesh budynku)
## i skrzydeł (`door_leaf`). Deski skrzydła i barykady (`dleaf`, `dplank`) mają drewno na UV siatki z `Timber3D.timber_piece`: w rzucie świata
## wzór wracał co 0,83 m, czyli na co trzeciej desce, i sęki stały w bramie w równych rzędach.
static func door_mats() -> Dictionary:
	if _door_mats.is_empty() or not is_instance_valid(_door_mats.get("dmetal")):
		_door_mats = {
			# drewno: tekstura słupów (słoje pionowe, bez styków desek) — `plank` w rzucie 0,9/m na cienkich skrzynkach wyglądała jak cegła (W0)
			"dwood": _door_mat(Level3D.make_pbr("post", 1.2, Color(0.52, 0.40, 0.28), 0.9), Color(0.92, 0.80, 0.66)),
			"dmetal": _door_mat(Level3D.make_pbr("metal", 0.40, Color(0.36, 0.38, 0.40), 0.55, 1.0, 0.7, false, "rust"), Color(0.95, 0.42, 0.30)),   # minia
			"dsteel": _door_mat(Level3D.make_pbr("metal", 0.40, Color(0.16, 0.17, 0.18), 0.45, 1.0, 0.9, false, ""), Color(0.42, 0.43, 0.45)),
			"dleaf": Timber3D.timber_material(Color(0.92, 0.80, 0.66)),
			"dplank": Timber3D.timber_material(Color(1.12, 0.98, 0.80)),   # świeże deski barykady (W4)
			"dyel": Level3D.make_mat(Color(0.78, 0.58, 0.08), 0.7, 0.06, 0.2),
			"dblk": Level3D.make_mat(Color(0.05, 0.05, 0.05), 0.7, 0.06, 0.2),
		}
		for k: String in ["dleaf", "dmetal", "dsteel"]:           # W3: osmalone po wybuchu — ta sama tekstura (ten sam shader), ciemniej
			var bm := (_door_mats[k] as StandardMaterial3D).duplicate() as StandardMaterial3D
			bm.albedo_color = (_door_mats[k] as StandardMaterial3D).albedo_color * Color(0.3, 0.27, 0.25)
			_door_mats[k + "_burnt"] = bm
		for dm: Material in _door_mats.values():
			Level3D.keep_grime(dm)                               # pamięć między mapami: brud z przesunięciem bieżącej mapy
	return _door_mats

## Zabarwiona kopia materiału PBR (`make_pbr` zwraca wspólny egzemplarz z pamięci podręcznej, a kolor zastępczy działa tylko bez tekstur).
static func _door_mat(base: StandardMaterial3D, tint: Color) -> StandardMaterial3D:
	var m := base.duplicate() as StandardMaterial3D
	m.albedo_color = tint
	return m

## Wysokość skrzydła w otworze od y0 do y1 (m): drzwi i brama na całą wysokość otworu pod nadprożem ościeżnicy (W2, bez furtki).
## Do 1.7.664 drzwi miały 2,2 m, a otwór w murze 2 rzędy (2,62 m): nad ościeżnicą widać było pas otworu ze stalową ościeżnicą (uwaga z gry 2026-11-23).
static func _door_h(y0: float, y1: float, _kind := "door") -> float:
	return y1 - y0 - DOOR_HH - 0.02

## Otwór w murze ściany szczytowej (`_wall_x`) dla otworu h: drzwi do wyważenia — dokładnie światło ościeżnicy (do spodu nadproża), nadproże
## i słupki siedzą w murze i wystają DOOR_P poza lica; pozostałe otwory bez zmian.
static func _door_hole(h: Array) -> Array:
	if h.size() <= 5 or String(h[5]) == "":
		return h
	var y0: float = h[2]
	return [h[0], h[1], y0, y0 + _door_h(y0, float(h[3]), String(h[4])), h[4]]

## Ościeżnica drzwi do wyważenia w materiale drzwi: słupki, nadproże i daszek wystające DOOR_P poza oba lica ściany — widać je poza obrysem
## budynku, a słupek od strony kamery niesie kolor materiału (spike W0: drzwi w otworze zasłania ściana szczytowa). Zostaje po wyważeniu.
static func _door_frame(box: Callable, side: int, xo: float, xi: float, h: Array) -> void:
	var mat := String(h[5])
	var key := String(DOOR_KEY.get(mat, "dmetal"))
	var z0: float = h[0]
	var z1: float = h[1]
	var y0: float = h[2]
	var hd := _door_h(y0, float(h[3]), String(h[4]))
	var s := float(side)
	if String(h[4]) == "gate" and mat != "wood":            # brama przesuwna: szyna nad miejscem, gdzie wisi wyrwane skrzydło (`door_leaf` „Torn”)
		var xr0 := xo + s * RAIL_X[0]
		var xr1 := xo + s * RAIL_X[1]
		box.call("steel", Vector3(minf(xr0, xr1), y0 + hd + 0.02, z1 + DOOR_JW), Vector3(maxf(xr0, xr1), y0 + hd + 0.14, z1 + DOOR_JW + 0.2 + (z1 - z0)))
	for face: Array in [[xo, s], [xi, -s]]:                  # lico zewnętrzne (na zewnątrz) i wewnętrzne (do środka)
		var xf: float = face[0]
		var d: float = face[1]
		var xa := minf(xf, xf + d * DOOR_P)
		var xb := maxf(xf, xf + d * DOOR_P)
		for zz: Array in [[z0 - DOOR_JW, z0], [z1, z1 + DOOR_JW]]:
			box.call(key, Vector3(xa, y0, zz[0]), Vector3(xb, y0 + hd + DOOR_HH, zz[1]))
		box.call(key, Vector3(xa, y0 + hd, z0 - DOOR_JW), Vector3(xb, y0 + hd + DOOR_HH, z1 + DOOR_JW))
		var xc := minf(xf, xf + d * (DOOR_P + 0.08))          # daszek nad ościeżnicą (szkic autora 2026-11-22)
		var xd := maxf(xf, xf + d * (DOOR_P + 0.08))
		box.call(key, Vector3(xc, y0 + hd + DOOR_HH, z0 - DOOR_JW - 0.08), Vector3(xd, y0 + hd + DOOR_HH + 0.06, z1 + DOOR_JW + 0.08))
		if mat == "steel":                                   # zbrojone: pasy ostrzegawcze tylko na czole nadproża (słupek zostaje pod ładunek ducha)
			var n := int((xb - xa) / 0.1)
			for i in n:
				box.call("dyel" if i % 2 == 0 else "dblk", Vector3(xa + float(i) * 0.1, y0 + hd, z1 + DOOR_JW),
					Vector3(minf(xa + float(i + 1) * 0.1, xb), y0 + hd + DOOR_HH, z1 + DOOR_JW + 0.012))

## Wejście budynku 3D w kolumnie `col` z dolnym wierszem otworu `rb` (`Shell3D.buildings`, po `set_shells`): {side, xo, xi, hw, y0, y1, kind};
## {} — nie ma takiego.
static func door_at(col: int, rb: int) -> Dictionary:
	var T := Level3D.T
	for b: Dictionary in Shell3D.buildings:
		for o: Dictionary in b["open"]:
			var side := int(o["side"])
			if int(o["rb"]) != rb or (int(b["c0"]) if side < 0 else int(b["c1"])) != col or not String(o["kind"]) in ["door", "gate"]:
				continue
			var xo := float(int(b["c0"])) * T if side < 0 else float(int(b["c1"]) + 1) * T
			var ys := -float(int(b["r0"])) * T - SLAB
			return {"side": side, "xo": xo, "xi": xo - float(side) * WALL, "hw": float(DOOR_HW.get(String(o["kind"]), 0.95)),
				"y0": -float(rb + 1) * T, "y1": minf(-float(int(o["rt"])) * T, ys), "kind": String(o["kind"]), "rows": rb - int(o["rt"]) + 1}
	return {}

## Skrzydło drzwi (`at` z `door_at`) jako węzeł: „Closed” — zamknięte w otworze, w grubości muru tuż za licem zewnętrznym (gracz staje
## przy licu, ościeżnica wystaje dalej); „Broken” — wyważone. Brama (`kind` "gate", W2) — skrzydło na całą wysokość otworu, bez furtki
## (Rzeźnik nie mieści się w 2 rzędach). Drewno: deski pionowe pocięte na pasy przegrody (`Band<i>`, pas = kafel od góry, jak
## `breakable.band_mask`) i zastrzał `Brace` (odpada z pierwszym pasem); wyważone — resztki desek przy zawiasach i deski na ziemi.
## Metal i stal (W3 — obraz wg `how` / `dir` z `level.break_how`, czym i w którą stronę wyważone): drzwi podważone kilofem (albo nieznane)
## — otwarte na tylnym zawiasie z wyrwanym górnym; wybite szarżą albo pazurami — skrzydło leży płasko po stronie upadku; wysadzone
## (i zawsze zbrojone) — leży dalej, skręcone i osmalone (`*_burnt`). Brama: kilofem — wyrwana z prowadnicy, wisi krzywo na szynie obok
## otworu; wysadzona albo wybita — leży jak drzwi. Drewno wysadzone — resztki i deski osmalone, deski dalej. Widok przełącza widoczność
## wg stanu przegrody i buduje skrzydło od nowa, gdy przyjdzie przyczyna rozbicia.
static func door_leaf(mat: String, at: Dictionary, how := "", dir := 0) -> Node3D:
	var root := Node3D.new()
	root.name = "Door"
	var closed := Node3D.new()
	closed.name = "Closed"
	var broken := Node3D.new()
	broken.name = "Broken"
	root.add_child(closed)
	root.add_child(broken)
	var mats := door_mats()
	var key := String(DOOR_KEY.get(mat, "dmetal"))
	var kind := String(at.get("kind", "door"))
	var gate := kind == "gate"
	var s := float(int(at["side"]))
	var xo := float(at["xo"])
	var z0 := -float(at["hw"])
	var z1 := float(at["hw"])
	var y0 := float(at["y0"])
	var hd := _door_h(y0, float(at["y1"]), kind)
	var rows := maxi(int(at.get("rows", 2)), 1)
	var T := Level3D.T
	var blown := how == "blast"                              # W3: wysadzone — skrzydło osmalone i odrzucone dalej
	var g := float(signi(dir)) if dir != 0 else s           # strona upadku: od ciosu, wybuchu albo szarży; nieznana — na zewnątrz
	var xg_base := xo if g == s else float(at.get("xi", xo - s * 0.3))     # lico muru po stronie upadku
	var bkey := key + "_burnt" if blown else key
	var add := func(parent: Node3D, k: String, a: Vector3, b: Vector3) -> MeshInstance3D:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = (b - a).abs()
		mi.mesh = bm
		mi.material_override = mats[k]
		mi.position = (a + b) * 0.5
		parent.add_child(mi)
		return mi
	# deska skrzydła albo jej kawałek: `id` — ta sama deska (też po rozbiciu), `along` — ile metrów deski jest nad kawałkiem
	var plank := func(parent: Node3D, k: String, a: Vector3, b: Vector3, id: int, along := 0.0) -> MeshInstance3D:
		var mi: MeshInstance3D = add.call(parent, k, a, b)
		mi.mesh = Timber3D.timber_piece((b - a).abs(), hash([roundi(xo * 100.0), roundi(y0 * 100.0), id]), along)
		return mi
	var xa := minf(xo - s * 0.09, xo - s * 0.02)            # skrzydło w grubości muru, 2 cm za licem
	var xb := maxf(xo - s * 0.09, xo - s * 0.02)
	var xl := xo + s * 0.01                                  # listwy od zewnątrz: do 1 cm przed lico
	var xla := minf(xl, xo - s * 0.02)
	var xlb := maxf(xl, xo - s * 0.02)
	match mat:
		"wood":
			var bands: Array[Node3D] = []
			for i in rows:
				var bn := Node3D.new()
				bn.name = "Band%d" % i
				closed.add_child(bn)
				bands.append(bn)
			var band_of := func(y: float) -> Node3D:          # pas przegrody na wysokości y (0 — górny kafel)
				return bands[clampi(rows - 1 - int(floor((y - y0) / T)), 0, rows - 1)]
			var nb := maxi(4, int(round((z1 - z0) / 0.3)))
			if gate and nb % 2 == 1:
				nb += 1                                      # brama dwuskrzydłowa: styk skrzydeł na osi
			var w := (z1 - z0) / float(nb)
			for i in nb:                                     # deski pionowe ze szczelinami, pocięte na granicach pasów
				for r in rows:
					var lo := maxf(y0 + 0.02, y0 + float(r) * T)
					var hi := minf(y0 + hd, y0 + float(r + 1) * T)
					if hi - lo > 0.01:
						plank.call(band_of.call((lo + hi) * 0.5), "dleaf", Vector3(xa, lo, z0 + float(i) * w + 0.012), Vector3(xb, hi, z0 + float(i + 1) * w - 0.012), i, y0 + hd - hi)
			var wings: Array = [[z0, 0.0], [0.0, z1]] if gate else [[z0, z1]]
			var battens: Array = [0.45, hd * 0.5, hd - 0.55] if gate else [0.35, hd - 0.4]
			var brace := Node3D.new()
			brace.name = "Brace"
			closed.add_child(brace)
			for wg: Array in wings:
				var wa := float(wg[0]) + 0.06
				var wb := float(wg[1]) - 0.06
				for yy: float in battens:                    # listwy poziome od zewnątrz
					plank.call(band_of.call(y0 + yy + 0.07), "dleaf", Vector3(xla, y0 + yy, wa), Vector3(xlb, y0 + yy + 0.14, wb), 100 + roundi((yy + wa) * 50.0))
				var hinge_lo := float(wg[0]) < -0.01           # zawias skrzydła przy z0 (lewe skrzydło bramy, drzwi)
				for k in battens.size() - 1:                 # zastrzał „Z” między listwami: od dołu przy zawiasie do góry przy styku
					var za := wa + 0.08 if hinge_lo else wb - 0.08
					var zb := wb - 0.08 if hinge_lo else wa + 0.08
					var pa := Vector3(xl, y0 + float(battens[k]) + 0.14, za)
					var pb := Vector3(xl, y0 + float(battens[k + 1]), zb)
					var dv := pb - pa
					var mi: MeshInstance3D = plank.call(brace, "dleaf", Vector3.ZERO, Vector3(0.03, 0.12, dv.length()), 1000 + roundi((pa.y + wa) * 50.0))
					mi.position = Vector3(xo + s * 0.005, (pa.y + pb.y) * 0.5, (pa.z + pb.z) * 0.5)
					mi.basis = Basis(Vector3.RIGHT, -atan2(dv.y, dv.z))
			# wyważone: resztki desek przy zawiasach (brama — przy obu słupkach) i deski na ziemi przed drzwiami
			var wk := "dleaf_burnt" if blown else "dleaf"
			for zh: float in ([z0, z1] if gate else [z0]):
				var d := 1.0 if zh < 0.0 else -1.0
				var zb := zh + d * 0.22
				plank.call(broken, wk, Vector3(xa, y0 + 0.3, minf(zh, zb)), Vector3(xb, y0 + hd * (0.45 if gate else 0.9) - 0.2, maxf(zh, zb)), 2000 + roundi(zh * 50.0))
				var zc := zh + d * 0.4
				plank.call(broken, wk, Vector3(xa, y0 + hd - (hd * 0.35 if gate else 0.7), minf(zb, zc)), Vector3(xb, y0 + hd - 0.1, maxf(zb, zc)), 2500 + roundi(zh * 50.0))
			var ng := 5 if gate else 3
			var ln := 1.8 if gate else 1.4
			for i in ng:
				var xg := xg_base + g * (DOOR_P + 0.2 + 0.3 * float(i % 3) + (0.45 * float(i) if blown else 0.0))
				var zg := z0 + 0.3 + (z1 - z0 - 0.6 - w) * float(i) / float(maxi(ng - 1, 1))
				plank.call(broken, wk, Vector3(minf(xg, xg + g * ln), y0 + 0.035 * float(i % 2), zg), Vector3(maxf(xg, xg + g * ln), y0 + 0.035 * float(i % 2 + 1), zg + w - 0.03), 3000 + i)
			if gate:                                         # pół skrzydła z listwą leży płasko na ziemi
				var xg0 := xg_base + g * (DOOR_P + 0.15)
				var xg1 := xg_base + g * (DOOR_P + 1.55)
				plank.call(broken, wk, Vector3(minf(xg0, xg1), y0 + 0.075, -0.35), Vector3(maxf(xg0, xg1), y0 + 0.12, 1.0), 3100)
				plank.call(broken, wk, Vector3(minf(xg0, xg1), y0 + 0.12, 0.2), Vector3(maxf(xg0, xg1), y0 + 0.15, 0.34), 3101)
		_:
			add.call(closed, key, Vector3(xa, y0 + 0.02, z0), Vector3(xb, y0 + hd, z1))
			var ribs := _door_ribs(mat, hd, gate)
			var t := 0.03 if mat == "metal" else 0.07
			var xr := xo + s * (0.02 if mat == "metal" else 0.05)
			var zm := 0.1 if mat == "metal" else -0.05
			for yy: float in ribs:                           # przetłoczenia blachy / rygle zbrojonych na całą szerokość
				add.call(closed, key, Vector3(minf(xr, xo - s * 0.02), y0 + yy - t, z0 + zm), Vector3(maxf(xr, xo - s * 0.02), y0 + yy + t, z1 - zm))
			if gate:                                         # brama: dwa pionowe usztywnienia
				for zz: float in [z0 * 0.5, z1 * 0.5]:
					add.call(closed, key, Vector3(minf(xr, xo - s * 0.02), y0 + 0.1, zz - 0.05), Vector3(maxf(xr, xo - s * 0.02), y0 + hd - 0.1, zz + 0.05))
			var wd := z1 - z0
			if mat == "steel" or blown or how == "charge" or how == "claw":
				# W3: wybite (szarża, pazury) albo wysadzone — skrzydło leży płasko po stronie upadku; po wybuchu dalej, skręcone i osmalone
				var flat := Node3D.new()
				flat.name = "Flat"
				flat.position = Vector3(xg_base + g * (DOOR_P + 0.15 + (0.7 if blown else 0.0)), y0, (z0 + z1) * 0.5)
				flat.basis = Basis(Vector3.UP, (0.2 if blown else 0.0) * g)
				broken.add_child(flat)
				add.call(flat, bkey, Vector3(minf(0.0, g * hd), 0.0, -wd * 0.5 + 0.05), Vector3(maxf(0.0, g * hd), 0.07, wd * 0.5 - 0.05))
				for yy: float in ribs:                       # przetłoczenia / rygle od góry
					add.call(flat, bkey, Vector3(minf(g * (yy - t), g * (yy + t)), 0.07, -wd * 0.5 + 0.15), Vector3(maxf(g * (yy - t), g * (yy + t)), 0.07 + t, wd * 0.5 - 0.15))
			elif gate:
				# wyrwana kilofem z prowadnicy: wisi na szynie obok otworu (przed ścianą szczytową, poza pasem gry), dołem odepchnięta od ściany
				var a := asin(clampf(GATE_KICK / hd, 0.0, 0.9))
				var drop := hd * (1.0 - cos(a)) - 0.03
				var piv := Node3D.new()
				piv.name = "Torn"
				piv.position = Vector3(xo + s * (LEAF_X + 0.02), y0 + hd - drop, z1 + DOOR_JW + 0.1 + wd * 0.5)
				piv.basis = Basis(Vector3.UP, 0.05 * s) * Basis(Vector3.BACK, s * a)
				broken.add_child(piv)
				add.call(piv, key, Vector3(-LEAF_T * 0.5, -hd, -wd * 0.5), Vector3(LEAF_T * 0.5, 0.0, wd * 0.5))
				var ra := s * LEAF_T * 0.5
				var rb := s * (LEAF_T * 0.5 + t)
				for yy: float in ribs:
					add.call(piv, key, Vector3(minf(ra, rb), yy - hd - t, -wd * 0.5 + 0.1), Vector3(maxf(ra, rb), yy - hd + t, wd * 0.5 - 0.1))
			else:
				# W3: podważone kilofem — otwarte na tylnym zawiasie (z0, za pasem gry, przodem do kamery) po stronie upadku, górny zawias
				# wyrwany: wolny koniec opadł na próg
				var lift := 0.12
				var piv := Node3D.new()
				piv.name = "Hinge"
				piv.position = Vector3(xg_base, y0 + 0.02 + lift, z0 + 0.04)
				piv.basis = Basis(Vector3.UP, g * deg_to_rad(80.0)) * Basis(Vector3.RIGHT, asin(lift / wd))
				broken.add_child(piv)
				add.call(piv, key, Vector3(-LEAF_T * 0.5, 0.0, 0.0), Vector3(LEAF_T * 0.5, hd - 0.02, wd))
				var rx := -g                                 # przetłoczenia na licu od kamery
				for yy: float in ribs:
					add.call(piv, key, Vector3(minf(rx * LEAF_T * 0.5, rx * (LEAF_T * 0.5 + t)), yy - t, 0.1), Vector3(maxf(rx * LEAF_T * 0.5, rx * (LEAF_T * 0.5 + t)), yy + t, wd - 0.1))
	return root

const GATE_KICK := 1.0                     ## m: dół wyrwanej bramy odepchnięty od ściany
const BOARD_X := [0.12, 0.165]             ## m: deski barykady w wyważonych drzwiach od lica zewnętrznego (przed pilastrem, w obrębie ościeżnicy)
const BOARD_H := 0.2                       ## m: szerokość deski barykady

## Barykada w wyważonych drzwiach (W4, `level.door_planks`): deski w poprzek otworu między słupkami ościeżnicy, przed licem zewnętrznym —
## po dwie na pas przegrody (`Band<i>`, pas = kafel od góry, jak `breakable.band_mask`), lekko krzywo, z ziarna kolumny. Pierwsza deska
## (`level._one_board`) to najniższy pas. Ten sam materiał drewna co skrzydło, jaśniejszy (świeże deski).
static func door_boards(at: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "Boards"
	var mats := door_mats()
	var s := float(int(at["side"]))
	var xo := float(at["xo"])
	var z0 := -float(at["hw"])
	var z1 := float(at["hw"])
	var y0 := float(at["y0"])
	var rows := maxi(int(at.get("rows", 2)), 1)
	var hd := _door_h(y0, float(at["y1"]), String(at.get("kind", "door")))
	var T := Level3D.T
	var xa := minf(xo + s * BOARD_X[0], xo + s * BOARD_X[1])
	var xb := maxf(xo + s * BOARD_X[0], xo + s * BOARD_X[1])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(roundi(xo * 100.0), roundi(y0 * 100.0)))
	var ln := z1 - z0 + 0.1                                   # końce desek na słupkach ościeżnicy
	for i in rows:
		var bn := Node3D.new()
		bn.name = "Band%d" % i
		root.add_child(bn)
		var lo := y0 + float(rows - 1 - i) * T                 # pas i: kafel od góry
		var hi := minf(lo + T, y0 + hd)
		for k in 2:
			var yy := lo + (hi - lo) * (0.3 if k == 0 else 0.72) + rng.randf_range(-0.06, 0.06)
			var mi := MeshInstance3D.new()
			mi.mesh = Timber3D.timber_piece(Vector3(xb - xa, BOARD_H, ln + rng.randf_range(-0.05, 0.12)), hash([rng.seed, i, k]))
			mi.material_override = mats["dplank"]
			mi.position = Vector3((xa + xb) * 0.5 + s * 0.012 * float(k), yy, rng.randf_range(-0.06, 0.06))
			mi.basis = Basis(Vector3.RIGHT, rng.randf_range(0.07, 0.2) * (1.0 if (i + k) % 2 == 0 else -1.0))
			bn.add_child(mi)
	return root

## Wysokości przetłoczeń blachy / rygli zbrojonych od dołu skrzydła (m): drzwi — 2 / 3, brama — co ok. 1,1 m.
static func _door_ribs(mat: String, hd: float, gate: bool) -> Array:
	if gate:
		var n := maxi(3, int(round((hd - 1.0) / 1.1)) + 1)
		var out: Array = []
		for i in n:
			out.append(0.5 + (hd - 1.0) * float(i) / float(n - 1))
		return out
	return [0.5, hd - 0.5] if mat == "metal" else [0.35, hd * 0.5, hd - 0.35]

const HINT_TOOL := {"wood": "res://art/char3d/gun_maczeta.glb", "metal": "res://art/char3d/gun_kilof.glb", "steel": "res://art/items3d/charge.glb"}
const HINT_K := {"wood": 1.6, "metal": 1.3}   ## skala narzędzia (modele broni są mniejsze, bo siedzą w dłoni postaci): maczeta 0,95 m, kilof 0,95 m
const HINT_TIP_H := {"wood": 1.35, "metal": 1.15}   ## m: czubek nad podłogą — wysokość piersi, w snopie latarki
const HINT_TILT := {"wood": 0.42, "metal": 0.6}     ## rad: maczeta ostrzem w dół jak po ciosie, trzonek kilofa od pionu
const HINT_EMBED := 0.07                    ## m: czubek w ościeżnicy (od jej zewnętrznego końca)
const HINT_CHARGE_K := 0.65                 ## skala ładunku jak znajdźka (ITEM_SCALE w view3d)
const HINT_BLADE_W := 1.8                   ## maczeta ducha: ostrze szersze (oś szerokości ostrza w modelu), czytelne z kamery gry (W2)

## „Duch” narzędzia przy drzwiach (`door_hint3d.gd`, `at` z `door_at`): drewno — maczeta wbita w koniec ościeżnicy (ostrze w drewnie,
## rękojeść na zewnątrz), metal — kilof wbity obuchem w szczelinę (dźwignia w dół), zbrojone — ładunek na słupku od strony kamery
## i lont po podłodze na zewnątrz. Płaszczyzna narzędzia równoległa do kadru, w osi słupka od kamery, po zewnętrznej stronie. null bez modelu.
static func door_hint(mat: String, at: Dictionary) -> Node3D:
	var path := String(HINT_TOOL.get(mat, ""))
	if path == "" or not ResourceLoader.exists(path):
		return null
	var n := (load(path) as PackedScene).instantiate() as Node3D
	var hint := DoorHint3D.new()
	hint.name = "DoorHint"
	hint.mat = mat
	hint.tool = n
	hint.add_child(n)
	var s := float(int(at["side"]))
	hint.side = s
	var xo := float(at["xo"])
	var y0 := float(at["y0"])
	var zf := float(at["hw"]) + DOOR_JW                    # czoło słupka od kamery
	if mat == "steel":
		var k := Level3D.PX * HINT_CHARGE_K
		var p := Vector3(xo + s * DOOR_P * 0.5, y0 + 0.95, zf + 2.35 * k)
		hint.rest = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * k), p)
		_hint_cord(hint, p, y0, s, zf)
		hint.tip = p
	else:
		var tip := _hint_tip(n, mat)
		var tilt := float(HINT_TILT.get(mat, 0.5))
		var sv := Vector3.ONE * float(HINT_K.get(mat, 1.3))
		if mat == "wood":                                    # maczeta: ostrze 5 cm ginęło w kadrze jako kreska — w duchu szersze (W2)
			var bs := _blade_size(n)
			if bs.y >= bs.z:
				sv.y *= HINT_BLADE_W
			else:
				sv.z *= HINT_BLADE_W
		var b := Basis(Vector3.BACK, (PI * 0.5 if mat == "metal" else PI) + tilt) * Basis.from_scale(sv)
		if s < 0.0:
			b = Basis(Vector3.UP, PI) * b                    # drzwi po lewej: odbicie
		var p := Vector3(xo + s * (DOOR_P - HINT_EMBED), y0 + float(HINT_TIP_H.get(mat, 1.2)), zf - DOOR_JW * 0.5)
		hint.rest = Transform3D(b, p - b * tip)
		hint.tip = p
		hint.hand = hint.rest * _hint_end(n, mat)
	n.transform = hint.rest
	return hint

## Czubek narzędzia w układzie modelu: kilof — czubek obucha (`DigEntrance3D.pick_parts`), maczeta — koniec ostrza (+x siatki „blade”).
static func _hint_tip(model: Node3D, mat: String) -> Vector3:
	if mat == "metal":
		var pp: Dictionary = DigEntrance3D.pick_parts(model)
		if not pp.is_empty():
			return pp["tip"]
	var blade := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if mat == "wood" and not String(m.name).to_lower().contains("blade"):
			continue
		var bb := DigEntrance3D._rel_xf(model, m) * m.get_aabb()
		blade = bb if first else blade.merge(bb)
		first = false
	return Vector3(blade.end.x, blade.get_center().y, blade.get_center().z)

## Rozmiar ostrza maczety (siatki „blade”) w układzie modelu; zero bez takiej siatki.
static func _blade_size(model: Node3D) -> Vector3:
	var out := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not String(m.name).to_lower().contains("blade"):
			continue
		var bb := DigEntrance3D._rel_xf(model, m) * m.get_aabb()
		out = bb if first else out.merge(bb)
		first = false
	return out.size

## Koniec rękojeści (maczeta) albo trzonka (kilof) w układzie modelu — oś zamachu ducha.
static func _hint_end(model: Node3D, mat: String) -> Vector3:
	if mat == "metal":
		var pp: Dictionary = DigEntrance3D.pick_parts(model)
		if not pp.is_empty():
			return pp["end"]
	var all := AABB()
	var first := true
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var bb := DigEntrance3D._rel_xf(model, m) * m.get_aabb()
		all = bb if first else all.merge(bb)
		first = false
	return Vector3(all.position.x + 0.03, all.get_center().y, all.get_center().z)

## Lont ładunku: z dołu ładunku do podłogi przy słupku i po podłodze 1,2 m na zewnątrz, na końcu zapalnik (materiał nadpisze duch).
static func _hint_cord(root: Node3D, at: Vector3, y0: float, s: float, zf: float) -> void:
	var z := zf + 0.03
	var x0 := at.x + s * 0.12
	var x1 := x0 + s * 1.2
	for q: Array in [[Vector3(x0, (at.y + y0) * 0.5, z), Vector3(0.016, at.y - y0, 0.016)],
			[Vector3((x0 + x1) * 0.5, y0 + 0.01, z), Vector3(1.2, 0.016, 0.016)],
			[Vector3(x1 + s * 0.06, y0 + 0.05, z), Vector3(0.12, 0.1, 0.08)]]:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = q[1]
		mi.mesh = bm
		mi.position = q[0]
		mi.name = "Cord"
		root.add_child(mi)

## Ściana w płaszczyźnie y-z (x od xa do xb) z prostokątnymi otworami [z0, z1, y0, y1, …]: pasy między kolejnymi krawędziami otworów w z,
## w każdym pasie mur pod, między i nad otworami.
static func _wall_x(box: Callable, key: String, xa: float, xb: float, z0: float, z1: float, y0: float, y1: float, holes: Array) -> void:
	var zs: Array = [z0, z1]
	for h: Array in holes:
		zs.append_array([clampf(float(h[0]), z0, z1), clampf(float(h[1]), z0, z1)])
	zs.sort()
	for i in zs.size() - 1:
		var za: float = zs[i]
		var zb: float = zs[i + 1]
		if zb - za < 0.001:
			continue
		var gaps: Array = []
		for h: Array in holes:
			if float(h[0]) < zb - 0.001 and float(h[1]) > za + 0.001:
				gaps.append([float(h[2]), float(h[3])])
		gaps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var y := y0
		for g: Array in gaps:
			if float(g[0]) > y:
				box.call(key, Vector3(xa, y, za), Vector3(xb, float(g[0]), zb))
			y = maxf(y, float(g[1]))
		if y < y1:
			box.call(key, Vector3(xa, y, za), Vector3(xb, y1, zb))

## Ościeżnica otworu (stal na całą grubość muru z wysunięciem po obu licach), skrzydła drzwi otwarte na lico zewnętrzne, okno w głębi
## z szybą, szprosem i parapetem.
static func _frame(box: Callable, side: int, xo: float, xi: float, h: Array) -> void:
	var z0: float = h[0]
	var z1: float = h[1]
	var y0: float = h[2]
	var y1: float = h[3]
	var kind: String = h[4]
	var xa := minf(xo, xi) - 0.04
	var xb := maxf(xo, xi) + 0.04
	box.call("steel", Vector3(xa, y0, z0 - JAMB), Vector3(xb, y1 + JAMB, z0))
	box.call("steel", Vector3(xa, y0, z1), Vector3(xb, y1 + JAMB, z1 + JAMB))
	box.call("steel", Vector3(xa, y1, z0 - JAMB), Vector3(xb, y1 + JAMB, z1 + JAMB))
	var s := float(side)
	match kind:
		"door", "gate":
			# skrzydła (`_leaves`) przed cokołem (LEAF_X od lica); brama przesuwna na całą wysokość otworu, z szyną nad nim
			var hgt := minf(y1 - y0 - 0.05, 2.2) if kind == "door" else y1 - y0 - 0.05
			var xl := LEAF_X + LEAF_T
			for zz: Array in _leaves(h):
				box.call("leaf", Vector3(xo + s * LEAF_X, y0, float(zz[0])), Vector3(xo + s * xl, y0 + hgt, float(zz[1])))
				for yy in ([0.5, hgt - 0.5] if kind == "door" else [0.5, hgt * 0.5, hgt - 0.5]):   # przetłoczenia skrzydła
					box.call("leaf", Vector3(xo + s * xl, y0 + yy - 0.03, float(zz[0]) + 0.1), Vector3(xo + s * (xl + 0.02), y0 + yy + 0.03, float(zz[1]) - 0.1))
				if kind == "gate":                               # szyna od ościeżnicy do końca skrzydła, nad otworem (poza pilastrem)
					box.call("steel", Vector3(xo + s * RAIL_X[0], y1 - 0.02, z0 - JAMB), Vector3(xo + s * RAIL_X[1], y1 + 0.1, float(zz[1]) + 0.05))
		"deco", "window":
			var xm := (xo + xi) * 0.5
			var ym := (y0 + y1) * 0.5
			var zm := (z0 + z1) * 0.5
			if kind == "deco":
				box.call("glass", Vector3(xm - 0.015, y0, z0), Vector3(xm + 0.015, y1, z1))
			box.call("steel", Vector3(xm - 0.04, y0, zm - 0.03), Vector3(xm + 0.04, y1, zm + 0.03))
			box.call("steel", Vector3(xm - 0.04, ym - 0.03, z0), Vector3(xm + 0.04, ym + 0.03, z1))
			var xp := xo + s * 0.1
			box.call("plinth", Vector3(minf(xo - s * 0.1, xp), y0 - 0.08, z0 - 0.15), Vector3(maxf(xo - s * 0.1, xp), y0, z1 + 0.15))   # parapet z kapinosem

static func build_one(parent: Node3D, b: Dictionary, rows: Array) -> int:
	var spec: Dictionary = KINDS.get(String(b["kind"]), KINDS["bunker"])
	var cs: Array = spec["cut"]
	var mats := {
		"steel": Level3D.make_pbr("metal", 0.40, Color(0.28, 0.30, 0.34), 0.6, 1.0, 0.7, false, "rust"),
		"leaf": Level3D.make_pbr("metal", 0.40, Color(0.22, 0.24, 0.22), 0.55, 1.0, 0.7, false, "rust"),
		"glass": Level3D.make_mat(Color(0.03, 0.035, 0.04), 0.12, 0.06, 0.0),
		"cut": _tinted(cs),   # przekrój: rzut świata — płaszczyzna cięcia jak jeden blok betonu
	}
	mats.merge(door_mats())
	for k: String in ROLE:
		mats[k] = _uv_mat(spec.get(k, spec.get(ROLE[k], spec["wall"])))
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var p := parts(b, rows)
	var n := 0
	for k: String in p:
		n += (p[k] as Array).size()
		if (p[k] as Array).is_empty():
			continue
		if k == "cutcol":
			continue                                         # `Front3D.build_cut_cols` (warstwa ścian przekroju z wygaszaniem)
		if ROLE.has(k):
			var mi := MeshInstance3D.new()
			mi.name = k
			mi.mesh = _box_mesh(p[k], k in SOLO, 0.0 if k in ["wall", "back"] and String((spec[k] as Array)[0]) in FLAT else CHAMFER)
			mi.material_override = mats[k]
			parent.add_child(mi)
		else:
			Level3D._multimesh(parent, unit, p[k], mats[k], k != "cut" and k != "glass")
	return n

## Bryły (Transform3D pudła 1×1×1, osiowe) jako jedna siatka: skrzynki z fazą CHAMFER na wszystkich krawędziach (normalne fazy przechodzą
## płynnie między licami — krawędź łapie światło jak zaokrąglony beton), UV w metrach: lica pionowe — poziomo × w dół, poziome — x × z.
## `solo`: każda bryła z własnym przesunięciem tekstury (z jej położenia), inaczej UV świata. `chamfer`: 0 — proste krawędzie (`FLAT`).
static func _box_mesh(xfs: Array, solo: bool, chamfer := CHAMFER) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for xf: Transform3D in xfs:
		var h := xf.basis.get_scale() * 0.5
		var o := xf.origin
		var c := minf(chamfer, minf(h.x, minf(h.y, h.z)) * 0.5)
		var off := Vector2.ZERO
		if solo:
			off = Vector2(fposmod(o.x * 3.17 + o.z * 1.31, 7.0), fposmod(o.y * 2.29 + o.x * 0.77, 7.0))
		for a in 3:
			var ea := Vector3.ZERO
			ea[a] = 1.0
			var b1 := (a + 1) % 3
			var d1 := (a + 2) % 3
			for s in [-1.0, 1.0]:
				var q: Array = []
				for cc in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
					var p := Vector3.ZERO
					p[a] = s * h[a]
					p[b1] = float(cc[0]) * (h[b1] - c)
					p[d1] = float(cc[1]) * (h[d1] - c)
					q.append([p, ea * s])
				_quad(st, o, off, q, a)
			if c <= 0.0:
				continue
			# fazy wzdłuż osi d1 między licem (a, s) i licem (b1, t)
			var eb := Vector3.ZERO
			eb[b1] = 1.0
			for s in [-1.0, 1.0]:
				for t in [-1.0, 1.0]:
					var q: Array = []
					for dd in [-1.0, 1.0]:
						var p1 := Vector3.ZERO
						p1[a] = s * h[a]
						p1[b1] = t * (h[b1] - c)
						p1[d1] = dd * (h[d1] - c)
						q.append([p1, ea * s])
					for dd in [1.0, -1.0]:
						var p2 := Vector3.ZERO
						p2[a] = s * (h[a] - c)
						p2[b1] = t * h[b1]
						p2[d1] = dd * (h[d1] - c)
						q.append([p2, eb * t])
					_quad(st, o, off, q, a)
		if c > 0.0:
			for sx in [-1.0, 1.0]:                                      # narożniki
				for sy in [-1.0, 1.0]:
					for sz in [-1.0, 1.0]:
						var sg := Vector3(sx, sy, sz)
						var pts: Array = []
						for a in 3:
							var p := Vector3(sx * (h.x - c), sy * (h.y - c), sz * (h.z - c))
							p[a] = sg[a] * h[a]
							var nn := Vector3.ZERO
							nn[a] = sg[a]
							pts.append([p, nn])
						_tri(st, o, off, pts[0], pts[1], pts[2], 1)
	st.generate_tangents()
	return st.commit()

static func _quad(st: SurfaceTool, o: Vector3, off: Vector2, q: Array, face: int) -> void:
	_tri(st, o, off, q[0], q[1], q[2], face)
	_tri(st, o, off, q[0], q[2], q[3], face)

## Trójkąt z [punkt lokalny, normalna] ×3; front Godota = zgodnie z ruchem wskazówek zegara patrząc od strony normalnej.
static func _tri(st: SurfaceTool, o: Vector3, off: Vector2, a: Array, b: Array, d: Array, face: int) -> void:
	var n: Vector3 = (a[1] as Vector3) + (b[1] as Vector3) + (d[1] as Vector3)
	var v := [a, b, d]
	if ((b[0] as Vector3) - (a[0] as Vector3)).cross((d[0] as Vector3) - (a[0] as Vector3)).dot(n) > 0.0:
		v = [a, d, b]
	for e: Array in v:
		var w: Vector3 = o + (e[0] as Vector3)
		var uv := Vector2(w.x, w.z) if face == 1 else (Vector2(w.z, -w.y) if face == 0 else Vector2(w.x, -w.y))
		st.set_normal(e[1])
		st.set_uv(uv + off)
		st.add_vertex(w)

