extends SceneTree
## Mimik w pełnym widoku 3D (raport Mimik-AAA etap 1): prawdziwa misja 1.2 bez okna, w każdej klatce od demaskacji do 1,6 s liczone są jego
## widoczne ciała (leżące zwłoki, leżący powalony, model wroga). Zawsze dokładnie jedno: do etapu 1 powalony wstawał jako dwa ciała, a przy
## przejściu na model wroga znikał na 1–3 klatki. Wstający z ziemi nie ma broni w dłoniach, a przebrany nie świeci. Restart: znów leży.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_mimic_view.gd -- --host --nobot --mission=z1_m2 --mimicseed=5 --view3dheadless --port=24925 [--mimicdowned=1]
##   Bez `--mimicdowned=1`: Mimik-zwłoki z gniazda; z nim: powalony kolega. → ostatni wiersz: [MIMIC-VIEW] PASS / FAIL (n)
var _fails := 0
var _m: Node
var _v: Node
var _e: Node2D
var _p: Node2D
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[MIMIC-VIEW] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)
	_run()

func _shown(table: String, id: int) -> Node3D:
	var pr: Variant = (_v.get(table) as Dictionary).get(id)
	if pr is Array and pr.size() > 1 and pr[1] != null and is_instance_valid(pr[1]) and (pr[1] as Node3D).visible:
		return pr[1]
	return null

## Widoczne ciała Mimika w tej klatce.
func _bodies() -> Array:
	var out := []
	var b: Object = _e.get("_beh")
	var ids := [["_enemies", _e.get_instance_id()], ["_downed", _e.get_instance_id()]]
	for c in [b.get("corpse"), b.get("y_body")]:
		if c != null and is_instance_valid(c):
			ids.append(["_corpses", (c as Node).get_instance_id()])
	for pair in ids:
		var n := _shown(pair[0], pair[1])
		if n != null and not n in out:
			out.append(n)
	return out

func _place() -> void:
	_p.set("hp", _p.get("MAX_HP"))
	_p.set("velocity", Vector2.ZERO)
	_p.global_position = _e.global_position + Vector2(-90.0, -0.5)

func _run() -> void:
	var downed := "--mimicdowned=1" in OS.get_cmdline_user_args()
	for i in 1500:
		await process_frame
		_v = _m.get_node_or_null("View3D")
		for q in get_nodes_in_group("players"):
			if int(q.get("player_id")) == 1: _p = q
		if i > 200 and _v != null and _p != null:
			break
	for n in get_nodes_in_group("enemies"):
		if n.get("kind") == "mimik" and String(n.name).begins_with("MimikCorpse") != downed:
			_e = n
	if _e == null or _v == null or _p == null:
		_ok(false, "Mimik na mapie i widok 3D")
		quit(1)
		return
	root.get_node("Director").set_process(false)
	for n in get_nodes_in_group("enemies"):
		if n != _e: n.queue_free()
	_p.set_physics_process(false)
	for i in 90:
		_place()
		await process_frame
	var lying := _bodies()
	_ok(lying.size() == 1 and lying[0].get("kind") == "corpse", "leży jedno ciało (%d)" % lying.size())
	if lying.size() == 1:
		_ok(not (lying[0].get("_eye_light") as Light3D).visible, "leżący nie świeci")
	var counts := {}
	var bad := []
	var gun := false
	var turned := 0
	_e.call("wake", "near")
	for i in 96:
		_place()
		await process_frame
		var got := _bodies()
		counts[got.size()] = int(counts.get(got.size(), 0)) + 1
		if got.size() != 1:
			bad.append("%d:%d" % [i, got.size()])
		for n in got:
			var g: Variant = n.get("_carry_gun")
			gun = gun or (g != null and is_instance_valid(g) and (g as Node3D).visible)
		if got.size() == 1 and got[0].get("kind") == "mimik":
			turned += 1
	_ok(bad.is_empty() and turned > 40, "od demaskacji w każdej klatce dokładnie jedno ciało (%s, model wroga %d kl.) %s" % [counts, turned, bad.slice(0, 8)])
	_ok(not gun, "wstał z ziemi bez broni w dłoniach")
	_ok(_errors.list.is_empty(), "bez błędów skryptów %s" % str(_errors.list.slice(0, 3)))
	print("[MIMIC-VIEW] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)
