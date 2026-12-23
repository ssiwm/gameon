extends SceneTree
## Regresje akcji: odzyskanie fazy ze snapshotu, przerwanie, kontakt kilofa, stopy i mechanika części.
## godot --headless --path prototype -s tools/test_combat_motion.gd
const Char3D := preload("res://scripts/char3d.gd")
const CharClips := preload("res://scripts/char_clips.gd")
const Motion := preload("res://scripts/weapon_motion.gd")
const LOOKS := ["male_scav", "female_scav", "male_hazmat", "female_hazmat", "male_medic", "female_medic"]
var c: Char3D
var ran := false
var failed := 0
var total := 0
var worst_aim := 0.0
var worst_floor := 0.0
var worst_foot := 0.0
var foot_at := ""

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
		if failed <= 20:
			print("FAIL combat: ", label)

func _initialize() -> void:
	c = Char3D.new()
	root.add_child(c)
	check("model MPFB", c.setup("male_scav", "kilof"))
	c._set_on_screen(true)

func clocks() -> void:
	for fps in [30, 60, 120]:
		var clock := Motion.new()
		var action := Vector4i(1, Motion.MELEE, 11, 0)
		clock.sample(action, Vector2(0.9, 0.18), 0.0)
		check("snapshot zaczyna w bieżącej fazie", is_equal_approx(clock.phase, 0.2))
		var previous := clock.phase
		for i in fps:
			clock.sample(action, Vector2(0.9, 0.18), 1.0 / float(fps)) # powtórki i brak nowych pakietów
			check("faza rośnie mimo zgubionych pakietów", clock.phase >= previous)
			previous = clock.phase
		check("nie zapętla skończonego ciosu", is_equal_approx(clock.phase, 1.0))
		clock.sample(Vector4i(2, Motion.RELOAD, 0, Motion.ROUND), Vector2(0.4, 0.0), 0.0)
		check("nowy nabój zaczyna nowy cykl", clock.started and is_zero_approx(clock.phase))
		clock.sample(Vector4i(2, Motion.NONE, 0, 0), Vector2.ZERO, 0.0)
		clock.sample(Vector4i(2, Motion.RELOAD, 0, 0), Vector2(0.4, 0.2), 0.0)
		check("pakiet nie wznawia przerwanej akcji", clock.phase < 0.0)
		clock.sample(action, Vector2(0.9, 0.5), 0.0)
		check("stara akcja jest odrzucona", clock.phase < 0.0)
	for key in Motion.RECOIL:
		var peak := 0.0
		for i in 121:
			peak = maxf(peak, Motion.recoil_at(key, float(i) / 120.0).x)
		check("odrzut bez teleportacji >5 cm " + key, peak > 0.0 and peak <= 0.05)
		check("odrzut wygasa " + key, Motion.recoil_at(key, 0.6).length() < 0.0001)

class Shooter extends Node:
	var weapon := 9
	var kit := Vector3i(9, 0, 1)

## Bełty w kuszy innego gracza: strzał dociera przed migawką końca ładowania, razem z nią albo po niej.
func bolts() -> void:
	var view: GDScript = load("res://scripts/weapon_view.gd")
	var p := Shooter.new()
	for shot in [83, 88, 90, 92]:
		var b: RefCounted = view.Bolts.new()
		var clock := Motion.new()
		var seen := []
		for i in 96:
			clock.sample(Vector4i(1, Motion.RELOAD, 9, Motion.EMPTY) if i <= 90 else Vector4i(2, Motion.NONE, 9, 0), Vector2(1.5, i / 60.0), 0.0)
			if i == shot:
				b.shot(0)
			seen.append(b.step(p, clock, 0))
		check("kusza pusta w ładowaniu i po strzale w klatce %d: %s" % [shot, str(seen.slice(80))], seen[80] == 0 and seen.slice(shot).max() == 0)
		clock.sample(Vector4i(3, Motion.RELOAD, 9, Motion.EMPTY), Vector2(1.5, 1.5), 0.0)
		b.step(p, clock, 0)
		clock.sample(Vector4i(4, Motion.NONE, 9, 0), Vector2.ZERO, 0.0)
		check("następne ładowanie uzupełnia bełt", b.step(p, clock, 0) == 1)
	p.free()

## Dłoń zdjęta z broni układa się tak samo bez względu na to, co postać trzymała. W podciąganiu wolna jest tylko lewa.
func free_hands() -> void:
	for look in ["male_scav", "male_hazmat", "female_medic"]:
		var pair := []
		for gun in ["m83", "ciegno6"]:
			var p := Char3D.new()
			p.life_seed = 7
			root.add_child(p)
			p.setup(look, gun)
			p._set_on_screen(true)
			pair.append(p)
		for kind in ["barricade", "generator", "revive", "heal_ally", "defib", "push", "pump", "mantle"]:
			var worst := 0.0
			for face in [1.0, -1.0]:
				for i in 100:
					var on := i >= 25
					for p in pair:
						p.work_kind = kind if on else ""
						p.work_dx = 0.55
						p.mantle_h = 1.35 if on and kind == "mantle" else NAN
						p.pump = 1.0 if on and kind == "pump" else 0.0
						p.pump_hand = Vector2(0.52 * face, 0.95)
						var anim: String = {"push": "push", "pump": "idle", "mantle": "jump", "barricade": "work", "generator": "work"}.get(kind, "revive")
						p.update(1.0 / 60.0, anim if on else "idle", face, Vector2(face, 0.0), 30.0 if on and kind == "push" else 0.0, not on or not kind in ["push", "pump"])
					if i >= 60:
						for hand in ["LeftHand"] if kind == "mantle" else ["LeftHand", "RightHand"]:
							worst = maxf(worst, rad_to_deg(pair[0]._gp(pair[0]._b[hand]).basis.get_rotation_quaternion().angle_to(pair[1]._gp(pair[1]._b[hand]).basis.get_rotation_quaternion())))
			check("%s %s: dłoń nie zależy od broni w ręku (%.1f°)" % [look, kind, worst], worst < 5.0)
		for p in pair:
			p.free()

func pickaxe() -> void:
	for look in LOOKS:
		c.set_look(look)
		for state in ["idle", "crouch"]:
			for degrees in [-80, -50, 0, 50, 85]:
				for face in [1.0, -1.0]:
					var angle := deg_to_rad(float(degrees))
					var aim := Vector2(cos(angle) * face, -sin(angle))
					c.swing_t = -1.0
					for i in 24:
						c.update(1.0 / 60.0, state, face, aim, 0.0)
					var feet := [c._gp(c._b["LeftFoot"]).origin, c._gp(c._b["RightFoot"]).origin]
					for i in 101:
						c.swing_t = float(i) / 100.0
						c.update(0.009, state, face, aim, 0.0)
						var head := c._gun.transform * (c._gun_info["muzzle"] as Vector3)
						worst_floor = maxf(worst_floor, maxf(-head.y, 0.0))
						for side_index in 2:
							var side := "Left" if side_index == 0 else "Right"
							var drift := absf(c._gp(c._b[side + "Foot"]).origin.y - (feet[side_index] as Vector3).y)
							if drift > worst_foot:
								worst_foot = drift
								foot_at = "%s %s %d %f u=%.2f hip=%s foot=%s base=%s clip=%s" % [look, state, degrees, face, c.swing_t, c._gp(c._b["Hips"]).origin, c._gp(c._b[side + "Foot"]).origin, feet[side_index], c._clip_foot[side].origin]
						if i == 45:
							var error := absf(rad_to_deg((c.muzzle_px - Vector2(0, -9)).angle_to(aim)))
							worst_aim = maxf(worst_aim, error)
		check("klip istnieje na " + look, c._combat_clip == "combat_chop")
	check("kilof mieści się w stożku trafienia", worst_aim <= 50.0)
	check("głowica nie przechodzi pod podłoże", worst_floor < 0.005)
	check("nogi amortyzują z zachowaniem wysokości stóp", worst_foot < 0.01)
	var slide: Array = Char3D._combat_motion.chop.slide.map(func(k: Array) -> float: return k[1])
	check("prowadząca dłoń przesuwa się po trzonku", slide.max() - slide.min() > 0.1)

func parts() -> void:
	c.set_look("male_scav")
	c.set_gun("m83")
	c.swing_t = -1.0
	c.reload_t = -1.0
	for i in 24:
		c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT, 0.0)
	var mags := c._gun.find_children("*__mag", "Node3D", true, false)
	check("magazynek wydzielony", not mags.is_empty())
	if mags.is_empty():
		return
	var mag: Node3D = mags[0]
	var rest := mag.transform
	c.reload_t = 0.48
	c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT, 0.0)
	check("magazynek podąża za dłonią", mag.position.distance_to(rest.origin) > 0.05)
	c.reload_t = -1.0
	c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT, 0.0)
	check("przerwanie przywraca mocowanie magazynka", mag.transform.is_equal_approx(rest))
	c.set_gun("srut8")
	var pumps := c._gun.find_children("*__pump", "Node3D", true, false)
	check("ruchoma pompka jest oddzielona od lufy", not pumps.is_empty())
	if not pumps.is_empty():
		var pump: Node3D = pumps[0]
		var origin := pump.position
		c.cycle_t = 0.42
		c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT, 0.0)
		check("pompka cofa się z dłonią o 17 cm", absf(pump.position.x - origin.x + 0.17) < 0.001)

## Broń na plecach, gdy ręce prowadzi klip (pchanie skrzyni): ruchome części w spoczynku, także broni podpiętej już w trakcie i tuż po strzale.
func stored_parts() -> void:
	c.set_gun("p64")
	c.reload_t = -1.0
	c.cycle_t = -1.0
	for i in 40:
		c.update(1.0 / 60.0, "push", 1.0, Vector2.RIGHT, 20.0)
	c.bow.rounds = 1
	c.set_gun("ciegno6")
	for i in 5:
		c.update(1.0 / 60.0, "push", 1.0, Vector2.RIGHT, 20.0)
	var pp = c._parts_pose
	var longest: float = pp._band_links.map(func(n: Node3D) -> float: return n.transform.basis.y.length() if n.visible else 0.0).max()
	check("kusza wzięta w trakcie pchania ma gumy na miejscu (%.2f m, zwisające widoczne: %s)" % [longest, pp._band_rubber.visible], c._gun.visible and longest > 0.1 and longest < 0.7 and not pp._band_rubber.visible)
	c.set_gun("srut8")
	for i in 40:
		c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT, 0.0)
	var pump := c._gun.find_children("*__pump", "Node3D", true, false)[0] as Node3D
	var x := pump.position.x
	for i in 60:
		c.cycle_t = 0.42
		c.update(1.0 / 60.0, "push", 1.0, Vector2.RIGHT, 20.0)
	check("pompka broni na plecach nie zostaje cofnięta (%.3f m)" % (pump.position.x - x), absf(pump.position.x - x) < 0.001)
	c.cycle_t = -1.0

## Przerwane przeładowanie: głowa wraca do celu ruchem, a nie w jednej klatce.
func head_back() -> void:
	for gun in ["ciegno6", "m83"]:
		c.set_gun(gun)
		c.bow.rounds = 0
		for i in 30:
			c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT, 0.0)
		for i in 60:
			c.reload_t = i / 90.0
			c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT, 0.0)
		c.reload_t = -1.0
		var worst := 0.0
		var was: Quaternion = c._gp(c._b["Head"]).basis.get_rotation_quaternion()
		for i in 20:
			c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT, 0.0)
			var now: Quaternion = c._gp(c._b["Head"]).basis.get_rotation_quaternion()
			worst = maxf(worst, rad_to_deg(now.angle_to(was)))
			was = now
		check("%s: głowa po przerwanym przeładowaniu bez przeskoku (%.0f° na klatkę)" % [gun, worst], worst < 12.0)

## Celowanie w biegu i w kucki: prawa dłoń, chwyt i komora mijają głowę co najmniej 15 cm od środka twarzy, a stopka kolby zostaje przy barku.
## W brodzeniu (WADE m wody) broń unosi się, ale stopka nie wychodzi nad bark.
const WADE := 0.34
func face_clear() -> void:
	for look in ["female_scav", "female_medic", "male_scav", "male_medic"]:
		var p := Char3D.new()
		p.life_seed = 77
		root.add_child(p)
		p.setup(look, "m83")
		p._set_on_screen(true)
		var knuckle := p._sk.find_bone("mixamorig_RightHandMiddle1")
		for gun in ["m83", "srut8", "sokol6"]:
			p.set_gun(gun)
			for gait in [["run", 95.0, false, 0.0], ["run", 75.0, true, 0.0], ["crouch_walk", 45.0, false, 0.0], ["crouch", 0.0, false, 0.0], ["run", 58.0, false, WADE], ["run", 50.0, true, WADE]]:
				p.back_run = gait[2]
				p.wade_depth = gait[3]
				for face in [1.0, -1.0]:
					var near := INF
					var at := 0
					var gap := 0.0
					var gap_at := 0
					var over := -INF
					var over_at := 0
					for degrees in [-20, 0, 20, 35, 50]:
						for i in 40:
							p.update(1.0 / 30.0, gait[0], face, Vector2.from_angle(-deg_to_rad(degrees)) * Vector2(face, 1.0), gait[1])
							if i < 16:
								continue
							var head: Vector3 = p._gp(p._b["Head"]) * Vector3(0.0, 0.11, 0.02)
							for v: Vector3 in [p._gp(p._b["RightHand"]).origin, p._gp(knuckle).origin, p._gun.transform.origin, p._gun.transform * Vector3(0.16, 0.0, 0.0)]:
								if v.distance_to(head) < near:
									near = v.distance_to(head)
									at = degrees
							var butt: Vector3 = p._gun.transform * Vector3(float(p._gun_info["butt"]), 0.0, 0.0) - p._gp(p._b["RightArm"]).origin
							if butt.dot(p._gun.transform.basis.x) > gap:
								gap = butt.dot(p._gun.transform.basis.x)
								gap_at = degrees
							if butt.dot(p._gun.transform.basis.y) > over:
								over = butt.dot(p._gun.transform.basis.y)
								over_at = degrees
					var name := "%s %s %s%s %+d" % [look, gun, gait[0], " tyłem" if gait[2] else (" w wodzie" if gait[3] > 0.0 else ""), int(face)]
					check("%s: dłoń i komora obok głowy (%.1f cm przy %d°)" % [name, near * 100.0, at], near > 0.15)
					check("%s: stopka przy barku (%.1f cm przy %d°)" % [name, gap * 100.0, gap_at], gap < 0.05)
					check("%s: stopka nad barkiem (%.1f cm przy %d°)" % [name, over * 100.0, over_at], over < 0.06)
		p.free()

## Warkocz stojącej w miejscu postaci nie drży: koniec nie zawraca co klatkę o więcej niż 2 mm.
func braid_still() -> void:
	for look in ["female_medic", "female_scav"]:
		for face in [1.0, -1.0]:
			var p := Char3D.new()
			p.life_seed = 77
			root.add_child(p)
			p.setup(look, "m83")
			p._set_on_screen(true)
			var bad := []
			for fps in [30, 60]:
				for degrees in [-58, -52, -46, 0]:
					var aim := Vector2.from_angle(-deg_to_rad(degrees)) * Vector2(face, 1.0)
					var turns := 0
					var was := Vector3.ZERO
					var way := Vector3.ZERO
					for i in 72:
						p.update(1.0 / fps, "crouch", face, aim, 0.0)
						var tip: Vector3 = p._gp(p._braid[0][0]).origin
						for k in 3:
							tip += p._braid_line[k] * float(p._braid[k][2])
						if i > 40:
							turns += int((tip - was).dot(way) < 0.0 and (tip - was).length() > 0.002)
						way = tip - was
						was = tip
					if turns > 5:
						bad.append("%d° przy %d kl./s" % [degrees, fps])
			check("%s %+d: warkocz w kucki nie drży (%s)" % [look, int(face), ", ".join(bad)], bad.is_empty())
			p.free()

func _process(_delta: float) -> bool:
	if ran:
		return true
	ran = true
	clocks()
	bolts()
	free_hands()
	pickaxe()
	parts()
	stored_parts()
	head_back()
	face_clear()
	braid_still()
	print("FOOT ", foot_at)
	print("COMBAT max aim %.3f deg, floor penetration %.5f m, foot drift %.5f m" % [worst_aim, worst_floor, worst_foot])
	print("PASS combat motion (%d checks)" % total if failed == 0 else "FAIL combat motion (%d/%d failed)" % [failed, total])
	quit(0 if failed == 0 else 1)
	return true
