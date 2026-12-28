extends RefCounted
## Dane skóry modeli z pliku obok modelu (`wolek.glb` → `wolek_data.res`, postacie osobno na każdą rolę: `male_scav_player_data.res`): otoczka,
## podeszwy, próbki ran, zestawy dłoni i głowy, przeliczone klipy. Pierwszy egzemplarz każdego modelu liczył je z siatki w GDScripcie: 0,1–0,6 s
## na rodzaj pod planszą, a w środku misji przestój, gdy ktoś dołączył albo zjawił się nowy rodzaj.
##
## Plik nie zastępuje liczenia, tylko napełnia te same pamięci statyczne (`Enemy3D.skin_caches`, `Char3D.skin_caches`, `SkinHull`, `CharClips`),
## zanim model o nie zapyta (`prime`). Robi go `tools/bake_model_data.gd`: buduje model bez pliku i zapisuje to, co się w pamięciach znalazło,
## więc dane w pliku i z siatki są te same (pilnuje `tools/test_model_data.gd`). Bez pliku albo z plikiem od innego modelu (`print_of`) gra liczy
## jak dawniej i ostrzega w dzienniku.
##
## Wczytywanie z wyprzedzeniem (`ask`, `is_ready`): model i jego dane czyta wątek zasobów, a budowa czeka na nie bez zatrzymywania klatki.

const SkinHull := preload("res://scripts/skin_hull.gd")
const CharClips := preload("res://scripts/char_clips.gd")

const FORMAT := 1                            ## zmiana znaczenia danych w pliku: stare pliki przestają pasować
const BAKE := "godot --headless --path prototype -s tools/bake_model_data.gd"
## Pola SPEC, od których zależą dane; reszta (chód, światło, dźwięk) nie unieważnia pliku. Nowe pole czytane przy liczeniu danych dopisz tutaj.
## „pack” to wymiary stroju gracza (char3d.gd PACK_FIT).
const SPEC_KEYS := ["model", "fit", "fit_mesh", "scale", "human", "quad", "crawler", "body_motion", "deform", "rig", "hull", "tail", "grip", "duck", "chain_uv",
	"eye_bone", "eye_off", "death_floor", "hears", "lie_clip", "pack"]
const WOUND_KEYS := ["plates", "flexed", "skinned", "step", "skip", "skip_ball", "face", "spare", "apart"]
## Tablice siatki w danych ran: do pliku nie idą, bo zajmują kilka razy więcej niż reszta, a z siatki to jeden odczyt (enemy3d.gd `_wound_data`).
const MESH_KEYS := ["rest", "uv", "bones", "weights", "tri_idx", "ats"]

static var on := true                        ## fałsz: zawsze licz z siatki (wypiek i testy)
static var taking := false                   ## wypiek: `prime` niczego nie czyta, tylko zapamiętuje w `prints` odcisk modelu
static var prints := {}                      ## plik → odcisk (`taking`)
static var _seen := {}                       ## plik → "" (dane w pamięci) albo powód, dla którego gra liczy z siatki

## Plik danych modelu `model` w roli `role` ("" — wróg, który ma własny model).
static func file_of(model: String, role := "") -> String:
	return model.get_basename() + ("_" + role if role != "" else "") + "_data.res"

## Pamięci modelu: nazwa w pliku → słownik; `own` to pamięci skryptu, który go buduje (`skin_caches`). Otoczki przed resztą, bo zestawy dłoni
## wskazują ich próbki.
static func caches(own: Dictionary) -> Dictionary:
	var out := {"hull": SkinHull._cache, "mains": SkinHull._mains, "libs": CharClips._libs, "means": CharClips._means}
	out.merge(own)
	return out

## Napełnia pamięci `own` i wspólne danymi modelu `model` (raz na sesję). `node`, `sk` — egzemplarz prosto z pliku, przed zmianami w siatkach.
## `spec` — wpis SPEC wroga (gracz: pusty), `clips` — zestawy klipów, które model przelicza. Pamięć już pełna zostaje.
static func prime(model: String, role: String, node: Node, sk: Skeleton3D, spec: Dictionary, clips: Array, own: Dictionary) -> void:
	var file := file_of(model, role)
	if taking:
		prints[file] = print_of(model, node, sk, spec, clips)
		return
	if not on or _seen.has(file):
		return
	var data := read(file)
	var why := "brak pliku" if data.is_empty() else differs(data["print"], print_of(model, node, sk, spec, clips))
	_seen[file] = why
	if why != "":
		push_warning("dane skóry %s: %s. Liczę z siatki; odśwież: %s" % [file, why, BAKE])
		return
	var to := caches(own)
	CharClips._override("")
	if not (CharClips._over as Dictionary).is_empty():        # `--clipfile`: inny plik klipu niż przy wypieku
		to.erase("libs")
		to.erase("means")
	fill(data["rows"], to, role + model if String(spec.get("model", "")) == model else "", role)

## Dane z pliku: {"print": odcisk, "rows": [[pamięć, klucz, wartość], …], "os": system wypieku}; {} — nie ma pliku albo jest zły.
static func read(file: String) -> Dictionary:
	var job: Decode = _held.get(file)
	_held.erase(file)
	if job != null:
		job.finish()
	else:
		if not ResourceLoader.exists(file):
			return {}
		job = Decode.new(load(file))
		job.run()
	return job.data

## Zapisuje dane modelu (`tools/bake_model_data.gd`).
static func write(file: String, print_now: Dictionary, rows: Array) -> Error:
	var res := Resource.new()
	var things := []                                     # klipy to zasoby: idą obok, resztę Godot rozpakowuje z bajtów kilka razy szybciej niż z zasobu
	var plain := []
	for row: Array in rows:
		(things if row[2] is Object else plain).append(row)
	res.set_meta("format", FORMAT)
	res.set_meta("os", OS.get_name())
	res.set_meta("print", var_to_bytes(print_now))
	res.set_meta("rows", var_to_bytes(plain))
	res.set_meta("things", things)
	return ResourceSaver.save(res, file, ResourceSaver.FLAG_COMPRESS)

## Rozpakowanie jednego pliku; z `ask` w wątku roboczym, bo kilkadziesiąt tysięcy małych tablic to do 40 ms.
class Decode:
	var res: Resource
	var data := {}
	var task := -1

	func _init(file: Resource) -> void:
		res = file

	func run() -> void:
		if res == null or int(res.get_meta("format", 0)) != FORMAT:
			return
		var was: Variant = bytes_to_var(res.get_meta("print"))
		var rows: Variant = bytes_to_var(res.get_meta("rows"))
		if was is Dictionary and rows is Array:
			data = {"print": was, "rows": rows + (res.get_meta("things") as Array), "os": res.get_meta("os")}

	func done() -> bool:
		if task >= 0 and WorkerThreadPool.is_task_completed(task):
			finish()
		return task < 0

	func finish() -> void:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
		task = -1

# ---------------------------------------------------------------- odcisk modelu

## Po czym poznać, że dane są od tego modelu: siatki (liczba wierzchołków, indeksów, format, kształty), kości, ich spoczynek i wiązania skóry,
## pola SPEC i tabele klipów, a przy grze ze źródeł także suma pliku GLB sprzed importu — sama zmiana położenia wierzchołków niczego innego tu
## nie rusza. Bez odczytu tablic siatki, bo w oknie idą z karty graficznej.
static func print_of(model: String, node: Node, sk: Skeleton3D, spec: Dictionary, clips: Array) -> Dictionary:
	var names := PackedStringArray([sk.name])
	var links := PackedInt32Array()
	var poses: Array[Transform3D] = [sk.transform]
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
		links.append(sk.get_bone_parent(i))
		poses.append(sk.get_bone_rest(i))
	var meshes := []
	var boxes: Array[AABB] = []
	var skins := []
	for mi: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh as ArrayMesh
		if mesh == null:
			continue
		var row := [String(mi.name), mesh.get_blend_shape_count()]
		for s in mesh.get_surface_count():
			row.append_array([mesh.surface_get_array_len(s), mesh.surface_get_array_index_len(s), mesh.surface_get_format(s)])
		boxes.append(mesh.get_aabb())
		poses.append(mi.transform)
		if mi.skin != null:
			if not skins.has(mi.skin):
				skins.append(mi.skin)
				for b in mi.skin.get_bind_count():
					names.append(mi.skin.get_bind_name(b))
					links.append(mi.skin.get_bind_bone(b))
					poses.append(mi.skin.get_bind_pose(b))
			row.append(skins.find(mi.skin))
		meshes.append(row)
	var part := {}
	for key: String in SPEC_KEYS:
		if spec.has(key):
			part[key] = spec[key]
	for key: String in WOUND_KEYS:
		if (spec.get("wounds", {}) as Dictionary).has(key):
			part["wounds." + key] = spec["wounds"][key]
	if spec.has("death_blade"):
		part["blade"] = [spec["death_blade"].get("surface"), (spec["death_blade"] as Dictionary).has("rest_lean")]
	var tables := {}
	var sums := {}
	var files := [CharClips.FLAT_REF]                         # klipy, z których są dane; samo odniesienie stóp niczego nie daje
	if spec.has("lie_clip"):
		files.append(spec["lie_clip"])
	for set_name: String in clips:
		tables[set_name] = CharClips.SETS[set_name]
		files += (tables[set_name] as Dictionary).values().map(func(c: Dictionary) -> String: return c["file"])
	if OS.has_feature("editor"):
		sums[model] = _source_sum(model)
		if spec.has("hull"):                                 # otoczka z osobnego pliku tekstowego (Rzeźnik); końce wierszy zależą od systemu
			sums[spec["hull"]] = FileAccess.get_file_as_string(spec["hull"]).replace("\r\n", "\n").md5_text()
		for file: String in (files if files.size() > 1 else []):
			if not sums.has(CharClips.DIR + file + ".glb"):
				sums[CharClips.DIR + file + ".glb"] = _source_sum(CharClips.DIR + file + ".glb")
	return {"siatki": meshes, "kości": names, "rodzice i wiązania": links, "spoczynek": poses, "obrysy": boxes, "SPEC": part, "klipy": tables, "pliki": sums}

## Suma md5 pliku źródłowego zapisana przy imporcie; w zbudowanej grze jej nie ma.
static func _source_sum(path: String) -> String:
	var file := "res://.godot/imported/%s-%s.md5" % [path.get_file(), path.md5_text()]
	return FileAccess.get_file_as_string(file).get_slice("source_md5=\"", 1).get_slice("\"", 0) if FileAccess.file_exists(file) else ""

## Czym różni się odcisk `was` z pliku od `now`; "" — niczym. Położenia z tolerancją (import na innym systemie zaokrągla inaczej), reszta co do znaku.
static func differs(was: Dictionary, now: Dictionary) -> String:
	for key: String in now:
		if was.get(key) == now[key]:
			continue
		var a: Variant = was.get(key)
		var b: Variant = now[key]
		match key:
			"pliki":
				for path: String in b:                       # wypiek i gra mogą nie znać sumy (brak importu, zbudowana gra)
					if String(b[path]) != "" and String((a as Dictionary).get(path, b[path])) != String(b[path]):
						return "%s zmieniony po wypieku danych" % path
				continue
			"spoczynek", "obrysy":
				if a is Array and a.size() == b.size() and range(a.size()).all(func(i: int) -> bool: return a[i].is_equal_approx(b[i])):
					continue
		return "dane od innego modelu (%s)" % key
	return ""

# ---------------------------------------------------------------- wiersze: pamięć ↔ plik

## Zawartość pamięci jako wiersze pliku. Próbka otoczki wroga jest w kilku pamięciach naraz, więc zestawy dłoni zapisują jej numer, a zwarte
## tablice (SkinHull.Flat) układa `fill`: 2 ms na model, w pliku zajęłyby tyle co sama otoczka.
static func rows_of(from: Dictionary) -> Array:
	var out := []
	for name: String in from:
		for key: Variant in from[name]:
			var v: Variant = from[name][key]
			match name:
				"clips":
					v = _clips_out(v, SkinHull._cache[key])
				"wounds":
					v = _wounds_out(v)
				"fits":
					v = _fits_out(v)
			out.append([name, key, v])
	return out

## `own` → `bare`: domyślny model wroga zbudowany bez podanej ścieżki (enemy3d.gd `model_path`) ma w pamięciach krótszy klucz do tych samych danych.
static func fill(rows: Array, to: Dictionary, own := "", bare := "") -> void:
	for row: Array in rows:
		if row[0] == "fits" and to.has("fits"):                # pomiary stroju: czego brakuje, bo część mogła powstać wcześniej
			(to["fits"].get_or_add(row[1], {}) as Dictionary).merge(_fits_in(row[2]))
			continue
		if not to.has(row[0]) or to[row[0]].has(row[1]):
			continue
		var cache: Dictionary = to[row[0]]
		cache[row[1]] = _clips_in(row[2], SkinHull._cache[row[1]]) if row[0] == "clips" else row[2]
		if row[0] == "hull":
			SkinHull.flat(row[2])
		if own != "" and String(row[1]).begins_with(own):
			cache[bare + String(row[1]).trim_prefix(own)] = cache[row[1]]

static func _clips_out(v: Array, hull: Array) -> Array:
	var where := func(samples: Array) -> PackedInt32Array:
		return PackedInt32Array(samples.map(func(s: Array) -> int: return hull.find_custom(func(h: Array) -> bool: return is_same(h, s))))
	var sets := {}
	for g: String in v[0]:
		sets[g] = where.call(v[0][g])
	var palms := {}
	for side: String in v[2]:
		palms[side] = where.call(v[2][side])
	return [sets, v[1], palms, PackedStringArray(v[3].keys()), v[4]]

static func _clips_in(v: Array, hull: Array) -> Array:
	var pick := func(ids: PackedInt32Array) -> Array:
		return Array(ids).map(func(i: int) -> Array: return hull[i])
	var sets := {}
	for g: String in v[0]:
		sets[g] = pick.call(v[0][g])
	var palms := {}
	for side: String in v[2]:
		palms[side] = pick.call(v[2][side])
	var flats := {}
	for g: String in v[3]:
		flats[g] = SkinHull.Flat.new(sets[g] if sets.has(g) else palms[g.trim_prefix("palm")])
	return [sets, v[1], palms, flats, v[4]]

## Pomiary stroju (char3d.gd FITS). Otoczka powalonego to [próbki, ich zwarta postać, główne kości].
static func _fits_out(v: Dictionary) -> Dictionary:
	var out := v.duplicate()
	if out.has("hull"):
		out["hull"] = [v["hull"][0], v["hull"][2]]
	return out

static func _fits_in(v: Dictionary) -> Dictionary:
	var out := v.duplicate()
	if out.has("hull"):
		out["hull"] = [v["hull"][0], SkinHull.Flat.new(v["hull"][0]), v["hull"][1]]
	return out

static func _wounds_out(v: Dictionary) -> Dictionary:
	var out := v.duplicate()
	var late := []
	for key: String in MESH_KEYS:
		if out.erase(key):
			late.append(key)
	out["late"] = late
	return out

# ---------------------------------------------------------------- wczytywanie z wyprzedzeniem

const KEEP := 30                             ## klatek bez pytania, po których w grze wypada to, czego żaden model nie wziął
static var _wanted := {}                     ## plik → klatka ostatniego pytania
static var _asked := {}                      ## plik → true: wątek zasobów go czyta
static var _held := {}                       ## plik → to, co czeka na model: scena (`load` dostaje ją od razu, póki ktoś ją trzyma) albo Decode

## Zleca wczytanie modelu i jego danych w tle. Bez skutku, gdy już są albo są w drodze.
static func ask(model: String, role := "") -> void:
	for path: String in [model, file_of(model, role)]:
		_wanted[path] = Engine.get_process_frames()
		if _asked.has(path) or _held.has(path) or _seen.has(path) or ResourceLoader.has_cached(path) or not ResourceLoader.exists(path):
			continue
		if ResourceLoader.load_threaded_request(path) == OK:
			_asked[path] = true

## Czy budowa modelu może wziąć go od razu. Nie wolno prosić o plik, który wątek jeszcze czyta: w oknie wątek czeka na potoki materiałów,
## a główny czekałby razem z nim. Nieudane zlecenie: prawda, zwykły `load` powie, co się stało.
static func is_ready(model: String, role := "") -> bool:
	ask(model, role)
	var file := file_of(model, role)
	for path: String in [model, file]:
		if _asked.has(path):
			if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				return false
			_take(path)
	return not _held.has(file) or (_held[file] as Decode).done()

## Czy wątek właśnie czyta model albo jego dane, ktokolwiek o nie poprosił (`ask`, look_prep.gd przez `GunModel`).
static func loading(model: String, role := "") -> bool:
	return [model, file_of(model, role)].any(func(path: String) -> bool:
		return ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS)

## Odbiera skończone zlecenie. Nieudane też: nieodebrane zostaje w silniku i każdy późniejszy `load` dostałby je zamiast nowej próby.
static func _take(path: String) -> void:
	_asked.erase(path)
	var res := ResourceLoader.load_threaded_get(path)
	if res is PackedScene:
		_held[path] = res
	elif res != null:
		var job := Decode.new(res)
		job.task = WorkerThreadPool.add_task(job.run)
		_held[path] = job

## Co klatkę w grze: modele, które stoją na mapie, trzymają same siebie, a niechciane od KEEP klatek wypadają z pamięci. Tego, co wątek jeszcze
## czyta, nie zatrzymuje.
static func let_go() -> void:
	if _asked.is_empty() and _held.is_empty():
		return
	for path: String in _asked.keys():
		if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_take(path)
	for path: String in _held.keys():
		if Engine.get_process_frames() - int(_wanted.get(path, -KEEP)) >= KEEP and (not _held[path] is Decode or (_held[path] as Decode).done()):
			_held.erase(path)

## Widok się zamyka: odbiera wszystko i czeka na wątki. Nieodebrane zlecenie zostaje w ResourceLoaderze i wycieka przy wyjściu (jak `GunModel.drain`).
static func drain() -> void:
	for path: String in _asked.keys():
		_take(path)
	for path: String in _held:
		if _held[path] is Decode:
			(_held[path] as Decode).finish()
	_held.clear()
	_wanted.clear()
