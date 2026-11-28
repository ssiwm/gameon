extends RefCounted
## Wspólne klocki kart w stylu raportu po akcji (RESULTS_PLAN.md §15, NOTIFY_ICONS_PLAN.md §3.3): karta z ciemnego papieru z fakturą
## i mosiężną górną krawędzią, moneta złomu i pieczątka. Używają ich raport (`result_screen.gd`) i komunikaty HUD-u (`message_view.gd`),
## więc oba wyglądają jak z tej samej deski.

const UiTheme := preload("res://scripts/ui_theme.gd")

const BRASS := Color(0.54, 0.42, 0.20)         ## górna krawędź kart: mosiądz deski HUD-u (§15 pomysł 7)
const CARD_BG := Color("0e0f0d")

## Karta: ciemny papier z lekką fakturą i mosiężną górną krawędzią (materiał deski HUD-u i stanowisk kryjówki).
class Card extends PanelContainer:
	static var _grain: NoiseTexture2D
	var edge: Color = BRASS
	func _init(bg: Color, line: Color, pad: float) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.border_color = line
		sb.set_border_width_all(1)
		sb.set_content_margin_all(pad)
		add_theme_stylebox_override("panel", sb)
	## Ramka i marginesy wewnętrzne po utworzeniu (komunikaty zmieniają kolor ramki wg stylu).
	func restyle(bg: Color, line: Color, pad_l: float, pad_t: float, pad_r: float, pad_b: float) -> void:
		var sb := get_theme_stylebox("panel") as StyleBoxFlat
		if sb == null:
			return
		sb.bg_color = bg
		sb.border_color = line
		sb.content_margin_left = pad_l
		sb.content_margin_top = pad_t
		sb.content_margin_right = pad_r
		sb.content_margin_bottom = pad_b
	func _ready() -> void:
		if _grain == null:
			var nz := FastNoiseLite.new()
			nz.noise_type = FastNoiseLite.TYPE_VALUE
			nz.frequency = 0.45
			nz.fractal_octaves = 2
			_grain = NoiseTexture2D.new()
			_grain.width = 96
			_grain.height = 96
			_grain.seamless = true
			_grain.noise = nz
		if not _grain.changed.is_connected(queue_redraw):
			_grain.changed.connect(queue_redraw)
	func _draw() -> void:
		if _grain != null:
			draw_texture_rect(_grain, Rect2(Vector2.ZERO, size), true, Color(1.0, 0.94, 0.8, 0.05))
		if edge.a > 0.0:
			draw_line(Vector2(0, 0.5), Vector2(size.x, 0.5), edge, 1.0)

## Moneta złomu (zamiast słowa „złomu” przy nagrodzie).
class Coin extends Control:
	var dim := false
	func _init(s: float, is_dim := false) -> void:
		dim = is_dim
		custom_minimum_size = Vector2(s, s)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5
		var a := 0.45 if dim else 1.0
		draw_circle(c, r, Color(0.5, 0.36, 0.1, a))
		draw_circle(c, r * 0.8, Color(0.95, 0.78, 0.32, a))
		draw_arc(c, r * 0.52, 0.0, TAU, 20, Color(0.5, 0.36, 0.1, a), 0.8, true)

## Pieczątka (STRACONE, ZNISZCZONA…): nagłówek w ramce koloru `col` z bladym tłem; `why` — dopisek obok.
static func stamp(text: String, col: Color, fsize: int, border: int, why := "") -> Control:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col, 0.06)
	sb.border_color = Color(col, 0.9)
	sb.set_border_width_all(border)
	sb.content_margin_left = 4
	sb.content_margin_right = 4
	sb.content_margin_top = 0
	sb.content_margin_bottom = 0
	pc.add_theme_stylebox_override("panel", sb)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	hb.add_child(UiTheme.heading(text, fsize, col))
	if why != "":
		var w := UiTheme.label(why, fsize, Color(col, 0.85))
		w.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(w)
	pc.add_child(hb)
	return pc
