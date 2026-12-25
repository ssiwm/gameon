extends RefCounted
## Tekstury 4K broni oglądanej z bliska na stanowisku w świecie (stół konserwacji, ława ARMS): model stołu powstaje od razu z teksturami gry
## (2K), a materiały 4K z `art/char3d/fp/` (ta sama geometria i nazwy węzłów) wczytują się w tle i zastępują je, gdy są gotowe. Siatki
## zostają z gry: `PartsPose.rest` tnie część z nich na ruchome kawałki, a kawałek ma ten sam materiał co siatka, z której powstał. Tylko
## u gracza, który sam pracuje przy stanowisku (station_state3d.gd). W pamięci zostaje jedna taka broń (ok. 64 MB VRAM).

const GunModel := preload("res://scripts/gun_model.gd")
const DIR := GunModel.DIR + "fp/"
const DONE := "near_gun"                      ## meta modelu: materiały 4K już podstawione (albo broń ich nie ma)

static var _kept := ""                        ## ścieżka sceny 4K trzymanej w pamięci

static func path_of(key: String) -> String:
	return DIR + "gun_%s.glb" % key

## Co klatkę dla modelu `gun` (GunModel.build) broni `key`; true — materiały 4K są na miejscu.
static func sync(gun: Node3D, key: String) -> bool:
	if gun == null or not is_instance_valid(gun):
		return false
	if gun.has_meta(DONE):
		return bool(gun.get_meta(DONE))
	var path := path_of(key)
	if not ResourceLoader.exists(path):
		gun.set_meta(DONE, false)
		return false
	if not GunModel.is_ready(path):
		return false
	if _kept != path:
		GunModel._scenes.erase(_kept)
		_kept = path
	gun.set_meta(DONE, true)
	var src := GunModel.scene(path).instantiate() as Node3D
	var near := {}                                                # plik tekstury broni → materiał 4K (jeden zestaw tekstur na broń)
	for mi: MeshInstance3D in ([src] if src is MeshInstance3D else []) + src.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			near[_albedo(mi.mesh.surface_get_material(s))] = mi.mesh.surface_get_material(s)
	near.erase("")
	for mi: MeshInstance3D in ([gun] if gun is MeshInstance3D else []) + gun.find_children("*", "MeshInstance3D", true, false):
		for s in (mi.mesh.get_surface_count() if mi.mesh != null else 0):
			var mat: Material = near.get(_albedo(mi.mesh.surface_get_material(s)))
			if mat != null and mi.get_surface_override_material(s) == null:
				mi.set_surface_override_material(s, mat)
	src.free()
	return true

static func _albedo(mat: Material) -> String:
	var tex: Texture2D = (mat as BaseMaterial3D).albedo_texture if mat is BaseMaterial3D else null
	return tex.resource_path.get_file() if tex != null else ""
