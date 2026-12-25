extends SceneTree
## Smuga pocisku i cień pod postacią w widoku 3D: strzelec stoi na stopniu, więc jego model jest niżej niż ciało 2D. Smuga wychodzi z widocznej
## lufy, po kilku metrach leci po torze symulacji, a kolega stojący obok na innej wysokości nic w niej nie zmienia. Zdalny gracz też ma cień,
## a na zboczu krok w tempie faktycznego ruchu.
## godot --headless --path prototype -s tools/test_shot_trace.gd      → ma wypisać PASS
const DT_FRAMES := 14
var _v: Node
var _px := 0.0
var _fail := 0
var _fire: Node2D = null                     ## strzał w najbliższym kroku fizyki
var _muzzle := Vector2.ZERO

class Step extends Node:
	var cb: Callable
	func _physics_process(_d: float) -> void:
		cb.call()

func _initialize() -> void:
	_run.call_deferred()

func _check(label: String, ok: bool) -> void:
	print("[SHOT-TRACE] %s  %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_fail += 1

func _player(id: int, at: Vector2, remote: bool) -> Node2D:
	var p: Node2D = load("res://scenes/player.tscn").instantiate()
	p.name = str(id)
	p.set("player_id", id)
	p.set_multiplayer_authority(1)
	current_scene.add_child(p)
	p.global_position = at
	if p.get("c3d") == null:                                       # headless: widok 3D postaci budowany ręcznie
		var c: Node2D = load("res://scripts/char3d.gd").new()
		c.set("clips_on", true)
		p.set("c3d", c)
		p.add_child(c)
		c.call("setup", "male_scav")
		c.call("_set_on_screen", true)
	if remote:
		p.set("_is_remote", true)
		p.set_physics_process(false)
	return p

func _physics() -> void:
	if _fire == null:
		return
	var w: GDScript = load("res://scripts/weapons.gd")
	var d: RefCounted = w.def(w.M83)
	var gun: Node = _fire.get("weapons")
	_muzzle = gun.call("muzzle_pos", Vector2.RIGHT, d)
	gun.call("_spawn_projectiles", d, _muzzle, Vector2.RIGHT, 1, 0.0, 1, false)
	_fire = null

func _run() -> void:
	Engine.max_physics_steps_per_frame = 1                         # przy obciążonym procesorze klatka nie przeskakuje kilku kroków lotu pocisku
	await process_frame
	var sc := Node2D.new()
	root.add_child(sc)
	current_scene = sc
	var level3d: GDScript = load("res://scripts/level3d.gd")
	_px = (level3d.px_to_m(Vector2.RIGHT) as Vector3).x
	_v = load("res://scripts/view3d.gd").new()
	var world := Node3D.new()
	root.add_child(world)
	_v.set("_world", world)
	_v.set_process(false)
	_v.set_physics_process(false)
	root.add_child(_v)
	var ground := StaticBody2D.new()
	ground.collision_layer = 1
	var cs := CollisionShape2D.new()
	var sh := ConcavePolygonShape2D.new()
	sh.segments = PackedVector2Array([Vector2(-900, 0), Vector2(0, 0), Vector2(0, 0), Vector2(0, 8), Vector2(0, 8), Vector2(900, 8)])      # stopień 8 px w dół
	cs.shape = sh
	ground.add_child(cs)
	sc.add_child(ground)
	var step := Step.new()
	step.cb = _physics
	sc.add_child(step)
	# [opis, x strzelca, x kolegi (NAN = sam)]: przy x = 3 model stoi stopień niżej, przy x = −5 na wysokości ciała
	for q in [["strzelec na stopniu", 3.0, NAN], ["kolega 8 px przed strzelcem, stopień niżej", -5.0, 3.0]]:
		var a := _player(1, Vector2(q[1], -0.5), false)
		var b: Node2D = null
		if not is_nan(float(q[2])):
			b = _player(2, Vector2(q[2], 0.0), true)
		for i in 150:
			await process_frame
		a.set("aim_dir", Vector2.RIGHT)
		var rigs := {a: {"wade": 0.0}}
		if b != null:
			rigs[b] = {"wade": 0.0}
		_v.set("_rigs", rigs)
		var low := float(a.get("c3d").ground_m)
		_fire = a
		var tail := -1.0
		var head := -1.0
		for i in DT_FRAMES:
			await process_frame
			_v.call("_sync_projectiles")
			for n: Node2D in get_nodes_in_group("projectiles"):
				var pr: Array = (_v.get("_proj") as Dictionary).get(n.get_instance_id(), [])
				if pr.is_empty() or not (pr[1] as Node3D).has_meta("trace"):
					continue
				var core: Node3D = ((pr[1] as Node3D).get_meta("trace") as Array)[1]
				var at: Vector2 = n.call("vis_pos")
				var flown := (at.x - _muzzle.x) * _px
				var from := flown - float(n.call("tracer_len_at", at)) * _px
				var half := core.transform.basis.x * 0.5
				var ends := [core.position - half, core.position + half]
				ends.sort_custom(func(u: Vector3, w: Vector3) -> bool: return u.x < w.x)
				var bore := (level3d.px_to_m(_muzzle) as Vector3).y
				if flown > 0.5 and from < 0.05:
					tail = maxf(tail, absf((ends[0] as Vector3).y - bore - low))
				if flown > 6.0:
					head = maxf(head, absf((ends[1] as Vector3).y - (level3d.px_to_m(at) as Vector3).y))
		_check("%s: model %.2f m od ciała, smuga zaczyna się %.3f m od widocznej lufy (≤ 0,05)" % [q[0], low, tail], tail >= 0.0 and tail <= 0.05)
		_check("%s: po 6 m czoło smugi %.3f m od toru (≤ 0,05)" % [q[0], head], head >= 0.0 and head <= 0.05)
		if b == null:
			_check("strzelec na stopniu: model stoi niżej niż ciało (%.2f m)" % low, low < -0.4)
		for n in get_nodes_in_group("projectiles"):
			n.free()
		_v.call("_sync_projectiles")
		_v.set("_rigs", {})
		a.free()
		if b != null:
			b.free()
		await process_frame
	var far := _player(3, Vector2(-60, 0), true)
	var rig := {"wade": 0.0}
	var actor := Node3D.new()
	world.add_child(actor)
	for i in 30:
		_v.call("_actor_contact", rig, far, actor)
	var on := float(((rig["contact"] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("strength"))
	far.set("velocity", Vector2(0, -200))
	for i in 30:
		_v.call("_actor_contact", rig, far, actor)
	var off := float(((rig["contact"] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("strength"))
	_check("zdalny gracz: cień pod stopami na ziemi %.2f, w locie %.2f" % [on, off], on > 0.3 and off < 0.01)
	# zbocze 40°: gracz podaje modelowi, ile prędkości zostaje pod górę (player.gd `_ground_normal` → `uphill_k`), także zdalny
	var hill := StaticBody2D.new()
	hill.collision_layer = 1
	var hs := CollisionShape2D.new()
	var hp := ConcavePolygonShape2D.new()
	hp.segments = PackedVector2Array([Vector2(2000, 0), Vector2(2300, -252)])
	hs.shape = hp
	hill.add_child(hs)
	sc.add_child(hill)
	far.global_position = Vector2(2100, -84)
	var k := {}
	for vx: float in [95.0, -95.0]:
		for i in 4:
			far.set("velocity", Vector2(vx, 0))
			await physics_frame
			await process_frame
		k[vx] = float(far.get("c3d").uphill_k)
	_check("zdalny gracz na skosie 40°: krok pod górę %.2f, w dół %.2f" % [k[95.0], k[-95.0]], absf(k[95.0] - 0.586) < 0.02 and k[-95.0] == 1.0)
	print("[SHOT-TRACE] %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	quit(0 if _fail == 0 else 1)
