extends "res://scripts/stations/station_view.gd"
## Teczka ROZWÓJ (UPGRADES_CLARITY_PLAN.md P1, E1): mapa wszystkich części na jednej karcie — dwie podzakładki teczki, ŁAWA (bronie
## podstawowe, części kupowane za złom) i PRACOWNIA (bronie specjalne, części ze zlecenia), po 6 wierszy broni. Wiersz = broń z licznikiem
## „3 / 7” i gniazdami z węzłami części (krótkie nazwy `short`), a broń zablokowana — jeden powód zamiast węzłów. Kolor i kształt węzła
## to etap części z `upgrades.gd` (ten sam napis na każdym stanowisku). Pod wierszami pas wybranej części: nazwa, etap, słowo roli,
## klasa wymiany, najważniejsze zmiany, następny krok z miejscem i łącznym kosztem oraz akcja możliwa przy tym stanowisku.
## Strona 4 karty stanowiska (workshop_ui.gd) na ławie, w pracowni i przy tokarce ([TAB]); karta bez przewijania.

const Parts := preload("res://scripts/parts.gd")
const Weapons := preload("res://scripts/weapons.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const RowPool := preload("res://scripts/stations/row_pool.gd")
const Actions := preload("res://scripts/actions.gd")
const Pen := Widgets.Pen

const BENCH_KEYS := ["m83", "p64", "spread12", "srut8", "maczeta", "kilof"]
const LAB_KEYS := ["lr7", "hkm9", "gniew4", "widmo1", "sokol6", "ciegno6"]
const SUB_NAMES := ["BENCH", "LAB"]
const NODE_FONT := 8
const NAME_W := 66.0                 ## szerokość kolumny nazwy broni w wierszu

## Węzeł części: krótka nazwa w obrysie, kolor i kształt wg etapu (wypełniony — zamontowana / stać cię / w toku, obrys — drużyna ma /
## schemat / znaleziona, przerywany — brakuje). Wybrany ma podkreślenie atramentem; cel (E4) — bursztynową obwódkę.
class PartNode extends Button:
	var id := ""
	var stage := -1                    ## etap, w który węzeł jest ubrany; -1 — jeszcze żaden
	var picked := false
	var target := false
	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		add_theme_font_size_override("font_size", NODE_FONT)
		add_theme_constant_override("outline_size", 0)
		custom_minimum_size = Vector2(0, 17)
	func dress(st: int, sel: bool, tgt: bool) -> void:
		if st == stage and sel == picked and tgt == target:
			return
		if st != stage:
			stage = st
			_restyle(st)
		picked = sel
		target = tgt
		queue_redraw()
	func _restyle(st: int) -> void:
		var col := Upgrades.color_of(st)
		var filled := st in [Upgrades.Stage.FITTED, Upgrades.Stage.BUY, Upgrades.Stage.ORDER, Upgrades.Stage.RESEARCH, Upgrades.Stage.QUEUED,
			Upgrades.Stage.MACHINING]
		var fg := UiTheme.INK
		if filled:
			fg = Color("efe6d2") if st == Upgrades.Stage.FITTED else Color("15100a")
		elif st == Upgrades.Stage.OWNED:
			fg = UiTheme.INK_GAIN
		elif st == Upgrades.Stage.SHORT:
			fg = UiTheme.INK_MUTED
		for s in ["normal", "hover", "pressed", "focus", "disabled"]:
			var b := StyleBoxFlat.new()
			b.bg_color = col if filled else (Color(col, 0.16) if st in [Upgrades.Stage.OWNED, Upgrades.Stage.SCHEMATIC, Upgrades.Stage.FOUND] else Color(0, 0, 0, 0))
			if s == "hover":
				b.bg_color = b.bg_color.lightened(0.12) if filled else Color(UiTheme.INK, 0.08)
			b.border_color = Color(0, 0, 0, 0) if st == Upgrades.Stage.SHORT else (col.darkened(0.35) if filled else col)
			b.set_border_width_all(1)
			b.set_corner_radius_all(8)
			b.content_margin_left = 6
			b.content_margin_right = 6
			b.content_margin_top = 1
			b.content_margin_bottom = 1
			add_theme_stylebox_override(s, b)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "font_disabled_color"]:
			add_theme_color_override(c, fg)
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		if stage == Upgrades.Stage.SHORT:                          # przerywany obrys: brakuje złomu albo próbek
			var col := UiTheme.INK_MUTED
			var dash := 3.0
			var x := 6.0
			while x < size.x - 6.0:
				draw_line(Vector2(x, 0.5), Vector2(minf(x + dash, size.x - 6.0), 0.5), col, 1.0)
				draw_line(Vector2(x, size.y - 0.5), Vector2(minf(x + dash, size.x - 6.0), size.y - 0.5), col, 1.0)
				x += dash * 2.0
			draw_line(Vector2(0.5, 5.0), Vector2(0.5, size.y - 5.0), col, 1.0)
			draw_line(Vector2(size.x - 0.5, 5.0), Vector2(size.x - 0.5, size.y - 5.0), col, 1.0)
		if stage in [Upgrades.Stage.RESEARCH, Upgrades.Stage.QUEUED, Upgrades.Stage.MACHINING]:      # znak „w toku”: zegar
			var c := Vector2(size.x - 6.5, size.y * 0.5)
			draw_arc(c, 3.0, 0.0, TAU, 12, Color("15100a"), 1.0)
			draw_line(c, c + Vector2(0, -2.2), Color("15100a"), 1.0)
			draw_line(c, c + Vector2(1.6, 0), Color("15100a"), 1.0)
		if stage == Upgrades.Stage.FOUND:                          # znak „znaleziona”: gwiazdka
			var c2 := Vector2(size.x - 6.5, size.y * 0.5)
			var pts := PackedVector2Array()
			for i in 10:
				var a := -PI * 0.5 + float(i) * PI / 5.0
				pts.append(c2 + Vector2(cos(a), sin(a)) * (3.2 if i % 2 == 0 else 1.4))
			draw_colored_polygon(pts, UiTheme.ACCENT.darkened(0.3))
		if target:
			draw_rect(r.grow(1.5), UiTheme.ACCENT, false, 1.5)
		if picked:
			draw_rect(Rect2(3.0, size.y + 1.5, size.x - 6.0, 2.0), UiTheme.INK)

## Wiersz jednej broni: nazwa z licznikiem i węzły jej części albo powód blokady. Powstaje raz (`_new_row`), a `_build_rows` zmienia w nim
## tylko to, co zależy od etapów części, kursora i języka.
class GunRow extends HBoxContainer:
	var key := ""
	var title: Label
	var count: Label
	var why: Label                     ## broń zablokowana: powód zamiast węzłów
	var caps: Array[Label] = []        ## nazwy gniazd
	var nodes: Array[PartNode] = []
	var lit := true                    ## nazwa pełnym atramentem — wiersz pod kursorem
	func light(on: bool) -> void:
		if on != lit:
			lit = on
			title.add_theme_color_override("font_color", UiTheme.INK if on else UiTheme.INK_MUTED)

## „i” w rzędzie zakładek teczki: okrągły znak instrukcji w kolorze akcentu; otwiera kartę „Jak ulepszać broń”.
class InfoButton extends Button:
	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		text = ""
		custom_minimum_size = Vector2(18, 18)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		for s in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
			add_theme_stylebox_override(s, StyleBoxEmpty.new())
	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 1.0
		var col := UiTheme.ACCENT.lightened(0.15) if is_hovered() else UiTheme.ACCENT
		draw_circle(c, r, col)
		draw_arc(c, r, 0.0, TAU, 24, col.darkened(0.4), 1.0, true)
		var ink := Color("15100a")
		draw_circle(c + Vector2(0, -r * 0.45), maxf(1.2, r * 0.16), ink)
		draw_rect(Rect2(c.x - r * 0.12, c.y - r * 0.15, r * 0.24, r * 0.72), ink)
	func _notification(what: int) -> void:
		if what in [NOTIFICATION_MOUSE_ENTER, NOTIFICATION_MOUSE_EXIT]:
			queue_redraw()

var body: VBoxContainer
var sub := 0                          ## 0 — ŁAWA, 1 — PRACOWNIA
var row := 0                          ## wybrany wiersz broni w podzakładce
var col := 0                          ## wybrany węzeł w wierszu
var _head: Widgets.FormHead
var _tabs: Array[Widgets.FolderTab] = []
var _summary: Label
var _rows_box: VBoxContainer
var _rows: Array[GunRow] = []         ## wiersze bieżącej podzakładki
var _row_pool: RowPool                ## … i drugiej, gdy była już otwarta: każda broń ma swój wiersz na stałe
var _s_name: Label
var _s_stage: Label
var _s_stage_box: PanelContainer
var _s_role: Label
var _s_plus: Label
var _s_minus: Label
var _s_minor: Label
var _s_next: Label
var _act: Button
var _strip: VBoxContainer             ## pas wybranej części (miękkie przejście przy zmianie części)
var _info: Button                     ## „i” — karta „Jak ulepszać broń” (Upgrades.guide_*; to samo [V])

func keys() -> Array:
	return LAB_KEYS if sub == 1 else BENCH_KEYS

## Buduje kartę teczki (raz, w workshop_ui._ready).
func build() -> VBoxContainer:
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 0)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	for i in 2:
		var t := Widgets.FolderTab.new()
		t.pressed.connect(set_sub.bind(i))
		tabs.add_child(t)
		_tabs.append(t)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(fill)
	_info = InfoButton.new()
	_info.pressed.connect(func() -> void: ui.show_guide())
	tabs.add_child(_info)
	body.add_child(tabs)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 3)
	_head = Widgets.FormHead.new(11, 7)
	inner.add_child(_head)
	_summary = Pen.typed("", 8, UiTheme.INK_MUTED)
	inner.add_child(_summary)
	inner.add_child(Widgets.paper_rule())
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 2)
	inner.add_child(_rows_box)
	_row_pool = RowPool.new(_rows_box)
	inner.add_child(Widgets.paper_rule())
	var strip := VBoxContainer.new()                          # pas wybranej części
	_strip = strip
	strip.add_theme_constant_override("separation", 1)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	_s_name = UiTheme.ink("", 12)
	_s_name.add_theme_font_override("font", UiTheme.display_font(700))
	_s_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_s_name.clip_text = true
	top.add_child(_s_name)
	_s_stage_box = PanelContainer.new()
	_s_stage = UiTheme.ink("", 8)
	_s_stage.add_theme_font_override("font", UiTheme.whisper_font())
	_s_stage_box.add_child(_s_stage)
	_s_stage_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_s_stage_box)
	strip.add_child(top)
	_s_role = Pen.typed("", 8)
	strip.add_child(_s_role)
	_s_plus = UiTheme.ink("", 9, UiTheme.INK_GAIN)
	_s_plus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	strip.add_child(_s_plus)
	_s_minus = UiTheme.ink("", 9, UiTheme.INK_COST)
	_s_minus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	strip.add_child(_s_minus)
	_s_minor = UiTheme.ink("", 8, UiTheme.INK_MUTED)
	_s_minor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	strip.add_child(_s_minor)
	_s_next = Pen.typed("", 9)
	_s_next.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	strip.add_child(_s_next)
	inner.add_child(strip)
	var push := Control.new()                                 # na ławie kartka ma wysokość karty BROŃ — akcja na dole, jak pasek akcji ARMS
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner.add_child(push)
	_act = Button.new()
	_act.focus_mode = Control.FOCUS_NONE
	_act.add_theme_font_size_override("font_size", 10)
	_act.pressed.connect(act)
	inner.add_child(_act)
	var paper: Control = ui._v_fx._paper(inner)
	paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(paper)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL       # korpus wypełnia przewijany pas (ScrollContainer rozciąga tylko EXPAND)
	return body

## Wejście do teczki (strona 4): podzakładka stanowiska, wiersz broni wybranej na karcie broni, węzeł pierwszej części, którą da się teraz
## posunąć (stać cię, schemat), inaczej pierwszy.
func enter() -> void:
	sub = 1 if ui._mode in ["lab", "lathe"] else 0
	var key := String(Weapons.def(int(ui.LIST[ui._sel])).key) if ui._sel >= 0 and ui._sel < ui.LIST.size() else ""
	if key in LAB_KEYS:
		sub = 1
	elif key in BENCH_KEYS:
		sub = 0
	row = maxi(0, keys().find(key))
	col = _best_col(String(keys()[row]))
	Scrap.note_upgrade("dev_open", {"from": String(ui._mode)})

func _best_col(key: String) -> int:
	var ids := _ids(key)
	for i in ids.size():
		if Upgrades.stage(String(ids[i])) in [Upgrades.Stage.BUY, Upgrades.Stage.ORDER, Upgrades.Stage.SCHEMATIC]:
			return i
	return 0

## Części broni w kolejności gniazd (SLOT_ORDER), jak węzły w wierszu.
func _ids(key: String) -> Array:
	var out: Array = []
	for s in Parts.slots_of(key):
		for p in Parts.in_slot(key, String(s)):
			out.append(String(p["id"]))
	return out

func set_sub(i: int) -> void:
	if i == sub:
		refresh()
		return
	sub = clampi(i, 0, 1)
	row = 0
	col = _best_col(String(keys()[0]))
	Audio.play("ui_click", Audio.BUS_UI, -12.0, 1.1)
	ui._refresh()
	ui.soften(_rows_box)
	ui.soften(_strip)

## Wybrana część ("" — wiersz bez węzłów: broń zablokowana).
func selected() -> String:
	var ids := _ids(String(keys()[row]))
	if _locked(String(keys()[row])) or ids.is_empty():
		return ""
	return String(ids[clampi(col, 0, ids.size() - 1)])

func _locked(key: String) -> bool:
	var w := Weapons.index_of(key)
	return w < 0 or not Scrap.is_unlocked(w)

func refresh() -> void:
	if body == null:
		return
	for i in _tabs.size():
		_tabs[i].text = tr(String(SUB_NAMES[i]))
		_tabs[i].set_lit(i == sub)
	var all_owned := 0
	var all_total := 0
	var can_now := 0
	var busy := 0
	var sums := {}                                             # broń → podsumowanie jej części
	for k in BENCH_KEYS + LAB_KEYS:
		var s := Upgrades.weapon_summary(String(k))
		sums[k] = s
		all_owned += int(s["owned"])
		all_total += int(s["total"])
		can_now += int(s["can_now"])
		busy += int(s["busy"])
	_head.put(tr("DEVELOPMENT FILE"), tr("PARTS %d / %d") % [all_owned, all_total])
	_summary.text = tr("Ready to buy or order: %d  ·  in progress: %d") % [can_now, busy]
	if Profile.target != "":                                    # E4: cel postaci w nagłówku teczki
		_summary.text += "  ·  " + tr("target: %s") % Upgrades.short_name(Profile.target)
	_build_rows(sums)
	_fill_strip()

func _build_rows(sums: Dictionary) -> void:
	_rows.clear()
	var sel_id := selected()
	_row_pool.begin()
	for ri in keys().size():
		var key := String(keys()[ri])
		var locked := _locked(key)
		var line: GunRow = _row_pool.take(StringName(("locked " if locked else "parts ") + key), _new_row.bind(key, ri, locked))
		var sum: Dictionary = sums[key]
		line.light(ri == row)
		line.count.text = "%d / %d" % [int(sum["owned"]), int(sum["total"])]
		if locked:
			line.why.text = tr("Locked: %s") % String(sum["locked_reason"])
		var slots := Parts.slots_of(key)
		for i in line.caps.size():
			line.caps[i].text = tr(Parts.slot_name(key, String(slots[i]))).to_lower()
		for n in line.nodes:
			n.text = Upgrades.short_name(n.id)
			n.dress(Upgrades.stage(n.id), ri == row and n.id == sel_id, n.id == Profile.target)
		_rows.append(line)
	_row_pool.end()

## Wiersz broni `key`, zawsze `ri`-ty na swojej podzakładce; węzły w kolejności `_ids`.
func _new_row(key: String, ri: int, locked: bool) -> GunRow:
	var w := Weapons.index_of(key)
	var line := GunRow.new()
	line.key = key
	line.add_theme_constant_override("separation", 6)
	var name_col := VBoxContainer.new()
	name_col.custom_minimum_size.x = NAME_W
	name_col.add_theme_constant_override("separation", -2)
	line.title = UiTheme.ink(String(Weapons.def(w).name) if w >= 0 else key, 11)
	line.title.add_theme_font_override("font", UiTheme.display_font(700))
	name_col.add_child(line.title)
	line.count = Pen.typed("", 7, UiTheme.INK_MUTED)
	name_col.add_child(line.count)
	line.add_child(name_col)
	if locked:
		line.why = Pen.typed("", 8, UiTheme.INK_MUTED)
		line.why.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(line.why)
		return line
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 3)
	for s in Parts.slots_of(key):
		var grp := HBoxContainer.new()
		grp.add_theme_constant_override("separation", 3)
		var cap := Pen.typed("", 7, UiTheme.INK_MUTED)
		cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grp.add_child(cap)
		line.caps.append(cap)
		for p in Parts.in_slot(key, String(s)):
			var n := PartNode.new()
			n.id = String(p["id"])
			n.pressed.connect(_pick.bind(ri, line.nodes.size()))
			grp.add_child(n)
			line.nodes.append(n)
		flow.add_child(grp)
	line.add_child(flow)
	return line

func _pick(r: int, c: int) -> void:
	if r == row and c == col:
		return
	row = r
	col = c
	Audio.play("ui_click", Audio.BUS_UI, -14.0)
	ui._refresh()
	ui.soften(_strip)

## Pas wybranej części (P1): nazwa, etap, rola i klasa wymiany, plusy, prawdziwe minusy, zwinięte drobne, następny krok, akcja.
func _fill_strip() -> void:
	var id := selected()
	var key := String(keys()[row])
	if id == "":
		var w := Weapons.index_of(key)
		_s_name.text = String(Weapons.def(w).name) if w >= 0 else key
		_dress_chip(Upgrades.Stage.LOCKED, tr("WEAPON LOCKED"))
		_s_role.text = ""
		_s_plus.text = ""
		_s_minus.text = ""
		_s_minor.text = ""
		_s_next.text = Scrap.lock_text(w) if w >= 0 else ""
		_s_next.add_theme_color_override("font_color", UiTheme.INK_MUTED)
		_dress_act("", false)
		return
	var st := Upgrades.state(id)
	_s_name.text = Upgrades.part_name(id) + (("  ·  " + tr("TARGET")) if id == Profile.target else "")
	_dress_chip(int(st["stage"]), String(st["label"]))
	var rows := Upgrades.part_changes(id)
	var role := ""
	var plus: Array[String] = []
	var minus: Array[String] = []
	for c: Dictionary in rows:
		if int(c["kind"]) > 0:
			if role == "" and String(c["role"]) != "":
				role = tr(String(c["role"])).to_upper()
			if plus.size() < 3:
				plus.append("%s %s" % [String(c["label"]), String(c["text"])])
		elif int(c["kind"]) < 0 and not Upgrades.is_trivial(c) and minus.size() < 3:
			minus.append("%s %s" % [String(c["label"]), String(c["text"])])
	var cls := Upgrades.trade_class(id)
	_s_role.text = ("%s  ·  %s" % [role, Upgrades.trade_label(cls)]) if role != "" else Upgrades.trade_label(cls)
	_s_role.add_theme_color_override("font_color", Upgrades.trade_color(cls))
	_s_plus.text = ("+  " + "   ".join(plus)) if not plus.is_empty() else ""
	_s_minus.text = ("−  " + "   ".join(minus)) if not minus.is_empty() else ""
	var minor := Upgrades.trivial_text(rows)
	_s_minor.text = (tr("minor: %s") % minor) if minor != "" else ""
	_s_next.text = "%s  ·  %s" % [tr(String(Upgrades.STATIONS.get(String(st["station"]), "MISSION"))), String(st["next"])] if String(st["station"]) != "" else String(st["next"])
	_s_next.add_theme_color_override("font_color", UiTheme.INK if int(st["stage"]) != Upgrades.Stage.SHORT else UiTheme.INK_COST)
	var verb := action_text(id)
	_dress_act(verb, verb != "")

func _dress_chip(st: int, text: String) -> void:
	_s_stage.text = text
	var b := StyleBoxFlat.new()
	var col := Upgrades.color_of(st)
	b.bg_color = col
	b.set_corner_radius_all(2)
	b.content_margin_left = 5
	b.content_margin_right = 5
	b.content_margin_top = 1
	b.content_margin_bottom = 1
	_s_stage_box.add_theme_stylebox_override("panel", b)
	_s_stage.add_theme_color_override("font_color", Color("efe6d2") if st in [Upgrades.Stage.FITTED, Upgrades.Stage.OWNED, Upgrades.Stage.LOCKED, Upgrades.Stage.SHORT] else Color("15100a"))

## Napis akcji przy tym stanowisku dla części `id` ("" — tu nic się nie da zrobić; następny krok mówi, gdzie).
func action_text(id: String) -> String:
	var st := Upgrades.stage(id)
	match ui._mode:
		"bench":
			match st:
				Upgrades.Stage.BUY:
					return tr("Buy  ·  %d scrap") % Scrap.part_cost(id)
				Upgrades.Stage.OWNED:
					return tr("Fit it on the gun")
				Upgrades.Stage.FITTED:
					return tr("Show on the gun")
		"lab":
			if st == Upgrades.Stage.ORDER:                                # E3: zlecenie łączone — badanie + toczenie jedną płatnością
				return tr("Order the part  ·  %s") % Upgrades.cost_text(Upgrades.total_cost(id))
		"lathe":
			if st == Upgrades.Stage.SCHEMATIC and Scrap.bank >= Scrap.machine_price(id):
				return (tr("Queue for the lathe  ·  %d scrap") if Scrap.lathe.size() >= Scrap.LATHE_SLOTS else tr("Machine  ·  %d scrap")) % Scrap.machine_price(id)
	return ""

func _dress_act(verb: String, ok: bool) -> void:
	_act.text = ("[%s]  %s" % [ui._menu_key("menu_accept", Actions.pad_mode), verb]) if ok else tr("Nothing to do here — see the next step")
	_act.disabled = not ok
	var boxes := StationKit.action_boxes("ready" if ok else "")
	for k in ["normal", "hover", "pressed", "disabled", "focus"]:
		_act.add_theme_stylebox_override(k, boxes[k])
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		_act.add_theme_color_override(c, boxes["fg"])
	_act.add_theme_constant_override("outline_size", 0)

## Akcja wybranej części przy tym stanowisku: kup (ława), zbadaj (pracownia), zleć toczenie (tokarka), zamontuj / pokaż — przejście
## do karty broni z tą częścią pod kursorem.
func act() -> void:
	var id := selected()
	if id == "" or action_text(id) == "":
		return
	ui._note_act()
	var st := Upgrades.stage(id)
	var p := Parts.get_part(id)
	var w := Weapons.index_of(String(p["weapon"]))
	match st:
		Upgrades.Stage.BUY:
			Scrap.request_part(id)
		Upgrades.Stage.ORDER:
			Scrap.request_research(id)
		Upgrades.Stage.SCHEMATIC:
			Scrap.request_machining(id)
		Upgrades.Stage.OWNED, Upgrades.Stage.FITTED:
			var li: int = ui.LIST.find(w)
			if li >= 0:
				ui._v_bench._select(li)
				ui._opt = (ui._v_bench._options(w) as Array).find({"slot": String(p["slot"]), "id": id})
				ui._set_page(0)

## Klawisze teczki: w górę / w dół — broń, w lewo / w prawo — część, 1 / 2 — ŁAWA / PRACOWNIA. true — obsłużone.
func key(event: InputEvent) -> bool:
	if event.is_action_pressed("menu_up") or event.is_action_pressed("menu_down"):
		var n := keys().size()
		row = posmod(row + (-1 if event.is_action_pressed("menu_up") else 1), n)
		col = clampi(col, 0, maxi(0, _ids(String(keys()[row])).size() - 1))
		Audio.play("ui_click", Audio.BUS_UI, -14.0)
		ui._refresh()
		ui.soften(_strip)
		return true
	if event.is_action_pressed("menu_left") or event.is_action_pressed("menu_right"):
		var ids := _ids(String(keys()[row]))
		if ids.is_empty() or _locked(String(keys()[row])):
			return true
		col = posmod(col + (-1 if event.is_action_pressed("menu_left") else 1), ids.size())
		Audio.play("ui_click", Audio.BUS_UI, -14.0)
		ui._refresh()
		ui.soften(_strip)
		return true
	if event.is_action_pressed("menu_slot_1") or event.is_action_pressed("menu_slot_2"):
		set_sub(0 if event.is_action_pressed("menu_slot_1") else 1)
		return true
	if event.is_action_pressed("menu_inspect"):
		toggle_target()
		return true
	return false

## Cel ulepszeń (E4, D4): wybrana część staje się celem postaci albo przestaje nim być; gotowa część i broń zablokowana — bez zmiany.
func toggle_target() -> void:
	var id := selected()
	if id == "" or Scrap.has_part(id) or _locked(String(keys()[row])):
		return
	Profile.set_target(id, String(ui._mode))
	Audio.play("ui_click", Audio.BUS_UI, -10.0)
	ui._refresh()

## Czy wybraną część można ustawić jako cel (taśma sterowania).
func can_target() -> bool:
	var id := selected()
	return id != "" and not Scrap.has_part(id) and not _locked(String(keys()[row]))

## Taśma sterowania teczki.
func hint(pad: bool) -> String:
	var parts: Array = [StationKit.tape_entry("rows", tr("%s weapon") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad))),
		StationKit.tape_entry("tabs", tr("%s part") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad))),
		StationKit.tape_entry("switch", tr("%s bench / lab") % (ui._cap("menu_slot_1", pad) + " / " + ui._cap("menu_slot_2", pad)))]
	var id := selected()
	if id != "" and action_text(id) != "":
		parts.append(StationKit.tape_entry("act", tr("%s act") % ui._cap("menu_accept", pad)))
	if can_target():
		parts.append(StationKit.tape_entry("extra", (tr("%s clear target") if id == Profile.target else tr("%s set target")) % ui._cap("menu_inspect", pad)))
	parts.append(StationKit.tape_entry("extra", tr("%s guide") % ui._cap("menu_details", pad)))
	parts.append(StationKit.tape_entry("pages", tr("%s tabs") % ui._cap("menu_tab", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)
