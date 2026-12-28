extends RefCounted
## Wnęki w tylnej ścianie wnętrz widoku 3D (`DEPTH_PLAN.md`): otwór w ścianie tła (z = −DEPTH_BACK) z przestrzenią w głąb i własnym światłem.
## Czysta oprawa: bez kolizji, bez wpływu na wzrok wrogów, hałas i Uwagę; mapa ASCII i nawigacja się nie zmieniają.
## Światło wnęki świeci tylko na jej bryłę (`LAYER_NICHE`, wzór jak `MoonRim` na `Level3D.LAYER_FOREST`), nie oświetla mgły wolumetrycznej
## (ta ignoruje `light_cull_mask`), nie rzuca cienia i kończy się przed ścianą tła — ciemność przy postaciach się nie zmienia (GDD §8.3).
## Wpis w danych mapy (`NICHES`, czyta `level.gd`): {"kind" (rodzaj z `KINDS`), "c0", "c1" (kolumny otworu, włącznie), "r0", "r1" (wiersze otworu,
## włącznie; podłoga wnęki = spód wiersza r1), "d" (m w głąb za ścianą tła; brak = domyślna rodzaju), "lit" (światło z listy rodzaju, "" — bez światła)}.

const Level3D := preload("res://scripts/level3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const LoadSlice := preload("res://scripts/load_slice.gd")
const T := Level3D.T

const LAYER_NICHE := 128                    ## warstwa wizualna brył wnęk (oprócz warstwy świata): tylko ją oświetlają światła wnęk
const WALL_Z := -Level3D.DEPTH_BACK         ## tył płyty ściany tła: od tej głębokości zaczyna się wnęka
const JAMB := 0.26                          ## m: ościeże ramy (beton; w sztolni skała za odrzwiami) po obu stronach otworu
const LINTEL := 0.38                        ## m: nadproże (belka betonowa) nad otworem
const SKIN := 0.3                           ## m: grubość podłogi, stropu i ścian wnęki
const LIGHT_EDGE := 0.0                     ## światło wnęki kończy się najpóźniej na z = WALL_Z − LIGHT_EDGE (sprawdza `tools/test_niches.gd`)
const TREE_MARGIN := 3.0                    ## m: tyle wokół wnęki las nie stawia drzew (pnie i dolne gałęzie w środku wnęki)
const BULB_RANGE := 3.0                     ## m: zasięg światła (z WALL_Z − 3 m światło sięga dokładnie do ściany tła)
const BULB_DROP := 1.0                      ## m: żarówka wisi tyle pod stropem — niżej niż nadproże w kadrze kamery (oko nad środkiem kadru)
const BULB_GLOW := 2.2                      ## jasność bańki (emisja bez cieniowania, powyżej 1 — gorące źródło z poświatą filtra ekranu `horror_fx`)

## Rodzaje wnęk (`DEPTH_PLAN.md` N3): domyślna i najmniejsza głębokość (m) oraz dozwolone światła (pierwsze = typowe).
## doorway — zaplecze z żarówkami i uchylonymi drzwiami; corridor — długi korytarz techniczny z lampami w koszach co 4 m (najmocniejsza głębia);
## grate — pomieszczenie za kratą (pręty sylwetką na tle oświetlonego wnętrza); shelf — płytka wnęka z regałami, bez światła;
## drift — boczna sztolnia w tunelu: ciężkie odrzwia u wylotu, obudowa z drewnianych odrzwi, skalne ściany, tory i daleka lampa górnicza.
## Rodzaje ścienne (N4, `"floor": false`): otwór wisi w ścianie, pod nim ciągnie się dalej ściana tła `b` (nie podłoga).
## window — wysokie okno do oświetlonego pomieszczenia za ścianą (pulpit, szafa, rury; podłoga pokoju niżej niż parapet);
## vent — kratka wentylacyjna w jednym kaflu z kanałem w głąb, wentylatorem i lampą na końcu (światło przez żaluzje).
## `w_min` / `h_min` — najmniejszy otwór w kaflach (domyślnie 2 × 2).
const KINDS := {
	"doorway": {"d": 8.0, "d_min": 2.0, "lit": ["bulb", ""]},
	"corridor": {"d": 12.0, "d_min": 8.0, "lit": ["cage", ""]},
	"grate": {"d": 4.5, "d_min": 2.5, "lit": ["bulb", ""]},
	"shelf": {"d": 1.2, "d_min": 0.8, "lit": [""]},
	"drift": {"d": 10.0, "d_min": 4.0, "lit": ["mine", ""]},
	"window": {"d": 4.0, "d_min": 2.5, "lit": ["tube", "bulb", ""], "floor": false},
	"vent": {"d": 1.8, "d_min": 1.2, "lit": ["lamp", ""], "floor": false, "w_min": 1, "h_min": 1},
}
## Żarówki zaplecza: [głębokość od ściany tła (m), energia, kolor]. Bliska cieplejsza i jaśniejsza, daleka słabsza i chłodniejsza —
## dwa punkty światła dają oku skalę odległości. Energię stroi próg jasności otworu (≤ ok. 0,02 luminancji liniowej, `DEPTH_PLAN.md` N0).
const BULBS := [[3.0, 1.8, Color(1.0, 0.72, 0.42)], [7.0, 1.0, Color(0.86, 0.80, 0.70)]]
## Lampy w koszach w korytarzu: co 4 m, na zmianę po prawej i lewej, coraz słabsze i chłodniejsze.
const CAGES := [[2.5, 1.5, Color(1.0, 0.74, 0.46)], [6.5, 1.1, Color(0.95, 0.80, 0.62)], [10.5, 0.8, Color(0.82, 0.80, 0.74)], [14.5, 0.6, Color(0.74, 0.76, 0.76)]]
const GRATE_LAMP := [0.7, 1.2, Color(0.78, 0.88, 0.84)]    ## za kratą: [ułamek głębokości, energia, kolor] — zimna świetlówka magazynu
const MINE_LAMP := [1.6, 1.3, Color(1.0, 0.78, 0.45)]      ## sztolnia: [m przed czołem, energia, kolor] — daleka lampa górnicza
## Okno: lampa pokoju za oknem — [ułamek głębokości, energia, kolor] dla „tube” (zimna świetlówka dyspozytorni) i „bulb” (ciepła żarówka).
## Lampa stoi w 3/4 głębokości: zasięg (do ściany tła) to wtedy 3 m, a tylna ściana pokoju jest metr od lampy — jasna; w połowie
## głębokości tylna ściana leżała na samym końcu zasięgu i zostawała czarna. 2026-11-18: lampa przesunięta w bok okna i z ostrzejszym
## spadkiem (`WINDOW_ATTEN`) — jasna plama przy lampie i ciemne kąty zamiast równo oświetlonej ceglanej ściany, która czytała się jak obrazek.
const WINDOW_LAMPS := {"tube": [0.75, 1.9, Color(0.74, 0.86, 0.84)], "bulb": [0.75, 1.5, Color(1.0, 0.74, 0.46)]}
const WINDOW_ATTEN := 2.2                   ## krzywa spadku światła pokoju (wyżej = szybszy spadek od lampy; reszta wnęk ma 1,4)
const WINDOW_LAMP_X := 0.32                 ## lampa w tym ułamku szerokości otworu (od lewego ościeża) — plama światła z boku, nie na środku
const WINDOW_LAMP_Y := 0.55                 ## m: lampa wisi tyle pod górną krawędzią otworu — tuż pod nadprożem, z dołu widać ją w oknie
## Pokój za oknem tylko trochę większy od otworu: podłoga, strop i boki wchodzą w kadr pod kątem i rysują perspektywę głębi
## (2026-11-18: przy 1 m spadku podłogi, 0,7 m stropu i 0,9 m boków wszystko chowało się za murem i widać było samą tylną ścianę).
const ROOM_DROP := 0.3                      ## m: podłoga pokoju za oknem leży tyle pod parapetem
const ROOM_RISE := 0.2                      ## m: strop pokoju tyle nad nadprożem
const ROOM_SIDE := 0.3                      ## m: pokój szerszy od okna o tyle z każdej strony
const MULLION := 0.9                        ## m: najdalszy rozstaw szczebli ramy okna
const VENT_LAMP := [1.0, Color(1.0, 0.80, 0.56)]          ## kratka: [energia, kolor] — lampa na końcu kanału
const VENT_W := 0.9                         ## m: szerokość kratki (wysokość VENT_H); reszta kafla to mur
const VENT_H := 0.62
const SLAT_STEP := 0.09                     ## m: rozstaw żaluzji kratki
const BAR_STEP := 0.14                      ## m: rozstaw prętów kraty
const SET_STEP := 2.0                       ## m: rozstaw odrzwi obudowy w sztolni
const CHIP_DRAWS := 56                       ## losowania dawnych odprysków ramy (2 × 5 × 4 + 4 × 4): zużywane dalej, więc rekwizyty, podkłady i skała
											 ## sztolni zostają na miejscu (1.7.938)
const PORTAL_POST := Vector2(0.28, 0.32)     ## m: szerokość (x) i głębokość (z) stojaka odrzwi u wylotu sztolni (w głębi 0,22)
const PORTAL_CAP := 0.30                     ## m: wysokość stropnicy u wylotu — zakrywa brzeg skały z modeli (y_top − 0,12)
const PORTAL_X := 0.02                       ## m: stojak od brzegu otworu x0 (skała kończy się na x0 + 0,12, pod stojakiem)
const PORTAL_OUT := 0.04                     ## m: stropnica wystaje za x0 / x1 (w prostokącie wnęki + 0,1, który `test_rockskin.gd` pomija)
const PORTAL_SINK := 0.09                    ## m: stopa stojaka pod linią kafla (pas podłogi pod nim sięga 0,063 m w głąb)
static var _in_rock := false                 ## wnęka w ścianie tła ze skały (`_wall_mat` = `RockMat3D.rock_back_material`): kratka w betonowej oprawie; ustawia `build`

## Głębokość wpisu (m): podana albo domyślna dla rodzaju.
static func depth_of(d: Dictionary) -> float:
	var k: Dictionary = KINDS.get(String(d.get("kind", "")), KINDS["doorway"])
	return float(d.get("d", k["d"]))

## Kafle mapy (Vector2i) zajęte przez otwory wnęk: tu nie ma płyt ściany tła, pilastrów ani dekali.
static func cells(entries: Array) -> Dictionary:
	var out := {}
	for e in entries:
		var d := e as Dictionary
		for c in range(int(d["c0"]), int(d["c1"]) + 1):
			for r in range(int(d["r0"]), int(d["r1"]) + 1):
				out[Vector2i(c, r)] = true
	return out

## Prostokąty w płaszczyźnie x–z, w których las nie stawia drzew: [x0, x1, z_near, z_far] (m; z_near > z_far, oba ujemne).
static func forest_holes(entries: Array) -> Array:
	var out: Array = []
	for e in entries:
		var d := e as Dictionary
		out.append([float(int(d["c0"])) * T - TREE_MARGIN, float(int(d["c1"]) + 1) * T + TREE_MARGIN,
				WALL_Z + 0.5, WALL_Z - depth_of(d) - TREE_MARGIN])
	return out

## Błędy wpisów względem mapy (pusta tablica = w porządku): otwór na samym tle `b`, z podłogą pod spodem (rodzaje ścienne: ze ścianą
## tła `b` pod spodem), bez okien `|`, lamp `I`, stempli `!`, stref zawału `^` ani znaczników w kaflach otworu, poza strefami wydobycia;
## rodzaj, światło, głębokość i najmniejszy otwór z `KINDS`.
## Czy kafel obok okna zasłania pokój za nim: mur tła `b` albo lity kafel (beton, skała), nie powietrze, kładka ani ciecz.
static func _hides_room(ch: String) -> bool:
	return ch == "b" or (Level3D.is_solid_ch(ch) and ch != "~")

static func validate(rows: Array, entries: Array, dig_zones: Array = []) -> Array:
	var errs: Array = []
	for i in entries.size():
		var d := entries[i] as Dictionary
		var c0 := int(d.get("c0", -1))
		var c1 := int(d.get("c1", -1))
		var r0 := int(d.get("r0", -1))
		var r1 := int(d.get("r1", -1))
		var tag := "wnęka %d (%d–%d × %d–%d)" % [i, c0, c1, r0, r1]
		if c1 < c0 or r1 < r0 or c0 < 0 or r0 < 0:
			errs.append(tag + ": zły prostokąt")
			continue
		var kind := String(d.get("kind", ""))
		if not KINDS.has(kind):
			errs.append(tag + ": nieznany rodzaj %s" % kind)
			continue
		var k: Dictionary = KINDS[kind]
		if not (k["lit"] as Array).has(String(d.get("lit", ""))):
			errs.append(tag + ": światło „%s” niedozwolone dla rodzaju %s" % [d.get("lit", ""), kind])
		if depth_of(d) < float(k["d_min"]):
			errs.append(tag + ": za płytka (d < %.1f m dla rodzaju %s)" % [float(k["d_min"]), kind])
		var w_min := int(k.get("w_min", 2))
		var h_min := int(k.get("h_min", 2))
		if c1 - c0 + 1 < w_min or r1 - r0 + 1 < h_min:
			errs.append(tag + ": otwór mniejszy niż %d × %d kafli dla rodzaju %s" % [w_min, h_min, kind])
		var on_floor := bool(k.get("floor", true))
		for c in range(c0, c1 + 1):
			for r in range(r0, r1 + 1):
				var ch := Level3D._ch(rows, c, r)
				if ch != "b":
					errs.append(tag + ": kafel (%d, %d) to „%s”, nie samo tło `b`" % [c, r, ch])
			var below := Level3D._ch(rows, c, r1 + 1)
			if on_floor and not Level3D.is_solid_ch(below):
				errs.append(tag + ": pod kolumną %d nie ma podłogi" % c)
			elif not on_floor and below != "b":
				errs.append(tag + ": pod kolumną %d jest „%s”, a rodzaj %s wisi w ścianie tła `b`" % [c, below, kind])
		if kind == "window":                                  # pokój za oknem jest szerszy i wyższy od otworu: wokół musi stać mur tła albo lity kafel
			for r in range(r0 - 1, r1 + 1):                   # (bryła litego kafla sięga do ściany tła, `Level3D` DEPTH_FRONT + DEPTH_BACK)
				for c in [c0 - 1, c1 + 1]:
					if not _hides_room(Level3D._ch(rows, c, r)):
						errs.append(tag + ": obok okna kafel (%d, %d) to „%s”, a pokój chowa się za murem tła `b` albo litym kaflem" % [c, r, Level3D._ch(rows, c, r)])
			for c in range(c0, c1 + 1):
				if not _hides_room(Level3D._ch(rows, c, r0 - 1)):
					errs.append(tag + ": nad oknem kafel (%d, %d) to „%s”, nie mur tła `b` ani lity kafel" % [c, r0 - 1, Level3D._ch(rows, c, r0 - 1)])
		for z in dig_zones:
			var zr := Rect2i(int(z[0]), int(z[1]), int(z[2]) - int(z[0]) + 1, int(z[3]) - int(z[1]) + 1)
			if zr.intersects(Rect2i(c0 - 1, r0 - 1, c1 - c0 + 3, r1 - r0 + 3)):
				errs.append(tag + ": zachodzi na strefę wydobycia")
	return errs

## Buduje wnęki pod `parent` (węzeł geometrii mapy). `quality`: 0 = LOW (bez świateł, same świecące bańki), 1–2 = światła wnęk.
static func build(parent: Node3D, rows: Array, entries: Array, quality := 2) -> void:
	if entries.is_empty():
		return
	for i in entries.size():
		await LoadSlice.breath()
		var d := entries[i] as Dictionary
		_wall_mat = _building_wall(d)
		_rec = Level3D.plaster_cut if plastered(d) else 0.0
		_in_rock = _wall_mat != null and _wall_mat == RockMat3D.rock_back_material()
		var root := Node3D.new()
		root.name = "Niche%d" % i
		parent.add_child(root)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(str(rows.size()) + str(d))
		var g := _geom(d)
		match String(d.get("kind", "doorway")):
			"corridor":
				_build_corridor(root, d, g, rng, quality)
			"grate":
				_build_grate(root, d, g, rng, quality)
			"shelf":
				_build_shelf(root, g, rng)
			"drift":
				_build_drift(root, d, g, rng, quality)
			"window":
				_build_window(root, d, g, rng, quality)
			"vent":
				_build_vent(root, d, g, rng, quality)
			_:
				_build_doorway(root, d, g, rng, quality)
		_wall_mat = null
		_rec = 0.0
		_in_rock = false
		_merge_boxes(root)
		for n in root.find_children("*", "GeometryInstance3D", true, false):
			(n as VisualInstance3D).layers = 1 | LAYER_NICHE     # warstwa świata (kamera świata) + wnęki (światła wnęk)

## Scala pudła wnęki (BoxMesh) w jedną siatkę na materiał: okno ma ok. 40 brył, a każda to osobne wywołanie rysowania (N4: +0,3 ms GPU).
## Materiały mapują tekstury triplanarnie we współrzędnych świata (`Level3D.make_pbr`), więc scalona siatka wygląda tak samo.
## Obroty rodziców (skrzydło drzwi na zawiasie, łopatki wentylatora, żaluzje) wchodzą w transformację wierzchołków.
static func _merge_boxes(root: Node3D) -> void:
	var groups := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not (mi.mesh is BoxMesh) or mi.material_override == null:
			continue
		var xf := mi.transform
		var p := mi.get_parent()
		while p != root and p is Node3D:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		if not groups.has(mi.material_override):
			groups[mi.material_override] = []
		(groups[mi.material_override] as Array).append([mi, xf])
	var k := 0
	for mat in groups:
		var items: Array = groups[mat]
		if items.size() < 2:
			continue
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for it in items:
			st.append_from((it[0] as MeshInstance3D).mesh, 0, it[1])
		var merged := MeshInstance3D.new()
		merged.name = "Merged%d" % k
		merged.mesh = st.commit()
		merged.material_override = mat
		root.add_child(merged)
		k += 1
		for it in items:
			var mi := it[0] as MeshInstance3D
			mi.get_parent().remove_child(mi)
			mi.free()

## Wymiary otworu i wnęki (m, układ widoku 3D): brzegi otworu, światło otworu w ościeżach, spód nadproża, lico ściany i tył wnęki.
static func _geom(d: Dictionary) -> Dictionary:
	var x0 := float(int(d["c0"])) * T
	var x1 := float(int(d["c1"]) + 1) * T
	var y_top := -float(int(d["r0"])) * T
	var depth := depth_of(d)
	return {"x0": x0, "x1": x1, "y_top": y_top, "y_floor": -float(int(d["r1"]) + 1) * T, "depth": depth, "z_back": WALL_Z - depth,
			"ix0": x0 + JAMB, "ix1": x1 - JAMB, "iy1": y_top - LINTEL, "front": WALL_Z + 0.3}

## Czoło pokoju za oknem na tylnej płaszczyźnie ściany tła (m): jego ściany, strop i podłoga sięgają poza otwór i chowają się za ścianą.
## Pozostałe rodzaje mieszczą się w ramie otworu — pusty prostokąt.
static func room_rect(d: Dictionary) -> Rect2:
	if String(d["kind"]) != "window":
		return Rect2()
	var g := _geom(d)
	var out := ROOM_SIDE + SKIN
	var y0: float = g.y_floor - ROOM_DROP - SKIN
	return Rect2(g.x0 - out, y0, g.x1 - g.x0 + 2.0 * out, g.y_top + ROOM_RISE + SKIN - y0)

## Materiał muru wnęki w budynku 3D (`Shell3D.buildings`): ściana tylna typu budynku — w żelbetowym posterunku 1.3 beton zamiast cegły
## (przegląd budynków 2026-11-17: ceglane ościeża i boki wnęk w betonowej ścianie); w ścianie tła ze skały (`Shell3D.back_rock`, od 1.7.630)
## skała — kratka w tunelu 1.3 miała ceglany kwadrat w skale; poza tym null (cegła). Ustawia `build` na czas wnęki.
static var _wall_mat: Material = null
static var _rec := 0.0                       ## m: o tyle cofnięte czoło muru wokół otworu za tynkiem z modeli (`plaster3d.gd`); ustawia `build`

## Czy wnęka leży w ścianie z tynkiem z modeli (`Level3D.plaster_rects`, budynki „vault”: kryjówka, B1).
static func plastered(d: Dictionary) -> bool:
	for q: Rect2i in Level3D.plaster_rects:
		if q.encloses(Rect2i(int(d["c0"]), int(d["r0"]), int(d["c1"]) - int(d["c0"]) + 1, int(d["r1"]) - int(d["r0"]) + 1)):
			return true
	return false

## Światło otworu na licu ściany (m, x w prawo, y w górę): tu tynk ma dziurę. Ościeża, nadproże i mur wokół kratki tynk zakrywa.
## `n_rows` — liczba wierszy mapy, z której `build` liczy ziarno (środek kratki ma losowe przesunięcie w pionie).
static func opening(d: Dictionary, n_rows: int) -> Rect2:
	var g := _geom(d)
	if String(d.get("kind", "")) == "vent":
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(str(n_rows) + str(d))
		var v := _vent_rect(g, rng)
		return v.grow(0.025)                                   # brzeg tynku pod ramą kratki (0,05 m)
	return Rect2(g.ix0, g.y_floor, g.ix1 - g.ix0, g.iy1 - g.y_floor)

## Kratka w kaflu: prostokąt (m) z losowym przesunięciem środka w pionie (pierwsze losowanie wnęki).
static func _vent_rect(g: Dictionary, rng: RandomNumberGenerator) -> Rect2:
	var cx: float = (g.x0 + g.x1) * 0.5
	var cy: float = (g.y_floor + g.y_top) * 0.5 + rng.randf_range(-0.1, 0.1)
	var gw := minf(VENT_W, g.x1 - g.x0 - 0.3)
	var gh := minf(VENT_H, g.y_top - g.y_floor - 0.3)
	return Rect2(cx - gw * 0.5, cy - gh * 0.5, gw, gh)

static func _building_wall(d: Dictionary) -> Material:
	for b: Dictionary in Shell3D.buildings:
		if int(d["c0"]) >= int(b["c0"]) and int(d["c1"]) <= int(b["c1"]) and int(d["r0"]) > int(b["r0"]) and int(d["r1"]) < int(b["r1"]):
			var spec: Dictionary = Building3D.KINDS.get(String(b["kind"]), Building3D.KINDS["bunker"])
			return Building3D._tinted(spec.get("back", spec["wall"]))     # z przyciemnieniem jak ściana tylna budynku, w rzucie świata
	for c in range(int(d["c0"]), int(d["c1"]) + 1):              # ściana tła w materiale budynku poza obrysem (`Shell3D.bld_walls`, piwniczka 1.3)
		for r in range(int(d["r0"]), int(d["r1"]) + 1):
			if Shell3D.bld_walls.has(Vector2i(c, r)):
				var spec2: Dictionary = Building3D.KINDS.get(String(Shell3D.bld_walls[Vector2i(c, r)]), Building3D.KINDS["bunker"])
				return Building3D._tinted(spec2.get("back", spec2["wall"]))
	if Shell3D.back_rock((int(d["c0"]) + int(d["c1"])) >> 1, int(d["r1"])):
		return RockMat3D.rock_back_material()                         # ton ściany tła ze skały wokół wnęki
	return null

static func _mats() -> Dictionary:
	return {
		"wall": _wall_mat if _wall_mat != null else Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone"),
		"conc": Level3D.make_pbr("concrete", 0.33, Color(0.30, 0.31, 0.33), 0.9, 1.0, 1.0, false, "stone"),
		"metal": Level3D.make_pbr("metal", 0.40, Color(0.28, 0.30, 0.34), 0.6, 1.0, 0.7, false, "rust"),
		# skała sztolni `drift` jak ściana tła podziemi (UNDERGROUND_PLAN.md D2, `RockMat3D.rock_back_material`); do 1.7.838 grunt `terrain`
		# z rastrem kamyków i brudem ściółki — ściany sztolni wyglądały jak dno lasu (przegląd podziemi 2026-12-11)
		"rock": RockMat3D.rock_back_material(),
		"void": Level3D.make_mat(Color(0.01, 0.01, 0.012), 1.0),
	}

## Rama otworu w grubości płyty ściany tła: ościeża i nadproże z betonu z fazą 2,5 cm jak w budynkach (`Building3D.CHAMFER`) — wnęka ma ramę,
## nie gołe prostokątne cięcie (lekcja z `ATMOSPHERE_PLAN.md` F4). Do 1.7.937 z cegły z kilkunastoma odpryskami w świetle otworu: przy skale
## z modeli czytały się jak klocki (raport materiałów 2026-12-20, rys. 6). Sztolnia ma zamiast ramy odrzwia (`_build_drift`).
## `burn` = false (okno): bez losowań dawnych odprysków — okno ich nie miało.
static func _frame(root: Node3D, g: Dictionary, rng: RandomNumberGenerator, mat: Material, burn := true) -> void:
	var xfs := [Timber3D._span_box(Vector3(g.x0, g.y_floor, WALL_Z), Vector3(g.ix0, g.y_top, g.front - _rec)),
			Timber3D._span_box(Vector3(g.ix1, g.y_floor, WALL_Z), Vector3(g.x1, g.y_top, g.front - _rec)),
			Timber3D._span_box(Vector3(g.ix0, g.iy1, WALL_Z - 0.05), Vector3(g.ix1, g.y_top, g.front + 0.04))]
	var mi := MeshInstance3D.new()
	mi.name = "Frame"
	mi.mesh = Building3D._box_mesh(xfs, false, Building3D.CHAMFER)
	mi.material_override = mat
	root.add_child(mi)
	if burn:
		_burn(rng)

## Losowania dawnych odprysków (`CHIP_DRAWS`): reszta wnęki losuje dalej to samo co do 1.7.937.
static func _burn(rng: RandomNumberGenerator) -> void:
	for i in CHIP_DRAWS:
		rng.randf()

## Skorupa wnęki: podłoga, strop i boki od ściany tła do tyłu; ściana końcowa osobno (rodzaje mają w niej drzwi, czoło skały itd.).
static func _shell(root: Node3D, g: Dictionary, floor_mat: Material, ceil_mat: Material, side_mat: Material) -> void:
	_box(root, "Floor", Vector3(g.ix0 - SKIN, g.y_floor - SKIN, g.z_back - SKIN), Vector3(g.ix1 + SKIN, g.y_floor, WALL_Z), floor_mat)
	_box(root, "Ceiling", Vector3(g.ix0 - SKIN, g.iy1, g.z_back - SKIN), Vector3(g.ix1 + SKIN, g.iy1 + SKIN, WALL_Z), ceil_mat)
	_box(root, "SideL", Vector3(g.ix0 - SKIN, g.y_floor, g.z_back - SKIN), Vector3(g.ix0, g.iy1, WALL_Z), side_mat)
	_box(root, "SideR", Vector3(g.ix1, g.y_floor, g.z_back - SKIN), Vector3(g.ix1 + SKIN, g.iy1, WALL_Z), side_mat)

## Świecąca bańka (emisja bez cieniowania, widoczna także na LOW) i — od MEDIUM — światło tylko na bryły wnęk, bez cienia i bez mgły,
## z zasięgiem kończącym się na ścianie tła.
static func _lamp(root: Node3D, at: Vector3, energy: float, col: Color, quality: int, radius := 0.06, glow := BULB_GLOW, atten := 1.4) -> void:
	var bulb := SphereMesh.new()
	bulb.radius = radius
	bulb.height = radius * 2.0
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = col * glow
	var bi := MeshInstance3D.new()
	bi.name = "Bulb"
	bi.mesh = bulb
	bi.material_override = bm
	bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bi.position = at
	root.add_child(bi)
	if quality <= 0:
		return
	var l := OmniLight3D.new()
	l.name = "NicheLight"
	l.light_color = col
	l.light_energy = energy
	l.omni_range = minf(BULB_RANGE, (WALL_Z - LIGHT_EDGE) - at.z)
	l.omni_attenuation = atten
	l.light_cull_mask = LAYER_NICHE
	l.light_volumetric_fog_energy = 0.0
	l.light_specular = 0.3
	l.shadow_enabled = false
	l.position = at
	root.add_child(l)

## Rura wzdłuż wnęki pod stropem (prowadzi oko w głąb).
static func _pipe(root: Node3D, nm: String, x: float, y: float, z_back: float, r: float, mat: Material) -> void:
	var pipe := CylinderMesh.new()
	pipe.top_radius = r
	pipe.bottom_radius = r
	pipe.height = (WALL_Z - z_back) + 0.4
	pipe.radial_segments = 10
	var pm := MeshInstance3D.new()
	pm.name = nm
	pm.mesh = pipe
	pm.material_override = mat
	pm.rotation.x = PI * 0.5
	pm.position = Vector3(x, y, (WALL_Z + z_back) * 0.5 + 0.1)
	root.add_child(pm)

## doorway: korytarz zaplecza z uchylonymi drzwiami w ścianie końcowej, rurą, korytkiem, beczką i skrzynią; dwie żarówki („bulb”).
static func _build_doorway(root: Node3D, d: Dictionary, g: Dictionary, rng: RandomNumberGenerator, quality: int) -> void:
	var m := _mats()
	_frame(root, g, rng, m.conc)
	_shell(root, g, m.conc, m.conc, m.wall)
	# ściana końcowa z uchylonymi drzwiami: futryna, za nią ciemna szczelina, skrzydło obrócone ku korytarzowi
	var door_w := 1.0
	var door_h := minf(2.1, g.iy1 - g.y_floor - 0.2)
	var dx0: float = g.ix0 + (g.ix1 - g.ix0) * 0.62
	_box(root, "BackL", Vector3(g.ix0, g.y_floor, g.z_back - SKIN), Vector3(dx0, g.iy1, g.z_back), m.wall)
	_box(root, "BackR", Vector3(dx0 + door_w, g.y_floor, g.z_back - SKIN), Vector3(g.ix1, g.iy1, g.z_back), m.wall)
	_box(root, "BackTop", Vector3(dx0, g.y_floor + door_h, g.z_back - SKIN), Vector3(dx0 + door_w, g.iy1, g.z_back), m.wall)
	_box(root, "DoorVoid", Vector3(dx0, g.y_floor, g.z_back - SKIN - 1.2), Vector3(dx0 + door_w, g.y_floor + door_h, g.z_back - SKIN - 1.1), m.void)
	var hinge := Node3D.new()                             # zawias po lewej, skrzydło uchylone do korytarza
	hinge.name = "DoorHinge"
	hinge.position = Vector3(dx0 + 0.02, g.y_floor, g.z_back + 0.03)
	hinge.rotation.y = deg_to_rad(-38.0)                  # ujemny kąt: wolny brzeg skrzydła wychodzi ku kamerze (+z)
	root.add_child(hinge)
	_box(hinge, "DoorLeaf", Vector3(0.0, 0.0, -0.025), Vector3(door_w - 0.04, door_h - 0.03, 0.025), m.metal)
	_pipe(root, "Pipe", g.ix0 + 0.22, g.iy1 - 0.16, g.z_back, 0.07, m.metal)
	_box(root, "Tray", Vector3(g.ix1 - 0.42, g.iy1 - 0.12, g.z_back), Vector3(g.ix1 - 0.12, g.iy1 - 0.09, WALL_Z + 0.1), m.metal)
	_prop(root, "barrel", Vector3(g.ix1 - 0.45, g.y_floor, WALL_Z - g.depth * 0.42), 0.9, rng.randf_range(0.0, TAU))
	_prop(root, "crate", Vector3(g.ix0 + 0.5, g.y_floor, WALL_Z - g.depth * 0.68), 0.7, rng.randf_range(-0.3, 0.3))
	if String(d.get("lit", "")) != "bulb":
		return
	for b in BULBS:
		var bz := WALL_Z - float(b[0])
		if bz < g.z_back + 0.4:
			continue
		var at := Vector3(g.ix0 + (g.ix1 - g.ix0) * 0.45, g.iy1 - BULB_DROP, bz)
		_box(root, "Cord", at + Vector3(-0.006, 0.08, -0.006), Vector3(at.x + 0.006, g.iy1, at.z + 0.006), m.metal)
		_lamp(root, at, float(b[1]), b[2], quality)

## corridor: długi korytarz techniczny (10–15 m) — lampy w koszach na zmianę po bokach, boczne przejście w połowie, dwie rury,
## korytko i zamknięte drzwi na końcu; im dalej, tym ciemniej i chłodniej.
static func _build_corridor(root: Node3D, d: Dictionary, g: Dictionary, rng: RandomNumberGenerator, quality: int) -> void:
	var m := _mats()
	_frame(root, g, rng, m.conc)
	_box(root, "Floor", Vector3(g.ix0 - SKIN, g.y_floor - SKIN, g.z_back - SKIN), Vector3(g.ix1 + SKIN, g.y_floor, WALL_Z), m.conc)
	_box(root, "Ceiling", Vector3(g.ix0 - SKIN, g.iy1, g.z_back - SKIN), Vector3(g.ix1 + SKIN, g.iy1 + SKIN, WALL_Z), m.conc)
	_box(root, "SideR", Vector3(g.ix1, g.y_floor, g.z_back - SKIN), Vector3(g.ix1 + SKIN, g.iy1, WALL_Z), m.wall)
	# lewy bok z przejściem w bok w połowie korytarza (ciemna szczelina — korytarz „idzie dalej” poza kadr)
	var zg: float = WALL_Z - g.depth * 0.55
	var gw := 1.1
	var gh := minf(2.1, g.iy1 - g.y_floor - 0.2)
	_box(root, "SideL_a", Vector3(g.ix0 - SKIN, g.y_floor, zg + gw * 0.5), Vector3(g.ix0, g.iy1, WALL_Z), m.wall)
	_box(root, "SideL_b", Vector3(g.ix0 - SKIN, g.y_floor, g.z_back - SKIN), Vector3(g.ix0, g.iy1, zg - gw * 0.5), m.wall)
	_box(root, "SideL_top", Vector3(g.ix0 - SKIN, g.y_floor + gh, zg - gw * 0.5), Vector3(g.ix0, g.iy1, zg + gw * 0.5), m.wall)
	_box(root, "SideVoid", Vector3(g.ix0 - SKIN - 1.3, g.y_floor, zg - gw * 0.5), Vector3(g.ix0 - SKIN - 1.2, g.y_floor + gh, zg + gw * 0.5), m.void)
	_box(root, "Back", Vector3(g.ix0, g.y_floor, g.z_back - SKIN), Vector3(g.ix1, g.iy1, g.z_back), m.wall)
	var door_h := minf(2.05, g.iy1 - g.y_floor - 0.25)
	var dxc: float = (g.ix0 + g.ix1) * 0.5
	_box(root, "EndDoor", Vector3(dxc - 0.45, g.y_floor, g.z_back), Vector3(dxc + 0.45, g.y_floor + door_h, g.z_back + 0.05), m.metal)
	_box(root, "EndFrame", Vector3(dxc - 0.55, g.y_floor + door_h, g.z_back), Vector3(dxc + 0.55, g.y_floor + door_h + 0.08, g.z_back + 0.07), m.metal)
	_pipe(root, "PipeL", g.ix0 + 0.18, g.iy1 - 0.14, g.z_back, 0.08, m.metal)
	_pipe(root, "PipeL2", g.ix0 + 0.40, g.iy1 - 0.12, g.z_back, 0.05, m.metal)
	_box(root, "Tray", Vector3(g.ix1 - 0.40, g.iy1 - 0.12, g.z_back), Vector3(g.ix1 - 0.10, g.iy1 - 0.09, WALL_Z + 0.1), m.metal)
	_prop(root, "barrel", Vector3(g.ix1 - 0.42, g.y_floor, WALL_Z - g.depth * 0.30), 0.9, rng.randf_range(0.0, TAU))
	_prop(root, "mil_crate", Vector3(g.ix0 + 0.45, g.y_floor, WALL_Z - g.depth * 0.82), 0.5, rng.randf_range(-0.4, 0.4))
	if String(d.get("lit", "")) != "cage":
		return
	for i in CAGES.size():
		var b: Array = CAGES[i]
		var bz := WALL_Z - float(b[0])
		if bz < g.z_back + 0.6:
			continue
		var right := i % 2 == 0
		var wx: float = g.ix1 if right else g.ix0
		var sgn := -1.0 if right else 1.0
		var at := Vector3(wx + sgn * 0.20, g.iy1 - BULB_DROP, bz)     # nisko, jak żarówki zaplecza: dalsze lampy nie chowają się za nadprożem
		_box(root, "Bracket%d" % i, Vector3(wx, at.y + 0.08, bz - 0.03), Vector3(wx + sgn * 0.22, at.y + 0.12, bz + 0.03), m.metal)
		_box(root, "Conduit%d" % i, Vector3(wx + sgn * 0.02, at.y + 0.12, bz - 0.012), Vector3(wx + sgn * 0.045, g.iy1, bz + 0.012), m.metal)
		for k in 3:                                       # kosz: trzy pręty wokół bańki
			var a := float(k) * TAU / 3.0
			var p := at + Vector3(cos(a) * 0.075, 0.0, sin(a) * 0.075)
			_box(root, "Cage%d_%d" % [i, k], p + Vector3(-0.006, -0.09, -0.006), p + Vector3(0.006, 0.09, 0.006), m.metal)
		_lamp(root, at, float(b[1]), b[2], quality, 0.05)

## grate: pomieszczenie za kratą — pręty w świetle otworu (sylwetką na tle oświetlonego wnętrza), szafka, regał i kanister,
## zimna świetlówka w głębi („bulb”).
static func _build_grate(root: Node3D, d: Dictionary, g: Dictionary, rng: RandomNumberGenerator, quality: int) -> void:
	var m := _mats()
	_frame(root, g, rng, m.conc)
	_shell(root, g, m.conc, m.conc, m.wall)
	_box(root, "Back", Vector3(g.ix0, g.y_floor, g.z_back - SKIN), Vector3(g.ix1, g.iy1, g.z_back), m.wall)
	# krata: pionowe pręty co BAR_STEP i dwie płaskowniki, w grubości ściany tła (jedno wywołanie rysowania na pręty)
	var bz: float = WALL_Z + 0.12
	var h: float = g.iy1 - g.y_floor
	var bar := BoxMesh.new()
	bar.size = Vector3(0.028, h, 0.028)
	var n := int(floor((g.ix1 - g.ix0 - 0.04) / BAR_STEP))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bar
	mm.instance_count = n
	var x_start: float = (g.ix0 + g.ix1) * 0.5 - float(n - 1) * BAR_STEP * 0.5
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(x_start + float(i) * BAR_STEP, g.y_floor + h * 0.5, bz)))
	var mi := MultiMeshInstance3D.new()
	mi.name = "Bars"
	mi.multimesh = mm
	mi.material_override = m.metal
	root.add_child(mi)
	for k in 2:
		var fy: float = g.y_floor + (0.35 if k == 0 else h - 0.35)
		_box(root, "FlatBar%d" % k, Vector3(g.ix0, fy - 0.03, bz - 0.025), Vector3(g.ix1, fy + 0.03, bz + 0.025), m.metal)
	_prop(root, "locker", Vector3(g.ix0 + 0.55, g.y_floor, g.z_back + 0.35), 1.9, rng.randf_range(-0.05, 0.05))
	_prop(root, "rack", Vector3(g.ix1 - 0.75, g.y_floor, g.z_back + 0.45), 1.8, rng.randf_range(-0.05, 0.05))
	_prop(root, "jerrycan", Vector3((g.ix0 + g.ix1) * 0.5 + 0.2, g.y_floor, WALL_Z - g.depth * 0.45), 0.45, rng.randf_range(0.0, TAU))
	if String(d.get("lit", "")) != "bulb":
		return
	var at := Vector3((g.ix0 + g.ix1) * 0.5, g.iy1 - 0.6, WALL_Z - g.depth * float(GRATE_LAMP[0]))
	_box(root, "Tube", at + Vector3(-0.45, -0.02, -0.04), at + Vector3(0.45, 0.03, 0.04), m.metal)
	for sx in [-0.4, 0.4]:
		_box(root, "TubeChain", at + Vector3(sx - 0.004, 0.03, -0.004), Vector3(at.x + sx + 0.004, g.iy1, at.z + 0.004), m.metal)
	_lamp(root, at + Vector3(0.0, -0.05, 0.0), float(GRATE_LAMP[1]), GRATE_LAMP[2], quality, 0.04)

## shelf: płytka wnęka (ok. 1–1,5 m) z regałami pod ścianą końcową i drobiazgami przed nimi; bez własnego światła — widać ją
## tylko w świetle sceny (latarka, flary), jak resztę ściany.
static func _build_shelf(root: Node3D, g: Dictionary, rng: RandomNumberGenerator) -> void:
	var m := _mats()
	_frame(root, g, rng, m.conc)
	_shell(root, g, m.conc, m.conc, m.wall)
	_box(root, "Back", Vector3(g.ix0, g.y_floor, g.z_back - SKIN), Vector3(g.ix1, g.iy1, g.z_back), m.wall)
	var models := ["shelf", "shelf_n", "shelf_b"]
	var w: float = g.ix1 - g.ix0
	var n := maxi(1, int(floor(w / 1.25)))
	var h := minf(2.0, g.iy1 - g.y_floor - 0.15)
	for i in n:
		var x: float = g.ix0 + w * (float(i) + 0.5) / float(n)
		_prop(root, models[(i + rng.randi_range(0, 2)) % models.size()], Vector3(x, g.y_floor, g.z_back + 0.32), h, rng.randf_range(-0.04, 0.04))
	_prop(root, "jerrycan", Vector3(g.ix0 + w * 0.2, g.y_floor, WALL_Z - g.depth * 0.25), 0.45, rng.randf_range(0.0, TAU))
	_prop(root, "tyre", Vector3(g.ix1 - w * 0.18, g.y_floor, WALL_Z - g.depth * 0.3), 0.32, rng.randf_range(0.0, TAU))

## drift: boczna sztolnia w tunelu — u wylotu ciężkie odrzwia (stojaki PORTAL_POST i stropnica PORTAL_CAP) na brzegu skały z modeli, w głąb
## obudowa z drewnianych odrzwi co SET_STEP, nierówne skalne ściany i strop, tory na podkładach, czoło skały na końcu i daleka lampa
## górnicza („mine”): bliska część zostaje ciemna, światło stoi w głębi. Do 1.7.937 wylot miał ceglaną ramę z odpryskami.
static func _build_drift(root: Node3D, d: Dictionary, g: Dictionary, rng: RandomNumberGenerator, quality: int) -> void:
	var m := _mats()
	_burn(rng)
	_box(root, "Floor", Vector3(g.ix0 - SKIN, g.y_floor - SKIN, g.z_back - SKIN), Vector3(g.ix1 + SKIN, g.y_floor, WALL_Z), m.rock)
	# skalne boki i strop z odcinków o losowym wcięciu — nierówny zarys zamiast gładkiej rury
	var seg := 1.2
	var z: float = WALL_Z
	var k := 0
	while z > g.z_back:
		var z2 := maxf(z - seg, g.z_back - SKIN)
		var il := rng.randf_range(0.0, 0.22)
		var ir := rng.randf_range(0.0, 0.22)
		var dt := rng.randf_range(0.0, 0.25)
		_box(root, "RockL%d" % k, Vector3(g.ix0 - SKIN, g.y_floor, z2), Vector3(g.ix0 + il, g.iy1, z), m.rock)
		_box(root, "RockR%d" % k, Vector3(g.ix1 - ir, g.y_floor, z2), Vector3(g.ix1 + SKIN, g.iy1, z), m.rock)
		_box(root, "RockTop%d" % k, Vector3(g.ix0 - SKIN, g.iy1 - dt, z2), Vector3(g.ix1 + SKIN, g.y_top + 0.05, z), m.rock)   # do brzegu otworu: bez ramy (od 1.7.938) pas y_top − 0,08…y_top prześwitywał przy --norockskin
		z = z2
		k += 1
	_box(root, "Face", Vector3(g.ix0, g.y_floor, g.z_back - SKIN), Vector3(g.ix1, g.iy1, g.z_back), m.rock)
	# odrzwia: dwa stojaki i stropnica — u wylotu ciężkie (w tej samej siatce `Sets`), w głębi co SET_STEP od SET_STEP za dawnymi pierwszymi
	var post_h: float = g.iy1 - g.y_floor - 0.28
	var zs: float = WALL_Z - 0.35 - SET_STEP
	var sets: Array = []
	var pz0: float = WALL_Z - 0.02
	var pz1: float = pz0 + PORTAL_POST.y
	var top: float = g.iy1 - 0.02
	sets.append(Timber3D._span_box(Vector3(g.x0 + PORTAL_X, g.y_floor - PORTAL_SINK, pz0), Vector3(g.x0 + PORTAL_X + PORTAL_POST.x, top, pz1)))
	sets.append(Timber3D._span_box(Vector3(g.x1 - PORTAL_X - PORTAL_POST.x, g.y_floor - PORTAL_SINK, pz0), Vector3(g.x1 - PORTAL_X, top, pz1)))
	sets.append(Timber3D._span_box(Vector3(g.x0 - PORTAL_OUT, top, pz0 - 0.01), Vector3(g.x1 + PORTAL_OUT, top + PORTAL_CAP, pz1 + 0.02)))
	while zs > g.z_back + 0.5:
		var lx: float = g.ix0 + 0.28
		var rx: float = g.ix1 - 0.28
		sets.append(Timber3D._span_box(Vector3(lx - 0.11, g.y_floor, zs - 0.11), Vector3(lx + 0.11, g.y_floor + post_h, zs + 0.11)))
		sets.append(Timber3D._span_box(Vector3(rx - 0.11, g.y_floor, zs - 0.11), Vector3(rx + 0.11, g.y_floor + post_h, zs + 0.11)))
		sets.append(Timber3D._span_box(Vector3(lx - 0.22, g.y_floor + post_h, zs - 0.12), Vector3(rx + 0.22, g.y_floor + post_h + 0.24, zs + 0.12)))
		zs -= SET_STEP
	Timber3D.build_timber(root, "Sets", sets, Color.WHITE)
	# tory na podkładach do czoła
	var cx: float = (g.ix0 + g.ix1) * 0.5
	for side in [-1.0, 1.0]:
		_box(root, "Rail%d" % int(side), Vector3(cx + side * 0.36 - 0.025, g.y_floor + 0.08, g.z_back), Vector3(cx + side * 0.36 + 0.025, g.y_floor + 0.14, WALL_Z + 0.05), m.metal)
	var sleepers: Array = []
	for i in int(floor((WALL_Z - g.z_back) / 0.6)):
		sleepers.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.06, 0.06)) * Basis.from_scale(Vector3(1.05, 0.08, 0.16)), Vector3(cx, g.y_floor + 0.04, WALL_Z - 0.3 - float(i) * 0.6)))
	Timber3D.build_timber(root, "Sleepers", sleepers)
	_prop(root, "logs", Vector3(g.ix1 - 0.6, g.y_floor, WALL_Z - g.depth * 0.45), 0.45, rng.randf_range(-0.3, 0.3))
	if String(d.get("lit", "")) != "mine":
		return
	var lz: float = g.z_back + float(MINE_LAMP[0])
	var at := Vector3(cx - 0.25, g.y_floor + post_h * 0.6, lz)    # na długim haku: wyżej stropnice bliższych odrzwi zasłaniają lampę w kadrze
	_box(root, "LampHook", Vector3(at.x - 0.005, at.y + 0.05, lz - 0.005), Vector3(at.x + 0.005, g.y_floor + post_h, lz + 0.005), m.metal)
	_box(root, "LampHood", at + Vector3(-0.05, 0.03, -0.05), at + Vector3(0.05, 0.08, 0.05), m.metal)
	_lamp(root, at, float(MINE_LAMP[1]), MINE_LAMP[2], quality, 0.045, 2.4)

## window (N4): wysokie okno w ramie ze szczeblami i resztkami ciemnych szyb, za nim pokój niewiele większy od otworu (podłoga, strop
## i boki widać w perspektywie): szafa sterownicza z lampkami pod tylną ścianą, krzesło i pion rury w połowie głębokości (sylwetki
## na tle jasnej plamy), szafka, rura pod stropem i lampa („tube” albo „bulb”) z boku okna.
static func _build_window(root: Node3D, d: Dictionary, g: Dictionary, rng: RandomNumberGenerator, quality: int) -> void:
	var m := _mats()
	_frame(root, g, rng, m.conc, false)
	_box(root, "Sill", Vector3(g.ix0 - 0.08, g.y_floor - 0.07, WALL_Z - 0.05), Vector3(g.ix1 + 0.08, g.y_floor + 0.06, g.front + 0.07), m.conc)
	# rama: obwód, szczeble co ≤ MULLION i ślemię na 55% wysokości; szyby tylko w części pól (reszta wybita)
	var fz: float = WALL_Z + 0.10
	var w: float = g.ix1 - g.ix0
	var h: float = g.iy1 - g.y_floor
	var n := maxi(2, int(ceil(w / MULLION)))
	var ty: float = g.y_floor + h * 0.55
	_box(root, "FrameB", Vector3(g.ix0, g.y_floor + 0.06, fz - 0.03), Vector3(g.ix1, g.y_floor + 0.11, fz + 0.03), m.metal)
	_box(root, "FrameT", Vector3(g.ix0, g.iy1 - 0.05, fz - 0.03), Vector3(g.ix1, g.iy1, fz + 0.03), m.metal)
	_box(root, "Transom", Vector3(g.ix0, ty - 0.025, fz - 0.03), Vector3(g.ix1, ty + 0.025, fz + 0.03), m.metal)
	for i in n + 1:
		var mx: float = g.ix0 + w * float(i) / float(n)
		_box(root, "Mullion%d" % i, Vector3(mx - 0.025, g.y_floor + 0.06, fz - 0.03), Vector3(mx + 0.025, g.iy1, fz + 0.03), m.metal)
	var glass := StandardMaterial3D.new()                    # ciemne, brudne szkło z połyskiem: odbija lampy i latarkę, a pokój widać przez nie
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # przyciemniony (szara mgiełka 16% czytała się jak zasłona)
	glass.albedo_color = Color(0.10, 0.13, 0.13, 0.42)
	glass.metallic = 0.3
	glass.metallic_specular = 0.9
	glass.roughness = 0.08
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in n:
		for j in 2:
			if rng.randf() < 0.35:
				continue                                      # wybita szyba
			var px0: float = g.ix0 + w * float(i) / float(n) + 0.025
			var px1: float = g.ix0 + w * float(i + 1) / float(n) - 0.025
			var py0: float = (g.y_floor + 0.11) if j == 0 else (ty + 0.025)
			var py1: float = (ty - 0.025) if j == 0 else (g.iy1 - 0.05)
			_box(root, "Pane%d_%d" % [i, j], Vector3(px0, py0, fz - 0.004), Vector3(px1, py1, fz + 0.004), glass)
	# pokój: szerszy od okna i wyższy (strop nad nadprożem, podłoga pod parapetem), od tylnej płaszczyzny ściany tła w głąb
	var rx0: float = g.x0 - ROOM_SIDE
	var rx1: float = g.x1 + ROOM_SIDE
	var ry0: float = g.y_floor - ROOM_DROP
	var ry1: float = g.y_top + ROOM_RISE
	_box(root, "Floor", Vector3(rx0 - SKIN, ry0 - SKIN, g.z_back - SKIN), Vector3(rx1 + SKIN, ry0, WALL_Z), m.conc)
	_box(root, "Ceiling", Vector3(rx0 - SKIN, ry1, g.z_back - SKIN), Vector3(rx1 + SKIN, ry1 + SKIN, WALL_Z), m.conc)
	_box(root, "SideL", Vector3(rx0 - SKIN, ry0, g.z_back - SKIN), Vector3(rx0, ry1, WALL_Z), m.wall)
	_box(root, "SideR", Vector3(rx1, ry0, g.z_back - SKIN), Vector3(rx1 + SKIN, ry1, WALL_Z), m.wall)
	_box(root, "Back", Vector3(rx0, ry0, g.z_back - SKIN), Vector3(rx1, ry1, g.z_back), m.wall)
	# szafa sterownicza pod tylną ścianą: korpus, pulpit i lampki (świecą też na LOW)
	var cx: float = (g.ix0 + g.ix1) * 0.5 + rng.randf_range(-0.3, 0.3)
	var cw := minf(2.2, rx1 - rx0 - 1.4)
	_box(root, "Console", Vector3(cx - cw * 0.5, ry0, g.z_back + 0.05), Vector3(cx + cw * 0.5, ry0 + 1.9, g.z_back + 0.55), m.metal)
	_box(root, "Desk", Vector3(cx - cw * 0.5, ry0 + 0.85, g.z_back + 0.55), Vector3(cx + cw * 0.5, ry0 + 0.95, g.z_back + 0.95), m.metal)
	var leds: Array = []                                      # trzy wspólne materiały lampek: scalanie łączy lampki jednego koloru
	for c in [Color(0.3, 1.0, 0.45), Color(1.0, 0.25, 0.2), Color(1.0, 0.75, 0.3)]:
		var lmc := StandardMaterial3D.new()
		lmc.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmc.albedo_color = c * 1.6
		leds.append(lmc)
	for k in 7:
		var lm: Material = leds[rng.randi_range(0, leds.size() - 1)]
		var lx := cx - cw * 0.4 + cw * 0.8 * rng.randf()
		var ly := ry0 + 1.15 + 0.6 * rng.randf()
		_box(root, "Led%d" % k, Vector3(lx - 0.025, ly - 0.02, g.z_back + 0.55), Vector3(lx + 0.025, ly + 0.02, g.z_back + 0.57), lm)
	_prop(root, "locker", Vector3(rx0 + 0.55, ry0, g.z_back + 0.4), 1.9, rng.randf_range(-0.05, 0.05))
	# w połowie głębokości: krzesło przy pulpicie i pion rury od podłogi do stropu — bliższe plany, które przesuwają się względem
	# tylnej ściany, gdy kamera jedzie (paralaksa), i rysują się sylwetką na tle plamy światła
	var chx := cx + rng.randf_range(-0.4, 0.4)
	var chz: float = g.z_back + 1.45
	_box(root, "ChairSeat", Vector3(chx - 0.22, ry0 + 0.44, chz - 0.22), Vector3(chx + 0.22, ry0 + 0.49, chz + 0.22), m.metal)
	_box(root, "ChairBack", Vector3(chx - 0.22, ry0 + 0.49, chz + 0.17), Vector3(chx + 0.22, ry0 + 0.95, chz + 0.22), m.metal)
	for lx in [-0.19, 0.19]:
		for lz in [-0.19, 0.19]:
			_box(root, "ChairLeg", Vector3(chx + lx - 0.015, ry0, chz + lz - 0.015), Vector3(chx + lx + 0.015, ry0 + 0.44, chz + lz + 0.015), m.metal)
	var riser := CylinderMesh.new()
	riser.top_radius = 0.07
	riser.bottom_radius = 0.07
	riser.height = ry1 - ry0
	riser.radial_segments = 10
	var rm := MeshInstance3D.new()
	rm.name = "Riser"
	rm.mesh = riser
	rm.material_override = m.metal
	rm.position = Vector3(g.ix1 - 0.35, (ry0 + ry1) * 0.5, WALL_Z - g.depth * 0.45)
	root.add_child(rm)
	var pipe := CylinderMesh.new()                            # rura w poprzek pokoju pod stropem
	pipe.top_radius = 0.08
	pipe.bottom_radius = 0.08
	pipe.height = rx1 - rx0
	pipe.radial_segments = 10
	var pm := MeshInstance3D.new()
	pm.name = "RoomPipe"
	pm.mesh = pipe
	pm.material_override = m.metal
	pm.rotation.z = PI * 0.5
	pm.position = Vector3((rx0 + rx1) * 0.5, ry1 - 0.25, g.z_back + 0.3)
	root.add_child(pm)
	var lit := String(d.get("lit", ""))
	if not WINDOW_LAMPS.has(lit):
		return
	var wl: Array = WINDOW_LAMPS[lit]
	var at := Vector3(lerpf(g.ix0, g.ix1, WINDOW_LAMP_X), g.y_top - WINDOW_LAMP_Y, WALL_Z - g.depth * float(wl[0]))
	if lit == "tube":
		_box(root, "Tube", at + Vector3(-0.5, -0.02, -0.04), at + Vector3(0.5, 0.03, 0.04), m.metal)
		for sx in [-0.45, 0.45]:
			_box(root, "TubeChain", at + Vector3(sx - 0.004, 0.03, -0.004), Vector3(at.x + sx + 0.004, ry1, at.z + 0.004), m.metal)
		_lamp(root, at + Vector3(0.0, -0.05, 0.0), float(wl[1]), wl[2], quality, 0.04, BULB_GLOW, WINDOW_ATTEN)
	else:
		_box(root, "Cord", at + Vector3(-0.006, 0.08, -0.006), Vector3(at.x + 0.006, ry1, at.z + 0.006), m.metal)
		_lamp(root, at, float(wl[1]), wl[2], quality, 0.06, BULB_GLOW, WINDOW_ATTEN)

## vent (N4): kratka w jednym kaflu — mur wokół kratki, rama i ukośne żaluzje, za nimi blaszany kanał w głąb z wentylatorem
## i lampą na końcu („lamp”): światło widać w szczelinach żaluzji, łopatki wentylatora rysują się na jego tle.
static func _build_vent(root: Node3D, d: Dictionary, g: Dictionary, rng: RandomNumberGenerator, quality: int) -> void:
	var m := _mats()
	var v := _vent_rect(g, rng)
	var cx: float = v.get_center().x
	var cy: float = v.get_center().y
	var gw := v.size.x
	var gh := v.size.y
	var gx0 := v.position.x
	var gx1 := v.end.x
	var gy0 := v.position.y
	var gy1 := v.end.y
	# mur w kaflu wokół kratki (płyta ściany tła w tym kaflu jest wycięta); za tynkiem cofnięty jak reszta muru
	var fw: float = g.front - _rec
	var sm: Material = m.conc if _in_rock else m.wall   # w skale betonowa oprawa kratki zamiast płyty skały wokół niej
	_box(root, "WallL", Vector3(g.x0, g.y_floor, WALL_Z), Vector3(gx0, g.y_top, fw), sm)
	_box(root, "WallR", Vector3(gx1, g.y_floor, WALL_Z), Vector3(g.x1, g.y_top, fw), sm)
	_box(root, "WallB", Vector3(gx0, g.y_floor, WALL_Z), Vector3(gx1, gy0, fw), sm)
	_box(root, "WallT", Vector3(gx0, gy1, WALL_Z), Vector3(gx1, g.y_top, fw), sm)
	# rama kratki wystająca z lica i żaluzje pochylone w dół (od kamery widać szczeliny ze światłem)
	var fz: float = g.front + 0.03
	_box(root, "RimB", Vector3(gx0 - 0.05, gy0 - 0.05, g.front - 0.02), Vector3(gx1 + 0.05, gy0, fz), m.metal)
	_box(root, "RimT", Vector3(gx0 - 0.05, gy1, g.front - 0.02), Vector3(gx1 + 0.05, gy1 + 0.05, fz), m.metal)
	_box(root, "RimL", Vector3(gx0 - 0.05, gy0, g.front - 0.02), Vector3(gx0, gy1, fz), m.metal)
	_box(root, "RimR", Vector3(gx1, gy0, g.front - 0.02), Vector3(gx1 + 0.05, gy1, fz), m.metal)
	var ns := int(floor(gh / SLAT_STEP))
	for i in ns:
		var sy := gy0 + SLAT_STEP * (float(i) + 0.5)
		var sl := _box(root, "Slat%d" % i, Vector3(gx0, sy - 0.006, g.front - 0.09), Vector3(gx1, sy + 0.006, g.front - 0.01), m.metal)
		sl.rotation.x = deg_to_rad(-32.0)
	# kanał: blaszane ścianki od lica w głąb i zaślepka na końcu
	var e := 0.04
	_box(root, "DuctB", Vector3(gx0 - e, gy0 - e - 0.03, g.z_back), Vector3(gx1 + e, gy0 - e, g.front - 0.1), m.metal)
	_box(root, "DuctT", Vector3(gx0 - e, gy1 + e, g.z_back), Vector3(gx1 + e, gy1 + e + 0.03, g.front - 0.1), m.metal)
	_box(root, "DuctL", Vector3(gx0 - e - 0.03, gy0 - e, g.z_back), Vector3(gx0 - e, gy1 + e, g.front - 0.1), m.metal)
	_box(root, "DuctR", Vector3(gx1 + e, gy0 - e, g.z_back), Vector3(gx1 + e + 0.03, gy1 + e, g.front - 0.1), m.metal)
	_box(root, "DuctEnd", Vector3(gx0 - e, gy0 - e, g.z_back - 0.03), Vector3(gx1 + e, gy1 + e, g.z_back), m.metal)
	# wentylator w połowie kanału: piasta i trzy łopatki (sylwetka na tle lampy)
	var fan := Node3D.new()
	fan.name = "Fan"
	fan.position = Vector3(cx, cy, WALL_Z - g.depth * 0.45)
	fan.rotation.z = rng.randf_range(0.0, TAU)
	root.add_child(fan)
	_box(fan, "FanHub", Vector3(-0.05, -0.05, -0.03), Vector3(0.05, 0.05, 0.03), m.metal)
	var blade_r := minf(gw, gh) * 0.46
	for k in 3:
		var arm := Node3D.new()
		arm.rotation.z = float(k) * TAU / 3.0
		fan.add_child(arm)
		var bl := _box(arm, "Blade%d" % k, Vector3(0.04, -0.06, -0.01), Vector3(blade_r, 0.06, 0.01), m.metal)
		bl.rotation.x = deg_to_rad(25.0)
	if String(d.get("lit", "")) != "lamp":
		return
	_lamp(root, Vector3(cx, cy, g.z_back + 0.3), float(VENT_LAMP[0]), VENT_LAMP[1], quality, 0.05)

## Pudło między dwoma narożnikami (dowolna kolejność współrzędnych).
static func _box(root: Node3D, nm: String, a: Vector3, b: Vector3, mat: Material) -> MeshInstance3D:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	var bm := BoxMesh.new()
	bm.size = hi - lo
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = bm
	mi.material_override = mat
	mi.position = (lo + hi) * 0.5
	root.add_child(mi)
	return mi

## Model z art/items3d (`Level3D.model_mesh`) postawiony na `foot`, przeskalowany do wysokości `h` (m).
static func _prop(root: Node3D, model: String, foot: Vector3, h: float, yaw: float) -> void:
	var mm := Level3D.model_mesh(model)
	if mm.is_empty():
		return
	var mesh := mm[0] as Mesh
	var xf := mm[1] as Transform3D
	var aabb := xf * mesh.get_aabb()
	if aabb.size.y <= 0.0:
		return
	var k := h / aabb.size.y
	var mi := MeshInstance3D.new()
	mi.name = "Prop_" + model
	mi.mesh = mesh
	var b := Basis(Vector3.UP, yaw).scaled(Vector3(k, k, k))
	mi.transform = Transform3D(b, foot - b * Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)) * xf
	root.add_child(mi)
