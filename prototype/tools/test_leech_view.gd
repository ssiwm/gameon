extends SceneTree
## Pijawka w widoku 3D (raport Pijawka-AAA etap 1). Prawdziwa scena B1 z widokiem 3D bez okna:
##  - model niewidoczny, gdy cała jest pod wodą (uśpiona, obudzona, 0,5 s po nurkowaniu, po powrocie do punktu kontrolnego), widoczny w zapowiedzi,
##    wynurzeniu, przez całą animację nurkowania i przy śmierci; nurkuje raz, także gdy stan z serwera wyprzedzi zdarzenie;
##  - szarpnięcie na trafienie w wynurzeniu i w chwycie (QTE); seria nie zaczyna go od nowa co kulę i nie daje skoku pozy;
##  - zwrócona w lewo nie ma odwróconych normalnych (warunek odbicia w shaderze); kolor fazy i furii nie świeci na ciele, furia ma wąską obwódkę,
##    a zakrwawienie fazy nie znika przy błysku trafienia, w zapowiedzi ani po śmierci;
##  - w chwycie od pierwszej klatki zwrócona do ofiary, także gdy ta stała po drugiej stronie; pluje w stronę znacznika;
##  - cień pod wodą zwrócony tam, dokąd płynie, także przy 30 i 144 FPS; w ciemności cień zapowiedzi narasta płynnie;
##  - rana w miejscu trafienia, trzy rozdarcia w fazie 2; krew nad basenem nie świeci (etap 4);
##  - kula w ciemną wodę to plusk (`Arsenal.Mat.WATER`), nie drewno; kwas wylatuje z paszczy po SPIT_RELEASE także bez okna;
##  - dołączający: martwej Pijawki nie widać i nie da się trafić, trwającą falę widać od razu; zwrot podaje serwer; cofnięcie po uwolnieniu
##    płynne u klienta także, gdy stan przychodzi późno albo przed zdarzeniem;
##  - śmierć i porażka kończą falę (woda opada, pasek HUD znika), przerwana fala nie podskakuje; światło bossa gaśnie razem z ciałem.
## Arkusz HD jak w grze (bez okna gra wczytuje klasyczny, bez animacji nurkowania i plucia). Stały krok klatki, czasy liczone z klatek.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_leech_view.gd -- --host --nobot --mission=z1_b1 --view3dheadless --port=24913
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
	(load("res://scripts/sprites.gd") as Script).set("newmon", true)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)      # bez hitstopu: trwa w czasie zegara, więc na szybkiej maszynie zjadał klatki, które liczy test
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
	await _test_dive(mode)
	await _test_runoff(mode)
	await _test_first_packet(mode)
	await _test_hits(mode)
	await _test_grab_side(mode)
	await _test_colour(mode)
	await _test_shadow(mode)
	await _test_water(mode)
	await _test_wounds(mode)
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
	_ok(is_zero_approx(float(((_model().get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter("eye_glow"))), "żółta skóra nie świeci (eye_glow 0)")
	_ok(code.contains(String(_model().get("LEECH_FLARE_EDGE"))), "obwódka furii liczona od osi ciała naprawdę trafiła do shadera")

func _test_modes(mode: Dictionary) -> void:
	for nm in ["WIND", "UP", "GRAB"]:
		_hold(int(mode[nm]))
		await _frames(3)
		_ok(_shown(), "tryb %s: model widoczny" % nm)
		await _frames(2)
	_b.set("_face_left", true)
	await _frames(2)
	_ok(_model().scale.x > 0.0 and float(_model().get("_leech").call("value", "side")) > 0.0, "zwrócona w lewo obraca się, a nie odbija lustrem (odbita miała odwrócone normalne i ciemną skórę, L2)")
	_hold(int(mode["SUB"]))
	_b.set("_anim", "")
	await _frames(3)
	_ok(not _shown(), "pod wodą po wynurzeniu: modelu nie widać")

## Prawdziwe zejście pod wodę (`_tick_mode`), a potem zdarzenie spóźnione względem stanu z serwera.
func _test_dive(mode: Dictionary) -> void:
	_hold(int(mode["UP"]))
	await _frames(40)
	_b.set("_t_mode", 0.0)
	await _frames(2)
	var seen := 0
	var last := 0
	for i in 40:
		if _shown():
			seen += 1
			last = i
		await process_frame
	_ok(int(_b.get("mode")) == int(mode["SUB"]) and seen >= 18 and seen == last + 1 and last < 30, "nurkowanie: model widoczny %.2f s bez przerw, najpóźniej po 0,5 s znika" % (float(seen) / 60.0))
	_b.call("_event", "dive")
	await _frames(3)
	_ok(not _shown(), "spóźnione zdarzenie „dive” nie wyciąga modelu z powrotem")
	_hold(int(mode["SUB"]))

## Woda i rany po prawdziwym zanurzeniu: pod taflą widok nie pozuje modelu, więc skóra dowiaduje się o nim tylko z kontraktu.
func _test_runoff(mode: Dictionary) -> void:
	var skin: Object = _model().get("_pins")
	_hold(int(mode["UP"]))
	await _frames(340)
	var mat := (_model().get("_mats") as Array)[0] as ShaderMaterial
	var dry := float(mat.get_shader_parameter("runoff"))
	_hold(int(mode["SUB"]))
	_b.set("_anim", "")
	await _frames(5)
	_b.set("phase", 2)
	await _frames(5)
	_hold(int(mode["UP"]))
	await _frames(4)
	var wet := float(mat.get_shader_parameter("runoff"))
	var bled := (skin.get("_opened") as Array).size()
	var open := (skin.get("_fixed") as Array).all(func(w: Dictionary) -> bool: return float(w["open"]) >= 1.0)
	var torn := (skin.get("_fixed") as Array).size()
	await _frames(60)
	var later := float(mat.get_shader_parameter("runoff"))
	var drip := ((_v.get("_leechfx") as Dictionary)[_b.get_instance_id()] as Array)[1].get_node("Drip") as CPUParticles3D
	var drops := drip.emitting
	var off := _drip_off(drip)
	await _frames(280)
	_ok(drops and not drip.emitting, "z wynurzonej kapie woda, aż przeschnie")
	_hold(int(mode["SUB"]))
	_b.set("_anim", "")
	await _frames(5)
	_b.set("mode", int(mode["UP"]))
	_b.call("_begin_grab", _p)
	for i in 40:
		_b.set("_t_mode", 3.0)
		await _frames(1)
		off = maxf(off, _drip_off(drip) if drip.emitting else INF)
	_ok(off < 1.0, "krople biorą się ze skóry, także w chwycie, a nie z powietrza nad karkiem (najdalej %.2f promienia od osi ciała)" % off)
	_b.call("_release", true)
	await _frames(3)
	_ok(dry == 0.0 and wet > 0.9 and later < wet - 0.1 and later > 0.5, "po wynurzeniu ocieka wodą (sucha %.2f, świeża %.2f, po sekundzie %.2f)" % [dry, wet, later])
	_ok(torn > 0 and open and bled == 0, "faza zmieniona pod wodą: po wynurzeniu rany są gotowe, bez wytrysku (%d ran, %d świeżych)" % [torn, bled])
	_b.set("phase", 1)
	await _frames(3)
	_hold(int(mode["SUB"]))

## Jak daleko od osi ciała rodzą się krople: 0 — na osi, 1 — na samym obrysie (w płaszczyźnie gry).
func _drip_off(drip: CPUParticles3D) -> float:
	var line: PackedVector3Array = _model().call("body_axis")
	var radii: PackedFloat32Array = (load("res://scripts/leech_motion.gd") as Script).get("BODY_R")
	var worst := 0.0
	for p: Vector3 in drip.emission_points:
		var at := drip.global_position + p
		var best := INF
		for i in line.size():
			best = minf(best, Vector2(at.x - line[i].x, at.y - line[i].y).length() / radii[i])
		worst = maxf(worst, best)
	return worst if not drip.emission_points.is_empty() else INF

## Dołączający przy wynurzonej w fazie 3, a potem trafienia u klienta: rana i reakcja tylko od licznika trafień z serwera, bo spadek HP
## znaczy też kulę w cień pod wodą.
func _test_first_packet(mode: Dictionary) -> void:
	var skin: Object = _model().get("_pins")
	var awake := int((_b.get("State") as Dictionary)["AWAKE"])
	var send := func(m: int, hp: float, hits: int, at := Vector2(4.0, -24.0)) -> void:
		_b.call("_sync", awake, hp, 1300.0, m, false, 3, _b.global_position.x, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 0, 0.0, -1, 0, at, hits)
	_b.call("reset_enemy")
	_b.set("_have_srv", false)
	_b.set("_hits", 0)
	await _frames(5)
	_hold(int(mode["UP"]))
	var seq := int(_b.view_info()["hit_seq"])
	send.call(int(mode["UP"]), 300.0, 7)
	await _frames(4)
	var fixed: Array = skin.get("_fixed")
	var ready := fixed.all(func(w: Dictionary) -> bool: return float(w["open"]) >= 1.0)
	_ok(fixed.size() == 14 and ready and (skin.get("_opened") as Array).is_empty() and (skin.get("_list") as Array).is_empty() and int(_b.view_info()["hit_seq"]) == seq,
		"dołączenie przy wynurzonej w fazie 3: gotowe rany bez wytrysku i bez trafienia (%d rozdarć, od pocisków %d)" % [fixed.size(), (skin.get("_list") as Array).size()])
	send.call(int(mode["SUB"]), 290.0, 7)
	_b.set("_anim", "")
	await _frames(4)
	send.call(int(mode["UP"]), 280.0, 7, Vector2(0.0, 70.0))
	await _frames(4)
	var shy := int(_b.view_info()["hit_seq"]) == seq and (skin.get("_list") as Array).is_empty()
	send.call(int(mode["UP"]), 270.0, 8)
	await _frames(4)
	_ok(shy and int(_b.view_info()["hit_seq"]) == seq + 1 and (_b.view_info()["hit_at"] as Vector2) == Vector2(4.0, -24.0),
		"klient: kula w cień pod wodą nie rani wynurzonej, trafienie w ciało daje jedną reakcję (%s, %d)" % [shy, int(_b.view_info()["hit_seq"]) - seq])
	_b.call("reset_enemy")
	_b.call("awaken")
	_hold(int(mode["SUB"]))
	await _frames(3)

## Chwyt przypina ofiarę po tej stronie, po której stała (raport Pijawka-AAA, decyzja 3a). Gracz, który w chwili ugryzienia przeskoczył na drugą
## stronę, odwraca bossa od razu, choć ugryzienie jeszcze trwa (blokuje zwykły zwrot).
func _test_grab_side(mode: Dictionary) -> void:
	var home: Vector2 = _p.global_position
	for c: Array in [["z prawej", 14.0, 14.0], ["z lewej", -14.0, -14.0], ["z prawej na lewą", 14.0, -14.0], ["z lewej na prawą", -14.0, 14.0]]:
		_hold(int(mode["WIND"]))
		_p.global_position = Vector2(_b.global_position.x + float(c[1]), float(_b.get("surf_y")) - 1.0)
		_p.set("_invuln", 0.0)
		_p.set("hp", 3)
		await _frames(12)
		var before := not bool(_b.get("_face_left"))
		_p.global_position.x = _b.global_position.x + float(c[2])
		_b.call("_surface")
		_b.set("_t_mode", 99.0)
		await _frames(2)
		var right := float(c[2]) > 0.0
		var held: float = _p.global_position.x - _b.global_position.x
		_ok(before == (float(c[1]) > 0.0) and int(_b.get("mode")) == int(mode["GRAB"]) and bool(_b.get("_face_left")) != right and bool(_model().get("_leech").get("_left")) != right and held * float(c[2]) > 0.0,
			"chwyt %s: ofiara zostaje po swojej stronie (%.0f px od osi), boss od razu zwrócony do niej" % [c[0], held])
		_b.call("_release", true)
		_p.set("_invuln", 999.0)
		_p.global_position = home
		_hold(int(mode["SUB"]))
		await _frames(40)

func _mouth() -> Vector3:
	return _model().get("_leech").mouth

func _test_hits(mode: Dictionary) -> void:
	for nm in ["UP", "GRAB"]:
		_hold(int(mode[nm]))
		await _frames(30)
		var rest := _mouth()
		var rest_far := 0.0
		for i in 40:                                              # własne kołysanie trybu bez trafień
			await process_frame
			rest_far = maxf(rest_far, _mouth().distance_to(rest))
		var seq := int(_b.view_info()["hit_seq"])
		var far := 0.0
		var jump := 0.0
		var prev := _mouth()
		_b.set("hp", float(_b.get("max_hp")))
		_b.set("_react_cd", 0.0)
		for i in 60:
			if i % 5 == 0:                                        # sekunda ognia: kula co 0,08 s
				_b.call("take_hit", {"amount": 1.0, "pos": _b.global_position, "dir": Vector2.RIGHT, "w": 0})
				_b.set("_grab_dmg", 0.0)
			await process_frame
			var now := _mouth()
			far = maxf(far, now.distance_to(rest))
			jump = maxf(jump, now.distance_to(prev))
			prev = now
		var reacts := int(_b.view_info()["hit_seq"]) - seq
		_ok(reacts >= 2 and reacts <= 3 and jump <= 0.20, "sekunda ognia w %s: %d reakcje, bez skoku pozy (paszcza rusza się najwyżej o %.3f m na klatkę)" % [nm, reacts, jump])
		_ok(int(_b.get("mode")) == int(mode[nm]), "tryb %s trzymany do końca próby" % nm)
		_ok(int(_b.view_info()["hit_seq"]) > seq and far > rest_far + 0.20, "trafienie w %s: szarpnięcie (paszcza odrzucona o %.2f m, bez trafień najwyżej %.2f)" % [nm, far, rest_far])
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
			var v := _mod()
			top = maxf(top, maxf(v.x, maxf(v.y, v.z)))
			rim = maxf(rim, float(mat.get_shader_parameter("flare")))
			low = minf(low, minf(v.x, minf(v.y, v.z)))
		_ok(top <= 1.001, "faza 3, %d%% HP: ciało nie świeci kolorem (najwyższa składowa %.2f)" % [int(frac * 100.0), top])
		_ok(low < 0.8, "faza 3, %d%% HP: skóra zakrwawiona, do odróżnienia od fazy 1 (najniższa składowa %.2f)" % [int(frac * 100.0), low])
		_ok((rim > 0.2) == (frac < 0.15), "faza 3, %d%% HP: obwódka furii %.2f" % [int(frac * 100.0), rim])
	# ta sama skóra przy trafieniu, w zapowiedzi i po śmierci (widok zastępuje wtedy `Body.modulate` bielą)
	var skin: Color = (_b.get("PHASE_TINT") as Array)[2]
	_b.set("_flash", 0.08)
	await _frames(1)
	var got := {"błysk trafienia": _mod()}
	_hold(int(mode["WIND"]))
	await _frames(3)
	got["zapowiedź"] = _mod()
	_hold(int(mode["UP"]))
	await _frames(3)
	_b.call("_hit", 99999.0, true)
	await _frames(18)
	got["0,3 s po śmierci"] = _mod()
	for nm: String in got:
		_ok((got[nm] as Vector3).is_equal_approx(Vector3(skin.r, skin.g, skin.b)), "faza 3, %s: skóra nadal zakrwawiona %s" % [nm, str(got[nm])])
	_b.call("reset_enemy")
	_b.call("awaken")
	_b.set("_minion_t", 9999.0)
	_b.set("_surge_cd", 9999.0)
	_b.set("phase", 1)
	_b.set("hp", float(_b.get("max_hp")))
	_hold(int(mode["SUB"]))
	_b.set("_anim", "")
	await _frames(3)

func _mod() -> Vector3:
	var c: Variant = ((_model().get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter("mod")
	return Vector3(c.r, c.g, c.b) if c is Color else Vector3(c.x, c.y, c.z)

## Sylwetka pod taflą z parametrów wody areny (`leech_water.gd`): zwrot, widoczność ciała i oczu, zasięg ciała [px mapy].
func _sil() -> Dictionary:
	var w: Node = ((_v.get("_leechfx") as Dictionary)[_b.get_instance_id()] as Array)[2]
	var m: ShaderMaterial = (w.get("_mats") as Array)[-1]
	var a: Vector4 = m.get_shader_parameter("lx_a")
	var c: Vector4 = m.get_shader_parameter("lx_c")
	var px := 22.0 / 1.8
	return {"turn": a.z, "body": (m.get_shader_parameter("lx_b") as Vector4).z, "eyes": (m.get_shader_parameter("lx_d") as Vector4).y, "lo": (a.x - c.z) * px, "hi": (a.x + c.w) * px}

func _test_shadow(mode: Dictionary) -> void:
	_b.set_physics_process(false)                                 # sama droga z testu, bez własnego płynięcia do gracza
	for c in [[-1.0, 2.0], [1.0, 2.0], [-1.0, 8.2], [1.0, 8.2], [-1.0, 0.8], [1.0, 0.8]]:      # px na klatkę: zwykłe płynięcie, furia przy 30 FPS, faza 1 przy 144 FPS
		var dir: float = c[0]
		for i in 40:
			_b.global_position.x += float(c[1]) * dir
			await process_frame
		var head: float = _sil()["turn"]
		_ok(signf(head) == dir, "cień płynący w %s po %.1f px na klatkę ma głowę z przodu (zwrot %.2f)" % ["lewo" if dir < 0.0 else "prawo", c[1], head])
	# oczy cienia: widać je pod wodą w całym basenie, nigdy obok wystającego pyska; ciało nie wchodzi pod beton przy krawędzi
	_b.set("revealed", true)
	for c in [[float(_b.get("home_x")), "SUB", true, "pod wodą na środku basenu"], [float(_b.get("pool_x0")), "SUB", true, "przy zachodniej krawędzi"],
			[float(_b.get("pool_x1")), "SUB", true, "przy wschodniej krawędzi"], [float(_b.get("home_x")), "WIND", false, "w zapowiedzi"]]:
		_hold(int(mode[c[1]]))
		var side := 1.0 if float(c[0]) > float(_b.get("home_x")) else -1.0
		for i in 40:                                              # podpływa z głową w stronę krawędzi
			_b.global_position.x = float(c[0]) - side * 2.0 * float(39 - i)
			await process_frame
		await _frames(2)
		var sl := _sil()
		_ok(float(sl["body"]) > 0.1 and is_equal_approx(float(sl["eyes"]), 1.0 if bool(c[2]) else 0.0) and float(sl["lo"]) >= float(_b.get("pool_x0")) - 1.0 and float(sl["hi"]) <= float(_b.get("pool_x1")) + 1.0
			and float(sl["hi"]) - float(sl["lo"]) > 30.0, "sylwetka %s: oczy %s, całe ciało w basenie (%.0f–%.0f px)" % [c[3], "widać" if bool(c[2]) else "nie widać", sl["lo"], sl["hi"]])
	_hold(int(mode["UP"]))
	await _frames(10)
	_b.set("mode", int(mode["SUB"]))
	_b.call("_begin_dive")
	var both := 0
	var dived := 0
	for i in 40:
		await process_frame
		dived += int(_shown())
		both += int(_shown() and float(_sil()["eyes"]) > 0.0)
	_ok(dived >= 18 and both == 0 and float(_sil()["eyes"]) > 0.0, "nurkowanie: oczy cienia dopiero, gdy ciało zniknie (razem z ciałem %d klatek z %d)" % [both, dived])
	_hold(int(mode["SUB"]))
	_b.global_position.x = float(_b.get("home_x"))
	_b.set_physics_process(true)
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

## Etap 4: rana w miejscu trafienia, rozdarcia od fazy z walki, krew w świetle sceny zamiast świecących kulek (tylko przy basenie Pijawki).
func _test_wounds(mode: Dictionary) -> void:
	const PX := 1.8 / 22.0
	_hold(int(mode["UP"]))
	await _frames(40)
	var pins: Object = _model().get("_pins")
	(pins.get("_list") as Array).clear()
	_b.set("_hit_at", Vector2(0.0, 70.0))          # punkt z poprzedniego testu leżał tuż obok i ukrywał błąd
	var at := _b.global_position + Vector2(0.0, -26.0)
	_b.call("take_hit", {"amount": 1.0, "pos": at, "dir": Vector2.RIGHT, "w": 0})
	await _frames(2)
	var list: Array = pins.get("_list")
	var off := INF
	if list.size() == 1:
		var p: Vector3 = pins.call("_where", _model().get("_sk"), list[0])
		off = Vector2(p.x, p.y).distance_to(Vector2(at.x, -at.y) * PX)
	_ok(off < 0.35, "rana w miejscu trafienia (%.2f m od kuli, ran %d)" % [off, list.size()])
	var hp := float(_b.get("hp"))
	var water: Object = ((_v.get("_leechfx") as Dictionary)[_b.get_instance_id()] as Array)[2]
	var gore := water.get("_gore") as PackedVector4Array
	gore.fill(Vector4.ZERO)
	water.set("_gore", gore)
	var before := int(_v.get("stat_burst_seq"))
	_b.set("phase", 2)
	await _frames(2)
	var torn := (pins.get("_fixed") as Array).size()
	var buried := -INF                             # m: najdalej tyle za swoją raną zaczyna się krew
	for w: Dictionary in (pins.get("_fixed") as Array).filter(func(w: Dictionary) -> bool: return float(pins.call("_out_z", _model().get("_sk"), w)) > 0.0):
		var hole: Vector3 = pins.call("_where", _model().get("_sk"), w)
		var near := INF
		var deep := INF
		for busy: Array in _v.get("_burst_busy"):
			var n: CPUParticles3D = busy[0]
			var gap := Vector2(n.position.x - hole.x, n.position.y - hole.y).length()
			if int(n.get_meta("seq")) > before and gap < near:
				near = gap
				deep = hole.z - n.position.z if gap < 0.25 else INF
		buried = maxf(buried, deep)
	_ok(buried < 0.1, "krew tryska z rany, a nie zza niej, ze środka ciała (najgłębiej %.2f m)" % buried)
	var want := ((load("res://scripts/leech_skin.gd") as Script).get("STAGES")[2] as Array).size()
	var stains := Array(water.get("_gore") as PackedVector4Array).filter(func(g: Vector4) -> bool: return g.w > 0.0 and absf(g.x - _b.global_position.x * PX) < 1.5).size()
	_ok(torn == want and stains == 3, "faza 2 w walce: %d rozdarć, po trzy na bok, a krew z trzech od kamery jest w wodzie pod nimi (%d plam)" % [torn, stains])
	_b.set("phase", 1)
	_b.set("hp", hp)
	await _frames(2)
	_ok((pins.get("_fixed") as Array).is_empty(), "powrót do fazy 1: rozdarcia znikają")
	var vfx := load("res://scripts/vfx.gd") as Script
	var long: Array[bool] = []
	var glows := false
	var sinks := false
	for x: float in [_b.global_position.x, float(_b.get("pool_x0")) - 300.0]:
		vfx.call("blood", _m, Vector2(x, _b.global_position.y - 20.0), Vector2.UP, 8)
		var node: CPUParticles3D = (_v.get("_burst_busy") as Array)[-1][0]
		var quad := node.mesh as QuadMesh
		long.append(node.particle_flag_align_y and quad.size.y >= 2.5 * quad.size.x and node.emission_shape == CPUParticles3D.EMISSION_SHAPE_BOX
			and node.anim_offset_max > 0.0)
		var mat := quad.material as ShaderMaterial
		if mat != null:
			glows = glows or mat.shader.code.contains("unshaded") or node.color.r > 0.2
			sinks = float(mat.get_shader_parameter("kinds")) == 4.0 and absf(float(mat.get_shader_parameter("floor_y")) + _b.global_position.y * PX) < 0.6
	_ok(long == [true, false], "krew Pijawki to bryzgi wydłużone w locie, a nie kulki z jednego punktu; daleko od basenu zwykłe krople (%s)" % [long])
	_ok(not glows and sinks, "bryzgi nie świecą, mają różne kształty i nikną na tafli")

func _test_spit(mode: Dictionary) -> void:
	_hold(int(mode["SUB"]))
	for a in get_nodes_in_group("acid"):
		a.queue_free()
	await _frames(2)
	var stood: Vector2 = _p.global_position
	_b.set("_face_left", true)
	_p.global_position = _b.global_position + Vector2(90.0, -60.0)
	_b.call("_begin_spit", _p, 0.4)                                      # znacznik po prawej …
	_p.global_position = stood                                           # … a gracz zaraz ucieka na lewo
	var turned := false
	var kept := true
	for i in 90:
		if int(_b.get("mode")) != int(mode["WIND"]):
			break
		turned = turned or not bool(_b.get("_face_left"))
		kept = kept and not bool(_b.get("_face_left"))
		await process_frame
	_ok(turned and kept and int(_b.get("mode")) == int(mode["UP"]) and not bool(_b.get("_face_left")), "zapowiedź plucia: od pierwszej klatki do wyrzutu zwrócona do znacznika, nie do gracza")
	var t := 0.0
	var early := false
	var from := Vector2.INF
	for i in 120:
		await process_frame
		t += _b.get_process_delta_time()
		var globs := get_nodes_in_group("acid").filter(func(a: Node) -> bool: return not a.is_queued_for_deletion())
		if not globs.is_empty():
			early = t < float(_b.get("SPIT_RELEASE")) * 0.8
			from = (globs[0] as Node2D).global_position - _b.global_position
			break
	_ok(from.is_finite() and not early and from.y < -30.0 and from.x > 12.0, "kwas z paszczy zwróconej do znacznika po %.2f s, nie od razu (z %s)" % [float(_b.get("SPIT_RELEASE")), str(from.round())])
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
			j.set("_sg_off", Time.get_ticks_msec() / 1000.0 - 1.2)
			j.call("_sync", int(state["AWAKE"]), 900.0, 1300.0, 0, false, 2, 0.0, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 3, 0.3)
			_ok(String(j.get("surge_state")) == "fall" and absf(float(j.call("surge_level")) - (1.0 - 0.3 / float(j.get("SURGE_FALL")))) < 0.02, "rozjazd dłuższy niż 1 s: stan fali bierze z serwera (%s %.2f)" % [j.get("surge_state"), float(j.call("surge_level"))])
			# stan z serwera wyprzedza zdarzenie „dive”: jedno nurkowanie, bez zniknięcia i powrotu
			j.call("_event", "surface")
			for md in [2, 0]:
				j.call("_sync", int(state["AWAKE"]), 900.0, 1300.0, md, false, 2, 0.0, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 0, 0.0)
			var under := bool(j.call("above_water"))
			j.set("_anim_t", 0.2)
			j.call("_event", "dive")
			_ok(under and float(j.get("_anim_t")) > 0.1, "stan przed zdarzeniem: nurkuje od razu, a zdarzenie nie zaczyna go od nowa")
			# cofnięcie po uwolnieniu na złym łączu: stan z nową pozycją 0,6 s po zdarzeniu albo przed nim
			for late in [true, false]:
				j.call("_event", "surface")
				j.call("_sync", int(state["AWAKE"]), 900.0, 1300.0, 3, false, 2, 100.0, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 0, 0.0)
				j.set("_retreat_t", 0.0)
				j.call("_client_tick", 1.0 / 60.0)
				j.set("_shift", 0.0)
				if late:
					j.call("_event", "released")
					for i in 36:
						j.call("_client_tick", 1.0 / 60.0)
				j.call("_sync", int(state["AWAKE"]), 900.0, 1300.0, 0, false, 2, 160.0, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 0, 0.0)
				j.call("_client_tick", 1.0 / 60.0)
				_ok(is_equal_approx(j.global_position.x, 160.0) and is_equal_approx(float(j.get("_shift")), -60.0), "cofnięcie, stan %s: ciało zostaje i dojeżdża płynnie (przesunięcie %.0f px)" % ["0,6 s po zdarzeniu" if late else "przed zdarzeniem", float(j.get("_shift"))])
			var sides: Array = []
			for fl in [-1, 1]:
				j.call("_sync", int(state["AWAKE"]), 900.0, 1300.0, 0, false, 2, 0.0, 0, 0.0, 0.0, -1.0, Vector2.INF, -1.0, 0, 0.0, fl)
				sides.append(j.get("_face_left"))
			_ok(sides == [true, false], "zwrot przychodzi z serwera (%s)" % str(sides))
		j.queue_free()

## Fala przerwana śmiercią albo porażką: opada w SURGE_FALL od poziomu, na którym stała, i znika pasek ostrzeżenia.
func _test_tide(mode: Dictionary) -> void:
	_b.set("surge_state", "fall")
	_b.set("_fall_from", 0.1)
	_b.set("_surge_t", 0.0)
	_ok(absf(float(_b.call("_surge_sync_t")) - float(_b.get("SURGE_FALL")) * 0.9) < 0.01, "dołączający w opadaniu przerwanej zapowiedzi dostaje niski poziom wody, nie pełną falę")
	_b.set("surge_state", "idle")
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
	var state: Dictionary = _b.get("State")
	_b.set("state", int(state["DEAD"]))                                   # klient: stan z serwera wyprzedził zdarzenie „death”
	await _frames(1)
	_ok(float(_b.get("_light").energy) > 0.5, "stan śmierci przed zdarzeniem: światło nie gaśnie, żeby zaraz wrócić (%.2f)" % float(_b.get("_light").energy))
	_b.set("state", int(state["AWAKE"]))
	_b.call("_hit", 99999.0, true)
	await _frames(6)
	_ok(_shown(), "śmierć: model widoczny (tonie na oczach)")
	await create_timer(2.0).timeout
	_ok(_b.visible and _shown(), "2 s po śmierci: ciało jeszcze leży na tafli i tonie")
	await create_timer(float(_b.DEATH_HIDE) - 1.8).timeout
	_ok(not _b.visible and is_zero_approx(float(_b.get("_light").energy)), "zatonęła: ciało zniknęło, światło zgaszone (%.2f)" % float(_b.get("_light").energy))
