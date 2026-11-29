extends SceneTree
## Reakcja postaci 3D na trafienie (ANIM_QUALITY_PLAN.md A1, char3d.gd `hit`): sprężyna tułowia, głowy, ugięcia i bioder z kierunku i rodzaju.
## Sprawdza: (1) znak ruchu wg strony świata dla obu zwrotów (z przodu tułów i głowa w tył, z tyłu tułów do przodu, głowa w dół),
## (2) 10 trafień pod rząd mieści się w limicie kąta, (3) głowa zostaje w strefie trafień gracza (10 × 22 px, w kucaniu 13 px),
## (4) stopa podporowa przesuwa się ≤ 1 px, a krokowa wraca na miejsce, (5) punkty celowania rozgrywki się nie zmieniają,
## (6) w strzale widoczny wylot lufy zostaje ≤ 1,5 px od wylotu rozgrywki (tam, skąd leci pocisk) przez całą reakcję, (7) reakcja gaśnie,
## (8) strzał w trakcie zwrotu (A3a, `shot_fired`): obrót modelu kończy się w klatce strzału, wylot ≤ 1,5 px (wcześniej do ok. 18 px).
## Liczenie trafień w player.gd (stłuczenie, seria friendly fire, rodzaj ze źródła) sprawdza --enemytest.
##   godot --headless --path prototype -s tools/test_hit_react.gd     → ostatni wiersz: [HIT-REACT] PASS / FAIL
const Char3D := preload("res://scripts/char3d.gd")
const DT := 1.0 / 60.0
const SETTLE := 60
const HALF_W_PX := 5.0                       ## pół szerokości ciała gracza (scenes/player.tscn: 10 × 22 px)
const STAND_H_PX := 22.0
const CROUCH_H_PX := 13.0
const HEAD_MARGIN_PX := 1.0                  ## czubek głowy w spoczynku sięga górnej krawędzi strefy; reakcja nie może go wynieść wyżej o więcej
const STANCE_MAX_PX := 1.0
const HEAD_TOP_M := 0.20                     ## m od stawu głowy do czubka
const MUZZLE_MAX_PX := 1.5
const KINDS := ["melee", "blast", "bullet", "chip", "ff"]
const GUNS := ["m83", "p64", "spread12"]
const AIMS := [0, 40, -30]

var _c: Node2D
var _fails := 0


func _check(name: String, ok: bool) -> void:
	print("[HIT-REACT] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _aim(deg: float, side: float) -> Vector2:
	var a := deg_to_rad(deg)
	return Vector2(cos(a) * side, -sin(a))


func _settle(anim: String, aim: Vector2, side: float, n := SETTLE) -> void:
	for i in n:
		_c.update(DT, anim, side, aim, 0.0)


func _bone_px(name: String) -> Vector2:
	if name == "HeadTop_End":                                     # rig bez kości czubka: 0,2 m wzdłuż osi kości głowy
		var g: Transform3D = _c._gp(_c._sk.find_bone("mixamorig_Head"))
		return _c._to_px(g.origin + g.basis.y.normalized() * HEAD_TOP_M)
	return _c._to_px(_c._gp(_c._sk.find_bone("mixamorig_" + name)).origin)


func _run() -> void:
	await process_frame
	_c = Char3D.new()
	root.add_child(_c)
	if not _c.setup("male_scav", "m83"):
		print("[HIT-REACT] FAIL  brak modelu postaci")
		quit(1)
		return
	_c._set_on_screen(true)
	_direction()
	_series()
	_head_in_box()
	_feet()
	_aim_points()
	_muzzle()
	_decay()
	_turn_shot()
	print("[HIT-REACT] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)


## (1) znak: szczyt reakcji po ok. 0,08 s — tułów (`_hr_x.x`, + = do przodu) i głowa w osi szkieletu względem pozy bez trafienia.
func _direction() -> void:
	for side: float in [1.0, -1.0]:
		for from_front: bool in [true, false]:
			var aim := _aim(0.0, side)
			_c.clear_hit()
			_settle("idle", aim, side)
			var head0 := _bone_px("Head")
			_c.hit(side if from_front else -side, "melee")
			_settle("idle", aim, side, 5)
			var torso: float = _c._hr_x.x
			var head: float = _c._hr_x.y
			var dx := (_bone_px("Head").x - head0.x) * side          # + = głowa przesunęła się do przodu (w stronę patrzenia)
			var ok := (torso < -8.0 and head > 8.0 and dx < -1.0) if from_front else (torso > 8.0 and head < -8.0 and dx > 1.0)
			_check("zwrot %s, cios %s: tułów %.1f°, głowa %.1f°, głowa przesunięta o %.1f px %s" % ["w prawo" if side > 0.0 else "w lewo",
				"z przodu" if from_front else "z tyłu", torso, head, dx, "w tył" if from_front else "do przodu"], ok)
	_c.clear_hit()


## (2) seria 10 ciosów co 0,05 s z tej samej strony: stan sprężyny nie wychodzi poza limit.
func _series() -> void:
	var aim := _aim(0.0, 1.0)
	_c.clear_hit()
	_settle("idle", aim, 1.0)
	var mx := Vector4.ZERO
	for i in 10:
		_c.hit(1.0, "blast" if i % 2 == 1 else "melee")
		for f in 3:
			_c.update(DT, "idle", 1.0, aim, 0.0)
			mx = Vector4(maxf(mx.x, absf(_c._hr_x.x)), maxf(mx.y, absf(_c._hr_x.y)), maxf(mx.z, absf(_c._hr_x.z)), maxf(mx.w, absf(_c._hr_x.w)))
	_check("10 trafień pod rząd: tułów %.1f° ≤ %.0f°, głowa %.1f° ≤ %.0f°, ugięcie %.3f ≤ %.2f m, biodra %.3f ≤ %.2f m" % [mx.x, Char3D.HIT_TORSO_MAX,
		mx.y, Char3D.HIT_HEAD_MAX, mx.z, Char3D.HIT_DROP_MAX, mx.w, Char3D.HIT_SWAY_MAX],
		mx.x <= Char3D.HIT_TORSO_MAX + 0.01 and mx.y <= Char3D.HIT_HEAD_MAX + 0.01 and mx.z <= Char3D.HIT_DROP_MAX + 0.0001 and mx.w <= Char3D.HIT_SWAY_MAX + 0.0001)
	_settle("idle", aim, 1.0, 90)
	_c.clear_hit()


## (3) głowa (kość głowy i czubek) w prostokącie ciała gracza przez całą reakcję — także w serii i w kucaniu.
func _head_in_box() -> void:
	for crouch: bool in [false, true]:
		var anim := "crouch" if crouch else "idle"
		var h := CROUCH_H_PX if crouch else STAND_H_PX
		var worst_x := 0.0
		var top0 := 0.0
		var worst_top := 0.0
		for side: float in [1.0, -1.0]:
			for kind: String in KINDS:
				for from: float in [1.0, -1.0, 0.0]:
					var aim := _aim(0.0, side)
					_c.clear_hit()
					_settle(anim, aim, side)
					top0 = maxf(top0, -_bone_px("HeadTop_End").y)
					_c.hit(from, kind)
					for f in 36:
						if f == 6:
							_c.hit(from, kind)                     # drugie trafienie na szczycie pierwszego
						_c.update(DT, anim, side, aim, 0.0)
						for b: String in ["Head", "HeadTop_End"]:
							var p := _bone_px(b)
							worst_x = maxf(worst_x, absf(p.x))
						worst_top = maxf(worst_top, -_bone_px("HeadTop_End").y)
		var lim_top := maxf(h, top0) + HEAD_MARGIN_PX
		_check("%s: głowa w strefie trafień — |x| ≤ %.2f px (≤ %.0f), czubek %.2f px nad stopami (spoczynek %.2f, ≤ %.2f)" % ["kuca" if crouch else "stoi",
			worst_x, HALF_W_PX, worst_top, top0, lim_top], worst_x <= HALF_W_PX and worst_top <= lim_top)
	_c.clear_hit()


## (4) cios z przodu i z tyłu w postoju: stopa podporowa w miejscu (≤ 1 px), krokowa robi krok w stronę pchnięcia i wraca.
func _feet() -> void:
	for side: float in [1.0, -1.0]:
		for from_front: bool in [true, false]:
			var aim := _aim(0.0, side)
			_c.clear_hit()
			_settle("idle", aim, side, 90)
			var f0 := {"Left": _bone_px("LeftFoot"), "Right": _bone_px("RightFoot")}
			_c.hit(side if from_front else -side, "melee")
			var step_side: String = _c._hr_step_side
			var stance := "Right" if step_side == "Left" else "Left"
			var slip := 0.0
			var reach := 0.0
			for f in 60:
				_c.update(DT, "idle", side, aim, 0.0)
				slip = maxf(slip, _bone_px(stance + "Foot").distance_to(f0[stance]))
				reach = maxf(reach, absf(_bone_px(step_side + "Foot").x - (f0[step_side] as Vector2).x))
			_settle("idle", aim, side, 30)
			var back := _bone_px(step_side + "Foot").distance_to(f0[step_side])
			_check("zwrot %s, cios %s: stopa podporowa (%s) %.2f px ≤ %.1f, krok %s %.1f px, wraca na %.2f px" % ["w prawo" if side > 0.0 else "w lewo",
				"z przodu" if from_front else "z tyłu", stance, slip, STANCE_MAX_PX, step_side, reach, back],
				slip <= STANCE_MAX_PX and reach >= 1.0 and back <= STANCE_MAX_PX)
	_c.clear_hit()


## (5) punkty celowania rozgrywki (poza nominalna) nie zależą od reakcji.
func _aim_points() -> void:
	var ok := true
	for side: float in [1.0, -1.0]:
		for deg: int in AIMS:
			var aim := _aim(float(deg), side)
			_c.clear_hit()
			_settle("idle", aim, side, 20)
			var ap: Array = _c.aim_points(aim, side, false, "m83")
			_c.hit(side, "blast")
			_settle("idle", aim, side, 5)
			var ap2: Array = _c.aim_points(aim, side, false, "m83")
			ok = ok and (ap2[0] as Vector2).is_equal_approx(ap[0]) and (ap2[1] as Vector2).is_equal_approx(ap[1])
	_check("punkty celowania rozgrywki bez zmian w trakcie reakcji", ok)
	_c.clear_hit()


## (6) strzał w trakcie reakcji: widoczny wylot (`muzzle_px`) ≤ 1,5 px od wylotu rozgrywki w każdej klatce reakcji.
func _muzzle() -> void:
	for gun: String in GUNS:
		_c.set_gun(gun)
		var worst := 0.0
		var rest := 0.0
		var at := ""
		for side: float in [1.0, -1.0]:
			for deg: int in AIMS:
				for kind: String in ["melee", "blast", "bullet"]:
					for from: float in [1.0, -1.0]:
						var aim := _aim(float(deg), side)
						_c.clear_hit()
						_c.fire_t = 0.1
						_settle("idle", aim, side, 40)
						var ap: Array = _c.aim_points(aim, side, false, gun)
						rest = maxf(rest, (_c.muzzle_px as Vector2).distance_to(ap[1]))
						_c.hit(from * side, kind)
						for f in 30:
							_c.update(DT, "idle", side, aim, 0.0)
							var d := (_c.muzzle_px as Vector2).distance_to(ap[1])
							if d > worst:
								worst = d
								at = "%s %s %d° %s z %s, klatka %d" % [gun, "prawo" if side > 0.0 else "lewo", deg, kind, "przodu" if from > 0.0 else "tyłu", f]
		_c.fire_t = -1.0
		_check("%s w strzale: wylot modelu ≤ %.2f px od wylotu rozgrywki w reakcji (spoczynek %.2f, ≤ %.1f; najgorzej %s)" % [gun, worst, rest, MUZZLE_MAX_PX, at],
			worst <= MUZZLE_MAX_PX)
	_c.set_gun("m83")
	_c.clear_hit()


## (8) strzał w trakcie zwrotu: celownik przechodzi na drugą stronę, strzał w klatce zwrotu albo kilka klatek później (obrót modelu trwa
## TURN_TIME ≈ 10 klatek). Jak w grze: weapon_view `_on_shot` woła `shot_fired` przed klatką widoku. Na postoju wylot ≤ 1,5 px. W biegu
## widoczny wylot pojedynczego strzału odstaje od wylotu rozgrywki już bez zwrotu (1,7–3,3 px, kołysanie barku; nie sprawa A3a), więc tam
## zwrot nie może dołożyć więcej niż TURN_RUN_EXTRA_PX ponad ten sam strzał bez zwrotu (te same fazy kroku).
const TURN_RUN_EXTRA_PX := 0.3


func _turn_shot() -> void:
	for gun: String in GUNS:
		_c.set_gun(gun)
		var worst := 0.0
		var at := ""
		for side: float in [1.0, -1.0]:
			for deg: int in AIMS:
				for k in [0, 2, 5, 8]:
					var d := _turn_shot_dev(gun, "idle", side, deg, k, true)
					if d > worst:
						worst = d
						at = "%s → %s %d°, strzał w klatce %d zwrotu" % ["prawo" if side > 0.0 else "lewo", "lewo" if side > 0.0 else "prawo", deg, k]
		_check("%s strzał w trakcie zwrotu na postoju: wylot modelu %.2f px od wylotu rozgrywki (≤ %.1f; najgorzej %s)" % [gun, worst, MUZZLE_MAX_PX, at],
			worst <= MUZZLE_MAX_PX)
		var w_turn := 0.0
		var w_base := 0.0
		for side: float in [1.0, -1.0]:
			for k in [0, 2, 5, 8]:
				w_turn = maxf(w_turn, _turn_shot_dev(gun, "run", side, 0, k, true))
				w_base = maxf(w_base, _turn_shot_dev(gun, "run", side, 0, k, false))
		_check("%s strzał w trakcie zwrotu w biegu: wylot %.2f px, ten sam strzał bez zwrotu %.2f px (zwrot dokłada ≤ %.1f)" % [gun, w_turn, w_base, TURN_RUN_EXTRA_PX],
			w_turn <= w_base + TURN_RUN_EXTRA_PX)
	_c.fire_t = -1.0
	_c.set_gun("m83")


## Odległość widocznego wylotu od wylotu rozgrywki w klatce strzału `k` klatek po przejściu celownika na drugą stronę (turn = false: celownik
## zostaje, ta sama sekwencja klatek — odniesienie).
func _turn_shot_dev(gun: String, anim: String, side: float, deg: int, k: int, turn: bool) -> float:
	_c.clear_hit()
	_c.fire_t = -1.0
	var speed := 95.0 if anim == "run" else 0.0
	_c._phase = 0.0
	for i in SETTLE:
		_c.update(DT, anim, side, _aim(float(deg), side), speed)
	var to := -side if turn else side
	var aim := _aim(float(deg), to)
	for f in k + 1:
		if f == k:
			_c.shot_fired()
			_c.fire_t = 0.0
		_c.update(DT, anim, to, aim, speed)
	var ap: Array = _c.aim_points(aim, to, false, gun)
	return (_c.muzzle_px as Vector2).distance_to(ap[1])


## (7) reakcja gaśnie: po 0,6 s sprężyna i krok w spoczynku, głowa jak przed trafieniem.
func _decay() -> void:
	var aim := _aim(0.0, 1.0)
	_c.clear_hit()
	_settle("idle", aim, 1.0, 90)
	var head0 := _bone_px("Head")
	_c.hit(1.0, "melee")
	_settle("idle", aim, 1.0, 45)
	var mid := absf(_c._hr_x.x)
	_settle("idle", aim, 1.0, 30)
	var d := _bone_px("Head").distance_to(head0)
	_check("reakcja gaśnie: po 0,75 s tułów %.2f°, po 1,25 s bez ruchu (%s), głowa %.2f px od pozy sprzed trafienia" % [mid, "tak" if not _c.hit_active() else "nie", d],
		mid < 2.0 and not _c.hit_active() and d < 0.5)
