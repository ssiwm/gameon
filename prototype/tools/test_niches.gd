extends SceneTree
## Test wnęk w tylnej ścianie wnętrz (`scripts/niches3d.gd`, `DEPTH_PLAN.md`) na wszystkich mapach z scripts/maps:
## (1) dane: otwór leży na samym tle `b` z podłogą pod spodem (okno i kratka z N4: z murem tła pod spodem; przypadki na sztucznej mapie) (bez okien, lamp, stempli, zawału i znaczników), poza strefami wydobycia,
## (2) światło: tylko na warstwę wnęk (`LAYER_NICHE`), bez cienia i bez mgły wolumetrycznej, zasięg kończy się przed ścianą tła; na LOW świateł nie ma,
##     a od MEDIUM ma je każda wnęka z „lit” i żadna bez (wszystkie rodzaje z `Niches3D.KINDS`),
## (3) bryła wnęki jest na warstwie świata i wnęk (oświetlają ją światła mapy i wnęki),
## (4) płyty ściany tła: w otworze ich nie ma, poza nim są te same co bez wnęki,
## (5) las: żadne drzewo nie stoi w korytarzu wnęki (z zapasem `TREE_MARGIN`),
## (6) jaskinie (`scripts/cave3d.gd`, stała `CAVES`): bryła w warstwie świata z cieniem, materiał skały z drugą skalą tekstury (jak płyta), nie wychodzi przed tło gry, obrys lasu obejmuje wychodnię, prostokąty skały w mapie, wnętrze zasłonięte od nieba (AO z alfy koloru) przy pełnym niebie wierzchu, skalne dno nad gruntem;
##     zbocza i ościeża z modeli (`Crag3D`; same modele sprawdza `test_crag.gd`): węzły przy końcach płyty, za tłem gry, w obrysie lasu, z cieniem;
##     siatki z pamięci i z zadania w tle.
##     Wnętrze jaskini i wnęka `b` w płycie ze skały z modeli (`caveskin3d.gd`): węzły każdego pasa, pudła widoczności obejmują odkształcone
##     moduły, filary najdalej do ok. z = −6, nic w pasie gry, ten sam moduł nie wraca w jednym kadrze, tylna ściana ciemna, a promienie
##     z kamery przez wylot i wnękę trafiają w przód skały (bez dziur na stykach pasów); `--norockskin`: płaskie wnętrze, też bez dziur.
## (7) rama otworu (1.7.938): pas między brzegiem skały z modeli a światłem otworu zamyka lico ramy — w sztolni drewniane odrzwia, w pozostałych
##     beton — bez odprysków w świetle otworu, w sztolni ciężkie odrzwia przy wylocie bez drugich tuż za nimi.
## godot --headless --path prototype -s tools/test_niches.gd      → ma wypisać PASS
const Level3D := preload("res://scripts/level3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const Cave3D := preload("res://scripts/cave3d.gd")
const Caveskin3D := preload("res://scripts/caveskin3d.gd")
const Crag3D := preload("res://scripts/crag3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const Plaster3D := preload("res://scripts/plaster3d.gd")
const RockskinTest := preload("res://tools/test_rockskin.gd")
const T := Level3D.T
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
	var dir := DirAccess.open("res://scripts/maps")
	var names: Array = []
	for f in dir.get_files():
		if f.ends_with(".gd"):
			names.append(f)
	names.sort()
	var total := 0
	var caves := 0
	for f in names:
		var consts := (load("res://scripts/maps/" + f) as GDScript).get_script_constant_map()
		caves += _check_caves(f.get_basename(), consts.get("MAP", []), consts.get("CAVES", []))
		var entries: Array = consts.get("NICHES", [])
		if entries.is_empty():
			continue
		total += entries.size()
		_check_map(f.get_basename(), consts.get("MAP", []), entries, consts.get("DIG_ZONES", []))
	_check(total > 0, "żadna mapa nie ma wnęki (pilot na z1_m2)")
	_check(caves > 0, "żadna mapa nie ma jaskini (pilot na z1_m1)")
	_check_wall_kinds()
	for f in names:                                            # (7) osobno: `setup` ustawia skałę z modeli całej mapy
		_check_frames(f.get_basename())
	Level3D.set_skin({})
	Shell3D.set_niches({}, [])
	Shell3D.set_shells([], [])
	Rockskin3D.set_zones([], [])
	print("wnęk: %d" % total)
	print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true

## Rodzaje ścienne (N4) na sztucznej mapie: okno i kratka wiszą w murze tła (pod spodem `b`, nie podłoga), kratka mieści się w jednym kaflu,
## okno potrzebuje wokół muru albo litego kafla (pokój za nim jest większy od otworu; powietrze i kładka odpadają), a zwykła wnęka
## dalej wymaga podłogi i otworu 2 × 2.
func _check_wall_kinds() -> void:
	var rows := ["##########", "#bbbbbbbb#", "#bbbbbbbb#", "#bbbbbbbb#", "#bbbbbbbb#", "#bbbbbbbb#", "##########"]
	var ok := func(e: Dictionary) -> bool: return Niches3D.validate(rows, [e]).is_empty()
	_check(ok.call({"kind": "window", "c0": 3, "c1": 5, "r0": 2, "r1": 3, "lit": "tube"}), "N4: okno w murze tła odrzucone")
	_check(not ok.call({"kind": "window", "c0": 3, "c1": 5, "r0": 4, "r1": 5, "lit": "tube"}), "N4: okno nad podłogą przyjęte (to rodzaj ścienny)")
	_check(ok.call({"kind": "window", "c0": 1, "c1": 3, "r0": 1, "r1": 2, "lit": "tube"}), "N4: okno pod stropem i przy skale odrzucone (lity kafel zasłania pokój)")
	var open := rows.duplicate()
	open[1] = ".bbbbbbbb#"
	open[2] = ".bbbbbbbb#"
	open[3] = ".bbbbbbbb#"
	_check(not Niches3D.validate(open, [{"kind": "window", "c0": 1, "c1": 3, "r0": 2, "r1": 3, "lit": "tube"}]).is_empty(), "N4: okno przy otwartym powietrzu przyjęte (pokój wyjdzie zza muru)")
	var deck := rows.duplicate()
	deck[1] = "#b====bbb#"
	_check(not Niches3D.validate(deck, [{"kind": "window", "c0": 3, "c1": 5, "r0": 2, "r1": 3, "lit": "tube"}]).is_empty(), "N4: okno pod kładką przyjęte")
	_check(not ok.call({"kind": "window", "c0": 3, "c1": 5, "r0": 2, "r1": 2, "lit": "tube"}), "N4: okno niższe niż 2 kafle przyjęte")
	_check(ok.call({"kind": "vent", "c0": 4, "c1": 4, "r0": 2, "r1": 2, "lit": "lamp"}), "N4: kratka w jednym kaflu odrzucona")
	_check(not ok.call({"kind": "vent", "c0": 4, "c1": 4, "r0": 2, "r1": 2, "lit": "bulb"}), "N4: kratka ze światłem „bulb” przyjęta")
	_check(not ok.call({"kind": "doorway", "c0": 3, "c1": 5, "r0": 2, "r1": 3, "lit": "bulb"}), "N4: zaplecze bez podłogi przyjęte")
	_check(ok.call({"kind": "doorway", "c0": 3, "c1": 5, "r0": 4, "r1": 5, "lit": "bulb"}), "N4: zaplecze na podłodze odrzucone")

func _check_map(id: String, rows: Array, entries: Array, dig: Array) -> void:
	for e in Niches3D.validate(rows, entries, dig):
		_check(false, "%s: %s" % [id, e])
	var cells := Niches3D.cells(entries)
	var holes := Niches3D.forest_holes(entries)
	# (2), (3) światła i warstwy na HIGH i na LOW
	for q in [2, 0]:
		var root := Node3D.new()
		Niches3D.build(root, rows, entries, q)
		var lights := root.find_children("*", "Light3D", true, false)
		if q == 0:
			_check(lights.is_empty(), "%s: na LOW są światła wnęk (%d)" % [id, lights.size()])
		else:
			for i in entries.size():
				var lit := String((entries[i] as Dictionary).get("lit", ""))
				var nl := root.get_node("Niche%d" % i).find_children("*", "Light3D", true, false).size()
				_check((nl > 0) == (lit != ""), "%s: wnęka %d (%s, światło „%s”) ma %d świateł" % [id, i, (entries[i] as Dictionary).get("kind", ""), lit, nl])
		for l in lights:
			var o := l as OmniLight3D
			_check(o != null, "%s: światło wnęki inne niż OmniLight3D" % id)
			if o == null:
				continue
			_check(o.light_cull_mask == Niches3D.LAYER_NICHE, "%s: maska światła %d zamiast samej warstwy wnęk" % [id, o.light_cull_mask])
			_check(not o.shadow_enabled, "%s: światło wnęki rzuca cień (decyzja 3: dopiero po pomiarze)" % id)
			_check(is_zero_approx(o.light_volumetric_fog_energy), "%s: światło wnęki świeci w mgle wolumetrycznej" % id)
			var reach := o.position.z + o.omni_range
			_check(reach <= Niches3D.WALL_Z - Niches3D.LIGHT_EDGE + 0.001, "%s: światło sięga z = %.2f, przed ścianę tła (%.2f)" % [id, reach, Niches3D.WALL_Z])
		for g in root.find_children("*", "GeometryInstance3D", true, false):
			var layers := (g as VisualInstance3D).layers
			_check(layers & 1 != 0 and layers & Niches3D.LAYER_NICHE != 0, "%s: %s na warstwach %d (ma być świat + wnęki)" % [id, g.name, layers])
		root.free()
	# (4) płyty ściany tła z wnęką i bez niej (ta sama funkcja, której używa `build_level`)
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	Shell3D.set_niches({}, [])
	var plain := {}
	for r in nrows:
		for c in cols:
			if Shell3D.back_wall_at(rows, c, r):
				plain[Vector2i(c, r)] = true
	Shell3D.set_niches(cells, holes)
	var cut := 0
	var missing := 0
	for r in nrows:
		for c in cols:
			var k := Vector2i(c, r)
			var has := Shell3D.back_wall_at(rows, c, r)
			if has:
				cut += 1
			if cells.has(k):
				_check(not has, "%s: płyta ściany tła w otworze wnęki %s" % [id, k])
				_check(plain.has(k), "%s: otwór %s leży tam, gdzie nie było ściany tła" % [id, k])
			elif plain.has(k) != has:
				missing += 1
	_check(missing == 0, "%s: poza otworem zmieniło się %d płyt ściany" % [id, missing])
	# (5) las bez drzew w korytarzu (podstawy drzew z `forest_probe`; bez wnęki ile drzew stałoby w środku — dla porządku)
	Forest3D.forest_probe = true
	Shell3D.set_niches({}, [])
	var fr := Node3D.new()
	Forest3D.build_forest(fr, rows)
	fr.free()
	var before := 0                                  # każde drzewo raz — korytarze sąsiednich wnęk z zapasem `TREE_MARGIN` nachodzą na siebie
	for o in Forest3D.forest_origins:
		for h in holes:
			if o.x >= float(h[0]) and o.x <= float(h[1]) and o.z <= float(h[2]) and o.z >= float(h[3]):
				before += 1
				break
	var all_before := Forest3D.forest_origins.size()
	Shell3D.set_niches(cells, holes)
	fr = Node3D.new()
	Forest3D.build_forest(fr, rows)
	fr.free()
	var inside := 0
	for o in Forest3D.forest_origins:
		if Forest3D.in_niche_hole(o.x, o.z):
			inside += 1
	_check(inside == 0, "%s: %d drzew w korytarzu wnęki" % [id, inside])
	_check(Forest3D.forest_origins.size() == all_before - before, "%s: filtr wnęk zmienił las poza korytarzem (%d → %d, w korytarzu %d)" % [id, all_before, Forest3D.forest_origins.size(), before])
	Forest3D.forest_probe = false
	Shell3D.set_niches({}, [])
	print("%s: wnęk %d, kafli otworów %d, płyt ściany %d → %d, drzew w korytarzu bez filtra %d (las %d)" % [id, entries.size(), cells.size(), plain.size(), cut, before, all_before])

## Jaskinia: bryła z `Cave3D.build` w warstwie świata, rzuca cień, cała za tłem gry (z ≤ −DEPTH_BACK), w poziomie w obrysie lasu,
## dół zboczy przy gruncie wpisu; prostokąt skały leży na mapie i jest w nim lity kafel.
func _check_caves(id: String, rows: Array, caves: Array) -> int:
	if caves.is_empty():
		return 0
	var rm := RockMat3D.rock_material() as ShaderMaterial          # kafel 2,5 m na nawisie 57 m robił kratkę plam: druga skala tekstury w shaderze
	_check(rm != null and rm.get_shader_parameter("alb") != null and rm.shader != null and "scale_b" in rm.shader.code, "%s: materiał skały bez drugiej skali tekstury" % id)
	var root := Node3D.new()
	_check(Cave3D.build(root, caves, rows) == caves.size(), "%s: zbudowano inną liczbę jaskiń niż w CAVES" % id)
	var holes := Cave3D.forest_holes(caves)
	var rects := Cave3D.rock_rects(caves)
	for i in caves.size():
		var mi := root.get_node_or_null("Cave%d" % i) as MeshInstance3D
		_check(mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0, "%s: jaskinia %d bez bryły" % [id, i])
		if mi == null or mi.mesh == null:
			continue
		var yg := -float((caves[i] as Dictionary)["floor"]) * Level3D.T
		for part: MeshInstance3D in [mi]:
			var pn := String(part.name)
			_check(part.layers == 1, "%s: %s na warstwach %d (ma być sam świat)" % [id, pn, part.layers])
			_check(part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: %s nie rzuca cienia" % [id, pn])
			_check(part.material_override == RockMat3D.rock_material(), "%s: %s ma inny materiał niż płyta skały" % [id, pn])
			var bb := part.mesh.get_aabb()
			_check(bb.end.z <= -Level3D.DEPTH_BACK + 0.001, "%s: %s wychodzi przed tło gry (z = %.2f)" % [id, pn, bb.end.z])
			var h: Array = holes[i]
			_check(bb.position.x >= float(h[0]) and bb.end.x <= float(h[1]), "%s: %s poza obrysem lasu w x (%.1f–%.1f)" % [id, pn, bb.position.x, bb.end.x])
			_check(bb.position.y >= yg - Cave3D.SINK - Cave3D.AMP - 0.5, "%s: dół %s na y = %.2f, grunt %.2f" % [id, pn, bb.position.y, yg])
		var crag: Array = (caves[i] as Dictionary).get("crag", [])
		_check(crag.size() == 2, "%s: jaskinia %d bez zboczy z modeli („crag”)" % [id, i])
		for s in crag.size():
			var edge := float(Cave3D._bounds(caves[i])["x0" if s == 0 else "x1"])
			var parts := _crag_nodes(root, crag[s])
			_check(parts.size() == Crag3D.keys(crag[s]).size() and parts.size() > 0, "%s: jaskinia %d — zbocze %s ma %d węzłów" % [id, i, crag[s], parts.size()])
			for part in parts:
				var bb := part.transform * part.mesh.get_aabb()
				var h: Array = holes[i]
				_check(part.position.is_equal_approx(Vector3(edge, yg, 0.0)), "%s: %s stoi w %s, koniec płyty w x = %.2f" % [id, part.name, part.position, edge])
				_check(part.layers == 1 and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED, "%s: %s — warstwy %d, cień %d" % [id, part.name, part.layers, part.cast_shadow])
				_check(bb.end.z <= -Level3D.DEPTH_BACK + 0.001, "%s: %s wychodzi przed tło gry (z = %.2f)" % [id, part.name, bb.end.z])
				_check(bb.position.x >= float(h[0]) and bb.end.x <= float(h[1]) and bb.position.z >= float(h[3]), "%s: %s poza obrysem lasu (x %.1f–%.1f, z od %.1f)" % [id, part.name, bb.position.x, bb.end.x, bb.position.z])
		# skalne dno nad gruntem, z zewnątrz pełne niebo (alfa koloru → AO shadera); wnętrze: `_check_caveskin`
		var occ_out := 1.0
		var floor_low := INF
		var zd := -Level3D.DEPTH_BACK - float((caves[i] as Dictionary).get("d", Cave3D.DEPTH))
		var x0 := float((caves[i] as Dictionary)["c0"]) * Level3D.T + Cave3D.SIDE_W
		var x1 := float(int((caves[i] as Dictionary)["c1"]) + 1) * Level3D.T - Cave3D.SIDE_W
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for vi in vs.size():
				var v := vs[vi]
				var a := cs[vi].a
				if v.y > -float((caves[i] as Dictionary)["r0"]) * Level3D.T - 0.01:
					occ_out = minf(occ_out, a)
				if ns[vi].y > 0.7 and v.z < -Level3D.DEPTH_BACK - 1.0 and v.z > zd + 1.0 and v.x > x0 and v.x < x1 and v.y < yg + 1.0:
					floor_low = minf(floor_low, v.y)
		_check(occ_out > 0.99, "%s: wierzch jaskini %d przyciemniony jak wnętrze (AO %.2f)" % [id, i, occ_out])
		_check(floor_low > yg, "%s: dno jaskini %d pod gruntem (y = %.2f, grunt %.2f) — las przebija plamami" % [id, i, floor_low, yg])
		var r: Array = rects[i]
		var solid := 0
		for row in range(int(r[1]), int(r[3]) + 1):
			_check(row < rows.size() and int(r[2]) < String(rows[row]).length(), "%s: prostokąt skały %d poza mapą" % [id, i])
			if row < rows.size():
				for c in range(int(r[0]), mini(int(r[2]) + 1, String(rows[row]).length())):
					solid += 1 if String(rows[row])[c] == "#" else 0
		_check(solid > 0, "%s: w prostokącie skały %d nie ma litego kafla" % [id, i])
	_check_caveskin(id, rows, caves, root)
	_check_cache(id, rows, root, caves)
	root.free()
	return caves.size()

## Trójkąty modułu `m` pasa `sf` (`Caveskin3D.plan`) w świecie, po trzy wierzchołki, z najdalszego poziomu uproszczenia, odkształcone jak w shaderze.
static func skin_tris(sf: Dictionary, m: Dictionary, lods: Dictionary) -> PackedVector3Array:
	var key: String = m["key"]
	if not lods.has(key):
		var im := ImporterMesh.from_mesh(Rockskin3D.module_mesh(key))
		lods[key] = [im.get_surface_arrays(0)[Mesh.ARRAY_VERTEX], im.get_surface_lod_indices(0, im.get_surface_lod_count(0) - 1)]
	var v: PackedVector3Array = lods[key][0]
	var ofs: Vector2 = m["at"]
	var done := {}
	var out := PackedVector3Array()
	for i: int in lods[key][1]:
		if not done.has(i):
			done[i] = Caveskin3D.at(sf, v[i].x + ofs.x, v[i].y + ofs.y, v[i].z - Rockskin3D.Z_REF)
		out.append(done[i])
	return out

## Punkty siatki `n` (co `step` m od `o`) na płaszczyźnie z = `z`, które z oka `eye` zasłania trójkąt z `tris` zwrócony przodem: dopisane do `hit`.
static func ray_cover(tris: PackedVector3Array, eye: Vector3, z: float, o: Vector2, n: Vector2i, step: float, hit: PackedByteArray) -> void:
	for t in range(0, tris.size(), 3):
		var q := [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]
		for k in 3:
			var p := tris[t + k]
			var f := (z - eye.z) / (p.z - eye.z)
			q[k] = (Vector2(eye.x + (p.x - eye.x) * f, eye.y + (p.y - eye.y) * f) - o) / step
		var a: Vector2 = q[0]
		var ab: Vector2 = q[1] - a
		var ac: Vector2 = q[2] - a
		var area := ab.cross(ac)
		if area >= -1e-9:                                    # przód: zgodnie z ruchem wskazówek zegara, patrząc z kamery
			continue
		var lo := Vector2i(a.min(q[1]).min(q[2]).ceil()).max(Vector2i.ZERO)
		var hi := Vector2i(a.max(q[1]).max(q[2]).floor()).min(n - Vector2i.ONE)
		for j in range(lo.y, hi.y + 1):
			for i in range(lo.x, hi.x + 1):
				var w := Vector2(i, j) - a
				var l1 := w.cross(ac) / area
				var l2 := ab.cross(w) / area
				if l1 >= -0.002 and l2 >= -0.002 and l1 + l2 <= 1.002:
					hit[j * n.x + i] = 1

## Promienie z kamery gry (kilka miejsc wzdłuż jaskini i dwie wysokości) przez cały wylot (wnętrze i ościeża) i przez wnęki `b`: każdy trafia w przód skały.
func _check_rays(what: String, caves: Array, holes: Array[Rect2i], tris: PackedVector3Array) -> void:
	const RAY := 0.15
	for e: Dictionary in caves:
		var b := Cave3D._bounds(e)
		var x0: float = b["x0"]
		var x1: float = b["x1"]
		var o := Vector2(x0, float(b["yg"]))
		var n := Vector2i(ceili((x1 - x0) / RAY), ceili((float(b["yt"]) - o.y) / RAY))
		var seen := 0
		var miss := 0
		for cam: Vector2 in [Vector2(x0 + 2.0, o.y + 4.0), Vector2(lerpf(x0, x1, 0.33), o.y + 9.0), Vector2(lerpf(x0, x1, 0.67), o.y + 4.0), Vector2(x1 - 6.0, o.y + 9.0), Vector2(x1 + 3.0, o.y + 4.0)]:
			var hit := PackedByteArray()
			hit.resize(n.x * n.y)
			ray_cover(tris, Vector3(cam.x, cam.y, 22.4), float(b["zf"]), o, n, RAY, hit)
			for j in n.y:
				for i in n.x:
					var p := o + Vector2(i, j) * RAY
					if absf(p.x - cam.x) > 16.5 or absf(p.y - cam.y) > 9.5:
						continue
					var open := p.y > o.y + 0.4 and p.y < float(b["yb"]) - 0.02 and p.x > x0 + 0.02 and p.x < x1 - 0.02
					for h in holes:
						open = open or Rect2(float(h.position.x) * T, -float(h.end.y) * T, float(h.size.x) * T, float(h.size.y) * T).grow(-0.02).has_point(p)
					if not open:
						continue
					seen += 1
					if hit[j * n.x + i] == 0:
						miss += 1
						if miss <= 3:
							print("  dziura (%.2f, %.2f) z kamery (%.1f, %.1f)" % [p.x, p.y, cam.x, cam.y])
		_check(seen > 5000 and miss == 0, "%s: %d z %d promieni z kamery przelatuje przez skałę wnętrza" % [what, miss, seen])
		print("[CAVE] %s: promieni %d, dziur %d" % [what, seen, miss])

## Wnętrze ze skały z modeli (`Caveskin3D`).
func _check_caveskin(id: String, rows: Array, caves: Array, root: Node3D) -> void:
	var holes := Caveskin3D.niches(rows, caves)
	var lods := {}
	var all := PackedVector3Array()
	_check(Caveskin3D.on() and Cave3D._cache_skin.size() == caves.size(), "%s: wnętrze jaskini bez skały z modeli" % id)
	for i in Cave3D._cache_skin.size():
		var b := Cave3D._bounds(caves[i])
		var tags := {}
		var count := 0
		var far := 0
		for sf: Dictionary in Cave3D._cache_skin[i]:
			var tag: String = sf["tag"]
			tags[tag] = true
			var last := {}                                       # moduł → [s, rząd] poprzedniego użycia
			for m: Dictionary in sf["mods"]:
				var what := "%s: Cave%d%s_%s" % [id, i, tag, m["id"]]
				var mi := root.get_node_or_null("Cave%d%s_%s" % [i, tag, m["id"]]) as MeshInstance3D
				_check(mi != null and mi.mesh == Rockskin3D.module_mesh(m["key"]) and mi.layers == 1 and mi.get_instance_shader_parameter("ofs") == m["at"], what + ": brak węzła albo zły moduł")
				if mi == null:
					continue
				count += 1
				_check(mi.lod_bias < Rockskin3D.LOD + 0.001 and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, what + ": poziom uproszczenia %.3f albo brak cienia" % mi.lod_bias)
				if last.has(m["key"]):
					_check((m["at"] as Vector2).x - float(last[m["key"]]) > 29.0, what + ": ten sam moduł drugi raz w jednym kadrze")
				last[m["key"]] = (m["at"] as Vector2).x
				var tr := skin_tris(sf, m, lods)
				far += tr.size() / 3
				all.append_array(tr)
				var box := mi.custom_aabb.grow(0.01)
				var out := 0
				var top_z := -INF
				for p in tr:
					out += 0 if box.has_point(p) else 1
					top_z = maxf(top_z, p.z)
				_check(out == 0, what + ": %d wierzchołków poza pudłem widoczności (moduł znikałby w kadrze)" % out)
				var lim: float = {"Wall": float(b["zf"]) - Caveskin3D.MOUTH + 0.01, "Roof": Caveskin3D.FRONT_Z + 0.06, "Floor": -1.2}.get(tag, Caveskin3D.NICHE_MAX + 0.01)
				_check(top_z <= lim, what + ": wychodzi do z = %.2f (najdalej %.2f)" % [top_z, lim])
				if tag == "Floor":
					_check(tr.count(Vector3.ZERO) == 0, what + ": wierzchołek w zerze")
		_check(tags.has("Wall") and tags.has("Roof") and tags.has("Floor") and tags.has("Niche0") == not holes.is_empty(), "%s: jaskinia %d — pasy %s" % [id, i, tags.keys()])
		# tylna ściana: rzeźba od wykrotów do filarów, filary nie bliżej niż ok. −6, zasłonięcie nieba
		var wall: Dictionary = Cave3D._cache_skin[i][0]
		var clip: Vector4 = wall["clip"]
		var near := -INF
		var deep := INF
		var sky := 0.0
		var dark := INF
		var n := 0
		var s := 12.0
		while s < clip.y - 12.0:
			for v: float in [1.0, 2.5, 4.0, 5.5, 7.0, 8.5]:
				var p := Caveskin3D.at(wall, s, v, 0.0)
				near = maxf(near, p.z)
				deep = minf(deep, p.z)
				var k := Caveskin3D.sample(wall, s, v).b
				sky += k
				dark = minf(dark, k)
				n += 1
			s += 0.4
		_check(near < -6.0 and near > -7.2 and deep < -8.9, "%s: jaskinia %d — tylna ściana od z = %.2f do %.2f (filary do ok. −6, wykroty za −8,9)" % [id, i, deep, near])
		_check(sky / float(n) < 0.6, "%s: tylna ściana jaskini %d niezasłonięta od nieba (AO %.2f) — wnętrze jasne jak zbocze" % [id, i, sky / float(n)])
		var fl: Dictionary = Cave3D._cache_skin[i][2]
		var low := INF
		s = 6.0
		while s < (fl["clip"] as Vector4).y - 6.0:
			for v: float in [2.4, 3.5, 5.0, 6.5]:
				low = minf(low, Caveskin3D.at(fl, s, v, Caveskin3D.REL.x).y)
			s += 0.4
		_check(low > float(b["yg"]), "%s: dno jaskini %d pod gruntem lasu (y = %.2f, grunt %.2f) — las przebija plamami" % [id, i, low, b["yg"]])
		_check(count <= 70 and far <= 70000, "%s: jaskinia %d — %d modułów i %d trójkątów najdalszego poziomu (budżet 70 i 70 000)" % [id, i, count, far])
		print("[CAVE] %s: jaskinia %d — skała z modeli: modułów %d, najdalszy poziom %d tys. trójkątów, ściana z %.2f…%.2f, AO śr. %.2f (min %.2f), dno %.2f m nad gruntem" % [
				id, i, count, far / 1000, deep, near, sky / float(n), dark, low - float(b["yg"])])
	for k: Vector2i in Caveskin3D.cells(rows, caves):
		_check(String(rows[k.y])[k.x] == "b" and holes.any(func(h: Rect2i) -> bool: return h.has_point(k)), "%s: kafel %s bez płyty ściany tła poza wnęką" % [id, k])
	for i in caves.size():
		all.append_array(_node_tris(root, i, caves[i]))
	_check_rays("%s: skała z modeli" % id, caves, holes, all)
	# dev `--norockskin`: płaskie wnętrze, bez węzłów skały z modeli i bez dziur; potem znowu skała z modeli (pamięć siatek po zmianie)
	Rockskin3D.off = true
	var flat := Node3D.new()
	Cave3D.build(flat, caves, rows)
	all = PackedVector3Array()
	for i in caves.size():
		_check(flat.get_children().all(func(c: Node) -> bool: return String(c.name).begins_with("Crag_") or String(c.name) == "Cave%d" % i) or caves.size() > 1, "%s: --norockskin — węzły skały z modeli" % id)
		all.append_array(_node_tris(flat, i, caves[i]))
	_check(Caveskin3D.cells(rows, caves).is_empty() and Cave3D._cache_skin.is_empty(), "%s: --norockskin — wnęka bez płyt ściany tła" % id)
	_check_rays("%s: --norockskin" % id, caves, [], all)
	flat.free()
	Rockskin3D.off = false
	var back := Node3D.new()
	Cave3D.build(back, caves, rows)
	_check(back.get_child_count() == root.get_child_count(), "%s: po powrocie do skały z modeli %d węzłów zamiast %d" % [id, back.get_child_count(), root.get_child_count()])
	for c in root.get_children():                              # `root` dostaje siatki z tej samej budowy, co pamięć (sprawdza ją `_check_cache`)
		root.remove_child(c)
		c.free()
	for c in back.get_children():
		back.remove_child(c)
		root.add_child(c)
	back.free()

## Trójkąty bryły jaskini `i` („Cave%d”) i jej zboczy z modeli w świecie.
func _node_tris(root: Node3D, i: int, e: Dictionary) -> PackedVector3Array:
	var out := (root.get_node("Cave%d" % i) as MeshInstance3D).mesh.get_faces()
	for s: String in e.get("crag", []):
		for mi in _crag_nodes(root, s):
			out.append_array(mi.transform * mi.mesh.get_faces())
	return out

## Węzły układu `set_name` z modeli (`Crag3D.build`).
func _crag_nodes(root: Node3D, set_name: String) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in root.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("Crag_" + set_name + "_"):
			out.append(c)
	return out

## Pamięć siatek: budowa z tymi samymi CAVES (restart misji) bierze te same siatki; budowa po `start` (w tle, jak przy wczytywaniu misji) bierze
## siatki z zadania, a wywołana w trakcie liczenia czeka na nie.
func _check_cache(id: String, rows: Array, root: Node3D, caves: Array) -> void:
	var cached := Node3D.new()
	var t0 := Time.get_ticks_usec()
	_check(Cave3D.build(cached, caves, rows) == caves.size(), "%s: budowa z pamięci zwróciła inną liczbę jaskiń" % id)
	var cache_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var reused := cached.get_child_count() == root.get_child_count()
	for c in cached.get_children():
		var orig := root.get_node_or_null(NodePath(String(c.name)))
		reused = reused and orig != null and (c is MultiMeshInstance3D or (orig as MeshInstance3D).mesh == (c as MeshInstance3D).mesh)
	_check(reused, "%s: druga budowa z tymi samymi CAVES nie wzięła siatek z pamięci (restart misji liczy jaskinię od nowa)" % id)
	cached.free()
	Cave3D._cache_key = ""
	t0 = Time.get_ticks_usec()
	Cave3D.start(caves, rows)
	_check(Cave3D._task >= 0, "%s: Cave3D.start nie zleciło siatek jaskini w tle" % id)
	Cave3D.finish()
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	_check(Cave3D._task == -1 and Cave3D._cache_key == Cave3D._key(caves, rows), "%s: siatki jaskini z tła nie trafiły do pamięci (build liczyłby je drugi raz)" % id)
	var bg := {}                                          # siatki z tła: build ma je wziąć, nie liczyć od nowa
	for c: Array in Cave3D._cache:
		bg[c[1]] = true
	var again := Node3D.new()
	Cave3D.build(again, caves, rows)
	_check(range(caves.size()).all(func(i: int) -> bool: return bg.has((again.get_node("Cave%d" % i) as MeshInstance3D).mesh)), "%s: build nie wziął siatek jaskini z tła" % id)
	again.free()
	Cave3D._cache_key = ""                                # … i build w trakcie liczenia w tle (krok „caves” w view3d.gd): czeka na zadanie, nie liczy obok
	Cave3D.start(caves, rows)
	var flight := Node3D.new()
	Cave3D.build(flight, caves, rows)
	_check(Cave3D._task == -1 and Cave3D._cache_key == Cave3D._key(caves, rows), "%s: build nie odebrał zadania z tła (liczyłby jaskinię obok niego)" % id)
	flight.free()
	print("[CAVE] %s: liczenie siatek w tle %.0f ms, budowa z pamięci %.1f ms, węzłów %d" % [id, ms, cache_ms, root.get_child_count()])

## (7) rama otworu (1.7.938) na mapie `id`: pas między brzegiem skały z modeli (`Rockskin3D.holes`, bez skóry — obrys wnęki) a światłem otworu
## zamyka lico ramy — w sztolni drewniane odrzwia, w pozostałych beton (kratka: także metal) — bez odprysków w świetle otworu; w sztolni
## ciężkie odrzwia stoją przy wylocie, a tuż za nimi (dawne pierwsze odrzwia) żadnych — bez podwójnej ramy, a cały prostokąt sztolni poza
## światłem jest zakryty także bez skóry skały (7d). Wnęki pod tynkiem z modeli: tylko (7b).
func _check_frames(id: String) -> void:
	var m := RockskinTest.map_of(id)
	var rows: Array = m["MAP"]
	var niches: Array = m.get("NICHES", [])
	if niches.is_empty():
		return
	RockskinTest.setup(m)
	Plaster3D.prepare(rows)
	var areas := Rockskin3D.areas(m["FRONT"], rows)
	var conc: Material = Niches3D._mats()["conc"]
	var rock := RockMat3D.rock_back_material()
	var band_n := 0
	var chip_n := 0
	for i in niches.size():
		var d: Dictionary = niches[i]
		var kind := String(d["kind"])
		var root := Node3D.new()
		Niches3D.build(root, rows, [d], 0)
		var wall: Material = Niches3D._building_wall(d)
		if wall == null:
			wall = Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone")
		var g: Dictionary = Niches3D._geom(d)
		var tris: Array = []                                       # trójkąty zwrócone do kamery albo od niej: [a, b, c, rodzaj]
		var sets := PackedVector3Array()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var xf := Transform3D.IDENTITY
			var p: Node = mi
			while p != root:
				xf = (p as Node3D).transform * xf
				p = p.get_parent()
			var mat := mi.material_override
			var tag := "timber" if String(mi.name) in ["Sets", "Sleepers"] else ("conc" if mat == conc else ("rock" if mat == rock else ("wall" if mat == wall else "other")))
			var f := mi.mesh.get_faces()
			if String(mi.name) == "Sets":
				sets.append_array(xf * f)
			for t in range(0, f.size(), 3):
				var a := xf * f[t]
				var b := xf * f[t + 1]
				var c := xf * f[t + 2]
				var nrm := (b - a).cross(c - a)
				if maxf(a.z, maxf(b.z, c.z)) < Niches3D.WALL_Z - 0.1 or nrm.length() < 1e-9 or absf(nrm.normalized().z) < 0.5:
					continue
				tris.append([a, b, c, tag])
		root.free()
		var name := "%s: wnęka %d (%s)" % [id, i, kind]
		var light: Rect2 = Niches3D.opening(d, rows.size())
		# (7b) bez odprysków ramy w świetle otworu (okno: bez pasa parapetu; kratka ma oprawę w licu)
		var win := kind == "window"
		var inner := Rect2(light.position + Vector2(0.01, 0.12 if win else 0.01), light.size - Vector2(0.02, 0.14 if win else 0.02))
		var chips := 0
		if kind != "vent":
			for t: Array in tris:
				var cen := ((t[0] as Vector3) + (t[1] as Vector3) + (t[2] as Vector3)) / 3.0
				if String(t[3]) in ["conc", "rock", "wall"] and cen.z > Niches3D.WALL_Z + 0.005 and inner.has_point(Vector2(cen.x, cen.y)):
					chips += 1
		_check(chips == 0, "%s: %d ścian odprysków ramy w świetle otworu" % [name, chips])
		chip_n += chips
		# (7a) pas ramy: lico ramy z właściwego materiału przed licem ściany tła (punkty co 4 cm, poza szwami brył)
		if not Niches3D.plastered(d):
			var x0 := float(int(d["c0"])) * T
			var x1 := float(int(d["c1"]) + 1) * T
			var y_top := -float(int(d["r0"])) * T
			var y_floor := -float(int(d["r1"]) + 1) * T
			var rect := Rect2(x0, y_floor, x1 - x0, y_top - y_floor)
			var outer := rect
			for a: Dictionary in areas:
				var hs := Rockskin3D.holes(a, [d])
				if not hs.is_empty():
					outer = hs[0].intersection(rect)
			outer = outer.grow(-(Building3D.CHAMFER + 0.005))
			var hole := light.grow(Building3D.CHAMFER + 0.005)
			var want := "timber" if kind == "drift" else "conc"
			var face: float = float(g["front"]) - 0.03
			var bad := 0
			var y := outer.position.y + 0.017
			while y < outer.end.y:
				var x := outer.position.x + 0.017
				while x < outer.end.x:
					var q := Vector2(x, y)
					if not hole.has_point(q):
						var top := _front_face(tris, q)
						if top.is_empty() or float(top[0]) < face or (top[1] != want and not (kind == "vent" and top[1] == "other")):
							bad += 1
					x += 0.04
				y += 0.04
			_check(bad == 0, "%s: %d punktów ramy bez lica z %s (skała tła, cegła albo dziura)" % [name, bad, want])
			band_n += bad
		# (7c) sztolnia: ciężkie odrzwia przy wylocie, w głębi bez odrzwi tuż za nimi (podwójna rama); (7d) bez skóry skały (--norockskin)
		# cały prostokąt wnęki poza światłem zakryty — bez ramy pas nad stropem sztolni prześwitywał
		if kind == "drift":
			var holes := 0
			var yy := float(g["y_floor"]) + 0.005
			while yy < float(g["y_top"]):
				var xx := float(g["x0"]) + 0.005
				while xx < float(g["x1"]):
					var q := Vector2(xx, yy)
					if not light.has_point(q) and _front_face(tris, q).is_empty():
						holes += 1
					xx += 0.04
				yy += 0.04
			_check(holes == 0, "%s: %d punktów prześwitu w prostokącie sztolni poza światłem (bez skóry skały)" % [name, holes])
			var mouth := false
			var close := 0
			for v in sets:
				mouth = mouth or v.z >= float(g["front"]) - 0.01
				if absf(v.z - (Niches3D.WALL_Z - 0.35)) < 0.25:
					close += 1
			_check(mouth, "%s: brak odrzwi przy wylocie sztolni" % name)
			_check(close == 0, "%s: odrzwia w głębi tuż za wylotem (%d wierzchołków)" % [name, close])
	print("%s: rama otworów — punktów bez lica %d, ścian odprysków %d" % [id, band_n, chip_n])

## Najbliższy kamery trójkąt nad punktem `q` (x, y): [z, rodzaj] albo [].
func _front_face(tris: Array, q: Vector2) -> Array:
	var best := -INF
	var tag := ""
	for t: Array in tris:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var c: Vector3 = t[2]
		var v0 := Vector2(c.x - a.x, c.y - a.y)
		var v1 := Vector2(b.x - a.x, b.y - a.y)
		var v2 := q - Vector2(a.x, a.y)
		var den := v0.x * v1.y - v1.x * v0.y
		if absf(den) < 1e-12:
			continue
		var u := (v2.x * v1.y - v1.x * v2.y) / den
		var v := (v0.x * v2.y - v2.x * v0.y) / den
		if u < -1e-4 or v < -1e-4 or u + v > 1.0001:
			continue
		var z := a.z + u * (c.z - a.z) + v * (b.z - a.z)
		if z > best:
			best = z
			tag = String(t[3])
	return [] if tag == "" else [best, tag]
