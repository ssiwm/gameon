extends MultiMeshInstance3D
## Kable lamp wiszących w widoku 3D (`lamp.gd`: kryjówka `l`, misje `I`): od spodu prawdziwego stropu do uchwytu klosza. W budynku 3D płyta
## stropu leży ponad metr nad dolną krawędzią kafla (`Building3D.SLAB`), a model lampy zaczyna się kilka pikseli pod punktem zaczepienia, więc
## do 1.7.1149 lampy wisiały w powietrzu. Jedna siatka na mapę, budowana razem z nią (`view3d.gd`, krok „deco”). Rozbujana lampa obraca się
## wokół punktu w stropie (`hook`), a kabel razem z nią (`swing`).

const Level3D := preload("res://scripts/level3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const RADIUS := 0.012                      ## m: promień kabla
const INTO := 0.06                         ## m: zapas kabla w stropie i w uchwycie klosza (bez szpary przy wychyleniu)
const BULB_M := 11.0 * Level3D.PX          ## m: żarówka pod punktem zaczepienia (`lamp.gd` BULB)

var _hooks := {}                           ## id lampy → [nr kabla, punkt w stropie (Vector3), długość kabla (m), ostatnie ułożenie (Transform3D)]

## Wysokość spodu stropu nad punktem świata `p` (px) [m] albo NAN, gdy nad nim nie ma bryły (pod gołym niebem nie ma na czym wisieć).
static func ceiling_y(rows: Array, p: Vector2) -> float:
	var c := floori(p.x / 16.0)
	for r in range(floori((p.y - 1.0) / 16.0), -1, -1):
		if Level3D.is_solid_ch(Level3D._ch(rows, c, r)):
			return -float(r) * Level3D.T - Building3D.SLAB if Shell3D.bld_cells.has(Vector2i(c, r)) else -float(r + 1) * Level3D.T
	return NAN

## Kable lamp `lamps` (węzły `lamp.gd`) pod `root`; `top_px` — wierzch modelu pod punktem zaczepienia, `z` — głębia modelu. Null: nie ma czego wieszać.
static func build(root: Node3D, rows: Array, lamps: Array, top_px: float, z: float, layer: int) -> MultiMeshInstance3D:
	var out := new()
	var at: Array = []
	for l: Node2D in lamps:
		var y := ceiling_y(rows, l.global_position)
		if is_nan(y):
			continue
		var p := Level3D.px_to_m(l.global_position)
		var hook := Vector3(p.x, y, p.z + z)
		out._hooks[l.get_instance_id()] = [at.size(), hook, y - (p.y - top_px * Level3D.PX), Transform3D()]
		at.append(l)
	if at.is_empty():
		out.free()
		return null
	var cyl := CylinderMesh.new()
	cyl.top_radius = RADIUS
	cyl.bottom_radius = RADIUS
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 0
	cyl.cap_top = false
	cyl.cap_bottom = false
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.03, 0.03, 0.03)
	m.roughness = 0.8
	cyl.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cyl
	mm.instance_count = at.size()
	out.multimesh = mm
	out.name = "LampCords"
	out.layers = layer
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF      # jak klosz: cień z żarówki tuż pod nim kreśliłby pas przez całą ścianę
	for l: Node2D in at:
		out.swing(l.get_instance_id(), 0.0)
	root.add_child(out)
	return out

## Punkt zaczepienia kabla lampy w stropie albo `def`, gdy lampa nie ma kabla.
func hook(id: int, def: Vector3) -> Vector3:
	return (_hooks[id] as Array)[1] if _hooks.has(id) else def

## Ramię wahadła lampy: od punktu w stropie do żarówki [m].
func arm(lamp: Node2D) -> float:
	var h: Array = _hooks.get(lamp.get_instance_id(), [])
	return BULB_M if h.is_empty() else (h[1] as Vector3).y - Level3D.px_to_m(lamp.global_position).y + BULB_M

## Kabel lampy `id` wychylony o `a` [rad] wokół punktu w stropie (0 — w pionie).
func swing(id: int, a: float) -> void:
	if not _hooks.has(id):
		return
	var h: Array = _hooks[id]
	var n := float(h[2]) + 2.0 * INTO
	var rot := Basis(Vector3(0.0, 0.0, 1.0), a)
	h[3] = Transform3D(rot * Basis.from_scale(Vector3(1.0, n, 1.0)), (h[1] as Vector3) + rot * Vector3(0.0, INTO - n * 0.5, 0.0))
	multimesh.set_instance_transform(int(h[0]), h[3])

## Końce kabla lampy `id` [w stropie, w uchwycie klosza], m (test: bez okna MultiMesh nie pamięta ułożeń).
func ends(id: int) -> PackedVector3Array:
	var xf: Transform3D = (_hooks[id] as Array)[3]
	return [xf * Vector3(0.0, 0.5, 0.0), xf * Vector3(0.0, -0.5, 0.0)]
