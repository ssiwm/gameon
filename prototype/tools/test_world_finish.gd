extends SceneTree
## Test wykończenia świata (poprawki 1.7.908 z przeglądu świata 2026-12-19):
## (1) cegła: każdy materiał „wall” świata gry bierze skalę z `Level3D.BRICK_PER_M`, a rząd cegieł (rzędy policzone z tekstury) ma 6,5–8,5 cm; beton w płatach
##     jednej skali bez pękającego szumu, tekstury betonu, cegły i ziemi 1024 px,
## (2) belki (`Timber3D.timber_mesh`): słoje wzdłuż najdłuższego boku każdej belki, UV w metrach bez rozciągania, ścianki na zewnątrz, każda
##     belka z innego kawałka tekstury, a rysunek słojów przesuwa się w bok (sęk nie wraca co powtórzenie tekstury); w budowie mapy belki wiat, pomostów, strażnicy i odrzwi sztolni są takimi siatkami, a nie pudłami
##     z deskami w rzucie świata; deski i belki pomostów z natury (`step3d.gd`) mają słoje wzdłuż,
## (3) strzałki: obrazek strzałki wskazuje w prawo, `way_dir` zgadza się ze sprawdzonymi ręcznie punktami map, a każda strzałka na mapach
##     kampanii (także ta na skale z modeli) pokazuje kierunek przejścia w swoim miejscu,
## (4) ślady po kulach: pojedyncze trafienia w granicach pola i nie jedno na drugim, układ zależny tylko od miejsca, cztery różne układy,
##     tekstury trafień z mapą normalnych, dawny obrazek usunięty,
## (5) mgła: dno lasu przyjmuje mgłę jak drzewa na nim i kończy się pasem, który przechodzi w ciemne niebo bez kreski, a gęstość pod gołym niebem (`view3d.FOG_OPEN`) maleje tylko w deszczu i burzy.
## (6) tor drezyny (`track3d.gd`): główki szyn na wysokości i w osiach, na których stoją koła, podsypka poza drogą obrzeży, moduły pasują do siebie
##     i zakrywają całe koryto, nic nie wystaje przed przekrój, a beton pod tłuczniem kończy się wyżej niż przekrój podsypki.
## (7) posadzki hal (`floor3d.gd`): rzeźba tylko w dół i płytka pod stopami, moduły pasują do siebie, odcinki na mapach zgodne z kaflami (otwory,
##     niecki, piętro pompowni), beton pod nimi przycięty i nigdzie nie wystaje, wycięcie w całości pod modułami, bez cienia.
## (8) tynk kryjówki i B1 (`plaster3d.gd`): rzeźba tylko w głąb i płytsza od cofnięcia muru, szwy pionowe blisko lica i bez kreski koloru (kolejność
##     odmian), ściana zakryta kafel po kaflu między ścianami szczytowymi i nigdzie poza nimi, w świetle wnęk dziura, ościeża i mur wokół kratek pod
##     tynkiem, węzły na licu (odbite co druga ściana i rząd), wariant z cięciem z właściwymi prostokątami, mur, słupy i cegła w otworze stropu cofnięte,
##     bez cienia, na tynku bez dekali zniszczeń, a jasne napisy ciemną farbą; w misjach 1.1–1.3 nic.
## (9) stopnie z kłód (`logstep3d.gd`): biegi 1.1 (rampa i dwa wały) i 1.2, po zawale 1.1 bez rampy; kafel stopnia cofnięty za lico, kafel pod
##     nim w pełnej skrzynce; kłody nie wyżej niż wierzch stopnia, przy licu i nie przed przekrojem, paliki poza pasem chodu, przody ścianek
##     na zewnątrz, krążki przodem i tyłem na zewnątrz, mokry przebieg; skarpa tylko przy rampie, pod wierzchem w pasie gry; runo i krawędź
##     przekroju nie stoją nad licem (korzenie całą szerokością), a reszta zostaje na tych samych miejscach; skarpa podnosi tylko runo z wierzchu
##     pod sobą, inne piętro w tych kolumnach (1.1: wiersz 23 nad rampą) zostaje.
## (10) połączenia (punkt 8, 1.7.938): podpory pomostów (`Deck3D.deck_support_parts`) z oczepem pod pomostem, zastrzałami od wysokości
##     `DECK_KNEE_FROM` z końcami w oczepie i w nodze, nogą w cieczy zanurzoną głęboko i podkładką na gruncie, nic w pasie chodu; słupy wiaty
##     1.2 (`Timber3D.shed_posts`) z zastrzałami w oczepie i słupie, podwalinami na gruncie i słupami w cieczy pod powierzchnią.
## (11) drzwi kryjówki (`hubdoor3d.gd`, 1.7.938): wyjście, strzelnica i D-7 w obrysie z 1.7.937, tył ościeżnicy w licu ściany, nic przed
##     FRONT_MAX, bez kolizji, warstwa świata, blacha i drewno z tekstur gry, bez rdzy (minia), nity bez cienia, zawiasy, przody ścianek na
##     zewnątrz, bez współpłaszczyznowych lic, siatki z pamięci przy drugiej budowie.
## (12) plandeki kryjówki (`tarp3d.gd`, 1.7.938): siatka zamknięta poza dołem i tyłem pod fartuchem (także tylne narożniki wierzchu), ścianki na zewnątrz, nic w meblach i wierzch ≥ 2 cm nad
##     nimi, przód za −0,05 m, fałdy, dół nierówny i pod posadzką, wiązania podciągnięte, kolor z wierzchołków w trzech odcieniach, ta sama
##     siatka przy powtórnej budowie, budżet trójkątów, brezent bez cienia, bryła cienia pod nim, płat pod plandeką w obrysie.
## (13) pomosty, paski i woda (1.7.944): deski `-` (`Deck3D.plank_deck_parts`) bez dziur, w grubości DECK_H, z przednią krawędzią w punkcie
##     chwytu; na mapach żaden pomost nie ma końca ani przęsła dalej niż DECK_LEG_EVERY kafli od podpory (bryła, słup, noga, konsola, krata
##     w ścianie), konsole (`deck_bracket_parts`) z zastrzałem w belce i przy ścianie, poza pasem chodu; żółte paski bez własnego światła;
##     tekstura ekranu tylko w wodzie (nie w błocie i oleju), świecenie tafli tylko z odbicia, płaszczyzna odbicia wg dachu, siła kręgów.
## godot --headless --path prototype -s tools/test_world_finish.gd      → ma wypisać PASS
const Level3D := preload("res://scripts/level3d.gd")
const Atmos3D := preload("res://scripts/atmos3d.gd")
const Decal3D := preload("res://scripts/decal3d.gd")
const Deck3D := preload("res://scripts/deck3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Liquid3D := preload("res://scripts/liquid3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const Step3D := preload("res://scripts/step3d.gd")
const Watchtower3D := preload("res://scripts/watchtower3d.gd")
const ImpactMarks := preload("res://scripts/impact_marks.gd")
const Track3D := preload("res://scripts/track3d.gd")
const Floor3D := preload("res://scripts/floor3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const Plaster3D := preload("res://scripts/plaster3d.gd")
const LogStep3D := preload("res://scripts/logstep3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const HubDoor3D := preload("res://scripts/hubdoor3d.gd")
const Tarp3D := preload("res://scripts/tarp3d.gd")
const CAMPAIGN := ["z1_m1", "z1_m2", "z1_m3", "z1_b1"]
## Sprawdzone ręcznie na mapach: [mapa, kolumna, wiersz, kierunek przejścia]. Kampania w 1.1–1.3 idzie górą w głąb mapy i wraca dołem.
const WAYS := [["z1_m1", 100, 20, 1.0], ["z1_m1", 100, 32, -1.0], ["z1_m2", 120, 22, 1.0], ["z1_m2", 120, 47, -1.0],
	["z1_m3", 80, 22, 1.0], ["z1_m3", 100, 36, -1.0], ["z1_b1", 30, 17, 1.0], ["z1_b1", 93, 16, 1.0]]
var _frames := 0
var _fail := 0

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("FAIL  " + msg)
		_fail += 1

func _process(_dt: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	_check_brick()
	_check_concrete()
	_check_timber()
	_check_steps()
	_check_built()
	_check_arrows()
	_check_shots()
	_check_fog()
	_check_track()
	_check_floors()
	_check_plaster()
	_check_log_steps()
	_check_supports()
	_check_hub_doors()
	_check_tarps()
	_check_decks()
	_check_water()
	print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true

## (6) Tor drezyny z modułów.
func _check_track() -> void:
	var v3: Dictionary = (load("res://scripts/view3d.gd") as Script).get_script_constant_map()
	var top: float = v3["RAIL_H"]
	var rails: Array = v3["RAIL_Z"]
	var ends := []                                                 # moduł → [brzeg x = 0, brzeg x = MOD]: posortowane (y, z)
	var tris := 0
	for col: String in Track3D.COLS:
		var mesh := Track3D.mesh("track_" + col)
		_check(mesh != null, "tor: brak modułu %s" % col)
		if mesh == null:
			return
		for suffix in ["_albedo.jpg", "_osn.png", "_orm.jpg"]:
			_check(ResourceLoader.exists("res://art/world3d/rockskin/rs_track_%s%s" % [col, suffix]), "tor: brak tekstury %s%s" % [col, suffix])
		var arr := mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		tris += (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		var box := mesh.get_aabb()
		_check(box.position.x > -0.001 and absf(box.end.x - Track3D.MOD) < 0.001, "tor %s: x %.3f…%.3f" % [col, box.position.x, box.end.x])
		_check(box.position.z < Level3D.TRENCH_Z0 and box.end.z < Level3D.DEPTH_FRONT and box.end.z > Level3D.DEPTH_FRONT - 0.01, "tor %s: z %.3f…%.3f" % [col, box.position.z, box.end.z])
		_check(box.position.y < -Level3D.TRENCH_BED - 0.005, "tor %s: pod podsypką (%.3f m) widać szparę nad betonem" % [col, box.position.y])
		_check(box.end.y < Level3D.TRENCH_D - float(Level3D.TRENCH_D) * 0.5, "tor %s: opaska peronu sięga %.3f m, w skruszoną krawędź" % [col, box.end.y])
		var heads := [0, 0]
		var bad := 0
		var flange := -INF
		var edge := [[], []]
		for p in v:
			for k in 2:
				if absf(p.z - float(rails[k])) < 0.018 and p.y > 0.03:
					heads[k] += 1
					if p.y > top + 0.003 or (absf(p.z - float(rails[k])) < 0.010 and p.y < top - 0.003):
						bad += 1
			if p.z > 0.345 and p.z < 0.955 and absf(p.z - 0.65) > 0.25:      # obrzeża kół idą po wewnętrznej stronie szyn
				flange = maxf(flange, p.y)
			for k in 2:
				if absf(p.x - (0.0 if k == 0 else Track3D.MOD)) < 0.0005:
					(edge[k] as Array).append(Vector2(snappedf(p.y, 0.001), snappedf(p.z, 0.001)))
		_check(mini(heads[0], heads[1]) > 40 and bad == 0, "tor %s: główki szyn %s, %d punktów nie na %.3f m" % [col, heads, bad, top])
		_check(flange < top - 0.03, "tor %s: podsypka %.3f m na drodze obrzeży kół" % [col, flange])
		ends.append(edge)
	for i in ends.size():
		var a: Array = ends[i][1]
		var b: Array = ends[(i + 1) % ends.size()][0]
		var gap := 0.0
		for p: Vector2 in a:
			var near := INF
			for q: Vector2 in b:
				near = minf(near, p.distance_to(q))
			gap = maxf(gap, near)
		_check(a.size() > 40 and a.size() == b.size() and gap < 0.004, "tor: szew %s|%s: %d i %d punktów, odstęp do %.1f mm" % [Track3D.COLS[i], Track3D.COLS[(i + 1) % 4], a.size(), b.size(), gap * 1000.0])
	var root := Node3D.new()
	Track3D.build(root, {})
	_check(root.get_child_count() == 0, "tor na mapie bez drezyny")
	Track3D.build(root, {"row": 51, "c0": 14, "c1": 277})
	var from := INF
	var to := -INF
	for n in root.get_children():
		var mi := n as MeshInstance3D
		from = minf(from, mi.position.x)
		to = maxf(to, mi.position.x + Track3D.MOD)
		_check(absf(mi.position.y + 51.0 * Level3D.T + Level3D.TRENCH_D) < 0.001, "tor: moduł na %.3f m" % mi.position.y)
	_check(from <= 14.0 * Level3D.T and to >= 278.0 * Level3D.T and absf(to - from - Track3D.MOD * float(root.get_child_count())) < 0.01, "tor: moduły od %.1f do %.1f m" % [from, to])
	print("tor: %d trójkątów w %d modułach, w 1.2 modułów %d" % [tris, ends.size(), root.get_child_count()])
	root.free()

## (7) Posadzki hal z modułów.
func _check_floors() -> void:
	var T := Level3D.T
	var ends := []                                                 # moduł → wysokości brzegów x = 0 i x = MOD co 10 cm głębokości
	var tris := 0
	for col: String in Floor3D.COLS:
		var mesh := Track3D.mesh(Floor3D.STRIP + "_" + col)
		_check(mesh != null, "posadzka: brak modułu %s" % col)
		if mesh == null:
			return
		for suffix in ["_albedo.jpg", "_osn.png", "_orm.jpg"]:
			_check(ResourceLoader.exists("res://art/world3d/rockskin/rs_%s_%s%s" % [Floor3D.STRIP, col, suffix]), "posadzka: brak tekstury %s%s" % [col, suffix])
		var arr := mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		tris += idx.size() / 3
		var box := mesh.get_aabb()
		_check(absf(box.position.x) < 0.006 and absf(box.end.x - Floor3D.MOD) < 0.006, "posadzka %s: x %.3f…%.3f" % [col, box.position.x, box.end.x])
		_check(box.position.z <= -Level3D.DEPTH_BACK and box.end.z > Shell3D.SHELL_Z and box.end.z < Shell3D.SHELL_Z + Building3D.CUT, "posadzka %s: z %.3f…%.3f" % [col, box.position.z, box.end.z])
		_check(box.end.y <= 0.0005 and box.position.y < -Floor3D.CUT - 0.01, "posadzka %s: y %.4f…%.4f (nad linią kafla albo szpara pod przednią krawędzią)" % [col, box.position.y, box.end.y])
		var low := 0.0
		var lane := 0.0
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		for p in v:
			if p.z > Shell3D.SHELL_Z:
				continue                                           # fartuch
			low = minf(low, p.y)
			if absf(p.z) < 0.5:
				lane = minf(lane, p.y)
			if p.z < -2.1:
				_check(p.y > -0.004, "posadzka %s: %.1f mm szpary pod ścianą" % [col, -p.y * 1000.0])
			if absf(p.x) < 0.006:
				left.append(Vector2(p.z, p.y))
			elif absf(p.x - Floor3D.MOD) < 0.006:
				right.append(Vector2(p.z, p.y))
		_check(low > -Floor3D.CUT + 0.005 and lane > -0.036, "posadzka %s: do %.1f cm w głąb, pod stopami %.1f cm" % [col, -low * 100.0, -lane * 100.0])
		ends.append([left, right])
	for i in ends.size():
		var a: PackedVector2Array = ends[i][1]
		var b: PackedVector2Array = ends[(i + 1) % ends.size()][0]
		_check(a.size() > 3 and b.size() > 3, "posadzka: szew %s bez wierzchołków (%d, %d)" % [Floor3D.COLS[i], a.size(), b.size()])
		var gap := 0.0                                                # szew w spoinie (rowek 1–3 cm): oba brzegi w zakresie 1,5 px w 4K
		for n in 80:
			var z := lerpf(-2.35, 5.55, n / 79.0)
			gap = maxf(gap, absf(_floor_y(a, z) - _floor_y(b, z)))
		_check(gap < 0.01, "posadzka: szew %s|%s rozchodzi się o %.1f mm" % [Floor3D.COLS[i], Floor3D.COLS[(i + 1) % ends.size()], gap * 1000.0])
	# mapa → odcinki [wiersz, pierwszy i ostatni kafel, sama przednia część]
	var want := {
		"z1_hub": [[9, 0, 20, false], [9, 27, 52, false], [14, 0, 52, false]],
		"z1_b1": [[31, 1, 27, false], [31, 28, 110, true], [31, 111, 138, false]],
		"z1_m2": [[26, 66, 83, false], [26, 84, 87, true], [26, 88, 100, false], [26, 216, 246, false], [22, 223, 245, false], [26, 280, 285, false]],
		"z1_m3": [[26, 18, 36, false], [30, 32, 37, false], [26, 112, 117, false], [26, 118, 124, true], [26, 125, 142, false]],
	}
	var total := 0
	for m: String in want:
		var cm: Dictionary = (load("res://scripts/maps/%s.gd" % m) as Script).get_script_constant_map()
		var rows: Array = cm["MAP"]
		Shell3D.set_niches({}, [])
		Shell3D.set_shells(cm["FRONT"], rows)
		_check(Level3D.floor_cuts.is_empty(), "%s: wycięcia zostały z poprzedniej mapy" % m)
		var got := Floor3D.runs(rows)
		_check(got.size() == (want[m] as Array).size(), "%s: odcinków posadzki %d zamiast %d" % [m, got.size(), (want[m] as Array).size()])
		for w: Array in want[m]:
			var hit := false
			for s in got:
				hit = hit or int(s["r"]) == int(w[0]) and floori(float(s["x0"]) / T + 0.01) == int(w[1]) and ceili(float(s["x1"]) / T - 0.01) - 1 == int(w[2]) and (float(s["z0"]) > 0.0) == bool(w[3])
			_check(hit, "%s: brak posadzki w wierszu %d, kafle %d–%d" % [m, w[0], w[1], w[2]])
		var boxes := {}
		Floor3D.prepare(rows, boxes)
		for k: Vector2i in boxes:
			_check(Level3D._ch(rows, k.x, k.y) in Shell3D.WALL_CH, "%s: wycięcie w kaflu %s „%s”" % [m, k, Level3D._ch(rows, k.x, k.y)])
			var sum := 0.0
			for q: Rect2 in boxes[k]:
				sum += q.size.x
				_check(absf(q.size.y - T) < 0.001 or absf(q.size.y - (T - Floor3D.CUT)) < 0.001, "%s: kafel %s wysoki na %.3f m" % [m, k, q.size.y])
			_check(absf(sum - T) < 0.001, "%s: kafel %s pokryty na %.3f m" % [m, k, sum])
		var root := Node3D.new()
		Floor3D.build(root, rows)
		total += root.get_child_count()
		for q in Level3D.floor_cuts:                                 # wycięcie w całości pod modułami
			var at := q.y
			for n in root.get_children():                              # idą od lewej do prawej w każdym odcinku
				var mi := n as MeshInstance3D
				if absf(mi.position.y + q.x * T) < 0.001 and mi.position.x <= at + 0.001 and mi.position.x + Floor3D.MOD > at:
					at = mi.position.x + Floor3D.MOD
			_check(at >= q.z, "%s: wycięcie w wierszu %d bez posadzki od %.1f m" % [m, int(q.x), at])
		for n in root.get_children():
			_check((n as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: posadzka rzuca cień" % m)
		for b: Dictionary in Shell3D.buildings:                        # strop z posadzką na wierzchu niższy o wycięcie, słupy do dna wycięcia
			for xf: Transform3D in Building3D.parts(b, rows)["slab"]:
				var bx := AABB(xf.origin - xf.basis.get_scale() * 0.5, xf.basis.get_scale())
				for q in Level3D.floor_cuts:
					if bx.position.x < q.z - 0.01 and bx.end.x > q.y + 0.01 and absf(bx.end.y + q.x * T) < Floor3D.CUT - 0.002:
						_check(false, "%s: płyta stropu wystaje przez posadzkę w wierszu %d (%.3f m)" % [m, int(q.x), bx.end.y + q.x * T])
		root.free()
	Shell3D.set_shells([], [])
	print("posadzki: %d trójkątów w %d modułach, na mapach modułów %d" % [tris, ends.size(), total])

## (8) Tynk z modułów.
func _check_plaster() -> void:
	var T := Level3D.T
	var h := float(Plaster3D.ROWS) * T
	var tris := 0
	var alb := {}                                                  # klucz → obraz albedo (JPG wprost z dysku, bez kompresji VRAM)
	for strip: String in ["low", "up"]:
		for col: String in Plaster3D.COLS:
			var key := "plaster_%s_%s" % [strip, col]
			var mesh := Track3D.mesh(key)
			_check(mesh != null, "tynk: brak modułu %s" % key)
			if mesh == null:
				return
			for suffix in ["_albedo.jpg", "_osn.png", "_orm.jpg"]:
				_check(ResourceLoader.exists("res://art/world3d/rockskin/rs_%s%s" % [key, suffix]), "tynk: brak tekstury %s%s" % [key, suffix])
			alb[key] = Image.load_from_file(ProjectSettings.globalize_path("res://art/world3d/rockskin/rs_%s_albedo.jpg" % key))
			var arr := mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n := (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			tris += n
			_check(n < 7000, "tynk %s: %d trójkątów" % [key, n])
			var box := mesh.get_aabb()
			_check(absf(box.position.x) < 0.006 and absf(box.end.x - Plaster3D.MOD) < 0.006 and absf(box.position.y) < 0.006 and absf(box.end.y - h) < 0.006,
					"tynk %s: %.3f…%.3f × %.3f…%.3f m" % [key, box.position.x, box.end.x, box.position.y, box.end.y])
			_check(box.end.z <= 0.0005 and box.position.z > -Plaster3D.CUT + 0.01 and box.position.z < -0.02, "tynk %s: rzeźba %.1f…%.1f mm" % [key, box.position.z * 1000.0, box.end.z * 1000.0])
			for p in v:                                            # szew pionowy blisko lica: 8 mm głębokości to przy brzegu kadru (33°) 0,75 px w 4K
				if p.x < 0.006 or p.x > Plaster3D.MOD - 0.006:
					_check(p.z > -0.008, "tynk %s: szew %.1f mm pod licem na wysokości %.2f m" % [key, -p.z * 1000.0, p.y])
	# kolor na pionowych szwach: odmiany pasują tylko w kolejności a, b, c, d, a (inna kolejność to kreska co 8 m)
	for strip: String in ["low", "up"]:
		for i in Plaster3D.COLS.size():
			var a: Image = alb["plaster_%s_%s" % [strip, Plaster3D.COLS[i]]]
			var b: Image = alb["plaster_%s_%s" % [strip, Plaster3D.COLS[(i + 1) % Plaster3D.COLS.size()]]]
			var diff := 0.0
			for y in range(0, a.get_height(), 4):
				var ca := a.get_pixel(a.get_width() - 1, y)
				var cb := b.get_pixel(0, y)
				diff += (absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)) / 3.0
			diff /= float(ceili(float(a.get_height()) / 4.0))
			_check(diff < 6.0 / 255.0, "tynk %s: szew %s|%s różni się kolorem o %.1f/255" % [strip, Plaster3D.COLS[i], Plaster3D.COLS[(i + 1) % Plaster3D.COLS.size()], diff * 255.0])
	# mapa → budynki [pierwszy kafel, ostatni kafel, górny i dolny wiersz wnętrza]; kafle cegły w otworze stropu za tynkiem
	var want := {"z1_hub": [[0, 52, 4, 9], [0, 52, 9, 14]], "z1_b1": [[1, 138, 11, 31]], "z1_m1": [], "z1_m2": [], "z1_m3": []}
	var want_back := {"z1_hub": [21, 26, 9]}
	var want_mods := {"z1_hub": 19, "z1_b1": 92}
	for m: String in want:
		var cm: Dictionary = (load("res://scripts/maps/%s.gd" % m) as Script).get_script_constant_map()
		var rows: Array = cm["MAP"]
		var niches: Array = cm.get("NICHES", [])
		Shell3D.set_niches({}, [])
		Shell3D.set_shells(cm["FRONT"], rows)
		_check(Level3D.plaster_cut == 0.0 and Level3D.plaster_back.is_empty() and Level3D.plaster_rects.is_empty(), "%s: tynk został z poprzedniej mapy" % m)
		var walls := Plaster3D.walls()
		_check(walls.size() == (want[m] as Array).size(), "%s: ścian z tynkiem %d zamiast %d" % [m, walls.size(), (want[m] as Array).size()])
		Plaster3D.prepare(rows)
		_check((Level3D.plaster_cut > 0.0) == not walls.is_empty(), "%s: mur cofnięty o %.3f m" % [m, Level3D.plaster_cut])
		var back := {}
		if want_back.has(m):
			for c in range(int(want_back[m][0]), int(want_back[m][1]) + 1):
				back[Vector2i(c, int(want_back[m][2]))] = true
		_check(Level3D.plaster_back.size() == back.size() and Level3D.plaster_back.keys().all(func(k: Vector2i) -> bool: return back.has(k)),
				"%s: cegła w otworze stropu za tynkiem %s zamiast %s" % [m, Level3D.plaster_back.keys(), back.keys()])
		var root := Node3D.new()
		Plaster3D.build(root, rows, niches)
		var nodes := root.get_children()
		var all: Array[Dictionary] = []
		var mirrored := 0
		for j in mini(walls.size(), (want[m] as Array).size()):
			var w: Array = want[m][j]
			var x0 := float(w[0]) * T + Building3D.WALL
			var x1 := float(w[1] + 1) * T - Building3D.WALL
			var mods := Plaster3D.modules(walls[j], niches, rows.size())
			all.append_array(mods)
			for i in mods.size():
				var d := mods[i]
				var pos: Vector3 = d["pos"]
				var mir := bool(d["mirror"])
				mirrored += 1 if mir else 0
				var cut: Rect2 = d["keep"]
				var keep: Rect2 = cut.intersection(Rect2(0.0, 0.0, Plaster3D.MOD, h)) if cut.has_area() else Rect2(0.0, 0.0, Plaster3D.MOD, h)
				if cut.has_area():                                 # bok w zasięgu kruszenia (shader, `dk`) tylko na końcu ściany — szew z sąsiadem nie jest cięciem
					for sx: float in [cut.position.x, cut.end.x]:
						var wx := pos.x + (Plaster3D.MOD - sx if mir else sx)
						_check(sx < -Plaster3D.GABLE - 0.1 or sx > Plaster3D.MOD + Plaster3D.GABLE + 0.1 or absf(wx - x0) < 0.001 or absf(wx - x1) < 0.001,
								"%s: tynk kruszy się na szwie modułów przy x %.2f (moduł %s przy %.1f)" % [m, wx, d["key"], pos.x])
				var kw := Rect2(Plaster3D.MOD - keep.end.x if mir else keep.position.x, keep.position.y, keep.size.x, keep.size.y)   # w świecie od lewego brzegu
				_check(pos.x + kw.position.x > x0 - 0.001 and pos.x + kw.end.x < x1 + 0.001 and pos.y + kw.position.y > -float(w[3]) * T - 0.001 and pos.y + kw.end.y < -float(w[2]) * T + 0.001,
						"%s: moduł tynku wystaje poza ścianę przy x %.1f" % [m, pos.x])
				_check((d["holes"] as Array).size() <= Plaster3D.HOLES, "%s: %d wnęk w jednym module przy x %.1f" % [m, (d["holes"] as Array).size(), pos.x])
				var tier := roundi((pos.y + float(w[3]) * T) / h)
				_check(String(d["key"]).contains("_low_") == (tier == 0), "%s: %s w rzędzie %d" % [m, d["key"], tier])
				if i + 1 < mods.size() and is_equal_approx((mods[i + 1]["pos"] as Vector3).y, pos.y):   # prawy sąsiad w tym samym rzędzie: następna litera pasa
					var la := Plaster3D.COLS.find(String(d["key"]).right(1))
					var lb := Plaster3D.COLS.find(String(mods[i + 1]["key"]).right(1))
					_check(bool(mods[i + 1]["mirror"]) == mir and lb == posmod(la + (-1 if mir else 1), Plaster3D.COLS.size()), "%s: po %s stoi %s" % [m, d["key"], mods[i + 1]["key"]])
			# kafel po kaflu: środek kafla w dokładnie jednym module, a w świetle otworu wnęki w żadnym; ościeże i mur wokół kratki pod tynkiem
			var probes: Array = []                                    # [punkt, ile modułów, opis]
			var open := {}
			for nd: Dictionary in niches:
				if int(nd["r0"]) >= int(w[2]) and int(nd["r1"]) < int(w[3]):
					var g := Rect2(float(int(nd["c0"])) * T, -float(int(nd["r1"]) + 1) * T, float(int(nd["c1"]) - int(nd["c0"]) + 1) * T, float(int(nd["r1"]) - int(nd["r0"]) + 1) * T)
					probes.append([g.get_center(), 0, "środek wnęki %s" % nd["kind"]])
					probes.append([g.position + Vector2(0.08, 0.08), 1, "róg wnęki %s (ościeże albo mur przy kratce)" % nd["kind"]])
					for c in range(int(nd["c0"]), int(nd["c1"]) + 1):
						for r in range(int(nd["r0"]), int(nd["r1"]) + 1):
							open[Vector2i(c, r)] = true
			for c in range(int(w[0]), int(w[1]) + 1):
				for r in range(int(w[2]), int(w[3])):
					if not open.has(Vector2i(c, r)):
						probes.append([Vector2((float(c) + 0.5) * T, -(float(r) + 0.5) * T), 1, "kafel %d,%d" % [c, r]])
			for pr: Array in probes:
				var hits := 0
				for d in mods:
					var lp: Vector2 = (pr[0] as Vector2) - Vector2((d["pos"] as Vector3).x, (d["pos"] as Vector3).y)
					if bool(d["mirror"]):
						lp.x = Plaster3D.MOD - lp.x
					var keep: Rect2 = (d["keep"] as Rect2).intersection(Rect2(0.0, 0.0, Plaster3D.MOD, h)) if (d["keep"] as Rect2).has_area() else Rect2(0.0, 0.0, Plaster3D.MOD, h)
					if keep.has_point(lp) and not (d["holes"] as Array).any(func(q: Rect2) -> bool: return q.has_point(lp)):
						hits += 1
				_check(hits == int(pr[1]), "%s: %s w %d modułach tynku zamiast %d" % [m, pr[2], hits, pr[1]])
		if want_mods.has(m):
			_check(all.size() == int(want_mods[m]) and mirrored > 0 and mirrored < all.size(), "%s: modułów %d (odbitych %d) zamiast %d" % [m, all.size(), mirrored, want_mods[m]])
		_check(nodes.size() == all.size(), "%s: węzłów tynku %d zamiast %d" % [m, nodes.size(), all.size()])
		for i in mini(nodes.size(), all.size()):                      # węzły ze sceny: lico na −2,1, odbicie, wariant z cięciem i jego prostokąty
			var mi := nodes[i] as MeshInstance3D
			var d := all[i]
			var mir := bool(d["mirror"])
			var o := (d["pos"] as Vector3) + (Vector3(Plaster3D.MOD, 0.0, 0.0) if mir else Vector3.ZERO)
			_check(absf(mi.position.z + 2.1) < 0.001 and mi.position.distance_to(o) < 0.001 and is_equal_approx(mi.transform.basis.x.x, -1.0 if mir else 1.0),
					"%s: węzeł %s na %s (odbity: %s)" % [m, mi.name, mi.position, mir])
			_check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: tynk rzuca cień" % m)
			var clip: bool = (d["keep"] as Rect2).has_area() or not (d["holes"] as Array).is_empty()
			var sm := mi.material_override as ShaderMaterial
			_check(sm != null and sm.shader.code.contains("#define CLIP") == clip, "%s: %s bez wariantu z cięciem (keep %s, otworów %d)" % [m, mi.name, d["keep"], (d["holes"] as Array).size()])
			if clip and sm != null:
				var kp: Vector4 = mi.get_instance_shader_parameter("keep")
				if (d["keep"] as Rect2).has_area():
					var r: Rect2 = d["keep"]
					_check(kp.is_equal_approx(Vector4(r.position.x, r.position.y, r.end.x, r.end.y)), "%s: %s keep %s zamiast %s" % [m, mi.name, kp, r])
				for k in Plaster3D.HOLES:
					var hp: Vector4 = mi.get_instance_shader_parameter("hole_%d" % k)
					var want_h := Vector4.ZERO
					if k < (d["holes"] as Array).size():
						var q: Rect2 = d["holes"][k]
						want_h = Vector4(q.position.x, q.position.y, q.end.x, q.end.y)
					_check(hp.is_equal_approx(want_h), "%s: %s otwór %d %s zamiast %s" % [m, mi.name, k, hp, want_h])
		for b: Dictionary in Shell3D.buildings:                        # mur za tynkiem, a nie w jego licu; słupy bez szpary za plecami
			if String(b["kind"]) != Plaster3D.KIND:
				continue
			var parts := Building3D.parts(b, rows)
			var rear := 0
			for xf: Transform3D in parts["back"]:
				var z1 := xf.origin.z + xf.basis.get_scale().z * 0.5
				_check(absf(z1 - Plaster3D.FACE_Z + Plaster3D.CUT) < 0.002, "%s: lico muru za tynkiem na z %.3f" % [m, z1])
			for xf: Transform3D in parts["col"]:
				var z0 := xf.origin.z - xf.basis.get_scale().z * 0.5
				if z0 < Plaster3D.FACE_Z + 0.01:
					rear += 1
					_check(z0 < Plaster3D.FACE_Z - Plaster3D.CUT + 0.002, "%s: słup kończy się przed murem (z %.3f)" % [m, z0])
			_check(rear > 0, "%s: brak słupów przy ścianie z tynkiem" % m)
		for nd: Dictionary in niches:                                 # ościeża i mur wokół kratki za tynkiem tylko w ścianie z tynkiem
			_check(Niches3D.plastered(nd) == (Level3D.plaster_cut > 0.0 and Level3D.plaster_rects.any(func(q: Rect2i) -> bool: return q.has_point(Vector2i(int(nd["c0"]), int(nd["r0"]))))),
					"%s: wnęka %s,%s w ścianie z tynkiem: %s" % [m, nd["c0"], nd["r0"], Niches3D.plastered(nd)])
		var spots := Decal3D.place_decals(rows, -1)                    # na tynku bez dekali zniszczeń, jasne napisy ciemną farbą
		for name: String in spots["inst"]:
			for xf: Transform3D in spots["inst"][name]:
				var k := Vector2i(floori(xf.origin.x / T), floori(-xf.origin.y / T))
				var on := Level3D.plaster_rects.any(func(q: Rect2i) -> bool: return q.has_point(k))
				if on:
					_check(name.begins_with("g_") and (name.ends_with(Decal3D.PAINT_DARK) == (name.get_slice("@", 0) in Decal3D.PAINT_LIGHT)), "%s: dekal %s na tynku przy %s" % [m, name, k])
				else:
					_check(not name.contains("@"), "%s: ciemna farba %s poza tynkiem przy %s" % [m, name, k])
		root.free()
	Shell3D.set_shells([], [])
	print("tynk: %d trójkątów w %d modułach" % [tris, Plaster3D.COLS.size() * 2])

## Wysokość brzegu modułu (punkty (z, y)) na głębokości `z`.
func _floor_y(e: PackedVector2Array, z: float) -> float:
	var s := Array(e)
	s.sort()
	for i in range(1, s.size()):
		if (s[i] as Vector2).x >= z:
			var p: Vector2 = s[i - 1]
			var q: Vector2 = s[i]
			return lerpf(p.y, q.y, clampf((z - p.x) / maxf(q.x - p.x, 0.0001), 0.0, 1.0))
	return (s[-1] as Vector2).y

## (1) Rzędy cegły liczone z obrazka: najsilniejsza częstość jasności wierszy tekstury.
func _check_brick() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://art/world3d/wall_albedo.png"))
	var rows: Array[float] = []
	var mean := 0.0
	for y in img.get_height():
		var s := 0.0
		for x in range(0, img.get_width(), 4):
			s += img.get_pixel(x, y).get_luminance()
		rows.append(s)
		mean += s / float(img.get_height())
	var best := 0
	var top := 0.0
	for n in range(6, 129):
		var f := Vector2.ZERO
		for y in rows.size():
			f += Vector2.from_angle(TAU * float(n * y) / float(rows.size())) * (rows[y] - mean)
		if f.length() > top:
			top = f.length()
			best = n
	var course := 1.0 / (Level3D.BRICK_PER_M * float(best))
	print("cegła: %d rzędów na teksturze, rząd %.1f cm" % [best, course * 100.0])
	_check(course > 0.065 and course < 0.085, "rząd cegły ma %.1f cm (prawdziwy mur: ok. 7,5 cm)" % (course * 100.0))
	var re := RegEx.create_from_string("(?:make_pbr\\(|\\[)\"wall\",\\s*([0-9.]+)")
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			for m in re.search_all(FileAccess.get_file_as_string("res://scripts/" + f)):
				_check(false, "%s: cegła w skali %s zamiast Level3D.BRICK_PER_M" % [f, m.get_string(1)])

## (1b) Beton w płatach: szum z liczb całkowitych (z sin() pękał prostą kreską na granicy komórek), żadna wstawka nie została w kodzie, a trzy
## tekstury ze skanów mają 1024 px (przy 512 px beton i ziemia były rozmyte w 4K).
func _check_concrete() -> void:
	for pr: Array in [["beton", RockMat3D.concrete_material(), true], ["skała", RockMat3D.rock_material(), false]]:
		var code := ((pr[1] as ShaderMaterial).shader as Shader).code
		_check(not code.contains("//LAYERS"), "%s: w shaderze została niewypełniona wstawka //LAYERS" % pr[0])
		_check(code.contains("float lk = ") == bool(pr[2]), "%s: płaty jednej skali %s" % [pr[0], "zniknęły" if pr[2] else "trafiły do skały"])
		_check(code.contains("float hash(vec2 p) { ivec2"), "%s: hasz szumu z sin()" % pr[0])
	for n: String in ["concrete", "wall", "terrain"]:
		for k: String in ["albedo", "normal", "orm"]:
			var w := Image.load_from_file(ProjectSettings.globalize_path("res://art/world3d/%s_%s.png" % [n, k])).get_width()
			_check(w == 1024, "%s_%s: %d px zamiast 1024" % [n, k, w])

## Pola siatki drewna: {"turned" — trójkąty zwrócone do środka, "stretched" — UV nie w metrach, "across" — boki (normalna w poprzek `axis.call(i)`)
## ze słojami innymi niż wzdłuż belki, "n"}. `axis` zwraca kierunek belki wierzchołka albo Vector3.ZERO, gdy nie jest znany; `tol` — dopuszczalna
## różnica pola trójkąta na teksturze i w świecie.
func _grain(arr: Array, axis: Callable, tol := 0.03) -> Dictionary:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var cnt := idx.size() if not idx.is_empty() else v.size()
	var out := {"turned": 0, "stretched": 0, "across": 0, "n": cnt / 3}
	for t in range(0, cnt, 3):
		var i := idx[t] if not idx.is_empty() else t
		var j := idx[t + 1] if not idx.is_empty() else t + 1
		var k := idx[t + 2] if not idx.is_empty() else t + 2
		var e1 := v[j] - v[i]
		var e2 := v[k] - v[i]
		var g := e1.cross(e2)
		if g.length() < 1e-8:
			continue
		if g.dot(n[i] + n[j] + n[k]) >= 0.0:                  # Godot: przód to kolejność zgodna z ruchem wskazówek zegara
			out["turned"] += 1
		var d1 := uv[j] - uv[i]
		var d2 := uv[k] - uv[i]
		var det := d1.cross(d2)
		if absf(absf(det) - g.length()) > tol * g.length() + 1e-6:
			out["stretched"] += 1
			continue
		var along: Vector3 = axis.call(i)
		if along != Vector3.ZERO and absf(g.normalized().dot(along)) < 0.5:
			var dv := (e2 * d1.x - e1 * d2.x) / det              # kierunek rosnącego V (słoje tekstury `post`)
			if absf(dv.normalized().dot(along)) < 0.99:
				out["across"] += 1
	return out

## (2) Belki w trzech ustawieniach: słup, płatew, zastrzał.
func _check_timber() -> void:
	var xf := [Timber3D._span_box(Vector3.ZERO, Vector3(0.18, 3.0, 0.18)), Timber3D._span_box(Vector3(0, 3, 0), Vector3(4.0, 3.2, 0.16)),
			Timber3D._strut(Vector3(1, 0, 0), Vector3(2, 1, 0.3), 0.1), Timber3D._span_box(Vector3(5, 0, -1.2), Vector3(5.1, 0.12, 0.8))]
	var mesh := Timber3D.timber_mesh(xf)
	var arr := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var per := v.size() / xf.size()
	var g := _grain(arr, func(i: int) -> Vector3:
		var b: Basis = (xf[i / per] as Transform3D).basis
		var ax := [b.x, b.y, b.z]
		ax.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.length() > q.length())
		return (ax[0] as Vector3).normalized())
	_check(int(g["n"]) == xf.size() * 28, "belki: %d trójkątów zamiast %d" % [g["n"], xf.size() * 28])
	_check(int(g["turned"]) + int(g["stretched"]) + int(g["across"]) == 0, "belki: %d ścianek do środka, %d z rozciągniętą teksturą, %d ze słojami w poprzek" % [g["turned"], g["stretched"], g["across"]])
	_check(mesh.get_aabb().is_equal_approx(AABB(Vector3(0, 0, -1.2), Vector3(5.1, 3.2, 2.0)).merge(mesh.get_aabb())), "belki: siatka wystaje poza bryły belek")
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	_check(uv[0] != uv[per] and uv[per] != uv[per * 2], "belki: wszystkie z tego samego kawałka tekstury")
	var sides := {}
	for i in 12:                                             # dwanaście słupów: przesunięcie słojów w bok na metr, w obie strony
		var pu: PackedVector2Array = Timber3D.timber_mesh([Timber3D._span_box(Vector3(i, 0, 0), Vector3(i + 0.18, 5.0, 0.18))]).surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var run := (pu[3].x - pu[0].x) / (pu[3].y - pu[0].y)
		sides[signf(run)] = true
		_check(absf(run) > 0.05 and absf(run) < 0.12, "słup %d: słoje przesuwają się o %.3f m na metr" % [i, run])
	_check(sides.size() == 2, "słupy: słoje wszystkich skręcają w tę samą stronę")
	_check(Timber3D.timber_mesh([]) == null and Timber3D.timber_mesh([Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO)]) == null, "belki: pusta lista daje siatkę")
	var m := Timber3D.timber_material()
	_check(not m.uv1_triplanar and m.vertex_color_use_as_albedo and m.albedo_texture == Level3D.make_pbr("post", 0.9, Color.WHITE).albedo_texture, "belki: materiał w rzucie świata albo bez drewna `post`")

## (2) Pomosty z natury: deski, belki i zastrzały (walce o sześciu bokach) mają UV w metrach.
func _check_steps() -> void:
	var total := 0
	for id: String in CAMPAIGN:
		var c: Dictionary = (load("res://scripts/maps/%s.gd" % id) as GDScript).get_script_constant_map()
		if not c.has("STEPS"):
			continue
		var root := Node3D.new()
		Step3D.build(root, c["MAP"], c["STEPS"])
		var mi := root.find_child("Step_plank", true, false) as MeshInstance3D
		if mi != null:
			var mat := mi.get_active_material(0) as StandardMaterial3D
			_check(mat != null and not mat.uv1_triplanar and mat.vertex_color_use_as_albedo, "%s: deski pomostów w rzucie świata" % id)
			var g := _grain(mi.mesh.surface_get_arrays(0), func(_i: int) -> Vector3: return Vector3.ZERO, 0.08)
			_check(int(g["stretched"]) == 0, "%s: %d z %d trójkątów drewna pomostów z rozciągniętą teksturą" % [id, g["stretched"], g["n"]])
			total += int(g["n"])
		root.free()
	print("pomosty z natury: %d trójkątów drewna" % total)
	_check(total > 500, "pomosty z natury bez siatek drewna")

## (2) Gotowa mapa: belki są siatkami `build_timber`.
func _check_built() -> void:
	var want := {"z1_m1": ["ShelterTimber", "DeckTimber", "TowerTimber", "TowerSticks"], "z1_m2": ["DeckTimber"]}
	for id: String in want:
		var c: Dictionary = (load("res://scripts/maps/%s.gd" % id) as GDScript).get_script_constant_map()
		var rows: Array = c["MAP"]
		Shell3D.set_niches(Niches3D.cells(c.get("NICHES", [])), Niches3D.forest_holes(c.get("NICHES", [])))
		Shell3D.set_shells(c["FRONT"], rows)
		Level3D.set_skin({})
		var root := Node3D.new()
		Level3D.build_level(root, rows)
		if c.has("WATCHTOWER"):
			Watchtower3D.build(root, rows, c["WATCHTOWER"])
			var p := Watchtower3D.parts(rows, c["WATCHTOWER"])
			for k in ["rails", "ladders"]:
				_check((p[k] as Array).all(func(x: Transform3D) -> bool: return Watchtower3D.is_stick(x)), "strażnica: %s nie są listwami" % k)
			_check((p["floor"] as Array).any(func(x: Transform3D) -> bool: return not Watchtower3D.is_stick(x)), "strażnica: podłoga z desek uznana za listwy")
		for nm: String in want[id]:
			var mi := root.find_child(nm, true, false) as MeshInstance3D
			_check(mi != null and mi.mesh is ArrayMesh and (mi.material_override as StandardMaterial3D).vertex_color_use_as_albedo, "%s: brak belek %s" % [id, nm])
		root.free()
	for id: String in ["z1_m1", "z1_m2", "z1_m3", "z1_b1"]:       # nogi i konsole z danych stoją w zbudowanym świecie (1.7.944)
		var c: Dictionary = (load("res://scripts/maps/%s.gd" % id) as GDScript).get_script_constant_map()
		var rows: Array = c["MAP"]
		Shell3D.set_niches(Niches3D.cells(c.get("NICHES", [])), [])
		Shell3D.set_shells(c["FRONT"], rows)
		var root := Node3D.new()
		Deck3D._build_deck_supports(root, rows, StandardMaterial3D.new())
		var legs := Deck3D.deck_support_parts(rows)
		var wall := Deck3D.deck_bracket_parts(rows)
		var tm := root.get_node_or_null("DeckTimber") as MeshInstance3D
		var full := Timber3D.timber_mesh((legs["-"] as Array) + (wall["-"] as Array)) as ArrayMesh
		var got := (tm.mesh as ArrayMesh).surface_get_array_len(0) if tm != null else 0
		var need := full.surface_get_array_len(0) if full != null else 0
		_check(got == need and (id != "z1_b1" or got > 0), "%s: belki podpór pomostów mają %d wierzchołków zamiast %d" % [id, got, need])
		var steel := 0
		for mmi in root.get_children():
			if mmi is MultiMeshInstance3D:
				steel += (mmi as MultiMeshInstance3D).multimesh.instance_count
		_check(steel == (legs["="] as Array).size() + (wall["="] as Array).size(), "%s: stalowych części podpór %d zamiast %d" % [id, steel, (legs["="] as Array).size() + (wall["="] as Array).size()])
		root.free()

## (3) Strzałki.
func _check_arrows() -> void:
	var img := Image.load_from_file(ProjectSettings.globalize_path("res://art/world3d/decals/g_arrow.png"))
	# grot jest po tej stronie, po której farba sięga w pionie najszerzej
	var w := img.get_width()
	var spread := [0, 0]
	for x in range(0, w, 4):
		var lo := img.get_height()
		var hi := 0
		for y in img.get_height():
			if img.get_pixel(x, y).a > 0.5:
				lo = mini(lo, y)
				hi = maxi(hi, y)
		var s := 0 if x < w / 2 else 1
		spread[s] = maxi(spread[s], hi - lo)
	_check(int(spread[1]) > int(spread[0]) * 1.2, "obrazek strzałki nie wskazuje w prawo (rozpiętość %s)" % [spread])
	var maps := {}
	for id: String in CAMPAIGN:
		maps[id] = (load("res://scripts/maps/%s.gd" % id) as GDScript).get_script_constant_map()
	for q: Array in WAYS:
		var c: Dictionary = maps[q[0]]
		var got := Decal3D.way_dir(c["MAP"], Vector2(q[1], q[2]), int(c["UNDERGROUND_ROW"]))
		_check(got == float(q[3]), "%s kol. %d wiersz %d: przejście w stronę %+.0f zamiast %+.0f" % [q[0], q[1], q[2], got, q[3]])
	_check(Decal3D.way_dir([".....", "....."], Vector2(2, 1), -1) == 0.0, "mapa bez startu i wyjścia ma kierunek przejścia")
	var total := 0
	for id: String in maps:
		var c: Dictionary = maps[id]
		var under := int(c["UNDERGROUND_ROW"])
		for x: Transform3D in _arrows(id, c):
			total += 1
			var k := Vector2(snappedf(x.origin.x / Level3D.T - 0.5, 0.5), snappedf(-x.origin.y / Level3D.T - 0.5, 0.5))
			var way := Decal3D.way_dir(c["MAP"], k, under)
			_check(signf(x.basis.x.x) == way, "%s: strzałka kol. %.1f wiersz %.1f wskazuje pod prąd" % [id, k.x, k.y])
	print("strzałki na mapach kampanii: %d" % total)
	_check(total > 0, "żadna mapa kampanii nie ma strzałki")

## Strzałki mapy: na ścianach i na skale z modeli.
func _arrows(_id: String, c: Dictionary) -> Array:
	var out: Array = []
	Shell3D.set_niches(Niches3D.cells(c.get("NICHES", [])), Niches3D.forest_holes(c.get("NICHES", [])))
	Shell3D.set_shells(c["FRONT"], c["MAP"])
	Level3D.set_skin({})
	var spots := Decal3D.place_decals(c["MAP"], int(c["UNDERGROUND_ROW"]))
	for x: Transform3D in (spots["inst"] as Dictionary).get("g_arrow", []):
		out.append(x)
	for s: Array in spots["skin"]:
		if s[0] == "g_arrow":
			out.append(s[1])
	return out

## (4) Ślady po kulach.
func _check_shots() -> void:
	var counts := {}
	var same := true
	for i in 300:
		var k := Vector2i(7 + i * 3, 5 + i % 31)
		var wt := 3 if i % 3 > 0 else 2
		var ht := 3 if i % 2 == 0 else 2
		var a := Decal3D.wall_shots(k, wt, ht)
		same = same and a == Decal3D.wall_shots(k, wt, ht)
		counts[a.size()] = int(counts.get(a.size(), 0)) + 1
		_check(a.size() >= 3 and a.size() <= 12, "pole %s: %d trafień" % [k, a.size()])
		for p in a.size():
			var at: Vector2 = a[p][0]
			var size := float(a[p][1])
			_check(absf(at.x) <= float(wt) * Level3D.T * 0.5 - 0.15 and absf(at.y) <= float(ht) * Level3D.T * 0.5 - 0.15, "pole %s: trafienie %s poza polem" % [k, at])
			_check(size > 0.1 and size < 0.35, "pole %s: trafienie %.2f m" % [k, size])
			for q in p:
				_check(at.distance_to(a[q][0]) >= Decal3D.SHOT_GAP, "pole %s: dwa trafienia w jednym miejscu" % k)
	_check(same, "układ trafień zmienia się przy drugim wywołaniu")
	_check(counts.size() >= 5, "układy trafień są do siebie podobne (liczby: %s)" % [counts])
	_check(not ResourceLoader.exists(Decal3D.DECAL_DIR + "d_bullets.png"), "dawny obrazek śladów kul jest dalej w grze")
	for kind in ["concrete", "rock"]:
		for graze in [false, true]:
			var t := ImpactMarks.textures(ImpactMarks.hole_name(kind, graze, false, 0))
			_check(t.has("albedo") and t.has("normal") and t.has("orm"), "trafienie w %s (rykoszet: %s) bez kompletu tekstur" % [kind, graze])
	var shots := 0
	for id: String in CAMPAIGN + ["z1_hub"]:
		var c: Dictionary = (load("res://scripts/maps/%s.gd" % id) as GDScript).get_script_constant_map()
		Shell3D.set_niches(Niches3D.cells(c.get("NICHES", [])), Niches3D.forest_holes(c.get("NICHES", [])))
		Shell3D.set_shells(c["FRONT"], c["MAP"])
		Level3D.set_skin({})
		var spots: Array = Decal3D.place_decals(c["MAP"], int(c["UNDERGROUND_ROW"]))["shots"]
		shots += spots.size()
		if not spots.is_empty():
			var root := Node3D.new()
			Decal3D._build_shots(root, spots)
			_check(root.get_child_count() > 0 and root.get_children().all(func(n: Node) -> bool: return String(n.name).begins_with("Decals_shot_")), "%s: brak węzłów trafień" % id)
			root.free()
	print("pola po kulach na mapach: %d" % shots)
	_check(shots > 0, "na mapach nie ma śladów po kulach")

## (5) Mgła: dno lasu jak drzewa, osłabienie tylko pod niebem i tylko w deszczu.
func _check_fog() -> void:
	var c: Dictionary = (load("res://scripts/maps/z1_m1.gd") as GDScript).get_script_constant_map()
	Shell3D.set_shells(c["FRONT"], c["MAP"])
	var root := Node3D.new()
	Forest3D.build_forest_floor(root, c["MAP"])
	var fl := root.find_child("ForestFloor", true, false) as MeshInstance3D
	_check(fl != null and not (fl.material_override as BaseMaterial3D).disable_fog, "dno lasu bez mgły: w snopie latarki drzewa świecą na tle czarnego dna")
	var ed := root.find_child("ForestEdge", true, false) as MeshInstance3D
	_check(ed != null, "dno lasu kończy się kreską: brak pasa mgły na skraju")
	if fl != null and ed != null:
		var far := {}                                        # ostatni rząd dna: x → wysokość
		var last := (fl.mesh as ArrayMesh).get_aabb().position.z
		for p: Vector3 in fl.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			if absf(p.z - last) < 0.001:
				far[snappedf(p.x, 0.01)] = p.y
		var ea := ed.mesh.surface_get_arrays(0)
		var ev: PackedVector3Array = ea[Mesh.ARRAY_VERTEX]
		var ec: PackedColorArray = ea[Mesh.ARRAY_COLOR]
		var ei: PackedInt32Array = ea[Mesh.ARRAY_INDEX]
		var low := 0
		for i in ev.size():
			var h := ev[i].y - float(far.get(snappedf(ev[i].x, 0.01), INF))
			if absf(h) < 0.001 and absf(ev[i].z - last) < 0.001 and ec[i].a == 1.0:
				low += 1
			elif absf(h - Forest3D.FOREST_EDGE_M) < 0.001:
				_check(ec[i].a == 0.0, "pas mgły na skraju dna urywa się u góry (krycie %.2f)" % ec[i].a)
		_check(low == far.size(), "pas mgły na skraju dna: %d z %d wierzchołków stoi na dnie z pełnym kryciem" % [low, far.size()])
		_check((ev[ei[1]] - ev[ei[0]]).cross(ev[ei[2]] - ev[ei[0]]).z < 0.0, "pas mgły na skraju dna tyłem do kamery")
		var em := ed.material_override as StandardMaterial3D
		_check(em.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and not em.disable_fog and em.vertex_color_use_as_albedo
			and em.albedo_texture == (fl.material_override as StandardMaterial3D).albedo_texture and ed.layers == fl.layers, "pas mgły na skraju dna: inny materiał albo inne światła niż dno")
	root.free()
	_check(Atmos3D.FOG_VOLUME_SHADER.contains("uniform float open"), "shader mgły bez gęstości pod niebem")
	var v := (load("res://scripts/view3d_weather.gd") as GDScript).get_script_constant_map()      # dopiero tu: skrypt korzysta z autoloadów
	for id: String in v["HAZE_K"]:
		var k := float((v["FOG_OPEN"] as Dictionary).get(id, -1.0))
		_check(k > 0.0 and k <= 1.0, "pogoda %s: gęstość mgły pod niebem %.2f" % [id, k])
		_check((k < 1.0) == (v["RAIN_3D"] as Dictionary).has(id), "pogoda %s: osłabienie mgły pod niebem ma działać tylko w deszczu i burzy" % id)

## (9) Stopnie z kłód: [rozmiary biegów, biegów ze skarpą, rozmiary po zawale].
func _check_log_steps() -> void:
	var T := Level3D.T
	_check(LogStep3D.on(), "kłody: wyłączone bez --nologsteps")
	var want := {"z1_m1": [[5, 5, 11], 1, [5, 5]], "z1_m2": [[2, 2], 0, [2, 2]], "z1_m3": [[], 0, []], "z1_b1": [[], 0, []], "z1_hub": [[], 0, []]}
	var lv := load("res://scripts/level.gd") as GDScript
	for m: String in want:
		var cm: Dictionary = (load("res://scripts/maps/%s.gd" % m) as Script).get_script_constant_map()
		var rows: Array = cm["MAP"]
		Shell3D.set_niches({}, [])
		Shell3D.set_shells(cm["FRONT"], rows)
		var boxes := {}
		LogStep3D.prepare(rows, boxes)
		var fl: Array = LogStep3D.flights_now
		var sizes := fl.map(func(run: Array) -> int: return run.size())
		sizes.sort()
		var sloped := fl.filter(func(run: Array) -> bool: return LogStep3D.sloped(run)).size()
		_check(sizes == want[m][0] and sloped == int(want[m][1]), "%s: biegi stopni z kłód %s (ze skarpą %d) zamiast %s (%d)" % [m, sizes, sloped, want[m][0], want[m][1]])
		_check(Level3D.ground_lift.is_valid() == not fl.is_empty(), "%s: runo nad licem bez `ground_lift`" % m)
		var n := 0
		for run: Array in fl:
			for st: Dictionary in run:
				n += 1
				var at := Vector2i(st["c"], st["r"])
				var keep := Rect2(LogStep3D.CUT, 0.0, T - LogStep3D.CUT, T) if int(st["s"]) < 0 else Rect2(0.0, 0.0, T - LogStep3D.CUT, T)
				_check((boxes.get(at, []) as Array).size() == 1 and (boxes[at][0] as Rect2).is_equal_approx(keep), "%s: kafel stopnia %s: %s zamiast %s" % [m, at, boxes.get(at), keep])
				var under := at + Vector2i(0, 1)
				_check((boxes.get(under, []) as Array).size() == 1 and (boxes[under][0] as Rect2).is_equal_approx(Rect2(0.0, 0.0, T, T)), "%s: kafel pod stopniem %s: %s" % [m, under, boxes.get(under)])
		_check(boxes.size() == 2 * n, "%s: %d przyciętych kafli przy %d stopniach" % [m, boxes.size(), n])
		if not fl.is_empty():                                         # kafel już przycięty (np. pasem skały) traci tylko pas przy licu
			var st0: Dictionary = fl[0][0]
			var at0 := Vector2i(st0["c"], st0["r"])
			var pre := {at0: [Rect2(0.0, 0.5 * T, T, 0.5 * T)] as Array[Rect2]}
			LogStep3D.prepare(rows, pre)
			var k0 := Rect2(LogStep3D.CUT, 0.5 * T, T - LogStep3D.CUT, 0.5 * T) if int(st0["s"]) < 0 else Rect2(0.0, 0.5 * T, T - LogStep3D.CUT, 0.5 * T)
			_check((pre[at0] as Array).size() == 1 and (pre[at0][0] as Rect2).is_equal_approx(k0), "%s: przycięty kafel stopnia %s: %s zamiast %s" % [m, at0, pre[at0], k0])
			LogStep3D.prepare(rows, {})
		var root := Node3D.new()
		LogStep3D.build(root, rows)
		var top := root.get_node_or_null("LogSteps")
		_check((top != null) == not fl.is_empty() and root.get_child_count() == (1 if top != null else 0), "%s: węzeł LogSteps" % m)
		if top != null:
			_check(top.get_child_count() == fl.size() + sloped, "%s: %d węzłów stopni przy %d biegach i %d skarpach" % [m, top.get_child_count(), fl.size(), sloped])
			for i in fl.size():
				_check_log_run(m, fl[i], top.get_node_or_null("Logs_%d" % i) as MeshInstance3D, top.get_node_or_null("Slope_%d" % i) as MeshInstance3D)
			_check_lift(m, fl)
			_check_grass(m, rows)
		root.free()
		var falls: Array = cm.get("COLLAPSE", [])
		if not falls.is_empty():                                      # po zawale: rampa 1.1 zasypana, wały zostają
			LogStep3D.prepare(lv.call("blocked_rows", rows, falls), {})
			var sa := LogStep3D.flights_now.map(func(run: Array) -> int: return run.size())
			sa.sort()
			_check(sa == want[m][2], "%s po zawale: biegi %s zamiast %s" % [m, sa, want[m][2]])
		LogStep3D.prepare([], {})
		_check(not Level3D.ground_lift.is_valid() and LogStep3D.flights_now.is_empty(), "%s: stopnie zostały po pustej mapie" % m)
	Shell3D.set_shells([], [])

## Kłody, paliki i skarpa jednego biegu.
func _check_log_run(m: String, run: Array, logs: MeshInstance3D, slope: MeshInstance3D) -> void:
	var T := Level3D.T
	var tag := "%s: bieg od %d,%d" % [m, int(run[0]["c"]), int(run[0]["r"])]
	_check(logs != null and logs.mesh != null and logs.mesh.get_surface_count() == 3, "%s: siatka kłód" % tag)
	_check((slope != null) == LogStep3D.sloped(run), "%s: skarpa %s" % [tag, slope != null])
	if logs == null or logs.mesh == null or logs.mesh.get_surface_count() != 3:
		return
	for k in 3:
		var mat := logs.mesh.surface_get_material(k)
		_check(mat != null and mat.next_pass == Level3D.wet_pass(), "%s: powierzchnia %d bez mokrego przebiegu" % [tag, k])
	var s := float(int(run[0]["s"]))
	var bad := PackedStringArray()
	for lv: Array in LogStep3D._logs:                                 # warianty kłody: kora normalnymi od osi, krążki przodem na zewnątrz
		var la := (lv[0] as Mesh).surface_get_arrays(0)
		var inward := 0
		for i in (la[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
			var q: Vector3 = la[Mesh.ARRAY_VERTEX][i]
			if (la[Mesh.ARRAY_NORMAL][i] as Vector3).dot(Vector3(q.x, q.y, 0.0)) <= 0.0:
				inward += 1
		var ca := (lv[0] as Mesh).surface_get_arrays(1)
		var zc: PackedVector3Array = ca[Mesh.ARRAY_VERTEX]
		var backs := 0
		for i in zc.size():
			var nz := (ca[Mesh.ARRAY_NORMAL][i] as Vector3).z
			if zc[i].z < -0.5:                                          # tył: normalna w −z
				backs += 1
				if nz >= 0.0:
					inward += 1
			elif nz <= 0.0:                                             # przód: normalna w +z
				inward += 1
		_check(backs > 0, "%s: wariant kłody bez tylnego krążka" % tag)
		_check(inward == 0, "%s: wariant kłody: %d normalnych do środka" % [tag, inward])
	for k in 3:
		var arr := logs.mesh.surface_get_arrays(k)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx := _tri_idx(arr)
		for i in v.size():
			var p := v[i]
			var st: Dictionary = {}                                 # stopień, przy którego licu leży punkt
			for q: Dictionary in run:
				var d := (p.x - LogStep3D.face(q)) * -s
				if d > -0.15 and d < 0.4 and p.y < LogStep3D.top_of(q) + 0.1 and p.y > LogStep3D.top_of(q) - T - 0.4:
					st = q
			if st.is_empty():
				bad.append("wierzchołek %s z dala od lic" % p)
				continue
			var top := LogStep3D.top_of(st)
			var d2 := (p.x - LogStep3D.face(st)) * -s
			if k < 2:                                                  # kłody: nie wyżej niż wierzch, przy licu, nie przed przekrojem
				if p.y > top + 0.001 or p.y < top - T - 0.04 or d2 < -0.03 or d2 > 0.3 or p.z > Level3D.DEPTH_FRONT + LogStep3D.FRONT.y + 0.006 or p.z < LogStep3D.Z_BACK - 0.03:
					bad.append("kłoda %s przy stopniu %d,%d" % [p, int(st["c"]), int(st["r"])])
			elif absf(p.z) < LogStep3D.LANE or p.y > top - 0.03:       # paliki: poza pasem chodu i pod wierzchem
				bad.append("palik %s przy stopniu %d,%d" % [p, int(st["c"]), int(st["r"])])
		var flip := 0
		for t in range(0, idx.size(), 3):                                # przód ścianki zgodnie z ruchem wskazówek zegara (Godot): (b−a)×(c−a) przeciwnie do normalnej
			var a := v[idx[t]]
			var g := (v[idx[t + 1]] - a).cross(v[idx[t + 2]] - a)
			if g.length_squared() > 1e-12 and g.dot(nr[idx[t]] + nr[idx[t + 1]] + nr[idx[t + 2]]) > 0.0:
				flip += 1
		_check(flip == 0, "%s: powierzchnia %d: %d z %d trójkątów odwróconych" % [tag, k, flip, idx.size() / 3])
	_check(bad.is_empty(), "%s: %d złych wierzchołków, np. %s" % [tag, bad.size(), ", ".join(bad.slice(0, 3))])
	if slope == null:
		return
	var sl := LogStep3D._slope_of(run)
	var arr := slope.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx := _tri_idx(arr)
	var t: PackedFloat32Array = sl["t"]
	var lane := 0
	for p in v:                                                        # w pasie gry skarpa pod wierzchem; nigdzie pod gruntem ani ponad bieg
		var tr := maxf(LogStep3D._tread(sl, -s * p.x), LogStep3D._tread(sl, -s * p.x + 0.005))   # ścianka na skoku wierzchu: wyższy stopień
		if p.z > LogStep3D.SLOPE_Z.y - 0.001 and p.y > tr + 0.001:
			lane += 1
		_check(p.z >= LogStep3D.SLOPE_Z.x - 0.001 and p.z <= LogStep3D.SLOPE_Z.y + 0.001 and p.y > float(sl["g"]) - LogStep3D.SLOPE_NOISE - LogStep3D.SINK - 0.01 and p.y < t[t.size() - 1] + LogStep3D.SLOPE_NOISE + 0.05,
				"%s: skarpa w %s" % [tag, p])
		if _fail > 20:
			return
	_check(lane == 0, "%s: %d punktów skarpy nad wierzchem w pasie gry" % [tag, lane])
	var flip := 0
	for k in range(0, idx.size(), 3):
		var a := v[idx[k]]
		var g := (v[idx[k + 1]] - a).cross(v[idx[k + 2]] - a)
		if g.length_squared() > 1e-12 and g.dot(nr[idx[k]] + nr[idx[k + 1]] + nr[idx[k + 2]]) > 0.0:
			flip += 1
	_check(flip == 0, "%s: skarpa: %d z %d trójkątów odwróconych" % [tag, flip, idx.size() / 3])
	_check(slope.material_override != null, "%s: skarpa bez materiału gruntu" % tag)

## Indeksy trójkątów powierzchni (bez tablicy indeksów — wierzchołki po kolei).
func _tri_idx(arr: Array) -> PackedInt32Array:
	if arr[Mesh.ARRAY_INDEX] != null:
		return arr[Mesh.ARRAY_INDEX]
	var out := PackedInt32Array()
	for i in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
		out.append(i)
	return out

## `lift`: −1 nad licem (na wysokości stopnia), na innym piętrze bez zmian, na skarpie w głębi wyżej, w pasie gry nie.
func _check_lift(m: String, fl: Array) -> void:
	for run: Array in fl:
		var st: Dictionary = run[run.size() >> 1]
		var f := LogStep3D.face(st)
		var s := float(int(st["s"]))
		var y := LogStep3D.top_of(st)
		var at := "%s: stopień %d,%d" % [m, int(st["c"]), int(st["r"])]
		_check(LogStep3D.lift(f - s * 0.05, y, -1.5) < 0.0 and LogStep3D.lift(f - s * (LogStep3D.CUT + 0.04), y, 0.0) < 0.0, "%s: runo nad licem" % at)
		_check(LogStep3D.lift(f - s * 0.05, y + 3.0 * Level3D.T, 0.0) >= 0.0, "%s: lico chowa runo piętro wyżej" % at)
		for dy: float in [3.0 * Level3D.T, -3.0 * Level3D.T]:          # w głębi, gdzie skarpa podnosi: inne piętro w tych kolumnach bez zmian
			_check(LogStep3D.lift(f - s * 0.6, y + dy, -1.6) == 0.0, "%s: skarpa podnosi runo piętro %s" % [at, "wyżej" if dy > 0.0 else "niżej"])
		_check(LogStep3D.lift(f - s * 0.25, y, 1.1, Level3D.GROUND_EDGE_SKIP) < 0.0 and LogStep3D.lift(f - s * 0.4, y, 1.1, Level3D.GROUND_EDGE_SKIP) >= 0.0,
				"%s: krawędź przekroju przy licu" % at)
		_check(LogStep3D.lift(f - s * 0.6, y, 0.0) == 0.0, "%s: runo w pasie gry podniesione" % at)
		var up := LogStep3D.lift(f - s * 0.6, y, -1.6)
		_check((up > 0.05) == LogStep3D.sloped(run) and up >= 0.0, "%s: skarpa w głębi podnosi runo o %.2f m" % [at, up])

## Runo i krawędź przekroju z `ground_lift` i bez: nic nad licem, reszta na tych samych miejscach w x i z, najwyżej wyżej.
func _check_grass(m: String, rows: Array) -> void:
	var lift := Level3D.ground_lift
	var got := {}
	for with_lift: bool in [false, true]:
		Level3D.ground_lift = lift if with_lift else Callable()
		var root := Node3D.new()
		Forest3D.build_undergrowth(root, rows)
		Forest3D.build_front_edge(root, rows)
		var pts: Array = []
		for mmi in root.get_children():
			if mmi is MultiMeshInstance3D:
				for x: Transform3D in Forest3D.multimesh_xforms((mmi as MultiMeshInstance3D).multimesh):
					pts.append([String(mmi.name), x.origin, x.basis])
		got[with_lift] = pts
		root.free()
	Level3D.ground_lift = lift
	var base := {}
	for e: Array in got[false]:
		var p: Vector3 = e[1]
		base["%s|%.4f|%.4f" % [e[0], p.x, p.z]] = p.y
	var moved := 0
	var lifted := 0
	var stray := 0
	var over := 0
	for e: Array in got[true]:
		var p: Vector3 = e[1]
		var k := "%s|%.4f|%.4f" % [e[0], p.x, p.z]
		var roots := String(e[0]).contains("roots")
		if not base.has(k) or float(base[k]) > p.y + 0.0005:
			moved += 1
		elif p.y > float(base[k]) + 0.0005:
			lifted += 1
			if not _on_slope(p.x, float(base[k])):
				stray += 1
		for run: Array in LogStep3D.flights_now:
			for st: Dictionary in run:
				var d := (p.x - LogStep3D.face(st)) * -float(int(st["s"]))
				if roots:                                               # korzenie: cała szerokość czworokąta z dala od krążków kłód
					var hw := (e[2] as Basis).x.length() * 0.5
					if d + hw > -0.02 and d - hw < LogStep3D.AXIS + LogStep3D.R + 0.01 and absf(p.y - LogStep3D.top_of(st)) < 0.2:
						over += 1
				elif d > 0.0 and d < LogStep3D.CUT and absf(p.y - LogStep3D.top_of(st)) < 0.08 and p.z > -2.0:
					over += 1
	var gone: int = (got[false] as Array).size() - (got[true] as Array).size()
	_check(moved == 0 and over == 0 and stray == 0 and gone > 0, "%s: runo przy stopniach: przesunięte %d, nad licem %d, podniesione poza skarpą %d, pominięte %d, podniesione %d" % [m, moved, over, stray, gone, lifted])
	print("%s: runo przy stopniach z kłód: pominięte %d z %d, podniesione na skarpie %d" % [m, gone, (got[false] as Array).size(), lifted])

## Kępa z wierzchu kafla (przed podniesieniem: `y0`, do 0,45 m niżej przy paprociach) w x stoi na wierzchu pod skarpą któregoś biegu.
func _on_slope(x: float, y0: float) -> bool:
	for run: Array in LogStep3D.flights_now:
		var sl := LogStep3D._slope_of(run)
		if sl.is_empty():
			continue
		var u := -float(sl["s"]) * x
		var tr := LogStep3D._tread(sl, u)
		if u > float(sl["ua"]) and u < float(sl["ub"]) and y0 <= tr + 0.001 and y0 >= tr - 0.45:
			return true
	return false

## (10) Podpory pomostów i wiat (1.7.938): zastrzał kończy się w oczepie, dołem w nodze, oczep pod tylną krawędzią pokładu, podkładka
## na suchym gruncie, w cieczy noga pod dnem niecki i bez podkładki, nic nowego w pasie gry.
func _check_supports() -> void:
	var T := Level3D.T
	Level3D.set_steps({}, {}, {})
	Timber3D.tower_skip = Rect2i()
	Shell3D.set_niches({}, [])
	Shell3D.rock_rects = []
	for ch: String in ["-", "="]:                                   # (10a) pomost na gruncie i nad wodą
		var rows := ["..........", ".." + ch.repeat(5) + "...", "..........", "..........", "..........", "#####~~~##", "##########"]
		Shell3D.set_shells([], rows)
		var p := Deck3D.deck_support_parts(rows)
		_check((p["caps"] as Array).size() == 1 and (p["knees"] as Array).size() == 2 and (p["feet"] as Array).size() == 1 and (p["legs"] as Array).size() == 2,
				"podpory %s: oczepów %d, zastrzałów %d, podkładek %d, nóg %d zamiast 1, 2, 1, 2" % [ch, (p["caps"] as Array).size(), (p["knees"] as Array).size(), (p["feet"] as Array).size(), (p["legs"] as Array).size()])
		_check_deck_parts("pomost %s" % ch, rows, p)
		for l: Array in p["legs"]:
			var post: Transform3D = l[0]
			if String(l[2]) == "~":
				_check(post.origin.y - post.basis.y.length() * 0.5 <= float(l[1]) - float(Timber3D.LIQUID_POST_SINK["~"]) + 0.001, "pomost %s: noga w wodzie kończy się nad dnem niecki" % ch)
	for m: String in ["z1_m1", "z1_m3"]:                             # (10b) jak w grze (`view3d.gd` `_level_step`)
		var cm: Dictionary = (load("res://scripts/maps/%s.gd" % m) as Script).get_script_constant_map()
		var rows: Array = cm["MAP"]
		Shell3D.set_shells(cm["FRONT"], rows)
		var nat: Array = cm.get("STEPS", [])
		Level3D.set_steps(Step3D.cells(rows, nat), Step3D.hidden_posts(rows, nat), Step3D.trunk_cells(rows, nat))
		var wt: Dictionary = cm.get("WATCHTOWER", {})
		Timber3D.tower_skip = Watchtower3D.rect(wt) if not wt.is_empty() else Rect2i()
		var p := Deck3D.deck_support_parts(rows)
		_check_deck_parts(m, rows, p)
		var tall := 0
		var braced := {}
		for k: Array in p["knees"]:
			braced[k[1]] = true
		for l: Array in p["legs"]:
			var post: Transform3D = l[0]
			if post.origin.y + post.basis.y.length() * 0.5 - float(l[1]) > Deck3D.DECK_KNEE_FROM:
				tall += 1
				_check(braced.has(post), "%s: noga w %.1f m bez zastrzału" % [m, post.origin.x])
		print("%s: podpory pomostów: oczepów %d, nóg %d (wysokich %d), zastrzałów %d, podkładek %d" % [m, (p["caps"] as Array).size(), (p["legs"] as Array).size(), tall, (p["knees"] as Array).size(), (p["feet"] as Array).size()])
		if m == "z1_m1":
			_check((p["caps"] as Array).size() == 7 and (p["knees"] as Array).size() >= 16 and (p["feet"] as Array).size() >= 15, "z1_m1: podpory pomostów 1.1 zniknęły")
	Level3D.set_steps({}, {}, {})
	Timber3D.tower_skip = Rect2i()
	var cm2: Dictionary = (load("res://scripts/maps/z1_m2.gd") as Script).get_script_constant_map()   # (10c) wiata 1.2
	var rows2: Array = cm2["MAP"]
	Shell3D.set_shells(cm2["FRONT"], rows2)
	var sheds := 0
	for run: Dictionary in Timber3D.roof_runs(rows2):
		if bool(run["steel"]) or (run["posts"] as Array).is_empty():
			continue
		sheds += 1
		var sp := Timber3D.shed_posts(rows2, run, 0.18)
		var xr := Timber3D.roof_x(rows2, run)
		var y_bot := -float(int(run["r"]) + 1) * T
		var caps := {}
		for pz: float in [Level3D.POST_Z, Timber3D.ROOF_POST_FRONT]:
			caps[pz] = Timber3D._span_box(Vector3(xr.x + 0.05, y_bot, pz - Timber3D.ROOF_POST * 0.5), Vector3(xr.y - 0.05, y_bot + 0.18 * 1.4, pz + Timber3D.ROOF_POST * 0.5))
		for k: Array in sp["knees"]:
			var kn: Transform3D = k[0]
			var post: Transform3D = k[1]
			_check(_ends_in(kn, 0.5, caps[Level3D.POST_Z if absf(post.origin.z - Level3D.POST_Z) < 0.01 else Timber3D.ROOF_POST_FRONT]) and _ends_in(kn, -0.5, post), "wiata %d: zastrzał w %.1f m nie kończy się w oczepie i słupie" % [int(run["c0"]), kn.origin.x])
		for l: Array in sp["posts"]:
			var post: Transform3D = l[0]
			var bot := post.origin.y - post.basis.y.length() * 0.5
			if Timber3D.LIQUID_POST_SINK.has(l[2]):
				_check(bot <= float(l[1]) - float(Timber3D.LIQUID_POST_SINK[l[2]]) + 0.001, "wiata: słup w „%s” kończy się nad dnem niecki" % l[2])
		for f: Array in sp["feet"]:
			var ab := _box_aabb(f[0])
			_check(ab.end.z < Level3D.DEPTH_FRONT and (ab.position.z >= Step3D.STRIP or ab.end.z <= -Step3D.STRIP) and ab.end.y > float(f[2]) and ab.end.y <= float(f[2]) + 0.12 and ab.position.y < float(f[2]),
					"wiata: podwalina %s poza miejscem" % ab)
		print("z1_m2: wiata od %d: słupów %d, zastrzałów %d, podwalin %d" % [int(run["c0"]), (sp["posts"] as Array).size(), (sp["knees"] as Array).size(), (sp["feet"] as Array).size()])
		_check((sp["knees"] as Array).size() == 20 and (sp["feet"] as Array).size() == 2, "z1_m2: wiata: %d zastrzałów i %d podwalin zamiast 20 i 2" % [(sp["knees"] as Array).size(), (sp["feet"] as Array).size()])
	_check(sheds == 1, "z1_m2: %d drewnianych wiat zamiast 1" % sheds)

## Oczepy, zastrzały, podkładki i nogi z `Deck3D.deck_support_parts`.
func _check_deck_parts(tag: String, rows: Array, p: Dictionary) -> void:
	for k: Array in p["knees"]:
		var kn: Transform3D = k[0]
		_check(_ends_in(kn, 0.5, k[2]) and _ends_in(kn, -0.5, k[1]), "%s: zastrzał w %.1f m nie kończy się w oczepie i nodze" % [tag, kn.origin.x])
		_check(absf(kn.basis.y.x) >= Timber3D.KNEE_MIN - 0.001, "%s: zastrzał w %.1f m krótszy niż KNEE_MIN" % [tag, kn.origin.x])
	for c: Array in p["caps"]:
		var ab := _box_aabb(c[0])
		var d: Dictionary = c[1]
		var under: float = -float(int(d["r"])) * Level3D.T - float(Level3D.DECK_H[d["ch"]]) * Level3D.T + 0.01
		_check(ab.end.y >= under - 0.011 and ab.end.y <= under + 0.001 and ab.end.z >= -Level3D.deck_half(d["ch"]), "%s: oczep %s nie pod tylną krawędzią pokładu" % [tag, ab])
	for f: Array in p["feet"]:
		var ab := _box_aabb(f[0])
		var gy: float = f[2]
		_check(ab.position.y < gy and ab.end.y > gy and ab.end.y <= gy + 0.12, "%s: podkładka %s nie na gruncie" % [tag, ab])
	for key: String in ["caps", "knees", "feet"]:
		for e: Array in p[key]:
			var ab := _box_aabb(e[0])
			_check(ab.position.z >= Step3D.STRIP or ab.end.z <= -Step3D.STRIP, "%s: %s %s w pasie gry" % [tag, key, ab])
	for l: Array in p["legs"]:
		var post: Transform3D = l[0]
		if not Timber3D.LIQUID_POST_SINK.has(l[2]) and Level3D.is_solid_ch(l[2]):
			_check(p["feet"].any(func(f: Array) -> bool: return f[1] == post), "%s: noga w %.1f m na gruncie bez podkładki" % [tag, post.origin.x])

## (13) Deski, konsole i paski pomostów (1.7.944).
func _check_decks() -> void:
	var T := Level3D.T
	for n: int in [1, 3, 11]:                                        # (13a) pokład z desek
		var p := Deck3D.plank_deck_parts(5, 10, 10 + n)
		var top := -5.0 * T + 0.01
		var x := 10.0 * T
		for q: Transform3D in p["planks"]:
			var ab := _box_aabb(q)
			_check(ab.position.x - x < Deck3D.PLANK_GAP.y + 0.001 and ab.size.x > 0.12, "deski: szczelina %.3f m, deska %.3f m" % [ab.position.x - x, ab.size.x])
			_check(ab.end.y <= top + 0.0001 and ab.end.y >= top - Deck3D.PLANK_DROP - 0.0001 and is_equal_approx(ab.size.y, Deck3D.PLANK_T), "deski: wierzch %.3f m pod pokładem" % (top - ab.end.y))
			_check(ab.end.z <= Step3D.RADIO_EDGE_Z and ab.end.z >= Step3D.RADIO_EDGE_Z - 0.025 and ab.position.z >= -Level3D.deck_half("-") - 0.001, "deski: z %.3f…%.3f, chwyt %.2f" % [ab.position.z, ab.end.z, Step3D.RADIO_EDGE_Z])
			x = ab.end.x
		_check(absf(x - float(10 + n) * T) < Deck3D.PLANK_GAP.y, "deski: ciąg %d kafli kończy się w %.3f m" % [n, x])
		_check((p["joists"] as Array).size() == 2, "deski: %d legarów" % (p["joists"] as Array).size())
		for q: Transform3D in p["joists"]:
			var ab := _box_aabb(q)
			_check(absf(ab.position.y - (top - float(Level3D.DECK_H["-"]) * T)) < 0.001 and ab.end.y <= top - Deck3D.PLANK_T + 0.001 and ab.end.z < 0.5 and ab.size.x > float(n) * T - 0.05, "deski: legar %s poza pokładem" % ab)
	for m: String in ["z1_hub"] + CAMPAIGN:                          # (13b) podpory na mapach, przygotowanych jak w grze
		var cm: Dictionary = (load("res://scripts/maps/%s.gd" % m) as Script).get_script_constant_map()
		var rows: Array = Level3D.sky_edges(cm["MAP"])
		var front: Array = cm.get("FRONT", [])
		Shell3D.set_niches(Niches3D.cells(cm.get("NICHES", [])), [])
		Shell3D.set_shells(front, rows)
		Rockskin3D.prepare(rows, front, cm.get("DIGS", []), cm.get("COLLAPSE", []))
		Level3D.set_skin(Rockskin3D.cells(front, rows))
		var nat: Array = cm.get("STEPS", [])
		Level3D.set_steps(Step3D.cells(rows, nat), Step3D.hidden_posts(rows, nat), Step3D.trunk_cells(rows, nat))
		var wt: Dictionary = cm.get("WATCHTOWER", {})
		Timber3D.tower_skip = Watchtower3D.rect(wt) if not wt.is_empty() else Rect2i()
		var bp := Deck3D.deck_bracket_parts(rows)
		var at := {}                                                  # wiersz → kolumny z nogą albo konsolą
		for e: Array in bp["list"]:
			var b: Dictionary = e[2]
			(at.get_or_add(int(b["r"]), []) as Array).append(int(b["c"]))
			_check_bracket(m, e)
		var rock := 0
		for e: Array in bp["list"]:
			rock += int(Level3D.skin_cells.has(Vector2i(int(e[2]["c"]), int(e[2]["r"]))))
		for d: Dictionary in Deck3D.deck_supports(rows):
			for l: Dictionary in d["legs"]:
				if String(l["kind"]) != "":
					(at.get_or_add(int(d["r"]), []) as Array).append(int(l["c"]))
				if String(l["kind"]) == "hang" and Shell3D.bld_cells.has(Vector2i(int(l["c"]), int(l["to"]))):     # dach budynku 3D: płatwie na granicach kafli
					_check(absf(float(l["x"]) / T - roundf(float(l["x"]) / T)) < 0.05, "%s: pręt pomostu w wierszu %d, kol. %d wisi między płatwiami" % [m, int(d["r"]), int(l["c"])])
		var decks := 0
		for r in rows.size():
			var c := 0
			while c < (rows[r] as String).length():
				var ch := Level3D._ch(rows, c, r)
				if not Level3D.DECK_H.has(ch):
					c += 1
					continue
				var c0 := c
				while Level3D._ch(rows, c, r) == ch:
					c += 1
				var k0 := Vector2i(c0, r)
				if Level3D.step_cells.has(k0) or Timber3D.tower_skip.has_point(k0) or (ch == "=" and Shell3D.bld_back.has(k0)):
					continue                                          # pomost z natury, strażnica, krata do ściany budynku
				decks += 1
				var sup: Array = (at.get(r, []) as Array).filter(func(k: int) -> bool: return k >= c0 and k < c)
				if Deck3D._deck_end_held(rows, c0 - 1, r):
					sup.append(c0)
				if Deck3D._deck_end_held(rows, c, r):
					sup.append(c - 1)
				for k in range(c0, c):
					var below := Level3D._ch(rows, k, r + 1)
					if Level3D._ch(rows, k, r - 1) == "w" or below == "w" or Level3D.is_solid_ch(below):     # słup albo grunt wprost pod pokładem
						sup.append(k)
				sup.sort()
				var tag := "%s: pomost „%s” w wierszu %d, kol. %d–%d" % [m, ch, r, c0, c - 1]
				_check(not sup.is_empty(), "%s bez podpory" % tag)
				if sup.is_empty():
					continue
				_check(int(sup[0]) - c0 <= 2 and c - 1 - int(sup[-1]) <= 2, "%s: koniec bez podpory (podpory %s)" % [tag, sup])
				for i in range(1, sup.size()):
					_check(int(sup[i]) - int(sup[i - 1]) <= Deck3D.DECK_LEG_EVERY + 1, "%s: przęsło %d–%d bez podpory" % [tag, sup[i - 1], sup[i]])
		print("%s: pomostów poza stopniami z natury %d, konsol %d (przy skale z modeli %d)" % [m, decks, (bp["list"] as Array).size(), rock])
		if m == "z1_m1" or m == "z1_m2":
			_check(rock > 20, "%s: konsole przy skale z modeli zniknęły (%d)" % [m, rock])
		if m == "z1_m3":                                              # hala Żyły: mur szczytowy stoi 0,9 m za końcem pomostu, więc pomosty mają nogi na obu końcach
			for q: Array in [[18, 165, 170], [18, 185, 189], [22, 165, 171], [22, 183, 189]]:
				var legs: Array = at.get(q[0], [])
				_check(legs.has(q[1]) and legs.has(q[2]), "z1_m3: pomost w wierszu %d, kol. %d–%d bez nogi przy murze (%s)" % [q[0], q[1], q[2], legs])
		if m == "z1_b1":
			_check((bp["list"] as Array).size() >= 10, "z1_b1: konsole pomostów z desek zniknęły")
	Level3D.set_steps({}, {}, {})
	Timber3D.tower_skip = Rect2i()
	Level3D.set_skin({})
	Shell3D.set_niches({}, [])
	for key: String in ["hazard", "hazard_dark"]:                    # (13c) paski krawędzi
		_check(not (Step3D._mat(key) as StandardMaterial3D).emission_enabled, "paski pomostów: %s świeci w ciemności" % key)

## Konsola: belka od przodu pokładu w głąb ściany, zastrzał górą w belce, dołem przy ścianie, w całości za pasem chodu.
func _check_bracket(m: String, e: Array) -> void:
	var b: Dictionary = e[2]
	var tag := "%s: konsola w wierszu %d, kol. %d" % [m, int(b["r"]), int(b["c"])]
	var beam := _box_aabb(e[0])
	var strut: Transform3D = e[1]
	var under: float = -float(int(b["r"])) * Level3D.T - float(Level3D.DECK_H[b["ch"]]) * Level3D.T + 0.01
	var rock := Level3D.skin_cells.has(Vector2i(int(b["c"]), int(b["r"]))) or Level3D.skin_cells.has(Vector2i(int(b["c"]), int(b["r"]) + 1))
	var back := Level3D.SKIN_RIB_BACK if rock else -Level3D.DEPTH_BACK      # skała z modeli leży głębiej niż płyty ściany
	_check(beam.position.z <= back + 0.001 and beam.end.z > Step3D.STRIP * 0.8 and beam.end.z < Level3D.deck_half(b["ch"]) and absf(beam.end.y - under) < 0.01, "%s: belka %s nie pod pokładem" % [tag, beam])
	var a := strut.origin + strut.basis.y * 0.5
	var z := strut.origin - strut.basis.y * 0.5
	var hi := a if a.y > z.y else z
	var lo := z if a.y > z.y else a
	_check(beam.grow(0.002).has_point(hi), "%s: zastrzał kończy się poza belką" % tag)
	_check(lo.z < (Deck3D.BRACKET_ROCK_Z if rock else Deck3D.BRACKET_FACE_Z) and lo.y < hi.y - 0.5, "%s: zastrzał nie dochodzi do ściany (z %.2f)" % [tag, lo.z])
	_check(_box_aabb(strut).end.z <= -Step3D.STRIP, "%s: zastrzał w pasie chodu" % tag)

## (13d) Woda: odbicie i kręgi tylko w wodzie, bez własnego światła, płaszczyzna odbicia wg miejsca.
func _check_water() -> void:
	var wet := Liquid3D.liquid_top_code(true)
	var rest := Liquid3D.liquid_top_code(false)
	_check(wet.contains("hint_screen_texture") and not rest.contains("hint_screen_texture"), "woda: kopia ekranu nie tylko w wodzie")
	for code: String in [wet, rest]:
		_check(not code.contains("//WATER") and not code.contains("WAKES_C") and not code.contains("WAKE_LIFE_C") and not code.contains("MIRROR_K_C"), "woda: nie podstawiony znacznik w shaderze")
		var lines := Array(code.split("\n")).filter(func(l: String) -> bool: return l.contains("EMISSION"))
		_check(lines.size() == 2 and lines.all(func(l: String) -> bool: return l.strip_edges().begins_with("EMISSION = mirror_at(") and not l.contains("+")), "woda: tafla świeci czymś innym niż odbiciem (GDD §8.3)")
	var ret := Array(wet.get_slice("vec3 mirror_at(", 1).get_slice("\n}", 0).split("\n")).filter(func(l: String) -> bool: return l.contains("return"))
	_check(ret.size() == 1 and String(ret[0]).strip_edges().begins_with("return textureLod(screen_tex") and not String(ret[0]).contains("+"), "woda: odbicie z dodanym światłem")
	for id: String in ["z1_m1", "z1_m2", "z1_m3", "z1_b1"]:       # tafle zbudowane jak w grze: shader, płaszczyzna odbicia i wiatr
		var cm: Dictionary = (load("res://scripts/maps/%s.gd" % id) as Script).get_script_constant_map()
		var rows: Array = Level3D.sky_edges(cm["MAP"])
		Shell3D.set_niches(Niches3D.cells(cm.get("NICHES", [])), [])
		Shell3D.set_shells(cm.get("FRONT", []), rows)
		var root := Node3D.new()
		Liquid3D.build_liquids(root, rows)
		var n := {"~": 0, "m": 0, "O": 0}
		for mi in root.get_children():
			var nm := String(mi.name).split("_")
			if nm.size() < 4 or nm[0] != "LiquidTop":
				continue
			n[nm[1]] += 1
			var sm := (mi as MeshInstance3D).material_override as ShaderMaterial
			var water := nm[1] == "~"
			_check(sm.shader.code.contains("hint_screen_texture") == water, "%s: %s ze złym shaderem" % [id, mi.name])
			if water:
				var c := int(nm[2])
				var r := int(nm[3])
				while Level3D._ch(rows, c, r) != "~":                    # nazwa podaje początek ciągu; pierwszy kafel bywa brzegiem
					c += 1
				var mz: float = sm.get_shader_parameter("mirror_z")
				var in_room: bool = mz == Liquid3D.MIRROR_WALL
				_check((in_room or mz == Liquid3D.MIRROR_OPEN) and (float(sm.get_shader_parameter("wind")) == 0.0) == in_room, "%s: %s — odbicie %s, wiatr %s" % [id, mi.name, mz, sm.get_shader_parameter("wind")])
		_check(int(n["~"]) > 0, "%s: brak tafli wody" % id)
		print("%s: tafle wody %d, błota %d, oleju %d" % [id, n["~"], n["m"], n["O"]])
		root.free()
	Shell3D.set_niches({}, [])
	for q: Array in [["z1_m1", 22, 23, false], ["z1_m1", 160, 34, true], ["z1_m2", 132, 26, false], ["z1_m3", 92, 26, false], ["z1_m3", 174, 26, true], ["z1_b1", 69, 31, true]]:
		var cm: Dictionary = (load("res://scripts/maps/%s.gd" % q[0]) as Script).get_script_constant_map()
		var rows: Array = Level3D.sky_edges(cm["MAP"])
		Shell3D.set_shells(cm.get("FRONT", []), rows)
		_check(Level3D._ch(rows, q[1], q[2]) == "~", "woda: %s kol. %d — nie woda" % [q[0], q[1]])
		_check(Liquid3D.water_indoors(rows, q[1], q[2], {}) == q[3], "woda: %s kol. %d — zła płaszczyzna odbicia" % [q[0], q[1]])
	var v3 := load("res://scripts/view3d.gd") as GDScript
	var gap: float = v3.get_script_constant_map()["WAKE_GAP"]
	_check(v3.wake_strength([], 5.0, 300.0, 1.0, false) == 1.0 and v3.wake_strength([], 5.0, 0.0, 1.0, false) < 1.0, "kręgi: skok do wody nie mocniejszy od wejścia")
	_check(v3.wake_strength([5.0, 1.0], 5.05, 0.0, 1.3, false) == 0.0 and v3.wake_strength([5.0, 1.0], 6.0, 0.0, 1.0 + gap * 0.5, false) == 0.0 \
			and v3.wake_strength([5.0, 1.0], 6.0, 0.0, 1.5, false, 0.8) == 0.0, "kręgi: za gęsto")
	var slow: float = v3.wake_strength([5.0, 1.0], 6.4, 0.0, 1.0 + 1.4 / (40.0 * Level3D.PX), false)       # 40 i 90 px/s
	var fast: float = v3.wake_strength([5.0, 1.0], 6.4, 0.0, 1.0 + 1.4 / (90.0 * Level3D.PX), false)
	_check(slow > 0.35 and slow < 0.6 and fast > 0.95, "kręgi: siła %.2f w marszu, %.2f w biegu" % [slow, fast])
	_check(v3.wake_strength([5.0, 1.0], 5.0, 0.0, 9.0, false) > 0.0 and v3.wake_strength([5.0, 1.0], 5.0, 0.0, 9.0, true) == 0.0, "kręgi: stojący żywy ma słabe, zwłoki i skrzynie żadnych")
	var air: Array = []                                          # skok: fizyka 60 Hz, obraz 144 Hz, więc co druga klatka stoi
	var y := 0.0
	for i in 60:
		var t := float(i) / 144.0
		y = 0.5 * 700.0 * pow(floorf(t * 60.0) / 60.0, 2.0)
		air = v3.air_step(air, y, t)
	_check(float(air[2]) > v3.get_script_constant_map()["WAKE_DROP"] and float(v3.air_step(air, y, 9.0)[2]) == 0.0, "kręgi: szybkość opadania nad wodą %.0f px/s" % float(air[2]))
	for q: Array in [["nest", "nest", false], ["boss", "vein", false], ["leech", "leech", false], ["prop", "skrzynia", true]]:       # kto zostawia ślady
		var src := (load("res://scripts/%s.gd" % q[0]) as GDScript).new() as Node
		_check(v3._leaves_tracks(src) == q[2], "ślady i kręgi: %s — %s" % [q[1], not q[2]])
		src.free()

## Cztery rogi końca belki (`end` 0,5 — górny, −0,5 — dolny wzdłuż osi y belki) w pudle `box` (2 mm zapasu).
func _ends_in(beam: Transform3D, end: float, box: Transform3D) -> bool:
	var inv := box.affine_inverse()
	var tol := Vector3(0.002 / box.basis.x.length(), 0.002 / box.basis.y.length(), 0.002 / box.basis.z.length())
	for sx: float in [-0.5, 0.5]:
		for sz: float in [-0.5, 0.5]:
			var q := inv * (beam.origin + beam.basis.y * end + beam.basis.x * sx + beam.basis.z * sz)
			if absf(q.x) > 0.5 + tol.x or absf(q.y) > 0.5 + tol.y or absf(q.z) > 0.5 + tol.z:
				return false
	return true

## Prostopadłościan obejmujący pudło 1×1×1 przekształcone przez `x`.
func _box_aabb(x: Transform3D) -> AABB:
	return x * AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)

## (11) Drzwi kryjówki (`hubdoor3d.gd`, 1.7.938): w obrysie z 1.7.937, ościeżnica w licu ściany, nic przed FRONT_MAX, bez kolizji, warstwa
## świata, materiały z tekstur gry, nity bez cienia, przody ścianek na zewnątrz, bez współpłaszczyznowych lic z przodu i z boków, pamięć siatek.
func _check_hub_doors() -> void:
	var outline := {"launch": Rect2(-1.05, 0.0, 2.1, 2.95), "range": Rect2(-0.8, 0.0, 1.6, 2.6), "d7": Rect2(-1.05, 0.0, 2.1, 2.95)}
	var min_rivets := {"launch": 100, "range": 80, "d7": 100}
	var hinges := {"launch": 3, "range": 2, "d7": 3}
	for kind: String in HubDoor3D.KINDS:
		var root := Node3D.new()
		var t0 := Time.get_ticks_usec()
		HubDoor3D.build(root, kind)
		var ms := float(Time.get_ticks_usec() - t0) * 0.001
		var box := AABB()
		var first := true
		var by_name := {}
		for c: Node in root.get_children():
			by_name[String(c.name)] = c
			_check(not (c is CollisionObject3D) and not (c is NavigationRegion3D), "drzwi %s: %s to kolizja albo nawigacja" % [kind, c.name])
			var gi := c as GeometryInstance3D
			_check(gi != null and gi.layers == 1, "drzwi %s: %s poza warstwą świata" % [kind, c.name])
			if gi == null:
				continue
			if gi is MultiMeshInstance3D:                                   # bez renderera MultiMesh nie oddaje instancji: obrys z `parts` niżej
				continue
			var ab := (gi as Node3D).transform * (gi as VisualInstance3D).get_aabb()
			box = ab if first else box.merge(ab)
			first = false
			var mi := gi as MeshInstance3D
			if mi != null and mi.mesh is ArrayMesh:
				for s in mi.mesh.get_surface_count():
					var arr := mi.mesh.surface_get_arrays(s)
					var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var nr: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
					var idx := _tri_idx(arr)
					var flip := 0
					for t in range(0, idx.size(), 3):
						var g := (v[idx[t + 1]] - v[idx[t]]).cross(v[idx[t + 2]] - v[idx[t]])
						if g.length_squared() > 1e-12 and g.dot(nr[idx[t]] + nr[idx[t + 1]] + nr[idx[t + 2]]) > 0.0:
							flip += 1
					_check(flip == 0, "drzwi %s: %s: %d z %d trójkątów odwróconych" % [kind, c.name, flip, idx.size() / 3])
		var pr := HubDoor3D.parts(kind)
		var hr: Vector2 = HubDoor3D.SPEC[kind]["hinge"]
		for q: Vector3 in pr["rivets"]:
			box = box.merge(AABB(q + Vector3(-HubDoor3D.RIVET.x, -HubDoor3D.RIVET.x, 0.0), Vector3(2.0 * HubDoor3D.RIVET.x, 2.0 * HubDoor3D.RIVET.x, HubDoor3D.RIVET.z)))
		for q: Vector3 in pr["bolts"]:
			box = box.merge(AABB(q + Vector3(-HubDoor3D.BOLT.x, -HubDoor3D.BOLT.x, 0.0), Vector3(2.0 * HubDoor3D.BOLT.x, 2.0 * HubDoor3D.BOLT.x, HubDoor3D.BOLT.y)))
		for x: Transform3D in pr["hinges"]:
			box = box.merge(AABB(x.origin - Vector3(hr.x, hr.y * 0.5, hr.x), Vector3(2.0 * hr.x, hr.y, 2.0 * hr.x)))
		var o: Rect2 = outline[kind]
		_check(box.position.x >= o.position.x - 0.005 and box.end.x <= o.end.x + 0.005 and box.position.y >= -0.005 and box.end.y <= o.end.y + 0.005,
				"drzwi %s: części %s poza obrysem z 1.7.937 %s" % [kind, box, o])
		_check(box.position.z >= HubDoor3D.FACE_Z - 0.03 and box.position.z <= HubDoor3D.FACE_Z + 0.005, "drzwi %s: tył %.3f m nie w licu ściany" % [kind, box.position.z])
		_check(box.end.z <= HubDoor3D.FRONT_MAX, "drzwi %s: przód %.3f m przed %.2f m" % [kind, box.end.z, HubDoor3D.FRONT_MAX])
		for nm: String in ["DoorSteel", "DoorPaint", "DoorRivets", "DoorHinges", "DoorSeal"] + ([] if kind == "d7" else ["DoorBare"]):
			_check(by_name.has(nm), "drzwi %s: brak %s" % [kind, nm])
		if not by_name.has("DoorPaint") or not by_name.has("DoorRivets"):
			continue
		for nm: String in ["DoorSteel", "DoorPaint", "DoorBare"]:
			if not by_name.has(nm):
				continue
			var sm := (by_name[nm] as GeometryInstance3D).material_override as StandardMaterial3D
			_check(sm != null and sm.albedo_texture != null and sm.albedo_texture.resource_path.ends_with("metal_albedo.png"), "drzwi %s: %s bez blachy z gry" % [kind, nm])
		for nm: String in ["DoorSeal", "DoorGlass"]:
			if by_name.has(nm):
				var sm := (by_name[nm] as GeometryInstance3D).material_override as StandardMaterial3D
				_check(sm != null and sm.albedo_texture == null, "drzwi %s: %s z teksturą" % [kind, nm])
		var rust := false
		var pm := (by_name["DoorPaint"] as GeometryInstance3D).material_override as Material
		while pm != null:
			if String(pm.get_meta("grime", "")) == "rust":
				rust = true
			pm = pm.next_pass
		_check(not rust, "drzwi %s: przebieg rdzy na malowanej blasze (kolor minii)" % kind)
		var rv := by_name["DoorRivets"] as MultiMeshInstance3D
		_check(rv.multimesh.instance_count >= int(min_rivets[kind]) and rv.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"drzwi %s: nitów %d (≥ %d), cień %d" % [kind, rv.multimesh.instance_count, int(min_rivets[kind]), rv.cast_shadow])
		var hg := by_name["DoorHinges"] as MultiMeshInstance3D
		_check(hg.multimesh.instance_count == int(hinges[kind]), "drzwi %s: zawiasów %d zamiast %d" % [kind, hg.multimesh.instance_count, int(hinges[kind])])
		if kind == "d7":
			_check(by_name.has("DoorWood") and by_name.has("DoorBolts"), "drzwi D-7 bez krzyża z desek i śrub")
			if by_name.has("DoorWood"):
				var wm := (by_name["DoorWood"] as GeometryInstance3D).material_override as StandardMaterial3D
				_check(wm != null and wm.vertex_color_use_as_albedo and wm.albedo_texture != null and wm.albedo_texture.resource_path.ends_with("post_albedo.png"), "drzwi D-7: deski bez drewna z gry")
		var bad := _coplanar(HubDoor3D.parts(kind)["boxes"])
		_check(bad.is_empty(), "drzwi %s: %d współpłaszczyznowych lic, np. %s" % [kind, bad.size(), ", ".join(bad.slice(0, 3))])
		var again := Node3D.new()
		HubDoor3D.build(again, kind)
		_check((again.get_node("DoorPaint") as MeshInstance3D).mesh == (by_name["DoorPaint"] as MeshInstance3D).mesh and (again.get_node("DoorRivets") as MultiMeshInstance3D).multimesh == rv.multimesh,
				"drzwi %s: druga budowa liczy siatki od nowa" % kind)
		print("drzwi %s: części %d, nitów %d, obrys %s, budowa %.1f ms" % [kind, root.get_child_count(), rv.multimesh.instance_count, box, ms])
		again.free()
		root.free()

## Pary lic pudeł w jednej płaszczyźnie, zwróconych w tę samą stronę i nachodzących na siebie (migotanie): przody (+z) i boki (±x).
func _coplanar(boxes: Dictionary) -> Array[String]:
	var all: Array = []
	for key: String in boxes.keys():
		for x: Transform3D in boxes[key]:
			all.append([key, _box_aabb(x)])
	var out: Array[String] = []
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a: AABB = all[i][1]
			var b: AABB = all[j][1]
			for ax: int in [0, 2]:
				for hi: bool in ([true] if ax == 2 else [false, true]):
					var pa := a.end[ax] if hi else a.position[ax]
					var pb := b.end[ax] if hi else b.position[ax]
					if absf(pa - pb) > 0.0005:
						continue
					var ov := 1.0
					for k: int in [0, 1, 2]:
						if k == ax:
							continue
						ov *= maxf(0.0, minf(a.end[k], b.end[k]) - maxf(a.position[k], b.position[k]))
					if ov > 1e-6:
						out.append("%s %s / %s %s oś %d" % [all[i][0], a, all[j][0], b, ax])
	return out

## (12) Plandeki kryjówki (`tarp3d.gd`, 1.7.938) na trzech uśpionych stanowiskach, z obrysem mebli jak w grze (`view3d_hub.gd` `_tarp_spans`).
func _check_tarps() -> void:
	var V3: GDScript = load("res://scripts/view3d.gd")
	var v: Node = V3.new()
	var foot := {"service_bench": Vector2(200, 144), "lab_bench": Vector2(200, 224), "lathe_bench": Vector2(280, 224)}   # znaczniki j, c, d w z1_hub
	var total := 0
	var tints := {}
	for st: String in foot.keys():
		var n: Node2D = (load("res://scripts/%s.gd" % st) as GDScript).new()
		root.add_child(n)
		var props: Array = n.get("station_props")
		var spans: Array = v.hub3d._tarp_spans(props)
		var bx := Tarp3D.box(spans, props)
		var seed := Tarp3D.seed_of(foot[st])
		tints[posmod(seed, Tarp3D.TINTS.size())] = true
		var t0 := Time.get_ticks_usec()
		var mesh := Tarp3D.mesh(spans, bx, seed)
		var ms := float(Time.get_ticks_usec() - t0) * 0.001
		var a := mesh.surface_get_arrays(0)
		var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ii: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var role := Tarp3D.roles(spans, bx, seed)
		var tris := ii.size() / 3
		total += tris
		var x0 := float(bx[0])
		var x1 := float(bx[1])
		var z0 := float(bx[2])
		var z1 := float(bx[3])
		_check(role.size() == vv.size() and not role.has(255), "%s: role %d dla %d wierzchołków (bez roli %d)" % [st, role.size(), vv.size(), role.count(255)])
		if role.size() != vv.size():
			n.free()
			continue
		# (12a) siatka zamknięta poza dołem i tyłem pod fartuchem (narożniki wierzchu zamknięte), (12b) ścianki na zewnątrz i przody zgodnie z ruchem wskazówek zegara
		var edges := {}
		var flip := 0
		for t in tris:
			var g := (vv[ii[t * 3 + 1]] - vv[ii[t * 3]]).cross(vv[ii[t * 3 + 2]] - vv[ii[t * 3]])
			if g.length_squared() > 1e-12 and g.dot(nn[ii[t * 3]] + nn[ii[t * 3 + 1]] + nn[ii[t * 3 + 2]]) > 0.0:
				flip += 1
			for e in 3:
				var p := ii[t * 3 + e]
				var q := ii[t * 3 + (e + 1) % 3]
				var key := Vector2i(mini(p, q), maxi(p, q))
				edges[key] = int(edges.get(key, 0)) + 1
		var open_bad := 0
		var over2 := 0
		for key: Vector2i in edges:
			var c: int = edges[key]
			if c > 2:
				over2 += 1
			elif c == 1:
				var both := role[key.x] & role[key.y]
				if not (both & 16 or both & Tarp3D.OPEN_BACK):   # otwarte tylko dół pasa i brzeg tyłu pod fartuchem (dziura nad nimi to błąd)
					open_bad += 1
		_check(flip == 0 and open_bad == 0 and over2 == 0, "%s: odwróconych trójkątów %d, otwartych krawędzi poza dołem i tyłem %d, krawędzi z ponad dwoma trójkątami %d" % [st, flip, open_bad, over2])
		var bad := {"przód": [0, 0], "wierzch": [0, 0], "bok": [0, 0]}
		for k in vv.size():
			var r := role[k] & 15
			var key := "przód" if r == 1 else ("wierzch" if r == 0 else ("bok" if r == 2 else ""))
			if key == "":
				continue
			bad[key][1] += 1
			var ok := nn[k].z > 0.0 if r == 1 else (nn[k].y > 0.0 if r == 0 else nn[k].x * signf(vv[k].x - (x0 + x1) * 0.5) > 0.0)
			if not ok:
				bad[key][0] += 1
		for key: String in bad:
			_check(int(bad[key][0]) <= int(bad[key][1]) / 100, "%s: %s: %d z %d wierzchołków zwróconych do środka" % [st, key, bad[key][0], bad[key][1]])
		# (12c) meble przykryte: nic w bryle mebla, wierzch nad nim ≥ 2 cm, zapas przed meblem i na końcach na fałdy
		var inside := 0
		var clear := INF
		var zf := -INF
		for s: Array in spans:
			zf = maxf(zf, float(s[4]))
			for k in vv.size():
				var p := vv[k]
				if p.x > float(s[0]) + 0.005 and p.x < float(s[1]) - 0.005 and p.z > float(s[3]) + 0.005 and p.z < float(s[4]) - 0.005 and p.y > 0.0 and p.y < float(s[2]) - 0.005:
					inside += 1
				if (role[k] & 15) == 0 and p.x >= float(s[0]) and p.x <= float(s[1]) and p.z >= float(s[3]) and p.z <= float(s[4]):
					clear = minf(clear, p.y - float(s[2]))
		_check(inside == 0 and clear >= 0.02, "%s: wierzchołków w meblach %d, wierzch najmniej %.3f m nad meblem" % [st, inside, clear])
		_check(z1 - zf >= Tarp3D.FOLD + 0.02 and Tarp3D.EDGE >= Tarp3D.FOLD + 0.02, "%s: za mało miejsca na fałdy przed meblem (%.3f m)" % [st, z1 - zf])
		# (12d) przód za płaszczyzną gry, (12e) fałdy
		var ab := mesh.get_aabb()
		_check(ab.end.z <= -0.05, "%s: przód plandeki w %.3f m (nie dalej niż −0,05)" % [st, ab.end.z])
		var zs: Array[float] = []
		for k in vv.size():
			if (role[k] & 15) == 1 and vv[k].y < 0.8:
				zs.append(vv[k].z)
		var zm := 0.0
		for z in zs:
			zm += z / float(zs.size())
		var zsd := 0.0
		for z in zs:
			zsd += (z - zm) * (z - zm) / float(zs.size())
		_check(sqrt(zsd) >= 0.012, "%s: fałdy przodu płytkie (odchylenie %.3f m)" % [st, sqrt(zsd)])
		# (12f) dół: nierówny, pod posadzką i podciągnięty przy wiązaniach
		var hi := Tarp3D.hem_info(spans, bx, seed)
		var up := 0
		var under := 0
		var lo_y := INF
		var fr: Array = hi["front"]
		for f: Array in fr:
			if float(f[2]) > 0.01:
				up += 1
			if float(f[2]) < 0.0:
				under += 1
			lo_y = minf(lo_y, float(f[2]))
		for k in vv.size():
			if role[k] & 16:
				_check(vv[k].y >= -Tarp3D.HEM.x - 0.006, "%s: dół w %.3f m pod posadzką (głębiej niż wycięcie)" % [st, vv[k].y])
				if vv[k].y < -Tarp3D.HEM.x - 0.006:
					break
		_check(float(up) >= 0.15 * fr.size() and float(under) >= 0.3 * fr.size() and lo_y <= -0.035,
				"%s: dół przodu: uniesionych %d, pod posadzką %d z %d, najniżej %.3f m" % [st, up, under, fr.size(), lo_y])
		var ties: Array = hi["ties"]
		for u: float in ties:
			var hu := -INF
			for f: Array in fr:
				if absf(float(f[1]) - u) < 0.02:
					hu = maxf(hu, float(f[2]))
			if hu > -INF:
				_check(hu >= 0.7 * Tarp3D.TIE_LIFT, "%s: wiązanie w u %.2f nie podciąga dołu (%.3f m)" % [st, u, hu])
		# (12g) kolor z wierzchołków
		var cc: PackedColorArray = a[Mesh.ARRAY_COLOR]
		var lum: Array[float] = []
		for c in cc:
			lum.append(c.get_luminance())
		lum.sort()
		var ref := Color(0.2, 0.21, 0.16).get_luminance()
		var med := lum[lum.size() / 2] if not lum.is_empty() else 0.0
		_check(not lum.is_empty() and lum[lum.size() * 9 / 10] / lum[lum.size() / 10] >= 1.25 and absf(med / ref - 1.0) <= 0.15,
				"%s: kolor brezentu: p90/p10 %.2f, mediana %.3f (dawny %.3f)" % [st, lum[lum.size() * 9 / 10] / maxf(lum[lum.size() / 10], 1e-6) if not lum.is_empty() else 0.0, med, ref])
		# (12h) ta sama siatka przy powtórnej budowie, (12i) budżet
		var again := Tarp3D.mesh(spans, bx, seed)
		_check(again.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == vv, "%s: druga budowa daje inną siatkę" % st)
		var pm := Tarp3D.proxy(spans, bx)
		var ptris := pm.surface_get_array_len(0) / 3 if pm.surface_get_array_index_len(0) <= 0 else pm.surface_get_array_index_len(0) / 3
		_check(tris <= 35000 and ptris <= 600, "%s: trójkątów %d (≤ 35 tys.), bryła cienia %d (≤ 600)" % [st, tris, ptris])
		# (12j) cienie i płat pod plandeką
		var node := Tarp3D.node(spans, bx, seed)
		var cl := node.get_node("Cloth") as MeshInstance3D
		var sp := node.get_node("ShadowProxy") as MeshInstance3D
		var un := node.get_node("Under") as MeshInstance3D
		_check(cl.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and sp.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				and un.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and cl.layers == 1 and sp.layers == 1 and un.layers == 1, "%s: cienie i warstwy plandeki" % st)
		var pab := sp.mesh.get_aabb()
		var top := -INF
		for k in vv.size():
			if (role[k] & 15) == 0:
				top = maxf(top, vv[k].y)
		_check(pab.position.x >= x0 + 0.05 and pab.end.x <= x1 - 0.05 and pab.position.z >= z0 + 0.05 and pab.end.z <= z1 - 0.05 and pab.end.y <= top - 0.04,
				"%s: bryła cienia %s wystaje spod brezentu" % [st, pab])
		var uab := un.transform * un.mesh.get_aabb()
		_check(uab.position.x >= x0 - 0.071 and uab.end.x <= x1 + 0.071 and uab.position.z >= z0 - 0.071 and uab.end.z <= z1 + 0.071 and uab.position.y > 0.0,
				"%s: płat pod plandeką %s poza obrysem" % [st, uab])
		_check(cl.mesh == mesh or cl.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] == vv, "%s: plandeka w węźle inna niż z `mesh`" % st)
		print("%s: plandeka %d trójkątów, bryła cienia %d, wiązań %d, dół uniesiony %d z %d, budowa %.0f ms" % [st, tris, ptris, ties.size(), up, fr.size(), ms])
		node.free()
		n.free()
	_check(tints.size() == 3, "plandeki: %d odcienie zamiast 3" % tints.size())
	_check(total >= 30000 and total <= 100000, "plandeki: razem %d trójkątów (30–100 tys.)" % total)
	v.free()
