extends SceneTree
## Regresja prawdziwej geometrii: szczeliny UV, skinning szwów i dolne nogi; wagi podbrzusza i dłoni Łupacza (`_lupacz_skin`).
## AO (ENEMY_POLISH_PLAN.md E6, `_ao_maps`): wypieczone AO w kanale R map ORM (`tools/bake_enemy_ao.py`), skóra Żyły (`_vein_skin`: mokre mięso, suchy pancerz, oczy),
## Wołek w JPEG z mapą normalnych w bezstratnym WebP (≤ 6,5 MB) i materiały z `ao_strength` / `AO_LIGHT_AFFECT`.
## Stare siatki Tripo (E8, `_tripo_seams`): Skoczek, Żyła i Pijawka scalone (`prep_enemy3d.py --clean`) — otwarte krawędzie ≤ 10% stanu
## z E0, bez oderwanych fragmentów, bliźniaki szwów UV z tą samą normalną.
## Mostki między kończynami (raport Skoczek-AAA V1, `_limb_bridges`): trójkąt, którego wierzchołki należą do dwóch różnych kończyn (ręka kontra
## noga albo lewa kontra prawa), w ruchu rozciąga się w długie płaskie ostrze. Skoczek i Trzosek bez mostków, reszta wrogów z rigiem w raporcie.
## Skóra Stalkera (STALKER_PLAN.md ST5.1–ST5.2, `_stalker_skin`, tekstury z `tools/enemy_skin.py`): mokra skóra gładka, włosy i przepaska suche
## i ciemne, woda w materiale gry, a kanał B ORM nie jest metalem.
## Godot --headless --path prototype -s tools/test_enemy_surface.gd [-- --report=PLIK]
const Enemy := preload("res://scripts/enemy3d.gd")
const VeinSkin := preload("res://scripts/vein_skin.gd")
## Otwarte krawędzie: Wołek ma odtworzoną zamkniętą bryłę (`enemy_hero_mesh.py`). Rzeźnik v2 (Meshy, ANIM_QUALITY_PLAN.md A6c) to siatka
## z otwartymi brzegami ubrań (fartuch, nogawki, opaski) i osobnym tasakiem — budżetu i zamkniętej bryły nie ma; szwy przy skinningu
## (`_skin_gap`), wagi i dolne nogi sprawdzane jak u Wołka.
const BUDGET := {"wolek": 0, "rzeznik": -1}
const TRIANGLES := {"wolek": [35000, 40000], "rzeznik": [30000, 40000]}
## Szwy `Body` Łupacza (`_lupacz_seams`): do etapu E3 ENEMY_POLISH_PLAN.md tylko raport, od E3 (1.7.857) asercja ≤ 1 mm (także model v3, 1.7.864).
const LUPACZ_SEAMS_ENFORCE := true
## Rodzaje z realnym AO w ORM (E6): Wołek ze źródła (`enemy_hero_mesh.py`), Łupacz ze źródła od modelu v3 (Meshy, `prep_lupacz_v3.py`,
## 1.7.864), reszta z `bake_enemy_ao.py`. Mimik to model gracza.
const AO_KINDS := ["wolek", "rzeznik", "kaplan", "slepiec", "podsluchacz", "stalker", "zerca", "skoczek", "trzosek", "cma", "nest", "vein", "leech", "lupacz"]
const AO_FLAT := 0.97          ## średnie R mapy ORM powyżej — płaskie AO (przed E6: 0,997–1,0)
const AO_DEEP := 0.85          ## 5. percentyl R poniżej — są wnęki
## Skóra Żyły (raport Zyla-AAA, Etap 4, `_vein_skin`): mokre mięso (B > 0,3) i suchy pancerz (B < 0,15) — mediana chropowatości i udział w obrazie.
## Do 1.7.968 cały model miał jedną chropowatość 0,24–0,45, a średnia nowej skóry też mieści się w tym zakresie, więc średnia niczego by nie pilnowała.
const VEIN_FLESH := [0.24, 0.34, 0.65, 0.88]
const VEIN_CHITIN := [0.55, 0.72, 0.10, 0.30]
const STALKER_ROUGH := [0.25, 0.40]        ## mediana chropowatości tekseli pod wodą (B > 0,3); do 1.7.904 cała skóra miała 0,49–0,66
const STALKER_WET := [0.35, 0.70]          ## ich udział w obrazie
const STALKER_DAMP := 0.10                 ## udział wierzchołków pasm i przepaski z maską wody: brzegi wysp, linia rozcięcia i wyspy, które Meshy nałożył na siebie (5,8%)
const STALKER_DARK := 0.05                 ## 95. percentyl luminancji włosów i przepaski; do 1.7.904 było 0,115 i 0,187 (kremowa szmata w mroku)
const WOLEK_MAX_BYTES := 6815744   ## 6,5 MB
## E8: otwarte krawędzie przed scaleniem (ENEMY_POLISH_PLAN.md §2, 1.7.854); odbiór −90%. Fragment — spójna składowa (po scaleniu pozycji)
## z prostopadłościanem otaczającym poniżej 0,1% objętości całej siatki, jak `drop_fragments` w `enemy_mesh_repair.py`.
const TRIPO_OPEN_E0 := {"skoczek": 5368, "vein": 10815, "leech": 5806}
const TRIPO_OPEN_CUT := 0.10
const FRAGMENT_VOLUME := 0.001
const TAIL_PLATES := 12         ## Żyła: tyle osobnych części ma pancerz ogona (płyty nachodzą na siebie, `rig_vein.py: _build_tail`)
const TAIL_PLATE_GAP := 0.10    ## najdalej tyle (układ modelu) od środka płyty do mięsa ogona: płyta siedzi na ogonie, nie wisi obok
const TWIN_NORMAL_DEG := 10.0   ## bliźniaki szwu UV (te same pozycje) — większy rozjazd normalnych to widoczna krawędź cieniowania
## V1 raportu Skoczek-AAA: do 1.7.917 Skoczek miał 38 mostków (przednie golenie z wagami dłoni poniżej kolana, `prep_enemy3d.py --cut-limbs`).
const LIMB_CLEAN := ["skoczek", "trzosek"]
const LIMB_REPORT := ["wolek", "kaplan", "rzeznik", "zerca", "slepiec", "podsluchacz", "stalker"]
const LIMB_SHARE := 0.25        ## kończyna wierzchołka: największa suma wag kości jednej kończyny, jeśli ma co najmniej tyle (inaczej tułów)
var failures := 0
var report: Dictionary = {}
var broken_seams := 0

func _initialize() -> void:
	_run.call_deferred()

func check(label: String, condition: bool) -> void:
	if condition: return
	failures += 1
	print("FAIL enemy surface: " + label)

func _topology(mi: MeshInstance3D, kind: String) -> Array:
	var seams: Array = []
	var triangles := 0
	var boundary := 0
	var nonmanifold_body := 0
	var body_boundary := 0
	var lower_hand := 0.0
	var sk: Skeleton3D = mi.get_node(mi.skeleton)
	var bounds := mi.mesh.get_aabb()
	var leg_lateral := 0.0
	for bind in mi.skin.get_bind_count():
		if String(mi.skin.get_bind_name(bind)).ends_with("Foot"):
			leg_lateral = maxf(leg_lateral, absf(mi.skin.get_bind_pose(bind).affine_inverse().origin.z))
	var leg_samples := 0
	for surface in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var influences := bones.size() / vertices.size()
		var positions: Dictionary = {}
		var weld: Array[int] = []
		var groups: Dictionary = {}
		for i in vertices.size():
			var key := Vector3i((vertices[i] * 100000.0).round())
			if not positions.has(key): positions[key] = positions.size()
			weld.append(positions[key])
			if not groups.has(key): groups[key] = []
			groups[key].append(i)
			var sum := 0.0
			var hand := 0.0
			for influence in influences:
				var at := i * influences + influence
				var bind := bones[at]
				check(kind + " bind index", bind >= 0 and bind < mi.skin.get_bind_count())
				sum += weights[at]
				var name := String(mi.skin.get_bind_name(bind))
				if name == "": name = String(sk.get_bone_name(mi.skin.get_bind_bone(bind)))
				if name.ends_with("Hand"): hand += weights[at]
			check(kind + " normalized weights", absf(sum - 1.0) < 0.001)
			# Palce Rzeźnika sięgają kolan. Próbkuj korytarz nóg wyznaczony
			# kostkami; sam próg wysokości błędnie obejmowałby dłonie.
			if kind == "rzeznik" and surface == 0 and vertices[i].y < bounds.position.y + bounds.size.y * 0.20 and absf(vertices[i].z) < leg_lateral + bounds.size.y * 0.05:
				lower_hand = maxf(lower_hand, hand)
				leg_samples += 1
		for group in groups.values():
			if group.size() > 1: seams.append([arrays, group])
		var edges: Dictionary = {}
		triangles += indices.size() / 3
		for triangle in indices.size() / 3:
			for corner in 3:
				var a := weld[indices[triangle * 3 + corner]]
				var b := weld[indices[triangle * 3 + (corner + 1) % 3]]
				if a == b: continue
				var key := Vector2i(mini(a, b), maxi(a, b))
				edges[key] = int(edges.get(key, 0)) + 1
		for count in edges.values():
			if count == 1:
				boundary += 1
				if surface == 0: body_boundary += 1
			if count > 2 and surface == 0: nonmanifold_body += 1
	if int(BUDGET[kind]) >= 0:
		check(kind + " boundary budget", boundary <= int(BUDGET[kind]))
		check(kind + " closed body", body_boundary == 0 and nonmanifold_body == 0)
	check(kind + " geometry present", triangles >= int(TRIANGLES[kind][0]))
	check(kind + " triangle budget", triangles <= int(TRIANGLES[kind][1]))
	check(kind + " lower legs do not follow hands", lower_hand < 0.05)
	if kind == "rzeznik": check(kind + " actual leg samples", leg_samples > 100)
	check(kind + " actual UV seams present", seams.size() > 100)
	check(kind + " body/equipment surfaces", mi.mesh.get_surface_count() == (1 if kind == "wolek" else 2))
	for surface in mi.mesh.get_surface_count():
		var source := mi.mesh.surface_get_material(surface) as StandardMaterial3D
		var material := mi.get_surface_override_material(surface) as ShaderMaterial
		check(kind + " source culling preserved", source != null and material != null and (("cull_disabled" in material.shader.code) == (source.cull_mode == BaseMaterial3D.CULL_DISABLED)))
		if surface == 0:
			check(kind + " rebaked PBR", source.albedo_texture != null and source.normal_texture != null and source.roughness_texture != null)
			check(kind + " 2k albedo", source.albedo_texture.get_width() == 2048)
	report[kind] = {"triangles": triangles, "boundary_edges": boundary, "body_boundary_edges": body_boundary, "nonmanifold_body_edges": nonmanifold_body, "seam_groups": seams.size(), "lower_leg_hand_weight_max": lower_hand, "poses": {}}
	return seams

## Największy rozjazd bliźniaczych wierzchołków szwu po skinningu (m); `broken_seams` — liczba grup szwu z rozjazdem > 1 mm.
func _skin_gap(mi: MeshInstance3D, seams: Array) -> float:
	var sk: Skeleton3D = mi.get_node(mi.skeleton)
	var transforms: Array[Transform3D] = []
	for bind in mi.skin.get_bind_count():
		var bone := mi.skin.get_bind_bone(bind)
		if mi.skin.get_bind_name(bind) != &"": bone = sk.find_bone(mi.skin.get_bind_name(bind))
		transforms.append(sk.global_transform * sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(bind))
	var maximum := 0.0
	broken_seams = 0
	for seam in seams:
		var group := 0.0
		var arrays: Array = seam[0]
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / vertices.size()
		var reference := Vector3.ZERO
		for n in seam[1].size():
			var index: int = seam[1][n]
			var position := Vector3.ZERO
			for influence in per:
				var at := index * per + influence
				position += (transforms[bones[at]] * vertices[index]) * weights[at]
			if n == 0: reference = position
			else: group = maxf(group, reference.distance_to(position))
		maximum = maxf(maximum, group)
		if group > 0.001: broken_seams += 1
	return maximum

## Szwy UV `Body` Łupacza (ENEMY_POLISH_PLAN.md E3): import glTF w `rig_lupacz.py` zostawia zdublowane wierzchołki szwów, a `shell_dist`
## rozchodził się po krawędziach siatki, więc bliźniaki dostawały różne wagi łap i rozjeżdżały się w ruchu (do ~118 mm w kontakcie).
## Od E3 (1.7.857) bliźniaki łączą krawędzie zerowej długości i mają uśrednione wagi; `LUPACZ_SEAMS_ENFORCE` robi z pomiaru asercję ≤ 1 mm.
func _lupacz_seams() -> void:
	var e := Enemy.new()
	root.add_child(e)
	check("lupacz seams setup", e.setup("lupacz"))
	var mi: MeshInstance3D = e.get("_mesh")
	var seams: Array = []
	for surface in mi.mesh.get_surface_count():
		var source := mi.mesh.surface_get_material(surface)
		if source == null or String(source.resource_name) != "Body": continue
		var arrays := mi.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var groups: Dictionary = {}
		for i in vertices.size():
			var key := Vector3i((vertices[i] * 100000.0).round())
			if not groups.has(key): groups[key] = []
			groups[key].append(i)
		for group in groups.values():
			if group.size() > 1: seams.append([arrays, group])
	check("lupacz Body UV seams present", seams.size() > 100)
	# granice materiałów (ciało i płyty): bliźniacze wierzchołki mają te same wagi, więc szew nie otworzy się w żadnej pozie
	var owners: Dictionary = {}
	var cross := {"n": 0, "worst": 0.0}
	for surface in mi.mesh.get_surface_count():
		var part: Array = mi.mesh.surface_get_arrays(surface)
		var spots: PackedVector3Array = part[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = part[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = part[Mesh.ARRAY_WEIGHTS]
		@warning_ignore("integer_division")
		var per: int = weights.size() / spots.size()
		for i in spots.size():
			var pull: Dictionary = {}
			for j in range(i * per, (i + 1) * per):
				if weights[j] > 0.0: pull[bones[j]] = float(pull.get(bones[j], 0.0)) + weights[j]
			var key := Vector3i((spots[i] * 100000.0).round())
			if owners.has(key) and int(owners[key][0]) != surface:
				cross.n = int(cross.n) + 1
				var other: Dictionary = owners[key][1]
				for b: int in pull.keys() + other.keys():
					cross.worst = maxf(float(cross.worst), absf(float(pull.get(b, 0.0)) - float(other.get(b, 0.0))))
			else:
				owners[key] = [surface, pull]
	check("lupacz weights equal across materials (%d twins, worst %.4f)" % [int(cross.n), float(cross.worst)], int(cross.n) > 300 and float(cross.worst) < 0.001)
	# ten sam pomiar na siedmiu kształtach z odpadłymi płytami (raport Lupacz-AAA etap 2b): kolejna poza — kolejna maska
	var broken_sets: Array = []
	for m in range(1, 8):
		var shape: int = mi.find_blend_shape_by_name("break%d" % m)
		check("lupacz break%d present" % m, shape >= 0)
		var twins: Dictionary = {}
		for surface in mi.mesh.get_surface_count():
			var bare: Array = mi.mesh.surface_get_arrays(surface).duplicate()
			var rest: PackedVector3Array = bare[Mesh.ARRAY_VERTEX]
			bare[Mesh.ARRAY_VERTEX] = (mi.mesh as ArrayMesh).surface_get_blend_shape_arrays(surface)[shape][Mesh.ARRAY_VERTEX]
			var same: Dictionary = {}
			for i in rest.size():
				var key := Vector3i((rest[i] * 100000.0).round())
				if not same.has(key): same[key] = []
				same[key].append(i)
			for group in same.values():
				if group.size() > 1: twins[[surface, group[0]]] = [bare, group]
		broken_sets.append(twins.values())
	var turn := {"n": 0, "worst": 0.0, "pose": ""}
	var poses := {}
	# lambda w GDScript przechwytuje zmienne lokalne przez wartość — wyniki zbiera słownik
	var stats := {"worst": 0.0, "pose": "", "broken": 0}
	_pose_stages(e, func(name: String) -> void:
		var gap := _skin_gap(mi, seams)
		poses[name] = gap
		var over := broken_seams
		var bare_gap := _skin_gap(mi, broken_sets[int(turn.n) % 7])
		broken_seams = over
		if bare_gap >= float(turn.worst):
			turn.worst = bare_gap
			turn.pose = "break%d %s" % [int(turn.n) % 7 + 1, name]
		turn.n = int(turn.n) + 1
		if not is_finite(gap) or gap >= float(stats.worst):
			stats.worst = gap
			stats.pose = name
		stats.broken = maxi(int(stats.broken), broken_seams))
	check("lupacz seams without plates <= 1 mm in %d poses (worst %.2f mm at %s)" % [int(turn.n), float(turn.worst) * 1000.0, turn.pose], int(turn.n) >= 14 and float(turn.worst) <= 0.001)
	var worst: float = stats.worst
	var worst_pose: String = stats.pose
	var broken: int = stats.broken
	if not is_finite(worst) or worst > 0.001:
		if LUPACZ_SEAMS_ENFORCE: check("lupacz Body seam gap <= 1 mm (worst %.1f mm at %s)" % [worst * 1000.0, worst_pose], false)
		else: print("TODO enemy surface [lupacz]: Body seam gap %.1f mm at %s, %d seam groups > 1 mm (E3: <= 1 mm)" % [worst * 1000.0, worst_pose, broken])
	report["lupacz_seams"] = {"seam_groups": seams.size(), "worst_mm": worst * 1000.0, "worst_pose": worst_pose, "groups_over_1mm": broken,
		"enforced": LUPACZ_SEAMS_ENFORCE, "poses": poses}
	e.free()

## Stare siatki Tripo (ENEMY_POLISH_PLAN.md E8): zbudowane przed `weld_seams`, więc Decimate rozcinał je na wyspach UV (5–11 tys. otwartych
## krawędzi, szczeliny w skórze Skoczka, 172 kawałki Skoczka i 82 Żyły, odłamek za tylną nogą Skoczka) i liczył normalne osobno na każdej
## wyspie. Pomiar na siatce gry: krawędzie i składowe po scaleniu pozycji (1e-5 m), objętość składowych, rozjazd normalnych bliźniaków.
func _tripo_seams() -> void:
	var out := {}
	for kind in TRIPO_OPEN_E0:
		var e := Enemy.new()
		root.add_child(e)
		check(kind + " tripo setup", e.setup(kind))
		var mi: MeshInstance3D = e.get("_mesh")
		var open := 0
		var twin_bad := 0
		var twin_max := 0.0
		var parts := []      # [min, max] składowych ze wszystkich powierzchni
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for surface in mi.mesh.get_surface_count():
			var arrays := mi.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var keys: Dictionary = {}
			var weld := PackedInt32Array()
			var first := PackedInt32Array()
			for i in vertices.size():
				var key := Vector3i((vertices[i] * 100000.0).round())
				if not keys.has(key):
					keys[key] = keys.size()
					first.append(i)
				var w: int = keys[key]
				weld.append(w)
				if first[w] != i and not normals.is_empty():
					var deg := rad_to_deg(normals[first[w]].angle_to(normals[i]))
					twin_max = maxf(twin_max, deg)
					if deg > TWIN_NORMAL_DEG: twin_bad += 1
				lo = lo.min(vertices[i])
				hi = hi.max(vertices[i])
			var parent := PackedInt32Array()
			parent.resize(keys.size())
			for i in parent.size(): parent[i] = i
			var edges: Dictionary = {}
			for t in indices.size() / 3:
				for c in 3:
					var a := weld[indices[t * 3 + c]]
					var b := weld[indices[t * 3 + (c + 1) % 3]]
					if a == b: continue
					var k := Vector2i(mini(a, b), maxi(a, b))
					edges[k] = int(edges.get(k, 0)) + 1
					var ra := _find(parent, a)
					var rb := _find(parent, b)
					if ra != rb: parent[ra] = rb
			for count in edges.values():
				if count == 1: open += 1
			var boxes: Dictionary = {}
			for i in vertices.size():
				var r := _find(parent, weld[i])
				if not boxes.has(r): boxes[r] = [vertices[i], vertices[i]]
				boxes[r][0] = (boxes[r][0] as Vector3).min(vertices[i])
				boxes[r][1] = (boxes[r][1] as Vector3).max(vertices[i])
			if kind == "vein":
				_tail_plates(mi, arrays, weld, parent, boxes, whole_of(vertices))
			parts.append_array(boxes.values())
		var whole := (hi - lo).max(Vector3.ONE * 1e-9)
		var fragments := 0
		for box in parts:
			var size := ((box[1] as Vector3) - (box[0] as Vector3)).max(Vector3.ONE * 1e-9)
			if size.x * size.y * size.z < whole.x * whole.y * whole.z * FRAGMENT_VOLUME: fragments += 1
		var limit := int(float(TRIPO_OPEN_E0[kind]) * TRIPO_OPEN_CUT)
		check("%s open edges %d <= %d (-90%% of %d)" % [kind, open, limit, TRIPO_OPEN_E0[kind]], open <= limit)
		check("%s detached fragments %d == 0" % [kind, fragments], fragments == 0)
		check("%s UV seam twins share normals (%d over %.0f°, max %.1f°)" % [kind, twin_bad, TWIN_NORMAL_DEG, twin_max], twin_bad == 0)
		out[kind] = {"open_edges": open, "open_edges_e0": TRIPO_OPEN_E0[kind], "parts": parts.size(), "fragments": fragments,
			"twin_normal_max_deg": snappedf(twin_max, 0.1)}
		e.free()
	report["tripo"] = out

static func whole_of(vertices: PackedVector3Array) -> float:
	var box := AABB(vertices[0], Vector3.ZERO)
	for v in vertices: box = box.expand(v)
	return box.size.x * box.size.y * box.size.z

## Małe części Żyły, które w całości trzyma ogon, to płyty jego pancerza, a nie odłamki: usuwa je z `boxes` i sprawdza, że leżą na ogonie.
func _tail_plates(mi: MeshInstance3D, arrays: Array, weld: PackedInt32Array, parent: PackedInt32Array, boxes: Dictionary, whole: float) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / vertices.size()
	var foreign := {}                            # części, których choć jeden punkt trzyma coś innego niż ogon
	var tail := PackedVector3Array()
	var roots := PackedInt32Array()
	for i in vertices.size():
		var best := i * per
		for j in range(i * per, i * per + per):
			if weights[j] > weights[best]: best = j
		var r := _find(parent, weld[i])
		if mi.skin.get_bind_name(bones[best]).begins_with("Tail_"):
			tail.append(vertices[i])
			roots.append(r)
		else:
			foreign[r] = true
	var trunk := PackedVector3Array()           # sam pień ogona: płyta oddalona razem z sąsiednią płytą nie może uchodzić za przylegającą
	for k in tail.size():
		var r: int = roots[k]
		if foreign.has(r) or (boxes[r][1] - boxes[r][0]).length() > 0.45: trunk.append(tail[k])
	var plates := 0
	var gap := 0.0
	for r in boxes.keys():
		var size: Vector3 = boxes[r][1] - boxes[r][0]
		if foreign.has(r) or size.length() > 0.45: continue
		plates += 1
		var mid: Vector3 = (boxes[r][0] + boxes[r][1]) * 0.5
		var near := INF
		for v in trunk: near = minf(near, mid.distance_to(v))
		gap = maxf(gap, near)
		if size.x * size.y * size.z < whole * FRAGMENT_VOLUME: boxes.erase(r)
	check("vein tail armour: %d separate plates <= %d, farthest %.3f from the tail trunk (%d points)" % [plates, TAIL_PLATES, gap, trunk.size()],
		not trunk.is_empty() and plates <= TAIL_PLATES and gap <= TAIL_PLATE_GAP)

## Kończyna kości szkieletu Mixamo (także pazury `LeftClaw…` przy dłoni): "Left arm", "Right leg" albo "" (tułów, głowa, bark).
static func _limb_of(bone: String) -> String:
	var name := bone.trim_prefix("mixamorig:").trim_prefix("mixamorig_")
	for side in ["Left", "Right"]:
		if not name.begins_with(side) or name.contains("Shoulder"): continue
		for part in ["UpLeg", "Leg", "Foot", "ToeBase"]:
			if name.ends_with(part): return side + " leg"
		for part in ["Arm", "ForeArm", "Hand", "Claw"]:
			if name.ends_with(part) or name.contains(part): return side + " arm"
	return ""

## Liczba trójkątów-mostków między kończynami w siatce gry (jak `glb_bridges.py` z raportu Skoczek-AAA).
func _bridges(kind: String) -> int:
	var e := Enemy.new()
	root.add_child(e)
	check(kind + " limb setup", e.setup(kind))
	var mi: MeshInstance3D = e.get("_mesh")
	var sk: Skeleton3D = mi.get_node(mi.skeleton)
	var count := 0
	for surface in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if bones.is_empty(): continue
		var per := bones.size() / vertices.size()
		var limb := PackedStringArray()
		limb.resize(vertices.size())
		for i in vertices.size():
			var share := {}
			for influence in per:
				var at := i * per + influence
				if weights[at] <= 0.0: continue
				var name := String(mi.skin.get_bind_name(bones[at]))
				if name == "": name = String(sk.get_bone_name(mi.skin.get_bind_bone(bones[at])))
				var l := _limb_of(name)
				if l != "": share[l] = float(share.get(l, 0.0)) + weights[at]
			var best := ""
			for l in share:
				if best == "" or float(share[l]) > float(share[best]): best = l
			limb[i] = best if best != "" and float(share[best]) >= LIMB_SHARE else ""
		for t in indices.size() / 3:
			var seen := {}
			for c in 3:
				var l := limb[indices[t * 3 + c]]
				if l != "": seen[l] = true
			if seen.size() > 1: count += 1
	e.free()
	return count

func _limb_bridges() -> void:
	var out := {}
	for kind in LIMB_CLEAN:
		var n := _bridges(kind)
		check("%s limb bridges %d == 0" % [kind, n], n == 0)
		out[kind] = n
	for kind in LIMB_REPORT: out[kind] = _bridges(kind)
	report["limb_bridges"] = out

static func _find(parent: PackedInt32Array, x: int) -> int:
	while parent[x] != x:
		parent[x] = parent[parent[x]]
		x = parent[x]
	return x

## Etapy ruchu do pomiaru szwów (30/60/120 FPS): spoczynek, chód, zapowiedź, pierwsza klatka kontaktu i powrót; `measure(nazwa)`
## po każdym etapie.
func _pose_stages(e: Node3D, measure: Callable) -> void:
	for fps in [30, 60, 120]:
		for stage in ["idle", "walk", "windup", "contact", "recovery"]:
			if stage == "contact": e.trigger("attack")
			for frame in (1 if stage == "contact" else fps):
				e.motion_context({"grounded": true, "horizontal_speed": 1.0, "winding": stage == "windup", "windup_remaining": 0.5, "windup_duration": 0.5})
				e.pose(1.0 / fps, "walk" if stage == "walk" else ("windup" if stage == "windup" else "idle"), false, Color.WHITE)
			measure.call("%s/%d" % [stage, fps])

## Łupacz (rig_lupacz.py, 1.7.853): podbrzusze między łapami idzie z tułowiem, a dłoń przed nadgarstkiem z kością dłoni. Do 1.7.851
## wierzchołki brzucha przy osi miały do 100% wagi kości łap (w chodzie, ataku i kuli skóra ciągnęła się za łapami w błony), a część
## dłoni z pazurami szła z przedramieniem (grzbiet dłoni rozciągał się ×4–9 w chodzie). Siatka w metrach: x — przód, y — góra, z — bok.
const LUPACZ_LEG_BONES := ["UpperArm", "Forearm", "Forepaw", "Thigh", "Shin", "Hindpaw"]

func _lupacz_skin() -> void:
	var e := Enemy.new()
	root.add_child(e)
	check("lupacz setup", e.setup("lupacz"))
	var mi: MeshInstance3D = e.get("_mesh")
	var sk: Skeleton3D = mi.get_node(mi.skeleton)
	var belly_leg := 0.0
	var belly_n := 0
	var hand_paw := 0.0
	var hand_min := 1.0
	var hand_n := 0
	for surface in mi.mesh.get_surface_count():
		var arrays := mi.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / vertices.size()
		for i in vertices.size():
			var v := vertices[i]
			var belly := absf(v.z) < 0.10 and v.y < 0.44 and v.x > -0.22 and v.x < 0.36  # odsłonięty brzuch i pierś między łapami (v3)
			var hand := absf(v.z) > 0.22 and v.y < 0.13 and v.x > 0.52               # przednia dłoń z pazurami przed nadgarstkiem (x=0.48, y=0.16; v3)
			if not belly and not hand: continue
			var leg := 0.0
			var paw := 0.0
			for influence in per:
				var at := i * per + influence
				var name := String(mi.skin.get_bind_name(bones[at]))
				if name == "": name = String(sk.get_bone_name(mi.skin.get_bind_bone(bones[at])))
				var base := name.get_slice(".", 0)
				if base in LUPACZ_LEG_BONES: leg += weights[at]
				if base == "Forepaw": paw += weights[at]
			if belly:
				belly_leg = maxf(belly_leg, leg)
				belly_n += 1
			else:
				hand_paw += paw
				hand_min = minf(hand_min, paw)
				hand_n += 1
	check("lupacz belly samples", belly_n > 100)
	check("lupacz belly does not follow legs", belly_leg < 0.05)
	check("lupacz hand samples", hand_n > 300)
	check("lupacz hand follows the paw bone", hand_n > 0 and hand_min >= 0.6 and hand_paw / hand_n >= 0.9)
	report["lupacz"] = {"belly_samples": belly_n, "belly_leg_weight_max": belly_leg, "hand_samples": hand_n,
		"hand_paw_weight_mean": hand_paw / maxf(hand_n, 1), "hand_paw_weight_min": hand_min}
	e.free()

## Obrazy GLB prosto z pliku (bez importu): JSON, kawałek BIN i bajty obrazu z widoku bufora.
func _glb(path: String) -> Array:
	var data := FileAccess.get_file_as_bytes(path)
	if data.size() < 20 or data.decode_u32(0) != 0x46546C67:
		return []
	var json_len := data.decode_u32(12)
	var doc: Dictionary = JSON.parse_string(data.slice(20, 20 + json_len).get_string_from_utf8())
	var bin := data.slice(20 + json_len + 8)
	return [doc, bin, data.size()]

func _glb_image(glb: Array, image: int) -> Array:
	var doc: Dictionary = glb[0]
	var im: Dictionary = doc["images"][image]
	var view: Dictionary = doc["bufferViews"][int(im["bufferView"])]
	var start := int(view.get("byteOffset", 0))
	var raw: PackedByteArray = (glb[1] as PackedByteArray).slice(start, start + int(view["byteLength"]))
	var img := Image.new()
	var mime := String(im.get("mimeType", ""))
	var err := img.load_jpg_from_buffer(raw) if mime == "image/jpeg" else (img.load_webp_from_buffer(raw) if mime == "image/webp" else img.load_png_from_buffer(raw))
	return [img if err == OK else null, mime, raw]

static func _tex_image(doc: Dictionary, texture: int) -> int:
	var t: Dictionary = doc["textures"][texture]
	if t.has("source"):
		return int(t["source"])
	return int((t.get("extensions", {}) as Dictionary).get("EXT_texture_webp", {}).get("source", -1))

## Kanał (0 R, 1 G) na siatce próbek co `step` tekseli: [średnia, 5. percentyl].
static func _channel(img: Image, ch: int, step: int) -> Array:
	var values: Array[float] = []
	for y in range(0, img.get_height(), step):
		for x in range(0, img.get_width(), step):
			values.append(img.get_pixel(x, y)[ch])
	values.sort()
	var sum := 0.0
	for v in values: sum += v
	return [sum / maxf(values.size(), 1), values[int(values.size() * 0.05)]]

func _ao_maps() -> void:
	var out := {}
	for kind in AO_KINDS:
		var glb := _glb("res://art/enemy3d/%s.glb" % kind)
		check(kind + " GLB readable", not glb.is_empty())
		if glb.is_empty(): continue
		var doc: Dictionary = glb[0]
		var maps := 0
		for m in doc.get("materials", []):
			var pbr: Dictionary = (m as Dictionary).get("pbrMetallicRoughness", {})
			if not pbr.has("metallicRoughnessTexture"): continue
			var tex := int(pbr["metallicRoughnessTexture"]["index"])
			var img: Image = _glb_image(glb, _tex_image(doc, tex))[0]
			check(kind + " ORM decodes", img != null)
			if img == null: continue
			maps += 1
			var r := _channel(img, 0, maxi(1, img.get_width() / 128))
			var label := "%s/%s" % [kind, String((m as Dictionary).get("name", ""))]
			out[label] = {"r_mean": snappedf(r[0], 0.001), "r_p5": snappedf(r[1], 0.001)}
			check(label + " AO not flat (R mean %.3f <= %.2f)" % [r[0], AO_FLAT], r[0] <= AO_FLAT)
			check(label + " AO has cavities (R p5 %.3f <= %.2f)" % [r[1], AO_DEEP], r[1] <= AO_DEEP)
			check(label + " occlusionTexture = ORM", int((m as Dictionary).get("occlusionTexture", {}).get("index", -1)) == tex)
		check(kind + " has ORM map", maps > 0)
		if kind == "wolek":
			check("wolek.glb %d B <= 6.5 MB" % int(glb[2]), int(glb[2]) <= WOLEK_MAX_BYTES)
			var normals := {}
			for m in doc.get("materials", []):
				if (m as Dictionary).has("normalTexture"): normals[_tex_image(doc, int(m["normalTexture"]["index"]))] = true
			for i in (doc["images"] as Array).size():
				var got := _glb_image(glb, i)
				var raw: PackedByteArray = got[2]
				if normals.has(i):
					check("wolek normal map lossless WebP", String(got[1]) == "image/webp" and raw.slice(12, 16).get_string_from_ascii() == "VP8L")
				else:
					check("wolek %s JPEG" % String(doc["images"][i].get("name", i)), String(got[1]) == "image/jpeg")
		# Materiał gry: AO ze SPEC i AO_LIGHT_AFFECT (latarka, flara)
		var e := Enemy.new()
		root.add_child(e)
		check(kind + " setup", e.setup(kind))
		var lit := 0
		for sm in e.get("_mats"):
			if not bool((sm as ShaderMaterial).get_shader_parameter("has_orm")): continue
			lit += 1
			var spec: Dictionary = Enemy.SPEC[kind]
			check(kind + " ao_light", is_equal_approx(float(sm.get_shader_parameter("ao_light")), float(spec.get("ao_light", Enemy.AO_LIGHT))))
			check(kind + " ao_strength", is_equal_approx(float(sm.get_shader_parameter("ao_strength")), float(spec.get("ao_strength", 1.0))))
		check(kind + " material with ORM", lit > 0)
		e.free()
	report["ao"] = out

## Percentyl `q` posortowanej kopii.
static func _pct(values: PackedFloat32Array, q: float) -> float:
	var v := values.duplicate()
	v.sort()
	return v[clampi(int(v.size() * q), 0, v.size() - 1)] if not v.is_empty() else NAN

func _vein_skin() -> void:
	var glb := _glb("res://art/enemy3d/vein.glb")
	check("vein GLB readable (skin)", not glb.is_empty())
	if glb.is_empty(): return
	var doc: Dictionary = glb[0]
	var mat: Dictionary = doc["materials"][0]
	var orm: Image = _glb_image(glb, _tex_image(doc, int(mat["pbrMetallicRoughness"]["metallicRoughnessTexture"]["index"])))[0]
	check("vein ORM decodes (skin)", orm != null)
	if orm == null: return
	var flesh := PackedFloat32Array()
	var chitin := PackedFloat32Array()
	var n := 0
	for y in range(0, orm.get_height(), 8):
		for x in range(0, orm.get_width(), 8):
			var c := orm.get_pixel(x, y)
			n += 1
			if c.b > 0.3: flesh.append(c.g)
			elif c.b < 0.15: chitin.append(c.g)
	for part: Array in [["wet flesh", flesh, VEIN_FLESH], ["dry chitin", chitin, VEIN_CHITIN]]:
		var mid := _pct(part[1], 0.5)
		var share := float((part[1] as PackedFloat32Array).size()) / n
		var ok: Array = part[2]
		check("vein %s roughness median %.3f in %.2f-%.2f" % [part[0], mid, ok[0], ok[1]], mid >= ok[0] and mid <= ok[1])
		check("vein %s share %.2f in %.2f-%.2f" % [part[0], share, ok[2], ok[3]], share >= ok[2] and share <= ok[3])
	# gałki i zęby poznane po miejscu na modelu: ich barwa jest barwą pancerza, więc bez wyjątku wyszłyby suche
	var e := Enemy.new()
	root.add_child(e)
	check("vein setup (skin)", e.setup("vein"))
	var arr := (e.get("_mesh") as MeshInstance3D).mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var eyes := PackedFloat32Array()
	for v in pos.size():
		for at: Vector3 in VeinSkin.EYES:
			if pos[v].z > 0.12 and Vector2(pos[v].x - at.x, pos[v].y - at.y).length() < 0.018:
				eyes.append(orm.get_pixelv(Vector2i((uv[v] * Vector2(orm.get_size())).floor()).clamp(Vector2i.ZERO, orm.get_size() - Vector2i.ONE)).b)
	check("vein eyes wet (%d vertices, water p10 %.2f)" % [eyes.size(), _pct(eyes, 0.1)], eyes.size() > 6 and _pct(eyes, 0.1) > 0.6)
	# zęby: jasne wierzchołki w pudełku pyska (`enemy_skin.py: HIDE`); bez maski byłyby mokre jak mięso (woda ok. 0,65) albo suche jak pancerz (0,08)
	var alb: Image = _glb_image(glb, _tex_image(doc, int(mat["pbrMetallicRoughness"]["baseColorTexture"]["index"])))[0]
	var teeth := PackedFloat32Array()
	for v in pos.size():
		if absf(pos[v].x) < 0.13 and pos[v].y > 0.54 and pos[v].y < 0.75 and pos[v].z > 0.0:
			var c := alb.get_pixelv(Vector2i((uv[v] * Vector2(alb.get_size())).floor()).clamp(Vector2i.ZERO, alb.get_size() - Vector2i.ONE)).srgb_to_linear()
			if c.g / maxf(c.r, 0.001) > 0.6 and c.get_luminance() > 0.26:
				teeth.append(orm.get_pixelv(Vector2i((uv[v] * Vector2(orm.get_size())).floor()).clamp(Vector2i.ZERO, orm.get_size() - Vector2i.ONE)).b)
	check("vein teeth between flesh and shell (%d vertices, water median %.2f)" % [teeth.size(), _pct(teeth, 0.5)], teeth.size() > 20 and absf(_pct(teeth, 0.5) - 0.25) < 0.08)
	e.queue_free()

func _stalker_skin() -> void:
	var glb := _glb("res://art/enemy3d/stalker.glb")
	check("stalker GLB readable (skin)", not glb.is_empty())
	if glb.is_empty(): return
	var doc: Dictionary = glb[0]
	var pbr: Dictionary = doc["materials"][0]["pbrMetallicRoughness"]
	var orm: Image = _glb_image(glb, _tex_image(doc, int(pbr["metallicRoughnessTexture"]["index"])))[0]
	var alb: Image = _glb_image(glb, _tex_image(doc, int(pbr["baseColorTexture"]["index"])))[0]
	check("stalker textures decode", orm != null and alb != null)
	if orm == null or alb == null: return
	var rough := PackedFloat32Array()
	var n := 0
	for y in range(0, orm.get_height(), 8):
		for x in range(0, orm.get_width(), 8):
			var c := orm.get_pixel(x, y)
			n += 1
			if c.b > 0.3: rough.append(c.g)
	var mid := _pct(rough, 0.5)
	var share := float(rough.size()) / n
	check("stalker wet skin roughness median %.3f in %s" % [mid, str(STALKER_ROUGH)], mid >= STALKER_ROUGH[0] and mid <= STALKER_ROUGH[1])
	check("stalker wet share %.2f in %s" % [share, str(STALKER_WET)], share >= STALKER_WET[0] and share <= STALKER_WET[1])
	# włosy i przepaska: próbki w UV wierzchołków, które w większości wiszą na łańcuchach
	var e := Enemy.new()
	root.add_child(e)
	check("stalker setup (skin)", e.setup("stalker", true))
	var mi: MeshInstance3D = e.get("_mesh")
	var sk: Skeleton3D = e.get("_sk")
	var arr := mi.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / uv.size()
	var part: Array[String] = []                                   # część ciała na wiązanie: włosy, przepaska, reszta
	for k in mi.skin.get_bind_count():
		var bn := String(mi.skin.get_bind_name(k)) if mi.skin.get_bind_name(k) != &"" else sk.get_bone_name(mi.skin.get_bind_bone(k))
		part.append("hair" if bn.begins_with("hair_") or bn.begins_with("lock_") else ("cloth" if bn.begins_with("cloth_") else "body"))
	var lum := {"hair": PackedFloat32Array(), "cloth": PackedFloat32Array()}
	var dry := {"hair": PackedFloat32Array(), "cloth": PackedFloat32Array()}
	var under := {"hair": 0, "cloth": 0}
	for v in uv.size():
		var w := {"hair": 0.0, "cloth": 0.0, "body": 0.0}
		for k in per: w[part[bones[v * per + k]]] += weights[v * per + k]
		for key: String in lum:
			if w[key] < 0.8: continue
			var at := Vector2i((uv[v] * Vector2(alb.get_size())).floor()).clamp(Vector2i.ZERO, alb.get_size() - Vector2i.ONE)
			lum[key].append(alb.get_pixelv(at).srgb_to_linear().get_luminance())
			var c := orm.get_pixelv(at * orm.get_size() / alb.get_size())
			dry[key].append(c.g)
			under[key] += int(c.b > 0.3)
	var rep := {"rough_median": snappedf(mid, 0.001), "wet_share": snappedf(share, 0.001)}
	for key: String in lum:
		var top := _pct(lum[key], 0.95)
		var g := _pct(dry[key], 0.5)
		rep[key] = {"samples": lum[key].size(), "lum_p95": snappedf(top, 0.0001), "rough_median": snappedf(g, 0.001), "wet": under[key]}
		check("stalker %s samples" % key, lum[key].size() > 500)
		check("stalker %s dark (p95 %.3f <= %.2f)" % [key, top, STALKER_DARK], top <= STALKER_DARK)
		check("stalker %s stays dry (%d of %d under water)" % [key, under[key], lum[key].size()], under[key] <= lum[key].size() * STALKER_DAMP)
	check("stalker cloth rougher than hair, hair rougher than skin", rep["cloth"]["rough_median"] > rep["hair"]["rough_median"] + 0.2 and rep["hair"]["rough_median"] > mid + 0.03)
	var spec: Array = Enemy.SPEC["stalker"]["wet"]
	for sm in e.get("_mats"):
		var m := sm as ShaderMaterial
		check("stalker water layer in the game material", is_equal_approx(float(m.get_shader_parameter("wet")), float(spec[0])) and is_equal_approx(float(m.get_shader_parameter("wet_rough")), float(spec[1])))
		check("stalker ORM.B is the wet mask, not metal", is_zero_approx(float(m.get_shader_parameter("metallic_factor"))))
		check("stalker shader has the water hooks filled", m.shader.code.contains("v_wet") and not m.shader.code.contains("//WET"))
	e.free()
	report["stalker_skin"] = rep

func _run() -> void:
	_ao_maps()
	_stalker_skin()
	_vein_skin()
	_tripo_seams()
	_limb_bridges()
	for kind in BUDGET:
		var e := Enemy.new()
		root.add_child(e)
		check(kind + " setup", e.setup(kind))
		var mi: MeshInstance3D = e.get("_mesh")
		var seams := _topology(mi, kind)
		_pose_stages(e, func(name: String) -> void:
			var gap := _skin_gap(mi, seams)
			report[kind].poses[name] = gap
			check(kind + " " + name + " seam gap <= 1 mm", is_finite(gap) and gap <= 0.001))
		e.free()
	_lupacz_skin()
	_lupacz_seams()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--report="):
			var file := FileAccess.open(arg.substr(9), FileAccess.WRITE)
			check("report writable", file != null)
			if file != null: file.store_string(JSON.stringify(report, "\t"))
	print(("PASS" if failures == 0 else "FAIL") + " enemy surface: " + JSON.stringify(report))
	quit(0 if failures == 0 else 1)
