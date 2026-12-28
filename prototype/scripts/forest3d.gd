extends RefCounted
## Las za poziomem (wydzielony z `level3d.gd`): teren w głąb (`forest_terrain`), dno, zbocza przy skarpach (`hills`), drzewa z modeli i karty dalekiego
## planu, runo, trawa na przedniej krawędzi i wiatr (`set_wind`).

const Level3D := preload("res://scripts/level3d.gd")
const Liquid3D := preload("res://scripts/liquid3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const LoadSlice := preload("res://scripts/load_slice.gd")

## Test (`tools/test_niches.gd`): przy `forest_probe` `build_forest` zapisuje podstawy wszystkich drzew po filtrze wnęk — w trybie headless
## MultiMesh nie przechowuje przekształceń egzemplarzy, więc test nie odczyta ich ze sceny.
static var forest_probe := false
static var forest_origins := PackedVector3Array()
static var forest_crowns := PackedFloat32Array()   ## promień korony [m] drzew z `forest_origins` (kłody 0)

## Drzewa lasu przy budynkach 3D (`buildings`): najbliższy pas lasu zaczyna się 1,2 m za bryłą, a korona ma 3–6 m promienia — sosna za halą 1.2
## wchodziła gałęziami przez ścianę tylną do środka (widać było w błysku burzy). Zwraca z, przy którym korona o promieniu `rad` mija ścianę
## tylną z okapem; drzewo z pniem w (x, y, z), które z budynkiem się nie styka, zostaje na swoim miejscu.
const TREE_WALL_GAP := 0.5                 ## m od ściany tylnej: okap dachu (`Building3D.EAVE`) i kołysanie na wietrze
static func clear_of_buildings(x: float, y: float, z: float, rad: float) -> float:
	for b: Dictionary in Shell3D.buildings:
		if y > -float(b["r0"]) * Level3D.T + 0.5:
			continue                                     # budynek pod ziemią: drzewo stoi nad jego dachem
		var dx := maxf(maxf(float(b["c0"]) * Level3D.T - x, x - float(int(b["c1"]) + 1) * Level3D.T), 0.0)
		if dx < rad:
			z = minf(z, -(Level3D.DEPTH_BACK + TREE_WALL_GAP) - sqrt(rad * rad - dx * dx))
	return z

## Promień korony modelu drzewa `name` w jego jednostkach (najdalszy bok obrysu od pnia); kłoda i brak modelu: 0.
static func crown_radius(name: String) -> float:
	var mm := Level3D.model_mesh(name) if name != "tree_log" else []
	if mm.is_empty():
		return 0.0
	var ab := (mm[1] as Transform3D) * (mm[0] as Mesh).get_aabb()
	return maxf(maxf(absf(ab.position.x), absf(ab.end.x)), maxf(absf(ab.position.z), absf(ab.end.z)))

## Czy punkt (x, z) leży w prostokącie wnęki (las go omija).
static func in_niche_hole(x: float, z: float) -> bool:
	for h in Shell3D.niche_holes:
		if x >= float(h[0]) and x <= float(h[1]) and z <= float(h[2]) and z >= float(h[3]):
			return true
	return false

## Las w głębi: sosny i świerki jako skrzyżowane karty z teksturą (art/world3d/forest, boczne rendery skanów Poly Haven z `tools/pine_cards.py --far`) w `MultiMesh`,
## w płaszczyznach z = −3,5 … −60 m nad kolumnami z otwartym niebem. Bliskie rzędy są rzadsze i wyższe (pnie w kadrze), dalekie gęste —
## razem z mgłą głębi i wstęgami mgły dają warstwy sylwetek zamiast pustego nieba.
const FOREST_DIR := "res://art/world3d/forest/"
const FOREST_KINDS := ["spruce_a", "spruce_b", "spruce_c", "pine_a", "pine_b"]
const FOREST_MODELS := ["tree_log", "tree_spruce_a", "tree_spruce_b", "tree_spruce_c", "tree_pine_a", "tree_pine_b", "tree_pine_c",
		"tree_spruce_young_a", "tree_spruce_young_b", "tree_spruce_young_c"]
## Podrost (od 1.7.545): młode świerki 3,5–8,5 m (skan `fir_sapling_medium`) pod koronami sosen w bliskim i środkowym pasie — stożki
## rozbijają jednolity dach koron; na polanach i w rzadkim lesie gęściej (odnowienie w lukach). Liczba na 2 kolumny: [bliski, środkowy].
const YOUNG_PER := [0.3, 1.7]
const YOUNG_H := Vector2(3.5, 8.5)
const FOREST_CHUNK := 96.0                 ## m: las dzielony na odcinki wzdłuż mapy — silnik pomija odcinki poza kadrem (wcześniej jedna siatka na całą mapę).
## Pomiar 2026-10-19 (RTX 3080, 1920×1080): czas GPU bez mierzalnej różnicy między 1 odcinkiem, 96 i 48 m (las to ok. 25 tys. prymitywów, koszt robią
## karty z alfą), a 48 m dokładało ok. 25 wywołań rysowania więcej niż 96 m.

## Profil terenu lasu: wysokość dna lasu za bryłą gruntu, wspólna dla dna (`build_forest_floor`), drzew (`build_forest`) i wstęg mgły przy ziemi
## (`build_ground_fog`). Grunt kolumny to pierwsza od góry warstwa lita, która jest prawdziwym gruntem: pomija cienkie warstwy z pustką pod spodem
## (do FOREST_THIN kafli: dachy, stropy, kładki `C`/`M`, platforma strażnicy) i nawisy z otwartym powietrzem (`.`) pod spodem; szyby i doły
## (grunt głęboko pod powierzchnią albo brak gruntu) wycina mediana z FOREST_MEDIAN kolumn w każdą stronę. Potem filtr Gaussa tym mocniejszy,
## im dalej w głąb (węzły FOREST_KNOTS): tuż za bryłą profil trzyma się jej wierzchu, a daleki las stoi prawie poziomo.
const FOREST_THIN := 2
const FOREST_MEDIAN := 16
const FOREST_KNOTS := [Level3D.DEPTH_BACK, 3.6, 5.5, 8.0, 12.0, 17.0, 24.0, 34.0, 46.0, 65.0]      ## m w głąb od płaszczyzny gry
static var _ft_cache := {}

## {"mask": PackedByteArray (1 = nad kolumną jest niebo, tu rośnie las i leży mgła), "y": [PackedFloat32Array…] (y gruntu w m na kolumnę, po jednej
## tablicy na węzeł głębi)} albo {} gdy mapa nie ma otwartego gruntu (boss, kryjówka).
static func forest_terrain(rows: Array) -> Dictionary:
	var key := rows.hash()
	if _ft_cache.has(key):
		return _ft_cache[key]
	if _ft_cache.size() > 4:
		_ft_cache.clear()
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var mask := PackedByteArray()
	mask.resize(cols)
	var surf := PackedFloat32Array()                      # wiersz gruntu kolumny albo -1
	surf.resize(cols)
	for c in cols:
		var r := 0
		while r < nrows and not Level3D.is_solid_ch(Level3D._ch(rows, c, r)):
			r += 1
		mask[c] = 1 if r >= 6 else 0                       # lita od góry (brzeg mapy, wnętrze skały): bez lasu
		surf[c] = -1.0
		if r < 6:
			continue
		while r < nrows:
			var e := r
			while e < nrows and Level3D.is_solid_ch(Level3D._ch(rows, c, e)):
				e += 1
			if e >= nrows or (e - r > FOREST_THIN and not _sky_open_below(rows, c, e)):
				surf[c] = float(r)
				break
			r = e                                          # cienka warstwa albo nawis: szukaj gruntu niżej
			while r < nrows and not Level3D.is_solid_ch(Level3D._ch(rows, c, r)):
				r += 1
	var base := PackedFloat32Array()
	base.resize(cols)
	var known: Array[int] = []
	for c in cols:
		var win := PackedFloat32Array()
		for k in range(maxi(0, c - FOREST_MEDIAN), mini(cols, c + FOREST_MEDIAN + 1)):
			if surf[k] >= 0.0:
				win.append(surf[k])
		if win.is_empty():
			continue
		win.sort()
		base[c] = -win[win.size() >> 1] * Level3D.T
		known.append(c)
	if known.is_empty():
		_ft_cache[key] = {}
		return {}
	for c in cols:                                         # kolumny bez gruntu w całym oknie: liniowo między sąsiadami, na brzegach najbliższa wartość
		var i := known.bsearch(c)
		if i < known.size() and known[i] == c:
			continue
		if i == 0 or i >= known.size():
			base[c] = base[known[clampi(i, 0, known.size() - 1)]]
		else:
			var a := known[i - 1]
			var b := known[i]
			base[c] = lerpf(base[a], base[b], float(c - a) / float(b - a))
	var ys: Array = []
	for d in FOREST_KNOTS:
		var sig := maxf(0.3, (float(d) - 2.0) * 0.45)      # kolumny: ok. 0,3 tuż za bryłą, 3 w 9 m, 10 w 24 m, 28 w 65 m
		var rad := int(ceil(sig * 3.0))
		var wts := PackedFloat32Array()
		var wsum := 0.0
		for k in range(-rad, rad + 1):
			var w := exp(-0.5 * pow(float(k) / sig, 2.0))
			wts.append(w)
			wsum += w
		var out := PackedFloat32Array()
		out.resize(cols)
		for c in cols:
			var acc := 0.0
			for k in range(-rad, rad + 1):
				acc += wts[k + rad] * base[clampi(c + k, 0, cols - 1)]
			out[c] = acc / wsum
		ys.append(out)
	var ft := {"mask": mask, "y": ys}
	_ft_cache[key] = ft
	return ft

## Drzewostan w punkcie x (m) mapy: {"s": 0..1 (szum wolnozmienny, ok. 40 m na falę), "dens": mnożnik gęstości bliskiego i środkowego pasa
## (0,12 na polanie … 1,7 w gęstwinie), "open": 0..1 (jak bardzo otwarte miejsce)}. Te same polany widać we wszystkich wywołaniach.
static func forest_stand(x: float) -> Dictionary:
	var s := Liquid3D._vn1(x / 38.0, 3.1) * 0.65 + Liquid3D._vn1(x / 13.0, 7.7) * 0.35
	var k := smoothstep(0.2, 0.82, s)
	return {"s": s, "dens": lerpf(0.12, 1.7, k), "open": 1.0 - smoothstep(0.15, 0.45, s)}

## Wiek drzewostanu w punkcie x (m): mnożnik wysokości drzew 0,8 … 1,2 (płaty młodszego i starszego lasu, inny rytm niż polany).
static func forest_age(x: float) -> float:
	return lerpf(0.8, 1.2, Liquid3D._vn1(x / 24.0, 5.3))

## Czy pod warstwą litą kolumny `c` (pierwszy wolny kafel w wierszu `e`) jest otwarte powietrze nawisu: kafel `.`, z którego wzdłuż wiersza
## (przez wolne kafle, do FOREST_MEDIAN kolumn w każdą stronę) dochodzi się do kolumny wolnej od nieba aż do tego wiersza. Zamknięta pustka
## pod grubą skałą (strefa kopania `DIG_ZONES` wycięta w widoku jako `.`, pieczara, korytarz) nie jest nawisem — tam grunt lasu zostaje na górze.
static func _sky_open_below(rows: Array, c: int, e: int) -> bool:
	if Level3D._ch(rows, c, e) != ".":
		return false
	var cols: int = (rows[0] as String).length()
	for dir in [-1, 1]:
		var k := c
		while k >= 0 and k < cols and absi(k - c) <= FOREST_MEDIAN and not Level3D.is_solid_ch(Level3D._ch(rows, k, e)):
			var open := true
			for r in e:
				if Level3D.is_solid_ch(Level3D._ch(rows, k, r)):
					open = false
					break
			if open:
				return true
			k += dir
	return false

## y dna lasu (m) w punkcie x (m) i głębokości `d` (m w głąb, dodatnia): interpolacja między kolumnami i węzłami głębi profilu `forest_terrain`,
## z pagórkiem za schodkami (`hill_h`; `hill` false — sama siatka dna lasu, pagórek ma własną siatkę).
static func forest_ground_y(ft: Dictionary, x: float, d: float, hill := true) -> float:
	var hh := hill_h(x, d - Level3D.DEPTH_BACK, false) if hill and d >= Level3D.DEPTH_BACK - 0.05 else 0.0
	var ys: Array = ft["y"]
	var a: PackedFloat32Array = ys[0]
	var u := clampf(x / Level3D.T - 0.5, 0.0, float(a.size() - 1))
	var c0 := int(u)
	var c1 := mini(c0 + 1, a.size() - 1)
	var fu := u - float(c0)
	var dd := clampf(d, float(FOREST_KNOTS[0]), float(FOREST_KNOTS[FOREST_KNOTS.size() - 1]))
	var k := 0
	while k < FOREST_KNOTS.size() - 2 and dd > float(FOREST_KNOTS[k + 1]):
		k += 1
	var fk := (dd - float(FOREST_KNOTS[k])) / (float(FOREST_KNOTS[k + 1]) - float(FOREST_KNOTS[k]))
	a = ys[k]
	var b: PackedFloat32Array = ys[k + 1]
	return lerpf(lerpf(a[c0], a[c1], fu), lerpf(b[c0], b[c1], fu), fk) + hh

## Dno lasu za bryłą gruntu: siatka terenu od tyłu bryły (z = −DEPTH_BACK) do ostatniego węzła FOREST_KNOTS w głąb, po profilu `forest_terrain`.
## Materiał gruntu (`terrain`, ta sama projekcja triplanarna w świecie co wierzch bryły — tekstura przechodzi bez szwu) ciemnieje w głąb kolorem
## wierzchołków. Przy bryle leży tuż pod jej wierzchem. Wychodzi FOREST_FLOOR_MARGIN poza brzegi mapy:
## w perspektywie daleki pas widać szerzej niż plan gry.
const FOREST_FLOOR_MARGIN := 30.0
## Pas mgły nad ostatnim rzędem dna lasu: wysokość [m] i krycie od dna ku górze. Dno bierze mgłę głębi, a niebo przy horyzoncie celowo nie (czarne
## tło za postaciami), więc bez pasa dno kończyło się jaśniejszą, poziomą kreską. Pas ma materiał dna i stoi tak samo daleko, więc jego dół
## zlewa się z dnem w każdej pogodzie.
const FOREST_EDGE_M := 7.0
const FOREST_EDGE_A := [1.0, 0.9, 0.65, 0.35, 0.1, 0.0]
## Przy niecce brodu z bokami: przedni rząd dna lasu pod wstęgą koryta schodzi 6 cm niżej (pod taflę brodu, LIQUID_SINK). Do 1.7.632 leżał
## 3 cm pod gruntem, czyli 1 cm nad taflą — jego krawędź rysowała się na tyle bryły przerywaną kreską między taflą a wstęgą. Tylko węzły,
## których sąsiedzi (co T) też leżą pod wstęgą — obniżenie nie wychodzi spod niej.
static func _floor_dip(x: float) -> float:
	if not Liquid3D.pool_sides_on():
		return 0.0
	for st: Dictionary in Liquid3D.streams:
		if absf(x - Liquid3D.stream_x(st, Level3D.DEPTH_BACK)) < Liquid3D.stream_hw(st, Level3D.DEPTH_BACK) + Liquid3D.STREAM_BANK_M - Level3D.T:
			return 0.06
	return 0.0
## Skała z modeli (`skin_cells`) ma szczeliny głębsze niż płyty ściany tła, a dno lasu za szybem opada do jego podłogi: w hali 1.2 jego skarpy
## prześwitywały przez nią ukośnymi smugami. Najniższe dno [m] w punkcie x w pierwszych SKIN_FLOOR_D metrach za ścianą: pół kafla nad skałą,
## a za szybem pod gołym niebem, gdzie skała kończy się na linii gruntu, równo z tą linią. `tops` — kolumna → ta wysokość [m] (`_skin_tops`).
const SKIN_FLOOR_D := 4.6
static func _skin_floor(tops: Dictionary, x: float) -> float:
	var y := -INF
	for c in range(floori(x / Level3D.T) - 1, floori(x / Level3D.T) + 2):
		if tops.has(c):
			y = maxf(y, float(tops[c]))
	return y

static func _skin_tops(rows: Array) -> Dictionary:
	var tops := {}                                        # kolumna → najwyższy wiersz skały z modeli
	for k: Vector2i in Level3D.skin_cells:
		tops[k.x] = mini(int(tops.get(k.x, k.y)), k.y)
	for c: int in tops:
		var r := int(tops[c])
		var sky := not Level3D.is_solid_ch(Level3D._ch(rows, c, r - 1)) and not Shell3D.back_wall_at(rows, c, r - 1)
		tops[c] = -float(r) * Level3D.T + (-0.03 if sky else 0.5 * Level3D.T)
	return tops

static func build_forest_floor(parent: Node3D, rows: Array) -> void:
	var tops := _skin_tops(rows)
	var ft := forest_terrain(rows)
	if ft.is_empty() or "--noforestfloor" in OS.get_cmdline_user_args():      # dev: bez dna lasu (porównanie)
		return
	var cols := (ft["y"][0] as PackedFloat32Array).size()
	var depths := PackedFloat32Array()                    # węzły profilu i punkty w pół drogi między nimi
	for i in FOREST_KNOTS.size():
		depths.append(float(FOREST_KNOTS[i]))
		if i + 1 < FOREST_KNOTS.size():
			depths.append((float(FOREST_KNOTS[i]) + float(FOREST_KNOTS[i + 1])) * 0.5)
	var nz := depths.size()
	var nx := int(ceil((float(cols) * Level3D.T + 2.0 * FOREST_FLOOR_MARGIN) / Level3D.T)) + 1
	var x0 := -FOREST_FLOOR_MARGIN
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			hs[j * nx + i] = forest_ground_y(ft, x0 + float(i) * Level3D.T, depths[j], false) - (0.03 if j == 0 else 0.0) - (_floor_dip(x0 + float(i) * Level3D.T) if j == 0 else 0.0)
			if depths[j] < SKIN_FLOOR_D and not tops.is_empty():
				hs[j * nx + i] = maxf(hs[j * nx + i], _skin_floor(tops, x0 + float(i) * Level3D.T))
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var cols_c := PackedColorArray()
	var idx := PackedInt32Array()
	for j in nz:
		var jm := maxi(j - 1, 0)
		var jp := mini(j + 1, nz - 1)
		var shade := lerpf(1.0, 0.3, smoothstep(Level3D.DEPTH_BACK, 40.0, depths[j]))
		for i in nx:
			var im := maxi(i - 1, 0)
			var ip := mini(i + 1, nx - 1)
			var dydx := (hs[j * nx + ip] - hs[j * nx + im]) / (float(ip - im) * Level3D.T)
			var dydz := (hs[jp * nx + i] - hs[jm * nx + i]) / (depths[jm] - depths[jp])       # z = −głębokość
			verts.append(Vector3(x0 + float(i) * Level3D.T, hs[j * nx + i], -depths[j]))
			nrms.append(Vector3(-dydx, 1.0, -dydz).normalized())
			cols_c.append(Color(shade, shade, shade))
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i                                # a, b: bliższy brzeg; c, d: dalszy (zgodnie z ruchem wskazówek zegara patrząc z góry)
			var b := a + 1
			var c := a + nx
			var d := c + 1
			idx.append_array(PackedInt32Array([a, c, b, c, d, b]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols_c
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := Level3D.make_pbr("terrain", 0.30, Color(0.20, 0.17, 0.14), 0.97, 1.0, 1.0, false, "organic").duplicate() as StandardMaterial3D
	mat.vertex_color_use_as_albedo = true
	var mi := MeshInstance3D.new()
	mi.name = "ForestFloor"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = 1 | Level3D.LAYER_FAR                                  # w błysku burzy dno rozbłyskuje razem z lasem (`StormFlash`), plan gry nie
	parent.add_child(mi)
	var em := mat.duplicate() as StandardMaterial3D
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var edge := MeshInstance3D.new()
	edge.name = "ForestEdge"
	edge.mesh = _forest_edge_mesh(x0, hs.slice((nz - 1) * nx), depths[nz - 1], (cols_c[(nz - 1) * nx] as Color).r)
	edge.material_override = em
	edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	edge.layers = mi.layers
	parent.add_child(edge)
	set_hills(rows)
	for i in hills.size():
		var hm: ArrayMesh = await hill_mesh(hills[i], func(x: float, d: float) -> float: return forest_ground_y(ft, x, d + Level3D.DEPTH_BACK))
		if hm == null:
			continue
		var hmi := MeshInstance3D.new()
		hmi.name = "ForestHill_%d" % i
		hmi.mesh = hm
		hmi.material_override = mat
		hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hmi.layers = 1 | Level3D.LAYER_FAR
		parent.add_child(hmi)

## Siatka pasa mgły na skraju dna lasu (`FOREST_EDGE_M`): pionowa wstęga nad wierzchołkami ostatniego rzędu `ys` (co T od `x0`) na głębokości
## `depth`, z normalną dna (to samo światło co dno) i jego przyciemnieniem `shade`.
static func _forest_edge_mesh(x0: float, ys: PackedFloat32Array, depth: float, shade: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var nrms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var nk := FOREST_EDGE_A.size()
	for i in ys.size():
		for k in nk:
			verts.append(Vector3(x0 + float(i) * Level3D.T, ys[i] + FOREST_EDGE_M * float(k) / float(nk - 1), -depth))
			nrms.append(Vector3.UP)
			cols.append(Color(shade, shade, shade, float(FOREST_EDGE_A[k])))
			if i > 0 and k > 0:
				var d := i * nk + k                              # a, b: dolny lewy i prawy; c, d: górne (od kamery zgodnie z ruchem wskazówek zegara)
				var c := d - nk
				var b := d - 1
				var a := c - 1
				idx.append_array(PackedInt32Array([a, c, d, a, d, b]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = nrms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

## Pagórki ze schodków (przegląd spójności 2026-11-19, pkt 2: „schodki z kafli terenu obok skanów drzew”): piramidki stopni na powierzchni
## (1.1 kol. 85–96 i 125–136, 1.2 kol. 20–27) stały na płaskim dnie lasu i płaskiej płycie pierwszego planu jak wytłoczone pudełka —
## dno lasu wygładza wierzch medianą z FOREST_MEDIAN kolumn, a płyta leży na wysokości podstawy. Teraz przed bryłą i za nią rośnie
## pagórek: przy bryle sięga wierzchu każdego stopnia (przody i tyły stopni znikają w zboczu), dalej wygładza się i opada — stopnie
## czytają się jak tarasy wcięte w zbocze. Schodki: kolumny, w których lity `#` od wierzchu sięga podstawy (mediana wierzchu z okna
## FOREST_MEDIAN), bez budynków, wież, nawisów i jaskiń. Rozgrywka bez zmian (płaszczyzna gry nietknięta).
const HILL_PAD := 4                        ## kolumn poza schodkami, na które sięga zbocze
const HILL_ROWS := [0.0, 0.12, 0.3, 0.55, 0.85, 1.2, 1.6, 2.1, 2.7, 3.4, 4.2, 5.1, 6.1, 7.2, 8.4, 9.7]   ## m od bryły: rzędy siatki zbocza
static var hills: Array = []               ## [{c0, c1, h: PackedFloat32Array — m nad podstawą w kolumnach c0 − HILL_PAD … c1 + HILL_PAD}]
static var _hills_key := 0

static func set_hills(rows: Array) -> void:
	var key := rows.hash()
	if key == _hills_key and not rows.is_empty():
		return
	_hills_key = key
	hills = []
	if rows.is_empty() or "--nohills" in OS.get_cmdline_user_args():      # dev: schodki bez pagórka (A/B)
		return
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length()
	var tops := PackedInt32Array()
	tops.resize(cols)
	for c in cols:
		var r := 0
		while r < nrows and not Level3D.is_solid_ch(Level3D._ch(rows, c, r)):
			r += 1
		tops[c] = r
	var hc := PackedFloat32Array()
	hc.resize(cols)
	for c in cols:
		if tops[c] < 6 or tops[c] >= nrows:
			continue                                       # lita od góry (brzeg mapy) albo bez gruntu
		var win: Array = []
		for k in range(maxi(0, c - FOREST_MEDIAN), mini(cols, c + FOREST_MEDIAN + 1)):
			if tops[k] < nrows:
				win.append(tops[k])
		win.sort()
		var rb: int = win[win.size() >> 1]
		if tops[c] >= rb:
			continue
		var ok := true
		for r in range(tops[c], rb + 1):
			if Level3D._ch(rows, c, r) != "#":
				ok = false
				break
		if ok:
			hc[c] = float(rb - tops[c]) * Level3D.T
	var c := 0
	while c < cols:
		if hc[c] <= 0.0:
			c += 1
			continue
		var c1 := c
		while c1 + 1 < cols and hc[c1 + 1] > 0.0:
			c1 += 1
		if c - HILL_PAD < 0 or c1 + HILL_PAD >= cols:
			c = c1 + 1                                     # przy krawędzi mapy (1.1 kol. 258–261: próg pod ścianą krawędzi) zbocze wyszłoby za mapę
			continue
		var h := PackedFloat32Array()
		for k in range(c - HILL_PAD, c1 + HILL_PAD + 1):
			h.append(hc[k] if k >= c and k <= c1 else 0.0)
		var ero := PackedFloat32Array()                # erozja ±1 kolumna: przednie zbocze nie wyżej niż niższy sąsiad stopnia
		for i in h.size():
			ero.append(minf(h[i], minf(h[i - 1] if i > 0 else 0.0, h[i + 1] if i + 1 < h.size() else 0.0)))
		hills.append({"c0": c, "c1": c1, "h": h, "e": ero})
		c = c1 + 1

## Wysokość zbocza (m nad podłożem) w x (m) i odległości `d` (m) od przodu (`front`) albo tyłu bryły; opada do zera na 1,5 m + 1 m
## na metr wysokości. Za bryłą przy niej profil stopni (σ 0,02 kolumny — pionowo między kolumnami; zbocze wychodzi zza wierzchów),
## dalej wygładzony (σ rośnie z `d`). Przed bryłą całe zbocze gładkie w x (σ ≥ 0,5 kolumny) i najwyżej gładki profil po erozji ±1
## kolumna + 0,12 m na metr: przody stopni chowa od dołu, bez pionowych ścianek między kolumnami (zrzut 2026-11-20: „żebra”);
## przy bryle nie wyżej niż wierzch własnego stopnia (stopy na stopniu widać, podłoże pod linią podłogi jak w `_check_map_ground`).
static func hill_h(x: float, d: float, front: bool) -> float:
	return hill_at(hills, x, d, front)

## `hill_h` dla podanych pagórków (`front_calc.gd` liczy w wątku na własnej kopii). `memo`: słownik na wygładzenia, które nie zależą
## od `d` — siatka zbocza pyta o to samo x w każdym rzędzie; null — bez pamięci.
static func hill_at(list: Array, x: float, d: float, front: bool, memo: Variant = null) -> float:
	if list.is_empty() or d < -0.05:
		return 0.0
	d = maxf(d, 0.0)
	var cx := x / Level3D.T
	for hl: Dictionary in list:
		var h: PackedFloat32Array = hl["h"]
		var k0 := int(hl["c0"]) - HILL_PAD
		if cx < float(k0) or cx > float(k0 + h.size()):
			continue
		var side := PackedFloat64Array()                       # [zasięg zbocza, najwyższe zbocze przy bryle (przód)]
		if memo != null and memo.has(x):
			side = memo[x]
		else:
			side.append(1.5 + _hill_smooth(h, k0, cx, 1.0))
			side.append(minf(_hill_smooth(hl["e"], k0, cx, 0.4), _hill_smooth(h, k0, cx, 0.02)) if front else 0.0)
			if memo != null:
				memo[x] = side
		if d >= side[0]:
			return 0.0
		var m := _hill_smooth(h, k0, cx, (0.5 if front else 0.02) + 0.35 * d) * (1.0 - smoothstep(0.0, side[0], d))
		if front:
			m = minf(m, side[1] + 0.12 * d)
		return maxf(m, 0.0)
	return 0.0

static func _hill_smooth(h: PackedFloat32Array, k0: int, cx: float, sig: float) -> float:
	var rad := int(ceil(sig * 3.0)) + 1
	var ci := floori(cx)
	var e0 := 0.5 * pow((cx - (float(ci) + 0.5)) / sig, 2.0)       # waga najbliższego środka = 1 (przy σ 0,02 reszta znika, suma się nie zeruje)
	var acc := 0.0
	var ws := 0.0
	for k in range(ci - rad, ci + rad + 1):
		var i := k - k0
		var w := exp(e0 - 0.5 * pow((cx - (float(k) + 0.5)) / sig, 2.0))
		acc += w * (h[i] if i >= 0 and i < h.size() else 0.0)
		ws += w
	return acc / ws

## Siatka zbocza pagórka `hl` w lesie za bryłą, rząd po rzędzie z oddechem między nimi (przed bryłą: `front_calc.gd`, w wątku).
## `gy(x, d)`: y dna lasu z pagórkiem. Null, gdy pagórka tu nie ma.
static func hill_mesh(hl: Dictionary, gy: Callable) -> ArrayMesh:
	var m := hill_begin(hl, false)
	var hh := func(x: float, d: float) -> float: return hill_h(x, d, false)
	for j in (m["ds"] as PackedFloat32Array).size():
		await LoadSlice.breath()
		if not hill_row(m, j, gy, hh):
			return null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, hill_end(m))
	return mesh

## Początek siatki zbocza: rzędy HILL_ROWS od bryły (przed nią ku kamerze, za nią w głąb), w kolumnie 6 punktów — skrajne 1 cm od granicy
## kolumn, więc przy bryle stopień jest pionowy. Dalej `hill_row` dla każdego rzędu „ds” i `hill_end`.
static func hill_begin(hl: Dictionary, front: bool) -> Dictionary:
	var h: PackedFloat32Array = hl["h"]
	var k0 := int(hl["c0"]) - HILL_PAD
	var xs := PackedFloat32Array()
	for k in h.size():
		for f: float in [0.008, 0.2, 0.4, 0.6, 0.8, 0.992]:
			xs.append((float(k0 + k) + f) * Level3D.T)
	var hmax := 0.0
	for v in h:
		hmax = maxf(hmax, v)
	var ds := PackedFloat32Array()
	for d: float in HILL_ROWS:
		ds.append(d)
		if d > 1.5 + hmax + 0.3:
			break
	return {"xs": xs, "ds": ds, "front": front, "v": PackedVector3Array(), "n": PackedVector3Array()}

## Rząd `j` siatki `m`: `gy(x, d)` — y gruntu z pagórkiem (płyta albo dno lasu), `hh(x, d)` — samo zbocze; jego brzeg schodzi 3 cm pod grunt
## (bez migotania z płytą i dnem lasu). false: nie ma tu gruntu, więc i siatki.
static func hill_row(m: Dictionary, j: int, gy: Callable, hh: Callable) -> bool:
	var xs: PackedFloat32Array = m["xs"]
	var d: float = (m["ds"] as PackedFloat32Array)[j]
	var sgn := 1.0 if bool(m["front"]) else -1.0
	var z := (Level3D.DEPTH_FRONT - 0.04 if bool(m["front"]) else -Level3D.DEPTH_BACK) + sgn * d
	var e := 0.2
	var dm := maxf(d - e, 0.0)
	var v: PackedVector3Array = m["v"]
	var n: PackedVector3Array = m["n"]
	for x in xs:
		var y: float = gy.call(x, d)
		if y == -INF:
			return false
		v.append(Vector3(x, y - 0.03 * (1.0 - smoothstep(0.0, 0.08, hh.call(x, d))), z))
		var dydx: float = (float(gy.call(x + e, d)) - float(gy.call(x - e, d))) / (2.0 * e)
		var dydd: float = (float(gy.call(x, d + e)) - float(gy.call(x, dm))) / (d + e - dm)
		n.append(Vector3(-dydx, 1.0, -dydd * sgn).normalized())
	m["v"] = v
	m["n"] = n
	return true

## Tablice gotowej siatki zbocza.
static func hill_end(m: Dictionary) -> Array:
	var nx := (m["xs"] as PackedFloat32Array).size()
	var cols_c := PackedColorArray()
	cols_c.resize((m["v"] as PackedVector3Array).size())
	cols_c.fill(Color(1.0, 1.0, 1.0))
	var idx := PackedInt32Array()
	for j in (m["ds"] as PackedFloat32Array).size() - 1:
		for i in nx - 1:
			var a := j * nx + i                                      # a, b: przy bryle; c, d: dalej od niej
			var b := a + 1
			var c := a + nx
			var dd := c + 1
			if bool(m["front"]):
				idx.append_array(PackedInt32Array([a, b, c, b, dd, c]))
			else:
				idx.append_array(PackedInt32Array([a, c, b, c, dd, b]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = m["v"]
	arr[Mesh.ARRAY_NORMAL] = m["n"]
	arr[Mesh.ARRAY_COLOR] = cols_c
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

static func build_forest(parent: Node3D, rows: Array) -> void:
	var ft := forest_terrain(rows)
	if ft.is_empty():
		return
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x1ACE
	var xf := {}
	for k in FOREST_KINDS:
		xf[k] = []
	# modele 3D w bliskim i środkowym pasie: sosny i świerki ze skanów Poly Haven `pine_tree_01` / `fir_tree_01` (lekkie wersje z
	# `tools/pine_cards.py --lite`: pień i konary skanu, igliwie na kartach) i powalone kłody; daleki pas zostaje płaskimi kartami (ginie we mgle). Bór: sosna przeważa,
	# świerk jest drugim piętrem. Każde drzewo ma lekko inny odcień (kolor egzemplarza `MultiMesh`).
	# Bez martwych pni i brzóz (1.7.545): gołe, jasne pnie między koronami (srebrzyste drewno, biała kora brzozy z liśćmi niewidocznymi nocą)
	# czytały się w grze jak „badyle”.
	var trees := {}                                       # model → [[Transform3D, Color], …]
	for tk in FOREST_MODELS:                              # po kolei: na nowym komputerze `load()` czeka na shader każdego materiału z pliku
		trees[tk] = []
		Level3D.model_mesh(tk)
		await LoadSlice.breath()
	var have_spruce := not Level3D.model_mesh("tree_spruce_a").is_empty() and not Level3D.model_mesh("tree_spruce_b").is_empty() and not Level3D.model_mesh("tree_spruce_c").is_empty()
	var have_pine := not Level3D.model_mesh("tree_pine_a").is_empty() and not Level3D.model_mesh("tree_pine_b").is_empty() and not Level3D.model_mesh("tree_pine_c").is_empty()
	var have_young := not Level3D.model_mesh("tree_spruce_young_a").is_empty() and not Level3D.model_mesh("tree_spruce_young_b").is_empty() 			and not Level3D.model_mesh("tree_spruce_young_c").is_empty()
	var yrng := RandomNumberGenerator.new()               # osobne losowanie: podrost nie przesuwa reszty lasu
	yrng.seed = 0x5A9
	set_hills(rows)
	var first := parent.get_child_count()
	_wind_cards.clear()
	var mask: PackedByteArray = ft["mask"]
	for c in range(0, cols, 2):
		if mask[c] == 0:
			continue
		var r0 := 0
		while r0 < nrows and not Level3D.is_solid_ch(Level3D._ch(rows, c, r0)):
			r0 += 1
		# trzy pasy głębi: bliski (pojedyncze wysokie drzewa), środkowy, daleki (gęsta ściana lasu); stoją na dnie lasu (`forest_ground_y`)
		if rng.randf() < 0.07 and r0 < nrows and Level3D._ch(rows, c, r0) == "#" and not Level3D.model_mesh("tree_log").is_empty():       # powalony pień na ściółce, w głębi bryły gruntu
			var ll := rng.randf_range(2.2, 3.6)
			var lb := Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)).scaled(Vector3(ll / 100.0, ll / 100.0, ll / 100.0))
			(trees["tree_log"] as Array).append([Transform3D(lb, Vector3((float(c) + rng.randf()) * Level3D.T, -float(r0) * Level3D.T - 0.06, rng.randf_range(-Level3D.DEPTH_BACK + 0.5, -1.2))), Color.WHITE])
		var bands := [[Level3D.DEPTH_BACK + 1.2, 9.0, 0.28, 13.0, 21.0], [9.0, 24.0, 1.4, 11.0, 19.0], [24.0, 60.0, 2.6, 12.0, 24.0]]
		# drzewostan zmienia się wzdłuż mapy (`forest_stand`): polany i rzadkie miejsca, gęste kępy, starsze i młodsze płaty —
		# linia czubków dostaje rytm zamiast równego grzebienia; daleki pas zostaje ścianą lasu, tylko trochę rzednie
		var stand := forest_stand(float(c + 1) * Level3D.T)
		var dens: float = stand["dens"]
		for bi in bands.size():
			var band: Array = bands[bi]
			var per := float(band[2]) * (dens if bi < 2 else lerpf(0.6, 1.3, float(stand["s"])))
			var n := int(per) + (1 if rng.randf() < fmod(per, 1.0) else 0)
			for i in n:
				var z := -rng.randf_range(float(band[0]), float(band[1]))
				var x := (float(c) + rng.randf() * 2.0) * Level3D.T + rng.randf_range(-1.5, 1.5)
				var h := rng.randf_range(float(band[3]), float(band[4])) * forest_age(x)
				if bi > 0 and rng.randf() < 0.045:                       # pojedyncze stare drzewa wystają ponad las
					h *= rng.randf_range(1.25, 1.45)
				x = Liquid3D.out_of_stream(x, -z, 1.4)                          # koryto strumienia (`build_streams`): drzewo staje na brzegu, nie w nurcie
				var y := forest_ground_y(ft, x, -z)
				var q := rng.randf()
				var pine_q := 0.6 + 0.15 * float(stand["open"])               # na polanach i w rzadkim lesie więcej sosen (światłolubne)
				var kind := "pine" if q < pine_q else "spruce"
				if kind == "pine":
					h *= 1.12                                          # sosny wyższe, z koroną w górnej części
				var v := rng.randf_range(0.82, 1.12)
				var tint := Color(v * rng.randf_range(0.94, 1.06), v, v * rng.randf_range(0.92, 1.05))
				var w := h * 0.5 * rng.randf_range(0.85, 1.15)
				var model := ""
				if bi < 2:
					if kind == "spruce" and have_spruce:
						model = "tree_spruce_" + "abc"[rng.randi() % 3]
					elif kind == "pine" and have_pine:
						model = "tree_pine_" + "abc"[rng.randi() % 3]
				if model != "":
					var sw := h / 100.0 * rng.randf_range(0.9, 1.15)
					var sb := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sw, h / 100.0, sw))
					(trees[model] as Array).append([Transform3D(sb, Vector3(x, y - 0.3, z)), tint])
					continue
				var card_kind: String = kind
				if kind == "spruce":
					card_kind = "spruce_" + "abc"[rng.randi() % 3]
				elif kind == "pine":
					card_kind = "pine_" + "ab"[rng.randi() % 2]
				var b := Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)).scaled(Vector3(w, h, w))
				(xf[card_kind] as Array).append([Transform3D(b, Vector3(x, y - 0.3, z)), tint])
			if have_young and bi < 2:
				var yper := float(YOUNG_PER[bi]) * dens * lerpf(0.7, 1.6, float(stand["open"]))
				var yn := int(yper) + (1 if yrng.randf() < fmod(yper, 1.0) else 0)
				for i in yn:
					var yz := -yrng.randf_range(float(band[0]), float(band[1]))
					var yx := Liquid3D.out_of_stream((float(c) + yrng.randf() * 2.0) * Level3D.T + yrng.randf_range(-1.5, 1.5), -yz, 1.0)
					var yh := yrng.randf_range(YOUNG_H.x, YOUNG_H.y)
					var yv := yrng.randf_range(0.8, 1.05)
					var ysw := yh / 100.0 * yrng.randf_range(0.9, 1.15)
					var yb := Basis(Vector3.UP, yrng.randf_range(0.0, TAU)).scaled(Vector3(ysw, yh / 100.0, ysw))
					(trees["tree_spruce_young_" + "abc"[yrng.randi() % 3]] as Array).append(
							[Transform3D(yb, Vector3(yx, forest_ground_y(ft, yx, -yz) - 0.15, yz)), Color(yv * 0.97, yv, yv * 0.98)])
	if not Shell3D.buildings.is_empty():                         # korona nie wchodzi w budynek: drzewo odsuwa się w głąb; po losowaniu — reszta lasu bez zmian
		for tk: String in trees:
			var rk := crown_radius(tk)
			if rk <= 0.0:
				continue
			for e: Array in trees[tk]:
				var t: Transform3D = e[0]
				var o := t.origin
				var nz := clear_of_buildings(o.x, o.y, o.z, rk * t.basis.x.length())
				if nz < o.z:
					var nx := Liquid3D.out_of_stream(o.x, -nz, 1.4)
					t.origin = Vector3(nx, o.y + forest_ground_y(ft, nx, -nz) - forest_ground_y(ft, o.x, -o.z), nz)
					e[0] = t
	if not Wetland3D.bogs.is_empty():                              # bagno przy korycie (`bog_k`): bez drzew w błocie; filtr po losowaniu jak wnęki
		for lists in [trees, xf]:
			for k in lists:
				(lists as Dictionary)[k] = ((lists as Dictionary)[k] as Array).filter(func(e: Array) -> bool:
					var o := (e[0] as Transform3D).origin
					return Wetland3D.bog_k(o.x, o.z) < 0.25)
	if not Shell3D.niche_holes.is_empty():                       # korytarze wnęk (`niches3d.gd`): bez drzew w środku; filtr po losowaniu — reszta lasu bez zmian
		for lists in [trees, xf]:
			for k in lists:
				(lists as Dictionary)[k] = ((lists as Dictionary)[k] as Array).filter(func(e: Array) -> bool:
					var o := (e[0] as Transform3D).origin
					return not in_niche_hole(o.x, o.z))
	if forest_probe:
		forest_origins.clear()
		forest_crowns.clear()
		for lists in [trees, xf]:
			for k in lists:
				var rk := crown_radius(String(k)) if is_same(lists, trees) else 0.5
				for e in (lists as Dictionary)[k]:
					forest_origins.append((e[0] as Transform3D).origin)
					forest_crowns.append(rk * (e[0] as Transform3D).basis.x.length())
	for tk in trees:
		var mdl := Level3D.model_mesh(tk)
		if not mdl.is_empty():
			_forest_chunks(parent, mdl[0], null, trees[tk], tk == "tree_log", mdl[1])
	# siatka: dwie skrzyżowane karty 1×1 m (podstawa w y = 0), normalne w górę i ku kamerze — karta nie gaśnie przy bocznym świetle
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var nrm := PackedVector3Array()
	var idx := PackedInt32Array()
	for a in [0.0, PI * 0.5]:
		var dx := Vector3(cos(a), 0.0, sin(a)) * 0.5
		var base := v.size()
		v.append_array(PackedVector3Array([-dx, dx, dx + Vector3.UP, -dx + Vector3.UP]))
		uv.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		for q in 4:
			nrm.append(Vector3(0.0, 0.55, 0.83))
		idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_INDEX] = idx
	var card := ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	for k in FOREST_KINDS:
		if (xf[k] as Array).is_empty() or not ResourceLoader.exists(FOREST_DIR + k + ".png"):
			continue
		var m := _wind_mat(load(FOREST_DIR + k + ".png"), Color.WHITE, 1.0, 0.0, 0.5)       # karta kołysze się w całości
		_wind_cards.append(m)
		_forest_chunks(parent, card, m, xf[k], false)
	for i in range(first, parent.get_child_count()):          # las na własnej warstwie: oświetla go `MoonRim`, plan gry nie
		var vi := parent.get_child(i) as VisualInstance3D
		if vi != null:
			vi.layers = 1 | Level3D.LAYER_FOREST

## Kopia siatki `mesh` z odwrotną kolejnością wierzchołków w trójkątach (także w LOD-ach z importu), z tymi samymi materiałami — dla odbitych
## lustrzanie instancji `MultiMesh`. Ujemna skala odwraca kolejność, a silnik prostuje to tylko dla całego węzła, nie dla pojedynczej instancji:
## na zwykłej siatce odbity głaz rysował się na lewą stronę i zamiast lica widać było ciemne wnętrze (w 1.1 odbite są 243 z 507 modeli skałek i pomostów).
static var _flipped := {}
static func flipped_mesh(mesh: Mesh) -> Mesh:
	if _flipped.has(mesh):
		return _flipped[mesh]
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		arr[Mesh.ARRAY_INDEX] = _rewind(arr[Mesh.ARRAY_INDEX])
		var lods := {}
		var wide: bool = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 65536
		for l: Dictionary in RenderingServer.mesh_get_surface(mesh.get_rid(), s).get("lods", []):      # bez okna silnik ich nie trzyma
			var raw: PackedByteArray = l["index_data"]
			var idx := PackedInt32Array()
			if wide:
				idx = raw.to_int32_array()
			else:
				idx.resize(raw.size() / 2)
				for i in idx.size():
					idx[i] = raw.decode_u16(i * 2)
			lods[float(l["edge_length"])] = _rewind(idx)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods)
		out.surface_set_material(s, mesh.surface_get_material(s))
	_flipped[mesh] = out
	return out

## Trójkąty `idx` z odwrotną kolejnością wierzchołków.
static func _rewind(idx: PackedInt32Array) -> PackedInt32Array:
	for t in range(0, idx.size(), 3):
		var k := idx[t + 1]
		idx[t + 1] = idx[t + 2]
		idx[t + 2] = k
	return idx

## Egzemplarze lasu (`list`: [[Transform3D, Color], …]) w odcinkach FOREST_CHUNK wzdłuż osi x — każdy odcinek to osobna `MultiMesh` z własnym
## AABB, więc silnik rysuje tylko odcinki w kadrze. Kolor egzemplarza mnoży albedo (lekko różne odcienie drzew). `local`: przekształcenie siatki w scenie modelu.
static func _forest_chunks(parent: Node3D, mesh: Mesh, mat: Material, list: Array, shadows: bool, local := Transform3D.IDENTITY) -> void:
	var groups := {}
	for e in list:
		var flip := ((e[0] as Transform3D) * local).basis.determinant() < 0.0      # odbite egzemplarze mają własną siatkę (`flipped_mesh`)
		var key := Vector2i(int(floor((e[0] as Transform3D).origin.x / FOREST_CHUNK)), 1 if flip else 0)
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(e)
	for key: Vector2i in groups:
		var g: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = flipped_mesh(mesh) if key.y == 1 else mesh
		mm.instance_count = g.size()
		for i in g.size():
			mm.set_instance_transform(i, (g[i][0] as Transform3D) * local)
			mm.set_instance_color(i, g[i][1])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		if mat != null:
			mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

## Wiatr w koronach: igliwie modeli drzew (`model_mesh`, powierzchnie z alfą) i karty dalekiego lasu. Wychylenie rośnie z wysokością nad podstawą
## drzewa, a w modelach także z odległością od pnia — nasada gałęzi stoi przy nieruchomym pniu, kołyszą się końce (nic się nie odrywa); karty
## kołyszą się w całości. Każde drzewo ma własną fazę, podmuchy idą falą wzdłuż mapy. Siłę i przechył (burza) ustawia `set_wind` z pogody.
const WIND_SHADER := """
shader_type spatial;
render_mode world_vertex_coords, cull_disabled, depth_draw_opaque, alpha_to_coverage, specular_disabled;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 tint : source_color = vec4(1.0);
uniform float unit_h = 100.0;           // wysokość drzewa w jednostkach siatki (modele: 100, karty: 1)
uniform float radial = 1.0;             // 1: modele (wychylenie rośnie od pnia), 0: karty (cała karta)
uniform float scissor = 0.4;
uniform float amp = 0.5;
uniform float lean = 0.0;
void vertex() {
	vec3 base = MODEL_MATRIX[3].xyz;
	float th = max(length(MODEL_MATRIX[1].xyz) * unit_h, 0.1);
	float hg = clamp((VERTEX.y - base.y) / th, 0.0, 1.0);
	float rr = mix(1.0, clamp(length(VERTEX.xz - base.xz) / th * 5.0, 0.0, 1.0), radial);
	float ph = base.x * 0.37 + base.z * 0.21;
	float gust = 0.5 + 0.5 * sin(TIME * 0.45 - base.x * 0.031);
	float w = (sin(TIME * 1.1 + ph) * 0.7 + sin(TIME * 2.3 + ph * 1.7) * 0.3) * (0.35 + 0.65 * gust);
	float fl = sin(TIME * 4.7 + VERTEX.x * 2.1 + VERTEX.z * 1.7 + VERTEX.y * 0.9) * 0.35 * radial;
	float d = (w + fl - lean) * amp * hg * hg * rr * th * 0.02;
	VERTEX.x += d;
	VERTEX.z += d * 0.3;
	VERTEX.y -= abs(d) * 0.15 * rr;
}
void fragment() {
	vec4 c = texture(tex, UV) * tint;
	ALBEDO = c.rgb * COLOR.rgb;                            // odcień egzemplarza (`_forest_chunks`)
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = scissor;
	ALPHA_ANTIALIASING_EDGE = 0.3;                         // wygładzony brzeg (alpha-to-coverage przy MSAA)
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(tex, 0));
	ROUGHNESS = 1.0;
	BACKLIGHT = vec3(0.55, 0.62, 0.5);                     // igliwie prześwituje światłem zza drzew (`MoonRim`)
}
"""
static var _wind_sh: Shader
static var _wind_models: Array = []                ## materiały igliwia modeli (żyją w pamięci podręcznej `model_mesh`)
static var _wind_cards: Array = []                 ## materiały kart dalekiego lasu (odtwarzane z każdym `build_forest`)
static var _wind_grass: Array = []                 ## materiały runa (odtwarzane z każdym `build_undergrowth`)
static var _wind := Vector2(0.5, 0.0)              ## ostatnie (amp, lean) — nowe materiały startują z tym samym wiatrem

static func _wind_mat(tex: Texture2D, tint: Color, unit_h: float, radial: float, scissor: float) -> ShaderMaterial:
	if _wind_sh == null:
		_wind_sh = PipeWarm.shader(WIND_SHADER)
	var m := ShaderMaterial.new()
	m.shader = _wind_sh
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("unit_h", unit_h)
	m.set_shader_parameter("radial", radial)
	m.set_shader_parameter("scissor", scissor)
	m.set_shader_parameter("amp", _wind.x)
	m.set_shader_parameter("lean", _wind.y)
	return m

## Siła wiatru w koronach (`amp`: 0 cisza, ok. 0,5 lekki wiatr, 2 burza) i stały przechył w lewo (`lean`, burza) — woła `view3d._sync_weather`.
static func set_wind(amp: float, lean: float) -> void:
	if is_equal_approx(amp, _wind.x) and is_equal_approx(lean, _wind.y):
		return
	_wind = Vector2(amp, lean)
	for m in _wind_models + _wind_cards + _wind_grass:
		(m as ShaderMaterial).set_shader_parameter("amp", amp)
		(m as ShaderMaterial).set_shader_parameter("lean", lean)

## Wycinanie alfą z wygładzonym brzegiem (alpha-to-coverage przy MSAA widoków 3D): brzegi kart igliwia, pni i trawy nie migoczą
## przy przesuwanej kamerze. `backlight`: igliwie prześwituje światłem zza drzew (`MoonRim`).
static func _soft_cutout(m: BaseMaterial3D, backlight := false) -> void:
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.alpha_antialiasing_edge = 0.3
	if backlight:
		m.backlight_enabled = true
		m.backlight = Color(0.55, 0.62, 0.5)

## Runo: kępy trawy i paprocie na odsłoniętym wierzchu gruntu (`#`) — karty z teksturą (art/world3d/forest) kołysane wiatrem w shaderze.
## Gęste i wysokie w głębi bryły, niskie i rzadkie w pasie, po którym chodzą postacie (ścieżka zostaje czytelna).
const UNDERGROWTH_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_disabled, alpha_to_coverage;
uniform sampler2D tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float amp = 0.5;
uniform float lean = 0.0;
uniform sampler2D gmask : hint_default_white, filter_nearest;   // widoczność kolumny podłoża przed bryłą (`Front3D.set_camera_y`; runo na bryle: biała): < 0,5 — egzemplarz znika
uniform float gmask_t = 1.309;
float gmask_at(float x) {
	return texelFetch(gmask, ivec2(clamp(int(floor(x / gmask_t)) + 8, 0, textureSize(gmask, 0).x - 1), 0), 0).r;
}
void vertex() {
	float k = 1.0 - UV.y;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 1.1 + w.x * 0.8 + w.z * 1.9) * 0.6 + sin(TIME * 2.7 + w.x * 2.3) * 0.4;
	VERTEX.x += (sway - lean) * 0.14 * amp * k * k;
	COLOR = INSTANCE_CUSTOM;
	if (gmask_at(MODEL_MATRIX[3].x) < 0.5) { VERTEX = vec3(0.0); }
}
void fragment() {
	vec4 c = texture(tex, UV);
	// normalna w świecie (w górę, lekko ku kamerze) wspólna dla obu stron karty: do 1.7.632 ustawiana w vertex() w układzie modelu, więc
	// obracała się z egzemplarzem, a na tylnej stronie (cull_disabled) silnik odwracał ją w dół — nocą połowa runa na bryle była czarna
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.45, 0.0)).xyz);
	ALBEDO = c.rgb * mix(0.6, 1.5, 1.0 - UV.y) * (0.8 + 0.5 * COLOR.r);
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALPHA_ANTIALIASING_EDGE = 0.3;                         // wygładzony brzeg źdźbeł (alpha-to-coverage przy MSAA)
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(tex, 0));
	ROUGHNESS = 1.0;
}
"""
## Łatka zawału (COLLAPSE_LOAD_PLAN.md E2): mapa z `COLLAPSE` buduje świat raz, z wierszy sprzed zawału, a zawał przełącza tylko to, co
## zmienia. `patch_cols`: kolumna → pierwszy wiersz, w którym zawał zmienia kafel (`patch_window`). Runo i krawędź przekroju zależą tylko od
## kafla, kafli nad nim i kafla pod nim, więc kafel wyżej zostaje wspólny. `patch_mode`: 0 — zwykła budowa; 1 — cała mapa, a elementy kafli
## w oknie trafiają pod `patch_parent` (wersja „przed”, ten sam ciąg losowań co bez okna); 2 — tylko kafle w oknie, z własnym ziarnem
## (wersja „po”).
static var patch_cols := {}
static var patch_mode := 0
static var patch_parent: Node3D

## Kolumny, w których wiersze `after` różnią się od `before`, z pierwszym różnym wierszem.
static func patch_window(before: Array, after: Array) -> Dictionary:
	var out := {}
	for r in mini(before.size(), after.size()):
		var a := String(before[r])
		var b := String(after[r])
		if a == b:
			continue
		for c in mini(a.length(), b.length()):
			if a[c] != b[c] and not out.has(c):
				out[c] = r
	return out

## Kafel (c, r) w oknie zawału (`patch_cols`): zmienia się on sam, kafel pod nim albo kafel nad nim.
static func patch_hit(c: int, r: int) -> bool:
	return patch_cols.has(c) and r >= int(patch_cols[c]) - 1

## `MultiMesh` z listy przekształceń (i danych egzemplarza) jednym `buffer`: szybciej niż egzemplarz po egzemplarzu, a tryb headless
## (testy) pamięta tylko `buffer` — bez niego test nie widzi rozmieszczenia.
static func fill_multimesh(mm: MultiMesh, xfs: Array, custom: Array = []) -> void:
	mm.instance_count = xfs.size()
	if not xfs.is_empty():
		mm.buffer = multimesh_buffer(xfs, custom, mm.use_colors, mm.use_custom_data)

## Bufor `MultiMesh`: 3 wiersze macierzy egzemplarza, potem kolor (`cl`, biały) i dane (`cd`).
static func multimesh_buffer(xfs: Array, custom: Array = [], cl := false, cd := false) -> PackedFloat32Array:
	var stride := 12 + (4 if cl else 0) + (4 if cd else 0)
	var buf := PackedFloat32Array()
	buf.resize(xfs.size() * stride)
	var i := 0
	for k in xfs.size():
		var t: Transform3D = xfs[k]
		var b := t.basis
		buf[i] = b.x.x; buf[i + 1] = b.y.x; buf[i + 2] = b.z.x; buf[i + 3] = t.origin.x
		buf[i + 4] = b.x.y; buf[i + 5] = b.y.y; buf[i + 6] = b.z.y; buf[i + 7] = t.origin.y
		buf[i + 8] = b.x.z; buf[i + 9] = b.y.z; buf[i + 10] = b.z.z; buf[i + 11] = t.origin.z
		i += 12
		if cl:
			buf[i] = 1.0; buf[i + 1] = 1.0; buf[i + 2] = 1.0; buf[i + 3] = 1.0
			i += 4
		if cd:
			var c: Color = custom[k] if k < custom.size() else Color(0.0, 0.0, 0.0, 1.0)
			buf[i] = c.r; buf[i + 1] = c.g; buf[i + 2] = c.b; buf[i + 3] = c.a
			i += 4
	return buf

## Przekształcenia egzemplarzy `MultiMesh` z `buffer` (test łatki zawału; headless pamięta tylko `buffer`).
static func multimesh_xforms(mm: MultiMesh) -> Array:
	var out: Array = []
	var buf := mm.buffer
	var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
	for i in range(0, buf.size() - 11, stride):
		out.append(Transform3D(Basis(Vector3(buf[i], buf[i + 4], buf[i + 8]), Vector3(buf[i + 1], buf[i + 5], buf[i + 9]),
			Vector3(buf[i + 2], buf[i + 6], buf[i + 10])), Vector3(buf[i + 3], buf[i + 7], buf[i + 11])))
	return out

static func build_undergrowth(parent: Node3D, rows: Array) -> void:
	var only := patch_mode == 2                                    # łatka zawału: tylko kafle w oknie, do listy runa już zbudowanego
	var split := patch_mode == 1 and patch_parent != null
	if not only:
		_wind_grass.clear()
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x6A55 if not only else 0x6A55 ^ 0x2E2
	var xf := {"grass_a": [], "grass_b": [], "fern_a": []}
	var win := {"grass_a": [], "grass_b": [], "fern_a": []}     # tryb 1: czy egzemplarz leży w oknie zawału (równolegle do `xf`)
	for r in nrows:
		for c in cols:
			if only and not patch_hit(c, r):
				continue
			if Level3D._ch(rows, c, r) != "#" or Level3D.is_solid_ch(Level3D._ch(rows, c, r - 1)) or Level3D.is_platform_ch(Level3D._ch(rows, c, r - 1)):
				continue
			var roofed := false                                        # wnętrza (ściana tła albo strop nad kaflem) zostają bez runa
			for rr in range(r - 1, -1, -1):
				var up := Level3D._ch(rows, c, rr)
				if up == "b" or Level3D.is_solid_ch(up):
					roofed = true
					break
			if roofed:
				continue
			var top := Level3D.cell_pos(c, r) + Vector3(0.0, Level3D.T * 0.5, 0.0)
			for i in 9:
				var z := rng.randf_range(-Level3D.DEPTH_BACK + 0.15, Level3D.DEPTH_FRONT - 0.08)
				var lane := absf(z) < 0.45                                   # pas chodu
				if lane and rng.randf() < 0.55:
					continue
				var deep := clampf(-z / Level3D.DEPTH_BACK, 0.0, 1.0)
				var fern := not lane and z < -0.7 and rng.randf() < 0.16
				var h := rng.randf_range(0.55, 0.95) if fern else (rng.randf_range(0.14, 0.26) if lane else rng.randf_range(0.26, 0.5) + 0.35 * deep)
				var wd := h * (1.5 if fern else rng.randf_range(0.9, 1.3))
				var b := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)).scaled(Vector3(wd, h, wd))
				var kind := "fern_a" if fern else ("grass_a" if rng.randf() < 0.6 else "grass_b")
				var at := top + Vector3(rng.randf_range(-0.5, 0.5) * Level3D.T, -h * (0.42 if fern else 0.04), z)
				if Level3D.ground_lift.is_valid():                                   # stopnie z kłód: nad licem nic, na skarpie wyżej
					var dy: float = Level3D.ground_lift.call(at.x, top.y, at.z)
					if dy < 0.0:
						continue
					at.y += dy
				if Level3D.bare.is_valid() and bool(Level3D.bare.call(at.x, at.z)):
					continue
				if Wetland3D.bogs.is_empty() or Wetland3D.bog_k(at.x, at.z) < 0.3:              # bagno przy korycie bez runa
					(xf[kind] as Array).append(Transform3D(b, at))
					(win[kind] as Array).append(split and patch_hit(c, r))
	undergrowth_cards(parent, xf, "Undergrowth_", rng, win if split else {}, patch_parent if split else null)

## Karty runa (`xf`: tekstura z FOREST_DIR → [Transform3D]; skrzyżowane karty z podstawą w y = 0) jako `MultiMesh` z wiatrem
## (`UNDERGROWTH_SHADER`, `set_wind`); węzły „<prefix><tekstura>”. Wspólne dla runa na bryle i podłoża lasu przed płaszczyzną gry
## (`Front3D.build`) — ta sama trawa i paproć po obu stronach przodu bryły.
## `win` (tryb 1 łatki zawału): rodzaj → [bool] równolegle do `xf`; egzemplarze z true idą pod `alt`. Dane egzemplarza losują się
## w tej samej kolejności co bez podziału.
static func undergrowth_cards(parent: Node3D, xf: Dictionary, prefix: String, rng: RandomNumberGenerator, win: Dictionary = {}, alt: Node3D = null) -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for a in [0.0, PI * 0.5]:
		var dx := Vector3(cos(a), 0.0, sin(a)) * 0.5
		var base := v.size()
		v.append_array(PackedVector3Array([-dx, dx, dx + Vector3.UP, -dx + Vector3.UP]))
		uv.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var card := ArrayMesh.new()
	card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sh := PipeWarm.shader(UNDERGROWTH_SHADER)
	for k in xf:
		var list: Array = xf[k]
		if list.is_empty() or not ResourceLoader.exists(FOREST_DIR + k + ".png"):
			continue
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tex", load(FOREST_DIR + k + ".png"))
		mat.set_shader_parameter("amp", _wind.x)
		mat.set_shader_parameter("lean", _wind.y)
		_wind_grass.append(mat)
		var flags: Array = win.get(k, [])
		var parts := [[[], []], [[], []]]                         # [wspólne, w oknie] × [przekształcenia, dane]
		for i in list.size():
			var p: Array = parts[1 if alt != null and i < flags.size() and bool(flags[i]) else 0]
			(p[0] as Array).append(list[i])
			(p[1] as Array).append(Color(rng.randf(), 0.0, 0.0, 1.0))
		for pi in 2:
			var part: Array = parts[pi]
			if (part[0] as Array).is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = card
			fill_multimesh(mm, part[0], part[1])
			var mi := MultiMeshInstance3D.new()
			mi.name = prefix + k
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(parent if pi == 0 else alt).add_child(mi)

## Krawędź przekroju gruntu: przód bryły był idealnie prostą linią przez cały ekran (makieta w przekroju). Na odsłoniętym wierzchu gruntu pod
## gołym niebem (te same kafle co runo): trawa przewieszona przez krawędź ku kamerze, korzenie zwisające po przekroju i rzadkie, niskie kępy tuż
## przed bryłą. Kępy przed bryłą mają najwyżej ok. 0,35 m — z wysokości kamery zasłaniają tylko stopy postaci (rozgrywka bez zmian).
## Ten sam shader co runo (`UNDERGROWTH_SHADER`: trawa kołysze się z wiatrem, `set_wind`); korzenie wiszą odwrócone i stoją nieruchomo.
static func build_front_edge(parent: Node3D, rows: Array) -> void:
	var only := patch_mode == 2                                    # łatka zawału jak w `build_undergrowth`
	var split := patch_mode == 1 and patch_parent != null
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 0xED6E if not only else 0xED6E ^ 0x2E2
	var xf := {"grass_a": [], "grass_b": [], "roots_a": [], "roots_b": []}
	var win := {"grass_a": [], "grass_b": [], "roots_a": [], "roots_b": []}
	for r in nrows:
		for c in cols:
			if only and not patch_hit(c, r):
				continue
			if Level3D._ch(rows, c, r) != "#" or Level3D.is_solid_ch(Level3D._ch(rows, c, r - 1)) or Level3D.is_platform_ch(Level3D._ch(rows, c, r - 1)):
				continue
			var roofed := false
			for rr in range(r - 1, -1, -1):
				var up := Level3D._ch(rows, c, rr)
				if up == "b" or Level3D.is_solid_ch(up):
					roofed = true
					break
			if roofed:
				continue
			var top := Level3D.cell_pos(c, r) + Vector3(0.0, Level3D.T * 0.5, 0.0)
			for i in 5:                                            # trawa na krawędzi: część pochylona ku kamerze, część zwisa przed przekrojem
				var hang := i < 3
				var h := rng.randf_range(0.25, 0.55) if hang else rng.randf_range(0.18, 0.35)
				var w := h * rng.randf_range(1.0, 1.4)
				var b := Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)) * Basis(Vector3.RIGHT, rng.randf_range(1.9, 2.6) if hang else rng.randf_range(0.5, 1.0))
				var at := Vector3(top.x + rng.randf_range(-0.5, 0.5) * Level3D.T, top.y - (0.06 if hang else 0.03), Level3D.DEPTH_FRONT + (0.03 if hang else rng.randf_range(-0.12, 0.02)))
				var gk := "grass_a" if rng.randf() < 0.6 else "grass_b"
				if Level3D.ground_lift.is_valid() and float(Level3D.ground_lift.call(at.x, top.y, Level3D.DEPTH_FRONT, Level3D.GROUND_EDGE_SKIP)) < 0.0:
					continue                                       # lico z kłód: wierzch stopnia cofnięty, trawa wisiałaby w powietrzu
				if Level3D.bare.is_valid() and bool(Level3D.bare.call(at.x, at.z)):
					continue
				(xf[gk] as Array).append(Transform3D(b * Basis.from_scale(Vector3(w, h, w)), at))
				(win[gk] as Array).append(split and patch_hit(c, r))
			if rng.randf() < 0.35:                                 # niska kępa tuż przed bryłą
				var h2 := rng.randf_range(0.12, 0.32)
				var b2 := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)).scaled(Vector3(h2 * 1.3, h2, h2 * 1.3))
				var at2 := Vector3(top.x + rng.randf_range(-0.5, 0.5) * Level3D.T, top.y - 0.04, Level3D.DEPTH_FRONT + rng.randf_range(0.05, 0.5))
				if (not Level3D.ground_lift.is_valid() or float(Level3D.ground_lift.call(at2.x, top.y, Level3D.DEPTH_FRONT, Level3D.GROUND_EDGE_SKIP)) >= 0.0) and not (Level3D.bare.is_valid() and bool(Level3D.bare.call(at2.x, at2.z))):
					(xf["grass_a"] as Array).append(Transform3D(b2, at2))
					(win["grass_a"] as Array).append(split and patch_hit(c, r))
			if rng.randf() < 0.5 and Level3D.is_solid_ch(Level3D._ch(rows, c, r + 1)):      # korzenie na przekroju
				var rh := rng.randf_range(0.8, 2.2)
				var rw := rng.randf_range(1.0, 2.2)
				var rk := "roots_a" if rng.randf() < 0.5 else "roots_b"
				var at3 := Vector3(top.x + rng.randf_range(-0.4, 0.4) * Level3D.T, top.y - rng.randf_range(0.02, 0.15), Level3D.DEPTH_FRONT + 0.012)
				# korzenie (szer. rw) nie zachodzą na krążki kłód lica: wolne od niego o pół szerokości i grubość kłód
				if not Level3D.ground_lift.is_valid() or float(Level3D.ground_lift.call(at3.x, top.y, Level3D.DEPTH_FRONT, rw * 0.5 + 0.25)) >= 0.0:
					(xf[rk] as Array).append(Transform3D(Basis().scaled(Vector3(rw, rh, 1.0)), at3))
					(win[rk] as Array).append(split and patch_hit(c, r))
	# siatki: skrzyżowane karty trawy (podstawa w y = 0) i płaski czworokąt korzeni wiszący w dół od y = 0 (nasada z tekstury u góry)
	var gv := PackedVector3Array()
	var guv := PackedVector2Array()
	var gidx := PackedInt32Array()
	for a in [0.0, PI * 0.5]:
		var dx := Vector3(cos(a), 0.0, sin(a)) * 0.5
		var base := gv.size()
		gv.append_array(PackedVector3Array([-dx, dx, dx + Vector3.UP, -dx + Vector3.UP]))
		guv.append_array(PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]))
		gidx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
	var rv := PackedVector3Array([Vector3(-0.5, 0.0, 0.0), Vector3(0.5, 0.0, 0.0), Vector3(0.5, -1.0, 0.0), Vector3(-0.5, -1.0, 0.0)])
	var ruv := PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
	var ridx := PackedInt32Array([0, 2, 1, 0, 3, 2])
	var meshes := {}
	for kind in [["grass", gv, guv, gidx], ["roots", rv, ruv, ridx]]:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = kind[1]
		arr[Mesh.ARRAY_TEX_UV] = kind[2]
		arr[Mesh.ARRAY_INDEX] = kind[3]
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		meshes[kind[0]] = m
	var sh := PipeWarm.shader(UNDERGROWTH_SHADER)
	for k in xf:
		var list: Array = xf[k]
		if list.is_empty() or not ResourceLoader.exists(FOREST_DIR + k + ".png"):
			continue
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("tex", load(FOREST_DIR + k + ".png"))
		mat.set_shader_parameter("amp", 0.0 if k.begins_with("roots") else _wind.x)          # korzenie w ziemi nie falują
		mat.set_shader_parameter("lean", _wind.y)
		if not k.begins_with("roots"):
			_wind_grass.append(mat)
		var flags: Array = win[k]
		var parts := [[[], []], [[], []]]                         # [wspólne, w oknie] × [przekształcenia, dane]; dane w kolejności jak bez podziału
		for i in list.size():
			var p: Array = parts[1 if split and bool(flags[i]) else 0]
			(p[0] as Array).append(list[i])
			(p[1] as Array).append(Color(rng.randf() * 0.6, 0.0, 0.0, 1.0))
		for pi in 2:
			var part: Array = parts[pi]
			if (part[0] as Array).is_empty():
				continue
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes["roots" if k.begins_with("roots") else "grass"]
			fill_multimesh(mm, part[0], part[1])
			var mi := MultiMeshInstance3D.new()
			mi.name = "FrontEdge_" + k
			mi.multimesh = mm
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			(parent if pi == 0 else patch_parent).add_child(mi)
