extends RefCounted
## Kontrolki kart stanowisk (WORKSHOP_IMMERSION_PLAN.md R0.3): moneta złomu, paski, kafle broni, zaopatrzenia, perków i wyglądu,
## podgląd postaci. Wydzielone z workshop_ui.gd bez zmian; panel trzyma do nich aliasy (`const Tile := Widgets.Tile`), więc widoki
## stanowisk i testy sięgają po nie jak dawniej (`ui.Tile`).

const UiTheme := preload("res://scripts/ui_theme.gd")
const Look := preload("res://scripts/look.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Char3D := preload("res://scripts/char3d.gd")
const GOLD := Color(0.95, 0.8, 0.4)

## Moneta złomu (8×8).
class Coin extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(8, 8)
	func _draw() -> void:
		var gold := Color(0.95, 0.78, 0.32)
		var dark := Color(0.5, 0.36, 0.1)
		if UiTheme.hd_on():
			draw_circle(Vector2(4, 4), 4.0, dark)
			draw_circle(Vector2(4, 4), 3.2, gold)
			draw_arc(Vector2(4, 4), 2.1, 0.0, TAU, 20, dark, 0.8, true)
			draw_arc(Vector2(4, 4), 2.9, PI * 1.1, PI * 1.6, 8, Color(1, 0.95, 0.7), 0.9, true)
			return
		draw_rect(Rect2(2, 0, 4, 8), dark)
		draw_rect(Rect2(0, 2, 8, 4), dark)
		draw_rect(Rect2(2, 1, 4, 6), gold)
		draw_rect(Rect2(1, 2, 6, 4), gold)
		draw_rect(Rect2(3, 2, 2, 4), dark)

## Trzy kwadraciki poziomu ulepszeń.
class TierBar extends Control:
	var level := 0                ## odblokowane części broni
	var total := 3                ## wszystkie części broni (parts.gd)
	var maxed := false
	var inked := false            ## kropki atramentem (kafel na papierze, pracownia)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(26, 7)
	func _draw() -> void:
		for i in total:
			var r := Rect2(float(i) * 9.0, 0, 7, 7)
			if inked:
				draw_arc(r.get_center(), 3.0, 0.0, TAU, 16, UiTheme.INK, 1.0, true)
				if i < level:
					draw_circle(r.get_center(), 2.2, UiTheme.INK_GAIN if maxed else UiTheme.INK)
				continue
			if i < level:
				var fc := Color(0.45, 1.0, 0.55) if maxed else Color(1.0, 0.72, 0.28)
				if UiTheme.hd_on():
					UiTheme.pill(self, r, fc, true)
				else:
					draw_rect(r, fc)
			elif UiTheme.hd_on():
				UiTheme.pill(self, r, Color(UiTheme.BONE_DIM, 0.8), false)
			else:
				draw_rect(r, Color(UiTheme.BONE_DIM, 0.8), false, 1.0)

## Pasek na papierowej karcie (stan broni, zużycie części): ślad, wypełnienie i opcjonalna kreska granicy (np. do ilu czyszczenie przywróci stan).
class PaperBar extends Control:
	var frac := 0.0
	var cap := -1.0
	var col := UiTheme.INK
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(60, 6)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UiTheme.PAPER_SEL)
		draw_rect(Rect2(0, 0, roundf(size.x * clampf(frac, 0.0, 1.0)), size.y), col)
		if cap >= 0.0:
			var x := clampf(size.x * cap, 1.0, size.x - 1.0)
			draw_rect(Rect2(x - 0.75, -2.0, 1.5, size.y + 4.0), UiTheme.INK_COST)

## Słupek porównania na karcie ławy (BENCH_CLARITY_PLAN.md C3): wypełnienie = wartość po (kolor zysku / kosztu), pionowy znacznik
## atramentem = wartość przed; długości 0..1 liczy panel tak, że dłuższy = lepiej.
class CompareBar extends Control:
	var before := 0.0
	var after := 0.0
	var col := UiTheme.INK
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(40, 10)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _draw() -> void:
		var y := (size.y - 6.0) * 0.5
		draw_rect(Rect2(0, y, size.x, 6.0), UiTheme.PAPER_SEL)
		draw_rect(Rect2(0, y + 1.0, roundf(size.x * clampf(after, 0.0, 1.0)), 4.0), col)
		var x := clampf(size.x * before, 1.0, size.x - 1.0)
		draw_rect(Rect2(x - 0.75, 0.0, 1.5, size.y), UiTheme.INK)

## Wiersz słupka porównania: parametr, słupek, różnica odręcznie w kolorze oceny.
class CompareRow extends HBoxContainer:
	var bar: CompareBar
	var value: Label
	func _init(label: String, before: float, after: float, text: String, color: Color) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 6)
		var l := Pen.typed(label, 8, UiTheme.INK_MUTED)
		l.custom_minimum_size.x = 58
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.size_flags_stretch_ratio = 0.9
		add_child(l)
		bar = CompareBar.new()
		bar.before = before
		bar.after = after
		bar.col = color
		add_child(bar)
		value = Pen.hand(text, 10, color)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.custom_minimum_size.x = 44
		add_child(value)

## Kropka „nowe” (perk właśnie odblokowany, część, której gracz jeszcze nie oglądał) — kolor lampy z ciemnym obrysem.
class NewDot extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(7, 7)
		size = Vector2(7, 7)
	func _draw() -> void:
		draw_circle(Vector2(3.5, 3.5), 3.5, Color(0, 0, 0, 0.6))
		draw_circle(Vector2(3.5, 3.5), 2.6, UiTheme.ACCENT)

## Wspólny kafel stanowisk (bronie, zaopatrzenie, perki, wygląd): miniatura po lewej, nazwa, jedna linia stanu (albo cena z monetą)
## i najwyżej jeden wskaźnik z kropek przy prawej krawędzi — zawsze z podpisem w linii stanu albo z podpowiedzią.
class CardTile extends Button:
	var icon_node: Control
	var name_label: Label
	var state_label: Label
	var coin: Coin
	var price_label: Label
	var bar: Control
	var _new_dot: NewDot
	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		toggle_mode = false
		custom_minimum_size = Vector2(150.0, 46.0)
	var lit := false
	var box_normal: StyleBox              ## własne tło kafla (pudełko na półce, przegroda skrzyni); null — kafel stanowiska
	var box_lit: StyleBox
	## Światło jako kursor (STATION_CARDS_PLAN.md §5): wybrany kafel stoi w snopie lampy, reszta jest przygaszona — miniatura ciemnieje,
	## nazwa i cena zostają czytelne. Bez pomarańczowej ramki.
	func set_lit(on: bool) -> void:
		lit = on
		var sbox: StyleBox = (box_lit if on else box_normal) if box_normal != null else UiTheme.tile_box("selected" if on else "normal")
		for st in ["normal", "pressed", "focus"]:
			add_theme_stylebox_override(st, sbox)
		if icon_node != null:
			icon_node.self_modulate = Color.WHITE if on or paper else Color(0.6, 0.58, 0.55)
		queue_redraw()
	## Kafel jako fiszka kartoteki na papierze (pracownia, E4): wybrana w kolorze kartki z kreską atramentu po lewej; false — zwykły kafel.
	var paper := false
	func set_paper(on: bool) -> void:
		if on == paper:
			return
		paper = on
		box_normal = Pen.index_card(TAB_PAPER) if on else null
		box_lit = Pen.index_card(UiTheme.PAPER_SEL) if on else null
		var hov: StyleBox = Pen.index_card(TAB_PAPER.lightened(0.12)) if on else UiTheme.tile_box("hover")
		add_theme_stylebox_override("hover", hov)
		if icon_node != null:
			icon_node.queue_redraw()
		for l: Label in [name_label, state_label]:
			if not l.has_meta("outline"):
				l.set_meta("outline", l.get_theme_constant("outline_size"))
			l.add_theme_constant_override("outline_size", 0 if on else int(l.get_meta("outline")))
			if on:
				l.add_theme_font_override("font", UiTheme.whisper_font())
			else:
				l.remove_theme_font_override("font")
	func _draw() -> void:
		if paper:
			if lit:                                               # znacznik wyboru poza kolorem
				draw_rect(Rect2(3.0, 6.0, 1.5, size.y - 12.0), UiTheme.INK)
			return
		if lit:
			draw_texture_rect(UiTheme.lamp_pool(), Rect2(Vector2(-size.x * 0.12, -size.y * 0.55), Vector2(size.x * 0.75, size.y * 1.9)), false)
	## Kropka „nowe” w prawym górnym rogu kafla.
	func set_new(on: bool) -> void:
		if on and _new_dot == null:
			_new_dot = NewDot.new()
			_new_dot.position = Vector2(custom_minimum_size.x - 11.0, 4.0)
			add_child(_new_dot)
		if _new_dot != null:
			_new_dot.visible = on
	## Kropki wskaźnika przy prawej krawędzi, w linii stanu (szerokość z liczby kropek).
	func place_bar() -> void:
		if bar == null:
			return
		var n := int(bar.get("maxn")) if bar.get("maxn") != null else int(bar.get("total"))
		var w := maxf(7.0, float(n) * 9.0 - 2.0)
		bar.custom_minimum_size.x = w
		bar.position = Vector2(custom_minimum_size.x - 6.0 - w, custom_minimum_size.y - 19.0)

## Kafel broni w siatce stanowiska: stan zależny od stanowiska (stan techniczny, ostrze, części) albo miejsce zakupu.
class Tile extends CardTile:
	var weapon := 0
	var marks: ServiceMarks

## Stół konserwacji, kafel broni: dwie ikonki części eksploatacyjnych przy prawej krawędzi — lufa (rura z wylotem) i sprężyny (zygzak).
## Stan 0 — ukryta, 1 — do wymiany (złoto), 2 — pilna (czerwień). Same wymiany: stan czyszczenia mówi linia STAN.
class ServiceMarks extends Control:
	var barrel := 0
	var springs := 0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(30, 9)
		size = custom_minimum_size
	func _col(state: int) -> Color:
		return UiTheme.DANGER if state >= 2 else Color(0.95, 0.8, 0.4)          # złoto jak GOLD panelu
	func _draw() -> void:
		if barrel > 0:
			var c := _col(barrel)
			draw_rect(Rect2(0, 3, 11, 3), c)                          # rura lufy
			draw_rect(Rect2(10, 2, 2, 5), c)                          # wylot
		if springs > 0:
			var c2 := _col(springs)
			var pts := PackedVector2Array()
			for i in 7:
				pts.append(Vector2(17.0 + i * 2.0, 1.0 if i % 2 == 0 else 8.0))
			draw_polyline(pts, c2, 1.5)

## Kropki zapasu drużyny: `have` wypełnionych z `maxn` (jak kwadraciki poziomu ulepszeń broni).
class StockBar extends Control:
	var have := 0
	var maxn := 3
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(36, 7)
	func _draw() -> void:
		for i in maxn:
			var r := Rect2(float(i) * 9.0, 0, 7, 7)
			if i < have:
				var fc := Color(0.45, 1.0, 0.55) if have >= maxn else Color(1.0, 0.72, 0.28)
				if UiTheme.hd_on():
					UiTheme.pill(self, r, fc, true)
				else:
					draw_rect(r, fc)
			elif UiTheme.hd_on():
				UiTheme.pill(self, r, Color(UiTheme.BONE_DIM, 0.8), false)
			else:
				draw_rect(r, Color(UiTheme.BONE_DIM, 0.8), false, 1.0)

## Pasek poziomu profilu: wypełnienie = postęp XP w bieżącym poziomie.
class LevelBar extends Control:
	var frac := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(0, 7)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
	func _draw() -> void:
		if UiTheme.hd_on():
			UiTheme.pill(self, Rect2(Vector2.ZERO, size), Color(0.04, 0.05, 0.07, 0.9), true)
			if frac > 0.0:
				UiTheme.pill(self, Rect2(1, 1, maxf(size.y - 2.0, (size.x - 2.0) * frac), size.y - 2.0), Color(0.55, 0.8, 1.0), true)
			UiTheme.pill(self, Rect2(Vector2.ZERO, size), Color(UiTheme.BONE_DIM, 0.8), false)
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.04, 0.05, 0.07, 0.9))
		draw_rect(Rect2(Vector2.ZERO, size), Color(UiTheme.BONE_DIM, 0.8), false, 1.0)
		draw_rect(Rect2(1, 1, maxf(0.0, (size.x - 2.0) * frac), size.y - 2.0), Color(0.55, 0.8, 1.0))

## Kafel perku w siatce: miniatura + nazwa + stan (poziom odblokowania / założony / dostępny).
## Podgląd postaci z arkusza HD (256×384 na klatkę): animowany (bieg/idle) w kafelku i w szczegółach zakładki LOOK. Arkusz ładowany leniwie (z mipmapami).
class LookView extends Control:
	var code := 0
	var anim := "idle"
	var _t := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func set_code(c: int) -> void:
		if c != code:
			code = c
			queue_redraw()

	func _process(delta: float) -> void:
		if is_visible_in_tree():
			_t += delta
			queue_redraw()

	func _draw() -> void:
		var sheet := Look.sheet(code)
		if not Sprites.has(sheet):
			return
		var man: Dictionary = Sprites.manifest()["sheets"][sheet]
		var an: Dictionary = man["anims"].get(anim, man["anims"]["idle"])
		var fr: Array = man["frame"]
		var frame := int(_t * float(an["fps"])) % maxi(1, int(an["frames"]))
		var tex := Sprites.mip_texture(Sprites.DIR + sheet + ".png")
		if tex == null:
			return
		var s := minf(size.x / float(fr[0]), size.y / float(fr[1]))
		var w := Vector2(float(fr[0]), float(fr[1])) * s
		draw_texture_rect_region(tex, Rect2(Vector2((size.x - w.x) * 0.5, size.y - w.y), w), Rect2(frame * fr[0], int(an["row"]) * fr[1], fr[0], fr[1]))

## Podgląd postaci 3D na żywo (gdy gra używa modeli 3D): ten sam render co w misji, ale w pełnej jakości (MSAA, cienie, rim, `ss` do 16)
## i na stole obrotowym — widać plecak, kieszenie, szwy i twarz. Z zakładką LOOK w warsztacie i (później) z lobby.
class Look3DView extends Control:
	var code := 0
	var _c3d: Node2D
	var _holder: Node2D
	var _t := 0.0
	var _name := ""

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		custom_minimum_size = Vector2(0, 190)

	func _ready() -> void:
		_holder = Node2D.new()
		add_child(_holder)
		resized.connect(_layout)
		_layout()

	## Postać (22 j. świata) zajmuje ~92% wysokości kontrolki; `ss` renderu dobrany do rozmiaru na ekranie (tekstura ≥ 1 px na piksel).
	func _layout() -> void:
		if _holder == null:
			return
		var k := size.y * 0.92 / 22.0
		_holder.scale = Vector2(k, k)
		_holder.position = Vector2(size.x * 0.5, size.y * 0.97)

	func _want_ss() -> int:
		var px_per_unit := get_global_transform().get_scale().x * float(get_window().size.y) / 360.0
		var k := size.y * 0.92 / 22.0
		return clampi(int(ceil(k * px_per_unit)), 6, 40)       # LOCKER_PLAN.md: przy 1440p i 4K ss 16 dawał rozmyty, powiększony render

	func set_code(c: int) -> void:
		code = c
		var nm := Char3D.char_name_for(Look.gender_id(c), Look.outfit_id(c))
		if _c3d == null:
			_c3d = Char3D.new()
			_c3d.preview = true
			_c3d.preview_ss = _want_ss()
			_holder.add_child(_c3d)
			if not _c3d.setup(nm):
				_c3d.queue_free()
				_c3d = null
				return
			_name = nm
		elif nm != _name:
			_c3d.set_look(nm)
			_name = nm
		_c3d.set_palette(Look.palette_of(c))

	func _process(delta: float) -> void:
		if _c3d == null or not is_visible_in_tree():
			return
		_t += delta
		_c3d.set_view_yaw(fmod(_t * 28.0, 360.0))
		_c3d.update(delta, "idle", 1.0, Vector2(1.0, 0.0), 0.0, true, Color.WHITE)

## Kafel stroju (wyższy — postać na całą wysokość).
## Miniatura stroju z renderu modelu 3D (tools/bake_look_portraits.gd → art/portraits/look_<płeć>_<strój>.png), stopami na dole kafla.
class LookPortrait extends Control:
	var tex: Texture2D
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	func set_code(c: int) -> void:
		var path := "res://art/portraits/look_%s_%s.png" % [Look.gender_id(c), Look.outfit_id(c)]
		tex = load(path) as Texture2D if ResourceLoader.exists(path) else null
		queue_redraw()
	func _draw() -> void:
		if tex == null:
			return
		var ts := tex.get_size()
		var s := minf(size.x / ts.x, size.y / ts.y)
		var w := ts * s
		draw_texture_rect(tex, Rect2(Vector2((size.x - w.x) * 0.5, size.y - w.y), w), false)

## Kafel stroju (wyższy — postać na całą wysokość).
class LookTile extends CardTile:
	var code := 0
	var view: Control

## Kafel perku: stan (założony / dostępny / poziom odblokowania).
class PerkTile extends CardTile:
	var perk := ""

## Kafel zaopatrzenia: cena z monetą w linii stanu, kropki = zapas drużyny.
class SupplyTile extends CardTile:
	var kind := ""

## Tło pod kartą stanowiska (WORKSHOP_IMMERSION_PLAN.md R1.3): zamiast jednolitej zasłony 0,65 lekkie przyciemnienie i winieta, żeby
## w wolnym pasie było widać stół w Kryjówce (kamera świata najeżdża na niego, view3d.gd). Ciemniej przy krawędziach ekranu i przy
## brzegu karty (karta odcina się od sceny), środek wolnego pasa najjaśniejszy. `card` — prostokąt karty w układzie tego węzła;
## `full` — stara zasłona (ława ARMS zajmuje cały ekran, nie ma wolnego pasa). Łapie mysz, żeby kliknięcie obok karty nie szło do gry.
class StationScrim extends Control:
	const DIM := 0.1                     ## przyciemnienie całości (dawniej 0,65)
	const EDGE := 0.4                   ## krycie winiety przy krawędzi ekranu i przy brzegu karty
	const FULL := 0.65                   ## zasłona bez wolnego pasa
	var card := Rect2()
	var full := true
	var tint := Color(0.015, 0.018, 0.014)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
	func _band(r: Rect2, c0: Color, c1: Color, horizontal: bool) -> void:
		var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		var cols := PackedColorArray([c0, c1, c1, c0]) if horizontal else PackedColorArray([c0, c0, c1, c1])
		draw_polygon(pts, cols)
	func _draw() -> void:
		if full:
			draw_rect(Rect2(Vector2.ZERO, size), Color(tint, FULL))
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(tint, DIM))
		var dark := Color(tint, EDGE)
		var clear := Color(tint, 0.0)
		var ew := size.x * 0.06
		var eh := size.y * 0.1
		_band(Rect2(0, 0, size.x, eh), dark, clear, false)
		_band(Rect2(0, size.y - eh, size.x, eh), clear, dark, false)
		var card_right := card.get_center().x > size.x * 0.5
		if card_right:                                            # wolny pas po lewej: ciemno przy lewej krawędzi i przy karcie
			_band(Rect2(0, 0, ew, size.y), dark, clear, true)
			_band(Rect2(card.position.x - ew * 0.6, 0, ew * 0.6, size.y), clear, dark, true)
		else:
			_band(Rect2(size.x - ew, 0, ew, size.y), clear, dark, true)
			_band(Rect2(card.end.x, 0, ew * 0.6, size.y), dark, clear, true)

# ---------------------------------------------------------------- druk na podkładce (SERVICE_WORK_PLAN.md E2)

const FIBRE := Color("4b3b27")            ## płyta pilśniowa podkładki
const FIBRE_EDGE := Color("241a10")
const TAB_PAPER := preload("res://scripts/note_palette.gd").STATION_TAB         ## zakładka teczki, która nie jest wybrana (ciemniejszy papier)
const STICKY := preload("res://scripts/note_palette.gd").STATION_STICKY            ## żółta kartka w palecie nocnej (luminancja ≤ 0,3)

## Podkładka z klipsem: płyta pilśniowa zamiast ciemnego panelu stanowiska.
static func clipboard_box() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = FIBRE
	b.border_color = FIBRE_EDGE
	b.set_border_width_all(2)
	b.border_width_bottom = 4
	b.set_corner_radius_all(6)
	b.content_margin_left = 12
	b.content_margin_right = 12
	b.content_margin_top = 14
	b.content_margin_bottom = 8
	return b

## Włókna płyty i metalowy klips u góry — rysowane na panelu karty pod jej treścią (`_card.draw`, workshop_ui.gd).
static func draw_clipboard(ci: Control) -> void:
	var s := ci.size
	for i in 46:                                                  # włókna: krótkie kreski ze stałego ziarna (bez migotania)
		var x := fmod(float(i) * 137.31, maxf(1.0, s.x - 30.0)) + 10.0
		var y := fmod(float(i) * 83.77, maxf(1.0, s.y - 16.0)) + 8.0
		var dark := i % 2 == 0
		ci.draw_line(Vector2(x, y), Vector2(x + 5.0 + float(i % 5) * 3.0, y + float(i % 3) - 1.0), Color(0, 0, 0, 0.16) if dark else Color(1, 0.9, 0.7, 0.05), 1.0)
	var w := minf(150.0, s.x * 0.3)
	var r := Rect2(s.x * 0.5 - w * 0.5, -7.0, w, 16.0)
	ci.draw_rect(Rect2(r.position + Vector2(1.0, 3.0), r.size), Color(0, 0, 0, 0.45))
	ci.draw_rect(r, Color("55564e"))
	ci.draw_rect(Rect2(r.position, Vector2(w, 3.0)), Color("83847a"))
	ci.draw_rect(Rect2(r.position + Vector2(0.0, 13.0), Vector2(w, 3.0)), Color("2c2d28"))
	for cx in [r.position.x + 10.0, r.end.x - 10.0]:
		ci.draw_circle(Vector2(cx, 1.5), 3.0, Color("2c2d28"))
		ci.draw_circle(Vector2(cx - 0.6, 0.9), 1.6, Color("8f9086"))

## Zakładka teczki z bronią: nazwa i krótki stan; wybrana ma kolor kartki i wchodzi w nią, pilna — czerwony róg.
class FolderTab extends Button:
	var weapon := 0
	var urgent := false
	var lit := false
	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		add_theme_font_override("font", UiTheme.whisper_font())
		add_theme_font_size_override("font_size", 8)
		add_theme_constant_override("outline_size", 0)
		custom_minimum_size = Vector2(60, 20)
	func set_lit(on: bool) -> void:
		lit = on
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			var b := StyleBoxFlat.new()
			b.bg_color = UiTheme.PAPER if on else (TAB_PAPER.lightened(0.12) if st == "hover" else TAB_PAPER)
			b.border_color = UiTheme.PAPER_EDGE
			b.border_width_left = 1
			b.border_width_right = 1
			b.border_width_top = 1
			b.border_width_bottom = 0 if on else 1
			b.corner_radius_top_left = 5
			b.corner_radius_top_right = 5
			b.content_margin_left = 8
			b.content_margin_right = 8
			b.content_margin_top = 3
			b.content_margin_bottom = 2
			add_theme_stylebox_override(st, b)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			add_theme_color_override(c, UiTheme.INK)
		queue_redraw()
	func _draw() -> void:
		if urgent:                                                # czerwony róg jak naklejka „pilne”
			draw_colored_polygon(PackedVector2Array([Vector2(size.x - 9.0, 1.0), Vector2(size.x - 1.0, 1.0), Vector2(size.x - 1.0, 9.0)]), UiTheme.INK_COST)
		if lit:                                                   # znacznik wyboru poza kolorem
			draw_rect(Rect2(7.0, size.y - 3.0, size.x - 14.0, 1.5), UiTheme.INK)

## Skala wydrukowana na papierze: łuk z podziałką, strefy [[od, do, kolor]] kreskowane ołówkiem, wskazówka `value` (płynnie) jak kreska
## ołówkiem, cień `ghost` (dokąd dojdzie, < 0 — bez), ptaszek `mark` (granica, np. limit czyszczenia; < 0 — bez). `lit` — wybrana.
class PaperDial extends Control:
	var value := 0.0
	var ghost := -1.0
	var mark := -1.0
	var zones: Array = []
	var lit := false
	var _shown := -1.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(112, 58)
	func _process(delta: float) -> void:
		var prev := _shown
		_shown = value if _shown < 0.0 or Settings.fx_mult() <= 0.0 else lerpf(_shown, value, minf(1.0, delta * 8.0))
		if not is_equal_approx(prev, _shown):
			queue_redraw()
	func _ang(f: float) -> float:
		return lerpf(PI, TAU, clampf(f, 0.0, 1.0))
	func _draw() -> void:
		var c := Vector2(size.x * 0.5, size.y - 5.0)
		var r := minf(size.x * 0.5 - 6.0, size.y - 12.0)
		for z in zones:                                           # strefa: krótkie skośne kreski między łukami
			var a0 := _ang(float(z[0]))
			var a1 := _ang(float(z[1]))
			var n := maxi(1, int((a1 - a0) / 0.09))
			for i in n + 1:
				var a := lerpf(a0, a1, float(i) / float(n))
				draw_line(c + Vector2(cos(a), sin(a)) * (r - 8.0), c + Vector2(cos(a + 0.05), sin(a + 0.05)) * r, z[2], 1.4, true)
		draw_arc(c, r, PI, TAU, 40, UiTheme.INK, 1.4, true)
		draw_arc(c, r - 8.0, PI, TAU, 40, Color(UiTheme.INK, 0.45), 0.8, true)
		for i in 11:
			var a := _ang(float(i) / 10.0)
			var d := Vector2(cos(a), sin(a))
			draw_line(c + d * r, c + d * (r - (8.0 if i % 5 == 0 else 5.0)), Color(UiTheme.INK, 0.85 if i % 5 == 0 else 0.55), 1.2 if i % 5 == 0 else 0.8, true)
		if mark >= 0.0:
			var ma := _ang(mark)
			var md := Vector2(cos(ma), sin(ma))
			draw_colored_polygon(PackedVector2Array([c + md * (r + 1.0), c + md * (r + 6.0) + md.orthogonal() * 3.0, c + md * (r + 6.0) - md.orthogonal() * 3.0]), UiTheme.INK_PRICE)
		if ghost >= 0.0 and absf(ghost - value) > 0.005:
			var ga := _ang(ghost)
			draw_dashed_line(c, c + Vector2(cos(ga), sin(ga)) * (r - 9.0), Color(UiTheme.INK, 0.5), 1.2, 4.0, true, true)
		var na := _ang(_shown if _shown >= 0.0 else value)
		var tip := c + Vector2(cos(na), sin(na)) * (r - 4.0)
		var side := (tip - c).orthogonal().normalized()
		draw_line(c, tip, Color("2a2521"), 2.0, true)             # ołówek: kreska i druga, lekko obok
		draw_line(c + side * 0.9, tip - side * 0.5, Color(Color("2a2521"), 0.45), 1.0, true)
		draw_circle(c, 2.6, Color("2a2521"))

## Przyrząd karty konserwacji na papierze: skala, nazwa czynności i liczba (czas albo cena). Wybrany — obwiedziony ołówkiem.
class PaperGauge extends PanelContainer:
	var dial: PaperDial
	var title: Label
	var right: Label
	var job := ""
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(124, 0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(v)
		dial = PaperDial.new()
		v.add_child(dial)
		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(h)
		title = UiTheme.ink("", 9)
		title.add_theme_font_override("font", UiTheme.whisper_font())
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(title)
		right = UiTheme.ink("", 8, UiTheme.INK_PRICE, HORIZONTAL_ALIGNMENT_RIGHT)
		right.add_theme_font_override("font", UiTheme.whisper_font())
		h.add_child(right)
		set_lit(false)
	func set_lit(on: bool) -> void:
		dial.lit = on
		var b := StyleBoxFlat.new()
		b.bg_color = UiTheme.PAPER_SEL if on else Color(UiTheme.PAPER, 0.0)
		b.set_content_margin_all(5)
		b.content_margin_left = 10
		b.content_margin_right = 10
		b.content_margin_bottom = 7
		add_theme_stylebox_override("panel", b)
		queue_redraw()
	func _draw() -> void:
		if not dial.lit:
			draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color(UiTheme.INK, 0.25), false, 1.0)
			return
		var pts := PackedVector2Array()                           # obwódka ołówkiem: zaokrąglony prostokąt z lekkim drżeniem ręki
		var hs := size * 0.5 - Vector2(2, 2)
		for i in 49:
			var a := TAU * float(i) / 48.0 + 0.4
			var p := Vector2(cos(a), sin(a))
			var k := pow(pow(absf(p.x), 6.0) + pow(absf(p.y), 6.0), -1.0 / 6.0)
			pts.append(size * 0.5 + Vector2(p.x * hs.x, p.y * hs.y) * k + Vector2(sin(a * 5.0), cos(a * 4.0)) * 0.7)
		draw_polyline(pts, Color("2a2521"), 1.8, true)

## Wiersz formularza: wydrukowana etykieta, kropkowana linia i wpis odręczny; `old` — poprzedni wpis, przekreślony.
class FormRow extends HBoxContainer:
	var value: Label
	var old: Label
	func _init(label: String, text: String, color := UiTheme.INK, was := "") -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 4)
		add_child(Pen.typed(label, 8, UiTheme.INK_MUTED))
		var dots := Control.new()
		dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dots.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dots.custom_minimum_size = Vector2(10, 0)
		dots.draw.connect(func() -> void:
			var x := 0.0
			while x < dots.size.x:
				dots.draw_rect(Rect2(x, dots.size.y - 5.0, 1.0, 1.0), Color(UiTheme.INK, 0.6))
				x += 3.0)
		add_child(dots)
		if was != "":
			old = Pen.hand(was, 10, UiTheme.INK_MUTED)
			old.draw.connect(func() -> void:
				old.draw_line(Vector2(-2.0, old.size.y * 0.6), Vector2(old.size.x + 2.0, old.size.y * 0.45), UiTheme.INK_COST, 1.4, true))
			add_child(old)
		value = Pen.hand(text, 10, color)
		add_child(value)

## Krój druku (maszynopis Special Elite) i wpisu odręcznego (Caveat, `size` jak maszynopisu) atramentem na papierze.
class Pen:
	static func typed(text: String, size: int, color := UiTheme.INK) -> Label:
		var l := UiTheme.ink(text, size, color)
		l.add_theme_font_override("font", UiTheme.whisper_font())
		return l
	static func hand(text: String, size: int, color := UiTheme.INK) -> Label:
		var l := UiTheme.ink(text, UiTheme.note_size(UiTheme.Note.SCRAWL, size), color)
		l.add_theme_font_override("font", UiTheme.note_font(UiTheme.Note.SCRAWL))
		return l
	## Tło fiszki kartoteki (kafel broni na papierze, pracownia).
	static func index_card(col: Color) -> StyleBoxFlat:
		var b := StyleBoxFlat.new()
		b.bg_color = col
		b.border_color = UiTheme.PAPER_EDGE
		b.set_border_width_all(1)
		b.border_width_bottom = 2
		b.set_corner_radius_all(2)
		return b

## Nagłówek druku: nazwa formularza maszynopisem i numer po prawej (`title`, `code` — etykiety).
class FormHead extends HBoxContainer:
	var title: Label
	var code: Label
	func _init(title_size := 11, code_size := 7) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		title = Pen.typed("", title_size)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(title)
		code = Pen.typed("", code_size, UiTheme.INK_MUTED)
		add_child(code)
	func put(t: String, c: String) -> void:
		title.text = t
		code.text = c

## Boczna zakładka kartoteki (E4): broń na ławie — wybrana w kolorze kartki i wysunięta, pozostałe ciemniejsze. Rysowana pod napisami
## przycisku.
class SideTab extends Control:
	var lit := false
	func _init(on := false) -> void:
		lit = on
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	func _draw() -> void:
		var b := StyleBoxFlat.new()
		b.bg_color = UiTheme.PAPER_SEL if lit else TAB_PAPER
		b.border_color = UiTheme.PAPER_EDGE
		b.set_border_width_all(1)
		b.corner_radius_top_left = 6
		b.corner_radius_bottom_left = 6
		b.shadow_color = Color(0, 0, 0, 0.35)
		b.shadow_size = 2
		b.shadow_offset = Vector2(1, 2)
		draw_style_box(b, Rect2(0.0 if lit else 6.0, 0.0, size.x - (0.0 if lit else 6.0), size.y))
		if lit:                                                   # znacznik wyboru poza kolorem
			draw_rect(Rect2(3.0, 6.0, 1.5, size.y - 12.0), UiTheme.INK)

## Wiersz druku zamówienia (E4): pozycja i nazwa maszynopisem, zmiany odręcznie [[tekst, kolor]], stan albo cena po prawej; wybrany ma pasek
## i „»”.
class OrderRow extends Button:
	var lit := false
	var role_tag: Label                                     ## rola części (BENCH_CLARITY_PLAN.md C1): „CELNOŚĆ” w ramce obok nazwy; null — bez roli
	func _init(pos: int, name: String, notes: Array, status: String, status_col: Color, on: bool, role := "") -> void:
		lit = on
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, 19)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			var b := StyleBoxFlat.new()
			b.bg_color = UiTheme.PAPER_SEL if on else Color(UiTheme.PAPER_SEL, 0.55 if st == "hover" else 0.0)
			b.border_color = Color(UiTheme.PAPER_EDGE, 0.7)
			b.border_width_bottom = 1
			add_theme_stylebox_override(st, b)
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 6)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 3
		row.offset_right = -3
		add_child(row)
		var no := Pen.typed("»" if on else "%d." % pos, 8, UiTheme.INK if on else UiTheme.INK_MUTED)
		no.custom_minimum_size.x = 12
		row.add_child(no)
		var nm := Pen.typed(name, 8)
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.size_flags_stretch_ratio = 1.1
		nm.clip_text = true
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.add_child(nm)
		if role != "":
			role_tag = Pen.typed(role, 7, UiTheme.INK_MUTED)
			role_tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # już przetłumaczone („RANGE” to też klucz „STRZELNICA”)
			var frame := StyleBoxFlat.new()
			frame.bg_color = Color(0, 0, 0, 0)
			frame.border_color = Color(UiTheme.INK_MUTED, 0.8)
			frame.set_border_width_all(1)
			frame.content_margin_left = 3
			frame.content_margin_right = 3
			role_tag.add_theme_stylebox_override("normal", frame)
			row.add_child(role_tag)
		for nt: Array in notes:
			var l := Pen.hand(String(nt[0]), 8, nt[1])
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			row.add_child(l)
		row.add_child(Pen.typed(status, 8, status_col))
		for l in row.get_children():
			(l as Label).vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			(l as Label).size_flags_vertical = Control.SIZE_SHRINK_CENTER if l == role_tag else Control.SIZE_FILL

## Żółta kartka „do zrobienia” przypięta pinezką do podkładki.
class StickyNote extends PanelContainer:
	func _init() -> void:
		var b := StyleBoxFlat.new()
		b.bg_color = STICKY
		b.border_color = STICKY.darkened(0.35)
		b.border_width_bottom = 2
		b.shadow_color = Color(0, 0, 0, 0.4)
		b.shadow_size = 3
		b.shadow_offset = Vector2(1, 2)
		b.content_margin_left = 9
		b.content_margin_right = 9
		b.content_margin_top = 16
		b.content_margin_bottom = 9
		add_theme_stylebox_override("panel", b)
	func _draw() -> void:
		draw_circle(Vector2(size.x * 0.5 + 1.0, 8.0), 4.0, Color(0, 0, 0, 0.4))
		draw_circle(Vector2(size.x * 0.5, 6.5), 4.0, Color("7a1c14"))
		draw_circle(Vector2(size.x * 0.5 - 1.2, 5.2), 1.4, Color(1, 0.8, 0.75, 0.6))
