extends "res://scripts/stations/station_view.gd"
## Stół konserwacji (ST-02) i szlifierka przy tokarce: zalecenia, wiersze czynności na druku z podkładki (SERVICE_WORK_PLAN.md E2) i sama
## praca — czyszczenie, ostrzenie. Kartkę broni buduje i odświeża bench_view.gd, treść daje `fill_card`.

const Controller := preload("res://scripts/weapon_controller.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const StripView := preload("res://scripts/strip_view.gd")
const StripLabels := preload("res://scripts/stations/strip_labels.gd")
const CleanJob := preload("res://scripts/clean_job.gd")
const CleanTable := preload("res://scripts/clean_table.gd")
const GunShape := preload("res://scripts/gun_shape.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Parts := preload("res://scripts/parts.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Char3D := preload("res://scripts/char3d.gd")
const RowPool := preload("res://scripts/stations/row_pool.gd")

const RED := preload("res://scripts/note_palette.gd").STATION_RED               ## czerwony ołówek: zalecenie i ostrzeżenia (pismo odręczne, duże)


## K5 (SERVICE_CLARITY_PLAN.md): etykiety czynności nad bronią na płótnie — nakładka pełnego ekranu (bez skali karty), jak etykiety gniazd ławy.
## Miejsce na długości broni (0 — kolba, 1 — wylot): sprężyny w komorze zamkowej, czyszczenie przy zamku / komorze, lufa przy wylocie.
## Zapas, gdy model nie ma podzespołu danego rodzaju.
const LABEL_ALONG := {"springs": 0.42, "clean": 0.56, "barrel": 0.84, "sharpen": 0.72}
## Podzespoły modelu (`clean_job.gd` `comp_kind`), na które wskazuje etykieta; sprężyny — korpus (komora zamkowa, siatki spoza podzespołów).
const LABEL_KINDS := {"clean": ["bolt", "action", "pump"], "barrel": ["barrel", "front"], "springs": []}
var _anchor_cache := {}                  ## "klucz|montaż" → {"body": AABB, "pts": {id: Vector3}} w układzie modelu broni
var labels: Control                      ## nakładka etykiet (dziecko panelu)
var label_btns := {}                     ## id czynności → Button
var _label_rows: RowPool
var _label_sig := ""
var _label_lines: Array = []             ## [[punkt na broni, dół etykiety]]

## Szansa zacięcia (broń palna) albo awarii (eksperymentalna) na strzał przy stanie `c` — ta sama krzywa co `weapon_controller.gd`.
static func _odds(c: float) -> float:
	return clampf((Controller.JAM_FROM - c) / Controller.JAM_SPAN, 0.0, 1.75) / Controller.JAM_ODDS * Settings.reliability_mult()

func _odds_text(j: float) -> String:
	return tr("none") if j <= 0.0 else tr("1 in %d shots") % maxi(1, roundi(1.0 / j))

## „35%” albo „35% → 92%”.
static func _now_after(now: float, after: float) -> String:
	return "%d%%" % int(now) if after < 0.0 or int(after) == int(now) else "%d%% → %d%%" % [int(now), int(after)]

## Kartka konserwacji (SERVICE_CLARITY_PLAN.md K2–K3) i szlifierki (LATHE_CLARITY_PLAN.md L2): nagłówek druku, wiersze czynności „teraz → po”,
## przycisk i stała pieczątka „SPRAWNA”, gdy nie ma nic do zrobienia. Które bronie czekają, mówią zakładki z czerwonym rogiem (K1).
func fill_card(p: GunPick) -> void:
	ui._jobs.clear()
	var adv := StationKit.service_advice(p.w)                # pusta — broń biała, czyli szlifierka
	if adv.is_empty():
		ui._svc_head.put(tr("SHARPENING CARD"), "")
		_edge_job(p)
	else:
		ui._svc_head.put(tr("WEAPON MAINTENANCE CARD"), "")  # K2: bez numeru ewidencyjnego — stoi na tabliczce stanowiska
		_name_row(p)
		_advice_row(adv)
		_clean_job(p)
		if p.cur.can_jam():                                  # broń energetyczna: bez lufy i sprężyn (WeaponDef.fault)
			_wear_job(p, "barrel")
			_wear_job(p, "springs")
	_fill_action(p)
	var idle: bool = ui._clean_w < 0 and int(adv.get("level", 0)) < 0
	ui._v_fx._hold_stamp(ui._arms_paper, tr("SERVICEABLE") if idle else "")

## K2: nazwa broni i jej stan w jednym wierszu — stan pada na karcie raz (czerwonym poniżej progu zacięć, po czyszczeniu z przekreślonym
## starym wpisem).
func _name_row(p: GunPick) -> void:
	var row: Control = ui._v_bench.panel_rows.take(&"gun", _new_name_row)
	(row.get_meta("name") as Label).text = String(p.cur.name)
	var cond := Profile.condition(p.key)
	var old := int(ui._svc_old.get(p.key, cond))
	(row.get_meta("cond") as Widgets.FormRow).put(tr("Condition"), "%d%%" % int(cond), RED if cond < Controller.JAM_FROM else UiTheme.INK,
		"%d%%" % old if old != int(cond) else "")

func _new_name_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := Widgets.ink_heading()
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(nm)
	row.set_meta("name", nm)
	var fr := Widgets.FormRow.new("", "")
	fr.size_flags_horizontal = Control.SIZE_SHRINK_END
	fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(fr)
	row.set_meta("cond", fr)
	return row

## Zalecenie odręcznie, od „warto” czerwonym ołówkiem. K2: przy sprawnej broni bez wpisu (mówi to pieczątka „SPRAWNA”); pusta linia trzyma
## miejsce — karta nie skacze.
func _advice_row(adv: Dictionary) -> void:
	var level := int(adv["level"])
	var l: Label = ui._v_bench.panel_rows.take(&"advice", _new_advice)
	l.text = " " if level < 0 else String(adv["text"])
	Widgets.Pen.tint(l, RED if level >= 1 else UiTheme.INK)

func _new_advice() -> Label:
	var al := Widgets.Pen.hand("", 11)
	al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# wysokość odbitej pieczątki „SPRAWNA” (stoi w tej linii), ale co najmniej dwa wiersze zalecenia: przy minimum tekstu kart
	# (STATION_UX_PLAN.md S0) węższa kolumna zawija je na dwa i karta brudnej broni była wyższa od czystej
	var lh := al.get_theme_font("font").get_height(al.get_theme_font_size("font_size")) + float(al.get_theme_constant("line_spacing"))
	al.custom_minimum_size = Vector2(ui.DETAIL_W, maxf(34.0, ceilf(lh * 2.0)))
	al.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	al.set_meta("advice", true)
	return al

## Czyszczenie: stan teraz → po (kreska — limit zużytych sprężyn), skutek — zacięcia, a w broni eksperymentalnej awarie.
func _clean_job(p: GunPick) -> void:
	var cond := Profile.condition(p.key)
	var cap := Profile.clean_cap(p.key)
	var secs := Profile.clean_time(p.key)
	var after := cap if secs > 0.0 else -1.0
	var r := _job(p, "clean", tr("CLEANING"), cond / 100.0, after / 100.0 if after >= 0.0 else -1.0,
		[[0.0, Controller.JAM_FROM / 100.0, RED]], cap / 100.0 if cap < 99.5 else -1.0)
	r.value.text = _now_after(cond, after)
	var now := _odds(cond)
	var then := _odds(after) if after >= 0.0 else now
	r.effect.text = (tr("jams %s") if p.cur.can_jam() else tr("faults %s")) % (_odds_text(now) + (" → " + _odds_text(then) if then != now else ""))
	if now > 0.0:
		Widgets.Pen.tint(r.effect, RED)
	if secs > 0.0:
		r.action.text = tr("%d s · no scrap") % ceili(secs)
	else:
		_quiet(r.action, tr("clean"))

## Lufa albo sprężyny: sprawność (100 − zużycie) teraz → po wymianie, kreska — próg wymiany; skutek — rozrzut albo granica czyszczenia.
func _wear_job(p: GunPick, part: String) -> void:
	var wear := Profile.part_wear(p.key, part)
	var due := Profile.service_due(p.key, part)
	var due_at := 1.0 - Profile.SERVICE_DUE / 100.0           # próg wymiany na pasku sprawności (60%)
	var r := _job(p, part, tr("BARREL") if part == "barrel" else tr("SPRINGS"), 1.0 - wear / 100.0, 1.0 if due else -1.0,
		[[0.0, 1.0 - Profile.SERVICE_URGENT / 100.0, RED]], due_at)
	r.value.text = _now_after(100.0 - wear, 100.0 if due else -1.0)
	if part == "barrel":
		var spread := int(round(Controller.BARREL_SPREAD * pow(wear / 100.0, 2.0) * 100.0))
		r.effect.text = tr("spread +%d%%") % spread + (" → +0%" if due and spread > 0 else "")
	else:
		var cap := Profile.clean_cap(p.key)
		r.effect.text = tr("cleans to %d%%") % int(cap) + (" → 100%" if due and cap < 99.5 else "")
	if wear >= Profile.SERVICE_URGENT:
		Widgets.Pen.tint(r.effect, RED)
	if due:
		var cost := int(Scrap.SERVICE_COST[part])
		r.action.text = tr("%d scrap") % cost
		if Scrap.enabled() and Scrap.bank < cost:
			Widgets.Pen.tint(r.action, UiTheme.INK_COST)
	else:
		_quiet(r.action, tr("replace below %d%%") % int(round(due_at * 100.0)))      # K5: bez prób, które serwer odrzuci jako „early”

## Szlifierka: ostrze broni białej, skutek — obrażenia.
func _edge_job(p: GunPick) -> void:
	var edge := Profile.edge_of(p.key)
	var secs := Profile.sharpen_time(p.key)
	var r := _job(p, "sharpen", tr("EDGE"), edge / 100.0, 1.0 if secs > 0.0 else -1.0, [], -1.0)
	r.value.text = _now_after(edge, 100.0 if secs > 0.0 else -1.0)
	var dmg := int(round(Profile.edge_mult(edge) * 100.0))
	r.effect.text = tr("damage %d%%") % dmg + (" → 100%" if dmg < 100 else "")
	if secs > 0.0:
		r.action.text = tr("%d s · no scrap") % ceili(secs)
	else:
		_quiet(r.action, tr("sharp"))

## Czynność, której teraz nie ma po co robić (czysta, ostra, część przed progiem): szary druk.
func _quiet(l: Label, text: String) -> void:
	l.text = text
	Widgets.Pen.tint(l, UiTheme.INK_MUTED)

## Wiersz czynności `id` na karcie: pasek „teraz → po”, wybrany obwiedziony, klik wybiera (`_pick_opt`).
func _job(p: GunPick, id: String, title: String, now: float, after: float, zones: Array, mark: float) -> Widgets.JobRow:
	var r: Widgets.JobRow = ui._v_bench.panel_rows.take(&"job", _new_job)
	r.put(id, title, now, after, zones, mark, RED if (id == "clean" and now * 100.0 < Controller.JAM_FROM) else UiTheme.INK, p.id == id)
	r.set_meta("opt", p.ops.find({"slot": "service", "id": id}))
	ui._jobs[id] = r
	return r

func _new_job() -> Widgets.JobRow:
	var r := Widgets.JobRow.new()
	r.gui_input.connect(_job_input.bind(r))
	return r

func _job_input(ev: InputEvent, r: Widgets.JobRow) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and int(r.get_meta("opt")) >= 0:
		ui._v_bench._pick_opt(int(r.get_meta("opt")))

## Przycisk czynności spod kursora: skutek stoi w wierszu, więc przycisk mówi tylko, co zrobi i ile kosztuje albo ile złomu brakuje (K3).
## Czynność, której nie ma po co robić (broń czysta albo ostra, część przed progiem), nie ma przycisku — mówi to szary druk wiersza.
func _fill_action(p: GunPick) -> void:
	var b := ui._action
	if p.id in Profile.WEAR_PARTS and Profile.service_due(p.key, p.id):
		var cost := int(Scrap.SERVICE_COST[p.id])
		if Scrap.enabled() and Scrap.bank < cost:
			b.text = (tr("Replace barrel  ·  %d scrap  ·  %d missing") if p.id == "barrel" else tr("Replace springs  ·  %d scrap  ·  %d missing")) % [cost, cost - Scrap.bank]
		else:
			b.text = (tr("Replace barrel  ·  %d scrap") if p.id == "barrel" else tr("Replace springs  ·  %d scrap")) % cost
		Widgets.act_ready(b, cost)
	elif p.slot == "" or p.id in Profile.WEAR_PARTS:
		Widgets.no_action(b)
	elif ui._clean_w == p.w:
		b.text = _busy_text()
		Widgets.act_state(b, "busy", 0)
	elif _work_time(p.w) > 0.0:
		b.text = (tr("Sharpen  ·  %d s") if p.cur.is_melee() else tr("Clean  ·  %d s")) % ceili(_work_time(p.w))
		Widgets.act_ready(b)
	else:
		Widgets.no_action(b)

## [ENTER] przy czynności `id` broni `w`: wymiana części za złom (serwer) albo czyszczenie i ostrzenie; powtórzony przerywa pracę.
func act(w: int, id: String) -> void:
	if id in Profile.WEAR_PARTS:
		if Profile.service_due(String(Weapons.def(w).key), id):
			Scrap.request_service(w, id)
		else:
			ui._say(tr("Still serviceable — replace from %d%% wear.") % int(Profile.SERVICE_DUE), UiTheme.MUTED)
	elif ui._clean_w == w:
		_stop_clean()
		ui._say(tr("Cleaning stopped."), UiTheme.MUTED)
		ui._refresh()
	elif _work_time(w) > 0.0:
		_start_clean(w)
	else:
		ui._say(tr("Already sharp.") if id == "sharpen" else tr("Already clean."), UiTheme.MUTED)

## Ile sekund potrwa ostrzenie broni białej albo czyszczenie każdej innej; 0 — nie ma czego robić.
static func _work_time(w: int) -> float:
	var d := Weapons.def(w)
	return Profile.sharpen_time(String(d.key)) if d.is_melee() else Profile.clean_time(String(d.key))

## Zakładki teczki nad kartką (E2): każda broń z listy stanowiska, klik albo W / S; kolejność jak w `_arms_list`.
func build_tabs(col: Control) -> void:
	ui._svc_tabs = HFlowContainer.new()
	ui._svc_tabs.add_theme_constant_override("h_separation", 2)
	ui._svc_tabs.add_theme_constant_override("v_separation", 0)
	col.add_child(ui._svc_tabs)
	for i in ui.LIST.size():
		var t := Widgets.FolderTab.new()
		t.weapon = int(ui.LIST[i])
		t.pressed.connect(ui._v_bench._select.bind(i))
		ui._svc_tabs.add_child(t)

## Nagłówek druku na karcie (konserwacja, pracownia, tokarka).
func build_head(v: Control) -> void:
	ui._svc_head = Widgets.FormHead.new()
	v.add_child(ui._svc_head)


## Zakładki: widoczne bronie stanowiska, wybrana, stan i czerwony róg przy pilnej; broń z karty leży na stole w świecie.
func sync_tabs() -> void:
	var arms: Array = ui._v_bench._arms_list()
	for i in ui._svc_tabs.get_child_count():
		var t := ui._svc_tabs.get_child(i) as Widgets.FolderTab
		t.visible = arms.has(i)
		if not t.visible:
			continue
		t.text = String(Weapons.base_def(t.weapon).name)     # K2: stan stoi w wierszu nazwy na karcie; zakładka — sama nazwa i czerwony róg
		# tokarka (L2): czerwony róg przy broni ze schematem czekającym na tokarkę; szlifierka — przy tępym ostrzu
		t.urgent = _lathe_urgent(t.weapon) if ui._mode in ["lathe", "lab"] else int(StationKit.service_advice(t.weapon).get("level", -1)) >= 2
		t.set_lit(i == ui._sel)
	if ui._mode != "service":
		return
	if ui._clean_w < 0 and not arms.is_empty():
		ui._set_act(CleanJob.gun_act(int(ui.LIST[ui._sel])))

## Zakładka tokarki z czerwonym rogiem: szlifierka — ostrze do naostrzenia; tokarka — schemat części tej broni czeka na zlecenie.
## Pracownia (LAB_CLARITY_PLAN.md P1): część, którą da się zlecić teraz — wolne miejsce, dość próbek i złomu na całe zlecenie (badanie i toczenie).
func _lathe_urgent(w: int) -> bool:
	var key := String(Weapons.def(w).key)
	if ui._mode == "lab":
		return Scrap.research.size() < Scrap.LAB_SLOTS and Parts.of(key).any(func(p: Dictionary) -> bool:
			return Upgrades.stage(String(p["id"])) == Upgrades.Stage.ORDER)
	if ui._grind:
		return Profile.sharpen_time(key) > 0.0
	for p in Parts.of(key):
		var id := String(p["id"])
		if Scrap.schematics.has(id) and not Scrap.lathe.has(id) and not Scrap.has_part(id):
			return true
	return false

## Czyszczenie przy ławie (stan siedzi w profilu gracza, więc serwer nie bierze udziału): trwa Profile.clean_time, panel musi zostać
## otwarty, a gracz przy ławie — odejście, zmiana broni albo ponowne [E] przerywa i trzeba zacząć od nowa.
func _start_clean(w: int) -> void:
	ui._clean_w = w
	ui._clean_t = 0.0
	var melee := Weapons.def(w).is_melee()
	ui._clean_total = _work_time(w)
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
		ui._action.text = _busy_text()
		if String(ui._action.get_meta("st", "")) != "busy":
			Widgets.act_state(ui._action, "busy", 0)
			Widgets.dress_action(ui._action)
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
		ui._v_fx._stamp()
		ui._say(tr("%s sharpened — edge 100%%.") % tr(String(Weapons.def(w).name)), UiTheme.OK)
		ui._station_sound("reload_bolt", 1, -6.0, 1.3)
		ui._refresh()
		return
	ui._svc_old[ck] = int(Profile.condition(ck))
	Profile.clean(ck)
	ui._v_fx._stamp("SERVICEABLE" if Profile.condition(ck) >= Controller.JAM_FROM else "")
	ui._say(tr("%s stripped and cleaned — condition %d%%.") % [tr(String(Weapons.def(w).name)), int(Profile.condition(ck))], UiTheme.OK)
	ui._refresh()                                           # sprawdzenie zamka i suchy strzał zagrał już stół (CleanJob.CLEAN_CHECK)

## Napis przycisku w czasie pracy: faza czyszczenia (granice jak w clean_job.gd) i postęp.
func _busy_text() -> String:
	var f: float = ui._clean_t / maxf(0.01, ui._clean_total)
	var text := tr("Assembling…  %d%%  (again to stop)")
	if Weapons.def(ui._clean_w).is_melee():
		text = tr("Sharpening…  %d%%  (again to stop)")
	elif f < CleanJob.CLEAN_STRIP:
		text = tr("Stripping…  %d%%  (again to stop)")
	elif f < CleanJob.CLEAN_SCRUB:
		text = tr("Cleaning…  %d%%  (again to stop)")
	elif f < CleanJob.CLEAN_OIL:
		text = tr("Oiling…  %d%%  (again to stop)")
	return text % int(100.0 * f)

func _on_service_result(w: int, part: String, _ok: bool, reason: String) -> void:
	if not ui._open:
		return
	match reason:
		"ok":
			ui._say((tr("New barrel in the %s.") if part == "barrel" else tr("New springs in the %s.")) % tr(String(Weapons.def(w).name)), UiTheme.OK)
			ui._station_sound("reload_bolt", 1, -6.0, 1.1)
		"poor":
			ui._refuse_poor(int(Scrap.SERVICE_COST.get(part, 0)))
		"early":
			ui._say(tr("Still serviceable — replace from %d%% wear.") % int(Profile.SERVICE_DUE), UiTheme.MUTED)
		"serviced":
			ui._say(tr("This part was already replaced during this visit."), UiTheme.MUTED)
		_:
			ui._refuse(reason)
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
	_label_rows = RowPool.new(labels)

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
			var b := GunShape.model_bounds_of(e[0] as Node3D, gun)
			for mi in ((e[0] as Node).find_children("*", "MeshInstance3D", true, false) + ([e[0]] if e[0] is MeshInstance3D else [])):
				in_comp[mi] = true
			kinds[String(e[1])] = b if not kinds.has(String(e[1])) else (kinds[String(e[1])] as AABB).merge(b)
			if not String(e[1]) in CleanJob.STRIP_FEED:
				body = b if not has_body else body.merge(b)
				has_body = true
		for mi in gun.find_children("*", "MeshInstance3D", true, false):
			if not in_comp.has(mi):
				var b := GunShape.model_bounds_of(mi as Node3D, gun)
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
		var box: AABB = GunShape.stable_bounds(String(Weapons.def(w).key))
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
	var apart = ui._strip()                                   # broń wraca z rozłożenia na płótno — etykiety dopiero przy niej
	labels.visible = not (apart != null and apart.shown()) and ui._open and ui._mode == "service" and ui._page == 0 and not ui.work_mode() and ui._slide <= 0.0 \
		and not ui._jobs.is_empty() and Scrap.is_unlocked(w)
	if not labels.visible:
		return
	var key := String(Weapons.def(w).key)
	var ops: Array = ui._v_bench._options(w)
	var sig := ""
	for id in ui._jobs:
		var r = ui._jobs[id]
		sig += "%s|%s|%s|%s|%s;" % [id, r.title.text, r.value.text, r.lit, _urgent(key, id)]
	if sig != _label_sig:
		_label_sig = sig
		label_btns.clear()
		_label_rows.begin()
		for id in ui._jobs:                                      # Z5: wspólny szablon etykiet w świecie; kropka przy pilnej jak róg zakładki
			var r = ui._jobs[id]
			var oi: int = ops.find({"slot": "service", "id": id})
			label_btns[id] = Widgets.put_label(_label_rows, "%s  %d%%" % [r.title.text, int(round(r.bar.value * 100.0))], r.lit,
				ui._v_bench._pick_opt.bind(oi) if oi >= 0 else Callable(), _urgent(key, id))
		_label_rows.end()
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
		Widgets.label_dot(b, Widgets.has_dot(b))                 # kropka na prawym górnym rogu po zmianie rozmiaru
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

## Zużycie pod podpisami lufy i sprężyny powrotnej broni rozłożonej na części (`wear` w układzie widoku) — te same liczby co wiersze karty.
func wear_notes(v: StripView, key: String) -> Dictionary:
	var out := {}
	for n in v.parts:
		var part := String((v.parts[n]["d"] as Dictionary).get("wear", ""))
		if part == "":
			continue
		if part == "edge":                                       # broń biała: stan krawędzi zamiast zużycia, w ostrzeniu rośnie z postępem
			var e := Profile.edge_of(key)
			if ui._clean_w >= 0:
				e = lerpf(e, 100.0, v.sharpened())
			out[n] = [[tr("edge %d%%") % int(round(e)), StripLabels.DUE if e < 50.0 else UiTheme.MUTED]]
			continue
		var wear := int(round(Profile.part_wear(key, part)))
		var due := Profile.service_due(key, part)
		out[n] = [[tr("wear %d%% — replace") % wear if due else tr("wear %d%%") % wear, StripLabels.DUE if due else UiTheme.MUTED]]
	return out

## Taśma sterowania stołu konserwacji (workshop_ui.gd `_controls_hint` wybiera widok stanowiska). K4 (SERVICE_CLARITY_PLAN.md): tylko
## klawisze, które teraz coś robią — broń zawsze; czynność, gdy jest więcej niż jedna do wyboru; [ENTER] z nazwą czynności tylko, gdy
## wybraną da się wykonać (przycisk widoczny, złomu dość); wyjście.
func hint(pad: bool) -> String:
	var parts: Array = [StationKit.tape_entry("tabs", tr("%s weapon") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad)))]
	var w := int(ui.LIST[ui._sel])
	var ops: Array = ui._v_bench._options(w)
	if ops.filter(func(o: Dictionary) -> bool: return _doable(w, String(o["id"]))).size() > 1:
		parts.append(StationKit.tape_entry("rows", tr("%s job") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad))))
	var verb := _accept_verb(ops)
	if verb != "":
		parts.append(StationKit.tape_entry("act", verb % ui._cap("menu_accept", pad)))
	if StripView.has(String(Weapons.def(w).key)):            # STRIP_VIEW_PLAN.md E1: oględziny broni rozłożonej na części
		parts.append(StationKit.tape_entry("extra", tr("%s parts") % ui._cap("menu_inspect", pad)))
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
