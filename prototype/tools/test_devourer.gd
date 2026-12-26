extends SceneTree
## Żerca bez okna (raport Zerca-AAA). Etap 1: legowisko tylko tam, dokąd da się dojść, na każdej misji, na której bywa; światło oczu i czas zwłok.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_devourer.gd -- --host --nobot --mission=z1_m2 --port=N
const Enemy3D := preload("res://scripts/enemy3d.gd")
const STEP := 9                     ## co który węzeł nawigacji jest miejscem porwania

var _fail := 0
var _n := 0

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, info := "") -> void:
	_n += 1
	_fail += int(not ok)
	print("[DEVOURER] %s  %s%s" % ["PASS" if ok else "FAIL", label, "" if ok or info == "" else "  (%s)" % info])

func _run() -> void:
	var m := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	var me: Node2D = null
	for i in 600:
		await process_frame
		me = m.get_node("Players").get_node_or_null("1")
		if me != null:
			break
	if me == null:                                     # np. zajęty port: gra nie wystartowała, a próby kończyły się błędami skryptu i „PASS (1/1)”
		check("gra wystartowała i jest gracz", false, "zajęty port?")
		print("[DEVOURER] ==== FAIL (0/1) ====")
		root.get_node("Audio").quit_game(1)
		return
	root.get_node("Director").set_process(false)
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)      # bez hitstopu: trwa w czasie zegara, więc po wybuchu (`_bullets`) pierwszy cios w `_strike` wypadał w zwolnieniu
	var lvl := get_first_node_in_group("level")
	for id in ["z1_m2", "z1_m3"]:
		if lvl.map_id != id:
			lvl.load_map(id)
			await process_frame
		await _lairs(id, lvl, me)
	_spec()
	lvl.load_map("z1_m2")
	for e in get_nodes_in_group("enemies"):            # sami: Stalker i sąsiedzi z mapy podchodzili w trakcie prób i bili gracza
		e.queue_free()
	await process_frame
	await _stairs(me)
	await _rules(me)
	await _bullets(me)
	await _strike(me)
	await _restart(m, me)
	await _leaves(me)
	print("[DEVOURER] ==== %s (%d/%d) ====" % ["PASS" if _fail == 0 else "FAIL", _n - _fail, _n])
	root.get_node("Audio").quit_game(1 if _fail > 0 else 0)

## Z każdego miejsca: trasa do legowiska istnieje i jest do przejścia w czasie porwania.
func _lairs(id: String, lvl: Node, me: Node2D) -> void:
	for e in get_nodes_in_group("enemies"):
		e.queue_free()
	await process_frame
	me.set_physics_process(false)
	me.dead = false
	var nav = lvl.nav
	var ids: Array = nav.get_point_ids()
	var names: Array = root.get_node("Director").spawn_at(["zerca"], nav.get_point_position(ids[0]), Vector2.ZERO)
	await process_frame
	var z: Node2D = null
	for e in get_nodes_in_group("enemies"):
		if String(e.name) in names:
			z = e
	z.set_physics_process(false)
	var reach: float = float(z._def["speed"]) * float(z._def["devour"]["carry_speed"]) * float(z._beh.LAIR_WALK) * root.get_node("Difficulty").m("enemy_speed")
	var bad: Array = []
	var far := 0
	var worst := 0
	var ticks := 0
	var places := 0
	for i in range(0, ids.size(), STEP):
		var at: Vector2 = nav.get_point_position(ids[i])
		z.global_position = at
		me.global_position = at + Vector2(-60.0, 0.0)
		var t0 := Time.get_ticks_usec()
		var lair: Vector2 = z._beh._pick_lair()
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		places += 1
		ticks = maxi(ticks, ceili(z._beh._way_queue.size() / float(z._beh.SEARCH_STEP)))
		var path: Array = nav.find_path(at, lair)
		var way := 0.0
		for k in range(1, path.size()):
			way += (path[k].pos as Vector2).distance_to(path[k - 1].pos)
		if path.is_empty() or way > reach:
			bad.append("%s→%s droga %.0f" % [Vector2i(at), Vector2i(lair), way])
		far += int(absf(lair.x - at.x) >= 250.0)
	check("%s: z każdego z %d miejsc da się dojść do legowiska w 16 s" % [id, places], bad.is_empty(), "%d: %s" % [bad.size(), bad.slice(0, 4)])
	check("%s: zwykle zabiera ofiarę co najmniej 250 px dalej (%d z %d)" % [id, far, places], far * 10 >= places * 7)
	check("%s: szukanie legowiska kończy się pod chwytem (do 0,3 s)" % id, ticks <= 18, "%d tików" % ticks)
	# graf zmieniony w połowie szukania (zawał): kolejka liczona od nowa, bez usuniętych węzłów
	z._beh._search_begin()
	z._beh._search(20)
	var key: String = z._beh._way_nav
	nav.rebuild_region(Rect2i(4, 4, 2, 2))
	check("%s: przebudowa grafu w trakcie szukania zaczyna je od nowa" % id, z._beh._nav_key() != key)
	await _cave_in(id, z, me, nav)
	print("[DEVOURER] INFO  %s: legowisko: szukanie %d tików (najwięcej), cały wybór najdłużej %.1f ms" % [id, ticks, worst / 1000.0])
	z.queue_free()

## Zawał w drodze: prawdziwy tik niesienia zaczyna szukanie od nowa, a przy końcu porwania wybiera tylko cel, na który starczy czasu.
func _cave_in(id: String, z: Node2D, me: Node2D, nav: Object) -> void:
	var pal := _pal(me)
	var at: Vector2 = nav.get_point_position(nav.get_point_ids()[nav.get_point_ids().size() / 2])
	z.global_position = at
	pal.global_position = at + Vector2(-60.0, 0.0)
	pal.dead = false
	me._go_down()
	me.global_position = at
	z._beh._take(me, z._beh.cfg())
	for i in 30:
		z._beh._carry(0.001, z._beh.cfg())
	var first: Vector2 = z._beh.lair
	var ok: bool = z._beh.carrying and first != at
	for left: float in [6.0, 0.4]:
		z._beh.carry_t = 20.0 - left
		nav.rebuild_region(Rect2i(4, 4, 2, 2))
		z._beh._carry(0.001, z._beh.cfg())
		ok = ok and z._beh._way_nav == z._beh._nav_key() and z._beh._way_i > 0
		for i in 30:
			z._beh._carry(0.001, z._beh.cfg())
		ok = ok and z._beh._way_i >= z._beh._way_queue.size() and float(z._beh._way.get(nav.nearest_id(z._beh.lair), INF)) <= z._beh._way_limit() + 1.0
	check("%s: zawał w drodze — szuka od nowa i wybiera cel na pozostały czas" % id, ok, "pierwsze %s ostatnie %s, węzłów %d" % [first, z._beh.lair, z._beh._way.size()])
	z._beh._release()
	z._beh._hide()
	me._do_revive()

## Ukryty nie dostaje strzału liczonego w przeszłość, martwy powtarza stan, spóźnione wiadomości o porwaniu nic nie robią, obraz nie jedzie po odrodzeniu.
## Schody 1.2 (dwa stopnie w górę i dwa w dół): obraz ciągniętego leży na gruncie, nie wchodzi w stopień i nie skacze (etap 2, player.gd `_drag_lay`).
func _stairs(me: Node2D) -> void:
	for e in get_nodes_in_group("enemies"):
		e.queue_free()
	await process_frame
	var spot := Vector2(16 * 33, 416)
	me.set_physics_process(true)
	me.global_position = spot
	me.velocity = Vector2.ZERO
	me._go_down()
	me.bleed_left = 90.0
	var names: Array = root.get_node("Director").spawn_at(["zerca"], spot + Vector2(-12, 0), Vector2.ZERO)
	await process_frame
	var z: Node2D = null
	for e in get_nodes_in_group("enemies"):
		if String(e.name) in names:
			z = e
	z.active = true
	z._beh._take(me, z._def["devour"])
	var to := spot + Vector2(-330, 0)
	var space := me.get_world_2d().direct_space_state
	var ground := func(x: float, y: float) -> float:
		var h := space.intersect_ray(PhysicsRayQueryParameters2D.create(Vector2(x, y - 12.0), Vector2(x, y + 60.0), me.collision_mask & ~2, [me.get_rid()]))
		return y + 60.0 if h.is_empty() else float(h["position"].y)
	var deep := 0.0
	var hang := 0                         # klatek z rzędu nad gruntem, gdy Żerca na nim stoi
	var hang_max := 0
	var jump := 0.0
	var climbed := 0.0
	var last := Vector2.INF
	var floor_t := 0.0
	for f in 420:
		z._beh._way_queue = []
		z._beh._way_i = 0
		z._beh._way_nav = z._beh._nav_key()
		z._beh.lair = to
		await process_frame
		var v: Vector2 = me.view_pos()
		if f < 45:
			continue
		climbed = maxf(climbed, spot.y - z.global_position.y)
		floor_t = floor_t + 1.0 / 60.0 if z.is_on_floor() else 0.0
		var side: float = -me.drag_face()
		var gap := INF
		for i in me.DRAG_UNDER.size():
			var s: float = me.DRAG_HOLD + i
			var u: float = me.DRAG_UNDER[i]
			var at: Vector2 = v + Vector2(side * (s * cos(me._drag_b) - u * sin(me._drag_b)), -(s * sin(me._drag_b) + u * cos(me._drag_b)))
			var over: float = ground.call(at.x, at.y) - at.y
			if over < 0.0:                                     # przy krawędzi liczy się krótsza droga z gruntu, także w poziomie
				for n in range(1, 13):
					for dx: float in [-0.25 * n, 0.25 * n]:
						if ground.call(at.x + dx, at.y) - at.y >= 0.0:
							over = maxf(over, -absf(dx))
			gap = minf(gap, over)
		deep = maxf(deep, -gap)
		hang = hang + 1 if gap > 3.0 and floor_t > 0.0 else 0
		hang_max = maxi(hang_max, hang)
		var head: Vector2 = v + Vector2(side * 13.0 * cos(me._drag_b), -13.0 * sin(me._drag_b))
		if last != Vector2.INF:
			jump = maxf(jump, head.distance_to(last))
		last = head
	check("schody 1.2: Żerca przeszedł z ofiarą dwa stopnie w górę i w dół", me.taken and climbed > 30.0 and z.global_position.x < spot.x - 300.0, "wejście %.0f px, x %.0f" % [climbed, z.global_position.x])
	check("schody: ciało nie wchodzi w stopień", deep < 1.5, "%.1f px" % deep)
	check("schody: ciało nie wisi nad gruntem dłużej niż 0,05 s od lądowania Żercy", hang_max <= 3, "%d klatek" % hang_max)
	check("schody: głowa ofiary bez skoku", jump < 5.0, "%.1f px na klatkę" % jump)
	z._die()
	await create_timer(0.6).timeout
	check("schody: puszczony wraca do poziomu", not me.taken and me.drag_tilt() == 0.0)
	z.queue_free()
	me._do_revive()

func _rules(me: Node2D) -> void:
	var names: Array = root.get_node("Director").spawn_at(["zerca"], me.global_position, Vector2.ZERO)
	await process_frame
	var z: Node2D = null
	for e in get_nodes_in_group("enemies"):
		if String(e.name) in names:
			z = e
	z.set_physics_process(false)
	z._record_history()
	var lc := root.get_node("LagComp")
	check("ukryty: strzał w przeszłość nie trafia, także w chwilę sprzed jego pojawienia się", z._sp == 2 and z.lag_rect(lc.now()).size == Vector2.ZERO and z._beh.lag_gone(lc.now() - 0.14))
	await create_timer(0.3).timeout
	z._beh.on_hit(true)
	z._record_history()
	var t: float = z._beh._shown_at
	check("ujawniony: chwila sprzed ujawnienia nadal nie trafia, chwila po nim trafia", z.lag_rect(t - 0.12).size == Vector2.ZERO and z.lag_rect(t + 0.01).size.y > 5.0,
		"%s %s" % [z.lag_rect(t - 0.12), z.lag_rect(t + 0.01)])
	check("ujawniony: opóźnienie obrazu klienta (50 ms) nie odbiera uczciwego trafienia", not z._beh.lag_gone(t - 0.04) and z._beh.lag_gone(t - 0.06))
	await create_timer(0.3).timeout
	z._beh._hide()
	check("schowany po posiłku: strzał w chwilę, gdy był na widoku, trafia, późniejszy nie", not z._beh.lag_gone(z._beh._hid_at - 0.05) and z._beh.lag_gone(z._beh._hid_at + 0.01))
	z._beh.on_death()
	me.set_physics_process(false)
	me._go_down()
	var at := me.global_position
	me.apply_take(true, at, 20.0, me._down_seq - 1, 901)
	check("wiadomość z poprzedniego powalenia nie porywa", not me.taken)
	me.apply_take(true, at, 20.0, me._down_seq, 902)
	var took: bool = me.taken
	me.apply_release()
	me.apply_take(true, at, 15.0, me._down_seq, 902)
	check("spóźniona wiadomość o zakończonym porwaniu nie porywa znowu", took and not me.taken)
	me.apply_take(true, at, 20.0, me._down_seq, 903)
	check("następne porwanie działa", me.taken)
	me.apply_take(false, at, 0.0, me._down_seq, 902)
	me.apply_devour(me._down_seq, 902)
	check("stare zwolnienie i stara kara nie ruszają następnego porwania", me.taken and me.dead)
	me._down_t = 7.9
	me._taken_quiet = 99.0
	me._down_physics(0.02)
	check("uwolniony po przerwie łącza: „Druga szansa” liczy od nowa", not me.taken and me._down_t < 0.1)
	me.apply_devour(me._down_seq, 902)
	var early: bool = me.dead
	me.apply_devour(me._down_seq, 903)
	check("kara dochodzi, gdy ofiara w przerwie łącza uwolniła się sama, ale tylko z tego porwania", early and not me.dead)
	# złe łącze: potwierdzenie (`taken`) od klienta wraca po kilku sekundach albo wcale
	me._go_down()
	z.global_position = me.global_position
	z._beh._take(me, z._beh.cfg())
	var id: int = z._beh._take_id
	me.taken = false
	me._take_done = id                              # właściciel odrzuca wiadomości, więc `taken` zostaje fałszem
	while z._beh.carrying and z._beh.carry_t < 4.0:
		z._beh._carry(0.1, z._beh.cfg())
	check("złe łącze: 4 s bez potwierdzenia nie kończą porwania", z._beh.carrying and z._beh._take_id == id, "%.1f s" % z._beh.carry_t)
	while z._beh.carrying and z._beh.carry_t < 10.0:
		z._beh._carry(0.1, z._beh.cfg())
	check("ofiara, która nigdy nie potwierdza, jest w końcu puszczona", not z._beh.carrying, "%.1f s" % z._beh.carry_t)
	me._do_revive()
	# defibrylator na porwanym: sztuka zostaje
	var pal := _pal(me)
	if pal != null:
		me._go_down()
		me.bleed_left = 60.0
		pal.global_position = me.global_position + Vector2(20.0, 0.0)
		me.deliver_take(true, me.global_position, 20.0, 904)
		var ars := root.get_node("Arsenal")
		ars.stock["defib"] = 1
		ars._use_server("defib", int(me.player_id), int(pal.player_id))
		var kept: int = ars.get_throwable("defib")
		me.deliver_take(false, me.global_position, 0.0, 904)
		ars._use_server("defib", int(me.player_id), int(pal.player_id))
		check("defibrylator: na porwanym nie przepada, na uwolnionym działa", kept == 1 and ars.get_throwable("defib") == 0 and not me.dead, "%d %d" % [kept, ars.get_throwable("defib")])
	check("jest kolega do próby z defibrylatorem", pal != null)
	me._drag_w = 1.0
	me._drag_at = at + Vector2(900.0, 0.0)
	me._drag_car = null
	me._respawn(1, true, true)
	await process_frame
	check("po odrodzeniu obraz postaci jest od razu na miejscu", me.view_pos().distance_to(me.global_position) < 1.0, "%.0f px" % me.view_pos().distance_to(me.global_position))
	z.queue_free()

func _pal(me: Node) -> Node:
	current_scene.companion_on = true
	current_scene._reconcile_bots()
	for p in get_nodes_in_group("players"):
		if p != me and not p.is_queued_for_deletion():
			p.set_physics_process(false)
			return p
	return null

func _zercas() -> Array:
	return get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return str(e.get("kind")) == "zerca" and not e.is_queued_for_deletion())

## Kula przez ukrytego przelatuje (ciało ruchu nie jest celem), ujawnionego trafia; wybuch w ukryciu ujawnia, a ogień zagradza drogę do leżącego
## (tak mówi porada w kodeksie).
func _bullets(me: Node2D) -> void:
	var combat: GDScript = load("res://scripts/combat.gd")        # nie preload: skrypt `-s` kompiluje się przed autoloadami
	var at := me.global_position
	root.get_node("Director").spawn_at(["zerca"], at, Vector2.ZERO)
	for i in 12:
		await physics_frame
	var z: Node2D = _zercas()[0]
	var hits := func() -> bool:
		var c: Vector2 = z.global_position + Vector2(0.0, -8.0)
		var res: Dictionary = combat.trace(z.get_world_2d().direct_space_state, c + Vector2(-14.0, 0.0), Vector2.RIGHT, 28.0, 3)
		return (res["hits"] as Array).any(func(h: Dictionary) -> bool: return h["collider"] == z)
	check("ukryty: kula przez tułów przelatuje", z._sp == 2 and not z.visible and not hits.call())
	combat.explode(self, z.global_position + Vector2(6.0, -8.0), 40.0, 10.0, 0, 0)
	for i in 6:
		await physics_frame
	check("wybuch ujawnia ukrytego, a kula go trafia", z._sp != 2 and z.visible and hits.call(), "sp=%d" % z._sp)
	z._beh._hide()
	check("schował się: warstwa celów znika od razu, bez czekania na klatkę obrazu", (int(z.collision_layer) & 4) == 0 and not z.visible)
	var fire := Node2D.new()
	fire.set_script(load("res://scripts/fire_patch.gd"))
	fire.position = at + Vector2(45.0, 0.0)
	z.get_parent().add_child(fire)
	fire.life = 60.0
	z.global_position = at + Vector2(110.0, 0.0)
	z.velocity = Vector2.ZERO
	var pal := _pal(me)
	pal.dead = false
	pal.set_physics_process(false)
	pal.global_position = at + Vector2(400.0, 0.0)
	me._go_down()
	var nearest := INF
	for i in 180:
		await physics_frame
		nearest = minf(nearest, z.global_position.x - me.global_position.x)
	check("ogień na drodze do leżącego zatrzymuje ukrytego", z._sp == 2 and not z._beh.carrying and nearest > 45.0 and nearest < 80.0, "sp=%d, najbliżej %.0f px" % [z._sp, nearest])
	fire.queue_free()
	for i in 180:
		await physics_frame
		if z._beh.carrying:
			break
	check("…a gdy zgaśnie, porywa go", z._beh.carrying)
	z._beh._release()
	me._do_revive()
	me.global_position = at                           # porwany wisiał przy Żercy
	z._beh._hide()
	z.reset_enemy()
	check("ożywiony przez restart jest ukryty od razu", z._sp == 2 and (int(z.collision_layer) & 4) == 0 and not z.visible)

## Ujawniony bije gracza z odległości swoich łap: nie staje w nim, a cios dochodzi (raport Zerca-AAA O7).
func _strike(me: Node2D) -> void:
	var z: Node2D = _zercas()[0]
	me.dead = false
	me.taken = false
	me.hp = 3
	me.set_physics_process(false)
	for side in [1.0, -1.0]:
		z.global_position = me.global_position + Vector2(60.0 * side, 0.0)
		z.velocity = Vector2.ZERO
		z._sp = 0
		z.active = true                               # 60 px to dokładnie granica pobudki (`wake_near`): raz budził się sam, raz spał całą próbę
		z._cd = 0.0
		z._target = me
		var was: int = z.visual_attack_seq
		var near := INF
		var hits := 0
		for i in 240:
			me.hp = 3
			me._invuln = 0.0
			z._target = me
			await physics_frame
			hits += int(me.hp < 3)
			near = minf(near, absf(z.global_position.x - me.global_position.x))
		check("cios z %s: staje na długość łap, nie w graczu, i trafia" % ("prawej" if side > 0.0 else "lewej"), near > 9.0 and near < 13.5 and z.visual_attack_seq > was and hits > 0,
			"%.1f px, ciosów %d, trafień %d" % [near, z.visual_attack_seq - was, hits])
	var blood := {}
	var seen: Dictionary = z.view_info()
	blood["po trafieniach"] = [z._beh.claws, z._beh.maw, seen["claws"], seen["maw"]]
	z._beh.claws = 0
	me._invuln = 99.0
	z.global_position = me.global_position + Vector2(10.0, 0.0)
	z._facing = -1.0
	z._beh.strike(me)
	blood["nietykalny"] = z._beh.claws
	me._invuln = 0.0
	me.hp = 3
	z._beh.strike(me)
	blood["trafiony"] = z._beh.claws
	me.hp = 3
	z._beh.maw = 2
	var was: int = z._beh.washes
	z._beh.reset()
	blood["po restarcie"] = [z._beh.claws, z._beh.maw, (z._beh.washes - was + 4) % 4]
	z._sp = 0
	z.apply_hidden()
	check("krew na łapach tylko po ciosie, który zabrał zdrowie; restart ją zmywa", blood == {"po trafieniach": [3, 0, [3, 3], 0], "nietykalny": 0, "trafiony": 1, "po restarcie": [0, 0, 1]}, str(blood))
	var gaps := []
	for v in [-60.0, 0.0, 60.0]:
		me.velocity.x = v
		gaps.append(z._beh.stop_gap())
	me.velocity = Vector2.ZERO
	check("cios: przy graczu w ruchu odstęp jak dawniej (trudność bez zmian)", gaps == [3.0, z._beh.STOP_GAP, 3.0], str(gaps))

## Zabity Żerca nie wraca do życia z następną próbą (wipe).
func _restart(m: Node, me: Node) -> void:
	var z: Node2D = _zercas()[0]
	z._die()
	root.get_node("Director")._cleanup([me])
	await m._restart_mission(false)
	for i in 5:
		await process_frame
	check("po restarcie próby zabitego Żercy nie ma", _zercas().is_empty())

## Ukryty bez leżącego w zasięgu odchodzi po 90 s, bez śladu, i zwalnia miejsce elity oraz grupy; krew w zasięgu albo ujawnienie go zatrzymuje.
func _leaves(me: Node) -> void:
	var dir: Node = root.get_node("Director")
	for e in get_nodes_in_group("enemies"):
		e.queue_free()
	await process_frame
	dir._cleanup([me])
	me.dead = false
	me.taken = false
	me.hp = 3
	me.set_physics_process(false)
	me.velocity = Vector2.ZERO
	var names: Array = dir.spawn_at(["zerca"], me.global_position + Vector2(40.0, 0.0), Vector2.ZERO)
	await process_frame
	var z: Node2D = _zercas()[0]
	check("czeka: zajmuje miejsce grupy i elity", dir.live_groups() == 1 and dir.count_elites() == 1 and names == [String(z.name)], "%d, %d" % [dir.live_groups(), dir.count_elites()])
	# leżący w zasięgu (dalej niż chwyt) zeruje licznik, wstał — liczy od nowa
	z._beh._empty_t = 89.0
	z.global_position = me.global_position + Vector2(200.0, 0.0)
	me._go_down()
	for i in 30:
		await physics_frame
	var smelt: float = z._beh._empty_t
	me.dead = false
	me.hp = 3
	for i in 60:
		await physics_frame
	check("czuje krew: odliczanie od nowa, a rusza, gdy leżący wstał", smelt == 0.0 and not z._beh.carrying and z._beh._empty_t > 0.6 and z._beh._empty_t < 1.1,
		"%.1f s, potem %.1f s" % [smelt, z._beh._empty_t])
	z._beh._empty_t = 200.0
	z._sp = 0
	check("ujawniony nie odchodzi", not z._beh.wants_out())
	z._beh._hide()
	var pick := get_nodes_in_group("pickups").size()
	var t := 0.0
	while is_instance_valid(z) and not z.is_queued_for_deletion() and t < 100.0:
		await physics_frame
		t += 1.0 / 60.0
		me.hp = 3
		dir._cleanup([me], 1.0 / 60.0)
	check("ukryty obok gracza na nogach odchodzi po 90 s", t > 89.5 and t < 90.5, "%.1f s" % t)
	await process_frame
	await process_frame
	check("po odejściu: nie ma go, miejsce grupy i elity wolne, bez łupu", _zercas().is_empty() and dir.live_groups() == 0 and dir.count_elites() == 0
		and get_nodes_in_group("pickups").size() == pick, "%d, %d, łup %d→%d" % [dir.live_groups(), dir.count_elites(), pick, get_nodes_in_group("pickups").size()])

func _spec() -> void:
	var el: Dictionary = Enemy3D.SPEC["zerca"].get("eye_light", {})
	check("światło oczu krótkie i bez mgły", float(el.get("range", 9.0)) <= 1.1 and float(el.get("fog", 1.0)) == 0.0)
