extends SceneTree
## Audyt kolizji modeli wrogów ze światem (CLEARANCE_PLAN.md E0): modele 3D wysokich i dwunożnych wrogów na prawdziwych mapach kampanii
## w trzech scenariuszach — S1 dom (znaczniki rodzaju, `X` Stalkera), S2 ściana (lita kolumna w zasięgu ręki na wysokości piersi, wróg
## przodem przy niej), S3 strop (prześwit niższy niż wierzch gestu). W każdym punkcie: spoczynek, marsz w miejscu (pcha jak zablokowany),
## zapowiedź i cios, z sondami świata jak w grze (`ceiling`, `wall`, `cells` — enemy3d.gd). Miara: wejście otoczki skóry (enemy3d.gd
## `_hull`, skrajne punkty siatki) i ostrza tasaka w lite kafle i płyty pomostów (Level3D.DECK_H); podłoga pod stopami się nie liczy.
## Części: ręce (przedramię, dłoń, pazury), głowa (szyja, głowa, barki), tułów, nogi (tylko w raporcie), tasak. Stalker w osobnej sekcji
## „przenika” — bez progów (`phase`, liczby mówią, gdzie i jak głęboko wchodzi), poza jednym: pod litą skałą co najmniej ROCK_FROM px nad
## stopami głowa i barki mieszczą się pod stropem (schyla się, STALKER_PLAN.md ST4.1, decyzja D3 a). Do tego ma scenariusz S4: taki strop.
##   godot --headless --path prototype -s tools/clip_audit.gd [-- --md=ŚCIEŻKA] [--check] [--maps=z1_m1,z1_m3] [--kinds=wolek] [--per=8]
## `--at=KOL,RZ[,ZWROT]` (z jedną mapą i rodzajem): tylko ten punkt (stopy na dnie kafla, zwrot ±1, bez niego oba), `--trace` — co mierzoną
## klatkę faza, wejście części i miejsce najgłębszego punktu względem stóp (px, + w prawo i w górę), schylenie i prześwit z sondy.
## `--check`: FAIL, gdy u kogokolwiek poza Stalkerem ręce, głowa albo tułów wchodzą głębiej niż LIMIT px, a tasak głębiej niż LIMIT_BLADE,
## albo gdy głowa Stalkera wchodzi w strop ze skały głębiej niż LIMIT.
const PX := 1.8 / 22.0
const TILE := 16.0
const MAPS := ["z1_m1", "z1_m2", "z1_m3", "z1_b1", "z1_hub"]
const KINDS := ["rzeznik", "kaplan", "wolek", "podsluchacz", "zerca", "slepiec", "stalker"]
const PER := 8                              ## punktów S2 i S3 na mapę i rodzaj (stałe ziarno)
## Kafle przy ścianie (S2) sprawdzane zawsze, obok losowanych: „rodzaj/mapa” → [kolumna, rząd]. Żerca w wąskim przejściu 1.1: niski stopień
## za piętą liczony jak mur za plecami spychał go w mur przed nim, łapa wchodziła w ciosie 5,7 px (SPEC `wall_bands`, raport Zerca-AAA etap 3).
const ALWAYS := {"zerca/z1_m1": [Vector2i(40, 33)]}
const LIMIT := 2.0                          ## px: cel §2 planu — ręce, głowa, tułów
const LIMIT_BLADE := 4.0                    ## px: tasak Rzeźnika
const DUCK_MIN := 30.0                      ## px: stalker.gd DUCK_MIN
const REACH := 32.0                         ## px: ściana dalej niż tyle przed osią nie jest „w zasięgu ręki” (S2)
const ROCK_FROM := 44.0                     ## px: od takiego prześwitu pod skałą Stalker ma się zmieścić (niżej dalej przenika)
const SETTLE := 18                          ## klatek przed pierwszym pomiarem: wróg postawiony od razu pod kratą schyla się do pozy ~0,2 s
const PARTS := ["arms", "head", "torso", "legs", "blade"]
const CHECKED := ["arms", "head", "torso", "blade"]
const SCENARIOS := ["S1", "S2", "S3", "S4"]
var Enemy3D: GDScript
var Level: GDScript
var Level3D: GDScript
var EnemyDefs: GDScript
var _frames := 0
var _rng := RandomNumberGenerator.new()
var _rows: Array = []
var _cols := 0
var _feet := Vector2.ZERO                   ## px: stopy badanego wroga (sondy `ceiling` / `wall` liczą od nich)
var _chain := PackedVector2Array()          ## px: stawy od korzenia części do kości punktu skóry w bieżącej klatce (`_depth`)
var _chain_bone := -1                       ## kość punktu skóry (ostatnia w `_chain`) — klucz pamięci przebić początku łamanej
var _stats := {}                            ## rodzaj → scenariusz → {n, over, max{część}, worst{część}}
var _bad: Array = []
var _at: Array = []                         ## `--at`: [kolumna, rząd, zwrot (0 — oba)]
var _trace := false
var _deep_at := {}                          ## część → px świata najgłębszego punktu w ostatnim `_measure` (`--trace`)

func _process(_d: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	Enemy3D = load("res://scripts/enemy3d.gd")
	Level = load("res://scripts/level.gd")
	Level3D = load("res://scripts/level3d.gd")
	EnemyDefs = load("res://scripts/enemy_defs.gd")
	var maps: Array = MAPS
	var kinds: Array = KINDS
	var per := PER
	var md := ""
	var check := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--maps="):
			maps = Array(a.substr(7).split(","))
		elif a.begins_with("--kinds="):
			kinds = Array(a.substr(8).split(","))
		elif a.begins_with("--per="):
			per = int(a.substr(6))
		elif a.begins_with("--md="):
			md = a.substr(5)
		elif a == "--check":
			check = true
		elif a.begins_with("--at="):
			var v := a.substr(5).split(",")
			_at = [int(v[0]), int(v[1]), float(v[2]) if v.size() > 2 else 0.0]
		elif a == "--trace":
			_trace = true
	var t0 := Time.get_ticks_msec()
	for m in maps:
		var s: GDScript = load("res://scripts/maps/%s.gd" % m)
		_rows = s.get_script_constant_map().get("MAP", [])
		if _rows.is_empty():
			continue
		_cols = (_rows[0] as String).length()
		for k in kinds:
			_audit(String(m), String(k), per)
	var report := _report(maps, kinds, (Time.get_ticks_msec() - t0) / 1000.0)
	print(report)
	if md != "":
		var f := FileAccess.open(md, FileAccess.WRITE)
		if f != null:
			f.store_string(report)
	var ok := _bad.is_empty()
	print("[CLIP_AUDIT] %s" % ("PASS" if ok or not check else "FAIL (%d)" % _bad.size()))
	quit(0 if ok or not check else 1)
	return true

# ---------------------------------------------------------------- siatka mapy

func _ch(c: int, r: int) -> String:
	if r < 0 or r >= _rows.size() or c < 0 or c >= (_rows[r] as String).length():
		return "#"
	return (_rows[r] as String)[c]

## Bryła jak level.gd `_is_solid` (okno `|`, przegrody i otwory na barykady jak ściana).
func solid(c: int, r: int) -> bool:
	if r < 0 or r >= _rows.size() or c < 0 or c >= _cols:
		return true
	var ch := _ch(c, r)
	return ch == "|" or Level3D.is_wall_fill(ch) or (Level.KINDS.has(ch) and int(Level.KINDS[ch][2]) == 0)

func deck(c: int, r: int) -> float:
	var ch := _ch(c, r)
	return float(Level3D.DECK_H.get(ch, 0.0)) if Level.KINDS.has(ch) and int(Level.KINDS[ch][2]) == 1 else 0.0

func cell_shape(c: int, r: int) -> float:
	return 1.0 if solid(c, r) else deck(c, r)

func headroom_at(dx: float, limit: float) -> float:
	return Level.room_above(int(floor((_feet.x + dx) / TILE)), _feet.y, limit, Callable(self, "solid"), Callable(self, "deck"))

## Strop Stalkera jak stalker.gd `headroom_at`: sama skała, a kolumna niższa niż DUCK_MIN to ściana albo próg.
func rock_at(dx: float, limit: float) -> float:
	var room: float = Level.room_above(int(floor((_feet.x + dx) / TILE)), _feet.y, limit, Callable(self, "solid"), Callable(self, "_no_deck"))
	return room if room >= DUCK_MIN else limit

func wall_at(dir: float, h0: float, h1: float, limit: float) -> float:
	return Level.wall_scan(_feet.x, _feet.y, h0, h1, dir, limit, Callable(self, "solid"), Callable(self, "deck"))

## Kafel, na którym da się stać jak w nav.gd: grunt (bryła albo pomost) pod nim i dwa wolne kafle, a nad stopami tyle miejsca pod litą skałą,
## ile ma ciało ruchu rodzaju (`size.y`; pomosty jednokierunkowe ciała nie zatrzymują) — Rzeźnik (36 px) nie wejdzie do kieszeni na 2 kafle.
func _standable(c: int, r: int, body_h: float) -> bool:
	if not ((solid(c, r + 1) or deck(c, r + 1) > 0.0) and not solid(c, r) and deck(c, r) <= 0.0 and not solid(c, r - 1)):
		return false
	return float(Level.room_above(c, float(r + 1) * TILE, body_h, Callable(self, "solid"), Callable(self, "_no_deck"))) >= body_h - 0.5

func _no_deck(_c: int, _r: int) -> float:
	return 0.0

# ---------------------------------------------------------------- punkty

func _points(map_id: String, kind: String, per: int) -> Array:
	var out: Array = []                     ## [scenariusz, stopy px, zwrot ±1]
	if not _at.is_empty():
		var at := Vector2((float(_at[0]) + 0.5) * TILE, float(int(_at[1]) + 1) * TILE)
		for dir in [1.0, -1.0]:
			if float(_at[2]) == 0.0 or float(_at[2]) == dir:
				out.append(["AT", at, dir])
		return out
	var mark := "X" if kind == "stalker" else ""
	for ch in Level.THREAT_CHARS:
		if Level.THREAT_CHARS[ch] == kind:
			mark = String(ch)
	var size: Vector2 = (EnemyDefs.DEFS.get(kind, {"size": Vector2(14, 30)}) as Dictionary).get("size", Vector2(14, 30))
	var half := size.x * 0.5
	var fit := float((Enemy3D.SPEC[kind] as Dictionary)["fit"][1])
	var avoid := String(EnemyDefs.tall_mode(kind)) == "avoid"
	var walls: Array = []
	var ceils: Array = []
	for r in _rows.size():
		for c in _cols:
			var feet := Vector2((float(c) + 0.5) * TILE, float(r + 1) * TILE)
			if mark != "" and _ch(c, r) == mark:
				out.append(["S1", feet, 1.0])
				out.append(["S1", feet, -1.0])
			if not _standable(c, r, size.y):
				continue
			var room: float = Level.room_above(c, feet.y, fit + 16.0, Callable(self, "solid"), Callable(self, "deck"))
			if avoid and room < fit:
				continue                                  # omijający tu nie wejdzie (enemy.gd `_headroom_guard`)
			for dir in [1.0, -1.0]:
				var face: float = Level.wall_scan(feet.x, feet.y, 8.0, minf(fit, 40.0), dir, REACH, Callable(self, "solid"))
				if face < REACH:
					var x: float = feet.x + dir * minf(face - half - 0.5, 0.0)          # bliżej niż pół ciała — dosunięty do ściany
					walls.append(["S2", Vector2(x, feet.y), dir])
					if (ALWAYS.get("%s/%s" % [kind, map_id], []) as Array).has(Vector2i(c, r)):
						out.append(walls.back())
			if room < fit + 14.0:
				ceils.append(["S3", feet, 1.0 if _rng.randf() < 0.5 else -1.0])
	var rocks: Array = []
	if kind == "stalker":
		for r in _rows.size():
			for c in _cols:
				var feet := Vector2((float(c) + 0.5) * TILE, float(r + 1) * TILE)
				if _standable(c, r, size.y):
					var up: float = Level.room_above(c, feet.y, fit, Callable(self, "solid"), Callable(self, "_no_deck"))
					if up >= ROCK_FROM and up < fit:
						rocks.append(["S4", feet, 1.0 if rocks.size() % 2 == 0 else -1.0])
	for list in [walls, ceils, rocks]:
		var pool: Array = list.duplicate()
		for i in mini(per, pool.size()):
			var j := _rng.randi_range(i, pool.size() - 1)
			var t = pool[i]
			pool[i] = pool[j]
			pool[j] = t
			out.append(pool[i])
	return out

## Stopy odsunięte od ściany tak jak fizyka ciała ruchu (pół szerokości `size` od lica w pasie wysokości ciała): punkt ze środka kafla przy
## ścianie stawiał Rzeźnika (26 px) 8 px od niej — w grze ciało by go odepchnęło.
func _settle(feet: Vector2, kind: String) -> Vector2:
	var size: Vector2 = (EnemyDefs.DEFS.get(kind, {"size": Vector2(14, 30)}) as Dictionary).get("size", Vector2(14, 30))
	var half := size.x * 0.5
	for dir in [1.0, -1.0]:
		var face: float = Level.wall_scan(feet.x, feet.y, 1.0, size.y, dir, half + 1.0, Callable(self, "solid"))
		if face < half + 0.5:
			feet.x -= dir * (half + 0.5 - face)
	return feet

# ---------------------------------------------------------------- pomiar

## Losowanie punktów ma ziarno na mapę i rodzaj (CLEARANCE_PLAN.md E0: „stałe ziarno”): jedno wspólne (87) przesuwało próbki wszystkich
## dalszych map po każdej zmianie wcześniejszej — zawały 1.2 i 1.3 (PR #991) zmieniły punkty kryjówki i wyciągnęły stary przypadek.
func _audit(map_id: String, kind: String, per: int) -> void:
	_rng.seed = ("87/%s/%s" % [map_id, kind]).hash()
	for pt in _points(map_id, kind, per):
		_feet = _settle(pt[1], kind)
		var e: Node3D = Enemy3D.new()
		e.set("life_seed", 5)
		root.add_child(e)
		if not e.setup(kind, kind == "stalker"):
			e.free()
			return
		e.position = Vector3(_feet.x * PX, -_feet.y * PX, 0.3)
		e.set("ceiling", Callable(self, "rock_at" if kind == "stalker" else "headroom_at"))
		e.set("wall", Callable(self, "wall_at"))
		e.set("body_half", float((EnemyDefs.DEFS.get(kind, {"size": Vector2(14, 30)}) as Dictionary).get("size", Vector2(14, 30)).x) * 0.5)
		if kind == "stalker":
			e.set("cells", Callable(self, "cell_shape"))
		var groups := _groups(e)
		var flip: bool = float(pt[2]) < 0.0
		var dt := 1.0 / 60.0
		var worst := {}
		for f in 114:
			var phase := "idle"
			if f < 30:
				e.call("pose", dt, "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
			elif f < 54:
				phase = "walk"
				e.call("pose", dt, "walk", flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 40.0, 40.0 * dt)
			elif f < 84:
				phase = "windup"
				e.call("motion_context", {"winding": true, "windup_remaining": maxf(0.5 - float(f - 54) * dt, 0.0), "windup_duration": 0.5})
				e.call("pose", dt, "windup", flip, Color.WHITE, 0.0, 1, true, 0.0, 1, true, 0.0)
			else:
				phase = "attack"
				if f == 84:
					e.call("motion_context", {"winding": false})
					e.call("trigger", "attack", "")
				e.call("pose", dt, "idle", flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0)
			if f >= SETTLE and f % 3 == 0:
				var depth := _measure(e, groups)
				if kind == "stalker":
					depth["rock"] = _rock_over(e, groups["head"])
				if _trace:
					var parts := ""
					for part in depth:
						if float(depth[part]) > 0.05:
							var q: Vector2 = _deep_at.get(part, _feet)
							parts += " %s=%.1f@(%+.1f,%+.1f)" % [part, float(depth[part]), q.x - _feet.x, _feet.y - q.y]
					print("[CLIP_TRACE] %s zwrot %+d f%d %s low=%.2f room=%.1f top=%.1f%s" % [kind, int(pt[2]), f, phase,
						float(e.get("squeeze_low")), float(e.get("_sq_room")), float(e.get("squeeze_top")), parts])
				for part in depth:
					if float(depth[part]) > float((worst.get(part, [0.0]) as Array)[0]):
						worst[part] = [float(depth[part]), phase]
		e.free()
		_record(kind, String(pt[0]), map_id, pt[1], worst)

## Próbki otoczki skóry (enemy3d.gd `_hull`) po częściach ciała, każda z łańcuchem kości, wzdłuż którego idzie `_depth`: od bioder przez stawy
## do kości próbki (ręka: kręgosłup, bark, łokieć, nadgarstek — przebicie liczone od strony ciała). Tasak — skrajne punkty broni (`_blade[3]`)
## na dłoni.
func _groups(e: Node3D) -> Dictionary:
	if (e.get("_hull") as Array).is_empty():
		e.call("_prepare_hull")
	var sk: Skeleton3D = e.get("_sk")
	var part_of := {}
	var bones: Dictionary = e.get("_b")
	for side in ["Right", "Left"]:
		if bones.has(side + "ForeArm"):
			_mark(sk, int(bones[side + "ForeArm"]), "arms", part_of)
		if bones.has(side + "UpLeg"):
			_mark(sk, int(bones[side + "UpLeg"]), "legs", part_of)
		if bones.has(side + "Shoulder"):
			part_of[int(bones[side + "Shoulder"])] = "head"
	if bones.has("Neck"):
		_mark(sk, int(bones["Neck"]), "head", part_of)
	if bones.has("Spine2"):
		part_of[int(bones["Spine2"])] = "head"
	var hips := int(bones["Hips"])
	var owner_of: Dictionary = e.call("_hull_owner_map")
	var out := {}
	for p in PARTS:
		out[p] = []
	for sample in e.get("_hull"):
		var main: int = e.call("_hull_main", sample, owner_of)
		var part := String(part_of.get(main, "torso"))
		(out[part] as Array).append([sample, _bone_chain(sk, hips, main)])
	var blade: Array = e.get("_blade")
	if blade.size() >= 4:
		var hand := int(blade[0])
		for q in blade[3]:
			(out["blade"] as Array).append([[[hand, q, 1.0]], _bone_chain(sk, hips, hand)])
	return out

## Kości od `root` do `bone` (włącznie) po rodzicach; `bone` spoza gałęzi `root` — [root, bone].
func _bone_chain(sk: Skeleton3D, root: int, bone: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	var b := bone
	while b >= 0:
		out.append(b)
		if b == root:
			out.reverse()
			return out
		b = sk.get_bone_parent(b)
	return PackedInt32Array([root, bone])

func _mark(sk: Skeleton3D, bone: int, part: String, part_of: Dictionary) -> void:
	var stack: Array = [bone]
	while not stack.is_empty():
		var b: int = stack.pop_back()
		part_of[b] = part
		stack.append_array(Array(sk.get_bone_children(b)))

## Najgłębsze wejście (px) każdej części w świat w bieżącej pozie.
func _measure(e: Node3D, groups: Dictionary) -> Dictionary:
	var sk: Skeleton3D = e.get("_sk")
	var g := sk.global_transform
	var poses := {}
	var out := {}
	var cache := {}
	var joints := {}
	for part in groups:
		var deepest := 0.0
		for entry in groups[part]:
			var point := Vector3.ZERO
			for inf in entry[0]:
				var bone: int = inf[0]
				if not poses.has(bone):
					poses[bone] = sk.get_bone_global_pose(bone)
				point += (poses[bone] as Transform3D) * (inf[1] as Vector3) * float(inf[2])
			var w := g * point
			_chain = _joints(sk, g, entry[1], poses, joints)
			_chain_bone = (entry[1] as PackedInt32Array)[(entry[1] as PackedInt32Array).size() - 1]
			var dd := _depth(Vector2(w.x, -w.y) / PX, cache)
			if dd > deepest:
				deepest = dd
				_deep_at[part] = Vector2(w.x, -w.y) / PX
		out[part] = deepest
	return out

## O ile (px) głowa i barki Stalkera są ponad stropem ze skały w swojej kolumnie, jeśli ma on co najmniej ROCK_FROM px nad stopami.
func _rock_over(e: Node3D, head: Array) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var g := sk.global_transform
	var poses := {}
	var rooms := {}
	var over := 0.0
	for entry in head:
		var point := Vector3.ZERO
		for inf in entry[0]:
			var bone: int = inf[0]
			if not poses.has(bone):
				poses[bone] = sk.get_bone_global_pose(bone)
			point += (poses[bone] as Transform3D) * (inf[1] as Vector3) * float(inf[2])
		var w := g * point
		var c := int(floor(w.x / PX / TILE))
		if not rooms.has(c):
			rooms[c] = Level.room_above(c, _feet.y, 96.0, Callable(self, "solid"), Callable(self, "_no_deck"))
		if float(rooms[c]) >= ROCK_FROM:
			over = maxf(over, w.y / PX + _feet.y - float(rooms[c]))
	return over

## Stawy łańcucha `chain` (kości) w px świata gry; `joints` — pamięć tej klatki.
func _joints(sk: Skeleton3D, g: Transform3D, chain: PackedInt32Array, poses: Dictionary, joints: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	for bone in chain:
		if not joints.has(bone):
			if not poses.has(bone):
				poses[bone] = sk.get_bone_global_pose(bone)
			var a := g * (poses[bone] as Transform3D).origin
			joints[bone] = Vector2(a.x, -a.y) / PX
		out.append(joints[bone])
	return out

## Jak głęboko (px) punkt świata gry `q` jest w przeszkodzie albo za nią, patrząc od ciała. W litym kaflu albo płycie pomostu — do najbliższego
## boku od strony powietrza. W powietrzu — przebicie: łamana ciała przez stawy `_chain` (biodra → kręgosłup → szyja → głowa, bark → łokieć →
## nadgarstek) i dalej do punktu wchodzi w lity kafel albo płytę pomostu jednym bokiem i wychodzi przeciwległym (głowa nad kratą, pod którą
## stoi; dłoń przez cienką ścianę) → o ile punkt jest za bokiem wejścia. Ręka sięgająca nad kratę z sąsiedniej, otwartej kolumny przechodzi
## nad płytą albo zahacza o jej narożnik (wejście bokiem, wyjście górą) — to nie przebicie, liczy się tylko głębokość wewnątrz. Podłoga
## i to, co pod stopami, się nie liczy. `cache`: odczyty siatki w tej klatce.
func _depth(q: Vector2, cache: Dictionary) -> float:
	var h := _feet.y - q.y
	if h <= 0.5:
		return 0.0
	var c := int(floor(q.x / TILE))
	var r := int(floor(q.y / TILE))
	var lx := q.x - float(c) * TILE
	var ly := q.y - float(r) * TILE
	if solid(c, r):
		var d := TILE
		if not solid(c, r - 1):
			d = minf(d, ly)
		if not solid(c, r + 1):
			d = minf(d, TILE - ly)
		if not solid(c - 1, r):
			d = minf(d, lx)
		if not solid(c + 1, r):
			d = minf(d, TILE - lx)
		return d
	var v := deck(c, r)
	if v > 0.0 and ly < v * TILE:
		var dd := minf(v * TILE - ly, ly if not solid(c, r - 1) else TILE)
		if not solid(c - 1, r) and deck(c - 1, r) <= 0.0:              # koniec płyty: wejście bokiem (dłoń przy krawędzi stopnia)
			dd = minf(dd, lx)
		if not solid(c + 1, r) and deck(c + 1, r) <= 0.0:
			dd = minf(dd, TILE - lx)
		return dd
	var lo := q
	var hi := q
	for pt in _chain:
		lo = lo.min(pt)
		hi = hi.max(pt)
	var best := 0.0
	for cy in range(int(floor(lo.y / TILE)), int(floor(hi.y / TILE)) + 1):
		if float(cy) * TILE >= _feet.y - 0.5:
			continue                                                    # podłoga i niżej
		for cx in range(int(floor(lo.x / TILE)), int(floor(hi.x / TILE)) + 1):
			var key := Vector2i(cx, cy)
			if not cache.has(key):
				cache[key] = cell_shape(cx, cy)
			var sv: float = cache[key]
			if sv <= 0.0:
				continue
			var lo_c := Vector2(cx, cy) * TILE
			var hi_c := Vector2(cx + 1.0, cy + sv) * TILE
			var pkey := Vector3i(_chain_bone, cx, cy)                   # początek łamanej (stawy) jest wspólny dla punktów skóry tej kości
			if not cache.has(pkey):
				var st := [0, Vector2.ZERO, Vector2.ZERO, -1]
				for i in _chain.size() - 1:
					if not _pierce_step(st, _chain[i], _chain[i + 1], lo_c, hi_c):
						break
				cache[pkey] = st
			var state: Array = (cache[pkey] as Array).duplicate()
			if int(state[0]) < 2 and _chain.size() > 0:
				_pierce_step(state, _chain[_chain.size() - 1], q, lo_c, hi_c)
			if int(state[0]) == 3:
				best = maxf(best, maxf((q - (state[1] as Vector2)).dot(state[2] as Vector2), 0.0))
	return best

## Krok przebicia prostokąta [lo, hi] łamaną: odcinek a → b przy stanie `st` = [0 — jeszcze nie weszła, 1 — weszła (punkt wejścia, normalna
## boku w głąb, oś), 2 — bez przebicia (zaczyna się w środku albo wyszła innym bokiem: narożnik), 3 — przebita (wejście jednym bokiem, wyjście
## przeciwległym)]. Głębokość przebicia: o ile ostatni punkt łamanej jest za bokiem wejścia (`_depth`). false — stan już rozstrzygnięty.
func _pierce_step(st: Array, a: Vector2, b: Vector2, lo: Vector2, hi: Vector2) -> bool:
	if int(st[0]) >= 2:
		return false
	var d := b - a
	var inv := Vector2(1.0 / d.x if absf(d.x) > 1.0e-6 else 1.0e9, 1.0 / d.y if absf(d.y) > 1.0e-6 else 1.0e9)
	var t0 := (lo - a) * inv
	var t1 := (hi - a) * inv
	var nx := minf(t0.x, t1.x)
	var ny := minf(t0.y, t1.y)
	var fx := maxf(t0.x, t1.x)
	var fy := maxf(t0.y, t1.y)
	var te := maxf(nx, ny)
	var tx := minf(fx, fy)
	if te > tx or tx < 0.0 or te > 1.0:
		return true                                                     # odcinek mija prostokąt
	if int(st[0]) == 0:
		if te < 0.0:
			st[0] = 2                                                   # łamana zaczyna się w środku — to głębokość wewnątrz, nie przebicie
			return false
		st[0] = 1
		st[3] = 0 if nx > ny else 1
		st[1] = a + d * te
		st[2] = Vector2(signf(d.x), 0.0) if int(st[3]) == 0 else Vector2(0.0, signf(d.y))
	if tx <= 1.0:
		st[0] = 3 if (0 if fx < fy else 1) == int(st[3]) else 2      # wyjście przeciwległym bokiem albo narożnik
		return false
	return true

func _record(kind: String, scen: String, map_id: String, feet: Vector2, worst: Dictionary) -> void:
	if not _stats.has(kind):
		_stats[kind] = {}
	if not (_stats[kind] as Dictionary).has(scen):
		_stats[kind][scen] = {"n": 0, "over": 0, "max": {}, "where": {}}
	var st: Dictionary = _stats[kind][scen]
	st["n"] = int(st["n"]) + 1
	var over := false
	for part in worst:
		var d: float = worst[part][0]
		var lim := LIMIT_BLADE if part == "blade" else LIMIT
		if part != "legs" and d > lim:
			over = true
			if kind != "stalker" or part == "rock":
				_bad.append("%s %s %s (%d, %d) %s %s %.1f px" % [kind, scen, map_id, int(feet.x / TILE), int(feet.y / TILE) - 1, part, worst[part][1], d])
		if d > float((st["max"] as Dictionary).get(part, 0.0)):
			st["max"][part] = d
			st["where"][part] = "%s (%d, %d) %s" % [map_id, int(feet.x / TILE), int(feet.y / TILE) - 1, worst[part][1]]
	if over:
		st["over"] = int(st["over"]) + 1

func _report(maps: Array, kinds: Array, secs: float) -> String:
	var lines: Array = []
	lines.append("# Audyt kolizji modeli wrogów ze światem (CLEARANCE_PLAN.md E0)")
	lines.append("")
	lines.append("Mapy: %s; S1 dom, S2 ściana (≤ %d na mapę), S3 strop (≤ %d); czas %.0f s. Wejście w px świata (otoczka skóry, tasak — skrajne punkty ostrza)." % [", ".join(maps), PER, PER, secs])
	lines.append("Próg `--check`: ręce, głowa, tułów ≤ %.0f px, tasak ≤ %.0f px (nogi tylko w raporcie). Stalker przenika — bez progu, poza głową w stropie ze skały od %.0f px nad stopami (≤ %.0f px)." % [LIMIT, LIMIT_BLADE, ROCK_FROM, LIMIT])
	lines.append("")
	lines.append("| Rodzaj | Scen. | Punkty | > próg | Ręce | Głowa | Tułów | Nogi | Tasak | Najgorsze |")
	lines.append("|---|---|---|---|---|---|---|---|---|---|")
	for k in kinds:
		if not _stats.has(k):
			continue
		for scen in SCENARIOS:
			if not (_stats[k] as Dictionary).has(scen):
				continue
			var st: Dictionary = _stats[k][scen]
			var mx: Dictionary = st["max"]
			var worst_part := ""
			var worst_d := 0.0
			for part in mx:
				if part != "legs" and float(mx[part]) > worst_d:
					worst_d = float(mx[part])
					worst_part = String(part)
			var cells: Array = []
			for part in PARTS:
				cells.append("%.1f" % float(mx.get(part, 0.0)) if mx.has(part) else "—")
			lines.append("| %s | %s | %d | %d | %s | %s |" % ["%s (przenika)" % k if k == "stalker" else k, scen, int(st["n"]), int(st["over"]), " | ".join(cells),
				("%s %s" % [worst_part, st["where"][worst_part]]) if worst_part != "" else "—"])
	if _stats.has("stalker"):
		var rocks: Array = []
		for scen in SCENARIOS:
			if (_stats["stalker"] as Dictionary).has(scen):
				var rs: Dictionary = _stats["stalker"][scen]
				rocks.append("%s %.1f px%s" % [scen, float((rs["max"] as Dictionary).get("rock", 0.0)), (" — " + String(rs["where"]["rock"])) if (rs["where"] as Dictionary).has("rock") else ""])
		lines.append("")
		lines.append("Stalker, głowa i barki ponad stropem ze skały (od %.0f px nad stopami): %s" % [ROCK_FROM, "; ".join(rocks)])
	if not _bad.is_empty():
		lines.append("")
		lines.append("Przypadki ponad próg: %d" % _bad.size())
		for b in _bad.slice(0, 40):
			lines.append("- %s" % b)
	return "\n".join(lines) + "\n"
