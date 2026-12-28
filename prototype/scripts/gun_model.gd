extends RefCounted
## Model 3D broni z częściami (GUNSMITH_PLAN.md etap 2b, od 1.7.320): broń bazowa `gun_<klucz>.glb` ma podzespoły w osobnych węzłach
## (`gun_<klucz>__mag`, `__stock`, `__front`, `__muzzle` — tools/gun_proc.py, `with comp(...)`), a części z modelem to osobne pliki
## `gunpart_<id>.glb` + `.json` {mount, hides, muzzle, muzzle_add} z tego samego generatora i w tej samej skali.
##
## Składanie: podzespoły, które część zastępuje (`hides`), znikają; część „frame” (magazynek, kolba, przód z lufą) siedzi w układzie broni,
## część „muzzle” (tłumik, płomieniotłumik, lufa z portami) — na wylocie założonej lufy. Fabryczne urządzenie wylotowe (`__muzzle`) jedzie razem
## z wylotem, gdy lufa jest dłuższa albo krótsza. Wylot pocisku (`muzzle`) = wylot lufy + o ile część wydłuża broń za nim (`muzzle_add`).
## Części bez modelu (np. dławik w środku lufy, mechanizm) nie zmieniają wyglądu.

const DIR := "res://art/char3d/"
const Parts := preload("res://scripts/parts.gd")

static var _pinfo: Dictionary = {}

## Dane modelu części w układzie Godota (x wzdłuż lufy, y w górę) albo pusty słownik, gdy część nie ma modelu.
static func part_info(id: String) -> Dictionary:
	if _pinfo.has(id):
		return _pinfo[id]
	var out := {}
	var path := DIR + "gunpart_%s.json" % id
	if FileAccess.file_exists(path) and ResourceLoader.exists(DIR + "gunpart_%s.glb" % id):
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
		out = {"mount": String(d.get("mount", "frame")), "hides": Array(d.get("hides", [])), "muzzle_add": float(d.get("muzzle_add", 0.0))}
		if d.has("muzzle"):
			var a: Array = d["muzzle"]
			out["muzzle"] = Vector3(float(a[0]), float(a[2]), -float(a[1]))       # Blender (x, y, z) → Godot (x, z, −y)
	_pinfo[id] = out
	return out

static func has_model(id: String) -> bool:
	return not part_info(id).is_empty()

## Wylot lufy z częściami `ids` (przód z lufą może go przesunąć) — bez urządzeń wylotowych.
static func barrel_muzzle(base_muzzle: Vector3, ids: Array) -> Vector3:
	var m := base_muzzle
	for id in ids:
		var pi := part_info(String(id))
		if pi.has("muzzle"):
			m = pi["muzzle"]
	return m

## Wylot pocisku: wylot lufy + wydłużenie za nim (tłumik, płomieniotłumik).
static func muzzle(base_muzzle: Vector3, ids: Array) -> Vector3:
	var add := 0.0
	for id in ids:
		add += float(part_info(String(id)).get("muzzle_add", 0.0))
	return barrel_muzzle(base_muzzle, ids) + Vector3(add, 0.0, 0.0)

## Model bazowy broni: wczytany raz i trzymany. Dawniej po wipe nowa postać wczytywała broń od nowa (stara zwolniła ostatnią
## referencję, więc model wypadał z cache'u zasobów) — przestój do 110 ms w chwili odrodzenia (pomiar --perf 2026-10-23: gun_ciegno6, gun_kilof).
## Trzymane są tylko bronie i części użyte na tej mapie (`release_unused`). Broń z ekwipunku graczy i jej zamontowane części wczytują się w tle (`warm`, view3d
## co sekundę), zanim pierwszy raz trafią do ręki — maczeta przy pierwszym cięciu w misji to był przestój 50 ms (pomiar --perf 2026-10-23,
## z1_m3), lufa RPK i bęben M-83 na starcie misji 143 ms (2026-10-26).
static var _scenes := {}
static var _pending := {}            ## ścieżka → true: zlecenie ResourceLoader.load_threaded_request czeka na odbiór
static var _map_n := 0               ## która mapa z kolei (`new_map`)
static var _used := {}               ## ścieżka modelu → `_map_n` z chwili ostatniego zapytania o niego

static func scene(path: String) -> PackedScene:
	_used[path] = _map_n
	if not _scenes.has(path):
		if _pending.has(path):
			_pending.erase(path)
			_scenes[path] = ResourceLoader.load_threaded_get(path) as PackedScene       # czeka na wątek, jeśli jeszcze wczytuje
		if _scenes.get(path) == null:
			_scenes[path] = load(path) as PackedScene
	return _scenes[path]

## Zleca wczytanie modelu w tle (nic, jeśli już jest albo jest w drodze).
static func warm(path: String) -> void:
	_used[path] = _map_n
	if _scenes.has(path) or _pending.has(path) or not ResourceLoader.exists(path):
		return
	if ResourceLoader.load_threaded_request(path) == OK:
		_pending[path] = true

## Czy model jest już w pamięci. Jeśli nie, zleca wczytanie w tle i odbiera je, gdy wątek skończy — widok 3D stawia broń leżącą na ziemi
## dopiero wtedy (pierwsza broń LR-7 z ziemi to był przestój 170 ms, --hitchtest 2026-10-31). Nieudane zlecenie: true (scene() wczyta zwykłym load()).
static func is_ready(path: String) -> bool:
	_used[path] = _map_n
	if _scenes.has(path):
		return true
	warm(path)
	if not _pending.has(path):
		return true
	var st := ResourceLoader.load_threaded_get_status(path)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return false
	_pending.erase(path)
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		_scenes[path] = ResourceLoader.load_threaded_get(path) as PackedScene
	return true

static var _poll_frame := -1

## Odbiera gotowe modele z wczytywania w tle; nieudane zlecenie znika (scene() wczyta model zwykłym load()). Posuwa też cięcie siatek
## zlecone przez `prepare`, o jeden krok na klatkę, ile by razy w niej wołać: najpierw odczyt wszystkich, bo każda klatka z odczytem czeka
## na kartę graficzną, potem po jednej gotowej części.
static func poll() -> void:
	if _poll_frame == Engine.get_process_frames():
		return
	_poll_frame = Engine.get_process_frames()
	if not _jobs.is_empty():
		if _jobs[0].task < 0:
			for job in _jobs:
				job.task = WorkerThreadPool.add_task(job.split.bind(job.read()))
		elif WorkerThreadPool.is_task_completed(_jobs[0].task) and _jobs[0].write():
			var job: Cut = _jobs.pop_front()
			WorkerThreadPool.wait_for_task_completion(job.task)
			if not _cuts.has(job.src) or _plain.erase(job.src):   # broń mogła trafić do ręki wcześniej
				_cuts[job.src] = job.out
	for path in _pending.keys():
		var st := ResourceLoader.load_threaded_get_status(String(path))
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_pending.erase(path)
			_scenes[path] = ResourceLoader.load_threaded_get(String(path)) as PackedScene
		elif st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_pending.erase(path)

static func pending() -> bool:
	return not _pending.is_empty() or not _jobs.is_empty()

## Zaczyna liczyć zapytania dla nowej mapy. Od teraz to, o co nikt nie zapyta, jest do oddania.
static func new_map() -> void:
	_map_n += 1

## Oddaje modele, o które nikt nie zapytał od `new_map`, i wszystko, co z nich powstało. Przejrzenie dwunastu broni na ławie zostawiało
## 1,1 GB VRAM na całą następną misję (pomiar 1.7.1116). Wołać, gdy nowa mapa już stoi: broń graczy, wrogów i półek jest wtedy zapytana na
## nowo, więc zostaje tym samym zasobem i nic nie wczytuje się drugi raz. false — trwa wczytywanie albo cięcie w tle; sprzątanie musi
## poczekać, bo wynik trafiłby do wyrzuconego modelu.
static func release_unused() -> bool:
	if pending():
		return false
	for sig in _prepared.keys():
		if _prepared[sig][2] != _map_n:
			_prepared.erase(sig)
	for made: Dictionary in [_cuts, _plain]:
		for src: Mesh in made.keys():
			if not in_use(src):
				made.erase(src)
	for path in _used.keys():
		if _used[path] != _map_n:
			_used.erase(path)
			_scenes.erase(path)
	return true

## Czy siatka albo materiał należy do modelu, o który ktoś zapytał na tej mapie.
static func in_use(res: Resource) -> bool:
	return _used.get(_model_of(res)) == _map_n

## Plik modelu, z którego pochodzi siatka albo materiał. Kawałek z `cut` nie ma swojej ścieżki, więc niesie ją w metadanych.
static func _model_of(res: Resource) -> String:
	return String(res.get_meta(&"model")) if res.has_meta(&"model") else res.resource_path.get_slice("::", 0)

static var _prepared := {}               ## broń z częściami → [ostatnie z jej cięć albo null, materiały dobudowanych części, `_map_n` ostatniego pytania, ścieżki modeli]

## Przygotowuje broń, zanim trafi do ręki: model i części wczytuje w tle, a potem składa próbny egzemplarz, żeby zlecić cięcie siatek, które
## robi `build` i `bind` (mechanizm danego widoku). Wołać, aż zwróci true — wtedy zmiana na tę broń niczego już nie wczytuje ani nie tnie.
static func prepare(key: String, ids: Array, bind: Callable, src_dir := DIR) -> bool:
	if pending():
		poll()
	var sig := "%s%s%s" % [src_dir, key, ids]
	if not _prepared.has(sig):
		var path := src_dir + "gun_%s.glb" % key
		if not ResourceLoader.exists(path):
			path = DIR + "gun_%s.glb" % key
			if not ResourceLoader.exists(path):
				return true
		var paths: Array = [path] + ids.map(func(id) -> String: return DIR + "gunpart_%s.glb" % id)
		var ready := true
		for p: String in paths:
			ready = is_ready(p) and ready
		if not ready or not _jobs.is_empty():                    # próbne egzemplarze po jednym, żeby nie stanęły w jednej klatce
			return false
		_ahead = true
		var gun := build(key, ids, Vector3.ZERO, 0, 0, src_dir)
		bind.call(gun)
		var mats: Array = []                                     # bez żadnego użytkownika silnik wyrzuca skompilowany shader, ok. 15 ms każdy
		for mi: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
			for s in mi.get_surface_override_material_count():
				mats.append(mi.get_active_material(s))
		gun.free()
		_ahead = false
		_prepared[sig] = [null if _jobs.is_empty() else _jobs.back(), mats, _map_n, paths]
	var made: Array = _prepared[sig]
	made[2] = _map_n
	for p: String in made[3]:
		_used[p] = _map_n
	return not _jobs.has(made[0])

## Odbiera wszystkie zlecenia wczytywania w tle (czeka na wątki). Przy zamykaniu gry: zlecenie nieodebrane przed wyjściem zostaje
## w ResourceLoaderze („ObjectDB instances leaked at exit”), a `poll` woła widok 3D, który po `Audio.quit_game` (pauza) już nie biegnie.
static func drain() -> void:
	for job in _jobs:
		if job.task >= 0:
			WorkerThreadPool.wait_for_task_completion(job.task)
	_jobs.clear()
	_plain.clear()
	_prepared.clear()
	for path in _pending.keys():
		_pending.erase(path)
		var ps := ResourceLoader.load_threaded_get(String(path)) as PackedScene
		if ps != null:
			_scenes[path] = ps

## Składa model broni `key` z częściami `ids` (Parts.decode). `base_muzzle` = wylot fabryczny (Char3D.gun_info). `notches` — nacięcia na kolbie
## (historia broni, GUNSMITH_PLAN §7.4), z czego `deep` głębokich (bossowie). `src_dir` — katalog modelu bazowego (strzelnica FPP: `fp/` z
## teksturami 4K; brak pliku — model z gry). Zwraca nowy węzeł (do dodania przez wołającego).
static func build(key: String, ids: Array, base_muzzle: Vector3, notches := 0, deep := 0, src_dir := DIR) -> Node3D:
	var path := src_dir + "gun_%s.glb" % key
	var root := scene(path if ResourceLoader.exists(path) else DIR + "gun_%s.glb" % key).instantiate() as Node3D
	var hide := {}
	for id in ids:
		for h in part_info(String(id)).get("hides", []):
			hide[String(h)] = true
	var bm := barrel_muzzle(base_muzzle, ids)
	for n in root.find_children("*__*", "MeshInstance3D", true, false):
		var compn := String(n.name).get_slice("__", 1)
		if hide.has(compn):
			n.get_parent().remove_child(n)
			n.free()
		elif compn == "muzzle":
			(n as Node3D).position += bm - base_muzzle          # fabryczne urządzenie wylotowe na końcu dłuższej / krótszej lufy
		elif compn == "saddle":
			_turn_left(n)
	if key == "srut8":
		_fill_tube(root)
	for id in ids:
		var pi := part_info(String(id))
		if pi.is_empty():
			continue
		var pn := scene(DIR + "gunpart_%s.glb" % id).instantiate() as Node3D
		if String(pi["mount"]) == "muzzle":
			pn.position = bm
		if (pi["hides"] as Array).has("saddle"):
			_turn_left(pn)
		pn.set_meta("part", String(id))
		pn.set_meta("replaces", pi["hides"])
		root.add_child(pn)
		if String(id) == "s8_tube":
			_strip_pump(pn)
	if notches > 0:
		add_notches(root, notches, deep)
	return root

## Ładownica boczna SRUT-8 (`saddle`, także część, która ją zastępuje) na lewą stronę komory: generator stawia ją po prawej, gdzie broń ma okno
## wyrzutowe. Obrót o 180° wokół pionu przez środek bryły zamiast odbicia (ujemna skala odwróciłaby ścianki), więc zajmuje ten sam odcinek x.
static func _turn_left(n: Node3D) -> void:
	n.transform *= Transform3D(Basis(Vector3.UP, PI), Vector3(2.0 * bounds(n).get_center().x, 0.0, 0.0))

## Obrys siatek węzła w jego własnym układzie.
static func bounds(n: Node3D) -> AABB:
	var list: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		list.append(n)
	var box := AABB()
	var first := true
	for m in list:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var bb: AABB = mi.mesh.get_aabb() if mi == n else _xf_in(mi, n) * mi.mesh.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	return box

## Rura magazynka SRUT-8 pod czółenkiem: siatka z generatora nie ma tam ścianek (x 0,35–0,56 m — w spoczynku zasłania je pompka), więc przy
## cofniętym czółenku przód lufy wisiał w powietrzu. Walec w tym samym promieniu, dziecko `__tube` — znika razem z rurą, gdy część ją zastępuje.
const TUBE_GAP := Vector2(0.34, 0.575)
const TUBE_Y := 0.0995
const TUBE_R := 0.0155

static var _tube_mesh: CylinderMesh

static func _fill_tube(root: Node3D) -> void:
	var tube := root.find_child("*__tube", true, false) as Node3D
	if tube != null:
		tube.add_child(_tube_fill())

## Siatka przedłużonego magazynka SRUT-8 ma wtopioną kopię czółenka: bez niej rusza się tylko czółenko broni, a rurę pod nim uzupełnia walec.
static func _strip_pump(part: Node3D) -> void:
	for n in part.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.mesh = cut(mi.mesh, 1, func(c: Vector3) -> int: return -1 if c.x > 0.3575 and c.x < 0.5895 else 0)[0]
	var fill := _tube_fill()
	fill.scale = Vector3(1.08, 1.12, 1.08)
	part.add_child(fill)

static func _tube_fill() -> MeshInstance3D:
	if _tube_mesh == null:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.13, 0.135, 0.145)
		m.metallic = 0.85
		m.roughness = 0.42
		_tube_mesh = CylinderMesh.new()
		_tube_mesh.top_radius = TUBE_R
		_tube_mesh.bottom_radius = TUBE_R
		_tube_mesh.height = TUBE_GAP.y - TUBE_GAP.x
		_tube_mesh.radial_segments = 20
		_tube_mesh.rings = 0
		_tube_mesh.material = m
	var mi := MeshInstance3D.new()
	mi.name = "tube_fill"
	mi.mesh = _tube_mesh
	mi.basis = Basis(Vector3.BACK, PI * 0.5)
	mi.position = Vector3((TUBE_GAP.x + TUBE_GAP.y) * 0.5, TUBE_Y, 0.0)
	return mi

## Luźny magazynek / zbiornik do upuszczenia przy przeładowaniu z pustego: kopia części `mags` modelu `gun` (te same siatki i materiały, bez
## wczytywania sceny — także magazynek z rusznikarni). Początek węzła jest w środku bryły (obrót w locie i odbicie od ziemi), a jego
## położenie w układzie broni zwraca meta `at`. Siatka z metą `knob` (boczny zawór zbiornika) nie liczy się do bryły: bryła na niej nie leży,
## tylko kładzie się nią do góry. Brak siatek → null.
static func loose_mag(gun: Node3D, mags: Array) -> Node3D:
	var root := Node3D.new()
	var box := AABB()
	var knob := AABB()
	for m in mags:
		if not is_instance_valid(m):
			continue
		var list: Array = (m as Node).find_children("*", "MeshInstance3D", true, false)
		if m is MeshInstance3D:
			list.append(m)
		for n in list:
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.has_meta("shadow_cast"):       # kopia samego cienia: ten sam magazynek drugi raz
				continue
			var c := MeshInstance3D.new()
			c.mesh = mi.mesh
			c.material_override = mi.material_override
			for si in mi.mesh.get_surface_count():
				c.set_surface_override_material(si, mi.get_surface_override_material(si))
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			c.transform = _xf_in(mi, gun)
			var bb: AABB = c.transform * mi.mesh.get_aabb()
			if mi.has_meta("knob"):
				knob = bb
			else:
				box = box.merge(bb) if box.has_volume() else bb
			root.add_child(c)
	if root.get_child_count() == 0:
		root.free()
		return null
	for c in root.get_children():
		(c as Node3D).position -= box.get_center()
	var axis := box.size.min_axis_index()
	root.set_meta("at", box.get_center())
	root.set_meta("ext", box.size * 0.5)
	root.set_meta("thin", axis)
	if knob.has_volume():
		var tip := knob.get_center() - box.get_center()
		tip[axis] += signf(tip[axis]) * knob.size[axis] * 0.5
		root.set_meta("knob", tip)
	return root

## Luźny magazynek po odbiciu kładzie się na płask zamiast zastygać na krawędzi: w pionie staje najcieńszy wymiar bryły (meta `thin`):
## z w magazynkach pudełkowych, ogniwach i zbiornikach, x w bębnach, które mają oś wzdłuż lufy. Zbiornik leżący na zaworze przetacza się
## wokół swojej długiej osi (x).
static func settle(n: Node3D, delta: float) -> void:
	var b := n.basis.orthonormalized()
	var axis := int(n.get_meta("thin", Vector3.AXIS_Z))
	var flat := b * Basis(Vector3.RIGHT, PI) if b[axis].y * (n.get_meta("knob", Vector3.ZERO) as Vector3)[axis] < 0.0 else b
	flat = Basis(Quaternion(flat[axis], Vector3.UP if flat[axis].y >= 0.0 else Vector3.DOWN)) * flat
	n.basis = Basis(Quaternion(b).slerp(Quaternion(flat), 1.0 - exp(-14.0 * delta)))

## Odległość środka luźnego magazynka od podłoża w jego obecnym obrocie: grubość i obrys w poprzek niej (też okrągły bęben) oraz zawór.
static func rest_height(n: Node3D) -> float:
	var axis := int(n.get_meta("thin", Vector3.AXIS_Z))
	var ext: Vector3 = n.get_meta("ext")
	var up := Vector3(n.basis.x.y, n.basis.y.y, n.basis.z.y)
	var h := up * ext
	return maxf(absf(h[axis]) + Vector2(h[(axis + 1) % 3], h[(axis + 2) % 3]).length(), -up.dot(n.get_meta("knob", Vector3.ZERO)))

const NOTCH_W := 0.0045              ## m — szerokość nacięcia (wzdłuż broni)
const NOTCH_GAP := 0.011             ## m — odstęp między nacięciami
const NOTCH_H := 0.022               ## m — wysokość nacięcia; głębokie (boss) ×1,6
const NOTCH_FROM := 0.035            ## m od tyłu broni, gdzie zaczyna się rząd

static var _notch_mat: StandardMaterial3D

## Nacięcia nożem na kolbie (albo chwycie): rząd ciemnych rys po obu bokach broni, od tyłu do przodu. Każda rysa siada na prawdziwej powierzchni
## modelu — promień z boku w siatkę trójkątów (bez tego rysy wisiałyby w powietrzu przy kolbie o nieregularnym kształcie). Broń bez kolby
## (pistolet) dostaje je na chwycie — to też tył broni.
static func add_notches(root: Node3D, n: int, deep := 0) -> void:
	var meshes: Array = []
	var box := AABB()
	var first := true
	for mn in root.find_children("*", "MeshInstance3D", true, false):
		var mi := mn as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := _xf_in(mi, root)
		var bb: AABB = xf * mi.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
		meshes.append([mi.mesh.generate_triangle_mesh(), xf])
	if first:
		return
	if _notch_mat == null:
		_notch_mat = StandardMaterial3D.new()
		_notch_mat.albedo_color = Color(0.06, 0.04, 0.03)
		_notch_mat.roughness = 1.0
	var bmesh := BoxMesh.new()
	for side in [1.0, -1.0]:
		for i in n:
			var x := box.position.x + NOTCH_FROM + float(i) * NOTCH_GAP
			var h := NOTCH_H * (1.6 if i < deep else 1.0)
			# najwyżej położony punkt boku broni w tym miejscu (szukamy od góry w dół): tam idzie rysa
			var hit := {}
			var y := box.end.y - 0.01
			while y > box.position.y and hit.is_empty():
				hit = _side_hit(meshes, Vector3(x, y, side * (box.size.z + 0.2)), Vector3(x, y, 0.0))
				y -= 0.006
			if hit.is_empty():
				continue
			var top: Vector3 = hit["position"]
			# środek rysy jest niżej niż krawędź (fazka) — bok w tym miejscu wyznacza drugi promień, inaczej rysa chowa się w drewnie
			var yc := top.y - h * 0.5 - 0.004
			var mid := _side_hit(meshes, Vector3(x, yc, side * (box.size.z + 0.2)), Vector3(x, yc, 0.0))
			var pz: float = (mid["position"] as Vector3).z if not mid.is_empty() else top.z
			var mi := MeshInstance3D.new()
			mi.name = "notch"
			mi.mesh = bmesh
			mi.material_override = _notch_mat
			mi.position = Vector3(x, yc, pz - side * 0.0008)
			mi.scale = Vector3(NOTCH_W, h, 0.003)
			root.add_child(mi)

static func _side_hit(meshes: Array, a: Vector3, b: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for m in meshes:
		var tm: TriangleMesh = m[0]
		var inv: Transform3D = (m[1] as Transform3D).affine_inverse()
		var r: Dictionary = tm.intersect_segment(inv * a, inv * b)
		if r.is_empty():
			continue
		var wp: Vector3 = (m[1] as Transform3D) * (r["position"] as Vector3)
		var d := a.distance_to(wp)
		if d < best_d:
			best_d = d
			best = {"position": wp}
	return best

static func _xf_in(n: Node3D, root: Node) -> Transform3D:
	var xf := n.transform
	var up := n.get_parent()
	while up != null and up != root and up is Node3D:
		xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf

static var _cuts := {}                   ## siatka modelu → jej części z `cut` (rozcięcie raz, dopóki model jest w pamięci)
static var _plain := {}                  ## siatki pocięte od razu, bez poziomów LOD: `prepare` tnie je jeszcze raz w tle, dla następnych egzemplarzy
static var _jobs: Array[Cut] = []        ## cięcia zlecone przez `prepare`, po jednym naraz (`poll`)
static var _ahead := false               ## `prepare` składa próbny egzemplarz: `cut` tylko zleca pracę i oddaje puste siatki

## Rozdziela siatkę modelu broni na `count` siatek: `part_of` (środek trójkąta w układzie siatki) zwraca numer części, −1 odrzuca trójkąt.
## Część 0 (reszta broni) zachowuje tablice wierzchołków modelu, więc duża siatka nie jest przepisywana; z `tight` jest przepisana jak pozostałe,
## gdy liczy się jej obrys (podzespół na stole czyszczenia, upuszczony magazynek): zachowane tablice obejmowałyby też odcięte kawałki.
## `paint` (numer części → punkt tekstury) maluje całą część jednym kolorem modelu.
static func cut(src: Mesh, count: int, part_of: Callable, tight := false, paint := {}) -> Array:
	if _cuts.has(src) and not (_ahead and _plain.has(src)):
		return _cuts[src]
	if _ahead:
		for queued in _jobs:
			if queued.src == src:
				return queued.out
	var job := Cut.new(src, count, part_of, tight, paint)
	for m: ArrayMesh in job.out:
		m.set_meta(&"model", _model_of(src))
	var far := not src.resource_path.contains("/fp/")            # modele z bliska (FPP) rysują się zawsze w pełnej gęstości
	if _ahead:
		job.lods = far
		_jobs.append(job)
		return job.out
	job.split(job.read())
	while not job.write():
		pass
	_cuts[src] = job.out
	if far:
		_plain[src] = true
	return job.out

## Jedno cięcie: `read`, `split`, a potem `write`, aż zwróci true. Odczyt siatki z karty i zapis części muszą iść w głównym wątku (serwer
## renderowania obsługuje inne wątki dopiero między klatkami, a przy wyjściu z gry wcale), za to przegląd trójkątów, najdłuższy, może w tle.
class Cut:
	const LOD_TRIS := 1000               ## trójkątów: mniejsza część zostaje bez LOD
	var src: Mesh
	var out: Array = []                  ## gotowe części
	var task := -1                       ## zadanie `split` w tle
	var lods := false                    ## duże części dostają poziomy LOD jak siatki z importu (kilkadziesiąt ms, więc tylko w tle)
	var _part_of: Callable
	var _tight := false
	var _paint := {}
	var _parts: Array = []               ## [część, powierzchnia modelu, tablice albo ImporterMesh z LOD] czekające na zapis

	func _init(mesh: Mesh, count: int, part_of: Callable, tight: bool, paint: Dictionary) -> void:
		src = mesh
		_part_of = part_of
		_tight = tight
		_paint = paint
		for p in count:
			out.append(ArrayMesh.new())

	func read() -> Array:
		return range(src.get_surface_count()).map(src.surface_get_arrays)

	func split(surfaces: Array) -> void:
		for s in surfaces.size():
			_split_surface(s, surfaces[s])
		if lods:
			for part in _parts:
				if part[2][Mesh.ARRAY_INDEX].size() > LOD_TRIS * 3:
					var im := ImporterMesh.new()
					im.add_surface(Mesh.PRIMITIVE_TRIANGLES, part[2])
					im.generate_lods(25.0, 60.0, [])
					part[2] = im

	## Zapisuje jedną część; true po ostatniej.
	func write() -> bool:
		if not _parts.is_empty():
			var part: Array = _parts.pop_front()
			var m := out[int(part[0])] as ArrayMesh
			if part[2] is ImporterMesh:
				(part[2] as ImporterMesh).get_mesh(m)
			else:
				m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part[2])
			m.surface_set_material(m.get_surface_count() - 1, src.surface_get_material(part[1]))
		return _parts.is_empty()

	func _split_surface(s: int, arr: Array) -> void:
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var lists: Array[PackedInt32Array] = []
		lists.resize(out.size())
		var run := -1                                            # trójkąty tej samej części leżą zwykle obok siebie: kopiowane całymi odcinkami
		var from := 0
		for t in range(0, idx.size(), 3):
			var p: int = _part_of.call((pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) / 3.0)
			if p != run:
				if run >= 0:
					lists[run].append_array(idx.slice(from, t))
				run = p
				from = t
		if run >= 0:
			lists[run].append_array(idx.slice(from))
		for p in lists.size():
			if lists[p].is_empty():
				continue
			var part := arr.duplicate()
			part[Mesh.ARRAY_INDEX] = lists[p]
			if _tight or p > 0:
				part = _pack(arr, lists[p])
			if _paint.has(p):
				var uv: PackedVector2Array = part[Mesh.ARRAY_TEX_UV]
				uv.fill(_paint[p])
				part[Mesh.ARRAY_TEX_UV] = uv
			_parts.append([p, s, part])

	## Tablice powierzchni z trójkątów `idx` tablic `arr`, tylko z używanymi wierzchołkami.
	static func _pack(arr: Array, idx: PackedInt32Array) -> Array:
		var count: int = arr[Mesh.ARRAY_VERTEX].size()
		var remap := PackedInt32Array()
		remap.resize(count)
		remap.fill(-1)
		var used := PackedInt32Array()
		for i in idx.size():
			var v := idx[i]
			if remap[v] < 0:
				remap[v] = used.size()
				used.append(v)
			idx[i] = remap[v]
		var part := []
		part.resize(Mesh.ARRAY_MAX)
		for a in Mesh.ARRAY_MAX:
			if a != Mesh.ARRAY_INDEX and arr[a] != null and arr[a].size() > 0:
				part[a] = _pick(arr[a], used, arr[a].size() / count)
		part[Mesh.ARRAY_INDEX] = idx
		return part

	## Wiersze `used` tablicy wierzchołków `from` (`stride` wartości na wierzchołek).
	static func _pick(from: Variant, used: PackedInt32Array, stride: int) -> Variant:
		var to = from.duplicate()
		to.resize(used.size() * stride)
		for i in used.size():
			for c in stride:
				to[i * stride + c] = from[used[i] * stride + c]
		return to

## Węzeł na część wyciętą z `mi`: to samo miejsce i ten sam materiał (razem ze zużyciem broni).
static func piece(mi: MeshInstance3D, mesh: Mesh) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.transform = mi.transform
	out.layers = mi.layers
	out.cast_shadow = mi.cast_shadow
	out.material_override = mi.material_override
	for si in mesh.get_surface_count():
		out.set_surface_override_material(si, mi.get_surface_override_material(si))
	return out
