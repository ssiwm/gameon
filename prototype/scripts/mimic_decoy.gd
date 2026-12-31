extends Node2D
## Udawany gracz (raport Mimik-AAA etap 2): Mimik przed demaskacją rysuje się tym samym modelem co gracze (`Char3D`), w stroju, twarzy,
## dodatkach i z bronią kolegi, którego imię nosi, i tak samo jak oni w warstwie aktorów (view3d.gd `_sync_rigs`): to samo światło, cień,
## brodzenie i deszcz. Różnią go tylko sygnały z GDD: broń lufą w dół, brak serduszek, brak oddechu, a w snopie odwrócona głowa, połysk
## oczu i ciężki oddech; leżący drga przy echu krzyku. Wrogiem staje się dopiero po demaskacji: `Enemy3D` przejmuje jego pozę, strój
## i oporządzenie (`take_over`).
##
## Pola niżej to te, których `_sync_rigs` i jego pomocnicy szukają u gracza.

const Layers := preload("res://scripts/layers.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Corpse3D := preload("res://scripts/corpse3d.gd")
const Lights := preload("res://scripts/lights.gd")
const Player := preload("res://scripts/player.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const ModelData := preload("res://scripts/model_data.gd")

const AIM_DOWN := 55.0          ## °: lufa pod poziomem — żaden gracz tak nie stoi z bronią (GDD §7.1)
const LIT_BREATH := 2.4         ## oddech w snopie względem gracza w spoczynku
const FALL_STEPS := 150         ## kroków po 1/60 s, w których powalony dochodzi do leżenia, zanim go widać
const FALL_PER_FRAME := 5       ## najwyżej tyle z nich na klatkę (krok ragdolla to ok. 1 ms); pod planszą mapy wszystkie naraz
const AURA_OUT := 0.3           ## s gaśnięcia światła pod nogami po demaskacji
const DRESS_EVERY := 0.5        ## s między porównaniami stroju z kolegą
const SOLID := Layers.WALL | Layers.OBJECT    ## warstwy, na których stoi gracz (scenes/player.tscn collision_mask) bez kładek
const LONER := "male_scav"      ## wygląd, gdy nie ma kolegi do udawania (gra solo)
const KEEP_PX := 300.0          ## px: bliżej lokalnego gracza strój się nie zmienia (jak enemy_mimic.gd DOWNED_CLEAR_PX)
## Cosinus kąta oko–kamera u stojącego (u wroga enemy3d.gd GLINT_FACE): połysk zapala się, gdy oko zejdzie z brzegu głowy, i gaśnie, zanim na
## niego wróci. Z niższym progiem w połowie obrotu wystawał za nos.
const GLINT_FACE := Vector2(0.63, 0.78)

var c3d: Node2D
var velocity := Vector2.ZERO
var dead := false               ## leży jako powalony
var is_bot := true              ## nigdy lokalny gracz (kamera, oględziny, strzelnica)
var player_id := -999
var display_id := 1
var hp := 1
var weapons = null
var view = null
var src: Node2D                 ## Mimik
var settled := 0                ## kroki upadku policzone
var glints: Array = []
var _grounded := true
var _lit := 0.0
var _lit_s := 0.0
var _lit_t := 0.0               ## s od chwili, gdy snop na niego padł (enemy3d.gd `light_turn`)
var _lit_back := false          ## światło zza pleców
var _breath := 0.0
var _breath_t := 0.0
var aura: Lights.GameLight      ## to samo światło pod nogami co u gracza (player.gd `_aura`)
var _pick := -1                 ## wybór kolegi, w którego jest ubrany (enemy_mimic.gd `mate_id`)
var _dress_t := 0.0
var _probe_q := PhysicsRayQueryParameters2D.create(Vector2.ZERO, Vector2.ZERO)

func max_hp() -> int:
	return hp

func deck_dx(_car: Node) -> float:
	return NAN

## Widoczna pozycja, jak u gracza. `step` stawia go co klatkę obrazu już między krokami fizyki, więc nie wolno wygładzać jej drugi raz.
func view_pos() -> Vector2:
	return global_position

func _anim_grounded() -> bool:
	return _grounded

func setup(mimic: Node2D, lie: bool, mate: Node, pick: int) -> bool:
	src = mimic
	dead = lie
	name = "Decoy_" + String(mimic.name)
	global_position = mimic.global_position
	c3d = Char3D.new()
	c3d.visible = false                                        # rysuje go widok 3D
	c3d.own_picture = false
	c3d.life_seed = hash(String(mimic.name)) & 0x7fffffff
	add_child(c3d)
	var o: Node2D = _char_of(mate)
	if not c3d.setup(String(o._char_name) if o != null else LONER):
		return false
	dress(mate)
	_pick = pick if o != null or mate == null else -1
	aura = Lights.make_light(Lights.radial(), Lights.BASE_M, Player.AURA_COL, Lights.AURA_ENERGY, true)
	aura.position = Player.AURA_AT
	aura.set_meta("aura", true)
	aura.enabled = not lie                                    # powalony gracz nie świeci
	add_child(aura)
	return true

static var _warmed := {}         ## wygląd → scena modelu; zostaje w pamięci do końca gry, także bez żywego Mimika

## Pod planszą mapy z Mimikiem: przebrania, które może przybrać (kolegów z drużyny i `LONER`), po jednym na klatkę. W co-opie
## przybiera je też w środku misji (ktoś dołączył albo wyszedł), a pierwszy model nowego wyglądu (pomiary dłoni i twarzy, klipy, otoczka
## skóry, miejsca oczu) zatrzymywał wtedy obraz na ok. 0,25 s. `view` — węzeł w drzewie na czas budowy. True: model powstał w tej klatce.
static func warm(view: Node) -> bool:
	if not Char3D.available():
		return false
	var looks := {LONER: null}                             # wygląd → model kolegi, który go nosi
	for p in view.get_tree().get_nodes_in_group("players"):
		var o := _char_of(p)
		if o != null and not p.is_queued_for_deletion() and (p.is_bot or not p.is_multiplayer_authority()):
			looks[String(o._char_name)] = o
	for look: String in looks:
		if _warmed.has(look):
			continue
		if not ModelData.is_ready(Char3D.look_path(look), "player"):
			return true
		var c := Char3D.new()
		c.visible = false
		c.own_picture = false
		view.add_child(c)
		_warmed[look] = null
		if c.setup(look):
			c.dress_like(looks[look])
			c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT.rotated(deg_to_rad(AIM_DOWN)))      # pierwsza poza mierzy mundur i plecak
			c.prepare_rag_hull()
			_eyes_of(c)
			_warmed[look] = load((c._char_node as Node).scene_file_path)
		c.queue_free()
		return true
	return false

## Miejsca połysku oczu na twarzy modelu (raz na wygląd).
static func _eyes_of(c: Node2D) -> Array:
	var head: int = c._b["Head"]
	var key := "decoy:" + String(c._char_name)
	return Enemy3D.glint_points(c._char_node, Enemy3D.human_eyes(c._char_node, c._sk, head, key), c._sk.get_bone_global_rest(head).origin, key)

static func _char_of(mate: Node) -> Node2D:
	var c = mate.get("c3d") if mate != null and is_instance_valid(mate) else null
	return c if c != null and is_instance_valid(c) and c.ready_ok else null

func dress(mate: Node) -> void:
	display_id = int(mate.get("display_id")) if mate != null and is_instance_valid(mate) else 1
	c3d.dress_like(_char_of(mate))
	if dead:
		c3d.set_damage(1.0, float(display_id) * 3.7)          # jak prawdziwy powalony (player.gd `_update_damage`)
	if glints.is_empty() or not is_instance_valid(glints[0]) or (glints[0] as Node).get_parent() != c3d._sk:
		glints.clear()
		for sd in [-1.0, 1.0]:
			var g := Enemy3D.make_glint(sd)
			g.visible = false
			if not dead:
				(g.material_override as ShaderMaterial).set_shader_parameter("facing", GLINT_FACE)
			c3d._sk.add_child(g)
			glints.append(g)

## Leży już tak, jak będzie leżał (stojący jest gotowy od razu).
func ready_to_show() -> bool:
	return not dead or settled >= FALL_STEPS

## Klatka przebrania. `vi` — `view_info` Mimika, `rigged` — model stoi już w świecie widoku, `near` — może być w kadrze, `far_px` — odległość
## lokalnego gracza.
func step(vi: Dictionary, delta: float, rigged: bool, near: bool, far_px: float, burst := false) -> void:
	global_position = SmoothPos.of(src)
	aura.energy = Lights.AURA_ENERGY * Lights.flicker_mult()
	# strój idzie za imieniem (`mate_id`), więc zmieniają się razem. Kolega, który wyszedł z gry, nie zabiera go: przebranie zostaje
	_grounded = bool(vi.get("grounded", true))
	var mate = vi.get("mate")
	var ready := _char_of(mate) != null
	var pick := int(vi.get("mate_id", 0))
	_dress_t -= delta
	if pick != _pick and (ready or mate == null) or far_px > KEEP_PX and _dress_t <= 0.0 and ready:
		_dress_t = DRESS_EVERY
		_pick = pick
		dress(mate)
	if not near and ready_to_show():
		return
	var side := 1.0
	if dead:
		side = -1.0 if float(src.get("_facing")) < 0.0 else 1.0
	else:
		var body := src.get_node_or_null("Body") as AnimatedSprite2D
		side = -1.0 if body != null and body.flip_h else 1.0
	var lit_to := float(vi.get("lit", 0.0))
	_lit = move_toward(_lit, lit_to, delta / (0.3 if lit_to > _lit else 0.6))
	_lit_t = _lit_t + delta if _lit > 0.0 else 0.0
	_lit_back = float(vi.get("lit_dx", 0.0)) * side < 0.0
	if dead:
		_step_down(vi, delta, rigged, side, FALL_STEPS if burst else FALL_PER_FRAME)
	else:
		c3d.chest_k = LIT_BREATH * _lit
		var a := deg_to_rad(AIM_DOWN)
		c3d.terrain(global_position.y, _ground)
		c3d.update(delta, "idle", side, Vector2(side * cos(a), sin(a)))
		_avert(_lit)
	_place_glints()

## Grunt pod stopą (px nad stopami ciała): te same zasięgi co player.gd `_foot_probe`, a kładka dopiero od wysokości stóp, więc ta nad głową
## nie podnosi stopy.
func _ground(dx: float) -> float:
	var solid := _ray(dx, Player.FOOT_PROBE_UP, SOLID)
	var deck := _ray(dx, 1.0, Layers.PLATFORM)
	return deck if is_nan(solid) or deck > solid else solid

func _ray(dx: float, up: float, mask: int) -> float:
	_probe_q.from = global_position + Vector2(dx, -up)
	_probe_q.to = global_position + Vector2(dx, Player.FOOT_PROBE_DOWN)
	_probe_q.collision_mask = mask
	var h := src.get_world_2d().direct_space_state.intersect_ray(_probe_q)
	return NAN if h.is_empty() else global_position.y - (h["position"] as Vector2).y

## Demaskacja: światło pod nogami zostaje przy Mimiku i gaśnie, zamiast zniknąć w jednej klatce.
func hand_aura() -> void:
	if not aura.enabled:
		return
	aura.reparent(src)
	var tw := aura.create_tween()
	tw.tween_property(aura, "energy", 0.0, AURA_OUT)
	tw.tween_callback(aura.queue_free)
	aura = null

func _step_down(vi: Dictionary, delta: float, rigged: bool, side: float, steps: int) -> void:
	c3d.terrain(global_position.y, Callable())
	if not rigged:                                            # ragdoll liczy się w układzie aktora, więc upadek dopiero w świecie widoku
		c3d.update(delta, "idle", side, Vector2(side, 0.0))
		return
	if settled < FALL_STEPS:
		for i in steps:
			c3d.update(1.0 / 60.0, "down", side, Vector2(side, 0.0))
		settled += steps
		return
	c3d.update(delta, "down", side, Vector2(side, 0.0))
	_lit_s = _lit_s + delta if _lit > 0.5 else 0.0
	var on := _lit_s >= Corpse3D.BREATH_AFTER
	_breath = move_toward(_breath, 1.0 if on else 0.0, delta / (0.5 if on else 1.5))
	_breath_t += delta
	var echo := float(vi.get("echo", 0.0))
	if _breath <= 0.001 and echo <= 0.001:
		return
	var b: Dictionary = c3d._b
	var lr: Vector3 = (c3d._gp(b["RightArm"]).origin - c3d._gp(b["LeftArm"]).origin).normalized()
	c3d._rot_world(b["Spine2"], lr, deg_to_rad(Corpse3D.BREATH_DEG) * _breath * (0.5 - 0.5 * cos(_breath_t * TAU * Corpse3D.BREATH_HZ)))
	if echo > 0.001:
		var jerk := Corpse3D.echo_jerk(echo)
		var axis: Vector3 = (c3d._gp(b["Head"]).origin - c3d._gp(b["Hips"]).origin).normalized()
		c3d._rot_world(b["Spine2"], lr, deg_to_rad(Corpse3D.ECHO_DEG) * jerk)
		c3d._rot_world(b["Head"], axis, deg_to_rad(Corpse3D.ECHO_HEAD_DEG) * jerk)
	c3d._pose_accessories()

## „Kolega” zerka w snop, błyska oczami i odwraca twarz: od kamery i w dół (MIMIC_PLAN.md M2, jak enemy3d.gd `_avert`).
func _avert(w: float) -> void:
	if w < 0.001:
		return
	var yaw := Basis(Vector3.UP, float(c3d.model_yaw))
	var f := yaw * Vector3.RIGHT
	f = Vector3(f.x, 0.0, f.z).normalized()
	var head: int = c3d._b["Head"]
	var face: Vector3 = yaw * (c3d._gp(head).basis * (c3d._sk.get_bone_global_rest(head).basis.inverse() * Vector3.RIGHT))
	var turn := Enemy3D.light_turn(_lit_t, _lit_back, f, face.normalized())
	if turn.get_angle() < 0.0001:
		return
	var axis := (yaw.inverse() * turn.get_axis()).normalized()
	c3d._rot_world(c3d._b["Neck"], axis, turn.get_angle() * w * 0.4)
	c3d._rot_world(head, axis, turn.get_angle() * w * 0.6)
	c3d._pose_accessories()
	c3d._sync_skin_space()

func _place_glints() -> void:
	var head: int = c3d._b["Head"]
	var rest: Transform3D = c3d._sk.get_bone_global_rest(head)
	var eyes := _eyes_of(c3d)
	for g: MeshInstance3D in glints:
		if not is_instance_valid(g):
			continue
		g.visible = _lit > 0.02 and eyes.size() == 2
		if g.visible:
			Enemy3D.put_glint(g, c3d._gp(head) * rest.affine_inverse(), rest.origin + (eyes[1 if float(g.get_meta("side")) > 0.0 else 0] as Vector3))
			(g.material_override as ShaderMaterial).set_shader_parameter("col", Color(Enemy3D.SHINE, _lit * Enemy3D.light_flash(_lit_t)))
