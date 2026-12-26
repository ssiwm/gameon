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

## Rana Ślepca (SPEC `wounds.ragged`, raport Slepiec-AAA etap 4, runda 1 krytyka): brzeg z szumu w układzie rany zamiast z UV, bo na gładkiej czaszce
## o rzadkim atlasie iloczyn sinusów dawał regularną gwiazdę; lej jest matowy i czarny, a krew barwi własne światło kości na czerwono, zamiast je gasić, bo na nim po ciemku
## opiera się czytelność głowy. Na odsłoniętym mięsie (czerwone kilka razy mocniejsze od zielonego) sama krew ginęła jak cień między żebrami, więc lej jest tam
## większy, a wokół niego widać jasny, poszarpany brzeg (runda 3). Trzosek i Skoczek zostają przy `FRAG`.
const RAGGED_FN := """
float pin_cell(ivec3 c) {
	uvec3 q = uvec3(c + ivec3(4096)) * uvec3(1597334673u, 3812015801u, 2798796415u);
	uint n = (q.x ^ q.y ^ q.z) * 1597334673u;
	return float(n >> 8u) / 16777216.0;
}
float pin_noise(vec3 p) {
	ivec3 i = ivec3(floor(p));
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 lo = mix(vec4(pin_cell(i), pin_cell(i + ivec3(0, 1, 0)), pin_cell(i + ivec3(0, 0, 1)), pin_cell(i + ivec3(0, 1, 1))),
			vec4(pin_cell(i + ivec3(1, 0, 0)), pin_cell(i + ivec3(1, 1, 0)), pin_cell(i + ivec3(1, 0, 1)), pin_cell(i + ivec3(1, 1, 1))), f.x);
	return mix(mix(lo.x, lo.y, f.y), mix(lo.z, lo.w, f.y), f.z) - 0.5;
}
"""
## Jasny brzeg rany na mięsie, tylko Ślepiec (SPEC `wounds.pale`): Żerca ma własny w `FLESH`.
const PALE := ["ALBEDO = mix(ALBEDO, vec3(0.055, 0.003, 0.004) * pin_lift, pd * 0.95);", "ALBEDO = mix(ALBEDO, vec3(0.50, 0.24, 0.17), lip * 0.55);\n\t\t"]
const RAGGED := {
	"float r = length(q) + torn;": """float r = length(q);
			if (r < 2.2) {
				vec3 side = normalize(cross(pin_down[i].xyz, pin_out[i].xyz));
				vec3 l = vec3(dot(q, pin_down[i].xyz), dot(q, side), dot(q, pin_out[i].xyz)) + float(i) * 7.3;
				r += 0.75 * pin_noise(l * 2.1) + 0.45 * pin_noise(l * 5.3);
			}""",
	"float pb = 0.0;": "float pb = 0.0;\n\t\tfloat meat = smoothstep(1.7, 2.6, ALBEDO.r / max(ALBEDO.g, 0.01));\n\t\tfloat lip = 0.0;",
	"pk = max(pk, (1.0 - smoothstep(0.42, 0.60, r)) * k);": "pk = max(pk, (1.0 - smoothstep(0.22 + 0.20 * meat, 0.42 + 0.20 * meat, r)) * k);\n\t\t\tlip = max(lip, smoothstep(0.62, 0.78, r) * (1.0 - smoothstep(0.92, 1.12, r)) * k * meat);",
	"EMISSION *= 1.0 - 0.8 * max(pb, pd);": "EMISSION *= mix(vec3(1.0), vec3(0.80, 0.36, 0.30), max(pb, pd)) * (1.0 - 0.9 * pk);",
	"max(max(pk, pd), pb * 0.6)": "max(pd, pb * 0.6) * (1.0 - pk)",
}

## Rana Kapłana (SPEC `wounds.cloth`, raport Kaplan-AAA etap 3; razem z `ragged`): ORM.B mówi, w co trafiła kula (`enemy_skin.py` ROBE). Skóra (od 0,2)
## krwawi jak u Ślepca. Tkanina (0) pęka w pionowe, postrzępione rozdarcie, a wokół nasiąka krwią: plama rośnie razem ze strużką (`pin_down.w`), splot
## i fałdy zostają widoczne, nic się nie świeci jak mokre mięso. Ozdoby (0,09: kości u pasa, kula na piersi) zostają czyste.
const CLOTH := {
	"\t\tfloat pk = 0.0;": """		float pin_b = texture(orm_tex, UV).b;
		float robe = 1.0 - smoothstep(0.025, 0.055, pin_b);
		float flesh = smoothstep(0.12, 0.17, pin_b);
		float tear = 0.0;
		float fray = 0.0;
		float soak = 0.0;
		float pk = 0.0;""",
	"\t\t\tfloat run_to = pin_down[i].w;": """			float run_to = pin_down[i].w;
			if (robe > 0.0 && length(q) < 4.0) {
				vec3 across = normalize(cross(pin_down[i].xyz, pin_out[i].xyz));
				float ta = dot(q, pin_down[i].xyz);
				float tc = dot(q, across);
				float thread = pin_noise(vec3(tc * 9.0, ta * 1.6, float(i) * 5.1)) + 0.5 * pin_noise(vec3(tc * 21.0, ta * 3.0, float(i) * 3.7));      // nitki osnowy biegną w dół
				float slit = length(vec2(tc * 2.3, ta * 0.95)) + 0.42 * thread;
				float near = 1.0 - smoothstep(1.6, 2.4, abs(dot(q, pin_out[i].xyz)));                              // tylko po tej stronie ciała, jak plama
				tear = max(tear, (1.0 - smoothstep(0.52, 0.60, slit)) * k * near);
				fray = max(fray, smoothstep(0.52, 0.62, slit) * (1.0 - smoothstep(0.70, 0.95, slit)) * k * near);
				float wide = 0.95 + 0.34 * min(run_to, 3.0);                                                   // krew schodzi w dół szybciej niż na boki
				float wick = length(vec2(tc * 1.15, ta > 0.0 ? ta * 0.62 : ta * 1.1)) + 0.55 * pin_noise(vec3(tc * 2.4, ta * 1.5, float(i) * 9.0)) + 0.25 * thread;
				soak = max(soak, (1.0 - smoothstep(wide * 0.72, wide, wick)) * k * near);
			}""",
	"\t\t// Trzosek jest odarty": """		pk *= flesh;
		pb *= flesh;
		pd *= flesh;
		lip *= flesh;
		tear *= robe;
		fray *= robe * (1.0 - tear);
		soak *= robe * (1.0 - tear);
		ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.40, 0.085, 0.075) + vec3(0.020, 0.0012, 0.0012), soak * 0.92);
		ALBEDO = mix(ALBEDO, ALBEDO * 1.5 + vec3(0.012, 0.007, 0.005), fray * 0.45);      // postrzępiony brzeg łapie światło
		ALBEDO = mix(ALBEDO, vec3(0.008, 0.002, 0.002), tear * 0.97);
		EMISSION *= mix(vec3(1.0), vec3(0.75, 0.30, 0.26), soak) * (1.0 - 0.95 * tear);
		// Trzosek jest odarty""",
	"gore_k = max(gore_k, max(pd, pb * 0.6) * (1.0 - pk));": "gore_k = max(gore_k, max(max(pd, pb * 0.6) * (1.0 - pk), soak * 0.22));      // nasiąknięta tkanina tylko lekko lśni",
}
## Jasny, poszarpany brzeg rany na mięsie (SPEC `wounds.lip`, Łupacz): bez niego czarny lej ginie na ciemnym ciele jak cień między mięśniami.
const LIP_SKIN := ["* k * meat);", "* k * max(meat, 0.6));"]      ## brzeg także na ciemnej skórze, nie tylko na czerwonym mięsie
const LIP_AT := "ALBEDO = mix(ALBEDO, vec3(0.055, 0.003, 0.004) * pin_lift, pd * 0.95);"
## Na mięsie po rozbitej płycie (`raw`) wszystko dookoła jest czerwone i mokre, więc rana odcina się tam nie kolorem krwi, tylko jasnością: ciemny
## skrzep, wokół leja blady, tłuszczowy brzeg i strużka ciemniejsza od mięsa.
const LIP := """ALBEDO *= 1.0 - 0.75 * raw * pb;
		EMISSION *= 1.0 - 0.75 * raw * pb;
		ALBEDO = mix(ALBEDO, mix(vec3(0.36, 0.11, 0.085), vec3(0.44, 0.245, 0.17), raw), lip * mix(0.6, 0.8, raw));
		"""

## Rana Żercy (SPEC `wounds.flesh`, raport Zerca-AAA etap 4, runda 1 krytyka): na wierzchu `RAGGED`. Krew przepuszcza fakturę skóry i kończy się strzępami, a nie miękkim
## pasem (wielkie rany wyglądały jak czerwona farba), lej ma jasny, rozdarty brzeg, a strużka nie przechodzi na drugą nogę.
const FLESH := {
	"float r = length(q);": "float r = length(q);\n\t\t\tfloat fine = 0.0;",
	"r += 0.75 * pin_noise(l * 2.1) + 0.45 * pin_noise(l * 5.3);": "r += 0.60 * pin_noise(l * 2.6) + 0.45 * pin_noise(l * 6.5);\n\t\t\t\tfine = pin_noise(l * 15.0);",
	"pb = max(pb, (1.0 - smoothstep(0.70, 1.15, r)) * k);": "pb = max(pb, (1.0 - smoothstep(0.66, 0.90, r + 0.8 * fine)) * k);",
	"vec3(0.060, 0.004, 0.005) * pin_lift + ALBEDO * vec3(0.10, 0.03, 0.03), pb * 0.94)": "vec3(0.034, 0.002, 0.002) * pin_lift + ALBEDO * vec3(0.60, 0.10, 0.08), pb * 0.94)",
	"* k * meat);": "* k * mix(0.55, 1.0, meat));",
	"ALBEDO = mix(ALBEDO, vec3(0.055, 0.003, 0.004) * pin_lift, pd * 0.95);": "ALBEDO = mix(ALBEDO, vec3(0.42, 0.17, 0.12), lip * 0.55);\n\t\tALBEDO = mix(ALBEDO, vec3(0.055, 0.003, 0.004) * pin_lift, pd * 0.95);",
	"smoothstep(1.3, 1.9, abs(dot(q, pin_out[i].xyz)))": "smoothstep(0.9, 1.3, abs(dot(q, pin_out[i].xyz)))",
}

static func code(cfg: Dictionary) -> Array:
	if not bool(cfg.get("ragged", false)):
		return [FN, FRAG]
	var frag := FRAG
	for a: String in RAGGED:
		frag = frag.replace(a, String(RAGGED[a]))
	if bool(cfg.get("cloth", false)):
		for a: String in CLOTH:
			frag = frag.replace(a, String(CLOTH[a]))
	if bool(cfg.get("lip", false)):
		frag = frag.replace(LIP_SKIN[0], LIP_SKIN[1]).replace(LIP_AT, LIP + LIP_AT.replace("pin_lift", "mix(pin_lift, 0.5, raw)"))
	if bool(cfg.get("flesh", false)):
		for a: String in FLESH:
			frag = frag.replace(a, String(FLESH[a]))
	if bool(cfg.get("pale", false)):
		frag = frag.replace(PALE[0], PALE[1] + PALE[0])
	return [FN.replace("[3]", "[%d]" % int(cfg.get("max", MAX))) + RAGGED_FN, frag]


var added := 0                                ## trafienia z raną (testy)
var _list: Array = []                         ## {bone, at, down, out — w układzie kości; r, r0 (m), k, run, to (promienie rany)}
var _next := 0                                ## którą z ran pogłębi kolejne trafienie ponad MAX
var limit := MAX                              ## SPEC `wounds.max` (razem z `ragged`): najwięcej ran, tyle samo miejsc w shaderze
var deepen := DEEPEN                          ## SPEC `wounds.deepen`: jak DEEPEN
var run_max := INF                            ## SPEC `wounds.run_max`: najdłuższa strużka w metrach świata, ile by nie było trafień


func count() -> int:
	return _all().size()


## Ran w shaderze i najwięcej ran od trafień. Żyła (`vein_skin.gd`) ma ich więcej, bo dokłada rany faz.
func slots() -> int:
	return limit


func shots() -> int:
	return limit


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
	w["r"] = minf(float(w["r"]) * deepen.x, float(w["r0"]) * deepen.y)
	w["k"] = 1.0
	w["to"] = float(w["to"]) + RUN_MORE


## Kolejna kula przy komplecie ran, bez szukania skóry (SPEC `wounds.near`): pogłębia ranę najbliższą trafienia `at` na ekranie (oś kamery `toward`).
func deepen_near(sk: Skeleton3D, at: Vector3, toward: Vector3) -> void:
	var best: Dictionary = _list[0]
	var least := INF
	for w: Dictionary in _list:
		var d := _where(sk, w) - at
		var off := (d - toward * d.dot(toward)).length()
		if off < least:
			least = off
			best = w
	added += 1
	_deepen(best)


func has_bone(bone: int) -> bool:
	return _list.any(func(w: Dictionary) -> bool: return int(w["bone"]) == bone)


## Rany z innego modelu tej samej postaci (Mimik: ciało, które wstało, zastępuje model wroga): te same kości, więc zostają tam, gdzie były.
func take(o: RefCounted) -> void:
	_list = (o._list as Array).duplicate(true)
	_next = o._next
	added = o.added


## Rany, które powstały, zanim ten gracz dołączył (od `from` w kolejności): krew już spłynęła.
func settle(from := 0) -> void:
	for w: Dictionary in _list.slice(from):
		w["run"] = float(w["to"])


func _bone(sk: Skeleton3D, w: Dictionary) -> Transform3D:
	return sk.global_transform * sk.get_bone_global_pose(int(w["bone"]))


## Najnowsza rana trzyma się skóry jak siatka: `skin` = [[kość, waga, punkt w układzie kości], ...]. Bez tego idzie sztywno za jedną kością.
func hold(skin: Array) -> void:
	(_list[-1] as Dictionary)["skin"] = skin


## Punkt rany w świecie.
func _where(sk: Skeleton3D, w: Dictionary) -> Vector3:
	return sk.global_transform * held(sk, w["skin"]) if w.has("skin") else _bone(sk, w) * (w["at"] as Vector3)


## Punkt skóry niesiony przez kilka kości (układ szkieletu).
static func held(sk: Skeleton3D, by: Array) -> Vector3:
	var p := Vector3.ZERO
	for h: Array in by:
		p += (sk.get_bone_global_pose(int(h[0])) * (h[2] as Vector3)) * float(h[1])
	return p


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
		var r := _size(w) * grow
		at.append(Vector4(p.x, p.y, p.z, r))
		down.append(Vector4(d.x, d.y, d.z, minf(float(w["run"]), run_max / r)))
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
