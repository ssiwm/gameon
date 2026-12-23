extends Node3D
## Strzelnica FPP — płomień wylotowy, łuski i dym w świecie tunelu (RANGE_FPS_PLAN.md). Łuska wylatuje z okna wyrzutowego (prędkość w prawo, w górę i lekko
## w tył, rotacja), odbija się od ławy, podłogi i ścian z tłumieniem i stukiem, a potem leży na ziemi — najwyżej CASINGS_MAX naraz
## (najstarsze znikają). Łuski 7,62×39 z tamtych lat były stalowe, lakierowane na zielonoszaro; śrut — czerwona łuska z mosiężnym denkiem.
## Płomień i dym strzału (`shot`) są wspólne dla lokalnego gracza i kolegów obok; węzły w pulach, `_process` działa tylko, póki płomień świeci.
## Smużki z gorącej lufy: WeaponController.barrel_of. Geometria kolizji jak w range_sim.gd.

const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const WeaponDef := preload("res://scripts/weapon_def.gd")

const CASINGS_MAX := 60
const MAGS_MAX := 10
const G := Vector3(0.0, -9.81, 0.0)
const BOUNCE := 0.32                  ## odbicie w pionie (stal o beton / drewno)
const SLIDE := 0.55                   ## tłumienie w poziomie przy odbiciu
const REST_SPEED := 0.22              ## m/s — wolniej leży
const RESTLESS := 20                  ## odbić magazynka (zwykle do 18): dalej kładzie się na tym, co ma pod sobą, bo obok nie ma miejsca
const R_RIFLE := 0.0056               ## m — promień łuski 7,62×39 przy denku
const L_RIFLE := 0.039
const R_SHELL := 0.0105               ## m — łuska 12/70
const L_SHELL := 0.07
const R_PISTOL := 0.005               ## m — łuska 9×18
const L_PISTOL := 0.018
enum Case { NONE, RIFLE, SHELL, PISTOL }
const FLAMES := 6                     ## płomienie wylotowe w puli
const FLAME_S := 0.06                 ## s — czas płomienia; pierwsza narysowana klatka zawsze ma pełny
const PUFFS := 12                     ## obłoki dymu w puli (najstarszy ustępuje)
const PUFF_S := 1.2                   ## s — czas obłoku
const FIRE_COL := Color(1.0, 0.42, 0.08)
const ARC_COL := Color(0.25, 0.6, 1.0)   ## wyładowanie szyny SPECTER-1

var _casings: Array = []              ## [{node, v, w (Vector3 rad/s), r, ext (połowy wymiarów), bounces, rest}]
var _case_mesh := {}                  ## Case → siatka
var _wisp: CPUParticles3D
var _flames: Array = []               ## [{node, t (s od strzału, < 0 — wolny)}]
var _flame_i := 0
var _puffs: Array = []                ## jak `_flames`
var _puff_i := 0

func _ready() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.46, 0.47, 0.34)                # stal lakierowana na zielonoszaro, z połyskiem lakieru
	steel.metallic = 0.6
	steel.roughness = 0.42
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.78, 0.60, 0.28)
	brass.metallic = 0.85
	brass.roughness = 0.34
	var plastic := StandardMaterial3D.new()
	plastic.albedo_color = Color(0.45, 0.06, 0.05)
	plastic.roughness = 0.6
	var dark := StandardMaterial3D.new()                         # okopcone wnętrze u wylotu łuski
	dark.albedo_color = Color(0.03, 0.028, 0.025)
	# wałki wzdłuż y, denko u dołu: [promień dołu, promień góry, y dołu, y góry, materiał]
	var h := L_RIFLE * 0.5
	_case_mesh[Case.RIFLE] = _case_of([[R_RIFLE, R_RIFLE, -h, -h + 0.0013, steel], [0.0048, 0.0048, -h + 0.0013, -h + 0.0024, steel],
		[R_RIFLE, 0.0053, -h + 0.0024, h - 0.013, steel], [0.0053, 0.0043, h - 0.013, h - 0.009, steel], [0.0043, 0.0043, h - 0.009, h, steel],
		[0.0037, 0.0037, h - 0.001, h + 0.0002, dark]])
	h = L_SHELL * 0.5
	_case_mesh[Case.SHELL] = _case_of([[0.0117, 0.0117, -h, -h + 0.0018, brass], [0.0108, 0.0108, -h + 0.0018, -h + 0.018, brass],
		[R_SHELL, 0.0101, -h + 0.018, h, plastic], [0.0091, 0.0091, h - 0.001, h + 0.0002, dark]])
	h = L_PISTOL * 0.5
	_case_mesh[Case.PISTOL] = _case_of([[R_PISTOL, R_PISTOL, -h, -h + 0.0012, steel], [0.0043, 0.0043, -h + 0.0012, -h + 0.0021, steel],
		[R_PISTOL, 0.0049, -h + 0.0021, h, steel], [0.0042, 0.0042, h - 0.001, h + 0.0002, dark]])
	for i in FLAMES + PUFFS:
		var mi := MeshInstance3D.new()
		mi.mesh = _flame_mesh() if i < FLAMES else _puff_mesh()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		add_child(mi)
		(_flames if i < FLAMES else _puffs).append({"node": mi, "t": -1.0})
	set_process(false)
	_wisp = _smoke_emitter(24, 2.2, 0.12, 0.06)
	_wisp.emitting = false
	_wisp.one_shot = false
	add_child(_wisp)

## Bryła łuski z wałków jedna przy drugiej (`_ready`): każdy materiał to osobna powierzchnia.
func _case_of(rings: Array) -> ArrayMesh:
	var am := ArrayMesh.new()
	var mats: Array = []
	for g in rings:
		if not mats.has(g[4]):
			mats.append(g[4])
	for m in mats:
		var st := SurfaceTool.new()
		for g in rings:
			if g[4] != m:
				continue
			var cy := CylinderMesh.new()
			cy.bottom_radius = g[0]
			cy.top_radius = g[1]
			cy.height = float(g[3]) - float(g[2])
			cy.radial_segments = 16
			cy.rings = 0
			st.append_from(cy, 0, Transform3D(Basis.IDENTITY, Vector3(0.0, (float(g[2]) + float(g[3])) * 0.5, 0.0)))
		st.set_material(m)
		st.commit(am)
	return am

# ---------------------------------------------------------------- strzał

## Czy strzał tej broni daje płomień, światło i dym z wylotu: guma CIĘGNO-6 nie ma ładunku, a promień i ogień ciągły rysuje range_special.gd.
static func flashes(d: WeaponDef) -> bool:
	return d.flash_size > 0.0 and not d.is_continuous()

## Kolor światła i energia błysku (OmniLight3D przy wylocie — lokalny gracz: range_view.gd, koledzy: range_others.gd).
static func flash_light_color(d: WeaponDef) -> Color:
	return Color(0.55, 0.78, 1.0) if d.kind == WeaponDef.Kind.RAIL else Color(1.0, 0.75, 0.42)

static func flash_energy(d: WeaponDef) -> float:
	return minf(3.4 * d.flash_light, 6.5) * (0.3 if d.suppressor > 0.0 else 1.0)

## Strzał z wylotu `pos` wzdłuż `dir`: płomień (wielkość × `k`) i obłok dymu.
func shot(d: WeaponDef, pos: Vector3, dir: Vector3, k := 1.0) -> void:
	if not flashes(d):
		return
	var quiet := d.suppressor > 0.0
	_flame(pos, dir, clampf(0.075 * d.flash_size, 0.22, 0.52) * k * (0.35 if quiet else 1.0), ARC_COL if d.kind == WeaponDef.Kind.RAIL else FIRE_COL)
	puff(pos, dir, clampf(d.flash_size / 6.0, 0.55, 1.3) * (1.2 if quiet else 1.0))

func _flame(pos: Vector3, dir: Vector3, size: float, col: Color) -> void:
	var f: Dictionary = _flames[_flame_i]
	_flame_i = (_flame_i + 1) % FLAMES
	var mi := f["node"] as MeshInstance3D
	mi.global_transform = Transform3D(_along(dir).scaled(Vector3.ONE * size * randf_range(0.88, 1.12)), pos)
	mi.set_instance_shader_parameter("seed", randf() * 100.0)
	mi.set_instance_shader_parameter("tint", col)
	mi.set_instance_shader_parameter("k", 1.0)
	mi.visible = true
	f["t"] = 0.0
	set_process(true)

## Układ z osią x wzdłuż lufy, losowo obrócony wokół niej.
static func _along(dir: Vector3) -> Basis:
	var x := dir.normalized()
	var z := x.cross(Vector3.UP if absf(x.y) < 0.95 else Vector3.RIGHT).normalized()
	return Basis(x, randf() * TAU) * Basis(x, z.cross(x), z)

## Wiek płomieni i obłoków rośnie po narysowaniu: długa klatka nie gasi płomienia, zanim go widać.
func _process(delta: float) -> void:
	var live := false
	for f in _flames:
		var t := float(f["t"])
		if t >= 0.0:
			live = true
			(f["node"] as MeshInstance3D).set_instance_shader_parameter("k", 1.0 - t / FLAME_S)
			_age(f, delta, FLAME_S)
	for f in _puffs:
		var t := float(f["t"])
		if t >= 0.0:
			live = true
			(f["node"] as MeshInstance3D).set_instance_shader_parameter("age", t)
			_age(f, delta, PUFF_S)
	set_process(live)

func _age(f: Dictionary, delta: float, life: float) -> void:
	if float(f["t"]) >= life:
		(f["node"] as MeshInstance3D).visible = false
		f["t"] = -1.0
	else:
		f["t"] = float(f["t"]) + maxf(delta, 0.0)                # przy zmianie tempa gry silnik potrafi oddać klatkę z ujemnym czasem

const FLAME_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
instance uniform float k = 0.0;                    // 1 świeży … 0 zgasły
instance uniform float seed = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0, 0.42, 0.08, 1.0);
varying flat float part;                           // 0 rozeta w poprzek lufy, 1 język wzdłuż lufy

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i.x + i.y * 57.0);
	float b = hash(i.x + 1.0 + i.y * 57.0);
	float c = hash(i.x + (i.y + 1.0) * 57.0);
	float d = hash(i.x + 1.0 + (i.y + 1.0) * 57.0);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() { part = COLOR.r; }

void fragment() {
	float heat = 0.0;
	if (part < 0.5) {
		vec2 p = UV * 2.0 - 1.0;
		float r = length(p);
		float a = atan(p.y, p.x);
		for (int i = 0; i < 6; i++) {                              // ramiona różnej długości, zwężone ku końcom
			float fi = float(i);
			float an = (fi + 0.6 * hash(seed + fi)) * TAU / 6.0;
			float len = 0.35 + 0.6 * hash(seed * 3.0 + fi * 1.7);
			float along = r * cos(a - an);
			float across = r * sin(a - an) + (noise(vec2(along * 7.0, seed + fi * 9.0)) - 0.5) * 0.10 * along;
			float w = 0.015 + 0.085 * max(1.0 - along / len, 0.0);
			heat += step(0.0, along) * pow(max(1.0 - along / len, 0.0), 1.2) * exp(-across * across / (w * w));
		}
		heat += 1.3 * exp(-r * r * 60.0);                         // rdzeń
		heat *= smoothstep(1.0, 0.7, r);
	} else {
		float x = UV.x;
		float y = UV.y * 2.0 - 1.0;
		y += (noise(vec2(x * 6.0 + seed, seed * 0.7)) - 0.5) * 0.35 * x;
		float w = 0.12 + 0.42 * sqrt(x) * (1.0 - x);
		float n = noise(vec2(x * 7.0 - seed, y * 3.0 + seed));
		heat = exp(-y * y / (w * w)) * pow(1.0 - x, 1.4) * (0.5 + 1.1 * n) * smoothstep(0.0, 0.04, x + 0.02);
		heat *= smoothstep(1.0, 0.75, abs(y));
	}
	heat *= k * (0.35 + 0.65 * k);
	vec3 hot = mix(tint.rgb, vec3(1.0, 0.93, 0.78), 0.85);
	ALBEDO = mix(tint.rgb * 1.4, hot * 2.4, smoothstep(0.35, 1.3, heat));
	ALPHA = clamp(heat, 0.0, 1.0);
}
"""

static var _flame_m: ArrayMesh

## Płomień o wielkości 1 m wzdłuż +x: rozeta w poprzek lufy (widok strzelca) i trzy języki wzdłuż niej (widok z boku, kolega obok).
static func _flame_mesh() -> ArrayMesh:
	if _flame_m != null:
		return _flame_m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads: Array = [[0.0, Vector3(0.03, 0.0, 0.0), Vector3(0.0, 0.5, 0.0), Vector3(0.0, 0.0, 0.5)]]    # [część, środek, pół osi u, pół osi v]
	for i in 3:
		var a := PI * float(i) / 3.0
		quads.append([1.0, Vector3(0.55, 0.0, 0.0), Vector3(0.6, 0.0, 0.0), Vector3(0.0, cos(a), sin(a)) * 0.28])
	for q in quads:
		var c: Vector3 = q[1]
		var u: Vector3 = q[2]
		var v: Vector3 = q[3]
		for s in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
			st.set_color(Color(q[0], 0.0, 0.0))
			st.set_uv(Vector2(0.5 + 0.5 * s[0], 0.5 + 0.5 * s[1]))
			st.add_vertex(c + u * float(s[0]) + v * float(s[1]))
	var sh := Shader.new()
	sh.code = FLAME_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	st.set_material(m)
	_flame_m = st.commit()
	return _flame_m

## Okno wyrzutowe w układzie broni (`info` — Char3D.gun_info): prawa strona komory, za chwytem; w pistolecie tuż przed chwytem.
static func port(info: Dictionary) -> Vector3:
	var grip: Vector3 = info.get("grip", Vector3.ZERO)
	return Vector3(grip.x + (0.07 if _pistol(info) else 0.11), (info.get("muzzle", Vector3(0.6, 0.1, 0.0)) as Vector3).y - 0.012, 0.02)

static func _pistol(info: Dictionary) -> bool:
	return float(info.get("length", 1.0)) < 0.45

## Łuska broni `d` z okna w punkcie `pos`; `basis` — układ broni w świecie (x lufa, y góra, z prawo). Leci w prawo, w górę i lekko do przodu.
func eject_from(d: WeaponDef, info: Dictionary, pos: Vector3, basis: Basis) -> void:
	if d.casing <= 0:
		return
	eject(pos, basis * Vector3(randf_range(0.3, 1.0), randf_range(1.0, 1.6), randf_range(2.4, 3.2)),
		Case.SHELL if d.casing >= 2 else (Case.PISTOL if _pistol(info) else Case.RIFLE))

## Łuska w świecie: `pos` (m), prędkość `vel` (m/s), `kind` — Case.
func eject(pos: Vector3, vel: Vector3, kind := Case.RIFLE) -> void:
	var big := kind == Case.SHELL
	var mi := MeshInstance3D.new()
	mi.mesh = _case_mesh[kind]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	mi.basis = Basis(Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized(), randf() * TAU)
	var w := Vector3(randf_range(-25.0, 25.0), randf_range(-8.0, 8.0), randf_range(-25.0, 25.0))
	var r := R_SHELL if big else (R_PISTOL if kind == Case.PISTOL else R_RIFLE)
	var half := (L_SHELL if big else (L_PISTOL if kind == Case.PISTOL else L_RIFLE)) * 0.5
	_casings.append({"node": mi, "v": vel, "w": w, "r": r, "ext": Vector3(r, half, r), "bounces": 0, "rest": false, "big": big})
	var cases := _casings.filter(func(c: Dictionary) -> bool: return not c.get("is_mag", false))    # magazynki mają własny limit (`drop_mag`)
	if cases.size() > CASINGS_MAX:
		(cases[0]["node"] as Node).queue_free()
		_casings.erase(cases[0])

## Pusty magazynek / zbiornik (`mag` z GunModel.loose_mag) wypadający z gniazda przy przeładowaniu z pustego: spada na ławę lub podłogę
## z obrotem i stukiem, odbija się i kładzie na boku.
func drop_mag(mag: Node3D, pos: Vector3, basis: Basis, vel: Vector3, keep := MAGS_MAX, by := 0) -> void:
	mag.name = "RangeDroppedMag"
	add_child(mag)
	mag.global_position = pos
	mag.basis = basis.orthonormalized()
	var w := Vector3(randf_range(-5.0, 5.0), randf_range(-3.0, 3.0), randf_range(-6.0, 6.0))
	var ext := (mag.get_meta("ext", GunModel.bounds(mag).size * 0.5) as Vector3).max(Vector3.ONE * 0.012)
	mag.set_meta("ext", ext)
	_casings.append({"node": mag, "v": vel, "w": w, "ext": ext, "bounces": 0, "rest": false, "big": true, "is_mag": true, "by": by})
	var mags := _casings.filter(func(c: Dictionary) -> bool: return bool(c.get("is_mag", false)) and int(c["by"]) == by)
	if mags.size() > keep:
		(mags[0]["node"] as Node).queue_free()
		_casings.erase(mags[0])
		_drop_unheld()

## Obłok dymu z wylotu: `dir` — kierunek lufy w świecie, `strength` — ile dymu (0..1,5). Wylatuje do przodu, hamuje, rośnie i rozwiewa się.
func puff(pos: Vector3, dir: Vector3, strength := 1.0) -> void:
	var f: Dictionary = _puffs[_puff_i]
	_puff_i = (_puff_i + 1) % PUFFS
	var mi := f["node"] as MeshInstance3D
	mi.global_transform = Transform3D(_along(dir), pos)
	mi.set_instance_shader_parameter("seed", randf() * 100.0)
	mi.set_instance_shader_parameter("strength", strength)
	mi.set_instance_shader_parameter("age", 0.0)
	mi.visible = true
	f["t"] = 0.0
	set_process(true)

const PUFF_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
uniform sampler2D cloud : repeat_disable, filter_linear_mipmap;
uniform float life = 1.2;
instance uniform float age = 0.0;                  // s od strzału
instance uniform float seed = 0.0;
instance uniform float strength = 1.0;
varying flat float fade;
varying flat float glow;

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }

void vertex() {
	float i = floor(COLOR.r * 16.0 + 0.5) + floor(seed * 7.0);                 // numer kłębu, inny układ w każdym strzale
	float a = hash(i) * TAU;
	float far = 0.15 + 0.85 * hash(i + 3.3);
	vec3 d = vec3(1.0, 0.24 * cos(a) * hash(i + 5.1), 0.24 * sin(a) * hash(i + 5.1));
	vec3 w = (MODEL_MATRIX * vec4(d * 0.62 * far * (0.6 + 0.4 * strength) * (1.0 - exp(-4.5 * age)), 1.0)).xyz;
	w.y += 0.10 * age * age + 0.03 * age;
	float r = (0.035 + 0.17 * (1.0 - exp(-2.6 * age))) * (0.7 + 0.6 * hash(i + 7.7)) * (0.6 + 0.4 * strength);
	float rot = hash(i + 9.9) * TAU + age * (hash(i + 11.0) - 0.5) * 1.6;
	vec2 q = mat2(vec2(cos(rot), sin(rot)), vec2(-sin(rot), cos(rot))) * (UV * 2.0 - 1.0) * r;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz + vec3(q, 0.0);
	float t = clamp(age / life, 0.0, 1.0);
	fade = strength * smoothstep(0.0, 0.03, age + 0.012) * (1.0 - t) * (1.0 - t);
	glow = exp(-age * 28.0);
}

void fragment() {
	ALBEDO = vec3(0.27, 0.245, 0.215) + vec3(0.55, 0.26, 0.08) * glow;        // na początku podświetlony płomieniem
	ALPHA = clamp(texture(cloud, UV).a * 0.42 * fade, 0.0, 1.0);
}
"""

static var _puff_m: ArrayMesh

## Obłok z siedmiu kłębów zwróconych do kamery; położenie i wielkość każdego liczy PUFF_SHADER z wieku obłoku.
static func _puff_mesh() -> ArrayMesh:
	if _puff_m != null:
		return _puff_m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 7:
		for s in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			st.set_color(Color(float(i) / 16.0, 0.0, 0.0))
			st.set_uv(Vector2(s[0], s[1]))
			st.add_vertex(Vector3.ZERO)
	var sh := Shader.new()
	sh.code = PUFF_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("cloud", _cloud())
	m.set_shader_parameter("life", PUFF_S)
	st.set_material(m)
	_puff_m = st.commit()
	_puff_m.custom_aabb = AABB(Vector3(-0.5, -0.6, -0.6), Vector3(1.8, 1.4, 1.2))
	return _puff_m

## Smużki z gorącej lufy (wołać co klatkę): `heat` 0..1 — od 0,45 dym, im goręcej, tym gęściej.
func barrel_smoke(pos: Vector3, heat: float) -> void:
	_wisp.global_position = pos
	var on := heat > 0.45
	if on != _wisp.emitting:
		_wisp.emitting = on
	_wisp.color = Color(1.0, 1.0, 1.0, clampf((heat - 0.45) / 0.55, 0.2, 1.0))   # im goręcej, tym gęściej (przezroczystość)

func _smoke_emitter(amount: int, life: float, alpha: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = maxi(amount, 1)
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 25.0
	p.gravity = Vector3(0.0, 0.18, 0.0)                         # ciepły dym unosi się powoli
	p.initial_velocity_min = 0.05
	p.initial_velocity_max = 0.2
	p.damping_min = 1.2
	p.damping_max = 2.0
	p.angle_min = -180.0                                         # każda cząstka obrócona inaczej: obłok, a nie rząd tych samych plam
	p.angle_max = 180.0
	p.angular_velocity_min = -35.0
	p.angular_velocity_max = 35.0
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.35))
	sc.add_point(Vector2(1.0, 1.6))
	p.scale_amount_curve = sc
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.06, 1.0])
	ramp.colors = PackedColorArray([Color(0.84, 0.82, 0.79, 0.0), Color(0.82, 0.80, 0.77, alpha), Color(0.7, 0.69, 0.67, 0.0)])
	p.color_ramp = ramp
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	p.mesh = q
	p.material_override = smoke_mat()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p

## Pył z trafionego betonu, drewna albo piasku: miękki obłoczek w barwie `col`, oświetlony lampami tunelu.
func dust(pos: Vector3, n: Vector3, col: Color) -> void:
	var p := _smoke_emitter(7, 0.9, 0.42, 0.075)
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = n
	p.spread = 32.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.9
	p.gravity = Vector3(0.0, -0.25, 0.0)
	p.color = col
	add_child(p)
	p.global_position = pos
	p.emitting = true
	get_tree().create_timer(1.3).timeout.connect(p.queue_free)

## Wspólny materiał dymu i pyłu: kłąb zwrócony do kamery, cieniowany, więc w ciemnym końcu tunelu gaśnie, a przy lampie i błysku jaśnieje.
## Obłok nie ma strony od światła: Lambert „wrap” i światło z tyłu — bez nich kwadraty dostawały światło tylko pod kątem i wychodziły czarne
## tarcze. Emiter rysuje cząstkę o klatkę wcześniej, niż policzy jej kolor: jest wtedy nieprzezroczyście czarna, więc czystą czerń shader pomija.
const SMOKE_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled, diffuse_lambert_wrap, specular_disabled;
uniform sampler2D cloud : repeat_disable, filter_linear_mipmap;

void vertex() {
	float c = cos(INSTANCE_CUSTOM.x);
	float s = sin(INSTANCE_CUSTOM.x);
	float size = length(MODEL_MATRIX[0].xyz);
	VERTEX.xy = mat2(vec2(c, -s), vec2(s, c)) * VERTEX.xy * size;
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.6);
	ALPHA = COLOR.a * texture(cloud, UV).a * step(0.001, COLOR.r + COLOR.g + COLOR.b);
}
"""

static var _smoke_m: ShaderMaterial

static func smoke_mat() -> ShaderMaterial:
	if _smoke_m == null:
		var sh := Shader.new()
		sh.code = SMOKE_SHADER
		_smoke_m = ShaderMaterial.new()
		_smoke_m.shader = sh
		_smoke_m.set_shader_parameter("cloud", _cloud())
	return _smoke_m

static var _dot: GradientTexture2D

static func soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(0.5, 0.0)
		_dot.width = 64
		_dot.height = 64
	return _dot

static var _cloud_tex: ImageTexture

## Kłąb dymu: szum o miękkim, nieregularnym brzegu (raz na sesję).
static func _cloud() -> ImageTexture:
	if _cloud_tex == null:
		var n := FastNoiseLite.new()
		n.seed = 7
		n.frequency = 0.045
		n.fractal_octaves = 3
		var im := Image.create(64, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
				var v := 0.5 + 0.9 * n.get_noise_2d(x, y)
				im.set_pixel(x, y, Color(1.0, 1.0, 1.0, smoothstep(1.0, 0.25, r + 0.45 * (0.5 - v)) * smoothstep(1.0, 0.8, r) * clampf(0.35 + 0.8 * v, 0.0, 1.0)))
		im.generate_mipmaps()
		_cloud_tex = ImageTexture.create_from_image(im)
	return _cloud_tex

## Połowy obrysu przedmiotu o połowach wymiarów `ext` w obrocie `b`, w osiach świata.
static func _reach(b: Basis, ext: Vector3) -> Vector3:
	return (b.x * ext.x).abs() + (b.y * ext.y).abs() + (b.z * ext.z).abs()

## Magazynek `n` w punkcie `p` a te, które już leżą: x, z — miejsce odsunięte od leżących obok (krótszą stroną), y — wierzch leżących pod nim.
## `stay` — zostaje w miejscu: sama wysokość, bez odsuwania.
func _pile(n: Node3D, p: Vector3, ext: Vector3, stay: bool) -> Vector3:
	var out := Vector3(p.x, 0.0, p.z)
	var mine := _reach(n.basis, ext)
	var lying := _casings.filter(func(c: Dictionary) -> bool: return c.get("is_mag", false) and int(c["bounces"]) > 0 and c["node"] != n)
	for i in range(5 if stay else 0, 6):                         # odsunięty od jednego może wejść w drugi; ostatni przebieg już tylko mierzy wysokość
		var moved := false
		out.y = 0.0
		for c in lying:
			var o := c["node"] as Node3D
			var q := o.global_position
			var sum := mine + _reach(o.basis, c["ext"])
			var gap := Vector2(sum.x - absf(out.x - q.x), sum.z - absf(out.z - q.z))
			var high := GunModel.rest_height(o)
			if gap.x <= 0.001 or gap.y <= 0.001 or q.y - high > p.y:    # ten drugi leży na nim
				continue
			var top := q.y + high
			if p.y > top or i == 5 and c["rest"]:                # leży pod nim albo obok nie ma już miejsca
				out.y = maxf(out.y, top)
			if i == 5 or not c["rest"] or p.y > top and not c.get("piled", false):
				continue
			moved = true                                         # ze stosu dwóch się zsuwa
			if gap.x < gap.y or i > 1:
				out.x += gap.x if out.x > q.x else -gap.x
			else:
				out.z += gap.y if out.z > q.z else -gap.y
		if not moved:
			break
		var at := _clear(Vector3(out.x, p.y, out.z), n.basis, ext)
		out = Vector3(at.x, out.y, at.z)
	return out

## Wierzch najwyższego leżącego magazynka pod magazynkiem `n` (0 — nie ma żadnego).
func _under(n: Node3D, ext: Vector3) -> float:
	var top := 0.0
	var p := n.global_position
	for c in _casings:
		var o := c["node"] as Node3D
		if not c.get("is_mag", false) or o == n or not c["rest"]:
			continue
		var gap := _reach(n.basis, ext) + _reach(o.basis, c["ext"]) - (p - o.global_position).abs()
		if o.global_position.y < p.y and gap.x > 0.001 and gap.z > 0.001:
			top = maxf(top, o.global_position.y + GunModel.rest_height(o))
	return top

## Leżące magazynki, spod których inny zniknął albo się zsunął, spadają dalej, a po nich te, które leżały na nich.
func _drop_unheld() -> void:
	var again := false
	for c in _casings:
		if not c["rest"] or not c.get("is_mag", false):
			continue
		var n := c["node"] as Node3D
		var p := n.global_position
		var ground := RangeSim.BENCH_H if p.z <= 0.0 and p.z >= RangeSim.BENCH_Z and p.y >= RangeSim.BENCH_H else 0.0
		if maxf(_under(n, c["ext"]), ground) + GunModel.rest_height(n) < p.y - 0.002:
			c["rest"] = false
			c["v"] = Vector3.ZERO
			c["w"] = Vector3.ZERO
			again = true
	if again:
		_drop_unheld()

## Miejsce obok `p`, w którym przedmiot o połowach wymiarów `ext` w obrocie `b` nie wystaje poza krawędź ławy ani nie wchodzi w przegrodę:
## zostaje w całości po tej stronie, po której ma środek ciężkości.
static func _clear(p: Vector3, b: Basis, ext: Vector3) -> Vector3:
	var reach := _reach(b, ext)
	p.x = clampf(p.x, reach.x - RangeSim.LANE_W * 0.5, RangeSim.LANE_W * 0.5 - reach.x)
	p.z = _beside(_beside(p.z, 0.0, reach.z), RangeSim.BENCH_Z, reach.z)
	for dx in RangeSim.DIVIDERS:
		if p.y > RangeSim.DIVIDER_Y.x and p.y < RangeSim.DIVIDER_Y.y and p.z > RangeSim.DIVIDER_Z.x - reach.z and p.z < RangeSim.DIVIDER_Z.y + reach.z:
			p.x = _beside(p.x, dx, reach.x + 0.026)
	return p

static func _beside(at: float, edge: float, reach: float) -> float:
	return at if absf(at - edge) >= reach else edge + (reach if at > edge else -reach)

func _physics_process(delta: float) -> void:
	var settled := false
	for c in _casings:
		if c["rest"]:
			continue
		var n := c["node"] as Node3D
		var is_mag := bool(c.get("is_mag", false))
		var v: Vector3 = c["v"] + G * delta
		var p := n.global_position + v * delta
		var r: float = GunModel.rest_height(n) if is_mag else c["r"]
		var floor_y := r
		if p.z <= 0.0 and p.z >= RangeSim.BENCH_Z and absf(p.x) < RangeSim.LANE_W * 0.5 and n.global_position.y >= RangeSim.BENCH_H:
			floor_y = RangeSim.BENCH_H + r                       # blat ławy
		var stay := int(c["bounces"]) > RESTLESS
		var pile := _pile(n, Vector3(p.x, n.global_position.y, p.z), c["ext"], stay) if is_mag else p
		if is_mag:
			floor_y = maxf(floor_y, pile.y + r)                  # kładzie się na leżącym
		var hit := false
		if p.y < floor_y and v.y < 0.0:
			p.y = floor_y
			v.y = -v.y * BOUNCE
			v.x *= SLIDE
			v.z *= SLIDE
			hit = true
		var px := n.global_position.x
		for dx in RangeSim.DIVIDERS:                             # przegrody stanowisk (łuska odbija się i spada we własnym boksie)
			if (px - dx) * (p.x - dx) <= 0.0 and p.z >= RangeSim.DIVIDER_Z.x and p.z <= RangeSim.DIVIDER_Z.y and p.y >= RangeSim.DIVIDER_Y.x and p.y <= RangeSim.DIVIDER_Y.y:
				p.x = dx - signf(p.x - px) * (0.026 + r)
				v.x = -v.x * 0.35
				hit = true
		for s in [-1.0, 1.0]:                                    # ściany tunelu
			if p.x * s > RangeSim.LANE_W * 0.5 - r:
				p.x = s * (RangeSim.LANE_W * 0.5 - r)
				v.x = -v.x * 0.4
				hit = true
		if hit:
			var spd := v.length()
			c["w"] = (c["w"] as Vector3) * 0.5 + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0)) if spd >= REST_SPEED else Vector3.ZERO
			if int(c["bounces"]) < 3 and spd > 0.4:
				Audio.play_variant("shell", 3, Audio.BUS_WEAPONS, lerpf(-26.0, -12.0, clampf(spd / 3.0, 0.0, 1.0)) - (2.0 if c["big"] and not is_mag else 0.0),
					randf_range(0.52, 0.64) if is_mag else (randf_range(0.9, 1.15) * (0.75 if c["big"] else 1.0)))
			c["bounces"] = int(c["bounces"]) + 1
			var flat: float = c["ext"][int(n.get_meta("thin", Vector3.AXIS_Z))] if is_mag else r
			if spd < REST_SPEED and absf(p.y - floor_y) < 0.002 and r < flat + 0.002:
				c["rest"] = true                                 # leży: oś pozioma, losowy kierunek (magazynek — na boku, tak jak się położył)
				if is_mag:
					GunModel.settle(n, 1.0)
					floor_y += GunModel.rest_height(n) - r
				else:
					n.basis = Basis(Vector3.UP, randf() * TAU) * Basis(Vector3.FORWARD, PI * 0.5)
				if is_mag:
					pile = _pile(n, Vector3(p.x, n.global_position.y, p.z), c["ext"], stay)
					p = Vector3(pile.x, p.y, pile.z)
				n.global_position = _clear(Vector3(p.x, floor_y, p.z), n.basis, c["ext"])
				if is_mag:
					c["piled"] = _under(n, c["ext"]) > 0.0
					settled = true
				continue
		var w: Vector3 = c["w"]
		if w.length() > 0.001:
			n.basis = Basis(w.normalized(), w.length() * delta) * n.basis
		if int(c["bounces"]) > 0 and is_mag:
			GunModel.settle(n, delta)
		if int(c["bounces"]) > 0 or p.y < RangeSim.BENCH_H + r:
			p = p.lerp(_clear(Vector3(pile.x, p.y, pile.z) if is_mag else p, n.basis, c["ext"]), 1.0 - exp(-20.0 * delta))   # przy krawędzi zsuwa się na jedną stronę
		n.global_position = p
		c["v"] = v
	if settled:
		_drop_unheld()
