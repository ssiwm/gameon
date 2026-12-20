extends SceneTree
## Chód Trzoska w widoku 3D (enemy3d.gd: `QUAD_GAIT_PX`, `QUAD_GAIT_FADE`, długość kroku): stęp i galop mają inną kolejność stawiania
## łap, więc ich mieszanka w tej samej fazie daje łapę machającą 3–4 razy na cykl („przebieranie” w błocie, wodzie, oleju).
## Sprawdza na modelu z klipami: prędkości z podłoży i poziomów trudności dają czysty galop, wataha krążąca w oczekiwaniu idzie stępem,
## zmiana prędkości przechodzi między chodami krótko i bez migotania wokół progu, przednie łapy zmieniają kierunek najwyżej 2 razy na cykl,
## tempo galopu w błocie blisko tempa klipu, a na suchym gruncie krok łapy klipu (`reference × cycle`, ENEMY_POLISH_PLAN.md E4; do 1.7.857 48 px).
##   godot --headless --path prototype -s tools/test_quad_gait.gd     → ostatni wiersz: [QUAD-GAIT] PASS / FAIL

const Enemy3D := preload("res://scripts/enemy3d.gd")
const DT := 1.0 / 60.0
const PAWS := ["tripo__0_Left_Limb_4", "tripo__0_Right_Limb_4", "tripo__1_Left_Limb_4", "tripo__1_Right_Limb_4"]

var _fails := 0
var _e: Node3D
var _done := false


func _check(name: String, ok: bool) -> void:
	print("[QUAD-GAIT] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


## Bieg przez `secs` s z prędkością z `speed_at(t)` (px/s). Zwraca: ułamek klatek z mieszanką chodów (0,02 < waga galopu < 0,98)
## po `settle` s, końcową wagę galopu, liczbę zmian chodu, cykle / s, najwięcej zmian kierunku przedniej łapy na cykl i najdłuższy
## ciąg klatek z mieszanką (s).
func _run(speed_at: Callable, secs: float, settle := 0.6) -> Dictionary:
	var sk: Skeleton3D = _e.get("_sk")
	var t := 0.0
	var mixed := 0
	var counted := 0
	var flips := 0
	var last_on: bool = _e.get("_gallop_on")
	var ph0 := 0.0
	var run_mix := 0.0
	var max_mix := 0.0
	var paw := {}
	for p in PAWS:
		paw[p] = []
	while t < secs:
		var v: float = speed_at.call(t)
		_e.pose(DT, "run", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, v, v * DT)
		t += DT
		var gw: float = _e.get("_gallop_w")
		var on: bool = _e.get("_gallop_on")
		if on != last_on:
			flips += 1
			last_on = on
		var is_mix := gw > 0.02 and gw < 0.98
		run_mix = run_mix + DT if is_mix else 0.0
		max_mix = maxf(max_mix, run_mix)
		if t >= settle:
			if counted == 0:
				ph0 = float(_e.get("_phase"))
			counted += 1
			mixed += 1 if is_mix else 0
			sk.force_update_all_bone_transforms()
			for p in PAWS:
				paw[p].append(sk.get_bone_global_pose(sk.find_bone(p)).origin.z)
	var cycles := (float(_e.get("_phase")) - ph0) / TAU
	var worst := 0.0
	for p in PAWS.slice(0, 2):                  # przednie łapy — w mieszance to one „przebierały”
		worst = maxf(worst, _reversals(paw[p]) / maxf(cycles, 0.001))
	return {"mixed": float(mixed) / maxf(counted, 1), "gw": float(_e.get("_gallop_w")), "flips": flips,
			"hz": cycles / maxf(secs - settle, 0.001), "rev": worst, "max_mix": max_mix}


## Zmiany kierunku ruchu przód–tył (histereza 5% zakresu).
func _reversals(xs: Array) -> float:
	if xs.size() < 3:
		return 0.0
	var lo := INF
	var hi := -INF
	for x in xs:
		lo = minf(lo, x)
		hi = maxf(hi, x)
	var h := 0.05 * (hi - lo)
	var rev := 0
	var dir := 0
	var anchor: float = xs[0]
	for x in xs:
		if dir >= 0 and x < anchor - h:
			rev += 1 if dir > 0 else 0
			dir = -1
			anchor = x
		elif dir <= 0 and x > anchor + h:
			rev += 1 if dir < 0 else 0
			dir = 1
			anchor = x
		elif (dir > 0 and x > anchor) or (dir < 0 and x < anchor):
			anchor = x
	return float(rev)


func _fresh() -> void:
	if _e != null:
		_e.queue_free()
	_e = (Enemy3D as Script).new()
	get_root().add_child(_e)
	if not _e.setup("trzosek"):
		_check("setup(trzosek)", false)


func _process(_d: float) -> bool:
	if _done:
		return true
	_done = true
	_fresh()
	if _e.get("_sk") == null or not _e.call("_qhas", "gallop"):
		_check("model Trzoska z klipami walk / gallop", false)
		print("[QUAD-GAIT] FAIL (%d)" % _fails)
		return true
	var ref := 88.0
	var gallop_hz: float = 1.0 / float((_e.get("_ap") as AnimationPlayer).get_animation("gallop").length)
	# podłoża (surfaces.gd: błoto 0,58, woda 0,72, olej 0,9) × poziom trudności (difficulty.gd: 0,85 / 1,0 / 1,15)
	for diff in [["EASY", 0.85], ["NORMAL", 1.0], ["HARD", 1.15]]:
		for surf in [["grunt", 1.0], ["olej", 0.9], ["woda", 0.72], ["błoto", 0.58]]:
			var v: float = ref * float(diff[1]) * float(surf[1])
			_fresh()
			var r := _run(func(_t): return v, 3.0)
			_check("%s %s (%.0f px/s): czysty galop (waga %.2f, mieszanka %.0f%% klatek), przednie łapy %.1f zmian kierunku / cykl" % [diff[0], surf[0], v, r["gw"], 100.0 * r["mixed"], r["rev"]],
					r["gw"] > 0.98 and r["mixed"] == 0.0 and r["rev"] <= 2.2)
			if surf[0] == "błoto":
				# górna granica 1,4: z krokiem łapy klipu (E4) HARD w błocie (59 px/s) biegnie 1,3 × tempa klipu
				_check("%s błoto: tempo galopu %.2f cykli/s = %.2f × klipu (0,6–1,4)" % [diff[0], r["hz"], r["hz"] / gallop_hz],
						r["hz"] / gallop_hz >= 0.6 and r["hz"] / gallop_hz <= 1.4)
	# suchy grunt na NORMAL: krok łapy klipu (E4: 88 × 0,33 = 29 px na cykl; do 1.7.857 48,4 px i 59% poślizgu łap)
	_fresh()
	var dry := _run(func(_t): return ref, 3.0)
	var cycle_px: float = ref * float(Enemy3D.SPEC["trzosek"].cycle)
	_check("grunt NORMAL: %.2f cykli/s (88 / %.1f px = %.2f)" % [dry["hz"], cycle_px, ref / cycle_px], absf(dry["hz"] - ref / cycle_px) < 0.03)
	# wataha krążąca w oczekiwaniu (enemy_pack.gd `_hover`: ±0,2 × prędkość, do 1.7.912 ±0,3; sinus) — stęp, bez skoków do galopu
	_fresh()
	var hover := _run(func(t): return absf(sin(t * 4.0)) * ref * 0.3 * 0.75, 4.0)      # okno 0,1 s ścina szczyty sinusa
	_check("krążenie watahy (≤ 20 px/s): stęp (waga galopu %.2f), %d zmian chodu, przednie łapy %.1f zmian kierunku / cykl" % [hover["gw"], hover["flips"], hover["rev"]],
			hover["gw"] < 0.02 and hover["flips"] == 0 and hover["rev"] <= 2.6)
	# drganie prędkości wokół progu — histereza nie przełącza chodu co chwilę
	_fresh()
	var near := _run(func(t): return 22.0 + 3.5 * sin(t * 17.0), 3.0)
	_check("prędkość 22 ± 3,5 px/s (między progami): %d zmian chodu, mieszanka %.0f%% klatek" % [near["flips"], 100.0 * near["mixed"]],
			near["flips"] == 0 and near["mixed"] == 0.0)
	# hamowanie z galopu do stępu i z powrotem: przejście krótkie (zmiany chodu: start → galop, galop → stęp, stęp → galop)
	_fresh()
	var sweep := _run(func(t): return ref * clampf(absf(t - 3.0) / 3.0, 0.1, 1.0), 6.0, 0.1)
	_check("88 → 9 → 88 px/s: %d zmiany chodu, najdłuższa mieszanka %.2f s (≤ 0,2), w mieszance %.0f%% klatek" % [sweep["flips"], sweep["max_mix"], 100.0 * sweep["mixed"]],
			sweep["flips"] == 3 and sweep["max_mix"] <= 0.2 and sweep["mixed"] < 0.08)
	_clip_fixes()
	_anchor_steps()
	print("[QUAD-GAIT] %s (%d)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	return true


## Klipy z `retarget_quad.py` po `_fix_quad_clips` (ENEMY_POLISH_PLAN.md E4): pętla stępu i galopu domknięta — długość to całe odstępy
## kluczy, a palce tylnych łap nie przeskakują na szwie (Δ² na 1/480 cyklu w skali szkieletu: z szwem 0,048 / 0,106 m, bez 0,004 / 0,009);
## ramię (`Limb_1`) przednich łap bez skrętu > 90° wokół osi do łokcia w żadnym kluczu żadnego klipu (do 1.7.857 skręt o 180° w 6 klipach).
func _clip_fixes() -> void:
	_fresh()
	var ap: AnimationPlayer = _e.get("_ap")
	var sk: Skeleton3D = _e.get("_sk")
	for clip in ["walk", "gallop"]:
		var a := ap.get_animation(clip)
		var keys := a.length / a.step
		var hist := []
		for i in 482:
			_e.call("_mix_quad", _e.call("_sample_quad", fposmod(float(i) / 480.0, 1.0) * a.length, clip), 1.0)
			sk.force_update_all_bone_transforms()
			hist.append([sk.get_bone_global_pose(sk.find_bone(PAWS[2])).origin, sk.get_bone_global_pose(sk.find_bone(PAWS[3])).origin])
		var worst := 0.0
		for i in range(1, 481):
			for j in 2:
				worst = maxf(worst, ((hist[i + 1][j] as Vector3) - 2.0 * (hist[i][j] as Vector3) + (hist[i - 1][j] as Vector3)).length())
		_check("%s: pętla %.4f s = %.2f odstępu kluczy, tylne łapy maks. Δ² %.4f m na 1/480 cyklu (≤ 0,02)" % [clip, a.length, keys, worst],
				absf(keys - roundf(keys)) < 0.01 and worst <= 0.02)
	var twisted: Array[String] = []
	for clip in ap.get_animation_list():
		var a := ap.get_animation(clip)
		for side in ["Left", "Right"]:
			var bone := sk.find_bone("tripo__0_%s_Limb_1" % side)
			var axis := sk.get_bone_rest(sk.find_bone("tripo__0_%s_Limb_2" % side)).origin.normalized()
			var rest_q := sk.get_bone_rest(bone).basis.get_rotation_quaternion()
			for tr in a.get_track_count():
				if a.track_get_type(tr) != Animation.TYPE_ROTATION_3D or String(a.track_get_path(tr)).get_slice(":", 1) != sk.get_bone_name(bone):
					continue
				for k in a.track_get_key_count(tr):
					var d: Quaternion = rest_q.inverse() * (a.track_get_key_value(tr, k) as Quaternion)
					if absf(rad_to_deg(2.0 * atan2(Vector3(d.x, d.y, d.z).dot(axis), d.w))) > 90.0:
						twisted.append("%s/%s" % [clip, side])
						break
	_check("ramię przednich łap bez skrętu > 90° w kluczach klipów (skręcone: %s)" % (", ".join(twisted) if not twisted.is_empty() else "brak"), twisted.is_empty())


## Kotwice łap w ustalonym stępie (15 px/s) i galopie (88 px/s), model jedzie w świecie jak w `gait_slip_all`, trzy ziarna osobnika
## (`life_seed`: oddech i tiki zmieniają wysokość łap, więc moment zwolnienia kotwicy): łapa w `_foot_locks` w trzech kolejnych klatkach
## bez skoku — druga różnica położenia w świecie ≤ 6 cm. Zakotwiczona łapa może sunąć za torem klipu (luz QUAD_LOCK_SLACK) ruchem
## jednostajnym; skok to szpilka: do 1.7.857 kotwica przeskakiwała po 0,32 m dryfu o 35–37 cm, a przestawianie kotwicy na grunt przy
## zmianie wysokości podeszwy o > 2 cm przenosiło zebrany luz 8 cm.
func _anchor_steps() -> void:
	for v in [15.0, 88.0]:
		var worst := 0.0
		var triples := 0
		for seed in [11, 12, 13]:
			if _e != null:
				_e.queue_free()
			_e = (Enemy3D as Script).new()
			_e.set("life_seed", seed)
			get_root().add_child(_e)
			_e.setup("trzosek")
			var sk: Skeleton3D = _e.get("_sk")
			var hist := {}
			for f in 240:
				_e.position.x += v * Enemy3D.PX * DT
				_e.motion_context({"grounded": true})
				_e.pose(DT, "run", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, v, v * DT)
				if f < 60:
					continue
				sk.force_update_all_bone_transforms()
				var locks: Dictionary = _e.get("_foot_locks")
				for key in _e.get("_q_limbs"):
					if not hist.has(key):
						hist[key] = []
					var paw: Vector3 = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(String(key) + "_Limb_4")).origin
					(hist[key] as Array).append(paw if locks.has(key) else Vector3.INF)
			for key in hist:
				var pts: Array = hist[key]
				for k in range(1, pts.size() - 1):
					if pts[k - 1] == Vector3.INF or pts[k] == Vector3.INF or pts[k + 1] == Vector3.INF:
						continue
					worst = maxf(worst, ((pts[k + 1] as Vector3) - 2.0 * (pts[k] as Vector3) + (pts[k - 1] as Vector3)).length())
					triples += 1
		_check("%.0f px/s: zakotwiczona łapa bez skoku — maks. druga różnica %.3f m (≤ 0,06; %d trójek klatek, ziarna 11–13)" % [v, worst, triples],
				worst <= 0.06 and triples > 60)
