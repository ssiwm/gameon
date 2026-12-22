extends Node3D
## Strzelnica FPP — inni gracze na sąsiednich stanowiskach (RANGE_FPS_PLAN.md, etap 3). Każdy strzela u siebie (własne blachy, własna
## symulacja), ale widać go w tunelu: model postaci (char3d.gd, ten sam wygląd i broń co w grze) stoi na swoim stanowisku — a gdy to
## stanowisko zajmuje lokalny gracz, na najbliższym wolnym — patrzy i celuje tak, jak on (replikowane `player.range_pose`), klęka przy
## ławie, a jego strzał daje błysk, światło i dźwięk z jego miejsca (licznik `player.range_shots`). Obraz tylko lokalny (range_view.gd
## woła `tick`); w kryjówce ten sam gracz stoi zaparkowany przy drzwiach.

const Char3D := preload("res://scripts/char3d.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Motion := preload("res://scripts/weapon_motion.gd")
const WeaponView := preload("res://scripts/weapon_view.gd")
const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const LAYER := 1 << 17                 ## warstwa światła postaci kolegów (rysuje je zwykła warstwa 1)
const BACK := 0.15                    ## m — postać za linią ognia (oczy na z ≈ 0, jak u lokalnego gracza)

var view: Node                        ## range_view.gd (dźwięk 3D)
var fp: Node                          ## fp_mode.gd lokalnego gracza
var _lamp: OmniLight3D                ## światło stanowisk, tylko dla postaci kolegów: lampy toru świecą na nich od tyłu i z góry
var _others := {}                     ## gracz → {c3, actor, shots, flash, flash_t, shot_t, cycle_t, motion, draw}

func setup(v: Node, f: Node) -> void:
	view = v
	fp = f
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0.0, RangeSim.LANE_H - 0.45, -0.75)
	_lamp.light_color = Color(1.0, 0.93, 0.82)
	_lamp.light_energy = 1.5
	_lamp.light_specular = 0.6
	_lamp.omni_range = 4.0
	_lamp.light_cull_mask = LAYER
	_lamp.visible = false
	add_child(_lamp)

## Co klatkę: dołącza / zwalnia postacie graczy, którzy weszli / wyszli ze strzelnicy, i ustawia ich pozę.
func tick(delta: float) -> void:
	var me: Node = fp.player if fp != null and is_instance_valid(fp) else null
	var alive := {}
	for p in get_tree().get_nodes_in_group("players"):
		if p == me or p.is_queued_for_deletion() or bool(p.get("is_bot")) or not bool(p.get("in_range")):
			continue
		alive[p] = true
		if not _others.has(p):
			var o := _make(p)
			if o.is_empty():
				continue
			_others[p] = o
		_drive(p, _others[p], delta)
	for p in _others.keys():
		if not alive.has(p) or not is_instance_valid(p):
			_release(_others[p])
			_others.erase(p)
	_lamp.visible = not _others.is_empty()

func _exit_tree() -> void:
	for p in _others.keys():
		_release(_others[p])
	_others.clear()

## Postać gracza w tunelu: osobny char3d (ten sam wygląd i kolory co w grze), model i broń przepięte do świata tunelu (jak view3d._make_rig).
func _make(p: Node) -> Dictionary:
	var src = p.get("c3d")
	var look := String(src._char_name) if src != null and is_instance_valid(src) else Char3D.DEFAULT_CHAR
	var c3 = Char3D.new()
	c3.name = "RangeOther_" + String(p.name)
	c3.visible = false
	view.add_child(c3)
	if not c3.setup(look):
		c3.queue_free()
		return {}
	if src != null and is_instance_valid(src):
		c3.set_palette(int(src._palette))
		c3.set_face(int(src._face_id))
		c3.set_accessories(int(src._head_acc), int(src._back_acc))
	for vp in [c3._vp, c3._vpn]:
		if vp != null:
			(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	c3._sprite.visible = false
	var actor := Node3D.new()
	actor.name = "Other_" + String(p.name)
	add_child(actor)
	c3.set_back_tool(String(Weapons.def(Weapons.TOOL).key))
	var o := {"c3": c3, "actor": actor, "shots": int(p.get("range_shots")), "flash_t": 0.0, "shot_t": -1.0, "cycle_t": -1.0, "motion": Motion.new(), "draw": WeaponView.Draw.new()}
	var fl := OmniLight3D.new()
	fl.light_color = Color(1.0, 0.75, 0.42)
	fl.omni_range = 5.0
	fl.light_energy = 0.0
	add_child(fl)
	o["flash"] = fl
	return o

## Postać i części z `Char3D.RIG_SLOTS` z char3d do aktora w tunelu: char3d buduje je we własnym świecie i wymienia w trakcie gry (nowa broń,
## rekwizyt w dłoni przy przeładowaniu), więc wołane po każdym `update`.
func _adopt(o: Dictionary) -> void:
	var c3 = o["c3"]
	var actor := o["actor"] as Node3D
	var model = c3._char_node
	if model != null and is_instance_valid(model) and (model as Node).get_parent() != actor:
		(model as Node).reparent(actor, false)
		for mi in (model as Node).find_children("*", "MeshInstance3D", true, false):
			if (mi as MeshInstance3D).layers == 2:
				(mi as MeshInstance3D).visible = false          # kopie z przebiegu normalnych sprite'a 2D
			else:
				(mi as MeshInstance3D).layers |= LAYER
	for slot: String in Char3D.RIG_SLOTS:
		var part = c3.get("_" + slot)
		if part == null or not is_instance_valid(part) or (part as Node).get_parent() == actor:
			continue
		(part as Node).reparent(actor, false)
		for mi in (part as Node).find_children("*", "MeshInstance3D", true, false) + ([part] if part is MeshInstance3D else []):
			if (mi as MeshInstance3D).layers != 2:
				(mi as MeshInstance3D).layers |= LAYER
		var twin = c3.get("_" + slot + "_n")                    # kopia dla przebiegu normalnych (tylko broń i kilof)
		if twin != null and is_instance_valid(twin):
			(twin as Node3D).visible = false

func _drive(p: Node, o: Dictionary, delta: float) -> void:
	var c3 = o["c3"]
	var src = p.get("c3d")
	if src != null and is_instance_valid(src):
		if String(src._char_name) != String(c3._char_name):
			c3.set_look(String(src._char_name))
		c3.set_palette(int(src._palette))
		c3.set_face(int(src._face_id))
		c3.set_accessories(int(src._head_acc), int(src._back_acc))
	var pose: Vector4 = p.get("range_pose")
	var w_id := int(p.get("weapon"))
	var d := Weapons.def(w_id)
	# Broń w dłoniach, na plecach i w kaburze — te same zasady co w grze (weapon_view.gd `Draw`)
	var kit: Vector3i = p.get("kit")
	var fits: PackedInt32Array = p.get("fits")
	var draw: WeaponView.Draw = o["draw"]
	if draw.step(p, WeaponView.Draw.secs_of(kit, d), delta):
		o["shot_t"] = -1.0                                      # odrzut i cykl poprzedniej broni nie przechodzą na nową
		o["cycle_t"] = -1.0
	var held_key := String(Weapons.def(draw.held).key)
	c3.set_gun(held_key, _fit(fits, draw.held), int(draw.notches.get(draw.held, 0)))
	c3.draw_to = String(d.key) if draw.stowing() else ""
	c3.set_sidearm(_fit(fits, Weapons.START_SIDEARM), int(draw.notches.get(Weapons.START_SIDEARM, 0)))
	var stow_id := draw.stowed(kit)
	if stow_id >= 0:
		c3.set_stowed_gun(String(Weapons.def(stow_id).key), _fit(fits, stow_id), int(draw.notches.get(stow_id, 0)))
	else:
		c3.set_stowed_gun("")
	# Przeładowanie, odrzut i cykl (pompka, zamek) kolegi z replikowanego `w_action` i licznika `range_shots`
	var mot: Motion = o["motion"]
	var wa = p.get("w_action")
	var wc_clk = p.get("w_action_clock")
	if wa is Vector4i and wc_clk is Vector2:
		mot.sample(wa, wc_clk, delta)
		c3.reload_t = mot.phase if mot.action.y == Motion.RELOAD else -1.0
		c3.reload_variant = mot.action.w
	else:
		c3.reload_t = -1.0
	var shots := int(p.get("range_shots"))
	var fl := o["flash"] as OmniLight3D
	if shots != int(o["shots"]):
		o["shots"] = shots
		o["flash_t"] = 0.05
		o["shot_t"] = 0.0
		o["cycle_t"] = 0.0
		c3.shot_fired()
		var up := 1.05 if pose.w > 0.5 else 1.45
		var actor_pos := Vector3(float(RangeSim.STATIONS[_slot(int(pose.x))]), 0.0, BACK)
		var actor_b := Basis(Vector3.UP, PI * 0.5 + pose.y)
		fl.global_position = actor_pos + actor_b * Vector3(0.75 * cos(pose.z), up + 0.75 * sin(pose.z), 0.0)
		if not d.is_continuous():
			view._play3d(String(d.sfx), int(d.sfx_count), fl.global_position, float(d.sfx_vol) - 2.0, 0.04)
	var st := float(o["shot_t"])
	if st >= 0.0:
		st += delta
		if st > 0.55:
			st = -1.0
		o["shot_t"] = st
	var cyc := float(o["cycle_t"])
	if cyc >= 0.0:
		cyc += delta / maxf(Weapons.def_build(w_id, Weapons.build_of(0, _fit(fits, w_id))).cooldown, 0.1)
		if cyc >= 1.0:
			cyc = -1.0
		o["cycle_t"] = cyc
	c3.cycle_t = cyc if c3.reload_t < 0.0 else -1.0
	c3.draw_t = draw.t if c3.reload_t < 0.0 else -1.0
	var rp := Motion.recoil_at(held_key, st, 0.7 if pose.w > 0.5 else 1.0)
	c3.fire_t = st
	c3.gun_recoil_m = rp.x
	c3.gun_recoil_rad = rp.y
	c3._on_screen = true
	c3.update(delta, "crouch" if pose.w > 0.5 else "idle", 1.0, Vector2.RIGHT.rotated(-pose.z), 0.0, true)
	_adopt(o)
	var actor := o["actor"] as Node3D
	actor.position = Vector3(float(RangeSim.STATIONS[_slot(int(pose.x))]), 0.0, BACK)
	actor.basis = Basis(Vector3.UP, PI * 0.5 + pose.y)                # model patrzy w +x; obrót o 90° — w głąb tunelu (−z), plus odchylenie
	var pp = c3._parts_pose
	if pp != null:
		if o.get("mag_pose") == pp and int(pp.mag_dropped_seq) > int(o["mag_seq"]):       # pusty magazynek spada jak u lokalnego gracza
			var mag: Node3D = pp.loose_mag()
			if mag != null:
				var mx: Transform3D = actor.global_transform * (pp.mag_drop_xform as Transform3D)
				view._fx.drop_mag(mag, mx * (mag.get_meta("at") as Vector3), mx.basis, Vector3(randf_range(-0.2, 0.2), -0.5, randf_range(-0.2, 0.2)))
		o["mag_pose"] = pp
		o["mag_seq"] = int(pp.mag_dropped_seq)
	o["flash_t"] = maxf(0.0, float(o["flash_t"]) - delta)
	fl.light_energy = 6.0 * float(o["flash_t"]) / 0.05

## Kod części broni `w` z replikowanego `player.fits` (brak wpisu = fabryczna).
static func _fit(fits: PackedInt32Array, w: int) -> int:
	return int(fits[w]) if w >= 0 and w < fits.size() else 0

## Stanowisko do pokazania: własne, a gdy zajmuje je lokalny gracz — najbliższe wolne (dwaj gracze na jednym stanowisku nachodziliby na kamerę).
func _slot(st: int) -> int:
	var n := RangeSim.STATIONS.size()
	st = clampi(st, 0, n - 1)
	var mine := int(fp.station) if fp != null and is_instance_valid(fp) else -1
	if st != mine:
		return st
	for k in [1, -1, 2, -2]:
		var s2: int = st + k
		if s2 >= 0 and s2 < n:
			return s2
	return st

func _release(o: Dictionary) -> void:
	for k in ["actor", "flash"]:
		if o.has(k) and is_instance_valid(o[k]):
			(o[k] as Node).queue_free()
	if is_instance_valid(o["c3"]):
		(o["c3"] as Node).queue_free()
