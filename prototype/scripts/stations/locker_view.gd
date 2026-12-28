extends RefCounted
## Szafka osobista (ST-07). Od LOCKER_CLARITY_PLAN.md K1–K2 karta jak prasa i pirotechnika: papierowa KSIĄŻECZKA WOJSKOWA z boku,
## zakładki teczki PERKI / WYGLĄD (TAB), nagłówek w jednej linii (kryptonim, P1, poziom z cienkim paskiem, następne odblokowanie), wiersz
## na slot i na perk z jednym stanem, pod listą jedno zdanie roli i skutek formularzem; WYGLĄD — podgląd 3D, trzy stroje, sylwetka i kolor,
## „tylko kosmetyka” raz w stopce. W świecie (station_state3d.gd, K3) naszywki założonych perków na rzepie drzwi, nieśmiertelnik i wybrany
## strój z przodu — etykiety nad nimi rysuje `sync_world` (jak ława Z5).
## Wydzielone z workshop_ui.gd (STATION_CARDS_PLAN.md E1). Stan wyboru (`_perk_sel`, `_perk_slot`, `_look_sel`, `_look_pal`) zostaje w panelu,
## tu jest budowa i wypełnianie; `ui` to panel. workshop_ui woła te funkcje przez funkcje o tych samych nazwach.

const UiTheme := preload("res://scripts/ui_theme.gd")
const PerkIcon := preload("res://scripts/perk_icon.gd")
const Perks := preload("res://scripts/perks.gd")
const Look := preload("res://scripts/look.gd")
const Sprites := preload("res://scripts/sprites.gd")
const Char3D := preload("res://scripts/char3d.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const Actions := preload("res://scripts/actions.gd")
const StationKit := preload("res://scripts/station_kit.gd")

## Zakładki teczki szafki: [strona panelu, napis]
const TABS := [[2, "PERKS"], [3, "LOOK"]]
## Jedno zdanie roli perku bez liczb (D3) — liczby są w wierszach skutku; `Perks.PERKS[*]["desc"]` zostaje dla kodeksu (codex.gd).
const PERK_ROLE := {
	"quiet_steps": "Running is quieter — Blind Ones no longer hear you run.",
	"blood_flow": "You lift a downed teammate faster.",
	"wide_arm": "Grenades and other thrown items fly farther.",
	"smith": "Bench parts, lab research and lathe work cost less scrap; samples stay the same.",
	"cold_blood": "Your scream into the microphone draws less Attention.",
	"scout": "Your scanner also shows the Stalker nearby.",
	"second_chance": "Once per mission you get back up on your own.",
	"veteran": "You go into every mission with one more heart.",
}
## Jedno zdanie o stroju (D5) zamiast dwóch akapitów.
const OUTFIT_ROLE := {
	"scavenger": "What the patrol wore when it went into the trees.",
	"hazmat": "Built for the stations nobody cleaned up.",
	"medic": "The one you look for when the lights go out.",
}
const ICON_W := 34.0                     ## miniatura perku w wierszu listy
const SWATCH := Vector2(22, 15)          ## próbka koloru stroju

var perk_col: VBoxContainer              ## PERKI: zakładki i kartka
var look_col: VBoxContainer              ## WYGLĄD: zakładki i kartka
var tabs: Array = []                     ## FolderTab obu zakładek (po dwie — każda kolumna ma własny rząd)
var perk_head                            ## Widgets.FormHead „KSIĄŻECZKA WOJSKOWA” · kryptonim · P1
var look_head
var level_label: Label                   ## „LV 7 · 574 / 750 XP”
var level_bar                            ## Widgets.PaperBar
var next_label: Label                    ## „następna: poz. 8 — Weteran” (D2); pusty przy wszystkim odblokowanym
var slot_rows: Array = []                ## dwa wiersze slotów (Button)
var perk_rows: Array = []                ## osiem wierszy perków (Button z PerkIcon)
var role: Label                          ## jedno zdanie roli wybranego perku
var effects: VBoxContainer               ## wiersze skutku (Widgets.FormRow)
var outfit_rows: Array = []              ## trzy wiersze strojów
var build_btns: Array = []               ## SYLWETKA: M / K
var face_btns: Array = []                ## TWARZ: próbki karnacji (P3, niezależne od stroju)
var pal_btns: Array = []                 ## KOLOR: próbki
var head_val: Label                      ## GŁOWA: nazwa dodatku (Look.HEADS)
var back_val: Label                      ## PLECY: nazwa dodatku (Look.BACKS)
var look_view: Control                   ## podgląd 2D (arkusz) — bez modeli 3D
var look_view3: Control                  ## podgląd 3D (Look3DView) — tworzony przy pierwszym użyciu
var look_box: VBoxContainer
var look_text: Label                     ## jedno zdanie o stroju
var tall := 0.0                          ## największa wysokość treści karty od otwarcia (karta nie skacze przy TAB)
var world_labels: Control                ## K3: etykiety naszywek / stroju w świecie (nakładka pełnego ekranu, bez skali karty)
var _world_btns: Array = []
var _world_lines: Array = []
var _world_sig := ""

var ui                                   ## panel stanowisk (workshop_ui.gd)

func _init(panel: Control) -> void:
	ui = panel

# ---------------------------------------------------------------- budowa

## Rząd zakładek teczki nad kartką (każda kolumna ma własny — widoczna jest jedna).
func _tab_row(page: int) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 2)
	row.add_theme_constant_override("v_separation", 0)
	for t: Array in TABS:
		var tab := Widgets.FolderTab.new()
		tab.text = String(t[1])                               # napis tłumaczy przycisk sam (zmiana języka w trakcie)
		tab.set_meta("page", int(t[0]))
		tab.pressed.connect(ui._set_page.bind(int(t[0])))
		tab.set_lit(int(t[0]) == page)
		row.add_child(tab)
		tabs.append(tab)
	return row

func _column(page: int, inner: Control) -> HBoxContainer:
	var body := HBoxContainer.new()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(col)
	col.add_child(_tab_row(page))
	var paper: PanelContainer = ui._paper(inner)
	paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(paper)
	if page == 2:
		perk_col = col
		ui._perk_paper = paper
	else:
		look_col = col
	return body

func _main(sep := 4) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", sep)
	return v

## Wiersz na kartce: tekst w kolorze stanu, wybrany na zakreślonym pasku (slot — w ramce atramentu), klik woła `cb`.
func _row(cb: Callable, indent := 0.0) -> Button:
	var b := Button.new()
	b.flat = false                                         # płaski przycisk nie rysuje styleboxów — pasek wyboru znikał; tło daje _dress_row
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.add_theme_font_size_override("font_size", 9)
	b.add_theme_constant_override("outline_size", 0)
	b.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	b.set_meta("indent", indent)
	b.pressed.connect(cb)
	return b

static func _dress_row(b: Button, text: String, col: Color, sel: bool, framed := false) -> void:
	b.text = text
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, col)
	var indent := float(b.get_meta("indent", 0.0))
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		var sb: StyleBox = StyleBoxEmpty.new()
		if sel and framed:                                    # wybrany slot: ramka atramentu (D3), lista perków — pasek lampy
			var fr := StyleBoxFlat.new()
			fr.bg_color = UiTheme.PAPER_SEL
			fr.border_color = UiTheme.INK
			fr.set_border_width_all(2)
			sb = fr
		else:                                                 # sam pasek lampy ginął na papierze (QA K1): wspólny kursor (STATION_UX_PLAN.md S0)
			b.add_theme_stylebox_override(st, Widgets.row_box(sel, st == "hover", indent))
			continue
		sb.content_margin_top = 1.0
		sb.content_margin_bottom = 1.0
		sb.content_margin_left = 2.0 + indent
		b.add_theme_stylebox_override(st, sb)

## Zakładka PERKI (K1, D1–D4): nagłówek, poziom, dwa sloty, lista perków, rola i skutek wybranego. Przycisk akcji (`_p_action`) stoi pod
## kartką, w pasku akcji panelu.
func _build_perks() -> HBoxContainer:
	var v := _main(3)
	perk_head = Widgets.FormHead.new()
	v.add_child(perk_head)
	var lv := HBoxContainer.new()
	lv.add_theme_constant_override("separation", 8)
	level_label = Widgets.Pen.typed("", 9)
	level_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lv.add_child(level_label)
	level_bar = Widgets.PaperBar.new()
	level_bar.custom_minimum_size = Vector2(80, 3)
	lv.add_child(level_bar)
	v.add_child(lv)
	next_label = Widgets.Pen.typed("", 8, UiTheme.INK_MUTED)
	next_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	next_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(next_label)
	v.add_child(ui._paper_rule())
	for si in 2:
		var b := _row(_pick_slot.bind(si))
		v.add_child(b)
		slot_rows.append(b)
	v.add_child(ui._paper_rule())
	for i in Perks.ORDER.size():
		var b := _row(_select_perk.bind(i), ICON_W + 4.0)
		var ic := PerkIcon.new()
		ic.k = 1.0
		ic.plate = false
		ic.set_perk(String(Perks.ORDER[i]), Color.WHITE)
		ic.position = Vector2(2.0, 0.0)
		ic.size = Vector2(ICON_W, 16.0)
		b.add_child(ic)
		b.set_meta("icon", ic)
		b.set_meta("perk", String(Perks.ORDER[i]))
		b.resized.connect(func() -> void: ic.size = Vector2(ICON_W, b.size.y))
		v.add_child(b)
		perk_rows.append(b)
	ui._perk_tiles = perk_rows                                 # testy, efekt udanej operacji (card_fx.gd)
	v.add_child(ui._paper_rule())
	role = UiTheme.ink("", 8)
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	role.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(role)
	effects = VBoxContainer.new()
	effects.add_theme_constant_override("separation", 0)
	v.add_child(effects)
	ui._p_action = Button.new()
	ui._p_action.focus_mode = Control.FOCUS_NONE
	ui._p_action.add_theme_font_size_override("font_size", 10)
	ui._p_action.pressed.connect(ui._act_perk)                # przez panel: zapisuje pierwszą akcję (R5)
	v.add_child(ui._p_action)                                 # workshop_ui przenosi go do paska akcji pod kartką
	return _column(2, v)

## Zakładka WYGLĄD (K2, D5): podgląd 3D, trzy stroje, sylwetka M / K, kolor, jedno zdanie o stroju, stopka.
func _build_look() -> HBoxContainer:
	var v := _main(3)
	look_head = Widgets.FormHead.new()
	v.add_child(look_head)
	look_box = VBoxContainer.new()
	look_box.add_theme_constant_override("separation", 0)
	v.add_child(look_box)
	look_view = ui.LookView.new()                             # podgląd 2D z arkusza; model 3D na żywo dochodzi w _refresh_look
	look_view.anim = "idle"
	look_view.custom_minimum_size = Vector2(0, 150)
	look_box.add_child(look_view)
	ui._l_view = look_view
	ui._l_box = look_box
	v.add_child(ui._paper_rule())
	for o in Look.OUTFITS.size():
		var b := _row(_select_outfit.bind(o))
		v.add_child(b)
		outfit_rows.append(b)
	ui._look_tiles = outfit_rows                               # efekt udanej operacji (card_fx.gd), testy
	v.add_child(ui._paper_rule())
	var build := HBoxContainer.new()
	build.add_theme_constant_override("separation", 6)
	var bcap := Widgets.Pen.typed("BUILD", 8, UiTheme.INK_MUTED)
	bcap.custom_minimum_size.x = 64.0
	build.add_child(bcap)
	for g in Look.GENDERS.size():
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.text = String(Look.GENDERS[g]).capitalize()          # „Male” / „Female” — tłumaczy przycisk
		b.add_theme_font_override("font", UiTheme.whisper_font())
		b.add_theme_font_size_override("font_size", 8)
		b.pressed.connect(_select_gender.bind(g))
		build.add_child(b)
		build_btns.append(b)
	v.add_child(build)
	var face_row := HBoxContainer.new()
	face_row.add_theme_constant_override("separation", 5)
	var fcap := Widgets.Pen.typed("FACE", 8, UiTheme.INK_MUTED)
	fcap.custom_minimum_size.x = 64.0
	face_row.add_child(fcap)
	for fi in Look.FACES.size():
		var fb := Button.new()
		fb.focus_mode = Control.FOCUS_NONE
		fb.custom_minimum_size = SWATCH
		fb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		fb.pressed.connect(_select_face.bind(fi))
		face_row.add_child(fb)
		face_btns.append(fb)
	v.add_child(face_row)
	var pal := HBoxContainer.new()
	pal.add_theme_constant_override("separation", 5)
	var pcap := Widgets.Pen.typed("COLOR", 8, UiTheme.INK_MUTED)
	pcap.custom_minimum_size.x = 64.0
	pal.add_child(pcap)
	for pi in Look.PALETTES.size():
		var pb := Button.new()
		pb.focus_mode = Control.FOCUS_NONE
		pb.custom_minimum_size = SWATCH
		pb.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		pb.pressed.connect(_select_palette.bind(pi))
		pal.add_child(pb)
		pal_btns.append(pb)
	ui._pal_row = pal
	ui._pal_btns = pal_btns
	v.add_child(pal)
	var hrow := _acc_row("HEAD", _step_head)
	head_val = hrow[1]
	v.add_child(hrow[0])
	var brow := _acc_row("PACK", _step_back)
	back_val = brow[1]
	v.add_child(brow[0])
	v.add_child(ui._paper_rule())
	look_text = UiTheme.ink("", 8)
	look_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	look_text.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	look_text.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(look_text)
	var foot := Widgets.Pen.typed("Cosmetic only — other players see your look too.", 7, UiTheme.INK_MUTED)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	v.add_child(foot)
	ui._l_action = Button.new()
	ui._l_action.focus_mode = Control.FOCUS_NONE
	ui._l_action.add_theme_font_size_override("font_size", 10)
	ui._l_action.pressed.connect(ui._act_look)                # przez panel: zapisuje pierwszą akcję (R5)
	v.add_child(ui._l_action)
	return _column(3, v)

# ---------------------------------------------------------------- wybór i akcje

## Kod wyglądu z indeksu wyboru: strój × 2 + sylwetka (`ui._look_sel`).
func _look_code(i: int) -> int:
	return Look.code(i % ui.COLS, i / ui.COLS)

## Kompaktowy wiersz przełączania dodatku 3D: etykieta 64 px + [<] wartość [>] (stała szerokość karty).
func _acc_row(cap_text: String, step_cb: Callable) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	var cap := Widgets.Pen.typed(cap_text, 8, UiTheme.INK_MUTED)
	cap.custom_minimum_size.x = 64.0
	row.add_child(cap)
	var prev := Button.new()
	prev.focus_mode = Control.FOCUS_NONE
	prev.text = "◀"
	prev.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	prev.add_theme_font_size_override("font_size", 8)
	prev.pressed.connect(step_cb.bind(-1))
	_dress_toggle(prev, false)
	row.add_child(prev)
	var val := Widgets.Pen.typed("", 8, UiTheme.INK)
	val.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.clip_text = true
	row.add_child(val)
	var nxt := Button.new()
	nxt.focus_mode = Control.FOCUS_NONE
	nxt.text = "▶"
	nxt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	nxt.add_theme_font_size_override("font_size", 8)
	nxt.pressed.connect(step_cb.bind(1))
	_dress_toggle(nxt, false)
	row.add_child(nxt)
	return [row, val]

## Pełny wybrany kod wyglądu (strój, sylwetka, dodatek głowy, dodatek pleców, paleta, karnacja).
func _selected_look() -> int:
	return Look.code(ui._look_sel % ui.COLS, ui._look_sel / ui.COLS, ui._look_head, ui._look_back, ui._look_pal, ui._look_face)

func _step_head(delta: int) -> void:
	ui._look_head = posmod(ui._look_head + delta, Look.HEADS.size())
	_click()
	ui._refresh()

func _step_back(delta: int) -> void:
	ui._look_back = posmod(ui._look_back + delta, Look.BACKS.size())
	_click()
	ui._refresh()

func _click() -> void:
	Audio.play("ui_click", Audio.BUS_UI, -14.0)

func _select_palette(pi: int) -> void:
	if pi == ui._look_pal:
		return
	ui._look_pal = pi
	_click()
	ui._refresh()

func _select_face(fi: int) -> void:
	if fi == ui._look_face:
		return
	ui._look_face = fi
	_click()
	ui._refresh()

func _select_look(i: int) -> void:
	ui._look_sel = i
	_click()
	ui._refresh()

func _select_outfit(o: int) -> void:
	_select_look(o * ui.COLS + ui._look_sel % ui.COLS)

func _select_gender(g: int) -> void:
	if ui._look_sel % ui.COLS != g:
		_select_look((ui._look_sel / ui.COLS) * ui.COLS + g)

func _pick_slot(si: int) -> void:
	if si != ui._perk_slot:
		_click()
	ui._perk_slot = si
	ui._refresh()

## Klawisze WYGLĄDU (D9): W / S strój, A / D kolor, 1 / 2 sylwetka, a twarz, głowa i plecy — każde na swoim klawiszu, kolejna w kółko
## (wcześniej tylko myszą, więc na padzie poza zasięgiem). Zwraca true, gdy klawisz coś zrobił.
func look_key(event: InputEvent) -> bool:
	var o: int = ui._look_sel / ui.COLS
	if event.is_action_pressed("menu_up") or event.is_action_pressed("menu_down"):
		var to := clampi(o + (-1 if event.is_action_pressed("menu_up") else 1), 0, Look.OUTFITS.size() - 1)
		if to != o:
			_select_outfit(to)
		return true
	if event.is_action_pressed("menu_left") or event.is_action_pressed("menu_right"):
		var to := clampi(ui._look_pal + (-1 if event.is_action_pressed("menu_left") else 1), 0, Look.PALETTES.size() - 1)
		_select_palette(to)
		return true
	if event.is_action_pressed("menu_slot_1") or event.is_action_pressed("menu_slot_2"):
		_select_gender(0 if event.is_action_pressed("menu_slot_1") else 1)
		return true
	if event.is_action_pressed("menu_inspect"):
		_select_face((ui._look_face + 1) % Look.FACES.size())
		return true
	if event.is_action_pressed("menu_alt"):
		_step_head(1)
		return true
	if event.is_action_pressed("menu_details"):
		_step_back(1)
		return true
	return false

## Klawisze PERKÓW (D9): W / S perk, 1 / 2 slot. Zwraca true, gdy klawisz coś zrobił.
func perk_key(event: InputEvent) -> bool:
	if event.is_action_pressed("menu_up") or event.is_action_pressed("menu_down"):
		var to := clampi(ui._perk_sel + (-1 if event.is_action_pressed("menu_up") else 1), 0, Perks.ORDER.size() - 1)
		if to != ui._perk_sel:
			_select_perk(to)
		return true
	if event.is_action_pressed("menu_slot_1") or event.is_action_pressed("menu_slot_2"):
		_pick_slot(0 if event.is_action_pressed("menu_slot_1") else 1)
		return true
	return false

func _act_look() -> void:
	var c := _selected_look()
	if Profile.look == c:
		ui._say(tr("Already wearing %s.") % tr(Look.display_name(c)), UiTheme.MUTED)
	elif Profile.set_look(c):
		ui._success_fx(-4.0, false)
		ui._station_sound("hanger", 1, -4.0)                 # I6: zmiana stroju — brzęk wieszaka w szafce
		ui._say(tr("%s (%s) equipped.") % [tr(Look.display_name(c)), tr(Look.gender_id(c).capitalize())], UiTheme.OK)
	else:
		ui._say(tr("Unlocks at level %d.") % _look_level(c), UiTheme.DANGER)

func _select_perk(i: int) -> void:
	if i != ui._perk_sel:
		_click()
	ui._perk_sel = i
	ui._refresh()

## Które sloty zajmuje perk: indeks slotu albo -1.
func _perk_slot_of(id: String) -> int:
	return Profile.equipped.find(id)

## Akcja na wybranym perku: zdejmij (jeśli założony) albo załóż w wybranym slocie.
func _act_perk() -> void:
	var id := String(Perks.ORDER[ui._perk_sel])
	var have := _perk_slot_of(id)
	if have >= 0:
		Profile.unequip(have)
		ui._say(tr("%s removed.") % tr(Perks.display_name(id)), UiTheme.MUTED)
		Audio.play("ui_click", Audio.BUS_UI, -10.0)
		return
	if not Profile.is_unlocked(id):
		ui._say(tr("Reach level %d to unlock %s.") % [Perks.unlock_level(id), tr(Perks.display_name(id))], UiTheme.MUTED)
		return
	if ui._perk_slot >= Profile.slots():
		ui._say(tr("Slot %d unlocks at level %d.") % [ui._perk_slot + 1, int(Profile.SLOT_LEVELS[ui._perk_slot])], UiTheme.MUTED)
		return
	if Profile.equip(ui._perk_slot, id):
		ui._say(tr("%s equipped in slot %d.") % [tr(Perks.display_name(id)), ui._perk_slot + 1], UiTheme.OK)
		ui._success_fx()

## Czy [ENTER] coś zrobi na zakładce PERKI (D4, D9): zdjąć założony albo założyć odblokowany w otwartym slocie.
func perk_can_act() -> bool:
	var id := String(Perks.ORDER[ui._perk_sel])
	return _perk_slot_of(id) >= 0 or (Profile.is_unlocked(id) and ui._perk_slot < Profile.slots())

## Czy [ENTER] coś zrobi na zakładce WYGLĄD: odblokowany strój i kolor, inny niż noszony.
func look_can_act() -> bool:
	var c := _selected_look()
	return Profile.look != c and _look_ok(c)

static func _look_ok(c: int) -> bool:
	var lvl := Profile.level()
	return Look.is_unlocked(c, lvl) and lvl >= int(Look.PALETTES[Look.palette_of(c)]["level"])

## Poziom potrzebny do stroju z kolorem `c` (większy z dwóch progów).
static func _look_level(c: int) -> int:
	return maxi(Look.unlock_level(c), int(Look.PALETTES[Look.palette_of(c)]["level"]))

# ---------------------------------------------------------------- wypełnianie

## Kryptonim i P1–P4 lokalnego gracza do nagłówka druku.
func _who() -> String:
	var me = ui._local_player()
	var pid := clampi(int(me.get("display_id")) if me != null else 1, 1, 4)
	var cs := String(me.get("callsign")) if me != null else ""
	return ("%s  ·  P%d" % [cs.to_upper(), pid]) if cs != "" else "P%d" % pid

## Następny poziom z czymś do odblokowania (perk, slot, strój, kolor): „następna: poz. 8 — Weteran, Medyk polowy”; "" — wszystko odblokowane.
static func next_unlock(level: int) -> String:
	var best := 99
	for id in Perks.ORDER:
		var l := Perks.unlock_level(String(id))
		if l > level:
			best = mini(best, l)
	for l in Profile.SLOT_LEVELS:
		if int(l) > level:
			best = mini(best, int(l))
	for o in Look.OUTFITS:
		if int(Look.UNLOCK_LEVEL[o]) > level:
			best = mini(best, int(Look.UNLOCK_LEVEL[o]))
	for p: Dictionary in Look.PALETTES:
		if int(p["level"]) > level:
			best = mini(best, int(p["level"]))
	for hi in Look.HEADS.size():
		if Look.head_level(hi) > level:
			best = mini(best, Look.head_level(hi))
	for bi in Look.BACKS.size():
		if Look.back_level(bi) > level:
			best = mini(best, Look.back_level(bi))
	if best == 99:
		return ""
	var names: Array = []
	for id in Perks.ORDER:
		if Perks.unlock_level(String(id)) == best:
			names.append(TranslationServer.translate(Perks.display_name(String(id))))
	for si in Profile.SLOT_LEVELS.size():
		if int(Profile.SLOT_LEVELS[si]) == best:
			names.append(TranslationServer.translate("slot %d") % (si + 1))
	for o in Look.OUTFITS:
		if int(Look.UNLOCK_LEVEL[o]) == best:
			names.append(TranslationServer.translate(String(Look.OUTFIT_NAMES[o])))
	for p: Dictionary in Look.PALETTES:
		if int(p["level"]) == best:
			names.append(TranslationServer.translate("color %s") % TranslationServer.translate(String(p["name"])))
	for hi in Look.HEADS.size():
		if Look.head_level(hi) == best and best > 1:
			names.append(TranslationServer.translate("headgear %s") % TranslationServer.translate(Look.head_name(hi)))
	for bi in Look.BACKS.size():
		if Look.back_level(bi) == best and best > 1:
			names.append(TranslationServer.translate("gear %s") % TranslationServer.translate(Look.back_name(bi)))
	return TranslationServer.translate("next: lv %d — %s") % [best, ", ".join(names)]

func _head_put(head) -> void:
	head.put(tr("SERVICE RECORD"), _who())
	head.code.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED

func _sync_tabs() -> void:
	for t in tabs:
		var tab := t as Widgets.FolderTab
		tab.set_lit(int(tab.get_meta("page")) == ui._page)
		tab.urgent = int(tab.get_meta("page")) == 2 and _perk_waiting()

## Czerwony róg zakładki PERKI: nowy, nieobejrzany perk albo wolny slot i perk do założenia (to samo co kartka R4 na drzwiach).
static func _perk_waiting() -> bool:
	return preload("res://scripts/station_state3d.gd").locker_waiting()

## Stan slotu `si` w wierszu: „SLOT 1 [1] · Weteran” / „wolny” / „od poz. 4” — [tekst, kolor].
func slot_text(si: int, pad := false) -> Array:
	var key := "%s [%s]" % [tr("SLOT %d") % (si + 1), ui._menu_key("menu_slot_%d" % (si + 1), pad)]
	if si >= Profile.slots():
		return ["%s  ·  %s" % [key, tr("from lv %d") % int(Profile.SLOT_LEVELS[si])], UiTheme.INK_MUTED]
	var eq := String(Profile.equipped[si])
	if eq == "":
		return ["%s  ·  %s" % [key, tr("empty slot")], UiTheme.INK_MUTED]
	return ["%s  ·  %s" % [key, tr(Perks.display_name(eq))], UiTheme.INK]

## Jeden stan perku w wierszu listy: założony · slot N / dostępny / od poz. N — [tekst, kolor].
func perk_state(id: String) -> Array:
	var at := _perk_slot_of(id)
	if at >= 0:
		return [tr("equipped · slot %d") % (at + 1), UiTheme.INK_GAIN]
	if Profile.is_unlocked(id):
		return [tr("available"), UiTheme.INK]
	return [tr("from lv %d") % Perks.unlock_level(id), UiTheme.INK_MUTED]

## Wiersze skutku perku (D3) z `params`: [[etykieta, wartość]] — liczby tylko tu.
static func perk_effects(id: String) -> Array:
	var p: Dictionary = Perks.PERKS[id].get("params", {}) if Perks.PERKS.has(id) else {}
	var out: Array = []
	var tr_ := func(s: String) -> String: return TranslationServer.translate(s)
	if p.has("run_noise_mult"):
		out.append(["RUNNING", tr_.call("noise ×%s") % _num(float(p["run_noise_mult"]))])
	if p.has("revive_time"):
		out.append(["REVIVE", tr_.call("%s s instead of %s s") % [_num(float(p["revive_time"])), _num(preload("res://scripts/player.gd").REVIVE_TIME)]])
	if p.has("throw_mult"):
		out.append(["THROW", tr_.call("range ×%s") % _num(float(p["throw_mult"]))])
	if p.has("upgrade_cost_mult"):
		out.append(["SCRAP COST", "×%s" % _num(float(p["upgrade_cost_mult"]))])
	if p.has("scream_cap"):
		out.append(["SCREAM", tr_.call("+%d Attention at most (instead of +%d)") % [int(p["scream_cap"]), int(NoiseMgr.N_SCREAM)]])
	if p.has("scan_stalker_range"):
		out.append(["SCANNER", tr_.call("Stalker within %d m") % int(roundf(float(p["scan_stalker_range"]) / 16.0))])
	if p.has("self_revive_after"):
		out.append(["SELF-REVIVE", tr_.call("after %s s · 1 heart · once per mission") % _num(float(p["self_revive_after"]))])
	if p.has("extra_hearts"):
		out.append(["HEARTS", "+%d" % int(p["extra_hearts"])])
	return out

static func _num(x: float) -> String:
	var s := ("%d" % int(x)) if is_equal_approx(x, roundf(x)) else ("%.1f" % x)
	return UiTheme.num_text(s)

func _refresh_perks() -> void:
	_head_put(perk_head)
	var lp := Profile.level_progress()
	level_label.text = UiTheme.num_text(tr("LV %d  ·  %d / %d XP") % [Profile.level(), int(lp[0]), int(lp[1])])
	level_bar.frac = clampf(float(lp[0]) / maxf(1.0, float(lp[1])), 0.0, 1.0)
	level_bar.queue_redraw()
	next_label.text = next_unlock(Profile.level())
	next_label.visible = next_label.text != ""
	if ui._perk_slot >= maxi(1, Profile.slots()):
		ui._perk_slot = 0
	Profile.mark_seen("perk:" + String(Perks.ORDER[ui._perk_sel]))       # perk pod kursorem jest obejrzany — kartka na drzwiach gaśnie
	for si in slot_rows.size():
		var st := slot_text(si, Actions.pad_mode)
		_dress_row(slot_rows[si], String(st[0]), st[1], si == ui._perk_slot and si < Profile.slots(), true)
	for i in perk_rows.size():
		var b: Button = perk_rows[i]
		var id := String(b.get_meta("perk"))
		var st := perk_state(id)
		var unlocked := Profile.is_unlocked(id)
		_dress_row(b, "%s   —   %s" % [tr(Perks.display_name(id)), String(st[0])], UiTheme.INK if unlocked else UiTheme.INK_MUTED, i == ui._perk_sel)
		if not unlocked:                                       # stan zablokowanego w kolorze stanu, nazwa przygaszona
			for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(c, st[1])
		(b.get_meta("icon") as PerkIcon).set_perk(id, Color.WHITE if unlocked else Color(0.55, 0.55, 0.5, 0.7))
	var id2 := String(Perks.ORDER[ui._perk_sel])
	role.text = tr(String(PERK_ROLE.get(id2, "")))
	ui._clear_children(effects)
	for r: Array in perk_effects(id2):
		var fr := Widgets.FormRow.new(String(r[0]), String(r[1]))
		fr.set_meta("key", String(r[0]))
		effects.add_child(fr)
	var at := _perk_slot_of(id2)
	var can := perk_can_act()
	_hold_place(ui._p_action, can)                            # D4: zablokowany perk albo zamknięty slot — bez przycisku, powód w wierszu
	if at >= 0:
		ui._p_action.text = tr("Remove from slot %d") % (at + 1)
	else:
		ui._p_action.text = tr("Equip in slot %d") % (ui._perk_slot + 1)
	ui._p_action.disabled = not can
	_sync_tabs()

func _refresh_look() -> void:
	_head_put(look_head)
	var lvl := Profile.level()
	var use3d := Sprites.char3d and Char3D.available()
	if use3d and look_view3 == null:
		look_view3 = ui.Look3DView.new()
		look_view3.custom_minimum_size = Vector2(0, 134)
		look_box.add_child(look_view3)
		ui._l_view3 = look_view3
	look_view.visible = not use3d
	if look_view3 != null:
		look_view3.visible = use3d
	var vw: Control = look_view3 if use3d else look_view
	var gender: int = ui._look_sel % ui.COLS
	var outfit: int = ui._look_sel / ui.COLS
	for o in outfit_rows.size():
		var c := Look.code(gender, o)
		var ok := Look.is_unlocked(c, lvl)
		var worn := Look.outfit_of(Profile.look) == o
		var state := tr("worn") if worn else (tr("available") if ok else tr("from lv %d") % Look.unlock_level(c))
		var col := UiTheme.INK_GAIN if worn else (UiTheme.INK if ok else UiTheme.INK_MUTED)
		_dress_row(outfit_rows[o], "%s   —   %s" % [tr(String(Look.OUTFIT_NAMES[Look.OUTFITS[o]])), state], UiTheme.INK if ok else UiTheme.INK_MUTED, o == outfit)
		if not ok or worn:
			for cc in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
				(outfit_rows[o] as Button).add_theme_color_override(cc, col)
	for g in build_btns.size():
		_dress_toggle(build_btns[g], g == gender)
	for fi in face_btns.size():
		var fb := face_btns[fi] as Button
		var fd: Dictionary = Look.FACES[fi]
		var fbox := StyleBoxFlat.new()
		fbox.bg_color = fd["swatch"] as Color
		fbox.border_color = UiTheme.INK if fi == ui._look_face else Color(UiTheme.PAPER_EDGE, 0.9)
		fbox.set_border_width_all(2 if fi == ui._look_face else 1)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			fb.add_theme_stylebox_override(st, fbox)
	for pi in pal_btns.size():
		var pb := pal_btns[pi] as Button
		var d: Dictionary = Look.PALETTES[pi]
		var locked := lvl < int(d["level"])
		var pbox := StyleBoxFlat.new()
		pbox.bg_color = (d["swatch"] as Color) if not locked else (d["swatch"] as Color).lerp(UiTheme.PAPER_SEL, 0.65)
		pbox.border_color = UiTheme.INK if pi == ui._look_pal else Color(UiTheme.PAPER_EDGE, 0.9)
		pbox.set_border_width_all(2 if pi == ui._look_pal else 1)
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			pb.add_theme_stylebox_override(st, pbox)
		pb.text = str(int(d["level"])) if locked else ""      # zablokowany kolor: numer poziomu na próbce
		pb.add_theme_font_size_override("font_size", 7)
		for fc in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			pb.add_theme_color_override(fc, UiTheme.INK)
	var h_lv := Look.head_level(ui._look_head)
	head_val.text = tr(Look.head_name(ui._look_head)) + ("" if lvl >= h_lv else " · " + tr("from lv %d") % h_lv)
	head_val.add_theme_color_override("font_color", UiTheme.INK if lvl >= h_lv else UiTheme.INK_MUTED)
	var b_lv := Look.back_level(ui._look_back)
	back_val.text = tr(Look.back_name(ui._look_back)) + ("" if lvl >= b_lv else " · " + tr("from lv %d") % b_lv)
	back_val.add_theme_color_override("font_color", UiTheme.INK if lvl >= b_lv else UiTheme.INK_MUTED)
	var c2 := _selected_look()
	vw.call("set_code", c2)
	vw.modulate = Color.WHITE if _look_ok(c2) else Color(0.55, 0.55, 0.55)
	look_text.text = tr(String(OUTFIT_ROLE.get(Look.OUTFITS[outfit], "")))
	if not _look_ok(c2):
		look_text.text += "  " + tr("Unlocks at level %d.") % _look_level(c2)
	var can := look_can_act()
	_hold_place(ui._l_action, can)                            # noszony albo zablokowany — bez przycisku (stan w wierszu)
	ui._l_action.disabled = not can
	ui._l_action.text = tr("Equip")
	_sync_tabs()

## Przełącznik na papierze (SYLWETKA): wybrany w ramce atramentu.
## Pasek akcji szafki: niemożliwa czynność chowa przycisk, ale zostawia jego miejsce — karta nie zmienia wysokości przy wyborze
## noszonego stroju albo zablokowanego perku (wysokość `tall` rośnie tylko przy pierwszym pokazaniu paska).
static func _hold_place(b: Button, on: bool) -> void:
	b.visible = true
	b.modulate.a = 1.0 if on else 0.0
	b.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE

static func _dress_toggle(b: Button, on: bool) -> void:
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = UiTheme.PAPER_SEL if on else (Color(UiTheme.PAPER_SEL, 0.4) if st == "hover" else Color(0, 0, 0, 0))
		sb.border_color = UiTheme.INK if on else Color(UiTheme.PAPER_EDGE, 0.9)
		sb.set_border_width_all(1)
		sb.content_margin_left = 6.0
		sb.content_margin_right = 6.0
		b.add_theme_stylebox_override(st, sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, UiTheme.INK if on else UiTheme.INK_MUTED)

## Wiersz wybranej pozycji (efekt udanej operacji, card_fx.gd).
func sel_row() -> Control:
	if ui._page == 2 and ui._perk_sel < perk_rows.size():
		return perk_rows[ui._perk_sel]
	if ui._page == 3:
		var o: int = ui._look_sel / ui.COLS
		return outfit_rows[o] if o < outfit_rows.size() else null
	return null

# ---------------------------------------------------------------- taśma

## Taśma sterowania szafki (D9): tylko klawisze, które teraz coś robią; nazwy z rejestru akcji.
func hint(pad: bool) -> String:
	var parts: Array = []
	var ud: String = ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad)
	var nums: String = ui._cap("menu_slot_1", pad) + " / " + ui._cap("menu_slot_2", pad)
	if ui._page == 3:
		parts.append(StationKit.tape_entry("rows", tr("%s outfit") % ud))
		parts.append(StationKit.tape_entry("tabs", tr("%s color") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad))))
		parts.append(StationKit.tape_entry("switch", tr("%s build") % nums))
		if look_can_act():
			parts.append(StationKit.tape_entry("act", tr("%s wear") % ui._cap("menu_accept", pad)))
		parts.append(StationKit.tape_entry("extra", tr("%s face") % ui._cap("menu_inspect", pad)))
		parts.append(StationKit.tape_entry("extra", tr("%s head") % ui._cap("menu_alt", pad)))
		parts.append(StationKit.tape_entry("extra", tr("%s pack") % ui._cap("menu_details", pad)))
		parts.append(StationKit.tape_entry("pages", tr("%s perks") % ui._cap("menu_tab", pad)))
	else:
		parts.append(StationKit.tape_entry("rows", tr("%s perk") % ud))
		if Profile.slots() > 1:
			parts.append(StationKit.tape_entry("switch", tr("%s perk slot") % nums))
		if perk_can_act():
			var id := String(Perks.ORDER[ui._perk_sel])
			parts.append(StationKit.tape_entry("act", (tr("%s remove") if _perk_slot_of(id) >= 0 else tr("%s equip")) % ui._cap("menu_accept", pad)))
		parts.append(StationKit.tape_entry("pages", tr("%s look") % ui._cap("menu_tab", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)

# ---------------------------------------------------------------- K3: świat

## Nakładka etykiet nad naszywkami i strojem w szafce (budowana raz, z panelem; jak etykiety przedmiotów ławy Z5).
func build_world_labels() -> void:
	world_labels = Control.new()
	world_labels.name = "LockerLabels"
	world_labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_labels.visible = false
	world_labels.draw.connect(func() -> void:
		for l: Array in _world_lines:
			Widgets.draw_label_line(world_labels, l[0], l[1]))
	ui.add_child(world_labels)

## Wybór karty dla szafki w świecie (co klatkę, workshop_ui.gd `_process`): na PERKACH wybrany slot świeci, na WYGLĄDZIE wybrany strój
## wisi z przodu i świeci; etykiety „SLOT 1 · WETERAN” nad naszywkami albo nazwa stroju nad nim. Zamknięty panel — szafka pokazuje
## to, co gracz nosi.
func sync_world() -> void:
	var st = ui._bench_state() if ui._open and ui._mode == "locker" else null
	if st != null and st.has_method("set_locker_pick"):
		var c := _selected_look()
		st.set_locker_pick(c if ui._page == 3 else Profile.look, ui._perk_slot if ui._page == 2 else -1, Settings.fx_mult() > 0.0)
	if world_labels == null:
		return
	world_labels.visible = st != null and ui._slide <= 0.0 and ui._card.modulate.a > 0.98
	if not world_labels.visible:
		return
	var want: Array = []                                       # [tekst, węzeł, wybrany, slot (-1 — strój)]
	if ui._page == 2:
		for si in Profile.slots():
			var eq := String(Profile.equipped[si])
			want.append([(tr("SLOT %d") % (si + 1)) + "  ·  " + (tr(Perks.display_name(eq)).to_upper() if eq != "" else tr("empty slot")), si, si == ui._perk_slot, si])
	else:
		var c := _selected_look()
		want.append([tr(Look.display_name(c)), -1, true, -1])
	var sig := str(want)
	if sig != _world_sig:
		_world_sig = sig
		for b in _world_btns:
			(b as Node).queue_free()
		_world_btns.clear()
		for w: Array in want:
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			b.text = String(w[0])
			Widgets.world_label(b, bool(w[2]))
			b.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
			b.set_meta("slot", int(w[3]))
			if int(w[3]) >= 0:
				b.pressed.connect(_pick_slot.bind(int(w[3])))
			world_labels.add_child(b)
			_world_btns.append(b)
	var band: Vector2 = ui.focus_band()
	var left: float = band.x * ui.size.x + 8.0
	var right: float = band.y * ui.size.x - 8.0
	_world_lines.clear()
	var prev_y := -INF
	for b: Button in _world_btns:
		var si := int(b.get_meta("slot"))
		var a := world_anchor(si)
		b.visible = a.is_finite()
		if not b.visible:
			continue
		b.size = b.get_combined_minimum_size()
		# etykieta na prawo od naszywki (drzwi stoją po lewej stronie kadru), jedna pod drugą bez nachodzenia
		var y := maxf(a.y - b.size.y * 0.5 - (34.0 if si < 0 else 0.0), prev_y + 6.0)
		var x := clampf(a.x + 46.0, left, maxf(left, right - b.size.x))
		b.position = Vector2(x, clampf(y, 8.0, ui.size.y - b.size.y - 8.0))
		prev_y = b.position.y + b.size.y
		_world_lines.append([a, b.position + Vector2(0.0, b.size.y * 0.5)])
	world_labels.queue_redraw()

## Punkt ekranu (układ panelu) naszywki slotu `si` (−1 — wybranego stroju) z rzutu kadru kamery świata; INF — brak albo poza kadrem.
func world_anchor(si: int) -> Vector2:
	var st = ui._bench_state()
	var n: Node3D = (st.patch_node(si) if si >= 0 else st.outfit_node()) if st != null and st.has_method("patch_node") else null
	if n == null or ui.size.y <= 0.0 or not n.is_inside_tree():
		return Vector2(INF, INF)
	var box := AABB()
	var first := true
	for mi in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return Vector2(INF, INF)
	var p := box.get_center() if si >= 0 else Vector3(box.get_center().x, box.end.y - box.size.y * 0.2, box.get_center().z)
	var aspect: float = ui.size.x / ui.size.y
	var q: Vector3 = StationShot.project(p, ui._station.focus_frame(aspect, ui.focus_band(), 0.0), aspect)
	if q.z <= 0.0:
		return Vector2(INF, INF)
	return Vector2((q.x + 1.0) * 0.5 * ui.size.x, (1.0 - q.y) * 0.5 * ui.size.y)

func hide_world() -> void:
	if world_labels != null:
		world_labels.visible = false
	var st = ui._bench_state()
	if st != null and st.has_method("set_locker_pick"):
		st.set_locker_pick(-1, -1, false)
