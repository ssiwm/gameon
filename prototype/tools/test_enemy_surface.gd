extends SceneTree
## Regresja prawdziwej geometrii: szczeliny UV, skinning szwów i dolne nogi; wagi podbrzusza i dłoni Łupacza (`_lupacz_skin`).
## Godot --headless --path prototype -s tools/test_enemy_surface.gd [-- --report=PLIK]
const Enemy := preload("res://scripts/enemy3d.gd")
## Otwarte krawędzie: Wołek ma odtworzoną zamkniętą bryłę (`enemy_hero_mesh.py`). Rzeźnik v2 (Meshy, ANIM_QUALITY_PLAN.md A6c) to siatka
## z otwartymi brzegami ubrań (fartuch, nogawki, opaski) i osobnym tasakiem — budżetu i zamkniętej bryły nie ma; szwy przy skinningu
## (`_skin_gap`), wagi i dolne nogi sprawdzane jak u Wołka.
const BUDGET := {"wolek": 0, "rzeznik": -1}
const TRIANGLES := {"wolek": [35000, 40000], "rzeznik": [30000, 40000]}
## Szwy `Body` Łupacza (`_lupacz_seams`): do etapu E3 ENEMY_POLISH_PLAN.md tylko raport, od E3 (1.7.857) asercja ≤ 1 mm (także model v3, 1.7.861).
const LUPACZ_SEAMS_ENFORCE := true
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
	var poses := {}
	# lambda w GDScript przechwytuje zmienne lokalne przez wartość — wyniki zbiera słownik
	var stats := {"worst": 0.0, "pose": "", "broken": 0}
	_pose_stages(e, func(name: String) -> void:
		var gap := _skin_gap(mi, seams)
		poses[name] = gap
		if not is_finite(gap) or gap >= float(stats.worst):
			stats.worst = gap
			stats.pose = name
		stats.broken = maxi(int(stats.broken), broken_seams))
	var worst: float = stats.worst
	var worst_pose: String = stats.pose
	var broken: int = stats.broken
	if not is_finite(worst) or worst > 0.001:
		if LUPACZ_SEAMS_ENFORCE: check("lupacz Body seam gap <= 1 mm (worst %.1f mm at %s)" % [worst * 1000.0, worst_pose], false)
		else: print("TODO enemy surface [lupacz]: Body seam gap %.1f mm at %s, %d seam groups > 1 mm (E3: <= 1 mm)" % [worst * 1000.0, worst_pose, broken])
	report["lupacz_seams"] = {"seam_groups": seams.size(), "worst_mm": worst * 1000.0, "worst_pose": worst_pose, "groups_over_1mm": broken,
		"enforced": LUPACZ_SEAMS_ENFORCE, "poses": poses}
	e.free()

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

func _run() -> void:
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
