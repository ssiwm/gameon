extends SceneTree
## Ślepiec: ruch modelu w widoku 3D (raport Slepiec-AAA etap 1, 1.7.990; enemy3d.gd SPEC `crash`, `gait_vary`, `backs`, `spring_caps`).
## Uderzenie w ścianę: ciało staje w kilku klatkach z dłońmi na murze, potem trzyma się za czaszkę na ugiętych nogach, nic nie wchodzi w podłogę ani
## w ścianę, a wyjście z ogłuszenia nie skacze. Szarża gra własną pozę (dłonie przed ciałem), nie szybszy marsz. Krok w tył od gracza cofa fazę kroku.
## Dwa Ślepce nie idą krok w krok. Łachman leży na plecach: odstaje od ich linii (mierzone skórą i kośćmi), nie sterczy i nie przechodzi na przód ciała,
## także po zderzeniu i zwrotach. Pion nie jest tu miarą: plecy są pochylone, więc pionowy płat wchodziłby w tułów.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_slepiec_motion.gd     → ostatni wiersz: [SLEPIEC-MOTION] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const WALL := 0.52                  ## m od osi ciała do lica ściany (połowa ciała 6 px)
const RAGS := 5
const SPINE := ["Hips", "Spine", "Spine1", "Spine2", "Neck"]
var _fails := 0

func _ok(cond: bool, msg: String) -> void:
	print("[SLEPIEC-MOTION] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(seed_no := 11) -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", seed_no)
	if not e.setup("slepiec"):
		_ok(false, "setup slepiec")
	return e

## Jedna klatka jak w view3d.gd `_sync_enemies`: `vx` px/s ze znakiem (dodatnia w prawo), `flip` — przodem w lewo.
func _step(e: Node3D, anim: String, vx := 0.0, sp := 0, flip := false) -> void:
	e.position.x += vx * PX * DT
	e.motion_context({"grounded": true, "rest": false, "alive": true})
	e.pose(DT, anim, flip, Color.WHITE, 0.0, 1, true, 0.0, sp, false, absf(vx), absf(vx) * DT)

func _go(e: Node3D, secs: float, anim: String, vx := 0.0, sp := 0, flip := false) -> void:
	for i in int(round(secs / DT)):
		_step(e, anim, vx, sp, flip)

func _bone(e: Node3D, name: String) -> Vector3:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var i: int = b[name] if b.has(name) else sk.find_bone(name)
	return sk.global_transform * sk.get_bone_global_pose(i).origin - e.global_position

func _lowest(e: Node3D) -> float:
	var low := INF
	for n in ["RightHand", "LeftHand", "RightFoot", "LeftFoot", "Head", "Hips"]:
		low = minf(low, _bone(e, n).y)
	return low

func _hands_x(e: Node3D) -> float:
	return (_bone(e, "RightHand").x + _bone(e, "LeftHand").x) * 0.5

func _initialize() -> void:
	Engine.max_fps = 60
	_run.call_deferred()

func _run() -> void:
	_crash()
	_charge()
	_back()
	_pair()
	_rag_skin()
	await _rag()
	print("[SLEPIEC-MOTION] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _crash() -> void:
	var dur := float((EnemyDefs.DEFS["slepiec"]["lunge"] as Dictionary)["crash"])
	var e := _make()
	_go(e, 1.0, "idle")
	var head0 := _bone(e, "Head").y
	_go(e, 0.5, "run", 168.0)
	var reach := -INF              # dłonie na murze w pierwszych 0,12 s
	var wall := -INF               # najdalszy punkt ciała w stronę muru (m od osi; odbicie odsuwa ciało)
	var hold := INF                # dłonie przy czaszce
	var low := INF
	var dip := INF
	var jump := 0.0                # największy ruch głowy i dłoni w klatce po pierwszych 0,07 s
	var full := INF                # s, po których poza ogłuszenia ma pełną wagę
	var back := 0.0
	var v := -70.0
	var was := {}
	for i in int(round((dur + 0.4) / DT)):
		var t := (i + 1) * DT
		var stunned := t <= dur
		_step(e, "idle", v if stunned else 0.0, 4 if stunned else 0)
		back += absf(v) * PX * DT if stunned else 0.0
		v = move_toward(v, 0.0, 420.0 * DT)
		if float((e.get("_w") as Dictionary).get("stun", 0.0)) > 0.99:
			full = minf(full, t)
		if t < 0.12:
			reach = maxf(reach, _hands_x(e))
		for n in ["RightHand", "LeftHand", "Head"]:
			var p := _bone(e, n)
			if stunned and t > 0.07:                    # wcześniej pazury z szarży dopiero się na nim rozpłaszczają
				wall = maxf(wall, p.x - back)
			if was.has(n) and t > 0.07:
				jump = maxf(jump, p.distance_to(was[n]))
			was[n] = p
		if t > 0.45 and t < dur - 0.25:
			hold = minf(hold, maxf(_bone(e, "RightHand").distance_to(_bone(e, "Head")), _bone(e, "LeftHand").distance_to(_bone(e, "Head"))))
			dip = minf(dip, _bone(e, "Head").y)
		low = minf(low, _lowest(e))
	_ok(full <= 0.07, "uderzenie: poza pełna po %.3f s (≤ 0,07)" % full)
	_ok(reach > 0.30, "uderzenie: dłonie na murze, %.2f m przed osią ciała" % reach)
	_ok(wall < WALL, "uderzenie: po 0,07 s dłonie i głowa nie wchodzą w mur (najdalej %.2f m, lico %.2f)" % [wall, WALL])
	_ok(hold < 0.42, "ogłuszenie: obie dłonie przy czaszce (%.2f m)" % hold)
	_ok(dip < head0 - 0.12, "ogłuszenie: stoi na ugiętych nogach (głowa %.2f m, w postoju %.2f)" % [dip, head0])
	_ok(low > -0.02, "ogłuszenie: nic nie wchodzi w podłogę (%.3f m)" % low)
	_ok(jump < 0.13, "ogłuszenie i wyjście z niego bez skoku pozy (najwyżej %.3f m w klatce)" % jump)
	_ok(float((e.get("_w") as Dictionary).get("stun", 0.0)) < 0.1, "po ogłuszeniu poza wygasa")
	e.free()

func _charge() -> void:
	var a := _make()
	var b := _make()
	_go(a, 0.6, "run", 168.0)
	_go(b, 0.6, "walk", 168.0)
	var run := 0.0
	var walk := 0.0
	for i in 40:
		_step(a, "run", 168.0)
		_step(b, "walk", 168.0)
		run += _hands_x(a) / 40.0
		walk += _hands_x(b) / 40.0
	_ok(String(a.get("_clip")) != "walk" and absf(run - walk) > 0.08, "szarża ma własną pozę: dłonie średnio %.2f m przed osią (w marszu %.2f)" % [run, walk])
	a.free()
	b.free()

func _back() -> void:
	var e := _make()
	_go(e, 0.3, "idle")
	var ph := float(e.get("_phase"))
	_go(e, 0.3, "walk", -40.0)
	_ok(float(e.get("_phase")) < ph - 0.2, "krok w tył przodem do gracza: faza kroku się cofa (%.2f)" % (float(e.get("_phase")) - ph))
	ph = float(e.get("_phase"))
	_go(e, 0.3, "walk", 40.0)
	_ok(float(e.get("_phase")) > ph + 0.2, "krok w przód: faza rośnie (%.2f)" % (float(e.get("_phase")) - ph))
	e.free()

func _pair() -> void:
	var near := 0
	for i in 12:
		var a := _make(hash("Wander%d" % i) & 0x7fffffff)
		var b := _make(hash("Wander%d" % (i + 1)) & 0x7fffffff)
		var d := absf(angle_difference(float(a.get("_phase")), float(b.get("_phase"))))
		near += 1 if d < 0.35 else 0
		a.free()
		b.free()
	_ok(near <= 3, "pary wędrowców: zgodny krok (faza bliżej niż 20°) w %d z 12 par" % near)
	var gap := INF
	for i in 6:
		var z: Array[float] = []
		for k in 2:
			var e := _make(i)
			e.set("pack_no", i + k)
			z.append(float(e.call("lane_step", {}, 0.0, 0, false)))
			e.free()
		gap = minf(gap, absf(z[0] - z[1]))
	_ok(gap >= 0.25, "pary wędrowców: przy graczu stoją obok siebie w głębi, nie jeden w drugim (%.2f m, ≥ 0,25)" % gap)

## Końce dwóch strzępów z tyłu (do 0,98 m nad ziemią modelu) należą do łachmana. Do 1.7.970 maska wag je ucinała i zostawały przy ramionach
## (`rig_secondary.py`, `tips`): przy ruchu ręki odrywały się od płata i sterczały w powietrzu, choć kości łachmana wisiały dobrze.
func _rag_skin() -> void:
	var e := _make()
	var n := 0
	var bad := 0
	for node in e.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null:
			continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var k := bo.size() / v.size()
			for i in v.size():
				if v[i].x < -0.17 or v[i].x > -0.125 or absf(v[i].z) < 0.10 or absf(v[i].z) > 0.20 or v[i].y < 0.96 or v[i].y > 1.10:
					continue
				var rag := 0.0
				for j in k:
					if String(mi.skin.get_bind_name(bo[i * k + j])).begins_with("rag_"):
						rag += we[i * k + j]
				n += 1
				bad += 1 if rag < 0.9 else 0
	e.free()
	_ok(n >= 100 and bad == 0, "łachman: końce strzępów w całości na jego kościach (%d wierzchołków, %d przy innych kościach)" % [n, bad])

## Łachman po gwałtownym ruchu: szarża, uderzenie w ścianę i dwa zwroty. Bez płaszczyzny pleców (`spring_back`) płaty przelatywały przez tułów,
## zaczepiały się z przodu o biodra i sterczały poziomo jeszcze po 2 s postoju.
func _rag_after(e: Node3D, now: Dictionary) -> void:
	var v := 0.0
	for f in 260:
		var t := f * DT
		if t < 0.5:
			_step(e, "run", -168.0, 0, true)
		elif t < 1.4:
			v = 70.0 if v == 0.0 else move_toward(v, 0.0, 420.0 * DT)
			_step(e, "idle", v, 4, true)
		else:
			_step(e, "idle", 0.0, 0, t < 1.6 or t > 1.9)      # zwrot tam i z powrotem
		await process_frame
	var worst := 0.0
	var side := INF
	for f in 30:
		_step(e, "idle", 0.0, 0, true)
		await process_frame
		var back := e.global_transform.basis * Vector3.LEFT
		var mid := _spine(now, "Spine")
		for r in RAGS:
			var a: Transform3D = now["rag_%d_1" % (r + 1)]
			var b: Transform3D = now["rag_%d_2" % (r + 1)]
			var tip := b.origin + b.basis.orthonormalized() * Vector3.UP * 0.14 * b.basis.get_scale().y
			worst = maxf(worst, _off_back(now, a.origin, tip))
			side = minf(side, (tip - mid).dot(back))
	_ok(worst <= 30.0, "łachman po zderzeniu i zwrotach: płaty na plecach, odstają najwyżej %.0f° (≤ 30)" % worst)
	_ok(side > 0.0, "łachman po zderzeniu i zwrotach: wszystkie płaty za plecami (najbliżej %.2f m od osi)" % side)

## ° między płatem (od nasady do końca) a linią pleców (kark → biodra).
func _off_back(now: Dictionary, from: Vector3, tip: Vector3) -> float:
	return rad_to_deg((_spine(now, "Hips") - _spine(now, "Spine2")).angle_to(tip - from))

func _spine(now: Dictionary, s: String) -> Vector3:
	for n: String in now:
		if n.ends_with("_" + s) or n.ends_with(":" + s) or n == s:
			return (now[n] as Transform3D).origin
	return Vector3.ZERO

func _rag() -> void:
	var e := _make()
	var sk: Skeleton3D = e.get("_sk")
	var now := {}
	sk.skeleton_updated.connect(func() -> void:
		var g := sk.global_transform
		for i in sk.get_bone_count():
			var n := sk.get_bone_name(i)
			if n.begins_with("rag_") or n.get_slice("_", 1) in SPINE or n.get_slice(":", 1) in SPINE:
				now[n] = g * sk.get_bone_global_pose(i))
	for c: Array in [["postój", "idle", 0.0, 10.0, 20.0], ["marsz", "walk", 48.0, 20.0, 32.0], ["szarża", "run", 168.0, 20.0, 60.0], ["zamach", "windup", 0.0, 12.0, 22.0], ["cios", "strike", 0.0, 10.0, 24.0],
			["sen", "sleep", 0.0, 19.0, 28.0]]:
		var tilt: Array[float] = []
		var axis := INF
		if c[1] == "strike":                          # cios zaraz po zapowiedzi: całe 0,42 s klipu
			e.trigger("attack")
		for f in 75 if c[1] != "strike" else 25:
			_step(e, c[1] if c[1] != "strike" else "idle", c[2])
			await process_frame
			if f < 45 and c[1] != "strike":
				continue
			for r in RAGS:
				var a: Transform3D = now["rag_%d_1" % (r + 1)]
				var b: Transform3D = now["rag_%d_2" % (r + 1)]
				var tip := b.origin + b.basis.orthonormalized() * Vector3.UP * 0.14 * b.basis.get_scale().y
				tilt.append(_off_back(now, a.origin, tip))
				var spine := _spine(now, "Spine2") - _spine(now, "Hips")
				var behind := signf((b.origin - _spine(now, "Hips")).dot(e.global_transform.basis * Vector3(-spine.y, spine.x, 0.0)))      # prostopadle do pleców, w tył
				axis = minf(axis, behind * _axis(now, b.origin) / b.basis.get_scale().y)
		tilt.sort()
		var mid := tilt[tilt.size() / 2]
		_ok(mid <= float(c[3]) and tilt[-1] <= float(c[4]), "łachman, %s: odstaje od pleców o %.0f° (mediana ≤ %.0f), najwyżej %.0f° (≤ %.0f)" % [c[0], mid, c[3], tilt[-1], c[4]])
		_ok(axis > 0.05, "łachman, %s: środek płata za plecami, %.3f m modelu od ich osi (> 0,05)" % [c[0], axis])
	await _rag_after(e, now)
	e.free()

func _axis(now: Dictionary, p: Vector3) -> float:
	var ch: Array[Vector3] = []
	for s in SPINE:
		ch.append(_spine(now, s))
	var best := INF
	for i in ch.size() - 1:
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, ch[i], ch[i + 1])))
	return best
