extends SceneTree
## Test proporcji świata: postać 1,8 m (22 px świata, 1 px = 0,082 m) kontra hitboxy, meble i znajdźki.
## (1) ciało gracza ma wysokość modelu postaci, (2) strefa trafień każdego wroga ma wysokość jego modelu (enemy3d.gd SPEC „fit"),
## (3) przedmioty w skali widoku 3D (view3d.gd ITEM_SCALE) mieszczą się w naturalnych wymiarach — meble jak prawdziwe, znajdźki najwyżej ok. 2×,
## (4) promień w głowę wysokiego wroga trafia jego strefę trafień, a przebicie nie liczy go dwa razy, (5) gablota na broń mieści broń w rzędach,
## (6) postacie MPFB (art/char3d/mpfb) mają proporcje dorosłego człowieka,
## (7) sprężyny ekwipunku (ANIM_QUALITY_PLAN.md A5 pkt 2, char3d.gd `_add_gear_springs`): maska scava, torba i stetoskop medyka w biegu,
##     hamowaniu, skoku i zwrocie — koniec łańcucha najwyżej 2 cm głębiej w stronę osi tułowia (pion kości rodzica) niż w spoczynku,
##     element się rusza, po postoju się uspokaja; w niskiej jakości i poza ekranem bez symulacji.
## godot --headless --path prototype -s tools/test_proportions.gd      → ma wypisać PASS
const PX := 1.8 / 22.0
const Char3D := preload("res://scripts/char3d.gd")
## Skrypty wrogów i widoku używają autoloadów, więc ładujemy je dopiero po pierwszej klatce (preload w skrypcie `-s` się nie kompiluje).
var Enemy: GDScript
var Enemy3D: GDScript
var Stalker: GDScript
var View3D: GDScript
var Hub3D: GDScript
var _frames := 0
## przedmiot → [wymiar: "h" wysokość / "max" najdłuższy bok, górna granica w m]
const LIMITS := {
	"table": ["h", 1.25], "chair": ["h", 1.0], "stool": ["h", 0.7], "cot": ["max", 2.0], "workshop": ["h", 1.45], "locker": ["h", 1.95],
	"shelf": ["h", 2.0], "radio_set": ["h", 1.25], "lamp": ["h", 0.55], "strongbox": ["h", 0.6], "strongbox_open": ["h", 1.1],
	"frag": ["max", 0.25], "smoke": ["max", 0.35], "phos": ["max", 0.35], "flare": ["max", 0.55], "mine": ["max", 0.55], "ammo": ["max", 0.55],
	"medkit": ["max", 0.75], "dressing": ["max", 0.8], "charge": ["max", 0.5], "defib": ["max", 0.6], "scanner": ["max", 0.6], "tag": ["max", 0.45], "padlock": ["max", 0.25],
	"battery": ["max", 0.22],          # płaska bateria 4,5 V: 6,7 cm z blaszkami ok. 9 cm
	"charger": ["h", 0.75],            # ładowarka / prostownik z rączką (BATTERY_PLAN.md B3)
}
var _fail := 0

func _check(ok: bool, msg: String) -> void:
	print(("ok    " if ok else "FAIL  ") + msg)
	if not ok:
		_fail += 1

## Oparcie modelu: szerokość i głębia wierzchołków do 1 cm nad najniższym punktem (x, z) i wysokość spodu (y) [jednostki modelu].
func _foot(path: String) -> Vector3:
	var inst: Node = (load(path) as PackedScene).instantiate()
	var pts := PackedVector3Array()
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var p: Node = mi
		while p != inst:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		for v in mi.mesh.get_faces():
			pts.append(xf * v)
	inst.free()
	var lo := INF
	for v in pts:
		lo = minf(lo, v.y)
	var box := AABB()
	var first := true
	for v in pts:
		if v.y > lo + 0.01 / PX:
			continue
		box = AABB(v, Vector3.ZERO) if first else box.expand(v)
		first = false
	return Vector3(box.size.x, lo, box.size.z)

func _size(path: String) -> Vector3:
	return _box(path).size

func _box(path: String) -> AABB:
	var inst: Node = (load(path) as PackedScene).instantiate()
	var acc := AABB()
	var first := true
	for m in inst.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var xf := Transform3D.IDENTITY
		var p: Node = mi
		while p != inst:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var a := xf * mi.mesh.get_aabb()
		acc = a if first else acc.merge(a)
		first = false
	inst.free()
	return acc

var _dummy: Node2D
var _hc: Node2D                              ## postać 3D do sprawdzenia dłoni (_hands)

func _process(_d: float) -> bool:
	_frames += 1
	if _frames == 2:
		Enemy = load("res://scripts/enemy.gd")
		Enemy3D = load("res://scripts/enemy3d.gd")
		Stalker = load("res://scripts/stalker.gd")
		View3D = load("res://scripts/view3d.gd")
		Hub3D = load("res://scripts/view3d_hub.gd")
		_run()
		# wróg na próbę: Ślepiec (ciało ruchu 17 px, model i strefa trafień 27 px) daleko od reszty świata
		_dummy = (load("res://scenes/enemy.tscn") as PackedScene).instantiate()
		_dummy.set("kind", "slepiec")
		_dummy.position = Vector2(5000.0, 5000.0)
		root.add_child(_dummy)
		_hc = Char3D.new()
		root.add_child(_hc)
		_hc.setup("male_scav", "m83")
	elif _frames == 8:
		_hands()
		_rays()
		_springs_start()
	elif _frames > 8 and _spring_t < SPRING_SEQ.size():
		_springs_step()
	elif _frames > 8:
		_springs_end()
		print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
		quit(0 if _fail == 0 else 1)
		return true
	return false

## (7) sprężyny ekwipunku: przebieg [stan, prędkość px/s, strona, klatki] jak w grze (symulacja liczy przy aktualizacji szkieletu, klatka po klatce);
## pozę po modyfikatorach daje tylko `skeleton_updated` (ostatni w klatce idzie do renderu).
const SPRING_SEQ := [["idle", 0.0, 1.0, 40], ["run", 95.0, 1.0, 70], ["idle", 0.0, 1.0, 30], ["jump", 0.0, 1.0, 18], ["fall", 0.0, 1.0, 10],
	["idle", 0.0, 1.0, 30], ["run", 95.0, -1.0, 50], ["idle", 0.0, -1.0, 150]]
const SPRING_DEPTH := 0.02                   ## m: koniec łańcucha najwyżej tyle głębiej w stronę osi tułowia niż w spoczynku
const SPRING_MOVE := 2.0                     ## °: element musi się wychylić co najmniej tyle (inaczej sprężyna nic nie robi)
const SPRING_SETTLE := 1.0                   ## °: zmiana kierunku w ostatnich 0,5 s postoju
var _spring_t := 0                           ## klatka przebiegu
var _spring_chars: Array = []                ## [postać, [[kość, rodzic, r spoczynku, długość, kierunek spoczynku]], wygląd]
var _spring_now := {}                        ## "wygląd/kość" → [koniec łańcucha w układzie rodzica, kierunek]
var _spring_depth := {}
var _spring_swing := {}
var _spring_still := {}
var _spring_drift := {}

func _spring_end_of(sk: Skeleton3D, b: int, par: int, length: float) -> Array:
	var g := sk.get_bone_global_pose(b)
	var pg := sk.get_bone_global_pose(par)
	var dir := g.basis.y.normalized()
	return [pg.affine_inverse() * (g.origin + dir * length), (pg.basis.inverse() * dir).normalized()]

func _springs_start() -> void:
	# niska jakość: bez symulacji
	Char3D.gear_spring = false
	var lq: Node2D = Char3D.new()
	root.add_child(lq)
	lq.setup("male_scav", "m83")
	_check(lq.get("_gear_sim") == null, "sprężyny ekwipunku: w niskiej jakości bez symulacji")
	lq.free()
	Char3D.gear_spring = true
	for look in ["male_scav", "female_scav", "male_medic", "female_medic", "male_hazmat"]:
		var c: Node2D = Char3D.new()
		c.position = Vector2(200.0 * _spring_chars.size(), 0.0)
		root.add_child(c)
		c.setup(look, "m83")
		c._set_on_screen(true)
		var sk: Skeleton3D = c._sk
		var bones: Array = []
		for n: String in Char3D.GEAR_SPRINGS:
			var b := sk.find_bone(n)
			if b < 0:
				continue
			var par := sk.get_bone_parent(b)
			var length := float(Char3D.GEAR_SPRINGS[n][3])
			var rest := (sk.get_bone_global_rest(par).affine_inverse() * sk.get_bone_global_rest(b))
			var end: Vector3 = rest * Vector3(0.0, length, 0.0)
			bones.append([b, par, Vector2(end.x, end.z).length(), length, (rest.basis.y).normalized(), n])
			var key := "%s/%s" % [look, n]
			_spring_depth[key] = 0.0
			_spring_swing[key] = 0.0
			_spring_drift[key] = 0.0
		var want: int = {"male_scav": 1, "female_scav": 1, "male_medic": 2, "female_medic": 2, "male_hazmat": 0}[look]
		_check(bones.size() == want and (want == 0) == (c.get("_gear_sim") == null),
				"%s: kości sprężyn ekwipunku %s (%d, oczekiwane %d)" % [look, ", ".join(bones.map(func(x): return x[5])), bones.size(), want])
		sk.skeleton_updated.connect(_spring_capture.bind(look, sk, bones))
		_spring_chars.append([c, bones, look])
	var off: Node2D = _spring_chars[0][0]
	off._set_on_screen(false)
	_check(not (off.get("_gear_sim") as SpringBoneSimulator3D).active, "sprężyny ekwipunku: poza ekranem wyłączone")
	off._set_on_screen(true)

func _spring_capture(look: String, sk: Skeleton3D, bones: Array) -> void:
	for e in bones:
		_spring_now["%s/%s" % [look, e[5]]] = _spring_end_of(sk, e[0], e[1], e[3])

func _springs_step() -> void:
	var f := _spring_t
	var seg := 0
	var acc := 0
	for i in SPRING_SEQ.size():
		acc += int(SPRING_SEQ[i][3])
		if f < acc:
			seg = i
			break
	var st: Array = SPRING_SEQ[seg]
	for ch in _spring_chars:
		(ch[0] as Node2D).update(1.0 / 60.0, st[0], st[2], Vector2(st[2], 0.0), st[1])
	# klatka po poprzedniej aktualizacji szkieletu: pomiar z ostatniego `skeleton_updated`
	var total := 0
	for x in SPRING_SEQ:
		total += int(x[3])
	for ch in _spring_chars:
		for e in ch[1]:
			var key := "%s/%s" % [ch[2], e[5]]
			if not _spring_now.has(key):
				continue
			var now: Array = _spring_now[key]
			var end: Vector3 = now[0]
			_spring_depth[key] = maxf(float(_spring_depth[key]), float(e[2]) - Vector2(end.x, end.z).length())
			_spring_swing[key] = maxf(float(_spring_swing[key]), rad_to_deg((now[1] as Vector3).angle_to(e[4])))
			if f == total - 30:
				_spring_still[key] = now[1]
			elif f > total - 30 and _spring_still.has(key):
				_spring_drift[key] = maxf(float(_spring_drift[key]), rad_to_deg((now[1] as Vector3).angle_to(_spring_still[key])))
	_spring_t += 1
	# `_spring_t` liczony co klatkę: koniec przebiegu, gdy minie suma klatek
	if _spring_t >= total:
		_spring_t = SPRING_SEQ.size()

func _springs_end() -> void:
	for key in _spring_depth:
		_check(float(_spring_depth[key]) <= SPRING_DEPTH,
				"%s: koniec łańcucha najwyżej %.1f cm głębiej w stronę tułowia niż w spoczynku (≤ %.0f cm)" % [key, float(_spring_depth[key]) * 100.0, SPRING_DEPTH * 100.0])
		_check(float(_spring_swing[key]) >= SPRING_MOVE, "%s: wychylenie w ruchu do %.1f° (≥ %.0f°)" % [key, float(_spring_swing[key]), SPRING_MOVE])
		_check(float(_spring_drift[key]) <= SPRING_SETTLE, "%s: po 2 s postoju zmiana %.2f° (≤ %.0f°)" % [key, float(_spring_drift[key]), SPRING_SETTLE])
	for ch in _spring_chars:
		(ch[0] as Node2D).queue_free()

## (5) dłonie z bronią: żaden wierzchołek dłoni, palców i rękawicy nie odstaje od kości dłoni dalej niż dłoń jest długa (rękawice MPFB miały w prawej
## rękawicy wierzchołki przypięte do obojczyka — w pozie z bronią rozciągały się w „pręty” do bioder; tools/glb_glove_weights.py), a palce dłoni na chwycie
## są zgięte (char3d.gd `_apply_fingers`; w spoczynku modelu są wyprostowane). Skinning liczony na CPU z wag siatki i póz kości.
func _hands() -> void:
	if _hc == null or not _hc.ready_ok:
		_check(false, "dłonie: brak postaci 3D")
		return
	_hc._set_on_screen(true)
	for look in ["male_scav", "female_scav", "male_hazmat", "female_hazmat", "male_medic", "female_medic"]:
		if not _hc.set_look(look):
			_check(false, "dłonie: brak modelu " + look)
			continue
		if look.ends_with("medic"):
			_medic_uniform(look)
			_medic_equipment(look)
		_skin(look)
		_shoulder_stock(look)
		for gun in ["m83", "spread12", "p64"]:
			_hc.set_gun(gun)
			for i in 40:
				_hc.update(1.0 / 60.0, "idle", 1.0, Vector2(1.0, -0.2).normalized(), 0.0)
			var sk: Skeleton3D = _hc._sk
			var worst := 0.0
			var worst_at := ""
			for n in _hc._char_node.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if mi.skin == null or mi.mesh == null:
					continue
				var xf := Char3D._xf_under(sk, _hc._char_node).affine_inverse() * Char3D._xf_under(mi, _hc._char_node)
				for si in mi.mesh.get_surface_count():
					var arr := mi.mesh.surface_get_arrays(si)
					if arr[Mesh.ARRAY_BONES] == null:
						continue
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
					var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
					var per := bs.size() / vs.size()
					for v in vs.size():
						var pos := Vector3.ZERO
						var top := -1
						var topw := 0.0
						for k in per:
							var w := ws[v * per + k]
							if w <= 0.0:
								continue
							var bone := mi.skin.get_bind_bone(bs[v * per + k])
							if bone < 0:
								bone = sk.find_bone(mi.skin.get_bind_name(bs[v * per + k]))
							pos += (sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bs[v * per + k]) * (xf * vs[v])) * w
							if w > topw:
								topw = w
								top = bone
						var bn := sk.get_bone_name(top)
						if not ("Hand" in bn):
							continue
						var side := "Left" if "Left" in bn else "Right"
						var d := pos.distance_to(sk.get_bone_global_pose(sk.find_bone("mixamorig_" + side + "Hand")).origin)
						if d > worst:
							worst = d
							worst_at = "%s/%s" % [mi.name, bn.trim_prefix("mixamorig_")]
			_check(worst <= 0.25, "%s + %s: wierzchołki dłoni najwyżej %.2f m od kości dłoni (≤ 0,25; najdalej %s)" % [look, gun, worst, worst_at])
			var idx: int = sk.find_bone("mixamorig_RightHandIndex1")
			if idx >= 0:
				var bend := rad_to_deg(sk.get_bone_rest(idx).basis.get_rotation_quaternion().angle_to(sk.get_bone_pose_rotation(idx)))
				_check(bend > 50.0, "%s + %s: palce prawej dłoni zgięte na chwycie (palec wskazujący %.0f°)" % [look, gun, bend])
		_pistol_support(look)

## Medycy muszą korzystać z dopasowanych ubrań, a relief i szorstkość muszą przetrwać import GLB i konwersję na shader gry.
## Skóra i twarz (CHARACTER_QUALITY_PLAN.md Q5): ciało z mapą normalnych i tekstury szorstkości 2048 px; żaden shader postaci nie ma
## rozpraszania podpowierzchniowego (FIRST_LAUNCH_PLAN.md E1: podwajało wczytywanie map); poza hazmatem (maska) rzęsy; oczy z wilgotnym połyskiem (szorstkość z tekstury ≤ 0,3).
func _skin(look: String) -> void:
	var body := _hc._char_node.find_child("body", true, false) as MeshInstance3D
	_check(body != null, look + ": ciało")
	if body == null:
		return
	var src := body.mesh.surface_get_material(0) as BaseMaterial3D
	_check(src != null and src.normal_texture != null and src.roughness_texture != null and src.albedo_texture != null \
			and src.albedo_texture.get_width() >= 2048, "%s: skóra 2048 px z mapą normalnych i szorstkości" % look)
	var sm := body.get_surface_override_material(0) as ShaderMaterial
	_check(sm != null, look + ": skóra z shaderem gry")
	var sss := []
	for n in _hc._char_node.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in (mi.mesh.get_surface_count() if mi.mesh != null else 0):
			var m := mi.get_active_material(i)
			if (m is ShaderMaterial and (m as ShaderMaterial).shader.code.contains("SSS_STRENGTH")) \
					or (m is BaseMaterial3D and (m as BaseMaterial3D).subsurf_scatter_enabled):
				sss.append("%s/%d" % [mi.name, i])
	_check(sss.is_empty(), "%s: materiały postaci bez rozpraszania podpowierzchniowego %s" % [look, str(sss) if not sss.is_empty() else ""])
	var lashes := false
	for mi in _hc._char_node.find_children("*", "MeshInstance3D", true, false):
		lashes = lashes or String(mi.name).begins_with("eyelash")
	_check(lashes == not look.ends_with("hazmat"), "%s: rzęsy %s" % [look, "brak (maska)" if look.ends_with("hazmat") else "są"])
	var eyes := _hc._char_node.find_child("low-poly", true, false) as MeshInstance3D
	var em := eyes.mesh.surface_get_material(0) as BaseMaterial3D if eyes != null else null
	var rough := 1.0
	if em != null and em.roughness_texture != null:
		var im := em.roughness_texture.get_image()
		if im.is_compressed():
			im.decompress()
		rough = im.get_pixel(im.get_width() / 2, im.get_height() / 2).g
	_check(rough <= 0.3, "%s: wilgotne oczy (szorstkość %.2f ≤ 0,30)" % [look, rough])

## Kolba w barku (Q6): przy M-83 celującym poziomo tył broni (wylot − długość) leży najwyżej 8 cm od barku modelu, a nie przed piersią.
func _shoulder_stock(look: String) -> void:
	_hc.set_gun("m83")
	for i in 30:
		_hc.update(1.0 / 60.0, "idle", 1.0, Vector2(1.0, 0.0), 0.0)
	if _hc._gun == null:
		_check(false, look + ": brak broni do pomiaru kolby")
		return
	var gx: Transform3D = _hc._gun.transform                     # układ broni w przestrzeni szkieletu (char3d.gd `_gun.transform = gx`)
	var info := Char3D.gun_info("m83")
	var butt := gx * Vector3((info["muzzle"] as Vector3).x - float(info["length"]), 0.08, 0.0)
	var sh: Vector3 = _hc._gp(_hc._b["RightArm"]).origin
	var d := Vector2(butt.x - sh.x, butt.y - sh.y).length()
	_check(d <= 0.08, "%s: kolba M-83 przy barku (%.3f m w płaszczyźnie widoku, ≤ 0,08; krótsze ręce kobiety — pętla zasięgu cofa broń o 3,5 cm)" % [look, d])

## Od Q7 mundur (kurtka i spodnie szyte) jest w atlasie „outfit” razem z butami i rękawiczkami — ten sam wymóg map normalnych i szorstkości.
func _medic_uniform(look: String) -> void:
	for part in ["outfit"]:
		var mi := _hc._char_node.find_child(part, true, false) as MeshInstance3D
		_check(mi != null, "%s: dopasowane ubranie %s" % [look, part])
		if mi == null:
			continue
		var src := mi.mesh.surface_get_material(0) as BaseMaterial3D
		_check(src != null and src.normal_texture != null and src.roughness_texture != null,
				"%s/%s: mapy normalnych i szorstkości w GLB" % [look, part])
		var mat := mi.get_surface_override_material(0) as ShaderMaterial
		_check(mat != null and mat.get_shader_parameter("has_normal") == true and mat.get_shader_parameter("has_orm") == true,
				"%s/%s: shader gry używa obu map" % [look, part])

## Osprzęt nie może rozciągać się między odległymi kośćmi; krzyż ma należeć do tekstury skorupy, bez geometrii na głowie.
func _medic_equipment(look: String) -> void:
	var helmet := _hc._char_node.find_child("jaldmic_m1951_72", true, false) as MeshInstance3D
	var steth := _hc._char_node.find_child("punkduck_stethoscope", true, false) as MeshInstance3D
	var gear := _hc._char_node.find_child("gear", true, false) as MeshInstance3D
	var pack := _hc._char_node.find_child("medbag", true, false) as MeshInstance3D
	_check(helmet != null and steth != null and gear != null and pack != null, look + ": komplet osprzętu medyka")
	if helmet == null or steth == null or gear == null or pack == null:
		return
	_check(_stray_weights(helmet, ["mixamorig_Head"]) == 0, look + ": kask przypięty wyłącznie do głowy")
	_check(_stray_weights(steth, ["mixamorig_Spine2", "mixamorig_Neck", "gear_steth"]) == 0, look + ": stetoskop przypięty do tułowia i szyi (końce na sprężynie)")
	_check(_stray_weights(gear, ["mixamorig_Spine2", "mixamorig_Hips", "mixamorig_LeftArm", "mixamorig_RightArm", "mixamorig_LeftArmTwist",
			"mixamorig_RightArmTwist"]) == 0,
			look + ": brak osobnego krzyża 3D na głowie (opaski z krzyżem na ramionach — CHARACTER_QUALITY_PLAN.md Q3)")
	var steth_size := steth.mesh.get_aabb().size
	_check(steth_size.y >= 0.32 and steth_size.y <= 0.40, "%s: stetoskop na klatce piersiowej (%.3f m)" % [look, steth_size.y])
	var neck: int = _hc._sk.find_bone("mixamorig_Neck")
	var neck_y: float = _hc._sk.get_bone_global_rest(neck).origin.y
	var collar_gap := steth.mesh.get_aabb().end.y - neck_y
	_check(collar_gap >= -0.02 and collar_gap <= 0.05, "%s: pałąk stetoskopu przy kołnierzu (%.3f m od szyi)" % [look, collar_gap])
	_check(pack.mesh.get_aabb().size.x <= 0.14, "%s: głębokość plecaka medycznego %.3f m (≤ 0,14)" % [look, pack.mesh.get_aabb().size.x])
	var src := helmet.mesh.surface_get_material(0) as BaseMaterial3D
	var red := 0
	if src != null and src.albedo_texture != null:
		var image := src.albedo_texture.get_image()
		if image.is_compressed():
			image.decompress()
		for y in range(0, image.get_height(), 4):
			for x in range(0, image.get_width(), 4):
				var c := image.get_pixel(x, y)
				if c.r > 0.15 and c.r > c.g * 2.0 and c.r > c.b * 2.0:
					red += 1
	_check(red >= 20, "%s: czerwony krzyż wypieczony w albedo skorupy (%d próbek)" % [look, red])

func _stray_weights(mi: MeshInstance3D, allowed: Array[String]) -> int:
	var stray := 0
	var sk: Skeleton3D = _hc._sk
	for si in mi.mesh.get_surface_count():
		var arr := mi.mesh.surface_get_arrays(si)
		var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		for i in ws.size():
			if ws[i] <= 0.0001:
				continue
			var bone := mi.skin.get_bind_bone(bs[i])
			var name := String(mi.skin.get_bind_name(bs[i])) if bone < 0 else String(sk.get_bone_name(bone))
			if name not in allowed:
				stray += 1
	return stray

## Rzeczywiste środki dłoni po IK mają stykać się w chwycie P-64; kontrola kątów, kucania i obu kierunków bez klatki przeładowania.
func _pistol_support(look: String) -> void:
	_hc.set_gun("p64")
	var worst := 0.0
	var least_bend := 180.0
	for anim in ["idle", "crouch"]:
		for angle in [-50, 0, 50]:
			for side in [1.0, -1.0]:
				var a := deg_to_rad(float(angle))
				for i in 40:
					_hc.update(1.0 / 60.0, anim, side, Vector2(cos(a) * side, -sin(a)), 0.0)
				var palms: Array[Vector3] = []
				for hand in ["Right", "Left"]:
					var hd: Dictionary = _hc._hand[hand]
					var bone: int = _hc._sk.find_bone("mixamorig_" + hand + "Hand")
					var xf: Transform3D = _hc._sk.get_bone_global_pose(bone)
					var axes := xf.basis * (hd["fix"] as Basis).inverse()
					palms.append(xf.origin + axes.x * float(hd["len"]) * Char3D.PALM_AT)
				worst = maxf(worst, palms[0].distance_to(palms[1]))
				var idx: int = _hc._sk.find_bone("mixamorig_LeftHandIndex1")
				var bend := rad_to_deg(_hc._sk.get_bone_rest(idx).basis.get_rotation_quaternion().angle_to(_hc._sk.get_bone_pose_rotation(idx)))
				least_bend = minf(least_bend, bend)
	_check(worst <= 0.10, "%s + p64: środki dłoni oddalone najwyżej %.3f m (≤ 0,10)" % [look, worst])
	_check(least_bend > 50.0, "%s + p64: palce lewej dłoni obejmują chwyt (co najmniej %.0f°)" % [look, least_bend])

## (4) promień poziomy na wysokości głowy wysokiego wroga trafia go (strefa trafień, hurtbox.gd), a nad modelem — nie.
func _rays() -> void:
	var Combat: GDScript = load("res://scripts/combat.gd")
	var space := root.get_world_2d().direct_space_state
	var feet := _dummy.global_position
	var head: Dictionary = Combat.trace(space, feet + Vector2(-60.0, -24.0), Vector2.RIGHT, 120.0, 0)
	var hits: Array = head["hits"]
	_check(hits.size() == 1 and hits[0]["collider"] == _dummy, "promień na wysokości 24 px trafia Ślepca (ciało ruchu 17 px, strefa trafień 27 px)")
	var over: Dictionary = Combat.trace(space, feet + Vector2(-60.0, -30.0), Vector2.RIGHT, 120.0, 0)
	_check((over["hits"] as Array).is_empty(), "promień na wysokości 30 px przechodzi nad Ślepcem")
	var pierce: Dictionary = Combat.trace(space, feet + Vector2(-60.0, -24.0), Vector2.RIGHT, 120.0, 3)
	_check((pierce["hits"] as Array).size() == 1, "przebicie nie trafia tego samego wroga drugi raz (ciało + strefa = jeden cel)")

func _run() -> void:
	# (1) gracz
	var ps: Node = (load("res://scenes/player.tscn") as PackedScene).instantiate()
	var cs := ps.get_node("CollisionShape2D") as CollisionShape2D
	var h := (cs.shape as RectangleShape2D).size.y
	_check(is_equal_approx(h, Char3D.CHAR_H_WP) and is_equal_approx(cs.position.y, -h * 0.5),
			"ciało gracza %.0f px = model %.0f px (%.2f m), od stóp w górę" % [h, Char3D.CHAR_H_WP, h * PX])
	ps.free()
	# (2) wrogowie
	for k in Enemy.KINDS:
		var spec: Dictionary = Enemy3D.SPEC.get(k, {})
		var fit: Array = spec.get("fit", [])
		if fit.is_empty() or String(fit[0]) != "height":
			continue
		var kd: Dictionary = Enemy.KINDS[k]
		var hurt := maxf(float(kd.get("hurt_h", 0.0)), (kd["size"] as Vector2).y)
		_check(is_equal_approx(hurt, float(fit[1])), "%s: strefa trafień %.0f px = model %.0f px (%.2f m)" % [k, hurt, float(fit[1]), hurt * PX])
	var cma: Dictionary = Enemy.KINDS["cma"]
	var cma_span := float((Enemy3D.SPEC["cma"]["fit"] as Array)[1])
	_check(cma_span * PX >= 0.08 and cma_span * PX <= 0.2, "cma: rozpiętość %.2f m — naturalna wielkość dużej ćmy (8–20 cm)" % (cma_span * PX))
	_check(float(cma.get("hurt_w", 0.0)) >= cma_span and float(cma.get("hurt_h", 0.0)) >= cma_span, "cma: strefa trafień %.0f × %.0f px obejmuje skrzydła (%.1f px)" % [float(cma.get("hurt_w", 0.0)), float(cma.get("hurt_h", 0.0)), cma_span])
	var sh := float(Stalker.get("HURT_H"))
	_check(is_equal_approx(sh, float(Enemy3D.SPEC["stalker"]["fit"][1])), "stalker: strefa trafień %.0f px = model" % sh)
	# (3) przedmioty
	for name in LIMITS:
		var lim: Array = LIMITS[name]
		var sz := _size("res://art/items3d/%s.glb" % name) * PX * float(View3D.ITEM_SCALE.get(name, 1.0))
		var v := sz.y if String(lim[0]) == "h" else maxf(sz.x, maxf(sz.y, sz.z))
		_check(v <= float(lim[1]), "%s: %s %.2f m (granica %.2f)" % [name, "wysokość" if String(lim[0]) == "h" else "najdłuższy bok", v, float(lim[1])])
	# broń jako łup i na stojaku: naturalna długość modelu (gun_proc.py), minimum tylko dla najkrótszych
	for gk in ["m83", "p64", "maczeta"]:
		var glen := _size("res://art/char3d/gun_%s.glb" % gk).x
		var loot := maxf(glen, float(View3D.get("LOOT_MIN_M")))
		_check(loot <= maxf(glen * 1.05, 0.4), "%s jako łup: %.2f m (w ręku %.2f m)" % [gk, loot, glen])
	# gablota na broń (kryjówka): najdłuższa broń mieści się między bokami, rzędy nie nachodzą na siebie, gablota niższa niż 2,3 m
	var cab_w := float(View3D.get("CAB_W"))
	var rows: Array = View3D.get("CAB_ROWS")
	var longest := 0.0
	var tallest := 0.0
	for gk in ["m83", "spread12", "srut8", "lr7", "hkm9", "gniew4", "widmo1", "sokol6", "ciegno6"]:
		var gs := _size("res://art/char3d/gun_%s.glb" % gk)
		longest = maxf(longest, gs.x)
		tallest = maxf(tallest, gs.y)
	_check(longest <= cab_w - 0.25, "gablota %.2f m: najdłuższa broń %.2f m mieści się z zapasem" % [cab_w, longest])
	for rr: Array in [rows, View3D.get("CAB_ROWS_3")]:
		var gap := absf(float(rr[0]) - float(rr[1]))
		_check(tallest <= gap, "rzędy co %.2f m: najwyższa broń %.2f m nie nachodzi na sąsiedni rząd" % [gap, tallest])
	_check(float(rows[rows.size() - 1]) - tallest * 0.5 >= float(View3D.get("CAB_SHELF_Y")), "dolny rząd: najwyższa broń nad półką")
	_check(float(View3D.get("CAB_H")) <= 2.3, "gablota: wysokość %.2f m (postać 1,8 m)" % float(View3D.get("CAB_H")))
	var fence := _size("res://art/items3d/fence.glb").y * PX * float(View3D.DECO_MODELS[6][1])
	_check(fence <= 2.5, "płot (dekoracja): wysokość %.2f m (granica 2,50)" % fence)
	# plandeka uśpionego stanowiska (view3d_hub.gd `tarp_top`): żaden mebel nie wystaje ponad brezent — także z zagięciami w dół
	for sp in ["service_bench", "lab_bench", "lathe_bench"]:
		var models: Array = load("res://scripts/%s.gd" % sp).get("MODELS")
		var spans := []
		for e in models:
			var bb := _box("res://art/items3d/%s.glb" % String(e[0]))
			spans.append([float(e[1]) * PX + bb.position.x * PX, float(e[1]) * PX + bb.end.x * PX, bb.end.y * PX])
		var worst := INF
		var worst_at := ""
		for i in models.size():
			for k in 13:
				var x := lerpf(float(spans[i][0]), float(spans[i][1]), float(k) / 12.0)
				var over := float(Hub3D.tarp_top(spans, x)) - float(Hub3D.TARP_WRINKLE) - float(spans[i][2])
				if over < worst:
					worst = over
					worst_at = String(models[i][0])
		_check(worst >= 0.0, "%s: plandeka nad meblami (najmniej %.2f m nad %s)" % [sp, worst, worst_at])
	# ława w świecie (BENCH_WORLD_PLAN.md B1b): tablica narzędzi i imadło ze skanów w naturalnej wielkości, osobne modele przy ławie
	var peg := _size("res://art/items3d/tool_pegboard.glb") * PX
	_check(peg.x >= 1.15 and peg.x <= 1.35 and peg.y >= 0.55 and peg.y <= 0.75, "tablica narzędzi ławy: %.2f × %.2f m (płyta 1,2 × 0,62 m z ramą)" % [peg.x, peg.y])
	var vice := _size("res://art/items3d/bench_vice.glb") * PX
	var vl := maxf(vice.x, maxf(vice.y, vice.z))
	_check(vl >= 0.3 and vl <= 0.45, "imadło ławy: najdłuższy bok %.2f m (skan 0,40 m)" % vl)
	var foot := _foot("res://art/items3d/bench_vice.glb") * PX
	_check(absf(foot.y - 1.07) <= 0.01 and foot.x >= 0.18 and foot.z >= 0.18, "imadło stoi podstawą na blacie: spód %.2f m (blat 1,07), oparcie %.2f × %.2f m" % [foot.y, foot.x, foot.z])
	var wm: Array = (load("res://scripts/workshop.gd") as GDScript).get_script_constant_map()["MODELS"]
	var names := wm.map(func(e: Array) -> String: return String(e[0]))
	_check(names.has("tool_pegboard") and names.has("bench_vice") and names[0] == "gunsmith_bench", "ława: modele %s — tablica i imadło osobno, ława pierwsza" % str(names))
	_anatomy()

## (6) postacie MPFB: proporcje dorosłego człowieka liczone ze szkieletu (H = wzrost modelu: 1,8 m mężczyzna, 1,7 m kobieta).
## Kark 0,80–0,88 H, biodra 0,50–0,60 H (kość Hips rigu Mixamo leży nad stawem biodrowym), ręka (bark–nadgarstek) 0,28–0,36 H, noga (biodro–kostka) 0,42–0,52 H, rozstaw barków 0,18–0,26 H,
## od karku do wierzchu głowy z hełmem / kapturem najwyżej 0,22 H (modele Tripo miały 0,21–0,24 H bez szyi — głowa 1/4–1/5 wzrostu).
func _anatomy() -> void:
	var dir := "res://art/char3d/mpfb/"
	var shoulders := {}                              # wygląd → rozstaw barków / H (dymorfizm, CHARACTER_QUALITY_PLAN.md Q1)
	for g in ["male", "female"]:
		for o in ["scav", "hazmat", "medic"]:
			var path := dir + "%s_%s.glb" % [g, o]
			if not ResourceLoader.exists(path):
				continue
			var inst: Node = (load(path) as PackedScene).instantiate()
			var sk: Skeleton3D = inst.find_child("Skeleton3D", true, false)
			var hgt := 1.8 if g == "male" else 1.7
			var b := func(n: String) -> Vector3: return sk.get_bone_global_rest(sk.find_bone("mixamorig_" + n)).origin
			var top := 0.0
			for mi in inst.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				if m.mesh != null and not String(m.name).begins_with("gear") and not String(m.name).begins_with("backpack") 						and not String(m.name).begins_with("bedroll") and not String(m.name).begins_with("airtank"):
					top = maxf(top, m.mesh.get_aabb().end.y)
			var arm: float = (b.call("RightArm") as Vector3).distance_to(b.call("RightForeArm")) + (b.call("RightForeArm") as Vector3).distance_to(b.call("RightHand"))
			var leg: float = (b.call("RightUpLeg") as Vector3).distance_to(b.call("RightLeg")) + (b.call("RightLeg") as Vector3).distance_to(b.call("RightFoot"))
			var sh: float = (b.call("RightArm") as Vector3).distance_to(b.call("LeftArm"))
			var neck: float = (b.call("Neck") as Vector3).y
			var hips: float = (b.call("Hips") as Vector3).y
			var name := "%s_%s" % [g, o]
			for c in [["kark", neck, 0.80, 0.88], ["biodra", hips, 0.50, 0.60], ["ręka", arm, 0.28, 0.36], ["noga", leg, 0.42, 0.52],
					["barki", sh, 0.18, 0.26]]:
				var r := float(c[1]) / hgt
				_check(r >= float(c[2]) and r <= float(c[3]), "%s: %s %.2f H (%.2f–%.2f)" % [name, c[0], r, c[2], c[3]])
			_check((top - neck) / hgt <= 0.22, "%s: głowa z nakryciem od karku %.2f H (≤ 0,22)" % [name, (top - neck) / hgt])
			shoulders[name] = sh / hgt
			_braid(name, inst, sk, g == "female" and o != "hazmat")
			inst.free()
	for o in ["scav", "hazmat", "medic"]:
		if shoulders.has("male_" + o) and shoulders.has("female_" + o):
			_check(float(shoulders["female_" + o]) < float(shoulders["male_" + o]) - 0.005,
					"%s: barki kobiety %.3f H węższe niż mężczyzny %.3f H" % [o, shoulders["female_" + o], shoulders["male_" + o]])

## Warkocz (CHARACTER_QUALITY_PLAN.md Q1): kobiety w hełmie (scav, medyk) mają łańcuch kości braid_1 → braid_3 pod głową i siatkę „braid”,
## która wychodzi spod hełmu (wierzch nad karkiem), zwisa co najmniej 15 cm i leży za karkiem; reszta wyglądów — bez kości warkocza.
func _braid(name: String, inst: Node, sk: Skeleton3D, want: bool) -> void:
	var b1 := sk.find_bone(Char3D.BRAID_ROOT)
	if not want:
		_check(b1 < 0, "%s: bez warkocza" % name)
		return
	var chain := b1 >= 0 and sk.find_bone(Char3D.BRAID_END) >= 0
	if chain:
		var p := sk.get_bone_parent(sk.find_bone(Char3D.BRAID_END))
		chain = p >= 0 and sk.get_bone_parent(p) == b1 and sk.get_bone_name(sk.get_bone_parent(b1)) == "mixamorig_Head"
	_check(chain, "%s: kości warkocza braid_1 → braid_3 pod głową" % name)
	var mesh: MeshInstance3D = null
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		if String(mi.name) == "braid":
			mesh = mi
	_check(mesh != null, "%s: siatka warkocza" % name)
	if mesh == null or not chain:
		return
	var box := mesh.mesh.get_aabb()
	var neck := sk.get_bone_global_rest(sk.find_bone("mixamorig_Neck")).origin
	_check(box.end.y > neck.y and box.size.y >= 0.15, "%s: warkocz od %.2f m (kark %.2f) długości %.2f m (≥ 0,15)" % [name, box.end.y, neck.y, box.size.y])
	_check(box.get_center().x < neck.x - 0.04, "%s: warkocz za karkiem (środek %.2f m, kark %.2f m)" % [name, box.get_center().x, neck.x])
