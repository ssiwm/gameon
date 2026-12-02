extends RefCounted
## Stół konserwacji (ST-02): zalecenia, lista do zrobienia, karta jako druk na podkładce (SERVICE_WORK_PLAN.md E2).
## Wydzielone z workshop_ui.gd (STATION_CARDS_PLAN.md E1 — podział na widoki stanowisk). Stan panelu (kafle, etykiety, wybór) zostaje
## w workshop_ui.gd, tu jest budowa i wypełnianie; `ui` to panel. workshop_ui woła te funkcje przez funkcje o tych samych nazwach.

const Controller := preload("res://scripts/weapon_controller.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const CleanJob := preload("res://scripts/clean_job.gd")

const RED := preload("res://scripts/note_palette.gd").STATION_RED               ## czerwony ołówek: zalecenie i ostrzeżenia (pismo odręczne, duże)

var ui                                   ## panel stanowisk (workshop_ui.gd): stan, kafle, etykiety

func _init(panel: Control) -> void:
	ui = panel

## Zalecenie stołu konserwacji dla broni `w`: jedna rzecz do zrobienia teraz, od najpilniejszej (od 1.7.413 — panel podawał same liczby).
## {level, id, text, short}: level 2 — pilne (broń się zacina albo czyszczenie nie wyprowadzi jej ponad próg zacięć, lufa ≥ SERVICE_URGENT),
## 1 — warto (część od progu wymiany), 0 — drobiazg (brud), -1 — nic do roboty; `id` — wiersz SERVICE, na który trafia kursor. {} — broń biała.
func _service_advice(w: int) -> Dictionary:
	var base: RefCounted = Weapons.base_def(w)
	var key = String(base.key)
	if base.is_melee():
		return {}
	var cond = Profile.condition(key)
	var cap = Profile.clean_cap(key)
	var ct = Profile.clean_time(key)
	var bw = Profile.part_wear(key, "barrel")
	var spread = int(round(Controller.BARREL_SPREAD * pow(bw / 100.0, 2.0) * 100.0))
	var jams: bool = base.can_jam()
	var springs = jams and Profile.service_due(key, "springs")
	var barrel = jams and Profile.service_due(key, "barrel")
	if springs and cap < Controller.JAM_FROM:
		return {"level": 2, "id": "springs", "short": tr("replace springs"),
			"text": tr("Replace the springs: cleaning only reaches %d%% — below %d%% the gun jams.") % [int(cap), int(Controller.JAM_FROM)]}
	if jams and cond < Controller.JAM_FROM and ct > 0.0:
		return {"level": 2, "id": "clean", "short": tr("clean (%d%%)") % int(cond),
			"text": tr("Clean it (%d s): at %d%% the gun jams.") % [ceili(ct), int(cond)]}
	if barrel and bw >= Profile.SERVICE_URGENT:
		return {"level": 2, "id": "barrel", "short": tr("replace barrel"), "text": tr("Replace the barrel: shots spread %d%% wider.") % spread}
	if springs:
		return {"level": 1, "id": "springs", "short": tr("replace springs"), "text": tr("Replace the springs: cleaning only reaches %d%%.") % int(cap)}
	if barrel:
		return {"level": 1, "id": "barrel", "short": tr("replace barrel"), "text": tr("Replace the barrel: shots spread %d%% wider.") % spread}
	if ct > 0.0:
		return {"level": 0, "id": "clean", "short": tr("clean (%d%%)") % int(cond), "text": tr("Clean it when you can (%d s) — condition %d%%.") % [ceili(ct), int(cond)]}
	return {"level": -1, "id": "clean", "short": "", "text": tr("In good order — nothing to do.")}

## Lewa kolumna stołu konserwacji: co zrobić z całym ekwipunkiem — jedna linia na broń, która czegoś potrzebuje (pilne pierwsze).
func _refresh_service_todo() -> void:
	ui._svc_todo.visible = ui._mode == "service" and ui._page == 0
	ui._svc_note.visible = ui._svc_todo.visible
	if not ui._svc_todo.visible:
		return
	var rows: Array = []
	for i in ui._arms_list():
		var w = int(ui.LIST[int(i)])
		if not Scrap.is_unlocked(w):
			continue
		var adv = _service_advice(w)
		if not adv.is_empty() and int(adv["level"]) >= 0:
			rows.append([int(adv["level"]), "%s — %s" % [String(Weapons.base_def(w).name), String(adv["short"])]])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	var lines: Array[String] = [tr("To do:")]
	for r in rows:
		lines.append(("! " if int(r[0]) >= 2 else "· ") + String(r[1]))
	if rows.is_empty():
		lines.append(tr("All guns in good order."))
	ui._svc_todo.text = "\n".join(lines)

## Kolor zużycia części eksploatacyjnej: zwykły poniżej progu wymiany, cena od Profile.SERVICE_DUE, koszt (pilne) od SERVICE_URGENT.
func _wear_ink(wear: float) -> Color:
	return UiTheme.INK_COST if wear >= Profile.SERVICE_URGENT else (UiTheme.INK_PRICE if wear >= Profile.SERVICE_DUE else UiTheme.INK)

## Stół konserwacji: stan broni, zużycie lufy i sprężyn ze skutkami (rozrzut, granica czyszczenia), szansa zacięcia i czas czyszczenia.
## Kreska na paskach zużycia = próg, od którego część da się wymienić.
func _fill_service_panel(base: RefCounted, cur: RefCounted) -> void:
	var key = String(base.key)
	if base.is_melee():
		var edge = Profile.edge_of(key)
		ui._paper_bar(tr("Edge"), edge / 100.0, "%d%%" % int(edge), UiTheme.INK_GAIN if edge >= 95.0 else UiTheme.INK)
		return
	var adv = _service_advice(int(ui.LIST[ui._sel]))
	if not adv.is_empty():                                   # zalecenie odręcznie, od „warto” czerwonym ołówkiem
		var al := Widgets.Pen.hand(String(adv["text"]), 11, RED if int(adv["level"]) >= 1 else UiTheme.INK)
		al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		al.custom_minimum_size.x = ui.DETAIL_W
		ui._d_panel.add_child(al)
	var cond = Profile.condition(key)
	var cap = Profile.clean_cap(key)
	var bw = Profile.part_wear(key, "barrel")
	var spread = int(round(Controller.BARREL_SPREAD * pow(bw / 100.0, 2.0) * 100.0))
	var sw = Profile.part_wear(key, "springs")
	# trzy skale druku (ST-02): czyszczenie — stan, czerwony zakres zacięć poniżej JAM_FROM, ptaszek na limicie sprężyn,
	# przerywana kreska = dokąd dojdzie czyszczenie; lufa i sprężyny — zużycie z zakresem wymiany i pilnym, kreska = po wymianie
	var ops = ui._options(int(ui.LIST[ui._sel]))
	var cur_id = String(ops[ui._opt]["id"]) if ui._opt >= 0 and ui._opt < ops.size() else ""
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	ui._d_panel.add_child(row)
	ui._gauges.clear()
	var due = Profile.SERVICE_DUE / 100.0
	var urgent = Profile.SERVICE_URGENT / 100.0
	var ctime = Profile.clean_time(key)
	var worn := [[due, urgent, Color(UiTheme.INK_PRICE, 0.55)], [urgent, 1.0, RED]]
	var specs = [
		["clean", tr("CLEANING"), tr("%d s") % ceili(ctime) if ctime > 0.0 else "—", cond / 100.0, cap / 100.0 if cond < cap - 0.5 else -1.0, cap / 100.0 if cap < 99.5 else -1.0,
			[[0.0, Controller.JAM_FROM / 100.0, RED]]],
		["barrel", tr("BARREL"), tr("%d scrap") % int(Scrap.SERVICE_COST["barrel"]), bw / 100.0, 0.0 if Profile.service_due(key, "barrel") else -1.0, -1.0, worn],
		["springs", tr("SPRINGS"), tr("%d scrap") % int(Scrap.SERVICE_COST["springs"]), sw / 100.0, 0.0 if Profile.service_due(key, "springs") else -1.0, -1.0, worn],
	]
	for s in specs:
		var oi = ops.find({"slot": "service", "id": String(s[0])})
		if oi < 0 and String(s[0]) != "clean":               # broń energetyczna: bez lufy i sprężyn (WeaponDef.fault)
			continue
		var g = Widgets.PaperGauge.new()
		g.job = String(s[0])
		g.title.text = String(s[1])
		g.right.text = String(s[2])
		g.dial.value = float(s[3])
		g.dial.ghost = float(s[4])
		g.dial.mark = float(s[5])
		g.dial.zones = s[6]
		g.set_lit(cur_id == g.job)
		g.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and oi >= 0:
				ui._pick_opt(oi))
		row.add_child(g)
		ui._gauges[g.job] = g
	var wc = ui._local_wc()
	var jam: float = wc.jam_chance(cur) if wc != null else 0.0
	var grid = GridContainer.new()                           # wiersze formularza: wydrukowana nazwa, wpis odręczny
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 0)
	var was := "%d%%" % int(ui._svc_old[key]) if ui._svc_old.has(key) and int(ui._svc_old[key]) != int(cond) else ""
	grid.add_child(Widgets.FormRow.new(tr("Condition"), "%d%%" % int(cond), RED if cond < Controller.JAM_FROM else UiTheme.INK, was))
	grid.add_child(Widgets.FormRow.new(tr("Jam chance"), tr("none") if jam <= 0.0 else tr("1 in %d shots") % maxi(1, roundi(1.0 / jam)), RED if jam > 0.0 else UiTheme.INK))
	if base.can_jam():
		grid.add_child(Widgets.FormRow.new(tr("Barrel wear"), tr("%d%% · spread +%d%%") % [int(bw), spread], RED if bw >= Profile.SERVICE_URGENT else UiTheme.INK))
		grid.add_child(Widgets.FormRow.new(tr("Spring wear"), tr("%d%% · cleans to %d%%") % [int(sw), int(cap)], RED if sw >= Profile.SERVICE_URGENT else UiTheme.INK))
	ui._d_panel.add_child(grid)                              # czas czyszczenia stoi przy skali i na przycisku — nie trzeci raz tutaj

## Zakładki teczki nad kartką (E2): każda broń z listy stanowiska, klik albo W / S; kolejność jak w `_arms_list`.
func build_tabs(col: Control) -> void:
	ui._svc_tabs = HFlowContainer.new()
	ui._svc_tabs.add_theme_constant_override("h_separation", 2)
	ui._svc_tabs.add_theme_constant_override("v_separation", 0)
	ui._svc_tabs.visible = false
	col.add_child(ui._svc_tabs)
	for i in ui.LIST.size():
		var t := Widgets.FolderTab.new()
		t.weapon = int(ui.LIST[i])
		t.pressed.connect(ui._select.bind(i))
		ui._svc_tabs.add_child(t)

## Nagłówek druku na karcie (konserwacja i pracownia, E4).
func build_head(v: Control) -> void:
	ui._svc_head = Widgets.FormHead.new()
	ui._svc_head.visible = false
	v.add_child(ui._svc_head)

## Krój druku karty: formularz konserwacji i dziennik pracowni (E4) — nagłówek formularza, opisy maszynopisem. Pozostałe stanowiska bez zmian.
func _print_skin() -> void:
	var form: Array = {"service": ["WEAPON MAINTENANCE CARD", "ST-02 · 86/0102"], "lab": ["LABORATORY LOG", "ST-05 · 86/0105"]}.get(ui._mode, [])
	ui._svc_head.visible = not form.is_empty()
	if not form.is_empty():
		ui._svc_head.put(tr(String(form[0])), String(form[1]))
	for l: Label in [ui._d_tag, ui._d_text]:
		if not form.is_empty():
			l.add_theme_font_override("font", UiTheme.whisper_font())
		else:
			l.remove_theme_font_override("font")

## Zakładki: widoczne bronie stanowiska, wybrana, stan i czerwony róg przy pilnej; broń z karty leży na stole w świecie.
func sync_tabs() -> void:
	if ui._mode != "service":
		return
	var arms: Array = ui._arms_list()
	for i in ui._svc_tabs.get_child_count():
		var t := ui._svc_tabs.get_child(i) as Widgets.FolderTab
		t.visible = arms.has(i)
		if not t.visible:
			continue
		var key := String(Weapons.base_def(t.weapon).key)
		var adv := _service_advice(t.weapon)
		var name := String(Weapons.base_def(t.weapon).name)
		t.text = name if Profile.condition(key) >= 95.0 else "%s  %d%%" % [name, int(Profile.condition(key))]
		t.urgent = int(adv.get("level", -1)) >= 2
		t.set_lit(i == ui._sel)
	if ui._clean_w < 0 and not arms.is_empty():
		ui._set_act(CleanJob.gun_act(int(ui.LIST[ui._sel])))

## Stół konserwacji (ST-02, E2): formularz na podkładce — zakładki zamiast kafli, żółta kartka po prawej, bez podglądu 3D (broń leży na
## stole w świecie), czynność wybiera się skalą (strzałki w lewo / w prawo albo klik). Pozostałe stanowiska: karta jak dotąd.
func _service_skin(on: bool) -> void:
	_print_skin()
	if on:
		ui._legacy_stage.visible = false
	if ui._arms_paper.get_meta("service", false) == on:
		return
	ui._arms_paper.set_meta("service", on)
	ui._legacy_stage.visible = not on
	ui._svc_tabs.visible = on
	(ui._arms_left.get_child(0) as Control).visible = not on
	ui._arms_left.get_parent().move_child(ui._arms_left, 1 if on else 0)
	ui._arms_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL
	var st := ui._arms_paper.get_meta("stamp") as StationKit.Stamp      # pracownia ustawia `top` przy stemplu (bench_view.gd `_stamp`)
	st.top = 62.0 if on else 26.0
	st.font_size = 20 if on else 15
	ui._d_tiers.visible = not on

## Czyszczenie przy ławie (stan siedzi w profilu gracza, więc serwer nie bierze udziału): trwa Profile.clean_time, panel musi zostać
## otwarty, a gracz przy ławie — odejście, zmiana broni albo ponowne [E] przerywa i trzeba zacząć od nowa.
func _start_clean(w: int) -> void:
	ui._clean_w = w
	ui._clean_t = 0.0
	var melee := Weapons.def(w).is_melee()
	ui._clean_total = Profile.sharpen_time(String(Weapons.def(w).key)) if melee else Profile.clean_time(String(Weapons.def(w).key))
	if melee:                                                # broń palna: dźwięki rozbiórki gra stół w świecie (clean_table.gd, E1)
		ui._station_sound("reload_bolt", 1, -8.0, 0.85)
	else:
		_send_act()                                          # broń na stole w świecie rozkłada się w fazach — widzi drużyna
	ui._say((tr("Sharpening the %s…") if melee else tr("Stripping the %s…")) % String(Weapons.def(w).name), UiTheme.TEXT)
	ui._refresh()

## `station_act` czyszczenia: broń, czas, ile już minęło, brud przed i po — odbiorca liczy postęp własnym zegarem (clean_job.gd).
func _send_act() -> void:
	var k := String(Weapons.def(ui._clean_w).key)
	ui._set_act(CleanJob.act_string(ui._clean_w, ui._clean_total, ui._clean_t, 1.0 - Profile.condition(k) / 100.0, 1.0 - Profile.clean_cap(k) / 100.0))

func _stop_clean() -> void:
	ui._clean_w = -1
	ui._clean_t = 0.0
	ui._set_act("")

## Klatka czyszczenia (z `_process`; testy wołają ją ręcznie).
func tick_clean(delta: float) -> void:
	if ui._clean_w < 0:
		return
	ui._clean_t += delta
	var ck := String(Weapons.def(ui._clean_w).key)
	var melee := Weapons.def(ui._clean_w).is_melee()
	if ui._clean_t < ui._clean_total:
		var f: float = ui._clean_t / ui._clean_total
		ui._action.text = (tr("Sharpening…  %d%%  (again to stop)") if melee else tr(_clean_phase_text(f))) % int(100.0 * f)
		if String(ui._action.get_meta("st", "")) != "busy":
			ui._act_state(ui._action, "busy", 0)
			ui._dress_action(ui._action)
		if not melee:
			var c0 := Profile.condition(ck)
			if ui._gauges.has("clean") and is_instance_valid(ui._gauges["clean"]):            # skala czyszczenia: wskazówka idzie do limitu
				(ui._gauges["clean"] as Widgets.PaperGauge).dial.value = lerpf(c0, Profile.clean_cap(ck), f) / 100.0
		return
	var w = ui._clean_w
	_stop_clean()
	if melee:
		Profile.sharpen(ck)                                 # szlifierka (W6b)
		ui._stamp()
		ui._say(tr("%s sharpened — edge 100%%.") % String(Weapons.def(w).name), UiTheme.OK)
		ui._station_sound("reload_bolt", 1, -6.0, 1.3)
		ui._refresh()
		return
	ui._svc_old[ck] = int(Profile.condition(ck))
	Profile.clean(ck)
	ui._stamp("SERVICEABLE" if Profile.condition(ck) >= Controller.JAM_FROM else "")
	ui._say(tr("%s stripped and cleaned — condition %d%%.") % [String(Weapons.def(w).name), int(Profile.condition(ck))], UiTheme.OK)
	ui._refresh()                                           # sprawdzenie zamka i suchy strzał zagrał już stół (CleanJob.CLEAN_CHECK)

## Napis przycisku w fazie czyszczenia `f` (0..1, granice jak w clean_job.gd); do `tr()` z `%d` postępu.
static func _clean_phase_text(f: float) -> String:
	if f < CleanJob.CLEAN_STRIP:
		return "Stripping…  %d%%  (again to stop)"
	if f < CleanJob.CLEAN_SCRUB:
		return "Cleaning…  %d%%  (again to stop)"
	if f < CleanJob.CLEAN_OIL:
		return "Oiling…  %d%%  (again to stop)"
	return "Assembling…  %d%%  (again to stop)"

func _on_service_result(w: int, part: String, ok: bool, reason: String) -> void:
	if not ui._open:
		return
	match reason:
		"station":
			ui._say(tr("Approach the correct station in the hideout."), UiTheme.MUTED)
		"repeat":
			ui._say(tr("Please wait before repeating this action."), UiTheme.MUTED)
		"serviced":
			ui._say(tr("This part was already replaced during this visit."), UiTheme.MUTED)
		"early":
			ui._say(tr("Still serviceable — replace from %d%% wear.") % int(Profile.SERVICE_DUE), UiTheme.MUTED)
		"ok":
			ui._say((tr("New barrel in the %s.") if part == "barrel" else tr("New springs in the %s.")) % String(Weapons.def(w).name), UiTheme.OK)
			ui._station_sound("reload_bolt", 1, -6.0, 1.1)
		"poor":
			ui._drum.broke()
			ui._say(tr("Not enough scrap (%d needed).") % int(Scrap.SERVICE_COST.get(part, 0)), UiTheme.DANGER)
		_:
			ui._say("Cannot do that.", UiTheme.DANGER)
	ui._refresh()

## Taśma sterowania stołu konserwacji (workshop_ui.gd `_controls_hint` wybiera widok stanowiska).
func hint(pad: bool) -> String:
	return tr("%s gun   ·   %s instrument   ·   %s hold: clean / replace   ·   %s close   ·   or click") % [
		ui._cap("menu_up", pad) + " " + ui._cap("menu_down", pad), ui._cap("menu_left", pad) + " " + ui._cap("menu_right", pad), ui._cap("menu_accept", pad), ui._cap("menu_back", pad)]
