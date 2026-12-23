extends SceneTree
## Stopy postaci 3D na nierównym gruncie (char3d.gd `terrain` / `_terrain_pose`): sonda gruntu jak z player.gd (`_foot_probe`), a model ma
## stać stopami na prawdziwym podłożu — zbocza i schody wykopane w strefach wydobycia (stopień 8 px), krawędź stopnia. Sprawdza:
##  1. płaski grunt: poza nóg i bioder taka sama jak bez sondy (nic się nie zmienia na zwykłej podłodze);
##  2. krawędź stopnia (środek ciała 3 px za krawędzią, w obie strony patrzenia): stopy na niższym stopniu, nie w powietrzu, biodra niżej;
##     krawędź tuż przed stopą: but płasko na stopniu, palce nie wchodzą w narożnik;
##  3. skos ok. 40°: każda stopa na gruncie pod sobą, stopa nachylona do skosu;
##     palce buta przy gruncie w obie strony skosu (stopa nie zostaje pozioma);
##  4. bieg po schodach: stopa nigdy w gruncie, zejście ciała 2D o stopień (8 px w jednej klatce) nie przestawia bioder skokiem;
##  5. bez sondy (lot): dopasowanie wygasa, stopy jak dawniej;
##  6. sprint w dół schodów wykopu (8 px co 8 px) i zsypu żwiru (4 px co 4 px) z fizyką ciała 2D jak w grze (bez przyciągania do podłoża:
##     zeskok z każdej krawędzi, grawitacja 900 px/s²): niższa stopa średnio blisko gruntu (dawniej 0,7–0,84 m nad nim — bieg w powietrzu),
##     stopa nie w gruncie, biodra najwyżej REACH_MAX od modelu (model z bronią schodzi na linię terenu, ręce nie sięgają nad głowę).
##  7. bieg i marsz tyłem w kucaniu po zwrocie w różnych chwilach kroku: stopa, którą sonda uznaje za stojącą, naprawdę jest nisko, na schodach
##     nie siedzi w stopniu (najwyżej pojedyncze klatki przy samej krawędzi), a na płaskim nie obraca się skokiem;
##  8. zejście biegiem i w kucaniu, przodem i tyłem, po stromych schodach i schodkach terenu 16 px (`_descent`): kostka nie sięga ponad staw
##     biodrowy, stopa nie przeskakuje w jednej klatce;
##  9. postój i kucanie, gdy środek ciała wisi za krawędzią progu (`_ledge`): model cofa się na próg, stopy na nim stoją, biodra i broń na zwykłej
##     wysokości;
## 10. skos 40° w kucaniu i pod górę: kolano nad ziemią, but przylega piętą i czubkiem; przeniesienie postaci (odrodzenie, drzwi) nie zostawia
##     stóp na dawnej wysokości.
## godot --headless --path prototype -s tools/test_foot_terrain.gd      → ma wypisać [FOOT-TERRAIN] PASS
const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const SETTLE := 60
const TOL := 0.04                            ## m: stopa nad / pod gruntem w spoczynku
var _c: Node2D
var _fail := 0
var _ground := Callable()                    ## dx px (świat, od stóp ciała) → px w górę
var _body_y := 0.0                           ## px: wysokość stóp ciała 2D (w górę)
var _x := 0.0                                ## px: położenie ciała na schodach (pole — lambda kopiuje zmienne lokalne)

func _initialize() -> void:
	# Prawdziwe kolizje jak w level.gd. Dwa pokłady, lita podłoga i stopień pod górną kładką.
	_slab(0, 512, 128, true)
	_slab(0, 528, 32, false)
	_slab(32, 528, 32, true)
	_slab(64, 520, 32, false)
	_c = Char3D.new()
	root.add_child(_c)
	if not _c.setup("male_scav", "m83"):
		print("[FOOT-TERRAIN] FAIL: brak modelu postaci")
		quit(1)

func check(label: String, ok: bool) -> void:
	if not ok:
		_fail += 1
	print("[FOOT-TERRAIN] %s  %s" % ["PASS" if ok else "FAIL", label])

## Sonda jak player.gd `_foot_probe`: grunt w zasięgu [−28, +16] px albo NAN. Teren `_ground` jest w układzie świata, ciało stoi w `_body_y`.
func _probe(dx: float) -> float:
	var g: float = _ground.call(dx) - _body_y
	return g if g >= -28.0 and g <= 16.0 else NAN

func _frame(anim: String, side: float, speed := 0.0, terrain := true) -> void:
	_c.terrain(-_body_y, Callable(self, "_probe") if terrain else Callable())     # y świata rośnie w dół: stopy ciała na −_body_y
	_c.update(DT, anim, side, Vector2(side, 0.0), speed)

func _settle(anim: String, side: float, speed := 0.0, terrain := true, n := SETTLE) -> void:
	for i in n:
		_frame(anim, side, speed, terrain)

## Stopa: [wysokość podeszwy nad gruntem pod nią (m), grunt pod stopą (m, względem stóp ciała)] — podeszwa = kostka − wysokość kostki w spoczynku.
func _foot(side: String) -> Array:
	var p: Vector3 = _c._gp(_c._b[side + "Foot"]).origin + Vector3.UP * float(_c.ground_m)   # model przesunięty do linii terenu
	var heel: float = _probe(_c._to_px(p + Vector3(Char3D.FOOT_HEEL, 0.0, 0.0)).x)
	var toe: float = _probe(_c._to_px(p + Vector3(Char3D.FOOT_TOE, 0.0, 0.0)).x)
	var g := 0.0
	if not is_nan(heel) or not is_nan(toe):
		g = maxf(heel if not is_nan(heel) else -INF, toe if not is_nan(toe) else -INF) / Char3D.WP_PER_M
	return [p.y - _c._ankle_y - g, g]

## Wysokość palców nad skosem względem ich wysokości na płaskim (m): 0 = podeszwa leży na zboczu.
func _toes_on_slope(label: String) -> void:
	var worst := 0.0
	for side in ["Left", "Right"]:
		var toe: int = _c._leg_toe[side]
		var foot: Vector3 = _c._gp(_c._b[side + "Foot"]).origin + Vector3.UP * float(_c.ground_m)
		var p: Vector3 = _c._gp(toe).origin + Vector3.UP * float(_c.ground_m)
		var rise: float = (float(_ground.call(_c._to_px(p).x)) - float(_ground.call(_c._to_px(foot).x))) / Char3D.WP_PER_M
		rise = clampf(rise, -(absf(p.x - foot.x)) * tan(deg_to_rad(Char3D.FOOT_TILT_MAX)), absf(p.x - foot.x) * tan(deg_to_rad(Char3D.FOOT_TILT_MAX)))
		var flat: float = _c._sk.get_bone_global_rest(toe).origin.y - _c._sk.get_bone_global_rest(_c._b[side + "Foot"]).origin.y
		var off := (p.y - foot.y) - flat - rise
		if absf(off) > absf(worst):
			worst = off
	check("skos 40°, %s: palce %+.3f m od linii podeszwy na zboczu" % [label, worst], absf(worst) < 0.02)

## Zwrot w miejscu biegu i dalej tyłem, w ośmiu chwilach kroku: na płaskim i po schodach w górę i w dół.
func _backward() -> void:
	for anim: String in ["run", "crouch_walk"]:
		var v := 95.0 if anim == "run" else 45.0
		var wrong := 0
		var stands := 0
		var turn := 0.0
		var deep := {"w dół": 0, "w górę": 0}
		for k in 8:
			for way: String in ["płasko", "w dół", "w górę"]:
				var step := 0.0 if way == "płasko" else (-8.0 if way == "w dół" else 8.0)
				_ground = func(dx: float) -> float: return step * floorf(maxf(dx + _x, 0.0) / 24.0)
				_x = -400.0
				_body_y = 0.0
				_c.back_run = false
				_settle(anim, 1.0, v, true, 40 + 3 * k)
				_c.back_run = true
				_settle(anim, -1.0, v, true, 30)
				_x = -20.0
				var was := {}
				for i in 60:
					_x += v * DT
					_body_y = maxf(_ground.call(-5.0), _ground.call(5.0))
					_frame(anim, -1.0, v)
					for s in ["Left", "Right"]:
						var f := _foot(s)
						if way != "płasko":
							deep[way] += int(float(f[0]) < -0.05)
							continue
						if bool((_c._ft[s] as Dictionary).get("c", false)):
							stands += 1
							wrong += int(float(f[0]) > 0.05)
						var q: Quaternion = _c._gp(_c._b[s + "Foot"]).basis.get_rotation_quaternion()
						if was.has(s):
							turn = maxf(turn, rad_to_deg(q.angle_to(was[s])))
						was[s] = q
		_c.back_run = false
		check("%s tyłem: stopa uznana za stojącą wisi w %.0f%% klatek" % [anim, 100.0 * wrong / maxi(stands, 1)], stands > 200 and wrong < 0.2 * stands)
		check("%s tyłem: stopa obraca się najwyżej o %.0f° na klatkę" % [anim, turn], turn < 15.0)
		for way: String in deep:
			var part: float = 100.0 * deep[way] / (8.0 * 60.0 * 2.0)
			check("%s tyłem po schodach %s: stopa głębiej niż 5 cm w stopniu przez %.1f%% klatek (≤ 1,5%%)" % [anim, way, part], part <= 1.5)

## Ciało 2D jak w grze (prostokąt 10 px, grawitacja 900 px/s²) schodzi w prawo po stopniach `h` co `w` px: najwyższe położenie kostki względem
## stawu biodrowego i największy przeskok stopy względem bioder w jednej klatce (m) — najwyżej `top` i `jump`.
func _descent(anim: String, back: bool, w: float, h: float, top: float, jump: float) -> void:
	var v := 95.0 if anim == "run" else 45.0
	var face := -1.0 if back else 1.0
	var above := -INF
	var leap := 0.0
	_ground = func(dx: float) -> float: return -h * ceilf(maxf(dx + _x, 0.0) / w)
	_c.back_run = back
	for k in 3:
		_x = -40.0 - 4.0 * k
		_body_y = 0.0
		var vy := 0.0
		var was := {}
		for i in 170:
			_x += v * DT if i > 10 else 0.0
			var sup := maxf(maxf(float(_ground.call(-5.0)), float(_ground.call(5.0))), float(_ground.call(0.0)))
			if _body_y > sup + 0.01:
				vy -= 900.0 * DT
				_body_y = maxf(_body_y + vy * DT, sup)
			else:
				_body_y = sup
			if _body_y <= sup:
				vy = 0.0
			_frame(anim, face, v if i > 10 else 0.0)
			if i < 40:
				continue
			for s in ["Left", "Right"]:
				var ankle: float = (_c._gp(_c._b[s + "Foot"]).origin as Vector3).y
				above = maxf(above, ankle - (_c._gp(_c._b[s + "UpLeg"]).origin as Vector3).y)
				var rel: float = ankle - (_c._gp(_c._b["Hips"]).origin as Vector3).y
				leap = maxf(leap, absf(rel - float(was.get(s, rel))))
				was[s] = rel
	_c.back_run = false
	var label := "%s %s po stopniach %.0f px co %.0f" % [anim, "tyłem" if back else "przodem", h, w]
	check("%s: kostka najwyżej %+.2f m od stawu biodrowego (≤ %+.2f)" % [label, above, top], above <= top)
	check("%s: stopa przesuwa się najwyżej o %.2f m na klatkę (≤ %.2f)" % [label, leap, jump], leap <= jump)

## Postój, gdy ciało 2D stoi rogiem na progu 16 px, a jego środek jest 3 px za krawędzią.
func _ledge() -> void:
	for anim: String in ["idle", "crouch"]:
		for side: float in [1.0, -1.0]:
			_body_y = 0.0
			_ground = func(_dx: float) -> float: return 0.0
			_settle(anim, side)
			var hips := _hips_y()
			var gun: float = _c.muzzle_px.y
			for drop: float in [16.0, 40.0]:
				_ground = func(dx: float) -> float: return 0.0 if dx * side < -3.0 else -drop
				_settle(anim, side)
				var off := 0.0
				for s in ["Left", "Right"]:
					off = maxf(off, absf((_c._gp(_c._b[s + "Foot"]).origin as Vector3).y + float(_c.ground_m) - float(_c._ankle_y)))
				var label := "%s, środek ciała za progiem %.0f px (%s)" % [anim, drop, "w prawo" if side > 0.0 else "w lewo"]
				check("%s: stopy na progu (%.3f m), model cofnięty o %.2f m" % [label, off, -float(_c.ground_x_m) * side],
					off < TOL and float(_c.ground_x_m) * side < -0.2)
				check("%s: biodra %+.3f m, wylot broni %+.1f px względem płaskiego" % [label, _hips_y() - hips, _c.muzzle_px.y - gun],
					absf(_hips_y() - hips) < 0.03 and absf(_c.muzzle_px.y - gun) < 1.0)

## Skos 40°: kolano w kucaniu, but od pięty po czubek, stopy po przeniesieniu.
func _slope_pose() -> void:
	for side: float in [1.0, -1.0]:
		for up: bool in [false, true]:
			for anim: String in ["idle", "crouch"]:
				var k := 0.84 if up else -0.84
				_ground = func(dx: float) -> float: return k * dx * side
				_body_y = 5.0 * 0.84
				_settle(anim, side)
				var knee := INF
				var gap := 0.0
				for s in ["Left", "Right"]:
					var kp: Vector3 = _c._gp(_c._b[s + "Leg"]).origin
					knee = minf(knee, kp.y + float(_c.ground_m) + (_body_y - float(_ground.call(_c._to_px(kp).x))) / Char3D.WP_PER_M)
					var fb: int = _c._b[s + "Foot"]
					var rest: Transform3D = _c._sk.get_bone_global_rest(fb)
					var rel: Transform3D = _c._gp(fb) * rest.affine_inverse()
					if anim == "crouch" and s == "Right":
						continue                                             # tylna noga w kucaniu stoi na palcach
					for d: float in [Char3D.FOOT_HEEL, Char3D.FOOT_TOE]:
						var p: Vector3 = rel * Vector3(rest.origin.x + d, rest.origin.y - float(_c._ankle_y), rest.origin.z)
						gap = maxf(gap, absf(p.y + float(_c.ground_m) + (_body_y - float(_ground.call(_c._to_px(p).x))) / Char3D.WP_PER_M))
				var label := "skos 40° %s, %s (%s)" % ["w górę" if up else "w dół", anim, "w prawo" if side > 0.0 else "w lewo"]
				check("%s: kolano %.2f m od ziemi (≥ −0,05)" % [label, knee], knee >= -0.05)
				check("%s: podeszwa najdalej %.3f m od skosu (≤ 0,03)" % [label, gap], gap <= 0.03)
	_ground = func(_dx: float) -> float: return _body_y
	_body_y = 0.0
	_settle("idle", 1.0)
	_body_y = 400.0
	_settle("idle", 1.0, 0.0, true, 2)
	var far := maxf(absf(float(_foot("Left")[0])), absf(float(_foot("Right")[0])))
	check("przeniesienie o 400 px: stopy od razu na nowym gruncie (%.3f m)" % far, far < TOL)

func _hips_y() -> float:
	return (_c._gp(_c._b["Hips"]).origin as Vector3).y + float(_c.ground_m)

func _slab(x: float, y: float, width: float, platform: bool) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = 16 if platform else 1
	body.position = Vector2(x + width / 2.0, y + 2.0)
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(width, 4)
	col.shape = rect
	col.one_way_collision = platform
	body.add_child(col)
	root.add_child(body)

## Syntetyczny _probe nie rozróżnia warstw. Tu sprawdzamy sondę gracza oraz wynik IK po zatrzymaniu.
func _check_platforms() -> void:
	var p: CharacterBody2D = load("res://scenes/player.tscn").instantiate()
	p.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(p)
	p.position = Vector2(16, 527.998)
	for dx in [-5.0, 0.0, 5.0]:
		check("pod kładką 16 px, dx %.0f: stopa na podłodze" % dx, absf(p._foot_probe(dx)) < 0.01)
	check("niższa kładka pozostaje podparciem", absf(p._foot_probe(32.0)) < 0.01)
	check("stopień 8 px pod kładką", absf(p._foot_probe(64.0) - 8.0) < 0.01)
	check("pod kładką nad jamą brak gruntu", is_nan(p._foot_probe(96.0)))
	# Zatrzymanie po biegu w obie strony. Mierzymy kości stóp względem podłogi, niezależnie od sondy.
	for face in [1.0, -1.0]:
		for i in 2 * SETTLE:
			_c.terrain(p.global_position.y, p._foot_probe)
			_c.update(DT, "run" if i < SETTLE else "idle", face, Vector2(face, 0), 95.0 if i < SETTLE else 0.0)
		for side in ["Left", "Right"]:
			var ankle: Vector3 = _c._gp(_c._b[side + "Foot"]).origin
			var sole := ankle.y + float(_c.ground_m) - float(_c._ankle_y)
			check("po biegu pod kładką (kierunek %d) %s %.3f m nad podłogą" % [face, side, sole], absf(sole) < TOL)
	p.position.y = 524.0
	check("niższa kładka 4 px pod stopami", absf(p._foot_probe(32.0) + 4.0) < 0.01)
	p.position.y = 512.0
	check("na górnej kładce", absf(p._foot_probe(0.0)) < 0.01)
	p.set_collision_mask_value(p.PLATFORM_LAYER_BIT, false)
	check("zeskok przez kładkę", absf(p._foot_probe(0.0) + 16.0) < 0.01)
	p.set_collision_mask_value(p.PLATFORM_LAYER_BIT, true)
	p.position = Vector2(112, 511.998)
	p.view_offset = Vector2(-64, 16)
	check("zdalny gracz na niższej kładce", absf(p._foot_probe(0.0)) < 0.01)
	p.free()

func _process(_d: float) -> bool:
	_c._set_on_screen(true)
	# 1. płasko: z sondą i bez — ta sama poza
	_body_y = 0.0
	_ground = func(_dx: float) -> float: return 0.0
	for anim in ["idle", "run", "crouch"]:
		var spd := 95.0 if anim == "run" else 0.0
		_settle(anim, 1.0, spd, false, SETTLE - 1)
		var ph: float = _c._phase
		var tm: float = _c._time
		_frame(anim, 1.0, spd, false)
		var ref := [_c._gp(_c._b["LeftFoot"]).origin, _c._gp(_c._b["RightFoot"]).origin, _hips_y()]
		_settle(anim, 1.0, spd, true, SETTLE - 1)
		_c._phase = ph
		_c._time = tm
		_frame(anim, 1.0, spd, true)
		var dev := maxf(maxf((_c._gp(_c._b["LeftFoot"]).origin as Vector3).distance_to(ref[0]), (_c._gp(_c._b["RightFoot"]).origin as Vector3).distance_to(ref[1])),
			absf(_hips_y() - float(ref[2])))
		check("płaski grunt (%s): sonda nie zmienia pozy (%.4f m)" % [anim, dev], dev < 0.002)
	# 2. krawędź stopnia 8 px: ciało (prostokąt 10 px) stoi rogiem na wyższym, środek 3 px za krawędzią
	for side in [1.0, -1.0]:
		_ground = func(dx: float) -> float: return 0.0 if dx * side < -3.0 else -8.0
		_settle("idle", side, 0.0, false)
		var air := maxf(float(_foot("Left")[0]), float(_foot("Right")[0]))
		var hips0 := _hips_y()
		_settle("idle", side)
		var l := _foot("Left")
		var r := _foot("Right")
		print("[FOOT-TERRAIN] INFO  krawędź (%s): bez sondy stopa %.2f m nad gruntem; z sondą L %+.3f m nad gruntem %+.2f, P %+.3f nad %+.2f, biodra %+.2f m" %
			["w prawo" if side > 0.0 else "w lewo", air, l[0], l[1], r[0], r[1], _hips_y() - hips0])
		check("krawędź stopnia (%s): bez sondy stopa wisiała (> 0,3 m)" % ("w prawo" if side > 0.0 else "w lewo"), air > 0.3)
		check("krawędź stopnia (%s): obie stopy na gruncie (±%.2f m)" % ["w prawo" if side > 0.0 else "w lewo", TOL],
			absf(float(l[0])) < TOL and absf(float(r[0])) < TOL)
		check("krawędź stopnia: biodra niżej (%.2f m)" % (_hips_y() - hips0), _hips_y() - hips0 < -0.25)
		# krawędź 3 px przed środkiem ciała: pięta na stopniu, czubek za nim — but zostaje płasko, a nie wchodzi w narożnik
		_ground = func(dx: float) -> float: return 0.0 if dx * side < 3.0 else -8.0
		_settle("idle", side)
		var sunk := 0.0
		for s in ["Left", "Right"]:
			var toe: int = _c._leg_toe[s]
			sunk = minf(sunk, (_c._gp(toe).origin as Vector3).y + float(_c.ground_m) - _c._sk.get_bone_global_rest(toe).origin.y)
		check("krawędź stopnia pod czubkiem buta (%s): palce %.3f m poniżej stopnia (≤ 0,02)" % ["w prawo" if side > 0.0 else "w lewo", -sunk], sunk > -0.02)
	# 3. skos ok. 40° w dół w stronę patrzenia
	for side in [1.0, -1.0]:
		_ground = func(dx: float) -> float: return -0.84 * dx * side
		_settle("idle", side)
		var l := _foot("Left")
		var r := _foot("Right")
		var tilt_ok: bool = float(_c._foot_tilt["Left"]) < -deg_to_rad(15.0) and float(_c._foot_tilt["Right"]) < -deg_to_rad(15.0)
		check("skos 40° (%s): stopy na gruncie (L %+.3f, P %+.3f m), czubki w dół (%.0f°, %.0f°)" %
			["w prawo" if side > 0.0 else "w lewo", l[0], r[0], rad_to_deg(_c._foot_tilt["Left"]), rad_to_deg(_c._foot_tilt["Right"])],
			absf(float(l[0])) < TOL and absf(float(r[0])) < TOL and tilt_ok)
		_toes_on_slope("twarzą w dół zbocza (%s)" % ("w prawo" if side > 0.0 else "w lewo"))
		_ground = func(dx: float) -> float: return 0.84 * dx * side
		_settle("idle", side)
		_toes_on_slope("twarzą w górę zbocza (%s)" % ("w prawo" if side > 0.0 else "w lewo"))
	# 4. bieg w dół po schodach: stopień 8 px co 12 px; ciało 2D jedzie po krawędziach i spada o stopień w jednej klatce
	_x = -6.0
	_body_y = 0.0
	_ground = func(dx: float) -> float: return -8.0 * floorf(maxf(dx + _x, 0.0) / 12.0)
	_settle("run", 1.0, 95.0)
	var worst_in := 0.0
	var worst_jump := 0.0
	var hip_prev := NAN
	for i in 90:
		_x += 95.0 * DT
		# prostokąt ciała ±5 px stoi na najwyższym punkcie pod sobą
		_body_y = maxf(-8.0 * floorf(maxf(_x - 5.0, 0.0) / 12.0), -8.0 * floorf(maxf(_x + 5.0, 0.0) / 12.0))
		_frame("run", 1.0, 95.0)
		for s in ["Left", "Right"]:
			worst_in = minf(worst_in, float(_foot(s)[0]))
		var hip_world := _hips_y() + _body_y / Char3D.WP_PER_M
		if not is_nan(hip_prev):
			worst_jump = maxf(worst_jump, absf(hip_world - hip_prev))
		hip_prev = hip_world
	check("bieg po schodach: stopa nie wchodzi w grunt (najgłębiej %.3f m)" % worst_in, worst_in > -0.05)
	# schody schodzą średnio 0,086 m na klatkę (8 px co 12 px przy 95 px/s); skok o cały stopień to 0,65 m w jednej klatce
	check("bieg po schodach: biodra bez skoku przy zejściu ciała o stopień (najwięcej %.3f m na klatkę)" % worst_jump, worst_jump < 0.2)
	# 6. sprint w dół schodów z fizyką ciała 2D jak w grze
	for st in [[8.0, 8.0, "schody wykopu 8/8 px"], [4.0, 4.0, "zsyp żwiru 4/4 px"]]:
		var sw: float = st[0]
		var sh: float = st[1]
		_ground = func(dx: float) -> float: return -sh * ceilf(maxf(dx + _x, 0.0) / sw)
		_x = -40.0
		_body_y = 0.0
		var vy := 0.0
		_settle("run", 1.0, 95.0, true, 30)
		var gaps := 0.0
		var n := 0
		var worst := 0.0
		var hips_off := 0.0
		for i in 110:
			_x += 95.0 * DT
			var sup := maxf(maxf(-sh * ceilf(maxf(_x - 5.0, 0.0) / sw), -sh * ceilf(maxf(_x + 5.0, 0.0) / sw)), -sh * ceilf(maxf(_x, 0.0) / sw))
			if _body_y > sup + 0.01:                              # zejście z krawędzi: ciało spada (CharacterBody2D bez przyciągania)
				vy -= 900.0 * DT
				_body_y += vy * DT
				if _body_y <= sup:
					_body_y = sup
					vy = 0.0
			else:
				_body_y = sup
				vy = 0.0
			_frame("run", 1.0, 95.0)
			if _x < 20.0:
				continue
			var lo := INF
			for s in ["Left", "Right"]:
				var f := _foot(s)
				lo = minf(lo, maxf(float(f[0]), 0.0))
				worst = minf(worst, float(f[0]))
			gaps += lo
			n += 1
			hips_off = maxf(hips_off, absf(float(_c.hip_terrain) - float(_c.ground_m)))
		var mean := gaps / maxi(n, 1)
		check("sprint w dół (%s): niższa stopa średnio %.2f m nad gruntem (≤ 0,4; płasko ok. 0,13)" % [st[2], mean], mean <= 0.4)
		check("sprint w dół (%s): stopa nie w gruncie (najgłębiej %.3f m)" % [st[2], worst], worst > -0.1)
		check("sprint w dół (%s): biodra najwyżej %.2f m od modelu (model na linii terenu, ręce przy broni)" % [st[2], hips_off], hips_off <= Char3D.REACH_MAX + 0.05)
		check("sprint w dół (%s): krok krótszy i szybszy na stromiźnie (stromizna %.2f)" % [st[2], _c.terrain_steep], float(_c.terrain_steep) > 0.5)
	_backward()
	# 8.–10. zejścia, próg, skos
	_descent("run", false, 8.0, 8.0, 0.0, 0.40)
	_descent("run", true, 12.0, 8.0, 0.0, 0.42)
	_descent("run", false, 32.0, 16.0, 0.0, 0.42)
	_descent("run", true, 32.0, 16.0, 0.0, 0.42)
	_descent("crouch_walk", true, 12.0, 8.0, 0.2, 0.32)
	_descent("crouch_walk", false, 12.0, 8.0, 0.1, 0.32)
	_descent("crouch_walk", false, 32.0, 16.0, 0.0, 0.45)
	_ledge()
	_slope_pose()
	# 5. lot: bez sondy dopasowanie wygasa
	_settle("fall", 1.0, 0.0, false, 30)
	check("w locie bez sondy: dopasowanie wyłączone (%.2f)" % _c._terrain_w, _c._terrain_w < 0.01 and absf(float(_c.hip_terrain)) < 0.001)
	_check_platforms()
	print("[FOOT-TERRAIN] %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	quit(1 if _fail > 0 else 0)
	return true
