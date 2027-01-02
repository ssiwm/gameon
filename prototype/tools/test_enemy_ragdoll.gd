extends SceneTree
## godot --headless --path prototype -s tools/test_enemy_ragdoll.gd [-- --verbose] [--kinds=rzeznik,wolek]
## --kinds: tylko budowa ciała, ściana, oparcie o stopień i krawędź tych gatunków (przy pracy nad jednym wrogiem); bez niego cały zestaw.
## Pełny ragdoll zwłok (enemy_ragdoll.gd, ENEMY_DEATH_PLAN.md D8–D9): budowa ciała 13 gatunków bez Stalkera i Żyły, fizyka tułowia i kończyn,
## ściana za plecami i przed twarzą (lita kolumna kafli — z kolizjami skóra zostaje przed licem, bez nich wchodzi w mur), zwłoki oparte
## o stopień i ścianę na ziemi, a nie na własnej tkaninie, stos dwóch zwłok, pomost od góry, upadek z krawędzi pomostu i stopnia, uśpienie i zastygnięcie, reset po `revive`, wirtualne kości
## organizmów, animowana śmierć Żyły (własny szkielet) i koszt klatki. Tłum: limit ciał w ruchu (`Space.max_active`) i spóźniony ragdoll dołączający w locie bez skoku kości.
const Enemy := preload("res://scripts/enemy3d.gd")
const Ragdoll := preload("res://scripts/enemy_ragdoll.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const WALL_TOL := 0.10          ## m: skóra najwyżej tyle za licem ściany (kule cząstek przybliżają ciało)
const PILE_TOL := 0.035         ## m: nakładanie kul cząstek dwóch zwłok
const EDGE_TOL := 0.05          ## m: skóra najwyżej tyle pod podporą przy krawędzi (pomost, stopień, dolny grunt)
const EDGE_LIE := 1.0           ## m: środek tułowia zwłok na dolnym gruncie najwyżej tyle nad nim
const EDGE_KINDS := ["kaplan", "slepiec", "wolek", "rzeznik", "podsluchacz", "mimik", "zerca"]
## Wrogowie z tkaniną na sprężynach (SPEC `skirt`) i pełnym ciałem → upadki, które opierają ich o stopień po prawej: [strona strzału, patrzy w lewo].
const PROP_KINDS := {"rzeznik": [[1.0, false], [-1.0, false]], "kaplan": [[-1.0, false], [-1.0, true]], "wolek": [[1.0, false], [-1.0, false]]}
const PROP_HALF := 13.0         ## px: od osi wroga do stopnia, zanim zginie (pół hitboxa), plus odstęp
const PROP_UP := {"rzeznik": 0.05, "kaplan": 0.2, "wolek": 0.05}      ## m: najwyżej tyle nad ziemią najniższa skóra opartych zwłok (Kapłan leży na
                                ## szacie, na równym do 0,12 m nad ziemią; dawniej 0,43, 1,16 i 0,15)…
const PROP_LEG := 0.4           ## …najwyżej tyle najniższy punkt każdej nogi (Wołek na równym gruncie 0,26; dawniej Rzeźnik 0,54, Kapłan 1,22)…
const PROP_DEEP := 0.08         ## …i najwyżej tyle tkanina pod ziemią (przepaska Wołka przy biodrach 0,04)
var failures := 0
var verbose := false
var kinds := PackedStringArray()              ## `--kinds=`: tylko te gatunki, bez stosu, tłumu i limitów

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", label)

func _initialize() -> void:
	verbose = "--verbose" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--kinds="):
			kinds = a.substr(8).split(",")
			for kind in kinds:
				check(Enemy.SPEC.has(kind), "--kinds: „%s” jest w SPEC" % kind)
				if kind not in EDGE_KINDS:
					print("--kinds: ", kind, " bez przypadku krawędzi (EDGE_KINDS)")
	call_deferred("_run")

## Uskok: grunt układu (y = 0) jako pomost (płyta 0,24 kafla) albo stopień (bryła), za kolumną `edge_c` w stronę `dir` powietrze
## do gruntu `drop` kafli niżej.
class Ledge:
	var edge_c := 0
	var dir := 1
	var drop := 4
	var solid := false

	func shape(c: int, r: int) -> float:
		if r >= drop:
			return 1.0
		if (c - edge_c) * dir >= 0:
			return 0.0
		if solid:
			return 1.0 if r >= 0 else 0.0
		return 0.24 if r == 0 else 0.0

## Mapa testowa: grunt w wierszach ≥ 0 (wierzch y = 0), lita kolumna kafli od `wall_c` w stronę `wall_dir`, pomost w `deck`.
class Grid:
	var wall_c := 1 << 20
	var wall_dir := 0
	var deck := Vector2i(1 << 20, 0)

	func shape(c: int, r: int) -> float:
		if r >= 0:
			return 1.0
		if wall_dir != 0 and r >= -12 and (c - wall_c) * wall_dir >= 0:
			return 1.0
		if Vector2i(c, r) == deck or Vector2i(c - 1, r) == deck:
			return 0.24
		return 0.0

func _picked(kind: String) -> bool:
	return kinds.is_empty() or kind in kinds

func _spawn(kind: String, x: float, space: Ragdoll.Space, z := 0.0) -> Enemy:
	var e := Enemy.new()
	root.add_child(e)
	e.life_seed = 11
	e.setup(kind)
	e.position = Vector3(x, 0.0, z)
	e.rag_space = space
	e.corpse_hold = 30.0                 # jak widok dla widocznych zwłok: leżą, póki test nie skończy
	for f in 12:
		e.pose(DT, "idle", false, Color.WHITE)
	return e

## Zasięg skóry stojącego wroga od osi ciała w stronę `dir` (m).
func _reach(e: Enemy, dir: int) -> float:
	var far := 0.0
	var poses := {}
	var tr := e._sk.global_transform
	for sample in e._hull:
		far = maxf(far, ((tr * e._hull_point(sample, poses)).x - e.position.x) * dir)
	return far

func _run_death(e: Enemy, seconds: float) -> void:
	for f in int(seconds / DT):
		e.pose(DT, "death", false, Color.WHITE)
		if e._death_rest:
			break

## Najgłębsze wejście skóry w ścianę (m): lico w x = `face`, mur w stronę `dir`, ponad gruntem.
var deepest_bone := ""
func _skin_in_wall(e: Enemy, face: float, dir: int) -> float:
	var deepest := 0.0
	var poses := {}
	var tr := e._sk.global_transform
	var owners := e._hull_owner_map()
	for sample in e._hull:
		var p: Vector3 = tr * e._hull_point(sample, poses)
		if p.y > 0.02 and (p.x - face) * dir > deepest:
			deepest = (p.x - face) * dir
			if verbose:
				deepest_bone = "%s@%.2fs" % [e._sk.get_bone_name(e._hull_main(sample, owners)), e._dead_t]
	return deepest

func _run() -> void:
	var costs := {}
	for kind in Enemy.SPEC:
		if kind == "corpse" or not _picked(kind):
			continue
		var e := _spawn(kind, 0.0, null)
		e.die(1.0)
		if kind == "stalker":
			check(e._ragdoll == null and not e._dead, "Stalker")
			e.free()
			continue
		if Enemy.SPEC[kind].has("rig"):
			_own_rig(e, kind)
			continue
		var soft: bool = Enemy.SPEC[kind].has("deform")
		var rag: Ragdoll = e._ragdoll
		if kind in ["leech", "cma"]:              # Pijawka osuwa się do wody pozami kręgosłupa (test_leech_motion.gd), Ćma opada sama (test_moth_view.gd): bez ciał fizyki
			for f in 80:
				e.pose(DT, "death", false, Color.WHITE)
			check(rag == null and e._ragdoll == null and e._dead, kind + " dies without soft physics")
			e.free()
			continue
		if soft:
			check(rag != null and rag.soft_chain() != null, kind + " soft chain")
			var driven := false
			for f in 80:
				e.pose(DT, "death", false, Color.WHITE)
				var tip: Vector3 = e._mats[0].get_shader_parameter("rag_tip")
				driven = driven or tip.length_squared() > 0.000001
			check(driven, kind + " shader driven by physics")
			e.revive()
			e.pose(DT, "idle", false, Color.WHITE)
			check(e._ragdoll == null and e._mats[0].get_shader_parameter("rag_tip") == Vector3.ZERO, kind + " shader reset")
			e.free()
			continue
		check(rag != null and rag.valid(), kind + " full body")
		if rag == null:
			e.free()
			continue
		var torso := rag.rigid.size()
		check(torso >= 7 and rag.links.size() >= 9, kind + " topology torso=%d links=%d" % [torso, rag.links.size()])
		# Kość obracana przez łańcuch nie może nieść w poddrzewie stawu tułowia (inaczej ramię ciągnęłoby głowę).
		var anchors := {}
		for i in rag.rigid:
			anchors[rag.bones[i]] = true
		for i in rag.links:
			var bone: int = rag.bones[rag.parent[i]]
			for b in e._sk.get_bone_count():
				var up := e._sk.get_bone_parent(b)
				while up >= 0 and up != bone:
					up = e._sk.get_bone_parent(up)
				if up == bone and anchors.has(b):
					check(false, kind + " chain bone %s carries torso joint %s" % [e._sk.get_bone_name(bone), e._sk.get_bone_name(b)])
		var driven := false
		var moved := false
		var valid := true
		var stretch := 0.0
		var t0 := Time.get_ticks_usec()
		var frames := 0
		for f in 150:
			var dt := 1.0 / 30.0 if f % 2 == 0 else 1.0 / 120.0
			e.pose(dt, "death", false, Color.WHITE)
			frames += 1
			if e._death_rest:
				break
			if e._dead_t > 0.32:
				for i in rag.joints.size():
					driven = driven or e._sk.get_bone_pose_rotation(rag.joints[i]).angle_to(rag.rest_rotations[i]) > 0.02
				moved = moved or rag.torso.origin.length() > 0.01 or rag.torso.basis.get_rotation_quaternion().angle_to(Quaternion.IDENTITY) > 0.02
			for i in rag.pos.size():
				valid = valid and rag.pos[i].is_finite() and rag.vel[i].is_finite()
			for i in rag.links:
				var p := rag.parent[i]
				var rest: float = rag._goal_prev[i].distance_to(rag._goal_prev[p])
				stretch = maxf(stretch, absf(rag.pos[i].distance_to(rag.pos[p]) - rest))
		costs[kind] = float(Time.get_ticks_usec() - t0) / 1000.0 / maxf(frames, 1)
		print("%s torso=%d links=%d stretch=%.3f rest=%s t=%.2f cost=%.2f ms" % [kind, torso, rag.links.size(), stretch, e._death_rest, e._dead_t, costs[kind]])
		if verbose:
			var radii := []
			for i in rag.bones.size():
				radii.append("%s %.2f" % [e._sk.get_bone_name(rag.bones[i]).trim_prefix("mixamorig_").trim_prefix("tripo__"), rag.radius[i]])
			print("   ", ", ".join(radii))
		check(driven, kind + " limbs driven by physics")
		check(moved, kind + " torso driven by physics")
		check(valid and stretch < 0.03 * e._model_h * e._scale, kind + " constraints stretch=%.3f" % stretch)
		check(e._death_rest and e._dead_t <= e._settle_t() + Enemy.RAG_REST_MAX + 0.1, kind + " rests")
		_flat_skin(e, kind)
		e.revive()
		e.pose(DT, "idle", false, Color.WHITE)
		check(e._ragdoll == null, kind + " reset")
		e.free()
	_walls()
	_propped()
	_bare_mole()
	if not kinds.is_empty():
		_edge()
		print("PASS ragdoll" if failures == 0 else "FAIL ragdoll %d" % failures)
		root.get_node("Audio").quit_game(0 if failures == 0 else 1)
		return
	_pile()
	_deck()
	_edge()
	_crowd_limit()
	await _start_limit()
	_gib_budget()
	await _wound_turns()
	var space := Ragdoll.Space.new()
	var e1 := _spawn("slepiec", 0.0, space)
	e1.die(1.0)
	e1.pose(DT, "death", false, Color.WHITE)
	check(space.size() == 1, "space joined")
	e1.revive()
	e1.pose(DT, "idle", false, Color.WHITE)
	check(space.size() == 0, "space released on revive")
	e1.free()
	print("PASS ragdoll" if failures == 0 else "FAIL ragdoll %d" % failures)
	root.get_node("Audio").quit_game(0 if failures == 0 else 1)

## Kości szkieletu w świecie (do ciągłości pozy).
func _bone_points(e: Enemy) -> PackedVector3Array:
	var out := PackedVector3Array()
	for b in e._sk.get_bone_count():
		out.append(e._sk.global_transform * e._sk.get_bone_global_pose(b).origin)
	return out

static func _max_move(a: PackedVector3Array, b: PackedVector3Array) -> float:
	var far := 0.0
	for i in a.size():
		far = maxf(far, a[i].distance_to(b[i]))
	return far

## Tłum (view3d.gd MAX_ACTIVE_RAGDOLLS): w klatce wybuchu pełne ciało dostają pierwsze upadki do limitu `Space.max_active`, następny pada
## samym klipem i czeka. Ukryte zwłoki zwalniają miejsce od razu, a czekający dołącza w locie — udział fizyki rośnie od zera, więc kości nie
## skaczą. Zastygłe ciała miejsca nie zajmują. Podkroki: do 30 kl./s czas ragdolla biegnie równo (Ragdoll.MAX_SUBSTEPS).
func _crowd_limit() -> void:
	check(Ragdoll.MAX_SUBSTEPS * Ragdoll.SUBSTEP >= 1.0 / 30.0 - 1e-6, "crowd: substeps keep real time at 30 fps")
	var space := Ragdoll.Space.new()
	space.max_active = 2
	var a := _spawn("slepiec", -1.5, space)
	var b := _spawn("trzosek", 0.0, space)
	var c := _spawn("kaplan", 1.5, space)
	a.die(1.0)
	b.die(1.0)
	c.die(-1.0)
	check(a._ragdoll != null and b._ragdoll != null and space.active() == 2 and not space.has_room(), "crowd: first two falls get a ragdoll")
	check(c._ragdoll == null and c._rag_wait, "crowd: third falls on its clip and waits")
	var before := 0.0
	var prev := _bone_points(c)
	for f in 9:
		for e: Enemy in [a, b, c]:
			e.pose(DT, "death", false, Color.WHITE)
		var now := _bone_points(c)
		before = maxf(before, _max_move(prev, now))
		prev = now
	check(c._ragdoll == null, "crowd: still waiting while two bodies fall")
	a.finished = true                     # widok ukrył zwłoki (poza zasięgiem kamery): ciało nie podpiera innych, miejsce wolne
	var after := 0.0
	for f in 9:
		for e: Enemy in [b, c]:
			e.pose(DT, "death", false, Color.WHITE)
		var now := _bone_points(c)
		after = maxf(after, _max_move(prev, now))
		prev = now
	print("crowd: kaplan joins at %.2f s, bone step before %.3f m, after %.3f m" % [c._rag_t0, before, after])
	check(c._ragdoll != null and not c._rag_wait and c._rag_t0 > 0.1 and c._rag_t0 < c._settle_t(), "crowd: waiting body joins in flight")
	check(after < maxf(before * 1.6, 0.04), "crowd: no bone jump when the ragdoll joins (%.3f vs %.3f m)" % [after, before])
	for f in int(4.0 / DT):
		for e: Enemy in [b, c]:
			if not e._death_rest:
				e.pose(DT, "death", false, Color.WHITE)
		if b._death_rest and c._death_rest:
			break
	check(b._death_rest and c._death_rest and space.active() == 0 and space.has_room(), "crowd: rested bodies free their places")
	for e: Enemy in [a, b, c]:
		e.free()

## Limit startów (view3d.gd MAX_RAGDOLL_STARTS): w klatce wybuchu pełne ciało dostają dwa pierwsze upadki, trzeci pada klipem
## i dołącza w następnej klatce silnika z pchnięciem trafienia (enemy3d.gd RAG_KICK_LATE), bez skoku kości.
func _start_limit() -> void:
	var space := Ragdoll.Space.new()
	space.max_starts = 2
	var a := _spawn("slepiec", -1.5, space)
	var b := _spawn("trzosek", 0.0, space)
	var c := _spawn("kaplan", 1.5, space)
	await process_frame                    # nowa klatka silnika: starty liczone od zera
	a.die(1.0)
	b.die(1.0)
	c.die(-1.0)
	check(a._ragdoll != null and b._ragdoll != null and space.starts() == 2 and not space.has_room(), "starts: first two falls start a ragdoll this frame")
	check(c._ragdoll == null and c._rag_wait and c._rag_kick != Vector3.ZERO, "starts: third falls on its clip and keeps the hit kick")
	var prev := _bone_points(c)
	for e: Enemy in [a, b, c]:
		e.pose(DT, "death", false, Color.WHITE)
	var before := _max_move(prev, _bone_points(c))
	prev = _bone_points(c)
	check(c._ragdoll == null, "starts: no third start in the same frame")
	await process_frame
	for e: Enemy in [a, b, c]:
		e.pose(DT, "death", false, Color.WHITE)
	var after := _max_move(prev, _bone_points(c))
	print("starts: kaplan starts at %.3f s, bone step before %.3f m, after %.3f m" % [c._rag_t0, before, after])
	check(c._ragdoll != null and not c._rag_wait and space.starts() == 1, "starts: third starts in the next frame")
	check(c._ragdoll != null and c._ragdoll.impulse == c._rag_kick and c._rag_t0 <= Enemy.RAG_KICK_LATE, "starts: late start keeps the hit kick")
	check(after < maxf(before * 1.6, 0.04), "starts: no bone jump at the late start (%.3f vs %.3f m)" % [after, before])
	for e: Enemy in [a, b, c]:
		e.free()

## Szczątki ciał w jednej klatce (vfx.gd `gib_budget`): pierwsze ciała pełna liczba do GIBS_FRAME, potem po GIBS_CROWD, w następnej
## klatce znów pełna. vfx.gd wczytany w biegu — `preload` w skrypcie -s kompiluje go przed autoloadami (Settings).
func _gib_budget() -> void:
	var vfx := load("res://scripts/vfx.gd") as GDScript
	var consts := vfx.get_script_constant_map()
	var budget: int = consts["GIBS_FRAME"]
	var crowd: int = consts["GIBS_CROWD"]
	var got: Array[int] = []
	var total := 0
	for i in 12:
		var n := int(vfx.call("gib_budget", 11))
		got.append(n)
		total += n
	print("gibs: 12 deaths in one frame -> %s (%d instead of %d)" % [str(got), total, 12 * 11])
	check(got[0] == 11 and got[1] == 11 and got[2] == 11, "gibs: first deaths in a frame get all pieces")
	check(got.back() == crowd and total <= budget + 12 * crowd, "gibs: crowd deaths past the frame budget get %d pieces" % crowd)
	check(int(vfx.call("gib_budget", 1)) == 1, "gibs: never more than asked")

## Zwarta otoczka (skin_hull.gd `Flat`) liczy to samo co `_hull_point` próbka po próbce, także w odwróconym układzie i z bronią pominiętą.
func _flat_skin(e: Enemy, kind: String) -> void:
	var worst := 0.0
	for to: Transform3D in [e._sk.global_transform, Transform3D(Basis(Vector3(1.0, 2.0, 0.5).normalized(), 2.1), Vector3(3.0, -7.0, 40.0)) * e._sk.global_transform]:
		var skin := e._skin_in(to)
		var poses := {}
		var heights := skin.heights(e._weapon_skin)
		var low := INF
		var picked := PackedInt32Array()
		var low_picked := INF
		for i in e._hull.size():
			var p: Vector3 = to * e._hull_point(e._hull[i], poses)
			worst = maxf(worst, p.distance_to(skin.at(i)))
			if not e._weapon_skin.is_empty() and e._weapon_skin[i] == 1:
				check(heights[i] == INF, kind + " flat hull skips the weapon")
				continue
			worst = maxf(worst, absf(p.y - heights[i]))
			low = minf(low, p.y)
			if i % 7 == 0:
				picked.append(i)
				low_picked = minf(low_picked, p.y)
		worst = maxf(worst, maxf(absf(low - skin.lowest(e._weapon_skin)), absf(low_picked - skin.lowest_of(picked))))
	check(e._hull.size() > 100 and worst < 0.00002, "%s flat hull equals the sampled one (%.6f m)" % [kind, worst])
	_flat_sets(e, kind)

## Zestawy dłoni, głowy i tułowia (enemy3d.gd `_clip_flat`), z których co klatkę liczy się prześwit i ściana: obrys z boku i najwyższy punkt jak
## próbka po próbce, także z obróconą dłonią (`held`), a zasięg od dłoni (`farthest`, szybkie wyjście `_arm_under_ceiling`) nigdy za mały.
func _flat_sets(e: Enemy, kind: String) -> void:
	if e._clip_flat.is_empty():
		return                                                      # organizmy i czworonogi: bez zestawów dłoni
	var worst := 0.0
	var reach := INF                                                ## m: najmniejszy zapas `farthest` nad prawdziwą odległością próbki od dłoni
	var by := Transform3D(Basis(Vector3(0.3, 1.0, -0.4).normalized(), 0.8), Vector3(0.05, -0.02, 0.1))
	for key: String in e._clip_flat:
		var skin: Enemy.SkinHull.Flat = e._clip_flat[key]
		var side := key.trim_prefix("palm")
		var palm: Array = e._hand_hull[side] if key.begins_with("palm") else e._clip_sets[key]
		for turned in [false, true]:
			var held := {}
			if turned:
				for bone in e._sk.get_bone_count():
					if e._b.has(side + "Hand") and (bone == int(e._b[side + "Hand"]) or e._sk.get_bone_parent(bone) == int(e._b[side + "Hand"])):
						held[bone] = true
			var to := e._sk.global_transform
			var rim := skin.aim(e._sk, to, held, by if turned else Transform3D.IDENTITY).outline()
			var top := -INF
			for i in palm.size():
				var p := Vector3.ZERO
				var grip := 0.0
				for inf: Array in palm[i]:
					var q: Vector3 = e._sk.get_bone_global_pose(inf[0]) * (inf[1] as Vector3)
					p += (by * q if held.has(inf[0]) else q) * float(inf[2])
					if e._b.has(side + "Hand"):
						grip += q.distance_to(e._sk.get_bone_global_pose(e._b[side + "Hand"]).origin) * float(inf[2])
				p = to * p
				worst = maxf(worst, Vector2(p.x, p.y).distance_to(rim[i]))
				top = maxf(top, p.y)
				if e._clip_far.has(key) and not turned:
					reach = minf(reach, float(e._clip_far[key]) - grip)
			if not palm.is_empty():
				worst = maxf(worst, absf(top - skin.highest()))
	print("%s flat sets: %d, off by %.6f m, reach to spare %.3f m" % [kind, e._clip_flat.size(), worst, reach])
	check(worst < 0.00002, "%s flat sets equal the sampled ones (%.6f m)" % [kind, worst])
	check(reach > -0.00002, "%s no sample leaves the hand farther than its reach (%.4f m)" % [kind, reach])

## Rany po wybuchu w tłumie (`wound_budget`): w jednej klatce tylko pierwsza, reszta po kolei w następnych; restart w trakcie czekania zostawia ciało czyste.
func _wound_turns() -> void:
	var pack: Array[Enemy] = []
	for i in 4:
		var e := _spawn("slepiec", i * 1.5, null)
		e.track_hits({"hit_seq": 0, "hp_frac": 1.0, "alive": true})
		pack.append(e)
	var info := {"hit_seq": 1, "hp_frac": 0.5, "alive": true, "hit_at": Vector2(2.0, -14.0), "hit_zone": 0, "hit_from": 1.0}
	var wounds := func() -> Array: return pack.map(func(e: Enemy) -> int: return e._pins.count())
	await process_frame
	for e in pack:
		e.track_hits(info)
	check(wounds.call() == [1, 1, 1, 1], "wounds: no budget, all at once %s" % str(wounds.call()))
	for e in pack:
		e._clear_pins()
	Enemy.wound_budget = 1
	info = info.duplicate()
	info["hit_seq"] = 2
	var steps := []
	for f in 5:
		await process_frame
		if f == 2:
			pack[3]._clear_pins()                 # restart misji, zanim rana doczekała się kolejki
		for e in pack:
			e.track_hits(info)
		steps.append(wounds.call())
	Enemy.wound_budget = 0
	print("wounds in turn: ", steps)
	check(steps == [[1, 0, 0, 0], [1, 1, 0, 0], [1, 1, 1, 0], [1, 1, 1, 0], [1, 1, 1, 0]], "wounds: one a frame, none after a restart %s" % str(steps))
	check(pack.all(func(e: Enemy) -> bool: return e.hit_reacts == 2), "wounds: reactions are never delayed")
	for e in pack:
		e.free()

## Własny szkielet (Żyła, vein_motion.gd): śmierć jest animowana, bez ragdolla i bez miejsca w limicie ciał; zwłoki osiadają, znikają
## w całości pod podłogą, a wskrzeszona wstaje w zwykłej pozie. Kształt zwłok, ścianę i posadzkę sprawdza test_vein_motion.gd.
func _own_rig(e: Enemy, kind: String) -> void:
	check(e._ragdoll == null and not e._rag_wait, kind + " animated death, no ragdoll")
	e.corpse_hold = Enemy.CORPSE_HOLD
	var stand: float = (e._sk.global_transform * e._sk.get_bone_global_pose(e._sk.find_bone("Head"))).origin.y
	var lying := INF
	var n := 0
	while not e.finished and n < 600:
		e.pose(DT, "death", false, Color.WHITE)
		n += 1
		if e._sink_y == 0.0:
			lying = (e._sk.global_transform * e._sk.get_bone_global_pose(e._sk.find_bone("Head"))).origin.y
	check(e.finished and lying < stand - 0.4 and e._sink_y < -3.0, "%s collapses and sinks (head %.2f -> %.2f m, sink %.2f m, %d frames)" % [kind, stand, lying, e._sink_y, n])
	e.revive()
	e.pose(DT, "idle", false, Color.WHITE)
	check(not e._dead and not e.finished and e._sink_y == 0.0 and e._ragdoll == null, kind + " revive")
	e.free()

## Ściana tuż za plecami i tuż przed twarzą: z przestrzenią zwłok skóra zostaje przed licem, bez niej ten sam upadek wchodzi w mur.
func _walls() -> void:
	for kind in Enemy.SPEC:
		if kind in ["corpse", "stalker"] or Enemy.is_non_mixamo(kind) or not _picked(kind):
			continue
		var worst := 0.0
		var free_worst := 0.0
		var wall_hits := 0
		for dir in [-1, 1]:
			# lico kolumny kafli 0,12 m przed skórą stojącego wroga
			var grid := Grid.new()
			grid.wall_dir = dir
			grid.wall_c = 2 if dir > 0 else -3
			var face := (32.0 if dir > 0 else -32.0) * PX
			var probe := _spawn(kind, 0.0, null)
			var x0: float = face - dir * (_reach(probe, dir) + 0.12)
			probe.free()
			for with_space in [true, false]:
				var space := Ragdoll.Space.new()
				space.cells = Callable(grid, "shape")
				var e := _spawn(kind, x0, space if with_space else null)
				e.die(1.0)
				var deepest := 0.0
				var where := ""
				for f in int(3.0 / DT):
					e.pose(DT, "death", false, Color.WHITE)
					var now := _skin_in_wall(e, face, dir)
					if now > deepest:
						deepest = now
						where = deepest_bone
					if e._death_rest:
						break
				if verbose and with_space:
					print("   dir %d: %.3f m %s" % [dir, deepest, where])
				if with_space:
					worst = maxf(worst, deepest)
					wall_hits += int(e._ragdoll.contacts["wall"]) if e._ragdoll != null else 0
				else:
					free_worst = maxf(free_worst, deepest)
				e.free()
		print("%s wall: skin %.3f m (bez kolizji %.3f m), styki %d" % [kind, worst, free_worst, wall_hits])
		check(worst <= WALL_TOL, kind + " skin in wall %.3f m" % worst)
		if free_worst > 0.1:
			check(free_worst > worst + 0.05 and wall_hits > 0, kind + " wall collision changes the fall (%.3f vs %.3f)" % [worst, free_worst])

## Równy grunt i stopień `rows` kafli wysokości od x = 32 px w prawo.
class Kerb:
	var rows := 1
	func shape(c: int, r: int) -> float:
		return 1.0 if r >= 0 or c >= 2 and r >= -rows else 0.0

## Zwłoki wroga z tkaniną oparte o stopień (1 kafel) i o ścianę (2 kafle): ciało leży na ziemi, a nie na rąbku fartucha, szaty albo przepaski,
## tkanina kładzie się na podłodze, a nie pod nią, a nogi nie wiszą w powietrzu. Rąbek wciśnięty pod kolana trzymał Rzeźnika do 0,46 m,
## a Kapłana do 1,2 m nad ziemią, a nogi zastygały, zanim opadły.
func _propped() -> void:
	for kind: String in PROP_KINDS:
		if not _picked(kind):
			continue
		var cloth := String(Enemy.SPEC[kind]["skirt"]["name"]) + "_"
		for rows in [1, 2]:
			var high := 0.0                              # najwyżej nad ziemią najniższa skóra ciała…
			var deep := INF                              # …najgłębiej tkanina…
			var leg := 0.0                               # …i najwyżej najniższy punkt nogi od kolana w dół
			var late := 0.0
			var at := ""
			var kerb := Kerb.new()
			kerb.rows = rows
			for gap: float in [0.5, 4.0, 11.0]:
				for fall: Array in PROP_KINDS[kind]:
					for seed_ in [11, 12]:
						var space := Ragdoll.Space.new()
						space.cells = Callable(kerb, "shape")
						var e := _spawn(kind, (32.0 - gap - PROP_HALF) * PX, space)
						e.life_seed = seed_
						for f in 20:
							e.pose(DT, "idle", fall[1], Color.WHITE)
						e.die(fall[0])
						for f in int(5.0 / DT):
							e.pose(DT, "death", fall[1], Color.WHITE)
							if e._death_rest:
								break
						var label := "%s %d-tile step, gap %.1f, side %+d, flip %s, seed %d" % [kind, rows, gap, fall[0], fall[1], seed_]
						check(e._death_rest and int(e._ragdoll.contacts["wall"]) > 0, label + " leans on the step and rests")
						var poses := {}
						var tr := e._sk.global_transform
						var mains := e._hull_mains()
						var body := INF
						var hem := INF
						var legs := {"Left": INF, "Right": INF}
						for i in e._hull.size():
							if i < e._weapon_skin.size() and e._weapon_skin[i] == 1:
								continue
							var y: float = (tr * e._hull_point(e._hull[i], poses)).y
							var bone := String(e._sk.get_bone_name(mains[i])).trim_prefix("mixamorig_")
							if bone.begins_with(cloth):
								hem = minf(hem, y)
								continue
							body = minf(body, y)
							for k: String in legs:
								if bone in [k + "Leg", k + "Foot", k + "ToeBase"]:
									legs[k] = minf(float(legs[k]), y)
						if verbose:
							print("   %s: body %.3f m, cloth %.3f m, legs %.2f %.2f m, rest %.2f s" % [label, body, hem, legs["Left"], legs["Right"], e._dead_t - e._calm_t()])
						late = maxf(late, e._dead_t - e._calm_t())
						if body > high:
							high = body
							at = label
						deep = minf(deep, hem)
						leg = maxf(leg, float(legs.values().max()))
						e.free()
			print("%s propped at %d tile(s): body %.3f m over ground (%s), cloth %.3f m, each leg to %.2f m, rests up to %.2f s after the fall" % [kind, rows, high, at, deep, leg, late])
			check(high < float(PROP_UP[kind]), "%s propped at %d tile(s) lies on the ground, not on its cloth (%.3f m)" % [kind, rows, high])
			check(leg < PROP_LEG, "%s propped at %d tile(s): no leg hangs in the air (%.2f m)" % [kind, rows, leg])
			check(deep > -PROP_DEEP, "%s propped at %d tile(s): cloth on the floor, not under it (%.3f m)" % [kind, rows, deep])

## Drugie ciało pada na pierwsze, uśpione: kule cząstek się nie przenikają, tułów leży wyżej niż na gołym gruncie. Pierwsze leży tam,
## gdzie drugie upadłoby samo (próba na gołym gruncie, także w głąb sceny — zwłoki padają na bok), a drugie stoi jak w grze, w płaszczyźnie gry.
func _pile() -> void:
	for pair in [["slepiec", "slepiec"], ["wolek", "zerca"], ["trzosek", "lupacz"], ["mimik", "skoczek"]]:
		var landing := Vector3.ZERO
		for k in 2:
			var solo := _spawn(pair[k], 0.0, null)
			solo.die(1.0)
			_run_death(solo, 4.0)
			landing += _torso(solo) * (1.0 if k == 1 else -1.0)
			solo.free()
		var space := Ragdoll.Space.new()
		var below := _spawn(pair[0], landing.x, space, landing.z)
		below.die(1.0)
		_run_death(below, 4.0)
		var height := 0.0
		var overlap := 0.0
		for with_body in [true, false]:
			var top := _spawn(pair[1], 0.0, space if with_body else null)
			top.die(1.0)
			_run_death(top, 4.0)
			var rag: Ragdoll = top._ragdoll
			var low := _torso(top).y
			if with_body:
				height = low
				var lower: Ragdoll = below._ragdoll
				for i in rag.world_pos.size():
					for j in lower.world_pos.size():
						overlap = maxf(overlap, rag.radius[i] + lower.radius[j] - rag.world_pos[i].distance_to(lower.world_pos[j]))
				check(int(rag.contacts["body"]) > 0, "%s on %s touches" % [pair[1], pair[0]])
			else:
				print("%s on %s: torso centre %.3f m (bare ground %.3f m), overlap %.3f m" % [pair[1], pair[0], height, low, overlap])
				check(height > low + 0.04, "%s on %s lies higher (%.3f vs %.3f)" % [pair[1], pair[0], height, low])
			top.free()
		check(overlap <= PILE_TOL, "%s on %s overlap %.3f m" % [pair[1], pair[0], overlap])
		below.free()

## Środek cząstek tułowia w świecie (m).
func _torso(e: Enemy) -> Vector3:
	var rag: Ragdoll = e._ragdoll
	var c := Vector3.ZERO
	for i in rag.rigid:
		c += rag.world_pos[i] / rag.rigid.size()
	return c

## Pomost na wysokości tułowia za plecami: ciało opada na niego od góry (podparcie).
## Łupacz bez płyt (raport Lupacz-AAA etap 2b): zwłoki leżą na odartym grzbiecie, a nie na głazach, których już nie ma. `plates_now` przed `die`
## jak w widoku (wybuch zrywa płyty i zabija naraz) i o klatkę później (spóźniona wiadomość u klienta).
func _bare_mole() -> void:
	if not _picked("lupacz"):
		return
	for shell in 8:
		var on_time := {}
		for late in [false, true]:
			var e := _spawn("lupacz", 0.0, Ragdoll.Space.new())
			if not late:
				e.plates_now({"shell": shell})
			e.die(1.0)
			for f in 300:
				if late and f == 1:
					e.plates_now({"shell": shell})
				e.pose(DT, "death", false, Color.WHITE)
			var low := {}                       # kość tułowia → najniższa skóra nad podłogą
			for row: Array in e._skin_binds(e._wound_data()):
				var bone := String(e._sk.get_bone_name(int(row[0])))
				if bone in ["Hips", "Spine", "Chest"]:
					for p: Vector3 in e._sk.global_transform * e._sk.get_bone_global_pose(int(row[0])) * (row[2] as PackedVector3Array):
						low[bone] = minf(float(low.get(bone, INF)), p.y)
			print("lupacz shell %d late %s: hips %.2f spine %.2f chest %.2f m over ground" % [shell, late, low["Hips"], low["Spine"], low["Chest"]])
			check(e._ragdoll != null and low.values().max() < 0.16 and low.values().min() > -0.03 and low.values().min() < 0.06,
				"lupacz without plates lies on its back (shell %d, late %s, %s)" % [shell, late, low])
			for bone: String in low:                # spóźniona wiadomość daje to samo leżenie co ta na czas
				check(not late or absf(float(low[bone]) - float(on_time[bone])) <= 0.03, "lupacz late plates: %s %.2f vs %.2f m (shell %d)" % [bone, low[bone], on_time.get(bone, 0.0), shell])
			on_time = low
			e.free()

func _deck() -> void:
	var grid := Grid.new()
	var space := Ragdoll.Space.new()
	space.cells = Callable(grid, "shape")
	var e := _spawn("kaplan", 0.0, space)
	var height: float = e._model_h * e._scale
	grid.deck = Vector2i(floori(-height * 0.45 / PX / 16.0) - 1, -1)
	e.die(1.0)
	_run_death(e, 4.0)
	var rag: Ragdoll = e._ragdoll
	var high := -INF
	for i in rag.rigid:
		high = maxf(high, rag.world_pos[i].y)
	print("kaplan deck: torso high %.3f m, supported %s" % [high, rag.supported])
	check(high > 0.9, "kaplan rests on deck edge (%.3f m)" % high)
	e.free()

## Wróg ginie 0,25 m przed krawędzią pomostu albo stopnia, przodem i tyłem do niej: zwłoki zostają na górze (środek tułowia nad podporą)
## albo spadają na dolny grunt i tam leżą — nie wiszą w powietrzu na wysokości pomostu ani nie stoją na krawędzi. Skóra nie wchodzi
## w deskę, stopień ani dolny grunt; ciało zastyga. Każdy gatunek choć raz spada. Z domyślnym leżeniem zwłoki z wysokiej kładki znikają
## dopiero na ziemi.
func _edge() -> void:
	for kind: String in EDGE_KINDS:
		if not _picked(kind):
			continue
		var falls := 0
		var worst := 0.0
		for solid in [false, true]:
			for dir in [1, -1]:
				for side in [1.0, -1.0]:
					var ledge := Ledge.new()
					ledge.dir = dir
					ledge.solid = solid
					ledge.edge_c = 1 if dir > 0 else -2
					var face := (16.0 if dir > 0 else -16.0) * PX
					var ground := -float(ledge.drop) * 16.0 * PX
					var space := Ragdoll.Space.new()
					space.cells = Callable(ledge, "shape")
					var e := _spawn(kind, face - dir * 0.25, space)
					e.die(side)
					_run_death(e, 5.0)
					var label := "%s %s dir %+d side %+d" % [kind, "step" if solid else "deck", dir, side]
					var torso := _torso(e)
					var past: float = (torso.x - face) * dir
					var fell := torso.y < ground + EDGE_LIE
					if fell:
						falls += 1
					else:
						check(torso.y > -0.5 and past < 0.1, label + " lies on top or below (torso %+.2f m past edge, %+.2f m high)" % [past, torso.y])
					var poses := {}
					var tr := e._sk.global_transform
					for i in e._hull.size():
						var give: float = 0.22 if e._spec.has("tail") and e._weapon_skin[i] == 1 else 0.0      # ogon wchodzi w grunt pod leżącym ciałem
						var p: Vector3 = tr * e._hull_point(e._hull[i], poses)
						var x: float = (p.x - face) * dir
						var under := 0.0
						if x > 0.05:
							under = ground - p.y
						elif x < -0.05:
							var slab := 0.24 * 16.0 * PX
							if solid or p.y > -slab * 0.5:
								under = -p.y                    # wierzch stopnia albo deski
							elif p.y > -slab:
								under = p.y + slab              # w desce od spodu
							else:
								under = ground - p.y            # pod deską: dolny grunt
						worst = maxf(worst, under - give)
					check(e._death_rest, label + " rests")
					if verbose:
						print("   %s: torso %+.2f m past edge, %+.2f m high, rest %s t=%.2f" % [label, past, torso.y, e._death_rest, e._dead_t])
					e.free()
		print("%s edge: %d/8 fall, skin under support %.3f m" % [kind, falls, worst])
		check(falls > 0, kind + " falls off an edge")
		check(worst <= EDGE_TOL, kind + " skin under support at edge %.3f m" % worst)
	# zwłoki z domyślnym leżeniem (CORPSE_HOLD, jak poza kadrem widoku) spadają z kładki 8 kafli: nie znikają w powietrzu — zapadanie
	# zaczyna się dopiero po zastygnięciu na dolnym gruncie (`_lie_t`)
	var deep := Ledge.new()
	deep.drop = 8
	deep.edge_c = 1
	var space := Ragdoll.Space.new()
	space.cells = Callable(deep, "shape")
	var e := _spawn("kaplan", 16.0 * PX - 0.25, space)
	e.corpse_hold = Enemy.CORPSE_HOLD
	e.die(-1.0)
	var rested_at := INF
	var fade_high := -INF
	for f in int(8.0 / DT):
		e.pose(DT, "death", false, Color.WHITE)
		if e._death_rest:
			rested_at = minf(rested_at, e._dead_t)
		if e._gone > 0.01:
			fade_high = maxf(fade_high, _torso(e).y)
		if e.finished:
			break
	var ground := -8.0 * 16.0 * PX
	print("kaplan deep drop: rests at %.2f s, finished %s at %.2f s, torso while fading %.2f m (ground %.2f m)" % [rested_at, e.finished, e._dead_t, fade_high, ground])
	check(e.finished and is_finite(rested_at), "kaplan deep drop rests, then fades")
	check(fade_high < ground + EDGE_LIE, "kaplan deep drop fades on the ground (%.2f m)" % fade_high)
	e.free()
