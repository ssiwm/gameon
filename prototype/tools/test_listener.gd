extends SceneTree
## Podsłuchacz w widoku 3D (raport Podsluchacz-AAA, etap 1): czuwa od pierwszej chwili, w obu zwrotach tak samo — bliższe kamerze ucho wyżej
## i bliższa dłoń zawieszona; światło oczu tylko na aktorach, od początku zapowiedzi do końca krzyku; pod niskim stropem łokcie poniżej głowy
## i dłonie bez skoku przy śmierci; etap 2: uszy i oczy po usłyszeniu, uszy położone przed krzykiem, poza krzyku na całe pole; zwłoki bez światła i bez sylwetki w mroku. Pozy z kodu, bez sprężyn uszu (te mierzy `test_enemy_springs.gd`).
const Model := preload("res://scripts/enemy3d.gd")

var failed := 0

func _init() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("[LISTENER] ", "PASS " if ok else "FAIL ", what)
	if not ok:
		failed += 1

func _make(room := INF) -> Node3D:
	var model := Model.new()
	model.life_seed = 5                             # stałe ziarno oddechu i tików: próby różnią się tylko tym, co mierzą
	root.add_child(model)
	model.setup("podsluchacz")
	if is_finite(room):
		model.ceiling = func(_dx: float, _lim: float) -> float: return room
	return model

## Czuwanie przez `seconds` s; `flip` — zwrot w lewo.
func _calm(model: Node3D, seconds: float, fps := 60, flip := false) -> void:
	for i in roundi(seconds * fps):
		model.motion_context({"grounded": true})
		model.pose(1.0 / fps, "idle", flip, Color.WHITE)

func _at(model: Node3D, bone: String) -> Vector3:
	var sk: Skeleton3D = model._sk
	return sk.global_transform * sk.get_bone_global_pose(int(model._b.get(bone, sk.find_bone(bone)))).origin

func _run() -> void:
	# Skrypty zachowania korzystają z autoloadów, dostępnych dopiero po starcie drzewa.
	var enemy = load("res://scripts/enemy.gd").new()
	var behavior = load("res://scripts/enemy_listener.gd").new(enemy)
	check(behavior.anim("sleep", false) == "idle", "czuwanie przed pierwszą migawką")
	enemy.free()
	_watch()
	_lamp()
	_low()
	_hark()
	_shout()
	_eyes_in_sockets()
	if failed == 0:
		print("[LISTENER] PASS")
	quit(1 if failed else 0)

## Poza czuwania: świeży model na każdą próbę, żeby 30, 60 i 120 Hz mierzyły ten sam odcinek czasu.
func _watch() -> void:
	var tilt := {}
	for flip in [false, true]:
		for fps in [30, 60, 120]:
			var m := _make()
			_calm(m, 2.5, fps, flip)
			var ears := [_at(m, "ear_1_2"), _at(m, "ear_2_2")]
			if ears[0].z < ears[1].z:
				ears.reverse()                              # pierwsze — bliższe kamerze (z rośnie ku niej)
			var axis: Vector3 = ears[0] - ears[1]
			tilt[[flip, fps]] = rad_to_deg(asin(axis.normalized().y))
			var hands := [_at(m, "RightHand"), _at(m, "LeftHand")]
			if hands[0].z < hands[1].z:
				hands.reverse()
			var side := "w lewo" if flip else "w prawo"
			check(float(tilt[[flip, fps]]) > 9.0 and float(tilt[[flip, fps]]) < 32.0, "bliższe ucho wyżej, %s, %d Hz (%.1f°)" % [side, fps, tilt[[flip, fps]]])
			check((hands[0].y - hands[1].y) / Model.PX > 1.5, "bliższa dłoń zawieszona, %s, %d Hz (%.1f px)" % [side, fps, (hands[0].y - hands[1].y) / Model.PX])
			m.free()
		check(absf(tilt[[flip, 30]] - tilt[[flip, 120]]) < 2.0, "ten sam przechył przy 30 i 120 Hz (%.1f° / %.1f°)" % [tilt[[flip, 30]], tilt[[flip, 120]]])
	check(absf(tilt[[false, 60]] - tilt[[true, 60]]) < 6.0, "ten sam obraz w obu zwrotach (%.1f° / %.1f°)" % [tilt[[false, 60]], tilt[[true, 60]]])

func _sil(m: Node3D) -> float:
	return float((m._mats[0] as ShaderMaterial).get_shader_parameter("sil"))

func _lamp() -> void:
	var m := _make()
	m.eye_light_layers(1, 2)
	var lamp: OmniLight3D = m._eye_light
	check(lamp.omni_range <= 1.1 and lamp.light_volumetric_fog_energy == 0.0, "krótkie światło bez mgły")
	check(lamp.light_cull_mask & 1 == 0 and lamp.light_cull_mask & 2 != 0, "lampa omija świat i obejmuje aktorów")
	_calm(m, 1.0)
	check(not lamp.visible, "zgaszona lampa w czuwaniu")
	check(_sil(m) > 0.0 and _sil(m) <= 0.1, "sylwetka w mroku blisko reszty wrogów (%.2f)" % _sil(m))
	var early := 0.0
	for i in 54:
		m.motion_context({"grounded": true, "winding": true, "windup_duration": 0.9, "windup_remaining": 0.9 - i / 60.0})
		m.pose(1.0 / 60.0, "windup", false, Color.WHITE)
		if i == 6:
			early = lamp.light_energy if lamp.visible else 0.0
	check(early > 0.6, "światło od pierwszych klatek zapowiedzi (%.2f)" % early)
	m.trigger("attack")
	var least := INF
	for i in 84:
		m.motion_context({"grounded": true, "shield": true})
		m.pose(1.0 / 60.0, "windup", false, Color.WHITE)
		least = minf(least, lamp.light_energy if lamp.visible else 0.0)
	check(least > 1.0, "światło przez cały krzyk (najmniej %.2f)" % least)
	m.die()
	for i in 60:
		m.pose(1.0 / 60.0, "death", false, Color.WHITE)
	check(not lamp.visible and _sil(m) == 0.0, "zwłoki bez lampy i bez sylwetki")
	m.free()

## Strop 28 px (kładka na 1.3): łokcie poniżej głowy w czuwaniu i w zapowiedzi, dłonie bez skoku w chwili śmierci.
func _low() -> void:
	for flip in [false, true]:
		var m := _make(28.0)
		_calm(m, 2.0, 60, flip)
		var over := -INF
		for i in 54:
			for side: String in ["Left", "Right"]:
				over = maxf(over, (_at(m, side + "ForeArm").y - _at(m, "Head").y) / Model.PX)
			m.motion_context({"grounded": true, "winding": true, "windup_duration": 0.9, "windup_remaining": 0.9 - i / 60.0})
			m.pose(1.0 / 60.0, "windup", flip, Color.WHITE)
		check(over < 0.0, "niski strop: łokcie poniżej głowy (%.1f px)" % over)
		_calm(m, 2.0, 60, flip)
		var before := [_at(m, "LeftHand"), _at(m, "RightHand")]
		m.die()
		m.pose(1.0 / 60.0, "death", flip, Color.WHITE)
		var jump := maxf(_at(m, "LeftHand").distance_to(before[0]), _at(m, "RightHand").distance_to(before[1])) / Model.PX
		check(jump < 1.5, "niski strop: dłonie bez skoku przy śmierci (%.2f px)" % jump)
		m.free()

## Kierunek ucha w układzie głowy (x — przód, y — góra): odczyt tego, co widać, a nie pól wewnętrznych.
func _ear_dir(model: Node3D, tip: int) -> Vector3:
	var sk: Skeleton3D = model._sk
	var root_bone := sk.get_bone_parent(tip)
	var head: int = model._b["Head"]
	var turn := sk.get_bone_global_pose(head).basis.orthonormalized() * sk.get_bone_global_rest(head).basis.orthonormalized().inverse()
	return turn.inverse() * (sk.get_bone_global_pose(tip).origin - sk.get_bone_global_pose(root_bone).origin).normalized()

func _windup(model: Node3D, from: float, to: float, fps: int, length: float) -> void:
	for i in range(roundi(from * fps), roundi(to * fps)):
		model.motion_context({"grounded": true, "winding": true, "windup_duration": length, "windup_remaining": length - float(i) / fps})
		model.pose(1.0 / fps, "windup", false, Color.WHITE)

## Krzyk: poza trwa całe pole ochronne (1,4 s) i dłonie nie przeskakują ani w jego środku, ani na końcu (dawniej klip kończył się po 0,6 s,
## a dłoń skakała o 16 px w jednej klatce). Druga próba: dołączający widzi od razu krzyk, bez zdarzenia ciosu.
func _shout() -> void:
	var model := _make()
	var sk: Skeleton3D = model._sk
	var hands := [model._b["LeftHand"], model._b["RightHand"]]
	var px: float = Model.PX
	for joined in [false, true]:
		_calm(model, 1.5, 60)
		if not joined:
			_windup(model, 0.0, 0.9, 60, 0.9)
			model.trigger("attack")
		var last := []
		var jump := 0.0
		var at := 0.0
		var reach := 0.0
		for i in 114:
			var t := i / 60.0
			model.motion_context({"grounded": true, "shield": t < 1.4})
			model.pose(1.0 / 60.0, "windup" if t < 1.4 else "idle", false, Color.WHITE)
			var now := []
			for h: int in hands:
				now.append(sk.global_transform * sk.get_bone_global_pose(h).origin)
			if t > 0.2 and t <= 1.7:
				for k in 2:
					var d := (now[k] as Vector3).distance_to(last[k]) / px
					if d > jump:
						jump = d
						at = t
			if t > 0.4 and t < 1.0:
				reach = maxf(reach, absf((now[0] as Vector3).x - (now[1] as Vector3).x) / px)
			last = now
		check(jump < 2.0, "krzyk%s: dłoń najwyżej 2 px na klatkę (%.2f px w %.2f s)" % [" u dołączającego" if joined else "", jump, at])
		check(reach > 10.0, "krzyk%s: rozpiętość rąk widoczna z boku (%.1f px)" % [" u dołączającego" if joined else "", reach])

## Trzy stopnie nasłuchu (etap 2): czuwa → usłyszał (uszy stają, błysk oczu) → zaraz krzyknie (uszy położone do tyłu). Obie długości zapowiedzi, 30/60/120 Hz.
func _hark() -> void:
	var model := _make()
	var ear_a: int = model._sk.find_bone("ear_1_2")
	var ear_b: int = model._sk.find_bone("ear_2_2")
	for fps in [30, 60, 120]:
		for length in [0.9, 1.17]:
			_calm(model, 2.0, fps)
			var calm := [_ear_dir(model, ear_a), _ear_dir(model, ear_b)]
			var dim: float = model._eye_light.light_energy if model._eye_light.visible else 0.0
			_windup(model, 0.0, 0.17, fps, length)
			var alert := [_ear_dir(model, ear_a), _ear_dir(model, ear_b)]
			var flash: float = model._eye_light.light_energy
			_windup(model, 0.17, length - 0.05, fps, length)
			var folded := [_ear_dir(model, ear_a), _ear_dir(model, ear_b)]
			var up := minf(alert[0].y - calm[0].y, alert[1].y - calm[1].y)
			var back := minf(alert[0].x - folded[0].x, alert[1].x - folded[1].x)
			check(up > 0.15 and flash > dim + 0.5, "usłyszał w 0,17 s: uszy w górę i błysk oczu, %d Hz / %.2f s (%.2f, lampa %.2f)" % [fps, length, up, flash])
			check(back > 0.5, "przed krzykiem uszy położone do tyłu, %d Hz / %.2f s (%.2f)" % [fps, length, back])
	# uszy i głowa liczone co klatkę od spoczynku: pół minuty czuwania (powolne przeszukiwanie i tiki „look”) niczego nie narasta
	_calm(model, 3.0, 60)
	var low := 9.0
	var high := -9.0
	var yaw_low := 9.0
	var yaw_high := -9.0
	var sk: Skeleton3D = model._sk
	var head: int = model._b["Head"]
	for i in 30 * 60:
		_calm(model, 1.0 / 60.0, 60)
		var d := _ear_dir(model, ear_a)
		low = minf(low, d.y)
		high = maxf(high, d.y)
		var turn := sk.get_bone_global_pose(head).basis.orthonormalized() * sk.get_bone_global_rest(head).basis.orthonormalized().inverse()
		var face := turn * Vector3.RIGHT
		var yaw := rad_to_deg(atan2(face.z, face.x))
		yaw_low = minf(yaw_low, yaw)
		yaw_high = maxf(yaw_high, yaw)
	check(high - low < 0.9 and yaw_high - yaw_low > 15.0 and yaw_high < 70.0 and yaw_low > -70.0, "30 s czuwania: ucho %.2f–%.2f, głowa %.0f–%.0f°" % [low, high, yaw_low, yaw_high])

## Świecące oczy siedzą w oczodołach w każdej pozie. Czaszka modelu idzie za głową tylko w części (reszta wag: szyja, barki), więc kulki oczu idą
## za skórą (SPEC `eye_skin`). Bez tego w krzyku świeciło czoło, 14 cm od oczodołu.
func _eyes_in_sockets() -> void:
	var m := _make()
	var sk: Skeleton3D = m._sk
	var skin_mesh: MeshInstance3D = null
	for mi: MeshInstance3D in m._model.find_children("*", "MeshInstance3D", true, false):
		if mi.skin != null:
			skin_mesh = mi
	var arr: Array = skin_mesh.mesh.surface_get_arrays(0)
	var pts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / pts.size()
	var off: Array = m._spec["eye_off"]
	var head := sk.get_bone_global_rest(m._eye_bone).origin
	var picks := []                               # wierzchołek przy każdym oku i jego odległość od kulki w spoczynku
	for side in [-1.0, 1.0]:
		var eye: Vector3 = head + m._eye_fwd * float(off[0]) + Vector3.UP * float(off[1]) + m._eye_side * float(off[2]) * side
		var best := 0
		for i in pts.size():
			if pts[i].distance_squared_to(eye) < pts[best].distance_squared_to(eye):
				best = i
		picks.append([best, pts[best].distance_to(eye)])
	var gap := func() -> float:
		var worst := 0.0
		var rel: Transform3D = sk.global_transform.affine_inverse() * (m._model as Node3D).global_transform
		for k in 2:
			var at := Vector3.ZERO
			for j in range(int(picks[k][0]) * per, int(picks[k][0]) * per + per):
				var bone := skin_mesh.skin.get_bind_bone(bones[j])
				if bone < 0:
					bone = sk.find_bone(skin_mesh.skin.get_bind_name(bones[j]))
				at += weights[j] * (sk.get_bone_global_pose(bone) * skin_mesh.skin.get_bind_pose(bones[j]) * pts[picks[k][0]])
			worst = maxf(worst, (rel * (m._eyes[k] as Node3D).position).distance_to(at) - float(picks[k][1]))
		return worst
	for flip in [false, true]:
		_calm(m, 1.0, 60, flip)
		check(gap.call() < 0.02, "oczy w oczodołach w czuwaniu%s (%.3f m)" % [" w lewo" if flip else "", gap.call()])
	_calm(m, 0.5)
	_windup(m, 0.0, 0.45, 60, 0.9)
	check(gap.call() < 0.02, "oczy w oczodołach w zapowiedzi (%.3f m)" % gap.call())
	_windup(m, 0.45, 0.9, 60, 0.9)
	m.trigger("attack")
	var worst := 0.0
	for i in 80:
		m.motion_context({"grounded": true, "shield": true})
		m.pose(1.0 / 60.0, "windup", false, Color.WHITE)
		worst = maxf(worst, gap.call())
	check(worst < 0.02, "oczy w oczodołach przez cały krzyk (%.3f m)" % worst)
	m.free()
