extends CanvasLayer
## Obraz w klimacie horroru (tylko grafika HD): gradacja kolorów (chłodne cienie, ciepłe światła), winieta i aberracja chromatyczna na brzegach kadru — rosną z poziomem Uwagi
## (NoiseMgr.level) — oraz ostrzeżenie o stanie lokalnego gracza: przy niskim życiu obraz traci kolor, rogi czerwienieją i pulsują w rytmie tętna.
## Warstwa leży nad światem, pod HUD-em (UI), więc interfejs zostaje ostry. Jedno przejście shadera po całym ekranie; wyłącza je `--nofx`.

const PipeWarm := preload("res://scripts/pipe_warm.gd")

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float vignette = 0.4;
uniform float aberration = 0.001;
uniform float desat = 0.0;
uniform float hurt_pulse = 0.0;
uniform float bloom = 0.0;
uniform vec3 shadow_tint = vec3(0.88, 1.0, 1.16);     // gradacja per lokacja (ATMOSPHERE_PLAN.md F5): barwa cieni i świateł,
uniform vec3 light_tint = vec3(1.12, 1.0, 0.86);      // nasycenie i kontrast względem ciemnego środka (0,2)
uniform float sat = 1.0;
uniform float contrast = 1.0;
uniform float aspect = 1.78;
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float d = length(c * vec2(aspect, 1.0));
	vec2 dir = c * d;
	float ab = aberration * 2.0;
	vec3 col;
	col.r = texture(screen_tex, uv + dir * ab).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv - dir * ab).b;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	// gradacja: cienie chłodne (sine), światła ciepłe — kontrast „bezpieczne światło, wrogi mrok"
	col *= mix(shadow_tint, light_tint, smoothstep(0.04, 0.42, lum));
	lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(lum), col, sat);
	col = max((col - vec3(0.2)) * contrast + vec3(0.2), vec3(0.0));
	col = mix(col, vec3(lum), desat);
	if (bloom > 0.0) {
		// poświata jasnych źródeł (lampy, flary, latarka): rozmyte poziomy mip ekranu ponad progiem, ciepły odcień
		vec3 bl = textureLod(screen_tex, uv, 3.0).rgb * 0.40 + textureLod(screen_tex, uv, 4.5).rgb * 0.35 + textureLod(screen_tex, uv, 6.0).rgb * 0.25;
		col += max(bl - vec3(0.16), vec3(0.0)) * bloom * vec3(1.0, 0.86, 0.66);
	}
	float v = smoothstep(0.32, 0.98, d);
	col *= 1.0 - v * vignette;
	col += vec3(0.55, 0.02, 0.03) * hurt_pulse * v;
	COLOR = vec4(col, 1.0);
}
"""

## Presety gradacji per mapa: [cienie, światła, nasycenie, kontrast]. Domyślny = dotychczasowa gradacja (chłodne cienie, ciepłe światła).
const GRADE_DEFAULT := [Vector3(0.88, 1.0, 1.16), Vector3(1.12, 1.0, 0.86), 1.0, 1.0]
const GRADES := {
	"z1_hub": [Vector3(0.92, 1.0, 1.08), Vector3(1.18, 1.0, 0.78), 1.06, 1.08],   # kryjówka: ciepły bursztyn lamp, mocniejszy kontrast
	"z1_m3": [Vector3(1.0, 0.92, 1.05), Vector3(1.10, 0.98, 0.88), 1.12, 1.04],     # gniazda: organiczne, cieplej i bardziej nasycone
	"z1_b1": [Vector3(0.82, 1.0, 1.12), Vector3(0.98, 1.02, 1.0), 0.88, 1.0],        # Pijawka: zimniej, mniej nasycone
}
## Broń rozłożona na części (strip_view.gd): prawie bez barwy, żeby stal była szara, a nie mosiężna
const GRADE_WORK := [Vector3(0.96, 1.0, 1.05), Vector3(1.03, 1.0, 0.95), 1.0, 1.05]
const WORK_BLOOM := 0.2              ## ile poświaty ekranu zostaje przy rozłożonej broni (jasne krawędzie drobnych części bez aureoli)
const BASE_VIGNETTE := 0.42
const BLOOM := 0.9                   ## siła poświaty jasnych źródeł (× mnożnik jakości z Settings.post_mult)
const BASE_ABERRATION := 0.0007

static var work := 0.0               ## 0..1: kadr rozłożonej broni (ustawia view3d.gd co klatkę)

var _mat: ShaderMaterial
var _rect: ColorRect
var _attn := 0.0                     ## wygładzona Uwaga 0..1
var _hurt := 0.0                     ## wygładzony stan zdrowia lokalnego gracza 0..1
var _t := 0.0
var _grade := [Vector3(0.88, 1.0, 1.16), Vector3(1.12, 1.0, 0.86), 1.0, 1.0]   ## bieżąca gradacja (płynnie dąży do presetu mapy)
var _grade_map := ""
var _grade_check := 0.0
var _dev_noise := -1.0               ## dev: --shotnoise=N (jak w hud.gd) — zrzuty przy zadanym poziomie hałasu

func _ready() -> void:
	layer = 1
	var sh := PipeWarm.shader(SHADER)
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shotnoise="):
			_dev_noise = float(a.substr("--shotnoise=".length()))

## Lokalny człowiek (autorytet tego peera) — jego stan steruje ostrzeżeniem o zdrowiu.
func _local_player() -> Node:
	for p in get_tree().get_nodes_in_group("players"):
		if not p.is_bot and p.is_multiplayer_authority() and not p.is_queued_for_deletion():
			return p
	return null

func _process(delta: float) -> void:
	_t += delta
	var lvl := _dev_noise if _dev_noise >= 0.0 else NoiseMgr.level
	var attn_target := clampf(lvl / 100.0, 0.0, 1.0) if not NoiseMgr.safe_zone else 0.0
	_attn = lerpf(_attn, attn_target, minf(1.0, delta * 1.5))
	var hurt_target := 0.0
	var p := _local_player()
	if p != null:
		var mx: int = p.max_hp()
		if p.dead:
			hurt_target = 1.0
		elif p.hp <= 1:
			hurt_target = 1.0
		elif p.hp == 2 and mx >= 3:
			hurt_target = 0.3
	_hurt = lerpf(_hurt, hurt_target, minf(1.0, delta * 2.0))
	# puls: podwójne uderzenie (≈70 uderzeń/min), ostrzejsze przy 1 HP
	var ph := fposmod(_t * 1.15, 1.0)
	var beat := pow(maxf(0.0, sin(ph * PI * 2.0 * 1.0)), 6.0) * 0.8 + pow(maxf(0.0, sin((ph - 0.18) * PI * 2.0)), 8.0) * 0.5
	var size := get_viewport().get_visible_rect().size
	# jakość (aberracja) i „Reduce Effects" (bez aberracji i pulsu tętna) — ustawienia gracza
	var post: float = Settings.post_mult()
	var calm: float = Settings.fx_mult()
	# ucieczka o włos przed Stalkerem (Feel.close_call, FUN_PLAN.md P0.1): kadr zwęża się i traci kolor na ułamek sekundy
	var cc: float = pow(Feel.close_call, 1.6) * calm
	_mat.set_shader_parameter("vignette", BASE_VIGNETTE + _attn * 0.28 + _hurt * 0.2 + cc * 0.45)
	_mat.set_shader_parameter("aberration", (BASE_ABERRATION + _attn * 0.0025 + _hurt * 0.0022 + cc * 0.004) * post * (1.0 - work))
	_mat.set_shader_parameter("desat", maxf(_hurt * 0.55, cc * 0.5))
	_mat.set_shader_parameter("bloom", BLOOM * post * lerpf(1.0, WORK_BLOOM, work))
	_update_grade(delta)
	_mat.set_shader_parameter("hurt_pulse", _hurt * (0.18 + 0.38 * beat * calm))
	_mat.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))

## Gradacja per mapa: preset z GRADES (po `map_id` poziomu), płynne przejście przy zmianie mapy.
func _update_grade(delta: float) -> void:
	_grade_check -= delta
	if _grade_check <= 0.0:
		_grade_check = 0.5
		var lvl := get_tree().get_first_node_in_group("level")
		_grade_map = String(lvl.get("map_id")) if lvl != null and lvl.get("map_id") != null else ""
	var tgt: Array = GRADES.get(_grade_map, GRADE_DEFAULT)
	var k := minf(1.0, delta * 2.0)
	_grade[0] = (_grade[0] as Vector3).lerp(tgt[0], k)
	_grade[1] = (_grade[1] as Vector3).lerp(tgt[1], k)
	_grade[2] = lerpf(float(_grade[2]), float(tgt[2]), k)
	_grade[3] = lerpf(float(_grade[3]), float(tgt[3]), k)
	_mat.set_shader_parameter("shadow_tint", (_grade[0] as Vector3).lerp(GRADE_WORK[0], work))
	_mat.set_shader_parameter("light_tint", (_grade[1] as Vector3).lerp(GRADE_WORK[1], work))
	_mat.set_shader_parameter("sat", lerpf(float(_grade[2]), float(GRADE_WORK[2]), work))
	_mat.set_shader_parameter("contrast", lerpf(float(_grade[3]), float(GRADE_WORK[3]), work))
