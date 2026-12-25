extends SceneTree
## Ślepiec: mowa ciała w widoku 3D (raport Slepiec-AAA etap 2, 1.7.1005; blind_motion.gd, SPEC `hears`). Gracz bez napisów ma odróżnić stany po samej
## czaszce, bo poza latarką widać prawie tylko ją: cichy dźwięk podrywa ją w górę (także gdy źródło jest z przodu), zapowiedź szarży zbija w dół, w nasłuchu
## stoi i skacze na boki, po zgubieniu śladu powoli opada. Ruch w pikselach ekranu 1080p (6 na px symulacji). Do tego: zapowiedź zaczęta w marszu,
## głowa przed barkami w zwrocie, pobudka z kucek bez skoku, pazury we śnie nad podłogą, żadna kość tułowia i rąk nie skacze.
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_slepiec_listen.gd [-- --only=coil|perk|march|hark|turn|wake|jaw]     → ostatni wiersz: [SLEPIEC-LISTEN] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Mind := preload("res://scripts/blind_motion.gd").Mind
const Defs := preload("res://scripts/enemy_defs.gd")
const MOVE_HOLD := 0.1                 ## s: tyle enemy.gd trzyma animację marszu po zatrzymaniu
const PXM := 1.8 / 22.0
const DT := 1.0 / 60.0
const SCR := 6.0                       ## pikseli ekranu na px symulacji (1080p)
const JUMP := 2.7                      ## px na klatkę: tyle może się ruszyć czaszka albo dłoń, licząc od ciała
const LEAP := 5.0                      ## px na klatkę: tyle najwyżej przelatuje w świecie stopa w marszu do 60 px/s i w zwrocie, szybciej — proporcjonalnie
var _fails := 0
var _hear := 0
var _e: Node3D
var _jump := 0.0
var _jump_at := ""
var _was := {}                         ## stopy z poprzedniej klatki (`_slide`)
var _slip := 0.0                       ## px: o ile najwięcej przejechała stojąca stopa w klatce, i gdzie
var _slip_at := ""
var _rested := 1.0                     ## s bez ruchu (`_go`)
var _aloft := 0                        ## klatek w miejscu z obiema stopami w powietrzu
var _leap := 0.0                       ## px: najdłuższa droga stopy w jednej klatce, i gdzie
var _leap_at := ""

func _initialize() -> void:
	Engine.max_fps = 60
	_run.call_deferred()

func _ok(cond: bool, msg: String) -> void:
	print("[SLEPIEC-LISTEN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make() -> void:
	if _e != null:
		_e.queue_free()
	_e = Enemy3D.new()
	root.add_child(_e)
	_e.set("life_seed", 11)
	_ok(_e.setup("slepiec"), "model")
	_hear = 0
	_go(1.5, "idle", Mind.REST)

func _bone(n: String) -> Vector3:
	var sk: Skeleton3D = _e.get("_sk")
	return (sk.global_transform * sk.get_bone_global_pose((_e.get("_b") as Dictionary)[n]).origin - _e.global_position) / PXM

## Miejsce kości w układzie ciała: sam obrót w zwrocie nie jest skokiem pozy.
func _in_body(n: String) -> Vector3:
	return Basis(Vector3.UP, -_e.rotation.y) * _bone(n)

## Najniższy punkt skóry dłoni i pazurów (px nad podłogą).
func _claw_low(side: String) -> float:
	var sk: Skeleton3D = _e.get("_sk")
	var low := INF
	for sample: Array in (_e.get("_hand_hull") as Dictionary).get(side, []):
		var at := Vector3.ZERO
		for inf: Array in sample:
			at += sk.get_bone_global_pose(int(inf[0])) * (inf[1] as Vector3) * float(inf[2])
		low = minf(low, (sk.global_transform * at).y - _e.global_position.y)
	return low / PXM

## Prześwit najniższego punktu podeszwy nad ziemią (px); `_sole_penetration` nie mierzy głębiej niż 0,12 m, stąd grunt o 0,1 m wyżej.
func _lift(foot: String) -> float:
	var side := foot.trim_suffix("Foot")
	var real: Dictionary = _e.get("ground_profile")
	_e.set("ground_profile", {side: {"height": 0.1}})
	var low := 0.103 - float(_e.call("_sole_penetration", side))
	_e.set("ground_profile", real)
	return low / PXM

## Stopy w tej klatce: przejazd stopy, która stoi już trzecią klatkę, i klatki bez żadnej na ziemi (`still`: ciało stoi). W marszu klip niesie stopę tuż nad
## ziemią, więc o tym, czy stoi, mówi wtedy kotwica, nie prześwit.
func _feet(what: String, still: bool) -> void:
	var down := 0
	for foot: String in ["RightFoot", "LeftFoot"]:
		var p := _bone(foot) * PXM + _e.global_position
		var at := Vector2(p.x, p.z)
		var fly: float = p.distance_to(_was.get(foot + "p", p)) / PXM
		if fly > _leap:
			_leap = fly
			_leap_at = "%s, %s, x %.0f" % [foot, what, _e.position.x / PXM]
		_was[foot + "p"] = p
		var stands: bool = _lift(foot) < 0.15 and (still or (_e.get("_foot_locks") as Dictionary).has(foot.trim_suffix("Foot")))
		var n := int(_was.get(foot + "down", 0)) + 1 if stands else 0
		if n > 2:
			var d: float = at.distance_to(_was[foot + "at"]) / PXM
			if d > _slip:
				_slip = d
				_slip_at = "%s, %s" % [foot, what]
		_was[foot + "down"] = n
		_was[foot + "at"] = at
		down += 1 if n > 0 else 0
	if still and down == 0:
		_aloft += 1

## Obrót kości wokół pionu względem spoczynku (° w świecie).
func _yaw(n: String) -> float:
	var sk: Skeleton3D = _e.get("_sk")
	var i: int = (_e.get("_b") as Dictionary)[n]
	var f := sk.global_transform.basis.orthonormalized() * sk.get_bone_global_pose(i).basis.orthonormalized() * sk.get_bone_global_rest(i).basis.orthonormalized().inverse() * Vector3.RIGHT
	return rad_to_deg(atan2(-f.z, f.x))

const GaitSpeed := preload("res://scripts/gait_speed.gd")
var _gait := {}

## Klatki jak w view3d.gd `_sync_enemies`; zwraca czaszkę i dłonie po każdej klatce.
func _go(secs: float, anim: String, mind: int, vx := 0.0, flip := false, way := 1.0, up := 0) -> Array:
	var out := []
	for i in int(round(secs / DT)):
		var was := {}
		for n in ["Head", "RightHand", "LeftHand"]:
			was[n] = _in_body(n)
		_e.position.x += vx * PXM * DT
		_rested = 0.0 if vx != 0.0 else _rested + DT
		_e.motion_context({"grounded": true, "rest": mind == Mind.REST, "alive": true, "mind": mind, "hear": _hear, "way": way, "up": up})
		_e.pose(DT, "walk" if anim == "idle" and _rested < MOVE_HOLD else anim, flip, Color.WHITE, 0.0, 1, true, 0.0, 0, mind == Mind.COIL, GaitSpeed.update(_gait, _e.position.x / PXM, DT), absf(vx) * DT)      # prędkość z okna 0,1 s jak w view3d.gd: tuż po zatrzymaniu jeszcze nie zero
		_feet("%s %.2f s" % [anim, i * DT], vx == 0.0)
		for n in was:
			var d := (_in_body(n) - (was[n] as Vector3)).length()
			if d > _jump:
				_jump = d
				_jump_at = "%s, %s %.2f s" % [n, anim, i * DT]
		out.append([_bone("Head"), _bone("RightHand"), _bone("LeftHand"), _yaw("Head"), _yaw("Spine2"), _bone("Hips").y])
	return out

func _at(track: Array, secs: float) -> Array:
	return track[clampi(int(round(secs / DT)) - 1, 0, track.size() - 1)]

func _smooth(what: String, v := 60.0) -> void:
	var most := LEAP * maxf(v / 60.0, 1.0)
	_ok(_slip <= 0.35 and _aloft == 0, "%s: stojąca stopa się nie rusza (%.2f px w klatce, %s; ≤ 0,35) i na postoju któraś zawsze stoi (%d klatek w powietrzu)" % [what, _slip, _slip_at, _aloft])
	_ok(_jump <= JUMP, "%s: bez skoku (najwyżej %.2f px na klatkę, %s; ≤ %.1f)" % [what, _jump, _jump_at, JUMP])
	_ok(_leap <= most, "%s: stopa nie przeskakuje (najwyżej %.2f px na klatkę, %s; ≤ %.1f)" % [what, _leap, _leap_at, most])
	_reset()

func _reset() -> void:
	_jump = 0.0
	_slip = 0.0
	_aloft = 0
	_leap = 0.0

func _run() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		only = arg.trim_prefix("--only=") if arg.begins_with("--only=") else only
	if only in ["", "coil"]:
		for k: float in [1.0, 1.3, 0.8]:       # normalny, łatwy i trudny (difficulty.gd)
			_coil("z postoju ×%.1f" % k, "idle", 0.0, 0.0, k)
		for k in 8:                            # kulejąc, sam opuszcza czaszkę o 14 pikseli: zapowiedź ma być widać z każdej fazy kroku
			_coil("z marszu", "walk", 60.0, 1.0 + 0.05 * k)
	if only in ["", "perk"]:
		_perk("z przodu", 1.0)
		_perk("z tyłu", -1.0)
		_again()
		_heed(1.0)
		_heed(-1.0)
	if only in ["", "march"]:
		for v: float in [36.0, 60.0, 70.0]:
			_march(v)
	if only in ["", "hark"]:
		_hark()
		_lost()
		_lost_heard()
	if only in ["", "turn"]:
		_turn(0.0, Mind.GO, 0.0)
		for k in 4:
			_turn(60.0, Mind.SEEK, 1.0 + 0.1 * k)
			_turn(60.0, Mind.COIL, 1.0 + 0.1 * k)
		_turn(0.0, Mind.COIL, 0.0)
	if only in ["", "wake"]:
		_wake()
	if only in ["", "jaw"]:
		_jaw()
	print("[SLEPIEC-LISTEN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _coil(what: String, anim: String, vx: float, secs := 0.0, level := 1.0) -> void:
	_make()
	if vx != 0.0:
		_go(secs, anim, Mind.GO, vx)
		what += " (faza %.2f)" % fposmod(float(_e.get("_phase")) / TAU, 1.0)
	_reset()
	var h := _bone("Head")
	var r := _bone("RightHand")
	var l := _bone("LeftHand")
	var wind := float(Defs.DEFS["slepiec"]["lunge"]["wind"]) * level
	var t := _go(wind, anim, Mind.COIL)
	var a := _at(t, 0.15)
	_ok((h.y - (a[0] as Vector3).y) * SCR >= 15.0, "zapowiedź %s: czaszka w dół o %.0f pikseli w 0,15 s (≥ 15)" % [what, (h.y - (a[0] as Vector3).y) * SCR])
	var hands := minf(((a[1] as Vector3) - r).length(), ((a[2] as Vector3) - l).length()) * SCR
	_ok(hands >= 25.0, "zapowiedź %s: obie dłonie ruszyły o %.0f pikseli w 0,15 s (≥ 25)" % [what, hands])
	var high := maxf((a[1] as Vector3).y, (a[2] as Vector3).y)
	_ok(high < (a[0] as Vector3).y, "zapowiedź %s: dłonie niżej niż czaszka (nie zamach)" % what)
	var end := _at(t, wind)
	if vx == 0.0:
		var sunk := (((_at(t, wind - 0.15)[0] as Vector3).y - (end[0] as Vector3).y)) * SCR
		_ok(sunk >= 2.0, "zapowiedź %s: nie zastyga, przez ostatnie 0,15 s czaszka schodzi jeszcze o %.1f piksela (≥ 2)" % [what, sunk])
	_ok((h.y - (end[0] as Vector3).y) * SCR >= 12.0, "zapowiedź %s: czaszka nisko do końca (%.0f pikseli)" % [what, (h.y - (end[0] as Vector3).y) * SCR])
	_smooth("zapowiedź %s" % what)

func _perk(what: String, way: float) -> void:
	_make()
	_reset()
	var h := _bone("Head")
	var yaw := _yaw("Head")
	_hear = 1
	var t := _go(0.25, "idle", Mind.GO, 0.0, false, way)
	var a := _at(t, 0.2)
	_ok(((a[0] as Vector3).y - h.y) * SCR >= 8.0, "cichy dźwięk %s: czaszka w górę o %.0f pikseli w 0,2 s (≥ 8)" % [what, ((a[0] as Vector3).y - h.y) * SCR])
	var turned := absf(wrapf(float(a[3]) - yaw, -180.0, 180.0))
	if way < 0.0:
		_ok(turned >= 45.0, "cichy dźwięk %s: twarz do źródła, zanim ruszy ciało (%.0f°, ≥ 45)" % [what, turned])
	_smooth("cichy dźwięk %s" % what)

## Śpiący, cichy dźwięk poza zasięgiem pobudki (`heed` z enemy.gd): śpi dalej, ale czaszka idzie w górę i czeka tam, póki nasłuchuje.
func _heed(way: float) -> void:
	_make()
	_go(2.0, "sleep", Mind.REST)
	_reset()
	var h := _bone("Head").y
	_e.set("heed", Vector3(way * 90.0, 0.0, 1.0))
	var t := _go(1.2, "sleep", Mind.REST)
	var up := ((_at(t, 0.2)[0] as Vector3).y - h) * SCR
	var kept := ((_at(t, 1.2)[0] as Vector3).y - h) * SCR
	_ok(up >= 8.0 and kept >= 6.0, "cichy dźwięk przy śpiącym %s: czaszka w górę o %.0f pikseli w 0,2 s (≥ 8) i czeka tam (%.0f)" % ["z przodu" if way > 0.0 else "z tyłu", up, kept])
	_e.set("heed", Vector3.ZERO)
	_go(1.0, "sleep", Mind.REST)
	_ok(absf(_bone("Head").y - h) * SCR <= 3.0, "cichy dźwięk przy śpiącym: potem wraca do snu")
	_smooth("nasłuch przez sen")

## Marsz (A2, SPEC `stand`): stopa podporowa stoi na ziemi przez całą podporę. Do 1.7.990 klip trzymał ją w powietrzu — niższa ze stóp średnio 2 cm,
## a co dziesiątą klatkę 5 cm nad ziemią — i kotwica łapała ją dopiero pod koniec. Potem szukanie: marsz i nasłuch na przemian, z rozpędem jak w grze.
func _march(v: float) -> void:
	_make()
	_go(1.0, "walk", Mind.GO, v)
	_reset()
	var gap := []
	var turn := 0.0
	var hop := 0.0
	var was := {}
	var flight := 0
	var longest := 0
	var vel := v
	for i in 540:
		var seek := i >= 180
		var stop := seek and fmod((i - 180) * DT, 2.3) < 0.7
		vel = move_toward(vel, 0.0 if stop else v, v * DT / 0.12)
		_go(DT, "idle" if vel < 1.0 else "walk", Mind.HARK if stop else Mind.SEEK if seek else Mind.GO, vel)
		var low := minf(_lift("RightFoot"), _lift("LeftFoot"))
		if not seek:
			gap.append(low)
		flight = flight + 1 if low >= 0.15 else 0
		longest = maxi(longest, flight)
		for foot: String in ["RightFoot", "LeftFoot"]:
			var sk: Skeleton3D = _e.get("_sk")
			var now := (sk.global_transform.basis * sk.get_bone_global_pose((_e.get("_b") as Dictionary)[foot]).basis).get_rotation_quaternion()
			var y := _bone(foot).y
			if was.has(foot):
				turn = maxf(turn, rad_to_deg(now.angle_to(was[foot][0])))
				hop = maxf(hop, absf(y - float(was[foot][1])))
			was[foot] = [now, y]
	gap.sort()
	_ok(float(gap[171]) <= 0.15, "marsz %.0f px/s: niższa stopa na ziemi (w 95%% klatek najwyżej %.2f px nad nią, ≤ 0,15)" % [v, gap[171]])
	_ok(longest <= 5, "marsz %.0f px/s: przy ruszaniu i stawaniu lot najwyżej %d klatek (≤ 5)" % [v, longest])
	_ok(turn <= 28.0 and hop <= 1.8, "marsz %.0f px/s: stopa nie skacze (obrót %.0f° i %.2f px w pionie na klatkę; ≤ 28 i 1,8)" % [v, turn, hop])
	_smooth("marsz %.0f px/s" % v, v)

func _hark() -> void:
	_make()
	_go(1.0, "walk", Mind.GO, 60.0)
	_reset()
	var x := _e.position.x
	var blind: Dictionary = (load("res://scripts/enemy_blind.gd") as GDScript).get_script_constant_map()      # preload kompilowałby go przed autoloadami
	var t := []                               # jak w przeszukiwaniu: hamuje, nasłuchuje, a potem odwraca się w miejscu
	for i in int(round(float(blind["LISTEN"]) / DT)):
		t.append_array(_go(DT, "idle", Mind.HARK, maxf(0.0, 60.0 * (1.0 - (i + 1) * DT / float(blind["PACE_T"])))))
	x = _e.position.x
	var lo := INF
	var hi := -INF
	for s: Array in t:
		lo = minf(lo, float(s[3]))
		hi = maxf(hi, float(s[3]))
	_ok(hi - lo >= 40.0, "nasłuch: głowa zagląda na boki (%.0f°, ≥ 40)" % (hi - lo))
	var most := 0
	for i in t.size():
		var j := i
		while j + 1 < t.size() and ((t[j + 1][0] as Vector3) - (t[i][0] as Vector3)).length() * SCR <= 1.0:
			j += 1
		most = maxi(most, j - i)
	_ok(most * DT >= 0.25, "nasłuch: zastyga między skokami (czaszka w granicach 1 piksela przez %.2f s, ≥ 0,25)" % (most * DT))
	_go(float(blind["TURN_T"]), "idle", Mind.SEEK, 0.0, true)
	_ok(_e.position.x == x, "nasłuch: stoi")
	_smooth("nasłuch i zwrot")

func _lost() -> void:
	_make()
	_go(1.5, "walk", Mind.SEEK, 60.0)
	_go(0.6, "idle", Mind.HARK)
	_reset()
	var h := _bone("Head").y
	var t := _go(1.3, "idle", Mind.REST)       # tyle stoi, zanim wróci do domu (enemy_blind.gd LOST)
	var low := INF
	var fast := 0.0                       # największy opad w 0,1 s: nie może wyglądać jak zapowiedź szarży
	for i in t.size():
		low = minf(low, (t[i][0] as Vector3).y)
		if i >= 6:
			fast = maxf(fast, ((t[i - 6][0] as Vector3).y - (t[i][0] as Vector3).y) * SCR)
	_ok((h - low) * SCR >= 5.0 and (h - low) * SCR <= 11.0 and fast <= 2.5, "zgubił ślad: czaszka powoli opada o %.1f piksela (5–11, najszybciej %.1f w 0,1 s, ≤ 2,5)" % [(h - low) * SCR, fast])
	_smooth("zgubił ślad")

## Nowy dźwięk w trakcie „zgubił ślad”: gest gaśnie, więc cichy podnosi czaszkę tak samo wysoko jak z postoju, a zapowiedź wygląda jak zwykła.
func _lost_heard() -> void:
	for mind: int in [Mind.GO, Mind.COIL]:
		var seen := []
		for lost: bool in [false, true]:
			_make()
			if lost:
				_go(0.6, "idle", Mind.HARK)
				_go(0.8, "idle", Mind.REST)
			_reset()
			_hear += 1
			var end: Array = _go(0.25, "idle", mind)[-1]
			seen.append([(end[0] as Vector3).y, end[3], end[5]])
		var what := "zgubił ślad, potem %s dźwięk" % ("cichy" if mind == Mind.GO else "głośny")
		var head: float = (seen[1][0] - seen[0][0]) * SCR
		var hips: float = (seen[1][2] - seen[0][2]) * SCR
		var yaw := absf(wrapf(seen[1][1] - seen[0][1], -180.0, 180.0))
		_ok(absf(head) <= 3.0 and absf(hips) <= 3.0 and yaw <= 6.0, "%s: po 0,25 s jak z postoju (czaszka %+.1f, biodra %+.1f piksela, ≤ 3; głowa %.0f°, ≤ 6)" % [what, head, hips, yaw])
		_smooth(what)

## Zwrot w miejscu do dźwięku za plecami, z postoju albo z marszu, który najpierw hamuje jak w enemy_blind.gd (`_pace`, `before_slide`): głowa zaczyna
## przed barkami, stopy dochodzą krokiem i stoją, gdy kończy się postój (0,30 s), a w zapowiedzi — zanim ruszy szarża. Potem marsz w drugą stronę.
func _turn(vx: float, mind: int, secs: float) -> void:
	_make()
	var coils := mind == Mind.COIL
	var what := "zwrot %s%s" % ["z postoju" if vx == 0.0 else "z marszu", " w zapowiedzi szarży" if coils else ""]
	var stop := 0.0
	if vx != 0.0:
		_go(secs, "walk", Mind.GO if coils else mind, vx)
		what += " (faza %.2f)" % fposmod(float(_e.get("_phase")) / TAU, 1.0)
	_reset()
	var v := vx
	while v > 8.0:
		v = maxf(0.0, v - (1800.0 * DT if coils else vx * DT / 0.10))
		_go(DT, "walk", mind if coils else Mind.HARK, v, false, -1.0)
		stop += DT
	var y0 := [_yaw("Head"), _yaw("Spine2")]
	var hold := 0.3 - stop if coils else 0.3
	var t := []
	var drop := 0.0                         # px opadu stopy w klatce
	for i in int(round(hold / DT)):
		var was := [_lift("RightFoot"), _lift("LeftFoot")]
		t.append_array(_go(DT, "idle", mind, 0.0, true, -1.0))
		drop = maxf(drop, maxf(was[0] - _lift("RightFoot"), was[1] - _lift("LeftFoot")))
	var fall := 1.0 if coils else 0.6         # w zapowiedzi krok jest dwa razy szybszy
	_ok(drop <= fall, "%s: stopa zatrzymana w powietrzu opada, a nie spada (najwyżej %.2f px na klatkę, ≤ %.1f)" % [what, drop, fall])
	var body := absf(wrapf(rad_to_deg(_e.rotation.y) - 180.0, -180.0, 180.0))
	_ok(body <= 12.0, "%s: przodem do źródła, zanim ruszy (brakuje %.0f°, ≤ 12)" % [what, body])
	var lift := maxf(_lift("RightFoot"), _lift("LeftFoot"))
	_ok(lift <= 0.6, "%s: obie stopy na ziemi, zanim ruszy (%.2f px, ≤ 0,6)" % [what, lift])
	_smooth(what)
	if not coils:
		var astride := 0
		for i in 60:
			_go(DT, "walk", mind, -minf(60.0, 60.0 * (i + 1) * DT / 0.10), true, -1.0)
			astride = astride + 1 if minf(_lift("RightFoot"), _lift("LeftFoot")) >= 0.15 else astride
		_ok(astride <= 5, "%s: po zwrocie rusza bez lotu (%d klatek bez stopy na ziemi, ≤ 5)" % [what, astride])
		_smooth("%s, potem marsz" % what)
	var when := [INF, INF]
	if "--verbose" in OS.get_cmdline_user_args():
		for i in t.size():
			print("%.2f głowa %.0f barki %.0f" % [i * DT, t[i][3], t[i][4]])
	for i in t.size():
		for k in 2:
			if not is_finite(when[k]) and absf(wrapf(float(t[i][3 + k]) - float(y0[k]), -180.0, 180.0)) >= 60.0:
				when[k] = i * DT
	_ok(when[1] - when[0] >= (0.03 if coils else 0.049), "%s: głowa wyprzedza barki o %.2f s (≥ %s)" % [what, when[1] - when[0], "0,03" if coils else "0,05"])

## Drugi cichy dźwięk, gdy głowa po pierwszym właśnie opada: podnosi się stamtąd, bez szarpnięcia w dół.
func _again() -> void:
	for wait: float in [0.46, 0.55, 0.65, 0.75]:
		_make()
		_go(2.0, "sleep", Mind.REST)
		_e.set("heed", Vector3(90.0, 0.0, 1.0))
		_go(0.1, "sleep", Mind.REST)
		_e.set("heed", Vector3.ZERO)
		_go(wait - 0.1, "sleep", Mind.REST)
		_reset()
		var was := _bone("Head").y
		_e.set("heed", Vector3(90.0, 0.0, 1.0))
		var low := INF
		for s: Array in _go(0.2, "sleep", Mind.REST):
			low = minf(low, (s[0] as Vector3).y)
		_ok((was - low) * SCR <= 1.5, "drugi dźwięk po %.2f s: czaszka nie szarpie w dół (%.1f piksela, ≤ 1,5)" % [wait, (was - low) * SCR])
		_smooth("drugi dźwięk po %.2f s" % wait)

## Żuchwa (1.7.1051): kąt otwarcia w tej klatce (°).
func _gape() -> float:
	var sk: Skeleton3D = _e.get("_sk")
	var q := sk.get_bone_pose_rotation(sk.find_bone("jaw"))
	return rad_to_deg(2.0 * atan2(-q.z, q.w))

## Środek żuchwy i środek czaszki w układzie kości głowy (m modelu): żuchwa ma naprawdę odejść od czaszki, a nie tylko mieć obróconą kość.
func _chin() -> Vector3:
	var sk: Skeleton3D = _e.get("_sk")
	var i := sk.find_bone("jaw")
	return sk.get_bone_pose(i) * Vector3(0.10, -0.02, 0.0)

func _pose_for(secs: float, dt: float, anim: String, mind: int, alive := true, sp := 0, left := NAN) -> void:
	for i in int(round(secs / dt)):
		_e.motion_context({"grounded": true, "rest": mind == Mind.REST, "alive": alive, "mind": mind, "hear": _hear, "way": 1.0, "up": 0,
			"winding": is_finite(left), "windup_remaining": left - (i + 1) * dt, "windup_duration": 0.35})
		_e.pose(dt, anim, false, Color.WHITE, 0.0, 1, alive, 0.0, sp, mind == Mind.COIL, 0.0, 240.0 * dt if anim == "run" else 0.0)      # bieg bez drogi to dla modelu postój

func _jaw() -> void:
	_make()
	var sk: Skeleton3D = _e.get("_sk")
	var jaw := sk.find_bone("jaw")
	_ok(jaw >= 0 and sk.get_bone_parent(jaw) == int((_e.get("_b") as Dictionary)["Head"]), "żuchwa: kość `jaw` pod czaszką (po rig_secondary.py i bake_enemy_ao.py trzeba puścić rig_jaw.py)")
	if jaw < 0:
		return
	var mesh: MeshInstance3D = _e.get("_mesh")
	var bones: PackedInt32Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_WEIGHTS]
	var held := 0
	for i in bones.size():
		var b := mesh.skin.get_bind_bone(bones[i])
		if b < 0:
			b = sk.find_bone(mesh.skin.get_bind_name(bones[i]))
		held += 1 if b == jaw and weights[i] > 0.9 else 0
	_ok(held >= 200, "żuchwa: %d wierzchołków idzie w całości za nią (≥ 200)" % held)
	for quiet: Array in [["idle", Mind.REST], ["sleep", Mind.REST], ["walk", Mind.GO], ["walk", Mind.SEEK], ["idle", Mind.HARK], ["idle", Mind.FIGHT]]:
		_pose_for(0.5, DT, quiet[0], quiet[1])
		_ok(absf(_gape() + 8.0) < 0.1, "żuchwa: zamknięta w stanie %s/%d (%.1f°, −8)" % [quiet[0], quiet[1], _gape()])
	var shut := _chin()
	for hz: float in [30.0, 60.0, 120.0]:
		for loud: Array in [["idle", Mind.COIL, "zapowiedź"], ["run", Mind.GO, "szarża"], ["windup", Mind.FIGHT, "zamach"]]:
			_pose_for(0.5, 1.0 / hz, "idle", Mind.FIGHT)
			_pose_for(0.05, 1.0 / hz, loud[0], loud[1])
			var half := _gape()
			_pose_for(0.1, 1.0 / hz, loud[0], loud[1])
			var top := -INF
			var low := INF
			for i in int(0.25 * hz):
				_pose_for(1.0 / hz, 1.0 / hz, loud[0], loud[1])
				top = maxf(top, _gape())
				low = minf(low, _gape())
			_ok(half > 5.0 and half < 40.0 and low > 42.0 and top < 46.0 and top - low > 1.0, "żuchwa, %s, %.0f kl./s: po 0,05 s w drodze (%.0f°), od 0,15 s otwarta i drży (%.1f–%.1f°, 44 ± 1,6)" % [loud[2], hz, half, low, top])
			_pose_for(2.0 / 30.0, 1.0 / hz, "attack", Mind.FIGHT)
			_ok(absf(_gape() + 8.0) < 0.1, "żuchwa, %s, %.0f kl./s: cios zatrzaskuje ją w 0,07 s (%.1f°)" % [loud[2], hz, _gape()])
	_pose_for(0.3, DT, "idle", Mind.COIL)
	var gap := (_chin() - shut).length() * float(_e.get("_scale")) / PXM * SCR
	_ok(gap >= 5.0, "żuchwa: broda odchodzi od czaszki o %.0f pikseli (≥ 5)" % gap)
	for hz: float in [30.0, 60.0, 120.0]:
		_pose_for(0.5, 1.0 / hz, "idle", Mind.FIGHT)
		_pose_for(0.25, 1.0 / hz, "windup", Mind.FIGHT, true, 0, 0.35)
		var wide := _gape()
		_pose_for(0.1, 1.0 / hz, "windup", Mind.FIGHT, true, 0, 0.1)
		_ok(wide > 42.0 and _gape() < 0.0, "żuchwa, zamach, %.0f kl./s: 0,1 s przed ciosem jeszcze otwarta (%.1f°), w chwili ciosu już zamknięta (%.1f°)" % [hz, wide, _gape()])
	_pose_for(0.3, DT, "run", Mind.SKID)
	var skid := _gape()
	_pose_for(0.07, DT, "idle", Mind.REST, true, 4)
	_ok(skid > 42.0 and absf(_gape() + 8.0) < 0.1, "żuchwa: w hamowaniu otwarta (%.1f°), ogłuszony o ścianę zamyka ją w 0,07 s (%.1f°)" % [skid, _gape()])
	# ta sama poza z zamkniętą i otwartą paszczą (krok zegara 0): czaszka 8° w górę, a żuchwa zsunięta po łuku w przód i w dół, przed szyję
	var pair := []
	for open: float in [0.0, 1.0]:
		(_e.get("_blind") as Object).set("gape", open)
		_pose_for(DT, DT, "idle", Mind.FIGHT) if pair.is_empty() else null
		(_e.get("_blind") as Object).set("gape", open)
		_e.pose(0.0, "idle", false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)
		pair.append([sk.get_bone_pose_rotation(sk.get_bone_parent(jaw)), sk.get_bone_pose_position(jaw)])
	var up: Quaternion = (pair[0][0] as Quaternion).inverse() * (pair[1][0] as Quaternion)
	var lift := rad_to_deg(2.0 * atan2(up.z, up.w))
	_ok(absf(lift - 8.0) < 0.5, "żuchwa: przy wrzasku czaszka idzie w górę o %.1f° (8 ± 0,5)" % lift)
	var slid: Vector3 = (pair[1][1] as Vector3) - (pair[0][1] as Vector3)
	_ok(slid.distance_to(Vector3(0.050, -0.047, 0.0)) < 0.005, "żuchwa: zsuwa się w przód i w dół %s m (0,050; −0,047), więc nie wchodzi w szyję" % slid)
	_pose_for(0.3, DT, "idle", Mind.FIGHT)
	_e.die()
	_pose_for(0.3, DT, "death", Mind.REST, false)
	var dead := _gape()
	_pose_for(2.0, DT, "death", Mind.REST, false)
	_ok(absf(dead - 44.0) < 0.1 and absf(_gape() - 44.0) < 0.1, "żuchwa: po śmierci opada i zostaje bez drżenia (%.1f°, po 2 s %.1f°)" % [dead, _gape()])
	_e.revive()
	_pose_for(0.2, DT, "idle", Mind.REST)
	_ok(absf(_gape() + 8.0) < 0.1, "żuchwa: po restarcie misji znów zamknięta (%.1f°)" % _gape())

func _wake() -> void:
	_make()
	_go(2.0, "sleep", Mind.REST)
	var low := INF
	for i in 120:
		_go(DT, "sleep", Mind.REST)
		for side in ["Right", "Left"]:
			low = minf(low, _claw_low(side))
	_ok(low >= -0.5, "sen: pazury nad podłogą (najniżej %.2f px)" % low)
	_reset()
	var h := _bone("Hips").y
	_hear = 2
	var t := _go(0.25, "idle", Mind.GO)
	t.append_array(_go(1.2, "walk", Mind.GO, 60.0))
	var top := 0.0
	for i in 30:
		top += float(t[t.size() - 1 - i][5]) / 30.0
	var up := INF
	for i in t.size():
		if float(t[i][5]) >= h + (top - h) * 0.9:
			up = (i + 1) * DT
			break
	_ok(up >= 0.4 and up <= 0.8, "pobudka: biodra w górze po %.2f s (0,4–0,8)" % up)
	_smooth("pobudka")
	_go(2.0, "sleep", Mind.REST)
	var lay := _bone("Hips").y
	_reset()
	_go(0.1, "idle", Mind.GO)
	var before := _bone("Head")
	var c := _go(0.3, "idle", Mind.COIL)
	var top2 := -INF
	var hip := INF
	for s: Array in c:
		top2 = maxf(top2, (s[0] as Vector3).y)
		hip = minf(hip, float(s[5]))
	_ok(hip >= lay - 0.4, "pobudka serią: biodra nie schodzą niżej niż we śnie (%.1f px, we śnie %.1f)" % [hip, lay])
	var ahead := ((_at(c, 0.15)[0] as Vector3).x - before.x) * SCR
	_ok(ahead >= 8.0 and top2 <= before.y + 2.0 / SCR, "pobudka serią: czaszka wyrywa w przód o %.0f pikseli w 0,15 s (≥ 8), bez wstawania (w górę najwyżej %.0f)" % [ahead, (top2 - before.y) * SCR])
	_smooth("pobudka serią")
