extends "res://scripts/stations/station_view.gd"
## Zakładka ARMS (WORKSHOP_IMMERSION_PLAN.md R0.3): ława rusznikarza (GunsmithPanel — gniazda, części, zestawy) i kartka broni wspólna dla
## konserwacji, pracowni i tokarki (MODE_PAGES — strona 0). Co stoi pod kursorem, liczy `_pick`; treść kartki i przycisk dają widoki stanowisk
## (`fill_card` w service_view.gd i lab_view.gd). Stan i kontrolki kartki trzyma panel (`ui`).

const Actions := preload("res://scripts/actions.gd")
const Ammo := preload("res://scripts/ammo.gd")
const Codex := preload("res://scripts/codex.gd")
const Controller := preload("res://scripts/weapon_controller.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const CleanJob := preload("res://scripts/clean_job.gd")
const LabArt := preload("res://scripts/station_lab_art.gd")
const Parts := preload("res://scripts/parts.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const StationNoise := preload("res://scripts/station_noise.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const RowPool := preload("res://scripts/stations/row_pool.gd")
const GunsmithPanel := preload("res://scripts/gunsmith_panel.gd")

var tier_rows: RowPool                   ## wiersze `ui._d_tiers`: części broni (pracownia, tokarka)
var panel_rows: RowPool                  ## wiersze `ui._d_panel`: czynności (konserwacja, szlifierka) albo droga części (pracownia, tokarka)
var stat_rows: RowPool                   ## wiersze `ui._d_stats`: słupki „teraz → po” albo parametry broni (pracownia, tokarka)

## Kartka broni konserwacji, pracowni i tokarki (ława ma `_workbench`). Kolejność jest jedna: nagłówek druku, nazwa broni, linijka akt
## (pracownia), wiersze części, droga na korku (pracownia) albo rysunek części (tokarka), czynności albo zdanie, „teraz → po”, opis i geody.
## Czego stanowisko nie używa, to chowa.
func _build_detail() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = ui.DETAIL_W
	v.add_theme_constant_override("separation", 4)
	ui._arms_detail = v
	ui._v_service.build_head(v)
	ui._d_title = Widgets.ink_heading()
	ui._d_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui._d_title.custom_minimum_size.y = 32.0                 # miejsce na pieczątkę „ZBADANO” / „PRZYJĘTO” obok nazwy
	v.add_child(ui._d_title)
	ui._redacted = LabArt.Redacted.new()
	ui._redacted.color = UiTheme.INK
	ui._redacted.visible = false
	v.add_child(ui._redacted)
	ui._d_tiers = VBoxContainer.new()
	ui._d_tiers.add_theme_constant_override("separation", 1)
	v.add_child(ui._d_tiers)
	tier_rows = RowPool.new(ui._d_tiers)
	ui._cork = LabArt.CorkChain.new()
	ui._cork.visible = false
	v.add_child(ui._cork)
	ui._blueprint = LabArt.Blueprint.new()
	ui._blueprint.visible = false
	v.add_child(ui._blueprint)
	ui._d_panel = VBoxContainer.new()
	ui._d_panel.add_theme_constant_override("separation", 3)
	v.add_child(ui._d_panel)
	panel_rows = RowPool.new(ui._d_panel)
	ui._d_stats = GridContainer.new()
	ui._d_stats.add_theme_constant_override("h_separation", 10)
	ui._d_stats.add_theme_constant_override("v_separation", 1)
	v.add_child(ui._d_stats)
	stat_rows = RowPool.new(ui._d_stats)
	v.add_child(Widgets.paper_rule())
	ui._d_text = UiTheme.ink("", 8)
	ui._d_text.add_theme_font_override("font", UiTheme.whisper_font())      # opis maszynopisem, jak reszta druku
	ui._d_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui._d_text.custom_minimum_size.x = ui.DETAIL_W
	v.add_child(ui._d_text)
	ui._v_lab.build_geodes(v)
	return v

## Opcje części broni `w` w kolejności gniazd: [{slot, id}] — id "" to element fabryczny gniazda. Na końcu „SERVICE / clean”: czyszczenie
## broni przy ławie (etap 4a GUNSMITH_PLAN — stan techniczny), gdy broń jest kupiona, strzela i niezawodność nie jest wyłączona.
func _options(w: int) -> Array:
	var key := String(Weapons.def(w).key)
	var out: Array = []
	if ui._mode == "lathe":
		return _lathe_ops(w, ui._grind)
	if ui._mode == "lab":
		if key in Scrap.LAB_WEAPONS and Scrap.is_unlocked(w):          # LAB_CLARITY_PLAN.md D2: zakładki tylko kupionych broni specjalnych
			for s in Parts.slots_of(key):
				for p in Parts.in_slot(key, String(s)):
					out.append({"slot": s, "id": String(p["id"])})
		return out
	if ui._mode == "service":
		var d := Weapons.def(w)
		if Scrap.is_unlocked(w) and not d.is_melee() and Settings.reliability_mult() > 0.0:
			out.append({"slot": "service", "id": "clean"})
			if d.can_jam():                                      # broń na naboje: lufa i sprężyny (energetyczna ma swoje usterki — WeaponDef.fault)
				out.append({"slot": "service", "id": "barrel"})
				out.append({"slot": "service", "id": "springs"})
		return out
	for s in Parts.slots_of(key):
		out.append({"slot": s, "id": ""})
		for p in Parts.in_slot(key, String(s)):
			out.append({"slot": s, "id": String(p["id"])})
	if Scrap.is_unlocked(w) and not Parts.slots_of(key).is_empty():
		for i in Profile.PRESETS:
			out.append({"slot": "preset", "id": str(i)})       # zestawy części gracza (WORKSHOP_PLAN.md U6)
		for i in Parts.builds_of(key).size():
			out.append({"slot": "preset", "id": "b%d" % i})    # zalecane zestawy (UPGRADES_CLARITY_PLAN.md E6, D6)
	return out

## Zalecany zestaw pod opcją `o` (E6, D6: id „b0” / „b1” w wierszach zestawów); -1 — zestaw gracza albo inna opcja.
static func build_index(o: Dictionary) -> int:
	var id := String(o.get("id", ""))
	return int(id.substr(1)) if String(o.get("slot", "")) == "preset" and id.begins_with("b") else -1

## Zalecany zestaw: montuje części, które drużyna ma; pierwsza brakująca staje się celem postaci (E4) — jeden klawisz.
func _fit_build(w: int, key: String, bi: int) -> void:
	var info := Upgrades.build_info(key, bi)
	if bool(info["fitted"]) and bool(info["complete"]):
		ui._say(tr("Set %s is already fitted.") % String(info["name"]), UiTheme.MUTED)
		return
	var before := Profile.fit_code(w)
	var want := {}
	for id in info["owned"]:
		want[String(Parts.get_part(String(id))["slot"])] = String(id)
	Profile.set_fits(key, want)
	var missing: Array = info["missing"]
	if not missing.is_empty() and Profile.target != String(missing[0]):
		Profile.set_target(String(missing[0]), "build")
	if missing.is_empty():
		ui._say(tr("Fitted set %s.") % String(info["name"]), UiTheme.OK)
	else:
		ui._say(tr("Fitted what the squad has · target: %s") % Upgrades.part_name(String(missing[0])), UiTheme.OK)
	ui._v_fx._success_fx(-6.0, false)
	if Profile.fit_code(w) != before:
		_present_committed(w, before)
	else:
		ui._refresh()

## Słowo roli zamontowanego zestawu (nagłówek karty, E6 / P6): największy zysk względem fabrycznej broni; fabryczna — „fabryczna”.
func _fit_role(p: GunPick) -> String:
	if Profile.fit_code(p.w) == 0:
		return tr("factory")
	for c: Dictionary in Upgrades.changes(p.key, _built_with(p.w, p.key, {}), p.cur):
		if int(c["kind"]) > 0 and String(c["role"]) != "" and String(c["role"]) != "special":
			return tr(String(c["role"])).to_upper()
	return ""

## Węzły opcji gniazda (E6, D7, wzór DRG): etap każdej opcji — fabryczna jako zamontowana albo gotowa, potem części gniazda.
func _slot_nodes(key: String, slot: String) -> Array:
	var out: Array = [Upgrades.Stage.FITTED if Profile.fitted(key, slot) == "" else Upgrades.Stage.OWNED]
	for p in Parts.in_slot(key, slot):
		out.append(Upgrades.stage(String(p["id"])))
	return out

## Tokarka (LATHE_CLARITY_PLAN.md D1–D2): zakładka SZLIFIERKA — ostrze kupionej broni białej (przy włączonym zużyciu); TOKARKA — części
## kupionej broni specjalnej. Niekupione bronie nie mają zakładki — liczy je jedna linijka pod wierszami części (lab_view.gd `_lathe_more`).
func _lathe_ops(w: int, grind: bool) -> Array:
	var out: Array = []
	var key := String(Weapons.def(w).key)
	if not Scrap.is_unlocked(w):
		return out
	if grind:
		if Weapons.def(w).is_melee() and Settings.reliability_mult() > 0.0:
			out.append({"slot": "service", "id": "sharpen"})
	elif key in Scrap.LAB_WEAPONS:
		for s in Parts.slots_of(key):
			for p in Parts.in_slot(key, String(s)):
				out.append({"slot": s, "id": String(p["id"])})
	return out

func _slot_label(key: String, slot: String) -> String:
	return tr(Parts.slot_name(key, slot))

## Te same dane broni dla obu kolumn; porównanie nie zakłada naboju standardowego.
func _comparison_rows(d: RefCounted) -> Array:
	var rows: Array = Codex._weapon_stats(d)
	for row in rows:
		match String(row[0]):
			"Magazine":
				row[1] = "%d%s" % [d.mag, "+1" if d.chamber else ""]
			"Damage":
				if d.kind == WeaponDefinition.Kind.LAUNCHER:
					row[1] = tr("%d blast") % int(d.blast_damage)
				elif d.pellets > 1:
					row[1] = tr("%d × %d pellets") % [int(d.damage), d.pellets]
				elif d.is_continuous():
					row[1] = tr("%d / tick") % int(d.damage)
			"Fire rate":
				if d.is_continuous():
					row[1] = tr("continuous")
				elif d.kind == WeaponDefinition.Kind.RAIL:
					row[1] = tr("%.1f s charge") % d.charge_time
			"Reload":
				if d.reload_per_round:
					row[1] = tr("%.2f s / round") % d.reload_time
			"Noise":
				if d.n_max <= 0.0:
					row[1] = tr("silent")
		row[0] = tr(String(row[0]))
	if d.uses_ammo():
		rows.append([tr("Shared reserve"), "∞" if d.infinite else "%d" % Arsenal.get_reserve(d.id, d.ammo)])
	rows.append([tr("Draw"), tr("%.2f s") % d.draw_time])
	if not d.is_melee():
		rows.append([tr("Spread"), "±%.2f°" % d.jitter_deg + (" / ±%.2f°" % d.spread_deg if d.pellets > 1 else "")])
		rows.append([tr("Bloom"), "+%.2f° / %.2f°" % [d.bloom_per_shot, d.bloom_max]])
		rows.append([tr("Recoil"), "%.2f / %.2f" % [d.cam_kick, d.recoil]])
		rows.append([tr("Penetration"), _penetration_text(d)])
		rows.append([tr("Armour bypass"), "%d%%" % int(d.armor_pen * 100.0)])
		rows.append([tr("Heating"), "%.1f%% / %.1f%%" % [d.barrel_heat * 100.0, d.heat_gain * 100.0]])
	var fields := {}
	for part in Parts.of(String(d.key)):
		for modifier in part.get("mods", []):
			fields[String(modifier[0])] = true
	for field in ui.PART_METRICS:
		if not fields.has(field):
			continue
		var spec: Array = ui.PART_METRICS[field]
		var value := float(d.get(field))
		var text := (tr("Yes") if value != 0 else tr("No")) if spec[1] == "bool" else String(spec[1]) % (value * float(spec[2]))
		rows.append([tr(String(spec[0])), text])
	return rows

## Przebicie zrozumiale: energia kuli w przeszkodach (skrzynia, ciało) i dodatkowe cele promienia, szyny, bełtu (dawniej „0,00 / 1”).
func _penetration_text(d: RefCounted) -> String:
	var parts: Array = []
	if d.pen > 0.0:
		parts.append(tr("%.1f obstacles") % d.pen)
	if d.pierce > 0:
		parts.append(tr_n("+%d target", "+%d targets", d.pierce) % d.pierce)          # formy mnogie: translations/plural.csv
	return " · ".join(parts) if not parts.is_empty() else "—"

## Część polecana na pierwszy zakup: dopóki drużyna nie ma żadnej, ława pokazuje jedną konkretną rzecz zamiast całego katalogu (WORKSHOP_PLAN.md §6). "" = nic nie polecamy.
func _first_pick() -> String:
	return ui.FIRST_PICK if ui._mode == "bench" and Scrap.parts.is_empty() and Scrap.is_unlocked(Weapons.M83) else ""

## Kursor na pierwszej części (nie na elemencie fabrycznym) — po wyborze broni widać od razu, co można kupić.
func _first_part_opt() -> int:
	if ui._mode == "bench":
		if _first_pick() != "" and int(ui.LIST[ui._sel]) == Weapons.M83:
			var pick_ops := _options(Weapons.M83)
			for i in pick_ops.size():
				if String(pick_ops[i]["id"]) == ui.FIRST_PICK:
					return i
		return -1
	var ops := _options(int(ui.LIST[ui._sel]))
	if ui._mode == "service":                                # stół konserwacji: kursor od razu na tym, co zalecane
		var adv = StationKit.service_advice(int(ui.LIST[ui._sel]))
		for i in ops.size():
			if not adv.is_empty() and String(ops[i]["id"]) == String(adv["id"]):
				return i
	for i in ops.size():
		if String(ops[i]["id"]) != "":
			return i
	return 0

## Zestaw pod kursorem: zapisuje bieżący montaż broni (nadpisuje). Poza wierszem zestawu nic nie robi.
func _save_preset() -> void:
	if ui._page != 0:
		return
	var w: int = ui.LIST[ui._sel]
	var ops := _options(w)
	if ops.is_empty():
		return
	var o: Dictionary = ops[clampi(ui._opt, 0, ops.size() - 1)]
	if String(o["slot"]) != "preset" or build_index(o) >= 0:
		return
	Profile.save_preset(String(Weapons.def(w).key), int(o["id"]))
	ui._v_fx._success_fx(-6.0)
	ui._say(tr("Current fit saved as set %d.") % (int(o["id"]) + 1), UiTheme.OK)
	ui._refresh()

# ---------------------------------------------------------------- co stoi pod kursorem

## Odświeża kartkę broni `w`: zamówienie ławy albo kartkę konserwacji, szlifierki, pracowni i tokarki.
func _refresh_detail(w: int) -> void:
	var p := _pick(w)
	Widgets.clear_action(ui._action)
	if ui._mode == "bench":
		_present_bench(p)
	else:
		_present_sheet(p)

## Broń i opcja pod kursorem razem z podglądem: ta sama broń po zatwierdzeniu opcji. Obejrzana część traci kropkę „nowe”.
func _pick(w: int) -> GunPick:
	var p := GunPick.new()
	p.w = w
	p.key = String(Weapons.def(w).key)
	p.unlocked = Scrap.is_unlocked(w)
	p.wc = ui._local_wc()
	p.ops = _options(w)
	ui._opt = clampi(ui._opt, -1 if ui._mode == "bench" else 0, maxi(p.ops.size() - 1, 0))
	if ui._opt >= 0 and ui._opt < p.ops.size():
		var o: Dictionary = p.ops[ui._opt]
		p.slot = String(o["slot"])
		p.id = String(o["id"])
		p.build = build_index(o)
	var now := _fit_now(p.key)
	p.cur = _built_with(w, p.key, now)
	if not p.unlocked or p.slot == "":
		return p
	if p.is_part():
		Profile.mark_seen("part:" + p.id)
	var after := _built_with(w, p.key, _fit_after(p, now))
	if after != p.cur:                                       # ta sama definicja — opcja nic nie zmienia
		p.preview = after
	return p

## Obecny montaż broni `key`: gniazdo → część ("" — fabryczna).
func _fit_now(key: String) -> Dictionary:
	var out := {}
	for s in Parts.slots_of(key):
		out[s] = Profile.fitted(key, String(s))
	return out

## Montaż `now` po zatwierdzeniu opcji: zalecany zestaw z częściami, które drużyna ma; zestaw gracza (część, której drużyna nie ma, zostaje,
## jaka jest); jedna część w swoim gnieździe. Czynność konserwacji nie zmienia montażu.
func _fit_after(p: GunPick, now: Dictionary) -> Dictionary:
	var out := now.duplicate()
	if p.build >= 0:
		for id in Upgrades.build_info(p.key, p.build)["owned"]:
			out[String(Parts.get_part(String(id))["slot"])] = String(id)
	elif p.slot == "preset":
		var saved := Profile.preset(p.key, int(p.id))
		for s in saved:
			if String(saved[s]) == "" or Scrap.has_part(String(saved[s])):
				out[s] = String(saved[s])
	elif p.slot != "service":
		out[p.slot] = p.id
	return out

## Opis pod kartką: co daje opcja spod kursora, a bez niej — broń słowami kodeksu.
func _describe(p: GunPick) -> String:
	if not p.unlocked or p.slot == "":
		return Actions.fmt(tr(String((Codex.WEAPON_TEXT.get(p.key, [""]) as Array)[0])))
	if p.build >= 0:
		return tr("Recommended set: one role word, parts that work together. %s fits what the squad has; the first missing part becomes your target.") % \
			ui._menu_key("menu_accept", Actions.pad_mode)
	if p.slot == "preset":
		return tr("Your saved sets of parts for this gun (only yours — the squad shares the unlocks, not the build). %s fits the set, %s saves your current fit over it.") % [
			ui._menu_key("menu_accept", Actions.pad_mode), ui._menu_key("menu_alt", Actions.pad_mode)]
	match p.id:                                              # czynności konserwacji i szlifierki (K3): jedno zdanie, liczby stoją w wierszu
		"clean":
			return tr("No scrap, only time. Every shot fouls the gun — faster when hot or suppressed.")
		"barrel":
			return tr("Every shot wears the bore, a hot one three times faster — a worn barrel spreads wider.")
		"springs":
			return tr("Springs tire with every shot; tired ones keep cleaning from restoring the gun fully.")
		"sharpen":
			return tr("Every swing dulls the edge; a dull blade hurts less.")
	return tr(String(Parts.get_part(p.id)["desc"])) if p.id != "" else tr("Factory part: no gain, no cost.")

## Kartka konserwacji, szlifierki, pracowni i tokarki (`_build_detail`): wiersze, przycisk i pieczątkę daje widok stanowiska, nazwa i opis są
## wspólne. Konserwacja ma nazwę w wierszu ze stanem broni (service_view.gd `_name_row`).
func _present_sheet(p: GunPick) -> void:
	var jobs: bool = ui._mode == "service" or (ui._mode == "lathe" and ui._grind)
	ui._v_service.sync_tabs()
	ui._d_title.text = String(p.cur.name)
	ui._d_title.visible = ui._mode != "service"
	ui._d_tiers.visible = not jobs
	for rows: RowPool in [tier_rows, panel_rows, stat_rows]:
		rows.begin()
	if jobs:
		ui._v_service.fill_card(p)
	else:
		ui._v_lab.fill_card(p)
	for rows: RowPool in [tier_rows, panel_rows, stat_rows]:
		rows.end()
	ui._d_text.text = _describe(p)
	ui._v_lab.dress(p)

func _bench_slots() -> Array:
	var slots: Array = Parts.slots_of(String(Weapons.def(int(ui.LIST[ui._sel])).key)).duplicate()
	if Scrap.is_unlocked(int(ui.LIST[ui._sel])) and not slots.is_empty():
		slots.append("preset")
	return slots

func _pick_slot(slot: String) -> void:
	if not _bench_slots().has(slot):
		return
	var w := int(ui.LIST[ui._sel])
	var key := String(Weapons.def(w).key)
	var ops := _options(w)
	var fitted := Profile.fitted(key, slot)
	for i in ops.size():
		if String(ops[i]["slot"]) == slot and (slot == "preset" or String(ops[i]["id"]) == fitted):
			_pick_opt(i)
			return

func _move_slot(direction: int) -> void:
	var slots := _bench_slots()
	if slots.is_empty():
		return
	_pick_slot(String(slots[posmod(slots.find(ui._bench_slot) + direction, slots.size())]))

func _save_current_preset() -> void:
	if _waiting():
		return
	if ui._bench_slot != "preset":
		_pick_slot("preset")
		ui._say(tr("Choose a set, then save your current fit."), UiTheme.TEXT)
		return
	_save_preset()

## Zatwierdzony montaż na ławie: w świecie, w broni w imadle (SERVICE_WORK_PLAN.md E5, workshop_ui.gd `_start_mount`) — dźwięk gra animacja,
## a napis „Zamontowano” i pieczątka czekają do końca montażu (każdy klawisz go kończy).
func _present_committed(w: int, before: int) -> void:
	var after := Profile.fit_code(w)
	if before != after and ui._mode == "bench" and ui._page == 0 and int(ui.LIST[ui._sel]) == w and ui.world_mount_ok(w):
		ui._opt = -1
		ui._refresh()
		ui._start_mount(w, before, after)
		return
	# B4: bez ruchu („Reduce effects”, wyłączone animacje, inna strona karty) — cięcie: broń w imadle od razu z nową częścią
	# (station_state3d.gd przebudowuje ją po zmianie montażu), dźwięk i pieczątka od razu
	if ui._mode == "bench" and ui._page == 0 and int(ui.LIST[ui._sel]) == w:
		ui._opt = -1
	ui._refresh()
	ui._station_sound("mech_mag_in", 3, -8.0)
	if before != after and ui._mode == "bench" and ui._page == 0:
		ui._workbench.stamp_fitted()

# ---------------------------------------------------------------- zamówienie ławy

## Zamówienie ławy ARMS: bronie, gniazda, opcje wybranego gniazda, porównanie i opis dla gunsmith_panel.gd.
func _present_bench(p: GunPick) -> void:
	if p.slot != "":
		ui._bench_slot = p.slot
	if ui._mount_w < 0:                                      # E5 / B1: broń wybrana na karcie stoi w imadle (także biała i niekupiona)
		ui._set_act(CleanJob.gun_act(p.w))
	var slots := _slot_tiles(p)
	if ui._bench_slot == "" and not slots.is_empty():
		ui._bench_slot = String(slots[0]["id"])
	_bench_action(p)
	var melee := p.cur.is_melee()
	# BENCH_CLARITY_PLAN.md C2: wprawa i zabójstwa stoją na karcie raz (kółka i kreski z podpisem) — meta to stan i nabój
	var meta := tr("Edge %d%%") % int(Profile.edge_of(p.key)) if melee else tr("Condition %d%%") % int(Profile.condition(p.key))
	var ammo_name := Ammo.name_of(String(p.cur.caliber), p.wc.ammo_of(p.w) if p.wc != null else 0) if p.cur.uses_ammo() else ""
	if ammo_name != "":
		meta += " · " + tr(ammo_name)
	# C3: słupki „teraz / po zamianie” (podgląd części) albo „fabryczna / twoja broń” (bez podglądu, broń z częściami)
	var bars: Array = []
	var legend: Array = []
	if p.preview != null:
		bars = Upgrades.without_trivial(Upgrades.changes(p.key, p.cur, p.preview))      # D11: drobne minusy w wierszu „drobne” nad opisem
		legend = [tr("now"), tr("after the swap")]
	elif p.unlocked and Profile.fit_code(p.w) != 0:
		bars = Upgrades.changes(p.key, _built_with(p.w, p.key, {}), p.cur)
		legend = [tr("factory gun"), tr("your gun")]
	var full := _describe(p)
	var level := Profile.mastery_level(p.key)
	ui._workbench.present({
		"name": String(p.cur.name), "meta": meta, "role": _fit_role(p) if p.unlocked else "", "ammo": ammo_name, "melee": melee, "unlocked": p.unlocked,
		"weapons": _weapon_tiles(p), "slots": slots, "slot": ui._bench_slot, "options": _option_records(p), "option": ui._opt,
		"part_name": _pick_name(p), "description": _bench_note(p, full), "description_full": full,
		"preview": p.preview != null, "rows": _compare_table(p), "bars": bars, "legend": legend,
		# C5: zmiany przymierzanej części przy etykiecie gniazda nad bronią — panel pokazuje je tylko bez karteczki B2 na filcu (`felt_tag`)
		"chips": _part_delta(p, p.slot, p.id) if p.preview != null and p.is_part() else [],
		"buy_note": p.unlocked and p.is_part() and not Scrap.has_part(p.id) and not Scrap.found.has(p.id) and not Scrap.is_lab_part(p.id),
		"pending": _waiting(),
		# metryka broni (E5, ST-01): numer, zabójstwa, wprawa i hałas magazynka od ciszy (§5a; cień = obecny montaż przy podglądzie)
		"serial": "86-%04d" % (absi(hash(p.key)) % 10000), "kills": Profile.kills(p.key), "mastery": level, "mastery_points": Profile.mastery_points(p.key),
		"mastery_next": int(Profile.MASTERY_XP[mini(level + 1, Profile.MASTERY_XP.size() - 1)]), "mastery_bonus": roundi(Controller.MASTERY_STEP * level * 100.0),
		"noise": [StationNoise.mag_level(p.cur) if p.cur.uses_ammo() else -1.0,
			StationNoise.mag_level(p.preview) if p.preview != null and p.cur.uses_ammo() else -1.0]})

## Zakup części albo broni czeka na odpowiedź serwera.
func _waiting() -> bool:
	return not ui._pending_part.is_empty() or ui._buying >= 0

## Przycisk ławy: kupno broni, montaż i kupno części, zestawy. Wyłączony mówi, czego brakuje.
func _bench_action(p: GunPick) -> void:
	var b := ui._action
	if _waiting():
		b.text = tr("Waiting for confirmation…")
		b.disabled = true
	elif not p.unlocked and Scrap.is_later(p.w):
		b.text = "Reward for the Leech" if Scrap.is_gated(p.w) else "Available in a later zone"
		b.disabled = true
	elif not p.unlocked:
		var price := Scrap.price_of(p.w)
		b.text = tr("Buy  ·  %d scrap") % price
		b.disabled = Scrap.bank < price
		Widgets.act_state(b, "ready", price)
	elif p.slot == "":
		b.text = tr("Inspecting · choose a slot or a part")
		b.disabled = true
	elif p.build >= 0:
		var info := Upgrades.build_info(p.key, p.build)
		var missing: Array = info["missing"]
		if not missing.is_empty():
			b.text = tr("Fit what you have · target: %s") % Upgrades.short_name(String(missing[0]))
		else:
			b.disabled = bool(info["fitted"])                # E6: zalecany zestaw cały na broni — nic do zrobienia
			b.text = (tr("Set %s fitted") if b.disabled else tr("Fit set %s")) % String(info["name"])
	elif p.slot == "preset":
		var i := int(p.id)
		if Profile.preset(p.key, i).is_empty():
			b.text = tr("Save current fit as set %d") % (i + 1)
		else:
			b.text = (tr("Set %d fitted  ·  %s overwrite") if Profile.is_preset_fitted(p.key, i) else tr("Fit set %d  ·  %s overwrite")) % [i + 1,
				ui._menu_key("menu_alt", Actions.pad_mode)]
	elif p.id != "" and not Scrap.has_part(p.id):
		_buy_action(p.id)
	elif Profile.fitted(p.key, p.slot) == p.id:
		Widgets.no_action(b)                                 # C2: zamontowaną część mówi pieczątka w zamówieniu
	else:
		b.text = "Fit to my gun" if p.id != "" else "Fit the factory part"

## Część, której drużyna nie ma: cena albo brakująca kwota z paskiem postępu (C3); znaleziona i ta z pracowni — następny krok ze słownika
## etapów (E2), np. „Do zlecenia · Zleć w pracowni · 2 próbki …”.
func _buy_action(id: String) -> void:
	var b := ui._action
	if Scrap.found.has(id) or Scrap.is_lab_part(id):
		b.text = Upgrades.stage_line(id, Upgrades.stage(id))
		b.disabled = true
		return
	var cost := Scrap.part_cost(id)
	b.disabled = Scrap.bank < cost
	b.text = tr("Unlock & fit · %d scrap · %d missing") % [cost, cost - Scrap.bank] if b.disabled and Scrap.enabled() else tr("Unlock & fit · %d scrap") % cost
	Widgets.act_ready(b, cost)

## Kafle gniazd (C4): zamontowana część, węzły opcji i kropka „nowe” przy nieoglądanej części; na końcu zestawy.
func _slot_tiles(p: GunPick) -> Array:
	var out: Array = []
	for s in _bench_slots():
		var slot := String(s)
		if slot == "preset":
			out.append({"id": slot, "name": tr("Sets"), "short": tr("Sets"), "fitted": tr("Factory"), "new": false, "nodes": []})
			continue
		var name := _slot_label(p.key, slot)
		var short := name
		if not Parts.SLOT_LABELS.has("%s:%s" % [p.key, slot]):
			short = {"stock": tr("Grip") if p.cur.is_melee() else tr("Stock"), "optic": tr("Sight")}.get(slot, name)
		var fitted := Profile.fitted(p.key, slot)
		out.append({"id": slot, "name": name, "short": short, "fitted": tr("Factory") if fitted == "" else Upgrades.part_name(fitted),
			"new": _has_new(Parts.in_slot(p.key, slot)), "nodes": _slot_nodes(p.key, slot)})
	return out

func _has_new(parts: Array) -> bool:
	return parts.any(func(part: Dictionary) -> bool: return Profile.is_new("part:" + String(part["id"])))

## Opcje wybranego gniazda: nazwa, etap, rola i cechy części albo stan zestawu.
func _option_records(p: GunPick) -> Array:
	var out: Array = []
	for i in p.ops.size():
		var o: Dictionary = p.ops[i]
		if String(o["slot"]) == ui._bench_slot:
			var rec := _set_record(p.key, o) if ui._bench_slot == "preset" else _part_record(p, String(o["id"]))
			rec["index"] = i
			out.append(rec)
	return out

func _set_record(key: String, o: Dictionary) -> Dictionary:
	var out := {"role": "", "traits": [], "new": false, "delta": []}
	var build := build_index(o)
	if build >= 0:
		var info := Upgrades.build_info(key, build)
		out["name"] = tr("Recommended · %s") % String(info["name"])
		out["fitted"] = bool(info["fitted"]) and bool(info["complete"])
		out["status"] = _build_status(info)
		return out
	var i := int(o["id"])
	out["name"] = tr("Set %d") % (i + 1)
	out["fitted"] = Profile.is_preset_fitted(key, i)
	out["status"] = tr("empty") if Profile.preset(key, i).is_empty() else (tr("fitted") if out["fitted"] else tr("saved"))
	return out

## Stan zalecanego zestawu: zamontowany, komplet albo „2/3” i koszt brakujących części.
func _build_status(info: Dictionary) -> String:
	if bool(info["fitted"]):
		return tr("fitted")
	if bool(info["complete"]):
		return tr("complete")
	return "%d/%d  ·  %s" % [(info["owned"] as Array).size(), (info["ids"] as Array).size(), Upgrades.cost_text(info)]

func _part_record(p: GunPick, id: String) -> Dictionary:
	var slot := ui._bench_slot
	var fitted := Profile.fitted(p.key, slot) == id
	var status := Upgrades.tag(id) if id != "" else (Upgrades.stage_word(Upgrades.Stage.FITTED) if fitted else "")      # E2: ten sam napis etapu wszędzie
	if id != "" and id == _first_pick():
		status = tr("RECOMMENDED · %d") % Scrap.part_cost(id)           # krótko: karta części jest wąska, pełna cena stoi na przycisku
	var out := _part_traits(p, slot, id)
	out.merge({"name": tr("Factory") if id == "" else Upgrades.part_name(id), "status": status, "fitted": fitted,
		"new": id != "" and Profile.is_new("part:" + id), "delta": [] if fitted else _part_delta(p, slot, id)})
	return out

## Lista broni: dostęp jednym słowem albo cena i kropka „nowe” przy broni z nieoglądaną częścią.
func _weapon_tiles(p: GunPick) -> Array:
	var out: Array = []
	for i in ui.LIST.size():
		var w := int(ui.LIST[i])
		var d := Weapons.def(w)
		var carried: bool = p.wc != null and p.wc.carries(w)
		var status := tr("%d scrap") % Scrap.price_of(w)
		if carried:
			status = tr("Carried")
		elif Scrap.is_unlocked(w):
			status = tr("Unlocked")
		elif Scrap.is_later(w):
			status = tr("Boss reward") if Scrap.is_gated(w) else tr("Later zone")
		out.append({"index": i, "name": String(d.name), "row": int(d.gun_row), "color": d.tracer_color, "status": status, "carried": carried,
			"selected": i == ui._sel, "new": _has_new(Parts.of(String(d.key)))})
	return out

## Pełne porównanie [V]: [parametr, teraz, po zatwierdzeniu, ocena −1 / 0 / 1].
func _compare_table(p: GunPick) -> Array:
	var now := _comparison_rows(p.cur) + _kit_rows(p, p.cur)
	var next := _comparison_rows(p.preview) + _kit_rows(p, p.preview) if p.preview != null else now
	var out: Array = []
	for i in now.size():
		var label := String(now[i][0])
		var text := String(next[i][1] if i < next.size() else now[i][1])
		out.append([label, now[i][1], text, _change_kind(label, p.cur, p.preview) if text != String(now[i][1]) else 0])
	return out

## Masa ekwipunku z bronią `d` w miejscu obecnej oraz bieg i hałas przy tej masie; nic, gdy gracz tej broni nie niesie.
func _kit_rows(p: GunPick, d: WeaponDefinition) -> Array:
	if p.wc == null or not p.wc.carries(p.w):
		return []
	var mass: float = p.wc.kit_mass() + (d.mass - p.cur.mass)
	var over := mass - Controller.mass_ref() if Settings.realistic_handling else 0.0
	var speed := clampf(1.0 - Controller.MASS_SPEED * over, Controller.MASS_SPEED_RANGE.x, Controller.MASS_SPEED_RANGE.y)
	var noise := clampf(1.0 + Controller.MASS_NOISE * over, Controller.MASS_NOISE_RANGE.x, Controller.MASS_NOISE_RANGE.y)
	return [[tr("Kit mass"), tr("%.2f kg") % mass], [tr("Run speed / noise"), "%+.1f%% / %+.1f%%" % [(speed - 1.0) * 100.0, (noise - 1.0) * 100.0]]]

## Nazwa opcji spod kursora w nagłówku zamówienia; "" — żadnej.
func _pick_name(p: GunPick) -> String:
	if p.slot == "":
		return ""
	if p.build >= 0:
		return tr("Recommended · %s") % Upgrades.build_name(p.key, p.build)
	if p.slot == "preset":
		return tr("Set %d") % (int(p.id) + 1)
	return tr("Factory") if p.id == "" else Upgrades.part_name(p.id)

## Opis na karcie ławy: przy części jedno zdanie z `full` (C3; całość pokazuje [V]), nad nim klasa wymiany i drobne minusy — masa, dobycie
## (D11, UPGRADES_CLARITY_PLAN.md E2).
func _bench_note(p: GunPick, full: String) -> String:
	if not p.is_part():
		return full
	var minor := Upgrades.trivial_text(Upgrades.part_changes(p.id))
	var out := Upgrades.trade_label(Upgrades.trade_class(p.id)) + ("  ·  " + tr("minor: %s") % minor if minor != "" else "") + "\n" + _lead(full)
	return out if GunModel.has_model(p.id) else out + "\n" + tr("Internal modification · compare its effects on the card.")

## Główne zmiany po zamontowaniu części `id` w gnieździe `slot` (karteczka przy części na filcu): do dwóch wierszy [parametr, różnica,
## ocena −1 / 0 / 1] — największy zysk i największy koszt względem obecnego montażu; [] — bez zmian w liczbach.
func _part_delta(p: GunPick, slot: String, id: String) -> Array:
	var choice := _fit_now(p.key)
	choice[slot] = id
	return _top_changes(Upgrades.without_trivial(Upgrades.changes(p.key, p.cur, _built_with(p.w, p.key, choice))))      # D11: drobne minusy zwinięte

## Wymiana lufy z rozłożoną bronią (STRIP_VIEW_PLAN.md E1): pod nową lufą dwie najważniejsze zmiany względem starej, pod starą — że schodzi.
func swap_notes(w: int, before: int, after: int) -> Dictionary:
	var wc = ui._local_wc()
	var ammo_type: int = wc.ammo_of(w) if wc != null else 0
	var key := String(Weapons.def(w).key)
	var a := Weapons.def_build(w, Weapons.build_of(ammo_type, before))
	var b := Weapons.def_build(w, Weapons.build_of(ammo_type, after))
	var rows: Array = []
	for c in _top_changes(Upgrades.without_trivial(Upgrades.changes(key, a, b))):
		var k := int(c[2])
		rows.append([("▲ " if k > 0 else ("▼ " if k < 0 else "")) + "%s %s" % [c[0], c[1]], UiTheme.OK if k > 0 else (UiTheme.DANGER if k < 0 else UiTheme.MUTED)])
	return {"new": rows, "old": [[tr("coming off"), UiTheme.MUTED]]}

## Największy zysk i największy koszt z listy `Upgrades.changes` jako [parametr, różnica, ocena]; bez ocen — pierwsza zmiana.
func _top_changes(changes: Array) -> Array:
	var out: Array = []
	for kind in [1, -1]:
		for c: Dictionary in changes:
			if int(c["kind"]) == kind:
				out.append([String(c["label"]), String(c["text"]), kind])
				break
	if out.is_empty() and not changes.is_empty():
		out.append([String(changes[0]["label"]), String(changes[0]["text"]), 0])
	return out

## Cecha części `id` (wiersz zamówienia, C1): co część robi sama, względem fabrycznej broni — {traits: największy zysk i koszt jak
## `_part_delta`, role: jedno słowo z największej korzyści (CELNOŚĆ, ZASIĘG…) wielkimi literami}. Względem obecnego montażu warianty
## jednego gniazda wyglądały tak samo (dominowało „zdjęcie” zamontowanej części), dlatego wiersz mówi o samej części, a zmianę
## po zamianie pokazują karta i karteczka na filcu. Fabryczna: brak cech i roli.
func _part_traits(p: GunPick, slot: String, id: String) -> Dictionary:
	if id == "":
		return {"traits": [], "role": ""}
	var changes := Upgrades.changes(p.key, _built_with(p.w, p.key, {}), _built_with(p.w, p.key, {slot: id}))
	var role := ""
	for c: Dictionary in changes:
		if int(c["kind"]) > 0 and String(c["role"]) != "":
			role = tr(String(c["role"])).to_upper()
			break
	return {"traits": _top_changes(Upgrades.without_trivial(changes)), "role": role}

## Definicja broni `w` z częściami `choice` (gniazdo → id) i obecnym nabojem gracza.
func _built_with(w: int, key: String, choice: Dictionary) -> WeaponDefinition:
	var wc = ui._local_wc()
	var ammo_type: int = wc.ammo_of(w) if wc != null else 0
	return Weapons.def_build(w, Weapons.build_of(ammo_type, Parts.encode(key, choice)))

## Jedno zdanie z opisu części (C3): nagłówek przed „:” i kompromis po ostatnim „;” („Dłuższa lufa — pistolet nie mieści się już
## w kaburze (+0,15 s dobycia)”); bez „:” — pierwsze zdanie. Liczby pokazują słupki, pełny opis — [V].
static func _lead(desc: String) -> String:
	var colon := desc.find(": ")
	if colon > 0:
		var rest := desc.substr(colon + 2)
		var semi := rest.rfind("; ")
		return desc.substr(0, colon) + (" — " + rest.substr(semi + 2) if semi >= 0 else "")
	var dot := desc.find(". ")
	return desc.substr(0, dot + 1) if dot > 0 else desc

## Kolor jest pomocniczy: korzyści i kompromisy mają również podpis. Mieszane zmiany pozostają neutralne.
func _change_kind(metric: String, before: RefCounted, after: RefCounted) -> int:
	for field in ui.PART_METRICS:
		if metric == tr(String(ui.PART_METRICS[field][0])):
			if field == "auto":
				return 0 # tryb ognia jest wyborem sposobu użycia
			var direction := -1.0 if Parts.LOWER_IS_BETTER.has(field) or field == "ammo_per_shot" else 1.0
			return int(signf((float(after.get(field)) - float(before.get(field))) * direction))
	if metric == tr("Damage"):
		var old_damage: float = before.blast_damage if before.kind == WeaponDefinition.Kind.LAUNCHER else before.damage * before.pellets
		var new_damage: float = after.blast_damage if after.kind == WeaponDefinition.Kind.LAUNCHER else after.damage * after.pellets
		return int(signf(new_damage - old_damage))
	var fields := {tr("Damage"): ["damage", 1], tr("Magazine"): ["mag", 1], tr("Noise"): ["n_max", -1],
		tr("Mass"): ["mass", -1], tr("Kit mass"): ["mass", -1], tr("Run speed / noise"): ["mass", -1],
		tr("Draw"): ["draw_time", -1], tr("Armour bypass"): ["armor_pen", 1]}
	if fields.has(metric):
		var spec: Array = fields[metric]
		return int(signf((float(after.get(spec[0])) - float(before.get(spec[0]))) * float(spec[1])))
	if metric == tr("Range") or metric == tr("Reach"):
		return int(signf(after.range_m() - before.range_m()))
	if metric == tr("Fire rate") or metric == tr("Swing rate"):
		return int(signf(after.rpm() - before.rpm()))
	if metric == tr("Reload"):
		return int(signf(before.full_reload_time() - after.full_reload_time()))
	if metric == tr("DPS"):
		return int(signf(after.dps() - before.dps()))
	var pairs := {tr("Spread"): ["jitter_deg", "spread_deg", -1], tr("Bloom"): ["bloom_per_shot", "bloom_max", -1],
		tr("Recoil"): ["cam_kick", "recoil", -1], tr("Penetration"): ["pen", "pierce", 1], tr("Heating"): ["barrel_heat", "heat_gain", -1]}
	if pairs.has(metric):
		var spec: Array = pairs[metric]
		var a := signf((float(after.get(spec[0])) - float(before.get(spec[0]))) * float(spec[2]))
		var b := signf((float(after.get(spec[1])) - float(before.get(spec[1]))) * float(spec[2]))
		return int(signf(a + b)) if a * b >= 0 else 0
	return 0

func _move_opt(d: int) -> void:
	if ui._mode == "bench":
		var ops = _options(int(ui.LIST[ui._sel]))
		var indices: Array = []
		for i in ops.size():
			if String(ops[i]["slot"]) == ui._bench_slot:
				indices.append(i)
		if not indices.is_empty():
			_pick_opt(int(indices[posmod(indices.find(ui._opt) + d, indices.size())]))
		return
	var n = _options(int(ui.LIST[ui._sel])).size()
	if n == 0:
		return
	ui._opt = posmod(ui._opt + d, n)
	Audio.play("ui_click", Audio.BUS_UI, -14.0)
	ui._refresh()
	_reveal_option()

func _pick_opt(i: int) -> void:
	var ops = _options(int(ui.LIST[ui._sel]))
	if i < 0 or i >= ops.size():
		return
	if i != ui._opt:
		Audio.play("ui_click", Audio.BUS_UI, -14.0)
	ui._opt = i
	ui._selection_revision += 1
	if ui._mode == "bench":
		ui._bench_slot = String(ops[i]["slot"])
	ui._refresh()
	_reveal_option()

## Nawigacja klawiszami/padem nie zostawia wybranej operacji poza przewijanym kadrem.
func _reveal_option() -> void:
	call_deferred("_reveal_current_option")

func _reveal_current_option() -> void:
	if not ui._open or ui._page != 0 or ui._mode == "bench":
		return
	var buttons = ui._d_tiers.get_children().filter(func(c: Node) -> bool: return c is Button)
	if ui._opt >= 0 and ui._opt < buttons.size():
		_ensure_arm_option_visible.call_deferred(buttons[ui._opt])

## Przebudowa części może odłączyć przycisk przed odroczonym przewinięciem fokusu.
func _ensure_arm_option_visible(button: Control) -> void:
	if not is_instance_valid(button) or not is_instance_valid(ui._arms_body):
		return
	var scroll := ui._arms_body.get_parent() as ScrollContainer
	if scroll != null and scroll.is_ancestor_of(button):
		scroll.ensure_control_visible(button)

func _move(d: int) -> void:
	var choices := _arms_list()
	var pos := choices.find(ui._sel)
	var next := pos + d
	if next < 0 or next >= choices.size():
		return
	var n := int(choices[next])
	if n < 0 or n >= ui.LIST.size():
		return
	ui._v_service._stop_clean()
	ui._sel = n
	ui._selection_revision += 1
	ui._bench_slot = ""
	(ui._arms_body.get_parent() as ScrollContainer).scroll_vertical = 0
	ui._opt = _first_part_opt()
	Audio.play("ui_click", Audio.BUS_UI, -14.0)
	ui._refresh()

func _select(i: int) -> void:
	if not _arms_list().has(i):
		return
	if i != ui._sel:
		Audio.play("ui_click", Audio.BUS_UI, -14.0)
		ui._v_service._stop_clean()
		ui._sel = i
		ui._selection_revision += 1
		ui._bench_slot = ""
		(ui._arms_body.get_parent() as ScrollContainer).scroll_vertical = 0
		ui._opt = _first_part_opt()
		ui._refresh()
		ui.soften(ui._workbench._middle if ui._mode == "bench" else ui._arms_detail)     # miękkie przejście do nowej broni
		return
	ui._refresh()

## Siatka i nawigacja korzystają z tej samej listy rzeczywistych opcji stanowiska.
func _arms_list() -> Array:
	var out: Array = []
	for i in ui.LIST.size():
		var w := int(ui.LIST[i])
		if ui._mode == "bench" or ui._mode == "locker" or not _options(w).is_empty():
			out.append(i)
	return out

func _initial_selection() -> int:
	var choices := _arms_list()
	if choices.is_empty():
		return 0
	if _first_pick() != "" and choices.has(ui.LIST.find(Weapons.M83)):
		return ui.LIST.find(Weapons.M83)
	var jobs: Array = Scrap.lathe if ui._mode == "lathe" else (Scrap.research if ui._mode == "lab" else [])
	if ui._mode == "lathe" and jobs.is_empty():
		jobs = Scrap.schematics.keys()
	for id in jobs:
		var w := Weapons.index_of(String(Parts.get_part(String(id)).get("weapon", "")))
		var i = ui.LIST.find(w)
		if choices.has(i):
			return i
	var remembered := int(ui._remembered.get(ui._mode, -1))
	if choices.has(remembered):
		return remembered
	var controller = ui._local_wc()
	if controller != null:
		var i = ui.LIST.find(controller.cur().id)
		if choices.has(i):
			return i
	for i in choices:
		if Scrap.is_unlocked(int(ui.LIST[int(i)])):
			return int(i)
	return int(choices[0])

## [ENTER] albo klik w przycisk akcji: opcja spod kursora.
func _act() -> void:
	ui._note_act()
	if _waiting():
		return
	var w: int = ui.LIST[ui._sel]
	if not Scrap.is_unlocked(w):                             # niekupioną broń pokazuje tylko ława
		ui._buying = w
		Scrap.request_buy(w)
		return
	var ops := _options(w)
	if ui._opt < 0 or ui._opt >= ops.size():
		return
	var o: Dictionary = ops[ui._opt]
	var slot := String(o["slot"])
	if slot == "service":
		ui._v_service.act(w, String(o["id"]))
	elif slot == "preset":
		_act_set(w, o)
	elif ui._mode == "bench":
		_act_part(w, slot, String(o["id"]))
	else:
		ui._v_lab.act(String(o["id"]))

## Zestaw pod kursorem: zalecany montuje to, co drużyna ma, zapisany — cały, pusty zapisuje obecny montaż.
func _act_set(w: int, o: Dictionary) -> void:
	var key := String(Weapons.def(w).key)
	var build := build_index(o)
	if build >= 0:
		_fit_build(w, key, build)
		return
	var i := int(o["id"])
	if Profile.preset(key, i).is_empty():
		_save_preset()
	elif Profile.is_preset_fitted(key, i):
		ui._say(tr("Set %d is already fitted.") % (i + 1), UiTheme.MUTED)
	else:
		var before := Profile.fit_code(w)
		var skipped := Profile.load_preset(key, i)
		ui._v_fx._success_fx(-6.0, false)
		if skipped == 0:
			ui._say(tr("Fitted set %d.") % (i + 1), UiTheme.OK)
		else:
			ui._say(tr("Fitted set %d — %d parts the squad no longer has stay as they were.") % [i + 1, skipped], UiTheme.MUTED)
		_present_committed(w, before)

## Część pod kursorem ławy: kupiona idzie na broń, inną zamawia drużyna — montuje ją dopiero odpowiedź serwera (`_on_part_result`).
func _act_part(w: int, slot: String, id: String) -> void:
	var key := String(Weapons.def(w).key)
	if id != "" and not Scrap.has_part(id):
		if Scrap.is_lab_part(id) and not Scrap.found.has(id):
			ui._say(tr("Special-weapon parts are researched at the lab upstairs."), UiTheme.MUTED)
			return
		ui._pending_part = {"id": id, "w": w, "fit": Profile.fit_code(w), "session": ui._session, "revision": ui._selection_revision}
		Scrap.request_part(id)
		if not ui._pending_part.is_empty():                  # u klienta: serwer jeszcze nie odpowiedział, karta pokazuje czekanie
			ui._refresh()
	elif Profile.fitted(key, slot) != id:
		var before := Profile.fit_code(w)
		Profile.set_fit(key, slot, id)
		ui._v_fx._success_fx(-6.0, false)
		ui._say(tr("Fitted: %s.") % (Upgrades.part_name(id) if id != "" else tr("factory part")), UiTheme.OK)
		_present_committed(w, before)

func _on_result(w: int, _ok: bool, reason: String) -> void:
	if ui._buying == w:
		ui._buying = -1
	if not ui._open:
		return
	var name := String(Weapons.def(w).name)
	match reason:
		"ok":
			ui._say(tr("%s unlocked — take it from the rack.") % name, UiTheme.OK)
			ui._v_fx._success_fx()
		"poor":
			ui._refuse_poor(Scrap.price_of(w))
		"owned":
			ui._say(tr("%s is already unlocked.") % name, UiTheme.MUTED)
		"later":
			ui._say("Not available yet — a later zone.", UiTheme.MUTED)
		"reward":
			ui._say("Defeat the Leech to unlock it.", UiTheme.MUTED)
		_:
			ui._refuse(reason)
	ui._refresh()

func _on_part_result(id: String, ok: bool, reason: String) -> void:
	var context: Dictionary = ui._pending_part.duplicate() if String(ui._pending_part.get("id", "")) == id else {}
	if not context.is_empty():
		ui._pending_part.clear()
	if not ui._open:
		return
	match reason:
		"ok":
			ui._say(tr("%s unlocked for the squad and fitted to your gun.") % Upgrades.part_name(id), UiTheme.OK)
			ui._v_fx._success_fx(-4.0, false)
		"poor":
			ui._refuse_poor(Scrap.part_cost(id))
		"owned":
			ui._say(tr("The squad already has %s.") % Upgrades.part_name(id), UiTheme.MUTED)
		"locked":
			ui._say("Unlock the weapon first.", UiTheme.MUTED)
		_:
			ui._refuse(reason)
	if ok and not context.is_empty() and int(context["session"]) == ui._session and int(context["revision"]) == ui._selection_revision and int(ui.LIST[ui._sel]) == int(context["w"]):
		_present_committed(int(context["w"]), int(context["fit"]))
	else:
		ui._refresh()

## Taśma sterowania ławy ARMS (workshop_ui.gd `_controls_hint` wybiera widok stanowiska). C4: tylko akcje, które teraz coś robią —
## część, gniazdo, broń, montaż (gdy przycisk akcji jest czynny), wyjście; oględziny i zakładki mają własne przyciski na karcie.
## STATION_UX_PLAN.md S1 (D5a): W / S część (lista wierszy), A / D gniazdo (kafle w rzędzie), 1 / 2 broń (przełącznik jak slot szafki).
func hint(pad: bool) -> String:
	var parts: Array = [StationKit.tape_entry("rows", tr("%s part") % (ui._cap("menu_up", pad) + " / " + ui._cap("menu_down", pad))),
		StationKit.tape_entry("tabs", tr("%s slot") % (ui._cap("menu_left", pad) + " / " + ui._cap("menu_right", pad))),
		StationKit.tape_entry("switch", tr("%s weapon") % (ui._cap("menu_slot_1", pad) + " / " + ui._cap("menu_slot_2", pad)))]
	if ui._action != null and ui._action.visible and not ui._action.disabled and ui._action.modulate.a > 0.5:
		parts.append(StationKit.tape_entry("act", tr("%s fit") % ui._cap("menu_accept", pad)))
	parts.append(StationKit.tape_entry("close", tr("%s close") % ui._cap("menu_back", pad)))
	return StationKit.tape_order(parts)

## Zakładka ARMS: kartka broni pod zakładkami teczki (konserwacja, pracownia, tokarka), ława rusznikarza i wspólny przycisk akcji pod nimi.
func _build_arms(root: VBoxContainer, body: HBoxContainer) -> void:
	ui._arms_paper = ui._v_fx._paper(_build_detail())
	ui._arms_paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(col)
	ui._v_service.build_tabs(col)
	col.add_child(ui._arms_paper)
	ui._workbench = GunsmithPanel.new()
	ui._workbench.custom_minimum_size = Vector2(440, 240)
	root.add_child(ui._workbench)
	ui._workbench.visible = false
	ui._workbench.weapon_selected.connect(_select)
	ui._workbench.slot_selected.connect(_pick_slot)
	ui._workbench.option_selected.connect(_pick_opt)
	ui._workbench.inspect_requested.connect(ui._inspect)
	ui._workbench.save_requested.connect(_save_current_preset)
	ui._action = Button.new()
	ui._action.focus_mode = Control.FOCUS_NONE
	ui._action.add_theme_font_size_override("font_size", 10)
	ui._action.add_theme_color_override("font_disabled_color", UiTheme.BONE_DIM)     # wyłączona akcja niesie podpowiedź („wybierz gniazdo”)
	ui._action.pressed.connect(ui._act)
	root.add_child(ui._action)
