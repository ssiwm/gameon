extends SceneTree
## Statyczna funkcja o nazwie metody wbudowanej w skrypt (Object, RefCounted, Resource, Script) nigdy się nie wykona: po `const X := preload("x.gd")`
## wywołanie `X.reset_state()` trafia do silnika, bez błędu i bez ostrzeżenia. Tak wyjście z Nocnego Dyżuru nie kończyło go do 1.7.1142.
##   godot --headless --path prototype -s tools/test_static_names.gd      → [STATIC-NAMES] PASS / FAIL (n)

func _initialize() -> void:
	var built := {}
	for m in ClassDB.class_get_method_list("GDScript"):
		built[m["name"]] = true
	var decl := RegEx.create_from_string("(?m)^\\s*static func (\\w+)")
	var dirs: Array[String] = ["res://scripts", "res://tools"]
	var seen := 0
	var bad := 0
	while not dirs.is_empty():
		var dir: String = dirs.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			dirs.append(dir.path_join(sub))
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() != "gd":
				continue
			for m in decl.search_all(FileAccess.get_file_as_string(dir.path_join(file))):
				seen += 1
				if built.has(m.get_string(1)):
					bad += 1
					print("[STATIC-NAMES] FAIL %s: `%s` to też metoda silnika, więc wywołanie przez preload jej nie dosięgnie — zmień nazwę" % [dir.path_join(file), m.get_string(1)])
	if seen < 1000:
		bad += 1
		print("[STATIC-NAMES] FAIL znalezionych funkcji statycznych: %d — test nie widzi skryptów gry" % seen)
	print("[STATIC-NAMES] ", "PASS (%d funkcji)" % seen if bad == 0 else "FAIL (%d)" % bad)
	quit(0 if bad == 0 else 1)
