extends SceneTree
## Las w menu (`scripts/menu_forest.gd`) zbudowany headless: teren, ścieżka do drzwi radiostacji, rośliny w naturalnej skali i poza ścieżką,
## słupy z przewodami nad głową, sosny z pełnym igliwiem z cieniem wersji uproszczonej, liczba węzłów rysowania.
##   godot --headless --path prototype -s tools/test_menu_forest.gd

const TREE_SUM := Vector2(484.4, -49249.9)           ## suma (x, z) drzew kadru z ziarna 87

var _bad := 0
var _n := 0
var _f: SubViewport

func _ok(cond: bool, what: String) -> void:
	_n += 1
	if not cond:
		_bad += 1
		print("[MENU] ŹLE: ", what)

func _initialize() -> void:
	root.get_node("Settings").set("quality_idx", 2)
	_f = (load("res://scripts/menu_forest.gd") as GDScript).new()
	root.add_child(_f)
	_run.call_deferred()

func _run() -> void:
	var t0 := Time.get_ticks_msec()
	while int(_f.get("_stage")) <= 5 and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	_ok(int(_f.get("_stage")) > 5, "scena nie zbudowała się w 60 s")
	if int(_f.get("_stage")) > 5:
		_terrain()
		_station()
		_line()
		_plants()
		_trees()
	print("[MENU] %s: %d z %d" % ["PASS" if _bad == 0 else "FAIL", _n - _bad, _n])
	_f.queue_free()
	await process_frame
	await process_frame
	quit(1 if _bad > 0 else 0)

func _terrain() -> void:
	var g := _f.find_child("Ground", true, false) as MeshInstance3D
	_ok(g != null and g.mesh.get_surface_count() == 1, "brak siatki terenu")
	if g == null:
		return
	var a := g.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var down := 0
	for i in nr.size():
		if nr[i].y < 0.3:
			down += 1
	_ok(down == 0, "normalne terenu: %d z %d stromo albo w dół" % [down, nr.size()])
	_ok(v.size() > 15000 and v.size() < 40000, "wierzchołków terenu %d" % v.size())
	for z in [2.0, -10.0, -30.0, -50.0]:                       # wydeptana ścieżka niżej niż jej skraj po obu stronach
		var x: float = _f.trail_x(z)
		var mid: float = _f.ground_y(x, z)
		for s in [-1.0, 1.0]:
			_ok(float(_f.ground_y(x + 0.9 * s, z)) > mid + 0.04, "z %.0f: ścieżka nie jest wgłębiona (strona %.0f)" % [z, s])
	var cam: Vector3 = _f.get("CAM_POS")
	_ok(absf(float(_f.ground_y(cam.x, cam.z))) < 0.35, "kamera: grunt na %.2f m" % float(_f.ground_y(cam.x, cam.z)))

func _station() -> void:
	var h := _f.find_child("Station", true, false) as Node3D
	var m := h.get_node_or_null("hut") as MeshInstance3D
	_ok(m != null and m.mesh != null, "brak modelu budki")
	if m == null:
		return
	var none := 0
	for i in m.mesh.get_surface_count():
		if m.mesh.surface_get_material(i) == null:
			none += 1
	_ok(none == 0, "budka: %d powierzchni bez materiału" % none)
	var door := h.transform * Vector3(1.3, 0.0, 2.95)               # przed stopniem drzwi
	_ok(float(_f.trail_d(door.x, door.z)) < 0.6, "ścieżka kończy się %.2f m od stopnia" % float(_f.trail_d(door.x, door.z)))
	for c in [Vector3(-2.6, 0, -2.1), Vector3(2.6, 0, -2.1), Vector3(-2.6, 0, 2.1), Vector3(2.6, 0, 2.1)]:
		var p: Vector3 = h.transform * c
		var y: float = _f.ground_y(p.x, p.z)
		_ok(y < 0.12 and y > -0.28, "narożnik budki: grunt na %.2f m" % y)

func _line() -> void:
	var poles := _f.find_children("Pole*", "MeshInstance3D", true, false).size()
	_ok(poles == (_f.get("POLES") as Array).size(), "słupów %d" % poles)
	var w := _f.find_child("Wires", true, false) as MeshInstance3D
	_ok(w != null, "brak przewodów")
	if w == null:
		return
	var low := INF
	var v: PackedVector3Array = w.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in v:
		if p.z > -58.0:
			low = minf(low, p.y - float(_f.ground_y(p.x, p.z)))
	_ok(low > 4.5, "przewód %.1f m nad ziemią" % low)

## Wszystko, co stoi, z modeli o nazwie na `prefix`: [model, cień, miejsce, wysokość]. Położenia ze spisu sceny: headless nie trzyma `MultiMesh`.
func _each(prefix: String) -> Array:
	var out: Array = []
	var placed: Dictionary = _f.get("placed")
	for key: Array in placed:
		if String(key[0]).begins_with(prefix):
			for e in placed[key]:
				out.append([key[0], key[1], e[0], e[1]])
	return out

func _plants() -> void:
	var limits := {"fern_": Vector2(0.12, 0.75), "ph_grass": Vector2(0.1, 0.5), "ph_nettle": Vector2(0.4, 1.0), "ph_shrub": Vector2(0.25, 0.65)}
	for k: String in limits:
		var list := _each(k)
		_ok(list.size() > (10 if k == "ph_nettle" else 80), "%s: %d roślin" % [k, list.size()])
		var over := 0
		var on_path := 0
		var float_ := 0
		for e in list:
			var o: Vector3 = e[2]
			if float(e[3]) < limits[k].x or float(e[3]) > limits[k].y:
				over += 1
			if float(_f.trail_d(o.x, o.z)) < 0.4:
				on_path += 1
			if absf(o.y - float(_f.ground_y(o.x, o.z))) > 0.06:
				float_ += 1
		_ok(over == 0, "%s: %d poza zakresem wysokości %s" % [k, over, str(limits[k])])
		_ok(on_path == 0, "%s: %d na ścieżce" % [k, on_path])
		_ok(float_ == 0, "%s: %d nie na gruncie" % [k, float_])

func _trees() -> void:
	var total := 0                                              # cień rzuca cały las, w kadrze stoi jego część
	var seen := 0
	for e in _each("tree_pine") + _each("tree_spruce"):
		if float(e[3]) > 10.0:
			if int(e[1]) == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
				total += 1
			else:
				seen += 1
	_ok(total == int(_f.get("TREE_COUNT")), "drzew %d" % total)
	var poles: Array = _f.get("POLES")
	var sum := Vector2.ZERO                                    # zatwierdzony kadr: te same drzewa w tych samych miejscach
	for e in _each("tree_pine") + _each("tree_spruce"):
		if float(e[3]) > 10.0 and int(e[1]) == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			sum += Vector2(e[2].x, e[2].z)
			_ok(float(_f.call("_dist_path", Vector3(e[2].x, 0, e[2].z))) >= 4.5, "drzewo (%.0f, %.0f) na przecince" % [e[2].x, e[2].z])
		for q: Vector2 in poles:
			var gap := Vector2(e[2].x, e[2].z).distance_to(q)
			_ok(gap > 0.9 or float(e[3]) < 10.0 and gap > 0.6, "drzewo %.1f m od słupa (%.0f, %.0f)" % [gap, q.x, q.y])
	_ok(sum.distance_to(TREE_SUM) < 1.0, "drzewa stoją inaczej niż w zatwierdzonym kadrze (suma %s)" % str(sum))
	var full := _each("ph_pine")
	_ok(full.size() > 20 and seen + full.size() > 80 and seen + full.size() < total, "w kadrze drzew %d + %d z pełnym igliwiem" % [seen, full.size()])
	var draws := 0
	for n in _f.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = (n as MultiMeshInstance3D).multimesh.mesh if n is MultiMeshInstance3D else (n as MeshInstance3D).mesh if n is MeshInstance3D else null
		if mesh != null:
			draws += mesh.get_surface_count()
	_ok(draws < 900, "powierzchni do rysowania %d" % draws)
	var cam: Vector3 = _f.get("CAM_POS")                       # żaden słup nie zasłania budki
	var hut := _f.find_child("Station", true, false) as Node3D
	var right := -INF
	var left := INF
	for c in [Vector3(-2.9, 0, -2.2), Vector3(2.9, 0, -2.2), Vector3(-2.9, 0, 2.6), Vector3(2.9, 0, 2.6)]:
		var w: Vector3 = hut.transform * c - cam
		right = maxf(right, w.x / -w.z)
		left = minf(left, w.x / -w.z)
	for q: Vector2 in poles:
		if q.y < cam.z:
			var k := (q.x - cam.x) / (cam.z - q.y)
			_ok(k > right + 0.004 or k < left - 0.004, "słup (%.0f, %.0f) zasłania budkę" % [q.x, q.y])
	for e in _each("tree_spruce_young"):
		_ok(not bool(_f.call("_hides_hut", e[2], 1.0)), "młody świerk (%.0f, %.0f) zasłania budkę" % [e[2].x, e[2].z])
	print("[MENU] drzew %d, w kadrze %d (pełne igliwie %d), powierzchni %d" % [total, seen + full.size(), full.size(), draws])
