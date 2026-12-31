extends RefCounted
## Kształt modelu broni w jego własnym układzie: obrys broni fabrycznej i z każdą częścią (`stable_bounds`) oraz punkty gniazd (`slot_point`).
## Z obrysu biorą kadr kamery ławy, stołu konserwacji i szlifierki (workshop.gd, service_bench.gd), z punktów — etykiety gniazd nad bronią
## w imadle (workshop_ui.gd `_world_anchor`). Tu też treść shadera poświaty wybranej rzeczy przy stanowisku (`GLOW_SHADER`).

const GunModel := preload("res://scripts/gun_model.gd")
const Parts := preload("res://scripts/parts.gd")
const Char3D := preload("res://scripts/char3d.gd")

## poświata części, przedmiotu albo stroju spod kursora: krawędzie (fresnel) świecą mocniej niż lico — tekstura zostaje czytelna
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec3 glow_color : source_color = vec3(1.0, 0.68, 0.3);
uniform float strength = 1.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = glow_color * strength * (0.12 + 0.9 * rim);
}
"""
## Gniazdo bez żadnego podzespołu (mechanizm, lufa w osłonie): punkt na długości broni, 0 = tył, 1 = wylot. Lufa i wylot leżą na osi
## przewodu, reszta w środku przekroju bryły w tym miejscu — nie w środku obrysu, który u SPREAD-12 wypada w bębnie.
const SLOT_ALONG := {
	"stock": 0.1, "feed": 0.38, "action": 0.55, "special": 0.65, "optic": 0.5, "barrel": 0.78, "edge": 0.92, "head": 0.92, "muzzle": 1.0,
}

## Obrysy broni i punkty gniazd policzone z góry (tools/bake_gun_points.gd): {bounds: {broń: [x, y, z, dx, dy, dz]}, points: {„broń|części|gniazdo”:
## [x, y, z]}}. Liczone w grze wczytywały wszystkie części broni i odczytywały jej siatki z karty graficznej w klatce zmiany broni na ławie
## (320 ms przy pierwszym obejrzeniu, 37 ms przy każdym nowym zestawie części). Brak wpisu — liczy z modelu jak dawniej.
const BAKED := "res://art/char3d/gun_points.json"
static var _points := {}                      ## „broń|części|gniazdo” → punkt
static var _bounds := {}                      ## klucz broni → obrys (`stable_bounds`)
static var _baked := false

static func _read_baked() -> void:
	_baked = true
	if not FileAccess.file_exists(BAKED):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BAKED))
	for sig: String in data["points"]:
		var p: Array = data["points"][sig]
		_points[sig] = Vector3(p[0], p[1], p[2])
	for key: String in data["bounds"]:
		var b: Array = data["bounds"][key]
		_bounds[key] = AABB(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))

static func point_sig(key: String, ids: Array, slot: String) -> String:
	return "%s|%s|%s" % [key, ",".join(ids), slot]

## Punkt gniazda `slot` w układzie modelu `model` (`GunModel.build`) z częściami `ids`: środek przekroju bryły w miejscu z `SLOT_ALONG`, lufa
## i wylot na osi przewodu, celownik na wierzchu; INF — model bez siatek.
static func slot_point(model: Node3D, key: String, ids: Array, slot: String) -> Vector3:
	if not _baked:
		_read_baked()
	var sig := point_sig(key, ids, slot)
	if not _points.has(sig):
		_points[sig] = measure_point(model, key, ids, slot)
	return _points[sig]

static func measure_point(model: Node3D, key: String, ids: Array, slot: String) -> Vector3:
	var points := PackedVector3Array()
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := GunModel._xf_in(mi, model)
		for v in mi.mesh.get_faces():
			points.append(xf * v)
	if points.is_empty():
		return Vector3.INF
	var lo := points[0]
	var hi := points[0]
	for v in points:
		lo = lo.min(v)
		hi = hi.max(v)
	var muzzle := GunModel.barrel_muzzle(Char3D.gun_info(key)["muzzle"], ids)
	var fwd := 1.0 if muzzle.x >= (lo.x + hi.x) * 0.5 else -1.0
	var rear := lo.x if fwd > 0.0 else hi.x
	var length := maxf(absf(muzzle.x - rear), 0.001)
	var x := rear + fwd * float(SLOT_ALONG.get(slot, 0.5)) * length
	var anchor := Vector3(x, (lo.y + hi.y) * 0.5, (lo.z + hi.z) * 0.5)
	if slot == "barrel" or slot == "muzzle":
		anchor = Vector3(x, muzzle.y, muzzle.z)
	else:
		for half in [0.04 * length, 0.1 * length]:
			var sum := Vector3.ZERO
			var top := -INF
			var count := 0
			for v in points:
				if absf(v.x - x) <= half:
					sum += v
					top = maxf(top, v.y)
					count += 1
			if count > 0:
				anchor = sum / float(count)
				if slot == "optic":
					anchor.y = top
				break
	return anchor

## Obrys broni `key` fabrycznej i z każdą częścią — kadr nie zależy od montażu.
static func stable_bounds(key: String) -> AABB:
	if not _baked:
		_read_baked()
	if not _bounds.has(key):
		_bounds[key] = measure_bounds(key)
	return _bounds[key]

## Części na ramie mają niezależne obwiednie; wylot zależy też od wybranej lufy. Badamy wszystkie takie pary.
static func measure_bounds(key: String) -> AABB:
	var sets: Array = [[]]
	for part in Parts.of(key):
		if GunModel.has_model(String(part["id"])):
			sets.append([String(part["id"])])
	for barrel in Parts.in_slot(key, "barrel"):
		for muzzle in Parts.in_slot(key, "muzzle"):
			sets.append([String(barrel["id"]), String(muzzle["id"])])
	var box := AABB()
	var first := true
	for ids in sets:
		var probe := GunModel.build(key, ids, Char3D.gun_info(key)["muzzle"])
		var bound := model_bounds(probe)
		box = bound if first else box.merge(bound)
		first = false
		probe.free()
	return box

## Obrys węzła `n` (z dziećmi) w układzie `root` — podzespół modelu broni (etykiety czynności stołu konserwacji, K5).
static func model_bounds_of(n: Node3D, root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
		var transform: Transform3D = (mesh as Node3D).transform
		var up: Node = (mesh as Node).get_parent()
		while up != root and up is Node3D:
			transform = (up as Node3D).transform * transform
			up = up.get_parent()
		var bound: AABB = transform * (mesh as MeshInstance3D).get_aabb()
		box = bound if first else box.merge(bound)
		first = false
	return box

static func model_bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh in root.find_children("*", "MeshInstance3D", true, false):
		var transform: Transform3D = mesh.transform
		var up: Node = mesh.get_parent()
		while up != root and up is Node3D:
			transform = (up as Node3D).transform * transform
			up = up.get_parent()
		var bound: AABB = transform * (mesh as MeshInstance3D).get_aabb()
		box = bound if first else box.merge(bound)
		first = false
	return box
