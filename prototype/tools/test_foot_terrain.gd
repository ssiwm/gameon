extends SceneTree
const Layers := preload("res://scripts/layers.gd")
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
##     stóp na dawnej wysokości;
## 11. przejścia na stopniu i progu (`_edge_moves`): zatrzymanie, zwrot i kucnięcie za krawędzią progu nie zapadają bioder, tuż przed podstopniem
##     postać stoi na prostych nogach, wypchnięcie w górę (osypisko) nie zostawia modelu w ziemi, a skok, śmierć i chwyt na stopniu nie
##     przestawiają całego modelu w jednej klatce; kucanie przy krawędzi (`_crouch_edge`) nie przestawia stóp w kółko;
## 12. pod górę skosu 40° (`_uphill`): krok w tempie faktycznego przesuwania ciała (player.gd `uphill_factor`), stopy stają na zboczu zamiast
##     przebierać nad nim, w biegu przodem stopa w podporze go dotyka, a w marszu w kucki kolano nie
##     wchodzi w ziemię;
## 13. przejścia na skosie 40° (`_transitions`): po lądowaniu, zwrocie i zatrzymaniu w kucki nogi od razu niosą ciało (obie stopy nad ziemią
##     nie dłużej niż w zwykłym biegu), stopa nie przeskakuje, także po lądowaniu na płaskim; przy krawędzi stopnia przód buta nie stoi
##     w powietrzu; zatrzymanie na schodach w dół (`_stop_stairs`) bez podskoku stóp i trwałego przysiadu, w górę (`_stop_up`) na stopniu ciała.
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
		# bieg tyłem ma krótką podporę (17% kroku): z 960 próbek stopa stoi w ok. 160
		check("%s tyłem: stopa uznana za stojącą wisi w %.0f%% klatek" % [anim, 100.0 * wrong / maxi(stands, 1)], stands > 120 and wrong < 0.2 * stands)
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
				for i in 20:                                                 # trwa jeszcze krok dostawienia (`_foot_latch`): pomiar po postawieniu stopy
					if not _c._stepping_back("Left") and not _c._stepping_back("Right"):
						break
					_frame(anim, side)
				var knee := INF
				var gap := 0.0
				for s in ["Left", "Right"]:
					var kp: Vector3 = _c._gp(_c._b[s + "Leg"]).origin
					knee = minf(knee, kp.y + float(_c.ground_m) + (_body_y - float(_ground.call(_c._to_px(kp).x))) / Char3D.WP_PER_M)
					var fb: int = _c._b[s + "Foot"]
					var rest: Transform3D = _c._sk.get_bone_global_rest(fb)
					var rel: Transform3D = _c._gp(fb) * rest.affine_inverse()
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

## Najniższe biodra (m) w `n` klatkach pozy `anim` względem wyższej / niższej z wartości na początku i na końcu — ile model zapada się po drodze.
func _sag(anim: String, side: float, n: int) -> float:
	var from := _hips_y()
	var low := from
	for i in n:
		_frame(anim, side)
		low = minf(low, _hips_y())
	_settle(anim, side)
	return minf(from, _hips_y()) - low

func _edge_moves() -> void:
	# próg 16 px (kafel terenu): ciało stoi rogiem na półce, środek `past` px za krawędzią
	var flat := {}                                              # to samo zatrzymanie na płaskim: ciało i tak ugina się przy hamowaniu
	for i in 6:
		var past: float = [1.0, 3.0, 4.5][i % 3]
		var stop := 0.0
		_ground = (func(_dx: float) -> float: return 0.0) if i < 3 else (func(dx: float) -> float: return 0.0 if dx + _x <= 0.0 else -16.0)
		_body_y = 0.0
		_x = -40.0
		_settle("run", 1.0, 95.0, true, 30)
		while _x < past:
			_x = minf(_x + 95.0 * DT, past)
			_frame("run", 1.0, 95.0)
		stop = _sag("idle", 1.0, 40)
		if i < 3:
			flat[past] = stop
			continue
		var turn := maxf(_sag("idle", -1.0, 40), _sag("idle", 1.0, 40))
		var duck := maxf(_sag("crouch", 1.0, 40), _sag("crouch", -1.0, 40))
		check("środek ciała %.1f px za progiem: biodra zapadają się po zatrzymaniu o %.2f m (płasko %.2f), przy zwrocie %.2f m, w kucaniu %.2f m (≤ 0,06 ponad płaskie)" % [past, stop, flat[past], turn, duck],
			maxf(stop - float(flat[past]), maxf(turn, duck)) <= 0.06)
	# stopień 8 px: zwrot w miejscu, postój przodem do podstopnia
	_ground = func(dx: float) -> float: return 0.0 if dx + _x <= 0.0 else -8.0
	for past: float in [0.5, 1.5, 2.5]:
		_body_y = 0.0
		_x = past
		_settle("idle", -1.0)
		var leg := INF
		for s in ["Left", "Right"]:
			leg = minf(leg, (_c._gp(_c._b[s + "UpLeg"]).origin as Vector3).y - (_c._gp(_c._b[s + "Foot"]).origin as Vector3).y)
		var turn := maxf(_sag("idle", 1.0, 40), _sag("idle", -1.0, 40))
		var gap := 0.0
		for pose: Array in [["idle", 1.0], ["idle", -1.0], ["crouch", 1.0], ["crouch", -1.0]]:
			_settle(pose[0], pose[1])
			for s in ["Left", "Right"]:
				gap = maxf(gap, absf(_sole(s)))
		check("środek ciała %.1f px za podstopniem 8 px: stopy stojąc i kucając %.3f m od gruntu (≤ %.2f)" % [past, gap, TOL], gap <= TOL)
		check("środek ciała %.1f px za podstopniem 8 px: biodro %.2f m nad kostką (≥ 0,80), zwrot zapada biodra o %.2f m (≤ 0,05)" % [past, leg, turn],
			leg >= 0.80 and turn <= 0.05)
	# wypchnięcie w górę: głowa nad nowym gruntem
	_ground = func(_dx: float) -> float: return _body_y
	for push: float in [4.0, 8.0, 16.0, 24.0]:
		_body_y = 0.0
		_settle("idle", 1.0)
		var stand := _head_y()
		_body_y = push
		var low := INF
		var sunk := INF
		for i in 20:
			_frame("idle", 1.0)
			low = minf(low, _head_y())
			sunk = minf(sunk, minf(_sole("Left"), _sole("Right")))
		check("wypchnięcie o %.0f px: głowa najniżej %.2f m nad gruntem (stojąc %.2f), podeszwa %+.2f m" % [push, low, stand, sunk], low > stand - 0.05 and sunk > -TOL)
	# osypisko podnosi ciało po trochu: tyle, ile prawdziwy żwir w strefie wydobycia (do 3,5 px na klatkę, seriami)
	var held := _ground
	for pose: String in ["idle", "crouch"]:
		_body_y = 0.0
		_settle(pose, 1.0)
		var tall := _head_y()
		var least := INF
		var deep := INF
		for i in 40:
			if i < 30 and i % 5 < 2:
				_body_y += 3.3
			_frame(pose, 1.0)
			least = minf(least, _head_y())
			deep = minf(deep, minf(_sole("Left"), _sole("Right")))
		check("%s, osypisko 12 × 3,3 px: głowa najniżej %.2f m nad gruntem (przedtem %.2f), podeszwa %+.2f m" % [pose, least, tall, deep], least > tall - 0.05 and deep > -TOL)
		# to samo na zboczu: podniesienie nie liczy się stopom drugi raz
		_ground = func(dx: float) -> float: return _body_y + 0.84 * dx
		_settle(pose, 1.0)
		var over := 0.0
		for i in 40:
			if i < 30 and i % 5 < 2:
				_body_y += 3.3
			_frame(pose, 1.0)
			over = maxf(over, maxf(_sole_gap("Left"), _sole_gap("Right")))
		_ground = held
		check("%s, osypisko na skosie 40°: podeszwa najwyżej %.2f m nad zboczem (≤ 0,05)" % [pose, over], over <= 0.05)
	# ciało odrywa się od stopnia: model wraca do jego wysokości płynnie
	for what: String in ["skok", "śmierć", "chwyt"]:
		var leap := 0.0
		_ground = func(dx: float) -> float: return 0.0 if dx + _x <= 0.0 else -8.0
		_x = 3.0
		_body_y = 0.0
		_settle("idle", 1.0)
		_c.grabbed = what == "chwyt"
		var was := float(_c.ground_m)
		for i in 20:
			_frame({"skok": "jump", "śmierć": "down", "chwyt": "idle"}[what], 1.0, 0.0, what == "chwyt")
			leap = maxf(leap, absf(float(_c.ground_m) - was))
			was = float(_c.ground_m)
		_c.grabbed = false
		check("%s na stopniu 8 px: model przesuwa się najwyżej o %.2f m na klatkę i wraca do ciała (%.2f m)" % [what, leap, was], leap <= 0.12 and absf(was) < 0.01)
		_settle("idle", 1.0, 0.0, true, 2 * SETTLE)

## Kucanie przy krawędzi progu: kołysanie ciała przesuwa stopę przez krawędź, ale stopa nie może być w kółko przestawiana.
func _crouch_edge() -> void:
	var most := 0.0
	var where := ""
	for h: float in [8.0, 16.0]:
		for side: float in [1.0, -1.0]:
			for k in 11:
				var past := -5.0 + float(k)
				_ground = func(dx: float) -> float: return 0.0 if dx + past <= 0.0 else -h
				_body_y = 0.0 if past < 5.0 else -h
				_settle("crouch", side, 0.0, true, 2 * SETTLE)
				var way := {"Left": 0.0, "Right": 0.0}
				var was := {}
				for i in 180:
					_frame("crouch", side)
					for s in way:
						var x := (_c._gp(_c._b[s + "Foot"]).origin as Vector3).x * side + float(_c.ground_x_m)
						way[s] += absf(x - float(was.get(s, x)))
						was[s] = x
				if maxf(way["Left"], way["Right"]) > most:
					most = maxf(way["Left"], way["Right"])
					where = "próg %.0f px, %.0f px za krawędzią" % [h, past]
	check("kucanie przy krawędzi: stopa przesuwa się przez 3 s najwyżej o %.2f m (≤ 0,15; %s)" % [most, where], most <= 0.15)
	_body_y = 0.0

## Najniższy punkt obróconej podeszwy (pięta, czubek) nad gruntem pod nim (m).
func _sole_gap(side: String) -> float:
	var fb: int = _c._b[side + "Foot"]
	var rest: Transform3D = _c._sk.get_bone_global_rest(fb)
	var rel: Transform3D = _c._gp(fb) * rest.affine_inverse()
	var low := INF
	for d: float in [Char3D.FOOT_HEEL, Char3D.FOOT_TOE]:
		var p: Vector3 = rel * Vector3(rest.origin.x + d, rest.origin.y - float(_c._ankle_y), rest.origin.z)
		low = minf(low, p.y + float(_c.ground_m) + (_body_y - float(_ground.call(_c._to_px(p).x))) / Char3D.WP_PER_M)
	return low

## Podeszwa nad gruntem, który naprawdę jest pod butem (m) — z uwzględnieniem cofnięcia modelu na półkę (`ground_x_m`).
func _sole(side: String) -> float:
	var p: Vector3 = _c._gp(_c._b[side + "Foot"]).origin
	var g := -INF
	for d: float in [Char3D.FOOT_HEEL, Char3D.FOOT_TOE]:
		g = maxf(g, float(_ground.call(_c._to_px(p + Vector3(d, 0.0, 0.0)).x + float(_c.ground_x_m) * Char3D.WP_PER_M)))
	return p.y + float(_c.ground_m) - float(_c._ankle_y) - (g - _body_y) / Char3D.WP_PER_M

func _head_y() -> float:
	return (_c._gp(_c._b["Head"]).origin as Vector3).y + float(_c.ground_m)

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
	p.set_collision_mask_value(Layers.PLATFORM_BIT, false)
	check("zeskok przez kładkę", absf(p._foot_probe(0.0) + 16.0) < 0.01)
	p.set_collision_mask_value(Layers.PLATFORM_BIT, true)
	p.position = Vector2(112, 511.998)
	p.view_offset = Vector2(-64, 16)
	check("zdalny gracz na niższej kładce", absf(p._foot_probe(0.0)) < 0.01)
	p.free()

## Ciało 2D pod górę skosu 40° jedzie wolniej, niż mówi `velocity.x` (`move_and_slide` rzutuje ruch na skos).
func _uphill() -> void:
	var player: GDScript = load("res://scripts/player.gd")
	var n := Vector2(-0.84, -1.0).normalized()
	var k: float = player.uphill_factor(95.0, n)
	check("skos 40°: pod górę zostaje %.2f prędkości, w dół %.2f, na płaskim %.2f" % [k, player.uphill_factor(-95.0, n), player.uphill_factor(95.0, Vector2.UP)],
		absf(k - 0.586) < 0.01 and player.uphill_factor(-95.0, n) == 1.0 and player.uphill_factor(95.0, Vector2.UP) == 1.0)
	_ground = func(dx: float) -> float: return 0.84 * (dx + _x)
	for st in [["run", 95.0, 0.5], ["crouch_walk", 45.0, 0.25]]:
		_x = 0.0
		_c.back_run = true
		_c.uphill_k = k
		var hang := 0
		var deep := INF
		for i in 180:
			_x += float(st[1]) * k * DT
			_body_y = 0.84 * (_x + 5.0)                             # prostokąt ciała opiera się o zbocze przednim narożnikiem
			_frame(st[0], -1.0, st[1])
			if i < 60:
				continue
			deep = minf(deep, minf(_sole("Left"), _sole("Right")))
			if minf(_sole("Left"), _sole("Right")) > 0.05:
				hang += 1
		check("%s tyłem pod górę 40°: obie stopy nad ziemią przez %d%% czasu (≤ %d%%)" % [st[0], roundi(hang / 1.2), roundi(float(st[2]) * 100.0)], hang <= float(st[2]) * 120.0)
		check("%s tyłem pod górę 40°: podeszwa najgłębiej %.3f m w zboczu (≥ −0,06)" % [st[0], deep], deep >= -0.06)
	# przodem biegiem: stopa w podporze dotyka zbocza
	_x = 0.0
	_c.back_run = false
	var high := 0.0
	var steps := 0
	for i in 240:
		_x += 95.0 * k * DT
		_body_y = 0.84 * (_x + 5.0)
		_frame("run", 1.0, 95.0)
		for s in ["Left", "Right"]:
			if i >= 60 and bool((_c._ft[s] as Dictionary).get("c", false)):
				high += _sole_gap(s)
				steps += 1
	high /= maxi(steps, 1)
	check("bieg przodem pod górę 40°: stopa w podporze średnio %.3f m nad zboczem (≤ 0,02; %d klatek)" % [high, steps], steps > 20 and absf(high) <= 0.02)
	# przodem w kucki: kolano nogi wykrocznej przechodzi nad zboczem
	_x = 0.0
	_c.back_run = false
	var knee := INF
	for i in 240:
		_x += 45.0 * k * DT
		_body_y = 0.84 * (_x + 5.0)
		_frame("crouch_walk", 1.0, 45.0)
		for s in ["Left", "Right"]:
			var kn: Vector3 = _c._gp(_c._b[s + "Leg"]).origin
			if i >= 90:
				knee = minf(knee, kn.y + float(_c.ground_m) - (float(_ground.call(_c._to_px(kn).x)) - _body_y) / Char3D.WP_PER_M)
	check("marsz w kucki pod górę 40°: środek kolana najniżej %.2f m nad zboczem (≥ 0,05)" % knee, knee >= 0.05)
	_c.uphill_k = 1.0
	_x = 0.0
	_body_y = 0.0

## Jazda ciała 2D po skosie 40° (rosnącym w prawo) z rozbiegiem i hamowaniem jak w player.gd. `ev`: [chwila (s), ruch −1/0/1, skok]; `meas`: okno
## pomiaru (s) od ostatniego zdarzenia, a po skoku od lądowania. Zwraca [najdłuższy ciąg klatek z obiema stopami ponad 5 cm nad zboczem,
## największy przeskok stopy względem bioder w klatce (m), najgłębsze wejście podeszwy w zbocze (m), wysokość niższej stopy nad zboczem w pierwszej
## klatce po skoku (m), największe przesunięcie stopy względem bioder w klatce na ziemi razem z pierwszą po skoku (m, w obu osiach), najniżej kolano nad
## zboczem (m)].
## `grade`: nachylenie (0 = płasko).
func _ride(phase: float, face: float, low: bool, ev: Array, meas: float, grade := 0.84) -> Array:
	var player: GDScript = load("res://scripts/player.gd")
	var n := Vector2(-grade, -1.0).normalized()
	_ground = func(dx: float) -> float: return grade * (dx + _x)
	_x = 0.0
	_body_y = grade * 5.0
	_c.back_run = false
	_c.uphill_k = 1.0
	_settle("crouch" if low else "idle", face)
	_c._phase = phase * TAU
	var vx := 0.0
	var vy := 0.0
	var air := false
	var jumps := false
	var t := 0.0
	var from: float = ev[-1][0]
	var out := [0, 0.0, INF, 0.0, 0.0, INF]
	var hang := 0
	var was := {}
	var at_hip := {}
	while air or t < from + meas:
		var move := 0.0
		for e: Array in ev:
			if t >= float(e[0]) - 0.001:
				move = e[1]
				if bool(e[2]) and not jumps:
					jumps = true
					air = true
					vy = 275.0
		var touch := false
		var want := move * (45.0 if low else 95.0)
		var rate := 650.0 if air else (1500.0 if want == 0.0 else (2400.0 if want * vx < 0.0 else 1100.0))
		vx = move_toward(vx, want, rate * DT)
		var k: float = 1.0 if air else player.uphill_factor(vx, n)
		_x += vx * k * DT
		var sup := grade * (_x + 5.0)
		if air:
			vy -= 900.0 * (1.35 if vy < 0.0 else 1.0) * DT
			_body_y += vy * DT
			if _body_y <= sup:
				air = false
				_c.land_t = 0.0
				_c.land_str = clampf(-vy / 420.0, 0.35, 1.0)
				from = t
				touch = true
		if not air:
			_body_y = sup
		var anim := ("jump" if vy > 0.0 else "fall") if air else (("crouch_walk" if low else "run") if absf(vx) > 10.0 else ("crouch" if low else "idle"))
		_c.air_vy = -vy if air else 0.0
		_c.back_run = not air and absf(vx) > 10.0 and vx * face < 0.0
		_c.uphill_k = k
		_frame(anim, face, absf(vx), not air)
		var hip: Vector3 = _c._gp(_c._b["Hips"]).origin
		for s in ["Left", "Right"]:
			var foot: Vector3 = _c._gp(_c._b[s + "Foot"]).origin - hip
			var rel := foot.y
			if t >= from and not air:
				out[4] = maxf(out[4], foot.distance_to(at_hip.get(s, foot)))
			at_hip[s] = foot
			if t > from + 0.001 and not air:
				out[1] = maxf(out[1], absf(rel - float(was.get(s, rel))))
				out[2] = minf(out[2], _sole_gap(s))
				var kn: Vector3 = _c._gp(_c._b[s + "Leg"]).origin
				out[5] = minf(out[5], kn.y + float(_c.ground_m) + (_body_y - float(_ground.call(_c._to_px(kn).x))) / Char3D.WP_PER_M)
			was[s] = rel
		if touch:
			out[3] = minf(_sole_gap("Left"), _sole_gap("Right"))
		hang = hang + 1 if t >= from and not air and minf(_sole_gap("Left"), _sole_gap("Right")) > 0.05 else 0
		out[0] = maxi(out[0], hang)
		t += DT
	_c.back_run = false
	_c.uphill_k = 1.0
	return out

## Lądowanie, zwrot i zatrzymanie w kucki na skosie 40° w ośmiu chwilach kroku; postój tuż przed krawędzią stopnia.
func _transitions() -> void:
	var clips: bool = _c.clips_on
	_c.clips_on = true
	for dir: float in [1.0, -1.0]:
		var way := "pod górę" if dir > 0.0 else "w dół"
		for back: bool in [false, true]:
			var face := -dir if back else dir
			var how := "tyłem" if back else "przodem"
			var land := [0, 0.0, INF, 0.0]
			var turn := [0, 0.0, INF, 0.0]
			var stop := [0, 0.0, INF, 0.0]
			var knee := INF
			for k in 8:
				var ph := k / 8.0
				var at := 0.6 + 0.02 * k
				var tap := 0.12 + 0.04 * k
				for q: Array in [[land, _ride(ph, face, false, [[0.0, dir, false], [at, dir, true]], 0.35)],
						[turn, _ride(ph, face, false, [[0.0, dir, false], [at, -dir, false]], 0.4)],
						[stop, _ride(ph, face, true, [[0.0, dir, false], [tap, 0.0, false]], 0.5)]]:
					q[0][0] = maxi(q[0][0], q[1][0])
					q[0][1] = maxf(q[0][1], q[1][1])
					q[0][2] = minf(q[0][2], q[1][2])
					q[0][3] = maxf(q[0][3], q[1][3])
					if q[0] == stop:
						knee = minf(knee, float(q[1][5]))
			check("skos 40° %s %s, zatrzymanie w kucki: środek kolana najniżej %+.2f m nad zboczem (≥ −0,05)" % [way, how, knee], knee >= -0.05)
			check("skos 40° %s %s, lądowanie: w pierwszej klatce niższa stopa %.2f m nad zboczem (≤ 0,15)" % [way, how, land[3]], float(land[3]) <= 0.15)
			# [co, wynik, najdłuższy ciąg klatek nad ziemią, przeskok stopy (m), głębokość (m)]; w dół ciało 2D samo podskakuje, stąd dłuższy lot
			for q: Array in [["lądowanie", land, 7 if dir > 0.0 else 13, 0.35, -0.15], ["zwrot", turn, 11, 0.5, -0.13], ["zatrzymanie w kucki", stop, 4, 0.25, -0.08]]:
				var r: Array = q[1]
				check("skos 40° %s %s, %s: obie stopy nad ziemią najwyżej %d klatek z rzędu (≤ %d), stopa przeskakuje o %.2f m (≤ %.2f), podeszwa najgłębiej %.2f m (≥ %.2f)" %
					[way, how, q[0], r[0], q[2], r[1], q[3], r[2], q[4]], int(r[0]) <= int(q[2]) and float(r[1]) <= float(q[3]) and float(r[2]) >= float(q[4]))
	# płasko: bieg i marsz w kucki tyłem i przodem — po lądowaniu noga nie przeskakuje do pełnego wykroku, zanim krok wróci
	for low: bool in [false, true]:
		for back: bool in [false, true]:
			var far := 0.0
			for k in 8:
				far = maxf(far, float(_ride(k / 8.0, -1.0 if back else 1.0, low, [[0.0, 1.0, false], [0.6 + 0.02 * k, 1.0, true]], 0.35, 0.0)[4]))
			check("płasko %s %s, lądowanie: stopa przesuwa się względem bioder najwyżej o %.2f m na klatkę (≤ 0,40)" % ["w kucki" if low else "biegiem", "tyłem" if back else "przodem", far], far <= 0.40)
	_c.clips_on = clips
	_x = 0.0
	for anim: String in ["idle", "crouch"]:
		for side: float in [1.0, -1.0]:
			_ground = func(dx: float) -> float: return 0.0 if (dx - 0.5 * side) * side <= 0.0 else -16.0     # środek ciała 0,5 px przed krawędzią
			_body_y = 0.0
			_settle(anim, side, 0.0, true, 2 * SETTLE)
			var off := maxf(absf(_sole("Left")), absf(_sole("Right")))
			check("%s 0,5 px przed krawędzią stopnia 16 px (%s): model cofnięty o %.2f m (≥ 0,08), stopy na stopniu (%.3f m)" %
				[anim, "w prawo" if side > 0.0 else "w lewo", -float(_c.ground_x_m) * side, off], float(_c.ground_x_m) * side <= -0.08 and off < TOL)
	_body_y = 0.0

## Krótkie zbiegnięcie po stopniach 8 px co 12 px i zatrzymanie w różnych chwilach: stopy nie podskakują, a postać nie przysiada na nich.
func _stop_stairs() -> void:
	var player: GDScript = load("res://scripts/player.gd")
	var clips: bool = _c.clips_on
	_c.clips_on = true
	_ground = func(dx: float) -> float: return -8.0 * ceilf(maxf(dx + _x, 0.0) / 12.0)
	# [opis, zwrot w biegu, zwrot od puszczenia klawisza, kucanie, hamowanie px/s² (na lodzie prędkość przechodzi przez 8–10 px/s),
	#  dopuszczalny podskok stopy na klatkę, przysiad i wejście w górę (m)] — obrót i kucanie przestawiają stopy z natury mocniej
	for q in [["przodem", 1.0, 1.0, false, 1500.0, 0.11, 0.55, 0.25], ["tyłem", -1.0, -1.0, false, 1500.0, 0.11, 0.55, 0.25],
			["z obrotem za siebie", 1.0, -1.0, false, 1500.0, 0.25, 0.65, 0.25],
			["w kucki tyłem", -1.0, -1.0, true, 1500.0, 0.14, 0.55, 0.30], ["w kucki tyłem na lodzie", -1.0, -1.0, true, 90.0, 0.14, 0.55, 0.30]]:
		var duck: bool = q[3]
		var top := 45.0 if duck else 95.0
		var walk := 8.0 if duck else 10.0
		var hop := 0.0
		var squat := 0.0
		var tall := INF
		var into := -INF
		var climb := 0.0
		for k in 48:
			_x = -6.0 + 0.25 * k
			_body_y = maxf(float(_ground.call(-5.0)), float(_ground.call(5.0)))
			_c.back_run = false
			var face: float = q[1]
			_settle("crouch" if duck else "idle", face)
			var vx := 0.0
			var vy := 0.0
			var tap := 0.12 + 0.02 * (k % 6)
			var was := {}
			var hips: Array[float] = []
			var level := INF                                          # najniższy grunt modelu od zatrzymania (m, świat)
			for i in (100 if float(q[4]) < 100.0 else 75):
				var t := i * DT
				face = q[1] if t < tap else q[2]
				vx = move_toward(vx, top if t < tap else 0.0, (650.0 if vy < 0.0 and float(q[4]) > 100.0 else (1100.0 if t < tap else float(q[4]))) * DT)      # jak w player.gd: lot, bieg, hamowanie
				_x += vx * DT
				var sup := maxf(float(_ground.call(-5.0)), float(_ground.call(5.0)))
				if _body_y > sup + 0.01:
					vy -= 900.0 * DT
					_body_y = maxf(_body_y + vy * DT, sup)
				if _body_y <= sup + 0.01:
					_body_y = sup
					vy = 0.0
				_c.back_run = player.steps_back(vx, face, duck)
				_frame(("crouch_walk" if duck else "run") if absf(vx) > walk else ("crouch" if duck else "idle"), face, absf(vx))
				var low := INF
				for s in ["Left", "Right"]:
					var y: float = (_c._gp(_c._b[s + "Foot"]).origin as Vector3).y + float(_c.ground_m) + _body_y / Char3D.WP_PER_M
					if absf(vx) <= walk and t > tap:
						hop = maxf(hop, y - float(was.get(s, y)))
					was[s] = y
					low = minf(low, y)
				if absf(vx) <= walk and t > tap and vy == 0.0:
					level = minf(level, float(_c.ground_m) + _body_y / Char3D.WP_PER_M)
					climb = maxf(climb, float(_c.ground_m) + _body_y / Char3D.WP_PER_M - level)
					hips.append(_hips_y() + _body_y / Char3D.WP_PER_M - low)
			squat = maxf(squat, hips[-1] - float(hips.min()))
			tall = minf(tall, hips[-1])
			for s in ["Left", "Right"]:                              # postój: cały but przed ścianą stopnia
				var p: Vector3 = _c._gp(_c._b[s + "Foot"]).origin
				for d: float in [Char3D.FOOT_HEEL - 0.07, Char3D.FOOT_TOE]:
					var x: float = _c._to_px(p + Vector3(d, 0.0, 0.0)).x + float(_c.ground_x_m) * Char3D.WP_PER_M
					into = maxf(into, float(_ground.call(x)) / Char3D.WP_PER_M - (p.y - float(_c._ankle_y) + float(_c.ground_m) + _body_y / Char3D.WP_PER_M))
		check("stop na schodach %s: stopa podskakuje najwyżej o %.2f m na klatkę (≤ %.2f), biodra przysiadają o %.2f m (≤ %.2f) i wracają na %.2f m nad stopą (≥ %.2f)" %
			[q[0], hop, q[5], squat, q[6], tall, 0.30 if duck else 0.85], hop <= float(q[5]) and squat <= float(q[6]) and tall >= (0.30 if duck else 0.85))
		check("stop na schodach %s: model nie wchodzi z powrotem na wyższy stopień (podnosi się o %.2f m, ≤ %.2f)" % [q[0], climb, q[7]], climb <= float(q[7]))
		check("stop na schodach %s: but nie zachodzi w ścianę stopnia (grunt pod nim najwyżej %+.2f m nad podeszwą, ≤ 0,10)" % [q[0], into], into <= 0.10)
	_c.back_run = false
	_c.clips_on = clips
	_x = 0.0
	_body_y = 0.0

## Marsz w kucki po stopniach 8 px przodem i tyłem: kolano mija narożnik, a nie przez niego przechodzi. Marsz tyłem pod górę 40°: but
## z uniesioną piętą stoi palcami na zboczu, a nie w nim.
func _knees_and_toes() -> void:
	var clips: bool = _c.clips_on
	_c.clips_on = true
	_ground = func(dx: float) -> float: return -8.0 * ceilf(maxf(dx + _x, 0.0) / 12.0)
	for back: bool in [true, false]:
		var near := INF
		for k in 8:
			_x = -12.0 - k * 1.5
			_body_y = 0.0
			_c.back_run = false
			var face := -1.0 if back else 1.0
			_settle("crouch", face)
			_c.back_run = back
			var vy := 0.0
			for i in 120:
				_x += 45.0 * DT
				var sup := maxf(float(_ground.call(-5.0)), float(_ground.call(5.0)))
				if _body_y > sup + 0.01:
					vy -= 900.0 * DT
					_body_y = maxf(_body_y + vy * DT, sup)
				if _body_y <= sup + 0.01:
					_body_y = sup
					vy = 0.0
				_frame("crouch_walk", face, 45.0)
				for s in ["Left", "Right"]:
					var kn: Vector3 = _c._gp(_c._b[s + "Leg"]).origin
					var at := Vector2(_x + _c._to_px(kn).x, (kn.y + float(_c.ground_m)) * Char3D.WP_PER_M + _body_y)
					var step := ceilf(maxf(at.x, 0.0) / 12.0)
					for n in [step - 1.0, step]:                        # narożnik stopnia n: x = 12 n, wysokość −8 n
						if at.x < -1.0 or n < 0.0 or at.y > -8.0 * n + 2.0:
							continue
						var corner := Vector2(12.0 * n, -8.0 * n)           # nad stopniem liczy się wysokość, obok ściany odległość od narożnika
						near = minf(near, (at.distance_to(corner) if at.x > corner.x else at.y - corner.y) / Char3D.WP_PER_M)
		check("w kucki %s po stopniach 8 px: środek kolana najbliżej %.2f m od stopnia (≥ 0,01)" % ["tyłem" if back else "przodem", near], near >= 0.01)
	_ground = func(dx: float) -> float: return 0.84 * (dx + _x)
	var player: GDScript = load("res://scripts/player.gd")
	var up: float = player.uphill_factor(45.0, Vector2(-0.84, -1.0).normalized())
	_x = 0.0
	_c.back_run = true
	_c.uphill_k = up
	var deep := INF
	for i in 200:
		_x += 45.0 * up * DT
		_body_y = 0.84 * (_x + 5.0)
		_frame("crouch_walk", -1.0, 45.0)
		if i >= 60:
			for s in ["Left", "Right"]:
				var toe: Vector3 = _c._gp(_c._leg_toe[s]).origin
				deep = minf(deep, (toe.y + float(_c.ground_m) - (float(_ground.call(_c._to_px(toe).x)) - _body_y) / Char3D.WP_PER_M) * cos(atan(0.84)))
	check("w kucki tyłem pod górę 40°: staw palców najniżej %.3f m nad zboczem (≥ 0,025)" % deep, deep >= 0.025)
	_c.back_run = false
	_c.uphill_k = 1.0
	_c.clips_on = clips
	_x = 0.0
	_body_y = 0.0

## Zatrzymanie tuż przed podstopniem po wejściu na schody: model kończy krok na górnym stopniu, na którym stoi ciało, bez cofania na dolny.
## Krótka przerwa w kroku (zwrot) i zatrzymanie nie przestawiają modelu skokiem. Potem otarcie o krawędź w locie i lądowanie przy 144 kl./s.
func _stop_up() -> void:
	var clips: bool = _c.clips_on
	_c.clips_on = true
	_c.back_run = false
	_ground = func(dx: float) -> float: return 8.0 * ceilf((dx + _x) / 12.0)
	for low: bool in [false, true]:
		var depth := 0.0
		var hop := 0.0
		for turn in 3:                                              # 1: krótka przerwa w kroku, 2: obrót za siebie w ostatnich klatkach
			for k in 12:
				_c.back_run = false
				_x = -60.0
				_body_y = float(_ground.call(5.0))
				_settle("crouch" if low else "idle", 1.0)
				var v := 45.0 if low else 95.0
				var to := -0.2 - (k % 6) * 0.3                              # px przed krawędzią stopnia
				var steps := int((to + 60.0) / (v * DT))
				_x = to - steps * v * DT
				var was := NAN
				var body := NAN
				for i in steps + 50:
					var go := i < steps
					_x += v * DT if go else 0.0
					_body_y = float(_ground.call(5.0))
					var idle := not go or (turn == 1 and i == steps - 6)
					var face := -1.0 if turn == 2 and i >= steps - 3 else 1.0
					_c.back_run = face < 0.0 and not idle
					_frame(("crouch" if low else "idle") if idle else ("crouch_walk" if low else "run"), face, 0.0 if idle else v)
					var y := float(_c.ground_m) + _body_y / Char3D.WP_PER_M
					if i > steps - 8 and not is_nan(was) and _body_y == body:
						hop = maxf(hop, absf(y - was))
					was = y
					body = _body_y
				depth = minf(depth, float(_c.ground_m))
		check("stop przed podstopniem po wejściu na schody (%s): model na stopniu ciała (%.2f m, ≥ −0,05)" % ["w kucki" if low else "stojąc", depth], depth >= -0.05)
		check("stop przed podstopniem (%s): model przesuwa się w pionie najwyżej o %.2f m na klatkę (≤ 0,20)" % ["w kucki" if low else "stojąc", hop], hop <= 0.20)
	_x = 0.0
	# lot tuż obok krawędzi (jedna klatka „na ziemi", 1,2 px nad nią) nie dosuwa modelu do niższego gruntu
	_ground = func(dx: float) -> float: return 0.0 if dx < -4.0 else -8.0
	_body_y = 12.0
	_settle("fall", 1.0, 0.0, false, 20)
	_body_y = 1.2
	_c.air_vy = 300.0
	_frame("fall", 1.0, 0.0, false)
	_c.air_vy = 0.0
	_frame("fall", 1.0)
	check("otarcie o krawędź w locie: model schodzi o %.2f m w klatce (≤ 0,30)" % -float(_c.ground_m), float(_c.ground_m) >= -0.30)
	# lądowanie przy 144 kl./s: ciało 2D spada co krok fizyki, klatek obrazu jest więcej
	_ground = func(dx: float) -> float: return 0.84 * dx
	for hz: float in [60.0, 144.0, 240.0, -60.0]:                   # ujemne: krok fizyki kończy się tuż nad zboczem, a gracz jest już „na ziemi”
		var early := hz < 0.0
		hz = absf(hz)
		var gap := 0.0
		for dir: float in [1.0, -1.0]:
			var sup := 0.84 * 5.0
			_settle("fall", dir, 0.0, false, 30)
			for i in 12:
				var on := i == 11 or (early and i == 10)
				_body_y = sup + (0.55 if early and i == 10 else ceilf((11 - i) / hz * 60.0) * 6.0)
				_c.air_vy = 0.0 if on else 360.0
				_c.terrain(-_body_y, Callable(self, "_probe") if on else Callable())
				if on and _c.land_t < 0.0:
					_c.land_t = 0.0
					_c.land_str = 0.85
				_c.update(1.0 / hz, "idle" if on else "fall", dir, Vector2(dir, 0.0), 0.0)
			gap = maxf(gap, minf(_sole_gap("Left"), _sole_gap("Right")))
			_c.land_t = -1.0
		check("lądowanie na skosie przy %.0f kl./s%s: w pierwszej klatce niższa stopa %.2f m nad zboczem (≤ 0,20)" % [hz, ", krok fizyki tuż nad nim" if early else "", gap], gap <= 0.20)
	# lądowanie rogiem na stopniu, krok fizyki kończy się 1 px nad nim: w klatce dotknięcia model stoi już na niższym stopniu pod środkiem ciała
	_ground = func(dx: float) -> float: return 0.0 if dx < -3.0 else -8.0
	_c.land_t = -1.0
	_settle("fall", 1.0, 0.0, false, 30)
	for h: float in [13.0, 7.0, 1.0, 0.0]:
		_body_y = h
		_c.air_vy = 360.0 if h > 1.5 else 0.0
		_frame("fall" if h > 1.5 else "idle", 1.0, 0.0, h <= 1.5)
	var at := float(_c.ground_m)
	check("lądowanie rogiem na stopniu, krok fizyki 1 px nad nim: grunt modelu %.2f m (≤ −0,60: niższy stopień)" % at, at <= -0.60)
	_c.air_vy = 0.0
	_c.clips_on = clips
	_body_y = 0.0

## Zbieganie po schodkach terenu 16 px przy obrazie szybszym niż fizyka: ciało 2D rusza się co krok 60 Hz, a klatka obrazu pomiędzy krokami to nie
## lądowanie — biodra uginają się tak samo jak przy 60 kl./s.
func _fast_screen() -> void:
	var dip := {}
	for hz: float in [60.0, 144.0]:
		_ground = func(dx: float) -> float: return -16.0 * ceilf(maxf(dx + _x, 0.0) / 32.0)
		_x = -60.0
		_body_y = 0.0
		_settle("idle", 1.0)
		var vy := 0.0
		var acc := 0.0
		dip[hz] = 0.0
		for i in int(3.0 * hz):
			acc += 1.0 / hz
			while acc >= DT - 0.00001:
				acc -= DT
				_x += 95.0 * DT
				var sup := maxf(maxf(float(_ground.call(-5.0)), float(_ground.call(5.0))), float(_ground.call(0.0)))
				vy = vy - 900.0 * DT if _body_y > sup + 0.01 else 0.0
				_body_y = maxf(_body_y + vy * DT, sup)
			_c.terrain(-_body_y, _probe)
			_c.update(1.0 / hz, "run", 1.0, Vector2(1.0, 0.0), 95.0)
			if i > int(0.7 * hz):
				dip[hz] = minf(dip[hz], float(_c._dip))
	check("zbieganie po schodkach 16 px: ugięcie bioder %.2f m przy 144 kl./s, %.2f m przy 60 (różnica ≤ 0,05)" % [dip[144.0], dip[60.0]],
		absf(float(dip[144.0]) - float(dip[60.0])) <= 0.05)
	_x = 0.0
	_body_y = 0.0
	_settle("idle", 1.0)

## Krótki ruch, zwrot i skok na zboczu 40°: stopa względem bioder nie przeskakuje w jednej klatce ani nie wylatuje ponad biodro.
func _quick() -> void:
	var player: GDScript = load("res://scripts/player.gd")
	var up: float = player.uphill_factor(95.0, Vector2(-0.84, -1.0).normalized())
	_ground = func(dx: float) -> float: return 0.84 * (dx + _x)
	# [opis, zwrot modelu, ruch na początku (−1 w dół, 1 w górę), klatki ruchu, co potem, dopuszczalny skok stopy (m)]
	for q in [["puszczenie klawisza po krótkim biegu tyłem pod górę", -1.0, 1.0, [6, 12, 18, 24], "idle", 0.2],
			["puszczenie klawisza po krótkim biegu tyłem w dół", 1.0, -1.0, [6, 12, 18, 24], "idle", 0.25],
			["zwrot z biegu przodem w dół", -1.0, -1.0, [30], "turn", 0.45], ["zwrot z biegu tyłem w dół", 1.0, -1.0, [30], "turn", 0.45],
			["skok z biegu pod górę", 1.0, 1.0, [30], "jump", 0.2]]:
		var leap := 0.0
		var above := -INF
		for frames: int in q[3]:
			for phase in 8:
				_x = 0.0
				_body_y = 0.84 * 5.0
				_c.back_run = false
				_c.uphill_k = 1.0
				_c.air_vy = 0.0
				_settle("idle", q[1])
				_c._phase = TAU * phase / 8.0
				var was := {}
				var vx := 95.0 * float(q[2])
				for i in frames + 20:
					var dir := float(q[2])
					var anim := "run"
					if i >= frames:
						anim = String(q[4])
						dir = -dir if anim == "turn" else (0.0 if anim == "idle" else dir)
						anim = "run" if anim == "turn" else anim
					vx = move_toward(vx, 95.0 * dir, (1500.0 if dir == 0.0 else 2400.0) * DT)      # hamowanie i zwrot jak w player.gd
					if anim == "idle" and absf(vx) > 10.0:
						anim = "run"
					var k := up if vx > 0.0 and anim == "run" else 1.0
					_x += vx * k * DT
					_body_y = 0.84 * (_x + 5.0) if anim != "jump" else _body_y + 275.0 * DT
					_c.uphill_k = k
					_c.air_vy = -275.0 if anim == "jump" else 0.0
					_c.back_run = vx * float(q[1]) < 0.0 and absf(vx) > 10.0 and anim == "run"
					_frame(anim if absf(vx) > 10.0 or anim == "jump" else "idle", q[1], absf(vx), anim != "jump")
					for s in ["Left", "Right"]:
						var y: float = _c._gp(_c._b[s + "Foot"]).origin.y - _c._gp(_c._b["Hips"]).origin.y
						if was.has(s) and i >= frames:
							leap = maxf(leap, absf(y - float(was[s])))
							above = maxf(above, y)
						was[s] = y
		check("%s na skosie 40°: stopa przesuwa się względem bioder najwyżej o %.2f m na klatkę (≤ %.2f), kostka %+.2f m od bioder (≤ −0,05)" % [q[0], leap, q[5], above],
			leap <= float(q[5]) and above <= -0.05)
	_c.back_run = false
	_c.uphill_k = 1.0
	_c.air_vy = 0.0
	_x = 0.0
	_body_y = 0.0
	_settle("idle", 1.0)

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
		var dev := maxf((_c._gp(_c._b["LeftFoot"]).origin as Vector3).distance_to(ref[0]), (_c._gp(_c._b["RightFoot"]).origin as Vector3).distance_to(ref[1]))
		var hip := absf(_hips_y() - float(ref[2]))
		# w kuckach but pochylonej stopy wchodził w podłogę do 3 cm: tyle stopa może się unieść, biodra zostają
		check("płaski grunt (%s): sonda nie zmienia pozy (stopa %.4f m, biodra %.4f m)" % [anim, dev, hip], dev < (0.035 if anim == "crouch" else 0.002) and hip < 0.002)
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
	# 8.–12. zejścia, próg, skos, przejścia, pod górę
	_descent("run", false, 8.0, 8.0, 0.0, 0.40)
	_descent("run", true, 12.0, 8.0, 0.0, 0.42)
	_descent("run", false, 32.0, 16.0, 0.0, 0.42)
	_descent("run", true, 32.0, 16.0, 0.0, 0.42)
	_descent("crouch_walk", true, 12.0, 8.0, 0.2, 0.32)
	_descent("crouch_walk", false, 12.0, 8.0, 0.1, 0.32)
	_descent("crouch_walk", false, 32.0, 16.0, 0.0, 0.45)
	_ledge()
	_slope_pose()
	_edge_moves()
	_crouch_edge()
	_uphill()
	_transitions()
	_stop_stairs()
	_stop_up()
	_knees_and_toes()
	_quick()
	_fast_screen()
	# 5. lot: bez sondy dopasowanie wygasa
	_settle("fall", 1.0, 0.0, false, 30)
	check("w locie bez sondy: dopasowanie wyłączone (%.2f)" % _c._terrain_w, _c._terrain_w < 0.01 and absf(float(_c.hip_terrain)) < 0.001)
	_check_platforms()
	print("[FOOT-TERRAIN] %s" % ("PASS" if _fail == 0 else "FAIL (%d)" % _fail))
	quit(1 if _fail > 0 else 0)
	return true
