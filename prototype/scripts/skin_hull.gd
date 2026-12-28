extends RefCounted
## Otoczka skóry modelu ze szkieletem (ENEMY_DEATH_PLAN.md D8–D9, PLAYER_RAGDOLL_PLAN.md G1): dla każdej kości skrajne wierzchołki
## jej skóry w 50 kierunkach jako próbki skinningu (kość, punkt w przestrzeni kości, waga). Wspólna dla wrogów (enemy3d.gd — zwłoki
## i ragdoll), zwłok (corpse3d.gd) i postaci gracza (char3d.gd — ragdoll powalonego). Instancja to stan szukania najniższego punktu
## w ruchu (`lowest_in`): pełny przebieg co FULL_EVERY s, pomiędzy tylko kandydaci przy gruncie.

const FULL_EVERY := 0.1                     ## s: pełny przebieg otoczki w `lowest_in`, pomiędzy tylko próbki przy gruncie
const BAND := 0.35                          ## m: próbki do tylu nad najniższą zostają kandydatami (ciało obraca się szybko w upadku)
const CAND := 128                           ## najwięcej kandydatów — najniższe z pasa (leżące ciało ma w nim prawie całą skórę)
const STALE := 0.02                         ## m: kandydaci najniżej wyżej niż tyle nad gruntem — ciało się obróciło, pełny przebieg od razu

static var _cache: Dictionary = {}
static var _mains: Dictionary = {}          ## klucz otoczki z `build` → główne kości próbek (`mains_for`)

var samples: Array = []                     ## próbki otoczki: [[kość, punkt w przestrzeni kości, waga], …] na próbkę
var _skin: Flat                             ## te same próbki w zwartych tablicach
var _sample_mains := PackedInt32Array()     ## główne kości `samples` (`points_in`) — liczone raz na otoczkę
var _cand := PackedInt32Array()             ## indeksy próbek przy gruncie z ostatniego pełnego przebiegu
var _full_t := 0.0                          ## s do następnego pełnego przebiegu


## `skin` i `mains`: zwarta postać i główne kości tych próbek, gdy ktoś policzył je wcześniej (char3d.gd).
func _init(hull: Array = [], skin: Flat = null, main_bones := PackedInt32Array()) -> void:
	samples = hull
	_skin = skin if skin != null else flat(hull)
	_sample_mains = main_bones


## Kości-liście postaci gracza (ANIM_QUALITY_PLAN.md A5: skręt rąk, sprężyny ekwipunku) → rodzic. Nie mają własnej otoczki: ich wagi liczą się
## do rodzica jak przed podziałem wag, więc główna kość próbki i zestaw skrajnych punktów są te same co bez nich (zwłoki leżą jak dawniej).
static func owner_map(sk: Skeleton3D) -> Dictionary:
	var owner_of := {}
	for bone in sk.get_bone_count():
		var bone_name := String(sk.get_bone_name(bone))
		if bone_name.ends_with("Twist") or bone_name.begins_with("gear_"):
			owner_of[bone] = sk.get_bone_parent(bone)
	return owner_of


## Główna kość próbki otoczki (największa waga, liście doliczone do rodzica).
static func main_of(sample: Array, owner_of: Dictionary) -> int:
	var per_owner := {}
	var best := -1
	var bw := -1.0
	for inf in sample:
		var o: int = owner_of.get(int(inf[0]), int(inf[0]))
		per_owner[o] = float(per_owner.get(o, 0.0)) + float(inf[2])
		if per_owner[o] > bw:
			bw = per_owner[o]
			best = o
	return best


## Główna kość każdej próbki otoczki spod `cache_key` (`main_of`). Nie zależy od pozy, więc liczona raz na model w sesji, a nie w klatce
## śmierci: przypisanie próbek do kości to ok. 40% kosztu dopasowania ragdolla do skóry (ENEMY_DEATH_PLAN.md, klatka wybuchu).
static func mains_for(cache_key: String, hull: Array, sk: Skeleton3D) -> PackedInt32Array:
	var cached: PackedInt32Array = _mains.get(cache_key, PackedInt32Array())
	if cached.size() == hull.size() and not hull.is_empty():
		return cached
	_mains[cache_key] = mains_of(hull, sk)
	return _mains[cache_key]


static func mains_of(hull: Array, sk: Skeleton3D) -> PackedInt32Array:
	var owners := owner_map(sk)
	var out := PackedInt32Array()
	out.resize(hull.size())
	for i in hull.size():
		out[i] = main_of(hull[i], owners)
	return out


## Próbki otoczki w zwartych tablicach (`flat`). Najniższego punktu skóry szuka każde padające ciało, w tłumie po wybuchu ok. 20 tys. próbek na
## klatkę: osobne wywołanie i słownik póz na próbkę (`point`) to była większość kosztu upadku. Tu pozy kości liczy się raz na przebieg (`aim`),
## a wysokość to iloczyn wiersza macierzy kości i punktu z wagą — wynik ten sam co z `point`.
class Flat extends RefCounted:
	var hull: Array                             ## próbki, z których powstał (`is_same`)
	var _first := PackedInt32Array()            ## próbka → jej pierwszy wpływ kości; na końcu liczba wpływów
	var _slot := PackedInt32Array()             ## wpływ → miejsce kości w `_bones`
	var _at := PackedVector4Array()             ## wpływ → (punkt w przestrzeni kości · waga, waga)
	var _bones := PackedInt32Array()
	var _pose: Array[Transform3D] = []          ## `aim`: kość → układ, w którym liczymy, bez jego początku (`_base`)
	var _up := PackedVector4Array()             ## …i sam jej wiersz wysokości
	var _base := Vector3.ZERO                   ## początek układu, dodawany w całości: wagi próbki sumują się do 0,9999, nie do 1

	func _init(samples: Array) -> void:
		hull = samples
		var place := {}
		for sample: Array in samples:
			_first.append(_slot.size())
			for influence: Array in sample:
				var bone: int = influence[0]
				if not place.has(bone):
					place[bone] = _bones.size()
					_bones.append(bone)
				var w: float = influence[2]
				var p: Vector3 = influence[1]
				_slot.append(place[bone])
				_at.append(Vector4(p.x * w, p.y * w, p.z * w, w))
		_first.append(_slot.size())
		_pose.resize(_bones.size())
		_up.resize(_bones.size())

	## Pozy kości w układzie `to` (szkielet → układ, w którym liczymy) — raz przed `lowest`, `heights`, `outline`, `lowest_of` i `at`.
	## `held`: kości, które dostają jeszcze obrót `by` w przestrzeni szkieletu (dłoń z tasakiem przed `_aim_blade`).
	func aim(sk: Skeleton3D, to: Transform3D, held := {}, by := Transform3D.IDENTITY) -> Flat:
		_base = to.origin
		var turn := Transform3D(to.basis, Vector3.ZERO)
		var none := held.is_empty()
		for k in _bones.size():
			var bone := _bones[k]
			var t := turn * sk.get_bone_global_pose(bone) if none or not held.has(bone) else turn * by * sk.get_bone_global_pose(bone)
			_pose[k] = t
			_up[k] = Vector4(t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y)
		return self

	## Najniższy punkt; `skip`: próbki z 1 pomija (broń, która leży sama).
	func lowest(skip := PackedByteArray()) -> float:
		var low := INF
		var all := skip.is_empty()
		var j := 0
		for i in _first.size() - 1:
			var end := _first[i + 1]
			if not all and skip[i] == 1:
				j = end
				continue
			var y := _base.y
			while j < end:
				y += _up[_slot[j]].dot(_at[j])
				j += 1
			if y < low:
				low = y
		return low

	## Najwyższy punkt.
	func highest() -> float:
		var top := -INF
		var j := 0
		for i in _first.size() - 1:
			var end := _first[i + 1]
			var y := _base.y
			while j < end:
				y += _up[_slot[j]].dot(_at[j])
				j += 1
			if y > top:
				top = y
		return top

	## Każda próbka z boku: x i wysokość (płaszczyzna gry).
	func outline() -> PackedVector2Array:
		var across := PackedVector4Array()
		across.resize(_bones.size())
		for k in _bones.size():
			var t := _pose[k]
			across[k] = Vector4(t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x)
		var out := PackedVector2Array()
		out.resize(_first.size() - 1)
		var j := 0
		for i in out.size():
			var end := _first[i + 1]
			var x := _base.x
			var y := _base.y
			while j < end:
				var k := _slot[j]
				var a := _at[j]
				x += across[k].dot(a)
				y += _up[k].dot(a)
				j += 1
			out[i] = Vector2(x, y)
		return out

	## m: dalej od kości `bone` żadna próbka nie sięgnie w żadnej pozie — droga po kościach (nie zmieniają długości) i odległość punktu od jego kości.
	func farthest(sk: Skeleton3D, bone: int) -> float:
		var way := {}                               ## kość → długość drogi od `bone`
		var up := bone
		var gone := 0.0
		while up >= 0:                              # w górę szkieletu…
			way[up] = gone
			gone += sk.get_bone_rest(up).origin.length()
			up = sk.get_bone_parent(up)
		var far := 0.0
		for i in _first.size() - 1:
			var d := 0.0
			for j in range(_first[i], _first[i + 1]):
				var k: int = _bones[_slot[j]]
				var down := 0.0
				while not way.has(k):                # …i w dół do kości próbki
					down += sk.get_bone_rest(k).origin.length()
					k = sk.get_bone_parent(k)
				var q := _at[j]
				d += Vector3(q.x, q.y, q.z).length() + (down + float(way[k])) * q.w
			far = maxf(far, d)
		return far

	## Wysokość każdej próbki (INF dla pominiętych).
	func heights(skip := PackedByteArray()) -> PackedFloat32Array:
		var out := PackedFloat32Array()
		out.resize(_first.size() - 1)
		var all := skip.is_empty()
		var j := 0
		for i in out.size():
			var end := _first[i + 1]
			if not all and skip[i] == 1:
				out[i] = INF
				j = end
				continue
			var y := _base.y
			while j < end:
				y += _up[_slot[j]].dot(_at[j])
				j += 1
			out[i] = y
		return out

	## Najniższy z wybranych próbek.
	func lowest_of(which: PackedInt32Array) -> float:
		var low := INF
		for i in which:
			var y := _base.y
			for j in range(_first[i], _first[i + 1]):
				y += _up[_slot[j]].dot(_at[j])
			if y < low:
				low = y
		return low

	## Cały punkt próbki `i`.
	func at(i: int) -> Vector3:
		var p := _base
		for j in range(_first[i], _first[i + 1]):
			var t := _pose[_slot[j]]
			var q := _at[j]
			p += t.basis * Vector3(q.x, q.y, q.z) + t.origin * q.w
		return p


static var _flats: Array[Flat] = []

## Zwarta postać otoczki `samples` — jedna na model w sesji (tablice próbek są wspólne dla wszystkich ciał z tego modelu).
static func flat(samples: Array) -> Flat:
	for f in _flats:
		if is_same(f.hull, samples):
			return f
	_flats.append(Flat.new(samples))
	return _flats.back()


## Punkt otoczki w bieżącej pozie (przestrzeń szkieletu); poses: pamięć póz kości na jeden przebieg.
static func point(sample: Array, sk: Skeleton3D, poses: Dictionary) -> Vector3:
	var p := Vector3.ZERO
	for influence in sample:
		var bone: int = influence[0]
		if not poses.has(bone): poses[bone] = sk.get_bone_global_pose(bone)
		p += (poses[bone] as Transform3D) * (influence[1] as Vector3) * float(influence[2])
	return p


## Działa również podczas setup() przed wejściem modelu do drzewa.
static func transform_under(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var current := node
	while current != null and current != ancestor:
		result = current.transform * result
		current = current.get_parent() as Node3D
	return result


## Otoczka całej skóry: dla każdej kości skrajne punkty jej wierzchołków w 26 kierunkach (rogi, pięści, garb) i 24 kierunkach płaszczyzny
## upadku, jak próbki podeszwy. Pamięć pod `cache_key` (rodzaj, plik modelu, pominięte siatki) — raz na model w sesji.
## skip: nazwy siatek bez otoczki (plecak, sakwy — zwłoki i powalony opierają się ciałem); stride: co który wierzchołek.
static func build(model: Node3D, sk: Skeleton3D, skip: PackedStringArray, stride: int, cache_key: String) -> Array:
	if not _cache.has(cache_key):
		_cache[cache_key] = measure(model, sk, model.find_children("*", "MeshInstance3D", true, false).filter(func(mi: Node) -> bool: return not skip.has(String(mi.name))), stride)
	return _cache[cache_key]


## Sama otoczka siatek `parts`, bez pamięci. Z tablicami siatek odczytanymi wcześniej (`read`: siatka → tablice powierzchni) może iść w wątku.
static func measure(model: Node3D, sk: Skeleton3D, parts: Array, stride: int, read := {}) -> Array:
	var directions: Array[Vector3] = []
	for x in [-1.0, 0.0, 1.0]:
		for y in [-1.0, 0.0, 1.0]:
			for z in [-1.0, 0.0, 1.0]:
				if Vector3(x, y, z) != Vector3.ZERO: directions.append(Vector3(x, y, z))
	# Upadek to obrót wokół osi do kamery (z), więc w płaszczyźnie xy co 22,5° zamiast co 45°: między kierunkami siatki 3×3×3 najniższy
	# wierzchołek w połowie przewrotu nie był skrajny w żadnym z nich (Wołek padający w przód wbijał się w ruchu do 7 cm, teraz ok. 1 cm).
	for i in 8:
		var ang := PI / 8.0 + i * PI / 4.0
		for z in [-0.6, 0.0, 0.6]:
			directions.append(Vector3(cos(ang), sin(ang), z))
	# Pierwszy przebieg tylko szuka skrajnych wierzchołków (bez tablic na wierzchołek); co drugi wierzchołek gęstej siatki wystarcza.
	var best := {}                               ## kość → [PackedFloat32Array iloczynów, Array [siatka, powierzchnia, wierzchołek]]
	var owner_of := owner_map(sk)
	var meshes := []
	for mi: MeshInstance3D in parts:
		if mi.skin == null or mi.mesh == null: continue
		var xf := transform_under(sk, model).affine_inverse() * transform_under(mi, model)
		var bind_bone := PackedInt32Array()
		var bind_rest: Array[Transform3D] = []
		for bind in mi.skin.get_bind_count():
			var bone := mi.skin.get_bind_bone(bind)
			if bone < 0: bone = sk.find_bone(mi.skin.get_bind_name(bind))
			bind_bone.append(bone)
			bind_rest.append((sk.get_bone_global_rest(bone) if bone >= 0 else Transform3D.IDENTITY) * mi.skin.get_bind_pose(bind) * xf)
		var surfaces := []
		for surface in mi.mesh.get_surface_count():
			var arrays: Array = read[mi.mesh][surface] if read.has(mi.mesh) else mi.mesh.surface_get_arrays(surface)
			surfaces.append(arrays)
			if arrays[Mesh.ARRAY_BONES] == null: continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / vertices.size()
			for vertex in range(0, vertices.size(), stride):
				var at := Vector3.ZERO
				var main := -1
				var main_w := 0.0
				var per_owner := {}
				for slot in per:
					var index := vertex * per + slot
					var weight := weights[index]
					if weight < 0.0001 or bind_bone[bones[index]] < 0: continue
					at += bind_rest[bones[index]] * vertices[vertex] * weight
					var o: int = owner_of.get(bind_bone[bones[index]], bind_bone[bones[index]])
					per_owner[o] = float(per_owner.get(o, 0.0)) + weight
					if per_owner[o] > main_w:
						main_w = per_owner[o]
						main = o
				if main < 0: continue
				if not best.has(main):
					var dots := PackedFloat32Array()
					dots.resize(directions.size())
					dots.fill(-INF)
					var refs := []
					refs.resize(directions.size())
					best[main] = [dots, refs]
				var entry: Array = best[main]
				var dots: PackedFloat32Array = entry[0]
				for d in directions.size():
					var value := at.dot(directions[d])
					if value > dots[d]:
						dots[d] = value
						entry[1][d] = Vector3i(meshes.size(), surface, vertex)
		meshes.append([mi, xf, surfaces, bind_bone])
	# Drugi przebieg: próbki skinningu (kość, punkt w przestrzeni kości, waga) tylko dla wybranych wierzchołków.
	var hull := []
	var seen := {}
	for bone in best:
		for ref in (best[bone] as Array)[1]:
			if ref == null or seen.has(ref): continue
			seen[ref] = true
			var at: Vector3i = ref
			var mi: MeshInstance3D = meshes[at.x][0]
			var arrays: Array = meshes[at.x][2][at.y]
			var bind_bone: PackedInt32Array = meshes[at.x][3]
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var per := bones.size() / vertices.size()
			var sample := []
			for slot in per:
				var index := at.z * per + slot
				if weights[index] < 0.0001 or bind_bone[bones[index]] < 0: continue
				sample.append([bind_bone[bones[index]], mi.skin.get_bind_pose(bones[index]) * ((meshes[at.x][1] as Transform3D) * vertices[at.z]), weights[index]])
			hull.append(sample)
	return hull


## Otoczka zapisana przez `tools/bake_enemy_hull.gd`: {"bones": [nazwy], "samples": [[kość, x, y, z, waga, …], …]} — ten sam kształt co `build`.
## Plik zły albo z kością, której szkielet nie ma: błąd w dzienniku i pusta tablica (nie trafia do pamięci), wtedy wołający liczy otoczkę z siatki.
static func from_file(path: String, sk: Skeleton3D, cache_key: String) -> Array:
	if _cache.has(cache_key):
		return _cache[cache_key]
	var json := load(path) as JSON
	var hull := parse(json.data if json != null and json.data is Dictionary else {}, sk)
	if hull.is_empty():
		push_error("otoczka %s: brak pliku, próbek albo kości szkieletu" % path)
		return hull
	_cache[cache_key] = hull
	return hull


## Próbki z danych pliku otoczki; pusta tablica, gdy czegokolwiek brakuje (kości, próbek, liczb w wierszu) — wtedy otoczkę liczy `build`.
static func parse(data: Dictionary, sk: Skeleton3D) -> Array:
	var bones: Array = (data.get("bones", []) as Array).map(func(n: String) -> int: return sk.find_bone(n))
	var hull := []
	if bones.has(-1):
		return []
	for row: Array in data.get("samples", []):
		if row.is_empty() or row.size() % 5 != 0 or not row.all(func(v: Variant) -> bool: return v is float or v is int):
			return []
		var sample := []
		var sum := 0.0
		for k in range(0, row.size(), 5):
			if float(row[k]) != floorf(row[k]) or int(row[k]) < 0 or int(row[k]) >= bones.size() or float(row[k + 4]) <= 0.0:
				return []
			sum += float(row[k + 4])
			sample.append([bones[int(row[k])], Vector3(row[k + 1], row[k + 2], row[k + 3]), float(row[k + 4])])
		if absf(sum - 1.0) > 0.01:
			return []
		hull.append(sample)
	return hull


## Najniższy punkt otoczki nad podporą w układzie `to` (szkielet → układ gruntu). fast: pełny przebieg co FULL_EVERY s (licznik zmniejsza
## `tick`), pomiędzy tylko próbki do BAND nad najniższą, najwyżej CAND najniższych (ragdoll w każdej klatce upadku); kandydaci uniesieni
## ponad STALE — ciało obróciło się szybciej — od razu pełny przebieg. ground: ragdoll przy uskoku — wysokość punktu nad podporą pod nim
## (`ground_y`), nie nad y = 0.
func lowest_in(sk: Skeleton3D, to: Transform3D, fast := false, ground: RefCounted = null) -> float:
	var skin := _skin.aim(sk, to)
	var lowest := INF
	if fast and not _cand.is_empty() and _full_t > 0.0:
		if ground == null:
			lowest = skin.lowest_of(_cand)
		else:
			for i in _cand:
				var q := skin.at(i)
				lowest = minf(lowest, q.y - float(ground.ground_y(q)))
		if lowest < STALE:
			return lowest
		lowest = INF
	if not fast and ground == null:
		return skin.lowest()
	var ys := skin.heights()
	for i in ys.size():
		if ground != null:
			ys[i] -= float(ground.ground_y(skin.at(i)))
		lowest = minf(lowest, ys[i])
	if fast:
		_full_t = FULL_EVERY
		_cand.clear()
		var band := []
		for i in ys.size():
			if ys[i] < lowest + BAND:
				band.append(i)
		if band.size() > CAND:
			band.sort_custom(func(a: int, b: int) -> bool: return ys[a] < ys[b])
			band.resize(CAND)
		for i: int in band:
			_cand.append(i)
	return lowest


## Upływ czasu do następnego pełnego przebiegu `lowest_in`.
func tick(dt: float) -> void:
	_full_t -= dt


## Kandydaci nieaktualni (nowa poza, nowy ragdoll): następny `lowest_in` robi pełny przebieg.
func reset() -> void:
	_cand.clear()
	_full_t = 0.0


## Główna kość każdej próbki (`points_in`) — liczona raz na otoczkę.
func mains(sk: Skeleton3D) -> PackedInt32Array:
	if _sample_mains.size() != samples.size():
		_sample_mains = mains_of(samples, sk)
	return _sample_mains


## Punkty otoczki w układzie `to` i główna kość każdej próbki (enemy_ragdoll.gd `fit_skin`).
func points_in(sk: Skeleton3D, to: Transform3D) -> Array:
	var skin := _skin.aim(sk, to)
	var pts := PackedVector3Array()
	pts.resize(samples.size())
	for i in samples.size():
		pts[i] = skin.at(i)
	return [pts, mains(sk)]
