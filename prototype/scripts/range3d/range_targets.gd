extends Node3D
## Strzelnica FPP — obraz tarczy papierowej i ruchomego celu (RANGE_FPS_PLAN.md, etap 3; modele: range_dress.gd). Papier (range_sim.PAPER) na stelażu z listew:
## tarcza z pierścieniami, przestrzeliny bieżącej serii i tabliczka z miarą grupy (rozrzut w cm i MOA, rozciągnięcie w pionie — seria
## ogniem ciągłym ciągnie grupę w górę). Wózek (range_sim.mover_x) jeździ po szynie w poprzek tunelu z blachą na zawiasie; tabliczka
## z trafieniami i próbami. Tablica PAPIER obok tablicy ćwiczeń nad linią ognia porównuje bieżącą serię z poprzednią: grupa i warunki
## (broń, obsługa REALISTIC / CLASSIC, temperatura lufy, oparcie — fp_mode.paper_cond / paper_prev). Liczy range_sim.gd, tu tylko obraz
## i dźwięk (range_view.gd woła `tick` co klatkę).

const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const Weapons := preload("res://scripts/weapons.gd")
const UiTheme := preload("res://scripts/ui_theme.gd")
const RangeDress := preload("res://scripts/range3d/range_dress.gd")
const CMP_POS := Vector3(1.98, RangeSim.LANE_H - 0.75, -4.2)   ## środek tablicy porównania grup (na prawo od tablicy ćwiczeń)
const CMP_SIZE := Vector2(1.8, 1.3)
const CMP_ROW := "%-9s %-13s %s"                               ## wiersz tabeli porównania: nazwa, teraz, przedtem (czcionka o stałej szerokości)
const INK := Color(0.06, 0.055, 0.045)   ## farba napisów na kremowych tablicach
const HOLE := 0.009                   ## m — średnica przestrzeliny 9 mm (obraz; kaliber nie zmienia)

var view: Node                        ## range_view.gd
var sim: RangeSim
var _sheet: MeshInstance3D
var _holes: Array = []
var _hole_mat: StandardMaterial3D
var _paper_lbl: Label3D
var _cart: Node3D
var _pivot: Node3D
var _fall := 0.0
var _mover_lbl: Label3D
var _cmp_lbl: Label3D

func setup(v: Node, s: RangeSim) -> void:
	view = v
	sim = s
	sim.paper_hole.connect(_on_hole)
	sim.paper_cleared.connect(_on_cleared)
	sim.mover_hit.connect(_on_mover_hit)

func _ready() -> void:
	_build_paper()
	_build_mover()
	_build_compare()
	var lamp := SpotLight3D.new()                             # lampa nad papierem i wózkiem: koniec tunelu był ciemny
	lamp.light_color = view.LAMP_COL
	lamp.light_energy = 3.0
	lamp.spot_range = 6.0
	lamp.spot_angle = 50.0
	lamp.position = Vector3(0.3, RangeSim.LANE_H - 0.15, (RangeSim.PAPER.z + RangeSim.MOVER_Z) * 0.5 + 1.2)
	lamp.rotation = Vector3(deg_to_rad(-80.0), 0.0, 0.0)
	add_child(lamp)
	RangeDress.put(self, "lamp", RangeDress.at(Vector3(lamp.position.x, RangeSim.LANE_H, lamp.position.z)), false)

## Wynik wózka do tablicy ćwiczeń nad linią ognia (range_view._update_board) — tabliczki przy celach są z 25 m nieczytelne; papier ma
## własną tablicę porównania obok (`compare_lines`).
func board_lines() -> PackedStringArray:
	return PackedStringArray([tr("mover %d / %d") % [sim.mover_hits, sim.mover_tries]])

## Tablica porównania grup na papierze: tabela z kolumnami TERAZ (bieżąca seria `g` z warunkami `c`) i PRZEDTEM (`prev` = {g, c},
## fp_mode.paper_prev) — grupa (rozrzut w MOA, przestrzeliny, rozciągnięcie w pionie) i warunki (broń, obsługa, lufa przy pierwszej →
## ostatniej przestrzelinie, oparcie); pod spodem różnica rozrzutu (ujemna — bieżąca grupa ciaśniejsza). Czcionka o stałej szerokości.
static func compare_lines(g: Dictionary, c: Dictionary, prev: Dictionary) -> PackedStringArray:
	var now := _column(g, c) if int(g.get("n", 0)) > 0 and not c.is_empty() else []
	var pg: Dictionary = prev.get("g", {})
	var before := _column(pg, prev.get("c", {})) if not prev.is_empty() else []
	var out := PackedStringArray([TranslationServer.translate("PAPER %d m  ·  GROUPS") % int(round(-RangeSim.PAPER.z)),
		CMP_ROW % [TranslationServer.translate("series"), TranslationServer.translate("NOW"), TranslationServer.translate("BEFORE")]])   # bez pustej
		                                                                 # pierwszej komórki — Label3D obcina spacje na początku wiersza
	var labels := ["group", "holes", "vertical", "weapon", "handling", "barrel", "brace"]
	for i in labels.size():
		out.append(CMP_ROW % [TranslationServer.translate(labels[i]), now[i] if not now.is_empty() else "—", before[i] if not before.is_empty() else "—"])
	if int(g.get("n", 0)) >= 2 and int(pg.get("n", 0)) >= 2 and not c.is_empty():
		out.append(TranslationServer.translate("difference %+.1f MOA") % (float(g["moa"]) - float(pg["moa"])))
	return out

## Kolumna serii: wartości w kolejności wierszy `compare_lines`.
static func _column(g: Dictionary, c: Dictionary) -> Array:
	var n := int(g.get("n", 0))
	var w := int(c.get("w", -1))
	var b := int(c.get("braced", 0))
	var br := "braced" if b >= int(c.get("n", 0)) else ("standing" if b == 0 else "partly")
	return ["%.1f MOA" % float(g["moa"]) if n >= 2 else "—", str(n), "%.1f cm" % (float(g["vertical"]) * 100.0) if n >= 2 else "—",
		TranslationServer.translate("several") if w < 0 else String(Weapons.def(w).name),
		TranslationServer.translate("REALISTIC" if bool(c.get("real", true)) else "CLASSIC"),
		"%d→%d%%" % [roundi(float(c.get("heat0", 0.0)) * 100.0), roundi(float(c.get("heat1", 0.0)) * 100.0)],
		TranslationServer.translate(br)]

func tick(delta: float) -> void:
	var x := RangeSim.mover_x(sim.clock)
	_cart.position.x = x
	_fall = move_toward(_fall, 1.0 if sim.mover_down else 0.0, delta * (7.0 if sim.mover_down else 2.5))
	_pivot.rotation.x = -1.42 * (_fall * _fall * (3.0 - 2.0 * _fall))
	var g := sim.paper_group()
	var pl := PackedStringArray([tr("PAPER  %d m") % int(round(-RangeSim.PAPER.z))])      # wiersze tłumaczone osobno (klucze bez \n)
	if int(g["n"]) == 1:
		pl.append(tr("1 hole"))
	elif int(g["n"]) > 1:
		pl.append(tr("%d holes · group %.1f cm (%.1f MOA)") % [int(g["n"]), float(g["spread"]) * 100.0, float(g["moa"])])
		pl.append(tr("vertical %.1f cm") % (float(g["vertical"]) * 100.0))
	_write(_paper_lbl, "\n".join(pl), PAPER_SIGN, 0.13)
	var cl := compare_lines(g, view.fp.paper_cond, view.fp.paper_prev)
	var pb := Profile.range_best_of(RangeSim.EX_PAPER, String(view.fp.player.weapons.cur().key))   # rekord osobisty grupy 5 strzałów tą bronią
	if pb >= 0.0:
		var s := tr("best %d-shot group %.1f MOA") % [RangeSim.PAPER_PB_SHOTS, pb]
		if view.fp.paper_pb_new and sim.clock - view.fp.paper_pb_at < 5.0:
			s += "  ·  " + tr("PERSONAL BEST")
		cl.append(s)
	_write(_cmp_lbl, "\n".join(cl), CMP_SIZE - Vector2(0.12, 0.12), 0.125)
	_write(_mover_lbl, "\n".join(PackedStringArray([tr("MOVER  %d m · %.1f m/s") % [int(round(-RangeSim.MOVER_Z)), RangeSim.MOVER_SPEED],
		tr("hits %d / %d") % [sim.mover_hits, sim.mover_tries]])), MOVER_SIGN, 0.14)

const PAPER_SIGN := Vector2(1.06, 0.26)       ## m: pole napisu na tablicy stelaża (`range_kit.py: target_frame`)
const MOVER_SIGN := Vector2(1.44, 0.27)       ## … i na tablicy wózka (`sign`)

## Zmiana tekstu tablicy z dopasowaniem do pola: dłuższy napis (polski, druga linia) nie wychodzi poza tablicę.
static func _write(l: Label3D, t: String, size: Vector2, line_m: float) -> void:
	if l.text != t:
		l.text = t
		RangeDress.fit(l, size, line_m)

# ---------------------------------------------------------------- papier

## Tablica porównania grup: ciemna płyta na prawo od tablicy ćwiczeń, tekst czcionką o stałej szerokości (kolumny serii równo).
func _build_compare() -> void:
	var pivot := Node3D.new()                                  # równolegle do linii ognia jak tablica ćwiczeń: obrócona do stanowiska dawała
	pivot.position = CMP_POS                                   # skośne wiersze przy patrzeniu w tunel
	add_child(pivot)
	RangeDress.put(pivot, "board_paper", Transform3D.IDENTITY)
	_cmp_lbl = Label3D.new()
	_cmp_lbl.font_size = 48
	_cmp_lbl.modulate = Color(0.95, 0.75, 0.3)
	_cmp_lbl.outline_size = 0
	_cmp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT         # tekst zaczyna się w punkcie węzła: lewy brzeg płyty
	_cmp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_cmp_lbl.position = Vector3(-CMP_SIZE.x * 0.5 + 0.06, CMP_SIZE.y * 0.5 - 0.06, 0.004)
	var mono := UiTheme.mono_font()
	if mono != null:
		_cmp_lbl.font = mono
	pivot.add_child(_cmp_lbl)

func _build_paper() -> void:
	var c := RangeSim.PAPER
	var sz := RangeSim.PAPER_SIZE
	RangeDress.put(self, "target_frame", RangeDress.at(Vector3(c.x, 0.0, c.z)))
	_sheet = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = sz
	_sheet.mesh = q
	var m := StandardMaterial3D.new()
	m.albedo_texture = RangeDress.res(RangeDress.DIR + "rk_target_albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = RangeDress.res(RangeDress.DIR + "rk_target_normal.jpg")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 0.95
	_sheet.material_override = m
	_sheet.position = c
	add_child(_sheet)
	_hole_mat = StandardMaterial3D.new()
	_hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hole_mat.albedo_texture = view._radial(Color(0.02, 0.02, 0.02, 1.0), Color(0.25, 0.22, 0.18, 0.0))
	_hole_mat.roughness = 1.0
	_paper_lbl = _label(Vector3(c.x, c.y + sz.y * 0.5 + 0.25, c.z + 0.009))

func _on_hole(l: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(HOLE * 2.2, HOLE * 2.2)
	mi.mesh = q
	mi.material_override = _hole_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = RangeSim.PAPER + Vector3(l.x, l.y, 0.002)
	add_child(mi)
	_holes.append(mi)
	while _holes.size() > RangeSim.PAPER_MAX:
		(_holes.pop_front() as Node).queue_free()
	view._play3d("impact_hard", 3, RangeSim.PAPER, -22.0, 0.1)    # cichy trzask papieru i tektury

func _on_cleared() -> void:
	for mi in _holes:
		(mi as Node).queue_free()
	_holes.clear()

# ---------------------------------------------------------------- wózek

func _build_mover() -> void:
	var z := RangeSim.MOVER_Z
	RangeDress.put(self, "mover_rail", RangeDress.at(Vector3(0.0, 0.0, z)))      # szyny w poprzek tunelu, silnik i lina
	_cart = Node3D.new()
	_cart.position = Vector3(0.0, 0.0, z)
	add_child(_cart)
	RangeDress.put(_cart, "mover_cart", Transform3D.IDENTITY)
	_pivot = Node3D.new()
	_pivot.position = Vector3(0.0, RangeSim.MOVER_Y - RangeSim.PLATE_R - 0.03, 0.0)
	_cart.add_child(_pivot)
	RangeDress.own(RangeDress.put(_pivot, "plate", Transform3D.IDENTITY), "face", Color(1.0, 0.42, 0.07))      # pomarańczowa — odróżnia się od blach przebiegu
	RangeDress.put(self, "sign", RangeDress.at(Vector3(0.0, RangeSim.LANE_H - 0.55, z + 0.3)))
	_mover_lbl = _label(Vector3(0.0, RangeSim.LANE_H - 0.55, z + 0.302))

func _on_mover_hit() -> void:
	var p := Vector3(RangeSim.mover_x(sim.clock), RangeSim.MOVER_Y, RangeSim.MOVER_Z)
	view._burst(p + Vector3(0, 0, 0.01), Vector3(0, 0, 1), Color(1.0, 0.72, 0.3), 14, 3.5)
	view._play3d("plate_ring", 4, p, 0.0, 0.05)

## Napisy tablic (papier, ruchomy cel, porównanie grup) — chowane przy otwartej karcie szafy (range_view.gd, ARMORY_CLARITY_PLAN.md D11).
func show_labels(on: bool) -> void:
	for l in [_paper_lbl, _mover_lbl, _cmp_lbl]:
		if l != null:
			(l as Label3D).visible = on

func _label(pos: Vector3) -> Label3D:
	var l := RangeDress.text(self, "", pos, 0.13, INK)
	l.line_spacing = -8.0
	return l
