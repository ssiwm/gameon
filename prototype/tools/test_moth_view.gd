extends SceneTree
## Ćma w widoku 3D na prawdziwej mapie 1.1 (raport Cma-AAA etapy 1–5), bez okna:
##  - wszystkie gniazda śpią od startu mapy (w pierwszym kroku fizyki promień przechodził przez skałę); lampa misji wabi tylko obudzone;
##  - obsiadająca ćma trzyma się wylotu prawdziwego reflektora (SpotLight3D), a nie punktu światła 2D: w postoju, w biegu, w kucki i przy celowaniu
##    w górę i w dół; po zgaszeniu latarki przestaje świecić;
##  - zabita na szkle nie skacze i razem z zabitymi w locie opada na grunt, zanim zniknie; martwa leży też na kładce, przez którą żywa przelatuje;
##  - komora strefy kopania ma jeden trzepot na gniazdo, a dźwięk zrywu istnieje;
##  - sen w jednym gronie brzuchem do stropu, zryw falą, skrzydła bez wspólnego taktu, lot głową naprzód, podloty przy szkle;
##  - siadanie, obrót gracza, odlot, zaśnięcie, powrót w kadr i restart misji bez skoku i bez złej pozy, martwa na gruncie, lampa i flara bez szorowania.
##  - model: do 2000 trójkątów z uproszczoną wersją na odległość, tekstury 512 px z kompresją VRAM, trzy odmiany barwy w roju na jednym shaderze.
##  - cios: łuski i strzępy lecą z miejsca, w którym widać ćmę, w warstwie świata i tylko w świetle; ciało zaczyna upadek od swojej pozy; ocalałe
##    pryskają i wracają; snop wraca od razu; łup z gniazda ląduje obok gracza.
##  `--part=fps` z `--fixed-fps 15 / 30 / 144`: ruch przy innej liczbie klatek; `--part=boot`: start dowolnej mapy; `--part=bot` bez `--nobot`: latarka bota.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_moth_view.gd -- --host --nobot --mission=z1_m1 --view3dheadless --port=24931
##   → ostatni wiersz: [MOTH-VIEW] PASS / FAIL (n)
const PX := 1.8 / 22.0
const GLASS_MAX := 0.42        ## m od wylotu do środka siedzącej ćmy (szkło, oprawa i broń tuż za nią)
const HOP_MAX := 0.55          ## …i tej, która akurat podlatuje przed szkłem
var _fails := 0
var _m: Node
var _p: Node2D
var _v: Node
var _nest: Array = []
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT or (type == ErrorType.ERROR_TYPE_ERROR and "scene/" in file and not _trace.is_empty()):          # też błąd silnika wywołany ze skryptu
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[MOTH-VIEW] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

## Klatki w `s` sekundach przy liczbie klatek tego przebiegu.
func _in(s: float) -> int:
	return maxi(1, roundi(s / root.get_process_delta_time()))

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _model(e: Node) -> Node3D:
	var pair: Array = (_v.get("_enemies") as Dictionary).get(e.get_instance_id(), [])
	return pair[1] if pair.size() > 1 and is_instance_valid(pair[1]) else null

## Wylot prawdziwego reflektora gracza w scenie (view3d.gd stawia go 0,5 m ku kamerze).
func _spot() -> Vector3:
	for id in _v._lights:
		var pair: Array = _v._lights[id]
		if is_instance_valid(pair[0]) and pair[0] == _p._beam and pair[1] is SpotLight3D:
			return (pair[1] as SpotLight3D).position - Vector3(0.0, 0.0, 0.5)
	return Vector3.INF

func _on_glass() -> Array:
	return _nest.filter(func(e) -> bool: return e.alive and int(e._sp) == 3)

func _hold(keys: Array) -> void:
	for a in ["aim_right", "aim_left", "aim_up", "aim_down", "move_right", "move_left", "crouch"]:
		if a in keys: Input.action_press(a)
		else: Input.action_release(a)

func _place(gap: float) -> void:
	var c := Vector2.ZERO
	for e in _nest: c += e._home / _nest.size()
	var q := PhysicsRayQueryParameters2D.create(c + Vector2(gap, 12.0), c + Vector2(gap, 600.0), 1 | (1 << 4) | (1 << 15))
	var hit: Dictionary = _p.get_world_2d().direct_space_state.intersect_ray(q)
	_p.global_position = (hit["position"] as Vector2) - Vector2(0.0, 0.5)
	_p.velocity = Vector2.ZERO

func _run() -> void:
	while get_nodes_in_group("moths").is_empty() or get_nodes_in_group("players").is_empty():
		await process_frame
	await _frames(60)
	_v = _m.get_node("View3D")
	_p = get_nodes_in_group("players")[0]
	var part := "all"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="): part = a.trim_prefix("--part=")
	if part == "boot":
		_boot_only()
		_finish()
		return
	if part != "bot":
		await _boot()
	var dead_nest := {}
	for e in get_nodes_in_group("moths"):
		if int(e.get_meta("nest", 0)) == 1: _nest.append(e)
		if String(e.get_meta("chamber", "")) != "":
			dead_nest[e] = true
	if part != "bot" and part != "fps":
		await _chamber(dead_nest.keys())
	root.get_node("Director").set_process(false)
	for e in get_nodes_in_group("enemies"):
		if not e in _nest: e.queue_free()
	_place(-70.0)
	_hold(["aim_right"])
	if part == "fps":
		await _frames(60)                                   # gniazdo dopiero wjeżdża w kadr
	elif part != "bot":
		_looks()
		await _sleep_pose()
	_p.flashlight = true
	if part == "bot":
		await _bot()
		_finish()
		return
	await _wake()
	_ok(_on_glass().size() == 12, "cały rój siedzi na latarce (%d z 12)" % _on_glass().size())
	await _frames(20)
	await _light()
	for pose in [["postój", ["aim_right"], 20], ["bieg", ["aim_right", "move_right"], 40], ["w kucki", ["aim_right", "crouch"], 40],
			["celowanie w górę", ["aim_right", "aim_up"], 40], ["celowanie w dół", ["aim_right", "aim_down"], 40]]:
		_hold(pose[1])
		var worst := 0.0
		var hop := 0.0
		var flying := Vector2i(99, 0)
		var loose := 0
		_p._beam.energy = 0.0                               # dołek migotania w chwili przeglądu świateł
		_v._scan_lights()
		var lit_on := _spot() != Vector3.INF
		var fps := maxf(1.0 / root.get_process_delta_time(), 60.0)
		for i in int(float(pose[2]) * fps / 60.0):
			await process_frame
			_p.battery = 180.0
			if i < 3: continue
			var lamp := _spot()
			lit_on = lit_on and lamp != Vector3.INF
			if lamp == Vector3.INF:
				continue
			var up := 0
			for e in _on_glass():
				if _model(e) == null: continue
				loose += int(_hop(e) <= 0.0 and float(_model(e).moth_sit) < 0.99)
				var sits: bool = float(_model(e).moth_sit) > 0.99
				if sits: worst = maxf(worst, _model(e).position.distance_to(lamp))
				else: hop = maxf(hop, _model(e).position.distance_to(lamp))
				up += int(float(_model(e).moth_sit) < 0.5)
			flying = Vector2i(mini(flying.x, up), maxi(flying.y, up))
		_ok(worst > 0.0 and worst <= GLASS_MAX, "%s: ćmy trzymają się wylotu reflektora (najdalej %.2f m)" % [pose[0], worst])
		_ok(hop > 0.0 and hop <= HOP_MAX and flying.x >= 2 and flying.y <= 7, "%s: zawsze kilka podlatuje przy szkle (%d–%d z 12, do %.2f m)" % [pose[0], flying.x, flying.y, hop])
		_ok(loose == 0, "%s: zmiana celowania nie zrywa siedzących (%d prób)" % [pose[0], loose])
		_ok(lit_on, "%s: latarka z rojem nie znika ze sceny" % pose[0])
	await _turn()
	_p.flashlight = false
	_hold(["aim_right", "aim_up"])                        # zgaszona i podniesiona: rój ma iść za bronią, a nie zostać pod kątem z chwili zgaszenia
	await _frames(int(0.4 / root.get_process_delta_time()))
	var a: float = _p.aim_dir.angle()
	var astray := 0.0
	for e in _on_glass(): astray = maxf(astray, _model(e).position.distance_to(_v._torch_at(_p, Vector3(cos(a), -sin(a), 0.0))))
	_ok(absf(angle_difference(_p._beam.global_rotation, a)) < 0.01 and astray > 0.0 and astray <= HOP_MAX, "zgaszona latarka z rojem dalej idzie za bronią (najdalej %.2f m)" % astray)
	_hold(["aim_right"])
	var glow := 0.0
	for e in _on_glass(): glow = maxf(glow, _glow(e))
	_ok(_on_glass().size() == 12 and glow < 0.02, "zgaszona latarka: ćmy jeszcze na szkle, ale już nie świecą (%.2f)" % glow)
	_ok(_shade() == null or not _shade().visible, "zgaszona latarka: cienie i poświata szkła znikają razem z żarówką")
	await _home()
	_place(80.0)                                          # …i z drugiej strony gniazda: miejsce w gronie bywa wtedy dalej niż punkt w symulacji
	_hold(["aim_left"])
	_p.flashlight = true
	await _turn_early()
	_p.flashlight = false
	await _home()
	_place(-70.0)
	_hold(["aim_right"])
	await _frames(int(0.5 / root.get_process_delta_time()))
	if part == "fps":
		_p.flashlight = true
		await _cut()
		await _death()
		_finish()
		return
	await _back_in_view()
	_p.flashlight = true
	await _cut()
	await _death()
	_p.flashlight = false
	await _revive()
	await _alive_again()
	await _swing()
	await _ledges()
	await _midfall()
	await _near_floor()
	await _unseen()
	await _wall()
	await _around(true)
	await _around(false)
	_finish()

func _boot() -> void:
	var sight = load("res://scripts/sight.gd")
	var near: Node = null
	var woke := {}
	for e in get_nodes_in_group("moths"):
		if e.active: woke[int(e.get_meta("nest", 0))] = true
		for l in get_nodes_in_group("mission_lamps"):
			if near == null and int(e.get_meta("nest", 0)) < 1000 and e._home.distance_to(l.bulb_pos()) < 420.0 \
					and sight.clear(e.get_world_2d().direct_space_state, e._home, l.bulb_pos()): near = e
	_ok(woke.is_empty(), "wszystkie gniazda śpią od startu (obudzone: %s)" % str(woke.keys()))
	_ok(near != null and near._beh.nearest_light(420.0).is_empty(), "śpiąca ćma, która widzi lampę misji, nie reaguje na nią")
	near.active = true
	var lt: Dictionary = near._beh.nearest_light(420.0)
	near.active = false
	_ok(not lt.is_empty() and (lt["node"] as Node).is_in_group("mission_lamps"), "obudzoną lampa misji wabi")
	# świeżo postawiona nie patrzy na światło w pierwszych krokach fizyki, kiedy promień wzroku przechodzi jeszcze przez skałę nowej mapy
	_p.flashlight = true
	var at: Vector2 = _p._beam.global_position + Vector2(20.0, -20.0)
	get_first_node_in_group("level")._add_enemy("TBoot", "cma", at)
	var fresh: Node = get_first_node_in_group("level").get_node("TBoot")
	await physics_frame
	await physics_frame
	var early: bool = fresh.active
	for i in 26: await physics_frame                       # razem z jej kolejką w fali pobudki (`STIR_S`)
	_ok(not early and fresh.active, "nowa ćma patrzy na światło dopiero po wczytaniu kolizji mapy (od razu: %s, potem: %s)" % [early, fresh.active])
	fresh.free()
	_p.flashlight = false

## Obrót z rojem na latarce w lewo i z powrotem: rój jedzie z lufą, a nie przez ciało gracza.
func _turn() -> void:
	var worst := 0.0
	var swept := 0.0
	var was := _spot()
	var loose := 0
	for i in 80:
		_hold(["aim_left"] if i < 40 else ["aim_right"])
		await process_frame
		_p.battery = 180.0
		var lamp := _spot()
		if lamp == Vector3.INF: continue
		swept += lamp.distance_to(was)
		was = lamp
		for e in _on_glass():
			if _hop(e) > 0.0: continue
			loose += int(float(_model(e).moth_sit) < 0.99)
			worst = maxf(worst, _model(e).position.distance_to(lamp))
	_ok(_on_glass().size() == 12 and swept > 1.0 and worst > 0.0 and worst <= GLASS_MAX and loose == 0, "obrót w lewo i z powrotem: siedzące jadą z latarką i nie odrywają się (najdalej %.2f m, oderwań %d, droga lufy %.1f m)" % [worst, loose, swept])

## Ile ćm ma którą odmianę barwy.
func _tones(ms: Array) -> Dictionary:
	var n := {}
	for e in ms:
		var tone: Variant = _tone(e)
		n[tone] = int(n.get(tone, 0)) + 1
	return n

func _tone(e: Node) -> Variant:
	return (_model(e)._mats[0] as ShaderMaterial).get_shader_parameter("tone")

## Model i odmiany barwy (etap 4).
func _looks() -> void:
	var mesh: Mesh = _model(_nest[0])._mesh.mesh
	var s := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	var tris := int(s["index_count"]) / 3
	var far := tris
	for l in s.get("lods", []): far = mini(far, (l["index_data"] as PackedByteArray).size() / 6)
	_ok(mesh.get_surface_count() == 1 and tris > 1500 and tris <= 2000 and far <= 1000 and _model(_nest[0])._mesh.lod_bias < 1.0, "model: %d trójkątów z bliska (do 2000), %d z daleka (do 1000)" % [tris, far])
	var shaders := {}
	var tones := _tones(_nest)
	var bad: Array[String] = []
	for e in _nest:
		var sm: ShaderMaterial = _model(e)._mats[0]
		shaders[sm.shader] = true
		if float(sm.get_shader_parameter("eye_glow")) != 0.0: bad.append("oczy świecą")
		for k in ["albedo_tex", "normal_tex", "orm_tex"]:
			var tex: Texture2D = sm.get_shader_parameter(k)
			var how := FileAccess.get_file_as_string(tex.resource_path + ".import") if tex != null else ""
			if tex == null or maxi(tex.get_width(), tex.get_height()) > 512 or not "compress/mode=2" in how or (k == "normal_tex") != ("compress/normal_map=1" in how): bad.append(k)
		if not bool(sm.get_shader_parameter("has_normal")) or not bool(sm.get_shader_parameter("has_orm")): bad.append("bez normalnych albo ORM")
	_ok(bad.is_empty(), "tekstury 512 px z kompresją VRAM, oczy nie świecą %s" % str(bad))
	_ok(shaders.size() == 1 and tones.size() == 3 and not tones.has(null) and tones.values().min() >= 3, "trzy odmiany barwy w roju, jeden shader (odmiany: %s, shaderów %d)" % [tones.values(), shaders.size()])

## Siła światła szkła, którą ma shader ćmy (nie samo pole modelu: ono bywa wyzerowane, zanim trafi do materiału).
func _glow(e: Node) -> float:
	var v: Variant = (_model(e)._mats[0] as ShaderMaterial).get_shader_parameter("lamp")
	return maxf(float(_model(e).moth_lamp.w), v.w if v != null else 0.0)

func _shade() -> MultiMeshInstance3D:
	return _v._moth_shades.get((_p._beam as Node).get_instance_id())

## Rój na szkle rzuca cienie: sylwetki stoją w stożku reflektora, ruszają się i trafiają do jego mapy cieni; latarka przygasa bez mrugania.
func _light() -> void:
	var spot: SpotLight3D = null
	for id in _v._lights:
		if _v._lights[id][0] == _p._beam: spot = _v._lights[id][1]
	var s := _shade()
	if s == null or spot == null or s.spots.is_empty():
		_ok(false, "rój na szkle ma cienie w snopie")
		return
	var out := 0
	var moved := 0.0
	var dim := INF
	var most := 0.0
	var was: Vector3 = s.spots[0]
	for i in int(1.2 / root.get_process_delta_time()):
		await process_frame
		for k in s.multimesh.visible_instance_count:
			var at: Vector3 = s.spots[k]
			out += int(at.angle_to(-spot.basis.z) > deg_to_rad(spot.spot_angle) or at.length() < spot.shadow_bias + 0.2)
		moved = maxf(moved, (s.spots[0] as Vector3).distance_to(was))
		dim = minf(dim, _p._beam.energy)
		most = maxf(most, _p._beam.energy)
	_ok(s.visible and s.multimesh.visible_instance_count >= 6 and out == 0 and moved > 0.01, "rój na szkle ma ruchome cienie w snopie (%d sylwetek, %d prób poza stożkiem, ruch %.2f m)" % [s.multimesh.visible_instance_count, out, moved])
	# silnik nie wpuszcza do mapy cieni tego, czego warstwy nie widzi kamera, choćby `shadow_caster_mask` światła ją brał
	_ok(spot.shadow_enabled and (spot.shadow_caster_mask & s.layers) != 0 and (_v._cam_a.cull_mask & s.layers) != 0, "sylwetki trafiają do mapy cieni latarki")
	_ok(dim > most * 0.6, "latarka z rojem nie mruga (najciemniej %.0f%% najjaśniejszego)" % (100.0 * dim / most))
	# po zgaszeniu nic nie rozjaśnia jej na szaro: kontra, aura i rozlew latarki świecą na postacie, a nie na nią
	var stray := 0
	for l: Light3D in _v._world.find_children("*", "Light3D", true, false):
		var for_actors: bool = _v._actor_dl.any(func(a) -> bool: return a[0] == l) or _v._lights.values().any(func(a) -> bool: return a[2] == l and (a[3] or a[1] is SpotLight3D))
		stray += int(for_actors and l.light_cull_mask & _v.LAYER_MOTH != 0)
	_ok(stray == 0 and _v._cam_b.cull_mask & _v.LAYER_MOTH != 0 and _on_glass().any(func(e) -> bool: return (_model(e)._mesh as VisualInstance3D).layers == _v.LAYER_MOTH), "światła postaci nie rozjaśniają ćmy na szkle (%d)" % stray)
	var code: String = ((_model(_nest[0])._mats[0] as ShaderMaterial).shader as Shader).code
	_ok(code.get_slice("void light()", 1).contains("* thin;"), "skrzydła przepuszczają światło sceny od tyłu")
	for i in 5:
		spot.shadow_enabled = false                          # latarka poza pulą świateł z cieniem (widok rozdaje ją co chwilę od nowa)
		await process_frame
		if s.multimesh.visible_instance_count == 0: break
	_ok(s.visible and s.multimesh.visible_instance_count == 0, "latarka bez cienia: sama poświata szkła, bez sylwetek")
	_v._pick_shadows()

## Miejsce w gronie [m od punktu w symulacji], bez głębi.
func _roost(e: Node) -> Vector3:
	var r: Vector3 = _v._estate[e.get_instance_id()].get("moth_roost", Vector3.ZERO)
	return Vector3(r.x, r.y, 0.0)

## Obrót broni, gdy część roju dopiero dolatuje: model już przypisany do latarki leci dalej sam, zamiast przeskoczyć przez gracza na jej drugą stronę.
func _turn_early() -> void:
	var fps := 1.0 / root.get_process_delta_time()
	var left := true
	var turns := 0
	var wait := 0.0
	var was := {}
	var worst := 0.0
	for i in int(14.0 * fps):
		await process_frame
		wait -= 1.0 / fps
		var due := false
		for e in _on_glass():
			var mo := _model(e)
			if mo == null or bool(_v._estate[e.get_instance_id()].get("moth_on", false)) or not mo.visible:
				was.erase(e)
				continue
			if was.has(e): worst = maxf(worst, mo.position.distance_to(was[e]) / PX / maxf(60.0 / fps, 1.0))
			was[e] = mo.position
			due = true
		for e in _nest:
			if int(e._sp) != 3: was.erase(e)
		if due and wait <= 0.0 and turns < 8:
			left = not left
			turns += 1
			wait = 0.25
			_hold(["aim_left" if left else "aim_right"])
		if turns >= 2 and _on_glass().size() == 12 and not due: break
	_hold(["aim_left"])
	await _frames(int(0.4 * fps) + 1)                       # ostatni obrót kończy się tutaj, a nie w pomiarze odlotu
	_ok(turns >= 2 and _on_glass().size() == 12 and worst <= 6.0, "obrót w trakcie siadania nie przerzuca dolatujących (najwyżej %.1f px na 1/60 s, %d obrotów, na szkle %d)" % [worst, turns, _on_glass().size()])

## Faza podlotu według widoku: 0 = ma siedzieć.
func _hop(e: Node) -> float:
	return float(_v._estate[e.get_instance_id()].get("moth_hop", 0.0))

## Śpiąca poza śnie: brzuchem do stropu i ze złożonymi skrzydłami.
func _sleeps_right(mo: Node3D) -> bool:
	return float(mo._inv_w) > 0.95 and (-Basis(mo._moth_q).z).y < -0.95 and float((mo._mats[0] as ShaderMaterial).get_shader_parameter("wing")) > 25.0

## Rój, który zasnął poza kadrem, po powrocie w kadr od razu śpi, zamiast obracać się na oczach gracza.
func _back_in_view() -> void:
	_p.flashlight = true
	for i in 420:
		await process_frame
		if _on_glass().size() == 12: break
	_p.flashlight = false
	_p.set_physics_process(false)
	for e in _nest: e._beh._detach()
	await _frames(30)
	var at := _p.global_position
	_p.global_position += Vector2(700.0, 0.0)
	await _frames(20)
	var flew := _nest.filter(func(e) -> bool: return e.active and not _model(e).visible).size()
	for i in 900:
		await process_frame
		if _nest.all(func(e) -> bool: return not e.active): break
	_p.global_position = at
	var good := {}
	var bad := 0
	for i in 60:
		await process_frame
		for e in _nest:
			if _model(e).visible and not good.has(e):
				good[e] = true
				bad += int(not _sleeps_right(_model(e)))
	_ok(flew == 12 and good.size() == 12 and bad == 0, "zasnęły poza kadrem (%d leciało): po powrocie od pierwszej klatki śpią (%d z 12, źle %d)" % [flew, good.size(), bad])
	_p.set_physics_process(true)
	# lecąca w prawo wychodzi z kadru i wraca lecąc w lewo: od drugiej klatki głową w lewo
	var mo: Node3D = (load("res://scripts/enemy3d.gd") as Script).new()
	_v.add_child(mo)
	mo.setup("cma")
	for i in 70:
		mo.skip_skeleton = i >= 40 and i < 60 and i != 45                 # w klatce 45 mignęła na skraju kadru
		mo.position.x += 0.05 if i < 58 else -0.05
		mo.pose(1.0 / 60.0, "idle", true, Color.WHITE)
		if i == 61: break
	_ok(Basis(mo._moth_q).y.x < -0.5, "wraca w kadr, lecąc w drugą stronę: od razu głową w stronę lotu (%.2f)" % Basis(mo._moth_q).y.x)
	mo.free()

## Rój przy lampie misji i przy flarze nie szoruje po stropie ani po ziemi.
func _around(lamp: bool) -> void:
	_p.flashlight = false
	for e in _nest:
		e.reset_enemy()
	await _frames(5)
	var c := Vector2.ZERO
	var lit: Node2D = null
	if lamp:
		for l in get_nodes_in_group("mission_lamps"):
			if lit == null or l.bulb_pos().distance_to(_nest[0]._home) < lit.bulb_pos().distance_to(_nest[0]._home): lit = l
		lit.lit = true
		c = lit.bulb_pos()
	else:
		_place(-70.0)
		get_first_node_in_group("level").spawn_flare(_p.global_position + Vector2(30.0, -6.0), Vector2.ZERO)
		await _frames(60)
		lit = get_nodes_in_group("flares")[0]
		c = lit.global_position
	for k in 12:
		_nest[k].global_position = c + Vector2(4.0 * k - 24.0, 22.0 if lamp else -26.0)
		_nest[k].wake("light")
	var touch := 0
	var seen := 0
	var near := 0.0
	var spread := 0.0
	for i in 420:
		await physics_frame
		if i < 90: continue
		var mid := Vector2.ZERO
		for e in _nest: mid += e.global_position / 12.0
		for e in _nest:
			seen += 1
			touch += int(e.global_position.y < c.y - 8.0 if lamp else e.global_position.y > _p.global_position.y - 2.0)
			near += e.global_position.distance_to(lit.bulb_pos() if lamp else lit.global_position)
			spread += e.global_position.distance_to(mid)
	_ok(touch < seen * 0.04 and near / seen < 45.0 and spread / seen > 6.0, "%s: rój krąży luźno i nie szoruje po %s (dotyka przez %.1f%% czasu, średnio %.0f px od światła, %.0f px od środka roju)" % ["lampa misji" if lamp else "flara", "stropie" if lamp else "ziemi", 100.0 * touch / seen, near / seen, spread / seen])
	if not lamp: lit.queue_free()
	for e in _nest: e.reset_enemy()

## Największy ruch modelu ponad to, co wolno: 3 px na 1/60 s albo sam lot (px na klatkę). `process_frame` przychodzi po kroku fizyki, a przed widokiem, więc
## model pokazuje jeszcze poprzedni krok — stąd większa z dwóch ostatnich prędkości.
var _pos := {}
var _vel := {}
var _sim := {}
var _lamp_was := Vector3.INF
var _lag: Array[float] = []             ## px: o ile lecący model jest za symulacją
var _seen := 0                 ## zmierzone ruchy widocznych modeli
func _jump() -> float:
	var over := 0.0
	var lamp: Vector3 = _v._moth_lamp(_p)[1]
	for e in _nest:
		var mo := _model(e)
		if mo == null: continue
		var dt := root.get_process_delta_time()
		var fly: float = e.velocity.length() * maxf(dt, 1.0 / 60.0)
		var ride: Vector3 = lamp - _lamp_was if int(e._sp) == 3 and _lamp_was != Vector3.INF else Vector3.ZERO          # siedząca jedzie z latarką
		if _pos.has(e) and mo.visible:                                   # ukryty model view3d.gd przesuwa co 4 klatki (`OFFSCREEN_ENEMY_EVERY`): to nie skok, bo go nie widać
			_seen += 1
			var most := maxf(fly, float(_vel[e]))
			if dt > 0.02:                                                # kilka kroków fizyki w klatce: prędkość z ostatniego nie opisuje całej drogi
				most = maxf(most, minf(e.global_position.distance_to(_sim[e]), float(e._def["speed"]) * 2.4 * dt)) + 0.3 * dt * 60.0
			over = maxf(over, minf(mo.position.distance_to(_pos[e]), (mo.position - ride).distance_to(_pos[e])) / PX - maxf(3.0 * maxf(dt * 60.0, 1.0), most + 1.0))
			if int(e._sp) != 3 and e.active: _lag.append((_v._estate[e.get_instance_id()].get("moth_rest", Vector3.ZERO) as Vector3).length() / PX)
		if mo.visible: _pos[e] = mo.position
		else: _pos.erase(e)
		_vel[e] = fly
		_sim[e] = e.global_position
	_lamp_was = lamp
	return over

## Gniazdo we śnie: brzuchem do stropu, każda w swoją stronę, w skupisku zamiast rzędu; co jakiś czas któraś drgnie.
func _sleep_pose() -> void:
	await _frames(40)                                       # gniazdo dopiero wjechało w kadr
	var yaws := {}
	var z := Vector2(INF, -INF)
	var hang := true
	for e in _nest:
		var b: Basis = Basis(_model(e)._moth_q)
		hang = hang and (-b.z).y < -0.95
		yaws[int(fposmod(rad_to_deg(atan2(b.y.z, b.y.x)), 360.0) / 45.0)] = true
		z = Vector2(minf(z.x, _model(e).position.z), maxf(z.y, _model(e).position.z))
	_ok(hang and yaws.size() >= 5 and z.y - z.x > 0.15, "śpią brzuchem do stropu, w %d z 8 kierunków, rozstawione w głąb o %.2f m" % [yaws.size(), z.y - z.x])
	var xs := _nest.map(func(e) -> float: return _model(e).position.x)
	xs.sort()
	var lone := 0.0
	for i in range(1, 12): lone = maxf(lone, xs[i] - xs[i - 1])
	_ok(lone < 0.45 and xs[11] - xs[0] < 2.4, "śpią w jednym gronie (szerokość %.2f m, największa przerwa %.2f m)" % [xs[11] - xs[0], lone])
	var wing := {}
	var first := {}
	var turned := {}
	for i in 420:
		await process_frame
		for e in _nest:
			var w: float = (_model(e)._mats[0] as ShaderMaterial).get_shader_parameter("wing")
			var s: Vector2 = wing.get(e, Vector2(INF, -INF))
			wing[e] = Vector2(minf(s.x, w), maxf(s.y, w))
			if not first.has(e): first[e] = _model(e)._moth_q
			if (first[e] as Quaternion).angle_to(_model(e)._moth_q) > 0.05: turned[e] = true
	var moved := wing.values().filter(func(s: Vector2) -> bool: return s.y - s.x > 12.0).size()
	_ok(moved == 12 and turned.size() >= 10, "w 7 s każda śpiąca choć raz drgnęła skrzydłami (%d z 12) i ułożyła się inaczej (%d)" % [moved, turned.size()])

## Zryw falą, własne fazy skrzydeł, lot przodem do kierunku ruchu, lądowanie bez skoku.
func _wake() -> void:
	var first := -1
	var last := -1
	var over := 0.0
	var ahead := Vector2.ZERO
	var span := {}
	_pos.clear()
	_lamp_was = Vector3.INF
	_lag.clear()
	for i in 1200:
		await process_frame
		_p.battery = 180.0
		over = maxf(over, _jump())
		var up := _nest.filter(func(e) -> bool: return e.active)
		if first < 0 and not up.is_empty(): first = i
		if last < 0 and up.size() == 12: last = i
		for e in up:
			var mo := _model(e)
			var w: float = (mo._mats[0] as ShaderMaterial).get_shader_parameter("wing")
			var s: Vector2 = span.get(e, Vector2(INF, -INF))
			span[e] = Vector2(minf(s.x, w), maxf(s.y, w))
			if int(e._sp) == 0 and mo._moth_v.length() > 3.0 and mo._inv_w < 0.01:
				ahead += Vector2(Basis(mo._moth_q).y.dot(mo._moth_v.normalized()), 1.0)
		if _on_glass().size() == 12: break
	var wave := float(last - first) * root.get_process_delta_time()
	_lag.sort()
	_ok(_lag[int(_lag.size() * 0.9)] < 0.5, "model leci tam, gdzie symulacja, bez ciągnięcia się za nią (90%% klatek do %.2f px)" % _lag[int(_lag.size() * 0.9)])
	_ok(first >= 0 and last >= 0 and wave >= 0.15 and wave <= 0.42, "gniazdo zrywa się falą (%.2f s)" % wave)
	_ok(over <= 0.01, "pobudka, lot i siadanie bez skoku modelu (najwyżej %.2f px ponad lot)" % maxf(over, 0.0))
	_ok(ahead.y > 50.0 and ahead.x / ahead.y > 0.5, "ciało leci głową do przodu (średni cosinus %.2f)" % (ahead.x / maxf(ahead.y, 1.0)))
	# tempo każdej jest inne, więc przypadkiem spotyka się czasem 5: liczy się mediana z sekundy
	var most: Array[int] = []
	for i in 60:
		await process_frame
		_p.battery = 180.0
		var bins := {}
		for e in _nest:
			var k := int(float(_model(e)._wing_ph) * 10.0)
			bins[k] = int(bins.get(k, 0)) + 1
		most.append(int(bins.values().max()))
	most.sort()
	_ok(most[30] <= 4 and most[59] <= 7, "skrzydła bez wspólnego taktu (w jednej dziesiątej cyklu zwykle %d z 12, najwięcej %d)" % [most[30], most[59]])
	_ok(span.values().all(func(s: Vector2) -> bool: return s.y - s.x > 60.0), "w locie skrzydła robią pełny zamach")
	# zawias w shaderze idzie wzdłuż tułowia (oś y siatki), więc rozpiętość musi leżeć w x: poprzednia bryła miała ją gdzie indziej i skrzydła stały
	var box: AABB = (_model(_nest[0])._mesh as MeshInstance3D).mesh.get_aabb()
	_ok(box.size.x > 2.0 * box.size.z and box.size.y > 2.0 * box.size.z, "siatka leży tak, jak zakłada zawias skrzydeł (%s)" % str(box.size))

## Zgaszone światło: odlot, powrót i zaśnięcie bez skoku.
func _home() -> void:
	var over := 0.0
	var dark := 0
	var tight := INF
	_seen = 0
	_pos.clear()
	_lamp_was = Vector3.INF
	var fps := 1.0 / root.get_process_delta_time()
	for i in int(15.0 * fps):
		await process_frame
		over = maxf(over, _jump())
		dark = dark + 1 if _on_glass().is_empty() else 0
		if dark >= fps * 0.67 and dark <= fps * 1.83:                       # szukają światła, które zgasło (`LOST_MEMORY` 2 s)
			var mid := Vector2.ZERO
			for e in _nest: mid += e.global_position / 12.0
			var far := 0.0
			for e in _nest: far += e.global_position.distance_to(mid) / 12.0
			tight = minf(tight, far)
		if _nest.all(func(e) -> bool: return not e.active): break
	await _frames(40)
	var awake := _nest.filter(func(e) -> bool: return e.active or e.global_position.distance_to(e._home) >= 0.5)
	for e in awake.slice(0, 4):
		print("  nie śpi: %s aktywna=%s od domu %.1f px, bez światła %.1f s, światło %s" % [e.name, e.active, e.global_position.distance_to(e._home), e._lose_t, e._beh._lt.get("kind", "-")])
	_ok(awake.is_empty(), "bez światła rój wraca pod strop i zasypia (%d nie śpi)" % awake.size())
	_ok(tight >= 3.0 and tight < 40.0, "po zgaszeniu światła szukają go rozproszone, a nie w jednym punkcie (średnio %.1f px od środka)" % tight)
	_ok(over <= 0.01 and _seen > fps * 12.0, "odlot, powrót i zaśnięcie bez skoku modelu (najwyżej %.2f px ponad lot, %d ruchów w kadrze)" % [maxf(over, 0.0), _seen])

func _chamber(ms: Array) -> void:
	var keys := {}
	for e in ms: keys[int(e.get_meta("nest", 0))] = true
	_ok(ms.size() == 8 and keys.size() == 1, "komora: jeden trzepot na gniazdo (%d ćm, kluczy %d)" % [ms.size(), keys.size()])
	var paths: Dictionary = (load("res://scripts/audio_manifest.gd") as Script).get_script_constant_map()["PATHS"]
	# punkty są na zmianę 3 i 6 px pod stropem; bliżej niż 2,8 px ćmę zasłania brzeg skały od strony kamery
	var space := _p.get_world_2d().direct_space_state
	_p.global_position = (ms[3] as Node2D).global_position + Vector2(0.0, 24.0)
	await _frames(30)
	var gaps := []
	for e in ms:
		var mo := _model(e)
		if mo == null: continue
		var from := Vector2(mo.position.x / PX, e.global_position.y + 2.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters2D.create(from, from - Vector2(0.0, 24.0), 1))
		gaps.append(-mo.position.y / PX - float((hit["position"] as Vector2).y) if not hit.is_empty() else INF)
	_ok(gaps.size() == 8 and gaps.all(func(g) -> bool: return float(g) > 2.8 and float(g) < 4.6), "komora: śpiące wiszą na widocznym stropie, nie w powietrzu i nie za skałą (px pod nim: %s)" % str(gaps.map(func(g) -> String: return "%.1f" % float(g))))
	var tones := _tones(ms.filter(func(e) -> bool: return _model(e) != null))
	_ok(tones.size() == 3 and not tones.has(null) and tones.values().min() >= 2, "komora: trzy odmiany barwy (%s)" % str(tones.values()))
	_ok([1, 2, 3].all(func(i: int) -> bool: return paths.has("moth_flutter_%d" % i) and ResourceLoader.exists(String(paths["moth_flutter_%d" % i]))), "dźwięk zrywu gniazda istnieje w 3 wariantach")
	# przebita komora woła pobudkę dla każdej swojej ćmy: ma wyjść jedna fala, a nie osiem naraz
	for z in _m.find_children("*", "", true, false):
		if z.has_method("_wake_chamber") and String(z.name) == String(ms[0].get_meta("chamber", "")):
			z._wake_chamber(z.chamber_px().get_center())
	var at_once := ms.filter(func(e) -> bool: return e.active).size()
	var wave := 0
	while wave < 60 and not ms.all(func(e) -> bool: return e.active):
		await physics_frame
		wave += 1
	_ok(at_once == 1 and wave >= 9 and wave <= 24, "przebita komora zrywa się falą (od razu %d z 8, wszystkie po %.2f s)" % [at_once, wave / 60.0])

## Połowa ginie na szkle, połowa w locie: bez skoku w chwili śmierci, a na ziemi (jedna na kładce) leżą, zanim znikną.
## Cios w część roju: rozprysk, poza zabitych, odskok ocalałych i snop.
func _cut() -> void:
	var fr := root.get_process_delta_time() * 60.0                # progi „na klatkę” są dla 60 kl./s
	for i in _in(6.0):
		await process_frame
		if _on_glass().size() == 12: break
	await _frames(_in(0.33))
	var sat := _on_glass()
	var hit := sat.slice(0, 4)
	var kept := sat.slice(4)
	var q := {}
	var spun := {}
	var wing := {}
	var at := {}
	for e in hit:
		q[e] = _model(e)._moth_q
		spun[e] = 0.0
		wing[e] = float((_model(e)._mats[0] as ShaderMaterial).get_shader_parameter("wing"))
		at[e] = _model(e).position
	var last := {}
	for e in kept: last[e] = _model(e).position
	var seq: int = _v.stat_burst_seq
	for e in hit: e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
	var puffs: Array = _v._burst_busy.map(func(b) -> Node: return b[0]).filter(func(b) -> bool: return int(b.get_meta("seq", 0)) > seq)
	var kinds := {}
	var astray := 0.0
	for b: CPUParticles3D in puffs:
		var code: String = ((b.mesh as QuadMesh).material as ShaderMaterial).shader.code
		var kind := "strzępy" if "rim" in code else ("łuski" if float(((b.mesh as QuadMesh).material as ShaderMaterial).get_shader_parameter("glint")) > 0.0 else "pyłek")
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		astray = maxf(astray, hit.map(func(e) -> float: return (at[e] as Vector3).distance_to(b.position)).min())
	_ok(kinds == {"łuski": 4, "strzępy": 4, "pyłek": 1}, "cios: z każdej zabitej lecą łuski i strzępy skrzydeł, pyłek raz (%s)" % str(kinds))
	_ok(puffs.all(func(b) -> bool: return b.layers == _v.LAYER_WORLD and not "unshaded" in ((b.mesh as QuadMesh).material as ShaderMaterial).shader.code), "łuski za graczem i widoczne tylko w świetle")
	_ok(astray < 0.12, "łuski lecą stamtąd, gdzie widać ćmę (najdalej %.2f m)" % astray)
	var mats := {}
	for b in puffs: mats[(b.mesh as QuadMesh).material] = true
	_ok(mats.size() == 3, "cząstki całego roju mają trzy wspólne materiały (%d)" % mats.size())
	var turn := 0.0
	var flap := 0.0
	var away := 0.0
	var step := 0.0
	var still := {}
	for e in kept: still[e] = e.global_position - _p.global_position
	for i in _in(1.0):
		await process_frame
		if i == 1: _ok(int(_p.moth_cover) == kept.size(), "snop wraca od razu po ciosie (na szkle %d)" % int(_p.moth_cover))
		for e in hit:
			var mo := _model(e)
			var w := float((mo._mats[0] as ShaderMaterial).get_shader_parameter("wing"))
			var by := (q[e] as Quaternion).angle_to(mo._moth_q)
			turn = maxf(turn, by)
			spun[e] += by
			if i < _in(0.066): flap = maxf(flap, absf(w - float(wing[e])))
			q[e] = mo._moth_q
			wing[e] = w
		for e in kept:
			var now := _model(e).position
			step = maxf(step, now.distance_to(last[e]))
			last[e] = now
			if i > _in(0.08) and i < _in(0.33): away = maxf(away, now.distance_to(_spot()))
	_ok(spun.values().min() > 4.5, "zabita wiruje przez cały upadek (obrót razem co najmniej %.1f rad)" % spun.values().min())
	_ok(turn < 0.42 * fr, "…bez skoku pozy (najwyżej %.2f rad na klatkę)" % turn)
	var pace: Array = hit.map(func(e) -> float: return float(_model(e)._moth_fall))
	_ok(pace.max() - pace.min() > 0.15, "zabite opadają każda swoim tempem, nie jedną grudą (%.2f–%.2f m/s)" % [pace.min(), pace.max()])
	_ok(flap < 26.0 * maxf(fr, 1.0), "skrzydła zabitej ruszają od swojego kąta (najwyżej %.0f° na klatkę)" % flap)
	_ok(away > 0.45 and step < 0.10 * maxf(fr, 1.0), "ocalałe pryskają od ciosu (do %.2f m) płynnie (%.3f m na klatkę)" % [away, step])
	var home := 0.0
	for e in kept: home = maxf(home, _model(e).position.distance_to(_spot()))
	_ok(home <= HOP_MAX and kept.all(func(e) -> bool: return int(e._sp) == 3 and (e.global_position - _p.global_position).distance_to(still[e]) < 6.0), "…i wracają na szkło; w symulacji cały czas na nim siedzą (%.2f m)" % home)
	for e in hit: e.reset_enemy()
	await _frames(_in(0.66))

func _death() -> void:
	for i in _in(6.0):
		await process_frame
		if _on_glass().size() == 12: break
	for k in 6:
		_nest[k].global_position += Vector2(-10.0 - 4.0 * k - (30.0 if k == 5 else 0.0), -40.0)          # w locie, wysoko
		_nest[k]._beh._detach()
	var shelf: Vector2 = _nest[5].global_position + Vector2(0.0, 20.0)
	var body := _shelf(shelf)
	await _frames(_in(0.2))
	shelf = _nest[5].global_position + Vector2(0.0, 20.0)          # lata, jak chce: kładka znów dokładnie pod nią
	body.global_position = shelf
	await physics_frame
	await physics_frame
	var floor_y: float = -(_p.global_position.y) * PX
	var last := {}
	for e in _nest:
		last[e] = _model(e).position
		if int(e._sp) == 3:
			e.global_position += Vector2(2.5, 2.9)          # zamach w kroku ciosu: latarka jest już dalej niż w ostatniej klatce obrazu (u klienta: pozycja z sieci)
		e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
	var jump := 0.0
	var low := {}
	var sunk := {}
	var front := 0
	var spun := {}
	for i in _in(7.0):
		await process_frame
		for e in _nest:
			var mo := _model(e)
			if mo == null or bool(mo.get("finished")): continue
			if mo._dead_t < mo._moth_settle(): spun[e] = Basis(mo._moth_q).z.y <= 0.0          # którą stroną leciała tuż przed ułożeniem
			jump = maxf(jump, mo.position.distance_to(last[e]))
			last[e] = mo.position
			low[e] = mo.position.y - (-(shelf.y - 2.0) * PX if e == _nest[5] else floor_y)
			front += int(i > 0 and (mo._mesh as VisualInstance3D).layers & _v.LAYER_MOTH != 0)
			if not sunk.has(e) and mo._dead_t >= mo._settle_t() and mo._sink_y == 0.0: sunk[e] = _under(mo)
	_ok(sunk.size() == 12 and sunk.values().all(func(h) -> bool: return absf(float(h)) < 0.012), "tułów martwej leży na gruncie, nie w nim (%s)" % str(sunk.values().map(func(h) -> String: return "%.3f" % float(h))))
	_ok(jump < 0.08 * maxf(root.get_process_delta_time() * 60.0, 1.0), "zabita ćma nie skacze (najwyżej %.3f m na klatkę)" % jump)
	var high := low.values().filter(func(h) -> bool: return absf(float(h)) > 0.17)
	var back := 0
	var laid := 0
	var flips := 0
	for e in _nest:
		var mo := _model(e)
		var w: float = (mo._mats[0] as ShaderMaterial).get_shader_parameter("wing")
		var up: float = (-Basis(mo._moth_q).z).y                    # grzbiet w górę albo w dół
		back += int(up < 0.0)
		flips += int(spun.get(e, up < 0.0) != (up > 0.0))
		laid += int(absf(up) > 0.95 and w * up > 0.0)              # skrzydła uniesione od ziemi, a nie wbite w nią
	_ok(laid == 12 and flips == 0, "martwe leżą płasko, skrzydłami nad ziemią, tą stroną, którą leciały (%d z 12, na grzbiecie %d, przewróconych %d)" % [laid, back, flips])
	_ok(low.size() == 12 and high.is_empty(), "wszystkie zabite opadły na grunt, a jedna na kładkę, przez którą żywa przelatuje (najdalej %.2f m)" % float(low.values().reduce(func(a, b): return maxf(a, absf(b)), 0.0)))
	_ok(front == 0, "zabita na szkle wraca do warstwy świata")
	_ok(_nest.all(func(e) -> bool: return _glow(e) == 0.0), "zabitej na zapalonej latarce nie oświetla szkło, z którego spadła")
	_ok(_nest.all(func(e) -> bool: return bool(_model(e).get("finished"))), "ciała znikają po upadku")
	body.free()

## m: najniższy punkt tułowia nad gruntem pod martwą, z ugięciem dokładanym w shaderze (`rag_offset`).
func _under(mo: Node3D) -> float:
	var mat := mo._mats[0] as ShaderMaterial
	var mid: Variant = mat.get_shader_parameter("rag_mid")
	var tip: Variant = mat.get_shader_parameter("rag_tip")
	var low := INF
	for p: Vector3 in (mo._mesh as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if absf(p.x) > 0.02: continue
		var h := clampf(p.y / mo._model_h, 0.0, 1.0)
		var bend := (mid as Vector3 if mid != null else Vector3.ZERO) * (1.0 - absf(2.0 * h - 1.0)) + (tip as Vector3 if tip != null else Vector3.ZERO) * maxf(2.0 * h - 1.0, 0.0)
		low = minf(low, (mo._mesh.global_transform * (p + bend)).y - mo.global_position.y)
	return low

func _shelf(at: Vector2) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = 1 << 4
	body.collision_mask = 0
	var cs := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(26.0, 4.0)
	cs.shape = box
	body.add_child(cs)
	_m.add_child(body)
	body.global_position = at
	return body

## Restart misji zaraz po śmierci na szkle: żywa wisi od razu w swoim miejscu, w warstwie świata.
func _revive() -> void:
	var was := _nest.map(_tone)
	for e in _nest: e.reset_enemy()
	var off := 0.0
	var front := 0
	var seen := {}
	var awake := 0
	for i in 40:
		await process_frame
		for e in _nest:
			if i < 1 or not _model(e).visible or bool(_model(e).get("finished")): continue
			if not seen.has(e):
				seen[e] = _model(e).position
				awake += int(not _sleeps_right(_model(e)))
			off = maxf(off, _model(e).position.distance_to(seen[e]))
			off = maxf(off, _model(e).position.distance_to(_to3(e.global_position, _model(e).position.z) + _roost(e)))
			front += int((_model(e)._mesh as VisualInstance3D).layers & _v.LAYER_MOTH != 0)
	_ok(seen.size() == 12 and off < 0.02 and front == 0 and awake == 0, "po restarcie misji każda od pierwszej klatki w obrazie śpi na swoim miejscu (%d z 12, najdalej %.2f m, w warstwie graczy %d, w złej pozie %d)" % [seen.size(), off, front, awake])
	_ok(not null in was and _nest.map(_tone) == was, "po restarcie misji każda ma tę samą odmianę barwy")

func _to3(at: Vector2, z: float) -> Vector3:
	return Vector3(at.x * PX, -at.y * PX, z)

## Restart misji z żywym rojem na szkle: po chwili każda wisi u siebie, w warstwie świata, a klienci dostają stan od razu.
func _alive_again() -> void:
	_place(-70.0)
	_hold(["aim_right"])
	_p.flashlight = true
	for i in 420:
		await process_frame
		if _on_glass().size() == 12: break
	var sat := _on_glass().size()
	await _frames(20)
	_p.flashlight = false
	for e in _nest: e.reset_enemy()
	var told := _nest.all(func(e) -> bool: return e._beh._sleep_sync <= 0.0)
	await _frames(3)
	var off := 0.0
	var front := 0
	var awake := 0
	var glow := 0.0
	for e in _nest:
		glow = maxf(glow, _glow(e))
		awake += int(not _sleeps_right(_model(e)))
		off = maxf(off, _model(e).position.distance_to(_to3(e._home, _model(e).position.z) + _roost(e)))
		front += int((_model(e)._mesh as VisualInstance3D).layers & _v.LAYER_MOTH != 0)
	_ok(glow == 0.0, "restart z rojem na szkle gasi na nich światło szkła (%.2f)" % glow)
	_ok(sat == 12 and told and off < 0.02 and front == 0 and awake == 0, "restart z rojem na szkle: każda śpi u siebie, w warstwie świata (na szkle było %d, najdalej %.2f m, w warstwie graczy %d, w złej pozie %d)" % [sat, off, front, awake])

## Cios zabija cały rój z własnej latarki także wtedy, gdy zamach wyniósł ją z rojem za głowę.
func _swing() -> void:
	_p.flashlight = true
	for i in 420:
		await process_frame
		if _on_glass().size() == 12: break
	var sat := _on_glass().size()
	var up: Vector2 = _p.global_position + Vector2(-14.0, -30.0)
	for e in _nest: e.global_position = up
	_p.weapons._server_melee(_p.global_position + Vector2(0.0, -9.0), Vector2.RIGHT, _p.weapons.melee_id, _p.player_id)
	var left := _nest.filter(func(e) -> bool: return e.alive).size()
	await _loot()
	_ok(sat == 12 and left == 0, "cios zabija cały rój z własnej latarki, choć zamach wyniósł ją za głowę (zostało %d z %d)" % [left, sat])
	_ok(_nest.all(func(e) -> bool: return e.global_position.is_equal_approx(up)), "zabite na latarce giną tam, gdzie były, więc pył i łup nie wypadają z brzucha gracza")
	_p.flashlight = false
	for e in _nest: e.reset_enemy()
	await _frames(20)

## Łup z rozbitego gniazda: obok gracza, w zasięgu kroku, a nie na jego hełmie.
func _loot() -> void:
	var items := get_nodes_in_group("pickups").filter(func(i) -> bool: return not bool(i._landed))
	var near := INF
	var far := 0.0
	var over := INF
	for i in 70:
		await process_frame
		for it in items:
			if not is_instance_valid(it): continue
			var dx := absf(it.global_position.x - _p.global_position.x)
			over = minf(over, dx)
			if it._landed:
				near = minf(near, dx)
				far = maxf(far, dx)
	_ok(items.size() == 2 and over >= 12.0 and near < INF and far <= 45.0, "łup z gniazda spada obok gracza (znajdźki: %d, w locie co najmniej %.0f px od niego, leżą do %.0f px)" % [items.size(), over, far])

## Skąd wypada łup (`enemy_moth.gd: _loot_at`) w trudnym terenie: nigdy za krawędź, przez ścianę ani z kładki na dół, przy każdym podskoku znajdźki.
func _ledges() -> void:
	var e: Node2D = _nest[0]
	var lv := get_first_node_in_group("level")
	var serial: int = lv._pickup_serial
	var home: Vector2 = e.global_position
	var at := Vector2(e._home.x, -9000.0)
	_p.set_physics_process(false)
	# [nazwa, bryły terenu, od–do: gdzie może leżeć łup, wysokość gracza nad podłogą, czy musi leżeć obok, warstwa: 1 skała, 16 kładka]
	for c: Array in [
			["krawędź 20 px w prawo", [Rect2(-120.0, 0.0, 140.0, 10.0), Rect2(20.0, 90.0, 200.0, 10.0)], -120.0, 20.0, 0.0, true],
			["krawędź 30 px w lewo", [Rect2(-30.0, 0.0, 150.0, 10.0)], -30.0, 120.0, 0.0, true],
			["ściana 12 px w prawo", [Rect2(-120.0, 0.0, 200.0, 10.0), Rect2(12.0, -60.0, 10.0, 60.0)], -120.0, 12.0, 0.0, true],
			["kładka nad ziemią", [Rect2(-18.0, 0.0, 78.0, 4.0), Rect2(-200.0, 40.0, 400.0, 10.0)], -18.0, 60.0, 0.0, true],
			["gracz w skoku", [Rect2(-120.0, 0.0, 240.0, 10.0)], -120.0, 120.0, 34.0, true],
			["wąska półka", [Rect2(-26.0, 0.0, 52.0, 4.0), Rect2(-200.0, 60.0, 400.0, 10.0)], -26.0, 26.0, 0.0, false],
			["kładka 32 px", [Rect2(-16.0, 0.0, 32.0, 4.0), Rect2(-200.0, 60.0, 400.0, 10.0)], -16.0, 16.0, 0.0, false, 16],
			["stopy na krawędzi kładki", [Rect2(-36.0, 0.0, 32.0, 4.0), Rect2(-200.0, 60.0, 400.0, 10.0)], -36.0, -4.0, 0.0, false, 16],
			["mur za plecami i krawędź", [Rect2(-120.0, 0.0, 134.0, 4.0), Rect2(-44.0, -60.0, 10.0, 60.0), Rect2(-200.0, 60.0, 400.0, 10.0)], -34.0, 14.0, 0.0, false],
			["próg 16 px w dół", [Rect2(-20.0, 0.0, 40.0, 16.0), Rect2(-200.0, 16.0, 400.0, 10.0)], -44.0, 44.0, 0.0, true],
			["w skoku nad przepaścią", [], -30.0, 30.0, 0.8003, false]]:
		if (c[1] as Array).is_empty(): at.y = 8100.0          # tu suma z 200 px zaokrągla się w Vector2 inaczej niż w zwykłej liczbie
		var body := _solid(c[1], at, c[6] if c.size() > 6 else 1)
		_p.global_position = at + Vector2(0.0, -0.5 - float(c[4]))
		await physics_frame
		await physics_frame
		e.global_position = _p.global_position + Vector2(9.0, -16.0)
		var bad: Array[String] = []
		for k in 24:
			lv._pickup_serial = serial + k
			var from: Vector2 = e._beh._loot_at(lv) - at
			var land: float = from.x + e._beh.Pickup.toss(lv.next_item()).x * e._beh.LOOT_AIR
			if land < float(c[2]) or land > float(c[3]) or absf(from.y + 10.0) > 1.5 or (bool(c[5]) and minf(absf(land), absf(from.x)) < 12.0): bad.append("%.0f→%.0f" % [from.x, land])
		_ok(bad.is_empty(), "łup zostaje na poziomie gracza: %s %s" % [c[0], str(bad)])
		body.free()
	lv._pickup_serial = serial
	e.global_position = home
	_p.set_physics_process(true)

## Restart misji, gdy zabite są jeszcze w powietrzu: każda od razu śpi u siebie, bez reszty odrzutu.
func _midfall() -> void:
	_place(-70.0)
	_hold(["aim_right"])
	_p.flashlight = true
	for i in _in(7.0):
		await process_frame
		if _on_glass().size() == 12: break
	await _frames(20)
	for e in _nest: e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
	await _frames(12)
	var air := _nest.filter(func(e) -> bool: return _model(e)._dead_t > 0.0 and _model(e)._dead_t < _model(e)._land_t).size()
	_p.flashlight = false
	for e in _nest: e.reset_enemy()
	await _frames(3)
	var off := 0.0
	var awake := 0
	for e in _nest:
		awake += int(not _sleeps_right(_model(e)))
		off = maxf(off, _model(e).position.distance_to(_to3(e._home, _model(e).position.z) + _roost(e)))
	_ok(air == 12 and off < 0.02 and awake == 0, "restart w trakcie upadku: każda od razu śpi u siebie (w powietrzu było %d, najdalej %.2f m, w złej pozie %d)" % [air, off, awake])
	await _frames(20)

## Zabita tuż przy ziemi (`up` px nad nią): bez drogi w dół nie sunie po gruncie, a przy krótkiej staje w bok razem z upadkiem.
func _near_floor() -> void:
	var e: Node2D = _nest[0]
	for up: float in [0.8, 2.4]:
		e.reset_enemy()
		await _frames(4)
		e.global_position = _p.global_position + Vector2(24.0, -up)
		await _frames(8)
		e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
		await process_frame
		var mo := _model(e)
		var slid := 0.0
		var last := Vector3.INF
		for i in _in(0.8):
			await process_frame
			if up >= 1.0 and mo.death_drop() < mo._drop_total: continue
			var now: Vector3 = mo._tilt.global_position * Vector3(1.0, 0.0, 1.0)          # z kołysaniem w locie, nie samo miejsce modelu
			if last.is_finite(): slid += now.distance_to(last)
			last = now
		_ok(slid < 0.02 and (mo._drop_total == 0.0) == (up < 1.0), "zabita %.1f px nad ziemią nie sunie po gruncie (%.3f m, spadek %.2f m)" % [up, slid, mo._drop_total])
	e.reset_enemy()
	await _frames(20)

## Zabita poza kadrem leży tam, gdzie zginęła, a nie tam, gdzie widziano ją ostatnio.
func _unseen() -> void:
	var e: Node2D = _nest[0]
	_p.set_physics_process(false)
	_p.global_position += Vector2(700.0, 0.0)
	await _frames(40)
	var hidden: bool = not _model(e).visible
	e.global_position += Vector2(60.0, 0.0)
	e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
	await _frames(6)                                           # model poza kadrem odświeża się co 4 klatki
	var off := absf(_model(e).position.x - e.global_position.x * PX)
	_ok(hidden and not e.alive and off < 0.05, "zabita poza kadrem spada tam, gdzie zginęła (obok o %.2f m)" % off)
	# wraca w kadr, zanim spadnie: kładzie się płynnie, choć poza kadrem poza stała
	e.reset_enemy()
	await _frames(8)
	e.global_position = _p.global_position + Vector2(-700.0 + 20.0, -60.0)
	await _frames(8)
	e.take_hit({"amount": 5.0, "dir": Vector2.RIGHT, "pos": e.global_position, "shooter": 0, "type": "melee"})
	await _frames(8)
	var away: bool = not _model(e).visible
	_p.global_position -= Vector2(700.0, 0.0)
	_p._camera.reset_smoothing()
	var was: Quaternion = _model(e)._moth_q
	var turn := 0.0
	var seen := 0
	for i in 400:
		await process_frame
		if _model(e)._dead_t > _model(e)._land_t + 0.3: break
		if not _model(e).visible: continue
		seen += int(_model(e)._dead_t < _model(e)._land_t)
		if seen > 1: turn = maxf(turn, was.angle_to(_model(e)._moth_q))
		was = _model(e)._moth_q
	_ok(away and seen > 5 and _model(e)._dead_t > _model(e)._land_t and turn < 0.42, "zabita wchodzi w kadr w locie i kładzie się bez skoku pozy (najwyżej %.2f rad na klatkę, w locie %d klatek)" % [turn, seen])
	_p.set_physics_process(true)

## Szkło wsunięte w ścianę: grunt pod nią liczy się obok ściany, więc ciało nie zastyga w powietrzu.
func _wall() -> void:
	var e: Node2D = _nest[0]
	var body := _solid([Rect2(0.0, -60.0, 40.0, 120.0), Rect2(-80.0, 30.0, 80.0, 10.0)], Vector2(e._home.x, -9000.0))         # ściana i grunt przed nią
	await physics_frame
	await physics_frame
	var drop: float = _v.corpse_drop(e, body.global_position + Vector2(6.0, 0.0))
	_ok(absf(drop / PX - 30.0) < 1.5, "zabita przy lufie w ścianie spada na grunt przed nią (%.1f px)" % (drop / PX))
	var into: float = _v._moth_fling(e, body.global_position + Vector2(6.0, 0.0), -1.0, 13)
	var close: float = _v._moth_fling(e, body.global_position + Vector2(-4.0, 0.0), -1.0, 13)
	var free: float = _v._moth_fling(e, body.global_position + Vector2(-4.0, 0.0), 1.0, 13)
	_ok(into == 0.0 and close >= 0.0 and close < 4.0 * PX and free < -0.3, "odrzut nie wpycha zabitej w ścianę ani przez nią (w murze %.2f, przed nim %.2f, od niego %.2f m)" % [into, close, free])
	body.free()
	# cienka ściana (8 px), gracz z lewej, a bliższy brzeg i niższy grunt z prawej; nad lewą stroną strop tuż nad ćmą
	body = _solid([Rect2(0.0, -60.0, 8.0, 120.0), Rect2(-80.0, 30.0, 80.0, 10.0), Rect2(8.0, 50.0, 80.0, 10.0), Rect2(-80.0, -70.0, 80.0, 40.0)], Vector2(e._home.x, -9000.0))
	_p.set_physics_process(false)
	_p.global_position = body.global_position + Vector2(-14.0, 14.0)
	await physics_frame
	await physics_frame
	drop = _v.corpse_drop(e, body.global_position + Vector2(5.0, 0.0))
	_ok(absf(drop / PX - 30.0) < 1.5, "ze szkła w cienkiej ścianie spada po stronie gracza (%.1f px)" % (drop / PX))
	drop = _v.corpse_drop(e, body.global_position + Vector2(-20.0, -29.5))
	_ok(absf(drop / PX - 59.5) < 1.5, "zabita pod samym stropem spada na grunt pod sobą (%.1f px)" % (drop / PX))
	drop = _v.corpse_drop(e, body.global_position + Vector2(-20.0, -36.0))
	_ok(absf(drop / PX - 66.0) < 1.5, "zabita na lufie uniesionej w strop spada na ziemię (%.1f px)" % (drop / PX))
	body.free()
	# gruba skała po stronie gracza, wolne miejsce tylko po drugiej
	body = _solid([Rect2(-60.0, -60.0, 64.0, 120.0), Rect2(4.0, 30.0, 80.0, 10.0)], Vector2(e._home.x, -9000.0))
	_p.global_position = body.global_position + Vector2(-70.0, 14.0)
	await physics_frame
	await physics_frame
	drop = _v.corpse_drop(e, body.global_position + Vector2(-2.0, 10.0))
	_ok(absf(drop / PX - 20.0) < 1.5, "gdy po stronie gracza jest sama skała, spada po drugiej (%.1f px)" % (drop / PX))
	body.free()
	_p.set_physics_process(true)

## Bryły terenu `rects` [px] wokół punktu `at`.
func _solid(rects: Array, at: Vector2, layer := 1) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	for r in rects:
		var cs := CollisionShape2D.new()
		var box := RectangleShape2D.new()
		box.size = r.size
		cs.shape = box
		cs.position = r.get_center()
		body.add_child(cs)
	_m.add_child(body)
	body.global_position = at
	return body

## `--part=boot`: sam start innej mapy.
func _boot_only() -> void:
	var woke := {}
	var nests := {}
	for e in get_nodes_in_group("moths"):
		nests[int(e.get_meta("nest", 0))] = true
		if e.active: woke[int(e.get_meta("nest", 0))] = true
	_ok(not nests.is_empty() and woke.is_empty(), "start mapy: wszystkie gniazda śpią (%d, obudzone: %s)" % [nests.size(), str(woke.keys())])

## `--part=bot` (bez `--nobot`): bot z zapaloną latarką stoi obok hosta; rój przesłania tylko tę latarkę, na której siedzi.
func _bot() -> void:
	var bot: Node2D = null
	for p in get_nodes_in_group("players"):
		if p != _p: bot = p
	_ok(bot != null and int(bot.display_id) != int(_p.display_id), "jest bot z własnym `display_id` (%s)" % ("%d, host %d" % [bot.display_id, _p.display_id] if bot != null else "brak"))
	if bot == null: return
	bot.set_physics_process(false)
	bot.flashlight = false
	for i in 420:
		await process_frame
		if _on_glass().size() == 12: break
	bot.global_position = _p.global_position + Vector2(5.0, 0.0)
	bot.flashlight = true
	await _frames(30)
	_ok(int(_p.moth_cover) == 12 and int(bot.moth_cover) == 0 and is_equal_approx(bot.beam_mult, 1.0), "rój na latarce hosta nie przesłania latarki bota obok (%d / %d)" % [_p.moth_cover, bot.moth_cover])
	var own := 0
	var other := 0
	for id in _v._lights:
		var l3: Light3D = _v._lights[id][1]
		if not l3 is SpotLight3D or _shade() == null: continue
		if _v._lights[id][0] == _p._beam: own += int(l3.shadow_caster_mask & _shade().layers != 0)
		else: other += int(l3.shadow_caster_mask & _shade().layers != 0)
	_ok(own == 1 and other == 0, "cienie roju rysuje tylko latarka, na której siedzi (%d, cudze %d)" % [own, other])
	_p.flashlight = false
	for i in 420:
		await process_frame
		if int(bot.moth_cover) == 12: break
	_ok(int(bot.moth_cover) == 12 and int(_p.moth_cover) == 0 and _on_glass().all(func(e) -> bool: return e._beh.host_player() == bot), "po zgaszeniu przesiada się na latarkę bota (%d)" % bot.moth_cover)
	await _frames(40)
	var at := _p.global_position
	_p.set_physics_process(false)
	_p.global_position += Vector2(500.0, 0.0)            # bot z rojem poza kadrem, jego snop może w kadr sięgać
	await _frames(30)
	var gone := _on_glass().filter(func(e) -> bool: return not _model(e).visible).size()
	var least := 99
	for i in 12:
		await process_frame
		least = mini(least, (_v._moth_seats.get(bot, []) as Array).size())
	_p.global_position = at
	_p.set_physics_process(true)
	_ok(gone == 12 and least >= 11, "rój na latarce spoza kadru ma cień w każdej klatce (poza kadrem %d, najmniej %d)" % [gone, least])
	await _frames(30)
	bot.weapons._server_melee(bot.global_position + Vector2(0.0, -9.0), bot.aim_dir, bot.weapons.melee_id, bot.player_id)
	_ok(_nest.all(func(e) -> bool: return not e.alive), "cios bota zabija cały rój z jego latarki")
	for e in _nest: e.reset_enemy()
	for i in 420:
		await process_frame
		if int(bot.moth_cover) == 12: break
	var sat := int(bot.moth_cover)
	bot._go_down()
	await _frames(20)
	_ok(sat == 12 and int(bot.moth_cover) == 0 and is_equal_approx(bot.beam_mult, 1.0) and _on_glass().is_empty()
		and _nest.all(func(e) -> bool: return e.alive and (_model(e)._mesh as VisualInstance3D).layers & _v.LAYER_MOTH == 0), "z powalonego gracza rój odlatuje (przesłonięcie %d → %d)" % [sat, bot.moth_cover])
	bot.dead = false
	bot.hp = 100
	for i in 420:
		await process_frame
		if int(bot.moth_cover) == 12: break
	_ok(int(bot.moth_cover) == 12, "po podniesieniu rój siada znowu")
	bot.queue_free()
	_ok(_on_glass().all(func(e) -> bool: return e._beh.host_player() == null), "bot, który właśnie znika, nie trzyma już ćmy")
	await _frames(20)
	_ok(_on_glass().is_empty(), "po zniknięciu bota rój odlatuje")

func _finish() -> void:
	_ok(_errors.list.is_empty(), "bez błędów skryptu %s" % str(_errors.list.slice(0, 3)))
	print("[MOTH-VIEW] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)
