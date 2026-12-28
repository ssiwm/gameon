extends SceneTree
## Mimik w pełnym widoku 3D (raport Mimik-AAA etap 1): prawdziwa misja 1.2 bez okna, w każdej klatce od demaskacji do 1,6 s liczone są jego
## widoczne ciała (leżące zwłoki, leżący powalony, model wroga). Zawsze dokładnie jedno: do etapu 1 powalony wstawał jako dwa ciała, a przy
## przejściu na model wroga znikał na 1–3 klatki. Wstający z ziemi nie ma broni w dłoniach, a przebrany nie świeci. Restart: znów leży.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_mimic_view.gd -- --host --nobot --mission=z1_m2 --mimicseed=5 --view3dheadless --port=24925 [--mimicdowned=1 | --who=y]
##   Bez flagi: Mimik-zwłoki z gniazda; `--mimicdowned=1`: powalony kolega; `--who=y`: Mimik `Y` w solo (zwłoki). → ostatni wiersz: [MIMIC-VIEW] PASS / FAIL (n)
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
	if pr is Array and pr.size() > 1 and pr[1] != null and is_instance_valid(pr[1]) and _seen(pr[1]):
		return pr[1]
	return null

## Ciało naprawdę widać: model i jego siatka `body` (albo jakakolwiek, gdy strój jej nie ma) w drzewie sceny.
func _seen(n: Node3D) -> bool:
	if not n.is_visible_in_tree():
		return false
	var all := n.find_children("*", "MeshInstance3D", true, false)
	var body := all.filter(func(m: Node) -> bool: return m.name == "body")
	return (all if body.is_empty() else body).any(func(m: MeshInstance3D) -> bool: return m.is_visible_in_tree())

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
	if _v.call("_decoy_shown", _e.get_instance_id()) and _seen(_v._rigs[_v._decoys[_e.get_instance_id()]]["actor"]):                   # udawany gracz (mimic_decoy.gd, `--char3dheadless`)
		out.append(_v._decoys[_e.get_instance_id()].c3d)
	return out

func _eye_lit(body: Node3D) -> bool:
	return ((body.get("_model") as Node).find_child("body", true, false) as MeshInstance3D).layers & 2048 != 0

## Klient w pełnym widoku: dostaje pierwszą paczkę dopiero w 0,1 / 0,4 / 0,7 s przemiany (runda 2 krytyka, B1). W każdej klatce jedno ciało.
func _late(downed: bool) -> void:
	var noise := root.get_node("NoiseMgr")
	var own: Variant = noise.call("_api")
	var beh: Object = _e.get("_beh")
	var rows := []
	var lag_was: float = root.get_node("LagComp").get("_vt_lag")
	for q: Vector2 in [Vector2(0.1, 0.0), Vector2(0.4, 0.0), Vector2(0.7, 0.0), Vector2(0.1, 0.1), Vector2(0.4, 0.1)]:      # od kiedy widzi i jak spóźniony jest jego obraz
		var from := q.x
		root.get_node("LagComp").set("_vt_lag", q.y)
		_e.call("reset_enemy")
		_place()
		await process_frame
		for g in ["mimic_downs", "downed_mimics"]:
			if _e.is_in_group(g): _e.remove_from_group(g)
		var pr: Variant = (_v.get("_downed") as Dictionary).get(_e.get_instance_id())
		if pr is Array and pr[1] != null and is_instance_valid(pr[1]): (pr[1] as Node).free()
		(_v.get("_downed") as Dictionary).erase(_e.get_instance_id())
		beh.set("_seen_active", -1)
		beh.set("_view_downed", false)
		beh.set("_view_since", -1.0)
		beh.set("downed", false)
		_e.set("_met", false)
		_e.set("_sp", 0)
		var api := SceneMultiplayer.new()
		api.multiplayer_peer = ClientPeer.new()
		noise.set("_mp", api)
		var got := []
		var low := []
		var way := 0.0
		for i in 70:
			var left := 0.9 - from - i / 60.0
			_e.call("_sync", _e.global_position, 50.0, true, true, left > 0.0, 0, -1, 1.0, maxf(left, 0.0), 0.9, true, (2 if left > 0.0 else 0) | (2 if downed else 1) << 2 | int(_p.get("display_id")) << 8, 0)
			_place()
			await process_frame
			if i > 1:                              # pierwsze dwie klatki: paczka i budowa modelu
				got.append(_bodies().size())
			var up: Variant = (_v.get("_downed") as Dictionary).get(_e.get_instance_id())
			if from + i / 60.0 > 0.87 and from + i / 60.0 < 0.9:
				way = float(((_v.get("_enemies") as Dictionary)[_e.get_instance_id()][1] as Node).get("_face"))
			if up is Array and up[1] != null and is_instance_valid(up[1]) and from + i / 60.0 < 0.7 and float(up[1].get("rise_u")) < (from - q.y) / 0.75 - 0.05:
				low.append(i)                      # od pierwszej klatki w fazie z serwera, nie znów na ziemi (runda 3, P1)
		_ok(low.is_empty(), "dołączający w %.1f s (obraz spóźniony o %.1f s): ciało od razu w połowie wstawania %s" % [from, q.y, str(low.slice(0, 5))])
		_ok(way < 0.0, "klient, który dołączył w %.1f s (obraz spóźniony o %.1f s): Mimik odwraca się do gracza, zanim ruszy (%.2f)" % [from, q.y, way])
		noise.set("_mp", own)
		rows.append([from, got.count(0), got.count(1), got.size()])
	root.get_node("LagComp").set("_vt_lag", lag_was)
	_ok(rows.all(func(r: Array) -> bool: return r[2] == r[3]), "dołączający w 0,1 / 0,4 / 0,7 s przemiany: w każdej klatce jedno ciało [od, bez ciała, jedno, klatek] %s" % str(rows))

class ClientPeer extends MultiplayerPeerExtension:
	func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
		return MultiplayerPeer.CONNECTION_CONNECTED
	func _get_unique_id() -> int:
		return 2
	func _is_server() -> bool:
		return false
	func _poll() -> void:
		pass
	func _get_available_packet_count() -> int:
		return 0
	func _close() -> void:
		pass

## Strój modelu wroga, który wstanie; „?”, póki go nie ma.
func _outfit() -> String:
	var foe: Node = ((_v.get("_enemies") as Dictionary).get(_e.get_instance_id(), [null, null]) as Array)[1]
	return String(foe.get_meta("outfit", "?")) if foe != null else "?"

func _place() -> void:
	_p.set("hp", _p.get("MAX_HP"))
	_p.set("velocity", Vector2.ZERO)
	_p.global_position = _e.global_position + Vector2(-90.0, -0.5)

func _run() -> void:
	var downed := "--mimicdowned=1" in OS.get_cmdline_user_args() or "--who=y" in OS.get_cmdline_user_args()      # Mimik `Y`, nie gniazdo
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
		# światło oczu innego wroga pada na aktorów (także prawdziwego powalonego), a na zwłoki nie: udawane nie mogą się nim zdradzić (uwaga 7 krytyka)
		_ok(_eye_lit(lying[0]) == ("--mimicdowned=1" in OS.get_cmdline_user_args()), "leżący łapie światło oczu innych wrogów tylko jako powalony kolega")
	if "--who=y" in OS.get_cmdline_user_args():
		# solo ↔ co-op: model wroga czeka w stroju bieżącego przebrania (uwaga 6 krytyka)
		var worn := []
		for mode in ["stand", "corpse"]:
			_e.get("_beh").call("_set_mode", mode, false)
			var until := Time.get_ticks_msec() + 20000               # strój, którego na mapie jeszcze nie było, czyta wątek (view3d.gd `_redress_ready`)
			for i in 16:
				_place()
				await process_frame
			while _outfit() != String(_e.call("view_info")["outfit_model"]) and Time.get_ticks_msec() < until:
				_place()
				await process_frame
			worn.append(_outfit())
		_ok(worn == ["res://art/char3d/mpfb/male_scav.glb", String((_e.get("_beh").get("corpse") as Node).get("outfit"))] and worn[1] != "", "zmiana przebrania zmienia strój modelu, który wstanie %s" % str(worn))
	# restart misji w połowie wstawania: znów leży jedno ciało, bez światła, obwódki i pozy przemiany (uwaga 5 krytyka)
	var lay_x: float = (_bodies()[0] as Node3D).position.x
	_e.call("wake", "near")
	for i in 20:
		_place()
		if i == 8:
			_e.global_position.x += 12.0            # odrzut (śrut, harpun, wybuch) w trakcie wstawania
		await process_frame
	var up := _bodies()
	_ok(up.size() == 1 and absf((up[0] as Node3D).position.x - float(load("res://scripts/level3d.gd").px_to_m(_e.global_position).x)) < 0.02 and absf((up[0] as Node3D).position.x - lay_x) > 0.1,
			"odrzut wstającego przesuwa też widoczne ciało (%.2f m)" % ((up[0] as Node3D).position.x - lay_x if up.size() == 1 else 0.0))
	_ok(up.size() == 1 and float(up[0].get("rise_u")) > 0.1 and (up[0].get("_eye_light") as Light3D).visible and _eye_lit(up[0]), "wstaje i świeci")
	_e.call("reset_enemy")
	for i in 12:
		_place()
		await process_frame
	var again := _bodies()
	_ok(again.size() == 1 and absf((again[0] as Node3D).position.x - lay_x) < 0.02, "po restarcie ciało leży tam, gdzie przedtem")
	_ok(again.size() == 1 and again[0].get("kind") == "corpse" and float(again[0].get("rise_u")) < 0.0 and not (again[0].get("_eye_light") as Light3D).visible
			and absf((again[0] as Node3D).position.z - (_v.get_script() as Script).get_script_constant_map()["CORPSE_Z"]) < 0.001
			and is_zero_approx(float(((again[0].get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter("flare"))), "restart w połowie wstawania: leży jak przedtem, nic nie świeci")
	if "--mimicdowned=1" in OS.get_cmdline_user_args() and again.size() == 1:
		_e.global_position.x += 6.0                 # klient po restarcie dochodzi do domu płynnie: ciało leży tam, gdzie strefa trafień (runda 2 krytyka, etap 7)
		await process_frame
		await process_frame
		_ok(absf((again[0] as Node3D).position.x - lay_x) > 0.05, "leżący powalony idzie za swoim miejscem w symulacji")
		_e.global_position.x -= 6.0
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
	if not "--who=y" in OS.get_cmdline_user_args():
		await _late("--mimicdowned=1" in OS.get_cmdline_user_args())
	_ok(bad.is_empty() and turned > 40, "od demaskacji w każdej klatce dokładnie jedno ciało (%s, model wroga %d kl.) %s" % [counts, turned, bad.slice(0, 8)])
	_ok(not gun, "wstał z ziemi bez broni w dłoniach")
	_ok(_errors.list.is_empty(), "bez błędów skryptów %s" % str(_errors.list.slice(0, 3)))
	print("[MIMIC-VIEW] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)
