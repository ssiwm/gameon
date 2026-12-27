extends SceneTree
## Test skały ścian tła z modeli (`scripts/rockskin3d.gd`, wyjątek R0 w `GDD.md` §23.3):
## (1) skała jest włączona bez żadnej flagi, a wyłączona (dev `--norockskin`) zostawia płaskie ściany: brak kafli skały, brak węzłów, moduły
##     z dysku nawet się nie wczytują,
## (2) pliki: komplet 12 modułów z trzema teksturami, jedna powierzchnia, rozmiar modułu pokrywa swoje pole z zakładem, budżet trójkątów,
##     a poziomy uproszczenia, których używa gra, mają cały brzeg (bez szpar na szwach modułów),
## (3) mapy z `"skin": true`: pasy z danych `FRONT`, kafle skały = ściana tła w pasie (ze skrzyniami przy ścianie), każdy kafel leży w polu
##     któregoś modułu, płyt płaskiej ściany ubywa dokładnie o te kafle, za skrzynią nie zostaje cegła; skała jest w każdym tunelu kampanii,
##     w szybach nad nimi i za strefami wydobycia obok, a jej stopa z głazami nie wisi nad otworem w podłodze; obszary liczą się raz dla tych
##     samych danych mapy i od nowa po zmianie siatki,
## (4) mapa pasa (`area_map`): środek hali — pełna głębokość i relief; przy stropie powierzchnia w grubości bryły kafla; poza końcem pasa skała
##     schodzi łagodnie i chowa się za płyty sąsiedniej ściany, a na styku dwóch obszarów za skałę sąsiada; przy ramie wnęki leży za jej licem;
##     pod napisem relief jest płytki, żeby litery nie rozjeżdżały się w perspektywie; w szybie pod gołym niebem skała kończy się na linii
##     gruntu, a dno lasu za nią leży równo z tą linią (inaczej nad ziemią wystawał murek, a za nim uskok ściółki),
## (5) wnęka: żaden trójkąt nie wchodzi w otwór, a brzeg skały chowa się pod ramą (ościeże, nadproże); bryły wnęki poza otworem (pokój za
##     oknem jest szerszy od okna) leżą za skałą,
## (6) grafiti: na skale zostają same napisy, każdy jako rzut z teksturą nie szerszą niż DECAL_PX (atlas dekali silnika); płaskich dekali
##     ubywa co najmniej o tyle, a zmiana języka podmienia napisy na polskie i z powrotem. Każdy napis z listy ma farbę jaśniejszą
##     niż cienie między bryłami (PAINT_MIN), a znak odbity na płaskiej ścianie (strzałka w lewo) jest odbity także na skale,
## (7) łaty gruntu przy skale też są skałą, a większe połacie gruntu zostają; dno lasu za szybami nie prześwituje przez szczeliny skały.
## godot --headless --path prototype -s tools/test_rockskin.gd      → ma wypisać PASS
const Level3D := preload("res://scripts/level3d.gd")
const Decal3D := preload("res://scripts/decal3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Cave3D := preload("res://scripts/cave3d.gd")
const Caveskin3D := preload("res://scripts/caveskin3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const T := Level3D.T
const MAX_TRIS := 26000                    ## trójkątów na moduł (12 modułów: ok. 190 tys.; w kadrze gry 4–12 modułów)
const PLATE_BACK := -Level3D.DEPTH_BACK     ## m: tył płyt ściany tła i bryły kafla
const PLATE_FACE := PLATE_BACK + 0.3       ## m: lico płyt i ramy wnęki
const RELIEF_UP := 0.5                     ## m: najdalszy wyskok bryły przed powierzchnię średnią (bez urobku u stóp ściany)
const RELIEF_DOWN := 0.54                  ## m: najgłębsza szczelina za powierzchnią średnią (`rs_d1.glb`)
const FLOOR_BACK := -3.6                   ## m: przed tą głębokością za skałą z modeli nie ma dna lasu (najgłębsza szczelina ok. −3,31)
const PAINT_MIN := 0.4                     ## najjaśniejszy kanał farby napisu (sRGB): poniżej litery zlewają się ze spękaniami
const LOD_FAR := 27.0                      ## m: od kamery do najdalszego modułu w kadrze
const LOD_WIDTH := 640.0                   ## px: najwęższy obraz 3D (okno 1280 × 720 przy skali renderowania 50%)
var _frames := 0
var _fail := 0
var _open := 0                             ## kolumny szybów pod gołym niebem na wszystkich mapach
var _turned := 0                           ## napisy na skale odbite lustrzanie (strzałki w lewo) na wszystkich mapach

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
		maps[id] = map_of(id)
	Rockskin3D.off = true
	_check_off(maps)
	Rockskin3D.off = false
	_check(Rockskin3D.on(), "skała nie jest włączona domyślnie albo brak plików modułów w " + Rockskin3D.DIR)
	if _fail == 0:
		_check_files()
		_check_paint()
		for id: String in maps:
			_check_map(id, maps[id])
		_check(_open > 0, "na żadnej mapie nie ma szybu pod gołym niebem — test linii gruntu nic nie sprawdza")
		_check(_turned > 0, "na żadnej mapie nie ma odbitego napisu na skale — test odbicia nic nie sprawdza")
	Level3D.set_skin({})
	Shell3D.set_niches({}, [])
	Shell3D.set_shells([], [])
	Rockskin3D.set_zones([], [])
	print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true

## Stałe mapy z siatką jak w grze: skała stref kopania jest w niej powietrzem (`level.gd` `_carve_dig_zones`), a skrajne kolumny nad gruntem
## niebem (`Level3D.sky_edges` w `view3d.gd`) — grunt powierzchni sięga wtedy krawędzi mapy i szukanie łat (`Rockskin3D.patches`) wyszło poza nią.
static func map_of(id: String) -> Dictionary:
	var m: Dictionary = (load("res://scripts/maps/%s.gd" % id) as GDScript).get_script_constant_map().duplicate()
	var rows: Array = (m["MAP"] as Array).duplicate()
	for z: Array in m.get("DIG_ZONES", []):
		for r in range(int(z[1]), int(z[3]) + 1):
			var row: String = rows[r]
			for c in range(int(z[0]), int(z[2]) + 1):
				if row[c] in "#C":
					row = row.substr(0, c) + "." + row.substr(c + 1)
			rows[r] = row
	m["MAP"] = Level3D.sky_edges(rows)
	return m

## (1) skała wyłączona (`--norockskin`).
func _check_off(maps: Dictionary) -> void:
	for id: String in maps:
		var rows: Array = maps[id]["MAP"]
		var front: Array = maps[id]["FRONT"]
		setup(maps[id])
		_check(Rockskin3D.cells(front, rows).is_empty(), "%s: kafle skały mimo wyłączenia" % id)
		var root := Node3D.new()
		Rockskin3D.build(root, rows, front, maps[id].get("NICHES", []))
		_check(root.get_child_count() == 0, "%s: węzły skały mimo wyłączenia" % id)
		root.free()
	_check(Rockskin3D._meshes.is_empty(), "moduły wczytane mimo wyłączenia (pamięć)")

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
			var loss := lod_loss(mesh, Rockskin3D.LOD if k == 0 else Rockskin3D.LOD_UP)
			_check(loss == "", "moduł %s: %s" % [key, loss])
	print("moduły: %d trójkątów w %d modułach" % [tris, Rockskin3D.COLS.size() * Rockskin3D.ROWS.size()])

## Poziom uproszczenia siatki, którego gra użyje przy `lod_bias` = `bias` (obraz od LOD_WIDTH px), a który gubi brzeg — tam siatki stykają się
## ze sobą, więc powstałaby szpara. Do 5% punktów brzegu to pojedyncze kamyki przy podłodze. Pusty napis: wszystkie poziomy w porządku.
static func lod_loss(mesh: Mesh, bias: float) -> String:
	var src := ImporterMesh.from_mesh(mesh)
	var v: PackedVector3Array = src.get_surface_arrays(0)[Mesh.ARRAY_VERTEX]
	var ids := {}                                              # położenie → numer: szew UV rozdziela wierzchołki, a nie powierzchnię
	var num := PackedInt32Array()
	for p in v:
		var k := Vector3i((p * 5000.0).round())
		if not ids.has(k):
			ids[k] = ids.size()
		num.append(ids[k])
	var full := _border(src.get_surface_arrays(0)[Mesh.ARRAY_INDEX], num)
	for i in src.get_surface_lod_count(0):
		var size := src.get_surface_lod_size(0, i)
		if size * bias * LOD_WIDTH > LOD_FAR * 2.0 * tan(deg_to_rad(20.0)) * 16.0 / 9.0:      # `view3d.gd` FOV 40° w pionie
			break
		var now := _border(src.get_surface_lod_indices(0, i), num)
		var lost := full.keys().filter(func(k: int) -> bool: return not now.has(k)).size()
		if lost > full.size() / 20:
			return "poziom uproszczenia %d (błąd %.2f m) gubi %d z %d punktów brzegu" % [i + 1, size, lost, full.size()]
	return ""

## Wierzchołki na brzegu siatki: krawędzie, które ma tylko jeden trójkąt.
static func _border(idx: PackedInt32Array, num: PackedInt32Array) -> Dictionary:
	var count := {}
	for t in range(0, idx.size(), 3):
		for k in 3:
			var a := num[idx[t + k]]
			var b := num[idx[t + (k + 1) % 3]]
			if a != b:
				var e := Vector2i(mini(a, b), maxi(a, b))
				count[e] = int(count.get(e, 0)) + 1
	var out := {}
	for e: Vector2i in count:
		if int(count[e]) == 1:
			out[e.x] = true
			out[e.y] = true
	return out

## (6) farba każdego napisu, który mapa może wylosować na skałę (tło „b”), w obu językach.
func _check_paint() -> void:
	var loc := TranslationServer.get_locale()
	for l: String in ["pl", "en"]:
		TranslationServer.set_locale(l)
		for nm: String in Decal3D.DECALS:
			if not nm.begins_with("g_") or not String(Decal3D.DECALS[nm][2]).contains("b"):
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

## Instancje płyt skalnej ściany tła i wszystkich płaskich dekali w poziomie oraz napisy odłożone dla skały. `under` — pierwszy wiersz podziemi
## (jak w `view3d.gd`): bez niego każda strzałka wskazuje w prawo i nie ma czego sprawdzać.
func _level(rows: Array, under: int, skin: Dictionary) -> Dictionary:
	Level3D.set_skin(skin)
	var root := Node3D.new()
	Level3D.build_level(root, rows)
	Decal3D.build_decals(root, rows, under)
	var out := {"plates": 0, "decals": 0, "brick": 0, "graffiti": Level3D.skin_decals.duplicate()}
	for n in root.find_children("*", "MultiMeshInstance3D", true, false):
		var mi := n as MultiMeshInstance3D
		if mi.material_override == RockMat3D.rock_back_material():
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
	setup(consts)
	var areas := Rockskin3D.areas(front, rows)
	_check(not areas.is_empty(), "%s: brak pasa „skin” w FRONT" % id)
	_check_reach(id, rows, front, areas)
	_check_plan(id, consts, areas)
	var skin := Rockskin3D.cells(front, rows)
	var crates := Rockskin3D._crates(rows)
	var plates := 0
	var behind := 0
	for a: Dictionary in areas:
		for k: Vector2i in a["cells"]:
			var wall := Shell3D.back_wall_at(rows, k.x, k.y)
			_check(skin.has(k) == (wall or crates.has(k)), "%s: kafel %s — skała %s, ściana tła %s" % [id, k, skin.has(k), wall])
			plates += 1 if wall else 0
			behind += 1 if crates.has(k) else 0
	_check(skin.size() == plates + behind, "%s: kafli skały %d, w pasach %d" % [id, skin.size(), plates + behind])
	# płyty i dekale: ta sama mapa bez skały i ze skałą
	var flat := _level(rows, int(consts["UNDERGROUND_ROW"]), {})
	var rock := _level(rows, int(consts["UNDERGROUND_ROW"]), skin)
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
		_check(String(mi.name).begins_with("RockSkin_"), "%s: dwa moduły o tej samej nazwie (silnik przemianował jeden na %s)" % [id, mi.name])
		fields.append(field(mi))
		tris += (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		_check_hole(id, mi, areas, niches)
	for k: Vector2i in skin:
		for corner: Vector2 in [Vector2(0.05, 0.05), Vector2(0.95, 0.05), Vector2(0.05, 0.95), Vector2(0.95, 0.95)]:
			var p := Vector2((float(k.x) + corner.x) * T, -(float(k.y) + corner.y) * T)
			_check(fields.any(func(f: Rect2) -> bool: return f.has_point(p)), "%s: kafel %s bez modułu skały" % [id, k])
	for d: Array in gr:
		_check(String(d[0]).begins_with("g_"), "%s: dekal %s na skale (zostają tylko napisy)" % [id, d[0]])
		_check(d.size() > 2 and d[2] is Decal and (d[2] as Decal).texture_albedo != null and (d[2] as Decal).size.x > 0.5, "%s: napis %s bez rzutu" % [id, d[0]])
		_check(d.size() > 2 and (d[2] as Decal).upper_fade > 0.0 and (d[2] as Decal).lower_fade > 0.0, "%s: napis %s z zanikaniem 0 (biała kula na brzegu rzutu, `Level3D.DECAL_FADE`)" % [id, d[0]])
		var paint: Transform3D = d[1]
		_check(signf((d[2] as Decal).basis.x.x) == signf(paint.basis.x.x), "%s: napis %s (%.1f, %.1f) na skale odbity inaczej niż na płaskiej ścianie" % [id, d[0], paint.origin.x, paint.origin.y])
		_turned += 1 if paint.basis.x.x < 0.0 else 0
	_check_ground(id, rows, areas, skin)
	var loc := TranslationServer.get_locale()
	for l: String in ["pl", "en"]:
		TranslationServer.set_locale(l)
		Rockskin3D.relocalize()
		for d: Array in gr:
			var tex := (d[2] as Decal).texture_albedo
			_check(tex.get_width() <= Rockskin3D.DECAL_PX, "%s: napis %s ma %d px, za dużo do atlasu dekali" % [id, d[0], tex.get_width()])
			_check(tex.resource_name == Decal3D.decal_path(String(d[0]), l).get_file(), "%s: napis %s po zmianie języka na %s: %s" % [id, d[0], l, tex.resource_name])
	TranslationServer.set_locale(loc)
	print("%s: pasów %d, kafli skały %d, modułów %d (%d tys. trójkątów), napisów %d" % [id, areas.size(), skin.size(), fields.size(), tris / 1000, gr.size()])
	root.free()
	var all := Rockskin3D.all_cells(areas)
	var solid := _niche_points(rows, niches)
	var maps: Array[Image] = []
	for a: Dictionary in areas:
		maps.append(Rockskin3D.area_map(rows, a, crates, niches, all, Rockskin3D.signs()))
	for j in areas.size():
		_check_area(id, rows, areas, j, crates, niches, solid, all, maps)

## Statyczny stan widoku dla mapy `m` (jak `view3d.gd` przed budową kafli).
static func setup(m: Dictionary) -> void:
	Shell3D.set_niches(Niches3D.cells(m.get("NICHES", [])), Niches3D.forest_holes(m.get("NICHES", [])))
	Shell3D.set_strata(m["MAP"])
	Shell3D.set_shells(m["FRONT"], m["MAP"])
	Shell3D.rock_rects = Cave3D.rock_rects(m.get("CAVES", []))
	Shell3D.cave_cells = Caveskin3D.cells(m["MAP"], m.get("CAVES", []))
	Rockskin3D.prepare(m["MAP"], m["FRONT"], m.get("DIG_ZONES", []), m.get("COLLAPSE", []))

## Pole modułu w świecie (m): kolumna i rząd (`Rockskin3D.tier`) z nazwy węzła.
static func field(mi: Node3D) -> Rect2:
	var n := int(String(mi.name).get_slice("_", 3))
	var span := Rockskin3D.tier_span(n)
	return Rect2(mi.position.x, mi.position.y - Rockskin3D.tier(n).y + span.x, Rockskin3D.MOD, span.y - span.x)

## (3) zasięg obszaru: każdy tunel z `FRONT` ma skałę z modeli, a w szybach i pomieszczeniach nad nim nie zostaje płaska skała obok modeli —
## obszar kończy się na murze, w gruncie pod powierzchnią albo na drugim obszarze. Za strefą wydobycia obok tunelu skała biegnie dalej,
## a jej stopa leży na dnie strefy albo niżej. Kolejność wpisów na liście nic nie zmienia.
func _check_reach(id: String, rows: Array, front: Array, areas: Array) -> void:
	for e: Dictionary in front:
		if String(e.get("set", "")) in ["mine", "tunnel"]:
			_check(bool(e.get("skin", false)), "%s: tunel %d–%d bez skały z modeli" % [id, e["c0"], e["c1"]])
	var all := {}
	for a: Dictionary in areas:
		for k: Vector2i in a["cells"]:
			_check(not all.has(k), "%s: komórka %s w dwóch obszarach" % [id, k])
			all[k] = true
	for a: Dictionary in areas:
		for k: Vector2i in a["cells"]:
			_check(k.y < int(a["r1"]) - 1 or not all.has(k + Vector2i.DOWN) or Rockskin3D.in_zone(k.x, k.y + 1), "%s: stopa skały %s wisi nad otworem w podłodze" % [id, k])
	for k: Vector2i in all:
		for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var n := k + d
			if all.has(n) or not Shell3D.back_wall_at(rows, n.x, n.y) or not Shell3D.back_rock(n.x, n.y):
				continue
			var row := not all.has(n + Vector2i.UP) and not all.has(n + Vector2i.DOWN)      # jeden wiersz skały pod murem zostaje płaski
			_check(row, "%s: płaska skała %s obok skały z modeli" % [id, n])
	var backed := 0
	for z in Rockskin3D.digs:
		var open: Array = []                                   # komórki strefy, w których gracz może odsłonić ścianę tła
		for c in range(z.position.x, z.end.x):
			for r in range(z.position.y, z.end.y):
				if not Level3D.is_solid_ch(Level3D._ch(rows, c, r)):
					open.append(Vector2i(c, r))
		var rock := open.all(func(k: Vector2i) -> bool: return Shell3D.back_rock(k.x, k.y))
		var near := open.any(func(k: Vector2i) -> bool: return Rockskin3D.NEAR4.any(func(d: Vector2i) -> bool: return all.has(k + d) and not z.has_point(k + d)))
		var want := rock and near
		backed += 1 if want else 0
		_check(Rockskin3D.behind_zone(z) == want, "%s: strefa %s — skała z modeli w tle: %s, ma być %s" % [id, z, not want, want])
		for k: Vector2i in open:
			_check(all.has(k) == want, "%s: strefa %s, komórka %s — skała z modeli w tle: %s, ma być %s" % [id, z, k, not want, want])
		for a: Dictionary in areas:
			_check(not want or not Rockskin3D.inside(a, z.position.x, z.position.y) or int(a["r1"]) >= z.end.y, "%s: skała za strefą %s stoi nad jej dnem" % [id, z])
	print("%s: stref wydobycia ze skałą z modeli w tle %d z %d" % [id, backed, Rockskin3D.digs.size()])
	var mixed := front.duplicate()
	mixed.reverse()
	_check(str(Rockskin3D.areas(mixed, rows)) == str(areas), "%s: obszary zależą od kolejności wpisów FRONT" % id)

## (3) `prepare` liczy obszary raz: druga budowa z tych samych danych (wersja „po zawale”, powrót na mapę) dostaje gotowy plan, a po zmianie
## siatki — także w tej samej tablicy — powstaje nowy.
func _check_plan(id: String, consts: Dictionary, areas: Array) -> void:
	var plan := Rockskin3D.plan(consts["FRONT"], consts["MAP"])
	_check(str(plan) == str(areas), "%s: plan inny niż obszary policzone od nowa" % id)
	var copy := consts.duplicate(true)
	setup(copy)
	_check(is_same(Rockskin3D.plan(copy["FRONT"], copy["MAP"]), plan), "%s: obszary liczone drugi raz dla tych samych danych" % id)
	var k: Vector2i = (areas[0]["cells"] as Dictionary).keys()[0]
	var rows: Array = copy["MAP"]
	rows[k.y] = (rows[k.y] as String).substr(0, k.x) + "#" + (rows[k.y] as String).substr(k.x + 1)
	setup(copy)
	_check(not Rockskin3D.all_cells(Rockskin3D.plan(copy["FRONT"], rows)).has(k), "%s: po zasypaniu komórki %s został stary plan" % [id, k])
	setup(consts)

## (7) grunt obok skały i dno lasu za nią.
func _check_ground(id: String, rows: Array, areas: Array, skin: Dictionary) -> void:
	for k: Vector2i in Level3D.skin_rock:
		_check(Level3D._ch(rows, k.x, k.y) == "#" and Shell3D.rock_at(k.x, k.y), "%s: łata skały %s nie jest kaflem gruntu" % [id, k])
	var alone := {}                                        # kafle gruntu, które dotykają skały: ich grupa musi być większa niż PATCH_MAX
	for a: Dictionary in areas:
		for k: Vector2i in a["cells"]:
			for d: Vector2i in Rockskin3D.NEAR4:
				if Rockskin3D._ground(rows, k + d):
					alone[k + d] = true
	for k: Vector2i in alone:
		var group := {k: true}
		var todo: Array[Vector2i] = [k]
		while not todo.is_empty() and group.size() <= Rockskin3D.PATCH_MAX:
			var q: Vector2i = todo.pop_back()
			for d: Vector2i in Rockskin3D.NEAR4:
				if not group.has(q + d) and Rockskin3D._ground(rows, q + d):
					group[q + d] = true
					todo.append(q + d)
		_check(group.size() > Rockskin3D.PATCH_MAX, "%s: łata gruntu %s (%d kafli) obok skały z modeli" % [id, k, group.size()])
	Level3D.set_skin(skin)
	var root := Node3D.new()
	Forest3D.build_forest_floor(root, rows)
	var floor_mi := root.get_node_or_null("ForestFloor") as MeshInstance3D
	_check(floor_mi != null, "%s: brak dna lasu" % id)
	var bad := 0
	var what := ""
	if floor_mi != null:
		var arr := floor_mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in range(0, idx.size(), 3):
			var p := v[idx[t]]
			var q := v[idx[t + 1]]
			var s := v[idx[t + 2]]
			if maxf(p.z, maxf(q.z, s.z)) < FLOOR_BACK:
				continue
			for i in 13:                                       # punkty trójkąta co ok. 0,3 m na stromej skarpie szybu
				for j in 13 - i:
					var w := p + (q - p) * (float(i) / 12.0) + (s - p) * (float(j) / 12.0)
					# za szybem pod gołym niebem dno leży 3 cm pod linią gruntu, na której kończy się skała — to nie jest szczelina
					if w.z > FLOOR_BACK and skin.has(Vector2i(floori(w.x / T), floori(-(w.y + 0.04) / T))):
						bad += 1
						what = str(w.snapped(Vector3.ONE * 0.01))
	_check(bad == 0, "%s: dno lasu wchodzi w skałę z modeli (%d punktów, np. %s)" % [id, bad, what])
	root.free()
	print("%s: łat gruntu zamienionych w skałę %d kafli" % [id, Level3D.skin_rock.size()])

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

## Punkty brył wnęk (`Niches3D.build`, co ok. 0,3 m) poza otworami: ramę widać zawsze, a reszta ma leżeć za ścianą.
func _niche_points(rows: Array, niches: Array) -> PackedVector3Array:
	var open: Array[Rect2] = []
	for n: Dictionary in niches:
		var w := float(int(n["c1"]) - int(n["c0"]) + 1) * T
		var h := float(int(n["r1"]) - int(n["r0"]) + 1) * T
		open.append(Rect2(float(int(n["c0"])) * T, -float(int(n["r1"]) + 1) * T, w, h).grow(0.1))      # parapet wystaje 7 cm
	var out := PackedVector3Array()
	var root := Node3D.new()
	Niches3D.build(root, rows, niches, 0)
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var p := n as Node
		while p != root:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var f := (n as MeshInstance3D).mesh.get_faces()
		for t in range(0, f.size(), 3):
			var a := xf * f[t]
			var b := xf * f[t + 1]
			var c := xf * f[t + 2]
			if maxf(a.z, maxf(b.z, c.z)) < Rockskin3D.Z_OFS + Rockskin3D.Z_REF - RELIEF_DOWN:
				continue                                       # za najgłębszą szczeliną skały
			for i in 13:
				for j in 13 - i:
					var w := a + (b - a) * (float(i) / 12.0) + (c - a) * (float(j) / 12.0)
					if not open.any(func(q: Rect2) -> bool: return q.has_point(Vector2(w.x, w.y))):
						out.append(w)
	root.free()
	return out

## Wartość mapy pasa w punkcie (m) z filtrem dwuliniowym, jak w shaderze.
func _map_at(img: Image, a: Dictionary, at: Vector2) -> Color:
	var u := (at.x / T - float(int(a["c0"]) - Rockskin3D.PAD)) * float(Rockskin3D.RES) - 0.5
	var v := (-at.y / T - float(int(a["r0"]))) * float(Rockskin3D.RES) - 0.5
	var x0 := clampi(floori(u), 0, img.get_width() - 1)
	var y0 := clampi(floori(v), 0, img.get_height() - 1)
	var x1 := mini(x0 + 1, img.get_width() - 1)
	var y1 := mini(y0 + 1, img.get_height() - 1)
	var fx := clampf(u - float(x0), 0.0, 1.0)
	return img.get_pixel(x0, y0).lerp(img.get_pixel(x1, y0), fx).lerp(img.get_pixel(x0, y1).lerp(img.get_pixel(x1, y1), fx), clampf(v - float(y0), 0.0, 1.0))

## (4) mapa obszaru `j`. `solid` — punkty brył wnęk poza otworami (`_niche_points`), `maps` — mapy wszystkich obszarów.
func _check_area(id: String, rows: Array, areas: Array, j: int, crates: Dictionary, niches: Array, solid: PackedVector3Array, rock: Dictionary, maps: Array[Image]) -> void:
	var a: Dictionary = areas[j]
	var img := maps[j]
	var cut := Rockskin3D.holes(a, niches)
	var paint := Rockskin3D.signs()
	var res := Rockskin3D.RES
	var c0 := int(a["c0"]) - Rockskin3D.PAD
	var r0 := int(a["r0"])
	_check(img.get_width() == (int(a["c1"]) - int(a["c0"]) + 1 + 2 * Rockskin3D.PAD) * res and img.get_height() == (int(a["r1"]) - r0) * res, "%s: rozmiar mapy pasa %s" % [id, img.get_size()])
	var full := 0
	var bad := {}                                          # opis → [ile tekseli, pierwszy przykład]
	for w in solid:
		if Rockskin3D.inside(a, floori(w.x / T), floori(-w.y / T)):
			var m := _map_at(img, a, Vector2(w.x, w.y))
			if w.z > m.r - m.g * RELIEF_DOWN:
				_count(bad, "bryła wnęki wystaje przed skałę poza otworem", "punkt %s, skała %.2f, relief %.2f" % [w.snapped(Vector3.ONE * 0.01), m.r, m.g])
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
			if kind == 2 and _to_inside(rows, a, crates, c, r, at) < 0.3 and p.r < Rockskin3D.Z_OPEN - Rockskin3D.OPEN_DROP:
				_count(bad, "tuż za końcem pasa skała spada uskokiem", what)
			if kind == 2 and _to_inside(rows, a, crates, c, r, at) > Rockskin3D.OPEN_OUT + Rockskin3D.OPEN_WOB and p.r + p.g * RELIEF_UP > PLATE_FACE:
				_count(bad, "za końcem pasa skała nie chowa się za płyty", what)
			if kind == 2 and rock.has(Vector2i(c, r)):
				var out := _to_inside(rows, a, crates, c, r, at)
				if out > Rockskin3D.OPEN_OUT + Rockskin3D.MEET_WOB and p.g > 0.01:
					_count(bad, "na styku dwóch obszarów stopa skały wisi nad podłogą sąsiada", what)
				if out > T - 0.2 and p.b < 0.001:                  # przy stropie i bokach obie skały dochodzą do tej samej głębokości
					var b := areas.find_custom(func(o: Dictionary) -> bool: return Rockskin3D.inside(o, c, r))
					var m := _map_at(maps[b], areas[b], at)
					if p.r > m.r - m.g * RELIEF_DOWN:
						_count(bad, "na styku dwóch obszarów skała urywa się, zanim zejdzie za sąsiednią", what + ", sąsiednia %.2f, relief %.2f" % [m.r, m.g])
			if p.g > Rockskin3D.RELIEF_SIGN + 0.01 and paint.any(func(q: Rect2) -> bool: return q.has_point(at)):
				_count(bad, "pełny relief pod napisem", what)
			for q in cut:
				if Rockskin3D._dist(at, q) < 0.05 and kind == 0 and (p.r > PLATE_FACE - 0.1 or p.r < PLATE_BACK or p.g > 0.35):
					_count(bad, "przy ramie wnęki skała przed licem ramy albo za jej tyłem", what)
	var floor_tops := Forest3D._skin_tops(rows)
	for c: int in a["tops"]:                               # górny brzeg skały w każdej kolumnie (kanał A)
		var top := int(a["tops"][c])
		var k := Vector2i(c, top - 1)
		var sky := not Level3D.is_solid_ch(Level3D._ch(rows, c, top - 1)) and not Shell3D.back_wall_at(rows, c, top - 1) and not crates.has(k) \
			and not rock.has(k) and not Shell3D.niche_cells.has(k) and not Rockskin3D.in_zone(c, top - 1)
		var lim := img.get_pixel((c - c0) * res, 0).a
		var line := float(r0 - top) * T
		if sky:
			_open += 1
			_check(absf(lim - line) < 0.02, "%s: szyb pod niebem, kolumna %d: skała kończy się %.2f m od linii gruntu" % [id, c, lim - line])
			_check(float(floor_tops[c]) <= -float(top) * T, "%s: szyb pod niebem, kolumna %d: dno lasu %.2f m nad linią gruntu" % [id, c, float(floor_tops[c]) + float(top) * T])
		else:
			_check(lim >= line - 0.02, "%s: kolumna %d: skała ucięta %.2f m pod stropem" % [id, c, line - lim])
	for k: String in bad:
		_check(false, "%s: %s — %d tekseli, np. %s" % [id, k, bad[k][0], bad[k][1]])
	_check(full > 0, "%s: pas %d–%d nigdzie nie ma pełnego reliefu" % [id, a["c0"], a["c1"]])
	print("%s: mapa pasa %d–%d %s, pełny relief na %d%% pola" % [id, a["c0"], a["c1"], img.get_size(), 100 * full / (img.get_width() * img.get_height())])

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
