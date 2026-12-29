extends Node
## Dobór grafiki do karty przy pierwszym uruchomieniu gry (bez zapisanych ustawień). Karta rysuje na pierwszym obrazie (boot.gd) małą scenę
## odniesienia, a z jej czasu wynika koszt misji przy każdym ustawieniu (`mission_ms`) i najładniejsze, które się zmieści (`pick`). Nazwa karty
## nic by nie dała, bo lista nigdy nie jest pełna, a sterownik mówi o karcie tylko tyle, czy jest zintegrowana.
##
## Obraz się przy tym nie zatrzymuje: scena rysuje się po kilka razy między zwykłymi klatkami, gdy wątek wczytuje scenę główną. Raz na klatkę to za
## mało. Karta bez pracy schodzi na niskie zegary (RTX 3080: 210 MHz zamiast 1900, scena trwa kilka razy dłużej) i przy lekkiej pracy na nich
## zostaje, więc mocna wyglądałaby na słabą. Przy WORK_MS pracy na klatkę pełne zegary są po 0,3–1 s.
##
## Zegary, inny program na karcie i potoki jeszcze w kompilacji tylko wydłużają czas, więc wynikiem jest najszybszy odcinek pomiaru (`best`).

const BgWork := preload("res://scripts/bg_work.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const RunMark := preload("res://scripts/run_mark.gd")

const SIZE := Vector2i(1280, 720)      ## obraz odniesienia, niezależnie od okna i ekranu
const WORK_MS := 11.0                  ## tyle ma pracować karta w jednej klatce: ok. 65% klatki przy 60 Hz
## Rysowań w jednej klatce. Więcej nic nie daje: bardzo szybką kartę ogranicza już procesor. Mniej nie wolno: czas pierwszego rysowania po zwykłej
## klatce, a bywa że i drugiego, obejmuje czekanie na odświeżenie ekranu (do 16 ms). Przy jednym na klatkę każdy odczyt był taki, więc pętla przy
## jednym zostawała i zimny RTX 3080 w czterech startach na sześć wyglądał na kartę dziesięć razy wolniejszą.
const DRAWS_MIN := 3
const DRAWS_MAX := 16
const WINDOW := 20                     ## pomiarów w jednym odcinku
## Z odcinka liczy się drugi najszybszy odczyt. Gdy inna gra zajmuje całą kartę, prawdziwy jest co kilkunasty: reszta czeka na jej obrazy i trwa
## dziesiątki razy dłużej. Przy dolnych 20% RTX 3080 dostawał wtedy LOW.
const LOW_PART := 0.05
## Od tylu ms wyniku nie ma: całą kartę zajął inny program i żaden odczyt nie jest prawdziwy. Karta naprawdę tak wolna (70 razy wolniejsza od
## RTX 3080) nie uciągnie gry nawet na LOW.
const LOST_MS := 100.0
## Ile trwa rysowanie: co najmniej tyle, bo karta wchodzi na pełne zegary schodkami, razem do ok. 1 s, a dłużej (do MAX_MS), dopóki scena główna i tak
## się wczytuje. Na nowym komputerze szybsze wersje potoków dochodzą po sekundzie, na wolnym procesorze po kilku.
const MIN_MS := 2500
const MAX_MS := 8000
const HOLD_MS := 8000                  ## tyle najwyżej czeka na wynik gotowa scena główna (`holds`)
## Leży na dysku tylko w trakcie pomiaru, a gra, która mierzy, trzyma go otwarty. Zastany bez właściciela znaczy, że poprzedni pomiar skończył się awarią
## (sterownik, reset karty; `_crashed`). Bez tego gra, która przed końcem pomiaru nie zapisuje ustawień, mierzyłaby od nowa i padała przy każdym starcie.
const MARK := "user://gpu_probe.tmp"
const DONE := " done"                   ## dopisek na końcu pomiaru, gdyby znacznika nie dało się skasować (antywirus właśnie go czyta)

## Ustawienia od najładniejszego do najtańszego: [jakość efektów (Settings.quality_idx), skala renderu]. Ostatnie dostaje każda słabsza karta.
const LADDER := [[2, 1.0], [2, 0.85], [1, 1.0], [1, 0.85], [1, 0.75], [0, 1.0]]
## Ile pracuje karta nad klatką w największej walce (12 obudzonych wrogów, trzy flary) w najdroższym miejscu kampanii, w krotnościach sceny
## odniesienia, dla LOW, MEDIUM i HIGH: [stały koszt, na megapiksel ekranu, na megapiksel ekranu × skala renderu²]. Zmierzone 2026-12-29 na
## RTX 3080 (scena odniesienia 1,41 ms) na 1.1, 1.2, 1.3 i w kryjówce, od 1080p do 4K; dopasowanie myli się najwyżej o 4%. Po przebudowie map,
## świateł albo widoku 3D trzeba powtórzyć: `python tools/gfx_fit.py KATALOG`, ostatni wiersz wydruku to nowe COST.
const COST := [[1.55, 0.33, 0.0], [1.98, 0.19, 0.36], [2.13, 0.44, 0.65]]
## To samo dla lasu pod menu (menu_forest.gd) z pełnymi sosnami i cieniami: w 1080p kosztuje więcej niż misja. Skala renderu jest tu skalą jego obrazu.
const MENU_COST := [3.85, 0.0, 0.98]
## Klatka przy 60 Hz: V-Sync jest domyślnie włączony, więc każde przekroczenie widać jako szarpnięcie. Zapas na walkę jest już w COST, bez niej
## to samo miejsce zajmuje kartę na 12–14 ms.
const BUDGET_MS := 16.6

signal measured(ref_ms: float)         ## ms sceny odniesienia; 0 — nie udało się zmierzyć

static var slow := 1.0                 ## dev: karta udaje tyle razy wolniejszą (scripts/dev/dev_gpu.gd)
static var screen := Vector2i.ZERO     ## dev: … a ekran ten rozmiar
static var verbose := false            ## dev: przebieg pomiaru w dzienniku silnika
static var fake := false               ## test: pierwszy obraz mierzy też bez karty, a odczyty podkłada test

## Wątek: materiał sceny i jego potoki. Rusza dopiero w drugiej klatce. Na nowym komputerze pierwsza czeka na shadery tła i tytułu, które kompiluje ta
## sama pula wątków, więc razem z nim stała na czterech wątkach procesora 0,9 s zamiast 0,5, a na dwóch 4 s.
var _job: BgWork.Job
var _frames := 0
var _vp: SubViewport
var _lamps: Array[OmniLight3D] = []
var _ms := PackedFloat32Array()        ## kolejne odczyty (ms)
var _at := PackedInt32Array()          ## … i ich chwile (ms od pierwszego rysowania)
var _t0 := 0
var _asked := 0                        ## od kiedy czeka na wynik scena główna
var _over := false
var _hold: FileAccess                  ## znacznik otwarty przez cały pomiar

## Czy grafikę dobiera się tu z pomiaru. Gdzie nie, zostaje stała reguła (Settings.first_run_graphics).
static func works() -> bool:
	return fake or RenderingServer.get_rendering_device() != null and measurable(RenderingServer.get_video_adapter_type(), RenderingServer.get_current_rendering_method())

static func measurable(adapter: int, method: String) -> bool:
	return method == "forward_plus" and not adapter in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU] and not _crashed()

## Czy poprzedni pomiar skończył się awarią. Znacznik gry, która jeszcze działa, tego nie znaczy: to druga gra na tym komputerze. Ta mierzy wtedy sama,
## bo tamtą gracz może zamknąć, zanim zapisze wynik. Czy właściciel żyje, poznaje się jak w run_mark.gd: Windows nie pozwala skasować otwartego
## pliku, a na Linuksie rozstrzyga numer procesu.
static func _crashed() -> bool:
	var f := FileAccess.open(MARK, FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f.close()
	if text.ends_with(DONE) or RunMark.alive(text.to_int()) or DirAccess.remove_absolute(MARK) != OK:
		return false
	FileAccess.open(MARK, FileAccess.WRITE)                  # wraca na miejsce: obowiązuje do pierwszego zapisu ustawień
	return true

## Przewidywany czas karty na klatkę (ms) w największej walce w najdroższym miejscu misji, gdy scenę odniesienia robi ona w `ref_ms`, a obraz ma
## `px` pikseli.
static func mission_ms(ref_ms: float, quality: int, scale: float, px: Vector2i) -> float:
	return _cost(COST[quality], ref_ms, scale, px)

static func menu_ms(ref_ms: float, scale: float, px: Vector2i) -> float:
	return _cost(MENU_COST, ref_ms, scale, px)

static func _cost(c: Array, ref_ms: float, scale: float, px: Vector2i) -> float:
	return ref_ms * (c[0] + px.x * px.y / 1000000.0 * (c[1] + c[2] * scale * scale))

## Najładniejsze ustawienie z LADDER, które na ekranie `px` mieści się w BUDGET_MS. Puste — pomiar nic nie powiedział.
static func pick(ref_ms: float, px: Vector2i) -> Array:
	if not is_finite(ref_ms) or ref_ms <= 0.0:
		return []
	if px.x <= 0 or px.y <= 0:                               # system nie podał rozmiaru ekranu
		px = Vector2i(1920, 1080)
	for step: Array in LADDER:
		if mission_ms(ref_ms, step[0], step[1], px) <= BUDGET_MS:
			return step
	return LADDER[-1]

func _ready() -> void:
	_hold = FileAccess.open(MARK, FileAccess.WRITE)
	if _hold != null:
		_hold.store_string(str(OS.get_process_id()))
		_hold.flush()

func _exit_tree() -> void:
	unmark()

## Pomiar skończony albo przerwany przez gracza (boot.gd: `Audio.quitting`): następnym razem wolno mierzyć.
func unmark() -> void:
	if _hold != null:
		_hold.store_string(DONE)
		_hold = null
		DirAccess.remove_absolute(MARK)

func _process(_delta: float) -> void:
	_frames += 1
	if _vp == null:
		if _frames == 2:                                      # pierwszy obraz gry już stoi
			_job = BgWork.run(Callable(get_script(), "_prepare"))
		elif _frames > 2 and BgWork.done(_job):
			_build(BgWork.finish(_job))
		return
	_burst()
	var t := Time.get_ticks_msec() - _t0
	if t >= MAX_MS or t >= MIN_MS and (_ms.is_empty() or _asked > 0 and _ms.size() >= WINDOW):      # pusto: sterownik nie podaje czasu karty
		_finish()

## Scena główna jest gotowa: czy ma jeszcze poczekać na wynik.
func holds() -> bool:
	if _asked == 0:
		_asked = Time.get_ticks_msec()
	if not _over and Time.get_ticks_msec() - _asked > HOLD_MS:
		_finish()
	return not _over

## Kilka rysowań samej sceny odniesienia, bez okna i bez czekania na ekran. Potem klatka idzie zwykłym torem.
func _burst() -> void:
	var rid := _vp.get_viewport_rid()
	var window := get_viewport().get_viewport_rid()
	if _t0 == 0:
		_t0 = Time.get_ticks_msec()
	RenderingServer.viewport_set_update_mode(window, RenderingServer.VIEWPORT_UPDATE_DISABLED)
	RenderingServer.viewport_set_update_mode(rid, RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	var one := best(_ms.slice(-6)) if _ms.size() >= 6 else WORK_MS / 2.0
	for i in clampi(ceili(WORK_MS / maxf(one, 0.1)), DRAWS_MIN, DRAWS_MAX):
		for l in _lamps:                                      # lampa, która stoi, nie rysuje cieni od nowa
			RenderingServer.instance_set_transform(l.get_instance(), l.transform.translated(Vector3(0.0, 0.02 * sin(_ms.size() * 0.7), 0.0)))
		RenderingServer.force_sync()                          # zlecenia wątku, który wczytuje scenę główną
		RenderingServer.force_draw(false)
		var ms := RenderingServer.viewport_get_measured_render_time_gpu(rid)      # sprzed dwóch rysowań; 0 — jeszcze nic
		if ms > 0.0:
			_ms.append(ms)
			_at.append(Time.get_ticks_msec() - _t0)
	RenderingServer.viewport_set_update_mode(rid, RenderingServer.VIEWPORT_UPDATE_DISABLED)
	RenderingServer.viewport_set_update_mode(window, RenderingServer.VIEWPORT_UPDATE_WHEN_VISIBLE)

## Widok znika dopiero razem z tym węzłem, czyli w klatce, w której powstaje scena główna: zwolnienie jego pamięci na karcie trwa 0,1–0,2 s.
func _finish() -> void:
	_over = true
	set_process(false)
	unmark()
	if verbose:
		for i in range(0, _ms.size(), WINDOW):
			print("[GPU] %4d ms: %.3f" % [_at[i], best(_ms.slice(i, i + WINDOW))])
	var ref := best(_ms)
	measured.emit(ref * slow if ref < LOST_MS else 0.0)

## Najszybszy odcinek: najmniejszy z drugich odczytów kolejnych WINDOW pomiarów (niepełny na końcu się nie liczy, chyba że jest jedyny).
static func best(ms: PackedFloat32Array) -> float:
	var out := INF
	for from in range(0, maxi(ms.size() - WINDOW + 1, 1), WINDOW):
		var part := ms.slice(from, from + WINDOW)
		part.sort()
		if not part.is_empty():
			out = minf(out, part[int(LOW_PART * part.size())])
	return out if is_finite(out) else 0.0

# ---------------------------------------------------------------- scena odniesienia

## W wątku: materiał i jego potoki (siatka utworzona z materiałem zleca wszystkie i czeka na nie, pipe_queue.gd). Ten sam wariant mają stal
## i drewno w lesie pod menu (range_dress.gd), więc na nowym komputerze ta kompilacja się nie marnuje. SPIR-V najpierw osobno: inaczej na
## materiał czekałby główny wątek na końcu klatki.
static func _prepare() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.normal_enabled = true
	m.ao_enabled = true
	m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.inspect_native_shader_code()
	m.albedo_texture = _noise(1)
	m.normal_texture = _noise(2)
	m.ao_texture = _noise(3)
	m.roughness_texture = m.ao_texture
	m.metallic_texture = m.ao_texture
	RenderingServer.free_rid(RenderingServer.mesh_create_from_surfaces([PipeWarm.blank(PipeWarm.PLAIN).merged({"material": m.get_rid()})]))
	return m

static func _noise(sd: int) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = sd
	var img := n.get_seamless_image(512, 512)
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Trzysta kul przed ścianą, cztery lampy z cieniami, księżyc, mgła wolumetryczna, zaciemnienie styków, poświata i MSAA 2×: to samo i w podobnych
## proporcjach, z czego składa się obraz misji, więc stosunek ich czasów trzyma się na każdych zegarach i kartach. Sama próba tekstur albo samych
## obliczeń rozjeżdżała się z misją o 30%. Treść jest stała: po zmianie choćby jednej lampy trzeba od nowa zmierzyć `COST`.
func _build(mat: StandardMaterial3D) -> void:
	PipeWarm.slim(mat)
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.02)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.1, 0.1, 0.15)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.ssao_enabled = true
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.03
	env.volumetric_fog_length = 30.0
	var cam := Camera3D.new()
	cam.fov = 40.0
	cam.position = Vector3(0.0, 1.0, 9.0)
	cam.environment = env
	_vp.add_child(cam)
	var rng := RandomNumberGenerator.new()
	rng.seed = 87
	var ball := SphereMesh.new()
	ball.radial_segments = 16
	ball.rings = 8
	var pile := MultiMesh.new()
	pile.transform_format = MultiMesh.TRANSFORM_3D
	pile.mesh = ball
	pile.instance_count = 300
	for i in pile.instance_count:
		var size := Basis().scaled(Vector3.ONE * rng.randf_range(0.5, 1.6))
		pile.set_instance_transform(i, Transform3D(size, Vector3(rng.randf_range(-7.0, 7.0), rng.randf_range(-3.5, 4.5), rng.randf_range(-6.0, 1.0))))
	var balls := MultiMeshInstance3D.new()
	balls.multimesh = pile
	balls.material_override = mat
	_vp.add_child(balls)
	var wall := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(40.0, 30.0, 0.5)
	wall.mesh = slab
	wall.position.z = -7.0
	wall.material_override = mat
	_vp.add_child(wall)
	for i in 4:
		var l := OmniLight3D.new()
		l.position = Vector3(-5.0 + 3.0 * i, 1.5 + i % 2, 3.0)
		l.omni_range = 9.0
		l.light_energy = 3.0
		l.shadow_enabled = true
		_vp.add_child(l)
		_lamps.append(l)
	var moon := DirectionalLight3D.new()
	moon.basis = Basis.looking_at(Vector3(-0.4, -0.7, -0.5), Vector3.UP)
	moon.light_energy = 0.3
	moon.shadow_enabled = true
	_vp.add_child(moon)
	add_child(_vp)
	RenderingServer.viewport_set_measure_render_time(_vp.get_viewport_rid(), true)
