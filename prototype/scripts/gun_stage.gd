extends Control
## Scena broni 3D: zwarty podgląd stanowisk (pracownia, tokarka). Te same modele i części co w dłoniach postaci (GunModel). Podświetlenie
## nie przebudowuje broni. Od BENCH_WORLD_PLAN.md B4 bez ławy (mata, taca, montaż wg gniazda) — ława ARMS pokazuje broń w imadle w świecie
## (station_state3d.gd, mount_table.gd); panel ławy trzyma ukryty podgląd tylko jako wybór gniazd i podświetlenie (`_hl`).
## Czyszczenie gra na stole w świecie (clean_table.gd, SERVICE_WORK_PLAN.md E1) — tu tylko brud wg stanu broni. Dźwięki idą sygnałem `foley`.

const Weapons := preload("res://scripts/weapons.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Parts := preload("res://scripts/parts.gd")
const Char3D := preload("res://scripts/char3d.gd")
const CleanJob := preload("res://scripts/clean_job.gd")
const MountJob := preload("res://scripts/mount_job.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

signal slot_clicked(slot: String)
## Dźwięk przedmiotu przy stole (zdjęcie podzespołu, zamek, suchy strzał): panel kieruje go do `_station_sound` — w świecie, słyszy drużyna.
signal foley(key: String, variants: int, vol_db: float, pitch: float)
var reduced_motion := false

const MAX_PX := Vector2i(1600, 640)           ## górna granica rozdzielczości sceny (renderujemy w pikselach ekranu prostokąta, nie w 640×360 interfejsu)
const CAM_DIST := 4.6
const CAM_FOV := 30.0                         ## poziomy kąt kamery (KEEP_WIDTH) — szerokość kadru nie zależy od wysokości panelu
const FILL_W := 0.92                          ## jaką część szerokości / wysokości kadru zajmuje broń ze wszystkimi swoimi częściami (i zapasem na wysunięcie)
const FILL_H := 0.86
const PULL_M := 0.04                          ## o ile metrów (w skali broni) część pod kursorem wysuwa się z gniazda
const LAMP := Color(1.0, 0.88, 0.74)
## poświata części pod kursorem: krawędzie (fresnel) świecą mocniej niż lico — tekstura części zostaje czytelna
const GLOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;
uniform vec3 glow_color : source_color = vec3(1.0, 0.68, 0.3);
uniform float strength = 1.0;
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	ALBEDO = glow_color * strength * (0.12 + 0.9 * rim);
}
"""
## kierunek zdejmowania części z gniazda (wysunięcie części pod kursorem)
const PULL_DIR := MountJob.PULL_DIR
## Gniazdo bez żadnego podzespołu (mechanizm, lufa w osłonie): punkt na długości broni, 0 = tył, 1 = wylot. Lufa i wylot leżą na osi
## przewodu, reszta w środku przekroju bryły w tym miejscu — nie w środku obrysu, który u SPREAD-12 wypada w bębnie.
const SLOT_ALONG := {
	"stock": 0.1, "feed": 0.38, "action": 0.55, "special": 0.65, "optic": 0.5, "barrel": 0.78, "edge": 0.92, "head": 0.92, "muzzle": 1.0,
}

var _vp: SubViewport
var _camera: Camera3D
var _model_sig := ""
var _weapon := -1
var _ids: Array = []
var _dragging := false
var _drag_distance := 0.0
var _view: TextureRect
var _pivot: Node3D
## Model powstaje dopiero, gdy ktoś o niego zapyta: widoczny podgląd, klik w gniazdo, test. Na wszystkich stanowiskach podgląd jest schowany
## (broń leży w świecie), a budowany przy każdej zmianie broni i części, z teksturami 4K, kosztował 5–45 ms.
var _model: Node3D:
	get:
		_build_shown()
		return _model
var _asked: Array = []                        ## [klucz broni, nacięcia, głębokie, część, gniazdo] z `show_gun`, jeszcze bez modelu
var _lamp: SpotLight3D
var _rim: OmniLight3D
var _glow: ShaderMaterial
var _sig := ""                                ## co pokazujemy (broń, części, podświetlenie, blokada) — zmiana = przebudowa
var _fit_key := ""                            ## broń i proporcje, dla których liczono kadr (kadr stały dla broni — nie skacze przy zmianie części)
var _fit_k := 1.0
var _fit_c := Vector3.ZERO
var _hl: Array = []:                          ## węzły podświetlone (część albo fabryczne podzespoły gniazda)
	get:
		_build_shown()
		return _hl
var _hl_dir := Vector3.ZERO
var _pull := 0.0
var _locked := false
var _t := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _idle := 9.0
var _dirt: ShaderMaterial
var _dirt_amount := 0.0                       ## brud broni przed czyszczeniem (1 − stan / 100)
var _muzzle := Vector3.ZERO                   ## wylot lufy w układzie modelu (wycior)
var _fwd := 1.0                               ## kierunek wylotu wzdłuż x

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true

func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(320, 120)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.75)
	env.ambient_light_energy = 0.05
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var cam := Camera3D.new()
	_camera = cam
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = CAM_FOV
	cam.position = Vector3(0.0, 0.0, CAM_DIST)
	_vp.add_child(cam)
	_lamp = SpotLight3D.new()
	_lamp.light_color = LAMP
	_lamp.spot_range = 9.0
	_lamp.spot_angle = 40.0
	_lamp.position = Vector3(0.4, 2.4, 2.4)
	_vp.add_child(_lamp)
	_lamp.look_at(Vector3.ZERO)
	_rim = OmniLight3D.new()
	_rim.omni_range = 6.0
	_rim.position = Vector3(-1.6, 0.8, -1.8)
	_vp.add_child(_rim)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_view)
	_glow = ShaderMaterial.new()                             # nakładka na część pod kursorem (material_overlay)
	_glow.shader = PipeWarm.shader(GLOW_SHADER)
	_dirt = ShaderMaterial.new()                             # brud: nakładka na resztę broni
	_dirt.shader = PipeWarm.shader(CleanJob.DIRT_SHADER)

## Brud na broni: 0 — czysta, 1 — zaniedbana (stan 0 %).
func set_dirt(x: float) -> void:
	_dirt_amount = clampf(x, 0.0, 1.0)
	if _asked.is_empty():                                    # `_build_shown` nałoży go sam
		_apply_dirt()

## Zdejmuje broń: scena zamkniętej karty nie trzyma jej tekstur. Następne `show_gun` buduje model od nowa.
func clear() -> void:
	_asked = []
	if is_instance_valid(_model):
		_model.queue_free()
	_model = null
	_hl.clear()
	_sig = ""
	_model_sig = ""

## Pokazuje broń `w` z częściami `ids` (Parts.decode). `hl_part` = id części do podświetlenia, `hl_slot` = gniazdo (gdy kursor stoi na elemencie
## fabrycznym — świecą fabryczne podzespoły tego gniazda). `locked` = broń niekupiona (półmrok, czerwona kontra).
func show_gun(w: int, ids: Array, hl_part: String, hl_slot: String, locked: bool) -> void:
	var key := String(Weapons.def(w).key) if Weapons.is_valid(w) else ""
	var nt := Profile.notches(key) if key != "" else 0
	var deep := Profile.boss_notches(key) if key != "" else 0
	var sig := "%s|%s|%s|%s|%s|%d|%d" % [key, ",".join(ids), hl_part, hl_slot, str(locked), nt, deep]
	if sig == _sig:
		return
	var same_gun := _sig.get_slice("|", 0) == key
	_sig = sig
	_locked = locked
	_weapon = w
	_ids = ids.duplicate()
	_asked = [key, nt, deep, hl_part, hl_slot]
	if not same_gun:
		_yaw = 0.0
		_pitch = 0.0
		_idle = 9.0
		_camera.position = Vector3(0, 0, CAM_DIST)

## Buduje to, o co prosił ostatni `show_gun`.
func _build_shown() -> void:
	if _asked.is_empty():
		return
	var key := String(_asked[0])
	var nt := int(_asked[1])
	var deep := int(_asked[2])
	var hl_part := String(_asked[3])
	var hl_slot := String(_asked[4])
	var ids := _ids
	_asked = []
	var model_sig := "%s|%s|%d|%d" % [key, ",".join(ids), nt, deep]
	if model_sig != _model_sig:
		_model_sig = model_sig
		if is_instance_valid(_model):
			_pivot.remove_child(_model)
			_model.queue_free()
		_model = null
		_hl.clear()                                              # węzły starego modelu
		if key == "" or not ResourceLoader.exists(GunModel.DIR + "gun_%s.glb" % key):
			return
		var bm: Vector3 = Char3D.gun_info(key)["muzzle"]
		_model = GunModel.build(key, ids, bm, nt, deep, Char3D.DIR + "fp/")   # ława z bliska: tekstury 4K, jeśli są (WEAPON_ASSETS_PLAN.md D3)
		_pivot.add_child(_model)
		_muzzle = GunModel.barrel_muzzle(bm, ids)
		_fwd = 1.0 if _muzzle.x >= model_bounds(_model).get_center().x else -1.0
		_place()
	# Zmiana podświetlenia nie przebudowuje modelu ani nie zostawia wysuniętego podzespołu.
	for h in _hl:
		if is_instance_valid(h["node"]):
			(h["node"] as Node3D).position = h["base"]
	_hl.clear()
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = _dirt
	# podświetlenie: węzeł części albo fabryczne podzespoły, które części tego gniazda zastępują
	var targets: Array = _slot_targets(_model, key, hl_part, hl_slot)
	for n in targets:
		_hl.append({"node": n, "base": (n as Node3D).position})
		for mi in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = _glow
	_apply_dirt()
	var slot := hl_slot if hl_slot != "" else String(Parts.get_part(hl_part).get("slot", ""))
	_hl_dir = PULL_DIR.get(slot, Vector3.ZERO)
	_pull = 0.0

## Gniazda z istniejących części i metadanych hides, także gdy zamontowana część ukryła fabryczny mesh (mount_job.gd).
func _slot_targets(root: Node3D, key: String, id: String, slot: String) -> Array:
	return MountJob.slot_targets(root, key, id, slot)

## Punkt gniazda bez podzespołu w układzie modelu: przekrój bryły w miejscu z SLOT_ALONG (lufa i wylot na osi przewodu).
func _slot_anchor(slot: String) -> Vector3:
	var p := slot_point(_model, String(Weapons.def(_weapon).key), _ids, slot)
	return p if p.is_finite() else _fit_c

## Obrysy broni i punkty gniazd policzone z góry (tools/bake_gun_points.gd): {bounds: {broń: [x, y, z, dx, dy, dz]}, points: {„broń|części|gniazdo”:
## [x, y, z]}}. Liczone w grze wczytywały wszystkie części broni i odczytywały jej siatki z karty graficznej w klatce zmiany broni na ławie
## (320 ms przy pierwszym obejrzeniu, 37 ms przy każdym nowym zestawie części). Brak wpisu — liczy z modelu jak dawniej.
const BAKED := "res://art/char3d/gun_points.json"
static var _points := {}                      ## „broń|części|gniazdo” → punkt
static var _bounds := {}                      ## klucz broni → obrys (`stable_bounds`)
static var _baked := false

static func _read_baked() -> void:
	_baked = true
	if not FileAccess.file_exists(BAKED):
		return
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BAKED))
	for sig: String in data["points"]:
		var p: Array = data["points"][sig]
		_points[sig] = Vector3(p[0], p[1], p[2])
	for key: String in data["bounds"]:
		var b: Array = data["bounds"][key]
		_bounds[key] = AABB(Vector3(b[0], b[1], b[2]), Vector3(b[3], b[4], b[5]))

static func point_sig(key: String, ids: Array, slot: String) -> String:
	return "%s|%s|%s" % [key, ",".join(ids), slot]

## To samo dla dowolnego modelu broni `model` (`GunModel.build`) z częściami `ids` — także broni w imadle ławy (workshop_ui.gd
## `_world_anchor`); INF — model bez siatek.
static func slot_point(model: Node3D, key: String, ids: Array, slot: String) -> Vector3:
	if not _baked:
		_read_baked()
	var sig := point_sig(key, ids, slot)
	if not _points.has(sig):
		_points[sig] = measure_point(model, key, ids, slot)
	return _points[sig]

static func measure_point(model: Node3D, key: String, ids: Array, slot: String) -> Vector3:
	var points := PackedVector3Array()
	for mesh in model.find_children("*", "MeshInstance3D", true, false):
		var mi := mesh as MeshInstance3D
		if mi.mesh == null:
			continue
		var xf := GunModel._xf_in(mi, model)
		for v in mi.mesh.get_faces():
			points.append(xf * v)
	if points.is_empty():
		return Vector3.INF
	var lo := points[0]
	var hi := points[0]
	for v in points:
		lo = lo.min(v)
		hi = hi.max(v)
	var muzzle := GunModel.barrel_muzzle(Char3D.gun_info(key)["muzzle"], ids)
	var fwd := 1.0 if muzzle.x >= (lo.x + hi.x) * 0.5 else -1.0
	var rear := lo.x if fwd > 0.0 else hi.x
	var length := maxf(absf(muzzle.x - rear), 0.001)
	var x := rear + fwd * float(SLOT_ALONG.get(slot, 0.5)) * length
	var anchor := Vector3(x, (lo.y + hi.y) * 0.5, (lo.z + hi.z) * 0.5)
	if slot == "barrel" or slot == "muzzle":
		anchor = Vector3(x, muzzle.y, muzzle.z)
	else:
		for half in [0.04 * length, 0.1 * length]:
			var sum := Vector3.ZERO
			var top := -INF
			var count := 0
			for v in points:
				if absf(v.x - x) <= half:
					sum += v
					top = maxf(top, v.y)
					count += 1
			if count > 0:
				anchor = sum / float(count)
				if slot == "optic":
					anchor.y = top
				break
	return anchor

func _slot_id(ids: Array, slot: String) -> String:
	return MountJob.slot_id(ids, slot)

func slot_screen_position(slot: String) -> Vector2:
	if not is_instance_valid(_model) or _weapon < 0:
		return Vector2(INF, INF)
	var key := String(Weapons.def(_weapon).key)
	var nodes := _slot_targets(_model, key, _slot_id(_ids, slot), slot)
	var center := Vector3.ZERO
	var count := 0
	for node in nodes:
		for mesh in ([node] if node is MeshInstance3D else []) + node.find_children("*", "MeshInstance3D", true, false):
			center += (mesh as Node3D).global_transform * (mesh as MeshInstance3D).get_aabb().get_center()
			count += 1
	if count == 0:
		# Wewnętrzny mechanizm albo lufa w osłonie: punkt na bryle w miejscu tego gniazda, bez fikcyjnego zewnętrznego modelu.
		center = _model.global_transform * _slot_anchor(slot)
	else:
		center /= float(count)
	return _camera.unproject_position(center) * size / Vector2(_vp.size)

## Wybór powierzchni podzespołu po projekcji jego mesh, bez dodatkowych kolizji w symulacji gry.
func slot_at(point: Vector2) -> String:
	if not is_instance_valid(_model):
		return ""
	var key := String(Weapons.def(_weapon).key)
	var selected := ""
	var distance := INF
	for slot in Parts.slots_of(key):
		var targets := _slot_targets(_model, key, _slot_id(_ids, String(slot)), String(slot))
		var center := slot_screen_position(String(slot))
		var hit := targets.is_empty() and point.distance_to(center) < 12.0
		for target in targets:
			for mesh in ([target] if target is MeshInstance3D else []) + target.find_children("*", "MeshInstance3D", true, false):
				var box: AABB = (mesh as MeshInstance3D).get_aabb()
				var rect := Rect2()
				for i in 8:
					var world: Vector3 = (mesh as Node3D).global_transform * box.get_endpoint(i)
					var pixel := _camera.unproject_position(world) * size / Vector2(_vp.size)
					rect = Rect2(pixel, Vector2.ZERO) if i == 0 else rect.expand(pixel)
				hit = hit or rect.grow(3.0).has_point(point)
		var dist := point.distance_squared_to(center)
		if hit and dist < distance:
			distance = dist
			selected = String(slot)
	return selected

func set_rendering(on: bool) -> void:
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if on else SubViewport.UPDATE_DISABLED

func set_reduced_motion(on: bool) -> void:
	reduced_motion = on
	if on:
		_yaw = 0
		_pitch = 0
		_camera.position = Vector3(0, 0, CAM_DIST)

## Kadr broni: skala i środek z obrysu broni fabrycznej i każdej jej części z modelem (z zapasem na wysunięcie), więc żadna część — także długi
## tłumik — nie wychodzi poza ławę, a kadr nie skacze przy zmianie części. Broń leży bokiem, więc mieści się długością (x) w szerokości kadru
## i wysokością (y) w jego wysokości — pistolet jest wyższy względem długości niż karabin.
func _place() -> void:
	if _model == null or not is_instance_valid(_model):
		return
	var key := _sig.get_slice("|", 0)
	var aspect := float(_vp.size.x) / maxf(1.0, float(_vp.size.y))
	var fk := "%s|%.2f" % [key, aspect]
	if fk != _fit_key:
		_fit_key = fk
		var box: AABB = stable_bounds(key).grow(PULL_M)
		var vis_w := 2.0 * CAM_DIST * tan(deg_to_rad(CAM_FOV * 0.5))
		var vis_h := vis_w / aspect
		_fit_k = minf(FILL_W * vis_w / maxf(box.size.x, 0.001), FILL_H * vis_h / maxf(box.size.y, 0.001))
		_fit_c = box.get_center()
	_apply_fit()

func _apply_fit() -> void:
	if _model == null or not is_instance_valid(_model):
		return
	_model.scale = Vector3.ONE * _fit_k
	_model.position = -_fit_c * _fit_k

## Obrys broni `key` fabrycznej i z każdą częścią — kadr nie zależy od montażu.
static func stable_bounds(key: String) -> AABB:
	if not _baked:
		_read_baked()
	if not _bounds.has(key):
		_bounds[key] = measure_bounds(key)
	return _bounds[key]

## Części na ramie mają niezależne obwiednie; wylot zależy też od wybranej lufy. Badamy wszystkie takie pary.
static func measure_bounds(key: String) -> AABB:
	var sets: Array = [[]]
	for part in Parts.of(key):
		if GunModel.has_model(String(part["id"])):
			sets.append([String(part["id"])])
	for barrel in Parts.in_slot(key, "barrel"):
		for muzzle in Parts.in_slot(key, "muzzle"):
			sets.append([String(barrel["id"]), String(muzzle["id"])])
	var box := AABB()
	var first := true
	for ids in sets:
		var probe := GunModel.build(key, ids, Char3D.gun_info(key)["muzzle"])
		var bound := model_bounds(probe)
		box = bound if first else box.merge(bound)
		first = false
		probe.free()
	return box

## Obrys węzła `n` (z dziećmi) w układzie `root` — podzespół modelu broni (etykiety czynności stołu konserwacji, K5).
static func model_bounds_of(n: Node3D, root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh in ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false):
		var transform: Transform3D = (mesh as Node3D).transform
		var up: Node = (mesh as Node).get_parent()
		while up != root and up is Node3D:
			transform = (up as Node3D).transform * transform
			up = up.get_parent()
		var bound: AABB = transform * (mesh as MeshInstance3D).get_aabb()
		box = bound if first else box.merge(bound)
		first = false
	return box

static func model_bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for mesh in root.find_children("*", "MeshInstance3D", true, false):
		var transform: Transform3D = mesh.transform
		var up: Node = mesh.get_parent()
		while up != root and up is Node3D:
			transform = (up as Node3D).transform * transform
			up = up.get_parent()
		var bound: AABB = transform * (mesh as MeshInstance3D).get_aabb()
		box = bound if first else box.merge(bound)
		first = false
	return box

## Scena renderuje się w pikselach ekranu prostokąta (interfejs 640×360 jest skalowany do okna) — inaczej broń byłaby rozmyta.
func _fit_viewport() -> void:
	var px := size * get_global_transform_with_canvas().get_scale() * get_viewport().get_final_transform().get_scale()
	var k := minf(1.0, minf(float(MAX_PX.x) / maxf(1, px.x), float(MAX_PX.y) / maxf(1, px.y)))
	var want := Vector2i(maxi(int(px.x * k), 64), maxi(int(px.y * k), 32))
	if want != _vp.size:
		_vp.size = want
		_place()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if event.is_pressed():
			_dragging = true
			_drag_distance = 0.0
		else:
			if _dragging and _drag_distance < 3.0:
				var slot := slot_at((event as InputEventMouseButton).position)
				if slot != "":
					slot_clicked.emit(slot)
			_dragging = false
		accept_event()
	if event is InputEventMouseMotion and _dragging and ((event as InputEventMouseMotion).button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		var rel := (event as InputEventMouseMotion).relative
		_drag_distance += rel.length()
		if _drag_distance < 3.0:
			return
		_yaw = _yaw + rel.x * 0.01
		_pitch = clampf(_pitch + rel.y * 0.008, -1.0, 1.0)
		_idle = 0.0
		accept_event()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_fit_viewport()
	_t += delta
	_idle += delta
	if _idle > 2.0 and not reduced_motion:
		# nikt nie obraca: broń wraca bokiem do lampy i lekko się kołysze (bok czyta się najlepiej — widać, co jest w gnieździe)
		var sway := 0.0 if reduced_motion else 1.0
		_yaw = lerpf(_yaw, sway * 0.28 * sin(_t * 0.45), minf(1.0, delta * 1.5))
		_pitch = lerpf(_pitch, sway * (0.12 + 0.05 * sin(_t * 0.6)), minf(1.0, delta * 1.5))
	_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	# część pod kursorem wysuwa się z gniazda i pulsuje
	_pull = move_toward(_pull, 1.0, delta * 3.0)
	var off := Vector3.ZERO if reduced_motion else _hl_dir * PULL_M * ease(_pull, 0.4) * (0.85 + 0.15 * sin(_t * 3.0))
	for h in _hl:
		var n: Node3D = h["node"]
		if is_instance_valid(n):
			n.position = (h["base"] as Vector3) + off
	_glow.set_shader_parameter("strength", 0.65 if reduced_motion else 0.6 + 0.4 * sin(_t * 4.0))
	_view.modulate = Color(0.42, 0.46, 0.52) if _locked else Color.WHITE
	_lamp.light_energy = 2.5 if _locked else 5.0
	_rim.light_color = Color(0.9, 0.12, 0.08) if _locked else Color(0.45, 0.6, 0.9)
	_rim.light_energy = 1.6 if _locked else 1.0

## Brud na wszystkich siatkach broni (parametr instancji nakładki CleanJob.DIRT_SHADER).
func _apply_dirt() -> void:
	if not is_instance_valid(_model):
		return
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).set_instance_shader_parameter("amount", _dirt_amount)
