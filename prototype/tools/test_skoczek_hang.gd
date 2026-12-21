extends SceneTree
## Skoczek pod stropem w widoku 3D (raport Skoczek-AAA etap 1, 1.7.925; enemy3d.gd SPEC `ceiling_grip`, `_hang_step`, `_ceiling_grip`).
## Dłonie i stopy na spodzie stropu, oddech w zwisie, krople z pyska spokojnie wiszącego (bez przekładania łap). Poruszenie (`stir`): przyciska się
## do stropu, przekłada łapy po kolei (zdarzenie `grip` w miejscu odłożonej łapy, przy stropie) i obraca głowę do gracza. Puszczenie (`letgo`):
## dłonie schodzą w dół, stopy trzymają. Połysk oczu w snopie latarki (`shine`). Model wysyła zdarzenia efektów (`fx_on`) — do 1.7.925 ich nie
## odbierał view3d.gd i pył, okruchy oraz krople nie powstawały.
##   godot --headless --path prototype -s tools/test_skoczek_hang.gd     → ostatni wiersz: [SKOCZEK-HANG] PASS / FAIL (n)
const Enemy3D := preload("res://scripts/enemy3d.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const LIMBS := ["RightHand", "LeftHand", "RightFoot", "LeftFoot"]
var _fails := 0
var _frames := 0

func _ok(cond: bool, msg: String) -> void:
	print("[SKOCZEK-HANG] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make() -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", 11)
	if not e.setup("skoczek"):
		_ok(false, "setup skoczek")
	return e

## Jedna klatka jak w view3d.gd `_sync_enemies` (wiszący: animacja `sleep`); zwraca zdarzenia efektów.
func _step(e: Node3D, info: Dictionary, anim := "sleep") -> Array:
	var full := {"grounded": false, "rest": false, "alive": true, "hit_seq": 0, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": 1.0}
	full.merge(info, true)
	e.motion_context(full)
	e.track_hits(full)
	e.pose(DT, anim, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)
	return e.take_fx()

func _go(e: Node3D, info: Dictionary, secs: float) -> Array:
	var out: Array = []
	for i in int(round(secs / DT)):
		out.append_array(_step(e, info))
	return out

## Spód stropu w świecie (m): korzeń modelu wisi `hang_h` px pod nim (enemy_ambusher.gd `_hang_pos`, 14 px).
func _ceiling(e: Node3D) -> float:
	return e.global_position.y + float((e.get("SPEC")["skoczek"] as Dictionary)["hang_h"]) * PX

func _bone_y(e: Node3D, bone: String) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	return (sk.global_transform * sk.get_bone_global_pose(b[bone]).origin).y

func _head_q(e: Node3D) -> Quaternion:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	return (sk.global_transform.basis * sk.get_bone_global_pose(b["Head"]).basis).orthonormalized().get_rotation_quaternion()

## Największe odejście kości łap od miejsca w pozie spoczynkowej (m): w zwisie to miejsce leży na stropie (pivot o `hang_h`, cel IK chwytu).
func _rest_err(e: Node3D, bones: Array) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var worst := 0.0
	for bone in bones:
		var rest := sk.global_transform * sk.get_bone_global_rest(b[bone]).origin
		worst = maxf(worst, rest.distance_to(sk.global_transform * sk.get_bone_global_pose(b[bone]).origin))
	return worst

## Najwyższy wierzchołek skóry (m, świat; co 3. wierzchołek, skinning jak w test_idle_life.gd): w zwisie to pazury przy stropie.
func _skin_top(e: Node3D) -> float:
	var sk: Skeleton3D = e.get("_sk")
	var top := -INF
	for node in e.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or mi.skin == null or not mi.visible:
			continue
		var xf := sk.global_transform.affine_inverse() * mi.global_transform
		var binds: Array[Transform3D] = []
		for k in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(k)
			if bone < 0:
				bone = sk.find_bone(mi.skin.get_bind_name(k))
			binds.append(sk.get_bone_global_pose(maxi(bone, 0)) * mi.skin.get_bind_pose(k))
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_BONES] == null:
				continue
			var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			@warning_ignore("integer_division")
			var per := bones.size() / verts.size()
			for v in range(0, verts.size(), 3):
				var pt := Vector3.ZERO
				for slot in per:
					var wt := weights[v * per + slot]
					if wt > 0.0:
						pt += binds[bones[v * per + slot]] * (xf * verts[v]) * wt
				top = maxf(top, (sk.global_transform * pt).y)
	return top

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	_test_grip()
	_test_shine()
	print("[SKOCZEK-HANG] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true

func _test_grip() -> void:
	var e := _make()
	_ok(bool(e.get("fx_on")), "model wysyła zdarzenia efektów (`fx_on`): pył, okruchy i krople docierają do view3d.gd")
	var calm := {"stir": false, "letgo": false, "shine": 0.0, "look": Vector3.ZERO}
	var evs := _go(e, calm, 1.5)
	_ok(float(e.get("_inv_w")) > 0.999, "zwis: model do góry nogami (`_inv_w` %.2f)" % float(e.get("_inv_w")))
	var err := _rest_err(e, LIMBS)
	var top := _skin_top(e) - _ceiling(e)
	print("[SKOCZEK-HANG] spokojny zwis: łapy %.3f m od miejsca chwytu, skóra najwyżej %.3f m względem stropu" % [err, top])
	_ok(err < 0.03, "spokojny zwis: dłonie i stopy w miejscu chwytu na stropie (odejście %.3f m)" % err)
	_ok(top > -0.06 and top < 0.04, "spokojny zwis: pazury przy spodzie stropu, nie w skale (najwyżej %.3f m)" % top)
	var hips_calm := _ceiling(e) - _bone_y(e, "Hips")
	var head_calm := _head_q(e)
	var drips := 0
	var grips := 0
	evs.append_array(_go(e, calm, 10.0))
	for ev in evs:
		drips += 1 if String(ev["ev"]) == "drip" else 0
		grips += 1 if String(ev["ev"]) == "grip" else 0
	_ok(drips >= 3 and drips <= 9 and grips == 0, "spokojny zwis: krople z pyska co 1,6–3,4 s, łapy nie przekładane (%d kropli w 11,5 s, %d przełożeń)" % [drips, grips])
	# poruszenie: gracz w strefie, 65 px z boku i 60 px niżej (enemy_ambusher.gd `view_extra`)
	var stir := {"stir": true, "letgo": false, "shine": 0.0, "look": Vector3(-65.0, 60.0, 1.0)}
	evs = _go(e, stir, 0.7)
	var hips_stir := _ceiling(e) - _bone_y(e, "Hips")
	print("[SKOCZEK-HANG] biodra pod stropem: spokojnie %.3f m, w poruszeniu %.3f m" % [hips_calm, hips_stir])
	_ok(hips_calm - hips_stir > 0.06, "poruszenie: przyciska się do stropu (biodra %.3f → %.3f m pod nim)" % [hips_calm, hips_stir])
	var head_ang := rad_to_deg(head_calm.angle_to(_head_q(e)))
	_ok(head_ang > 25.0, "poruszenie: głowa za graczem (%.1f° od spokojnego zwisu)" % head_ang)
	var at_ceiling := true
	var ks := {}
	grips = 0
	for ev in evs:
		if String(ev["ev"]) != "grip":
			continue
		grips += 1
		ks[float(ev["k"])] = true
		var y := -float((ev["at"] as Vector2).y) * PX
		at_ceiling = at_ceiling and absf(_ceiling(e) - y) < 0.06
	_ok(grips >= 2 and grips <= 4, "poruszenie: łapy przekładane po kolei, zdarzenie `grip` co 0,2 s (%d w 0,7 s)" % grips)
	_ok(at_ceiling and ks.has(1.0) and ks.has(0.7), "poruszenie: pył spod dłoni (k 1) i stóp (k 0,7) przy stropie (%s)" % str(ks.keys()))
	err = _rest_err(e, LIMBS)
	top = _skin_top(e) - _ceiling(e)
	var lift := float(Enemy3D.REGRIP_LIFT) * float(e.get("_scale"))
	_ok(err > lift * 0.3 and err < lift + 0.03 and top < 0.04, "poruszenie: łapa przekładana odrywa się od stropu, reszta trzyma, nic w skale (odejście %.3f m z %.3f, skóra %.3f m)" % [err, lift, top])
	# puszczenie: dłonie odchodzą od stropu, stopy trzymają (LETGO 0,15 s)
	var letgo := {"stir": true, "letgo": true, "shine": 0.0, "look": Vector3(5.0, 60.0, 1.0)}
	evs = _go(e, letgo, 0.15)
	var hands := INF
	for bone in ["RightHand", "LeftHand"]:
		hands = minf(hands, _rest_err(e, [bone]))
	var feet := _rest_err(e, ["RightFoot", "LeftFoot"])
	print("[SKOCZEK-HANG] puszczenie: dłonie ≥ %.3f m od chwytu, stopy %.3f m" % [hands, feet])
	_ok(hands > 0.2 and feet < 0.03, "puszczenie: najpierw dłonie (≥ %.3f m od stropu), stopy trzymają (%.3f m)" % [hands, feet])
	var none := true
	for ev in evs:
		none = none and String(ev["ev"]) != "grip"
	_ok(none, "puszczenie: bez przekładania łap")
	e.free()

func _test_shine() -> void:
	var a := _make()
	var b := _make()
	_go(a, {"stir": false, "letgo": false, "shine": 0.0}, 1.0)
	_go(b, {"stir": false, "letgo": false, "shine": 1.0}, 1.0)
	var ea := ((a.get("_eyes") as Array)[0] as MeshInstance3D).material_override as StandardMaterial3D
	var eb := ((b.get("_eyes") as Array)[0] as MeshInstance3D).material_override as StandardMaterial3D
	var shine: Color = Enemy3D.SHINE_COLOR
	print("[SKOCZEK-HANG] oczy: bez snopa %.2f %s, w snopie %.2f %s" % [ea.emission_energy_multiplier, ea.emission, eb.emission_energy_multiplier, eb.emission])
	_ok(eb.emission_energy_multiplier > ea.emission_energy_multiplier * 3.0, "połysk oczu w snopie latarki: ≥ 3× jaśniej (%.2f → %.2f)" % [ea.emission_energy_multiplier, eb.emission_energy_multiplier])
	var da := Vector3(ea.emission.r - shine.r, ea.emission.g - shine.g, ea.emission.b - shine.b).length()
	var db := Vector3(eb.emission.r - shine.r, eb.emission.g - shine.g, eb.emission.b - shine.b).length()
	_ok(db < 0.05 and da > 0.2, "połysk oczu: blady, zielonkawy odblask zamiast żaru (odległość od SHINE_COLOR %.2f → %.2f)" % [da, db])
	_go(b, {"stir": false, "letgo": false, "shine": 0.0}, 1.0)
	_ok(eb.emission_energy_multiplier < ea.emission_energy_multiplier * 1.05, "połysk gaśnie, gdy snop odchodzi (%.2f)" % eb.emission_energy_multiplier)
	a.free()
	b.free()
