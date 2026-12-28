extends "res://scripts/enemy3d.gd"
## Zwłoki w świecie (MIMIC_PLAN.md M3): operator Patrolu Siedem, technik radiostacji albo górnik leżący na podłodze — ten sam model i
## dopasowanie co Mimik (PROP_SPEC `corpse` w enemy3d.gd, strój wybiera `model_path`), żeby Mimik udający zwłoki (M5) wyglądał tak samo.
## Poza leżenia jest wypiekana raz przy budowie: koniec klipu upadku gracza (`down`, char_clips.gd) plus wariant ułożenia z ziarna
## i opadanie pod ciężarem (`_drape`: tułów, głowa i kończyny kładą się na gruncie, zamiast wisieć w pozie z klipu), potem szkielet stoi — bez klipów, IK i oddechu w każdej klatce, koszt zbliżony do rekwizytu. Ciało opiera się najniższym punktem
## otoczki skóry na gruncie. Przeszukane (M4) zmienia ułożenie o szczegół: ręka odsunięta od ciała, głowa na drugą stronę.
##
## Mimik-zwłoki (M5, `build(…, mimic = true)`): ta sama poza, strój i materiał; różnią go sygnały: brak plamy pod ciałem (view3d), oczy
## otwarte — w snopie latarki łapią połysk (`mimic_lit` z widoku, jak u stojącego Mimika), a po BREATH_AFTER s ciągłego światła klatka
## piersiowa zaczyna się unosić. Tylko on liczy coś w klatce (`_process`); prawdziwe zwłoki stoją wypieczone.
## Echo krzyku (M8, `mimic_echo` 1 → 0): ciało drga — klatka i głowa szarpią się kilka razy z gasnącą siłą, gdy spod niego dobiega echo.
##
## Demaskacja Mimika-zwłok (M7, `rise`): ciało wstaje „wstecz” — klip upadku od końca do początku, bez podparcia rąk, z łukiem pleców;
## ułożenie (przetoczenie, podkulone nogi) gaśnie w pierwszej części ruchu. W tym czasie przemiana jak u stojącego (przedramiona, nakładka
## materiału, żółte oczy). Po RISE_S widok przechodzi na model wroga, który stoi w miejscu stóp zwłok.
##
## Mimik jako powalony kolega (M9, `build("res://…glb", "downed", …, faded = false)`): model postaci kolegi, poza to czysty koniec klipu upadku
## (jak u powalonego gracza — bez przetoczenia i skrętu głowy) i bez wyblaknięcia stroju; sygnały, drgnięcie i wstawanie jak u Mimika-zwłok.

## Strój → plik modelu MPFB (te same, co operatorzy — w ciemności i z daleka czytelne jako „człowiek z drużyny”).
const OUTFITS := {
	"patrol": "res://art/char3d/mpfb/male_scav.glb",       # Patrol Siedem (1.1): mundur polowy
	"tech": "res://art/char3d/mpfb/male_hazmat.glb",        # obsługa radiostacji (1.2): kombinezon
	"miner": "res://art/char3d/mpfb/male_medic.glb",        # górnicy (1.3)
}
## Sprzęt na plecach i przy pasie (plecak, butla, torby): ciało opiera się na gruncie sobą, sprzęt chowa się pod podłogą — oparte na plecaku
## wisiało ok. 0,35 m nad ziemią. Z kamery gry (z przodu, lekko z góry) wierzch podłogi zasłania to, co pod nim.
const GEAR := ["backpack", "chest_rig", "gear", "canteen", "medbag", "pouch_L", "pouch_R", "airtank", "harness"]
## Bryły stroju sztywno przypięte do boku ciała, zdejmowane w ułożeniach na boku: siatka → środki obrysu bryły w spoczynku (m, układ pliku).
## Torba z maską gazową na lewym biodrze munduru patrolu na boku i w skuleniu sterczała pionowo nad ciałem jak druga głowa (na plecach leży
## przy biodrze na ziemi i zostaje); bez fizyki nie opadnie, więc zwłoki na boku jej nie mają — zerwana przy upadku albo zabrana.
const SIDE_DROP := {"patrol": {"outfit": [Vector3(-0.0539, 0.9602, -0.2191)]}}
const SIDE_DROP_TOL := 0.05                      ## m: dopuszczalna odległość środka bryły od wpisu w SIDE_DROP
static var _drop_cache := {}                     ## klucz (plik, siatka) → ArrayMesh bez zdjętych brył
static var _kept_of := {}                        ## ten sam klucz → na powierzchnię zakresy indeksów, które zostają [od, do, …]; [] — nic nie odpada
static var _down_of := {}                        ## model → klip upadku przeliczony na jego szkielet
const POSES := ["back", "side", "curl", "downed"]  ## ułożenia (wariant pozy z klipu upadku; „downed” — sam klip, jak powalony gracz, M9)
const DOWN_T := 1.65                             ## s: koniec klipu upadku (char_clips.gd „down”, `scrub`)
const MOD := Color(0.78, 0.76, 0.72)             ## wyblakły, przybrudzony strój (ten sam u Mimika-zwłok, M5)
## Warkocz powalonego gracza na końcu klipu upadku (char3d.gd `_step_braid`): model → [głową w lewo, głową w prawo], a w nich położenie
## nasady i obroty kości `braid_1` → `braid_3`. Wypisuje je `test_corpses.gd -- --braids`; ten sam test porównuje je z żywą postacią.
const DOWNED_BRAID := {
	"female_scav": [[Vector3(-0.0440, 0.0969, -0.1852), Quaternion(-0.4146, 0.7040, -0.3964, -0.4188), Quaternion(0.1244, -0.0000, -0.2004, 0.9718), Quaternion(-0.0025, 0.0000, 0.0041, 1.0000)],
		[Vector3(0.0360, 0.0969, -0.1852), Quaternion(-0.2968, -0.0920, -0.3134, 0.8973), Quaternion(0.0261, -0.0000, -0.3462, 0.9378), Quaternion(-0.0006, -0.0000, 0.0076, 1.0000)]],
	"female_medic": [[Vector3(-0.0649, 0.0619, -0.1253), Quaternion(-0.3055, 0.6094, -0.2068, 0.7019), Quaternion(-0.5003, -0.0795, 0.2934, 0.8107), Quaternion(-0.0593, -0.1260, 0.1787, 0.9740)],
		[Vector3(0.0248, 0.0591, -0.1804), Quaternion(-0.2700, 0.1745, -0.2322, 0.9180), Quaternion(0.3408, -0.0054, -0.3920, 0.8545), Quaternion(0.0384, -0.1378, 0.0861, 0.9860)]],
}
const FLOOR_GAP := 0.004                          ## m: najniższy punkt skóry nad gruntem
const EYE_OFF := Vector3(0.12, 0.095, 0.033)     ## m: oczy względem kości głowy w spoczynku, gdy model nie ma siatki oczu (`glint_points`)
const BREATH_AFTER := 1.0                        ## s ciągłego snopu, po których „przyłapany” zaczyna oddychać
const BREATH_DEG := 8.0                          ## °: wychylenie klatki piersiowej
const BREATH_HZ := 0.3                           ## oddechy na sekundę (płytki, szybszy niż śpiący — wstrzymywał oddech)
const ECHO_DEG := 9.0                            ## °: drgnięcie klatki piersiowej przy echu krzyku (M8)
const ECHO_HEAD_DEG := 16.0                      ## °: szarpnięcie głowy przy echu
const ECHO_JERKS := 2.5                          ## szarpnięcia w czasie drgnięcia (enemy_mimic.gd ECHO_VIEW_S)

var outfit := "patrol"
var pose_id := "back"
var searched := false
var seed_v := 0
var mimic := false                               ## Mimik-zwłoki (M5)
var mimic_lit := 0.0                             ## 0..1 snop latarki na nim (view3d z `view_info` Mimika)
var mimic_echo := 0.0                            ## 1 → 0 drgnięcie przy echu krzyku (view3d z `view_info` Mimika, M8)
var rise_u := -1.0                               ## 0..1 postęp wstawania (M7); < 0 = leży
var _rise_since := 0.0                       ## s od demaskacji w ostatnim `rise`
const RISE_ARCH := 24.0                          ## °: łuk pleców w połowie wstawania
const RISE_VARIANT := 0.45                       ## ułamek wstawania, w którym gaśnie ułożenie (przetoczenie, nogi)
var _lie_rot := {}                               ## kość → obrót w wypieczonej pozie (początek wstawania)
var _rise_arc := PackedFloat32Array()            ## droga najszybszej części ciała od końca klipu upadku (0..1) w RISE_SAMPLES krokach — równe tempo wstawania
const RISE_SAMPLES := 48
static var _arc_of := {}                         ## model → `_rise_arc`
var _lie_pos := {}
var bare := []                                   ## kość → [obrót, miejsce, skala] w `rise` przed przemianą (enemy3d.gd `adopt`)
var fallen := false                              ## zabity, leżąc albo wstając: opada i zostaje na ziemi (`fall_back`)
var _fallen_t := 0.0
var _fall_from := 1.0                            ## `rise_u` w chwili śmierci
const FALL_BACK := 0.45                          ## s opadania z pełnego wstania
const FALL_SINK_M := 0.6                         ## m zapadania
const FALL_LIE := 4.0                            ## s leżenia, zanim ciało zapadnie się w ziemię jak u innych wrogów
var liked := false                               ## poza i strój z udawanego powalonego (`lie_like`)
var _lie_braid := -1                             ## kość nasady warkocza ułożonego z DOWNED_BRAID (−1 = brak)
var lit_w := 0.0                                 ## wygładzone `lit` (połysk oczu)
var breath_w := 0.0                              ## 0..1 waga oddechu (rośnie po BREATH_AFTER s światła)
var _lit_s := 0.0
var _breath_t := 0.0
var _chest_rest := Quaternion.IDENTITY           ## wypieczony obrót Spine2 (oddech dokłada się do niego)
var _mimic_eyes: Array = []
## Opadanie pod ciężarem (`_drape`): [kość, największy obrót w stopniach, staw zawiasowy (łokieć, kolano — zgięcie tylko w jedną stronę),
## część skóry bez kończyn (tułów: ręce opadają osobno)]. Od tułowia na zewnątrz — rodzic leży, zanim opadnie dziecko.
## Stopa do 60° (zgięcie podeszwowe kostki): przy 45° stopa podkulonej nogi zostawała oparta na ciele 6 cm nad gruntem.
const DRAPE := [
	["Spine", 20.0, false, true], ["Spine1", 22.0, false, true], ["Spine2", 24.0, false, true], ["Neck", 62.0, false, false], ["Head", 52.0, false, false],
	["LeftArm", 120.0, false, false], ["LeftForeArm", 140.0, true, false], ["LeftHand", 65.0, false, false],
	["RightArm", 120.0, false, false], ["RightForeArm", 140.0, true, false], ["RightHand", 65.0, false, false],
	["LeftUpLeg", 85.0, false, false], ["LeftLeg", 150.0, true, false], ["LeftFoot", 65.0, false, false],
	["RightUpLeg", 85.0, false, false], ["RightLeg", 150.0, true, false], ["RightFoot", 65.0, false, false],
]
const DRAPE_PASSES := 2                          ## przebiegi opadania
const PELVIS_TRIES := 3                          ## próby opuszczenia miednicy na grunt (`_pelvis_down`)
const PELVIS_TOL := 0.03                         ## m: miednica wyżej niż tyle nad gruntem — opuszczana
var _pelvis_idx := PackedInt32Array()            ## indeksy próbek otoczki miednicy (cache na model)
const UNPROP_TRIES := 3                          ## próby zdjęcia ciała z podpierającej kończyny (`_unprop`)
const DRAPE_STEP := 4.0                          ## °: krok szukania styku z gruntem (potem połowienie)
const DRAPE_TOL := 0.006                         ## m: styk z gruntem (najniższy punkt części skóry nad FLOOR_GAP)
const BEND_MAX := {"ForeArm": 145.0, "Leg": 150.0}   ## °: największe zgięcie łokcia i kolana (0 = prosto)
const UNBEND_MAX := 55.0                         ## °: o ile ciężar rozprostowuje łokieć albo kolano (sztywnieje — noga w bok nie prostuje się do końca)
var _drape_parts := {}                           ## kość → indeksy próbek otoczki jej części skóry (cache na model)

## Leży, więc nie stawia stóp i nie sięga dłońmi: podeszwy i zestawy dłoni (enemy3d.gd `setup`) z gęstej siatki człowieka to 0,4 s na darmo.
func _prepare_soles() -> void:
	pass

func _prepare_clip_sets() -> void:
	pass

## Mimik-zwłoki mają rany stojącego Mimika w tym samym stroju.
func _prime_skin(mp: String) -> void:
	super(mp)
	if mimic:
		ModelData.prime(mp, "mimik", _model, _sk, SPEC["mimik"], [SPEC["mimik"]["walk_clip"]], skin_caches())

func skin_caches() -> Dictionary:
	var out := super()
	out.merge({"kept": _kept_of, "down": _down_of, "arcs": _arc_of})
	return out

## Buduje model w stroju `out` (klucz OUTFITS albo ścieżka `res://…glb` — model gracza, M9) i ułożeniu `pose`; `flip` = −1 leży głową
## w drugą stronę (i drugim bokiem do kamery); `faded` — wyblakły, przybrudzony strój (zwłoki), bez niego świeży (powalony kolega).
## Najpierw do drzewa, potem `build`: poza nim każdy odczyt pozy kości liczy cały szkielet od nowa (układanie ciała 0,23 s zamiast ok. 0,05 s).
func build(out: String, pose: String, s: int, flip := 1.0, is_mimic := false, faded := true) -> bool:
	mimic = is_mimic
	var own := out.begins_with("res://") and ResourceLoader.exists(out)
	outfit = out if OUTFITS.has(out) or own else "patrol"
	pose_id = pose if pose in POSES else "back"
	seed_v = s
	model_path = out if own else String(OUTFITS[outfit])
	hull_skip = PackedStringArray(GEAR)
	hull_stride = 1
	life_seed = s
	if not setup("corpse"):
		return false
	if _ap != null:
		_ap.queue_free()                                  # odtwarzacz z pliku GLB co klatkę wracałby szkielet do pozy z pliku
		_ap = null
	# skala wspólna dla strojów i taka jak u postaci gracza (PROP_SPEC `scale` w enemy3d.gd): ten sam człowiek MPFB; dopasowanie z siatki „body”
	# powiększało technika (ucięte ciało pod kombinezonem) ok. 2,3×, a od 1.7.856 nie powiększa już nikogo (było ×1,141 — E2)
	if pose_id in ["side", "curl"] and not own and SIDE_DROP.has(outfit):
		_drop_islands(SIDE_DROP[outfit])
	rotation.y = PI if flip < 0.0 else 0.0                # głową w drugą stronę (obrót, nie lustro — lustro odwraca ściany siatki)
	if faded:
		for sm in _mats:
			(sm as ShaderMaterial).set_shader_parameter("mod", Vector4(MOD.r, MOD.g, MOD.b, 1.0))
	if is_inside_tree():
		_rebake()
	else:
		_bake()
	if mimic:
		_spec = _spec.duplicate()
		_spec["wounds"] = SPEC["mimik"]["wounds"]
		_open_pins()
		_wound_data()                                         # przy budowie, a nie przy pierwszej kuli
		for sd in [-1.0, 1.0]:
			var mi := make_glint(sd)
			mi.visible = false
			_model.add_child(mi)
			_mimic_eyes.append(mi)
		var cfg: Dictionary = SPEC["mimik"]
		var ec: Array = cfg["eye_color"]
		_eye_light = make_eye_light(cfg["eye_light"], Color(float(ec[0]), float(ec[1]), float(ec[2])))
		add_child(_eye_light)
	set_process(mimic)
	return true

## Zdejmuje z siatek bryły (spójne części siatki, scalane także po wspólnej pozycji wierzchołków na szwach UV) o środkach z `parts`
## (siatka → środki); otoczka skóry liczy się potem bez nich (osobny klucz w pamięci otoczek).
func _drop_islands(parts: Dictionary) -> void:
	var changed := false
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null or not parts.has(String(mi.name)):
			continue
		var key := model_path + ":" + String(mi.name)
		if not _drop_cache.has(key):
			if not _kept_of.has(key):
				_kept_of[key] = _kept_ranges(mi.mesh, parts[String(mi.name)])
			_drop_cache[key] = _without_islands(mi.mesh, _kept_of[key])
		if _drop_cache[key] != null:
			mi.mesh = _drop_cache[key]
			changed = true
	if changed:
		hull_skip.append("~side_drop")                            # inny klucz pamięci otoczek: ta sama siatka bez brył
		_hull = []

## Zakresy indeksów każdej powierzchni bez trójkątów brył, których środek obrysu leży przy którymś z `centers`; [], gdy nic nie pasuje.
static func _kept_ranges(mesh: Mesh, centers: Array) -> Array:
	var out := []
	var hit := false
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var par := PackedInt32Array()
		par.resize(v.size())
		for i in v.size():
			par[i] = i
		var root := func(x: int) -> int:
			while par[x] != x:
				par[x] = par[par[x]]
				x = par[x]
			return x
		var seen := {}
		for i in v.size():
			var k := v[i].snapped(Vector3.ONE * 0.0001)
			if seen.has(k):
				par[int(root.call(i))] = int(root.call(int(seen[k])))
			else:
				seen[k] = i
		for t in range(0, idx.size(), 3):
			for j in [1, 2]:
				var a: int = root.call(idx[t])
				var b: int = root.call(idx[t + j])
				if a != b:
					par[a] = b
		var box := {}
		for i in v.size():
			var r: int = root.call(i)
			box[r] = (box[r] as AABB).expand(v[i]) if box.has(r) else AABB(v[i], Vector3.ZERO)
		var drop := {}
		for r in box:
			var c := (box[r] as AABB).get_center()
			for want in centers:
				if c.distance_to(want as Vector3) < SIDE_DROP_TOL:
					drop[r] = true
		hit = hit or not drop.is_empty()
		var kept := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if drop.has(int(root.call(idx[t]))):
				continue
			if kept.is_empty() or kept[-1] != t:
				kept.append_array([t, t])
			kept[-1] = t + 3
		out.append(kept)
	return out if hit else []

## Kopia siatki tylko z tymi zakresami indeksów (`_kept_ranges`); null, gdy zostaje cała.
static func _without_islands(mesh: Mesh, kept: Array) -> Mesh:
	if kept.is_empty():
		return null
	var out := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for k in range(0, (kept[surface] as PackedInt32Array).size(), 2):
			keep.append_array(idx.slice(kept[surface][k], kept[surface][k + 1]))
		arrays[Mesh.ARRAY_INDEX] = keep
		var fmt: int = (mesh as ArrayMesh).surface_get_format(surface) if mesh is ArrayMesh else 0
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_material(surface, mesh.surface_get_material(surface))
	return out

## Mimik-zwłoki: połysk oczu w snopie i oddech po BREATH_AFTER s ciągłego światła; w ciemności wstrzymuje oddech i gasi połysk.
func _process(delta: float) -> void:
	step_mimic(delta)
	if _pins != null and _pins.count() > 0:
		_pins.step(delta, float((_spec["wounds"]["drip"] as Array)[2]))

func step_mimic(delta: float) -> void:
	if not mimic or _sk == null or rise_u >= 0.0:
		return
	lit_w = move_toward(lit_w, mimic_lit, delta / (0.3 if mimic_lit > lit_w else 0.6))
	_lit_s = _lit_s + delta if mimic_lit > 0.5 else 0.0
	breath_w = move_toward(breath_w, 1.0 if _lit_s >= BREATH_AFTER else 0.0, delta / (0.5 if _lit_s >= BREATH_AFTER else 1.5))
	_breath_t += delta
	var chest: int = _b["Spine2"]
	var head: int = _b["Head"]
	_sk.set_bone_pose_rotation(chest, _chest_rest)
	_sk.set_bone_pose_rotation(head, _lie_rot.get(head, _sk.get_bone_pose_rotation(head)))
	var lr := (_gp(_b["RightArm"]).origin - _gp(_b["LeftArm"]).origin).normalized()
	if breath_w > 0.001:
		_rot_world(chest, lr, deg_to_rad(BREATH_DEG) * breath_w * (0.5 - 0.5 * cos(_breath_t * TAU * BREATH_HZ)))
	if mimic_echo > 0.001:
		var jerk := echo_jerk(mimic_echo)
		_rot_world(chest, lr, deg_to_rad(ECHO_DEG) * jerk)
		_rot_world(head, _to_sk(_body_axis()), deg_to_rad(ECHO_HEAD_DEG) * jerk)
	_place_mimic_eyes()

## Drgnięcie przy echu (−1..1): `w` 1 → 0 w czasie drgnięcia; szarpnięcia gasną z kwadratem wagi.
static func echo_jerk(w: float) -> float:
	return w * w * sin((1.0 - w) * TAU * ECHO_JERKS)

## Światło oczu wrogów (EYE_LIT_LAYER) nie pada na prawdziwe zwłoki, więc udawane dostają tę warstwę dopiero, gdy wstają. Powalony kolega leży
## na warstwie aktorów, którą to światło oświetla — jego udawacz ma ją od początku.
func eye_light_layers(world_layer: int, actors_layer: int) -> void:
	super(world_layer, actors_layer)
	_eye_layer(pose_id == "downed")

func _eye_layer(on: bool) -> void:
	if _eye_light == null:
		return
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		mi.layers = mi.layers | EYE_LIT_LAYER if on else mi.layers & ~EYE_LIT_LAYER

## Oczy przy kości głowy (przestrzeń szkieletu → węzeł modelu), widoczne tylko z połyskiem.
func _place_mimic_eyes(shine := true) -> void:
	var hp := _gp(_b["Head"])
	var rest := _sk.get_bone_global_rest(_b["Head"])
	var rel := _transform_under(_sk, _model)
	for e in _mimic_eyes:
		var mi := e as MeshInstance3D
		var sd := float(mi.get_meta("side"))
		var p := rest.origin + (_glint_at[1 if sd > 0.0 else 0] as Vector3 if _glint_at.size() == 2 else Vector3(EYE_OFF.x, EYE_OFF.y, EYE_OFF.z * sd))
		put_glint(mi, rel * hp * rest.affine_inverse(), p, 1.0 + MORPH_EYE * morph_weight(_rise_since) if rise_u >= 0.0 else 1.0)
		if shine:
			(mi.material_override as ShaderMaterial).set_shader_parameter("col", Color(SHINE, lit_w))
			(mi.material_override as ShaderMaterial).set_shader_parameter("gain", GLINT_LIT)
			mi.visible = lit_w > 0.02

## Przeszukane (M4): ułożenie zmienia się o szczegół, który widać z kamery gry.
func set_searched(on: bool) -> void:
	if on == searched or _sk == null:
		return
	searched = on
	_bake()

## Poza: koniec klipu upadku → wariant → oparcie na gruncie.
func _bake() -> void:
	rise_u = -1.0
	_sk.reset_bone_poses()
	_down_at(DOWN_T)
	_variant()
	_lay_braid()
	_settle()
	if pose_id != "downed":
		_drape()                                                  # powalony gracz (M9) leży jak w char3d.gd — Mimik musi wyglądać tak samo
	_sk.force_update_all_bone_transforms()
	_chest_rest = _sk.get_bone_pose_rotation(_b["Spine2"])
	for i in _sk.get_bone_count():
		_lie_rot[i] = _sk.get_bone_pose_rotation(i)
		_lie_pos[i] = _sk.get_bone_pose_position(i)

## Warkocz powalonego kolegi leży za barkiem jak u gracza.
func _lay_braid() -> void:
	var lies: Array = DOWNED_BRAID.get(model_path.get_file().get_basename(), [])
	if pose_id != "downed" or lies.is_empty() or not Char3D.braid_spring:
		return
	var lie: Array = lies[1 if absf(rotation.y) > 1.0 else 0]
	_lie_braid = _sk.find_bone("braid_1")
	_sk.set_bone_pose_scale(_lie_braid, Vector3.ONE * Char3D.BRAID_SIZE)
	_sk.set_bone_pose_position(_lie_braid, lie[0])
	for i in 3:
		_sk.set_bone_pose_rotation(_sk.find_bone("braid_%d" % (i + 1)), lie[i + 1])

## Poza z klipu upadku gracza w chwili `t` (od zresetowanej pozy).
func _down_at(t: float) -> void:
	if not _down_of.has(model_path):
		_down_of[model_path] = CharClips.clip(String(_spec["lie_clip"]), _sk)
	var anim: Animation = _down_of[model_path]
	if anim == null:
		return
	for k in anim.get_track_count():
		var bone := _sk.find_bone(String(anim.track_get_path(k).get_concatenated_subnames()))
		if bone < 0:
			continue
		match anim.track_get_type(k):
			Animation.TYPE_ROTATION_3D:
				_sk.set_bone_pose_rotation(bone, anim.rotation_track_interpolate(k, t))
			Animation.TYPE_POSITION_3D:
				_sk.set_bone_pose_position(bone, anim.position_track_interpolate(k, t))

## Klip upadku ma szybkie odcinki (sam upadek), więc wstawanie w równym czasie klipu szarpało: postęp `rise` idzie po drodze, jaką
## w klipie od końca przebywa najszybsza część ciała (głowa, biodra, dłonie, stopy; po oparciu na gruncie), a nie po czasie.
func _prepare_rise() -> void:
	if _arc_of.has(model_path):
		_rise_arc = _arc_of[model_path]
		return
	_rise_arc = PackedFloat32Array()
	var prev: Array = []
	var acc := 0.0
	for i in RISE_SAMPLES + 1:
		_sk.reset_bone_poses()
		_down_at(DOWN_T * (1.0 - float(i) / RISE_SAMPLES))
		_settle()
		_sk.force_update_all_bone_transforms()
		var pts := ["Head", "Hips", "LeftHand", "RightHand", "LeftFoot", "RightFoot"].map(func(b: String) -> Vector3: return _node_pt(_b[b]))
		if not prev.is_empty():
			var step := 0.0
			for j in pts.size():
				step = maxf(step, (pts[j] as Vector3).distance_to(prev[j]))
			acc += step
		prev = pts
		_rise_arc.append(acc)
	if acc > 0.0:
		for i in _rise_arc.size():
			_rise_arc[i] /= acc
		_arc_of[model_path] = _rise_arc

## Czas klipu upadku dla postępu drogi `k` (0 = koniec klipu, leży; 1 = początek, stoi).
func _rise_time(k: float) -> float:
	var n := _rise_arc.size()
	if n < 2:
		return DOWN_T * (1.0 - k)
	for i in n - 1:
		if k <= _rise_arc[i + 1] or i == n - 2:
			var span := maxf(_rise_arc[i + 1] - _rise_arc[i], 0.0001)
			var f := clampf((k - _rise_arc[i]) / span, 0.0, 1.0)
			return DOWN_T * (1.0 - (float(i) + f) / (n - 1))
	return 0.0

## Wstawanie Mimika-zwłok (M7): `u` 0..1 → klip upadku od końca, ułożenie gaśnie do RISE_VARIANT, łuk pleców, przemiana `since` s od demaskacji.
func rise(u: float, since: float) -> void:
	if _sk == null:
		return
	if rise_u < 0.0:
		_eye_layer(true)
	if _rise_arc.is_empty() and is_inside_tree():
		_prepare_rise()
	rise_u = clampf(u, 0.0, 1.0)
	_rise_since = since
	var k := smoothstep(0.0, 1.0, rise_u)
	_sk.reset_bone_poses()
	_down_at(_rise_time(k))
	var lw := 1.0 - smoothstep(0.0, RISE_VARIANT, rise_u)
	if lw > 0.0 and not _lie_rot.is_empty():
		for i in _lie_rot:
			_sk.set_bone_pose_rotation(i, _sk.get_bone_pose_rotation(i).slerp(_lie_rot[i], lw))
			_sk.set_bone_pose_position(i, _sk.get_bone_pose_position(i).lerp(_lie_pos[i], lw))
		if _lie_braid >= 0:
			_sk.set_bone_pose_scale(_lie_braid, Vector3.ONE * lerpf(1.0, Char3D.BRAID_SIZE, lw))
	var lr := (_gp(_b["RightArm"]).origin - _gp(_b["LeftArm"]).origin).normalized()
	var arch := deg_to_rad(RISE_ARCH) * sin(PI * rise_u)
	_rot_world(_b["Spine1"], lr, arch * 0.5)                # pierś wypchnięta, głowa w tył — ciało ciągnie się w górę od mostka
	_rot_world(_b["Spine2"], lr, arch * 0.5)
	_rot_world(_b["Head"], lr, arch * 0.6)
	bare.clear()
	for i in _sk.get_bone_count():
		bare.append([_sk.get_bone_pose_rotation(i), _sk.get_bone_pose_position(i), _sk.get_bone_pose_scale(i)])
	var w := morph_weight(since)
	_morph_bones(w, rise_u / _fall_from if fallen else 1.0)
	morph_overlay(w)
	_settle()
	if liked:
		_tilt.position.y *= smoothstep(0.0, RISE_VARIANT, rise_u)      # ragdoll leży już na gruncie: oparcie otoczki dochodzi w trakcie wstawania
	_sk.force_update_all_bone_transforms()
	_place_worn()
	for e in _mimic_eyes:
		(e.material_override as ShaderMaterial).set_shader_parameter("col", Color(1.0, 0.8, 0.25).lerp(Color(1.0, 0.96, 0.62), w))
		(e.material_override as ShaderMaterial).set_shader_parameter("gain", GLINT_BARE)
		e.visible = true
	_place_mimic_eyes(false)
	_rise_glow(since)

## Wstaje z miejsca, w którym leżał udawany powalony (mimic_decoy.gd): jego poza, strój i sprzęt.
func lie_like(c3: Node2D) -> void:
	liked = true
	_tilt.position = Vector3.ZERO
	take_look(c3._char_node)
	adopt(c3._sk)
	for i in _sk.get_bone_count():
		_lie_rot[i] = _sk.get_bone_pose_rotation(i)
		_lie_pos[i] = _sk.get_bone_pose_position(i)
	take_gear(c3)

## Mimik zginął, zanim wstał: ciało opada tą samą drogą, a obwódka i oczy gasną. `since` — chwila przemiany, w której zginął.
func fall_back(since: float) -> void:
	fallen = true
	_fallen_t = 0.0
	_fall_from = maxf(rise_u, 0.001)
	rise(maxf(rise_u, 0.0), since)
	for e in _mimic_eyes:
		e.visible = false

## Klatka zabitego; `false`, gdy ciało już się zapadło.
func lie_dead(delta: float) -> bool:
	_fallen_t += delta
	var sink := smoothstep(FALL_LIE, FALL_LIE + CORPSE_SINK, _fallen_t)
	if sink >= 1.0:
		return false
	if _fallen_t <= FALL_BACK + 0.1:
		rise(move_toward(rise_u, 0.0, delta / FALL_BACK), _rise_since)
		for e in _mimic_eyes:
			e.visible = false
	elif sink > 0.0:
		_tilt.position.y -= delta * FALL_SINK_M / CORPSE_SINK
		_place_worn()                                    # sprzęt przy kościach zapada się razem z ciałem
	_pins_place()                                        # co klatkę: strużka rośnie także na nieruchomym ciele
	return true

## Trafienia Mimika, który wstaje albo zginął na ziemi (widok, co klatkę): rana na ciele, które właśnie widać. Model wroga przejmuje je
## razem z pozą (enemy3d.gd `take_corpse`).
## `on`: to ciało widać jako wstające albo zabite. Potem trafienia bierze model wroga, a leżący przebrany ran nie ma. Na końcu, bo miejsca ran
## idą do shadera w świecie, a widok ustawia głębię ciała dopiero po `rise`.
func track_rise(info: Dictionary, on := true) -> void:
	var seq := int(info.get("hit_seq", -1))
	if _pins == null or seq < 0:
		return
	if on:
		_track_wounds(info, seq)
	elif _pins.count() > 0:
		_clear_pins()
	_hit_seen = seq
	_pins_place()

## Leżący ma głowę na końcu, a serwer daje strefę głowy z samej wysokości: kula w stopy, na samej górze niskiej strefy trafień, malowała ranę
## na twarzy, 20 px dalej. Obrażenia i reakcja zostają z serwera. Trafiony w głowę po demaskacji ma `at` na wysokości stojącego.
const LYING_HEAD := Vector2(12.0, 7.0)       ## px: głowa leżącego od środka ciała (we wszystkich ułożeniach) i jak daleko od niej trafienie jest jeszcze raną głowy
const LYING_TOP := 6.0                       ## px: wyżej to już strefa stojącego (enemy_mimic.gd `LYING` ma 5 px)
func _wound_zone(at: Vector2, zone: int) -> int:
	if zone & HIT_HEAD == 0 or at.y < -LYING_TOP:
		return zone
	var head := -LYING_HEAD.x if absf(rotation.y) < 1.0 else LYING_HEAD.x      # tam leżała, gdy padła kula: dołączający widzi go już w połowie wstawania
	return zone if absf(at.x - head) < LYING_HEAD.y else zone & ~HIT_HEAD

## Ciało z ziemi stoi w pozie, zanim `track_rise` policzy rany, więc na nic nie czekają.
func _late_waits() -> bool:
	return false

## Leży albo wstaje: punkt trafienia schodzi na najbliższą oś ciała, a nie na oś na tej samej wysokości.
func _core_spot(at: Vector2, zone: int) -> Vector2:
	if zone & HIT_HEAD or _sk == null:
		return at
	var to_px := (global_transform if is_inside_tree() else transform) * _transform_under(_sk, self)
	var me := (global_transform if is_inside_tree() else transform).origin
	var from := Vector2(at.x * WOUND_IN, -at.y)
	var best := INF
	var out := from
	for c in CORE:
		var a := (to_px * _gp(_b[c[0]]).origin - me) / PX
		var b := (to_px * _gp(_b[c[1]]).origin - me) / PX
		var p := Geometry2D.get_closest_point_to_segment(from, Vector2(a.x, a.y), Vector2(b.x, b.y))
		if p.distance_squared_to(from) < best:
			best = p.distance_squared_to(from)
			out = p
	return Vector2(out.x / WOUND_IN, -out.y)

## Obwódka i światło oczu wstającego — te same co u modelu wroga, który go zastąpi (enemy3d.gd `_human_glow`).
func _rise_glow(since: float) -> void:
	var cfg: Dictionary = SPEC["mimik"]
	var k := HOLD_GLOW * morph_glow(since) * (1.0 - smoothstep(0.0, FALL_BACK, _fallen_t) if fallen else 1.0)
	for sm in _mats:
		(sm as ShaderMaterial).set_shader_parameter("flare", k * float(cfg["flare"]))
	if _eye_light == null:
		return
	var lc: Dictionary = cfg["eye_light"]
	_eye_light.visible = k > 0.01
	_eye_light.light_energy = float(lc["energy"]) * k
	if _eye_light.visible and is_inside_tree() and _mimic_eyes.size() == 2:
		var at: Array = lc["at"]
		var mid := ((_mimic_eyes[0] as Node3D).global_position + (_mimic_eyes[1] as Node3D).global_position) * 0.5
		var ahead := (_sk.global_transform.basis * (_gp(_b["Head"]).basis * (_sk.get_bone_global_rest(_b["Head"]).basis.inverse() * Vector3.RIGHT))).normalized()
		_eye_light.global_position = mid + ahead * float(at[0]) + Vector3.UP * float(at[1]) + Vector3.BACK * float(at[2])

## Koniec wstawania (widok przeszedł na model wroga) albo restart: znów leży bez przemiany.
func end_rise() -> void:
	fallen = false
	_clear_pins()
	_rise_glow(-1.0)
	_eye_layer(pose_id == "downed")
	morph_overlay(0.0)
	for e in _mimic_eyes:
		e.scale = Vector3.ONE
	_bake()

## Zbudowane przed wejściem do drzewa (narzędzia, testy): skóra nie dostała zmiany pozy (szkielet odświeża ją dopiero w drzewie) — wypiekamy
## jeszcze raz.
func _ready() -> void:
	if _sk != null:
		_rebake.call_deferred()

func _rebake() -> void:
	var u := rise_u
	if mimic:
		_prepare_rise()                        # dopiero w drzewie: poza nim kości nie przeliczają się po zmianie pozy i droga wychodziła zerowa (wstawał w 0,2 s)
	_bake()
	if u >= 0.0:
		rise(u, _rise_since)                   # zbudowane w połowie wstawania (dołączający): wypiek nie kładzie go z powrotem

## Ułożenie wg `pose_id` i ziarna. Kierunki liczone w przestrzeni węzła (ciało wzdłuż osi x, głowa w stronę −x, kamera gry od +z) i przeliczane
## do przestrzeni szkieletu (`_to_sk`) — dziś różnią się tylko skalą, ale poza nie zależy od tego, jak armatura siedzi w pliku GLB. Klip upadku kończy się w różnym przetoczeniu,
## więc tułów obracamy wokół osi ciała do zadanego: „back” — przodem ku górze (+y), „side” — przetoczony na bok przodem ku kamerze,
## wierzchnia noga zgięta, „curl” — na boku, obie nogi podkulone. Ziarno dobiera kąty i odchyla głowę, żeby dwa ciała w tym samym ułożeniu
## nie były bliźniakami. Przeszukane: ręka odciągnięta od ciała w stronę kamery, głowa na drugą stronę.
func _variant() -> void:
	if pose_id == "downed":
		return                                                    # powalony gracz leży w samym końcu klipu upadku (char3d.gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var roll := 0.0
	match pose_id:
		"back": roll = deg_to_rad(rng.randf_range(-8.0, 8.0))
		"side": roll = deg_to_rad(rng.randf_range(58.0, 72.0))
		"curl": roll = deg_to_rad(rng.randf_range(70.0, 82.0))
	_roll_to(roll)
	if pose_id == "back":
		for side in ["Left", "Right"]:
			_arm_lay(side, rng)                                   # klip kończy się z dłońmi przy twarzy („bokser”) — ręce bezwładnie na ziemi
			_leg_out(side, deg_to_rad(rng.randf_range(20.0, 40.0)))  # stopy opadają na zewnątrz, nie stoją palcami w górę
	if pose_id == "side":
		_leg_to("Right", 55.0, -35.0)                            # wierzchnia noga zgięta przed ciałem
	elif pose_id == "curl":
		_leg_to("Right", 62.0, -48.0)
		_leg_to("Left", 48.0, -60.0)
	var turn := deg_to_rad(rng.randf_range(15.0, 35.0)) * (1.0 if rng.randf() < 0.5 else -1.0)
	if searched:
		turn = -turn
		var top := "Right"
		if pose_id != "back" and _node_pt(_b["LeftArm"]).y > _node_pt(_b["RightArm"]).y:
			top = "Left"                                          # na boku odsunięta ręka to wierzchnia — przygniecionej nikt nie wyciągnie
		_arm_out(top)
	_rot_world(_b["Head"], _to_sk(_body_axis()), turn)

## Kierunek z przestrzeni węzła do przestrzeni szkieletu (znormalizowany).
func _to_sk(v: Vector3) -> Vector3:
	return (_transform_under(_sk, self).basis.inverse() * v).normalized()

## Punkt kości w przestrzeni węzła.
func _node_pt(i: int) -> Vector3:
	return _transform_under(_sk, self) * _gp(i).origin

## Oś ciała w przestrzeni węzła: od bioder ku głowie.
func _body_axis() -> Vector3:
	return (_node_pt(_b["Head"]) - _node_pt(_b["Hips"])).normalized()

## Przód tułowia w przestrzeni węzła (prostopadły do osi ciała i linii barków).
func chest_forward() -> Vector3:
	var lr := _node_pt(_b["RightArm"]) - _node_pt(_b["LeftArm"])
	return _body_axis().cross(lr).normalized()

## Obraca całe ciało (biodra) wokół osi ciała tak, żeby przód tułowia był `roll` radianów od pionu (+y) w stronę kamery (+z).
func _roll_to(roll: float) -> void:
	var a := _body_axis()
	var f := chest_forward()
	var want := Vector3(0.0, cos(roll), sin(roll))
	f = (f - a * f.dot(a)).normalized()
	want = (want - a * want.dot(a)).normalized()
	var ang := f.signed_angle_to(want, a)
	if absf(ang) > 0.001:
		_rot_world(_b["Hips"], _to_sk(a), ang)

## Noga `side` na płasko w płaszczyźnie x–z węzła: udo pod kątem `thigh` od osi ciała (+x, ku stopom) w stronę kamery (+z), goleń `shin`
## stopni od osi.
func _leg_to(side: String, thigh: float, shin: float) -> void:
	var up: int = _b[side + "UpLeg"]
	var knee: int = _b[side + "Leg"]
	var foot: int = _b[side + "Foot"]
	var lens: Array = _leg_len[side]
	var t := _to_sk(Vector3(cos(deg_to_rad(thigh)), 0.0, sin(deg_to_rad(thigh))))
	_point_bone(up, knee, _gp(up).origin + t * float(lens[0]))
	var sh := _to_sk(Vector3(cos(deg_to_rad(shin)), 0.0, sin(deg_to_rad(shin))))
	_point_bone(knee, foot, _gp(knee).origin + sh * float(lens[1]))

## Ręka leżącego na plecach bezwładnie na ziemi: ramię odchylone od tułowia o 15–70° (od osi ciała ku stopom na zewnątrz), łokieć zgięty
## 5–45° w płaszczyźnie gruntu; kąty z ziarna, osobno dla każdej ręki. Wysokość dopasowuje potem `_drape`.
func _arm_lay(side: String, rng: RandomNumberGenerator) -> void:
	var arm: int = _b[side + "Arm"]
	var fore: int = _b[side + "ForeArm"]
	var hand: int = _b[side + "Hand"]
	var lens: Array = _arm_len[side]
	var feet := -_body_axis()
	feet = Vector3(feet.x, 0.0, feet.z).normalized()
	var o := _node_pt(arm) - _node_pt(_b["Spine2"])
	var out := Vector3(o.x, 0.0, o.z)
	out = (out - feet * out.dot(feet)).normalized()
	var a := deg_to_rad(rng.randf_range(15.0, 70.0))
	var bend := deg_to_rad(rng.randf_range(5.0, 45.0)) * (1.0 if rng.randf() < 0.6 else -1.0)
	var u := (feet * cos(a) + out * sin(a) + Vector3.DOWN * 0.08).normalized()
	var f := (feet * cos(a + bend) + out * sin(a + bend) + Vector3.DOWN * 0.04).normalized()
	_point_bone(arm, fore, _gp(arm).origin + _to_sk(u) * float(lens[0]))
	_point_bone(fore, hand, _gp(fore).origin + _to_sk(f) * float(lens[1]))

## Noga wyprostowana w kolanie i obrócona wokół własnej osi (biodro → kolano) tak, że palce stopy uciekają od osi ciała — u bezwładnego
## leżącego na plecach stopy opadają na boki.
func _leg_out(side: String, ang: float) -> void:
	var up: int = _b[side + "UpLeg"]
	var knee: int = _b[side + "Leg"]
	var toe := _sk.find_bone(PRE + side + "ToeBase")
	if toe < 0:
		return
	var ax := _node_pt(knee) - _node_pt(up)
	if ax.length() < 0.001:
		return
	ax = ax.normalized()
	var hips := _node_pt(_b["Hips"])
	var body := _body_axis()
	var lateral := func() -> float:
		var v := _node_pt(toe) - hips
		return (v - body * v.dot(body)).length()
	var foot: int = _b[side + "Foot"]
	_point_bone(knee, foot, _gp(knee).origin + _to_sk(ax) * float(_leg_len[side][1]))   # kolano prosto: przy zgiętym obrót uda zadzierał goleń
	_sk.force_update_all_bone_transforms()
	var before: float = lateral.call()
	_rot_world(up, _to_sk(ax), ang)
	if float(lateral.call()) < before:
		_rot_world(up, _to_sk(ax), -2.0 * ang)              # w drugą stronę — to była rotacja do środka

## Ręka odciągnięta od ciała ku kamerze i lekko ku głowie (przeszukane: ktoś ją odsunął, żeby dostać się do kieszeni).
func _arm_out(side: String) -> void:
	var arm: int = _b[side + "Arm"]
	var fore: int = _b[side + "ForeArm"]
	var hand: int = _b[side + "Hand"]
	var lens: Array = _arm_len[side]
	_point_bone(arm, fore, _gp(arm).origin + _to_sk(Vector3(-0.25, 0.1, 0.96)) * float(lens[0]))
	_point_bone(fore, hand, _gp(fore).origin + _to_sk(Vector3(0.35, 0.05, 0.93)) * float(lens[1]))

# ---------------------------------------------------------------- opadanie pod ciężarem

## Klip upadku kończy się w pozie żywego człowieka w chwili zderzenia z ziemią: głowa uniesiona, ręce i nogi w powietrzu (na plecach dłoń
## 0,3 m, na boku wierzchni łokieć 0,8 m nad gruntem) — zwłoki wyglądały jak manekin. Bez fizyki: po kolei (DRAPE) każda kość obraca się
## wokół swojego stawu w dół, aż najniższy punkt jej części skóry dotknie gruntu, najwyżej o zadany kąt; łokieć i kolano tylko na zawiasie
## i w granicach zgięcia. Część, która przy tym weszła pod grunt (ręka pod opadającym tułowiem), wraca na jego powierzchnię.
func _drape() -> void:
	if _hull.is_empty():
		_prepare_hull()
	if _hull.is_empty():
		return
	_prepare_drape_parts()
	for _pass in DRAPE_PASSES:
		_drape_pass()
	_sk.force_update_all_bone_transforms()
	for _i in UNPROP_TRIES:
		if not _unprop():
			break
		_sk.force_update_all_bone_transforms()
		_settle()
		_sk.force_update_all_bone_transforms()
		_drape_pass()
		_sk.force_update_all_bone_transforms()
	_sk.force_update_all_bone_transforms()
	_settle()
	for _i in PELVIS_TRIES:
		if not _pelvis_down():
			break
	_sk.force_update_all_bone_transforms()
	_settle()
	_sk.force_update_all_bone_transforms()
	_drape_pass()
	_sk.force_update_all_bone_transforms()
	_settle()

## Miednica na grunt: opadanie kładzie kończyny i kręgosłup, ale nie rusza bioder — na boku i skulone ciało wisiało mostkiem między stopą
## a głową (miednica 0,2–0,4 m nad gruntem, kręgosłup wygięty w dół, głowa niżej bioder: „stanie na głowie”, siedzenie na plecaku).
## Biodra schodzą do gruntu, a części, które weszły pod niego (nogi, tułów), wracają na powierzchnię kolejnym przebiegiem opadania.
## Zwraca true, gdy przesunął.
func _pelvis_down() -> bool:
	_sk.force_update_all_bone_transforms()
	var low := _pelvis_low()                                       # przestrzeń węzła — z przesunięciem `_tilt` (jak `_part_low`)
	if not is_finite(low) or low <= FLOOR_GAP + PELVIS_TOL:
		return false
	var hips: int = _b["Hips"]
	var par := _sk.get_bone_parent(hips)
	var pb := _sk.get_bone_global_pose(par).basis if par >= 0 else Basis.IDENTITY
	var per_m := _transform_under(_sk, self).basis.get_scale().y
	var q0 := _lie_score()
	var saved := _save_pose()
	var amount := low - FLOOR_GAP
	# całe ciało schodzi z biodrami, a nogi i tułów wracają nad grunt w stawach; gdy któraś kończyna nie umie wyjść spod gruntu
	# (zgięta noga na boku), wyrównanie podniosłoby całe ciało z powrotem — wtedy próba z połową zejścia
	for _try in 3:
		_sk.set_bone_pose_position(hips, _sk.get_bone_pose_position(hips) + pb.inverse() * (_to_sk(Vector3.DOWN) * amount / per_m))
		for _pass in DRAPE_PASSES:
			_drape_pass()
		_sk.force_update_all_bone_transforms()
		_settle()
		_sk.force_update_all_bone_transforms()
		if _lie_score() < q0 - 0.01:
			return true
		_load_pose(saved)
		amount *= 0.5
	return false

## Jak bardzo ciało wisi nad gruntem: najniższy punkt miednicy i tułowia (m nad gruntem, suma).
func _lie_score() -> float:
	var torso := _sk.find_bone(PRE + "Spine")
	var t := _part_low(torso) if torso >= 0 and _drape_parts.has(torso) else FLOOR_GAP
	return _pelvis_low() + t - 2.0 * FLOOR_GAP

func _save_pose() -> Array:
	var rot := []
	var pos := []
	for i in _sk.get_bone_count():
		rot.append(_sk.get_bone_pose_rotation(i))
		pos.append(_sk.get_bone_pose_position(i))
	return [rot, pos, _tilt.position]

func _load_pose(saved: Array) -> void:
	for i in _sk.get_bone_count():
		_sk.set_bone_pose_rotation(i, saved[0][i])
		_sk.set_bone_pose_position(i, saved[1][i])
	_tilt.position = saved[2]
	_sk.force_update_all_bone_transforms()

## Najniższy punkt skóry samej miednicy (próbki otoczki, których główną kością są biodra), przestrzeń węzła.
func _pelvis_low() -> float:
	if _pelvis_idx.is_empty():
		var hips: int = _b["Hips"]
		var owner_of := _hull_owner_map()
		for i in _hull.size():
			if _hull_main(_hull[i], owner_of) == hips:
				_pelvis_idx.append(i)
	var xf := _transform_under(_sk, self)
	var low := INF
	for i in _pelvis_idx:
		var point := Vector3.ZERO
		for inf in _hull[i]:
			point += _gp(int(inf[0])) * (inf[1] as Vector3) * float(inf[2])
		low = minf(low, (xf * point).y)
	return low

## Kończyna niżej niż tułów — wbita w grunt albo podpierająca go jak statyw (dolny łokieć pod ciałem na boku: po oparciu tułów wisiał
## 0,3 m nad gruntem): odchyla się w barku / biodrze do poziomu tułowia, który potem opada. Zwraca true, gdy coś odchylił.
func _unprop() -> bool:
	var torso := _sk.find_bone(PRE + "Spine")
	if torso < 0 or not _drape_parts.has(torso):
		return false
	var t_low := _part_low(torso)
	var moved := false
	for root_name in ["LeftArm", "RightArm", "LeftUpLeg", "RightUpLeg"]:
		var b := _sk.find_bone(PRE + root_name)
		if b < 0 or not _drape_parts.has(b):
			continue
		_sk.force_update_all_bone_transforms()
		if _part_low(b) < t_low - 0.03:
			_drop(b, deg_to_rad(120.0 if root_name.ends_with("Arm") else 60.0), false, -1, Vector3.ZERO, t_low)
			moved = true
	return moved

## Jeden przebieg opadania po DRAPE (drugi poprawia kości, które pierwszy położył na części, która potem opadła).
func _drape_pass() -> void:
	for d in DRAPE:
		var b := _sk.find_bone(PRE + String(d[0]))
		if b >= 0 and _drape_parts.has(b):
			_sk.force_update_all_bone_transforms()
			if String(d[0]).ends_with("Hand"):
				_hand_flat(String(d[0]).trim_suffix("Hand"))
				_sk.force_update_all_bone_transforms()
			_drop(b, deg_to_rad(float(d[1])), bool(d[2]))
			if String(d[0]) == "Head":
				_sk.force_update_all_bone_transforms()
				if _part_low(b) > FLOOR_GAP + 0.04 and _b.has("Spine2"):
					_drop(_b["Spine2"], deg_to_rad(24.0), false, b)
					_sk.force_update_all_bone_transforms()
					_drop(b, deg_to_rad(float(d[1])), false)
			if bool(d[2]):
				_sk.force_update_all_bone_transforms()
				if absf(_part_low(b) - FLOOR_GAP) > DRAPE_TOL:
					# zawias nie sięga gruntu albo nie wyciąga części spod niego (odsunięta ręka przeszukanego): obrót w barku / biodrze
					# wokół osi ramienia / uda przetacza zgiętą część na ziemię
					var par := _sk.get_bone_parent(b)
					var seg := (_node_pt(b) - _node_pt(par)).normalized()
					var twist := 90.0 if String(d[0]).ends_with("ForeArm") else 45.0
					_drop(par, deg_to_rad(twist), false, b, seg)
					_sk.force_update_all_bone_transforms()
					_drop(b, deg_to_rad(float(d[1])), true)
					if String(d[0]).ends_with("ForeArm"):
						_sk.force_update_all_bone_transforms()
						if _part_low(b) > FLOOR_GAP + 0.04:
							# luźny rękaw kurtki przy barku dotknął gruntu przed łokciem: opuść ramię tak, by przedramię opadło na ziemię
							_drop(par, deg_to_rad(95.0), false, b)
							_sk.force_update_all_bone_transforms()
							_drop(b, deg_to_rad(float(d[1])), true)

## Dłoń płasko: nadgarstek prosto jak przedramię, potem obrót wokół osi dłoni, aż linia kostek (palec wskazujący → mały) jest pozioma —
## w klipie dłonie stały na krawędzi z palcami w górę (jak przy machaniu).
func _hand_flat(side: String) -> void:
	var hand := _sk.find_bone(PRE + side + "Hand")
	var fore := _sk.find_bone(PRE + side + "ForeArm")
	var mid := _sk.find_bone(PRE + side + "HandMiddle1")
	var idx := _sk.find_bone(PRE + side + "HandIndex1")
	var pky := _sk.find_bone(PRE + side + "HandPinky1")
	if hand < 0 or fore < 0 or mid < 0 or idx < 0 or pky < 0:
		return
	var g := _gp(hand).origin
	_point_bone(hand, mid, g + (g - _gp(fore).origin).normalized() * (_gp(mid).origin - g).length())
	_sk.force_update_all_bone_transforms()
	var ax := (_node_pt(mid) - _node_pt(hand)).normalized()
	var w := _node_pt(pky) - _node_pt(idx)
	w = (w - ax * w.dot(ax))
	var h := ax.cross(Vector3.UP)
	if w.length() < 0.0001 or h.length() < 0.05:
		return
	h = h.normalized()
	if h.dot(w) < 0.0:
		h = -h
	var ang := w.normalized().signed_angle_to(h, ax)
	if absf(ang) > 0.001:
		_rot_world(hand, _to_sk(ax), ang)

## Próbki otoczki przypisane do kości o największej wadze; część kości = ona i potomkowie (tułów bez rąk — od barku w dół opadają osobno).
func _prepare_drape_parts() -> void:
	if not _drape_parts.is_empty():
		return
	var owner := PackedInt32Array()
	var owner_of := _hull_owner_map()
	for sample in _hull:
		owner.append(_hull_main(sample, owner_of))
	var arms := PackedInt32Array()
	for side in ["Left", "Right"]:
		var a := _sk.find_bone(PRE + side + "Arm")
		if a >= 0:
			arms.append(a)
	for d in DRAPE:
		var b := _sk.find_bone(PRE + String(d[0]))
		if b < 0:
			continue
		var idx := PackedInt32Array()
		for i in owner.size():
			var o := owner[i]
			if o >= 0 and _under(o, b) and not (bool(d[3]) and _under_any(o, arms)):
				idx.append(i)
		if not idx.is_empty():
			_drape_parts[b] = idx

func _under(bone: int, root_bone: int) -> bool:
	var x := bone
	while x >= 0:
		if x == root_bone:
			return true
		x = _sk.get_bone_parent(x)
	return false

func _under_any(bone: int, roots: PackedInt32Array) -> bool:
	for r in roots:
		if _under(bone, r):
			return true
	return false

## Najniższy punkt części skóry kości `b` (przestrzeń węzła).
func _part_low(b: int) -> float:
	var low := INF
	for q in _part_points(b):
		low = minf(low, q.y)
	return low

## Punkty części skóry kości `b` w przestrzeni węzła (bieżąca poza).
func _part_points(b: int) -> PackedVector3Array:
	var xf := _transform_under(_sk, self)
	var poses := {}
	var out := PackedVector3Array()
	for i in _drape_parts[b]:
		var point := Vector3.ZERO
		for inf in _hull[i]:
			var bone: int = inf[0]
			if not poses.has(bone):
				poses[bone] = _gp(bone)
			point += (poses[bone] as Transform3D) * (inf[1] as Vector3) * float(inf[2])
		out.append(xf * point)
	return out

## Obrót kości `b` wokół osi przez jej staw (przestrzeń węzła) tak, żeby najniższy punkt jej części leżał na gruncie: opuszcza wiszącą,
## podnosi wbitą w grunt; najwyżej `lim`. Wysokość punktu przy obrocie o θ: A + B·cos θ + C·sin θ (Rodrigues), bez przeliczania szkieletu.
func _drop(b: int, lim: float, hinge: bool, part := -1, axis := Vector3.ZERO, floor_y := FLOOR_GAP) -> void:
	var pts := _part_points(part if part >= 0 else b)
	if pts.is_empty():
		return
	var piv := _node_pt(b)
	var low := INF
	var c := Vector3.ZERO
	for q in pts:
		low = minf(low, q.y)
		c += q
	c /= float(pts.size())
	var raise := low < floor_y - DRAPE_TOL
	if absf(low - floor_y) <= DRAPE_TOL:
		return
	var k := axis if axis != Vector3.ZERO else _drop_axis(b, piv, c, hinge)
	if k == Vector3.ZERO:
		return
	var coef := PackedVector3Array()                 # (A, B, C) na punkt
	for q in pts:
		coef.append(_rot_coef(q, piv, k))
	var cc := _rot_coef(c, piv, k)
	var dir := 1.0
	var span := lim
	if raise:
		# wbita w grunt: w stronę, w którą najniższy punkt rośnie
		dir = 1.0 if _low_at(coef, 0.05) >= _low_at(coef, -0.05) else -1.0
	else:
		# wisząca: jak pod ciężarem — w stronę, w którą opada środek części; gdy nie sięga gruntu (np. maska/hełm przesuwa środek),
		# sprawdź oba kierunki w granicach stawu i zatrzymaj w prawdziwym najniższym punkcie
		var th := atan2(-cc.z, -cc.y)
		dir = signf(th) if absf(th) >= 0.002 else (1.0 if _low_at(coef, 0.05) <= _low_at(coef, -0.05) else -1.0)
		span = minf(absf(th), lim) if absf(th) >= 0.002 else lim
		if not hinge:
			var best_a := 0.0
			var best_y := low
			for sd in [dir, -dir]:
				var tt := 0.0
				var prev_t := 0.0
				var hit := false
				while tt < lim:
					tt = minf(tt + deg_to_rad(DRAPE_STEP), lim)
					var yy := _low_at(coef, sd * tt)
					if yy <= floor_y:
						var lo_t := prev_t
						var hi_t := tt
						for _i in 8:
							var mid_t := (lo_t + hi_t) * 0.5
							if _low_at(coef, sd * mid_t) <= floor_y:
								hi_t = mid_t
							else:
								lo_t = mid_t
						best_a = sd * lo_t
						best_y = floor_y
						hit = true
						break
					if yy < best_y:
						best_y = yy
						best_a = sd * tt
					prev_t = tt
				if hit:
					break
			if absf(best_a) > 0.0001:
				_rot_world(b, _to_sk(k), best_a)
			return
		if hinge and dir < 0.0:
			span = minf(span, deg_to_rad(UNBEND_MAX))         # oś zawiasu: + zgina, − prostuje
	var best := 0.0
	var prev := 0.0
	var min_y := low
	var min_t := 0.0
	var t := 0.0
	while t < span:
		t = minf(t + deg_to_rad(DRAPE_STEP), span)
		if hinge and not _bend_ok(b, k, dir * t):
			break
		var y := _low_at(coef, dir * t)
		if (not raise and y < min_y) or (raise and y > min_y):
			min_y = y
			min_t = t
		if (y <= floor_y and not raise) or (y >= floor_y and raise):
			var lo := prev
			var hi := t
			for _i in 8:
				var mid := (lo + hi) * 0.5
				if (_low_at(coef, dir * mid) <= floor_y) != raise:
					hi = mid
				else:
					lo = mid
			best = lo if not raise else hi
			prev = -1.0
			break
		prev = t
	if prev >= 0.0:
		best = min_t                                  # bez styku: zatrzymaj w prawdziwym najniższym punkcie (nie mijaj minimum w górę)
	if best > 0.0001:
		_rot_world(b, _to_sk(k), dir * best)

## Wysokość punktu `q` obróconego o θ wokół osi `k` przez `piv`: A + B·cos θ + C·sin θ → Vector3(A, B, C).
static func _rot_coef(q: Vector3, piv: Vector3, k: Vector3) -> Vector3:
	var v := q - piv
	var par := k * v.dot(k)
	var perp := v - par
	return Vector3(piv.y + par.y, perp.y, k.cross(perp).y)

func _low_at(coef: PackedVector3Array, th: float) -> float:
	var cs := cos(th)
	var sn := sin(th)
	var low := INF
	for e in coef:
		low = minf(low, e.x + e.y * cs + e.z * sn)
	return low

## Oś opadania (przestrzeń węzła). Staw kulisty: pozioma, prostopadła do kierunku od stawu do środka części — część pada „przed siebie”;
## część pionowa pada na zewnątrz ciała. Zawias (łokieć, kolano): oś zgięcia z bieżącej pozy (rodzic × kość); prosta kończyna — oś
## prostopadła do niej i do pionu.
func _drop_axis(b: int, piv: Vector3, c: Vector3, hinge: bool) -> Vector3:
	var d := c - piv
	if hinge:
		var par := _sk.get_bone_parent(b)
		var up_dir := (piv - _node_pt(par)).normalized()
		var lo_dir := d.normalized()
		var ax := up_dir.cross(lo_dir)
		if ax.length() < 0.05:
			ax = lo_dir.cross(Vector3.UP)
		return ax.normalized() if ax.length() > 0.001 else Vector3.ZERO
	var h := Vector3(d.x, 0.0, d.z)
	if h.length() < 0.15 * d.length():
		var out := piv - _node_pt(_b["Hips"])
		h = Vector3(out.x, 0.0, out.z)
		if h.length() < 0.001:
			h = Vector3(0.0, 0.0, 1.0)                # ku kamerze
	return Vector3.UP.cross(h.normalized()).normalized()

## Czy obrót zawiasu `b` o `th` wokół `k` zostawia zgięcie w granicach (0 = prosto … BEND_MAX), bez przeprostu w drugą stronę.
func _bend_ok(b: int, k: Vector3, th: float) -> bool:
	var par := _sk.get_bone_parent(b)
	var piv := _node_pt(b)
	var up_dir := (piv - _node_pt(par)).normalized()
	var ch := _first_child(b)
	if ch < 0:
		return true
	var lo_dir := (_node_pt(ch) - piv).normalized().rotated(k, th)
	var flex := up_dir.cross(lo_dir).dot(k)            # > 0: zgięcie w stronę osi zawiasu z bieżącej pozy
	var bend := rad_to_deg(up_dir.angle_to(lo_dir))
	var key := "ForeArm" if String(_sk.get_bone_name(b)).ends_with("ForeArm") else "Leg"
	return flex >= -0.02 and bend <= float(BEND_MAX[key])

## Następna kość łańcucha (przedramię po ramieniu, dłoń po przedramieniu). Liście dodane do szkieletu — kości skrętu rąk i sprężyn ekwipunku
## (ANIM_QUALITY_PLAN.md A5) — nie są dalszym ogniwem: z kością skrętu w roli „dłoni” zawias łokcia liczyłby się od połowy przedramienia.
func _first_child(b: int) -> int:
	for c in _sk.get_bone_children(b):
		var n := String(_sk.get_bone_name(c))
		if not n.ends_with("Twist") and not n.begins_with("gear_"):
			return c
	return -1

## Ciało opiera się najniższym punktem skóry na gruncie (y = 0 węzła). Liczone w przestrzeni węzła — działa też przed wejściem do drzewa.
func _settle() -> void:
	_tilt.position = Vector3.ZERO
	var low := skin_lowest()
	if is_finite(low):
		_tilt.position.y = FLOOR_GAP - low

## Najniższy punkt otoczki skóry w bieżącej pozie, y w przestrzeni węzła (bez jego obrotu); INF bez otoczki.
func skin_lowest() -> float:
	var bb := skin_bounds()
	return INF if _hull.is_empty() else bb.position.y

## Obrys otoczki skóry w bieżącej pozie w przestrzeni węzła (bez jego obrotu); pusty AABB bez otoczki. Testy: wysokość i długość leżącego ciała.
func skin_bounds() -> AABB:
	if _hull.is_empty():
		_prepare_hull()
	var xf := _transform_under(_sk, self)
	var poses := {}
	var bb := AABB()
	var first := true
	for sample in _hull:
		var point := Vector3.ZERO
		for influence in sample:
			var bone: int = influence[0]
			if not poses.has(bone): poses[bone] = _gp(bone)
			point += (poses[bone] as Transform3D) * (influence[1] as Vector3) * float(influence[2])
		var p := xf * point
		if first:
			bb = AABB(p, Vector3.ZERO)
			first = false
		else:
			bb = bb.expand(p)
	return bb
