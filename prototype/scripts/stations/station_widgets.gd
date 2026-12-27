extends RefCounted
## Kontrolki kart stanowisk (WORKSHOP_IMMERSION_PLAN.md R0.3): moneta złomu, paski, kafle broni, zaopatrzenia, perków i wyglądu,
## podgląd postaci. Wydzielone z workshop_ui.gd bez zmian; panel trzyma do nich aliasy (`const Tile := Widgets.Tile`), więc widoki
## stanowisk i testy sięgają po nie jak dawniej (`ui.Tile`).

const UiTheme := preload("res://scripts/ui_theme.gd")
const Look := preload("res://scripts/look.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Char3D := preload("res://scripts/char3d.gd")
const LookPrep := preload("res://scripts/look_prep.gd")
const RowPool := preload("res://scripts/stations/row_pool.gd")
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
	var _caption: Label
	func _init(label: String, before: float, after: float, text: String, color: Color) -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 6)
		_caption = Pen.typed("", 8, UiTheme.INK_MUTED)
		_caption.custom_minimum_size.x = 58
		_caption.clip_text = true
		_caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_caption.size_flags_stretch_ratio = 0.9
		add_child(_caption)
		bar = CompareBar.new()
		add_child(bar)
		value = Pen.hand("", 10, color)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.custom_minimum_size.x = 44
		add_child(value)
		put(label, before, after, text, color)
	func put(label: String, before: float, after: float, text: String, color: Color) -> void:
		_caption.text = label
		bar.before = before
		bar.after = after
		bar.col = color
		bar.queue_redraw()
		value.text = text
		Pen.tint(value, color)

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
		if get_theme_stylebox("normal") != sbox:
			for st in ["normal", "pressed", "focus"]:
				add_theme_stylebox_override(st, sbox)
		if icon_node != null:
			icon_node.self_modulate = Color.WHITE if on or paper else Color(0.6, 0.58, 0.55)
		queue_redraw()
	var paper := false                    ## zakładka kartoteki na papierze: bez plamy lampy i bez przygaszania miniatury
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

## Kafel broni w siatce stanowiska. Siatka jest schowana na każdym stanowisku (listę broni niosą zakładki teczki), kafel mówi tylko,
## które bronie stanowisko obsługuje.
class Tile extends CardTile:
	var weapon := 0

## Kropki zapasu drużyny: `have` wypełnionych z `maxn` (jak kwadraciki poziomu ulepszeń broni).
class StockBar extends Control:
	var have := 0
	var maxn := 3
	var after := -1                       ## SUPPLY_CLARITY_PLAN.md Z2: zapas po zakupie — kropki od `have` do `after` obwiedzione w kolorze lampy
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
			elif i < after:                                       # kupiona sztuka: wypełnienie w połowie, obwódka w kolorze lampy
				draw_rect(r, Color(UiTheme.ACCENT, 0.45))
				draw_rect(r, UiTheme.ACCENT, false, 1.0)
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
	var _worn := -1                                   ## kod założonego wyglądu; różny od `code`, póki nowy się wczytuje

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
		_dress()

	## Zakłada wybrany wygląd, gdy jest w pamięci (look_prep.gd); do tego czasu na stole obrotowym stoi poprzedni.
	func _dress() -> void:
		if _c3d == null:
			if not LookPrep.is_ready(code):
				return
			_c3d = Char3D.new()
			_c3d.preview = true
			_c3d.preview_ss = _want_ss()
			_holder.add_child(_c3d)
			if not _c3d.setup(Char3D.char_name_for(Look.gender_id(code), Look.outfit_id(code))):
				_c3d.queue_free()
				_c3d = null
				_worn = code                                    # bez modelu: nie próbować co klatkę
				return
		if LookPrep.dress(_c3d, code):
			_worn = code

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if _worn != code:
			_dress()
		if _c3d == null:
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
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	func set_code(c: int) -> void:
		var path := Look.portrait_path(c)
		tex = load(path) as Texture2D if ResourceLoader.exists(path) else null
		material = Look.portrait_material(c)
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
		# STATION_UX_PLAN.md S0 (D4a): pas po stronie karty (od brzegu karty do krawędzi ekranu) ma krycie brzegu na całej wysokości —
		# dawniej za brzegiem był tylko DIM, więc nad i pod kartą świat był o ok. 55% jaśniejszy niż pas tuż przed nią
		if card_right:                                            # wolny pas po lewej: ciemno przy lewej krawędzi i przy karcie
			_band(Rect2(0, 0, ew, size.y), dark, clear, true)
			_band(Rect2(card.position.x - ew * 0.6, 0, ew * 0.6, size.y), clear, dark, true)
			draw_rect(Rect2(card.position.x, 0, maxf(0.0, size.x - card.position.x), size.y), dark)
		else:
			_band(Rect2(size.x - ew, 0, ew, size.y), clear, dark, true)
			_band(Rect2(card.end.x, 0, ew * 0.6, size.y), dark, clear, true)
			draw_rect(Rect2(0, 0, maxf(0.0, card.end.x), size.y), dark)

# ---------------------------------------------------------------- druk na podkładce (SERVICE_WORK_PLAN.md E2)

const FIBRE := Color("4b3b27")            ## płyta pilśniowa podkładki
const FIBRE_EDGE := Color("241a10")
const TAB_PAPER := preload("res://scripts/note_palette.gd").STATION_TAB         ## zakładka teczki, która nie jest wybrana (ciemniejszy papier)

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

## STATION_UX_PLAN.md S0 (U3): jeden kursor wiersza na papierze (lista części ławy, pracowni i tokarki, zaopatrzenie, prasa, pirotechnika, zapalnik, szafka, gabloty,
## czynności konserwacji). Wybrany — plama lampy `PAPER_SEL`, kreska atramentu 3 px z lewej i ramka 1 px `INK` (sama plama miała
## z papierem 1,12 : 1, kreska ma 5,4 : 1); najechany — plama 0,55 bez ramki; zwykły — pusto. Margines treści jest ten sam we wszystkich
## stanach (tekst nie skacze przy wyborze): `left` za kreską, `top` / `bottom`.
const ROW_BAR := 3
static func row_box(sel: bool, hover: bool, left := 2.0, top := 1.0, bottom := 1.0, right := 0.0) -> StyleBox:
	return Cursor.box(sel, hover, left, top, bottom, right)

## Kolor tekstu wiersza: wybrany wiersz w przygaszonym atramencie dostaje pełny `INK` (kolory stanu — zysk, koszt, cena — zostają).
static func row_ink(col: Color, sel: bool) -> Color:
	return UiTheme.INK if sel and col.is_equal_approx(UiTheme.INK_MUTED) else col

## Kursor wiersza dla klas wewnętrznych (OrderRow) — statyczne funkcje skryptu nie są z nich widoczne.
class Cursor:
	const STATES: Array[String] = ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]
	const INKS: Array[String] = ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]
	static var _rows := {}                                  ## [wybrany, marginesy] → zestaw stylów
	## Ramki wiersza dla wszystkich stanów przycisku; jeden zestaw na wszystkie wiersze o tych marginesach.
	static func row(sel: bool, left := 2.0, top := 1.0, bottom := 1.0, right := 0.0) -> Dictionary:
		var key := [sel, left, top, bottom, right]
		if not _rows.has(key):
			_rows[key] = both(box(sel, false, left, top, bottom, right), box(sel, true, left, top, bottom, right))
		return _rows[key]
	## Zestaw z ramki zwykłej i ramki pod kursorem myszy.
	static func both(plain: StyleBox, hover: StyleBox) -> Dictionary:
		var out := {}
		for st in STATES:
			out[st] = hover if st == "hover" else plain
		return out
	## Ubiera przycisk w zestaw ramek i kolor napisu. Każde nadpisanie motywu przelicza przycisk od nowa, także na tę samą wartość, a wiersz
	## ma ich dziesięć: te bez zmian są pomijane, reszta idzie jedną paczką.
	static func dress(b: Button, boxes: Dictionary, ink: Color) -> void:
		var new_boxes := not is_same(b.get_meta(&"worn_boxes", {}), boxes)
		var new_ink: bool = b.get_meta(&"worn_ink", Color(0, 0, 0, 0)) != ink
		if not new_boxes and not new_ink:
			return
		b.begin_bulk_theme_override()
		if new_boxes:
			b.set_meta(&"worn_boxes", boxes)
			for st: String in boxes:
				b.add_theme_stylebox_override(st, boxes[st])
		if new_ink:
			b.set_meta(&"worn_ink", ink)
			for c in INKS:
				b.add_theme_color_override(c, ink)
		b.end_bulk_theme_override()
	static func box(sel: bool, hover: bool, left := 2.0, top := 1.0, bottom := 1.0, right := 0.0) -> StyleBox:
		var sb: StyleBox
		if sel or hover:
			var band := StyleBoxFlat.new()
			band.bg_color = UiTheme.PAPER_SEL if sel else Color(UiTheme.PAPER_SEL, 0.55)
			if sel:
				band.border_color = UiTheme.INK
				band.set_border_width_all(1)
				band.border_width_left = ROW_BAR
			sb = band
		else:
			sb = StyleBoxEmpty.new()
		sb.content_margin_left = float(ROW_BAR) + left
		sb.content_margin_right = right
		sb.content_margin_top = top
		sb.content_margin_bottom = bottom
		return sb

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
	static var _looks := {}                                 ## wybrana → zestaw ramek, wspólny dla wszystkich zakładek
	func set_lit(on: bool) -> void:
		lit = on
		if not _looks.has(on):
			_looks[on] = Cursor.both(_box(on, false), _box(on, true))
		Cursor.dress(self, _looks[on], UiTheme.INK)
		queue_redraw()
	static func _box(on: bool, hover: bool) -> StyleBoxFlat:
		var b := StyleBoxFlat.new()
		b.bg_color = UiTheme.PAPER if on else (TAB_PAPER.lightened(0.12) if hover else TAB_PAPER)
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
		return b
	func _draw() -> void:
		if urgent:                                                # czerwony róg jak naklejka „pilne”
			draw_colored_polygon(PackedVector2Array([Vector2(size.x - 9.0, 1.0), Vector2(size.x - 1.0, 1.0), Vector2(size.x - 1.0, 9.0)]), UiTheme.INK_COST)
		if lit:                                                   # znacznik wyboru poza kolorem
			draw_rect(Rect2(7.0, size.y - 3.0, size.x - 14.0, 1.5), UiTheme.INK)

## Pasek sprawności na papierze (SERVICE_CLARITY_PLAN.md K3): dłuższy = lepiej. `value` — teraz (wypełnienie, płynnie), `after` — po
## czynności (kreskowanie od `value` do `after`; < 0 — bez), `zones` [[od, do, kolor]] — zły zakres kreskowany pod paskiem (zacięcia,
## część pilna), `mark` — kreska progu (wymiana poniżej 60%, limit czyszczenia; < 0 — bez).
class HealthBar extends Control:
	var value := 1.0
	var after := -1.0
	var zones: Array = []
	var mark := -1.0
	var col := UiTheme.INK
	var _shown := -1.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(120, 14)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
	func _process(delta: float) -> void:
		var prev := _shown
		_shown = value if _shown < 0.0 or Settings.fx_mult() <= 0.0 else lerpf(_shown, value, minf(1.0, delta * 8.0))
		if not is_equal_approx(prev, _shown):
			queue_redraw()
	static func _hatch(ci: CanvasItem, x0: float, x1: float, y: float, h: float, c: Color) -> void:
		var x := x0
		while x < x1:
			ci.draw_line(Vector2(x, y + h), Vector2(minf(x + 3.0, x1), y), c, 1.0, true)
			x += 3.5
	func _draw() -> void:
		var h := 8.0
		var y := (size.y - h) * 0.5
		draw_rect(Rect2(0, y, size.x, h), UiTheme.PAPER_SEL)
		for z in zones:
			_hatch(self, size.x * float(z[0]), size.x * float(z[1]), y, h, Color(z[2], 0.6))
		var v := clampf(_shown if _shown >= 0.0 else value, 0.0, 1.0)
		draw_rect(Rect2(0, y + 1.0, roundf(size.x * v), h - 2.0), Color(col, 0.72))     # atrament, nie smoła — strefy prześwitują
		if after > v + 0.005:
			var xa := size.x * v
			var xb := size.x * clampf(after, 0.0, 1.0)
			draw_rect(Rect2(xa, y + 1.0, xb - xa, h - 2.0), Color(col, 0.15))
			_hatch(self, xa, xb, y + 1.0, h - 2.0, Color(col, 0.7))
			draw_rect(Rect2(xb - 0.75, y - 1.0, 1.5, h + 2.0), Color(col, 0.75))
		draw_rect(Rect2(0, y, size.x, h), Color(UiTheme.INK, 0.55), false, 1.0)
		if mark >= 0.0:
			var xm := clampf(size.x * mark, 1.0, size.x - 1.0)
			draw_rect(Rect2(xm - 0.75, y - 3.0, 1.5, h + 6.0), UiTheme.INK_PRICE)

## Wiersz czynności karty konserwacji (K3): nazwa, pasek sprawności „teraz → po” z liczbami, pod spodem skutek w języku gry i czynność
## (czas, cena albo próg, od którego się da). Wybrany — obwiedziony ołówkiem; klik wybiera.
class JobRow extends PanelContainer:
	var job := ""
	var lit := false
	var title: Label
	var bar: HealthBar
	var value: Label
	var effect: Label
	var action: Label
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(v)
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 8)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(top)
		title = Pen.typed("", 9)
		title.custom_minimum_size.x = 100
		top.add_child(title)
		bar = HealthBar.new()
		top.add_child(bar)
		value = Pen.hand("", 10)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value.custom_minimum_size.x = 78
		top.add_child(value)
		var low := HBoxContainer.new()
		low.add_theme_constant_override("separation", 8)
		low.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(low)
		effect = Pen.typed("", 8, UiTheme.INK_MUTED)
		effect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		effect.custom_minimum_size.x = 100
		effect.clip_text = true
		effect.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		low.add_child(effect)
		action = Pen.typed("", 8, UiTheme.INK_PRICE)
		action.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		low.add_child(action)
		set_lit(false)
	## Strzałka „→” nie ma kroju odręcznego — krój zastępczy podnosi linię; każdy wiersz trzyma wysokość linii ze strzałką (karta nie skacze).
	func _ready() -> void:
		for l: Label in [value, effect]:
			_fit_arrow(l)
			# rozmiar fontu zmienia się po zbudowaniu (minimum tekstu kart, STATION_UX_PLAN.md S0) — wysokość liczona na nowo
			l.theme_changed.connect(_fit_arrow.bind(l), CONNECT_DEFERRED)
	func _fit_arrow(l: Label) -> void:
		if not is_instance_valid(l):
			return
		var t := l.text
		l.custom_minimum_size.y = 0.0
		l.text = "0% → 0%"
		l.custom_minimum_size.y = l.get_minimum_size().y
		l.text = t
	static var _looks := {}                                 ## wybrany → tło, wspólne dla wszystkich wierszy
	func set_lit(on: bool) -> void:
		lit = on
		if not _looks.has(on):
			var b := StyleBoxFlat.new()
			b.bg_color = UiTheme.PAPER_SEL if on else Color(UiTheme.PAPER, 0.0)
			b.set_content_margin_all(4)
			b.content_margin_left = 10
			b.content_margin_right = 10
			_looks[on] = b
		if get_theme_stylebox("panel") != _looks[on]:
			add_theme_stylebox_override("panel", _looks[on])
		queue_redraw()
	## Wpisuje w wiersz inną czynność. Nic z poprzedniej nie zostaje: pasek staje od razu na nowej wartości, a skutek i cena wracają do zwykłego
	## druku (czerwień i szary druk nakłada karta).
	func put(id: String, caption: String, now: float, after: float, zones: Array, mark: float, ink: Color, on: bool) -> void:
		job = id
		title.text = caption
		bar.value = now
		bar.after = after
		bar.zones = zones
		bar.mark = mark
		bar.col = ink
		bar._shown = -1.0
		bar.queue_redraw()
		Pen.tint(effect, UiTheme.INK_MUTED)
		Pen.tint(action, UiTheme.INK_PRICE)
		set_lit(on)
	func _draw() -> void:
		if lit:
			pencil_box(self, size)
			draw_rect(Rect2(3.0, 4.0, float(ROW_BAR), maxf(0.0, size.y - 8.0)), UiTheme.INK)     # S0 (U3): kreska jak wybrany wiersz kart
	## Obwódka ołówkiem wybranego elementu kartki: zaokrąglony prostokąt z lekkim drżeniem ręki.
	static func pencil_box(ci: CanvasItem, size: Vector2) -> void:
		var pts := PackedVector2Array()
		var hs := size * 0.5 - Vector2(2, 2)
		for i in 49:
			var a := TAU * float(i) / 48.0 + 0.4
			var p := Vector2(cos(a), sin(a))
			var k := pow(pow(absf(p.x), 6.0) + pow(absf(p.y), 6.0), -1.0 / 6.0)
			pts.append(size * 0.5 + Vector2(p.x * hs.x, p.y * hs.y) * k + Vector2(sin(a * 5.0), cos(a * 4.0)) * 0.7)
		ci.draw_polyline(pts, Color("2a2521"), 1.8, true)

## Wiersz formularza: wydrukowana etykieta, kropkowana linia i wpis odręczny; `old` — poprzedni wpis, przekreślony.
class FormRow extends HBoxContainer:
	var value: Label
	var old: Label                                          ## null, dopóki wiersz nie pokazał żadnego poprzedniego wpisu
	var _caption: Label
	func _init(label: String, text: String, color := UiTheme.INK, was := "") -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_theme_constant_override("separation", 4)
		_caption = Pen.typed("", 8, UiTheme.INK_MUTED)
		add_child(_caption)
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
		value = Pen.hand("", 10, color)
		add_child(value)
		put(label, text, color, was)
	func put(label: String, text: String, color := UiTheme.INK, was := "") -> void:
		_caption.text = label
		if was != "" and old == null:
			old = Pen.hand("", 10, UiTheme.INK_MUTED)
			old.draw.connect(func() -> void:
				old.draw_line(Vector2(-2.0, old.size.y * 0.6), Vector2(old.size.x + 2.0, old.size.y * 0.45), UiTheme.INK_COST, 1.4, true))
			add_child(old)
			move_child(old, value.get_index())
		if old != null:
			old.text = was
			old.visible = was != ""
		value.text = text
		value.visible = true
		Pen.tint(value, color)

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
	## Inny kolor napisu istniejącej kontrolki. Nadpisanie motywu przelicza jej rozmiar także wtedy, gdy kolor jest ten sam, stąd warunek.
	static func tint(c: Control, color: Color) -> void:
		if not c.has_theme_color_override("font_color") or c.get_theme_color("font_color") != color:
			c.add_theme_color_override("font_color", color)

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

## Etykieta w świecie (SUPPLY_CLARITY_PLAN.md §2a, Z5) — jeden szablon dla gniazd broni w imadle (ARMS), czynności na stole konserwacji (K5)
## i przedmiotów na blacie ławy (zaopatrzenie): ciemne pole z ramką 1 px, wybrana w kolorze lampy, krój nagłówków; linia do punktu na
## modelu z kropką; czerwona kropka alarmu w prawym górnym rogu (pilna czynność, zapas 0).
const LABEL_FONT := 15                       ## rozmiar napisu etykiety nad modelem (nakładka bez skali karty)
const LABEL_LINE := Color(0.77, 0.69, 0.44, 0.65)
const LABEL_PIN := Color(0.93, 0.69, 0.3)
const LABEL_THICK := 1.6

static func world_label(b: Button, selected: bool) -> void:
	if not _label_boxes.has(selected):
		_label_boxes[selected] = [0.62, 0.78].map(func(dark: float) -> StyleBoxFlat:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.02, 0.02, 0.02, dark)
			sb.border_color = UiTheme.ACCENT if selected else Color(UiTheme.TEXT, 0.7)
			sb.set_border_width_all(1)
			sb.content_margin_left = 5
			sb.content_margin_right = 5
			return sb)
	b.begin_bulk_theme_override()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, _label_boxes[selected][int(st == "hover")])
	b.add_theme_font_override("font", UiTheme.heading_font())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, UiTheme.ACCENT if selected else UiTheme.TEXT)
	b.end_bulk_theme_override()
	b.set_meta("lit", selected)

static var _label_boxes := {}                ## wybrana? → [tło zwykłe, tło z najechaniem], wspólne dla wszystkich etykiet

## Następna etykieta nakładki `rows` nad stanowiskiem: napis, kolor lampy przy wybranej, czerwona kropka przy `alert`, a klik woła `pick`.
## Zmiana wyboru gasi jedną etykietę i zapala drugą; budowanie całego rzędu od nowa kosztowało tyle, co krok karty.
static func put_label(rows: RowPool, text: String, lit: bool, pick := Callable(), alert := false) -> Button:
	var b := rows.take(&"label", _new_label) as Button
	b.text = text
	if bool(b.get_meta("lit", not lit)) != lit:
		world_label(b, lit)
	b.set_meta("pick", pick)
	label_dot(b, alert)
	return b

static func _new_label() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", LABEL_FONT)
	b.pressed.connect(func() -> void:
		var pick: Callable = b.get_meta("pick")
		if pick.is_valid():
			pick.call())
	return b

## Czerwona kropka alarmu na etykiecie w świecie; `on` = false chowa. Położenie: prawy górny róg.
static func label_dot(b: Button, on: bool) -> void:
	var dot := b.get_node_or_null("AlertDot") as Control
	if dot == null and on:
		dot = Control.new()
		dot.name = "AlertDot"
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.draw.connect(func() -> void:
			dot.draw_circle(Vector2.ZERO, 5.0, Color(0, 0, 0, 0.7))
			dot.draw_circle(Vector2.ZERO, 3.8, UiTheme.DANGER))
		b.add_child(dot)
	if dot != null:
		dot.visible = on
		dot.position = Vector2(b.size.x - 1.0, 1.0)

## Czy etykieta ma zapaloną kropkę alarmu.
static func has_dot(b: Button) -> bool:
	return b.has_node("AlertDot") and (b.get_node("AlertDot") as Control).visible

## Linia od etykiety (`to`) do punktu na modelu (`anchor`) z kropką w punkcie.
static func draw_label_line(ci: CanvasItem, anchor: Vector2, to: Vector2, thick := LABEL_THICK) -> void:
	ci.draw_line(anchor, to, LABEL_LINE, thick, true)
	ci.draw_circle(anchor, 2.0 * maxf(1.0, thick), LABEL_PIN)

## Wymiary bocznej zakładki kartoteki (przed skalą UI) — lista broni ARMS i lista przedmiotów zaopatrzenia ławy (SUPPLY_CLARITY_PLAN.md §2a).
## Napisy mają font StationKit.CARD_MIN_PT (11 pt, linia 16 j.; STATION_UX_PLAN.md S0) — wysokość i pozycje liczone pod niego.
const TAB_SIZE := Vector2(94, 56)            ## przycisk zakładki; podpis stanu nie dotyka dolnej ramki
const TAB_ICON := Rect2(14, 3, 76, 20)       ## miniatura (broń, przedmiot)
const TAB_NAME := Vector2(14, 22)            ## nazwa — atrament
const TAB_STATE := Vector2(14, 37)           ## stan — przygaszony atrament

## Przycisk jako boczna zakładka kartoteki: tło rysuje SideTab (pod napisami), styl przycisku przezroczysty. Zwraca tło (meta „tab”).
static func side_tab(b: Button, lit: bool) -> SideTab:
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var tab := SideTab.new(lit)
	b.add_child(tab)
	b.move_child(tab, 0)
	b.set_meta("tab", tab)
	return tab

## Boczna zakładka kartoteki (E4): broń na ławie — wybrana w kolorze kartki i wysunięta, pozostałe ciemniejsze. Rysowana pod napisami
## przycisku.
class SideTab extends Control:
	var lit := false
	func _init(on := false) -> void:
		lit = on
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	func set_lit(on: bool) -> void:
		if on != lit:
			lit = on
			queue_redraw()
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
	var role_tag: Label                                     ## rola części (BENCH_CLARITY_PLAN.md C1): „CELNOŚĆ” w ramce obok nazwy; schowana — bez roli
	var _line: HBoxContainer
	var _no: Label
	var _name: Label
	var _notes: Array[Label] = []
	var _status: Label
	func _init(pos: int, name: String, notes: Array, status: String, status_col: Color, on: bool, role := "") -> void:
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(0, 19)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_line = HBoxContainer.new()
		_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_line.add_theme_constant_override("separation", 6)
		_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_line.offset_left = 3
		_line.offset_right = -3
		add_child(_line)
		_no = _cell(Pen.typed("", 8))
		_no.custom_minimum_size.x = 12
		_name = _cell(Pen.typed("", 8))
		_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_name.size_flags_stretch_ratio = 1.1
		_name.clip_text = true
		_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		role_tag = _cell(Pen.typed("", 7, UiTheme.INK_MUTED))
		role_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		role_tag.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # już przetłumaczone („RANGE” to też klucz „STRZELNICA”)
		var frame := StyleBoxFlat.new()
		frame.bg_color = Color(0, 0, 0, 0)
		frame.border_color = Color(UiTheme.INK_MUTED, 0.8)
		frame.set_border_width_all(1)
		frame.content_margin_left = 3
		frame.content_margin_right = 3
		role_tag.add_theme_stylebox_override("normal", frame)
		_status = _cell(Pen.typed("", 8))
		_light(on)
		put(pos, name, notes, status, status_col, on, role)
	## Wpisuje w wiersz inną pozycję zamówienia. Nic z poprzedniej nie zostaje: kolory, zmiany, rola i zaznaczenie ustawiane są od nowa.
	func put(pos: int, name: String, notes: Array, status: String, status_col: Color, on: bool, role := "") -> void:
		if on != lit:
			_light(on)
		_no.text = "»" if on else "%d." % pos
		Pen.tint(_no, UiTheme.INK if on else UiTheme.INK_MUTED)
		_name.text = name
		role_tag.text = role
		role_tag.visible = role != ""
		while _notes.size() < notes.size():
			var l := _cell(Pen.hand("", 8))
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			_line.move_child(l, _status.get_index())
			_notes.append(l)
		for i in _notes.size():
			_notes[i].visible = i < notes.size()
			_notes[i].text = String(notes[i][0]) if i < notes.size() else ""
			if i < notes.size():
				Pen.tint(_notes[i], notes[i][1])
		_status.text = status
		Pen.tint(_status, status_col)
	func _cell(l: Label) -> Label:
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size_flags_vertical = Control.SIZE_FILL
		_line.add_child(l)
		return l
	static var _boxes := {}                                 ## zaznaczony → [zwykła, pod kursorem]; ramki wspólne dla wszystkich wierszy
	func _light(on: bool) -> void:
		lit = on
		if _boxes.is_empty():
			var picked := Cursor.box(true, false, 0.0, 0.0, 0.0)      # STATION_UX_PLAN.md S0 (U3): wybrany jak każdy wiersz kart — kreska i ramka atramentu
			var plain: Array = [0.0, 0.55].map(func(a: float) -> StyleBoxFlat:
				var b := StyleBoxFlat.new()
				b.bg_color = Color(UiTheme.PAPER_SEL, a)
				b.border_color = Color(UiTheme.PAPER_EDGE, 0.7)
				b.border_width_bottom = 1
				return b)
			_boxes = {true: [picked, picked], false: plain}
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, _boxes[on][1 if st == "hover" else 0])
