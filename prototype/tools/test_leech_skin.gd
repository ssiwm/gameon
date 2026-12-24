extends SceneTree
## Skóra Pijawki (`leech_skin.gd`, raport Pijawka-AAA, Etap 4): rozdarcia faz, rany od pocisków i woda ściekająca po wynurzeniu w widoku 3D.
##
##   godot --headless --path prototype -s tools/test_leech_skin.gd     → ostatni wiersz: [LEECH-SKIN] PASS / FAIL
##
## Faza 1 bez ran, w fazie 2 trzy rozdarcia, w fazie 3 siedem, a pierwsze się pogłębiają; otwierają się raz i raz dają krew. Dołączający w fazie 3 widzi te
## same rany w tych samych miejscach od pierwszej paczki, bez krwi; tak samo, gdy faza zmieni się pod wodą albo poza kadrem. Rany leżą na skórze w
## wynurzeniu, pluciu, chwycie, na trafienie i na zwłokach; w obu zwrotach widać ich od kamery tyle samo, na każdym boku inne, a shader dostaje tylko te zwrócone ku niej. Pociski dokładają najwyżej dwie, w rozdarcie żadnej. Restart
## i ożywienie czyszczą. Jeden shader na całą walkę. Świeżo wynurzona ocieka, potem przesycha. Śluz, płyty i zęby mają osobny połysk, a Żyła i inni
## wrogowie skóry Pijawki nie dostają.
const Enemy := preload("res://scripts/enemy3d.gd")
const LeechSkin := preload("res://scripts/leech_skin.gd")
const BodyWounds := preload("res://scripts/body_wounds.gd")
const DT := 1.0 / 60.0
const OFF := 0.02                 ## m: najdalej od środka rozdarcia do najbliższego wierzchołka skóry (promień rozdarcia 0,28–0,40 m)
const SHOT_AT := 0.15             ## m: rana od pocisku leży na skórze najwyżej tyle od miejsca, w które trafiła kula

var _fails := 0
var _frames := 0
var _p := PackedVector3Array()
var _bones := PackedInt32Array()
var _w := PackedFloat32Array()

func _ok(cond: bool, msg: String) -> void:
	print("[LEECH-SKIN] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false
	_stages()
	_joined()
	_shots()
	_barrage()
	_poses()
	_water()
	_flow()
	_asleep()
	_turn()
	_rim()
	_look()
	_cost()
	print("[LEECH-SKIN] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)
	return true

func _make() -> Enemy:
	var e := Enemy.new()
	root.add_child(e)
	e.life_seed = 11
	if not e.setup("leech"):
		_ok(false, "model Pijawki się wczytuje")
	e.position = Vector3(1.0, -2.0, 0.3)
	return e

func _step(e: Enemy, over := {}, secs := 0.0, anim := "idle", flip := false) -> void:
	var info := {"kind": "leech", "alive": true, "winding": false, "sp": 0, "flash": false, "hit_seq": 0, "hit_at": Vector2.ZERO, "hp_frac": 1.0, "phase": 1,
		"hidden": false, "asleep": false, "fury": false, "skin": Color.WHITE, "aim": Vector2.INF, "room": Vector2(-600.0, 600.0)}
	info.merge(over, true)
	for i in maxi(1, int(round(secs / DT))):
		e.motion_context(info)
		e.track_hits(info)
		if not bool(info["hidden"]):                # pod taflą widok chowa model i go nie pozuje (view3d.gd)
			e.pose(DT, anim, flip, Color.WHITE)

func _par(e: Enemy, name: String) -> Variant:
	return (e._mats[0] as ShaderMaterial).get_shader_parameter(name)

func _n(e: Enemy) -> int:
	var v: Variant = _par(e, "pin_n")
	return 0 if v == null else int(v)

func _at(e: Enemy, i: int) -> Vector3:
	var v: Vector4 = (_par(e, "pin_at") as PackedVector4Array)[i]
	return Vector3(v.x, v.y, v.z)

func _r(e: Enemy, i: int) -> float:
	return (_par(e, "pin_at") as PackedVector4Array)[i].w

func _stages() -> void:
	var e := _make()
	_step(e, {"hidden": true}, 0.3)
	_step(e, {}, 0.8)
	var code := (e._mats[0] as ShaderMaterial).shader
	_ok(_n(e) == 0 and e.take_leech_opened().is_empty(), "w fazie 1 bez ran")
	_step(e, {"phase": 2, "hp_frac": 0.66})
	var first := _r(e, 0)
	var opened: Array = e.take_leech_opened()
	_ok(_n(e) == 3 and opened.size() == 3 and e.take_leech_opened().is_empty(), "faza 2: trzy rozdarcia, każde krwawi raz (%d, %d)" % [_n(e), opened.size()])
	_step(e, {"phase": 2, "hp_frac": 0.66}, 2.5)
	var grown := _r(e, 0)
	var first_w: Dictionary = (e._pins as LeechSkin)._fixed[0]
	var own := float(first_w["r"])                                  # sam promień rany; `_r` rośnie też z ubytkiem zdrowia
	var run: float = (_par(e, "pin_down") as PackedVector4Array)[0].w
	_ok(first < grown * 0.6 and run > 1.0, "rana otwiera się (%.2f → %.2f m), a strużka spływa (%.1f promienia)" % [first, grown, run])
	_step(e, {"phase": 3, "hp_frac": 0.33})
	opened = e.take_leech_opened()
	_step(e, {"phase": 3, "hp_frac": 0.33}, 2.5)
	_ok(_n(e) == 7 and opened.size() == 4 and _r(e, 0) > grown * 1.05 and float(first_w["r"]) > own * 1.03,
		"faza 3: siedem ran, cztery nowe, pierwsze głębsze (%.2f → %.2f m, sam promień ×%.2f)" % [grown, _r(e, 0), float(first_w["r"]) / own])
	_ok((e._mats[0] as ShaderMaterial).shader == code, "jeden shader na wszystkie fazy")
	_step(e, {"phase": 1, "hidden": true})
	_ok(_n(e) == 0, "restart walki: bez ran")
	_step(e, {"phase": 3}, 0.5)
	e.die()
	_step(e, {"phase": 3, "alive": false}, 1.0, "death")
	_ok(_n(e) == 7, "rany zostają na zabitej (%d)" % _n(e))
	e.revive()
	_ok(_n(e) == 0, "po ożywieniu bez ran")
	e.queue_free()

## Dołączający w fazie 3 (cała pod wodą, jak przy pierwszej paczce) i faza zmieniona pod wodą albo poza kadrem: gotowe rany bez krwi, te same miejsca.
func _joined() -> void:
	var live := _make()
	_step(live, {}, 0.5)
	_step(live, {"phase": 2}, 3.0)
	_step(live, {"phase": 3}, 4.0)
	for how in ["pierwsza paczka", "pierwsza paczka w wynurzeniu", "pod wodą", "poza kadrem"]:
		var e := _make()
		if how.begins_with("pierwsza paczka"):
			_step(e, {"hidden": true, "asleep": true}, 0.5)               # węzeł czeka na serwer w stanie domyślnym: śpi pod wodą
		else:
			_step(e, {}, 0.5)
		if how == "poza kadrem":
			e.skip_skeleton = true
			_step(e, {"phase": 3}, 0.1)
			e.skip_skeleton = false
		elif how != "pierwsza paczka w wynurzeniu":
			_step(e, {"phase": 3, "hidden": true}, 0.1)
		_step(e, {"phase": 3})
		var blood := e.take_leech_opened().size()
		var far := 0.0 if _n(e) == 7 else INF
		for i in mini(_n(e), 7):
			var a: Dictionary = (live._pins as LeechSkin)._fixed[i]
			var b: Dictionary = (e._pins as LeechSkin)._fixed[i]
			far = maxf(far, (a["at"] as Vector3).distance_to(b["at"]) if a["bone"] == b["bone"] else INF)
			far = maxf(far, absf(float(a["r"]) - float(b["r"])) + absf(float(a["run"]) - float(b["run"])))
		_ok(blood == 0 and far < 0.001, "faza 3 bez świadka (%s): te same gotowe rany, bez krwi (różnica %.4f, krew z %d)" % [how, far, blood])
		e.queue_free()
	live.queue_free()

func _shots() -> void:
	var e := _make()
	_step(e, {}, 0.8)
	var seq := 0
	for at in [Vector2(4.0, -20.0), Vector2(-6.0, -34.0), Vector2(2.0, -44.0), Vector2(-2.0, -12.0)]:
		seq += 1
		_step(e, {"hit_seq": seq, "hit_at": at})
	_ok(_n(e) == LeechSkin.SHOTS, "cztery trafienia pociskiem: %d małe rany" % _n(e))
	var far := 0.0
	for b in ["spine_03", "spine_06", "spine_09"]:                  # kula 5 cm przed skórą, na wysokości trzech kości
		(e._pins as LeechSkin)._list.clear()
		var bone := e._sk.find_bone(b)
		var o := (e._sk.global_transform * e._sk.get_bone_global_pose(bone)).origin
		var p := Vector3.INF
		for v in _skin(e):
			if Vector2(v.x - o.x, v.y - o.y).length() < 0.3 and (not p.is_finite() or v.z > p.z):
				p = v
		(e._pins as LeechSkin).hit(e._sk, bone, p + Vector3(0.0, 0.0, 0.05), Vector3.BACK, 0.1, 1.0, 1.0)
		far = maxf(far, (e._pins as LeechSkin)._where(e._sk, (e._pins as LeechSkin)._list[0]).distance_to(p))
	_ok(far > 0.0 and far < SHOT_AT, "rana od pocisku jest tam, gdzie trafiła kula (najdalej %.2f m)" % far)
	(e._pins as LeechSkin)._list.clear()
	for at in [Vector2(4.0, -20.0), Vector2(-6.0, -34.0)]:
		seq += 1
		_step(e, {"hit_seq": seq, "hit_at": at})
	_step(e, {"hit_seq": seq, "phase": 2}, 1.0)
	var fixed: Dictionary = (e._pins as LeechSkin)._fixed[0]
	var r0 := float(fixed["r"])
	var n := _n(e)
	var kept := (e._pins as LeechSkin)._list.duplicate()
	(e._pins as LeechSkin)._list.clear()                            # pełna lista podmieniłaby starą ranę i liczba by się nie zmieniła
	(e._pins as LeechSkin).hit(e._sk, int(fixed["bone"]), _at(e, 0), Vector3.BACK, 0.1, 1.0, 1.0)
	var more := (e._pins as LeechSkin)._list.size()
	(e._pins as LeechSkin)._list.assign(kept)
	_ok(n == 5 and more == 0 and is_equal_approx(float(fixed["r"]), r0), "pocisk w rozdarcie niczego nie zmienia (nowych ran %d)" % more)
	_step(e, {"hit_seq": seq, "phase": 3}, 0.2)
	_ok(_n(e) == 7 + LeechSkin.SHOTS and _n(e) <= LeechSkin.SLOTS and (_par(e, "pin_at") as PackedVector4Array).size() == LeechSkin.SLOTS and (_par(e, "pin_cut") as PackedVector4Array).size() == LeechSkin.SLOTS,
		"rozdarcia i rany od pocisków mieszczą się w shaderze (%d z %d)" % [_n(e), LeechSkin.SLOTS])
	e.queue_free()

## Długi ostrzał w fazie 1: dalej dwie małe rany, a strużki z nich mają koniec (po 60 trafieniach sięgały 4 m, dalej niż ciało).
func _barrage() -> void:
	var e := _make()
	_step(e, {}, 0.8)
	for i in 60:
		_step(e, {"hit_seq": i + 1, "hit_at": Vector2(4.0 - 3.0 * float(i % 4), -14.0 - 8.0 * float(i % 5))}, 0.3)
	var long := 0.0
	for i in _n(e):
		long = maxf(long, (_par(e, "pin_down") as PackedVector4Array)[i].w * _r(e, i))
	_ok(e.wounds_added > 30 and _n(e) == LeechSkin.SHOTS and long > 0.1 and long < 1.0, "długi ostrzał (%d trafień z raną): %d rany, najdłuższa strużka %.2f m" % [e.wounds_added, _n(e), long])
	e.queue_free()

func _skin(e: Enemy) -> PackedVector3Array:
	if _p.is_empty():
		var a := e._mesh.mesh.surface_get_arrays(0)
		_p = a[Mesh.ARRAY_VERTEX]
		_bones = a[Mesh.ARRAY_BONES]
		_w = a[Mesh.ARRAY_WEIGHTS]
	var skin := e._mesh.skin
	var m: Array[Transform3D] = []
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		if bone < 0:
			bone = e._sk.find_bone(skin.get_bind_name(b))
		m.append(e._sk.global_transform * e._sk.get_bone_global_pose(bone) * skin.get_bind_pose(b))
	@warning_ignore("integer_division")
	var per := _bones.size() / _p.size()
	var out := PackedVector3Array()
	out.resize(_p.size())
	for i in _p.size():
		var q := Vector3.ZERO
		for j in range(i * per, i * per + per):
			if _w[j] > 0.0:
				q += (m[_bones[j]] * _p[i]) * _w[j]
		out[i] = q
	return out

func _off(skin: PackedVector3Array, p: Vector3) -> float:
	var best := INF
	for v in skin:
		best = minf(best, v.distance_squared_to(p))
	return sqrt(best)

func _poses() -> void:
	var e := _make()
	_step(e, {}, 0.8)
	_step(e, {"hit_seq": 1, "hit_at": Vector2(2.0, -30.0)})
	_step(e, {"hit_seq": 1, "phase": 3}, 1.0)
	var worst := 0.0
	var shot := 0.0
	var seen := {false: 0, true: 0}               # zwrot → rozdarcia zwrócone wyraźnie ku kamerze w spoczynku…
	var sides := {false: [], true: []}            # …i które to są
	var most := 0
	var where := ""
	for flip in [false, true]:
		for c: Array in [["spoczynek", "idle", {}], ["zasadzka", "strike", {"aim": Vector2(20.0, 0.0)}], ["plucie", "spit", {}], ["chwyt", "grab", {"aim": Vector2(16.0, 0.0)}],
				["trafienie", "idle", {"hit_seq": 2, "hit_at": Vector2(200.0, -30.0)}], ["śmierć", "death", {"alive": false}]]:
			var over: Dictionary = (c[2] as Dictionary).duplicate()
			over.merge({"phase": 3, "hit_seq": 1})
			if c[1] == "death":
				e.die()
			for part in 3:
				_step(e, over, 0.15, c[1], flip)
				var skin := _skin(e)
				var fixed := _n(e) - (e._pins as LeechSkin)._list.size()
				most = maxi(most, fixed)
				for i in _n(e):
					var d := _off(skin, _at(e, i))
					if i < fixed and d > worst:
						worst = d
						where = "%s, rana %d" % [c[0], i]
					elif i >= fixed:
						shot = maxf(shot, d)
				if c[0] == "spoczynek" and part == 2:
					for w: Dictionary in (e._pins as LeechSkin)._shown(e._sk).slice(0, fixed):
						if (e._pins as LeechSkin)._out_z(e._sk, w) > 0.15:
							seen[flip] += 1
							(sides[flip] as Array).append(w["at"])
		e.revive()
		_step(e, {}, 0.5)
		_step(e, {"hit_seq": 1, "phase": 3}, 0.5)
	_ok(worst < OFF and shot < OFF, "rany leżą na skórze w każdej pozie (rozdarcie najdalej %.3f m: %s; od pocisku %.3f m)" % [worst, where, shot])
	var same := (sides[false] as Array).filter(func(at: Vector3) -> bool: return at in (sides[true] as Array)).size()
	_ok(int(seen[false]) >= 6 and int(seen[true]) >= 6 and same == 0 and most <= LeechSkin.SLOTS - LeechSkin.SHOTS,
		"w spoczynku od kamery widać %d rozdarć w prawo i %d w lewo, na każdym boku inne (wspólnych %d), a w obrocie naraz najwyżej %d" % [seen[false], seen[true], same, most])
	e.queue_free()

func _water() -> void:
	var e := _make()
	_step(e, {"hidden": true}, 0.2)
	_step(e, {}, 0.1)
	var fresh := float(_par(e, "runoff"))
	var wet := float(_par(e, "wet"))
	_step(e, {}, LeechSkin.SOAK_T + 0.5)
	_ok(fresh > 0.9 and is_equal_approx(wet, lerpf(LeechSkin.DRY, 1.0, fresh)) and float(_par(e, "runoff")) == 0.0 and is_equal_approx(float(_par(e, "wet")), LeechSkin.DRY),
		"świeżo wynurzona ocieka (%.2f), po %.0f s zostaje sam śluz (warstwa wody %.2f → %.2f)" % [fresh, LeechSkin.SOAK_T, wet, float(_par(e, "wet"))])
	_step(e, {"hidden": true})
	_step(e, {})
	_ok(float(_par(e, "runoff")) > 0.9, "po następnym nurkowaniu znowu mokra")
	e.queue_free()

## Drugie UV modelu: kierunek = kąt wokół kręgosłupa, długość = 2 + metry wzdłuż niego. Bez niego strużki nie mają drogi po skórze.
func _flow() -> void:
	var e := _make()
	var arr := e._mesh.mesh.surface_get_arrays(0)
	var a := (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var raw: Variant = arr[Mesh.ARRAY_TEX_UV2]
	var uv2: PackedVector2Array = raw if raw != null else PackedVector2Array()
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var low := 0.0
	var high := INF
	var turned := 0
	var ring := 0
	for i in uv2.size():
		var h := uv2[i].length() - 2.0
		if pos[i].y > 4.9:
			high = minf(high, h)                              # łeb jest na końcu drogi, podstawa na początku
		elif pos[i].x > 1.6 and pos[i].y < 1.2:
			low = maxf(low, h)
		if pos[i].y > 2.3 and pos[i].y < 2.7 and absf(pos[i].z) > 0.5:
			ring += 1
			turned += int(signf(uv2[i].y) == signf(pos[i].z))      # bok ciała po tej samej stronie w UV
	_ok(uv2.size() == a and high > low + 3.0 and ring > 50 and turned == ring, "drugie UV modelu prowadzi wodę wzdłuż ciała (podstawa do %.1f m, łeb od %.1f m, boki %d z %d)" % [low, high, turned, ring])
	e.queue_free()

## Rany od pocisków też znikają przed nową próbą, także gdy faza się nie zmieniła.
func _asleep() -> void:
	var e := _make()
	_step(e, {}, 0.5)
	_step(e, {"hit_seq": 1}, 0.2)
	var had := (e._pins as LeechSkin)._list.size()
	_step(e, {"hit_seq": 1, "hidden": true, "asleep": true}, 0.1)
	_step(e, {"hit_seq": 1}, 0.1)
	_ok(had == 1 and _n(e) == 0, "porażka w fazie 1: nowa próba bez ran od pocisków (było %d, jest %d)" % [had, _n(e)])
	e.queue_free()

## Obrót przez kamerę w fazie 3: widać wtedy rozdarcia z obu boków. Każde zwrócone ku kamerze jest narysowane w całości, w każdej klatce.
func _turn() -> void:
	for anim: String in ["idle", "grab"]:
		var e := _make()
		var pins := e._pins as LeechSkin
		_step(e, {"phase": 3, "hidden": true}, 0.1)
		_step(e, {"phase": 3}, 0.6, anim)
		var weak := 1.0
		var most := 0
		for i in 240:
			_step(e, {"phase": 3}, 0.0, anim, (i / 60) % 2 == 0)
			var at: PackedVector4Array = _par(e, "pin_at")
			var out: PackedVector4Array = _par(e, "pin_out")
			most = maxi(most, _n(e))
			for w: Dictionary in pins._fixed.filter(func(w: Dictionary) -> bool: return pins._out_z(e._sk, w) > 0.0):
				var here := pins._where(e._sk, w)
				var k := 0.0
				for j in _n(e):
					if Vector3(at[j].x, at[j].y, at[j].z).distance_to(here) < 0.01:
						k = maxf(k, out[j].w)
				weak = minf(weak, k)
		_ok(weak > 0.99 and most <= LeechSkin.SLOTS, "obrót w fazie 3 (%s): każde rozdarcie zwrócone ku kamerze jest widoczne (najsłabsze %.2f, naraz %d)" % [anim, weak, most])
		e.queue_free()

## Obwódka furii idzie za obrysem ciała: kierunek „na zewnątrz”, który liczy z niej shader (`rim_*` i drugie UV), zgadza się z osią ciała w każdej pozie.
func _rim() -> void:
	var worst := 1.0
	var where := ""
	for flip in [false, true]:
		for anim: String in ["idle", "strike", "grab"]:
			var e := _make()
			_step(e, {"phase": 3, "fury": true, "aim": Vector2(18.0, 0.0)}, 0.6, anim, flip)
			var front: PackedVector3Array = _par(e, "rim_front")
			var side: PackedVector3Array = _par(e, "rim_side")
			var gap := float(_par(e, "rim_step"))
			var uv2: PackedVector2Array = e._mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
			var axis := e.body_axis()
			var skin := _skin(e)
			var good := 0
			var all := 0
			for i in range(0, skin.size(), 5):
				var h := uv2[i].length() - 2.0
				if h < 0.3 or h > gap * float(front.size() - 1) or float(_par(e, "flare")) <= 0.0:
					continue                                             # paszcza: przy końcu osi kierunek nic nie znaczy
				var near := Vector3.INF
				var along := Vector3.UP
				for k in axis.size() - 1:
					var q := Geometry3D.get_closest_point_to_segment(skin[i], axis[k], axis[k + 1])
					if q.distance_squared_to(skin[i]) < near.distance_squared_to(skin[i]):
						near = q
						along = (axis[k + 1] - axis[k]).normalized()
				var out := (skin[i] - near).slide(along)
				if out.length() < 0.15:
					continue
				var at := h / gap
				var k := mini(int(at), front.size() - 2)
				var dir := front[k].lerp(front[k + 1], at - float(k)) * uv2[i].x + side[k].lerp(side[k + 1], at - float(k)) * uv2[i].y
				all += 1
				good += int(dir.normalized().dot(out.normalized()) > 0.8)
			var share := float(good) / float(maxi(all, 1)) if all > 1000 else 0.0
			if share < worst:
				worst = share
				where = "%s, %s" % [anim, "w lewo" if flip else "w prawo"]
			if anim == "idle" and not flip:
				_step(e, {"phase": 3}, 0.1)
				_ok(float(_par(e, "flare")) == 0.0, "bez furii obwódki nie ma")
			e.queue_free()
	_ok(worst > 0.9, "obwódka furii zna obrys ciała w każdej pozie: kierunek zgodny dla %.0f%% skóry (najgorzej: %s)" % [worst * 100.0, where])

func _look() -> void:
	var e := _make()
	var code := (e._mats[0] as ShaderMaterial).shader.code
	_ok(code.contains("pin_cut[%d]" % LeechSkin.SLOTS) and code.contains("runoff_t") and code.contains("length(UV2)") and code.contains("v_coat = o.b") and not code.contains("//VERTEX") and not code.contains("//VARYROUGH"),
		"kod skóry złożony w całości")
	_ok(RegEx.create_from_string("flare \\* pow\\(1\\.0 - abs\\(dot\\(normalize\\(v_out[^;]*, VIEW\\)\\), [^;]*\\(1\\.0 - tail\\);").search(code) != null and not code.contains(Enemy.FLARE_EDGE),
		"obwódka furii liczy się od osi ciała, a nie z samych normalnych, więc nie rysuje płyt i fałd; na ogonie jej nie ma")
	var marks := e._death_meshes.map(func(m: MeshInstance3D) -> float: return float(m.get_instance_shader_parameter("tail")) if m != e._mesh else -1.0)
	_ok(marks.count(1.0) == 1 and float(e._mesh.get_instance_shader_parameter("tail")) == 0.0, "ogon ma własną, matową skórę, a korpus nie (%s)" % [marks])
	_ok(is_zero_approx(float(_par(e, "metallic_factor"))) and is_zero_approx(float(_par(e, "eye_glow"))), "maska wody nie jest metalem, a tekstura nie świeci")
	var img := (_par(e, "orm_tex") as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	var gloss := {"wet": [], "dry": []}
	for y in range(0, img.get_height(), 16):
		for x in range(0, img.get_width(), 16):
			var c := img.get_pixel(x, y)
			if c.b > 0.7:
				(gloss["wet"] as Array).append(c.g)
			elif c.b < 0.25:
				(gloss["dry"] as Array).append(c.g)
	for k: String in gloss:
		(gloss[k] as Array).sort()
	var slime: float = gloss["wet"][int(gloss["wet"].size() * 0.5)]
	var plate: float = gloss["dry"][int(gloss["dry"].size() * 0.5)]
	_ok(plate - slime > 0.18, "śluz gładki, płyty matowe (chropowatość %.2f i %.2f)" % [slime, plate])
	var tooth := _teeth(e, img)
	_ok(tooth - slime >= 0.2, "zęby matowe, śluz gładki: różnica co najmniej 0,2 (chropowatość %.2f i %.2f)" % [tooth, slime])
	e.queue_free()
	for kind in ["trzosek", "vein", "stalker", "wolek"]:
		var o := Enemy.new()
		root.add_child(o)
		var built := o.setup(kind)
		var c := (o._mats[0] as ShaderMaterial).shader.code
		_ok(built and not (o._pins is LeechSkin) and not c.contains("runoff") and not c.contains("pin_cut") and (kind == "vein" or o._pins == null or o._pins.slots() == BodyWounds.MAX), kind + " bez zmian")
		o.queue_free()

## Mediana chropowatości zębów: jasne i blade (ani czerwone dziąsła, ani żółte płyty) wierzchołki paszczy.
func _teeth(e: Enemy, orm: Image) -> float:
	var arr := e._mesh.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var alb := (_par(e, "albedo_tex") as Texture2D).get_image()
	if alb.is_compressed():
		alb.decompress()
	var out: Array[float] = []
	for i in pos.size():
		if pos[i].x < 0.3 or pos[i].y < 3.4:
			continue
		var at := uv[i].posmod(1.0)
		var c := alb.get_pixelv(Vector2i(at * Vector2(alb.get_size()))).srgb_to_linear()
		if c.get_luminance() > 0.16 and c.g > c.r * 0.6 and c.g < c.r * 1.02 and c.b > c.r * 0.25:
			out.append(orm.get_pixelv(Vector2i(at * Vector2(orm.get_size()))).g)
	out.sort()
	return out[out.size() / 2] if out.size() > 100 else 0.0

func _cost() -> void:
	var e := _make()
	_step(e, {}, 0.2)
	_step(e, {"phase": 3}, 1.0)
	var best := INF
	for r in 5:
		var t := Time.get_ticks_usec()
		for i in 100:
			(e._pins as LeechSkin).live(DT, e._mats, 3, false)
			e._pins_update(DT)
		best = minf(best, (Time.get_ticks_usec() - t) / 100000.0)
	var pins := e._pins as LeechSkin
	var bone := e._sk.find_bone("spine_06")
	var shot := INF
	for r in 5:
		pins._list.clear()
		var t := Time.get_ticks_usec()
		pins.hit(e._sk, bone, _at(e, 0) + Vector3(0.0, 0.6, 0.0), Vector3.BACK, 0.1, 1.0, 1.0)
		shot = minf(shot, (Time.get_ticks_usec() - t) / 1000.0)
	_ok(best < 0.3 and shot < 3.0, "koszt skóry w klatce %.3f ms, nowa rana od pocisku (najwyżej dwie na walkę) %.2f ms" % [best, shot])
	e.queue_free()
