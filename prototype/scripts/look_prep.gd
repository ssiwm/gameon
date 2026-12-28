extends RefCounted
## Zmiana stroju postaci bez przestoju (szafka w Kryjówce, kolega przy szafce, dołączający z innym wyglądem). Strój zakładany na miejscu
## (`Char3D.set_look` i pierwsza poza) wczytuje model, mierzy go (`Char3D.FITS`), przelicza klipy na nowy szkielet i mierzy ich krok:
## 400–580 ms w jednej klatce za pierwszym razem i ok. 120 ms za każdym następnym, bo model poprzedniego stroju wypadał z pamięci.
## Tu to samo dzieje się wcześniej: modele stroju i dodatków oraz teksturę twarzy wczytuje wątek zasobów, pomiary, klipy i kroki są w pliku
## obok modelu (model_data.gd), a zmierzony strój składa się schowany przy noszonym, krok na klatkę (`Char3D.prepare_look`). Do tego czasu
## postać zostaje w poprzednim wyglądzie, a klatka założenia trwa tyle co sąsiednie. Czego w pliku nie ma, liczy `Measure`: siatki czyta
## i kroki mierzy główny wątek po STEP_MS na klatkę, resztę wątki robocze.

const Char3D := preload("res://scripts/char3d.gd")
const CharClips := preload("res://scripts/char_clips.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Look := preload("res://scripts/look.gd")
const ModelData := preload("res://scripts/model_data.gd")
const FORGET := 30                           ## klatek bez pytania, po których model niezałożonego stroju wypada z pamięci
const STEP_MS := 3.0                         ## ms na klatkę: praca `Measure` na głównym wątku (zawsze co najmniej jedna siatka albo jeden krok)

static var _jobs := {}                       ## nazwa modelu → Measure w toku
static var _faces := {}                      ## tekstura twarzy → Texture2D albo null (wczytuje się)
static var _asked := {}                      ## ścieżka modelu albo tekstury → klatka ostatniego pytania
static var _tidied := -1                     ## klatka założenia stroju albo ostatniego `_forget` po nim; −1 — nic do oddania

## Ubiera `c` w wygląd `code` (look.gd): strój, twarz, kolor i dodatki naraz. Wołać co klatkę; false — strój się wczytuje, na postaci
## zostaje poprzedni.
static func dress(c: Char3D, code: int) -> bool:
	var who := Char3D.char_name_for(Look.gender_id(code), Look.outfit_id(code))
	var face := clampi(Look.face_of(code), 0, Look.FACES.size() - 1)
	var head := clampi(Look.head_of(code), 0, Look.HEADS.size() - 1)
	var back := clampi(Look.back_of(code), 0, Look.BACKS.size() - 1)
	var changed: bool = who != c._char_name or face != c._face_id or head != c._head_acc or back != c._back_acc
	if changed and not (is_ready(code) and c.prepare_look(who, head, back)):
		return false
	c.set_look(who, face, head, back)
	c.set_palette(Look.palette_of(code))
	c.set_face(face)
	c.set_accessories(head, back)
	var now := Engine.get_process_frames()
	if changed:
		_tidied = now
	elif _tidied < now and (_tidied >= 0 or not _jobs.is_empty()):
		_tidied = now if _forget() else -1
	return true

## Wygląd `code` da się założyć bez czekania. Jeśli nie, posuwa przygotowanie o krok.
static func is_ready(code: int) -> bool:
	var who := Char3D.char_name_for(Look.gender_id(code), Look.outfit_id(code))
	var skin := Char3D.face_path(who, clampi(Look.face_of(code), 0, Look.FACES.size() - 1))
	var ok := skin == "" or _skin_ready(skin)
	for extra: String in [Look.head_model_path(Look.head_of(code)), Look.back_model_path(Look.back_of(code))]:
		if extra != "":
			_asked[extra] = Engine.get_process_frames()
			ok = GunModel.is_ready(extra) and ok
	var path := Char3D.look_path(who)
	if path == "":
		return ok
	_asked[path] = Engine.get_process_frames()
	if not GunModel.is_ready(path):
		return false
	if _jobs.has(who) or not Char3D.is_measured(who):            # ostatni pomiar też domyka praca, inaczej jej scena zostałaby w drzewie
		if not _jobs.has(who):
			if ModelData.is_ready(path, "player"):
				_jobs[who] = Measure.new(who, GunModel.scene(path))      # egzemplarz modelu i dane z pliku to praca na całą klatkę
			return false
		if not (_jobs[who] as Measure).step():
			return false
		_jobs.erase(who)
	return ok

static func _skin_ready(path: String) -> bool:
	_asked[path] = Engine.get_process_frames()
	if not _faces.has(path):
		_faces[path] = null if ResourceLoader.load_threaded_request(path) == OK else load(path)
	if _faces[path] == null:
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		_faces[path] = ResourceLoader.load_threaded_get(path)
	return true

## Oddaje jeden model albo twarz stroju, który ktoś tylko przejrzał; false — nie ma już czego. Założone trzyma postać, a ostatnio pytane
## zostają: podgląd w szafce i postać w świecie zakładają ten sam strój w różnych chwilach.
static func _forget() -> bool:
	var old := func(path: String) -> bool: return Engine.get_process_frames() - int(_asked[path]) >= FORGET
	for who: String in _jobs.keys():
		if old.call(Char3D.look_path(who)):
			if (_jobs[who] as Measure).resting():                 # inaczej jeszcze liczy: wróci tu w następnej klatce
				(_jobs[who] as Measure).drop()
				_jobs.erase(who)
			return true
	for path: String in _asked.keys():
		if old.call(path) and (_faces.get(path) != null or GunModel._scenes.has(path)):      # inaczej jeszcze się wczytuje
			_faces.erase(path)
			GunModel._scenes.erase(path)
			_asked.erase(path)
			return true
	return false

## Kończy prace w tle przed zamknięciem widoku (view3d.gd, jak `GunModel.drain`).
static func drain() -> void:
	for who in _jobs:
		(_jobs[who] as Measure).drop()
	_jobs.clear()
	for path in _faces:
		if _faces[path] == null:
			ResourceLoader.load_threaded_get(path)
	_faces.clear()

## Pomiary jednego stroju, które postać weźmie potem z pamięci Char3D i CharClips.
class Measure:
	var who := ""
	var scene: Node
	var sk: Skeleton3D
	var todo: Array = []                         ## siatki do odczytania
	var read := {}                               ## siatka → tablice jej powierzchni
	var fits := {}                               ## brakujące pomiary z Char3D.FITS → wynik
	var srcs := {}                               ## klipy do przeliczenia (CharClips.sources); puste — już są
	var clips: Array = []
	var gaits: Array = []                        ## mieszanki klipów, których krok trzeba jeszcze zmierzyć
	var tree: AnimationTree
	var task := -1                               ## grupa dwóch zadań `_measure`
	var kept := false                            ## `_measure` skończone i odłożone; zostały kroki
	var _frame := -1

	func _init(char_name: String, model: PackedScene) -> void:
		who = char_name
		scene = model.instantiate()
		sk = scene.find_child("Skeleton3D", true, false)
		if sk == null:
			return
		Char3D.pin_stray_roots(sk)
		Char3D.prime_look(who, scene, sk)
		if Char3D.is_measured(who):                               # wszystko było w pliku
			scene.free()
			sk = null
			return
		sk.get_bone_global_rest(0)                                # przelicza spoczynek teraz: potem oba zadania tylko go czytają
		for what: String in Char3D.missing_fits(who):
			fits[what] = null
		if not CharClips.is_built(who):
			srcs = CharClips.sources()
		todo = Char3D.measured_meshes(scene)

	## Krok na klatkę, ile by razy w niej wołać. true — pomiary są w pamięci.
	func step() -> bool:
		if sk == null:                                            # wszystko było w pliku albo model bez szkieletu: `set_look` sam go odrzuci
			drop()
			return true
		if _frame == Engine.get_process_frames():
			return false
		_frame = Engine.get_process_frames()
		var until := Time.get_ticks_usec() + int(STEP_MS * 1000.0)
		if task >= 0:
			if WorkerThreadPool.is_group_task_completed(task):
				_keep()
		elif not kept:
			while not todo.is_empty():
				var mesh: Mesh = todo.pop_back()
				read[mesh] = range(mesh.get_surface_count()).map(func(s: int) -> Array: return mesh.surface_get_arrays(s))
				if Time.get_ticks_usec() > until:
					return false
			task = WorkerThreadPool.add_group_task(_measure, 2)
		elif not gaits.is_empty():
			while not gaits.is_empty() and Time.get_ticks_usec() < until:
				Char3D.measure_stride(sk, tree, who, gaits.pop_back())
		else:
			drop()
			return true
		return false

	## 0 — klipy, 1 — pomiary z siatek: trwają podobnie długo i niczego sobie nie zmieniają.
	func _measure(part: int) -> void:
		if part == 1:
			for what: String in fits:
				fits[what] = Char3D.measure(what, sk, scene, who, read)
		elif not srcs.is_empty():
			clips = CharClips.library(sk, srcs)

	func _keep() -> void:
		WorkerThreadPool.wait_for_group_task_completion(task)
		task = -1
		kept = true
		read.clear()
		Char3D.keep_fits(who, fits)
		if not clips.is_empty():
			CharClips.store("player|" + who, clips)
		tree = CharClips.build(sk, who)
		if tree != null:
			for mi in scene.find_children("*", "MeshInstance3D"):      # krok mierzą same kości, a surowe materiały z pliku karta zaczęłaby kompilować
				mi.free()
			sk.get_parent().add_child(tree)
			(scene as Node3D).visible = false
			(Engine.get_main_loop() as SceneTree).root.add_child(scene)      # AnimationTree poza drzewem sceny nie rusza kości
			gaits = Char3D.missing_gaits(who)

	func resting() -> bool:
		return task < 0 or WorkerThreadPool.is_group_task_completed(task)

	func drop() -> void:
		if task >= 0:
			WorkerThreadPool.wait_for_group_task_completion(task)
			task = -1
		if is_instance_valid(scene):
			scene.queue_free()                                    # nie `free`: przy zamykaniu gry korzeń drzewa nie odda dziecka w trakcie własnego zwalniania
		scene = null
		sk = null
