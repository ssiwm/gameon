extends SceneTree
## Test wnęk w tylnej ścianie wnętrz (`scripts/niches3d.gd`, `DEPTH_PLAN.md`) na wszystkich mapach z scripts/maps:
## (1) dane: otwór leży na samym tle `b` z podłogą pod spodem (okno i kratka z N4: z murem tła pod spodem; przypadki na sztucznej mapie) (bez okien, lamp, stempli, zawału i znaczników), poza strefami wydobycia,
## (2) światło: tylko na warstwę wnęk (`LAYER_NICHE`), bez cienia i bez mgły wolumetrycznej, zasięg kończy się przed ścianą tła; na LOW świateł nie ma,
##     a od MEDIUM ma je każda wnęka z „lit” i żadna bez (wszystkie rodzaje z `Niches3D.KINDS`),
## (3) bryła wnęki jest na warstwie świata i wnęk (oświetlają ją światła mapy i wnęki),
## (4) płyty ściany tła: w otworze ich nie ma, poza nim są te same co bez wnęki,
## (5) las: żadne drzewo nie stoi w korytarzu wnęki (z zapasem `TREE_MARGIN`),
## (6) jaskinie (`scripts/cave3d.gd`, stała `CAVES`): bryła w warstwie świata z cieniem, materiał skały z drugą skalą tekstury (jak płyta), nie wychodzi przed tło gry, obrys lasu obejmuje wychodnię, prostokąty skały w mapie, wnętrze zasłonięte od nieba (AO z alfy koloru) przy pełnym niebie wierzchu, skalne dno nad gruntem;
##     czoła zboczy i obrzeże wylotu z bryłami (1.7.938): płaskie ściany brył z twardymi krawędziami, przód ku kamerze, głębokość 0–0,6 m,
##     szwy bez szczelin, dno bez półki przed ościeżami, budżet trójkątów, ta sama siatka przy dwóch budowach, `--flatcave` płaskie jak dawniej.
## (7) rama otworu (1.7.938): pas między brzegiem skały z modeli a światłem otworu zamyka lico ramy — w sztolni drewniane odrzwia, w pozostałych
##     beton — bez odprysków w świetle otworu, w sztolni ciężkie odrzwia przy wylocie bez drugich tuż za nimi.
## godot --headless --path prototype -s tools/test_niches.gd      → ma wypisać PASS
const Level3D := preload("res://scripts/level3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const Cave3D := preload("res://scripts/cave3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const Plaster3D := preload("res://scripts/plaster3d.gd")
const RockskinTest := preload("res://tools/test_rockskin.gd")
const T := Level3D.T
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
	var dir := DirAccess.open("res://scripts/maps")
	var names: Array = []
	for f in dir.get_files():
		if f.ends_with(".gd"):
			names.append(f)
	names.sort()
	var total := 0
	var caves := 0
	for f in names:
		var consts := (load("res://scripts/maps/" + f) as GDScript).get_script_constant_map()
		caves += _check_caves(f.get_basename(), consts.get("MAP", []), consts.get("CAVES", []))
		var entries: Array = consts.get("NICHES", [])
		if entries.is_empty():
			continue
		total += entries.size()
		_check_map(f.get_basename(), consts.get("MAP", []), entries, consts.get("DIG_ZONES", []))
	_check(total > 0, "żadna mapa nie ma wnęki (pilot na z1_m2)")
	_check(caves > 0, "żadna mapa nie ma jaskini (pilot na z1_m1)")
	_check_wall_kinds()
	for f in names:                                            # (7) osobno: `setup` ustawia skałę z modeli całej mapy
		_check_frames(f.get_basename())
	Level3D.set_skin({})
	Level3D.set_niches({}, [])
	Level3D.set_shells([], [])
	Rockskin3D.set_zones([], [])
	print("wnęk: %d" % total)
	print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true

## Rodzaje ścienne (N4) na sztucznej mapie: okno i kratka wiszą w murze tła (pod spodem `b`, nie podłoga), kratka mieści się w jednym kaflu,
## okno potrzebuje wokół muru albo litego kafla (pokój za nim jest większy od otworu; powietrze i kładka odpadają), a zwykła wnęka
## dalej wymaga podłogi i otworu 2 × 2.
func _check_wall_kinds() -> void:
	var rows := ["##########", "#bbbbbbbb#", "#bbbbbbbb#", "#bbbbbbbb#", "#bbbbbbbb#", "#bbbbbbbb#", "##########"]
	var ok := func(e: Dictionary) -> bool: return Niches3D.validate(rows, [e]).is_empty()
	_check(ok.call({"kind": "window", "c0": 3, "c1": 5, "r0": 2, "r1": 3, "lit": "tube"}), "N4: okno w murze tła odrzucone")
	_check(not ok.call({"kind": "window", "c0": 3, "c1": 5, "r0": 4, "r1": 5, "lit": "tube"}), "N4: okno nad podłogą przyjęte (to rodzaj ścienny)")
	_check(ok.call({"kind": "window", "c0": 1, "c1": 3, "r0": 1, "r1": 2, "lit": "tube"}), "N4: okno pod stropem i przy skale odrzucone (lity kafel zasłania pokój)")
	var open := rows.duplicate()
	open[1] = ".bbbbbbbb#"
	open[2] = ".bbbbbbbb#"
	open[3] = ".bbbbbbbb#"
	_check(not Niches3D.validate(open, [{"kind": "window", "c0": 1, "c1": 3, "r0": 2, "r1": 3, "lit": "tube"}]).is_empty(), "N4: okno przy otwartym powietrzu przyjęte (pokój wyjdzie zza muru)")
	var deck := rows.duplicate()
	deck[1] = "#b====bbb#"
	_check(not Niches3D.validate(deck, [{"kind": "window", "c0": 3, "c1": 5, "r0": 2, "r1": 3, "lit": "tube"}]).is_empty(), "N4: okno pod kładką przyjęte")
	_check(not ok.call({"kind": "window", "c0": 3, "c1": 5, "r0": 2, "r1": 2, "lit": "tube"}), "N4: okno niższe niż 2 kafle przyjęte")
	_check(ok.call({"kind": "vent", "c0": 4, "c1": 4, "r0": 2, "r1": 2, "lit": "lamp"}), "N4: kratka w jednym kaflu odrzucona")
	_check(not ok.call({"kind": "vent", "c0": 4, "c1": 4, "r0": 2, "r1": 2, "lit": "bulb"}), "N4: kratka ze światłem „bulb” przyjęta")
	_check(not ok.call({"kind": "doorway", "c0": 3, "c1": 5, "r0": 2, "r1": 3, "lit": "bulb"}), "N4: zaplecze bez podłogi przyjęte")
	_check(ok.call({"kind": "doorway", "c0": 3, "c1": 5, "r0": 4, "r1": 5, "lit": "bulb"}), "N4: zaplecze na podłodze odrzucone")

func _check_map(id: String, rows: Array, entries: Array, dig: Array) -> void:
	for e in Niches3D.validate(rows, entries, dig):
		_check(false, "%s: %s" % [id, e])
	var cells := Niches3D.cells(entries)
	var holes := Niches3D.forest_holes(entries)
	# (2), (3) światła i warstwy na HIGH i na LOW
	for q in [2, 0]:
		var root := Node3D.new()
		Niches3D.build(root, rows, entries, q)
		var lights := root.find_children("*", "Light3D", true, false)
		if q == 0:
			_check(lights.is_empty(), "%s: na LOW są światła wnęk (%d)" % [id, lights.size()])
		else:
			for i in entries.size():
				var lit := String((entries[i] as Dictionary).get("lit", ""))
				var nl := root.get_node("Niche%d" % i).find_children("*", "Light3D", true, false).size()
				_check((nl > 0) == (lit != ""), "%s: wnęka %d (%s, światło „%s”) ma %d świateł" % [id, i, (entries[i] as Dictionary).get("kind", ""), lit, nl])
		for l in lights:
			var o := l as OmniLight3D
			_check(o != null, "%s: światło wnęki inne niż OmniLight3D" % id)
			if o == null:
				continue
			_check(o.light_cull_mask == Niches3D.LAYER_NICHE, "%s: maska światła %d zamiast samej warstwy wnęk" % [id, o.light_cull_mask])
			_check(not o.shadow_enabled, "%s: światło wnęki rzuca cień (decyzja 3: dopiero po pomiarze)" % id)
			_check(is_zero_approx(o.light_volumetric_fog_energy), "%s: światło wnęki świeci w mgle wolumetrycznej" % id)
			var reach := o.position.z + o.omni_range
			_check(reach <= Niches3D.WALL_Z - Niches3D.LIGHT_EDGE + 0.001, "%s: światło sięga z = %.2f, przed ścianę tła (%.2f)" % [id, reach, Niches3D.WALL_Z])
		for g in root.find_children("*", "GeometryInstance3D", true, false):
			var layers := (g as VisualInstance3D).layers
			_check(layers & 1 != 0 and layers & Niches3D.LAYER_NICHE != 0, "%s: %s na warstwach %d (ma być świat + wnęki)" % [id, g.name, layers])
		root.free()
	# (4) płyty ściany tła z wnęką i bez niej (ta sama funkcja, której używa `build_level`)
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	Level3D.set_niches({}, [])
	var plain := {}
	for r in nrows:
		for c in cols:
			if Level3D.back_wall_at(rows, c, r):
				plain[Vector2i(c, r)] = true
	Level3D.set_niches(cells, holes)
	var cut := 0
	var missing := 0
	for r in nrows:
		for c in cols:
			var k := Vector2i(c, r)
			var has := Level3D.back_wall_at(rows, c, r)
			if has:
				cut += 1
			if cells.has(k):
				_check(not has, "%s: płyta ściany tła w otworze wnęki %s" % [id, k])
				_check(plain.has(k), "%s: otwór %s leży tam, gdzie nie było ściany tła" % [id, k])
			elif plain.has(k) != has:
				missing += 1
	_check(missing == 0, "%s: poza otworem zmieniło się %d płyt ściany" % [id, missing])
	# (5) las bez drzew w korytarzu (podstawy drzew z `forest_probe`; bez wnęki ile drzew stałoby w środku — dla porządku)
	Level3D.forest_probe = true
	Level3D.set_niches({}, [])
	var fr := Node3D.new()
	Level3D.build_forest(fr, rows)
	fr.free()
	var before := 0                                  # każde drzewo raz — korytarze sąsiednich wnęk z zapasem `TREE_MARGIN` nachodzą na siebie
	for o in Level3D.forest_origins:
		for h in holes:
			if o.x >= float(h[0]) and o.x <= float(h[1]) and o.z <= float(h[2]) and o.z >= float(h[3]):
				before += 1
				break
	var all_before := Level3D.forest_origins.size()
	Level3D.set_niches(cells, holes)
	fr = Node3D.new()
	Level3D.build_forest(fr, rows)
	fr.free()
	var inside := 0
	for o in Level3D.forest_origins:
		if Level3D.in_niche_hole(o.x, o.z):
			inside += 1
	_check(inside == 0, "%s: %d drzew w korytarzu wnęki" % [id, inside])
	_check(Level3D.forest_origins.size() == all_before - before, "%s: filtr wnęk zmienił las poza korytarzem (%d → %d, w korytarzu %d)" % [id, all_before, Level3D.forest_origins.size(), before])
	Level3D.forest_probe = false
	Level3D.set_niches({}, [])
	print("%s: wnęk %d, kafli otworów %d, płyt ściany %d → %d, drzew w korytarzu bez filtra %d (las %d)" % [id, entries.size(), cells.size(), plain.size(), cut, before, all_before])

## Jaskinia: bryła z `Cave3D.build` w warstwie świata, rzuca cień, cała za tłem gry (z ≤ −DEPTH_BACK), w poziomie w obrysie lasu,
## dół zboczy przy gruncie wpisu; prostokąt skały leży na mapie i jest w nim lity kafel.
func _check_caves(id: String, rows: Array, caves: Array) -> int:
	if caves.is_empty():
		return 0
	var rm := Level3D.rock_material() as ShaderMaterial          # kafel 2,5 m na nawisie 57 m robił kratkę plam: druga skala tekstury w shaderze
	_check(rm != null and rm.get_shader_parameter("alb") != null and rm.shader != null and "scale_b" in rm.shader.code, "%s: materiał skały bez drugiej skali tekstury" % id)
	var root := Node3D.new()
	var t0 := Time.get_ticks_usec()
	_check(Cave3D.build(root, caves) == caves.size(), "%s: zbudowano inną liczbę jaskiń niż w CAVES" % id)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var holes := Cave3D.forest_holes(caves)
	var rects := Cave3D.rock_rects(caves)
	for i in caves.size():
		var mi := root.get_node_or_null("Cave%d" % i) as MeshInstance3D
		_check(mi != null and mi.mesh != null and mi.mesh.get_surface_count() > 0, "%s: jaskinia %d bez bryły" % [id, i])
		if mi == null or mi.mesh == null:
			continue
		var yg := -float((caves[i] as Dictionary)["floor"]) * Level3D.T
		for part: MeshInstance3D in _cave_nodes(root, i):              # bryła i węzły czół zboczy (1.7.938)
			var pn := String(part.name)
			_check(part.layers == 1, "%s: %s na warstwach %d (ma być sam świat)" % [id, pn, part.layers])
			_check(part.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: %s nie rzuca cienia" % [id, pn])
			_check(part.material_override == Level3D.rock_material(), "%s: %s ma inny materiał niż płyta skały" % [id, pn])
			var bb := part.mesh.get_aabb()
			_check(bb.end.z <= -Level3D.DEPTH_BACK + 0.001, "%s: %s wychodzi przed tło gry (z = %.2f)" % [id, pn, bb.end.z])
			var h: Array = holes[i]
			_check(bb.position.x >= float(h[0]) and bb.end.x <= float(h[1]), "%s: %s poza obrysem lasu w x (%.1f–%.1f)" % [id, pn, bb.position.x, bb.end.x])
			_check(bb.position.y <= yg and bb.position.y >= yg - Cave3D.SINK - Cave3D.AMP - 0.5, "%s: dół %s na y = %.2f, grunt %.2f" % [id, pn, bb.position.y, yg])
		# wnętrze: zasłonięte od nieba (alfa koloru → AO shadera), skalne dno nad gruntem; z zewnątrz pełne niebo
		var occ_sum := 0.0
		var occ_n := 0
		var occ_out := 1.0
		var floor_low := INF
		var zd := -Level3D.DEPTH_BACK - float((caves[i] as Dictionary).get("d", Cave3D.DEPTH))
		var x0 := float((caves[i] as Dictionary)["c0"]) * Level3D.T + Cave3D.SIDE_W
		var x1 := float(int((caves[i] as Dictionary)["c1"]) + 1) * Level3D.T - Cave3D.SIDE_W
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for vi in vs.size():
				var v := vs[vi]
				var a := cs[vi].a
				if v.z < zd + 0.3 and v.x > x0 and v.x < x1:      # środek tylnej ściany (bez rogów przy stropie i bokach)
					occ_sum += a
					occ_n += 1
				if v.y > -float((caves[i] as Dictionary)["r0"]) * Level3D.T - 0.01:
					occ_out = minf(occ_out, a)
				if ns[vi].y > 0.7 and v.z < -Level3D.DEPTH_BACK - 1.0 and v.z > zd + 1.0 and v.x > x0 and v.x < x1 and v.y < yg + 1.0:
					floor_low = minf(floor_low, v.y)
		var occ_avg := occ_sum / maxf(1.0, float(occ_n))
		_check(occ_n > 0 and occ_avg < 0.6, "%s: tylna ściana jaskini %d niezasłonięta od nieba (AO %.2f) — wnętrze jasne jak zbocze" % [id, i, occ_avg])
		_check(occ_out > 0.99, "%s: wierzch jaskini %d przyciemniony jak wnętrze (AO %.2f)" % [id, i, occ_out])
		_check(floor_low > yg, "%s: dno jaskini %d pod gruntem (y = %.2f, grunt %.2f) — las przebija plamami" % [id, i, floor_low, yg])
		var r: Array = rects[i]
		var solid := 0
		for row in range(int(r[1]), int(r[3]) + 1):
			_check(row < rows.size() and int(r[2]) < String(rows[row]).length(), "%s: prostokąt skały %d poza mapą" % [id, i])
			if row < rows.size():
				for c in range(int(r[0]), mini(int(r[2]) + 1, String(rows[row]).length())):
					solid += 1 if String(rows[row])[c] == "#" else 0
		_check(solid > 0, "%s: w prostokącie skały %d nie ma litego kafla" % [id, i])
	_check_relief(id, root, caves, ms)
	root.free()
	return caves.size()

## Węzły jaskini `i`: bryła „Cave%d” i czoła zboczy „Cave%dFace…”.
func _cave_nodes(root: Node3D, i: int) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in root.get_children():
		var nm := String(c.name)
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null and (nm == "Cave%d" % i or nm.begins_with("Cave%dFace" % i)):
			out.append(c)
	return out

## Powierzchnie czół z bryłami (1.7.938): czoła zboczy „face_*”, ościeża „jamb_*”, warga stropu „lip_t”.
func _relief_surface(nm: String) -> bool:
	return nm.begins_with("face_") or nm.begins_with("jamb_") or nm == "lip_t"

## Punkt `p` na którymś odcinku `segs` (klucze krawędzi [a, b], do 0,1 mm): wierzchołek czoła na przedniej krawędzi zbocza (bez szczeliny).
func _on_seg(segs: Array, p: Vector3) -> bool:
	for k: Array in segs:
		var a: Vector3 = k[0]
		var b: Vector3 = k[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-12), 0.0, 1.0)
		if p.distance_to(a + ab * t) < 1e-4:
			return true
	return false

## Zakres x trójkątów `tri` (po trzy wierzchołki) przeciętych prostą y = `y`: Vector2(najmniejszy, największy).
func _span_at(tri: PackedVector3Array, y: float) -> Vector2:
	var lo := INF
	var hi := -INF
	for t in tri.size() / 3:
		for k in 3:
			var a := tri[3 * t + k]
			var b := tri[3 * t + (k + 1) % 3]
			if (a.y - y) * (b.y - y) > 0.0 or a.y == b.y:
				continue
			var x := lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
			lo = minf(lo, x)
			hi = maxf(hi, x)
	return Vector2(lo, hi)

## Krawędź jako klucz słownika: dokładne położenia końców (szwy są bit w bit), mniejszy koniec pierwszy.
func _edge_key(a: Vector3, b: Vector3) -> Array:
	return [a, b] if a < b else [b, a]

## Czoła zboczy i obrzeże wylotu z bryłami (1.7.938, cave3d.gd `_relief`): (R1) każda strona ma węzeł czoła z powierzchniami „face_*” i
## „jamb_*”, głębokość 0–RELIEF_MAX za tłem gry, większość czoła głębiej niż 5 cm; (R2) płaskie ściany brył: normalna wierzchołka = normalna
## trójkąta (gładkie normalne robiły plastelinę), udział płaskich i ostrych styków; (R3) przód każdego trójkąta ku kamerze; (R4) bez szczelin:
## krawędź czoła lub ościeża użyta raz nad gruntem leży na płaszczyźnie tła (bryły tam gasną) — szwy czoło–ościeże, czoło–zbocze, ościeże–grzbiet
## i między węzłami czoła są wspólne, a krawędź czoła na płaszczyźnie tła użyta raz jest tylko w kolumnie końca płyty (x0 / x1, styk z kaflami
## gry; reszta leży na przedniej krawędzi zbocza); (R8) dno: przed czołem tylko między wierzchołkami ościeży na jego wysokości, pod ościeżami za najgłębszą
## bryłą (cofnięte ościeże bez półki dna u stóp); (R9) spójny obieg trójkątów brył: krawędź wewnętrzna tyle razy w jedną, ile w drugą
## stronę (odwrócony stopień między bryłami znikałby w odrzucaniu tyłów); (R10) brak półek na płaszczyźnie tła przy kolumnach x0 / x1 nad
## spodem płyty i na brzegu yb wargi / ościeży oraz brak odwróconych par duplikatów trójkątów brył; (R5) budżet trójkątów i ta sama siatka przy drugiej budowie od zera, liczonej w tle (`start`, jak przy wczytywaniu misji): `build` bierze siatki z tła, a wywołany w trakcie liczenia czeka na zadanie; (R6) czas budowy (tylko wypis);
## (R7) budowa z tymi samymi CAVES (restart misji) bierze te same siatki z pamięci; `--flatcave` (Cave3D.relief = false): sam węzeł bryły
## z płaskimi czołami jak do 1.7.937, zbudowany od nowa, nie z pamięci.
func _check_relief(id: String, root: Node3D, caves: Array, ms: float) -> void:
	var zf := -Level3D.DEPTH_BACK
	var cached := Node3D.new()
	var t0 := Time.get_ticks_usec()
	_check(Cave3D.build(cached, caves) == caves.size(), "%s: budowa z pamięci zwróciła inną liczbę jaskiń" % id)
	var cache_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	var reused := cached.get_child_count() == root.get_children().filter(func(c: Node) -> bool: return String(c.name).begins_with("Cave")).size()
	for c in cached.get_children():
		var orig := root.get_node_or_null(NodePath(String(c.name))) as MeshInstance3D
		reused = reused and orig != null and orig.mesh == (c as MeshInstance3D).mesh
	_check(reused, "%s: druga budowa z tymi samymi CAVES nie wzięła siatek z pamięci (restart misji liczy jaskinię od nowa)" % id)
	print("[CAVE] %s: budowa z pamięci %.1f ms" % [id, cache_ms])
	cached.free()
	Cave3D._cache_key = ""                                # R5: druga budowa od zera, w tle jak przy wczytywaniu misji (`start`)
	Cave3D.start(caves)
	_check(Cave3D._task >= 0, "%s: Cave3D.start nie zleciło siatek jaskini w tle" % id)
	Cave3D.finish()
	_check(Cave3D._task == -1 and Cave3D._cache_key == Cave3D._key(caves), "%s: siatki jaskini z tła nie trafiły do pamięci (build liczyłby je drugi raz)" % id)
	var bg := {}                                          # siatki z tła: build ma je wziąć, nie liczyć od nowa
	for c: Array in Cave3D._cache:
		bg[c[1]] = true
	var again := Node3D.new()
	Cave3D.build(again, caves)
	_check(again.get_children().all(func(c: Node) -> bool: return bg.has((c as MeshInstance3D).mesh)), "%s: build nie wziął siatek jaskini z tła" % id)
	Cave3D._cache_key = ""                                # … i build w trakcie liczenia w tle (krok „caves” w view3d.gd): czeka na zadanie, nie liczy obok
	Cave3D.start(caves)
	var flight := Node3D.new()
	Cave3D.build(flight, caves)
	_check(Cave3D._task == -1 and Cave3D._cache_key == Cave3D._key(caves), "%s: build nie odebrał zadania z tła (liczyłby jaskinię obok niego)" % id)
	flight.free()
	for i in caves.size():
		var e: Dictionary = caves[i]
		var yg := -float(e["floor"]) * T
		var parts := _cave_nodes(root, i)
		var edges := {}                                   # krawędź → liczba użyć we wszystkich powierzchniach jaskini
		var front := {}                                   # krawędź czoła → normalne trójkątów czoła
		var open := []                                    # krawędzie czoła / ościeża (do sprawdzenia R4)
		var tris := 0
		var rtris := 0
		var fverts := 0
		var deep := 0
		var worst_n := 0.0
		var bad_wind := 0
		var bad_z := 0
		var sides := {"face_l": 0, "face_r": 0, "jamb_l": 0, "jamb_r": 0}
		var fedge := []                                   # krawędzie czół zboczy (R4: na płaszczyźnie tła raz tylko na końcach płyty)
		var floor_v := PackedVector3Array()               # wierzchołki dna (R8)
		var jamb_lt := PackedVector3Array()               # trójkąty ościeży (R8)
		var jamb_rt := PackedVector3Array()
		var zf_seg := []                                  # krawędzie innych powierzchni na płaszczyźnie tła (R4: przednia krawędź zbocza)
		var dirs := {}                                    # krawędź skierowana brył → liczba trójkątów (R9)
		var tri_or := {}                                  # posortowana trójka wierzchołków brył → maska orientacji (1 / 2, R10: bez odwróconych duplikatów)
		var bd := Cave3D._bounds(e)
		var x0: float = bd["x0"]
		var x1: float = bd["x1"]
		var yb: float = bd["yb"]
		var w_c: float = bd["w"]
		Cave3D._prep(x0 - w_c - 1.0, x1 + w_c + 1.0, yg - Cave3D.SINK - 1.0, float(bd["yt"]) + 1.0)
		Cave3D._gate = Vector3(x0, x1, yb)
		var col_shelf := 0                                # R10: półki na z = zf przy kolumnach x0 / x1 nad spodem płyty (yb)
		for part in parts:
			var pn := String(part.name)
			for si in part.mesh.get_surface_count():
				var sn := (part.mesh as ArrayMesh).surface_get_name(si)
				var arr := part.mesh.surface_get_arrays(si)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				var rel := _relief_surface(sn)
				if sides.has(sn) and pn.begins_with("Cave%dFace" % i):
					sides[sn] = int(sides[sn]) + 1
				tris += ix.size() / 3
				if sn == "floor":
					floor_v.append_array(vs)
				for t in ix:
					if sn == "jamb_l":
						jamb_lt.append(vs[t])
					elif sn == "jamb_r":
						jamb_rt.append(vs[t])
				if rel:
					rtris += ix.size() / 3
					var lim := Cave3D.RELIEF_MAX + (0.011 if sn == "lip_t" else 0.001)
					for v in vs:
						if zf - v.z < -0.001 or zf - v.z > lim:
							bad_z += 1
						if sn.begins_with("face_"):
							fverts += 1
							deep += 1 if zf - v.z > 0.05 else 0
				for t in ix.size() / 3:
					var a := vs[ix[3 * t]]
					var b := vs[ix[3 * t + 1]]
					var c := vs[ix[3 * t + 2]]
					for ed: Array in [[a, b], [b, c], [c, a]]:
						var k := _edge_key(ed[0], ed[1])
						edges[k] = int(edges.get(k, 0)) + 1
						if rel and sn != "lip_t":
							open.append(k)
						if sn.begins_with("face_"):
							fedge.append(k)
						elif not rel and absf((ed[0] as Vector3).z - zf) < 1e-4 and absf((ed[1] as Vector3).z - zf) < 1e-4:
							zf_seg.append(k)
					if not rel:
						continue
					for ed: Array in [[a, b], [b, c], [c, a]]:
						dirs[ed] = int(dirs.get(ed, 0)) + 1
					if a != b and b != c and c != a:
						var tri := [a, b, c]
						var spts := [a, b, c]
						spts.sort()
						var i0 := tri.find(spts[0])
						var obit := 1 if tri[(i0 + 1) % 3] == spts[1] else 2
						tri_or[spts] = int(tri_or.get(spts, 0)) | obit
					if sn.begins_with("face_") and absf(a.z - zf) < 1e-4 and absf(b.z - zf) < 1e-4 and absf(c.z - zf) < 1e-4:
						if maxf(a.y, maxf(b.y, c.y)) > yb + 0.01:
							var xe := x0 if sn == "face_l" else x1
							var dmin := minf(absf(a.x - xe), minf(absf(b.x - xe), absf(c.x - xe)))
							var dmax := maxf(absf(a.x - xe), maxf(absf(b.x - xe), absf(c.x - xe)))
							if dmin < 0.01 and dmax > 0.02 and Cave3D._relief((a.x + b.x + c.x) / 3.0, (a.y + b.y + c.y) / 3.0) > 0.005:
								col_shelf += 1
					elif sn == "lip_t" or sn.begins_with("jamb_"):
						var z0 := zf - 0.01 if sn == "lip_t" else zf
						if absf(a.z - z0) < 1e-4 and absf(b.z - z0) < 1e-4 and absf(c.z - z0) < 1e-4:
							var dmin := minf(absf(yb - a.y), minf(absf(yb - b.y), absf(yb - c.y)))
							var dmax := maxf(yb - a.y, maxf(yb - b.y, yb - c.y))
							if dmin < 0.01 and dmax > 0.02 and Cave3D._relief((a.x + b.x + c.x) / 3.0, (a.y + b.y + c.y) / 3.0) > 0.005 and Cave3D._rk == -2:
								col_shelf += 1
					var cr := (b - a).cross(c - a)
					var fn := -cr.normalized()
					var big := cr.length() > 2e-5                             # drzazgi < 0,1 cm²: kierunek z położeń float32 niepewny
					if big and cr.z >= 0.0 and absf(fn.z) > 0.02:             # pionowe: stopnie między bryłami (przód z kolejności wierzchołków)
						bad_wind += 1
					if big:
						for j in 3:
							worst_n = maxf(worst_n, rad_to_deg(ns[ix[3 * t + j]].angle_to(fn)))
					for ed: Array in [[a, b], [b, c], [c, a]]:
						var k := _edge_key(ed[0], ed[1])
						if not front.has(k):
							front[k] = []
						(front[k] as Array).append(fn)
		# R1
		for sn: String in sides:
			_check(int(sides[sn]) > 0, "%s: jaskinia %d bez powierzchni %s w węzłach czoła (bryły czół zboczy)" % [id, i, sn])
		_check(bad_z == 0, "%s: jaskinia %d — %d wierzchołków czół poza 0–%.1f m za tłem gry" % [id, i, bad_z, Cave3D.RELIEF_MAX])
		var deep_f := float(deep) / maxf(1.0, float(fverts))
		_check(deep_f >= 0.8, "%s: jaskinia %d — czoło zbocza głębiej niż 5 cm tylko w %.0f%% (płaskie jak tektura)" % [id, i, 100.0 * deep_f])
		# R2, R3
		_check(worst_n <= 5.0, "%s: jaskinia %d — normalna wierzchołka czoła %.1f° od ściany trójkąta (wygładzone: plastelina)" % [id, i, worst_n])
		_check(bad_wind == 0, "%s: jaskinia %d — %d trójkątów czoła tyłem do kamery" % [id, i, bad_wind])
		var h := [0, 0, 0]
		for k in front:
			var l: Array = front[k]
			if l.size() == 2:
				var ang := rad_to_deg((l[0] as Vector3).angle_to(l[1]))
				h[0 if ang < 3.0 else (2 if ang > 30.0 else 1)] += 1
		var ne := maxf(1.0, float(h[0] + h[1] + h[2]))
		_check(h[0] / ne >= 0.25, "%s: jaskinia %d — płaskich styków brył %.0f%% (< 25%%: bryły bez płaskich ścian)" % [id, i, 100.0 * h[0] / ne])
		_check(h[2] / ne >= 0.15, "%s: jaskinia %d — ostrych krawędzi brył %.0f%% (< 15%%: zaokrąglone)" % [id, i, 100.0 * h[2] / ne])
		# R4
		var gaps := 0
		for k: Array in open:
			if int(edges[k]) != 1:
				continue
			var a: Vector3 = k[0]
			var b: Vector3 = k[1]
			if a.y <= yg + 0.02 or b.y <= yg + 0.02:
				continue
			if absf(a.z - zf) > 0.001 or absf(b.z - zf) > 0.001:
				gaps += 1
				if gaps <= 3:
					print("  szczelina %s – %s" % [a, b])
		_check(gaps == 0, "%s: jaskinia %d — %d szczelin na szwach czół (krawędź użyta raz w głębi)" % [id, i, gaps])
		var seam := 0                                     # czoło–zbocze: krawędź czoła na płaszczyźnie tła użyta raz poza kolumną końca płyty
		for k: Array in fedge:
			var a: Vector3 = k[0]
			var b: Vector3 = k[1]
			if int(edges[k]) != 1 or a.y <= yg + 0.02 or b.y <= yg + 0.02:
				continue
			var col := (absf(a.x - x0) < 1e-4 and absf(b.x - x0) < 1e-4) or (absf(a.x - x1) < 1e-4 and absf(b.x - x1) < 1e-4)
			if not col and not (_on_seg(zf_seg, a) and _on_seg(zf_seg, b)):
				seam += 1
				if seam <= 3:
					print("  szew czoło–zbocze %s – %s" % [a, b])
		_check(seam == 0, "%s: jaskinia %d — %d krawędzi czoła bez pary w zboczu (szew czoło–zbocze)" % [id, i, seam])
		# R9: spójny kierunek obiegu — krawędź wewnętrzna tyle razy w jedną stronę, ile w drugą (stopnie w punkcie styku czterech brył: po dwa)
		var unbal := 0
		for k: Array in dirs:
			if int(dirs[k]) - int(dirs.get([k[1], k[0]], 0)) >= 2:
				unbal += 1
		_check(unbal == 0, "%s: jaskinia %d — %d krawędzi brył obieganych w jedną stronę przez dwa trójkąty (odwrócony stopień, znika w odrzucaniu tyłów)" % [id, i, unbal])
		# R10: brak półek na z = zf przy kolumnach x0 / x1 nad yb i brak odwróconych par duplikatów trójkątów brył
		var rev_dup := 0
		for k in tri_or:
			if int(tri_or[k]) == 3:
				rev_dup += 1
		_check(col_shelf == 0, "%s: jaskinia %d — %d półek czoła na płaszczyźnie tła przy kolumnie x0 / x1 nad spodem płyty" % [id, i, col_shelf])
		_check(rev_dup == 0, "%s: jaskinia %d — %d odwróconych par duplikatów trójkątów brył" % [id, i, rev_dup])
		# R8: dno przed czołem tylko między wierzchołkami ościeży na jego wysokości, pod ościeżami za najgłębszą bryłą
		var yf := float(bd["yg"]) + Cave3D.FLOOR_UP
		var fl := _span_at(jamb_lt, yf).y
		var fr := _span_at(jamb_rt, yf).x
		var zs := zf - Cave3D.RELIEF_MAX
		var shelf := 0
		var under := 0
		for v in floor_v:
			if v.z > zs + 0.001 and (v.x < fl - 0.005 or v.x > fr + 0.005):
				shelf += 1
			if v.z <= zs and (v.x < fl - 0.05 or v.x > fr + 0.05):
				under += 1
		_check(floor_v.size() > 0 and fl > x0 and fr < x1, "%s: jaskinia %d — brak dna albo ościeży na jego wysokości (dno %d wierzchołków, ościeża %.2f–%.2f)" % [id, i, floor_v.size(), fl, fr])
		_check(shelf == 0, "%s: jaskinia %d — %d wierzchołków dna przed cofniętym ościeżem (półka u stóp ościeża)" % [id, i, shelf])
		_check(under > 0, "%s: jaskinia %d — pod ościeżami brak dna za bryłami (prześwit w głębi)" % [id, i])
		# R5
		_check(tris <= 105000, "%s: jaskinia %d — %d trójkątów (budżet 105 000)" % [id, i, tris])        # 1.1: ok. 99 tys., bryły kontra płaskie +0,24 ms w 4K
		_check(rtris <= 82000, "%s: jaskinia %d — %d trójkątów brył czół (budżet 82 000)" % [id, i, rtris])
		var same := true
		for part in parts:
			var twin := again.get_node_or_null(NodePath(String(part.name))) as MeshInstance3D
			if twin == null or twin.mesh.get_surface_count() != part.mesh.get_surface_count():
				same = false
				continue
			for si in part.mesh.get_surface_count():
				if _relief_surface((part.mesh as ArrayMesh).surface_get_name(si)):
					same = same and part.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] == twin.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
		_check(same, "%s: jaskinia %d — druga budowa (w tle) dała inne czoła" % [id, i])
		print("[CAVE] %s: jaskinia %d — węzłów %d, trójkątów %d (brył %d), styki płaskie %.0f%% / ostre %.0f%%, normalne do ściany ≤ %.2f°, czoło głębiej niż 5 cm %.0f%%, szczelin %d, budowa %.0f ms" % [id, i, parts.size(), tris, rtris, 100.0 * h[0] / ne, 100.0 * h[2] / ne, worst_n, 100.0 * deep_f, gaps, ms])
	again.free()
	# --flatcave: sam węzeł bryły, płaskie czoła i obrzeże jak do 1.7.937
	var keep := Cave3D.relief
	Cave3D.relief = false
	var flat := Node3D.new()
	Cave3D.build(flat, caves)
	Cave3D.relief = keep
	_check(flat.get_child_count() == caves.size(), "%s: --flatcave zbudowało %d węzłów zamiast %d" % [id, flat.get_child_count(), caves.size()])
	for c in flat.get_children():
		var m := (c as MeshInstance3D).mesh as ArrayMesh
		_check(m.get_surface_count() == 13, "%s: --flatcave — %s ma %d powierzchni (płaska jaskinia 1.7.937: 13)" % [id, c.name, m.get_surface_count()])
		for si in m.get_surface_count():
			_check(m.surface_get_name(si) == "", "%s: --flatcave — %s ma powierzchnię brył %s" % [id, c.name, m.surface_get_name(si)])
	flat.free()

## (7) rama otworu (1.7.938) na mapie `id`: pas między brzegiem skały z modeli (`Rockskin3D.holes`, bez skóry — obrys wnęki) a światłem otworu
## zamyka lico ramy — w sztolni drewniane odrzwia, w pozostałych beton (kratka: także metal) — bez odprysków w świetle otworu; w sztolni
## ciężkie odrzwia stoją przy wylocie, a tuż za nimi (dawne pierwsze odrzwia) żadnych — bez podwójnej ramy, a cały prostokąt sztolni poza
## światłem jest zakryty także bez skóry skały (7d). Wnęki pod tynkiem z modeli: tylko (7b).
func _check_frames(id: String) -> void:
	var m := RockskinTest.map_of(id)
	var rows: Array = m["MAP"]
	var niches: Array = m.get("NICHES", [])
	if niches.is_empty():
		return
	RockskinTest.setup(m)
	Plaster3D.prepare(rows)
	var areas := Rockskin3D.areas(m["FRONT"], rows)
	var conc: Material = Niches3D._mats()["conc"]
	var rock := Level3D.rock_back_material()
	var band_n := 0
	var chip_n := 0
	for i in niches.size():
		var d: Dictionary = niches[i]
		var kind := String(d["kind"])
		var root := Node3D.new()
		Niches3D.build(root, rows, [d], 0)
		var wall: Material = Niches3D._building_wall(d)
		if wall == null:
			wall = Level3D.make_pbr("wall", Level3D.BRICK_PER_M, Color(0.20, 0.20, 0.22), 0.95, 1.0, 1.0, false, "stone")
		var g: Dictionary = Niches3D._geom(d)
		var tris: Array = []                                       # trójkąty zwrócone do kamery albo od niej: [a, b, c, rodzaj]
		var sets := PackedVector3Array()
		for n in root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var xf := Transform3D.IDENTITY
			var p: Node = mi
			while p != root:
				xf = (p as Node3D).transform * xf
				p = p.get_parent()
			var mat := mi.material_override
			var tag := "timber" if String(mi.name) in ["Sets", "Sleepers"] else ("conc" if mat == conc else ("rock" if mat == rock else ("wall" if mat == wall else "other")))
			var f := mi.mesh.get_faces()
			if String(mi.name) == "Sets":
				sets.append_array(xf * f)
			for t in range(0, f.size(), 3):
				var a := xf * f[t]
				var b := xf * f[t + 1]
				var c := xf * f[t + 2]
				var nrm := (b - a).cross(c - a)
				if maxf(a.z, maxf(b.z, c.z)) < Niches3D.WALL_Z - 0.1 or nrm.length() < 1e-9 or absf(nrm.normalized().z) < 0.5:
					continue
				tris.append([a, b, c, tag])
		root.free()
		var name := "%s: wnęka %d (%s)" % [id, i, kind]
		var light: Rect2 = Niches3D.opening(d, rows.size())
		# (7b) bez odprysków ramy w świetle otworu (okno: bez pasa parapetu; kratka ma oprawę w licu)
		var win := kind == "window"
		var inner := Rect2(light.position + Vector2(0.01, 0.12 if win else 0.01), light.size - Vector2(0.02, 0.14 if win else 0.02))
		var chips := 0
		if kind != "vent":
			for t: Array in tris:
				var cen := ((t[0] as Vector3) + (t[1] as Vector3) + (t[2] as Vector3)) / 3.0
				if String(t[3]) in ["conc", "rock", "wall"] and cen.z > Niches3D.WALL_Z + 0.005 and inner.has_point(Vector2(cen.x, cen.y)):
					chips += 1
		_check(chips == 0, "%s: %d ścian odprysków ramy w świetle otworu" % [name, chips])
		chip_n += chips
		# (7a) pas ramy: lico ramy z właściwego materiału przed licem ściany tła (punkty co 4 cm, poza szwami brył)
		if not Niches3D.plastered(d):
			var x0 := float(int(d["c0"])) * T
			var x1 := float(int(d["c1"]) + 1) * T
			var y_top := -float(int(d["r0"])) * T
			var y_floor := -float(int(d["r1"]) + 1) * T
			var rect := Rect2(x0, y_floor, x1 - x0, y_top - y_floor)
			var outer := rect
			for a: Dictionary in areas:
				var hs := Rockskin3D.holes(a, [d])
				if not hs.is_empty():
					outer = hs[0].intersection(rect)
			outer = outer.grow(-(Building3D.CHAMFER + 0.005))
			var hole := light.grow(Building3D.CHAMFER + 0.005)
			var want := "timber" if kind == "drift" else "conc"
			var face: float = float(g["front"]) - 0.03
			var bad := 0
			var y := outer.position.y + 0.017
			while y < outer.end.y:
				var x := outer.position.x + 0.017
				while x < outer.end.x:
					var q := Vector2(x, y)
					if not hole.has_point(q):
						var top := _front_face(tris, q)
						if top.is_empty() or float(top[0]) < face or (top[1] != want and not (kind == "vent" and top[1] == "other")):
							bad += 1
					x += 0.04
				y += 0.04
			_check(bad == 0, "%s: %d punktów ramy bez lica z %s (skała tła, cegła albo dziura)" % [name, bad, want])
			band_n += bad
		# (7c) sztolnia: ciężkie odrzwia przy wylocie, w głębi bez odrzwi tuż za nimi (podwójna rama); (7d) bez skóry skały (--norockskin)
		# cały prostokąt wnęki poza światłem zakryty — bez ramy pas nad stropem sztolni prześwitywał
		if kind == "drift":
			var holes := 0
			var yy := float(g["y_floor"]) + 0.005
			while yy < float(g["y_top"]):
				var xx := float(g["x0"]) + 0.005
				while xx < float(g["x1"]):
					var q := Vector2(xx, yy)
					if not light.has_point(q) and _front_face(tris, q).is_empty():
						holes += 1
					xx += 0.04
				yy += 0.04
			_check(holes == 0, "%s: %d punktów prześwitu w prostokącie sztolni poza światłem (bez skóry skały)" % [name, holes])
			var mouth := false
			var close := 0
			for v in sets:
				mouth = mouth or v.z >= float(g["front"]) - 0.01
				if absf(v.z - (Niches3D.WALL_Z - 0.35)) < 0.25:
					close += 1
			_check(mouth, "%s: brak odrzwi przy wylocie sztolni" % name)
			_check(close == 0, "%s: odrzwia w głębi tuż za wylotem (%d wierzchołków)" % [name, close])
	print("%s: rama otworów — punktów bez lica %d, ścian odprysków %d" % [id, band_n, chip_n])

## Najbliższy kamery trójkąt nad punktem `q` (x, y): [z, rodzaj] albo [].
func _front_face(tris: Array, q: Vector2) -> Array:
	var best := -INF
	var tag := ""
	for t: Array in tris:
		var a: Vector3 = t[0]
		var b: Vector3 = t[1]
		var c: Vector3 = t[2]
		var v0 := Vector2(c.x - a.x, c.y - a.y)
		var v1 := Vector2(b.x - a.x, b.y - a.y)
		var v2 := q - Vector2(a.x, a.y)
		var den := v0.x * v1.y - v1.x * v0.y
		if absf(den) < 1e-12:
			continue
		var u := (v2.x * v1.y - v1.x * v2.y) / den
		var v := (v0.x * v2.y - v2.x * v0.y) / den
		if u < -1e-4 or v < -1e-4 or u + v > 1.0001:
			continue
		var z := a.z + u * (c.z - a.z) + v * (b.z - a.z)
		if z > best:
			best = z
			tag = String(t[3])
	return [] if tag == "" else [best, tag]
