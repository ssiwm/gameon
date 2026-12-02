extends RefCounted
## Szafka osobista (STATION_CARDS_PLAN.md E3, §6 ST-07) i kartka odręczna: drzwi szafki z naszywkami perków, paskami rzepu na sloty, zdjęciem i książeczką wojskową z pieczątkami
## poziomów. Tylko prezentacja (workshop_ui.gd wypełnia dane).

const UiTheme := preload("res://scripts/ui_theme.gd")
const NotePalette := preload("res://scripts/note_palette.gd")
const StationKit := preload("res://scripts/station_kit.gd")

## Kartka odręczna (`SCRAWL`) przypięta taśmą: tło z palety nocnej, plamy oleju, pasek taśmy u góry.
class Scrawl extends PanelContainer:
	var stains := true
	func _init() -> void:
		var pal: Dictionary = NotePalette.palette(NotePalette.Note.SCRAWL)
		var b := StyleBoxFlat.new()
		b.bg_color = pal["bg"]
		b.border_color = pal["edge"]
		b.set_border_width_all(1)
		b.content_margin_left = 10
		b.content_margin_right = 10
		b.content_margin_top = 14
		b.content_margin_bottom = 8
		add_theme_stylebox_override("panel", b)
		rotation_degrees = -1.2
	func _draw() -> void:
		var pal: Dictionary = NotePalette.palette(NotePalette.Note.SCRAWL)
		if stains:
			draw_circle(Vector2(size.x * 0.82, size.y * 0.72), 9.0, Color(pal["bg2"], 0.9))
			draw_circle(Vector2(size.x * 0.86, size.y * 0.66), 4.0, Color(pal["bg2"], 0.9))
			draw_arc(Vector2(size.x * 0.18, size.y * 0.85), 11.0, 0.3, 4.6, 16, Color(pal["deco"], 0.5), 1.5)
		draw_rect(Rect2(size.x * 0.5 - 22.0, -5.0, 44.0, 11.0), Color(0.55, 0.53, 0.47, 0.75))     # taśma

## Drzwi szafki osobistej (ST-07): blacha w zieleni munduru, szczeliny wentylacyjne u góry, zawias z boku.
static func locker_door() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = Color("262b20")
	b.border_color = Color("13160f")
	b.set_border_width_all(2)
	b.set_corner_radius_all(2)
	b.content_margin_left = 10
	b.content_margin_right = 10
	b.content_margin_top = 18
	b.content_margin_bottom = 10
	return b

## Szczeliny wentylacyjne na drzwiach (nakładka pod treścią drzwi).
class Vents extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		for i in 6:
			var x := size.x * 0.5 - 45.0 + i * 16.0
			draw_rect(Rect2(x, 5.0, 11.0, 3.0), Color(0, 0, 0, 0.55))
			draw_rect(Rect2(x, 8.0, 11.0, 1.0), Color(1, 1, 1, 0.05))

## Naszywka perka: tkanina z obszyciem (przerywany ścieg wewnątrz krawędzi). Rysowana pod miniaturą i napisami kafla.
static func patch_box(base: Color, lit: bool) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = base.darkened(0.72).lerp(Color("2a2d22"), 0.5).lightened(0.08 if lit else 0.0)
	b.border_color = UiTheme.LAMP_LINE if lit else Color("15170f")
	b.set_border_width_all(2)
	b.set_corner_radius_all(5)
	return b

## Ścieg naszywki i folia zablokowanego perka (nakładki kafla perka).
class Stitch extends Control:
	var color := Color(1, 1, 1, 0.25)
	var foil := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := Rect2(Vector2(4, 4), size - Vector2(8, 8))
		var dash := 4.0
		var x := r.position.x
		while x < r.end.x:
			draw_line(Vector2(x, r.position.y), Vector2(minf(x + dash, r.end.x), r.position.y), color, 1.0)
			draw_line(Vector2(x, r.end.y), Vector2(minf(x + dash, r.end.x), r.end.y), color, 1.0)
			x += dash * 2.0
		var y := r.position.y
		while y < r.end.y:
			draw_line(Vector2(r.position.x, y), Vector2(r.position.x, minf(y + dash, r.end.y)), color, 1.0)
			draw_line(Vector2(r.end.x, y), Vector2(r.end.x, minf(y + dash, r.end.y)), color, 1.0)
			y += dash * 2.0
		if foil:                                            # zablokowany: w folii — chłodny połysk po skosie
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.7, 0.8, 0.9, 0.1))
			draw_colored_polygon(PackedVector2Array([Vector2(size.x * 0.2, 0), Vector2(size.x * 0.38, 0), Vector2(size.x * 0.18, size.y), Vector2(0, size.y)]), Color(1, 1, 1, 0.08))

## Pasek rzepu pod slot perka: szara taśma z drobnym wzorem haczyków (nakładka pod treścią slotu).
class Velcro extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("2c2d28"))
		var y := 3.0
		while y < size.y - 2.0:
			var x := 3.0 + fmod(y, 6.0)
			while x < size.x - 2.0:
				draw_rect(Rect2(x, y, 1.0, 1.0), Color(1, 1, 1, 0.07))
				x += 4.0
			y += 3.0

## Pieczątki poziomów w książeczce wojskowej: kółko z numerem fioletowym tuszem za każdy osiągnięty poziom (do `top`).
class LevelStamps extends Control:
	var level := 1
	var top := 10
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 22)
	func _draw() -> void:
		var font := UiTheme.heading_font()
		for i in top:
			var c := Vector2(10.0 + i * 21.0, 11.0)
			if c.x > size.x - 8.0:
				break
			if i < level:
				var ink := Color(StationKit.STAMP_INK, 0.85)
				draw_arc(c, 8.5, 0, TAU, 20, ink, 1.6, true)
				draw_string(font, c + Vector2(-8.5, 4.0), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 17.0, 10, ink)
			else:
				draw_arc(c, 8.5, 0, TAU, 20, Color(0, 0, 0, 0.18), 1.0, true)
