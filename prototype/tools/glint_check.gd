extends RefCounted
## Połysk oczu Mimika kontra to, co widać na głowie (test_mimic3d.gd, test_mimic_decoy.gd, test_corpses.gd). Do 1.7.1105 testy mierzyły odległość
## od gałek `low-poly`, a te od twarzy Meshy (1.7.939) siedzą schowane w głowie, więc przepuszczały połysk na skroni.
## Trójkąty liczone jak sztywne z kością głowy — przy oczach to wystarcza.

const Enemy3D := preload("res://scripts/enemy3d.gd")
const NEAR := 0.25              ## m: tyle siatki wokół oka bierze pod uwagę
const LONG := 0.4               ## m: długość promienia
const CORE := 0.46              ## promień jasnego środka plamki, część GLINT_HALF (GLINT_SHADER)

## Najgorsze z oczu [m]: jak głęboko połysk siedzi pod widoczną twarzą (promień w kierunku patrzenia) albo jak wysoko nad nią wisi (promień wstecz).
static func gap(model: Node3D, sk: Skeleton3D, head: int, eyes: Array) -> float:
	var worst := 0.0
	for eye: Node3D in eyes:
		var at := eye.global_position
		var dir := eye.global_basis.z.normalized()
		var face := _tris(model, sk, head, eyes, at, true)
		var over := _cast(face, at, dir)
		var under := _cast(face, at, -dir)
		worst = maxf(worst, over[-1] if not over.is_empty() else minf(_glass(model, sk, head, at), under[0] if not under.is_empty() else INF))
	return worst

## Ile połysku dociera do kamery w kierunku `to_cam` (0..1, lepsze z oczu): oko nie jest odwrócone, a między plamką przysuniętą o `bias` i kamerą nic nie ma.
static func seen(model: Node3D, sk: Skeleton3D, head: int, eyes: Array, to_cam: Vector3) -> float:
	var best := 0.0
	var dir := to_cam.normalized()
	for eye: MeshInstance3D in eyes:
		var bias := float((eye.material_override as ShaderMaterial).get_shader_parameter("bias"))
		if _cast(_tris(model, sk, head, eyes, eye.global_position, false), eye.global_position + dir * bias, dir).is_empty():
			best = maxf(best, Enemy3D.glint_face(eye, to_cam))
	return best

## Jaka część brzegu jasnego środka wystaje w kadrze poza głowę (0..1, gorsze z oczu widocznych z kamery).
static func spill(model: Node3D, sk: Skeleton3D, head: int, eyes: Array, to_cam: Vector3) -> float:
	var worst := 0.0
	var dir := to_cam.normalized()
	var right := Vector3.UP.cross(dir).normalized()
	for eye: MeshInstance3D in eyes:
		if not eye.visible or Enemy3D.glint_face(eye, to_cam) * (eye.material_override.get("shader_parameter/col") as Color).a < 0.05:
			continue
		var tris := _tris(model, sk, head, eyes, eye.global_position, false)
		var out := 0
		for i in 12:
			var a := TAU * i / 12.0
			var p := eye.global_position + (right * cos(a) + dir.cross(right) * sin(a)) * CORE * Enemy3D.GLINT_HALF * eye.global_basis.get_scale().x
			if _cast(tris, p + dir * LONG * 0.5, -dir).is_empty():
				out += 1
		worst = maxf(worst, out / 12.0)
	return worst

## Trójkąty (po trzy wierzchołki, świat) widocznych siatek głowy przy punkcie `at`. Szkła maski, rzęsy i brwi nie zasłaniają.
static func _tris(model: Node3D, sk: Skeleton3D, head: int, skip: Array, at: Vector3, skin_only: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var pose := _pose(sk, head)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var n := String(mi.name)
		if mi.mesh == null or not mi.visible or mi in skip or n in ["low-poly", "visor_glass"] or n.begins_with("eyelash") or n.begins_with("eyebrow") \
				or skin_only and n.contains("helmet"):
			continue
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = (pose * mi.transform) * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for i in range(0, idx.size(), 3):
				if v[idx[i]].distance_squared_to(at) < NEAR * NEAR:
					out.append_array([v[idx[i]], v[idx[i + 1]], v[idx[i + 2]]])
	return out

## Odległości trafień promienia, rosnąco.
static func _cast(tris: PackedVector3Array, from: Vector3, dir: Vector3) -> Array:
	var out := []
	for i in range(0, tris.size(), 3):
		var hit = Geometry3D.segment_intersects_triangle(from, from + dir * LONG, tris[i], tris[i + 1], tris[i + 2])
		if hit != null:
			out.append((hit as Vector3).distance_to(from))
	out.sort()
	return out

## Odległość od szkła maski (hazmat); bez maski INF.
static func _glass(model: Node3D, sk: Skeleton3D, head: int, at: Vector3) -> float:
	var mi := model.find_child("visor_glass", true, false) as MeshInstance3D
	var best := INF
	if mi != null and mi.mesh != null:
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = (_pose(sk, head) * mi.transform) * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for i in range(0, idx.size(), 3):
				for pair in [[0, 1], [1, 2], [2, 0]]:
					best = minf(best, at.distance_to(Geometry3D.get_closest_point_to_segment(at, v[idx[i + pair[0]]], v[idx[i + pair[1]]])))
	return best

static func _pose(sk: Skeleton3D, head: int) -> Transform3D:
	return sk.global_transform * sk.get_bone_global_pose(head) * sk.get_bone_global_rest(head).affine_inverse()
