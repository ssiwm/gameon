extends SceneTree
## Wataha Trzosków w widoku 3D (raport Trzosek-AAA V1, L3, S4; 1.7.914): enemy3d.gd `lane_step`, odmiany (`_vary`, blizny) i głosy (`_cry_step`),
## view3d.gd `_lane_ground`, `_lane_lift`.
## Pasy w głębi: łapy mieszczą się na litym gruncie, pomoście i peronie; trzy numery — trzy pasy; wchodzący na swoją kolej schodzi do pasa ofiary,
## obiegający biegnie za plecami gracza. Głębia idzie z przebytej drogi: stojący wilk nie sunie bokiem, wynik jest ten sam przy 30, 60 i 120 kl./s,
## a tułów patrzy tam, dokąd biegnie. Łapy w podporze nie ślizgają się przy zmianie pasa bardziej niż w biegu prosto.
## Odmiany: skala 0,94–1,06, odcień, układ blizn z numeru, faza kroku; model bez numeru (narzędzia, testy) jest wzorcowy.
## Głosy: poszczekiwanie otwiera pysk dwa razy, skowyt szeroko i z łbem w górze; pierwszy licznik z sieci bez reakcji.
##   godot --headless --path prototype -s tools/test_trzosek_pack.gd     → ostatni wiersz: [TRZOSEK-PACK] PASS / FAIL
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const PX := 1.8 / 22.0
const DT := 1.0 / 60.0
const PAWS := ["tripo__0_Left", "tripo__0_Right", "tripo__1_Left", "tripo__1_Right"]
const SOLID_FRONT := 1.1                     ## m: tyle litego gruntu jest przed płaszczyzną gry…
const DECK_HALF := 0.537                     ## …a tyle mają w każdą stronę krata `=` i skrzynia; deski `-` 0,648
var _fails := 0
var _frames := 0

## Mapa z wierszy tekstu: `#` bryła, `-` i `=` pomost.
class Rows extends Node2D:
	var rows: Array = []
	func cell_shape(c: int, r: int) -> float:
		if r < 0 or r >= rows.size() or c < 0 or c >= String(rows[r]).length():
			return 0.0
		var ch := String(rows[r])[c]
		return 1.0 if ch == "#" else 0.2 if ch in ["-", "="] else 0.0

func _ok(cond: bool, msg: String) -> void:
	print("[TRZOSEK-PACK] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _make(no := -1, seed_value := 11, leads := false) -> Node3D:
	var e: Node3D = Enemy3D.new()
	root.add_child(e)
	e.set("life_seed", seed_value)
	e.set("pack_no", no)
	e.set("leader", leads)
	if not e.setup("trzosek"):
		_ok(false, "setup trzosek")
	return e

## Droga `px` px ze stałą prędkością `vx` px/s (ze znakiem), jak w view3d.gd `_sync_enemies`; `probe` po każdej klatce.
func _go(e: Node3D, px: float, vx: float, extra := {}, ground: int = Enemy3D.Ground.SOLID, post := false, dt := DT, probe := Callable()) -> void:
	var n := int(round(px / absf(vx) / dt))
	var info := {"grounded": true, "rest": false}
	info.merge(extra)
	for i in n:
		e.position.x += vx * PX * dt
		e.position.z = float(e.call("lane_step", info, e.position.x, ground, post))
		e.motion_context(info)
		e.pose(dt, "run", vx < 0.0, Color.WHITE, 0.0, 1, true, 0.0, 0, false, absf(vx), absf(vx) * dt)
		if probe.is_valid():
			probe.call()

func _stand(e: Node3D, secs: float, extra := {}, anim := "idle", probe := Callable()) -> void:
	var info := {"grounded": true, "rest": false}
	info.merge(extra)
	for i in int(round(secs / DT)):
		e.position.z = float(e.call("lane_step", info, e.position.x, Enemy3D.Ground.SOLID, false))
		e.motion_context(info)
		e.pose(DT, anim, false, Color.WHITE, 0.0, 1, true, 0.0, 0, false, 0.0, 0.0)
		if probe.is_valid():
			probe.call()

func _bone(e: Node3D, name: String) -> Vector3:
	var sk: Skeleton3D = e.get("_sk")
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(name)).origin

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	_room()
	_lanes()
	_paws()
	_ground()
	_variants()
	_cries()
	print("[TRZOSEK-PACK] %s (%d)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
	return true

## Dane pasów kontra rozstaw łap największego wilka i głębokość podłóg.
func _room() -> void:
	var e := _make()
	_stand(e, 0.8)
	var half := 0.0
	for p in PAWS:
		half = maxf(half, absf(_bone(e, p + "_Limb_4").z - e.global_position.z))
	half = (half + 0.05) * Enemy3D.VARY_SCALE.y                  # kość palców + pół łapy
	e.free()
	var l: Dictionary = Enemy3D.SPEC["trzosek"]["lanes"]
	var front := maxf(float((l["z"] as Array).max()), float(l["bite"])) + half
	_ok(front <= SOLID_FRONT, "lity grunt: przedni pas z łapami %.2f m przed płaszczyzną gry (grunt do %.2f)" % [front, SOLID_FRONT])
	_ok(float(l["deck"]) + half <= DECK_HALF + 0.06, "pomost: łapy %.2f m od osi, krata ma %.2f" % [float(l["deck"]) + half, DECK_HALF])
	_ok(float(l["trench"]) + half <= Level3D.TRENCH_Z0 + 0.06, "peron: łapy najwyżej %.2f m przed płaszczyzną, krawędź %.2f" % [float(l["trench"]) + half, Level3D.TRENCH_Z0])
	_ok(float(l["circle"]) <= -0.45 and float(l["bite"]) == 0.3, "obieg %.2f m w głębi (za graczem), gryzący w dawnym pasie %.2f" % [float(l["circle"]), float(l["bite"])])

func _lanes() -> void:
	var want: Array = Enemy3D.SPEC["trzosek"]["lanes"]["z"]
	var got: Array = []
	var plain := _make()
	_go(plain, 60.0, 88.0)
	_ok(is_equal_approx(plain.position.z, 0.3), "model bez numeru biegnie dawnym pasem (%.2f m)" % plain.position.z)
	plain.free()
	for side in [1.0, -1.0]:
		for no in 3:
			var e := _make(no)
			_go(e, 10.0, 88.0 * side)
			var own := e.position.z
			# swoja kolej: zejście do pasa ofiary, potem powrót na własny
			var st := {"yaw": 0.0, "off": 0.0, "n": 0, "x": e.position.x, "z": e.position.z}
			var watch := func() -> void:
				var v := Vector2(e.position.x - float(st.x), e.position.z - float(st.z))
				st.x = e.position.x
				st.z = e.position.z
				var f: Vector3 = e.global_transform.basis.x
				st.yaw = maxf(float(st.yaw), rad_to_deg(absf(Vector2(f.x * side, f.z).angle())))
				st.off = maxf(float(st.off), rad_to_deg(absf(Vector2(f.x, f.z).angle_to(v))))
			_go(e, 34.0, 88.0 * side, {"at_prey": true}, Enemy3D.Ground.SOLID, false, DT, watch)
			var bite := e.position.z
			_go(e, 40.0, 88.0 * side, {}, Enemy3D.Ground.SOLID, false, DT, watch)
			var back := e.position.z
			got.append(own)
			_ok(absf(own - float(want[no])) < 0.001 and absf(bite - 0.3) < 0.03 and absf(back - float(want[no])) < 0.03,
					"pas %d %s: własny %.2f, na swoją kolej %.2f, z powrotem %.2f m" % [no, "w prawo" if side > 0.0 else "w lewo", own, bite, back])
			_ok(float(st.yaw) <= rad_to_deg(atan(Enemy3D.LANE_SLOPE)) + 0.5 and float(st.off) <= 3.0,
					"pas %d: skręt ciała najwyżej %.0f°, tułów patrzy w kierunku biegu (odchyłka do %.1f°)" % [no, float(st.yaw), float(st.off)])
			e.free()
	_ok(got[0] != got[1] and got[1] != got[2] and got[0] != got[2], "trzy numery — trzy pasy: %s" % str(got.slice(0, 3)))
	# obieg: w głąb, za graczem, i z powrotem; przy stemplu przed nim
	var e := _make(1)
	_go(e, 20.0, -88.0)
	_go(e, 40.0, -88.0, {"arcing": true})
	var deep := e.position.z
	_go(e, 20.0, -88.0, {"arcing": true}, Enemy3D.Ground.SOLID, true)
	var post := e.position.z
	_go(e, 45.0, -88.0)
	_ok(absf(deep + 0.5) < 0.04 and post > -0.25 and absf(e.position.z + 0.05) < 0.03, "obieg: %.2f m za graczem, przy stemplu %.2f, potem własny pas %.2f" % [deep, post, e.position.z])
	# stojący nie sunie bokiem, nawet gdy pas się zmienił
	var z0 := e.position.z
	_stand(e, 1.0, {"at_prey": true})
	var stay := absf(e.position.z - z0)
	e.position.x += 40.0                                           # restart, teleport
	var jump := float(e.call("lane_step", {"at_prey": true}, e.position.x, Enemy3D.Ground.SOLID, false))
	_ok(stay < 0.0001 and is_equal_approx(jump, 0.3), "stojący zostaje na swoim miejscu (%.4f m), przestawiony od razu na nowym pasie (%.2f)" % [stay, jump])
	_go(e, 8.0, 88.0)
	var dead_z := e.position.z
	e.set("_dead", true)
	_ok(is_equal_approx(float(e.call("lane_step", {"at_prey": true}, e.position.x + 1.0, Enemy3D.Ground.SOLID, false)), dead_z), "ciało zostaje w pasie, w którym padło")
	e.free()
	# ta sama droga przy 30, 60 i 120 kl./s
	var zs: Array = []
	for fps in [30.0, 60.0, 120.0]:
		var f := _make(2)
		_go(f, 17.6, 88.0, {}, Enemy3D.Ground.SOLID, false, 1.0 / float(fps))
		_go(f, 17.6, 88.0, {"arcing": true}, Enemy3D.Ground.SOLID, false, 1.0 / float(fps))
		zs.append(f.position.z)
		f.free()
	_ok(float(zs.max()) - float(zs.min()) < 0.03, "głębia po tej samej drodze przy 30 / 60 / 120 kl./s: %.3f / %.3f / %.3f m" % zs)

## Poślizg łap w podporze (mm/klatkę) na przejściach z gry — własny pas → pas ofiary i pas ofiary → obieg — kontra bieg prosto.
func _paws() -> void:
	for vx in [88.0, 40.0]:
		var avg: Array = []
		for way in [[{}, {}], [{}, {"at_prey": true}], [{"at_prey": true}, {"arcing": true}]]:
			var st := {"x": 0.0, "z": 0.0, "n": 0}
			for i in 4:
				var e := _make(1, 100 + i * 37)
				var last := {}
				var watch := func() -> void:
					var locks: Dictionary = e.get("_foot_locks")
					for key in PAWS:
						if not locks.has(key):
							last.erase(key)
							continue
						var at := _bone(e, key + "_Limb_4")
						if last.has(key):
							st.x = float(st.x) + absf(at.x - (last[key] as Vector3).x)
							st.z = float(st.z) + absf(at.z - (last[key] as Vector3).z)
							st.n += 1
						last[key] = at
				_go(e, 20.0, vx, way[0])
				_go(e, 30.0, vx, way[1], Enemy3D.Ground.SOLID, false, DT, watch)
				_go(e, 30.0, vx, way[0], Enemy3D.Ground.SOLID, false, DT, watch)
				e.free()
			avg.append(Vector2(float(st.x), float(st.z)) * 1000.0 / maxf(float(st.n), 1.0))
		var ok := true
		for i in [1, 2]:
			ok = ok and avg[i].x <= avg[0].x + 1.6 and avg[i].y <= avg[0].y + 1.6
		_ok(ok, "łapy w podporze, %s (mm/klatkę, wzdłuż ekranu i w głąb): prosto %.1f i %.1f, na pas ofiary %.1f i %.1f, w obieg %.1f i %.1f" % ["galop" if vx > 60.0 else "stęp",
				avg[0].x, avg[0].y, avg[1].x, avg[1].y, avg[2].x, avg[2].y])

func _ground() -> void:
	var l: Dictionary = Enemy3D.SPEC["trzosek"]["lanes"]
	for no in 3:
		var e := _make(no)
		_go(e, 30.0, 88.0)
		_go(e, 40.0, 88.0, {}, Enemy3D.Ground.NARROW)
		var deck := e.position.z
		_go(e, 40.0, 88.0, {"arcing": true}, Enemy3D.Ground.NARROW)
		var arc := e.position.z
		_go(e, 40.0, 88.0, {"at_prey": true}, Enemy3D.Ground.TRENCH)
		var trench := e.position.z
		_ok(absf(deck) <= float(l["deck"]) + 0.03 and absf(arc + float(l["deck"])) <= 0.03 and trench <= float(l["trench"]) + 0.03,
				"pas %d: na pomoście %.2f m (obieg %.2f), na peronie %.2f" % [no, deck, arc, trench])
		e.free()
	var V: GDScript = load("res://scripts/view3d.gd")
	var v: Node = V.new()
	var map := Rows.new()
	#           kolumny: 0–9 grunt, 10–13 pomost, 14–19 grunt, 20–21 skrzynia bez gruntu (pustka)
	map.rows = ["......................", "......................", "##########----######..", "##########....######.."]
	v.set("_level", map)
	var y := 32.0                                                    # stopy na wierzchu wiersza 2
	var S: int = Enemy3D.Ground.SOLID
	var N: int = Enemy3D.Ground.NARROW
	var trench_was: Dictionary = Shell3D.rail_trench
	Shell3D.rail_trench = {}
	var at := func(x: float, run: float) -> int: return int(v.call("_lane_ground", Vector2(x, y), run))
	var kinds := [at.call(80.0, 1.0), at.call(140.0, 1.0), at.call(140.0, -1.0), at.call(190.0, 1.0), at.call(230.0, 1.0), at.call(300.0, 1.0)]
	_ok(kinds == [S, N, S, N, N, N], "grunt: lity, pomost 24 px przed nim w biegu ku niemu, pomost pod nim i tuż za nim, krawędź — wąsko: %s" % str(kinds))
	Shell3D.rail_trench = {"row": 2, "c0": 4, "c1": 6}
	_ok(at.call(80.0, 1.0) == Enemy3D.Ground.TRENCH and at.call(30.0, -1.0) == S, "grunt: peron przy torowisku")
	Shell3D.rail_trench = trench_was
	(v.get("_front_lane") as Array).append(Vector3(100.0, 320.0, 0.3))
	_ok(is_equal_approx(float(v.call("_lane_lift", Vector2(106.0, 312.0))), 0.3) and float(v.call("_lane_lift", Vector2(130.0, 312.0))) == 0.0 and float(v.call("_lane_lift", Vector2(100.0, 280.0))) == 0.0,
			"krew z trafionego wilka na przednim pasie wychodzi przed niego, obok i wyżej bez zmian")
	map.free()
	v.free()

func _variants() -> void:
	_ok(Enemy3D.pack_number("Trzosek12") == 12 and Enemy3D.pack_number("SW0") == 0 and Enemy3D.pack_number("@CharacterBody2D@53") == 53 and Enemy3D.pack_number("Alfa") >= 0, "numer z nazwy węzła")
	var plain := _make()
	var base: float = plain.get("_scale")
	var m0: ShaderMaterial = (plain.get("_mats") as Array)[0]
	var pick0: Variant = m0.get_shader_parameter("scar_pick")
	_ok(float(plain.get("_vary")) == 1.0 and float(plain.get("_phase")) == 0.0 and (pick0 == null or pick0 == Vector3.ZERO), "bez numeru: model wzorcowy, bez blizn")
	plain.free()
	var scales: Array = []
	var phases: Array = []
	var tints: Array = []
	var ok := true
	for no in 6:
		var e := _make(no, hash("Trzosek%d" % no) & 0x7fffffff)
		var k: float = float(e.get("_scale")) / base
		scales.append(snappedf(k, 0.001))
		phases.append(snappedf(float(e.get("_phase")), 0.01))
		var m: ShaderMaterial = (e.get("_mats") as Array)[0]
		var tint: Vector3 = m.get_shader_parameter("tint")
		tints.append(tint)
		var pick := Vector3.ZERO
		pick[no % 3] = 1.0
		ok = ok and k >= Enemy3D.VARY_SCALE.x - 0.001 and k <= Enemy3D.VARY_SCALE.y + 0.001 and m.get_shader_parameter("scar_pick") == pick and m.get_shader_parameter("scar_tex") != null
		var light := (tint.x + tint.y + tint.z) / 3.0
		ok = ok and light >= Enemy3D.VARY_LIGHT.x - 0.03 and light <= Enemy3D.VARY_LIGHT.y + 0.03
		e.free()
	var uniq := func(a: Array) -> int:
		var d := {}
		for x in a: d[x] = true
		return d.size()
	_ok(ok and uniq.call(scales) == 6 and uniq.call(phases) == 6 and uniq.call(tints) == 6 and float(scales.max()) - float(scales.min()) >= 0.03,
			"sześć wilków: skale %s, sześć faz kroku i odcieni, blizny po kolei" % str(scales))
	var a := _make(4, 1234)
	var b := _make(4, 1234)
	_ok(a.get("_scale") == b.get("_scale") and a.get("_phase") == b.get("_phase"), "ten sam wilk u każdego gracza taki sam")
	# przewodnik (L8, 1.7.916): większy od każdego zwykłego, jasne kolce i dwie blizny, faza i odcień dalej z ziarna
	var lead := _make(4, 1234, true)
	var ml: ShaderMaterial = (lead.get("_mats") as Array)[0]
	var ma: ShaderMaterial = (a.get("_mats") as Array)[0]
	_ok(absf(float(lead.get("_scale")) / base - Enemy3D.LEAD_SCALE) < 0.001 and Enemy3D.LEAD_SCALE >= Enemy3D.VARY_SCALE.y + 0.05 and lead.get("_phase") == a.get("_phase"),
			"przewodnik: skala %.2f, zwykłe do %.2f" % [float(lead.get("_scale")) / base, Enemy3D.VARY_SCALE.y])
	_ok(float(ml.get_shader_parameter("lead")) == 1.0 and float(ma.get_shader_parameter("lead")) == 0.0 and ml.get_shader_parameter("scar_pick") == Vector3(1.0, 0.0, 1.0)
			and ml.get_shader_parameter("tint") == ma.get_shader_parameter("tint"), "przewodnik: jasne kolce i dwa układy blizn, u zwykłego nie")
	lead.free()
	a.free()
	b.free()

func _cries() -> void:
	for cry in ["yap", "yelp"]:
		var e := _make()
		_stand(e, 0.6, {"cry_seq": 4, "cry": cry})                   # dołączył w trakcie: stary licznik nie szczeka
		var quiet: float = e.get("_cry_t")
		var st := {"min": INF, "n": 0, "open": false, "up": 0.0, "y0": _bone(e, "tripo__Head_3").y}
		_stand(e, 0.6, {"cry_seq": 5, "cry": cry}, "idle", func() -> void:
			var j := float(e.get("_jaw"))
			st.min = minf(float(st.min), j)
			if j < 2.0 and not bool(st.open):
				st.open = true
				st.n += 1
			elif j > 10.0:
				st.open = false
			st.up = maxf(float(st.up), _bone(e, "tripo__Head_3").y - float(st.y0)))
		var after: float = e.get("_jaw")
		_stand(e, 0.6, {"cry_seq": 5, "cry": cry})
		_ok(quiet > 1.0 and int(st.n) == 2 and float(st.min) <= (-12.0 if cry == "yelp" else -6.0) and float(st.up) >= (0.06 if cry == "yelp" else 0.02) and float(e.get("_jaw")) >= 10.0,
				"%s: pysk otwarty %d razy do %.0f°, łeb %.0f cm w górę, potem zamknięty (%.0f° → %.0f°)" % ["poszczekiwanie" if cry == "yap" else "skowyt", int(st.n), float(st.min), 100.0 * float(st.up), after, float(e.get("_jaw"))])
		e.free()
