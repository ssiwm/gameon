extends SceneTree
## Płynny obraz przy liczbie klatek innej niż 60 na sekundę (scripts/smooth_pos.gd). Symulacja idzie 60 razy na sekundę, a obraz tyle razy, ile
## podaje `--fixed-fps`. Prawdziwa mapa 1.2 z widokiem 3D bez okna; test mierzy to, co po każdej klatce stoi w scenie 3D, a nie zmienne gry:
##  - bieg gracza i kamera za nim, marsz Trzoska, pchana skrzynia, jadąca drezyna z pasażerem: w ruchu jednostajnym żadna klatka nie stoi, a droga
##    na klatkę mieści się w ±15% średniej; tak samo obrót kół;
##  - rzeczy, które się dotykają, nie drgają względem siebie: postać w kadrze, dłonie na skrzyni, pasażer na pokładzie, dłonie na dźwigni, latarnia;
##  - przy krawędzi mapy kadr stoi, choć postać biegnie;
##  - przeniesienie (wróg, gracz, odrodzenie tuż obok) nie zostawia klatki w pół drogi; w pauzie obraz stoi, a po niej rusza bez skoku;
##  - po spadku model ugina kolana dopiero, gdy obraz dotknie ziemi, a nie już w kroku, w którym stanęło na niej ciało; ziemię, na której ciało stało
##    tylko jeden krok (skok wciśnięty tuż przed nią), też musi poczuć;
##  - Stalker w skoku: jego biodra prowadzi w świecie postęp krawędzi, czyli liczba z kroku fizyki, a nie pozycja, i one też nie stają;
##  - zegary póz (cios bronią białą, zamach wroga) idą w każdej klatce, a Łupacz wychodzący ze skały nie drga: jego model cofa się o tyle, o ile ciało
##    w tym czasie przeszło;
##  - strzelnica z oczu gracza: przejście między stanowiskami, przyrządy, opadanie podrzutu, obrót drążkiem i ręce przy przeładowaniu;
##  - krok fizyki nie widzi wygładzania: `view_pos()`, smooth_pos.gd i kadr, z którego celuje mysz, oddają w nim położenie z symulacji.
## „symulacja: …” na końcu to odcisk położeń z pierwszych SIM_STEPS kroków. Obraz nie może na nie wpływać, więc ma być ten sam przy każdej liczbie
## klatek (tests.yml porównuje go między przebiegami).
##   godot --headless --fixed-fps 144 --path prototype -s tools/test_smooth_motion.gd -- --host --nobot --mission=z1_m2 --view3dheadless --char3d --char3dheadless --port=24943
##   → ostatni wiersz: [SMOOTH-MOTION] PASS / FAIL (n)
const PX := 1.8 / 22.0             ## m na px świata (view3d.gd)
const TOL := 0.15                  ## o tyle droga jednej klatki może odbiegać od średniej
const TOUCH := 0.05                ## px na klatkę: tyle wolno się ruszyć rzeczy względem tej, której dotyka (krok symulacji to 0,6–1,9 px)
const FLAT := Vector2(3040, 416)   ## długi równy odcinek 1.2, daleko od krawędzi mapy
const SIM_STEPS := 750             ## tyle kroków ma scenariusz przed pauzą

var _fails := 0
var _m: Node
var _lvl: Node
var _v: Node
var _p: Node2D
var _cam: Camera2D
var _enemy: Node2D
var _crate: Node2D
var _car: Node2D
var _smooth: Script                ## wczytywany w locie: na kodzie bez wygładzania test ma paść na pomiarach, a nie przy wczytaniu
var _errors := Errors.new()
var _step := -1                    ## krok symulacji od początku przebiegu. Wszystko, co zmienia scenariusz, dzieje się w wyznaczonym kroku (`_at`), a nie
								   ## w klatce, więc przebieg jest ten sam przy każdej liczbie klatek
var _sim := PackedFloat32Array()   ## położenia z każdego kroku
var _leaks := {}                   ## co w kroku fizyki nie było surowe → ile razy

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[SMOOTH-MOTION] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	for flag in ["newmon", "char3d", "newitem"]:                   # jak w grze z oknem: bez nich postać, wrogowie i drezyna nie mają modeli 3D
		(load("res://scripts/sprites.gd") as Script).set(flag, true)
	if ResourceLoader.exists("res://scripts/smooth_pos.gd"):
		_smooth = load("res://scripts/smooth_pos.gd")
	_run.call_deferred()

# ---------------------------------------------------------------- przebieg

func _run() -> void:
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	for i in 3000:
		await process_frame
		_p = _m.get_node("Players").get_node_or_null("1")
		_v = _m.get_node_or_null("View3D")
		if _p != null and _v != null and _v.call("player_model", _p) != null: break
	_lvl = _m.get("level")
	_car = get_first_node_in_group("handcar")
	for c in get_nodes_in_group("props"):
		if String(c.get("kind")) == "crate": _crate = c
	if _p == null or _v == null or _v.call("player_model", _p) == null or _car == null or _crate == null:
		_ok(false, "scena: gracz %s, widok %s, drezyna %s, skrzynia %s" % [_p, _v, _car, _crate])
		_end()
		return
	_cam = _p.get("_camera")
	root.get_node("Director").set_process(false)
	root.get_node("Settings").set("shake_idx", 2)                  # bez wstrząsów i stop-klatki: to ruch kadru z wyboru, a mierzymy ruch świata
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)
	var stalker: Node2D = _lvl.get_node("Stalker")
	stalker.set_physics_process(false)                             # śpi niewidoczny do ostatniej próby
	for e in get_nodes_in_group("enemies"):
		if e != stalker and not e.is_in_group("props"): e.free()
	_lvl.call("_add_enemy", "Marcher", "trzosek", FLAT + Vector2(260, 0))
	_enemy = _lvl.get_node("Marcher")
	_enemy.set_physics_process(false)
	for i in 3000:                                                 # modele dochodzą w tle
		await process_frame
		if _model_of(_enemy) != null and _mark("handcar") != null and _mark("handcar_lever") != null: break
	_ok(_model_of(_enemy) != null and _mark("handcar") != null, "modele wroga i drezyny stoją w scenie 3D")
	for i in 120:                                                  # skrzynia po wczytaniu jeszcze osiada, a wczytywanie trwa różną liczbę kroków:
		await physics_frame                                        # pierwszy liczony krok ma ją zastać w spoczynku
		if bool(_crate.get("sleeping")): break
	if _fails == 0:
		physics_frame.connect(_on_step)
		await _run_and_camera()
		await _march()
		await _push()
		await _ride()
		await _moved()
		await _landing()
		await _hop()
		await _at(SIM_STEPS)
		physics_frame.disconnect(_on_step)
		await _pause()
		await _leap(stalker)
		stalker.visible = false
		await _swing()
		await _strike()
		await _emerge()
		await _range()
		_ok(_leaks.is_empty(), "krok fizyki widzi surowe położenia%s" % ("" if _leaks.is_empty() else ", a nie: %s" % _leaks))
		print("[SMOOTH-MOTION] symulacja: %s" % _digest())
		await _leave()
	_end()

func _end() -> void:
	_ok(_errors.list.is_empty(), "bez błędów skryptów%s" % ("" if _errors.list.is_empty() else ": " + "; ".join(_errors.list.slice(0, 5))))
	print("[SMOOTH-MOTION] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(1 if _fails > 0 else 0)

## Wyjście z sesji w klatce o kilku krokach fizyki: stara scena jest już poza drzewem, a jeszcze nie usunięta (main.gd `_reset_session`).
func _leave() -> void:
	var before := _errors.list.size()
	root.remove_child(_m)
	for i in 3: await physics_frame
	_ok(_errors.list.size() == before, "wyjście z sesji: krok fizyki po zdjęciu świata nie daje błędów skryptu")
	_m.free()

## Bieg od startu mapy: najpierw kadr stoi przy krawędzi, a postać biegnie, potem jadą razem.
func _run_and_camera() -> void:
	_put(_p, _lvl.call("spawn_for", 1))
	await _at(12)
	Input.action_press("move_right")
	await _at(28)
	var edge := await _record(24, {"postać": _me, "kamera": _view})
	_even("bieg przy krawędzi mapy: postać", edge["postać"])
	_still("bieg przy krawędzi mapy: kadr", edge["kamera"])
	await _at(66)
	var run := await _record(42, {"postać": _me, "kamera": _view, "aura": _light.bind(_p.get("_aura")), "kropka": _dot})
	await _at(110)
	Input.action_release("move_right")
	_even("bieg: postać", run["postać"])
	_even("bieg: kamera", run["kamera"])
	_touch("postać w kadrze", run["postać"], run["kamera"])
	_touch("aura przy postaci", run["aura"], run["postać"])
	_touch("kropka nad głową, gdy gracza brakuje przy wyjściu", run["kropka"], run["postać"])

## Trzosek idzie sam, z własnym AI, do stojącego gracza. Rusza już w kadrze: za kadrem widok ustawia wroga co czwartą klatkę.
func _march() -> void:
	await _at(120)
	_put(_p, FLAT)
	_put(_enemy, FLAT + Vector2(165, 0))
	_enemy.set("hp", 1000.0)
	_enemy.set("active", true)
	_enemy.set_physics_process(true)
	await _at(136)
	_even("marsz Trzoska", (await _record(42, {"wróg": _foe}))["wróg"])
	await _at(185)
	_enemy.set_physics_process(false)
	_jump("przeniesiony wróg", await _record_jump(200, _foe, func() -> void: _put(_enemy, _enemy.global_position + Vector2(90, 0))), 90.0)

## Skrzynia pchana po równym: krok 0,58 px.
func _push() -> void:
	await _at(220)
	_lvl.get_node("Marcher").free()
	_enemy = null
	_put(_p, FLAT + Vector2(2, 0))
	_crate.set("sleeping", false)
	_crate.call("throw_to", FLAT + Vector2(32, -2), Vector2.ZERO)
	await _at(262)
	Input.action_press("move_right")
	await _at(286)
	var push := await _record(42, {"skrzynia": _box, "postać": _me, "dłoń": _hand})
	await _at(332)
	Input.action_release("move_right")
	_even("pchana skrzynia", push["skrzynia"])
	_touch("skrzynia przed postacią", push["skrzynia"], push["postać"])
	_touch("dłoń na skrzyni", push["dłoń"], push["skrzynia"], 0.12)       # napierając, trochę się kołysze

## Drezyna z pompującym pasażerem przy stałej prędkości.
func _ride() -> void:
	await _at(345)
	for g in get_nodes_in_group("generators"): g.call("_start")
	await _at(360)
	_put(_p, _car.global_position + Vector2(0, -8))
	await _at(400)
	Input.action_press("interact")
	await _at(515)
	var ride := await _record(42, {"drezyna": _deck, "pasażer": _me, "kamera": _view, "koło": _wheel, "drążek": _bar, "dłoń": _hand,
			"latarnia": _light.bind(_car.get("_light"))})
	_even("jadąca drezyna", ride["drezyna"])
	_even("koło drezyny (kąt)", ride["koło"])
	_even("kamera za pasażerem", ride["kamera"])
	_touch("pasażer na pokładzie", ride["pasażer"], ride["drezyna"])
	_touch("latarnia na drezynie", ride["latarnia"], ride["drezyna"])
	_touch("dłoń na dźwigni", ride["dłoń"], ride["drążek"])

## Przeniesienie gracza: daleko (samo się poznaje po drodze) i odrodzenie tuż obok ciała (zgłasza je `_respawn`).
func _moved() -> void:
	await _at(565)
	Input.action_release("interact")
	_put(_p, FLAT)
	var to := FLAT + Vector2(-150, 0)
	_jump("przeniesiony gracz", await _record_jump(590, _me, func() -> void: _put(_p, to)), -150.0)
	_p.set("_spawn_point", to + Vector2(20, 0))
	_jump("odrodzenie 20 px obok", await _record_jump(610, _me, func() -> void: _p.call("_respawn", 3, true)), 20.0)

## Spadek z 107 px: ostatni krok ma 8 px, więc w kroku lądowania obraz jest jeszcze wysoko. `land_t` rusza w klatce, w której model ląduje; 1,5 px nad
## gruntem to dla niego już ziemia (player.gd `_stepping_down`; krótszy spadek kończy się tam zejściem jak ze stopnia).
func _landing() -> void:
	await _at(622)
	_put(_p, FLAT + Vector2(0, -107))
	var body: Node = _v.call("player_model", _p)
	var up := NAN                                                  # px nad ziemią w chwili lądowania
	while _step < 655:
		await process_frame
		if _step > 625 and is_nan(up) and float(body.get("land_t")) >= 0.0:
			up = FLAT.y + (_v.get("_rigs")[_p]["actor"] as Node3D).global_position.y / PX
	_ok(up <= 1.5, "spadek z 107 px: model ląduje %.2f px nad ziemią" % up)

## Ten sam spadek ze skokiem wciśniętym tuż przed ziemią: ciało stoi na niej jeden krok i od razu leci w górę. Model ma ją poczuć (ugięcie i nowe
## odbicie), a nie lecieć dalej w pozie spadania.
func _hop() -> void:
	await _at(670)                                                 # ugięcie po poprzednim spadku już się skończyło
	_put(_p, FLAT + Vector2(0, -107))
	var body: Node = _v.call("player_model", _p)
	while _step < 700 and _p.global_position.y < FLAT.y - 30.0:
		await physics_frame
	Input.action_press("jump")
	var from := _step
	var felt := 0
	while _step < from + 10:
		await process_frame
		felt += int(float(body.get("land_t")) >= 0.0)
	Input.action_release("jump")
	_ok((_p.get("velocity") as Vector2).y < 0.0 and felt > 0, "skok wciśnięty tuż przed ziemią: ciało leci w górę, a model ją poczuł (%d klatek ugięcia)" % felt)

## Pauza w biegu. Na końcu, już poza odciskiem symulacji: jej długość liczy się w klatkach, a nie w krokach.
func _pause() -> void:
	Input.action_press("move_right")
	var n := int(roundf(1.0 / root.get_process_delta_time() / 60.0 * 20.0))
	for i in n: await process_frame
	paused = true
	await process_frame
	var hold: Array[float] = []
	var frame: Array[float] = []
	for i in n:
		await process_frame
		hold.append(_me())
		frame.append(_view())
	_still("pauza w biegu: postać", hold)
	_still("pauza w biegu: kadr", frame)
	paused = false
	var after: Array[float] = [hold[-1]]
	for i in n:
		await process_frame
		after.append(_me())
	Input.action_release("move_right")
	var worst := 0.0
	var back := 0.0
	for i in range(1, after.size()):
		worst = maxf(worst, after[i] - after[i - 1])
		back = maxf(back, after[i - 1] - after[i])
	var frame_px := 95.0 * root.get_process_delta_time()           # droga biegu w jednej klatce
	_ok(back < 0.01 and worst <= frame_px + 95.0 / 60.0 + 0.05, "po pauzie obraz rusza bez skoku i bez cofnięcia: najdłuższa klatka %.2f px, cofnięcie %.2f px" % [worst, back])

## Skok Stalkera nad równą podłogą, też poza odciskiem symulacji. Tor nie jest jednostajny, więc liczą się tylko klatki, w których biodra stoją.
## Pojedyncze wolno: zanim krawędź zrobi pierwszy krok i na samym zwrocie bioder w przysiadzie. Bez wygładzania stoi 20% klatek przy 75 kl./s, a ponad
## połowa przy 144.
func _leap(st: Node2D) -> void:
	var from := FLAT + Vector2(40, 0)
	_put(_p, FLAT)
	_put(st, from)
	st.set("awake", true)
	st.visible = true
	var e: Node3D = null
	for i in 3000:
		await process_frame
		e = _model_of(st)
		if e != null and e.visible and i > 30: break
	var tick := func() -> void:
		if st.get("_edge") != null: st.call("_edge_step", 1.0 / 60.0, 60.0)
	st.call("_edge_start", 1, from, from + Vector2(48, 0))         # 1: nav.gd Edge.JUMP
	physics_frame.connect(tick)
	var still := 0
	var n := 0
	var was := Vector3.INF
	while st.get("_edge") != null:
		await process_frame
		var at := _bone(e, "Hips")
		if e.get("_act") != null and was.is_finite():
			n += 1
			still += int(at.distance_to(was) < 0.002)
		was = at
	physics_frame.disconnect(tick)
	_ok(n > 30 and still <= n / 20, "skok Stalkera: biodra stoją %d z %d klatek" % [still, n])

## Cios bronią białą: zegar akcji odlicza krok fizyki, a dłoń z bronią ma iść w każdej klatce. Tor znów nie jest jednostajny.
func _swing() -> void:
	_put(_p, FLAT)
	for i in 30: await physics_frame
	var body: Node = _v.call("player_model", _p)
	(_p.get("weapons") as Node).call("try_melee")
	await _moving("cios bronią białą, dłoń", _bone.bind(body, "RightHand"), func() -> bool: return (_p.get("w_action") as Vector4i).y == 1)      # 1: weapon_motion.gd MELEE

## Zamach wroga: `_windup` ubywa tu ręcznie raz na krok, jak w jego symulacji.
func _strike() -> void:
	var e := await _foe_at("Butcher", "rzeznik", FLAT + Vector2(40, 0))
	if e == null: return
	e.set("active", true)
	e.set("_windup_duration", 0.7)
	e.set("_windup", 0.7)
	e.set("winding", true)
	var tick := func() -> void: e.set("_windup", float(e.get("_windup")) - 1.0 / 60.0)
	physics_frame.connect(tick)
	await _moving("zamach Rzeźnika, łapa", _bone.bind(_model_of(e), "RightHand"), func() -> bool: return float(e.get("_windup")) > 0.02)
	physics_frame.disconnect(tick)
	e.free()

## Łupacz wychodzi ze skały: ciało jedzie w przód, a model cofa się w nim o resztę tej drogi, więc jego początek ma stać w miejscu.
func _emerge() -> void:
	var e := await _foe_at("Digger", "lupacz", FLAT + Vector2(60, 0))
	if e == null: return
	var beh: RefCounted = e.get("_beh")
	beh.call("begin_entry", -1.0, 0.0)
	e.set("active", true)
	e.set_physics_process(true)
	var tilt: Node3D = _model_of(e).get("_tilt")
	for i in 40: await physics_frame                               # najszybszy jest w połowie wyjścia
	var from := e.global_position.x
	var xs: Array[float] = []
	var to := Engine.get_physics_frames() + 40
	while Engine.get_physics_frames() < to:
		await process_frame
		xs.append(_px(tilt))
	var worst := 0.0
	for i in range(1, xs.size()): worst = maxf(worst, absf(xs[i] - xs[i - 1]))
	_ok(absf(e.global_position.x - from) > 5.0 and worst <= TOUCH, "wyjście Łupacza ze skały: ciało przeszło %.1f px, a model drga o %.3f px na klatkę" % [absf(e.global_position.x - from), worst])
	e.free()

## Strzelnica z oczu gracza. Okna nie ma, więc widok tunelu powstaje tu ręcznie (range_view.gd); `eye`, `view_basis` i `ads_view` to jego kamera.
func _range() -> void:
	var fp: Node = (load("res://scripts/range3d/fp_mode.gd") as Script).call("enter", _p)
	for i in 5: await physics_frame
	var eye := func() -> float: return (fp.call("eye") as Vector3).x * 100.0
	var yaw := func() -> float: return rad_to_deg(float(fp.get("yaw")))
	var climb := func() -> float: return rad_to_deg((fp.call("view_basis") as Basis).get_euler(EULER_ORDER_YXZ).x)
	var ads := func() -> float: return float(fp.call("ads_view")) * 100.0
	Input.action_press("move_left")
	for i in 3: await physics_frame
	Input.action_release("move_left")
	_even("strzelnica, przejście w lewo (cm)", (await _record_live(20, {"x": eye}))["x"])
	Input.action_press("aim_right")
	for i in 2: await physics_frame
	_even("strzelnica, obrót drążkiem (°)", (await _record_live(14, {"x": yaw}))["x"])
	Input.action_release("aim_right")
	Input.action_press("aim_sights")
	await physics_frame
	_even("strzelnica, broń do oka (%)", (await _record_live(4, {"x": ads}))["x"])
	Input.action_release("aim_sights")
	var wc: Node = _p.get("weapons")
	wc.set("climb", 6.0)
	for i in 2: await physics_frame
	_even("strzelnica, opadanie podrzutu (°)", (await _record_live(8, {"x": climb}))["x"])
	var view: Node = (load("res://scripts/range3d/range_view.gd") as Script).new()
	view.call("setup", fp)
	_m.add_child(view)
	var mag: Node3D = null                                         # magazynek w modelu broni (fp_rig.gd)
	for i in 3000:
		await process_frame
		var rig := view.get("_rig") as Node                          # tunel powstaje dopiero pod czernią przejścia
		var mags: Array = rig.get("_part_mags") if rig != null else []
		if i > 10 and not mags.is_empty():
			mag = mags[0]
			break
	if mag == null:
		_ok(false, "broń z magazynkiem stoi na strzelnicy")
		return
	(wc.get("mags") as Dictionary)[(wc.call("cur") as RefCounted).get("id")] = 0
	wc.call("try_reload")
	var u := func() -> float: return float(wc.call("reload_progress"))
	while bool(wc.call("is_reloading")) and u.call() < 0.12: await process_frame
	await _moving("strzelnica, pusty magazynek wysuwany z broni", func() -> Vector3: return mag.position * 100.0,
			func() -> bool: return bool(wc.call("is_reloading")) and u.call() < 0.22, "cm")
	view.queue_free()
	fp.call("leave")
	for i in 3: await physics_frame

# ---------------------------------------------------------------- krok fizyki

## Na początku każdego kroku, zanim cokolwiek się ruszy: ziarno losowań i kontrola, że rozgrywka nie widzi wygładzania.
func _on_step() -> void:
	_step += 1
	seed(1987 + _step)
	for n: Node2D in [_p, _enemy, _crate, _car]:
		if n == null: continue
		_sim.append_array([n.global_position.x, n.global_position.y, n.rotation])
		if _smooth != null and (_smooth.call("of", n) != n.global_position or _smooth.call("angle", n) != n.global_rotation):
			_leaks[n.name] = int(_leaks.get(n.name, 0)) + 1
	var aim: Vector2 = _p.get("aim_dir")
	_sim.append_array([aim.x, aim.y])
	if _p.call("view_pos") != _p.global_position:
		_leaks["view_pos"] = int(_leaks.get("view_pos", 0)) + 1
	# kadr w kroku fizyki stoi nad ciałem 2D (przycięty do mapy): z niego liczy się kursor myszy
	var half := _p.get_viewport_rect().size.x * 0.5 / _cam.zoom.x
	var want := clampf(_p.global_position.x, _cam.limit_left + half, _cam.limit_right - half)
	if absf(_cam.get_screen_center_position().x - want) > 0.01:
		_leaks["kadr myszy"] = int(_leaks.get("kadr myszy", 0)) + 1

func _digest() -> String:
	var c := HashingContext.new()
	c.start(HashingContext.HASH_MD5)
	c.update(_sim.to_byte_array())
	return c.finish().hex_encode()

## Czeka na krok `n` przebiegu.
func _at(n: int) -> void:
	while _step < n:
		await physics_frame

func _put(n: Node2D, at: Vector2) -> void:
	n.global_position = at
	if n.get("velocity") != null: n.set("velocity", Vector2.ZERO)

# ---------------------------------------------------------------- obraz (px świata w poziomie)

func _px(n: Node3D) -> float:
	return n.global_position.x / PX

func _me() -> float:
	return _px(_v.get("_rigs")[_p]["actor"])

func _view() -> float:
	return _px(_v.get("_cam_a"))

## Znacznik gracza, którego brakuje w strefie wyjścia (exit_flare.gd `_draw`).
func _dot() -> float:
	var flare := get_first_node_in_group("exit_flares") as Node2D
	return flare.to_global(flare.call("_over_head", _p)).x

func _model_of(enemy: Node2D) -> Node3D:
	var pair: Array = (_v.get("_enemies") as Dictionary).get(enemy.get_instance_id(), [])
	return pair[1] if pair.size() > 1 else null

func _foe() -> float:
	return _px(_model_of(_enemy))

func _box() -> float:
	return _px(_v.get("_props")[_crate.get_instance_id()][1])

## Model części drezyny: znacznik HD o tej nazwie → jego bryła w scenie 3D.
func _mark(part: String) -> Node3D:
	for ch in _car.get_children():
		if String(ch.get_meta("hd_name", "")) == part and (_v.get("_items") as Dictionary).has(ch.get_instance_id()):
			return _v.get("_items")[ch.get_instance_id()][1]
	return null

func _deck() -> float:
	return _px(_mark("handcar"))

var _wheel_was := 0.0
## Kąt koła (rad) bez zawijania przy pełnym obrocie.
func _wheel() -> float:
	_wheel_was += wrapf(_mark("handcar_wheel").rotation.z - _wheel_was, -PI, PI)
	return _wheel_was

## Drążek rączki, za który trzyma pompujący (bliższy z dwóch).
func _bar() -> float:
	var at := _me()
	var best := INF
	for bar in _mark("handcar_lever").get_children():
		if bar is MeshInstance3D and absf(_px(bar) - at) < absf(best - at): best = _px(bar)
	return best

func _hand() -> float:
	return _bone(_v.call("player_model", _p), "RightHand").x

## Kość modelu gracza albo wroga w świecie (px, y w górę).
func _bone(model: Node, bone: String) -> Vector3:
	return ((model.get("_sk") as Skeleton3D).global_transform * (model.call("_gp", (model.get("_b") as Dictionary)[bone]) as Transform3D).origin) / PX

func _light(src: Object) -> float:
	return _px((_v.get("_lights")[src.get_instance_id()] as Array)[1])

# ---------------------------------------------------------------- pomiar

## Obraz z kolejnych klatek przez `steps` kroków symulacji: nazwa → położenia. Sygnał przychodzi przed `_process` węzłów, więc w scenie stoi
## jeszcze obraz poprzedniej klatki — dla wszystkich rzeczy tej samej.
func _record(steps: int, what: Dictionary) -> Dictionary:
	var out := {}
	for k in what: out[k] = [] as Array[float]
	var to := _step + steps
	while _step < to:
		await process_frame
		for k in what: out[k].append((what[k] as Callable).call())
	return out

## To samo po odcisku symulacji, gdy `_step` już stoi. Dwa pierwsze kroki przepadają: pierwsze pytanie oddaje surową wartość (smooth_pos.gd).
func _record_live(steps: int, what: Dictionary) -> Dictionary:
	var out := {}
	for k in what: out[k] = [] as Array[float]
	var from := Engine.get_physics_frames() + 2
	while Engine.get_physics_frames() < from + steps:
		await process_frame
		for k in what:
			var at: float = (what[k] as Callable).call()
			if Engine.get_physics_frames() >= from: out[k].append(at)
	return out

## Wróg tego rodzaju w miejscu `at`, bez własnej symulacji; wraca, gdy jego model stoi w kadrze.
func _foe_at(n: String, kind: String, at: Vector2) -> Node2D:
	_lvl.call("_add_enemy", n, kind, at)
	var e: Node2D = _lvl.get_node(n)
	e.set_physics_process(false)
	for i in 3000:
		await process_frame
		var model := _model_of(e)
		if model != null and model.visible and i > 30: return e
	_ok(false, "model wroga %s stoi w scenie 3D" % kind)
	return null

## Ruch po własnym torze, póki trwa `on`: droga w każdej klatce jest podobna do średniej z obu sąsiednich. Nierówność to suma tych różnic przez całą
## drogę: ruch skokami co krok fizyki ma 2,0 od 120 kl./s w górę (przy 75 tylko 0,5, więc tam go nie widać), a rozpędzający się zamach do ok. 0,6.
func _moving(what: String, where: Callable, on: Callable, unit := "px") -> void:
	var ds: Array[float] = []
	var was := Vector3.INF
	while bool(on.call()) and ds.size() < 1000:
		await process_frame
		var at: Vector3 = where.call()
		if was.is_finite(): ds.append(at.distance_to(was))
		was = at
	var way := 0.0
	var rough := 0.0
	for i in ds.size():
		way += ds[i]
		if i > 0 and i < ds.size() - 1: rough += absf(ds[i] - (ds[i - 1] + ds[i + 1]) * 0.5)
	rough /= maxf(way, 0.001)
	_ok(ds.size() >= 8 and way > 5.0 and rough < 1.0, "%s: droga %.0f %s w %d klatkach, nierówność %.2f" % [what, way, unit, ds.size(), rough])

## Klatki wokół przeniesienia w kroku `n`: pierwsza sprzed niego, ostatnia kilka kroków po nim.
func _record_jump(n: int, what: Callable, move: Callable) -> Array[float]:
	await _at(n - 3)
	await process_frame
	var out: Array[float] = [what.call()]
	await _at(n)
	move.call()
	while _step < n + 6:
		await process_frame
		out.append(what.call())
	return out

## Ruch jednostajny: żadna klatka nie stoi, a każda daje drogę zbliżoną do średniej.
func _even(what: String, xs: Array[float]) -> void:
	var mean := (xs[-1] - xs[0]) / float(xs.size() - 1)
	var way := signf(mean)
	mean = absf(mean)
	var lo := INF
	var hi := -INF
	var still := 0
	for i in range(1, xs.size()):
		var d := (xs[i] - xs[i - 1]) * way
		still += int(d < mean * 0.05)
		lo = minf(lo, d)
		hi = maxf(hi, d)
	_ok(mean > 0.0 and still == 0 and lo >= mean * (1.0 - TOL) and hi <= mean * (1.0 + TOL),
			"%s: stoi %d z %d klatek, na klatkę %.3f–%.3f, średnio %.3f" % [what, still, xs.size() - 1, lo, hi, mean])

## Rzecz `a` nie drga względem `b`, której dotyka: odstęp zmienia się między klatkami najwyżej o `tol`.
func _touch(what: String, a: Array[float], b: Array[float], tol := TOUCH) -> void:
	var worst := 0.0
	for i in range(1, a.size()):
		worst = maxf(worst, absf((a[i] - b[i]) - (a[i - 1] - b[i - 1])))
	_ok(worst <= tol, "%s: odstęp %.2f px, zmienia się o najwyżej %.3f px na klatkę" % [what, a[-1] - b[-1], worst])

func _still(what: String, xs: Array[float]) -> void:
	var lo: float = xs.min()
	var hi: float = xs.max()
	_ok(hi - lo < 0.001, "%s stoi (%d klatek, ruch %.3f px)" % [what, xs.size(), hi - lo])

## Przeniesienie o `by` px: każda klatka jest albo na starym, albo na nowym miejscu.
func _jump(what: String, xs: Array[float], by: float) -> void:
	var smear := 0
	for x in xs:
		smear += int(absf(x - xs[0]) > 1.0 and absf(x - xs[0] - by) > 1.0)
	_ok(smear == 0 and absf(xs[-1] - xs[0] - by) < 1.0, "%s: %d klatek w pół drogi, na końcu %.1f z %.1f px" % [what, smear, xs[-1] - xs[0], by])
