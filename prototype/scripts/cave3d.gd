extends RefCounted
## Skalne nawisy widoku 3D (przegląd budynków 2026-11-19): płyta litej skały wisząca nad ścieżką w lesie (1.1 „jaskinia pod skalnym
## sufitem”) w 3D była blokiem gruntu lasu w powietrzu, z lasem za i pod nim. Wychodnia skalna z wydrążeniem: kafle płyty w materiale
## skały (`Shell3D.rock_rects`), za płaszczyzną gry strop jaskini w głąb, tylna ściana, boki i zbocza wychodni schodzące do gruntu po obu
## końcach płyty. Czysta oprawa: bez kolizji, wpływu na wzrok wrogów, hałas i Uwagę; mapa ASCII, ścieżka i nawigacja bez zmian.
## Wszystko ze skały z modeli: zbocza z ościeżami wylotu to układy `Crag3D` z „crag” wpisu (do 1.7.944 siatki liczone tu w kodzie — płaskie
## fasetki wyglądały jak składany papier), wnętrze, dno i wnęka `b` w płycie to moduły z tuneli (`caveskin3d.gd`), krawędzie płyty to pasy
## `rockring3d.gd`. Tutaj zostaje wierzch płyty za ścieżką, spód pod dnem i skała za odłupanymi końcami płyty (`_fill`). Dev `--norockskin` stawia
## zamiast modułów z tuneli płaskie płachty (`_rect`) i płaską wargę pod stropem.
## Wpis w danych mapy (`CAVES`, czyta `level.gd`): {"c0", "c1" (kolumny płyty, włącznie), "r0", "r1" (wiersze płyty, włącznie), "floor" (wiersz
## gruntu pod jaskinią — jego wierzch to dno), "crag" ([lewy, prawy] układ zbocza z `tools/rockskin/crag_layout.py`, zrobiony na wymiary tego wpisu),
## "d" (m: głębokość jaskini za ścianą tła; brak = DEPTH), "slope" (m: szerokość zbocza; brak = SLOPE)}.

const Level3D := preload("res://scripts/level3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Caveskin3D := preload("res://scripts/caveskin3d.gd")
const Crag3D := preload("res://scripts/crag3d.gd")
const T := Level3D.T

const DEPTH := 6.5                         ## m: tylna ściana jaskini tyle za tyłem bryły gry (z = −DEPTH_BACK − DEPTH)
const BACK_T := 2.5                        ## m: grubość skały za tylną ścianą (wierzch i zbocza sięgają tak głęboko)
const SLOPE := 14.0                        ## m: zbocze wychodni od końca płyty do gruntu, na tyle samo szerokie są układy „crag” (płyta 17 m nad gruntem: przy 7 m stało jak mur)
const STEP := 0.5                          ## m: gęstość siatki powierzchni
const AMP := 0.6                           ## m: drobna nierówność skały (wzdłuż normalnej)
const AMP_BIG := 1.4                       ## m: duże garby i wnęki tylnej ściany i stropu
const EDGE := 1.2                          ## m: przy krawędzi ściany nierówność gaśnie do zera — sąsiednie ściany stykają się bez szczelin
const SINK := 0.4                          ## m: dół ścian pod wierzchem gruntu (dno lasu bywa nierówne)
const OCC_DEEP := 0.4                      ## zasłonięcie nieba przy tylnej ścianie (alfa koloru → AO shadera skały): wnętrze było jasne jak zbocze
const OCC_CEIL := 0.65                     ## dodatkowo pod samym stropem (płyta zasłania niebo z góry)
const OCC_SIDE := 0.7                      ## dodatkowo przy bokach — ościeże wylotu czyta się jako głębia, nie jako krawędź płaskiej ściany
const SIDE_W := 5.0                        ## m: szerokość przyciemnienia przy bokach
const ALB_DEEP := 0.8                      ## albedo przy tylnej ścianie (wilgoć, sadza) — reszta różnicy z AO
const JAMB := 2.4                          ## m: najdalej tyle ościeże wylotu (układy „crag”) wchodzi w otwór; płaska warga pod stropem (`_lip`) wisi najwyżej na 0,6 tego
const JAMB_D := 1.6                        ## m: grubość płaskiej wargi w głąb za czołem
const FLOOR_UP := 0.25                     ## m: dno jaskini nad wierzchem gruntu (las ciągnął się do środka i wyglądał jak prześwit przez skałę; niżej grunt przebijał plamami)
const SKIN_FLOOR := Vector3(1.4, 0.2, 1.8)   ## m: dno pod skałą z modeli sięga tyle pod ściany, leży tyle niżej i zaczyna się tyle za wylotem
const FILL_W := 0.95                       ## m: szerokość skały za odłupanym końcem płyty (`_fill`)

static var _noise: FastNoiseLite
static var _noise_big: FastNoiseLite
static var _noise_col: FastNoiseLite
static var _mat: Material
static var _occ: Dictionary = {}           ## granice wnętrza budowanej jaskini (`_bounds`), puste dla powierzchni pod niebem — zasłonięcie w `_tri`
static var _cache_key := ""                ## ostatnia budowa (wpisy CAVES, wnęki i skała z modeli): restart misji bierze siatki stąd zamiast liczyć je od nowa (~0,3 s na 1.1)
static var _cache: Array = []             ## [nazwa węzła, ArrayMesh] ostatniej budowy
static var _cache_crag: Array = []        ## [układ `Crag3D`, kotwica] zboczy ostatniej budowy
static var _cache_skin: Array[Array] = []  ## pasy wnętrza każdej jaskini (`Caveskin3D.plan`), puste bez skały z modeli
static var _cache_n := 0                   ## liczba jaskiń ostatniej budowy
static var _task := -1                     ## zadanie WorkerThreadPool liczące siatki w tle (`start`), −1: żadne nie trwa

## Prostokąty kafli płyt [c0, r0, c1, r1] do materiału skały (`Shell3D.rock_rects`).
static func rock_rects(caves: Array) -> Array:
	var out: Array = []
	for e: Dictionary in caves:
		out.append([int(e["c0"]), int(e["r0"]), int(e["c1"]), int(e["r1"])])
	return out

## Obrys wychodni w rzucie x–z do `Shell3D.niche_holes` ([x0, x1, z bliżej, z dalej]): las tła nie stawia tam drzew (pnie w skale).
static func forest_holes(caves: Array) -> Array:
	var out: Array = []
	for e: Dictionary in caves:
		var b := _bounds(e)
		out.append([b["x0"] - b["w"] - 2.0, b["x1"] + b["w"] + 2.0, -Level3D.DEPTH_BACK + 0.5, b["zb"] - 1.0])
	return out

static func _bounds(e: Dictionary) -> Dictionary:
	var zd := -Level3D.DEPTH_BACK - float(e.get("d", DEPTH))
	return {"x0": float(e["c0"]) * T, "x1": float(int(e["c1"]) + 1) * T, "yt": -float(e["r0"]) * T, "yb": -float(int(e["r1"]) + 1) * T,
		"yg": -float(e["floor"]) * T, "zf": -Level3D.DEPTH_BACK, "zd": zd, "zb": zd - BACK_T, "w": float(e.get("slope", SLOPE))}

## Siatki jaskiń liczone w tle (1.1: ok. 0,3 s map rzeźby wnętrza), podczas gdy dalsze kroki wczytywania idą w głównym wątku (`view3d.gd`
## `_build_steps`); `build` z tymi samymi `caves` czeka na zadanie i wstawia węzły z pamięci siatek. Do końca zadania stan statyczny skryptu
## należy do niego: wolno wołać `rock_rects` i `forest_holes`, a `build` najpierw czeka (`finish`).
static func start(caves: Array, rows: Array = []) -> void:
	if caves.is_empty() or _task >= 0 or _key(caves, rows) == _cache_key:
		return
	_init_res()                                            # szum i materiał w głównym wątku (materiał skały jest wspólny z kaflami)
	_task = WorkerThreadPool.add_task(_compute.bind(caves.duplicate(true), Caveskin3D.on(), Caveskin3D.niches(rows, caves)), false, "Cave3D")

## Czeka na zadanie z `start` (przed `build` i przy wyjściu z widoku 3D).
static func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

## Bryły jaskiń w warstwie świata (z cieniem): węzeł „Cave%d” (wierzch, spód pod dnem, a bez skały z modeli całe wnętrze), zbocza „Crag_*”
## (`Crag3D`) i wnętrze ze skały z modeli: „Cave%dWall…”, „Roof…”, „Floor…”, „Rubble…” i „Niche…” (`Caveskin3D`). Siatki z pamięci ostatniej
## budowy albo z zadania w tle (`start`), jeśli te same `caves`; inaczej liczone od razu. `rows` — mapa (wnęki `b` w płycie). Zwraca liczbę
## zbudowanych jaskiń.
static func build(parent: Node3D, caves: Array, rows: Array = []) -> int:
	if caves.is_empty():
		return 0
	finish()
	_init_res()
	if _key(caves, rows) != _cache_key:
		_compute(caves, Caveskin3D.on(), Caveskin3D.niches(rows, caves))
	for it: Array in _cache:
		_node(parent, it[0], it[1])
	for it: Array in _cache_crag:
		Crag3D.build(parent, it[0], it[1])
	for i in _cache_skin.size():
		Caveskin3D.build(parent, _cache_skin[i], "Cave%d" % i)
	return _cache_n

static func _key(caves: Array, rows: Array = []) -> String:
	return var_to_str([caves, Caveskin3D.on(), Caveskin3D.niches(rows, caves)])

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
		_mat = RockMat3D.rock_material()                    # ten sam co płyta i wnęka: dwie skale tekstury, odcień z koloru wierzchołków

## Siatki wszystkich jaskiń do pamięci (`_cache`: nazwa węzła, ArrayMesh) bez węzłów — w głównym wątku z `build` albo w tle z `start`.
## `skin` — wnętrze ze skały z modeli (`Caveskin3D`): bez płacht stropu, tylnej ściany, boków i wargi; `holes` — wnęki `b` w płytach.
static func _compute(caves: Array, skin: bool, holes: Array[Rect2i]) -> void:
	var key := var_to_str([caves, skin, holes])
	_cache_key = ""
	_cache = []
	_cache_crag = []
	_cache_skin = []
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
		var mesh := ArrayMesh.new()
		# wnętrze: strop (spód płyty w głąb), tylna ściana, boki, dno — zasłonięte od nieba tym mocniej, im głębiej
		_occ = b
		var zs := zf - Caveskin3D.MOUTH                        # płaskie boki za przednimi blokami ościeży
		var yf := float(b["yg"]) + FLOOR_UP
		var mine := holes.filter(func(h: Rect2i) -> bool:
				return h.position.x >= int(e["c0"]) and h.end.x <= int(e["c1"]) + 1 and h.position.y >= int(e["r0"]) and h.end.y <= int(e["r1"]) + 1)
		if skin:
			_cache_skin.append(Caveskin3D.plan(b, mine, _occlusion, yf))
			var zu := zf - SKIN_FLOOR.z                          # dno pod skałą z modeli: niżej, dopiero za jej przednim brzegiem, sięga pod ściany
			_rect(mesh, Vector3(x0 - SKIN_FLOOR.x, yf - SKIN_FLOOR.y, zu), Vector3(x1 - x0 + 2.0 * SKIN_FLOOR.x, 0.0, 0.0), Vector3(0.0, 0.0, zd - SKIN_FLOOR.x - zu), Vector3.UP, 0.0)
			mesh.surface_set_name(mesh.get_surface_count() - 1, "floor")
		else:
			_rect(mesh, Vector3(x0, yb, zf), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, 0.0, zd - zf), Vector3.DOWN, 1.0)
			_rect(mesh, Vector3(x0, yg, zd), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, yb - yg, 0.0), Vector3.BACK, 1.0)
			_rect(mesh, Vector3(x0, yg, zs), Vector3(0.0, 0.0, zd - zs), Vector3(0.0, yb - yg, 0.0), Vector3.RIGHT, 0.6)
			_rect(mesh, Vector3(x1, yg, zs), Vector3(0.0, 0.0, zd - zs), Vector3(0.0, yb - yg, 0.0), Vector3.LEFT, 0.6)
			_rect(mesh, Vector3(x0, yf, zf), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, 0.0, zd - zf), Vector3.UP, 0.12)
			mesh.surface_set_name(mesh.get_surface_count() - 1, "floor")
		_occ = {}
		if skin:
			_fill(mesh, e, mine)
		else:
			var lip_t := []                                    # warga pod stropem, nieregularna (ze skałą z modeli: spód płyty z `Rockring3D`)
			var nx := maxi(2, int(ceil((x1 - x0) / STEP)))
			for i in nx + 1:
				var x := x0 + (x1 - x0) * float(i) / nx
				lip_t.append([Vector2(x, yb), Vector2(x, yb - _jag(Vector2(x, yb)))])
			_lip(mesh, lip_t, zf - 0.01)                       # przed tło gry nie wolno
		# zewnątrz: wierzch wychodni za ścieżką; zbocza za końcami płyty z modeli
		_rect(mesh, Vector3(x0, yt, zf), Vector3(x1 - x0, 0.0, 0.0), Vector3(0.0, 0.0, zb - zf), Vector3.UP, 0.5)
		_cache.append(["Cave%d" % n, mesh])
		var crag: Array = e.get("crag", [])
		for s in crag.size():
			_cache_crag.append([crag[s], Vector3(x0 if s == 0 else x1, float(b["yg"]), 0.0)])
		n += 1
	_cache_key = key
	_cache_n = n

## Skała za odłupanymi końcami płyty `e` i nad jej wnękami (`Rockring3D` cofa kafel do 0,82 m): bez niej przez wyłomy widać było las za
## wychodnią. Tylko za kaflami litymi — wnęki (`holes`) mają swoją ścianę.
static func _fill(mesh: ArrayMesh, e: Dictionary, holes: Array[Rect2i]) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c0 := int(e["c0"])
	var c1 := int(e["c1"])
	for c in range(c0, c1 + 1):
		for r in range(int(e["r0"]), int(e["r1"]) + 1):
			var over_hole := holes.any(func(h: Rect2i) -> bool: return h.has_point(Vector2i(c, r + 1)))
			if holes.any(func(h: Rect2i) -> bool: return h.has_point(Vector2i(c, r))) or not (over_hole or c == c0 or c == c1):
				continue
			var w := T if over_hole else FILL_W
			var p := Vector3(float(c) * T if c < c1 else float(c + 1) * T - w, -float(r + 1) * T, -Level3D.DEPTH_BACK - 0.01)
			var u := Vector3(w, 0.0, 0.0)
			var v := Vector3(0.0, T - (0.02 if r == int(e["r0"]) else 0.0), 0.0)
			_tri(st, p, p + u, p + u + v, Vector3.BACK)
			_tri(st, p, p + u + v, p + v, Vector3.BACK)
	_commit(st, mesh)
	mesh.surface_set_name(mesh.get_surface_count() - 1, "fill")

static func _node(parent: Node3D, nm: String, mesh: ArrayMesh) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)

## Wysięg płaskiej wargi pod stropem w punkcie krawędzi `q`.
static func _jag(q: Vector2) -> float:
	var n := 0.5 + 0.5 * _noise_big.get_noise_2d(q.x * 2.3, q.y * 2.3) + 0.25 * _noise.get_noise_2d(q.x * 1.7, q.y * 1.7)
	return 0.6 * JAMB * clampf(n, 0.1, 1.0)

## Płaska warga: pary [krawędź otworu, wierzchołek wysięgu] w płaszczyźnie z = `z`; czoło (do kamery) i grzbiet w głąb na JAMB_D,
## zwrócony w otwór (od krawędzi skały ku wierzchołkowi wysięgu).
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
