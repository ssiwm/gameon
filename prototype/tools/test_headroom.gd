extends SceneTree
## Wrogowie mieszczą się w świecie (Kapłan 1.7.826, reszta CLEARANCE_PLAN.md 1.7.827). Kapłan ma model 3,6 m (44 px), a ciało 32 px — nawigacja
## wpuszczała go pod kładki 2 kafle nad podłogą (spód 29 px) i deski szły modelowi przez pierś. Sprawdza:
## - dane: `tall` w enemy_defs (Kapłan „avoid”, Rzeźnik / Wołek / Podsłuchacz / Żerca „squeeze”), `tall_need` = `hurt_h` = wysokość modelu
##   (enemy3d.gd SPEC `fit`); każdy rodzaj z modelem wyższym niż prześwit pod kładką 2 kafle nad podłogą ma `tall`, Stalker (SPEC `phase`) nie;
## - level.gd `room_above` (kładka `-` / `=` o grubości z Level3D.DECK_H, skała, brak stropu, ściana) i `wall_scan` (lico ściany w pasie wysokości);
## - znaczniki wysokich na mapach mają nad stopami miejsce na model na całej szerokości ciała (od 1.7.1152 także tych, którzy się schylają);
## - widok, Kapłan: gesty (rytuał, wezwanie, błogosławieństwo) bez stropu sięgają wyżej niż model, a z `ceiling` wierzch skórowanej siatki zostaje
##   pod stropem (kładka 3 kafle nad podłogą — 45,2 px, skała — 48 px), nad kolumnami niskiej kładki tuż przed nim — pod jej spodem (29,2 px);
## - widok, ręce pod stropem u innych (E1): Rzeźnik — zapowiedź z tasakiem nad głową pod stropem 48 px, Wołek — zapowiedź pod 32 px;
## - widok, schylanie (E4): każdy „squeeze” i Kapłan (gdy trafi pod kratę) pod stropem 28 px — wierzch ≤ 28,5 px w spoczynku, marszu,
##   zapowiedzi i ciosie, stopy na ziemi jak bez stropu (±1,5 px); po wyjściu spod kraty się prostuje;
## - widok, ściana (E2): ściana przed nim w zasięgu jego gestów — dłonie, głowa i ciało wchodzą w nią najwyżej 2 px, tasak 4 px;
## - Stalker przenika (E5): z sondą ściany poza identyczna jak bez niej; krawędź przenikania — okno kafli, rdzeń, głębokość za kratą
##   i w ścianie (`phase_depth_px`), bez przeszkody efekt wyłączony;
## - Stalker pod litą skałą (STALKER_PLAN.md ST4.1, SPEC `duck`): pod 48 px cała siatka w spoczynku i marszu pod stropem, w zapowiedzi i ciosie
##   głowa i barki, pod 28 px schyla się najwyżej o 10 px i resztę przenika; wejście i wyjście płynne i takie same przy 30 i 120 kl./s;
##   `level.gd _no_deck`: kładki i kraty nie są dla niego stropem.
## Wejście pod niską kładkę w symulacji, strefę trafień schylonego i szarżę w kratę sprawdza `--enemytest`, modele na prawdziwych mapach —
## `tools/clip_audit.gd`.
##   godot --headless --path prototype -s tools/test_headroom.gd
const Enemy3D := preload("res://scripts/enemy3d.gd")
const PX := 1.8 / 22.0
const TILE := 16.0
const TOL := 0.5                            ## px: zapas pomiaru skórowanej siatki
const DECK_FROM := 8.0                      ## px przed osią: tu zaczyna się kolumna kładki, gdy stanął przed nią (enemy.gd `_headroom_guard`: przód ciała 7 px)
var Level: GDScript
var Level3D: GDScript
var EnemyDefs: GDScript
var _failed := 0
var _frames := 0
var _room := INF                            ## strop z `_ceiling`: tyle px nad stopami…
var _from := -INF                           ## …w kolumnach dalej niż tyle px w przód od osi ciała
var _wall := INF                            ## ściana z `_wallf`: tyle px przed osią (w prawo)
var _grid: Array = []                       ## siatka `_cell` krawędzi przenikania Stalkera
var _kind_skin := {}                        ## rodzaj → [[wierzchołki, kości, wagi, broń?] na powierzchnię, kości wiązań, pozy wiązań]
var _verts: PackedVector3Array
var _bones: PackedInt32Array
var _weights: PackedFloat32Array
var _bind_bone: PackedInt32Array
var _bind_pose: Array = []

func _process(_d: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false                        # skrypty z autoloadami (level.gd, enemy_defs.gd) dopiero po pierwszej klatce
	Level = load("res://scripts/level.gd")
	Level3D = load("res://scripts/level3d.gd")
	EnemyDefs = load("res://scripts/enemy_defs.gd")
	_test_defs()
	_test_room_above()
	_test_wall_scan()
	_test_forms()
	_test_markers()
	_test_view()
	_test_caps()
	_test_squeeze()
	_test_walls()
	_test_stalker()
	_test_duck()
	_test_phase()
	_finish()
	return true

func _test_defs() -> void:
	var low := 2.0 * TILE - float(Level3D.DECK_H["-"]) * TILE            # 29,2 px: prześwit pod kładką 2 kafle nad podłogą
	var missing: Array = []
	for kind in EnemyDefs.DEFS:
		var fit: Array = (Enemy3D.SPEC.get(kind, {}) as Dictionary).get("fit", [])
		var mode := String(EnemyDefs.tall_mode(kind))
		if mode != "":
			var need := float(EnemyDefs.tall_need(kind))
			_check("%s: tall „%s”, potrzeba %.0f px = hurt_h = wysokość modelu (SPEC fit %s)" % [kind, mode, need, str(fit)], mode in ["avoid", "squeeze"]
				and fit.size() == 2 and String(fit[0]) == "height" and is_equal_approx(float(fit[1]), need)
				and is_equal_approx(float(EnemyDefs.value(kind, "hurt_h")), need))
		elif fit.size() == 2 and String(fit[0]) == "height" and float(fit[1]) > low and not bool((Enemy3D.SPEC[kind] as Dictionary).get("phase", false)):
			missing.append(kind)
	_check("każdy rodzaj z modelem wyższym niż %.1f px ma `tall`%s" % [low, (" — brak: " + ", ".join(missing)) if not missing.is_empty() else ""], missing.is_empty())
	_check("Kapłan omija, Rzeźnik / Wołek / Podsłuchacz / Żerca się przeciskają (D1)", EnemyDefs.tall_mode("kaplan") == "avoid"
		and ["rzeznik", "wolek", "podsluchacz", "zerca"].all(func(k): return EnemyDefs.tall_mode(k) == "squeeze"))
	_check("Stalker przenika (SPEC phase), bez `tall`", bool((Enemy3D.SPEC["stalker"] as Dictionary).get("phase", false)) and EnemyDefs.tall_mode("stalker") == "")

## Siatka 6×5: podłoga w wierszu 4 (stopy na 64 px), w wierszu 2 kładki `-` i `=` (2 kafle nad podłogą), w wierszu 0 skała, w wierszu 3 ściana.
func _test_room_above() -> void:
	var g := ["....#.", "......", "..-=..", ".....#", "######"]
	var solid := func(c: int, r: int) -> bool:
		if r < 0 or r >= g.size() or c < 0 or c >= (g[0] as String).length():
			return true
		var ch := (g[r] as String)[c]
		return Level.KINDS.has(ch) and int(Level.KINDS[ch][2]) == 0
	var deck := func(c: int, r: int) -> float:
		if r < 0 or r >= g.size() or c < 0 or c >= (g[0] as String).length():
			return 0.0
		return float(Level3D.DECK_H.get((g[r] as String)[c], 0.0))
	var feet := 4.0 * TILE
	var got := []
	for c in 6:
		got.append(snappedf(Level.room_above(c, feet, 80.0, solid, deck), 0.01))
	var want := [80.0, 80.0, snappedf(feet - (2.0 + float(Level3D.DECK_H["-"])) * TILE, 0.01), snappedf(feet - (2.0 + float(Level3D.DECK_H["="])) * TILE, 0.01), 48.0, 0.0]
	_check("room_above: bez stropu limit, pod `-` 29,2 px, pod `=` 28,2 px (spód deski jak w 3D), skała 3 kafle wyżej 48 px, ściana 0 — %s" % str(got), got == want)
	var rock := []
	for c in 6:
		rock.append(Level.room_above(c, feet, 80.0, solid, Callable(Level, "_no_deck")))
	_check("rock_headroom (Stalker): pod kładką i kratą limit, pod skałą 48 px, ściana 0 — %s" % str(rock), rock == [80.0, 80.0, 80.0, 80.0, 48.0, 0.0])
	_check("room_above: limit 44 przycina skałę 48 px do 44", is_equal_approx(Level.room_above(4, feet, 44.0, solid, deck), 44.0))
	_check("room_above: poza siatką (synteza testów daleko od mapy) — 0", is_equal_approx(Level.room_above(-5, feet, 44.0, solid, deck), 0.0))

## `wall_scan` na siatce z `_test_room_above` (stopy na 64 px, oś w kolumnie 2): lico ściany w pasie wysokości, pomosty się nie liczą,
## poza siatką bryła, `limit`.
func _test_wall_scan() -> void:
	var g := ["....#.", "......", "..-=..", ".....#", "######"]
	var solid := func(c: int, r: int) -> bool:
		if r < 0 or r >= g.size() or c < 0 or c >= (g[0] as String).length():
			return true
		var ch := (g[r] as String)[c]
		return Level.KINDS.has(ch) and int(Level.KINDS[ch][2]) == 0
	var feet := 4.0 * TILE
	var x := 2.5 * TILE
	var got := [Level.wall_scan(x, feet, 2.0, 14.0, 1.0, 80.0, solid), Level.wall_scan(x, feet, 20.0, 30.0, 1.0, 50.0, solid),
		Level.wall_scan(x, feet, 2.0, 14.0, -1.0, 80.0, solid), Level.wall_scan(x, feet, 2.0, 14.0, -1.0, 30.0, solid),
		Level.wall_scan(x, feet, 50.0, 60.0, 1.0, 80.0, solid)]
	_check("wall_scan: ściana w pasie 2–14 px 40 px w prawo, kładki w pasie 20–30 się nie liczą (limit 50), w lewo krawędź siatki 40 px, limit 30, skała 3 kafle wyżej 24 px — %s" % str(got),
		got == [40.0, 50.0, 40.0, 30.0, 24.0])
	# z `deck` (level.gd `wall_dist`, tylko obraz): krawędź kładki zwrócona do ciała w pasie to lico — oś w kolumnie 1: płyta `-` w kolumnie 2
	# (spód 29,2 px) w pasie 20–30 px 8 px w prawo; oś w kolumnie 2 (pod `-`): `=` w kolumnie 3 ciągnie tę samą kładkę — strop, nie lico;
	# pas 2–14 px pod kładkami — ściana w kolumnie 5
	var deck := func(c: int, r: int) -> float:
		if r < 0 or r >= g.size() or c < 0 or c >= (g[0] as String).length():
			return 0.0
		return float(Level3D.DECK_H.get((g[r] as String)[c], 0.0))
	var x1 := 1.5 * TILE
	var got_d := [Level.wall_scan(x1, feet, 20.0, 30.0, 1.0, 50.0, solid, deck), Level.wall_scan(x, feet, 20.0, 30.0, 1.0, 50.0, solid, deck),
		Level.wall_scan(x1, feet, 2.0, 14.0, 1.0, 80.0, solid, deck), Level.wall_scan(x1, feet, 20.0, 28.0, 1.0, 50.0, solid, deck)]
	_check("wall_scan z kładkami: krawędź `-` w pasie 20–30 px 8 px w prawo, pod kładką jej ciąg dalej (`=`) to strop (limit 50), pas 2–14 ściana 56 px, pas 20–28 pod płytą (spód 29,2) — limit — %s" % str(got_d),
		got_d == [8.0, 50.0, 56.0, 50.0])

## Pamięć kafli (level.gd `_forms_now`): `headroom` i `wall_dist` na prawdziwych mapach dają co do joty to samo co `room_above` i `wall_scan`
## liczone wprost, także zaraz po zmianie w tej samej klatce — zamurowany kafel, wykopana skała, nowe wiersze mapy.
func _test_forms() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var asked := 0
	var wrong := []
	for id: String in ["z1_m1", "z1_m2", "z1_m3", "z1_b1", "z1_hub"]:
		var lv: Node2D = Level.new()
		var rows: Array = (Level.MAPS[id] as GDScript).get_script_constant_map()["MAP"]
		lv._map = rows.duplicate()
		var wide := (rows[0] as String).length()
		var spot := Vector2i(rng.randi_range(4, wide - 5), rng.randi_range(4, rows.size() - 5))
		for stage in 5:
			match stage:
				1: lv._wall_cells[spot] = "Test"
				2: lv._wall_cells.erase(spot)
				3: lv._dig_cells[spot] = true
				4:
					lv._dig_cells.clear()
					var turned: Array = rows.duplicate()
					turned.reverse()
					lv._map = turned
			for i in 400:
				var near := i % 2 == 0
				var x := (float(spot.x) + rng.randf_range(-4.0, 5.0)) * TILE if near else rng.randf_range(-40.0, wide * TILE + 40.0)
				var y := float(spot.y + rng.randi_range(0, 5)) * TILE if near else float(rng.randi_range(0, rows.size() + 1)) * TILE
				y += [0.0, 0.0, rng.randf_range(-8.0, 8.0)][i % 3]
				var lim := rng.randf_range(8.0, 100.0)
				var h0 := rng.randf_range(-20.0, 40.0)
				var h1 := h0 + rng.randf_range(0.5, 40.0)
				var dir := 1.0 if rng.randf() < 0.5 else -1.0
				asked += 2
				if lv.headroom(x, y, lim) != Level.room_above(int(floor(x / TILE)), y, lim, lv._is_solid, lv._deck_thickness):
					wrong.append("strop %s/%d (%.1f, %.1f)" % [id, stage, x, y])
				if lv.wall_dist(x, y, h0, h1, dir, lim) != Level.wall_scan(x, y, h0, h1, dir, lim, lv._is_solid, lv._deck_thickness):
					wrong.append("ściana %s/%d (%.1f, %.1f)" % [id, stage, x, y])
		lv.free()
	_check("pamięć kafli: %d pytań o strop i ściany na 5 mapach, także zaraz po zmianie mapy — jak bez pamięci %s" % [asked, str(wrong.slice(0, 3))], wrong.is_empty() and asked == 20000)

## Znaczniki wysokich wrogów (`tall`, Level.THREAT_CHARS) na wszystkich mapach: nad stopami tyle miejsca, ile model, w każdej kolumnie, w której
## stoi ciało. Omijający (Kapłan) nie ruszyłby spod niskiej kładki, a schylający się czekałby pod nią zgięty od startu misji i tak by walczył
## (1.3 do 1.7.1151: Wołek na placu i w środkowej sali, Podsłuchacz w Składzie).
func _test_markers() -> void:
	var tall := {}
	for ch in Level.THREAT_CHARS:
		var k := String(Level.THREAT_CHARS[ch])
		if EnemyDefs.tall_mode(k) != "":
			tall[ch] = [float(EnemyDefs.tall_need(k)), ((EnemyDefs.DEFS[k] as Dictionary)["size"] as Vector2).x * 0.5]
	var n := 0
	var bad: Array = []
	for f in DirAccess.get_files_at("res://scripts/maps"):
		if not f.ends_with(".gd"):
			continue
		var s: GDScript = load("res://scripts/maps/" + f)
		var consts := s.get_script_constant_map()
		if not consts.has("MAP"):
			continue
		var g: Array = consts["MAP"]
		var solid := func(c: int, r: int) -> bool:
			if r < 0 or r >= g.size() or c < 0 or c >= (g[0] as String).length():
				return true
			var ch := (g[r] as String)[c]
			return ch == "|" or (Level.KINDS.has(ch) and int(Level.KINDS[ch][2]) == 0)
		var deck := func(c: int, r: int) -> float:
			if r < 0 or r >= g.size() or c < 0 or c >= (g[r] as String).length():
				return 0.0
			return float(Level3D.DECK_H.get((g[r] as String)[c], 0.0))
		for r in g.size():
			var row: String = g[r]
			for c in row.length():
				if not tall.has(row[c]):
					continue
				n += 1
				var need: float = tall[row[c]][0]
				var half: float = tall[row[c]][1]
				var x := (float(c) + 0.5) * TILE
				var room := need
				for cc in range(int(floor((x - half) / TILE)), int(ceil((x + half) / TILE))):
					room = minf(room, Level.room_above(cc, float(r + 1) * TILE, need, solid, deck))
				if room < need:
					bad.append("%s %s (%d, %d): %.1f px z %.0f" % [f, row[c], c, r, room, need])
	_check("znaczniki wysokich na mapach (%d) mają nad stopami miejsce na model%s" % [n, (" — " + ", ".join(bad)) if not bad.is_empty() else ""], n > 20 and bad.is_empty())

func _ceiling(dx: float, limit: float) -> float:
	return minf(_room, limit) if dx > _from else limit

func _wallf(dir: float, _h0: float, _h1: float, limit: float) -> float:
	return minf(_wall, limit) if dir > 0.0 else limit

func _test_view() -> void:
	var probe: Node3D = Enemy3D.new()
	root.add_child(probe)
	if not probe.setup("kaplan"):
		_check("setup kaplan", false)
		return
	_prep(probe)
	probe.free()
	var deck3 := 3.0 * TILE - float(Level3D.DECK_H["-"]) * TILE          # 45,2 px: najniższa kładka, pod którą wolno mu stać
	var deck2 := 2.0 * TILE - float(Level3D.DECK_H["-"]) * TILE          # 29,2 px: kładka 2 kafle nad podłogą (wierzch 32 px, niżej niż bark)
	for g in [["ritual", 0.7], ["summon", 1.2], ["bless", 0.9]]:
		var free := _gesture(String(g[0]), float(g[1]), INF, DECK_FROM)                # x: całość, y: nad kolumnami od DECK_FROM px w przód
		if g[0] == "summon":                         # od etapu 2 (raport Kaplan-AAA) krzyk jest skulony, a ręce nad głowę unosi tylko wezwanie
			_check("%s bez stropu: dłonie sięgają %.1f px (wyżej niż model 44)" % [g[0], free.x], free.x > 46.0)
		for room in [deck3, 48.0]:
			var capped := _gesture(String(g[0]), float(g[1]), room, -INF)
			_check("%s pod stropem %.1f px: wierzch modelu %.1f px" % [g[0], room, capped.x], capped.x <= room + TOL)
		var ahead := _gesture(String(g[0]), float(g[1]), deck3, DECK_FROM)
		_check("%s z kładką %.1f px od %.0f px przed nim (nad nim wolne): nad nią najwyżej %.1f px, całość %.1f px" % [g[0], deck3, DECK_FROM, ahead.y, ahead.x],
			ahead.y <= deck3 + TOL)
		var low := _gesture(String(g[0]), float(g[1]), deck2, DECK_FROM)
		_check("%s z kładką 2 kafle nad podłogą od %.0f px przed nim: ręce nad nią nie ściągane w deski (wierzch nad nią %.1f px, bez stropu %.1f px)" % [g[0], DECK_FROM, low.y, free.y],
			low.y >= free.y - TOL and low.x >= free.x - TOL)
	var idle := _gesture("", 0.0, deck3, -INF)
	_check("spoczynek pod kładką %.1f px: wierzch %.1f px" % [deck3, idle.x], idle.x <= deck3 + TOL)

## Ręce pod stropem u innych niż Kapłan (E1: `_cap_hand` i `_arm_under_ceiling` dla wszystkich dwunożnych; tasak — `_clamp_blade`).
func _test_caps() -> void:
	for c in [["rzeznik", "", 48.0], ["wolek", "", 32.0]]:
		var kind := String(c[0])
		var room := float(c[2])
		_prep_kind(kind)
		var free := _sequence(kind, "windup", INF, INF, String(c[1]))
		var capped := _sequence(kind, "windup", room, INF, String(c[1]))
		var top := maxf(capped.x, capped.w)
		_check("%s: zapowiedź%s bez stropu sięga %.1f px, pod stropem %.0f px — wierzch %.1f px (z bronią)" % [kind, (" " + String(c[1])) if c[1] != "" else "", maxf(free.x, free.w), room, top],
			maxf(free.x, free.w) > room + 2.0 and top <= room + TOL)

## Schylanie (E4): rodzaje „squeeze” i Kapłan pod stropem 28 px (krata `=` 2 kafle nad podłogą: 28,2 px) — wierzch ≤ 28,5 px (z bronią),
## stopy na ziemi: najniższy punkt skóry w każdej klatce w obwiedni tych samych faz bez stropu ±1,5 px (Żerca w zapowiedzi i bez stropu wbija
## pazury 3 px w podłogę, Podsłuchacz w marszu unosi się o 1,2 px, Rzeźnik w głębokim przysiadzie marszu schodzi palcami 1,3 px). Wołek po
## wyjściu spod kraty się prostuje.
func _test_squeeze() -> void:
	const PHASES := ["idle", "walk", "windup", "attack"]
	for kind in ["wolek", "podsluchacz", "zerca", "rzeznik", "kaplan"]:
		_prep_kind(kind)
		var env := Vector2(INF, -INF)
		for phase in PHASES:
			_sequence(kind, phase, INF, INF)
			env = Vector2(minf(env.x, _low.x), maxf(env.y, _low.y))
		var worst := -INF
		var feet := Vector2(INF, -INF)
		var notes: Array = []
		for phase in PHASES:
			var m := _sequence(kind, phase, 28.0, INF)
			var top := maxf(m.x, m.w)
			worst = maxf(worst, top)
			feet = Vector2(minf(feet.x, _low.x), maxf(feet.y, _low.y))
			notes.append("%s %.1f" % [phase, top])
		_check("%s pod stropem 28 px: wierzch ≤ 28,5 (%s), stopy %.1f…%.1f px od podłogi (bez stropu %.1f…%.1f)" % [kind, ", ".join(notes), feet.x, feet.y, env.x, env.y],
			worst <= 28.0 + TOL and feet.x >= env.x - 1.5 and feet.y <= env.y + 1.5)
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.setup("wolek")
	_room = 28.0
	_from = -INF
	_wall = INF
	e.set("ceiling", Callable(self, "_ceiling"))
	for f in 60:
		e.call("pose", 1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
	var low := float(e.get("squeeze_low"))
	_room = INF
	for f in 90:
		e.call("pose", 1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
	_check("Wołek po wyjściu spod kraty się prostuje (obniżenie %.3f → %.3f m modelu)" % [low, float(e.get("squeeze_low"))], low > 0.05 and float(e.get("squeeze_low")) < 0.005)
	e.free()

## Ściana przed nim (E2, D5): z nią dłonie, głowa i ciało wchodzą najwyżej 2 px, tasak 4 px. Ściana 14 px przed osią, ale nie dalej niż 4 px
## przed tym, dokąd bez niej sięga (Podsłuchacz 13 px, Żerca 16 px), i nie bliżej niż przód ciała (`size`, pół szerokości + 1 px: fizyka
## nie dosunie go bliżej).
func _test_walls() -> void:
	for kind in ["wolek", "kaplan", "rzeznik", "podsluchacz", "slepiec", "zerca"]:
		_prep_kind(kind)
		var free := -INF
		for phase in ["walk", "windup", "attack"]:
			var f := _sequence(kind, phase, INF, INF)
			free = maxf(free, maxf(f.y, f.w))
		var wall := maxf(minf(14.0, free - 4.0), float((EnemyDefs.DEFS[kind]["size"] as Vector2).x) * 0.5 + 1.0)
		var worst := Vector2(-INF, -INF)
		for phase in ["walk", "windup", "attack"]:
			var m := _sequence(kind, phase, INF, wall)
			worst = worst.max(Vector2(m.y, m.w))
		_check("%s przy ścianie %.1f px: bez niej sięga %.1f px, z nią ciało %.1f px, broń %s" % [kind, wall, free, worst.x, ("%.1f px" % worst.y) if is_finite(worst.y) else "—"],
			free > wall + 2.0 and worst.x <= wall + 2.0 and (not is_finite(worst.y) or worst.y <= wall + 4.0))

## Stalker (SPEC `phase`) przenika: z sondą ściany 14 px i wysokiego stropu poza identyczna jak bez nich.
func _test_stalker() -> void:
	_prep_kind("stalker")
	var same := true
	var notes: Array = []
	for phase in ["idle", "walk", "windup", "attack"]:
		var a := _sequence("stalker", phase, INF, INF)
		var b := _sequence("stalker", phase, 72.0, 14.0)
		same = same and a.is_equal_approx(b)
		notes.append("%s %.1f/%.1f" % [phase, b.x, b.y])
	_check("Stalker z sondami stropu 72 px i ściany 14 px — poza bez zmian (wierzch / przód: %s)" % ", ".join(notes), same)

## Stalker pod litą skałą (ST4.1): `_ceiling` udaje tu bryłę (stalker.gd `headroom_at` pomosty pomija).
func _test_duck() -> void:
	var most := float((Enemy3D.SPEC["stalker"] as Dictionary)["duck"])
	_check("Stalker: SPEC `duck` %.0f px = stalker.gd DUCK" % most, is_equal_approx(most, float((load("res://scripts/stalker.gd") as Script).get_script_constant_map()["DUCK"])))
	for phase in ["idle", "walk"]:
		var a := _sequence("stalker", phase, INF, INF)
		var b := _sequence("stalker", phase, 48.0, INF)
		_check("Stalker pod skałą 48 px, %s: wierzch siatki %.1f → %.1f px (≤ 48,5), stopy bez zmian (%.1f / %.1f px)" % [phase, a.x, b.x, a.z, b.z],
			b.x <= 48.0 + TOL and absf(a.z - b.z) <= 1.5)
	# strop pojawia się i znika w marszu, zapowiedzi i ciosie: głowa pod nim, najwyżej `most` px niżej, bez skoku i tak samo przy każdym FPS
	var ends := []
	for fps in [60.0, 30.0, 120.0]:
		for room in [48.0, 28.0]:
			var r := _duck_run(room, fps)
			ends.append(r["deep"])
			_check("Stalker pod skałą %.0f px, %.0f kl./s: schyla się o %.1f px (≤ %.0f), głowa i barki %.1f px, najszybciej %.0f px/s, prostuje się w %.2f s (≤ 0,6)" % [room, fps, r["deep"], most, r["top"], r["rate"], r["back"]],
				float(r["deep"]) <= most + 0.05 and float(r["deep"]) > 0.5 and (room < 40.0 or float(r["top"]) <= 48.0 + TOL) and float(r["rate"]) <= 80.0 and float(r["back"]) <= 0.6)
	_check("Stalker: schylenie takie samo przy 30, 60 i 120 kl./s (%s px)" % str(ends.map(func(v): return snappedf(v, 0.1))),
		absf(ends[0] - ends[2]) <= 0.8 and absf(ends[0] - ends[4]) <= 0.8 and absf(ends[1] - ends[3]) <= 0.1 and absf(ends[1] - ends[5]) <= 0.1)

## Marsz 0,5 s bez stropu, 1,5 s pod skałą `room` px (w tym zapowiedź i cios), potem znów bez: {deep — największe schylenie, top — najwyższa
## głowa od 0,3 s pod stropem, rate — największa prędkość schylenia px/s, back — s do wyprostowania}.
func _duck_run(room: float, fps: float) -> Dictionary:
	_room = INF
	_from = -INF
	var e: Node3D = Enemy3D.new()
	e.set("life_seed", 3)
	root.add_child(e)
	e.setup("stalker", true)
	e.set("ceiling", func(_dx: float, limit: float) -> float: return minf(_room, limit))
	var dt := 1.0 / fps
	var out := {"deep": 0.0, "top": 0.0, "rate": 0.0, "back": 9.0}
	var ctx := {"st": 2, "look": Vector3(90.0, -12.0, 1.0), "grounded": true, "windup_duration": 0.5}
	var was := 0.0
	var t := 0.0
	var hit := false
	while t < 3.0:
		_room = room if t >= 0.5 and t < 2.0 else INF
		var wind := t >= 1.2 and t < 1.7
		ctx["winding"] = wind
		ctx["windup_remaining"] = 1.7 - t
		ctx["st"] = 4 if wind else 2
		e.call("motion_context", ctx)
		if t >= 1.7 and not hit:
			hit = true
			e.call("trigger", "attack", "")
		if wind or (t >= 1.7 and t < 2.2):
			e.call("pose", dt, "windup" if wind else "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
		else:
			e.position.x += 88.0 * PX * dt
			e.call("pose", dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 88.0, 88.0 * dt)
		var d := float(e.get("duck_px"))
		out["deep"] = maxf(out["deep"], d)
		out["rate"] = maxf(out["rate"], absf(d - was) / dt)
		was = d
		if t >= 0.8 and t < 2.0:
			out["top"] = maxf(out["top"], float(e.get("squeeze_top")))
		if t >= 2.0 and d < 0.3 and float(out["back"]) > 8.0:
			out["back"] = t - 2.0
		t += dt
	e.free()
	return out

## Krawędź przenikania Stalkera (E5, D3): podłoga w wierszu 10, krata `=` w wierszu 7 nad nim (kolumny 6–10, spód 44,2 px nad stopami — nad
## biodrami), lita ściana w kolumnie 12 (stopy w kolumnie 8). Okno kafli 9 × 7, rdzeń w biodrach, głębokość: głowa nad kratą i punkt w ścianie
## > 0, pierś pod kratą < 0, tuż pod spodem kraty — krawędź; bez przeszkód w oknie efekt wyłączony (także w materiale).
func _test_phase() -> void:
	_grid = []
	for r in 12:
		_grid.append("################" if r >= 10 else ("......=====.#..." if r == 7 else "............#..."))
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.setup("stalker", true)
	var feet := Vector2(8.5 * TILE, 10.0 * TILE)
	e.position = Vector3(feet.x * PX, -feet.y * PX, 0.0)
	e.set("cells", Callable(self, "_cell"))
	for f in 20:
		e.call("pose", 1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
	var grid: Vector4 = e.get("phase_grid")
	var core: Vector2 = e.get("phase_core")
	var under := 3.0 * TILE - float(Level3D.DECK_H["="]) * TILE            # 44,2 px: spód kraty nad stopami
	var head := float(e.call("phase_depth_px", feet + Vector2(0.0, -56.0)))
	var chest := float(e.call("phase_depth_px", feet + Vector2(0.0, -20.0)))
	var hand := float(e.call("phase_depth_px", Vector2(12.0 * TILE + 3.0, feet.y - 24.0)))
	var edge := float(e.call("phase_depth_px", feet + Vector2(0.0, -(under - 1.0))))
	var mats: Array = e.get("_mats")
	var param := not mats.is_empty() and bool((mats[0] as ShaderMaterial).get_shader_parameter("phase_on"))
	_check("Stalker: przeszkoda w oknie — efekt włączony (materiał: %s), okno %s, rdzeń %.0f px nad stopami" % [str(param), str(grid), feet.y - core.y],
		bool(e.get("phase_on")) and param and is_equal_approx(grid.z, 9.0) and is_equal_approx(grid.w, 7.0) and feet.y - core.y > 12.0 and feet.y - core.y < 36.0)
	_check("Stalker: głowa nad kratą %.1f px za nią, punkt w ścianie %.1f px, pierś pod kratą %.1f px przed nią, 1 px pod spodem kraty %.1f px (krawędź)" % [head, hand, chest, edge],
		head > 5.0 and hand > 2.0 and chest < -5.0 and absf(edge) < 2.0)
	_grid = []
	for r in 12:
		_grid.append("################" if r >= 10 else "................")
	for f in 5:
		e.call("pose", 1.0 / 60.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
	param = not mats.is_empty() and bool((mats[0] as ShaderMaterial).get_shader_parameter("phase_on"))
	_check("Stalker bez przeszkód w oknie: efekt wyłączony (materiał: %s)" % str(param), not bool(e.get("phase_on")) and not param)
	e.free()

func _cell(c: int, r: int) -> float:
	if r < 0 or r >= _grid.size() or c < 0 or c >= (_grid[0] as String).length():
		return 1.0
	var ch := (_grid[r] as String)[c]
	return 1.0 if ch == "#" else (float(Level3D.DECK_H["="]) if ch == "=" else 0.0)

var _low := Vector2.ZERO                    ## ostatnia `_sequence`: najniższy punkt skóry — najniżej i najwyżej po klatkach (px od podłogi)

## Klatki rodzaju (zwrot w prawo): spoczynek, marsz w miejscu (pcha jak zablokowany), zapowiedź `action` (0,8 s) albo cios, ze stropem `room`
## i ścianą `wall` px przed osią (INF — bez sondy): x — najwyższy wierzch skóry (bez broni), y — najdalej w przód (bez broni), z — najniżej,
## w — broń (`death_blade`): najwyżej albo najdalej w przód, zależnie od tego, co mierzymy (−INF bez broni) — patrz `_skin`.
func _sequence(kind: String, phase: String, room: float, wall: float, action := "") -> Vector4:
	_room = room
	_from = -INF
	_wall = wall
	var e: Node3D = Enemy3D.new()
	e.set("life_seed", 3)
	root.add_child(e)
	e.setup(kind, kind == "stalker")
	if room < INF:
		e.set("ceiling", Callable(self, "_ceiling"))
	if wall < INF:
		e.set("wall", Callable(self, "_wallf"))
	var dt := 1.0 / 60.0
	var out := Vector4(-INF, -INF, INF, -INF)
	_low = Vector2(INF, -INF)
	var ctx := {"winding": true, "windup_duration": 0.8}
	if action != "":
		ctx["motion_action"] = action
	for f in 90:
		match phase:
			"idle":
				e.call("pose", dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
			"walk":
				e.call("pose", dt, "walk", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 40.0, 40.0 * dt)
			"windup":
				ctx["windup_remaining"] = maxf(0.8 - f * dt, 0.0)
				e.call("motion_context", ctx)
				e.call("pose", dt, "windup", false, Color.WHITE, 0.0, 1, true, 0.0, 1, true, 0.0)
			"attack":
				if f == 0:
					e.call("motion_context", {"winding": false})
					e.call("trigger", "attack", action)
				e.call("pose", dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
		if f >= 20 and f % 3 == 0:
			var m := _skin(e, wall < INF)
			out = Vector4(maxf(out.x, m.x), maxf(out.y, m.y), minf(out.z, m.z), maxf(out.w, m.w))
			_low = Vector2(minf(_low.x, m.z), maxf(_low.y, m.z))
	e.free()
	return out

## Gest `action` (zapowiedź `dur` s; `bless` — kontakt bez zapowiedzi, jak w grze) ze stropem `_ceiling`: [najwyższy wierzch siatki,
## najwyższy punkt nad kolumnami dalej niż `from` px w przód] w px nad stopami. Akcja pusta — sam spoczynek 2 s.
func _gesture(action: String, dur: float, room: float, from: float) -> Vector2:
	_room = room
	_from = from
	var e: Node3D = Enemy3D.new()
	e.set("life_seed", 11)
	root.add_child(e)
	e.setup("kaplan")
	if room < INF:
		e.set("ceiling", Callable(self, "_ceiling"))
	var dt := 1.0 / 60.0
	var top := Vector2(-INF, -INF)
	for f in 30:
		e.call("pose", dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
	if action == "":
		for f in 90:
			e.call("pose", dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
			if f % 3 == 0:
				top = top.max(_top(e, from))
	elif action == "bless":
		e.call("trigger", "attack", "bless")
		for f in int(dur * 60.0):
			e.call("pose", dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
			if f % 3 == 0:
				top = top.max(_top(e, from))
	else:
		var t := 0.0
		var f := 0
		while t < dur:
			e.call("motion_context", {"winding": true, "windup_remaining": dur - t, "windup_duration": dur, "motion_action": action})
			e.call("pose", dt, "windup", false, Color.WHITE, 0.0, 1, true, 0.0, 1, true, 0.0)
			t += dt
			f += 1
			if f % 3 == 0:
				top = top.max(_top(e, from))
		e.call("motion_context", {"winding": false})
		e.call("trigger", "attack", action)
		for k in 30:
			e.call("pose", dt, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
			if k % 3 == 0:
				top = top.max(_top(e, from))
	e.free()
	return top

func _prep(e: Node3D) -> void:
	var mi: MeshInstance3D = e.get("_mesh")
	var arr: Array = mi.mesh.surface_get_arrays(0)
	_verts = arr[Mesh.ARRAY_VERTEX]
	_bones = arr[Mesh.ARRAY_BONES]
	_weights = arr[Mesh.ARRAY_WEIGHTS]
	var sk: Skeleton3D = e.get("_sk")
	var skin: Skin = mi.skin
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(i))
		_bind_bone.append(b)
		_bind_pose.append(skin.get_bind_pose(i))

## Siatka skórowana rodzaju (wszystkie powierzchnie ze skórą) do `_skin`; powierzchnia `death_blade` osobno (broń).
func _prep_kind(kind: String) -> void:
	if _kind_skin.has(kind):
		return
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.setup(kind, kind == "stalker")
	var mi: MeshInstance3D = e.get("_mesh")
	var sk: Skeleton3D = e.get("_sk")
	var blade := int(((Enemy3D.SPEC[kind] as Dictionary).get("death_blade", {}) as Dictionary).get("surface", -1))
	var surfs: Array = []
	for si in mi.mesh.get_surface_count():
		var arr: Array = mi.mesh.surface_get_arrays(si)
		if arr[Mesh.ARRAY_WEIGHTS] == null or arr[Mesh.ARRAY_BONES] == null:
			continue
		surfs.append([arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_BONES], arr[Mesh.ARRAY_WEIGHTS], si == blade])
	var bb := PackedInt32Array()
	var bp: Array = []
	for i in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(i)
		if b < 0:
			b = sk.find_bone(mi.skin.get_bind_name(i))
		bb.append(b)
		bp.append(mi.skin.get_bind_pose(i))
	_kind_skin[kind] = [surfs, bb, bp]
	e.free()

## Skóra modelu (co drugi wierzchołek) w px świata względem stóp: x — wierzch (bez broni), y — najdalej w prawo (bez broni), z — najniżej,
## w — broń: najdalej w prawo (`ahead`) albo najwyżej.
func _skin(e: Node3D, ahead: bool) -> Vector4:
	var data: Array = _kind_skin[String(e.get("kind"))]
	var sk: Skeleton3D = e.get("_sk")
	var gx := sk.global_transform
	var mats: Array = []
	for i in (data[1] as PackedInt32Array).size():
		mats.append(gx * sk.get_bone_global_pose(data[1][i]) * (data[2][i] as Transform3D))
	var o: Vector3 = e.global_position
	var out := Vector4(-INF, -INF, INF, -INF)
	for surf in data[0]:
		var v: PackedVector3Array = surf[0]
		var bo: PackedInt32Array = surf[1]
		var w: PackedFloat32Array = surf[2]
		var nw := w.size() / v.size()
		for i in range(0, v.size(), 2):
			var p := Vector3.ZERO
			for k in nw:
				var ww := w[i * nw + k]
				if ww > 0.0:
					p += ((mats[bo[i * nw + k]] as Transform3D) * v[i]) * ww
			var x := (p.x - o.x) / PX
			var y := (p.y - o.y) / PX
			if bool(surf[3]):
				out.w = maxf(out.w, x if ahead else y)
			else:
				out.x = maxf(out.x, y)
				out.y = maxf(out.y, x)
				out.z = minf(out.z, y)
	return out

## Skórowana siatka w px świata nad stopami: [najwyższy punkt, najwyższy punkt dalej niż `from` px w przód od osi ciała].
func _top(e: Node3D, from: float) -> Vector2:
	var sk: Skeleton3D = e.get("_sk")
	var gx := sk.global_transform
	var mats: Array = []
	for i in _bind_bone.size():
		mats.append(gx * sk.get_bone_global_pose(_bind_bone[i]) * (_bind_pose[i] as Transform3D))
	var nw := _weights.size() / _verts.size()
	var o: Vector3 = e.global_position
	var hi := Vector2(-INF, -INF)
	for i in _verts.size():
		var p := Vector3.ZERO
		for k in nw:
			var w := _weights[i * nw + k]
			if w > 0.0:
				p += ((mats[_bones[i * nw + k]] as Transform3D) * _verts[i]) * w
		var y := (p.y - o.y) / PX
		hi.x = maxf(hi.x, y)
		if (p.x - o.x) / PX > from:
			hi.y = maxf(hi.y, y)
	return hi

func _check(label: String, ok: bool) -> void:
	print("[HEADROOM] %s  %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_failed += 1

func _finish() -> void:
	print("[HEADROOM] %s" % ("PASS" if _failed == 0 else "FAIL (%d)" % _failed))
	quit(0 if _failed == 0 else 1)
