extends SceneTree
## Krata w zachodniej bramie pompowni 1.2 (arena_gate.gd, arena_gate3d.gd, od 1.7.1151) na prawdziwej mapie, bez okna:
##  - dane mapy: otwór jest wolny, nad i pod nim mur, w hali czeka potwór, na którego ryk krata reaguje; pod podniesioną mieści się wyprostowany;
##  - model idzie za symulacją w każdej klatce, opuszczony zamyka cały otwór, podniesiony mieści się pod dachem, a prowadnice, czujnik i próg nie
##    wchodzą w przejście; łańcuchy sięgają bębna, lampka świeci przy opuszczonej, wstrząs mija;
##  - opada, gdy Rzeźnik walczy, a wszyscy są w hali; nie przy śpiącym, nie gdy ktoś jest na zewnątrz, niesie go Żerca albo leży powalony za bramą,
##    nie gdy w bramie coś stoi, Stalker już poluje albo cel mapy jest wykonany;
##  - opuszczona zatrzymuje graczy, wrogów, skrzynie i beczki, a kule i wzrok przechodzą; Stalker trzyma się z dala, Dyrektor nikogo nie przysyła;
##  - podnosi się, gdy ktoś jest na zewnątrz, po śmierci potwora (także gdy zniknie), w ciszy i po celu, skokami zębatki; pod uniesioną da się przejść;
##  - kto wbiegł pod spadającą, staje obok niej; restart misji od razu ją podnosi; prawdziwa walka od ryku do śmierci;
##  - dźwięki: spadek, huk i wciągarka grają w swojej chwili i trwają tyle co ruch (te same liczby co w generatorze `bake_sfx.py`).
## `--part=bot` bez `--nobot`: na bota za bramą krata czeka 4 s dłużej, a bot staje przed nią i na nią nie skacze.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_arena_gate.gd -- --host --nobot --mission=z1_m2 --view3dheadless --port=24979
##   → ostatni wiersz: [ARENA-GATE] PASS / FAIL (n)
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
var _fails := 0
var _m: Node
var _v: Node
var _lv: Node
var _p: Node2D
var _g: Node2D                                 ## krata (symulacja)
var _foe: Node2D
var _audio: Node
var _noise: Node
var _gate_script: GDScript
var _gone := 0.0                               ## najdalej obraz od symulacji (m), przez cały test
var _errors := Errors.new()

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

## Woła `job` po całej pracy klatki.
class After extends Node:
	var job: Callable
	func _process(_delta: float) -> void:
		job.call()

## Drugi gracz do liczenia stron bramy: istnieje tylko w obrębie jednego wywołania.
class Mate extends Node2D:
	var is_bot := false
	var dead := false
	var held := false
	func is_held() -> bool:
		return held

func _ok(cond: bool, msg: String) -> void:
	print("[ARENA-GATE] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_audio = root.get_node("Audio")
	_noise = root.get_node("NoiseMgr")
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)
	_run()

func _steps(n: int) -> void:
	for i in n:
		await physics_frame

## Sekundy do spełnienia `cond`, −1 — nie spełniło się przez `span` s.
func _until(cond: Callable, span: float) -> float:
	for i in ceili(span / DT):
		if cond.call():
			return float(i) * DT
		await physics_frame
	return -1.0

func _heard(fam: String, fading := false) -> bool:
	for p: AudioStreamPlayer2D in _audio._pos_pool:
		if p.playing and p.get_meta("fam", "") == fam and p.has_meta("fade") == fading:
			return true
	return false

func _put(x: float) -> void:
	_p.global_position = Vector2(x, _g.sill())
	_p.velocity = Vector2.ZERO

func _inside() -> void:
	_put(227.0 * 16.0)

func _outside() -> void:
	_put(212.0 * 16.0)

## Zamrożony Rzeźnik „walczy” (ma na celu gracza) albo nie.
func _fight(on: bool) -> void:
	_foe.active = on
	_foe.set("_target", _p if on else null)
	_foe.set("_has_lead", false)
	_foe.set("_alert", 0.0)

## Krata opuszczona i nieruchoma: gracz w hali, potwór walczy.
func _shut() -> bool:
	_inside()
	_fight(true)
	_g._since = 99.0
	var t: float = await _until(func() -> bool: return _g.closed and _g._still, 8.0)
	return t >= 0.0

## Krata na zapadce od razu.
func _up() -> void:
	_fight(false)
	_inside()
	_g.reset()
	await _steps(2)

func _model3d() -> Node3D:
	return _v.get("_arena_gate")

## Trójkąty siatek `names` wchodzą w pudło (układ kraty).
func _crosses(names: Array, box: AABB) -> Array:
	var bad: Array = []
	for n: String in names:
		var mi := _model3d().get_node(n) as MeshInstance3D
		var f := mi.mesh.get_faces()
		for i in range(0, f.size(), 3):
			var b := AABB(mi.transform * f[i], Vector3.ZERO).expand(mi.transform * f[i + 1]).expand(mi.transform * f[i + 2])
			if b.grow(0.0005).intersects(box):
				bad.append(n)
				break
	return bad

func _data() -> void:
	var def: Dictionary = (_lv.MAPS[_lv.map_id] as GDScript).get_script_constant_map()["ARENA_GATE"]
	var rows: Array = _lv.get("_map")
	var c := int(def["col"])
	var solid := "#C"
	var shut: Array = []
	for r in range(int(def["rows"][0]), int(def["rows"][1]) + 1):
		if solid.contains((rows[r] as String)[c]):
			shut.append(r)
	_ok(shut.is_empty() and solid.contains((rows[int(def["rows"][0]) - 1] as String)[c]) and solid.contains((rows[int(def["rows"][1]) + 1] as String)[c]),
		"brama w kolumnie %d: wiersze %s wolne, nad nimi i pod nimi mur" % [c, str(def["rows"])])
	_ok(absi(int(def["hall"][0]) - c) == 1 or absi(int(def["hall"][2]) - c) == 1, "hala zaczyna się tuż za kolumną bramy")
	_ok(_foe != null and _foe.kind == "rzeznik" and _foe.alive and not _foe.active, "krata czeka na śpiącego Rzeźnika z hali")
	var tall := float((load("res://scripts/enemy_defs.gd") as GDScript).tall_need("rzeznik"))
	_ok(_g.raised >= tall + 4.0, "podniesiona wisi %.0f px nad progiem, Rzeźnik potrzebuje %.0f px" % [_g.raised, tall])
	_ok(not _g.closed and _g.lift == _g.raised and _g._shape.disabled and not _noise.stalker_hold, "na starcie mapy na zapadce, bez kolizji")
	var others: Array = []
	for id: String in _lv.MAPS:
		if id != _lv.map_id and (_lv.MAPS[id] as GDScript).get_script_constant_map().has("ARENA_GATE"):
			others.append(id)
	_ok(others.is_empty(), "inne mapy bez kraty %s" % str(others))

func _look() -> void:
	var g3 := _model3d()
	_ok(g3 != null, "widok 3D ma model kraty")
	if g3 == null:
		return
	var half := 0.0
	var at: Dictionary = (load("res://scripts/building3d.gd") as GDScript).door_at(floori(_g.global_position.x / 16.0), roundi(_g.sill() / 16.0) - 1)
	half = float(at["hw"])
	var high := float(at["y1"]) - float(at["y0"])
	var grate := g3.get_node("Grate") as Node3D
	var bars := (grate.get_node("Bars") as MeshInstance3D).mesh.get_aabb()
	_ok(absf(bars.position.y) < 0.001 and bars.end.y > high and bars.position.z < -half - 0.1 and bars.end.z > half + 0.1,
		"krata sięga od zębów nad otwór (%.2f z %.2f m) i w obie prowadnice (±%.2f, brama ±%.2f m)" % [bars.end.y, high, bars.end.z, half])
	_ok(g3.position.y + grate.position.y + bars.end.y < g3.position.y + g3.gate_top() + 0.001, "podniesiona mieści się w prowadnicach")
	var hoist := (g3.get_node("Hoist") as MeshInstance3D).mesh.get_aabb()
	var roof := -16.0 * 16.0 * PX - 0.25
	_ok(g3.position.y + hoist.end.y < roof, "wciągarka pod płytą dachu (%.2f m luzu)" % (roof - g3.position.y - hoist.end.y))
	var way := AABB(Vector3(-0.6, 0.02, -half + 0.01), Vector3(1.2, high - 0.03, half * 2.0 - 0.02))
	_ok(_crosses(["Rails", "Hoist", "Sill", "Slots", "Sensor", "Lamp", "Horn"], way).is_empty(), "nieruchome części nie wchodzą w przejście %s" % str(_crosses(["Rails", "Hoist", "Sill", "Slots", "Sensor", "Lamp", "Horn"], way)))
	_ok(_lamp_e() < 1.0, "na zapadce lampka tylko się żarzy (%.1f)" % _lamp_e())
	_ok(_chain_ok(), "łańcuchy sięgają bębna: %s" % _chain_text())

func _lamp_e() -> float:
	return (_model3d().get("_lamp") as StandardMaterial3D).emission_energy_multiplier

## Najwyższe rysowane ogniwo kończy się na bębnie (±1,5 ogniwa).
func _chain_gap() -> float:
	var g3 := _model3d()
	var mm: MultiMesh = (g3.get("_chain") as MultiMeshInstance3D).multimesh
	var link := 0.09
	return float(g3.get("_reel")) - ((g3.get_node("Grate") as Node3D).position.y + float(g3.get("_lug")) + float(mm.visible_instance_count / 2) * link)

func _chain_ok() -> bool:
	return _chain_gap() > -0.001 and _chain_gap() < 0.14

func _chain_text() -> String:
	var mm: MultiMesh = (_model3d().get("_chain") as MultiMeshInstance3D).multimesh
	return "%d z %d ogniw, %.2f m do osi bębna" % [mm.visible_instance_count, mm.instance_count, _chain_gap()]

## W każdej klatce obrazu: krata tam, gdzie mówi symulacja.
func _watch() -> void:
	var g3 := _model3d()
	if g3 == null or not is_instance_valid(g3):
		return
	_gone = maxf(_gone, absf((g3.get_node("Grate") as Node3D).position.y + float(g3.get_script().get_script_constant_map()["SINK"]) - _g.seen() * PX))

func _asleep() -> void:
	_fight(false)
	_inside()
	_ok(await _until(func() -> bool: return _g.closed, 2.0) < 0.0, "śpiący Rzeźnik: krata nie rusza")
	_outside()
	_fight(true)
	_ok(await _until(func() -> bool: return _g.closed, 2.5) < 0.0, "walka przez bramę, gracz na zewnątrz: krata nie rusza")

func _falls() -> void:
	_inside()
	_fight(true)
	var wait: float = await _until(func() -> bool: return _g.closed, 2.0)
	_ok(absf(wait - 0.6) < 0.06, "gracz w hali, Rzeźnik walczy: zapadka puszcza po %.2f s" % wait)
	_ok(_heard("gate_fall") and not _heard("gate_slam"), "gra spadek")
	_ok(_noise.stalker_hold and not root.get_node("Director")._can_spawn_now(), "Stalker trzyma się z dala, Dyrektor nikogo nie przysyła")
	var t := 0.0
	var back := 0.0                                         # w górę przed uderzeniem
	var step := 0.0
	var was: float = _g.lift
	while _g.lift > 0.0 and t < 3.0:
		await physics_frame
		t += DT
		back = maxf(back, _g.lift - was)
		step = maxf(step, was - _g.lift)
		was = _g.lift
	_ok(t > 0.94 and t < 1.06 and back <= 0.0 and step < 2.2, "spada swobodnie przez %.2f s, najwyżej %.1f px na krok" % [t, step])
	await physics_frame
	_ok(_heard("gate_slam") and not _heard("gate_fall"), "przy progu huk zamiast brzęku")
	var up := 0.0
	var rest := 0.0
	while not _g._still and rest < 1.0:
		await physics_frame
		rest += DT
		up = maxf(up, _g.lift)
	_ok(rest > 0.2 and rest < 0.4 and up > 0.5 and up < 3.0 and _g.lift == 0.0, "odbija się o %.1f px i staje po %.2f s" % [up, rest])
	await _steps(20)
	_ok(absf(_lamp_e() - 5.0) < 0.01, "lampka czujnika świeci (%.1f)" % _lamp_e())
	_ok(_chain_ok(), "łańcuchy sięgają bębna także po opuszczeniu: %s" % _chain_text())

func _ray(mask: int, y: float) -> bool:
	var q := PhysicsRayQueryParameters2D.create(Vector2(_g.global_position.x - 30.0, _g.sill() - y), Vector2(_g.global_position.x + 30.0, _g.sill() - y), mask)
	return not _p.get_world_2d().direct_space_state.intersect_ray(q).is_empty()

func _holds() -> void:
	var L: GDScript = load("res://scripts/layers.gd")
	var free := true
	var held := true
	for y: float in [4.0, 20.0, 40.0, 60.0]:
		free = free and not _ray(L.WORLD | L.PLATFORM | L.SHOT_TARGET | L.SOUND | L.FIRE, y)
		held = held and _ray(L.WALL, y)
	_ok(free and held, "na całej wysokości kule, wzrok i dźwięk przechodzą, ruch nie")
	var stop: Array = []
	for b: Node2D in [_p, _foe]:
		var w := ((b.get_node("CollisionShape2D") as CollisionShape2D).shape as RectangleShape2D).size.x * 0.5
		for side: float in [1.0, -1.0]:
			var from := Transform2D(0.0, Vector2(_g.global_position.x + side * (w + 14.0), _g.sill() - 1.0))
			stop.append((b as CharacterBody2D).test_move(from, Vector2(-side * 30.0, 0.0)))
	_ok(stop == [true, true, true, true], "gracz i Rzeźnik nie przejdą z żadnej strony %s" % str(stop))
	var barrel: RigidBody2D = null                          # beczka z hali, pchana na kratę
	for p in get_nodes_in_group("props"):
		if p is RigidBody2D and str(p.get("kind")) == "barrel" and (barrel == null or absf(p.global_position.x - _g.global_position.x) < absf(barrel.global_position.x - _g.global_position.x)):
			barrel = p
	_ok(barrel != null and _g.hall.has_point(barrel.global_position - Vector2(0.0, 4.0)), "przy bramie stoi beczka")
	var near := INF
	for i in 90:
		barrel.sleeping = false
		barrel.linear_velocity.x = -120.0
		await physics_frame
		near = minf(near, barrel.global_position.x - _g.global_position.x)
	_ok(near > 7.0 and near < 12.0, "beczka pchana na kratę staje na niej (%.1f px od osi)" % near)
	barrel.freeze = true
	barrel.global_position = _g.hall.get_center() + Vector2(0.0, _g.hall.size.y * 0.5 - 1.0)

func _opens() -> void:
	# próg czasu zamknięcia minął już w poprzednich krokach
	_outside()
	await _steps(2)
	_ok(not _g.closed and _heard("gate_lift") and not _noise.stalker_hold, "ktoś jest na zewnątrz: krata od razu idzie w górę, Stalker wolny")
	var t := 0.0
	var halts := 0
	var ran := false
	var was: float = _g.lift
	var duck := -1.0
	while not _g._still and t < 8.0:
		await physics_frame
		t += DT
		var goes: bool = _g.lift - was > 0.001
		halts += int(ran and not goes)
		ran = goes
		was = _g.lift
		if duck < 0.0 and not _p.test_move(Transform2D(0.0, Vector2(_g.global_position.x - 20.0, _g.sill() - 1.0)), Vector2(40.0, 0.0)):
			duck = _g.lift
	_ok(t > 4.2 and t < 4.6 and halts >= 11 and halts <= 12, "wciągarka: %.2f s, %d zębów" % [t, halts])
	_ok(duck > 20.0 and duck < 28.0, "człowiek przechodzi pod kratą od %.0f px" % duck)
	_ok(_g.lift == _g.raised and _g._shape.disabled, "na zapadce bez kolizji")
	await _steps(20)
	_ok(_lamp_e() < 1.0 and _chain_ok(), "lampka przygasa, łańcuchy nawinięte (%s)" % _chain_text())
	_inside()
	_fight(true)
	_ok(await _until(func() -> bool: return _g.closed, 1.0) >= 0.0, "wrócił do hali: znowu opada")

func _ends() -> void:
	# śmierć potwora
	_ok(await _shut(), "opuszczona przed śmiercią Rzeźnika")
	_foe.alive = false
	var t: float = await _until(func() -> bool: return not _g.closed, 4.0)
	_ok(absf(t - 1.5) < 0.1, "po śmierci Rzeźnika podnosi się po %.2f s" % t)
	_foe.alive = true
	await _up()
	# potwór zniknął z mapy
	_ok(await _shut(), "opuszczona przed zniknięciem Rzeźnika")
	_g.foe = null
	t = await _until(func() -> bool: return not _g.closed, 4.0)
	_ok(absf(t - 1.5) < 0.1, "bez Rzeźnika na mapie też się podnosi (%.2f s)" % t)
	_ok(await _until(func() -> bool: return _g.closed, 4.0) < 0.0, "i zostaje na zapadce")
	_g.foe = _foe
	await _up()
	# cisza
	_ok(await _shut(), "opuszczona przed ciszą")
	_fight(false)
	_foe.active = true
	t = await _until(func() -> bool: return not _g.closed, 6.0)
	_ok(absf(t - 4.0) < 0.1, "Rzeźnik stracił ślad: podnosi się po %.2f s ciszy" % t)
	await _up()

## Wynik liczenia stron przy danych graczach [kolumna, wiersz, bot, powalony, niesiony] obok prawdziwego (w hali).
func _count(list: Array) -> Array:
	_inside()
	var made: Array = []
	for d: Array in list:
		var n := Mate.new()
		n.is_bot = d[2]
		n.dead = d[3]
		n.held = d[4]
		_lv.add_child(n)
		n.global_position = Vector2(float(d[0]) * 16.0 + 8.0, float(d[1] + 1) * 16.0)
		n.add_to_group("players")
		made.append(n)
	_g._count()
	var out := [_g._in, _g._out, _g._mates_out, _g._may_fall()]
	_g._quiet = 0.0
	out.append(_g._free_why())
	for n: Node in made:
		_lv.remove_child(n)
		n.free()
	_g._count()
	return out

func _sides() -> void:
	_fight(true)
	_g._since = 99.0
	var want := {
		"sam w hali": [[], [1, 0, 0, true, ""]],
		"dwóch w hali": [[[230, 25, false, false, false]], [2, 0, 0, true, ""]],
		"kolega w skoku pod dachem": [[[230, 18, false, false, false]], [2, 0, 0, true, ""]],
		"kolega za bramą": [[[214, 25, false, false, false]], [1, 1, 0, false, "outside"]],
		"kolega pod ziemią, pod halą": [[[230, 35, false, false, false]], [1, 1, 0, false, "outside"]],
		"kolega powalony w hali": [[[230, 25, false, true, false]], [1, 0, 0, true, ""]],
		"kolega powalony za bramą (trzeba do niego wyjść)": [[[214, 25, false, true, false]], [1, 1, 0, false, "outside"]],
		"kogoś w hali niesie Żerca": [[[230, 25, false, true, true]], [1, 0, 0, false, "taken"]],
		"bot za bramą": [[[214, 25, true, false, false]], [1, 0, 1, true, ""]],
		"bot powalony za bramą": [[[214, 25, true, true, false]], [1, 0, 0, true, ""]],
	}
	for k: String in want:
		var got := _count(want[k][0])
		_ok(got == want[k][1], "%s: w hali %d, na zewnątrz %d, botów %d, opadnie: %s, podniesie się: %s" % ([k] + [got[0], got[1], got[2], got[3], got[4] if got[4] != "" else "—"]))
	# wszyscy w hali leżą, a bot jest za bramą
	_p.dead = true
	var r := _count([[214, 25, true, false, false]])
	_p.dead = false
	_g._count()
	_ok(r[3] == false and r[4] == "rescue", "powalony sam w hali, bot za bramą: krata go wpuszcza (%s)" % r[4])
	# cel mapy i Stalker
	var ms = _m.get("mission")
	var phase: int = ms.phase
	ms.phase = 1
	var by_phase := [_g._may_fall(), _g._free_why()]
	ms.phase = phase
	_ok(by_phase == [false, "phase"], "cel mapy wykonany: nie opada, a opuszczona idzie w górę")
	var st := _lv.get_node_or_null("Stalker")
	_ok(st != null and not _g._stalker_about(), "Stalker 1.2 w legowisku nie przeszkadza")
	if st != null:
		var was: bool = st.awake
		st.awake = true
		var hunted: bool = _g._may_fall()
		st.awake = was
		_ok(not hunted and _g._may_fall(), "gdy Stalker poluje, krata zostaje w górze")

func _blocked() -> void:
	var crate: RigidBody2D = null
	for p in get_nodes_in_group("props"):
		if p is RigidBody2D and str(p.get("kind")) == "crate":
			crate = p
			break
	_ok(crate != null, "na mapie jest skrzynia")
	if crate == null:
		return
	crate.freeze = true
	crate.global_position = Vector2(_g.global_position.x + 2.0, _g.sill() - 1.0)
	_inside()
	_fight(true)
	_g._since = 99.0
	await _steps(3)
	_ok(await _until(func() -> bool: return _g.closed, 2.0) < 0.0, "skrzynia w bramie: krata nie opada")
	crate.global_position.x = _g.global_position.x + 4.0 + 7.0 + 0.5
	_ok(await _until(func() -> bool: return _g.closed, 1.5) >= 0.0, "skrzynia oparta o kratę z boku jej nie zatrzymuje")
	crate.global_position.x = _g.global_position.x - 600.0
	await _up()

func _rect(b: Node2D) -> Rect2:
	var cs := b.get_node("CollisionShape2D") as CollisionShape2D
	var sz := (cs.shape as RectangleShape2D).size
	return Rect2(cs.global_position - sz * 0.5, sz)

func _under() -> void:
	# [kto, przesunięcie od osi, po której stronie ma stanąć]
	for d: Array in [[_p, 3.0, 1.0, "gracz, bliżej hali"], [_p, -3.0, -1.0, "gracz, bliżej wyjścia"], [_p, 0.0, 1.0, "gracz na samej osi"], [_foe, 4.0, 1.0, "Rzeźnik"]]:
		var b: CharacterBody2D = d[0]
		var home := _foe.global_position
		_g._since = 99.0
		_inside()
		_fight(true)
		await _until(func() -> bool: return _g.closed and _g.lift < 52.0, 3.0)
		b.global_position = Vector2(_g.global_position.x + float(d[1]), _g.sill())
		var deep := 0.0
		var gate_half := 4.0
		while not _g._still:
			await physics_frame
			var rb := _rect(b)
			var over := minf(rb.end.x, _g.global_position.x + gate_half) - maxf(rb.position.x, _g.global_position.x - gate_half)
			if over > 0.0:
				deep = maxf(deep, _g.global_position.y - rb.position.y)
		var side := signf(b.global_position.x - _g.global_position.x)
		_ok(deep < 3.5 and side == float(d[2]) and absf(b.global_position.x - _g.global_position.x) < 24.0,
			"pod spadającą kratą: %s staje obok (%.0f px od osi), krata nie wchodzi w ciało (%.1f px)" % [d[3], b.global_position.x - _g.global_position.x, deep])
		_foe.global_position = home
		await _up()

func _shake() -> void:
	var g3 := _model3d()
	var grate := g3.get_node("Grate") as Node3D
	await _up()
	g3.kick(Vector2(_g.global_position.x + 40.0, _g.sill()), 400.0, 1.0)
	var far := 0.0
	for i in 20:
		await process_frame
		far = maxf(far, absf(grate.position.x))
	for i in 90:
		await process_frame
	_ok(far > 0.004 and far < 0.021 and grate.position.x == 0.0, "wstrząs obok: krata drży do %.0f mm i nieruchomieje" % (far * 1000.0))
	g3.kick(Vector2(_g.global_position.x + 900.0, _g.sill()), 400.0, 1.0)
	await process_frame
	await process_frame
	_ok(grate.position.x == 0.0, "daleki wstrząs jej nie rusza")

func _restart() -> void:
	_ok(await _shut(), "opuszczona przed restartem")
	_m._restart_mission(false)
	await _steps(2)
	_ok(not _g.closed and _g.lift == _g.raised and _g._shape.disabled and not _noise.stalker_hold, "restart misji: krata od razu na zapadce, Stalker wolny")
	_ok(not _heard("gate_lift"), "bez dźwięku wciągarki")
	_ok(_g.foe == _foe and _foe.alive and not _foe.active, "ten sam Rzeźnik śpi od nowa")

func _real() -> void:
	# prawdziwa walka: pobudka, ryk, szarże; gracz stoi i obrywa (nie ginie)
	_foe.set_physics_process(true)
	_p.set_physics_process(true)
	_inside()
	_g._since = 99.0
	await _steps(5)
	_foe.wake("test")
	var t: float = await _until(func() -> bool:
		_p._invuln = 1.0
		return _g.closed, 6.0)
	_ok(t >= 0.5 and t < 2.0, "obudzony Rzeźnik ryczy, a krata opada po %.2f s od pobudki" % t)
	var shut := true
	var out := false
	for i in 60 * 12:
		await physics_frame
		_p._invuln = 1.0
		shut = shut and _g.closed
		out = out or _foe.global_position.x < _g.global_position.x
		if i % 90 == 0:
			_put((224.0 if i % 180 == 0 else 236.0) * 16.0)
	_ok(shut and not out, "przez 12 s walki krata jest opuszczona, a Rzeźnik w hali")
	_foe.take_hit({"amount": 99999.0, "dir": Vector2.RIGHT, "pos": _foe.global_position, "shooter": 1, "type": "bullet"})
	_ok(not _foe.alive, "Rzeźnik zabity")
	t = await _until(func() -> bool: return not _g.closed, 4.0)
	_ok(absf(t - 1.5) < 0.1, "krata idzie w górę %.2f s po jego śmierci" % t)
	t = await _until(func() -> bool: return _g._still, 6.0)
	_ok(t > 0.0 and _g.lift == _g.raised, "droga wolna")
	_ok(await _until(func() -> bool: return _g.closed, 4.0) < 0.0, "zwłoki już jej nie ruszają")

func _sounds() -> void:
	var c: Dictionary = _gate_script.get_script_constant_map()
	var need := {"gate_fall": sqrt(2.0 * _g.raised / float(c["FALL_G"])), "gate_slam": 0.5, "gate_lift": float(c["LIFT_TIME"])}
	for k: String in need:
		var s: AudioStream = load("res://audio/sfx/world/%s.wav" % k)
		_ok(s != null and s.get_length() > float(need[k]) - 0.02 and s.get_length() < float(need[k]) + 2.0, "%s: %.2f s dźwięku na %.2f s ruchu" % [k, s.get_length() if s != null else 0.0, need[k]])
	# te same liczby w generatorze dźwięku
	var src := FileAccess.get_file_as_string("res://tools/bake_sfx.py")
	var py := {}
	for n: String in ["GATE_FALL", "GATE_BOUNCE", "GATE_NOTCH", "GATE_PULL", "GATE_NOTCHES", "GATE_LINK"]:
		var re := RegEx.create_from_string("(?m)^%s = ([0-9.]+)" % n)
		var hit := re.search(src)
		py[n] = float(hit.get_string(1)) if hit != null else -1.0
	var v0 := sqrt(2.0 * float(c["FALL_G"]) * _g.raised)
	var want := {"GATE_FALL": need["gate_fall"], "GATE_BOUNCE": 2.0 * v0 * float(c["BOUNCE"]) / float(c["FALL_G"]), "GATE_NOTCH": c["NOTCH"], "GATE_PULL": c["PULL"],
		"GATE_NOTCHES": float(c["LIFT_TIME"]) / float(c["NOTCH"]), "GATE_LINK": _model3d().get_script().get_script_constant_map()["LINK"]}
	var off: Array = []
	for n: String in want:
		if absf(float(py[n]) - float(want[n])) > 0.01:
			off.append("%s %.3f / %.3f" % [n, py[n], want[n]])
	_ok(off.is_empty(), "generator dźwięku zna te same czasy co ruch %s" % str(off))

func _bot() -> void:
	var bot: Node2D = null
	for p in get_nodes_in_group("players"):
		if p.is_bot:
			bot = p
	_ok(bot != null, "jest bot")
	if bot == null:
		return
	_inside()
	_fight(true)
	_g._since = 99.0
	bot.global_position = Vector2(212.0 * 16.0, _g.sill())
	# trzymany na zewnątrz, póki krata się waha
	var t: float = await _until(func() -> bool:
		if bot.global_position.x > 213.0 * 16.0:
			bot.global_position.x = 212.0 * 16.0
		return _g.closed, 8.0)
	_ok(t > 4.4 and t < 4.9, "na bota za bramą czeka: opada po %.2f s" % t)
	await _until(func() -> bool: return _g._still, 3.0)
	await _steps(180)
	var air := 0
	var lo := INF
	var hi := -INF
	for i in 240:
		await physics_frame
		air += int(not (bot as CharacterBody2D).is_on_floor())
		lo = minf(lo, bot.global_position.x)
		hi = maxf(hi, bot.global_position.x)
	_ok(_g.closed and hi < _g.global_position.x - 14.0 and lo > _g.global_position.x - 40.0 and hi - lo < 2.0 and air == 0,
		"bot stoi przed kratą (%.0f…%.0f px od niej) i nie skacze na nią (%d klatek w powietrzu)" % [lo - _g.global_position.x, hi - _g.global_position.x, air])
	# powalony gracz w hali, potem ratunek
	_p.dead = true
	t = await _until(func() -> bool: return not _g.closed, 2.0)
	_p.dead = false
	_ok(t >= 0.0, "gracz powalony w hali: krata wpuszcza bota (%.2f s)" % t)

func _run() -> void:
	for i in 3000:
		await process_frame
		_v = _m.get_node_or_null("View3D")
		_lv = get_first_node_in_group("level")
		_p = _m.get_node_or_null("Players/1")
		if _v != null and _lv != null and _p != null and _model3d() != null:
			break
	_g = _lv.get("arena_gate") if _lv != null else null
	if _g == null or _p == null or _v == null:
		_ok(false, "mapa z kratą wczytana (poziom %s, krata %s, gracz %s, widok %s)" % [_lv, _g, _p, _v])
		_finish()
		return
	_gate_script = _g.get_script()
	_foe = _g.foe
	await _steps(30)
	_data()
	root.get_node("Director").set_process(false)
	for e in get_nodes_in_group("enemies"):
		if e is CharacterBody2D and e != _foe and e.name != "Stalker":
			e.queue_free()
	_foe.set_physics_process(false)
	_p.set_physics_process(false)
	var after := After.new()
	after.job = _watch
	after.process_priority = 1000
	root.add_child(after)
	if "--part=bot" in OS.get_cmdline_user_args():
		await _bot()
		_finish()
		return
	_look()
	await _asleep()
	await _falls()
	await _holds()
	await _opens()
	await _up()
	_sides()
	await _ends()
	await _blocked()
	await _under()
	await _shake()
	_sounds()
	await _restart()
	await _real()
	_ok(_gone < 0.0015, "obraz w każdej klatce zgodny z symulacją (%.2f mm)" % (_gone * 1000.0))
	_finish()

func _finish() -> void:
	_ok(_errors.list.is_empty(), "bez błędów skryptów %s" % str(_errors.list.slice(0, 3)))
	print("[ARENA-GATE] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	_audio.quit_game(0 if _fails == 0 else 1)
