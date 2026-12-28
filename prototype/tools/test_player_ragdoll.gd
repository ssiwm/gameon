extends SceneTree
## godot --headless --path prototype -s tools/test_player_ragdoll.gd [-- --verbose]
## Ragdoll powalonego gracza (PLAYER_RAGDOLL_PLAN.md G1–G5, char3d.gd `_rag_start` / `_rag_apply`, enemy_ragdoll.gd). Model wisi pod
## aktorem jak w view3d.gd (`Actor_*`: pozycja stóp, obrót `model_yaw`). Sprawdza:
##  (1) równy grunt: ragdoll powstaje z pozy klipu, biodra i każdy staw blisko końca klipu (Mimik „downed” leży w czystym klipie), skóra
##      nad gruntem, kości na cząstkach, ciało usypia; (2) wejście w upadek bez skoku kości większego niż przy samym klipie;
##  (3) kierunek: trafiony od tyłu obraca się ku źródłu, z przodu — nie; głowa po stronie przeciwnej do źródła; (4) ściana 0,6 m za
##  plecami: skóra przed licem (sam klip wchodzi w mur); (5) uskok za plecami — pada na podporę; wąski słup — uwięź przy ciele 2D;
##  (6) zwłoki wroga pod plecami: styk z ciałem, wyżej niż na gruncie, bez wnikania kul; (7) trafienie leżącego budzi ciało i pcha je
##  z dala od źródła; (8) wstawanie, porwanie przez Żercę (wyjście i powrót leżącego ragdolla) i wymiana modelu bez skoku kości, a strój
##  złożony wcześniej (`prepare_look`) leży jak złożony na miejscu i na własnej otoczce skóry;
##  (9) koszt klatki w upadku i uśpionego ciała ponad sam klip, pierwsza klatka upadku bez budowy otoczki skóry (`prepare_rag_hull`); (10) sam klip: ręce przechodzą z chwytu broni do klipu i z powrotem bez skoku (G3);
##  (11) wymach nogi przy lądowaniu na plecach (tłumienie nóg, char3d.gd RAG_LEG_ZETA): stopa nie wyżej i nie dłużej w górze niż w klipie.
##  (12) kolana ragdolla jak zawiasy we wszystkich scenach (enemy_ragdoll.gd `_solve_knees`, char3d.gd `_align_knees`): bez przeprostu,
##       bez wygięcia w bok i skrętu kolana, stopa skręcona względem goleni najwyżej ANKLE_TWIST + RAG_ANKLE_SLACK (tools/test_knee_hinge.gd).
## Otoczka skóry jest tu bez plecaka i sakw (`bare_hull`), inaczej niż w grze.
const Char3D := preload("res://scripts/char3d.gd")
const Enemy := preload("res://scripts/enemy3d.gd")
const Ragdoll := preload("res://scripts/enemy_ragdoll.gd")
const Knee := preload("res://tools/test_knee_hinge.gd")
const SkinHull := preload("res://scripts/skin_hull.gd")
const DT := 1.0 / 60.0
const PX := 1.8 / 22.0
const TILE_M := 16.0 * PX
const TRACK := ["Hips", "Spine2", "Neck", "Head", "LeftHand", "RightHand", "LeftForeArm", "RightForeArm", "LeftLeg", "RightLeg", "LeftFoot", "RightFoot"]
const FLAT_HIPS := 0.18          ## m: biodra ragdolla na równym gruncie najdalej tyle od końca klipu; sam dobór próbek otoczki skóry
                                 ## (co 1., 2., 3. albo 5. wierzchołek tej samej siatki) przesuwa je o 4 cm: male_scav 0,12–0,16 m
const FLAT_JOINT := 0.25         ## m: każdy staw
const SKIN_TOL := 0.02           ## m: skóra najwyżej tyle pod gruntem
const BONE_TOL := 0.02           ## m: kość od cząstki
const JUMP_TOL := 0.03           ## m na klatkę ponad skok samego klipu
const ARM_JUMP := 0.16           ## m na klatkę: sam klip przy upadku i wstawaniu (ręce z chwytu broni do klipu skakały o 0,45 i 0,9 m)
const WALL_FACE := 0.6           ## m: lico ściany za plecami
const WALL_TOL := 0.10           ## m: skóra najwyżej tyle za licem
const TETHER_TOL := 0.05
const PILE_TOL := 0.035
const LEG_UP_Y := 0.4            ## m: stopa wyżej niż tyle nad gruntem — noga w górze (klip pada na plecy i wybija nogę na ok. 0,68 m)
const LEG_PEAK_TOL := 0.08       ## m: szczyt stopy ragdolla najwyżej tyle ponad szczyt klipu (bez tłumienia nóg 0,88 przy 0,68 m)
const LEG_UP_TOL := 0.25         ## s: noga w górze najwyżej tyle dłużej niż w klipie (z tłumieniem ok. 0,2 s — tułów kołysze się na łopatkach;
                                 ## bez tłumienia nóg ok. 0,36 s)
const GEAR := ["backpack", "gear", "canteen", "medbag", "pouch_L", "pouch_R"]     ## siatki pominięte w otoczce (`bare_hull`)
const COST_FALL := 3.0           ## ms na klatkę ponad sam klip: upadek (lokalnie ok. 1 ms; zapas na wolniejszy runner CI)
const COST_IDLE := 0.3           ## ms na klatkę ponad sam klip: uśpione ciało tylko powtarza ułożenie (lokalnie ok. 0,05 ms)
const COST_FIRST := 20.0         ## ms ponad sam klip: pierwsza klatka upadku z otoczką gotową od budowy aktora (lokalnie ok. 4 ms; z budową
                                 ## otoczki w tej klatce 40–55 ms, w oknie gry ok. 150 ms)
var failures := 0
var verbose := false
var _feet := PackedFloat32Array()    ## wysokość wyższej stopy nad gruntem w każdej klatce ostatniego `_run_anim`
var _first_ms := 0.0                 ## ms pierwszej klatki ostatniego `_run_anim`
var _knees := true                   ## `_run_anim` mierzy kolana leżącego (bez tego w pomiarach kosztu klatki)
var _knee_lo := INF                  ## ° najmniejsze zgięcie kolana w ragdollu (ujemne — przeprost)
var _knee_hi := Vector3.ZERO         ## ° największe: wygięcie w bok, skręt kolana, skręt stopy
var _knee_at := ["", "", "", ""]
var _scene := ""
static var _bare := {}               ## postać → próbki otoczki z `bare_hull`

func check(ok: bool, label: String) -> void:
	print("[PLAYER-RAG] %s  %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		failures += 1

func _initialize() -> void:
	verbose = "--verbose" in OS.get_cmdline_user_args()
	_run.call_deferred()

## Mapa testowa w płaszczyźnie gry: grunt w wierszach ≥ `low` (dolny grunt), pas gruntu układu (wiersze 0…low−1) w kolumnach
## `lo`…`hi`, lita ściana w kolumnach ≤ `wall_c` (wiersze −12…−1).
class Grid:
	var lo := -(1 << 20)
	var hi := 1 << 20
	var low := 6
	var wall_c := -(1 << 20)

	func shape(c: int, r: int) -> float:
		if r >= low:
			return 1.0
		if r >= 0:
			return 1.0 if c >= lo and c <= hi else 0.0
		if c <= wall_c and r >= -12:
			return 1.0
		return 0.0

class Rig:
	var c: Node2D
	var actor: Node3D

## Postać pod aktorem jak w view3d.gd `_make_rig`.
func _spawn(x: float, space: Ragdoll.Space, rag := true, look := "male_scav", life := -1) -> Rig:
	var r := Rig.new()
	r.c = Char3D.new()
	r.c.life_seed = life
	root.add_child(r.c)
	r.c.setup(look, "m83")
	r.c.ragdoll_on = rag
	r.c.rag_space = space
	r.actor = Node3D.new()
	root.add_child(r.actor)
	r.c._char_node.reparent(r.actor, false)
	r.actor.position = Vector3(x, 0.0, 0.0)
	bare_hull(r.c)
	for f in 30:
		_frame(r, "idle", 1.0)
	return r

## Otoczka samego ciała. W grze ma jeszcze plecak i sakwy (char3d.gd `_rag_hull_of`): powalony leży na plecaku, więc biodra kończą o 9–15 cm
## wyżej niż w klipie, w którym plecy leżą na ziemi. Progi tego testu mierzą odległość ragdolla od klipu, dlatego podstawia ciało bez ekwipunku.
## Tak samo test_corpses.gd: Mimik udający powalonego leży w pozie z klipu.
static func bare_hull(c: Char3D) -> void:
	var look: String = c._char_name
	if not _bare.has(look):
		var parts: Array = c._char_node.find_children("*", "MeshInstance3D").filter(func(mi: Node) -> bool: return not String(mi.name) in GEAR)
		_bare[look] = SkinHull.measure(c._char_node, c._sk, parts, 2)
	c._rag_hull = SkinHull.new(_bare[look])
	c._rag_hull_key = look

func _frame(r: Rig, anim: String, facing: float) -> void:
	r.c.update(DT, anim, facing, Vector2(facing, 0.0), 0.0)
	r.actor.basis = Basis(Vector3.UP, float(r.c.model_yaw))

func _free(r: Rig) -> void:
	r.actor.free()
	r.c.free()

func _bone(r: Rig, name: String) -> Vector3:
	var sk: Skeleton3D = r.c._sk
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("mixamorig_" + name)).origin

func _pose(r: Rig) -> Dictionary:
	var out := {}
	for n in TRACK:
		out[n] = _bone(r, n)
	return out

## Największy przeskok śledzonych kości między klatkami (m) w `frames` klatkach stanu `anim`.
func _run_anim(r: Rig, anim: String, frames: int, facing := 1.0) -> float:
	var worst := 0.0
	var last := _pose(r)
	_feet.resize(frames)
	for f in frames:
		var t0 := Time.get_ticks_usec()
		_frame(r, anim, facing)
		if f == 0:
			_first_ms = (Time.get_ticks_usec() - t0) / 1000.0
		var now := _pose(r)
		_feet[f] = maxf((now["LeftFoot"] as Vector3).y, (now["RightFoot"] as Vector3).y) - r.actor.position.y
		for n in TRACK:
			worst = maxf(worst, (now[n] as Vector3).distance_to(last[n]))
		last = now
		if _knees and r.c._rag != null:
			for side in ["Left", "Right"]:
				var v := Knee.knee_state(r.c, side)
				var tag := "%s %s" % [_scene, side]
				if v.x < _knee_lo:
					_knee_lo = v.x
					_knee_at[0] = tag
				for k in 3:
					var a := absf(v[k + 1])
					if a > _knee_hi[k]:
						_knee_hi[k] = a
						_knee_at[k + 1] = tag
	return worst

## Najniższy punkt otoczki skóry nad gruntem układu (m).
func _skin_low(r: Rig) -> float:
	var sk: Skeleton3D = r.c._sk
	var to: Transform3D = r.actor.global_transform.affine_inverse() * sk.global_transform
	return (r.c._rag_hull as SkinHull).lowest_in(sk, to, false)

var deepest_bone := ""

## Najgłębsze wejście skóry za lico `face` w stronę `dir` (świat, ponad gruntem).
func _skin_past(r: Rig, face: float, dir: float) -> float:
	var sk: Skeleton3D = r.c._sk
	var hull: SkinHull = r.c._rag_hull                # skóra bez ekwipunku i kopii przebiegu normalnych (`bare_hull`)
	var deepest := -INF
	var poses := {}
	var owners := SkinHull.owner_map(sk)
	for sample in hull.samples:
		var p: Vector3 = sk.global_transform * SkinHull.point(sample, sk, poses)
		if p.y > 0.02 and (p.x - face) * dir > deepest:
			deepest = (p.x - face) * dir
			deepest_bone = String(sk.get_bone_name(SkinHull.main_of(sample, owners)))
	return deepest

## Środek cząstek tułowia ragdolla (świat) i środek tułowia klipu (te same stawy w pozie animowanej).
func _torso(r: Rig) -> Vector3:
	var rag: Ragdoll = r.c._rag
	var c := Vector3.ZERO
	for i in rag.rigid:
		c += rag.world_pos[i] / rag.rigid.size()
	return c

func _run() -> void:
	await process_frame
	for scene in ["_flat", "_direction", "_wall", "_ledge", "_corpse", "_transitions", "_dressed_down"]:
		_scene = scene.trim_prefix("_")
		call(scene)
	check(_knee_lo >= Knee.FLEX_MIN, "kolana ragdolla bez przeprostu: zgięcie od %.1f° (%s)" % [_knee_lo, _knee_at[0]])
	check(_knee_hi.x <= Knee.SIDE_MAX, "kolana ragdolla bez wygięcia w bok: %.1f° (%s)" % [_knee_hi.x, _knee_at[1]])
	check(_knee_hi.y <= Knee.TWIST_MAX, "kolana ragdolla bez skrętu: %.1f° (%s)" % [_knee_hi.y, _knee_at[2]])
	var ankle_max := Char3D.ANKLE_TWIST + Char3D.RAG_ANKLE_SLACK + Knee.ANKLE_SLACK
	check(_knee_hi.z <= ankle_max, "stopy ragdolla przy goleni: skręt %.1f° (%s)" % [_knee_hi.z, _knee_at[3]])
	print("[PLAYER-RAG] %s (%d błędów)" % ["PASS" if failures == 0 else "FAIL", failures])
	quit(1 if failures > 0 else 0)

## (1), (2), (9): równy grunt bez kafli, porównanie z samym klipem.
func _flat() -> void:
	_knees = false                        # pomiar kosztu klatki: bez pomiaru kolan
	var clip := _spawn(0.0, null, false)
	var t0 := Time.get_ticks_usec()
	var clip_jump := _run_anim(clip, "down", 150)
	var clip_fall_ms := (Time.get_ticks_usec() - t0) / 1000.0 / 150.0
	var clip_first_ms := _first_ms
	var clip_leg := _leg_kick(_feet)
	var end := _pose(clip)
	_run_anim(clip, "down", 90)
	var clip_idle_ms := _idle_cost(clip)
	_free(clip)
	check(clip_jump <= ARM_JUMP, "upadek: ręce bez skoku przy chowaniu broni (%.3f m)" % clip_jump)
	var r := _spawn(0.0, null)
	r.c._rag_hull = null
	t0 = Time.get_ticks_usec()
	r.c.prepare_rag_hull()                # jak view3d.gd `_make_rig`: otoczka skóry przy budowie aktora, nie w klatce upadku
	var prep_ms := (Time.get_ticks_usec() - t0) / 1000.0
	bare_hull(r.c)
	var hull: SkinHull = r.c._rag_hull
	t0 = Time.get_ticks_usec()
	var jump := _run_anim(r, "down", 150)
	var fall_ms := (Time.get_ticks_usec() - t0) / 1000.0 / 150.0
	check(hull != null and r.c._rag_hull == hull, "otoczka skóry gotowa przed upadkiem (%.1f ms przy budowie aktora), upadek jej nie buduje" % prep_ms)
	check(_first_ms - clip_first_ms <= COST_FIRST, "pierwsza klatka upadku: +%.2f ms ponad sam klip (%.2f / %.2f)" % [_first_ms - clip_first_ms, _first_ms, clip_first_ms])
	_knees = true
	var leg := _leg_kick(_feet)
	check(leg.x <= clip_leg.x + LEG_PEAK_TOL, "wymach nogi przy lądowaniu: stopa %.2f m (klip %.2f)" % [leg.x, clip_leg.x])
	check(leg.y <= clip_leg.y + LEG_UP_TOL, "noga w górze %.2f s (klip %.2f)" % [leg.y, clip_leg.y])
	var rag: Ragdoll = r.c._rag
	check(rag != null and rag.valid(), "ragdoll z pozy klipu")
	if rag == null:
		_free(r)
		return
	check(jump <= clip_jump + JUMP_TOL, "wejście bez skoku kości: %.3f m (klip %.3f)" % [jump, clip_jump])
	_run_anim(r, "down", 90)
	var now := _pose(r)
	var worst := 0.0
	var worst_n := ""
	for n in TRACK:
		var d: float = (now[n] as Vector3).distance_to(end[n])
		if d > worst:
			worst = d
			worst_n = n
	var hips: float = (now["Hips"] as Vector3).distance_to(end["Hips"])
	check(hips <= FLAT_HIPS, "biodra przy końcu klipu: %.3f m" % hips)
	check(worst <= FLAT_JOINT, "stawy przy końcu klipu: %.3f m (%s)" % [worst, worst_n])
	var low := _skin_low(r)
	check(low >= -SKIN_TOL, "skóra nad gruntem: %.3f m" % low)
	var off := 0.0
	var sk: Skeleton3D = r.c._sk
	var to: Transform3D = r.actor.global_transform.affine_inverse() * sk.global_transform
	for i in rag.bones.size():
		off = maxf(off, rag.pos[i].distance_to(to * sk.get_bone_global_pose(rag.bones[i]).origin))
	check(off <= BONE_TOL, "kości na cząstkach: %.3f m" % off)
	check(rag.asleep, "ciało usypia")
	var idle_ms := _idle_cost(r)
	check(fall_ms - clip_fall_ms <= COST_FALL, "koszt upadku: +%.2f ms/klatkę ponad sam klip (%.2f / %.2f)" % [fall_ms - clip_fall_ms, fall_ms, clip_fall_ms])
	check(idle_ms - clip_idle_ms <= COST_IDLE, "koszt uśpionego: +%.2f ms/klatkę ponad sam klip (%.2f / %.2f)" % [idle_ms - clip_idle_ms, idle_ms, clip_idle_ms])
	_free(r)

## Wymach nogi z `_feet`: [najwyższa stopa po pierwszych 20 klatkach (m), czas ze stopą powyżej LEG_UP_Y (s)].
func _leg_kick(feet: PackedFloat32Array) -> Vector2:
	var out := Vector2.ZERO
	for f in range(20, feet.size()):
		out.x = maxf(out.x, feet[f])
		if feet[f] > LEG_UP_Y:
			out.y += DT
	return out

## ms na klatkę leżącego: najmniejsza średnia z trzech serii po 60 klatek (pojedyncza seria to ok. 10 ms i łapie szum systemu).
func _idle_cost(r: Rig) -> float:
	var best := INF
	var knees := _knees
	_knees = false
	for k in 3:
		var t0 := Time.get_ticks_usec()
		_run_anim(r, "down", 60)
		best = minf(best, (Time.get_ticks_usec() - t0) / 1000.0 / 60.0)
	_knees = knees
	return best

## (3): strona trafienia. Postać patrzy w prawo (+x); klip pada na plecy.
func _direction() -> void:
	for from_side in [1.0, -1.0]:
		var r := _spawn(0.0, null)
		if from_side > 0.0:
			r.c.hit(from_side, "bullet")
		else:
			r.c.down_hit(from_side, "bullet")               # ścieżka gry: trafienie, które powaliło, przychodzi z `dead` (player.gd `_hit_down`)
		_run_anim(r, "down", 150)
		var yaw := float(r.c.model_yaw)
		var turned := absf(wrapf(yaw, -PI, PI)) > PI * 0.5
		var head := _bone(r, "Head").x
		if verbose:
			print("  hit %+.0f: yaw %.2f, head x %.2f" % [from_side, yaw, head])
		check(turned == (from_side < 0.0), "trafiony %s: %s" % ["z przodu" if from_side > 0.0 else "od tyłu", "obrót ku źródłu" if from_side < 0.0 else "bez obrotu"])
		check(head * from_side < -0.5, "głowa z dala od źródła (x %.2f)" % head)
		_free(r)

## (4): ściana za plecami. Lico w x = 0, postać WALL_FACE przed nim.
func _wall() -> void:
	var grid := Grid.new()
	grid.wall_c = -1
	var space := Ragdoll.Space.new()
	space.cells = Callable(grid, "shape")
	var deep := {}
	for rag in [false, true]:
		var r := _spawn(WALL_FACE, space, rag)
		_run_anim(r, "down", 240)

		deep[rag] = _skin_past(r, 0.0, -1.0)
		if verbose:
			print("  ściana (ragdoll %s): %.3f m, %s" % [rag, deep[rag], deepest_bone])
		if rag:
			check(int(r.c._rag.contacts["wall"]) > 0, "ściana: styk")
		_free(r)
	check(float(deep[false]) > 0.3, "ściana: sam klip wchodzi w mur (%.2f m)" % float(deep[false]))
	check(float(deep[true]) <= WALL_TOL, "ściana: skóra przed licem (%.3f m)" % float(deep[true]))

## (5): uskok za plecami — pada na podporę; wąski słup — uwięź.
func _ledge() -> void:
	var grid := Grid.new()
	grid.lo = 0                                       # grunt od x = 0 w prawo, za plecami (−x) przepaść
	var space := Ragdoll.Space.new()
	space.cells = Callable(grid, "shape")
	var r := _spawn(0.25, space)
	_run_anim(r, "down", 240)
	var turned := absf(wrapf(float(r.c.model_yaw), -PI, PI)) > PI * 0.5
	check(turned and _bone(r, "Head").x > 0.25, "uskok za plecami: pada na podporę (głowa x %.2f)" % _bone(r, "Head").x)
	_free(r)
	grid.lo = 0
	grid.hi = 0                                       # słup szerokości kafla (1,31 m): uskok z obu stron
	var clip := _spawn(TILE_M * 0.5, null, false)
	_run_anim(clip, "down", 150)
	var hips0 := _bone(clip, "Hips")
	_free(clip)
	r = _spawn(TILE_M * 0.5, space)
	_run_anim(r, "down", 300)
	var rag: Ragdoll = r.c._rag
	var anim := Vector3.ZERO
	var sk: Skeleton3D = r.c._sk
	var tc := _torso(r)
	var hips := _bone(r, "Hips")
	var d := Vector2(hips.x - hips0.x, hips.z - hips0.z).length()
	if verbose:
		print("  słup: tułów %s, biodra %s (klip %s), uskok %s" % [tc, hips, hips0, rag.edge])
	check(d <= Char3D.RAG_TETHER + FLAT_HIPS + TETHER_TOL, "wąski słup: ciało przy ciele 2D (biodra %.2f m od klipu)" % d)
	check(tc.y > -1.0, "wąski słup: tułów nie spada na dolny grunt (y %.2f)" % tc.y)
	_free(r)

## (6): zwłoki wroga pod plecami.
func _corpse() -> void:
	var probe := _corpse_at(0.0, null)
	var tx := _enemy_torso(probe).x
	probe.free()
	var r0 := _spawn(0.0, null)
	_run_anim(r0, "down", 150)
	var bare := _torso(r0)
	_free(r0)
	var space := Ragdoll.Space.new()
	var below := _corpse_at(bare.x - tx, space)
	var r := _spawn(0.0, space)
	_run_anim(r, "down", 240)
	var rag: Ragdoll = r.c._rag
	var lower: Ragdoll = below._ragdoll
	var overlap := 0.0
	var deep := ""
	for i in rag.world_pos.size():
		for j in lower.world_pos.size():
			var o := rag.radius[i] + lower.radius[j] - rag.world_pos[i].distance_to(lower.world_pos[j])
			if o > overlap:
				overlap = o
				deep = String(r.c._sk.get_bone_name(rag.bones[i])).trim_prefix("mixamorig_")
	var top := _torso(r)
	check(int(rag.contacts["body"]) > 0, "zwłoki pod plecami: styk")
	check(top.y > bare.y + 0.04, "zwłoki pod plecami: tułów wyżej (%.3f vs %.3f m)" % [top.y, bare.y])
	check(overlap <= PILE_TOL, "zwłoki pod plecami: kule bez wnikania (%.3f m, %s)" % [overlap, deep])
	_free(r)
	below.free()

func _corpse_at(x: float, space: Ragdoll.Space) -> Enemy:
	var e := Enemy.new()
	root.add_child(e)
	e.life_seed = 11
	e.setup("slepiec")
	e.position = Vector3(x, 0.0, 0.0)
	e.rag_space = space
	e.corpse_hold = 30.0
	for f in 12:
		e.pose(DT, "idle", false, Color.WHITE)
	e.die(1.0)
	for f in 240:
		e.pose(DT, "death", false, Color.WHITE)
		if e._death_rest:
			break
	return e

func _enemy_torso(e: Enemy) -> Vector3:
	var rag: Ragdoll = e._ragdoll
	var c := Vector3.ZERO
	for i in rag.rigid:
		c += rag.world_pos[i] / rag.rigid.size()
	return c

## (7), (8): trafienie leżącego, wstawanie, porwanie, wymiana modelu.
func _transitions() -> void:
	var clip := _spawn(0.0, null, false)
	_run_anim(clip, "down", 200)
	var clip_up := _run_anim(clip, "idle", 90)
	_free(clip)
	check(clip_up <= ARM_JUMP, "wstawanie: ręce bez skoku przy chwycie broni (%.3f m)" % clip_up)
	var r := _spawn(0.0, null)
	_run_anim(r, "down", 240)
	var rag: Ragdoll = r.c._rag
	var hips := _bone(r, "Hips")
	r.c.hit(1.0, "blast")
	check(not rag.asleep, "trafienie leżącego budzi ciało")
	_run_anim(r, "down", 60)
	var moved := _bone(r, "Hips").x - hips.x
	check(moved < 0.005, "trafienie leżącego: z dala od źródła (%.3f m)" % moved)
	# porwanie przez Żercę: ragdoll ustępuje pozie ciągniętego, potem wraca z pozy leżącej
	r.c.drag_lift = 1.0
	var drag_jump := _run_anim(r, "down", 40)
	check(r.c._rag == null, "porwanie: ragdoll wygaszony")
	r.c.drag_lift = 0.0
	drag_jump = maxf(drag_jump, _run_anim(r, "down", 60))
	var back: Ragdoll = r.c._rag
	check(back != null and back != rag and back.impulse == Vector3.ZERO and float(r.c._rag_t) >= Char3D.RAG_CONTACT + Char3D.RAG_RELAX, "po porwaniu: ragdoll leżącego od nowa")
	check(drag_jump <= 0.06, "porwanie: bez skoku kości (%.3f m)" % drag_jump)
	# wymiana modelu w trakcie leżenia
	r.c.set_look("female_scav")
	bare_hull(r.c)
	var look_jump := _run_anim(r, "down", 30)
	check(r.c._rag != null and r.c._rag != back and r.c._rag._soft == null, "wymiana modelu: nowy ragdoll")
	if verbose:
		print("  wymiana modelu: przeskok %.3f m" % look_jump)
	# wstawanie po podniesieniu
	_run_anim(r, "down", 60)
	var up_jump := _run_anim(r, "idle", 90)
	check(r.c._rag == null, "wstawanie: ragdoll wygaszony")
	check(up_jump <= clip_up + JUMP_TOL, "wstawanie bez skoku kości: %.3f m (klip %.3f)" % [up_jump, clip_up])
	_free(r)

## (8): powalony w stroju złożonym wcześniej, po kroku (look_prep.gd `dress`), leży co do bitu tak jak w stroju złożonym na miejscu.
func _dressed_down() -> void:
	var lies: Array = []
	for early in [false, true]:
		var r := _spawn(0.0, null, true, "male_scav", 7)
		_run_anim(r, "down", 20)
		var steps := 0
		while early and steps < 20 and not r.c.prepare_look("female_medic", 1, 1):
			steps += 1
			if r.c.next_model() != null and r.c.next_model().get_parent() != r.actor:       # jak view3d.gd `_sync_rigs`
				r.c.next_model().reparent(r.actor, false)
		r.c.set_look("female_medic", 1, 1, 1)
		if r.c._char_node.get_parent() != r.actor:
			r.c._char_node.reparent(r.actor, false)
		var poses: Array = []
		for f in 40:
			_frame(r, "down", 1.0)
			for b in r.c._sk.get_bone_count():
				poses.append(r.c._sk.get_bone_global_pose(b))
		var skin: SkinHull = r.c._rag_hull
		var mine := SkinHull.measure(r.c._char_node, r.c._sk, r.c._char_node.find_children("*", "MeshInstance3D"), 2)     # jak char3d.gd `_rag_hull_of`
		lies.append([steps, r.c._rag != null, poses, skin != null and not mine.is_empty() and skin.samples == mine])
		_free(r)
	check(lies[1][0] >= 4 and lies[0][1] and lies[1][1] and lies[0][2] == lies[1][2], "strój złożony po kroku (%d kroków): powalony leży tak samo jak w złożonym na miejscu" % lies[1][0])
	check(lies[0][3] and lies[1][3], "powalony po zmianie stroju leży na otoczce skóry nowego stroju, nie poprzedniego (na miejscu %s, po kroku %s)" % [lies[0][3], lies[1][3]])
