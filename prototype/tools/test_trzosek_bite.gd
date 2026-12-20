extends SceneTree
## Kłapnięcie Trzoska w widoku 3D (raport Trzosek-AAA etap 1, 1.7.910; enemy3d.gd `_jaw_step`, `_hop_step`, `_bite_offset`, `_quad_turn`).
## Żuchwa: rozwarta w zapowiedzi (też skróconej i wydłużonej poziomem trudności), zamknięta w chwili kontaktu i we śnie, po minucie ruchu bez
## narastającego obrotu kości. Wypad: czubek pyska w klatce kontaktu sięga brzegu nogi gracza stojącego CONTACT px dalej, ale nie wchodzi za nią.
## Trafienie (`bite`): sus w tył z łapami nad ziemią, lądowanie w postawie; zatrzymany na krawędzi nie odrywa łap; pudło (`snap`) bez susa.
## Cofanie: krok wstecz stępem, bez galopu. Zwrot w postoju: 0,25–0,32 s, głowa przed barkami, każda łapa odrywa się od ziemi, przednie przed
## tylnymi; w zapowiedzi szybszy. Skóra nie wchodzi w podłogę w przyczajeniu, kontakcie ani susie.
##   godot --headless --path prototype -s tools/test_trzosek_bite.gd     → ostatni wiersz: [TRZOSEK-BITE] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const CONTACT := 14.0                        ## px: enemy_pack.gd CONTACT (skrypt używa autoloadów — sprawdzane niżej po wczytaniu)
const LEG := 0.22                            ## m: pół grubości nóg gracza w przekroju bocznym
const PAWS := ["tripo__0_Left", "tripo__0_Right", "tripo__1_Left", "tripo__1_Right"]
var Pack: GDScript                           ## enemy_pack.gd używa autoloadów: ładowany po pierwszej klatce
var _fails := 0
var _frames := 0

func _ok(cond: bool, msg: String) -> void:
	print("[TRZOSEK-BITE] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(seed_value := 11) -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", seed_value)
	if not e.setup("trzosek"):
		_ok(false, "setup trzosek")
	var sk: Skeleton3D = e.get("_sk")
	var rest := {}
	for p in PAWS:                                                   # wysokość kości palców w pozie modelu: tyle ma łapa stojąca na ziemi
		rest[p] = (sk.global_transform * sk.get_bone_global_rest(sk.find_bone(p + "_Limb_4"))).origin.y - e.global_position.y
	e.set_meta("rest", rest)
	return e

## Klatka widoku: animacja, zwrot, prędkość w świecie (px/s, ze znakiem); `left` ≥ 0 — zapowiedź z tyloma sekundami do kontaktu.
func _step(e: Node3D, anim: String, flip := false, vx := 0.0, left := -1.0, dur := 0.28) -> void:
	e.position.x += vx * PX * DT
	var info := {"grounded": true, "rest": false, "winding": left >= 0.0}
	if left >= 0.0:
		info["windup_duration"] = dur
		info["windup_remaining"] = left
	e.motion_context(info)
	e.pose(DT, anim, flip, Color.WHITE, 0.0, 1, true, 0.0, 0, false, absf(vx), absf(vx) * DT)

func _run(e: Node3D, anim: String, secs: float, flip := false, vx := 0.0) -> void:
	for i in int(round(secs / DT)):
		_step(e, anim, flip, vx)

## Zapowiedź `dur` s z wypadem 4 px w ostatniej 0,1 s; `probe` wołany po każdej klatce z czasem do kontaktu.
func _windup(e: Node3D, dur: float, probe: Callable, flip := false) -> void:
	var n := int(round(dur / DT))
	for i in n:
		var left := dur - i * DT
		_step(e, "windup", flip, (-1.0 if flip else 1.0) * (40.0 if left <= 0.1 else 0.0), left, dur)
		probe.call(left)

func _bone(e: Node3D, name: String) -> Vector3:
	var sk: Skeleton3D = e.get("_sk")
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(name)).origin

## m nad ziemią.
func _paw(e: Node3D, pre: String) -> float:
	return _bone(e, pre + "_Limb_4").y - e.global_position.y - float((e.get_meta("rest") as Dictionary)[pre])

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	Pack = load("res://scripts/enemy_pack.gd")
	_ok(is_equal_approx(float(Pack.CONTACT), CONTACT) and is_equal_approx(float(Pack.HOP_PX), Enemy3D.HOP_PX) and is_equal_approx(float(Pack.AIM_LOCK), Enemy3D.BITE_AIM),
			"stałe widoku zgodne z symulacją: kontakt %.0f px, sus %.0f px, wypad %.2f s" % [float(Pack.CONTACT), Enemy3D.HOP_PX, Enemy3D.BITE_AIM])
	_jaws()
	_reach()
	_hop()
	_backing()
	_turn()
	print("[TRZOSEK-BITE] %s (%d)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
	return true

func _jaws() -> void:
	for dur in [0.28, 0.22, 0.36]:
		var e := _make()
		_run(e, "idle", 0.6)
		var st := {"open": INF, "open_at": 0.0, "last": 0.0}
		_windup(e, dur, func(left: float) -> void:
			var j := float(e.get("_jaw"))
			if j < float(st.open):
				st.open = j
				st.open_at = left
			st.last = j)
		e.trigger("attack", "bite")
		_step(e, "idle")
		var shut := float(e.get("_jaw"))
		_ok(float(st.open) <= -14.0 and shut >= 24.0, "zapowiedź %.2f s: pysk rozwarty do %.0f° (%.2f s przed kontaktem), w kontakcie zamknięty %.0f°" % [dur, float(st.open), float(st.open_at), shut])
		e.free()
	var e := _make()
	_run(e, "sleep", 2.0)
	_ok(float(e.get("_jaw")) >= 24.0, "sen: pysk zamknięty (%.0f°)" % float(e.get("_jaw")))
	# klipy nie mają ścieżki żuchwy: kąt ma wynikać z `_jaw`, a nie dodawać się do poprzedniej klatki
	var sk: Skeleton3D = e.get("_sk")
	var bi := sk.find_bone(String(Enemy3D.SPEC["trzosek"].jaw))
	var worst := 0.0
	for round in 6:
		for s in [["idle", 0.5, 0.0], ["run", 0.7, 88.0], ["idle", 0.3, 0.0]]:
			for i in int(round(float(s[1]) / DT)):
				_step(e, String(s[0]), false, float(s[2]))
				var rest := sk.get_bone_rest(bi).basis.get_rotation_quaternion()
				worst = maxf(worst, absf(rad_to_deg(rest.angle_to(sk.get_bone_pose_rotation(bi))) - absf(float(e.get("_jaw")))))
	_ok(bi >= 0 and worst < 0.5, "żuchwa: kąt kości zgodny z zamierzonym przez 9 s ruchu (największa różnica %.2f°)" % worst)
	e.free()

func _reach() -> void:
	for flip in [false, true]:
		var e := _make()
		_run(e, "idle", 0.6, flip)
		var low := {"v": INF}
		_windup(e, 0.28, func(_left: float) -> void:
			for p in PAWS:
				low.v = minf(float(low.v), _paw(e, p)), flip)
		e.trigger("attack", "bite")
		_step(e, "idle", flip)
		var d: Vector3 = (e.muzzle_world() as Vector3) - e.global_position
		var tip := absf(d.x)
		var leg := CONTACT * PX - LEG
		_ok(tip >= leg - 0.02 and tip <= CONTACT * PX and signf(d.x) == (-1.0 if flip else 1.0),
				"kontakt%s: czubek pyska %.2f m od środka wilka — w nodze gracza (brzeg %.2f m, środek %.2f m), wysokość %.2f m" % [" w lewo" if flip else "", tip, leg, CONTACT * PX, d.y])
		_ok(d.y > 0.35 and d.y < 0.85, "kontakt%s: zęby na wysokości nogi (%.2f m)" % [" w lewo" if flip else "", d.y])
		_ok(float(low.v) > -0.03, "przyczajenie%s: łapy nie wchodzą w ziemię (najniżej %.3f m)" % [" w lewo" if flip else "", float(low.v)])
		e.free()

func _hop() -> void:
	for flip in [false, true]:
		var label := " w lewo" if flip else ""
		var back := 1.0 if flip else -1.0
		var e := _make()
		_run(e, "idle", 0.6, flip)
		_windup(e, 0.28, func(_l: float) -> void: pass, flip)
		e.trigger("attack", "bite")
		var held := 0.0
		for i in 7:                                          # zęby trzymają 0,12 s
			_step(e, "idle", flip)
			for p in PAWS:
				held = maxf(held, _paw(e, p))
		var mid := 0.0
		var high := 0.0
		for i in 18:                                         # 20 px w 0,3 s
			_step(e, "run", flip, back * 20.0 / 0.3)
			var low := INF
			for p in PAWS:
				low = minf(low, _paw(e, p))
			high = maxf(high, low)
			if i == 8:
				mid = low
		_run(e, "idle", 0.25, flip)
		var down := 0.0
		for p in PAWS:
			down = maxf(down, _paw(e, p))
		_ok(held < 0.06, "przytrzymanie%s: łapy stoją (%.3f m)" % [label, held])
		_ok(mid >= 0.06 and high <= 0.30, "sus w tył%s: w połowie drogi wszystkie łapy nad ziemią (najniższa %.2f m, w całym susie najwyżej %.2f m)" % [label, mid, high])
		_ok(down < 0.05 and float(e.get("_qguard")) > 0.9, "lądowanie%s: łapy na ziemi (%.3f m), postawa bojowa %.2f" % [label, down, float(e.get("_qguard"))])
		e.free()
	# krawędź albo ściana za wilkiem: symulacja go nie cofa, więc obraz też nie skacze
	var e := _make()
	_run(e, "idle", 0.6)
	_windup(e, 0.28, func(_l: float) -> void: pass)
	e.trigger("attack", "bite")
	var lift := 0.0
	for i in 50:
		_step(e, "idle")
		for p in PAWS:
			lift = maxf(lift, _paw(e, p))
	_ok(lift < 0.06 and float(e.get("_hop_t")) < 0.0, "sus bez miejsca z tyłu: łapy zostają na ziemi (%.3f m)" % lift)
	e.free()
	# pudło: zęby zderzają się w powietrzu, wilk hamuje i biegnie dalej
	e = _make()
	_run(e, "idle", 0.6)
	_windup(e, 0.28, func(_l: float) -> void: pass)
	e.trigger("attack", "snap")
	_step(e, "idle")
	var shut := float(e.get("_jaw"))
	var hop := false
	for i in 30:
		_step(e, "run", false, 60.0)
		hop = hop or float(e.get("_hop_t")) >= 0.0
	_ok(shut >= 24.0 and not hop, "pudło: szczęki zamknięte (%.0f°), bez susa" % shut)
	e.free()

func _backing() -> void:
	var e := _make()
	_run(e, "idle", 0.5)
	_run(e, "run", 0.2, false, -40.0)
	var ph0 := float(e.get("_phase"))
	_run(e, "run", 0.5, false, -40.0)
	var ph1 := float(e.get("_phase"))
	_ok(ph1 < ph0 - 1.0 and not bool(e.get("_gallop_on")) and float(e.get("_gallop_w")) < 0.02, "cofanie 40 px/s przodem do ofiary: krok wstecz (faza %.1f → %.1f), stępem" % [ph0, ph1])
	_run(e, "run", 0.6, false, 88.0)
	_ok(float(e.get("_phase")) > ph1 and bool(e.get("_gallop_on")), "naprzód znów galopem")
	e.free()

func _turn() -> void:
	for flip in [false, true]:
		var e := _make()
		_run(e, "idle", 1.0, flip)
		var base := {}
		for p in PAWS:
			base[p] = _paw(e, p)
		var top := {}
		var first := {}
		var lead := 0.0
		var took := 0.0
		for i in 40:
			_step(e, "idle", not flip)
			var t := (i + 1) * DT
			if absf(float(e.get("_face")) - float(e.get("_face_goal"))) > 0.001:
				took = t
				lead = maxf(lead, absf(float(e.get("_face_head")) - float(e.get("_face"))))
			for p in PAWS:
				var y := _paw(e, p) - float(base[p])
				if y > float(top.get(p, 0.0)):
					top[p] = y
					first[p] = t
		var least := INF
		for p in PAWS:
			least = minf(least, float(top.get(p, 0.0)))
		var front := maxf(float(first.get(PAWS[0], 9.0)), float(first.get(PAWS[1], 9.0)))
		var hind := minf(float(first.get(PAWS[2], 0.0)), float(first.get(PAWS[3], 0.0)))
		_ok(took >= 0.22 and took <= 0.32 and lead > 0.2, "zwrot w %s: %.2f s, głowa wyprzedza biodra (%.2f)" % ["prawo" if flip else "lewo", took, lead])
		_ok(least >= 0.04 and front < hind, "zwrot w %s: każda łapa odrywa się od ziemi (najniżej %.2f m), przednie (%.2f s) przed tylnymi (%.2f s)" % ["prawo" if flip else "lewo", least, front, hind])
		e.free()
	var e := _make()
	_run(e, "idle", 0.6)
	var n := 0
	while n < 30:
		_step(e, "windup", true, 0.0, maxf(0.28 - n * DT, 0.02))
		n += 1
		if absf(float(e.get("_face")) + 1.0) < 0.001:
			break
	_ok(n * DT <= 0.18, "zwrot w zapowiedzi: %.2f s (pysk zdąży za ofiarą)" % (n * DT))
	e.free()
