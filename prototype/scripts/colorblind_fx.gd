extends CanvasLayer
## Filtr „Color vision” (protanopia / deuteranopia / tritanopia): jedno przejście shadera nad światem i interfejsem. OFF chowa prostokąt, więc nic
## nie kosztuje.
##
## Osobna macierz na tryb, dobrana do kolorów gry (`tools/colorblind_fit.py`, pary w `tools/colorblind_pairs.gd`, strażnik `tools/test_colorblind.gd`):
## przesuwa to, czego oko nie rozróżnia, w kanał, który widzi, a jasność kadru zostawia. Wcześniej wszystkie tryby miały jedną podręcznikową korekcję
## i psuła ona ok. połowy par, w tritanopii wszystkie (deuteranopia: lampa ON AIR „część / wszyscy gotowi” z ΔE 27 na 7). Mnożymy w świetle liniowym:
## w liczbach sRGB najgorsza para wychodzi przy tych samych granicach gorzej w deuteranopii (o 4,6 ΔE) i tritanopii (o 3,0), lepiej tylko w protanopii
## (o 2,0), a jasność kadru przestaje być zwykłą sumą.

const PipeWarm := preload("res://scripts/pipe_warm.gd")

## Wiersze macierzy [czerwony, zielony, niebieski] na tryb z `Settings.COLORBLIND_NAMES`. Każdy sumuje się do 1, więc biel, szarość i czerń
## zostają bez zmian.
const ROWS := {
	"PROTANOPIA": [Vector3(1.016, 0.105, -0.121), Vector3(-0.013, 1.052, -0.039), Vector3(0.011, -0.084, 1.073)],
	"DEUTERANOPIA": [Vector3(1.017, 0.227, -0.244), Vector3(-0.024, 1.047, -0.023), Vector3(-0.091, -0.002, 1.093)],
	"TRITANOPIA": [Vector3(1.092, 0.144, -0.236), Vector3(-0.037, 1.005, 0.032), Vector3(-0.151, 0.105, 1.046)],
}

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform vec3 row_r = vec3(1.0, 0.0, 0.0);
uniform vec3 row_g = vec3(0.0, 1.0, 0.0);
uniform vec3 row_b = vec3(0.0, 0.0, 1.0);
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	c = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThanEqual(c, vec3(0.04045)));
	c = clamp(vec3(dot(row_r, c), dot(row_g, c), dot(row_b, c)), 0.0, 1.0);
	COLOR = vec4(mix(1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, c * 12.92, lessThanEqual(c, vec3(0.0031308))), 1.0);
}
"""

var _rect: ColorRect
var _mat: ShaderMaterial

func _ready() -> void:
	layer = 100
	_mat = ShaderMaterial.new()
	_mat.shader = PipeWarm.shader(SHADER)
	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	add_child(_rect)
	Settings.changed.connect(_apply)
	_apply()

func _apply() -> void:
	var m: int = Settings.colorblind_idx
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--colorblind="):
			m = clampi(int(a.substr("--colorblind=".length())), 0, 3)          # dev: podgląd filtra do zrzutu (1 prot, 2 deut, 3 trit)
	_rect.visible = m > 0
	if m > 0:
		var rows: Array = ROWS[Settings.COLORBLIND_NAMES[m]]
		for i in 3:
			_mat.set_shader_parameter(["row_r", "row_g", "row_b"][i], rows[i])
