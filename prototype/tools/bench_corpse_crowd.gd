extends SceneTree
## Koszt wielu upadków naraz w tłumie (ENEMY_DEATH_PLAN.md D9 — odbiór). N wrogów stoi ciasno w płaszczyźnie gry obok ściany; wybuch
## w środku tłumu zabija wszystkich w tej samej klatce, a ciała padają od niego, na siebie i na ścianę we wspólnej przestrzeni zwłok
## (`Ragdoll.Space` z kaflami, jak view3d.gd `_corpse_space`). Ten sam tłum mierzony trzy razy: żywy (marsz w miejscu), upadek
## z ragdollem (do zastygnięcia wszystkich ciał i jeszcze `REST_FRAMES` klatek leżenia) i ten sam upadek bez ragdolla (sam klip
## śmierci, `_ragdoll = null` po `die()`), przez ten sam czas. Krok obrazu stały (`--fps`), klatki silnika bez limitu.
## `--realtime`: krok obrazu jak w grze z limitem `--fps` — czas poprzedniej klatki, nie krótszy niż 1 / fps (view3d.gd daje wrogom
## `delta` klatki, a ragdoll dzieli go na podkroki po 1/60 s, najwyżej MAX_SUBSTEPS): pokazuje, czy wolna klatka nie spowalnia następnych.
## `--active=N`: najwięcej ciał w ruchu naraz (`Space.max_active`, domyślnie jak w grze view3d.gd MAX_ACTIVE_RAGDOLLS; 0 — bez limitu):
## nadmiarowe ciała padają samym klipem i dołączają w locie, gdy któreś zastygnie.
## `--starts=N`: najwięcej nowych ragdolli w jednej klatce (`Space.max_starts`, domyślnie view3d.gd MAX_RAGDOLL_STARTS; 0 — bez limitu):
## reszta zabitych w wybuchu dołącza w następnych klatkach.
## `pose` — wywołania `pose()` całego tłumu; `klatka` — cała klatka silnika od początku do początku (z aktualizacją szkieletów
## i sprężyn); `die` — same wywołania `die()` w klatce wybuchu (budowa ragdolla i dopasowanie do skóry); `klatka wybuchu` — `die()`
## i pierwsza `pose()` tłumu po nim, `następne` — `pose()` dwóch kolejnych klatek (tam startują ragdolle ponad limit startów).
## godot --headless --path prototype -s tools/bench_corpse_crowd.gd [-- --counts=4,8,12,16 --fps=60,30 --runs=3 --gap=0.6
##     --kinds=slepiec,trzosek --realtime --active=4 --starts=2 --out=WYNIK.json]
const Enemy := preload("res://scripts/enemy3d.gd")
const Ragdoll := preload("res://scripts/enemy_ragdoll.gd")
const PX := 1.8 / 22.0
const TILE_M := 16.0 * PX
## Skład tłumu: pierwsze N z listy. Kolejność z tabel reżysera (najczęściej Ślepcy i Trzoski), od 14 wzwyż wszystkie rodzaje
## z pełnym ragdollem (bez Stalkera i organizmów z deformacją).
const MIX := ["slepiec", "trzosek", "slepiec", "wolek", "trzosek", "kaplan", "podsluchacz", "slepiec",
		"trzosek", "mimik", "rzeznik", "zerca", "skoczek", "lupacz", "trzosek", "slepiec"]
const WARM_FRAMES := 12
const ALIVE_FRAMES := 60
const REST_FRAMES := 60
const FALL_MAX := 6.0             ## s: najdłużej czekamy na zastygnięcie wszystkich ciał
const WALL_GAP := 0.4             ## m od skrajnego wroga do lica ściany

var counts: Array[int] = [4, 8, 12, 16]
var fps_list: Array[int] = [60, 30]
var runs := 3
var gap := 0.6
var kinds: Array = MIX
var output := ""
var realtime := false
var active := -1
var starts := -1

## Mapa: grunt w wierszach ≥ 0 (wierzch y = 0), lita kolumna od `wall_c` w prawo.
class Grid:
	var wall_c := 1 << 20

	func shape(c: int, r: int) -> float:
		if r >= 0:
			return 1.0
		if r >= -12 and c >= wall_c:
			return 1.0
		return 0.0

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--counts="):
			counts.clear()
			for s in arg.substr(9).split(","):
				counts.append(clampi(s.to_int(), 1, 48))
		elif arg.begins_with("--fps="):
			fps_list.clear()
			for s in arg.substr(6).split(","):
				fps_list.append(clampi(s.to_int(), 10, 240))
		elif arg.begins_with("--runs="):
			runs = clampi(arg.substr(7).to_int(), 1, 20)
		elif arg.begins_with("--gap="):
			gap = clampf(arg.substr(6).to_float(), 0.2, 3.0)
		elif arg.begins_with("--kinds="):
			kinds = Array(arg.substr(8).split(","))
		elif arg.begins_with("--out="):
			output = arg.substr(6)
		elif arg == "--realtime":
			realtime = true
		elif arg.begins_with("--active="):
			active = clampi(arg.substr(9).to_int(), 0, 48)
		elif arg.begins_with("--starts="):
			starts = clampi(arg.substr(9).to_int(), 0, 48)
	if active < 0:
		# view3d.gd wczytany dopiero teraz: `preload` w skrypcie -s kompiluje go przed rejestracją autoloadów
		active = int((load("res://scripts/view3d.gd") as Script).get_script_constant_map().get("MAX_ACTIVE_RAGDOLLS", 0))
	if starts < 0:
		starts = int((load("res://scripts/view3d.gd") as Script).get_script_constant_map().get("MAX_RAGDOLL_STARTS", 0))
	Engine.max_fps = 0
	call_deferred("_run")

func _run() -> void:
	print("[CROWD] CPU: %s, %d wątków, Godot %s" % [OS.get_processor_name(), OS.get_processor_count(), Engine.get_version_info()["string"]])
	print("[CROWD] skład: %s, odstęp %.2f m, %d przebiegi na wariant%s" % [", ".join(PackedStringArray(kinds)), gap, runs,
			", krok = czas poprzedniej klatki (--realtime)" if realtime else ""])
	print("[CROWD] nowych ciał na klatkę: %s" % (str(starts) if starts > 0 else "bez limitu"))
	print("[CROWD] ciał w ruchu naraz: %s, podkroków na klatkę najwyżej %d, build %s" % [str(active) if active > 0 else "bez limitu",
			Ragdoll.MAX_SUBSTEPS, "debug" if OS.is_debug_build() else "release"])
	var results := []
	for fps in fps_list:
		for n in counts:
			var per_run := []
			for r in runs:
				per_run.append(await _measure(n, fps))
			var row := _summary(n, fps, per_run)
			results.append(row)
			_print_row(row)
	if output != "":
		var file := FileAccess.open(output, FileAccess.WRITE)
		file.store_string(JSON.stringify(results, "\t"))
		file.close()
	print("[CROWD] done")
	root.get_node("Audio").quit_game(0)

## Tłum `n` wrogów od lewej do prawej, ściana WALL_GAP za ostatnim.
func _spawn(n: int, space: Ragdoll.Space) -> Array:
	var crowd := []
	var x0 := -0.5 * (n - 1) * gap
	for i in n:
		var e := Enemy.new()
		root.add_child(e)
		e.life_seed = 11 + i * 7
		e.setup(String(kinds[i % kinds.size()]))
		e.position = Vector3(x0 + i * gap, 0.0, 0.0)
		e.rag_space = space
		e.corpse_hold = 30.0               # leżą do końca pomiaru, jak widoczne zwłoki w widoku
		crowd.append(e)
	return crowd

func _space(n: int) -> Ragdoll.Space:
	var grid := Grid.new()
	grid.wall_c = ceili((0.5 * (n - 1) * gap + WALL_GAP) / TILE_M)
	var space := Ragdoll.Space.new()
	space.set("max_active", active)          # set/get: narzędzie działa też na kodzie sprzed limitu (porównanie buildów)
	space.set("max_starts", starts)
	space.cells = Callable(grid, "shape")
	space.set_meta("grid", grid)           # Callable nie trzyma obiektu RefCounted
	return space

## Jedna klatka: `pose()` całego tłumu, potem oddanie klatki silnikowi. Zwraca [pose ms, klatka ms, krok s].
var _frame_start := 0
func _frame(crowd: Array, dt: float, anim: String) -> Array:
	var t0 := Time.get_ticks_usec()
	for e: Enemy in crowd:
		e.pose(dt, anim, false, Color.WHITE)
	var pose_ms := (Time.get_ticks_usec() - t0) / 1000.0
	await process_frame
	var now := Time.get_ticks_usec()
	var frame_ms := (now - t0) / 1000.0
	return [pose_ms, frame_ms, dt]

func _die_all(crowd: Array, keep_ragdoll: bool) -> float:
	var t0 := Time.get_ticks_usec()
	for e: Enemy in crowd:
		var side := signf(0.0 - e.position.x)
		e.die(side if side != 0.0 else 1.0)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	if not keep_ragdoll:
		for e: Enemy in crowd:
			e._ragdoll = null
			e.set("_rag_wait", false)
	return ms

static func _with_ragdoll(crowd: Array) -> int:
	var count := 0
	for e: Enemy in crowd:
		count += 1 if e._ragdoll != null else 0
	return count

func _free(crowd: Array) -> void:
	for e: Enemy in crowd:
		e.free()

func _measure(n: int, fps: int) -> Dictionary:
	var dt := 1.0 / fps
	var out := {}
	# z ragdollem: żywy tłum, wybuch, upadek do zastygnięcia wszystkich, leżenie
	var space := _space(n)
	var crowd := _spawn(n, space)
	for f in WARM_FRAMES:
		await _frame(crowd, dt, "idle")
	var alive := []
	for f in ALIVE_FRAMES:
		alive.append(await _frame(crowd, dt, "walk"))
	out["alive"] = alive
	out["die_ms"] = _die_all(crowd, true)
	out["rag_at_die"] = _with_ragdoll(crowd)
	var fall := []
	var rested := 0
	var t := 0.0
	var first_rest := INF
	var contacts := 0
	var step := maxf(dt, float(out["die_ms"]) / 1000.0) if realtime else dt
	while t < FALL_MAX:
		var fr: Array = await _frame(crowd, step, "death")
		fall.append(fr)
		t += step
		if realtime:
			step = maxf(dt, float(fr[1]) / 1000.0)
		rested = 0
		for e: Enemy in crowd:
			if e._death_rest:
				rested += 1
		if rested > 0:
			first_rest = minf(first_rest, t)
		if rested == n:
			break
	for e: Enemy in crowd:
		if e._ragdoll != null:
			contacts += int(e._ragdoll.contacts.get("body", 0))
	out["rag_total"] = _with_ragdoll(crowd)
	out["fall"] = fall
	out["rest_t"] = t
	out["first_rest_t"] = first_rest
	out["all_rested"] = rested == n
	out["body_contacts"] = contacts
	var rest := []
	for f in REST_FRAMES:
		rest.append(await _frame(crowd, dt, "death"))
	out["rest"] = rest
	_free(crowd)
	# bez ragdolla: ten sam tłum przez ten sam czas upadku
	crowd = _spawn(n, _space(n))
	for f in WARM_FRAMES:
		await _frame(crowd, dt, "idle")
	for f in ALIVE_FRAMES:
		await _frame(crowd, dt, "walk")
	var die_plain := _die_all(crowd, false)
	var plain := []
	var tp := 0.0
	step = maxf(dt, die_plain / 1000.0) if realtime else dt
	while tp < t - 0.001:
		var fr: Array = await _frame(crowd, step, "death")
		plain.append(fr)
		tp += step
		if realtime:
			step = maxf(dt, float(fr[1]) / 1000.0)
	out["plain"] = plain
	_free(crowd)
	return out

static func _col(frames: Array, k: int) -> Array[float]:
	var v: Array[float] = []
	for f in frames:
		v.append(float(f[k]))
	return v

static func _mean(v: Array[float]) -> float:
	var s := 0.0
	for x in v:
		s += x
	return s / maxf(v.size(), 1)

static func _pct(v: Array[float], ratio: float) -> float:
	var s := v.duplicate()
	s.sort()
	return s[mini(s.size() - 1, int(s.size() * ratio))] if not s.is_empty() else 0.0

static func _median(v: Array[float]) -> float:
	return _pct(v, 0.5)

## Mediana przebiegów dla średnich i p95, największa wartość dla szczytu.
func _summary(n: int, fps: int, per_run: Array) -> Dictionary:
	var row := {"n": n, "fps": fps, "kinds": kinds.slice(0, n) if n <= kinds.size() else kinds}
	for phase in ["alive", "fall", "rest", "plain"]:
		for k in 2:
			var name: String = phase + ("_pose" if k == 0 else "_frame")
			var means: Array[float] = []
			var p95s: Array[float] = []
			var peak := 0.0
			for run: Dictionary in per_run:
				var v := _col(run[phase], k)
				means.append(_mean(v))
				p95s.append(_pct(v, 0.95))
				peak = maxf(peak, _pct(v, 1.0))
			row[name] = {"mean": _median(means), "p95": _median(p95s), "max": peak}
	var dies: Array[float] = []
	var rests: Array[float] = []
	var firsts: Array[float] = []
	var all_ok := true
	var contacts: Array[float] = []
	var at_die: Array[float] = []
	var total: Array[float] = []
	var blast: Array[float] = []
	var next1: Array[float] = []
	var next2: Array[float] = []
	for run: Dictionary in per_run:
		var fall: Array = run["fall"]
		blast.append(float(run["die_ms"]) + (float(fall[0][0]) if fall.size() > 0 else 0.0))
		next1.append(float(fall[1][0]) if fall.size() > 1 else 0.0)
		next2.append(float(fall[2][0]) if fall.size() > 2 else 0.0)
		at_die.append(float(run["rag_at_die"]))
		total.append(float(run["rag_total"]))
		dies.append(float(run["die_ms"]))
		rests.append(float(run["rest_t"]))
		firsts.append(float(run["first_rest_t"]))
		contacts.append(float(run["body_contacts"]))
		all_ok = all_ok and bool(run["all_rested"])
	row["die_ms"] = {"mean": _median(dies), "max": _pct(dies, 1.0)}
	row["blast_ms"] = {"mean": _median(blast), "max": _pct(blast, 1.0), "next": [_median(next1), _median(next2)]}
	for phase in ["fall", "plain"]:
		var rates: Array[float] = []
		var steps: Array[float] = []
		for run: Dictionary in per_run:
			var frames: Array = run[phase]
			var sim := 0.0
			var sub := 0.0
			for fr: Array in frames:
				sim += float(fr[2])
				sub += clampi(ceili(float(fr[2]) / Ragdoll.SUBSTEP - 0.001), 1, Ragdoll.MAX_SUBSTEPS)
			rates.append(frames.size() / maxf(sim, 0.001))
			steps.append(sub / maxf(frames.size(), 1))
		row[phase + "_fps"] = _median(rates)
		row[phase + "_steps"] = _median(steps)
	row["rest_t"] = _median(rests)
	row["first_rest_t"] = _median(firsts)
	row["all_rested"] = all_ok
	row["body_contacts"] = _median(contacts)
	row["rag_at_die"] = _median(at_die)
	row["rag_total"] = _median(total)
	return row

func _print_row(r: Dictionary) -> void:
	var n: int = r["n"]
	var a: Dictionary = r["alive_pose"]
	var f: Dictionary = r["fall_pose"]
	var p: Dictionary = r["plain_pose"]
	var s: Dictionary = r["rest_pose"]
	var ff: Dictionary = r["fall_frame"]
	var pf: Dictionary = r["plain_frame"]
	print("[CROWD] n=%2d %d kl./s | żywi pose %.2f ms | wybuch die() %.2f ms (max %.2f), klatka wybuchu %.2f ms (max %.2f), następne %.2f, %.2f | upadek pose %.2f ms (p95 %.2f, max %.2f), bez ragdolla %.2f (p95 %.2f) → narzut %.2f ms, %.3f ms/ciało | klatka %.2f vs %.2f ms (max %.2f) | zastygnięcie %.2f–%.2f s%s, styki ciał %d | ragdoll %d od razu, %d razem | leżenie pose %.3f ms%s" % [
		n, r["fps"], a["mean"], r["die_ms"]["mean"], r["die_ms"]["max"], r["blast_ms"]["mean"], r["blast_ms"]["max"], r["blast_ms"]["next"][0],
		r["blast_ms"]["next"][1], f["mean"], f["p95"], f["max"], p["mean"], p["p95"],
		f["mean"] - p["mean"], (f["mean"] - p["mean"]) / n, ff["mean"], pf["mean"], ff["max"],
		r["first_rest_t"], r["rest_t"], "" if r["all_rested"] else " (nie wszystkie)", int(r["body_contacts"]), int(r["rag_at_die"]), int(r["rag_total"]), s["mean"],
		" | w upadku %.0f kl./s (bez ragdolla %.0f), podkroki %.2f" % [r["fall_fps"], r["plain_fps"], r["fall_steps"]] if realtime else ""])
