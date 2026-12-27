extends RefCounted
## Zakładka ARMS (WORKSHOP_IMMERSION_PLAN.md R0.3): kafle broni, karta szczegółów z porównaniem, ława rusznikarza (GunsmithPanel —
## gniazda, części, zestawy) i papierowe wiersze karty. Wspólna dla ławy, konserwacji, pracowni i tokarki (MODE_PAGES — strona 0).
## Wydzielone z workshop_ui.gd bez zmiany zachowania, jak widoki z 1.7.420: stan panelu (kafle, etykiety, wybór) zostaje
## w workshop_ui.gd, tu jest budowa i wypełnianie; `ui` to panel. Po funkcje, z których korzysta panel, inne widoki albo testy,
## panel sięga funkcjami o tych samych nazwach.

const Actions := preload("res://scripts/actions.gd")
const Ammo := preload("res://scripts/ammo.gd")
const Codex := preload("res://scripts/codex.gd")
const Controller := preload("res://scripts/weapon_controller.gd")
const GunIcon := preload("res://scripts/gun_icon.gd")
const GunStage := preload("res://scripts/gun_stage.gd")
const CleanJob := preload("res://scripts/clean_job.gd")
const LabArt := preload("res://scripts/station_lab_art.gd")
const Parts := preload("res://scripts/parts.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const StationNoise := preload("res://scripts/station_noise.gd")
const Throwables := preload("res://scripts/throwables.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const WeaponDefinition := preload("res://scripts/weapon_def.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Widgets := preload("res://scripts/stations/station_widgets.gd")
const LATHE_BARS := 3                    ## tokarka (L2): tyle słupków „teraz → po” na karcie zlecenia
const GunsmithPanel := preload("res://scripts/gunsmith_panel.gd")

var ui                                   ## panel stanowisk (workshop_ui.gd): stan, kafle, etykiety

func _init(panel: Control) -> void:
	ui = panel

func _make_tile(w: int, idx: int) -> Widgets.Tile:
	var t := Widgets.Tile.new()
	t.weapon = w
	var ic := GunIcon.new()
	var d: RefCounted = Weapons.base_def(w)
	ic.plate = true
	ic.k = 0.3
	ic.set_gun(int(d.gun_row), d.tracer_color, Color.WHITE)
	_dress_tile(t, ic, String(d.name))
	_add_bar(t, Widgets.TierBar.new())
	t.pressed.connect(ui._select.bind(idx))
	return t

## Wspólna ramka kafla: style stanów, miniatura w polu po lewej, nazwa i (pusta) linia stanu. Wysoki kafel (wygląd) — obie linie wyśrodkowane.
func _dress_tile(t: Widgets.CardTile, icon: Control, title: String) -> void:
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.add_theme_stylebox_override(st, UiTheme.tile_box("hover" if st == "hover" else "normal"))
	icon.position = Vector2(4, 5)
	icon.size = Vector2(54, t.custom_minimum_size.y - 10.0)
	t.add_child(icon)
	t.icon_node = icon
	var mid = (t.custom_minimum_size.y - ui.TILE_H) * 0.5
	t.name_label = UiTheme.label(title, 10, UiTheme.TEXT)
	t.name_label.position = Vector2(64, 6.0 + mid)
	t.add_child(t.name_label)
	t.state_label = UiTheme.label("", 8, UiTheme.MUTED)
	t.state_label.position = Vector2(64, 25.0 + mid)
	t.add_child(t.state_label)

## Cena z monetą w linii stanu (zaopatrzenie).
func _add_price(t: Widgets.CardTile) -> void:
	t.coin = Widgets.Coin.new()
	t.coin.position = Vector2(64, 26)
	t.add_child(t.coin)
	t.price_label = UiTheme.label("", 10, ui.GOLD)
	t.price_label.position = Vector2(76, 23)
	t.add_child(t.price_label)

## Jedyny wskaźnik kafla: kropki przy prawej krawędzi.
func _add_bar(t: Widgets.CardTile, bar: Control) -> void:
	t.bar = bar
	t.add_child(bar)
	t.place_bar()

func _build_detail() -> Control:
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	v.add_theme_constant_override("separation", 4)
	ui._arms_detail = v
	ui._v_service.build_head(v)
	ui._cork = LabArt.CorkChain.new()                        # pracownia (ST-05): tablica korkowa z łańcuchem kroków
	ui._cork.visible = false
	v.add_child(ui._cork)
	ui._dossier_head = UiTheme.mono(UiTheme.ink("", 7, UiTheme.INK_MUTED))       # akta Obiektu 86 (sprzęt bunkra — cyrylica, D1a)
	ui._dossier_head.visible = false
	v.add_child(ui._dossier_head)
	ui._redacted = LabArt.Redacted.new()
	ui._redacted.color = UiTheme.INK
	ui._redacted.visible = false
	v.add_child(ui._redacted)
	ui._blueprint = LabArt.Blueprint.new()                   # tokarka (ST-06): rysunek części z drukarki zamiast sceny z bronią
	ui._blueprint.visible = false
	v.add_child(ui._blueprint)
	ui._d_stage = GunStage.new()
	ui._d_stage.custom_minimum_size = Vector2(0, 76)
	ui._d_stage.foley.connect(ui._station_sound)                 # dźwięki montażu (I4)
	v.add_child(ui._d_stage)
	ui._d_title = _ink_heading()
	v.add_child(ui._d_title)
	ui._d_tag = UiTheme.ink("", 8, UiTheme.INK_MUTED)
	v.add_child(ui._d_tag)
	ui._d_panel = VBoxContainer.new()
	ui._d_panel.add_theme_constant_override("separation", 3)
	v.add_child(ui._d_panel)
	ui._d_stats = GridContainer.new()
	ui._d_stats.columns = 4                                  # parametr | teraz | → po zmianie | korzyść / koszt
	ui._d_stats.add_theme_constant_override("h_separation", 10)
	ui._d_stats.add_theme_constant_override("v_separation", 1)
	v.add_child(ui._d_stats)
	v.add_child(_paper_rule())
	ui._d_tiers = VBoxContainer.new()
	ui._d_tiers.add_theme_constant_override("separation", 1)
	v.add_child(ui._d_tiers)
	ui._d_text = UiTheme.ink("", 8)
	ui._d_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui._d_text.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	v.add_child(ui._d_text)
	ui._action = Button.new()
	ui._action.focus_mode = Control.FOCUS_NONE
	ui._action.add_theme_font_size_override("font_size", 10)
	ui._action.add_theme_color_override("font_disabled_color", UiTheme.BONE_DIM)     # wyłączona akcja niesie podpowiedź („wybierz gniazdo”)
	ui._action.pressed.connect(ui._act)
	v.add_child(ui._action)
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

## Wiersz zalecanego zestawu: „ZALECANY · CISZA  ·  PBS-1, Magazynek RPK, Kolba AKMS” i stan (zamontowany / komplet / 2/3 · brakuje …).
func _build_row(key: String, bi: int) -> Array:
	var info := Upgrades.build_info(key, bi)
	var names: Array = (info["ids"] as Array).map(func(x) -> String: return Upgrades.short_name(String(x)))
	var text := tr("Recommended · %s") % String(info["name"]) + "  ·  " + ", ".join(names)
	if bool(info["fitted"]):
		return [text, tr("fitted"), UiTheme.INK_GAIN]
	if bool(info["complete"]):
		return [text, tr("complete"), UiTheme.INK_GAIN]
	return [text, "%d/%d  ·  %s" % [(info["owned"] as Array).size(), (info["ids"] as Array).size(),
		Upgrades.cost_text({"scrap": int(info["scrap"]), "samples": int(info["samples"])})], UiTheme.INK_PRICE]

## Zalecany zestaw: montuje części, które drużyna ma; pierwsza brakująca staje się celem postaci (E4) — jeden klawisz.
func _fit_build(w: int, key: String, bi: int) -> void:
	var info := Upgrades.build_info(key, bi)
	if bool(info["fitted"]) and bool(info["complete"]):
		ui._say(tr("Set %s is already fitted.") % String(info["name"]), UiTheme.MUTED)
		return
	var before := Profile.fit_code(w)
	for id in info["owned"]:
		var slot := String(Parts.get_part(String(id))["slot"])
		if Profile.fitted(key, slot) != String(id):
			Profile.set_fit(key, slot, String(id))
	var missing: Array = info["missing"]
	if not missing.is_empty() and Profile.target != String(missing[0]):
		Profile.set_target(String(missing[0]), "build")
	if missing.is_empty():
		ui._say(tr("Fitted set %s.") % String(info["name"]), UiTheme.OK)
	else:
		ui._say(tr("Fitted what the squad has · target: %s") % Upgrades.part_name(String(missing[0])), UiTheme.OK)
	ui._success_fx(-6.0, false)
	if Profile.fit_code(w) != before:
		ui._present_committed(w, before)
	else:
		ui._refresh()

## Słowo roli zamontowanego zestawu (nagłówek karty, E6 / P6): największy zysk względem fabrycznej broni; fabryczna — „fabryczna”.
func _fit_role(w: int, key: String, cur: RefCounted) -> String:
	if Profile.fit_code(w) == 0:
		return tr("factory")
	for c: Dictionary in _field_changes(key, _built_with(w, key, {}), cur):
		if int(c["kind"]) > 0 and String(c["role"]) != "" and String(c["role"]) != "special":
			return tr(String(c["role"])).to_upper()
	return ""

## Węzły opcji gniazda (E6, D7, wzór DRG): etap każdej opcji — fabryczna jako zamontowana albo gotowa, potem części gniazda.
func _slot_nodes(key: String, slot: String) -> Array:
	var out: Array = [Upgrades.Stage.FITTED if Profile.fitted(key, slot) == "" else Upgrades.Stage.OWNED]
	for p in Parts.in_slot(key, slot):
		out.append(Upgrades.stage(String(p["id"])))
	return out

## Stan wspólnej pracy, także gdy panel pokazuje inną broń.
## Tokarka (LATHE_CLARITY_PLAN.md D1–D2): zakładka SZLIFIERKA — ostrze kupionej broni białej (przy włączonym zużyciu); TOKARKA — części
## kupionej broni specjalnej. Niekupione bronie nie mają zakładki — liczy je jedna linijka pod wierszami części (`_lathe_more`).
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

## LATHE_CLARITY_PLAN.md L2: „teraz → po” na karcie zlecenia jako słupki C3 ławy (`gunsmith_panel.gd` `_present_bars`) — najwyżej
## LATHE_BARS największych zmian, „dłuższy = lepiej”; zmiana bez kierunku (tryb ognia) wpisem. Pełne porównanie zostaje na ławie.
func _lathe_bars(bars: Array) -> void:
	for ch in ui._d_stats.get_children():
		ui._d_stats.remove_child(ch)
		ch.free()
	ui._d_stats.columns = 1
	if bars.is_empty():
		return
	var legend := Widgets.Pen.typed("│ %s   ▬ %s   · %s" % [tr("now"), tr("after the swap"), tr("longer = better")], 7, UiTheme.INK_MUTED)
	legend.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	ui._d_stats.add_child(legend)
	for c: Dictionary in bars.slice(0, LATHE_BARS):
		var col := UiTheme.INK_GAIN if int(c["kind"]) > 0 else (UiTheme.INK_COST if int(c["kind"]) < 0 else UiTheme.INK)
		if bool(c.get("bool", false)):
			ui._d_stats.add_child(Widgets.FormRow.new(String(c["label"]), String(c["text"]), col))
			continue
		var fr: Vector2 = ui._workbench.bar_fracs(float(c["a"]), float(c["b"]), bool(c["lower"]))
		ui._d_stats.add_child(Widgets.CompareRow.new(String(c["label"]), fr.x, fr.y, String(c["text"]), col))

## D2: „+2 w późniejszej strefie · +1 do kupienia przy ławie” — bronie specjalne bez zakładki na tokarce; "" — wszystkie mają zakładkę.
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

func _queue_summary(skip_batches := false) -> String:
	var lines: Array[String] = []
	if Profile.target != "":                                     # E4: cel postaci pierwszym wierszem tablicy zadań
		lines.append(Upgrades.briefing_line(Profile.target))
	for entry in [[tr("Research"), Scrap.research], [tr("Machining"), Scrap.lathe]]:
		for id in entry[1]:
			lines.append(tr("%s: %s — after a successful mission") % [String(entry[0]), tr(String(Parts.get_part(String(id)).get("name", id)))])
	for id in Scrap.schematics:
		if not Scrap.lathe.has(id):                               # E2/E3: schemat ręczny albo w kolejce tokarki — etap ze słownika
			lines.append("%s: %s" % [tr(String(Parts.get_part(String(id)).get("name", id))), Upgrades.stage_line(String(id), Upgrades.stage(String(id)))])
	for kind in ([] if skip_batches else Scrap.orders):          # prasa pokazuje partie w swoich miejscach (_fill_press_queue)
		lines.append(tr("Batch: %s — after a successful mission") % tr(String(Throwables.KINDS[String(kind)]["name"])))
	for kind in Scrap.deliveries:
		var station := tr("PYROTECHNICS") if Scrap.supply_station(String(kind)) == "pyro_bench" else tr("RELOADING PRESS")
		lines.append(tr("Ready: %s · %d rounds — collect at %s") % [tr(String(Throwables.KINDS[String(kind)]["name"])), int(Scrap.deliveries[kind]), station])
	return "\n".join(lines)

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

## Wiersz z paskiem na papierowej karcie: etykieta, pasek, napis wartości.
func _paper_bar(label: String, frac: float, value: String, col: Color, cap := -1.0) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var l := UiTheme.ink(label, 9, UiTheme.INK_MUTED)
	l.custom_minimum_size.x = 84
	h.add_child(l)
	var bar := Widgets.PaperBar.new()
	bar.custom_minimum_size.x = 90
	bar.frac = frac
	bar.cap = cap
	bar.col = col
	h.add_child(bar)
	var v := UiTheme.ink(UiTheme.num_text(value), 9, col, HORIZONTAL_ALIGNMENT_RIGHT)
	v.custom_minimum_size.x = 100
	h.add_child(v)
	ui._d_panel.add_child(h)

## Część polecana na pierwszy zakup: dopóki drużyna nie ma żadnej, ława pokazuje jedną konkretną rzecz zamiast całego katalogu (WORKSHOP_PLAN.md §6). "" = nic nie polecamy.
func _first_pick() -> String:
	return ui.FIRST_PICK if ui._mode == "bench" and Scrap.parts.is_empty() and Scrap.is_unlocked(Weapons.M83) else ""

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
		var adv = ui._service_advice(int(ui.LIST[ui._sel]))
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
	ui._success_fx(-6.0)
	ui._say(tr("Current fit saved as set %d.") % (int(o["id"]) + 1), UiTheme.OK)
	ui._refresh()

## Krótki opis zestawu: nazwy części (bez fabrycznych), „factory", gdy same fabryczne, „—" dla pustego.
func _preset_summary(key: String, i: int) -> String:
	var p := Profile.preset(key, i)
	if p.is_empty():
		return "—"
	var names: Array = []
	for s in Parts.slots_of(key):
		var id := String(p.get(s, ""))
		if id != "":
			names.append(tr(String(Parts.get_part(id)["name"])))
	var txt := ", ".join(names) if not names.is_empty() else tr("factory")
	return txt if txt.length() <= 30 else txt.substr(0, 29) + "…"

func _refresh_tile(t: Widgets.Tile, selected: bool) -> void:
	var w := t.weapon
	var paper: bool = ui._mode == "lab"                      # pracownia: fiszki kartoteki na papierze (E4)
	t.set_paper(paper)
	(t.icon_node as GunIcon).plate = not paper
	t.bar.set("inked", paper)
	t.set_lit(selected)
	var unlocked := Scrap.is_unlocked(w)
	var later := Scrap.is_later(w)
	(t.icon_node as GunIcon).set_gun(int(Weapons.base_def(w).gun_row), Weapons.base_def(w).tracer_color, Color.WHITE if unlocked else Color(0.45, 0.5, 0.55))
	t.name_label.add_theme_color_override("font_color", (UiTheme.INK if unlocked else UiTheme.INK_MUTED) if paper
		else (UiTheme.ACCENT if selected else (UiTheme.TEXT if unlocked else UiTheme.MUTED)))
	t.bar.visible = false
	if t.marks != null:
		t.marks.visible = false                       # ikonki wymian tylko na stole konserwacji (włącza je gałąź „service” niżej)
	t.state_label.add_theme_color_override("font_color", UiTheme.INK_MUTED if paper else UiTheme.MUTED)
	# Kafle są tylko na stanowiskach pomocniczych (ława ma własny stojak): broń kupuje się wyłącznie przy ławie, więc bez ceny.
	# Linia stanu mówi to, co liczy się PRZY TYM stanowisku: stół konserwacji — stan, szlifierka — ostrze, reszta — odblokowane części.
	if unlocked:
		var key := String(Weapons.def(w).key)
		var melee: bool = Weapons.base_def(w).is_melee()
		var total := Parts.of(key).size()
		var owned := Scrap.parts_owned(w)
		if ui._mode == "service" and not melee:
			var cond := Profile.condition(key)
			t.state_label.text = (tr("Condition %d%%") % int(cond)).to_upper()
			t.state_label.add_theme_color_override("font_color", UiTheme.DANGER if cond < 70.0 else (ui.GOLD if cond < 95.0 else UiTheme.OK))
			# ikonki części do wymiany (lufa, sprężyny) w miejscu kropek części — na stole konserwacji kropek nie ma
			var tile := t as Widgets.Tile
			if tile != null:
				if tile.marks == null:
					tile.marks = Widgets.ServiceMarks.new()
					tile.marks.position = Vector2(ui.TILE_W - 6.0 - tile.marks.size.x, ui.TILE_H - 19.0)
					tile.add_child(tile.marks)
				for pid in Profile.WEAR_PARTS:
					var pw := Profile.part_wear(key, String(pid))
					var st := 0 if not (Weapons.def(w).can_jam() and Profile.service_due(key, String(pid))) else (2 if pw >= Profile.SERVICE_URGENT else 1)
					tile.marks.set(String(pid), st)
				tile.marks.visible = true
				tile.marks.queue_redraw()
		elif ui._mode == "lathe" and melee:
			t.state_label.text = (tr("Edge %d%%") % int(Profile.edge_of(key))).to_upper()
		else:
			t.state_label.text = tr("PARTS") if total > 0 else ""
			t.bar.visible = total > 0
			t.bar.set("level", owned)
			t.bar.set("total", total)
			t.bar.set("maxed", owned >= total)
			t.place_bar()
			t.bar.queue_redraw()
	elif later:
		t.state_label.text = tr("BOSS REWARD") if Scrap.is_gated(w) else tr("LATER ZONE")
	else:
		t.state_label.text = tr("BUY AT THE BENCH")

func _refresh_detail(w: int) -> void:
	# ława pokazuje broń na karcie `_workbench`, a karta pozostałych stanowisk jest wtedy schowana: jej wiersze powstawały co krok kursora
	# dla nikogo (ok. 16 ms na każdą zmianę części)
	var listed: bool = ui._mode != "bench"
	ui._service_skin(ui._mode in ["service", "lathe", "lab"])
	ui._v_service.sync_tabs()
	ui._action.disabled = false
	_act_state(ui._action, "", 0)
	var base: RefCounted = Weapons.base_def(w)
	var key := String(base.key)
	var unlocked := Scrap.is_unlocked(w)
	var ops := _options(w)
	ui._opt = clampi(ui._opt, -1 if ui._mode == "bench" else 0, maxi(ops.size() - 1, 0))
	var mine := Profile.fit_code(w)
	var controller = ui._local_wc()
	var ammo_type: int = controller.ammo_of(w) if controller != null else 0
	var cur: RefCounted = Weapons.def_build(w, Weapons.build_of(ammo_type, mine))
	# podgląd: broń z częścią spod kursora zamontowaną w jej gnieździe (reszta jak teraz)
	var preview: RefCounted = null
	var o: Dictionary = ops[ui._opt] if not ops.is_empty() and ui._opt >= 0 else {}
	if ui._mode == "bench" and not o.is_empty():
		ui._bench_slot = String(o["slot"])
	if unlocked and not o.is_empty() and String(o["id"]) != "" and not String(o["slot"]) in ["preset", "service"]:
		Profile.mark_seen("part:" + String(o["id"]))          # część pod kursorem jest obejrzana — kropka „nowe” gaśnie
	var pv_code := mine
	if unlocked and not o.is_empty():
		var choice := {}
		for s in Parts.slots_of(key):
			choice[s] = Profile.fitted(key, String(s))
		if build_index(o) >= 0:                                # zalecany zestaw: podgląd z częściami, które drużyna ma
			for bid in Upgrades.build_info(key, build_index(o))["owned"]:
				choice[String(Parts.get_part(String(bid))["slot"])] = String(bid)
		elif String(o["slot"]) == "preset":                      # zestaw: cała broń z tym zestawem (części, których drużyna nie ma, zostają jak są)
			var pset := Profile.preset(key, int(o["id"]))
			for s in pset:
				if String(pset[s]) == "" or Scrap.has_part(String(pset[s])):
					choice[s] = String(pset[s])
		else:
			choice[String(o["slot"])] = String(o["id"])
		pv_code = Parts.encode(key, choice)
		if pv_code != mine:
			preview = Weapons.def_build(w, Weapons.build_of(ammo_type, pv_code))
	# na ławie broń już z częścią spod kursora; ona (albo fabryczny element gniazda) świeci i jest wysunięta
	var hl_part := unlocked and not o.is_empty() and String(o["slot"]) != "preset" and String(o["slot"]) != "service"
	var hl_slot := String(o.get("slot", "")) if hl_part else ("barrel" if unlocked and not o.is_empty() and String(o["id"]) == "barrel" else "")
	(ui._d_stage as GunStage).show_gun(w, Parts.decode(key, pv_code), String(o.get("id", "")) if hl_part else "", hl_slot, not unlocked)
	(ui._d_stage as GunStage).set_dirt((1.0 - Profile.condition(key) / 100.0) if unlocked and not base.is_melee() else 0.0)   # brud wg stanu broni (W2)
	ui._d_title.text = String(base.name)
	var tag := tr(Codex._slot_name(base))
	if unlocked and not Parts.of(key).is_empty():
		tag += tr("  ·  UNLOCKED %d / %d") % [Scrap.parts_owned(w), Parts.of(key).size()]
		tag += tr("  ·  FITTED %d") % Parts.decode(key, mine).size()
	elif not unlocked:
		tag += tr("  ·  LOCKED")
	if unlocked and Profile.kills(key) > 0:
		tag += tr("  ·  KILLS %d") % Profile.kills(key)                    # historia broni (etap 5b)
	if unlocked:
		# wprawa (etap 5a): stopień i punkty do następnego
		var ml := Profile.mastery_level(key)
		var mp := Profile.mastery_points(key)
		if ml < Profile.MASTERY_XP.size() - 1:
			tag += tr("  ·  MASTERY %s  (%d / %d)") % [["0", "I", "II", "III", "IV", "V"][ml], mp, int(Profile.MASTERY_XP[ml + 1])]
		else:
			tag += tr("  ·  MASTERY %s") % ["0", "I", "II", "III", "IV", "V"][ml]
	if ui._mode == "bench" and Settings.realistic_handling:
		var lp = ui._local_wc()
		if lp != null:
			var km: float = lp.kit_mass()
			tag += UiTheme.num_text(tr("  ·  KIT %.1f kg  (run noise %+d%%)") % [km, int(round((lp.mass_noise_mult() - 1.0) * 100.0))])   # masa ekwipunku (W5)
	if cur.uses_ammo() and Ammo.name_of(String(cur.caliber), ammo_type) != "":         # ogniwo LR-7 nie ma nazwy naboju
		tag += tr("  ·  AMMO %s") % Ammo.name_of(String(cur.caliber), ammo_type)
	ui._d_tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ui._d_tag.custom_minimum_size.x = ui.DETAIL_W
	ui._d_tag.text = tag
	var jobs := _queue_summary()
	if jobs != "":
		ui._d_tag.text += "\n" + jobs
	# statystyki: broń, jaką masz teraz, i ta sama z częścią spod kursora (złote wartości — zmiany względem bieżącego montażu)
	var now_rows: Array = _comparison_rows(cur)
	var next_rows: Array = _comparison_rows(preview) if preview != null else []
	if next_rows.is_empty():
		next_rows = now_rows.duplicate(true)
	if controller != null and controller.carries(w):
		var km: float = controller.kit_mass()
		var next_mass: float = km + (preview.mass - cur.mass if preview != null else 0.0)
		now_rows.append([tr("Kit mass"), tr("%.2f kg") % km])
		next_rows.append([tr("Kit mass"), tr("%.2f kg") % next_mass])
		var speed: float = clampf(1.0 - Controller.MASS_SPEED * (next_mass - Controller.mass_ref()), Controller.MASS_SPEED_RANGE.x, Controller.MASS_SPEED_RANGE.y) if Settings.realistic_handling else 1.0
		var noise: float = clampf(1.0 + Controller.MASS_NOISE * (next_mass - Controller.mass_ref()), Controller.MASS_NOISE_RANGE.x, Controller.MASS_NOISE_RANGE.y) if Settings.realistic_handling else 1.0
		now_rows.append([tr("Run speed / noise"), "%+.1f%% / %+.1f%%" % [(controller.mass_speed_mult() - 1.0) * 100.0, (controller.mass_noise_mult() - 1.0) * 100.0]])
		next_rows.append([tr("Run speed / noise"), "%+.1f%% / %+.1f%%" % [(speed - 1.0) * 100.0, (noise - 1.0) * 100.0]])
	for ch in ui._d_stats.get_children():
		ui._d_stats.remove_child(ch)
		ch.free()
	for i in (now_rows.size() if listed else 0):
		var r: Array = now_rows[i]
		# Podgląd części/zestawu zaczyna od rzeczywistych zmian. Pełna karta jest widoczna bez zmiany montażu.
		if preview != null and i < next_rows.size() and String(next_rows[i][1]) == String(r[1]):
			continue
		ui._d_stats.add_child(UiTheme.ink(String(r[0]), 9, UiTheme.INK_MUTED))
		ui._d_stats.add_child(UiTheme.ink(UiTheme.num_text(String(r[1])), 9))
		# zmiana: nowa wartość i słowna ocena („korzyść” / „koszt” — od 1.7.460; kompromisem jest cała część, nie jeden parametr) — kolor tylko ją wzmacnia. Strzałka „→” nie ocenia: więcej
		# nie zawsze znaczy lepiej (masa, grzanie), więc ↑ / ↓ myliłyby kierunek liczby z oceną.
		var nv := ""
		var verdict := ""
		var kind := 0
		if i < next_rows.size() and String(next_rows[i][1]) != String(r[1]):
			kind = _change_kind(String(r[0]), cur, preview) if preview != null else 0
			nv = "→ %s" % String(next_rows[i][1])
			verdict = tr("Gain") if kind > 0 else (tr("Cost") if kind < 0 else "")
		var col := UiTheme.INK_GAIN if kind > 0 else (UiTheme.INK_COST if kind < 0 else UiTheme.INK)
		ui._d_stats.add_child(UiTheme.ink(UiTheme.num_text(nv), 9, col))
		ui._d_stats.add_child(UiTheme.ink(verdict.to_lower(), 7, col))
	ui._d_stats.columns = 4
	if ui._mode in ["lathe", "lab"] and preview != null and not base.is_melee():          # pracownia (LAB_CLARITY_PLAN.md D4) jak tokarka
		_lathe_bars(_field_changes(key, cur, preview))
	ui._clear_children(ui._d_panel)
	if unlocked and (ui._mode == "service" or (ui._mode == "lathe" and base.is_melee())):          # szlifierka: pasek ostrza
		ui._clear_children(ui._d_stats)                         # przy czyszczeniu liczy się stan i zużycie, nie 22 parametry balistyczne
		ui._fill_service_panel(base, cur)
	elif (ui._mode == "lab" or ui._mode == "lathe") and not o.is_empty() and String(o["slot"]) != "service":
		ui._fill_lab_chain(key, String(o["slot"]), String(o["id"]))
	# części w gniazdach: nagłówek gniazda, element fabryczny i części (zamontowana — zielona, odblokowana — atrament, do kupienia — z ceną)
	for ch in ui._d_tiers.get_children():
		ui._d_tiers.remove_child(ch)
		ch.queue_free()                  # wiersz może właśnie obsługiwać swoje kliknięcie (_pick_opt) — natychmiastowe free() jest wtedy błędem
	var last_slot := ""
	for i in (ops.size() if listed else 0):
		var op: Dictionary = ops[i]
		var slot := String(op["slot"])
		if slot != last_slot and ui._mode not in ["lathe", "lab"]:         # L2: tokarka i pracownia — gniazdo w wierszu części (karta krótsza o nagłówki)
			last_slot = slot
			var head_txt := tr("Service") if slot == "service" else (tr("Sets") if slot == "preset" else _slot_label(String(Weapons.def(int(ui.LIST[ui._sel])).key), slot))
			ui._d_tiers.add_child(UiTheme.ink(head_txt.to_upper(), 7, UiTheme.INK_MUTED))
		if build_index(op) >= 0:
			var brow := _build_row(key, build_index(op))
			_tier_row(i, String(brow[0]), String(brow[1]), brow[2])
			continue
		if slot == "preset":
			var pi := int(op["id"])
			var pfit := Profile.is_preset_fitted(key, pi)
			_tier_row(i, tr("Set %d  ·  %s") % [pi + 1, _preset_summary(key, pi)],
				tr("empty") if Profile.preset(key, pi).is_empty() else (tr("fitted") if pfit else tr("saved")), UiTheme.INK_GAIN if pfit else UiTheme.INK)
			continue
		if slot == "service":
			var cc := Profile.clean_time(key)
			var sid := String(op["id"])
			var pw := Profile.part_wear(key, sid) if sid != "clean" else 0.0
			var due := (cc > 0.0) if sid == "clean" else Profile.service_due(key, sid)
			var cap := Profile.clean_cap(key)
			if sid == "sharpen":
				var st := Profile.sharpen_time(key)
				_tier_row(i, tr("Sharpen  ·  edge %d%%") % int(Profile.edge_of(key)), tr("%d s") % ceili(st) if st > 0.0 else tr("sharp"), UiTheme.INK_COST if st > 0.0 else UiTheme.INK_GAIN)
			elif sid == "clean":
				var ctxt := (tr("Clean  ·  condition %d%%") % int(Profile.condition(key))) if cap >= 99.5 else (tr("Clean  ·  condition %d%% (max %d%%)") % [int(Profile.condition(key)), int(cap)])
				_tier_row(i, ctxt, tr("%d s") % ceili(cc) if cc > 0.0 else tr("clean"), UiTheme.INK_COST if due else UiTheme.INK_GAIN)
			else:
				var pname := tr("Barrel") if sid == "barrel" else tr("Springs")
				# poniżej progu bez ceny (nie da się wymienić), od progu cena, od SERVICE_URGENT cena w kolorze kosztu
				var ptail := tr("%d scrap") % int(Scrap.SERVICE_COST[sid]) if due else (tr("like new") if pw < 0.5 else tr("from %d%%") % int(Profile.SERVICE_DUE))
				var pcol := (UiTheme.INK_COST if pw >= Profile.SERVICE_URGENT else UiTheme.INK_PRICE) if due else (UiTheme.INK_GAIN if pw < 0.5 else UiTheme.INK_MUTED)
				_tier_row(i, tr("%s  ·  worn %d%%") % [pname, int(pw)], ptail, pcol)
			continue
		var id := String(op["id"])
		var nm := tr("Factory") if id == "" else tr(String(Parts.get_part(id)["name"]))
		# E2 (UPGRADES_CLARITY_PLAN.md P2): jeden stan na wiersz z `Upgrades` — ten sam napis etapu na ławie, w pracowni, przy tokarce,
		# w teczce ROZWÓJ i w szafie strzelnicy (dawniej każde stanowisko miało własne słowa: „researched · on the lathe”, „lab”, „known”)
		var tl := _stage_tail(key, slot, id)
		if ui._mode in ["lathe", "lab"]:
			_tier_row(i, "%s: %s" % [_slot_label(key, slot), nm], String(tl[0]), tl[1])
			continue
		_tier_row(i, nm, String(tl[0]), tl[1])
	if (ui._mode == "lab" or (ui._mode == "lathe" and not ui._grind)) and _lathe_more() != "":
		ui._d_tiers.add_child(UiTheme.ink(_lathe_more(), 7, UiTheme.INK_MUTED))
	var notes: Array = Codex.WEAPON_TEXT.get(key, ["", ""])
	var desc := Actions.fmt(tr(String(notes[0])))
	if unlocked and not o.is_empty() and build_index(o) >= 0:
		desc = tr("Recommended set: one role word, parts that work together. %s fits what the squad has; the first missing part becomes your target.") % \
			ui._menu_key("menu_accept", Actions.pad_mode)
	elif unlocked and not o.is_empty() and String(o["slot"]) == "preset":
		desc = tr("Your saved sets of parts for this gun (only yours — the squad shares the unlocks, not the build). %s fits the set, %s saves your current fit over it.") % [
			ui._menu_key("menu_accept", Actions.pad_mode), ui._menu_key("menu_alt", Actions.pad_mode)]
	elif unlocked and not o.is_empty() and String(o["slot"]) == "service" and String(o["id"]) == "barrel":
		desc = tr("Every shot wears the bore, a hot one three times faster — a worn barrel spreads wider.")     # K3: jedno zdanie; liczby stoją w wierszu
	elif unlocked and not o.is_empty() and String(o["slot"]) == "service" and String(o["id"]) == "sharpen":
		desc = tr("Every swing dulls the edge; a dull blade hurts less.")
	elif unlocked and not o.is_empty() and String(o["slot"]) == "service" and String(o["id"]) == "springs":
		desc = tr("Springs tire with every shot; tired ones keep cleaning from restoring the gun fully.")
	elif unlocked and not o.is_empty() and String(o["slot"]) == "service":
		desc = tr("No scrap, only time. Every shot fouls the gun — faster when hot or suppressed.")
	elif unlocked and not o.is_empty() and String(o["id"]) != "":
		desc = tr(String(Parts.get_part(String(o["id"]))["desc"]))
	elif unlocked and not o.is_empty():
		desc = tr("Factory part: no gain, no cost.")
	ui._d_text.text = desc
	# przycisk akcji
	if not unlocked and Scrap.is_later(w):
		ui._action.text = "Reward for the Leech" if Scrap.is_gated(w) else "Available in a later zone"
		_act_state(ui._action, "wait", 0)
	elif not unlocked:
		ui._action.text = tr("Buy it at the workshop bench") if ui._mode in ["service", "lab", "lathe"] else tr("Buy  ·  %d scrap") % Scrap.price_of(w)
		_act_state(ui._action, "wait" if ui._mode in ["service", "lab", "lathe"] else "ready", 0 if ui._mode in ["service", "lab", "lathe"] else Scrap.price_of(w))
	elif o.is_empty():
		ui._action.text = tr("Nothing to service") if ui._mode == "service" else (tr("Nothing to research — not a special weapon") if ui._mode == "lab" else (tr("Nothing for the lathe") if ui._mode == "lathe" else "No parts for this weapon"))
		_act_state(ui._action, "wait", 0)
	elif build_index(o) >= 0:
		var binfo := Upgrades.build_info(key, build_index(o))
		var bmiss: Array = binfo["missing"]
		if bool(binfo["fitted"]) and bmiss.is_empty():
			ui._action.text = tr("Set %s fitted") % String(binfo["name"])
			ui._action.disabled = true
		elif bmiss.is_empty():
			ui._action.text = tr("Fit set %s") % String(binfo["name"])
			_act_state(ui._action, "ready", 0)
		else:
			ui._action.text = tr("Fit what you have · target: %s") % Upgrades.short_name(String(bmiss[0]))
			_act_state(ui._action, "ready", 0)
	elif String(o["slot"]) == "preset":
		var api := int(o["id"])
		if Profile.preset(key, api).is_empty():
			ui._action.text = tr("Save current fit as set %d") % (api + 1)
		elif Profile.is_preset_fitted(key, api):
			ui._action.text = tr("Set %d fitted  ·  %s overwrite") % [api + 1, ui._menu_key("menu_alt", Actions.pad_mode)]
		else:
			ui._action.text = tr("Fit set %d  ·  %s overwrite") % [api + 1, ui._menu_key("menu_alt", Actions.pad_mode)]
	elif String(o["slot"]) == "service" and String(o["id"]) == "sharpen":
		var stime := Profile.sharpen_time(key)
		if ui._clean_w == w:
			ui._action.text = tr("Sharpening…  %d%%  (again to stop)") % int(100.0 * ui._clean_t / maxf(0.01, ui._clean_total))
			_act_state(ui._action, "busy", 0)
		else:
			ui._action.text = tr("Sharpen  ·  %d s") % ceili(stime) if stime > 0.0 else tr("Already sharp")
			_act_state(ui._action, "wait" if stime <= 0.0 else "ready", 0)
	elif String(o["slot"]) == "service" and String(o["id"]) in Profile.WEAR_PARTS:
		# skutek wymiany w liczbach (lufa: rozrzut, sprężyny: granica czyszczenia); poniżej progu przycisk wygaszony z progiem
		var sid2 := String(o["id"])
		var pw2 := Profile.part_wear(key, sid2)
		if not Profile.service_due(key, sid2):
			ui._action.text = tr("Like new") if pw2 < 0.5 else tr("Still serviceable  ·  replace from %d%% wear") % int(Profile.SERVICE_DUE)
			_act_state(ui._action, "wait", 0)
			ui._action.disabled = true
		else:
			# K3: skutek stoi w wierszu czynności — przycisk mówi, co zrobi i ile kosztuje; przy braku złomu ile brakuje (pasek: `present`)
			var cost2 := int(Scrap.SERVICE_COST[sid2])
			if Scrap.enabled() and Scrap.bank < cost2:
				ui._action.text = (tr("Replace barrel  ·  %d scrap  ·  %d missing") if sid2 == "barrel" else tr("Replace springs  ·  %d scrap  ·  %d missing")) % [cost2, cost2 - Scrap.bank]
			else:
				ui._action.text = (tr("Replace barrel  ·  %d scrap") if sid2 == "barrel" else tr("Replace springs  ·  %d scrap")) % cost2
			_act_state(ui._action, "ready", cost2)
	elif String(o["slot"]) == "service":
		var ctime := Profile.clean_time(key)
		if ui._clean_w == w:
			ui._action.text = tr("Cleaning…  %d%%  (again to stop)") % int(100.0 * ui._clean_t / maxf(0.01, ui._clean_total))
			_act_state(ui._action, "busy", 0)
		else:
			ui._action.text = tr("Clean  ·  %d s") % ceili(ctime) if ctime > 0.0 else tr("Already clean")
			_act_state(ui._action, "wait" if ctime <= 0.0 else "ready", 0)
	else:
		var id2 := String(o["id"])
		if ui._mode == "lathe":
			if Scrap.has_part(id2):
				ui._action.text = tr("Made  ·  fit it at the bench")
				_act_state(ui._action, "wait", 0)
			elif Scrap.lathe.has(id2):
				ui._action.text = tr("On the lathe  ·  ready after the mission")
				_act_state(ui._action, "wait", 0)                  # L2: mówi to pieczątka PRZYJĘTO i wiersz części — bez przycisku
			elif Scrap.chain_has(id2) or Scrap.research.has(id2):
				var qs := Upgrades.state(id2)                        # E3: zlecenie łączone w toku — tokarka weźmie schemat sama
				ui._action.text = "%s  ·  %s" % [Upgrades.stage_word(int(qs["stage"])), String(qs["next"])]
				_act_state(ui._action, "wait", 0)
			elif not Scrap.schematics.has(id2):
				ui._action.text = tr("No schematic  ·  order it at the lab")
				_act_state(ui._action, "wait", 0)
			elif Scrap.lathe.size() >= Scrap.LATHE_SLOTS:
				ui._action.text = tr("Queue for the lathe  ·  %d scrap") % Scrap.machine_price(id2)      # E3: pełna tokarka — kolejka opłacona z góry
				_act_state(ui._action, "ready", Scrap.machine_price(id2))
			else:
				ui._action.text = tr("Machine  ·  %d scrap  ·  ready after the mission") % Scrap.machine_price(id2)
				_act_state(ui._action, "ready", Scrap.machine_price(id2))
		elif ui._mode == "lab":
			# E3 (UPGRADES_CLARITY_PLAN.md P3, D3): jedno zlecenie całości — badanie i toczenie płacone raz, część po dwóch misjach; poza
			# etapem DO ZLECENIA przycisk mówi etap i następny krok ze słownika (P1: bez przycisku, mówi to wiersz części i taca w świecie)
			var ls := Upgrades.state(id2)
			var lst := int(ls["stage"])
			if lst == Upgrades.Stage.ORDER and Scrap.research.size() >= Scrap.LAB_SLOTS:
				ui._action.text = tr_n("The lab is busy  ·  %d project per mission", "The lab is busy  ·  %d projects per mission", Scrap.LAB_SLOTS) % Scrap.LAB_SLOTS
				_act_state(ui._action, "busy", 0)
			elif lst == Upgrades.Stage.ORDER:
				ui._action.text = tr("Order the part  ·  %s") % Upgrades.cost_text(Upgrades.total_cost(id2))
				_act_state(ui._action, "ready", int(ls["scrap"]))
			else:
				ui._action.text = "%s  ·  %s" % [Upgrades.stage_word(lst), String(ls["next"])]
				_act_state(ui._action, "wait", 0)
		elif id2 != "" and not Scrap.has_part(id2) and Scrap.is_lab_part(id2) and not Scrap.found.has(id2):
			ui._action.text = tr("Research it at the lab")
			_act_state(ui._action, "wait", 0)
		elif id2 != "" and not Scrap.has_part(id2):
			ui._action.text = tr("Buy part  ·  %d scrap") % Scrap.part_cost(id2)
			_act_state(ui._action, "ready", Scrap.part_cost(id2))
		elif Profile.fitted(key, String(o["slot"])) == id2:
			ui._action.text = "Fitted"
			_act_state(ui._action, "wait", 0)
		else:
			ui._action.text = "Fit to my gun" if id2 != "" else "Fit the factory part"
	ui._action.modulate.a = 1.0                          # _present_bench chowa przycisk przy zamontowanej części (C2)
	_scrap_progress(ui._action, -1.0)                    # i pokazuje postęp złomu przy brakującym (C3)
	ui._v_service.present(w)                             # konserwacja: sprawna broń — pieczątka bez przycisku (SERVICE_CLARITY_PLAN.md K2)
	if ui._mode == "bench":
		_present_bench(w, cur, preview, now_rows, next_rows, ops, o)
	ui._dress_lab_lathe(w, o)
	ui._card.reset_size()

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
			ui._pick_opt(i)
			return

func _move_slot(direction: int) -> void:
	var slots := _bench_slots()
	if slots.is_empty():
		return
	_pick_slot(String(slots[posmod(slots.find(ui._bench_slot) + direction, slots.size())]))

func _save_current_preset() -> void:
	if not ui._pending_part.is_empty() or ui._buying >= 0:
		return
	if ui._bench_slot != "preset":
		_pick_slot("preset")
		ui._say(tr("Choose a set, then save your current fit."), UiTheme.TEXT)
		return
	_save_preset()

## Zatwierdzony montaż na ławie: broń palna — w świecie, w broni w imadle (SERVICE_WORK_PLAN.md E5, workshop_ui.gd `_start_mount`); broń
## biała i „Reduce effects” — animacja wg gniazda w podglądzie (I4). Dźwięk przedmiotu gra animacja; bez niej (inna strona) — od razu.
## Napis „Zamontowano” i pieczątka czekają do końca montażu (każdy klawisz go kończy).
func _present_committed(w: int, before: int) -> void:
	var key := String(Weapons.def(w).key)
	var after := Profile.fit_code(w)
	var stage: GunStage = ui._workbench.stage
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

func _present_bench(w: int, cur: RefCounted, preview: RefCounted, now_rows: Array, next_rows: Array, ops: Array, selected: Dictionary) -> void:
	var key := String(cur.key)
	if ui._mount_w < 0 and ui._page == 0:                    # E5 / B1: broń wybrana na karcie stoi w imadle (także biała i niekupiona)
		ui._set_act(CleanJob.gun_act(w))
	var unlocked := Scrap.is_unlocked(w)
	var slots: Array = []
	for slot in _bench_slots():
		var fitted := Profile.fitted(key, String(slot))
		var name := tr("Sets") if slot == "preset" else _slot_label(key, String(slot))
		var short_name: String = name if Parts.SLOT_LABELS.has("%s:%s" % [key, slot]) or slot == "feed" else {"stock": tr("Grip") if cur.is_melee() else tr("Stock"), "optic": tr("Sight"), "preset": tr("Sets")}.get(slot, name)
		# C4: kafel gniazda — ile części kupionych (fabryczna się liczy) na ile wszystkich, kropka „nowe” przy nieoglądanej części
		var in_slot: Array = Parts.in_slot(key, String(slot)) if slot != "preset" else []
		var owned := 1 + in_slot.filter(func(pp: Dictionary) -> bool: return Scrap.has_part(String(pp["id"]))).size()
		slots.append({"id": slot, "name": name, "short": short_name,
			"fitted": tr("Factory") if fitted == "" else tr(String(Parts.get_part(fitted)["name"])),
			"owned": owned if slot != "preset" else 0, "total": in_slot.size() + 1 if slot != "preset" else 0,
			"new": in_slot.any(func(pp: Dictionary) -> bool: return Profile.is_new("part:" + String(pp["id"]))),
			"nodes": _slot_nodes(key, String(slot)) if slot != "preset" else []})
	if ui._bench_slot == "" and not slots.is_empty():
		ui._bench_slot = String(slots[0]["id"])
	var records: Array = []
	for i in ops.size():
		var op: Dictionary = ops[i]
		if String(op["slot"]) != ui._bench_slot:
			continue
		var id := String(op["id"])
		var name := tr("Factory") if id == "" else tr(String(Parts.get_part(id).get("name", id)))
		var fitted := Profile.fitted(key, String(op["slot"])) == id
		var status := String(_stage_tail(key, String(op["slot"]), id)[0]) if String(op["slot"]) != "preset" else ""
		if build_index(op) >= 0:
			var bif := Upgrades.build_info(key, build_index(op))
			name = tr("Recommended · %s") % String(bif["name"])
			fitted = bool(bif["fitted"]) and bool(bif["complete"])
			status = String(_build_row(key, build_index(op))[1])
		elif String(op["slot"]) == "preset":
			name = tr("Set %d") % (int(id) + 1)
			fitted = Profile.is_preset_fitted(key, int(id))
			status = tr("empty") if Profile.preset(key, int(id)).is_empty() else (tr("fitted") if fitted else tr("saved"))
		if id != "" and id == _first_pick():
			status = tr("RECOMMENDED · %d") % Scrap.part_cost(id)           # krótko: karta części jest wąska, pełna cena stoi na przycisku
		var delta := _part_delta(w, cur, String(op["slot"]), id) if String(op["slot"]) != "preset" and not fitted else []
		var tr_info := _part_traits(w, key, String(op["slot"]), id) if String(op["slot"]) != "preset" else {"traits": [], "role": ""}
		records.append({"index": i, "name": name, "status": status, "fitted": fitted, "role": tr_info["role"], "traits": tr_info["traits"],
			"new": id != "" and String(op["slot"]) != "preset" and Profile.is_new("part:" + id), "delta": delta})
	var weapons: Array = []
	var wc = ui._local_wc()
	for i in ui.LIST.size():
		var wid := int(ui.LIST[i])
		var definition: RefCounted = Weapons.base_def(wid)
		var carried: bool = wc != null and wc.carries(wid)
		var status := tr("Carried") if carried else (tr("Unlocked") if Scrap.is_unlocked(wid) else (tr("Boss reward") if Scrap.is_gated(wid) else (tr("Later zone") if Scrap.is_later(wid) else tr("%d scrap") % Scrap.price_of(wid))))
		var fresh := Parts.of(String(definition.key)).any(func(pp: Dictionary) -> bool: return Profile.is_new("part:" + String(pp["id"])))
		weapons.append({"index": i, "name": String(definition.name), "row": int(definition.gun_row), "color": definition.tracer_color,
			"status": status, "carried": carried, "selected": i == ui._sel, "new": fresh})
	var rows: Array = []
	for i in now_rows.size():
		var next_text: String = next_rows[i][1] if i < next_rows.size() else now_rows[i][1]
		rows.append([now_rows[i][0], now_rows[i][1], next_text,
			_change_kind(String(now_rows[i][0]), cur, preview) if preview != null and next_text != String(now_rows[i][1]) else 0])
	var part_name := ""
	var id := String(selected.get("id", ""))
	if not selected.is_empty():
		if build_index(selected) >= 0:
			part_name = tr("Recommended · %s") % Upgrades.build_name(key, build_index(selected))
		else:
			part_name = tr("Set %d") % (int(id) + 1) if String(selected["slot"]) == "preset" else (tr("Factory") if id == "" else tr(String(Parts.get_part(id).get("name", id))))
	var pending = not ui._pending_part.is_empty() or ui._buying >= 0
	ui._action.disabled = pending or (unlocked and selected.is_empty()) or (not unlocked and (Scrap.is_later(w) or Scrap.bank < Scrap.price_of(w)))
	if pending:
		ui._action.text = tr("Waiting for confirmation…")
		_act_state(ui._action, "busy", 0)
	elif unlocked and selected.is_empty():
		ui._action.text = tr("Inspecting · choose a slot or a part")
	elif unlocked and String(selected.get("slot", "")) != "preset":
		if id != "" and not Scrap.has_part(id):
			if Scrap.found.has(id) or Scrap.is_lab_part(id):
				var ps := Upgrades.state(id)                           # E2: następny krok ze słownika etapów („Zleć w pracowni · 2 próbki …”)
				ui._action.text = "%s  ·  %s" % [Upgrades.stage_word(int(ps["stage"])), String(ps["next"])]
				ui._action.disabled = true
			else:
				var cost := Scrap.part_cost(id)
				ui._action.text = tr("Unlock & fit · %d scrap") % cost
				_act_state(ui._action, "ready", cost)
				ui._action.disabled = Scrap.bank < cost
				if ui._action.disabled and Scrap.enabled():               # C3: cel zamiast martwego przycisku — ile brakuje i pasek postępu
					ui._action.text = tr("Unlock & fit · %d scrap · %d missing") % [cost, cost - Scrap.bank]
					_scrap_progress(ui._action, float(Scrap.bank) / float(maxi(cost, 1)))
		else:
			ui._action.disabled = Profile.fitted(key, String(selected["slot"])) == id
			# C2: przy zamontowanej części bez przycisku „Zamontowana” (mówi to pieczątka w zamówieniu); miejsce zostaje — karta nie skacze
			if ui._action.disabled:
				ui._action.modulate.a = 0.0
	elif unlocked and build_index(selected) >= 0:                     # E6: zalecany zestaw cały na broni — nic do zrobienia
		var sel_info := Upgrades.build_info(key, build_index(selected))
		ui._action.disabled = bool(sel_info["fitted"]) and bool(sel_info["complete"])
	# BENCH_CLARITY_PLAN.md C2: wprawa i zabójstwa stoją na karcie raz (kółka i kreski z podpisem) — meta to stan i nabój
	var meta := tr("Condition %d%%") % int(Profile.condition(key)) if not cur.is_melee() else tr("Edge %d%%") % int(Profile.edge_of(key))
	var kills := Profile.kills(key)
	var ammo_name := Ammo.name_of(String(cur.caliber), wc.ammo_of(w) if wc != null else 0) if cur.uses_ammo() else ""
	if ammo_name != "":
		meta += " · " + tr(ammo_name)
	var description = ui._d_text.text
	var description_full := String(description)
	var part_slot := String(selected.get("slot", ""))
	if id != "" and part_slot != "preset" and part_slot != "service":
		description = _lead(description)                                  # C3: jedno zdanie z opisu części (pełny w podpowiedzi)
		# D11 (UPGRADES_CLARITY_PLAN.md E2): klasa wymiany nad zdaniem, drobne minusy (masa, dobycie) zwinięte w jednym wierszu
		var minor := Upgrades.trivial_text(Upgrades.part_changes(id))
		description = Upgrades.trade_label(Upgrades.trade_class(id)) + (("  ·  " + tr("minor: %s") % minor) if minor != "" else "") + "
" + description
	if id != "" and part_slot != "preset" and not GunStage.GunModel.has_model(id):
		description += "\n" + tr("Internal modification · compare its effects on the card.")
	# C3: słupki „teraz / po zamianie” (podgląd części) albo „fabryczna / twoja broń” (bez podglądu, broń z częściami)
	var bars: Array = []
	var legend: Array = []
	if preview != null:
		bars = Upgrades.without_trivial(_field_changes(key, cur, preview))      # D11: drobne minusy w wierszu „drobne” nad opisem
		legend = [tr("now"), tr("after the swap")]
	elif unlocked and Profile.fit_code(w) != 0:
		bars = _field_changes(key, _built_with(w, key, {}), cur)
		legend = [tr("factory gun"), tr("your gun")]
	# C5: zmiany przymierzanej części przy etykiecie gniazda nad bronią — panel pokazuje je tylko bez karteczki B2 na filcu (`felt_tag`)
	var chips: Array = _part_delta(w, cur, part_slot, id) if preview != null and id != "" and part_slot != "preset" and part_slot != "service" else []
	var buy_note: bool = unlocked and id != "" and part_slot != "preset" and part_slot != "service" and not Scrap.has_part(id) \
		and not Scrap.found.has(id) and not Scrap.is_lab_part(id)
	# metryka broni (E5, ST-01): numer, zabójstwa, wprawa i hałas magazynka od ciszy (§5a; cień = obecny montaż przy podglądzie)
	var mp := Profile.mastery_points(key)
	var ml := Profile.mastery_level(key)
	var noise_now := StationNoise.mag_level(cur) if cur.uses_ammo() else -1.0
	var noise_new := StationNoise.mag_level(preview) if preview != null and cur.uses_ammo() else -1.0
	ui._workbench.present({"name": String(cur.name), "meta": meta, "role": _fit_role(w, key, cur) if unlocked else "", "tag": ui._d_tag.text, "preview": preview != null,
		"serial": "86-%04d" % (absi(hash(key)) % 10000), "kills": kills, "mastery": ml, "mastery_points": mp,
		"mastery_next": int(Profile.MASTERY_XP[mini(ml + 1, Profile.MASTERY_XP.size() - 1)]), "mastery_bonus": roundi(Controller.MASTERY_STEP * ml * 100.0), "ammo": ammo_name, "noise": [noise_now, noise_new],
		"pending": pending, "part_name": part_name, "option": ui._opt, "unlocked": unlocked, "slot": ui._bench_slot,
		"weapons": weapons, "slots": slots, "options": records, "rows": rows, "description": description, "melee": cur.is_melee(),
		"description_full": description_full, "bars": bars, "legend": legend, "buy_note": buy_note, "chips": chips})

## Pola porównania części, ich zmiany i zapis różnicy — od E0 planu ulepszeń w upgrades.gd (jeden słownik dla ławy, teczki i szafy strzelnicy).
const DELTA_FIELDS := Upgrades.DELTA_FIELDS

## Zmiany między definicjami `before` i `after` na polach części broni `key` (Upgrades.changes).
func _field_changes(key: String, before: RefCounted, after: RefCounted) -> Array:
	return Upgrades.changes(key, before, after)

## Główne zmiany po zamontowaniu części `id` w gnieździe `slot` broni `w` (karteczka przy części na filcu): do dwóch wierszy
## [parametr, różnica, ocena −1 / 0 / 1] — największy zysk i największy koszt względem obecnego montażu; [] — bez zmian w liczbach.
func _part_delta(w: int, cur: RefCounted, slot: String, id: String) -> Array:
	var key := String(cur.key)
	var choice := {}
	for s in Parts.slots_of(key):
		choice[s] = Profile.fitted(key, String(s))
	choice[slot] = id
	return _top_changes(Upgrades.without_trivial(_field_changes(key, cur, _built_with(w, key, choice))))      # D11: drobne minusy zwinięte

## Wymiana lufy z rozłożoną bronią (STRIP_VIEW_PLAN.md E1): pod nową lufą dwie najważniejsze zmiany względem starej, pod starą — że schodzi.
func swap_notes(w: int, before: int, after: int) -> Dictionary:
	var wc = ui._local_wc()
	var ammo_type: int = wc.ammo_of(w) if wc != null else 0
	var key := String(Weapons.def(w).key)
	var a := Weapons.def_build(w, Weapons.build_of(ammo_type, before))
	var b := Weapons.def_build(w, Weapons.build_of(ammo_type, after))
	var rows: Array = []
	for c in _top_changes(Upgrades.without_trivial(_field_changes(key, a, b))):
		rows.append(["%s %s" % [c[0], c[1]], UiTheme.OK if int(c[2]) > 0 else (UiTheme.DANGER if int(c[2]) < 0 else UiTheme.MUTED)])
	return {"new": rows, "old": [[tr("coming off"), UiTheme.MUTED]]}

## Największy zysk i największy koszt z listy `_field_changes` jako [parametr, różnica, ocena]; bez ocen — pierwsza zmiana.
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
func _part_traits(w: int, key: String, slot: String, id: String) -> Dictionary:
	if id == "":
		return {"traits": [], "role": ""}
	var changes := _field_changes(key, _built_with(w, key, {}), _built_with(w, key, {slot: id}))
	var role := ""
	for c: Dictionary in changes:
		if int(c["kind"]) > 0 and String(c["role"]) != "":
			role = tr(String(c["role"])).to_upper()
			break
	return {"traits": _top_changes(Upgrades.without_trivial(changes)), "role": role}

## Definicja broni `w` z częściami `choice` (gniazdo → id) i obecnym nabojem gracza.
func _built_with(w: int, key: String, choice: Dictionary) -> RefCounted:
	var wc = ui._local_wc()
	var ammo_type: int = wc.ammo_of(w) if wc != null else 0
	return Weapons.def_build(w, Weapons.build_of(ammo_type, Parts.encode(key, choice)))

## Jedno zdanie z opisu części (C3): nagłówek przed „:” i kompromis po ostatnim „;” („Dłuższa lufa — pistolet nie mieści się już
## w kaburze (+0,15 s dobycia)”); bez „:” — pierwsze zdanie. Liczby pokazują słupki, pełny opis jest w podpowiedzi.
static func _lead(desc: String) -> String:
	var colon := desc.find(": ")
	if colon > 0:
		var rest := desc.substr(colon + 2)
		var semi := rest.rfind("; ")
		return desc.substr(0, colon) + (" — " + rest.substr(semi + 2) if semi >= 0 else "")
	var dot := desc.find(". ")
	return desc.substr(0, dot + 1) if dot > 0 else desc

## Pasek postępu złomu na dole przycisku akcji (C3): `frac` 0..1 — ile ceny już jest w banku; < 0 — schowany.
func _scrap_progress(b: Button, frac: float) -> void:
	var bar: ColorRect = b.get_node_or_null("ScrapProgress")
	if bar == null:
		if frac < 0.0:
			return
		bar = ColorRect.new()
		bar.name = "ScrapProgress"
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.color = UiTheme.ACCENT
		b.add_child(bar)
	bar.visible = frac >= 0.0
	if bar.visible:
		bar.anchor_left = 0.0
		bar.anchor_top = 1.0
		bar.anchor_bottom = 1.0
		bar.anchor_right = clampf(frac, 0.0, 1.0)
		bar.offset_left = 2.0
		bar.offset_right = 0.0
		bar.offset_top = -4.0
		bar.offset_bottom = -2.0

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

## Kolumna szczegółów na papierze (jak karta ławy): marginesy karty, napisy atramentem (UiTheme.ink).
## Stan dźwigni akcji (StationKit.action_boxes): `st` "ready" / "wait" / "busy" / "collect" ("" — z `disabled`), `price` > złomu = brak złomu.
func _act_state(b: Button, st: String, price: int) -> void:
	b.set_meta("st", st)
	b.set_meta("price", price)

func _dress_action(b: Button) -> void:
	var st := String(b.get_meta("st", ""))
	if st == "":
		st = "wait" if b.disabled else "ready"
	if st == "busy":
		st = "wait"
	if st == "ready" and (b.disabled or (int(b.get_meta("price", 0)) > Scrap.bank and Scrap.enabled())):
		st = "broke" if int(b.get_meta("price", 0)) > Scrap.bank else "wait"
	if String(b.get_meta("dressed", "")) == st:
		return
	b.set_meta("dressed", st)
	var boxes := StationKit.action_boxes(st)
	for k in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, boxes[k])
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		b.add_theme_color_override(c, boxes["fg"])
	b.add_theme_constant_override("outline_size", 0)

func _paper(inner: Control) -> PanelContainer:
	var paper := PanelContainer.new()
	paper.add_theme_stylebox_override("panel", UiTheme.paper_box())
	paper.add_child(inner)
	var stamp := StationKit.Stamp.new()                  # pieczątka skutku akcji (nakładka, nie zmienia układu)
	paper.add_child(stamp)
	paper.set_meta("stamp", stamp)
	ui._papers.append(paper)
	return paper

## Pieczątka na widocznej karcie po udanej operacji stanowiska (ZAMÓWIONO, WYDANO, ZBADANO…).
func _stamp(text := "") -> void:
	for p in ui._papers:
		var pc := p as PanelContainer
		if pc.is_visible_in_tree():
			var st := pc.get_meta("stamp") as StationKit.Stamp
			_place_stamp(st)
			st.play(tr(text if text != "" else String(StationKit.STAMPS.get(ui._mode, "DONE"))))
			return

## Miejsce pieczątki: konserwacja — w linii zalecenia nad skalami, pracownia — w wierszu nazwy broni (wyższym, żeby się mieściła), reszta — róg kartki.
func _place_stamp(st: StationKit.Stamp) -> void:
	st.place = Callable()
	st.top = 26.0
	st.font_size = {"service": 16, "lab": 12, "lathe": 12, "press": 12}.get(ui._mode, 15)
	st.tilt = -5.0 if ui._mode in ["service", "lab", "lathe", "press"] else -9.0
	if ui._mode in ["lab", "lathe"]:
		st.place = func() -> float: return ui._d_title.position.y + ui._d_title.size.y * 0.5
	elif ui._mode == "press":                                      # PRESS_CLARITY_PLAN.md P1: w wierszu nazwy kalibru (pod nagłówkiem druku)
		st.place = func() -> float: return (ui._s_title.get_global_rect().get_center().y - st.global_position.y) / maxf(0.01, st.get_global_transform().get_scale().y)
	elif ui._mode == "service":
		st.place = func() -> float:
			for c in ui._d_panel.get_children():                     # K2: w linii zalecenia (pusta przy sprawnej broni)
				if c.has_meta("advice") and c.is_visible_in_tree():
					return ui._d_panel.position.y + (c as Control).position.y + (c as Control).size.y * 0.5
			var g = ui._jobs.get("clean", ui._jobs.get("sharpen"))
			return ui._d_panel.position.y + (g as Control).position.y - 18.0 if g != null and is_instance_valid(g) else 62.0

func _paper_rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = UiTheme.PAPER_EDGE
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Tytuł karty na papierze: krój nagłówków, atrament, bez obrysu.
func _ink_heading() -> Label:
	var l := UiTheme.heading("", 16, UiTheme.INK)
	l.add_theme_constant_override("outline_size", 0)
	return l

## Stan części w wierszu listy (E2, `Upgrades.tag`): [tekst, kolor] — ten sam na ławie, w pracowni i przy tokarce; fabryczna — zamontowana
## albo nic.
func _stage_tail(key: String, slot: String, id: String) -> Array:
	if id == "":
		return [Upgrades.stage_word(Upgrades.Stage.FITTED), UiTheme.INK_GAIN] if Profile.fitted(key, slot) == "" else ["", UiTheme.INK_MUTED]
	return [Upgrades.tag(id), Upgrades.ink_of(Upgrades.stage(id))]

## Wiersz listy części / czynności na papierze. Zaznaczony ma ciemniejszy pasek i znacznik „»” (nie tylko inny kolor), stan w nawiasie.
func _tier_row(i: int, text: String, tail: String, col: Color) -> void:
	var sel = i == ui._opt
	var b := Button.new()
	b.flat = false                                           # S0 (U3): płaski przycisk nie rysuje stylu — kursor (i dawna plama) były niewidoczne
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size", 8)
	b.add_theme_constant_override("outline_size", 0)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Widgets.row_ink(col, sel))
	b.text = ("%s %s   [%s]" % ["»" if sel else " ", text, tail]) if tail != "" else ("%s %s" % ["»" if sel else " ", text])
	b.custom_minimum_size = Vector2(ui.DETAIL_W, 0)
	if ui._mode in ["lathe", "lab"]:                         # L2: wiersz części tokarki (i pracowni) — większy druk, zakreślony wybrany (jak w konserwacji)
		b.add_theme_font_size_override("font_size", 9)
		b.text = ("%s   —   %s" % [text, tail]) if tail != "" else text
	for st in ["normal", "hover", "pressed", "focus"]:
		# STATION_UX_PLAN.md S0 (U3): ten sam kursor co szafka i gabloty — sama plama lampy miała z papierem 1,12 : 1
		b.add_theme_stylebox_override(st, Widgets.row_box(sel, st == "hover"))      # bez marginesów przycisku — lista mieści się w karcie
	b.pressed.connect(ui._pick_opt.bind(i))
	ui._d_tiers.add_child(b)

func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = UiTheme.LINE2
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

func _move_opt(d: int) -> void:
	if ui._mode == "bench":
		var ops = ui._options(int(ui.LIST[ui._sel]))
		var indices: Array = []
		for i in ops.size():
			if String(ops[i]["slot"]) == ui._bench_slot:
				indices.append(i)
		if not indices.is_empty():
			_pick_opt(int(indices[posmod(indices.find(ui._opt) + d, indices.size())]))
		return
	var n = ui._options(int(ui.LIST[ui._sel])).size()
	if n == 0:
		return
	ui._opt = posmod(ui._opt + d, n)
	Audio.play("ui_click", Audio.BUS_UI, -14.0)
	ui._refresh()
	_reveal_option()

func _pick_opt(i: int) -> void:
	var ops = ui._options(int(ui.LIST[ui._sel]))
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
	ui._stop_clean()
	ui._sel = n
	ui._selection_revision += 1
	ui._bench_slot = ""
	(ui._arms_body.get_parent() as ScrollContainer).scroll_vertical = 0
	ui._opt = ui._first_part_opt()
	Audio.play("ui_click", Audio.BUS_UI, -14.0)
	ui._refresh()

func _select(i: int) -> void:
	if not _arms_list().has(i):
		return
	if i != ui._sel:
		Audio.play("ui_click", Audio.BUS_UI, -14.0)
		ui._stop_clean()
		ui._sel = i
		ui._selection_revision += 1
		ui._bench_slot = ""
		(ui._arms_body.get_parent() as ScrollContainer).scroll_vertical = 0
		ui._opt = ui._first_part_opt()
		ui._refresh()
		ui.soften(ui._workbench._middle if ui._workbench.world else ui._arms_detail)     # miękkie przejście do nowej broni
		return
	ui._refresh()

## Kursor na pierwszej części (nie na elemencie fabrycznym) — po wyborze broni widać od razu, co można kupić.
## Siatka i nawigacja korzystają z tej samej listy rzeczywistych opcji stanowiska.
func _arms_list() -> Array:
	var out: Array = []
	for i in ui.LIST.size():
		var w := int(ui.LIST[i])
		if ui._mode == "bench" or ui._mode == "locker" or not ui._options(w).is_empty():
			out.append(i)
	return out

func _initial_selection() -> int:
	var choices := _arms_list()
	if choices.is_empty():
		return 0
	if ui._first_pick() != "" and choices.has(ui.LIST.find(Weapons.M83)):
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

func _act() -> void:
	ui._note_act()
	if not ui._pending_part.is_empty() or ui._buying >= 0:
		return
	var w: int = ui.LIST[ui._sel]
	if not Scrap.is_unlocked(w):
		if ui._mode in ["service", "lab", "lathe"]:
			ui._say(tr("Buy it at the workshop bench first."), UiTheme.MUTED)
		else:
			ui._buying = w
			Scrap.request_buy(w)
		return
	var ops = ui._options(w)
	if ops.is_empty():
		return
	if ui._mode == "bench" and ui._opt < 0:
		return
	var o: Dictionary = ops[clampi(ui._opt, 0, ops.size() - 1)]
	var key := String(Weapons.def(w).key)
	var id := String(o["id"])
	if build_index(o) >= 0:
		_fit_build(w, key, build_index(o))
		return
	if String(o["slot"]) == "preset":
		var pi := int(o["id"])
		if Profile.preset(key, pi).is_empty():
			ui._save_preset()
		elif Profile.is_preset_fitted(key, pi):
			ui._say(tr("Set %d is already fitted.") % (pi + 1), UiTheme.MUTED)
		else:
			var before := Profile.fit_code(w)
			var skipped := Profile.load_preset(key, pi)
			ui._success_fx(-6.0, false)
			ui._say((tr("Fitted set %d.") % (pi + 1)) if skipped == 0 else (tr("Fitted set %d — %d parts the squad no longer has stay as they were.") % [pi + 1, skipped]),
				UiTheme.OK if skipped == 0 else UiTheme.MUTED)
			ui._present_committed(w, before)
		return
	if String(o["slot"]) == "service" and id in Profile.WEAR_PARTS:
		if not Profile.service_due(key, id):
			ui._say(tr("Still serviceable — replace from %d%% wear.") % int(Profile.SERVICE_DUE), UiTheme.MUTED)
		else:
			Scrap.request_service(w, id)
		return
	if String(o["slot"]) == "service":
		if ui._clean_w == w:
			ui._stop_clean()
			ui._say(tr("Cleaning stopped."), UiTheme.MUTED)
			ui._refresh()
		elif id == "sharpen" and Profile.sharpen_time(key) <= 0.0:
			ui._say(tr("Already sharp."), UiTheme.MUTED)
		elif id != "sharpen" and Profile.clean_time(key) <= 0.0:
			ui._say(tr("Already clean."), UiTheme.MUTED)
		else:
			ui._start_clean(w)
		return
	if ui._mode == "lathe" and String(o["slot"]) != "service":
		if Scrap.has_part(id):
			ui._say(tr("Already made — fit it at the workshop bench."), UiTheme.MUTED)
		elif Scrap.lathe.has(id):
			ui._say(tr("On the lathe — ready after the next mission."), UiTheme.MUTED)
		elif Scrap.schematics.has(id):
			Scrap.request_machining(id)
		else:
			ui._say(tr("No schematic — research it at the lab first."), UiTheme.MUTED)
		return
	if ui._mode == "lab":
		if Scrap.schematics.has(id) or Scrap.lathe.has(id):
			ui._say(tr("Already researched — make it on the lathe downstairs."), UiTheme.MUTED)
			return
		if Scrap.has_part(id):
			ui._say(tr("Already known — fit it at the workshop bench."), UiTheme.MUTED)
		elif Scrap.research.has(id):
			ui._say(tr("Being researched — ready after the next mission."), UiTheme.MUTED)
		else:
			Scrap.request_research(id)
		return
	if id != "" and not Scrap.has_part(id):
		if Scrap.is_lab_part(id) and not Scrap.found.has(id):
			ui._say(tr("Special-weapon parts are researched at the lab upstairs."), UiTheme.MUTED)
		else:
			ui._pending_part = {"id": id, "w": w, "fit": Profile.fit_code(w), "session": ui._session, "revision": ui._selection_revision}
			ui._refresh()
			Scrap.request_part(id)
	elif Profile.fitted(key, String(o["slot"])) != id:
		var before := Profile.fit_code(w)
		Profile.set_fit(key, String(o["slot"]), id)
		ui._success_fx(-6.0, false)
		ui._say(tr("Fitted: %s.") % (tr(Parts.get_part(id)["name"]) if id != "" else tr("factory part")), UiTheme.OK)
		ui._present_committed(w, before)

func _on_result(w: int, ok: bool, reason: String) -> void:
	if ui._buying == w:
		ui._buying = -1
	if not ui._open:
		return
	var name := String(Weapons.def(w).name)
	match reason:
		"station":
			ui._say(tr("Approach the correct station in the hideout."), UiTheme.MUTED)
		"repeat":
			ui._say(tr("Please wait before repeating this action."), UiTheme.MUTED)
		"serviced":
			ui._say(tr("This part was already replaced during this visit."), UiTheme.MUTED)
		"ok":
			ui._say(tr("%s unlocked — take it from the rack.") % name, UiTheme.OK)
			ui._success_fx()
		"poor":
			ui._drum.broke()
			ui._say(tr("Not enough scrap (%d needed).") % Scrap.price_of(w), UiTheme.DANGER)
		"owned":
			ui._say(tr("%s is already unlocked.") % name, UiTheme.MUTED)
		"later":
			ui._say("Not available yet — a later zone.", UiTheme.MUTED)
		"reward":
			ui._say("Defeat the Leech to unlock it.", UiTheme.MUTED)
		_:
			ui._say("Cannot do that.", UiTheme.DANGER)
	ui._refresh()

func _on_part_result(id: String, ok: bool, reason: String) -> void:
	var context: Dictionary = ui._pending_part.duplicate() if String(ui._pending_part.get("id", "")) == id else {}
	if not context.is_empty():
		ui._pending_part.clear()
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
			ui._say(tr("%s unlocked for the squad and fitted to your gun.") % nm, UiTheme.OK)
			ui._success_fx(-4.0, false)
		"poor":
			ui._drum.broke()
			ui._say(tr("Not enough scrap (%d needed).") % Scrap.part_cost(id), UiTheme.DANGER)
		"owned":
			ui._say(tr("The squad already has %s.") % nm, UiTheme.MUTED)
		"locked":
			ui._say("Unlock the weapon first.", UiTheme.MUTED)
		_:
			ui._say("Cannot do that.", UiTheme.DANGER)
	if ok and not context.is_empty() and int(context["session"]) == ui._session and int(context["revision"]) == ui._selection_revision and int(ui.LIST[ui._sel]) == int(context["w"]):
		ui._present_committed(int(context["w"]), int(context["fit"]))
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

## Zakładka ARMS: siatka broni, kartka „do zrobienia” stołu konserwacji, karta szczegółów, pracownia / tokarka i ława rusznikarza.
func _build_arms(root: VBoxContainer, body: HBoxContainer) -> void:
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)
	ui._arms_left = left
	var grid := GridContainer.new()
	grid.columns = ui.COLS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	left.add_child(grid)
	for i in ui.LIST.size():
		var t = ui._make_tile(int(ui.LIST[i]), i)
		grid.add_child(t)
		ui._tiles.append(t)
	ui._arms_paper = ui._paper(ui._build_detail())
	ui._arms_paper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ui._arms_col = VBoxContainer.new()
	ui._arms_col.add_theme_constant_override("separation", 0)
	body.add_child(ui._arms_col)
	ui._v_service.build_tabs(ui._arms_col)
	ui._arms_col.add_child(ui._arms_paper)
	ui._build_lab_lathe(left, body)
	ui._legacy_stage = ui._d_stage as GunStage
	ui._workbench = GunsmithPanel.new()
	ui._workbench.custom_minimum_size = Vector2(606, 240)
	root.add_child(ui._workbench)
	ui._workbench.visible = false
	ui._workbench.foley.connect(ui._station_sound)
	ui._workbench.weapon_selected.connect(ui._select)
	ui._workbench.slot_selected.connect(ui._pick_slot)
	ui._workbench.option_selected.connect(ui._pick_opt)
	ui._workbench.inspect_requested.connect(ui._inspect)
	ui._workbench.save_requested.connect(ui._save_current_preset)
