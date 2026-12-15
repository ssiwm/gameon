extends Node3D
## Strzelnica FPP — szafa z bronią (RANGE_FPS_PLAN.md §13, ARMORY_CLARITY_PLAN.md Z4 / D11). W tunelu: stalowa szafa przy lewej ścianie przed
## ławą, w niej każda broń palna gry kolbą w dół (modele gun_<klucz>.glb); broń, którą gracz ma właśnie z szafy w ręku, znika ze stojaka.
## [F] otwiera kartę zbrojowni z boku (stations/armory_view.gd — ta sama co przy gablotach kryjówki) z zakładkami BROŃ / CZĘŚCI, a widok
## obraca się do szafy znad przegrody stanowiska (obiektyw przesunięty tak, że szafa stoi w wolnym pasie obok karty). Wybrana broń wysuwa się
## ze stojaka; w zakładce CZĘŚCI leży na wysuniętej półce z filcem, z częściami, które gracz właśnie przymierza. Napisy strzelnicy, celownik
## i broń w rękach chowają się przy otwartej karcie. Szyld to tabliczka, a klawisz [F] — ten sam ciemny krążek z literą co przy obiektach
## kryjówki (interact_mark.gd). Wybór i logika w fp_mode.gd (`locker_open`, `locker_sel`, `locker_pick`, `locker_parts`, …), tu obraz, karta i mysz.

const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const Weapons := preload("res://scripts/weapons.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Char3D := preload("res://scripts/char3d.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const Actions := preload("res://scripts/actions.gd")
const WeaponDef := preload("res://scripts/weapon_def.gd")
const Parts := preload("res://scripts/parts.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const ArmoryView := preload("res://scripts/stations/armory_view.gd")
const StationKit := preload("res://scripts/station_kit.gd")
const InteractMark := preload("res://scripts/interact_mark.gd")

const POS := Vector3(-2.78, 0.0, -1.55)       ## środek podstawy szafy (przy lewej ścianie, przed ławą — widać ją po obrocie w lewo)
const SIZE := Vector3(0.42, 2.0, 1.5)         ## głębokość (x), wysokość, szerokość (wzdłuż tunelu)
const GUN_BASIS := Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1))   ## broń kolbą w dół: lufa w górę, wierzch do ściany
const SHELF_Y := 0.78                         ## m — półka pod kolby: niżej broń chowa się za przegrodą stanowiska
const SLIDE := 0.13                           ## m — wybrana broń wysuwa się ze stojaka (jak w gablocie kryjówki)
const TRAY_Y := 1.02                          ## m — wysuwana półka z filcem (zakładka CZĘŚCI) przed kolbami
const TRAY_OUT := 0.34                        ## m — półka wysunięta przed szafę
const TRAY_LEN := 1.2                         ## m — długość półki wzdłuż tunelu
## Kamera przy otwartej karcie: znad przegrody stanowiska 0 (DIVIDER_Y do barków — oko wyżej), z ukosa na szafę.
const CAM_EYE := Vector3(-1.05, 1.9, 0.35)
const CAM_LOOK := Vector3(-2.62, 1.3, -1.55)  ## środek stojaka
const CAM_LOOK_TRAY := Vector3(-2.4, 1.08, -1.55)
const CAM_IN := 4.0                           ## 1/s — obrót do szafy i z powrotem
const UI_SCALE := 0.56                        ## jak hud.gd UI_SCALE: karta w tej samej skali co karty kryjówki
const CARD_EDGE := 24.0                       ## odstęp karty od prawej krawędzi (jak weapon_inspect.gd)
const HUD_FOOT := 84.0                        ## pas u dołu (jednostki karty) na ikony wyposażenia HUD — karta szafy z 10 wierszami jest wyższa niż gablota
const KEY_M := 0.12                           ## m — średnica klawisza [F] na szyldzie

var view: Node                                ## range_view.gd
var fp: Node                                  ## fp_mode.gd
var _guns := {}                               ## id broni → model na stojaku
var _home := {}                               ## id broni → położenie na stojaku
var _ui: Control                              ## warstwa karty (skala UI_SCALE, rozmiar okna / UI_SCALE)
var card: ArmoryView
var _card_key := ""
var amount := 0.0                             ## 0 zamknięta … 1 karta i kamera przy szafie
var _tray_t := 0.0                            ## 0 półka schowana … 1 wysunięta
var _tray: Node3D
var _tray_gun: Node3D
var _tray_sig := ""
var _key: Node3D                              ## klawisz [F] na szyldzie
var _key_letter: Label3D
var _key_disc: MeshInstance3D

func setup(v: Node, f: Node) -> void:
	view = v
	fp = f

func _ready() -> void:
	_build_cabinet()
	_build_tray()
	_build_ui()

## Szafa: tył, boki, strop, dno, półka na kolby, listwa z wycięciami na lufy, tabliczka z klawiszem i lampka; bronie w rzędzie.
func _build_cabinet() -> void:
	var steel: StandardMaterial3D = view._flat(Color(0.2, 0.22, 0.2), 0.55, 0.6)
	var dark: StandardMaterial3D = view._flat(Color(0.32, 0.3, 0.26), 0.9, 0.0)        # jasna płyta tylna: ciemne bronie odcinają się od tła
	var felt: StandardMaterial3D = view._flat(Color(0.12, 0.05, 0.04), 0.95)
	var b := POS
	view._box(Vector3(0.03, SIZE.y, SIZE.z), b + Vector3(-SIZE.x * 0.5, SIZE.y * 0.5, 0.0), dark)                     # tył
	for sz in [-1.0, 1.0]:
		view._box(Vector3(SIZE.x, SIZE.y, 0.03), b + Vector3(0.0, SIZE.y * 0.5, sz * SIZE.z * 0.5), steel)          # boki
		view._box(Vector3(0.025, SIZE.y, 0.6), b + Vector3(SIZE.x * 0.5 + 0.2, SIZE.y * 0.5, sz * (SIZE.z * 0.5 + 0.02)), steel)   # otwarte drzwi
	view._box(Vector3(SIZE.x, 0.04, SIZE.z), b + Vector3(0.0, SIZE.y - 0.02, 0.0), steel)                         # strop
	view._box(Vector3(SIZE.x, SHELF_Y, SIZE.z), b + Vector3(0.0, SHELF_Y * 0.5, 0.0), steel)                       # dół z szufladami
	for k in 3:
		var dy := SHELF_Y * (float(k) + 0.5) / 3.0
		view._box(Vector3(0.012, SHELF_Y / 3.0 - 0.03, SIZE.z - 0.1), b + Vector3(SIZE.x * 0.5 + 0.006, dy, 0.0), dark)   # front szuflady
		view._box(Vector3(0.03, 0.02, 0.25), b + Vector3(SIZE.x * 0.5 + 0.02, dy + 0.06, 0.0), steel)                     # uchwyt
	view._box(Vector3(SIZE.x - 0.04, 0.03, SIZE.z - 0.06), b + Vector3(0.0, SHELF_Y + 0.015, 0.0), felt)          # filc pod kolbami
	view._box(Vector3(0.05, 0.04, SIZE.z - 0.06), b + Vector3(-0.06, SHELF_Y + 0.75, 0.0), felt)                # listwa pod lufy
	var ids: Array = fp.locker_weapons()
	var step := (SIZE.z - 0.16) / float(maxi(1, ids.size() - 1))
	for i in ids.size():
		var key := String(Weapons.def(int(ids[i])).key)
		if not ResourceLoader.exists(Char3D.DIR + "gun_%s.glb" % key):
			continue
		var g: Node3D = GunModel.build(key, [], Char3D.gun_info(key)["muzzle"])
		g.basis = GUN_BASIS
		g.position = b + Vector3(-0.05, 0.13, -SIZE.z * 0.5 + 0.08 + step * float(i))
		_no_shadow(g)
		add_child(g)
		var bb := _bounds(g)                                       # początek modelu nie leży przy kolbie: stawiamy po obrysie
		g.position += Vector3(b.x + 0.02 - bb.get_center().x, b.y + SHELF_Y + 0.03 - bb.position.y, 0.0)
		_guns[int(ids[i])] = g
		_home[int(ids[i])] = g.position
	var inner := OmniLight3D.new()                                # świetlówka pod stropem szafy
	inner.light_color = Color(1.0, 0.92, 0.78)
	inner.light_energy = 1.6
	inner.omni_range = 2.2
	inner.position = b + Vector3(0.12, SIZE.y - 0.12, 0.0)
	add_child(inner)
	view._box(Vector3(0.04, 0.03, SIZE.z - 0.2), inner.position + Vector3(0.0, 0.03, 0.0), view._glow(Color(1.0, 0.92, 0.8), 2.5))
	var lamp := SpotLight3D.new()
	lamp.light_color = Color(1.0, 0.88, 0.7)
	lamp.light_energy = 2.2
	lamp.spot_range = 3.0
	lamp.spot_angle = 55.0
	lamp.position = b + Vector3(0.7, SIZE.y + 0.5, 0.0)
	lamp.rotation = Vector3(deg_to_rad(-70.0), deg_to_rad(90.0), 0.0)            # z tunelu w szafę (−x), w dół
	add_child(lamp)
	_build_sign(b)

## Szyld (D11): mosiężna tabliczka nad szafą jak tabliczki stanowisk kryjówki (bez świecenia i obrysu — dawny Label3D „SZAFA Z BRONIĄ · [F]”
## świecił jak neon) i obok klawisz [F] — płaski krążek z literą jak znacznik celu w kryjówce (interact_mark.gd).
func _build_sign(b: Vector3) -> void:
	var face := b + Vector3(SIZE.x * 0.5 + 0.012, SIZE.y + 0.11, 0.0)
	view._box(Vector3(0.012, 0.15, 0.86), face + Vector3(-0.006, 0.0, 0.08), view._flat(Color(0.5, 0.4, 0.22), 0.45, 0.75))   # mosiądz
	view._box(Vector3(0.016, 0.17, 0.008), face + Vector3(-0.008, 0.0, 0.08 + 0.43), view._flat(Color(0.12, 0.11, 0.09), 0.6, 0.5))
	view._box(Vector3(0.016, 0.17, 0.008), face + Vector3(-0.008, 0.0, 0.08 - 0.43), view._flat(Color(0.12, 0.11, 0.09), 0.6, 0.5))
	var l := Label3D.new()
	l.name = "SignText"
	l.text = tr("WEAPON LOCKER")
	l.font = load(UiTheme.FONT_BODY_BOLD)
	l.font_size = 48
	l.pixel_size = 0.0021
	l.outline_size = 0
	l.shaded = true                                               # światło lampy szafy, nie neon
	l.modulate = Color(0.1, 0.08, 0.05)
	l.position = face + Vector3(0.002, 0.0, 0.08)
	l.rotation.y = PI * 0.5                                       # napis do tunelu (+x)
	add_child(l)
	# klawisz [F] po lewej stronie tabliczki (od strony stanowisk)
	_key = Node3D.new()
	_key.name = "LockerKey"
	_key.position = face + Vector3(0.02, 0.0, 0.0)
	_key.rotation.y = PI * 0.5
	add_child(_key)
	var sh := Shader.new()
	sh.code = KEY_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tint", Color(InteractMark.DISC, InteractMark.DISC_A))
	_key_disc = MeshInstance3D.new()
	_key_disc.mesh = QuadMesh.new()
	_key_disc.material_override = m
	_key_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_key.add_child(_key_disc)
	_key_letter = Label3D.new()
	_key_letter.font = load(UiTheme.FONT_BODY_BOLD)
	_key_letter.font_size = 128
	_key_letter.outline_size = 0
	_key_letter.modulate = InteractMark.LETTER
	_key_letter.render_priority = 1                               # nad krążkiem (oba przezroczyste)
	_key_letter.shaded = false
	_key_letter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_key_letter.position.z = 0.002
	_key.add_child(_key_letter)
	_sync_key_letter()

## Krążek (przy dłuższej nazwie pigułka) bez światła i mgły tunelu; krawędź wygładzona na szerokość piksela.
const KEY_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color;
uniform float aspect = 1.0;        // szerokość / średnica
void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float d = length(vec2(max(abs(p.x) - (aspect - 1.0) * 0.5, 0.0), p.y)) - 0.5;
	ALBEDO = tint.rgb;
	ALPHA = tint.a * clamp(0.5 - d / max(fwidth(d), 1e-5), 0.0, 1.0);
}
"""

## Litera klawisza z rejestru akcji (przypisanie w menu pauzy, klawiatura / pad); dłuższa nazwa rozciąga krążek w stronę stanowisk.
func _sync_key_letter() -> void:
	var t := Actions.key("range_locker").to_upper()
	if _key_letter.text == t:
		return
	_key_letter.text = t
	var em := KEY_M * (InteractMark.FONT_K if t.length() <= 1 else InteractMark.NAME_K)
	_key_letter.pixel_size = em / float(_key_letter.font_size)
	var tw := _key_letter.font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, _key_letter.font_size).x * _key_letter.pixel_size
	var w := KEY_M if t.length() <= 1 else maxf(KEY_M, tw + KEY_M * 0.5)
	(_key_disc.mesh as QuadMesh).size = Vector2(w, KEY_M)
	(_key_disc.material_override as ShaderMaterial).set_shader_parameter("aspect", w / KEY_M)
	_key.position.z = POS.z + 0.08 + 0.43 + KEY_M * 0.4 + w * 0.5

## Wysuwana półka z filcem (zakładka CZĘŚCI): broń z przymierzanymi częściami leży na niej bokiem, lufą w głąb tunelu.
func _build_tray() -> void:
	_tray = Node3D.new()
	_tray.name = "PartsTray"
	_tray.visible = false
	add_child(_tray)
	var wood: StandardMaterial3D = view._flat(Color(0.2, 0.2, 0.19), 0.5, 0.6)
	view._box(Vector3(TRAY_OUT + 0.06, 0.025, TRAY_LEN), Vector3(0.0, -0.0125, 0.0), wood, _tray)                  # blacha półki
	view._box(Vector3(TRAY_OUT, 0.01, TRAY_LEN - 0.06), Vector3(0.0, 0.005, 0.0), view._flat(Color(0.16, 0.06, 0.05), 0.95), _tray)   # filc
	view._box(Vector3(0.02, 0.04, TRAY_LEN), Vector3((TRAY_OUT + 0.06) * 0.5, 0.01, 0.0), wood, _tray)            # krawędź
	for sz in [-1.0, 1.0]:
		view._box(Vector3(TRAY_OUT + 0.3, 0.02, 0.02), Vector3(-0.15, -0.035, sz * (TRAY_LEN * 0.5 - 0.04)), wood, _tray)   # prowadnice

func _no_shadow(n: Node) -> void:
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Obrys modelu w świecie (wszystkie siatki).
func _bounds(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var bb := m.global_transform * m.get_aabb()
		out = bb if first else out.merge(bb)
		first = false
	return out

func _build_ui() -> void:
	_ui = Control.new()
	_ui.name = "LockerCard"
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.scale = Vector2.ONE * UI_SCALE
	_ui.visible = false
	view.add_child(_ui)
	card = ArmoryView.new()
	_ui.add_child(card)
	card.row_picked.connect(_on_row)
	card.tab_picked.connect(_on_tab)
	card.take_picked.connect(_on_take)

## Skala karty szafy w obszarze `area` (jednostki karty): jak gablota, ale nad pasem ikon wyposażenia HUD (HUD_FOOT) i pod
## StationKit.CARD_TOP (test czytelności liczy z tego samego wzoru — range_test.gd).
static func card_scale(area: Vector2, card_h: float) -> float:
	var k := clampf(area.x * 0.46 / ArmoryView.CARD_W, 0.8, 1.4)
	return minf(k, (area.y - StationKit.CARD_TOP - 16.0 - HUD_FOOT) / maxf(1.0, card_h))

## Karta znika od razu (wyjście ze strzelnicy — range_view.release; `tick` już wtedy nie biegnie).
func hide_ui() -> void:
	_ui.visible = false

# ---------------------------------------------------------------- karta: dane

## Treść karty (słownik dla ArmoryView.fill) ze stanu szafy w fp_mode.gd — także w teście headless (range_test.gd, bez obrazu).
static func card_info(f: Node) -> Dictionary:
	var wc = f.player.weapons
	var ids: Array = f.locker_weapons()
	var own: Array = (f._kit.get("loadout", []) as Array)
	var held := int(wc.cur().id)
	var parts := bool(f.locker_parts)
	var sel := clampi(int(f.locker_sel), 0, ids.size() - 1)
	var w := int(f.locker_w) if parts else int(ids[sel])
	var d: WeaponDef = Weapons.def(w)
	var key := String(d.key)
	var slots := Parts.slots_of(key)
	var me = f.player
	var pid := clampi(int(me.get("display_id")) if me.get("display_id") != null else 1, 1, 4)
	var cs := String(me.get("callsign")) if me.get("callsign") != null else ""
	var info := {"wid": w, "def": d, "hand": held, "cmp_def": wc.def_of(held), "locked": false, "carried": w == held, "controller": null,
		"loadout": wc.loadout, "plate": ["I", TranslationServer.translate("WEAPON LOCKER"), TranslationServer.translate("RANGE · PRACTICE ONLY")],
		"tabs": [TranslationServer.translate("WEAPONS"), TranslationServer.translate("PARTS")], "tab": 1 if parts else 0,
		"tab_off": [false, slots.is_empty()], "who": ("%s  ·  P%d" % [cs.to_upper(), pid]) if cs != "" else "P%d" % pid}
	var rows: Array = []
	if not parts:
		info["form"] = TranslationServer.translate("RANGE ISSUE SHEET")
		for i in ids.size():
			var dw: WeaponDef = Weapons.def(int(ids[i]))
			var at := (wc.loadout as Array).find(int(ids[i]))
			var st: Array
			if int(ids[i]) == held:
				st = [TranslationServer.translate("in hand · slot %d") % (at + 1) if at >= 0 else TranslationServer.translate("in hand"), UiTheme.INK_GAIN]
			elif own.has(int(ids[i])):
				st = [TranslationServer.translate("yours") + "  ·  " + kind_text(dw), UiTheme.INK]
			else:
				st = [kind_text(dw), UiTheme.INK_MUTED]
			rows.append({"slot": i, "weapon": int(ids[i]), "text": String(dw.name), "state": st})
		info["row"] = sel
		if w != held:
			info["cmp_head"] = TranslationServer.translate("COMPARED WITH %s · IN YOUR HANDS") % String(wc.cur().name)
		var bl: Array = [{"text": Actions.fmt(TranslationServer.translate("[{menu_accept}]  Take %s")) % String(d.name) if w != held
			else TranslationServer.translate("In your hands"), "style": "ready" if w != held else "wait", "disabled": w == held}]
		if not slots.is_empty():
			bl.append({"text": Actions.fmt(TranslationServer.translate("[{menu_right}]  Try parts")), "style": "wait"})
		info["buttons"] = bl
		# taśma w kolejności stanowisk (StationKit.tape_order, STATION_UX_PLAN.md S1): wiersze · akcja · strona CZĘŚCI · zamknij
		var tw: Array = [StationKit.tape_entry("rows", ArmoryView.cap("menu_up") + " " + ArmoryView.cap("menu_down") + " " + TranslationServer.translate("Weapon")),
			StationKit.tape_entry("act", ArmoryView.cap("menu_accept") + " " + TranslationServer.translate("Take"))]
		if not slots.is_empty():
			tw.append(StationKit.tape_entry("pages", ArmoryView.cap("menu_right") + " " + TranslationServer.translate("Parts")))
		tw.append(StationKit.tape_entry("close", ArmoryView.cap("range_locker") + " " + TranslationServer.translate("Close")))
		info["tape"] = StationKit.tape_sorted(tw)
	else:
		info["form"] = TranslationServer.translate("PARTS TRIAL SHEET")
		var choice: Dictionary = f.locker_choice
		var cur_slot := clampi(int(f.locker_slot), 0, maxi(0, slots.size() - 1))
		for i in slots.size():
			var s := String(slots[i])
			var id := String(choice.get(s, ""))
			var nm: String = TranslationServer.translate("Factory") if id == "" else TranslationServer.translate(String(Parts.get_part(id)["name"]))
			# E2 (UPGRADES_CLARITY_PLAN.md P2): etap części z `Upgrades` jak w teczce ROZWÓJ i na ławie („Zamontowana”, „próba · Do kupienia”)
			var trial: bool = id != "" and not Scrap.has_part(id)
			var tag: String = "" if id == "" else ((TranslationServer.translate("trial") + "  ·  " + Upgrades.stage_word(Upgrades.stage(id))) if trial
				else Upgrades.stage_word(Upgrades.stage(id)))
			var txt: String = "‹ %s ›" % nm + (("  ·  " + tag) if tag != "" else "")
			rows.append({"slot": i, "weapon": w, "text": TranslationServer.translate(Parts.slot_name(key, s)),
				"state": [txt, UiTheme.INK_GAIN if trial else UiTheme.INK]})
		info["row"] = cur_slot
		var code := Parts.encode(key, choice)
		info["def"] = Weapons.def_build(w, Weapons.build_of(0, code))
		info["cmp_def"] = Weapons.def(w)
		info["force_vs"] = true
		info["carried"] = false
		info["cmp_head"] = TranslationServer.translate("COMPARED WITH THE FACTORY %s") % String(d.name)
		if int(f.locker_preset) >= 0:
			info["cmp_head"] += "  ·  " + TranslationServer.translate("SET %d") % (int(f.locker_preset) + 1)
		var sel_part := String(choice.get(String(slots[cur_slot]), "")) if not slots.is_empty() else ""
		info["note"] = TranslationServer.translate("Factory part: no gain, no cost.") if sel_part == "" else TranslationServer.translate(String(Parts.get_part(sel_part)["desc"]))
		var preset := int(f.locker_preset)
		var has_sets := false
		for k in Profile.PRESETS:
			has_sets = has_sets or not Profile.preset(key, k).is_empty()
		var bl2: Array = [{"text": Actions.fmt(TranslationServer.translate("[{menu_accept}]  Take with these parts")), "style": "ready"}]
		if has_sets:
			bl2.append({"text": Actions.fmt(TranslationServer.translate("[{menu_alt}]  Next saved set")) if preset >= 0
				else Actions.fmt(TranslationServer.translate("[{menu_alt}]  Load saved set")), "style": "wait"})
		info["buttons"] = bl2
		var tp: Array = [StationKit.tape_entry("rows", ArmoryView.cap("menu_up") + " " + ArmoryView.cap("menu_down") + " " + TranslationServer.translate("Slot")),
			StationKit.tape_entry("tabs", ArmoryView.cap("menu_left") + " " + ArmoryView.cap("menu_right") + " " + TranslationServer.translate("Part"))]
		if has_sets:
			tp.append(StationKit.tape_entry("extra", ArmoryView.cap("menu_alt") + " " + TranslationServer.translate("Set")))
		tp.append(StationKit.tape_entry("act", ArmoryView.cap("menu_accept") + " " + TranslationServer.translate("Take")))
		tp.append(StationKit.tape_entry("close", ArmoryView.cap("interact") + " " + TranslationServer.translate("Back")))           # [E] = menu_back (Esc to pauza)
		info["tape"] = StationKit.tape_sorted(tp)
	info["rows"] = rows
	return info

## Krótki opis broni w wierszu: kaliber i magazynek albo rodzaj broni specjalnej.
static func kind_text(d: WeaponDef) -> String:
	if d.is_continuous():
		return TranslationServer.translate("beam") if d.kind == WeaponDef.Kind.BEAM else TranslationServer.translate("flame")
	if d.kind == WeaponDef.Kind.RAIL:
		return TranslationServer.translate("rail")
	if String(d.caliber) == "":
		return TranslationServer.translate("%d rds") % int(d.mag)                # mikrorakiety, harpun — bez kalibru naboju
	return TranslationServer.translate("%s · %d rds") % [String(d.caliber), int(d.mag)]

# ---------------------------------------------------------------- karta: mysz

## Klik w wiersz: zaznacza; klik w zaznaczony bierze broń (lista) albo zmienia część w gnieździe (gniazda) — jak dawna lista.
func _on_row(row: int) -> void:
	if fp.locker_parts:
		if row == int(fp.locker_slot):
			fp.locker_cycle(1)
		else:
			fp.locker_slot = row
	elif row == int(fp.locker_sel):
		fp.locker_pick(row)
	else:
		fp.locker_sel = row

func _on_tab(i: int) -> void:
	if i == 0:
		fp.locker_parts = false
	elif not fp.locker_parts:
		fp.locker_open_parts(int(fp.locker_sel))

func _on_take(i: int) -> void:
	if fp.locker_parts:
		if i == 0:
			fp.locker_try()
		else:
			fp.locker_next_preset()
	elif i == 0:
		fp.locker_pick(int(fp.locker_sel))
	else:
		fp.locker_open_parts(int(fp.locker_sel))

# ---------------------------------------------------------------- klatka

## Co klatkę (range_view._process): bronie z szafy w rękach gracza znikają ze stojaka, wybrana wysuwa się, półka z częściami, karta i klawisz.
func tick(delta := 1.0 / 60.0) -> void:
	var wc = fp.player.weapons
	var own: Array = (fp._kit.get("loadout", []) as Array)
	var open := bool(fp.locker_open)
	var parts := open and bool(fp.locker_parts)
	amount = move_toward(amount, 1.0 if open else 0.0, delta * CAM_IN)
	_tray_t = move_toward(_tray_t, 1.0 if parts else 0.0, delta * 3.0)
	var ids: Array = fp.locker_weapons()
	var sel_w := int(ids[clampi(int(fp.locker_sel), 0, ids.size() - 1)]) if open and not parts else -1
	var tray_w := int(fp.locker_w) if _tray_t > 0.0 else -1
	for w in _guns:
		var g := _guns[w] as Node3D
		g.visible = not (wc.carries(int(w)) and not own.has(int(w))) and int(w) != tray_w
		var out := SLIDE if int(w) == sel_w else 0.0
		var hp: Vector3 = _home[w]
		g.position.x = move_toward(g.position.x, hp.x + out, delta * 0.9)
	_tick_tray()
	_sync_key_letter()
	_key.visible = amount < 0.5                                   # przy otwartej karcie klawisz [F] jest na taśmie karty
	_ui.visible = open or amount > 0.01
	if not _ui.visible:
		return
	_ui.size = view.get_viewport().get_visible_rect().size / UI_SCALE
	var sig := "%d|%d|%d|%d|%s|%d|%d|%s|%s|%d" % [int(fp.locker_sel), int(parts), int(fp.locker_w), int(fp.locker_slot), str(fp.locker_choice),
		int(fp.locker_preset), int(wc.cur().id), str(wc.loadout), TranslationServer.get_locale(), int(Actions.pad_mode)]
	if sig != _card_key and open:
		_card_key = sig
		card.fill(card_info(fp))
	if not card.size.is_equal_approx(card.get_combined_minimum_size()):
		card.reset_size()
	var e := smoothstep(0.0, 1.0, amount)
	var k := card_scale(_ui.size, card.size.y)
	card.scale = Vector2.ONE * k
	# STATION_UX_PLAN.md S0 (D3a): góra karty jak przy stanowiskach kryjówki i gablotach
	card.position = Vector2(roundf(_ui.size.x - card.size.x * k - CARD_EDGE + 12.0 * (1.0 - e)), StationKit.CARD_TOP)
	card.modulate.a = e

## Półka z filcem: wysuwa się spod kolb w zakładce CZĘŚCI; broń na niej z częściami z karty (przebudowa przy zmianie części).
func _tick_tray() -> void:
	_tray.visible = _tray_t > 0.001
	if not _tray.visible:
		return
	var e := smoothstep(0.0, 1.0, _tray_t)
	var front := POS.x + SIZE.x * 0.5
	_tray.position = Vector3(front - TRAY_OUT * 0.5 + TRAY_OUT * e, TRAY_Y, POS.z)
	var w := int(fp.locker_w)
	if not Weapons.is_valid(w):
		return
	var key := String(Weapons.def(w).key)
	var code := Parts.encode(key, fp.locker_choice)
	var sig := "%s:%d" % [key, code]
	if sig == _tray_sig:
		return
	_tray_sig = sig
	if _tray_gun != null:
		_tray_gun.queue_free()
		_tray_gun = null
	if not ResourceLoader.exists(Char3D.DIR + "gun_%s.glb" % key):
		return
	_tray_gun = GunModel.build(key, Parts.decode(key, code), Char3D.gun_info(key)["muzzle"])
	_no_shadow(_tray_gun)
	# układ broni: x lufa, y góra, z prawo → leży na lewym boku, lufą w głąb tunelu (−z), prawy bok do góry i do kamery
	var xa := Vector3(0, 0, -1)
	var za := Vector3(0.5, 0.866, 0.0)
	_tray_gun.basis = Basis(xa, za.cross(xa), za)
	_tray.add_child(_tray_gun)
	var bb := _bounds(_tray_gun)
	var inv := _tray.global_transform.affine_inverse()
	var lb := inv * bb
	_tray_gun.position += Vector3(-lb.get_center().x, 0.012 - lb.position.y, -lb.get_center().z)

## Kamera tunelu przy otwartej karcie (range_view._process): z bieżącego widoku `base` do oka nad przegrodą, patrząc na stojak albo półkę.
## Szafa stoi w środku wolnego pasa obok karty — obrót o kąt, pod którym ten środek leży od osi kamery (`fov` pionowy, `aspect` szer./wys.).
func cam(base: Transform3D, fov: float, aspect: float) -> Transform3D:
	var s := smoothstep(0.0, 1.0, amount)
	if s <= 0.0:
		return base
	var t := locker_cam(_tray_t, band(), fov, aspect)
	var q := base.basis.get_rotation_quaternion().slerp(t.basis.get_rotation_quaternion(), s)
	return Transform3D(Basis(q), base.origin.lerp(t.origin, s))

## Część szerokości ekranu wolna od karty (0..1).
func band() -> float:
	if _ui == null or _ui.size.x <= 0.0:
		return 0.55
	return clampf(card.position.x / _ui.size.x, 0.3, 1.0)

## Ustawienie kamery przy szafie: `tray` 0..1 (stojak → półka), `free` — wolny pas ekranu od lewej.
static func locker_cam(tray: float, free: float, fov: float, aspect: float) -> Transform3D:
	var look := CAM_LOOK.lerp(CAM_LOOK_TRAY, smoothstep(0.0, 1.0, tray))
	var b := Basis.looking_at(look - CAM_EYE, Vector3.UP)
	var ndc := free - 1.0                                       # środek wolnego pasa w NDC (−1 … 1)
	var off := atan(ndc * tan(deg_to_rad(fov) * 0.5) * aspect)
	return Transform3D(Basis(Vector3.UP, off) * b, CAM_EYE)
