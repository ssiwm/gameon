extends RefCounted
## Nacięcia nożem na broni za elity i bossów (GUNSMITH_PLAN §7.4): rząd rys po obu bokach kolby, rękojeści albo zamka pistoletu, od tyłu do
## przodu; pierwsze `deep` z nich (bossowie) są dłuższe. Gdzie leżą na danym modelu, mówi plik policzony z góry (tools/bake_gun_notches.gd):
## szukanie miejsca w grze trwało kilkanaście milisekund przy pierwszym egzemplarzu i gubiło się na drobnych trójkątach, więc na wąskich
## kolbach rysy wisiały obok broni. Rysy są dziećmi bryły, na której leżą: kolba zdjęta na stole konserwacji albo wymieniana w imadle
## zabiera je ze sobą, a w widoku rozłożonym (strip_view.gd) leżą na swojej części.

const BAKED := "res://art/char3d/gun_notches.json"
const MAX := 12                      ## tyle rys ma rząd w pliku (Profile.NOTCH_MAX)
const STEPS := 10                    ## na tyle odcinków dzieli się rysa, żeby przylegała do krzywizny
const UNIT := 0.00001                ## m — jednostka liczb w pliku
const GAP := 0.011                   ## m — odstęp między rysami; na krótkiej bryle mniejszy
const H := 0.022                     ## m — długość rysy, gdy jest na nią miejsce; na wąskiej bryle razy `size` z pliku
const DEEP := 1.6                    ## … głębokiej, względem zwykłej
const RIM := 0.0054                  ## m — szerokość jasnego brzegu rysy pełnej długości (`wide`)
const CUT := 0.63                    ## … wnętrza, względem brzegu
const LIFT := 0.00035                ## m nad powierzchnią; wnętrze leży dwa razy wyżej niż brzeg
const WOOD := [Color(0.5, 0.4, 0.29), Color(0.035, 0.025, 0.02)]       ## brzeg i wnętrze: jasne drewno spod bejcy, w głębi brud
const STEEL := [Color(0.05, 0.05, 0.05), Color(0.6, 0.58, 0.54)]       ## oksyda przy brzegu, goły metal we wnętrzu
const OF_STEEL := ["gun_p64__bolt", "gunpart_m83_akms"]                 ## bryły ze stali (`on` w pliku); reszta rzędów leży na drewnie

static var _rows := {}                   ## „broń” albo „broń|część” → rzędy obu boków
static var _read := false
static var _mats := {}                   ## kolor → materiał
static var _made := {}                   ## bryła, bok i liczba rys → siatki (`_meshes`)

static func sig(key: String, ids: Array) -> String:
	return key if ids.is_empty() else "%s|%s" % [key, ids[0]]

## Rzędy nacięć broni `key` z częściami `ids`, lewy bok (+z) i prawy: część zmieniająca tył broni ma własne; [] — broń bez modelu.
static func rows_of(key: String, ids: Array) -> Array:
	if not _read:
		_read = true
		if FileAccess.file_exists(BAKED):
			_rows = JSON.parse_string(FileAccess.get_file_as_string(BAKED))
	for id in ids:
		if _rows.has("%s|%s" % [key, id]):
			return _rows["%s|%s" % [key, id]]
	return _rows.get(key, [])

## Kładzie `n` nacięć (z tego `deep` głębokich) na modelu broni z `GunModel.build`.
static func add(gun: Node3D, key: String, ids: Array, n: int, deep := 0) -> void:
	var rows := rows_of(key, ids)
	for side in rows.size():
		var on := gun.find_child(String(rows[side]["on"]), true, false) as MeshInstance3D
		if on == null:
			continue
		var xf := on.transform
		var up := on.get_parent()
		while up != gun:
			xf = (up as Node3D).transform * xf
			up = up.get_parent()
		lay(on, xf, rows[side], side, n, deep)

## Kładzie rysy rzędu `row` z boku `side` na bryle `on`, która w układzie broni stoi w `xf`.
static func lay(on: MeshInstance3D, xf: Transform3D, row: Dictionary, side: int, n: int, deep: int) -> void:
	var meshes := _meshes(row, side, mini(n, MAX), deep)
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.name = ["NotchRim%d", "NotchCut%d"][i] % side
		mi.mesh = meshes[i]
		mi.material_override = _mat((STEEL if OF_STEEL.has(String(row["on"])) else WOOD)[i])
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = on.layers
		mi.transform = xf.affine_inverse()
		on.add_child(mi)

static func _mat(c: Color) -> StandardMaterial3D:
	if not _mats.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		_mats[c] = m
	return _mats[c]

## Szerokość rys o długości `size`: krótkie są węższe, ale nie tak, żeby zniknęły.
static func wide(size: float) -> float:
	return RIM * sqrt(size)

## Miejsce na boku broni (x, y): rysa `i` rzędu `row`, `t` — od góry do dołu głębokiej rysy, `u` −1…1 — w poprzek.
static func spot(row: Dictionary, i: int, t: float, u: float) -> Vector2:
	var at: Array = row["at"][i]                                   # x i y góry, x i y dołu
	return Vector2(lerpf(at[0], at[2], t), lerpf(at[1], at[3], t)) * UNIT + Vector2(u * 0.5 * wide(row["size"]), 0.0)

## … i punkt na powierzchni broni w tym miejscu; z — jak daleko bok wystaje od płaszczyzny broni, bez znaku.
static func point(row: Dictionary, i: int, t: float, u: float) -> Vector3:
	var z: Array = row["z"][i]                                     # po dwa brzegi na każdy stopień
	var k := mini(int(t * STEPS), STEPS - 1)
	var v := (u + 1.0) * 0.5
	var p := spot(row, i, t, u)
	return Vector3(p.x, p.y, lerpf(lerpf(z[2 * k], z[2 * k + 1], v), lerpf(z[2 * k + 2], z[2 * k + 3], v), t * STEPS - k) * UNIT)

## Siatki `n` pierwszych rys rzędu `row`: [brzegi, wnętrza]. Wstęgi z wąskimi końcami, położone na powierzchni broni. Liczone raz: egzemplarze
## tej samej broni (w dłoniach, na stole, na karcie) mają wspólne.
static func _meshes(row: Dictionary, side: int, n: int, deep: int) -> Array:
	var key := "%s %d %d %d" % [row["on"], side, n, deep]
	if _made.has(key):
		return _made[key]
	var verts: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()
	var flip := Vector3(1.0, 1.0, 1.0 - 2.0 * side)
	for i in n:
		var length := 1.0 if i < deep else 1.0 / DEEP
		var left := PackedVector3Array()
		var right := PackedVector3Array()
		for k in STEPS + 1:
			left.append(point(row, i, length * k / STEPS, -1.0))
			right.append(point(row, i, length * k / STEPS, 1.0))
		for k in STEPS + 1:
			var a := maxi(k - 1, 0)
			var b := mini(k + 1, STEPS)
			var normal := (left[b] + right[b] - left[a] - right[a]).cross(right[k] - left[k]).normalized()
			var half := 0.5 * sqrt(sin(PI * lerpf(0.02, 0.985, k / float(STEPS))))      # nóż wchodzi i wychodzi: końce są wąskie
			var at := normals.size()
			for s: float in [-half, half]:
				verts[0].append((left[k].lerp(right[k], 0.5 + s) + normal * LIFT) * flip)
				verts[1].append((left[k].lerp(right[k], 0.5 + s * CUT) + normal * LIFT * 2.0) * flip)
				normals.append(normal * flip)
				tangents.append_array([1.0, 0.0, 0.0, flip.z])
				uvs.append(Vector2(0.5 + s, k / float(STEPS)))
			if k < STEPS:
				index.append_array([at, at + 1, at + 2, at + 1, at + 3, at + 2] if side == 0 else [at, at + 2, at + 1, at + 1, at + 2, at + 3])
	_made[key] = verts.map(func(v: PackedVector3Array) -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = v
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = index
		var out := ArrayMesh.new()
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return out)
	return _made[key]
