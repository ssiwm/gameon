extends SceneTree
## Zapisuje otoczkę ciała wroga (skin_hull.gd `build`) do pliku ze SPEC `hull`. Gra liczy na niej zwłoki i schylanie, więc poprawki wyglądu siatki
## nie zmieniają ruchu. Uruchamiaj tylko przy nowym szkielecie albo kształcie ciała; potem `bake_model_data.gd`, pełny `test_rzeznik_skin.gd`
## i `test_enemy_motion.gd`.
##   godot --headless --path prototype -s tools/bake_enemy_hull.gd -- --kind=rzeznik [--model=res://…glb]
const Enemy := preload("res://scripts/enemy3d.gd")

func _initialize() -> void:
	await process_frame
	var kind := "rzeznik"
	var model := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--kind="): kind = arg.trim_prefix("--kind=")
		if arg.begins_with("--model="): model = arg.trim_prefix("--model=")
	var out := String((Enemy.SPEC[kind] as Dictionary).get("hull", ""))
	if out == "":
		printerr("SPEC %s nie ma pola `hull`" % kind)
		quit(1)
		return
	var e := Enemy.new()
	root.add_child(e)
	e.model_path = model if model != "" else String((Enemy.SPEC[kind] as Dictionary).get("model", Enemy.DIR + kind + ".glb"))   # wymuszony model: otoczka z siatki, nie z pliku
	var ok: bool = e.setup(kind)
	var sk: Skeleton3D = e.get("_sk")
	var hull: Array = e.get("_hull")
	if not ok or sk == null or hull.size() < 100 or hull.any(func(s: Array) -> bool: return s.is_empty()):
		printerr("model „%s” się nie wczytał albo nie ma otoczki (próbek: %d) — plik %s bez zmian" % [e.model_path, hull.size(), out])
		quit(1)
		return
	var bones := []
	var rows := PackedStringArray()
	for sample: Array in hull:
		var row := []
		for inf: Array in sample:
			var bone := String(sk.get_bone_name(int(inf[0])))
			if not bones.has(bone): bones.append(bone)
			var p: Vector3 = inf[1]
			row.append("%d,%.7f,%.7f,%.7f,%.6f" % [bones.find(bone), p.x, p.y, p.z, float(inf[2])])
		rows.append("[" + ",".join(row) + "]")
	var text := '{"bones": %s,\n"samples": [\n%s\n]}\n' % [JSON.stringify(bones), ",\n".join(rows)]
	var back: Variant = JSON.parse_string(text)
	var file := FileAccess.open(out, FileAccess.WRITE) if back is Dictionary and (back["samples"] as Array).size() == hull.size() else null
	if file == null or not file.store_string(text):
		printerr("zapis %s się nie udał" % out)
		quit(1)
		return
	print("OK %s: %d próbek, %d kości" % [out, hull.size(), bones.size()])
	e.free()
	quit()
