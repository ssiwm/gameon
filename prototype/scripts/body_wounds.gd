extends RefCounted
## Rany przypięte do ciała (SPEC `wounds.pinned`, raport Trzosek-AAA V3): kula wokół punktu skóry, który idzie z kością, a nie plama w UV jak
## u Wołka. Atlas Trzoska jest pocięty na drobne wyspy, więc z rany w UV kamera widziała średnio 27% powierzchni, a co trzeciej nie widziała
## wcale; z tej widzi 56%. Sam obraz: punkt trafienia daje kontrakt widoku (`hit_at`), więc u każdego gracza rana jest w tym samym miejscu.
## Nic nie świeci. Najwyżej MAX ran: dalsze trafienia pogłębiają te, które już są. Wynik idzie do shadera wroga (`FN`, `FRAG`).

const MAX := 3
const DEEPEN := Vector2(1.18, 1.7)            ## promień × przy każdym pogłębieniu i najwięcej względem pierwszego
const RUN_MORE := 0.7                         ## promieni rany: o tyle dłuższa strużka po pogłębieniu
const FN := """
uniform vec4 pin_at[3];           // xyz: rana w świecie, w: promień (m) — body_wounds.gd
uniform vec4 pin_down[3];         // xyz: w dół po skórze w chwili trafienia (idzie z kością), w: długość strużki teraz (promienie)
uniform vec4 pin_out[3];          // xyz: na zewnątrz ciała, w: siła 0..1
uniform int pin_n = 0;
uniform float pin_lift = 1.0;      // SPEC `wounds.lift`: jaśniejsza krew na ciemnej skórze (Podsłuchacz)
"""
const FRAG := """
	if (pin_n > 0) {
		vec3 pw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float torn = 0.24 * sin(UV.x * 260.0 + 1.7 * sin(UV.y * 190.0)) * sin(UV.y * 230.0 + 1.3 * sin(UV.x * 170.0));      // poszarpany brzeg w UV: trzyma się skóry
		float pk = 0.0;
		float pb = 0.0;
		float pd = 0.0;
		for (int i = 0; i < pin_n; i++) {
			vec3 q = (pw - pin_at[i].xyz) / max(pin_at[i].w, 1.0e-4);
			float k = pin_out[i].w;
			float r = length(q) + torn;
			pk = max(pk, (1.0 - smoothstep(0.42, 0.60, r)) * k);
			pb = max(pb, (1.0 - smoothstep(0.70, 1.15, r)) * k);
			float run_to = pin_down[i].w;
			if (run_to > 0.05) {
				float a = dot(q, pin_down[i].xyz);
				float c = dot(q, normalize(cross(pin_down[i].xyz, pin_out[i].xyz))) - 0.1 * sin(a * 5.0 + float(i) * 2.1);
				float wid = mix(0.30, 0.13, clamp(a / run_to, 0.0, 1.0));
				float run = (1.0 - smoothstep(wid * 0.5, wid, abs(c))) * smoothstep(0.1, 0.35, a) * (1.0 - smoothstep(run_to - 0.15, run_to, a));
				float bead = (1.0 - smoothstep(0.10, 0.17, length(vec2(a - run_to + 0.1, c)))) * step(0.5, run_to);
				pd = max(pd, max(run, bead) * k * (1.0 - smoothstep(1.3, 1.9, abs(dot(q, pin_out[i].xyz)))));      // tylko po tej stronie ciała
			}
		}
		// Trzosek jest odarty ze skóry: rana musi być ciemniejsza od jego własnych wgłębień — czarny lej, wokół zakrzepła krew
		ALBEDO = mix(ALBEDO, vec3(0.060, 0.004, 0.005) * pin_lift + ALBEDO * vec3(0.10, 0.03, 0.03), pb * 0.94);
		ALBEDO = mix(ALBEDO, vec3(0.055, 0.003, 0.004) * pin_lift, pd * 0.95);
		ALBEDO = mix(ALBEDO, vec3(0.010, 0.001, 0.001), pk * 0.97);
		EMISSION *= 1.0 - 0.8 * max(pb, pd);
		gore_k = max(gore_k, max(max(pk, pd), pb * 0.6));
	}
"""

var added := 0                                ## trafienia z raną (testy)
var _list: Array = []                         ## {bone, at, down, out — w układzie kości; r, r0 (m), k, run, to (promienie rany)}
var _next := 0                                ## którą z ran pogłębi kolejne trafienie ponad MAX


func count() -> int:
	return _all().size()


## Ran w shaderze i najwięcej ran od trafień. Żyła (`vein_skin.gd`) ma ich więcej, bo dokłada rany faz.
func slots() -> int:
	return MAX


func shots() -> int:
	return MAX


func _all() -> Array:
	return _list


## Nowa rana w punkcie skóry `at` (świat) na kości `bone`; `out` — ku kamerze, `r` — promień (m), `run` — docelowa długość strużki (promienie).
## Trafienie w istniejącą ranę albo ponad MAX tylko ją pogłębia.
func hit(sk: Skeleton3D, bone: int, at: Vector3, out: Vector3, r: float, k: float, run: float) -> void:
	added += 1
	for w in _list:
		if at.distance_to(_where(sk, w)) < float(w["r"]):
			_deepen(w)
			return
	if _list.size() >= shots():
		_deepen(_list[_next % shots()])
		_next += 1
		return
	var inv := (sk.global_transform * sk.get_bone_global_pose(bone)).affine_inverse()
	_list.append({"bone": bone, "at": inv * at, "down": inv.basis * Vector3.DOWN, "out": inv.basis * out, "r": r, "r0": r, "k": k, "run": 0.0, "to": run})


func _deepen(w: Dictionary) -> void:
	w["r"] = minf(float(w["r"]) * DEEPEN.x, float(w["r0"]) * DEEPEN.y)
	w["k"] = 1.0
	w["to"] = float(w["to"]) + RUN_MORE


func _bone(sk: Skeleton3D, w: Dictionary) -> Transform3D:
	return sk.global_transform * sk.get_bone_global_pose(int(w["bone"]))


## Najnowsza rana trzyma się skóry jak siatka: `skin` = [[kość, waga, punkt w układzie kości], ...]. Bez tego idzie sztywno za jedną kością.
func hold(skin: Array) -> void:
	(_list[-1] as Dictionary)["skin"] = skin


## Punkt rany w świecie.
func _where(sk: Skeleton3D, w: Dictionary) -> Vector3:
	if w.has("skin"):
		var p := Vector3.ZERO
		for s in w["skin"]:
			p += sk.global_transform * sk.get_bone_global_pose(int(s[0])) * (s[2] as Vector3) * float(s[1])
		return p
	return _bone(sk, w) * (w["at"] as Vector3)


## Strużki rosną o `rate` promieni na sekundę.
func step(delta: float, rate: float) -> void:
	for w in _all():
		w["run"] = minf(float(w["to"]), float(w["run"]) + rate * delta)


func _size(w: Dictionary) -> float:
	return float(w["r"])


## Rany, które w tej pozie idą do shadera.
func _shown(_sk: Skeleton3D) -> Array:
	return _all()


## Miejsca ran z bieżącej pozy do materiałów; `grow` — mnożnik promieni (spadające zdrowie).
func push(sk: Skeleton3D, mats: Array, grow: float) -> void:
	var at := PackedVector4Array()
	var down := PackedVector4Array()
	var out := PackedVector4Array()
	for w in _shown(sk):
		var xf := _bone(sk, w)
		var p := _where(sk, w)
		var d := (xf.basis * (w["down"] as Vector3)).normalized()
		var o := (xf.basis * (w["out"] as Vector3)).normalized()
		at.append(Vector4(p.x, p.y, p.z, _size(w) * grow))
		down.append(Vector4(d.x, d.y, d.z, float(w["run"])))
		out.append(Vector4(o.x, o.y, o.z, float(w["k"])))
	var n := at.size()
	for a: PackedVector4Array in [at, down, out]:
		a.resize(slots())
	for m in mats:
		var sm := m as ShaderMaterial
		sm.set_shader_parameter("pin_at", at)
		sm.set_shader_parameter("pin_down", down)
		sm.set_shader_parameter("pin_out", out)
		sm.set_shader_parameter("pin_n", n)


## Wróg ożył: bez ran.
func clear(mats: Array) -> void:
	_list.clear()
	_next = 0
	for m in mats:
		(m as ShaderMaterial).set_shader_parameter("pin_n", 0)
