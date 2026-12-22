extends "res://scripts/body_wounds.gd"
## Skóra Żyły (boss misji 1.3, raport Zyla-AAA, Etap 4): rany faz, puls mięsa i żar oczu.
##
## Rany faz to funkcja samej fazy walki z kontraktu widoku, bez osobnego zdarzenia w sieci: w drugiej fazie pękają trzy miejsca, w trzeciej kolejne
## trzy, a pierwsze się pogłębiają. Kto dołącza w trakcie, od razu widzi gotowe rany w tych samych miejscach. Pociski dokładają najwyżej SHOTS małych ran.
## Puls ciemnieje i jaśnieje samym kolorem i połyskiem mokrego mięsa, bez świecenia: uśpiona Żyła nie zdradza się w ciemności. Oczy świecą tylko w walce.
## Shader jest jeden na wszystkie fazy (zmieniają się same parametry), więc w walce nic się nie kompiluje.

const SLOTS := 8                  ## ran w shaderze: 6 z faz i SHOTS od pocisków
const SHOTS := 2
const OPEN_T := 0.6               ## s: tyle otwiera się rana po zmianie fazy na żywo
const STAGE_RUN := Vector2(1.6, 2.6)       ## strużka z rany fazy: od, do (promienie rany)
## Faza → rany [kość, punkt, na zewnątrz ciała, promień, rysy na pancerzu] w układzie modelu; punkt dociąga się do skóry tej kości. Na dużych
## gładkich miejscach zwróconych do kamery (płyty kopuły i barku, czoło, przedramię): między mackami i pod okapem pancerza rana ginęła w cieniach.
## Rana to kula w świecie, więc część ciała, która podejdzie za blisko, też by ją dostała: rana barku leży tam, gdzie uniesiony nie wchodzi z nią
## pod kopułę, na kopule nie ma ran od boku, gdzie przechodzi przed nią ręka, a szpon jest bez rys (sam prawie nie ma pancerza, a przeskakiwałyby
## na kopułę).
const STAGES := {
	2: [["Head", Vector3(0.165, 1.005, 0.186), Vector3(0.40, 0.62, 0.67), 0.085, 1.0],
		["Arm_L", Vector3(-0.313, 0.724, 0.072), Vector3(-0.35, 0.40, 0.85), 0.080, 1.0],
		["Head", Vector3(0.050, 0.900, 0.235), Vector3(0.26, 0.40, 0.88), 0.055, 1.0]],
	3: [["Head", Vector3(-0.030, 1.030, 0.272), Vector3(-0.02, 0.64, 0.77), 0.105, 1.0],
		["Head", Vector3(-0.177, 0.967, 0.197), Vector3(-0.52, 0.30, 0.80), 0.072, 1.0],
		["Claw_R", Vector3(0.350, 0.500, 0.289), Vector3(0.22, 0.44, 0.87), 0.065, 0.0]],
}
const EYES := [Vector3(-0.088, 0.812, 0.230), Vector3(0.085, 0.806, 0.227)]      ## przód gałek (układ modelu)
const EYE_R := 0.027
const EYE_IDLE := 0.55            ## żar oczu w walce, w zapowiedzi ciosu rośnie do EYE_HOT, ogłuszona EYE_DIM
const EYE_HOT := 2.4
const EYE_DIM := 0.12
## Uderzenia serca na sekundę i siła pulsu: uśpiona, potem fazy 1–3. Każda faza jest wyraźnie szybsza, więc widać ją bez paska życia.
const BEAT := [Vector2(0.35, 0.25), Vector2(0.9, 0.35), Vector2(1.4, 0.6), Vector2(2.1, 0.9)]
const DIE_T := 1.6                ## s: serce staje po śmierci

const LIFE_FN := """
uniform vec4 pulse = vec4(0.0);           // xyz: serce w świecie, w: siła — vein_skin.gd
uniform float pulse_ph = 0.0;             // faza w cyklach
uniform vec4 eye_at[2];                   // xyz: przód gałki w świecie, w: promień (m)
uniform float eye_hot = 0.0;
"""
## Rany Żyły zamiast `body_wounds.gd: FRAG`. Na mięsie jak u Trzoska: czarny, mokry lej i strużka. Pancerz (rozpoznany po barwie) pęka: od dziury
## biegną cienkie rysy, a w dziurze widać surowe mięso, więc rana odcina się od szarych płyt. Brzeg poszarpany we własnym układzie rany: atlas Żyły
## ma 652 wyspy, więc wzór z UV skakałby na szwach. Nic nie świeci. Rysy tylko na pancerzu, blisko rany i na jej głębokości; `mod` domyka je za raną,
## gdzie kąt przeskakuje z π na −π.
const WOUND_FRAG := """
	if (pin_n > 0) {
		vec3 pw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float shell = smoothstep(0.30, 0.45, c.g / max(c.r, 1.0e-3));
		float pk = 0.0;
		float pb = 0.0;
		float pd = 0.0;
		float crack = 0.0;
		float deep = 0.0;
		for (int i = 0; i < pin_n; i++) {
			vec3 q = (pw - pin_at[i].xyz) / max(pin_at[i].w, 1.0e-4);
			float run_to = pin_down[i].w;
			float len = length(q);
			if (len > max(1.7, run_to + 0.5)) {
				continue;
			}
			float k = pin_out[i].w;
			float seed = float(i) * 1.7;
			float a = dot(q, pin_down[i].xyz);
			float s = dot(q, normalize(cross(pin_down[i].xyz, pin_out[i].xyz)));
			float deep_q = abs(dot(q, pin_out[i].xyz));
			if (len < 1.38) {
				float r = len + 0.16 * sin(s * 7.3 + seed + 1.7 * sin(a * 5.1)) * sin(a * 6.7 + 1.3 * sin(s * 4.9 + seed)) + 0.07 * sin(s * 17.0) * sin(a * 19.0 + seed);
				pk = max(pk, (1.0 - smoothstep(0.50, 0.60, r)) * k);
				pb = max(pb, (1.0 - smoothstep(0.70, 1.15, r)) * (1.0 - smoothstep(0.8, 1.2, deep_q)) * k);      // otarcie nie przechodzi na rękę przed ciałem
				deep = max(deep, (1.0 - smoothstep(0.12, 0.46, r)) * k);
			}
			if (shell * pin_crack[i] > 0.001 && len < 1.7 && s * s + a * a > 0.0025) {      // kąt w samym środku rany nie istnieje
				float turn = atan(s, a) * (7.0 / 6.2831853) + seed + 0.16 * sin(len * 5.0 + seed) + 0.05 * sin(len * 17.0);      // 7 rys dookoła
				float ray = fract(turn) - 0.5;
				float reach = 0.95 + 0.75 * fract(sin((mod(floor(turn), 7.0) + seed) * 12.99) * 43.7);
				crack = max(crack, (1.0 - smoothstep(0.012, 0.05, abs(ray) / 1.114 * len)) * (1.0 - smoothstep(reach - 0.5, reach, len))
					* (1.0 - smoothstep(0.7, 1.0, deep_q)) * k * pin_crack[i]);
			}
			if (run_to > 0.05 && a > 0.1 && a < run_to + 0.05) {
				float cc = s - 0.1 * sin(a * 5.0 + float(i) * 2.1);
				float wid = mix(0.26, 0.10, clamp(a / run_to, 0.0, 1.0));
				float run = (1.0 - smoothstep(wid * 0.5, wid, abs(cc))) * smoothstep(0.1, 0.35, a) * (1.0 - smoothstep(run_to - 0.15, run_to, a));
				float bead = (1.0 - smoothstep(0.08, 0.14, length(vec2(a - run_to + 0.1, cc)))) * step(0.5, run_to);
				pd = max(pd, max(run, bead) * k * (1.0 - smoothstep(1.3, 1.9, deep_q)));      // tylko po tej stronie ciała
			}
		}
		vec3 raw_flesh = vec3(0.24, 0.016, 0.013) * (0.30 + 2.4 * dot(c, vec3(0.333))) * mix(1.0, 0.30, deep);
		float hole = pk * smoothstep(0.02, 0.5, pk);
		ALBEDO = mix(ALBEDO, ALBEDO * 0.45, pb * shell * 0.8);                                                          // starty brzeg płyty
		ALBEDO = mix(ALBEDO, vec3(0.012, 0.004, 0.003), max(crack, pb * (1.0 - hole) * smoothstep(0.55, 1.0, pb) * 0.6) * shell);
		ALBEDO = mix(ALBEDO, vec3(0.060, 0.004, 0.005) + ALBEDO * vec3(0.10, 0.03, 0.03), pb * 0.94 * (1.0 - shell));
		ALBEDO = mix(ALBEDO, vec3(0.055, 0.003, 0.004), pd * 0.95);
		ALBEDO = mix(ALBEDO, mix(vec3(0.010, 0.001, 0.001), raw_flesh, shell), hole * 0.97);
		EMISSION *= 1.0 - 0.8 * max(max(pb, pd), crack * shell);
		gore_k = max(gore_k, max(max(hole, pd), pb * 0.6 * (1.0 - shell)));
	}
"""
## Fala biegnie od serca (1,6 m na uderzenie) po samym mokrym mięsie; pancerz, zęby i rany stoją. Rana lśni jak mięso, także na suchej płycie.
## Oko: ciemna źrenica w żarzącej się tęczówce, więc z bliska widać spojrzenie, a z daleka dwa punkty.
const LIFE_FRAG := """
	{
		vec3 lp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float run = fract(pulse_ph - distance(lp, pulse.xyz) / 1.6);
		float beat = smoothstep(0.0, 0.12, run) * (1.0 - smoothstep(0.12, 0.55, run)) * pulse.w * clamp(v_coat / max(wet, 0.001), 0.0, 1.0) * (1.0 - gore_k);
		ALBEDO *= mix(vec3(1.0), vec3(1.35, 0.80, 0.80), beat);
		ROUGHNESS = max(ROUGHNESS - 0.05 * beat, 0.1);
		v_coat = max(v_coat, gore_k * wet * 0.8);
		float ed = min(distance(lp, eye_at[0].xyz) / max(eye_at[0].w, 1.0e-4), distance(lp, eye_at[1].xyz) / max(eye_at[1].w, 1.0e-4));
		if (ed < 1.0) {
			float ball = 1.0 - smoothstep(0.82, 1.0, ed);
			float iris = smoothstep(0.20, 0.32, ed) * (1.0 - smoothstep(0.55, 0.95, ed));
			ALBEDO = mix(ALBEDO, ALBEDO * mix(vec3(0.02), vec3(0.50, 0.16, 0.05), smoothstep(0.18, 0.30, ed)), ball);
			EMISSION = mix(EMISSION, mix(vec3(1.0, 0.40, 0.07), vec3(1.0, 0.13, 0.02), smoothstep(0.25, 0.8, ed)) * (iris * eye_hot), ball);
		}
	}
"""

var _fixed: Array = []            ## rany faz, w kolejności otwierania
var _opened: Array = []           ## otwarte od ostatniego `take_opened` (krople krwi w `vein_fx.gd`)
var _stage := 0                   ## faza, dla której są rany; 0 — jeszcze nic nie wiadomo
var _state := -1                  ## stan bossa z poprzedniej klatki
static var _skin_cache := {}       ## faza → rany w układzie kości, promień w jednostkach modelu
var _spots := {}
var _scale := 1.0
var _heart := -1
var _head := -1
var _eye_rest: Array[Vector3] = []
var _eye_r := 0.1
var _hz := 0.0
var _amp := 0.0
var _ph := 0.0
var _hot := 0.0


static func fn() -> String:
	return FN.replace("[3]", "[%d]" % SLOTS) + "uniform float pin_crack[%d];        // rysy na pancerzu wokół rany 0..1\n" % SLOTS


func slots() -> int:
	return SLOTS


func shots() -> int:
	return SHOTS


func _all() -> Array:
	return _fixed + _list


## Miejsca ran i oczu na kościach; `scale` — metry na jednostkę modelu.
func fit(sk: Skeleton3D, mesh: MeshInstance3D, scale: float) -> void:
	_heart = sk.find_bone("Spine")
	_head = sk.find_bone("Head")
	_eye_r = EYE_R * scale
	var inv := sk.get_bone_global_rest(_head).affine_inverse()
	_eye_rest.assign(EYES.map(func(p: Vector3) -> Vector3: return inv * p))
	if _skin_cache.is_empty():
		_skin_cache = _spots_on_skin(sk, mesh)
	_spots = _skin_cache
	_scale = scale


## Najbliższy wierzchołek skóry każdego miejsca ze `STAGES` razem z jego wagami: płyty barku trzymają trzy kości, więc rana przypięta do jednej
## odstawałaby od skóry przy uniesionej ręce. Raz na grę, przy budowie modelu.
static func _spots_on_skin(sk: Skeleton3D, mesh: MeshInstance3D) -> Dictionary:
	var arr := mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bones.size() / verts.size()
	var binds: Array = []                        # numer w skórze → [kość, spoczynek siatki w układzie kości]
	for b in mesh.skin.get_bind_count():
		var bone := mesh.skin.get_bind_bone(b)
		binds.append([bone if bone >= 0 else sk.find_bone(mesh.skin.get_bind_name(b)), mesh.skin.get_bind_pose(b)])
	var out := {}
	for ph: int in STAGES:
		out[ph] = []
		for row: Array in STAGES[ph]:
			var best := -1
			var near := INF
			for v in verts.size():
				var d := verts[v].distance_squared_to(row[1])
				if d < near:
					near = d
					best = v
			var hold: Array = []                    # [kość, waga, punkt w układzie kości]
			for k in range(best * per, best * per + per):
				if weights[k] > 0.0:
					hold.append([binds[bones[k]][0], weights[k], (binds[bones[k]][1] as Transform3D) * verts[best]])
			var main := sk.find_bone(row[0])
			var rest: Transform3D = binds[binds.find_custom(func(b: Array) -> bool: return int(b[0]) == main)][1]
			out[ph].append({"bone": main, "at": rest * verts[best], "hold": hold, "down": (rest.basis * Vector3.DOWN).normalized(),
				"out": (rest.basis * (row[2] as Vector3)).normalized(), "r": float(row[3]), "crack": float(row[4])})
	return out


## Rana fazy idzie dokładnie za swoim wierzchołkiem skóry, rana od pocisku za jedną kością (`body_wounds.gd`).
func _where(sk: Skeleton3D, w: Dictionary) -> Vector3:
	if not w.has("hold"):
		return super(sk, w)
	var p := Vector3.ZERO
	for h: Array in w["hold"]:
		p += (sk.get_bone_global_pose(int(h[0])) * (h[2] as Vector3)) * float(h[1])
	return sk.global_transform * p


## Pocisk w ranę fazy niczego nie dodaje: każdy gracz ma ją widzieć tak samo.
func hit(sk: Skeleton3D, bone: int, at: Vector3, out: Vector3, r: float, k: float, run: float) -> void:
	for w in _fixed:
		if at.distance_to(_where(sk, w)) < float(w["r"]):
			added += 1
			return
	super(sk, bone, at, out, r, k, run)


## Rany do fazy `to`; niższa faza znaczy restart walki, więc czyści wszystko. `ready`: gotowe od razu (dołączający, który widzi późniejszą fazę od pierwszej paczki), inaczej otwierają się i krwawią.
func stage(to: int, ready: bool, mats: Array) -> void:
	if to == _stage:
		return
	if to < _stage:
		clear(mats)
	for ph in range(maxi(_stage, 1) + 1, to + 1):
		for w in _fixed:
			_deepen(w)
		for i in (_spots.get(ph, []) as Array).size():
			var s: Dictionary = _spots[ph][i]
			var size := float(s["r"]) * _scale
			var w := {"bone": s["bone"], "at": s["at"], "hold": s["hold"], "down": s["down"], "out": s["out"], "r": size, "r0": size, "k": 1.0,
				"crack": s["crack"],
				"run": 0.0, "to": lerpf(STAGE_RUN.x, STAGE_RUN.y, fposmod(0.37 * float(i) + 0.61 * float(ph), 1.0)), "open": 0.0}
			_fixed.append(w)
			if not ready:
				_opened.append(w)
	if ready:
		for w in _fixed:
			w["run"] = w["to"]
			w["open"] = 1.0
	_stage = to


## Rany otwarte od ostatniego pytania: [[miejsce, na zewnątrz ciała], …] w świecie.
func take_opened(sk: Skeleton3D) -> Array:
	var out := _opened.map(func(w: Dictionary) -> Array: return [_where(sk, w), (_bone(sk, w).basis * (w["out"] as Vector3)).normalized()])
	_opened.clear()
	return out


func step(delta: float, rate: float) -> void:
	super(delta, rate)
	for w in _fixed:
		w["open"] = minf(float(w["open"]) + delta / OPEN_T, 1.0)


func _size(w: Dictionary) -> float:
	var o := float(w.get("open", 1.0))
	return float(w["r"]) * lerpf(0.35, 1.0, 1.0 - (1.0 - o) * (1.0 - o))


func push(sk: Skeleton3D, mats: Array, grow: float) -> void:
	super(sk, mats, grow)
	var crack := PackedFloat32Array(_all().map(func(w: Dictionary) -> float: return float(w.get("crack", 1.0))))
	crack.resize(SLOTS)
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter("pin_crack", crack)


## Restart walki i ożywienie: bez ran, a oczy i puls od zera także wtedy, gdy Żyły nie ma w kadrze i `live` nie biegnie.
func clear(mats: Array) -> void:
	super(mats)
	_fixed.clear()
	_opened.clear()
	_stage = 0
	_state = -1
	_hz = 0.0
	_amp = 0.0
	_ph = 0.0
	_hot = 0.0
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter("pulse", Vector4.ZERO)
		(m as ShaderMaterial).set_shader_parameter("eye_hot", 0.0)


## Uderzenia serca na sekundę i siła pulsu. „Reduce Effects” zatrzymuje puls całego ciała, tempo zostaje.
func _beat(info: Dictionary, dead: bool) -> Vector2:
	var awake := int(info.get("state", 0)) == 1 and not dead
	var beat: Vector2 = BEAT[clampi(int(info.get("phase", 1)), 1, 3) if awake else 0]
	return Vector2(beat.x, 0.0 if dead or bool(info.get("calm", false)) else beat.y)


func _glow(info: Dictionary, dead: bool) -> float:
	if dead or int(info.get("state", 0)) != 1:
		return 0.0
	var hot := EYE_IDLE
	if bool(info.get("stunned", false)):
		hot = EYE_DIM
	elif int(info.get("atk", 0)) != 0:                # każda zapowiedź: macka, kula i fala
		hot = lerpf(EYE_IDLE, EYE_HOT, 1.0 - clampf(float(info.get("windup_left", 0.0)) / maxf(float(info.get("windup_dur", 0.0)), 0.01), 0.0, 1.0))
	return hot * (1.0 - clampf(float(info.get("sink", 0.0)) * 2.5, 0.0, 1.0))


## Poza kadrem, bez szkieletu: rany nowej fazy od razu gotowe i bez krwi, a oczy i puls w bieżącym stanie. Wracając w kadr, Żyła niczego nie dogania.
func away(mats: Array, info: Dictionary, dead: bool) -> void:
	stage(int(info.get("phase", 1)), true, mats)
	_state = int(info.get("state", 0))
	_hot = _glow(info, dead)
	var beat := _beat(info, dead)
	_hz = beat.x
	_amp = beat.y


## Serce i oczy: `info` — kontrakt widoku bossa (`boss.gd: view_info`). Tempo i siła zmieniają się płynnie, a faza jest całkowana, więc puls nie przeskakuje.
func live(delta: float, sk: Skeleton3D, mats: Array, info: Dictionary, dead: bool) -> void:
	var state := int(info.get("state", 0))
	stage(int(info.get("phase", 1)), _state != 1 or dead, mats)
	_state = state
	var beat := _beat(info, dead)
	_hz = move_toward(_hz, beat.x, delta * 1.5) if _hz > 0.0 else beat.x
	_amp = move_toward(_amp, beat.y, delta / DIE_T)
	_ph = fposmod(_ph + delta * _hz, 1.0)
	_hot = move_toward(_hot, _glow(info, dead), delta * 5.0)
	var heart := sk.global_transform * sk.get_bone_global_pose(_heart).origin
	var head := sk.global_transform * sk.get_bone_global_pose(_head)
	var eyes := PackedVector4Array()
	for p in _eye_rest:
		var at := head * p
		eyes.append(Vector4(at.x, at.y, at.z, _eye_r))
	for m in mats:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("pulse", Vector4(heart.x, heart.y, heart.z, _amp))
		sm.set_shader_parameter("pulse_ph", _ph)
		sm.set_shader_parameter("eye_hot", _hot)
		sm.set_shader_parameter("eye_at", eyes)
