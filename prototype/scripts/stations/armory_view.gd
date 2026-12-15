extends PanelContainer
## Karta zbrojowni (ARMORY_CLARITY_PLAN.md Z1, D1–D5, D13): ta sama karta co stanowiska Kryjówki — tabliczka znamionowa, zakładki teczki,
## papierowa KSIĄŻKA WYDAŃ BRONI, wiersz na broń z jednym stanem, paski porównania z bronią, którą zastąpisz, pasek akcji z dwoma celami
## i taśma z klawiszami. Gablota (`cabinet`) — zakładki I · II · III i trzy wiersze; broń na ziemi ([H], D13) — sama broń, bez zakładek
## i wierszy; szafa strzelnicy (D11, range3d/range_locker.gd) — własne zakładki BROŃ / CZĘŚCI, wiersze i przyciski przez klucze `plate`, `tabs`,
## `form`, `note`, `buttons`, `tape` (niżej w `fill`). Tylko obraz: wybór rzędu, gabloty i slotu oraz wzięcie idą jak dotąd przez weapon_controller.gd (sygnały niżej łapie
## weapon_inspect.gd). Karta mieszka w weapon_inspect.gd, nie w workshop_ui.gd (odstępstwo od D1 — plan §6).

signal row_picked(row: int)
signal tab_picked(index: int)
signal take_picked(slot: int)               ## slot celu 0 / 1; -1 — zwykłe wzięcie (broń w ręku: amunicja, broń boczna, biała)

const UiTheme := preload("res://scripts/ui_theme.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const Codex := preload("res://scripts/codex.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Ammo := preload("res://scripts/ammo.gd")
const Actions := preload("res://scripts/actions.gd")
const WeaponDef := preload("res://scripts/weapon_def.gd")

const CARD_W := 470.0                       ## stała szerokość karty przed skalą (jak karty z boku: treść się w niej mieści, nie rośnie)
const ROMAN := ["I", "II", "III", "IV"]
## Grupy gablot kryjówki (D2): [zakładka, druga linia tabliczki]. Indeks gabloty jak w level.gd (`cabinet`).
const GROUPS := [["RIFLES", "RIFLES AND SHOTGUNS"], ["BEAM", "BEAM, FIRE AND BLAST"], ["PRECISION", "PRECISION"]]
const COND_WARN := 70.0                     ## stan techniczny pokazujemy dopiero poniżej (zacięcia — D4)

var plate: StationKit.StationPlate
var title: Label
var tab_row: HFlowContainer
var tabs: Array = []                         ## Widgets.FolderTab gablot
var form: Widgets.FormHead                   ## „KSIĄŻKA WYDAŃ BRONI” · kryptonim · P
var rows: VBoxContainer                      ## wiersze broni gabloty (Button; meta „row” = rząd)
var name_label: Label
var kind_label: Label
var note: Label                              ## jedno zdanie opisu
var warn: Label                              ## stan techniczny < 70 % (inaczej ukryty)
var cmp_head: Label                          ## „PORÓWNANIE Z M-83 · SLOT 1”
var compare: VBoxContainer                   ## Widgets.CompareRow na parametr
var cmp_values := {}                         ## parametr → [ta broń, porównywana] (testy: cabinet_test.gd)
var actions: HBoxContainer
var take_btns: Array = []                    ## [0] / [1] — „[1] Weź za M-83”, „[2] Weź za SPREAD-12”
var take: Button                             ## jedna akcja: odbierz amunicję / weź / powód blokady
var tape: RichTextLabel
var paper: PanelContainer
var stamp: StationKit.Stamp

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiTheme.station_box())
	custom_minimum_size.x = CARD_W
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 5)
	add_child(root)
	title = UiTheme.heading("ARMORY", 16, UiTheme.TEXT)
	plate = StationKit.StationPlate.new(title)
	plate.sub.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	root.add_child(plate)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	root.add_child(col)
	tab_row = HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 2)
	col.add_child(tab_row)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	paper = PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UiTheme.paper_box())
	paper.add_child(v)
	stamp = StationKit.Stamp.new()
	paper.add_child(stamp)
	col.add_child(paper)
	form = Widgets.FormHead.new()
	form.code.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(form)
	rows = VBoxContainer.new()
	rows.add_theme_constant_override("separation", 1)
	v.add_child(rows)
	v.add_child(_paper_rule())
	var nl := HBoxContainer.new()
	nl.add_theme_constant_override("separation", 8)
	name_label = Widgets.Pen.typed("", 14)
	name_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	nl.add_child(name_label)
	kind_label = Widgets.Pen.typed("", 8, UiTheme.INK_MUTED)
	kind_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	kind_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kind_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kind_label.clip_text = true
	kind_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nl.add_child(kind_label)
	v.add_child(nl)
	note = Widgets.Pen.typed("", 8)
	note.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = CARD_W - 40.0
	v.add_child(note)
	warn = Widgets.Pen.hand("", 10, UiTheme.INK_COST)
	warn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(warn)
	cmp_head = Widgets.Pen.typed("", 7, UiTheme.INK_MUTED)
	cmp_head.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(cmp_head)
	compare = VBoxContainer.new()
	compare.add_theme_constant_override("separation", 0)
	v.add_child(compare)
	actions = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	root.add_child(actions)
	for i in 2:
		var b := _action_button()
		b.pressed.connect(func() -> void: take_picked.emit(i))
		actions.add_child(b)
		take_btns.append(b)
	take = _action_button()
	take.pressed.connect(func() -> void: take_picked.emit(-1))
	actions.add_child(take)
	var tp := PanelContainer.new()
	tp.add_theme_stylebox_override("panel", StationKit.tape_box())
	tp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(tp)
	tape = RichTextLabel.new()
	tape.bbcode_enabled = true
	tape.fit_content = true
	tape.scroll_active = false
	tape.autowrap_mode = TextServer.AUTOWRAP_OFF
	tape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tape.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	tape.add_theme_font_size_override("normal_font_size", 8)
	tape.add_theme_color_override("default_color", UiTheme.TEXT.darkened(0.08))
	tp.add_child(tape)

func _action_button() -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.add_theme_font_size_override("font_size", 10)
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return b

func _paper_rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = UiTheme.PAPER_EDGE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func dress_action(b: Button, st: String) -> void:
	if String(b.get_meta("dressed", "")) == st:
		return
	b.set_meta("dressed", st)
	var boxes := StationKit.action_boxes(st)
	for k in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, boxes[k])
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(c, boxes["fg"])
	b.add_theme_constant_override("outline_size", 0)

# ---------------------------------------------------------------- liczby i stany

## Liczba z przecinkiem po polsku (S4: „3.0 s” na polskiej karcie).
static func num(x: float, dec := 1) -> String:
	var s := String.num(x, dec) if dec > 0 else str(int(round(x)))
	if dec > 0 and not s.contains("."):
		s += "." + "0".repeat(dec)
	return s.replace(".", ",") if TranslationServer.get_locale().begins_with("pl") else s

## Parametry do pasków: [etykieta, wartość, tekst, większa = lepiej]. Kolejność i dobór jak w kodeksie (`Codex._weapon_stats`).
static func stat_values(d: WeaponDef) -> Array:
	var out: Array = []
	var melee := d.kind == WeaponDef.Kind.MELEE
	var per_hit := float(d.damage) * float(d.pellets)
	var dmg := "%d" % int(d.damage)
	if d.kind == WeaponDef.Kind.LAUNCHER:
		per_hit = maxf(per_hit, d.blast_damage)
		dmg = "%d" % int(d.blast_damage)
	elif d.pellets > 1:
		dmg = "%d × %d" % [int(d.damage), d.pellets]
	out.append(["Damage", per_hit, dmg, true])
	if melee:
		out.append(["Swing rate", d.rpm(), "%d / min" % int(round(d.rpm())), true])
	elif d.is_continuous():
		out.append(["Fire rate", 1200.0, TranslationServer.translate("continuous"), true])
	elif d.kind == WeaponDef.Kind.RAIL:
		out.append(["Fire rate", 60.0 / maxf(0.1, d.charge_time + d.cooldown), num(d.charge_time) + " s", true])
	else:
		out.append(["Fire rate", d.rpm(), "%d / min" % int(round(d.rpm())), true])
	out.append(["Reach" if melee else "Range", d.range_m(), "%d m" % int(round(d.range_m())), true])
	if d.uses_ammo():
		out.append(["Magazine", 999.0 if d.infinite else float(d.mag), "∞" if d.infinite else "%d" % d.mag, true])
		out.append(["Reload", d.full_reload_time(), num(d.full_reload_time()) + " s", false])
	out.append(["Noise", d.n_max, ("+" + num(d.n_max)) if d.n_max > 0.0 else TranslationServer.translate("silent"), false])
	if d.mass > 0.0:
		out.append(["Mass", d.mass, num(d.mass) + " kg", false])
	return out

static var _ref := {}

## Długość paska 0..1 (dłuższy = lepiej) w skali wszystkich broni gry, nie tylko pary porównania — broń w ręku też ma czytelne paski.
## Pierwiastek: obrażenia rozpięte od kilku do kilkuset nie spłaszczają reszty. Ciągły ogień i magazynek bez końca — pełny pasek.
static func bar_frac(label: String, v: float, up: bool) -> float:
	if _ref.is_empty():
		for i in Weapons.defs().size():
			var d: WeaponDef = Weapons.def(i)
			if d.slot == Weapons.Slot.TOOL:
				continue
			for st: Array in stat_values(d):
				var x := float(st[1])
				if x <= 0.0 or x >= 999.0 or (String(st[0]) == "Fire rate" and d.is_continuous()):
					continue
				var r: Array = _ref.get(String(st[0]), [x, x])
				_ref[String(st[0])] = [minf(float(r[0]), x), maxf(float(r[1]), x)]
	if not _ref.has(label) or v <= 0.0:
		return 0.95 if up and v > 0.0 else 0.04
	var r2: Array = _ref[label]
	var f := sqrt(clampf(v / float(r2[1]), 0.0, 1.0)) if up else sqrt(clampf(float(r2[0]) / v, 0.0, 1.0))
	return clampf(f * 0.95, 0.04, 0.95)

## Krótki stan zablokowanej broni do wiersza (D3): „250 złomu · warsztat” / „po Pijawce” / „późniejsza strefa”.
static func lock_short(w: int) -> String:
	if Scrap.is_gated(w):
		return TranslationServer.translate("after the Leech")
	if Scrap.LATER.has(w) or Scrap.price_of(w) <= 0:
		return TranslationServer.translate("later zone")
	return TranslationServer.translate("%d scrap · workshop") % Scrap.price_of(w)

## Powód blokady na pasku akcji (D5).
static func lock_action(w: int) -> String:
	if Scrap.is_gated(w):
		return TranslationServer.translate("Unlocks after the Leech")
	if Scrap.LATER.has(w) or Scrap.price_of(w) <= 0:
		return TranslationServer.translate("Not available yet — a later zone.")
	return TranslationServer.translate("Unlock at the workshop · %d scrap") % Scrap.price_of(w)

## Pierwsze zdanie opisu (D4), z klawiszami przez rejestr akcji (S4: surowe „{firemode}”). Za krótkie — z drugim.
static func sentence(text: String) -> String:
	var t := TranslationServer.translate(text)
	var re := RegEx.create_from_string("(?<!\\[)\\{(\\w+)\\}(?!\\])")
	t = Actions.fmt(re.sub(t, "[{$1}]", true))
	var cut := t.find(". ")
	if cut > 0 and cut < 40:
		var next := t.find(". ", cut + 2)
		cut = next
	return t.substr(0, cut + 1) if cut > 0 else t

static func cap(id: String) -> String:
	return StationKit.KEY_OPEN + Actions.key(id) + StationKit.KEY_CLOSE

# ---------------------------------------------------------------- wypełnianie

## `info`: słownik z weapon_inspect.gd — wid, def, hand, cmp_def, locked, carried, rows, row, cabinet, cabinets, target, loadout, rounds,
## who, issued_to. Szafa strzelnicy nadpisuje części karty: `plate` [kod, tytuł, podpis], `tabs` (nazwy zakładek) + `tab` (zapalona)
## + `tab_off` (wyszarzone), `form` (tytuł formularza), wiersze z `text` / `state` [tekst, kolor], `note`, `cmp_head` + `force_vs`
## (porównanie z `cmp_def` mimo tej samej broni), `buttons` [{text, style, disabled}] zamiast przycisków wzięcia i `tape` (kawałki taśmy).
func fill(info: Dictionary) -> void:
	var cab := int(info.get("cabinet", -1))
	var in_cab := cab >= 0
	var d: WeaponDef = info["def"]
	var wid := int(info["wid"])
	# tabliczka: numer gabloty, ZBROJOWNIA, grupa · gablota n z N; broń na ziemi — oględziny polowe
	if info.has("plate"):
		var pl: Array = info["plate"]
		plate.code.text = String(pl[0])
		title.text = String(pl[1])
		plate.sub.text = String(pl[2])
	elif in_cab:
		var g: Array = GROUPS[cab] if cab < GROUPS.size() else ["", ""]
		plate.code.text = ROMAN[cab % ROMAN.size()]
		title.text = tr("ARMORY")
		plate.sub.text = (tr(String(g[1])) + "  ·  " if String(g[1]) != "" else "") + tr("CABINET %d OF %d") % [cab + 1, int(info.get("cabinets", 1))]
	else:
		plate.code.text = "—"
		title.text = tr("FIELD INSPECTION")
		plate.sub.text = tr("FOUND ON THE GROUND")
	plate.sub.visible = plate.sub.text != ""
	# zakładki: gablot (I · KARABINY …) albo własne (szafa strzelnicy: BROŃ / CZĘŚCI)
	var names: Array = info.get("tabs", [])
	var lit := int(info.get("tab", cab))
	if names.is_empty() and in_cab:
		for i in int(info.get("cabinets", 0)):
			var g2: Array = GROUPS[i] if i < GROUPS.size() else ["", ""]
			names.append(ROMAN[i % ROMAN.size()] + ("  ·  " + tr(String(g2[0])) if String(g2[0]) != "" else ""))
	if tabs.size() != names.size():
		for t in tabs:
			(t as Node).queue_free()
		tabs.clear()
		for i in names.size():
			var tab := Widgets.FolderTab.new()
			tab.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			tab.focus_mode = Control.FOCUS_NONE
			tab.pressed.connect(func() -> void: tab_picked.emit(i))
			tab_row.add_child(tab)
			tabs.append(tab)
	var off: Array = info.get("tab_off", [])
	for i in tabs.size():
		(tabs[i] as Button).text = String(names[i])
		(tabs[i] as Button).disabled = i < off.size() and bool(off[i])
		(tabs[i] as Button).modulate.a = 0.45 if (tabs[i] as Button).disabled else 1.0      # broń bez części: zakładka CZĘŚCI wyszarzona
		(tabs[i] as Widgets.FolderTab).set_lit(i == lit)
	tab_row.visible = not names.is_empty()
	form.put(String(info["form"]) if info.has("form") else (tr("WEAPON ISSUE BOOK") if in_cab else tr("FIELD INSPECTION CARD")), String(info.get("who", "")))
	_fill_rows(info.get("rows", []), int(info.get("row", -1)), info)
	rows.visible = rows.get_child_count() > 0
	# broń: nazwa, rodzaj i kaliber w jednej linii, jedno zdanie
	name_label.text = String(d.name)
	var kind := tr(Codex._slot_name(d))
	if String(d.caliber) != "":
		kind += "  ·  " + tr(Ammo.name_of(String(d.caliber), int(d.ammo)))
	kind_label.text = kind
	var notes: Array = Codex.WEAPON_TEXT.get(String(d.key), ["", ""])
	note.text = String(info["note"]) if info.has("note") else sentence(String(notes[0]))
	note.visible = note.text != ""
	var condition := Profile.condition(String(d.key))
	warn.text = tr("Condition %d%% — it will jam. Service it at the cleaning table.") % int(condition) \
		if Settings.reliability_mult() > 0.0 and not d.is_melee() and condition < COND_WARN else ""
	warn.visible = warn.text != ""
	_fill_compare(info)
	_fill_actions(info)
	tape.text = StationKit.tape_text("   ·   ".join(info["tape"]) if info.has("tape") else _tape_text(info))
	StationKit.floor_fonts(self)                        # STATION_UX_PLAN.md S0 (D2a): gablota, broń na ziemi i szafa strzelnicy — ten sam próg

func _row_state(r: Dictionary, info: Dictionary) -> Array:
	if r.has("state"):
		return r["state"]
	var w := int(r["weapon"])
	var loadout: Array = info.get("loadout", [])
	if String(r.get("issued", "")) != "":
		return [tr("with %s · back after the mission") % String(r["issued"]), UiTheme.INK_MUTED]
	if bool(r["locked"]):
		return [lock_short(w), UiTheme.INK_PRICE if not Scrap.is_later(w) else UiTheme.INK_MUTED]
	var at := loadout.find(w)
	if at >= 0 and at < 2:
		return [tr("in hand · slot %d") % (at + 1), UiTheme.INK_GAIN]
	return [tr("ready to take"), UiTheme.INK]

func _fill_rows(list: Array, selected: int, info: Dictionary) -> void:
	while rows.get_child_count() > list.size():
		var c := rows.get_child(rows.get_child_count() - 1)
		rows.remove_child(c)
		c.queue_free()
	while rows.get_child_count() < list.size():
		var b := Button.new()
		b.flat = false
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.add_theme_font_override("font", UiTheme.whisper_font())
		b.add_theme_font_size_override("font_size", 10)
		b.add_theme_constant_override("outline_size", 0)
		b.custom_minimum_size.y = 17
		var st := Widgets.Pen.hand("", 10)
		st.name = "State"
		st.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		st.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		st.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		st.offset_left = -260
		st.offset_right = -6
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(st)
		b.pressed.connect(func() -> void: row_picked.emit(int(b.get_meta("row", 0))))
		rows.add_child(b)
	for i in list.size():
		var r: Dictionary = list[i]
		var b := rows.get_child(i) as Button
		b.set_meta("row", int(r["slot"]))
		var sel := int(r["slot"]) == selected
		var issued := String(r.get("issued", "")) != ""
		var state := _row_state(r, info)
		b.text = String(r["text"]) if r.has("text") else String(Weapons.def(int(r["weapon"])).name)
		b.disabled = issued
		var col := UiTheme.INK_MUTED if issued else UiTheme.INK
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
			b.add_theme_color_override(c, col)
		for stn in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
			# zaznaczenie jak w szafce (D3), bez „▶”: wspólny kursor wiersza kart (STATION_UX_PLAN.md S0, U3)
			b.add_theme_stylebox_override(stn, Widgets.row_box(sel, stn == "hover" and not issued, 3.0))
		var lab := b.get_node("State") as Label
		lab.text = String(state[0])
		lab.add_theme_color_override("font_color", state[1])

func _fill_compare(info: Dictionary) -> void:
	for c in compare.get_children():
		compare.remove_child(c)
		c.queue_free()
	var d: WeaponDef = info["def"]
	var other: WeaponDef = info.get("cmp_def")
	var hand := int(info.get("hand", -1))
	var vs := other != null and Weapons.is_valid(hand) and hand != int(info["wid"]) and not bool(info.get("carried", false))
	vs = vs or (other != null and bool(info.get("force_vs", false)))
	if info.has("cmp_head"):
		cmp_head.text = String(info["cmp_head"])
	elif vs:
		var target := int(info.get("target", 0))
		var at := (info.get("loadout", []) as Array).find(hand)
		cmp_head.text = tr("COMPARED WITH %s · SLOT %d") % [String(other.name), (at if at >= 0 else target) + 1] \
			if int(d.slot) == Weapons.Slot.PRIMARY else tr("COMPARED WITH %s") % String(other.name)
	else:
		cmp_head.text = tr("IN YOUR HANDS") if bool(info.get("carried", false)) else ""
	cmp_head.visible = cmp_head.text != ""
	var mine := stat_values(d)
	var theirs := {}
	if vs:
		for s: Array in stat_values(other):
			theirs[String(s[0])] = s
	cmp_values.clear()
	for s: Array in mine:
		var a := float(s[1])
		var b := float((theirs[String(s[0])] as Array)[1]) if theirs.has(String(s[0])) else a
		cmp_values[String(s[0])] = [a, b]
		var up := bool(s[3])
		var fa := bar_frac(String(s[0]), a, up)
		var fb := bar_frac(String(s[0]), b, up)
		var col := UiTheme.INK
		if absf(a - b) > maxf(absf(b) * 0.02, 0.0001):
			col = UiTheme.INK_GAIN if (a > b) == up else UiTheme.INK_COST
		compare.add_child(Widgets.CompareRow.new(tr(String(s[0])), fb, fa, String(s[2]), col))

func _fill_actions(info: Dictionary) -> void:
	if info.has("buttons"):                              # szafa strzelnicy: własne akcje (sygnał take_picked z indeksem przycisku)
		var bl: Array = info["buttons"]
		for i in 2:
			var b := take_btns[i] as Button
			b.visible = i < bl.size()
			if b.visible:
				var bd: Dictionary = bl[i]
				b.text = String(bd["text"])
				b.disabled = bool(bd.get("disabled", false))
				dress_action(b, String(bd.get("style", "ready")))
		take.visible = false
		return
	var d: WeaponDef = info["def"]
	var wid := int(info["wid"])
	var loadout: Array = info.get("loadout", [])
	var target := int(info.get("target", 0))
	var two := not bool(info.get("locked", false)) and not bool(info.get("carried", false)) and int(d.slot) == Weapons.Slot.PRIMARY \
		and loadout.size() >= 2 and info.get("controller") != null
	for i in 2:
		var b := take_btns[i] as Button
		b.visible = two
		if two:
			b.text = Actions.fmt(tr("[{menu_slot_%d}]  Swap for %s") % [i + 1, String(Weapons.def(int(loadout[i])).name)])
			dress_action(b, "ready" if i == target else "wait")
	take.visible = not two and info.get("controller") != null
	take.disabled = bool(info.get("locked", false))
	if bool(info.get("locked", false)):
		take.text = lock_action(wid)
		dress_action(take, "broke" if not Scrap.is_later(wid) and Scrap.price_of(wid) > Scrap.bank else "wait")     # „broke” tylko, gdy złomu brak
	elif bool(info.get("carried", false)):
		take.text = Actions.fmt(tr("[{interact}]  Collect ammo · +%d")) % int(info.get("rounds", 0)) if int(info.get("rounds", 0)) > 0 \
			else tr("In your hands · nothing to collect")
		take.disabled = int(info.get("rounds", 0)) <= 0
		dress_action(take, "collect" if not take.disabled else "wait")
	else:
		var hand := int(info.get("hand", -1))
		take.text = Actions.fmt(tr("[{interact}]  Swap for %s") % String(Weapons.def(hand).name)) if Weapons.is_valid(hand) and hand != wid \
			else Actions.fmt(tr("[{interact}]  Take"))
		dress_action(take, "ready")

## Taśma (D5): tylko klawisze, które teraz coś robią; kolejność jak na stanowiskach (StationKit.tape_order, STATION_UX_PLAN.md S1).
func _tape_text(info: Dictionary) -> String:
	var parts: Array = []
	if int(info.get("cabinet", -1)) >= 0:
		parts.append(StationKit.tape_entry("rows", cap("move_up") + " " + cap("move_down") + " " + tr("Weapon")))
		if int(info.get("cabinets", 1)) > 1:
			parts.append(StationKit.tape_entry("tabs", cap("move_left") + " " + cap("move_right") + " " + tr("Cabinet")))
	if not bool(info.get("locked", false)) and info.get("controller") != null:
		if take_btns[0].visible:
			parts.append(StationKit.tape_entry("switch", cap("menu_slot_1") + " " + cap("menu_slot_2") + " " + tr("Swap into slot")))
			parts.append(StationKit.tape_entry("act", cap("interact") + " " + tr("Take into slot %d") % (int(info.get("target", 0)) + 1)))
	parts.append(StationKit.tape_entry("close", cap("inspect_weapon") + " " + cap("pause") + " " + tr("Close")))
	return StationKit.tape_order(parts, "   ·   ")
