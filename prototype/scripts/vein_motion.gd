extends RefCounted
class_name VeinMotion
## Sterownik szkieletu Żyły (bossa misji 1.3 „Gniazdo”, raport Zyla-AAA.md Etap 2–3).
## Każda kość jest ustawiana co klatkę od jej dokładnej pozy spoczynkowej (`_rest_rot[i]` / `_rest_pos[i]`,
## nigdy addytywnie!), a obroty są zadawane w jednolitym układzie modelu (+X prawo, +Y góra, +Z przód do kamery)
## i przeliczane na układ lokalny kości przez `_grest_rot[i]`.
## Obsługuje zarówno Układ 1 (31 kości), jak i Układ 2 (36 kości z 5-kostnym ogonem-biczem `Tail_0..4`).

const VEIN_FACE_YAW := 35.0      ## °: maksymalny obrót korpusu do celu (paszcza zostaje czytelna dla kamery)
const TENTS := ["Tent_FL", "Tent_FR", "Tent_ML", "Tent_MR", "Tent_BL", "Tent_BR"]

var _sk: Skeleton3D
var _b: Dictionary = {}          ## nazwa kości → indeks w Skeleton3D
var _rest_rot: Array[Quaternion] = []
var _rest_pos: Array[Vector3] = []
var _grest_rot: Array[Quaternion] = []
var _has_tail := false
var _t := 0.0
var _jaw_cur := 0.0              ## wygładzony kąt rozwarcia żuchwy [°] (>0 = otwieranie w dół)
var _dormant_k := 0.0            ## 0 = aktywna, 1 = uśpiona pod pancerzem
var _wind_k := 0.0               ## 0..1: natężenie zapowiedzi ataku
var _spit_k := 0.0               ## 0..1: poza plucia
var _stun_k := 0.0               ## 0..1: odrzucenie głowy w oślepieniu
var _atk_side := 1.0             ## strona ostatniego ataku (−1 lewo, +1 prawo)
var _face_s := 0.0               ## wygładzony obrót (−1..+1)
var _debug_pose := ""            ## opcjonalna poza diagnostyczna dla plansz Etapu 2 ("", "rest", "extreme")

func setup(sk: Skeleton3D) -> bool:
	_sk = sk
	_b.clear()
	_rest_rot.clear()
	_rest_pos.clear()
	_grest_rot.clear()
	if _sk == null:
		return false
	var n := _sk.get_bone_count()
	_rest_rot.resize(n)
	_rest_pos.resize(n)
	_grest_rot.resize(n)
	for i in n:
		_b[_sk.get_bone_name(i)] = i
		var lr := _sk.get_bone_rest(i)
		var gr := _sk.get_bone_global_rest(i)
		_rest_rot[i] = lr.basis.get_rotation_quaternion().normalized()
		_rest_pos[i] = lr.origin
		_grest_rot[i] = gr.basis.get_rotation_quaternion().normalized()
	_has_tail = _b.has("Tail_0") and _b.has("Tail_4")
	_sk.reset_bone_poses()
	return _b.has("Root") and _b.has("Torso") and _b.has("Spine") and _b.has("Head") and _b.has("Jaw")

func has_tail() -> bool:
	return _has_tail

func set_debug_pose(mode: String) -> void:
	_debug_pose = mode

func reset() -> void:
	_t = 0.0
	_jaw_cur = 0.0
	_dormant_k = 0.0
	_wind_k = 0.0
	_spit_k = 0.0
	_stun_k = 0.0
	_debug_pose = ""
	if _sk != null:
		_sk.reset_bone_poses()

## Obrót kości od pozy spoczynkowej zadany w układzie modelu (+X prawo, +Y góra, +Z przód do kamery):
##   rx > 0: pochylenie przodu (+Z) w dół (−Y) [np. otwarcie żuchwy `Jaw` w dół]
##   ry > 0: skręt przodu (+Z) w prawo (+X)
##   rz > 0: uniesienie prawej strony (+X) w górę (+Y) [i opuszczenie lewej (−X)]
func _rot(name: String, rx: float, ry: float, rz: float) -> void:
	var idx: int = int(_b.get(name, -1))
	if idx < 0:
		return
	var q_model := Quaternion.from_euler(Vector3(deg_to_rad(rx), deg_to_rad(ry), deg_to_rad(rz)))
	var gr := _grest_rot[idx]
	var q_local := gr.inverse() * q_model * gr
	_sk.set_bone_pose_rotation(idx, (_rest_rot[idx] * q_local).normalized())

## Przesunięcie kości `Root` (lub innej) w układzie modelu (+Y w górę), przeliczone na układ rodzica.
func _pos(name: String, off_model: Vector3) -> void:
	var idx: int = int(_b.get(name, -1))
	if idx < 0:
		return
	var p := _sk.get_bone_parent(idx)
	var local_off := off_model if p < 0 else _grest_rot[p].inverse() * off_model
	_sk.set_bone_pose_position(idx, _rest_pos[idx] + local_off)

## Główny krok pozy szkieletu (wywoływany z `enemy3d.gd` w `pose()` dla `SPEC["vein"]["rig"] == "vein"`).
## Zwraca słownik przesunięć węzła korzenia (`tilt_off`, `pivot_yaw`, `scale_y`).
func step(delta: float, anim: String, face: float, info: Dictionary, dead: bool, dead_t: float, death_dur: float,
		clip: String, clip_t: float, hit_dur: float) -> Dictionary:
	_t += delta
	var k_smooth := 1.0 - exp(-10.0 * delta)
	_face_s = lerpf(_face_s, clampf(face, -1.0, 1.0), k_smooth)

	# Najpierw wyzeruj wszystkie kości do dokładnej pozy spoczynkowej (0 kumulacji!)
	_sk.reset_bone_poses()

	if _debug_pose == "rest":
		return {"tilt_off": Vector3.ZERO, "pivot_yaw": deg_to_rad(VEIN_FACE_YAW) * _face_s, "scale_y": 1.0}
	if _debug_pose == "extreme":
		return _apply_extreme_debug()

	var is_dormant := (anim == "dormant") and not dead
	var is_open := (anim == "open") and not dead
	var is_wind := (anim == "windup") and not dead
	var is_spit := (anim == "spit") and not dead
	var is_stun := bool(info.get("stunned", false)) and not dead
	var aside := float(info.get("atk_side", 0.0))
	if absf(aside) > 0.1:
		_atk_side = signf(aside)
	elif absf(_face_s) > 0.15:
		_atk_side = signf(_face_s)

	_dormant_k = lerpf(_dormant_k, 1.0 if is_dormant else 0.0, 1.0 - exp(-6.0 * delta))
	_wind_k = lerpf(_wind_k, 1.0 if is_wind else 0.0, 1.0 - exp(-12.0 * delta))
	_spit_k = lerpf(_spit_k, 1.0 if is_spit else 0.0, 1.0 - exp(-12.0 * delta))
	_stun_k = lerpf(_stun_k, 1.0 if is_stun else 0.0, 1.0 - exp(-12.0 * delta))

	var jaw_goal := 0.0
	if dead:
		var u := clampf(dead_t / maxf(death_dur, 0.05), 0.0, 1.0)
		jaw_goal = lerpf(28.0, 16.0, smoothstep(0.15, 0.75, u))
	elif is_dormant:
		jaw_goal = -14.0
	elif is_stun:
		jaw_goal = 28.0
	elif is_open:
		jaw_goal = 22.0 + 4.0 * sin(_t * 8.0)
	elif is_spit:
		jaw_goal = 20.0
	elif is_wind:
		jaw_goal = 8.0
	else:
		jaw_goal = -8.0 + 2.5 * sin(_t * 2.4)
	_jaw_cur = lerpf(_jaw_cur, jaw_goal, 1.0 - exp(-14.0 * delta))

	var breath := sin(_t * (1.2 if is_dormant else 2.6))
	var hit_k := 0.0
	if not dead and clip == "hit" and hit_dur > 0.001:
		var hu := clampf(clip_t / hit_dur, 0.0, 1.0)
		hit_k = sin(PI * minf(hu * 1.35, 1.0)) * (1.0 - hu)

	# 1. Śmierć na szkielecie
	if dead:
		var u := clampf(dead_t / maxf(death_dur, 0.05), 0.0, 1.0)
		var sag := smoothstep(0.04, 0.55, u)
		var spasm := sin(dead_t * 26.0) * (1.0 - sag) * 4.0
		_pos("Root", Vector3(0.0, -0.14 * sag, 0.0))
		_rot("Torso", 12.0 * sag + spasm * 0.4, 0.0, 5.0 * sag)
		_rot("Spine", 14.0 * sag, 0.0, spasm * 0.5)
		_rot("Head", -8.0 * sag + spasm, 0.0, 0.0)
		_rot("Jaw", _jaw_cur, 0.0, 0.0)
		_rot("Arm_L", 16.0 * sag, 0.0, 18.0 * sag)
		_rot("ForeArm_L", 12.0 * sag, 0.0, 10.0 * sag)
		_rot("Arm_R", 16.0 * sag, 0.0, -18.0 * sag)
		_rot("ForeArm_R", 12.0 * sag, 0.0, -10.0 * sag)
		for ti in TENTS.size():
			var tn: String = TENTS[ti]
			_rot(tn + "_0", 8.0 * sag, 0.0, spasm * 0.4)
			_rot(tn + "_1", 6.0 * sag, 0.0, 0.0)
		if _has_tail:
			for i in 5:
				_rot("Tail_%d" % i, 6.0 * sag, 0.0, -6.0 * sag)
		return {
			"tilt_off": Vector3(sin(dead_t * 28.0) * 0.04 * (1.0 - sag), 0.0, 0.0),
			"pivot_yaw": deg_to_rad(VEIN_FACE_YAW) * _face_s,
			"scale_y": 1.0 - 0.14 * smoothstep(0.30, 0.92, u),
		}

	# 2. Korpus i głowa (oddech, skulenie w dormant, odrzut w STUN, pochylenie w ataku)
	var crouch_y := -0.07 * _dormant_k + 0.012 * breath * (1.0 - 0.6 * _dormant_k)
	_pos("Root", Vector3(0.0, crouch_y, 0.0))
	var torso_pitch := 8.0 * _dormant_k - 5.0 * _stun_k - 4.0 * _spit_k + 1.8 * breath
	var spine_yaw := 8.0 * _face_s + 8.0 * _wind_k * _atk_side
	var head_pitch := 8.0 * _dormant_k - 12.0 * _stun_k - 7.0 * _spit_k - 3.0 * (1.0 if is_open else 0.0) + 4.0 * hit_k
	_rot("Torso", torso_pitch, spine_yaw * 0.4, 0.0)
	_rot("Spine", 4.0 * _dormant_k - 4.0 * _stun_k + 1.5 * breath, spine_yaw * 0.6, 0.0)
	_rot("Head", head_pitch, 6.0 * _face_s, sin(_t * 22.0) * 3.5 * _stun_k)
	_rot("Jaw", _jaw_cur, 0.0, 0.0)

	# 3. Ramiona z pazurami (rz < 0 unosi lewe ramię w górę, rz > 0 unosi prawe ramię w górę)
	var l_active := 1.0 if _atk_side < 0.0 else 0.25
	var r_active := 1.0 if _atk_side > 0.0 else 0.25
	var arm_open := (1.0 if is_open else 0.0) + 0.8 * _stun_k
	var l_lift := -14.0 * _dormant_k + 16.0 * arm_open + 24.0 * _wind_k * l_active + 2.5 * breath
	var r_lift := -14.0 * _dormant_k + 16.0 * arm_open + 24.0 * _wind_k * r_active + 2.5 * breath
	_rot("Arm_L", -8.0 * arm_open - 10.0 * _wind_k * l_active, -10.0 * arm_open, -l_lift)
	_rot("ForeArm_L", -10.0 * _wind_k * l_active, -8.0 * arm_open, -8.0 * l_active * _wind_k)
	_rot("Claw_L", -8.0 * arm_open, 0.0, -6.0 * _wind_k * l_active)

	_rot("Arm_R", -8.0 * arm_open - 10.0 * _wind_k * r_active, 10.0 * arm_open, r_lift)
	_rot("ForeArm_R", -10.0 * _wind_k * r_active, 8.0 * arm_open, 8.0 * r_active * _wind_k)
	_rot("Claw_R", -8.0 * arm_open, 0.0, 6.0 * _wind_k * r_active)

	# 4. 6 łańcuchów macek (żywe falowanie w walce, powolne w dormant)
	var amp := lerpf(1.0, 0.25, _dormant_k)
	var spd := 2.4 if not is_wind else 4.2
	for ti in TENTS.size():
		var tn: String = TENTS[ti]
		var is_left := ti in [0, 2, 4]
		var sgn := -1.0 if is_left else 1.0
		var ph := _t * spd + float(ti) * 1.15
		var side_boost := 1.0 if (is_left == (_atk_side < 0.0)) else 0.35
		var lift := 10.0 * _wind_k * side_boost
		_rot(tn + "_0", (3.5 * sin(ph)) * amp, 4.0 * cos(ph * 0.8) * amp, sgn * (lift + 4.0 * sin(ph)) * amp)
		_rot(tn + "_1", (5.0 * sin(ph - 0.7)) * amp, 5.0 * cos(ph * 0.8 - 0.6) * amp, sgn * (lift * 0.7 + 5.0 * sin(ph - 0.7)) * amp)
		_rot(tn + "_2", (6.0 * sin(ph - 1.4)) * amp, 6.0 * cos(ph * 0.8 - 1.2) * amp, sgn * (5.0 * sin(ph - 1.4)) * amp)

	# 5. Ogon-bicz (Układ 2): faluje po prawej stronie, unosi się gotów do zamachu SWEEP
	if _has_tail:
		var t_amp := lerpf(1.0, 0.2, _dormant_k)
		var t_lift := 14.0 * _wind_k + 8.0 * arm_open
		for i in 5:
			var fi := float(i)
			var w := sin(_t * 2.8 - fi * 0.65) * (3.5 + fi * 1.2) * t_amp
			var sw := cos(_t * 2.1 - fi * 0.55) * (3.0 + fi * 1.0) * t_amp
			_rot("Tail_%d" % i, -t_lift * 0.35 + w * 0.5, sw, t_lift * (0.55 + 0.1 * fi) + w)

	return {
		"tilt_off": Vector3(sin(clip_t * 60.0) * 0.05 * hit_k, 0.0, 0.0),
		"pivot_yaw": deg_to_rad(VEIN_FACE_YAW) * _face_s,
		"scale_y": 1.0 - 0.03 * hit_k,
	}

## Skrajna poza diagnostyczna dla plansz wariantów Etapu 2 (rozwarta paszcza, uniesione ramiona, smagnięcie macką i ogonem).
func _apply_extreme_debug() -> Dictionary:
	_pos("Root", Vector3.ZERO)
	_rot("Torso", -4.0, 8.0, 0.0)
	_rot("Spine", -6.0, 8.0, 0.0)
	_rot("Head", -10.0, 5.0, 0.0)
	_rot("Jaw", 28.0, 0.0, 0.0)
	_rot("Arm_L", -10.0, -10.0, -20.0)
	_rot("ForeArm_L", -12.0, -8.0, -12.0)
	_rot("Claw_L", -8.0, 0.0, -6.0)
	_rot("Arm_R", -12.0, 12.0, 22.0)
	_rot("ForeArm_R", -12.0, 8.0, 12.0)
	_rot("Claw_R", -8.0, 0.0, 8.0)
	_rot("Tent_FL_0", -10.0, -10.0, -16.0)
	_rot("Tent_FL_1", -12.0, -12.0, -18.0)
	_rot("Tent_FR_0", -10.0, 10.0, 16.0)
	_rot("Tent_MR_0", -12.0, 10.0, 18.0)
	_rot("Tent_MR_1", -12.0, 8.0, 16.0)
	if _has_tail:
		_rot("Tail_0", -6.0, 8.0, 14.0)
		_rot("Tail_1", -10.0, 10.0, 20.0)
		_rot("Tail_2", -12.0, 8.0, 22.0)
		_rot("Tail_3", -10.0, 6.0, 18.0)
		_rot("Tail_4", -6.0, 4.0, 12.0)
	return {"tilt_off": Vector3.ZERO, "pivot_yaw": deg_to_rad(14.0), "scale_y": 1.0}
