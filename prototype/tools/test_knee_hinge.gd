extends SceneTree
## Kolano jako zawias i stopa przy goleni (char3d.gd `_align_knees`): w każdym stanie z klipem (postój, bieg, kucanie, marsz w kucki, skok,
## spadanie, reanimacja, pchanie, sam klip upadku bez ragdolla) dla obu zwrotów i kilku modeli, klatka po klatce:
##  (1) bez przeprostu — zgięcie wokół anatomicznej osi kolana (`_leg_hinge`) najmniej FLEX_MIN;
##  (2) bez wygięcia w bok — goleń najwyżej SIDE_MAX od płaszczyzny zgięcia uda;
##  (3) bez skrętu kolana — goleń względem uda najwyżej TWIST_MAX wokół osi goleni;
##  (4) stopa skręcona względem goleni (obrót od spoczynku rozłożony na skręt wokół osi goleni i wychylenie) najwyżej ANKLE_TWIST.
## Przed poprawką: bieg — przeprost 27°, kolano 54–72° w bok; reanimacja — skręt kolana 51°; stopa skręcona do 68° (klipy ok. 50°).
##   godot --headless --path prototype -s tools/test_knee_hinge.gd [-- --verbose]   → ostatni wiersz: [KNEE] PASS / FAIL
const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const LOOKS := ["male_scav", "female_medic", "female_scav"]
const STATES := [["idle", 0.0], ["run", 95.0], ["run", 60.0], ["crouch", 0.0], ["crouch_walk", 45.0], ["jump", 0.0], ["fall", 0.0],
		["revive", 0.0], ["push", 45.0], ["down", 0.0]]
const FRAMES := 150
const FLEX_MIN := -1.0          ## °: przeprost kolana
const SIDE_MAX := 6.0           ## °: wygięcie w bok (prawie prosta noga bierze oś z przodu kolana — do kilku stopni od ugięcia)
const TWIST_MAX := 3.0          ## °: skręt goleni względem uda
const ANKLE_SLACK := 0.5        ## °: ponad Char3D.ANKLE_TWIST

var _fails := 0
var _verbose := false


func _check(name: String, ok: bool) -> void:
	print("[KNEE] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_verbose = "--verbose" in OS.get_cmdline_user_args()
	_run.call_deferred()


## [zgięcie, wygięcie w bok, skręt kolana, skręt stopy] (°) nogi `side` w bieżącej pozie.
static func knee_state(c: Node2D, side: String) -> Vector4:
	var sk: Skeleton3D = c._sk
	var up := sk.find_bone("mixamorig_" + side + "UpLeg")
	var kn := sk.find_bone("mixamorig_" + side + "Leg")
	var ft := sk.find_bone("mixamorig_" + side + "Foot")
	var tg := sk.get_bone_global_pose(up)
	var kg := sk.get_bone_global_pose(kn)
	var fg := sk.get_bone_global_pose(ft)
	var hinge: Vector3 = (tg.basis.orthonormalized() * (c._leg_hinge[side][0] as Vector3)).normalized()
	var thigh := (kg.origin - tg.origin).normalized()
	var shin := (fg.origin - kg.origin).normalized()
	var flex := rad_to_deg(thigh.signed_angle_to(shin - hinge * shin.dot(hinge), hinge))
	var side_deg := rad_to_deg(asin(clampf(shin.dot(hinge), -1.0, 1.0)))
	# skręt goleni: lokalny obrót względem spoczynku, część wokół osi kości (Y)
	var q := sk.get_bone_rest(kn).basis.get_rotation_quaternion().inverse() * sk.get_bone_pose_rotation(kn)
	var knee_tw := rad_to_deg(wrapf(2.0 * atan2(q.y, q.w), -PI, PI))
	# stopa w układzie goleni względem spoczynku, skręt wokół osi goleni
	var rel := kg.basis.orthonormalized().inverse() * fg.basis.orthonormalized()
	var kr := sk.get_bone_global_rest(kn)
	var fr := sk.get_bone_global_rest(ft)
	var rel0 := kr.basis.orthonormalized().inverse() * fr.basis.orthonormalized()
	var qa := (rel * rel0.inverse()).get_rotation_quaternion()
	var ax := (kr.basis.orthonormalized().inverse() * (fr.origin - kr.origin)).normalized()
	var ankle := rad_to_deg(wrapf(2.0 * atan2(Vector3(qa.x, qa.y, qa.z).dot(ax), qa.w), -PI, PI))
	return Vector4(flex, side_deg, knee_tw, ankle)


func _run() -> void:
	await process_frame
	var flex_lo := INF
	var side_hi := 0.0
	var tw_hi := 0.0
	var ankle_hi := 0.0
	var where := ["", "", "", ""]
	for look in LOOKS:
		for spec in STATES:
			for facing in [1.0, -1.0]:
				var c := Char3D.new()
				root.add_child(c)
				c.setup(look, "m83")
				c.ragdoll_on = false                          # sam klip upadku: ragdoll sprawdza test_player_ragdoll.gd
				for f in 30:
					c.update(DT, "idle", facing, Vector2(facing, 0.0), 0.0)
				var tag := "%s %s v%.0f f%+.0f" % [look, spec[0], spec[1], facing]
				for f in FRAMES:
					c.update(DT, spec[0], facing, Vector2(facing, 0.0), spec[1])
					for side in ["Left", "Right"]:
						var v := knee_state(c, side)
						if v.x < flex_lo:
							flex_lo = v.x
							where[0] = tag + " " + side
						if absf(v.y) > side_hi:
							side_hi = absf(v.y)
							where[1] = tag + " " + side
						if absf(v.z) > tw_hi:
							tw_hi = absf(v.z)
							where[2] = tag + " " + side
						if absf(v.w) > ankle_hi:
							ankle_hi = absf(v.w)
							where[3] = tag + " " + side
				if _verbose:
					print("  %s: zgięcie od %.1f°, bok %.1f°, skręt %.1f°, stopa %.1f°" % [tag, flex_lo, side_hi, tw_hi, ankle_hi])
				c.free()
	_check("bez przeprostu: zgięcie od %.1f° (%s)" % [flex_lo, where[0]], flex_lo >= FLEX_MIN)
	_check("bez wygięcia w bok: %.1f° (%s)" % [side_hi, where[1]], side_hi <= SIDE_MAX)
	_check("bez skrętu kolana: %.1f° (%s)" % [tw_hi, where[2]], tw_hi <= TWIST_MAX)
	_check("stopa przy goleni: skręt %.1f° (%s)" % [ankle_hi, where[3]], ankle_hi <= Char3D.ANKLE_TWIST + ANKLE_SLACK)
	print("[KNEE] %s" % ("PASS" if _fails == 0 else "FAIL (%d błędów)" % _fails))
	quit(0 if _fails == 0 else 1)
