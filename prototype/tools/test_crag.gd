extends SceneTree
## Test skały na powierzchni z modeli (`scripts/crag3d.gd`, `tools/rockskin/crag_layout.py`):
## (1) komplet plików: każdy moduł ma siatkę z poziomami uproszczenia i trzy tekstury skompresowane do VRAM, a żaden trójkąt nie jest
##     rozciągnięty na teksturze;
## (2) ostaniec i przyczółki 1.1 pasują do mapy: w pasie gry (|z| < STRIP) stoją tylko półki, wierzch na całej długości pokładu leży na jego
##     wysokości, a krawędź półki nie jest dalej od kamery niż punkt chwytu dłoni;
## (3) styki modułów: wierzchołek brzegu jednego modułu ma odpowiednik w drugim, więc między nimi nie ma szpar;
## (4) sosna i pręt z liną patrolu na szczycie mają pod sobą skałę;
## (5) zbocza wychodni stoją w całości za tyłem bryły gry i sięgają od gruntu do wierzchu płyty nawisu;
## (6) zawał w sztolni (`heap3d.gd`): zator zamyka przejście od podłogi po strop, a pas, którym chodzą postacie, jest poza kaflem przegrody
##     (i wszędzie po odkopaniu) wolny od skał i drewna; ułamana belka mieści się w podanych wymiarach, a luźne odłamki to osobne,
##     zamknięte bryły wokół swojego środka;
## (7) ślady zawału z danych mapy (`falls3d.gd`, `FALLS` w 1.1 i 1.2): obryw stoi przy ścianie, którą zawał zamyka, na podłodze i po strop, nie
##     zasłania wnęki obok; w wyrobisku i nad zasypanym wylotem pas chodu jest wolny; skopana ziemia leży w nim najwyżej `LANE_H` nad gruntem,
##     przed nim nisko, a na brzegach siatki chowa się pod grunt.
## godot --headless --path prototype -s tools/test_crag.gd      → ma wypisać PASS
const Level3D := preload("res://scripts/level3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Step3D := preload("res://scripts/step3d.gd")
const Crag3D := preload("res://scripts/crag3d.gd")
const Heap3D := preload("res://scripts/heap3d.gd")
const Falls3D := preload("res://scripts/falls3d.gd")
const Char3D := preload("res://scripts/char3d.gd")
const T := Level3D.T
const RockskinTest := preload("res://tools/test_rockskin.gd")
const SETS := {"tor66": 6, "tor97": 1, "cavel": 4, "caver": 4, "heap": 1, "heapdug": 1, "fall5": 1, "fall3": 1}      ## układ → liczba modułów
const TRIS := {"tor66": 70000, "tor97": 17000, "cavel": 70000, "caver": 70000, "heap": 25000, "heapdug": 9500, "fall5": 25000, "fall3": 16000}      ## układ → najwięcej trójkątów pełnej siatki
const HEAP_LOW := 0.16                     ## m: najwyższy kamień albo deska w pasie chodu obok zawału (postać przechodzi po nich)
const FALL_OUT := 0.36                     ## m: tyle odłamy obrywu mogą wejść w pas chodu od ściany (pół szerokości postaci zostaje)
const NICHE_HIGH := 1.5                    ## m: najwyższy rumosz przy krawędzi wejścia do wnęki obok obrywu (wejście ma 3,9 m)
const SEAM_LONE := 0.08                    ## część wierzchołków szwu bez pary (dziś do 5%: osobne okruchy przy szwie)
const PX_PER_M := 315.0                    ## px/m: trzykrotność gęstości tekstur modułów, tyle samo przepuszcza `rock_bake.py`
const PX_PER_M_NEAR := 450.0               ## px/m: to samo dla zawałów, które mają 150 px/m zamiast 105 (stoją tuż przy postaci)
var _frames := 0
var _fail := 0

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("FAIL  " + msg)
		_fail += 1

## Trójkąty układu w świecie: [a, b, c, …].
func _faces(set_name: String, at: Vector3, mirror: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var xf := Transform3D(Basis.from_scale(Vector3(-1.0 if mirror else 1.0, 1.0, 1.0)), at)
	for k: String in Crag3D.keys(set_name):
		for v in Crag3D.mesh_of(k).get_faces():
			out.append(xf * v)
	return out

## Najwyższy punkt skały nad (x, z) nie wyżej niż `top` (−INF: nic).
func _height(faces: PackedVector3Array, x: float, z: float, top := INF) -> float:
	var best := -INF
	for i in range(0, faces.size(), 3):
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		if maxf(a.x, maxf(b.x, c.x)) < x or minf(a.x, minf(b.x, c.x)) > x or maxf(a.z, maxf(b.z, c.z)) < z or minf(a.z, minf(b.z, c.z)) > z:
			continue
		var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(x, 1e3, z), Vector3(x, -1e3, z), a, b, c)
		if hit != null and (hit as Vector3).y <= top:
			best = maxf(best, (hit as Vector3).y)
	return best

## Trójkąty, którym na teksturze przypada wielokrotnie więcej miejsca, niż wynika z ich wielkości: takie drobiny z rogami w różnych wyspach
## zamalowują przy wypieku sąsiednie powierzchnie jednym kolorem.
func _smeared(mesh: Mesh, key: String) -> int:
	var arr := mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var size := (load(Crag3D.DIR + "cr_%s_albedo.jpg" % key) as Texture2D).get_size()
	var lim := PX_PER_M_NEAR if key.begins_with("heap") or key.begins_with("fall") else PX_PER_M
	var n := 0
	for i in range(0, idx.size(), 3):
		for k in 3:
			var a := idx[i + k]
			var b := idx[i + (k + 1) % 3]
			if ((uv[a] - uv[b]) * size).length() > lim * pos[a].distance_to(pos[b]) + 4.0:
				n += 1
				break
	return n

func _files() -> void:
	for set_name: String in SETS:
		var keys := Crag3D.keys(set_name)
		_check(keys.size() == int(SETS[set_name]), "%s: modułów %d zamiast %d" % [set_name, keys.size(), SETS[set_name]])
		var ends := {}                                         # wierzchołek na brzegu modułu → ile modułów go ma
		var rims: Array[PackedVector3Array] = []
		var tris := 0
		for k: String in keys:
			var mesh := Crag3D.mesh_of(k)
			_check(mesh != null and mesh.get_surface_count() == 1, "%s: siatka ma mieć jedną powierzchnię" % k)
			if mesh == null:
				continue
			_check(ImporterMesh.from_mesh(mesh).get_surface_lod_count(0) >= 2, "%s: brak poziomów uproszczenia" % k)
			var loss := RockskinTest.lod_loss(mesh, Crag3D.LOD)
			_check(loss == "", "%s: %s" % [k, loss])
			tris += mesh.get_faces().size() / 3
			var uv := Rect2(0.0, 0.0, 1.0, 1.0)                      # import kompresuje UV zakresem siatki: jeden zły wierzchołek rozmazuje całą teksturę
			_check(Array(mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]).all(func(t: Vector2) -> bool: return uv.grow(0.001).has_point(t)), "%s: UV poza teksturą" % k)
			_check(_smeared(mesh, k) == 0, "%s: %d trójkątów rozciągniętych na teksturze" % [k, _smeared(mesh, k)])
			for s: String in ["albedo.jpg", "osn.png", "orm.jpg"]:
				var tex := load(Crag3D.DIR + "cr_%s_%s" % [k, s]) as Texture2D
				_check(tex != null and tex.get_image().is_compressed() and tex.get_image().has_mipmaps(), "%s: tekstura %s bez kompresji VRAM albo mipmap" % [k, s])
				_check(tex != null and tex.get_width() % 4 == 0 and tex.get_height() % 4 == 0, "%s: bok tekstury %s nie dzieli się przez 4" % [k, s])
			rims.append(_rim(mesh))
		for rim in rims:                                        # (3)
			for v in rim:
				var q := Vector3i((v * 500.0).round())
				ends[q] = int(ends.get(q, 0)) + 1
		var boxes: Array[AABB] = []
		for k: String in keys:
			boxes.append(Crag3D.mesh_of(k).get_aabb())
		var lone := 0
		var near := 0
		for i in rims.size():
			for v in rims[i]:
				for j in boxes.size():
					if j != i and boxes[j].grow(-0.15).has_point(v):          # brzeg głęboko w sąsiedzie to szew, nie krawędź bryły
						near += 1
						if int(ends[Vector3i((v * 500.0).round())]) < 2:
							lone += 1
						break
		_check(tris <= int(TRIS[set_name]), "%s: trójkątów %d ponad budżet %d" % [set_name, tris, TRIS[set_name]])
		_check(rims.size() < 2 or near > 100, "%s: nie ma szwów między modułami (%d wierzchołków)" % [set_name, near])
		_check(float(lone) <= SEAM_LONE * float(near), "%s: %d z %d wierzchołków szwu bez pary w sąsiednim module" % [set_name, lone, near])

## Siatki i tekstury układów spoza mapy wychodzą z pamięci, te z mapy zostają (restart misji bierze je od razu).
func _memory() -> void:
	var root3d := Node3D.new()
	for s: String in SETS:
		Crag3D.build(root3d, s, Vector3.ZERO)
	Heap3D.warm()
	Crag3D.trim([{"model": "tor66"}], [], Heap3D.SETS)
	for cache: Dictionary in [Crag3D._meshes, Crag3D._mats]:
		_check(cache.size() == int(SETS["tor66"]) + 2 and cache.has("heap_a0") and cache.has("heapdug_a0"), "pamięć modułów na mapie z zawałem: %s" % [cache.keys()])
	Crag3D.build(root3d, "cavel", Vector3.ZERO)
	root3d.free()
	Crag3D.trim([{"model": "tor66"}, {"kind": "bank"}], [{"crag": ["cavel"]}])
	for cache: Dictionary in [Crag3D._meshes, Crag3D._mats]:
		_check(cache.size() == int(SETS["tor66"]) + int(SETS["cavel"]) and cache.has("tor66_a0") and cache.has("cavel_a0"), "pamięć modułów po zmianie mapy: %s" % [cache.keys()])
	Crag3D.trim([], [])
	_check(Crag3D._meshes.is_empty() and Crag3D._mats.is_empty(), "mapa bez skały na powierzchni zostawia moduły w pamięci")

## Wierzchołki krawędzi, które należą do jednego trójkąta (po położeniu, bo szwy UV rozdzielają wierzchołki).
func _rim(mesh: Mesh) -> PackedVector3Array:
	var f := mesh.get_faces()
	var cnt := {}
	for i in range(0, f.size(), 3):
		for e in 3:
			var a := Vector3i((f[i + e] * 500.0).round())
			var b := Vector3i((f[i + (e + 1) % 3] * 500.0).round())
			if a == b:
				continue
			var key := [a, b] if a < b else [b, a]
			cnt[key] = [int((cnt.get(key, [0]) as Array)[0]) + 1, f[i + e], f[i + (e + 1) % 3]]
	var out := PackedVector3Array()
	for k in cnt:
		if int(cnt[k][0]) == 1:
			out.append(cnt[k][1])
			out.append(cnt[k][2])
	return out

func _tors() -> void:
	var consts := (load("res://scripts/maps/z1_m1.gd") as GDScript).get_script_constant_map()
	var rows: Array = consts["MAP"]
	var seen := 0
	for e: Dictionary in consts["STEPS"]:
		if String(e["kind"]) != "tor":
			continue
		seen += 1
		var name := String(e.get("model", ""))
		var mirror := bool(e.get("mirror", false))
		var ds := Step3D.decks_of(rows, e)
		ds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["top"]) < float(b["top"]))
		var lo: Dictionary = ds[0]
		var hi: Dictionary = ds[-1]
		var ground := Step3D.floor_y(rows, int(lo["c0"]), int(lo["r"]), false)
		var at := Vector3(float(lo["x1"]) if mirror else float(lo["x0"]), ground, 0.0)
		var faces := _faces(name, at, mirror)
		_check(not faces.is_empty(), "%s: brak skały" % name)
		var out := 0
		var worst := Vector3.ZERO
		for v in faces:                                          # (2) w pasie gry tylko półki
			if v.z <= -Step3D.STRIP + 0.05:
				continue
			var ok := false
			for d in ds:
				ok = ok or (v.x > float(d["x0"]) - 0.35 and v.x < float(d["x1"]) + 0.35 and v.y < float(d["top"]) + Step3D.TOP_TOL
					and v.y > float(d["top"]) - Step3D.TOR_LEDGE.y - 0.06 and v.z < Step3D.TOR_LEDGE.x + 0.08)
			if not ok:
				out += 1
				worst = v
		_check(out == 0, "%s: %d wierzchołków w pasie gry poza półkami, np. x %.2f, y %.2f, z %.2f" % [name, out, worst.x - at.x, worst.y - ground, worst.z])
		for d in ds:
			var top: float = d["top"]
			var low := 0.0
			var short := INF
			var x := float(d["x0"]) + 0.12
			while x < float(d["x1"]) - 0.05:
				for z: float in [-0.3, 0.0, 0.3]:
					low = maxf(low, top - _height(faces, x, z, top + 0.1))
				var edge := -INF
				for zi in range(12):
					var ze := 0.86 - 0.02 * float(zi)
					if maxf(_height(faces, x, ze, top + 0.1), _height(faces, x + 0.06, ze, top + 0.1)) > top - 0.12:   # szczelina między płytami to nie brak krawędzi
						edge = ze
						break
				short = minf(short, edge)
				x += 0.35
			_check(low < 0.09, "%s: wierzch półki %.2f m leży %.0f cm pod pokładem" % [name, top - ground, low * 100.0])
			_check(short >= Char3D.MANTLE_EDGE_Z - 0.03, "%s: krawędź półki %.2f m w z = %.2f, a chwyt w %.2f" % [name, top - ground, short, Char3D.MANTLE_EDGE_Z])
		if bool(e.get("cache", false)):                          # (4)
			var p := Vector3(float(hi["x1"]), float(hi["top"]), 0.0) + Crag3D.PINE
			var hy := _height(faces, p.x, p.z)
			_check(absf(hy - p.y) < 0.3, "%s: sosna na %.2f m, a skała pod nią na %.2f m" % [name, p.y - ground, hy - ground])
			_check(absf(_height(faces, float(hi["x0"]) + 0.75, Step3D.ROPE_Z) - float(hi["top"])) < 0.12, "%s: pręt z liną nie stoi w skale" % name)
	_check(seen == 3, "wpisów „tor” w 1.1: %d zamiast 3" % seen)

func _cave() -> void:
	var consts := (load("res://scripts/maps/z1_m1.gd") as GDScript).get_script_constant_map()
	var e: Dictionary = (consts["CAVES"] as Array)[0]
	var high := float(int(e["floor"]) - int(e["r0"])) * T        # wierzch płyty nawisu nad gruntem
	for name: String in ["cavel", "caver"]:
		var bb := Crag3D.bounds(name, Vector3.ZERO)
		_check(bb.end.z <= -Level3D.DEPTH_BACK, "%s: zbocze sięga z = %.2f, a kończyć ma się za tyłem kafli" % [name, bb.end.z])
		_check(bb.position.y < 0.0 and bb.end.y > high - 0.6 and bb.end.y < high + 1.2, "%s: zbocze od %.2f do %.2f m, płyta kończy się na %.2f m" % [name, bb.position.y, bb.end.y, high])
		var out := bb.end.x if name == "caver" else -bb.position.x
		_check(out > 12.0, "%s: zbocze schodzi do gruntu już %.1f m od wylotu" % [name, out])

func _heap() -> void:
	var h := Heap3D.ROWS * T
	_check(Heap3D.on("mine", h) and not Heap3D.on("conc", h) and not Heap3D.on("mine", 2.0 * T), "model zawału ma stać tylko w sztolni w przejściu na %d kafle" % Heap3D.ROWS)
	for s: String in Heap3D.SETS:
		var dug := s == "heapdug"
		var at := Vector3.ZERO if dug else Heap3D.ORG            # do układu podłogi na osi przegrody
		var bb := Crag3D.bounds(s, at)
		_check(bb.position.z >= -Level3D.DEPTH_BACK - 0.3 and bb.end.z <= Level3D.DEPTH_FRONT + 0.05, "%s: bryła w z od %.2f do %.2f wystaje z przekroju" % [s, bb.position.z, bb.end.z])
		_check(bb.end.y < 1.9 if dug else bb.end.y > h + 0.3, "%s: wierzch na %.2f m przy przejściu %.2f m" % [s, bb.end.y, h])
		var rock := _faces(s, at, false)
		var wood := Heap3D.wood(s).get_faces()
		for part: Array in [["skała", rock], ["drewno", wood]]:
			var high := 0.0
			var where := Vector3.ZERO
			for v: Vector3 in part[1]:
				if absf(v.z) < Heap3D.LANE - 0.04 and (dug or absf(v.x) > 0.5 * T + (0.12 if v.y < 2.1 else 0.25)) and v.y > high:      # nad głową bok zatoru może wystawać dalej
					high = v.y
					where = v
			_check(high < HEAP_LOW, "%s: %s %.2f m nad podłogą w pasie chodu (x %.2f, z %.2f)" % [s, part[0], high, where.x, where.z])
		if not dug:                                              # zator bez dziur: od przekroju do tylnej ściany w każdym punkcie kafla coś stoi
			var gaps := 0
			for yi in 12:
				for xi in 5:
					var x := (float(xi) - 2.0) * 0.12
					var y := 0.12 + (h - 0.2) * float(yi) / 11.0
					var hit := false
					for i in range(0, rock.size(), 3):
						if Geometry3D.segment_intersects_triangle(Vector3(x, y, 1.2), Vector3(x, y, -1.2), rock[i], rock[i + 1], rock[i + 2]) != null:
							hit = true
							break
					gaps += 0 if hit else 1
			_check(gaps == 0, "%s: %d prześwitów na wylot w kaflu przegrody" % [s, gaps])
	var stones := Heap3D.stones()                            # luźne odłamki
	_check(stones.size() == 10, "odłamków %d zamiast 10" % stones.size())
	for i in stones.size():
		var m: Mesh = stones[i]
		var l := m.get_aabb().get_longest_axis_size()
		_check(absf(l - 0.55) < 0.02 and m.get_aabb().get_center().length() < 0.02, "odłamek %d: %.2f m, środek %s" % [i, l, m.get_aabb().get_center()])
		_check(m.surface_get_material(0) is ShaderMaterial and m.get_faces().size() / 3 in range(120, 700), "odłamek %d: materiał albo %d trójkątów" % [i, m.get_faces().size() / 3])
		_check(_rim(m).size() < 24, "odłamek %d: bryła otwarta (%d krawędzi), widać ją od środka" % [i, _rim(m).size() / 2])
	for both: bool in [false, true]:
		var size := Vector3(0.19, 2.25, 0.19)
		var bb := Timber3D.timber_broken(size, 7, both).get_aabb()
		_check(bb.size.y > size.y * 0.85 and bb.end.y < size.y * 0.5 + 0.01 and bb.position.y > -size.y * 0.5 - 0.01 and maxf(bb.size.x, bb.size.z) < 0.21, "ułamana belka %s: %s" % [size, bb])

func _falls() -> void:
	for id: String in ["z1_m1", "z1_m2"]:
		var map: Dictionary = (load("res://scripts/maps/%s.gd" % id) as GDScript).get_script_constant_map()
		var defs: Dictionary = map["FALLS"]
		var before: Array = map["MAP"]
		var after: Array = []
		for r in before.size():
			var line := String(before[r])
			for rc: Array in map["COLLAPSE"]:
				if r >= int(rc[1]) and r <= int(rc[3]):
					line = line.substr(0, int(rc[0])) + "#".repeat(int(rc[2]) - int(rc[0]) + 1) + line.substr(int(rc[2]) + 1)
			after.append(line)
		var lit := func(rows: Array, c: int, r: int) -> bool: return Level3D.is_solid_ch(Level3D._ch(rows, c, r))
		for w: Array in defs["walls"]:
			var c := int(w[1])
			var r := int(w[2])
			var bb := Crag3D.bounds(String(w[0]), Vector3.ZERO)
			var h := 0                                             # wysokość zamkniętego przejścia
			while not lit.call(before, c, r - 1 - h) and lit.call(after, c, r - 1 - h):
				h += 1
			_check(h == int(String(w[0]).right(1)) and lit.call(after, c - 1, r) and not lit.call(after, c - 1, r - 1), "%s %s: ściana (%d, %d) zamyka po zawale przejście na %d kafli" % [id, w[0], c, r, h])
			_check(bb.end.y > float(h) * T + 0.2 and bb.position.y < -0.1, "%s %s: bryła od %.2f do %.2f m przy przejściu %.2f m" % [id, w[0], bb.position.y, bb.end.y, float(h) * T])
			_check(bb.position.z >= -Level3D.DEPTH_BACK - 0.3 and bb.end.z <= Level3D.DEPTH_FRONT, "%s %s: bryła w z od %.2f do %.2f wystaje z przekroju" % [id, w[0], bb.position.z, bb.end.z])
			for n: Dictionary in map.get("NICHES", []):            # przed wejściem do wnęki najwyżej niski rumosz
				if int(n["c1"]) >= c or int(n["r1"]) < r - h or int(n["r0"]) >= r:
					continue
				var top := 0.0
				for v in _faces(String(w[0]), Vector3(Falls3D.SINK, 0.0, 0.0), false):
					top = maxf(top, v.y if v.x < -float(c - int(n["c1"]) - 1) * T else 0.0)
				_check(top < NICHE_HIGH, "%s %s: osypisko zasłania wnękę w kol. %d–%d do %.2f m" % [id, w[0], int(n["c0"]), int(n["c1"]), top])
		var root3d := Node3D.new()
		Falls3D.start(defs)
		Falls3D.build(root3d, defs, StandardMaterial3D.new())
		Falls3D.build_scar(root3d, defs, after, StandardMaterial3D.new())
		_check(root3d.get_node_or_null("Falls") != null, "%s: brak węzła Falls" % id)
		var high := 0.0
		var where := ""
		for n in root3d.find_children("*", "GeometryInstance3D", true, false):
			var xfs: Array = [(n as Node3D).transform]
			var mesh: Mesh = null
			if n is MultiMeshInstance3D:
				mesh = (n as MultiMeshInstance3D).multimesh.mesh
				xfs = Forest3D.multimesh_xforms((n as MultiMeshInstance3D).multimesh)
			else:
				mesh = (n as MeshInstance3D).mesh
			var pts := mesh.get_faces()
			for xf: Transform3D in xfs:
				if absf(xf.origin.z) > 8.0:
					_check(false, "%s: %s poza sceną (%s)" % [id, n.name, xf.origin])
				for p in pts:
					var v := xf * p
					if absf(v.z) > Heap3D.LANE - 0.04:
						continue
					var c := floori(v.x / T)
					var r := floori(-v.y / T)
					if lit.call(after, c, r) or defs["walls"].any(func(w: Array) -> bool: return v.x > float(int(w[1])) * T - (FALL_OUT if v.y + float(int(w[2])) * T < 2.1 else 2.0 * FALL_OUT) and v.x < float(int(w[1])) * T + 1.2 and r < int(w[2]) and r > int(w[2]) - 8):
						continue
					while r < after.size() and not lit.call(after, c, r) and not Level3D.is_platform_ch(Level3D._ch(after, c, r)):
						r += 1
					if v.y + float(r) * T > high:
						high = v.y + float(r) * T
						where = "%s (%.2f, %.2f, %.2f)" % [n.name, v.x, v.y, v.z]
		_check(high < HEAP_LOW, "%s: w pasie chodu %.2f m nad podłogą: %s" % [id, high, where])
		if defs.has("scar"):
			var s: Array = defs["scar"]
			_check(range(int(s[0]), int(s[1]) + 1).all(func(c: int) -> bool: return not lit.call(before, c, int(s[2])) and lit.call(after, c, int(s[2])) and not lit.call(after, c, int(s[2]) - 1)),
				"%s: kolumny skopanej ziemi %s nie są zasypanym wylotem" % [id, s])
			var x0 := float(int(s[0])) * T - Falls3D.SCAR_PAD
			var x1 := float(int(s[1]) + 1) * T + Falls3D.SCAR_PAD
			var worst := [0.0, -INF, -INF]                         # pas chodu, przód ponad dozwolone, brzegi siatki
			var dug := 0
			for i in 120:
				var x := lerpf(x0, x1, float(i) / 119.0)
				for j in 9:
					worst[0] = maxf(worst[0], Falls3D.soil(x, lerpf(-Falls3D.LANE, Falls3D.LANE, float(j) / 8.0)))
				for j in 40:
					var z := lerpf(Level3D.DEPTH_FRONT, Falls3D.SCAR_Z.y, float(j) / 39.0)
					worst[1] = maxf(worst[1], Falls3D.soil(x, z) - Falls3D.LANE_H - Falls3D.FRONT_RISE.x - Falls3D.FRONT_RISE.y * (z - Level3D.DEPTH_FRONT))
				worst[2] = maxf(worst[2], maxf(Falls3D.soil(x, Falls3D.SCAR_Z.x), Falls3D.soil(x, Falls3D.SCAR_Z.y)))
				dug += 1 if Falls3D.is_bare(x, 0.0) else 0
			for j in 60:
				var z := lerpf(Falls3D.SCAR_Z.x, Falls3D.SCAR_Z.y, float(j) / 59.0)
				worst[2] = maxf(worst[2], maxf(Falls3D.soil(x0, z), Falls3D.soil(x1, z)))
			_check(worst[0] <= Falls3D.LANE_H + 0.001, "%s: ziemia w pasie chodu %.3f m nad gruntem" % [id, worst[0]])
			_check(worst[1] <= 0.001, "%s: ziemia przed pasem gry %.2f m za wysoko" % [id, worst[1]])
			_check(worst[2] < Falls3D.HIDE, "%s: brzeg siatki ziemi %.2f m nad gruntem — widać prostą krawędź" % [id, worst[2]])
			_check(dug > 80, "%s: skopana ziemia tylko na %d ze 120 miejsc pasa" % [id, dug])
			_check(root3d.get_node_or_null("Falls/Scar") != null, "%s: brak siatki ziemi" % id)
		Falls3D.finish()
		_check(not Level3D.bare.is_valid(), "skopana ziemia zostaje włączona po budowie łatki")
		root3d.free()

func _process(_dt: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	_files()
	_tors()
	_cave()
	_heap()
	_falls()
	_memory()
	print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true
