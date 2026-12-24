extends SceneTree
## Podsłuchacz w widoku 3D (raport Podsluchacz-AAA, etap 1): czuwa od pierwszej chwili, w obu zwrotach tak samo — bliższe kamerze ucho wyżej
## i bliższa dłoń zawieszona; światło oczu tylko na aktorach, od początku zapowiedzi do końca krzyku; pod niskim stropem łokcie poniżej głowy
## i dłonie bez skoku przy śmierci; etap 2: uszy i oczy po usłyszeniu, uszy położone przed krzykiem, poza krzyku na całe pole; etap 3: fala alarmu od brzegu pola, krąg po trafieniu w pole, koniec pola z odłamkami, trafienie w głowę i ciężkie, opadnięte uszy zwłok; etap 4: rany przypięte do kości, bez ran od trafień w pole; zwłoki bez światła i bez sylwetki w mroku. Pozy z kodu, bez sprężyn uszu (te mierzy `test_enemy_springs.gd`).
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
	behavior.on_ready()
	check(enemy.active and enemy.ai_name() == "listen", "czuwanie przed pierwszą migawką")
	behavior.nap()
	check(not enemy.active and enemy.ai_name() == "sleep" and behavior.anim("sleep", false) == "sleep", "drzemiący śpi już przed pierwszą migawką")
	enemy.free()
	_watch()
	_lamp()
	_low()
	_hark()
	_shout()
	_eyes_in_sockets()
	_turns()
	_nap()
	_late_packets()
	_soft_noise()
	_restart()
	_exhale()
	_late_windup()
	_struck()
	await _wounds()
	await _field()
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

func _windup(model: Node3D, from: float, to: float, fps: int, length: float, flip := false) -> void:
	for i in range(roundi(from * fps), roundi(to * fps)):
		model.motion_context({"grounded": true, "winding": true, "windup_duration": length, "windup_remaining": length - float(i) / fps})
		model.pose(1.0 / fps, "windup", flip, Color.WHITE)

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
	for fps in [30, 60, 120, -60]:                 # ujemne: zwrot w lewo
		var flip: bool = fps < 0
		fps = absi(fps)
		for length in [0.9, 1.17]:
			_calm(model, 2.0, fps, flip)
			var calm := [_ear_dir(model, ear_a), _ear_dir(model, ear_b)]
			var dim: float = model._eye_light.light_energy if model._eye_light.visible else 0.0
			var near := "RightHand" if _at(model, "RightHand").z > _at(model, "LeftHand").z else "LeftHand"
			var lowest := INF
			for k in 3:
				_windup(model, 0.0334 * k, 0.0334 * (k + 1), fps, length, flip)
				lowest = minf(lowest, _at(model, near).y)
			var dip := (_at(model, near).y - lowest) / Model.PX
			check(dip < 0.5, "zapowiedź prowadzi bliższą dłoń prosto pod pierś, bez opadnięcia niżej, %d Hz%s (%.1f px)" % [fps, " w lewo" if flip else "", dip])
			_windup(model, 0.1, 0.17, fps, length, flip)
			var alert := [_ear_dir(model, ear_a), _ear_dir(model, ear_b)]
			var flash: float = model._eye_light.light_energy
			_windup(model, 0.17, length - 0.05, fps, length, flip)
			var folded := [_ear_dir(model, ear_a), _ear_dir(model, ear_b)]
			var up := minf(alert[0].y - calm[0].y, alert[1].y - calm[1].y)
			var back := minf(alert[0].x - folded[0].x, alert[1].x - folded[1].x)
			check(up > 0.15 and flash > dim + 0.5, "usłyszał w 0,17 s: uszy w górę i błysk oczu, %d Hz%s / %.2f s (%.2f, lampa %.2f)" % [fps, " w lewo" if flip else "", length, up, flash])
			check(back > 0.5, "przed krzykiem uszy położone do tyłu, %d Hz%s / %.2f s (%.2f)" % [fps, " w lewo" if flip else "", length, back])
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

## Obrót głowy względem klatki piersiowej (bez odrzutu tułowia).
func _head_turn(model: Node3D) -> Quaternion:
	var sk: Skeleton3D = model._sk
	var chest := sk.get_bone_global_pose(sk.get_bone_parent(int(model._b["Neck"]))).basis.orthonormalized()
	return (chest.inverse() * sk.get_bone_global_pose(int(model._b["Head"])).basis.orthonormalized()).get_rotation_quaternion()

## Trafienie w głowę rusza głową mocniej niż trafienie w tułów, a ciężkie mocniej odrzuca tułów; uszy zwłok opadają (etap 3).
func _struck() -> void:
	var head := {}
	var chest := {}
	for zone in [0, Model.HIT_HEAD, Model.HIT_HEAVY]:
		var m := _make()
		_calm(m, 2.0)
		var rest := _head_turn(m)
		var lean: float = (_at(m, "Neck") - _at(m, "Hips")).angle_to(Vector3.UP)
		m.hit(1.0, zone)
		head[zone] = 0.0
		chest[zone] = 0.0
		for i in 15:
			_calm(m, 1.0 / 60.0)
			head[zone] = maxf(head[zone], rad_to_deg(rest.angle_to(_head_turn(m))))
			chest[zone] = maxf(chest[zone], rad_to_deg(absf((_at(m, "Neck") - _at(m, "Hips")).angle_to(Vector3.UP) - lean)))
		m.free()
	check(head[Model.HIT_HEAD] > head[0] + 3.0, "trafienie w głowę szarpie głową (%.1f° wobec %.1f°)" % [head[Model.HIT_HEAD], head[0]])
	check(chest[Model.HIT_HEAVY] > chest[0] * 1.2, "ciężkie trafienie mocniej odrzuca tułów (%.1f° wobec %.1f°)" % [chest[Model.HIT_HEAVY], chest[0]])
	_step_back()
	_dead_ears()

## Pierwsze ciężkie trafienie spokojnego: serwer w tej samej klatce zaczyna zapowiedź, a mimo to stopa po stronie pchnięcia cofa się i wraca.
## W trwającej już zapowiedzi nie cofa się, żeby nie zepsuć znaku przed krzykiem.
func _step_back() -> void:
	for flip in [false, true]:
		for late in [false, true]:
			var m := _make()
			var twin := _make()                        # ta sama zapowiedź bez trafienia: różnica to sam krok
			for x: Node3D in [m, twin]:
				_calm(x, 2.0, 60, flip)
				if late:
					_windup(x, 0.0, 0.2, 60, 0.9, flip)
			var from: float = 0.2 if late else 0.0
			var side: float = -1.0 if flip else 1.0           # strzał z przodu
			var moved := 0.0
			for i in 36:
				var t: float = from + i / 60.0
				for x: Node3D in [m, twin]:
					x.motion_context({"grounded": true, "winding": true, "windup_duration": 0.9, "windup_remaining": 0.9 - t})
					if i == 0 and x == m:
						x.hit(side, Model.HIT_HEAVY)
					x.pose(1.0 / 60.0, "windup", flip, Color.WHITE)
				for foot in ["LeftFoot", "RightFoot"]:
					moved = maxf(moved, (_at(twin, foot).x - _at(m, foot).x) * side / Model.PX)
			var name := "%s%s" % ["w lewo" if flip else "w prawo", ", w trakcie zapowiedzi" if late else ""]
			if late:
				check(moved < 1.0, "ciężkie trafienie %s: stopa stoi (%.1f px)" % [name, moved])
			else:
				check(moved > 2.0, "pierwsze ciężkie trafienie %s: stopa cofa się (%.1f px)" % [name, moved])
			m.free()
			twin.free()

## Uszy zwłok opadają oba, w obu zwrotach i bez skoku: ze spokoju, z zapowiedzi, z krzyku i od razu po wczytaniu (zabity poza kadrem).
func _dead_ears() -> void:
	for flip in [false, true]:
		for how in ["spokój", "zapowiedź", "krzyk", "bez pozy"]:
			var m := _make()
			if how != "bez pozy":
				_calm(m, 2.0, 60, flip)
			if how in ["zapowiedź", "krzyk"]:
				_windup(m, 0.0, 0.35 if how == "zapowiedź" else 0.9, 60, 0.9, flip)
			if how == "krzyk":
				m.trigger("attack")
				for i in 30:
					m.motion_context({"grounded": true})
					m.pose(1.0 / 60.0, "windup", flip, Color.WHITE)
			var last := {}
			if how != "bez pozy":
				for tip in ["ear_1_2", "ear_2_2"]:
					last[tip] = _ear_dir(m, m._sk.find_bone(tip))         # skok liczony już od ostatniej żywej klatki
			var jump := 0.0
			m.die()
			for i in 90:
				m.pose(1.0 / 60.0, "death", flip, Color.WHITE)
				for tip in ["ear_1_2", "ear_2_2"]:
					var at := _ear_dir(m, m._sk.find_bone(tip))
					if last.has(tip):
						jump = maxf(jump, rad_to_deg(at.angle_to(last[tip])))
					last[tip] = at
			check(last["ear_1_2"].y < 0.35 and last["ear_2_2"].y < 0.35 and jump < 9.0,
				"zwłoki (%s%s): oba uszy opadają bez skoku (%.2f, %.2f; %.1f° na klatkę)" % [how, ", w lewo" if flip else "", last["ear_1_2"].y, last["ear_2_2"].y, jump])
			m.free()

## Zastępczy wróg dla widoku: tylko to, co czyta `view3d.gd _sync_enemy_rings`.
class Shouter extends Node2D:
	var _def := {}
	var _ring := 0.0
	var alive := true
	var up := true
	var seq := 0
	var left := 1.4
	var from := 1
	var at := Vector2(8, -20)
	var zone := Model.HIT_FIELD
	var resets := 0
	func view_info() -> Dictionary:
		return {"shield": up, "shield_left": left, "hit_seq": seq, "hit_at": at, "hit_from": from, "hit_zone": zone, "resets": resets}

## Pole i fala alarmu w widoku 3D (etap 3): fala rusza poza bańką, trafienie zapala i gasi krąg, pod koniec pole rzednie, na końcu pęka i znika.
func _field() -> void:
	var view = load("res://scripts/view3d.gd").new()
	view.set_process(false)
	root.add_child(view)
	view._world = Node3D.new()
	view.add_child(view._world)
	var foe := Shouter.new()
	foe._def = load("res://scripts/enemy_defs.gd").DEFS["podsluchacz"]
	foe.add_to_group("enemies")
	root.add_child(foe)
	var id := foe.get_instance_id()
	var whole := float(foe._def["shield"]["time"])
	foe._ring = view.ALARM_T
	var settings := root.get_node("Settings")
	var fx: bool = settings.reduce_fx
	var body := _make()                                  # wysokość pola liczy się z modelu, jak w grze
	view._enemies[id] = [null, body]
	await process_frame
	view._sync_enemy_rings()
	var tall: float = view._shield_height(foe, foe._def["size"])
	check(tall > float(foe._def["size"].y) * Model.PX * 1.2 + 0.1, "pole liczy wysokość z modelu z uszami (%.2f m)" % tall)
	var bubble: float = view._shield_height(foe, foe._def["size"]) * view.SHIELD_R
	var wave := (view._alarmfx[id] as MeshInstance3D).material_override as ShaderMaterial
	check(float(wave.get_shader_parameter("radius")) > bubble, "fala alarmu rusza poza polem (%.2f m wobec %.2f m)" % [wave.get_shader_parameter("radius"), bubble])
	var mat := (view._shieldfx[id][0] as MeshInstance3D).material_override as ShaderMaterial
	var fade := {}
	var ring := []
	var dirs := []
	for i in roundi(whole * 60.0) - 2:
		foe._ring = maxf(0.0, foe._ring - 1.0 / 60.0)
		foe.left = whole - i / 60.0
		if i == 30 or i in [70, 76, 82]:                         # pojedyncza kula; potem ogień ciągły co 0,1 s
			foe.seq += 1
		if i == 56:                                              # druga strona, nisko, z „Ogranicz efekty”
			settings.reduce_fx = true
			foe.from = -1
			foe.at = Vector2(-8, -4)
			foe.seq += 1
		await process_frame
		view._sync_enemy_rings()
		if i in [30, 56]:
			dirs.append(mat.get_shader_parameter("hit_dir"))
		ring.append(float(mat.get_shader_parameter("hit")))
		fade[i] = float(mat.get_shader_parameter("fade"))
	settings.reduce_fx = fx
	check(dirs[0].x > 0.5 and dirs[1].x < -0.5 and dirs[0].y > dirs[1].y + 0.3, "krąg od strony i na wysokości kuli")
	check(ring[56] > 0.9 and float(mat.get_shader_parameter("hit_amp")) == 0.5, "„Ogranicz efekty”: krąg słabszy, ale z miejsca kuli (%.2f)" % ring[56])
	check(ring[29] == 0.0 and ring[30] > 0.9 and ring[40] > 0.1 and ring[40] < ring[30] and ring[55] == 0.0, "krąg po trafieniu w pole zapala się i gaśnie")
	check(ring[75] < ring[70] and ring[76] < ring[75] and ring.slice(70, 82).min() < 0.45, "ogień ciągły: krąg się rozchodzi, zamiast stać w miejscu (%.2f)" % ring.slice(70, 82).min())
	check(fade[40] > 0.95 and fade[fade.size() - 1] < 0.65, "pole rzednie przed końcem ochrony (%.2f → %.2f)" % [fade[40], fade[fade.size() - 1]])
	foe.zone = Model.HIT_HEAVY
	foe.seq += 1
	await process_frame
	view._sync_enemy_rings()
	check(float(mat.get_shader_parameter("hit")) < 0.5, "cios wręcz przez pole nie zapala kręgu")
	var end := float(mat.get_shader_parameter("fade"))
	foe.up = false
	foe.left = 0.0
	await process_frame
	view._sync_enemy_rings()
	check(float(mat.get_shader_parameter("burst")) > 0.0 and float(mat.get_shader_parameter("fade")) <= end,
		"koniec pola: odłamki od pierwszej klatki, bez błysku (%.2f → %.2f)" % [end, mat.get_shader_parameter("fade")])
	for i in 16:
		await process_frame
		view._sync_enemy_rings()
	check(not view._shieldfx.has(id), "po 0,22 s pola nie ma")
	# dołączający na 0,1 s przed końcem: pole stoi od razu i już rzednie
	foe.up = true
	foe.left = 0.1
	await process_frame
	view._sync_enemy_rings()
	var late := (view._shieldfx[id][0] as MeshInstance3D).material_override as ShaderMaterial
	check(float(late.get_shader_parameter("fade")) > 0.45 and float(late.get_shader_parameter("fade")) < 0.75, "dołączający pod koniec krzyku: pole od razu rzednie (%.2f)" % late.get_shader_parameter("fade"))
	# restart misji w środku krzyku, w jego ostatnich 0,35 s i w trakcie pękania: pole znika od razu, bez odłamków
	for left: float in [1.0, 0.2, 0.0]:
		foe.up = true
		foe.left = maxf(left, 0.1)
		await process_frame
		view._sync_enemy_rings()
		foe.up = false
		foe.left = 0.0
		if left == 0.0:
			await process_frame
			view._sync_enemy_rings()
			check(view._shieldfx.has(id), "pole pęka przed restartem")
		foe.resets += 1
		await process_frame
		view._sync_enemy_rings()
		check(not view._shieldfx.has(id), "restart %s: pole znika bez odłamków" % ("w trakcie pękania" if left == 0.0 else "na %.1f s przed końcem pola" % left))
	# zabity w polu (węzeł symulacji od razu się chowa): bańka pęka, zamiast zniknąć w jednej klatce
	foe.up = true
	foe.left = 1.0
	await process_frame
	view._sync_enemy_rings()
	foe.up = false
	foe.alive = false
	foe.visible = false
	await process_frame
	view._sync_enemy_rings()
	check(view._shieldfx.has(id) and float(((view._shieldfx[id][0] as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("burst")) > 0.0, "zabity w polu: bańka pęka")
	for i in 16:
		await process_frame
		view._sync_enemy_rings()
	check(not view._shieldfx.has(id), "…i znika")
	view._enemies.clear()
	body.free()
	foe.free()
	view.free()

## Wierzchołki skóry w bieżącej pozie (świat), ze wszystkich wag jak karta graficzna; `ears` — tylko uszy i ręce albo (false) wszystkie.
func _skin(m: Node3D, ears := false) -> PackedVector3Array:
	var mesh: MeshInstance3D = m._mesh
	var arr := mesh.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bs.size() / vs.size()
	var xf: Array[Transform3D] = []
	var limb: Array[bool] = []
	for k in mesh.skin.get_bind_count():
		var b := mesh.skin.get_bind_bone(k)
		if b < 0:
			b = m._sk.find_bone(mesh.skin.get_bind_name(k))
		xf.append(m._sk.global_transform * m._sk.get_bone_global_pose(b) * mesh.skin.get_bind_pose(k))
		limb.append(_is_limb(m._sk.get_bone_name(b)))
	var out := PackedVector3Array()
	for v in vs.size():
		var p := Vector3.ZERO
		var part := 0.0
		for j in range(v * per, v * per + per):
			if ws[j] > 0.0:
				p += (xf[bs[j]] * vs[v]) * ws[j]
				if limb[bs[j]]:
					part += ws[j]
		if not ears or part > 0.5:
			out.append(p)
	return out

func _is_limb(bone: String) -> bool:
	return ["Arm", "Hand", "Claw", "ear_"].any(func(s: String) -> bool: return bone.contains(s))

## Najdalej, ile m od skóry leży któraś z ran.
func _off_skin(m: Node3D) -> float:
	var pts := _skin(m)
	var worst := 0.0
	for i in int(_par(m, "pin_n")):
		var w: Vector4 = _par(m, "pin_at")[i]
		var best := INF
		for p in pts:
			best = minf(best, p.distance_to(Vector3(w.x, w.y, w.z)))
		worst = maxf(worst, best)
	return worst

## Rana leży na skroni (blisko oka) i nic (ucho, ręka, szczęka, bark) nie stoi przed jej środkiem ani połową promienia (kamera patrzy wzdłuż −z).
func _seen_on_skull(m: Node3D) -> bool:
	var w: Vector3 = m._pins._where(m._sk, m._pins._list[0])
	var eye := INF
	for e in m._eyes:
		eye = minf(eye, (e as Node3D).global_position.distance_to(w))
	if eye > 0.16:                                  # kark, małżowina i bark są dalej
		return false
	var r := float(m._pins._list[0]["r0"])
	for p in _skin(m):
		if p.z > w.z + r and Vector2(p.x - w.x, p.y - w.y).length() < r * 0.5:
			return false
	return true

## Ile wierzchołków uszu i rąk zamalowuje rana `i` (plama do 0,9 promienia).
func _on_ears(m: Node3D, i := 0) -> int:
	var w: Vector4 = _par(m, "pin_at")[i]
	var n := 0
	for p in _skin(m, true):
		if p.distance_to(Vector3(w.x, w.y, w.z)) < w.w * 0.9:
			n += 1
	return n

func _par(m: Node3D, name: String) -> Variant:
	return (m._mats[0] as ShaderMaterial).get_shader_parameter(name)

## Rana `i` siedzi na tułowiu, głowie albo nodze — nie na ręce ani uchu.
func _on_body(m: Node3D, i: int) -> bool:
	var bone: String = m._sk.get_bone_name(int((m._pins._list[i] as Dictionary)["bone"]))
	return not _is_limb(bone)

## Rany (etap 4): trafienie w ciało zostawia ranę, która idzie z kością i zostaje na zwłokach; kula stłumiona polem — nie (cios wręcz przez pole
## i kula sprzed pola — tak); restart czyści także żywego.
func _wounds() -> void:
	const FIELD := Model.HIT_FIELD
	var cfg: Dictionary = (Model.SPEC["podsluchacz"] as Dictionary)["wounds"]
	for k in ["podsluchacz", "trzosek", "skoczek"]:
		var o := Model.new()
		root.add_child(o)
		o.setup(k)
		check(is_equal_approx(float(_par(o, "pin_lift")), 3.0 if k == "podsluchacz" else 1.0), "krew %s: jasność %.1f" % [k, float(_par(o, "pin_lift"))])
		o.free()
	check(not (Model._muzzle_cache as Dictionary).has("podsluchacz") and (Model._muzzle_cache as Dictionary).has("trzosek"), "dane pyska liczy tylko ten, kto gryzie")
	# pole: o ranie decyduje strefa z serwera, a nie to, czy pole akurat świeci
	for c in [[FIELD, true, 0, "kula w pole"], [FIELD, false, 0, "kula w pole, które w tej paczce już zgasło"],
			[0, true, 1, "cios wręcz przez pole"], [Model.HIT_HEAD, true, 1, "kula tuż przed polem, które w tej paczce już świeci"], [Model.HIT_HEAD | FIELD, true, 0, "kula w głowę przez pole"]]:
		var f := _make()
		_calm(f, 0.2)
		f.track_hits({"hit_seq": 4, "hp_frac": 1.0, "alive": true})
		f.track_hits({"hit_seq": 5, "hp_frac": 0.9, "alive": true, "shield": c[1], "hit_zone": c[0], "hit_at": Vector2(3, -20), "hit_from": 1})
		check(f._pins.count() == int(c[2]) and f.hit_reacts == 1, "%s: ran %d, drgnięcie" % [c[3], f._pins.count()])
		f.free()
	# w zapowiedzi łokcie są za plecami, a w krzyku ręce z przodu: kula z obu stron i tak zostawia ranę na ciele
	for flip in [false, true]:
		for t in [0.25, 0.6, 0.88]:
			var w := _make()
			_calm(w, 0.5, 60, flip)
			_windup(w, 0.0, t, 60, 0.9, flip)
			var missed: Array[Vector2] = []
			for x in [-10, -5, 5, 10]:
				for y in [-14, -20, -25, -29]:
					w._pins.clear(w._mats)
					if not w.add_wound(Vector2(x, y)) or not _on_body(w, 0):
						missed.append(Vector2(x, y))
			check(missed.is_empty(), "zapowiedź %.2f s, zwrot w %s: kula z przodu i z tyłu rani ciało, nie rękę %s" % [t, "lewo" if flip else "prawo", missed])
			w.free()
	# strzał w głowę w zapowiedzi, potem krzyk, czuwanie i śmierć: rana zostaje na czaszce, a nie na uchu, które się nad nią kładzie i wstaje
	for flip in [false, true]:
		for t in [0.5, 2.0, 5.0]:                    # strzał w głowę czuwającego, który niczego nie słyszał: w różnych chwilach rozglądania się
			var calm := _make()
			_calm(calm, t, 60, flip)
			calm.add_wound(Vector2(3.0 if flip else -3.0, -30.0), Model.HIT_HEAD)
			var seen := _seen_on_skull(calm)
			_calm(calm, 1.0, 60, flip)
			check(seen and _on_ears(calm) == 0 and _off_skin(calm) < 0.03, "głowa trafiona w czuwaniu po %.1f s, zwrot w %s: ranę widać na skroni" % [t, "lewo" if flip else "prawo"])
			calm.free()
		for shot in [[0.3, Vector2(3, -30)], [0.3, Vector2(-3, -30)], [0.65, Vector2(3, -30)], [0.65, Vector2(-3, -30)]]:
			var h := _make()
			_calm(h, 0.5, 60, flip)
			_windup(h, 0.0, shot[0], 60, 0.9, flip)
			var at: Vector2 = shot[1]
			h._set_hp_frac(0.3)                      # drugi strzał w to samo miejsce i mało zdrowia: rana największa, jaką widać na żywym
			for k in 2:
				h.add_wound(Vector2(-at.x if flip else at.x, at.y), Model.HIT_HEAD)
			var skull := _seen_on_skull(h)
			_windup(h, shot[0], 0.9, 60, 0.9, flip)
			var off := _off_skin(h)
			var ears := _on_ears(h)
			h.trigger("attack")
			for i in 60:
				h.motion_context({"grounded": true, "shield": true})
				h.pose(1.0 / 60.0, "windup", flip, Color.WHITE)
				if i % 20 == 19:
					off = maxf(off, _off_skin(h))
					ears = maxi(ears, _on_ears(h))
			_calm(h, 0.8, 60, flip)
			off = maxf(off, _off_skin(h))
			ears = maxi(ears, _on_ears(h))
			h.die()
			for i in 90:
				h.pose(1.0 / 60.0, "death", flip, Color.WHITE)
				if i % 30 == 29:
					off = maxf(off, _off_skin(h))
			check(skull, "głowa trafiona w %.2f s zapowiedzi, %s, zwrot w %s: ranę widać na czaszce, ucho jej nie zasłania" % [shot[0], "z przodu" if at.x > 0.0 else "z tyłu", "lewo" if flip else "prawo"])
			check(off < 0.03 and ears == 0, "głowa trafiona dwa razy w %.2f s zapowiedzi, %s, zwrot w %s: rana na skórze (%.3f m) i poza uchem (%d)" % [shot[0], "z przodu" if at.x > 0.0 else "z tyłu", "lewo" if flip else "prawo", off, ears])
			h.free()
	# pod niskim stropem łeb jest daleko przed punktem trafienia, a rana i tak jest na nim
	for flip in [false, true]:
		var h := _make(28.0)
		_calm(h, 0.5, 60, flip)
		_windup(h, 0.0, 0.55, 60, 0.9, flip)
		h.add_wound(Vector2(3.0 if flip else -3.0, -28.0), Model.HIT_HEAD)
		var seen := _seen_on_skull(h)
		_windup(h, 0.55, 0.6, 60, 0.9, flip)
		check(seen and _on_ears(h) == 0, "niski strop, zwrot w %s: ranę po strzale w głowę widać na czaszce" % ("lewo" if flip else "prawo"))
		h.free()
	# w obu zwrotach: rana blisko punktu trafienia, po stronie kamery, na tułowiu albo głowie, a nie na ręce czy uchu przed nimi
	for flip in [false, true]:
		var m := _make()
		m.motion_context({"grounded": true, "resets": 1})
		_calm(m, 1.0, 60, flip)
		var seq := 0
		m.track_hits({"hit_seq": seq, "hp_frac": 1.0, "alive": true})
		var lat := 0.0
		var front := INF
		var body := true
		for at in [Vector2(3, -19), Vector2(6, -29), Vector2(-1, -24)]:      # biodro pod ręką, czaszka, bark
			if flip:
				at.x = -at.x
			seq += 1
			m.track_hits({"hit_seq": seq, "hp_frac": 1.0, "alive": true, "hit_at": at, "hit_from": 1})
			var w: Vector3 = m._pins._where(m._sk, m._pins._list[-1])      # od razu: w następnej klatce ciało już się cofa
			var want: Vector3 = m.global_position + Vector3(at.x * Model.WOUND_IN, -at.y, 0.0) * Model.PX
			lat = maxf(lat, Vector2(w.x - want.x, w.y - want.y).length())
			front = minf(front, w.z - m.global_position.z)
			body = body and _on_body(m, m._pins.count() - 1)
			_calm(m, 0.5, 60, flip)
		var side := "w lewo" if flip else "w prawo"
		check(m._pins.count() == 3 and lat < 0.06 and front > -0.05 and _off_skin(m) < 0.03,
			"zwrot %s: trzy trafienia, trzy rany; najdalej %.2f m od punktu, od strony kamery (%.2f m), na skórze (%.3f m)" % [side, lat, front, _off_skin(m)])
		check(body, "zwrot %s: rany na tułowiu i głowie, nie na ręce ani uchu przed nimi" % side)
		# spadek zdrowia powiększa rany, strużka rośnie i staje
		var r0: float = _par(m, "pin_at")[2].w
		var run0: float = _par(m, "pin_down")[2].w
		m.track_hits({"hit_seq": seq, "hp_frac": 0.2, "alive": true})
		_calm(m, 0.5, 60, flip)
		var r1: float = _par(m, "pin_at")[2].w
		var run1: float = _par(m, "pin_down")[2].w
		_calm(m, 1.5, 60, flip)
		var run2: float = _par(m, "pin_down")[2].w
		_calm(m, 0.5, 60, flip)
		check(is_equal_approx(r1 / r0, 1.0 + float(cfg["grow"]) * 0.8), "przy 20%% zdrowia rana szersza ×%.2f" % (r1 / r0))
		check(run1 > run0 + 0.3 and run2 >= run1 and is_equal_approx(run2, float(_par(m, "pin_down")[2].w)) and run2 <= float(cfg["drip"][1]) + 0.001,
			"strużka rośnie i staje (%.2f → %.2f → %.2f promienia)" % [run0, run1, run2])
		# dalsze trafienia pogłębiają, a nie dokładają
		var was := 0.0
		for w: Vector4 in _par(m, "pin_at"):
			was = maxf(was, w.w)
		for i in 5:
			seq += 1
			m.track_hits({"hit_seq": seq, "hp_frac": 0.2, "alive": true, "hit_at": Vector2(2 - i, -18 - 2 * i), "hit_from": 1})
			_calm(m, 1.0 / 60.0, 60, flip)
		var big := 0.0
		for w: Vector4 in _par(m, "pin_at"):
			big = maxf(big, w.w)
		check(int(_par(m, "pin_n")) == 3 and big > was * 1.1 and big < float(cfg["r"]) * m._scale * 1.15 * 1.7 * 1.35 + 0.001, "po 8 trafieniach nadal 3 rany, głębsze (%.3f → %.3f m)" % [was, big])
		# restart żywego: bez ran i bez rany od trafienia sprzed restartu w tej samej klatce
		m.motion_context({"grounded": true, "resets": 2})
		m.track_hits({"hit_seq": seq + 1, "hp_frac": 1.0, "alive": true, "hit_at": Vector2(3, -20), "hit_from": 1})
		seq += 1
		_calm(m, 0.05, 60, flip)
		seq += 1
		m.track_hits({"hit_seq": seq, "hp_frac": 1.0, "alive": true, "hit_at": Vector2(3, -20), "hit_from": 1})      # klient: trafienie sprzed restartu w paczce po nim
		check(m._pins.count() == 0 and int(_par(m, "pin_n")) == 0 and m._hp_frac == 1.0, "restart żywego: ciało bez ran, także od spóźnionego trafienia")
		# rany z życia i od śmiertelnego trafienia zostają na zwłokach
		for i in 12:                             # poza kadrem: widok podaje stan i trafienia, ale nie układa pozy
			await process_frame
			m.motion_context({"grounded": true, "resets": 2})
		m.track_hits({"hit_seq": seq + 1, "hp_frac": 0.4, "alive": true, "hit_at": Vector2(3, -20), "hit_from": 1})
		var reacts: int = m.hit_reacts
		m.track_hits({"hit_seq": seq + 2, "hp_frac": 0.0, "alive": false, "hit_at": Vector2(-6 if flip else 6, -29), "hit_from": 1})
		check(m._pins.count() == 2 and m.hit_reacts == reacts, "śmiertelne trafienie zostawia ranę, bez drgnięcia")
		_calm(m, 1.0 / 60.0, 60, flip)
		var from: Vector4 = _par(m, "pin_at")[0]
		m.die()
		var off := 0.0
		for i in 90:
			m.pose(1.0 / 60.0, "death", flip, Color.WHITE)
			if i % 30 == 29:
				off = maxf(off, _off_skin(m))
		var to: Vector4 = _par(m, "pin_at")[0]
		check(int(_par(m, "pin_n")) == 2 and Vector3(from.x, from.y, from.z).distance_to(Vector3(to.x, to.y, to.z)) > 0.3 and off < 0.03,
			"rany leżą razem ze zwłokami, na skórze (%.3f m)" % off)
		m.revive()
		check(m._pins.count() == 0 and int(_par(m, "pin_n")) == 0, "po ożywieniu bez ran")
		m.free()

## Świecące oczy siedzą w oczodołach w każdej pozie. Czaszka modelu idzie w całości za głową (`rig_secondary.py`, `SKULL`), więc kulki oczu
## na kości głowy trafiają w oczodoły. Na starych wagach (45% głowy) w krzyku świeciło czoło, 14 cm od oczodołu.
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
	var loose := 0                                # wierzchołki czaszki, które ciągnie coś poza głową i uszami (unosząca się ręka, szyja)
	var skull := 0
	var jaw := [0, 0]                             # otwarta żuchwa zwisa przed szyją: [wszystkie, luźne]
	var neck := [0, 0]                            # środek szyi: [wszystkie, ciągnięte przez ręce]
	for i in pts.size():
		var fwd: float = pts[i].dot(m._eye_fwd)
		var side := absf(pts[i].dot(m._eye_side))
		var is_skull: bool = pts[i].y + 0.35 * fwd >= 1.55
		var is_jaw: bool = fwd > 0.085 and side < 0.1 and pts[i].y > 1.365 and pts[i].y < 1.47
		var is_neck: bool = side < 0.055 and pts[i].y > 1.45 and pts[i].y < 1.55
		if not (is_skull or is_jaw or is_neck):
			continue
		var own := 0.0
		var arms := 0.0
		for j in range(i * per, i * per + per):
			var name := String(skin_mesh.skin.get_bind_name(bones[j]))
			if name == "":
				name = sk.get_bone_name(skin_mesh.skin.get_bind_bone(bones[j]))
			if name.ends_with("Head") or name.begins_with("ear_"):
				own += weights[j]
			elif name.contains("Shoulder") or name.contains("Arm") or name.contains("Hand"):
				arms += weights[j]
		if is_skull:
			skull += 1
			loose += 1 if own < 0.98 else 0
		if is_jaw:
			jaw[0] += 1
			jaw[1] += 1 if own < 0.95 else 0
		if is_neck:
			neck[0] += 1
			neck[1] += 1 if arms > 0.02 else 0
	check(skull > 1000 and loose == 0, "czaszka i uszy idą tylko za głową (%d z %d luźnych)" % [loose, skull])
	check(jaw[0] > 200 and jaw[1] == 0, "żuchwa idzie tylko za głową (%d z %d luźnych)" % [jaw[1], jaw[0]])
	check(neck[0] > 300 and neck[1] == 0, "ręce nie ciągną szyi (%d z %d wierzchołków)" % [neck[1], neck[0]])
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

## Kierunek, w który patrzy twarz (świat): obrót ciała, wyprzedzenie głowy w zwrocie i przeszukiwanie razem.
func _head_look(model: Node3D) -> Vector3:
	var sk: Skeleton3D = model._sk
	var head: int = model._b["Head"]
	return (sk.global_transform.basis * sk.get_bone_global_pose(head).basis.orthonormalized() * sk.get_bone_global_rest(head).basis.orthonormalized().inverse() * Vector3.RIGHT).normalized()

## Zwroty (recenzja etapu 2): w czuwaniu głowa i uszy przechodzą przez środek płynnie w każdej chwili przeszukiwania i przy nasłuchu; po krzyku stopy
## przestępują, zamiast kręcić się w miejscu razem z biodrami.
func _turns() -> void:
	var model := _make()
	var ear: int = model._sk.find_bone("ear_1_2")
	var flip := false
	_calm(model, 2.0)
	for soft in [false, true]:
		var jump := 0.0
		var ear_jump := 0.0
		for turn in 8:
			_calm(model, 0.85, 60, flip)                     # 8 zwrotów rozrzuconych po całym cyklu przeszukiwania (6,4 s)
			flip = not flip
			var last := _head_look(model)
			var last_ear := _ear_dir(model, ear)
			for i in 26:
				if soft:
					model.heed = Vector3(80.0, -4.0, 1.0)
				_calm(model, 1.0 / 60.0, 60, flip)
				jump = maxf(jump, rad_to_deg(last.angle_to(_head_look(model))))
				ear_jump = maxf(ear_jump, rad_to_deg(last_ear.angle_to(_ear_dir(model, ear))))
				last = _head_look(model)
				last_ear = _ear_dir(model, ear)
			model.heed = Vector3.ZERO
		check(jump < 33.0 and ear_jump < 14.0, "zwrot w czuwaniu%s: głowa i ucho bez skoku (%.1f°, %.1f° na klatkę)" % [" przy nasłuchu" if soft else "", jump, ear_jump])
	model.free()
	model = _make()
	_calm(model, 1.5)
	_windup(model, 0.0, 0.9, 60, 0.9)
	model.trigger("attack")
	for i in 84:
		model.motion_context({"grounded": true, "shield": true})
		model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
	var slide := 0.0
	var feet := {"LeftFoot": _at(model, "LeftFoot"), "RightFoot": _at(model, "RightFoot")}
	var floor_y := {"LeftFoot": feet["LeftFoot"].y, "RightFoot": feet["RightFoot"].y}
	for i in 24:
		_calm(model, 1.0 / 60.0, 60, true)
		for f: String in feet:
			var now := _at(model, f)
			if now.y - float(floor_y[f]) < 0.4 * Model.PX and (feet[f] as Vector3).y - float(floor_y[f]) < 0.4 * Model.PX:
				slide = maxf(slide, Vector2(now.x - feet[f].x, now.z - feet[f].z).length() / Model.PX)
			feet[f] = now
	check(slide < 0.8, "zwrot tuż po krzyku: stopa na ziemi nie ślizga się (%.2f px na klatkę)" % slide)
	model.free()

## Sen i pobudka: we śnie oczy przygaszone i głowa nisko, po przebudzeniu najpierw oczy i uszy, potem wstawanie przez całe otrząsanie.
func _nap() -> void:
	var wake: Dictionary = Model.SPEC["podsluchacz"]["wake"]
	check(is_equal_approx(float(wake["dur"]), float(load("res://scripts/enemy_listener.gd").GROGGY)), "sen: model wstaje tyle, ile się otrząsa w symulacji")
	check(is_equal_approx(float(Model.SPEC["podsluchacz"]["turn_time"]), float(load("res://scripts/enemy_listener.gd").TURN_TIME)), "plecy w symulacji obracają się tak długo jak model")
	for flip in [false, true]:
		var m := _make()
		_calm(m, 1.0, 60, flip)
		var stand := _at(m, "Head").y / Model.PX
		var bright := _eye(m)
		for i in 90:
			m.motion_context({"grounded": true})
			m.pose(1.0 / 60.0, "sleep", flip, Color.WHITE)
		var low := _at(m, "Head").y / Model.PX
		var dim := _eye(m)
		check(dim < 0.2 * bright and low < stand - 6.0, "sen: oczy ledwo się tlą, a głowa nisko (%.2f z %.2f, %.1f z %.1f px)" % [dim, bright, low, stand])
		var ear := _ear_dir(m, m._sk.find_bone("ear_1_2"))
		var half := 0.0
		var step := 0.0
		var last := low
		var perked := 0.0
		var lit := 0.0
		for i in 42:
			_calm(m, 1.0 / 60.0, 60, flip)
			var y := _at(m, "Head").y / Model.PX
			step = maxf(step, absf(y - last))
			last = y
			if i == 8:
				perked = rad_to_deg(ear.angle_to(_ear_dir(m, m._sk.find_bone("ear_1_2"))))
				lit = _eye(m)
			if half == 0.0 and y > lerpf(low, stand, 0.5):
				half = (i + 1) / 60.0
		check(lit > bright and perked > 15.0, "pobudka: w 0,15 s oczy zapalone (%.2f) i uszy w górę (%.0f°)" % [lit, perked])
		check(half > 0.2 and half < 0.6 and step < 1.5 and absf(last - stand) < 2.0, "pobudka: wstaje przez całe otrząsanie, bez skoku (połowa po %.2f s, najwięcej %.2f px na klatkę, na końcu %.1f z %.1f px)" % [half, step, last, stand])
		m.free()

func _eye(m: Node3D) -> float:
	return ((m._eyes[0] as MeshInstance3D).material_override as StandardMaterial3D).emission_energy_multiplier

## Kolejność paczek w sieci: stan krzyku przed zdarzeniem ciosu albo zdarzenie na długo przed stanem — krzyk nigdy się nie cofa.
func _late_packets() -> void:
	for event_late in [true, false]:
		var model := _make()
		_calm(model, 1.0)
		_windup(model, 0.0, 0.9, 60, 0.9)
		var back := 0.0
		var last: float = model._motion_time
		if not event_late:
			model.trigger("attack")
			for i in 18:                                     # 0,3 s bez paczki stanu: zapowiedź wygasła do zera, krzyk już trwa
				model.motion_context({"grounded": true, "winding": true, "windup_duration": 0.9, "windup_remaining": 0.0})
				model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
				back = maxf(back, last - model._motion_time)
				last = model._motion_time
		for i in 60:
			model.motion_context({"grounded": true, "shield": true})
			if event_late and i == 6:
				model.trigger("attack")
			model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
			back = maxf(back, last - model._motion_time)
			last = model._motion_time
		check(back < 0.001 and model._clip == "attack", "sieć: %s — krzyk się nie cofa (%.2f s)" % ["zdarzenie po stanie" if event_late else "stan 0,3 s po zdarzeniu", back])
		model.free()

## Cichy hałas (`heed`): oba uszy w górę, z przodu do przodu, zza pleców do tyłu — tak samo w obu zwrotach.
func _soft_noise() -> void:
	for flip in [false, true]:
		var got := {}
		for way in [0, 1, -1]:                          # nic, przed nim, za nim
			var model := _make()
			_calm(model, 1.5, 60, flip)
			var sum := Vector3.ZERO
			for i in 60:
				model.heed = Vector3(80.0 * way * (-1.0 if flip else 1.0), -4.0, absf(way))
				_calm(model, 1.0 / 60.0, 60, flip)
				if i >= 40:
					sum += (_ear_dir(model, model._sk.find_bone("ear_1_2")) + _ear_dir(model, model._sk.find_bone("ear_2_2"))) / 40.0
			got[way] = sum
			model.free()
		check(got[1].y - got[0].y > 0.1 and got[-1].y - got[0].y > 0.1 and got[1].x - got[-1].x > 0.3,
			"cichy hałas%s: uszy w górę i ku źródłu (%.2f, %.2f, %.2f)" % [" w lewo" if flip else "", got[1].y - got[0].y, got[-1].y - got[0].y, got[1].x - got[-1].x])

## Restart po śmierci w zapowiedzi: uszy i oczy zaczynają od spokoju.
func _restart() -> void:
	var model := _make()
	_calm(model, 1.0)
	var calm := _ear_dir(model, model._sk.find_bone("ear_1_2"))
	_windup(model, 0.0, 0.12, 60, 0.9)
	model.heed = Vector3(80.0, -4.0, 1.0)
	model.die()
	model.revive()
	_calm(model, 1.0 / 60.0)
	var off := rad_to_deg(calm.angle_to(_ear_dir(model, model._sk.find_bone("ear_1_2"))))
	check(off < 12.0 and not model._eye_light.visible, "restart: uszy w spoczynku i bez błysku oczu (%.0f°)" % off)
	model.free()
	# żywy w środku krzyku (i w środku zapowiedzi): licznik `resets` od razu wraca go do czuwania, nie dogrywa klipu
	for shout in [true, false]:
		model = _make()
		model.motion_context({"grounded": true, "resets": 3})
		_calm(model, 1.0)
		calm = _ear_dir(model, model._sk.find_bone("ear_1_2"))
		var hand := _at(model, "LeftHand")
		_windup(model, 0.0, 0.9 if shout else 0.6, 60, 0.9)
		if shout:
			model.trigger("attack")
			for i in 30:
				model.motion_context({"grounded": true, "shield": true, "resets": 3})
				model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
		var before := _at(model, "LeftHand").distance_to(hand) / Model.PX
		model.motion_context({"grounded": true, "resets": 4})
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		off = rad_to_deg(calm.angle_to(_ear_dir(model, model._sk.find_bone("ear_1_2"))))
		var dropped: bool = model._clip == "" and model._motion_weight == 0.0
		for i in 12:                                       # dłoń dochodzi do pozy czuwania w 0,2 s
			model.motion_context({"grounded": true, "resets": 4})
			model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		var left := _at(model, "LeftHand").distance_to(hand) / Model.PX
		check(before > 4.0 and left < 2.0 and off < 12.0 and dropped and not model._eye_light.visible,
			"restart żywego w %s: od razu czuwa (dłoń %.1f → %.1f px, ucho %.0f°)" % ["krzyku" if shout else "zapowiedzi", before, left, off])
		model.free()
	# krzyk i restart w jednej klatce widoku (rzadsze odświeżanie poza kadrem, dwa zdarzenia naraz z sieci): krzyk jest sprzed restartu
	model = _make()
	model.motion_context({"grounded": true, "resets": 3})
	_calm(model, 0.5)
	model.motion_context({"grounded": true, "resets": 4})
	model.trigger("attack")
	model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var quiet: bool = model._clip == ""
	model.motion_context({"grounded": true, "resets": 4})
	model.trigger("attack")
	check(quiet and model._clip == "attack", "restart w jednej klatce z krzykiem: nie odgrywa starego krzyku, następny już tak")
	model.free()
	# dołączający po kilku restartach widzi trwający krzyk — pierwsza wartość licznika niczego nie gasi
	model = _make()
	model.motion_context({"grounded": true, "shield": true, "resets": 2})
	model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
	model.motion_context({"grounded": true, "shield": true, "resets": 2})
	model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
	check(model._clip == "attack" and model._shouting, "restart: dołączający w krzyku widzi krzyk")
	model.free()

## Wydech po polu (0,42 s): uszy od razu wstają i nie drżą. Dawniej leżały płasko i drżały do końca klipu.
func _exhale() -> void:
	var model := _make()
	_calm(model, 1.0)
	_windup(model, 0.0, 0.9, 60, 0.9)
	model.trigger("attack")
	var bone: int = model._sk.find_bone("ear_1_2")
	for i in 84:
		model.motion_context({"grounded": true, "shield": true})
		model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
	var folded: float = model._hark_fold
	var shake := 0.0
	var last := Vector3.ZERO
	for i in 24:
		model.motion_context({"grounded": true})
		model.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		var dir := _ear_dir(model, bone)
		if i > 10:
			shake = maxf(shake, rad_to_deg(dir.angle_to(last)))
		last = dir
	check(folded > 0.99 and model._hark_fold < 0.01 and shake < 2.0, "wydech: uszy wstają zaraz po polu i nie drżą (%.2f → %.2f, %.1f°/klatkę)" % [folded, model._hark_fold, shake])
	model.free()

## Zapowiedź spóźniona o jedną paczkę (zostało jeszcze 0,02 s) po zdarzeniu krzyku nie cofa go do zapowiedzi.
func _late_windup() -> void:
	var model := _make()
	_calm(model, 1.0)
	_windup(model, 0.0, 0.9, 60, 0.9)
	model.trigger("attack")
	var back := 0.0
	var last: float = model._motion_time
	for i in 30:
		model.motion_context({"grounded": true, "winding": true, "windup_duration": 0.9, "windup_remaining": 0.02})
		model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
		back = maxf(back, last - model._motion_time)
		last = model._motion_time
	check(back < 0.001, "sieć: spóźniona paczka zapowiedzi nie cofa krzyku (%.2f s)" % back)
	model.free()
