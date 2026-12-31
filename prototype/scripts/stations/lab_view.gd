extends "res://scripts/stations/station_view.gd"
## Pracownia i tokarka (ST-05, ST-06): wiersze części, droga części, zlecenia i rysunek na karcie, geody, etykiety w świecie. Kartkę broni
## buduje i odświeża bench_view.gd, treść dają `fill_card` i `dress`.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Parts := preload("res://scripts/parts.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const LabArt := preload("res://scripts/station_lab_art.gd")
const Actions := preload("res://scripts/actions.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const StripView := preload("res://scripts/strip_view.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const RowPool := preload("res://scripts/stations/row_pool.gd")

const LATHE_STATS := 3                   ## tyle wierszy tabeli przy części, która już jest na broni
const LATHE_BARS := 3                    ## tyle słupków „teraz → po”
## Dedykowane linijki akt Lab 3 (LORE.md §8.4): klucz broni → klucz tłumaczenia (font whisper_font — bez cyrylicy).
const LAB_FILES := {
	"lr7": "File LR-7 · recovered from █ — do not point beam at █.",
	"hkm9": "File HKM-9 · burn trial on █ in sector █ — partial result.",
	"gniew4": "File WRATH-4 · breach trials in █ — watch roof resonance.",
	"sokol6": "File FALCON-6 · seeker rig from █ — loses lock in silence.",
	"widmo1": "File SPECTER-1 · Lab 3 prototype — one shot wakes the whole █.",
	"ciegno6": "File SINEW-6 · silent launcher for recon in █ — recover bolts.",
}

## Geody z żyły (DIG_LOOT_PLAN.md K4) w karcie pracowni — jeden wiersz z przyciskiem, tylko gdy są (LAB_CLARITY_PLAN.md P1).
var geode_row: HBoxContainer
var geode_text: Label
var geode_btn: Button

## L3 (LATHE_CLARITY_PLAN.md): etykiety tokarki w świecie — „TOKARKA n / 2” nad uchwytem i nazwa części z terminem odbioru przy każdym wałku
## zlecenia (station_state3d.gd `lathe_anchors`). Nakładka pełnego ekranu jak etykiety konserwacji (K5) i zaopatrzenia (Z5).
var lathe_labels: Control
var lathe_btns: Array = []               ## [Button, klucz punktu: "chuck" albo indeks wałka]
var _label_rows: RowPool
var _lathe_sig := ""
var _lathe_lines: Array = []

func build_geodes(v: VBoxContainer) -> void:
	geode_row = HBoxContainer.new()
	geode_row.add_theme_constant_override("separation", 8)
	geode_row.visible = false
	v.add_child(geode_row)
	geode_text = Widgets.Pen.hand("", 9, UiTheme.INK_PRICE)
	geode_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	geode_row.add_child(geode_text)
	geode_btn = Button.new()
	geode_btn.name = "CrackGeode"
	geode_btn.focus_mode = Control.FOCUS_NONE
	geode_btn.add_theme_font_size_override("font_size", 9)
	geode_btn.pressed.connect(crack_geode)
	geode_row.add_child(geode_btn)

## Otwarcie jednej geody (serwer losuje; wynik — `Scrap.geode_opened` → `_on_geode_opened`).
func crack_geode() -> void:
	if Scrap.geodes <= 0:
		ui._say(tr("No geodes — dig them out of ore veins."), UiTheme.MUTED)
		return
	Scrap.request_open_geode()

## Kartka pracowni (LAB_CLARITY_PLAN.md) i tokarki (LATHE_CLARITY_PLAN.md L2): nagłówek druku z zajętymi miejscami, wiersze części, droga części,
## „teraz → po”, przycisk i stała pieczątka — „ZBADANO” przy części z rysunkiem, „PRZYJĘTO” przy części na tokarce.
func fill_card(p: GunPick) -> void:
	var stamp := ""
	if ui._mode == "lab":                                    # D3: w rogu próbki (jedyne miejsce w karcie poza kosztem) i zajęte stanowiska badań
		ui._svc_head.put(tr("LABORATORY LOG"), tr("Samples %d · lab %d / %d") % [Scrap.samples, Scrap.research.size(), Scrap.LAB_SLOTS])
		if _schematic_ready(p.id):
			stamp = tr("RESEARCHED")
	else:
		ui._svc_head.put(tr("WORK ORDER CARD"), tr("Lathe %d / %d") % [Scrap.lathe.size(), Scrap.LATHE_SLOTS])
		if Scrap.lathe.has(p.id):
			stamp = tr("ACCEPTED")
	_fill_parts(p)
	if p.is_part():
		_fill_chain(p)
	_fill_stats(p)
	_fill_action(p)
	ui._v_fx._hold_stamp(ui._arms_paper, stamp)

## Wiersze części broni: gniazdo, nazwa i etap jednym wpisem ze słownika `Upgrades` (UPGRADES_CLARITY_PLAN.md E2) — tym samym co na ławie,
## w teczce ROZWÓJ i w szafie strzelnicy. Pod nimi bronie bez zakładki (D2).
func _fill_parts(p: GunPick) -> void:
	var rows: RowPool = ui._v_bench.tier_rows
	for i in p.ops.size():
		var id := String(p.ops[i]["id"])
		var sel: bool = i == ui._opt
		var b: Button = rows.take(&"part_" + ui._mode, _new_part)
		b.set_meta("opt", i)
		b.text = "%s: %s   —   %s" % [ui._v_bench._slot_label(p.key, String(p.ops[i]["slot"])), Upgrades.part_name(id), Upgrades.tag(id)]
		# STATION_UX_PLAN.md S0 (U3): ten sam kursor co szafka i gabloty — sama plama lampy miała z papierem 1,12 : 1
		Widgets.Cursor.dress(b, Widgets.Cursor.row(sel), Widgets.row_ink(Upgrades.ink_of(Upgrades.stage(id)), sel))
	var more := _lathe_more()
	if more != "":
		(rows.take(&"more_" + ui._mode, _new_more) as Label).text = more

func _new_part() -> Button:
	var b := Button.new()
	b.flat = false                                           # S0 (U3): płaski przycisk nie rysuje stylu — kursor (i dawna plama) były niewidoczne
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 9)
	b.add_theme_constant_override("outline_size", 0)
	if ui._mode == "lab":                                    # spis części dziennika maszynopisem (E4)
		b.add_theme_font_override("font", UiTheme.whisper_font())
	b.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	b.pressed.connect(_pick_part.bind(b))
	return b

func _pick_part(b: Button) -> void:
	ui._v_bench._pick_opt(int(b.get_meta("opt")))

func _new_more() -> Label:
	return Widgets.Pen.typed("", 7, UiTheme.INK_MUTED) if ui._mode == "lab" else UiTheme.ink("", 7, UiTheme.INK_MUTED)

## D2: „+2 w późniejszej strefie · +1 do kupienia przy ławie” — bronie specjalne bez zakładki; "" — wszystkie mają zakładkę.
func _lathe_more() -> String:
	var later := 0
	var buy := 0
	for k in Scrap.LAB_WEAPONS:
		var w := Weapons.index_of(String(k))
		if w < 0 or Scrap.is_unlocked(w) or not ui.LIST.has(w):
			continue
		if Scrap.is_later(w):
			later += 1
		else:
			buy += 1
	var bits: Array = []
	if later > 0:
		bits.append(tr("+%d in a later zone") % later)
	if buy > 0:
		bits.append(tr("+%d to buy at the bench") % buy)
	return "  ·  ".join(bits)

## „Teraz → po” jako słupki — najwyżej LATHE_BARS największych zmian; przy części, która już jest na broni, trzy pierwsze parametry (karta
## mieści się bez przewijania, pełne porównanie zostaje na ławie).
func _fill_stats(p: GunPick) -> void:
	ui._d_stats.columns = 2 if p.preview == null else 1
	if p.preview != null:
		Widgets.compare_rows(ui._v_bench.stat_rows, tr("now"), tr("after the swap"), Upgrades.changes(p.key, p.cur, p.preview).slice(0, LATHE_BARS))
		return
	for row: Array in ui._v_bench._comparison_rows(p.cur).slice(0, LATHE_STATS):
		_stat(String(row[0]), UiTheme.INK_MUTED)
		_stat(UiTheme.num_text(String(row[1])), UiTheme.INK)

func _stat(text: String, col: Color) -> void:
	var l: Label = ui._v_bench.stat_rows.take(&"stat", UiTheme.ink.bind("", 9))
	l.text = text
	Widgets.Pen.tint(l, col)

## Przycisk zlecenia: pracownia — cała część (badanie i toczenie płacone raz, UPGRADES_CLARITY_PLAN.md E3), tokarka — toczenie ze schematu
## z misji albo kolejka, gdy tokarka jest pełna. W każdym innym etapie nie ma go: co dalej, mówi wiersz części i zdanie pod drogą.
func _fill_action(p: GunPick) -> void:
	var b := ui._action
	var st := Upgrades.stage(p.id)
	if ui._mode == "lab" and st == Upgrades.Stage.ORDER:
		if Scrap.research.size() >= Scrap.LAB_SLOTS:
			b.text = tr_n("The lab is busy  ·  %d project per mission", "The lab is busy  ·  %d projects per mission", Scrap.LAB_SLOTS) % Scrap.LAB_SLOTS
			Widgets.act_state(b, "busy", 0)
		else:
			var cost := Upgrades.total_cost(p.id)
			b.text = tr("Order the part  ·  %s") % Upgrades.cost_text(cost)
			Widgets.act_ready(b, int(cost["scrap"]))
	elif ui._mode == "lathe" and st == Upgrades.Stage.SCHEMATIC:
		var price := Scrap.machine_price(p.id)
		var full := Scrap.lathe.size() >= Scrap.LATHE_SLOTS
		b.text = (tr("Queue for the lathe  ·  %d scrap") if full else tr("Machine  ·  %d scrap  ·  ready after the mission")) % price
		Widgets.act_ready(b, price)
	else:
		Widgets.no_action(b)

## [ENTER] przy części `id`: zlecenie albo jedno zdanie, dlaczego nie teraz.
func act(id: String) -> void:
	var lab: bool = ui._mode == "lab"
	var why := ""
	match Upgrades.stage(id):
		Upgrades.Stage.FITTED, Upgrades.Stage.OWNED:
			why = tr("Already known — fit it at the workshop bench.") if lab else tr("Already made — fit it at the workshop bench.")
		Upgrades.Stage.MACHINING:
			why = tr("On the lathe — ready after the next mission.")
		Upgrades.Stage.QUEUED:
			why = tr("The lathe takes it when a slot is free") + "."
		Upgrades.Stage.RESEARCH:
			why = tr("Being researched — ready after the next mission.")
		Upgrades.Stage.SCHEMATIC:
			if lab:
				why = tr("Already researched — make it on the lathe downstairs.")
			else:
				Scrap.request_machining(id)
		_:
			if lab:
				Scrap.request_research(id)
			else:
				why = tr("No schematic — research it at the lab first.")
	if why != "":
		ui._say(why, UiTheme.MUTED)

## Czego nie ma na liście wierszy: geody i linijka akt (pracownia), tablica korkowa z drogą części, rysunek części (tokarka) — każde tylko
## tam, gdzie ma co pokazać. Kolejność kartki: `_build_detail` w bench_view.gd.
func dress(p: GunPick) -> void:
	var lab: bool = ui._mode == "lab"
	geode_row.visible = lab and Scrap.geodes > 0
	if geode_row.visible:
		geode_text.text = tr("GEODES  ·  %d") % Scrap.geodes
		geode_btn.text = Actions.fmt(tr("[{menu_details}]  Crack one open"))
	ui._cork.visible = lab and p.is_part()
	ui._redacted.visible = lab
	if lab:
		var file := ui._redacted as LabArt.Redacted
		file.text = tr(String(LAB_FILES[p.key])) if LAB_FILES.has(p.key) else tr("File %s · recovered from █ — do not point at █.") % String(p.cur.name)
		file.queue_redraw()
	# S3.3: rysunek tylko przy części ze schematem (gotowym, na tokarce albo już wykonanej) — karta przy 720p nie musi się przewijać
	ui._blueprint.visible = ui._mode == "lathe" and p.is_part() and _schematic_ready(p.id)
	if ui._blueprint.visible:
		_draw_part(p)

## Rysunek części tuszem na karcie zlecenia (szablon wg gniazda, tabliczka rysunkowa; LATHE_CLARITY_PLAN.md D3). Wymiary z nazwy części —
## każda ma swoje i zawsze te same.
func _draw_part(p: GunPick) -> void:
	var bp := ui._blueprint as LabArt.Blueprint
	var n := absi(hash(p.id))
	bp.slot = p.slot
	bp.title = Upgrades.part_name(p.id).to_upper()
	bp.line2 = "%s · %s · %s" % [String(p.cur.name), ui._v_bench._slot_label(p.key, p.slot).to_upper(), tr("1 PC.")]
	bp.dims = Vector2(30 + n % 30, 12 + (n / 31) % 20)
	bp.queue_redraw()

## Część ma rysunek dla tokarki: schemat z pracowni, zlecenie na tokarce albo część już wykonana.
static func _schematic_ready(id: String) -> bool:
	return Scrap.schematics.has(id) or Scrap.lathe.has(id) or Scrap.has_part(id)

## Droga części broni specjalnej PRÓBKI › BADANIE › SCHEMAT › TOKARKA › ŁAWA: pracownia — kartki na korku, tokarka — jeden wiersz; zrobione kroki
## zielone, bieżący z paskiem. Pod nią odręcznie etap i następny krok ze słownika `Upgrades` (UPGRADES_CLARITY_PLAN.md P2).
func _fill_chain(p: GunPick) -> void:
	var step := 0
	var busy := false
	if Scrap.has_part(p.id):
		step = 5 if Profile.fitted(p.key, p.slot) == p.id else 4
	elif Scrap.lathe.has(p.id):
		step = 3
		busy = true
	elif Scrap.schematics.has(p.id):
		step = 3
	elif Scrap.research.has(p.id):
		step = 1
		busy = true
	elif Scrap.samples >= Scrap.research_cost(p.id).x:
		step = 1
	if ui._mode == "lab":                                     # tablica korkowa (ST-05): kartki kroków na pinezkach, czerwona nić
		var subs := [tr("in jars"), tr("here"), tr("printout"), "ST-06", tr("fitting")]    # P4: liczba próbek tylko w nagłówku i w koszcie
		var steps: Array = []
		for i in ui.LAB_STEPS.size():
			steps.append([tr(ui.LAB_STEPS[i]), subs[i]])
		var ck := ui._cork as LabArt.CorkChain
		ck.steps = steps
		ck.step = step
		ck.busy = busy
		ck.queue_redraw()
	else:
		_fill_steps(step, busy)
	var ps := Upgrades.state(p.id)
	var note := "%s — %s" % [Upgrades.stage_word(int(ps["stage"])), String(ps["next"])]
	if int(ps["short_samples"]) > 0:
		note += "  " + tr("Elites, bosses and side goals drop samples.")
	(ui._v_bench.panel_rows.take(&"note", _new_note) as Label).text = note

func _new_note() -> Label:
	var l := Widgets.Pen.hand("", 10)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = ui.DETAIL_W
	return l

static var _step_boxes := {}                                 ## bieżący krok → tło, wspólne dla wszystkich kroków drogi

## Droga części jednym wierszem (tokarka): kroki zrobione zielone, bieżący na pasku lampy.
func _fill_steps(step: int, busy: bool) -> void:
	var row: Control = ui._v_bench.panel_rows.take(&"steps", _new_steps)
	var cells: Array = row.get_meta("cells")
	for i in cells.size():
		var here := i == step
		if not _step_boxes.has(here):
			var box := StyleBoxFlat.new()
			box.bg_color = UiTheme.PAPER_SEL if here else Color(0, 0, 0, 0)
			box.set_content_margin_all(1)
			box.content_margin_left = 3
			box.content_margin_right = 3
			_step_boxes[here] = box
		var cell: PanelContainer = cells[i]
		if cell.get_theme_stylebox("panel") != _step_boxes[here]:
			cell.add_theme_stylebox_override("panel", _step_boxes[here])
		var l: Label = cell.get_child(0)
		l.text = tr(ui.LAB_STEPS[i]) + ("…" if busy and here else "")
		Widgets.Pen.tint(l, UiTheme.INK_GAIN if i < step else (UiTheme.INK if here else UiTheme.INK_MUTED))

func _new_steps() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	var cells: Array = []
	for i in ui.LAB_STEPS.size():
		if i > 0:
			row.add_child(UiTheme.ink("›", 8, UiTheme.INK_MUTED))
		var cell := PanelContainer.new()
		cell.add_child(UiTheme.ink("", 8))
		row.add_child(cell)
		cells.append(cell)
	row.set_meta("cells", cells)
	return row

func _on_machining_result(id: String, _ok: bool, reason: String) -> void:
	if not ui._open:
		return
	match reason:
		"ok":
			if Scrap.chain_has(id):                                  # E3: pełna tokarka — schemat w kolejce, toczenie opłacone
				ui._say(tr("%s queued — the lathe takes it when a slot is free.") % Upgrades.part_name(id), UiTheme.OK)
			else:
				ui._say(tr("%s on the lathe — ready after the next mission.") % Upgrades.part_name(id), UiTheme.OK)
			ui._v_fx._success_fx()
		"poor":
			ui._refuse_poor(Scrap.machine_price(id))
		"busy":
			ui._say(tr_n("The lathe is busy — %d job per mission.", "The lathe is busy — %d jobs per mission.", Scrap.LATHE_SLOTS) % Scrap.LATHE_SLOTS, UiTheme.MUTED)
		"noschem":
			ui._say(tr("No schematic — research it at the lab first."), UiTheme.MUTED)
		"owned":
			ui._say(tr("Already made."), UiTheme.MUTED)
		_:
			ui._refuse(reason)
	ui._refresh()

func _on_research_result(id: String, _ok: bool, reason: String) -> void:
	if not ui._open:
		return
	match reason:
		"ok":
			ui._say(tr("%s ordered — schematic after the next mission, part after the one after.") % Upgrades.part_name(id), UiTheme.OK)
			ui._v_fx._success_fx()
			_hear_jars()                                            # D2a: preparaty w słojach „słyszą” pracę pracowni (P3)
		"samples":
			ui._say(tr("Not enough samples (%d needed) — elites and bosses drop them.") % Scrap.research_cost(id).x, UiTheme.DANGER)
		"poor":
			ui._refuse_poor(Scrap.chain_price(id))
		"busy":
			ui._say(tr_n("The lab is busy — %d project per mission.", "The lab is busy — %d projects per mission.", Scrap.LAB_SLOTS) % Scrap.LAB_SLOTS, UiTheme.MUTED)
		"locked":
			ui._say(tr("Buy the gun at the workshop bench first."), UiTheme.MUTED)
		"owned":
			ui._say(tr("Already known."), UiTheme.MUTED)
		_:
			ui._refuse(reason)
	ui._refresh()

## Preparaty w słojach na biurku (station_state3d.gd `hear`) zwracają się w losową stronę — pracownia coś zrobiła.
func _hear_jars() -> void:
	var st = ui._station_state()
	if st != null:
		st.hear(1.0 if randf() < 0.5 else -1.0)

## Geoda otwarta (Scrap.geode_opened, u każdego peera): otwierający widzi wynik na karcie, reszta tylko odświeża tablicę.
func _on_geode_opened(res: Dictionary) -> void:
	if not ui._open:
		return
	if int(res.get("by", -1)) == NoiseMgr.local_id():
		var reason := String(res.get("reason", ""))
		match reason:
			"ok":
				ui._say(tr("Geode cracked open") + " — " + Scrap.geode_text(res), UiTheme.OK)
				ui._v_fx._success_fx()
				_hear_jars()
			"none":
				ui._say(tr("No geodes — dig them out of ore veins."), UiTheme.MUTED)
			_:
				ui._refuse(reason)
	ui._refresh()

## L3: nakładka etykiet tokarki (budowana raz, z panelem).
func build_lathe_labels() -> void:
	lathe_labels = Control.new()
	lathe_labels.name = "LatheLabels"
	lathe_labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lathe_labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lathe_labels.visible = false
	lathe_labels.draw.connect(func() -> void:
		for l: Array in _lathe_lines:
			Widgets.draw_label_line(lathe_labels, l[0], l[1]))
	ui.add_child(lathe_labels)
	_label_rows = RowPool.new(lathe_labels)

## Część pod kursorem karty tokarki ("" — szlifierka albo brak).
func _lathe_pick() -> String:
	if ui._grind and ui._mode == "lathe":
		return ""
	var ops: Array = ui._v_bench._options(int(ui.LIST[ui._sel]))
	return String(ops[ui._opt].get("id", "")) if ui._opt >= 0 and ui._opt < ops.size() else ""

## L3: etykiety nad tokarką (co klatkę z workshop_ui.gd, jak `sync_labels` konserwacji): tylko zakładka TOKARKA, karta na miejscu.
## Pracownia (LAB_CLARITY_PLAN.md P3–P4) tak samo: „PRÓBKI n” nad słojami, „PRACOWNIA n / 2” nad tacą i badane części; część spod kursora
## karty leży przygaszona obok tacy.
func sync_lathe_labels() -> void:
	if lathe_labels == null:
		return
	var lab: bool = ui._mode == "lab"
	var press: bool = ui._mode == "press"                  # PRESS_CLARITY_PLAN.md D6–D7: etykiety prasy tym samym rzędem
	var st = ui._station_state() if ui._open and ui._mode in ["lathe", "lab", "press"] else null
	if st != null and lab:
		st.set_lab_pick(_lab_pick())
	if st != null and press:
		st.set_press_pick(_press_pick())
	var anchors: Dictionary = (st.press_anchors() if press else (st.lab_anchors() if lab else st.lathe_anchors())) if st != null else {}
	lathe_labels.visible = not anchors.is_empty() and ui._slide <= 0.0 and ui._card.modulate.a > 0.98 and ui.size.y > 0.0
	if not lathe_labels.visible:
		return
	var gw: int = int(ui.LIST[ui._sel]) if ui._grind and not lab and not press else -1
	var gk := String(Weapons.def(gw).key) if gw >= 0 else ""
	var jobs: Array = Scrap.research if lab else (Scrap.orders if press else Scrap.lathe)
	var pick := _press_sel() if press else _lathe_pick()
	var sig := "%s|%d|%s|%s|%s|%d|%d|%s" % [ui._mode, jobs.size(), ",".join(jobs), pick, gk, int(Profile.edge_of(gk)) if gk != "" else -1, Scrap.samples,
		str(Scrap.deliveries) if press else ""]
	if sig != _lathe_sig:
		_lathe_sig = sig
		lathe_btns.clear()
		_label_rows.begin()
		if lab:
			_lab_build()
		elif press:
			_press_build()
		else:
			_lathe_build(gk)
		_label_rows.end()
	_lathe_place(anchors)

## Etykieta nad punktem `at` (nazwa punktu albo numer części, pudełka — `anchors` stanu stanowiska).
func _label(at: Variant, text: String, lit := false, pick := Callable(), alert := false) -> void:
	lathe_btns.append([Widgets.put_label(_label_rows, text, lit, pick, alert), at])

## Część spod kursora karty pracowni, której jeszcze nie ma (bez badania, schematu, zlecenia i wykonania) — "" inaczej.
func _lab_pick() -> String:
	var id := _lathe_pick()
	if id == "" or Scrap.research.has(id) or Scrap.schematics.has(id) or Scrap.lathe.has(id) or Scrap.has_part(id):
		return ""
	return id

## Nabój wybrany na karcie prasy ("" — poza prasą).
func _press_sel() -> String:
	var kinds: Array = ui._supply_kinds()
	return String(kinds[ui._sup_sel]) if ui._mode == "press" and ui._sup_sel >= 0 and ui._sup_sel < kinds.size() else ""

## PRESS_CLARITY_PLAN.md D7: nabój z karty bez partii w prasie i bez dostawy — leży przygaszony obok partii; "" inaczej.
func _press_pick() -> String:
	var k := _press_sel()
	if k == "" or Scrap.ordered(k) > 0 or int(Scrap.deliveries.get(k, 0)) > 0:
		return ""
	return k

## D6–D7: etykiety prasy — zajęte miejsca nad prasą, każda partia z terminem, każde gotowe pudełko z liczbą naboi (kolejność jak
## `press_items` w station_state3d.gd); wybrana na karcie w kolorze lampy, klik wybiera wiersz.
func _press_build() -> void:
	var sel := _press_sel()
	_label("press", tr("PRESS %d / %d") % [Scrap.orders.size(), Scrap.PRESS_SLOTS])
	var items: Array = []                                   # [rodzaj, liczba naboi do odbioru; 0 — partia w prasie]
	for k in Scrap.orders:
		items.append([String(k), 0])
	var kinds: Array = Scrap.deliveries.keys()
	kinds.sort()
	for k in kinds:
		if int(Scrap.deliveries[k]) > 0 and items.size() < Scrap.orders.size() + 3:
			items.append([String(k), int(Scrap.deliveries[k])])
	var all: Array = ui._supply_kinds()
	for i in items.size():
		var k := String(items[i][0])
		var nm := String(Throwables.KINDS[k]["name"])
		_label(i, tr("%s · collect %d rounds") % [nm, int(items[i][1])] if int(items[i][1]) > 0 else tr("%s · after the mission") % nm,
			k == sel, ui._v_supply._select_supply.bind(all.find(k)))

## P3–P4: etykiety pracowni — próbki nad słojami, zajęte stanowiska nad tacą, każda badana część z terminem.
func _lab_build() -> void:
	var pick := _lathe_pick()
	_label("jars", tr("SAMPLES %d") % Scrap.samples)
	_label("tray", tr("LAB %d / %d") % [Scrap.research.size(), Scrap.LAB_SLOTS])
	for i in Scrap.research.size():
		var id := String(Scrap.research[i])
		_label(i, tr("%s · after the mission") % tr(String(Parts.get_part(id).get("name", id))), id == pick, _pick_lathe_job.bind(id))

## L3–L4: etykiety — szlifierka: ostrze wybranej broni nad tarczą (czerwona kropka, gdy tępe); tokarka: zajęte pozycje i zlecenia.
func _lathe_build(gk: String) -> void:
	var pick := _lathe_pick()
	if gk != "":
		_label("wheel", "%s  %d%%" % [tr("EDGE"), int(Profile.edge_of(gk))], true, Callable(), Profile.sharpen_time(gk) > 0.0)
		return
	_label("chuck", tr("LATHE %d / %d") % [Scrap.lathe.size(), Scrap.LATHE_SLOTS])
	for i in Scrap.lathe.size():
		var id := String(Scrap.lathe[i])
		_label(i, tr("%s · after the mission") % tr(String(Parts.get_part(id).get("name", id))), id == pick, _pick_lathe_job.bind(id))

## Rząd etykiet nad punktami w świecie (jak etykiety konserwacji K5): bez nachodzenia, w pasie obok karty, linie do punktów.
func _lathe_place(anchors: Dictionary) -> void:
	var aspect: float = ui.size.x / ui.size.y
	var fr: Dictionary = ui._station.focus_frame(aspect, ui.focus_band(), 0.0)
	var items: Array = []
	var top := INF
	for e in lathe_btns:
		var rods: Array = anchors["rods"]
		var p = anchors.get(String(e[1])) if e[1] is String else (rods[int(e[1])] if int(e[1]) < rods.size() else null)
		var b: Button = e[0]
		b.visible = p != null
		if p == null:
			continue
		var q: Vector3 = StationShot.project(p, fr, aspect)
		b.visible = q.z > 0.0
		if not b.visible:
			continue
		var a := Vector2((q.x + 1.0) * 0.5 * ui.size.x, (1.0 - q.y) * 0.5 * ui.size.y)
		items.append({"b": b, "a": a})
		top = minf(top, a.y)
	items.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return (x["a"] as Vector2).x < (y["a"] as Vector2).x)
	var right: float = ui.focus_band().y * ui.size.x - 8.0
	var y := clampf(top - 90.0, 8.0, ui.size.y - 40.0)
	var prev := -INF
	for it in items:
		var b: Button = it["b"]
		b.size = b.get_combined_minimum_size()
		Widgets.label_dot(b, Widgets.has_dot(b))                 # kropka na prawym górnym rogu po zmianie rozmiaru
		var x := clampf(maxf((it["a"] as Vector2).x - b.size.x * 0.5, prev + 10.0), 8.0, maxf(8.0, right - b.size.x))
		b.position = Vector2(x, y)
		prev = x + b.size.x
	for i in range(items.size() - 2, -1, -1):                    # przy prawej krawędzi pasa: cofnij w lewo, żeby nie nachodziły
		var b: Button = items[i]["b"]
		var nb: Button = items[i + 1]["b"]
		b.position.x = maxf(8.0, minf(b.position.x, nb.position.x - b.size.x - 10.0))
	_lathe_lines.clear()
	for it in items:
		var b: Button = it["b"]
		_lathe_lines.append([it["a"], b.position + Vector2(b.size.x * 0.5, b.size.y)])
	lathe_labels.queue_redraw()

## Klik w etykietę zlecenia: karta pokazuje tę część (jej broń i wiersz).
func _pick_lathe_job(id: String) -> void:
	var w := Weapons.index_of(String(Parts.get_part(id).get("weapon", "")))
	var i: int = ui.LIST.find(w)
	if i < 0 or not ui._v_bench._arms_list().has(i):
		return
	ui._v_bench._select(i)
	var oi: int = ui._v_bench._options(w).find({"slot": String(Parts.get_part(id).get("slot", "")), "id": id})
	if oi >= 0:
		ui._v_bench._pick_opt(oi)

## Taśma tokarki (LATHE_CLARITY_PLAN.md L2, L8): wg zakładki i stanu — wykonanie tylko przy czynnym przycisku, TAB tylko przy dwóch zakładkach.
func _lathe_hint(pad: bool) -> String:
	var parts: Array = []
	if not ui._grind:
		parts.append(StationKit.tape_entry("rows", tr("%s part") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad))))
	parts.append(StationKit.tape_entry("tabs", tr("%s weapon") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad))))
	var act_ok: bool = ui._action != null and ui._action.visible and not ui._action.disabled and ui._action.modulate.a > 0.5 \
		and String(ui._action.get_meta("st", "")) in ["ready", "busy"]
	if act_ok:
		parts.append(StationKit.tape_entry("act", (tr("%s hold: sharpen") if ui._grind else tr("%s machine")) % ui._cap("menu_accept", pad)))
	if ui._grind and StripView.has(String(Weapons.def(int(ui.LIST[ui._sel])).key)):      # STRIP_VIEW_PLAN.md E3: oględziny broni białej na części
		parts.append(StationKit.tape_entry("extra", tr("%s parts") % ui._cap("menu_inspect", pad)))
	if ui._page_btns[0].visible:
		parts.append(StationKit.tape_entry("pages", (tr("%s lathe") if ui._grind else tr("%s grinder")) % ui._cap("menu_tab", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)

## Taśma sterowania pracowni i tokarki (workshop_ui.gd `_controls_hint` wybiera widok stanowiska).
func hint(pad: bool) -> String:
	return _lathe_hint(pad) if ui._mode == "lathe" else _lab_hint(pad)

## Taśma pracowni (LAB_CLARITY_PLAN.md P1, P11): [ENTER] tylko przy części, którą da się zbadać; geody tylko, gdy są.
func _lab_hint(pad: bool) -> String:
	var parts: Array = [StationKit.tape_entry("rows", tr("%s part") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad)))]
	if ui._action != null and ui._action.visible and not ui._action.disabled and ui._action.modulate.a > 0.5 and String(ui._action.get_meta("st", "")) == "ready":
		parts.append(StationKit.tape_entry("act", tr("%s order") % ui._cap("menu_accept", pad)))
	if ui._v_bench._arms_list().size() > 1:
		parts.append(StationKit.tape_entry("tabs", tr("%s weapon") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad))))
	if Scrap.geodes > 0:
		parts.append(StationKit.tape_entry("extra", tr("%s crack a geode") % ui._cap("menu_details", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)
