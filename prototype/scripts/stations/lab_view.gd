extends RefCounted
## Pracownia i tokarka (ST-05, ST-06): korek z łańcuchem, słoje, akta, wydruk; rysunek, zlecenie, rulony, szlifierka.
## Wydzielone z workshop_ui.gd (STATION_CARDS_PLAN.md E1 — podział na widoki stanowisk). Stan panelu (kafle, etykiety, wybór) zostaje
## w workshop_ui.gd, tu jest budowa i wypełnianie; `ui` to panel. workshop_ui woła te funkcje przez funkcje o tych samych nazwach.

const UiTheme := preload("res://scripts/ui_theme.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Parts := preload("res://scripts/parts.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const NotePaletteRef := preload("res://scripts/note_palette.gd")
const ServiceArt := preload("res://scripts/station_service_art.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const LabArt := preload("res://scripts/station_lab_art.gd")
const Actions := preload("res://scripts/actions.gd")
const StationShot := preload("res://scripts/station_shot.gd")

var ui                                   ## panel stanowisk (workshop_ui.gd): stan, kafle, etykiety
const LATHE_STATS := 3                   ## tokarka: tyle wierszy „teraz → po” na karcie zlecenia

## L3 (LATHE_CLARITY_PLAN.md): etykiety tokarki w świecie — „TOKARKA n / 2” nad uchwytem i nazwa części z terminem odbioru przy każdym wałku
## zlecenia (station_state3d.gd `lathe_anchors`). Nakładka pełnego ekranu jak etykiety konserwacji (K5) i zaopatrzenia (Z5).
var lathe_labels: Control
var lathe_btns: Array = []               ## [Button, klucz punktu: "chuck" albo indeks wałka]
var _lathe_sig := ""
var _lathe_lines: Array = []

func _init(panel: Control) -> void:
	ui = panel

## Pracownia i tokarka (ST-05, ST-06): prawa kolumna (słoje z próbkami i odczyt części / zlecenie na szpikulcu) i szlifierka pod kaflami.
func _build_lab_lathe(left: VBoxContainer, body: HBoxContainer) -> void:
	ui._arms_side = VBoxContainer.new()
	ui._arms_side.add_theme_constant_override("separation", 10)
	ui._arms_side.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ui._arms_side.visible = false
	body.add_child(ui._arms_side)
	var jp = PanelContainer.new()
	jp.add_theme_stylebox_override("panel", UiTheme.paper_box())      # rejestr próbek: kartka dziennika z ryciną słojów (E4)
	var jv = VBoxContainer.new()
	jv.add_theme_constant_override("separation", 3)
	jp.add_child(jv)
	ui._jars_cap = Widgets.Pen.typed("", 9)
	jv.add_child(ui._jars_cap)
	ui._jars = LabArt.Jars.new()
	ui._jars.paper = true
	ui._jars.custom_minimum_size.y = 116
	jv.add_child(ui._jars)
	ui._jars_rows = VBoxContainer.new()
	ui._jars_rows.add_theme_constant_override("separation", 0)
	jv.add_child(ui._jars_rows)
	ui._arms_side.add_child(jp)
	jp.set_meta("lab", true)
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
	ui._order = ServiceArt.Scrawl.new()                      # zlecenie odręczne nabite na szpikulec
	(ui._order as ServiceArt.Scrawl).stains = false
	ui._order.rotation_degrees = 1.5
	ui._order.custom_minimum_size.x = 150
	ui._order_box = VBoxContainer.new()
	ui._order_box.add_theme_constant_override("separation", 1)
	ui._order.add_child(ui._order_box)
	ui._order_stamp = StationKit.Stamp.new()
	ui._order.add_child(ui._order_stamp)
	var spike = LabArt.Spike.new()
	ui._arms_side.add_child(spike)
	spike.set_meta("lathe", true)
	ui._arms_side.add_child(ui._order)
	ui._order.set_meta("lathe", true)
	ui._grinder = PanelContainer.new()                       # szlifierka: ostrze broni białej, iskry tylko w trakcie
	ui._grinder.add_theme_stylebox_override("panel", UiTheme.panel_box())
	var gv = VBoxContainer.new()
	gv.add_theme_constant_override("separation", 3)
	ui._grinder.add_child(gv)
	gv.add_child(UiTheme.mono(UiTheme.label(tr("GRINDER"), 8, UiTheme.MUTED)))
	ui._grinder_text = UiTheme.label("", 9, UiTheme.TEXT)
	gv.add_child(ui._grinder_text)
	var track = ColorRect.new()
	track.color = Color("23221d")
	track.custom_minimum_size = Vector2(ui.COLS * ui.TILE_W - 30.0, 5)
	gv.add_child(track)
	ui._grinder_bar = ColorRect.new()
	ui._grinder_bar.color = UiTheme.BONE_DIM
	ui._grinder_bar.size = Vector2(0, 5)
	track.add_child(ui._grinder_bar)
	ui._sparks = LabArt.Sparks.new()
	gv.add_child(ui._sparks)
	ui._grinder.visible = false
	left.add_child(ui._grinder)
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

## Pracownia i tokarka: akta z zaczernieniami i korek (pracownia), rysunek, zlecenie, rulony schematów i szlifierka (tokarka), wydruk
## odczytu w prawej kolumnie. Wołane z `_refresh_detail` po wypełnieniu karty.
func _dress_lab_lathe(w: int, o: Dictionary) -> void:
	var lab = ui._mode == "lab"
	var lathe = ui._mode == "lathe"
	var base: RefCounted = Weapons.base_def(w)
	var key = String(base.key)
	var part = not o.is_empty() and String(o.get("slot", "")) != "service" and String(o.get("id", "")) != ""
	ui._arms_side.visible = lab                              # L2: tokarka bez kolumny (zlecenie na szpikulcu stało się kartą)
	ui._lab_board.visible = lab
	if lab:
		_fill_lab_board()
	for c in ui._arms_side.get_children():
		c.visible = lab and c.has_meta("lab")
	ui._cork.visible = lab and part
	ui._dossier_head.visible = lab
	ui._redacted.visible = lab
	ui._legacy_stage.visible = ui._mode not in ["service", "lathe"] and not (lab and part)
	ui._blueprint.visible = lathe and part
	ui._grinder.visible = false                            # L2: ostrzenie ma zakładkę SZLIFIERKA (pasek ostrza na karcie, kamera na tarczy)
	_lathe_layout(lathe)
	if not lab:
		if ui._d_stats.get_parent() != ui._arms_detail:
			ui._d_stats.reparent(ui._arms_detail)
		ui._arms_detail.move_child(ui._d_stats, ui._d_panel.get_index() + 1)
	if not (lab or lathe):
		return
	if lab:
		for c in ui._d_tiers.get_children():                 # spis części dziennika maszynopisem (E4)
			(c as Control).add_theme_font_override("font", UiTheme.whisper_font())
		ui._dossier_head.text = "ОБЪЕКТ 86  ·  ОТДЕЛ 3  ·  " + tr("FILE %s") % String(base.name)
		(ui._redacted as LabArt.Redacted).text = tr("Recovered from █ — do not point at █.")
		ui._redacted.queue_redraw()
		ui._jars_cap.text = tr("SAMPLE REGISTER")
		ui._clear_children(ui._jars_rows)
		ui._jars_rows.add_child(Widgets.FormRow.new(tr("In jars"), str(Scrap.samples)))
		if Scrap.samples_loot > 0:
			ui._jars_rows.add_child(Widgets.FormRow.new(tr("This mission"), "+%d" % Scrap.samples_loot))
		(ui._jars as LabArt.Jars).count = mini(Scrap.samples, 6)
		# odczyt części na wydruku: porównanie przenosi się z karty na wydruk (kolory wydruku)
		var body: VBoxContainer = ui._printout.get_meta("body")
		if ui._d_stats.get_parent() != body:
			ui._d_stats.reparent(body)
		ui._printout_head.text = "== " + tr("READOUT") + " · " + (tr(String(Parts.get_part(String(o["id"])).get("name", ""))).to_upper() if part else String(base.name)) + " =="
		ui._printout.visible = part and ui._d_stats.get_child_count() > 0
		_recolor_printout(ui._printout)
	if lathe:
		_dress_lathe(w, o, key, part)
		# L2: „teraz → po” to słupki (bench_view.gd `_lathe_bars`); bez podglądu (część już zamontowana) tabela — trzy pierwsze wiersze,
		# żeby karta zlecenia mieściła się bez przewijania; pełne porównanie zostaje na ławie
		if ui._d_stats.columns > 1:
			var cells: Array = ui._d_stats.get_children()
			for i in range(ui._d_stats.columns * LATHE_STATS, cells.size()):
				ui._d_stats.remove_child(cells[i])
				cells[i].free()

## Kolejność karty zlecenia tokarki (LATHE_CLARITY_PLAN.md L2): nazwa broni, wiersze części, rysunek wybranej, droga i zdanie, „teraz → po”,
## opis, przycisk; inne stanowiska — kolejność karty ławy (rysunek nad nazwą, wiersze części nad opisem).
func _lathe_layout(on: bool) -> void:
	var d: VBoxContainer = ui._arms_detail
	if ui._d_tiers.get_parent() != d:
		ui._d_tiers.reparent(d)
	if on:
		d.move_child(ui._d_tiers, ui._d_title.get_index() + 1)
		d.move_child(ui._blueprint, ui._d_tiers.get_index() + 1)
	else:
		d.move_child(ui._blueprint, ui._redacted.get_index() + 1)
		d.move_child(ui._d_tiers, ui._d_text.get_index())

## Tablica PROJEKTY (pracownia): miejsca badań (LAB_SLOTS) z badaną częścią albo wolne, schematy czekające na tokarkę i dla każdej
## kupionej broni specjalnej, ile części zostało do zbadania i za ile próbek — plan na kilka misji bez przeglądania każdej broni.
func _fill_lab_board() -> void:
	ui._lab_board_cap.text = tr("PROJECTS  ·  %d / %d") % [Scrap.research.size(), Scrap.LAB_SLOTS]
	ui._clear_children(ui._lab_board_rows)
	if Scrap.geodes > 0:                                   # geody z żyły (DIG_LOOT_PLAN.md K4): otwiera się je tutaj, jedna na raz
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
	for i in Scrap.LAB_SLOTS:
		var row: Label
		if i < Scrap.research.size():
			var id = String(Scrap.research[i])
			var pd = Parts.get_part(id)
			var wd = Weapons.base_def(Weapons.index_of(String(pd.get("weapon", ""))))
			row = Widgets.Pen.hand(tr("%d. %s (%s) — after the mission") % [i + 1, tr(String(pd.get("name", id))), String(wd.name)], 9, UiTheme.INK)
		else:
			row = Widgets.Pen.hand(tr("%d. free bench") % (i + 1), 9, UiTheme.INK_MUTED)
		_wrap(row)
		ui._lab_board_rows.add_child(row)
	var waiting: Array = []
	for id in Scrap.schematics:
		if not Scrap.lathe.has(id):
			waiting.append(tr(String(Parts.get_part(String(id)).get("name", id))))
	if not waiting.is_empty():
		var sl = Widgets.Pen.hand(tr("Schematics for the lathe: %s") % ", ".join(waiting), 9, UiTheme.INK)
		_wrap(sl)
		ui._lab_board_rows.add_child(sl)
	var any = false
	for k in Scrap.LAB_WEAPONS:
		var w = Weapons.index_of(String(k))
		if w < 0 or not Scrap.is_unlocked(w):
			continue
		any = true
		var left_n = 0
		var need = 0
		for p in Parts.of(String(k)):
			var id = String(p["id"])
			if Scrap.has_part(id) or Scrap.schematics.has(id) or Scrap.research.has(id) or Scrap.lathe.has(id) or Scrap.found.has(id):
				continue
			left_n += 1
			need += Scrap.research_cost(id).x
		var name = String(Weapons.base_def(w).name)
		var wl: Label
		if left_n == 0:
			wl = Widgets.Pen.hand(tr("%s: everything researched") % name, 9, UiTheme.INK_MUTED)
		else:
			wl = Widgets.Pen.hand(tr_n("%s: %d part to research · %s", "%s: %d parts to research · %s", left_n) % [name, left_n, ui._samples_text(need)], 9,
				UiTheme.INK if Scrap.samples >= need else UiTheme.INK_MUTED)
		_wrap(wl)
		ui._lab_board_rows.add_child(wl)
	if not any:
		var nl = Widgets.Pen.hand(tr("Buy a special weapon at the workshop bench first — the lab researches only its parts."), 9, UiTheme.INK_MUTED)
		_wrap(nl)
		ui._lab_board_rows.add_child(nl)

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
	bp.has_schematic = Scrap.schematics.has(id) or Scrap.lathe.has(id) or Scrap.has_part(id)
	bp.queue_redraw()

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
	var note = ""
	if Scrap.has_part(id):
		step = 5 if Profile.fitted(key, slot) == id else 4
		note = tr("Fitted to your gun.") if step == 5 else tr("Part made — fit it at the workshop bench.")
	elif Scrap.lathe.has(id):
		step = 3
		busy = true
		note = tr("On the lathe — ready after a successful mission.")
	elif Scrap.schematics.has(id):
		step = 3
		note = tr("Schematic ready — make the part on the lathe.")
	elif Scrap.research.has(id):
		step = 1
		busy = true
		note = tr("Being researched — ready after a successful mission.")
	elif Scrap.samples >= rc.x:
		step = 1
		note = tr("You have %s — enough to research it at the lab.") % ui._samples_text(Scrap.samples)
	else:
		note = tr("Research needs %s, you have %d. Elites, bosses and side goals drop samples.") % [ui._samples_text(rc.x), Scrap.samples]
	if ui._mode == "lab":                                     # tablica korkowa (ST-05): kartki kroków na pinezkach, czerwona nić
		var subs = [tr("%d in jars") % Scrap.samples, tr("here"), tr("printout"), "ST-06", tr("fitting")]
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
			ui._say(tr("%s: research started — ready after the next mission.") % nm, UiTheme.OK)
			ui._success_fx()
			(ui._jars as LabArt.Jars).hear(1.0 if randf() < 0.5 else -1.0)  # D2a: próbki „słyszą” pracę pracowni
		"samples":
			ui._say(tr("Not enough samples (%d needed) — elites and bosses drop them.") % cost.x, UiTheme.DANGER)
		"poor":
			ui._drum.broke()
			ui._say(tr("Not enough scrap (%d needed).") % cost.y, UiTheme.DANGER)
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

## Geoda otwarta (Scrap.geode_opened, u każdego peera): otwierający widzi wynik na karcie, reszta tylko odświeża tablicę.
func _on_geode_opened(res: Dictionary) -> void:
	if not ui._open:
		return
	if int(res.get("by", -1)) == NoiseMgr.local_id():
		match String(res.get("reason", "")):
			"ok":
				ui._say(tr("Geode cracked open") + " — " + Scrap.geode_text(res), UiTheme.OK)
				ui._success_fx()
				(ui._jars as LabArt.Jars).hear(1.0 if randf() < 0.5 else -1.0)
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
	if ui._grind:
		return ""
	var ops: Array = ui._options(int(ui.LIST[ui._sel]))
	return String(ops[ui._opt].get("id", "")) if ui._opt >= 0 and ui._opt < ops.size() else ""

## L3: etykiety nad tokarką (co klatkę z workshop_ui.gd, jak `sync_labels` konserwacji): tylko zakładka TOKARKA, karta na miejscu.
func sync_lathe_labels() -> void:
	if lathe_labels == null:
		return
	var st = ui._station.get_meta("state3d") if ui._open and ui._mode == "lathe" and ui._station != null and is_instance_valid(ui._station) \
		and ui._station.has_meta("state3d") else null
	var anchors: Dictionary = st.lathe_anchors() if st != null else {}
	lathe_labels.visible = not anchors.is_empty() and ui._slide <= 0.0 and ui._card.modulate.a > 0.98 and ui.size.y > 0.0
	if not lathe_labels.visible:
		return
	var gw: int = int(ui.LIST[ui._sel]) if ui._grind else -1
	var gk := String(Weapons.def(gw).key) if gw >= 0 else ""
	var sig := "%d|%s|%s|%s|%d" % [Scrap.lathe.size(), ",".join(Scrap.lathe), _lathe_pick(), gk, int(Profile.edge_of(gk)) if gk != "" else -1]
	if sig != _lathe_sig:
		_lathe_sig = sig
		for e in lathe_btns:
			(e[0] as Node).queue_free()
		lathe_btns.clear()
		_lathe_build(gk)
	_lathe_place(anchors)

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
		parts.append(tr("%s part") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad)))
	var act_ok: bool = ui._action != null and ui._action.visible and not ui._action.disabled and ui._action.modulate.a > 0.5 \
		and String(ui._action.get_meta("st", "")) in ["ready", "busy"]
	if act_ok:
		parts.append((tr("%s hold: sharpen") if ui._grind else tr("%s machine")) % ui._cap("menu_accept", pad))
	parts.append(tr("%s weapon") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad)))
	if ui._page_btns[0].visible:
		parts.append((tr("%s lathe") if ui._grind else tr("%s grinder")) % ui._cap("menu_tab", pad))
	parts.append(tr("%s close") % ui._cap("menu_back", pad))
	return " · ".join(parts)

## Taśma sterowania pracowni i tokarki (workshop_ui.gd `_controls_hint` wybiera widok stanowiska).
func hint(pad: bool) -> String:
	var nav = ui._nav_cap(pad)
	if ui._mode == "lathe":
		return _lathe_hint(pad)
	return tr("%s select   ·   %s / %s part   ·   %s research   ·   %s close   ·   or click") % [
		nav, ui._cap("menu_slot_1", pad), ui._cap("menu_slot_2", pad), ui._cap("menu_accept", pad), ui._cap("menu_back", pad)]
