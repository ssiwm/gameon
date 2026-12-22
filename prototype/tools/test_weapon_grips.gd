extends SceneTree
## Kontakt dłoni i anatomia ramion w proceduralnych pozach TPP, w tym skrajne kąty, zwrot, przeładowanie i kilof.
## Łokcie przy celowaniu w górę (0–85°): przed potylicą (nie za głową) i bez przeskoku między klatkami przy przeciąganiu celownika.
## godot --headless --path prototype -s tools/test_weapon_grips.gd → PASS
## `-- --looks=male_scav,female_medic`: tylko te modele (szybki przebieg przy pracy nad jednym modelem; CI sprawdza wszystkie).
class GripChar extends "res://scripts/char3d.gd":
	var targets := {}
	func _arm_ik(side: String, target: Vector3, pole: Vector3) -> void:
		targets[side] = target
		super._arm_ik(side, target, pole)

const LOOKS := ["male_scav", "female_scav", "male_hazmat", "female_hazmat", "male_medic", "female_medic"]
const GUNS := ["m83", "spread12", "p64", "srut8", "lr7", "hkm9", "gniew4", "sokol6", "widmo1", "ciegno6", "maczeta", "kilof"]
const AIMS := [-80, -50, 0, 50, 65, 75, 85]
const ELBOW_STEEP_DEG := 60.0               ## od tego kąta głowa leży na drodze ramienia (niżej łokieć za głową jest z boku, przy policzku)
const ELBOW_BACK_M := 0.12                   ## łokieć najwyżej tyle za środkiem głowy (potylica), mierzone wzdłuż przodu postaci
const TWIST_SEG_DEG := 60.0                ## A5: skręt na odcinek ręki (łokieć, przedramię, nadgarstek) — więcej zwija siatkę jak cukierek
const ELBOW_STEP_M := 0.05                   ## przeciąganie celownika ~3°/kl.: łokieć bez przeskoku (od 1.7.711 do ~0,03 m; przed 1.7.710 skok o ~0,43 m przy 50–70°, potem 0,12 m od skokowego cofania broni i kierunku łokcia)
const GAIT_ELBOW_STEP_M := 0.10              ## bieg, cofanie i marsz w kucaniu: ruch łokcia względem barku w jednej klatce (do 1.7.943 bieg z M-83 dawał 0,45 m)
const GAIT_ELBOW_UP_M := 0.08                ## łokieć najwyżej tyle nad barkiem przy poziomym celowaniu („skrzydło” nad ramieniem)
var c: GripChar
var life_seed := 7                ## ziarno oddechu postaci; `-- --life-seed=N` sprawdza inne fazy
var failures := 0
var samples := 0
var worst := {}
var ran := false
var looks: Array = LOOKS.duplicate()

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--looks="):
			looks = Array(a.trim_prefix("--looks=").split(","))
		elif a.begins_with("--life-seed="):
			life_seed = int(a.trim_prefix("--life-seed="))
	c = GripChar.new()
	# stałe ziarno oddechu (char3d.gd `life_seed`): bez niego IdleLife brał id obiektu, które zależy od liczby wcześniej utworzonych obiektów —
	# niezwiązana zmiana (wiersz tłumaczeń, nowy skrypt) przesuwała fazę oddechu i zmieniała wynik progu skoku broni przy zwrocie (1.7.737)
	c.life_seed = life_seed
	root.add_child(c)
	if not c.setup("male_scav", "m83"):
		quit(1)
	c._set_on_screen(true)

func check(value: float, limit: float, kind: String, at: String) -> void:
	if value > float(worst.get(kind, [0.0, ""])[0]):
		worst[kind] = [value, at]
	if not is_finite(value) or value > limit:
		failures += 1
		if failures <= 15:
			print("FAIL %s %.5f > %.5f: %s" % [kind, value, limit, at])

func sample(at: String, up := false) -> void:
	var head := c._gp(c._b["Head"]).origin
	for side in c.targets:
		var arm := c._gp(c._b[side + "Arm"]).origin
		var elbow := c._gp(c._b[side + "ForeArm"]).origin
		var hand := c._gp(c._b[side + "Hand"])
		var label: String = at + " " + side
		check(hand.origin.distance_to(c.targets[side]), 0.005, "wrist_gap_m", label)
		check(absf(arm.distance_to(elbow) - c._arm_len[side][0]), 0.0005, "upper_length_error_m", label)
		check(absf(elbow.distance_to(hand.origin) - c._arm_len[side][1]), 0.0005, "forearm_length_error_m", label)
		if side == "Right" or c._gun_key != "maczeta":
			var axes: Basis = hand.basis * (c._hand[side]["fix"] as Basis).inverse()
			check(rad_to_deg((hand.origin - elbow).angle_to(axes.x)), 90.0, "wrist_flex_deg", label)
			check(rad_to_deg((elbow - arm).angle_to(hand.origin - elbow)), 146.0, "elbow_bend_deg", label)
		check(forearm_twist(side), TWIST_SEG_DEG + 0.01, "forearm_twist_deg", label)   # char3d.gd dzieli skręt dokładnie do 60° — margines na odczyt z kwaternionów
		# celowanie w górę bronią palną (bez przeładowania i repetowania): łokieć nie wchodzi za głowę (+x szkieletu = przód postaci);
		# w dół łokieć za głową jest naturalny — dłoń nisko, tułów pochylony
		if up and c._gun_key not in ["maczeta", "kilof"]:
			check(maxf(0.0, head.x - ELBOW_BACK_M - elbow.x), 0.0, "elbow_behind_head_m", label)
		samples += 1

## Skręt kości wokół własnej osi (+Y Mixamo) względem jej pozy spoczynkowej u rodzica (°, ze znakiem).
## Skręt kości względem spoczynku wokół osi Y (Mixamo: wzdłuż kości) — łokieć i środek wokół własnej osi przedramienia, nadgarstek (dłoń)
## wokół osi przedramienia (`in_parent`: pronacja), jak liczy char3d.gd `_bone_twist`; przy zgiętym nadgarstku oś dłoni odchodzi od przedramienia.
func twist_deg(bone: int, in_parent := false) -> float:
	if bone < 0:
		return 0.0
	return rad_to_deg(c._bone_twist(bone, in_parent))

## A5: skręt na każdym odcinku przedramienia — łokieć (ForeArm do Arm), połowa przedramienia (ForeArmTwist, jeśli jest)
## i nadgarstek (Hand do tego, co go niesie w siatce: kość skrętu albo przedramię).
func forearm_twist(side: String) -> float:
	var tb: int = c._sk.find_bone(c.PRE + side + "ForeArmTwist")
	var mid := twist_deg(tb)
	var elbow := twist_deg(c._b[side + "ForeArm"])
	var wrist := wrapf(twist_deg(c._b[side + "Hand"], true) - mid, -180.0, 180.0)
	for part: Array in [["elbow", elbow], ["mid", mid], ["wrist", wrist]]:     # tylko do raportu (najgorszy odcinek osobno)
		if absf(float(part[1])) > float(worst.get("twist_" + String(part[0]), [0.0, ""])[0]):
			worst["twist_" + String(part[0])] = [absf(float(part[1])), side]
	return maxf(absf(elbow), maxf(absf(mid), absf(wrist)))

func reset_actions() -> void:
	c.reload_t = -1.0
	c.cycle_t = -1.0
	c.swing_t = -1.0
	c.gun_kick_px = 0.0
	c.recoil_px = 0.0
	c.targets.clear()

## Rzeczywisty przebieg klatek: sam kontakt w kilku pozach nie wykrywa przeskoku głębokości IK.
func continuity() -> void:
	for look in ["male_scav", "female_medic"]:
		if not look in looks:
			continue
		c.set_look(look)
		for gun in ["m83", "p64", "srut8", "hkm9", "kilof"]:
			c.set_gun(gun)
			for mode in ["sweep", "turn", "action"]:
				reset_actions()
				for i in 40:
					c.update(1.0 / 60.0, "crouch", 1.0, Vector2.RIGHT, 0.0)
				var previous := c._gun.position
				var prev_elbow := {}
				for i in 180:
					var u := float(i) / 179.0
					var angle := deg_to_rad(-80.0 + 165.0 * sin(u * PI)) if mode == "sweep" else 0.0
					var face := -1.0 if mode == "turn" and i >= 90 else 1.0
					if mode == "action":
						if gun == "kilof":
							c.swing_t = u
						else:
							c.reload_t = u
					c.update(1.0 / 60.0, "crouch", face, Vector2(cos(angle) * face, -sin(angle)), 0.0)
					var at := "%s %s %s frame=%d" % [look, gun, mode, i]
					if i > 20:
						check(c._gun.position.distance_to(previous), 0.12, "gun_frame_step_m", at)
					var up: bool = mode == "sweep" and angle >= 0.0
					sample(at, up and angle >= deg_to_rad(ELBOW_STEEP_DEG))
					if up and gun != "kilof":
						for side in c.targets:
							var el := c._gp(c._b[side + "ForeArm"]).origin
							if i > 20 and prev_elbow.has(side):
								check(el.distance_to(prev_elbow[side]), ELBOW_STEP_M, "elbow_frame_step_m", at + " " + side)
							prev_elbow[side] = el
					else:
						prev_elbow.clear()
					previous = c._gun.position

## Cały cykl biegu przy celowaniu w dół: pojedyncza próbka na przypadek trafia w fazę zależną od kolejności przypadków
## (przed 1.7.710 widmo1 −50° twarzą w lewo zginał nadgarstek do 94° przez pół cyklu, a próbka raz trafiała, raz nie).
func run_cycle() -> void:
	if not "male_scav" in looks:
		return
	c.set_look("male_scav")
	for gun in ["widmo1", "lr7", "hkm9"]:
		c.set_gun(gun)
		for face in [1.0, -1.0]:
			reset_actions()
			var angle := deg_to_rad(-50.0)
			var aim := Vector2(cos(angle) * face, -sin(angle))
			for i in 24:
				c.update(1.0 / 60.0, "run", face, aim, 95.0)
			for i in 40:                                         # 40 klatek przy 2 krokach/s = 1,33 cyklu
				c.update(1.0 / 60.0, "run", face, aim, 95.0)
				sample("male_scav %s run cycle -50° %+.0f frame=%d" % [gun, face, i])

## Łokieć przez pełny cykl chodu: dłoń na chwycie bywa dokładnie w poprzek ciała i tam dobór kierunku łokcia potrafił przeskoczyć na drugą
## stronę ręki. Skok jest widoczny dopiero między kolejnymi klatkami, więc próbki pojedynczych póz go nie łapią.
func gait() -> void:
	for look in ["male_scav", "female_medic"]:
		if not look in looks:
			continue
		c.set_look(look)
		for gun in ["p64", "m83", "spread12", "srut8", "gniew4", "ciegno6"]:
			c.set_gun(gun)
			for mode in ["run", "back", "crouch_walk", "crouch_back"]:
				for face in [1.0, -1.0]:
					reset_actions()
					c.back_run = mode.ends_with("back")
					var anim := "crouch_walk" if mode.begins_with("crouch") else "run"
					var previous := {}
					for i in 130:
						c.update(1.0 / 60.0, anim, face, Vector2(face, 0.0), 45.0 if anim == "crouch_walk" else 95.0)
						if i < 70:
							continue
						var at := "%s %s %s %+.0f frame=%d" % [look, gun, mode, face, i]
						for side in ["Right", "Left"]:
							var el := c._gp(c._b[side + "ForeArm"]).origin - c._gp(c._b[side + "Arm"]).origin
							if previous.has(side):
								check(el.distance_to(previous[side]), GAIT_ELBOW_STEP_M, "gait_elbow_step_m", at + " " + side)
							previous[side] = el
							if side == "Right":
								check(el.y, GAIT_ELBOW_UP_M, "gait_elbow_above_shoulder_m", at)
							samples += 1
	c.back_run = false

func _process(_dt: float) -> bool:
	if ran:
		return true
	ran = true
	for look in looks:
		c.set_look(look)
		for gun in GUNS:
			c.set_gun(gun)
			for anim in ["idle", "run", "crouch"]:
				for deg in AIMS:
					var angle := deg_to_rad(float(deg))
					for face in [1.0, -1.0]:
						reset_actions()
						var aim := Vector2(cos(angle) * face, -sin(angle))
						var at := "%s %s %s %d° %+.0f" % [look, gun, anim, deg, face]
						for i in 24:
							c.update(1.0 / 60.0, anim, face, aim, 95.0 if anim == "run" else 0.0)
						sample(at, deg >= ELBOW_STEEP_DEG)
						if anim == "run":
							continue
						for j in 21:
							var u := float(j) / 20.0
							if gun in ["maczeta", "kilof"]:
								c.swing_t = u
							else:
								c.reload_t = u
							c.update(1.0 / 60.0, anim, face, aim, 0.0)
							sample(at + " action=%.2f" % u)
						reset_actions()
						if gun in ["srut8", "ciegno6"]:
							for j in 21:
								c.cycle_t = float(j) / 20.0
								c.update(1.0 / 60.0, anim, face, aim, 0.0)
								sample(at + " cycle=%.2f" % c.cycle_t)
							reset_actions()
			# Cały obrót, a nie wyłącznie poza po zatrzymaniu twarzą w lewo.
			reset_actions()
			for i in 24:
				c.update(1.0 / 60.0, "idle", 1.0, Vector2.RIGHT, 0.0)
			for i in 12:
				c.update(1.0 / 60.0, "idle", -1.0, Vector2.LEFT, 0.0)
				sample("%s %s turn frame=%d" % [look, gun, i])
		print("GRIPS ", look, " samples=", samples)
	run_cycle()
	continuity()
	gait()
	for kind in worst:
		print("GRIPS max %s %.5f: %s" % [kind, worst[kind][0], worst[kind][1]])
	print("PASS weapon grips (%d hand samples)" % samples if failures == 0 else "FAIL weapon grips (%d failures)" % failures)
	quit(0 if failures == 0 else 1)
	return true
