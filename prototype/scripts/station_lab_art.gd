extends RefCounted
## Pracownia i tokarka (STATION_CARDS_PLAN.md E4, §6 ST-05 / ST-06): tablica korkowa z łańcuchem LAB_STEPS i czerwoną nicią, akta Obiektu 86
## z zaczernieniami (słoje z preparatami stoją od LAB_CLARITY_PLAN.md P3 w świecie — station_state3d.gd), wydruk z drukarki (`PRINTOUT`, perforacja), rysunek części z tabliczką rysunkową cyrylicą, zlecenie na szpikulcu
## i szlifierka z iskrami w trakcie ostrzenia. Tylko prezentacja (workshop_ui.gd wypełnia dane).

const UiTheme := preload("res://scripts/ui_theme.gd")
const NotePalette := preload("res://scripts/note_palette.gd")
const StationKit := preload("res://scripts/station_kit.gd")

static func printout() -> Dictionary:
	return NotePalette.palette(NotePalette.Note.PRINTOUT)

## Tablica korkowa z kartkami kroków (przypięte pinezką, połączone czerwoną nicią). `steps` — [tytuł, podpis], `step` — bieżący,
## `busy` — bieżący w toku. Zrobione z ✓, bieżący w świetle lampy. Tytuł i podpis kartki w StationKit.CARD_MIN_PT (STATION_UX_PLAN.md S0;
## wcześniej 10 i 6 pt — podpis miał 3 px przy 1280 × 800).
class CorkChain extends Control:
	var steps: Array = []
	var step := 0
	var busy := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 62)
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("3b2b1a"))
		draw_rect(Rect2(Vector2.ZERO, size), Color("1e150b"), false, 3.0)
		var n := steps.size()
		if n == 0:
			return
		var w := (size.x - 16.0) / float(n)
		var cw := w - 6.0
		var pins: Array = []
		for i in n:
			var cx := 8.0 + w * (i + 0.5)
			pins.append(Vector2(cx, 12.0))
		for i in n - 1:                                       # czerwona nić od pinezki do pinezki
			draw_line(pins[i], pins[i + 1], Color("8a1d18"), 1.5, true)
		var font := UiTheme.heading_font()
		var mono := UiTheme.mono_font()
		var pal := NotePalette.palette(NotePalette.Note.DOSSIER)
		for i in n:
			var c: Vector2 = pins[i]
			var rot := deg_to_rad([-2.0, 1.5, -1.0, 2.0, -1.5][i % 5])
			draw_set_transform(c + Vector2(0, 22.0), rot, Vector2.ONE)
			var r := Rect2(-cw * 0.5, -16.0, cw, 34.0)
			if i == step:
				draw_texture_rect(UiTheme.lamp_pool(), r.grow(14.0), false)
			draw_rect(r, (pal["bg"] as Color).lightened(0.06) if i == step else (pal["bg"] as Color).darkened(0.12 if i > step else 0.0))
			# LAB_CLARITY_PLAN.md P7: ptaszek osobno w rogu kartki — doklejony do nazwy był ucinany przy dłuższych słowach (SCHEMAT, TOKARKA)
			var t := String(steps[i][0]) + ("…" if busy and i == step else "")
			draw_string(font, Vector2(r.position.x, -1.0), t, HORIZONTAL_ALIGNMENT_CENTER, cw, StationKit.CARD_MIN_PT, pal["ink"])
			if i < step:
				var k := Vector2(r.end.x - 9.0, r.position.y + 6.0)
				draw_polyline(PackedVector2Array([k + Vector2(-4, 0), k + Vector2(-1, 3), k + Vector2(4, -4)]), UiTheme.INK_GAIN, 1.8, true)
			draw_string(mono, Vector2(r.position.x, 13.0), String(steps[i][1]), HORIZONTAL_ALIGNMENT_CENTER, cw, StationKit.CARD_MIN_PT, pal["dim"])
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			draw_circle(c, 4.0, Color("b3261e"))
			draw_circle(c + Vector2(-1, -1), 1.4, Color(1, 1, 1, 0.4))

## Linia akt z zaczernieniami: tekst, w którym „█” oznacza zaczernione słowo (prostokąt tuszu zamiast liter).
class Redacted extends Control:
	var text := ""
	var color := Color.BLACK
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 16)                   # linia fontu StationKit.CARD_MIN_PT (S0)
	func _draw() -> void:
		var font := UiTheme.whisper_font()
		var fs := StationKit.CARD_MIN_PT
		var x := 0.0
		for part in text.split("█"):
			draw_string(font, Vector2(x, 12.0), part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
			x += font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			if part != text.split("█")[-1] or text.ends_with("█"):
				draw_rect(Rect2(x + 2.0, 1.0, 46.0, 13.0), Color(0.03, 0.02, 0.02, 0.92))
				x += 50.0

## Wydruk z drukarki (`PRINTOUT`): ciemnozielony papier z perforacją po bokach. Styl panelu + nakładka z dziurkami.
static func printout_box() -> StyleBoxFlat:
	var p: Dictionary = NotePalette.palette(NotePalette.Note.PRINTOUT)
	var b := StyleBoxFlat.new()
	b.bg_color = p["bg"]
	b.border_color = p["edge"]
	b.set_border_width_all(1)
	b.content_margin_left = 18
	b.content_margin_right = 18
	b.content_margin_top = 8
	b.content_margin_bottom = 8
	return b

class Perforation extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		# nakładka leży w polu treści panelu — dziurki rysujemy na marginesach (content_margin 18 px po bokach)
		var y := 4.0
		while y < size.y:
			draw_circle(Vector2(-11.0, y), 2.4, Color(0, 0, 0, 0.7))
			draw_circle(Vector2(size.x + 11.0, y), 2.4, Color(0, 0, 0, 0.7))
			y += 14.0
		draw_line(Vector2(-5.0, -8.0), Vector2(-5.0, size.y + 8.0), Color(1, 1, 1, 0.05), 1.0)
		draw_line(Vector2(size.x + 5.0, -8.0), Vector2(size.x + 5.0, size.y + 8.0), Color(1, 1, 1, 0.05), 1.0)

## Rysunek części dla tokarki (wydruk z pracowni): jeden szablon dla wszystkich części — obrys wg gniazda (soczewka, ogniwo, cewka,
## reszta — korpus z otworami), linia osiowa, wymiary i tabliczka rysunkowa (laboratorium Obiektu 86 — cyrylica).
class Blueprint extends Control:
	const TB := Vector2(214, 59)                         ## tabliczka rysunkowa: trzy wiersze fontu StationKit.CARD_MIN_PT (S0)
	var slot := ""
	var title := ""
	var line2 := ""
	var dims := Vector2(42, 18)
	var has_schematic := true
	## Tusz na karcie zlecenia tokarki (LATHE_CLARITY_PLAN.md D3): bez arkusza wydruku i perforacji, niższy; rysunek na lewo od tabliczki
	## rysunkowej (L9 — tytuł części nachodził na liczbę wymiaru). Bez schematu — sam blady zarys części, bez wymiarów; od S3.3 (STATION_UX_PLAN.md)
	## karta tokarki chowa wtedy cały rysunek (lab_view.gd `_dress_lab_lathe`), a brak schematu mówi wiersz części.
	var paper := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 206)
	func set_paper(on: bool) -> void:
		if paper == on:
			return
		paper = on
		custom_minimum_size.y = 104.0 if on else 206.0
		queue_redraw()
	func _draw() -> void:
		var p: Dictionary = NotePalette.palette(NotePalette.Note.PRINTOUT)
		var ink: Color = UiTheme.INK if paper else p["ink"]
		var dim: Color = UiTheme.INK_MUTED if paper else p["dim"]
		var mono := UiTheme.mono_font()
		var frame := Rect2(Vector2(2, 4), size - Vector2(4, 8))
		if not paper:
			draw_rect(Rect2(Vector2.ZERO, size), p["bg"])                    # własny arkusz wydruku (zielony na ciemnym), z perforacją
			draw_rect(Rect2(Vector2.ZERO, size), p["edge"], false, 1.0)
			var hy := 8.0
			while hy < size.y - 4.0:
				draw_circle(Vector2(6.0, hy), 2.2, Color(0, 0, 0, 0.7))
				draw_circle(Vector2(size.x - 6.0, hy), 2.2, Color(0, 0, 0, 0.7))
				hy += 14.0
			frame = Rect2(Vector2(16, 6), size - Vector2(32, 12))
		_dotted_rect(frame, Color(dim, 0.8))
		if not has_schematic and not paper:
			draw_string(mono, Vector2(frame.position.x, frame.get_center().y), tr("NO SCHEMATIC — RESEARCH IT AT THE LAB"), HORIZONTAL_ALIGNMENT_CENTER, frame.size.x, StationKit.CARD_MIN_PT, dim)
			return
		var tb := Rect2(frame.end - Vector2(TB.x + 4.0, TB.y + 4.0), TB)
		# rysunek: na papierze w polu na lewo od tabliczki (L9), na wydruku jak dawniej
		var area := Rect2(frame.position, Vector2(tb.position.x - frame.position.x - 8.0, frame.size.y)) if paper else frame
		var c := Vector2(area.position.x + area.size.x * (0.34 if paper else 0.3), area.position.y + area.size.y * 0.4)
		var hh := area.size.y * (0.25 if paper else 0.27)
		var hw := hh * dims.y / maxf(1.0, dims.x)
		if not has_schematic:
			ink = Color(dim, 0.45)                                     # bez schematu: blady zarys, bez wymiarów
		_dash_line(Vector2(c.x - hw * 3.0, c.y), Vector2(c.x + hw * 3.0, c.y), Color(dim, 0.8))          # linia osiowa
		_dash_line(Vector2(c.x, c.y - hh * 1.2), Vector2(c.x, c.y + hh * 1.2), Color(dim, 0.5))
		match slot:
			"muzzle":                                          # soczewka: łuki z obu stron
				_outline(_lens(c, hw, hh), ink)
			"feed":                                            # ogniwo (zasilanie): walec z biegunem
				_outline(PackedVector2Array([c + Vector2(-hw, -hh), c + Vector2(hw, -hh), c + Vector2(hw, hh), c + Vector2(-hw, hh), c + Vector2(-hw, -hh)]), ink)
				_outline(PackedVector2Array([c + Vector2(-hw * 0.4, -hh), c + Vector2(-hw * 0.4, -hh - 6), c + Vector2(hw * 0.4, -hh - 6), c + Vector2(hw * 0.4, -hh)]), ink)
			"action":                                          # cewka (mechanizm): zwoje na rdzeniu
				_outline(PackedVector2Array([c + Vector2(-hw * 0.35, -hh), c + Vector2(hw * 0.35, -hh), c + Vector2(hw * 0.35, hh), c + Vector2(-hw * 0.35, hh), c + Vector2(-hw * 0.35, -hh)]), ink)
				for i in 7:
					var y := c.y - hh * 0.8 + i * hh * 0.27
					draw_line(Vector2(c.x - hw, y), Vector2(c.x + hw, y + hh * 0.12), ink, 1.2, true)
			_:
				_outline(PackedVector2Array([c + Vector2(-hw, -hh), c + Vector2(hw, -hh), c + Vector2(hw, hh), c + Vector2(-hw, hh), c + Vector2(-hw, -hh)]), ink)
				draw_arc(c, hw * 0.3, 0, TAU, 16, ink, 1.0, true)
		if not has_schematic:
			_title_block(tb, Color(dim, 0.6), dim, mono)
			return
		# wymiary: średnica / wysokość po prawej, szerokość pod spodem
		var xr := c.x + hw + 26.0
		draw_line(Vector2(xr, c.y - hh), Vector2(xr, c.y + hh), ink, 1.0)
		draw_line(Vector2(c.x + hw + 4.0, c.y - hh), Vector2(xr + 4.0, c.y - hh), Color(ink, 0.6), 1.0)
		draw_line(Vector2(c.x + hw + 4.0, c.y + hh), Vector2(xr + 4.0, c.y + hh), Color(ink, 0.6), 1.0)
		draw_string(mono, Vector2(xr + 6.0, c.y + 4.0), "Ø %d h8" % int(dims.x), HORIZONTAL_ALIGNMENT_LEFT, -1, StationKit.CARD_MIN_PT, ink)
		var yb := c.y + hh + 14.0
		draw_line(Vector2(c.x - hw, yb), Vector2(c.x + hw, yb), ink, 1.0)
		draw_string(mono, Vector2(c.x - 30.0, yb + 13.0), "%d" % int(dims.y), HORIZONTAL_ALIGNMENT_CENTER, 60.0, StationKit.CARD_MIN_PT, ink)
		_title_block(tb, ink, dim, mono)
	## Tabliczka rysunkowa (prawy dolny róg): nazwa części, broń i gniazdo, pracownia i arkusz. Trzy wiersze po 19–20 j. pod font
	## StationKit.CARD_MIN_PT (S0; wcześniej wiersze 2–3 miały 7 pt).
	func _title_block(tb: Rect2, ink: Color, dim: Color, mono: Font) -> void:
		var fs := StationKit.CARD_MIN_PT
		_dotted_rect(tb, ink)
		draw_line(Vector2(tb.position.x, tb.position.y + 20), Vector2(tb.end.x, tb.position.y + 20), Color(ink, 0.6), 1.0)
		draw_line(Vector2(tb.position.x, tb.position.y + 39), Vector2(tb.end.x, tb.position.y + 39), Color(ink, 0.6), 1.0)
		draw_line(Vector2(tb.position.x + 138, tb.position.y + 39), Vector2(tb.position.x + 138, tb.end.y), Color(ink, 0.6), 1.0)
		draw_string(UiTheme.heading_font(), Vector2(tb.position.x + 5, tb.position.y + 15), title, HORIZONTAL_ALIGNMENT_LEFT, tb.size.x - 10, fs, ink)
		draw_string(mono, Vector2(tb.position.x + 5, tb.position.y + 34), line2, HORIZONTAL_ALIGNMENT_LEFT, tb.size.x - 10, fs, dim)
		draw_string(mono, Vector2(tb.position.x + 5, tb.position.y + 54), "ЛАБ. 3 · ОБЪЕКТ 86", HORIZONTAL_ALIGNMENT_LEFT, 130, fs, ink)
		draw_string(mono, Vector2(tb.position.x + 143, tb.position.y + 54), "ЛИСТ 1/1", HORIZONTAL_ALIGNMENT_LEFT, tb.size.x - 146, fs, ink)
	func _lens(c: Vector2, hw: float, hh: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 13:
			var y := lerpf(-hh, hh, i / 12.0)
			pts.append(c + Vector2(-hw * 0.6 - hw * 0.4 * (1.0 - pow(y / hh, 2.0)), y))
		for i in 13:
			var y := lerpf(hh, -hh, i / 12.0)
			pts.append(c + Vector2(hw * 0.6 + hw * 0.4 * (1.0 - pow(y / hh, 2.0)), y))
		pts.append(pts[0])
		return pts
	func _outline(pts: PackedVector2Array, col: Color) -> void:
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var n := maxi(1, int(a.distance_to(b) / 3.0))
			for k in n:
				draw_circle(a.lerp(b, float(k) / n), 0.9, col)          # matrycowa drukarka: obrys z kropek
	func _dash_line(a: Vector2, b: Vector2, col: Color) -> void:
		var n := maxi(1, int(a.distance_to(b) / 9.0))
		for k in n:
			if k % 2 == 0:
				draw_line(a.lerp(b, float(k) / n), a.lerp(b, float(k + 1) / n), col, 1.0)
	func _dotted_rect(r: Rect2, col: Color) -> void:
		_outline(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]), col)
