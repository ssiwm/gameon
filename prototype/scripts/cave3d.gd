extends RefCounted
## Skalne nawisy widoku 3D (przegląd budynków 2026-11-19): płyta litej skały wisząca nad ścieżką w lesie (1.1 „jaskinia pod skalnym
## sufitem”) w 3D była blokiem gruntu lasu w powietrzu, z lasem za i pod nim. Wychodnia skalna z wydrążeniem: kafle płyty w materiale
## skały (`Level3D.rock_rects`), za płaszczyzną gry strop jaskini w głąb, tylna ściana, boki i zbocza wychodni schodzące do gruntu po obu
## końcach płyty. Wnętrze zasłonięte od nieba (AO w alfie koloru wierzchołków), skalne dno nad gruntem i nieregularne obrzeże wylotu
## (bez tego wnętrze czytało się z boku jak płaska, prześwitująca tafla). Czysta oprawa: bez kolizji, wpływu na wzrok wrogów, hałas i Uwagę; mapa ASCII, ścieżka i nawigacja bez zmian.
## Czoła zboczy i obrzeże wylotu (1.7.925): bryły skały z płaskich ścian (`_relief`: płaszczyzny brył w upadzie warstw 13,9° i płytki
## na wierzchu, 0–RELIEF_MAX za tłem gry) z twardymi krawędziami — gładkie wybrzuszenia czytały się jak plastelina; płaskie 17-metrowe
## czoło zbocza wyglądało na tekturę. Czoło w FACE_CHUNKS węzłach na stronę (odrzucanie poza kadrem). `--flatcave`: płaskie jak do 1.7.924.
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
const RELIEF_CELL := 0.15                  ## m: siatka brył; trójkąty cięte na stykach ścian (`_emit`), więc krawędzie proste i przy 15 cm (przy 10 cm ok. 125 tys. trójkątów)
const RELIEF_SUB := 3                      ## podziały pary obrzeża (STEP): wiersze ościeża co ~0,17 m, te same co wiersze czoła na szwie
const RELIEF_EDGE := 1.2                   ## nachylenie wygaszania brył przy brzegach (50°): spód i końce płyty, wierzchołek czoła
const BED_C := 0.97077                     ## cos upadu warstw skały (13,9°)
const BED_S := 0.24004                     ## sin upadu warstw skały
const BLOCK := Vector2(2.4, 1.3)           ## m: komórka bryły wzdłuż i w poprzek warstw
const SLAB := Vector2(0.8, 0.45)           ## m: komórka płytki na bryle (schodki łupków)
const FACE_CHUNKS := 3                     ## czoło zbocza w tylu węzłach na stronę: część poza kadrem odpada w odrzucaniu widoku i cieni latarki
const P_BLK := 19                          ## parametry bryły w tablicy: podstawa, nachylenie u, v, 4 × (kierunek u, v, spadek, zasięg)
const P_SLB := 3                           ## parametry płytki: stopień, nachylenie u, v
const CROSS_IT := 5                        ## kroki połowienia przy szukaniu uskoku na krawędzi siatki (15 cm / 2⁵ ≈ 5 mm)

static var _noise: FastNoiseLite
static var _noise_big: FastNoiseLite
static var _noise_col: FastNoiseLite
static var _mat: Material
static var _occ: Dictionary = {}           ## granice wnętrza budowanej jaskini (`_bounds`), puste dla ścian zewnętrznych — zasłonięcie w `_tri`
static var relief := not OS.get_cmdline_user_args().has("--flatcave")   ## bryły na czołach; `--flatcave` (zrzuty i koszt A/B): płaskie jak do 1.7.924
static var _gate := Vector3.ZERO           ## x0, x1, yb budowanej jaskini: bryły gasną przy spodzie płyty i przy jej końcach nad nim
static var _gate_bot := 0.0                ## m: y najniższego wiersza czoła; wiersze _gate_bot + j · _gate_dy wspólne z ościeżami
static var _gate_n0 := 0                   ## wierszy czoła pod gruntem: ościeże zaczyna się od wiersza _gate_n0
static var _gate_dy := 0.1                 ## m: odstęp wierszy czoła i ościeży
static var _rg := Vector2.ZERO             ## gradient głębokości ostatniego `_relief` w x–y
static var _rk := 0                        ## klucz ściany ostatniego `_relief` (−1: wygaszenie — krawędź zawsze twarda)
static var _t_o: Array[Vector2i] = [Vector2i.ZERO, Vector2i.ZERO]       ## tablice komórek (0 — bryły, 1 — płytki): pierwsza komórka,
static var _t_w := PackedInt32Array([0, 0])                              ## szerokość tablicy,
static var _t_s: Array[PackedVector2Array] = [PackedVector2Array(), PackedVector2Array()]   ## ziarna komórek (w jednostkach komórki)
static var _t_p: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]   ## i ich parametry (P_BLK / P_SLB na komórkę)
static var _sv := PackedVector3Array()     ## budowana płachta (`_sheet`): położenia — najpierw wierzchołki siatki, potem dodane
static var _sn := PackedVector3Array()     ## normalne
static var _sc := PackedColorArray()       ## kolory
static var _si := PackedInt32Array()       ## indeksy trójkątów
static var _sk := PackedInt64Array()       ## klucze ścian wierzchołków siatki (−1: wygaszenie)
static var _sd := PackedFloat64Array()     ## m: głębokość wierzchołków siatki
static var _sg := PackedVector2Array()     ## gradient głębokości w x–y: płaszczyzna ściany d + g · (q − p)
static var _sz := 0.0                      ## z płaszczyzny płachty
static var _xc := {}                       ## krawędź siatki → wierzchołki przecięcia ze stykiem ścian (`_xedge`)
static var _cache_key := ""                ## ostatnia budowa (wpisy CAVES i `relief`): restart misji bierze siatki stąd zamiast liczyć je od nowa (~0,4 s na 1.1)
static var _cache: Array = []             ## [nazwa węzła, ArrayMesh] ostatniej budowy
static var _cache_n := 0                   ## liczba jaskiń ostatniej budowy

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

## Bryły jaskiń w warstwie świata (z cieniem): węzeł „Cave%d” (wnętrze, zbocza, wierzch, warga stropu) i z bryłami na czołach
## „Cave%dFaceL0..” / „Cave%dFaceR0..” (czoło zbocza, ościeże w pierwszym). Zwraca liczbę zbudowanych jaskiń.
static func build(parent: Node3D, caves: Array) -> int:
	if caves.is_empty():
		return 0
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
	var key := var_to_str(caves) + str(relief)
	if key == _cache_key:
		for it: Array in _cache:
			_node(parent, it[0], it[1])
		return _cache_n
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
		_rect(mesh, Vector3(x0, float(b["yg"]) + FLOOR_UP, zf), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, 0.0, zd - zf), Vector3.UP, 0.12)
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
		else:
			_lip(mesh, lip_l, zf)
			_lip(mesh, lip_r, zf)
			_lip(mesh, lip_t, zf - 0.01)
		# zewnątrz: wierzch wychodni i zbocza do gruntu (z przodu czoło zbocza za bryłą gry)
		_rect(mesh, Vector3(x0, yt, zf), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, 0.0, zb - zf), Vector3.UP, 0.5)
		for s in 2:
			var side := -1.0 if s == 0 else 1.0
			_slope(mesh, x0 if s == 0 else x1, side, yt, yg, w, zf, zb, faces[s] if relief else [])
		_node(parent, "Cave%d" % n, mesh)
		_cache.append(["Cave%d" % n, mesh])
		for s in faces.size():
			for c in FACE_CHUNKS:
				var fm: ArrayMesh = faces[s][c]
				if fm.get_surface_count() > 0:
					var nm := "Cave%dFace%s%d" % [n, "LR"[s], c]
					_node(parent, nm, fm)
					_cache.append([nm, fm])
		n += 1
	_cache_key = key
	_cache_n = n
	return n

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
	var sname := "face_l" if side < 0.0 else "face_r"
	for c in meshes.size():
		var k0 := floori(float(last * c) / meshes.size())
		var k1 := floori(float(last * (c + 1)) / meshes.size())
		_sheet(meshes[c], base.slice(k0, k1 + 1), tip.slice(k0, k1 + 1), zf, _gate_dy, true, sname, _gate_bot)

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
## mapa normalnych shadera skały). Ustawia `_rg` (gradient w x–y) i `_rk` (klucz płaskiej ściany; −1 przy wygaszeniu przy płycie).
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
	# wygaszenie przy płycie: do zera wzdłuż spodu płyty (yb, w [x0, x1]) i wzdłuż jej końców nad yb (poza [x0, x1]) — tam czoło styka się z kaflami
	var cap := RELIEF_EDGE * (maxf(0.0, _gate.z - y) + maxf(0.0, maxf(_gate.x - x, x - _gate.y)))
	if cap < d:
		d = cap
		_rk = -1
	return d

## Płachta brył na płaszczyźnie z = `z`: proste kolumny base[k] → tip[k], wierzchołek co `dy` od podstawy (ostatni dokładnie na tip[k]);
## `tip_gate` — bryły gasną do zera przy wierzchołku. `y0` (czoło zbocza): wiersze z jednego wyrażenia float64 (`_row`). Trójkąty
## z `_emit`, tablice wierzchołków wprost do `add_surface_from_arrays` (SurfaceTool z `index()` był najwolniejszy), powierzchnia `sname`.
## Zwraca wierzchołki końców kolumn (krawędź grzbietu obrzeża).
static func _sheet(mesh: ArrayMesh, base: PackedVector2Array, tip: PackedVector2Array, z: float, dy: float, tip_gate: bool, sname: String, y0 := NAN) -> PackedVector3Array:
	_sv = PackedVector3Array()
	_sn = PackedVector3Array()
	_sc = PackedColorArray()
	_si = PackedInt32Array()
	_sk = PackedInt64Array()
	_sd = PackedFloat64Array()
	_sg = PackedVector2Array()
	_sz = z
	_xc = {}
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
				s = ln
			var d := _relief(p.x, p.y)
			var key := _rk
			if tip_gate and RELIEF_EDGE * (ln - s) < d:
				d = RELIEF_EDGE * (ln - s)
				key = -1
			var q := Vector3(p.x, p.y, z - d)
			_sv.append(q)
			_sn.append(Vector3(_rg.x, _rg.y, 1.0).normalized())
			_sc.append(_col(q))
			_sk.append(key)
			_sd.append(d)
			_sg.append(_rg)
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
			var ac := _sk[a0] >= 0 and _sk[a0] == _sk[b1]
			var bd := _sk[b0] >= 0 and _sk[b0] == _sk[a1]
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
	_xc = {}
	return tv

## Trójkąt wierzchołków siatki i, j, l (przód zgodnie z ruchem wskazówek zegara widziany od +z — kamera; zdegenerowane pomija). Cały
## na jednej ścianie bryły (ten sam klucz): wierzchołki siatki z normalną ściany. Przez styk dwóch ścian (dwa klucze, przecięcia na dwóch
## krawędziach): podział dokładnie na styku, każda część z normalną swojej ściany, przy uskoku (sąsiednie bryły, płytki) pionowy stopień —
## cięciwa przez styk robiła na krawędziach brył ząbki co oczko siatki. Reszta (trzy ściany, wygaszenie, styk bez czystego przecięcia):
## cięciwa albo wachlarz ze środka przez przecięcia krawędzi, z normalnymi trójkątów (twarde krawędzie).
static func _emit(i: int, j: int, l: int) -> void:
	var fn := (_sv[j] - _sv[i]).cross(_sv[l] - _sv[i])
	if fn.length_squared() == 0.0:
		return
	if fn.z > 0.0:
		var t := j
		j = l
		l = t
	if _sk[i] >= 0 and _sk[i] == _sk[j] and _sk[j] == _sk[l]:
		_si.append(i)
		_si.append(j)
		_si.append(l)
		return
	var vs := [i, j, l]
	var e := [_xedge(i, j), _xedge(j, l), _xedge(l, i)]       # krawędź k od vs[k] do vs[k + 1]: [wierzchołek po stronie początku, końca]
	var nx := 0
	var free := -1
	for k in 3:
		if (e[k] as PackedInt32Array).is_empty():
			free = k
		else:
			nx += 1
	if nx == 0:
		_tri_hard(i, j, l)
		return
	if nx == 2:
		var a: int = vs[free]                                    # krawędź a–b bez przecięcia, c — samotny wierzchołek drugiej ściany
		var b: int = vs[(free + 1) % 3]
		var c: int = vs[(free + 2) % 3]
		if _sk[a] == _sk[b] and _sk[c] != _sk[a]:
			var x2: PackedInt32Array = e[(free + 1) % 3]          # na b–c: [strona b, strona c]
			var x1: PackedInt32Array = e[(free + 2) % 3]          # na c–a: [strona c, strona a]
			_poly(PackedInt32Array([a, b, x2[0], x1[1]]))         # ściana a i b
			_poly(PackedInt32Array([x2[1], c, x1[0]]))            # ściana c
			_tri_hard(x1[1], x2[0], x2[1])                         # stopień między nimi (przy styku ciągłym zdegenerowany — pominięty)
			_tri_hard(x1[1], x2[1], x1[0])
			return
	var loop := PackedInt32Array()
	for k in 3:
		loop.append(vs[k])
		var x: PackedInt32Array = e[k]
		if not x.is_empty():
			loop.append(x[0])
			loop.append(x[1])
	var mid := (_sv[i] + _sv[j] + _sv[l]) / 3.0
	var ic := _xvert(mid, Vector3.BACK)
	for k in loop.size():
		_tri_hard(ic, loop[k], loop[(k + 1) % loop.size()])

## Wielokąt wypukły wierzchołków płachty na jednej ścianie bryły (wspólne normalne ściany): wachlarz od pierwszego, zdegenerowane pominięte.
static func _poly(p: PackedInt32Array) -> void:
	for k in range(1, p.size() - 1):
		if (_sv[p[k]] - _sv[p[0]]).cross(_sv[p[k + 1]] - _sv[p[0]]).length_squared() == 0.0:
			continue
		_si.append(p[0])
		_si.append(p[k])
		_si.append(p[k + 1])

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

## Nowy wierzchołek płachty (położenie `p`, normalna `n`); zwraca jego numer.
static func _xvert(p: Vector3, n: Vector3) -> int:
	_sv.append(p)
	_sn.append(n)
	_sc.append(_col(p))
	return _sv.size() - 1

## Przecięcie krawędzi siatki u–v ze stykiem dwóch ścian: [wierzchołek po stronie u, po stronie v] (ten sam punkt przy styku ciągłym,
## dwa nad sobą przy uskoku) albo pusto. Liczone raz na krawędź — oba trójkąty krawędzi dostają te same wierzchołki (bez szczelin).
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
	return PackedInt32Array([r[1], r[0]])

## Styk ścian na krawędzi u–v (u < v): klucze różne, oba ≥ 0 (bez wygaszenia). Połowienie odcinka po kluczu `_relief` (kierunek
## z położeń końców, więc płachty po obu stronach szwu liczą ten sam punkt); trzecia ściana po drodze — pusto (cięciwa). Ściany jednej
## bryły stykają się ciągle: punkt to równość ich płaszczyzn (prosta krawędź). Inaczej uskok w połowie przedziału, głębokość z płaszczyzny
## każdej strony.
static func _xcross(u: int, v: int) -> PackedInt32Array:
	var ku := _sk[u]
	var kv := _sk[v]
	if ku < 0 or kv < 0 or ku == kv:
		return PackedInt32Array()
	var a := u
	var b := v
	if _sv[b] < _sv[a]:
		a = v
		b = u
	var pa := Vector2(_sv[a].x, _sv[a].y)
	var ev := Vector2(_sv[b].x, _sv[b].y) - pa
	var lo := 0.0
	var hi := 1.0
	for it in CROSS_IT:
		var tm := (lo + hi) * 0.5
		var q := pa + ev * tm
		_relief(q.x, q.y)
		if _rk == _sk[a]:
			lo = tm
		elif _rk == _sk[b]:
			hi = tm
		else:
			return PackedInt32Array()
	var ga := _sg[a]
	var gb := _sg[b]
	var t := (lo + hi) * 0.5
	var cont := false
	var den := (ga - gb).dot(ev)
	if absf(den) > 1e-9:
		var tr := -(_sd[a] - _sd[b] + gb.dot(ev)) / den
		if tr > lo and tr < hi:                                # punkt zawsze wewnątrz krawędzi: na wierzchołku siatki dawał pionowe drzazgi
			t = tr
			cont = true
	var da := clampf(_sd[a] + ga.dot(ev * t), 0.0, RELIEF_MAX)
	var db := da if cont else clampf(_sd[b] + gb.dot(ev * (t - 1.0)), 0.0, RELIEF_MAX)
	var q := pa + ev * t
	var ia := _xvert(Vector3(q.x, q.y, _sz - da), _sn[a])
	var ib := _xvert(Vector3(q.x, q.y, _sz - db), _sn[b])
	return PackedInt32Array([ia, ib]) if a == u else PackedInt32Array([ib, ia])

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
