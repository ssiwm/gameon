extends MultiMeshInstance3D
## Cienie roju w snopie latarki (raport Cma-AAA etap 3). Reflektor stoi pół metra przed bronią, ku kamerze (view3d.gd `_sync_lights`), więc ćmy na szkle
## nie rzucają w nim cienia. Zastępują je sylwetki ustawione przed reflektorem tak, jak ćmy siedzą na szkle: chodzą, podlatują i biją skrzydłami
## razem z nimi. Widzi je tylko mapa cieni tej latarki (`LAYERS`, `SHADOWS_ONLY`), więc cały rój to jedno wywołanie rysowania na latarkę.

const LAYERS := 0b1111 << 14              ## warstwy samych cieni, po jednej na latarkę: cudzy snop nie rysuje cienia roju, którego na nim nie ma
const SIZE := 0.90                        ## skala sylwetki: na ścianie parę metrów dalej zostają osobne skrzydła, a nie jedna plama
const MAX := 9                            ## więcej sylwetek zlewa się we mgle w równy półmrok
const AHEAD := Vector2(0.70, 1.00)        ## m przed reflektorem: najbliższa i najdalsza sylwetka
const RIM := 4.0                          ## ° od brzegu stożka: dalej od osi sylwetka nie wychodzi
const BACK := Vector2(-0.44, -0.24)       ## odchylenie w głąb sceny (tangens): kamera widzi ścianę i podłogę za snopem, nie przed nim
const SPREAD := Vector2(0.04, 0.26)       ## odchylenie od osi snopa w górę i w dół (tangens kąta), najbliżej i najdalej siedzącej

static var _shape: ArrayMesh
var spots := PackedVector3Array()         ## m od reflektora: środki sylwetek w tej klatce

static func make(slot := 0) -> MultiMeshInstance3D:
	var s: MultiMeshInstance3D = (load("res://scripts/moth_shade.gd") as GDScript).new()
	s.name = "MothShade"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = shape()
	mm.instance_count = MAX
	mm.visible_instance_count = 0
	s.multimesh = mm
	s.layers = (1 << 14) << slot
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	s.custom_aabb = AABB(Vector3(-1.5, -1.5, -1.5), Vector3(3.0, 3.0, 3.0))
	return s

## Ćma z góry, rozpiętość 14 cm: dwie pary skrzydeł i tułów, widoczna z obu stron bez własnego materiału.
static func shape() -> ArrayMesh:
	if _shape != null:
		return _shape
	var half := [Vector2(0.004, 0.022), Vector2(0.066, 0.040), Vector2(0.058, 0.004), Vector2(0.040, -0.004), Vector2(0.046, -0.034), Vector2(0.004, -0.018)]
	var tris: Array = []
	for sx in [1.0, -1.0]:
		for k in range(1, half.size() - 1):
			tris.append_array([half[0] * Vector2(sx, 1.0), half[k] * Vector2(sx, 1.0), half[k + 1] * Vector2(sx, 1.0)])
	var body := [Vector2(0.0, 0.042), Vector2(0.009, 0.02), Vector2(0.006, -0.036), Vector2(-0.006, -0.036), Vector2(-0.009, 0.02)]
	for k in range(1, body.size() - 1): tris.append_array([body[0], body[k], body[k + 1]])
	var v := PackedVector3Array()
	for i in range(0, tris.size(), 3):
		for j in [0, 1, 2, 0, 2, 1]: v.append(Vector3(tris[i + j].x, tris[i + j].y, 0.0))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	_shape = ArrayMesh.new()
	_shape.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return _shape

## Ustawia sylwetki przed reflektorem `at` świecącym w `d` stożkiem ±`half`°. `seats`: dla każdej siedzącej [kąt wokół osi, odległość od osi 0..1, podlot 0..1,
## kąt skrzydeł °, stały ułamek 0..1 tej ćmy] (ułamek, nie kolejność: po odlocie jednej reszta cieni zostaje na swoich miejscach).
func fit(at: Vector3, d: Vector3, half: float, seats: Array) -> void:
	position = at
	var rim := tan(deg_to_rad(half - RIM))
	var side := Vector3(-d.y, d.x, 0.0)
	var n := mini(seats.size(), MAX)
	multimesh.visible_instance_count = n
	spots.resize(n)
	for i in n:
		var s: PackedFloat32Array = seats[i]
		var out := side * sin(s[0]) + Vector3(0.0, 0.0, cos(s[0]))
		var open := maxf(absf(cos(deg_to_rad(s[3]))), 0.15)                    # skrzydła w górze: sylwetka wąska
		var x := out.rotated(d, s[0] * 0.7 + s[4] * TAU)
		var b := Basis(x * open * SIZE, d.cross(x) * SIZE, d)
		var off := side * sin(s[0]) * (lerpf(SPREAD.x, SPREAD.y, s[1]) + 0.1 * s[2]) + Vector3(0.0, 0.0, lerpf(BACK.x, BACK.y, s[4]) + 0.06 * cos(s[0]))
		spots[i] = (d + off.limit_length(rim)) * lerpf(AHEAD.x, AHEAD.y, fposmod(s[4] * 3.37, 1.0))
		multimesh.set_instance_transform(i, Transform3D(b, spots[i]))
