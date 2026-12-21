extends SceneTree
## Pijawka w widoku 3D (raport Pijawka-AAA etap 1). Prawdziwa scena B1 z widokiem 3D bez okna:
##  - model niewidoczny, gdy cała jest pod wodą (uśpiona, obudzona, po nurkowaniu, po powrocie do punktu kontrolnego), widoczny w zapowiedzi,
##    wynurzeniu, nurkowaniu i przy śmierci;
##  - szarpnięcie na trafienie w wynurzeniu i w chwycie (QTE), seria nie zeruje go co kulę;
##  - zwrócona w lewo nie ma odwróconych normalnych (warunek odbicia w shaderze); kolor fazy i furii nie świeci na ciele, furia ma obwódkę;
##  - cień pod wodą zwrócony tam, dokąd płynie; w ciemności cień zapowiedzi narasta płynnie;
##  - kula w ciemną wodę to plusk (`Arsenal.Mat.WATER`), nie drewno; kwas wylatuje z paszczy po SPIT_RELEASE także bez okna;
##  - dołączający: martwej Pijawki nie widać i nie da się trafić, trwającą falę widać od razu; zwrot podaje serwer;
##  - śmierć i porażka kończą falę (woda opada, pasek HUD znika), przerwana fala nie podskakuje; światło bossa gaśnie razem z ciałem.
##   godot --headless --path prototype -s tools/test_leech_view.gd -- --host --nobot --mission=z1_b1 --view3dheadless --port=24913
##   → ostatni wiersz: [LEECH-VIEW] PASS / FAIL (n)
const DARK_FLOOR := 0.02
var _fails := 0
var _m: Node
var _b: Node2D
var _p: Node2D
var _v: Node
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[LEECH-VIEW] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

## Model 3D Pijawki z widoku (`view3d.gd` `_enemies`: id węzła → [węzeł, model]).
func _model() -> Node3D:
	var pair: Array = (_v.get("_enemies") as Dictionary).get(_b.get_instance_id(), [])
	return pair[1] if pair.size() > 1 else null

func _shown() -> bool:
	return _model() != null and _model().visible

## Trzyma tryb; chwyt z prawdziwą ofiarą, bo bez niej serwer puszcza w następnej klatce.
func _hold(mode: int) -> void:
	_b.set("mode", mode)
	_b.set("_grab_victim", _p if mode == int((_b.get("Mode") as Dictionary)["GRAB"]) else null)
	_b.set("_grab_dmg", 0.0)
	_b.set("_t_mode", 99.0)
	_b.set("_cd", 99.0)

func _run() -> void:
	await _frames(90)
	_b = get_first_node_in_group("boss")
	for q in get_nodes_in_group("players"):
		if not bool(q.get("is_bot")):
			_p = q
	_v = _m.find_child("View3D", true, false)
	if _v == null:
		for n in _m.find_children("*", "", true, false):
			if n.get_script() != null and String((n.get_script() as Script).resource_path).ends_with("view3d.gd"):
				_v = n
	if _b == null or _p == null or _v == null:
		_ok(false, "scena: boss %s, gracz %s, widok %s" % [_b, _p, _v])
		_end()
		return
	root.get_node("Director").set_process(false)
	_p.set("global_position", Vector2(_b.global_position.x - 120.0, 27.0 * 16.0 - 1.0))       # wysoka kładka: kamera przy bossie, poza zasięgiem
	_p.set("_invuln", 999.0)
	await _frames(20)
	var mode: Dictionary = _b.get("Mode")
	_ok(_model() != null and not _shown(), "uśpiona: modelu nie widać (model %s)" % (_model() != null))
	get_first_node_in_group("mission").call("_start_boss")
	_b.set("_minion_t", 9999.0)
	_b.set("_surge_cd", 9999.0)
	_b.set("_cd", 99.0)
	await _frames(20)
	_ok(int(_b.get("mode")) == int(mode["SUB"]) and not _shown(), "obudzona pod wodą: modelu nie widać")
	_test_shader()
	await _test_modes(mode)
	await _test_hits(mode)
	await _test_colour(mode)
	await _test_shadow(mode)
	await _test_water(mode)
	await _test_spit(mode)
	_test_join()
	await _test_reset(mode)
	await _test_tide(mode)
	_ok(_errors.list.is_empty(), "bez błędów skryptu (%d) %s" % [_errors.list.size(), str(_errors.list.slice(0, 2))])
	_end()

func _end() -> void:
	print("[LEECH-VIEW] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _test_shader() -> void:
	var code: String = ((_model().get("_mats") as Array)[0] as ShaderMaterial).shader.code
	_ok(code.contains("FRONT_FACING == (determinant(mat3(MODEL_MATRIX)) < 0.0)") and not code.contains("if (!FRONT_FACING)"),
		"odbita w lewo nie odwraca normalnych (warunek z wyznacznika macierzy)")
	_ok(is_zero_approx(float(((_model().get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter("eye_glow"))), "żółta skóra nie świeci (eye_glow 0)")

func _test_modes(mode: Dictionary) -> void:
	for nm in ["WIND", "UP", "GRAB"]:
		_hold(int(mode[nm]))
		await _frames(3)
		_ok(_shown(), "tryb %s: model widoczny" % nm)
		await _frames(2)
	_hold(int(mode["SUB"]))
	_b.set("_anim", "")
	await _frames(3)
	_ok(not _shown(), "pod wodą po wynurzeniu: modelu nie widać")

func _bend() -> float:
	return (((_model().get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter("p0") as Vector4).y

func _test_hits(mode: Dictionary) -> void:
	for nm in ["UP", "GRAB"]:
		_hold(int(mode[nm]))
		await _frames(30)
		var rest := _bend()
		var rest_min := rest
		for i in 40:                                              # własne kołysanie trybu bez trafień
			await process_frame
			rest_min = minf(rest_min, _bend())
		var seq := int(_b.view_info()["hit_seq"])
		var low := INF
		_b.set("hp", float(_b.get("max_hp")))
		for i in 30:
			if i % 5 == 0:                                        # seria: kula co ok. 0,08 s
				_b.call("take_hit", {"amount": 1.0, "pos": _b.global_position, "dir": Vector2.RIGHT, "w": 0})
				_b.set("_grab_dmg", 0.0)
			await process_frame
			low = minf(low, _bend())
		_ok(int(_b.get("mode")) == int(mode[nm]), "tryb %s trzymany do końca próby" % nm)
		_ok(int(_b.view_info()["hit_seq"]) > seq and low < rest_min - 0.10, "trafienie w %s: szarpnięcie w tył (zgięcie %.2f, bez trafień najmniej %.2f)" % [nm, low, rest_min])
	# tuż po wynurzeniu: nakładka ataku nie może zablokować reakcji
	_hold(int(mode["WIND"]))
	await _frames(6)
	_b.set("_react_cd", 0.0)
	_b.call("_surface")
	_b.set("_t_mode", 99.0)
	await _frames(2)
	_b.call("take_hit", {"amount": 1.0, "pos": _b.global_position, "dir": Vector2.RIGHT, "w": 0})
	await _frames(3)
	_ok(String(_model().get("_clip")) == "hit", "trafienie 2 klatki po wynurzeniu daje reakcję (nakładka „%s”)" % String(_model().get("_clip")))
	_hold(int(mode["SUB"]))
	_b.set("_anim", "")

func _test_colour(mode: Dictionary) -> void:
	_hold(int(mode["UP"]))
	_b.set("phase", 3)
	for frac in [0.30, 0.10]:
		_b.set("hp", float(_b.get("max_hp")) * float(frac))
		var top := 0.0
		var rim := 0.0
		var low := 1.0
		for i in 40:
			await process_frame
			_b.set("_flash", 0.0)
			var mat := (_model().get("_mats") as Array)[0] as ShaderMaterial
			var c: Variant = mat.get_shader_parameter("mod")
			var v := Vector3(c.r, c.g, c.b) if c is Color else Vector3(c.x, c.y, c.z)
			top = maxf(top, maxf(v.x, maxf(v.y, v.z)))
			rim = maxf(rim, float(mat.get_shader_parameter("flare")))
			low = minf(low, minf(v.x, minf(v.y, v.z)))
		_ok(top <= 1.001, "faza 3, %d%% HP: ciało nie świeci kolorem (najwyższa składowa %.2f)" % [int(frac * 100.0), top])
		_ok(low < 0.8, "faza 3, %d%% HP: skóra zakrwawiona, do odróżnienia od fazy 1 (najniższa składowa %.2f)" % [int(frac * 100.0), low])
		_ok((rim > 0.2) == (frac < 0.15), "faza 3, %d%% HP: obwódka furii %.2f" % [int(frac * 100.0), rim])
	_b.set("phase", 1)
	_b.set("hp", float(_b.get("max_hp")))
	_hold(int(mode["SUB"]))
	_b.set("_anim", "")
	await _frames(3)

func _fx_root() -> Node3D:
	return ((_v.get("_leechfx") as Dictionary)[_b.get_instance_id()] as Array)[1]

func _test_shadow(mode: Dictionary) -> void:
	for dir in [-1.0, 1.0]:
		for i in 40:
			_b.global_position.x += 2.0 * dir
			await process_frame
		var head: float = (_fx_root().get_node("Head") as Node3D).position.x
		_ok(signf(head) == dir, "cień płynący w %s ma głowę z przodu (%.2f m)" % ["lewo" if dir < 0.0 else "prawo", head])
	_b.set("revealed", false)
	_b.set("_show", 0.0)
	_b.set("_wind_t", 0.0)
	_b.set("mode", int(mode["WIND"]))
	var first := float((_b.call("fx_state") as Array)[2])
	_ok(first <= 0.05, "zapowiedź w ciemności: cień narasta, nie skacze (pierwsza klatka %.2f)" % first)
	_hold(int(mode["SUB"]))
	await _frames(2)

func _test_water(mode: Dictionary) -> void:
	var mats: Dictionary = (load("res://scripts/arsenal.gd") as Script).get("Mat")
	_hold(int(mode["SUB"]))
	var info := {"amount": 1.0, "pos": _b.global_position, "dir": Vector2.RIGHT, "w": 0}
	_b.set("revealed", false)
	var dark := int((_b.call("take_hit", info) as Dictionary)["mat"])
	_b.set("revealed", true)
	var lit := int((_b.call("take_hit", info) as Dictionary)["mat"])
	_ok(dark == int(mats["WATER"]) and lit == int(mats["FLESH"]), "kula w ciemną wodę: plusk (materiał %d), w oświetlony cień: ciało (%d)" % [dark, lit])
	await _frames(1)

func _test_spit(mode: Dictionary) -> void:
	_hold(int(mode["SUB"]))
	for a in get_nodes_in_group("acid"):
		a.queue_free()
	await _frames(2)
	_b.set("_spit_aim", _p.global_position)
	var t0 := Time.get_ticks_msec()
	_b.call("_spit")
	var early := false
	var from := Vector2.INF
	for i in 120:
		await process_frame
		var globs := get_nodes_in_group("acid").filter(func(a: Node) -> bool: return not a.is_queued_for_deletion())
		if not globs.is_empty():
			early = float(Time.get_ticks_msec() - t0) / 1000.0 < float(_b.get("SPIT_RELEASE")) * 0.8
			from = (globs[0] as Node2D).global_position - _b.global_position
			break
	_ok(from.is_finite() and not early and from.y < -30.0 and absf(from.x) > 12.0, "kwas z paszczy po %.2f s, nie od razu (z %s)" % [float(_b.get("SPIT_RELEASE")), str(from.round())])
	for a in get_nodes_in_group("acid"):
		a.queue_free()
	_hold(int(mode["SUB"]))

## Pierwszy stan od serwera u dołączającego: osobna Pijawka poza sceną gry, `_sync` wołany jak z sieci.
func _test_join() -> void:
	var state: Dictionary = _b.get("State")
	for dead in [true, false]:
		var j: Node2D = (load("res://scripts/leech.gd") as Script).new()
		root.add_child(j)
		j.remove_from_group("boss")
		j.remove_from_group("enemies")
		if dead:
			j.call("_sync", int(state["DEAD"]), 0.0, 1300.0, 2, true, 3, 0.0, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 0, 0.0)
			_ok(not j.visible and bool(j.view_info()["hidden"]) and float((j.call("fx_state") as Array)[0]) == 0.0, "dołączenie po śmierci: ani ciała, ani kręgów")
		else:
			j.call("_sync", int(state["AWAKE"]), 900.0, 1300.0, 0, false, 2, 0.0, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 2, 1.5)
			_ok(String(j.get("surge_state")) == "on" and float(j.call("surge_level")) > 0.95, "dołączenie w trakcie fali: woda stoi wysoko (%.2f)" % float(j.call("surge_level")))
			j.call("_sync", int(state["AWAKE"]), 900.0, 1300.0, 0, false, 2, 0.0, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 1, 0.1)
			_ok(String(j.get("surge_state")) == "on", "potem rządzą zdarzenia: spóźniony stan nie cofa fali")
			var sides: Array = []
			for fl in [-1, 1]:
				j.call("_sync", int(state["AWAKE"]), 900.0, 1300.0, 0, false, 2, 0.0, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 0, 0.0, fl)
				sides.append(j.get("_face_left"))
			_ok(sides == [true, false], "zwrot przychodzi z serwera (%s)" % str(sides))
		j.queue_free()

## Fala przerwana śmiercią albo porażką: opada w SURGE_FALL od poziomu, na którym stała, i znika pasek ostrzeżenia.
func _test_tide(mode: Dictionary) -> void:
	var hud := _m.get_node("UI/HUD")
	for c in [["warn", 0.5], ["on", 0.3], ["on", 2.0]]:
		_b.call("reset_enemy")
		_b.call("awaken")
		_hold(int(mode["UP"]))
		_b.set("phase", 2)
		_b.set("surge_state", c[0])
		_b.set("_surge_t", c[1])
		await _frames(2)
		var before := float(_b.call("surge_level"))
		var bar: Variant = hud.call("_tide_boss")
		_b.call("_hit", 99999.0, true)
		var after := float(_b.call("surge_level"))
		_ok(bar != null and hud.call("_tide_boss") == null and after <= before + 0.02, "śmierć w fali „%s” %.1f s: pasek znika, woda nie podskakuje (%.2f → %.2f)" % [c[0], c[1], before, after])
		await create_timer(float(_b.get("SURGE_FALL")) + 0.4).timeout
		_ok(String(_b.get("surge_state")) == "idle" and is_zero_approx(float(_b.call("surge_level"))), "… i opada do końca (stan %s)" % String(_b.get("surge_state")))
	_b.call("reset_enemy")
	_b.call("awaken")
	_b.set("surge_state", "on")
	_b.call("reset_enemy")
	_ok(String(_b.get("surge_state")) == "idle", "porażka w czasie fali: woda znika")

func _test_reset(mode: Dictionary) -> void:
	_hold(int(mode["UP"]))
	await _frames(4)
	_b.call("reset_enemy")
	await _frames(4)
	_ok(not _shown(), "po porażce (reset w wynurzeniu): modelu nie widać")
	_b.call("awaken")
	_b.call("resume_phase", 2)
	_b.set("_cd", 99.0)
	_b.set("_surge_cd", 9999.0)
	await _frames(4)
	_ok(not _shown(), "wznowiona od fazy 2: modelu nie widać")
	_hold(int(mode["UP"]))
	await _frames(4)
	_b.call("_hit", 99999.0, true)
	await _frames(6)
	_ok(_shown(), "śmierć: model widoczny (tonie na oczach)")
	await create_timer(2.0).timeout
	_ok(not _b.visible and is_zero_approx(float(_b.get("_light").energy)), "2 s po śmierci: ciało zniknęło, światło zgaszone (%.2f)" % float(_b.get("_light").energy))
