extends RefCounted
## Tor drezyny w korycie przed peronem (1.2) z modeli: tłuczeń, podkłady, podkładki z hakami i szyny ze stykami w jednej siatce
## (`tools/rockskin/track_gen.py`; wyjątek R0 w `GDD.md` §23.3, punkt 4). Cztery moduły po 7,44 m idą po kolei, więc wzór wraca co 29,8 m,
## poza kadrem. Do 1.7.920 były tu cztery listwy i deski na gładkim betonie.
## Tylko widok. Główka szyny leży na `view3d.gd` RAIL_H nad dnem koryta, w osiach RAIL_Z — stoją na nich koła drezyny (`test_world_finish.gd`).

const Level3D := preload("res://scripts/level3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const Rockring3D := preload("res://scripts/rockring3d.gd")

const MOD := 7.44                          ## m: długość modułu (12 podkładów co 0,62 m)
const COLS := ["a", "b", "c", "d"]
const STRIP := "track"
const LOD := 0.12                          ## `lod_bias`: w 4K rysuje się pierwszy poziom uproszczenia z importu, w 1080p drugi

## Moduły wzdłuż koryta `trench` ({"row", "c0", "c1"}) pod węzłem `root`. Pierwszy i ostatni wystają poza koryto i chowają się w pełnych kaflach
## obok (tłuczeń i szyny leżą co najmniej 0,39 m pod ich wierzchem i 5 mm za ich licem).
static func build(root: Node3D, trench: Dictionary) -> void:
	if trench.is_empty():
		return
	var y := -float(trench["row"]) * Level3D.T - Level3D.TRENCH_D
	var mats := {}
	for i in range(floori(float(trench["c0"]) * Level3D.T / MOD), floori((float(trench["c1"]) + 1.0) * Level3D.T / MOD) + 1):
		var key := STRIP + "_" + String(COLS[posmod(i, COLS.size())])
		var m := mesh(key)
		if m == null:
			continue
		if not mats.has(key):
			mats[key] = Rockring3D.material(key, STRIP, false)
		var mi := MeshInstance3D.new()
		mi.name = "Track_%d" % i
		mi.mesh = m
		mi.material_override = mats[key]
		mi.position = Vector3(float(i) * MOD, y, 0.0)
		mi.lod_bias = LOD
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF     # zasłonięcie między kamieniami i pod szynami jest w teksturze
		root.add_child(mi)

static func mesh(key: String) -> Mesh:
	var path := Rockskin3D.DIR + "rs_%s.glb" % key
	if not ResourceLoader.exists(path):
		push_warning("Track3D: brak modułu " + path)
		return null
	var inst := (load(path) as PackedScene).instantiate()
	var found := inst.find_children("*", "MeshInstance3D", true, false)
	var out: Mesh = (found[0] as MeshInstance3D).mesh if not found.is_empty() else null
	inst.free()
	return out
