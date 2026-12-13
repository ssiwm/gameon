extends RefCounted
## Krótki plan przejścia dla ciała Łupacza. Odcinek jest ciągły w pikselach,
## tylko sondy kosztu leżą na siatce terenu. Żadna sonda nie przebudowuje skały.
const STEP := 4.0
const LENGTH := 14.0
const LOOK := 20.0
const ROUND := 2.5
const ANGLES := [0, -15, 15, -30, 30, -60, 60, -90, 90]

var direction := Vector2.ZERO
var start := Vector2.INF
var end := Vector2.INF
var goal := Vector2.INF
var center := Vector2.ZERO
var half := Vector2.ZERO
var blocked_normal := Vector2.ZERO
var last_grip := Vector2.INF
var best := INF
var stall := 0.0
var idle := 0.0
var retries := 0
var retreat := 0.0
var rejected := Vector2.ZERO
var probes := 0
var plan_usec := 0

func reset() -> void:
	start = Vector2.INF
	end = Vector2.INF
	goal = Vector2.INF
	best = INF
	stall = 0.0
	idle = 0.0
	retries = 0
	retreat = 0.0
	last_grip = Vector2.INF
	blocked_normal = Vector2.ZERO
	direction = Vector2.ZERO
	rejected = Vector2.ZERO

func measure(pos: Vector2, dest: Vector2, dt: float) -> void:
	var dist := pos.distance_to(dest)
	if not goal.is_finite() or goal.distance_to(dest) > 16.0:
		best = INF
		end = Vector2.INF
	if dist < best - 1.0:
		best = dist
		stall = 0.0
		idle = 0.0
		retries = 0
		rejected = Vector2.ZERO
	else:
		stall += dt
		idle += dt

## Na brzegach strefy dopuszczamy przejście tylko w stronę otwartego chodnika.
## Ostatecznie o przejściu zawsze rozstrzyga kolizja CharacterBody2D.
func _cost(z, bounds: Rect2, core: Rect2i, from: Vector2, v: Vector2, distance: float, body: Vector2) -> float:
	var across := v.orthogonal()
	var width := absf(across.x) * body.x + absf(across.y) * body.y
	var effort := 0.0
	for i in range(1, 6):
		var p := from + v * minf(i * STEP, distance)
		var strokes := 0
		for side in [-1, 0, 1]:
			var q: Vector2 = p + across * (width * side)
			if not bounds.has_point(q):
				if q.y <= bounds.position.y:
					continue
				return INF
			var cost: int = z.claw_cost(q, core)
			if cost < 0:
				return INF
			strokes = maxi(strokes, cost)
		effort += strokes
		if i * STEP >= distance:
			break
	return effort

func plan(z, pos: Vector2, dest: Vector2, size: Vector2) -> bool:
	var t0 := Time.get_ticks_usec()
	var d := dest - pos
	var v := d.normalized()
	var dist := minf(LOOK, d.length())
	var bounds: Rect2 = z.rect_px()
	var core: Rect2i = z.tape_core()
	var body := size * 0.5
	var mid := pos - Vector2(0, body.y)
	var score := INF
	var choice := Vector2.ZERO
	var options := ANGLES.duplicate()
	if absf(d.x) > 1.0:
		options.append(rad_to_deg(v.angle_to(Vector2(signf(d.x), 0))))
	if absf(d.y) > 1.0:
		options.append(rad_to_deg(v.angle_to(Vector2(0, signf(d.y)))))
	for angle in options:
		if absf(angle) > 30.1 and retries == 0 and score < INF:
			continue
		var candidate := v.rotated(deg_to_rad(angle))
		if rejected.dot(candidate) > 0.98:
			continue
		var turn := 1.0 - candidate.dot(v)
		var penalty := turn * 30.0 + (1.0 - candidate.dot(direction)) * 0.8
		if penalty >= score:
			continue
		probes += 1
		var cost := _cost(z, bounds, core, mid, candidate, dist, body)
		if cost + penalty < score:
			score = cost + penalty
			choice = candidate
	plan_usec += Time.get_ticks_usec() - t0
	goal = dest
	if choice == Vector2.ZERO:
		end = Vector2.INF
		return false
	direction = choice
	start = pos
	var travel := direction * minf(LENGTH, d.length())
	end = pos + travel
	# Obwiednia przesuwanej bryły z zapasem na izolinię, barki i przejście w szyb.
	# Dwa uderzenia w skałę muszą dotyczyć dokładnie tego samego przekroju.
	center = mid + travel * 0.5
	half = body + travel.abs() * 0.5 + Vector2(0.5, 0.5)
	return true

func finished(pos: Vector2) -> bool:
	return not end.is_finite() or (end - pos).dot(direction) <= 1.2 or absf((pos - start).cross(direction)) > 6.0

## Chwyt po bokach, w stropie lub stopami. Samo sąsiedztwo strefy nie wystarcza.
func grip(z, pos: Vector2) -> bool:
	for ray in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2(-0.7,-0.7), Vector2(0.7,-0.7)]:
		for reach in [9.0, 13.0, 17.0]:
			var p: Vector2 = pos + Vector2(0, -5) + ray * reach
			if z.solid_at_px(p):
				last_grip = p
				return true
	return false

