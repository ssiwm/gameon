extends Control
## Podpisy części broni rozłożonej w kadrze pracy (strip_view.gd, STRIP_VIEW_PLAN.md D2): nazwa pod każdą częścią z cienką kreską, w lewym
## górnym rogu broń i liczba części. Część w robocie i wybrana w oględzinach — kolor lampy, wyczyszczona — zieleń. Przy lufie i sprężynie
## powrotnej zużycie z profilu (te same liczby co karta), przy wymianie lufy — co się zmienia. [V] chowa nazwy (`StripView.names_on`),
## część w robocie i wybrana zostają podpisane. Położenia z rzutu kadru kamery (StationShot.project), więc napisy trzymają się części.

const StripView := preload("res://scripts/strip_view.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")

const SIZE := 7.0                             ## px na 360 linii ekranu — 14 px w 720p, 21 px w 1080p
const SIZE_NOW := 8.0
const SIZE_NOTE := 6.5
const SIZE_TITLE := 18.0
const DUE := Color(1.0, 0.52, 0.38)           ## zużycie od progu wymiany
const MARGIN := 3.0
const BAR_TOP := 0.895                        ## góra paska klawiszy i faz (ułamek wysokości ekranu)

var view: StripView
var title := ""
var notes := {}                               ## część → [[tekst, kolor], …] pod nazwą
var fr := {}
var _font: Font
var _bold: Font
var _head: Font

func _init() -> void:
	name = "StripLabels"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

func _ready() -> void:
	_font = UiTheme._file_font(UiTheme.FONT_BODY)
	_bold = UiTheme._file_font(UiTheme.FONT_BODY_BOLD)
	_head = UiTheme.display_font(700)
	if _font == null:
		_font = get_theme_default_font()
	if _bold == null:
		_bold = _font

## Klatka: `v` — widok (null chowa podpisy), `frame` — kadr kamery, `gun` — nazwa broni, `under` — dopiski pod nazwami.
func present(v: StripView, frame: Dictionary, gun: String, under: Dictionary) -> void:
	view = v
	visible = v != null and v.shown() and size.y > 0.0
	if not visible:
		return
	fr = frame
	title = gun
	notes = under
	queue_redraw()

## Skala napisów: px panelu na jedną z 360 linii.
func unit() -> float:
	return size.y / 360.0

func screen(p: Vector3) -> Vector2:
	var q := StationShot.project(p, fr, size.x / maxf(size.y, 1.0))
	return Vector2((q.x + 1.0) * 0.5 * size.x, (1.0 - q.y) * 0.5 * size.y)

## Napisy do narysowania: [{id, text, rect (px, z dopiskami), at, tag, state, a, lines, from, to — kreska do części}] — rysuje je `_draw`, a test sprawdza, że żadne dwa
## się nie nakładają i żaden nie wychodzi poza ekran.
func layout() -> Array:
	var out: Array = []
	if view == null:
		return out
	var u := unit()
	var k := float(view.data.get("tag_scale", 1.0))               # gęsty układ karabinu — mniejsze nazwy
	for l in view.labels():
		var hot: bool = String(l["state"]) in ["now", "sel"]
		if not hot and not StripView.names_on:
			continue
		var px := int((SIZE_NOW if hot else SIZE) * u * k)
		var f := _bold if hot else _font
		var tag := screen(l["tag"])
		var w := f.get_string_size(String(l["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var h := float(px)
		var lines: Array = notes.get(String(l["id"]), [])
		for n in lines:
			w = maxf(w, _font.get_string_size(String(n[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, int(SIZE_NOTE * u)).x)
			h += (SIZE_NOTE + 1.5) * u
		if tag.x < -w * 0.4 or tag.x > size.x + w * 0.4 or tag.y < 0.0 or tag.y > size.y + h:
			continue                                              # przybliżenie w oględzinach: część poza kadrem
		tag.x = clampf(tag.x, w * 0.5 + MARGIN * u, size.x - w * 0.5 - MARGIN * u)
		if view.zoomed and not hot and tag.y + h > size.y * BAR_TOP:
			continue                                              # sąsiad zasłonięty paskiem klawiszy
		if view.zoomed and hot:
			tag.y = minf(tag.y, size.y * BAR_TOP - MARGIN * u - h + px * 0.78)     # zbliżenie: nazwa nad paskiem klawiszy, nie pod nim
		var at := screen(l["at"])
		var rect := Rect2(tag.x - w * 0.5, tag.y - px * 0.78, w, h)
		var to := Vector2(tag.x, tag.y + 2.0 * u + h - px if tag.y < at.y else tag.y - px * 0.86)     # od dopisków, nie przez nie
		var from := at.lerp(to, 0.55)
		if (to.y - from.y) * (at.y - tag.y) > 0.0:
			from = to                                             # część na wysokości dopisków — bez kreski
		out.append({"id": l["id"], "text": l["text"], "rect": rect, "at": at, "tag": tag, "from": from, "to": to,
			"state": l["state"], "a": float(l["a"]), "lines": lines, "px": px, "font": f})
	for l in out:
		if l["from"] == l["to"]:
			continue
		for o in out:
			if crosses(l, o["rect"]):
				l["from"] = l["to"]                               # wąski ekran, długie nazwy: bez kreski przez cudzy napis
	return out

## Kreska od nazwy do części przechodzi przez napis.
static func crosses(l: Dictionary, r: Rect2) -> bool:
	var from: Vector2 = l["from"]
	var to: Vector2 = l["to"]
	var g := r.grow(-1.0)
	if maxf(from.x, to.x) < g.position.x or minf(from.x, to.x) > g.end.x or maxf(from.y, to.y) < g.position.y or minf(from.y, to.y) > g.end.y:
		return false                                             # prawie każda para: bez tego 57 podpisów to 68 tys. prób na klatkę
	for i in 21:
		if g.has_point(from.lerp(to, i / 20.0)):
			return true
	return false

func _draw() -> void:
	if view == null or not view.shown():
		return
	var u := unit()
	for l in layout():
		var c: Color = {"now": UiTheme.ACCENT, "sel": UiTheme.ACCENT, "done": UiTheme.OK}.get(l["state"], UiTheme.TEXT)
		c.a = float(l["a"])
		var tag: Vector2 = l["tag"]
		draw_line(l["from"], l["to"], Color(c, 0.42 * c.a), maxf(1.0, 0.4 * u), true)
		_text(l["font"], tag, String(l["text"]), int(l["px"]), c)
		var y := tag.y
		for n in l["lines"]:
			y += (SIZE_NOTE + 1.5) * u
			_text(_font, Vector2(tag.x, y), String(n[0]), int(SIZE_NOTE * u), Color(n[1], c.a))
	var k := smoothstep(0.5, 1.0, view.k)
	var x := 16.0 * u
	draw_string_outline(_head, Vector2(x, 26.0 * u), title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(SIZE_TITLE * u), int(2.0 * u), Color(0.0, 0.0, 0.0, 0.6 * k))
	draw_string(_head, Vector2(x, 26.0 * u), title, HORIZONTAL_ALIGNMENT_LEFT, -1, int(SIZE_TITLE * u), Color(UiTheme.TEXT, k))
	var sub := tr("%d parts") % view.count() if view.swap_new == "" and view.swap_old == "" else ""
	if view.mode == "look" and view.sel != "":
		sub = view.label_of(view.sel)
	_line(_font, Vector2(x, 36.0 * u), sub, int(SIZE * u), Color(UiTheme.MUTED, k))

func _line(f: Font, p: Vector2, t: String, px: int, c: Color) -> void:
	draw_string_outline(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, maxi(2, px / 6), Color(0.0, 0.0, 0.0, 0.7 * c.a))
	draw_string(f, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, px, c)

func _text(f: Font, p: Vector2, t: String, px: int, c: Color) -> void:
	_line(f, p - Vector2(f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, 0.0), t, px, c)

# ---------------------------------------------------------------- oględziny ([C] na karcie konserwacji)

## Klawisz albo przycisk pada w oględzinach: strzałki / WASD — część, [ENTER] — przybliżenie, [C] / [ESC] — koniec. Zwraca false, gdy
## oględziny mają się skończyć.
func key(event: InputEvent) -> bool:
	if event.is_action_pressed("menu_back") or event.is_action_pressed("menu_inspect"):
		if view != null and view.zoomed and event.is_action_pressed("menu_back"):
			view.zoomed = false                                  # [ESC] najpierw oddala
			return true
		return false
	if view == null:
		return true
	for d in [["menu_left", Vector2.LEFT], ["menu_right", Vector2.RIGHT], ["menu_up", Vector2.DOWN], ["menu_down", Vector2.UP]]:
		if event.is_action_pressed(String(d[0])):
			view.step(d[1])                                      # układ części ma y w górę
			Audio.play("ui_click", Audio.BUS_UI, -14.0)
			return true
	if event.is_action_pressed("menu_accept") and view.sel != "":
		view.zoomed = not view.zoomed
	return true

## Mysz w oględzinach: najazd wybiera część, przeciąganie ją obraca, kółko przybliża.
func mouse(event: InputEventMouse) -> void:
	if view == null:
		return
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		if (m.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			view.rotate_sel(Vector2(m.relative.x * 0.01, m.relative.y * 0.008))
		elif not view.zoomed:
			var n := view.pick(get_local_mouse_position(), fr, size)
			if n != "":
				view.select(n)
	elif event is InputEventMouseButton and event.is_pressed():
		var b := (event as InputEventMouseButton).button_index
		if b == MOUSE_BUTTON_WHEEL_UP and view.sel != "":
			view.zoomed = true
		elif b == MOUSE_BUTTON_WHEEL_DOWN:
			view.zoomed = false
		elif b == MOUSE_BUTTON_LEFT and not view.zoomed:
			view.select(view.pick(get_local_mouse_position(), fr, size))

## Prawa gałka pada obraca wybraną część.
func pad_turn(delta: float) -> void:
	var g := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if view != null and g.length() > 0.25:
		view.rotate_sel(Vector2(g.x * 2.2, g.y * 1.6) * delta)
