extends SceneTree
## Mokre detale Stalkera (STALKER_PLAN.md ST5.3, scripts/stalker_wet.gd) na prawdziwym modelu i jego klipach:
##   godot --headless --path prototype -s tools/test_stalker_wet.gd     → ostatni wiersz: [STALKER-WET] PASS / FAIL
## - punkty SPEC `wet_fx` leżą na siatce: końce pasm i pazurów na ich końcach, usta na twarzy, środek poduszki na spodzie stopy;
## - krople: częściej w biegu niż w miejscu, spadają i kończą na podłożu, tylko z tego, co zwisa (nie z uniesionych pazurów), a z ciała
##   ukrytego w mroku żadna; nic nie świeci i nie rzuca cienia;
## - ślina: tylko w zapowiedzi ciosu, najwyżej DROOL nitek, nie dłuższych niż DROOL_LEN, zerwana spada;
## - ślady: odcisk pod stopą, która naprawdę stanęła, w jej kierunku; smuga prawej, ciągniętej stopy; ślad niewidocznego Stalkera pojawia się
##   z opóźnieniem, schnie w PRINT_LIFE s, najstarsze znikają po przekroczeniu limitu;
## - „Ogranicz efekty” i `clear` usuwają wszystko; koszt klatki.

const Wet := preload("res://scripts/stalker_wet.gd")
const Enemy := preload("res://scripts/enemy3d.gd")
const DT := 1.0 / 60.0

var _fails := 0
var _floor := 0.0
var _marks: Array = []              ## [środek, kierunek, wymiary, tekstura, dekal]


func _check(name: String, ok: bool) -> void:
	print("[STALKER-WET] %s  %s" % ["PASS" if ok else "FAIL", name])
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _info(state: int, winding := false) -> Dictionary:
	return {"kind": "stalker", "alive": true, "winding": winding, "grounded": true, "eye_a": 1.0, "st": state, "lit_seq": 0, "bait_seq": 0, "hit_seq": 0,
		"hit_at": Vector2(2.0, -32.0), "hit_from": 0, "slow": false, "pressed": false, "look": Vector3(90.0, -12.0, 1.0), "tread": 1.0, "veil_to": Vector2(300.0, 0.0)}


func _model() -> Node3D:
	var e: Node3D = Enemy.new()
	root.add_child(e)
	e.life_seed = 4
	e.setup("stalker", true)
	return e


func _node() -> Node3D:
	var w: Node3D = Wet.new()
	root.add_child(w)
	w.rng.seed = 87
	w.floor_at = func(_p: Vector3) -> float: return _floor
	w.mark = func(at: Vector3, fwd: Vector3, size: Vector2, tex: String) -> Decal:
		var d := Decal.new()
		root.add_child(d)
		_marks.append([at, fwd, size, tex, d])
		return d
	return w


## Jedna klatka modelu: `v` px/s, stan symulacji, odsłonięcie ciała `a`.
func _pose(e: Node3D, info: Dictionary, v: float, a := 1.0) -> Array:
	e.position.x += v * Enemy.PX * DT
	e.motion_context(info)
	e.track_hits(info)
	e.pose(DT, "walk" if v > 0.0 else "idle", false, Color(1.0, 1.0, 1.0, a), 0.0, 1, true, 0.0, 0, false, v, v * DT)
	return e.take_fx()


## Wierzchołki siatki w bieżącej pozie (świat, m) i waga każdego z nich na kości `bone` (bez przedrostka).
func _skinned(e: Node3D) -> Dictionary:
	var sk: Skeleton3D = e.get("_sk")
	var mi: MeshInstance3D = e.get("_mesh")
	var skin := mi.skin
	var xf: Array[Transform3D] = []
	var names := PackedStringArray()
	for k in skin.get_bind_count():
		var b := skin.get_bind_bone(k)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(k))
		xf.append(sk.global_transform * sk.get_bone_global_pose(b) * skin.get_bind_pose(k))
		names.append(sk.get_bone_name(b).trim_prefix("mixamorig_").trim_prefix("mixamorig:"))
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bs.size() / vs.size()
	var at := PackedVector3Array()
	var main := PackedStringArray()                     # kość z największą wagą
	for v in vs.size():
		var p := Vector3.ZERO
		var best := 0.0
		var who := ""
		for k in per:
			var w := ws[v * per + k]
			if w <= 0.0:
				continue
			p += xf[bs[v * per + k]] * vs[v] * w
			if w > best:
				best = w
				who = names[bs[v * per + k]]
		at.append(p)
		main.append(who)
	return {"at": at, "main": main}


func _nearest(at: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	for q in at:
		best = minf(best, q.distance_squared_to(p))
	return sqrt(best)


func _run() -> void:
	var cfg: Dictionary = (Enemy.SPEC["stalker"] as Dictionary)["wet_fx"]
	await _points(cfg)
	_drops(cfg)
	_drool(cfg)
	_prints(cfg)
	_off(cfg)
	print("[STALKER-WET] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(1 if _fails > 0 else 0)


func _points(cfg: Dictionary) -> void:
	var e := _model()
	for _f in 90:
		_pose(e, _info(1), 0.0)
	await process_frame                                 # kości wtórne (włosy) liczą się na końcu klatki
	var m := _skinned(e)
	var at: PackedVector3Array = m["at"]
	var main: PackedStringArray = m["main"]
	var scale := float(e.get("_scale"))
	_check("siatka oskórowana na procesorze: wzrost %.2f m" % (_top(at) - _low(at)), absf(_top(at) - _low(at) - 4.2) < 0.5)
	var far := ""
	var short := ""
	for t in cfg["tips"]:
		var p: Vector3 = (e.skin_at(t) as Transform3D).origin
		var joint := (e.skin_at([t[0], 0.0, 0.0, 0.0]) as Transform3D).origin
		if _nearest(at, p) > 0.02 * scale:
			far += " %s %.3f" % [t[0], _nearest(at, p)]
		# koniec: wzdłuż kości nic z niej nie wystaje wyraźnie dalej (pazury); pasma kończą się strzępami, więc tam wystarczy siatka
		if String(t[0]).contains("Claw"):
			var reach := 0.0
			for v in at.size():
				if main[v] == String(t[0]):
					reach = maxf(reach, (at[v] - joint).dot((p - joint).normalized()))
			if absf(reach - p.distance_to(joint)) > 0.015 * scale:
				short += " %s %.3f z %.3f" % [t[0], p.distance_to(joint), reach]
	_check("końce pasm i pazurów leżą na siatce%s" % far, far == "")
	_check("punkt pazura jest na jego czubku%s" % short, short == "")
	var mouth: Vector3 = (e.skin_at(cfg["mouth"]) as Transform3D).origin
	var eyes: Vector3 = ((e.get("_eyes")[0] as Node3D).global_position + (e.get("_eyes")[1] as Node3D).global_position) * 0.5
	_check("usta na twarzy, %.2f m pod oczami" % (eyes.y - mouth.y), _nearest(at, mouth) < 0.03 * scale and eyes.y - mouth.y > 0.1 and eyes.y - mouth.y < 0.6)
	for i in 2:
		var s: Transform3D = e.skin_at(cfg["sole"][i])
		var low := INF
		for v in at.size():
			if main[v] == String(cfg["sole"][i][0]):
				low = minf(low, at[v].y)
		_check("środek poduszki %s: %.3f m nad jej spodem, palce w przód (%.2f)" % ["prawej" if i == 1 else "lewej", s.origin.y - low, s.basis.y.normalized().x],
			_nearest(at, s.origin) < 0.03 * scale and s.origin.y - low < 0.03 * scale and s.basis.y.normalized().x > 0.8)
	e.queue_free()


func _top(at: PackedVector3Array) -> float:
	var y := -INF
	for p in at:
		y = maxf(y, p.y)
	return y


func _low(at: PackedVector3Array) -> float:
	var y := INF
	for p in at:
		y = minf(y, p.y)
	return y


## Ile kropel oderwało się w `sec` s i ile doleciało; po drodze: żadna nie zeszła pod podłoże.
func _drip(cfg: Dictionary, v: float, sec: float, a := 1.0) -> Vector3i:
	var e := _model()
	var w := _node()
	var born := 0
	var under := 0
	for f in int((sec + 1.0) / DT):
		_pose(e, _info(2 if v > 60.0 else 1), v, a)
		if f * DT < 1.0:
			continue                                        # ciało zdążyło się odsłonić
		var before: int = w.stats().x
		w.follow(e, cfg, DT, false)
		born += w.stats().x - before
		w.tick(DT, false)
		for i in w.stats().x:
			if (w.get("_p") as PackedVector3Array)[i].y < _floor - 0.03:
				under += 1
	var out := Vector3i(born, int(w.landed), under)
	if v > 60.0:
		_check("cząsteczki w świecie 3D, bez cienia i bez świecenia", _plain(w))
	e.queue_free()
	w.queue_free()
	return out


func _plain(w: Node3D) -> bool:
	var mi := w.get_node("Drops") as MultiMeshInstance3D
	var m := mi.material_override as StandardMaterial3D
	return mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and not m.emission_enabled and m.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
		and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and w.find_children("*", "CanvasItem", true, false).is_empty()


func _drops(cfg: Dictionary) -> void:
	var still := _drip(cfg, 0.0, 8.0)
	var run := _drip(cfg, 88.0, 8.0)
	_check("kapie w miejscu: %d kropel w 8 s" % still.x, still.x >= 12 and still.x <= 32)
	_check("w biegu kapie częściej: %d" % run.x, run.x > still.x * 1.5 and run.x <= 80)
	_check("krople dolatują do podłoża (%d z %d) i nie schodzą pod nie" % [still.y + run.y, still.x + run.x],
		still.y + run.y >= still.x + run.x - 10 and still.z + run.z == 0)
	var dark := _drip(cfg, 88.0, 3.0, 0.2)
	_check("z ciała ukrytego w mroku nic nie kapie (%d)" % dark.x, dark.x == 0)
	# bez podłoża pod kroplą: znika po FALL m
	var w := _node()
	w.floor_at = func(_p: Vector3) -> float: return -INF
	w.drop(Vector3(0.0, 3.0, 0.0), Vector3.ZERO, 0.02)
	var lowest := 3.0
	for _f in 240:
		if w.stats().x > 0:
			lowest = minf(lowest, (w.get("_p") as PackedVector3Array)[0].y)
		w.tick(DT, false)
	_check("nad przepaścią kropla znika po %.1f m" % (3.0 - lowest), w.stats().x == 0 and 3.0 - lowest > Wet.FALL - 0.6 and 3.0 - lowest < Wet.FALL + 0.6)
	for _k in Wet.DROPS + 20:
		w.drop(Vector3(0.0, 3.0, 0.0), Vector3.ZERO, 0.02)
	w.tick(DT, false)
	_check("najwyżej %d kropel naraz" % Wet.DROPS, w.stats().x == Wet.DROPS)
	w.queue_free()
	# zapowiedź: ręce nad barkami, woda spływa po nich w dół, więc z pazurów nie kapie
	var e := _model()
	var w2 := _node()
	var info := _info(2)
	for _f in 60:
		_pose(e, info, 0.0)
	info = _info(4, true)
	e.motion_context(info)
	e.trigger("attack")
	for _f in 22:
		_pose(e, info, 0.0)
	var up := 0
	var from_claw := 0
	for t in cfg["tips"]:
		if String(t[0]).contains("Claw"):
			up += int((e.skin_at(t) as Transform3D).origin.y > (e.skin_at([t[0], 0.0, 0.0, 0.0]) as Transform3D).origin.y)
	for _k in 200:
		w2.set("_n", 0)
		w2.shed(e, cfg, Vector3.ZERO)
		if w2.stats().x == 0:
			continue
		var p: Vector3 = (w2.get("_p") as PackedVector3Array)[0]
		for t in cfg["tips"]:
			var tip: Vector3 = (e.skin_at(t) as Transform3D).origin
			if String(t[0]).contains("Claw") and tip.y > (e.skin_at([t[0], 0.0, 0.0, 0.0]) as Transform3D).origin.y and tip.distance_to(p) < 0.01:
				from_claw += 1
	_check("z uniesionych pazurów (%d z 4 w górze) nie kapie" % up, up >= 2 and from_claw == 0)
	w2.set("_n", 0)
	w2.shake(e, cfg, 7)
	_check("otrząśnięcie po lądowaniu: %d kropel naraz" % w2.stats().x, w2.stats().x >= 5 and w2.stats().x <= 7)
	e.queue_free()
	w2.queue_free()


func _drool(cfg: Dictionary) -> void:
	var e := _model()
	var w := _node()
	var info := _info(2)
	var idle := 0
	for _f in 60:
		_pose(e, info, 0.0)
		w.follow(e, cfg, DT, false)
		w.tick(DT, false)
		idle = maxi(idle, w.stats().y)
	info = _info(4, true)
	e.motion_context(info)
	e.trigger("attack")
	var most := 0
	var longest := 0.0
	var off := 0.0
	var lean := 0.0
	var first := -1
	for f in 42:                                            # 0,7 s zapowiedzi
		_pose(e, info, 0.0)
		w.follow(e, cfg, DT, true)
		w.tick(DT, false)
		most = maxi(most, w.stats().y)
		if first < 0 and w.stats().y > 0:
			first = f
		var mouth: Vector3 = (e.skin_at(cfg["mouth"]) as Transform3D).origin
		for s in (w.get("_hosts") as Dictionary)[e.get_instance_id()]["drool"]:
			var hang: Vector3 = (s["end"] as Vector3) - (s["top"] as Vector3)
			longest = maxf(longest, hang.length())
			off = maxf(off, (s["top"] as Vector3).distance_to(mouth))
			if hang.length() > 0.05:
				lean = maxf(lean, absf(Vector2(hang.x, hang.z).length() / hang.y))
	_check("ślina tylko w zapowiedzi (przedtem %d nitek), od pierwszych klatek (%d)" % [idle, first], idle == 0 and first >= 0 and first <= 3)
	_check("nitki: naraz %d, najdłuższa %.2f m, z ust (%.3f m od nich)" % [most, longest, off], most >= 2 and most <= Wet.DROOL and longest > Wet.DROOL_LEN.x * 0.8
		and longest <= Wet.DROOL_LEN.y + 0.001 and off < 0.08)
	_check("nitki zwisają, także przy odrzuceniu głowy (w bok najwyżej %.2f drogi w dół)" % lean, lean <= Wet.DROOL_LEAN + 0.01)
	var before: int = w.stats().x
	var held: int = w.stats().y
	w.follow(e, cfg, DT, false)
	_check("koniec zapowiedzi: %d nitek się zrywa i spada" % held, held > 0 and w.stats().y == 0 and w.stats().x >= before + held)
	var tone := 0
	for k in w.stats().x:
		tone += int((w.get("_spit") as PackedByteArray)[k])
	_check("zerwane nitki zostają śliną (%d), a krople wodą" % tone, tone >= held and tone < w.stats().x + 1 and not Wet.SPIT.is_equal_approx(Wet.WATER))
	e.queue_free()
	w.queue_free()


func _prints(cfg: Dictionary) -> void:
	for c in [["czatowanie", 1, 55.0], ["polowanie", 2, 88.0]]:
		var e := _model()
		var w := _node()
		_marks.clear()
		var feet := 0
		var waits: Array = []                               # [klatka odcisku, prawa]
		var worst := 0.0
		var turned := 1.0
		var smear := Vector2(INF, 0.0)
		var late := 0
		for f in 420:
			for ev in _pose(e, _info(int(c[1])), float(c[2])):
				if f < 120:
					continue
				if ev["ev"] == "step":
					w.step(e, bool(ev["light"]))
					feet += 1
				elif ev["ev"] == "drag":
					w.drag(e)
			var had := _marks.size()
			w.follow(e, cfg, DT, false)
			w.tick(DT, false)
			for k in range(had, _marks.size()):
				var mk: Array = _marks[k]
				if String(mk[3]).begins_with("wet_drag"):
					smear = Vector2(minf(smear.x, (mk[2] as Vector2).x), maxf(smear.y, (mk[2] as Vector2).x))
					continue
				var sole: Transform3D = e.skin_at(cfg["sole"][1 if String(mk[3]).ends_with("1") else 0])
				worst = maxf(worst, (mk[0] as Vector3).distance_to(sole.origin))
				turned = minf(turned, (mk[1] as Vector3).normalized().x)
				late = maxi(late, int(absf((mk[0] as Vector3).y - _floor) > 0.25))
		var prints := 0
		for mk in _marks:
			prints += int(String(mk[3]).begins_with("wet_foot"))
		_check("%s: odcisk po każdym kroku (%d z %d), pod stopą (%.3f m), palcami w przód (%.2f)" % [c[0], prints, feet, worst, turned],
			feet >= 8 and prints >= feet - 1 and prints <= feet and worst < 0.001 and turned > 0.75 and late == 0)
		_check("%s: smuga ciągniętej stopy %.1f–%.1f m" % [c[0], smear.x, smear.y], smear.x > 1.0 and smear.y < 3.8)
		e.queue_free()
		w.queue_free()
		for mk in _marks:
			(mk[4] as Node).queue_free()
	# widoczność śladu w czasie
	_check("krycie: świeży 0, potem pełne, w połowie schnięcia ok. 0,5, po %d s nic" % int(Wet.PRINT_LIFE), is_zero_approx(Wet.print_alpha(0.0, 0.0))
		and is_equal_approx(Wet.print_alpha(Wet.PRINT_IN, 0.0), 1.0) and is_equal_approx(Wet.print_alpha(Wet.PRINT_LIFE - Wet.PRINT_DRY, 0.0), 1.0)
		and absf(Wet.print_alpha(Wet.PRINT_LIFE - Wet.PRINT_DRY * 0.5, 0.0) - 0.5) < 0.01 and is_zero_approx(Wet.print_alpha(Wet.PRINT_LIFE, 0.0)))
	_check("ślad niewidocznego Stalkera: dopiero po %.1f s" % Wet.PRINT_LAG, is_zero_approx(Wet.print_alpha(Wet.PRINT_LAG, Wet.PRINT_LAG)) and Wet.print_alpha(Wet.PRINT_LAG + Wet.PRINT_IN, Wet.PRINT_LAG) > 0.99)
	var w3 := _node()
	_marks.clear()
	w3.stamp(Vector3.ZERO, Vector3.RIGHT, Vector2.ONE, "wet_foot_0", true)
	w3.stamp(Vector3.ZERO, Vector3.RIGHT, Vector2.ONE, "wet_foot_1", false)
	for _f in 60:
		w3.tick(DT, false)
	var one: int = w3.stats().z
	for _f in 90:
		w3.tick(DT, false)
	_check("po 1 s widać ślad widzianego (%d), po 2,5 s oba (%d)" % [one, w3.stats().z], one == 1 and w3.stats().z == 2)
	for _f in int(Wet.PRINT_LIFE / DT):
		w3.tick(DT, false)
	_check("po %d s ślady wyschły i zniknęły" % int(Wet.PRINT_LIFE + 2.5), w3.stats().z == 0 and (w3.get("_prints") as Array).is_empty() and (_marks[0][4] as Node).is_queued_for_deletion())
	w3.max_prints = 20
	for k in 50:
		w3.stamp(Vector3(k, 0.0, 0.0), Vector3.RIGHT, Vector2.ONE, "wet_foot_0", true)
	for _f in 75:
		w3.tick(DT, false)
	var left: Array = w3.get("_prints")
	_check("limit śladów: zostaje %d najnowszych z 50" % left.size(), left.size() == 20 and is_equal_approx((left[0][0] as Decal).position.x, 0.0) and left[19][0] == _marks[_marks.size() - 1][4])
	w3.queue_free()


func _off(cfg: Dictionary) -> void:
	var e := _model()
	var w := _node()
	_marks.clear()
	for _f in 60:
		_pose(e, _info(1), 0.0)
	w.shake(e, cfg, 6)
	w.stamp(Vector3.ZERO, Vector3.RIGHT, Vector2.ONE, "wet_foot_0", true)
	for _f in 30:
		_pose(e, _info(4, true), 0.0)
		w.follow(e, cfg, DT, true)
		w.tick(DT, false)
	var on: Vector3i = w.stats()
	w.tick(DT, true)
	_check("„Ogranicz efekty” usuwa krople, ślinę i ślady %s" % str(on), on.y > 0 and on.z == 1 and w.stats() == Vector3i.ZERO and (w.get("_mm") as MultiMesh).visible_instance_count == 0
		and (_marks[0][4] as Node).is_queued_for_deletion())
	# model wyszedł z kadru: nitki się zrywają, a po powrocie w innym miejscu krople nie dostają prędkości przeskoku
	w.follow(e, cfg, DT, true)
	w.tick(DT, false)
	w.tick(DT, false)
	_check("poza kadrem nitek nie ma", w.stats().y == 0)
	w.clear()
	e.position.x += 40.0
	var fast := 0.0
	for _f in 120:
		w.follow(e, cfg, DT, false)
		for i in w.stats().x:
			fast = maxf(fast, absf((w.get("_v") as PackedVector3Array)[i].x))
		w.tick(DT, false)
	_check("po przeniesieniu krople nie lecą w bok (%.2f m/s)" % fast, fast < 1.0)
	var t0 := Time.get_ticks_usec()
	for _f in 600:
		w.follow(e, cfg, DT, true)
		w.tick(DT, false)
	var ms := float(Time.get_ticks_usec() - t0) / 600.0 / 1000.0
	_check("koszt klatki z kroplami i śliną: %.3f ms" % ms, ms < 1.0)
	e.queue_free()
	w.queue_free()
