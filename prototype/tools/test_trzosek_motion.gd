extends SceneTree
## Trzosek: ciężar i mowa ciała w widoku 3D (raport Trzosek-AAA etap 3, 1.7.915; wolf_motion.gd, enemy3d.gd `_still_bones`).
## Stałe i numery stanów zgodne z symulacją. Pozy: przysiad, poślizg, skulenie, lot za torem, leżenie po ciężkim trafieniu i zerwanie się — łapy stoją
## na ziemi, nic nie wchodzi w podłogę. Szyja prosta po zwrocie w galopie (kości bez ścieżek w klipach nie zbierają obrotów). Ruszanie od pierwszego
## susa, lądowanie wprost w galop. Pysk za graczem, uszy i ogon wg stanu. Deski (etap 4, 1.7.916): łapy na licu desek, na zmianę i w chwili ciosu. Łapy słychać dwa razy na cykl, w chwili kontaktu, w postoju i w poślizgu nie.
##   godot --headless --path prototype -s tools/test_trzosek_motion.gd     → ostatni wiersz: [TRZOSEK-MOTION] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const WolfMotion := preload("res://scripts/wolf_motion.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const FRONT := ["tripo__0_Left", "tripo__0_Right"]
const REAR := ["tripo__1_Left", "tripo__1_Right"]
var _fails := 0
var _frames := 0

func _ok(cond: bool, msg: String) -> void:
	print("[TRZOSEK-MOTION] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(no := -1) -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", 11)
	e.set("pack_no", no)
	if not e.setup("trzosek"):
		_ok(false, "setup trzosek")
	var sk: Skeleton3D = e.get("_sk")
	var rest := {}
	for p in FRONT + REAR:                            # wysokość kości palców w pozie modelu: tyle ma łapa stojąca na ziemi
		rest[p] = (sk.global_transform * sk.get_bone_global_rest(sk.find_bone(p + "_Limb_4"))).origin.y - e.global_position.y
	e.set_meta("rest", rest)
	e.position.z = 0.3
	return e

## Jedna klatka jak w view3d.gd `_sync_enemies`: `vx` px/s ze znakiem, `flip` — zwrot z serwera, `vy` px/s w dół.
func _step(e: Node3D, anim: String, vx := 0.0, extra := {}, flip := false, vy := 0.0) -> void:
	var info := {"grounded": vy == 0.0, "rest": false, "alive": true}
	info.merge(extra, true)
	e.position += Vector3(vx, -vy, 0.0) * PX * DT
	e.call("lane_step", info, e.position.x, Enemy3D.Ground.SOLID, false)
	e.motion_context(info)
	e.pose(DT, anim, flip, Color.WHITE, 0.0, 1, true, vy, 0, false, absf(vx), absf(vx) * DT)

func _go(e: Node3D, secs: float, vx := 0.0, extra := {}, flip := false, probe := Callable()) -> void:
	for i in int(round(secs / DT)):
		_step(e, "run" if vx != 0.0 else "idle", vx, extra, flip)
		if probe.is_valid():
			probe.call(i * DT)

func _bone(e: Node3D, name: String) -> Vector3:
	var sk: Skeleton3D = e.get("_sk")
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(name)).origin - e.global_position

func _mid(e: Node3D, pair: Array, limb: int) -> Vector3:
	return (_bone(e, "%s_Limb_%d" % [pair[0], limb]) + _bone(e, "%s_Limb_%d" % [pair[1], limb])) * 0.5

## Łapa nad ziemią (m).
func _paw(e: Node3D, pre: String) -> float:
	return _bone(e, pre + "_Limb_4").y - float((e.get_meta("rest") as Dictionary)[pre])

## ° uniesienia barków nad biodra (nos w górę +).
func _pitch(e: Node3D) -> float:
	var d := _mid(e, FRONT, 0) - _mid(e, REAR, 0)
	return rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))

## ° przechyłu na bok: oś lewy bark – prawy bark od poziomu.
func _roll(e: Node3D) -> float:
	var d := _bone(e, FRONT[0] + "_Limb_0") - _bone(e, FRONT[1] + "_Limb_0")
	return rad_to_deg(asin(clampf(absf(d.y) / maxf(d.length(), 0.001), 0.0, 1.0)))

## Najniższa kość nad ziemią (m); kość 0 jest techniczna, bez skóry.
func _lowest(e: Node3D) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var low := INF
	for i in range(1, sk.get_bone_count()):
		low = minf(low, (sk.global_transform * sk.get_bone_global_pose(i).origin).y - e.global_position.y)
	return low

## ° skrętu szyi w bok względem tułowia (biodra → barki → nasada łba).
func _neck(e: Node3D) -> float:
	var hip := _mid(e, REAR, 0)
	var sh := _mid(e, FRONT, 0)
	var a := sh - hip
	var b := _bone(e, "tripo__Head_0") - _bone(e, "tripo__Spine_3")
	return absf(rad_to_deg(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z))))

func _events(e: Node3D, kinds: Array) -> Array:
	return (e.call("take_fx") as Array).filter(func(ev: Dictionary) -> bool: return String(ev["ev"]) in kinds)

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	_contract()
	_poses()
	_down()
	_turn()
	_start_and_land()
	_flight()
	_gaze()
	_beats()
	_boards()
	print("[TRZOSEK-MOTION] %s (%d)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
	return true

func _contract() -> void:
	var Pack := load("res://scripts/enemy_pack.gd") as GDScript                 # używa autoloadów: dopiero po pierwszej klatce
	var Enemy := load("res://scripts/enemy.gd") as GDScript
	_ok(is_equal_approx(float(Pack.DOWN_T), WolfMotion.DOWN_T) and Pack.Mass == WolfMotion.Mass and is_equal_approx(WolfMotion.RISE.x + WolfMotion.RISE.y, 0.6),
			"stałe widoku zgodne z symulacją: leży %.2f s, masa %s" % [WolfMotion.DOWN_T, str(WolfMotion.Mass.keys())])
	_ok(Pack.Boards == WolfMotion.Boards, "role przy deskach te same co w symulacji: %s" % str(WolfMotion.Boards.keys()))
	var ai: Dictionary = Enemy.Ai
	_ok([ai["PANIC"], ai["LISTEN"], ai["INVESTIGATE"], ai["SEARCH"]] == [10, 3, 5, 6], "numery stanów AI, po których widok poznaje panikę i nasłuch")

func _poses() -> void:
	var e := _make()
	_go(e, 1.0)
	var hips := _mid(e, REAR, 0).y
	var toes := _mid(e, FRONT, 4).x - _mid(e, REAR, 0).x
	_go(e, 0.07, 0.0, {"coil": true})
	var drop := hips - _mid(e, REAR, 0).y
	var lift := 0.0
	for p in FRONT + REAR:
		lift = maxf(lift, absf(_paw(e, p)))
	_ok(drop >= 0.12 and lift <= 0.06, "przysiad 0,07 s: zad niżej o %.2f m, łapy na ziemi (najdalej %.3f m)" % [drop, lift])
	_go(e, 1.0)
	_go(e, 0.8, 88.0)
	var v := 88.0
	var up := -INF
	var ahead := -INF
	while v > 8.0:
		v -= 500.0 * DT
		_step(e, "run", maxf(v, 1.0), {"mass": WolfMotion.Mass.SKID})
		up = maxf(up, _pitch(e))
		ahead = maxf(ahead, _mid(e, FRONT, 4).x - _mid(e, REAR, 0).x - toes)
	_ok(up >= 8.0 and ahead >= 0.12 and _lowest(e) > -0.04, "poślizg: tułów w tył (%.0f°), przednie łapy %.2f m dalej niż w postoju, nic w podłodze" % [up, ahead])
	var nose := {"run": INF, "low": -INF}
	_go(e, 0.5, 40.0)
	_go(e, 0.4, 40.0, {}, false, func(_t: float) -> void: nose.run = minf(float(nose.run), _bone(e, "tripo__Head_2").y))
	_go(e, 0.3, 40.0, {"mass": WolfMotion.Mass.CRINGE})
	_go(e, 0.4, 40.0, {"mass": WolfMotion.Mass.CRINGE}, false, func(_t: float) -> void: nose.low = maxf(float(nose.low), _bone(e, "tripo__Head_2").y))
	_ok(float(nose.run) - float(nose.low) >= 0.12 and _lowest(e) > -0.04, "skulony pod ogniem: łeb zawsze niżej niż w biegu (%.2f < %.2f m), nic w podłodze (%.3f m)" % [nose.low, nose.run, _lowest(e)])
	e.free()

## Ciężkie trafienie: w 0,12 s leży na boku, sam się nie podnosi przed czasem, po zwolnieniu zrywa się; zabity na leżąco nie wstaje, żeby upaść.
func _down() -> void:
	var e := _make()
	_go(e, 1.0)
	var stood := _mid(e, FRONT, 0).y
	_go(e, 0.8, 88.0)
	_events(e, [])
	var lain := 0.0
	var floor_low := INF
	for i in int(round(WolfMotion.DOWN_T / DT)):
		_step(e, "idle", 40.0 * maxf(0.0, 1.0 - i * DT * 5.0), {"down": true})
		floor_low = minf(floor_low, _lowest(e))
		if _roll(e) > 55.0:
			lain += DT
	var thuds := _events(e, ["thud"]).size()
	_ok(lain >= 0.3 and lain <= 0.5 and floor_low > -0.05 and thuds == 1, "ciężkie trafienie: leży na boku %.2f s, nic w podłodze (%.3f m), upadek słychać raz (%d)" % [lain, floor_low, thuds])
	_go(e, 0.25)
	_ok(_mid(e, FRONT, 0).y >= stood * 0.85 and _roll(e) < 15.0, "0,25 s po zwolnieniu stoi na łapach (barki %.2f z %.2f m, przechył %.0f°)" % [_mid(e, FRONT, 0).y, stood, _roll(e)])
	e.free()
	e = _make()
	_go(e, 0.5)
	_go(e, 0.25, 0.0, {"down": true})
	var at := _mid(e, FRONT, 0).y
	e.die(1.0)
	var rise := 0.0
	for i in 20:
		_step(e, "die", 0.0, {"down": true, "alive": false})
		rise = maxf(rise, _mid(e, FRONT, 0).y - at)
	_ok(rise <= 0.12, "zabity na leżąco nie podnosi się przed upadkiem (najwyżej o %.2f m)" % rise)
	e.free()

## Zwrot w galopie jak w grze: poślizg, obrót poniżej TURN_V px/s, bieg z powrotem. Kości bez ścieżek w klipach (`_still_bones`) zbierały obroty
## z kodu: do 1.7.914 szyja zostawała po zwrocie skręcona (w tym teście o 24°, w grze do 60°), aż do następnej pozy stałej.
func _turn() -> void:
	var turn_v := float((load("res://scripts/enemy_pack.gd") as GDScript).TURN_V)
	var e := _make()
	_go(e, 0.8, 88.0)
	var before := _neck(e)
	var st := {"worst": 0.0}
	for lap in 3:
		for side in [-1.0, 1.0]:
			var v: float = -88.0 * side
			while v * side < 88.0:
				var back: bool = v * side < 0.0
				v += side * (500.0 if back else 700.0) * DT
				_step(e, "run", clampf(v, -88.0, 88.0), {"mass": WolfMotion.Mass.SKID if back else WolfMotion.Mass.LAUNCH}, (side < 0.0) == (v * side > -turn_v))
			_go(e, 0.4, 88.0 * side, {}, side < 0.0)
			_go(e, 0.2, 88.0 * side, {}, side < 0.0, func(_t: float) -> void: st.worst = maxf(float(st.worst), _neck(e)))
	_ok(float(st.worst) <= 12.0, "szyja prosta 0,4 s po każdym z 6 zwrotów w galopie (najwyżej %.0f°, przed zwrotami %.0f°)" % [st.worst, before])
	e.free()

## Start: pierwsza klatka biegu to od razu galop od zadnich łap. Lądowanie w biegu: galop od przednich, bez stępa pośrodku.
func _start_and_land() -> void:
	var e := _make()
	_go(e, 1.0)
	e.call("take_fx")
	var v := 0.0
	var up := -INF
	var level := _pitch(e)
	var gallop := true
	for i in 12:
		v = minf(v + 700.0 * DT, 88.0)
		_step(e, "run", v, {"mass": WolfMotion.Mass.LAUNCH if v < 48.0 else WolfMotion.Mass.EVEN})
		gallop = gallop and bool(e.get("_gallop_on")) and float(e.get("_gallop_w")) > 0.99
		up = maxf(up, _pitch(e) - level)
	var first := _events(e, ["paws"])
	_ok(gallop and up >= 5.0 and not first.is_empty() and bool(first[0]["hind"]), "ruszanie: galop od pierwszej klatki, odbicie z zadnich łap (nos w górę o %.0f°)" % up)
	for i in 14:
		_step(e, "run", 88.0, {}, false, -200.0 + 900.0 * DT * i)
	for i in 12:
		_step(e, "run", 88.0, {}, false, 60.0 + 900.0 * DT * i)
	e.call("take_fx")
	_step(e, "run", 88.0)
	var land := _events(e, ["land"])
	var u := fposmod(float(e.get("_phase")) / TAU, 1.0)
	_ok(land.size() == 1 and float(land[0]["k"]) > 0.2 and bool(e.get("_gallop_on")) and u > WolfMotion.LAND_PHASE - 0.02 and u < WolfMotion.LAND_PHASE + 0.12,
			"lądowanie w biegu: stuk raz, dalej galop od przednich łap (faza %.2f)" % u)
	e.free()

func _flight() -> void:
	var e := _make()
	_go(e, 0.6, 88.0)
	var level := _pitch(e)
	var rise := -INF
	var fall := INF
	var low := INF
	var vy := -240.0
	var i := 0
	while vy < 240.0:
		_step(e, "run", 88.0, {}, false, vy if absf(vy) > 1.0 else 1.0)
		vy += 900.0 * DT
		i += 1
		if i > 5:
			rise = maxf(rise, _pitch(e))
			low = minf(low, minf(minf(_paw(e, FRONT[0]), _paw(e, FRONT[1])), minf(_paw(e, REAR[0]), _paw(e, REAR[1]))))
		if vy > 120.0:
			fall = minf(fall, _pitch(e))
	_ok(rise - level >= 6.0 and fall - level <= -6.0 and rise <= 40.0 and fall >= -40.0, "lot: nos w górę do %.0f°, potem w dół do %.0f° (w biegu %.0f°)" % [rise, fall, level])
	_ok(low > -0.12, "lot: łapy nie zwisają pod punkt stóp z symulacji (najniżej %.2f m)" % low)
	e.free()

## Pysk za ofiarą z ograniczeniem do LOOK_MAX, uszy i ogon z nastroju.
func _gaze() -> void:
	var tilt := func(look: Vector3) -> float:
		var e := _make()
		_go(e, 0.8, 0.0, {"look": look})
		var d := _bone(e, "tripo__Head_2") - _bone(e, "tripo__Head_0")
		e.free()
		return rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))
	var none: float = tilt.call(Vector3.ZERO)
	var up: float = tilt.call(Vector3(45.0, -32.0, 1.0)) - none
	var down: float = tilt.call(Vector3(45.0, 32.0, 1.0)) - none
	var high: float = tilt.call(Vector3(6.0, -120.0, 1.0)) - none
	_ok(up >= 12.0 and down <= -12.0 and high <= 50.0, "pysk za graczem: wyżej %+.0f°, niżej %+.0f°, prawie nad głową najwyżej %+.0f°" % [up, down, high])
	var ear := func(extra: Dictionary, vx: float) -> float:
		var e := _make()
		_go(e, 0.6, vx, extra)
		var out := float((e.get("_wolf") as RefCounted).get("_ear"))
		e.free()
		return out
	var guard: float = ear.call({}, 0.0)
	var hark: float = ear.call({"ai": 3}, 0.0)
	var run: float = ear.call({}, 88.0)
	var panic: float = ear.call({"ai": 10}, 88.0)
	_ok(hark < 0.0 and run > 20.0 and guard > run + 15.0 and panic > guard + 5.0, "uszy: nasłuch do przodu (%.0f°), bieg %.0f°, postawa %.0f°, panika po sobie (%.0f°)" % [hark, run, guard, panic])
	var e := _make()
	var tail := {"run": 0.0, "panic": 0.0}                   # koniec ogona względem bioder (m, średnio przez sekundę; − z tyłu)
	_go(e, 0.6, 88.0)
	_go(e, 1.0, 88.0, {}, false, func(_t: float) -> void: tail.run += (_bone(e, "tripo__Tail_3").x - _mid(e, REAR, 0).x) * DT)
	_go(e, 0.4, 88.0, {"ai": 10})
	_go(e, 1.0, 88.0, {"ai": 10}, false, func(_t: float) -> void: tail.panic += (_bone(e, "tripo__Tail_3").x - _mid(e, REAR, 0).x) * DT)
	_ok(float(tail.run) <= -0.3 and float(tail.panic) >= 0.0 and e.get("springs") != null and is_equal_approx(float((e.get("springs") as Node).get("influence")), WolfMotion.TAIL_LOOSE),
			"ogon: w biegu luźny z tyłu (%.2f m), w panice podwinięty pod brzuch (%.2f m)" % [tail.run, tail.panic])
	_go(e, 1.0)
	for i in 14:
		_step(e, "windup", 0.0, {"winding": true, "windup_duration": 0.28, "windup_remaining": 0.28 - i * DT})
	_ok(is_equal_approx(float((e.get("springs") as Node).get("influence")), WolfMotion.TAIL_STIFF), "ogon: w zapowiedzi sztywny")
	e.free()

## Łapy słychać z fazy kroku: 2 pary na cykl, na przemian przednie i tylne, każda w chwili, gdy jest przy ziemi.
func _beats() -> void:
	var e := _make()
	_go(e, 0.5, 88.0)
	e.call("take_fx")
	var got: Array = []
	var high := 0.0
	var secs := 3.0
	_go(e, secs, 88.0, {}, false, func(_t: float) -> void:
		for ev in _events(e, ["paws"]):
			got.append(ev)
			var pair: Array = REAR if bool(ev["hind"]) else FRONT
			high = maxf(high, minf(_paw(e, pair[0]), _paw(e, pair[1]))))
	var mixed := true
	for i in range(1, got.size()):
		mixed = mixed and bool(got[i]["hind"]) != bool(got[i - 1]["hind"])
	var rate := got.size() / secs
	_ok(rate >= 5.0 and rate <= 7.5 and mixed and high <= 0.09 and got.all(func(ev: Dictionary) -> bool: return bool(ev["run"])),
			"galop: %.1f par łap na sekundę, na przemian, w chwili kontaktu (najwyżej %.2f m nad ziemią)" % [rate, high])
	_go(e, 0.4)
	e.call("take_fx")
	_go(e, 1.0)
	var still := _events(e, ["paws"]).size()
	var walk: Array = []
	_go(e, 2.0, 15.0, {}, false, func(_t: float) -> void: walk.append_array(_events(e, ["paws"])))
	_ok(still == 0 and walk.size() >= 2 and walk.size() < got.size() * 2 / 3 and walk.slice(1).all(func(ev: Dictionary) -> bool: return not bool(ev["run"])),
			"postój bez kroków (%d), stęp rzadszy i cichszy (%.1f na sekundę)" % [still, walk.size() / 2.0])
	_go(e, 0.8, 88.0)
	e.call("take_fx")
	var skid: Array = []
	var v := 88.0
	while v > 10.0:
		v -= 500.0 * DT
		_step(e, "run", v, {"mass": WolfMotion.Mass.SKID}, v < 70.0)                  # nawrót: zwrot już w drugą stronę
		skid.append_array(_events(e, ["paws", "scrape"]))
	var scr := skid.filter(func(ev: Dictionary) -> bool: return String(ev["ev"]) == "scrape")
	_ok(scr.size() == 1 and float(scr[0]["way"]) > 0.0 and skid.size() - scr.size() <= 1, "poślizg: jeden zgrzyt w stronę, w którą sunie (%d), łapy nie stukają (%d)" % [scr.size(), skid.size() - scr.size()])
	e.free()

const WALL := 12.5                                ## px od środka wilka do lica desek: odstęp z symulacji (enemy_pack.gd WALL_GAP + pół kafla − BOARDS_FACE)

## Wilk przy deskach w rytmie serwera: zapowiedź 0,28 s, cios, przerwa 0,9 s. Zbiera zdarzenia pazurów i woła `probe` co klatkę.
func _claw(e: Node3D, role: int, hits: int, probe: Callable, flip := false) -> Array:
	var got: Array = []
	for h in hits:
		for f in 71:
			var left := (71 - f) * DT
			var wind := left <= 0.28
			_step(e, "windup" if wind else "idle", 0.0, {"boards": role, "wall": WALL, "motion_action": "rake", "winding": wind, "windup_remaining": left, "windup_duration": 0.28}, flip)
			if f == 70:
				e.trigger("attack", "rake")
			for ev in _events(e, ["rake", "paws"]):
				ev["t"] = h * 71 + f
				got.append(ev)
			probe.call(wind)
	return got

func _boards() -> void:
	var wall := WALL * PX
	for who in [["zwykły", 4, false, false], ["przewodnik", 1, true, false], ["zwykły w lewo", 2, false, true]]:
		var e := _make(who[1])
		if who[2]:
			e.leader = true
			e.setup("trzosek")
		_go(e, 0.6, 0.0, {}, who[3])
		var way := -1.0 if who[3] else 1.0
		# najbliżej lica: łapa i pysk (ujemne — za deskami); `alone` — klatki, w których żadna łapa nie trzyma desek. Słownik, bo lambda kopiuje liczby
		var m := {"paw": INF, "mouth": INF, "feet": 0.0, "up": INF, "alone": 0, "n": 0, "lamp": 0.0}
		_claw(e, WolfMotion.Boards.HIGH, 1, func(_w: bool) -> void: pass, who[3])
		var got := _claw(e, WolfMotion.Boards.HIGH, 4, func(_w: bool) -> void:
			m.n += 1
			var gaps: Array = FRONT.map(func(p: String) -> float: return wall - _bone(e, p + "_Limb_4").x * way)
			m.paw = minf(m.paw, minf(gaps[0], gaps[1]))
			m.mouth = minf(m.mouth, wall - (e.mouth_world().x - e.global_position.x) * way)
			m.alone += int(minf(gaps[0], gaps[1]) > 0.08)
			for p in REAR:
				m.feet = maxf(m.feet, absf(_paw(e, p)))
			m.lamp = maxf(m.lamp, e._eye_light.light_energy if e._eye_light.visible else 0.0)
			m.up = minf(m.up, _pitch(e)), who[3])
		var big := got.filter(func(ev: Dictionary) -> bool: return bool(ev.get("big", false)))
		_ok(m.n == 4 * 71 and m.up >= 20.0 and m.feet <= 0.05 and m.paw >= 0.0 and m.mouth >= 0.0 and m.alone <= m.n / 10,
				"deski/%s: przód w górze (%.0f°), tylne łapy na ziemi (%.3f m), łapy i pysk przed licem (%.2f, %.2f m), zawsze któraś łapa trzyma (bez: %d z %d klatek)" % [who[0], m.up, m.feet, m.paw, m.mouth, m.alone, m.n])
		_ok(big.size() == 4 and got.size() >= 12 and got.size() <= 18 and big.all(func(ev: Dictionary) -> bool: return int(ev["t"]) % 71 == 70 and signf((ev["at"] as Vector2).x) == way),
				"deski/%s: cios w klatce serwera (%d z 4), między ciosami drapie na zmianę (%d pociągnięć w 4,7 s)" % [who[0], big.size(), got.size()])
		var full := float(Enemy3D.SPEC["trzosek"]["eye_light"]["energy"])
		_ok(m.lamp > 0.05 and m.lamp <= 0.25 * full, "deski/%s: światło zapowiedzi najwyżej %.2f z %.1f — kurz z desek obok lampy się nie pali" % [who[0], m.lamp, full])
		# chwila ciosu: pazury jednej łapy na licu, wysoko, druga nisko
		_claw(e, WolfMotion.Boards.HIGH, 1, func(_w: bool) -> void: pass, who[3])
		_step(e, "idle", 0.0, {"boards": 1, "wall": WALL}, who[3])
		var y: Array = FRONT.map(func(p: String) -> float: return _bone(e, p + "_Limb_4").y)
		var g: Array = FRONT.map(func(p: String) -> float: return wall - _bone(e, p + "_Limb_4").x * way)
		var in_contact: float = g[0] if y[0] > y[1] else g[1]
		_ok(absf(y[0] - y[1]) >= 0.3 and in_contact <= 0.06, "deski/%s: w ciosie jedna łapa wysoko na deskach (%.2f m od lica), druga %.2f m niżej" % [who[0], in_contact, absf(y[0] - y[1])])
		_go(e, 0.4, 0.0, {}, who[3])
		var low := 0.0
		for p in FRONT + REAR:
			low = maxf(low, absf(_paw(e, p)))
		_ok(low <= 0.05 and e._wolf.board_w == 0.0, "deski/%s: po deskach staje na czterech łapach (%.3f m)" % [who[0], low])
		e.free()
	# drugi wilk: kopie pod deskami przy ciosie, potem węszy z nosem przy ziemi
	var e := _make(3)
	_go(e, 0.6)
	_claw(e, WolfMotion.Boards.LOW, 1, func(_w: bool) -> void: pass)
	var nose := {"sniff": -INF, "pitch": -INF, "paw": 0.0, "n": 0, "deep": INF, "wall": -INF}
	var got := _claw(e, WolfMotion.Boards.LOW, 4, func(_w: bool) -> void:
		nose.pitch = maxf(float(nose.pitch), _pitch(e))
		nose.deep = minf(float(nose.deep), _lowest(e))
		nose.wall = maxf(float(nose.wall), e.mouth_world().x - e.global_position.x - wall)
		if e._wolf.dig_w == 0.0:
			nose.n = int(nose.n) + 1
			nose.sniff = maxf(float(nose.sniff), e.mouth_world().y - e.global_position.y)
			for p in FRONT:
				nose.paw = maxf(float(nose.paw), absf(_paw(e, p))))
	_ok(float(nose.pitch) <= -5.0 and float(nose.sniff) <= 0.25 and float(nose.paw) <= 0.06 and int(nose.n) >= 50 and float(nose.deep) > -0.04 and float(nose.wall) <= 0.0,
			"drugi wilk: przód nisko (%.0f°), węszy %d klatek z pyskiem %.2f m nad ziemią i łapami na niej (%.3f m), nic w podłodze (%.3f m) ani w deskach" % [nose.pitch, nose.n, nose.sniff, nose.paw, nose.deep])
	var big := got.filter(func(ev: Dictionary) -> bool: return bool(ev.get("big", false)))
	_ok(big.size() == 4 and got.size() >= 8 and got.all(func(ev: Dictionary) -> bool: return bool(ev.get("low", false)) and (ev["at"] as Vector2).y > -5.0), "drugi wilk: kopie seriami (%d pociągnięć, %d ciosy), nisko" % [got.size(), big.size()])
	e.free()
