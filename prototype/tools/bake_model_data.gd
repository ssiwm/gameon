extends SceneTree
## Dane skóry modeli wrogów, zwłok i graczy do plików obok modeli (scripts/model_data.gd): buduje każdy model tak jak gra, ale bez plików,
## i zapisuje to, co przy tym policzył. Uruchom po każdej przebudowie GLB postaci, wroga albo klipu, po zmianie SPEC `wounds`, `tail`,
## `death_blade.surface` i kodu, który te dane liczy; najpierw import (`godot --headless --path prototype --import`).
##   godot --headless --path prototype -s tools/bake_model_data.gd                    wszystkie pliki (ok. 15 s)
##   … -s tools/bake_model_data.gd -- --only=wolek,male_scav_corpse                   tylko te
##   … -s tools/bake_model_data.gd -- --check                                         nic nie zapisuje; kod 1, gdy plik różni się od siatki

const ModelData := preload("res://scripts/model_data.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Corpse3D := preload("res://scripts/corpse3d.gd")
const Char3D := preload("res://scripts/char3d.gd")
const SkinHull := preload("res://scripts/skin_hull.gd")
const LOOKS := ["male_scav", "male_hazmat", "male_medic", "female_scav", "female_hazmat", "female_medic"]

func _initialize() -> void:
	await process_frame
	var only := PackedStringArray()
	var check := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
		check = check or arg == "--check"
	var bad := 0
	var total := 0
	for target: Array in targets():
		var name := name_of(target)
		if not only.is_empty() and not name in only:
			continue
		var made := take(root, target)
		if made.is_empty():
			printerr("%s: model się nie zbudował" % name)
			bad += 1
			continue
		var file := ModelData.file_of(target[0], target[1])
		if check:
			var why := compare(ModelData.read(file), made)
			print("%s %s%s" % ["OK" if why == "" else "RÓŻNI SIĘ", name, "" if why == "" else ": " + why])
			bad += int(why != "")
			continue
		if ModelData.write(file, made["print"], made["rows"]) != OK:
			printerr("%s: zapis %s się nie udał" % [name, file])
			bad += 1
			continue
		var size := FileAccess.get_file_as_bytes(file).size()
		total += size
		print("%-26s %5d kB" % [name, ceili(size / 1024.0)])
	forget()
	if check and bad > 0:
		print("Odśwież: %s" % ModelData.BAKE)
	elif not check:
		print("razem %d kB" % ceili(total / 1024.0))
	quit(1 if bad > 0 else 0)

## Modele z plikami danych: [plik modelu, rola, rodzaj].
static func targets() -> Array:
	var out := []
	for k: String in Enemy3D.SPEC:
		if Enemy3D.data_role(k) == "" and Enemy3D.has_model(k) and has_skin(Enemy3D.model_file(k)):
			out.append([Enemy3D.model_file(k), "", k])
	for look: String in LOOKS:
		for role: String in ["player", "mimik", "corpse"]:
			out.append(["%smpfb/%s.glb" % [Char3D.DIR, look], role, role])
	return out

## Ćma i gniazdo nie mają szkieletu, więc nic się z ich skóry nie liczy.
static func has_skin(model: String) -> bool:
	var node := (load(model) as PackedScene).instantiate()
	var out := not node.find_children("*", "Skeleton3D", true, false).is_empty()
	node.free()
	return out

static func name_of(target: Array) -> String:
	return ModelData.file_of(target[0], target[1]).get_file().trim_suffix("_data.res")

## Model `target` policzony z siatki: {"print": odcisk, "rows": wiersze pliku}; {} — nie zbudował się.
static func take(root: Node, target: Array) -> Dictionary:
	forget()
	ModelData.taking = true
	ModelData.prints.clear()
	var own := build(root, target)
	ModelData.taking = false
	var file := ModelData.file_of(target[0], target[1])
	if own.is_empty() or not ModelData.prints.has(file):
		return {}
	return {"print": ModelData.prints[file], "rows": ModelData.rows_of(ModelData.caches(own))}

## Buduje model tak jak gra, we wszystkich wariantach, które liczą coś osobno; zwraca pamięci, w których są dane.
static func build(root: Node, target: Array) -> Dictionary:
	var ok := true
	var own := {}
	match target[1]:
		"player":
			var c := Char3D.new()
			c.own_picture = false
			root.add_child(c)
			var look := (target[0] as String).get_file().get_basename()
			ok = c.setup(look)
			if ok:                                            # część pomiarów postać robi dopiero, gdy są potrzebne (upadek, wyjęcie broni, kucanie)
				for what: String in Char3D.FITS:
					c._fit(what)
				for ws: Dictionary in Char3D.missing_gaits(look):
					Char3D.measure_stride(c._sk, c._clips, look, ws)
				own = Char3D.skin_caches()
			c.free()
		"corpse":
			var outfit: String = target[0] if Corpse3D.OUTFITS.find_key(target[0]) == null else Corpse3D.OUTFITS.find_key(target[0])
			for pose: String in (["back", "side"] if Corpse3D.SIDE_DROP.has(outfit) else ["back"]):      # na boku bez torby
				var c := Corpse3D.new()
				root.add_child(c)
				ok = c.build(outfit, pose, 1) and ok
				if ok and pose == "back":
					c._prepare_rise()
				own = c.skin_caches()
				c.free()
		_:
			var e := Enemy3D.new()
			e.model_path = target[0] if target[1] != "" else ""
			ok = e.setup(target[2], Enemy3D.veiled_kind(target[2]))
			own = e.skin_caches()
			e.free()
	return own if ok else {}

## Zapomina wszystko, co policzyły albo wczytały poprzednie modele: każdy plik ma być taki, jakby jego model był pierwszy.
static func forget() -> void:
	var e := Corpse3D.new()
	var all := ModelData.caches(e.skin_caches())
	e.free()
	all.merge(Char3D.skin_caches())
	for name: String in all:
		all[name].clear()
	SkinHull._flats.clear()
	Enemy3D._sole_flat_cache.clear()
	Corpse3D._drop_cache.clear()
	ModelData.drain()
	ModelData._seen.clear()

# ---------------------------------------------------------------- porównanie

const NEAR := 1e-4
const FEW := 0.01

## Czym plik `was` (ModelData.read) różni się od danych z siatki `now` (`take`); "" — niczym. Na systemie, na którym powstał plik, co do bitu.
## Na innym sinus i cosinus zaokrąglają się inaczej, więc liczb różnych o więcej niż NEAR (albo próbek wybranych inaczej) może być najwyżej FEW.
static func compare(was: Dictionary, now: Dictionary) -> String:
	if was.is_empty():
		return "brak pliku albo stary zapis"
	var why := ModelData.differs(was["print"], now["print"])
	if why != "":
		return why
	var key := func(row: Array) -> String: return "%s[%s]" % [row[0], row[1]]
	var a: Array = was["rows"]
	var b: Array = now["rows"]
	var have := a.map(key)
	var want := b.map(key)
	for k: String in want + have:
		if not have.has(k) or not want.has(k):
			return "%s %s" % ["brakuje" if want.has(k) else "zbędne", k]
	var exact: bool = was["os"] == OS.get_name()
	for i in b.size():
		var tally := [0, 0, ""]                               # ile liczb, ile różnych, pierwsza różna
		_walk(a[have.find(want[i])][2], b[i][2], want[i], 0.0 if exact else NEAR, tally)
		if tally[1] > (0.0 if exact else tally[0] * FEW):
			return "%s (różnych %d z %d)" % [tally[2], tally[1], tally[0]]
	return ""

static func _walk(a: Variant, b: Variant, at: String, near: float, tally: Array) -> void:
	if a is AnimationLibrary and b is AnimationLibrary:
		a = _clips(a)
		b = _clips(b)
	elif a is Animation and b is Animation:
		a = _clip(a)
		b = _clip(b)
	if typeof(a) != typeof(b):
		_odd(a, b, at, INF if a is Dictionary or b is Dictionary else 1.0, tally)
	elif b is Dictionary:
		for k: Variant in b:
			if (a as Dictionary).has(k):
				_walk(a[k], b[k], "%s.%s" % [at, k], near, tally)
			else:
				_odd("nic", k, at, INF if k is String else 1.0, tally)      # nazwane pole to inny kod, komórka siatki — inna próbka
		if (a as Dictionary).size() != (b as Dictionary).size():
			_odd(a.size(), b.size(), at + ".size", 1.0, tally)
	elif b is Array:
		if a.size() != b.size():
			_odd(a.size(), b.size(), at + ".size", absf(a.size() - b.size()), tally)
		for i in mini(a.size(), b.size()):
			_walk(a[i], b[i], "%s.%d" % [at, i], near, tally)
	elif typeof(b) >= TYPE_PACKED_BYTE_ARRAY:
		if a.size() != b.size():
			_odd(a.size(), b.size(), at + ".size", absf(a.size() - b.size()), tally)
		elif a == b and var_to_bytes(a) == var_to_bytes(b):       # == nie widzi zera ze znakiem, a bajty mają być te same
			tally[0] += b.size()
		else:
			for i in b.size():
				_walk(a[i], b[i], "%s.%d" % [at, i], near, tally)
	else:
		tally[0] += 1
		if a != b if near > 0.0 else var_to_bytes(a) != var_to_bytes(b):
			var close := false
			match typeof(b):
				TYPE_FLOAT:
					close = absf(a - b) <= near
				TYPE_VECTOR2, TYPE_VECTOR3, TYPE_VECTOR4:
					close = a.distance_to(b) <= near
				TYPE_QUATERNION, TYPE_BASIS, TYPE_TRANSFORM3D:
					close = a.is_equal_approx(b)
			if near == 0.0 or not close:
				_odd(a, b, at, 1.0, tally)

static func _odd(a: Variant, b: Variant, at: String, much: float, tally: Array) -> void:
	if tally[1] == 0:
		tally[2] = "%s: %s zamiast %s" % [at, str(a).left(60), str(b).left(60)]
	tally[1] += much

static func _clips(lib: AnimationLibrary) -> Dictionary:
	var out := {}
	for name in lib.get_animation_list():
		out[String(name)] = _clip(lib.get_animation(name))
	return out

## Klip jako liczby; klatki w zwartych tablicach, bo w zestawie gracza jest ich ponad sto tysięcy.
static func _clip(a: Animation) -> Array:
	var out := [a.length, a.loop_mode, a.step, a.get_meta("hips_mean", 0.0)]
	for t in a.get_track_count():
		var times := PackedFloat32Array()
		var turns := PackedVector4Array()
		var rest := []
		for k in a.track_get_key_count(t):
			var v: Variant = a.track_get_key_value(t, k)
			times.append(a.track_get_key_time(t, k))
			if v is Quaternion:
				turns.append(Vector4(v.x, v.y, v.z, v.w))
			else:
				rest.append(v)
		out.append([String(a.track_get_path(t)), a.track_get_type(t), a.track_is_enabled(t), a.track_get_interpolation_type(t), times, turns, rest])
	return out
