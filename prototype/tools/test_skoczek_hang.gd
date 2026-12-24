extends SceneTree
## Skoczek pod stropem w widoku 3D (raport Skoczek-AAA etap 1, 1.7.925; enemy3d.gd SPEC `ceiling_grip`, `_hang_step`, `_ceiling_grip`).
## Dłonie i stopy na spodzie stropu, oddech w zwisie, krople z pyska spokojnie wiszącego (bez przekładania łap). Poruszenie (`stir`): przyciska się
## do stropu, przekłada łapy po kolei (zdarzenie `grip` w miejscu odłożonej łapy, przy stropie) i obraca głowę do gracza. Puszczenie (`letgo`):
## dłonie schodzą w dół, stopy trzymają. Połysk oczu w snopie latarki (`shine`). Model wysyła zdarzenia efektów (`fx_on`) — do 1.7.925 ich nie
## odbierał view3d.gd i pył, okruchy oraz krople nie powstawały.
## Etap 2 (1.7.926, A2): spadek spod stropu z łapami szeroko (`_drop_fall`), szerzej niż w zwykłym skoku; lądowanie ugina go na czterech łapach
## mocniej niż zwykły klucz `landing` (`land_k`); skok pod strop (`climb`) odwraca go do góry nogami już w locie.
## Etap 3 (1.7.927, S1, S3, A4): stukot pazurów w biegu (zdarzenia `step` z SPEC `steps.claws`), chrzęst przy lądowaniu (`claws_land`, siła
## z prędkości spadku, nie przy wejściu pod strop), szarpnięcie łap po stronie trafienia (z przodu dłonie, z tyłu stopy — w górę, nigdy
## w podłogę; ciężkie mocniej, potem powrót), poza odskoku po mocnym trafieniu (`hop`: odrzucony w tył, nie jak w doskoku) i rany przypięte do
## kości (`wounds.pinned`), które zostają na zwłokach.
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
	_test_fall()
	_test_claws()
	_test_jerk()
	_test_hop()
	_test_wounds()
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

## Klatka ruchu na ziemi albo w locie (`grounded`, `air_vy`), bez zwisu — jak view3d.gd dla obudzonego Skoczka.
func _fly(e: Node3D, info: Dictionary, anim: String, grounded: bool, vy: float) -> void:
	var full := {"grounded": grounded, "rest": false, "alive": true, "hit_seq": 0, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": 1.0,
		"stir": false, "letgo": false, "shine": 0.0, "climb": false}
	full.merge(info, true)
	e.motion_context(full)
	e.track_hits(full)
	e.pose(DT, anim, false, Color.WHITE, 0.0, 1, true, vy, 0, false, 0.0, 0.0)
	e.take_fx()

## Rozstaw na boki (m, oś Z szkieletu × skala): x — dłonie, y — stopy.
func _width(e: Node3D) -> Vector2:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var z := func(bone: String) -> float:
		return (sk.global_transform * sk.get_bone_global_pose(b[bone]).origin - sk.global_transform * Vector3.ZERO).dot(sk.global_transform.basis.z.normalized())
	return Vector2(absf(z.call("RightHand") - z.call("LeftHand")), absf(z.call("RightFoot") - z.call("LeftFoot")))

func _hips_up(e: Node3D) -> float:
	return _bone_y(e, "Hips") - e.global_position.y

func _test_fall() -> void:
	var e := _make()                                    # spada spod stropu
	var j := _make()                                    # zwykły skok z ziemi, z kluczem lądowania bez `land_k`
	var plain: Dictionary = (j.get("_spec") as Dictionary).duplicate()
	plain["land_k"] = 1.0
	j.set("_spec", plain)
	_go(e, {"stir": false, "letgo": false, "shine": 0.0, "look": Vector3.ZERO}, 1.0)
	for i in 60:
		_fly(j, {}, "idle", true, 0.0)
	var vy := 40.0
	var spread := Vector2.ZERO
	var flat := Vector2.ZERO
	for i in 20:                                        # ok. 0,33 s lotu jak spadek 56 px (enemy_ambusher.gd `on_wake`: 40 px/s na start)
		vy += 900.0 * DT
		_fly(e, {}, "windup", false, vy)
		_fly(j, {}, "windup", false, vy)
		if i == 12:
			spread = _width(e)
			flat = _width(j)
	print("[SKOCZEK-HANG] lot: rozstaw dłoni %.3f m (skok %.3f), stóp %.3f m (skok %.3f)" % [spread.x, flat.x, spread.y, flat.y])
	_ok(bool(e.get("_drop_fall")) and not bool(j.get("_drop_fall")), "spadek: poza lotu spod stropu tylko po puszczeniu stropu")
	_ok(spread.x > flat.x + 0.06 and spread.y > flat.y + 0.06, "spadek: dłonie i stopy szeroko na boki (dłonie %.2f vs %.2f m, stopy %.2f vs %.2f m)" % [spread.x, flat.x, spread.y, flat.y])
	var low_e := INF
	var low_j := INF
	for i in 50:
		_fly(e, {}, "idle", true, 0.0)
		_fly(j, {}, "idle", true, 0.0)
		if i < 18:
			low_e = minf(low_e, _hips_up(e))
			low_j = minf(low_j, _hips_up(j))
	var drop_e := _hips_up(e) - low_e
	var drop_j := _hips_up(j) - low_j
	print("[SKOCZEK-HANG] lądowanie: biodra w dół o %.3f m (bez `land_k` %.3f m)" % [drop_e, drop_j])
	_ok(not bool(e.get("_drop_fall")), "lądowanie: koniec pozy lotu")
	_ok(drop_e > 0.05 and drop_e > drop_j * 1.4, "lądowanie: ugięcie na czterech łapach mocniejsze niż zwykłe (%.3f vs %.3f m)" % [drop_e, drop_j])
	# skok pod strop: `climb` odwraca go już w locie; zwykły skok w górę nie
	var up := _make()
	for i in 30:
		_fly(up, {}, "idle", true, 0.0)
		_fly(j, {}, "idle", true, 0.0)
	for i in 12:
		_fly(up, {"climb": true}, "idle", false, -300.0 + 900.0 * DT * i)
		_fly(j, {}, "idle", false, -300.0 + 900.0 * DT * i)
	_ok(float(up.get("_inv_w")) > 0.6 and float(j.get("_inv_w")) < 0.01, "skok pod strop: do góry nogami już w locie (`_inv_w` %.2f, zwykły skok %.2f)" % [float(up.get("_inv_w")), float(j.get("_inv_w"))])
	_ok(not bool(up.get("_drop_fall")), "skok pod strop: bez pozy spadku")
	for n in [e, j, up]:
		n.free()

## Klatka na ziemi z ruchem (`step_px` px drogi w tej klatce, `sp` 2 — bieg) albo w locie; zwraca zdarzenia efektów.
func _run(e: Node3D, info: Dictionary, anim: String, grounded: bool, vy: float, step_px := 0.0, sp := 0) -> Array:
	var full := {"grounded": grounded, "rest": false, "alive": true, "hit_seq": 0, "hit_at": Vector2.ZERO, "hit_from": 1, "hp_frac": 1.0,
		"stir": false, "letgo": false, "shine": 0.0, "climb": false}
	full.merge(info, true)
	e.motion_context(full)
	e.track_hits(full)
	e.pose(DT, anim, false, Color.WHITE, 0.0, 1, true, vy, sp, false, step_px / DT, step_px)
	return e.take_fx()

func _evs(evs: Array, name: String) -> Array:
	return evs.filter(func(ev: Dictionary) -> bool: return String(ev.get("ev", "")) == name)

func _test_claws() -> void:
	var steps: Dictionary = (Enemy3D.SPEC["skoczek"] as Dictionary).get("steps", {})
	_ok(String(steps.get("claws", "")) == "skoczek_step" and ResourceLoader.exists("res://audio/sfx/enemies/skoczek_step_1.wav"), "pazury: własny stukot (`steps.claws` = skoczek_step)")
	_ok(String(steps.get("land", "")) == "skoczek_land" and ResourceLoader.exists("res://audio/sfx/enemies/skoczek_land_1.wav"), "lądowanie: własny chrzęst (`steps.land` = skoczek_land)")
	var e := _make()
	for i in 30:
		_run(e, {}, "idle", true, 0.0)
	var evs: Array = []
	for i in 90:                                        # 1,5 s biegu 84 px/s (enemy_defs.gd `speed`)
		evs.append_array(_run(e, {}, "run", true, 0.0, 84.0 * DT, 2))
	var st := _evs(evs, "step")
	print("[SKOCZEK-HANG] bieg 1,5 s: %d kontaktów pazurów" % st.size())
	_ok(st.size() >= 4 and st.all(func(ev: Dictionary) -> bool: return bool(ev["charge"])), "bieg: kontakty pazurów co pół cyklu (%d w 1,5 s), z flagą biegu" % st.size())
	var still: Array = []
	for i in 40:
		still.append_array(_run(e, {}, "idle", true, 0.0))
	_ok(_evs(still, "step").is_empty(), "postój: bez stukotu")
	# lądowanie: zdarzenie z siłą z prędkości spadku (doskok ok. 150 px/s, spadek z zasadzki ok. 330 px/s)
	var lands: Array = []
	for vy in [150.0, 330.0]:
		var vv: float = vy - 900.0 * DT * 10.0
		for i in 10:
			vv += 900.0 * DT
			_run(e, {}, "idle", false, vv)
		lands.append(_evs(_run(e, {}, "idle", true, 0.0), "claws_land"))
		for i in 30:
			_run(e, {}, "idle", true, 0.0)
	var k1: float = float(lands[0][0]["k"]) if lands[0].size() == 1 else -1.0
	var k2: float = float(lands[1][0]["k"]) if lands[1].size() == 1 else -1.0
	_ok(k1 > 0.2 and k2 > k1 + 0.2, "lądowanie: jeden chrzęst na lądowanie, mocniej z wyższego lotu (doskok %.2f, spadek %.2f)" % [k1, k2])
	# wejście pod strop to nie lądowanie
	var up_evs: Array = []
	for i in 12:
		up_evs.append_array(_run(e, {"climb": true}, "idle", false, -300.0 + 900.0 * DT * i))
	for i in 20:
		up_evs.append_array(_run(e, {"climb": false}, "sleep", false, 0.0))
	_ok(_evs(up_evs, "claws_land").is_empty(), "skok pod strop: bez chrzęstu lądowania")
	e.free()

## W czasie jednego szarpnięcia (0,4 s po trafieniu): najwyższe uniesienie dłoni (x) i stóp (y) oraz najniższy punkt łap (z) względem pozy bez trafienia (m świata).
func _jerk_run(e: Node3D, from: int, zone: int, seq: int, base: Dictionary) -> Vector3:
	var out := Vector3(0.0, 0.0, INF)
	for i in 24:
		_run(e, {"hit_seq": seq, "hit_from": from, "hit_zone": zone}, "idle", true, 0.0)
		for b in LIMBS:
			var d := _bone_y(e, b) - float(base[b])
			if String(b).ends_with("Hand"):
				out.x = maxf(out.x, d)
			else:
				out.y = maxf(out.y, d)
			out.z = minf(out.z, d)
	return out

func _test_jerk() -> void:
	var e := _make()
	for i in 40:
		_run(e, {}, "idle", true, 0.0)
	var base := {}
	for b in LIMBS:
		base[b] = _bone_y(e, b)
	var j0 := int(e.get("limb_jerks"))
	var fr := _jerk_run(e, 1, 0, 1, base)                             # z przodu (patrzy w prawo, strzał z prawej)
	var rest_err := 0.0
	for b in LIMBS:
		rest_err = maxf(rest_err, absf(_bone_y(e, b) - float(base[b])))
	var bk := _jerk_run(e, -1, 0, 2, base)                            # z tyłu
	var hv := _jerk_run(e, 1, 2, 3, base)                             # ciężkie z przodu (HIT_HEAVY)
	var low := minf(fr.z, minf(bk.z, hv.z))
	print("[SKOCZEK-HANG] szarpnięcie: z przodu dłonie +%.3f m (stopy +%.3f), z tyłu stopy +%.3f m (dłonie +%.3f), ciężkie dłonie +%.3f m, najniżej %.3f m" %
		[fr.x, fr.y, bk.y, bk.x, hv.x, low])
	_ok(int(e.get("limb_jerks")) == j0 + 3, "szarpnięcie: jedno na trafienie (%d)" % (int(e.get("limb_jerks")) - j0))
	_ok(fr.x > 0.03 and fr.y < 0.01, "z przodu: dłonie odrywają się od gruntu (+%.3f m), stopy stoją (+%.3f m)" % [fr.x, fr.y])
	_ok(bk.y > 0.03 and bk.x < 0.01, "z tyłu: stopy pod brzuch i w górę (+%.3f m), dłonie stoją (+%.3f m)" % [bk.y, bk.x])
	_ok(hv.x > fr.x * 1.3, "ciężkie trafienie szarpie mocniej (%.3f vs %.3f m)" % [hv.x, fr.x])
	_ok(low > -0.01, "szarpnięcie nie wbija łap w podłogę (najniżej %.3f m)" % low)
	_ok(rest_err < 0.01, "po szarpnięciu łapy wracają na miejsce (%.3f m)" % rest_err)
	e.free()

func _test_wounds() -> void:
	var e := _make()
	for i in 30:
		_run(e, {}, "idle", true, 0.0)
	var pins: RefCounted = e.get("_pins")
	_ok(pins != null, "rany przypięte do kości (`wounds.pinned`)")
	if pins == null:
		e.free()
		return
	_run(e, {"hit_seq": 1, "hit_at": Vector2(0.0, -8.0), "hp_frac": 0.7}, "idle", true, 0.0)
	_run(e, {"hit_seq": 2, "hit_at": Vector2(3.0, -6.0), "hp_frac": 0.4}, "idle", true, 0.0)
	for i in 20:
		_run(e, {"hit_seq": 2, "hp_frac": 0.4}, "idle", true, 0.0)
	_ok(int(e.get("wounds_added")) == 2 and int(pins.call("count")) == 2, "dwa trafienia — dwie rany (%d)" % int(pins.call("count")))
	var mats: Array = e.get("_mats")
	_ok(int((mats[0] as ShaderMaterial).get_shader_parameter("pin_n")) == 2, "rany w materiale (`pin_n` %s)" % str((mats[0] as ShaderMaterial).get_shader_parameter("pin_n")))
	_run(e, {"hit_seq": 3, "hit_at": Vector2(0.0, -7.0), "alive": false, "hp_frac": 0.0}, "idle", true, 0.0)
	for i in 30:
		_run(e, {"hit_seq": 3, "alive": false, "hp_frac": 0.0}, "idle", true, 0.0)
	_ok(int(pins.call("count")) == 3, "zabójcze trafienie też zostawia ranę na zwłokach (%d)" % int(pins.call("count")))
	e.free()
	# restart misji: żywy nie przechodzi przez `revive`, rany zmywa licznik z migawki, a kula z tej samej paczki już nie rani
	var r := _make()
	_run(r, {"washes": 3}, "idle", true, 0.0)
	_run(r, {"washes": 3, "hit_seq": 1, "hit_at": Vector2(0.0, -8.0), "hp_frac": 0.7}, "idle", true, 0.0)
	var had := int(r.get("_pins").call("count"))
	_run(r, {"washes": 0, "hit_seq": 2, "hit_at": Vector2(3.0, -6.0)}, "idle", true, 0.0)
	var pin_n: Variant = ((r.get("_mats") as Array)[0] as ShaderMaterial).get_shader_parameter("pin_n")
	_ok(had == 1 and int(r.get("_pins").call("count")) == 0 and int(pin_n) == 0, "po restarcie misji żywy ma czyste ciało (ran %d → %d)" % [had, int(r.get("_pins").call("count"))])
	_run(r, {"washes": 0, "hit_seq": 3, "hit_at": Vector2(0.0, -8.0), "hp_frac": 0.7}, "idle", true, 0.0)
	_ok(int(r.get("_pins").call("count")) == 1, "nowa kula znów rani")
	r.free()

## Wysokość głowy nad biodrami i wysunięcie dłoni przed biodra (m świata; patrzy w prawo).
func _hop_shape(e: Node3D) -> Vector2:
	var sk: Skeleton3D = e.get("_sk")
	var b: Dictionary = e.get("_b")
	var at := func(bone: String) -> Vector3:
		return sk.global_transform * sk.get_bone_global_pose(b[bone]).origin
	var hips: Vector3 = at.call("Hips")
	var hands: Vector3 = ((at.call("RightHand") as Vector3) + (at.call("LeftHand") as Vector3)) * 0.5
	return Vector2((at.call("Head") as Vector3).y - hips.y, hands.x - hips.x)

## Odskok po mocnym trafieniu (A4, `hop`): poza odrzutu — tułów w tył, dłonie nie lecą do przodu jak w doskoku.
func _test_hop() -> void:
	var h := _make()
	var j := _make()
	for i in 30:
		_run(h, {}, "idle", true, 0.0)
		_run(j, {}, "idle", true, 0.0)
	var vy := -100.0
	for i in 8:
		vy += 900.0 * DT
		_run(h, {"hop": true}, "idle", false, vy)
		_run(j, {}, "idle", false, vy)
	var hs := _hop_shape(h)
	var js := _hop_shape(j)
	print("[SKOCZEK-HANG] odskok: głowa nad biodrami %.3f m (doskok %.3f), dłonie przed biodrami %.3f m (doskok %.3f)" % [hs.x, js.x, hs.y, js.y])
	_ok(hs.x > js.x + 0.05 and hs.y < js.y - 0.05, "odskok: odrzucony w tył (głowa %.2f vs %.2f m nad biodrami, dłonie %.2f vs %.2f m przed nimi), nie poza doskoku" % [hs.x, js.x, hs.y, js.y])
	h.free()
	j.free()
