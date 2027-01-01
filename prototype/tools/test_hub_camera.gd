extends SceneTree
## Test kamery przekroju kryjówki „dwa pokłady” (`HUB_LAYOUT_PLAN.md` E3): `Camera2D` z granicami z `SectionCamera.band` (jak w grze:
## kamera 35 px nad stopami gracza, granice poziome z bounds mapy) dla każdego zbliżenia z `Settings.CAM_ZOOM` i proporcji okna 16:9,
## 21:9 i 16:10 (rozciąganie „keep” — kadr świata ma zawsze 640 × 360, reszta okna to pasy):
## (1) dane: `CAM_LOCK` [strop, podłoga] w mapie, pas wiersz podłogi parteru i piwnicy w środku, `EYE_UP` dodatni,
## (2) NORMAL i WIDE: cały pas (strop parteru i podłoga piwnicy) w kadrze w każdym punkcie obu pokładów, w skoku i w pionie, a środek
##     kadru w pionie stoi w miejscu (kamera jedzie tylko w poziomie),
## (3) CLOSE: kadr nie wychodzi poza pas, gracz (stopy i głowa) zawsze w kadrze, na parterze widać cały parter, w piwnicy całą piwnicę,
##     a przy zejściu pionem środek kadru przesuwa się co klatkę najwyżej o tyle, o ile gracz (bez skoków),
## (4) oko kamery 3D (`SectionCamera.eye_up_for`, view3d.gd): kryjówka bierze `EYE_UP`, misja `EYE_UP_M`; przy NORMAL i WIDE oko stoi wewnątrz parteru,
##     co najmniej EYE_ABOVE_FLOOR_M nad jego podłogą (podłoga czyta się jako pokład, a nie kreska), i ponad podłogą piwnicy.
## (5) [STATION-SHOT] ujęcie kamery na stół stanowiska (WORKSHOP_IMMERSION_PLAN.md R1, station_shot.gd) dla każdego stanowiska kryjówki,
##     proporcji 16:9, 21:9, 16:10 i szerokości karty (wolny pas 36% i 50% ekranu): blat w środku wolnego pasa i w kadrze w pionie,
##     bryła stołu przed kamerą i w kadrze w pionie, gracz przy znaczniku nie zasłania blatu, oko przed płaszczyzną gry na wysokości
##     stojącego; tryb pracy stołu konserwacji (SERVICE_WORK_PLAN.md D1): płótno w kadrze, oko stojącego; najazd ≤ 0,45 s i przerywalny, „Reduce effects” — cięcie (StationShot.step). Zbliżenie gry (Settings.CAM_ZOOM) nie zmienia ujęcia — kamera jedzie do stałego kadru.
## (6) [FOG-STRIP] pas obrazu poza kadrem gry dla mgły wolumetrycznej (`SectionCamera.fog_rows`): nigdy za niski, skokami, bez przebudowy
##     obrazu w kadrze hali Żyły, przy powolnym odjeździe pod raportem i przy oględzinach broni.
## godot --headless --path prototype -s tools/test_hub_camera.gd   → ma wypisać PASS
const SectionCamera := preload("res://scripts/section_camera.gd")
const StationShot := preload("res://scripts/station_shot.gd")
const CleanTable := preload("res://scripts/clean_table.gd")
## Stanowiska kryjówki: znak mapy → skrypt (jak tools/test_interact.gd)
const STATIONS := {"p": "res://scripts/locker_station.gd", "j": "res://scripts/service_bench.gd", "h": "res://scripts/workshop.gd",
	"x": "res://scripts/press_bench.gd", "z": "res://scripts/pyro_bench.gd", "c": "res://scripts/lab_bench.gd", "d": "res://scripts/lathe_bench.gd"}
const ASPECTS := {"16:9": 16.0 / 9.0, "21:9": 21.0 / 9.0, "16:10": 1.6}
const BANDS := [Vector2(0.0, 0.36), Vector2(0.0, 0.5)]   ## wolne pasy węższe niż w grze (karta bierze najwyżej 0,4 okna — workshop_ui.gd CARD_MAX_W)
const Hub := preload("res://scripts/maps/z1_hub.gd")
const Mission := preload("res://scripts/maps/z1_m1.gd")
const TILE := 16.0
const PX := 1.8 / 22.0                     ## m na px świata (Level3D.PX)
const CAM_OFF_Y := -35.0                   ## player.tscn: Camera2D 35 px nad stopami
const BASE := Vector2(640, 360)            ## project.godot: viewport_width × viewport_height, stretch „keep”
const HEAD_PX := 22.0                      ## sylwetka gracza nad stopami
const EYE_ABOVE_FLOOR_M := 2.5
const WINDOWS := {"16:9": Vector2i(2560, 1440), "21:9": Vector2i(3440, 1440), "16:10": Vector2i(1920, 1200)}
var _fail := 0
var _cam: Camera2D
var _anchor: Node2D

func _check(ok: bool, msg: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + msg)
	if not ok:
		_fail += 1

## Kadr świata przy rozciąganiu „keep”: zawsze BASE (okno o innych proporcjach dostaje pasy).
func _visible_size(_win: Vector2i) -> Vector2:
	return BASE

## Środek kadru dla gracza o stopach w `feet` przy zoomie `z` (prawdziwy Camera2D z granicami).
func _center(feet: Vector2, z: float, band: Vector2i, w: float) -> Vector2:
	_anchor.position = feet
	_cam.zoom = Vector2(z, z)
	_cam.limit_left = 0
	_cam.limit_right = int(w)
	_cam.limit_top = band.x
	_cam.limit_bottom = band.y
	_cam.force_update_scroll()
	return _cam.get_screen_center_position()

func _init() -> void:
	root.size = Vector2i(BASE)
	_anchor = Node2D.new()
	root.add_child(_anchor)
	_cam = Camera2D.new()
	_cam.position = Vector2(0.0, CAM_OFF_Y)
	_anchor.add_child(_cam)
	_cam.make_current()
	process_frame.connect(_run, CONNECT_ONE_SHOT)

func _run() -> void:
	var consts := (Hub as GDScript).get_script_constant_map()
	var cl: Array = consts.get("CAM_LOCK", [])
	var rows: Array = consts.get("MAP", [])
	_check(cl.size() == 2 and int(cl[0]) < int(cl[1]), "CAM_LOCK [strop, podłoga] w danych kryjówki (%s)" % str(cl))
	if cl.size() != 2:
		_finish()
		return
	var lock := Vector2i(int(cl[0]), int(cl[1]))
	var w := float((rows[0] as String).length()) * TILE if not rows.is_empty() else 53.0 * TILE
	var parter := 9 * TILE                  # wiersz podłogi parteru (z1_hub.gd: znaczniki w wierszu 8)
	var cellar := 14 * TILE                 # wiersz podłogi piwnicy
	var band_top := float(lock.x) * TILE
	var band_bot := float(lock.y + 1) * TILE
	_check(lock.x * TILE < parter - 4.0 * TILE and lock.y * TILE == cellar, "pas: strop nad parterem, dół na podłodze piwnicy (%d–%d)" % [lock.x, lock.y])
	var eye_hub := float(consts.get("EYE_UP", -1.0))
	_check(eye_hub > 0.0, "EYE_UP w danych kryjówki (%.2f m)" % eye_hub)
	var xs := [3.0 * TILE, 12.0 * TILE, 23.5 * TILE, 40.0 * TILE, 50.0 * TILE]
	var zooms := _settings_array("CAM_ZOOM")
	var names := _settings_array("CAM_NAMES")
	_check(zooms.size() == 3 and names.size() == 3, "Settings.CAM_ZOOM i CAM_NAMES odczytane z settings.gd (%s)" % str(zooms))
	for wn in WINDOWS:
		var vis := _visible_size(WINDOWS[wn])
		for zi in zooms.size():
			var z := float(zooms[zi])
			var name := "%s %s" % [names[zi], wn]
			var h := vis.y / z
			var band := SectionCamera.band(lock, TILE, h)
			var fits := h >= band_bot - band_top
			# punkty: stopy na obu pokładach, w skoku (40 px) i w pionie co 2 px od parteru do piwnicy
			var pts: Array = []
			for x in xs:
				pts.append(Vector2(x, parter))
				pts.append(Vector2(x, parter - 40.0))
				pts.append(Vector2(x, cellar))
				pts.append(Vector2(x, cellar - 40.0))
			var shaft: Array = []
			var y := parter
			while y <= cellar:
				shaft.append(Vector2(23.5 * TILE, y))
				y += 2.0
			if fits:
				var all_in := true
				var ys := {}
				for p in pts + shaft:
					var c := _center(p, z, band, w)
					ys[snappedf(c.y, 0.01)] = true
					if c.y - h * 0.5 > band_top + 0.5 or c.y + h * 0.5 < band_bot - 0.5:
						all_in = false
				_check(all_in, "%s: strop parteru i podłoga piwnicy zawsze w kadrze (kadr %.0f px, pas %.0f px)" % [name, h, band_bot - band_top])
				_check(ys.size() == 1, "%s: środek kadru w pionie stały (%d wartości)" % [name, ys.size()])
			else:
				var inside := true
				var seen := true
				for p in pts + shaft:
					var c := _center(p, z, band, w)
					if c.y - h * 0.5 < band_top - 0.5 or c.y + h * 0.5 > band_bot + 0.5:
						inside = false
					if (p as Vector2).y - HEAD_PX < c.y - h * 0.5 or (p as Vector2).y > c.y + h * 0.5:
						seen = false
				_check(inside, "%s: kadr (%.0f px) nie wychodzi poza pas" % [name, h])
				_check(seen, "%s: gracz zawsze w kadrze (stopy i głowa)" % name)
				var cp := _center(Vector2(12.0 * TILE, parter), z, band, w)
				var cc := _center(Vector2(12.0 * TILE, cellar), z, band, w)
				_check(cp.y - h * 0.5 <= band_top + 0.5 and cp.y + h * 0.5 >= parter + 0.5,
					"%s: na parterze cały parter w kadrze (%.0f–%.0f px)" % [name, cp.y - h * 0.5, cp.y + h * 0.5])
				_check(cc.y + h * 0.5 >= band_bot - 0.5 and cc.y - h * 0.5 <= parter + TILE - 0.5,
					"%s: w piwnicy cała piwnica w kadrze (%.0f–%.0f px)" % [name, cc.y - h * 0.5, cc.y + h * 0.5])
				var jump := 0.0
				var prev := _center(shaft[0], z, band, w).y
				for i in range(1, shaft.size()):
					var cy := _center(shaft[i], z, band, w).y
					jump = maxf(jump, absf(cy - prev))
					prev = cy
				_check(jump <= 2.0 + 0.01, "%s: zejście pionem bez skoku kadru (największy krok %.2f px przy 2 px gracza)" % [name, jump])
			if zi <= 1:
				# oko kamery 3D ponad środkiem kadru: wewnątrz parteru, wyraźnie nad jego podłogą
				var c := _center(Vector2(23.5 * TILE, parter), z, band, w)
				var eye_y := c.y - eye_hub / PX
				_check(eye_y > band_top + TILE and eye_y < parter, "%s: oko w obrębie parteru (y %.0f px, parter %.0f–%.0f)" % [name, eye_y, band_top + TILE, parter])
				_check((parter - eye_y) * PX >= EYE_ABOVE_FLOOR_M,
					"%s: oko %.2f m nad podłogą parteru (≥ %.1f m)" % [name, (parter - eye_y) * PX, EYE_ABOVE_FLOOR_M])
	var hub_lvl := Node.new()
	hub_lvl.set_script(_level_stub(eye_hub))
	var m_lvl := Node.new()
	m_lvl.set_script(_level_stub(float((Mission as GDScript).get_script_constant_map().get("EYE_UP", -1.0))))
	_check(is_equal_approx(SectionCamera.eye_up_for(hub_lvl), eye_hub), "eye_up_for: kryjówka %.2f m" % SectionCamera.eye_up_for(hub_lvl))
	_check(is_equal_approx(SectionCamera.eye_up_for(m_lvl), SectionCamera.EYE_UP_M), "eye_up_for: misja bez EYE_UP → %.2f m" % SectionCamera.eye_up_for(m_lvl))
	_check(is_equal_approx(SectionCamera.eye_up_for(null), SectionCamera.EYE_UP_M), "eye_up_for: bez mapy → EYE_UP_M")
	hub_lvl.free()
	m_lvl.free()
	_station_shots(rows)
	_fog_strip()
	_finish()

## (6) Pas nad kadrem: `need` jak w view3d.gd `_sync_camera` dla obrazu 2160 wierszy. Zwraca liczbę przebudów na drodze od zoomu `z0` do `z1`.
func _fog_need(z: float) -> float:
	return 2160.0 * 2.0 * SectionCamera.EYE_UP_M / (BASE.y / z * PX)

func _fog_path(start: int, z0: float, z1: float) -> Array:
	var rows := start
	var changes := 0
	var low := false
	for i in 121:
		var need := _fog_need(lerpf(z0, z1, i / 120.0))
		var r := SectionCamera.fog_rows(rows, need)
		changes += 1 if r != rows else 0
		rows = r
		low = low or float(rows) < need or rows % SectionCamera.FOG_ROWS_STEP != 0
	return [rows, changes, low]

func _fog_strip() -> void:
	for z: float in _settings_array("CAM_ZOOM"):
		var base := SectionCamera.fog_rows(0, _fog_need(z))
		_check(base >= _fog_need(z) and base < _fog_need(z) + 32.0, "[FOG-STRIP] zoom %.1f: pas %d wierszy przy potrzebnych %.0f" % [z, base, _fog_need(z)])
		var arena := _fog_path(base, z, minf(z, 1.5))             # hala Żyły: kadr całej hali, potem powrót
		var back := _fog_path(int(arena[0]), minf(z, 1.5), z)
		_check(int(arena[1]) + int(back[1]) == 0 and not arena[2] and not back[2], "[FOG-STRIP] zoom %.1f: kadr hali Żyły i powrót bez przebudowy obrazu" % z)
		var res := _fog_path(SectionCamera.fog_rows(base, _fog_need(z * 1.75)), z * 1.75, z * 1.4)      # raport: skok zbliżenia, potem odjazd
		_check(int(res[1]) == 0 and not res[2], "[FOG-STRIP] zoom %.1f: odjazd kamery pod raportem bez przebudowy obrazu" % z)
		_check(SectionCamera.fog_rows(int(res[0]), _fog_need(z)) <= int(res[0]), "[FOG-STRIP] zoom %.1f: po raporcie pas nie rośnie" % z)
	_check(SectionCamera.fog_rows(672, 0.0, true) == 672 and SectionCamera.fog_rows(672, -300.0, true) == 672, "[FOG-STRIP] oględziny broni: pas zostaje")
	_check(SectionCamera.fog_rows(672, 900.0, true) == 0 and SectionCamera.fog_rows(0, 400.0, true) == 0, "[FOG-STRIP] oględziny: za niski pas znika, a nowy nie powstaje")
	_check(SectionCamera.fog_rows(672, 0.0) == 0, "[FOG-STRIP] kamera bez przesunięcia obiektywu: bez pasa")

## (5) Ujęcia stanowisk (R1): bryły w przybliżeniu — stół ±0,7 m wokół punktu celowania, od podłogi do blatu, ±0,35 m w głąb; gracz
## ±0,25 m, 1,8 m wzrostu, na płaszczyźnie gry przy znaczniku.
func _station_shots(rows: Array) -> void:
	var bad: Array = []
	var n := 0
	for r in rows.size():
		var line := String(rows[r])
		for c in line.length():
			if not STATIONS.has(line[c]):
				continue
			var st: Node2D = load(STATIONS[line[c]]).new()
			var marker := Vector2(c * TILE + TILE * 0.5, (r + 1) * TILE)
			var models: Array = st.get("models")
			var shot: Dictionary = st.get("shot")
			st.free()
			var t := StationShot.target(marker, models, shot)
			var floor_y := -marker.y * PX
			for an in ASPECTS:
				var asp: float = ASPECTS[an]
				for band in BANDS:
					n += 1
					var tag := "%s %s pas %.2f" % [line[c], an, band.y]
					var fr := StationShot.frame(marker, models, shot, asp, band)
					var eye: Vector3 = fr["eye"]
					var pt := StationShot.project(t, fr, asp)
					var u := (pt.x + 1.0) * 0.5
					if pt.z <= 0.0 or absf(u - StationShot.band_center(band)) > 0.01 or pt.y < -0.6 or pt.y > 0.3:
						bad.append("%s: blat %.2f/%.2f" % [tag, u, pt.y])
					var lo := Vector2(INF, INF)
					var hi := Vector2(-INF, -INF)
					for i in 8:
						var p := AABB(Vector3(t.x - 0.7, floor_y, t.z - 0.35), Vector3(1.4, t.y - floor_y, 0.7)).get_endpoint(i)
						var q := StationShot.project(p, fr, asp)
						if q.z <= 0.0:
							lo = Vector2(-INF, -INF)
							break
						lo = lo.min(Vector2(q.x, q.y))
						hi = hi.max(Vector2(q.x, q.y))
					var mid := ((lo.x + hi.x) * 0.5 + 1.0) * 0.5
					if lo.y < -1.0 or hi.y > 1.0 or mid < band.x or mid > band.y:
						bad.append("%s: stół %s–%s" % [tag, str(lo), str(hi)])
					var plo := Vector2(INF, INF)
					var phi := Vector2(-INF, -INF)
					var px0 := marker.x * PX
					for i in 8:
						var q := StationShot.project(AABB(Vector3(px0 - 0.25, floor_y, -0.2), Vector3(0.5, 1.8, 0.4)).get_endpoint(i), fr, asp)
						plo = plo.min(Vector2(q.x, q.y))
						phi = phi.max(Vector2(q.x, q.y))
					if Rect2(plo, phi - plo).has_point(Vector2(pt.x, pt.y)):
						bad.append("%s: gracz zasłania blat" % tag)
					var top := bool(StationShot.param(shot, "top"))            # I2: z góry na ławę — oko nad głową, bliżej płaszczyzny gry
					if eye.z < (0.4 if top else 1.0) or eye.y - floor_y < (2.2 if top else 1.2) or eye.y - floor_y > (2.9 if top else 2.2):
						bad.append("%s: oko %s" % [tag, str(eye)])
	print("[STATION-SHOT] %d ujęć, najazd %.2f s" % [n, StationShot.TIME])
	_check(n >= 7 * ASPECTS.size() * BANDS.size() and bad.is_empty(), "[STATION-SHOT] blat w wolnym pasie, stół w kadrze, gracz nie zasłania%s" % ("" if bad.is_empty() else " — " + "; ".join(bad.slice(0, 6))))
	_work_shot(rows)
	# waga najazdu z kroków 60 kl./s: pełny najazd w ≤ 0,45 s, odwrót od bieżącej wagi, „Reduce effects” — cięcie
	var w := 0.0
	var t_in := 0.0
	while w < 1.0 and t_in < 2.0:
		w = StationShot.step(w, 1.0, 1.0 / 60.0, false)
		t_in += 1.0 / 60.0
	var mid := 0.0
	for i in 10:
		mid = StationShot.step(mid, 1.0, 1.0 / 60.0, false)
	var rev := StationShot.step(mid, 0.0, 1.0 / 60.0, false)
	_check(t_in <= 0.45 + 0.02 and rev < mid and rev > 0.0, "[STATION-SHOT] najazd %.2f s (≤ 0,45 s z dokładnością do klatki), zamknięcie w trakcie — odwrót od %.2f do %.2f" % [t_in, mid, rev])
	_check(StationShot.step(0.0, 1.0, 1.0 / 60.0, true) == 1.0 and StationShot.step(1.0, 0.0, 1.0 / 60.0, true) == 0.0, "[STATION-SHOT] Reduce effects — cięcie zamiast najazdu")

## Tablica stałej z settings.gd (autoload — skrypt `-s` go nie skompiluje, więc czytamy tekst źródła).
## (5) Tryb pracy stołu konserwacji (SERVICE_WORK_PLAN.md D1, `shot.work`): oko na wysokości oczu, całe płótno z kołyską w kadrze nad paskiem
## faz (dolne 15% ekranu), szerokość płótna ≥ 45% ekranu; przejście z ujęcia karty (`blend`) zaczyna i kończy dokładnie w obu kadrach.
func _work_shot(rows: Array) -> void:
	var bad: Array = []
	var n := 0
	for r in rows.size():
		var c := String(rows[r]).find("j")
		if c < 0:
			continue
		var st: Node2D = load(STATIONS["j"]).new()
		var marker := Vector2(c * TILE + TILE * 0.5, (r + 1) * TILE)
		var models: Array = st.get("models")
		var shot: Dictionary = st.get("shot")
		st.free()
		var work: Dictionary = shot.get("work", {})
		var o := Vector3((marker.x + float(models[0][1])) * PX, -marker.y * PX, float(models[0][2]))
		for an in ASPECTS:
			n += 1
			var asp: float = ASPECTS[an]
			var fr := StationShot.frame(marker, models, work, asp, Vector2(0.0, 1.0))
			var lo := Vector2(INF, INF)
			var hi := Vector2(-INF, -INF)
			for x in [CleanTable.CANVAS_X.x, CleanTable.CANVAS_X.y]:
				for z in [CleanTable.CANVAS_Z.x, CleanTable.CANVAS_Z.y]:
					var q := StationShot.project(o + Vector3(x, CleanTable.CANVAS_Y, z), fr, asp)
					lo = lo.min(Vector2(q.x, q.y))
					hi = hi.max(Vector2(q.x, q.y))
					if q.z <= 0.0:
						bad.append("%s: płótno za kamerą" % an)
			var eye_h: float = (fr["eye"] as Vector3).y + marker.y * PX
			if lo.x < -0.97 or hi.x > 0.97 or lo.y < -0.7 or hi.y > 0.9 or (an == "16:9" and hi.x - lo.x < 0.9):
				bad.append("%s: płótno %s–%s" % [an, str(lo), str(hi)])
			if eye_h < 1.45 or eye_h > 1.75 or (fr["eye"] as Vector3).z < 0.3:
				bad.append("%s: oko %.2f m, z %.2f" % [an, eye_h, (fr["eye"] as Vector3).z])
			var card := StationShot.frame(marker, models, shot, asp, BANDS[0])
			if StationShot.blend(card, fr, 0.0) != card or StationShot.blend(card, fr, 1.0) != fr:
				bad.append("%s: przejście nie kończy w kadrach" % an)
			print("[STATION-SHOT] praca %s: płótno x %.2f…%.2f, y %.2f…%.2f" % [an, lo.x, hi.x, lo.y, hi.y])
	_check(n == ASPECTS.size() and bad.is_empty(), "[STATION-SHOT] tryb pracy stołu konserwacji: płótno w kadrze, oko stojącego%s" % ("" if bad.is_empty() else " — " + "; ".join(bad)))

func _settings_array(cname: String) -> Array:
	var src := FileAccess.get_file_as_string("res://scripts/settings.gd")
	var re := RegEx.create_from_string("const " + cname + r" := (\[[^\]]*\])")
	var m := re.search(src)
	if m == null:
		return []
	var v = JSON.parse_string(m.get_string(1))
	return v if v is Array else []

## Węzeł z polem `eye_up` jak level.gd.
func _level_stub(v: float) -> GDScript:
	var g := GDScript.new()
	g.source_code = "extends Node\nvar eye_up := %f\n" % v
	g.reload()
	return g

func _finish() -> void:
	print("[HUB-CAMERA] " + ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	quit(1 if _fail > 0 else 0)
