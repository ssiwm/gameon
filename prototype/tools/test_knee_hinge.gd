extends SceneTree
## Kolano jako zawias i stopa przy goleni (char3d.gd `_align_knees`): w każdym stanie z klipem (postój, bieg, kucanie, marsz w kucki, skok,
## spadanie, reanimacja, pchanie, sam klip upadku bez ragdolla) dla obu zwrotów i kilku modeli, klatka po klatce:
##  (1) bez przeprostu — zgięcie wokół anatomicznej osi kolana (`_leg_hinge`) najmniej FLEX_MIN;
##  (2) bez wygięcia w bok — goleń najwyżej SIDE_MAX od płaszczyzny zgięcia uda;
##  (3) bez skrętu kolana — goleń względem uda najwyżej TWIST_MAX wokół osi goleni;
##  (4) stopa skręcona względem goleni (obrót od spoczynku rozłożony na skręt wokół osi goleni i wychylenie) najwyżej ANKLE_TWIST.
## Przed poprawką: bieg — przeprost 27°, kolano 54–72° w bok; reanimacja — skręt kolana 51°; stopa skręcona do 68° (klipy ok. 50°).
## Przeniesienie stóp z klipów (char_clips.gd `_flat_ref`), na surowym klipie bez IK i `_align_knees`:
##  (5) poprawka „stopy płasko” to samo pochylenie — bez skrętu wokół pionu (najwyżej YAW_TOL);
##  (6) w postoju stopy płasko: pochylenie pięta–palce najwyżej FLAT_TOL od spoczynku modelu;
##  (7) w biegu, truchcie, kucaniu i marszu w kucki stopa patrzy jak przód zgiętego kolana: średnio najwyżej FOOT_KNEE_MAX po każdej
##      stronie i podobnie po obu (różnica średnich najwyżej FOOT_KNEE_ASYM). Przed poprawką pełny obrót 1. klatki postoju źródła
##      (ciało obrócone o 13°, stopy o 26–28° wokół pionu) kręcił prawą stopę o 29–51° do środka, a lewą do 25° na zewnątrz.
##   godot --headless --path prototype -s tools/test_knee_hinge.gd [-- --verbose]   → ostatni wiersz: [KNEE] PASS / FAIL
const Char3D := preload("res://scripts/char3d.gd")
const Clips := preload("res://scripts/char_clips.gd")
const DT := 1.0 / 60.0
const LOOKS := ["male_scav", "female_medic", "female_scav"]
const STATES := [["idle", 0.0], ["run", 95.0], ["run", 60.0], ["crouch", 0.0], ["crouch_walk", 45.0], ["jump", 0.0], ["fall", 0.0],
		["revive", 0.0], ["push", 45.0], ["down", 0.0]]
const FRAMES := 150
const FLEX_MIN := -1.0          ## °: przeprost kolana
const SIDE_MAX := 6.0           ## °: wygięcie w bok (prawie prosta noga bierze oś z przodu kolana — do kilku stopni od ugięcia)
const TWIST_MAX := 3.0          ## °: skręt goleni względem uda
const ANKLE_SLACK := 0.5        ## °: ponad Char3D.ANKLE_TWIST
const MPFB := "res://art/char3d/mpfb/%s.glb"
const FEET_STATES := ["run", "run_jog", "crouch", "crouch_walk"]   ## stany z klipem, w których kolano jest zgięte (przód kolana określony)
const YAW_TOL := 0.5            ## °: skręt wokół pionu w poprawce „stopy płasko”
const FLAT_TOL := 4.0           ## °: stopa w postoju od pochylenia spoczynku (lokalnie do 2,7°)
const FOOT_KNEE_MAX := 35.0     ## °: średni kierunek stopy od przodu zgiętego kolana (lokalnie do 29°; przed poprawką prawa do 51°)
const FOOT_KNEE_ASYM := 12.0    ## °: różnica średnich lewej i prawej (lokalnie do 6°; przed poprawką 51–71°)
const FLEX_BENT := 20.0         ## °: od takiego zgięcia kolana przód kolana jest określony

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
	await _feet_transfer()
	print("[KNEE] %s" % ("PASS" if _fails == 0 else "FAIL (%d błędów)" % _fails))
	quit(0 if _fails == 0 else 1)


## Przeniesienie stóp z klipów (char_clips.gd `_flat_ref`): (5)–(7) z nagłówka, na surowym klipie (bez IK i `_align_knees`).
func _feet_transfer() -> void:
	var flat: Dictionary = Clips._flat_ref()
	var grest: Dictionary = flat.get("_grest", {})
	var yaw_hi := 0.0
	for bone: String in flat:
		if bone != "_grest":
			var c: Quaternion = (flat[bone] as Quaternion) * (grest[bone] as Transform3D).basis.get_rotation_quaternion().inverse()
			yaw_hi = maxf(yaw_hi, rad_to_deg(Clips.yaw_part(c).get_angle()))
	_check("poprawka stóp bez skrętu wokół pionu: %.2f°" % yaw_hi, flat.size() > 1 and yaw_hi <= YAW_TOL)
	var flat_hi := 0.0
	var mean_hi := 0.0
	var asym_hi := 0.0
	var where := ["", "", ""]
	for look in LOOKS:
		var scene: Node = (load(MPFB % look) as PackedScene).instantiate()
		root.add_child(scene)
		await process_frame
		var sk: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
		var idle := _clip_feet(sk, String(Clips.CLIPS["idle"]["file"]))
		for si in 2:
			if float(idle["flat"][si]) > flat_hi:
				flat_hi = idle["flat"][si]
				where[0] = "%s %s" % [look, ["Left", "Right"][si]]
		for state: String in FEET_STATES:
			var r := _clip_feet(sk, String(Clips.CLIPS[state]["file"]))
			var m: PackedFloat32Array = r["knee"]
			if _verbose:
				print("  %s %s: stopa od przodu kolana L %.1f° P %.1f°" % [look, state, m[0], m[1]])
			for si in 2:
				if absf(m[si]) > mean_hi:
					mean_hi = absf(m[si])
					where[1] = "%s %s %s" % [look, state, ["Left", "Right"][si]]
			if absf(m[0] - m[1]) > asym_hi:
				asym_hi = absf(m[0] - m[1])
				where[2] = "%s %s" % [look, state]
		scene.free()
	_check("stopy płasko w postoju: %.1f° od spoczynku (%s)" % [flat_hi, where[0]], flat_hi <= FLAT_TOL)
	_check("stopa jak przód kolana: średnio %.1f° (%s)" % [mean_hi, where[1]], mean_hi <= FOOT_KNEE_MAX)
	_check("stopy symetrycznie: różnica %.1f° (%s)" % [asym_hi, where[2]], asym_hi <= FOOT_KNEE_ASYM)


## Surowy klip `file` na szkielecie `sk`, klatka po klatce: "flat" — największe odchylenie pochylenia pięta–palce od spoczynku (°)
## dla [lewej, prawej]; "knee" — średni kąt stopy od przodu kolana wokół osi goleni (°, dodatni na zewnątrz), w klatkach ze zgiętym kolanem.
static func _clip_feet(sk: Skeleton3D, file: String) -> Dictionary:
	var a := Clips.clip(file, sk)
	var flat_dev := PackedFloat32Array([0.0, 0.0])
	var knee := PackedFloat32Array([0.0, 0.0])
	var n := PackedInt32Array([0, 0])
	var hips := sk.get_bone_global_rest(sk.find_bone("mixamorig_Hips")).origin
	var t := 0.0
	while a != null and t <= a.length + 1e-4:
		for tr in a.get_track_count():
			var bi := sk.find_bone(String(a.track_get_path(tr).get_concatenated_subnames()))
			if bi < 0:
				continue
			if a.track_get_type(tr) == Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bi, a.rotation_track_interpolate(tr, t))
			elif a.track_get_type(tr) == Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(bi, a.position_track_interpolate(tr, t))
		sk.force_update_all_bone_transforms()
		for si in 2:
			var side: String = ["Left", "Right"][si]
			var up := sk.find_bone("mixamorig_" + side + "UpLeg")
			var kn := sk.find_bone("mixamorig_" + side + "Leg")
			var ft := sk.find_bone("mixamorig_" + side + "Foot")
			var toe := sk.find_bone("mixamorig_" + side + "ToeBase")
			var h := sk.get_bone_global_pose(up).origin
			var k := sk.get_bone_global_pose(kn).origin
			var f := sk.get_bone_global_pose(ft).origin
			var ff := sk.get_bone_global_pose(toe).origin - f
			var ff0 := sk.get_bone_global_rest(toe).origin - sk.get_bone_global_rest(ft).origin
			flat_dev[si] = maxf(flat_dev[si], absf(rad_to_deg(asin(clampf(ff.normalized().y, -1.0, 1.0)) - asin(clampf(ff0.normalized().y, -1.0, 1.0)))))
			if rad_to_deg((k - h).angle_to(f - k)) < FLEX_BENT:
				continue
			var ax := (f - k).normalized()
			var line := (f - h).normalized()
			var kf := (k - h) - line * (k - h).dot(line)             # przód kolana: od linii biodro–kostka do kolana
			kf -= ax * kf.dot(ax)
			ff -= ax * ff.dot(ax)
			var lat := Vector3(0.0, 0.0, signf(sk.get_bone_global_rest(ft).origin.z - hips.z))
			var ang := rad_to_deg(atan2(kf.cross(ff).dot(ax), kf.dot(ff)))
			knee[si] += ang if kf.cross(lat).dot(ax) >= 0.0 else -ang
			n[si] += 1
		t += 1.0 / 30.0
	for i in sk.get_bone_count():
		sk.reset_bone_pose(i)
	for si in 2:
		knee[si] = knee[si] / maxi(n[si], 1)
	return {"flat": flat_dev, "knee": knee}
