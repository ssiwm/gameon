extends "res://scripts/body_wounds.gd"
## Skóra Pijawki (boss misji B1, raport Pijawka-AAA, Etap 4): rozdarcia od faz walki i woda spływająca po wynurzeniu.
##
## Rozdarcia faz to funkcja samej fazy z kontraktu widoku, bez osobnego zdarzenia w sieci: poniżej 66% zdrowia pękają trzy miejsca, poniżej 33%
## kolejne cztery, a pierwsze się pogłębiają. Kto dołącza w trakcie, od razu widzi gotowe rany w tych samych miejscach. Pociski dokładają najwyżej
## SHOTS małych ran w punkcie trafienia (`hit_at`). Nic nie świeci: w ciemności rany widać tylko w świetle latarki, flary i lamp.
## Woda: po wynurzeniu ciało jest mokre od czubka po taflę i ścieka strużkami, a potem przesycha do zwykłego śluzu.
## Shader jest jeden na wszystkie fazy (zmieniają się same parametry), więc w walce nic się nie kompiluje.

const SLOTS := 16                 ## ran w shaderze naraz: wszystkie rozdarcia ze STAGES i SHOTS od pocisków. W spokojnej pozie idzie ich najwyżej osiem, w obrocie
                                  ## widać oba boki: przy limicie ośmiu rany wyskakiwały i znikały w połowie obrotu
const SHOTS := 2
const OPEN_T := 0.5               ## s: tyle otwiera się rozdarcie po zmianie fazy na żywo
const STAGE_RUN := Vector2(1.7, 2.9)      ## strużka krwi z rozdarcia: od, do (promienie rany)
const SHOT_RUN := 3.0             ## …a z rany po pocisku najwyżej tyle, ile by jej nie pogłębiały: po minucie ostrzału strużki byłyby dłuższe niż ciało
const RIM_N := 16                 ## tyle przekrojów ciała idzie do obwódki furii (`rim`)
const SOAK_T := 5.0               ## s: tyle przesycha skóra po wynurzeniu
const DRY := 0.62                 ## …do takiej części warstwy wody…
const SHEEN := Vector2(0.27, 0.19)         ## …i z takiej chropowatości (od suchej do świeżej): sam śluz ma miękki połysk, bez ostrych białych obwódek na guzach
const FACING := -0.35             ## rozdarcie odwrócone od kamery bardziej niż tyle (Z normalnej) nie idzie do shadera: i tak go nie widać
## Faza → rozdarcia [punkt skóry w spoczynku (m), promień (m), wydłużenie, kąt ° od poziomu, bok: 1 +Z, −1 −Z]. Pijawka zwrócona w lewo pokazuje
## drugi bok (`leech_motion.gd face`), więc każdy ma swój komplet, podobny, ale nie lustrzany. Głównie na gardle i brzuchu (małe X bliżej krawędzi):
## tam świeci latarka gracza, przed którym Pijawka staje; na bokach i grzbiecie ginęły w cieniu.
const STAGES := {
	2: [[Vector2(0.40, 3.18), 0.32, 2.2, -24.0, 1], [Vector2(0.74, 3.84), 0.28, 2.0, 38.0, 1], [Vector2(-0.62, 2.34), 0.40, 2.4, 14.0, 1],
		[Vector2(0.22, 3.02), 0.34, 2.3, 32.0, -1], [Vector2(0.86, 4.02), 0.27, 1.9, -16.0, -1], [Vector2(-0.50, 2.02), 0.38, 2.2, -28.0, -1]],
	3: [[Vector2(-0.02, 2.44), 0.30, 2.1, 30.0, 1], [Vector2(0.10, 3.70), 0.30, 2.1, -48.0, 1], [Vector2(0.62, 4.62), 0.28, 2.0, -20.0, 1],
		[Vector2(-0.05, 1.62), 0.30, 2.2, 22.0, 1],
		[Vector2(-0.10, 2.56), 0.30, 2.2, -38.0, -1], [Vector2(0.24, 3.60), 0.30, 2.0, 12.0, -1], [Vector2(0.50, 4.50), 0.28, 2.1, 34.0, -1],
		[Vector2(-0.16, 1.44), 0.30, 2.0, -14.0, -1]],
}

const WATER_FN := """
uniform float runoff = 0.0;               // 0..1: świeżo wynurzona ocieka wodą — leech_skin.gd
uniform float runoff_t = 0.0;             // s, zawijane
float ln2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(dot(i, vec2(127.1, 311.7)), dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7)), dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7)),
		dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7)))) * 43758.5453);
	return mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
}
uniform vec3 rim_front[16];               // przekroje od podstawy po łeb co `rim_step` m: przód i bok (+Z spoczynku) ciała w świecie — leech_skin.gd rim()
uniform vec3 rim_side[16];
uniform float rim_step = 0.4;
instance uniform float tail : instance_index(0) = 0.0;      // 1: ogon (osobna siatka w tym samym materiale)
varying vec3 v_out;                       // na zewnątrz od kręgosłupa w układzie kamery, bez fałd i płyt
void vertex() {
	v_out = vec3(0.0);
	if (flare > 0.0) {
		float rl = max(length(UV2), 0.001);
		float rh = clamp((rl - 2.0) / rim_step, 0.0, float(16) - 1.001);
		int ri = int(rh);
		vec3 rf = mix(rim_front[ri], rim_front[ri + 1], fract(rh));
		vec3 rs = mix(rim_side[ri], rim_side[ri + 1], fract(rh));
		v_out = (VIEW_MATRIX * vec4((rf * UV2.x + rs * UV2.y) / rl, 0.0)).xyz;
	}
}
"""
## Rozdarcie zamiast okrągłej dziury po kuli: wydłużona szczelina z wywiniętym, bladym brzegiem, włóknami mokrego mięsa w poprzek i czarnym dnem; z dolnej
## krawędzi ścieka krew. Kształt i szum we własnym układzie rany, bo atlas ma drobne wyspy i wzór z UV skakałby na szwach.
const WOUND_FRAG := """
	if (pin_n > 0) {
		vec3 pw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float w_hole = 0.0;
		float w_rim = 0.0;
		float w_sore = 0.0;
		float w_deep = 0.0;
		float w_run = 0.0;
		float w_fib = 0.0;
		for (int i = 0; i < pin_n; i++) {
			vec3 q = (pw - pin_at[i].xyz) / max(pin_at[i].w, 1.0e-4);
			float run_to = pin_down[i].w;
			float len = length(q);
			if (len > max(1.6, run_to + 0.4)) {
				continue;
			}
			float k = pin_out[i].w;
			float seed = pin_cut[i].w;                                       // własny rany, nie numer: przy obrocie miejsca w tablicy się przesuwają
			vec3 dn = pin_down[i].xyz;
			vec3 sd = normalize(cross(dn, pin_out[i].xyz));
			float a = dot(q, dn);
			float s = dot(q, sd);
			float depth = abs(dot(q, pin_out[i].xyz));
			float ca = pin_cut[i].x;
			float sa = pin_cut[i].y;
			float u = s * ca + a * sa;                                       // wzdłuż szczeliny
			float v = (a * ca - s * sa) * pin_cut[i].z;                      // w poprzek: szczelina węższa niż długa
			float wob = 0.13 * sin(u * 6.1 + seed) + 0.07 * sin(u * 14.7 + 2.3 * seed);
			float r = length(vec2(u, v + wob * (1.0 - u * u * 0.6))) + 0.05 * sin(u * 23.0 + seed) * sin(v * 19.0);
			float side = (1.0 - smoothstep(0.75, 1.15, depth)) * k;           // nie przechodzi na część ciała przed raną albo za nią
			w_hole = max(w_hole, (1.0 - smoothstep(0.62, 0.72, r)) * side);
			w_rim = max(w_rim, smoothstep(0.56, 0.70, r) * (1.0 - smoothstep(0.78, 0.98, r)) * side);
			w_sore = max(w_sore, (1.0 - smoothstep(0.85, 1.45, r)) * side);
			w_deep = max(w_deep, (1.0 - smoothstep(0.24, 0.60, r + 0.10 * sin(u * 9.0 + seed))) * side);
			w_fib = max(w_fib, smoothstep(0.25, 0.75, ln2(vec2(u * 13.0 + seed, v * 2.6))) * step(r, 0.75));      // włókna w poprzek, każde innej grubości
			if (run_to > 0.05 && a > 0.0) {
				for (int j = 0; j < 2; j++) {                                  // dwie strużki z dolnego brzegu, nierówne
					float s0 = (float(j) - 0.5) * 0.85 + 0.21 * sin(seed + float(j) * 4.1);
					float to = run_to * (j == 0 ? 1.0 : 0.62);
					float x = s - s0 - 0.07 * sin(a * 4.3 + seed + float(j) * 2.0);
					float wid = mix(0.17, 0.055, clamp(a / to, 0.0, 1.0));
					float trail = (1.0 - smoothstep(wid * 0.55, wid, abs(x))) * smoothstep(0.02, 0.2, a) * (1.0 - smoothstep(to - 0.12, to, a));
					float bead = 1.0 - smoothstep(0.05, 0.10, length(vec2((a - to + 0.08) * 0.7, x)));
					w_run = max(w_run, max(trail, bead * step(0.4, to)) * k * (1.0 - smoothstep(1.3, 1.9, depth)));
				}
			}
		}
		float lum = dot(c, vec3(0.333));
		ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.62, 0.30, 0.28) + vec3(0.020, 0.002, 0.002), w_sore * 0.85);
		ALBEDO = mix(ALBEDO, vec3(0.036, 0.0025, 0.003), w_run * 0.94);
		ALBEDO = mix(ALBEDO, vec3(0.200, 0.070, 0.050) * (0.55 + 3.0 * lum), w_rim * 0.85);
		vec3 meat = mix(vec3(0.120, 0.010, 0.009), vec3(0.030, 0.002, 0.002), w_fib);
		ALBEDO = mix(ALBEDO, mix(meat, vec3(0.004, 0.0005, 0.0005), w_deep * 0.95), w_hole);
		EMISSION *= 1.0 - 0.85 * max(max(w_sore, w_run), w_hole);
		gore_k = max(gore_k, max(max(w_hole, w_run), w_rim * 0.6));
	}
"""
## Po `//WETFRAG`: warstwa wody jest gotowa, tu dochodzą rany (mokre jak śluz) i ściekanie. Woda schodzi od góry: czubek przesycha pierwszy.
## Miejsce na ciele bierze się z drugiego UV modelu (`enemy_skin.py flow_uv`: kąt wokół kręgosłupa i odległość wzdłuż niego), więc strużki
## jadą ze skórą w każdej pozie. Do rundy 1 krytyka szły z położenia w świecie: w ruchu ślizgały się po ciele i z bliska były białymi paskami.
const WATER_FRAG := """
	v_coat = max(v_coat, gore_k * wet * 0.9);
	if (runoff > 0.001) {
		float run_h = length(UV2) - 2.0;                                                   // m wzdłuż ciała od podstawy
		vec2 run_dir = UV2 / max(length(UV2), 0.001);
		float slow = ln2(run_dir * 2.6 + vec2(3.0, run_h * 0.9));
		float col = (atan(run_dir.y, run_dir.x) / TAU + 0.5) * 18.0 + 0.55 * sin(run_h * 2.1 + 6.0 * slow) + 0.13 * sin(run_h * 8.7 + 9.0 * slow) + 0.5 * slow;      // kręta droga: woda omija guzy i fałdy
		float id = mod(floor(col), 18.0);
		float f = fract(col) - 0.5;
		vec2 rnd = fract(sin(vec2(id * 12.9898 + 1.0, id * 78.233 + 2.0)) * 43758.5453);
		float p = fract(run_h * mix(0.32, 0.55, rnd.x) + runoff_t * mix(0.5, 0.9, rnd.y) + rnd.x * 7.0);      // 0: czoło strużki, 1: jej ogon
		float wid = mix(0.17, 0.33, rnd.y) * mix(1.0, 0.65, p);                             // część z 26 cm: strużka ma 7–15 cm
		float band = (1.0 - smoothstep(0.35 * wid, wid, abs(f))) * smoothstep(0.0, 0.06, p) * (1.0 - smoothstep(0.45, 1.0, p)) * sqrt(runoff);
		band *= 1.0 - smoothstep(18.0, 34.0, length(fwidth(UV2)) / max(length(fwidth(VERTEX)), 1.0e-5));      // nie w paszczy ani na ogonie: przy samej osi kąt nic nie znaczy
		float film = runoff * smoothstep(-0.5, 0.35, 1.6 * runoff - (run_h - 1.5) * 0.14 - 0.25 * slow);
		v_coat = max(v_coat, max(film * 0.75, band * 0.95));
		ALBEDO *= (1.0 - 0.32 * film) * (1.0 - 0.48 * band);                                         // mokra skóra jest ciemniejsza
		vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
		v_wet.xyz = normalize(mix(v_wet.xyz, NORMAL, 0.85 * band) + cross(NORMAL, up) * (f / wid) * band * (0.15 + 0.75 * ln2(vec2(id * 5.3, run_h * 9.0))));      // grzbiet wody: gładki, nierówno wypukły, więc odblask się rwie zamiast biec białą kreską
	}
	if (tail > 0.5) {                                                                      // ogon ma skórę rozciągniętą z korpusu: gładki i mokry wyglądał jak szkło
		vec2 tp = vec2(atan(UV2.y, UV2.x) * 6.0, length(UV2) * 38.0);
		vec2 tn = vec2(ln2(tp), ln2(tp * 1.7 + 11.0)) - 0.5;
		NORMAL_MAP.xy += tn * 0.14;
		v_wet.xyz = normalize(v_wet.xyz + (TANGENT * tn.x + BINORMAL * tn.y) * 0.45);
		v_wet.w = max(v_wet.w, 0.03);
		v_coat *= 0.45;
		ROUGHNESS = max(ROUGHNESS, 0.50);
	}
"""

var soak := 0.0                   ## 0..1: ile wody jeszcze ścieka (testy)
var _fixed: Array = []            ## rozdarcia faz, w kolejności otwierania
var _opened: Array = []           ## otwarte od ostatniego `take_opened` (krew w widoku)
var _stage := 0                   ## faza, dla której są rany; 0 — jeszcze nic nie wiadomo
var _t := 0.0
var _scale := 1.0
static var _spots := {}           ## faza → rozdarcia w układzie kości
static var _verts := PackedVector3Array()      ## skóra w spoczynku, jej kości i wagi: rana od pocisku idzie za najbliższym wierzchołkiem
static var _vb := PackedInt32Array()
static var _vw := PackedFloat32Array()
static var _binds: Array = []     ## numer w skórze → [kość, spoczynek siatki w układzie kości]
static var _ribs: Array = []      ## przekroje obwódki: [kręg niżej, kręg wyżej, waga wyższego, przód ciała w spoczynku]; kręg to pozycja w `_binds`
static var _rib_step := 0.4       ## m wzdłuż kręgosłupa między nimi
const NEAR_STEP := 3              ## co który wierzchołek sprawdzać przy trafieniu (siatka ma je co 3–5 cm)…
const NEAR_R := 0.5               ## …i w jakim promieniu (m) od miejsca wskazanego przez jedną kość


static func fn() -> String:
	return FN.replace("[3]", "[%d]" % SLOTS) + "uniform vec4 pin_cut[%d];          // xy: kierunek szczeliny (cos, sin), z: wydłużenie, w: ziarno kształtu\n" % SLOTS


func slots() -> int:
	return SLOTS


func shots() -> int:
	return SHOTS


func _all() -> Array:
	return _fixed + _list


## Miejsca rozdarć na skórze; `scale` — metry na jednostkę modelu.
func fit(sk: Skeleton3D, mesh: MeshInstance3D, scale: float) -> void:
	_scale = scale
	if _spots.is_empty():
		_spots = _spots_on_skin(sk, mesh)


## Wierzchołek skóry każdego miejsca ze `STAGES` po jego stronie ciała (skrajne Z w pobliżu punktu) razem z jego wagami: rana idzie dokładnie za skórą,
## a nie za jedną kością, bo kręgosłup zgina się w każdej klatce. Raz na grę, przy budowie modelu.
static func _spots_on_skin(sk: Skeleton3D, mesh: MeshInstance3D) -> Dictionary:
	var arr := mesh.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bones.size() / verts.size()
	var binds: Array = []
	for b in mesh.skin.get_bind_count():
		var bone := mesh.skin.get_bind_bone(b)
		binds.append([bone if bone >= 0 else sk.find_bone(mesh.skin.get_bind_name(b)), mesh.skin.get_bind_pose(b)])
	_verts = verts
	_vb = bones
	_vw = weights
	_binds = binds
	_build_ribs(sk)
	var out := {}
	for ph: int in STAGES:
		out[ph] = []
		for row: Array in STAGES[ph]:
			var at2: Vector2 = row[0]
			var side := float(row[4])
			var best := -1
			var top := -INF
			for v in verts.size():
				var d := Vector2(verts[v].x, verts[v].y).distance_to(at2)
				if d < 0.16 and verts[v].z * side - 2.0 * d > top:
					top = verts[v].z * side - 2.0 * d
					best = v
			if best < 0:
				continue
			var hold: Array = []                    # [kość, waga, punkt w układzie kości]
			var main := 0
			for k in range(best * per, best * per + per):
				if weights[k] > 0.0:
					hold.append([binds[bones[k]][0], weights[k], (binds[bones[k]][1] as Transform3D) * verts[best]])
					if weights[k] > weights[best * per + main]:
						main = k - best * per
			var rest: Transform3D = binds[bones[best * per + main]][1]
			var ang := deg_to_rad(float(row[3]))
			out[ph].append({"bone": int(binds[bones[best * per + main]][0]), "at": rest * verts[best], "hold": hold,
				"down": (rest.basis * Vector3.DOWN).normalized(), "out": (rest.basis * (norms[best] + Vector3(0.0, 0.0, side)).normalized()).normalized(),
				"r": float(row[1]), "cut": Vector4(cos(ang), sin(ang), float(row[2]), 1.7 * float(out[ph].size()) + 5.1 * float(ph))})
	return out


## Przekroje co równy odcinek kręgosłupa; miarą jest odległość wzdłuż niego, jak w drugim UV modelu (`enemy_skin.py flow_uv`).
static func _build_ribs(sk: Skeleton3D) -> void:
	var at: Array[Vector3] = []
	var who: Array[int] = []
	while true:
		var bone := sk.find_bone("spine_%02d" % at.size())
		var j := _binds.find_custom(func(b: Array) -> bool: return int(b[0]) == bone)
		if bone < 0 or j < 0:
			break
		at.append((_binds[j][1] as Transform3D).affine_inverse().origin)
		who.append(j)
	_ribs.clear()
	if at.size() < 2:
		return
	var along: Array[float] = [0.0]
	for i in range(1, at.size()):
		along.append(along[-1] + at[i].distance_to(at[i - 1]))
	_rib_step = along[-1] / float(RIM_N - 1)
	for k in RIM_N:
		var h := minf(float(k) * _rib_step, along[-1] - 0.001)
		var i := 0
		while along[i + 1] < h:
			i += 1
		var u := (h - along[i]) / (along[i + 1] - along[i])
		var dirs: Array[Vector3] = []
		for j in [i, i + 1]:
			dirs.append((at[mini(j + 1, at.size() - 1)] - at[maxi(j - 1, 0)]).normalized())
		var t := dirs[0].lerp(dirs[1], u).normalized()
		_ribs.append([who[i], who[i + 1], u, Vector3(t.y, -t.x, 0.0).normalized()])


## Obwódka furii o sile `power`: świeci sam obrys ciała. Liczona z normalnych rysowała krawędź każdej płyty i fałdy jak świecące pęknięcia.
func rim(sk: Skeleton3D, mats: Array, power: float) -> void:
	var front := PackedVector3Array()
	var side := PackedVector3Array()
	if power > 0.0:
		var turn: Array[Basis] = []
		for b: Array in _binds:
			turn.append(Basis.IDENTITY)
		for r: Array in _ribs:
			for j: int in [r[0], r[1]]:
				turn[j] = (sk.global_transform * sk.get_bone_global_pose(int(_binds[j][0]))).basis * (_binds[j][1] as Transform3D).basis
			front.append((turn[r[0]] * (r[3] as Vector3)).lerp(turn[r[1]] * (r[3] as Vector3), float(r[2])).normalized())
			side.append((turn[r[0]] * Vector3.BACK).lerp(turn[r[1]] * Vector3.BACK, float(r[2])).normalized())
	for m in mats:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("flare", power if not front.is_empty() else 0.0)
		if not front.is_empty():
			sm.set_shader_parameter("rim_front", front)
			sm.set_shader_parameter("rim_side", side)
			sm.set_shader_parameter("rim_step", _rib_step)


## Rana idzie dokładnie za skórą, a nie za jedną kością.
func _where(sk: Skeleton3D, w: Dictionary) -> Vector3:
	if not w.has("hold"):
		return super(sk, w)
	var p := Vector3.ZERO
	for h: Array in w["hold"]:
		p += (sk.get_bone_global_pose(int(h[0])) * (h[2] as Vector3)) * float(h[1])
	return sk.global_transform * p


## Pocisk w rozdarcie niczego nie dodaje: każdy gracz ma je widzieć tak samo.
func hit(sk: Skeleton3D, bone: int, at: Vector3, out: Vector3, r: float, k: float, run: float) -> void:
	for w in _fixed:
		if at.distance_to(_where(sk, w)) < float(w["r"]):
			added += 1
			return
	var had := _list.size()
	super(sk, bone, at, out, r, k, run)
	if _list.size() > had:
		_list[-1]["hold"] = _hold(sk, bone, at)


## Wierzchołek skóry najbliższy trafieniu, z wagami: punkt wraca do spoczynku po kości `bone`, a z wierzchołków w pobliżu wygrywa ten, który w bieżącej
## pozie jest najbliżej kuli (w zgięciu jedna kość wskazuje miejsce o ćwierć metra dalej). Rana leży na skórze, a nie na obrysie strefy trafień.
static func _hold(sk: Skeleton3D, bone: int, at: Vector3) -> Array:
	var move: Array[Transform3D] = []
	var rest := at
	for b: Array in _binds:
		move.append(sk.global_transform * sk.get_bone_global_pose(int(b[0])) * (b[1] as Transform3D))
		if int(b[0]) == bone:
			rest = move[-1].affine_inverse() * at
	@warning_ignore("integer_division")
	var per := _vb.size() / maxi(_verts.size(), 1)
	var best := -1
	var near := INF
	for v in range(0, _verts.size(), NEAR_STEP):
		if _verts[v].distance_squared_to(rest) > NEAR_R * NEAR_R:
			continue
		var p := Vector3.ZERO
		for k in range(v * per, v * per + per):
			if _vw[k] > 0.0:
				p += (move[_vb[k]] * _verts[v]) * _vw[k]
		if p.distance_squared_to(at) < near:
			near = p.distance_squared_to(at)
			best = v
	var out: Array = []
	if best < 0:
		return [[bone, 1.0, (sk.global_transform * sk.get_bone_global_pose(bone)).affine_inverse() * at]]
	for k in range(best * per, best * per + per):
		if _vw[k] > 0.0:
			out.append([_binds[_vb[k]][0], _vw[k], (_binds[_vb[k]][1] as Transform3D) * _verts[best]])
	return out


## Rany do fazy `to`; niższa faza znaczy nową próbę, więc czyści wszystko. `ready`: gotowe od razu (dołączający), inaczej otwierają się i krwawią.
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
			var w := s.duplicate()
			w.merge({"r": size, "r0": size, "k": 1.0, "run": 0.0, "to": lerpf(STAGE_RUN.x, STAGE_RUN.y, fposmod(0.37 * float(i) + 0.61 * float(ph), 1.0)),
				"open": 0.0}, true)
			_fixed.append(w)
			if not ready:
				_opened.append(w)
	if ready:
		for w in _fixed:
			w["run"] = w["to"]
			w["open"] = 1.0
	_stage = to


## Rozdarcia otwarte od ostatniego pytania, które widać z kamery: [[miejsce, na zewnątrz ciała], …] w świecie.
func take_opened(sk: Skeleton3D) -> Array:
	var out := _opened.filter(func(w: Dictionary) -> bool: return _out_z(sk, w) > 0.0).map(func(w: Dictionary) -> Array: return [_where(sk, w), (_bone(sk, w).basis * (w["out"] as Vector3)).normalized()])
	_opened.clear()
	return out


func step(delta: float, rate: float) -> void:
	super(delta, rate)
	for w in _fixed:
		w["open"] = minf(float(w["open"]) + delta / OPEN_T, 1.0)


## Kolejne trafienia poszerzają ranę, ale strużka ma koniec.
func _deepen(w: Dictionary) -> void:
	super(w)
	if not w.has("cut"):
		w["to"] = minf(float(w["to"]), SHOT_RUN)


func _size(w: Dictionary) -> float:
	var o := float(w.get("open", 1.0))
	return float(w["r"]) * lerpf(0.35, 1.0, 1.0 - (1.0 - o) * (1.0 - o))


func _out_z(sk: Skeleton3D, w: Dictionary) -> float:
	return (_bone(sk, w).basis * (w["out"] as Vector3)).normalized().z


## Rozdarcia zwrócone ku kamerze; na samym obrysie ciała słabną, zamiast znikać nagle.
func _shown(sk: Skeleton3D) -> Array:
	var seen: Array = []
	for w in _fixed:
		var z := _out_z(sk, w)
		if z > FACING:
			w["k"] = smoothstep(FACING, 0.0, z)
			seen.append(w)
	return seen + _list


## Dziura po kuli jest prawie okrągła, rozdarcie długie.
func push(sk: Skeleton3D, mats: Array, grow: float) -> void:
	super(sk, mats, grow)
	var cut := PackedVector4Array(_shown(sk).map(func(w: Dictionary) -> Vector4: return w.get("cut", Vector4(1.0, 0.0, 1.15, 0.0))))
	cut.resize(SLOTS)
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter("pin_cut", cut)


func clear(mats: Array) -> void:
	super(mats)
	_fixed.clear()
	_opened.clear()
	_stage = 0


## Śpi (przed walką, po porażce, u dołączającego przed pierwszą paczką): skóra czysta, a pierwsza faza po przebudzeniu jest dla niej nowa,
## więc jej rany są gotowe, bez pękania i krwi.
func rest(mats: Array) -> void:
	soak = 1.0
	if _stage != 0 or not _list.is_empty():
		clear(mats)


## Cała pod taflą. Widok chowa wtedy model i go nie pozuje, więc `live` nie biegnie: stan bierze się wprost z kontraktu widoku.
func sink(mats: Array, phase: int) -> void:
	stage(phase, true, mats)
	soak = 1.0


## Faza i ściekanie wody nad taflą. `away`: poza kadrem.
func live(delta: float, mats: Array, phase: int, away: bool) -> void:
	stage(phase, away or _stage == 0, mats)
	soak = maxf(soak - delta / SOAK_T, 0.0)
	_t = fposmod(_t + delta, 1000.0)
	if away:
		return
	for m in mats:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("runoff", soak)
		sm.set_shader_parameter("runoff_t", _t)
		sm.set_shader_parameter("wet", lerpf(DRY, 1.0, soak))
		sm.set_shader_parameter("wet_rough", lerpf(SHEEN.x, SHEEN.y, soak))
