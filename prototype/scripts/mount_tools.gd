extends RefCounted
## Narzędzia do montażu na ławie w świecie (mount_table.gd): klucz opaskowy na lufę albo tłumik, wybijak i młotek. Siatki składane z kodu
## (bryły obrotowe z fazami) — małe, widoczne chwilę z odległości ujęcia pracy. Układ każdego: metry, początek w punkcie pracy.

static var _mats := {}

static func _mat(color: Color, metallic: float, rough: float) -> StandardMaterial3D:
	var key := "%s/%.2f/%.2f" % [color.to_html(), metallic, rough]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.metallic = metallic
		m.roughness = rough
		_mats[key] = m
	return _mats[key]

static func _steel() -> StandardMaterial3D:
	return _mat(Color(0.5, 0.5, 0.48), 0.85, 0.38)

static func _dark() -> StandardMaterial3D:
	return _mat(Color(0.2, 0.2, 0.2), 0.7, 0.5)

static func _wood() -> StandardMaterial3D:
	return _mat(Color(0.26, 0.16, 0.085), 0.0, 0.6)

## Bryła obrotowa wokół +Y: `prof` — kolejne punkty obrysu (promień, wysokość); krawędzie ostre (każdy odcinek ma własne normalne).
static func lathe(prof: Array, mat: Material, seg := 28) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in prof.size() - 1:
		var p: Vector2 = prof[k]
		var q: Vector2 = prof[k + 1]
		var nn := Vector2(q.y - p.y, p.x - q.x).normalized()
		for i in seg:
			var a := TAU * i / seg
			var b := TAU * (i + 1) / seg
			var v := [[p, a], [q, b], [q, a], [p, a], [p, b], [q, b]]
			for e in v:
				var c: Vector2 = e[0]
				st.set_normal(Vector3(nn.x * cos(e[1]), nn.y, nn.x * sin(e[1])))
				st.add_vertex(Vector3(c.x * cos(e[1]), c.y, c.x * sin(e[1])))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi

## Pręt z fazami: promień `r`, od wysokości `y0` do `y1`.
static func _rod(r0: float, r1: float, y0: float, y1: float, mat: Material, bevel := 0.002) -> MeshInstance3D:
	return lathe([Vector2(0.0, y0), Vector2(r0 - bevel, y0), Vector2(r0, y0 + bevel), Vector2(r1, y1 - bevel), Vector2(r1 - bevel, y1), Vector2(0.0, y1)], mat)

## Klucz opaskowy na część o promieniu `r`: opaska wokół osi X, rękojeść w +Y (obrót węzła wokół X to ruch klucza).
static func wrench(r: float) -> Node3D:
	var n := Node3D.new()
	var o := r + 0.0035
	var band := lathe([Vector2(r, -0.008), Vector2(o, -0.008), Vector2(o, 0.008), Vector2(r, 0.008), Vector2(r, -0.008)], _dark(), 40)
	band.rotation.z = PI * 0.5
	n.add_child(band)
	var head := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.02, 0.026, 0.024)
	head.mesh = box
	head.material_override = _steel()
	head.position = Vector3(0.0, o + 0.009, 0.0)
	n.add_child(head)
	n.add_child(_rod(0.0065, 0.0055, o + 0.018, o + 0.085, _steel()))
	n.add_child(_rod(0.0105, 0.0125, o + 0.08, o + 0.18, _wood(), 0.004))
	return n

## Wybijak: czubek w początku układu, trzpień w +Y.
static func punch() -> Node3D:
	var n := Node3D.new()
	n.add_child(lathe([Vector2(0.0, 0.0), Vector2(0.0028, 0.0), Vector2(0.0034, 0.03), Vector2(0.0062, 0.042), Vector2(0.0062, 0.098), Vector2(0.0048, 0.102),
		Vector2(0.0, 0.102)], _steel()))
	return n

const PUNCH_LEN := 0.102

## Młotek: początek na bijaku, główka w +Y od niego, trzonek w −Z (cios to obrót wokół końca trzonka).
static func hammer() -> Node3D:
	var n := Node3D.new()
	n.add_child(lathe([Vector2(0.0, 0.0), Vector2(0.011, 0.0), Vector2(0.0125, 0.0015), Vector2(0.0125, 0.02), Vector2(0.0095, 0.025), Vector2(0.0095, 0.046),
		Vector2(0.0075, 0.06), Vector2(0.003, 0.066), Vector2(0.0, 0.067)], _steel()))
	var handle := lathe([Vector2(0.0, -0.012), Vector2(0.007, -0.012), Vector2(0.0075, 0.04), Vector2(0.0085, 0.1), Vector2(0.0115, 0.18), Vector2(0.0115, 0.225),
		Vector2(0.009, 0.235), Vector2(0.0, 0.236)], _wood())
	handle.position = Vector3(0.0, 0.035, 0.0)
	handle.rotation.x = -PI * 0.5
	n.add_child(handle)
	return n

const HAMMER_LEN := 0.2                       ## m — od główki do dłoni na trzonku (środek zamachu)
