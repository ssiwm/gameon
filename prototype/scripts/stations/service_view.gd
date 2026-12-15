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
const CleanTable := preload("res://scripts/clean_table.gd")
const GunStage := preload("res://scripts/gun_stage.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Parts := preload("res://scripts/parts.gd")
const Char3D := preload("res://scripts/char3d.gd")

const RED := preload("res://scripts/note_palette.gd").STATION_RED               ## czerwony ołówek: zalecenie i ostrzeżenia (pismo odręczne, duże)

var ui                                   ## panel stanowisk (workshop_ui.gd): stan, kafle, etykiety

## K5 (SERVICE_CLARITY_PLAN.md): etykiety czynności nad bronią na płótnie — nakładka pełnego ekranu (bez skali karty), jak etykiety gniazd ławy.
## Miejsce na długości broni (0 — kolba, 1 — wylot): sprężyny w komorze zamkowej, czyszczenie przy zamku / komorze, lufa przy wylocie.
## Zapas, gdy model nie ma podzespołu danego rodzaju.
const LABEL_ALONG := {"springs": 0.42, "clean": 0.56, "barrel": 0.84, "sharpen": 0.72}
## Podzespoły modelu (`clean_job.gd` `comp_kind`), na które wskazuje etykieta; sprężyny — korpus (komora zamkowa, siatki spoza podzespołów).
const LABEL_KINDS := {"clean": ["bolt", "action", "pump"], "barrel": ["barrel", "front"], "springs": []}
var _anchor_cache := {}                  ## "klucz|montaż" → {"body": AABB, "pts": {id: Vector3}} w układzie modelu broni
var labels: Control                      ## nakładka etykiet (dziecko panelu)
var label_btns := {}                     ## id czynności → Button
var _label_sig := ""
var _label_lines: Array = []             ## [[punkt na broni, dół etykiety]]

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

## Kolor zużycia części eksploatacyjnej: zwykły poniżej progu wymiany, cena od Profile.SERVICE_DUE, koszt (pilne) od SERVICE_URGENT.
func _wear_ink(wear: float) -> Color:
	return UiTheme.INK_COST if wear >= Profile.SERVICE_URGENT else (UiTheme.INK_PRICE if wear >= Profile.SERVICE_DUE else UiTheme.INK)

## Szansa zacięcia (broń palna) albo awarii (eksperymentalna) na strzał przy stanie `c` — ta sama krzywa co `weapon_controller.gd`.
static func _odds(c: float) -> float:
	return clampf((Controller.JAM_FROM - c) / Controller.JAM_SPAN, 0.0, 1.75) / Controller.JAM_ODDS * Settings.reliability_mult()

func _odds_text(j: float) -> String:
	return tr("none") if j <= 0.0 else tr("1 in %d shots") % maxi(1, roundi(1.0 / j))

## „35%” albo „35% → 92%”.
static func _now_after(now: float, after: float) -> String:
	return "%d%%" % int(now) if after < 0.0 or int(after) == int(now) else "%d%% → %d%%" % [int(now), int(after)]

## Stół konserwacji (SERVICE_CLARITY_PLAN.md K3): wiersz nazwy ze stanem (K2), zalecenie odręcznie i wiersze czynności „teraz → po” —
## czyszczenie (stan; czerwone poniżej progu zacięć, kreska = limit sprężyn), lufa i sprężyny (sprawność = 100 − zużycie; czerwone od
## SERVICE_URGENT, kreska = próg wymiany). Pod paskiem skutek w języku gry i czynność: czas, cena albo próg, od którego wymiana działa.
func _fill_service_panel(base: RefCounted, cur: RefCounted) -> void:
	var key = String(base.key)
	var cond = Profile.condition(key)
	if ui._mode == "service":
		_name_row(base, cond)
	ui._jobs.clear()
	var ops = ui._options(int(ui.LIST[ui._sel]))
	var cur_id = String(ops[ui._opt]["id"]) if ui._opt >= 0 and ui._opt < ops.size() else ""
	if base.is_melee():                                      # broń biała: jeden wiersz OSTRZE (szlifierka przy tokarce)
		var edge = Profile.edge_of(key)
		var stime = Profile.sharpen_time(key)
		var r := _job("sharpen", tr("EDGE"), edge / 100.0, 1.0 if stime > 0.0 else -1.0, [], -1.0, cur_id, ops)
		r.value.text = _now_after(edge, 100.0 if stime > 0.0 else -1.0)
		var dmg := int(round(Profile.edge_mult(edge) * 100.0))
		r.effect.text = tr("damage %d%%") % dmg + (" → 100%" if dmg < 100 else "")
		if stime <= 0.0:
			_quiet(r.action, tr("sharp"))
		elif ui._mode == "lathe":
			r.action.text = tr("%d s · no scrap") % ceili(stime)
		else:
			_quiet(r.action, tr("at the lathe grinder"))
		return
	var adv = _service_advice(int(ui.LIST[ui._sel]))
	if not adv.is_empty():                                   # zalecenie odręcznie, od „warto” czerwonym ołówkiem
		# K2: przy sprawnej broni bez wpisu (mówi to pieczątka „SPRAWNA”); pusta linia trzyma miejsce — karta nie skacze
		var idle := int(adv["level"]) < 0
		var al := Widgets.Pen.hand(" " if idle else String(adv["text"]), 11, RED if int(adv["level"]) >= 1 else UiTheme.INK)
		al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		# wysokość odbitej pieczątki „SPRAWNA” (stoi w tej linii), ale co najmniej dwa wiersze zalecenia: przy minimum tekstu kart
		# (STATION_UX_PLAN.md S0) węższa kolumna zawija je na dwa i karta brudnej broni była wyższa od czystej
		var lh := al.get_theme_font("font").get_height(al.get_theme_font_size("font_size")) + float(al.get_theme_constant("line_spacing"))
		al.custom_minimum_size = Vector2(ui.DETAIL_W, maxf(34.0, ceilf(lh * 2.0)))
		al.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		al.set_meta("advice", true)
		ui._d_panel.add_child(al)
	var cap = Profile.clean_cap(key)
	var ct = Profile.clean_time(key)
	var bw = Profile.part_wear(key, "barrel")
	var sw = Profile.part_wear(key, "springs")
	var due_h = 1.0 - Profile.SERVICE_DUE / 100.0             # kreska progu wymiany na pasku sprawności (60%)
	var urgent = [[0.0, 1.0 - Profile.SERVICE_URGENT / 100.0, RED]]
	# czyszczenie: stan teraz → po (limit sprężyn), skutek — zacięcia (broń eksperymentalna: awarie)
	var after_c = cap if ct > 0.0 and cond < cap - 0.5 else -1.0
	var jams: bool = base.can_jam()
	var rc := _job("clean", tr("CLEANING"), cond / 100.0, after_c / 100.0 if after_c >= 0.0 else -1.0,
		[[0.0, Controller.JAM_FROM / 100.0, RED]], cap / 100.0 if cap < 99.5 else -1.0, cur_id, ops)
	rc.value.text = _now_after(cond, after_c)
	var j0 := _odds(cond)
	var j1 := _odds(after_c) if after_c >= 0.0 else j0
	rc.effect.text = (tr("jams %s") if jams else tr("faults %s")) % (_odds_text(j0) + (" → " + _odds_text(j1) if j1 != j0 else ""))
	if j0 > 0.0:
		rc.effect.add_theme_color_override("font_color", RED)
	if ct > 0.0:
		rc.action.text = tr("%d s · no scrap") % ceili(ct)
	else:
		_quiet(rc.action, tr("clean"))
	if not jams:                                              # broń energetyczna: bez lufy i sprężyn (WeaponDef.fault)
		return
	for part in ["barrel", "springs"]:
		var wear: float = bw if part == "barrel" else sw
		var due := Profile.service_due(key, part)
		var r := _job(part, tr("BARREL") if part == "barrel" else tr("SPRINGS"), 1.0 - wear / 100.0, 1.0 if due else -1.0, urgent, due_h, cur_id, ops)
		r.value.text = _now_after(100.0 - wear, 100.0 if due else -1.0)
		if part == "barrel":
			var spread := int(round(Controller.BARREL_SPREAD * pow(wear / 100.0, 2.0) * 100.0))
			r.effect.text = tr("spread +%d%%") % spread + (" → +0%" if due and spread > 0 else "")
		else:
			r.effect.text = tr("cleans to %d%%") % int(cap) + (" → 100%" if due and cap < 99.5 else "")
		if wear >= Profile.SERVICE_URGENT:
			r.effect.add_theme_color_override("font_color", RED)
		if due:
			var cost := int(Scrap.SERVICE_COST[part])
			r.action.text = tr("%d scrap") % cost
			if Scrap.enabled() and Scrap.bank < cost:
				r.action.add_theme_color_override("font_color", UiTheme.INK_COST)
		else:
			_quiet(r.action, tr("replace below %d%%") % int(round(due_h * 100.0)))   # K5: bez prób, które serwer odrzuci jako „early”

## Czynność, której teraz nie ma po co robić (czysta, ostra, część przed progiem): szary druk.
func _quiet(l: Label, text: String) -> void:
	l.text = text
	l.add_theme_color_override("font_color", UiTheme.INK_MUTED)

## Wiersz czynności `id` na karcie: pasek „teraz → po”, wybrany obwiedziony, klik wybiera (`_pick_opt`).
func _job(id: String, title: String, now: float, after: float, zones: Array, mark: float, cur_id: String, ops: Array) -> Widgets.JobRow:
	var r := Widgets.JobRow.new()
	r.job = id
	r.title.text = title
	r.bar.value = now
	r.bar.after = after
	r.bar.zones = zones
	r.bar.mark = mark
	r.bar.col = RED if (id == "clean" and now * 100.0 < Controller.JAM_FROM) else UiTheme.INK
	r.set_lit(cur_id == id)
	var oi: int = ops.find({"slot": "service", "id": id})
	r.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and oi >= 0:
			ui._pick_opt(oi))
	ui._d_panel.add_child(r)
	ui._jobs[id] = r
	return r

## K2 (SERVICE_CLARITY_PLAN.md): nazwa broni i jej stan w jednym wierszu — stan pada na karcie raz (czerwonym poniżej progu zacięć,
## po czyszczeniu z przekreślonym starym wpisem). Zastępuje tytuł karty i wiersz meta ławy; broń biała — sama nazwa (ostrze ma pasek).
func _name_row(base: RefCounted, cond: float) -> void:
	ui._d_title.visible = false
	var key := String(base.key)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := UiTheme.heading(String(base.name), 16, UiTheme.INK)
	nm.add_theme_constant_override("outline_size", 0)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(nm)
	row.set_meta("name", nm)
	if not base.is_melee():
		var was := "%d%%" % int(ui._svc_old[key]) if ui._svc_old.has(key) and int(ui._svc_old[key]) != int(cond) else ""
		var fr := Widgets.FormRow.new(tr("Condition"), "%d%%" % int(cond), RED if cond < Controller.JAM_FROM else UiTheme.INK, was)
		fr.size_flags_horizontal = Control.SIZE_SHRINK_END
		fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(fr)
		row.set_meta("cond", fr)
	ui._d_panel.add_child(row)

## K2: sprawna broń (nic do zrobienia) — sama pieczątka „SPRAWNA”, stała, i bez przycisku (miejsce zostaje, karta nie skacze).
## Gdy jest co robić, stała pieczątka schodzi (odbita na chwilę po czyszczeniu gaśnie sama).
func present(w: int) -> void:
	var st := ui._arms_paper.get_meta("stamp") as StationKit.Stamp
	var idle: bool = ui._mode == "service" and ui._clean_w < 0 and Scrap.is_unlocked(w) and int(_service_advice(w).get("level", 0)) == -1
	if idle:
		ui._v_bench._place_stamp(st)
		st.hold(tr("SERVICEABLE"))
		ui._action.modulate.a = 0.0
	elif st.held:
		st.hold("")
	if ui._mode in ["lathe", "lab"]:
		_present_lathe(w)
		return
	if ui._mode != "service" or idle or not Scrap.is_unlocked(w):
		return
	# K3: wybrany wiersz, którego nie ma po co robić (czysta, część przed progiem, broń biała — szlifierka przy tokarce), nie ma przycisku —
	# mówi to szary druk wiersza; przy braku złomu na wymianę przycisk ma pasek postępu złomu jak na ławie (C3)
	var ops: Array = ui._options(w)
	var o: Dictionary = ops[ui._opt] if ui._opt >= 0 and ui._opt < ops.size() else {}
	var id := String(o.get("id", ""))
	var key := String(Weapons.def(w).key)
	if o.is_empty() or (id in Profile.WEAR_PARTS and not Profile.service_due(key, id)) or (id == "clean" and Profile.clean_time(key) <= 0.0 and ui._clean_w != w):
		ui._action.modulate.a = 0.0
	elif id in Profile.WEAR_PARTS and Scrap.enabled() and Scrap.bank < int(Scrap.SERVICE_COST[id]):
		ui._v_bench._scrap_progress(ui._action, float(Scrap.bank) / float(maxi(1, int(Scrap.SERVICE_COST[id]))))

## Tokarka (LATHE_CLARITY_PLAN.md L2): część na tokarce — stała pieczątka PRZYJĘTO w wierszu nazwy broni; przycisk tylko przy czynności,
## którą da się wykonać (zlecenie, ostrzenie, zajęta tokarka) — dlaczego nie da się, mówi wiersz części; brak złomu — pasek jak na ławie (C3).
## Pracownia (LAB_CLARITY_PLAN.md P1) tak samo — stała pieczątka ZBADANO przy części ze schematem, na tokarce albo wykonanej.
func _present_lathe(w: int) -> void:
	var st := ui._arms_paper.get_meta("stamp") as StationKit.Stamp
	var ops: Array = ui._options(w)
	var o: Dictionary = ops[ui._opt] if ui._opt >= 0 and ui._opt < ops.size() else {}
	var id := String(o.get("id", ""))
	var lab: bool = ui._mode == "lab"
	var done := Scrap.lathe.has(id) if not lab else (Scrap.schematics.has(id) or Scrap.lathe.has(id) or Scrap.has_part(id))
	var word := tr("RESEARCHED") if lab else tr("ACCEPTED")
	if id != "" and String(o.get("slot", "")) != "service" and done and Scrap.is_unlocked(w):
		ui._v_bench._place_stamp(st)
		if not st.held or st.text != word:
			st.hold(word)
	elif st.held:
		st.hold("")
	var state := String(ui._action.get_meta("st", ""))
	if o.is_empty() or state == "wait":
		ui._action.modulate.a = 0.0
	elif state == "ready" and Scrap.enabled() and Scrap.bank < int(ui._action.get_meta("price", 0)):
		ui._v_bench._scrap_progress(ui._action, float(Scrap.bank) / float(maxi(1, int(ui._action.get_meta("price", 0)))))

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
	# K2: karta konserwacji bez numeru ewidencyjnego — stoi na tabliczce stanowiska
	# L2: karta zlecenia tokarki — w rogu zajęte pozycje tokarki; szlifierka — karta ostrzenia
	var lathe_n := tr("Lathe %d / %d") % [Scrap.lathe.size(), Scrap.LATHE_SLOTS]
	# LAB_CLARITY_PLAN.md D3: dziennik pracowni — w rogu próbki (jedyne miejsce w karcie poza kosztem) i zajęte stanowiska badań
	var lab_n := tr("Samples %d · lab %d / %d") % [Scrap.samples, Scrap.research.size(), Scrap.LAB_SLOTS]
	var form: Array = {"service": ["WEAPON MAINTENANCE CARD", ""], "lab": ["LABORATORY LOG", lab_n],
		"lathe": ["SHARPENING CARD", ""] if ui._grind else ["WORK ORDER CARD", lathe_n]}.get(ui._mode, [])
	ui._svc_head.visible = not form.is_empty()
	ui._d_title.custom_minimum_size.y = 32.0 if ui._mode in ["lab", "lathe"] else 0.0      # miejsce na pieczątkę „ZBADANO” / „PRZYJĘTO” obok nazwy
	ui._d_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if not form.is_empty():
		ui._svc_head.put(tr(String(form[0])), String(form[1]))
	for l: Label in [ui._d_tag, ui._d_text]:
		if not form.is_empty():
			l.add_theme_font_override("font", UiTheme.whisper_font())
		else:
			l.remove_theme_font_override("font")

## Zakładki: widoczne bronie stanowiska, wybrana, stan i czerwony róg przy pilnej; broń z karty leży na stole w świecie.
func sync_tabs() -> void:
	if ui._mode not in ["service", "lathe", "lab"]:
		return
	var arms: Array = ui._arms_list()
	for i in ui._svc_tabs.get_child_count():
		var t := ui._svc_tabs.get_child(i) as Widgets.FolderTab
		t.visible = arms.has(i)
		if not t.visible:
			continue
		t.text = String(Weapons.base_def(t.weapon).name)     # K2: stan stoi w wierszu nazwy na karcie; zakładka — sama nazwa i czerwony róg
		# tokarka (L2): czerwony róg przy broni ze schematem czekającym na tokarkę; szlifierka — przy tępym ostrzu
		t.urgent = _lathe_urgent(t.weapon) if ui._mode in ["lathe", "lab"] else int(_service_advice(t.weapon).get("level", -1)) >= 2
		t.set_lit(i == ui._sel)
	if ui._mode != "service":
		return
	if ui._clean_w < 0 and not arms.is_empty():
		ui._set_act(CleanJob.gun_act(int(ui.LIST[ui._sel])))

## Zakładka tokarki z czerwonym rogiem: szlifierka — ostrze do naostrzenia; tokarka — schemat części tej broni czeka na zlecenie.
## Pracownia (LAB_CLARITY_PLAN.md P1): część, którą da się zbadać teraz (próbek dość, wolne stanowisko).
func _lathe_urgent(w: int) -> bool:
	var key := String(Weapons.def(w).key)
	if ui._mode == "lab":
		if Scrap.research.size() >= Scrap.LAB_SLOTS:
			return false
		for p in Parts.of(key):
			var pid := String(p["id"])
			if not (Scrap.has_part(pid) or Scrap.schematics.has(pid) or Scrap.research.has(pid) or Scrap.lathe.has(pid) or Scrap.found.has(pid)) 					and Scrap.samples >= Scrap.research_cost(pid).x:
				return true
		return false
	if ui._grind:
		return Profile.sharpen_time(key) > 0.0
	for p in Parts.of(key):
		var id := String(p["id"])
		if Scrap.schematics.has(id) and not Scrap.lathe.has(id) and not Scrap.has_part(id):
			return true
	return false

## Stół konserwacji (ST-02, E2): formularz na podkładce — zakładki zamiast kafli, bez podglądu 3D (broń leży na stole w świecie), czynność
## wybiera się wierszem (strzałki w lewo / w prawo albo klik). Od K1 (SERVICE_CLARITY_PLAN.md) bez żółtej kartki „do zrobienia” — nie mieści się
## obok kartki w stałej szerokości karty, a zakładki z czerwonym rogiem mówią, które bronie czekają. Pozostałe stanowiska: karta jak dotąd.
func _service_skin(on: bool) -> void:
	_print_skin()
	if on:
		ui._legacy_stage.visible = false
	ui._d_tag.visible = not on                               # K2: bez wiersza meta ławy (części, zabójstwa, wprawa, nabój)
	ui._d_title.visible = true                               # konserwacja chowa go w `_name_row`
	ui._d_tiers.visible = not on or ui._mode == "lab" or (ui._mode == "lathe" and not ui._grind)     # L2: tokarka i pracownia — wiersze części; szlifierka — pasek ostrza
	if ui._arms_paper.get_meta("service", false) == on:
		return
	ui._arms_paper.set_meta("service", on)
	# K1: karta konserwacji ma szerokość karty ARMS (`BENCH_CARD_W`) — treść bez kafli broni nie trzyma szerokości siatki kafli
	(ui._arms_body.get_parent() as Control).custom_minimum_size.x = 0.0 if on else ui.TILE_W * ui.COLS + ui.DETAIL_W + 50.0
	ui._legacy_stage.visible = not on
	ui._svc_tabs.visible = on
	ui._arms_left.visible = not on                          # kafle broni i kolumna pracowni / tokarki — konserwacja ma zakładki
	ui._arms_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL if on else Control.SIZE_FILL

## Czyszczenie przy ławie (stan siedzi w profilu gracza, więc serwer nie bierze udziału): trwa Profile.clean_time, panel musi zostać
## otwarty, a gracz przy ławie — odejście, zmiana broni albo ponowne [E] przerywa i trzeba zacząć od nowa.
func _start_clean(w: int) -> void:
	ui._clean_w = w
	ui._clean_t = 0.0
	var melee := Weapons.def(w).is_melee()
	ui._clean_total = Profile.sharpen_time(String(Weapons.def(w).key)) if melee else Profile.clean_time(String(Weapons.def(w).key))
	_send_act()                                              # broń na stole rozkłada się w fazach, ostrze trafia na tarczę (L4) — widzi i słyszy drużyna
	# szlifierka: rozruch, pętla i wybieg gra stan stanowiska w świecie (station_state3d.gd `_tick_grind`), broń palna — stół (clean_table.gd, E1)
	ui._say((tr("Sharpening the %s…") if melee else tr("Stripping the %s…")) % tr(String(Weapons.def(w).name)), UiTheme.TEXT)
	ui._refresh()

## `station_act` czyszczenia: broń, czas, ile już minęło, brud przed i po — odbiorca liczy postęp własnym zegarem (clean_job.gd).
func _send_act() -> void:
	if Weapons.def(ui._clean_w).is_melee():
		ui._set_act("grind|%d" % ui._clean_w)                # LATHE_CLARITY_PLAN.md L4: ostrze przy tarczy szlifierki (station_state3d.gd `_build_grind`)
		return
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
			if ui._jobs.has("clean") and is_instance_valid(ui._jobs["clean"]):                # pasek czyszczenia jedzie do limitu
				var rc := ui._jobs["clean"] as Widgets.JobRow
				var now := lerpf(c0, Profile.clean_cap(ck), f)
				rc.bar.value = now / 100.0
				rc.value.text = _now_after(now, Profile.clean_cap(ck))
		return
	var w = ui._clean_w
	_stop_clean()
	if melee:
		Profile.sharpen(ck)                                 # szlifierka (W6b)
		ui._stamp()
		ui._say(tr("%s sharpened — edge 100%%.") % tr(String(Weapons.def(w).name)), UiTheme.OK)
		ui._station_sound("reload_bolt", 1, -6.0, 1.3)
		ui._refresh()
		return
	ui._svc_old[ck] = int(Profile.condition(ck))
	Profile.clean(ck)
	ui._stamp("SERVICEABLE" if Profile.condition(ck) >= Controller.JAM_FROM else "")
	ui._say(tr("%s stripped and cleaned — condition %d%%.") % [tr(String(Weapons.def(w).name)), int(Profile.condition(ck))], UiTheme.OK)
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
			ui._say((tr("New barrel in the %s.") if part == "barrel" else tr("New springs in the %s.")) % tr(String(Weapons.def(w).name)), UiTheme.OK)
			ui._station_sound("reload_bolt", 1, -6.0, 1.1)
		"poor":
			ui._drum.broke()
			ui._say(tr("Not enough scrap (%d needed).") % int(Scrap.SERVICE_COST.get(part, 0)), UiTheme.DANGER)
		_:
			ui._say("Cannot do that.", UiTheme.DANGER)
	ui._refresh()

## K5: nakładka etykiet czynności nad bronią na płótnie (budowana raz, z panelem).
func build_labels() -> void:
	labels = Control.new()
	labels.name = "ServiceLabels"
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	labels.visible = false
	labels.draw.connect(func() -> void:
		for l: Array in _label_lines:
			Widgets.draw_label_line(labels, l[0], l[1]))             # Z5: wspólny szablon etykiet w świecie
	ui.add_child(labels)

func hide_labels() -> void:
	if labels != null:
		labels.visible = false

## Punkty czynności na modelu broni `w` z jej montażem (jak leży na stole: `clean_table.gd` — bez magazynka w podstawie): środek
## podzespołu z LABEL_KINDS, sprężyny — środek korpusu; bez podzespołu — punkt na długości podstawy (LABEL_ALONG). Liczone raz na montaż.
func _model_points(w: int) -> Dictionary:
	var key := String(Weapons.def(w).key)
	var ids: Array = Parts.decode(key, Profile.fit_code(w))
	var ck := "%s|%s" % [key, str(ids)]
	if _anchor_cache.has(ck):
		return _anchor_cache[ck]
	var out := {}
	if ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % key):
		var gun := GunModel.build(key, ids, Char3D.gun_info(key)["muzzle"])
		var kinds := {}
		var frame := AABB()
		var body := AABB()
		var has_frame := false
		var has_body := false
		var in_comp := {}
		for e in CleanJob.strip_order(gun, ids):
			var b := GunStage.model_bounds_of(e[0] as Node3D, gun)
			for mi in ((e[0] as Node).find_children("*", "MeshInstance3D", true, false) + ([e[0]] if e[0] is MeshInstance3D else [])):
				in_comp[mi] = true
			kinds[String(e[1])] = b if not kinds.has(String(e[1])) else (kinds[String(e[1])] as AABB).merge(b)
			if not String(e[1]) in CleanJob.STRIP_FEED:
				body = b if not has_body else body.merge(b)
				has_body = true
		for mi in gun.find_children("*", "MeshInstance3D", true, false):
			if not in_comp.has(mi):
				var b := GunStage.model_bounds_of(mi as Node3D, gun)
				frame = b if not has_frame else frame.merge(b)
				has_frame = true
		if has_frame:
			body = frame if not has_body else body.merge(frame)
			has_body = true
		if has_body:
			var pts := {}
			for id in LABEL_ALONG:
				var hit := AABB()
				var found := false
				for k in LABEL_KINDS.get(id, []):
					if kinds.has(k):
						hit = kinds[k] if not found else hit.merge(kinds[k])
						found = true
				if id == "springs" and has_frame:
					hit = frame
					found = true
				var c := hit.get_center() if found else _along(body, kinds.values() + ([frame] if has_frame else []), float(LABEL_ALONG[id]))
				pts[id] = c
			out = {"body": body, "pts": pts}
		gun.free()
	_anchor_cache[ck] = out
	return out

## Punkt na długości podstawy `body` (0 — kolba, 1 — wylot) na wysokości najwyższej bryły, która w tym miejscu jest (pistolet: lufa
## w zamku-zamku ślizgowym, nie pod nim na płótnie).
static func _along(body: AABB, boxes: Array, f: float) -> Vector3:
	var x := body.position.x + body.size.x * f
	var y := body.get_center().y
	var z := body.get_center().z
	var best := -INF
	for b: AABB in boxes:
		if x >= b.position.x and x <= b.end.x and b.get_center().y > best:
			best = b.get_center().y
			y = best
			z = b.get_center().z
	return Vector3(x, y, z)

## Punkt czynności `id` na broni leżącej na płótnie, na ekranie (rzut kamerą świata w ujęciu karty, `service_bench.gd` `focus_frame`).
## Broń leży w kołysce stołu jak w `clean_table.gd` (środek podstawy w GUN_X / GUN_Z, spód na wierzchu płótna CANVAS_Y), lufą w prawo;
## bez modelu (broń biała) — punkt na obrysie `stable_bounds`. INF — poza kadrem.
func anchor(id: String) -> Vector2:
	var st: Node2D = ui._station
	if st == null or not is_instance_valid(st) or not st.has_method("focus_frame") or ui.size.y <= 0.0:
		return Vector2(INF, INF)
	var w := int(ui.LIST[ui._sel])
	var origin: Vector3 = StationShot.target(st.global_position, st.get("models"), {"aim_h": 0.0, "aim_x": 0.0})
	var mp := _model_points(w)
	var p: Vector3
	if not mp.is_empty():
		var body: AABB = mp["body"]
		p = origin + Vector3(CleanTable.GUN_X, CleanTable.CANVAS_Y, CleanTable.GUN_Z) - Vector3(body.get_center().x, body.position.y, body.get_center().z) + (mp["pts"][id] as Vector3)
	else:
		var box: AABB = GunStage.stable_bounds(String(Weapons.def(w).key))
		p = origin + Vector3(CleanTable.GUN_X + box.size.x * (float(LABEL_ALONG.get(id, 0.5)) - 0.5), CleanTable.CANVAS_Y + 0.03, CleanTable.GUN_Z)
	var aspect: float = ui.size.x / ui.size.y
	var q: Vector3 = StationShot.project(p, st.focus_frame(aspect, ui.focus_band(), 0.0), aspect)
	if q.z <= 0.0:
		return Vector2(INF, INF)
	return Vector2((q.x + 1.0) * 0.5 * ui.size.x, (1.0 - q.y) * 0.5 * ui.size.y)

## Czy czynność `id` jest pilna (czerwona kropka): broń zacina się, część od SERVICE_URGENT.
func _urgent(key: String, id: String) -> bool:
	if id == "clean":
		return Profile.condition(key) < Controller.JAM_FROM
	if id in Profile.WEAR_PARTS:
		return Profile.part_wear(key, id) >= Profile.SERVICE_URGENT
	return false

## K5: etykiety nad bronią — nazwa czynności i sprawność, czerwona kropka przy pilnej, wybrana świeci (kolor lampy), klik wybiera wiersz
## karty. Tylko przy karcie na miejscu (w trybie pracy i w czasie zjazdu karty — nie). Rząd nad bronią, etykiety nie nachodzą na siebie
## i nie wchodzą pod kartę; linia do miejsca na broni.
func sync_labels() -> void:
	if labels == null:
		return
	var w := int(ui.LIST[ui._sel])
	labels.visible = ui._open and ui._mode == "service" and ui._page == 0 and not ui.work_mode() and ui._slide <= 0.0 \
		and not ui._jobs.is_empty() and Scrap.is_unlocked(w)
	if not labels.visible:
		return
	var key := String(Weapons.def(w).key)
	var ops: Array = ui._options(w)
	var sig := ""
	for id in ui._jobs:
		var r = ui._jobs[id]
		sig += "%s|%s|%s|%s|%s;" % [id, r.title.text, r.value.text, r.lit, _urgent(key, id)]
	if sig != _label_sig:
		_label_sig = sig
		for b in label_btns.values():
			(b as Node).queue_free()
		label_btns.clear()
		for id in ui._jobs:
			var r = ui._jobs[id]
			var now := int(round(r.bar.value * 100.0))
			var b := Button.new()
			b.focus_mode = Control.FOCUS_NONE
			b.text = "%s  %d%%" % [r.title.text, now]
			Widgets.world_label(b, r.lit)                        # Z5: wspólny szablon etykiet w świecie (ARMS, konserwacja, zaopatrzenie)
			b.add_theme_font_size_override("font_size", Widgets.LABEL_FONT)
			b.set_meta("urgent", _urgent(key, id))
			if bool(b.get_meta("urgent")):                       # czerwona kropka przy pilnej (jak róg zakładki)
				Widgets.label_dot(b, true, "UrgentDot")
			var oi: int = ops.find({"slot": "service", "id": id})
			if oi >= 0:
				b.pressed.connect(ui._pick_opt.bind(oi))
			labels.add_child(b)
			label_btns[id] = b
	# rząd nad bronią: wg położenia na broni, bez nachodzenia, w pasie obok karty
	var items: Array = []
	var top := INF
	for id in label_btns:
		var a := anchor(String(id))
		var b: Button = label_btns[id]
		b.visible = a.is_finite()
		if b.visible:
			items.append({"b": b, "a": a})
			top = minf(top, a.y)
	items.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return (x["a"] as Vector2).x < (y["a"] as Vector2).x)
	var right: float = ui.focus_band().y * ui.size.x - 8.0
	var y := clampf(top - 70.0, 8.0, ui.size.y - 40.0)
	var prev := -INF
	for it in items:
		var b: Button = it["b"]
		b.size = b.get_combined_minimum_size()
		var dot := b.get_node_or_null("UrgentDot") as Control
		if dot != null:
			dot.position = Vector2(b.size.x - 1.0, 1.0)              # na prawym górnym rogu etykiety
		var x := clampf(maxf((it["a"] as Vector2).x - b.size.x * 0.5, prev + 10.0), 8.0, maxf(8.0, right - b.size.x))
		b.position = Vector2(x, y)
		prev = x + b.size.x
	for i in range(items.size() - 2, -1, -1):                    # przy prawej krawędzi pasa: cofnij w lewo, żeby nie nachodziły
		var b: Button = items[i]["b"]
		var nb: Button = items[i + 1]["b"]
		b.position.x = maxf(8.0, minf(b.position.x, nb.position.x - b.size.x - 10.0))
	_label_lines.clear()
	for it in items:
		var b: Button = it["b"]
		_label_lines.append([it["a"], b.position + Vector2(b.size.x * 0.5, b.size.y)])
	labels.queue_redraw()

## Taśma sterowania stołu konserwacji (workshop_ui.gd `_controls_hint` wybiera widok stanowiska). K4 (SERVICE_CLARITY_PLAN.md): tylko
## klawisze, które teraz coś robią — broń zawsze; czynność, gdy jest więcej niż jedna do wyboru; [ENTER] z nazwą czynności tylko, gdy
## wybraną da się wykonać (przycisk widoczny, złomu dość); wyjście.
func hint(pad: bool) -> String:
	var parts: Array = [StationKit.tape_entry("tabs", tr("%s weapon") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad)))]
	var w := int(ui.LIST[ui._sel])
	var ops: Array = ui._options(w)
	if ops.filter(func(o: Dictionary) -> bool: return _doable(w, String(o["id"]))).size() > 1:
		parts.append(StationKit.tape_entry("rows", tr("%s job") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad))))
	var verb := _accept_verb(ops)
	if verb != "":
		parts.append(StationKit.tape_entry("act", verb % ui._cap("menu_accept", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)

## Czy czynność `id` przy broni `w` ma teraz sens: czyszczenie — broń brudna (albo już się czyści), część — od progu wymiany.
func _doable(w: int, id: String) -> bool:
	var key := String(Weapons.def(w).key)
	if id == "clean":
		return Profile.clean_time(key) > 0.0 or ui._clean_w == w
	return id in Profile.WEAR_PARTS and Profile.service_due(key, id)

## Co zrobi [ENTER] przy wybranym wierszu („%s przytrzymaj: wyczyść”, „%s wymień lufę”); "" — nic (przycisk schowany, brak złomu).
func _accept_verb(ops: Array) -> String:
	if ui._action == null or ui._action.modulate.a < 0.5 or ui._action.disabled or ui._opt < 0 or ui._opt >= ops.size():
		return ""
	var id := String(ops[ui._opt]["id"])
	if id in Profile.WEAR_PARTS and Scrap.enabled() and Scrap.bank < int(Scrap.SERVICE_COST[id]):
		return ""
	return {"clean": tr("%s hold: clean"), "barrel": tr("%s replace barrel"), "springs": tr("%s replace springs")}.get(id, "")
