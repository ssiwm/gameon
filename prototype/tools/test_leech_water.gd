extends SceneTree
## Woda areny Pijawki (leech_water.gd, raport Pijawka-AAA etap 3a). Prawdziwa scena B1 z widokiem 3D bez okna; stan czytany z parametrów shaderów:
##  - tafla basenu ma część bossa, a woda 1.1–1.3 nie (ten sam kod shadera co bez niej); żaden znacznik wstawki nie zostaje w kodzie;
##  - w ciemności widać same kręgi, w świetle sylwetkę; drugi punkt zasadzki i wzburzona woda wokół wynurzonej włączają się wtedy, kiedy trzeba;
##  - sylwetka, oczy i zapowiedź narastają i gasną w kilku klatkach, bez skoku, a zapowiedź w ciemności widać od razu;
##  - wynurzenie, nurkowanie i uwolnienie ofiary dają plusk w miejscu ciała; po uwolnieniu kręgi i sylwetka dopływają, nie skaczą o 60 px;
##  - kula w wodę zostawia krąg, na brzegu nie; 2 s ciągłego ognia nie wypychają plusku ciała; krew rozchodzi się w wodzie, a łuski, szczątki i bryły toną;
##  - flara na wodzie rozjaśnia muł wokół siebie (na jego tle widać sylwetkę), a na brzegu i na kładce nie;
##  - fala: wysokość ze `surge_level`, zasięg dokładnie jak strefa zalewu, znika po opadnięciu; na brzegu zostaje mokry ślad i wysycha;
##    plusk, korona i krople są na jej tafli, a nie na dnie, kroki po dnie nie pluskają na niej; kręgi basenu pod nią gasną, znacznik kwasu rysuje się po niej;
##  - od zapowiedzi do opadnięcia poziom zmienia się bez skoku i ani na klatkę nie spada do zera (w chwili uderzenia `surge_level` zaczyna od nowa);
##  - korona i piana idą za nurkującą, która od razu płynie; początek fali nie kasuje plusków ciała;
##  - porażka w czasie fali i walka po śmierci bossa: w nowej nie ma plusków, krwi ani mokrego brzegu z poprzedniej.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_leech_water.gd -- --host --nobot --mission=z1_b1 --view3dheadless --port=24919
##   → ostatni wiersz: [LEECH-WATER] PASS / FAIL (n)
const PX := 1.8 / 22.0
var _fails := 0
var _m: Node
var _b: Node2D
var _p: Node2D
var _v: Node
var _w: Node
var _mode := {}
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[LEECH-WATER] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	(load("res://scripts/sprites.gd") as Script).set("newmon", true)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _u(nm: String) -> Variant:
	return ((_w.get("_mats") as Array)[-1] as ShaderMaterial).get_shader_parameter(nm)

func _hold(mode: String) -> void:
	_b.set("mode", int(_mode[mode]))
	_b.set("_grab_victim", null)
	_b.set("_t_mode", 99.0)
	_b.set("_cd", 99.0)

## Ostatni plusk z tablicy shadera (x, czas, siła, rodzaj) i ile ich było.
func _events() -> Array:
	return Array(_w.get("_ev") as PackedVector4Array).filter(func(e: Vector4) -> bool: return e.z > 0.0)

func _wipe() -> void:
	var e := PackedVector4Array()
	e.resize(int(_w.get("EVENTS")))
	_w.set("_ev", e)
	_w.set("_ev_body", 0)
	_w.set("_ev_hit", 0)
	_w.set("_ev_hit_t", -10.0)

func _run() -> void:
	await _frames(90)
	_b = get_first_node_in_group("boss")
	for q in get_nodes_in_group("players"):
		if not bool(q.get("is_bot")):
			_p = q
	_v = _m.find_child("View3D", true, false)
	if _b != null and _v != null and (_v.get("_leechfx") as Dictionary).has(_b.get_instance_id()):
		_w = ((_v.get("_leechfx") as Dictionary)[_b.get_instance_id()] as Array)[2]
	if _b == null or _p == null or _v == null or _w == null:
		_ok(false, "scena: boss %s, gracz %s, widok %s, woda %s" % [_b, _p, _v, _w])
		_end()
		return
	root.get_node("Director").set_process(false)
	_p.set("global_position", Vector2(_b.global_position.x - 120.0, 27.0 * 16.0 - 1.0))
	_p.set("_invuln", 999.0)
	_mode = _b.get("Mode")
	get_first_node_in_group("mission").call("_start_boss")
	_b.set("_minion_t", 9999.0)
	_b.set("_surge_cd", 9999.0)
	_b.set("_cd", 99.0)
	await _frames(20)
	_test_code()
	await _test_surface()
	await _test_smooth()
	await _test_mirror()
	await _test_splash()
	await _test_follow()
	await _test_release()
	await _test_things()
	await _test_flare()
	await _test_tide()
	await _test_tide_level()
	await _test_tide_top()
	await _test_restart()
	_ok(_errors.list.is_empty(), "bez błędów skryptu (%d) %s" % [_errors.list.size(), str(_errors.list.slice(0, 2))])
	_end()

func _end() -> void:
	print("[LEECH-WATER] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _test_code() -> void:
	var l3 := load("res://scripts/level3d.gd") as Script
	var liquid := load("res://scripts/liquid3d.gd") as Script
	var arena: String = liquid.call("liquid_top_code", true, true)
	var plain: String = liquid.call("liquid_top_code", true)
	var pool: Array = _w.get("_pool")
	_ok(not pool.is_empty() and pool.all(func(m: ShaderMaterial) -> bool: return m.shader.code == arena), "tafla basenu B1 ma część bossa (%d materiałów)" % pool.size())
	_ok(arena.contains("lx_all(p)") and arena.contains("lx_albedo(wat, lx)") and arena.contains("+ lx.tilt;") and not plain.contains("lx"), "shader wody bez bossa nie ma ani jednego jego parametru")
	for id: String in ["z1_m1", "z1_m2", "z1_m3"]:
		var rows: Array = (load("res://scripts/maps/%s.gd" % id) as Script).get_script_constant_map()["MAP"]
		var tmp := Node3D.new()
		liquid.call("build_liquids", tmp, l3.call("sky_edges", rows))
		var water := tmp.get_children().filter(func(n: Node) -> bool: return String(n.name).begins_with("LiquidTop_~"))
		_ok(not water.is_empty() and water.all(func(n: Node) -> bool: return ((n as MeshInstance3D).material_override as ShaderMaterial).shader.code == plain), "%s: woda bez części bossa (%d tafli)" % [id, water.size()])
		tmp.free()
	var left: Array = []
	for m: ShaderMaterial in (_w.get("_mats") as Array) + (_w.get("_wet_mi") as Array).map(func(n: MeshInstance3D) -> Material: return n.material_override) \
			+ (_w.get("_crowns") as Array).map(func(c: Array) -> Material: return (c[0] as MeshInstance3D).material_override):
		var rx := RegEx.create_from_string("//(COMMON|WATER|LOOK|TIDE|BODY|VEIL|SURF|RIPPLE|LEECH_\\w+)|[A-Z]_C\\b|/\\*LEECH")
		var hit := rx.search(m.shader.code)
		if hit != null:
			left.append(hit.get_string())
	_ok(left.is_empty(), "żaden znacznik wstawki nie został w kodzie %s" % str(left))

func _test_surface() -> void:
	_b.set_physics_process(false)
	_hold("SUB")
	_b.set("revealed", false)
	_b.set("_show", 0.0)
	await _frames(30)
	var dark: Vector4 = _u("lx_b")
	for i in 20:                                                   # odsłonięta cały czas (w grze trzyma ją światło)
		_b.set("_show", 1.0)
		await process_frame
	var lit: Vector4 = _u("lx_b")
	_ok(dark.x > 0.5 and dark.z == 0.0 and lit.z > 0.9, "pod wodą w ciemności same kręgi (%.2f, sylwetka %.2f), w świetle sylwetka (%.2f)" % [dark.x, dark.z, lit.z])
	_ok(lit.x > 0.2 and lit.x < dark.x * 0.7, "kręgi nie zasłaniają sylwetki: w świetle słabsze (%.2f → %.2f)" % [dark.x, lit.x])
	_b.set("_show", 0.0)
	_hold("WIND")
	_b.set("second_x", _b.global_position.x - 120.0)
	await _frames(20)
	var a: Vector4 = _u("lx_a")
	var two: Vector4 = _u("lx_c")
	_ok(absf(a.x - _b.global_position.x * PX) < 0.05 and absf(two.x - (_b.global_position.x - 120.0) * PX) < 0.05 and two.y > 0.9 and (_u("lx_b") as Vector4).w == 1.0, "zapowiedź w fazie 3: kręgi przy Pijawce, wir w drugim punkcie")
	_b.set("second_x", _b.global_position.x + 20.0)
	await _frames(20)
	var close := (_u("lx_c") as Vector4).y
	_ok(close == 0.0, "drugi punkt tuż przy Pijawce: bez wiru, same jej kręgi (%.2f)" % close)
	await _geyser()
	await _second_shore()
	_hold("WIND")
	_b.set("second_x", -1.0)
	_hold("UP")
	await _frames(40)
	var churn := (_u("lx_d") as Vector4).z
	_ok((_u("lx_c") as Vector4).y == 0.0 and churn > 0.9 and (_u("lx_b") as Vector4).w == 0.0, "wynurzona: drugi punkt gaśnie, woda wokół ciała wzburzona (%.2f)" % churn)
	_hold("SUB")
	_b.set("_anim", "")
	await _frames(40)
	_ok((_u("lx_d") as Vector4).z == 0.0, "pod wodą tafla się uspokaja")
	# smuga: rośnie w ruchu, znika w miejscu
	for i in 60:
		_b.global_position.x += 1.0
		await process_frame
	var run := (_u("lx_d") as Vector4).x
	await _frames(120)
	_ok(run > 1.5 and (_u("lx_d") as Vector4).x < 0.1, "smuga za płynącą (%.1f m), w bezruchu znika" % run)
	_b.set_physics_process(true)

## Pełny obieg w świetle: pod wodą → zapowiedź → wynurzona → nurkowanie. Zegar testu ma stałe 1/60 s.
func _test_smooth() -> void:
	_b.set_physics_process(false)
	_hold("SUB")
	_b.set("_show", 0.0)
	_b.set("revealed", false)
	await _frames(40)
	var jump := {"sylwetka": 0.0, "oczy": 0.0, "zapowiedź": 0.0, "drugi punkt": 0.0}
	var at := func() -> Array: return [(_u("lx_b") as Vector4).z, (_u("lx_d") as Vector4).y, (_u("lx_b") as Vector4).w, (_u("lx_c") as Vector4).y]
	var last: Array = at.call()
	var seen := {}
	for c in [["dark_wind", "WIND", false, 30], ["up", "UP", true, 30], ["sub", "SUB", true, 40], ["wind", "WIND", true, 30], ["up2", "UP", true, 30]]:
		_hold(c[1])
		_b.set("second_x", _b.global_position.x - 120.0 if String(c[1]) == "WIND" else -1.0)
		for i in int(c[3]):
			_b.set("revealed", c[2])
			await process_frame
			var now: Array = at.call()
			for k in 4:
				jump[jump.keys()[k]] = maxf(jump[jump.keys()[k]], absf(float(now[k]) - float(last[k])))
			if String(c[0]) == "dark_wind" and i == 4:
				seen["zapowiedź po 5 klatkach"] = now[0]
			last = now
		seen[c[0]] = last
	_ok(jump.values().all(func(j: float) -> bool: return j > 0.0 and j <= 0.26), "sylwetka, oczy i zapowiedź bez skoku: największa zmiana na klatkę %s" % str(jump))
	_ok(float(seen["zapowiedź po 5 klatkach"]) > 0.6 and seen["up"] == [0.0, 0.0, 0.0, 0.0] and float(seen["sub"][0]) > 0.9 and float(seen["sub"][1]) > 0.9 and seen["up2"] == [0.0, 0.0, 0.0, 0.0],
		"… zapowiedź w ciemności widać od razu (%.2f po 5 klatkach), wynurzona nie ma cienia, a po nurkowaniu cień i oczy wracają" % float(seen["zapowiedź po 5 klatkach"]))
	_b.set("revealed", false)
	_b.set_physics_process(true)

## Kręgi przy końcu basenu odbijają się od brzegu: inaczej zapowiedź z samego skraju traciła w ciemności prawie połowę światła.
func _test_mirror() -> void:
	_b.set_physics_process(false)
	var home := _b.position.x
	var x0 := float(_b.get("pool_x0"))
	var x1 := float(_b.get("pool_x1"))
	var got := {}
	for c in [["środek", (x0 + x1) * 0.5, false], ["zachód", x0 + 14.0, false], ["wschód", x1 - 14.0, false], ["wschód w fali", x1 - 14.0, true]]:
		_b.position.x = c[1]
		_hold("WIND")
		_b.set("surge_state", "on" if c[2] else "idle")
		_b.set("_surge_t", 2.0)
		await _frames(30)
		var e: Vector4 = _u("lx_e")
		got[c[0]] = [snappedf(e.x / PX, 0.1), snappedf(e.y / maxf((_u("lx_b") as Vector4).x, 0.01), 0.01)]
	_ok(got["środek"][1] == 0.0 and absf(got["zachód"][0] - (x0 - 14.0)) < 0.2 and got["zachód"][1] > 0.95 and absf(got["wschód"][0] - (x1 + 14.0)) < 0.2 and got["wschód"][1] > 0.95
		and got["wschód w fali"][1] == 0.0, "kręgi odbijają się od końca basenu (miejsce px, siła): %s, basen %.0f–%.0f" % [str(got), x0, x1])
	_b.set("surge_state", "idle")
	_b.position.x = home
	_hold("SUB")
	await _frames(20)
	_b.set_physics_process(true)

## Drugi punkt pod graczem stojącym na brzegu, z Pijawką daleko i tuż przy końcu basenu. Kogo sięga cios, a nie jej własna paszcza, ten ma pod nogami
## wodę wylaną z basenu, a cios słup wody walący się na brzeg i błysk piany. Wir jest przy końcu basenu, chyba że zlałby się z kręgami Pijawki.
## W fali woda stoi też na brzegu, więc wir i gejzer są dokładnie tam, gdzie padnie cios.
func _second_shore() -> void:
	var home := _b.position.x
	var ends := [float(_b.get("pool_x0")), float(_b.get("pool_x1"))]
	var reach := float(_b.get("SHORE_REACH"))
	var bite := float(_b.get("STRIKE_HALF_X")) + float(_b.get("SHORE_LUNGE"))
	var bad := []
	var n := 0
	for tide: bool in [false, true]:
		for k in 2:
			var out := -1.0 if k == 0 else 1.0
			for back: float in [200.0, 45.0, 34.0, 30.0, 20.0, 10.0]:   # 34: cios daleko, a wir przy końcu basenu ledwo osobno od jej kręgów
				for far: float in [0.0, 10.0, 30.0, reach]:
					# wybrany gracz stoi najmniej SECOND_STRIKE_MIN_DX od Pijawki; losowy punkt, przycięty do końca basenu, bywa bliżej (far 0)
					if far > 0.0 and back + far < float(_b.get("SECOND_STRIKE_MIN_DX")) or tide and back == 45.0:
						continue
					n += 1
					_b.position.x = float(ends[k]) - out * back
					_hold("SUB")
					_b.set("second_x", -1.0)
					_b.set("surge_state", "on" if tide else "idle")
					_b.set("_surge_t", 2.0)
					await _frames(40)
					var at := float(ends[k]) + out * far
					_hold("WIND")
					_b.set("second_x", at)
					await _frames(18)                                          # najkrótsza zapowiedź: furia na HARD, 0,31 s
					var c: Vector4 = _u("lx_c")
					var spot := at if tide else float(ends[k]) - out * float(_b.get("SECOND_IN"))
					var whirl := tide and absf(at - _b.position.x) >= float(_b.get("SECOND_SEEN")) or not tide and absf(spot - _b.position.x) >= float(_b.get("SECOND_SEEN")) - float(_b.get("SECOND_IN"))
					var sheet := [_spill(0), _spill(1)]
					var mine: Vector4 = sheet[k]
					var dry := (sheet[1 - k] as Vector4).x < 0.01
					var told := mine.x < 0.01 if tide else mine.x > 0.85 and absf(mine.y - (far + bite) * PX) < 0.05 and absf(mine.z - far * PX) < 0.05
					_wipe()
					for q: Array in _w.get("_crowns"):
						q[1] = q[2]
					await _frames(2)
					_b.call("_event", "surface2", 0, false, at)
					await _frames(2)
					var tall := (_w.get("_crowns") as Array).filter(func(q: Array) -> bool: return (q[0] as Node3D).visible and absf((q[0] as Node3D).position.x - spot * PX) < 0.05 and _crown_u(q, "tall") == 1.0 and signf(_crown_u(q, "lean")) == (0.0 if tide else out))
					var e: Vector4 = _u("lx_e")
					if not told or not dry or absf(c.y - float(whirl)) > 0.1 or (whirl and absf(c.x - spot * PX) > 0.05) or tall.size() != 1 or e.w < 0.8 or absf(e.z - spot * PX) > 0.05:
						bad.append("%s %s, Pijawka %.0f px od końca, cios +%.0f px: woda na brzegu %s, wir %.2f w %.0f px, gejzerów %d, błysk %.2f" % ["fala" if tide else "bez fali", "zachód" if k == 0 else "wschód", back, far, str(mine), c.y, c.x / PX, tall.size(), e.w])
	_ok(bad.is_empty() and n >= 50, "drugi punkt pod graczem na brzegu (%d ustawień): woda na brzegu albo wir w miejscu ciosu, gejzer i błysk %s" % [n, str(bad)])
	# w zapowiedzi fali woda na brzegu jest jeszcze płytka i faluje: gejzer ma być w każdej chwili, a woda z zapowiedzi drugiego punktu gaśnie, nie znika
	_b.position.x = float(ends[1]) - 60.0
	_b.set_physics_process(false)
	_b.set("surge_state", "idle")
	_hold("WIND")
	_b.set("second_x", float(ends[1]) + reach)
	await _frames(20)
	_b.set("surge_state", "warn")
	_b.set("_surge_t", 0.0)
	await _frames(3)
	var fade := _spill(1).x
	var none := []
	for i in 21:
		_b.set("_surge_t", 0.1 * float(i + 1))
		for q: Array in _w.get("_crowns"):
			q[1] = q[2]
		await _frames(2)
		_b.call("_event", "surface2", 0, false, float(ends[1]) + reach)
		await _frames(2)
		if (_w.get("_crowns") as Array).filter(func(q: Array) -> bool: return (q[0] as Node3D).visible and _crown_u(q, "tall") == 1.0).size() != 1:
			none.append(0.1 * float(i + 1))
	_ok(none.is_empty() and fade > 0.8 and fade < 1.0, "zapowiedź fali: gejzer na brzegu w każdej z 21 chwil (bez niego: %s), a woda z zapowiedzi drugiego punktu gaśnie (po 3 klatkach %.2f)" % [str(none), fade])
	_b.set_physics_process(true)
	# spływanie sprawdzam po ciosie bez fali: chwilę zostaje, potem znika
	_b.set("surge_state", "idle")
	_b.position.x = float(ends[1]) - 60.0
	_hold("WIND")
	_b.set("second_x", float(ends[1]) + 20.0)
	await _frames(40)
	var full := _spill(1).x
	_b.call("_event", "surface2", 0, false, float(ends[1]) + 20.0)
	_hold("SUB")
	_b.set("second_x", -1.0)
	await _frames(6)
	var left := _spill(1).x
	await _frames(54)
	_ok(full > 0.99 and left > 0.5 and _spill(0).x < 0.01 and _spill(1).x < 0.01 and (_u("lx_e") as Vector4).w < 0.01, "po ciosie woda spływa z brzegu (%.2f, po 0,1 s %.2f, po 1 s %.2f), a błysk gaśnie" % [full, left, _spill(1).x])
	_wipe()
	_b.position.x = home
	await _frames(20)

func _spill(side: int) -> Vector4:
	return ((_w.get("_wet_mi") as Array)[side] as MeshInstance3D).material_override.get_shader_parameter("spill")

func _crown_u(k: Array, nm: String) -> float:
	return float(((k[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter(nm))

## Drugi punkt zasadzki uderza słupem wody w swoim miejscu; tuż przy Pijawce zostaje zwykły plusk.
func _geyser() -> void:
	var got := {}
	for dx: float in [-120.0, 20.0]:
		_wipe()
		for k: Array in _w.get("_crowns"):
			k[1] = k[2]
		await _frames(2)
		_b.set("second_x", -1.0)                                       # stan po zdarzeniu potrafi przyjść wcześniej: miejsce niesie samo zdarzenie
		_b.call("_event", "surface2", 0, false, _b.global_position.x + dx)
		await _frames(2)
		var there := (_w.get("_crowns") as Array).filter(func(k: Array) -> bool: return (k[0] as Node3D).visible and absf((k[0] as Node3D).position.x - (_b.global_position.x + dx) * PX) < (0.05 if dx < 0.0 else 30.0 * PX))      # plusk przy ciele idzie za ciałem
		got[dx] = [there.size(), there.filter(func(k: Array) -> bool: return float(((k[0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("tall")) == 1.0).size()]
	await _frames(int(ceil(float(_w.get("GEYSER_LIFE")) * 60.0)) + 4)
	_ok(got[-120.0] == [2, 1] and got[20.0] == [1, 0] and (_w.get("_crowns") as Array).all(func(k: Array) -> bool: return not (k[0] as Node3D).visible),
		"drugi punkt: plusk i gejzer na miejscu, przy samej Pijawce tylko plusk (%s), potem opadają" % str(got))
	_wipe()

func _test_splash() -> void:
	_b.set_physics_process(false)                                  # stoi, więc miejsce plusku porównuję z jej położeniem
	for c in [["surface", 1.0], ["dive", 0.0], ["dragged", 0.0], ["spit", 0.0]]:
		_hold("SUB")
		await _frames(3)
		_wipe()
		_b.call("_event", c[0])
		await _frames(2)
		var ev := _events().filter(func(e: Vector4) -> bool: return e.w == 1.0)
		var up := (_w.get("_crowns") as Array).filter(func(k: Array) -> bool: return (k[0] as Node3D).visible and absf((k[0] as Node3D).position.x - _b.global_position.x * PX) < 0.05)
		_ok(ev.size() == 1 and _events().size() == 1 and absf((ev[0] as Vector4).x - _b.global_position.x * PX) < 0.05 and not up.is_empty() and _u("lx_ev") == _w.get("_ev"), "„%s”: jeden plusk ciała i korona wody w jego miejscu" % c[0])
		await _frames(60)
	_ok((_w.get("_crowns") as Array).all(func(k: Array) -> bool: return not (k[0] as Node3D).visible), "korony opadły")
	# 2 s serii w wodę obok: plusk ciała (żyje 3 s) zostaje
	var vfx := load("res://scripts/vfx.gd") as Script
	_wipe()
	_b.call("_event", "surface")
	var most := 0
	for i in 40:
		vfx.call("splash", get_first_node_in_group("level"), Vector2(_b.global_position.x + 60.0 + float(i), float(_b.get("surf_y")) - 1.0), 0.6)
		await _frames(3)
		most = maxi(most, _events().filter(func(e: Vector4) -> bool: return e.w == 0.0).size())
	var body := _events().filter(func(e: Vector4) -> bool: return e.w == 1.0)
	_ok(body.size() == 1 and most >= 6, "2 s ciągłego ognia w wodę: %d kręgów naraz, plusk ciała zostaje (%d)" % [most, body.size()])
	_b.set_physics_process(true)
	_hold("SUB")
	_b.set("_anim", "")

## Nurkuje i od razu płynie (w grze ok. 105 px/s): korona i piana idą za ciałem, dopóki jest nad taflą. Pluski fali stoją, gdzie były.
func _test_follow() -> void:
	_b.set_physics_process(false)
	var home := _b.position.x
	_hold("UP")
	await _frames(70)
	_wipe()
	_hold("SUB")
	_b.call("_event", "dive")
	var own := _b.global_position.x * PX
	_b.call("_event", "surge_on")
	_b.set("surge_state", "idle")
	var still: Array = _events().map(func(e: Vector4) -> float: return e.x).filter(func(x: float) -> bool: return absf(x - own) > 0.05)
	var off := 0.0
	var n := 0
	for i in 20:
		_b.position.x += 1.75
		await process_frame
		if not bool(_b.call("above_water")):
			break
		var body: Array = _events().filter(func(e: Vector4) -> bool: return not still.has(e.x))
		var near := INF
		var at := _b.global_position.x * PX + float(_w.get("foot"))              # ciało przecina taflę tam, gdzie stoi podstawa modelu
		for k: Array in _w.get("_crowns"):
			if (k[0] as Node3D).visible:
				near = minf(near, absf((k[0] as Node3D).position.x - at))
		off = maxf(off, maxf(absf((body[0] as Vector4).x - at) if body.size() == 1 else INF, near))
		n += 1
	_ok(n >= 10 and off < 0.2, "nurkująca odpływa, plusk i korona za nią: najwyżej %.2f m od ciała (%d klatek)" % [off, n])
	_ok(still.size() == 4 and still.all(func(x: float) -> bool: return _events().any(func(e: Vector4) -> bool: return e.x == x)), "… a pluski początku fali stoją w miejscu (%d)" % still.size())
	_wipe()
	_b.call("_event", "surface")
	_b.call("_event", "surge_on")
	_b.set("surge_state", "idle")
	_ok(_events().size() == 5, "początek fali nie kasuje plusku ciała (%d plusków)" % _events().size())
	_b.position.x = home
	_hold("SUB")
	_b.set("_anim", "")
	await _frames(70)
	_b.set_physics_process(true)

## Uwolnienie: serwer cofa ją skokiem o 60 px, a na wodzie ma dopłynąć.
func _test_release() -> void:
	_b.set("mode", int(_mode["GRAB"]))
	_b.set("_grab_victim", _p)
	await _frames(1)
	_wipe()
	var from := (_u("lx_a") as Vector4).x / PX
	var x0 := _b.global_position.x
	_b.call("_release", true)
	_b.set("_cd", 99.0)
	var jump := 0.0
	var last := from
	var seen := _events().filter(func(e: Vector4) -> bool: return e.w == 1.0)
	for i in 50:
		await process_frame
		var x := (_u("lx_a") as Vector4).x / PX
		jump = maxf(jump, absf(x - last))
		last = x
	_ok(absf(_b.global_position.x - x0) > 40.0 and jump < 10.0 and absf(last - _b.global_position.x) < 2.0, "uwolnienie: cofnięcie o %.0f px, na tafli najwyżej %.1f px na klatkę" % [absf(_b.global_position.x - x0), jump])
	_ok(seen.size() == 1 and absf((seen[0] as Vector4).x / PX - x0) < 12.0, "… i plusk tam, gdzie było ciało, a nie w nowym miejscu")
	_p.set("grabbed", false)
	_hold("SUB")

func _test_things() -> void:
	var vfx := load("res://scripts/vfx.gd") as Script
	var lvl := get_first_node_in_group("level") as Node2D
	var wet := Vector2(_b.global_position.x + 90.0, float(_b.get("surf_y")) - 1.0)
	var dry := Vector2(float(_b.get("pool_x0")) - 60.0, wet.y)
	_wipe()
	vfx.call("splash", lvl, wet, 0.6)
	var n1 := _events().size()
	for i in 6:                                                    # ta sama klatka: seria śrutu to jeden krąg
		vfx.call("splash", lvl, wet, 0.6)
	var n2 := _events().size()
	_wipe()
	vfx.call("splash", lvl, dry, 0.6)
	_ok(n1 == 1 and n2 == 1 and _events().is_empty(), "kula w basen: krąg (%d), salwa w jednej chwili: jeden (%d), na brzegu: nic (%d)" % [n1, n2, _events().size()])
	var blood: Array = _v.get("_blood")
	var had := blood.size()
	vfx.call("splat", lvl, wet, 6.0)
	var tab = _u("lx_gore")                                        # null, dopóki żadna krew nie trafiła do wody
	var gore: Array = Array(tab).filter(func(g: Vector4) -> bool: return g.w > 0.0) if tab is PackedVector4Array else []
	var pool := blood.size() - had
	vfx.call("splat", lvl, dry, 6.0)
	_ok(pool == 0 and gore.size() == 1 and blood.size() - had == 1 and absf((gore[0] as Vector4).x - wet.x * PX) < 0.05, "krew w basenie rozchodzi się w wodzie (%d), na brzegu leży (%d)" % [gore.size(), blood.size() - had])
	var bits: Array = []
	for at in [wet, dry]:
		bits.append(vfx.call("debris", lvl, (at as Vector2) + Vector2(0.0, -14.0), Vector2(0.0, 20.0), Vector2(3.0, 3.0), Color(0.3, 0.1, 0.1)))
	await _frames(170)
	var vis: Array = bits.map(func(b: RigidBody2D) -> bool: return is_instance_valid(b) and ((_v.get("_casings") as Dictionary)[b.get_instance_id()][1] as Node3D).visible)
	_ok(vis == [false, true], "odłamek w basenie tonie, na brzegu leży (%s)" % str(vis))
	# bryła pre-fraktury: na brzegu przechodzi do gruzu, w basenie nie wraca na taflę
	var rubble := func() -> int:
		var n := 0
		for r: Array in (_v.rubble3d._rubble as Dictionary).values():
			n += int(r[1])
		return n
	var laid: Array = [rubble.call()]
	var gone: Array = []
	for at in [wet, dry]:
		var b: Object = vfx.call("chip", lvl, (at as Vector2) + Vector2(0.0, -14.0), Vector2(0.0, 20.0), 6.0, Color(0.5, 0.5, 0.5), "planks")
		var id := b.get_instance_id()
		b = null
		await _frames(300)
		if is_instance_id_valid(id):                              # jeszcze się kołysze: view3d_rubble.gd `CHUNK_SETTLE_S` liczy zegar komputera, a 300 klatek bez okna trwa krócej
			OS.delay_msec(4200)
			await _frames(4)
		laid.append(rubble.call())
		gone.append(not is_instance_id_valid(id))
	_ok(gone == [true, true] and laid[1] == laid[0] and laid[2] == laid[0] + 1, "bryła z deski w basenie tonie, na brzegu leży w gruzie (%s, zniknęły z sypkich %s)" % [str(laid), str(gone)])

## Flara leżąca na wodzie rozjaśnia muł, na tle którego widać sylwetkę; ta na brzegu i na wysokiej kładce świeci zwykłym światłem sceny.
func _test_flare() -> void:
	var lvl := get_first_node_in_group("level") as Node2D
	var lit := func() -> Array: return Array(_u("lx_fl") as PackedVector4Array).filter(func(f: Vector4) -> bool: return f.z > 0.0)
	var none: int = lit.call().size()
	var x := _b.global_position.x + 60.0
	lvl.call("spawn_flare", Vector2(x, float(_b.get("surf_y")) - 20.0), Vector2.ZERO)
	await _frames(40)
	var got: Array = lit.call()
	var flares := get_nodes_in_group("flares")
	_ok(none == 0 and got.size() == 1 and absf((got[0] as Vector4).x - x * PX) < 0.2 and (got[0] as Vector4).y < 0.4 and (got[0] as Vector4).z > 0.9, "flara na wodzie rozjaśnia muł wokół siebie (%s)" % str(got))
	if not flares.is_empty():
		flares[0].set("life", 1.5)
	await _frames(2)
	got = lit.call()
	_ok(got.size() == 1 and absf((got[0] as Vector4).z - 0.49) < 0.04, "… i gaśnie razem z nią (%s)" % str(got))
	for f in flares:
		f.free()
	lvl.call("spawn_flare", Vector2(float(_b.get("pool_x0")) - 60.0, float(_b.get("surf_y")) - 20.0), Vector2.ZERO)
	lvl.call("spawn_flare", Vector2(x, float(_b.get("surf_y")) - 80.0), Vector2.ZERO)
	await _frames(40)
	_ok(get_nodes_in_group("flares").size() == 2 and lit.call().is_empty(), "flara na brzegu i na wysokiej kładce nie rozjaśnia wody (%s)" % str(lit.call()))
	for f in get_nodes_in_group("flares"):
		f.free()
	var arena: String = (load("res://scripts/liquid3d.gd") as Script).call("liquid_top_code", true, true)
	_ok(arena.contains("ALBEDO * lx_flare(p, 0.0)") and ((_w.get_node("TideTop") as MeshInstance3D).material_override as ShaderMaterial).shader.code.contains("ALBEDO * lx_flare(p, h)"), "światło flary liczy tafla basenu i tafla fali")

func _test_tide() -> void:
	var parts := ["TideTop", "TideFront", "TideVeil"].map(func(nm: String) -> MeshInstance3D: return _w.get_node(nm))
	var shown := func() -> int: return parts.filter(func(n: MeshInstance3D) -> bool: return n.visible).size()
	var h := func() -> float: return float(((parts[1] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("tide_h0"))
	var wet := func() -> float: return float(((_w.get("_wet_mi") as Array)[0].material_override as ShaderMaterial).get_shader_parameter("wet"))
	var fm := (parts[1] as MeshInstance3D).material_override as ShaderMaterial
	var pad := float(_b.get("SURGE_PAD"))
	_ok(shown.call() == 0 and is_zero_approx(wet.call()), "bez fali: ani wody, ani mokrego śladu")
	_ok(absf(float(fm.get_shader_parameter("tide_x0")) - (float(_b.get("pool_x0")) - pad) * PX) < 0.01 and absf(float(fm.get_shader_parameter("tide_x1")) - (float(_b.get("pool_x1")) + pad) * PX) < 0.01,
		"woda sięga dokładnie tam, gdzie strefa zalewu")
	_b.set("phase", 2)
	var full := float(_b.get("SURGE_H")) * PX
	for c in [["warn", 1.0, 0.02, 0.13], ["on", 2.0, 0.98, 1.01]]:
		_b.set("surge_state", c[0])
		_b.set("_surge_t", c[1])
		await _frames(12)
		var k: float = h.call() / full
		_ok(shown.call() == 3 and k > float(c[2]) and k < float(c[3]), "fala „%s”: trzy części wody, wysokość %.2f strefy" % [c[0], k])
	await _frames(20)
	var soaked: float = wet.call()
	_b.call("_event", "surge_off")
	await create_timer(float(_b.get("SURGE_FALL")) + 0.3).timeout
	var after: float = wet.call()
	var gone: int = shown.call()
	_w.set("_wet", 0.02)
	await _frames(60)
	_ok(soaked > 0.99 and gone == 0 and after > 0.9 and is_zero_approx(wet.call()), "po opadnięciu woda znika, brzeg zostaje mokry (%.2f), potem wysycha" % after)
	_b.set("phase", 1)

## Poziom na obrazie klatka po klatce. Długość zapowiedzi zależy od trudności, więc fala uderza w różnych chwilach jej kołysania.
func _test_tide_level() -> void:
	_b.set_physics_process(false)
	_b.set("phase", 2)
	var full := float(_b.get("SURGE_H")) * PX
	var worst := {"warn": 0.0, "on": 0.0, "fall": 0.0}
	var holes := 0
	var rise := INF
	var late := 0.0
	for k in 8:
		var last := 0.0
		for c in [["warn", 1.6 + 0.2 * k], ["on", 1.2], ["fall", float(_b.get("SURGE_FALL"))]]:
			_b.set("surge_state", c[0])
			_b.set("_fall_from", 1.0)
			var n := int(float(c[1]) * 60.0)
			var from := maxi(n - 24, 0) if k > 0 and String(c[0]) == "warn" else 0      # cała zapowiedź raz, potem sama jej końcówka
			for i in range(from, n):
				_b.set("_surge_t", float(i) / 60.0)
				await process_frame
				var h := float(_w.get("_tide_h")) / full
				worst[c[0]] = maxf(worst[c[0]], absf(h - last))
				if String(c[0]) == "on":
					rise = minf(rise, h - last)
					late = maxf(late, float(_b.call("surge_level")) - h)
				if h <= 0.0 and (String(c[0]) == "on" or i > from + 3) and not (String(c[0]) == "fall" and i > 50):
					holes += 1
				last = h
		_b.set("surge_state", "idle")
		await _frames(6)
	_ok(holes == 0 and worst.values().all(func(s: float) -> bool: return s > 0.0 and s <= 0.045), "poziom fali bez skoku i bez zniknięcia: największa zmiana na klatkę %s, klatek bez wody %d" % [str(worst), holes])
	_ok(rise >= 0.0 and late < 0.001 and float(_w.get("_tide_h")) == 0.0, "… po uderzeniu tylko rośnie i nie spóźnia się za obrażeniami (%.3f), po opadnięciu jej nie ma" % late)
	_w.call("clear")
	_b.set("surge_state", "on")
	_b.set("_surge_t", 2.0)
	await _frames(1)
	_ok(float(_w.get("_tide_h")) > full * 0.98, "dołączający w środku fali widzi od razu pełną wodę (%.2f m)" % float(_w.get("_tide_h")))
	_b.set("surge_state", "idle")
	_b.set("phase", 1)
	await _frames(20)
	_b.set_physics_process(true)

## Plusk przy wysokiej wodzie: wszystko na tafli fali.
func _test_tide_top() -> void:
	_b.set_physics_process(false)
	_hold("UP")
	_b.set("phase", 2)
	_b.set("surge_state", "idle")
	await _frames(3)
	var x := _b.global_position.x
	var y0 := -float(_b.get("surf_y")) * PX
	var full := float(_b.get("SURGE_H")) * PX
	var low := float(_w.call("top_at", x))
	var pool_ring := (_u("lx_d") as Vector4).w
	_b.set("surge_state", "on")
	_b.set("_surge_t", 2.0)
	await _frames(3)
	var edge := float(_b.get("pool_x0")) - float(_b.get("SURGE_PAD"))
	var top := float(_w.call("top_at", x))
	var step := 0.0
	var was := float(_w.get("_now"))
	for i in 40:                                                  # skraj w każdej fazie falowania
		_w.set("_now", was + 0.37 * float(i))
		step = maxf(step, float(_w.call("top_at", edge)))
	_w.set("_now", was)
	var front_mat := (_w.get("_front") as MeshInstance3D).material_override as ShaderMaterial
	_ok(front_mat.shader.code.contains("tide_h0 * e - wv * e * clamp("), "tafla fali w shaderze schodzi na skraju do zera tak samo jak `top_at`")
	_ok(low == 0.0 and absf(top - full) < 3.0 * PX and step < 0.001 and float(_w.call("top_at", edge + 8.0)) < full * 0.9, "wysokość tafli: bez fali 0, w środku %.2f m (strefa %.2f m), na skraju %.2f m" % [top, full, step])
	_ok(pool_ring == 0.0 and (_u("lx_d") as Vector4).w == 1.0 and String(_w.get("POOL_OUT")).contains("lx.glow * (1.0 - lx_d.w)"), "kręgi basenu gasną pod falą")
	_wipe()
	var old: Array = (_v.get("_burst_busy") as Array).map(func(e: Array) -> int: return int((e[0] as Node).get_meta("seq", 0)))
	_b.call("_event", "surface")
	var crown_ok := true
	var crowns := 0
	for i in 30:
		await process_frame
		for k: Array in _w.get("_crowns"):
			var mi := k[0] as Node3D
			if mi.visible:
				crowns += 1
				crown_ok = crown_ok and absf(mi.position.y - y0 - float(_w.call("top_at", mi.position.x / PX))) < 0.01
	var drops: Array = []
	for e: Array in _v.get("_burst_busy"):
		var p := e[0] as CPUParticles3D
		if not old.has(int(p.get_meta("seq", 0))) and p.mesh is QuadMesh and (p.mesh as QuadMesh).material is ShaderMaterial:
			drops.append([snappedf(p.position.y - y0, 0.01), snappedf(float(((p.mesh as QuadMesh).material as ShaderMaterial).get_shader_parameter("floor_y")) - y0, 0.01)])
	_ok(crowns >= 25 and crown_ok, "korona wody stoi na tafli fali, nie na dnie (%d klatek)" % crowns)
	_ok(drops.size() >= 3 and drops.all(func(d: Array) -> bool: return float(d[0]) > full * 0.85 and float(d[1]) > full * 0.85), "krople też: start i tafla, na której nikną, %s m nad dnem" % str(drops))
	var vfx := load("res://scripts/vfx.gd") as Script
	var lvl := get_first_node_in_group("level") as Node2D
	var deep := Vector2(x + 90.0, float(_b.get("surf_y")) - 1.0)
	_wipe()
	var seq := int(_v.get("stat_burst_seq"))
	vfx.call("splash", lvl, deep, 0.6)
	var steps := [_events().size(), int(_v.get("stat_burst_seq")) - seq]
	vfx.call("impact", lvl, deep, Vector2.UP, "water")
	var shots := [_events().size(), int(_v.get("stat_burst_seq")) - seq]
	_ok(steps == [0, 0] and shots == [1, 1], "pod falą kroki po dnie nie pluskają na jej tafli %s, kula zostawia na niej krąg %s" % [str(steps), str(shots)])
	for hh: float in [20.0, 62.0]:                                 # na dnie pod falą i tuż nad jej taflą
		lvl.call("spawn_flare", Vector2(x + 60.0, float(_b.get("surf_y")) - hh), Vector2.ZERO)
	await _frames(1)
	var seen := Array(_u("lx_fl") as PackedVector4Array).filter(func(f: Vector4) -> bool: return f.z > 0.0).map(func(f: Vector4) -> float: return f.y)
	_ok(seen.size() == 2 and seen.max() > full and ((_w.get_node("TideTop") as MeshInstance3D).material_override as ShaderMaterial).shader.code.contains("lx_flare(p, h)"), "flara nad falą świeci na jej taflę, a leżąca na dnie z głębi (%s m nad basenem)" % str(seen))
	for f in get_nodes_in_group("flares"):
		f.free()
	var mark := ((_v.get("_leechfx") as Dictionary)[_b.get_instance_id()][1] as Node).get_node("SpitMark") as MeshInstance3D
	var front := (_w.get_node("TideFront") as MeshInstance3D).material_override as Material
	_ok((mark.material_override as Material).render_priority > front.render_priority, "znacznik kwasu rysuje się po wodzie fali, więc widać go w niej")

## Drużyna pada w czasie fali albo zabija bossa i wraca: nowa walka zaczyna się na czystej wodzie.
func _test_restart() -> void:
	var vfx := load("res://scripts/vfx.gd") as Script
	vfx.call("splat", get_first_node_in_group("level"), Vector2(_b.global_position.x, float(_b.get("surf_y")) - 1.0), 6.0)
	await _frames(6)
	var full := func() -> Array: return [_events().size(), Array(_w.get("_gore") as PackedVector4Array).filter(func(g: Vector4) -> bool: return g.w > 0.0).size(),
		int(ceil(float(((_w.get("_wet_mi") as Array)[0].material_override as ShaderMaterial).get_shader_parameter("wet")))), (_w.get("_crowns") as Array).filter(func(k: Array) -> bool: return (k[0] as Node3D).visible).size()]
	_b.set_physics_process(true)
	for dead in [false, true]:
		if dead:
			_b.call("reset_enemy")
			await _frames(3)
			_b.set("state", 1)
			await _frames(3)
			_b.call("_event", "surface")
			vfx.call("splat", get_first_node_in_group("level"), Vector2(_b.global_position.x, float(_b.get("surf_y")) - 1.0), 6.0)
			_w.set("_wet", 1.0)
			await _frames(6)
			_b.set("state", 2)
			await _frames(3)
		var before: Array = full.call()
		_b.call("reset_enemy")
		await _frames(2)
		var after: Array = full.call()
		_ok(before.min() > 0 and after == [0, 0, 0, 0] and _u("lx_ev") == _w.get("_ev") and _u("lx_gore") == _w.get("_gore"), "walka od nowa po %s: pluski, krew, mokry brzeg i korony %s → %s" % ["śmierci bossa" if dead else "porażce", str(before), str(after)])
