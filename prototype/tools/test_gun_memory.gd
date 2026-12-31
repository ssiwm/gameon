extends SceneTree
## Pamięć modeli broni przy zmianie mapy (gun_model.gd `new_map` / `release_unused`, view3d.gd `_release_guns`). Prawdziwa kryjówka z widokiem
## 3D bez okna: karta ławy pokazuje po kolei wszystkie bronie, a przy każdej wszystkie jej części, karta konserwacji i oględziny po jednej
## broni, potem drużyna rusza na 1.1 pod planszą wczytywania.
##  - gdy plansza schodzi, żadna scena, siatka, materiał ani tekstura broni, której nikt na nowej mapie nie ma, już nie żyje (WeakRef);
##  - broń graczy (z częściami) i rekwizyty rąk to dalej te same zasoby, a model w ręku ma te same siatki: nic nie wczytało się drugi raz;
##  - restart tej samej mapy niczego nie zwalnia ani nie wczytuje;
##  - wczytywanie i cięcie zlecone tuż przed zmianą mapy kończy się przed sprzątaniem, a potem broń da się wczytać na nowo;
##  - po powrocie do kryjówki bronie na półkach mają swoje modele.
##   godot --headless --path prototype -s tools/test_gun_memory.gd -- --host --mission=z1_hub --view3dheadless --char3dheadless --port=24946
##   → ostatni wiersz: [GUN-MEMORY] PASS / FAIL (n)
const DIR := "res://art/char3d/"

var _fails := 0
var _m: Node
var _v: Node
var _p: Node2D
var _ui: Control
var _guns: GDScript                       ## gun_model.gd — wczytany w grze: skrypt z `-s` kompiluje się przed autoloadami, więc bez `preload`
var _pose: GDScript
var _weapons: GDScript
var _parts: GDScript
var _seen := {}                           ## ścieżka modelu broni → jego zasoby (`_resources_of`), zbierane w trakcie oglądania
var _cut: Array = []                      ## kawałki siatek broni: [opis, WeakRef, bajty]

func _ok(cond: bool, msg: String) -> void:
	print("[GUN-MEMORY] %s  %s" % ["PASS" if cond else "FAIL", msg])
	if not cond:
		_fails += 1

func _initialize() -> void:
	root.get_node("Profile").persist = false
	root.get_node("Scrap").persist = false
	for flag in ["newgun", "newmon", "newitem", "char3d"]:                    # jak w grze z oknem: bez nich broń na półkach i gracz nie mają modeli 3D
		(load("res://scripts/sprites.gd") as Script).set(flag, true)
	_m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(_m)
	current_scene = _m
	_run()

func _wait(s: float) -> void:
	await create_timer(s).timeout

## Czeka, aż świat mapy `id` stoi, plansza zeszła, a w tle nic się nie wczytuje.
func _settled(id: String) -> bool:
	for i in 1800:
		await process_frame
		if String(_v._geo_key).begins_with(id + ":") and not _v._building and _v._warm_stage < 0 and _v._guns_ready \
				and not _v.curtain_up() and not _guns.pending():
			return true
	return false

## Zmiana mapy jak po odliczaniu przy wyjściu z kryjówki. Zwraca, czy nowy świat stanął.
func _travel(id: String) -> bool:
	_m._restart_mission(true, id, true)
	return await _settled(id)

static func _is_gun(path: String) -> bool:
	return path.begins_with(DIR) and (path.get_file().begins_with("gun_") or path.get_file().begins_with("gunpart_"))

## Modele broni, które muszą zostać: ekwipunek graczy i botów z częściami, kilof każdego, a z `lying` także broń, części i magazynki leżące
## na mapie.
func _needed(lying: bool) -> Dictionary:
	var out := {}
	for p in get_nodes_in_group("players"):
		var ids: Array = (p.weapons.loadout as Array) + [int(p.weapons.melee_id), p.kit.x, p.kit.y, p.kit.z, int(p.weapon), _weapons.TOOL]
		for n in get_nodes_in_group("pickups"):
			if lying and String(n.kind) == "weapon":
				ids.append(int(n.arg))
		for w in ids:
			if int(w) < 0:
				continue
			var key := String(_weapons.def(int(w)).key)
			out[DIR + "gun_%s.glb" % key] = true
			for part in _parts.decode(key, int(p.weapons.fit_of(int(w)))):
				out[DIR + "gunpart_%s.glb" % part] = true
	for n in get_nodes_in_group("pickups") if lying else []:
		out[DIR + ("gunpart_%s.glb" % n._hd_part if String(n.kind) == "part" else "gun_%s.glb" % n._hd_gun)] = true
	return out

## Zasoby modelu: scena, siatki, ich materiały i tekstury → [opis, WeakRef, bajty].
func _resources_of(path: String, scene: PackedScene) -> Array:
	var out: Array = [["scena " + path, weakref(scene), 0]]
	var seen := {}
	var model := scene.instantiate()
	for mi: MeshInstance3D in ([model] if model is MeshInstance3D else []) + model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or seen.has(mi.mesh):
			continue
		seen[mi.mesh] = true
		out.append(["siatka %s %s" % [path, mi.name], weakref(mi.mesh), _mesh_bytes(mi.mesh)])
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s)
			if mat == null or seen.has(mat):
				continue
			seen[mat] = true
			out.append(["materiał " + path, weakref(mat), 0])
			for prop in mat.get_property_list():
				var tex = mat.get(prop["name"]) if int(prop["type"]) == TYPE_OBJECT else null
				if tex is CompressedTexture2D and not seen.has(tex):
					seen[tex] = true
					var f := FileAccess.open((tex as CompressedTexture2D).load_path, FileAccess.READ)
					out.append(["tekstura " + tex.resource_path, weakref(tex), f.get_length() if f != null else 0])
	model.free()
	return out

static func _mesh_bytes(mesh: Mesh) -> int:
	var n := 0
	for s in mesh.get_surface_count():
		for arr in mesh.surface_get_arrays(s):
			if arr != null:
				n += var_to_bytes(arr).size()
	return n

## Modele broni w pamięci GunModel: ścieżka → numer obiektu sceny.
func _held() -> Dictionary:
	var out := {}
	for path in _guns._scenes:
		if _is_gun(String(path)):
			out[path] = _guns._scenes[path].get_instance_id()
	return out

## Zapamiętuje (słabo) zasoby broni, które są teraz w pamięci. Osobna funkcja: zmienne pętli w `_run` żyłyby do końca testu i same trzymały zasób.
func _note() -> void:
	for path in _held():
		if not _seen.has(path):
			_seen[path] = _resources_of(path, _guns._scenes[path])
	var made := {}
	for src in _guns._cuts:
		for piece in _guns._cuts[src]:
			made[piece] = _guns._model_of(src)
	for key in _pose._skinned:
		made[_pose._skinned[key]] = _guns._model_of(key[0])
	for e in _cut:
		made.erase(e[1].get_ref())
	for piece in made:
		_cut.append(["kawałek " + made[piece], weakref(piece), _mesh_bytes(piece)])

## Suma bajtów (w MB) wpisów, których opis (`at`) zaczyna się od `kind`.
static func _mb(list: Array, kind: String, at: int) -> float:
	var sum := 0
	for e: Array in list:
		if String(e[at]).begins_with(kind):
			sum += int(e[at + 2])
	return sum / 1048576.0

## Siatki broni w rękach gracza (numery obiektów).
func _hand() -> Array:
	return _v._rigs[_p]["gun"].find_children("*", "MeshInstance3D", true, false).map(func(mi: Node) -> int: return mi.mesh.get_instance_id() if mi.mesh != null else 0)

## Ogląda bronie jak gracz: ława po kolei wszystkie bronie i przy każdej wszystkie części, karta konserwacji, oględziny broni z ziemi.
func _browse() -> void:
	var bench := get_first_node_in_group("workshop") as Node2D
	_p.global_position = bench.global_position + Vector2(0, -2)
	await _wait(0.5)
	_ui.open("bench")
	for i in _ui.LIST.size():
		_ui._v_bench._select(i)
		for opt in _ui._v_bench._options(int(_ui.LIST[i])).size():
			_ui._v_bench._pick_opt(opt)
			for f in 240:                                 # model wybranej części i tekstury 4K broni w imadle dochodzą z tła
				await process_frame
				_note()
				if f > 3 and not _guns.pending():
					break
	_ui.close()
	await _wait(0.3)
	var table := get_first_node_in_group("service_bench") as Node2D
	_p.global_position = table.global_position + Vector2(0, -2)
	await _wait(0.5)
	_ui.open("service")
	await _wait(1.0)
	_note()
	_ui.close()
	await _wait(0.3)
	var look := get_first_node_in_group("weapon_inspect")
	var w := _weapons.index_of("sokol6") as int
	look.show_weapon(w, "sokol6", int(_p.weapon), "", "")
	await _wait(0.2)
	_note()
	look.close()

func _run() -> void:
	_guns = load("res://scripts/gun_model.gd")
	_pose = load("res://scripts/weapon_parts_pose.gd")
	_weapons = load("res://scripts/weapons.gd")
	_parts = load("res://scripts/parts.gd")
	for i in 600:
		await process_frame
		_v = _m.get_node_or_null("View3D")
		for q in get_nodes_in_group("players"):
			if not q.is_bot and q.is_multiplayer_authority():
				_p = q
		if _v != null and _p != null and String(_v._geo_key).begins_with("z1_hub:"):
			break
	_ui = get_first_node_in_group("workshop_ui")
	if _v == null or _p == null or _ui == null or not await _settled("z1_hub"):
		_ok(false, "kryjówka z widokiem 3D stoi (widok %s, gracz %s)" % [_v, _p])
		return _end()
	var profile := root.get_node("Profile")
	var scrap := root.get_node("Scrap")
	profile.reset_for_test()
	scrap.bank = 4000
	for w in _weapons.COUNT:
		scrap.unlocked[w] = true
	for id in _parts.all_ids():
		scrap.parts[id] = true
	_p.set_physics_process(false)
	_v.get_script().curtain_enabled = true                # `-s` wyłącza planszę, a sprzątanie ma się skończyć pod nią
	await _browse()

	var held := _held()
	var near := _seen.keys().filter(func(path: String) -> bool: return path.contains("/fp/"))
	var parts := _seen.keys().filter(func(path: String) -> bool: return path.contains("/gunpart_"))
	_ok(near.size() >= 10 and parts.size() >= 30, "karty pokazały %d modeli, w tym %d broni 4K i %d części; w pamięci zostało %d" % [_seen.size(), near.size(), parts.size(), held.size()])
	var mine := {}
	for path in _needed(false):
		if held.has(path):
			mine[path] = held[path]
	var hand := _hand()
	var weak: Array = []
	for path in _seen:
		for e in _seen[path]:
			weak.append([path] + e)
	weak = weak.filter(func(e: Array) -> bool: return e[2].get_ref() != null)      # to, co naprawdę zostało po oglądaniu

	# praca w tle zlecona tuż przed zmianą mapy: model, którego nowa mapa nie potrzebuje, i cięcie jego siatek
	var late := DIR + "fp/gun_hkm9.glb"
	_guns._scenes.erase(late)
	_guns.warm(late)
	_guns._prepared.clear()
	_guns._cuts.clear()
	for i in 300:
		_guns.prepare("ciegno6", [], func(g: Node3D) -> void: _pose.new().bind(g, "ciegno6"))
		if not _guns._jobs.is_empty():
			break
		await process_frame
	_ok(_guns.pending(), "zmiana mapy zastaje pracę w tle (wczytywanie %d, cięcia %d)" % [_guns._pending.size(), _guns._jobs.size()])
	_ok(not _guns.release_unused() and not _guns._scenes.is_empty(), "przy pracy w tle sprzątanie czeka")

	if not await _travel("z1_m1"):
		_ok(false, "świat 1.1 stoi")
		return _end()
	var need := _needed(true)
	held = _held()
	var extra := held.keys().filter(func(path: String) -> bool: return not need.has(path) and not _enemy_gun(path))
	_ok(extra.is_empty(), "plansza zeszła, w pamięci tylko broń z tej mapy: %d modeli%s" % [held.size(), "" if extra.is_empty() else ", zbędne " + str(extra.slice(0, 6))])
	var gone := weak.filter(func(e: Array) -> bool: return not held.has(e[0]))
	var left := gone.filter(func(e: Array) -> bool: return e[2].get_ref() != null)
	var gone_parts := parts.filter(func(path: String) -> bool: return gone.any(func(e: Array) -> bool: return e[0] == path))
	_ok(gone_parts.size() >= 30 and left.is_empty(), "z %d zasobów nieużywanej broni i %d części żyje %d%s" % [gone.size(), gone_parts.size(), left.size(), "" if left.is_empty() else ": " + str(left.slice(0, 8).map(func(e: Array) -> String: return e[1]))])
	var cut_gone := _cut.filter(func(e: Array) -> bool: return not held.keys().any(func(path: String) -> bool: return String(e[0]).ends_with(path)))
	left = cut_gone.filter(func(e: Array) -> bool: return e[1].get_ref() != null)
	_ok(not cut_gone.is_empty() and left.is_empty(), "z %d pociętych i dobudowanych kawałków żyje %d%s" % [cut_gone.size(), left.size(), "" if left.is_empty() else ": " + str(left.slice(0, 8).map(func(e: Array) -> String: return e[0]))])
	print("[GUN-MEMORY] zwolnione: tekstury %.0f MB, siatki %.0f MB, kawałki siatek %.0f MB" % [_mb(gone, "tekstura", 1), _mb(gone, "siatka", 1), _mb(cut_gone, "", 0)])
	var moved := mine.keys().filter(func(path: String) -> bool: return held.get(path) != mine[path])
	_ok(not mine.is_empty() and moved.is_empty(), "broń graczy to te same zasoby co w kryjówce (%d modeli)%s" % [mine.size(), "" if moved.is_empty() else ", inne " + str(moved)])
	_ok(_hand() == hand, "model w ręku gracza ma te same siatki")
	_ok(not _guns.pending() and _guns._jobs.is_empty() and _guns._pending.is_empty(), "praca w tle sprzed zmiany mapy jest skończona")

	# wipe na tej samej mapie: nic nie wychodzi i nic nie wczytuje się na nowo
	_p.set_physics_process(true)
	var before: Dictionary = (_guns._scenes as Dictionary).duplicate()
	_m._restart_mission(false)
	await _wait(1.5)
	var lost := before.keys().filter(func(path: String) -> bool: return _guns._scenes.get(path) != before[path])
	_ok(lost.is_empty(), "restart tej samej mapy zostawia modele w pamięci (%d)%s" % [before.size(), "" if lost.is_empty() else ", bez " + str(lost)])
	before.clear()
	var again: Node3D = _guns.build("hkm9", [], Vector3.ZERO, 0, 0, DIR + "fp/")
	_ok(again != null and _guns._scenes.has(late), "zwolniona broń wczytuje się na nowo")
	again.free()

	if not await _travel("z1_hub"):
		_ok(false, "kryjówka po misji stoi")
		return _end()
	var racks := get_nodes_in_group("pickups").filter(func(n: Node) -> bool: return String(n.kind) == "weapon" and bool(n.static_display))
	var bare := racks.filter(func(n: Node) -> bool: return not _v._guns.has(n.get_instance_id()))
	_ok(racks.size() >= 6 and bare.is_empty(), "po powrocie do kryjówki %d broni na półkach ma model (bez modelu %d)" % [racks.size(), bare.size()])
	_ok(not _held().has(late), "broń wczytana na misji nie wraca z drużyną do kryjówki")
	_end()

## Broń w dłoniach przebranego Mimika (enemy3d.gd `_carry_gun`).
func _enemy_gun(path: String) -> bool:
	for id in _v._enemies:
		var gun = _v._enemies[id][1].get("_carry_gun") if _v._enemies[id][1] != null else null
		if gun != null and is_instance_valid(gun) and String(gun.scene_file_path) == path:
			return true
	return false

func _end() -> void:
	print("[GUN-MEMORY] %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	root.get_node("Audio").quit_game(0 if _fails == 0 else 1)
