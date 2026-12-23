extends SceneTree
## Podsłuchacz w grze zawsze czuwa, także przed pierwszą migawką serwera.
const Model := preload("res://scripts/enemy3d.gd")

var failed := 0

func _init() -> void:
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	print("[LISTENER] ", "PASS " if ok else "FAIL ", what)
	if not ok:
		failed += 1

func _run() -> void:
	# Skrypty zachowania korzystają z autoloadów, dostępnych dopiero po starcie drzewa.
	var enemy = load("res://scripts/enemy.gd").new()
	var behavior = load("res://scripts/enemy_listener.gd").new(enemy)
	enemy._ai = enemy.Ai.SLEEP
	check(behavior.anim("sleep", false) == "idle", "czuwanie przed pierwszą migawką")
	enemy.free()
	var model := Model.new()
	root.add_child(model)
	if not model.setup("podsluchacz"):
		print("[LISTENER] FAIL model")
		quit(1)
		return
	model.eye_light_layers(1, 2)
	var lamp: OmniLight3D = model._eye_light
	check(lamp.omni_range <= 1.1 and lamp.light_volumetric_fog_energy == 0.0, "krótkie światło bez mgły")
	check(lamp.light_cull_mask & 1 == 0 and lamp.light_cull_mask & 2 != 0, "lampa omija świat i obejmuje aktorów")
	var sk: Skeleton3D = model._sk
	var ear_a := sk.find_bone("ear_1_2")
	var ear_b := sk.find_bone("ear_2_2")
	for fps in [30, 60, 120]:
		var dt := 1.0 / float(fps)
		var low := 90.0
		var high := 0.0
		for i in range(fps * 3):
			model.motion_context({"grounded": true})
			model.pose(dt, "idle", false, Color.WHITE)
			if i >= fps:
				var axis := sk.get_bone_global_pose(ear_a).origin - sk.get_bone_global_pose(ear_b).origin
				var angle := rad_to_deg(asin(absf(axis.normalized().y)))
				low = minf(low, angle)
				high = maxf(high, angle)
		check(low >= 5.0 and high < 22.0 and high - low > 0.5, "nasłuch %d Hz, nachylenie uszu %.2f–%.2f°" % [fps, low, high])
	check(not lamp.visible, "zgaszona lampa w czuwaniu")
	for i in 30:
		model.motion_context({"grounded": true, "winding": true, "windup_duration": 0.9, "windup_remaining": 0.9 - i / 60.0})
		model.pose(1.0 / 60.0, "windup", false, Color.WHITE)
	check(lamp.visible and lamp.light_energy > 1.0, "światło zapowiedzi")
	model.die()
	for i in 60:
		model.pose(1.0 / 60.0, "death", false, Color.WHITE)
	check(not lamp.visible, "po śmierci bez lampy")
	model.free()
	quit(1 if failed else 0)
