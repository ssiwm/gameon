extends SceneTree
## Zwykły start gry nie wczytuje testów (audyt 2026-12-25, punkt 4): do 1.7.1114 main.gd trzymał 26 skryptów `*_test.gd` w `preload`, więc każde uruchomienie
## czytało ok. 35 tys. linii testów (ze źródeł 6,6 s, 50 MB). Sprawdza scenę główną bez flag: w pamięci nie ma żadnego `*_test.gd` ani scripts/dev/,
## a tabela `TESTS` w dev_cmdline.gd wskazuje istniejące skrypty z `run`.
##   godot --headless --path prototype -s tools/test_boot_scripts.gd
var _fails := 0

func _check(what: String, ok: bool) -> void:
	print("[BOOT-SCRIPTS] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1

func _initialize() -> void:
	_run.call_deferred()

func _dev_files(dir: String) -> Array[String]:
	var out: Array[String] = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with("_test.gd") or (dir.ends_with("/dev") and f.ends_with(".gd")):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_dev_files(dir.path_join(d)))
	return out

func _run() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	while root.get_node_or_null("Main") == null or not root.get_node("Main").is_node_ready():
		await process_frame
	for i in 5:
		await process_frame
	var files := _dev_files("res://scripts")
	var loaded := files.filter(func(p: String) -> bool: return ResourceLoader.has_cached(p))
	_check("bez flag: z %d skryptów testów i trybu dev wczytane %d %s" % [files.size(), loaded.size(), str(loaded)], files.size() > 25 and loaded.is_empty())
	_check("bez flag nie ma węzła Dev", root.get_node("Main").get_node_or_null("Dev") == null)
	var dev: GDScript = load("res://scripts/dev/dev_cmdline.gd")
	var bad := []
	for flag in dev.TESTS:
		var path: String = dev.TESTS[flag][1]
		var s: GDScript = load(path) if ResourceLoader.exists(path) else null
		if s == null or not s.can_instantiate() or not s.get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "run"):
			bad.append(flag)
	_check("tabela flag testów (%d) wskazuje skrypty z `run` %s" % [dev.TESTS.size(), str(bad)], bad.is_empty())
	print("[BOOT-SCRIPTS] ==== %s ====" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
