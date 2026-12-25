extends RefCounted
## Pracownia i tokarka (ST-05, ST-06): korek z łańcuchem, słoje, akta, wydruk; rysunek części na karcie tokarki.
## Wydzielone z workshop_ui.gd (STATION_CARDS_PLAN.md E1 — podział na widoki stanowisk). Stan panelu (kafle, etykiety, wybór) zostaje
## w workshop_ui.gd, tu jest budowa i wypełnianie; `ui` to panel. workshop_ui woła te funkcje przez funkcje o tych samych nazwach.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Parts := preload("res://scripts/parts.gd")
const NotePaletteRef := preload("res://scripts/note_palette.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const LabArt := preload("res://scripts/station_lab_art.gd")
const Actions := preload("res://scripts/actions.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const StripView := preload("res://scripts/strip_view.gd")
const Throwables := preload("res://scripts/throwables.gd")
const Upgrades := preload("res://scripts/upgrades.gd")

var ui                                   ## panel stanowisk (workshop_ui.gd): stan, kafle, etykiety
const LATHE_STATS := 3                   ## tokarka: tyle wierszy „teraz → po” na karcie zlecenia
## Dedykowane linijki akt Lab 3 (LORE.md §8.4): klucz broni → klucz tłumaczenia (font whisper_font — bez cyrylicy).
const LAB_FILES := {
	"lr7": "File LR-7 · recovered from █ — do not point beam at █.",
	"hkm9": "File HKM-9 · burn trial on █ in sector █ — partial result.",
	"gniew4": "File WRATH-4 · breach trials in █ — watch roof resonance.",
	"sokol6": "File FALCON-6 · seeker rig from █ — loses lock in silence.",
	"widmo1": "File SPECTER-1 · Lab 3 prototype — one shot wakes the whole █.",
	"ciegno6": "File SINEW-6 · silent launcher for recon in █ — recover bolts.",
}

## L3 (LATHE_CLARITY_PLAN.md): etykiety tokarki w świecie — „TOKARKA n / 2” nad uchwytem i nazwa części z terminem odbioru przy każdym wałku
## zlecenia (station_state3d.gd `lathe_anchors`). Nakładka pełnego ekranu jak etykiety konserwacji (K5) i zaopatrzenia (Z5).
var lathe_labels: Control
var lathe_btns: Array = []               ## [Button, klucz punktu: "chuck" albo indeks wałka]
var _lathe_sig := ""
var _lathe_lines: Array = []

func _init(panel: Control) -> void:
	ui = panel

## Pracownia i tokarka (ST-05, ST-06): prawa kolumna (odczyt części; od LAB_CLARITY_PLAN.md P1 ukryta) i tablica pod kaflami.
func _build_lab_lathe(left: VBoxContainer, body: HBoxContainer) -> void:
	ui._arms_side = VBoxContainer.new()
	ui._arms_side.add_theme_constant_override("separation", 10)
	ui._arms_side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ui._arms_side.visible = false
	body.add_child(ui._arms_side)
	ui._printout = PanelContainer.new()                      # odczyt części: wydruk z perforacją
	ui._printout.add_theme_stylebox_override("panel", LabArt.printout_box())
	ui._printout.add_child(LabArt.Perforation.new())
	var pv = VBoxContainer.new()
	pv.add_theme_constant_override("separation", 3)
	ui._printout.add_child(pv)
	ui._printout_head = UiTheme.label("", 10, LabArt.printout()["ink"])
	ui._printout_head.add_theme_font_override("font", UiTheme.note_font(NotePaletteRef.Note.PRINTOUT))
	ui._printout_head.add_theme_constant_override("outline_size", 0)
	pv.add_child(ui._printout_head)
	ui._printout.set_meta("body", pv)
	ui._printout.set_meta("lab", true)
	ui._arms_side.add_child(ui._printout)
	ui._lab_board = PanelContainer.new()                     # tablica PROJEKTY pod kaflami (od 1.7.460 — dawniej puste pół karty)
	ui._lab_board.add_theme_stylebox_override("panel", UiTheme.paper_box())      # kartka dziennika (SERVICE_WORK_PLAN.md E4)
	var lb = VBoxContainer.new()
	lb.add_theme_constant_override("separation", 4)
	ui._lab_board.add_child(lb)
	ui._lab_board_cap = Widgets.Pen.typed("", 9)
	lb.add_child(ui._lab_board_cap)
	ui._lab_board_rows = VBoxContainer.new()
	ui._lab_board_rows.add_theme_constant_override("separation", 3)
	lb.add_child(ui._lab_board_rows)
	ui._lab_board.custom_minimum_size.x = ui.COLS * ui.TILE_W
	ui._lab_board.visible = false
	left.add_child(ui._lab_board)

## Pracownia i tokarka: rysunek części (tokarka); pracownia (LAB_CLARITY_PLAN.md P1) — karta jak tokarka: linijka akt pod nazwą broni (D8),
## wiersze części, droga na korku, słupki „teraz → po” (D4), geody tylko, gdy są. Słoje i wydruk zeszły z karty (D3 — słoje stoją w świecie).
## Wołane z `_refresh_detail` po wypełnieniu karty.
func _dress_lab_lathe(w: int, o: Dictionary) -> void:
	var lab = ui._mode == "lab"
	var lathe = ui._mode == "lathe"
	var base: RefCounted = Weapons.base_def(w)
	var key = String(base.key)
	var part = not o.is_empty() and String(o.get("slot", "")) != "service" and String(o.get("id", "")) != ""
	ui._arms_side.visible = false                            # L2 / P1: bez prawej kolumny (zlecenie, słoje i wydruk)
	ui._lab_board.visible = lab and Scrap.geodes > 0
	if lab:
		_fill_lab_board()
	ui._cork.visible = lab and part
	ui._dossier_head.visible = false                         # P12: akta w jednej linijce (`_redacted`)
	ui._redacted.visible = lab
	ui._legacy_stage.visible = ui._mode not in ["service", "lathe", "lab"]
	# S3.3: rysunek tylko przy części ze schematem (gotowym, na tokarce albo już wykonanej); bez schematu był bladym zarysem na ok. 110 px,
	# a co zrobić, mówią wiersz części i droga PRÓBKI › BADANIE › SCHEMAT pod nim — karta przy 720p nie musi się przewijać
	ui._blueprint.visible = lathe and part and _schematic_ready(String(o["id"]))
	_lathe_layout(lathe)
	if ui._d_stats.get_parent() != ui._arms_detail:
		ui._d_stats.reparent(ui._arms_detail)
	ui._arms_detail.move_child(ui._d_stats, ui._d_panel.get_index() + 1)
	if not (lab or lathe):
		return
	if lab:
		for c in ui._d_tiers.get_children():                 # spis części dziennika maszynopisem (E4)
			(c as Control).add_theme_font_override("font", UiTheme.whisper_font())
		(ui._redacted as LabArt.Redacted).text = tr(String(LAB_FILES[key])) if LAB_FILES.has(key) else (tr("File %s · recovered from █ — do not point at █.") % String(base.name))
		ui._redacted.queue_redraw()
	else:
		_dress_lathe(w, o, key, part)
	# L2 / D4: „teraz → po” to słupki (bench_view.gd `_lathe_bars`); bez podglądu (część już zamontowana) tabela — trzy pierwsze wiersze,
	# żeby karta mieściła się bez przewijania; pełne porównanie zostaje na ławie
	if ui._d_stats.columns > 1:
		var cells: Array = ui._d_stats.get_children()
		for i in range(ui._d_stats.columns * LATHE_STATS, cells.size()):
			ui._d_stats.remove_child(cells[i])
			cells[i].free()

## Kolejność karty zlecenia tokarki (LATHE_CLARITY_PLAN.md L2): nazwa broni, wiersze części, rysunek wybranej, droga i zdanie, „teraz → po”,
## opis, przycisk. Pracownia (LAB_CLARITY_PLAN.md P1): nazwa broni, linijka akt, wiersze części, droga na korku, zdanie, słupki, opis, geody.
## Inne stanowiska — kolejność karty ławy (akta i rysunek nad nazwą, wiersze części nad opisem).
func _lathe_layout(on: bool) -> void:
	var d: VBoxContainer = ui._arms_detail
	if ui._d_tiers.get_parent() != d:
		ui._d_tiers.reparent(d)
	if ui._lab_board.get_parent() != d:
		ui._lab_board.reparent(d)
		ui._lab_board.custom_minimum_size.x = 0.0
		ui._lab_board.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	if ui._mode == "lab":
		d.move_child(ui._redacted, ui._d_title.get_index() + 1)
		d.move_child(ui._d_tiers, ui._redacted.get_index() + 1)
		d.move_child(ui._cork, ui._d_tiers.get_index() + 1)
		d.move_child(ui._lab_board, d.get_child_count() - 1)
	elif on:
		d.move_child(ui._d_tiers, ui._d_title.get_index() + 1)
		d.move_child(ui._blueprint, ui._d_tiers.get_index() + 1)
	else:
		d.move_child(ui._cork, ui._svc_head.get_index() + 1)
		d.move_child(ui._dossier_head, ui._cork.get_index() + 1)
		d.move_child(ui._redacted, ui._dossier_head.get_index() + 1)
		d.move_child(ui._blueprint, ui._redacted.get_index() + 1)
		d.move_child(ui._d_tiers, ui._d_text.get_index())

## Geody z żyły (DIG_LOOT_PLAN.md K4) w karcie pracowni — jeden wiersz z przyciskiem, tylko gdy są (LAB_CLARITY_PLAN.md P1; dawniej tablica
## PROJEKTY z miejscami badań i planem na każdą broń — stan badań stoi w nagłówku karty i w wierszach części, P10).
func _fill_lab_board() -> void:
	ui._lab_board_cap.visible = false
	ui._clear_children(ui._lab_board_rows)
	if Scrap.geodes <= 0:
		return
	var gr = HBoxContainer.new()
	gr.add_theme_constant_override("separation", 8)
	var gl = Widgets.Pen.hand(tr("GEODES  ·  %d") % Scrap.geodes, 9, UiTheme.INK_PRICE)
	gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gr.add_child(gl)
	var gb = Button.new()
	gb.name = "CrackGeode"
	gb.focus_mode = Control.FOCUS_NONE
	gb.text = Actions.fmt(tr("[{menu_details}]  Crack one open"))
	gb.add_theme_font_size_override("font_size", 9)
	gb.pressed.connect(crack_geode)
	gr.add_child(gb)
	ui._lab_board_rows.add_child(gr)

## Otwarcie jednej geody (serwer losuje; wynik — `Scrap.geode_opened` → workshop_ui `_on_geode_opened`).
func crack_geode() -> void:
	if Scrap.geodes <= 0:
		ui._say(tr("No geodes — dig them out of ore veins."), UiTheme.MUTED)
		return
	Scrap.request_open_geode()

func _wrap(l: Label) -> void:
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = ui.COLS * ui.TILE_W - 24.0

## Tokarka: rysunek części tuszem na karcie zlecenia (szablon wg gniazda, tabliczka rysunkowa; LATHE_CLARITY_PLAN.md D3). Pieczątkę PRZYJĘTO
## stawia `service_view.gd` `_present_lathe` w wierszu nazwy broni.
func _dress_lathe(w: int, o: Dictionary, key: String, part: bool) -> void:
	var base: RefCounted = Weapons.base_def(w)
	if not part:
		return
	var id = String(o["id"])
	var pd = Parts.get_part(id)
	var bp := ui._blueprint as LabArt.Blueprint
	bp.set_paper(true)
	bp.slot = String(o["slot"])
	bp.title = tr(String(pd.get("name", id))).to_upper()
	bp.line2 = "%s · %s · %s" % [String(base.name), ui._slot_label(key, String(o["slot"])).to_upper(), tr("1 PC.")]
	var hsh = absi(hash(id))
	bp.dims = Vector2(30 + hsh % 30, 12 + (hsh / 31) % 20)
	bp.has_schematic = _schematic_ready(id)
	bp.queue_redraw()

## Część ma rysunek dla tokarki: schemat z pracowni, zlecenie na tokarce albo część już wykonana.
static func _schematic_ready(id: String) -> bool:
	return Scrap.schematics.has(id) or Scrap.lathe.has(id) or Scrap.has_part(id)

## Napisy pod wydrukiem / rysunkiem: kolory atramentu na papierze zamienione na kolory wydruku (zielony na ciemnym).
func _recolor_printout(root: Node) -> void:
	var p = LabArt.printout()
	var map = {UiTheme.INK: p["ink"], UiTheme.INK_MUTED: p["dim"], UiTheme.INK_GAIN: p["ink"], UiTheme.INK_COST: Color("e3b46e"), UiTheme.INK_PRICE: p["dim"]}
	for n in root.find_children("*", "Control", true, false):
		if n is Label or n is Button:
			var c := n as Control
			if c.has_theme_color_override("font_color"):
				var col = c.get_theme_color("font_color")
				if map.has(col):
					c.add_theme_color_override("font_color", map[col])

## Pracownia / tokarka: droga części broni specjalnej PRÓBKI › BADANIE › SCHEMAT › TOKARKA › ŁAWA — zrobione kroki zielone, bieżący z paskiem,
## pod spodem jedno zdanie, co dalej (dawniej trzeba było to wyczytać z nawiasów przy częściach).
func _fill_lab_chain(key: String, slot: String, id: String) -> void:
	if id == "" or not Scrap.is_lab_part(id):
		return
	var rc = Scrap.research_cost(id)
	var step = 0
	var busy = false
	if Scrap.has_part(id):
		step = 5 if Profile.fitted(key, slot) == id else 4
	elif Scrap.lathe.has(id):
		step = 3
		busy = true
	elif Scrap.schematics.has(id):
		step = 3
	elif Scrap.research.has(id):
		step = 1
		busy = true
	elif Scrap.samples >= rc.x:
		step = 1
	# E2 (UPGRADES_CLARITY_PLAN.md P2): zdanie pod łańcuchem to etap i następny krok ze słownika `Upgrades` — te same słowa co w teczce
	var ps := Upgrades.state(id)
	var note := "%s — %s" % [Upgrades.stage_word(int(ps["stage"])), String(ps["next"])]
	if int(ps["short_samples"]) > 0:
		note += "  " + tr("Elites, bosses and side goals drop samples.")
	if ui._mode == "lab":                                     # tablica korkowa (ST-05): kartki kroków na pinezkach, czerwona nić
		var subs = [tr("in jars"), tr("here"), tr("printout"), "ST-06", tr("fitting")]     # P4: liczba próbek tylko w nagłówku i w koszcie
		var steps: Array = []
		for i in ui.LAB_STEPS.size():
			steps.append([tr(ui.LAB_STEPS[i]), subs[i]])
		var ck := ui._cork as LabArt.CorkChain
		ck.steps = steps
		ck.step = step
		ck.busy = busy
		ck.queue_redraw()
		var nl = Widgets.Pen.hand(note, 10)                      # dziennik: wniosek odręcznie (E4)
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.custom_minimum_size.x = ui.DETAIL_W
		ui._d_panel.add_child(nl)
		return
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	for i in ui.LAB_STEPS.size():
		if i > 0:
			row.add_child(UiTheme.ink("›", 8, UiTheme.INK_MUTED))
		var done = i < step
		var cell = PanelContainer.new()
		var box = StyleBoxFlat.new()
		box.bg_color = UiTheme.PAPER_SEL if i == step else Color(0, 0, 0, 0)
		box.set_content_margin_all(1)
		box.content_margin_left = 3
		box.content_margin_right = 3
		cell.add_theme_stylebox_override("panel", box)
		cell.add_child(UiTheme.ink(tr(ui.LAB_STEPS[i]) + ("…" if busy and i == step else ""), 8, UiTheme.INK_GAIN if done else (UiTheme.INK if i == step else UiTheme.INK_MUTED)))
		row.add_child(cell)
	ui._d_panel.add_child(row)
	var l = Widgets.Pen.hand(note, 10) if ui._mode == "lathe" else UiTheme.ink(note, 8)      # L2: tokarka — jedno zdanie odręcznie, co teraz
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = ui.DETAIL_W
	ui._d_panel.add_child(l)

## „1 próbka” / „3 próbki” (badania kosztują 1–2 próbki).
func _samples_text(n: int) -> String:
	return tr_n("%d sample", "%d samples", n) % n                # plural.csv: 1 próbka / 2–4 próbki / 5 próbek

func _on_machining_result(id: String, ok: bool, reason: String) -> void:
	if not ui._open:
		return
	var nm := tr(String(Parts.get_part(id).get("name", id)))
	match reason:
		"station":
			ui._say(tr("Approach the correct station in the hideout."), UiTheme.MUTED)
		"repeat":
			ui._say(tr("Please wait before repeating this action."), UiTheme.MUTED)
		"serviced":
			ui._say(tr("This part was already replaced during this visit."), UiTheme.MUTED)
		"ok":
			if Scrap.chain_has(id):                                  # E3: pełna tokarka — schemat w kolejce, toczenie opłacone
				ui._say(tr("%s queued — the lathe takes it when a slot is free.") % nm, UiTheme.OK)
			else:
				ui._say(tr("%s on the lathe — ready after the next mission.") % nm, UiTheme.OK)
			ui._success_fx()
		"poor":
			ui._drum.broke()
			ui._say(tr("Not enough scrap (%d needed).") % Scrap.machine_price(id), UiTheme.DANGER)
		"busy":
			ui._say(tr_n("The lathe is busy — %d job per mission.", "The lathe is busy — %d jobs per mission.", Scrap.LATHE_SLOTS) % Scrap.LATHE_SLOTS, UiTheme.MUTED)
		"noschem":
			ui._say(tr("No schematic — research it at the lab first."), UiTheme.MUTED)
		"owned":
			ui._say(tr("Already made."), UiTheme.MUTED)
		"off":
			ui._say("No scrap in this mode.", UiTheme.MUTED)
		_:
			ui._say("Cannot do that.", UiTheme.DANGER)
	ui._refresh()

func _on_research_result(id: String, ok: bool, reason: String) -> void:
	if not ui._open:
		return
	var nm := tr(String(Parts.get_part(id).get("name", id)))
	var cost := Scrap.research_cost(id)
	match reason:
		"station":
			ui._say(tr("Approach the correct station in the hideout."), UiTheme.MUTED)
		"repeat":
			ui._say(tr("Please wait before repeating this action."), UiTheme.MUTED)
		"serviced":
			ui._say(tr("This part was already replaced during this visit."), UiTheme.MUTED)
		"ok":
			ui._say(tr("%s ordered — schematic after the next mission, part after the one after.") % nm, UiTheme.OK)
			ui._success_fx()
			_hear_jars()                                            # D2a: preparaty w słojach „słyszą” pracę pracowni (P3)
		"samples":
			ui._say(tr("Not enough samples (%d needed) — elites and bosses drop them.") % cost.x, UiTheme.DANGER)
		"poor":
			ui._drum.broke()
			ui._say(tr("Not enough scrap (%d needed).") % Scrap.chain_price(id), UiTheme.DANGER)
		"busy":
			ui._say(tr_n("The lab is busy — %d project per mission.", "The lab is busy — %d projects per mission.", Scrap.LAB_SLOTS) % Scrap.LAB_SLOTS, UiTheme.MUTED)
		"locked":
			ui._say(tr("Buy the gun at the workshop bench first."), UiTheme.MUTED)
		"owned":
			ui._say(tr("Already known."), UiTheme.MUTED)
		"off":
			ui._say("No scrap in this mode.", UiTheme.MUTED)
		_:
			ui._say("Cannot do that.", UiTheme.DANGER)
	ui._refresh()

## Preparaty w słojach na biurku (station_state3d.gd `hear`) zwracają się w losową stronę — pracownia coś zrobiła.
func _hear_jars() -> void:
	var st = ui._station.get_meta("state3d") if ui._station != null and is_instance_valid(ui._station) and ui._station.has_meta("state3d") else null
	if st != null:
		st.hear(1.0 if randf() < 0.5 else -1.0)

## Geoda otwarta (Scrap.geode_opened, u każdego peera): otwierający widzi wynik na karcie, reszta tylko odświeża tablicę.
func _on_geode_opened(res: Dictionary) -> void:
	if not ui._open:
		return
	if int(res.get("by", -1)) == NoiseMgr.local_id():
		match String(res.get("reason", "")):
			"ok":
				ui._say(tr("Geode cracked open") + " — " + Scrap.geode_text(res), UiTheme.OK)
				ui._success_fx()
				_hear_jars()
			"none":
				ui._say(tr("No geodes — dig them out of ore veins."), UiTheme.MUTED)
			"station":
				ui._say(tr("Approach the correct station in the hideout."), UiTheme.MUTED)
			"repeat":
				ui._say(tr("Please wait before repeating this action."), UiTheme.MUTED)
			_:
				ui._say("Cannot do that.", UiTheme.DANGER)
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

## Część pod kursorem karty tokarki ("" — szlifierka albo brak).
func _lathe_pick() -> String:
	if ui._grind and ui._mode == "lathe":
		return ""
	var ops: Array = ui._options(int(ui.LIST[ui._sel]))
	return String(ops[ui._opt].get("id", "")) if ui._opt >= 0 and ui._opt < ops.size() else ""

## L3: etykiety nad tokarką (co klatkę z workshop_ui.gd, jak `sync_labels` konserwacji): tylko zakładka TOKARKA, karta na miejscu.
## Pracownia (LAB_CLARITY_PLAN.md P3–P4) tak samo: „PRÓBKI n” nad słojami, „PRACOWNIA n / 2” nad tacą i badane części; część spod kursora
## karty leży przygaszona obok tacy.
func sync_lathe_labels() -> void:
	if lathe_labels == null:
		return
	var lab: bool = ui._mode == "lab"
	var press: bool = ui._mode == "press"                  # PRESS_CLARITY_PLAN.md D6–D7: etykiety prasy tym samym rzędem
	var st = ui._station.get_meta("state3d") if ui._open and ui._mode in ["lathe", "lab", "press"] and ui._station != null \
		and is_instance_valid(ui._station) and ui._station.has_meta("state3d") else null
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
		for e in lathe_btns:
			(e[0] as Node).queue_free()
		lathe_btns.clear()
		if lab:
			_lab_build()
		elif press:
			_press_build()
		else:
			_lathe_build(gk)
	_lathe_place(anchors)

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
	var head := Button.new()
	head.focus_mode = Control.FOCUS_NONE
	head.text = tr("PRESS %d / %d") % [Scrap.orders.size(), Scrap.PRESS_SLOTS]
	Widgets.world_label(head, false)
	head.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
	lathe_labels.add_child(head)
	lathe_btns.append([head, "press"])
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
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.text = tr("%s · collect %d rounds") % [nm, int(items[i][1])] if int(items[i][1]) > 0 else tr("%s · after the mission") % nm
		Widgets.world_label(b, k == sel)
		b.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
		b.pressed.connect(ui._select_supply.bind(all.find(k)))
		lathe_labels.add_child(b)
		lathe_btns.append([b, i])

## P3–P4: etykiety pracowni — próbki nad słojami, zajęte stanowiska nad tacą, każda badana część z terminem.
func _lab_build() -> void:
	var pick := _lathe_pick()
	var sb := Button.new()
	sb.focus_mode = Control.FOCUS_NONE
	sb.text = tr("SAMPLES %d") % Scrap.samples
	Widgets.world_label(sb, false)
	sb.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
	lathe_labels.add_child(sb)
	lathe_btns.append([sb, "jars"])
	var head := Button.new()
	head.focus_mode = Control.FOCUS_NONE
	head.text = tr("LAB %d / %d") % [Scrap.research.size(), Scrap.LAB_SLOTS]
	Widgets.world_label(head, false)
	head.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
	lathe_labels.add_child(head)
	lathe_btns.append([head, "tray"])
	for i in Scrap.research.size():
		var id := String(Scrap.research[i])
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.text = tr("%s · after the mission") % tr(String(Parts.get_part(id).get("name", id)))
		Widgets.world_label(b, id == pick)
		b.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
		b.pressed.connect(_pick_lathe_job.bind(id))
		lathe_labels.add_child(b)
		lathe_btns.append([b, i])

## L3–L4: etykiety — szlifierka: ostrze wybranej broni nad tarczą (czerwona kropka, gdy tępe); tokarka: zajęte pozycje i zlecenia.
func _lathe_build(gk: String) -> void:
	var pick := _lathe_pick()
	if gk != "":
		var eb := Button.new()
		eb.focus_mode = Control.FOCUS_NONE
		eb.text = "%s  %d%%" % [tr("EDGE"), int(Profile.edge_of(gk))]
		Widgets.world_label(eb, true)
		eb.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
		Widgets.label_dot(eb, Profile.sharpen_time(gk) > 0.0)
		lathe_labels.add_child(eb)
		lathe_btns.append([eb, "wheel"])
		return
	var head := Button.new()
	head.focus_mode = Control.FOCUS_NONE
	head.text = tr("LATHE %d / %d") % [Scrap.lathe.size(), Scrap.LATHE_SLOTS]
	Widgets.world_label(head, false)
	head.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
	lathe_labels.add_child(head)
	lathe_btns.append([head, "chuck"])
	for i in Scrap.lathe.size():
		var id := String(Scrap.lathe[i])
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.text = tr("%s · after the mission") % tr(String(Parts.get_part(id).get("name", id)))
		Widgets.world_label(b, id == pick)
		b.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
		b.pressed.connect(_pick_lathe_job.bind(id))
		lathe_labels.add_child(b)
		lathe_btns.append([b, i])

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
		if b.has_node("AlertDot"):
			Widgets.label_dot(b, b.get_node("AlertDot").visible)     # kropka na prawym górnym rogu po zmianie rozmiaru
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
	if i < 0 or not ui._arms_list().has(i):
		return
	ui._select(i)
	var oi: int = ui._options(w).find({"slot": String(Parts.get_part(id).get("slot", "")), "id": id})
	if oi >= 0:
		ui._pick_opt(oi)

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
	var nav = ui._nav_cap(pad)
	if ui._mode == "lathe":
		return _lathe_hint(pad)
	return _lab_hint(pad, nav)

## Taśma pracowni (LAB_CLARITY_PLAN.md P1, P11): [ENTER] tylko przy części, którą da się zbadać; geody tylko, gdy są.
func _lab_hint(pad: bool, _nav: String) -> String:
	var parts: Array = [StationKit.tape_entry("rows", tr("%s part") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad)))]
	if ui._action != null and ui._action.visible and not ui._action.disabled and ui._action.modulate.a > 0.5 and String(ui._action.get_meta("st", "")) == "ready":
		parts.append(StationKit.tape_entry("act", tr("%s order") % ui._cap("menu_accept", pad)))
	if ui._arms_list().size() > 1:
		parts.append(StationKit.tape_entry("tabs", tr("%s weapon") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad))))
	if Scrap.geodes > 0:
		parts.append(StationKit.tape_entry("extra", tr("%s crack a geode") % ui._cap("menu_details", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)
