extends SceneTree
## Spoczynek Trzoska (TRZOSEK_REST_PLAN.md T1, enemy3d.gd `_rest_want` / `_build_lie`): wariant śpiącego stały z ziarna egzemplarza
## (siad, sfinks, zwinięty — także w lustrze przy zwrocie w lewo), leżący niski (najwyżej połowa wysokości strefy trafień), skóra nie
## wchodzi w podłogę, ten sam wariant i ta sama poza w dwóch oknach, obudzony zrywa się w czasie reakcji „zauważył” (alert 0,4 s),
## czuwający bez celu kładzie się w sfinksa po REST_LIE_AFTER s, a z celem (bez `rest`) nie kładzie się wcale.
## Postawa bojowa (raport Trzosek-AAA A1, `_build_guard`): obudzony z celem (bez `rest`) w czasie reakcji „zauważył” wstaje z każdej pozy snu i zamiera
## na czterech łapach z łbem poniżej barków, nie siada także po 3 s postoju, a bieg zaczyna bez resztki siadu.
## Jedzenie (T2, `_qeat`): na stanowisku przy zwłokach z obu stron pętla `eat` bez siadu, pysk sięga tułowia ciała (≤ FEED_REACH od odcinka
## biodra–pierś w którejś chwili pętli), łapy na ziemi, skóra nie wchodzi w podłogę, pobudka zdejmuje jedzenie w czasie reakcji „zauważył”.
##   godot --headless --path prototype -s tools/test_trzosek_rest.gd
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Corpse3D := preload("res://scripts/corpse3d.gd")
const FEED_REACH := 0.08                     ## m: najbliżej pysk od tułowia ciała w pętli jedzenia
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const GUARD_HEAD_Y := 0.68                   ## m: kość głowy w postawie bojowej; stójka `idle` ma 0,83 m, siad 0,98 m
## ziarna z IdleLife.pick: 2 → 0,04 (siad), 13 → 0,51 (sfinks), 3 → 0,94 (zwinięty)
const SEEDS := {"sit": 2, "lie": 13, "curl": 3}
var EnemyDefs: GDScript                      ## enemy_defs.gd używa autoloadów: ładowany po pierwszej klatce
var _fails := 0
var _frames := 0

func _ok(cond: bool, msg: String) -> void:
	if not cond:
		_fails += 1
		print("[TRZOSEK-REST] FAIL ", msg)

func _make(seed_value: int) -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", seed_value)
	if not e.setup("trzosek"):
		_ok(false, "setup trzosek")
	return e

func _run(e: Node3D, anim: String, secs: float, flip := false) -> void:
	for i in int(round(secs / DT)):
		e.pose(DT, anim, flip, Color.WHITE)

func _top(e: Node3D) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var top := -INF
	for i in sk.get_bone_count():
		top = maxf(top, (sk.global_transform * sk.get_bone_global_pose(i).origin).y - e.global_position.y)
	return top

func _bone_y(e: Node3D, bone: String) -> float:
	var sk: Skeleton3D = e.get("_sk")
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin).y - e.global_position.y

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	EnemyDefs = load("res://scripts/enemy_defs.gd")
	var d: Dictionary = EnemyDefs.DEFS["trzosek"]
	var h := maxf(float(d.get("hurt_h", 0.0)), float((d["size"] as Vector2).y)) * PX
	# 1) wariant z ziarna, wysokość i skóra
	for want in ["sit", "lie", "curl"]:
		for flip in [false, true]:
			var e := _make(int(SEEDS[want]))
			_run(e, "sleep", 3.0, flip)
			var ql := float(e.get("_qlie"))
			var qc := float(e.get("_qcurl"))
			var got := "lie" if ql > 0.99 else ("curl" if qc > 0.99 else ("sit" if ql < 0.01 and qc < 0.01 else "?"))
			var top := _top(e)
			var low: Array = _skin_low(e)
			print("[TRZOSEK-REST] ziarno %d%s: %s (sfinks %.2f, zwinięty %.2f), kości góra %.2f / %.2f m, skóra najniżej %.3f m (%s)" % [int(SEEDS[want]),
					" lustro" if flip else "", got, ql, qc, top, h, float(low[0]), low[1]])
			_ok(got == want, "ziarno %d: wariant %s, oczekiwany %s" % [int(SEEDS[want]), got, want])
			if want != "sit":
				_ok(top <= h * 0.5, "%s: leżący niski (góra %.2f m ≤ ½ z %.2f m)" % [want, top, h])
			if want != "sit":                  # siad sprzed T1: kolano tylnej łapy ~5 cm w podłodze (IK podparcia), poza zakresem planu
				_ok(float(low[0]) > -0.04, "%s%s: skóra %.3f m pod podłogą (%s)" % [want, " lustro" if flip else "", float(low[0]), low[1]])
			e.free()
	# 2) dwa okna: ten sam egzemplarz (ziarno) leży tak samo
	for want in ["lie", "curl"]:
		var a := _make(int(SEEDS[want]))
		var b := _make(int(SEEDS[want]))
		_run(a, "sleep", 2.0)
		_run(b, "sleep", 2.5)
		var ska: Skeleton3D = a.get("_sk")
		var skb: Skeleton3D = b.get("_sk")
		var dmax := 0.0
		for i in ska.get_bone_count():
			dmax = maxf(dmax, ska.get_bone_global_pose(i).origin.distance_to(skb.get_bone_global_pose(i).origin))
		_ok(dmax < 0.03, "%s: dwa egzemplarze z tym samym ziarnem leżą inaczej (%.3f m)" % [want, dmax])
		a.free()
		b.free()
	# 3) pobudka: po 0,4 s (alert) stoi w biegu, leżenie zeszło szybciej niż siad
	for want in ["lie", "curl"]:
		var e := _make(int(SEEDS[want]))
		_run(e, "sleep", 3.0)
		_run(e, "run", 0.16)
		var lie_left := maxf(float(e.get("_qlie")), float(e.get("_qcurl")))
		_run(e, "run", 0.24)
		var qs := float(e.get("_qs"))
		var top := _top(e)
		print("[TRZOSEK-REST] %s pobudka: po 0,16 s leżenie %.2f, po 0,4 s siad %.2f, góra %.2f m" % [want, lie_left, qs, top])
		_ok(lie_left < 0.01, "%s: po 0,16 s pobudki jeszcze leży (%.2f)" % [want, lie_left])
		_ok(qs < 0.01 and top > h * 0.5, "%s: po 0,4 s pobudki nie stoi (siad %.2f, góra %.2f m)" % [want, qs, top])
		e.free()
	# 4) czuwający: bez celu kładzie się w sfinksa po REST_LIE_AFTER s (każde ziarno), z celem nie
	var after := float(Enemy3D.REST_LIE_AFTER)
	for seed_value in [2, 3]:
		var e := _make(seed_value)
		e.motion_context({"rest": true, "grounded": true})
		_run(e, "idle", after - 0.5)
		var early := float(e.get("_qlie"))
		_run(e, "idle", 0.5 + float(Enemy3D.REST_LIE_IN) + 0.2)
		var late := float(e.get("_qlie"))
		_ok(early < 0.01, "ziarno %d czuwa bez celu: kładzie się przed %.1f s (%.2f)" % [seed_value, after, early])
		_ok(late > 0.99 and float(e.get("_qcurl")) < 0.01, "ziarno %d czuwa bez celu: po %.1f s nie leży w sfinksie (%.2f)" % [seed_value, after, late])
		e.motion_context({"rest": false, "grounded": true})
		_run(e, "idle", 0.25)
		_ok(float(e.get("_qlie")) < 0.01, "ziarno %d: cel (rest = false) — leży dalej" % seed_value)
		_run(e, "idle", after + 2.0)
		_ok(float(e.get("_qlie")) < 0.01, "ziarno %d: z celem kładzie się (%.2f)" % [seed_value, float(e.get("_qlie"))])
		e.free()
	# 4b) postawa bojowa z celem (raport Trzosek-AAA A1): z każdej pozy snu w 0,4 s reakcji „zauważył”, potem bez siadu i prosto do biegu
	for want in ["sit", "lie", "curl"]:
		for flip in [false, true]:
			var e := _make(int(SEEDS[want]))
			_run(e, "sleep", 3.0, flip)
			e.motion_context({"rest": false, "grounded": true, "alert": true})
			_run(e, "idle", 0.4, flip)
			var label := "postawa z „%s”%s" % [want, " lustro" if flip else ""]
			var qs := float(e.get("_qs"))
			var qg := float(e.get("_qguard"))
			var head := _bone_y(e, "tripo__Head_0")
			var tip: float = (e.muzzle_world() as Vector3).y - e.global_position.y
			var paw := 0.0
			for pre in ["tripo__0_Left", "tripo__0_Right", "tripo__1_Left", "tripo__1_Right"]:
				paw = maxf(paw, _bone_y(e, pre + "_Limb_4"))
			var low: Array = _skin_low(e)
			print("[TRZOSEK-REST] %s: po 0,4 s siad %.2f, postawa %.2f, łeb %.2f m, pysk %.2f m, łapa najwyżej %.3f m, skóra najniżej %.3f m (%s)" % [label, qs, qg, head, tip, paw, float(low[0]), low[1]])
			_ok(qs < 0.01 and qg > 0.99, "%s: po 0,4 s siad %.2f, postawa %.2f" % [label, qs, qg])
			_ok(head < GUARD_HEAD_Y and absf(tip - head) < 0.2, "%s: łeb %.2f m (ma być < %.2f), pysk %.2f m (ma patrzeć przed siebie)" % [label, head, GUARD_HEAD_Y, tip])
			_ok(paw < 0.08 and float(low[0]) > -0.02, "%s: łapa %.3f m nad ziemią, skóra %.3f m (%s)" % [label, paw, float(low[0]), low[1]])
			_run(e, "idle", 3.0, flip)
			_ok(float(e.get("_qs")) < 0.01, "%s: z celem siada po 3 s (%.2f)" % [label, float(e.get("_qs"))])
			_run(e, "run", 0.05, flip)
			_ok(float(e.get("_qs")) < 0.01, "%s: rusza z resztką siadu (%.2f)" % [label, float(e.get("_qs"))])
			e.motion_context({"rest": true, "grounded": true})
			_run(e, "idle", 1.0, flip)
			_ok(float(e.get("_qs")) > 0.99 and float(e.get("_qguard")) < 0.01, "%s: bez celu nie siada (siad %.2f, postawa %.2f)" % [label, float(e.get("_qs")), float(e.get("_qguard"))])
			e.free()
	# 5) jedzenie przy zwłokach (T2): wilk z prawej (zwrot w lewo) i z lewej, ciało w pozie „back” jak 1.3 (głowa w −x)
	for from_right in [true, false]:
		var cp: Node3D = (Corpse3D as Script).new()
		root.add_child(cp)
		cp.position = Vector3(0.0, 0.0, -0.3)                      # view3d CORPSE_Z
		cp.call("build", "patrol", "back", 11, 1.0, false)
		var csk: Skeleton3D = cp.get("_sk")
		var cb: Dictionary = cp.get("_b")
		var hips := csk.global_transform * csk.get_bone_global_pose(int(cb.get("Hips", cb["Spine"]))).origin
		var chest := csk.global_transform * csk.get_bone_global_pose(int(cb["Spine2"])).origin
		var e := _make(13)
		e.position = Vector3(-0.72 + (4.0 if from_right else -4.0) * PX, 0.0, 0.0)          # level.gd FEED_BELLY ± FEED_DX
		e.motion_context({"feed": true, "fed": true, "grounded": true})
		var near := INF
		var low_min := INF
		var low_at := ""
		var qs_max := 0.0
		for i in int(round(3.0 / DT)):
			e.pose(DT, "sleep", from_right, Color.WHITE)
			if i > int(round(1.0 / DT)):
				var tip: Vector3 = e.muzzle_world()
				near = minf(near, Geometry3D.get_closest_point_to_segment(tip, hips, chest).distance_to(tip))
				qs_max = maxf(qs_max, float(e.get("_qs")))
				if i % 20 == 0:
					var lw: Array = _skin_low(e)
					if float(lw[0]) < low_min:
						low_min = float(lw[0])
						low_at = String(lw[1])
		var sk: Skeleton3D = e.get("_sk")
		var paw := 0.0
		for pre in ["tripo__0_Left", "tripo__0_Right", "tripo__1_Left", "tripo__1_Right"]:
			paw = maxf(paw, (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(pre + "_Limb_4")).origin).y - e.global_position.y)
		var side := "z prawej" if from_right else "z lewej"
		print("[TRZOSEK-REST] jedzenie %s: jedzenie %.2f, siad najwyżej %.2f, pysk najbliżej %.3f m od tułowia, łapa najwyżej %.3f m, skóra najniżej %.3f m (%s)" % [side,
				float(e.get("_qeat")), qs_max, near, paw, low_min, low_at])
		_ok(float(e.get("_qeat")) > 0.99 and qs_max < 0.01, "jedzenie %s: klip eat %.2f, siad %.2f" % [side, float(e.get("_qeat")), qs_max])
		_ok(near <= FEED_REACH, "jedzenie %s: pysk nie sięga tułowia ciała (%.3f m > %.2f)" % [side, near, FEED_REACH])
		_ok(paw < 0.08, "jedzenie %s: łapa w powietrzu (%.3f m)" % [side, paw])
		_ok(low_min > -0.04, "jedzenie %s: skóra %.3f m pod podłogą (%s)" % [side, low_min, low_at])
		e.motion_context({"feed": false, "fed": true, "grounded": true})
		_run(e, "idle", 0.16, from_right)
		_ok(float(e.get("_qeat")) < 0.01, "jedzenie %s: po 0,16 s pobudki dalej je (%.2f)" % [side, float(e.get("_qeat"))])
		_ok(absf(float((e.get("_tilt") as Node3D).position.z)) < 0.001, "jedzenie %s: po pobudce model dalej w głębi" % side)
		e.free()
		cp.free()
	print("[TRZOSEK-REST] %s (%d błędów)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
	return true

## Najniższy punkt skóry (co piąty wierzchołek, skinning na CPU) względem stóp modelu — jak test_idle_life.gd.
func _skin_low(e: Node3D) -> Array:
	var sk: Skeleton3D = e.get("_sk")
	var low := INF
	var at := ""
	for node in e.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.skin == null or not mi.visible:
			continue
		var xf := sk.global_transform.affine_inverse() * mi.global_transform
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / verts.size()
			for v in range(0, verts.size(), 5):
				var pt := Vector3.ZERO
				var main := ""
				var main_w := 0.0
				for slot in per:
					var wt := weights[v * per + slot]
					if wt <= 0.0:
						continue
					var bi := bones[v * per + slot]
					var bone := mi.skin.get_bind_bone(bi)
					if bone < 0:
						bone = sk.find_bone(mi.skin.get_bind_name(bi))
					if bone < 0:
						continue
					pt += sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bi) * (xf * verts[v]) * wt
					if wt > main_w:
						main_w = wt
						main = sk.get_bone_name(bone)
				var y := (sk.global_transform * pt).y - e.global_position.y
				if y < low:
					low = y
					at = "%s/%s" % [mi.name, main]
	return [low if is_finite(low) else 0.0, at]
