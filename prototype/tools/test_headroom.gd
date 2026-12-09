extends SceneTree
## Wysoki wróg pod niską kładką (1.7.826): Kapłan ma model 3,6 m (44 px), a ciało 32 px — nawigacja wpuszczała go pod kładki 2 kafle nad
## podłogą (spód 29 px) i deski szły modelowi przez pierś, a gest z rękami w górze (~56 px) przebijał też wyższy strop. Sprawdza:
## `headroom` w enemy_defs = wysokość modelu (enemy3d.gd SPEC `fit`); level.gd `room_above` (kładka `-` / `=` o grubości z Level3D.DECK_H,
## skała, brak stropu, ściana); znaczniki wysokich wrogów na mapach (`A` — Kapłan) mają nad stopami tyle miejsca; w widoku gesty (rytuał,
## wezwanie, błogosławieństwo) bez stropu sięgają wyżej niż model, a z `ceiling` wierzch skórowanej siatki zostaje pod stropem (kładka 3 kafle
## nad podłogą — 45,2 px, skała — 48 px), nad kolumnami niskiej kładki tuż przed nim — pod jej spodem (29,2 px). Wejście pod niską kładkę
## w symulacji i spawn Dyrektora sprawdza `--enemytest` (`_test_priest_headroom`).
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
	_test_markers()
	_test_view()
	_finish()
	return true

func _test_defs() -> void:
	var tall := 0
	for kind in EnemyDefs.DEFS:
		var need := float((EnemyDefs.DEFS[kind] as Dictionary).get("headroom", 0.0))
		if need <= 0.0:
			continue
		tall += 1
		var fit: Array = (Enemy3D.SPEC.get(kind, {}) as Dictionary).get("fit", [])
		_check("%s: headroom %.0f px = wysokość modelu (SPEC fit %s)" % [kind, need, str(fit)], fit.size() == 2 and String(fit[0]) == "height" and is_equal_approx(float(fit[1]), need))
	_check("Kapłan ma headroom (wysocy wrogowie: %d)" % tall, float((EnemyDefs.DEFS["kaplan"] as Dictionary).get("headroom", 0.0)) > 0.0)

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
	_check("room_above: limit 44 przycina skałę 48 px do 44", is_equal_approx(Level.room_above(4, feet, 44.0, solid, deck), 44.0))
	_check("room_above: poza siatką (synteza testów daleko od mapy) — 0", is_equal_approx(Level.room_above(-5, feet, 44.0, solid, deck), 0.0))

## Znaczniki wysokich wrogów (Level.THREAT_CHARS) na wszystkich mapach: nad stopami tyle miejsca, ile model.
func _test_markers() -> void:
	var tall := {}
	for ch in Level.THREAT_CHARS:
		var need := float((EnemyDefs.DEFS.get(Level.THREAT_CHARS[ch], {}) as Dictionary).get("headroom", 0.0))
		if need > 0.0:
			tall[ch] = need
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
				var room: float = Level.room_above(c, float(r + 1) * TILE, tall[row[c]], solid, deck)
				if room < float(tall[row[c]]):
					bad.append("%s %s (%d, %d): %.1f px" % [f, row[c], c, r, room])
	_check("znaczniki wysokich wrogów na mapach (%d) mają nad stopami miejsce na model%s" % [n, (" — " + ", ".join(bad)) if not bad.is_empty() else ""], n > 0 and bad.is_empty())

func _ceiling(dx: float, limit: float) -> float:
	return minf(_room, limit) if dx > _from else limit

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
		if g[0] != "bless":
			_check("%s bez stropu: dłonie sięgają %.1f px (wyżej niż model 44)" % [g[0], free.x], free.x > 46.0)
		for room in [deck3, 48.0]:
			var capped := _gesture(String(g[0]), float(g[1]), room, -INF)
			_check("%s pod stropem %.1f px: wierzch modelu %.1f px" % [g[0], room, capped.x], capped.x <= room + TOL)
		var ahead := _gesture(String(g[0]), float(g[1]), deck3, DECK_FROM)
		_check("%s z kładką %.1f px od %.0f px przed nim (nad nim wolne): nad nią najwyżej %.1f px, całość %.1f px" % [g[0], deck3, DECK_FROM, ahead.y, ahead.x],
			ahead.y <= deck3 + TOL)
		var low := _gesture(String(g[0]), float(g[1]), deck2, DECK_FROM)
		_check("%s z kładką 2 kafle nad podłogą od %.0f px przed nim: ręce nad nią jak bez stropu (%.1f / %.1f px), nie ściągane w deski" % [g[0], DECK_FROM, low.y, free.y],
			is_equal_approx(low.y, free.y) and is_equal_approx(low.x, free.x))
	var idle := _gesture("", 0.0, deck3, -INF)
	_check("spoczynek pod kładką %.1f px: wierzch %.1f px" % [deck3, idle.x], idle.x <= deck3 + TOL)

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
