extends Node3D
## Strzelnica FPP — inni gracze na sąsiednich stanowiskach (RANGE_FPS_PLAN.md, etap 3). Każdy strzela u siebie (własne blachy, własna
## symulacja), ale widać go w tunelu: model postaci (char3d.gd, ten sam wygląd i broń co w grze) stoi na swoim stanowisku — a gdy to
## stanowisko zajmuje lokalny gracz, na najbliższym wolnym — patrzy i celuje tak, jak on (replikowane `player.range_pose`), opiera się
## o ławę, a jego strzał daje płomień, dym, łuskę, światło i dźwięk z jego broni (licznik `player.range_shots`; płomień, dym i łuska jak
## u lokalnego gracza — range_fx.gd). Obraz tylko lokalny (range_view.gd woła `tick`); w kryjówce ten sam gracz stoi zaparkowany przy drzwiach.

const Char3D := preload("res://scripts/char3d.gd")
const Weapons := preload("res://scripts/weapons.gd")
const WeaponDef := preload("res://scripts/weapon_def.gd")
const Motion := preload("res://scripts/weapon_motion.gd")
const WeaponView := preload("res://scripts/weapon_view.gd")
const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const RangeFx := preload("res://scripts/range3d/range_fx.gd")
const LAYER := 1 << 17                 ## warstwa światła postaci kolegów (rysuje je zwykła warstwa 1)
const BACK := 0.22                    ## m — postać za linią ognia: kamizelka i ładownice przed tylną krawędzią ławy (z = 0)
const BACK_BRACE := 0.30              ## m — przy oparciu dalej: nad blatem są tylko przedramiona i broń
const LOW := {"spread12": 0.33, "p64": 0.28, "gniew4": 0.26, "hkm9": 0.17, "lr7": 0.24}     ## m — o tyle niżej stoi oparty: łokieć albo dłoń pod bronią leży na blacie (RangeSim.BENCH_H)
const LOW_ANY := 0.29                 ## … pozostałe bronie
const LOW_SPEED := 1.3                ## m/s — schodzenie do oparcia i wstawanie
const MAG_TOSS := [1.5, 0.95]         ## m/s — puste magazynki odrzucone w lewo, na przemian dalej i bliżej: obok toru, którym wchodzi świeży i w którym broń opiera się o ławę. Tyle leży naraz — następny zajmuje miejsce starszego
const FLASH_S := 0.05                 ## s — światło błysku
const FLASH_K := 0.3                  ## energia błysku kolegi względem własnego: jego wylot jest metr od ściany i ławy, na które patrzy gracz

var view: Node                        ## range_view.gd (dźwięk 3D)
var fp: Node                          ## fp_mode.gd lokalnego gracza
var _lamp: OmniLight3D                ## światło stanowisk, tylko dla postaci kolegów: lampy toru świecą na nich od tyłu i z góry
static var _hulls := {}               ## siatka magazynka → punkty dolnej połowy jej otoczki (`_room`)
var _others := {}                     ## gracz → {c3, actor, shots, flash, flash_t, flash_e, shot_t, cycle_t, motion, draw, bolts, low (m, o ile zszedł do ławy), probe}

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
	var o := {"c3": c3, "actor": actor, "shots": int(p.get("range_shots")), "flash_t": 0.0, "flash_e": 0.0, "low": 0.0, "mags": 0, "shot_t": -1.0, "cycle_t": -1.0, "motion": Motion.new(), "draw": WeaponView.Draw.new(), "bolts": WeaponView.Bolts.new()}
	o["probe"] = func(_x: float) -> float: return float(o["low"]) * Char3D.WP_PER_M     # podłoga dla opuszczonej postaci (`_drive`)
	var fl := OmniLight3D.new()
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
	var fired := shots != int(o["shots"])
	if fired:
		o["shots"] = shots
		o["shot_t"] = 0.0
		o["cycle_t"] = 0.0
		c3.shot_fired()
		if w_id == Weapons.CIEGNO6:
			o["bolts"].shot(_fit(fits, w_id))
	c3.bow.rounds = o["bolts"].step(p, mot, _fit(fits, Weapons.CIEGNO6))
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
	# Oparcie o ławę: postawa stojąca opuszczona o `low` na ugiętych nogach (stopy zostają na podłodze), aż na blacie oprze się ręka albo
	# magazynek; do przeładowania wstaje, bo magazynek i dłonie schodzą wtedy poniżej blatu
	var low := clampf(_room(o), 0.0, float(LOW.get(held_key, LOW_ANY))) if pose.w > 0.0 and c3.reload_t < 0.0 else 0.0
	low *= pose.w
	o["low"] = move_toward(float(o["low"]), low, LOW_SPEED * delta)
	low = float(o["low"])
	if low > 0.0:
		c3.terrain(0.0, o["probe"])
	else:
		c3.terrain(NAN, Callable())
	c3.update(delta, "idle", 1.0, Vector2.RIGHT.rotated(-pose.z), 0.0, true)
	_adopt(o)
	var actor := o["actor"] as Node3D
	actor.position = Vector3(float(RangeSim.STATIONS[_slot(int(pose.x))]), -low, lerpf(BACK, BACK_BRACE, minf(low / LOW_ANY, 1.0)))
	actor.basis = Basis(Vector3.UP, PI * 0.5 + pose.y)                # model patrzy w +x; obrót o 90° — w głąb tunelu (−z), plus odchylenie
	var pp = c3._parts_pose
	if pp != null:
		if o.get("mag_pose") == pp and int(pp.mag_dropped_seq) > int(o["mag_seq"]):
			var mag: Node3D = pp.loose_mag()
			if mag != null:
				var mx: Transform3D = actor.global_transform * (pp.mag_drop_xform as Transform3D)
				view._fx.drop_mag(mag, mx * (mag.get_meta("at") as Vector3), mx.basis, actor.basis * Vector3(randf_range(-0.2, 0.2), 1.4, -float(MAG_TOSS[int(o["mags"]) % MAG_TOSS.size()])), MAG_TOSS.size(), p.get_instance_id())
				o["mags"] = int(o["mags"]) + 1
		o["mag_pose"] = pp
		o["mag_seq"] = int(pp.mag_dropped_seq)
	if fired:
		_shot(o, d, _fit(fits, w_id))
	fl.light_energy = float(o["flash_e"]) * float(o["flash_t"]) / FLASH_S
	o["flash_t"] = maxf(0.0, float(o["flash_t"]) - delta)             # po ustawieniu światła: pierwsza klatka strzału ma pełny błysk

## Ile postać może się opuścić, zanim magazynek trzymanej broni oprze się o blat (m). Z poprzedniej klatki, więc niżej od `o["low"]`.
func _room(o: Dictionary) -> float:
	var lowest := INF
	var pp = o["c3"]._parts_pose
	for node: Node3D in pp._mag if pp != null else []:
		for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false) + ([node] if node is MeshInstance3D else []):
			if mi.mesh is PrimitiveMesh:                              # osprzęt zbiornika HKM-9 z kodu: nowy przy każdej zmianie broni i nigdy nie najniższy
				continue
			if not _hulls.has(mi.mesh):
				var mid := mi.mesh.get_aabb().get_center().y
				_hulls[mi.mesh] = Array(mi.mesh.create_convex_shape().points).filter(func(v: Vector3) -> bool: return v.y < mid)
			for v: Vector3 in _hulls[mi.mesh]:
				var at := mi.global_transform * v
				if at.z < 0.0 and at.z > RangeSim.BENCH_Z:
					lowest = minf(lowest, at.y)
	return lowest - RangeSim.BENCH_H + float(o["low"])

## Strzał kolegi z wylotu jego broni: światło, płomień i dym, dźwięk, a po odejściu zamka łuska. Promień i ogień ciągły dają samo światło.
func _shot(o: Dictionary, d: WeaponDef, code: int) -> void:
	var gun: Node3D = o["c3"]._gun
	if gun == null or not is_instance_valid(gun):
		return
	var info: Dictionary = o["c3"]._gun_info
	var at := gun.global_transform * (info.get("muzzle", Vector3(0.6, 0.1, 0.0)) as Vector3)
	var fl := o["flash"] as OmniLight3D
	fl.global_position = at
	if d.is_continuous():
		o["flash_t"] = FLASH_S
		o["flash_e"] = 1.6
		fl.light_color = Color(0.55, 0.9, 1.0) if d.kind == WeaponDef.Kind.BEAM else Color(1.0, 0.55, 0.18)
		return
	var b: WeaponDef = Weapons.def_build(d.id, Weapons.build_of(0, code))          # z tłumikiem płomień, błysk i huk są mniejsze
	if RangeFx.flashes(b):
		o["flash_t"] = FLASH_S
		o["flash_e"] = RangeFx.flash_energy(b) * FLASH_K
		fl.light_color = RangeFx.flash_light_color(b)
		view._fx.shot(b, at, gun.global_transform.basis.x)
	view._play3d(b.shot_sfx(), b.shot_sfx_count(), at, float(b.sfx_vol) - 2.0, 0.04)
	if b.casing > 0:
		get_tree().create_timer(view.eject_s(b)).timeout.connect(_eject.bind(b, info, gun.get_instance_id()))

func _eject(d: WeaponDef, info: Dictionary, gun_id: int) -> void:
	var gun := instance_from_id(gun_id) as Node3D                    # w tym czasie mógł zmienić broń albo wyjść
	if gun != null and gun.is_inside_tree():
		view._fx.eject_from(d, info, gun.global_transform * RangeFx.port(info), gun.global_transform.basis.orthonormalized())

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
	o.erase("probe")                                              # lambda trzyma `o`
	for k in ["actor", "flash"]:
		if o.has(k) and is_instance_valid(o[k]):
			(o[k] as Node).queue_free()
	if is_instance_valid(o["c3"]):
		(o["c3"] as Node).queue_free()
