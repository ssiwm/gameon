extends RefCounted
## Skalne nawisy widoku 3D (przegląd budynków 2026-11-19): płyta litej skały wisząca nad ścieżką w lesie (1.1 „jaskinia pod skalnym
## sufitem”) w 3D była blokiem gruntu lasu w powietrzu, z lasem za i pod nim. Wychodnia skalna z wydrążeniem: kafle płyty w materiale
## skały (`Level3D.rock_rects`), za płaszczyzną gry strop jaskini w głąb, tylna ściana, boki i zbocza wychodni schodzące do gruntu po obu
## końcach płyty. Wnętrze zasłonięte od nieba (AO w alfie koloru wierzchołków), skalne dno nad gruntem i nieregularne obrzeże wylotu
## (bez tego wnętrze czytało się z boku jak płaska, prześwitująca tafla). Czysta oprawa: bez kolizji, wpływu na wzrok wrogów, hałas i Uwagę; mapa ASCII, ścieżka i nawigacja bez zmian.
## Czoła zboczy i obrzeże wylotu (1.7.938): bryły skały z płaskich ścian (`_relief`: płaszczyzny brył w upadzie warstw 13,9° i płytki
## na wierzchu, 0–RELIEF_MAX za tłem gry) z twardymi krawędziami — gładkie wybrzuszenia czytały się jak plastelina; płaskie 17-metrowe
## czoło zbocza wyglądało na tekturę. Czoło w FACE_CHUNKS węzłach na stronę (odrzucanie poza kadrem). `--flatcave`: płaskie jak do 1.7.937.
## Wpis w danych mapy (`CAVES`, czyta `level.gd`): {"c0", "c1" (kolumny płyty, włącznie), "r0", "r1" (wiersze płyty, włącznie), "floor" (wiersz
## gruntu pod jaskinią — jego wierzch to dno), "d" (m: głębokość jaskini za ścianą tła; brak = DEPTH), "slope" (m: szerokość zbocza; brak = SLOPE)}.

const Level3D := preload("res://scripts/level3d.gd")
const T := Level3D.T

const DEPTH := 6.5                         ## m: tylna ściana jaskini tyle za tyłem bryły gry (z = −DEPTH_BACK − DEPTH)
const BACK_T := 2.5                        ## m: grubość skały za tylną ścianą (wierzch i zbocza sięgają tak głęboko)
const SLOPE := 14.0                        ## m: zbocze wychodni od końca płyty do gruntu (płyta 17 m nad gruntem: przy 7 m stało jak mur)
const STEP := 0.5                          ## m: gęstość siatki powierzchni
const AMP := 0.6                           ## m: drobna nierówność skały (wzdłuż normalnej)
const AMP_BIG := 1.4                       ## m: duże garby i wnęki tylnej ściany i stropu
const EDGE := 1.2                          ## m: przy krawędzi ściany nierówność gaśnie do zera — sąsiednie ściany stykają się bez szczelin
const TALUS := 2.2                         ## wykładnik profilu zbocza: stromo pod płytą, łagodny piarg przy gruncie
const RIDGE := 1.1                         ## m: nierówność linii zbocza (garby na sylwetce)
const SINK := 0.4                          ## m: dół ścian i zboczy pod wierzchem gruntu (dno lasu bywa nierówne)
const OCC_DEEP := 0.4                      ## zasłonięcie nieba przy tylnej ścianie (alfa koloru → AO shadera skały): wnętrze było jasne jak zbocze
const OCC_CEIL := 0.65                     ## dodatkowo pod samym stropem (płyta zasłania niebo z góry)
const OCC_SIDE := 0.7                      ## dodatkowo przy bokach — ościeże wylotu czyta się jako głębia, nie jako krawędź płaskiej ściany
const SIDE_W := 5.0                        ## m: szerokość przyciemnienia przy bokach
const ALB_DEEP := 0.8                      ## albedo przy tylnej ścianie (wilgoć, sadza) — reszta różnicy z AO
const JAMB := 2.4                          ## m: największy wysięg skalnego obrzeża wylotu w otwór (ościeża i warga stropu): prosty prostokąt wylotu wyglądał na wycięty
const JAMB_D := 1.6                        ## m: grubość obrzeża w głąb za czołem
const FLOOR_UP := 0.25                     ## m: dno jaskini nad wierzchem gruntu (las ciągnął się do środka i wyglądał jak prześwit przez skałę; niżej grunt przebijał plamami)
const RELIEF_MAX := 0.6                    ## m: najgłębsze miejsce brył czoła zbocza i obrzeża wylotu (za płaszczyzną z = zf)
const RELIEF_CELL := 0.15                  ## m: siatka ościeży i wargi; czoło ma kolumny co w / nu (1.1: ok. 22 cm) i wiersze co _gate_dy (ok. 17 cm). Trójkąty cięte na stykach ścian (`_emit`), więc krawędzie proste przy tej siatce (1.1: ok. 99 tys. trójkątów jaskini)
const RELIEF_SUB := 3                      ## podziały pary obrzeża (STEP): wiersze ościeża co ~0,17 m, te same co wiersze czoła na szwie
const RELIEF_EDGE := 1.2                   ## nachylenie wygaszania brył przy brzegach (50°): spód i końce płyty, wierzchołek czoła
const BED_C := 0.97077                     ## cos upadu warstw skały (13,9°)
const BED_S := 0.24004                     ## sin upadu warstw skały
const BLOCK := Vector2(2.4, 1.3)           ## m: komórka bryły wzdłuż i w poprzek warstw
const SLAB := Vector2(0.8, 0.45)           ## m: komórka płytki na bryle (schodki łupków)
const FACE_CHUNKS := 3                     ## czoło zbocza w tylu węzłach na stronę: część poza kadrem odpada w odrzucaniu widoku i cieni latarki
const P_BLK := 19                          ## parametry bryły w tablicy: podstawa, nachylenie u, v, 4 × (kierunek u, v, spadek, zasięg)
const P_SLB := 3                           ## parametry płytki: stopień, nachylenie u, v
const CROSS_IT := 5                        ## kroki połowienia przy szukaniu uskoku na krawędzi siatki (krawędź 15–28 cm / 2⁵ ≈ 5–9 mm)
const SNAP_T := 0.004                      ## część krawędzi: równość płaszczyzn bliżej końca to styk w samym końcu (`_xcross`)
const SNAP_CHK := 0.005                    ## część krawędzi od końca, w której sprawdzamy klucz drugiej ściany przy takim styku
const WEDGE_TOL := 2e-6                     ## m³: odchyłka klinów z J (`_wedge_err`), od której szukamy lepszego J (1 cm na 2 cm²)
const CAP_TOL := 0.001                      ## m: odległość punktu styku od prostej drugiego styku czapki (`_emit`), przy której to jedna cięciwa
const KEY_TIP := -100                      ## klucz wygaszenia brył przy wierzchołku kolumn czoła (`_sheet` z `tip_gate`)

static var _noise: FastNoiseLite
static var _noise_big: FastNoiseLite
static var _noise_col: FastNoiseLite
static var _mat: Material
static var _occ: Dictionary = {}           ## granice wnętrza budowanej jaskini (`_bounds`), puste dla ścian zewnętrznych — zasłonięcie w `_tri`
static var relief := not OS.get_cmdline_user_args().has("--flatcave")   ## bryły na czołach; `--flatcave` (zrzuty i koszt A/B): płaskie jak do 1.7.937
static var _gate := Vector3.ZERO           ## x0, x1, yb budowanej jaskini: bryły gasną przy spodzie płyty i przy jej końcach nad nim
static var _gate_bot := 0.0                ## m: y najniższego wiersza czoła; wiersze _gate_bot + j · _gate_dy wspólne z ościeżami
static var _gate_n0 := 0                   ## wierszy czoła pod gruntem: ościeże zaczyna się od wiersza _gate_n0
static var _gate_dy := 0.1                 ## m: odstęp wierszy czoła i ościeży
static var _xs_a := 0                      ## końce krawędzi badanej w `_xcross` (od mniejszego położenia): styk w samym końcu (`_xseg`)
static var _xs_b := 0
static var _rg := Vector2.ZERO             ## gradient głębokości ostatniego `_relief` w x–y
static var _rk := 0                        ## klucz ściany ostatniego `_relief`: ≥ 0 ściana bryły, −1…−6 płaszczyzny wygaszenia przy płycie
static var _t_o: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]       ## tablice komórek (0 — bryły, 1 — płytki): pierwsza komórka,
static var _t_w := PackedInt32Array([0, 0])                              ## szerokość tablicy,
static var _t_s: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]   ## ziarna komórek (w jednostkach komórki)
static var _t_p: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]   ## i ich parametry (P_BLK / P_SLB na komórkę)
static var _sv := PackedVector3Array()     ## budowana płachta (`_sheet`): położenia — najpierw wierzchołki siatki, potem dodane
static var _sn := PackedVector3Array()     ## normalne
static var _sc := PackedColorArray()       ## kolory
static var _si := PackedInt32Array()       ## indeksy trójkątów
static var _sk := PackedInt64Array()       ## klucze ścian wierzchołków (`_relief`, KEY_TIP)
static var _sd := PackedFloat64Array()     ## m: głębokość wierzchołków (na płaszczyźnie ich ściany)
static var _sg := PackedVector2Array()     ## gradient głębokości w x–y: płaszczyzna ściany d + g · (q − p)
static var _scol := PackedInt32Array()     ## kolumna wierzchołka siatki (−1: dodany)
static var _tip_on := false                ## płachta z wygaszeniem przy wierzchołkach kolumn (czoło zbocza)
static var _tip := PackedVector2Array()    ## wierzchołki kolumn płachty
static var _tip_k := PackedFloat32Array()  ## nachylenie linii wierzchołków przy kolumnie (dy / dx, z całego czoła — szwy węzłów czoła)
static var _tl := Vector4.ZERO             ## linia wierzchołków kolumn badanej krawędzi (x, y końca a; x, y końca b)
static var _tl_k := 0.0                    ## jej nachylenie
static var _sz := 0.0                      ## z płaszczyzny płachty
static var _xc := {}                       ## krawędź siatki → wierzchołki przecięcia ze stykiem ścian (`_xedge`)
static var _cache_key := ""                ## ostatnia budowa (wpisy CAVES i `relief`): restart misji bierze siatki stąd zamiast liczyć je od nowa (~1 s na 1.1)
static var _cache: Array = []             ## [nazwa węzła, ArrayMesh] ostatniej budowy
static var _cache_n := 0                   ## liczba jaskiń ostatniej budowy
static var _task := -1                     ## zadanie WorkerThreadPool liczące siatki w tle (`start`), −1: żadne nie trwa

## Prostokąty kafli płyt [c0, r0, c1, r1] do materiału skały (`Level3D.rock_rects`).
static func rock_rects(caves: Array) -> Array:
	var out: Array = []
	for e: Dictionary in caves:
		out.append([int(e["c0"]), int(e["r0"]), int(e["c1"]), int(e["r1"])])
	return out

## Obrys wychodni w rzucie x–z do `Level3D.niche_holes` ([x0, x1, z bliżej, z dalej]): las tła nie stawia tam drzew (pnie w skale).
static func forest_holes(caves: Array) -> Array:
	var out: Array = []
	for e: Dictionary in caves:
		var b := _bounds(e)
		out.append([b["x0"] - b["w"] - 1.0, b["x1"] + b["w"] + 1.0, -Level3D.DEPTH_BACK + 0.5, b["zb"] - 1.0])
	return out

static func _bounds(e: Dictionary) -> Dictionary:
	var zd := -Level3D.DEPTH_BACK - float(e.get("d", DEPTH))
	return {"x0": float(e["c0"]) * T, "x1": float(int(e["c1"]) + 1) * T, "yt": -float(e["r0"]) * T, "yb": -float(int(e["r1"]) + 1) * T,
		"yg": -float(e["floor"]) * T, "zf": -Level3D.DEPTH_BACK, "zd": zd, "zb": zd - BACK_T, "w": float(e.get("slope", SLOPE))}

## Siatki jaskiń liczone w tle (1.1: ok. 1 s brył), podczas gdy dalsze kroki wczytywania idą w głównym wątku (`view3d.gd` `_build_steps`);
## `build` z tymi samymi `caves` czeka na zadanie i wstawia węzły z pamięci siatek. Do końca zadania stan statyczny skryptu (płachta,
## tablice komórek, pamięć) należy do niego: wolno wołać `rock_rects` i `forest_holes`, a `build` najpierw czeka (`finish`).
static func start(caves: Array) -> void:
	if caves.is_empty() or _task >= 0 or _key(caves) == _cache_key:
		return
	_init_res()                                            # szum i materiał w głównym wątku (materiał skały jest wspólny z kaflami)
	_task = WorkerThreadPool.add_task(_compute.bind(caves.duplicate(true)), false, "Cave3D")

## Czeka na zadanie z `start` (przed `build` i przy wyjściu z widoku 3D).
static func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

## Bryły jaskiń w warstwie świata (z cieniem): węzeł „Cave%d” (wnętrze, zbocza, wierzch, warga stropu) i z bryłami na czołach
## „Cave%dFaceL0..” / „Cave%dFaceR0..” (czoło zbocza, ościeże w pierwszym). Siatki z pamięci ostatniej budowy albo z zadania w tle
## (`start`), jeśli te same `caves`; inaczej liczone od razu. Zwraca liczbę zbudowanych jaskiń.
static func build(parent: Node3D, caves: Array) -> int:
	if caves.is_empty():
		return 0
	finish()
	_init_res()
	if _key(caves) != _cache_key:
		_compute(caves)
	for it: Array in _cache:
		_node(parent, it[0], it[1])
	return _cache_n

static func _key(caves: Array) -> String:
	return var_to_str(caves) + str(relief)

static func _init_res() -> void:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise.frequency = 0.45
		_noise.fractal_octaves = 3
		_noise_big = FastNoiseLite.new()
		_noise_big.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise_big.frequency = 0.09
		_noise_big.seed = 7
		_noise_col = FastNoiseLite.new()
		_noise_col.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		_noise_col.frequency = 0.05
		_noise_col.fractal_octaves = 2
		_noise_col.seed = 23
	if _mat == null:
		_mat = Level3D.rock_material()                    # ten sam co płyta i wnęka: dwie skale tekstury, odcień z koloru wierzchołków

## Siatki wszystkich jaskiń do pamięci (`_cache`: nazwa węzła, ArrayMesh) bez węzłów — w głównym wątku z `build` albo w tle z `start`.
static func _compute(caves: Array) -> void:
	var key := _key(caves)
	_cache_key = ""
	_cache = []
	var n := 0
	for e: Dictionary in caves:
		var b := _bounds(e)
		var x0: float = b["x0"]
		var x1: float = b["x1"]
		var yt: float = b["yt"]
		var yb: float = b["yb"]
		var yg: float = float(b["yg"]) - SINK
		var zf: float = b["zf"]
		var zd: float = b["zd"]
		var zb: float = b["zb"]
		var w: float = b["w"]
		var mesh := ArrayMesh.new()
		# wnętrze: strop (spód płyty w głąb), tylna ściana, boki, dno — zasłonięte od nieba tym mocniej, im głębiej
		_occ = b
		_rect(mesh, Vector3(x0, yb, zf), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, 0.0, zd - zf), Vector3.DOWN, 1.0)
		_rect(mesh, Vector3(x0, yg, zd), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, yb - yg, 0.0), Vector3.BACK, 1.0)
		var zs := zf - (RELIEF_MAX + 0.05 if relief else 0.0)  # boki za bryłami ościeży (w ościeżu ich nie widać): przód boku sterczał listwą przed cofniętym ościeżem
		_rect(mesh, Vector3(x0, yg, zs), Vector3(0.0, 0.0, zd - zs), Vector3(0.0, yb - yg, 0.0), Vector3.RIGHT, 0.6)
		_rect(mesh, Vector3(x1, yg, zs), Vector3(0.0, 0.0, zd - zs), Vector3(0.0, yb - yg, 0.0), Vector3.LEFT, 0.6)
		var yf := float(b["yg"]) + FLOOR_UP
		if not relief:
			_rect(mesh, Vector3(x0, yf, zf), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, 0.0, zd - zf), Vector3.UP, 0.12)
		_occ = {}
		# obrzeże wylotu: ościeża po bokach i warga pod stropem, nieregularne, z grubością w głąb
		var ya := float(b["yg"])
		var lip_l := []
		var lip_r := []
		var lip_t := []
		var ny := maxi(2, int(ceil((yb - ya) / STEP)))
		for i in ny + 1:
			var y := ya + (yb - ya) * float(i) / ny
			var tl := float(i) / ny
			lip_l.append([Vector2(x0, y), Vector2(x0 + _jag(Vector2(x0, y), tl), y)])
			lip_r.append([Vector2(x1, y), Vector2(x1 - _jag(Vector2(x1, y), tl), y)])
		var nx := maxi(2, int(ceil((x1 - x0) / STEP)))
		for i in nx + 1:
			var x := x0 + (x1 - x0) * float(i) / nx
			lip_t.append([Vector2(x, yb), Vector2(x, yb - _jag(Vector2(x, yb), 1.0) * 0.6)])
		var faces: Array = []                              # [lewa, prawa] → FACE_CHUNKS siatek czoła zbocza (ościeże w pierwszej)
		if relief:
			_hook(x0, x1, yb, ya, ny, yt, yg, w)
			for s in 2:
				var chunks: Array[ArrayMesh] = []
				for c in FACE_CHUNKS:
					chunks.append(ArrayMesh.new())
				faces.append(chunks)
			_lip_relief(faces[0][0], lip_l, zf, "l")
			_lip_relief(faces[1][0], lip_r, zf, "r")
			_lip_relief(mesh, lip_t, zf - 0.01, "t")       # o włos za ościeżami: w rogu wylotu bez migotania; przed tło gry nie wolno
			# dno: od czoła tylko między wierzchołkami ościeży na jego wysokości, pod ościeżami od zs — przed cofniętą bryłą ościeża
			# sterczała półka dna (do 0,4 m)
			var fl := _tip_x(_lip_cols(lip_l, false)[1], yf)
			var fr := _tip_x(_lip_cols(lip_r, false)[1], yf)
			_occ = b
			_rect(mesh, Vector3(x0, yf, zs), Vector3(fl - x0, 0.0, 0.0), Vector3(0.0, 0.0, zd - zs), Vector3.UP, 0.12)
			_rect(mesh, Vector3(fl, yf, zf), Vector3(fr - fl, 0.0, 0.0), Vector3(0.0, 0.0, zd - zf), Vector3.UP, 0.12)
			_rect(mesh, Vector3(fr, yf, zs), Vector3(x1 - fr, 0.0, 0.0), Vector3(0.0, 0.0, zd - zs), Vector3.UP, 0.12)
			for k in 3:
				mesh.surface_set_name(mesh.get_surface_count() - 3 + k, "floor")
			_occ = {}
		else:
			_lip(mesh, lip_l, zf)
			_lip(mesh, lip_r, zf)
			_lip(mesh, lip_t, zf - 0.01)
		# zewnątrz: wierzch wychodni i zbocza do gruntu (z przodu czoło zbocza za bryłą gry)
		_rect(mesh, Vector3(x0, yt, zf), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, 0.0, zb - zf), Vector3.UP, 0.5)
		for s in 2:
			var side := -1.0 if s == 0 else 1.0
			_slope(mesh, x0 if s == 0 else x1, side, yt, yg, w, zf, zb, faces[s] if relief else [])
		_cache.append(["Cave%d" % n, mesh])
		for s in faces.size():
			for c in FACE_CHUNKS:
				var fm: ArrayMesh = faces[s][c]
				if fm.get_surface_count() > 0:
					_cache.append(["Cave%dFace%s%d" % [n, "LR"[s], c], fm])
		n += 1
	_cache_key = key
	_cache_n = n

static func _node(parent: Node3D, nm: String, mesh: ArrayMesh) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)

## Wysięg obrzeża wylotu w punkcie krawędzi `q` (ułamek wysokości `t`: przy dnie węziej — piarg, wyżej szerzej pod stropem).
static func _jag(q: Vector2, t: float) -> float:
	var n := 0.5 + 0.5 * _noise_big.get_noise_2d(q.x * 2.3, q.y * 2.3) + 0.25 * _noise.get_noise_2d(q.x * 1.7, q.y * 1.7)
	return JAMB * clampf(n, 0.1, 1.0) * lerpf(0.45, 1.0, t)

## Obrzeże wylotu: pary [krawędź otworu, wierzchołek wysięgu] w płaszczyźnie z = `z`; czoło (do kamery) i grzbiet w głąb na JAMB_D,
## zwrócony w otwór (od krawędzi skały ku wierzchołkowi wysięgu). Płaskie czoło (`--flatcave`).
static func _lip(mesh: ArrayMesh, pairs: Array, z: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pairs.size() - 1:
		var a: Vector2 = pairs[i][0]
		var b: Vector2 = pairs[i][1]
		var c: Vector2 = pairs[i + 1][1]
		var d: Vector2 = pairs[i + 1][0]
		_tri(st, Vector3(a.x, a.y, z), Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), Vector3.BACK)
		_tri(st, Vector3(a.x, a.y, z), Vector3(c.x, c.y, z), Vector3(d.x, d.y, z), Vector3.BACK)
		var e := c - b
		var out := Vector3(e.y, -e.x, 0.0).normalized()
		if out.dot(Vector3(b.x - a.x, b.y - a.y, 0.0)) < 0.0:
			out = -out
		var zb := z - JAMB_D
		_tri(st, Vector3(b.x, b.y, z), Vector3(c.x, c.y, z), Vector3(c.x, c.y, zb), out)
		_tri(st, Vector3(b.x, b.y, z), Vector3(c.x, c.y, zb), Vector3(b.x, b.y, zb), out)
	_commit(st, mesh)

## Obrzeże wylotu z bryłami (`tag`: "l" / "r" ościeża, "t" warga stropu): pary podzielone RELIEF_SUB razy, czoło z `_sheet` (powierzchnia
## „jamb_l” / „jamb_r” / „lip_t”), grzbiet w głąb od wierzchołków czoła („ridge_*”) — bez szczeliny przy wierzchołku wysięgu. Wiersze
## ościeży z `_row`, bit w bit jak wiersze czoła zbocza na szwie x0 / x1.
static func _lip_relief(mesh: ArrayMesh, pairs: Array, z: float, tag: String) -> void:
	var top := tag == "t"
	var cols := _lip_cols(pairs, top)
	var base: PackedVector2Array = cols[0]
	var tip: PackedVector2Array = cols[1]
	var tv := _sheet(mesh, base, tip, z, RELIEF_CELL, false, "lip_t" if top else "jamb_" + tag)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zb := z - JAMB_D
	for k in tv.size() - 1:
		var a := base[k]
		var b := tv[k]
		var c := tv[k + 1]
		var e := Vector2(c.x - b.x, c.y - b.y)
		if e.length_squared() < 1e-10:
			continue
		var out := Vector3(e.y, -e.x, 0.0).normalized()
		if out.dot(Vector3(b.x - a.x, b.y - a.y, 0.0)) < 0.0:
			out = -out
		_tri(st, b, c, Vector3(c.x, c.y, zb), out)
		_tri(st, b, Vector3(c.x, c.y, zb), Vector3(b.x, b.y, zb), out)
	_commit(st, mesh)
	mesh.surface_set_name(mesh.get_surface_count() - 1, "ridge_" + tag)

## Kolumny obrzeża z bryłami: [podstawy, wierzchołki] — pary podzielone RELIEF_SUB razy, w ościeżu (`top` fałsz) na wierszach `_row`.
static func _lip_cols(pairs: Array, top: bool) -> Array:
	var base := PackedVector2Array()
	var tip := PackedVector2Array()
	for i in pairs.size() - 1:
		for s in RELIEF_SUB:
			var t := float(s) / RELIEF_SUB
			var a := (pairs[i][0] as Vector2).lerp(pairs[i + 1][0], t)
			var b := (pairs[i][1] as Vector2).lerp(pairs[i + 1][1], t)
			if not top:
				a.y = _row(i * RELIEF_SUB + s)
				b.y = a.y
			base.append(a)
			tip.append(b)
	var al: Vector2 = pairs[pairs.size() - 1][0]
	var bl: Vector2 = pairs[pairs.size() - 1][1]
	if not top:
		al.y = _row((pairs.size() - 1) * RELIEF_SUB)
		bl.y = al.y
	base.append(al)
	tip.append(bl)
	return [base, tip]

## x łamanej wierzchołków ościeża `tip` (wiersze rosnąco w y) na wysokości `y`.
static func _tip_x(tip: PackedVector2Array, y: float) -> float:
	for k in tip.size() - 1:
		if y <= tip[k + 1].y:
			return lerpf(tip[k].x, tip[k + 1].x, clampf((y - tip[k].y) / (tip[k + 1].y - tip[k].y), 0.0, 1.0))
	return tip[tip.size() - 1].x

## y wiersza `j` ościeża (od gruntu): jedno wyrażenie w float64 z wierszami czoła zbocza — Vector2 trzyma float32, a wiersze liczone
## inaczej rozjeżdżały się o 2e-6 m (szczelina na szwie).
static func _row(j: int) -> float:
	return _gate_bot + float(_gate_n0 + j) * _gate_dy

## Punkt linii zbocza w ułamku `t` (0 — koniec płyty u góry, 1 — grunt): profil piargu (TALUS) z garbami (RIDGE), wspólny dla zbocza i jego czoła.
static func _profile(xe: float, side: float, yt: float, yg: float, w: float, t: float) -> Vector2:
	var x := xe + side * w * t
	var y := yt - (yt - yg) * (1.0 - pow(1.0 - t, TALUS))
	y += _noise_big.get_noise_2d(x * 3.0, 11.0) * RIDGE * sin(PI * t)
	return Vector2(x, y)

## Zbocze wychodni za końcem płyty: powierzchnia z linii profilu ciągniętej w głąb [zf, zb] i czoło na z = zf — z bryłami w siatkach
## `faces` (`_face`) albo płaskie (wachlarz od narożnika przy gruncie pod końcem płyty, `--flatcave`).
static func _slope(mesh: ArrayMesh, xe: float, side: float, yt: float, yg: float, w: float, zf: float, zb: float, faces: Array) -> void:
	var nu := maxi(2, int(ceil((w + (yt - yg)) / STEP)))
	var nv := maxi(1, int(ceil(absf(zb - zf) / STEP)))
	var nrm := Vector3(side * (yt - yg), w, 0.0).normalized()
	var pts := []
	for j in nv + 1:
		var row := []
		var z := zf + (zb - zf) * float(j) / nv
		var ez := minf(absf(z - zf), absf(zb - z))
		for i in nu + 1:
			var t := float(i) / nu
			var q := _profile(xe, side, yt, yg, w, t)
			var p := Vector3(q.x, q.y, z)
			var f := smoothstep(0.0, EDGE, ez) * sin(PI * t)
			row.append(p + nrm * (_noise.get_noise_3dv(p) * AMP + _noise_big.get_noise_3dv(p) * AMP_BIG) * f)
		pts.append(row)
	_grid(mesh, pts, nrm)
	if not faces.is_empty():
		_face(faces, xe, side, yt, yg, w, zf, nu)
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Vector3(xe, yg, zf)
	for i in nu:
		var qa := _profile(xe, side, yt, yg, w, float(i) / nu)
		var qb := _profile(xe, side, yt, yg, w, float(i + 1) / nu)
		_tri(st, c, Vector3(qa.x, qa.y, zf), Vector3(qb.x, qb.y, zf), Vector3.BACK)
	_commit(st, mesh)

## Czoło zbocza z bryłami: pionowe kolumny od _gate_bot (pod gruntem) do linii profilu, na tych samych cięciwach co przedni wiersz
## siatki zbocza (wierzchołek kolumny leży na cięciwie, bryły gasną tam do zera — krawędź czoła na krawędzi zbocza), każda cięciwa
## w kolumnach co ~RELIEF_CELL. Kolumny w FACE_CHUNKS siatkach `meshes` ze wspólną kolumną na granicy (te same wierzchołki — bez szwu).
static func _face(meshes: Array, xe: float, side: float, yt: float, yg: float, w: float, zf: float, nu: int) -> void:
	var sub := maxi(1, roundi(w / nu / RELIEF_CELL))
	var base := PackedVector2Array()
	var tip := PackedVector2Array()
	for i in nu:
		var qa := _profile(xe, side, yt, yg, w, float(i) / nu)
		var qb := _profile(xe, side, yt, yg, w, float(i + 1) / nu)
		for s in sub:
			var q := qa.lerp(qb, float(s) / sub)
			base.append(Vector2(q.x, _gate_bot))
			tip.append(q)
	var ql := _profile(xe, side, yt, yg, w, 1.0)
	base.append(Vector2(ql.x, _gate_bot))
	tip.append(Vector2(ql.x, maxf(ql.y, _gate_bot)))
	var last := base.size() - 1
	var tk := PackedFloat32Array()                      # nachylenie linii wierzchołków przy kolumnie: płaszczyzna wygaszenia u szczytu czoła
	for k in base.size():
		var ka := maxi(0, k - 1)
		var kb := mini(last, k + 1)
		tk.append((tip[kb].y - tip[ka].y) / (tip[kb].x - tip[ka].x))
	var sname := "face_l" if side < 0.0 else "face_r"
	for c in meshes.size():
		var k0 := floori(float(last * c) / meshes.size())
		var k1 := floori(float(last * (c + 1)) / meshes.size())
		_sheet(meshes[c], base.slice(k0, k1 + 1), tip.slice(k0, k1 + 1), zf, _gate_dy, true, sname, _gate_bot, tk.slice(k0, k1 + 1))

## Szwy i tablice brył budowanej jaskini: wiersze czoła co _gate_dy od _gate_bot (pod gruntem o co najmniej SINK), ościeża na tych samych
## wierszach (RELIEF_SUB na parę obrzeża); tablice komórek na całą wychodnię z zapasem.
static func _hook(x0: float, x1: float, yb: float, ya: float, ny: int, yt: float, yg: float, w: float) -> void:
	_gate = Vector3(x0, x1, yb)
	_gate_dy = (yb - ya) / float(ny * RELIEF_SUB)
	_gate_n0 = int(ceil(SINK / _gate_dy - 1e-4))
	_gate_bot = ya - float(_gate_n0) * _gate_dy
	_prep(x0 - w - 1.0, x1 + w + 1.0, yg - 2.0, yt + 2.0)

## Skrót całkowitoliczbowy komórki (i, j) i kanału k → [0, 1); maska 32 bitów (skrót z sin() rozjeżdża się między GPU, ostrzega ROCK_SHADER).
static func _hh(i: int, j: int, k: int) -> float:
	var n := ((i * 1597334677) ^ (j * 812015801) ^ (k * 1013904223)) & 0xFFFFFFFF
	n = ((n ^ (n >> 15)) * 2246822519) & 0xFFFFFFFF
	n = ((n ^ (n >> 13)) * 3266489917) & 0xFFFFFFFF
	return float((n ^ (n >> 16)) & 0xFFFFFF) / 16777216.0

## Tablice komórek brył i płytek dla prostokąta [x0, x1] × [y0, y1] (m) płaszczyzny czoła, z zapasem 2 komórek: ziarno komórki
## c + 0,15 + 0,7 · skrót, parametry policzone raz (liczenie w `_relief` dwukrotnie wydłużało budowę).
static func _prep(x0: float, x1: float, y0: float, y1: float) -> void:
	for lvl in 2:
		var sz := BLOCK if lvl == 0 else SLAB
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for p: Vector2 in [Vector2(x0, y0), Vector2(x1, y0), Vector2(x0, y1), Vector2(x1, y1)]:
			var q := Vector2((p.x * BED_C + p.y * BED_S) / sz.x, (-p.x * BED_S + p.y * BED_C) / sz.y)
			lo = lo.min(q)
			hi = hi.max(q)
		var o := Vector2i(floori(lo.x) - 2, floori(lo.y) - 2)
		var tw := floori(hi.x) + 3 - o.x
		var th := floori(hi.y) + 3 - o.y
		var ss := PackedVector2Array()
		var pp := PackedFloat32Array()
		ss.resize(tw * th)
		pp.resize(tw * th * (P_BLK if lvl == 0 else P_SLB))
		var lv := 1 + lvl * 6
		for j in th:
			for i in tw:
				var cx := o.x + i
				var cy := o.y + j
				var id := i + j * tw
				ss[id] = Vector2(cx + 0.15 + 0.7 * _hh(cx, cy, lv), cy + 0.15 + 0.7 * _hh(cx, cy, lv + 1))
				if lvl == 0:
					var b := id * P_BLK
					pp[b] = 0.05 + 0.22 * _hh(cx, cy, 3)                 # podstawa: 5–27 cm za czołem
					pp[b + 1] = (_hh(cx, cy, 4) - 0.5) * 0.36           # nachylenie wierzchu ±0,18
					pp[b + 2] = (_hh(cx, cy, 5) - 0.5) * 0.36
					var a0 := _hh(cx, cy, 6) * TAU
					for k in 4:                                          # 4 ściany boczne co 90° ± 20°, spadek 24–46°, zasięg 0,30–0,65 połowy bryły
						var ang := a0 + k * PI * 0.5 + (_hh(cx, cy, 10 + k) - 0.5) * 0.7
						var dir := Vector2(cos(ang), sin(ang))
						var he := 0.5 * (absf(dir.x) * BLOCK.x + absf(dir.y) * BLOCK.y)
						pp[b + 3 + k * 4] = dir.x
						pp[b + 4 + k * 4] = dir.y
						pp[b + 5 + k * 4] = 0.45 + 0.6 * _hh(cx, cy, 20 + k)
						pp[b + 6 + k * 4] = (0.3 + 0.35 * _hh(cx, cy, 30 + k)) * he
				else:
					var b := id * P_SLB
					pp[b] = 0.08 * _hh(cx, cy, 3)                        # stopień płytki 0–8 cm
					pp[b + 1] = (_hh(cx, cy, 8) - 0.5) * 0.3            # nachylenie ±0,15
					pp[b + 2] = (_hh(cx, cy, 9) - 0.5) * 0.3
		_t_o[lvl] = o
		_t_w[lvl] = tw
		_t_s[lvl] = ss
		_t_p[lvl] = pp

## Głębokość brył za czołem (m, 0–RELIEF_MAX) w punkcie (x, y) — jedna funkcja wszystkich czół. Bryła: najbliższe ziarno w komórkach
## BLOCK wzdłuż warstw (u, v), maksimum płaszczyzn (nachylony wierzch i 4 ściany boczne): wypukła, płaskie ściany, proste krawędzie,
## rowki w V między sąsiednimi bryłami. Na niej płytka (SLAB): schodek i nachylenie. Bez szumu w geometrii (drobną szorstkość daje
## mapa normalnych shadera skały). Ustawia `_rg` (gradient w x–y) i `_rk` (klucz płaskiej ściany; −1…−6 płaszczyzny wygaszenia przy płycie).
static func _relief(x: float, y: float) -> float:
	var u := x * BED_C + y * BED_S
	var v := -x * BED_S + y * BED_C
	var d := 0.0
	var g := Vector2.ZERO
	var key := 0
	for lvl in 2:
		var sz := BLOCK if lvl == 0 else SLAB
		var q := Vector2(u / sz.x, v / sz.y)
		var o: Vector2i = _t_o[lvl]
		var tw: int = _t_w[lvl]
		var ss: PackedVector2Array = _t_s[lvl]
		var ix := floori(q.x) - o.x
		var iy := floori(q.y) - o.y
		var best := INF
		var bid := 0
		for j in range(iy - 1, iy + 2):
			for i in range(ix - 1, ix + 2):
				var dd := q.distance_squared_to(ss[i + j * tw])
				if dd < best:
					best = dd
					bid = i + j * tw
		var s := ss[bid]
		var wv := Vector2(u - s.x * sz.x, v - s.y * sz.y)
		var pp: PackedFloat32Array = _t_p[lvl]
		if lvl == 0:
			var b := bid * P_BLK
			var base := pp[b]
			var gl := Vector2(pp[b + 1], pp[b + 2])
			var dl := base + gl.dot(wv)
			var f := 0
			for k in 4:
				var c := b + 3 + k * 4
				var ds := base + pp[c + 2] * (pp[c] * wv.x + pp[c + 1] * wv.y - pp[c + 3])
				if ds > dl:
					dl = ds
					gl = Vector2(pp[c], pp[c + 1]) * pp[c + 2]
					f = k + 1
			d = dl
			g = gl
			key = bid * 5 + f
		else:
			var b := bid * P_SLB
			d += pp[b] + pp[b + 1] * wv.x + pp[b + 2] * wv.y
			g += Vector2(pp[b + 1], pp[b + 2])
			key = (key * 1000003 + bid) * 3
	if d <= 0.0:
		d = 0.0
		g = Vector2.ZERO
		key += 1
	elif d >= RELIEF_MAX:
		d = RELIEF_MAX
		g = Vector2.ZERO
		key += 2
	_rg = Vector2(g.x * BED_C - g.y * BED_S, g.x * BED_S + g.y * BED_C)
	_rk = key
	# wygaszenie przy płycie: do zera wzdłuż spodu płyty (yb, w [x0, x1]) i wzdłuż jej końców nad yb (poza [x0, x1]) — tam czoło styka się
	# z kaflami. Kawałkami płaskie (spód, koniec, narożnik: klucze −1…−6 z gradientem), więc i ta krawędź dzielona jest dokładnie.
	var cx := maxf(0.0, maxf(_gate.x - x, x - _gate.y))
	var cy := maxf(0.0, _gate.z - y)
	var cap := RELIEF_EDGE * (cx + cy)
	if cap < d:
		d = cap
		var sx := 0
		if cx > 0.0:
			sx = 1 if _gate.x - x > x - _gate.y else 2
		_rg = Vector2(0.0 if sx == 0 else (-RELIEF_EDGE if sx == 1 else RELIEF_EDGE), -RELIEF_EDGE if cy > 0.0 else 0.0)
		_rk = -1 - (sx * 2 + (1 if cy > 0.0 else 0))
	return d

## Głębokość brył w punkcie `q` krawędzi płachty, jak w wierzchołku siatki (`_sheet`): `_relief` i wygaszenie przy wierzchołkach kolumn
## na linii `_tl` końców badanej krawędzi. Ustawia `_rk` i `_rg`.
static func _eval(q: Vector2) -> float:
	var d := _relief(q.x, q.y)
	if _tip_on:
		var ty := _tl.y if _tl.z == _tl.x else lerpf(_tl.y, _tl.w, (q.x - _tl.x) / (_tl.z - _tl.x))
		var c := RELIEF_EDGE * (ty - q.y)
		if c < d:
			d = c
			_rk = KEY_TIP
			_rg = Vector2(RELIEF_EDGE * _tl_k, -RELIEF_EDGE)
	return d

## Płachta brył na płaszczyźnie z = `z`: proste kolumny base[k] → tip[k], wierzchołek co `dy` od podstawy (ostatni dokładnie na tip[k]);
## `tip_gate` (kolumny pionowe, `y0`; nachylenia linii wierzchołków `tip_k`) — bryły gasną do zera przy wierzchołku. `y0` (czoło zbocza):
## wiersze z jednego wyrażenia float64 (`_row`). Trójkąty z `_emit`, tablice wierzchołków wprost do `add_surface_from_arrays` (SurfaceTool
## z `index()` był najwolniejszy), powierzchnia `sname`. Zwraca wierzchołki końców kolumn (krawędź grzbietu obrzeża).
static func _sheet(mesh: ArrayMesh, base: PackedVector2Array, tip: PackedVector2Array, z: float, dy: float, tip_gate: bool, sname: String, y0 := NAN, tip_k := PackedFloat32Array()) -> PackedVector3Array:
	_sv = PackedVector3Array()
	_sn = PackedVector3Array()
	_sc = PackedColorArray()
	_si = PackedInt32Array()
	_sk = PackedInt64Array()
	_sd = PackedFloat64Array()
	_sg = PackedVector2Array()
	_scol = PackedInt32Array()
	_sz = z
	_xc = {}
	_tip_on = tip_gate
	_tip = tip
	_tip_k = tip_k
	var start := PackedInt32Array()                 # pierwszy wierzchołek każdej kolumny (wierzchołki siatki z normalną ściany bryły)
	var tv := PackedVector3Array()
	for k in base.size():
		var ln := base[k].distance_to(tip[k])
		var dir := (tip[k] - base[k]) / maxf(ln, 1e-6)
		var n := maxi(0, int(ceil(ln / dy - 1e-4)))
		start.append(_sv.size())
		for r in n + 1:
			var s := minf(float(r) * dy, ln)
			var p := base[k] + dir * s
			if not is_nan(y0):
				p = Vector2(base[k].x, minf(y0 + float(r) * dy, tip[k].y))
			if r == n:
				p = tip[k] if is_nan(y0) else Vector2(base[k].x, tip[k].y)
			var d := _relief(p.x, p.y)
			var key := _rk
			var g := _rg
			if tip_gate and RELIEF_EDGE * (tip[k].y - p.y) < d:
				d = RELIEF_EDGE * (tip[k].y - p.y)
				key = KEY_TIP
				g = Vector2(RELIEF_EDGE * tip_k[k], -RELIEF_EDGE)
			var q := Vector3(p.x, p.y, z - d)
			_sv.append(q)
			_sn.append(Vector3(g.x, g.y, 1.0).normalized())
			_sc.append(_col(q))
			_sk.append(key)
			_sd.append(d)
			_sg.append(g)
			_scol.append(k)
		tv.append(_sv[_sv.size() - 1])
	start.append(_sv.size())
	if not tip_gate:                                # krawędź wierzchołków obrzeża dzieli z grzbietem: bez przecięć (grzbiet idzie prosto)
		for k in base.size() - 1:
			_xc[(start[k + 1] - 1) * 1048576 + start[k + 2] - 1] = PackedInt32Array()
	for k in base.size() - 1:
		var sa := start[k]
		var sb := start[k + 1]
		var na := sb - sa
		var nb := start[k + 2] - sb
		for r in maxi(na, nb) - 1:
			var a0 := sa + mini(r, na - 1)
			var a1 := sa + mini(r + 1, na - 1)
			var b0 := sb + mini(r, nb - 1)
			var b1 := sb + mini(r + 1, nb - 1)
			# przekątna czworokąta: ta, której końce leżą na jednej ścianie bryły; obie albo żadna — mniejsza różnica głębokości
			var ac := _sk[a0] == _sk[b1]
			var bd := _sk[b0] == _sk[a1]
			if ac if ac != bd else absf(_sv[a0].z - _sv[b1].z) <= absf(_sv[b0].z - _sv[a1].z):
				_emit(a0, b0, b1)
				_emit(a0, b1, a1)
			else:
				_emit(a0, b0, a1)
				_emit(b0, b1, a1)
	if not _si.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = _sv
		arr[Mesh.ARRAY_NORMAL] = _sn
		arr[Mesh.ARRAY_COLOR] = _sc
		arr[Mesh.ARRAY_INDEX] = _si
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mesh.surface_set_name(mesh.get_surface_count() - 1, sname)
	_sv = PackedVector3Array()
	_sn = PackedVector3Array()
	_sc = PackedColorArray()
	_si = PackedInt32Array()
	_sk = PackedInt64Array()
	_sd = PackedFloat64Array()
	_sg = PackedVector2Array()
	_scol = PackedInt32Array()
	_tip = PackedVector2Array()
	_tip_k = PackedFloat32Array()
	_tip_on = false
	_xc = {}
	return tv

## Trójkąt wierzchołków siatki i, j, l (przód zgodnie z ruchem wskazówek zegara widziany od +z — kamera; zdegenerowane pomija). Cały
## na jednej ścianie bryły (ten sam klucz): wierzchołki siatki z normalną ściany. Inaczej obwód trójkąta z przecięciami krawędzi ze
## stykami ścian (`_xedge`) dzieli się na odcinki jednej ściany. Najpierw odcina czapki: odcinek między dwoma odcinkami tej samej ściany,
## którego oba styki leżą na jednej prostej (narożnik innej bryły, pas przez trójkąt) — wielokąt i stopień wzdłuż cięciwy. Dwa odcinki: dwa
## wielokąty cięte prostą przez oba styki. Więcej (punkt styku trzech ścian): wachlarz każdego odcinka z punktu styku J, wspólnego dla
## wszystkich, w głębokości płaszczyzny tej ściany — każdy kawałek leży na swojej płaszczyźnie (wachlarz z pochyłego środka trójkąta dawał
## drobne plamki o przypadkowych normalnych). J z najmniejszych kwadratów na prostych styków (równość płaszczyzn, dwusieczna ziaren);
## gdy proste nie przechodzą przez jeden punkt — kandydat o najmniejszej odchyłce klinów (`_wedge_err`). Między odcinkami pionowy
## stopień (uskok sąsiednich brył i płytek; przy styku ciągłym zdegenerowany — pominięty).
static func _emit(i: int, j: int, l: int) -> void:
	var fn := (_sv[j] - _sv[i]).cross(_sv[l] - _sv[i])
	if fn.length_squared() == 0.0:
		return
	if fn.z > 0.0:
		var t := j
		j = l
		l = t
	if _sk[i] == _sk[j] and _sk[j] == _sk[l]:
		if _sk[i] == KEY_TIP:                               # wygaszenie u szczytu czoła: płaszczyzna inna na każdej cięciwie profilu
			_tri_hard(i, j, l)
			return
		_si.append(i)
		_si.append(j)
		_si.append(l)
		return
	var loop := PackedInt32Array([i])
	loop.append_array(_xedge(i, j))
	loop.append(j)
	loop.append_array(_xedge(j, l))
	loop.append(l)
	loop.append_array(_xedge(l, i))
	var n := 0
	var rs := PackedInt32Array()                            # początki odcinków jednej ściany na obwodzie (i koniec obwodu)
	var nr := 0
	while true:
		n = loop.size()
		var s0 := 0
		while s0 < n and _sk[loop[s0]] == _sk[loop[(s0 + n - 1) % n]]:
			s0 += 1
		if s0 == n:                                         # po odcięciu czapek została jedna ściana
			_poly(loop)
			return
		if s0 > 0:
			loop = loop.slice(s0) + loop.slice(0, s0)
		rs = PackedInt32Array([0])
		for k in range(1, n):
			if _sk[loop[k]] != _sk[loop[k - 1]]:
				rs.append(k)
		rs.append(n)
		nr = rs.size() - 1
		if nr >= 3:                                         # ściana w jednym punkcie (wygaszenie: narożnik x0 / x1, yb, styki przyklejone do wierzchołka)
			var zs := -1                                    # między dwiema stykającymi się tam ciągle albo w punkcie sąsiada — bez własnego J (dwustronna płetwa do 10 cm)
			for r in nr:
				var pa := loop[(rs[r] + n - 1) % n]
				var pb := loop[rs[r + 1] % n]
				var v0 := _sv[loop[rs[r]]]
				if _point_seg(loop, rs[r], rs[r + 1]) and (_sv[pa] == _sv[pb] or (_point_run(loop, rs[r], rs[r + 1]) and (_sv[pa] == v0 or _sv[pb] == v0))):
					zs = r
					break
			if zs >= 0:
				loop = loop.slice(0, rs[zs]) + loop.slice(rs[zs + 1])
				continue
		if nr < 3:
			break
		# czapka: odcinek między dwoma odcinkami tej samej ściany, oba styki na jednej prostej — odcięty cięciwą (narożnik, pas przez trójkąt)
		var cut := -1
		for r in nr:
			var a := (rs[r] + n - 1) % n
			var b := rs[r + 1] % n
			if rs[r + 1] - rs[r] < 3 or _sk[loop[a]] != _sk[loop[b]] or _sk[loop[a]] == KEY_TIP or _sk[loop[rs[r]]] == KEY_TIP:
				continue
			var la := _break_line(loop[a], loop[rs[r]])
			var lb := _break_line(loop[rs[r + 1] - 1], loop[b])
			if la == Vector3.ZERO or lb == Vector3.ZERO:
				continue
			if absf(la.x * _sv[loop[b]].x + la.y * _sv[loop[b]].y - la.z) < CAP_TOL and absf(lb.x * _sv[loop[a]].x + lb.y * _sv[loop[a]].y - lb.z) < CAP_TOL:
				cut = r
				break
		if cut < 0:
			break
		var r0 := loop[rs[cut]]
		var r1 := loop[rs[cut + 1] - 1]
		var ka := loop[(rs[cut] + n - 1) % n]
		var kb := loop[rs[cut + 1] % n]
		var cx := _cross_step(r0, ka, r1, kb)
		if cx.is_empty():
			_poly(loop.slice(rs[cut], rs[cut + 1]))
			_tri_hard(r0, r1, kb)                           # stopień wzdłuż cięciwy
			_tri_hard(r0, kb, ka)
			loop = loop.slice(0, rs[cut]) + loop.slice(rs[cut + 1])
		else:                                               # płaszczyzny krzyżują się na cięciwie: stopień z dwóch trójkątów do X
			_poly(PackedInt32Array([cx[0]]) + loop.slice(rs[cut], rs[cut + 1]))
			_tri_hard(r0, cx[0], ka)
			_tri_hard(cx[0], r1, kb)
			loop = loop.slice(0, rs[cut]) + PackedInt32Array([cx[1]]) + loop.slice(rs[cut + 1])
	if nr == 2:
		var cx := _cross_step(loop[rs[1] - 1], loop[rs[1]], loop[0], loop[n - 1])
		if cx.is_empty():
			_poly(loop.slice(0, rs[1]))
			_poly(loop.slice(rs[1], n))
			_tri_hard(loop[0], loop[rs[1] - 1], loop[rs[1]])     # stopień między prostą przez oba styki a obwodem
			_tri_hard(loop[0], loop[rs[1]], loop[n - 1])
		else:
			_poly(PackedInt32Array([cx[0]]) + loop.slice(0, rs[1]))
			_poly(PackedInt32Array([cx[1]]) + loop.slice(rs[1], n))
			_tri_hard(cx[0], loop[rs[1] - 1], loop[rs[1]])
			_tri_hard(loop[0], cx[0], loop[n - 1])
		return
	# punkt styku J: najbliżej środka styków na obwodzie przy równości płaszczyzn na każdym styku ciągłym (najmniejsze kwadraty)
	var pc := PackedFloat64Array()                          # płaszczyzna odcinka: d = c + g · q
	var pg := PackedVector2Array()
	for r in nr:
		var p := loop[rs[r]]
		var g := _sg[p]
		pg.append(g)
		pc.append(_sd[p] - g.dot(Vector2(_sv[p].x, _sv[p].y)))
	var j0 := Vector2.ZERO
	var m11 := 1e-4
	var m12 := 0.0
	var m22 := 1e-4
	var v1 := 0.0
	var v2 := 0.0
	var cont := []
	var ls_n := PackedVector2Array()                        # proste styków (n · q = b) do kandydatów J
	var ls_b := PackedFloat64Array()
	for r in nr:
		var xa := loop[rs[r + 1] - 1]
		var xb := loop[rs[r + 1] % n]
		j0 += Vector2(_sv[xa].x + _sv[xb].x, _sv[xa].y + _sv[xb].y) * 0.5
		var c := _sv[xa] == _sv[xb]
		cont.append(c)
		var rn := (r + 1) % nr
		var nv := pg[r] - pg[rn]                           # styk ciągły: równość płaszczyzn; uskok: granica komórek brył albo płytek
		var bv := pc[rn] - pc[r]
		if not c:
			var vl := _vline(_sk[xa], _sk[xb])
			nv = Vector2(vl.x, vl.y)
			bv = vl.z
		var ln := nv.length()
		if ln > 1e-9:
			var b := bv / ln
			nv /= ln
			ls_n.append(nv)
			ls_b.append(b)
			m11 += nv.x * nv.x
			m12 += nv.x * nv.y
			m22 += nv.y * nv.y
			v1 += nv.x * b
			v2 += nv.y * b
	var pm := Vector2.ZERO
	for v in loop:
		pm += Vector2(_sv[v].x, _sv[v].y)
	j0 = j0 / float(nr) * 0.75 + pm / float(n) * 0.25      # środek styków z ćwiartką środka obwodu: zawsze wewnątrz (obwód wypukły)
	v1 += 1e-4 * j0.x
	v2 += 1e-4 * j0.y
	var det := m11 * m22 - m12 * m12
	var jp := Vector2((v1 * m22 - v2 * m12) / det, (m11 * v2 - m12 * v1) / det)
	if not _inside(loop, jp):                               # J wewnątrz obwodu po odcięciu czapek, nie tylko trójkąta siatki
		jp = j0
	# proste styków nie przechodzą przez jeden punkt (kilka węzłów w trójkącie): z kandydatów (J najmniejszych kwadratów, środek styków,
	# przecięcia par prostych) ten, którego kliny najmniej odbiegają od `_relief` (`_wedge_err`); J na wszystkich prostych — bez szukania
	var tip := false
	for r in nr:
		if _sk[loop[rs[r]]] == KEY_TIP:
			tip = true
	var res := 0.0
	for a in ls_n.size():
		res = maxf(res, absf(ls_n[a].dot(jp) - ls_b[a]))
	if not tip and res > CAP_TOL:
		var best := _wedge_err(loop, rs, pc, pg, jp)
		if best > WEDGE_TOL:
			var cand := PackedVector2Array([j0])
			for a in ls_n.size():
				for b in range(a + 1, ls_n.size()):
					var dt := ls_n[a].cross(ls_n[b])
					if absf(dt) < 1e-6:
						continue
					var q := Vector2((ls_b[a] * ls_n[b].y - ls_b[b] * ls_n[a].y) / dt, (ls_n[a].x * ls_b[b] - ls_n[b].x * ls_b[a]) / dt)
					if _inside(loop, q):
						cand.append(q)
			for q in cand:
				var e := _wedge_err(loop, rs, pc, pg, q, best)
				if e < best:
					best = e
					jp = q
	var dd := PackedFloat64Array()
	var grp := PackedInt32Array()
	for r in nr:
		dd.append(clampf(pc[r] + pg[r].dot(jp), 0.0, RELIEF_MAX))
		grp.append(r)
	for r in nr:                                            # ta sama głębokość (styk ciągły): jeden punkt J dla ścian po obu stronach
		for k in range(r + 1, nr):
			if grp[k] != grp[r] and absf(dd[r] - dd[k]) < 1e-4:
				var old := grp[k]
				for m in nr:
					if grp[m] == old:
						grp[m] = grp[r]
	var jv := PackedInt32Array()
	for r in nr:
		var sum := 0.0
		var cnt := 0
		for k in nr:
			if grp[k] == grp[r]:
				sum += dd[k]
				cnt += 1
		jv.append(_xvert(Vector3(jp.x, jp.y, _sz - sum / cnt), _sk[loop[rs[r]]], pc[r] + pg[r].dot(jp), pg[r]))
	var xs: Array[PackedInt32Array] = []                    # styk r: [X na ścianie r, X na ścianie r + 1], gdy uskok zmienia znak w drodze do J
	for r in nr:
		var rn := (r + 1) % nr
		var x := PackedInt32Array()
		if rs[r + 1] - rs[r] >= 2 and rs[rn + 1] - rs[rn] >= 2:
			x = _cross_step(loop[rs[r + 1] - 1], loop[rs[r + 1] % n], jv[r], jv[rn])
		xs.append(x)
	for r in nr:
		var xp: PackedInt32Array = xs[(r + nr - 1) % nr]
		var xq: PackedInt32Array = xs[r]
		for k in range(rs[r], rs[r + 1] - 1):
			var w := PackedInt32Array([jv[r]])
			if k == rs[r] and not xp.is_empty():
				w.append(xp[1])                             # X styku przed odcinkiem na prostej J — początek odcinka
			w.append(loop[k])
			w.append(loop[k + 1])
			if k == rs[r + 1] - 2 and not xq.is_empty():
				w.append(xq[0])                             # X styku za odcinkiem na prostej koniec odcinka — J
			_poly(w)
		var xa := loop[rs[r + 1] - 1]
		var xb := loop[rs[r + 1] % n]
		var jn := jv[(r + 1) % nr]
		var top := xa                                       # wierzchołek wachlarza stopnia przy J: X albo styk
		if xq.is_empty():
			_tri_hard(xa, xb, jn)
		else:
			_tri_hard(xa, xb, xq[0])
			top = xq[0]
		# stopień przy J: przez wszystkie głębokości J między jn i jv[r] (pionowa krawędź w J bez złącz typu T)
		var za := _sv[jn].z
		var zb := _sv[jv[r]].z
		var chain := PackedInt32Array([jn])
		var zs := PackedFloat32Array()
		for k in nr:
			var zk := _sv[jv[k]].z
			if (zk - za) * (zk - zb) < 0.0 and not zs.has(zk):
				zs.append(zk)
		zs.sort()
		if za > zb:
			zs.reverse()
		for zk in zs:
			for k in nr:
				if _sv[jv[k]].z == zk:
					chain.append(jv[k])
					break
		chain.append(jv[r])
		for k in chain.size() - 1:
			_tri_hard(top, chain[k], chain[k + 1])

## Stopień między ścianą P (p0 → p1) i Q (q0 → q1) wzdłuż jednego odcinka (p0, q0 nad sobą na jednym końcu, p1, q1 na drugim): gdy uskok
## zmienia znak, płaszczyzny krzyżują się w X — [X na P, X na Q] (dwa wierzchołki w jednym miejscu), inaczej pusto. Czworokąt stopnia
## z jedną przekątną był wtedy muszką: dwa trójkąty o przeciwnych normalnych sterczały płetwą przed obiema ścianami (1.1: do 5,6 cm).
static func _cross_step(p0: int, q0: int, p1: int, q1: int) -> PackedInt32Array:
	var h0 := _sv[p0].z - _sv[q0].z
	var h1 := _sv[p1].z - _sv[q1].z
	if h0 * h1 >= 0.0 or absf(h0) < 1e-4 or absf(h1) < 1e-4:
		return PackedInt32Array()
	# tylko stopień z par w jednym punkcie x–y: granica ścian wzdłuż całej krawędzi siatki (para na dwóch jej wierzchołkach) dawała X poza
	# płaszczyzną drugiej ściany i odwrócone trójkąty
	if Vector2(_sv[p0].x - _sv[q0].x, _sv[p0].y - _sv[q0].y).length_squared() > 1e-8 \
			or Vector2(_sv[p1].x - _sv[q1].x, _sv[p1].y - _sv[q1].y).length_squared() > 1e-8:
		return PackedInt32Array()
	var t := h0 / (h0 - h1)
	var q := _sv[p0].lerp(_sv[p1], t)
	var a := _xvert(q, _sk[p0], lerpf(_sd[p0], _sd[p1], t), _sg[p0])
	var b := _xvert(q, _sk[q0], lerpf(_sd[q0], _sd[q1], t), _sg[q0])
	return PackedInt32Array([a, b])

## Odcinek obwodu `loop` [a, b) w jednym punkcie x–y.
static func _point_seg(loop: PackedInt32Array, a: int, b: int) -> bool:
	for k in range(a + 1, b):
		if _sv[loop[k]].x != _sv[loop[a]].x or _sv[loop[k]].y != _sv[loop[a]].y:
			return false
	return true

## Odcinek obwodu `loop` [a, b) w jednym punkcie przestrzeni (także z).
static func _point_run(loop: PackedInt32Array, a: int, b: int) -> bool:
	for k in range(a + 1, b):
		if _sv[loop[k]] != _sv[loop[a]]:
			return false
	return true

## Punkt `q` wewnątrz wypukłego obwodu `loop` (x–y) co najmniej 1 mm od każdego boku.
static func _inside(loop: PackedInt32Array, q: Vector2) -> bool:
	var n := loop.size()
	var ar := 0.0
	for k in n:
		ar += Vector2(_sv[loop[k]].x, _sv[loop[k]].y).cross(Vector2(_sv[loop[(k + 1) % n]].x, _sv[loop[(k + 1) % n]].y))
	var sg := signf(ar)
	for k in n:
		var a := Vector2(_sv[loop[k]].x, _sv[loop[k]].y)
		var e := Vector2(_sv[loop[(k + 1) % n]].x, _sv[loop[(k + 1) % n]].y) - a
		var le := e.length()
		if le > 1e-6 and e.cross(q - a) * sg < 0.001 * le:
			return false
	return true

## Prosta styku pary wierzchołków przecięcia `xa`, `xb` jako n · q = b (|n| = 1; x, y — n, z — b): ciągły — równość płaszczyzn ich ścian,
## uskok — granica komórek (`_vline`); zero, gdy nieokreślona.
static func _break_line(xa: int, xb: int) -> Vector3:
	var nv := Vector2.ZERO
	var bv := 0.0
	if _sv[xa] == _sv[xb]:
		nv = _sg[xa] - _sg[xb]
		bv = _sd[xb] - _sd[xa] + nv.dot(Vector2(_sv[xa].x, _sv[xa].y))
	else:
		var vl := _vline(_sk[xa], _sk[xb])
		nv = Vector2(vl.x, vl.y)
		bv = vl.z
	var ln := nv.length()
	if ln < 1e-9:
		return Vector3.ZERO
	return Vector3(nv.x / ln, nv.y / ln, bv / ln)

## Odchyłka klinów z punktu J od `_relief`: suma |głębokość płaszczyzny odcinka − `_relief`| w środku klina i w dwóch punktach przy J
## razy trzecia część pola klina (m³); przerywa po przekroczeniu `bound`.
static func _wedge_err(loop: PackedInt32Array, rs: PackedInt32Array, pc: PackedFloat64Array, pg: PackedVector2Array, jp: Vector2, bound := INF) -> float:
	var e := 0.0
	for r in rs.size() - 1:
		for k in range(rs[r], rs[r + 1] - 1):
			var a := Vector2(_sv[loop[k]].x, _sv[loop[k]].y)
			var b := Vector2(_sv[loop[k + 1]].x, _sv[loop[k + 1]].y)
			var ar := absf((a - jp).cross(b - jp)) * (0.5 / 3.0)
			for c: Vector2 in [(jp + a + b) / 3.0, jp + (a - jp) * 0.3 + (b - jp) * 0.1, jp + (a - jp) * 0.1 + (b - jp) * 0.3]:
				var d := _relief(c.x, c.y)
				e += absf(d - clampf(pc[r] + pg[r].dot(c), 0.0, RELIEF_MAX)) * ar
			if e >= bound:                                  # gorszy od najlepszego kandydata: dalej nie liczymy
				return e
	return e

## Granica komórek ścian kluczy `ka`, `kb` (≥ 0, różne bryły albo płytki): dwusieczna ich ziaren w skali komórki, w x–y jako n · q = b
## (x, y — n, z — b); zero, gdy obie w tej samej komórce albo klucz wygaszenia.
static func _vline(ka: int, kb: int) -> Vector3:
	if ka < 0 or kb < 0:
		return Vector3.ZERO
	var ta := ka / 3                                        # klucz: ((bryła · 5 + ściana) · 1000003 + płytka) · 3 + przycięcie
	var tb := kb / 3
	var lvl := 0
	var ia := ta / 1000003 / 5
	var ib := tb / 1000003 / 5
	if ia == ib:
		lvl = 1
		ia = ta % 1000003
		ib = tb % 1000003
		if ia == ib:
			return Vector3.ZERO
	var sz := BLOCK if lvl == 0 else SLAB
	var ss: PackedVector2Array = _t_s[lvl]
	var sa := ss[ia]
	var sb := ss[ib]
	var wx := sb.x - sa.x                                   # w · (sa + sb) = |sb|² − |sa|² w float64: Vector2.length_squared() liczy
	var wy := sb.y - sa.y                                   # we float32 (|s|² ~ 10⁴ — granica przesunięta o ~1 mm)
	var nx := (wx * BED_C / sz.x - wy * BED_S / sz.y) * 2.0
	var ny := (wx * BED_S / sz.x + wy * BED_C / sz.y) * 2.0
	return Vector3(nx, ny, wx * (sa.x + sb.x) + wy * (sa.y + sb.y))

## Gradient płaszczyzny ściany wierzchołka `v`; wygaszenie przy wierzchołkach kolumn z nachylenia linii badanej krawędzi (`_tl_k`).
static func _plane_g(v: int) -> Vector2:
	return Vector2(RELIEF_EDGE * _tl_k, -RELIEF_EDGE) if _sk[v] == KEY_TIP and _scol[v] >= 0 else _sg[v]

## Wielokąt wypukły wierzchołków płachty na jednej ścianie bryły (wspólne normalne ściany): wachlarz od pierwszego, zdegenerowane pominięte;
## z wierzchołkiem poza płaszczyzną (przycięcie) albo w wygaszeniu u szczytu czoła — z normalnymi trójkątów.
static func _poly(p: PackedInt32Array) -> void:
	if p.size() > 3:
		var a0 := _apex(p)
		if a0 > 0:
			p = p.slice(a0) + p.slice(0, a0)
	for v in p:
		if absf(_sz - _sv[v].z - _sd[v]) > 1e-4 or _sk[v] == KEY_TIP:          # wierzchołek poza płaszczyzną ściany (przycięty do 0–RELIEF_MAX): normalne trójkątów
			for k in range(1, p.size() - 1):
				_tri_hard(p[0], p[k], p[k + 1])
			return
	for k in range(1, p.size() - 1):
		if (_sv[p[k]] - _sv[p[0]]).cross(_sv[p[k + 1]] - _sv[p[0]]).length_squared() == 0.0:
			continue
		_si.append(p[0])
		_si.append(p[k])
		_si.append(p[k + 1])

## Wierzchołek wachlarza wielokąta wypukłego `p`: pierwszy, z którego żaden trójkąt nie jest zdegenerowany ani drzazgą (punkty na jednym
## boku, np. X stopnia między dwoma wierzchołkami cięciwy), inaczej 0 — zdegenerowany trójkąt wachlarza gubił wierzchołek boku (złącze
## typu T), a drzazga z położeń float32 miała przypadkowy przód. Drzazga: kąt w wierzchołku do 1e-3 rad albo wierzchołek do 20 µm od prostej
## boku (szum float32 przy x ≈ 200 m to ok. 8 µm, przy X kilka mm od wierzchołka kąt z samego szumu przekracza 1e-3).
static func _apex(p: PackedInt32Array) -> int:
	var n := p.size()
	for a in n:
		var ok := true
		for k in range(1, n - 1):
			var e1 := _sv[p[(a + k) % n]] - _sv[p[a]]
			var e2 := _sv[p[(a + k + 1) % n]] - _sv[p[a]]
			if e1.cross(e2).length_squared() <= maxf(1e-6 * e1.length_squared() * e2.length_squared(), 4e-10 * maxf(e1.length_squared(), e2.length_squared())):
				ok = false
				break
		if ok:
			return a
	return 0

## Trójkąt z normalną trójkąta (twarda krawędź): trzy nowe wierzchołki z położeniem i kolorem wierzchołków a, b, c.
static func _tri_hard(a: int, b: int, c: int) -> void:
	var cr := (_sv[b] - _sv[a]).cross(_sv[c] - _sv[a])
	if cr.length_squared() == 0.0:
		return
	var nf := -cr.normalized()
	for v: int in [a, b, c]:
		_si.append(_sv.size())
		_sv.append(_sv[v])
		_sn.append(nf)
		_sc.append(_sc[v])
		_sk.append(_sk[v])
		_sd.append(_sd[v])
		_sg.append(_sg[v])
		_scol.append(-1)

## Nowy wierzchołek płachty w położeniu `p` na płaszczyźnie ściany `k` (głębokość `d` bez przycięcia, gradient `g`, normalna ściany).
static func _xvert(p: Vector3, k: int, d: float, g: Vector2) -> int:
	_sv.append(p)
	_sn.append(Vector3(g.x, g.y, 1.0).normalized())
	_sc.append(_col(p))
	_sk.append(k)
	_sd.append(d)
	_sg.append(g)
	_scol.append(-1)
	return _sv.size() - 1

## Przecięcia krawędzi siatki u–v ze stykami ścian, kolejno od u do v: pary [wierzchołek ściany przed stykiem, za nim] (ten sam punkt
## przy styku ciągłym, dwa nad sobą przy uskoku) albo pusto. Liczone raz na krawędź — oba trójkąty krawędzi dostają te same wierzchołki
## (bez szczelin).
static func _xedge(u: int, v: int) -> PackedInt32Array:
	var lo := mini(u, v)
	var key := lo * 1048576 + maxi(u, v)
	var r: PackedInt32Array
	if _xc.has(key):
		r = _xc[key]
	else:
		r = _xcross(lo, maxi(u, v))
		_xc[key] = r
	if r.is_empty() or u == lo:
		return r
	var rv := r.duplicate()
	rv.reverse()
	return rv

## Styki ścian na krawędzi u–v (u < v), od u do v; różne klucze końców. Kierunek z położeń końców, więc płachty po obu stronach szwu
## liczą te same punkty.
static func _xcross(u: int, v: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if _sk[u] == _sk[v]:
		return out
	var a := u
	var b := v
	if _sv[b] < _sv[a]:
		a = v
		b = u
	var pa := Vector2(_sv[a].x, _sv[a].y)
	var pb := Vector2(_sv[b].x, _sv[b].y)
	if _tip_on:
		var ta := _tip[_scol[a]]
		var tb := _tip[_scol[b]]
		_tl = Vector4(ta.x, ta.y, tb.x, tb.y)
		_tl_k = _tip_k[_scol[a]] if ta.x == tb.x else (tb.y - ta.y) / (tb.x - ta.x)
	var ga := _plane_g(a)
	var gb := _plane_g(b)
	_xs_a = a
	_xs_b = b
	_xseg(out, pa, pb - pa, 0.0, 1.0, _sk[a], _sd[a] - ga.dot(pa), ga, _sk[b], _sd[b] - gb.dot(pb), gb, 0)
	if a != u:
		out.reverse()
	return out

## Styk ścian `ka` (płaszczyzna d = ca + ga · q, na początku przedziału) i `kb` (na końcu) w przedziale [t0, t1] krawędzi pa + ev · t:
## połowienie po kluczu (`_eval`); trzecia ściana po drodze — dwa styki, przed nią i za nią (do dwóch poziomów). Styk ciągły (ściany
## jednej bryły, wygaszenie): punkt równości płaszczyzn (prosta krawędź). Inaczej uskok w połowie przedziału, głębokość z płaszczyzny
## każdej strony. Dopisuje parę wierzchołków do `out`.
static func _xseg(out: PackedInt32Array, pa: Vector2, ev: Vector2, t0: float, t1: float, ka: int, ca: float, ga: Vector2, kb: int, cb: float, gb: Vector2, lvl: int) -> void:
	var den := (ga - gb).dot(ev)
	if absf(den) > 1e-12:                                      # styk ciągły: równość płaszczyzn sprawdzona tuż przed i za (bez połowienia)
		var tr := (cb - ca + (gb - ga).dot(pa)) / den
		var e0 := t0 == 0.0 and absf(tr) < SNAP_T
		if e0 or (t1 == 1.0 and absf(tr - 1.0) < SNAP_T):     # równe w samym końcu krawędzi (wygaszenie: kolumna x0 / x1, wiersz yb)
			_eval(pa + ev * (SNAP_CHK if e0 else 1.0 - SNAP_CHK))
			if _rk == (kb if e0 else ka):                      # para w położeniu końca, nie uskok 1/32 krawędzi obok (półka na zf)
				var w := _xs_a if e0 else _xs_b
				var qs := Vector2(_sv[w].x, _sv[w].y)
				out.append(_xvert(_sv[w], ka, ca + ga.dot(qs), ga))
				out.append(_xvert(_sv[w], kb, cb + gb.dot(qs), gb))
				return
		if tr > t0 + 0.004 and tr < t1 - 0.004:
			_eval(pa + ev * (tr - 0.002))
			if _rk == ka:
				_eval(pa + ev * (tr + 0.002))
				if _rk == kb:
					var qr := pa + ev * tr
					var dr := ca + ga.dot(qr)
					var zr := _sz - clampf(dr, 0.0, RELIEF_MAX)
					out.append(_xvert(Vector3(qr.x, qr.y, zr), ka, dr, ga))
					out.append(_xvert(Vector3(qr.x, qr.y, zr), kb, cb + gb.dot(qr), gb))
					return
	var lo := t0
	var hi := t1
	for it in CROSS_IT:
		var tm := (lo + hi) * 0.5
		var q := pa + ev * tm
		var dm := _eval(q)
		if _rk == ka:
			lo = tm
		elif _rk == kb:
			hi = tm
		elif lvl < 2:
			var km := _rk
			var gm := _rg
			var cm := dm - gm.dot(q)
			_xseg(out, pa, ev, lo, tm, ka, ca, ga, km, cm, gm, lvl + 1)
			_xseg(out, pa, ev, tm, hi, km, cm, gm, kb, cb, gb, lvl + 1)
			return
		else:
			break
	var t := (lo + hi) * 0.5
	var cont := false
	if absf(den) > 1e-12:
		var tr := (cb - ca + (gb - ga).dot(pa)) / den
		if tr > lo and tr < hi:                                # punkt zawsze wewnątrz krawędzi: na wierzchołku siatki dawał pionowe drzazgi
			t = tr
			cont = true
	if not cont:                                               # uskok na granicy komórek: dokładnie na dwusiecznej ziaren (prosta krawędź bryły)
		var vl := _vline(ka, kb)
		var nd := Vector2(vl.x, vl.y).dot(ev)
		if absf(nd) > 1e-12:
			var tv := (vl.z - Vector2(vl.x, vl.y).dot(pa)) / nd
			if tv >= lo and tv <= hi and tv > 0.0 and tv < 1.0:
				t = tv
	var q := pa + ev * t
	var da := ca + ga.dot(q)
	var db := cb + gb.dot(q)
	var za := _sz - clampf(da, 0.0, RELIEF_MAX)
	out.append(_xvert(Vector3(q.x, q.y, za), ka, da, ga))
	out.append(_xvert(Vector3(q.x, q.y, za if cont else _sz - clampf(db, 0.0, RELIEF_MAX)), kb, db, gb))

## Odcień skały wierzchołka czoła (jak w `_tri`); alfa 1 — pełne niebo, czoło jest na zewnątrz.
static func _col(p: Vector3) -> Color:
	var k := 0.9 + 0.22 * _noise_col.get_noise_3dv(p)
	return Color(k, k, k * 0.97, 1.0)

## Prostokąt o wierzchołku `o` i bokach `u`, `v` z siatką co STEP, przesunięty wzdłuż `nrm` szumem (`k` — mnożnik nierówności); przy brzegach
## przesunięcie gaśnie (EDGE) — sąsiednie ściany stykają się bez szczelin.
static func _rect(mesh: ArrayMesh, o: Vector3, u: Vector3, v: Vector3, nrm: Vector3, k: float) -> void:
	var nu := maxi(1, int(ceil(u.length() / STEP)))
	var nv := maxi(1, int(ceil(v.length() / STEP)))
	var lu := u.length()
	var lv := v.length()
	var pts := []
	for j in nv + 1:
		var row := []
		for i in nu + 1:
			var p := o + u * (float(i) / nu) + v * (float(j) / nv)
			var e := minf(minf(float(i) / nu * lu, (1.0 - float(i) / nu) * lu), minf(float(j) / nv * lv, (1.0 - float(j) / nv) * lv))
			var f := smoothstep(0.0, EDGE, e)
			row.append(p + nrm * (_noise.get_noise_3dv(p) * AMP + _noise_big.get_noise_3dv(p) * AMP_BIG) * k * f)
		pts.append(row)
	_grid(mesh, pts, nrm)

## Siatka punktów [wiersz][kolumna] jako osobna powierzchnia siatki (normalne wygładzone tylko w obrębie ściany — wspólne wierzchołki
## z sąsiednią ścianą uśredniały normalne, a od nich zależy mieszanie rzutów tekstury trójpłaszczyznowej: na czole zbocza wychodziła kratka).
static func _grid(mesh: ArrayMesh, pts: Array, nrm: Vector3) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in pts.size() - 1:
		for i in (pts[j] as Array).size() - 1:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var c: Vector3 = pts[j + 1][i + 1]
			var d: Vector3 = pts[j + 1][i]
			_tri(st, a, b, c, nrm)
			_tri(st, a, c, d, nrm)
	_commit(st, mesh)

static func _commit(st: SurfaceTool, mesh: ArrayMesh) -> void:
	st.index()
	st.generate_normals()
	st.commit(mesh)

## Trójkąt z przodem po stronie `nrm` (Godot: przód zgodnie z ruchem wskazówek zegara, widziany od przodu); kolor wierzchołka — odcień skały.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, nrm: Vector3) -> void:
	if (b - a).cross(c - a).dot(nrm) > 0.0:
		var t := b
		b = c
		c = t
	for p: Vector3 in [a, b, c]:
		var k := 0.9 + 0.22 * _noise_col.get_noise_3dv(p)
		var occ := 1.0
		if not _occ.is_empty():
			occ = _occlusion(p)
			k *= lerpf(ALB_DEEP, 1.0, (occ - OCC_DEEP * OCC_CEIL * OCC_SIDE) / (1.0 - OCC_DEEP * OCC_CEIL * OCC_SIDE))
		st.set_color(Color(k, k, k * 0.97, occ))
		st.add_vertex(p)

## Zasłonięcie nieba punktu wnętrza jaskini (1 — otwarte niebo): głębokość za wylotem, bliskość stropu i boków.
static func _occlusion(p: Vector3) -> float:
	var zf: float = _occ["zf"]
	var zd: float = _occ["zd"]
	var yb: float = _occ["yb"]
	var yg: float = _occ["yg"]
	var depth := clampf((zf - p.z) / (zf - zd), 0.0, 1.0)
	var up := clampf((yb - p.y) / (yb - yg), 0.0, 1.0)
	var side := clampf(minf(p.x - float(_occ["x0"]), float(_occ["x1"]) - p.x) / SIDE_W, 0.0, 1.0)
	var occ := lerpf(1.0, OCC_DEEP, pow(depth, 0.6))
	occ *= lerpf(OCC_CEIL, 1.0, smoothstep(0.0, 0.35, up))
	occ *= lerpf(OCC_SIDE, 1.0, smoothstep(0.0, 1.0, side))
	return occ
