extends RefCounted
## Ziemne stopnie z licem z kłód: 1.1 (rampa kopalni i dwa wały) i 1.2 (wał przy wejściu); wyjątek R0 w `GDD.md` §23.3, punkt 7. Do 1.7.936
## stopień był gołą skrzynką kafla. Teraz lico to sześć poziomych kłód przy trzech palikach, kafel stopnia stoi CUT za licem, a kafel pod nim
## dostaje pełną skrzynkę (`Level3D.skin_boxes`): zasłonięty z czterech stron miał sam przód, więc latarka świeciła szczeliną w pustkę i rysowała
## jasną kreskę (próba z raportu materiałów). Bieg bez pagórka za bryłą (rampa kopalni) przykrywa za pasem gry skarpa z ziemi.
##
## Tylko widok: kolizja, sonda stóp i nawigacja czytają mapę 2D. Wierzch kłód nie wychodzi ponad linię kafla. Budowa z `rows` danej wersji mapy,
## więc po zawale 1.1 rampy nie ma (zasypuje ją zawał), a wały zostają. Siatki biegów są w pamięci statycznej: wersje przed zawałem i po nim
## dzielą siatki wałów.

const Level3D := preload("res://scripts/level3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Step3D := preload("res://scripts/step3d.gd")

const T := Level3D.T
const LOGS := 6                            ## kłód na lico stopnia
const R := T / (2.0 * LOGS)                ## m: promień kłody — sześć kłód zajmuje wysokość kafla
const AXIS := 0.125                        ## m: oś kłody od lica w głąb stopnia (przy 0,185 m z próby pierwsze 7 cm stopnia wisiało nad kłodą)
const CUT := 0.14                          ## m: o tyle kafel stopnia stoi za licem — za osią kłód, więc między nimi a ziemią nie ma szpary
const Z_BACK := -2.42                      ## m: tylny koniec kłód, za tyłem kafla (−2,4): w ścianie tła, pod skarpą albo pod pagórkiem wałów,
                                           ## który zaczyna się w −2,4 — przy −2,36 za kłodami zostawała szpara do kafla pod stopniem
const FRONT := Vector2(0.004, 0.022)       ## m: przód kłody tyle przed przekrojem bryły (`Level3D.DEPTH_FRONT`): krążek cięcia widać w całości
const STAKES := [0.86, -0.75, -1.95]       ## z palików: poza pasem chodu (|z| < LANE)
const LANE := 0.45
const STAKE_R := 0.038                     ## m: promień palika
const STAKE_OUT := 0.03                    ## m: oś palika przed licem
const VARIANTS := 8
const SEG := 16                            ## ścianek kłody na obwodzie
const RINGS := 18                          ## pierścieni kłody na długości
const SLOPE_Z := Vector2(-2.38, -0.63)     ## m: skarpa od ściany tła do pasa gry
const SLOPE_W := Vector2(-0.72, -1.35)     ## m: od pierwszej z skarpa wyrasta z wierzchu stopni, od drugiej leży na linii ich krawędzi
const SLOPE_LEAD := 2.4                    ## m: przed najniższym stopniem skarpa zaczyna się tyle wcześniej, na gruncie
const SLOPE_TAIL := 0.6                    ## m: za najwyższym tyle schodzi pod wierzch
const GRID := 0.07                         ## m: oczko siatki skarpy
const SLOPE_NOISE := 0.12                  ## m: garby skarpy
const SINK := 0.05                         ## m: przy pasie gry skarpa leży tyle pod wierzchem stopni

static var flights_now: Array = []         ## biegi ostatniego `prepare`: [[{c, r, s}, …] od najniższego stopnia]
static var _logs: Array = []               ## warianty kłód: [Mesh (kora, przekrój), największy promień]
static var _cache := {}                    ## podpis biegu → Mesh kłód i palików
static var _slopes := {}                   ## podpis biegu → dane skarpy (`_slope_of`) albo {}
static var _slope_meshes := {}             ## podpis biegu → Mesh skarpy
static var _mats := {}

static func on() -> bool:
	return not "--nologsteps" in OS.get_cmdline_user_args()

static func _lit(rows: Array, c: int, r: int) -> bool:
	return Level3D.is_solid_ch(Level3D._ch(rows, c, r))

## Stopnie: [{c, r, s}] — kafel gruntu (c, r) z wolnym miejscem nad sobą i litym pod sobą, otwarty z boku `s` (−1 lewy, 1 prawy), a pod tym bokiem
## lity grunt (stopień niżej albo ziemia), z drugiego boku lity. Pomija skałę jaskiń i budynki (po `Shell3D.set_shells`). 1.1: 21, 1.2: 4.
static func steps(rows: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cols: int = (rows[0] as String).length() if not rows.is_empty() else 0
	for r in range(1, rows.size() - 1):
		for c in range(1, cols - 1):
			if Level3D._ch(rows, c, r) != "#" or _lit(rows, c, r - 1) or not _lit(rows, c, r + 1):
				continue
			if Shell3D.in_rock_rect(c, r) or Shell3D.bld_cells.has(Vector2i(c, r)):
				continue
			for s: int in [-1, 1]:
				if not _lit(rows, c + s, r) and Level3D._ch(rows, c + s, r + 1) == "#" and _lit(rows, c - s, r):
					out.append({"c": c, "r": r, "s": s})
	return out

## Biegi: stopnie jednej strony co dwie kolumny i jeden wiersz, każdy od najniższego. 1.1: 11, 5 i 5 stopni; 1.2: dwa po 2.
static func flights(rows: Array) -> Array:
	var all := steps(rows)
	var at := {}
	for st: Dictionary in all:
		at[Vector3i(st["c"], st["r"], st["s"])] = st
	var out: Array = []
	for st: Dictionary in all:
		var s := int(st["s"])
		if at.has(Vector3i(int(st["c"]) + 2 * s, int(st["r"]) + 1, s)):
			continue                                              # niżej jest jeszcze stopień: bieg zaczyna się tam
		var run: Array = [st]
		var k := Vector3i(int(st["c"]) - 2 * s, int(st["r"]) - 1, s)
		while at.has(k):
			run.append(at[k])
			k = Vector3i(k.x - 2 * s, k.y - 1, s)
		out.append(run)
	return out

## Lico stopnia (x, m) i jego wierzch (y, m).
static func face(st: Dictionary) -> float:
	return float(int(st["c"])) * T if int(st["s"]) < 0 else float(int(st["c"]) + 1) * T

static func top_of(st: Dictionary) -> float:
	return -float(int(st["r"])) * T

static func _sig(run: Array) -> String:
	return "%d,%d,%d,%d" % [int(run[0]["c"]), int(run[0]["r"]), int(run[0]["s"]), run.size()]

## Skarpa tylko na biegu bez pagórka za bryłą (`Forest3D.hills`; na wałach pagórek już jest skarpą) i z co najmniej dwoma stopniami.
static func sloped(run: Array) -> bool:
	if run.size() < 2:
		return false
	for st: Dictionary in run:
		for hl: Dictionary in Forest3D.hills:
			if int(st["c"]) >= int(hl["c0"]) - 1 and int(st["c"]) <= int(hl["c1"]) + 1:
				return false
	return true

## Kafle stopni bez pasa CUT przy licu, a kafel pod każdym stopniem w pełnej skrzynce → `boxes` (`Level3D.set_skin`). Przed `build_level`.
## Ustawia też `Level3D.ground_lift` dla runa (`lift`). Pagórki (`Forest3D.set_hills`) liczy z tych samych wierszy.
static func prepare(rows: Array, boxes: Dictionary) -> void:
	flights_now = []
	Level3D.ground_lift = Callable()
	if not on() or rows.is_empty():
		return
	Forest3D.set_hills(rows)
	flights_now = flights(rows)
	var full: Array[Rect2] = [Rect2(0.0, 0.0, T, T)]
	for run: Array in flights_now:
		for st: Dictionary in run:
			var at := Vector2i(st["c"], st["r"])
			var keep := Rect2(CUT, 0.0, T - CUT, T) if int(st["s"]) < 0 else Rect2(0.0, 0.0, T - CUT, T)
			var cut: Array[Rect2] = []
			for q: Rect2 in boxes.get(at, full):
				var p := q.intersection(keep)
				if p.has_area():
					cut.append(p)
			boxes[at] = cut
			var under := Vector2i(st["c"], int(st["r"]) + 1)
			if not boxes.has(under):
				boxes[under] = full.duplicate()
	if not flights_now.is_empty():
		Level3D.ground_lift = Callable(load("res://scripts/logstep3d.gd"), "lift")

## Okno łatki zawału (`Forest3D.patch_window`, kolumna → pierwszy wiersz) poszerzone o kafle stopni, które są tylko w jednej wersji (1.1: górny
## stopień rampy (254, 23) zależy od kafla (253, 23), który zasypuje zawał). Runo przy stopniu zależy od `lift` wersji, więc takie kafle
## muszą mieć runo w każdej wersji osobno, nie we wspólnej części.
static func widen(cols: Dictionary, before: Array, after: Array) -> void:
	if not on():
		return
	var seen := {}
	for rows: Array in [before, after]:
		for st: Dictionary in steps(rows):
			var k := Vector3i(int(st["c"]), int(st["r"]), int(st["s"]))
			seen[k] = int(seen.get(k, 0)) + 1
	for k: Vector3i in seen:
		if int(seen[k]) == 1 and (not cols.has(k.x) or int(cols[k.x]) > k.y):
			cols[k.x] = k.y

## Runo (`Forest3D.build_undergrowth`, `build_front_edge`): o ile podnieść kępę w (x, y, z) nad wierzch kafla (skarpa), a −1 — pominąć: nad kłodami
## i do `margin` od lica w głąb stopnia kafel jest cofnięty. `y` — wierzch kafla kępy: inne piętro mapy w tych samych kolumnach zostaje bez zmian.
static func lift(x: float, y: float, z: float, margin := 0.0) -> float:
	for run: Array in flights_now:
		for st: Dictionary in run:
			if absf(y - top_of(st)) > 0.3:
				continue
			var d := (x - face(st)) * -float(int(st["s"]))           # m od lica w głąb stopnia
			if d > -0.02 and d < maxf(CUT + 0.05, margin):
				return -1.0
	for run: Array in flights_now:
		var sl := _slope_of(run)
		if sl.is_empty():
			continue
		var u := -float(int(run[0]["s"])) * x
		if u <= float(sl["ua"]) or u >= float(sl["ub"]):
			continue
		var tr := _tread(sl, u)
		if absf(y - tr) < 0.1:                                       # tylko na wierzchu pod skarpą: piętro nad rampą (1.1, wiersz 23) zostaje
			return maxf(0.0, _h(sl, u, z, tr) - tr)
	return 0.0

# ---------------------------------------------------------------- budowa

## Węzeł `LogSteps` pod `root`: na bieg jedna siatka kłód z palikami i, bez pagórka, skarpa (po `prepare` z tymi samymi wierszami).
static func build(root: Node3D, _rows: Array) -> void:
	if flights_now.is_empty():
		return
	var top := Node3D.new()
	top.name = "LogSteps"
	root.add_child(top)
	for i in flights_now.size():
		var run: Array = flights_now[i]
		var key := _sig(run)
		if not _cache.has(key):
			_cache[key] = _flight_mesh(run)
		var mi := MeshInstance3D.new()
		mi.name = "Logs_%d" % i
		mi.mesh = _cache[key]
		top.add_child(mi)
		var sl := _slope_of(run)
		if sl.is_empty():
			continue
		if not _slope_meshes.has(key):
			_slope_meshes[key] = _slope_mesh(sl)
		var sm := MeshInstance3D.new()
		sm.name = "Slope_%d" % i
		sm.mesh = _slope_meshes[key]
		sm.material_override = RockMat3D.dry_ground_material()
		top.add_child(sm)

## Materiały: kora wzdłuż kłody, przekrój piłą (słoje, `Step3D` "log_cut"), palik (kora w rzucie świata). Kopie z mokrym przebiegiem
## (`Level3D.wet_pass`): wały 1.1 i 1.2 leżą pod niebem, a materiały pomostów `Step3D` są wspólne, więc ich nie zmieniamy.
static func material(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m := Step3D._mat("log_cut" if key == "cut" else ("bark_uv" if key == "bark" else "bark")).duplicate() as Material
	if not "--nowet" in OS.get_cmdline_user_args():            # jak `Level3D.make_pbr`: dev --nowet bez mokrego przebiegu
		m.next_pass = Level3D.wet_pass()
	_mats[key] = m
	return m

## Przekształcenia kłód stopnia `st`: [[wariant, Transform3D]] od górnej. Górna nie wychodzi ponad wierzch stopnia przy żadnym obrocie.
static func log_xforms(st: Dictionary, rng: RandomNumberGenerator) -> Array:
	_ensure_logs()
	var out: Array = []
	var f := face(st)
	var s := float(int(st["s"]))
	var top := top_of(st)
	for k in LOGS:
		var v := rng.randi() % VARIANTS
		var y := top - R - 2.0 * R * float(k)
		if k == 0:
			y = minf(y, top - float(_logs[v][1]) - 0.003)
		var b := Basis(Vector3.BACK, rng.randf() * TAU)
		var o := Vector3(f - s * (AXIS + rng.randf_range(-0.01, 0.01)), y, Level3D.DEPTH_FRONT + rng.randf_range(FRONT.x, FRONT.y))
		out.append([v, Transform3D(b, o)])
	return out

## Paliki stopnia `st`: [[podstawa, wierzch, promień]] — od 0,25 m pod niższym wierzchem do 5–9 cm pod wierzchem stopnia, tuż przed licem.
static func stakes_of(st: Dictionary, rng: RandomNumberGenerator) -> Array:
	var out: Array = []
	var x := face(st) + float(int(st["s"])) * STAKE_OUT
	var y0 := top_of(st) - T - 0.25
	var y1 := top_of(st) - rng.randf_range(0.05, 0.09)
	for z: float in STAKES:
		var zz := z + rng.randf_range(-0.06, 0.06)
		var tip := Vector3(x + rng.randf_range(-0.03, 0.03), y1, zz + rng.randf_range(-0.03, 0.03))
		out.append([Vector3(x, y0, zz), tip, STAKE_R * rng.randf_range(0.85, 1.15)])
	return out

## Walec palika od `a` do `b` o promieniu `r` z denkiem u góry, ścianki przodem na zewnątrz.
static func _pole(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var ax := (b - a).normalized()
	var u := ax.cross(Vector3.BACK).normalized()
	var v := ax.cross(u)
	var n := 10
	var tri := func(p: Array, nn: Array, out: Vector3) -> void:
		var order := [0, 1, 2] if (p[1] - p[0]).cross(p[2] - p[0]).dot(out) < 0.0 else [0, 2, 1]
		for k: int in order:
			st.set_normal(nn[k])
			st.add_vertex(p[k])
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		var mid := (d0 + d1).normalized()
		tri.call([a + d0 * r, b + d0 * r * 0.9, b + d1 * r * 0.9], [d0, d0, d1], mid)
		tri.call([a + d0 * r, b + d1 * r * 0.9, a + d1 * r], [d0, d1, d1], mid)
		tri.call([b, b + d0 * r * 0.9, b + d1 * r * 0.9], [ax, ax, ax], ax)

static func _flight_mesh(run: Array) -> ArrayMesh:
	_ensure_logs()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(_sig(run))
	var sts := {}
	for k: String in ["bark", "cut", "stake"]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[k] = st
	for st: Dictionary in run:
		for e: Array in log_xforms(st, rng):
			var lm: Mesh = _logs[int(e[0])][0]
			(sts["bark"] as SurfaceTool).append_from(lm, 0, e[1])
			(sts["cut"] as SurfaceTool).append_from(lm, 1, e[1])
		for p: Array in stakes_of(st, rng):
			_pole(sts["stake"], p[0], p[1], p[2])
	var mesh := ArrayMesh.new()
	for k: String in ["bark", "cut", "stake"]:
		(sts[k] as SurfaceTool).commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, material(k))
	return mesh

## Warianty kłody: walec o promieniu R z szumem (±10% i ±5%) i lekkim wygięciem osi, kora po UV wzdłuż (1 obieg na obwód, 1/0,9 m na długość),
## przekrój piłą z przodu (z = 0) i z tyłu, oba z tego samego brzegu co kora. Kłoda leży wzdłuż z od −długości do 0.
static func _ensure_logs() -> void:
	if not _logs.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x10C5
	var dl := Level3D.DEPTH_FRONT + FRONT.y - Z_BACK
	for v in VARIANTS:
		var nz := FastNoiseLite.new()
		nz.seed = rng.randi()
		nz.frequency = 1.4
		nz.fractal_octaves = 3
		var ring := func(i: int, j: int) -> Vector3:
			var a := TAU * float(i % SEG) / float(SEG)
			var z := -dl + dl * float(j) / float(RINGS)
			var rr := R * (1.0 + 0.10 * nz.get_noise_3d(cos(a) * 1.5, sin(a) * 1.5, z * 1.6) + 0.05 * nz.get_noise_3d(cos(a) * 7.0, sin(a) * 7.0, z * 3.0))
			return Vector3(cos(a) * rr + 0.012 * nz.get_noise_2d(z * 0.7, 4.0), sin(a) * rr + 0.012 * nz.get_noise_2d(z * 0.7, 40.0), z)
		var bark := SurfaceTool.new()
		bark.begin(Mesh.PRIMITIVE_TRIANGLES)
		var per := 1.0 / 0.9
		var rmax := 0.0
		for j in RINGS + 1:
			for i in SEG + 1:
				var p: Vector3 = ring.call(i, j)
				rmax = maxf(rmax, Vector2(p.x, p.y).length())
				bark.set_uv(Vector2(float(i) / float(SEG), float(j) / float(RINGS) * dl * per))
				bark.add_vertex(p)
		for j in RINGS:
			for i in SEG:
				var a := j * (SEG + 1) + i
				var b := a + SEG + 1
				for q: int in [a, b + 1, a + 1, a, b, b + 1]:       # zgodnie z ruchem wskazówek zegara z zewnątrz (przód w Godocie)
					bark.add_index(q)
		bark.generate_normals()
		bark.generate_tangents()
		var mesh := bark.commit()
		var cut := SurfaceTool.new()
		cut.begin(Mesh.PRIMITIVE_TRIANGLES)
		for j: int in [RINGS, 0]:                                   # przód, potem tył
			var n := Vector3.BACK if j == RINGS else Vector3.FORWARD
			var c := Vector3(0.0, 0.0, -dl + dl * float(j) / float(RINGS))
			for i in SEG:
				var p0: Vector3 = ring.call(i, j)
				var p1: Vector3 = ring.call(i + 1, j)
				var pts := [c, p0, p1]
				var uvs := [Vector2(0.5, 0.5), Vector2(0.5, 0.5) + Vector2(p0.x, p0.y) / R * 0.45, Vector2(0.5, 0.5) + Vector2(p1.x, p1.y) / R * 0.45]
				var order := [0, 2, 1] if (p0 - c).cross(p1 - c).dot(n) > 0.0 else [0, 1, 2]
				for k: int in order:
					cut.set_normal(n)
					cut.set_uv(uvs[k])
					cut.add_vertex(pts[k])
		cut.commit(mesh)
		_logs.append([mesh, rmax])

# ---------------------------------------------------------------- skarpa

## Dane skarpy biegu (w układzie u = −s·x, rosnącym w górę biegu): lica `u`, wierzchy `t`, grunt `g`, początek `ua`, koniec `ub`, szum `nz`.
static func _slope_of(run: Array) -> Dictionary:
	var key := _sig(run)
	if _slopes.has(key):
		return _slopes[key]
	var out := {}
	if sloped(run):
		var s := float(int(run[0]["s"]))
		var u := PackedFloat32Array()
		var t := PackedFloat32Array()
		for st: Dictionary in run:
			u.append(-s * face(st))
			t.append(top_of(st))
		var nz := FastNoiseLite.new()
		nz.seed = hash(key) & 0xFFFF
		nz.frequency = 0.7
		nz.fractal_octaves = 5
		out = {"s": s, "u": u, "t": t, "g": t[0] - T, "ua": u[0] - SLOPE_LEAD, "ub": u[u.size() - 1] + CUT + SLOPE_TAIL, "nz": nz}
	_slopes[key] = out
	return out

## Wierzch bryły pod skarpą w u: skok na tylnej krawędzi pasa CUT każdego stopnia.
static func _tread(sl: Dictionary, u: float) -> float:
	var uf: PackedFloat32Array = sl["u"]
	var t: PackedFloat32Array = sl["t"]
	var h: float = sl["g"]
	for k in uf.size():
		if u >= uf[k] + CUT:
			h = t[k]
	return h

## Linia krawędzi stopni: od gruntu w `ua` przez wierzch każdego lica, za ostatnim płasko.
static func _line(sl: Dictionary, u: float) -> float:
	var uf: PackedFloat32Array = sl["u"]
	var t: PackedFloat32Array = sl["t"]
	var px: float = sl["ua"]
	var py: float = sl["g"]
	for k in uf.size():
		if u <= uf[k]:
			return lerpf(py, t[k], (u - px) / (uf[k] - px))
		px = uf[k]
		py = t[k]
	return py

## Wysokość skarpy w (u, z) nad wierzchem `tread`: przy pasie gry SINK pod nim, z tyłu linia krawędzi z garbami. Ciągła w tyle (w = 1).
static func _h(sl: Dictionary, u: float, z: float, tread: float) -> float:
	var ua: float = sl["ua"]
	var ub: float = sl["ub"]
	var e := smoothstep(ua, ua + 0.8, u) * (1.0 - smoothstep(ub - SLOPE_TAIL, ub, u))
	var w := smoothstep(SLOPE_W.x, SLOPE_W.y, z) * e
	var n := (sl["nz"] as FastNoiseLite).get_noise_2d(u, z)
	return tread + w * (_line(sl, u) - tread + SLOPE_NOISE * n) - SINK * (1.0 - w)

## Siatka skarpy: na odcinek o jednym wierzchu bryły siatka wysokości (normalne z różnic sąsiadów w tej siatce), między odcinkami pionowa
## ścianka na skoku wierzchu (za licem, 2 mm przed bokiem cofniętego kafla); odcinki kończą się i zaczynają na ściance, bez szpary.
## Przody ścianek zgodnie z ruchem wskazówek zegara (Godot).
static func _slope_mesh(sl: Dictionary) -> ArrayMesh:
	var s: float = sl["s"]
	var uf: PackedFloat32Array = sl["u"]
	var t: PackedFloat32Array = sl["t"]
	var cuts: Array[float] = [float(sl["ua"])]
	for k in uf.size():
		cuts.append(uf[k] + CUT)
	cuts.append(float(sl["ub"]))
	var nzr := ceili((SLOPE_Z.y - SLOPE_Z.x) / GRID)
	var dz := (SLOPE_Z.y - SLOPE_Z.x) / float(nzr)
	var zs := PackedFloat32Array()
	for b in nzr + 1:
		zs.append(SLOPE_Z.x + dz * float(b))
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var idx := PackedInt32Array()
	var w := nzr + 1
	for k in range(1, cuts.size() - 1):                           # skok wierzchu 2 mm przed bokiem cofniętego kafla: tam ścianka i styk odcinków
		cuts[k] -= 0.002
	for j in cuts.size() - 1:
		var tr: float = sl["g"] if j == 0 else t[j - 1]
		var u0 := cuts[j]
		var u1 := cuts[j + 1]
		var nu := maxi(1, ceili((u1 - u0) / GRID))
		var du := (u1 - u0) / float(nu)
		var hs := PackedFloat32Array()
		hs.resize((nu + 1) * w)
		for a in nu + 1:
			for b in w:
				hs[a * w + b] = _h(sl, u0 + du * float(a), zs[b], tr)
		var base := vs.size()
		for a in nu + 1:
			var a0 := maxi(a - 1, 0)
			var a1 := mini(a + 1, nu)
			for b in w:
				var b0 := maxi(b - 1, 0)
				var b1 := mini(b + 1, nzr)
				var dhu := (hs[a1 * w + b] - hs[a0 * w + b]) / (du * float(a1 - a0))
				var dhz := (hs[a * w + b1] - hs[a * w + b0]) / (dz * float(b1 - b0))
				vs.append(Vector3(-s * (u0 + du * float(a)), hs[a * w + b], zs[b]))
				ns.append(Vector3(s * dhu, 1.0, -dhz).normalized())
		var cw := Vector3(-s * du, 0.0, 0.0).cross(Vector3(-s * du, 0.0, dz)).y < 0.0   # (00, 10, 11) przodem do góry
		for a in nu:
			for b in nzr:
				var i00 := base + a * w + b
				var i10 := i00 + w
				if cw:
					idx.append_array(PackedInt32Array([i00, i10, i10 + 1, i00, i10 + 1, i00 + 1]))
				else:
					idx.append_array(PackedInt32Array([i00, i10 + 1, i10, i00, i00 + 1, i10 + 1]))
		if j + 1 < cuts.size() - 1:                                 # pionowa ścianka na skoku wierzchu: dół = koniec tego odcinka, góra = początek następnego
			var un := u1
			var tr2: float = t[j]
			var side := Vector3(s, 0.0, 0.0)
			var wb := vs.size()
			for b in w:
				vs.append(Vector3(-s * un, _h(sl, un, zs[b], tr), zs[b]))
				vs.append(Vector3(-s * un, _h(sl, un, zs[b], tr2), zs[b]))
				ns.append(side)
				ns.append(side)
			var fr := Vector3(0.0, 1.0, 0.0).cross(Vector3(0.0, 1.0, dz)).dot(side) < 0.0  # (dół z, góra z, góra z + dz) przodem do niższego stopnia
			for b in nzr:
				var lo := wb + 2 * b
				if fr:
					idx.append_array(PackedInt32Array([lo, lo + 1, lo + 3, lo, lo + 3, lo + 2]))
				else:
					idx.append_array(PackedInt32Array([lo, lo + 3, lo + 1, lo, lo + 2, lo + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
