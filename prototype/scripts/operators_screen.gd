extends Control
## Ekran OPERATORZY (PROFILES_PLAN.md E3, D3): karty postaci tego komputera (do Characters.MAX) — kryptonim, miniatura wyglądu, poziom,
## następna misja kampanii, złom, czas gry, ostatnia gra; aktywna ma znacznik. Klik / [Enter] na karcie wybiera postać (Characters.activate:
## przeładowanie kampanii, profilu, rzeczy gracza i trudności) i wraca do menu; wolne miejsce albo NOWY OPERATOR otwiera kreator,
## ZMIEŃ NAZWĘ — okno kryptonimu dla zaznaczonej karty, WSTECZ / [Esc] zamyka.
##
## Kreator (D2, D3): kryptonim (2–16 znaków, Characters.validate_name) z „LOSUJ” z puli w klimacie radia (pierwsza propozycja: nazwa
## Steam), wybór sylwetki (płeć, strój Scavenger z L1 — reszta wyglądu w szafce w kryjówce). Pierwsze uruchomienie (postać z migracji albo
## świeża instalacja, `needs_name`) otwiera kreator bez „ANULUJ”.
##
## Reset i usuwanie (E4, D4): RESETUJ — nowa kampania albo reset operatora, USUŃ — cała postać. Okno pokazuje, co przepada, a co
## zostaje (liczby z zapisu), i wymaga przytrzymania przycisku (2 s reset, 3 s usunięcie; mysz albo [Enter] / przycisk pada). Przed każdą
## operacją kopia (Characters, `_trash/`), COFNIJ przywraca ostatnią. Usunięcie ostatniej postaci zostawia pustą i otwiera kreator.
##
## Współrzędne w pikselach makiety 1280×720 (korzeń skalowany jak w main_menu.gd).

signal closed

const UiTheme := preload("res://scripts/ui_theme.gd")
const W := preload("res://scripts/ui_widgets.gd")
const Look := preload("res://scripts/look.gd")
const ProfileScript := preload("res://scripts/profile.gd")
const Level := preload("res://scripts/level.gd")

## Losowe kryptonimy (D2): zwierzęta, ptaki i zjawiska nocy — krótkie, czytelne przez radio.
const CALLSIGNS := ["Sowa", "Iskra", "Wilk", "Kruk", "Ryś", "Jastrząb", "Borsuk", "Lis", "Grot", "Szron", "Popiół", "Zmierzch", "Sęp",
	"Żbik", "Kos", "Puszczyk", "Bies", "Mróz", "Cień", "Echo", "Trzask", "Szum", "Dzik", "Nietoperz", "Grom", "Mgła", "Kaczor", "Bury"]
const CARD := Vector2(352, 214)
const ERR_TEXT := {
	"short": "At least 2 characters",
	"long": "At most 16 characters",
	"chars": "Letters, digits, space, - and _ only",
	"taken": "Another operator already uses this callsign",
	"limit": "No free slot — 6 operators at most",
}

## Nazwa Steam do pierwszej propozycji kryptonimu (ustawia main.gd); pusta Callable / "" = bez Steama.
var steam_name := Callable()

var _root: Control
var _grid: GridContainer
var _foot: HBoxContainer
var _cards: Array = []
var _focus_id := ""
var _new_btn: Button
var _rename_btn: Button
var _back_btn: Button
var _dlg: PanelContainer
var _dlg_dim: ColorRect               ## przyciemnienie listy pod oknem kryptonimu (okno modalne)
var _dlg_title: Label
var _dlg_edit: LineEdit
var _dlg_err: Label
var _dlg_look_row: HBoxContainer
var _dlg_face_row: HBoxContainer
var _dlg_cancel: Button
var _dlg_ok: Button
var _dlg_mode := ""                   ## "new" / "rename" / "first"
var _dlg_id := ""
var _gender := 0
var _face := 0
var _gender_tiles: Array = []
var _gender_pics: Array = []
var _face_btns: Array = []
var _reset_btn: Button
var _delete_btn: Button
var _undo_btn: Button
var _note: Label                      ## wynik ostatniej operacji (reset / usunięcie) nad przyciskami
var _act: PanelContainer              ## okno resetu / usuwania
var _act_title: Label
var _act_modes: HBoxContainer
var _act_mode_btns: Array = []
var _act_lose: VBoxContainer
var _act_keep: VBoxContainer
var _act_hold: Button
var _act_kind := ""                   ## "campaign" / "character" / "delete"
var _act_id := ""
const HOLD_RESET := 2.0
const HOLD_DELETE := 3.0
const OP_NOTE := {"campaign": "New campaign for %s", "character": "%s reset", "delete": "%s deleted"}

## Przycisk z przytrzymaniem: `confirmed` dopiero po `hold_time` s trzymania (mysz albo ui_accept); puszczenie albo utrata fokusu zeruje.
class HoldButton extends Button:
	signal confirmed
	var hold_time := 2.0
	var _t := 0.0
	var _down := false
	func _ready() -> void:
		button_down.connect(func() -> void: _down = true)
		button_up.connect(_cancel)
		focus_exited.connect(_cancel)
	func _cancel() -> void:
		_down = false
		_t = 0.0
		queue_redraw()
	func _process(delta: float) -> void:
		if not _down or disabled:
			return
		_t += delta
		queue_redraw()
		if _t >= hold_time:
			_cancel()
			confirmed.emit()
	func _draw() -> void:
		if _t > 0.0:
			var UT := preload("res://scripts/ui_theme.gd")
			var k := clampf(_t / hold_time, 0.0, 1.0)
			draw_rect(Rect2(0, 0, size.x * k, size.y), Color(UT.DANGER, 0.35))
			draw_rect(Rect2(0, size.y - 4.0, size.x * k, 4.0), UT.DANGER)

## Karta postaci: panel z fokusem (pad, klawiatura, mysz); `pressed` przy kliknięciu albo ui_accept.
class Card extends PanelContainer:
	signal pressed
	var id := ""
	var active := false
	var marked := false                ## tej postaci dotyczą przyciski pod listą, gdy fokus jest już na nich
	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		clip_contents = true
	func _ready() -> void:
		_restyle()
	func _notification(what: int) -> void:
		if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT:
			_restyle()
		elif what == NOTIFICATION_MOUSE_ENTER and is_visible_in_tree():
			grab_focus()
	func _gui_input(e: InputEvent) -> void:
		if (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or e.is_action_pressed("ui_accept"):
			pressed.emit()
			accept_event()
	func _restyle() -> void:
		var UT := preload("res://scripts/ui_theme.gd")
		var sb := StyleBoxFlat.new()
		sb.bg_color = UT.TILE_BG_SEL if has_focus() else Color(0.043, 0.047, 0.043, 0.92)
		sb.border_color = UT.DANGER if has_focus() or marked else (UT.TEXT if active else UT.LINE)
		sb.set_border_width_all(2 if has_focus() or active or marked else 1)
		sb.content_margin_left = 12
		sb.content_margin_right = 14
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		add_theme_stylebox_override("panel", sb)

## Miniatura sylwetki z renderu modelu 3D (art/portraits/look_<płeć>_<strój>.png), stopami na dole, z wybraną paletą kolorów.
class Portrait extends Control:
	var tex: Texture2D
	var _img: TextureRect
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_img = TextureRect.new()
		_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_img.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		add_child(_img)
	func set_code(c: int) -> void:
		var L := preload("res://scripts/look.gd")
		var path := L.portrait_path(c)
		tex = load(path) as Texture2D if ResourceLoader.exists(path) else null
		_img.texture = tex
		_img.material = L.portrait_material(c)
		_layout()
		queue_redraw()
	func _notification(what: int) -> void:
		if what == NOTIFICATION_RESIZED:
			_layout()
	func _layout() -> void:
		if _img == null or tex == null:
			return
		var ts := tex.get_size()
		var s := minf(size.x / maxf(ts.x, 1.0), size.y / maxf(ts.y, 1.0))
		var w := ts * s
		_img.position = Vector2((size.x - w.x) * 0.5, size.y - w.y)
		_img.size = w
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.03))

func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.012, 0.014, 0.012, 0.94)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_root = Control.new()
	add_child(_root)
	var head := VBoxContainer.new()
	head.position = Vector2(88, 52)
	head.add_theme_constant_override("separation", 4)
	head.add_child(W.mono("SQUAD ROSTER", 13, UiTheme.MUTED, 0.34))
	head.add_child(W.stencil("OPERATORS", 54, Color("d9d4c3"), 0.02, HORIZONTAL_ALIGNMENT_LEFT, 900))
	_root.add_child(head)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.position = Vector2(88, 168)
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 20)
	_root.add_child(_grid)
	var foot := HBoxContainer.new()
	foot.position = Vector2(88, 640)
	foot.add_theme_constant_override("separation", 16)
	_root.add_child(foot)
	_foot = foot
	_new_btn = _button(foot, "NEW OPERATOR", "primary", func() -> void: _open_dialog("new", ""))
	_rename_btn = _button(foot, "RENAME", "", func() -> void:
		if _focus_id != "" and Characters.has(_focus_id):
			_open_dialog("rename", _focus_id))
	_reset_btn = _button(foot, "RESET", "", func() -> void:
		if _focus_id != "" and Characters.has(_focus_id):
			_open_action("campaign", _focus_id))
	_delete_btn = _button(foot, "DELETE", "danger", func() -> void:
		if _focus_id != "" and Characters.has(_focus_id):
			_open_action("delete", _focus_id))
	_undo_btn = _button(foot, "UNDO", "", _undo)
	_back_btn = _button(foot, "BACK", "", close)
	_note = W.mono("", 13, UiTheme.ACCENT, 0.06)
	_note.position = Vector2(88, 612)
	_root.add_child(_note)
	_build_dialog()
	_build_action()
	get_viewport().size_changed.connect(_fit)
	visible = false
	_fit()

func _button(parent: Control, text: String, kind: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	W.style_button(b, kind, 18)
	b.pressed.connect(func() -> void:
		Audio.play("ui_click", Audio.BUS_UI, -10.0)
		action.call())
	parent.add_child(b)
	return b

func _fit() -> void:
	var vp := get_viewport_rect().size
	var k := minf(vp.x / 1280.0, vp.y / 720.0)
	_root.scale = Vector2(k, k)
	_root.size = vp / k
	_root.position = (vp - Vector2(1280, 720) * k) * 0.5
	size = vp

## Pokazuje listę (fokus na aktywnej postaci).
func open() -> void:
	visible = true
	_dlg.visible = false
	_act.visible = false
	_note.text = ""
	_rebuild()

## Kreator przy pierwszym uruchomieniu: postać z migracji albo świeża czeka na kryptonim; bez „ANULUJ”.
func open_creator_first_run() -> void:
	visible = true
	_rebuild()
	_open_dialog("first", Characters.active_id)

func close() -> void:
	if _dlg.visible and _dlg_mode == "first":
		return
	# po usunięciu ostatniej została pusta postać: COFNIJ jest jeszcze na ekranie, a wyjście prosi o kryptonim (jak pierwsze uruchomienie)
	if Characters.active_id != "" and bool(Characters.meta(Characters.active_id)["needs_name"]):
		_open_dialog("first", Characters.active_id)
		return
	visible = false
	closed.emit()

func _unhandled_input(e: InputEvent) -> void:
	if not visible:
		return
	if e.is_action_pressed("ui_cancel"):
		if _act.visible:
			_act.visible = false
			_rebuild()
		elif _dlg.visible and _dlg_mode != "first":
			_dlg.visible = false
			_rebuild()
		elif not _dlg.visible:
			close()
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- karty

func _rebuild() -> void:
	for c in _grid.get_children():
		c.queue_free()
	_cards.clear()
	var focus_card: Control = null
	for m in Characters.list():
		var sm: Dictionary = Characters.summary(String(m["id"]))
		var card := _card(sm)
		_grid.add_child(card)
		_cards.append(card)
		if String(sm["id"]) == (_focus_id if Characters.has(_focus_id) else Characters.active_id):
			focus_card = card
	if Characters.count() < Characters.MAX:
		var free := Card.new()
		free.custom_minimum_size = CARD
		var v := VBoxContainer.new()
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(W.stencil("+", 46, UiTheme.MUTED, 0.0, HORIZONTAL_ALIGNMENT_CENTER))
		v.add_child(W.mono("NEW OPERATOR", 13, UiTheme.MUTED, 0.2, HORIZONTAL_ALIGNMENT_CENTER))
		free.add_child(v)
		free.pressed.connect(func() -> void: _open_dialog("new", ""))
		_grid.add_child(free)
		_cards.append(free)
	# w górę z pierwszego rzędu → przyciski pod listą: droga w dół prowadzi przez drugi rząd i zmieniałaby zaznaczoną postać
	for i in mini(_grid.columns, _cards.size()):
		(_cards[i] as Card).focus_neighbor_top = (_cards[i] as Card).get_path_to(_rename_btn)
	_mark_target()
	_new_btn.disabled = Characters.count() >= Characters.MAX
	_undo_btn.visible = Characters.can_undo()
	if focus_card != null or not _cards.is_empty():
		_focus_card.call_deferred(focus_card if focus_card != null else _cards[0])

## Fokus na karcie, o ile w tej samej klatce nie otworzyło się nad nią okno (kreator przy pierwszym uruchomieniu).
func _focus_card(card: Control) -> void:
	if is_instance_valid(card) and card.is_inside_tree() and not _dlg.visible and not _act.visible:
		card.grab_focus()

func _card(sm: Dictionary) -> Card:
	var card := Card.new()
	card.id = String(sm["id"])
	card.active = card.id == Characters.active_id
	card.custom_minimum_size = CARD
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var pic := Portrait.new()
	pic.custom_minimum_size = Vector2(96, 188)
	pic.set_code(int(sm["look"]))
	row.add_child(pic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 5)
	row.add_child(v)
	var cs := String(sm["name"])
	var nm := W.stencil(cs if cs != "" else tr("UNNAMED"), 22, Color("f1ecdc") if cs != "" else UiTheme.MUTED, 0.02)
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.clip_text = true
	v.add_child(nm)
	var lv := ProfileScript.level_of(int(sm["xp"]))
	v.add_child(_line(tr("LV %d  ·  %d XP") % [lv, int(sm["xp"])], UiTheme.ACCENT if card.active else UiTheme.TEXT))
	v.add_child(W.hairline(UiTheme.LINE))
	v.add_child(_kv("NEXT", _next_mission(sm["cleared"] as Array)))
	v.add_child(_kv("SCRAP", str(int(sm["bank"]))))
	v.add_child(_kv("PLAYED", _duration(float(sm["play_time"]))))
	v.add_child(_kv("LAST", Time.get_date_string_from_unix_time(int(sm["last_played"])) if int(sm["last_played"]) > 0 else "—"))
	if card.active:
		var tag := _line(tr("ACTIVE"), UiTheme.OK)
		v.add_child(tag)
	card.pressed.connect(func() -> void: _pick(card.id))
	card.focus_entered.connect(func() -> void:
		_focus_id = card.id
		_mark_target())
	return card

## Ramka na karcie, której dotyczą ZMIEŃ NAZWĘ, RESETUJ i USUŃ — na padzie fokus jest wtedy na przycisku, nie na karcie.
func _mark_target() -> void:
	for c: Card in _cards:
		if c.marked != (c.id != "" and c.id == _focus_id):
			c.marked = not c.marked
			c._restyle()

## Okno nad listą przejmuje też fokus: bez tego D-pad schodził z niego na karty i przyciski pod przyciemnieniem.
func _hold_focus() -> void:
	var modal := _dlg.visible or (_act != null and _act.visible)
	for c: Control in [_grid, _foot]:
		c.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if modal else Control.FOCUS_BEHAVIOR_INHERITED

func _line(text: String, col: Color) -> Label:
	var l := W.mono(text, 12, col, 0.06)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	return l

func _kv(key: String, val: String) -> HBoxContainer:
	var r := HBoxContainer.new()
	var k := W.mono(key, 11, UiTheme.MUTED, 0.12)
	k.custom_minimum_size = Vector2(62, 0)
	r.add_child(k)
	var v := _line(val, UiTheme.TEXT)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(v)
	return r

## Następna misja kampanii postaci: pierwsza z Level.CAMPAIGN, której drużyna tej postaci jeszcze nie przeszła.
func _next_mission(cleared: Array) -> String:
	for id in Level.CAMPAIGN:
		if not cleared.has(id):
			var path := "res://scripts/maps/%s.gd" % id
			var s = load(path) if ResourceLoader.exists(path) else null
			return tr(String(s.TITLE)).replace("  ", " ") if s != null else String(id)
	return tr("ZONE I CLEARED")

func _duration(sec: float) -> String:
	var mins := int(sec / 60.0)
	if mins < 60:
		return tr("%d min") % mins
	return tr("%d h %02d min") % [mins / 60, mins % 60]

func _pick(id: String) -> void:
	Audio.play("ui_click", Audio.BUS_UI, -10.0)
	if id != Characters.active_id:
		Characters.activate(id)
	close()

# ---------------------------------------------------------------- okno kryptonimu (kreator / zmiana nazwy)

func _build_dialog() -> void:
	_dlg_dim = ColorRect.new()
	_dlg_dim.color = Color(0, 0, 0, 0.72)
	_dlg_dim.position = Vector2(-640, -360)
	_dlg_dim.size = Vector2(2560, 1440)
	_dlg_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_dlg_dim)
	_dlg = PanelContainer.new()
	_dlg.visibility_changed.connect(func() -> void:
		_dlg_dim.visible = _dlg.visible
		_hold_focus())
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("0b0c0b")
	sb.border_color = UiTheme.TEXT
	sb.set_border_width_all(1)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	_dlg.add_theme_stylebox_override("panel", sb)
	_dlg.custom_minimum_size = Vector2(600, 0)
	_dlg.position = Vector2(340, 108)
	_root.add_child(_dlg)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_dlg.add_child(v)
	_dlg_title = W.stencil("", 30, Color("f1ecdc"), 0.02)
	v.add_child(_dlg_title)
	v.add_child(W.mono("CALLSIGN", 12, UiTheme.MUTED, 0.22))
	var er := HBoxContainer.new()
	er.add_theme_constant_override("separation", 10)
	v.add_child(er)
	_dlg_edit = LineEdit.new()
	W.style_edit(_dlg_edit, 20)
	_dlg_edit.max_length = Characters.NAME_MAX
	_dlg_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dlg_edit.text_changed.connect(func(_t: String) -> void: _dlg_err.text = "")
	W.pad_text_input(_dlg_edit)                     # kryptonim z pada: klawiatura ekranowa Steama (E7)
	_dlg_edit.text_submitted.connect(func(_t: String) -> void: _confirm())
	er.add_child(_dlg_edit)
	_button(er, "RANDOM", "", func() -> void:
		_dlg_edit.text = _random_name()
		_dlg_err.text = "")
	_dlg_err = W.mono("", 12, UiTheme.DANGER, 0.04)
	_dlg_err.custom_minimum_size = Vector2(0, 16)
	v.add_child(_dlg_err)
	_dlg_look_row = HBoxContainer.new()
	_dlg_look_row.add_theme_constant_override("separation", 16)
	v.add_child(_dlg_look_row)
	for g in Look.GENDERS.size():
		var tile := Card.new()
		tile.custom_minimum_size = Vector2(140, 200)
		var pic := Portrait.new()
		pic.set_code(Look.code(g, 0, 0, 0, 0, _face))
		tile.add_child(pic)
		tile.pressed.connect(func() -> void:
			_gender = g
			_mark_gender())
		_dlg_look_row.add_child(tile)
		_gender_tiles.append(tile)
		_gender_pics.append(pic)
	var hint := W.whisper("More outfits unlock with level — change them at the locker in the safe room.", 13, UiTheme.BONE_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(240, 0)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dlg_look_row.add_child(hint)
	_dlg_face_row = HBoxContainer.new()
	_dlg_face_row.add_theme_constant_override("separation", 10)
	var flbl := W.mono("FACE", 12, UiTheme.MUTED, 0.22)
	flbl.custom_minimum_size = Vector2(68, 0)
	flbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dlg_face_row.add_child(flbl)
	for fi in Look.FACES.size():
		var fb := Button.new()
		fb.custom_minimum_size = Vector2(38, 22)
		fb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		fb.pressed.connect(func() -> void:
			Audio.play("ui_click", Audio.BUS_UI, -14.0)
			_face = fi
			_mark_face())
		_dlg_face_row.add_child(fb)
		_face_btns.append(fb)
	v.add_child(_dlg_face_row)
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 16)
	v.add_child(br)
	_dlg_ok = _button(br, "CONFIRM", "primary", _confirm)
	_dlg_cancel = _button(br, "CANCEL", "", func() -> void:
		_dlg.visible = false
		_rebuild())
	_dlg.visible = false

func _open_dialog(mode: String, id: String) -> void:
	if mode == "new" and Characters.count() >= Characters.MAX:
		return
	_dlg_mode = mode
	_dlg_id = id
	_dlg_title.text = tr({"new": "NEW OPERATOR", "rename": "RENAME OPERATOR", "first": "WHO'S ON THE RADIO?"}[mode])
	_dlg_err.text = ""
	var current := String(Characters.meta(id)["name"]) if id != "" else ""
	_dlg_edit.text = current if current != "" else _suggest_name()
	# sylwetka i twarz: nowa postać i świeży profil; postać z postępem zmienia wygląd w szafce w kryjówce
	_dlg_look_row.visible = mode == "new" or (mode == "first" and Profile.xp == 0)
	_dlg_face_row.visible = _dlg_look_row.visible
	_gender = Look.gender_of(Profile.look) if mode == "first" else 0
	_face = Look.face_of(Profile.look) if mode == "first" else 0
	_mark_gender()
	_mark_face()
	_dlg_cancel.visible = mode != "first"
	_dlg.visible = true
	_dlg_edit.call_deferred("grab_focus")
	_dlg_edit.call_deferred("select_all")

func _mark_gender() -> void:
	for i in _gender_tiles.size():
		(_gender_tiles[i] as Card).active = i == _gender
		(_gender_tiles[i] as Card)._restyle()

func _mark_face() -> void:
	for fi in _face_btns.size():
		var fb := _face_btns[fi] as Button
		var sb := StyleBoxFlat.new()
		sb.bg_color = Look.FACES[fi]["swatch"] as Color
		sb.border_color = Color("f1ecdc") if fi == _face else UiTheme.LINE
		sb.set_border_width_all(2 if fi == _face else 1)
		for st in ["normal", "hover", "pressed"]:
			fb.add_theme_stylebox_override(st, sb)
		var ring := StyleBoxFlat.new()                # fokus obok próbki, nie na niej: ramka wybranej twarzy zostaje widoczna
		ring.draw_center = false
		ring.border_color = UiTheme.DANGER
		ring.set_border_width_all(2)
		ring.set_expand_margin_all(4.0)
		fb.add_theme_stylebox_override("focus", ring)
	for g in _gender_pics.size():
		(_gender_pics[g] as Portrait).set_code(Look.code(g, 0, 0, 0, 0, _face))

func _confirm() -> void:
	var text := _dlg_edit.text
	match _dlg_mode:
		"new":
			var err := Characters.validate_name(text)
			if err == "" and Characters.count() >= Characters.MAX:
				err = "limit"
			if err != "":
				_show_err(err)
				return
			var id := Characters.create(text)
			Characters.activate(id)
			Profile.set_look(Look.code(_gender, 0, 0, 0, 0, _face))
			Profile.save()
			_focus_id = id
		"rename", "first":
			var err := Characters.rename(_dlg_id, text)
			if err != "":
				_show_err(err)
				return
			if _dlg_mode == "first" and _dlg_look_row.visible:
				Profile.set_look(Look.code(_gender, 0, 0, 0, 0, _face))
				Profile.save()
			_focus_id = _dlg_id
	Audio.play("ui_confirm", Audio.BUS_UI, -8.0)
	var first := _dlg_mode == "first"
	_dlg.visible = false
	if first or _dlg_mode == "new":
		visible = false
		closed.emit()
		return
	_rebuild()

func _show_err(code: String) -> void:
	_dlg_err.text = tr(String(ERR_TEXT.get(code, code)))
	Audio.play("ui_deny", Audio.BUS_UI, -10.0)

## Pierwsza propozycja: nazwa Steam (po czyszczeniu i jeśli wolna), inaczej losowa z puli.
func _suggest_name() -> String:
	var s := String(steam_name.call()) if steam_name.is_valid() else ""
	s = Characters.display_clean(s)
	if s != "" and Characters.validate_name(s, _dlg_id) == "":
		return s
	return _random_name()

## Losowy wolny kryptonim z puli; gdy wszystkie zajęte — z numerem.
func _random_name() -> String:
	var pool := CALLSIGNS.duplicate()
	pool.shuffle()
	for n in pool:
		if Characters.validate_name(String(n), _dlg_id) == "" and String(n) != _dlg_edit.text:
			return String(n)
	return "%s %d" % [String(pool[0]), randi_range(2, 99)]

# ---------------------------------------------------------------- reset i usuwanie (E4)

func _build_action() -> void:
	_act = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("0b0c0b")
	sb.border_color = UiTheme.BLOOD_LINE
	sb.set_border_width_all(1)
	sb.content_margin_left = 28
	sb.content_margin_right = 28
	sb.content_margin_top = 24
	sb.content_margin_bottom = 24
	_act.add_theme_stylebox_override("panel", sb)
	_act.custom_minimum_size = Vector2(680, 0)
	_act.position = Vector2(300, 120)
	_act.visibility_changed.connect(func() -> void:
		_dlg_dim.visible = _act.visible or _dlg.visible
		_hold_focus())
	_root.add_child(_act)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_act.add_child(v)
	_act_title = W.stencil("", 30, Color("f1ecdc"), 0.02)
	_act_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_act_title.clip_text = true
	v.add_child(_act_title)
	_act_modes = HBoxContainer.new()
	_act_modes.add_theme_constant_override("separation", 12)
	v.add_child(_act_modes)
	for kind in ["campaign", "character"]:
		var b := _button(_act_modes, "NEW CAMPAIGN" if kind == "campaign" else "RESET OPERATOR", "", func() -> void: _set_action(kind))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_act_mode_btns.append(b)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	v.add_child(cols)
	for which in ["lose", "keep"]:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		col.add_child(W.mono("YOU LOSE" if which == "lose" else "YOU KEEP", 12, UiTheme.DANGER if which == "lose" else UiTheme.OK, 0.22))
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 4)
		col.add_child(list)
		cols.add_child(col)
		if which == "lose":
			_act_lose = list
		else:
			_act_keep = list
	var br := HBoxContainer.new()
	br.add_theme_constant_override("separation", 16)
	v.add_child(br)
	_act_hold = HoldButton.new()
	W.style_button(_act_hold, "danger", 18)
	_act_hold.confirmed.connect(_do_action)
	br.add_child(_act_hold)
	_button(br, "CANCEL", "", func() -> void:
		_act.visible = false
		_rebuild())
	_act.visible = false

## Okno dla postaci `id`: "campaign" (z przełącznikiem na reset operatora) albo "delete".
func _open_action(kind: String, id: String) -> void:
	_act_id = id
	_act_modes.visible = kind != "delete"
	_set_action(kind)
	_act.visible = true
	_act_hold.call_deferred("grab_focus")

func _set_action(kind: String) -> void:
	_act_kind = kind
	var sm: Dictionary = Characters.summary(_act_id)
	var cs := String(sm["name"]) if String(sm["name"]) != "" else tr("UNNAMED")
	_act_title.text = (tr("DELETE %s?") if kind == "delete" else tr("RESET %s?")) % cs
	for i in _act_mode_btns.size():
		W.style_button(_act_mode_btns[i], "primary" if ["campaign", "character"][i] == kind else "", 18)
	(_act_hold as HoldButton).hold_time = HOLD_DELETE if kind == "delete" else HOLD_RESET
	_act_hold.text = tr("HOLD TO DELETE") if kind == "delete" else tr("HOLD TO RESET")
	for c in _act_lose.get_children() + _act_keep.get_children():
		c.queue_free()
	var lv := ProfileScript.level_of(int(sm["xp"]))
	var cleared := (sm["cleared"] as Array).size()
	var camp := [tr("Scrap: %d") % int(sm["bank"]), tr("Missions cleared: %d / %d") % [cleared, Level.CAMPAIGN.size()],
		tr("Weapons bought: %d") % int(sm["weapons"]), tr("Weapon parts: %d") % int(sm["parts"]), tr("Samples: %d") % int(sm["samples"])]
	var prof := [tr("Level %d · %d XP") % [lv, int(sm["xp"])], tr("Perks and weapon mastery"), tr("Play time: %s") % _duration(float(sm["play_time"]))]
	var lose: Array = []
	var keep: Array = []
	match kind:
		"campaign":
			lose = camp
			keep = prof + [tr("Callsign and look")]
		"character":
			lose = prof + camp
			keep = [tr("Callsign and look")]
		"delete":
			lose = [tr("Callsign: %s") % cs] + prof + camp
			keep = [tr("A backup copy — UNDO right after")]
	for t in lose:
		_act_lose.add_child(_line(String(t), UiTheme.TEXT))
	for t in keep:
		_act_keep.add_child(_line(String(t), UiTheme.BONE_DIM))

func _do_action() -> void:
	var before := String(Characters.meta(_act_id)["name"])
	var done := false
	match _act_kind:
		"campaign":
			done = Characters.reset_campaign(_act_id)
		"character":
			done = Characters.reset_character(_act_id)
		"delete":
			Characters.delete(_act_id)
			done = not Characters.has(_act_id)
	var who := before if before != "" else tr("UNNAMED")
	if done:
		Audio.play("ui_confirm", Audio.BUS_UI, -8.0)
		_show_note(tr(String(OP_NOTE[_act_kind])) % who)
	else:
		# kopia do Cofnij się nie zapisała (pełny dysk, blokada pliku) — Characters niczego nie skasował
		Audio.play("ui_deny", Audio.BUS_UI, -8.0)
		_show_note(tr("Backup failed — nothing changed for %s") % who, true)
	_act.visible = false
	_focus_id = Characters.active_id if _act_kind == "delete" else _act_id
	_rebuild()

func _undo() -> void:
	var info := Characters.undo_info()
	if info.is_empty():
		return
	var who := String(info["name"]) if String(info["name"]) != "" else tr("UNNAMED")
	if not Characters.undo():
		Audio.play("ui_deny", Audio.BUS_UI, -8.0)
		_show_note(tr("Restore failed — %s unchanged") % who, true)
		return
	Audio.play("ui_confirm", Audio.BUS_UI, -8.0)
	_show_note(tr("Restored: %s") % who)
	_dlg.visible = false
	_rebuild()

## Wynik operacji nad przyciskami; `failed` — w kolorze krwi.
func _show_note(s: String, failed := false) -> void:
	_note.text = s
	_note.add_theme_color_override("font_color", UiTheme.DANGER if failed else UiTheme.ACCENT)
