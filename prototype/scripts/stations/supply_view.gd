extends RefCounted
## Zaopatrzenie: ława (narzędzia), prasa (ST-03 — od PRESS_CLARITY_PLAN.md karta zamówienia z zakładkami kalibrów, partie i pudełka w świecie)
## i stół pirotechniczny (ST-04 — od PYRO_CLARITY_PLAN.md karta wydania z zakładkami grup, zapalnik jednym wierszem, schemat działania,
## przedmioty na blacie w świecie). Trzy stanowiska mają jedną kartkę (`ui._sup_paper`): `_arrange_supplies` układa ją przy otwarciu, a wypełnia
## `_fill_bench_form`, `_fill_press` albo `_fill_pyro`.
## Wydzielone z workshop_ui.gd (STATION_CARDS_PLAN.md E1 — podział na widoki stanowisk). Stan panelu (zakładki, etykiety, wybór) zostaje
## w workshop_ui.gd, tu jest budowa i wypełnianie; `ui` to panel. workshop_ui woła te funkcje przez funkcje o tych samych nazwach.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Codex := preload("res://scripts/codex.gd")
const Throwables := preload("res://scripts/throwables.gd")
const ItemIcon := preload("res://scripts/item_icon.gd")
const Actions := preload("res://scripts/actions.gd")
const Ammo := preload("res://scripts/ammo.gd")
const SupplyArt := preload("res://scripts/station_supply_art.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const RowPool := preload("res://scripts/stations/row_pool.gd")

var ui                                   ## panel stanowisk (workshop_ui.gd): stan, kafle, etykiety
var role: Label                          ## Z2: ława — jedno zdanie, co przedmiot robi (pod tytułem karty)
var form: VBoxContainer                  ## Z2: ława — wiersze formularza (zapas drużyny, na misję, użycie, hałas)
var form_rows: RowPool                   ## wiersze `form` (ława i stół pirotechniczny)
var cmp_rows: RowPool                    ## wiersze `ui._s_cmp`: słupki prasy „zwykły → ten nabój”
var order_rows: RowPool                  ## wiersze `press_rows`
var fuse_btns: Array[Button] = []        ## zapalnik: przycisk na każdą długość
var fuse_kind := ""                      ## przedmiot, którego zapalnik pokazują `fuse_btns`
var stock_bar                            ## Z2: kropki zapasu z kropką „po zakupie” w wierszu ZAPAS DRUŻYNY
var text_rule: Control                   ## kreska nad opisem (opis mają tylko prasa i 40 mm)
var item_labels: Control                 ## Z5: nakładka etykiet przedmiotów na blacie ławy (pełny ekran, bez skali karty)
var item_btns := {}                      ## Z5: rodzaj → etykieta nad przedmiotem
var _label_rows: RowPool                 ## etykiety w `item_labels`
var _item_lines: Array = []              ## Z5: [[punkt na przedmiocie, dół etykiety]]
var _item_sig := ""
# PRESS_CLARITY_PLAN.md P1: karta prasy jak pracownia — zakładki kalibrów nad kartką, nagłówek z zajętymi miejscami prasy, wiersz na nabój
var press_col: VBoxContainer             ## prasa i pirotechnika: zakładki teczki i kartka pod nimi
var press_tabs: HFlowContainer           ## zakładki teczki: kalibry kupionej broni (D2)
var press_head                           ## Widgets.FormHead: „KARTA ZAMÓWIENIA AMUNICJI” i „Prasa n / 3” (D3)
var press_sub: Label                     ## pod nazwą kalibru jedno zdanie: broń, pudełko, termin
var press_rows: VBoxContainer            ## wiersz na nabój kalibru — jeden stan na wiersz
var press_more: Label                    ## kalibry bez broni jedną linijką (D2)
var press_tall := 0.0                    ## największa wysokość treści karty prasy (i pirotechniki) od otwarcia (karta nie skacze przy zmianie zakładki)
const PRESS_BARS := 3                    ## D4: najwyżej tyle słupków „zwykły → ten nabój”
# PYRO_CLARITY_PLAN.md P1: stół pirotechniczny jak prasa — zakładki grup nad tą samą kartką, wiersz na przedmiot, zapalnik jednym wierszem
var pyro_tabs: HFlowContainer            ## zakładki teczki: granaty, ładunki, 40 mm (D1–D2)
## Grupy stołu pirotechnicznego w kolejności zakładek: [id, napis zakładki]; rodzaj trafia do grupy wg `pyro_group`
const PYRO_GROUPS := [["grenades", "GRENADES"], ["charges", "CHARGES"], ["40mm", "40 MM"]]

func _init(panel: Control) -> void:
	ui = panel

## Zakładka SUPPLIES: na ławie ten sam układ co ARMS — kolumna zakładek kartoteki po lewej (miniatura, nazwa, zapas; SUPPLY_CLARITY_PLAN.md
## Z1) i kartka po prawej; prasa i pirotechnika — zakładki teczki nad kartką.
func _build_supplies() -> HBoxContainer:
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	ui._sup_left = VBoxContainer.new()
	ui._sup_left.add_theme_constant_override("separation", 8)
	ui._sup_left.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(ui._sup_left)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 3)
	ui._sup_left.add_child(list)
	var kinds: Array = ui._supply_kinds()
	for i in kinds.size():
		var k := String(kinds[i])
		var tab: Widgets.TabButton = null
		if String(Throwables.KINDS[k]["mode"]) == "use":
			tab = _make_tab(k, i)
			list.add_child(tab)
		ui._sup_tiles.append(tab)
	# na ławie zostały same narzędzia — reszta zaopatrzenia ma własne stanowiska
	ui._sup_note = UiTheme.label("", 8, UiTheme.TEXT.darkened(0.2))
	ui._sup_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui._sup_note.custom_minimum_size.x = Widgets.TAB_SIZE.x
	ui._sup_left.add_child(ui._sup_note)
	ui._sup_paper = ui._paper(_build_supply_detail())
	ui._sup_paper.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ui._sup_paper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(ui._sup_paper)
	press_col = VBoxContainer.new()                         # prasa (P1): zakładki kalibrów nad kartką, kartka pod nimi
	press_col.add_theme_constant_override("separation", 0)
	press_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	press_col.visible = false
	body.add_child(press_col)
	press_tabs = HFlowContainer.new()
	press_tabs.add_theme_constant_override("h_separation", 2)
	press_tabs.add_theme_constant_override("v_separation", 0)
	press_col.add_child(press_tabs)
	for cal in press_cals():
		var tab := Widgets.FolderTab.new()
		tab.text = String(Ammo.CALIBERS.get(cal, {}).get("name", cal))
		tab.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		tab.set_meta("cal", cal)
		tab.pressed.connect(pick_cal.bind(cal))
		press_tabs.add_child(tab)
	pyro_tabs = HFlowContainer.new()                        # pirotechnika (P1): zakładki grup w tym samym miejscu
	pyro_tabs.add_theme_constant_override("h_separation", 2)
	pyro_tabs.add_theme_constant_override("v_separation", 0)
	press_col.add_child(pyro_tabs)
	for g: Array in PYRO_GROUPS:
		var tab := Widgets.FolderTab.new()
		tab.text = String(g[1])                           # napis tłumaczy przycisk sam (zmiana języka w trakcie)
		tab.set_meta("group", String(g[0]))
		tab.pressed.connect(pick_group.bind(String(g[0])))
		pyro_tabs.add_child(tab)
	return body

## Układ zakładki zaopatrzenia dla otwieranego stanowiska: ława — zakładki przedmiotów i kartka obok, prasa i pirotechnika — zakładki teczki
## i kartka pod nimi (PRESS_CLARITY_PLAN.md P1, PYRO_CLARITY_PLAN.md P1). Tu jest wszystko, co zależy tylko od stanowiska; resztę kartki
## ustawiają `_fill_*` przy każdym odświeżeniu.
func _arrange_supplies() -> void:
	var press: bool = ui._mode == "press"
	var pyro: bool = ui._mode == "pyro"
	var tabbed := press or pyro
	ui._sup_left.visible = not tabbed
	ui._sup_left.custom_minimum_size.x = ui._workbench.rack_w        # kolumna jak stojak ARMS — zakładki tej samej szerokości co broń na liście
	press_col.visible = tabbed
	press_tabs.visible = press
	pyro_tabs.visible = pyro
	var host: Control = press_col if tabbed else ui._sup_body
	if ui._sup_paper.get_parent() != host:
		ui._sup_paper.reparent(host)
		host.move_child(ui._sup_paper, -1 if tabbed else 1)
	# prasa — nazwa kalibru nad wierszami naboi; pirotechnika — wiersze grupy zaraz pod nagłówkiem, pod nimi nazwa wybranego przedmiotu
	var v: VBoxContainer = ui._s_main
	var order: Array = [press_head, press_rows, press_more, ui._s_title, press_sub] if pyro else [press_head, ui._s_title, press_sub, press_rows, press_more]
	for i in order.size():
		v.move_child(order[i], i)
	v.size_flags_horizontal = Control.SIZE_FILL if tabbed else Control.SIZE_SHRINK_BEGIN     # prasa i pirotechnika: treść na całą szerokość kartki
	ui._s_title.custom_minimum_size.y = 32.0 if tabbed else 0.0                             # miejsce na pieczątkę ZAMÓWIONO obok nazwy
	for n: Control in [press_head, press_sub, press_rows]:
		n.visible = tabbed
	role.visible = not tabbed
	form.visible = not press
	for n: Control in [ui._s_text, text_rule]:
		n.visible = press
	for n: Control in [press_more, ui._s_cmp, ui._s_fuse, ui._s_blast]:
		n.visible = false

## Ława (Z1, D2): przedmiot jako boczna zakładka kartoteki — ten sam szablon co broń na liście ARMS; cena jest w pasku akcji.
func _make_tab(k: String, idx: int) -> Widgets.TabButton:
	var icon := ItemIcon.new()
	icon.k = 1.0
	icon.plate = false
	var tab := Widgets.TabButton.new(icon)
	tab.name_label.text = String(Throwables.KINDS[k]["name"])
	tab.pressed.connect(ui._select_supply.bind(idx))
	return tab

## Kartka przedmiotu, wspólna dla trzech stanowisk (co widać na którym: `_arrange_supplies`).
func _build_supply_detail() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = ui.DETAIL_W
	v.add_theme_constant_override("separation", 4)
	press_head = Widgets.FormHead.new()                     # prasa (P1, D3): nagłówek druku z zajętymi miejscami prasy
	v.add_child(press_head)
	ui._s_title = ui._ink_heading()
	ui._s_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(ui._s_title)
	press_sub = Widgets.Pen.typed("", 8, UiTheme.INK_MUTED)  # prasa: broń kalibru, pudełko, termin — jedno zdanie
	press_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	press_sub.custom_minimum_size.x = ui.DETAIL_W
	v.add_child(press_sub)
	press_rows = VBoxContainer.new()
	press_rows.add_theme_constant_override("separation", 0)
	v.add_child(press_rows)
	order_rows = RowPool.new(press_rows)
	press_more = Widgets.Pen.typed("", 7, UiTheme.INK_MUTED)
	v.add_child(press_more)
	role = UiTheme.ink("", 9)
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	role.custom_minimum_size.x = ui.DETAIL_W
	v.add_child(role)
	form = VBoxContainer.new()
	form.add_theme_constant_override("separation", 2)
	v.add_child(form)
	form_rows = RowPool.new(form)
	ui._s_fuse = VBoxContainer.new()
	ui._s_fuse.add_theme_constant_override("separation", 3)
	v.add_child(ui._s_fuse)
	ui._s_blast = SupplyArt.BlastDiagram.new()               # pirotechnika: schemat działania w skali (pod zapalnikiem)
	v.add_child(ui._s_blast)
	ui._s_cmp = VBoxContainer.new()
	ui._s_cmp.add_theme_constant_override("separation", 3)
	v.add_child(ui._s_cmp)
	cmp_rows = RowPool.new(ui._s_cmp)
	text_rule = ui._paper_rule()
	v.add_child(text_rule)
	ui._s_text = UiTheme.ink("", 8)
	ui._s_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui._s_text.custom_minimum_size.x = ui.DETAIL_W
	v.add_child(ui._s_text)
	ui._s_main = v
	return v

## Rodzaj z prasy (amunicja specjalna bez 40 mm) / ze stołu pirotechnicznego (granaty, miny, ładunki, 40 mm) — jak `_sup_in_mode`.
func _is_press_kind(k: String) -> bool:
	return Throwables.is_ammo(k) and _cal_of(k) != "40mm"

static var _cals := {}                       ## rodzaj amunicji → jej kaliber; dane stałe, a pyta o nie każdy krok i każda klatka karty

static func _cal_of(k: String) -> String:
	if not _cals.has(k):
		_cals[k] = String(Ammo.from_kind(k).get("cal", ""))
	return _cals[k]

func _is_pyro_kind(k: String) -> bool:
	var m = String(Throwables.KINDS[k]["mode"])
	return m == "throw" or m == "place" or (Throwables.is_ammo(k) and not _is_press_kind(k))

## Stół pirotechniczny: schemat działania przedmiotu w skali z sylwetką kolegi (granat i ładunek ranią drużynę, mina nie) — z danych przedmiotu.
func _fill_blast(k: String) -> void:
	var d: Dictionary = Throwables.KINDS[k]
	var b := ui._s_blast as SupplyArt.BlastDiagram
	b.visible = k in ["frag", "charge", "mine", "phos", "smoke"]
	if not b.visible:
		return
	b.kind = k
	match k:
		"frag", "charge":
			b.lines = [UiTheme.num_text(tr("%s m · %d damage") % ["%.0f" % (float(d["radius"]) / SupplyArt.PX_PER_M), int(d["damage"])]),
				tr("squad mate: hurt"), tr("safe")]
		"mine":
			b.lines = [UiTheme.num_text(tr("%s m · %d damage · %d° cone") % ["%.0f" % (float(d["range"]) / SupplyArt.PX_PER_M), int(d["damage"]), roundi(2.0 * float(d["half_deg"]))]),
				tr("squad mate: spared"), tr("safe")]
		"phos":
			b.lines = [tr("fire field · %d s") % int(d["field_life"])]
		"smoke":
			b.lines = [tr("cloud · %d s · blocks sight, not sound") % int(d["cloud_life"])]
	b.queue_redraw()

## Stół pirotechniczny: krótszy (−1) albo dłuższy (+1) zapalnik zaznaczonego przedmiotu — dla całej drużyny (serwer).
func _step_fuse(d: int) -> void:
	var k = String(ui._supply_kinds()[ui._sup_sel])
	var opts: Array = Throwables.FUSES.get(k, []) as Array
	if opts.is_empty():
		return
	_set_fuse(k, clampi(Scrap.fuse_index(k) + d, 0, opts.size() - 1))

## Zapalnik `k` na pozycję `ni` (przełącznik na karcie albo klawisze 1 / 2) — ustawienie drużyny rozstrzyga serwer (`_on_fuse_result`).
func _set_fuse(k: String, ni: int) -> void:
	var opts: Array = Throwables.FUSES.get(k, []) as Array
	if ni < 0 or ni >= opts.size() or ni == Scrap.fuse_index(k):
		return
	Audio.play("ui_click", Audio.BUS_UI, -10.0, 1.2)
	Scrap.request_fuse(k, ni)

func _on_fuse_result(kind: String, _ok: bool, reason: String) -> void:
	if not ui._open:
		return
	match reason:
		"station":
			ui._say(tr("Approach the correct station in the hideout."), UiTheme.MUTED)
		"ok":
			ui._say(tr("%s fuse: %.1f s — for the whole squad.") % [tr(String(Throwables.KINDS[kind]["name"])), Scrap.fuse_of(kind)], UiTheme.OK)
		_:
			ui._say("Cannot do that.", UiTheme.DANGER)
	ui._refresh()

## PYRO_CLARITY_PLAN.md D4: zapalnik jednym wierszem formularza — „ZAPALNIK (DRUŻYNA)” i trzy czasy, wybrany obwiedziony; klawisze 1 / 2
## są na taśmie. Dawniej pokrętło, lista pozycji z nazwami, lont i zdanie o ustawieniu drużyny.
func _fill_fuse(k: String) -> void:
	ui._s_fuse.visible = Throwables.FUSES.has(k)
	if not ui._s_fuse.visible:
		return
	var opts: Array = Throwables.FUSES[k]
	if fuse_btns.size() != opts.size():
		_build_fuse(opts.size())
	fuse_kind = k
	for i in opts.size():
		var sel := i == Scrap.fuse_index(k)
		var b: Button = fuse_btns[i]
		b.text = UiTheme.num_text("%.1f s" % float(opts[i]))
		b.set_meta("sel", sel)
		Widgets.Cursor.dress(b, Widgets.Cursor.row(sel, 1.0, 0.0, 0.0, 4.0), UiTheme.INK if sel else UiTheme.INK_MUTED)     # S0 (U3): jak wybrany wiersz

func _build_fuse(count: int) -> void:
	ui._clear_children(ui._s_fuse)
	fuse_btns.clear()
	var row := Widgets.FormRow.new("FUSE (SQUAD)", "")
	row.set_meta("key", "fuse")
	row.value.visible = false
	ui._s_fuse.add_child(row)
	for i in count:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.add_theme_font_override("font", UiTheme.whisper_font())
		b.add_theme_font_size_override("font_size", 9)
		b.add_theme_constant_override("outline_size", 0)
		b.pressed.connect(_pick_fuse.bind(i))
		row.add_child(b)
		fuse_btns.append(b)

func _pick_fuse(i: int) -> void:
	_set_fuse(fuse_kind, i)

## Z2: karta ławy — każda informacja raz. Pod tytułem rola (`role` w throwables.gd), formularz: ZAPAS DRUŻYNY „teraz → po zakupie”
## z kropkami, NA MISJĘ (darmowy przydział słowami), UŻYCIE (klawisz z rejestru akcji i czas), HAŁAS — tylko przedmiot, który hałasuje
## (SOWA). Bez miniatury (jest w zakładce), bez „nazwa · rodzaj” i bez długiego opisu (zostaje w kodeksie).
func _fill_bench_form(k: String) -> void:
	var d: Dictionary = Throwables.KINDS[k]
	ui._s_title.text = String(d["name"])
	role.text = tr(String(d.get("role", d.get("full", ""))))
	var have = Arsenal.get_throwable(k)
	var maxn = int(d["max"])
	var after = mini(maxn, have + 1)
	var stock_text = ("%d → %d / %d" % [have, after, maxn]) if have < maxn else ("%d / %d" % [have, maxn])
	var row: Widgets.FormRow = form_rows.take(&"stock", _new_stock_row)
	row.put("SQUAD STOCK", UiTheme.num_text(stock_text))
	stock_bar = row.get_meta("bar")
	stock_bar.maxn = maxn
	stock_bar.have = have
	stock_bar.after = after if have < maxn else -1
	stock_bar.custom_minimum_size.x = float(maxn) * 9.0 - 2.0
	stock_bar.queue_redraw()
	var queued = Scrap.ordered(k) * Throwables.box_of(k) + int(Scrap.deliveries.get(k, 0))
	if have + queued >= maxn:                                   # Z3 (D3): komplet — słowami pod zapasem, pieczątka KOMPLET na karcie
		(form_rows.take(&"full", _new_full_note) as Label).text = tr("the squad cannot carry more")
	var issue = int(d["issue"])
	_entry("issue", "PER MISSION", tr("%d free every mission") % issue if issue > 0 else tr("nothing free — purchase only"))
	var key = "[%s]" % Throwables.key_name().to_upper()
	var t = float(d.get("time", 0.0))
	var secs = ("%d s" % roundi(t)) if is_equal_approx(t, roundf(t)) else ("%.1f s" % t)
	var use_text = tr("%s · scans for %s") % [key, secs] if k == "scanner" else tr("hold %s · %s") % [key, secs]
	_entry("use", "USE", UiTheme.num_text(use_text))
	if d.has("noise"):
		_entry("noise", "NOISE", UiTheme.num_text(Codex.noise_text(k)))
	if Scrap.enabled() and have + queued < maxn:                # Z3: złom „teraz → po zakupie”; za mało — ile brakuje
		var price = ui._sup_price(k)
		var short = price - Scrap.bank
		_entry("scrap", "SCRAP", UiTheme.num_text(tr("%d · %d missing") % [Scrap.bank, short] if short > 0 else "%d → %d" % [Scrap.bank, Scrap.bank - price]),
			UiTheme.INK_COST if short > 0 else UiTheme.INK)

## Wpis formularza karty o kluczu `key` (testy szukają wiersza po nim).
func _entry(key: String, label: String, text: String, col := UiTheme.INK) -> void:
	var row: Widgets.FormRow = form_rows.take(&"entry", ui._v_bench._new_entry)
	row.put(label, text, col)
	row.set_meta("key", key)

func _new_stock_row() -> Widgets.FormRow:
	var row := Widgets.FormRow.new("", "")
	var bar := Widgets.StockBar.new()
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	row.move_child(bar, 1)                                    # kropki zaraz za etykietą, liczby na końcu wiersza
	row.set_meta("bar", bar)
	row.set_meta("key", "stock")
	return row

func _new_full_note() -> Label:
	var l := Widgets.Pen.hand("", 10, UiTheme.INK_MUTED)
	l.set_meta("key", "full")
	return l

## Wiersze porównania naboju `k` z nabojem zwykłym: [etykieta, zmiana, ocena −1 / 0 / 1]. Granaty 40 mm to inny ładunek, nie wariant — bez porównania.
func _ammo_rows(k: String) -> Array:
	var ct = Ammo.from_kind(k)
	if ct.is_empty() or String(ct["cal"]) == "40mm":
		return []
	var t = Ammo.type_of(String(ct["cal"]), int(ct["t"]))
	var out: Array = []
	if bool(t.get("slug", false)):
		out.append(["Pellets", tr("one heavy slug"), 0])
	if bool(t.get("subsonic", false)):
		out.append(["Bullet crack", tr("none — quieter"), 1])
	for m in t.get("mods", []):
		var f = String(m[0])
		if not ui.AMMO_FIELDS.has(f):
			continue
		var spec: Array = ui.AMMO_FIELDS[f]
		var v = float(m[2])
		var text = ""
		var sgn = 0.0
		match String(m[1]):
			"mul":
				text = "%+d%%" % roundi((v - 1.0) * 100.0)
				sgn = v - 1.0
			"add":
				match String(spec[2]):
					"pct":
						text = "+%d%%" % roundi(v * 100.0)
					"s":
						text = tr("+%.1f s") % v
					"m":
						text = "+%.1f m" % (v / 16.0)
					_:
						text = "%+.1f" % v
				sgn = v
			"set":
				text = tr("none") if f == "crit_mult" and v <= 1.0 else "%.1f" % v
				sgn = -1.0 if f == "crit_mult" else 1.0
		out.append([String(spec[0]), text, int(signf(sgn) * float(spec[1])), clampf(absf(sgn) if String(m[1]) != "set" else 0.5, 0.1, 1.0)])
	return out

func _refresh_supplies() -> void:
	var k := String(ui._supply_kinds()[ui._sup_sel])
	form_rows.begin()
	match String(ui._mode):
		"press":
			_fill_press(k)
		"pyro":
			_fill_pyro(k)
		_:
			_fill_tabs()
			_fill_bench_form(k)
	form_rows.end()
	_present_action(k)

## Zakładki przedmiotów ławy: wybrana wysunięta, zapas w linii stanu (pusty w kolorze ostrzeżenia), miniatura przygaszona, gdy drużyna przedmiotu
## nie ma i nie ma na niego złomu.
func _fill_tabs() -> void:
	var kinds: Array = ui._supply_kinds()
	var here := _sup_list()
	for i in kinds.size():
		var tab: Widgets.TabButton = ui._sup_tiles[i]
		if tab == null:
			continue
		var k := String(kinds[i])
		var have := int(Arsenal.get_throwable(k))
		tab.visible = here.has(i)
		tab.back.set_lit(i == ui._sup_sel)
		(tab.icon_node as ItemIcon).set_item(k, Color.WHITE if have > 0 or Scrap.bank >= ui._sup_price(k) else Color(0.6, 0.64, 0.68))
		tab.state_label.text = "%d / %d" % [Throwables.units(k, have), Throwables.units(k, int(Throwables.KINDS[k]["max"]))]
		Widgets.Pen.tint(tab.state_label, UiTheme.INK_COST if have <= 0 else UiTheme.INK_MUTED)
	# Z1: dwa krótkie wiersze pod listą zamiast akapitu
	ui._sup_note.text = tr("Grenades, mines, 40 mm → pyrotechnics table") + "\n" + tr("Special ammo → reloading press")

## Z3: zakup z dolnego paska akcji jak w ARMS (to samo miejsce i ta sama wysokość) — cena w przycisku; brak złomu: ile brakuje i pasek postępu
## złomu (C3); komplet: pasek ukryty (miejsce zostaje, karta nie skacze), na ławie pieczątka KOMPLET i „drużyna nie uniesie więcej” (D3),
## przy prasie i stole pirotechnicznym zdanie na karcie (D4). Prasa pełna — przycisk mówi dlaczego.
func _present_action(k: String) -> void:
	var d: Dictionary = Throwables.KINDS[k]
	var act: Button = ui._action
	var have = Arsenal.get_throwable(k)
	var maxn = int(d["max"])
	var price = ui._sup_price(k)
	var queued = Scrap.ordered(k) * Throwables.box_of(k) + int(Scrap.deliveries.get(k, 0))
	var full = have + queued >= maxn and Scrap.enabled() and int(Scrap.deliveries.get(k, 0)) <= 0
	act.disabled = false
	act.modulate.a = 1.0
	ui._v_bench._scrap_progress(act, -1.0)
	ui._act_state(act, "", 0)
	var st: StationKit.Stamp = ui._sup_paper.get_meta("stamp")
	if full and ui._mode in ["bench", "pyro"]:
		ui._v_bench._place_stamp(st)
		if not st.held or st.text != tr("FULL KIT"):
			st.hold(tr("FULL KIT"))
	elif ui._mode in ["press", "pyro"] and Scrap.ordered(k) > 0:   # P1: partia w prasie — pieczątka ZAMÓWIONO przy nazwie (pirotechnika: 40 mm)
		ui._v_bench._place_stamp(st)
		if not st.held or st.text != tr("ORDERED"):
			st.hold(tr("ORDERED"))
	elif st.held:
		st.hold("")
	if not Scrap.enabled():
		act.text = "No scrap in this mode"
		act.disabled = true
	elif int(Scrap.deliveries.get(k, 0)) > 0:
		act.disabled = have >= maxn
		act.text = tr("Collect ready delivery · %d rounds") % int(Scrap.deliveries[k])
		ui._act_state(act, "collect", 0)
	elif full:
		act.text = ""
		act.disabled = true
		act.modulate.a = 0.0                                   # prasa i pirotechnika: „komplet” mówi wiersz przedmiotu i pieczątka (P1)
	elif Throwables.is_ammo(k) and Scrap.orders.size() >= Scrap.PRESS_SLOTS:
		act.text = tr("The press is full — %d batches per mission") % Scrap.PRESS_SLOTS
		act.disabled = true
		ui._act_state(act, "busy", 0)
		if ui._mode in ["press", "pyro"]:                      # P1: pełną prasę mówi wiersz naboju i nagłówek — bez martwego przycisku
			act.modulate.a = 0.0
	else:
		var missing = price - Scrap.bank
		if Throwables.is_ammo(k):
			act.text = tr("Order a batch  ·  %d scrap  ·  %d missing") % [price, missing] if missing > 0 else tr("Order a batch  ·  %d scrap  ·  ready after the mission") % price
		else:
			act.text = tr("Buy +1  ·  %d scrap  ·  %d missing") % [price, missing] if missing > 0 else tr("Buy +1  ·  %d scrap") % price
		if missing > 0:
			ui._v_bench._scrap_progress(act, float(Scrap.bank) / float(maxi(1, price)))
		ui._act_state(act, "ready", price)

func _buy_selected_supply() -> void:
	ui._note_act()
	var k := String(ui._supply_kinds()[ui._sup_sel])
	if int(Scrap.deliveries.get(k, 0)) > 0:
		ui._claiming = true
		Scrap.request_claim(k)
	elif Throwables.is_ammo(k):
		ui._claiming = false
		Scrap.request_order(k)                                   # amunicja: zamówienie w prasie (gotowe po misji)
	else:
		Scrap.request_buy_supply(k)

## Indeksy kafli zaopatrzenia (w _supply_kinds) widoczne w tym trybie: ława — przedmioty, prasa — amunicja specjalna.
func _sup_list() -> Array:
	var out: Array = []
	var kinds = ui._supply_kinds()
	var tabs := press_shown_cals() if ui._mode == "press" else (pyro_shown_groups() if ui._mode == "pyro" else [])
	for i in kinds.size():
		if _sup_in_mode(String(kinds[i]), tabs):
			out.append(i)
	return out

## Czy rodzaj `k` należy do stanowiska: prasa — amunicja specjalna bez 40 mm, pirotechnika — granaty, miny, ładunki i 40 mm, ława —
## narzędzia. `tabs` — zakładki karty: kalibry prasy albo grupy stołu pirotechnicznego.
func _sup_in_mode(k: String, tabs: Array) -> bool:
	if k == "cleankit" and Settings.reliability_mult() <= 0.0:
		return false                                       # bez zużycia zestaw nic nie robi (player.gd: _tick_cleankit)
	match ui._mode:
		"press":
			return _is_press_kind(k) and tabs.has(_cal_of(k))
		"pyro":                                        # PYRO_CLARITY_PLAN.md D2: 40 mm tylko z zakładką (wyrzutnia albo partia)
			return _is_pyro_kind(k) and tabs.has(pyro_group(k))
		_:
			return String(Throwables.KINDS[k]["mode"]) == "use"

func _on_order_result(kind: String, ok: bool, reason: String) -> void:
	if not ui._open:
		return
	var nm := String(Throwables.KINDS[kind]["name"]) if Throwables.is_valid(kind) else kind
	match reason:
		"station":
			ui._say(tr("Approach the correct station in the hideout."), UiTheme.MUTED)
		"repeat":
			ui._say(tr("Please wait before repeating this action."), UiTheme.MUTED)
		"serviced":
			ui._say(tr("This part was already replaced during this visit."), UiTheme.MUTED)
		"ok":
			ui._say(tr("%s collected. Remaining delivery: %d rounds.") % [nm, int(Scrap.deliveries.get(kind, 0))] if ui._claiming else tr("%s ordered — ready after the next mission (%d / %d batches in the press).") % [nm, Scrap.orders.size(), Scrap.PRESS_SLOTS], UiTheme.OK)
			ui._success_fx()
		"poor":
			ui._drum.broke()
			ui._say(tr("Not enough scrap (%d needed).") % Scrap.press_price(kind), UiTheme.DANGER)
		"busy":
			ui._say(tr("The press is full — %d batches per mission.") % Scrap.PRESS_SLOTS, UiTheme.MUTED)
		"full":
			ui._say(tr("The squad cannot carry more %s.") % nm, UiTheme.MUTED)
		"off":
			ui._say("No scrap in this mode.", UiTheme.MUTED)
		_:
			ui._say("Cannot do that.", UiTheme.DANGER)
	ui._refresh()

func _on_supply_result(kind: String, ok: bool, reason: String) -> void:
	if not ui._open:
		return
	var nm := String(Throwables.KINDS[kind]["name"]) if Throwables.is_valid(kind) else kind
	match reason:
		"station":
			ui._say(tr("Approach the correct station in the hideout."), UiTheme.MUTED)
		"repeat":
			ui._say(tr("Please wait before repeating this action."), UiTheme.MUTED)
		"serviced":
			ui._say(tr("This part was already replaced during this visit."), UiTheme.MUTED)
		"ok":
			ui._say(tr("%s bought — the squad now carries %d.") % [nm, Arsenal.get_throwable(kind)], UiTheme.OK)
			ui._success_fx()
		"poor":
			ui._drum.broke()
			ui._say(tr("Not enough scrap (%d needed).") % Throwables.price_of(kind), UiTheme.DANGER)
		"full":
			ui._say(tr("The squad cannot carry more %s.") % nm, UiTheme.MUTED)
		"off":
			ui._say("No scrap in this mode.", UiTheme.MUTED)
		_:
			ui._say("Cannot do that.", UiTheme.DANGER)
	ui._refresh()

# ---------------------------------------------------------------- Z5: przedmioty na blacie ławy

## Nakładka etykiet przedmiotów zaopatrzenia na blacie (budowana raz, z panelem; jak etykiety czynności konserwacji, K5).
func build_item_labels() -> void:
	item_labels = Control.new()
	item_labels.name = "SupplyLabels"
	item_labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item_labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	item_labels.visible = false
	item_labels.draw.connect(func() -> void:
		for l: Array in _item_lines:
			Widgets.draw_label_line(item_labels, l[0], l[1]))
	ui.add_child(item_labels)
	_label_rows = RowPool.new(item_labels)

## Z5 (co klatkę, workshop_ui.gd `_process`): przedmioty zakładki ZAOPATRZENIE ławy na blacie przed imadłem (wybrany świeci, bez poświaty
## przy „Reduce effects”), nad nimi etykiety „NAZWA  zapas / max” — wybrana w kolorze lampy, czerwona kropka przy zapasie 0, klik wybiera
## wiersz karty. Poza zakładką (ARMS, inne stanowisko, zamknięty panel) — blat pusty, etykiet nie ma; w czasie zjazdu karty też bez etykiet.
## PYRO_CLARITY_PLAN.md D6: stół pirotechniczny tak samo — przedmioty zakładki karty (grupy wybranego) na przednim pasie blatu.
func sync_items() -> void:
	var st = ui._bench_state() if ui._open and ui._mode in ["bench", "pyro"] else null
	var on: bool = st != null and ui._page == 1 and not ui.work_mode()
	var all_k = ui._supply_kinds()
	var sel := String(all_k[ui._sup_sel]) if ui._sup_sel >= 0 and ui._sup_sel < all_k.size() else ""
	var kinds: Array = []
	if on and ui._mode == "pyro":
		kinds = pyro_kinds(pyro_group(sel)) if sel != "" and _is_pyro_kind(sel) else []
	elif on:
		for i in _sup_list():
			kinds.append(String(all_k[i]))
	if st != null:
		st.set_bench_items(kinds, sel, Settings.fx_mult() > 0.0)
		if on and ui.size.y > 0.0 and ui._station != null and ui._station.has_method("focus_frame"):
			st.face_items(ui._station.focus_frame(ui.size.x / ui.size.y, ui.focus_band(), 0.0)["eye"])     # Z5b: frontem do kamery
	if item_labels == null:
		return
	item_labels.visible = on and ui._slide <= 0.0 and ui._card.modulate.a > 0.98
	if not item_labels.visible:
		return
	var sig := sel
	for k in kinds:
		sig += "|%s:%d" % [k, Arsenal.get_throwable(k)]
	if sig != _item_sig:
		_item_sig = sig
		item_btns.clear()
		_label_rows.begin()
		for k in kinds:
			var have := Arsenal.get_throwable(k)
			var text := "%s  %d / %d" % [tr(String(Throwables.KINDS[k]["name"])), Throwables.units(k, have), Throwables.units(k, int(Throwables.KINDS[k]["max"]))]
			item_btns[k] = Widgets.put_label(_label_rows, text, k == sel, ui._select_supply.bind(all_k.find(k)), have <= 0)
		_label_rows.end()
	# etykiety w rzędzie nad przedmiotami, w kolejności blatu (= kolejność listy), bez nachodzenia, w pasie obok karty
	var items: Array = []
	var top := INF
	for k in item_btns:
		var a := item_anchor(String(k))
		var b: Button = item_btns[k]
		b.visible = a.is_finite()
		if b.visible:
			items.append({"b": b, "a": a})
			top = minf(top, a.y)
	items.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return (x["a"] as Vector2).x < (y["a"] as Vector2).x)
	var band: Vector2 = ui.focus_band()
	var left: float = band.x * ui.size.x + 8.0
	var right: float = band.y * ui.size.x - 8.0
	var y := clampf(top - 64.0, 8.0, ui.size.y - 40.0)
	var prev := -INF
	for it in items:
		var b: Button = it["b"]
		b.size = b.get_combined_minimum_size()
		Widgets.label_dot(b, Widgets.has_dot(b))                 # kropka na prawym górnym rogu po zmianie rozmiaru
		var x := clampf(maxf((it["a"] as Vector2).x - b.size.x * 0.5, prev + 10.0), left, maxf(left, right - b.size.x))
		b.position = Vector2(x, y)
		prev = x + b.size.x
	for i in range(items.size() - 2, -1, -1):                    # przy prawej krawędzi pasa: cofnij w lewo, żeby nie nachodziły
		var b: Button = items[i]["b"]
		var nb: Button = items[i + 1]["b"]
		b.position.x = maxf(left, minf(b.position.x, nb.position.x - b.size.x - 10.0))
	_item_lines.clear()
	for it in items:
		var b: Button = it["b"]
		_item_lines.append([it["a"], b.position + Vector2(b.size.x * 0.5, b.size.y)])
	item_labels.queue_redraw()

func hide_items() -> void:
	if item_labels != null:
		item_labels.visible = false
	var st = ui._bench_state()
	if st != null:
		st.set_bench_items([], "")

## Punkt ekranu (układ panelu) na wierzchu przedmiotu `k` na blacie z rzutu kadru kamery świata; INF — brak przedmiotu albo poza kadrem.
func item_anchor(k: String) -> Vector2:
	var st = ui._bench_state()
	var n: Node3D = st.item_node(k) if st != null else null
	if n == null or ui.size.y <= 0.0:
		return Vector2(INF, INF)
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return Vector2(INF, INF)
	var p := Vector3(box.get_center().x, box.end.y, box.get_center().z)
	var aspect: float = ui.size.x / ui.size.y
	var q: Vector3 = StationShot.project(p, ui._station.focus_frame(aspect, ui.focus_band(), 0.0), aspect)
	if q.z <= 0.0:
		return Vector2(INF, INF)
	return Vector2((q.x + 1.0) * 0.5 * ui.size.x, (1.0 - q.y) * 0.5 * ui.size.y)

## Taśma sterowania prasy, pirotechniki i zaopatrzenia ławy (workshop_ui.gd `_controls_hint` wybiera widok stanowiska). Z4 (jak C4 / K4):
## tylko klawisze, które teraz coś robią — [ENTER] z nazwą czynności, gdy pasek akcji jest czynny (nie przy komplecie, braku złomu, pełnej
## prasie), „1 / 2 zapalnik” tylko przy przedmiocie z zapalnikiem; ława ma „W / S przedmiot” i „TAB broń”.
func hint(pad: bool) -> String:
	if ui._mode == "press":
		return _press_hint(pad)
	if ui._mode == "pyro":
		return _pyro_hint(pad)
	var kinds: Array = ui._supply_kinds()
	var parts: Array = [StationKit.tape_entry("rows", tr("%s item") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad)))]
	var verb := _accept_verb(String(kinds[ui._sup_sel]) if ui._sup_sel >= 0 and ui._sup_sel < kinds.size() else "")
	if verb != "":
		parts.append(StationKit.tape_entry("act", verb % ui._cap("menu_accept", pad)))
	parts.append(StationKit.tape_entry("pages", tr("%s arms") % ui._cap("menu_tab", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)

## Co zrobi [ENTER] przy wybranym przedmiocie („%s kup +1”, „%s zamów partię”, „%s odbierz”); "" — nic (pasek ukryty albo wyłączony,
## za mało złomu).
func _accept_verb(k: String) -> String:
	var act: Button = ui._action
	if k == "" or act == null or not act.visible or act.disabled or act.modulate.a < 0.5:
		return ""
	if int(Scrap.deliveries.get(k, 0)) > 0:
		return tr("%s collect")
	if Scrap.enabled() and ui._sup_price(k) > Scrap.bank:
		return ""
	return tr("%s order a batch") if Throwables.is_ammo(k) else tr("%s buy +1")

# ---------------------------------------------------------------- prasa: karta zamówienia (PRESS_CLARITY_PLAN.md P1)

## Kalibry amunicji z prasy w kolejności listy zaopatrzenia (7,62×39, 12/70 …).
func press_cals() -> Array:
	var out: Array = []
	for k in ui._supply_kinds():
		if _is_press_kind(String(k)) and not out.has(_cal_of(String(k))):
			out.append(_cal_of(String(k)))
	return out

## Naboje kalibru `cal` z prasy w kolejności listy zaopatrzenia.
func press_kinds(cal: String) -> Array:
	var out: Array = []
	for k in ui._supply_kinds():
		if _is_press_kind(String(k)) and _cal_of(String(k)) == cal:
			out.append(String(k))
	return out

## D2: kalibry z zakładką — broń drużyny tego kalibru jest kupiona albo w prasie / na półce leży jego partia; bez żadnej — wszystkie.
func press_shown_cals() -> Array:
	var out: Array = []
	for cal in press_cals():
		var busy := press_kinds(cal).any(func(k: String) -> bool: return Scrap.ordered(k) > 0 or int(Scrap.deliveries.get(k, 0)) > 0)
		if busy or not _cal_users(cal).is_empty():
			out.append(cal)
	return out if not out.is_empty() else press_cals()

## Nazwy broni kalibru `cal` z listy warsztatu — kupionych (`owned`) albo wszystkich.
func _cal_users(cal: String, owned := true) -> Array:
	var out: Array = []
	for id in ui.LIST:
		var wd = Weapons.base_def(int(id))
		if String(wd.caliber) == cal and (not owned or Scrap.is_unlocked(int(id))):
			out.append(String(wd.name))
	return out

## Jeden stan wiersza naboju: gotowa dostawa, partia w prasie, komplet, pełna prasa, cena (z brakiem złomu) — [tekst, kolor atramentu].
func press_tail(k: String) -> Array:
	var ready := int(Scrap.deliveries.get(k, 0))
	if ready > 0:
		return [tr("ready · collect %d rounds") % ready, UiTheme.INK_GAIN]
	var n := Scrap.ordered(k)
	if n > 1:
		return [tr("in the press ×%d · after the mission") % n, UiTheme.INK]
	if n == 1:
		return [tr("in the press · after the mission"), UiTheme.INK]
	if not Scrap.enabled():
		return ["—", UiTheme.INK_MUTED]
	if Arsenal.get_throwable(k) >= int(Throwables.KINDS[k]["max"]):
		return [tr("full · the squad cannot carry more"), UiTheme.INK_MUTED]
	if Scrap.orders.size() >= Scrap.PRESS_SLOTS:
		return [tr("the press is full · %d / %d") % [Scrap.orders.size(), Scrap.PRESS_SLOTS], UiTheme.INK_MUTED]
	var price := Scrap.press_price(k)
	if price > Scrap.bank:
		return [tr("order · %d scrap (%d missing)") % [price, price - Scrap.bank], UiTheme.INK_COST]
	return [tr("order · %d scrap") % price, UiTheme.INK_PRICE]

## Nazwa naboju w wierszu bez kalibru (jest w zakładce i tytule): „US subsonic”, „Brenneke slug”.
func press_name(k: String) -> String:
	var ct := Ammo.from_kind(k)
	return tr(String(Ammo.type_of(String(ct.get("cal", "")), int(ct.get("t", 0))).get("name", Throwables.KINDS[k]["name"])))

## Karta prasy: nagłówek z zajętymi miejscami prasy (D3), nazwa kalibru, jedno zdanie (broń, pudełko, termin), wiersz na nabój z jednym
## stanem, słupki „zwykły → ten nabój” (D4), opis i [Z]. Bez okienek zapasu, wskaźnika hałasu, „nazwa · rodzaj” i spisu kolejek warsztatu.
func _fill_press(k: String) -> void:
	var cal := String(Ammo.from_kind(k).get("cal", ""))
	press_head.put(tr("AMMUNITION ORDER CARD"), tr("Press %d / %d") % [Scrap.orders.size(), Scrap.PRESS_SLOTS])
	ui._s_title.text = String(Ammo.CALIBERS.get(cal, {}).get("name", cal))
	var users := _cal_users(cal)
	if users.is_empty():
		users = _cal_users(cal, false)
	press_sub.text = tr("For %s  ·  box of %d rounds") % [" / ".join(users), Throwables.box_of(k)]
	var all: Array = ui._supply_kinds()
	order_rows.begin()
	for kk in press_kinds(cal):
		_press_row(kk, all.find(kk), kk == k)
	order_rows.end()
	press_more.text = _press_more()
	press_more.visible = press_more.text != ""
	_press_bars(k)
	ui._s_text.text = tr(String(Throwables.KINDS[k]["note"])) + "\n" + tr("[%s] in the field picks the ammo type for the next magazine.") % Actions.key("ammo_type")
	_sync_press_tabs(cal)

## Wiersz naboju na kartce (jak wiersz części pracowni): nazwa, zapas w pudełkach, jeden stan; wybrany na zakreślonym pasku, klik wybiera.
func _press_row(k: String, idx: int, sel: bool) -> void:
	var tail := press_tail(k)
	var d: Dictionary = Throwables.KINDS[k]
	var stock := tr("%d / %d boxes") % [Throwables.units(k, Arsenal.get_throwable(k)), Throwables.units(k, int(d["max"]))]
	_paper_row(k, idx, sel, "%s  ·  %s   —   %s" % [press_name(k), UiTheme.num_text(stock), tail[0]], tail[1])

## Wiersz na kartce prasy i stołu pirotechnicznego: tekst w kolorze stanu, wybrany na zakreślonym pasku, klik wybiera rodzaj `k`.
func _paper_row(k: String, idx: int, sel: bool, text: String, col: Color) -> void:
	var b: Button = order_rows.take(&"round", _new_paper_row)
	b.set_meta("kind", k)
	b.set_meta("index", idx)
	b.text = text
	Widgets.Cursor.dress(b, Widgets.Cursor.row(sel), Widgets.row_ink(col, sel))      # STATION_UX_PLAN.md S0 (U3): jeden kursor wiersza

func _new_paper_row() -> Button:
	var b := Button.new()
	b.flat = false                                           # S0 (U3): płaski przycisk nie rysuje stylu — kursor (i dawna plama) były niewidoczne
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	b.add_theme_font_size_override("font_size", 9)
	b.add_theme_constant_override("outline_size", 0)
	b.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	b.pressed.connect(_pick_paper_row.bind(b))
	return b

func _pick_paper_row(b: Button) -> void:
	ui._select_supply(int(b.get_meta("index")))

## D2: „+4 naboje 12/70 — kup SPREAD-12 przy ławie” — kalibry bez zakładki; "" — wszystkie mają zakładkę.
func _press_more() -> String:
	var shown := press_shown_cals()
	var bits: Array = []
	for cal in press_cals():
		if shown.has(cal):
			continue
		var line := _cal_line(cal, press_kinds(cal).size())
		if line != "":
			bits.append(line)
	return "  ·  ".join(bits)

## „+n naboje kalibru — kup BROŃ przy ławie” (albo „— BROŃ w dalszej strefie”); "" — kaliber bez broni na liście warsztatu.
func _cal_line(cal: String, n: int) -> String:
	var names := _cal_users(cal, false)
	if names.is_empty():
		return ""
	var later := true
	for id in ui.LIST:
		if String(Weapons.base_def(int(id)).caliber) == cal and not Scrap.is_later(int(id)):
			later = false
	var cname := String(Ammo.CALIBERS.get(cal, {}).get("name", cal))
	var fmt := tr("+%d %s rounds — %s in a later zone") if later else tr("+%d %s rounds — buy %s at the bench")
	return fmt % [n, cname, " / ".join(names)]

## D4: najwyżej PRESS_BARS największych zmian względem zwykłego naboju tego kalibru jako słupki (jak tokarka i pracownia, „dłuższy =
## lepiej”); zmiana bez skali (brak trzasku, jedna kula, nowy efekt) wpisem.
func _press_bars(k: String) -> void:
	var rows := press_cmp(k)
	ui._s_cmp.visible = not rows.is_empty()
	cmp_rows.begin()
	if not rows.is_empty():
		(cmp_rows.take(&"legend", ui._v_bench._new_legend) as Label).text = "│ %s   ▬ %s   · %s" % [tr("standard round"), tr("this round"), tr("longer = better")]
		for c: Dictionary in _press_pick_bars(rows):
			ui._v_bench.put_change(cmp_rows, c, UiTheme.INK_GAIN if int(c["kind"]) > 0 else (UiTheme.INK_COST if int(c["kind"]) < 0 else UiTheme.INK))
	cmp_rows.end()

## Wybór słupków: największy zysk i największy koszt zawsze (magnum: +15% obrażeń obok zużycia broni), reszta wg wielkości zmiany; kolejność
## jak w `rows` (od największej).
func _press_pick_bars(rows: Array) -> Array:
	var keep: Array = []
	for want in [1, -1]:
		for c: Dictionary in rows:
			if int(c["kind"]) == want:
				keep.append(c)
				break
	for c: Dictionary in rows:
		if keep.size() >= PRESS_BARS:
			break
		if not keep.has(c):
			keep.append(c)
	return rows.filter(func(c: Dictionary) -> bool: return keep.has(c))

## Zmiany naboju `k` względem zwykłego tego kalibru (modyfikatory ammo.gd) od największej: {label, text, kind −1 / 0 / 1, a, b, lower,
## bool, w}. Mnożnik — słupek (zwykły 1 → ten nabój), dodatek i ustawienie — wpis.
func press_cmp(k: String) -> Array:
	var ct := Ammo.from_kind(k)
	if ct.is_empty() or String(ct["cal"]) == "40mm":
		return []
	var t := Ammo.type_of(String(ct["cal"]), int(ct["t"]))
	var out: Array = []
	if bool(t.get("subsonic", false)):
		out.append({"label": tr("Bullet crack"), "text": tr("none — quieter"), "kind": 1, "bool": true, "w": 2.0})
	if bool(t.get("slug", false)):
		out.append({"label": tr("Pellets"), "text": tr("one heavy slug"), "kind": 0, "bool": true, "w": 1.5})
	for r in _ammo_rows(k):
		if String(r[0]) in ["Bullet crack", "Pellets"]:
			continue
		var m: Array = []
		for mm in t.get("mods", []):
			if ui.AMMO_FIELDS.has(String(mm[0])) and String(ui.AMMO_FIELDS[String(mm[0])][0]) == String(r[0]):
				m = mm
		var e := {"label": tr(String(r[0])), "text": UiTheme.num_text(String(r[1])), "kind": int(r[2]), "w": 0.25, "bool": true}
		if not m.is_empty() and String(m[1]) == "mul":
			e.erase("bool")
			e["a"] = 1.0
			e["b"] = float(m[2])
			e["lower"] = int(ui.AMMO_FIELDS[String(m[0])][1]) < 0
			e["w"] = absf(float(m[2]) - 1.0) + (1.0 if String(m[0]) == "damage" else 0.0)     # obrażenia zawsze w słupkach (magnum, HOT)
		out.append(e)
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return float(x["w"]) > float(y["w"]))
	return out

## Zakładki kalibrów: widoczne kalibry kupionej broni (D2), wybrana, czerwony róg przy gotowej dostawie do odebrania.
func _sync_press_tabs(cal: String) -> void:
	var shown := press_shown_cals()
	for t in press_tabs.get_children():
		var tab := t as Widgets.FolderTab
		var c := String(tab.get_meta("cal"))
		tab.visible = shown.has(c)
		tab.urgent = press_kinds(c).any(func(x: String) -> bool: return int(Scrap.deliveries.get(x, 0)) > 0)
		tab.set_lit(c == cal)

## Zakładka kalibru: pierwszy nabój z gotową dostawą, inaczej pierwszy wiersz.
func pick_cal(cal: String) -> void:
	var ks := press_kinds(cal)
	if ks.is_empty():
		return
	var k := String(ks[0])
	for x in ks:
		if int(Scrap.deliveries.get(String(x), 0)) > 0:
			k = String(x)
			break
	ui._select_supply(ui._supply_kinds().find(k))

## Krok prasy: ±1 — nabój w kalibrze (wiersz), ±COLS — kaliber (zakładka; ten sam wiersz, jeśli jest). workshop_ui.gd `_transpose`
## zamienia osie (STATION_UX_PLAN.md S1): W / S — nabój, A / D — kaliber.
func press_step(step: int) -> void:
	var all: Array = ui._supply_kinds()
	if ui._sup_sel < 0 or ui._sup_sel >= all.size():
		return
	var k := String(all[ui._sup_sel])
	var cal := String(Ammo.from_kind(k).get("cal", ""))
	var ks := press_kinds(cal)
	if absi(step) == 1:
		if ks.size() > 1:
			ui._select_supply(all.find(ks[posmod(ks.find(k) + step, ks.size())]))
		return
	var cals := press_shown_cals()
	if cals.size() < 2:
		return
	var ks2 := press_kinds(String(cals[posmod(cals.find(cal) + signi(step), cals.size())]))
	ui._select_supply(all.find(ks2[clampi(ks.find(k), 0, ks2.size() - 1)]))

## P1 (P9): taśma prasy — „W / S nabój”, „A / D kaliber” przy więcej niż jednej zakładce (S1), [ENTER] tylko przy działającym przycisku.
func _press_hint(pad: bool) -> String:
	var parts: Array = [StationKit.tape_entry("rows", tr("%s round") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad)))]
	if press_shown_cals().size() > 1:
		parts.append(StationKit.tape_entry("tabs", tr("%s caliber") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad))))
	var kinds: Array = ui._supply_kinds()
	var verb := _accept_verb(String(kinds[ui._sup_sel]) if ui._sup_sel >= 0 and ui._sup_sel < kinds.size() else "")
	if verb != "":
		parts.append(StationKit.tape_entry("act", verb % ui._cap("menu_accept", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)

# ---------------------------------------------------------------- pirotechnika: karta wydania (PYRO_CLARITY_PLAN.md P1)

## Grupa przedmiotu stołu pirotechnicznego: rzucany — granaty, kładziony — ładunki, nabój — 40 mm.
func pyro_group(k: String) -> String:
	if Throwables.is_ammo(k):
		return "40mm"
	return "grenades" if String(Throwables.KINDS[k]["mode"]) == "throw" else "charges"

## Przedmioty grupy `g` w kolejności listy zaopatrzenia.
func pyro_kinds(g: String) -> Array:
	var out: Array = []
	for k in ui._supply_kinds():
		if _is_pyro_kind(String(k)) and pyro_group(String(k)) == g:
			out.append(String(k))
	return out

## D2: grupy z zakładką — 40 MM tylko z kupioną wyrzutnią albo z partią 40 mm w prasie / dostawą do odbioru.
func pyro_shown_groups() -> Array:
	var out: Array = []
	for g: Array in PYRO_GROUPS:
		var id := String(g[0])
		var ks := pyro_kinds(id)
		if ks.is_empty():
			continue
		if id == "40mm" and _cal_users("40mm").is_empty() \
			and not ks.any(func(k: String) -> bool: return Scrap.ordered(k) > 0 or int(Scrap.deliveries.get(k, 0)) > 0):
			continue
		out.append(id)
	return out

## Jeden stan wiersza przedmiotu: komplet, kup · cena (z brakiem złomu); naboje 40 mm jak w prasie (partia, dostawa) — [tekst, kolor].
func pyro_tail(k: String) -> Array:
	if Throwables.is_ammo(k):
		return press_tail(k)
	if not Scrap.enabled():
		return ["—", UiTheme.INK_MUTED]
	if Arsenal.get_throwable(k) >= int(Throwables.KINDS[k]["max"]):
		return [tr("full · the squad cannot carry more"), UiTheme.INK_MUTED]
	var price := Throwables.price_of(k)
	if price > Scrap.bank:
		return [tr("buy +1 · %d scrap (%d missing)") % [price, price - Scrap.bank], UiTheme.INK_COST]
	return [tr("buy +1 · %d scrap") % price, UiTheme.INK_PRICE]

## Karta stołu pirotechnicznego: nagłówek (na zakładce 40 MM ze stanem prasy, D3), wiersze grupy z jednym stanem, pod nimi nazwa wybranego
## przedmiotu (miejsce na pieczątkę), jedno zdanie `role` (40 mm: broń i pudełko), NA MISJĘ, HAŁAS, zapalnik i schemat (D4–D5). Opis tylko
## przy 40 mm (bez schematu — rodzaj naboju z ammo.gd i [Z]); bez „nazwa · rodzaj”, tabeli zapasu, VU i spisu kolejek warsztatu.
func _fill_pyro(k: String) -> void:
	var g := pyro_group(k)
	var forty := g == "40mm"
	var d: Dictionary = Throwables.KINDS[k]
	press_head.put(tr("PYROTECHNICS ISSUE CARD"), tr("Press %d / %d") % [Scrap.orders.size(), Scrap.PRESS_SLOTS] if forty else "")
	ui._s_title.text = tr(String(d["full"]))
	if forty:
		var users := _cal_users("40mm")
		if users.is_empty():
			users = _cal_users("40mm", false)
		press_sub.text = tr("For %s  ·  box of %d rounds") % [" / ".join(users), Throwables.box_of(k)]
	else:
		press_sub.text = tr(String(d.get("role", "")))
	var all: Array = ui._supply_kinds()
	order_rows.begin()
	for kk in pyro_kinds(g):
		_pyro_row(kk, all.find(kk), kk == k)
	order_rows.end()
	press_more.text = _pyro_more()
	press_more.visible = press_more.text != ""
	form.visible = not forty
	if not forty:
		var issue := int(d["issue"])
		_entry("issue", "PER MISSION", tr("%d free every mission") % issue if issue > 0 else tr("nothing free — purchase only"))
		_entry("noise", "NOISE", UiTheme.num_text(Codex.noise_text(k)))
	var text := ""
	if forty:
		var ct := Ammo.from_kind(k)
		text = tr(String(Ammo.type_of(String(ct["cal"]), int(ct["t"])).get("note", d["note"])))
		text += "\n" + tr("[%s] in the field picks the ammo type for the next magazine.") % Actions.key("ammo_type")
	ui._s_text.text = text
	ui._s_text.visible = text != ""
	text_rule.visible = text != ""
	_fill_fuse(k)
	_fill_blast(k)
	_sync_pyro_tabs(g)

## Wiersz przedmiotu: nazwa, zapas (przedmioty w sztukach, 40 mm w pudełkach), jeden stan; wybrany na zakreślonym pasku, klik wybiera.
func _pyro_row(k: String, idx: int, sel: bool) -> void:
	if Throwables.is_ammo(k):
		_press_row(k, idx, sel)
		return
	var tail := pyro_tail(k)
	var d: Dictionary = Throwables.KINDS[k]
	var stock := "%d / %d" % [Arsenal.get_throwable(k), int(d["max"])]
	_paper_row(k, idx, sel, "%s  ·  %s   —   %s" % [tr(String(d["name"])), UiTheme.num_text(stock), tail[0]], tail[1])

## D2: „+3 naboje 40 mm — kup WRATH-4 przy ławie”, gdy zakładki 40 MM nie ma; "" — jest.
func _pyro_more() -> String:
	if pyro_shown_groups().has("40mm"):
		return ""
	return _cal_line("40mm", pyro_kinds("40mm").size())

## Zakładki grup: widoczne (D2), wybrana, czerwony róg przy gotowej dostawie 40 mm do odebrania.
func _sync_pyro_tabs(g: String) -> void:
	var shown := pyro_shown_groups()
	for t in pyro_tabs.get_children():
		var tab := t as Widgets.FolderTab
		var id := String(tab.get_meta("group"))
		tab.visible = shown.has(id)
		tab.urgent = id == "40mm" and pyro_kinds(id).any(func(x: String) -> bool: return int(Scrap.deliveries.get(x, 0)) > 0)
		tab.set_lit(id == g)

## Zakładka grupy: pierwszy nabój z gotową dostawą, inaczej pierwszy wiersz.
func pick_group(g: String) -> void:
	var ks := pyro_kinds(g)
	if ks.is_empty():
		return
	var k := String(ks[0])
	for x in ks:
		if int(Scrap.deliveries.get(String(x), 0)) > 0:
			k = String(x)
			break
	ui._select_supply(ui._supply_kinds().find(k))

## Krok stołu (jak prasa): ±1 — przedmiot w grupie (wiersz), ±COLS — grupa (zakładka; ten sam wiersz, jeśli jest). Klawisze przez
## workshop_ui.gd `_transpose` (S1): W / S — przedmiot, A / D — grupa.
func pyro_step(step: int) -> void:
	var all: Array = ui._supply_kinds()
	if ui._sup_sel < 0 or ui._sup_sel >= all.size():
		return
	var k := String(all[ui._sup_sel])
	var g := pyro_group(k)
	var ks := pyro_kinds(g)
	if absi(step) == 1:
		if ks.size() > 1:
			ui._select_supply(all.find(ks[posmod(ks.find(k) + step, ks.size())]))
		return
	var gs := pyro_shown_groups()
	if gs.size() < 2:
		return
	var ks2 := pyro_kinds(String(gs[posmod(gs.find(g) + signi(step), gs.size())]))
	ui._select_supply(all.find(ks2[clampi(ks.find(k), 0, ks2.size() - 1)]))

## P1 (P10): taśma stołu — „W / S przedmiot”, „A / D grupa” przy więcej niż jednej zakładce (S1), „1 / 2 zapalnik” przy przedmiocie z zapalnikiem,
## [ENTER] tylko przy działającym przycisku.
func _pyro_hint(pad: bool) -> String:
	var kinds: Array = ui._supply_kinds()
	var k := String(kinds[ui._sup_sel]) if ui._sup_sel >= 0 and ui._sup_sel < kinds.size() else ""
	var parts: Array = [StationKit.tape_entry("rows", tr("%s item") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad)))]
	if pyro_shown_groups().size() > 1:
		parts.append(StationKit.tape_entry("tabs", tr("%s group") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad))))
	if Throwables.FUSES.has(k):
		parts.append(StationKit.tape_entry("switch", tr("%s fuse") % (ui._cap("menu_slot_1", pad) + " / " + ui._cap("menu_slot_2", pad))))
	var verb := _accept_verb(k)
	if verb != "":
		parts.append(StationKit.tape_entry("act", verb % ui._cap("menu_accept", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)
