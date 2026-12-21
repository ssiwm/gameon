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
static var _wedge_max := 0.0               ## m: największa punktowa odchyłka głębokości klinów w ostatnim `_wedge_err`
static var _wedge_bad_r := -1              ## numer odcinka z największą punktową odchyłką w ostatnim `_wedge_err`
static var _loop_vol := 0.0                ## m³: łączna odchyłka objętościowa ostatniego `_emit_loop` (do monotonicznej akceptacji uszczypnięcia)
static var _loop_max := 0.0                ## m: największa odchyłka punktowa ostatniego `_emit_loop`
static var _rg := Vector2.ZERO             ## gradient głębokości ostatniego `_relief` w x–y
static var _rk := 0                        ## klucz ściany ostatniego `_relief`: ≥ 0 ściana bryły, −1…−6 płaszczyzny wygaszenia przy płycie
static var _rck := 0                       ## surowy klucz komórki bryły/płytki ostatniego `_relief` (przed nadpisaniem przez wygaszenie/KEY_TIP — do `_vline`)
static var _step_mid := {}                 ## Vector2i(xa, xb) → pośredni wierzchołek pionowy po uszczypnięciu ucha (bez T-styków na słupku Q)
static var _has_step_mid := false          ## szybka flaga (99% trójkątów bez `_step_mid` pomija słownik)
static var _t_o: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]       ## tablice komórek (0 — bryły, 1 — płytki): pierwsza komórka,
static var _t_w := PackedInt32Array([0, 0])                              ## szerokość tablicy,
static var _t_s: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]   ## ziarna komórek (w jednostkach komórki)
static var _t_p: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]   ## i ich parametry (P_BLK / P_SLB na komórkę)
static var _sv := PackedVector3Array()     ## budowana płachta (`_sheet`): położenia — najpierw wierzchołki siatki, potem dodane
static var _sn := PackedVector3Array()     ## normalne
static var _sc := PackedColorArray()       ## kolory
static var _si := PackedInt32Array()       ## indeksy trójkątów
static var _sk := PackedInt64Array()       ## klucze ścian wierzchołków (`_relief`, KEY_TIP)
static var _scell := PackedInt64Array()    ## surowe klucze komórek bryły/płytki wierzchołków (do `_vline` nawet pod wygaszeniem/KEY_TIP)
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
## „jamb_l” / „jamb_r” / „lip_t”), grzbiet w głąb od całej łamanej wierzchołków czoła wraz z przecięciami („ridge_*”) — bez szczeliny i bez
## przekłamania na uskokach krawędzi wylotu. Wiersze ościeży z `_row`, bit w bit jak wiersze czoła zbocza na szwie x0 / x1.
static func _lip_relief(mesh: ArrayMesh, pairs: Array, z: float, tag: String) -> void:
	var top := tag == "t"
	var cols := _lip_cols(pairs, top)
	var base: PackedVector2Array = cols[0]
	var tip: PackedVector2Array = cols[1]
	var segs_raw := _sheet(mesh, base, tip, z, RELIEF_CELL, false, "lip_t" if top else "jamb_" + tag)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zb := z - JAMB_D
	# globalne słupki pionowe po dokładnej równości x–y (także na styku makrosegmentów k-1 | k): każdy uskok pionowy na krawędzi wylotu
	# dostaje parę w grzbiecie (zipper bez zdegenerowanych trójkątów i bez T-styków)
	var posts_xy := PackedVector2Array()
	var posts_zs: Array[PackedFloat32Array] = []
	var segs: Array = []                                   # [pi_l, z_l, pi_r, z_r, out]
	var cur := -1
	for item: Array in segs_raw:
		var k: int = item[0]
		var pts: PackedVector3Array = item[1]
		if pts.size() < 2:
			continue
		var em := tip[k + 1] - tip[k]
		if em.length_squared() < 1e-10:
			continue
		var out := Vector3(em.y, -em.x, 0.0).normalized()
		if out.dot(Vector3(tip[k].x - base[k].x, tip[k].y - base[k].y, 0.0)) < 0.0:
			out = -out
		if cur < 0:
			cur = 0
			posts_xy.append(Vector2(pts[0].x, pts[0].y))
			posts_zs.append(PackedFloat32Array([pts[0].z]))
		for j in pts.size() - 1:
			var p := pts[j]
			var q := pts[j + 1]
			if not posts_zs[cur].has(p.z):
				posts_zs[cur].append(p.z)
			if p.x == q.x and p.y == q.y:
				if not posts_zs[cur].has(q.z):
					posts_zs[cur].append(q.z)
			else:
				var nxt := posts_xy.size()
				posts_xy.append(Vector2(q.x, q.y))
				posts_zs.append(PackedFloat32Array([q.z]))
				segs.append([cur, p.z, nxt, q.z, out])
				cur = nxt
	for pi in posts_zs.size():
		posts_zs[pi].sort()
		posts_zs[pi].reverse()                             # malejąco po z (od kamery w głąb)
	for seg: Array in segs:
		var pi_l: int = seg[0]
		var z_l: float = seg[1]
		var pi_r: int = seg[2]
		var z_r: float = seg[3]
		var out: Vector3 = seg[4]
		var xyl := posts_xy[pi_l]
		var xyr := posts_xy[pi_r]
		var left := PackedVector3Array()
		for zv in posts_zs[pi_l]:
			if zv <= z_l:
				left.append(Vector3(xyl.x, xyl.y, zv))
		if left.is_empty() or left[left.size() - 1].z != zb:
			left.append(Vector3(xyl.x, xyl.y, zb))
		var right := PackedVector3Array()
		for zv in posts_zs[pi_r]:
			if zv <= z_r:
				right.append(Vector3(xyr.x, xyr.y, zv))
		if right.is_empty() or right[right.size() - 1].z != zb:
			right.append(Vector3(xyr.x, xyr.y, zb))
		var il := 0
		var ir := 0
		var nl := left.size() - 1
		var nr_ := right.size() - 1
		while il < nl or ir < nr_:
			if ir == nr_ or (il < nl and left[il + 1].z >= right[ir + 1].z):
				_tri(st, left[il], right[ir], left[il + 1], out)
				il += 1
			else:
				_tri(st, left[il], right[ir], right[ir + 1], out)
				ir += 1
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
	_rck = key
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
## z `index()` był najwolniejszy), powierzchnia `sname`. Dla `not tip_gate` zwraca makrosegmenty łamanej krawędzi wylotu `[k, pts]` wraz z przecięciami.
static func _sheet(mesh: ArrayMesh, base: PackedVector2Array, tip: PackedVector2Array, z: float, dy: float, tip_gate: bool, sname: String, y0 := NAN, tip_k := PackedFloat32Array()) -> Array:
	_sv = PackedVector3Array()
	_sn = PackedVector3Array()
	_sc = PackedColorArray()
	_si = PackedInt32Array()
	_sk = PackedInt64Array()
	_scell = PackedInt64Array()
	_sd = PackedFloat64Array()
	_sg = PackedVector2Array()
	_scol = PackedInt32Array()
	_sz = z
	_xc = {}
	_tip_on = tip_gate
	_tip = tip
	_tip_k = tip_k
	var start := PackedInt32Array()                 # pierwszy wierzchołek każdej kolumny (wierzchołki siatki z normalną ściany bryły)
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
			var ckey := _rck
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
			_scell.append(ckey)
			_sd.append(d)
			_sg.append(g)
			_scol.append(k)
	start.append(_sv.size())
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
			var ac := _same_key(_sk[a0], _sk[b1])
			var bd := _same_key(_sk[b0], _sk[a1])
			if ac if ac != bd else absf(_sv[a0].z - _sv[b1].z) <= absf(_sv[b0].z - _sv[a1].z):
				_emit(a0, b0, b1)
				_emit(a0, b1, a1)
			else:
				_emit(a0, b0, a1)
				_emit(b0, b1, a1)
	var tip_segs: Array = []
	if not tip_gate:
		for k in base.size() - 1:
			var u := start[k + 1] - 1
			var v := start[k + 2] - 1
			var pts := PackedVector3Array([_sv[u]])
			for w in _xedge(u, v):
				pts.append(_sv[w])
			pts.append(_sv[v])
			tip_segs.append([k, pts])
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
	_scell = PackedInt64Array()
	_sd = PackedFloat64Array()
	_sg = PackedVector2Array()
	_scol = PackedInt32Array()
	_tip = PackedVector2Array()
	_tip_k = PackedFloat32Array()
	_tip_on = false
	_xc = {}
	_step_mid = {}
	_has_step_mid = false
	return tip_segs

## Trójkąt wierzchołków siatki i, j, l (przód zgodnie z ruchem wskazówek zegara widziany od +z — kamera; zdegenerowane pomija). Cały
## na jednej ścianie bryły (ten sam klucz): wierzchołki siatki z normalną ściany. Inaczej obwód trójkąta z przecięciami krawędzi ze
## stykami ścian (`_xedge`) trafia do `_emit_loop`, które scala 1D pasy wygaszenia, odcina czapki, analitycznie uszczypuje wielowęzłowe
## uszy i 4-styki (`_pinch_ear`), a dla pojedynczego węzła buduje wachlarz z punktu styku J i pionowe stopnie między ścianami.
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
	if _tip_on:                                             # linia wierzchołków nad całym trójkątem (między kolumnami k0 i k1): spójny gradient KEY_TIP i _eval
		var k0 := mini(_scol[i], mini(_scol[j], _scol[l]))
		var k1 := maxi(_scol[i], maxi(_scol[j], _scol[l]))
		var ta := _tip[k0]
		var tb := _tip[k1]
		_tl = Vector4(ta.x, ta.y, tb.x, tb.y)
		_tl_k = _tip_k[k0] if ta.x == tb.x else (tb.y - ta.y) / (tb.x - ta.x)
	if _has_step_mid:
		_step_mid.clear()
		_has_step_mid = false
	_emit_loop(loop, 0)

## Rekurencyjna emisja prostego wielokąta `loop` (początkowo wypukły trójkąt siatki z przecięciami; `depth > 0` po analitycznym uszczypnięciu
## lokalnego ucha w dokładnym punkcie trójstyku Q). Zwraca false, gdy po uszczypnięciu pozostały wielokąt nie ma poprawnego jądra / wierzchołka
## wachlarza — wywołujący cofa uszczypnięcie bez śladu (zero odwróconych trójkątów, zero szczelin, zero T-styków).
static func _emit_loop(loop: PackedInt32Array, depth: int) -> bool:
	var n := 0
	var rs := PackedInt32Array()                            # początki odcinków jednej ściany na obwodzie (i koniec obwodu)
	var nr := 0
	while true:
		n = loop.size()
		var s0 := 0
		while s0 < n and _same_key(_sk[loop[s0]], _sk[loop[(s0 + n - 1) % n]]):
			s0 += 1
		if s0 == n:                                         # po odcięciu czapek została jedna ściana
			if depth > 0 and not _poly_valid(loop):
				return false
			_poly(loop)
			_loop_vol = 0.0
			_loop_max = 0.0
			return true
		if s0 > 0:
			loop = loop.slice(s0) + loop.slice(0, s0)
		rs = PackedInt32Array([0])
		for k in range(1, n):
			if not _same_key(_sk[loop[k]], _sk[loop[k - 1]]):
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
			# 1D odcinek wygaszenia brzegowego (np. klucz -1 na kolumnie x0 / x1 u szczytu czoła): bez własnego pola w trójkącie,
			# leży dokładnie na płaszczyźnie sąsiedniego wygaszenia (-3 / -5) — włączamy go do sąsiada zamiast budować półkę na z = zf
			var merged := false
			for r in nr:
				var rk := _sk[loop[rs[r]]]
				if rk >= 0 or rk == KEY_TIP:
					continue
				var a_i := rs[r]
				var b_i := rs[r + 1]
				var pa := loop[(a_i + n - 1) % n]
				var pb := loop[b_i % n]
				if _sv[pa] != _sv[loop[a_i]] or _sv[pb] != _sv[loop[b_i - 1]]:
					continue
				if not _collinear_run(loop, a_i, b_i):
					continue
				var nb := -1
				for pass_i in 2:                                    # najpierw sąsiad nachylony (-3 / -5): płaski d = 0 (g == 0) tylko gdy brak nachylonego
					for cand_v: int in [pa, pb]:
						if _sk[cand_v] == KEY_TIP:
							continue
						var gn := _tri_g(cand_v)
						if (pass_i == 0) == (gn == Vector2.ZERO):
							continue
						var vnb := _sv[cand_v]
						var fits := true
						for k in range(a_i, b_i):
							var svk := _sv[loop[k]]
							var dn := _sd[cand_v] + gn.dot(Vector2(svk.x - vnb.x, svk.y - vnb.y))
							if dn < -1e-4 or dn > RELIEF_MAX + 1e-4 or absf(dn - (_sz - svk.z)) > 1e-4:
								fits = false
								break
						if fits:
							nb = cand_v
							break
					if nb >= 0:
						break
				if nb >= 0:
					var gn := _tri_g(nb)
					var vnb := _sv[nb]
					var kn := _sk[nb]
					for k in range(a_i, b_i):
						var svk := _sv[loop[k]]
						loop[k] = _xvert(svk, kn, _sd[nb] + gn.dot(Vector2(svk.x - vnb.x, svk.y - vnb.y)), gn, _scell[loop[k]])
					merged = true
					break
			if merged:
				continue
		if nr < 3:
			break
		# czapka: odcinek między dwoma odcinkami tej samej ściany, oba styki na jednej prostej — odcięty cięciwą (narożnik, pas przez trójkąt)
		var cut := -1
		for r in nr:
			var a := (rs[r] + n - 1) % n
			var b := rs[r + 1] % n
			if rs[r + 1] - rs[r] < 3 or not _same_key(_sk[loop[a]], _sk[loop[b]]):
				continue
			var la := _break_line(loop[a], loop[rs[r]])
			var lb := _break_line(loop[rs[r + 1] - 1], loop[b])
			if la == Vector3.ZERO or lb == Vector3.ZERO:
				continue
			if absf(la.x * _sv[loop[b]].x + la.y * _sv[loop[b]].y - la.z) < CAP_TOL and absf(lb.x * _sv[loop[a]].x + lb.y * _sv[loop[a]].y - lb.z) < CAP_TOL:
				if depth > 0 and not _poly_valid(loop.slice(rs[r], rs[r + 1])):
					continue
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
			_tri_step(r1, kb, r0)                           # stopień wzdłuż cięciwy
			_tri_step(ka, r0, kb)
			loop = loop.slice(0, rs[cut]) + loop.slice(rs[cut + 1])
		else:                                               # płaszczyzny krzyżują się na cięciwie: stopień z dwóch trójkątów do X
			_poly(PackedInt32Array([cx[0]]) + loop.slice(rs[cut], rs[cut + 1]))
			_tri_step(ka, r0, cx[0])
			_tri_step(r1, kb, cx[0])
			loop = loop.slice(0, rs[cut]) + PackedInt32Array([cx[1]]) + loop.slice(rs[cut + 1])
	if nr == 2:
		# mały garbik leżący w 2 wierzchołkach na jednej krawędzi (np. po scaleniu `_same_flat` na dnie): po stronie wypiętrzenia dostaje
		# mały dach wewnętrzny, po przeciwnej pionową ściankę — zero dwustronnych płetw (odwróconych duplikatów) na wspólnej krawędzi
		var l0 := rs[1]
		var l1 := n - rs[1]
		if (l0 == 2 or l1 == 2) and l0 != l1:
			var s_a := loop[0] if l0 == 2 else loop[rs[1]]
			var s_b := loop[1] if l0 == 2 else loop[n - 1]
			var o_a := loop[n - 1] if l0 == 2 else loop[rs[1] - 1]
			var o_b := loop[rs[1]] if l0 == 2 else loop[0]
			if (_sv[s_a] != _sv[o_a] or _sv[s_b] != _sv[o_b]) and (_sv[s_a].x != _sv[s_b].x or _sv[s_a].y != _sv[s_b].y):
				var e2 := Vector2(_sv[s_b].x - _sv[s_a].x, _sv[s_b].y - _sv[s_a].y)
				var le2 := e2.length()
				if le2 > 1e-6:
					var ar2 := 0.0
					for k in n:
						ar2 += Vector2(_sv[loop[k]].x, _sv[loop[k]].y).cross(Vector2(_sv[loop[(k + 1) % n]].x, _sv[loop[(k + 1) % n]].y))
					var sg2 := signf(ar2)
					var nin := Vector2(-e2.y, e2.x) * (sg2 / le2)   # do wnętrza wielokąta (lewa strona e2 gdy CCW, prawa gdy CW)
					var gs := _tri_g(s_a)
					var mid2 := Vector2(_sv[s_a].x + _sv[s_b].x, _sv[s_a].y + _sv[s_b].y) * 0.5
					var hmax := 0.0
					for k in n:
						hmax = maxf(hmax, (Vector2(_sv[loop[k]].x, _sv[loop[k]].y) - Vector2(_sv[s_a].x, _sv[s_a].y)).dot(nin))
					var side_in := gs.dot(nin) < 0.0
					if absf(gs.dot(nin)) < 1e-9:
						_eval(mid2 + nin * minf(0.001, hmax * 0.25))
						side_in = _same_key(_rk, _sk[s_a])
					if side_in:
						if hmax > 0.0014:
							var jp2 := mid2 + nin * clampf(hmax * 0.5, 7e-4, 0.002)
							if _inside(loop, jp2):
								var go := _tri_g(o_a)
								var ds := _sd[s_a] + gs.dot(jp2 - Vector2(_sv[s_a].x, _sv[s_a].y))
								var do_ := _sd[o_a] + go.dot(jp2 - Vector2(_sv[o_a].x, _sv[o_a].y))
								var jps := _xvert(Vector3(jp2.x, jp2.y, _sz - clampf(ds, 0.0, RELIEF_MAX)), _sk[s_a], ds, gs, _scell[s_a])
								var jpo := _xvert(Vector3(jp2.x, jp2.y, _sz - clampf(do_, 0.0, RELIEF_MAX)), _sk[o_a], do_, go, _scell[o_a])
								var long_p := PackedInt32Array([jpo]) + (loop.slice(rs[1], n) if l0 == 2 else loop.slice(0, rs[1]))
								if depth == 0 or _poly_valid(long_p):
									_poly(PackedInt32Array([s_a, s_b, jps]))
									_poly(long_p)
									_tri_hard(s_a, jps, jpo)
									_tri_step(o_a, s_a, jpo)
									_tri_step(s_b, o_b, jps)
									_tri_hard(jps, o_b, jpo)
									_loop_vol = 0.0
									_loop_max = 0.0
									return true
						if depth > 0:
							return false                    # po uszczypnięciu nie udało się zamknąć garbika dachem: cofnij (unikaj dwustronnej ścianki)
		var p_a := loop.slice(0, rs[1])
		var p_b := loop.slice(rs[1], n)
		if depth > 0 and (not _poly_valid(p_a) or not _poly_valid(p_b)):
			return false
		var cx := _cross_step(loop[rs[1] - 1], loop[rs[1]], loop[0], loop[n - 1]) if l0 >= 3 and l1 >= 3 else PackedInt32Array()
		if cx.is_empty():
			_poly(p_a)
			_poly(p_b)
			_tri_step(loop[rs[1] - 1], loop[rs[1]], loop[0])     # stopień między prostą przez oba styki a obwodem
			_tri_step(loop[n - 1], loop[0], loop[rs[1]])
		else:
			_poly(PackedInt32Array([cx[0]]) + p_a)
			_poly(PackedInt32Array([cx[1]]) + p_b)
			_tri_step(loop[rs[1] - 1], loop[rs[1]], cx[0])
			_tri_step(loop[n - 1], loop[0], cx[0])
		_loop_vol = 0.0
		_loop_max = 0.0
		if depth > 0:
			var g0 := _tri_g(loop[0])
			var g1 := _tri_g(loop[rs[1]])
			var c0 := _sd[loop[0]] - g0.dot(Vector2(_sv[loop[0]].x, _sv[loop[0]].y))
			var c1 := _sd[loop[rs[1]]] - g1.dot(Vector2(_sv[loop[rs[1]]].x, _sv[loop[rs[1]]].y))
			for rr in 2:
				var seg := p_a if rr == 0 else p_b
				var gr := g0 if rr == 0 else g1
				var cr := c0 if rr == 0 else c1
				if seg.size() >= 3:
					var pm2 := Vector2.ZERO
					for v in seg:
						pm2 += Vector2(_sv[v].x, _sv[v].y)
					pm2 /= float(seg.size())
					var err2 := absf(_eval(pm2) - clampf(cr + gr.dot(pm2), 0.0, RELIEF_MAX))
					_loop_max = maxf(_loop_max, err2)
					var ar_s := 0.0
					for kk in range(1, seg.size() - 1):
						var pa2 := Vector2(_sv[seg[0]].x, _sv[seg[0]].y)
						ar_s += absf((Vector2(_sv[seg[kk]].x, _sv[seg[kk]].y) - pa2).cross(Vector2(_sv[seg[kk + 1]].x, _sv[seg[kk + 1]].y) - pa2)) * 0.5
					_loop_vol += err2 * ar_s
		return true
	# punkt styku J: najbliżej środka styków na obwodzie przy równości płaszczyzn na każdym styku ciągłym (najmniejsze kwadraty)
	var pc := PackedFloat64Array()                          # płaszczyzna odcinka: d = c + g · q
	var pg := PackedVector2Array()
	for r in nr:
		var p := loop[rs[r]]
		var g := _tri_g(p)
		pg.append(g)
		pc.append(_sd[p] - g.dot(Vector2(_sv[p].x, _sv[p].y)))
	var j0 := Vector2.ZERO
	var m11 := 1e-4
	var m12 := 0.0
	var m22 := 1e-4
	var v1 := 0.0
	var v2 := 0.0
	var ls_n := PackedVector2Array()                        # proste styków (n · q = b) do kandydatów J
	var ls_b := PackedFloat64Array()
	for r in nr:
		var xa := loop[rs[r + 1] - 1]
		var xb := loop[rs[r + 1] % n]
		j0 += Vector2(_sv[xa].x + _sv[xb].x, _sv[xa].y + _sv[xb].y) * 0.5
		var c := _sv[xa] == _sv[xb]
		var rn := (r + 1) % nr
		var nv := pg[r] - pg[rn]                           # styk ciągły: równość płaszczyzn; uskok: granica komórek brył albo płytek
		var bv := pc[rn] - pc[r]
		if not c:
			var vl := _vline(_scell[xa], _scell[xb])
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
	var jp_ok := _inside(loop, jp) if depth == 0 else _inside_j(loop, rs, nr, jp)
	if not jp_ok:                                           # J wewnątrz jądra obwodu (dla depth > 0 obwód bywa wklęsły — pilnujemy widoczności)
		jp = j0
		jp_ok = depth == 0 or _inside_j(loop, rs, nr, jp)
	var res := 0.0
	for k_ln in ls_n.size():
		res = maxf(res, absf(ls_n[k_ln].dot(jp) - ls_b[k_ln]))
	# proste styków nie przechodzą przez jeden punkt: najpierw najlepszy pojedynczy kandydat J (tylko przy istotnym błędzie objętości);
	# dla wielowęzłowych (nr >= 4) próbujemy analitycznie uszczypnąć ucho / klaster 4-stykowy w Q (tylko monotonicznie)
	var best := 0.0
	var best_max := 0.0
	var bad_r := -1
	if res > CAP_TOL or not jp_ok:
		best = _wedge_err(loop, rs, pc, pg, jp) if jp_ok else INF
		best_max = _wedge_max if jp_ok else INF
		bad_r = _wedge_bad_r if jp_ok else -1
		if (depth == 0 and best > WEDGE_TOL) or not jp_ok:
			var cand := PackedVector2Array()
			if depth == 0 or _inside_j(loop, rs, nr, j0):
				cand.append(j0)
			for a in ls_n.size():
				for b in range(a + 1, ls_n.size()):
					var dt := ls_n[a].cross(ls_n[b])
					if absf(dt) < 1e-6:
						continue
					var q := Vector2((ls_b[a] * ls_n[b].y - ls_b[b] * ls_n[a].y) / dt, (ls_n[a].x * ls_b[b] - ls_n[b].x * ls_b[a]) / dt)
					if not (_inside(loop, q) if depth == 0 else _inside_j(loop, rs, nr, q)):
						continue
					var dup_q := false
					for prev_q in cand:
						if q.distance_squared_to(prev_q) < 1e-6:
							dup_q = true
							break
					if not dup_q:
						cand.append(q)
			for q in cand:
				var e := _wedge_err(loop, rs, pc, pg, q, best)
				if e < best:
					best = e
					best_max = _wedge_max
					bad_r = _wedge_bad_r
					jp = q
					jp_ok = true
	if nr >= 4 and depth < 3 and (not jp_ok or best > WEDGE_TOL or best_max > 0.04):
		if _pinch_ear(loop, rs, nr, pc, pg, best, best_max, bad_r, jp_ok, depth):
			return true
	if depth > 0 and not jp_ok:
		return false
	_loop_vol = best
	_loop_max = best_max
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
		jv.append(_xvert(Vector3(jp.x, jp.y, _sz - sum / cnt), _sk[loop[rs[r]]], pc[r] + pg[r].dot(jp), pg[r], _scell[loop[rs[r]]]))
	var xs: Array[PackedInt32Array] = []                    # styk r: [X na ścianie r, X na ścianie r + 1], gdy uskok zmienia znak w drodze do J
	for r in nr:
		var rn := (r + 1) % nr
		var x := PackedInt32Array()
		if rs[r + 1] - rs[r] >= 2 and rs[rn + 1] - rs[rn] >= 2:
			x = _cross_step(loop[rs[r + 1] - 1], loop[rs[r + 1] % n], jv[r], jv[rn])
		xs.append(x)
	var full_ws: Array[PackedInt32Array] = []
	if depth > 0:
		for r in nr:
			var xp: PackedInt32Array = xs[(r + nr - 1) % nr]
			var xq: PackedInt32Array = xs[r]
			var fw := PackedInt32Array([jv[r]])
			if not xp.is_empty():
				fw.append(xp[1])
			for k in range(rs[r], rs[r + 1]):
				fw.append(loop[k])
			if not xq.is_empty():
				fw.append(xq[0])
			if not _poly_valid(fw):
				return false                                # wklęsły odcinek po uszczypnięciu nie ma czystego wachlarza CW — cofnij uszczypnięcie
			full_ws.append(fw)
	for r in nr:
		var xp: PackedInt32Array = xs[(r + nr - 1) % nr]
		var xq: PackedInt32Array = xs[r]
		if depth > 0:
			_poly(full_ws[r])                               # cały odcinek jako jeden wielokąt: `_apex` omija współliniowy albo wklęsły brzeg Q
		else:
			for k in range(rs[r], rs[r + 1] - 1):
				var w := PackedInt32Array([jv[r]])
				if k == rs[r] and not xp.is_empty():
					w.append(xp[1])                         # X styku przed odcinkiem na prostej J — początek odcinka
				w.append(loop[k])
				w.append(loop[k + 1])
				if k == rs[r + 1] - 2 and not xq.is_empty():
					w.append(xq[0])                         # X styku za odcinkiem na prostej koniec odcinka — J
				_poly(w)
		var xa := loop[rs[r + 1] - 1]
		var xb := loop[rs[r + 1] % n]
		var jn := jv[(r + 1) % nr]
		var top := xa                                       # wierzchołek wachlarza stopnia przy J: X albo styk
		if xq.is_empty():
			_tri_step(xa, xb, jn)
		else:
			_tri_step(xa, xb, xq[0])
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
	return true

## Test punktu wewnątrz prostego wielokąta `loop` (x–y, ray-cast + odstęp >= 0,2 mm od każdego niezerowego boku).
static func _pt_in_simple(loop: PackedInt32Array, q: Vector2) -> bool:
	var n := loop.size()
	var inside := false
	for k in n:
		var a := Vector2(_sv[loop[k]].x, _sv[loop[k]].y)
		var b := Vector2(_sv[loop[(k + 1) % n]].x, _sv[loop[(k + 1) % n]].y)
		var e := b - a
		var le2 := e.length_squared()
		if le2 > 1e-12:
			var t := clampf((q - a).dot(e) / le2, 0.0, 1.0)
			if q.distance_squared_to(a + e * t) < 3.6e-7:   # < 0,6 mm od boku
				return false
		if (a.y > q.y) != (b.y > q.y):
			var x_int := a.x + (q.y - a.y) * (b.x - a.x) / (b.y - a.y)
			if q.x < x_int:
				inside = not inside
	return inside

## Test czy odcinek `p0 → p1` nie przecina (ani nie dotyka na < 0,1 mm) żadnego niesąsiedniego boku `loop` poza zakresem odcinka `r`.
static func _seg_clear(loop: PackedInt32Array, p0: Vector2, p1: Vector2, skip_a: int, skip_b: int) -> bool:
	var n := loop.size()
	var d := p1 - p0
	var ld2 := d.length_squared()
	if ld2 < 1e-12:
		return false
	for k in n:
		var kn := (k + 1) % n
		var a := Vector2(_sv[loop[k]].x, _sv[loop[k]].y)
		var b := Vector2(_sv[loop[kn]].x, _sv[loop[kn]].y)
		if (a - b).length_squared() < 1e-12:
			continue
		if a.distance_squared_to(p0) < 1e-10 or b.distance_squared_to(p0) < 1e-10:
			continue
		if k == skip_a or kn == skip_a or k == skip_b or kn == skip_b:
			continue
		var e := b - a
		var cr := d.cross(e)
		if absf(cr) > 1e-12:
			var ba := a - p0
			var t := ba.cross(e) / cr
			var u := ba.cross(d) / cr
			if t >= -1e-4 and t <= 1.0 + 1e-4 and u >= -1e-4 and u <= 1.0 + 1e-4:
				return false
		# bliskość obcego wierzchołka `a` do odcinka p0 → p1
		var s := clampf((a - p0).dot(d) / ld2, 0.0, 1.0)
		if a.distance_squared_to(p0 + d * s) < 1.6e-7:      # < 0,4 mm
			return false
	return true

## Analityczne uszczypnięcie lokalnego ucha (1 odcinek — trójstyk, albo 2 sąsiednie odcinki o wspólnym Q — 4-styk bryła × płytka)
## wielowęzłowego obwodu `loop` (`nr >= 4`) w dokładnym punkcie Q = la × lb. Emituje dachy i ścianki odcinków klastra do Q z pełnym
## łańcuchem pionowym wszystkich głębokości w Q i rejestracją pośrednich wierzchołków w `_step_mid`. Przy pogorszeniu albo braku jądra
## w reszcie obwodu cofa wszystkie tablice bez śladu.
static func _pinch_ear(loop: PackedInt32Array, rs: PackedInt32Array, nr: int, pc: PackedFloat64Array, pg: PackedVector2Array, ref_vol: float, ref_max: float, bad_r: int, has_ref: bool, depth: int) -> bool:
	var n := loop.size()
	var ar := 0.0
	for k in n:
		ar += Vector2(_sv[loop[k]].x, _sv[loop[k]].y).cross(Vector2(_sv[loop[(k + 1) % n]].x, _sv[loop[(k + 1) % n]].y))
	var sg := signf(ar)
	var valid := PackedByteArray()
	valid.resize(nr)
	var q_of := PackedVector2Array()
	q_of.resize(nr)
	var dist_of := PackedFloat64Array()
	dist_of.resize(nr)
	var ev_vol := PackedFloat64Array()
	ev_vol.resize(nr)
	var ev_max := PackedFloat64Array()
	ev_max.resize(nr)
	for r in nr:
		var a_i := (rs[r] + n - 1) % n
		var b_i := rs[r + 1] % n
		var pa := loop[a_i]
		var r0 := loop[rs[r]]
		var r1 := loop[rs[r + 1] - 1]
		var pb := loop[b_i]
		var la := _break_line(pa, r0)
		var lb := _break_line(r1, pb)
		if la == Vector3.ZERO or lb == Vector3.ZERO:
			continue
		var dt := la.x * lb.y - la.y * lb.x
		if absf(dt) < 1e-3:
			continue
		var q := Vector2((la.z * lb.y - lb.z * la.y) / dt, (la.x * lb.z - lb.x * la.z) / dt)
		var cw_ok := true
		for k in range(rs[r], rs[r + 1] - 1):
			var u := Vector2(_sv[loop[k]].x, _sv[loop[k]].y)
			var v := Vector2(_sv[loop[k + 1]].x, _sv[loop[k + 1]].y)
			var e := v - u
			var le := e.length()
			if le > 1e-6 and e.cross(q - u) * sg < 6e-4 * le:
				cw_ok = false
				break
		if not cw_ok or not _pt_in_simple(loop, q):
			continue
		var pr0 := Vector2(_sv[r0].x, _sv[r0].y)
		var pr1 := Vector2(_sv[r1].x, _sv[r1].y)
		if not _seg_clear(loop, pr0, q, rs[r], a_i) or not _seg_clear(loop, pr1, q, rs[r + 1] - 1, b_i):
			continue
		var kr := _sk[r0]
		var eval_ok := true
		var ear_vol := 0.0
		var ear_max := 0.0
		for k in range(rs[r], rs[r + 1] - 1):
			var u := Vector2(_sv[loop[k]].x, _sv[loop[k]].y)
			var v := Vector2(_sv[loop[k + 1]].x, _sv[loop[k + 1]].y)
			if u.distance_squared_to(v) < 1e-12:
				continue
			var ar_w := absf((u - q).cross(v - q)) * 0.5
			var cm := (q + u + v) / 3.0
			var dm := _eval(cm)
			var err := absf(dm - clampf(pc[r] + pg[r].dot(cm), 0.0, RELIEF_MAX))
			if not _same_key(_rk, kr) and err > 0.015:
				eval_ok = false
				break
			ear_vol += err * ar_w
			ear_max = maxf(ear_max, err)
		if not eval_ok:
			continue
		valid[r] = 1
		q_of[r] = q
		dist_of[r] = maxf(q.distance_to(pr0), q.distance_to(pr1))
		ev_vol[r] = ear_vol
		ev_max[r] = ear_max
	# buduj kandydatów: 2-odcinkowe klastry 4-stykowe (sąsiednie r i r+1 o tym samym Q < 1 mm) mają pierwszeństwo przed pojedynczymi uszami
	var cands: Array = []                                   # [prio, r, cnt, q, ear_vol, ear_max]
	var in_pair := PackedByteArray()
	in_pair.resize(nr)
	for r in nr:
		if valid[r] == 0:
			continue
		var r2 := (r + 1) % nr
		if valid[r2] == 1 and q_of[r].distance_squared_to(q_of[r2]) < 1e-6:
			in_pair[r] = 1
			in_pair[r2] = 1
			var qm := (q_of[r] + q_of[r2]) * 0.5
			var dist := maxf(dist_of[r], dist_of[r2])
			var hit_bad := (r == bad_r or r2 == bad_r) and ref_max > 0.03
			cands.append([dist - 0.5 - (1.0 if hit_bad else 0.0), r, 2, qm, ev_vol[r] + ev_vol[r2], maxf(ev_max[r], ev_max[r2])])
	for r in nr:
		if valid[r] == 0 or in_pair[r] == 1:
			continue
		var prio := dist_of[r] - (1.0 if r == bad_r and ref_max > 0.03 else 0.0)
		cands.append([prio, r, 1, q_of[r], ev_vol[r], ev_max[r]])
	if cands.is_empty():
		return false
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
	var max_try := 2 if depth == 0 else 1
	var tried := 0
	for cand: Array in cands:
		tried += 1
		if tried > max_try:
			break
		var r: int = cand[1]
		var cnt: int = cand[2]
		var q: Vector2 = cand[3]
		var ear_vol: float = cand[4]
		var ear_max: float = cand[5]
		var r_prev := (r + nr - 1) % nr
		var r_last := (r + cnt - 1) % nr
		var r_next := (r + cnt) % nr
		var pa := loop[(rs[r] + n - 1) % n]
		var pb := loop[rs[r_last + 1] % n]
		var same_nb := _same_key(_sk[pa], _sk[pb])
		var si_mark := _si.size()
		var sv_mark := _sv.size()
		var sm_mark := _step_mid.duplicate() if _has_step_mid else {}
		var hsm_mark := _has_step_mid
		# wierzchołki w Q dla [r_prev, r, (r+1 jeśli cnt==2), r_next] z grupowaniem styków ciągłych (< 0,1 mm)
		var runs_q := PackedInt32Array([r_prev, r])
		if cnt == 2:
			runs_q.append((r + 1) % nr)
		if not same_nb:
			runs_q.append(r_next)
		var nq := runs_q.size()
		var dd := PackedFloat64Array()
		var grp := PackedInt32Array()
		for ii in nq:
			var rr := runs_q[ii]
			dd.append(clampf(pc[rr] + pg[rr].dot(q), 0.0, RELIEF_MAX))
			grp.append(ii)
		var z_tol := 5e-4 if cnt == 2 else 1e-4
		for ii in nq:
			for jj in range(ii + 1, nq):
				if grp[jj] != grp[ii] and absf(dd[ii] - dd[jj]) < z_tol:
					var old := grp[jj]
					for mm in nq:
						if grp[mm] == old:
							grp[mm] = grp[ii]
		var qv := PackedInt32Array()
		for ii in nq:
			var sm := 0.0
			var cn := 0
			for jj in nq:
				if grp[jj] == grp[ii]:
					sm += dd[jj]
					cn += 1
			var rr := runs_q[ii]
			var vref := pa if ii == 0 else (pb if (not same_nb and ii == nq - 1) else loop[rs[rr]])
			qv.append(_xvert(Vector3(q.x, q.y, _sz - sm / float(cn)), _sk[vref], pc[rr] + pg[rr].dot(q), pg[rr], _scell[vref]))
		var qp := qv[0]
		var qn := qp if same_nb else qv[nq - 1]
		# _cross_step na wszystkich ściankach klastra: 0 (la: r_prev|r), opcjonalnie 1 (lm: r|r+1), ostatnia (lb: r_last|r_next)
		var xcs: Array[PackedInt32Array] = []
		var w_xa := PackedInt32Array([pa])
		var w_xb := PackedInt32Array([loop[rs[r]]])
		var w_qa := PackedInt32Array([qp])
		var w_qb := PackedInt32Array([qv[1]])
		if cnt == 2:
			var r2 := (r + 1) % nr
			w_xa.append(loop[rs[r + 1] - 1])
			w_xb.append(loop[rs[r2]])
			w_qa.append(qv[1])
			w_qb.append(qv[2])
		w_xa.append(loop[rs[r_last + 1] - 1])
		w_xb.append(pb)
		w_qa.append(qv[cnt])
		w_qb.append(qn)
		for wi in w_xa.size():
			xcs.append(_cross_step(w_xa[wi], w_xb[wi], w_qa[wi], w_qb[wi]))
		# dachy odcinków klastra (1 albo 2)
		for ci in cnt:
			var rr := (r + ci) % nr
			var xp: PackedInt32Array = xcs[ci]
			var xq: PackedInt32Array = xcs[ci + 1]
			for k in range(rs[rr], rs[rr + 1] - 1):
				var w := PackedInt32Array([qv[ci + 1]])
				if k == rs[rr] and not xp.is_empty():
					w.append(xp[1])
				w.append(loop[k])
				w.append(loop[k + 1])
				if k == rs[rr + 1] - 2 and not xq.is_empty():
					w.append(xq[0])
				_poly(w)
		# ścianki klastra z pełnym łańcuchem wszystkich głębokości w Q
		for wi in w_xa.size():
			var xc: PackedInt32Array = xcs[wi]
			var top := w_xa[wi]
			if xc.is_empty():
				_tri_step(w_xa[wi], w_xb[wi], w_qb[wi])
			else:
				_tri_step(w_xa[wi], w_xb[wi], xc[0])
				top = xc[0]
			_tri_chain_q(top, w_qb[wi], w_qa[wi], qv)
		# rejestracja pośrednich głębokości między qp i qn dla ścianki reszty obwodu (w kolejności od qp.z do qn.z)
		if not same_nb:
			var za := _sv[qp].z
			var zb := _sv[qn].z
			var mids := PackedInt32Array()
			var mzs := PackedFloat32Array()
			for ci in cnt:
				var vm := qv[ci + 1]
				var zm := _sv[vm].z
				if (zm - za) * (zm - zb) < 0.0 and not mzs.has(zm):
					mzs.append(zm)
					mids.append(vm)
			if mids.size() == 2 and ((za < zb and mzs[0] > mzs[1]) or (za > zb and mzs[0] < mzs[1])):
				var tmp := mids[0]
				mids[0] = mids[1]
				mids[1] = tmp
			if mids.size() == 1:
				_step_mid[Vector2i(qp, qn)] = mids[0]
				_has_step_mid = true
			elif mids.size() == 2:
				_step_mid[Vector2i(qp, qn)] = mids[0]
				_step_mid[Vector2i(mids[0], qn)] = mids[1]
				_has_step_mid = true
		var ins := PackedInt32Array()
		if not xcs[0].is_empty():
			ins.append(xcs[0][0])
		ins.append(qp)
		if not same_nb:
			ins.append(qn)
		if not xcs[cnt].is_empty():
			ins.append(xcs[cnt][1])
		var nloop: PackedInt32Array
		if cnt == 2 and r == nr - 1:
			nloop = loop.slice(rs[1], rs[nr - 1]) + ins
		else:
			nloop = loop.slice(0, rs[r]) + ins + loop.slice(rs[r + cnt])
		if _emit_loop(nloop, depth + 1):
			var tot_vol := ear_vol + _loop_vol
			var tot_max := maxf(ear_max, _loop_max)
			var better := not has_ref \
				or (tot_vol <= ref_vol and tot_max <= maxf(ref_max, 0.025)) \
				or (tot_max < ref_max - 0.015 and tot_vol <= maxf(ref_vol * 1.15, WEDGE_TOL))
			if better:
				_loop_vol = tot_vol
				_loop_max = tot_max
				return true
		_si.resize(si_mark)
		_sv.resize(sv_mark)
		_sn.resize(sv_mark)
		_sc.resize(sv_mark)
		_sk.resize(sv_mark)
		_scell.resize(sv_mark)
		_sd.resize(sv_mark)
		_sg.resize(sv_mark)
		_scol.resize(sv_mark)
		_step_mid = sm_mark
		_has_step_mid = hsm_mark
	return false

## Łańcuch trójkątów ścianki pionowej od `top` przez wszystkie pośrednie głębokości w `qv` między `q_start` i `q_end` (bez T-styków).
static func _tri_chain_q(top: int, q_start: int, q_end: int, qv: PackedInt32Array) -> void:
	var za := _sv[q_start].z
	var zb := _sv[q_end].z
	var zs := PackedFloat32Array()
	for v in qv:
		var zv := _sv[v].z
		if (zv - za) * (zv - zb) < 0.0 and not zs.has(zv):
			zs.append(zv)
	if zs.is_empty():
		_tri_hard(top, q_start, q_end)
		return
	zs.sort()
	if za > zb:
		zs.reverse()
	var prev := q_start
	for zv in zs:
		for v in qv:
			if _sv[v].z == zv:
				_tri_hard(top, prev, v)
				prev = v
				break
	_tri_hard(top, prev, q_end)

## Trójkąt ścianki pionowej od krawędzi przejścia xa → xb do `apex`; rozbija się przez pośrednie wierzchołki w `_step_mid` (zero T-styków w Q).
static func _tri_step(xa: int, xb: int, apex: int) -> void:
	if _has_step_mid:
		var mid: int = _step_mid.get(Vector2i(xa, xb), -1)
		if mid >= 0:
			_tri_step(xa, mid, apex)
			_tri_step(mid, xb, apex)
			return
	_tri_hard(xa, xb, apex)

## Sprawdza czy wielokąt `p` (po deduplikacji) ma poprawny wachlarz o wyłącznie dodatnich (CW od +z) trójkątach.
static func _poly_valid(p: PackedInt32Array) -> bool:
	var q := PackedInt32Array()
	for v in p:
		if q.is_empty() or _sv[v] != _sv[q[q.size() - 1]]:
			q.append(v)
	while q.size() > 1 and _sv[q[q.size() - 1]] == _sv[q[0]]:
		q.resize(q.size() - 1)
	if q.size() < 3:
		return true
	if q.size() == 3:
		var e1 := _sv[q[1]] - _sv[q[0]]
		var e2 := _sv[q[2]] - _sv[q[0]]
		return e1.x * e2.y - e1.y * e2.x < 0.0
	return _apex(q) >= 0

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
	var a := _xvert(q, _sk[p0], lerpf(_sd[p0], _sd[p1], t), _sg[p0], _scell[p0])
	var b := _xvert(q, _sk[q0], lerpf(_sd[q0], _sd[q1], t), _sg[q0], _scell[q0])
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

## Dwa klucze na tej samej płaskiej płaszczyźnie przycięcia (d = 0 albo d = RELIEF_MAX): różne komórki, ale identyczna płaszczyzna i gradient ZERO.
static func _same_flat(ka: int, kb: int) -> bool:
	return ka >= 0 and kb >= 0 and (ka % 3) == (kb % 3) and (ka % 3) != 0

## Ta sama płaszczyzna w `_emit` i `_xseg`: ten sam klucz albo dwie komórki na tym samym płaskim przycięciu (`_same_flat`).
static func _same_key(ka: int, kb: int) -> bool:
	return ka == kb or _same_flat(ka, kb)

## Odcinek obwodu `loop` [a, b) leżący na jednej prostej 3D (współliniowy: np. 1D brzeg wygaszenia na kolumnie x0 / x1).
static func _collinear_run(loop: PackedInt32Array, a: int, b: int) -> bool:
	var v0 := _sv[loop[a]]
	var vn := _sv[loop[b - 1]]
	var dir := vn - v0
	var ld2 := dir.length_squared()
	if ld2 == 0.0:
		return _point_run(loop, a, b)
	for k in range(a + 1, b - 1):
		var d := _sv[loop[k]] - v0
		if d.cross(dir).length_squared() > 1e-10 * ld2:
			return false
	return true

## Gradient płaszczyzny ściany wierzchołka `v` dla bieżącego trójkąta: dla KEY_TIP zawsze z nachylenia jego cięciwy (`_tl_k`).
static func _tri_g(v: int) -> Vector2:
	return Vector2(RELIEF_EDGE * _tl_k, -RELIEF_EDGE) if _tip_on and _sk[v] == KEY_TIP else _sg[v]

## Punkt `q` wewnątrz wklęsłego obwodu `loop` po uszczypnięciu (`depth > 0`): leży ściśle wewnątrz wielokąta (>= 0,6 mm od każdego boku),
## promienie od `q` do punktów przejść nie przecinają boków, a każdy odcinek z `q` ma poprawny ściśle dodatni (CW) wierzchołek wachlarza
## (dopuszcza wklęsły narożnik Q w odcinku albo przedłużenie boku przez Q, o ile inny wierzchołek odcinka widzi cały odcinek).
static func _inside_j(loop: PackedInt32Array, rs: PackedInt32Array, nr: int, q: Vector2) -> bool:
	if _inside(loop, q):
		return true
	if not _pt_in_simple(loop, q):
		return false
	var n := loop.size()
	for r in nr:
		var a_i := (rs[r] + n - 1) % n
		var pr := Vector2(_sv[loop[rs[r]]].x, _sv[loop[rs[r]]].y)
		if not _seg_clear(loop, pr, q, rs[r], a_i):
			return false
	for r in nr:
		var a_i := rs[r]
		var b_i := rs[r + 1]
		var pts := PackedVector2Array([q])
		for k in range(a_i, b_i):
			var p := Vector2(_sv[loop[k]].x, _sv[loop[k]].y)
			if p != pts[pts.size() - 1]:
				pts.append(p)
		while pts.size() > 1 and pts[pts.size() - 1] == pts[0]:
			pts.resize(pts.size() - 1)
		var m := pts.size()
		if m < 3:
			continue
		var has_apex := false
		for a in m:
			var ok := true
			for k in range(1, m - 1):
				var e1 := pts[(a + k) % m] - pts[a]
				var e2 := pts[(a + k + 1) % m] - pts[a]
				var cr := e1.x * e2.y - e1.y * e2.x
				if cr >= 0.0:
					ok = false
					break
				var l1 := e1.length_squared()
				var l2 := e2.length_squared()
				if cr * cr <= maxf(1e-6 * l1 * l2, 4e-10 * maxf(l1, l2)):
					ok = false
					break
			if ok:
				has_apex = true
				break
		if not has_apex:
			return false
	return true

## Punkt `q` wewnątrz wypukłego obwodu `loop` (x–y) co najmniej 0,6 mm od każdego boku (bez drzazg i kandydatów na T-styki przy brzegu).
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
		if le > 1e-6 and e.cross(q - a) * sg < 6e-4 * le:
			return false
	return true

## Prosta styku pary wierzchołków przecięcia `xa`, `xb` jako n · q = b (|n| = 1; x, y — n, z — b): ciągły — równość płaszczyzn ich ścian,
## uskok — granica komórek (`_vline`); zero, gdy nieokreślona.
static func _break_line(xa: int, xb: int) -> Vector3:
	var nv := Vector2.ZERO
	var bv := 0.0
	if _sv[xa] == _sv[xb]:
		nv = _tri_g(xa) - _tri_g(xb)
		bv = _sd[xb] - _sd[xa] + nv.dot(Vector2(_sv[xa].x, _sv[xa].y))
	else:
		var vl := _vline(_scell[xa], _scell[xb])
		nv = Vector2(vl.x, vl.y)
		bv = vl.z
	var ln := nv.length()
	if ln < 1e-9:
		return Vector3.ZERO
	return Vector3(nv.x / ln, nv.y / ln, bv / ln)

## Odchyłka klinów z punktu J od `_eval`: suma |głębokość płaszczyzny odcinka − `_eval`| w środku klina i w dwóch punktach przy J
## razy trzecia część pola klina (m³); przerywa po przekroczeniu `bound`. Zapisuje też największą punktową odchyłkę w `_wedge_max`.
static func _wedge_err(loop: PackedInt32Array, rs: PackedInt32Array, pc: PackedFloat64Array, pg: PackedVector2Array, jp: Vector2, bound := INF) -> float:
	var e := 0.0
	var mx := 0.0
	var br := -1
	for r in rs.size() - 1:
		var pr := pc[r]
		var gr := pg[r]
		for k in range(rs[r], rs[r + 1] - 1):
			var a := Vector2(_sv[loop[k]].x, _sv[loop[k]].y)
			var b := Vector2(_sv[loop[k + 1]].x, _sv[loop[k + 1]].y)
			var ar := absf((a - jp).cross(b - jp)) * (0.5 / 3.0)
			var da := a - jp
			var db := b - jp
			var c0 := (jp + a + b) / 3.0
			var err0 := absf(_eval(c0) - clampf(pr + gr.dot(c0), 0.0, RELIEF_MAX))
			if err0 > mx:
				mx = err0
				br = r
			var c1 := jp + da * 0.3 + db * 0.1
			var err1 := absf(_eval(c1) - clampf(pr + gr.dot(c1), 0.0, RELIEF_MAX))
			if err1 > mx:
				mx = err1
				br = r
			var c2 := jp + da * 0.1 + db * 0.3
			var err2 := absf(_eval(c2) - clampf(pr + gr.dot(c2), 0.0, RELIEF_MAX))
			if err2 > mx:
				mx = err2
				br = r
			e += (err0 + err1 + err2) * ar
			if e >= bound:                                  # gorszy od najlepszego kandydata: dalej nie liczymy
				return e
	_wedge_max = mx
	_wedge_bad_r = br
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
## z wierzchołkiem poza płaszczyzną (przycięcie) albo w wygaszeniu u szczytu czoła — z normalnymi trójkątów. Deduplikacja kolejnych identycznych
## położeń (ze snapa lub scalenia wygaszenia), żeby `_apex` nie odrzucał wszystkich wierzchołków.
static func _poly(p: PackedInt32Array) -> void:
	var q := PackedInt32Array()
	for v in p:
		if q.is_empty() or _sv[v] != _sv[q[q.size() - 1]]:
			q.append(v)
	while q.size() > 1 and _sv[q[q.size() - 1]] == _sv[q[0]]:
		q.resize(q.size() - 1)
	if q.size() < 3:
		return
	p = q
	var force_hard := false
	if p.size() > 3:
		var a0 := _apex(p)
		if a0 < 0:
			force_hard = true
			# awaryjny wierzchołek: ten, który maksymalizuje najmniejsze dodatnie (CW) pole trójkąta wachlarza (nigdy na współliniowym boku)
			var best_min := -INF
			for a in p.size():
				var mn := INF
				for k in range(1, p.size() - 1):
					var e1 := _sv[p[(a + k) % p.size()]] - _sv[p[a]]
					var e2 := _sv[p[(a + k + 1) % p.size()]] - _sv[p[a]]
					mn = minf(mn, -(e1.x * e2.y - e1.y * e2.x))
				if mn > best_min:
					best_min = mn
					a0 = a
		if a0 > 0:
			p = p.slice(a0) + p.slice(0, a0)
	if force_hard:
		for k in range(1, p.size() - 1):
			_tri_hard(p[0], p[k], p[k + 1])
		return
	for v in p:
		if absf(_sz - _sv[v].z - _sd[v]) > 1e-4 or _sk[v] == KEY_TIP:          # wierzchołek poza płaszczyzną ściany (przycięty do 0–RELIEF_MAX): normalne trójkątów
			for k in range(1, p.size() - 1):
				_tri_hard(p[0], p[k], p[k + 1])
			return
	var n0 := _sn[p[0]]
	for k in range(1, p.size() - 1):
		var cr := (_sv[p[k]] - _sv[p[0]]).cross(_sv[p[k + 1]] - _sv[p[0]])
		var l2 := cr.length_squared()
		if l2 == 0.0:
			continue
		var dt := -cr.dot(n0)
		if dt <= 0.0 or dt * dt < 0.999 * l2:
			_tri_hard(p[0], p[k], p[k + 1])                 # drobna drzazga z szumem float32 (> 1,8° od ściany): normalna trójkąta zamiast przekłamania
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
			if e1.x * e2.y - e1.y * e2.x >= 0.0:            # wyłącznie ściśle CW od +z (bez zawijania przy wklęsłym wierzchołku Q)
				ok = false
				break
			if e1.cross(e2).length_squared() <= maxf(1e-6 * e1.length_squared() * e2.length_squared(), 4e-10 * maxf(e1.length_squared(), e2.length_squared())):
				ok = false
				break
		if ok:
			return a
	return -1

## Trójkąt z normalną trójkąta (twarda krawędź): trzy nowe wierzchołki z położeniem i kolorem wierzchołków a, b, c.
static func _tri_hard(a: int, b: int, c: int) -> void:
	var cr := (_sv[b] - _sv[a]).cross(_sv[c] - _sv[a])
	if cr.length_squared() == 0.0:
		return
	var nf := -cr.normalized()
	var i0 := _sv.size()
	_si.append(i0)
	_si.append(i0 + 1)
	_si.append(i0 + 2)
	_sv.append(_sv[a]); _sv.append(_sv[b]); _sv.append(_sv[c])
	_sn.append(nf); _sn.append(nf); _sn.append(nf)
	_sc.append(_sc[a]); _sc.append(_sc[b]); _sc.append(_sc[c])
	_sk.append(_sk[a]); _sk.append(_sk[b]); _sk.append(_sk[c])
	_scell.append(_scell[a]); _scell.append(_scell[b]); _scell.append(_scell[c])
	_sd.append(_sd[a]); _sd.append(_sd[b]); _sd.append(_sd[c])
	_sg.append(_sg[a]); _sg.append(_sg[b]); _sg.append(_sg[c])
	_scol.append(-1); _scol.append(-1); _scol.append(-1)

## Nowy wierzchołek płachty w położeniu `p` na płaszczyźnie ściany `k` (głębokość `d` bez przycięcia, gradient `g`, normalna ściany, komórka `ck`).
static func _xvert(p: Vector3, k: int, d: float, g: Vector2, ck: int) -> int:
	_sv.append(p)
	_sn.append(Vector3(g.x, g.y, 1.0).normalized())
	_sc.append(_col(p))
	_sk.append(k)
	_scell.append(ck)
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
	var ev := pb - pa
	_xs_a = a
	_xs_b = b
	# lokalna współrzędna głębokości wzdłuż krawędzi d(t) = c + (g · ev) · t (float64 względem pa: bez utraty cyfr znaczących przy dużym |x|)
	_xseg(out, pa, ev, 0.0, 1.0, _sk[a], _scell[a], _sd[a], ga, _sk[b], _scell[b], _sd[b] - (gb.x * ev.x + gb.y * ev.y), gb, 0)
	if a != u:
		out.reverse()
	return out

## Styk ścian `ka` (lokalna głębokość d_a(t) = ca + (ga · ev) · t w float64, komórka `cka`, na początku przedziału) i `kb` (`ckb`, na końcu)
## w przedziale [t0, t1] krawędzi pa + ev · t: połowienie po kluczu (`_eval`); trzecia ściana po drodze — dwa styki, przed nią i za nią
## (do dwóch poziomów; 1D brzeg płyty `-1`/`-2` na końcu odcina się bez spalania poziomu rekurencji). Styk ciągły (ściany jednej bryły,
## wygaszenie): punkt równości płaszczyzn (prosta krawędź). Inaczej uskok w połowie przedziału (albo na dwusiecznej ziaren), głębokość z
## płaszczyzny każdej strony; przy nieprzyciętej ścianie, której płaszczyzna na styku wchodzi w przycięcie (0 / RELIEF_MAX), wstawia
## brakujący ciągły punkt przejścia. Dopisuje pary wierzchołków do `out`.
static func _xseg(out: PackedInt32Array, pa: Vector2, ev: Vector2, t0: float, t1: float, ka: int, cka: int, ca: float, ga: Vector2, kb: int, ckb: int, cb: float, gb: Vector2, lvl: int) -> void:
	if _same_flat(ka, kb):                                     # obie komórki na tej samej płaskiej płaszczyźnie (d = 0 albo d = RELIEF_MAX): tnij tylko gdy po drodze wystaje garb
		if lvl < 2:
			for u: float in [0.5, 0.25, 0.75]:
				var tm := lerpf(t0, t1, u)
				var qm := pa + ev * tm
				var dm := _eval(qm)
				if not _same_flat(_rk, ka):
					var km := _rk
					var ckm := _rck
					var gm := _rg
					var cm := dm - (gm.x * ev.x + gm.y * ev.y) * tm
					_xseg(out, pa, ev, t0, tm, ka, cka, ca, ga, km, ckm, cm, gm, lvl + 1)
					_xseg(out, pa, ev, tm, t1, km, ckm, cm, gm, kb, ckb, cb, gb, lvl + 1)
					return
		return
	var ga_e := ga.x * ev.x + ga.y * ev.y
	var gb_e := gb.x * ev.x + gb.y * ev.y
	var den := ga_e - gb_e
	var snap_lim := maxf(1e-4, SNAP_T * absf(den))
	if t0 == 0.0 and absf(cb - ca) < snap_lim:
		_eval(pa + ev * SNAP_CHK)
		if _same_key(_rk, kb):                                 # para w położeniu końca a (niezależnie od b i przy den ≈ 0, np. górna krawędź tip)
			out.append(_xvert(_sv[_xs_a], ka, ca, ga, cka))
			out.append(_xvert(_sv[_xs_a], kb, cb, gb, ckb))
			return
	if t0 == 0.0 and (ka == -1 or ka == -2):                   # 1D brzeg płyty w końcu a: zdejmij ciągłe przejście do sąsiedniego pasa bez zużywania `lvl`
		var d1 := _eval(pa + ev * SNAP_CHK)
		if not _same_key(_rk, ka):
			var k1 := _rk
			var ck1 := _rck
			var g1 := _rg
			var g1_e := g1.x * ev.x + g1.y * ev.y
			var c1 := d1 - g1_e * SNAP_CHK
			if absf(c1 - ca) < maxf(1e-4, SNAP_T * absf(ga_e - g1_e)) and (_same_key(k1, kb) or (k1 != -1 and (ka == -1 or k1 != -2))):
				out.append(_xvert(_sv[_xs_a], ka, ca, ga, cka))
				out.append(_xvert(_sv[_xs_a], k1, c1, g1, ck1))
				if _same_key(k1, kb):
					return
				ka = k1
				cka = ck1
				ca = c1
				ga = g1
				ga_e = g1_e
				den = ga_e - gb_e
				snap_lim = maxf(1e-4, SNAP_T * absf(den))
	var pb := pa + ev
	if t1 == 1.0 and absf((cb + gb_e) - (ca + ga_e)) < snap_lim:
		_eval(pa + ev * (1.0 - SNAP_CHK))
		if _same_key(_rk, ka):                                 # para w położeniu końca b
			out.append(_xvert(_sv[_xs_b], ka, ca + ga_e, ga, cka))
			out.append(_xvert(_sv[_xs_b], kb, cb + gb_e, gb, ckb))
			return
	if t1 == 1.0 and (kb == -1 or kb == -2):                   # 1D brzeg płyty w końcu b: zdejmij ciągłe przejście po rekurencji bez zużywania `lvl`
		var d1 := _eval(pa + ev * (1.0 - SNAP_CHK))
		if not _same_key(_rk, kb):
			var k1 := _rk
			var ck1 := _rck
			var g1 := _rg
			var g1_e := g1.x * ev.x + g1.y * ev.y
			var c1 := d1 - g1_e * (1.0 - SNAP_CHK)
			if absf((c1 + g1_e) - (cb + gb_e)) < maxf(1e-4, SNAP_T * absf(g1_e - gb_e)) and (_same_key(ka, k1) or (k1 != -1 and (kb == -1 or k1 != -2))):
				if not _same_key(ka, k1):
					_xseg(out, pa, ev, t0, 1.0, ka, cka, ca, ga, k1, ck1, c1, g1, lvl)
				out.append(_xvert(_sv[_xs_b], k1, c1 + g1_e, g1, ck1))
				out.append(_xvert(_sv[_xs_b], kb, cb + gb_e, gb, ckb))
				return
	if absf(den) > 1e-12:                                      # styk ciągły: równość płaszczyzn sprawdzona tuż przed i za (bez połowienia)
		var tr := (cb - ca) / den
		if tr > t0 + 0.004 and tr < t1 - 0.004:
			var qr := pa + ev * tr
			var dr := ca + ga_e * tr
			if dr > 0.0 and dr < RELIEF_MAX:
				_eval(pa + ev * (tr - 0.002))
				if _same_key(_rk, ka):
					var cka_r := _rck
					_eval(pa + ev * (tr + 0.002))
					if _same_key(_rk, kb):
						var zr := _sz - dr
						out.append(_xvert(Vector3(qr.x, qr.y, zr), ka, dr, ga, cka_r))
						out.append(_xvert(Vector3(qr.x, qr.y, zr), kb, cb + gb_e * tr, gb, _rck))
						return
	var lo := t0
	var hi := t1
	for it in CROSS_IT:
		var tm := (lo + hi) * 0.5
		var q := pa + ev * tm
		var dm := _eval(q)
		if _rk == ka or _same_flat(_rk, ka):
			lo = tm
			ka = _rk                                           # zaktualizuj komórkę (także pod wygaszeniem / przycięciem) dla dokładnego `_vline`
			cka = _rck
		elif _rk == kb or _same_flat(_rk, kb):
			hi = tm
			kb = _rk
			ckb = _rck
		elif lvl < 2:
			var km := _rk
			var ckm := _rck
			var gm := _rg
			var cm := dm - (gm.x * ev.x + gm.y * ev.y) * tm
			_xseg(out, pa, ev, lo, tm, ka, cka, ca, ga, km, ckm, cm, gm, lvl + 1)
			_xseg(out, pa, ev, tm, hi, km, ckm, cm, gm, kb, ckb, cb, gb, lvl + 1)
			return
		else:
			break
	var t := (lo + hi) * 0.5
	var cont := false
	if absf(den) > 1e-12:
		var tr := (cb - ca) / den
		if tr > lo and tr < hi:                                # punkt zawsze wewnątrz krawędzi: na wierzchołku siatki dawał pionowe drzazgi
			t = tr
			cont = true
	if not cont:                                               # uskok na granicy komórek: dokładnie na dwusiecznej ziaren (także pod wygaszeniem)
		var vl := _vline(cka, ckb)
		var nd := vl.x * ev.x + vl.y * ev.y
		if absf(nd) > 1e-12:
			var tv := (vl.z - (vl.x * pa.x + vl.y * pa.y)) / nd
			if tv >= lo and tv <= hi and tv > 0.0 and tv < 1.0:
				var qv := pa + ev * tv
				if qv != pa and qv != pb:
					t = tv
	var q := pa + ev * t
	var da := ca + ga_e * t
	var db := cb + gb_e * t
	# przegapiony wąski pasek przycięcia (d <= 0 albo d >= RELIEF_MAX) tuż przy styku: wstaw ciągły punkt przejścia w (lo, t) / (t, hi)
	var ka_eff := ka
	var ga_eff := ga
	var da_eff := da
	var ta_pos := -1.0
	var lim_a := 0.0
	var qa := Vector2.ZERO
	if ka >= 0 and (ka % 3) == 0 and (da >= RELIEF_MAX or da <= 0.0):
		lim_a = RELIEF_MAX if da >= RELIEF_MAX else 0.0
		var ka_clip := ka + (2 if da >= RELIEF_MAX else 1)
		if absf(ga_e) > 1e-12:
			var ta := (lim_a - ca) / ga_e
			if ta > lo + 1e-5 and ta < t - 1e-5:
				qa = pa + ev * ta
				if qa != pa and (qa.x != q.x or qa.y != q.y):
					_eval(pa + ev * ((ta + t) * 0.5))
					if _rk == ka_clip:
						_eval(pa + ev * ((lo + ta) * 0.5))
						if _rk == ka:
							ta_pos = ta
							ka_eff = ka_clip
							ga_eff = Vector2.ZERO
							da_eff = lim_a
	var kb_eff := kb
	var gb_eff := gb
	var db_eff := db
	var tb_pos := -1.0
	var lim_b := 0.0
	var qb := Vector2.ZERO
	if kb >= 0 and (kb % 3) == 0 and (db >= RELIEF_MAX or db <= 0.0):
		lim_b = RELIEF_MAX if db >= RELIEF_MAX else 0.0
		var kb_clip := kb + (2 if db >= RELIEF_MAX else 1)
		if absf(gb_e) > 1e-12:
			var tb := (lim_b - cb) / gb_e
			if tb > t + 1e-5 and tb < hi - 1e-5:
				qb = pa + ev * tb
				if qb != pb and (qb.x != q.x or qb.y != q.y):
					_eval(pa + ev * ((t + tb) * 0.5))
					if _rk == kb_clip:
						_eval(pa + ev * ((tb + hi) * 0.5))
						if _rk == kb:
							tb_pos = tb
							kb_eff = kb_clip
							gb_eff = Vector2.ZERO
							db_eff = lim_b
	if ta_pos >= 0.0:
		var zqa := _sz - lim_a
		out.append(_xvert(Vector3(qa.x, qa.y, zqa), ka, lim_a, ga, cka))
		out.append(_xvert(Vector3(qa.x, qa.y, zqa), ka_eff, lim_a, Vector2.ZERO, cka))
	if not _same_key(ka_eff, kb_eff):
		var za := _sz - clampf(da_eff, 0.0, RELIEF_MAX)
		var z_cont := cont and ta_pos < 0.0 and tb_pos < 0.0
		out.append(_xvert(Vector3(q.x, q.y, za), ka_eff, da_eff, ga_eff, cka))
		out.append(_xvert(Vector3(q.x, q.y, za if z_cont else _sz - clampf(db_eff, 0.0, RELIEF_MAX)), kb_eff, db_eff, gb_eff, ckb))
	if tb_pos >= 0.0:
		var zqb := _sz - lim_b
		out.append(_xvert(Vector3(qb.x, qb.y, zqb), kb_eff, lim_b, Vector2.ZERO, ckb))
		out.append(_xvert(Vector3(qb.x, qb.y, zqb), kb, lim_b, gb, ckb))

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
