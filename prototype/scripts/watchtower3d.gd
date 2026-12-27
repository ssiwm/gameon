extends RefCounted
## Strażnica 1.1 jako jedna konstrukcja 3D (TOWER_PLAN.md) zamiast ogólnych nóg wieży (`Backdrop3D.build_frames`), dachu i podłogi z wiązarów
## (`Timber3D._build_roofs`, `tower_slabs`) i nóg pod podestami (`deck_supports`) — te pomijają kafle wpisu (`Timber3D.tower_skip`). Tylko widok:
## kafle, kolizja i trasa bez zmian. Dane z `WATCHTOWER` mapy: {"c0", "c1" — kolumny nóg, "roof" — wiersz dachu, "floor" — wiersz podłogi kabiny,
## "ground" — wiersz gruntu}. Podesty zygzaka to kładki `-` między nogami pod kabiną (szukane w mapie). Dev `--oldtower`: stara strażnica
## z ogólnych reguł (porównania), `--towerlit`: światło podglądowe do zrzutów akceptacji.
##
## Bryła: cztery nogi z bali z rozstawem u dołu na betonowych stopach; oczepy pod każdym podestem z tyłu i po bokach, krzyże stężeń w tylnej
## i bocznych płaszczyznach (przód zostaje otwarty — gra toczy się w płaszczyźnie z = 0); podesty na legarach z poręczą z tyłu, między nimi
## tylne drabiny schodowe i szersze biegi przy przednich krawędziach podestów; kabina z desek z pasem okien (z tyłu i z boków), przód jak w przekroju — tylko podwalina
## i oczep; dach czterospadowy z papy z okapem, belki stropu pod nim (tam wiszą Ćmy i Skoczek).

const Level3D := preload("res://scripts/level3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const T := Level3D.T

const LEG := 0.32                     ## m: przekrój nogi
const BRACE := 0.14                   ## m: stężenia
const GIRT := 0.2                     ## m: oczepy
const Z_BACK := -2.1                  ## m: tylne nogi (za ścianą kabiny)
const Z_FRONT := 0.85                 ## m: przednie nogi (przed pokładem podestów, za krawędzią bryły)
const SPLAY_X := 1.0                  ## m: rozstaw nóg u dołu na zewnątrz w osi x
const SPLAY_Z := 0.7                  ## m: rozstaw tylnych nóg u dołu w głąb
const SILL := 1.0                     ## m: wysokość parapetu okien kabiny nad podłogą
const WIN_TOP := 2.6                  ## m: nadproże pasa okien (wysokie okna: pas nad nimi i spód dachu nie zasłaniają pół kabiny w kadrze z gry)
const EAVE := 0.5                     ## m: okap dachu poza obrysem nóg
const RIDGE_H := 1.35                 ## m: kalenica nad belkami stropu
const REAR_STAIR_Z := -1.42           ## m: oś tylnych biegów
const REAR_STAIR_W := 0.7             ## m: między osiami policzków tylnego biegu
const FRONT_STAIR_W := 0.92           ## m: między osiami policzków przedniego biegu
const FRONT_STAIR_SETBACK := 0.32     ## m: przesunięcie stopy przedniego biegu w głąb względem jego wylotu
const FRONT_STAIR_MARGIN := 0.02      ## m: odstęp zewnętrznego policzka od przedniej krawędzi podestu
const GROUND_RUN := 1.75 * T         ## m: poziomy odcinek od gruntu do pierwszego podestu
const STRINGER_W := 0.09              ## m: przekrój policzka
const LANDING_BACK := -1.98           ## m: tylna krawędź podestu
const LANDING_SPLIT_Z := -0.96        ## m: granica między wylotami biegów na podeście
const LANDING_INSET := 0.38           ## m: cofnięcie wewnętrznej krawędzi tylnej części podestu w osi x
const HATCH_W := 0.92                 ## m: otwór w podłodze kabiny za kładką graczy
const BEAM_H := 0.2                   ## m: wysokość belek stropu (górą na spodzie kafla dachu)

## Strażnica z ogólnych reguł zamiast tej (dev `--oldtower`, porównania przed / po).
static func disabled() -> bool:
	return "--oldtower" in OS.get_cmdline_user_args()

## Prostokąt kafli strażnicy (do pomijania starej geometrii w `Level3D` / `Backdrop3D`).
static func rect(d: Dictionary) -> Rect2i:
	return Rect2i(int(d["c0"]) - 1, int(d["roof"]), int(d["c1"]) - int(d["c0"]) + 3, int(d["ground"]) - int(d["roof"]) + 1)

static func _ch(rows: Array, c: int, r: int) -> String:
	if r < 0 or r >= rows.size() or c < 0 or c >= String(rows[r]).length():
		return ""
	return String(rows[r])[c]

## Podesty `-` między nogami pod podłogą kabiny: [{"r", "c0", "c1"}] od dołu.
static func landings(rows: Array, d: Dictionary) -> Array:
	var out: Array = []
	for r in range(int(d["ground"]) - 1, int(d["floor"]), -1):
		var c := int(d["c0"]) + 1
		while c < int(d["c1"]):
			if _ch(rows, c, r) == "-":
				var c1 := c
				while _ch(rows, c1 + 1, r) == "-" and c1 + 1 < int(d["c1"]):
					c1 += 1
				out.append({"r": r, "c0": c, "c1": c1})
				c = c1 + 1
			else:
				c += 1
	return out

## Wysokości charakterystyczne (m): grunt, wierzch i spód kafla podłogi kabiny, spód kafla dachu (belki stropu).
static func levels_of(d: Dictionary) -> Dictionary:
	return {"ground": -float(d["ground"]) * T, "floor": -float(d["floor"]) * T, "floor_bot": -float(int(d["floor"]) + 1) * T,
		"ceil": -float(int(d["roof"]) + 1) * T, "xl": (float(d["c0"]) + 0.5) * T, "xr": (float(d["c1"]) + 0.5) * T}

## Punkt na osi nogi na wysokości y: prosto w kabinie, niżej z rozstawem na zewnątrz (x) i w głąb (z, tylko tylne).
static func leg_at(d: Dictionary, side: float, front: bool, y: float) -> Vector3:
	var lv := levels_of(d)
	var y_fb: float = lv["floor_bot"]
	var y_g: float = lv["ground"]
	var t := clampf((y_fb - y) / (y_fb - y_g), 0.0, 1.0)            # 0 pod podłogą kabiny, 1 przy gruncie
	var x: float = (float(lv["xl"]) if side < 0.0 else float(lv["xr"])) + side * SPLAY_X * t
	var z := Z_FRONT if front else Z_BACK - SPLAY_Z * t
	return Vector3(x, y, z)

## Końce biegów z gruntu przez podesty do kabiny. Na podestach zawraca się między dwoma torami w osi z.
static func stair_flights(lands: Array, d: Dictionary, deck_half: float) -> Array[PackedVector3Array]:
	var flights: Array[PackedVector3Array] = []
	if lands.is_empty():
		return flights
	var front_z := deck_half - (FRONT_STAIR_W + STRINGER_W) * 0.5 - FRONT_STAIR_MARGIN
	for i in lands.size():
		var land: Dictionary = lands[i]
		var ascends_left := _landing_is_left(land, d)
		if i > 0:
			ascends_left = int(land["c0"]) < int(lands[i - 1]["c0"])
		# Liczenie od góry rezerwuje tylny tor dla włazu w kabinie.
		var front := (lands.size() - i) % 2 == 1
		var exit_z := front_z if front else REAR_STAIR_Z
		var foot_z := front_z - FRONT_STAIR_SETBACK if front else REAR_STAIR_Z
		var exit := _landing_edge(land, d, ascends_left, exit_z)
		var foot := Vector3(exit.x + (GROUND_RUN if ascends_left else -GROUND_RUN), -float(d["ground"]) * T, foot_z)
		if i > 0:
			foot = _landing_edge(lands[i - 1], d, not ascends_left, foot_z)
		flights.append(PackedVector3Array([foot, exit]))
	var last := flights[-1]
	var direction := signf(last[0].x - last[1].x)
	var top_foot := _landing_edge(lands[-1], d, direction > 0.0, REAR_STAIR_Z)
	var top_exit := Vector3(top_foot.x + direction * (T + LANDING_INSET), -float(d["floor"]) * T, top_foot.z)
	flights.append(PackedVector3Array([top_foot, top_exit]))
	return flights

static func _landing_is_left(land: Dictionary, d: Dictionary) -> bool:
	return int(land["c0"]) + int(land["c1"]) < int(d["c0"]) + int(d["c1"])

static func _landing_edge(land: Dictionary, d: Dictionary, right: bool, z: float) -> Vector3:
	var col := int(land["c1"]) + 1 if right else int(land["c0"])
	var x := float(col) * T
	if z < LANDING_SPLIT_Z and right == _landing_is_left(land, d):
		x += -LANDING_INSET if right else LANDING_INSET
	return Vector3(x, -float(land["r"]) * T, z)

## Części konstrukcji jako przekształcenia pudła 1×1×1, wg roli (test `tools/test_watchtower.gd` sprawdza je osobno):
## "legs", "footings", "girts", "braces", "joists" (legary i obrzeża podestów), "rails" (poręcze podestów), "ladders", "floor" (pokłady), "walls",
## "front" (oczep i podwalina z przodu kabiny), "beams" (belki stropu), "fascia"; "roof": [okap lo, okap hi, y kalenicy].
static func parts(rows: Array, d: Dictionary) -> Dictionary:
	var p := {}
	for k in ["legs", "footings", "girts", "braces", "joists", "rails", "ladders", "floor", "walls", "front", "beams", "fascia"]:
		p[k] = []
	var lv := levels_of(d)
	var xl: float = lv["xl"]
	var xr: float = lv["xr"]
	var y_g: float = lv["ground"]
	var y_f: float = lv["floor"]
	var y_fb: float = lv["floor_bot"]
	var y_c: float = lv["ceil"]
	var deck_h: float = float(Level3D.DECK_H["-"]) * T
	var dh := Level3D.deck_half("-")
	for side in [-1.0, 1.0]:
		for fr in [false, true]:
			var a := leg_at(d, side, fr, y_g - 0.3)
			var b := leg_at(d, side, fr, y_fb)
			p["legs"].append(Timber3D._strut(a, b, LEG))
			p["legs"].append(Timber3D._strut(b, Vector3(b.x, y_c + BEAM_H, b.z), LEG))
			p["footings"].append(Timber3D._span_box(Vector3(a.x - 0.45, y_g - 0.2, a.z - 0.45), Vector3(a.x + 0.45, y_g + 0.28, a.z + 0.45)))
	# poziomy oczepów: przy gruncie, pod każdym podestem, pod podłogą kabiny
	var lands := landings(rows, d)
	var levels: Array = [y_g + 0.45]
	for l in lands:
		var yl := -float(int(l["r"])) * T - deck_h - GIRT * 0.5
		if absf(yl - float(levels[-1])) > 1.0:
			levels.append(yl)
	levels.append(y_fb + 0.05)
	for i in levels.size():
		var y: float = levels[i]
		var bl := leg_at(d, -1.0, false, y)
		var br := leg_at(d, 1.0, false, y)
		var fl := leg_at(d, -1.0, true, y)
		var frr := leg_at(d, 1.0, true, y)
		p["girts"].append(Timber3D._strut(bl, br, GIRT))                  # tył
		p["girts"].append(Timber3D._strut(bl, fl, GIRT))                  # boki
		p["girts"].append(Timber3D._strut(br, frr, GIRT))
	# podwalina z przodu tuż pod deskami podłogi kabiny (niżej, na spodzie kafla podłogi, przecinała głowę postaci na najwyższym podeście);
	# przy gruncie i pod podestami przodu brak — przecinałby postacie
	p["front"].append(Timber3D._strut(leg_at(d, -1.0, true, y_f - 0.3), leg_at(d, 1.0, true, y_f - 0.3), GIRT))
	# krzyże stężeń: co dwa poziomy, tył w dwóch przęsłach, boki w jednym
	var cross_lv: Array = [levels[0]]
	for i in range(2, levels.size() - 1, 2):
		cross_lv.append(levels[i])
	if float(cross_lv[-1]) != float(levels[-1]):
		cross_lv.append(levels[-1])
	for i in cross_lv.size() - 1:
		var ya: float = cross_lv[i]
		var yb: float = cross_lv[i + 1]
		for bay in 2:
			var u0 := float(bay) * 0.5
			var u1 := u0 + 0.5
			var p0 := leg_at(d, -1.0, false, ya).lerp(leg_at(d, 1.0, false, ya), u0)
			var p1 := leg_at(d, -1.0, false, ya).lerp(leg_at(d, 1.0, false, ya), u1)
			var q0 := leg_at(d, -1.0, false, yb).lerp(leg_at(d, 1.0, false, yb), u0)
			var q1 := leg_at(d, -1.0, false, yb).lerp(leg_at(d, 1.0, false, yb), u1)
			p["braces"].append(Timber3D._strut(p0, q1, BRACE))
			p["braces"].append(Timber3D._strut(p1, q0, BRACE))
		for side in [-1.0, 1.0]:
			p["braces"].append(Timber3D._strut(leg_at(d, side, false, ya), leg_at(d, side, true, yb), BRACE))
			p["braces"].append(Timber3D._strut(leg_at(d, side, true, ya), leg_at(d, side, false, yb), BRACE))
	# Tylne deski podestów łączą oba tory schodów. Poręcz biegnie po zewnętrznej krawędzi desek.
	var rail_z := LANDING_BACK + 0.07
	for l in lands:
		var r: int = l["r"]
		var x0 := float(int(l["c0"])) * T
		var x1 := float(int(l["c1"]) + 1) * T
		var y_top := -float(r) * T
		var y_un := y_top - deck_h
		var back_x0 := _landing_edge(l, d, false, LANDING_BACK).x
		var back_x1 := _landing_edge(l, d, true, LANDING_BACK).x
		var zb := leg_at(d, -1.0, false, y_un - GIRT * 0.5).z
		for x in [back_x0 + 0.15, (back_x0 + back_x1) * 0.5, back_x1 - 0.15]:
			p["joists"].append(Timber3D._span_box(Vector3(float(x) - 0.07, y_un - 0.2, zb), Vector3(float(x) + 0.07, y_un, dh + 0.02)))
		p["joists"].append(Timber3D._span_box(Vector3(x0, y_un - 0.18, dh - 0.02), Vector3(x1, y_un, dh + 0.06)))     # obrzeże z przodu, pod deskami
		p["floor"].append(Timber3D._span_box(Vector3(x0, y_un, LANDING_SPLIT_Z), Vector3(x1, y_top, -dh + 0.02)))
		for i in 4:
			var z0 := lerpf(LANDING_BACK, LANDING_SPLIT_Z, float(i) / 4.0)
			var z1 := lerpf(LANDING_BACK, LANDING_SPLIT_Z, float(i + 1) / 4.0)
			p["floor"].append(Timber3D._span_box(Vector3(back_x0, y_un, z0), Vector3(back_x1, y_top, z1 - 0.006)))
		for x in [back_x0 + 0.08, back_x1 - 0.08]:
			p["rails"].append(Timber3D._span_box(Vector3(float(x) - 0.05, y_top, rail_z - 0.05), Vector3(float(x) + 0.05, y_top + 1.05, rail_z + 0.05)))
		p["rails"].append(Timber3D._span_box(Vector3(back_x0, y_top + 0.95, rail_z - 0.06), Vector3(back_x1, y_top + 1.05, rail_z + 0.06)))
		p["rails"].append(Timber3D._span_box(Vector3(back_x0, y_top + 0.5, rail_z - 0.04), Vector3(back_x1, y_top + 0.57, rail_z + 0.04)))
	var flights := stair_flights(lands, d, dh)
	for flight in flights:
		var foot := flight[0]
		var exit := flight[1]
		var front := exit.z > LANDING_SPLIT_Z
		_stair(p["ladders"], foot, exit, FRONT_STAIR_W if front else REAR_STAIR_W)
		if front:
			var inward := signf(exit.x - foot.x)
			p["joists"].append(_stair_seat(exit, inward, deck_h))
			if foot.y > y_g + 0.01:
				p["joists"].append(_stair_seat(foot, -inward, deck_h))
	var hatch := Rect2()
	if not flights.is_empty():
		var top := flights[-1]
		hatch = Rect2(minf(top[0].x, top[1].x), top[1].z - HATCH_W * 0.5, absf(top[1].x - top[0].x), HATCH_W)
	# Podłoga kabiny: wycięcie na schody w tylnych deskach i belkach. Kafle `-` w pasie gry rysuje Level3D.
	for c in range(int(d["c0"]), int(d["c1"]) + 1):
		var x := float(c) * T
		_floor_box(p["floor"], Vector3(x + 0.05, y_f - 0.42, Z_BACK), Vector3(x + 0.25, y_f - 0.12, Z_FRONT + 0.1), hatch)
		if _ch(rows, c, int(d["floor"])) == "-":
			_floor_box(p["floor"], Vector3(x, y_f - 0.1, Z_BACK - 0.1), Vector3(x + T, y_f, -dh - 0.02), hatch)
			p["floor"].append(Timber3D._span_box(Vector3(x, y_f - 0.1, dh + 0.02), Vector3(x + T, y_f, Z_FRONT + 0.15)))
		else:
			_floor_box(p["floor"], Vector3(x, y_f - 0.1, Z_BACK - 0.1), Vector3(x + T, y_f, Z_FRONT + 0.15), hatch)
	p["floor"].append(Timber3D._span_box(Vector3(xl - 0.4, y_f - 0.1, Z_BACK - 0.1), Vector3(float(int(d["c0"])) * T, y_f, Z_FRONT + 0.15)))
	p["floor"].append(Timber3D._span_box(Vector3(float(int(d["c1"]) + 1) * T, y_f - 0.1, Z_BACK - 0.1), Vector3(xr + 0.4, y_f, Z_FRONT + 0.15)))
	# kabina: ściana tylna i boczne z desek z pasem okien, słupki okienne, okiennice; przód otwarty (przekrój)
	var wz := Z_BACK + 0.2
	var wx0 := xl - 0.2
	var wx1 := xr + 0.2
	var y_sill := y_f + SILL
	var y_win := minf(y_f + WIN_TOP, y_c - 0.3)
	p["walls"].append(Timber3D._span_box(Vector3(wx0, y_f, wz - 0.06), Vector3(wx1, y_sill, wz)))
	p["walls"].append(Timber3D._span_box(Vector3(wx0, y_win, wz - 0.06), Vector3(wx1, y_c, wz)))
	p["walls"].append(Timber3D._span_box(Vector3(wx0, y_sill - 0.06, wz - 0.06), Vector3(wx1, y_sill + 0.04, wz + 0.18)))    # parapet
	var nwin := maxi(int(round((wx1 - wx0) / 1.6)), 2)
	for i in nwin + 1:
		var x := lerpf(wx0, wx1, float(i) / float(nwin))
		p["walls"].append(Timber3D._span_box(Vector3(x - 0.06, y_sill, wz - 0.07), Vector3(x + 0.06, y_win, wz + 0.01)))
	for i in nwin:                                                  # okiennice: część zamknięta, część wisi krzywo (z ziarna kolumny)
		var xa := lerpf(wx0, wx1, float(i) / float(nwin)) + 0.07
		var xb := lerpf(wx0, wx1, float(i + 1) / float(nwin)) - 0.07
		var hsh := hash(Vector2i(int(d["c0"]), i)) % 5
		if hsh == 0:
			p["walls"].append(Timber3D._span_box(Vector3(xa, y_sill, wz - 0.05), Vector3(xb, y_win, wz - 0.01)))
		elif hsh == 1:
			p["walls"].append(Timber3D._strut(Vector3(xa + 0.3, y_sill + 0.05, wz - 0.03), Vector3(xa + 0.15, y_win - 0.05, wz - 0.03), (xb - xa) * 0.45))
	for side in [-1.0, 1.0]:
		var x: float = wx0 if side < 0.0 else wx1
		var x_in: float = x - side * 0.06
		p["walls"].append(Timber3D._span_box(Vector3(minf(x, x_in), y_f, wz), Vector3(maxf(x, x_in), y_sill, Z_FRONT)))
		p["walls"].append(Timber3D._span_box(Vector3(minf(x, x_in), y_win, wz), Vector3(maxf(x, x_in), y_c, Z_FRONT)))
		p["walls"].append(Timber3D._span_box(Vector3(x - 0.06, y_sill, (wz + Z_FRONT) * 0.5 - 0.06), Vector3(x + 0.06, y_win, (wz + Z_FRONT) * 0.5 + 0.06)))
	p["front"].append(Timber3D._span_box(Vector3(wx0, y_c - 0.28, Z_FRONT - 0.12), Vector3(wx1, y_c, Z_FRONT + 0.12)))     # oczep z przodu
	# belki stropu (w poprzek) górą na spodzie kafla dachu
	var nb := int((xr - xl) / 1.3)
	for i in nb + 1:
		var x := lerpf(xl, xr, float(i) / float(nb))
		p["beams"].append(Timber3D._span_box(Vector3(x - 0.08, y_c - BEAM_H, Z_BACK), Vector3(x + 0.08, y_c, Z_FRONT)))
	var lo := Vector3(xl - EAVE, y_c, Z_BACK - EAVE)
	var hi := Vector3(xr + EAVE, y_c, Z_FRONT + EAVE)
	p["roof"] = [lo, hi, y_c + RIDGE_H]
	var ea := [Vector3(lo.x, lo.y, hi.z), Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, lo.y, lo.z), Vector3(lo.x, lo.y, lo.z)]
	for i in 4:                                                     # deska okapowa dookoła
		p["fascia"].append(Timber3D._strut(ea[i] + Vector3(0, -0.1, 0), ea[(i + 1) % 4] + Vector3(0, -0.1, 0), 0.2))
	return p

## Listwa czy powierzchnia z desek: listwa ma dwa wymiary nie większe niż STICK_W.
const STICK_W := 0.26                      ## m
static func is_stick(x: Transform3D) -> bool:
	var s := [x.basis.x.length(), x.basis.y.length(), x.basis.z.length()]
	s.sort()
	return float(s[1]) <= STICK_W

static func build(parent: Node3D, rows: Array, d: Dictionary) -> void:
	var root := Node3D.new()
	root.name = "Watchtower"
	parent.add_child(root)
	var p := parts(rows, d)
	var wood: Array = []
	for k in ["legs", "girts", "braces", "joists", "front", "beams"]:
		wood.append_array(p[k])
	var sticks: Array = []                                      # listwy: poręcze, drabiny, schody, okapnice, słupki okien, parapety
	var boards: Array = []                                      # powierzchnie z desek: podłogi i ściany kabiny
	for k in ["rails", "ladders", "floor", "walls", "fascia"]:
		for x: Transform3D in p[k]:
			(sticks if is_stick(x) else boards).append(x)
	var box := BoxMesh.new()
	Timber3D.build_timber(root, "TowerTimber", wood, Color(0.5, 0.44, 0.38))
	Timber3D.build_timber(root, "TowerSticks", sticks)
	Level3D._multimesh(root, box, boards, Level3D.make_pbr("plank", 0.8, Color(0.34, 0.24, 0.14), 0.9, 1.0, 1.0, false, "organic"))
	Level3D._multimesh(root, box, p["footings"], Level3D.make_pbr("concrete", 0.33, Color(0.30, 0.31, 0.33), 0.9, 1.0, 1.0, false, "stone"))
	var rf: Array = p["roof"]
	_roof(root, rf[0], rf[1], rf[2])

## Dev `--towerlit`: światło podglądowe do zrzutów akceptacji (w grze strażnica jest ciemna) — także przy starej strażnicy, do porównania.
static func preview_lights(parent: Node3D, d: Dictionary) -> void:
	var lv := levels_of(d)
	for i in 3:
		var ol := OmniLight3D.new()
		ol.name = "TowerPreviewLight%d" % i
		ol.position = Vector3(lerpf(float(lv["xl"]) - 3.0, float(lv["xr"]) + 3.0, float(i) / 2.0), lerpf(lv["ground"], lv["ceil"], 0.55 if i == 1 else 0.35), 9.0)
		ol.omni_range = 30.0
		ol.light_energy = 2.2
		ol.light_color = Color(0.85, 0.88, 1.0)
		parent.add_child(ol)

## Policzki i poziome stopnie mają wspólną linię od gruntu/podestu do krawędzi wyższego pokładu.
static func _stair(out: Array, a: Vector3, b: Vector3, width: float) -> void:
	var half_width := width * 0.5
	for dz in [-half_width, half_width]:
		var side := Vector3(0, 0, dz)
		out.append(Timber3D._strut(a + side, b + side, STRINGER_W))
	var rises := maxi(2, ceili((b.y - a.y) / 0.28))
	var half_tread := minf(0.125, absf(b.x - a.x) * 0.88 / float(rises))
	for i in range(1, rises):
		var q := a.lerp(b, float(i) / float(rises))
		out.append(Timber3D._span_box(q - Vector3(half_tread, 0.05, half_width), q + Vector3(half_tread, 0, half_width)))

## Rygiel zachodzi na oba końce policzków przy krawędzi podestu i wiąże je z pokładem.
static func _stair_seat(at: Vector3, inward: float, deck_h: float) -> Transform3D:
	var half_width := (FRONT_STAIR_W + STRINGER_W) * 0.5 + 0.01
	return Timber3D._span_box(at + Vector3(-inward * 0.1, -deck_h - 0.03, -half_width),
		at + Vector3(inward * 0.2, -0.006, half_width))

## Wytnij prostokąt włazu w rzucie x/z, zachowując deskę lub belkę poza otworem.
static func _floor_box(out: Array, lo: Vector3, hi: Vector3, hatch: Rect2) -> void:
	var cut := hatch.intersection(Rect2(lo.x, lo.z, hi.x - lo.x, hi.z - lo.z))
	if not cut.has_area():
		out.append(Timber3D._span_box(lo, hi))
		return
	if lo.x < cut.position.x:
		out.append(Timber3D._span_box(lo, Vector3(cut.position.x, hi.y, hi.z)))
	if cut.end.x < hi.x:
		out.append(Timber3D._span_box(Vector3(cut.end.x, lo.y, lo.z), hi))
	if lo.z < cut.position.y:
		out.append(Timber3D._span_box(Vector3(cut.position.x, lo.y, lo.z), Vector3(cut.end.x, hi.y, cut.position.y)))
	if cut.end.y < hi.z:
		out.append(Timber3D._span_box(Vector3(cut.position.x, lo.y, cut.end.y), Vector3(cut.end.x, hi.y, hi.z)))

## Dach czterospadowy: okap prostokąt (lo.x..hi.x, lo.z..hi.z) na wysokości lo.y, kalenica wzdłuż x na `ridge_y`; papa na deskowaniu,
## obie strony widoczne (bez odrzucania tylnych ścian).
static func _roof(root: Node3D, lo: Vector3, hi: Vector3, ridge_y: float) -> void:
	var zm := (lo.z + hi.z) * 0.5
	var inset := (hi.z - lo.z) * 0.5
	var r0 := Vector3(lo.x + inset, ridge_y, zm)
	var r1 := Vector3(hi.x - inset, ridge_y, zm)
	var a := Vector3(lo.x, lo.y, hi.z)
	var b := Vector3(hi.x, lo.y, hi.z)
	var c := Vector3(hi.x, lo.y, lo.z)
	var e := Vector3(lo.x, lo.y, lo.z)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in [[a, b, r1, r0], [c, e, r0, r1]]:
		_tri(st, q[0], q[1], q[2])
		_tri(st, q[0], q[2], q[3])
	_tri(st, b, c, r1)
	_tri(st, e, a, r0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "Roof"
	mi.mesh = st.commit()
	var m := Level3D.make_pbr("roof", 0.25, Color(0.16, 0.15, 0.14), 0.85, 1.0, 1.0, false, "rust").duplicate() as StandardMaterial3D
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.42, 0.40, 0.38)
	mi.material_override = m
	root.add_child(mi)

static func _tri(st: SurfaceTool, p: Vector3, q: Vector3, s: Vector3) -> void:
	st.add_vertex(p)
	st.add_vertex(q)
	st.add_vertex(s)
