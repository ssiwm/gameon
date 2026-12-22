extends RefCounted
## Ruch Żyły (boss misji 1.3 „Gniazdo”) na jej własnym szkielecie z `tools/rig_vein.py` (raport Zyla-AAA.md, Etap 2–3).
##
## Zasady:
## - Każda klatka liczy się od pozy spoczynkowej: warstwy (oddech, stan walki, trafienie, śmierć) dodają obroty do `_rv`, a każda kość
##   jest zapisywana raz. Nic się nie kumuluje.
## - Obroty to wektory w stopniach w układzie modelu: +X prawo, +Y góra, +Z przód (do kamery). rx > 0 pochyla przód w dół,
##   ry > 0 skręca przód w prawo, rz > 0 unosi prawą stronę.
## - Macki wiszą na `Root`. Gdy tułów się rusza, ich nasady idą z nim, a stopy zostają na podłodze (`_chain`).
## - Fazy fal są całkowane (`_wave`, `_breath`), więc zmiana tempa nie przeskakuje pozy.

const FACE_YAW := 35.0           ## °: największy obrót bryły do celu (paszcza zostaje czytelna dla kamery); limit ściany hali w rig_vein.py
## Macka → [liczba kości, zakres fali]: leżące na podłodze pełzają, nogi-łuki tylko przenoszą ciężar.
const TENTS := {
	"Tent_A": [4, 1.0], "Tent_B": [4, 0.9], "Tent_C": [3, 1.0], "Tent_D": [4, 1.0], "Tent_E": [4, 0.7],
	"Tent_F": [3, 0.16], "Tent_G": [2, 0.16], "Tent_H": [2, 0.2], "Tent_I": [3, 0.14], "Tent_J": [2, 0.2], "Tent_K": [3, 0.16],
}
const TAIL := 6
const BODY := ["Root", "Torso", "Spine", "Head", "Jaw", "Arm_L", "ForeArm_L", "Claw_L", "Arm_R", "ForeArm_R", "Claw_R"]
const LASH := 1                  ## = boss.gd Atk.LASH
const SWEEP := 3                 ## = boss.gd Atk.SWEEP
const GIRTH := Vector2(0.17, 0.05)      ## połowa grubości macki u nasady i na końcu: tak nisko nad posadzkę schodzą stawy
const BASE_LOW := 0.215          ## niżej nasada macki nie schodzi z tułowiem: grube mięso u nasady leży wtedy na posadzce
const HIT_T := 0.32              ## s: odruch po trafieniu
const JAW_SHUT := -14.0          ## °: szczęka uśpionej

var _sk: Skeleton3D
var _b: Dictionary = {}          ## nazwa kości → indeks
var _rest_rot: Array[Quaternion] = []
var _rest_pos: Array[Vector3] = []
var _grest: Array[Transform3D] = []
var _gq: Array[Quaternion] = []
var _rv := PackedVector3Array()  ## suma obrotów tej klatki [°] na kość
var _off := {}                   ## indeks kości → przesunięcie w układzie modelu (Root, Torso)
var _chains: Array[Dictionary] = []   ## macki: {bones, pts (stawy + koniec), lift (osie unoszenia), amp, ph}
var _tail := {}
var _wave := 0.0                 ## faza macek [rad]
var _breath := 0.0               ## faza oddechu [rad]
var _look := 0.0                 ## faza rozglądania [rad]
var _dormant_k := 1.0
var _open_k := 0.0
var _wind_k := 0.0
var _sweep_k := 0.0              ## udział zamachu na falę (oburącz) w zapowiedzi
var _spit_k := 0.0
var _stun_k := 0.0
var _jaw := JAW_SHUT
var _side := 1.0                 ## strona ostatniego ataku
var _side_s := 1.0               ## to samo, płynnie: zmiana strony nie przeskakuje ramion
var _hit_t := HIT_T
var _hit_k := 0.0                ## siła ostatniego odruchu 0–1
var _deck := 0.0                 ## strona dolnego pomostu przy tej gardzieli (`view_info` „deck”): ogon po prawej nie wchodzi w deski

func setup(sk: Skeleton3D) -> bool:
	_sk = sk
	if _sk == null:
		return false
	var n := _sk.get_bone_count()
	_b.clear()
	_chains.clear()
	_rest_rot.resize(n)
	_rest_pos.resize(n)
	_grest.resize(n)
	_gq.resize(n)
	_rv.resize(n)
	for i in n:
		_b[_sk.get_bone_name(i)] = i
		var rest := _sk.get_bone_rest(i)
		_rest_rot[i] = rest.basis.get_rotation_quaternion()
		_rest_pos[i] = rest.origin
		_grest[i] = _sk.get_bone_global_rest(i)
		_gq[i] = _grest[i].basis.get_rotation_quaternion()
	for nm: String in BODY:
		if not _b.has(nm):
			return false
	var k := 0
	for nm: String in TENTS:
		var c := _chain_data(nm, int(TENTS[nm][0]))
		if c.is_empty():
			return false
		c["amp"] = float(TENTS[nm][1])
		c["ph"] = float(k) * 1.7
		_chains.append(c)
		k += 1
	_tail = _chain_data("Tail", TAIL)
	if _tail.is_empty():
		return false
	reset()
	return true

## Stan uśpionej bestii: po wczytaniu, po śmierci i po restarcie misji.
func reset() -> void:
	_dormant_k = 1.0
	_open_k = 0.0
	_wind_k = 0.0
	_sweep_k = 0.0
	_spit_k = 0.0
	_stun_k = 0.0
	_jaw = JAW_SHUT
	_side = 1.0
	_side_s = 1.0
	_hit_t = HIT_T
	if _sk != null:
		_sk.reset_bone_poses()

## Trafienie z pocisku: osobna warstwa, więc nie przerywa ciosu ani zapowiedzi. `strength` 1 = w otwartą paszczę, mniej = w pancerz.
func hit(strength: float) -> void:
	if _hit_t < HIT_T * 0.5 and strength <= _hit_k:
		return
	_hit_t = 0.0
	_hit_k = clampf(strength, 0.0, 1.0)

func _chain_data(prefix: String, n: int) -> Dictionary:
	var bones := PackedInt32Array()
	var pts := PackedVector3Array()
	var lift := PackedVector3Array()
	for i in n:
		var idx: int = _b.get("%s_%d" % [prefix, i], -1)
		if idx < 0:
			return {}
		bones.append(idx)
		pts.append(_grest[idx].origin)
	pts.append(_tip(bones, pts))
	for i in n:
		var d := (pts[i + 1] - pts[i]).normalized()
		var side := Vector3(d.x, 0.0, d.z)
		if side.length() < 0.35:                  # odcinek prawie pionowy: „w górę” znaczy na zewnątrz od ciała
			side = Vector3(pts[i].x, 0.0, pts[i].z)
		lift.append(side.normalized().cross(Vector3.UP))
	return {"bones": bones, "pts": pts, "lift": lift}

## Koniec ostatniej kości: glTF nie niesie długości kości, więc bierze go z kierunku ostatniej kości (oś Y) i długości poprzedniej.
func _tip(bones: PackedInt32Array, pts: PackedVector3Array) -> Vector3:
	var last := bones[bones.size() - 1]
	return pts[pts.size() - 1] + _grest[last].basis.y.normalized() * pts[pts.size() - 1].distance_to(pts[pts.size() - 2])

func _add(nm: String, rx: float, ry: float, rz: float) -> void:
	_rv[_b[nm]] += Vector3(rx, ry, rz)

static func _q(v: Vector3) -> Quaternion:
	var a := v.length()
	return Quaternion(v / a, deg_to_rad(a)) if a > 0.0001 else Quaternion.IDENTITY

## Zapis kości: obrót `q` w układzie modelu, względem ustawionego już rodzica.
func _turn(i: int, q: Quaternion) -> void:
	_sk.set_bone_pose_rotation(i, _rest_rot[i] * (_gq[i].inverse() * q * _gq[i]))

## Jedna klatka. `anim` i `info` z boss.gd (`_pose_for`, `view_info`), `face` −1…1 już wygładzone przez bossa.
## `draw` = false: bestia pod podłogą, biegną tylko wagi i zegary. Zwraca ruch całej bryły dla `enemy3d.gd`: drżenie w bok [m],
## obrót wokół pionu [rad] i skalę wysokości.
func step(delta: float, anim: String, face: float, info: Dictionary, dead: bool, dead_t: float, draw := true) -> Dictionary:
	face = clampf(face, -1.0, 1.0)
	_deck = float(info.get("deck", 0.0))
	_rv.fill(Vector3.ZERO)
	_off.clear()
	if not dead:
		_weights(delta, anim, face, info)
	var live := 1.0 - smoothstep(0.0, 0.35, dead_t) if dead else 1.0      # śmierć przejmuje pozę, w której zastała bestię
	_breath += delta * lerpf(2.6, 1.2, _dormant_k) * live
	_wave += delta * lerpf(lerpf(2.2, 3.8, _wind_k), 0.8, _dormant_k) * live
	_look += delta
	_hit_t += delta
	if not draw:
		return {}
	_live_pose(live)
	if dead:
		_death_pose(dead_t, face)
	_write(live, dead_t if dead else 0.0)
	var hit := _hit_now() * live
	return {
		"shake": sin(_hit_t * 60.0) * 0.05 * hit,
		"yaw": deg_to_rad(FACE_YAW) * face * (1.0 - 0.12 * _fall(dead_t) if dead else 1.0),      # padając, odwraca się o 4° od tylnej ściany: ugięte nogi potrzebują miejsca
		"squash": 1.0 - 0.13 * _fall(dead_t) - _thud(dead_t) if dead else 1.0,     # od posadzki: ciężar rozpłaszcza zwłoki, nic nie wchodzi w beton
	}

func _weights(delta: float, anim: String, face: float, info: Dictionary) -> void:
	var stunned := bool(info.get("stunned", false))
	var aside := float(info.get("atk_side", 0.0))
	if absf(aside) > 0.1:
		_side = signf(aside)
	elif absf(face) > 0.15 and anim != "windup":
		_side = signf(face)
	var slow := 1.0 - exp(-6.0 * delta)
	var fast := 1.0 - exp(-12.0 * delta)
	var sweep := 1.0 if int(info.get("atk", 0)) == SWEEP else 0.0
	if anim == "windup" and _wind_k < 0.02:      # nowa zapowiedź: od pierwszej klatki właściwa ręka (albo obie), nie ta z poprzedniego ataku
		_side_s = _side
		_sweep_k = sweep
	_side_s = lerpf(_side_s, _side, fast)
	_dormant_k = lerpf(_dormant_k, 1.0 if anim == "dormant" else 0.0, slow)
	_wind_k = lerpf(_wind_k, 1.0 if anim == "windup" else 0.0, fast)
	if anim == "windup":
		_sweep_k = lerpf(_sweep_k, sweep, fast)
	_spit_k = lerpf(_spit_k, 1.0 if anim == "spit" else 0.0, fast)
	_stun_k = lerpf(_stun_k, 1.0 if stunned else 0.0, fast)
	_open_k = lerpf(_open_k, 1.0 if anim == "open" and not stunned else 0.0, fast)
	var goal := -8.0 + 2.5 * sin(_breath)
	if stunned:
		goal = 26.0
	elif anim == "dormant":
		goal = JAW_SHUT
	elif anim == "open":
		goal = 23.0 + 3.0 * sin(_look * 8.0)
	elif anim == "spit":
		goal = 18.0
	elif anim == "windup":
		goal = 8.0
	_jaw = lerpf(_jaw, goal, 1.0 - exp(-14.0 * delta))

func _hit_now() -> float:
	if _hit_t >= HIT_T:
		return 0.0
	var u := _hit_t / HIT_T
	return _hit_k * sin(PI * minf(u * 1.35, 1.0)) * (1.0 - u)

## Poza żywej bestii, przemnożona przez `k` (gaśnie na początku śmierci).
func _live_pose(k: float) -> void:
	var awake := 1.0 - _dormant_k
	var br := sin(_breath)
	var hit := _hit_now()
	# uśpiona: tułów osiada na nogach, głowa i ręce zwieszone pod pancerzem
	_add("Torso", k * (1.1 * br - 4.0 * _stun_k - 3.0 * _spit_k - 4.0 * _wind_k * _sweep_k), 0.0, 0.0)
	_add("Spine", k * (15.0 * _dormant_k + 1.4 * br - 6.0 * _stun_k - 4.0 * _spit_k - 5.0 * _wind_k * _sweep_k - 3.0 * hit),
			k * (_wind_k * (1.0 - _sweep_k) * _side_s * 13.0 + awake * 2.0 * sin(_look * 0.53)), k * 1.2 * awake * sin(_look * 0.71))
	_add("Head", k * (20.0 * _dormant_k - 9.0 * _stun_k - 6.0 * _spit_k - 5.0 * _open_k - 5.0 * hit + 1.5 * sin(_breath - 0.8)),
			k * awake * (4.0 * sin(_look * 0.83) - 7.0 * _wind_k * (1.0 - _sweep_k) * _side_s),
			k * (awake * 2.0 * sin(_look * 0.61) + 3.5 * _stun_k * sin(_look * 22.0)))
	_add("Jaw", _jaw * k + 7.0 * hit * k, 0.0, 0.0)
	# odchylona do tyłu oddaje miejsce ścianie: tułów idzie do przodu, stopy stoją
	_off[_b["Torso"]] = Vector3(0.0, k * (0.010 * br - 0.075 * _dormant_k), k * (0.085 * _dormant_k + 0.075 * _stun_k + 0.05 * _spit_k + 0.07 * _wind_k * _sweep_k + 0.01 * _open_k))
	for s: float in [-1.0, 1.0]:
		var suffix := "L" if s < 0.0 else "R"
		var mine := lerpf(clampf(0.5 + 0.5 * s * _side_s, 0.0, 1.0), 1.0, _sweep_k)     # smagnięcie jedną ręką, fala oburącz
		var other := _wind_k * (1.0 - mine)
		var wind := _wind_k * mine
		var spread := maxf(_open_k, 0.8 * _stun_k)
		var sway := awake * 2.2 * sin(_breath - 0.5 - 0.4 * s)
		_add("Arm_" + suffix, k * (-4.0 * spread - 26.0 * wind + 8.0 * other + 12.0 * _dormant_k - 6.0 * _spit_k), k * s * 8.0 * spread,
				k * s * (-9.0 * _dormant_k + 13.0 * spread + 25.0 * wind - 5.0 * other + sway))
		_add("ForeArm_" + suffix, k * (-20.0 * wind - 4.0 * spread + 10.0 * _dormant_k), k * s * 7.0 * spread, k * s * (12.0 * wind + 0.8 * sway))
		_add("Claw_" + suffix, k * (-12.0 * wind - 6.0 * spread + 14.0 * _dormant_k), 0.0, k * s * 5.0 * wind)

## Śmierć: 0,25 s wyprostu z rykiem, potem ciężar ciała siada na nogach (kolana rozchodzą się same, bo stopy stoją), głowa i ręce opadają.
func _death_pose(t: float, face: float) -> void:
	var rear := smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.22, 0.62, t))
	var fall := _fall(t)
	var limp := smoothstep(0.42, 1.25, t)
	var spasm := sin(t * 27.0) * (1.0 - smoothstep(0.1, 0.7, t)) * 3.0
	var lean := _lean_side(face, _side_s) * 7.0
	_off[_b["Torso"]] = (_off[_b["Torso"]] as Vector3) + Vector3(0.0, 0.03 * rear - 0.105 * fall, 0.05 * rear + 0.125 * fall)
	_add("Torso", -5.0 * rear + 5.0 * fall, 0.0, lean * 0.3 * fall)
	_add("Spine", -9.0 * rear + 17.0 * fall + spasm * 0.5, 0.0, lean * 0.8 * fall)
	_add("Head", -12.0 * rear + 18.0 * limp + spasm, lean * 0.8 * limp, lean * limp)
	_add("Jaw", 26.0 * rear + 14.0 * limp, 0.0, 0.0)
	for s: float in [-1.0, 1.0]:
		var suffix := "L" if s < 0.0 else "R"
		_add("Arm_" + suffix, -18.0 * rear + 12.0 * limp, 0.0, s * (20.0 * rear - 8.0 * limp))
		_add("ForeArm_" + suffix, -14.0 * rear + 10.0 * limp, 0.0, s * 6.0 * rear)
		_add("Claw_" + suffix, 14.0 * limp, 0.0, 0.0)

## Strona, na którą pada zwłoka: tam, gdzie patrzyła. Zabita w trakcie zwrotu patrzy jeszcze w starą stronę, a przechył w nową wypychał tylną
## mackę 4 cm w ścianę.
func _lean_side(face: float, side: float) -> float:
	return lerpf(side, signf(face), smoothstep(0.1, 0.4, absf(face)))

## Opadanie zwłok 0–1: przyspiesza jak ciało, nie jak winda.
func _fall(t: float) -> float:
	var k := smoothstep(0.24, 0.86, t)
	return k * k

## Uderzenie bryły o posadzkę: krótki, gasnący przysiad całego modelu.
func _thud(t: float) -> float:
	return 0.05 * exp(-(t - 0.84) * 7.0) * maxf(0.0, cos((t - 0.84) * 16.0)) if t > 0.84 else 0.05 * smoothstep(0.74, 0.84, t)

func _write(live: float, dead_t: float) -> void:
	for nm: String in BODY:
		var i: int = _b[nm]
		_turn(i, _q(_rv[i]))
	var torso: int = _b["Torso"]
	var shift: Vector3 = _off.get(torso, Vector3.ZERO)
	_sk.set_bone_pose_position(torso, _rest_pos[torso] + _gq[_b["Root"]].inverse() * shift)
	var tq := _q(_rv[torso])
	var hub := _grest[torso].origin
	var amp := lerpf(1.0, 0.3, _dormant_k) * live
	for c in _chains:
		var pts: PackedVector3Array = c["pts"]
		var n: int = pts.size() - 1
		var a: float = c["amp"] * amp
		var lift: PackedVector3Array = c["lift"]
		var rot: Array[Quaternion] = []
		for i in n:
			var w := float(i + 1) / float(n)
			var ph: float = _wave + c["ph"] - 1.1 * float(i)
			# w bok po podłodze, w pionie tylko w górę
			rot.append(_q(Vector3.UP * (10.0 * a * w * sin(ph)) + lift[i] * (4.5 * a * w * (0.5 + 0.5 * sin(ph * 0.63)))))
		_chain(c, hub + shift + tq * (pts[0] - hub), rot, Quaternion.IDENTITY, true)
	# ogon wisi na tułowiu; kołysze się tylko od rantu ku przodowi, bo za nim jest ściana hali
	var pts_t: PackedVector3Array = _tail["pts"]
	var lift_t: PackedVector3Array = _tail["lift"]
	var up := (9.0 * _wind_k * _sweep_k + 4.0 * _open_k + 3.0 * _wind_k) * live * (1.0 - maxf(_deck, 0.0))
	var limp := smoothstep(0.3, 1.2, dead_t)
	var rot_t: Array[Quaternion] = []
	for i in TAIL:
		var w := float(i + 1) / float(TAIL)
		var sway := 1.6 * amp * w * (1.0 + sin(_wave * 0.6 - 0.7 * float(i)))
		var heave := 2.2 * amp * w * sin(_wave * 0.8 - 0.8 * float(i)) + up * (1.0 - 0.45 * w) - 5.0 * limp
		rot_t.append(_q(Vector3.UP * -sway + lift_t[i] * heave))
	_chain(_tail, hub + shift + tq * (pts_t[0] - hub), rot_t, tq, false)

## Ustawia łańcuch kości: `base` to nowe miejsce nasady, `rot` obroty kolejnych kości od pozy spoczynkowej, `parent` obrót rodzica.
## `planted`: koniec zostaje tam, gdzie byłby bez ruchu nasady (stopa stoi, zginają się stawy). Żaden staw nie schodzi pod podłogę
## niżej niż w spoczynku.
func _chain(c: Dictionary, base: Vector3, rot: Array[Quaternion], parent: Quaternion, planted: bool) -> void:
	var rest: PackedVector3Array = c["pts"]
	var bones: PackedInt32Array = c["bones"]
	var n := bones.size()
	if planted:
		base.y = maxf(base.y, minf(rest[0].y, BASE_LOW))
	var q := parent
	var total: Array[Quaternion] = []
	var p := PackedVector3Array([base])
	for i in n:
		q = q * rot[i]
		total.append(q)
		p.append(p[i] + q * (rest[i + 1] - rest[i]))
	var solved := false
	if planted and base.distance_squared_to(rest[0]) > 0.000001:
		solved = true
		var m := n - 1 if n > 2 else n                # od trzech kości stoi cała stopa (ostatnia kość bez obrotu), nie sam jej czubek
		var foot := p[n] - p[m]
		var goal := p[m] - (base - rest[0])
		for _pass in 4:
			p[m] = goal
			for i in range(m - 1, 0, -1):
				p[i] = p[i + 1] + (p[i] - p[i + 1]).normalized() * rest[i].distance_to(rest[i + 1])
			for i in m:
				p[i + 1] = p[i] + (p[i + 1] - p[i]).normalized() * rest[i].distance_to(rest[i + 1])
		p[n] = p[m] + foot
	for i in n:
		var low := minf(rest[i + 1].y, lerpf(GIRTH.x, GIRTH.y, float(i + 1) / float(n)))
		if p[i + 1].y < low:
			var len := rest[i].distance_to(rest[i + 1])
			var flat := Vector3(p[i + 1].x - p[i].x, 0.0, p[i + 1].z - p[i].z)
			if flat.length_squared() < 0.000001:           # odcinek pionowy: kładzie się na zewnątrz od ciała
				flat = Vector3(rest[i + 1].x, 0.0, rest[i + 1].z)
			var drop := clampf(low - p[i].y, -len, len)
			var moved := p[i] + flat.normalized() * sqrt(maxf(len * len - drop * drop, 0.0)) + Vector3(0.0, drop, 0.0)
			var push := moved - p[i + 1]
			for j in range(i + 1, n + 1):
				p[j] += push
			solved = true
	var up := parent
	for i in n:
		var t := total[i]
		if solved:
			var want := (p[i + 1] - p[i]).normalized()
			var have := (t * (rest[i + 1] - rest[i])).normalized()
			if have.dot(want) < 0.999999:
				t = Quaternion(have, want) * t
		_turn(bones[i], up.inverse() * t)
		up = t
	var first := bones[0]
	var par := _sk.get_bone_parent(first)
	if planted:                                   # nasada macki; ogon wisi na tułowiu, więc jego nasada idzie z nim sama
		_sk.set_bone_pose_position(first, _rest_pos[first] + _gq[par].inverse() * (base - rest[0]))
