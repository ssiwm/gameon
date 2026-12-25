extends SceneTree
## Skok z biegu (przegląd animacji 2026-12-08, P3; char3d.gd AIR_RUN_*, `_air_lead`). Dotąd poza lotu szła tylko z prędkości pionowej
## z prawą nogą zawsze z przodu: rozkrok z ostatniego kroku znikał w 0,13 s, nogi zamieniały się w powietrzu, tułów prostował się do 1–4°.
## Skok z biegu 95 px/s z kilku faz kroku (odbicie w różnych miejscach cyklu), lot jak w grze (−260 → +260 px/s w 0,6 s), lądowanie w bieg:
## (1) w locie (od 0,1 s po odbiciu) nogi nie zamieniają się miejscami;
## (2) rozkrok w locie średnio ≥ 3 px (było ok. 0,3 px);
## (3) tułów w locie ≥ 10° do przodu (było 1–4°);
## (4) ziemi dotyka noga, która prowadziła w locie (pierwsze 3 klatki po lądowaniu; potem bieg robi zwykły następny krok);
## (5) skok z miejsca: bez rozkroku z biegu, w locie z przodu noga wysunięta w postawie (dawniej zawsze prawa — z klipu postoju
##     z przodu jest lewa, więc nogi zamieniały się przy odbiciu), tułów < 12°; bieg tyłem — bez rozkroku i pochylenia.
##   godot --headless --path prototype -s tools/test_run_jump.gd     → ostatni wiersz: [RUN-JUMP] PASS / FAIL
const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const RUN_PX := 95.0
const AIR_FRAMES := 36

var _fails := 0


func _check(name: String, ok: bool) -> void:
	print("[RUN-JUMP] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _new_char() -> Node2D:
	var c: Node2D = Char3D.new()
	c.life_seed = 7
	root.add_child(c)
	if not c.setup("male_scav", "m83"):
		return null
	c._set_on_screen(true)
	return c


func _px(c: Node2D, bone: String) -> Vector2:
	return c._to_px(c._gp(c._sk.find_bone("mixamorig_" + bone)).origin)


## Rozkrok w px: lewa stopa minus prawa wzdłuż kierunku patrzenia (+ lewa z przodu).
func _split(c: Node2D, side: float) -> float:
	return (_px(c, "LeftFoot").x - _px(c, "RightFoot").x) * side


func _torso(c: Node2D, side: float) -> float:
	var h := _px(c, "Hips")
	var n := _px(c, "Neck")
	return rad_to_deg(atan2((n.x - h.x) * side, h.y - n.y))


## Rozbieg `run_frames` klatek w stanie `ground`, lot AIR_FRAMES klatek, potem 12 klatek na ziemi; zwraca rozkrok i tułów w każdej klatce.
func _jump(ground: String, speed: float, run_frames: int, back := false) -> Dictionary:
	var c := _new_char()
	var side := 1.0
	var aim := Vector2(-side if back else side, 0.0)
	c.back_run = back
	for f in run_frames:
		c.update(DT, ground, side, aim, speed)
	var pre := _split(c, side)
	var air := PackedFloat32Array()
	var tor := PackedFloat32Array()
	for f in AIR_FRAMES:
		c.air_vy = lerpf(-260.0, 260.0, f / float(AIR_FRAMES - 1))
		c.update(DT, "jump" if c.air_vy < 0.0 else "fall", side, aim, speed)
		air.append(_split(c, side))
		tor.append(_torso(c, side))
	var land := PackedFloat32Array()
	for f in 12:
		c.update(DT, ground, side, aim, speed)
		land.append(_split(c, side))
	var out := {"pre": pre, "air": air, "torso": tor, "land": land, "run": float(c._air_run), "lead": float(c._air_lead)}
	c.queue_free()
	return out


func _run() -> void:
	await process_frame
	var leads := {}
	for run_frames in [40, 44, 48, 52, 56, 60]:
		var r := _jump("run", RUN_PX, run_frames)
		var air: PackedFloat32Array = r["air"]
		var tor: PackedFloat32Array = r["torso"]
		var land: PackedFloat32Array = r["land"]
		var sign0 := signf(air[air.size() / 2])
		var swaps := 0
		var mean := 0.0
		var lean := INF
		for f in range(6, air.size()):
			if signf(air[f]) != sign0 and absf(air[f]) > 0.5:
				swaps += 1
			mean += absf(air[f])
			lean = minf(lean, tor[f])
		mean /= float(air.size() - 6)
		var land_swaps := 0
		for f in 2:                                               # od pierwszej klatki noga niesie ciało: w trzeciej mija już drugą
			if signf(land[f]) != sign0 and absf(land[f]) > 0.5:
				land_swaps += 1
		leads[sign0] = true
		var tag := "rozbieg %d kl." % run_frames
		_check("%s: w locie bez zamiany nóg (%d klatek z drugą nogą z przodu)" % [tag, swaps], swaps == 0)
		_check("%s: rozkrok w locie średnio %.2f px ≥ 3" % [tag, mean], mean >= 3.0)
		_check("%s: tułów w locie najmniej %.1f° ≥ 10" % [tag, lean], lean >= 10.0)
		_check("%s: ląduje na nodze, która prowadziła w locie (%d klatek z drugą z przodu)" % [tag, land_swaps], land_swaps == 0)
	_check("różne fazy odbicia dają obie nogi prowadzące %s" % str(leads.keys()), leads.size() == 2)
	# (5) skok z miejsca
	var s := _jump("idle", 0.0, 60)
	var apex := (s["air"] as PackedFloat32Array)[AIR_FRAMES / 2]
	var pre := float(s["pre"])
	var still_lean := -INF
	for f in range(6, AIR_FRAMES):
		still_lean = maxf(still_lean, (s["torso"] as PackedFloat32Array)[f])
	_check("skok z miejsca: bez rozkroku z biegu (_air_run %.2f), z przodu noga wysunięta w postawie (postawa %.2f px, apeks %.2f px)" % [
		s["run"], pre, apex], float(s["run"]) == 0.0 and signf(apex) == signf(pre))
	_check("skok z miejsca: tułów w locie najwyżej %.1f° < 12" % still_lean, still_lean < 12.0)
	var b := _jump("run", RUN_PX, 50, true)
	_check("bieg tyłem: skok bez rozkroku i pochylenia (_air_run %.2f)" % b["run"], float(b["run"]) == 0.0)
	print("[RUN-JUMP] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
