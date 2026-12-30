extends Control
## ODPRAWA i DOŁĄCZ (START_FLOW_PLAN.md E4, od 1.7.825) — dwa widoki tego samego węzła zamiast formularza lobby. Każda decyzja pada raz:
##   ODPRAWA (wpis „host” / „night” z menu głównego): START W [KRYJÓWKA | MISJA 1.x] (kampania) albo opis Nocnego Dyżuru, TRUDNOŚĆ,
##     TOWARZYSZ AI, DOSTĘP [TYLKO JA / LAN | ZNAJOMI (STEAM)] — bez Steama zablokowany z podpisem; jedyny wypełniony przycisk START
##     (z fokusem) wysyła `host_requested` albo `steam_host_requested` wg DOSTĘPU. Gracz solo: GRAJ → START.
##   DOŁĄCZ (wpis „join”, zerwane połączenie, koniec sesji z komunikatem): zaproszenie Steam (droga główna), DOŁĄCZ PO IP (pole puste,
##     potem ostatni adres — `Settings.last_join_ip`), ZAAWANSOWANE zwinięte: ID lobby Steam.
## Tryb, mikrofon i ściąga klawiszy wyszły stąd: tryb wybiera karta menu, mikrofon — pierwsze uruchomienie i ustawienia, klawisze —
## zakładka STEROWANIE w menu pauzy i porady na planszy wczytywania. Sygnały i API dla main.gd bez zmian.
##
## Deska na siatce 1280×720 (jak menu główne: korzeń skalowany min(szer / 1280, wys / 720)), wyśrodkowana, na tle menu (menu_stage.gd).

signal host_requested
signal join_requested(ip: String)
signal steam_host_requested
signal steam_join_requested(lobby_id: String)
signal back_requested                ## wróć do menu głównego
signal settings_requested            ## ustawienia (menu pauzy w trybie ustawień) — przycisk tylko bez menu głównego

const UiTheme := preload("res://scripts/ui_theme.gd")
const W := preload("res://scripts/ui_widgets.gd")
const Scene := preload("res://scripts/menu_stage.gd")
const NightShift := preload("res://scripts/night_shift.gd")
const Actions := preload("res://scripts/actions.gd")
const Level := preload("res://scripts/level.gd")
const LoadCurtain := preload("res://scripts/load_curtain.gd")

const DECK_W := 620.0
const ROW_H := 46.0
const DESC_H := 70.0                 ## opis zajmuje stałe miejsce (do 3 linii) — przełączanie opcji nie przesuwa START-u
const STATUS_H := 40.0

enum Mode { CAMPAIGN, SAFE_ROOM, NIGHT_SHIFT }
enum View { BRIEFING, JOIN }
## Opisy trybów (teksty z ui.csv sprzed 1.7.825): kryjówka i Nocny Dyżur; misja kampanii ma własny opis z odprawy mapy.
const SAFE_ROOM_HINT := "Safe room: start in the hideout — swap guns, read the board and the results wall, ready up to head out on the campaign."
const NIGHT_HINT := "Night Shift: five missions in a row, each harder, with random modifiers. A squad wipe ends the run."
const STEAM_INVITE_HINT := "Friends join through a Steam invite: press {steam_invite} once you are in the game."
const LAN_HINT := "Friends on your network join with your IP address (JOIN → JOIN BY IP)."
## Bez Steama: stan w DOŁĄCZ i podpis pod DOSTĘP — gdy Steam jest wyłączony, niezalogowany albo odmawia, i gdy paczce gry brakuje jego plików.
const STEAM_OFF := ["○ STEAM NOT CONNECTED — start Steam and log in; the game will connect by itself. Do not run the game as administrator.",
	"Steam is not connected — friends can join over LAN only."]
const STEAM_NO_FILES := ["○ STEAM FILES MISSING — unpack the ZIP again and check your antivirus quarantine.", "Steam files are missing — friends can join over LAN only."]

## Wybrany tryb startu hosta (main.gd czyta przy hostowaniu): kampania, kryjówka albo Nocny Dyżur.
var mode: int = Mode.CAMPAIGN
var start_in_hub: bool:
	get:
		return mode == Mode.SAFE_ROOM
var view: int = View.BRIEFING

var _scene: Control
var _root: Control
var _brief: PanelContainer
var _join: PanelContainer
var _brief_sub: Label
var _start_row: Control
var _start: W.Segmented
var _diff: W.Segmented
var _bot: W.Segmented
var _access: W.Segmented
var _access_note: Label
var _desc: RichTextLabel
var _go: Button                      ## START
var _ip: LineEdit
var _ip_join: Button
var _steam_state: Label
var _adv: Button
var _adv_box: HBoxContainer
var _steam_id: LineEdit
var _steam_join: Button
var _statuses: Array[Label] = []
var _backs: Array[Button] = []
var _invited := false                 ## DOŁĄCZ otworzyło zaproszenie, a nie gracz
var _settings_btns: Array[Button] = []
var _steam_on := false
var _steam_files := true
var _start_pick := 1                 ## START W: 0 kryjówka, 1 misja (domyślnie misja — jak dawny tryb CAMPAIGN)

func _ready() -> void:
	theme = UiTheme.get_theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_scene = Scene.new()
	add_child(_scene)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_brief = _deck(_build_briefing())
	_join = _deck(_build_join())
	set_steam_available(false)
	Difficulty.changed.connect(func(_l: int) -> void: _diff.set_index(Difficulty.level))
	Settings.changed.connect(func() -> void:
		if not _bot.locked:
			_bot.set_index(0 if Settings.ai_companion else 1)
		_refresh())
	Characters.changed.connect(_refresh)
	get_viewport().size_changed.connect(_fit)
	visibility_changed.connect(func() -> void:
		if visible and is_inside_tree():
			_refresh()
			_focus_view())
	_show_view(View.BRIEFING)
	_refresh()
	_fit()
	_focus_view.call_deferred()

func _fit() -> void:
	var vp := get_viewport_rect().size
	var k := minf(vp.x / 1280.0, vp.y / 720.0)
	_root.scale = Vector2(k, k)
	_root.size = vp / k
	size = vp
	_scene.fit(vp)
	for d in [_brief, _join]:
		var deck := d as Control
		deck.reset_size()
		var s := Vector2(DECK_W, deck.get_combined_minimum_size().y)
		deck.size = s
		deck.position = ((_root.size - s) * 0.5).floor()

func _deck(content: Control) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(DECK_W, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(7.0 / 255.0, 8.0 / 255.0, 7.0 / 255.0, 0.95)
	sb.border_color = UiTheme.LINE
	sb.set_border_width_all(1)
	sb.shadow_size = 40
	sb.shadow_color = Color(0, 0, 0, 0.6)
	sb.shadow_offset = Vector2(0, 20)
	sb.set_content_margin_all(0)
	p.add_theme_stylebox_override("panel", sb)
	p.add_child(content)
	_root.add_child(p)
	return p

func _pad(c: Control, l: int, t: int, r: int, b: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", l)
	m.add_theme_constant_override("margin_top", t)
	m.add_theme_constant_override("margin_right", r)
	m.add_theme_constant_override("margin_bottom", b)
	m.add_child(c)
	return m

func _header(title: String, sub: String) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.add_child(W.stencil(title, 40, UiTheme.TEXT, 0.06, HORIZONTAL_ALIGNMENT_LEFT, 900))
	var s := W.mono(sub, 12, UiTheme.MUTED, 0.16)
	s.size_flags_vertical = Control.SIZE_SHRINK_END
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.clip_text = true
	row.add_child(s)
	return [_pad(row, 26, 18, 26, 14), s]

## Wiersz [etykieta | przełącznik segmentowy] o stałej wysokości ROW_H.
func _seg_row(box: VBoxContainer, label: String, options: Array) -> W.Segmented:
	var r := HBoxContainer.new()
	r.custom_minimum_size = Vector2(0, ROW_H)
	var l := W.body(label, 17, UiTheme.TEXT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r.add_child(l)
	var s := W.Segmented.new()
	s.setup(options)
	r.add_child(s)
	box.add_child(r)
	return s

func _status_label(width: float) -> Label:
	var s := W.body("", 15, UiTheme.MUTED)
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.custom_minimum_size = Vector2(width, STATUS_H)
	s.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_statuses.append(s)
	return s

func _rich(px: int, color: Color, min_h: float) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED     # tekst składany już przetłumaczony (klawisze w ramkach)
	r.add_theme_font_size_override("normal_font_size", px)
	r.add_theme_color_override("default_color", color)
	r.add_theme_constant_override("line_separation", 3)
	r.custom_minimum_size = Vector2(DECK_W - 52.0, min_h)
	return r

## Stopka: WSTECZ (gdy jest menu główne) albo USTAWIENIA (bez menu), po prawej opcjonalny przycisk główny.
func _footer(primary: Button) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var back := Button.new()
	back.text = "BACK"
	W.style_button(back, "secondary", 22)
	back.visible = false
	back.pressed.connect(func() -> void:
		Audio.play("ui_click", Audio.BUS_UI, -10.0)
		back_requested.emit())
	row.add_child(back)
	_backs.append(back)
	var st := Button.new()
	st.text = "SETTINGS"
	W.style_button(st, "secondary", 22)
	st.pressed.connect(func() -> void:
		Audio.play("ui_click", Audio.BUS_UI, -10.0)
		settings_requested.emit())
	row.add_child(st)
	_settings_btns.append(st)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	if primary != null:
		row.add_child(primary)
	return _pad(row, 26, 14, 26, 14)

# ---------------------------------------------------------------- ODPRAWA

func _build_briefing() -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	var h: Array = _header("BRIEFING", "")
	_brief_sub = h[1]
	col.add_child(h[0])
	col.add_child(W.hairline())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 0)
	col.add_child(_pad(body, 26, 12, 26, 0))

	_start = _seg_row(body, "Start in", ["SAFE ROOM", "MISSION"])
	_start_row = _start.get_parent()
	_start.selected.connect(func(i: int) -> void:
		_start_pick = i
		_apply_mode()
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	_diff = _seg_row(body, "Difficulty", Difficulty.NAMES)
	_diff.selected.connect(func(i: int) -> void:
		Difficulty.choose(i)
		_refresh()
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	_diff.set_index(Difficulty.level)
	_bot = _seg_row(body, "AI companion", ["ON", "OFF"])
	_bot.selected.connect(func(i: int) -> void:
		Settings.set_ai_companion(i == 0)
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	_bot.set_index(0 if Settings.ai_companion else 1)
	_access = _seg_row(body, "Access", ["SOLO / LAN", "FRIENDS (STEAM)"])
	_access.selected.connect(func(i: int) -> void:
		_access.set_index(i)
		_refresh()
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	_access_note = W.mono(STEAM_OFF[1], 12, UiTheme.MUTED)
	_access_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_access_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_access_note.custom_minimum_size.x = DECK_W - 52.0          # zawijany tekst bez szerokości liczyłby wysokość po literze
	body.add_child(_access_note)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 12)
	body.add_child(gap)
	_desc = _rich(15, UiTheme.MUTED, DESC_H)
	body.add_child(_desc)
	body.add_child(_status_label(DECK_W - 52.0))

	col.add_child(W.hairline())
	_go = Button.new()
	_go.text = "START"
	W.style_button(_go, "primary", 26)
	_go.custom_minimum_size = Vector2(190, 52)
	_go.pressed.connect(_on_start)
	col.add_child(_footer(_go))
	return col

func _on_start() -> void:
	if _access.index == 1 and _steam_on:
		steam_host_requested.emit()
	else:
		host_requested.emit()

## Tryb wynika z wpisu (kampania / Nocny Dyżur) i z wyboru START W; Nocny Dyżur zaznacza się też w NightShift.selected (main.gd).
func _apply_mode() -> void:
	if mode != Mode.NIGHT_SHIFT:
		mode = Mode.SAFE_ROOM if _start_pick == 0 else Mode.CAMPAIGN
	NightShift.selected = mode == Mode.NIGHT_SHIFT
	_start.set_index(_start_pick)
	_refresh()

# ---------------------------------------------------------------- DOŁĄCZ

func _build_join() -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	var h: Array = _header("JOIN", "THE SQUAD")
	col.add_child(h[0])
	col.add_child(W.hairline())
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	col.add_child(_pad(body, 26, 16, 26, 6))

	body.add_child(W.section(tr("STEAM INVITE")))
	var inv := _rich(16, UiTheme.TEXT, 0.0)
	inv.text = UiTheme.keycaps(tr("Accept an invite in Steam ([SHIFT+TAB] → Friends). The game connects by itself."))
	body.add_child(inv)
	_steam_state = W.mono("", 12, UiTheme.MUTED, 0.08)
	_steam_state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_steam_state.custom_minimum_size.x = DECK_W - 52.0
	body.add_child(_steam_state)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	body.add_child(gap)

	body.add_child(W.section(tr("JOIN BY IP (LAN)")))
	_ip = LineEdit.new()
	_ip.placeholder_text = tr("host IP, e.g. 192.168.0.12")
	W.style_edit(_ip)
	_ip.text_submitted.connect(func(_t: String) -> void: _on_join_ip())
	W.pad_text_input(_ip)
	_ip_join = Button.new()
	_ip_join.text = "JOIN"
	W.style_button(_ip_join, "secondary", 20)
	_ip_join.custom_minimum_size.x = 140
	_ip_join.pressed.connect(_on_join_ip)
	body.add_child(_field_row(_ip, _ip_join))

	_adv = Button.new()
	_adv.flat = true
	_adv.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_adv.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_adv.add_theme_font_override("font", UiTheme.mono_font())
	_adv.add_theme_font_size_override("font_size", 13)
	for c in ["font_color", "font_pressed_color"]:
		_adv.add_theme_color_override(c, UiTheme.BONE_DIM)
	for c in ["font_hover_color", "font_focus_color"]:
		_adv.add_theme_color_override(c, Color("f1ecdc"))
	_adv.pressed.connect(func() -> void:
		_adv_box.visible = not _adv_box.visible
		_refresh_adv()
		_fit()
		Audio.play("ui_click", Audio.BUS_UI, -10.0))
	body.add_child(_adv)
	_steam_id = LineEdit.new()
	_steam_id.placeholder_text = tr("Steam lobby ID")
	W.style_edit(_steam_id)
	_steam_id.text_submitted.connect(func(t: String) -> void: steam_join_requested.emit(t.strip_edges()))
	W.pad_text_input(_steam_id, true)
	_steam_join = Button.new()
	_steam_join.text = "STEAM JOIN"
	W.style_button(_steam_join, "secondary", 20)
	_steam_join.custom_minimum_size.x = 140
	_steam_join.pressed.connect(func() -> void: steam_join_requested.emit(_steam_id.text.strip_edges()))
	_adv_box = _field_row(_steam_id, _steam_join)
	_adv_box.visible = false
	body.add_child(_adv_box)
	_refresh_adv()

	var note := W.body("The host must be in the safe room or on a mission. A different game version is refused with a message.", 15, UiTheme.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = DECK_W - 52.0
	body.add_child(note)
	body.add_child(_status_label(DECK_W - 52.0))
	col.add_child(W.hairline())
	col.add_child(_footer(null))
	return col

func _field_row(field: LineEdit, btn: Button) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(field)
	row.add_child(btn)
	W.focus_row([field, btn])
	return row

func _refresh_adv() -> void:
	_adv.text = "%s %s · %s" % ["▾" if _adv_box.visible else "▸", tr("ADVANCED"), tr("Steam lobby ID")]

func _on_join_ip() -> void:
	var ip := _ip.text.strip_edges()
	if ip == "":
		set_status(tr("Enter the host's IP address (the host sees it in their network settings)."), true)
		_ip.grab_focus()
		return
	Settings.set_last_join_ip(ip)
	join_requested.emit(ip)

# ---------------------------------------------------------------- stan

func _refresh() -> void:
	if _desc == null:
		return
	var night := mode == Mode.NIGHT_SHIFT
	_start_row.visible = not night
	var nxt := _next_campaign_map()
	_start.set_option_text(1, tr("MISSION %s") % _map_number(nxt))
	_brief_sub.text = (tr("NIGHT SHIFT · %d MISSIONS") % NightShift.MISSIONS) if night else tr("CAMPAIGN · ZONE I")
	# każda linia osobno przez keycaps (klawisze w ramkach), znaczniki koloru dopiero potem — inaczej „[/color]” wyglądałby jak klawisz
	var lines: Array = []
	if night:
		lines.append(_keys(tr(NIGHT_HINT)))
	elif mode == Mode.SAFE_ROOM:
		lines.append(_keys(tr(SAFE_ROOM_HINT)))
	else:
		var s: GDScript = Level.MAPS.get(nxt)
		var c: Dictionary = s.get_script_constant_map() if s != null else {}
		var title := tr(String(c.get("TITLE", nxt))).replace("  ", " ")
		var brief := LoadCurtain.first_sentence(tr(String(c.get("BRIEF", ""))))
		var head := "[color=#%s]%s[/color]" % [UiTheme.TEXT.to_html(false), title]
		lines.append("%s — %s" % [head, _keys(brief)] if brief != "" else head)
	lines.append(_keys(tr(STEAM_INVITE_HINT if (_access.index == 1 and _steam_on) else LAN_HINT)))
	_desc.text = "\n".join(lines)
	var off: Array = STEAM_OFF if _steam_files else STEAM_NO_FILES
	_access_note.text = off[1]
	_steam_state.text = tr("● STEAM CONNECTED") if _steam_on else tr(off[0])
	_steam_state.add_theme_color_override("font_color", UiTheme.OK if _steam_on else UiTheme.MUTED)

## Tekst z `{akcja}` → klawisz z rejestru akcji w ramce (BBCode), jak porady na planszy wczytywania.
static func _keys(t: String) -> String:
	var re := RegEx.create_from_string("\\{([a-z_0-9]+)\\}")
	return UiTheme.keycaps(Actions.fmt(re.sub(t, "[{$1}]", true)))

## Następna misja kampanii drużyny (jak main.campaign_start_map): po najdalszej ukończonej, po bossie znowu 1.1.
func _next_campaign_map() -> String:
	var far := -1
	for i in Level.CAMPAIGN.size():
		if Scrap.cleared.has(String(Level.CAMPAIGN[i])):
			far = i
	return String(Level.CAMPAIGN[far + 1 if far + 1 < Level.CAMPAIGN.size() else 0])

## Numer misji z tytułu mapy („1.2  RADIO SILENCE” → „1.2”, „B1  THE LEECH” → „B1”).
static func _map_number(id: String) -> String:
	var s: GDScript = Level.MAPS.get(id)
	if s == null:
		return id
	return String(s.get_script_constant_map().get("TITLE", id)).get_slice("  ", 0)

func _show_view(v: int) -> void:
	view = v
	_brief.visible = v == View.BRIEFING
	_join.visible = v == View.JOIN

func _focus_view() -> void:
	if not is_inside_tree() or not visible:
		return
	if view == View.JOIN and _invited:
		_adv.grab_focus()
	elif view == View.JOIN:
		_ip.grab_focus()
		_ip.select_all()
	elif not _go.disabled:
		_go.grab_focus()
	else:
		(_backs[0] if _backs[0].visible else _settings_btns[0]).grab_focus()      # START zablokowany (klient): pad nie zostaje bez zaznaczenia

## Pad działa też w tle, a gracz mógł przyjąć zaproszenie padem w oknie Steama albo w jego nakładce: tamte przyciski nie przerywają dołączania.
func _input(event: InputEvent) -> void:
	if visible and _invited and (event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventAction) \
			and (Feel.overlay_open or $"../PauseMenu".away.window_lost):
		get_viewport().set_input_as_handled()

## Pad: B (ui_cancel bez pauzy) wraca do menu głównego. Esc otwiera ustawienia jak w menu (pause_menu.gd łapie go wcześniej).
func _unhandled_input(event: InputEvent) -> void:
	if not visible or not _backs[0].visible:
		return
	if event.is_action_pressed("ui_cancel") and not event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		Audio.play("ui_click", Audio.BUS_UI, -10.0)
		back_requested.emit()

# ---------------------------------------------------------------- API dla main.gd

## WSTECZ ma sens tylko, gdy istnieje menu główne; bez niego stopka ma USTAWIENIA.
func set_back_enabled(on: bool) -> void:
	for b in _backs:
		b.visible = on
	for s in _settings_btns:
		s.visible = not on

## Wejście z menu głównego: "host" (kampania) / "night" (Nocny Dyżur) → ODPRAWA z fokusem na START; "join" → DOŁĄCZ z fokusem na polu IP.
## `invited`: DOŁĄCZ po zaproszeniu, fokus na ZAAWANSOWANE. W polu IP i na WSTECZ [Enter] i [A] przerwałyby dołączanie, tu tylko rozwijają wiersz.
func enter(which: String, invited := false) -> void:
	_invited = invited
	set_status("")
	if which == "join":
		_ip.text = Settings.last_join_ip
		_show_view(View.JOIN)
	else:
		mode = Mode.NIGHT_SHIFT if which == "night" else Mode.CAMPAIGN
		_apply_mode()
		_show_view(View.BRIEFING)
	_fit()
	_focus_view.call_deferred()

## Gra dołącza do lobby `id`, a DOŁĄCZ już stało: fokus zostaje tylko przy numerze tego lobby, bo Enter na adresie IP, na WSTECZ i na innym
## numerze przerwałby próbę. Wpisane rzeczy zostają.
func joins(id: int) -> void:
	_invited = true
	if not (_steam_id.has_focus() or _steam_join.has_focus()) or _steam_id.text.strip_edges().to_int() != id:
		_focus_view()

func set_status(text: String, is_error: bool = false) -> void:
	for s in _statuses:
		s.text = text
		s.add_theme_color_override("font_color", UiTheme.DANGER if is_error else UiTheme.MUTED)

## Steam działa tylko z wtyczką GodotSteam (`files`) i uruchomionym klientem Steam: bez niego DOSTĘP zostaje na TYLKO JA / LAN (zablokowany,
## z podpisem), a DOŁĄCZ pokazuje stan i blokuje ID lobby. LAN działa zawsze. Steam może się połączyć przy otwartej desce, więc jej wysokość liczy się od nowa.
func set_steam_available(on: bool, files := true) -> void:
	_steam_on = on
	_steam_files = files
	if not on:
		_access.set_index(0)
	_access.set_locked(not on or _diff.locked)
	_access_note.visible = not on
	_steam_join.disabled = not on
	_steam_id.editable = on
	_refresh()
	_fit()

## Klient nie wybiera trudności ani trybu — ustala je host (main.gd rozsyła wybór).
func lock_difficulty() -> void:
	_diff.set_locked(true)
	_start.set_locked(true)
	_bot.set_locked(true)
	_access.set_locked(true)
	_go.disabled = true

## Wybór AI towarzysza: klient pokazuje wartość hosta (zablokowaną), host — swoje ustawienie.
func show_companion(on: bool, locked: bool) -> void:
	_bot.set_index(0 if on else 1)
	_bot.set_locked(locked)
