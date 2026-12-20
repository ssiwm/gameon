extends SceneTree
## Test skały ścian tła z modeli (`scripts/rockskin3d.gd`, próba za flagą `--rockskin`, wyjątek R0 w `GDD.md` §23.3):
## (1) bez flagi nic się nie zmienia: brak kafli skały, brak węzłów, moduły z dysku nawet się nie wczytują,
## (2) pliki: komplet 12 modułów z trzema teksturami, jedna powierzchnia, rozmiar modułu pokrywa swoje pole z zakładem, budżet trójkątów,
## (3) mapy z `"skin": true`: pasy z danych `FRONT`, kafle skały = ściana tła w pasie (ze skrzyniami przy ścianie), każdy kafel leży w polu
##     któregoś modułu, płyt płaskiej ściany ubywa dokładnie o te kafle, za skrzynią nie zostaje cegła,
## (4) mapa pasa (`area_map`): środek hali — pełna głębokość i relief; przy stropie powierzchnia w grubości bryły kafla; poza końcem pasa skała
##     chowa się za płyty sąsiedniej ściany; przy ramie wnęki leży za jej licem,
## (5) wnęka: żaden trójkąt nie wchodzi w otwór, a brzeg skały chowa się pod ramą (ościeże, nadproże),
## (6) grafiti: na skale zostają same napisy, każdy jako rzut z teksturą nie szerszą niż DECAL_PX (atlas dekali silnika); płaskich dekali
##     ubywa co najmniej o tyle, a zmiana języka podmienia napisy na polskie i z powrotem. Każdy napis z listy ma farbę jaśniejszą
##     niż cienie między bryłami (PAINT_MIN).
## godot --headless --path prototype -s tools/test_rockskin.gd      → ma wypisać PASS
const Level3D := preload("res://scripts/level3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const T := Level3D.T
const MAX_TRIS := 26000                    ## trójkątów na moduł (12 modułów: ok. 190 tys.; w kadrze gry 4–12 modułów)
const PLATE_BACK := -Level3D.DEPTH_BACK     ## m: tył płyt ściany tła i bryły kafla
const PLATE_FACE := PLATE_BACK + 0.3       ## m: lico płyt i ramy wnęki
const RELIEF_UP := 0.5                     ## m: najdalszy wyskok bryły przed powierzchnię średnią (bez urobku u stóp ściany)
const PAINT_MIN := 0.4                     ## najjaśniejszy kanał farby napisu (sRGB): poniżej litery zlewają się ze spękaniami
var _frames := 0
var _fail := 0

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("FAIL  " + msg)
		_fail += 1

func _process(_dt: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	var maps := {}
	for id in ["z1_m1", "z1_m3"]:
		maps[id] = (load("res://scripts/maps/%s.gd" % id) as GDScript).get_script_constant_map()
	_check_off(maps)
	Rockskin3D.force = true
	_check(Rockskin3D.on(), "brak plików modułów w " + Rockskin3D.DIR)
	if _fail == 0:
		_check_files()
		_check_paint()
		for id: String in maps:
			_check_map(id, maps[id])
	Rockskin3D.force = false
	Level3D.set_skin({})
	Level3D.set_niches({}, [])
	Level3D.set_shells([], [])
	print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true

## (1) flaga wyłączona — stan domyślny gry.
func _check_off(maps: Dictionary) -> void:
	for id: String in maps:
		var rows: Array = maps[id]["MAP"]
		var front: Array = maps[id]["FRONT"]
		_check(Rockskin3D.cells(front, rows).is_empty(), "%s: kafle skały bez flagi" % id)
		var root := Node3D.new()
		Rockskin3D.build(root, rows, front, maps[id].get("NICHES", []))
		_check(root.get_child_count() == 0, "%s: węzły skały bez flagi" % id)
		root.free()
	_check(Rockskin3D._meshes.is_empty(), "moduły wczytane bez flagi (pamięć)")

## (2) komplet plików.
func _check_files() -> void:
	var tris := 0
	for k in Rockskin3D.ROWS.size():
		for col: String in Rockskin3D.COLS:
			var key := col + str(k)
			for suffix in ["_albedo.jpg", "_osn.png", "_orm.jpg"]:
				var path: String = Rockskin3D.DIR + "rs_" + key + suffix
				_check(ResourceLoader.exists(path), "brak tekstury " + path)
			var mesh := Rockskin3D.module_mesh(key)
			_check(mesh != null and mesh.get_surface_count() == 1, "moduł %s: brak siatki albo więcej niż jedna powierzchnia" % key)
			if mesh == null or mesh.get_surface_count() != 1:
				continue
			var bb := mesh.get_aabb()
			var row: Vector2 = Rockskin3D.ROWS[k]
			_check(bb.position.x < 0.0 and bb.end.x > Rockskin3D.MOD, "moduł %s: x %.2f…%.2f nie zachodzi na sąsiadów (pole 0…%.2f)" % [key, bb.position.x, bb.end.x, Rockskin3D.MOD])
			_check(bb.position.y < row.x and bb.end.y > row.y, "moduł %s: y %.2f…%.2f nie pokrywa rzędu %.2f…%.2f" % [key, bb.position.y, bb.end.y, row.x, row.y])
			_check(bb.position.z > -0.8 and bb.end.z < 1.1, "moduł %s: z %.2f…%.2f poza zakresem reliefu" % [key, bb.position.z, bb.end.z])
			var n := (mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			_check(n <= MAX_TRIS, "moduł %s: %d trójkątów, budżet %d" % [key, n, MAX_TRIS])
			tris += n
	print("moduły: %d trójkątów w %d modułach" % [tris, Rockskin3D.COLS.size() * Rockskin3D.ROWS.size()])

## (6) farba każdego napisu, który mapa może wylosować na skałę (tło „b”), w obu językach.
func _check_paint() -> void:
	var loc := TranslationServer.get_locale()
	for l: String in ["pl", "en"]:
		TranslationServer.set_locale(l)
		for nm: String in Level3D.DECALS:
			if not nm.begins_with("g_") or not String(Level3D.DECALS[nm][2]).contains("b"):
				continue
			var img := Rockskin3D.graffiti_tex(nm).get_image()
			var sum := Vector3.ZERO
			var n := 0
			for y in range(0, img.get_height(), 3):
				for x in range(0, img.get_width(), 3):
					var c := img.get_pixel(x, y)
					if c.a > 0.5:
						sum += Vector3(c.r, c.g, c.b)
						n += 1
			var m := sum / float(maxi(n, 1))
			_check(n > 100 and maxf(m.x, maxf(m.y, m.z)) >= PAINT_MIN, "napis %s (%s): farba %.2f %.2f %.2f za ciemna na skałę (pikseli %d)" % [nm, l, m.x, m.y, m.z, n])
	TranslationServer.set_locale(loc)

## Instancje płyt skalnej ściany tła i wszystkich płaskich dekali w poziomie oraz napisy odłożone dla skały.
func _level(rows: Array, niches: Array, front: Array, skin: Dictionary) -> Dictionary:
	Level3D.set_niches(Niches3D.cells(niches), Niches3D.forest_holes(niches))
	Level3D.set_shells(front, rows)
	Level3D.set_skin(skin)
	var root := Node3D.new()
	Level3D.build_level(root, rows)
	Level3D.build_decals(root, rows)
	var out := {"plates": 0, "decals": 0, "brick": 0, "graffiti": Level3D.skin_decals.duplicate()}
	for n in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mi := n as MultiMeshInstance3D
		if mi.material_override == Level3D.rock_back_material():
			out["plates"] += mi.multimesh.instance_count
		elif String(mi.name).begins_with("Decals_"):
			out["decals"] += mi.multimesh.instance_count
		elif mi.multimesh.mesh is BoxMesh and (mi.multimesh.mesh as BoxMesh).size == Vector3.ONE and mi.material_override == Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone"):
			out["brick"] += mi.multimesh.instance_count           # cegła za skrzyniami (`Level3D._build_crates`)
	root.free()
	return out

## (3)–(6) jedna mapa.
func _check_map(id: String, consts: Dictionary) -> void:
	var rows: Array = consts["MAP"]
	var front: Array = consts["FRONT"]
	var niches: Array = consts.get("NICHES", [])
	var areas := Rockskin3D.areas(front)
	_check(not areas.is_empty(), "%s: brak pasa „skin” w FRONT" % id)
	Level3D.set_niches(Niches3D.cells(niches), Niches3D.forest_holes(niches))
	Level3D.set_shells(front, rows)
	var skin := Rockskin3D.cells(front, rows)
	var crates := Rockskin3D._crates(rows)
	var plates := 0
	var behind := 0
	for a: Dictionary in areas:
		for c in range(int(a["c0"]), int(a["c1"]) + 1):
			for r in range(int(a["r0"]) + 1, int(a["r1"])):
				var k := Vector2i(c, r)
				var wall := Level3D.back_wall_at(rows, c, r)
				_check(skin.has(k) == (wall or crates.has(k)), "%s: kafel %s — skała %s, ściana tła %s" % [id, k, skin.has(k), wall])
				plates += 1 if wall else 0
				behind += 1 if crates.has(k) else 0
	_check(skin.size() == plates + behind, "%s: kafli skały %d, w pasach %d" % [id, skin.size(), plates + behind])
	# płyty i dekale: ta sama mapa bez skały i ze skałą
	var flat := _level(rows, niches, front, {})
	var rock := _level(rows, niches, front, skin)
	_check(int(flat["plates"]) - int(rock["plates"]) == plates, "%s: płyt ściany tła ubyło %d zamiast %d" % [id, int(flat["plates"]) - int(rock["plates"]), plates])
	_check(int(flat["brick"]) - int(rock["brick"]) == behind, "%s: cegła za skrzyniami: %d → %d, skrzynie na skale %d" % [id, flat["brick"], rock["brick"], behind])
	_check((flat["graffiti"] as Array).is_empty(), "%s: napisy odłożone dla skały bez skały" % id)
	var gr: Array = rock["graffiti"]
	_check(int(flat["decals"]) - int(rock["decals"]) >= gr.size(), "%s: płaskich dekali ubyło %d, a napisów na skale jest %d" % [id, int(flat["decals"]) - int(rock["decals"]), gr.size()])
	# budowa modułów: pole każdego kafla skały pokryte
	var root := Node3D.new()
	Rockskin3D.build(root, rows, front, niches)
	Rockskin3D.build_graffiti(root)
	var fields: Array[Rect2] = []
	var tris := 0
	for n in root.get_children():
		var mi := n as MeshInstance3D
		if mi == null:
			continue
		_check(mi.layers == 1 and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "%s: %s — warstwy %d, cień %d" % [id, mi.name, mi.layers, mi.cast_shadow])
		var row: Vector2 = Rockskin3D.ROWS[int(String(mi.name).get_slice("_", 2))]
		fields.append(Rect2(mi.position.x, mi.position.y + row.x, Rockskin3D.MOD, row.y - row.x))
		tris += (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_check_hole(id, mi, areas, niches)
	for k: Vector2i in skin:
		for corner: Vector2 in [Vector2(0.05, 0.05), Vector2(0.95, 0.05), Vector2(0.05, 0.95), Vector2(0.95, 0.95)]:
			var p := Vector2((float(k.x) + corner.x) * T, -(float(k.y) + corner.y) * T)
			_check(fields.any(func(f: Rect2) -> bool: return f.has_point(p)), "%s: kafel %s bez modułu skały" % [id, k])
	for d: Array in gr:
		_check(String(d[0]).begins_with("g_"), "%s: dekal %s na skale (zostają tylko napisy)" % [id, d[0]])
		_check(d.size() > 2 and d[2] is Decal and (d[2] as Decal).texture_albedo != null and (d[2] as Decal).size.x > 0.5, "%s: napis %s bez rzutu" % [id, d[0]])
	var loc := TranslationServer.get_locale()
	for l: String in ["pl", "en"]:
		TranslationServer.set_locale(l)
		Rockskin3D.relocalize()
		for d: Array in gr:
			var tex := (d[2] as Decal).texture_albedo
			_check(tex.get_width() <= Rockskin3D.DECAL_PX, "%s: napis %s ma %d px, za dużo do atlasu dekali" % [id, d[0], tex.get_width()])
			_check(tex.resource_name == Level3D.decal_path(String(d[0]), l).get_file(), "%s: napis %s po zmianie języka na %s: %s" % [id, d[0], l, tex.resource_name])
	TranslationServer.set_locale(loc)
	print("%s: pasów %d, kafli skały %d, modułów %d (%d tys. trójkątów), napisów %d" % [id, areas.size(), skin.size(), fields.size(), tris / 1000, gr.size()])
	root.free()
	for a: Dictionary in areas:
		_check_area(id, rows, a, crates, Rockskin3D.holes(a, niches))

## (5) siatka modułu po `_cut`: każdy trójkąt leży w całości po zewnętrznej stronie którejś krawędzi otworu, a otwór mieści się w ramie wnęki.
func _check_hole(id: String, mi: MeshInstance3D, areas: Array, niches: Array) -> void:
	var v: PackedVector3Array
	var idx: PackedInt32Array
	for a: Dictionary in areas:
		for q: Rect2 in Rockskin3D.holes(a, niches):
			var here := Rect2(q.position - Vector2(mi.position.x, mi.position.y), q.size)
			var bb := mi.mesh.get_aabb()
			if not here.intersects(Rect2(bb.position.x, bb.position.y, bb.size.x, bb.size.y)):
				continue
			if v.is_empty():
				var arr := mi.mesh.surface_get_arrays(0)
				v = arr[Mesh.ARRAY_VERTEX]
				idx = arr[Mesh.ARRAY_INDEX]
			var bad := 0
			for t in range(0, idx.size(), 3):
				var away := false
				for e in 4:
					away = away or minf(Rockskin3D._beyond(v[idx[t]], here, e), minf(Rockskin3D._beyond(v[idx[t + 1]], here, e), Rockskin3D._beyond(v[idx[t + 2]], here, e))) >= -0.002
				bad += 0 if away else 1
			_check(bad == 0 and idx.size() > 3000, "%s: %s — %d trójkątów w otworze wnęki (z %d)" % [id, mi.name, bad, idx.size() / 3])

## (4) mapa pasa.
func _check_area(id: String, rows: Array, a: Dictionary, crates: Dictionary, cut: Array[Rect2]) -> void:
	var t0 := Time.get_ticks_usec()
	var img := Rockskin3D.area_map(rows, a, crates, cut)
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var res := Rockskin3D.RES
	var c0 := int(a["c0"]) - Rockskin3D.PAD
	var r0 := int(a["r0"])
	_check(img.get_width() == (int(a["c1"]) - int(a["c0"]) + 1 + 2 * Rockskin3D.PAD) * res and img.get_height() == (int(a["r1"]) - r0) * res, "%s: rozmiar mapy pasa %s" % [id, img.get_size()])
	var full := 0
	var bad := {}                                          # opis → [ile tekseli, pierwszy przykład]
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			var c := c0 + x / res
			var r := r0 + y / res
			var at := Vector2((float(c0) + (float(x) + 0.5) / float(res)) * T, -(float(r0) + (float(y) + 0.5) / float(res)) * T)
			var kind := Rockskin3D._kind(rows, a, crates, c, r)
			var what := "kafel (%d, %d): z = %.2f, relief %.2f, ściemnienie %.2f" % [c, r, p.r, p.g, p.b]
			if p.g > 0.999:
				full += 1
				if absf(p.r - (Rockskin3D.Z_OFS + Rockskin3D.Z_REF)) > 0.01 or p.b > 0.01:
					_count(bad, "pełny relief poza powierzchnią średnią", what)
			if kind == 1 and _to_inside(rows, a, crates, c, r, at) < 0.3 and (p.r < PLATE_BACK or p.r > PLATE_FACE + 0.1 or p.g > Rockskin3D.RELIEF_OPEN + 0.001):
				_count(bad, "przy stropie albo boku skała nie kończy się w grubości bryły", what)
			var out := maxf(float(int(a["c0"])) * T - at.x, at.x - float(int(a["c1"]) + 1) * T)
			if kind == 2 and out > Rockskin3D.OPEN_OUT + Rockskin3D.OPEN_WOB and p.r + p.g * RELIEF_UP > PLATE_FACE:
				_count(bad, "za końcem pasa skała nie chowa się za płyty", what)
			for q in cut:
				if Rockskin3D._dist(at, q) < 0.05 and kind == 0 and (p.r > PLATE_FACE - 0.1 or p.r < PLATE_BACK or p.g > 0.35):
					_count(bad, "przy ramie wnęki skała przed licem ramy albo za jej tyłem", what)
	for k: String in bad:
		_check(false, "%s: %s — %d tekseli, np. %s" % [id, k, bad[k][0], bad[k][1]])
	_check(full > 0, "%s: pas %d–%d nigdzie nie ma pełnego reliefu" % [id, a["c0"], a["c1"]])
	print("%s: mapa pasa %d–%d %s w %.0f ms, pełny relief na %d%% pola" % [id, a["c0"], a["c1"], img.get_size(), ms, 100 * full / (img.get_width() * img.get_height())])

func _count(bad: Dictionary, key: String, what: String) -> void:
	if not bad.has(key):
		bad[key] = [0, what]
	bad[key][0] += 1

## Odległość (m) punktu od najbliższego kafla wnętrza pasa wokół (c, r).
func _to_inside(rows: Array, a: Dictionary, crates: Dictionary, c: int, r: int, at: Vector2) -> float:
	var d := INF
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			if Rockskin3D._kind(rows, a, crates, c + dc, r + dr) == 0:
				d = minf(d, Rockskin3D._dist(at, Rect2(float(c + dc) * T, -float(r + dr + 1) * T, T, T)))
	return d
