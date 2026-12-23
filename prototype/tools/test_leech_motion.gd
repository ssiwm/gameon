extends SceneTree
## Model i szkielet Pijawki (`rig_leech.py`, `leech_motion.gd`, raport Pijawka-AAA etap 2) w prawdziwej scenie B1 z widokiem 3D bez okna.
## Skórę liczy test (te same kości i wagi co karta), w metrach świata; tafla to y = 0:
##  - siatka: najwyżej 4 wagi na wierzchołek o sumie 1, 12 segmentów kręgosłupa, 6 płatów paszczy, 22 kości ogona; ząb ma jeden zestaw wag;
##  - w każdej pozie i przejściu (zasadzka, spoczynek, plucie, trafienie, chwyt, nurkowanie, śmierć; środek i oba końce basenu, ofiara na brzegu
##    i na niskiej kładce, oba zwroty) siatka się nie rozrywa ani nie zapada, ciało wychodzi z wody pełnym przekrojem, a nie końcem uciętym nad
##    taflą, podstawa stoi w pasie wody (`BASE_Z`, `BASE_IN`), a nie w betonie brzegu, nic nie wchodzi w ścianę, słupy ani wysoką kładkę;
##  - paszcza jest w strefie trafień (decyzja 5a, L20), strefa obejmuje obrys ciała i nie jest pusta (`EMPTY`); paszcza sięga ugryzionego, a tego,
##    kogo serwer nie trafił — nie; kwas wylatuje z paszczy także przy końcach basenu;
##  - szarpnięcie od trafienia w każdej fazie ataku i obrót na środku i przy końcach basenu mieszczą się w tych samych granicach;
##  - ogon widać tylko w chwycie, w warstwie graczy, owinięty wokół ofiary; puszczony zostaje przy niej i znika; zabita nie dostaje ragdolla, pada
##    tam, gdzie jest woda, i tonie w dół: nie cofa się i nie wchodzi w beton;
##  - etap 3b: chwyt po stronie ofiary, obrót do niej bez przeskoku; po ugryzieniu paszcza jest przy niej (`NEAR`); zabita pod wodą nie wyskakuje
##    na całą wysokość (`LOW_TOP`); deski niskiej kładki rozchylają się przed ciałem i wracają (szczegóły: test_leech_planks.gd).
##   godot --headless --fixed-fps 60 --path prototype -s tools/test_leech_motion.gd -- --host --nobot --mission=z1_b1 --view3dheadless --port=24921
##   → ostatni wiersz: [LEECH-MOTION] PASS / FAIL (n); `--part=ataki|trafienia|smierc` (po przecinku) — tylko część scen
const PX := 1.8 / 22.0
const WALL_Z := -1.70                       ## m: lico słupów przy tylnej ścianie (sama ściana −2,1)
const BASE_Z := Vector2(-1.6, 0.95)         ## m: z przodu stoi ściana wody fali; z tyłu, za ciałem, wznosi się muł i zaczynają słupy
const BASE_IN := 0.95                       ## m od końca basenu do środka przekroju przy tafli (oś podstawy stoi 1,6 m, ale ciało się przegina, także w tył)
const CUT := 0.3                            ## m pod taflą: najmniej tyle zostaje do uciętego końca ciała (najdłuższe sięgnięcie na brzeg)
const EDGE := Vector2(0.10, 4.35)           ## krawędzie siatki względem spoczynku (0,1 i 99,9 percentyla wszystkich krawędzi): zgięcie karku o ok. 150° z rozwartą paszczą
const THICK := 0.72                         ## najmniejsza grubość przekroju względem spoczynku: skóra nie zapada się w zgięciu
const TOP := 60.0                           ## px: spód wysokiej kładki (64 px) z luzem
const JUMP := 0.25                          ## m na klatkę: tyle najwyżej przesuwa się paszcza poza wyrzutem
const SLIDE := 0.50                         ## …i tyle średnio skóra nad wodą (nurkuje najszybciej; odbicie lustrem to ponad metr)
const RING := 0.45                          ## m: tyle najwyżej między środkiem kręgów a środkiem ciała przy tafli
const EMPTY := 0.46                         ## najwyżej taka część strefy trafień leży poza obrysem ciała…
const EMPTY_ARCH := 0.62                    ## …a gdy ciało wygina się łukiem daleko do ofiary (strefa jest prostokątem)
const BITE := 0.50                          ## m: tak blisko barków ugryzionego jest paszcza w ugryzieniu (uciekającego 0,42–0,45, zależnie od chwili kołysania)…
const NEAR := 0.30                          ## m: …a 0,1 s po ataku tak blisko punktu ugryzienia
const HOLD := 1.0                           ## m: tyle najdalej od barków trzymanego jest paszcza (w chwycie wisi nad jego głową)…
const WRAP := 26                            ## …a po tylu klatkach od wynurzenia zwoje są zamknięte
const LOW_TOP := 2.4                        ## m nad taflą: tyle najwyżej wynurza się zabita pod wodą
const DODGE := 0.60                         ## …i tak daleko, najmniej, od barków tego, kto uskoczył
const TAIL_DEEP := 1.6                      ## m: warstwa graczy rysuje się na chodniku pierwszego planu, więc głębszy ogon widać pod nim
const ACID := 0.45                          ## m: tyle najwyżej od środka paszczy do miejsca, z którego startuje kwas
const WAVE_Z := 0.95                       ## m: ściana wody wysokiej fali; bliżej kamery nie ma nic, co zasłoniłoby zanurzone ciało
const FLAT := 0.62                         ## m: tyle najwyżej wystaje nad taflę zabita, gdy już leży
const HIDE := 0.35                         ## najwyżej taka część sylwetki ofiary jest za zwojami
const STEP := 5                             ## co który wierzchołek liczyć w ruchu
var _fails := 0
var _m: Node
var _b: Node2D
var _p: Node2D
var _v: Node
var _e: Node3D
var _mode := {}
var _errors := Errors.new()
var _sk: Skeleton3D
var _body := {}                             ## {mi, v, bones, weights, idx}
var _tail := {}
var _some := PackedInt32Array()
var _ring := {}                             ## kość kręgosłupa → [wierzchołki, grubość w spoczynku]
var _low := PackedByteArray()               ## 1 — wierzchołek tułowia (nie głowy i nie paszczy)
var _trunk := PackedInt32Array()            ## wszystkie wierzchołki tułowia: szerokość przy tafli to wąski pas, co piąty punkt mylił ją o 15 cm

class Errors extends Logger:
	var list: Array[String] = []
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor: bool, type: int, _trace: Array[ScriptBacktrace]) -> void:
		if type == ErrorType.ERROR_TYPE_SCRIPT:
			list.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

func _ok(cond: bool, msg: String) -> void:
	print("[LEECH-MOTION] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	OS.add_logger(_errors)
	(load("res://scripts/sprites.gd") as Script).set("newmon", true)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _run() -> void:
	await _frames(90)
	root.get_node("Feel").set("_hitstop_ready_at_ms", 1 << 60)      # bez hitstopu: trwa w czasie zegara, więc na szybkiej maszynie zjadał klatki, które liczy test
	_b = get_first_node_in_group("boss")
	for q in get_nodes_in_group("players"):
		if not bool(q.get("is_bot")):
			_p = q
	_v = _m.find_child("View3D", true, false)
	if _b == null or _p == null or _v == null:
		_ok(false, "scena: boss %s, gracz %s, widok %s" % [_b, _p, _v])
		_end()
		return
	root.get_node("Director").set_process(false)
	_p.set("global_position", Vector2(_b.global_position.x - 120.0, 27.0 * 16.0 - 1.0))
	_p.set("_invuln", 999.0)
	await _frames(20)
	_mode = _b.get("Mode")
	get_first_node_in_group("mission").call("_start_boss")
	_calm()
	await _frames(20)
	_e = ((_v.get("_enemies") as Dictionary).get(_b.get_instance_id(), [null, null]) as Array)[1]
	if _e == null or _e.get("_leech") == null:
		_ok(false, "model ze szkieletem w widoku (%s)" % _e)
		_end()
		return
	_sk = _e.get("_sk")
	for mi: MeshInstance3D in _sk.find_children("*", "MeshInstance3D", true, false):
		var d := _mesh(mi)
		if String(mi.name).begins_with("tail"):
			_tail = d
		else:
			_body = d
	var per := (_body["b"] as PackedInt32Array).size() / (_body["v"] as PackedVector3Array).size()
	for i in (_body["v"] as PackedVector3Array).size():
		var top := 0
		for j in per:
			if (_body["w"] as PackedFloat32Array)[i * per + j] > (_body["w"] as PackedFloat32Array)[i * per + top]:
				top = j
		var bone := _sk.get_bone_name((_body["bind"] as PackedInt32Array)[(_body["b"] as PackedInt32Array)[i * per + top]])
		var low := bone.begins_with("spine_") and int(bone.substr(6)) < 9
		if low:
			_trunk.append(i)
		if i % STEP != 0:
			continue
		_some.append(i)
		if bone.begins_with("spine_") and int(bone.substr(6)) >= 1 and int(bone.substr(6)) < 10 and (_body["w"] as PackedFloat32Array)[i * per + top] > 0.55:
			if not _ring.has(bone):
				_ring[bone] = []
			(_ring[bone] as Array).append(i)
		_low.append(1 if low else 0)
	for bone: String in _ring.keys():
		var ids := PackedInt32Array(_ring[bone] as Array)
		var pts := PackedVector3Array()
		for i in ids:
			pts.append((_body["v"] as PackedVector3Array)[i])
		var rest := _sk.get_bone_global_rest(_sk.find_bone(bone))
		_ring[bone] = [ids, _thick(pts, rest.basis.y.normalized())]
	_test_mesh()
	var part := ["ataki", "trafienia", "smierc"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = Array(a.substr(7).split(","))
	var mid := 0.5 * (float(_b.get("pool_x0")) + float(_b.get("pool_x1")))
	var w := float(_b.get("pool_x0"))
	var e := float(_b.get("pool_x1"))
	# [nazwa, x bossa, przesunięcie ofiary (px), wysokość ofiary nad taflą, chwyt]
	if "ataki" in part:
		for c in [["środek, ofiara z lewej", mid, -14.0, 0.0, true], ["środek, ofiara z prawej", mid, 14.0, 0.0, false],
				["zachodni koniec, ofiara na brzegu", w, -20.0, 0.0, false], ["wschodni koniec, ofiara na brzegu", e, 20.0, 0.0, false],
				["zachodni koniec, niska kładka", w + 8.0, -6.0, 32.0, true], ["zachodni koniec, chwyt z brzegu", w, -20.0, 0.0, true], ["wschodni koniec, chwyt w wodzie", e, -14.0, 0.0, true],
				["cofa się do wschodniego końca", e - 64.0, -14.0, 0.0, true], ["środek, chwyt gracza z prawej", mid, 14.0, 0.0, true],
				["wschodni koniec, chwyt z brzegu", e, 20.0, 0.0, true]]:
			await _attack(c[0], c[1], c[2], c[3], c[4])
		for c in [["zachodni brzeg", w, -20.0], ["wschodni brzeg", e, 20.0], ["środek", mid, -14.0]]:
			for k: int in [6, 10, 14, 20]:
				await _let_go("%s, puszczenie %d klatek po chwycie" % [c[0], k], c[1], c[2], k)
		await _same_hold(mid)
		# [nazwa, x bossa, przesunięcie gracza w chwili ugryzienia, wysokość, ucieczka px/s]
		for c in [["dalej od brzegu", w, -44.0, 0.0, 0.0], ["na skraju zasięgu", mid, 23.0, 0.0, 0.0], ["ucieka po ugryzieniu", mid, -20.0, 0.0, -110.0],
				["ugryziony z drugiej strony niż najbliższy", mid, -20.0, 0.0, 0.0], ["unik o krok", mid, 32.0, 0.0, 0.0], ["unik na niskiej kładce", mid, -40.0, 32.0, 0.0], ["unik daleko", mid, 52.0, 0.0, 0.0]]:
			await _bite(c[0], c[1], c[2], c[3], c[4])
	if "trafienia" in part:
		await _spit_and_hits(mid)
		for c in [["środek", mid, -90.0], ["zachodni koniec, w stronę brzegu", w, -70.0], ["zachodni koniec, w stronę basenu", w, 90.0], ["wschodni koniec, w stronę basenu", e, -90.0]]:
			await _acid(c[0], c[1], c[2])
		await _hits(mid)
		for c in [["środek", mid], ["zachodni koniec", w + 4.0], ["wschodni koniec", e - 4.0]]:
			await _turn(c[0], c[1])
		await _spit_look(mid)
		await _shot_way(mid)
		await _tide(mid)
	if "smierc" in part:
		await _death("śmierć w chwycie", mid, -14.0, true)
		await _death("śmierć przy zachodnim końcu, zwrot do brzegu", w, -30.0, false)
		await _death("śmierć w chwycie przy wschodnim końcu", e, -14.0, true)
		await _death("śmierć przy wschodnim końcu, zwrot do brzegu", e, 30.0, false)
		await _death("śmierć w obrocie", mid, -40.0, false, 5)
		await _death("śmierć w obrocie przy zachodnim końcu", w, 40.0, false, 8)
		await _death_low(mid)
		await _death_far(mid, true)
		await _death_far(mid, false)
	_ok(_errors.list.is_empty(), "bez błędów skryptu (%d) %s" % [_errors.list.size(), str(_errors.list.slice(0, 2))])
	_end()

func _end() -> void:
	print("[LEECH-MOTION] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	quit(0 if _fails == 0 else 1)

func _calm() -> void:
	_b.set("_minion_t", 9999.0)
	_b.set("_surge_cd", 9999.0)
	_b.set("_cd", 99.0)
	_b.set("_t_mode", 99.0)

func _mesh(mi: MeshInstance3D) -> Dictionary:
	var arr: Array = mi.mesh.surface_get_arrays(0)
	var bind := PackedInt32Array()
	for i in mi.skin.get_bind_count():
		var b := mi.skin.get_bind_bone(i)
		bind.append(b if b >= 0 else _sk.find_bone(mi.skin.get_bind_name(i)))
	return {"mi": mi, "v": arr[Mesh.ARRAY_VERTEX], "b": arr[Mesh.ARRAY_BONES], "w": arr[Mesh.ARRAY_WEIGHTS], "i": arr[Mesh.ARRAY_INDEX], "bind": bind, "surfaces": mi.mesh.get_surface_count()}

## Skóra w świecie (m), y od tafli. `which` puste — wszystkie wierzchołki.
func _skin(d: Dictionary, which := PackedInt32Array()) -> PackedVector3Array:
	var mi: MeshInstance3D = d["mi"]
	var bind: PackedInt32Array = d["bind"]
	var to := Transform3D(Basis.IDENTITY, Vector3(0.0, float(_b.get("surf_y")) * PX, 0.0)) * _sk.global_transform
	var mats: Array[Transform3D] = []
	for i in bind.size():
		mats.append(to * _sk.get_bone_global_pose(bind[i]) * mi.skin.get_bind_pose(i))
	var v: PackedVector3Array = d["v"]
	var bo: PackedInt32Array = d["b"]
	var we: PackedFloat32Array = d["w"]
	var c := bo.size() / v.size()
	var n := which.size() if not which.is_empty() else v.size()
	var out := PackedVector3Array()
	out.resize(n)
	for k in n:
		var i := which[k] if not which.is_empty() else k
		var p := Vector3.ZERO
		for j in c:
			var x := we[i * c + j]
			if x > 0.0:
				p += (mats[bo[i * c + j]] * v[i]) * x
		out[k] = p
	return out

func _test_mesh() -> void:
	var most := 0
	var off := 0.0
	var tris := 0
	for d: Dictionary in [_body, _tail]:
		var n := (d["v"] as PackedVector3Array).size()
		var c := (d["b"] as PackedInt32Array).size() / n
		tris += (d["i"] as PackedInt32Array).size() / 3
		for i in n:
			var k := 0
			var s := 0.0
			for j in c:
				var w := (d["w"] as PackedFloat32Array)[i * c + j]
				k += int(w > 0.0)
				s += w
			most = maxi(most, k)
			off = maxf(off, absf(s - 1.0))
	_ok(most <= 4 and off < 0.01 and tris >= 28000 and tris <= 34000, "siatka: %d trójkątów, najwyżej %d wagi na wierzchołek o sumie 1 (±%.4f)" % [tris, most, off])
	var m = _e.get("_leech")
	var teeth := _teeth()
	_ok(int(teeth[0]) >= 20 and float(teeth[1]) >= 0.85, "zęby sztywne: %d zębów, jednakowe wagi na %.1f%% ich krawędzi" % [teeth[0], 100.0 * float(teeth[1])])
	_ok((m.get("_spine") as Array).size() == 12 and (m.get("_jaws") as Array).size() == 6 and (m.get("_tail") as Array).size() == 22, "szkielet: kręgosłup %d, paszcza %d, ogon %d" % [(m.get("_spine") as Array).size(), (m.get("_jaws") as Array).size(), (m.get("_tail") as Array).size()])

## Zęby poznaje po kolorze (jasne wierzchołki przy paszczy, jak `rig_leech.py`): [ile osobnych zębów, jaka część krawędzi zębów ma na obu końcach te same wagi].
func _teeth() -> Array:
	var img: Image = null
	for f in DirAccess.get_files_at("res://art/enemy3d"):
		if f.begins_with("leech_Color") and f.ends_with(".jpg"):
			img = Image.load_from_file(ProjectSettings.globalize_path("res://art/enemy3d/" + f))
	if img == null:
		return [0, 0.0]
	var uv: PackedVector2Array = (_body["mi"] as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var bo: PackedInt32Array = _body["b"]
	var we: PackedFloat32Array = _body["w"]
	var idx: PackedInt32Array = _body["i"]
	var bind: PackedInt32Array = _body["bind"]
	var c := bo.size() / uv.size()
	var v: PackedVector3Array = _body["v"]
	var mid := Vector3.ZERO                                       # środek i promień pierścienia szczęk w spoczynku
	var fwd := Vector3.ZERO
	var r := 0.0
	for k in 6:
		var rest := _sk.get_bone_global_rest(_sk.find_bone("jaw_%d" % k))
		mid += rest.origin / 6.0
		fwd += rest.basis.y.normalized()
	fwd = fwd.normalized()
	for k in 6:
		r += _sk.get_bone_global_rest(_sk.find_bone("jaw_%d" % k)).origin.distance_to(mid) / 6.0
	var white := {}
	var first := {}
	for i in uv.size():
		var jaw := 0.0
		for j in c:
			if _sk.get_bone_name(bind[bo[i * c + j]]).begins_with("jaw_"):
				jaw += we[i * c + j]
		var to := v[i] - mid
		if jaw < 0.6 or (to - fwd * to.dot(fwd)).length() > 1.05 * r:
			continue
		var q := img.get_pixel(int(fposmod(uv[i].x, 1.0) * float(img.get_width() - 1)), int(fposmod(uv[i].y, 1.0) * float(img.get_height() - 1)))
		var hi := maxf(q.r, maxf(q.g, q.b))
		if (q.r + q.g + q.b) / 3.0 > 0.30 and hi - minf(q.r, minf(q.g, q.b)) < 0.45 * hi:
			var at := Vector3i((v[i] * 20000.0).round())                 # szwy UV: jeden punkt to kilka wierzchołków
			white[i] = int(first.get(at, i))
			if not first.has(at):
				first[at] = i
	var same := 0
	var all := 0
	for t in range(0, idx.size(), 3):
		for e in [[0, 1], [1, 2], [2, 0]]:
			var a := idx[t + int(e[0])]
			var b := idx[t + int(e[1])]
			if not white.has(a) or not white.has(b):
				continue
			var d := {}
			for j in c:
				d[bo[a * c + j]] = float(d.get(bo[a * c + j], 0.0)) + we[a * c + j]
				d[bo[b * c + j]] = float(d.get(bo[b * c + j], 0.0)) - we[b * c + j]
			var off := 0.0
			for k in d:
				off = maxf(off, absf(float(d[k])))
			all += 1
			same += int(off < 0.004)
			while int(white[a]) != a:
				a = int(white[a])
			while int(white[b]) != b:
				b = int(white[b])
			white[maxi(a, b)] = mini(a, b)
	var size := {}
	for i: int in white:
		var a := i
		while int(white[a]) != a:
			a = int(white[a])
		size[a] = int(size.get(a, 0)) + 1
	var n := 0
	for a in size:
		n += int(int(size[a]) >= 4)
	return [n, float(same) / float(maxi(all, 1))]

func _surf(at: float, dx: float, up: float) -> void:
	_b.call("_release", true) if int(_b.get("mode")) == int(_mode["GRAB"]) else null
	_b.set("mode", int(_mode["SUB"]))
	_b.set("_anim", "")
	_b.set("_shift", 0.0)
	_b.global_position.x = at
	_b.set("_x_srv", at)
	_calm()
	_p.set("hp", 3)
	_p.global_position = Vector2(at + dx, float(_b.get("surf_y")) - 1.0 - up)
	var cam: Camera3D = _v.get("_cam_a")
	for i in 400:                                                  # kamera dojeżdża za graczem: model daleko od kadru się nie rysuje
		if absf(cam.global_position.x - at * PX) < 12.0:
			break
		_p.global_position = Vector2(at + dx, float(_b.get("surf_y")) - 1.0 - up)
		_b.global_position.x = at
		await process_frame

## Zasadzka od zapowiedzi do nurkowania; co klatkę miary skóry.
func _attack(nm: String, at: float, dx: float, up: float, grab: bool) -> void:
	_p.set("_invuln", 999.0)
	await _surf(at, dx, up)
	await _frames(20)
	_b.global_position.x = at
	_b.set("mode", int(_mode["WIND"]))
	_b.call("_event", "windup")
	var st := _stats()
	var decks := get_nodes_in_group("leech_planks")
	await _watch(st, 24)
	_p.global_position = Vector2(at + dx, float(_b.get("surf_y")) - 1.0 - up)
	_p.set("hp", 3 if grab else 1)                                 # z jednym HP ugryzienie nie kończy się chwytem; niewrażliwy nie pada
	_b.call("_surface")
	_p.set("hp", 3)
	_calm()
	_b.set("_grab_dmg", 0.0)
	var got := int(_b.get("mode")) == int(_mode["GRAB"])
	await _watch(st, 6, true)
	var lm: Object = _e.get("_leech")
	var goal := (lm.get("aim") as Vector2) * Vector2(-1.0 if bool(_b.get("_face_left")) else 1.0, 1.0) + Vector2(0.0, 1.55)
	var miss := Vector2((lm.get("mouth") as Vector3).x, (lm.get("mouth") as Vector3).y).distance_to(goal)
	var away := 0.0                                                # chwyt: paszcza zostaje przy ofierze, a zwoje zamykają się od razu
	var wrapped := -1
	for i in 84:
		await _watch(st, 1, true)
		var m: Vector3 = lm.get("mouth")
		away = maxf(away, Vector2(m.x, m.y).distance_to(goal))
		if wrapped < 0 and float(lm.call("value", "coil")) > 0.9:
			wrapped = i + 7
	if up < 40.0:
		_ok(miss <= NEAR, "%s: 0,1 s po ataku paszcza przy ofierze (%.2f m)" % [nm, miss])
	if up > 0.0:
		var loose := 0
		for d: Object in decks[0].get("_decks"):
			loose += (d.get("live") as Array).size()
		_ok(loose >= 12, "%s: deski kładki rozchylone wokół ciała (%d części)" % [nm, loose])
	if grab:
		var on_right := _p.global_position.x > _b.global_position.x
		_ok(got and on_right == (dx > 0.0) and on_right != bool(_b.get("_face_left")), "%s: chwyt po stronie ofiary (%+.0f px), Pijawka zwrócona do niej" % [nm, _p.global_position.x - _b.global_position.x])
		_ok(away <= HOLD and wrapped > 0 and wrapped <= WRAP, "%s: paszcza nie odchodzi od ofiary (najdalej %.2f m od barków), owinięta po %d klatkach" % [nm, away, wrapped])
		_grab_checks(nm)
		var veil := _hidden()
		_ok(veil.x > 0.05 and veil.x <= HIDE and veil.y <= HIDE, "%s: zwoje zasłaniają %.0f%% ofiary, głowy i barków %.0f%%" % [nm, 100.0 * veil.x, 100.0 * veil.y])
		var tight := _coil_r()
		var turns := _coil_turns()
		_b.set("_grab_dmg", 0.9 * float(_b.get("max_hp")) * float(_b.GRAB_FRAC))
		_b.set("_t_mode", 99.0)
		await _watch(st, 30, true)
		_ok(float(_b.get("grab_progress")) > 0.5 and _coil_r() > tight + 0.08 and _coil_turns() < turns - 0.35,
			"%s: zwoje puszczają z postępem uwalniania (%.0f%%: promień %.2f → %.2f m, owinięcie %.1f → %.1f obrotu)" % [nm, 100.0 * float(_b.get("grab_progress")), tight, _coil_r(), turns, _coil_turns()])
		var x1 := float(_b.get("pool_x1"))                              # cofa się losowo o 60 px: tu w głąb basenu, a z 64 px od końca — do niego
		var right := at < 0.5 * (float(_b.get("pool_x0")) + x1) or absf(x1 - at - 64.0) < 1.0
		for k in 64:
			seed(k)
			if (randf() < 0.5) == right:
				seed(k)
				break
		_b.call("_release", true)
		_calm()
		var far := 0.0
		var deep := 0.0
		var bank := 0.0
		for i in 14:                                                  # zwoje zsuwają się z ofiary, a nie odjeżdżają z Pijawką
			await _watch(st, 1)
			if (_tail["mi"] as MeshInstance3D).visible:
				far = maxf(far, _coil_off())
				deep = minf(deep, _tail_low())
				bank = maxf(bank, _tail_bank())
		_ok(far <= 0.45 and deep >= -TAIL_DEEP and bank <= 0.03, "%s: puszczone zwoje zostają przy ofierze (najdalej %.2f m), a ogon nie wystaje spod chodnika (%.2f m) ani z brzegu (%.2f m)" % [nm, far, deep, bank])
	else:
		_b.set("mode", int(_mode["SUB"]))
		_b.call("_begin_dive")
	await _watch(st, 40)
	_p.set("_invuln", 999.0)
	_verdict(nm, st)
	if grab:
		_ok(not (_tail["mi"] as MeshInstance3D).visible, "%s: po uwolnieniu ogon znika" % nm)

## Drużyna wyrywa ofiarę, zanim zwoje się zamkną: pysk nie zdążył dojść do pozy trzymania, a już nurkuje.
func _let_go(nm: String, at: float, dx: float, k: int) -> void:
	_p.set("_invuln", 999.0)
	await _surf(at, dx, 0.0)
	await _frames(20)
	_b.global_position.x = at
	_p.global_position = Vector2(at + dx, float(_b.get("surf_y")) - 1.0)
	_p.set("hp", 3)
	_b.call("_surface")
	_p.set("hp", 3)
	_calm()
	_b.set("_grab_dmg", 0.0)
	var got := int(_b.get("mode")) == int(_mode["GRAB"])
	var st := _stats()
	await _watch(st, k)
	_b.call("_release", true)
	_calm()
	await _watch(st, 40)
	_p.set("_invuln", 999.0)
	_ok(got and float(st["jump"]) <= JUMP and float(st.get("slide", 0.0)) <= SLIDE, "%s: bez skoku pozy (paszcza %.2f m na klatkę: %s, skóra średnio %.2f m: %s)" % [nm, st["jump"], st.get("jump_at", ""), st.get("slide", 0.0), st.get("slide_at", "")])

## Trzymanie wygląda tak samo, z której strony paszcza by do ofiary nie doszła: poprawka sięgania zapomina drogę (`FIX_EASE`).
func _same_hold(at: float) -> void:
	_p.set("_invuln", 999.0)
	await _surf(at, -14.0, 0.0)
	await _frames(20)
	_b.global_position.x = at
	_p.global_position = Vector2(at - 14.0, float(_b.get("surf_y")) - 1.0)
	_p.set("hp", 3)
	_b.call("_surface")
	_p.set("hp", 3)
	_calm()
	_b.set("_grab_dmg", 0.0)
	await _frames(40)
	var lm = _e.get("_leech")
	var held := int(_b.get("mode")) == int(_mode["GRAB"]) and float((lm.get("_now") as PackedFloat32Array)[17]) > 0.9
	var ends: Array[PackedFloat32Array] = []
	for from: Array in [[0.0, 0.0, 0.0, 0.0, 0.0], [2.0, 1.0, -3.0, 3.0, -2.0], [-1.0, -1.0, 3.0, -3.0, 3.0]]:
		lm.set("_fix", PackedFloat32Array(from))
		for i in 120:
			lm.call("_apply", 0.0, 1.0 / 60.0)
		ends.append((lm.get("_last") as PackedFloat32Array).duplicate())
	var off := 0.0                                                 # ° największej różnicy kąta osi między drogami
	for k in [1, 2]:
		for j in [3, 4, 5, 6]:
			off = maxf(off, absf(ends[k][j] - ends[0][j]))
	_b.call("_release", true)
	_calm()
	await _frames(30)
	_p.set("_invuln", 999.0)
	_ok(held and off <= 3.0, "trzymanie wygląda tak samo po każdym ugryzieniu (kąty osi z trzech dróg różnią się najwyżej o %.1f°)" % off)

func _spit_and_hits(at: float) -> void:
	await _surf(at, -120.0, 64.0)
	await _frames(20)
	var st := _stats()
	_b.set("mode", int(_mode["UP"]))
	_b.call("_event", "spit")
	_calm()
	await _watch(st, 70, true)
	for i in 3:
		_b.set("_react_cd", 0.0)
		_b.call("take_hit", {"amount": 1.0, "pos": _b.global_position, "dir": Vector2.RIGHT, "w": 0})
		await _watch(st, 20, true)
	_ok(not (_tail["mi"] as MeshInstance3D).visible, "poza chwytem ogona nie widać")
	_verdict("plucie i trafienia", st)

## Czas do wynurzenia: zapowiedź, potem ugryzienie; gracz stoi (albo ucieka) w zadanym miejscu.
func _wind(at: float, dx: float, up: float) -> void:
	_p.set("_invuln", 999.0)
	await _surf(at, dx, up)
	_b.set("mode", int(_mode["WIND"]))
	_b.call("_event", "windup")
	for i in 24:
		_b.global_position.x = at
		_p.global_position = Vector2(at + dx, float(_b.get("surf_y")) - 1.0 - up)
		await process_frame

## Środek paszczy względem Pijawki, px w bok i nad taflą.
func _mouth_px() -> Vector2:
	var m := _sk.global_transform * (_e.get("_leech").get("mouth") as Vector3)
	return Vector2(m.x / PX - _b.global_position.x, m.y / PX + float(_b.get("surf_y")))

## Ugryzienie a trafienie z serwera: do ugryzionego paszcza sięga (także daleko na brzeg i gdy ucieka), a przed tym, kto uskoczył, kończy się wcześniej.
func _bite(nm: String, at: float, dx: float, up: float, run: float) -> void:
	await _wind(at, dx, up)
	var st := _stats()
	_p.set("hp", 1)                                                # z jednym HP ugryzienie nie kończy się chwytem
	if nm.contains("z drugiej strony"):
		_b.set("_face_left", dx > 0.0)                                 # co-op: w zapowiedzi patrzyła na bliższego gracza, którego ugryzienie nie sięga
	_b.call("_surface")
	_p.set("hp", 3)
	_calm()
	var hit := bool(_b.call("_strike_hits", _p, at))
	var near := INF
	var x := at + dx
	for i in 45:
		x += run / 60.0 if absf(x - at) < 50.0 else 0.0
		_p.global_position = Vector2(x, float(_b.get("surf_y")) - 1.0 - up)
		await _watch(st, 1, true)
		if i < 20:
			near = minf(near, (_mouth_px() - Vector2(x - at, up + 1.55 / PX)).length() * PX)
	_ok(near <= BITE if hit else near >= DODGE, "%s (%+.0f px): %s, paszcza najbliżej %.2f m od barków" % [nm, dx, "ugryziony" if hit else "nietrafiony", near])
	_b.set("mode", int(_mode["SUB"]))
	_b.call("_begin_dive")
	await _watch(st, 40)
	_verdict(nm, st, EMPTY_ARCH if absf(dx) > 30.0 or run != 0.0 else EMPTY)

## Kwas startuje ze środka paszczy.
func _acid(nm: String, at: float, dx: float) -> void:
	await _surf(at, dx, 64.0)
	_b.set("_face_left", dx < 0.0)
	_b.set("_spit_aim", _p.global_position)
	_b.set("mode", int(_mode["WIND"]))
	_b.set("_spit_pending", true)
	_b.call("_event", "windup")
	await _frames(30)
	for a in get_nodes_in_group("acid"):
		a.free()
	_b.call("_spit")
	_calm()
	var st := _stats()
	var off := INF
	for i in 40:
		await _watch(st, 1, true)
		for a: Node2D in get_nodes_in_group("acid"):
			if off == INF:
				var back := a.global_position - (a.get("vel") as Vector2) * float(a.get("_t"))          # miejsce startu, jeśli zdążył zrobić krok
				off = (_mouth_px() - Vector2(back.x - _b.global_position.x, float(_b.get("surf_y")) - back.y)).length() * PX
	_ok(off <= ACID, "plucie, %s: kwas startuje %.2f m od środka paszczy" % [nm, off])
	_b.set("mode", int(_mode["SUB"]))
	_b.call("_begin_dive")
	await _watch(st, 40)
	_verdict("plucie, " + nm, st)

## Trafienie w każdej fazie ataku: szarpnięcie nie wbija łba w wysoką kładkę i nie jest skokiem.
func _hits(at: float) -> void:
	var st := _stats()
	for c in [["surface", 6], ["surface", 14], ["surface", 25], ["spit", 6], ["spit", 16], ["spit", 24], ["dive", 2]]:
		await _wind(at, -14.0, 0.0)
		_b.set("mode", int(_mode["UP"]))
		_b.call("_event", String(c[0]) if c[0] != "dive" else "surface", int(_p.get("player_id")))
		_calm()
		await _watch(st, 50 if c[0] == "dive" else int(c[1]))
		_b.set("_react_cd", 0.0)
		_b.call("take_hit", {"amount": 1.0, "pos": _b.global_position, "dir": Vector2.RIGHT, "w": 0})
		if c[0] == "dive":
			await _watch(st, int(c[1]))
			_b.set("mode", int(_mode["SUB"]))
			_b.call("_begin_dive")
		await _watch(st, 24)
		_b.set("mode", int(_mode["SUB"]))
	_verdict("trafienia w atakach", st)

## Gracz przechodzi na drugą stronę: ciało obraca się przez kamerę, a podstawa zostaje w basenie; także tuż po trafieniu, gdy łeb jeszcze się szarpie.
func _turn(nm: String, at: float) -> void:
	await _wind(at, -30.0, 0.0)
	_b.set("mode", int(_mode["UP"]))
	_b.call("_set_anim", "")
	_calm()
	await _frames(50)
	var st := _stats()
	var side := -1.0
	for gap: int in [0, 0, 2, 4, 6, 8]:                               # klatek od trafienia do obrotu (0 — bez trafienia)
		side = -side
		if gap > 0:
			_b.set("_react_cd", 0.0)
			_b.call("take_hit", {"amount": 1.0, "pos": _b.global_position, "dir": Vector2.RIGHT, "w": 0})
			await _watch(st, gap, true)
		_p.global_position.x = at + side * 30.0
		await _watch(st, 45, true)
		_ok(bool(_b.get("_face_left")) == (side < 0.0) and is_equal_approx(float(_e.get("_leech").call("value", "side")), float(side < 0.0)), "obrót, %s: zwrócona do gracza%s" % [nm, " (%d klatki po trafieniu)" % gap if gap > 0 else ""])
	_b.set("mode", int(_mode["SUB"]))
	_b.call("_begin_dive")
	await _watch(st, 40)
	_verdict("obrót, " + nm, st)

## Zapowiedź plucia ma inną sylwetkę niż zapowiedź ugryzienia: nabrzmiałe gardło i łeb wychylony do znacznika. Miara: obrys nad taflą.
func _spit_look(at: float) -> void:
	var got := {}
	for spit: bool in [false, true]:
		await _wind(at, 90.0 if spit else 14.0, 64.0 if spit else 0.0)
		_b.set("_face_left", false)
		_b.set("spit_mark", _p.global_position if spit else Vector2.INF)
		_b.set("_spit_pending", spit)
		await _frames(40)
		var box := Rect2()
		var mid := 0.0
		var n := 0
		for q in _skin(_body, _some):
			if q.y > 0.0:
				var k := Vector2(q.x - at * PX, q.y)
				box = box.expand(k) if n > 0 else Rect2(k, Vector2.ZERO)
				mid += k.x
				n += 1
		got[spit] = [box.size.x, box.end.y, box.end.x, mid / float(maxi(n, 1))]
	_b.set("spit_mark", Vector2.INF)
	_b.set("_spit_pending", false)
	_b.set("mode", int(_mode["SUB"]))
	_ok(float(got[true][1]) - float(got[false][1]) > 0.4 and float(got[true][3]) - float(got[false][3]) > 0.25,
		"zapowiedź plucia ma inną sylwetkę niż ugryzienia: szerokość, szczyt, przód i środek %s zamiast %s m" % [str(got[true].map(func(q: float) -> float: return snappedf(q, 0.01))), str(got[false].map(func(q: float) -> float: return snappedf(q, 0.01)))])

## Trafienie pcha łeb w stronę lotu kuli: z przodu w tył, od tyłu w przód. U klienta kierunek przychodzi w `_sync`.
func _shot_way(at: float) -> void:
	var moved := {}
	for left: bool in [false, true]:
		for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT]:
			await _wind(at, -60.0 if left else 60.0, 64.0)
			_b.set("mode", int(_mode["UP"]))
			_b.call("_set_anim", "")
			_calm()
			await _frames(50)
			var x0 := _mouth_px().x
			_b.set("_react_cd", 0.0)
			_b.call("take_hit", {"amount": 1.0, "pos": _b.global_position, "dir": dir, "w": 0})
			var most := 0.0
			for i in 12:
				await process_frame
				if absf(_mouth_px().x - x0) > absf(most):
					most = _mouth_px().x - x0
			moved["%s, kula w %s" % ["w lewo" if left else "w prawo", "lewo" if dir.x < 0.0 else "prawo"]] = snappedf(most, 0.1)
	_b.set("mode", int(_mode["SUB"]))
	_ok(moved.keys().all(func(k: String) -> bool: return float(moved[k]) * (-1.0 if k.ends_with("lewo") else 1.0) > 2.0), "trafienie odrzuca łeb w stronę lotu kuli (px): %s" % str(moved))

## Wysoka fala: nic poniżej jej tafli nie wystaje przed ścianę wody — w ugryzieniu, spoczynku, obrocie, chwycie, pluciu i nurkowaniu.
func _tide(at: float) -> void:
	var top := float(_b.get("SURGE_H")) * PX
	_b.set("surge_state", "on")
	_b.set("_surge_t", 2.0)
	var hold := func() -> void:
		_b.set("surge_state", "on")
		_b.set("_surge_t", 2.0)
		_calm()
	for c in [["ugryzienie", -14.0, "surface", 1, 0.0], ["chwyt", 14.0, "surface", 3, 0.0], ["plucie", -90.0, "spit", 3, 0.9]]:      # na końcu chwila kołysania: najgorsza z ośmiu
		await _wind(at, c[1], 0.0 if c[2] == "surface" else 64.0)
		_e.get("_leech").set("_t", c[4])
		hold.call()
		await _frames(10)
		_p.set("hp", c[3])
		if c[2] == "surface":
			_b.call("_surface")
		else:
			_b.set("mode", int(_mode["UP"]))
			_b.call("_event", "spit")
		_p.set("hp", 3)
		var worst := -INF
		var when := ""
		var n := 0
		var was := PackedVector3Array()
		var slide := 0.0
		var slide_at := ""
		for i in 150:
			hold.call()
			if i == 60 and c[0] != "chwyt":
				_p.global_position.x = at - float(c[1])                       # w spoczynku obraca się za graczem
			if i == 120:
				if c[0] == "chwyt":
					_b.call("_release", true)
				else:
					_b.set("mode", int(_mode["SUB"]))
					_b.call("_begin_dive")
			await process_frame
			if not _e.visible:
				was = PackedVector3Array()
				continue
			n += 1
			var p := _skin(_body, _some)
			if i >= 50 and _moved(was, p) > slide:                         # po wyrzucie: obrót, trzymanie i nurek
				slide = _moved(was, p)
				slide_at = "%s, kl. %d" % [_e.get("_leech").get("_anim"), i]
			was = p
			for q in p:
				if q.y < top - 0.1 and q.z > worst:
					worst = q.z
					when = "%s %.1f, y %.1f, kl. %d, obrót %.2f" % [_e.get("_leech").get("_anim"), float(_e.get("_leech").get("_fr")), q.y, i, float(_e.get("_leech").call("value", "side"))]
		_ok(n > 100 and worst <= WAVE_Z, "wysoka fala, %s: zanurzone ciało nie wystaje przed ścianę wody (Z %.2f z %.2f m: %s)" % [c[0], worst, WAVE_Z, when])
		_ok(slide > 0.01 and slide <= SLIDE, "wysoka fala, %s: obrót i nurek bez skoku (skóra średnio %.2f m na klatkę: %s)" % [c[0], slide, slide_at])
	_b.set("surge_state", "idle")
	_b.set("mode", int(_mode["SUB"]))
	_calm()

## `turn` > 0: gracz przechodzi na drugą stronę, a śmierć przychodzi tyle klatek później, w trakcie obrotu.
func _death(nm: String, at: float, dx: float, grab: bool, turn := 0) -> void:
	_b.call("reset_enemy")
	await _frames(10)
	get_first_node_in_group("mission").call("_start_boss")
	_b.set("state", 1)
	_b.set("max_hp", 1000.0)
	_b.set("hp", 1000.0)
	_b.set("_hide_t", -1.0)
	_b.visible = true
	_calm()
	await _surf(at, dx, 0.0)
	_b.set("mode", int(_mode["UP"]))
	if grab:
		_b.call("_begin_grab", _p)                                     # zabita w chwycie: puszcza ofiarę, ogon się zsuwa, ciało tonie
	_calm()
	await _frames(50)
	var coiled := (_tail["mi"] as MeshInstance3D).visible
	if turn > 0:
		_p.global_position.x = at - dx
		await _frames(turn)
	var st := _stats()
	var heard: Dictionary = root.get_node("Audio").get("_last_ms")
	heard.erase("leech_fall")
	var early := false                                             # zwalenie do wody słychać z upadkiem ciała, nie wcześniej
	_b.call("_hit", 99999.0, true)
	var far := 0.0                                                 # najdalej od podstawy był pysk…
	var back := 0.0                                                # …i o tyle potem do niej wrócił
	var top := INF
	var was := INF                                                 # najwyższy punkt ciała klatkę temu…
	var high := 0.0                                                # …i w czasie leżenia
	var lies := 0.0                                                # …s leżenia na tafli i najszybsze tonięcie po nim
	var fast := 0.0
	var water: Object = ((_v.get("_leechfx") as Dictionary)[_b.get_instance_id()] as Array)[2]
	var ev := int(water.get("_ev_body"))
	var waves := 0
	var alive := 0.0                                               # fala skurczów w leżącym ciele
	var hit_t := -1.0
	var t := 0.0
	for i in 260:
		await _watch(st, 1)
		t = float(_e.get("_dead_t"))
		early = early or hit_t < 0.0 and not bool(_e.get("_death_hit")) and heard.has("leech_fall")
		if hit_t < 0.0 and bool(_e.get("_death_hit")):
			hit_t = t
			waves = posmod(int(water.get("_ev_body")) - ev, int(water.get("BODY_EV")))
		elif hit_t < 0.0:
			ev = int(water.get("_ev_body"))
		if grab and i == 40:
			_ok(coiled and _e.visible and not (_tail["mi"] as MeshInstance3D).visible, "%s: puszcza ofiarę, ogon znika, zanim ciało zatonie" % nm)
		if not _e.visible:
			break
		var m: Vector3 = _e.get("_leech").get("mouth")
		if i > 60:
			far = maxf(far, absf(m.x))
			back = maxf(back, far - absf(m.x))
		top = -INF
		for p in _skin(_body, _some):
			top = maxf(top, p.y)
		if hit_t >= 0.0 and t > hit_t + 0.1 and top > 0.0 and is_finite(was):
			var v := (was - top) * 60.0
			if absf(v) < 1.0:
				lies += 1.0 / 60.0
			if t > hit_t + 0.7:
				fast = maxf(fast, v)
			elif t > hit_t + 0.2:
				high = maxf(high, top)
				for b in range(1, 9):
					var girth := _sk.get_bone_global_pose(_sk.find_bone("spine_%02d" % b)).basis.get_scale()
					alive = maxf(alive, absf(girth.x - 1.0))
		was = top
	_ok(_e.get("_ragdoll") == null and far > 2.5 and back <= 0.5, "%s: bez ragdolla, pada %s i tonie, nie cofając się (pysk %.1f m od podstawy, wraca o %.2f m)" % [nm, "na wznak" if String(_e.get("_leech").get("_anim")) == "death_back" else "w przód", far, back])
	_ok(hit_t > 0.9 and hit_t < 1.4 and waves >= 3 and lies >= 0.35 and fast < 2.0,
		"%s: uderza o taflę po %.2f s z pluskiem (%d), leży %.2f s i tonie najwyżej %.1f m/s" % [nm, hit_t, waves, lies, fast])
	_ok(not early and heard.has("leech_fall"), "%s: zwalenie do wody słychać dopiero z upadkiem ciała" % nm)
	_ok(high > 0.0 and high <= FLAT and alive < 0.005, "%s: leży płasko (najwyżej %.2f m nad taflą) i bezwładnie (skurcze %.3f)" % [nm, high, alive])
	if grab and minf(at - float(_b.get("pool_x0")), float(_b.get("pool_x1")) - at) > 70.0:      # przy końcu basenu za nią jest beton
		_ok(signf((_e.get("_leech").get("mouth") as Vector3).x) == (1.0 if dx < 0.0 else -1.0), "%s: wali się w drugą stronę niż ofiara" % nm)
	_ok(top < -0.1, "%s: znika całkiem pod wodą (najwyższy punkt %.2f m nad taflą)" % [nm, top])
	_verdict(nm, st)

## Zabita pod wodą (w świetle zadaje się jej tam 40% obrażeń): łeb wynurza się w drgawkach i tonie, ciało nie wyskakuje na całą wysokość.
func _death_low(at: float) -> void:
	_b.call("reset_enemy")
	await _frames(10)
	get_first_node_in_group("mission").call("_start_boss")
	_b.set("state", 1)
	_b.set("hp", 10.0)
	_b.set("max_hp", 1000.0)
	_b.set("_hide_t", -1.0)
	_b.visible = true
	await _surf(at, -60.0, 0.0)
	await _frames(20)
	_b.set("mode", int(_mode["SUB"]))
	var st := _stats()
	var heard: Dictionary = root.get_node("Audio").get("_last_ms")
	heard.erase("leech_fall")
	_b.call("_hit", 99999.0, false)
	var peak := -INF
	var seen := 0
	for i in 100:
		await _watch(st, 1)
		seen += int(_e.visible)
		peak = maxf(peak, (_e.get("_leech").get("mouth") as Vector3).y)
	_ok(not heard.has("leech_fall"), "zabita pod wodą: tonie bez odgłosu padającego ciała")
	_ok(int(_b.get("state")) == 2 and seen > 30 and peak > 0.6 and peak <= LOW_TOP and float(st["jump"]) <= JUMP,
		"zabita pod wodą: łeb wynurza się najwyżej %.2f m i tonie, bez skoku (%.2f m na klatkę, widoczna %d klatek)" % [peak, st["jump"], seen])

## Zabita poza kadrem: nad wodą jej upadek i tak słychać, pod wodą nie.
func _death_far(at: float, up: bool) -> void:
	_b.call("reset_enemy")
	await _frames(10)
	get_first_node_in_group("mission").call("_start_boss")
	_b.visible = true
	await _surf(at, -20.0, 0.0)
	_b.global_position.x = float(_b.get("pool_x1")) - 10.0
	_b.set("mode", int(_mode["UP" if up else "SUB"]))
	_calm()
	await _frames(5)
	var hidden := not _e.visible
	var heard: Dictionary = root.get_node("Audio").get("_last_ms")
	heard.erase("leech_fall")
	_b.call("_hit", 99999.0, up)
	await _frames(40)
	var early := heard.has("leech_fall")
	await _frames(60)
	_ok(hidden and not early and heard.has("leech_fall") == up, "zabita poza kadrem %s: %s" % ["nad wodą" if up else "pod wodą", "upadek słychać we właściwej chwili" if up else "tonie bez plusku"])

## Najmniejszy wymiar przekroju kawałka ciała w poprzek osi (średnie odchylenie w najcieńszym z 8 kierunków).
func _thick(p: PackedVector3Array, axis: Vector3) -> float:
	var c := Vector3.ZERO
	for q in p:
		c += q / float(p.size())
	var u := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.8 else Vector3.RIGHT).normalized()
	var w := axis.cross(u)
	var least := INF
	for k in 8:
		var d := u * cos(PI * float(k) / 8.0) + w * sin(PI * float(k) / 8.0)
		var s := 0.0
		for q in p:
			s += absf((q - c).dot(d))
		least = minf(least, s / float(p.size()))
	return least

func _stats() -> Dictionary:
	return {"n": 0, "stretch": 0.0, "squash": INF, "at": "", "back": INF, "top": -INF, "bz": Vector2(INF, -INF), "in": INF, "cut": INF, "thin": INF, "thin_at": "", "bank": 0.0, "mouth": 0, "mouth_n": 0, "cover": 0.0, "cover_n": 0, "jump": 0.0, "last": Vector3.INF, "miss": "", "ring": 0.0, "ring_n": 0, "empty": 0.0, "empty_n": 0, "own": Vector3.ZERO}

func _watch(st: Dictionary, n: int, hit := false) -> void:
	for i in n:
		await process_frame
		if not _e.visible:
			st["last"] = Vector3.INF
			continue
		_measure(st, hit, i % 6 == 0)

func _measure(st: Dictionary, hit: bool, edges: bool) -> void:
	st["n"] += 1
	var now := "%s %.1f" % [_e.get("_leech").get("_anim"), float(_e.get("_leech").get("_fr"))]
	var p := _skin(_body, _some)
	var lo := INF
	var c := Vector3.ZERO
	var cn := 0
	for k in p.size():
		var q := p[k]
		if q.z < float(st["back"]):
			st["back"] = q.z
			st["back_at"] = now
		if q.y < -0.05 and q.y > -1.0:                    # w betonie brzegu
			var into := maxf(float(_b.get("pool_x0")) * PX - q.x, q.x - float(_b.get("pool_x1")) * PX)
			if into > float(st["bank"]):
				st["bank"] = into
				st["bank_at"] = "%s y %.2f" % [now, q.y]
		if q.y > float(st["top"]):
			st["top"] = q.y
			st["top_at"] = now
		lo = minf(lo, q.y)
		if absf(q.y) < 0.12 and _low[k] == 1:             # przekrój przy tafli, bez głowy schylonej do ofiary
			c += q
			cn += 1
			if q.z > (st["bz"] as Vector2).y:
				st["bz_at"] = now
			st["bz"] = Vector2(minf((st["bz"] as Vector2).x, q.z), maxf((st["bz"] as Vector2).y, q.z))
	st["cut"] = minf(float(st["cut"]), -lo)                       # dolny koniec ciała: ile pod taflą
	if cn > 0:
		c /= float(cn)
		if hit and int(_b.get("mode")) != int(_mode["SUB"]):          # kręgi, piana i korona tam, gdzie ciało przecina taflę
			var water: Object = ((_v.get("_leechfx") as Dictionary)[_b.get_instance_id()] as Array)[2]
			st["ring_n"] += 1
			var span := Vector2(INF, -INF)
			for q in _skin(_body, _trunk):
				if absf(q.y) < 0.12:
					span = Vector2(minf(span.x, q.x), maxf(span.y, q.x))
			var mid := 0.5 * (span.x + span.y)
			var ox := _b.global_position.x * PX
			if absf(float(water.get("_cx")) - mid) > float(st["ring"]):
				st["ring"] = absf(float(water.get("_cx")) - mid)
				st["ring_at"] = "%s, ciało %.2f…%.2f (średnia %.2f), woda %.2f" % [now, span.x - ox, span.y - ox, c.x - ox, float(water.get("_cx")) - ox]
		var near := minf(c.x - float(_b.get("pool_x0")) * PX, float(_b.get("pool_x1")) * PX - c.x)
		if near < float(st["in"]):
			st["in"] = near
			st["in_at"] = "%s n=%d" % [now, cn]
	var mouth: Vector3 = Transform3D(Basis.IDENTITY, Vector3(0.0, float(_b.get("surf_y")) * PX, 0.0)) * _sk.global_transform * (_e.get("_leech").get("mouth") as Vector3)
	var own := Vector3(_sk.global_position.x, 0.0, _sk.global_position.z)
	var last: Vector3 = st["last"]
	var burst := String(_e.get("_leech").get("_anim")) in ["strike", "spit"] and float(_e.get("_leech").get("_fr")) < 3.2      # wyrzut z wody i kwasu ma być gwałtowny
	if last.is_finite() and not burst:                    # w świecie albo względem płynącego ciała: samo cofnięcie po puszczeniu pilnuje test_leech_view
		var step := minf(mouth.distance_to(last), (mouth - own).distance_to(last - (st["own"] as Vector3)))
		if step > float(st["jump"]):
			st["jump"] = step
			st["jump_at"] = now
	var slide := _moved(st.get("skin", PackedVector3Array()), p) if last.is_finite() and not burst else 0.0      # odbicie lustrem zostawia oś i paszczę na miejscu, a przerzuca skórę
	if slide > float(st.get("slide", 0.0)):
		st["slide"] = slide
		st["slide_at"] = now
	st["skin"] = p
	st["last"] = mouth
	st["own"] = own
	if hit and int(_b.get("mode")) != int(_mode["SUB"]):
		var r: RectangleShape2D = _b.get("_rect")
		var at: Vector2 = (_b.get("_shape") as Node2D).global_position
		var box := Rect2((at - r.size * 0.5) * PX, r.size * PX)
		box.position.y = -(at.y + r.size.y * 0.5 - float(_b.get("surf_y"))) * PX          # y w górę od tafli
		st["mouth_n"] += 1
		if box.has_point(Vector2(mouth.x, mouth.y)):
			st["mouth"] += 1
		elif String(st["miss"]) == "":
			st["miss"] = "%s kl. %.1f: (%.0f, %.0f) px" % [_b.get("_anim"), float(_e.get("_leech").get("_fr")), (mouth.x - _b.global_position.x * PX) / PX, mouth.y / PX]
		var inside := 0
		var over := 0
		for q in p:
			if q.y > 0.0:
				over += 1
				inside += int(box.has_point(Vector2(q.x, q.y)))
		if over > 200:
			st["cover"] += float(inside) / float(over)
			st["cover_n"] += 1
			if edges:                                      # siatka co 4 px: ile pól strefy nie zasłania ciało
				var n := Vector2i((r.size / 4.0).ceil())
				var full := {}
				for q in p:
					if box.has_point(Vector2(q.x, q.y)):
						full[Vector2i(((Vector2(q.x, q.y) - box.position) / (4.0 * PX)).floor())] = true
				if OS.get_cmdline_user_args().has("--boxes"):
					var sgn := -1.0 if bool(_b.get("_face_left")) else 1.0
					var xs: Array[float] = []
					var ys: Array[float] = []
					for q in p:
						if q.y > 0.0:
							xs.append((q.x / PX - _b.global_position.x) * sgn)
							ys.append(q.y / PX)
					xs.sort()
					ys.sort()
					print("[BOX] %s x %.0f…%.0f góra %.0f | strefa %.0f…%.0f, %.0f pusta %.0f%%" % [now, xs[int(xs.size() * 0.01)], xs[int(xs.size() * 0.99)], ys[int(ys.size() * 0.99)],
						minf((box.position.x / PX - _b.global_position.x) * sgn, (box.end.x / PX - _b.global_position.x) * sgn), maxf((box.position.x / PX - _b.global_position.x) * sgn, (box.end.x / PX - _b.global_position.x) * sgn), box.end.y / PX,
						100.0 * (1.0 - float(full.size()) / float(n.x * n.y))])
				st["empty"] += 1.0 - float(full.size()) / float(n.x * n.y)
				st["empty_n"] += 1
	if edges:
		_edges(st)
		for bone: String in _ring:
			var r: Array = _ring[bone]
			var pose := _sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone(bone))
			var k := _thick(_skin(_body, r[0]), pose.basis.y.normalized()) / float(r[1])
			if k < float(st["thin"]):
				st["thin"] = k
				st["thin_at"] = "%s %s" % [bone, now]

## O ile średnio przesunęła się skóra nad wodą między klatkami [m]; 0, gdy wystaje sam czubek.
func _moved(was: PackedVector3Array, p: PackedVector3Array) -> float:
	var sum := 0.0
	var over := 0
	if was.size() == p.size():
		for k in p.size():
			if p[k].y > 0.0 and was[k].y > 0.0:
				sum += p[k].distance_to(was[k])
				over += 1
	return sum / float(over) if over > 200 else 0.0

## Rozciągnięcie i zgniecenie krawędzi nad wodą względem siatki spoczynkowej (co 7. trójkąt); bardzo krótkich nie liczy.
func _edges(st: Dictionary) -> void:
	var idx: PackedInt32Array = _body["i"]
	var rest: PackedVector3Array = _body["v"]
	var pick := PackedInt32Array()
	for t in range(0, idx.size() - 2, 3):
		for k in 3:
			pick.append(idx[t + k])
	var p := _skin(_body, pick)
	var r: Array[float] = []
	for t in range(0, pick.size(), 3):
		if maxf(p[t].y, maxf(p[t + 1].y, p[t + 2].y)) < -0.3:        # pod taflą nikt go nie zobaczy
			continue
		for k in 3:
			var a := pick[t + k]
			var b := pick[t + (k + 1) % 3]
			var l := rest[a].distance_to(rest[b])
			if l > 0.03:
				r.append(p[t + k].distance_to(p[t + (k + 1) % 3]) / l)
	r.sort()
	if r.is_empty():
		return
	var spare := int(float(pick.size()) * 0.001)                 # pojedyncze trójkąty (0,1% całej siatki, ile by jej nie wystawało) mogą być krańcowe
	var most := r[maxi(0, r.size() - 1 - spare)]
	if most > float(st["stretch"]):
		st["stretch"] = most
		st["stretch_at"] = "%s %.1f" % [_e.get("_leech").get("_anim"), float(_e.get("_leech").get("_fr"))]
	st["squash"] = minf(float(st["squash"]), r[mini(spare, r.size() - 1)])

func _verdict(nm: String, st: Dictionary, most_empty := EMPTY) -> void:
	var bz: Vector2 = st["bz"]
	_ok(int(st["n"]) > 60 and float(st["squash"]) >= EDGE.x and float(st["stretch"]) <= EDGE.y and float(st["thin"]) >= THICK,
		"%s: siatka cała (%d klatek, krawędzie ×%.2f…%.2f: %s, najcieńszy przekrój %.2f: %s)" % [nm, st["n"], st["squash"], st["stretch"], st.get("stretch_at"), st["thin"], st["thin_at"]])
	_ok(float(st["cut"]) > CUT and bz.x >= BASE_Z.x and bz.y <= BASE_Z.y and float(st["in"]) >= BASE_IN and float(st["bank"]) <= 0.02,
		"%s: ciało wychodzi z wody (dół %.1f m pod taflą, przekrój Z %.2f…%.2f, %.1f m od końca basenu: %s, w betonie %.2f m %s; %s)" % [nm, st["cut"], bz.x, bz.y, st["in"], st.get("in_at"), st["bank"], st.get("bank_at", ""), st.get("bz_at")])
	_ok(float(st["back"]) >= WALL_Z and float(st["top"]) / PX <= TOP, "%s: nic w ścianie, słupach ani wysokiej kładce (tył Z %.2f: %s, szczyt %.0f px: %s)" % [nm, st["back"], st.get("back_at"), float(st["top"]) / PX, st.get("top_at")])
	_ok(float(st["jump"]) <= JUMP and float(st.get("slide", 0.0)) <= SLIDE, "%s: bez skoku pozy (paszcza najwyżej %.2f m na klatkę: %s, skóra średnio %.2f m: %s)" % [nm, st["jump"], st.get("jump_at"), st.get("slide", 0.0), st.get("slide_at")])
	if int(st["ring_n"]) > 0:
		_ok(float(st["ring"]) <= RING, "%s: kręgi pod ciałem (najdalej %.2f m od jego środka przy tafli: %s)" % [nm, st["ring"], st.get("ring_at")])
	if int(st["mouth_n"]) > 0:
		var cover := float(st["cover"]) / maxf(float(st["cover_n"]), 1.0)
		_ok(float(st["mouth"]) >= 0.98 * float(st["mouth_n"]) and cover >= 0.93, "%s: paszcza w strefie trafień %d z %d klatek, ciało w %.0f%% %s" % [nm, st["mouth"], st["mouth_n"], 100.0 * cover, st["miss"]])
		var empty := float(st["empty"]) / maxf(float(st["empty_n"]), 1.0)
		_ok(int(st["empty_n"]) == 0 or empty <= most_empty, "%s: strefa trafień nie większa niż ciało (pusta w %.0f%%)" % [nm, 100.0 * empty])

## Odległość osi zwojów od ofiary w poziomie, m.
func _coil_off() -> float:
	var span := Vector2(INF, -INF)
	for i in 22:
		var at := (_sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("tail_%02d" % i))).origin
		if at.y + float(_b.get("surf_y")) * PX > 0.30:
			span = Vector2(minf(span.x, at.x), maxf(span.y, at.x))
	return absf(0.5 * (span.x + span.y) - _p.global_position.x * PX) if span.x < INF else 0.0

## Średni promień zwojów wokół ofiary, m.
func _coil_r() -> float:
	var r := 0.0
	var n := 0
	for i in 22:
		var at := (_sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("tail_%02d" % i))).origin + Vector3(0.0, float(_b.get("surf_y")) * PX, 0.0)
		if at.y > 0.15:
			r += Vector2(at.x - _p.global_position.x * PX, at.z).length()
			n += 1
	return r / float(maxi(n, 1))

## Ile razy ogon nad taflą owija się wokół ofiary.
func _coil_turns() -> float:
	var turns := 0.0
	var prev := NAN
	for i in 22:
		var at := (_sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("tail_%02d" % i))).origin + Vector3(0.0, float(_b.get("surf_y")) * PX, 0.0)
		if at.y < 0.15:
			continue
		var a := Vector2(at.x - _p.global_position.x * PX, at.z).angle()
		if not is_nan(prev):
			turns += angle_difference(prev, a)
		prev = a
	return absf(turns) / TAU

## Ogon w chwycie: osobna siatka w warstwie graczy (zwój z przodu zasłania ofiarę), owija ją ponad pełny raz i nie wchodzi w nią.
func _grab_checks(nm: String) -> void:
	var mi: MeshInstance3D = _tail["mi"]
	var feet := Vector3(_p.global_position.x * PX, 0.0, 0.0)
	var turns := 0.0
	var least := INF
	var prev := NAN
	var stone := 0.0
	var wet := INF
	var ends := Vector2(float(_b.get("pool_x0")), float(_b.get("pool_x1"))) * PX
	for i in 22:
		var at := (_sk.global_transform * _sk.get_bone_global_pose(_sk.find_bone("tail_%02d" % i))).origin + Vector3(0.0, float(_b.get("surf_y")) * PX, 0.0)
		wet = minf(wet, at.y)
		if at.x < ends.x or at.x > ends.y:
			stone = maxf(stone, 0.08 - at.y)
		if at.y < 0.15:
			continue
		var d := Vector2(at.x - feet.x, at.z)
		least = minf(least, d.length())
		if not is_nan(prev):
			turns += angle_difference(prev, d.angle())
		prev = d.angle()
	_ok(mi.visible and mi.layers == 2 and absf(turns) > TAU and least > 0.25, "%s: ogon w warstwie graczy owinięty wokół ofiary (%.1f obrotu, najbliżej %.2f m od jej osi)" % [nm, absf(turns) / TAU, least])
	_ok(wet < -0.25 and _tail_low() >= -TAIL_DEEP and stone <= 0.0 and _tail_bank() <= 0.03, "%s: ogon wychodzi z wody (%.2f m pod taflą, skóra %.2f m) i nie przechodzi przez beton (oś %.2f m, skóra %.2f m)" % [nm, -wet, -_tail_low(), stone, _tail_bank()])

## Ile skóry ogona wchodzi w beton brzegu: najdalej za końcem basenu poniżej chodnika, m. Warstwa graczy rysuje się na nim, więc ten kawałek widać.
func _tail_bank() -> float:
	var ends := Vector2(float(_b.get("pool_x0")), float(_b.get("pool_x1"))) * PX
	var into := 0.0
	for p in _skin(_tail):
		if p.y < -0.04:
			into = maxf(into, maxf(ends.x - p.x, p.x - ends.y))
	return into

## Jaką część sylwetki ofiary (0,5 m × 1,7 m, siatka co 5 cm) zasłania skóra ogona przed nią: [całość, głowa i barki]. Ciało rysuje się pod warstwą
## graczy, więc zasłonić może tylko ogon.
func _hidden() -> Vector2:
	var p := _skin(_tail)
	var idx: PackedInt32Array = _tail["i"]
	var fx := _p.global_position.x * PX
	var full := {}
	for t in range(0, idx.size(), 3):
		var a := p[idx[t]]
		var b := p[idx[t + 1]]
		var c := p[idx[t + 2]]
		if a.z + b.z + c.z < 0.0:
			continue
		var tri := [Vector2(a.x - fx, a.y), Vector2(b.x - fx, b.y), Vector2(c.x - fx, c.y)]
		var lo: Vector2 = (tri[0] as Vector2).min(tri[1]).min(tri[2])
		var hi: Vector2 = (tri[0] as Vector2).max(tri[1]).max(tri[2])
		for x in range(maxi(int(floor((lo.x + 0.25) / 0.05)), 0), mini(int(floor((hi.x + 0.25) / 0.05)), 9) + 1):
			for y in range(maxi(int(floor(lo.y / 0.05)), 0), mini(int(floor(hi.y / 0.05)), 33) + 1):
				if Geometry2D.point_is_inside_triangle(Vector2(float(x) * 0.05 - 0.225, float(y) * 0.05 + 0.025), tri[0], tri[1], tri[2]):
					full[Vector2i(x, y)] = true
	var head := full.keys().filter(func(k: Vector2i) -> bool: return k.y >= 25).size()
	return Vector2(float(full.size()) / 340.0, float(head) / 90.0)

## Najniższy punkt skóry ogona, m od tafli.
func _tail_low() -> float:
	var low := INF
	for p in _skin(_tail):
		low = minf(low, p.y)
	return low
