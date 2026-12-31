extends SceneTree
## Liczy z modeli obrysy broni i punkty gniazd, których żaden podzespół nie pokazuje (mechanizm, lufa w osłonie), dla każdego zestawu części,
## i zapisuje je do pliku gry (gun_shape.gd `BAKED`). Uruchamiaj po przebudowie modelu broni albo części i po dodaniu części;
## `tools/test_bench_work.gd` pada, gdy plik nie zgadza się z modelami.
##   godot --headless --path prototype -s tools/bake_gun_points.gd

func _initialize() -> void:
	await process_frame
	var data := measured()
	var out: String = load("res://scripts/gun_shape.gd").BAKED
	var file := FileAccess.open(out, FileAccess.WRITE)
	if (data["bounds"] as Dictionary).is_empty() or file == null or not file.store_string(JSON.stringify(data, "\t", true, true) + "\n"):
		printerr("zapis %s się nie udał" % out)
		quit(1)
		return
	print("OK %s: %d broni, %d punktów" % [out, (data["bounds"] as Dictionary).size(), (data["points"] as Dictionary).size()])
	quit()

## {bounds: {broń: [x, y, z, dx, dy, dz]}, points: {„broń|części|gniazdo”: [x, y, z]}} policzone z modeli. Broń składana jak w imadle ławy.
static func measured() -> Dictionary:
	var shape: GDScript = load("res://scripts/gun_shape.gd")
	var model: GDScript = load("res://scripts/gun_model.gd")
	var pose: GDScript = load("res://scripts/weapon_parts_pose.gd")
	var parts: GDScript = load("res://scripts/parts.gd")
	var mount: GDScript = load("res://scripts/mount_job.gd")
	var weapons: GDScript = load("res://scripts/weapons.gd")
	var body: GDScript = load("res://scripts/char3d.gd")
	var bounds := {}
	var points := {}
	for w: int in weapons.COUNT:
		var key := String(weapons.def(w).key)
		if not ResourceLoader.exists("%sgun_%s.glb" % [model.DIR, key]):
			continue
		var box: AABB = shape.measure_bounds(key)
		bounds[key] = [box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z]
		var slots: Array = parts.slots_of(key)
		for ids: Array in _sets(parts, key, slots):
			var gun: Node3D = model.build(key, ids, body.gun_info(key)["muzzle"])
			pose.rest(gun, key)
			for slot: String in slots:
				if mount.slot_targets(gun, key, mount.slot_id(ids, slot), slot).is_empty():
					var p: Vector3 = shape.measure_point(gun, key, ids, slot)
					points[shape.point_sig(key, ids, slot)] = [p.x, p.y, p.z]
			gun.free()
	return {"bounds": bounds, "points": points}

## Wszystkie zestawy części broni, w kolejności gniazd jak `Parts.decode`.
static func _sets(parts: GDScript, key: String, slots: Array) -> Array:
	var out: Array = [[]]
	for slot: String in slots:
		for i in out.size():
			for part: Dictionary in parts.in_slot(key, slot):
				out.append(out[i] + [String(part["id"])])
	return out
