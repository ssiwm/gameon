extends SceneTree
## Ślepiec: ruch modelu w widoku 3D (raport Slepiec-AAA etap 1, 1.7.990; enemy3d.gd SPEC `crash`, `gait_vary`, `backs`, `spring_caps`).
## Uderzenie w ścianę: ciało staje w kilku klatkach z dłońmi na murze, potem trzyma się za czaszkę na ugiętych nogach, nic nie wchodzi w podłogę ani
## w ścianę, a wyjście z ogłuszenia nie skacze. Szarża gra własną pozę (dłonie przed ciałem), nie szybszy marsz. Krok w tył od gracza cofa fazę kroku.
## Dwa Ślepce nie idą krok w krok. Łachman leży na plecach: odstaje od ich linii (mierzone skórą i kośćmi), nie sterczy i nie przechodzi na przód ciała,
## także po zderzeniu i zwrotach. Pion nie jest tu miarą: plecy są pochylone, więc pionowy płat wchodziłby w tułów.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_slepiec_motion.gd [-- --only=crash|windup|step|rag]     → ostatni wiersz: [SLEPIEC-MOTION] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const EnemyDefs := preload("res://scripts/enemy_defs.gd")
const Gait := preload("res://scripts/gait_speed.gd")
const Mind := preload("res://scripts/blind_motion.gd").Mind
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const BODY := 6.0                   ## px od osi ciała do lica ściany (połowa szerokości ciała)
const TOE := 0.167                  ## m świata od kości palców do czubków pazurów stopy
const CRASHES := 6
const SHOULDER := 0.68               ## część wysokości głowy z postoju, od której dłoń na ścianie jest „przy barkach”, nie przy brzuchu
const DOOR_T := 0.12                 ## s: tyle ciało jest dociśnięte do drzwi (enemy_blind.gd CRASH_HOLD); stopa z wykroku ma do odbicia wrócić przed ich lico
const RAGS := 5
const SPINE := ["Hips", "Spine", "Spine1", "Spine2", "Neck"]
var HOLD := 0.0                     ## s przy murze przed odbiciem (enemy_blind.gd CRASH_HOLD)
var NEAREST := 0.0                  ## px, w których staje przed graczem, oraz s dobiegu w zamachu (tamże)
var PRESS := 0.0
var BRAKE := 0.0
var _fails := 0

func _ok(cond: bool, msg: String) -> void:
	print("[SLEPIEC-MOTION] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(seed_no := 11) -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", seed_no)
	if not e.setup("slepiec"):
		_ok(false, "setup slepiec")
	return e

## Jedna klatka jak w view3d.gd `_sync_enemies`: `vx` px/s ze znakiem (dodatnia w prawo), `flip` — przodem w lewo.
func _step(e: Node3D, anim: String, vx := 0.0, sp := 0, flip := false) -> void:
	e.position.x += vx * PX * DT
	e.motion_context({"grounded": true, "rest": false, "alive": true, "mind": Mind.COIL if anim == "coil" else Mind.REST})
	e.pose(DT, "idle" if anim == "coil" else anim, flip, Color.WHITE, 0.0, 1, true, 0.0, sp, false, absf(vx), absf(vx) * DT)

func _go(e: Node3D, secs: float, anim: String, vx := 0.0, sp := 0, flip := false) -> void:
	for i in int(round(secs / DT)):
		_step(e, anim, vx, sp, flip)

func _bone(e: Node3D, name: String) -> Vector3:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var i: int = b[name] if b.has(name) else maxi(sk.find_bone(name), sk.find_bone("mixamorig_" + name))
	return sk.global_transform * sk.get_bone_global_pose(i).origin - e.global_position

func _lowest(e: Node3D) -> float:
	var low := INF
	for n in ["RightHand", "LeftHand", "RightFoot", "LeftFoot", "Head", "Hips"]:
		low = minf(low, _bone(e, n).y)
	return low

func _hands_x(e: Node3D) -> float:
	return (_bone(e, "RightHand").x + _bone(e, "LeftHand").x) * 0.5

func _initialize() -> void:
	Engine.max_fps = 60
	_run.call_deferred()

func _run() -> void:
	var c: Dictionary = (load("res://scripts/enemy_blind.gd") as GDScript).get_script_constant_map()
	HOLD = c["CRASH_HOLD"]
	NEAREST = c["NEAREST"]
	PRESS = c["PRESS"]
	BRAKE = c["BRAKE"]
	if _part("crash"):
		_crash()
		_crash(false, true)
		_crash(true)
	if _part("windup"):
		_to_windup()
		_melee()
		_start()
		_claws()
	if _part("run"):
		_run_gait()
		_skid()
		_skid_go()
	if _part("hits"):
		_hits()
	if _part("step"):
		_charge()
		_lane()
		_back()
		_pair()
	if _part("rag"):
		_rag_skin()
		await _rag()
	print("[SLEPIEC-MOTION] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

## `--only=crash|windup|step|rag`: sama ta część (można puścić je naraz). Bez flagi: wszystko.
func _part(name: String) -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			return a == "--only=" + name
	return true

## Jak daleko (px) przed oś ciała, w stronę `way`, sięgają pazury i przedramię (otoczka skóry po IK).
func _claw_reach(e: Node3D, side: String, way := 1.0) -> float:
	var real: Callable = e.wall
	e.wall = func(dir: float, _h0: float, _h1: float, limit: float) -> float: return 0.0 if dir * way > 0.0 else limit
	var shift := float(e.call("_wall_shift", side, (e.get("_b") as Dictionary)[side + "Hand"]))
	e.wall = real
	return maxf(-shift * way, 0.0)

## Szarża w mur w `CRASHES` fazach kroku, z sondą ściany jak w grze (`wall`). Ruch ciała jak w enemy_blind.gd: `CRASH_HOLD` s przy murze, potem odbicie.
## Mierzone od pierwszej klatki uderzenia, w układzie ciała (skok pozy) i świata (mur). `door` — drzwi i kraty: sonda `wall` zna tylko kafle, więc
## model wie o nich dopiero z uderzenia i stopa z wykroku ma `DOOR_T` s na cofnięcie się za ich lico. `left` — bieg w lewo. Dłonie mają być na licu
## na wysokości barków i głowy, zanim ciało się odbije: do rundy 2 krytyka były wtedy przy brzuchu, a prostowały się dopiero w odskoku.
func _crash(door := false, left := false) -> void:
	var what := "drzwi" if door else "mur po lewej" if left else "mur"
	var way := -1.0 if left else 1.0
	var flat := 99                 # klatek przed odbiciem, w których obie dłonie leżą na licu na wysokości barków
	var dur := float((EnemyDefs.DEFS["slepiec"]["lunge"] as Dictionary)["crash"])
	var full := 0.0                # s, po których poza ogłuszenia ma pełną wagę
	var touch := 0.0               # odstęp pazurów dalszej dłoni od lica muru (px) w chwili, w której są na nim obie
	var toes := -INF               # najgłębiej w murze (px): palce stóp z pazurami, głowa
	var claws := 0.0               # najgłębiej w murze (px): dłonie i przedramiona (otoczka skóry)
	var near := INF                # nadgarstek od kości głowy, gdy trzyma się za czaszkę (m)
	var far := 0.0
	var low := INF
	var dip := INF
	var jump := {}                 # kość → największy ruch w klatce (m)
	for k in CRASHES:
		var e := _make(11 + k)
		var cycle: float = e.get("_blind").run_cycle(float(e.call("_charge_step", "run")))      # bieg rusza zawsze od tej samej fazy, więc fazę uderzenia zmienia droga
		var face := 40.0 * PX * way    # lico muru w świecie
		e.wall = func(dir: float, _h0: float, _h1: float, limit: float) -> float:
			var d := (face - e.global_position.x) * way / PX
			return minf(d, limit) if dir * way > 0.0 and d > 0.0 and not door else limit
		_go(e, 0.5, "idle", 0.0, 0, left)
		var head0 := _bone(e, "Head").y
		e.position.x = face - (BODY + 2.8 * 24.0 + cycle * k / CRASHES) * PX * way
		var held := 0
		var was := {}
		var hit := INF
		var v := 0.0
		var best := INF
		for i in 200:
			var t := i * DT - hit
			if hit == INF and (face - e.position.x) * way <= (BODY + 168.0 * DT) * PX:
				e.position.x = face - BODY * PX * way
				hit = i * DT
				t = 0.0
			if t < 0.0:
				_step(e, "run", 168.0 * way, 0, left)
			elif t < dur:
				if t >= HOLD:
					v = -70.0 if v == 0.0 and t < HOLD + 0.03 else move_toward(v, 0.0, 420.0 * DT)
				_step(e, "idle", v * way, 4, left)
			else:
				_step(e, "idle", 0.0, 0, left)
			if t >= dur + 0.4:
				break
			for n: String in ["RightHand", "LeftHand", "Head", "RightFoot", "LeftFoot"]:
				var p := _bone(e, n)
				if was.has(n) and t >= 0.0:
					jump[n] = maxf(float(jump.get(n, 0.0)), p.distance_to(was[n]))
				was[n] = p
			if t < 0.0:
				continue
			if float((e.get("_w") as Dictionary).get("stun", 0.0)) <= 0.99 and t < 0.3:
				full = maxf(full, t + DT)
			for n: String in ["RightToeBase", "LeftToeBase", "Head"]:
				if door and t < DOOR_T:
					break
				toes = maxf(toes, ((e.global_position.x + _bone(e, n).x - face) * way + (TOE if n != "Head" else 0.0)) / PX)
			var gap := 0.0
			for side: String in ["Right", "Left"]:
				var ahead := (face - e.global_position.x) * way / PX - _claw_reach(e, side, way)
				claws = maxf(claws, -ahead) if not door or t >= DOOR_T else claws
				gap = maxf(gap, ahead)
			if t <= HOLD:
				var up := minf(_bone(e, "RightHand").y, _bone(e, "LeftHand").y) >= SHOULDER * head0
				if up:
					best = minf(best, gap)
				held += 1 if up and gap <= 0.8 else 0
			if t > 0.45 and t < dur - 0.25:
				for side: String in ["Right", "Left"]:
					var d := _bone(e, side + "Hand").distance_to(_bone(e, "Head"))
					near = minf(near, d)
					far = maxf(far, d)
				dip = minf(dip, _bone(e, "Head").y - head0)
			low = minf(low, _lowest(e))
		touch = maxf(touch, best)
		flat = mini(flat, held)
		if hit == INF or float((e.get("_w") as Dictionary).get("stun", 0.0)) > 0.1:
			_ok(false, "%s, faza %d: doszło do uderzenia, a po ogłuszeniu poza wygasa" % [what, k])
		e.free()
	_ok(full <= 0.02, what + ": poza ogłuszenia od pierwszej klatki (%.3f s)" % full)
	_ok(touch <= 0.8 and flat >= 3, what + ": przed odbiciem obie dłonie na licu na wysokości barków, pazury %.2f px od niego (≤ 0,8), przez %d kl. (≥ 3)" % [touch, flat])
	_ok(claws <= 0.6, what + ": pazury i przedramiona nie wchodzą w lico (%.2f px, ≤ 0,6)" % claws)
	_ok(toes <= 0.3, what + ": palce stóp i głowa przed licem %s (%.2f px, ≤ 0,3)" % ["od %.2f s" % DOOR_T if door else "od pierwszej klatki", toes])
	_ok(near >= 0.20 and far < 0.45, what + ", ogłuszenie: dłonie obejmują czaszkę z boków, nie w niej (nadgarstek %.2f–%.2f m od jej kości)" % [near, far])
	_ok(dip < -0.12, what + ", ogłuszenie: stoi na ugiętych nogach (głowa niżej o %.2f m)" % -dip)
	_ok(low > -0.02, what + ", ogłuszenie: nic nie wchodzi w podłogę (%.3f m)" % low)
	for n: String in jump:
		var most := 3.1 if n.ends_with("Hand") else 2.75      # dłoń staje na licu razem z ciałem, które w szarży robiło 2,8 px na klatkę
		_ok(float(jump[n]) <= most * PX, "%s, ogłuszenie i wyjście: %s bez skoku (%.2f px w klatce, ≤ %.2f)" % [what, n, float(jump[n]) / PX, most])

func _charge() -> void:
	var a := _make()
	var b := _make()
	_go(a, 0.6, "run", 168.0)
	_go(b, 0.6, "walk", 168.0)
	var run := 0.0
	var walk := 0.0
	for i in 40:
		_step(a, "run", 168.0)
		_step(b, "walk", 168.0)
		run += _hands_x(a) / 40.0
		walk += _hands_x(b) / 40.0
	_ok(String(a.get("_clip")) != "walk" and absf(run - walk) > 0.08, "szarża ma własną pozę: dłonie średnio %.2f m przed osią (w marszu %.2f)" % [run, walk])
	a.free()
	b.free()

## Klatka z kontraktem widoku Ślepca (`mind`, `prey`, zamach), jak z enemy_blind.gd `view_extra`.
## `window`: stan `GaitSpeed`. Gra podaje prędkość z drogi w 0,1 s, więc po zatrzymaniu jeszcze przez kilka klatek nie jest zerem.
func _mind_step(e: Node3D, anim: String, vx: float, info: Dictionary, window: Variant = null) -> void:
	e.position.x += vx * PX * DT
	var speed: float = absf(vx) if window == null else Gait.update(window, e.position.x / PX, DT)
	var c := {"grounded": true, "rest": false, "alive": true}
	c.merge(info, true)
	e.motion_context(c)
	e.pose(DT, anim, false, Color.WHITE, 0.0, 1, true, float(info.get("windup_remaining", 0.0)), 0, false, speed, absf(vx) * DT)

## Bieg w szarży (raport Slepiec-AAA etap 3, A7): z przysiadu zapowiedzi odpycha się jedną nogą, potem biegnie z fazą lotu. Stopa na ziemi stoi, kolana nie
## szorują po betonie, a głowa nie podskakuje.
func _run_gait() -> void:
	var behind := INF              # bliższa przodu stopa względem bioder na starcie (px)
	var air := 0.0
	var knee := INF
	var slip: Array[float] = []
	var bob := Vector2(INF, -INF)
	var late := 0                  # klatki z obiema stopami w tyle przy starcie ze snu (trzy próby razem): kuca wychylony, więc stopy są za biodrami od początku
	var scrape := 0.0              # px, które stopa w przenoszeniu przejechała tuż nad ziemią w pierwszym kroku (runda 1 krytyka etapu 3: 17,8)
	var leap := 0.0                # największy ruch stopy względem ciała w klatce: zła droga na cykl rozciąga kotwicę, a potem ją zrywa
	for k in 9:                    # ostatnie trzy: szarża wprost ze snu
		var e := _make(11 + k)
		for i in 60 if k > 5 else 30:
			_mind_step(e, "sleep" if k > 5 else "walk" if k % 2 == 1 else "idle", 60.0 if k % 2 == 1 and k < 6 else 0.0, {"mind": 0, "rest": k > 5})
		for i in 19:
			_mind_step(e, "idle", 0.0, {"mind": 1, "way": 1.0})
		var was := {}
		var low := {"Right": 0.0, "Left": 0.0}
		var n := 0
		for i in 72:
			_mind_step(e, "run", 168.0, {"mind": 5})
			var up := 0
			var ahead := -INF
			for side: String in ["Right", "Left"]:
				var p := _bone(e, side + "ToeBase")
				var w := e.global_position.x + p.x
				ahead = maxf(ahead, (_bone(e, side + "Foot").x - _bone(e, "Hips").x) / PX)
				var f := _bone(e, side + "Foot")
				if i > 24:
					leap = maxf(leap, f.distance_to(was[side + "f"]) / PX)
				was[side + "f"] = f
				if i < 10 and i > 0:
					var moved := absf(w - float(was[side + "w"])) / PX
					low[side] = float(low[side]) + moved if moved > 1.5 and p.y / PX < 1.6 else 0.0
					scrape = maxf(scrape, float(low[side]))
				was[side + "w"] = w
				var down := p.y / PX < 1.25
				up += 0 if down else 1
				if down and was.has(side):
					slip.append(absf(w - float(was[side])) / PX / DT)
				if down:
					was[side] = w
				else:
					was.erase(side)
				if i > 24:
					knee = minf(knee, _bone(e, side + "Leg").y / PX)
			if k > 5:
				late += 1 if ahead < -6.0 and i < 18 else 0
			elif i < 18:
				behind = minf(behind, ahead)
			if i > 24:
				n += 1
				air += 1.0 if up == 2 else 0.0
				bob = Vector2(minf(bob.x, _bone(e, "Head").y / PX), maxf(bob.y, _bone(e, "Head").y / PX))
		e.free()
		air = air if k < 8 else air / (n * 9.0)
	slip.sort()
	var mid := slip[slip.size() / 2]
	var p90 := slip[int(slip.size() * 0.9)]
	_ok(behind >= -6.0, "start szarży: nigdy obie stopy dalej niż 6 px za biodrami (bliższa %.1f px)" % behind)
	_ok(late <= 9, "start szarży ze snu: stopa przechodzi przed ciało od razu (%d klatek w trzech próbach, ≤ 9)" % late)
	_ok(scrape <= 5.0, "start szarży: stopa w pierwszym kroku idzie nad ziemią (tuż nad nią %.1f px, ≤ 5)" % scrape)
	_ok(mid <= 25.0 and p90 <= 120.0, "szarża: stopa na ziemi stoi, poślizg mediana %.0f px/s (≤ 25, 15%% z 168), p90 %.0f (≤ 120)" % [mid, p90])
	_ok(leap <= 3.8, "szarża: noga idzie płynnie (stopa względem ciała %.1f px w klatce, ≤ 3,8)" % leap)
	_ok(air >= 0.08 and air <= 0.45, "szarża: bieg z fazą lotu (%.0f%% klatek bez stopy na ziemi)" % (air * 100.0))
	_ok(knee >= 4.5, "szarża: kolana nad ziemią (%.1f px, ≥ 4,5)" % knee)
	_ok(bob.y - bob.x <= 3.0, "szarża: głowa bez podskoków (%.1f px, ≤ 3)" % (bob.y - bob.x))

## Hamowanie przed źródłem dźwięku (A3): zapiera się nogą przed sobą, tułów zostaje z tyłu, a do nasłuchu przechodzi bez skoku.
func _skid() -> void:
	var lead := -INF
	var back := 0.0
	var jump := {"Foot": 0.0, "rest": 0.0}
	var knee := INF                # px nad ziemią: klękał i ciągnął goleń po betonie
	var sink := 0.0                # px, o które biodra schodzą poniżej biegu
	var slip := 0.0                # px, które stopy przejechały po ziemi od początku hamowania do końca nasłuchu
	var aloft := 0                 # klatki hamowania pod rząd bez stopy na ziemi (runda 2 krytyka: hamował w powietrzu)
	var hang := 0                  # klatki od zatrzymania, w których jedna stopa jeszcze wisi
	var twitch := 0.0              # px: o tyle droga stopy w klatce rośnie z klatki na klatkę, gdy już stoi (runda 3 krytyka: drgnięcie o 1,9 px)
	for k in 16:
		var e := _make(11 + k)
		var hips := 0.0
		var feet := {}
		var gait := {}
		for i in 50 + k:
			_mind_step(e, "run", 168.0, {"mind": 5}, gait)
			hips = lerpf(hips, _bone(e, "Hips").y / PX, 0.1) if hips > 0.0 else _bone(e, "Hips").y / PX
		var lean := _bone(e, "Head").x - _bone(e, "Hips").x
		var left := 12.8
		var was := {}
		for n: String in ["RightFoot", "LeftFoot", "RightHand", "LeftHand", "Head"]:
			was[n] = _bone(e, n)                                                   # skok liczy się już od ostatniej klatki biegu
		var up := 0
		var stop := -1
		var n_up := 0
		var steps := {}                # poprzednia droga stopy w klatce
		var far := -INF
		var low := INF
		for i in 36:
			var v := 0.0
			if left > 0.0:
				v = clampf(sqrt(2200.0 * left), 30.0, 168.0)
				left -= v * DT
			if k % 4 > 0 and left <= 0.0 and int(was.get("n", 0)) < 3 + 3 * (k % 4 - 1):
				_mind_step(e, "walk", maxf(19.0 - 11.0 * float(was.get("n", 0)), 0.0), {"mind": 4}, gait)      # w grze jeszcze 6–9 klatek marszu szukania
				was["n"] = int(was.get("n", 0)) + 1
			else:
				_mind_step(e, "run" if v > 0.0 else "idle", v, {"mind": 6 if v > 0.0 else 4}, gait)
			knee = minf(knee, minf(_bone(e, "RightLeg").y, _bone(e, "LeftLeg").y) / PX)
			sink = maxf(sink, hips - _bone(e, "Hips").y / PX)
			for f: String in ["RightFoot", "LeftFoot"]:
				feet[f] = float(feet.get(f, 0.0)) + _slide(e, f, feet)
				slip = maxf(slip, float(feet[f]))
			var high := (1 if _lift(e, "RightFoot") > 0.4 else 0) + (1 if _lift(e, "LeftFoot") > 0.4 else 0)
			up = up + 1 if v > 0.0 and high == 2 else 0
			aloft = maxi(aloft, up)
			if v <= 0.0:
				stop = i if stop < 0 else stop
				if stop >= 0 and i - stop == n_up and high > 0:
					n_up += 1                                                     # pierwszy krok po zatrzymaniu: dostawia nogę niesioną w hamowaniu
				hang = maxi(hang, n_up)
			if i < 14:
				far = maxf(far, maxf(_bone(e, "RightFoot").x, _bone(e, "LeftFoot").x) - _bone(e, "Hips").x)
				low = minf(low, _bone(e, "Head").x - _bone(e, "Hips").x)
			for n: String in ["RightFoot", "LeftFoot", "RightHand", "LeftHand", "Head"]:
				var p := _bone(e, n)
				var part := "Foot" if n.ends_with("Foot") else "rest"
				var d := p.distance_to(was[n]) / PX
				jump[part] = maxf(float(jump[part]), d)
				if part == "Foot" and stop >= 0 and i > stop + 1:
					twitch = maxf(twitch, d - float(steps[n]))
				steps[n] = d
				was[n] = p
		lead = far / PX if lead == -INF else minf(lead, far / PX)
		back = maxf(back, (low - lean) / PX) if back != 0.0 else (low - lean) / PX
		e.free()
	_ok(lead >= 4.5, "hamowanie: zaparta noga przed biodrami (%.1f px, ≥ 4,5)" % lead)
	_ok(back <= -2.0, "hamowanie: tułów cofa się względem biegu (%.1f px, ≤ −2)" % back)
	_ok(knee >= 4.3 and sink <= 2.0, "hamowanie: nie klęka (kolano %.1f px nad ziemią, ≥ 4,3; biodra niżej o %.1f px, ≤ 2)" % [knee, sink])
	_ok(slip <= 1.5, "hamowanie i dostawienie nóg: stopy nie jadą po ziemi (%.1f px razem, ≤ 1,5)" % slip)
	_ok(aloft <= 2, "hamowanie: stopa na ziemi, nie hamuje w powietrzu (%d klatek pod rząd, ≤ 2)" % aloft)
	_ok(twitch <= 0.6, "po hamowaniu noga dochodzi bez drgnięcia (krok w klatce rośnie o %.2f px, ≤ 0,6)" % twitch)
	_ok(hang <= 9, "po hamowaniu dostawia nogę od razu (wisi %d klatek, ≤ 9)" % hang)
	# stopa w przenoszeniu robi w samym biegu do 5 px na klatkę, więc doniesienie jej do podpory też może
	_ok(float(jump["rest"]) <= 2.75 and float(jump["Foot"]) <= 4.5, "hamowanie i nasłuch po nim: bez skoku pozy (głowa i dłonie %.2f px w klatce, ≤ 2,75; stopy %.2f, ≤ 4,5)" % [jump["rest"], jump["Foot"]])

## Wyczuł gracza w trakcie hamowania: noga dochodzi do biegu krokiem, bez przeskoku (runda 2 krytyka etapu 3).
func _skid_go() -> void:
	var jump := 0.0
	for k in 16:
		var e := _make(11 + k)
		for i in 50 + k:
			_mind_step(e, "run", 168.0, {"mind": 5})
		for i in 5:
			_mind_step(e, "run", 168.0 - 20.0 * i, {"mind": 6})
		var was := {}
		for f: String in ["RightFoot", "LeftFoot"]:
			was[f] = _bone(e, f)
		for i in 20:
			_mind_step(e, "run", minf(88.0 + 57.0 * (i + 1), 168.0), {"mind": 5})
			for f: String in ["RightFoot", "LeftFoot"]:
				jump = maxf(jump, _bone(e, f).distance_to(was[f]) / PX)
				was[f] = _bone(e, f)
		e.free()
	_ok(jump <= 4.5, "z hamowania z powrotem w bieg: bez skoku stopy (%.2f px w klatce, ≤ 4,5)" % jump)

## Cios (A4): na zmianę prawą i lewą, pazury najwyżej 2 px w głąb tułowia gracza (przód 2,5 px od jego osi), bez skoku dłoni. Druga dłoń nie idzie nad głowę.
func _claws() -> void:
	var jump := 0.0
	var deep := -INF
	var hands := {}
	for act: String in ["claw", "claw_l"]:
		for gap: float in [8.5, 10.0, 12.0]:
			var e := _make()
			for i in 30:
				_mind_step(e, "idle", 0.0, {"mind": 5, "prey": gap})
			var was := {}
			var top := {"Right": -INF, "Left": -INF}
			for i in 60:
				var t := i * DT
				if t < 0.42:
					_mind_step(e, "windup", 0.0, {"mind": 5, "prey": gap, "winding": true, "windup_remaining": 0.42 - t, "windup_duration": 0.42, "motion_action": act})
				else:
					if t - DT < 0.42:
						e.trigger("attack", act)
					_mind_step(e, "idle", 0.0, {"mind": 5, "prey": gap})
				for side: String in ["Right", "Left"]:
					deep = maxf(deep, _claw_reach(e, side) - (gap - 2.5))
					var p := _bone(e, side + "Hand")
					top[side] = maxf(float(top[side]), p.y - _bone(e, "Head").y)
					if was.has(side):
						jump = maxf(jump, p.distance_to(was[side]) / PX)
					was[side] = p
			hands[act] = "Right" if float(top["Right"]) > 0.15 and float(top["Left"]) < 0.0 else ("Left" if float(top["Left"]) > 0.15 and float(top["Right"]) < 0.0 else "obie albo żadna")
			e.free()
	_ok(hands["claw"] == "Right" and hands["claw_l"] == "Left", "cios: jedna dłoń nad głową, na zmianę prawa i lewa (%s)" % [hands])
	_ok(deep <= 2.2, "cios: pazury najwyżej %.1f px w głąb tułowia gracza (≤ 2,2)" % deep)
	_ok(jump <= 4.5, "cios: dłoń bez skoku (%.1f px w klatce, ≤ 4,5)" % jump)

## Trafienie widać (A5): kula w głowę odrzuca głowę, w tułów — barki, ciężka (śrut, wybuch) mocniej. Mierzone względem bliźniaka bez trafienia.
func _hits() -> void:
	var r := {}
	for zone: int in [0, 1, 2]:
		r[zone] = Vector2(INF, INF)
		for from: float in [1.0, -1.0]:
			for walk: bool in [false, true]:
				var a := _make()
				var b := _make()
				var top := Vector2.ZERO
				for i in 70:
					for e: Node3D in [a, b]:
						_mind_step(e, "walk" if walk else "idle", 60.0 if walk else 0.0, {"mind": 2})
					if i == 39:
						a.call("hit", from, zone)
					if i > 39:
						top = Vector2(maxf(top.x, _turn(a, b, "Head")), maxf(top.y, _turn(a, b, "Spine2")))
				r[zone] = Vector2(minf(r[zone].x, top.x), minf(r[zone].y, top.y))
				a.free()
				b.free()
	_ok(r[1].x >= 20.0, "trafienie w głowę: głowa odskakuje o %.0f° (≥ 20)" % r[1].x)
	_ok(r[0].y >= 10.0, "trafienie w tułów: barki o %.0f° (≥ 10)" % r[0].y)
	_ok(r[2].y >= r[0].y * 1.3, "ciężkie trafienie mocniejsze: barki o %.0f°" % r[2].y)

func _turn(a: Node3D, b: Node3D, bone: String) -> float:
	var q: Array[Quaternion] = []
	for e: Node3D in [a, b]:
		var sk: Skeleton3D = e.get("_sk")
		q.append(sk.get_bone_global_pose(maxi(sk.find_bone(bone), sk.find_bone("mixamorig_" + bone))).basis.get_rotation_quaternion())
	return rad_to_deg(q[0].angle_to(q[1]))

## Zamach z biegu jak w grze: ciało dobiega jeszcze za graczem (enemy_blind.gd `before_slide`: PRESS, BRAKE, NEAREST), a prędkość kroku liczy
## `gait_speed.gd`. 12 faz kroku, gracz stoi, ucieka albo odchodzi chwilę po dobiegnięciu. Stopa na ziemi nie jedzie, nic nie skacze, a do ciosu czaszka i pazury nie wchodzą w gracza
## za głęboko. Próba, w której zamach zaczynał się w bezruchu, przepuszczała poślizg 10 px i czaszkę w plecaku (krytyk, runda 2).
## Poza zamachu zaczyna się klatkę po dobiegnięciu, jak w grze (view3d.gd czyta stan z poprzedniego tiku). Stopa na ziemi mierzona jest w każdej
## klatce, także w tej, w której bieg przechodzi w postawę (tam przeskakiwała o 2,5 px), a po zatrzymaniu zawsze któraś stopa stoi (runda 3).
## px od ziemi do najniższego punktu skóry stopy, najwyżej ok. 1,2 (ta sama próbka podeszwy, którą model trzyma ją nad gruntem).
func _lift(e: Node3D, foot: String) -> float:
	var side := foot.trim_suffix("Foot")
	var real: Dictionary = e.get("ground_profile")
	e.set("ground_profile", {side: {"height": 0.1}})
	var low := 0.103 - float(e.call("_sole_penetration", side))
	e.set("ground_profile", real)
	return low / PX

## O ile px przejechała po ziemi w tej klatce stopa `foot`, która stała już w dwóch poprzednich (postawienie stopy to nie poślizg).
## `was[foot + "down"]` — od ilu klatek stoi.
func _slide(e: Node3D, foot: String, was: Dictionary) -> float:
	var p := _bone(e, foot) + e.global_position
	var at := Vector2(p.x, p.z)
	var n := int(was.get(foot + "down", 0)) + 1 if _lift(e, foot) < 0.15 else 0
	var out := at.distance_to(was[foot + "at"]) / PX if n > 2 else 0.0
	was[foot + "down"] = n
	was[foot + "at"] = at
	return out

const WINDUP := 0.35
const LATE := -1.0                  ## gracz stoi jeszcze 0,05 s po dobiegnięciu Ślepca i dopiero wtedy odchodzi: bieg musi ruszyć drugi raz
func _to_windup() -> void:
	for flee: float in [0.0, 60.0, 100.0, LATE]:
		var slip := 0.0
		var jump := {"Foot": 0.0, "Hand": 0.0, "Head": 0.0}
		var land := 0.0               # ruch stopy w klatce, w której bieg staje (px w świecie): bez zejścia (`_land_foot`) przeskakiwała na ziemię
		var aloft := 0                # najdłuższy lot po zatrzymaniu (klatki): bieg ma fazę lotu, więc staje dopiero po wylądowaniu
		var head := -INF              # px za oś gracza (ujemne: przed nią)
		var claw := -INF
		var toes := -INF              # px w głąb nóg gracza (przód 2,5 px przed jego osią): przednia stopa wychodziła za nim
		for k in 12:
			var e := _make()
			var st := {}
			var prey := 2.8 * (34 + k) + 13.5
			var was := {}
			var up := 0
			_go(e, 0.4, "idle")
			e.position.x = 0.0
			for i in 34 + k + 21:
				var t := (i - 34 - k) * DT
				var v := 168.0
				if t > 0.0:
					prey += (flee if flee != LATE else clampf((t - 0.083) * 1100.0, 0.0, 95.0)) * DT
					v = minf(168.0, maxf(prey - e.position.x / PX - NEAREST, 0.0) / DT) if t < PRESS and WINDUP - t > BRAKE else 0.0
				e.position.x += v * PX * DT
				var hs: float = Gait.update(st, e.position.x / PX, DT)
				var gap := prey - e.position.x / PX
				var ctx := {"grounded": true, "alive": true, "prey": gap if gap < 24.0 else INF}
				var wind := t > DT * 1.5
				if wind:
					ctx.merge({"winding": true, "windup_remaining": WINDUP - t, "windup_duration": WINDUP, "motion_action": "claw_l" if k % 2 == 1 else "claw"})
				e.motion_context(ctx)
				e.pose(DT, "windup" if wind else "run", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, hs, st["gd"])
				if t < 0.0:
					continue
				var x := e.global_position.x
				var legs := bool(e.get("_rushing")) or not wind      # jeszcze biegnie: stopa w przenoszeniu robi swoje
				for n: String in ["RightFoot", "LeftFoot", "RightHand", "LeftHand", "Head"]:
					var part := n.trim_prefix("Right").trim_prefix("Left")
					var p := _bone(e, n) + (Vector3(x, 0.0, 0.0) if part == "Foot" else Vector3.ZERO)      # stopy w świecie, reszta przy ciele
					if was.has(n) and not (part == "Foot" and (legs or bool(was["legs"]))):
						jump[part] = maxf(float(jump[part]), Vector2(p.x - was[n].x, p.y - was[n].y).length() / PX)
					elif was.has(n) and not legs:
						land = maxf(land, Vector2(p.x - was[n].x, p.y - was[n].y).length() / PX)
					was[n] = p
					if part == "Foot":
						slip = maxf(slip, _slide(e, n, was))
				up = up + 1 if t > 0.0 and not legs and int(was["RightFootdown"]) + int(was["LeftFootdown"]) == 0 else 0
				aloft = maxi(aloft, up)
				was["legs"] = legs
				if gap < 24.0:
					for side: String in ["Right", "Left"]:
						toes = maxf(toes, (_bone(e, side + "ToeBase").x + TOE) / PX - gap + 2.5)
				if t > 0.0 and t < WINDUP - 0.05:
					head = maxf(head, _bone(e, "Head").x / PX - gap)
					claw = maxf(claw, maxf(_claw_reach(e, "Left"), _claw_reach(e, "Right")) - gap)
			e.free()
		var who := "stoi" if flee == 0.0 else "odchodzi, gdy Ślepiec już stanął" if flee == LATE else "ucieka %.0f px/s" % flee
		_ok(slip <= 1.0 and float(jump["Foot"]) <= 2.0, "szarża → zamach, gracz %s: stopa na ziemi stoi (%.2f px w klatce, ≤ 1), druga dochodzi krokiem (%.2f, ≤ 2)" % [who, slip, jump["Foot"]])
		_ok(land <= 2.0, "szarża → zamach, gracz %s: stopa w chwili zatrzymania schodzi na ziemię, nie przeskakuje (%.1f px w klatce, ≤ 2)" % [who, land])
		_ok(aloft <= 3, "szarża → zamach, gracz %s: po zatrzymaniu ląduje w 0,05 s i dalej zawsze stoi na którejś nodze (najdłuższy lot %d klatek, ≤ 3)" % [who, aloft])
		_ok(float(jump["Head"]) <= 1.5 and float(jump["Hand"]) <= 5.0, "szarża → zamach, gracz %s: głowa i dłonie bez skoku (%.2f i %.2f px w klatce, ≤ 1,5 i 5)" % [who, jump["Head"], jump["Hand"]])
		_ok(toes <= 1.0, "szarża → zamach, gracz %s: palce stóp przed jego nogami (%.1f px w głąb, ≤ 1)" % [who, toes])
		_ok(head <= -5.8 and claw <= 0.0, "szarża → zamach, gracz %s: czaszka %.1f px przed jego osią (≥ 5,8), pazury nie przechodzą na wylot (%.1f px przed nią)" % [who, -head, -claw])

## Zwykła walka: podchodzi, staje, zamach w miejscu, cios i powrót, dwa razy z rzędu. Stojąca stopa nie rusza się z miejsca (przed każdym ciosem
## przeskakiwała o 1,5 px), a któraś zawsze stoi na ziemi. Czaszka nie wchodzi w gracza także w samym ciosie.
func _melee() -> void:
	var slip := 0.0
	var aloft := 0
	var head := -INF
	for k in CRASHES:
		var e := _make(21 + k)
		var st := {}
		var was := {}
		var walk := 40 + 3 * k
		var prey := walk * 65.0 / 60.0 + 10.0
		for i in walk + 2 * 72:
			var j := i - walk
			var beat := (j - 6) % 72
			var wind := j >= 6 and beat < 21
			if j >= 6 and beat == 21:
				e.trigger("attack")
			e.position.x += (65.0 if j < 0 else 0.0) * PX * DT
			var hs: float = Gait.update(st, e.position.x / PX, DT)
			var gap := prey - e.position.x / PX
			var ctx := {"grounded": true, "alive": true, "prey": gap if gap < 24.0 else INF}
			if wind:
				ctx.merge({"winding": true, "windup_remaining": (21 - beat) * DT, "windup_duration": WINDUP, "motion_action": "claw"})
			e.motion_context(ctx)
			e.pose(DT, "windup" if wind else "walk" if j < 0 else "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, hs, st["gd"])
			for n: String in ["RightFoot", "LeftFoot"]:
				var s := _slide(e, n, was)
				slip = maxf(slip, s if j > 0 else 0.0)
			if j > 2 and int(was["RightFootdown"]) + int(was["LeftFootdown"]) == 0:
				aloft += 1
			head = maxf(head, _bone(e, "Head").x / PX - gap if j > 0 else -INF)
		e.free()
	_ok(slip <= 0.5 and aloft == 0, "walka w miejscu: stojąca stopa się nie rusza (%.2f px w klatce, ≤ 0,5) i któraś zawsze stoi (%d klatek w powietrzu)" % [slip, aloft])
	_ok(head <= -5.8, "walka w miejscu: czaszka %.1f px przed osią gracza, także w ciosie (≥ 5,8)" % -head)

## Ruszanie z postoju z dziesięciu faz kroku: stopa, która została z tyłu, nie ściąga za sobą bioder. Trzymana bez limitu, póki druga robi krok,
## sadzała go na chwilę o 17–25 cm.
func _start() -> void:
	var sink := 0.0
	for k in 10:
		var e := _make(31)
		_go(e, 0.3, "idle")
		e.set("_phase", TAU * k / 10.0)
		for i in 45:
			_step(e, "walk", minf(60.0, 60.0 * (i + 1) / 7.0))
			sink = maxf(sink, float(e.get("_hip_lower")))
		e.free()
	_ok(sink <= 0.12, "ruszanie z postoju: biodra siadają najwyżej o %.2f m (≤ 0,12)" % sink)

## Uderzenie w ścianę w trakcie zmiany pasa głębi (`lanes`): skręt pasa to nie zwrot ciała, więc stopy trzymają się ziemi i w szarży, i w odskoku.
## Do rundy 3 krytyka każdy skręt ponad 3° zrywał kotwice: w odbiciu obie stopy jechały z ciałem o 5 px.
func _lane() -> void:
	var slip := {"szarża": 0.0, "odbicie i ogłuszenie": 0.0}
	var bend := 0.0
	var spin := 0.0
	for k in CRASHES:
		var e := _make(11 + k)
		e.set("pack_no", k % 2)
		_go(e, 0.4, "idle")
		var run := 34 + k
		var was := {}
		var v := 0.0
		for i in run + 50:
			var t := (i - run) * DT
			var hit := t >= 0.0
			var ahead := i > run - 5               # tuż przed ścianą zmienia pas: uderza w nią na skos
			e.position.z = float(e.call("lane_step", {"at_prey": ahead == (k % 2 == 0)}, e.position.x, 0, false))
			if hit and t >= HOLD:
				v = -70.0 if v == 0.0 and t < HOLD + 0.03 else move_toward(v, 0.0, 420.0 * DT)
			_step(e, "idle" if hit else "run", v if hit else 168.0, 4 if hit else 0)
			if hit:
				bend = maxf(bend, absf(atan(float(e.get("_lane_b")))))
				was["yaw"] = was.get("yaw", e.rotation.y)
				spin = maxf(spin, absf(angle_difference(float(was["yaw"]), e.rotation.y)))
			for n: String in ["RightFoot", "LeftFoot"]:
				var s := _slide(e, n, was)
				if i > 10 and not (hit and t < DOOR_T):
					var part := "odbicie i ogłuszenie" if hit else "szarża"
					slip[part] = maxf(float(slip[part]), s)
		e.free()
	for part: String in slip:
		_ok(float(slip[part]) <= 1.0, "zmiana pasa głębi, %s: stopa na ziemi stoi (%.2f px w klatce, ≤ 1; skręt pasa %.0f°)" % [part, slip[part], rad_to_deg(bend)])
	_ok(spin < deg_to_rad(2.0), "zmiana pasa głębi: ogłuszony nie obraca się w odskoku (%.1f°, < 2)" % rad_to_deg(spin))

func _back() -> void:
	var e := _make()
	_go(e, 0.3, "idle")
	var ph := float(e.get("_phase"))
	_go(e, 0.3, "walk", -40.0)
	_ok(float(e.get("_phase")) < ph - 0.2, "krok w tył przodem do gracza: faza kroku się cofa (%.2f)" % (float(e.get("_phase")) - ph))
	ph = float(e.get("_phase"))
	_go(e, 0.3, "walk", 40.0)
	_ok(float(e.get("_phase")) > ph + 0.2, "krok w przód: faza rośnie (%.2f)" % (float(e.get("_phase")) - ph))
	e.free()

func _pair() -> void:
	var near := 0
	for i in 12:
		var a := _make(hash("Wander%d" % i) & 0x7fffffff)
		var b := _make(hash("Wander%d" % (i + 1)) & 0x7fffffff)
		var d := absf(angle_difference(float(a.get("_phase")), float(b.get("_phase"))))
		near += 1 if d < 0.35 else 0
		a.free()
		b.free()
	_ok(near <= 3, "pary wędrowców: zgodny krok (faza bliżej niż 20°) w %d z 12 par" % near)
	var gap := INF
	for i in 6:
		var z: Array[float] = []
		for k in 2:
			var e := _make(i)
			e.set("pack_no", i + k)
			z.append(float(e.call("lane_step", {}, 0.0, 0, false)))
			e.free()
		gap = minf(gap, absf(z[0] - z[1]))
	_ok(gap >= 0.25, "pary wędrowców: przy graczu stoją obok siebie w głębi, nie jeden w drugim (%.2f m, ≥ 0,25)" % gap)

## Końce dwóch strzępów z tyłu (do 0,98 m nad ziemią modelu) należą do łachmana. Do 1.7.970 maska wag je ucinała i zostawały przy ramionach
## (`rig_secondary.py`, `tips`): przy ruchu ręki odrywały się od płata i sterczały w powietrzu, choć kości łachmana wisiały dobrze.
func _rag_skin() -> void:
	var e := _make()
	var n := 0
	var bad := 0
	for node in e.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.skin == null:
			continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
			var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
			var k := bo.size() / v.size()
			for i in v.size():
				if v[i].x < -0.17 or v[i].x > -0.125 or absf(v[i].z) < 0.10 or absf(v[i].z) > 0.20 or v[i].y < 0.96 or v[i].y > 1.10:
					continue
				var rag := 0.0
				for j in k:
					if String(mi.skin.get_bind_name(bo[i * k + j])).begins_with("rag_"):
						rag += we[i * k + j]
				n += 1
				bad += 1 if rag < 0.9 else 0
	e.free()
	_ok(n >= 100 and bad == 0, "łachman: końce strzępów w całości na jego kościach (%d wierzchołków, %d przy innych kościach)" % [n, bad])

## Łachman po gwałtownym ruchu: szarża, uderzenie w ścianę i dwa zwroty. Bez płaszczyzny pleców (`spring_back`) płaty przelatywały przez tułów,
## zaczepiały się z przodu o biodra i sterczały poziomo jeszcze po 2 s postoju. Strona pleców mierzona w każdej klatce, nie dopiero po uspokojeniu.
func _rag_after(e: Node3D, now: Dictionary) -> void:
	var v := 0.0
	var axis := {"szarża": INF, "zderzenie i ogłuszenie": INF, "zwroty": INF, "postój po nich": INF}
	var worst := 0.0
	for f in 290:
		var t := f * DT
		var part := "postój po nich"
		if t < 0.5:
			part = "szarża"
			_step(e, "run", -168.0, 0, true)
		elif t < 1.4:
			part = "zderzenie i ogłuszenie"
			if t >= 0.5 + HOLD:
				v = 70.0 if v == 0.0 and t < 0.53 + HOLD else move_toward(v, 0.0, 420.0 * DT)
			_step(e, "idle", v, 4, true)
		else:
			part = "zwroty" if t < 2.3 else part
			_step(e, "idle", 0.0, 0, t < 1.6 or t > 1.9)      # zwrot tam i z powrotem
		await process_frame
		if t < 0.1:
			continue                                       # poza i zwrot z poprzedniej próby
		for r in RAGS:
			axis[part] = minf(float(axis[part]), _behind(e, now, r))
			if t > 4.3:
				var b: Transform3D = now["rag_%d_2" % (r + 1)]
				var tip := b.origin + b.basis.orthonormalized() * Vector3.UP * 0.14 * b.basis.get_scale().y
				worst = maxf(worst, _off_back(now, (now["rag_%d_1" % (r + 1)] as Transform3D).origin, tip))
	_ok(worst <= 30.0, "łachman po zderzeniu i zwrotach: płaty na plecach, odstają najwyżej %.0f° (≤ 30)" % worst)
	for part: String in axis:
		_ok(float(axis[part]) > 0.05, "łachman, %s: środek płata za plecami w każdej klatce, %.3f m modelu od ich osi (> 0,05)" % [part, axis[part]])

## m modelu od osi pleców do środka płata `r`, ze znakiem: dodatnie za plecami. Skrajne płaty wiszą po bokach bioder (ok. 0,2 m od środka) i w zwrocie
## je opływają: przed ciałem są dopiero, gdy miną linię boku o 5 cm.
func _behind(e: Node3D, now: Dictionary, r: int) -> float:
	var b: Transform3D = now["rag_%d_2" % (r + 1)]
	var spine := _spine(now, "Spine2") - _spine(now, "Hips")
	var fwd := e.global_transform.basis.x.normalized()
	var back := spine.cross(fwd.cross(Vector3.UP)).normalized() * -1.0      # prostopadle do pleców, w tył
	if back.dot(fwd) > 0.0:
		back = -back
	var k := b.basis.get_scale().y
	var d := (b.origin - _spine(now, "Hips")) / k
	var beside := absf(d.dot(fwd.cross(Vector3.UP).normalized())) > 0.15
	return signf(d.dot(back) + (0.05 if beside else 0.0)) * _axis(now, b.origin) / k

## ° między płatem (od nasady do końca) a linią pleców (kark → biodra).
func _off_back(now: Dictionary, from: Vector3, tip: Vector3) -> float:
	return rad_to_deg((_spine(now, "Hips") - _spine(now, "Spine2")).angle_to(tip - from))

func _spine(now: Dictionary, s: String) -> Vector3:
	for n: String in now:
		if n.ends_with("_" + s) or n.ends_with(":" + s) or n == s:
			return (now[n] as Transform3D).origin
	return Vector3.ZERO

func _rag() -> void:
	var e := _make()
	var sk: Skeleton3D = e.get("_sk")
	var now := {}
	sk.skeleton_updated.connect(func() -> void:
		var g := sk.global_transform
		for i in sk.get_bone_count():
			var n := sk.get_bone_name(i)
			if n.begins_with("rag_") or n.get_slice("_", 1) in SPINE or n.get_slice(":", 1) in SPINE:
				now[n] = g * sk.get_bone_global_pose(i))
	for c: Array in [["postój", "idle", 0.0, 10.0, 20.0], ["marsz", "walk", 65.0, 20.0, 32.0], ["szarża", "run", 168.0, 20.0, 60.0], ["zamach", "windup", 0.0, 12.0, 22.0], ["cios", "strike", 0.0, 10.0, 24.0],
			["zapowiedź", "coil", 0.0, 18.0, 32.0], ["sen", "sleep", 0.0, 19.0, 28.0]]:
		var tilt: Array[float] = []
		var axis := INF
		if c[1] == "strike":                          # cios zaraz po zapowiedzi: całe 0,42 s klipu
			e.trigger("attack")
		var brief: bool = c[1] in ["strike", "coil"]      # liczy się całe przejście, nie tylko poza po uspokojeniu
		if c[1] == "coil":
			for f in 60:
				_step(e, "idle")
				await process_frame
		for f in 25 if brief else 75:
			_step(e, c[1] if c[1] != "strike" else "idle", c[2])
			await process_frame
			if f < 45 and not brief:
				continue
			for r in RAGS:
				var a: Transform3D = now["rag_%d_1" % (r + 1)]
				var b: Transform3D = now["rag_%d_2" % (r + 1)]
				var tip := b.origin + b.basis.orthonormalized() * Vector3.UP * 0.14 * b.basis.get_scale().y
				tilt.append(_off_back(now, a.origin, tip))
				axis = minf(axis, _behind(e, now, r))
		tilt.sort()
		var mid := tilt[tilt.size() / 2]
		_ok(mid <= float(c[3]) and tilt[-1] <= float(c[4]), "łachman, %s: odstaje od pleców o %.0f° (mediana ≤ %.0f), najwyżej %.0f° (≤ %.0f)" % [c[0], mid, c[3], tilt[-1], c[4]])
		_ok(axis > 0.05, "łachman, %s: środek płata za plecami, %.3f m modelu od ich osi (> 0,05)" % [c[0], axis])
	await _rag_after(e, now)
	e.free()

func _axis(now: Dictionary, p: Vector3) -> float:
	var ch: Array[Vector3] = []
	for s in SPINE:
		ch.append(_spine(now, s))
	var best := INF
	for i in ch.size() - 1:
		best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, ch[i], ch[i + 1])))
	return best
