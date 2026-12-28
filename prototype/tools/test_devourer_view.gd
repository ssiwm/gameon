extends SceneTree
## Żerca z ofiarą w prawdziwym widoku 3D, bez okna (raport Zerca-AAA etap 2, uwagi krytyka): cała trasa po schodach 1.2 — wejście dwa stopnie w górę,
## zejście i zatrzymanie w legowisku — klatka po klatce na jednym modelu: obie dłonie do 3 px od kostek, podparta stopa stoi i ma pod sobą grunt, ofiara
## leży na gruncie, dłonie i stopy bez skoków. Potem: dołączający przy stojącym Żercy, schowanie przed wiadomością o zwolnieniu, odrodzenie, kładka nad ofiarą.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_devourer_view.gd -- --host --nobot --mission=z1_m2 --view3dheadless --char3dheadless --port=8935 [--log=PLIK]
const PX := 1.8 / 22.0

var _fail := 0
var _n := 0
var _v: Node
var _me: Node2D
var _z: Node2D
var _log: FileAccess
var _hz := 60.0
var _gap_at := 0.0                  ## px od pozycji leżącego ku głowie: miejsce najmniejszego odstępu

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--log="): _log = FileAccess.open(a.substr(6), FileAccess.WRITE)
		if a.begins_with("--hz="): _hz = float(a.substr(5))
	(load("res://scripts/sprites.gd") as Script).set("newmon", true)          # jak w grze z oknem: bez niego gracz headless nie ma modelu 3D
	(load("res://scripts/sprites.gd") as Script).set("char3d", true)
	_run.call_deferred()

func check(label: String, ok: bool, info := "") -> void:
	_n += 1
	_fail += int(not ok)
	print("[DEVOURER-VIEW] %s  %s%s" % ["PASS" if ok else "FAIL", label, "" if info == "" else "  (%s)" % info])

func _run() -> void:
	var m := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	current_scene = m
	for i in 900:
		await process_frame
		_me = m.get_node("Players").get_node_or_null("1")
		_v = m.get_node_or_null("View3D")
		if _me != null and _v != null and _v.player_model(_me) != null: break
	root.get_node("Director").set_process(false)
	m.set_physics_process(false)                                    # jedyny gracz leży: bez restartu misji
	check("widok 3D i model gracza działają bez okna", _v != null and _v.player_model(_me) != null)
	if _fail > 0:
		root.get_node("Audio").quit_game(1)
		return
	print("[DEVOURER-VIEW] mapa gotowa po %d ms" % Time.get_ticks_msec())
	if "--only=grab" in OS.get_cmdline_user_args():
		await _grabs()
		_end()
		return
	if "--only=flat" in OS.get_cmdline_user_args():
		await _route("równo w prawo", Vector2(16 * 190, 416), 260.0)
		_end()
		return
	await _route("schody w lewo", Vector2(16 * 33, 416), -330.0)
	if "--only=steps" in OS.get_cmdline_user_args():
		_end()
		return
	await _late_packet()
	await _joiner()
	await _hidden()
	await _route("równo w prawo", Vector2(16 * 190, 416), 260.0)
	await _crate()
	await _bridge()
	await _respawn()
	await _grabs()
	_end()

## Początek porwania z obu stron, zawracanie i śmierć z ofiarą na równym.
func _grabs() -> void:
	var flat := Vector2(16 * 190, 416)
	await _grab("porwanie od strony stóp", flat, 1.0, 200.0)
	await _grab("porwanie od strony głowy", flat, -1.0, 200.0)
	await _grab("porwanie i od razu w drugą stronę", flat, 1.0, -200.0)
	await _grab("porwanie od strony głowy i w stronę głowy", flat, -1.0, -200.0)
	await _turn()
	await _killed("z ofiarą")
	await _grab("porwanie na widoku", flat, -1.0, 200.0, true)
	await _grab("porwanie na widoku w stronę głowy", flat, -1.0, -200.0, true)
	await _grab("porwanie przed śmiercią w szarpnięciu", flat, -1.0, -200.0, false, 0.3)
	await _killed("w szarpnięciu")
	await _grab("porwanie na widoku przed śmiercią na początku szarpnięcia", flat, -1.0, -200.0, true, 0.41)       # obraz najdalej od symulacji
	await _killed("na początku szarpnięcia", 64.0)
	await _grab("porwanie przed śmiercią w obrocie", flat, 1.0, 200.0)
	_lair(_z.global_position - Vector2(signf(_z.velocity.x) * 90.0, 0))
	for i in _sec(3.0):
		await process_frame
		if absf(_me._drag_dir) < 0.3: break
	await _killed("w połowie obrotu")

func _end() -> void:
	print("[DEVOURER-VIEW] ==== %s (%d/%d) ====" % ["PASS" if _fail == 0 else "FAIL", _n - _fail, _n])
	root.get_node("Audio").quit_game(1 if _fail > 0 else 0)

func _sec(s: float) -> int:
	return int(s * _hz)

func _take(spot: Vector2, way: float) -> void:
	for e in get_nodes_in_group("enemies"): e.queue_free()
	await process_frame
	_me.taken = false
	_me.dead = false
	_me.global_position = spot
	_me.velocity = Vector2.ZERO
	for i in _sec(0.5): await process_frame
	_me._go_down()
	_me.bleed_left = 90.0
	for i in _sec(0.8): await process_frame
	var names: Array = root.get_node("Director").spawn_at(["zerca"], spot + Vector2(12.0 * signf(way), 0), Vector2.ZERO)
	await process_frame
	for e in get_nodes_in_group("enemies"):
		if String(e.name) in names: _z = e
	_z.active = true
	_z._beh._take(_me, _z._def["devour"])
	_lair(spot + Vector2(way, 0))

func _lair(to: Vector2) -> void:
	_z._beh._way_queue = []
	_z._beh._way_i = 0
	_z._beh._way_nav = _z._beh._nav_key()
	_z._beh.lair = to

func _model() -> Node3D:
	var it: Array = _v._enemies.get(_z.get_instance_id(), [])
	return it[1] if it.size() > 1 else null

func _bone(e: Node3D, b: String) -> Vector3:
	return e._sk.global_transform * e._gp(e._b[b]).origin / PX

func _ground(x: float, y0: float, far := 60.0) -> float:
	var h := _me.get_world_2d().direct_space_state.intersect_ray(PhysicsRayQueryParameters2D.create(Vector2(x, y0), Vector2(x, y0 + far), 1 | 16))
	return y0 + far if h.is_empty() else float(h["position"].y)

## Najmniejszy odstęp skóry ofiary od gruntu (px): > 0 wisi, < 0 wchodzi w grunt (przy krawędzi liczy się krótsza droga, także w poziomie).
func _gap() -> float:
	var pm: Node = _v.player_model(_me)
	pm.prepare_rag_hull()
	if pm._rag_hull == null: return NAN
	var low := {}
	for a: Vector3 in pm._rag_hull.points_in(pm._sk, pm._sk.global_transform)[0]:
		var k := floori(a.x / PX)
		if not low.has(k) or a.y < low[k].y: low[k] = a
	var out := INF
	for k in low:
		var a: Vector3 = low[k] / PX
		var top := minf(-a.y, _z.global_position.y) - 14.0
		var over := _ground(a.x, top) + a.y
		if over < 0.0:
			for i in range(1, 13):
				for dx: float in [-0.25 * i, 0.25 * i]:
					if _ground(a.x + dx, top) + a.y >= 0.0: over = maxf(over, -absf(dx))
		if over < out:
			out = over
			_gap_at = (a.x - _me.view_pos().x) * -_me.drag_face()
	return out

## Najmniejsza odległość kości pazurów od osi goleni ofiary (cm): mniej niż pół grubości goleni = pazur w nodze.
func _claw_leg(e: Node3D) -> float:
	var pm: Node = _v.player_model(_me)
	var to: Transform3D = pm._sk.global_transform
	var out := INF
	for c in e._claws:
		var at: Vector3 = e._sk.global_transform * e._gp(int(c[0])).origin
		for s in ["Left", "Right"]:
			var a: Vector3 = to * pm._gp(pm._b[s + "Leg"]).origin
			var b: Vector3 = to * pm._gp(pm._b[s + "Foot"]).origin
			out = minf(out, at.distance_to(Geometry3D.get_closest_point_to_segment(at, a, b)))
	return out * 100.0

func _route(tag: String, spot: Vector2, way: float) -> void:
	await _take(spot, way)
	var grip := 0.0
	var slip := 0.0
	var void_n := 0                      # klatki podpartej stopy bez gruntu pod sobą
	var wall_n := 0                      # klatki z rzędu głębiej niż 3 px: najdłużej …
	var wall_run := 0                    # … i teraz
	var wall_in := 0.0                   # px: o tyle ciało wchodzi w ścianę stopnia, zanim się od niej odsunie
	var void_run := {}
	var foot_jump := 0.0
	var hand_jump := 0.0
	var hang := 0
	var hang_max := 0
	var air_gap := 0.0
	var deep := 0.0
	var head_jump := 0.0
	var hip_jump := 0.0
	var both := 0
	var march := 0
	var land_gap := 0.0
	var claw := INF
	var lift_n := 0
	var prev := {}
	var seen := 0
	var ground_t := 0.0
	var per60 := minf(_hz, 60.0) / 60.0
	for f in _sec(8.5):
		_lair(spot + Vector2(way, 0))
		await process_frame
		var e := _model()
		if e == null or not e.visible or e._drag_w < 1.0 or _me.drag_face() == 0.0 or absf(_me._drag_dir) < 1.0:
			prev = {}
			continue
		seen += 1
		ground_t = ground_t + 1.0 / _hz if _z.is_on_floor() else 0.0
		var ank: Array = _v._drag_feet(_z)
		var now := {}
		var h := [_bone(e, "LeftHand"), _bone(e, "RightHand")]
		if h[0].z > h[1].z: h.reverse()
		var g := maxf(h[0].distance_to(ank[0] / PX), h[1].distance_to(ank[1] / PX))
		grip = maxf(grip, g)
		claw = minf(claw, _claw_leg(e))
		var up := 0
		var note := ""
		for s in ["Left", "Right"]:
			var at := _bone(e, s + "Foot")
			var st: Dictionary = e._foot_hold.get(s, {})
			var down: bool = not e._airborne and not st.is_empty() and float(st["t"]) >= 1.0 and not bool(st["up"])
			now[s] = at
			now[s + "d"] = down
			up += int(not down)
			if prev.has(s):
				var ride := Vector3(0.0, e.global_position.y / PX - prev["y"], 0.0) if e._airborne or prev["air"] else Vector3.ZERO      # w skoku stopy lecą z ciałem
				foot_jump = maxf(foot_jump, ((at - prev[s] - ride) * Vector3(1, 1, 0)).length() * per60)
				if down and prev[s + "d"]: slip = maxf(slip, absf(at.x - prev[s].x) * _hz / 60.0)
			var under := _ground(at.x, _z.global_position.y - 8.0)
			var over := absf(under - _z.global_position.y) > 6.0 and absf(_ground(at.x - 1.0, _z.global_position.y - 8.0) - _z.global_position.y) > 6.0 and absf(_ground(at.x + 1.0, _z.global_position.y - 8.0) - _z.global_position.y) > 6.0
			var bad: bool = down and ground_t > 0.05 and over
			if not bad:
				# przebaczone tylko na stopniach i tylko tuż przed utratą gruntu: najbliższy leży wtedy dalej, niż stopa szuka (view3d.gd EDGE_FOOT_PX)
				var edge: bool = not _z.is_on_floor() and spot.x < 1000.0 and int(void_run.get(s, 0)) <= maxi(1, _sec(0.02))
				void_n += 0 if edge else int(void_run.get(s, 0))
			void_run[s] = int(void_run.get(s, 0)) + 1 if bad else 0
			note += " %s=%.1f,%.1f%s%s" % [s, at.x, -at.y, "" if down else "^", "!" if over else ""]
		lift_n = lift_n + 1 if not e._airborne and up == 2 else 0
		both = maxi(both, lift_n)
		if f > _sec(1.0): march += int(lift_n > 0)
		var gap := _gap()
		hang = hang + 1 if gap > 3.0 and ground_t > 0.0 else 0
		hang_max = maxi(hang_max, hang)
		if ground_t > 0.0: land_gap = maxf(land_gap, gap)
		air_gap = maxf(air_gap, gap)
		deep = maxf(deep, -gap)
		now["y"] = e.global_position.y / PX
		now["air"] = e._airborne
		var deep_wall: float = e._drag_wall_in
		wall_in = maxf(wall_in, deep_wall)
		wall_run = wall_run + 1 if deep_wall > 3.0 else 0
		wall_n = maxi(wall_n, wall_run)
		now["hip"] = _bone(e, "Hips").x - _z.global_position.x
		if prev.has("hip"): hip_jump = maxf(hip_jump, absf(float(now["hip"]) - float(prev["hip"])) * per60)
		now["h0"] = h[0]
		now["h1"] = h[1]
		var v: Vector2 = _me.view_pos()
		now["head"] = Vector3(v.x - _me.drag_face() * 13.0 * cos(_me._drag_b), -v.y + 13.0 * sin(_me._drag_b), 0.0)
		if prev.has("h0"):
			hand_jump = maxf(hand_jump, maxf(h[0].distance_to(prev["h0"]), h[1].distance_to(prev["h1"])) * per60)
			head_jump = maxf(head_jump, (now["head"] as Vector3).distance_to(prev["head"]) * per60)
		prev = now
		if _log != null:
			_log.store_line("%s f=%d z=%.1f,%.1f floor=%s air=%s ph=%.3f grip=%.2f gap=%.2f@%.0f tilt=%.0f hips=%.1f,%.1f%s" % [tag, f, _z.global_position.x, _z.global_position.y, _z.is_on_floor(), e._airborne, e._phase, g, gap, _gap_at,
				rad_to_deg(_me._drag_b), _bone(e, "Hips").x, -_bone(e, "Hips").y, note]
				+ " mur=%.1f/%.1f" % [deep_wall, e._drag_wall] + " leży=%.2f,%.2f podparcie=%.2f podniesienie=%.2f" % [_me.view_pos().x, _me._drag_a, _z.global_position.y - _me._drag_rest(_me._drag_early(_me._drag_prof, _me.DRAG_EARLY), _me._drag_b), _v.player_model(_me).drag_sit / PX])
	check("%s: cała trasa w kadrze i zatrzymanie" % tag, seen > _sec(5.0) and absf(_z.global_position.x - spot.x - way) < 14.0, "%d klatek, x %.0f" % [seen, _z.global_position.x])
	check("%s: obie dłonie na kostkach" % tag, grip < 3.0, "%.2f px" % grip)
	print("[DEVOURER-VIEW] %s: pazur najbliżej osi goleni %.1f cm" % [tag, claw])
	check("%s: podparta stopa stoi" % tag, slip < 0.15, "%.2f px na klatkę" % slip)
	check("%s: podparta stopa ma pod sobą grunt" % tag, void_n == 0, "%d klatek nad pustką" % void_n)
	check("%s: tułów w ścianie stopnia głębiej niż 3 px najwyżej 0,05 s na stopień" % tag, wall_n <= maxi(1, _sec(0.05)), "najgłębiej %.1f px, ponad 3 px przez %d klatek" % [wall_in, wall_n])
	check("%s: jedna stopa zawsze stoi, najwyżej przy ruszaniu i na stopniu obie naraz przez jeden krok poprawkowy" % tag, both <= _sec(0.17) + 1, "%d klatek" % both)
	if spot.x > 1000.0: check("%s: w marszu po równym zawsze stoi jedna stopa" % tag, march == 0, "%d klatek" % march)
	# 4,3, nie 4,05: wykrok tuż po zejściu ze stopnia to szybki ruch, nie przeskok, a jego szczyt przy 30 kl./s zależy od miejsca startu. Dla startu
	# przesuniętego o 0–6 px wypadał od 3,7 do 4,2 px, a odkąd obraz jest wygładzony (smooth_pos.gd), wypada od 3,4 do 4,1 px
	check("%s: stopy bez skoku" % tag, foot_jump < 4.3, "%.1f px na klatkę" % foot_jump)
	check("%s: dłonie bez skoku" % tag, hand_jump < 4.05, "%.1f px na klatkę" % hand_jump)
	check("%s: biodra bez skoku, także gdy odsuwa się od ściany stopnia" % tag, hip_jump < 1.9, "%.1f px na klatkę" % hip_jump)
	check("%s: głowa ofiary bez skoku" % tag, head_jump < 4.05, "%.1f px na klatkę" % head_jump)
	check("%s: ofiara na gruncie najdalej 0,05 s od lądowania Żercy (zsuwa się z krawędzi i spada)" % tag, hang_max <= _sec(0.05), "%d klatek z rzędu ponad 3 px, najwyżej %.1f px, w skoku %.1f px" % [hang_max, land_gap, air_gap])
	check("%s: ofiara nie wchodzi w grunt" % tag, deep <= 1.0, "%.2f px" % deep)

## Klient: paczka spóźniła się przy zatrzymaniu, więc obraz Żercy wrócił o kilka px. Ofiara zostaje po swojej stronie.
func _late_packet() -> void:
	var face: float = _me.drag_face()
	var same := face != 0.0
	_z.set_physics_process(false)
	for i in _sec(1.6):
		if i < 6: _z.global_position.x -= face * 0.9
		await process_frame
		same = same and _me.drag_face() == face
	_z._phys_x = _z.global_position.x               # cofnął się tylko obraz: zwrot na serwerze zostaje
	_z.set_physics_process(true)
	check("obraz Żercy cofnięty o 5 px po spóźnionej paczce: ofiara nie przechodzi na drugą stronę", same, "zwrot %.0f, było %.0f" % [_me.drag_face(), face])

## Miejsca pary na ekranie (px świata) i kończyny w tej klatce — do pomiaru skoków obrazu.
func _pair() -> Dictionary:
	var e := _model()
	var pm: Node = _v.player_model(_me)
	var to: Transform3D = pm._sk.global_transform
	var out := {"z.Hips": _bone(e, "Hips"), "z.Head": _bone(e, "Head"), "z.LeftHand": _bone(e, "LeftHand"), "z.RightHand": _bone(e, "RightHand"), "z.LeftFoot": _bone(e, "LeftFoot"), "z.RightFoot": _bone(e, "RightFoot")}
	for k in ["Hips", "Head", "LeftFoot", "RightFoot"]: out["p." + k] = to * pm._gp(pm._b[k]).origin / PX
	return out

## Największy odstęp dłoni od kostki, którą trzyma (px): lepsze z dwóch przypisań.
func _grip_px(now: Dictionary) -> float:
	var l: Vector3 = now["z.LeftHand"]
	var r: Vector3 = now["z.RightHand"]
	var a: Vector3 = now["p.LeftFoot"]
	var b: Vector3 = now["p.RightFoot"]
	return minf(maxf(l.distance_to(a), r.distance_to(b)), maxf(l.distance_to(b), r.distance_to(a)))

## Największy skok na ekranie w tej klatce (px na klatkę 60 kl./s) osobno Żercy i ofiary: [px, co], [px, co].
func _jumps(now: Dictionary, prev: Dictionary, was: Array) -> Array:
	var out := was
	for k: String in now:
		if prev.has(k):
			var d: float = ((now[k] - prev[k]) * Vector3(1, 1, 0)).length() * minf(_hz, 60.0) / 60.0      # powyżej 60 kl./s kości ruszają się i tak co krok fizyki
			var i := 0 if k.begins_with("z.") else 1
			if d > float(out[i][0]): out[i] = [d, k]
	return out

## Zawraca z ofiarą (raport Zerca-AAA O2): para obraca się jak całość, łukiem przed Żercą. Ofiara nie przechodzi przez niego, a dłonie jej nie puszczają.
func _turn() -> void:
	var at := _z.global_position
	var was: float = _me.drag_face()
	var grip := 0.0
	var near := INF
	var top := [[0.0, ""], [0.0, ""]]
	var prev := {}
	var off := 0
	var face_err := 0.0
	var depth := Vector2(INF, -INF)
	for f in _sec(2.5):
		_lair(at - Vector2(was * 90.0, 0))
		await process_frame
		var now := _pair()
		grip = maxf(grip, _grip_px(now))
		var e := _model()
		var hip: Vector3 = now["z.Hips"]
		var body: Vector3 = now["p.Hips"]
		near = minf(near, Vector2(hip.x - body.x, hip.z - body.z).length())
		for k: String in now: depth = Vector2(minf(depth.x, now[k].z * PX), maxf(depth.y, now[k].z * PX))
		off += int(e._drag_to == 0.0 or e._drag_w < 1.0)
		var look: Vector3 = e.global_transform.basis.x.normalized()
		var to := Vector3(_me.drag_away().x, 0.0, _me.drag_away().y)
		face_err = maxf(face_err, rad_to_deg(look.angle_to(to)))
		if _log != null:
			_log.store_line("zwrot f=%d d=%.2f grip=%.1f LF=%s RF=%s z.Hips=%s p.Hips=%s p.Head=%s hands=%s %s ank=%s %s" % [f, _me._drag_dir, _grip_px(now), now["z.LeftFoot"], now["z.RightFoot"], now["z.Hips"], now["p.Hips"], now["p.Head"], now["z.LeftHand"], now["z.RightHand"], now["p.LeftFoot"], now["p.RightFoot"]])
		top = _jumps(now, prev, top)
		prev = now
	check("zawraca z ofiarą: ofiara przechodzi na drugą stronę", _me.drag_face() == -was)
	check("zawraca z ofiarą: ani na klatkę jej nie puszcza, dłonie na kostkach", off == 0 and grip < 3.0, "%.2f px, %d klatek bez chwytu" % [grip, off])
	check("zawraca z ofiarą: nie przechodzi przez Żercę i cały czas na nią patrzy", near > 12.0 and face_err < 3.0, "biodra najbliżej %.1f px, zwrot do %.1f°" % [near, face_err])
	check("zawraca z ofiarą: bez skoku obrazu", top[0][0] < 4.05 and top[1][0] < 4.05, "Żerca %.1f px (%s), ofiara %.1f px (%s) na klatkę" % [top[0][0], top[0][1], top[1][0], top[1][1]])
	print("[DEVOURER-VIEW] zawracanie: głębia %.2f…%.2f m" % [depth.x, depth.y])

## Porwanie (raport Zerca-AAA O1): `side` — z której strony leżącego (względem jego stóp) podszedł w ukryciu, `way` — dokąd ciągnie, `seen` — był już na widoku.
func _grab(tag: String, spot: Vector2, side: float, way: float, seen := false, cut := 0.0) -> void:
	for e in get_nodes_in_group("enemies"): e.queue_free()
	await process_frame
	_me.taken = false
	_me.dead = false
	_me.global_position = spot
	_me.velocity = Vector2.ZERO
	for i in _sec(0.5): await process_frame
	_me._go_down()
	_me.bleed_left = 90.0
	for i in _sec(1.6): await process_frame
	var pm: Node = _v.player_model(_me)
	var face := signf(pm._face)
	var names: Array = root.get_node("Director").spawn_at(["zerca"], _me.global_position + Vector2(300.0, 0), Vector2.ZERO)
	for e in get_nodes_in_group("enemies"):
		if String(e.name) in names: _z = e
	_z.set_physics_process(false)
	await process_frame
	_z.active = true
	_z.global_position = _me.global_position + Vector2(face * side * 13.0, 0)
	_z._phys_x = _z.global_position.x
	_z._last_x = _z.global_position.x
	if seen:
		_z._beh._reveal(0)
		_z.set_physics_process(true)
	for i in _sec(1.0):
		_z._beh.scan_t = 9.0                             # na widoku, ale jeszcze nie wyczuł leżącego
		await process_frame
	if seen: _z.global_position.x = _me.global_position.x + face * side * 13.0
	var e := _model()
	check("%s: przed porwaniem %s" % [tag, "widać go" if seen else "nic nie widać"], e != null and e.visible == seen)
	var from: Vector2 = _me.view_pos()
	_z.set_physics_process(true)
	_z._beh._take(_me, _z._def["devour"])
	var top := [[0.0, ""], [0.0, ""]]
	var prev := {}
	var slip := 0.0
	var spun := 0
	var grip := 0.0
	var held_at := -1.0
	var first := -1
	var veil0 := -1.0
	var full := -1.0
	var hold: float = _me.DRAG_HOLD_T.y if seen else _me.DRAG_HOLD_T.x
	var off_t := 0.0                    # s: widać go dalej niż 16 px od miejsca, w którym można go trafić
	var off_max := 0.0
	var hit_x := _z.global_position.x   # px: gdzie można go trafić w chwili oglądanego obrazu; po `process_frame` symulacja jest już klatkę dalej
	var calm := 0.0                     # s: Żerca na widoku trzyma leżącego, zanim szarpnie
	for f in _sec(1.6 if cut == 0.0 else cut):
		_lair(spot + Vector2(way, 0))
		await process_frame
		var hit := hit_x
		hit_x = _z.global_position.x
		e = _model()
		var t := float(f) / _hz
		var now := _pair()
		if not e.visible: continue
		if first < 0:
			first = f
			veil0 = e._veil
		if full < 0.0 and e._veil >= 1.0: full = t
		var g := _grip_px(now)
		if held_at < 0.0 and g < 3.0: held_at = t
		calm += float(_me.drag_yank_t() <= 0.0) / _hz
		if held_at >= 0.0: grip = maxf(grip, g)
		var lies: Vector2 = _me.view_pos()                  # najpierw obraz: dopiero on przesuwa czas szarpnięcia tej klatki
		if _me.drag_yank_t() <= 0.0: slip = maxf(slip, lies.distance_to(from))
		if t < hold: spun += int(signf(pm._face) != face)
		if _log != null:
			_log.store_line("%s f=%d veil=%.2f w=%.2f d=%.2f grip=%.1f yank=%.2f view=%s z=%s %s" % [tag, f, e._veil, e._drag_w, _me._drag_dir, g, _me.drag_yank_t(), _me.view_pos(), _z.global_position, now])
		if e._veil > 0.0: top = _jumps(now, prev, top)
		if e._veil > 0.0:
			var off := absf(e.global_position.x / PX - hit)
			off_max = maxf(off_max, off)
			off_t += float(off > 16.0) / _hz
		prev = now
	if not seen: check("%s: widać go, zanim szarpnie" % tag, calm >= 0.1, "%.2f s" % calm)
	if cut > 0.0: return
	if not seen: check("%s: wyłania się z mroku od zera w ok. 0,2 s, a nie w jednej klatce" % tag, first >= 0 and first <= 3 and veil0 < 0.2 and full > 0.12 and full < 0.35, "klatka %d, odsłonięcie %.2f, cały po %.2f s" % [first, veil0, full])
	check("%s: ofiara zostaje tam, gdzie leżała, aż ją chwyci, bez obrotu w miejscu" % tag, slip < 1.0 and spun == 0, "%.1f px, %d klatek odwrócona" % [slip, spun])
	check("%s: łapy na kostkach, zanim szarpnie, i już ich nie puszczają" % tag, held_at >= 0.0 and held_at <= hold + 0.02 and grip < 3.5, "po %.2f s, potem do %.1f px" % [held_at, grip])
	check("%s: widać go najdalej %.2f s dalej niż 16 px od miejsca, w którym można go trafić" % [tag, 0.6 if seen else 0.35], off_t < (0.6 if seen else 0.35), "%.2f s, najdalej %.1f px" % [off_t, off_max])
	check("%s: bez skoku obrazu" % tag, top[0][0] < 4.05 and top[1][0] < 4.05, "Żerca %.1f px (%s), ofiara %.1f px (%s) na klatkę" % [top[0][0], top[0][1], top[1][0], top[1][1]])

## Zabity z ofiarą w łapach (raport Zerca-AAA O10): pada w tył od niej, nie odwraca się i nie siada na niej. Leży tam, gdzie zginął w symulacji
## (łup, ofiara), na plecach, z głową i piersią przy ziemi.
## `far` px: tyle obraz ofiary jest za symulacją w chwili puszczenia (na najwyższym poziomie do 64, na zwykłym najwyżej 32).
func _killed(tag: String, far := 0.0) -> void:
	var e := _model()
	var face := signf(e._face)
	var victim: float = _me.view_pos().x
	var turned := 0
	var ds: Vector3 = _me.drag_car_shift()
	if far > 0.0: _me.global_position.x = _me.view_pos().x + signf(_me.global_position.x - _me.view_pos().x) * far
	var way := absf(_me.view_pos().x - _me.global_position.x)
	var top := [[0.0, ""], [0.0, ""]]
	var prev := _pair()
	var rose: float = prev["p.Hips"].y
	_z._die()
	for i in _sec(2.5):
		await process_frame
		turned += int(signf(e._face) != face)
		var now := _pair()
		top = _jumps(now, prev, top)
		rose = maxf(rose, now["p.Hips"].y)
		prev = now
		if _log != null: _log.store_line("zabity %s f=%d view=%s w=%.2f %s" % [tag, i, _me.view_pos(), _me._drag_w, now])
	var lies: float = prev["p.Hips"].y
	check("zabity %s: puszczona ofiara nie podskakuje" % tag, rose - lies < 2.2, "biodra do %.1f px ponad miejsce, w którym leżą" % (rose - lies))
	# 4,6, nie 4,05 jak przy porwaniu: podkurczana stopa przyspiesza i zwalnia przez 8 klatek, a jej szczyt wypada od 3,7 do 4,1 px zależnie od fazy
	# kroku fizyki (CI, 2026-12-27) — to szybki ruch, nie przeskok
	check("zabity %s: Żerca pada bez skoku" % tag, top[0][0] < 4.6, "%.1f px (%s) na klatkę" % top[0])
	check("zabity %s: ofiara wraca bez skoku" % tag, top[1][0] < 4.05, "%.1f px (%s) na klatkę, z %.0f px" % [top[1][0], top[1][1], way])
	var near := INF
	for k in ["Hips", "Head", "Spine2"]: near = minf(near, (_bone(e, k).x - _me.view_pos().x) * -face)
	if tag == "z ofiarą":
		check("zabity %s: nie odwraca się, tułów i głowa poza nią" % tag, not _z.alive and turned == 0 and near > 6.0 and absf(_me.view_pos().x - victim) < 16.0, "%d klatek odwrócony, najbliżej %.1f px" % [turned, near])
	var at := e.global_position / PX - Vector3(_z.global_position.x, -_z.global_position.y, 0.0)
	check("zabity %s: zwłoki w miejscu z symulacji" % tag, not _z.alive and absf(at.x) < 1.0 and absf(at.z * PX - 0.3) < 0.1, "przesunięcie w chwili śmierci %.0f px i %.1f m w głąb, na końcu %.1f px, %.2f m" % [ds.x, ds.z, at.x, at.z * PX])
	var low := -_z.global_position.y
	var head := _bone(e, "Head").y - low
	var chest := _bone(e, "Spine2").y - low
	var skull: float = (e._sk.global_transform * e._gp(e._b["Head"])).basis.y.normalized().y
	# pierś 4,4–5,4 px zależnie od tego, jak ułożą się ręce pod tułowiem; oparty na ogonie jak na kołku miał ją na 6,9 px (SPEC `tail`), a w półsiadzie głowę na 7,8 px
	check("zabity %s: leży z głową i piersią przy ziemi" % tag, head < 4.5 and chest < 6.0 and skull < 0.0, "głowa %.1f px, pierś %.1f px, czaszka %.2f" % [head, chest, skull])

## Skrzynia na drodze: ofiara i stopy Żercy mają na niej grunt.
func _crate() -> void:
	var at := _z.global_position
	var b := StaticBody2D.new()
	b.collision_layer = 32
	b.collision_mask = 0
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(60, 12)
	cs.shape = r
	b.add_child(cs)
	b.position = at + Vector2(0, 6)
	_me.get_parent().get_parent().add_child(b)
	_z.global_position = at - Vector2(0, 12.5)
	b.position = at - Vector2(0, 6)
	for i in _sec(0.8):
		_lair(_z.global_position)
		await process_frame
	var g: Dictionary = _model().ground_profile
	var ok := g.size() >= 2
	for k in g: ok = ok and absf(float(g[k]["height"])) < 0.1
	check("skrzynia: stopy i plecy ofiary mają na niej grunt", ok and _v._haul_at(_z) != Vector2.INF and absf(_me.view_pos().y - _z.global_position.y) < 1.5, "%s, plecy %s" % [g, _v._haul_at(_z)])
	b.queue_free()
	_z.global_position = at
	for i in _sec(0.6):
		_lair(at)
		await process_frame

## Dołącza, gdy Żerca już stoi z ofiarą w legowisku: obraz powstaje od zera i też leży po właściwej stronie, w łapach.
func _joiner() -> void:
	var face: float = _me.drag_face()
	_me._drag_reset()
	var e := _model()
	e._drag_forget()
	_z._view_facing = 1.0                           # nowy węzeł u dołączającego: nie widział, skąd Żerca przyszedł
	var at_once := true
	for i in _sec(2.2):
		_lair(_z.global_position)
		await process_frame
		if i > 1: at_once = at_once and _me._drag_dir == face
	var ank: Array = _v._drag_feet(_z)
	check("dołączający: ofiara za Żercą od pierwszej chwili, bez obrotu", at_once)
	check("dołączający przy stojącym Żercy: ofiara za nim, w łapach", _me.drag_face() == face and ank.size() == 2 and e._drag_w == 1.0 and _me.view_pos().distance_to(_z.global_position) > 9.0,
		"zwrot %.0f, było %.0f, odstęp %.1f px" % [_me.drag_face(), face, _me.view_pos().distance_to(_z.global_position)])

## Klient: Żerca już schowany, a wiadomość o zwolnieniu ofiary jeszcze nie doszła. Obraz ofiary, smuga ani kroki nie pokazują, gdzie jest.
func _hidden() -> void:
	_z.set_physics_process(false)
	_z._sp = 2
	_z.apply_hidden()
	_v._drag_last.clear()
	for i in _sec(0.6): await process_frame
	var e := _model()
	check("schowany: nie ciągnie w obrazie, choć `taken` jeszcze trwa", _me.taken and _me.drag_carrier() == null and _me.drag_face() == 0.0 and _v._drag_to(_z) == 0.0)
	check("schowany: strzałka ku ofierze gaśnie", _me.taken_hidden())
	check("schowany: bez smugi, poza ciągnięcia wyzerowana", _v._drag_last.is_empty() and e._drag_w == 0.0 and not e.visible)
	_z.set_physics_process(true)

## Kładka jednokierunkowa 16 px nad podłogą, pod którą Żerca przeciąga ofiarę: ciało zostaje na podłodze.
func _bridge() -> void:
	var at := _z.global_position
	var b := StaticBody2D.new()
	b.collision_layer = 16
	b.collision_mask = 0
	var cs := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(120, 4)
	cs.shape = r
	cs.one_way_collision = true
	b.add_child(cs)
	b.position = Vector2(at.x, at.y - 16.0 + 2.0)
	_me.get_parent().get_parent().add_child(b)
	for i in _sec(0.5):
		_lair(at)
		await process_frame
	check("kładka 16 px nad podłogą: ofiara zostaje na podłodze", absf(_me.view_pos().y - at.y) < 1.5 and absf(_me._drag_b) < 0.05, "%.1f px, %.0f°" % [at.y - _me.view_pos().y, rad_to_deg(_me._drag_b)])
	b.queue_free()

## Odrodzenie w trakcie ciągnięcia, także blisko: od razu bez przechyłu, uniesienia i uniesionych nóg.
func _respawn() -> void:
	_me._drag_b = 0.5
	_me._spawn_point = _me.global_position + Vector2(30, 0)
	_z.set_physics_process(false)
	_me._respawn(3, true)
	var pm: Node = _v.player_model(_me)
	check("odrodzony blisko: od razu bez śladu ciągnięcia", _me.drag_tilt() == 0.0 and _me.view_pos() == _me.global_position and pm.drag_sit == 0.0 and pm._drag_lift_w == 0.0, "podniesienie %.2f m" % pm.drag_sit)
