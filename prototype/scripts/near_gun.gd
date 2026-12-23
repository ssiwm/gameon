extends RefCounted
## Tekstury 4K broni oglądanej z bliska na stanowisku w świecie (stół konserwacji, ława ARMS): model stołu powstaje od razu z teksturami gry
## (2K), a siatki z `art/char3d/fp/` — ta sama geometria i nazwy węzłów, tekstury 4K — wczytują się w tle i zastępują je w miejscu, gdy są
## gotowe. Tylko u gracza, który sam pracuje przy stanowisku (station_state3d.gd). W pamięci zostaje jedna taka broń (ok. 64 MB VRAM).

const GunModel := preload("res://scripts/gun_model.gd")
const DIR := GunModel.DIR + "fp/"
const DONE := "near_gun"                      ## meta modelu: siatki 4K już podstawione (albo broń ich nie ma)

static var _kept := ""                        ## ścieżka sceny 4K trzymanej w pamięci

static func path_of(key: String) -> String:
	return DIR + "gun_%s.glb" % key

## Co klatkę dla modelu `gun` (GunModel.build) broni `key`; true — siatki 4K są na miejscu.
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
	var near := {}
	for mi in ([src] if src is MeshInstance3D else []) + src.find_children("*", "MeshInstance3D", true, false):
		near[String(mi.name)] = (mi as MeshInstance3D).mesh
	for mi in ([gun] if gun is MeshInstance3D else []) + gun.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = near.get(String(mi.name))
		if m != null and (mi as MeshInstance3D).mesh != null and m.get_surface_count() == (mi as MeshInstance3D).mesh.get_surface_count():
			(mi as MeshInstance3D).mesh = m
	src.free()
	return true
