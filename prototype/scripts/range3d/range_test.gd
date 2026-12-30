extends Node
## Test headless strzelnicy FPP (RANGE_FPS_PLAN.md, etap 0):
##
##   godot --headless --path . -- --host --rangetest --autoquit=150
##
## Kryjówka, gracz wchodzi na strzelnicę (fp_mode.gd) i strzela tym samym kontrolerem broni co na misji (sim_fire):
## 1. Pięć strzałów w środki blach z M-83 przewraca pięć blach, stoper daje czas przebiegu, po RESET_T s blachy wstają.
## 2. Podrzut unosi linię strzału: seria bez ściągania trafia wyżej niż pierwszy strzał.
## 3. Amunicja ćwiczebna: przeładowanie nie zmienia zapasu, strzały nie zużywają broni; magazynek ubywa jak w grze.
## 4. Oparcie przy ławie (przyklęk) to `wc.braced` — jak oparcie o krawędź w grze.
## 5. Wyjście przywraca zwykłe strzelanie (range_sink, practice, player.fp).
## 6. Etap 1: drzwi w kryjówce (range_door.gd) — [E] przy drzwiach wchodzi, postać zaparkowana (`in_range`), wynik przebiegu trafia
##    na tablicę drużyny przez serwer; serwer odrzuca wynik niewiarygodny, z innej broni i od gracza spoza strzelnicy.
## 7. Etap 2: przyrządy z modelu (gun_proc.py → sight_rear / sight_front) leżą w osi kamery przy celowaniu, ćwiczenie z przeładowaniem
##    (4 blachy, 2 naboje w magazynku, wynik z przeładowaniem na osobnej części tablicy), rekordy osobiste broni w profilu (czas, grupa),
##    porównanie dwóch ostatnich grup na papierze z warunkami serii (obsługa, lufa, oparcie).
## 8. Szafa z bronią: każda broń palna do ręki na strzelnicy, przy wyjściu wraca zestaw z wejścia (bronie, magazynki, lufa); karta zbrojowni
##    (ARMORY_CLARITY_PLAN.md Z4): zakładki BROŃ / CZĘŚCI, wiersze, akcje i taśma z klawiszami z rejestru, kamera nad przegrodą.
## 9. Modele wyposażenia (range_dress.gd, 1.7.962): wszystkie części w pliku, wymiary jak bryły z symulacji, napisy w polach tablic, ślady trafień.
## Wynik: linie [RANGE-TEST] i kod wyjścia (0 = OK).

const RangeDoor := preload("res://scripts/range3d/range_door.gd")
const RangeSim := preload("res://scripts/range3d/range_sim.gd")
const Weapons := preload("res://scripts/weapons.gd")
const Parts := preload("res://scripts/parts.gd")
const Actions := preload("res://scripts/actions.gd")
const RangeView := preload("res://scripts/range3d/range_view.gd")
const Char3D := preload("res://scripts/char3d.gd")
const RangeTargets := preload("res://scripts/range3d/range_targets.gd")
const RangeDress := preload("res://scripts/range3d/range_dress.gd")
const RangeLocker := preload("res://scripts/range3d/range_locker.gd")
const RangeFx := preload("res://scripts/range3d/range_fx.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const Upgrades := preload("res://scripts/upgrades.gd")
const ArmoryView := preload("res://scripts/stations/armory_view.gd")
const StationKit := preload("res://scripts/station_kit.gd")

## Kryjówka bez `--view3dheadless`: tyle z view3d.gd, ile czyta range_view.gd.
class Hub:
	extends Node2D
	var _blind := false
	var _vp_bg := SubViewport.new()
	var _vp_fg := SubViewport.new()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			_vp_bg.free()
			_vp_fg.free()

var main: Node2D
var player: CharacterBody2D
var door: Node2D
var failed := 0
var total := 0

func check(label: String, ok: bool) -> void:
	total += 1
	if not ok:
		failed += 1
	print("[RANGE-TEST] %s  %s" % ["PASS" if ok else "FAIL", label])

func info(label: String) -> void:
	print("[RANGE-TEST] INFO  %s" % label)

func run(m: Node2D) -> void:
	main = m
	Profile.persist = false
	Profile.range_best = {}                                    # rekordy osobiste z prawdziwego profilu nie mieszają się do testu
	await get_tree().create_timer(1.5).timeout
	player = m.get_node("Players").get_node_or_null("1")
	door = get_tree().get_first_node_in_group("range_door") as Node2D
	check("kryjówka, gracz i drzwi strzelnicy", player != null and door != null)
	if player == null or door == null:
		_finish()
		return
	door.board = []                                              # tablica z ustawień gracza (Settings.range_board) nie miesza się do testu
	await _t_static()
	_t_view_static()
	_t_drops()
	_t_flame()
	_t_kit()
	_t_sights()
	_t_records()
	await _t_door()
	await _t_options()
	await _t_plates()
	_t_special_sim()
	_t_extras_sim()
	await _t_special_hook()
	await _t_coop_pose()
	await _t_ally_brace()
	await _t_server()
	await _t_drill()
	await _t_compare()
	await _t_locker()
	await _t_climb()
	await _t_practice()
	await _t_brace()
	await _t_leave()
	_finish()

func _finish() -> void:
	print("[RANGE-TEST] ==== %s (%d/%d) ====" % ["PASS" if failed == 0 else "FAIL", total - failed, total])
	Audio.quit_game(1 if failed > 0 else 0)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

## Geometria i stożek rozrzutu bez gracza.
func _t_static() -> void:
	var sim := RangeSim.new()
	var eye := Vector3(0.0, RangeSim.EYE_STAND, 0.0)
	var h := sim.trace(eye, sim.aim_at(eye, 2))
	check("promień w środek blachy 3 trafia blachę 3", h.get("kind") == "plate" and int(h.get("index", -1)) == 2)
	var miss := sim.trace(eye, Vector3(0.0, 0.0, -1.0))
	check("promień prosto w tunel trafia kulochwyt (%s)" % miss.get("kind"), miss.get("kind") == "backstop")
	var down := sim.trace(eye, Vector3(0.0, -1.0, -0.2).normalized())
	check("promień w dół trafia ławę (%s)" % down.get("kind"), down.get("kind") == "bench")
	var d := Weapons.def(Weapons.M83)
	var worst := 0.0
	for s in 200:
		for v in RangeSim.pellet_dirs3(d, Basis.IDENTITY, s, 0.0):
			worst = maxf(worst, rad_to_deg((v as Vector3).angle_to(Vector3.FORWARD)))
	check("stożek M-83 nie szerszy niż jitter (%.2f° ≤ %.2f°)" % [worst, d.jitter_deg], worst <= d.jitter_deg + 0.01)
	var sg := Weapons.def(Weapons.SPREAD12)
	var dirs := RangeSim.pellet_dirs3(sg, Basis.IDENTITY, 7, 0.0)
	var wide := 0.0
	for v in dirs:
		wide = maxf(wide, rad_to_deg((v as Vector3).angle_to(Vector3.FORWARD)))
	check("SPREAD-12: %d śrucin, najdalsza %.1f° ≤ %.1f°" % [dirs.size(), wide, sg.cone_half_deg(0.0)], dirs.size() == sg.pellets and wide <= sg.cone_half_deg(0.0) + 0.01)

## Magazynki upuszczane w jedno miejsce kładą się na ławie, na podłodze albo na sobie, także gdy najstarszy zniknie spod innych. Łuski mają
## osobny limit i ich nie zabierają.
func _t_drops() -> void:
	var gun := GunModel.build("m83", [], Vector3.ZERO)
	var parts := PartsPose.new()
	parts.bind(gun, "m83")
	var hang := 0
	var awake := 0
	var mags := 0
	var cases := 0
	for s in 12:
		seed(100 + s)
		var fx := RangeFx.new()
		main.add_child(fx)
		fx.set_physics_process(false)
		for i in 14:
			fx.drop_mag(parts.loose_mag(), Vector3(randf_range(-0.03, 0.03), 1.1, randf_range(-0.24, -0.06)), Basis(Vector3.UP, PI * 0.5), Vector3(0.0, -0.6, 0.0))
			for k in 6:
				fx.eject(Vector3(1.0, 1.3, -0.3), Vector3(1.0, 1.0, 0.0), RangeFx.Case.RIFLE)
			for k in 150:
				fx._physics_process(1.0 / 60.0)
			hang += _hanging(fx)
		var lying: Array = fx._casings.filter(func(c: Dictionary) -> bool: return c.get("is_mag", false))
		awake += lying.filter(func(c: Dictionary) -> bool: return not c["rest"]).size()
		mags += lying.size()
		cases += fx._casings.size() - lying.size()
		fx.free()
	gun.free()
	var tank := GunModel.build("hkm9", ["hkm_tank"], Vector3.ZERO)
	parts.bind(tank, "hkm9")
	var tight := 0
	for s in 8:                                                  # strzelec obrócony o 40° w lewo: między stosem a przegrodą nie ma miejsca na następny długi zbiornik
		seed(200 + s)
		var fx := RangeFx.new()
		main.add_child(fx)
		fx.set_physics_process(false)
		for i in 8:
			fx.drop_mag(parts.loose_mag(), Vector3(-0.26, 1.15, -0.2), Basis.from_euler(Vector3(0.7, 2.6, -0.2)), Vector3(randf_range(-0.3, 0.3), randf_range(-0.9, -0.4), randf_range(-0.3, 0.3)))
			for k in 150:
				fx._physics_process(1.0 / 60.0)
		for k in 360:
			fx._physics_process(1.0 / 60.0)
		tight += fx._casings.filter(func(c: Dictionary) -> bool: return not c["rest"]).size()
		hang += _hanging(fx)
		fx.free()
	tank.free()
	randomize()
	check("zbiorniki HKM-9 upuszczone w ciasnym miejscu wszystkie się kładą (ruchomych %d z 64)" % tight, tight == 0)
	check("upuszczone magazynki: żaden nie wisi (%d), wszystkie leżą (ruchomych %d), limity osobno: %d magazynków, %d łusek na 12 prób" % [hang, awake, mags, cases],
		hang == 0 and awake == 0 and mags == 12 * RangeFx.MAGS_MAX and cases == 12 * RangeFx.CASINGS_MAX)

## Płomień i dym strzału gasną także wtedy, gdy pierwsza klatka po strzale ma ujemny czas.
func _t_flame() -> void:
	var fx := RangeFx.new()
	main.add_child(fx)
	fx.set_physics_process(false)
	fx.shot(Weapons.def(0), Vector3.ZERO, Vector3.FORWARD)
	var lit := func() -> int: return (fx._flames + fx._puffs).filter(func(f: Dictionary) -> bool: return (f["node"] as Node3D).visible).size()
	var fresh: int = lit.call()
	for dt: float in [-0.0002, RangeFx.FLAME_S, 0.01]:
		fx._process(dt)
	var smoke: int = lit.call()
	for dt: float in [RangeFx.PUFF_S, 0.01]:
		fx._process(dt)
	check("płomień i dym strzału: po strzale %d, potem sam dym %d, na końcu %d" % [fresh, smoke, lit.call()], fresh == 2 and smoke == 1 and lit.call() == 0)
	fx.free()

## Ile leżących magazynków nie ma pod sobą ławy, podłogi ani innego magazynka.
func _hanging(fx: RangeFx) -> int:
	var lying: Array = fx._casings.filter(func(c: Dictionary) -> bool: return c.get("is_mag", false) and c["rest"])
	var out := 0
	for c in lying:
		var n := c["node"] as Node3D
		var p := n.position
		var r := RangeFx._reach(n.basis, c["ext"])
		var under := RangeSim.BENCH_H if p.y >= RangeSim.BENCH_H and p.z - r.z <= 0.0 and p.z + r.z >= RangeSim.BENCH_Z else 0.0
		for o in lying:
			var q := (o["node"] as Node3D).position
			var sum := r + RangeFx._reach((o["node"] as Node3D).basis, o["ext"])
			if o != c and q.y < p.y and absf(p.x - q.x) < sum.x and absf(p.z - q.z) < sum.z:
				under = maxf(under, q.y + GunModel.rest_height(o["node"]))
		out += int(p.y - GunModel.rest_height(n) - under > 0.01)
	return out

## Obraz bez okna: kulochwyt, sprężyna odrzutu i mieszanie obrazu rąk (audyt 2026-12-22).
func _t_view_static() -> void:
	var eye := Vector3(0.0, 1.62, 0.0)
	var up: Array = RangeView.trap_point(eye, Vector3(0.4, 1.7, -RangeSim.LANE_L))
	var low: Array = RangeView.trap_point(eye, Vector3(0.4, 0.3, -RangeSim.LANE_L))
	check("kulochwyt: blacha górą do strzelca (%.1f m), stopą w głąb (%.1f m); wał piasku przed nią" % [RangeView.TRAP_TOP.x, RangeView.TRAP_FOOT.x],
		RangeView.TRAP_TOP.x > RangeView.TRAP_FOOT.x and RangeView.BERM_TOE.x > RangeView.BERM_TOP.x and RangeView.slope_normal(RangeView.TRAP_TOP, RangeView.TRAP_FOOT).y < 0.0)
	check("ślad na kulochwycie leży na blasze (z %.2f) albo na piasku (z %.2f), nie w powietrzu" % [(up[0] as Vector3).z, (low[0] as Vector3).z],
		not up[2] and low[2] and (up[1] as Vector3).z > 0.0 and (low[1] as Vector3).y > 0.0 and (up[0] as Vector3).z > RangeView.TRAP_FOOT.x and (up[0] as Vector3).z < RangeView.TRAP_TOP.x)
	var worst := 0.0
	for dt: float in [1.0 / 240.0, 1.0 / 60.0, 0.08, 0.15, 0.4]:     # także przycięcia: jeden krok na klatkę rozbiegał się powyżej ~60 ms
		var st: Array[Vector3] = [Vector3.ZERO, RangeView.REC_IMPULSE]
		for i in 60:
			st = RangeView.recoil_step(st[0], st[1], dt)
			worst = maxf(worst, st[0].length())
		worst = maxf(worst, st[0].length())
	check("odrzut: sprężyna nie rozbiega się przy przycięciach (najdalej %.3f m)" % worst, worst < 0.06)

## Modele wyposażenia (`tools/range_kit.py`) stoją dokładnie na bryłach z symulacji: kula liczona analitycznie trafia w to, co widać.
func _t_kit() -> void:
	var missing := PackedStringArray()
	var bare := PackedStringArray()
	var tris := 0
	for n in ["lamp", "absorber", "baffle", "stand", "plate", "target_frame", "mover_rail", "mover_cart", "board_drill", "board_paper", "sign",
			"bench", "divider", "trap", "berm", "baulk", "conduit", "junction", "duct", "collar", "locker", "locker_door", "locker_leaf", "gooseneck", "tray", "crate", "brass"]:
		var m := RangeDress.mesh(n)
		if m == null:
			missing.append(n)
			continue
		tris += m.get_faces().size() / 3
		for i in m.get_surface_count():
			var mat := m.surface_get_material(i) as StandardMaterial3D
			if mat == null or not RangeDress.MATS.has(mat.resource_name) or (String(RangeDress.MATS[mat.resource_name][0]) != "" and mat.normal_texture == null):
				bare.append("%s/%d" % [n, i])
	check("wyposażenie: każda część jest w pliku (%d tys. trójkątów, brak: %s)" % [tris / 1000, ", ".join(missing) if missing else "—"], missing.is_empty() and tris < 120000)
	check("wyposażenie: każda powierzchnia ma materiał z fakturą (bez: %s)" % [", ".join(bare) if bare else "—"], bare.is_empty())
	if not missing.is_empty():
		return
	var b := _slot_box("bench", "timber")
	check("ława: blat %.3f m, przód z %.3f" % [b.end.y, b.position.z], absf(b.end.y - RangeSim.BENCH_H) < 0.02 and absf(b.position.z - RangeSim.BENCH_Z) < 0.06 and absf(b.size.x - RangeSim.LANE_W) < 0.05)
	var d := _slot_box("divider", "green").merge(_slot_box("divider", "rubber"))
	var wool := _slot_box("divider", "woodwool")                 # bez stopek na podłodze
	check("przegroda: z %.2f…%.2f, wierzch %.2f m" % [d.position.z, d.end.z, d.end.y], absf(d.position.z - RangeSim.DIVIDER_Z.x) < 0.06 and absf(d.end.z - RangeSim.DIVIDER_Z.y) < 0.06 and absf(d.end.y - RangeSim.DIVIDER_Y.y) < 0.03 and wool.size.x < 0.06)
	var pl := RangeDress.mesh("plate").get_aabb()
	var hinge := RangeSim.PLATE_Y - RangeSim.PLATE_R - 0.03      # `_build_plates` i `_build_mover`: zawias pod blachą
	check("blacha: szerokość %.3f m, wierzch %.3f m nad podłogą" % [pl.size.x, hinge + pl.end.y], absf(pl.size.x - 2.0 * RangeSim.PLATE_R) < 0.012 and absf(hinge + pl.end.y - RangeSim.PLATE_Y - RangeSim.PLATE_R) < 0.012)
	var f := RangeDress.mesh("target_frame").get_aabb()
	check("stelaż obejmuje arkusz (%.2f m, wierzch %.2f m), lico za papierem" % [f.size.x, f.end.y], f.size.x > RangeSim.PAPER_SIZE.x and f.end.y > RangeSim.PAPER.y + RangeSim.PAPER_SIZE.y * 0.5)
	var l := RangeDress.mesh("locker").get_aabb()
	check("szafa: %.2f × %.2f × %.2f m razem z szyldem" % [l.size.x, l.size.y, l.size.z], absf(l.size.x - RangeLocker.SIZE.x) < 0.08 and l.size.y >= RangeLocker.SIZE.y and l.size.y < RangeLocker.SIZE.y + 0.25 and absf(l.size.z - RangeLocker.SIZE.z) < 0.08)
	var t := RangeDress.mesh("trap").get_aabb()
	var len := (RangeView.TRAP_TOP - RangeView.TRAP_FOOT).length()
	check("kulochwyt: blacha %.2f × %.2f m od ściany do ściany" % [t.size.x, t.size.y], absf(t.size.y - len) < 0.1 and t.size.x > RangeSim.LANE_W - 0.1 and t.size.x < RangeSim.LANE_W + 0.05)

## Obrys powierzchni z materiału `slot` w części `name`.
func _slot_box(name: String, slot: String) -> AABB:
	var m := RangeDress.mesh(name)
	for i in m.get_surface_count():
		if m.surface_get_material(i).resource_name == slot:
			var pts: PackedVector3Array = m.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			var box := AABB(pts[0], Vector3.ZERO)
			for q in pts:
				box = box.expand(q)
			return box
	return AABB()

## Cały obraz tunelu bez okna: scena się buduje, napisy tablic mieszczą się w polach w obu językach (także z rekordem), ślady trafień są
## dekalami poza warstwą broni i nie przybywa ich bez końca.
func _t_scene(fp: Node) -> void:
	var view := RangeView.new()
	view.name = "RangeViewTest"
	view.setup(fp)
	main.add_child(view)
	if view._world == null:                                      # z prawdziwym widokiem kryjówki (`--view3dheadless`) tunel powstałby dopiero pod czernią
		view._phase = RangeView.Phase.TUNNEL
		view._enter_tunnel()
	await get_tree().process_frame
	var tg: RangeTargets = view._targets
	var loc := TranslationServer.get_locale()
	var out := PackedStringArray()
	for lang: String in ["en", "pl"]:
		TranslationServer.set_locale(lang)
		view._msg = tr("PERSONAL BEST") + "  12.34 s  ·  " + tr("PERSONAL BEST")
		view._msg_t = 5.0
		view._update_board()
		tg.tick(0.0)
		for q: Array in [[view._board, RangeView.BOARD_SIZE], [tg._cmp_lbl, RangeTargets.CMP_SIZE], [tg._paper_lbl, RangeTargets.PAPER_SIGN], [tg._mover_lbl, RangeTargets.MOVER_SIGN]]:
			var l := q[0] as Label3D
			var f := l.font if l.font != null else ThemeDB.fallback_font
			var px := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size)
			px.y += l.line_spacing * float(l.text.count("\n"))
			var m := px * l.pixel_size
			var room: Vector2 = q[1]
			if l.text == "" or m.x > room.x + 0.005 or m.y > room.y + 0.005:
				out.append("%s „%s” %.2f × %.2f m z %.2f × %.2f" % [lang, l.text.get_slice("\n", 0), m.x, m.y, room.x, room.y])
	TranslationServer.set_locale(loc)
	check("napisy tablic mieszczą się w polach, EN i PL (%s)" % [", ".join(out) if out else "wszystkie"], out.is_empty())
	for i in RangeView.HOLES_MAX + 20:
		view._hole(Vector3(0.0, 0.0, -10.0 - 0.01 * float(i)), Vector3.UP, "concrete", Vector3(0.0, -0.1, -1.0))
		view._plate_mark(0, fp.sim.plates[0]["pos"])
	await get_tree().process_frame
	var marks := view.find_children("*Mark*", "Decal", true, false)
	var wrong := 0
	for m in marks:
		var dc := m as Decal
		if dc.texture_albedo == null or dc.texture_normal == null or dc.upper_fade > 0.1 or dc.cull_mask != 1:
			wrong += 1
	var most := RangeDress.MARKS_OLD + RangeView.HOLES_MAX + RangeView.PLATE_MARKS + RangeView.PLATE_OLD * 4
	check("ślady trafień: %d dekali z teksturami, poza warstwą broni (złych %d, najwyżej %d)" % [marks.size(), wrong, most], marks.size() >= RangeDress.MARKS_OLD and marks.size() <= most and wrong == 0)
	var was: Array = [fp.locker_w, fp.locker_choice]
	var lk: RangeLocker = view._locker
	fp.locker_w = Weapons.HKM9
	fp.locker_choice = {"muzzle": "hkm_nozzle"}
	var until := Time.get_ticks_msec() + 20000                    # model tnie się w tle, więc czekamy na czas, a nie na klatki
	while Time.get_ticks_msec() < until:
		lk._tray_t = 1.0                                          # przy zamkniętej karcie półka sama się chowa
		lk._tick_tray()
		if lk._tray_gun != null:
			break
		await get_tree().process_frame
	var rack := (lk._guns[Weapons.HKM9] as Node3D).find_children("*", "MeshInstance3D", true, false).size()
	var bad := -1
	for n in lk._tray_gun.get_children() if lk._tray_gun != null else []:
		if String(n.get_meta("part", "")) == "hkm_nozzle":
			bad = 0
			var f: PackedVector3Array = (n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_faces()     # pierwsza: siatka części, dalej dobudowana szyjka
			for i in range(0, f.size(), 3):
				bad += int(PartsPose.front_cut((f[i] + f[i + 1] + f[i + 2]) / 3.0, "hkm_nozzle") < 0)
	check("szafa: HKM-9 na stojaku i na półce taki jak w dłoniach (%d siatek, obcej komory na długiej dyszy %d trójkątów)" % [rack, bad], rack > 10 and bad == 0)
	fp.locker_w = was[0]
	fp.locker_choice = was[1]
	view.fp = null
	view.queue_free()
	await get_tree().process_frame

## Wejście z kryjówki, klatka po klatce: tunel powstaje dopiero po klatce z pełną czernią, długie klatki budowy zostają pod nią i nie skracają
## wyłaniania się, a wyjście w trakcie najazdu cofa samo ściemnienie. Bez `--view3dheadless` kryjówkę zastępuje pusty węzeł o tej samej nazwie.
func _t_enter(fp: Node) -> void:
	var hub: CanvasItem = main.get_node_or_null("View3D")
	var fake := hub == null
	if fake:
		hub = Hub.new()
		hub.name = "View3D"
		main.add_child(hub)
	var step := 1.0 / 60.0
	var enter := func() -> Node:
		var v := RangeView.new()
		v.setup(fp)
		main.add_child(v)
		v.set_process(false)                                      # klatki podaje test
		return v
	var view: Node = enter.call()
	var early := 0
	var frames := 0
	while view._phase == RangeView.Phase.IN and frames < 100:
		view._process(step)
		frames += 1
		early += int(view._world != null or not hub.visible)
	var dark: bool = is_equal_approx(view._black.color.a, 1.0) and view._world == null
	view._process(step)
	var built: bool = view._world != null and not hub.visible and view._gun != null and view._phase == RangeView.Phase.DARK
	view._process(0.3)
	view._process(0.12)
	var held: bool = view._phase == RangeView.Phase.DARK and is_equal_approx(view._black.color.a, 1.0)
	view._process(step)
	view._process(0.3)
	var shown: float = 1.0 - view._black.color.a
	check("wejście: najazd %d klatek bez tunelu (za wcześnie %d), potem czerń (%s), tunel z bronią pod nią (%s), dwie długie klatki dalej pod nią (%s), następna odsłania %d%%" % [frames, early, dark, built, held, roundi(shown * 100.0)],
		early == 0 and frames >= 30 and dark and built and held and shown > 0.0 and shown < 0.3)
	for i in 30:
		view._process(step)
	view.release()
	for i in 100:
		if view.is_queued_for_deletion():
			break
		view._process(step)
	var drawn := func(mode: int) -> bool: return hub._vp_bg.render_target_update_mode == mode and hub._vp_fg.render_target_update_mode == mode
	check("wyjście: kryjówka wraca, węzeł tunelu znika", hub.visible and drawn.call(SubViewport.UPDATE_ALWAYS) and view.is_queued_for_deletion())
	view = enter.call()
	while view._phase != RangeView.Phase.TUNNEL:
		view._process(step)
	hub._blind = true                                             # misja na mapę, której ta karta jeszcze nie rysowała
	view.release()
	while not view.is_queued_for_deletion():
		view._process(step)
	check("wyjście pod planszą pierwszego wczytania: świat dalej nierysowany, aż stanie cały", hub.visible and drawn.call(SubViewport.UPDATE_DISABLED))
	hub._blind = false
	view = enter.call()
	view.on_shot(fp.player.weapons.cur(), [])                    # spust w trakcie najazdu: nie ma jeszcze czego rysować
	view.before_shot()
	while view._black.color.a < 0.5:
		view._process(step)
	var was: float = view._black.color.a
	view.release()
	var jump := 0.0
	for i in 100:
		if view.is_queued_for_deletion():
			break
		view._process(step)
		jump = maxf(jump, absf(view._black.color.a - was))
		was = view._black.color.a
	check("wyjście w trakcie najazdu: samo ściemnienie się cofa (skok do %.2f), kryjówka cały czas widoczna, tunelu nie było" % jump, jump < 0.08 and was < 0.08 and hub.visible and view._world == null
		and view.is_queued_for_deletion())
	view = enter.call()
	while view._phase != RangeView.Phase.TUNNEL:
		view._process(step)
	view.release()
	for i in 5:
		view._process(step)
	var again: Node = enter.call()                               # [E] drugi raz, gdy pierwszy tunel jeszcze gaśnie
	for i in 100:
		if not view.is_queued_for_deletion():
			view._process(step)
		again._process(step)
	check("wyjście i od razu wejście: drugi tunel widoczny, kryjówka pod nim schowana", view.is_queued_for_deletion() and again._phase == RangeView.Phase.TUNNEL
		and is_zero_approx(again._black.color.a) and not hub.visible)
	again.queue_free()
	if fake:
		hub.free()                                               # od razu: HUD co klatkę pyta węzeł „View3D” o planszę
	await get_tree().process_frame

## Przyrządy celownicze: przy pełnym celowaniu szczerbinka i muszka modelu (gun_<klucz>.json z gun_proc.py) leżą na osi kamery (x = y = 0,
## przed okiem, muszka dalej) — linia przyrządów to linia strzału ze środka ekranu.
func _t_sights() -> void:
	var bad := PackedStringArray()
	var n := 0
	for key in ["m83", "spread12", "p64", "sokol6", "gniew4", "srut8", "ciegno6", "lr7"]:
		var inf: Dictionary = Char3D.gun_info(key)
		if not inf.has("sight_rear") or not inf.has("sight_front"):
			bad.append("%s: brak punktów" % key)
			continue
		var ap: Array = RangeView.ads_pose(inf, 0.0, RangeView.ADS_GRIP_Z)
		var rot := Basis(Vector3.RIGHT, -float(ap[1]))
		var o: Vector3 = ap[0]
		var pr := rot * (o + RangeView.GUN_BASIS * (inf["sight_rear"] as Vector3))
		var pf := rot * (o + RangeView.GUN_BASIS * (inf["sight_front"] as Vector3))
		var off := maxf(Vector2(pr.x, pr.y).length(), Vector2(pf.x, pf.y).length())
		if off > 0.0005 or not (pf.z < pr.z and pr.z < 0.0):
			bad.append("%s: odchyłka %.1f mm, z %.3f / %.3f" % [key, off * 1000.0, pr.z, pf.z])
		n += 1
	check("przyrządy z modelu w osi kamery przy celowaniu (%d broni)%s" % [n, (": " + ", ".join(bad)) if not bad.is_empty() else ""], bad.is_empty() and n == 8)
	var opt := [String(Char3D.gun_info("gniew4").get("sight_optic", "")), String(Char3D.gun_info("sokol6").get("sight_optic", "")),
		String(Char3D.gun_info("lr7").get("sight_optic", "")), String(Char3D.gun_info("m83").get("sight_optic", ""))]
	check("optyka na linii przyrządów: WRATH-4 %s, FALCON-6 %s (noktowizor zasłania szczerbinkę), LR-7 %s (luneta z Meshy), M-83 bez (%s)" % opt,
		opt == ["dot", "nv", "dot", ""])
	var hk: Dictionary = Char3D.gun_info("hkm9")
	check("broń bez przyrządów (HKM-9): linia nad modelem, bez pochylenia", not hk.has("sight_rear") and float(RangeView.ads_pose(hk, 0.1, RangeView.ADS_GRIP_Z)[1]) == 0.0)

## Rekordy osobiste w profilu (bez zapisu do pliku w headless): mniej = lepiej, gorszy wynik nie nadpisuje, ćwiczenia i bronie osobno.
func _t_records() -> void:
	var a := Profile.range_record("plates", "test_gun", 5.0)
	var b := Profile.range_record("plates", "test_gun", 6.0)
	var c := Profile.range_record("plates", "test_gun", 4.5)
	var r := Profile.range_record("reload", "test_gun", 9.0)
	check("rekord osobisty: pierwszy %s, gorszy %s, lepszy %s → %.1f s; przeładowanie osobno %.1f s" % [a, b, c, Profile.range_best_of("plates", "test_gun"), Profile.range_best_of("reload", "test_gun")],
		a and not b and c and Profile.range_best_of("plates", "test_gun") == 4.5 and r and Profile.range_best_of("reload", "test_gun") == 9.0
		and Profile.range_best_of("plates", "other_gun") < 0.0)
	var path := "user://range_test_profile.cfg"
	Profile.save_to(path)
	Profile.range_best.clear()
	Profile.load_from(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	check("rekordy osobiste zapisane w profilu i wczytane (%.1f s)" % Profile.range_best_of("plates", "test_gun"), Profile.range_best_of("plates", "test_gun") == 4.5)
	Profile.range_best.erase("plates:test_gun")
	Profile.range_best.erase("reload:test_gun")

## Sim z ustawionym zegarem przewijany krokami fizyki (pociski w locie rozstrzyga `tick`).
func _run_sim(sim: RangeSim, secs: float) -> void:
	var t := 0.0
	while t < secs:
		sim.tick(1.0 / 60.0)
		t += 1.0 / 60.0

## Bazę kierunku z oka na punkt (−z bazy = kierunek strzału).
func _aim_basis(eye: Vector3, to: Vector3) -> Basis:
	var dir := (to - eye).normalized()
	return Basis.looking_at(dir, Vector3.UP)

## Etap 3: bronie specjalne w samej symulacji tunelu (bez gracza).
func _t_special_sim() -> void:
	var eye := Vector3(0.0, RangeSim.EYE_STAND, 0.0)
	# WRATH-4: granat leci (blacha stoi zaraz po strzale), uzbrojony wybucha przy blasze 13 m; z bliska (ława, < 6,5 m) — niewypał
	var sim := RangeSim.new()
	var g4 := Weapons.def(Weapons.GNIEW4)
	var landed: Array = []
	sim.landed.connect(func(_p: Vector3, _n: Vector3, kind: String, _k: String, exploded: bool, _r: float) -> void: landed.append([kind, exploded]))
	var flights: Array = []
	sim.flight.connect(func(pts: PackedVector3Array, secs: float, _k: String) -> void: flights.append([pts.size(), secs]))
	sim.shoot(eye, _aim_basis(eye, sim.plates[2]["pos"]), g4, 1, 0.0)
	var up_now: bool = not sim.plates[2]["down"]
	_run_sim(sim, 0.6)
	check("WRATH-4: lot %.2f s (%d pkt toru), blacha 13 m stoi do uderzenia, potem wybuch i leży" % [float(flights[0][1]) if not flights.is_empty() else -1.0, int(flights[0][0]) if not flights.is_empty() else 0],
		up_now and not flights.is_empty() and float(flights[0][1]) > 0.08 and sim.plates[2]["down"] and landed.size() == 1 and bool(landed[0][1]))
	var drop_y: float = (sim.trace(eye, Vector3(0, 0, -1)).get("pos", Vector3.ZERO) as Vector3).y
	landed.clear()
	sim.shoot(eye, _aim_basis(eye, Vector3(0.0, RangeSim.BENCH_H, -2.0)), g4, 2, 0.0)
	_run_sim(sim, 0.4)
	check("WRATH-4: trafienie przed uzbrojeniem (2 m) — niewypał %s" % str(landed), landed.size() == 1 and not bool(landed[0][1]))
	# łuk: granat w poziomie opada (prawdziwe g), kula nie
	var ends: Array = []                                         # tablica, bo lambda nie zmienia zmiennych z zewnątrz
	var sim2 := RangeSim.new()
	sim2.flight.connect(func(pts: PackedVector3Array, _s: float, _k: String) -> void: ends.append(pts[pts.size() - 1]))
	sim2.shoot(eye, Basis.looking_at(Vector3(0, 0, -1), Vector3.UP), g4, 3, -g4.jitter_deg)
	var end_y: float = (ends[0] as Vector3).y if not ends.is_empty() else eye.y
	check("WRATH-4: tor łukowy — strzał w poziomie kończy się %.2f m niżej (kula: %.2f m)" % [eye.y - end_y, eye.y - drop_y], eye.y - end_y > 0.15 and is_equal_approx(drop_y, eye.y))
	# FALCON-6: rakieta celowana obok blachy 7 m skręca na nią (naprowadzanie), bez naprowadzania by chybiła
	var sim3 := RangeSim.new()
	var f6 := Weapons.def(Weapons.SOKOL6)
	var off: Vector3 = (sim3.plates[0]["pos"] as Vector3) + Vector3(0.9, 0.0, 0.0)
	var straight := sim3.trace(eye, (off - eye).normalized())
	sim3.shoot(eye, _aim_basis(eye, off), f6, 0, -f6.jitter_deg)                     # bez rozrzutu: sam tor naprowadzania
	_run_sim(sim3, 1.0)
	check("FALCON-6: celowana 0,9 m obok blachy 7 m (prosto: %s) — skręca i ją przewraca" % straight.get("kind", "?"),
		straight.get("kind", "") != "plate" and sim3.plates[0]["down"])
	# SPECTER-1: szyna na linii dwóch blach przewraca obie jednym strzałem
	var sim4 := RangeSim.new()
	var a: Vector3 = sim4.plates[0]["pos"]
	var b: Vector3 = sim4.plates[2]["pos"]
	var dir := (b - a).normalized()
	var hits := sim4.shoot(a - dir * 2.0, Basis.looking_at(dir, Vector3.UP), Weapons.def(Weapons.WIDMO1), 0, -Weapons.def(Weapons.WIDMO1).jitter_deg)
	check("SPECTER-1: przebija — dwie blachy na linii leżą (%d trafień)" % hits.size(), sim4.plates[0]["down"] and sim4.plates[2]["down"] and hits.size() >= 3)
	# LR-7: promień grzeje blachę 7 m, aż padnie (kilka kroków); blachy 20 m nie sięga (zasięg ok. 14 m)
	var sim5 := RangeSim.new()
	var lr := Weapons.def(Weapons.LR7)
	var n := 0
	while not sim5.plates[0]["down"] and n < 20:
		sim5.shoot(eye, _aim_basis(eye, sim5.plates[0]["pos"]), lr, n, 0.0)
		sim5.tick(lr.cooldown)
		n += 1
	check("LR-7: blacha 7 m pada po %d krokach promienia (nie od pierwszego)" % n, sim5.plates[0]["down"] and n >= 3 and n <= 8)
	for i in 20:
		sim5.shoot(eye, _aim_basis(eye, sim5.plates[4]["pos"]), lr, i, 0.0)
		sim5.tick(lr.cooldown)
	var reach := sim5.beam_to.distance_to(eye)
	check("LR-7: blacha 20 m poza zasięgiem — stoi, promień kończy się po %.1f m" % reach, not sim5.plates[4]["down"] and reach < 15.0 and reach > 13.0)
	# HKM-9: płomień nie sięga najbliższej blachy (7 m), zostawia ogień na podłodze
	var sim6 := RangeSim.new()
	var hk := Weapons.def(Weapons.HKM9)
	for i in 20:
		sim6.shoot(eye, _aim_basis(eye, sim6.plates[0]["pos"]), hk, i, 0.0)
		sim6.tick(hk.cooldown)
	check("HKM-9: zasięg %.1f m — blacha 7 m stoi, ogień na podłodze (%d)" % [sim6.flame_reach, sim6.fires.size()],
		not sim6.plates[0]["down"] and sim6.flame_reach < 6.0 and sim6.fires.size() >= 2)

## Etap 3, ciąg dalszy: łuk bełtu SINEW-6, papier (seria i grupa), ruchomy cel (czas lotu kuli).
func _t_extras_sim() -> void:
	var eye := Vector3(0.0, RangeSim.EYE_STAND, 0.0)
	var c6 := Weapons.def(Weapons.CIEGNO6)
	var v := float(c6.speed) / RangeSim.PX_PER_M
	var g := float(c6.gravity) / RangeSim.PX_PER_M
	# bełt w środek blachy 13 m przelatuje pod nią (opad), z poprawką na opad ją przewraca
	var sim := RangeSim.new()
	var secs: Array = []
	sim.flight.connect(func(_pts: PackedVector3Array, s: float, _k: String) -> void: secs.append(s))
	var tgt: Vector3 = sim.plates[2]["pos"]
	sim.shoot(eye, _aim_basis(eye, tgt), c6, 0, -c6.jitter_deg)
	_run_sim(sim, 1.0)
	var low_miss: bool = not sim.plates[2]["down"]
	var dist := eye.distance_to(tgt)
	var hold := 0.5 * g * pow(dist / v, 2.0)
	sim.shoot(eye, _aim_basis(eye, tgt + Vector3(0.0, hold, 0.0)), c6, 1, -c6.jitter_deg)
	_run_sim(sim, 1.0)
	check("SINEW-6: bełt %.0f m/s leci %.2f s, w środek blachy 13 m — pod nią, z poprawką %.2f m — trafia" % [v, float(secs[0]) if not secs.is_empty() else -1.0, hold],
		low_miss and sim.plates[2]["down"] and not secs.is_empty() and float(secs[0]) > 0.3)
	# papier 25 m: seria M-83 zostawia przestrzeliny, grupa w cm i MOA; po przerwie PAPER_GAP następny strzał zaczyna nową serię
	var sp := RangeSim.new()
	var m83 := Weapons.def(Weapons.M83)
	for i in 5:
		sp.shoot(eye, _aim_basis(eye, RangeSim.PAPER), m83, 100 + i, -0.4)        # rozrzut 0,4° — przy 0,8° (ok. 35 cm na 25 m) kule wychodzą poza arkusz
		sp.tick(0.2)
	var grp := sp.paper_group()
	var max_moa := (m83.jitter_deg - 0.4) * 2.0 * 60.0 * 1.05
	check("papier: %d / 5 przestrzelin, grupa %.1f cm (%.1f MOA ≤ %.0f), pion %.1f cm" % [int(grp["n"]), float(grp["spread"]) * 100.0, float(grp["moa"]), max_moa, float(grp["vertical"]) * 100.0],
		int(grp["n"]) >= 3 and float(grp["spread"]) > 0.0 and float(grp["moa"]) <= max_moa)
	_run_sim(sp, RangeSim.PAPER_GAP + 0.2)
	sp.shoot(eye, _aim_basis(eye, RangeSim.PAPER), m83, 200, 0.0)
	check("papier: po %.0f s przerwy nowa seria (%d przestrzelina)" % [RangeSim.PAPER_GAP, sp.paper_holes.size()], sp.paper_holes.size() == 1)
	# wózek 22 m: szybka kula w blachę wózka trafia; bełt bez wyprzedzenia (lot ok. 0,7 s) mija — próba liczy się w obu
	var sm := RangeSim.new()
	var mp := Vector3(RangeSim.mover_x(sm.clock), RangeSim.MOVER_Y, RangeSim.MOVER_Z)
	sm.shoot(eye, _aim_basis(eye, mp), m83, 0, -m83.jitter_deg)
	var fast_hit: bool = sm.mover_down and sm.mover_hits == 1
	_run_sim(sm, RangeSim.MOVER_RESET + 0.1)
	var up_again: bool = not sm.mover_down
	mp = Vector3(RangeSim.mover_x(sm.clock), RangeSim.MOVER_Y, RangeSim.MOVER_Z)
	var bd := eye.distance_to(mp)
	sm.shoot(eye, _aim_basis(eye, mp + Vector3(0.0, 0.5 * g * pow(bd / v, 2.0), 0.0)), c6, 0, -c6.jitter_deg)
	_run_sim(sm, 1.2)
	check("wózek: kula M-83 trafia (%s), blacha wstaje po %.1f s (%s), bełt bez wyprzedzenia mija — trafienia %d / próby %d" % [str(fast_hit), RangeSim.MOVER_RESET, str(up_again), sm.mover_hits, sm.mover_tries],
		fast_hit and up_again and sm.mover_hits == 1 and sm.mover_tries == 2)
	var lead := RangeSim.MOVER_SPEED * bd / v
	info("wyprzedzenie bełtu na wózek %.0f m: %.2f m (lot %.2f s)" % [-RangeSim.MOVER_Z, lead, bd / v])

## Pola gracza z replikacji, które czyta range_others.gd.
class Ally extends Node:
	var range_pose := Vector4(0.0, 0.0, 0.0, 1.0)
	var range_shots := 0
	var weapon := 0
	var w_state := 0
	var notches := 0
	var kit := Vector3i(-1, -1, -1)
	var fits := PackedInt32Array()

## Kolega oparty o ławę: magazynek jego broni, także z części, leży najwyżej na blacie, a postać dalej wyraźnie się opiera.
func _t_ally_brace() -> void:
	var others: Node3D = preload("res://scripts/range3d/range_others.gd").new()
	main.add_child(others)
	others.view = others
	var ally := Ally.new()
	ally.fits.resize(Weapons.COUNT)
	var o: Dictionary = others._make(ally)
	var runs := 0
	var deepest := INF
	var stands: Array[String] = []
	for key in ["m83", "spread12", "sokol6", "hkm9", "lr7", "widmo1"]:
		var w := range(Weapons.COUNT).filter(func(i: int) -> bool: return Weapons.def(i).key == key)[0] as int
		var sets: Array = [[]] + Parts.of(key).map(func(p: Dictionary) -> String: return String(p["id"])).filter(
			func(id: String) -> bool: return GunModel.part_info(id).get("hides", []).any(func(h: String) -> bool: return h in ["mag", "tank"])).map(func(id: String) -> Array: return [id])
		for ids in sets:
			ally.weapon = w
			ally.fits[w] = Parts.encode_ids(key, ids)
			for pitch: float in [-0.15, 0.0, 0.15]:
				ally.range_pose = Vector4(0.0, 0.0, pitch, 1.0)
				for i in 40:
					others._drive(ally, o, 1.0 / 60.0)
				runs += 1
				var low := INF
				for mi: MeshInstance3D in o["c3"]._gun.find_children("*", "MeshInstance3D", true, false):
					for v in mi.mesh.get_faces() if mi.is_visible_in_tree() and mi.layers != 2 else PackedVector3Array():
						var at := mi.global_transform * v
						if at.z < 0.0 and at.z > RangeSim.BENCH_Z:
							low = minf(low, at.y)
				deepest = minf(deepest, low - RangeSim.BENCH_H)
				if float(o["low"]) < 0.1:
					stands.append("%s %s %.2f: %.2f m" % [key, ids, pitch, o["low"]])
	others._release(o)
	others.queue_free()
	ally.free()
	check("kolega oparty o ławę: magazynek najniżej %.1f mm od blatu w %d układach, na stojąco zostaje %s" % [deepest * 1000.0, runs, stands], deepest > -0.004 and stands.is_empty() and runs >= 24)
	await _frames(2)

## Strzelnica w co-op: lokalny gracz publikuje stanowisko, kierunek patrzenia, przyklęk i licznik strzałów (replikowane) — z tego inni
## gracze rysują jego postać na sąsiednim stanowisku (range_others.gd).
func _t_coop_pose() -> void:
	var wc = player.weapons
	var fp: Node = _enter()
	await _frames(2)
	fp.yaw = 0.3
	fp.pitch = -0.1
	await _frames(3)
	var pose: Vector4 = player.range_pose
	var s0: int = player.range_shots
	wc.mags[wc.cur().id] = 30
	wc.jams.clear()
	wc.cd = 0.0
	wc.sim_fire = true
	wc.sim_press = true
	await _frames(2)
	wc.sim_fire = false
	await _frames(2)
	check("co-op: poza na strzelnicy (stanowisko %d, odchylenie %.2f, pochylenie %.2f), licznik strzałów %d → %d" % [int(pose.x), pose.y, pose.z, s0, player.range_shots],
		int(pose.x) == int(fp.station) and is_equal_approx(pose.y, 0.3) and absf(pose.z - (-0.1 + fp.climb_rad())) < 0.05 and player.range_shots > s0)
	fp.leave()
	await _frames(2)

## Etap 3 przez kontroler broni: płomień HKM-9 idzie krokami do tunelu, a serwer nie liczy go w kryjówce (bez ognia przy drzwiach).
func _t_special_hook() -> void:
	var wc = player.weapons
	var keep: int = wc.loadout[0]
	wc.loadout[0] = Weapons.HKM9
	wc.mags[Weapons.HKM9] = 80                                   # przed dobyciem: z pustym zbiornikiem dobycie zaczyna przeładowanie (2,6 s)
	wc.select_slot(1)
	await _frames(2)
	wc.select_slot(0)
	await get_tree().create_timer(0.8).timeout                  # dobycie
	var fp: Node = _enter()
	await _frames(2)
	var fires0 := get_tree().get_nodes_in_group("fire_patches").size()
	wc.sim_fire = true
	await get_tree().create_timer(1.2).timeout
	wc.sim_fire = false
	await _frames(3)
	var fires1 := get_tree().get_nodes_in_group("fire_patches").size()
	check("HKM-9 na strzelnicy (%s): płomień w tunelu (zasięg %.1f m, ogień %d), w kryjówce bez ognia (%d → %d)" % [String(wc.cur().key), fp.sim.flame_reach, fp.sim.fires.size(), fires0, fires1],
		fp.sim.flame_at > 0.0 and fp.sim.fires.size() >= 1 and fires1 == fires0)
	fp.leave()
	await _frames(2)
	wc.loadout[0] = keep
	wc.select_slot(1)
	await _frames(2)
	wc.select_slot(0)
	await get_tree().create_timer(0.8).timeout

## Wejście przez drzwi (jak [E]), bez podchodzenia.
func _enter() -> Node:
	return door.enter(player)

## [E] przy drzwiach: wejście, parkowanie postaci, to samo naciśnięcie nie wychodzi od razu; [E] w tunelu wychodzi.
func _t_door() -> void:
	player.global_position = door.global_position + Vector2(0.0, -8.0)
	player.velocity = Vector2.ZERO
	await _frames(30)                                            # opada na podłogę przy drzwiach
	check("przy drzwiach: podpowiedź [E] (local_in_range)", bool(door.local_in_range))
	var pos0 := player.global_position
	Input.action_press("interact")
	await _frames(1)
	Input.action_release("interact")
	await _frames(3)
	var fp: Node = player.fp
	check("[E] przy drzwiach: strzelnica (fp.door, in_range)", fp != null and fp.door == door and player.in_range)
	check("drzwi nie podpowiadają [E], gdy gracz jest w tunelu", not bool(door.local_in_range))
	await _frames(20)
	check("postać zaparkowana przy drzwiach (przesunięcie %.1f px)" % player.global_position.distance_to(pos0), player.global_position.distance_to(pos0) < 4.0 and fp != null and is_instance_valid(fp))
	if fp != null and is_instance_valid(fp):
		fp.leave()
	await _frames(2)
	check("wyjście: in_range zgaszone", not player.in_range and player.fp == null)

## Ustawienia widoku z oczu (czułość, oś Y, kąt widzenia), akcje w kontekście „range” i dźwięki blach w manifeście.
func _t_options() -> void:
	var sens0: int = Settings.fp_sens_idx
	var inv0: bool = Settings.fp_invert_y
	var fp: Node = _enter()
	await _frames(2)
	fp.yaw = 0.0
	fp.pitch = 0.0
	Settings.fp_sens_idx = Settings.FP_SENS_DEFAULT
	Settings.fp_invert_y = false
	fp.mouse_look(Vector2(0.0, -20.0))
	var up1: float = fp.pitch
	fp.pitch = 0.0
	Settings.fp_sens_idx = Settings.FP_SENS_LIST.find(2.0)
	fp.mouse_look(Vector2(0.0, -20.0))
	var up2: float = fp.pitch
	fp.pitch = 0.0
	Settings.fp_invert_y = true
	fp.mouse_look(Vector2(0.0, -20.0))
	var up3: float = fp.pitch
	check("czułość ×2 podwaja obrót (%.4f → %.4f rad), mysz w górę patrzy w górę" % [up1, up2], up1 > 0.0 and is_equal_approx(up2, up1 * 2.0))
	check("odwrócona oś Y: mysz w górę patrzy w dół (%.4f)" % up3, up3 < 0.0)
	Settings.fp_sens_idx = sens0
	Settings.fp_invert_y = inv0
	check("kąt widzenia z ustawień: domyślnie %d°" % int(Settings.FP_FOV_LIST[Settings.FP_FOV_DEFAULT]), int(Settings.FP_FOV_LIST[Settings.FP_FOV_DEFAULT]) == 74)
	fp.leave()
	await _frames(2)
	var rows: Array = Actions.range_sheet()
	var keyed := rows.filter(func(r: Array) -> bool: return String(r[0]) != "" and String(r[0]) != "—")
	check("ściąga strzelnicy: %d wierszy, każdy z klawiszem" % rows.size(), rows.size() == Actions.RANGE_SHEET.size() and keyed.size() == rows.size())
	check("przyrządy do przypisania (CONTROLS) i na padzie", Actions.rebindable().has("aim_sights") and Actions.pad_rebindable("aim_sights"))
	check("pasek sterowania strzelnicy: %s" % Actions.range_hud_line().substr(0, 40), Actions.range_hud_line().contains(Actions.key("aim_sights")))
	check("dźwięki blach w manifeście (plate_ring ×4, plate_fall ×2)", Audio.variant("plate_ring", 4) >= 0 and Audio.variant("plate_fall", 2) >= 0)

## Serwer: tablica drużyny przyjmuje tylko wiarygodne wyniki gracza ze strzelnicy, jeden wiersz na gracza i broń.
func _t_server() -> void:
	var d := Weapons.def(Weapons.M83)
	var t_min := 4.0 * d.cooldown
	check("plausible: M-83 5 blach w %.2f s tak, w 0,05 s nie" % t_min, RangeDoor.plausible(t_min, 5, Weapons.M83) and not RangeDoor.plausible(0.05, 5, Weapons.M83))
	check("plausible: mniej niż 5 strzałów z M-83 nie", not RangeDoor.plausible(5.0, 4, Weapons.M83))
	check("plausible: strzelba (śrut) 3 strzały wystarczą", RangeDoor.plausible(3.0, 3, Weapons.SPREAD12) and not RangeDoor.plausible(3.0, 2, Weapons.SPREAD12))
	var n0: int = (door.board as Array).size()
	var best0: float = door.best()
	var rej0: int = door.rejected
	door._accept(1, 0.9, 5, Weapons.M83)                         # gracz poza strzelnicą
	check("odrzucony: gracz nie stoi na strzelnicy", door.rejected == rej0 + 1 and (door.board as Array).size() == n0)
	var fp: Node = _enter()
	await _frames(3)
	door._accept(1, 0.05, 5, Weapons.M83)
	door._accept(1, 2.0, 5, Weapons.SPREAD12 if int(player.weapon) != Weapons.SPREAD12 else Weapons.M83)
	check("odrzucone: za szybki przebieg i inna broń niż w ręku (%d)" % (door.rejected - rej0), door.rejected == rej0 + 3 and door.best() == best0)
	door._accept(1, best0 + 5.0, 5, Weapons.M83)
	var mine := (door.board as Array).filter(func(e: Dictionary) -> bool: return String(e["who"]) == "P1" and int(e["w"]) == Weapons.M83)
	check("wolniejszy przebieg nie dubluje wiersza ani nie psuje rekordu (%d, %.2f s)" % [mine.size(), door.best()], mine.size() == 1 and door.best() == best0)
	check("tablica w Settings (bez zapisu do pliku w headless)", (Settings.range_board as Array).size() == (door.board as Array).size())
	fp.leave()
	await _frames(2)

## Ćwiczenie z przeładowaniem: 4 blachy (piąta leży), magazynek przycięty do 2 naboi przed startem, przebieg z przeładowaniem trafia na
## osobną część tablicy drużyny i do rekordu osobistego; rekord wizyty osobno dla każdego ćwiczenia; walidacja serwera liczy przeładowanie.
func _t_drill() -> void:
	var d := Weapons.def(Weapons.M83)
	var t_fast := 3.0 * d.cooldown                                # 4 strzały bez przeładowania
	var t_ok := 3.0 * d.cooldown + d.reload_time
	check("plausible: przeładowanie M-83 w %.2f s nie (bez przeładowania), w %.2f s tak; 5 blach w %.2f s nadal tak" % [t_fast, t_ok, 4.0 * d.cooldown],
		not RangeDoor.plausible(t_fast, 4, Weapons.M83, RangeSim.EX_RELOAD) and RangeDoor.plausible(t_ok, 4, Weapons.M83, RangeSim.EX_RELOAD)
		and RangeDoor.plausible(4.0 * d.cooldown, 5, Weapons.M83) and not RangeDoor.plausible(t_ok, 4, Weapons.M83, "bogus"))
	var s0 := RangeSim.new()
	s0.set_exercise(RangeSim.EX_RELOAD)
	var lying: Array = s0.plates.map(func(p: Dictionary) -> bool: return p["down"])
	check("ćwiczenie z przeładowaniem: %d blachy stoją, reszta leży %s" % [s0.targets(), str(lying)], s0.targets() == 4 and lying == [false, false, false, false, true])
	s0.best = 7.0
	s0.set_exercise(RangeSim.EX_PLATES)
	var b_pl := s0.best
	s0.set_exercise(RangeSim.EX_RELOAD)
	check("rekord wizyty osobno dla ćwiczeń (5 blach %.1f, przeładowanie %.1f)" % [b_pl, s0.best], b_pl < 0.0 and s0.best == 7.0 and s0.next_exercise() == RangeSim.EX_PLATES)
	var wc = player.weapons
	if int(wc.cur().id) != Weapons.M83:
		wc.loadout[0] = Weapons.M83
		wc.select_slot(0)
		await get_tree().create_timer(1.0).timeout
	wc.mags[Weapons.M83] = 30
	wc.jams.clear()
	var fp: Node = _enter()
	await _frames(2)
	Input.action_press("range_exercise")                          # klawisz zmiany ćwiczenia (actions.gd)
	await _frames(2)
	Input.action_release("range_exercise")
	await _frames(2)
	var cap := RangeSim.drill_load(d)
	check("[%s] zmienia ćwiczenie na przeładowanie, magazynek przycięty 30 → %d" % [Actions.key("range_exercise"), wc.mag_of(Weapons.M83)],
		fp.sim.exercise == RangeSim.EX_RELOAD and wc.mag_of(Weapons.M83) == cap)
	wc.try_reload()
	await get_tree().create_timer(d.full_reload_time() + 0.5).timeout
	check("przeładowanie przed startem nic nie daje (%d)" % wc.mag_of(Weapons.M83), wc.mag_of(Weapons.M83) == cap)
	var reloads := 0
	wc.range_fit[Weapons.M83] = Parts.encode_ids("m83", ["m83_rpkbar"])   # ciaśniejszy stożek, jak w _t_plates — test przebiegu, nie celności
	for i in RangeSim.DRILL_PLATES:
		var n := 0
		while not fp.sim.plates[i]["down"] and n < 20:
			if wc.mag_of(Weapons.M83) <= 0:
				if not wc.is_reloading():
					wc.try_reload()
					reloads += 1
				var w := 0
				while wc.is_reloading() and w < 300:
					await get_tree().physics_frame
					w += 1
			await _shoot_at(fp, i)
			wc.jams.clear()
			n += 1
	await _frames(2)
	var rows: Array = door.rows(RangeSim.EX_RELOAD)
	var top: Dictionary = rows[0] if not rows.is_empty() else {}
	check("przebieg z przeładowaniem (%d) w %.2f s: tablica przeładowania %s, 5 blach bez zmian, piąta blacha leży" % [reloads, fp.sim.last_time, str(top)],
		reloads >= 1 and fp.sim.runs == 1 and RangeDoor.ex_of(top) == RangeSim.EX_RELOAD and is_equal_approx(float(top.get("t", -1.0)), fp.sim.last_time)
		and door.best(RangeSim.EX_RELOAD) == fp.sim.last_time and door.rows(RangeSim.EX_PLATES).all(func(e: Dictionary) -> bool: return RangeDoor.ex_of(e) == RangeSim.EX_PLATES)
		and fp.sim.plates[4]["down"])
	check("rekord osobisty przeładowania M-83: %.2f s (nowy: %s)" % [Profile.range_best_of(RangeSim.EX_RELOAD, "m83"), fp.pb_new],
		fp.pb_new and Profile.range_best_of(RangeSim.EX_RELOAD, "m83") == fp.sim.last_time)
	# papier: piąta przestrzelina serii zamyka grupę — rekord osobisty w MOA
	fp.sim.paper_holes = [Vector2(0.0, 0.0), Vector2(0.02, 0.01), Vector2(-0.01, 0.02), Vector2(0.01, -0.02), Vector2(0.0, 0.03)]
	fp.sim._shot_w = Weapons.M83
	fp._on_paper_hole(Vector2.ZERO)
	var moa := float(fp.sim.paper_group()["moa"])
	check("rekord osobisty grupy 5 strzałów M-83: %.1f MOA" % Profile.range_best_of(RangeSim.EX_PAPER, "m83"),
		fp.paper_pb_new and is_equal_approx(Profile.range_best_of(RangeSim.EX_PAPER, "m83"), moa))
	fp.sim.paper_holes.clear()
	fp.sim._reset_in = -1.0
	fp.sim.set_exercise(RangeSim.EX_PLATES)
	fp.leave()
	await _frames(2)
	wc.mags[Weapons.M83] = 30

## Porównanie grup: seria z oparciem w REALISTIC przy ciepłej lufie, potem — bez przerwy PAPER_GAP — przełączenie na CLASSIC (nowa seria
## od razu, sim.paper_break) bez oparcia przy gorącej lufie; tablica PAPIER pokazuje obie grupy z warunkami i różnicę.
func _t_compare() -> void:
	var wc = player.weapons
	var real0: bool = Settings.realistic_handling
	var fp: Node = _enter()
	await _frames(3)
	var m83 := Weapons.def(Weapons.M83)
	var extra := -m83.jitter_deg + 0.2                              # stożek 0,2° — na 25 m wszystkie kule w arkuszu
	Settings.realistic_handling = true
	await _frames(2)
	fp.braced_pose = true
	fp.brace_t = 1.0
	wc._barrel[Weapons.M83] = 0.2
	for i in 3:
		fp.sim.shoot(fp.eye(), _aim_basis(fp.eye(), RangeSim.PAPER), m83, 300 + i, extra)
	Settings.realistic_handling = false
	await _frames(2)                                                # fp.tick: inna obsługa — następna przestrzelina zaczyna serię
	wc._barrel[Weapons.M83] = 0.6
	for i in 3:
		fp.sim.shoot(fp.eye(), _aim_basis(fp.eye(), RangeSim.PAPER), m83, 400 + i, extra)
	var pc: Dictionary = fp.paper_prev.get("c", {})
	var pg: Dictionary = fp.paper_prev.get("g", {})
	var cc: Dictionary = fp.paper_cond
	check("porównanie grup: poprzednia seria %d (REALISTIC %s, oparcie %d/%d, lufa %.0f%%), bieżąca %d (REALISTIC %s, oparcie %d, lufa %.0f%%)" % [
		int(pg.get("n", 0)), pc.get("real"), int(pc.get("braced", -1)), int(pc.get("n", -1)), float(pc.get("heat0", -1.0)) * 100.0,
		fp.sim.paper_holes.size(), cc.get("real"), int(cc.get("braced", -1)), float(cc.get("heat0", -1.0)) * 100.0],
		int(pg.get("n", 0)) == 3 and fp.sim.paper_holes.size() == 3 and bool(pc.get("real", false)) and int(pc.get("braced", 0)) == 3
		and is_equal_approx(float(pc.get("heat0", 0.0)), 0.2) and not bool(cc.get("real", true)) and int(cc.get("braced", -1)) == 0
		and is_equal_approx(float(cc.get("heat1", 0.0)), 0.6) and int(cc.get("w", -1)) == Weapons.M83)
	var lines := RangeTargets.compare_lines(fp.sim.paper_group(), fp.paper_cond, fp.paper_prev)
	var txt := "\n".join(lines)
	check("tablica PAPIER: %d wierszy, obie obsługi, lufa, oparcie i różnica" % lines.size(),
		lines.size() == 10 and txt.contains(TranslationServer.translate("REALISTIC")) and txt.contains(TranslationServer.translate("CLASSIC"))
		and txt.contains("60→60%") and txt.contains("20→20%") and txt.contains(TranslationServer.translate("braced"))
		and txt.contains(TranslationServer.translate("difference %+.1f MOA") % (float(fp.sim.paper_group()["moa"]) - float(pg.get("moa", 0.0)))))
	info(txt.replace("\n", "  |  "))
	await _t_scene(fp)
	await _t_enter(fp)
	Settings.realistic_handling = real0
	wc._barrel[Weapons.M83] = 0.0
	fp.sim.paper_holes.clear()
	fp.leave()
	await _frames(2)

## Szafa z bronią: [F] otwiera listę (broń nie strzela, [E] zamyka szafę zamiast wychodzić, Enter nie zgłasza gotowości do misji), wybór daje broń
## z pełnym magazynkiem w miejsce trzymanej długiej, własny pistolet tylko się dobywa; wyjście przywraca zestaw z wejścia.
## Karta szafy (ARMORY_CLARITY_PLAN.md Z4 / D11) — treść z `RangeLocker.card_info` w tej samej karcie co gabloty (headless: bez obrazu,
## ale z węzłami karty) i ustawienie kamery przy szafie (`RangeLocker.locker_cam`).
## STATION_UX_PLAN.md S0: karta szafy tak jak w grze — warstwa w RangeLocker.UI_SCALE (bez UI_MULT), skala karty RangeLocker.card_scale
## (ten sam wzór co tick), góra w StationKit.CARD_TOP. Najmniejszy widoczny tekst ≥ 12 px przy 1280 × 800 i ≥ 15 px przy 1920 × 1080, karta
## na ekranie i nad pasem ikon wyposażenia HUD (HUD_FOOT).
func _locker_text(cv: Control, what: String) -> void:
	cv.reset_size()
	var layer := cv.get_parent() as Control
	var k := RangeLocker.card_scale(layer.size, cv.size.y)
	cv.scale = Vector2.ONE * k
	cv.position = Vector2(roundf(layer.size.x - cv.size.x * k - RangeLocker.CARD_EDGE), StationKit.CARD_TOP)
	var lo: Array = StationKit.smallest_text(cv, Vector2i(1280, 800))
	var hi: Array = StationKit.smallest_text(cv, Vector2i(1920, 1080))
	var cr := cv.get_global_rect()
	var foot := 360.0 - RangeLocker.HUD_FOOT * RangeLocker.UI_SCALE
	check("S0: karta szafy, %s — najmniejszy tekst %.1f px przy 1280×800 (≥ %.0f) i %.1f px przy 1920×1080 (≥ %.0f), skala %.2f, dół %.0f ≤ %.0f — %s" % [
		what, float(lo[0]), StationKit.MIN_PX_DECK, float(hi[0]), StationKit.MIN_PX_1080, k, cr.end.y, foot, lo[1]],
		float(lo[0]) >= StationKit.MIN_PX_DECK - 0.01 and float(hi[0]) >= StationKit.MIN_PX_1080 - 0.01
		and Rect2(0.0, 0.0, 640.0, 360.0).grow(1.0).encloses(cr) and cr.end.y <= foot + 1.0)

func _t_locker_card(fp: Node, ids: Array) -> void:
	var layer := Control.new()                                   # warstwa karty jak w range_locker.gd: skala UI_SCALE, rozmiar okna / UI_SCALE
	layer.scale = Vector2.ONE * RangeLocker.UI_SCALE
	layer.size = Vector2(640.0, 360.0) / RangeLocker.UI_SCALE
	add_child(layer)
	var cv := ArmoryView.new()
	layer.add_child(cv)
	cv.fill(RangeLocker.card_info(fp))                           # gniazda M-83: PBS-1 z zestawu 1, zasilanie zmienione ręcznie
	var slots: Array = Parts.slots_of("m83")
	var noise: Array = cv.cmp_values.get("Noise", [0.0, 0.0])
	var parts_ok: bool = cv.tabs.size() == 2 and bool(cv.tabs[1].lit) and not bool(cv.tabs[0].lit) and cv.rows.get_child_count() == slots.size() \
		and cv.take_btns[0].visible and String(cv.take_btns[0].text).contains("[%s]" % Actions.key("menu_accept")) and not cv.take.visible
	check("karta szafy, CZĘŚCI: zakładka zapalona, %d gniazd, „%s”, hałas z tłumikiem %.1f < fabryczny %.1f" % [cv.rows.get_child_count(),
		String(cv.take_btns[0].text), float(noise[0]), float(noise[1])], parts_ok and float(noise[0]) < float(noise[1]))
	_locker_text(cv, "CZĘŚCI")
	var tape_p := String(cv.tape.text)
	fp.locker_parts = false
	fp.locker_sel = ids.find(Weapons.HKM9)
	cv.fill(RangeLocker.card_info(fp))
	var tape_w := String(cv.tape.text)
	var hk := String(Weapons.def(Weapons.HKM9).name)
	check("karta szafy, BROŃ: %d wierszy, zaznaczona HKM-9, „%s”, zakładka BROŃ zapalona" % [cv.rows.get_child_count(), String(cv.take_btns[0].text)],
		cv.rows.get_child_count() == ids.size() and bool(cv.tabs[0].lit) and String(cv.take_btns[0].text).contains(hk)
		and String(cv.take_btns[0].text).contains("[%s]" % Actions.key("menu_accept")) and String(cv.name_label.text) == hk)
	_locker_text(cv, "BROŃ")
	var keys_ok := true
	for a in ["menu_up", "menu_down", "menu_accept", "range_locker"]:
		keys_ok = keys_ok and tape_w.contains(Actions.key(a))
	for a in ["menu_left", "menu_right", "interact"]:
		keys_ok = keys_ok and tape_p.contains(Actions.key(a))
	check("karta szafy: taśma z klawiszami z rejestru (bez „W/S”, „ENTER” na sztywno)", keys_ok and not tape_w.contains("W/S") and not tape_p.contains("W/S"))
	layer.queue_free()
	# kamera przy szafie: oko nad przegrodą (albo poza nią), cała szafa w kadrze w wolnym pasie po lewej od karty
	var fov := Settings.fp_fov()
	var asp := 16.0 / 9.0
	var cam := RangeLocker.locker_cam(0.0, 0.55, fov, asp)
	var inv := cam.affine_inverse()
	var tx := tan(deg_to_rad(fov) * 0.5)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for sz in [-1.0, 1.0]:
		for y in [RangeLocker.SHELF_Y, RangeLocker.SIZE.y]:
			var p := inv * (RangeLocker.POS + Vector3(RangeLocker.SIZE.x * 0.5, y, sz * RangeLocker.SIZE.z * 0.5))
			var ndc := Vector2(p.x / (-p.z * tx * asp), p.y / (-p.z * tx))
			lo = Vector2(minf(lo.x, ndc.x), minf(lo.y, ndc.y))
			hi = Vector2(maxf(hi.x, ndc.x), maxf(hi.y, ndc.y))
	var above: bool = cam.origin.y > float(RangeSim.DIVIDER_Y.y) + 0.2 or cam.origin.x < float(RangeSim.DIVIDERS[0])
	check("kamera szafy: oko %.2f m nad podłogą (przegroda %.2f), szafa w kadrze x %.2f…%.2f (karta od 0,10), y %.2f…%.2f" % [cam.origin.y,
		float(RangeSim.DIVIDER_Y.y), lo.x, hi.x, lo.y, hi.y], above and lo.x > -1.0 and hi.x < 0.1 and lo.y > -1.0 and hi.y < 1.0)

func _t_locker() -> void:
	var wc = player.weapons
	if int(wc.cur().id) != Weapons.M83:
		wc.loadout[0] = Weapons.M83
		wc.select_slot(0)
		await get_tree().create_timer(1.0).timeout
	wc.mags[Weapons.M83] = 17
	wc._barrel[Weapons.M83] = 0.3
	var kit0: Array = wc.loadout.duplicate()
	var slot0: int = wc.slot
	var fp: Node = _enter()
	await _frames(3)
	var ids: Array = fp.locker_weapons()
	check("szafa: %d broni palnych (bez broni białej)" % ids.size(), ids.size() == Weapons.COUNT - 2 and not ids.has(Weapons.MACZETA))
	Input.action_press("range_locker")
	await _frames(2)
	Input.action_release("range_locker")
	var opened: bool = fp.locker_open
	var shots0: int = fp.shots_fired
	wc.sim_fire = true
	await _frames(6)
	wc.sim_fire = false
	var hub0: bool = main.hub_mine
	Input.action_press("restart")
	await _frames(2)
	Input.action_release("restart")
	await _frames(1)
	var hub1: bool = main.hub_mine
	Input.action_press("interact")                                # [E] to także menu_back (actions.gd) — w grze oba naraz
	Input.action_press("menu_back")
	await _frames(2)
	Input.action_release("interact")
	Input.action_release("menu_back")
	await _frames(2)
	check("szafa otwarta [%s]: spust nie strzela (%d → %d), Enter nie zgłasza gotowości, [E] zamyka szafę, a nie strzelnicę" % [Actions.key("range_locker"), shots0, fp.shots_fired],
		opened and fp.shots_fired == shots0 and hub0 == hub1 and not fp.locker_open and is_instance_valid(fp) and player.fp == fp)
	fp.toggle_locker()
	fp.locker_pick(ids.find(Weapons.HKM9))
	await _frames(3)
	var hk_ok: bool = int(wc.cur().id) == Weapons.HKM9 and wc.mag_of(Weapons.HKM9) == Weapons.def(Weapons.HKM9).mag and int(player.weapon) == Weapons.HKM9
	fp.locker_pick(ids.find(Weapons.GNIEW4))
	await _frames(3)
	check("szafa: HKM-9 do ręki z pełnym zbiornikiem (%s), potem WRATH-4 na jego miejsce (zestaw %s)" % [hk_ok, str(wc.loadout)],
		hk_ok and int(wc.cur().id) == Weapons.GNIEW4 and not wc.loadout.has(Weapons.HKM9) and not fp.locker_open)
	fp.locker_pick(ids.find(int(kit0[2])))
	await _frames(3)
	check("szafa: własny pistolet tylko się dobywa (slot %d)" % wc.slot, wc.slot == 2 and wc.loadout.has(Weapons.GNIEW4))
	# próba części (WORKSHOP_PLAN.md U5): → w szafie otwiera gniazda broni, A/D zmienia część — także nieodblokowaną; montaż tylko na strzelnicy
	var had_pbs: bool = Scrap.parts.has("m83_pbs1")
	var had_drum: bool = Scrap.parts.has("m83_drum75")
	Scrap.parts.erase("m83_pbs1")
	Scrap.parts.erase("m83_drum75")
	var fits0: int = int(player.fits[Weapons.M83]) if Weapons.M83 < player.fits.size() else 0
	fp.toggle_locker()
	fp.locker_sel = ids.find(Weapons.M83)
	Input.action_press("menu_right")
	await _frames(2)
	Input.action_release("menu_right")
	var parts_open: bool = fp.locker_parts and int(fp.locker_w) == Weapons.M83
	var slots: Array = Parts.slots_of("m83")
	fp.locker_slot = slots.find("muzzle")
	fp.locker_cycle(1)                                           # wylot: fabryczny → PBS-1
	fp.locker_slot = slots.find("feed")
	while String(fp.locker_choice.get("feed", "")) != "m83_drum75":
		fp.locker_cycle(1)
	# E2 (UPGRADES_CLARITY_PLAN.md P2): wiersz gniazda w szafie mówi etap części tym samym słowem co teczka i ława
	var lk_rows: Array = RangeLocker.card_info(fp).get("rows", [])
	var lk_muzzle := ""
	for r: Dictionary in lk_rows:
		if int(r["slot"]) == slots.find("muzzle"):
			lk_muzzle = String((r["state"] as Array)[0])
	check("E2: szafa — gniazdo wylotu „%s” z etapem PBS-1 „%s”" % [lk_muzzle, Upgrades.stage_word(Upgrades.stage("m83_pbs1"))],
		lk_muzzle.contains(TranslationServer.translate("trial")) and lk_muzzle.contains(Upgrades.stage_word(Upgrades.stage("m83_pbs1"))))
	Input.action_press("menu_accept")
	await _frames(2)
	Input.action_release("menu_accept")
	await _frames(2)
	var td = wc.cur()
	check("próba części: → otwiera gniazda M-83 (%s), PBS-1 i bęben 75 bez zakupu — tłumik %.1f, magazynek %d, próba %s, montaż gracza bez zmian" % [parts_open,
		float(td.suppressor), wc.mag_of(Weapons.M83), wc.range_trial(Weapons.M83)],
		parts_open and int(td.id) == Weapons.M83 and float(td.suppressor) > 0.0 and wc.mag_of(Weapons.M83) == Weapons.def(Weapons.M83).mag + 45
		and wc.range_trial(Weapons.M83) and not fp.locker_open and int(player.fits[Weapons.M83]) == fits0 and not Scrap.has_part("m83_pbs1"))
	# zestawy gracza w szafie (1.7.353): [R] w gniazdach wczytuje kolejny zapisany zestaw (pusty pomija), w kółko
	var presets0: Dictionary = Profile.presets.duplicate(true)
	Profile.presets["m83"] = [{"feed": "m83_drum75", "barrel": "", "muzzle": "m83_pbs1", "stock": ""}, {}, {"feed": "", "barrel": "m83_short", "muzzle": "", "stock": "m83_akms"}]
	fp.toggle_locker()
	fp.locker_open_parts(ids.find(Weapons.M83))
	Input.action_press("menu_alt")
	await _frames(2)
	Input.action_release("menu_alt")
	var first: Dictionary = fp.locker_choice.duplicate()
	var p_first: int = fp.locker_preset
	fp.locker_next_preset()
	var p_second: int = fp.locker_preset
	var second_ok: bool = String(fp.locker_choice["barrel"]) == "m83_short" and String(fp.locker_choice["muzzle"]) == ""
	fp.locker_next_preset()
	check("szafa: [%s] wczytuje zestawy gracza — 1 (%s), potem 3 z pominięciem pustego 2 (%d, %s), potem znów 1 (%d)" % [Actions.key("menu_alt"), str(first), p_second + 1, str(second_ok), fp.locker_preset + 1],
		p_first == 0 and String(first["feed"]) == "m83_drum75" and String(first["muzzle"]) == "m83_pbs1" and p_second == 2 and second_ok and fp.locker_preset == 0)
	fp.locker_cycle(1)
	check("szafa: ręczna zmiana części kasuje wskazanie zestawu (%d)" % fp.locker_preset, fp.locker_preset == -1)
	_t_locker_card(fp, ids)
	fp.locker_open = false
	fp.locker_parts = false
	Profile.presets = presets0
	wc.mags[Weapons.GNIEW4] = 1
	fp.leave()
	await _frames(3)
	check("wyjście: zestaw z wejścia %s (był %s), slot %d, magazynek M-83 %d, lufa %.0f%%, kit %s" % [str(wc.loadout), str(kit0), wc.slot, wc.mag_of(Weapons.M83),
		wc.barrel_of(Weapons.M83) * 100.0, str(player.kit)],
		wc.loadout == kit0 and wc.slot == slot0 and wc.mag_of(Weapons.M83) == 17 and absf(wc.barrel_of(Weapons.M83) - 0.3) < 0.03
		and int(player.weapon) == int(kit0[slot0]) and player.kit == wc.kit() and not wc.carries(Weapons.GNIEW4))
	check("wyjście: próbne części zostają w szafie (fit M-83 %d, montaż gracza %d)" % [wc.fit_of(Weapons.M83), fits0],
		wc.range_fit.is_empty() and wc.fit_of(Weapons.M83) == fits0 and float(wc.def_of(Weapons.M83).suppressor) == float(Weapons.def_build(Weapons.M83, Weapons.build_of(0, fits0)).suppressor))
	if had_pbs:
		Scrap.parts["m83_pbs1"] = true
	if had_drum:
		Scrap.parts["m83_drum75"] = true
	wc._barrel[Weapons.M83] = 0.0
	wc.mags[Weapons.M83] = 30

## Strzał przez kontroler broni w środek blachy `i` (bez podrzutu i rozrzutu z serii).
func _shoot_at(fp: Node, i: int) -> void:
	var wc = player.weapons
	var dir: Vector3 = fp.sim.aim_at(fp.eye(), i)
	fp.yaw = atan2(-dir.x, -dir.z)
	fp.pitch = asin(dir.y)
	var wait := 0
	while wc.cd > 0.0 and wait < 60:                             # odstęp między strzałami jak w grze: czas przebiegu musi przejść walidację serwera
		await get_tree().physics_frame                           # (RangeDoor.plausible) — wyzerowany `cd` dawał przebieg szybszy niż broń strzela
		wait += 1
	wc.climb = 0.0
	wc.bloom = 0.0
	wc.sim_fire = true                                         # M-83 jest automatyczny: strzela przytrzymany spust — jedna klatka = jeden strzał
	await _frames(2)
	wc.sim_fire = false
	await _frames(2)

func _t_plates() -> void:
	var wc = player.weapons
	wc.select_slot(0)
	await _frames(2)
	if int(wc.cur().id) != Weapons.M83:
		wc.loadout[0] = Weapons.M83
		wc.select_slot(0)
	await get_tree().create_timer(1.0).timeout                  # dobycie broni
	wc.mags[Weapons.M83] = 30
	wc.jams.clear()
	var fp: Node = _enter()
	await _frames(2)
	check("wejście: player.fp, range_sink i amunicja ćwiczebna", player.fp == fp and wc.range_sink == fp and wc.practice)
	var mag0: int = wc.mag_of(Weapons.M83)
	var cond0: float = wc.condition_of(Weapons.M83)
	# do skutku, jak gracz: na 16–20 m stożek M-83 (0,8°) jest szerszy niż blacha (⌀ 30 cm), więc część kul chybia — na 20 m trafia średnio
	# co 4–5 strzał, a 12 pudeł z rzędu zdarzało się w kilku procentach przebiegów (niestabilny test). Ten test sprawdza przebieg ćwiczenia,
	# nie celność, więc M-83 dostaje próbną lufę RPK (stożek ×0,7, przymierzanie części z szafy) i do 20 strzałów na blachę (magazynek 30).
	wc.range_fit[Weapons.M83] = Parts.encode_ids("m83", ["m83_rpkbar"])
	var tries: Array = []
	for i in fp.sim.plates.size():
		var n := 0
		while not fp.sim.plates[i]["down"] and n < 20:
			await _shoot_at(fp, i)
			wc.jams.clear()
			n += 1
		tries.append(n)
	info("strzały na blachę (7/10/13/16/20 m): %s" % str(tries))
	var down := 0
	for p in fp.sim.plates:
		if p["down"]:
			down += 1
	check("blachy: %d/5 leży" % down, down == 5)
	check("przebieg ukończony, czas %.2f s" % fp.sim.last_time, fp.sim.runs == 1 and fp.sim.last_time > 0.0 and fp.sim.best == fp.sim.last_time)
	check("rekord osobisty 5 blach M-83 w profilu (%.2f s)" % Profile.range_best_of(RangeSim.EX_PLATES, "m83"), fp.pb_new and Profile.range_best_of(RangeSim.EX_PLATES, "m83") == fp.sim.last_time)
	await _frames(2)
	var top: Dictionary = (door.board as Array)[0] if not (door.board as Array).is_empty() else {}
	check("tablica drużyny: %s (strzały przebiegu %d)" % [str(top), fp.sim.run_shots],
		String(top.get("who", "")) == "P1" and int(top.get("w", -1)) == Weapons.M83 and is_equal_approx(float(top.get("t", -1.0)), fp.sim.last_time)
		and bool(door.last.get("record", false)) and fp.sim.run_shots >= 5)
	check("magazynek: %d → %d po %d strzałach (jak w grze)" % [mag0, wc.mag_of(Weapons.M83), fp.shots_fired], wc.mag_of(Weapons.M83) == mag0 - fp.shots_fired)
	check("strzały nie zużywają broni (%.2f → %.2f)" % [cond0, wc.condition_of(Weapons.M83)], is_equal_approx(cond0, wc.condition_of(Weapons.M83)))
	await get_tree().create_timer(RangeSim.RESET_T + 0.3).timeout
	var up: bool = fp.sim.plates.all(func(p: Dictionary) -> bool: return not p["down"])
	check("po %.0f s blachy wstają" % RangeSim.RESET_T, up)
	fp.leave()
	await _frames(2)

## Podrzut: pięć strzałów ogniem ciągłym bez ruchu myszy — ostatni trafia wyżej niż pierwszy.
func _t_climb() -> void:
	var wc = player.weapons
	var real0: bool = Settings.realistic_handling
	Settings.realistic_handling = true          # podrzut jest częścią REALISTIC; od 1.7.398 nowy profil (CI) ma CLASSIC, więc włączamy jawnie
	var fp: Node = _enter()
	await _frames(2)
	fp.yaw = 0.0
	fp.pitch = 0.0
	wc.climb = 0.0
	wc.bloom = 0.0
	wc.mags[Weapons.M83] = 30
	wc.jams.clear()
	var ys: Array = []
	var eye: Vector3 = fp.eye()
	# wysokość strzału w płaszczyźnie kulochwytu, liczona z promienia oko → trafienie: strop jest tylko ok. 3° nad linią oczu, więc
	# rozrzut w serii z podrzutem potrafi położyć strzał w stropie (albo w ścianie) zamiast w kulochwycie — liczy się każdy strzał
	fp.sim.impact.connect(func(pos: Vector3, _n: Vector3, _kind: String, _i: int) -> void:
		var dz := eye.z - pos.z
		if dz > 0.5:
			ys.append(eye.y + (pos.y - eye.y) * RangeSim.LANE_L / dz))
	# stałe ziarno: rozrzut strzału (ziarno z randi(), WeaponController._fire_shot) i drżenie podrzutu (CLIMB_JITTER) są losowe — średnia
	# z dwóch strzałów potrafiła zasłonić podrzut (CI 2026-11-14: 0,09 m przy progu 0,15, lokalnie zwykle 0,8 m)
	seed(87)
	wc.sim_fire = true
	var t := 0.0
	while ys.size() < 6 and t < 3.0:
		wc.jams.clear()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	wc.sim_fire = false
	check("seria 6 strzałów w głąb tunelu (%d)" % ys.size(), ys.size() >= 6)
	if ys.size() >= 6:
		# średnie, nie pojedyncze trafienia: rozrzut (0,8° + narastający w serii) na 30 m jest rzędu podrzutu z 4 strzałów; dłuższa seria
		# (ok. 4°) idzie już w strop tunelu
		var first := (float(ys[0]) + float(ys[1])) / 2.0
		var last := (float(ys[4]) + float(ys[5])) / 2.0
		check("podrzut: strzały 5–6 średnio %.2f m wyżej niż 1–2 (climb %.2f°)" % [last - first, wc.climb], last > first + 0.15 and wc.climb > 1.5)
	fp.leave()
	await _frames(2)
	Settings.realistic_handling = real0

func _t_practice() -> void:
	var wc = player.weapons
	var fp: Node = _enter()
	await _frames(2)
	wc.mags[Weapons.M83] = 3
	wc.jams.clear()
	var res0: int = Arsenal.get_reserve(Weapons.M83, wc.ammo_of(Weapons.M83))
	wc.try_reload()
	await get_tree().create_timer(wc.cur().full_reload_time() + 1.2).timeout
	check("przeładowanie na strzelnicy: magazynek %d" % wc.mag_of(Weapons.M83), wc.mag_of(Weapons.M83) >= wc.cur().mag)
	check("zapas bez zmian (%d → %d)" % [res0, Arsenal.get_reserve(Weapons.M83, wc.ammo_of(Weapons.M83))], Arsenal.get_reserve(Weapons.M83, wc.ammo_of(Weapons.M83)) == res0)
	var mags_on_map := get_tree().get_nodes_in_group("pickups").filter(func(it: Node) -> bool: return it.get("kind") == "mag")
	check("magazynek z resztkami nie ląduje w kryjówce (%d)" % mags_on_map.size(), mags_on_map.is_empty())
	var rel := int(Settings.reliability_idx)
	Settings.reliability_idx = 1                                  # STANDARD: na misji każdy strzał zużywa broń
	Profile.cond.clear()
	for w: int in [Weapons.M83, Weapons.LR7]:                     # pociski i ogień ciągły mają w kontrolerze osobne drogi
		wc.range_take(w)
		await get_tree().create_timer(wc.cur().draw_time + 0.4).timeout
		var shots: int = fp.shots_fired
		wc.sim_fire = true
		await get_tree().create_timer(0.5).timeout
		wc.sim_fire = false
		check("niezawodność STANDARD: %s na strzelnicy strzela (%d) i się nie zużywa (%s)" % [wc.cur().name, fp.shots_fired - shots, str(Profile.cond)],
			int(wc.cur().id) == w and fp.shots_fired > shots and Profile.cond.is_empty())
		wc.practice = false
		wc.sim_fire = true
		await get_tree().create_timer(0.3).timeout
		wc.sim_fire = false
		wc.practice = true
		check("…a ostrą amunicją się zużywa (%s)" % str(Profile.cond), Profile.cond.has(String(wc.cur().key)))
		Profile.cond.clear()
	Settings.reliability_idx = rel
	fp.leave()
	await _frames(2)

func _t_brace() -> void:
	var wc = player.weapons
	var fp: Node = _enter()
	await _frames(2)
	Input.action_press("crouch")
	await get_tree().create_timer(0.6).timeout
	check("przyklęk przy ławie: oparcie (braced %s, oczy %.2f m)" % [wc.braced, fp.eye().y], wc.braced and fp.eye().y < RangeSim.EYE_STAND - 0.3)
	Input.action_release("crouch")
	await get_tree().create_timer(0.6).timeout
	check("wstanie: bez oparcia", not wc.braced)
	fp.leave()
	await _frames(2)

func _t_leave() -> void:
	var wc = player.weapons
	var fp: Node = _enter()
	await _frames(2)
	Input.action_press("interact")
	await _frames(2)
	Input.action_release("interact")
	await _frames(3)
	check("podpowiedź klawiszy gaśnie po %.0f s, bo leży na tablicach" % RangeView.HINT_S, RangeView.hint_alpha(1.0) == 1.0 and RangeView.hint_alpha(RangeView.HINT_S + 1.0) == 0.0)
	check("[E] wychodzi: zwykłe strzelanie wraca", player.fp == null and wc.range_sink == null and not wc.practice and not is_instance_valid(fp) and not player.in_range)
	fp = _enter()
	await _frames(2)
	var own: Array = wc.loadout.duplicate()
	var rel := int(Settings.reliability_idx)
	Settings.reliability_idx = 1                                  # STANDARD: odrodzenie zużywa broń w rękach
	Profile.cond.clear()
	wc.range_take(Weapons.SOKOL6)
	player.full_reset(true, true)
	check("drużyna rusza na misję: strzelnica się kończy, wraca własna broń i to ona się zużywa, a nie ta z szafy (%s)" % str(Profile.cond),
		player.fp == null and wc.range_sink == null and not player.in_range and wc.loadout == own and not own.has(Weapons.SOKOL6)
		and Profile.cond.keys() == [String(wc.cur().key)])
	Settings.reliability_idx = rel
