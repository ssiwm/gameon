extends RefCounted
## Zmiana stroju postaci bez przestoju (szafka w Kryjówce, kolega przy szafce, dołączający z innym wyglądem). `Char3D.set_look` wczytuje model,
## mierzy dłonie i punkty ubrania z siatek i przelicza klipy na nowy szkielet: pierwszy raz 450–800 ms, każdy następny ponad 100 ms, bo model
## poprzedniego stroju wypadał z pamięci. Tu to samo dzieje się wcześniej: modele stroju i dodatków oraz teksturę twarzy wczytuje wątek
## zasobów, siatki czyta główny wątek po jednej na klatkę, resztę liczy wątek roboczy. Do tego czasu postać zostaje w poprzednim wyglądzie.

const Char3D := preload("res://scripts/char3d.gd")
const CharClips := preload("res://scripts/char_clips.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Look := preload("res://scripts/look.gd")
const FORGET := 30                           ## klatek bez pytania, po których model niezałożonego stroju wypada z pamięci

static var _jobs := {}                       ## nazwa modelu → Measure w toku
static var _faces := {}                      ## tekstura twarzy → Texture2D albo null (wczytuje się)
static var _asked := {}                      ## ścieżka modelu albo tekstury → klatka ostatniego pytania

## Ubiera `c` w wygląd `code` (look.gd): strój, twarz, kolor i dodatki naraz. Wołać co klatkę; false — strój się wczytuje, na postaci
## zostaje poprzedni.
static func dress(c: Char3D, code: int) -> bool:
	var who := Char3D.char_name_for(Look.gender_id(code), Look.outfit_id(code))
	var face := clampi(Look.face_of(code), 0, Look.FACES.size() - 1)
	var head := clampi(Look.head_of(code), 0, Look.HEADS.size() - 1)
	var back := clampi(Look.back_of(code), 0, Look.BACKS.size() - 1)
	var changed: bool = who != c._char_name or face != c._face_id or head != c._head_acc or back != c._back_acc
	if changed and not is_ready(code):
		return false
	c.set_look(who)
	c.set_palette(Look.palette_of(code))
	c.set_face(face)
	c.set_accessories(head, back)
	if changed:
		_forget()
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
	if not Char3D.is_measured(who):
		if not _jobs.has(who):
			_jobs[who] = Measure.new(who, GunModel.scene(path))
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

## Oddaje modele i twarze strojów, które ktoś tylko przejrzał. Założone trzyma postać, a ostatnio pytane zostają: podgląd w szafce i postać
## w świecie zakładają ten sam strój w różnych chwilach.
static func _forget() -> void:
	for who: String in _jobs.keys():
		var job: Measure = _jobs[who]
		if Engine.get_process_frames() - int(_asked[Char3D.look_path(who)]) >= FORGET and job.resting():
			job.drop()
			_jobs.erase(who)
	for path: String in _asked.keys():
		if Engine.get_process_frames() - int(_asked[path]) < FORGET:
			continue
		if _faces.get(path) != null:
			_faces.erase(path)
		elif GunModel._scenes.has(path):
			GunModel._scenes.erase(path)
		else:
			continue                                                # jeszcze się wczytuje
		_asked.erase(path)

## Kończy prace w tle przed zamknięciem widoku (view3d.gd, jak `GunModel.drain`).
static func drain() -> void:
	for who in _jobs:
		(_jobs[who] as Measure).drop()
	_jobs.clear()
	for path in _faces:
		if _faces[path] == null:
			ResourceLoader.load_threaded_get(path)
	_faces.clear()

## Pomiary jednego stroju, które `set_look` weźmie potem z pamięci Char3D.
class Measure:
	var who := ""
	var scene: Node
	var sk: Skeleton3D
	var todo: Array = []                         ## siatki do odczytania
	var read := {}                               ## siatka → tablice jej powierzchni
	var srcs := {}
	var task := -1
	var hands := {}
	var braid: Array = []
	var clips: Array = []
	var _frame := -1

	func _init(char_name: String, model: PackedScene) -> void:
		who = char_name
		scene = model.instantiate()
		sk = scene.find_child("Skeleton3D", true, false)
		if sk == null:
			return
		Char3D.pin_stray_roots(sk)
		todo = Char3D.measured_meshes(sk, scene, who)
		srcs = CharClips.sources()

	## Krok na klatkę, ile by razy w niej wołać: odczyt siatki czeka na kartę graficzną, więc idzie po jednej. true — pomiary są w pamięci.
	func step() -> bool:
		if sk == null:                                            # model bez szkieletu: `set_look` sam go odrzuci
			drop()
			return true
		if _frame == Engine.get_process_frames():
			return false
		_frame = Engine.get_process_frames()
		if not todo.is_empty():
			var mesh: Mesh = todo.pop_back()
			read[mesh] = range(mesh.get_surface_count()).map(func(s: int) -> Array: return mesh.surface_get_arrays(s))
		elif task < 0:
			task = WorkerThreadPool.add_task(_measure)
		elif WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1
			Char3D.keep_measured(who, hands, braid)
			CharClips.store("player|" + who, clips)
			drop()
			return true
		return false

	func _measure() -> void:
		hands = Char3D.hands_of(sk, scene, read)
		if Char3D.BRAID_FIT.has(who):
			braid = Char3D.braid_cloths_of(sk, read)
		clips = CharClips.library(sk, srcs)

	func resting() -> bool:
		return task < 0 or WorkerThreadPool.is_task_completed(task)

	func drop() -> void:
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1
		if scene != null:
			scene.free()
		scene = null
		sk = null
