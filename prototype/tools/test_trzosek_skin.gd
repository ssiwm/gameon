extends SceneTree
## Trzosek: skóra i detale ciała w widoku 3D (raport Trzosek-AAA etap 5, 1.7.917; body_wounds.gd, enemy3d.gd, stalker_wet.gd `spit`).
## Rany przypięte do kości: leżą na skórze pod punktem trafienia, idą z ciałem w biegu i po śmierci, najwyżej 3, kolejne trafienia je pogłębiają,
## strużka rośnie i staje. Krew na pysku dopiero po celnym ugryzieniu (nie po kłapnięciu w powietrze). Para po biegu, a nie po kilku krokach; jedzący
## nie paruje. Ślina tylko w postawie bojowej i zapowiedzi. Po ożywieniu ciało czyste. Dane skóry gotowe przed pierwszą kulą. Wołek bez zmian (rany w UV).
## Szyja modelu 20k (raport trzosek-model-2026-12-20, `prep_enemy3d.py` SMOOTH): w klipach upadku, trafień i ataku skinning nie zgniata skóry szyi
## w jednym pasie — krawędzi poza 0,6–1,5 długości najwyżej NECK_BAD % (bez wygładzenia wag 5–6 %, z nim ok. 4 %), w spoczynku i chodzie prawie wcale.
##   godot --headless --path prototype -s tools/test_trzosek_skin.gd     → ostatni wiersz: [TRZOSEK-SKIN] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const BodyWounds := preload("res://scripts/body_wounds.gd")
const Wet := preload("res://scripts/stalker_wet.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const NECK := ["Spine_3", "Spine_4", "Head_0", "Head_1", "bone_12"]   ## kości szyi z Tripo (nazwy z przedrostkiem `tripo::` albo bez)
const NECK_BAD := 4.6                       ## %: najwięcej krawędzi szyi ściśniętych < 0,6 albo rozciągniętych > 1,5 w najgorszej klatce klipu
var _fails := 0
var _frames := 0
var _seq := 0

func _ok(cond: bool, msg: String) -> void:
	print("[TRZOSEK-SKIN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(kind := "trzosek") -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", 11)
	if not e.setup(kind):
		_ok(false, "setup " + kind)
	_seq = 0
	_go(e, "idle", 0.5)
	return e

## Jedna klatka jak w view3d.gd `_sync_enemies`; zwraca zdarzenia efektów.
func _step(e: Node3D, anim: String, vx := 0.0, extra := {}) -> Array:
	var info := {"grounded": true, "rest": false, "alive": true, "hit_seq": _seq, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": 1.0}
	info.merge(extra, true)
	e.position.x += vx * PX * DT
	e.motion_context(info)
	e.track_hits(info)
	e.pose(DT, anim, vx < 0.0, Color.WHITE, 0.0, 1, true, 0.0, 0, false, absf(vx), absf(vx) * DT)
	return e.take_fx()

func _go(e: Node3D, anim: String, secs: float, vx := 0.0, extra := {}) -> Array:
	var out: Array = []
	for i in int(round(secs / DT)):
		for ev in _step(e, anim, vx, extra):
			out.append([i * DT, ev])
	return out

func _hit(e: Node3D, at: Vector2, hp := 0.8) -> void:
	_seq += 1
	_step(e, "idle", 0.0, {"hit_at": at, "hp_frac": hp})

func _par(e: Node3D, name: String) -> Variant:
	return ((e.get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter(name)

## Wierzchołki skóry w bieżącej pozie (świat, m).
func _skin(e: Node3D) -> PackedVector3Array:
	var sk: Skeleton3D = e.get("_sk")
	var mi: MeshInstance3D = e.get("_mesh")
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var per := bs.size() / vs.size()
	var xf: Array[Transform3D] = []
	for k in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(k)
		if b < 0:
			b = sk.find_bone(mi.skin.get_bind_name(k))
		xf.append(sk.global_transform * sk.get_bone_global_pose(b) * mi.skin.get_bind_pose(k))
	var out := PackedVector3Array()
	for v in vs.size():
		var p := Vector3.ZERO
		for j in per:
			p += (xf[bs[v * per + j]] * vs[v]) * ws[v * per + j]
		out.append(p)
	return out

## Największa odległość ran (shader) od najbliższego wierzchołka skóry, m.
func _off_skin(e: Node3D) -> float:
	var skin := _skin(e)
	var at: PackedVector4Array = _par(e, "pin_at")
	var worst := 0.0
	for i in int(_par(e, "pin_n")):
		var p := Vector3(at[i].x, at[i].y, at[i].z)
		var best := INF
		for v in skin:
			best = minf(best, v.distance_squared_to(p))
		worst = maxf(worst, sqrt(best))
	return worst

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	_wounds()
	_maw()
	_restart()
	_breath()
	_spit()
	_cost()
	_neck()
	print("[TRZOSEK-SKIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true

func _wounds() -> void:
	var e := _make()
	_ok((Enemy3D._wound_cache as Dictionary).has("trzosek") and (Enemy3D._muzzle_cache as Dictionary).has("trzosek"), "dane skóry i pyska gotowe po budowie modelu, przed pierwszą kulą")
	_ok(float(_par(e, "sheen")) > 0.02, "mokry mięsień: odbicie na wprost %.3f (inni 0.015)" % float(_par(e, "sheen")))
	var lat := 0.0
	var front := INF
	for at in [Vector2(3.0, -8.0), Vector2(-9.0, -6.0), Vector2(9.0, -7.0)]:
		_hit(e, at)
		var pins: PackedVector4Array = _par(e, "pin_at")
		var p := pins[int(_par(e, "pin_n")) - 1]
		var want := e.global_position + Vector3(at.x * Enemy3D.WOUND_IN * PX, -at.y * PX, 0.0)
		lat = maxf(lat, Vector2(p.x - want.x, p.y - want.y).length())
		front = minf(front, p.z - e.global_position.z)
	_ok(int(_par(e, "pin_n")) == 3 and lat < 0.12, "trzy trafienia — trzy rany, najdalej %.2f m od punktu trafienia" % lat)
	_ok(front > -0.05, "rany po stronie kamery (z od %.2f m)" % front)
	_ok(_off_skin(e) < 0.02, "rany na skórze (%.3f m)" % _off_skin(e))
	var r0: float = (_par(e, "pin_at") as PackedVector4Array)[0].w
	var runs: Array[float] = []
	for i in 180:
		_step(e, "idle", 0.0, {"hp_frac": 0.8})
		runs.append((_par(e, "pin_down") as PackedVector4Array)[0].w)
	_ok(runs[10] < runs[60] and runs[60] > 0.5 and is_equal_approx(runs[178], runs[179]), "strużka rośnie (%.2f → %.2f) i staje (%.2f promienia)" % [runs[10], runs[60], runs[179]])
	for i in 8:
		_hit(e, Vector2(3.0 - i * 1.5, -8.0 + i * 0.5), 0.3)
	var at3: PackedVector4Array = _par(e, "pin_at")
	var big := 0.0
	for w in at3:
		big = maxf(big, w.w)
	var cfg: Dictionary = (Enemy3D.SPEC["trzosek"] as Dictionary)["wounds"]
	_ok(int(_par(e, "pin_n")) == BodyWounds.MAX and at3.size() == BodyWounds.MAX, "po 11 trafieniach nadal %d rany" % int(_par(e, "pin_n")))
	_ok(at3[0].w > r0 and big < float(cfg["r"]) * 1.15 * BodyWounds.DEEPEN.y * (1.0 + float(cfg["grow"])) + 0.001, "kolejne trafienia pogłębiają (%.3f → %.3f m, najwięcej %.3f)" % [r0, at3[0].w, big])
	var worst := 0.0
	for i in 60:
		_step(e, "run", -88.0, {"hp_frac": 0.3})
		if i % 12 == 0:
			worst = maxf(worst, _off_skin(e))
	_ok(worst < 0.05, "w biegu rany zostają na skórze (najwyżej %.3f m)" % worst)
	_seq += 1
	_step(e, "idle", 0.0, {"alive": false, "hp_frac": 0.0, "hit_at": Vector2(0.0, -7.0)})
	e.die()
	worst = 0.0
	for i in 90:
		_step(e, "death", 0.0, {"alive": false, "hp_frac": 0.0})
		if i % 15 == 14:
			worst = maxf(worst, _off_skin(e))
	_ok(int(_par(e, "pin_n")) == 3 and worst < 0.06, "na zwłokach rany zostają na skórze (najwyżej %.3f m)" % worst)
	e.revive()
	_ok(int(_par(e, "pin_n")) == 0 and (e.get("_pins") as RefCounted).call("count") == 0, "po ożywieniu bez ran")
	e.queue_free()
	var w := _make("wolek")
	w.add_wound(Vector2(0.0, -20.0))
	_ok(w.get("_pins") == null and (w.get("_wounds") as Array).size() == 1 and int(_par(w, "wound_n")) == 1, "Wołek dalej ma rany w UV")
	w.queue_free()

func _bite(e: Node3D, action: String) -> float:
	for i in 18:
		_step(e, "windup", 0.0, {"winding": true, "windup_remaining": 0.28 - i * DT, "windup_duration": 0.28, "motion_action": "bite"})
	e.trigger("attack", action)
	_go(e, "idle", 0.6)
	var g: Variant = _par(e, "gore")
	return 0.0 if g == null else (g as Vector4).w

func _maw() -> void:
	var e := _make()
	var miss := _bite(e, "snap")
	var one := _bite(e, "bite")
	var two := _bite(e, "bite")
	var three := _bite(e, "bite")
	_ok(miss == 0.0 and one > 0.05 and two > one and three == two, "krew na pysku: pudło %.2f m, po pierwszym ugryzieniu %.2f, po drugim %.2f, dalej tyle samo" % [miss, one, two])
	_go(e, "run", 0.4, 88.0)
	var g: Vector4 = _par(e, "gore")
	_ok(Vector3(g.x, g.y, g.z).distance_to(e.muzzle_world()) < 0.02, "krew idzie z pyskiem w biegu")
	e.revive()
	_ok((_par(e, "gore") as Vector4).w == 0.0, "po ożywieniu pysk czysty")
	e.queue_free()

## Restart misji: wilk, który go przeżył, nie przechodzi przez `revive`. Kapłan też leczy do pełna, więc samo zdrowie ran nie zmywa.
func _restart() -> void:
	var e := _make()
	_step(e, "idle", 0.0, {"washes": 2})             # dołączający po dwóch restartach
	_seq += 1
	_step(e, "idle", 0.0, {"washes": 2, "hit_at": Vector2(3.0, -8.0), "hp_frac": 0.8})
	_ok(int((e.get("_pins") as BodyWounds).count()) == 1, "dołączający po restartach: zastany licznik nic nie zmywa, pierwsza kula rani")
	_bite(e, "bite")
	_step(e, "idle", 0.0, {"washes": 2, "hp_frac": 1.0})
	_ok(int((e.get("_pins") as BodyWounds).count()) == 1 and (_par(e, "gore") as Vector4).w > 0.0, "uleczony do pełna: rana i krew na pysku zostają")
	_seq += 1                                      # trafienie tuż przed restartem przychodzi w tej samej paczce co nowy licznik
	_step(e, "idle", 0.0, {"washes": 3, "hit_at": Vector2(-3.0, -8.0)})
	_ok(int((e.get("_pins") as BodyWounds).count()) == 0 and (_par(e, "gore") as Vector4).w == 0.0, "po restarcie misji żywy ma czyste ciało i pysk")
	_seq += 1
	_step(e, "idle", 0.0, {"washes": 3, "hit_at": Vector2(3.0, -8.0), "hp_frac": 0.8})
	_ok(int((e.get("_pins") as BodyWounds).count()) == 1, "nowa kula znów rani")
	_seq += 1
	_step(e, "idle", 0.0, {"washes": 3, "alive": false, "hp_frac": 0.0})
	e.revive()                                     # zabity wstaje w tym samym restarcie, który podnosi licznik
	_step(e, "idle", 0.0, {"washes": 0, "hp_frac": 1.0})
	var risen := int((e.get("_pins") as BodyWounds).count())
	_seq += 1
	_step(e, "idle", 0.0, {"washes": 0, "hit_at": Vector2(3.0, -8.0), "hp_frac": 0.8})
	_ok(risen == 0 and int((e.get("_pins") as BodyWounds).count()) == 1, "wskrzeszony w restarcie: czysty (%d), a kula znów rani" % risen)
	e.queue_free()

func _puffs(list: Array) -> Array:
	return list.filter(func(x: Array) -> bool: return String((x[1] as Dictionary)["ev"]) == "breath")

func _breath() -> void:
	var e := _make()
	var rest := _puffs(_go(e, "idle", 6.0))
	var calm := 0.0
	for x in rest:
		calm = maxf(calm, float(x[1]["k"]))
	_ok(rest.size() >= 2 and rest.size() <= 4 and calm < 0.45, "w postoju obłoczek na wydech: %d w 6 s, wielkość %.2f" % [rest.size(), calm])
	_go(e, "run", 0.5, 88.0)
	_ok(float(e.get("_pant_t")) == 0.0, "pół sekundy biegu to nie zadyszka")
	_go(e, "idle", 1.0)
	var run := _puffs(_go(e, "run", 2.5, 88.0))
	var after := _puffs(_go(e, "idle", 4.0))
	var late := 0
	for x in after:
		late += 1 if float(x[1]["k"]) > 0.45 else 0
	_ok(run.size() >= 2 and run.size() <= 4, "w biegu para od ok. 1 s (%d obłoczki w 2,5 s)" % run.size())
	_ok(late >= 3 and late <= 5, "po zatrzymaniu dyszy ok. 2 s (%d mocnych obłoczków), potem spokojnie (%d razem)" % [late, after.size()])
	var jaw := Vector2(INF, -INF)
	_go(e, "run", 1.5, 88.0)
	_go(e, "idle", 0.4)
	for i in 50:
		_step(e, "idle")
		jaw = Vector2(minf(jaw.x, float(e.get("_jaw"))), maxf(jaw.y, float(e.get("_jaw"))))
	_ok(jaw.y - jaw.x > 8.0, "zadyszany zieje: żuchwa chodzi o %.0f°" % (jaw.y - jaw.x))
	var tip: Vector3 = e.mouth_world()
	_ok(tip.distance_to(e.muzzle_world()) < 0.01, "para z końca pyska, nie spod oczu")
	_go(e, "sleep", 2.0, 0.0, {"feed": true, "fed": true, "rest": true})
	_ok(_puffs(_go(e, "sleep", 5.0, 0.0, {"feed": true, "fed": true, "rest": true})).is_empty(), "jedzący nie paruje w zwłoki")
	e.queue_free()

func _spit() -> void:
	var e := _make()
	var wet: Node3D = Wet.new()
	root.add_child(wet)
	wet.rng.seed = 5
	wet.floor_at = func(_p: Vector3) -> float: return 0.0
	var cfg: Dictionary = (Enemy3D.SPEC["trzosek"] as Dictionary)["spit_fx"]
	var most := 0
	var longest := 0.0
	var off := 0.0
	var seen := 0
	for i in 600:
		_step(e, "idle")
		wet.spit(e, cfg, DT, e.drools())
		wet.tick(DT, false)
		var host: Dictionary = (wet.get("_hosts") as Dictionary).get(e.get_instance_id(), {})
		var list: Array = host.get("drool", [])
		most = maxi(most, list.size())
		for s in list:
			if s["top"] == Vector3.INF:
				continue
			seen += 1
			longest = maxf(longest, (s["top"] as Vector3).distance_to(s["end"]))
			off = maxf(off, (s["top"] as Vector3).distance_to(e.muzzle_world()))
	_ok(e.drools() and most == 1 and seen > 120, "w postawie bojowej jedna nitka śliny naraz (%d klatek z 600)" % seen)
	_ok(longest > float(cfg["len"][0]) * 0.8 and longest <= float(cfg["len"][1]) + 0.001 and off < 0.35, "nitka do %.2f m, z żuchwy (%.2f m od końca pyska)" % [longest, off])
	_go(e, "run", 0.5, 88.0)
	var run: bool = e.drools()
	_go(e, "idle", 1.5, 0.0, {"rest": true})
	var calm: bool = e.drools()
	_go(e, "sleep", 1.5, 0.0, {"rest": true})
	var sleep: bool = e.drools()
	_ok(not run and not calm and not sleep, "bez śliny w biegu, w spoczynku i we śnie (%s %s %s)" % [run, calm, sleep])
	wet.tick(DT, true)
	_ok((wet.get("_hosts") as Dictionary).is_empty(), "„Ogranicz efekty” usuwa ślinę")
	wet.spit(e, cfg, DT, false)
	_ok((wet.get("_hosts") as Dictionary).is_empty(), "wilk bez śliny nie zakłada wpisu")
	e.queue_free()
	wet.queue_free()

func _cost() -> void:
	var e := _make()
	var t := Time.get_ticks_usec()
	for i in 20:
		e.add_wound(Vector2(-9.0 + i, -7.0))
	var hit := (Time.get_ticks_usec() - t) / 20000.0
	t = Time.get_ticks_usec()
	for i in 200:
		(e.get("_pins") as RefCounted).call("push", e.get("_sk"), e.get("_mats"), 1.0)
	var push := (Time.get_ticks_usec() - t) / 200000.0
	_ok(hit < 3.0 and push < 0.2, "koszt: trafienie %.2f ms, rany w klatce %.3f ms" % [hit, push])
	e.queue_free()

## Krawędzie skóry szyi w klipach modelu (skinning na CPU tylko wierzchołków szyi): odsetek poza 0,6–1,5 długości spoczynkowej w najgorszej klatce.
func _neck() -> void:
	var scene: Node = (load(String(Enemy3D.SPEC["trzosek"].get("model", Enemy3D.DIR + "trzosek.glb"))) as PackedScene).instantiate()
	root.add_child(scene)
	var sk: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var mi: MeshInstance3D = null
	for m in scene.find_children("*", "MeshInstance3D", true, false):
		if m.skin != null and (mi == null or m.mesh.get_faces().size() > mi.mesh.get_faces().size()):
			mi = m
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	@warning_ignore("integer_division")
	var per := bs.size() / vs.size()
	var neck_bind := {}
	for k in mi.skin.get_bind_count():
		var n := String(mi.skin.get_bind_name(k))
		if n == "":
			n = sk.get_bone_name(mi.skin.get_bind_bone(k))
		for s in NECK:
			if n.ends_with(s):
				neck_bind[k] = true
	var used := {}
	var edges := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		for e in [[0, 1], [1, 2], [2, 0]]:
			var a := idx[t + e[0]]
			var b := idx[t + e[1]]
			if _dominant(bs, ws, per, a) in neck_bind or _dominant(bs, ws, per, b) in neck_bind:
				edges.append(a)
				edges.append(b)
				used[a] = true
				used[b] = true
	var verts := PackedInt32Array(used.keys())
	ap.stop()
	sk.reset_bone_poses()
	sk.force_update_all_bone_transforms()
	var rest := _skin_some(sk, mi, vs, bs, ws, per, verts)
	var worst := {}
	for clip in ["death", "hit_l", "hit_r", "attack", "idle", "walk"]:
		var anim := ap.get_animation(clip)
		var w := 0.0
		var t := 0.0
		while t <= anim.length + 1e-4:
			ap.play(clip)
			ap.seek(t, true)
			ap.advance(0.0)
			sk.force_update_all_bone_transforms()
			var cur := _skin_some(sk, mi, vs, bs, ws, per, verts)
			var bad := 0
			for i in range(0, edges.size(), 2):
				var r0: float = (rest[edges[i]] as Vector3).distance_to(rest[edges[i + 1]])
				if r0 > 1e-6:
					var r: float = (cur[edges[i]] as Vector3).distance_to(cur[edges[i + 1]]) / r0
					if r < 0.6 or r > 1.5:
						bad += 1
			w = maxf(w, 100.0 * bad / (edges.size() / 2.0))
			t += 1.0 / 15.0
		worst[clip] = w
	var hard := ["death", "hit_l", "hit_r", "attack"].all(func(c): return float(worst[c]) <= NECK_BAD)
	var calm := float(worst["idle"]) <= 1.0 and float(worst["walk"]) <= 1.0
	_ok(edges.size() > 2000 and hard and calm, "szyja: krawędzie poza 0,6–1,5 (%%) %s, %d krawędzi" % [
		", ".join(worst.keys().map(func(c): return "%s %.1f" % [c, worst[c]])), edges.size() >> 1])
	scene.queue_free()

func _dominant(bs: PackedInt32Array, ws: PackedFloat32Array, per: int, v: int) -> int:
	var best := 0
	for j in per:
		if ws[v * per + j] > ws[v * per + best]:
			best = j
	return bs[v * per + best]

## Pozycje wybranych wierzchołków w bieżącej pozie szkieletu (układ szkieletu) — słownik indeks → Vector3.
func _skin_some(sk: Skeleton3D, mi: MeshInstance3D, vs: PackedVector3Array, bs: PackedInt32Array, ws: PackedFloat32Array, per: int, verts: PackedInt32Array) -> Dictionary:
	var xf: Array[Transform3D] = []
	for k in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(k)
		if b < 0:
			b = sk.find_bone(mi.skin.get_bind_name(k))
		xf.append(sk.get_bone_global_pose(b) * mi.skin.get_bind_pose(k))
	var out := {}
	for v in verts:
		var p := Vector3.ZERO
		for j in per:
			p += (xf[bs[v * per + j]] * vs[v]) * ws[v * per + j]
		out[v] = p
	return out
