extends Node
## Wyposażenie kryjówki w widoku 3D (część `view3d.gd`): drzwi wyjścia i strzelnicy, rekwizyty (hub_prop.gd), stanowiska i ich stan, pamiątki, meble, właz,
## kable, tabliczki i plandeki na uśpionych stanowiskach (HUB_LAYOUT_PLAN.md).

const VIEW := preload("res://scripts/view3d.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Tapes := preload("res://scripts/tapes.gd")
const HubProp := preload("res://scripts/hub_prop.gd")
const Weapons := preload("res://scripts/weapons.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const HubSigns := preload("res://scripts/hub_signs.gd")
const Weather := preload("res://scripts/weather.gd")
const HubDoor3D := preload("res://scripts/hubdoor3d.gd")
const Tarp3D := preload("res://scripts/tarp3d.gd")
const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const RangeDoor := preload("res://scripts/range3d/range_door.gd")
const StationState3D := preload("res://scripts/station_state3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

var _view: VIEW               ## właściciel: wspólny stan widoku i pozostałe części

# ---------------------------------------------------------------- drzwi wyjścia z kryjówki

const LD_STATE_COLORS := [Color(0.95, 0.16, 0.10), Color(1.0, 0.62, 0.12), Color(0.35, 1.0, 0.45)]   ## lampa ON AIR: nikt / część drużyny / wszyscy gotowi
const LAMP_W := 0.8                       ## szerokość lampy ON AIR [m], dzielona na pola: jedno na człowieka
const LAMP_GAP := 0.05
const LAMP_IDLE := 0.35                   ## żar pola, którego gracz jeszcze nie jest gotowy; zapalone pulsuje między nim a 3 i nigdy nie jest ciemniejsze
var _launch_doors := {}                   ## id węzła drzwi (launch_door.gd) → {root, lamp, laid, light, …}

## Drzwi bunkrowe na końcu strefy startu: rama i skrzydło w tylnej ścianie, lampa ON AIR nad nimi i pasy ostrzegawcze na podłodze strefy.
## Gotowość drużyny widać na lampie bez rozróżniania barw: zapalonych pól jest tyle, ilu gotowych, a światło pulsuje, dopóki na kogoś czeka,
## i świeci równo, gdy trwa odliczanie. Odtwarzane po przebudowie geometrii mapy (korzeń wisi w `_geo`).
func _sync_launch_doors() -> void:
	for id in _launch_doors.keys():
		if not is_instance_valid((_launch_doors[id] as Dictionary)["root"]):
			_launch_doors.erase(id)
	for n in get_tree().get_nodes_in_group("launch_door"):
		if not (n is Node2D) or _view._geo_key == "":
			continue
		var d = _launch_doors.get(n.get_instance_id())
		if d == null:
			if not _view.turn():
				continue
			d = _build_launch_door(n as Node2D)
			_launch_doors[n.get_instance_id()] = d
		var st := clampi(int(n.get("state")), 0, 2)
		var cancel := float(n.get("cancel"))
		var col: Color = (LD_STATE_COLORS[st] as Color).lerp(LD_STATE_COLORS[0], clampf(cancel * 2.0, 0.0, 1.0))
		var t := float(Time.get_ticks_msec()) * 0.001
		var pulse := 0.55 + 0.45 * sin(t * 8.0) if st == 1 else 1.0
		var total := clampi(int(n.get("total")), 1, 4)
		var ready_n := int(n.get("ready_n"))
		var lamp: Array = d["lamp"]
		var w := (LAMP_W + LAMP_GAP) / float(total) - LAMP_GAP
		for i in lamp.size():
			var lmi: MeshInstance3D = lamp[i]["mi"]
			if int(d["laid"]) != total:                    # ktoś dołączył albo wyszedł
				lmi.visible = i < total
				lmi.scale.x = w
				lmi.position.x = (w - LAMP_W) * 0.5 + float(i) * (w + LAMP_GAP)
			var lm: StandardMaterial3D = lamp[i]["mat"]
			lm.albedo_color = col if i < ready_n else LD_STATE_COLORS[0]
			lm.emission = lm.albedo_color
			lm.emission_energy_multiplier = lerpf(LAMP_IDLE, 3.0, pulse) if i < ready_n else LAMP_IDLE
		d["laid"] = total
		var lt := d["light"] as OmniLight3D
		lt.light_color = col
		lt.light_energy = 1.6 * pulse + 2.0 * cancel
		# pad, kurtyna i światło nad strefą: kolor stanu, siła rośnie od pustej strefy przez część drużyny do odliczania
		var pad_a: float = [0.10, 0.24, 0.34][st] * pulse + 0.25 * cancel
		var k: float = [0.0, 0.5, 0.85][st] * pulse + 0.6 * cancel
		(d["pad"] as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, pad_a)
		var cm := d["curtain"] as ShaderMaterial
		cm.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
		cm.set_shader_parameter("k", k)
		var spot := d["spot"] as SpotLight3D
		spot.light_color = col
		spot.light_energy = float([0.0, 1.2, 2.6][st]) * pulse + 2.0 * cancel
		# sloty graczy: jedno pole na człowieka, zapalone u gotowych
		var slots: Array = d["slots"]
		for i in slots.size():
			var sm: StandardMaterial3D = slots[i]["mat"]
			var on := i < ready_n
			(slots[i]["mi"] as MeshInstance3D).visible = i < total
			sm.albedo_color = col if on else Color(0.16, 0.13, 0.11)
			sm.emission = col if on else Color(0.0, 0.0, 0.0)
			sm.emission_energy_multiplier = 2.2 if on else 0.0
		# licznik gotowych pod lampą; odliczanie pokazuje tylko HUD (cyfra na drzwiach i kogut usunięte w 1.7.307 — dublowały HUD)
		var count := d["count"] as Label3D
		count.text = "%d / %d" % [ready_n, maxi(1, int(n.get("total")))]
		count.modulate = Color(col.r, col.g, col.b, 0.85)

## Szerokość napisu `lbl` w metrach (czcionka `font` albo domyślna).
func _label_w(lbl: Label3D, font: Font) -> float:
	var f := font if font != null else ThemeDB.fallback_font
	return f.get_string_size(lbl.text, HORIZONTAL_ALIGNMENT_LEFT, -1, lbl.font_size).x * lbl.pixel_size

## Ciemna płyta z obrzeżem za napisem, jak tabliczki stanowisk: jasny napis na jasnym tynku (`plaster3d.gd`) tracił ok. 40% kontrastu.
func _sign_plate(root: Node3D, lbl: Label3D, font: Font, at: Vector3) -> void:
	var w := _label_w(lbl, font) + HubSigns.PAD_M * 2.0
	var h := float(lbl.font_size) * lbl.pixel_size * 0.85
	_ld_box(root, Vector3(w + 0.06, h + 0.06, 0.03), at + Vector3(0.0, 0.0, -0.02), _hp_mat(Color(0.2, 0.19, 0.17), 0.7, 0.5))
	_ld_box(root, Vector3(w, h, 0.03), at, _hp_mat(Color(0.07, 0.075, 0.07), 0.3, 0.75))

## Ciemny pas farby na ścianie pod napisem malowanym szablonem (z tego samego powodu co `_sign_plate`).
func _paint_band(root: Node3D, lbl: Label3D, font: Font, at: Vector3) -> void:
	var w := _label_w(lbl, font) + 0.5
	var h := float(lbl.font_size) * lbl.pixel_size * 0.95
	var mi := _ld_box(root, Vector3(w, h, 0.004), at, _hp_mat(Color(0.035, 0.04, 0.034), 0.0, 0.7))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _ld_box(root: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.layers = VIEW.LAYER_WORLD
	mi.position = pos
	root.add_child(mi)
	return mi

func _build_launch_door(n: Node2D) -> Dictionary:
	var zone: Rect2 = n.get("zone")
	var root := Node3D.new()
	root.name = "LaunchDoor"
	_view._geo.add_child(root)
	var foot := Level3D.px_to_m(n.global_position)
	root.position = Vector3(foot.x, foot.y, 0.0)
	HubDoor3D.build(root, "launch", VIEW.LAYER_WORLD)                                        # ościeżnica w murze, skrzydło z kołem zamka
	var lamp: Array = []                              # lampa ON AIR nad drzwiami: pola rozkłada _sync_launch_doors, gdy zna liczbę ludzi
	for i in 4:
		var lm := StandardMaterial3D.new()
		lm.emission_enabled = true
		lamp.append({"mat": lm, "mi": _ld_box(root, Vector3(1.0, 0.24, 0.1), Vector3(0.0, 3.25, -1.74), lm)})
	_ld_box(root, Vector3(LAMP_W + 0.12, 0.36, 0.09), Vector3(0.0, 3.25, -1.765), _hp_mat(Color(0.03, 0.03, 0.03), 0.0, 0.85))      # ciemna obudowa: bez niej pola zlewają się ze sobą i ze ścianą, którą oświetlają
	var light := OmniLight3D.new()
	light.omni_range = 5.5
	light.light_volumetric_fog_energy = 0.8
	light.layers = VIEW.LAYER_WORLD | VIEW.LAYER_ACTORS
	light.position = Vector3(0.0, 3.0, -1.2)
	root.add_child(light)
	# pasy ostrzegawcze (żółto-czarne) wzdłuż przodu i tyłu strefy
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			img.set_pixel(x, y, Color(0.92, 0.72, 0.10) if ((x + y) / 4) % 2 == 0 else Color(0.06, 0.06, 0.05))
	var tex := ImageTexture.create_from_image(img)
	var hz := StandardMaterial3D.new()
	hz.albedo_texture = tex
	hz.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	hz.roughness = 0.9
	var wm := zone.size.x * VIEW.PX
	hz.uv1_scale = Vector3(wm / 0.12, 1.0, 1.0)
	var cx := zone.get_center().x * VIEW.PX - foot.x
	for zz in [0.55, -0.55]:
		_ld_box(root, Vector3(wm, 0.012, 0.12), Vector3(cx, 0.008, zz), hz)
	# pad na podłodze strefy (świecący, z krawędziami), kurtyna światła, światło z sufitu, sloty graczy i napis na ścianie
	var cxm := zone.get_center().x * VIEW.PX - foot.x
	var pad_mat := StandardMaterial3D.new()
	pad_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pad_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pad_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pad_mat.albedo_color = Color(0.9, 0.2, 0.1, 0.1)
	var pad := _ld_box(root, Vector3(wm, 0.01, 1.3), Vector3(cxm, 0.012, 0.0), pad_mat)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# kurtyna: poświata od padu w górę, gaśnie do zera na 2 m nad podłogą (jasność z wysokości, nie z UV: dawniej świeciła też górna krawędź
	# quada — biały pas nad głowami na całą szerokość strefy, prześwietlony przez glow; usunięty w 1.7.307)
	var csh := PipeWarm.shader("shader_type spatial;\nrender_mode unshaded, blend_add, cull_disabled, depth_draw_never;\nuniform vec3 col : source_color = vec3(0.3, 1.0, 0.4);\nuniform float k = 0.0;\nuniform float half_h = 1.7;\nvarying float v_h;\nvoid vertex() {\n	v_h = VERTEX.y + half_h;\n}\nvoid fragment() {\n	float v = pow(clamp(1.0 - v_h / 2.0, 0.0, 1.0), 2.0);\n	float h = smoothstep(0.0, 0.06, UV.x) * smoothstep(1.0, 0.94, UV.x);\n	float rays = 0.7 + 0.3 * sin(UV.x * 70.0 + TIME * 1.4);\n	ALBEDO = col * k * 0.45 * v * h * rays;\n}\n")
	var curtain_mat := ShaderMaterial.new()
	curtain_mat.shader = csh
	var cq := QuadMesh.new()
	cq.size = Vector2(wm, 3.4)
	var cmi := MeshInstance3D.new()
	cmi.mesh = cq
	cmi.material_override = curtain_mat
	cmi.layers = VIEW.LAYER_WORLD
	cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cmi.position = Vector3(cxm, 1.7, -0.45)
	root.add_child(cmi)
	var spot := SpotLight3D.new()
	spot.spot_range = 9.0
	spot.spot_angle = 52.0
	spot.light_volumetric_fog_energy = 1.2
	spot.layers = VIEW.LAYER_WORLD | VIEW.LAYER_ACTORS
	spot.position = Vector3(cxm, 7.8, 0.3)
	spot.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)
	root.add_child(spot)
	var slots: Array = []
	for i in 4:
		var sm := StandardMaterial3D.new()
		sm.emission_enabled = true
		sm.albedo_color = Color(0.16, 0.13, 0.11)
		var smi := _ld_box(root, Vector3(1.0, 0.025, 0.16), Vector3(cxm + (float(i) - 1.5) * 2.1, 0.02, 0.62), sm)
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		slots.append({"mat": sm, "mi": smi})
	var font := UiTheme.heading_font()
	var count := Label3D.new()
	count.font_size = 72
	count.pixel_size = 0.007
	count.shaded = false
	count.outline_size = 8
	count.outline_modulate = Color(0.0, 0.0, 0.0, 0.9)
	count.layers = VIEW.LAYER_WORLD
	count.position = Vector3(0.0, 3.85, -1.72)
	if font != null:
		count.font = font
	root.add_child(count)
	var sign_l := Label3D.new()
	sign_l.text = tr("LAUNCH ZONE")
	sign_l.font_size = 96
	sign_l.pixel_size = 0.008
	sign_l.shaded = false
	sign_l.modulate = Color(0.85, 0.66, 0.28, 0.85)
	sign_l.outline_size = 6
	sign_l.outline_modulate = Color(0.0, 0.0, 0.0, 0.8)
	sign_l.layers = VIEW.LAYER_WORLD
	sign_l.position = Vector3(cxm - wm * 0.5 + 3.2, 4.3, -1.88)
	_paint_band(root, sign_l, font, Vector3(sign_l.position.x, sign_l.position.y, -2.095))
	if font != null:
		sign_l.font = font
	root.add_child(sign_l)
	return {"root": root, "lamp": lamp, "laid": 0, "light": light, "pad": pad_mat, "curtain": curtain_mat, "spot": spot, "slots": slots, "count": count}

# ---------------------------------------------------------------- strzelnica FPP (range_door.gd)

var _range_doors := {}                    ## id węzła drzwi strzelnicy → {root, lamp, light, rows}

## Drzwi strzelnicy w tylnej ścianie magazynu: stalowe skrzydło z wizjerem i pochwytem, napis RANGE, czerwona lampa „w użyciu” (ktoś z drużyny
## jest w tunelu — `player.in_range`) i tablica rekordów drużyny na ścianie obok (najlepsze czasy z serwera, `board`).
func _sync_range_doors() -> void:
	for id in _range_doors.keys():
		if not is_instance_valid((_range_doors[id] as Dictionary)["root"]):
			_range_doors.erase(id)
	for n in get_tree().get_nodes_in_group("range_door"):
		if not (n is Node2D) or _view._geo_key == "":
			continue
		var d = _range_doors.get(n.get_instance_id())
		if d == null:
			if not _view.turn():
				continue
			d = _build_range_door(n as Node2D)
			_range_doors[n.get_instance_id()] = d
		var busy := false
		for p in get_tree().get_nodes_in_group("players"):
			if bool(p.get("in_range")):
				busy = true
				break
		var t := float(Time.get_ticks_msec()) * 0.001
		var k := (0.75 + 0.25 * sin(t * 5.0)) if busy else 0.0
		(d["lamp"] as StandardMaterial3D).emission_energy_multiplier = 0.02 + 3.0 * k
		(d["light"] as OmniLight3D).light_energy = 1.2 * k
		var lines := PackedStringArray()
		for ex in RangeSim.EXERCISES:                                     # każde ćwiczenie ma swoją część tablicy (range_door.rows)
			var b: Array = n.call("rows", ex)
			lines.append(RangeDoor.exercise_name(ex).to_upper())
			for i in BOARD_ROWS:
				# wiersze równej długości (czcionka o stałej szerokości): kolumny stoją równo także przy pustych wierszach
				if i < b.size():
					var e: Dictionary = b[i]
					lines.append("%d  %-3s %7s  %-9s" % [i + 1, String(e["who"]), "%.2f s" % float(e["t"]), Weapons.def(int(e["w"])).name])
				else:
					lines.append("%d  %-3s %7s  %-9s" % [i + 1, "—", "", ""])
		(d["rows"] as Label3D).text = "\n".join(lines)

const BOARD_ROWS := 3                     ## wierszy tablicy rekordów przy drzwiach strzelnicy na ćwiczenie

func _build_range_door(n: Node2D) -> Dictionary:
	var root := Node3D.new()
	root.name = "RangeDoor"
	_view._geo.add_child(root)
	var foot := Level3D.px_to_m(n.global_position)
	root.position = Vector3(foot.x, foot.y, 0.0)
	var steel := _hp_mat(Color(0.17, 0.16, 0.15), 0.6, 0.55)
	HubDoor3D.build(root, "range", VIEW.LAYER_WORLD)                                         # ościeżnica, skrzydło z wizjerem i pochwytem
	var font := UiTheme.heading_font()
	var sign_l := Label3D.new()
	sign_l.text = tr("RANGE")
	sign_l.font_size = 72
	sign_l.pixel_size = 0.0065
	sign_l.shaded = true
	sign_l.modulate = Color(0.86, 0.8, 0.66)
	sign_l.layers = VIEW.LAYER_WORLD
	sign_l.position = Vector3(0.0, 2.95, -1.76)
	_sign_plate(root, sign_l, font, Vector3(0.0, 2.95, -1.79))
	if font != null:
		sign_l.font = font
	root.add_child(sign_l)
	var lamp := StandardMaterial3D.new()
	lamp.emission_enabled = true
	lamp.albedo_color = Color(0.16, 0.03, 0.02)                    # zgaszona: ciemne szkło
	lamp.emission = Color(1.0, 0.12, 0.06)
	_ld_box(root, Vector3(0.16, 0.16, 0.12), Vector3(0.98, 2.35, -1.8), lamp)               # lampa „w użyciu”
	_ld_box(root, Vector3(0.34, 0.1, 0.22), Vector3(0.0, 3.45, -1.7), steel)                 # lampa w koszu nad drzwiami
	var bulb := OmniLight3D.new()
	bulb.light_color = Color(1.0, 0.8, 0.55)
	bulb.omni_range = 4.0
	bulb.light_energy = 1.6
	bulb.shadow_enabled = true
	bulb.light_volumetric_fog_energy = 0.8
	bulb.layers = VIEW.LAYER_WORLD | VIEW.LAYER_ACTORS
	bulb.position = Vector3(0.0, 3.3, -1.25)
	root.add_child(bulb)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.16, 0.08)
	light.omni_range = 3.0
	light.light_energy = 0.0
	light.layers = VIEW.LAYER_WORLD | VIEW.LAYER_ACTORS
	light.position = Vector3(0.98, 2.3, -1.4)
	root.add_child(light)
	# tablica rekordów: czarna płyta w drewnianej ramie, kreda (jak ściana wyników), lampka nad nią
	var bx := 2.3
	_ld_box(root, Vector3(2.15, 1.45, 0.06), Vector3(bx, 1.75, -1.86), _hp_mat(Color(0.25, 0.16, 0.09), 0.0, 0.8))
	_ld_box(root, Vector3(2.0, 1.3, 0.04), Vector3(bx, 1.75, -1.82), _hp_mat(Color(0.045, 0.05, 0.045), 0.0, 0.9))
	var title := Label3D.new()
	title.text = tr("RANGE · SQUAD")
	title.font_size = 48
	title.pixel_size = 0.0045
	title.modulate = Color(0.93, 0.82, 0.5)
	title.shaded = true
	title.layers = VIEW.LAYER_WORLD
	title.position = Vector3(bx, 2.25, -1.795)
	if font != null:
		title.font = font
	root.add_child(title)
	var rows := Label3D.new()
	rows.font_size = 26
	rows.line_spacing = -7.0                                      # osiem wierszy mieści się na płycie (przy −4 ostatni leżał na ramie)
	rows.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	rows.pixel_size = 0.0045
	rows.modulate = Color(0.86, 0.87, 0.82)
	rows.shaded = true
	rows.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	rows.layers = VIEW.LAYER_WORLD
	rows.position = Vector3(bx - 0.88, 2.12, -1.795)                # wyrównanie do lewej zaczyna tekst w punkcie węzła: lewy brzeg płyty
	var mono := UiTheme.mono_font()                               # stała szerokość: kolumny czasów równo pod sobą
	if mono != null:
		rows.font = mono
	root.add_child(rows)
	var bl := OmniLight3D.new()
	bl.light_color = Color(1.0, 0.85, 0.6)
	bl.omni_range = 2.6
	bl.light_energy = 0.9
	bl.layers = VIEW.LAYER_WORLD
	bl.position = Vector3(bx, 2.75, -1.2)
	root.add_child(bl)
	return {"root": root, "lamp": lamp, "light": light, "rows": rows}

# ---------------------------------------------------------------- rekwizyty kryjówki (hub_prop.gd)

const HubWindow := preload("res://scripts/hub_window.gd")    ## okno radiostacji z pogodą za szybą
const HubWindowFx := preload("res://scripts/weather_fx.gd")  ## dev_flash (--shotflash) także dla okna radiostacji
const HUB_PROP_MODELS := {"generator": 1.0, "compressor": 1.0, "barrel": 1.0, "crate": 1.0, "mil_crate": 1.0, "scrap_pile": 1.0}   ## modele z art/items3d/ i ich skala względem piksela świata
const HUB_PROP_Z := -1.1                  ## głębia rekwizytów maszynowni (przy ścianie, za płaszczyzną gry)
var _hub_props3d := {}                    ## id węzła hub_prop.gd → {root, kind, ...}

## Rekwizyty z HUB_PROPS: modele maszynowni i magazynu, rury pod stropem, zamknięte drzwi D-7 (czerwony pas pod nimi błyska przy stukaniu)
## i okno radiostacji, w którym widać prognozowaną pogodę (clear / rain / storm / fog). Odtwarzane po przebudowie geometrii mapy.
func _sync_hub_props() -> void:
	for id in _hub_props3d.keys():
		if not is_instance_valid((_hub_props3d[id] as Dictionary)["root"]):
			_hub_props3d.erase(id)
	for n in get_tree().get_nodes_in_group("hub_props"):
		if not (n is Node2D) or _view._geo_key == "":
			continue
		var d = _hub_props3d.get(n.get_instance_id())
		if d == null:
			if not _view.turn():
				continue
			d = _build_hub_prop(n as Node2D)
			_hub_props3d[n.get_instance_id()] = d
		var t := float(Time.get_ticks_msec()) * 0.001
		match String(d["kind"]):
			"generator":
				var f := HubProp.generator_light(t, Weather.forecast == "storm")     # burza: lampa przy generatorze na chwilę siada
				(d["light"] as OmniLight3D).light_energy = 2.4 * f
			"d7":
				var k := float(n.get("knock_flash"))
				(d["mat"] as StandardMaterial3D).emission_energy_multiplier = 1.2 + 3.0 * k
				(d["light"] as OmniLight3D).light_energy = 0.5 + 1.6 * k
			"stove":
				(d["light"] as OmniLight3D).light_energy = 1.3 * HubProp.stove_light(t)
			"memento":
				(d["root"] as Node3D).visible = Tapes.set_complete(String(d["map"]), Profile.tapes)   # zestaw taśm K4: archiwum lokalnego gracza
			"recorder":
				var on := Tapes.all_complete(Profile.tapes)
				(d["root"] as Node3D).visible = on
				if on:
					var reels: Array = d["reels"]
					(reels[0] as Node3D).rotation.y = -t * 1.3                   # pełniejsza szpula oddaje taśmę wolniej
					(reels[1] as Node3D).rotation.y = -t * 1.8
					(d["vu"] as StandardMaterial3D).emission_energy_multiplier = 1.0 + 0.5 * absf(sin(t * 7.3) * sin(t * 2.9 + 0.4))
			"window":
				d["tw"] = float(d.get("tw", 0.0)) + get_process_delta_time()             # czas gry (nagrania Movie Maker: błyski w tempie obrazu)
				HubWindow.sync(d["mat"] as ShaderMaterial, d["light"] as OmniLight3D, Weather.forecast, float(d["tw"]), Settings.weather_fx_idx, HubWindowFx.dev_flash)

## Wyposażenie stanowisk warsztatu (grupa „station_props”, np. lathe_bench.gd): węzeł niesie `station_props` — listę
## [model z art/items3d/, przesunięcie x w pikselach świata, głębia z w m] — a widok stawia modele w skali 1 jednostka = 1 piksel świata,
## stopami na podłodze przy węźle, tak jak rekwizyty maszynowni. Budowane raz na węzeł (stanowisko się nie rusza).
var _station_props3d := {}                  ## id węzła → korzeń Node3D

func _sync_station_props() -> void:
	for id in _station_props3d.keys():
		if not is_instance_valid(_station_props3d[id]):
			_station_props3d.erase(id)
	for n in get_tree().get_nodes_in_group("station_props"):
		if not (n is Node2D) or _view._geo_key == "" or _station_props3d.has(n.get_instance_id()) or not _view.turn():
			continue
		var root := Node3D.new()
		root.name = "StationProps_" + String(n.name)
		_view._geo.add_child(root)
		var foot := Level3D.px_to_m((n as Node2D).global_position)
		root.position = Vector3(foot.x, foot.y, 0.0)
		for e in n.get("station_props"):
			var m := _view._item_model(String(e[0]))
			if m == null:
				continue
			m.scale = Vector3(VIEW.PX, VIEW.PX, VIEW.PX)
			m.position = Vector3(float(e[1]) * VIEW.PX, 0.0, float(e[2]))
			root.add_child(m)
		_station_props3d[n.get_instance_id()] = root
		if String(n.get("mode")) in STATE_MODES:
			_station_state[n.get_instance_id()] = StationState3D.new(String(n.get("mode")), root, n.get("station_props"), _view._item_model, n as Node2D)

## Stan stanowisk w świecie (WORKSHOP_IMMERSION_PLAN.md R4, station_state3d.gd): pudełka na prasie, przedmiot w tokarce, słoje w pracowni,
## broń w imadle, kartka na szafce — przebudowa tylko przy zmianie `Scrap` / `Profile`, obrót wałka co klatkę.
const STATE_MODES := ["press", "lathe", "lab", "bench", "service", "locker", "pyro"]      ## service — broń pracującego na stole (I1); pyro — przedmioty karty (PYRO_CLARITY_PLAN.md D6)
var _station_state := {}                    ## id węzła stanowiska → StationState3D

func _sync_station_state(delta: float) -> void:
	for id in _station_state.keys():
		var st = _station_state[id]
		if not is_instance_valid(st.root):
			_station_state.erase(id)
			continue
		st.sync(delta)

func _hp_mat(col: Color, metal := 0.4, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = rough
	return m

func _build_hub_prop(n: Node2D) -> Dictionary:
	var kind := String(n.get("kind"))
	var args: Array = n.get("args")
	var root := Node3D.new()
	root.name = "HubProp_" + kind
	_view._geo.add_child(root)
	var foot := Level3D.px_to_m(n.global_position)
	root.position = Vector3(foot.x, foot.y, 0.0)
	var d := {"root": root, "kind": kind}
	if HUB_PROP_MODELS.has(kind):
		var m := _view._item_model(kind)
		if m != null:
			var sc := float(HUB_PROP_MODELS[kind])
			m.scale = Vector3(VIEW.PX, VIEW.PX, VIEW.PX) * sc
			m.position = Vector3(0.0, 0.0, HUB_PROP_Z + (0.5 if kind == "crate" or kind == "barrel" or kind == "scrap_pile" else 0.0))
			root.add_child(m)
		if kind == "generator":
			var lamp := OmniLight3D.new()                      # lampa w klatce nad generatorem
			lamp.light_color = Color(1.0, 0.82, 0.3)
			lamp.omni_range = 7.0
			lamp.light_energy = 2.4
			lamp.light_volumetric_fog_energy = 1.2
			lamp.layers = VIEW.LAYER_WORLD | VIEW.LAYER_ACTORS
			lamp.position = Vector3(0.0, 3.3, -0.5)
			root.add_child(lamp)
			_ld_box(root, Vector3(0.3, 0.12, 0.3), Vector3(0.0, 3.45, -0.5), _hp_mat(Color(0.12, 0.12, 0.1)))
			d["light"] = lamp
	elif kind == "pipes":
		var c1 := int(args[0]) if not args.is_empty() else int(n.position.x / 16.0) + 10
		var span := float(c1 - int(n.position.x / 16.0)) * Level3D.T
		var rust := _hp_mat(Color(0.30, 0.17, 0.10), 0.5, 0.8)
		for yy in [4.7, 5.15]:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.13
			cyl.bottom_radius = 0.13
			cyl.height = span
			var mi := MeshInstance3D.new()
			mi.mesh = cyl
			mi.material_override = rust
			mi.layers = VIEW.LAYER_WORLD
			mi.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
			mi.position = Vector3(span * 0.5, yy, -2.0)
			root.add_child(mi)
			for k in range(1, int(span / 3.2)):
				_ld_box(root, Vector3(0.1, 0.36, 0.36), Vector3(float(k) * 3.2, yy, -2.0), _hp_mat(Color(0.14, 0.12, 0.10), 0.6, 0.6))
	elif kind == "d7":
		HubDoor3D.build(root, "d7", VIEW.LAYER_WORLD)                                        # malowana blacha bez rdzy (minia = „wyważ”) zabita krzyżem z desek
		var pad := _view._item_model("padlock")
		if pad != null:
			pad.scale = Vector3(VIEW.PX, VIEW.PX, VIEW.PX) * float(VIEW.ITEM_SCALE.get("padlock", 0.4)) * 1.8
			pad.position = HubDoor3D.PADLOCK_AT                                             # na skobli przy zamku
			root.add_child(pad)
		var lab := Label3D.new()
		lab.text = "D-7"
		lab.font_size = 64
		lab.pixel_size = 0.007
		lab.modulate = Color(0.75, 0.74, 0.68)
		lab.shaded = true
		lab.position = Vector3(0.0, 3.25, -1.74)
		lab.layers = VIEW.LAYER_WORLD
		root.add_child(lab)
		var red := StandardMaterial3D.new()
		red.emission_enabled = true
		red.albedo_color = Color(0.9, 0.12, 0.08)
		red.emission = Color(1.0, 0.12, 0.08)
		red.emission_energy_multiplier = 1.2
		_ld_box(root, Vector3(1.7, 0.05, 0.1), Vector3(0.0, 0.04, -1.62), red)                       # pas światła spod drzwi
		var lt := OmniLight3D.new()
		lt.light_color = Color(1.0, 0.14, 0.08)
		lt.omni_range = 4.5
		lt.light_energy = 0.5
		lt.layers = VIEW.LAYER_WORLD | VIEW.LAYER_ACTORS
		lt.position = Vector3(0.0, 0.25, -1.0)
		root.add_child(lt)
		d["mat"] = red
		d["light"] = lt
	elif kind == "window":
		var wparts := HubWindow.build(root, (float(args[0]) if not args.is_empty() else 3.0) * Level3D.T, _ld_box, _hp_mat, VIEW.LAYER_WORLD, VIEW.LAYER_WORLD | VIEW.LAYER_ACTORS)
		d["mat"] = wparts[0]
		d["light"] = wparts[1]
	elif HubProp.FURNITURE.has(kind):
		_build_furniture(root, kind, args, d)
	elif kind == "hatch":
		_build_hatch(root, d)
	elif kind == "cables":
		_build_cables(root, n, args)
	elif kind == "memento":
		_build_memento(root, args, d)
	elif kind == "recorder":
		_build_recorder(root, args, d)
	return d

# ---------------------------------------------------------------- pamiątki zestawów taśm w kwaterach (DIG_LOOT_PLAN.md K4)

## Obrazki pamiątek (tools/gen_mementos.py) i sposób powieszenia: „frame” — odbitka w drewnianej ramce na sznurku i gwoździu,
## „tape” — kartka przyklejona taśmą, „pins” — kalka na czterech pinezkach.
const MEMENTO_ART := {
	"z1_m1": ["res://art/world3d/memento_patrol.png", "frame"],
	"z1_m2": ["res://art/world3d/memento_station.png", "tape"],
	"z1_m3": ["res://art/world3d/memento_sklad.png", "pins"],
}
const MEMENTO_W := 0.5                    ## szerokość obrazka [m] (4:3)
const MEMENTO_WALL := -1.93               ## głębia ściany kwater pod pamiątką [m]

## Pamiątka mapy na ścianie kwater: parametry [mapa, przesunięcie x w px, wysokość środka w m]. Widoczna tylko przy komplecie taśm mapy
## w archiwum lokalnego gracza (`_sync_hub_props`); budowana od razu, więc komplet zebrany na misji czeka w kryjówce bez przebudowy.
func _build_memento(root: Node3D, args: Array, d: Dictionary) -> void:
	var map_id := String(args[0]) if not args.is_empty() else ""
	root.position.x += (float(args[1]) if args.size() > 1 else 0.0) * VIEW.PX
	var y := float(args[2]) if args.size() > 2 else 2.45
	d["map"] = map_id
	root.visible = false
	var art: Array = MEMENTO_ART.get(map_id, ["", "frame"])
	var w := MEMENTO_W
	var h := w * 0.75
	var hang := Node3D.new()                                  # lekko krzywo, jak powieszone ręką
	hang.position = Vector3(0.0, y, MEMENTO_WALL)
	hang.rotation.z = [-0.035, 0.02, -0.015][Tapes.SET_MAPS.find(map_id) % 3] if Tapes.SET_MAPS.has(map_id) else 0.0
	root.add_child(hang)
	var pm := StandardMaterial3D.new()
	var tex: Texture2D = load(String(art[0])) if String(art[0]) != "" and ResourceLoader.exists(String(art[0])) else null
	pm.albedo_texture = tex
	pm.roughness = 0.55 if art[1] == "frame" else 0.9
	pm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var qm := QuadMesh.new()
	qm.size = Vector2(w, h)
	var pic := MeshInstance3D.new()
	pic.mesh = qm
	pic.material_override = pm
	pic.layers = VIEW.LAYER_WORLD
	pic.position = Vector3(0.0, 0.0, 0.035 if art[1] == "frame" else 0.012)
	hang.add_child(pic)
	match String(art[1]):
		"frame":
			var wood := _hp_mat(Color(0.20, 0.12, 0.07), 0.0, 0.6)
			var b := 0.035
			_ld_box(hang, Vector3(w + 2.0 * b, h + 2.0 * b, 0.012), Vector3(0.0, 0.0, 0.012), wood)              # plecy ramki
			for sy in [-1.0, 1.0]:
				_ld_box(hang, Vector3(w + 2.0 * b, b, 0.045), Vector3(0.0, sy * (h + b) * 0.5, 0.03), wood)
				_ld_box(hang, Vector3(b, h, 0.045), Vector3(sy * (w + b) * 0.5, 0.0, 0.03), wood)
			var cord := _hp_mat(Color(0.35, 0.3, 0.22), 0.0, 0.9)                                                 # sznurek do gwoździa
			var top := h * 0.5 + b
			for sx in [-1.0, 1.0]:
				var dx := w * 0.2
				var seg := _ld_box(hang, Vector3(0.006, 0.0, 0.006), Vector3(sx * dx * 0.5, top + 0.06, 0.008), cord)
				var ln := Vector2(dx, 0.12).length()
				(seg.mesh as BoxMesh).size = Vector3(0.006, ln, 0.006)
				seg.rotation.z = atan2(dx, 0.12) * sx
			_ld_cyl(hang, 0.008, 0.012, Vector3(0.0, top + 0.12, 0.006), _hp_mat(Color(0.25, 0.25, 0.25), 0.8, 0.4))
		"tape":
			var tm := _hp_mat(Color(0.78, 0.74, 0.58), 0.0, 0.5)
			for sx in [-1.0, 1.0]:
				var tp := _ld_box(hang, Vector3(0.09, 0.03, 0.002), Vector3(sx * (w * 0.5 - 0.02), h * 0.5 - 0.005, 0.014), tm)
				tp.rotation.z = -0.6 * sx
		"pins":
			var red := _hp_mat(Color(0.75, 0.08, 0.06), 0.1, 0.4)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var pin := MeshInstance3D.new()
					var sm := SphereMesh.new()
					sm.radius = 0.012
					sm.height = 0.024
					pin.mesh = sm
					pin.material_override = red
					pin.layers = VIEW.LAYER_WORLD
					pin.position = Vector3(sx * (w * 0.5 - 0.025), sy * (h * 0.5 - 0.025), 0.022)
					hang.add_child(pin)

## Magnetofon szpulowy na stole kwater za komplet wszystkich taśm: parametry [przesunięcie x w px, wysokość blatu w m, głębia z w m].
## Szpule kręcą się powoli, wskaźnik wysterowania drga (`_sync_hub_props`); bez dźwięku — taśmy słucha się w archiwum.
func _build_recorder(root: Node3D, args: Array, d: Dictionary) -> void:
	root.position.x += (float(args[0]) if not args.is_empty() else 0.0) * VIEW.PX
	var y := float(args[1]) if args.size() > 1 else 0.78
	var z := float(args[2]) if args.size() > 2 else -0.95
	root.visible = false
	var rec := Node3D.new()
	rec.position = Vector3(0.0, y, z)
	rec.rotation.y = -0.12
	root.add_child(rec)
	var case_m := _hp_mat(Color(0.26, 0.29, 0.24), 0.25, 0.5)
	var deck := _hp_mat(Color(0.55, 0.56, 0.54), 0.7, 0.35)
	_ld_box(rec, Vector3(0.42, 0.12, 0.30), Vector3(0.0, 0.06, 0.0), case_m)
	_ld_box(rec, Vector3(0.40, 0.006, 0.28), Vector3(0.0, 0.123, 0.0), deck)                       # płyta z szpulami
	var spool := _hp_mat(Color(0.10, 0.07, 0.05), 0.1, 0.5)
	var flange := _hp_mat(Color(0.32, 0.33, 0.35), 0.6, 0.4)
	var reels: Array = []
	for sx in [-1.0, 1.0]:
		var reel := Node3D.new()
		reel.position = Vector3(sx * 0.1, 0.126, -0.03)
		rec.add_child(reel)
		_ld_cyl(reel, 0.062 if sx < 0.0 else 0.045, 0.012, Vector3(0.0, 0.008, 0.0), spool)        # nawinięta taśma (lewa pełniejsza)
		_ld_cyl(reel, 0.078, 0.003, Vector3(0.0, 0.016, 0.0), flange)
		_ld_cyl(reel, 0.016, 0.022, Vector3(0.0, 0.012, 0.0), deck)
		for k in 3:                                                                               # szprychy: widać obrót
			var sp := _ld_box(reel, Vector3(0.11, 0.004, 0.012), Vector3(0.0, 0.019, 0.0), _hp_mat(Color(0.12, 0.12, 0.13), 0.5, 0.5))
			sp.rotation.y = float(k) * PI / 3.0
		reels.append(reel)
	_ld_box(rec, Vector3(0.18, 0.004, 0.003), Vector3(0.0, 0.134, 0.035), spool)                   # taśma między szpulami przez głowicę
	_ld_box(rec, Vector3(0.05, 0.022, 0.025), Vector3(0.0, 0.137, 0.05), deck)                     # głowica
	var vu := StandardMaterial3D.new()                                                            # wskaźnik wysterowania (bursztyn)
	vu.albedo_color = Color(0.3, 0.2, 0.05)
	vu.emission_enabled = true
	vu.emission = Color(1.0, 0.62, 0.18)
	vu.emission_energy_multiplier = 1.2
	_ld_box(rec, Vector3(0.08, 0.04, 0.004), Vector3(0.1, 0.06, 0.151), vu)
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color(0.4, 0.05, 0.03)
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.1, 0.06)
	lamp.emission_energy_multiplier = 2.0
	_ld_box(rec, Vector3(0.012, 0.012, 0.004), Vector3(0.02, 0.07, 0.151), lamp)                   # lampka nagrywania / odtwarzania
	for k in 3:
		var kn := _ld_cyl(rec, 0.013, 0.014, Vector3(-0.15 + float(k) * 0.045, 0.055, 0.155), deck)
		kn.rotation.x = PI * 0.5
	d["reels"] = reels
	d["vu"] = vu

# ---------------------------------------------------------------- meble, właz i kable kryjówki (HUB_LAYOUT_PLAN.md E5)

const HUB_WALL_Z := -1.8                  ## głębia przy ścianie tylnej (meble, drabinka, kable)
const BUNK_UP := 1.15                     ## górna prycza: tyle nad dolną [m]

## Mebel z HUB_PROPS: model z art/items3d/ w skali przedmiotów (ITEM_SCALE), stopami na podłodze, na głębi z parametrów (domyślnie przy ścianie);
## „bunk” — dwie prycze jedna nad drugą na czterech stalowych słupkach, „stove” — piecyk z beczki z rurą do stropu i żarem (światło w d["light"]).
func _build_furniture(root: Node3D, kind: String, args: Array, d: Dictionary) -> void:
	var z := float(args[1]) if args.size() > 1 else -1.3
	var flip := bool(args[2]) if args.size() > 2 else false
	var steel := _hp_mat(Color(0.16, 0.17, 0.16), 0.7, 0.45)
	match kind:
		"bunk":
			var k := float(VIEW.ITEM_SCALE.get("cot", 1.0))
			for y in [0.0, BUNK_UP]:
				var cot := _view._item_model("cot")
				if cot != null:
					cot.scale = Vector3(VIEW.PX, VIEW.PX, VIEW.PX) * k
					cot.position = Vector3(0.0, y, z)
					root.add_child(cot)
			var hx := 15.5 * k * VIEW.PX - 0.04                        # słupki w narożnikach pryczy (model: 31 × 13 × 16 px)
			var hz := 8.2 * k * VIEW.PX - 0.04
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					_ld_box(root, Vector3(0.05, BUNK_UP + 0.95, 0.05), Vector3(sx * hx, (BUNK_UP + 0.95) * 0.5, z + sz * hz), steel)
				_ld_box(root, Vector3(0.04, 0.04, hz * 2.0), Vector3(sx * hx, BUNK_UP + 0.9, z), steel)     # poprzeczka u wezgłowia
		"stove":
			var st := _view._item_model("barrel_stove")
			if st != null:
				st.scale = Vector3(VIEW.PX, VIEW.PX, VIEW.PX)
				st.position = Vector3(0.0, 0.0, z)
				root.add_child(st)
			var top := 10.55 * VIEW.PX
			var pipe_y := 3.55                                   # rura w górę i kolanem w ścianę pod stropem kwater
			var soot := _hp_mat(Color(0.07, 0.065, 0.06), 0.6, 0.6)
			_ld_cyl(root, 0.07, pipe_y - top, Vector3(0.0, (top + pipe_y) * 0.5, z), soot)
			var back := _ld_cyl(root, 0.07, absf(HUB_WALL_Z - 0.1 - z), Vector3(0.0, pipe_y, (z + HUB_WALL_Z - 0.1) * 0.5), soot)
			back.rotation = Vector3(deg_to_rad(90.0), 0.0, 0.0)
			var ember := StandardMaterial3D.new()                 # żar w szczelinie drzwiczek
			ember.albedo_color = Color(0.2, 0.05, 0.0)
			ember.emission_enabled = true
			ember.emission = Color(1.0, 0.42, 0.1)
			ember.emission_energy_multiplier = 2.4
			_ld_box(root, Vector3(0.22, 0.05, 0.02), Vector3(0.0, 0.32, z + 3.66 * VIEW.PX + 0.005), ember)
			var lt := OmniLight3D.new()
			lt.light_color = Color(1.0, 0.5, 0.2)
			lt.omni_range = 3.6
			lt.light_energy = 1.3
			lt.layers = VIEW.LAYER_WORLD | VIEW.LAYER_ACTORS
			lt.position = Vector3(0.0, 0.45, z + 0.6)
			root.add_child(lt)
			d["light"] = lt
		_:
			var m := _view._item_model(kind)
			if m != null:
				m.scale = Vector3(VIEW.PX, VIEW.PX, VIEW.PX) * float(VIEW.ITEM_SCALE.get(kind, 1.0))
				m.position = Vector3(0.0, 0.0, z)
				if flip:
					m.rotation.y = PI
				root.add_child(m)

## Pionowy walec w `parent`.
func _ld_cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = maxf(h, 0.01)
	cm.radial_segments = 12
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.layers = VIEW.LAYER_WORLD
	mi.position = pos
	parent.add_child(mi)
	return mi

## Zamknięty właz w stropie pionu (zapowiedź poziomu wyżej, GDD §16.0a): kołnierz i pokrywa z kołem pod stropem parteru, kłódka, czerwona lampka
## i drabinka na ścianie tylnej zaczynająca się poza zasięgiem (2,4 m) — widać, że tam jest wyjście, ale nie dziś. Bez kolizji i interakcji.
func _build_hatch(root: Node3D, d: Dictionary) -> void:
	var ceil_y := 4.0 * Level3D.T                               # strop parteru: 4 kafle światła nad podłogą
	var z := -1.25
	var steel := _hp_mat(Color(0.2, 0.21, 0.19), 0.75, 0.45)
	var dark := _hp_mat(Color(0.1, 0.1, 0.095), 0.7, 0.5)
	_ld_box(root, Vector3(1.6, 0.22, 1.2), Vector3(0.0, ceil_y - 0.11, z), dark)               # kołnierz w stropie
	_ld_box(root, Vector3(1.4, 0.08, 1.0), Vector3(0.0, ceil_y - 0.26, z), steel)              # pokrywa
	for sx in [-0.55, 0.55]:
		_ld_box(root, Vector3(0.1, 0.06, 0.95), Vector3(sx, ceil_y - 0.32, z), dark)            # żebra pokrywy
	var tm := TorusMesh.new()                                    # koło zamka
	tm.inner_radius = 0.2
	tm.outer_radius = 0.25
	var wheel := MeshInstance3D.new()
	wheel.mesh = tm
	wheel.material_override = _hp_mat(Color(0.45, 0.08, 0.05), 0.5, 0.55)
	wheel.layers = VIEW.LAYER_WORLD
	wheel.position = Vector3(0.0, ceil_y - 0.36, z)
	root.add_child(wheel)
	var pad := _view._item_model("padlock")
	if pad != null:
		pad.scale = Vector3(VIEW.PX, VIEW.PX, VIEW.PX) * float(VIEW.ITEM_SCALE.get("padlock", 0.4)) * 1.6
		pad.position = Vector3(0.62, ceil_y - 0.62, z + 0.4)
		root.add_child(pad)
	var red := StandardMaterial3D.new()                         # lampka „zamknięte”
	red.albedo_color = Color(0.5, 0.05, 0.03)
	red.emission_enabled = true
	red.emission = Color(1.0, 0.1, 0.05)
	red.emission_energy_multiplier = 3.0
	_ld_box(root, Vector3(0.1, 0.1, 0.1), Vector3(-0.85, ceil_y - 0.12, HUB_WALL_Z + 0.06), red)
	var rl := OmniLight3D.new()
	rl.light_color = Color(1.0, 0.12, 0.06)
	rl.omni_range = 1.8
	rl.light_energy = 0.6
	rl.layers = VIEW.LAYER_WORLD
	rl.position = Vector3(-0.85, ceil_y - 0.3, HUB_WALL_Z + 0.3)
	root.add_child(rl)
	var y0 := 2.4                                               # drabinka na ścianie od 2,4 m do włazu
	for sx in [-0.24, 0.24]:
		_ld_box(root, Vector3(0.05, ceil_y - y0, 0.05), Vector3(sx, (y0 + ceil_y) * 0.5, HUB_WALL_Z + 0.12), steel)
	var y := y0 + 0.15
	while y < ceil_y - 0.2:
		_ld_box(root, Vector3(0.48, 0.035, 0.035), Vector3(0.0, y, HUB_WALL_Z + 0.12), steel)
		y += 0.3
	d["light"] = rl

## Kanał kablowy do anteny: koryto pod stropem parteru od włazu do radiostacji (`args[0]` — jej kolumna), trzy przewody w korycie, wieszaki
## co 2,6 m; przy włazie przewody wchodzą w strop, przy radiostacji schodzą po ścianie za stół.
func _build_cables(root: Node3D, n: Node2D, args: Array) -> void:
	var c0 := int(n.position.x / 16.0)
	var c1 := int(args[0]) if not args.is_empty() else c0 + 10
	var span := float(c1 - c0) * Level3D.T
	var ceil_y := 4.0 * Level3D.T
	var y := ceil_y - 0.4
	var z := HUB_WALL_Z + 0.25
	var tray := _hp_mat(Color(0.24, 0.25, 0.23), 0.7, 0.5)
	var rubber := _hp_mat(Color(0.03, 0.03, 0.03), 0.0, 0.7)
	var x0 := 1.1                                               # koryto zaczyna się obok kołnierza włazu
	var run_l := span - x0
	_ld_box(root, Vector3(run_l + 0.3, 0.03, 0.34), Vector3(x0 + run_l * 0.5, y - 0.06, z), tray)
	_ld_box(root, Vector3(run_l + 0.3, 0.1, 0.02), Vector3(x0 + run_l * 0.5, y - 0.02, z + 0.16), tray)
	var k := x0
	while k <= span + 0.01:
		_ld_box(root, Vector3(0.03, 0.4, 0.03), Vector3(k, y + 0.14, z), tray)
		k += 2.6
	for i in 3:
		var cz := z - 0.1 + float(i) * 0.1
		var run := _ld_cyl(root, 0.025, run_l, Vector3(x0 + run_l * 0.5, y, cz), rubber)
		run.rotation = Vector3(0.0, 0.0, deg_to_rad(90.0))
		_ld_cyl(root, 0.025, ceil_y - y, Vector3(x0 - 0.1 + float(i) * 0.05, (y + ceil_y) * 0.5, cz), rubber)                    # w strop obok włazu
		_ld_cyl(root, 0.025, y - 1.1, Vector3(span + 0.05 + float(i) * 0.05, (y + 1.1) * 0.5, HUB_WALL_Z + 0.04), rubber)       # w dół za radiostację


# ---------------------------------------------------------------- tabliczki i uśpione stanowiska kryjówki

## Kafle ściany tła bez dekali (HUB_LAYOUT_PLAN.md E5): prostokąty `NO_DECALS` z danych mapy (właz z drabinką, tablica wyników) i pas za każdą
## tabliczką z `SIGNS` (grafiti tuż obok napisu „PIWNICA” czytało się jak część tabliczki).
func _decal_skip() -> Dictionary:
	var out := {}
	if _view._level == null:
		return out
	var rects: Array = _view._level.get("no_decals") if _view._level.get("no_decals") != null else []
	for rc in rects:
		for c in range(int(rc[0]), int(rc[1]) + 1):
			for r in range(int(rc[2]), int(rc[3]) + 1):
				out[Vector2i(c, r)] = true
	var signs: Array = _view._level.get("signs") if _view._level.get("signs") != null else []
	var font := UiTheme.heading_font()
	for sg in signs:
		var w := HubSigns.plate_w_any(font, String(sg[2]), String(sg[3]) != "")    # najszerszy język: ten sam rozkład dekali w każdym
		var x := HubSigns.x_m(int(sg[0]))
		var r := int(sg[1]) - int(ceil(HubSigns.UP_M / Level3D.T))           # wiersz tabliczki
		for c in range(int(floor((x - w * 0.5) / Level3D.T)) - 1, int(floor((x + w * 0.5) / Level3D.T)) + 2):
			for rr in [r - 1, r, r + 1]:
				out[Vector2i(c, rr)] = true
	return out

## Światła lampy stanowiska w barwie pomieszczenia (`ROOMS`, level.gd `room_tint`); energia z budowy zostaje w meta „e0” (uśpienie ją gasi).
func _tint_lamp(root: Node3D, col: Color) -> void:
	for ch in root.get_children():
		if ch is Light3D:
			(ch as Light3D).light_color = col
			ch.set_meta("e0", (ch as Light3D).light_energy)

## Tabliczki z `SIGNS` mapy (HUB_LAYOUT_PLAN.md E4): ciemna płyta na ścianie tylnej z napisem farbą (tekst przez tr(), wymiary z hub_signs.gd),
## przy pionie z żółtą strzałką w dół albo w górę. Tabliczka stanowiska wie, nad którym stoi (do 2 kafli od kolumny, ten sam pokład).
## Budowane razem z geometrią mapy; po zmianie języka przebudowa przy następnej zmianie mapy.
func _sync_hub_signs() -> void:
	var defs: Array = _view._level.get("signs") if _view._level != null and _view._level.get("signs") != null else []
	if defs.is_empty() or _view._geo_key == "":
		_view._hub_signs.clear()
		return
	if _view._hub_signs.size() == defs.size() and is_instance_valid(_view._hub_signs[0][0]):
		return
	_view._hub_signs.clear()
	var font := UiTheme.heading_font()
	var plate_mat := _hp_mat(Color(0.07, 0.075, 0.07), 0.3, 0.75)
	var rim_mat := _hp_mat(Color(0.2, 0.19, 0.17), 0.7, 0.5)
	var arrow_mat := _hp_mat(VIEW.SIGN_ARROW, 0.0, 0.8)
	for sg in defs:
		var col := int(sg[0])
		var fr := int(sg[1])
		var txt := tr(String(sg[2]))
		var arrow := String(sg[3])
		var w := HubSigns.plate_w(font, txt, arrow != "")
		var root := Node3D.new()
		root.name = "HubSign"
		_view._geo.add_child(root)
		root.position = Vector3(HubSigns.x_m(col), -float(fr) * Level3D.T + HubSigns.UP_M, HubSigns.Z)
		var h := 0.46
		_ld_box(root, Vector3(w + 0.06, h + 0.06, 0.03), Vector3(0.0, 0.0, -0.02), rim_mat)
		_ld_box(root, Vector3(w, h, 0.03), Vector3.ZERO, plate_mat)
		var lab := Label3D.new()
		lab.text = txt
		lab.font_size = HubSigns.FONT_SIZE
		lab.pixel_size = HubSigns.PIXEL
		lab.shaded = true
		lab.modulate = VIEW.SIGN_PAINT
		lab.layers = VIEW.LAYER_WORLD
		lab.position = Vector3((HubSigns.ARROW_M + HubSigns.PAD_M) * 0.5 if arrow != "" else 0.0, 0.0, 0.02)
		if font != null:
			lab.font = font
		root.add_child(lab)
		if arrow != "":
			# strzałka z trzech pasów farby: trzon i dwa ramiona grotu, w dół albo w górę
			var ax := -w * 0.5 + HubSigns.PAD_M + HubSigns.ARROW_M * 0.5
			var dir := -1.0 if arrow == "down" else 1.0
			var a := HubSigns.ARROW_M
			_ld_box(root, Vector3(0.07, a * 0.8, 0.01), Vector3(ax, 0.0, 0.02), arrow_mat)
			for side in [-1.0, 1.0]:
				# ramię od grotu (koniec trzonu) w tył i na bok: „V” przy grocie
				var arm_l := a * 0.5
				var tip := dir * a * 0.4
				var ang := deg_to_rad(40.0)
				var arm := _ld_box(root, Vector3(0.07, arm_l, 0.01),
					Vector3(ax + side * sin(ang) * arm_l * 0.5, tip - dir * cos(ang) * arm_l * 0.5, 0.021), arrow_mat)
				arm.rotation.z = side * dir * ang
		_view._hub_signs.append([root, lab, null, col, fr])

## Uśpione stanowiska (`dormant()`: konserwacja bez zużycia broni, pracownia bez próbek, tokarka bez schematu): lampa zgaszona, meble pod
## plandeką, tabliczka przygaszona. Gdy stanowisko się budzi (pierwsza próbka, schemat, włączone zużycie), wszystko wraca od razu.
func _sync_dormant() -> void:
	for g in ["service_bench", "lab_bench", "lathe_bench"]:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node2D) or not n.has_method("dormant"):
				continue
			var d: bool = n.dormant()
			var wl = _view._ws_lamps.get(n.get_instance_id())
			if wl != null and is_instance_valid(wl):
				for ch in (wl as Node3D).get_children():
					if ch is Light3D and ch.has_meta("e0"):
						# przygaszenie przy zbliżeniu (`_station_overhead`) dotyczy reflektora oglądanego stanowiska — nie wracać do pełnej mocy
						var near := _view._sp_over if ch is SpotLight3D and n.get_instance_id() == _view._sp_over_id else 1.0
						(ch as Light3D).light_energy = 0.0 if d else float(ch.get_meta("e0")) * near
			var tp = _view._tarps.get(n.get_instance_id())
			if d and (tp == null or not is_instance_valid(tp)) and _view._geo_key != "":
				tp = _build_tarp(n as Node2D)
				_view._tarps[n.get_instance_id()] = tp
			if tp != null and is_instance_valid(tp):
				(tp as Node3D).visible = d
	for hs in _view._hub_signs:
		var st = hs[2]
		if st == null or not is_instance_valid(st):
			st = _sign_station(int(hs[3]), int(hs[4]))
			hs[2] = st
		if st != null and is_instance_valid(st) and is_instance_valid(hs[1]):
			(hs[1] as Label3D).modulate = VIEW.DORMANT_SIGN if st.dormant() else VIEW.SIGN_PAINT

## Stanowisko pod tabliczką: do 2,5 kafla od jej kolumny, znacznik na pokładzie tabliczki (wiersz nad podłogą albo sama podłoga).
## Szukane leniwie — węzły stanowisk mogą dołączyć do grup dopiero po zbudowaniu geometrii.
func _sign_station(col: int, fr: int) -> Node2D:
	for g in ["service_bench", "lab_bench", "lathe_bench"]:
		for n in get_tree().get_nodes_in_group(g):
			if not (n is Node2D) or not n.has_method("dormant"):
				continue
			var p := (n as Node2D).global_position
			if absf(p.x / 16.0 - (float(col) + 0.5)) <= 2.5 and absf(p.y / 16.0 - float(fr)) <= 2.0:
				return n
	return null

const TARP_H := Tarp3D.H                    ## m — wierzch plandeki nad niskimi meblami (stałe plandek w `tarp3d.gd`)
const TARP_WRINKLE := Tarp3D.WRINKLE        ## m — zagięcia brezentu na wierzchu (`test_proportions.gd`)

## Wierzch plandeki w punkcie x (m względem węzła stanowiska), `Tarp3D.top`.
static func tarp_top(spans: Array, x: float) -> float:
	return Tarp3D.top(spans, x)

## Obrys mebli stanowiska pod plandeką: [x0, x1, wysokość, z tyłu, z przodu] w m względem węzła, z brył modeli `station_props` (model bez
## pliku — 22 px szerokości, wysokość TARP_H − CLEAR i ±0,3 m w głąb).
func _tarp_spans(props: Array) -> Array:
	var out := []
	for pr in props:
		var cx := float(pr[1]) * VIEW.PX
		var span := [cx - 11.0 * VIEW.PX, cx + 11.0 * VIEW.PX, TARP_H - Tarp3D.CLEAR, float(pr[2]) - 0.3, float(pr[2]) + 0.3]
		var ps := _view._item_scene(String(pr[0]))
		if ps != null:
			var m := ps.instantiate() as Node3D
			var box := AABB()
			var first := true
			for mn in m.find_children("*", "MeshInstance3D", true, false):
				var mi := mn as MeshInstance3D
				if mi.mesh == null:
					continue
				var ab: AABB = _view._local_xf(mi, m) * mi.mesh.get_aabb()
				box = ab if first else box.merge(ab)
				first = false
			m.free()
			if not first:
				span = [cx + box.position.x * VIEW.PX, cx + box.end.x * VIEW.PX, box.end.y * VIEW.PX, float(pr[2]) + box.position.z * VIEW.PX, float(pr[2]) + box.end.z * VIEW.PX]
		out.append(span)
	return out

## Plandeka na meblach uśpionego stanowiska (`tarp3d.gd`): brezent narzucony na zakres `station_props` z zapasem, wierzch za obrysem mebli,
## fałdy, poszarpany dół i wiązania; bez cienia brezentu (rzuca go bryła pod nim). Wzór z miejsca stanowiska, siatki z pamięci.
func _build_tarp(n: Node2D) -> Node3D:
	var props: Array = n.get("station_props") if n.get("station_props") != null else []
	var spans := _tarp_spans(props)
	var bx := Tarp3D.box(spans, props)
	var root := Tarp3D.node(spans, bx, Tarp3D.seed_of(n.global_position), VIEW.LAYER_WORLD)
	_view._geo.add_child(root)
	root.position = Level3D.px_to_m(n.global_position)
	return root
