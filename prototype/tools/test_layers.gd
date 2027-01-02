extends SceneTree
## Warstwy fizyki 2D (layers.gd): każda ma własny bit i tę samą nazwę w edytorze (project.godot `[layer_names]`), sceny postaci mają maskę `BODY`,
## a skrypty gry nie wpisują masek liczbami (testy `*_test.gd` i scripts/dev/ mogą — sprawdzają wynik niezależnie).
##   godot --headless --path prototype -s tools/test_layers.gd
const Layers := preload("res://scripts/layers.gd")
const SCENES := {"player": [Layers.PLAYER, Layers.BODY], "bot_companion": [Layers.PLAYER, Layers.BODY], "enemy": [Layers.ENEMY, Layers.BODY],
	"boss": [Layers.ENEMY, 0], "nest": [Layers.ENEMY, 0], "stalker": [Layers.ENEMY, 0]}
const NAMES := {"WORLD": 1, "PLAYER": 2, "ENEMY": 3, "PLATFORM": 5, "OBJECT": 6, "DEBRIS": 7, "MOVE_ONLY": 8, "SOUND": 9, "FIRE": 10, "SUPPORT": 11, "BARS": 12}
var _fails := 0

func _check(what: String, ok: bool) -> void:
	print("[LAYERS] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1

func _initialize() -> void:
	var consts: Dictionary = (Layers as Script).get_script_constant_map()
	_check("każda warstwa ma swój bit", NAMES.keys().all(func(n: String) -> bool: return int(consts[n]) == 1 << (int(NAMES[n]) - 1)))
	_check("numery bitów zgodne z warstwami", Layers.ENEMY == 1 << (Layers.ENEMY_BIT - 1) and Layers.PLATFORM == 1 << (Layers.PLATFORM_BIT - 1) and Layers.FIRE == 1 << (Layers.FIRE_BIT - 1))
	var wrong := NAMES.keys().filter(func(n: String) -> bool: return str(ProjectSettings.get_setting("layer_names/2d_physics/layer_%d" % NAMES[n], "")) != n)
	_check("nazwy warstw w edytorze %s" % str(wrong), wrong.is_empty())
	for id: String in SCENES:
		var st := (load("res://scenes/%s.tscn" % id) as PackedScene).get_state()
		var got := {"collision_layer": 1, "collision_mask": 1}
		for i in st.get_node_property_count(0):
			got[String(st.get_node_property_name(0, i))] = st.get_node_property_value(0, i)
		_check("scena %s: warstwa %d, maska %d" % [id, got["collision_layer"], got["collision_mask"]], [int(got["collision_layer"]), int(got["collision_mask"])] == SCENES[id])
	var raw: Array[String] = []
	_scan("res://scripts", raw)
	_check("skrypty gry bez masek wpisanych liczbą %s" % str(raw), raw.is_empty())
	print("[LAYERS] ==== %s ====" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

## Trzeci argument `PhysicsRayQueryParameters2D.create(od, do, maska, …)` z wiersza kodu albo „”.
func _ray_mask(code: String) -> String:
	var i := code.find("PhysicsRayQueryParameters2D.create(")
	if i < 0:
		return ""
	var depth := 0
	var args := [""]
	for c in code.substr(i + "PhysicsRayQueryParameters2D.create".length()):
		if c in ")]}":
			depth -= 1
			if depth == 0:
				break
		if c == "," and depth == 1:
			args.append("")
		elif depth > 0:
			args[-1] += c
		if c in "([{":
			depth += 1
	return String(args[2]).strip_edges() if args.size() > 2 else ""

func _scan(dir: String, out: Array[String]) -> void:
	var res := [RegEx.create_from_string("collision_(mask|layer)\"?(,| [|&]?=) [1-9][0-9]*\\b"), RegEx.create_from_string("set_collision_(mask|layer)_value\\([0-9]")]
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".gd") or f.ends_with("_test.gd"):
			continue
		var n := 0
		for line in FileAccess.get_file_as_string(dir.path_join(f)).split("\n"):
			n += 1
			var code := line.split("#")[0]
			if res.any(func(r: RegEx) -> bool: return r.search(code) != null) or _ray_mask(code).to_int() > 0:
				out.append("%s:%d" % [f, n])
	for d in DirAccess.get_directories_at(dir):
		if d != "dev":
			_scan(dir.path_join(d), out)
