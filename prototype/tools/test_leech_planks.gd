extends SceneTree
## Niskie kładki nad basenem Pijawki (`leech_planks.gd`, raport Pijawka-AAA L19, decyzja 2a), bez sceny gry:
##  - tylko kładki `-` nad basenem B1 idą do osobnej siatki, a `Level3D.build_level` stawia tam nic: ani desek, ani konsol dwa razy;
##  - w spoczynku połówki desek i legary zajmują to samo miejsce co całe (`plank_deck_parts`), a drzazgi nie wystają;
##  - gdy ciało przechodzi przez pokład (klatki prawdziwego ruchu z `leech_motion.gd`: wyrzut, spoczynek, śmierć), drewno schodzi mu z drogi, nic
##    nie leci w powietrze, a kładka dalej od ciała stoi; przednia krawędź nie zasłania więcej niż `FENCE`;
##  - trzask jest jeden na przebicie; po zanurzeniu wszystko wraca dokładnie na miejsce i przestaje kosztować.
##   godot --headless --path prototype -s tools/test_leech_planks.gd   → ostatni wiersz: [LEECH-PLANKS] PASS / FAIL (n)
const Level3D := preload("res://scripts/level3d.gd")
const Deck3D := preload("res://scripts/deck3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const LeechPlanks := preload("res://scripts/leech_planks.gd")
const LeechMotion := preload("res://scripts/leech_motion.gd")
const B1 := preload("res://scripts/maps/z1_b1.gd")
const DT := 1.0 / 60.0
const PX := 1.8 / 22.0
const DEEP := 0.15                          ## m: tyle drewno może siedzieć w kole ciała (`BODY_R` obejmuje fałdy, przekrój nie jest kołem)
const FENCE := 0.62                         ## m nad pokładem: wyżej sterczące deski zasłaniałyby Pijawkę
const SETTLE := 0.12                        ## s od chwili, gdy ciało przestaje rozpychać otwór szybciej niż `FAST` m na klatkę
const FAST := 0.04

var _fails := 0
var _planks: LeechPlanks
var _cracks := 0
var _lands := 0

func _ok(cond: bool, msg: String) -> void:
	print("[LEECH-PLANKS] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)                  # w `_initialize` korzeń nie jest jeszcze w drzewie i szkielety nie liczą póz

func _run() -> void:
	var rows: Array = B1.MAP
	var runs := LeechPlanks.runs(rows, B1.POOL)
	_ok(runs.size() == 4, "cztery kładki nad basenem: %s" % str(runs))
	_ok(LeechPlanks.runs(rows, []).is_empty(), "mapa bez basenu Pijawki nie ma ruchomych kładek")
	var whole := Node3D.new()
	root.add_child(whole)
	Timber3D.loose_decks = {}
	Level3D.build_level(whole, rows)
	var loose := Node3D.new()
	root.add_child(loose)
	for q: Vector3i in runs:
		Timber3D.loose_decks[Vector2i(q.x, q.z)] = true
	Level3D.build_level(loose, rows)
	_planks = LeechPlanks.build(loose, rows, runs)
	_test_built(whole, loose, rows, runs)
	_test_rest(rows, runs)
	_planks.cracked.connect(func(_at: Vector3, _w: float) -> void: _cracks += 1)
	_planks.landed.connect(func(_at: Vector3) -> void: _lands += 1)
	_test_motion()
	Timber3D.loose_decks = {}
	print("[LEECH-PLANKS] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _tris(n: Node) -> int:
	return (n as MeshInstance3D).mesh.get_faces().size() / 3 if n != null else 0

func _test_built(whole: Node3D, loose: Node3D, rows: Array, runs: Array) -> void:
	var all := 0
	for q: Vector3i in runs:
		var p := Deck3D.plank_deck_parts(q.z, q.x, q.y)
		all += (p["planks"] as Array).size() + (p["joists"] as Array).size()
	var per := _tris(whole.get_node("PlankDecks")) / maxi(all, 1)
	_ok(per > 20 and _tris(loose.get_node_or_null("PlankDecks")) == 0, "desek kładek nad basenem nie ma drugi raz w zwykłej siatce (%d belek, %d trójkątów na belkę)" % [all, per])
	Timber3D.loose_decks = {}
	var arms_all: Array = Deck3D.deck_bracket_parts(rows)["list"]
	for q: Vector3i in runs:
		Timber3D.loose_decks[Vector2i(q.x, q.z)] = true
	var arms: Array = Deck3D.deck_bracket_parts(rows, true)["list"]
	var left: Array = Deck3D.deck_bracket_parts(rows)["list"]
	_ok(arms.size() == 12 and arms.size() + left.size() == arms_all.size(), "konsole: %d ruchomych i %d stałych z %d" % [arms.size(), left.size(), arms_all.size()])

## Skrajne punkty części w bieżącej pozie: [część, środek, Array[Vector3] wierzchołków].
func _verts(mi: MeshInstance3D, sk: Skeleton3D) -> Array:
	var a := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var out: Array = []
	out.resize(sk.get_bone_count())
	for i in out.size():
		out[i] = []
	var per := b.size() / v.size()
	for i in v.size():
		var bone := b[i * per]
		(out[bone] as Array).append(sk.get_bone_global_pose(bone) * (mi.skin.get_bind_pose(bone) * v[i]))
	return out

func _mesh_of(d: LeechPlanks.Deck) -> MeshInstance3D:
	return _planks.get_node("Mesh" + String(d.sk.name).substr(4))

func _box(v: Array) -> AABB:
	var b := AABB(v[0], Vector3.ZERO)
	for p: Vector3 in v:
		b = b.expand(p)
	return b

func _test_rest(rows: Array, runs: Array) -> void:
	var worst := 0.0
	var spike := 0.0
	for i in runs.size():
		var q: Vector3i = runs[i]
		var d := _planks._decks[i]
		var parts := _verts(_mesh_of(d), d.sk)
		var p := Deck3D.plank_deck_parts(q.z, q.x, q.y)
		for k in (p["planks"] as Array).size():
			var xf: Transform3D = p["planks"][k]
			var want := AABB(xf.origin - xf.basis.get_scale() * 0.5, xf.basis.get_scale())
			var got := _box(parts[d.planks[k * 2].bone]).merge(_box(parts[d.planks[k * 2 + 1].bone]))
			worst = maxf(worst, maxf((got.position - want.position).length(), (got.end - want.end).length()))
			for h in 2:
				for v: Vector3 in parts[d.planks[k * 2 + h].bone]:
					if not want.grow(0.0005).has_point(v):
						spike = maxf(spike, v.distance_to(want.get_center()))
		var len := 0.0
		for pt in d.rest:
			if pt.kind == LeechPlanks.JOIST:
				len += pt.size
		var full := 0.0
		for xf: Transform3D in p["joists"]:
			full += xf.basis.get_scale().x
		worst = maxf(worst, absf(len - full))
	_ok(worst < 0.001 and spike == 0.0, "w spoczynku połówki i odcinki legarów dają te same belki (różnica %.4f m), drzazgi schowane" % worst)

## Ciało pod każdą z kładek przez wyrzut, spoczynek, nurkowanie i śmierć.
func _test_motion() -> void:
	var scene: Node = (load("res://art/enemy3d/leech.glb") as PackedScene).instantiate()
	root.add_child(scene)
	var sk: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	for i in _planks._decks.size():
		var d := _planks._decks[i]
		var mid := (d.x0 + d.x1) * 0.5
		for c in [["wyrzut", "strike", 1.0], ["wyrzut w lewo", "strike", -1.0], ["śmierć", "death", 1.0]]:
			if i > 0 and c[0] != "wyrzut":
				continue
			_cracks = 0
			_lands = 0
			var at := Transform3D(Basis.from_scale(Vector3(float(c[2]), 1.0, 1.0)), Vector3(mid, -31.0 * Level3D.T, 0.0))
			var r := _play(d, LeechMotion.new(sk), String(c[1]), at)
			var nm := "kładka %d, %s" % [i + 1, c[0]]
			_ok(float(r["deep"]) <= DEEP, "%s: drewno schodzi z drogi ciału (najgłębiej %.2f m, %s)" % [nm, r["deep"], r["who"]])
			_ok(float(r["high"]) <= FENCE and float(r["high"]) > 0.15, "%s: deski sterczą najwyżej %.2f m nad pokład" % [nm, r["high"]])
			_ok(float(r["far"]) < 0.002, "%s: dalej od ciała kładka stoi (%.4f m)" % [nm, r["far"]])
			_ok(int(r["else"]) == 0, "%s: sąsiednie kładki leżą (%d ruszonych części)" % [nm, r["else"]])
			_ok(int(r["cracks"]) == 1, "%s: jeden trzask przy przebiciu (%d)" % [nm, r["cracks"]])
			_ok(float(r["jump"]) < 1.0, "%s: opadające deski nie skaczą (%.2f m na klatkę)" % [nm, r["jump"]])
			_ok(bool(r["back"]) and _lands >= 1, "%s: po zanurzeniu wszystko wraca na miejsce w %.1f s, ze stukiem (%d)" % [nm, r["time"], _lands])
	scene.queue_free()

func _play(d: LeechPlanks.Deck, mo: LeechMotion, anim: String, at: Transform3D) -> Dictionary:
	var out := {"else": 0, "deep": 0.0, "who": "", "high": 0.0, "far": 0.0, "cracks": 0, "jump": 0.0, "back": false, "time": 0.0}
	var mi := _mesh_of(d)
	var t := 0.0
	var hit_t := -1.0
	var edge := Vector2.ZERO
	var show := 2.6 if anim == "strike" else 0.5 + LeechMotion.DEATH_S
	var met := {}                                                   # części, obok których ciało choć raz przeszło
	mo.info({"hidden": true})
	while t < show + 0.9:
		t += DT
		if t < show:
			if anim == "strike" and t > 0.6:
				mo.pose(DT, "idle", 0.0, true, 0.0)
			elif anim == "death" and t < 0.5:
				mo.pose(DT, "strike", t * 9.0, false, 0.0)
			elif anim == "death":
				mo.pose(DT, "death", t - 0.5, false, 0.0)                    # w śmierci `fr` to sekundy
			else:
				mo.pose(DT, anim, t * 9.0, false, 0.0)
		else:
			mo.pose(DT, "dive", (t - show) * 9.0, false, 0.0)
		var axis := at * mo.axis
		_planks.sync(axis, LeechMotion.BODY_R, DT)
		var holes := _planks._holes(axis, LeechMotion.BODY_R)
		for pt: LeechPlanks.Part in d.planks + d.rest:
			for h in holes:
				if absf(pt.x - h.x) < h.z + 0.9:
					met[pt.bone] = true
		if holes.is_empty():
			if t > show or anim == "death" and t > 0.5 + LeechMotion.FALL_T:
				break                                                # schowana albo już leży na tafli: dalej liczy się tylko opadanie
			hit_t = -1.0
			continue
		var now := Vector2(INF, -INF)
		for h in holes:
			now = Vector2(minf(now.x, h.x - h.z), maxf(now.y, h.x + h.z))
		if hit_t < 0.0 or edge.x - now.x > FAST or now.y - edge.y > FAST:       # wyrzut jeszcze rozpycha otwór
			hit_t = t
		edge = now
		if t - hit_t < SETTLE or int(t / DT) % 6 != 0 or t > show:
			continue
		var parts := _verts(mi, d.sk)
		for pt: LeechPlanks.Part in d.planks + d.rest:
			for v: Vector3 in parts[pt.bone]:
				if not met.has(pt.bone):
					out["far"] = maxf(float(out["far"]), (d.sk.get_bone_pose(pt.bone).origin - pt.p).length())
					break
				out["high"] = maxf(float(out["high"]), v.y - _planks._top)
				for h in holes:
					var in_ := h.z - Vector2(v.x - h.x, v.z - h.y).length()
					if absf(v.y - _planks._y) < 0.3 and in_ > float(out["deep"]):
						out["deep"] = in_
						out["who"] = "%s x%+.2f t%.2f" % [["przód", "tył", "legar", "konsola"][pt.kind], pt.x - h.x, t]
	out["cracks"] = _cracks
	for o in _planks._decks:
		out["else"] = int(out["else"]) + (o.live.size() if o != d else 0)
	var was := {}
	var t2 := 0.0
	while not d.live.is_empty() and t2 < 4.0:
		t2 += DT
		for pt in d.live:
			was[pt.bone] = d.sk.get_bone_pose(pt.bone).origin
		_planks.sync(PackedVector3Array(), LeechMotion.BODY_R, DT)
		for b: int in was:
			out["jump"] = maxf(float(out["jump"]), (d.sk.get_bone_pose(b).origin - (was[b] as Vector3)).length())
	out["time"] = t2
	var off := 0.0
	for pt: LeechPlanks.Part in d.planks + d.rest:
		var g := d.sk.get_bone_pose(pt.bone)
		off = maxf(off, (g.origin - pt.p).length() + (g.basis.x - Vector3.RIGHT).length() + (g.basis.y - Vector3.UP).length())
	out["back"] = d.live.is_empty() and off < 0.0005
	return out
