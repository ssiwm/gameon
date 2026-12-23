extends SceneTree
## Podsłuchacz w widoku 3D (raport Podsluchacz-AAA, etap 1): czuwa od pierwszej chwili, w obu zwrotach tak samo — bliższe kamerze ucho wyżej
## i bliższa dłoń zawieszona; światło oczu tylko na aktorach, od początku zapowiedzi do końca krzyku; pod niskim stropem łokcie poniżej głowy
## i dłonie bez skoku przy śmierci; zwłoki bez światła i bez sylwetki w mroku. Pozy z kodu, bez sprężyn uszu (te mierzy `test_enemy_springs.gd`).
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
