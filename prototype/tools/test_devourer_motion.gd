extends SceneTree
## Ruch Żercy bez mapy i bez okna (raport Zerca-AAA etap 2): obie dłonie na kostkach ofiary w 3D — w chodzie, w skoku na stopień i w klipie
## chwytu, podparta stopa bez poślizgu, stopa cofnięta z krawędzi, stopień terenu to nie strop, kroki i szurnięcia dopiero po ujawnieniu,
## ofiara na gruncie (player.gd `drag_line`), Skoczek bez nowych reguł.
##   godot --headless --path prototype -s tools/test_devourer_motion.gd
const Enemy := preload("res://scripts/enemy3d.gd")
const PX := 1.8 / 22.0
const SPEED := 57.0                 ## px/s: ciągnięcie (95 × 0,6)

var _fail := 0
var _n := 0

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, ok: bool, info := "") -> void:
	_n += 1
	_fail += int(not ok)
	print("[DEVOURER-MOTION] %s  %s%s" % ["PASS" if ok else "FAIL", label, "" if info == "" else "  (%s)" % info])

func _run() -> void:
	await process_frame
	if "--strike" in OS.get_cmdline_user_args():                # sam cios, klatka po klatce
		_strike()
		quit(1 if _fail > 0 else 0)
		return
	for side in [1.0, -1.0]:
		for hz in [30.0, 60.0, 144.0]:
			_grip(side, hz)
	_claws()
	_edge_foot()
	_step_is_not_ceiling()
	_steps()
	_stop()
	for speed in [57.0, 65.5, 95.0, 109.0]:                 # ciągnięcie i pościg, zwykły i trudny poziom
		for hz in [30.0, 45.0, 60.0, 144.0]:
			_march(speed, hz)
	_strike()
	_after_strike()
	_feast()
	_hits()
	_corpse()
	_lay()
	var j: Node3D = _make("skoczek")
	check("Skoczek: bez stóp szukających krawędzi", not j.edge_feet())
	j.free()
	print("[DEVOURER-MOTION] ==== %s (%d/%d) ====" % ["PASS" if _fail == 0 else "FAIL", _n - _fail, _n])
	quit(1 if _fail > 0 else 0)

func _make(kind: String) -> Node3D:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.setup(kind)
	return e

func _at(e: Node3D, bone: String) -> Vector3:
	return e._sk.global_transform * e._gp(e._b[bone]).origin

## Czas do posiłku widać po Żercy: nachyla się nad ofiarą tym częściej, im bliżej końca, a szarpie ją pyskiem dopiero w legowisku na sam koniec.
func _feast() -> void:
	var e := _make("zerca")
	var bends := [0, 0]                                     # w pierwszych i ostatnich 8 s marszu
	var up := true
	var ate_early := false
	var step := 0.0
	var head := Vector3.INF
	var eat := 0.0
	for f in 1200:
		var t := f / 60.0
		var still := t > 15.0
		if not still: e.position.x -= SPEED * PX / 60.0
		e.motion_context({"tread": 1.0, "sp": 1, "drag_to": 1.0, "drag_feet": _ankles(e, 1.0), "prey_t": 20.0 - t})
		e.pose(1.0 / 60.0, "idle" if still else "walk", true, Color.WHITE, 0.0, 1, true, 0.0, 1, false, 0.0 if still else SPEED)
		if up and e._bend_w > 0.7:
			up = false
			if t < 7.5: bends[0] += 1
			elif t >= 7.5 and t < 15.0: bends[1] += 1
		elif e._bend_w < 0.3: up = true
		if t < 16.5: ate_early = ate_early or e._eat_w > 0.0
		eat = maxf(eat, e._eat_w)
		var h := _at(e, "Head") - e.position
		if t > 1.0 and head != Vector3.INF: step = maxf(step, h.distance_to(head) / PX)
		head = h
	e.free()
	check("ciągnie: nachyla się nad ofiarą coraz częściej", bends[0] >= 2 and bends[1] >= bends[0] * 2, str(bends))
	check("posiłek: szarpie ją pyskiem tylko w legowisku, w ostatnich sekundach", eat == 1.0 and not ate_early)
	check("nachylenie i posiłek: głowa bez skoku", step < 1.6, "%.2f px na klatkę" % step)

## Trafienie widać i nie zatrzymuje go: kula w tułów szarpie łapy, w głowę odrzuca samą głowę, śrut i wybuch mocniej.
func _hits() -> void:
	var out := {}
	for c in [["bez trafienia", -1], ["tułów", 0], ["głowa", 1], ["śrut", 2]]:
		var e := _make("zerca")
		e.life_seed = 11
		var pit := 0.0
		var body := 0.0
		for f in 90:
			e.position.x -= SPEED * PX / 60.0
			e.motion_context({"tread": 1.0, "sp": 0})
			if f == 60 and int(c[1]) >= 0: e.hit(-1.0, int(c[1]))
			e.pose(1.0 / 60.0, "walk", true, Color.WHITE, 0.0, 1, true, 0.0, 0, false, SPEED)
			if f >= 60:
				pit = maxf(pit, absf(e._hd_x.x))
				body = maxf(body, e._lj_w)
		out[c[0]] = [rad_to_deg(pit), body]
		e.free()
	check("trafienie w głowę odrzuca głowę, w tułów nie", out["głowa"][0] > 12.0 and out["tułów"][0] < 1.0 and out["bez trafienia"][0] == 0.0, str(out))
	check("trafienie szarpie łapę, śrut mocniej", out["tułów"][1] > 0.4 and out["śrut"][1] > out["tułów"][1] * 1.3 and out["bez trafienia"][1] == 0.0, str(out))

## Zwłoki leżą na plecach, a nie siedzą: czaszka i grzbiet przy ziemi.
func _corpse() -> void:
	for dir in [1.0, -1.0]:
		var e := _make("zerca")
		e.life_seed = 11
		e.corpse_hold = 30.0
		for f in 12: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		e.die(dir)
		for f in 240: e.pose(1.0 / 60.0, "death", false, Color.WHITE)
		var head: Transform3D = e._sk.global_transform * e._gp(e._b["Head"])
		var chest := _at(e, "Spine2")
		var face: float = head.basis.y.normalized().y          # oś czaszki: 1 = sterczy w górę
		check("zwłoki (%s): leży z głową przy ziemi" % ("w lewo" if dir > 0.0 else "w prawo"), head.origin.y / PX < 4.5 and chest.y / PX < 5.5 and face < 0.0,
			"głowa %.1f px, pierś %.1f px, czaszka %.2f" % [head.origin.y / PX, chest.y / PX, face])
		e.free()

## Kostki ofiary po stronie `side`: 0,68 m od osi Żercy, jak w grze; `down` — ofiara tyle m niżej.
func _ankles(e: Node3D, side: float, down := 0.0) -> Array:
	var c := e.global_position + Vector3(side * Enemy.DRAG_REACH_M, 0.55 - down, 0.0)
	return [c + Vector3(0, 0, -0.39), c + Vector3(0.05, 0, 0.24)]

## Dalsza dłoń na dalszej kostce, bliższa na bliższej: odległość nadgarstka od kostki (m).
func _gap(e: Node3D, ank: Array) -> float:
	var h := [_at(e, "LeftHand"), _at(e, "RightHand")]
	if h[0].z > h[1].z: h.reverse()
	return maxf(h[0].distance_to(ank[0]), h[1].distance_to(ank[1]))

func _grip(side: float, hz: float) -> void:
	var e := _make("zerca")
	var dt := 1.0 / hz
	var worst := {"chód": 0.0, "skok": 0.0, "stopień niżej": 0.0}
	var slip := 0.0
	var jump := 0.0
	var tail := -INF                                        # najwyższa stopa w skoku na stopień (m nad poziomem stóp w staniu)
	var was := {}
	var hop := 0.0                                          # najdłuższy ruch stopy względem ciała przy wybiciu i lądowaniu (px na klatkę)
	var foot_was := {}
	var prev: Array = []
	for f in int(hz * 4.0):
		var t := f * dt
		var mode := "chód" if t < 2.0 else ("skok" if t < 2.5 else "stopień niżej")
		var down := 0.0 if mode != "stopień niżej" else minf((t - 2.5) * 3.0, 0.45)
		e.position.x -= side * SPEED * PX * dt
		var ank := _ankles(e, side, down)
		e.motion_context({"drag_to": side, "drag_feet": ank})
		var vy := -160.0 if mode == "skok" else 0.0
		e.pose(dt, "jump" if mode == "skok" else "walk", side > 0.0, Color.WHITE, 0.0, 1, true, vy, 0, false, SPEED)
		if t > 0.5:
			worst[mode] = maxf(worst[mode], _gap(e, ank))
			var hands := [_at(e, "LeftHand") - e.position, _at(e, "RightHand") - e.position]
			if not prev.is_empty():
				for i in 2: jump = maxf(jump, (hands[i] as Vector3).distance_to(prev[i]) / PX * minf(hz, 60.0) / 60.0)
			prev = hands
		for s in ["Left", "Right"]:
			var at := _at(e, s + "Foot")
			if mode == "skok": tail = maxf(tail, at.y - e.global_position.y)
			if t > 1.9 and t < 2.7 and foot_was.has(s):
				hop = maxf(hop, (at - e.position).distance_to(foot_was[s]) / PX * minf(hz, 60.0) / 60.0)
			foot_was[s] = at - e.position
			var u := fposmod((e._phase + (PI if s == "Right" else TAU)) / TAU, 1.0)
			var down_now := mode == "chód" and t > 0.5 and u > 0.54 and u < 0.96
			if down_now and was.has(s):
				slip = maxf(slip, absf(at.x - (was[s] as Vector3).x) / PX * hz / 60.0)
			if down_now: was[s] = at
			else: was.erase(s)
	var tag := "%s, %d kl./s" % ["w lewo" if side > 0.0 else "w prawo", int(hz)]
	for mode in worst:
		check("obie dłonie na kostkach, %s: %s" % [mode, tag], float(worst[mode]) < 3.0 * PX, "%.3f m" % worst[mode])
	check("skok na stopień: stopy podkurczone pod tułowiem, nie w poziomie: %s" % tag, tail < 0.75, "%.2f m" % tail)
	check("wybicie i lądowanie: stopy bez skoku: %s" % tag, hop < 4.5, "%.1f px na klatkę" % hop)
	check("dłonie bez skoku: %s" % tag, jump < 4.0, "%.1f px na klatkę" % jump)
	check("podparta stopa stoi: %s" % tag, slip < 0.15, "%.2f px na klatkę" % slip)
	e.free()

## Pazury zaciśnięte na nodze przez cały chwyt, także w krzyku porwania i przy trafieniu, a dłoń skierowana w dół; bez ofiary zwykły zwis.
func _claws() -> void:
	var e := _make("zerca")
	var open := INF
	var up := -INF
	for f in 90:
		if f == 30: e.trigger("attack", "snatch")
		if f == 70: e.hit(1.0)
		var ank := _ankles(e, 1.0)
		e.motion_context({"drag_to": 1.0, "drag_feet": ank})
		e.pose(1.0 / 60.0, "walk", true, Color.WHITE, 0.0, 1, true, 0.0, 0, true, SPEED)
		if f > 25:
			open = minf(open, e._claw_k)
			for c in e._claws:
				if int(c[3]) == 2: up = maxf(up, (e._sk.global_transform * e._gp(int(c[0])).origin).y - _at(e, "LeftHand" if float(c[4]) > 0.0 else "RightHand").y)
	check("pazury zaciśnięte na kostkach", open > 0.9, "zgięcie %.2f" % open)
	check("palce schodzą po nodze w dół", up < 0.03, "%.2f m nad nadgarstkiem" % up)
	e.free()

## Stopa nad pustką staje na gruncie wskazanym przez widok (`dx`), płynnie; `ground_probes` pyta dalej o miejsce bez cofnięcia.
func _edge_foot() -> void:
	var e := _make("zerca")
	for f in 30:
		e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var free: Vector3 = _at(e, "LeftFoot")
	var probe: Vector3 = e.ground_probes()["Left"]
	var step := 0.0
	var last := free.x
	for f in 30:
		e.ground_profile = {"Left": {"height": 0.0, "normal": Vector3.UP, "dx": 0.5}}
		e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		step = maxf(step, absf(_at(e, "LeftFoot").x - last))
		last = _at(e, "LeftFoot").x
	check("stopa cofa się z krawędzi na grunt", absf(last - free.x - 0.5) < 0.06, "%.2f m" % (last - free.x))
	check("stopa cofa się płynnie", step < 2.0 * PX, "%.2f px na klatkę" % (step / PX))
	check("sonda gruntu pyta o miejsce sprzed cofnięcia", absf((e.ground_probes()["Left"] as Vector3).x - probe.x) < 0.06)
	e.free()

## Ciągnie tyłem na stopień terenu: nie kuca przed nim jak przed niskim stropem i biodra nie skaczą.
func _step_is_not_ceiling() -> void:
	var e := _make("zerca")
	e.body_half = 7.0
	e.ceiling = func(x: float, limit: float) -> float: return 0.0 if e.position.x / PX + x < -40.0 else limit
	var low := INF
	var hi := -INF
	for f in 60:
		if e.position.x / PX > -32.0: e.position.x -= SPEED * PX / 60.0
		e.motion_context({"drag_to": 1.0, "drag_feet": _ankles(e, 1.0)})
		e.pose(1.0 / 60.0, "walk", true, Color.WHITE, 0.0, 1, true, 0.0, 0, false, SPEED)
		if f > 20:
			low = minf(low, _at(e, "Hips").y)
			hi = maxf(hi, _at(e, "Hips").y)
	check("przed stopniem terenu nie kuca", (hi - low) / PX < 2.0, "biodra %.1f px" % ((hi - low) / PX))
	e.free()

## Jeden model przez całą kolej: skrada się, ujawnia, ciągnie, chowa po posiłku i znów skrada — jak w grze, bez nowego modelu na każdy stan.
func _steps() -> void:
	var e := _make("zerca")
	e.fx_on = true
	var out: Array = []
	for c in [["ukryty", 0.0, 0.0, 2], ["ujawniony", 1.0, 0.0, 0], ["ciągnie", 1.0, 1.0, 1], ["schowany po posiłku", 0.0, 0.0, 2]]:
		var n := 0
		var haul := 0
		for f in 120:
			e.position.x -= SPEED * PX / 60.0
			e.motion_context({"tread": c[1], "sp": c[3], "drag_to": c[2], "drag_feet": _ankles(e, 1.0) if c[2] != 0.0 else []})
			if f == 0 and c[3] == 2: check("%s: poza ciągnięcia od zera" % c[0], e._drag_w == 0.0)
			e.pose(1.0 / 60.0, "walk", true, Color.WHITE, 0.0, 1, true, 0.0, c[3], false, SPEED)
			for ev in e.take_fx():
				if ev["ev"] == "step":
					n += 1
					haul += int(float(ev.get("haul", 0.0)) != 0.0)
		out.append([n, haul])
	e.free()
	check("w ukryciu ani jednego kroku, także po posiłku", out[0][0] == 0 and out[3][0] == 0, str(out))
	check("po ujawnieniu kroki, bez szurnięć ciała", out[1][0] >= 3 and out[1][1] == 0)
	check("ciągnie: szurnięcie ciała z krokami, gdy tylko ją chwyci", out[2][0] >= 3 and out[2][1] >= out[2][0] - 2, str(out[2]))      # dwa kroki obrotu ku niej są jeszcze bez ofiary

## Zatrzymanie i ruszenie z ofiarą: stopy dochodzą na miejsce krokiem, po jednej, a stojąca się nie ślizga.
func _stop() -> void:
	for hz in [30.0, 60.0, 144.0]:
		var e := _make("zerca")
		var slip := 0.0
		var jump := 0.0
		var both := 0
		var was := {}
		for f in int(hz * 3.0):
			var walks := int(f / (hz * 0.75)) % 2 == 0
			if walks: e.position.x -= SPEED * PX / hz
			e.motion_context({"drag_to": 1.0, "drag_feet": _ankles(e, 1.0)})
			e.pose(1.0 / hz, "walk" if walks else "idle", true, Color.WHITE, 0.0, 1, true, 0.0, 1, false, SPEED if walks else 0.0)
			var up := 0
			for s in ["Left", "Right"]:
				var st: Dictionary = e._foot_hold[s]
				var down := float(st["t"]) >= 1.0 and not bool(st["up"])
				var at := _at(e, s + "Foot")
				up += int(not down)
				if was.has(s) and f > int(hz * 0.5):
					jump = maxf(jump, at.distance_to(was[s][0]) / PX * minf(hz, 60.0) / 60.0)
					if down and was[s][1]: slip = maxf(slip, absf(at.x - (was[s][0] as Vector3).x) / PX * hz / 60.0)
				was[s] = [at, down]
			both += int(up == 2 and f > int(hz * 0.5))
		check("zatrzymanie i ruszenie: podparta stopa stoi, %d kl./s" % int(hz), slip < 0.15, "%.2f px na klatkę" % slip)
		check("zatrzymanie i ruszenie: stopy krokiem, bez skoku, %d kl./s" % int(hz), jump < 4.5 and both <= int(hz * 0.27), "%.1f px na klatkę, obie w kroku %d klatek" % [jump, both])
		e.free()

## Równy marsz: każda stopa ląduje od razu na swoim miejscu, bez kroku poprawkowego, który przy 95 px/s trwa dłużej niż cała podpora.
func _march(speed: float, hz: float) -> void:
	var e := _make("zerca")
	var drag := speed < 80.0
	var fixes := 0
	var both := 0
	var slip := 0.0
	var was := {}
	for f in int(hz * 4.0):
		e.position.x -= speed * PX / hz
		e.motion_context({"drag_to": 1.0 if drag else 0.0, "drag_feet": _ankles(e, 1.0) if drag else []})
		e.pose(1.0 / hz, "walk", true, Color.WHITE, 0.0, 1, true, 0.0, 1 if drag else 0, false, speed)
		if f < int(hz): continue
		var up := 0
		for s in ["Left", "Right"]:
			var st: Dictionary = e._foot_hold[s]
			var down := float(st["t"]) >= 1.0 and not bool(st["up"])
			fixes += int(float(st["t"]) < 1.0)
			up += int(not down)
			var x := _at(e, s + "Foot").x
			if was.has(s) and down and was[s][1]: slip = maxf(slip, absf(x - float(was[s][0])) / PX * hz / 60.0)
			was[s] = [x, down]
		for s in ["LeftHand", "RightHand"]:
			if not drag: fixes += int(float(e._foot_hold[s]["t"]) < 1.0)
		both += int(up == 2)
	check("marsz %.1f px/s, %d kl./s: bez kroków poprawkowych, zawsze któraś stopa stoi i się nie ślizga" % [speed, int(hz)], fixes == 0 and both == 0 and slip < 0.15,
		"w poprawce %d klatek, obie w górze %d, poślizg %.2f px" % [fixes, both, slip])
	e.free()

## Cios przy stojącym graczu (raport Zerca-AAA O7, uwaga krytyka etapu 3): staje STOP_GAP px przed nim; w zapowiedzi i ciosie czaszka nie zasłania mu głowy,
## a pazury kończą się na nim, a nie za plecami.
func _strike() -> void:
	var e := _make("zerca")
	var gap: float = (load("res://scripts/enemy_devourer.gd") as Script).get_script_constant_map()["STOP_GAP"]
	var mains: PackedInt32Array = e._hull_mains()
	var hand := {}
	for i in e._sk.get_bone_count():
		var b: int = i
		while b >= 0 and b != int(e._b["LeftHand"]) and b != int(e._b["RightHand"]): b = e._sk.get_bone_parent(b)
		if b >= 0: hand[i] = true
	for f in 30: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	var skull := -INF
	var claw := -INF
	var was := {}
	var jump := [0.0, ""]                                # głowa, tułów, biodra przez cały cios i dłonie poza klatką uderzenia
	var hit := 0.0                                       # dłonie w klatce uderzenia: odrywają się od gruntu i już są na graczu
	for f in 48:
		if f < 24:
			e.motion_context({"windup_remaining": 0.4 - f / 60.0, "windup_duration": 0.4})
			e.pose(1.0 / 60.0, "windup", false, Color.WHITE)
		else:
			if f == 24:
				e.motion_context({"windup_remaining": INF})
				e.trigger("attack")
			e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		var front := Vector2(-INF, -INF)
		var poses := {}
		for i in e._hull.size():
			var head := mains[i] == int(e._b["Head"])
			if not head and not hand.has(mains[i]): continue
			var x: float = (e._sk.global_transform * e._hull_point(e._hull[i], poses)).x / PX
			if head: front.x = maxf(front.x, x)
			else: front.y = maxf(front.y, x)
		for k in ["Head", "Spine2", "Hips", "LeftHand", "RightHand"]:
			var at: Vector2 = Vector2(_at(e, k).x, _at(e, k).y) / PX
			var d := at.distance_to(was.get(k, at))
			was[k] = at
			if f == 24 and k.ends_with("Hand"): hit = maxf(hit, d)
			elif d > jump[0]: jump = [d, "%s f=%d" % [k, f]]
		if f >= 4: skull = maxf(skull, front.x)                # wcześniej wychodzi dopiero z pozy spoczynku
		claw = maxf(claw, front.y)
		if "--strike" in OS.get_cmdline_user_args(): print("cios f=%d czaszka %.1f pazury %.1f głowa %.1f,%.1f biodra %.1f dłoń %.1f,%.1f" % [f, front.x, front.y, _at(e, "Head").x / PX, _at(e, "Head").y / PX, _at(e, "Hips").x / PX, _at(e, "LeftHand").x / PX, _at(e, "LeftHand").y / PX])
	check("cios: czaszka zostaje przed głową gracza", skull < gap - 1.0, "%.1f px, gracz na %.1f" % [skull, gap])
	check("cios: bez skoku pozy, od początku zapowiedzi", jump[0] < 4.05, "%.1f px (%s) na klatkę" % jump)
	check("cios: w klatce uderzenia dłonie najwyżej 6 px", hit < 6.0, "%.1f px" % hit)
	check("cios: pazury kończą się na graczu", claw > gap - 2.0 and claw < gap + 3.5, "%.1f px, gracz na %.1f" % [claw, gap])
	e.free()

## Po ciosie łapa wraca z pozy ciosu na swoje miejsce, a nie na miejsce sprzed ciosu, od którego Żerca już odszedł.
func _after_strike() -> void:
	var e := _make("zerca")
	for f in 30: e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
	e.trigger("attack")
	var back := 0.0
	for f in 90:
		if f < 30: e.position.x += 0.02
		e.pose(1.0 / 60.0, "idle", false, Color.WHITE)
		if e._clip == "": back = maxf(back, e.position.x + float(e._sk.get_bone_global_rest(e._b["LeftHand"]).origin.x) * e._sk.global_transform.basis.x.x - _at(e, "LeftHand").x)
	check("po ciosie z krokiem w przód łapa nie wraca na stare miejsce", back < 0.12, "%.2f m za swoim miejscem" % back)
	e.free()

## `drag_line`: profil gruntu co 1 px. Ciało nie wchodzi w grunt i leży na nim (albo wisi z rąk, gdy Żerca stoi wyżej, niż sięga).
func _lay() -> void:
	var P = load("res://scripts/player.gd")
	var n: int = P.DRAG_TO - P.DRAG_FROM + 1
	var worst_in := 0.0
	var worst_gap := 0.0
	var cases := {}
	for h: float in [-16.0, -8.0, 8.0, 16.0]:
		for edge in range(-1, n + 1):
			var prof := PackedFloat32Array()
			for i in n: prof.append(0.0 if i < edge else h)
			cases["%.0f/%d" % [h, edge]] = prof
	for slope: float in [-0.5, 0.5]:
		var prof := PackedFloat32Array()
		for i in n: prof.append(slope * float(i + P.DRAG_FROM))
		cases["zbocze %.1f" % slope] = prof
	for key in cases:
		var prof: PackedFloat32Array = cases[key]
		var l: Vector2 = P.drag_line(prof)
		var gap := INF
		for i in P.DRAG_UNDER.size():
			var s: float = P.DRAG_HOLD + i
			var x: float = s * cos(l.y) - float(P.DRAG_UNDER[i]) * sin(l.y)
			var y: float = l.x + s * sin(l.y) + float(P.DRAG_UNDER[i]) * cos(l.y)
			var over := INF                                      # nad gruntem: w pionie albo do krawędzi w poziomie (3 px)
			for dx in [0, -1, 1, -2, 2, -3, 3]:
				var g: float = prof[clampi(roundi(x) - P.DRAG_FROM + dx, 0, n - 1)]
				if dx == 0: over = y - g
				elif over < 0.0 and y - g >= 0.0: over = maxf(over, -absf(dx))
			gap = minf(gap, over)
		worst_in = minf(worst_in, gap)
		worst_gap = maxf(worst_gap, gap)
	check("ciało na gruncie w %d ułożeniach stopnia i zbocza: nie wchodzi w niego" % cases.size(), worst_in > -1.6, "%.2f px" % worst_in)
	check("ciało leży na gruncie, nie wisi", worst_gap < 3.0, "%.2f px" % worst_gap)
	var flat := PackedFloat32Array()
	for i in n: flat.append(0.0)
	check("równy grunt: ciało płasko", (P.drag_line(flat) as Vector2) == Vector2.ZERO)
