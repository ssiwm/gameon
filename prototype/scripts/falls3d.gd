extends RefCounted
## Ślady zawału z danych mapy (`FALLS` w `scripts/maps/<id>.gd`), widoczne dopiero w wersji świata „po zawale” (`View3D._build_steps`):
## - „walls”: obryw pod ścianą, którą zawał zamknął wyrobisko — `[układ, kolumna lica, wiersz podłogi]`, wyrobisko po lewej. Bryły `cr_fall5_*`
##   (galeria 1.1, 5 kafli) i `cr_fall3_*` (dno szybu 1.2, 3 kafle) to układy `Fall` z `tools/rockskin/crag_layout.py`, z tych samych skanów
##   co ściany; drewno obudowy dokłada kod;
## - „drops”: gruz, który spadł przez zasypany otwór w stropie — osypisko za torem i odłamki na pomostach pod nim;
## - „scar”: zasypany wylot na powierzchni — `[kolumna od, do, wiersz gruntu]`: skopana ziemia zamiast trawy, za pasem gry wał z odłamów,
##   kłody ze stopni rampy i stemple.
## Do 1.7.963 po zawale zostawały gołe ściany, a nad zasypaną rampą rosła zwykła trawa.
## Tylko widok: kolizja, sonda stóp i nawigacja idą z siatki mapy. W pasie chodu ziemia leży najwyżej `LANE_H` nad gruntem, a przed nim niżej
## niż runo (`FRONT_RISE`), więc nic nie zasłania postaci.

const Level3D := preload("res://scripts/level3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Front3D := preload("res://scripts/front3d.gd")
const Crag3D := preload("res://scripts/crag3d.gd")
const Heap3D := preload("res://scripts/heap3d.gd")
const LogStep3D := preload("res://scripts/logstep3d.gd")
const T := Level3D.T

const LANE := 0.45                         ## m: w tym pasie z chodzą postacie
const SINK := 0.14                         ## m: obryw stoi tyle w ścianie — rogi odłamów nie dochodzą do postaci stojącej przy niej
const LANE_H := 0.045                      ## m: najwyższa ziemia w pasie chodu
const FRONT_RISE := Vector2(0.20, 0.10)    ## m, m/m: wysokość brył ziemi przed pasem gry (przy przekroju i na każdy metr ku kamerze)
const SCAR_Z := Vector2(-5.8, 6.4)         ## m: siatka ziemi od lasu do przodu płyty podłoża; brzeg wyznacza szum, nie koniec siatki
const SCAR_PAD := 0.9                      ## m: siatka wychodzi tyle poza kolumny wylotu
const GRID := 0.15                         ## m: oczko siatki ziemi
const CHUNK := 2                           ## kolumn na kawałek ziemi przed przekrojem (gaśnie razem z płytą podłoża, `Front3D._apply_ground_vis`)
const HIDE := -0.05                        ## m: oczka niżej pod gruntem nie trafiają do siatki

## Drewno obudowy w obrywie: [wymiary (m), środek w układzie bryły, obrót (rad), ułamane oba końce].
const WOOD := {
	"fall5": [
		[Vector3(2.30, 0.16, 0.30), Vector3(-1.55, 1.72, -1.02), Vector3(0.16, 0.24, 0.80), false],      # stropnica wbita w osypisko
		[Vector3(0.19, 2.70, 0.19), Vector3(-0.62, 1.26, 0.78), Vector3(-0.08, 0.10, -0.42), true],      # złamany stempel oparty o odłamy
		[Vector3(0.18, 1.70, 0.18), Vector3(-2.45, 0.62, -1.30), Vector3(0.55, 0.2, 0.95), true],
		[Vector3(1.45, 0.036, 0.18), Vector3(-0.75, 3.35, -0.95), Vector3(0.45, -0.25, 1.05), true],     # deski opinki
		[Vector3(1.25, 0.036, 0.17), Vector3(-2.05, 1.32, -0.86), Vector3(0.60, 0.35, 0.62), true],
		[Vector3(1.10, 0.036, 0.16), Vector3(-2.15, 0.07, 0.72), Vector3(0.04, -0.55, 0.05), true],
		[Vector3(1.00, 0.036, 0.16), Vector3(-3.45, 0.10, -0.95), Vector3(0.10, -0.45, 0.06), true],
	],
	"fall3": [
		[Vector3(0.16, 1.80, 0.16), Vector3(-0.50, 0.84, 0.76), Vector3(-0.08, 0.12, -0.40), true],
		[Vector3(1.60, 0.14, 0.24), Vector3(-1.30, 1.10, -0.98), Vector3(0.16, 0.24, 0.72), false],
		[Vector3(1.15, 0.036, 0.17), Vector3(-1.75, 0.80, -0.84), Vector3(0.55, 0.35, 0.60), true],
		[Vector3(1.00, 0.036, 0.16), Vector3(-2.05, 0.07, 0.70), Vector3(0.04, -0.50, 0.05), true],
	],
	"drops": [
		[Vector3(1.50, 0.036, 0.18), Vector3(-0.95, 0.62, -0.98), Vector3(0.50, 0.30, 0.55), true],
		[Vector3(1.15, 0.036, 0.16), Vector3(1.25, 0.40, -0.92), Vector3(0.35, -0.35, -0.42), true],
	],
	"scar": [                              # stemple i stropnice zasypanej rampy, od lewego brzegu wylotu
		[Vector3(0.20, 2.40, 0.20), Vector3(3.55, 0.62, -1.72), Vector3(-0.22, 0.3, -0.24), true],
		[Vector3(2.40, 0.17, 0.30), Vector3(6.05, 0.62, -1.20), Vector3(0.30, 0.34, 0.36), false],
		[Vector3(0.19, 2.00, 0.19), Vector3(11.05, 0.42, -1.85), Vector3(-0.35, 0.0, 0.52), true],
		[Vector3(1.50, 0.036, 0.18), Vector3(4.90, 0.30, -0.98), Vector3(0.50, 0.42, -0.16), true],
		[Vector3(1.30, 0.036, 0.17), Vector3(10.05, 0.30, -0.95), Vector3(0.48, -0.35, 0.20), true],
	],
}
## Kłody ze stopni rampy w wale: [przód kłody od lewego brzegu wylotu (m; wysokość nad skopaną ziemią), obrót (rad)]. Kłoda ma ok. 3,5 m i biegnie
## w głąb; ujemna wysokość — koniec zagrzebany.
const LOGS := [
	[Vector3(1.75, 0.04, -1.05), Vector3(0.10, -1.16, 0.0)], [Vector3(7.95, 0.10, -0.95), Vector3(0.12, 0.98, 2.0)],
	[Vector3(9.30, -0.42, -1.20), Vector3(0.46, -0.75, 1.0)], [Vector3(12.55, 0.02, -0.98), Vector3(0.05, 1.22, 0.4)],
]
## Osypiska wału z modelu `heapdug`: [środek od lewego brzegu wylotu (m), zagłębienie (m), z (m), obrót (rad), skala, odbicie].
const BERM := [[2.3, -0.24, -0.30, 0.10, 0.96, false], [6.6, -0.16, -0.24, -0.12, 1.12, true], [10.7, -0.28, -0.32, 0.14, 1.0, false]]
const TOP_TONE := Vector3(0.80, 0.71, 0.60)  ## odłamy na powierzchni w ziemi: ciemniejsze i cieplejsze niż czysta skała w sztolni

static var _wood := {}                     ## układ → Mesh drewna
static var _top_mats := {}                 ## moduł `Crag3D` → materiał na powierzchnię (moknie na deszczu)
static var _macro: FastNoiseLite           ## duże formy ziemi
static var _lumps: FastNoiseLite           ## bryły i grudy
static var _x0 := 0.0                      ## m: brzegi wylotu ostatniego `start` (0 i 0: mapa bez niego)
static var _x1 := 0.0

static func on() -> bool:
	return not "--nofalls" in OS.get_cmdline_user_args()      # dev: porównanie A/B

## Układy `Crag3D`, które mapa z danymi `defs` trzyma w pamięci (`Crag3D.trim`); mapa bez skopanej ziemi zwalnia też jej materiały z teksturami.
static func sets(defs: Dictionary) -> Array:
	var out: Array = []
	if not defs.has("scar"):
		_top_mats.clear()
	if not on():
		return out
	for w: Array in defs.get("walls", []):
		out.append(String(w[0]))
	if defs.has("drops") or defs.has("scar"):
		out.append_array(["heapdug", "stones"])
	return out

# ---------------------------------------------------------------- pod ziemią

## Węzeł `Falls` pod `root` (wersja „po zawale”): obrywy i gruz pod zasypanym otworem. `wood` — materiał drewna obudowy.
static func build(root: Node3D, defs: Dictionary, wood: Material) -> void:
	if defs.is_empty() or not on():
		return
	var top := Node3D.new()
	top.name = "Falls"
	root.add_child(top)
	for w: Array in defs.get("walls", []):
		var key := String(w[0]) + "_a0"
		if Crag3D.keys(String(w[0])).is_empty():
			continue
		var at := Vector3(float(int(w[1])) * T + SINK, -float(int(w[2])) * T, 0.0)
		_rock(top, "Fall_" + String(w[0]), Crag3D.mesh_of(key), Crag3D._material(key), Transform3D(Basis.IDENTITY, at))
		_timber(top, String(w[0]), at, wood)
	for d: Dictionary in defs.get("drops", []):
		_drop(top, d, wood)

static func _rock(parent: Node3D, nm: String, mesh: Mesh, mat: Material, xf: Transform3D) -> void:
	if mesh == null:
		return
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = mesh
	mi.material_override = mat
	mi.lod_bias = Crag3D.LOD
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED      # tył brył jest otwarty (`Crag3D.build`)
	mi.transform = xf
	parent.add_child(mi)

static func _timber(parent: Node3D, set_name: String, at: Vector3, mat: Material) -> void:
	if not _wood.has(set_name):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var k := 0
		for w: Array in WOOD[set_name]:
			k += 1
			st.append_from(Timber3D.timber_broken(w[0], 53 * k + set_name.hash() % 97, w[3]), 0, Transform3D(Basis.from_euler(w[2]), w[1]))
		_wood[set_name] = st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "Wood_" + set_name
	mi.mesh = _wood[set_name]
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)

## Gruz pod zasypanym otworem w stropie: osypisko `heapdug` na podłodze („col”, „row”) za torem i odłamki na pomostach („decks”: [kolumna od, do, wiersz]).
static func _drop(parent: Node3D, d: Dictionary, wood: Material) -> void:
	var at := Vector3(float(d["col"]) * T, -float(int(d["row"])) * T, 0.0)
	if not Crag3D.keys("heapdug").is_empty():
		_rock(parent, "Drop", Heap3D.mesh("heapdug"), Heap3D.material("heapdug"), Transform3D(Basis.IDENTITY, at))
		_timber(parent, "drops", at, wood)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xD20 + int(d["row"])
	var spots: Array = []                                  # [położenie, rozmiar (m)]
	for i in 26:                                           # wokół osypiska, przed torem i za nim
		var s := 0.07 * pow(5.0, pow(rng.randf(), 1.7))
		spots.append([at + Vector3(rng.randf_range(-3.6, 3.6), s * 0.18, rng.randf_range(-2.0, -LANE - 0.5 * s)), s])
	for k: Array in d.get("decks", []):
		for i in 7:
			var s := rng.randf_range(0.06, 0.17)
			var z := (LANE + 0.5 * s) * (1.0 if rng.randf() < 0.35 else -1.0)
			spots.append([Vector3(rng.randf_range(float(int(k[0])) + 0.1, float(int(k[1])) + 0.9) * T, -float(int(k[2])) * T + s * 0.25, z), s])
	_stones(parent, "DropStones", spots, rng, false)

## Luźne odłamki (`Heap3D.stones`) po jednym `MultiMesh` na kształt, najwyżej `most` kształtów (tyle wywołań rysowania); `outside` — na powierzchni
## (moknie na deszczu). Zwraca węzły.
static func _stones(parent: Node3D, prefix: String, spots: Array, rng: RandomNumberGenerator, outside: bool, most := 6) -> Array:
	var out: Array = []
	var kinds := Heap3D.stones().slice(0, most)
	if kinds.is_empty():
		return out
	var per := {}
	for e: Array in spots:
		var k := rng.randi() % kinds.size()
		var ab := (kinds[k] as Mesh).get_aabb()
		var s := float(e[1]) / maxf(ab.size[ab.size.max_axis_index()], 0.01)
		var b := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)) * Basis.from_scale(Vector3(s, s, s))
		if not per.has(k):
			per[k] = []
		(per[k] as Array).append(Transform3D(b, (e[0] as Vector3) - b * ab.get_center()))
	for k: int in per:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[k]
		Forest3D.fill_multimesh(mm, per[k])
		var mi := MultiMeshInstance3D.new()
		mi.name = "%s_%d" % [prefix, k]
		mi.multimesh = mm
		if outside:
			mi.material_override = surface_material("stones")
		parent.add_child(mi)
		out.append(mi)
	return out

# ---------------------------------------------------------------- powierzchnia

## Materiał modułu spod ziemi na powierzchnię: te same tekstury w tonie ziemi (`TOP_TONE`), a na deszczu moknie jak reszta skał lasu.
static func surface_material(set_name: String) -> Material:
	if not _top_mats.has(set_name):
		var m := Heap3D.material(set_name).duplicate() as ShaderMaterial
		m.set_shader_parameter("wet_k", 1.0)
		m.set_shader_parameter("tone", (m.get_shader_parameter("tone") as Vector3) * TOP_TONE)
		_top_mats[set_name] = m
	return _top_mats[set_name]

## Przed łatką okna zawału (`View3D._with_patch`, tryb 2): brzegi wylotu, w których runo ustępuje skopanej ziemi (`Level3D.bare`).
static func start(defs: Dictionary) -> void:
	_x0 = 0.0
	_x1 = 0.0
	Level3D.bare = Callable()
	if not defs.has("scar") or not on():
		return
	var s: Array = defs["scar"]
	_x0 = float(int(s[0])) * T
	_x1 = float(int(s[1]) + 1) * T
	if _macro == null:
		_macro = FastNoiseLite.new()
		_macro.seed = 1987
		_macro.frequency = 0.23
		_macro.fractal_octaves = 2
		_lumps = FastNoiseLite.new()
		_lumps.seed = 41
		_lumps.frequency = 0.85
		_lumps.fractal_octaves = 4
	Level3D.bare = Callable(load("res://scripts/falls3d.gd"), "is_bare")

static func finish() -> void:
	Level3D.bare = Callable()

## Czy w (x, z) leży skopana ziemia: bez trawy, paproci i rekwizytów podłoża.
static func is_bare(x: float, z: float) -> bool:
	return x > _x0 - SCAR_PAD and x < _x1 + SCAR_PAD and soil(x, z) > 0.0

## Wysokość skopanej ziemi nad gruntem (m); ujemna — ziemia chowa się pod gruntem, więc jej brzeg rysuje szum, a nie prosta krawędź siatki.
static func soil(x: float, z: float) -> float:
	var e := smoothstep(-0.3, 1.3, minf(x - _x0, _x1 - x) + 1.1 * _macro.get_noise_2d(x * 2.0, z * 2.0))
	var zb := smoothstep(-5.4, -4.0, z + 1.2 * _macro.get_noise_2d(x * 1.6, 70.0))
	var zf := 1.0 - smoothstep(3.3, 5.4, z + 2.6 * _macro.get_noise_2d(x * 1.4, 310.0))
	var k := e * zb * zf
	var lump := absf(_lumps.get_noise_2d(x, z))
	var back := smoothstep(LANE + 0.05, 1.7, -z)
	var front := smoothstep(LANE + 0.1, 1.7, z)
	var h := 0.022 + 0.05 * lump * (1.0 - back) * (1.0 - front)
	h = minf(h, LANE_H)
	h += back * clampf(0.34 + 0.95 * _macro.get_noise_2d(x * 1.5, 130.0 + 0.5 * z), 0.06, 0.62) * (0.85 + 0.6 * lump) * (1.0 - 0.45 * smoothstep(2.6, 4.8, -z))
	h += front * minf(0.03 + 0.55 * lump + 0.16 * _macro.get_noise_2d(x * 2.2, z * 2.2), FRONT_RISE.x + FRONT_RISE.y * maxf(z - Level3D.DEPTH_FRONT, 0.0))
	return h * k - (1.0 - k) * 0.30

## Skopana ziemia i to, co z niej wystaje, pod `parent` (węzeł `CollapseAfter`), po podłożu pierwszego planu z tych samych wierszy. Części przed
## przekrojem to węzły `FrontGround_scar*`: gasną z podłożem, gdy kamera schodzi pod ziemię.
static func build_scar(parent: Node3D, defs: Dictionary, rows: Array, wood: Material) -> void:
	if _x1 <= _x0:
		return
	var top := parent.get_node_or_null("Falls") as Node3D
	if top == null:
		return
	var y0 := -float(int((defs["scar"] as Array)[2])) * T
	_soil(parent, top, y0, rows)
	var o := Vector3(_x0, y0, 0.0)
	if not Crag3D.keys("heapdug").is_empty():
		for i in BERM.size():
			var b: Array = BERM[i]
			var s := float(b[4])
			var bs := Basis(Vector3.UP, float(b[3])) * Basis.from_scale(Vector3(-s if b[5] else s, s, s))
			_rock(top, "Berm_%d" % i, Heap3D.mesh("heapdug"), surface_material("heapdug"), Transform3D(bs, o + Vector3(float(b[0]), float(b[1]), float(b[2]))))
	_timber(top, "scar", o, wood)
	_logs(top, o)
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5CA2
	var spots: Array = []
	for i in 64:                                           # na wale, coraz drobniejsze ku pasowi gry
		var s := 0.12 * pow(7.0, pow(rng.randf(), 2.0))
		var p := Vector2(rng.randf_range(_x0 + 0.4, _x1 - 0.4), rng.randf_range(-4.6, -LANE - 0.12 - 0.5 * s))
		if soil(p.x, p.y) > 0.02:
			spots.append([Vector3(p.x, y0 + soil(p.x, p.y) + 0.12 * s, p.y), s])
	for i in 26:                                           # żwir w pasie chodu
		var s := rng.randf_range(0.03, 0.07)
		var p := Vector2(rng.randf_range(_x0 + 0.6, _x1 - 0.6), rng.randf_range(-LANE, 1.0))
		spots.append([Vector3(p.x, y0 + maxf(soil(p.x, p.y), 0.0), p.y), s])
	_stones(top, "ScarStones", spots, rng, true)
	var mid := (_x0 + _x1) * 0.5
	for half in 2:                                         # przed przekrojem: dwie połowy, każda gaśnie ze swoimi kolumnami
		var a := _x0 if half == 0 else mid
		var b := mid if half == 0 else _x1
		spots = []
		for i in 24:
			var s := 0.08 * pow(4.5, pow(rng.randf(), 1.8))
			var p := Vector2(rng.randf_range(a + 0.3, b - 0.3), rng.randf_range(Level3D.DEPTH_FRONT + 0.2, 5.2))
			var g := Front3D.ground_y(p.x, p.y)
			if g > -INF and soil(p.x, p.y) > 0.0:
				spots.append([Vector3(p.x, g + soil(p.x, p.y) + 0.1 * s, p.y), minf(s, FRONT_RISE.x + FRONT_RISE.y * p.y)])
		for n: Node3D in _stones(parent, "FrontGround_scarstones%d" % half, spots, rng, true, 4):
			Front3D.add_ground(n, Vector2i(floori(a / T), ceili(b / T) - 1))

## Siatka ziemi: tył i pas gry jednym węzłem pod `top`, przód w kawałkach po CHUNK kolumn pod `parent`.
static func _soil(parent: Node3D, top: Node3D, y0: float, rows: Array) -> void:
	var ft := Forest3D.forest_terrain(rows)
	var xa := _x0 - SCAR_PAD
	var nx := ceili((_x1 + SCAR_PAD - xa) / GRID) + 1
	# rząd siatki dokładnie na przekroju bryły: tam kończy się część tylna, a zaczyna przednia
	var nb := ceili((Level3D.DEPTH_FRONT - SCAR_Z.x) / GRID)
	var dz := (Level3D.DEPTH_FRONT - SCAR_Z.x) / float(nb)
	var nz := nb + ceili((SCAR_Z.y - Level3D.DEPTH_FRONT) / dz) + 1
	var hs := PackedFloat32Array()                         # nad gruntem
	var ys := PackedFloat32Array()
	hs.resize(nx * nz)
	ys.resize(nx * nz)
	for j in nz:
		var z := SCAR_Z.x + dz * float(j)
		for i in nx:
			var x := xa + GRID * float(i)
			var h := soil(x, z)
			var g := y0
			if z < -Level3D.DEPTH_BACK:
				g = lerpf(y0, Forest3D.forest_ground_y(ft, x, -z, false), smoothstep(Level3D.DEPTH_BACK, Level3D.DEPTH_BACK + 0.5, -z))
			elif j > nb:
				g = Front3D.ground_y(x, z)
				if g == -INF or g < y0 - 0.5:              # poza płytą podłoża i nad dołkiem: bez ziemi
					g = y0
					h = -1.0
			hs[j * nx + i] = h
			ys[j * nx + i] = g + h
	var mat := RockMat3D.dry_ground_material()
	var back := _patch(hs, ys, xa, dz, nx, 0, nx - 1, 0, nb)
	if back != null:
		var mi := MeshInstance3D.new()
		mi.name = "Scar"
		mi.mesh = back
		mi.material_override = mat
		mi.layers = 1 | Level3D.LAYER_FOREST
		top.add_child(mi)
	var step := roundi(float(CHUNK) * T / GRID)
	var i0 := 0
	while i0 < nx - 1:
		var i1 := mini(i0 + step, nx - 1)
		var m := _patch(hs, ys, xa, dz, nx, i0, i1, nb, nz - 1)
		if m != null:
			var c0 := floori((xa + GRID * float(i0)) / T)
			var mi := MeshInstance3D.new()
			mi.name = "FrontGround_scar_%d" % c0
			mi.mesh = m
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mi)
			Front3D.add_ground(mi, Vector2i(c0, floori((xa + GRID * float(i1)) / T)))
		i0 = i1

## Oczka siatki [i0, i1] × [j0, j1]; normalne z całej siatki, więc styki kawałków nie mają szwu. null — nic nie wystaje nad grunt.
static func _patch(hs: PackedFloat32Array, ys: PackedFloat32Array, xa: float, dz: float, nx: int, i0: int, i1: int, j0: int, j1: int) -> ArrayMesh:
	@warning_ignore("integer_division")
	var nz := hs.size() / nx
	var w := i1 - i0 + 1
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var il := maxi(i - 1, 0)
			var ir := mini(i + 1, nx - 1)
			var jl := maxi(j - 1, 0)
			var jr := mini(j + 1, nz - 1)
			var dx := (ys[j * nx + ir] - ys[j * nx + il]) / (GRID * float(ir - il))
			var dd := (ys[jr * nx + i] - ys[jl * nx + i]) / (dz * float(jr - jl))
			vs.append(Vector3(xa + GRID * float(i), ys[j * nx + i], SCAR_Z.x + dz * float(j)))
			ns.append(Vector3(-dx, 1.0, -dd).normalized())
	var idx := PackedInt32Array()
	for j in range(j0, j1):
		for i in range(i0, i1):
			if maxf(maxf(hs[j * nx + i], hs[j * nx + i + 1]), maxf(hs[(j + 1) * nx + i], hs[(j + 1) * nx + i + 1])) < HIDE:
				continue
			var a := (j - j0) * w + i - i0                 # a, b: dalszy rząd; c, d: bliższy (zgodnie z ruchem wskazówek zegara z góry)
			idx.append_array(PackedInt32Array([a, a + 1, a + w, a + 1, a + w + 1, a + w]))
	if idx.is_empty():
		return null
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

static func _logs(parent: Node3D, o: Vector3) -> void:
	LogStep3D._ensure_logs()
	for i in LOGS.size():
		var mi := MeshInstance3D.new()
		mi.name = "ScarLog_%d" % i
		mi.mesh = LogStep3D._logs[(i * 3 + 1) % LogStep3D._logs.size()][0]
		mi.set_surface_override_material(0, LogStep3D.material("bark"))
		mi.set_surface_override_material(1, LogStep3D.material("cut"))
		var p: Vector3 = LOGS[i][0]
		mi.transform = Transform3D(Basis.from_euler(LOGS[i][1]), o + p + Vector3(0.0, soil(o.x + p.x, p.z), 0.0))
		parent.add_child(mi)
