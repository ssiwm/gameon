extends RefCounted
## Prasa i stół pirotechniczny (STATION_CARDS_PLAN.md E2, §6 ST-03 / ST-04): oznaczenia kolorem na nabojach i pudełkach oraz schemat wybuchu
## w skali z sylwetką kolegi. Tylko prezentacja (supply_view.gd wypełnia dane, station_state3d.gd maluje paski na modelach).

const UiTheme := preload("res://scripts/ui_theme.gd")
const Throwables := preload("res://scripts/throwables.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const PX_PER_M := 16.0                       ## jak w kodeksie: 1 m projektowy = 16 px świata

## Pasek na pudełku jak oznaczenie czubka pocisku: [kolor pudełka, kolor 1, kolor 2]. Radzieckie oznaczenia: poddźwiękowy — czarny z zielonym,
## przeciwpancerno-zapalający — czarny z czerwonym; śrut — kolor łuski.
const TIPS := {
	"ammo_us": [Color("3f4229"), Color("121210"), Color("3f8f4a")],
	"ammo_bz": [Color("3f4229"), Color("121210"), Color("b3322a")],
	"ammo_hot762": [Color("3f4229"), Color("c98a2a"), Color("c98a2a")],
	"ammo_slug": [Color("6a2a20"), Color("d8d0b8"), Color("d8d0b8")],
	"ammo_inc": [Color("4c241c"), Color("c86a2a"), Color("c86a2a")],
	"ammo_rub": [Color("23383a"), Color("5fa3a0"), Color("5fa3a0")],
	"ammo_mag12": [Color("4a2420"), Color("8c8a84"), Color("8c8a84")],
	# PYRO_CLARITY_PLAN.md D7: pasek na głowicy naboju 40 mm (jak oznaczenia NATO: śrut — czarny, flara — biały, dym — jasnozielony)
	"ammo_40buck": [Color("3f4229"), Color("161614"), Color("161614")],
	"ammo_40illum": [Color("3f4229"), Color("e4dfcf"), Color("e4dfcf")],
	"ammo_40smoke": [Color("3f4229"), Color("8fb86a"), Color("8fb86a")],
}

## Schemat działania przedmiotu w skali (1 m = `px_m`): wybuch — półkole promienia, mina — stożek, fosfor — pole ognia, dym — chmura;
## sylwetka kolegi stoi w środku zasięgu (rani albo nie, z danych) i druga poza nim — granat rani drużynę, więc widać, gdzie stać.
class BlastDiagram extends Control:
	var kind := "frag"
	var lines: Array = []                    ## podpisy: [tekst nad zasięgiem, podpis kolegi w środku, podpis kolegi poza]
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 82)                  # podpisy w StationKit.CARD_MIN_PT (S0): 16 j. u góry i pod ziemią
	func _figure(x: float, ground: float, col: Color) -> void:
		draw_circle(Vector2(x, ground - 19.0), 3.0, col)
		draw_line(Vector2(x, ground - 16.0), Vector2(x, ground - 6.0), col, 3.0)
		draw_line(Vector2(x, ground - 6.0), Vector2(x - 2.5, ground), col, 2.0)
		draw_line(Vector2(x, ground - 6.0), Vector2(x + 2.5, ground), col, 2.0)
	func _draw() -> void:
		var d: Dictionary = Throwables.KINDS.get(kind, {})
		var ground := size.y - 16.0
		var cx := size.x * 0.32
		var font := UiTheme.mono_font()
		var reach := 0.0
		var px_m := 0.0
		match kind:
			"frag", "charge":
				reach = float(d.get("radius", 64.0)) / PX_PER_M
			"mine":
				reach = float(d.get("range", 84.0)) / PX_PER_M
			"phos":
				reach = 3.0
			"smoke":
				reach = 3.5
		if reach <= 0.0:
			return
		px_m = minf((size.x - cx - 24.0) / (reach + 1.5), (ground - 18.0) / reach)          # 18 j. u góry na podpis zasięgu
		var rp := reach * px_m
		var fill := Color(UiTheme.INK_COST, 0.22)
		var edge := UiTheme.INK_COST
		match kind:
			"frag", "charge":
				draw_arc(Vector2(cx, ground), rp, PI, TAU, 40, edge, 1.5, true)
				var pts := PackedVector2Array([Vector2(cx - rp, ground)])
				for i in 41:
					var a := PI + PI * float(i) / 40.0
					pts.append(Vector2(cx, ground) + Vector2(cos(a), sin(a)) * rp)
				draw_colored_polygon(pts, fill)
			"mine":
				var half := deg_to_rad(float(d.get("half_deg", 38.0)))
				var tri := PackedVector2Array([Vector2(cx, ground - 4.0)])
				for i in 13:
					var a := -half + 2.0 * half * float(i) / 12.0
					tri.append(Vector2(cx, ground - 4.0) + Vector2(cos(a), sin(a) * 0.45) * rp)
				draw_colored_polygon(tri, fill)
				draw_polyline(tri + PackedVector2Array([tri[0]]), edge, 1.2, true)
			"phos":
				for i in 3:
					var fx := cx + (float(i) - 1.0) * rp * 0.66
					draw_colored_polygon(PackedVector2Array([Vector2(fx - rp * 0.34, ground), Vector2(fx, ground - 14.0), Vector2(fx + rp * 0.34, ground)]), fill)
				cx -= rp * 0.66
			"smoke":
				for i in 5:
					draw_circle(Vector2(cx - rp * 0.5 + rp * 0.25 * i, ground - 12.0 - 6.0 * sin(i * 1.7)), rp * 0.32, Color(UiTheme.INK, 0.14))
		draw_line(Vector2(0, ground), Vector2(size.x, ground), UiTheme.INK_MUTED, 1.0)
		draw_circle(Vector2(cx, ground - 2.0), 2.5, UiTheme.INK)
		if lines.size() > 0:
			draw_string(font, Vector2(4.0, 11.0), String(lines[0]), HORIZONTAL_ALIGNMENT_LEFT, size.x - 8.0, StationKit.CARD_MIN_PT, UiTheme.INK)
		if kind in ["frag", "charge", "mine"]:
			var hurt := bool(d.get("ff", kind != "mine"))
			var near := cx + rp * 0.55
			var far := cx + rp + px_m * 1.0
			_figure(near, ground, UiTheme.INK if hurt else UiTheme.INK_MUTED)
			_figure(far, ground, UiTheme.INK_MUTED)
			if lines.size() > 2:
				# podpisy pod ziemią: kolega w zasięgu — do lewej od sylwetki, poza zasięgiem — do prawej (nie nachodzą na siebie)
				draw_string(font, Vector2(near - 134.0, ground + 12.0), String(lines[1]), HORIZONTAL_ALIGNMENT_RIGHT, 138.0, StationKit.CARD_MIN_PT, UiTheme.INK_COST if hurt else UiTheme.INK_MUTED)
				draw_string(font, Vector2(far - 4.0, ground + 12.0), String(lines[2]), HORIZONTAL_ALIGNMENT_LEFT, size.x - far, StationKit.CARD_MIN_PT, UiTheme.INK_MUTED)

