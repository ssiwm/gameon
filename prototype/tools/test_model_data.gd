extends SceneTree
## Dane skóry modeli z plików `*_data.res` (scripts/model_data.gd, tools/bake_model_data.gd):
##   godot --headless --path prototype -s tools/test_model_data.gd [-- --only=wolek,male_scav_corpse]
## Dla każdego modelu wroga, gracza, Mimika w stroju i zwłok: plik ma dokładnie to, co gra policzyłaby z siatki, a model zbudowany z pliku
## dostaje te same dane także w tablicach, których plik nie powtarza. Kto przebuduje GLB, klip albo zmieni kod liczący te dane bez ponownego
## wypieku, zobaczy tu FAIL z komendą. Do tego: plik od innego modelu gra odrzuca i liczy sama, a wczytywanie w tle nic nie gubi.

const ModelData := preload("res://scripts/model_data.gd")
const BgWork := preload("res://scripts/bg_work.gd")
const Bake := preload("res://tools/bake_model_data.gd")
const Enemy3D := preload("res://scripts/enemy3d.gd")
const Corpse3D := preload("res://scripts/corpse3d.gd")
const Char3D := preload("res://scripts/char3d.gd")
const SkinHull := preload("res://scripts/skin_hull.gd")
const CharClips := preload("res://scripts/char_clips.gd")
const PROBE := "stalker"                         ## model do prób odrzucania i wczytywania w tle
const DIRS := ["res://art/enemy3d", "res://art/char3d", "res://art/char3d/mpfb"]

var _fail := 0

func _check(ok: bool, what: String) -> bool:
	print("[MODEL-DATA] %s  %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		_fail += 1
	return ok

func _initialize() -> void:
	await process_frame
	var only := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.trim_prefix("--only=").split(",")
	var all := Bake.targets()
	var probe: Array = []
	_check(all.size() >= 30, "modele z danymi: %d" % all.size())
	_strays(all)
	for target: Array in all:
		if target[2] == PROBE:
			probe = target
		if only.is_empty() or Bake.name_of(target) in only:
			_model(target)
	_print_rules(probe)
	_wrong_file(probe)
	await _threads(probe)
	Bake.forget()
	print("[MODEL-DATA] %s" % ("PASS" if _fail == 0 else "FAIL (%d); po zmianie modelu, klipu albo kodu danych: %s" % [_fail, ModelData.BAKE]))
	quit(1 if _fail > 0 else 0)

## Plik po skasowanym albo przemianowanym modelu szedłby do paczki gry.
func _strays(all: Array) -> void:
	var files := all.map(func(t: Array) -> String: return ModelData.file_of(t[0], t[1]))
	var stray := []
	for dir: String in DIRS:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with("_data.res") and not files.has(dir.path_join(f)):
				stray.append(f)
	_check(stray.is_empty(), "żadnych plików danych bez modelu %s" % [stray])

## Dane policzone z siatki = plik = to, co dostaje model zbudowany z pliku.
func _model(target: Array) -> void:
	var name := Bake.name_of(target)
	var file := ModelData.file_of(target[0], target[1])
	if target[1] != "player":                              # pusta pamięć klipów pokaże, z których są dane; gracz bierze całą tabelę, która jest w odcisku
		CharClips._src.clear()
		CharClips._flat.clear()
	var made := Bake.take(root, target)
	if made.is_empty():
		_check(false, "%s: model się nie zbudował" % name)
		return
	var alien := CharClips._src.keys().filter(func(f: String) -> bool: return not (made["print"]["pliki"] as Dictionary).has(CharClips.DIR + f + ".glb"))
	_check(target[1] == "player" or alien.is_empty(), "%s: odcisk zna pliki klipów, z których są dane %s" % [name, alien])
	var full := _memory()
	Bake.forget()
	_shared(name, made["rows"])
	if target[1] == "" or target[1] == "mimik" and target[0] == Enemy3D.model_file("mimik"):      # SPEC jest jeden na rodzaj, wspólny dla strojów Mimika
		_narrow(name, target, made)
	var was := ModelData.read(file)
	_os = was.get("os", OS.get_name())
	var why := Bake.compare(was, made)
	if not _check(why == "", "%s: plik jak z siatki%s" % [name, "" if why == "" else " — %s; odśwież: %s" % [why, ModelData.BAKE]]):
		return
	_from_file(name, target, full)
	if target[1] == "mimik" and target[0] == Enemy3D.model_file("mimik"):      # Mimik bez stroju nie podaje pliku i ma w pamięciach krótsze klucze
		var plain := ["", target[1], target[2]]
		Bake.forget()
		ModelData.on = false
		Bake.build(root, plain)
		ModelData.on = true
		full = _memory()
		Bake.forget()
		_from_file(name + " bez podanego pliku", plain, full)

## Model `target` zbudowany z pliku ma w pamięciach wszystko, co było w `full` (policzone z siatki), i nic nowego. Drugi klucz do tych samych
## danych (model_data.gd `fill`) to nie nowy wpis.
func _from_file(name: String, target: Array, full: Dictionary) -> void:
	Bake.build(root, target)
	var got := _memory()
	var bad := []
	for cache: String in full:
		var want: Dictionary = full[cache]
		var have: Dictionary = got[cache]
		for key: Variant in want:
			if not have.has(key) or not _same(want[key], have[key]):
				bad.append("%s[%s]" % [cache, key])
		for key: Variant in have:
			if not want.has(key) and not want.keys().any(func(k: Variant) -> bool: return have.has(k) and is_same(have[k], have[key])):
				bad.append("%s[%s]: zbędny wpis" % [cache, key])
	for hull: Array in got["hull"].values():              # inaczej ułożyłaby je dopiero pierwsza śmierć na mapie
		if not SkinHull._flats.any(func(f: SkinHull.Flat) -> bool: return is_same(f.hull, hull)):
			bad.append("otoczka bez zwartych tablic")
	var seen := ModelData._seen.values()
	_check(seen == [""] and bad.is_empty(), "%s: model z pliku ma te same dane %s%s" % [name, "pliku nie czytał" if seen.is_empty() else str(seen), bad])

var _first := {}                                 ## „pamięć[klucz]” → [model, wartość], u którego była pierwsza

## Dwa modele z tym samym kluczem muszą mieć te same dane: drugi dostaje to, co odłożył pierwszy, a który jest pierwszy, zależy od tego, czyj
## plik wątek wczyta wcześniej. Mimiki w sześciu strojach miały wspólny klucz podeszew i kroku, więc kobieta biegała krokiem mężczyzny.
func _shared(name: String, rows: Array) -> void:
	var bad := []
	_os = OS.get_name()
	for row: Array in rows:
		var key := "%s[%s]" % [row[0], row[1]]
		var was: Array = _first.get_or_add(key, [name, row[2]])
		if was[0] != name and not _alike(was[1], row[2]):
			bad.append("%s inne niż u %s" % [key, was[0]])
	_check(bad.is_empty(), "%s: wspólny klucz z innym modelem to te same dane %s" % [name, bad])

## Wróg, któremu ze SPEC zostały tylko pola z odcisku. Każde inne może się zmienić bez nowego wypieku, więc danych zmieniać nie może.
class Narrow extends "res://scripts/enemy3d.gd":
	func _open_pins() -> void:
		var cut := {}
		for key: String in _spec:
			if key in ModelData.SPEC_KEYS or key == "death_blade":
				cut[key] = _spec[key]
			elif key == "wounds":
				cut[key] = {}
				for part: String in _spec[key]:
					if part in ModelData.WOUND_KEYS:
						cut[key][part] = _spec[key][part]
		_spec = cut
		super()

	func _prepare_materials(veiled: bool) -> void:
		if data_role(kind) != "":                          # shader wroga bez pól wyglądu się nie skompiluje, a danych nie liczy; u postaci zaznacza też, że to człowiek
			super(veiled)

func _narrow(name: String, target: Array, made: Dictionary) -> void:
	_os = OS.get_name()
	ModelData.on = false
	var e := Narrow.new()
	e.model_path = target[0] if target[1] != "" else ""
	e.setup(target[2], Enemy3D.veiled_kind(target[2]))
	ModelData.on = true
	var got := {}
	for row: Array in ModelData.rows_of(ModelData.caches(e.skin_caches())):
		got["%s[%s]" % [row[0], row[1]]] = row[2]
	e.free()
	Bake.forget()
	var bad := []                                          # czego przycięty nie liczy (pysk, klipy chodu), o to nikt go nie zapytał; różnić się nie może nic
	for row: Array in made["rows"]:
		var key := "%s[%s]" % [row[0], row[1]]
		if got.has(key) and not _alike(got[key], row[2]):
			bad.append(key)
	_check(bad.is_empty() and not got.is_empty(), "%s: pola SPEC spoza odcisku nie zmieniają danych %s" % [name, bad])

## Wszystkie pamięci danych; same słowniki, bo `forget` je czyści, a wartości zostają.
func _memory() -> Dictionary:
	var c := Corpse3D.new()
	var all := ModelData.caches(c.skin_caches())
	c.free()
	all.merge(Char3D.skin_caches())
	for name: String in all:
		all[name] = (all[name] as Dictionary).duplicate()
	return all

func _same(a: Variant, b: Variant) -> bool:
	if a is Object or b is Object:
		return _alike(a, b)
	if a is Array and b is Array and a.any(func(v: Variant) -> bool: return v is Object or v is Dictionary):      # zestawy dłoni trzymają SkinHull.Flat
		return a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return _same(a[i], b[i]))
	if a is Dictionary and b is Dictionary and a.values().any(func(v: Variant) -> bool: return v is Object or v is Array and v.any(func(w: Variant) -> bool: return w is Object)):
		return a.size() == b.size() and a.keys().all(func(k: Variant) -> bool: return b.has(k) and _same(a[k], b[k]))
	return _alike(a, b)

func _alike(a: Variant, b: Variant) -> bool:
	if a is SkinHull.Flat and b is SkinHull.Flat:
		return _alike([a.hull, a._first, a._slot, a._at, a._bones, a._pose.size()], [b.hull, b._first, b._slot, b._at, b._bones, b._pose.size()])
	return Bake.compare({"print": {}, "rows": [["", "", a]], "os": _os}, {"print": {}, "rows": [["", "", b]]}) == ""

var _os := ""                                    ## system, na którym powstał plik: na innym porównanie dopuszcza inne zaokrąglenie

# ---------------------------------------------------------------- odcisk

func _print_rules(target: Array) -> void:
	var made := Bake.take(root, target)
	var good: Dictionary = made["print"]
	_check(ModelData.differs(good, good.duplicate(true)) == "", "odcisk tego samego modelu pasuje")
	_check((good["pliki"] as Dictionary).values().all(func(sum: String) -> bool: return sum.length() == 32), "odcisk zna sumy plików GLB")
	var near := good.duplicate(true)
	near["spoczynek"][3] = (near["spoczynek"][3] as Transform3D).translated(Vector3.ONE * 1e-7)
	_check(near["spoczynek"][3] != good["spoczynek"][3] and ModelData.differs(near, good) == "", "zaokrąglenie położenia kości nie unieważnia pliku")
	var packed := good.duplicate(true)
	packed["pliki"] = {}
	_check(ModelData.differs(good, packed) == "", "zbudowana gra nie zna sum plików i bierze plik")
	var edits := {
		"suma GLB": func(p: Dictionary) -> void: p["pliki"][target[0]] = "0".repeat(32),
		"wierzchołki siatki": func(p: Dictionary) -> void: p["siatki"][0][2] += 1,
		"nazwa kości": func(p: Dictionary) -> void: p["kości"][2] += "x",
		"rodzic kości": func(p: Dictionary) -> void: p["rodzice i wiązania"][2] += 1,
		"spoczynek kości": func(p: Dictionary) -> void: p["spoczynek"][3] = (p["spoczynek"][3] as Transform3D).translated(Vector3.UP * 0.002),
		"obrys siatki": func(p: Dictionary) -> void: p["obrysy"][0] = (p["obrysy"][0] as AABB).grow(0.002),
		"pole SPEC": func(p: Dictionary) -> void: p["SPEC"]["fit"] = 0.123,
		"tabela klipów": func(p: Dictionary) -> void: p["klipy"]["nowy"] = {},
	}
	for what: String in edits:
		var other := good.duplicate(true)
		(edits[what] as Callable).call(other)
		_check(ModelData.differs(good, other) != "", "inny model: %s" % what)

## Zły plik (inny model, stary zapis, brak) nie trafia do modelu: gra liczy z siatki.
func _wrong_file(target: Array) -> void:
	var file := ModelData.file_of(target[0], target[1])
	var made := Bake.take(root, target)
	var full := _memory()
	_os = OS.get_name()                                    # oba egzemplarze liczy ten sam komputer
	for what: String in ["inny model", "stary zapis", "uszkodzony", "brak pliku"]:
		Bake.forget()
		var other: Dictionary = made["print"].duplicate(true)      # stary i uszkodzony są od tego modelu, więc sam odcisk ich nie zatrzyma
		if what == "inny model":
			other["siatki"][0][2] += 1
		var rows := var_to_bytes([["soles", full["soles"].keys()[0], ["nie ten model"]]])
		var res := Resource.new()
		res.set_meta("format", ModelData.FORMAT - int(what == "stary zapis"))
		res.set_meta("os", OS.get_name())
		res.set_meta("print", var_to_bytes(other))
		res.set_meta("rows", rows if what != "uszkodzony" else rows.slice(0, rows.size() / 2))
		res.set_meta("things", [])
		var job := ModelData.Decode.new(res if what != "brak pliku" else null)
		job.run()
		ModelData._held[file] = job                   # tak samo podaje plik wątek
		Bake.build(root, target)
		var got := _memory()
		_check(ModelData._seen.get(file, "") != "" and full.keys().all(func(c: String) -> bool:
			return full[c].keys() == got[c].keys() and full[c].keys().all(func(k: Variant) -> bool: return _same(full[c][k], got[c][k]))),
			"%s: gra liczy z siatki (%s)" % [what, ModelData._seen.get(file, "przyjęty")])

# ---------------------------------------------------------------- wczytywanie w tle

## Rozpakowanie, które wątek kończy dopiero na znak.
class Slow extends ModelData.Decode:
	var go := Semaphore.new()
	var ran := false

	func run() -> void:
		go.wait()
		super()
		ran = true

func _threads(target: Array) -> void:
	var file := ModelData.file_of(target[0], target[1])
	Bake.forget()
	ModelData.ask(target[0], target[1])
	ModelData.ask(target[0], target[1])                   # drugie zlecenie tego samego nic nie dokłada
	var n := 0
	while not ModelData.is_ready(target[0], target[1]) and n < 6000:
		n += 1
		await process_frame
	_check(n < 6000 and ModelData._asked.is_empty() and ModelData._held.has(file), "wątek wczytał model z danymi (%d klatek)" % n)
	Bake.build(root, target)
	_check(ModelData._seen.get(file) == "" and not ModelData._held.has(file), "model wziął dane od wątku")
	_check(ModelData.is_ready(target[0], target[1]) and ModelData._asked.is_empty(), "drugi egzemplarz nie czeka na plik")
	ModelData._held[target[0]] = load(target[0])           # jak scena od wątku, której żaden model jeszcze nie wziął
	ModelData.ask(target[0], target[1])
	ModelData.let_go()
	_check(ModelData._held.has(target[0]), "model, o który ktoś właśnie pyta, zostaje w pamięci")
	for i in ModelData.KEEP + 1:
		await process_frame
	ModelData.let_go()
	_check(ModelData._held.is_empty(), "po zejściu planszy nic nie trzyma scen modeli")
	_check(ModelData.is_ready("res://art/enemy3d/nie_ma.glb"), "brak modelu nie zatrzymuje budowy")
	var broken := "user://model_data_test.res"
	FileAccess.open(broken, FileAccess.WRITE).store_string("to nie jest zasób")
	while not ModelData.is_ready(broken):
		await process_frame
	ResourceSaver.save(Resource.new(), broken)
	_check(load(broken) != null, "po nieudanym wczytaniu w tle zwykły `load` czyta plik jeszcze raz")
	DirAccess.remove_absolute(broken)
	var slow := Slow.new(null)
	slow.task = BgWork.run(slow.run)
	while BgWork._line.has(slow.task):                     # aż wątek zacznie: niezaczętą pracę `drain` porzuca
		await process_frame
	ModelData._held["wolny"] = slow
	ModelData.let_go()
	_check(ModelData._held.has("wolny"), "niechcianych danych nie wyrzuca, póki wątek je rozpakowuje")
	slow.go.post()
	ModelData.drain()
	_check(slow.ran, "zamknięcie widoku czeka na rozpakowanie")
	Bake.forget()
	var paths := []
	for t: Array in Bake.targets():
		ModelData.ask(t[0], t[1])
		paths += [t[0], ModelData.file_of(t[0], t[1])]
	ModelData.let_go()                                     # wątek jeszcze czyta: nic nie czeka i nic nie ginie
	ModelData.drain()
	var left := paths.filter(func(p: String) -> bool: return BgWork.status(p) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	_check(ModelData._asked.is_empty() and ModelData._held.is_empty() and left.is_empty() and BgWork._line.is_empty(),
			"zamknięcie widoku porzuca wszystkie zlecenia %s" % [left])
