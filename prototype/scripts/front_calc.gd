extends RefCounted
## Liczby pierwszego planu (`front3d.gd`): podłoże przed bryłą, runo, kępki trawy, rekwizyty, sosny, koryto, bagna i pagórki — wszystko,
## z czego `Front3D` składa węzły i siatki, ale bez węzłów i zasobów sceny. Dlatego pod planszą wczytywania liczy to osobny wątek
## (`Front3D.start`), kiedy wątek główny buduje wcześniejsze kroki świata; bez planszy liczy się w tym samym wywołaniu, tą samą drogą.
##
## Obiekt czyta tylko swoje pola (kopie danych mapy), stałe i funkcje statyczne, które liczą z samych argumentów. Do pamięci podręcznych
## i stanu innych skryptów nie sięga: wątek główny zmienia je w tym samym czasie. Kolejność losowań (`rng`) jest częścią wyniku: po niej
## stoją runo, kamienie i kłody na wszystkich mapach. Wynik z wątku i z jednego wywołania porównuje tools/test_front_thread.gd.

const Front3D := preload("res://scripts/front3d.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Liquid3D := preload("res://scripts/liquid3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")

const T := Level3D.T
const FOOT := Front3D.FOOT

## Co sięga w kolumnę (`near`). Większość mapy to kolumny puste: tam nierówność podłoża to sam szum, a kępka nie pyta o pnie i wodę.
const FEET := 1
const MUD := 2
const STREAM := 4
const BOG := 8
const HILL := 16
const FEET_K := 1.25                       ## najdalej pytają o pień rekwizyty (`in_foot`)

# ---------------------------------------------------------------- dane

var key: Array = []                        ## argumenty budowy, dla której to się liczy (`Front3D._take`)
var rows: Array = []
var items: Array = []                      ## elementy pierwszego planu (`Front3D.layout`)
var ground: Array = []:                    ## pasy podłoża (`Front3D._span`)
	set(v):
		ground = v
		_spans = {}
var top := -INF                            ## m: najwyższy y podłoża (`Front3D.SURF_FADE`)
var on_surface := {}                       ## wpisy z przekrojem z podłogą na powierzchni
var feet: Array = []:                      ## Vector2(x, z) elementów lasu — płaskie miejsca podłoża
	set(v):
		feet = v
		_near = {}
var mud: Array = []:                       ## Vector3(x0, x1, y) bagien pod gołym niebem
	set(v):
		mud = v
		_near = {}
var clumps: Array = []                     ## [x, z, rodzaj] kęp roślin na podłożu
var streams: Array = []
var stream_on := true
var bogs: Array = []
var bog_blobs: Array = []                  ## płaty błota każdego bagna (`Wetland3D.mud_spills`)
var hills: Array = []
var only := false                          ## łatka zawału, tryb 2: samo okno `patch_cols`
var split := false                         ## łatka zawału, tryb 1: elementy okna osobno
var patch_cols := {}
var bare := Callable()                     ## skopana ziemia (`Level3D.bare`); tylko w trybie 2, który nie idzie w wątku
var plate_on := true                       ## dev `--nofrontground`: bez podłoża i wszystkiego, co na nim stoi
var grass_on := true                       ## dev `--nograss`
var plants := false                        ## rośliny lasu z modeli stoją na podłożu (`Front3D._world_plants`)
var models := {}                           ## model → [przekształcenie siatki w scenie, jej prostopadłościan po nim]; brak klucza — nie ma modelu
var cards := {}                            ## karty runa, których tekstury są na dysku (gra bez modeli)
var pines: Array = []                      ## sosny: {i — numer elementu, name, seed, y}; po policzeniu „arrays” (powierzchnie siatki)
var surfaces := {}                         ## model sosny → [[tablice siatki, karta igliwia], …]
var floors := {}                           ## podłogi przed przekrojem: materiał → pasy (`Front3D._floor_spans`), po policzeniu tablice siatki
var foot := {}                             ## model sosny → środek nasady i dół korony (`foot_of`)

# ---------------------------------------------------------------- wynik

var plates: Array = []                     ## kawałki płyty: {c0, c1, arrays, hit — w oknie łatki, top, pit — dno dołka}
var cover: Array = [[], []]                ## runo z modeli, [wspólne, w oknie]: [model, kawałek mapy, bufor `MultiMesh`]
var card_xf := {}                          ## runo z kart (bez modeli), `card_win` równolegle, `card_rng` — losowania danych egzemplarza
var card_win := {}
var card_rng: RandomNumberGenerator
var tufts: Array = [[], []]                ## kępki trawy, [wspólne, w oknie]: [kawałek mapy, bufor]
var props: Array = []                      ## kamienie, kłody: {model, name, xf, win}
var bank: Array = [[], []]                 ## rośliny brzegu bagien, jak `cover`
var reeds: Array = []                      ## trzcina (bez modeli ze skanów): [nazwa, przekształcenie]
var ribbons: Array = []                    ## koryto: [numer strumienia, tablice siatki]
var bog_meshes: Array = []                 ## bagna: [numer, tablice siatki]
var hill_meshes: Array = []                ## pagórki: [numer, tablice siatki]
var cover_tops := PackedVector2Array()
var tuft_tops := PackedVector2Array()
var gtop := PackedFloat32Array()           ## wygaszanie miejscowe (`scan`)
var gz0 := PackedFloat32Array()
var gopen: Array = []
var ms := 0.0                              ## czas liczenia

var rng := RandomNumberGenerator.new()
var _halt := Semaphore.new()               ## żeton od wątku głównego: przerwij
var _halted := false
var _noise := FastNoiseLite.new()          ## nierówność płyty
var _patches := FastNoiseLite.new()        ## płaty łanu trawy
var _near := {}                            ## kolumna → flagi FEET … HILL
var _feet_at := {}                         ## kolumna → pnie, które w nią sięgają
var _spans := {}                           ## kolumna → pasy podłoża nad nią, w kolejności `ground`
var _hill_x: Variant = null                ## siatka zbocza pyta wiele razy o to samo x: pamięć `Forest3D.hill_sides`


func _init() -> void:
	_noise.seed = 87
	_noise.frequency = 0.22
	_patches.seed = 11
	_patches.frequency = 0.18


## Woda, bagna i pagórki ustawione dla tej mapy. Kopie: następna mapa podmienia je w swoich skryptach.
func take_world() -> void:
	streams = Liquid3D.streams.duplicate(true)
	stream_on = Liquid3D.front_stream_on()
	Liquid3D.pool_sides_on()                             # flaga dev odczytana, zanim zapyta o nią wątek
	bogs = Wetland3D.bogs.duplicate(true)
	hills = Forest3D.hills.duplicate(true)
	_near = {}


## Wszystko po kolei. Przerwane (`cancel`) kończy się w połowie; wynik jest wtedy do wyrzucenia.
func run() -> void:
	var t0 := Time.get_ticks_usec()
	for f: Callable in steps():
		if stopped():
			return
		f.call()
	ms = (Time.get_ticks_usec() - t0) / 1000.0


## `run` w osobnym wątku.
func work() -> void:
	OS.set_thread_name("front")
	run()


## Części pracy w kolejności losowań: runo, kępki, rekwizyty i brzegi bagien biorą liczby z jednego `rng`.
func steps() -> Array[Callable]:
	var out: Array[Callable] = []
	if not only:
		out.append_array([_run_pines, _run_floors])
	if ground.is_empty() or not plate_on:
		return out
	out.append_array([_run_scan, _run_plates, _run_cover, _run_tufts, _run_props, _run_banks])
	if not only:
		out.append_array([_run_stream, _run_bogs, _run_hills])
	return out


## Węzły stoją: tablice siatek nie są już potrzebne. Podłoże, pnie i modele zostają: pyta o nie jeszcze `Front3D.ground_y` i łatka zawału.
func drop() -> void:
	items = []
	pines = []
	surfaces = {}
	floors = {}
	plates = []
	cover = [[], []]
	tufts = [[], []]
	props = []
	bank = [[], []]
	ribbons = []
	bog_meshes = []
	hill_meshes = []


## Wątek główny: przerwij liczenie (najdłuższa praca bez sprawdzenia to jedna sosna, ok. 0,1 s).
func cancel() -> void:
	_halt.post()


func stopped() -> bool:
	if not _halted:
		_halted = _halt.try_wait()
	return _halted


# ---------------------------------------------------------------- podłoże w punkcie

func near(c: int) -> int:
	var n: int = _near.get(c, -1)
	if n < 0:
		n = _reach(c)
		_near[c] = n
	return n


## Flagi kolumny `c`: zasięgi z zapasem, więc flaga może być na wyrost, a brak flagi znaczy, że wpływ jest dokładnie zerowy.
func _reach(c: int) -> int:
	var xa := float(c) * T - 0.02
	var xb := float(c + 1) * T + 0.02
	var n := 0
	var list: Array[Vector2] = []
	for f: Vector2 in feet:
		if f.x + FOOT.x * FEET_K > xa and f.x - FOOT.x * FEET_K < xb:
			list.append(f)
			n |= FEET
	_feet_at[c] = list
	for m: Vector3 in mud:                                # `mud_k`: 0,6 m wokół plamy i 1,2 m przejścia
		if m.y + 1.8 > xa and m.x - 1.8 < xb:
			n |= MUD
	for st: Dictionary in streams:
		var w := _water(st)
		if w.y + Front3D.STREAM_FLAT.y > xa and w.x - Front3D.STREAM_FLAT.y < xb:
			n |= STREAM
	for b: Dictionary in bogs:                            # `Wetland3D.bog_far`: 1,6 m za brzegiem koryta, falowanie 0,8 m, przejście 0,9 m
		var w := _water(b["st"])
		var xf := float(b["xf"])
		if maxf(w.y, xf) + 3.5 > xa and minf(w.x, xf) - 3.5 < xb:
			n |= BOG
	for hl: Dictionary in hills:
		var k0 := int(hl["c0"]) - Forest3D.HILL_PAD
		if c >= k0 - 1 and c <= k0 + (hl["h"] as PackedFloat32Array).size() + 1:
			n |= HILL
	return n


## Najdalsze x wody strumienia `st` przed bryłą: meandry do 4,2 m od środka (`Liquid3D.front_stream_x`) i najszersze koryto (`front_stream_hw`).
func _water(st: Dictionary) -> Vector2:
	var r := 4.25 + 1.08 * maxf(float(st["hw"]) + 1.4, Liquid3D.FRONT_STREAM_HW)
	return Vector2(float(st["x"]) - r, float(st["x"]) + r)


## y podłoża (m) w punkcie x i z (m przed płaszczyzną gry) albo -INF poza podłożem. `mk`, `bk`, `sd` jak w `bump`.
func ground_y(x: float, z: float, mk := -1.0, bk := -1.0, sd := NAN) -> float:
	for e: PackedFloat64Array in _spans_at(floori(x / T)):
		if x >= e[0] and x <= e[1] and z >= e[2]:
			return e[3] + bump(x, z, e[4], mk, bk, sd) + hill_h(x, z - Level3D.DEPTH_FRONT)
	return -INF


## Pasy nad kolumną `c`: [x od, x do, z od, y gruntu kolumny, początek nierówności].
func _spans_at(c: int) -> Array:
	if _spans.has(c):
		return _spans[c]
	var out: Array = []
	for g: Dictionary in ground:
		var x0 := float(g["x0"]) - 0.01
		var x1 := float(g["x1"]) + 0.01
		if x0 < float(c + 1) * T + 0.001 and x1 > float(c) * T - 0.001:
			var ys: PackedFloat32Array = g["ys"]
			out.append(PackedFloat64Array([x0, x1, float(g["z0"]) - 0.05, ys[clampi(c - int(g["c0"]), 0, ys.size() - 1)], float(g["zb"])]))
	_spans[c] = out
	return out


func span_y(g: Dictionary, x: float) -> float:
	var ys: PackedFloat32Array = g["ys"]
	return ys[clampi(floori(x / T) - int(g["c0"]), 0, ys.size() - 1)]


func span_at(x: float) -> float:
	for g: Dictionary in ground:
		if x >= float(g["x0"]) - 0.01 and x <= float(g["x1"]) + 0.01:
			return span_y(g, x)
	return -INF


## Podłoże równe pod elementem: y pasa (bez nierówności) w x i ±0,6 FOOT.x taki sam.
func level_at(x: float) -> bool:
	var y := span_at(x)
	return y > -INF and absf(span_at(x - FOOT.x * 0.6) - y) < 0.05 and absf(span_at(x + FOOT.x * 0.6) - y) < 0.05


## z przodu bryły (albo płyty podłogi) pod `x` — tam zaczyna się podłoże.
func front_z(x: float) -> float:
	for g: Dictionary in ground:
		if x >= float(g["x0"]) and x < float(g["x1"]):
			return float(g["z0"]) + 0.04
	return Front3D.GROUND_Z[0]


## Nierówność podłoża: zero przy bryle, rośnie ku kamerze; płasko pod elementami lasu (`feet`), na bagnie i w korycie. `mk`, `bk`, `sd`:
## `mud_k`, `bog_k` i `stream_dist` w tym punkcie, gdy wołający już je policzył (kępki) — ujemne / NAN: policz tutaj.
func bump(x: float, z: float, zb: float, mk := -1.0, bk := -1.0, sd := NAN) -> float:
	var amp := clampf((z - zb) * Front3D.GROUND_BUMP.x, 0.0, Front3D.GROUND_BUMP.y)
	if amp <= 0.0:
		return 0.0
	var c := floori(x / T)
	var n := near(c)
	if (n & (FEET | MUD | STREAM | BOG)) == 0:
		return amp * _noise.get_noise_2d(x, z)
	var flat := 1.0
	if n & FEET:
		for f: Vector2 in _feet_at[c]:
			flat = minf(flat, smoothstep(0.75, 1.0, Vector2((x - f.x) / FOOT.x, (z - f.y) / FOOT.y).length()))
	if n & MUD:
		flat = minf(flat, 1.0 - (mk if mk >= 0.0 else mud_k(x, z)))
	if n & BOG:
		flat = minf(flat, 1.0 - (bk if bk >= 0.0 else bog_k(x, z)))
	if n & STREAM:
		flat = minf(flat, smoothstep(Front3D.STREAM_FLAT.x, Front3D.STREAM_FLAT.y, sd if not is_nan(sd) else stream_dist(x, z)))
	return amp * _noise.get_noise_2d(x, z) * flat


## Zbocze pagórka przed schodkami (`Forest3D.hill_h` przed bryłą).
func hill_h(x: float, d: float) -> float:
	if (near(floori(x / T)) & HILL) == 0:
		return 0.0
	return Forest3D.hill_at(hills, x, d, true, _hill_x)


## 1 pod plamą bagna na podłożu (płasko, bez runa), 0 dalej niż ok. 1,2 m od jej obrysu.
func mud_k(x: float, z: float) -> float:
	var k := 0.0
	for m: Vector3 in mud:
		var dx := maxf(m.x - 0.6 - x, x - m.y - 0.6)
		var dz := z - (Wetland3D.MUD_FRONT_Z - 0.6)
		k = maxf(k, 1.0 - smoothstep(0.0, 1.2, maxf(dx, dz)))
	return k


## Odległość (m) od wody koryta przed bryłą (`Liquid3D.front_stream_dist`).
func stream_dist(x: float, z: float) -> float:
	return Liquid3D.stream_dist_of(streams, x, z) if stream_on else INF


## 1 w korycie strumienia przed bryłą (woda i wewnętrzna część mokrego brzegu `Liquid3D.STREAM_BANK_M`), 0 od ok. 1,2 m za linią wody —
## runo dochodzi do zewnętrznej, wygasającej części brzegu wstęgi, jak trawa do brzegu niecki.
func stream_k(x: float, z: float) -> float:
	return 1.0 - smoothstep(0.6, 1.5, stream_dist(x, z))


## 1 w bagnie przy korycie (`Wetland3D.bog_k`) już od jego brzegu — płyta płaska, bez runa i kamieni.
func bog_k(x: float, z: float) -> float:
	if (near(floori(x / T)) & BOG) == 0:
		return 0.0
	return smoothstep(0.0, 0.35, Wetland3D.bog_k_of(bogs, x, z))


## Bagno albo koryto: bez runa, kamieni i kłód.
func wet_k(x: float, z: float) -> float:
	return maxf(wet_nobog_k(x, z), bog_k(x, z))


## `wet_k` bez bagna przy korycie. Pętle runa przed rekwizytami podłoża odrzucają punkt w bagnie dopiero po wszystkich losowaniach:
## ten sam ciąg `rng` co bez bagna, więc kamienie, kłody i płot stoją tam, gdzie do 1.7.638 (odrzucenie przed losowaniem przesuwało
## cały układ płyty, a płot przed brodem 1.1 znikał).
func wet_nobog_k(x: float, z: float) -> float:
	return maxf(mud_k(x, z), stream_k(x, z))


## Skopana ziemia po zawale: bez runa i rekwizytów.
func is_bare(x: float, z: float) -> bool:
	return bare.is_valid() and bool(bare.call(x, z))


func in_foot(x: float, z: float, k := 1.0) -> bool:
	var c := floori(x / T)
	if (near(c) & FEET) == 0:
		return false
	for f: Vector2 in _feet_at[c]:
		if Vector2((x - f.x) / FOOT.x, (z - f.y) / FOOT.y).length() < k:
			return true
	return false


# ---------------------------------------------------------------- łatka zawału

## Punkt x w oknie łatki zawału.
func pwin(x: float) -> bool:
	return patch_cols.has(floori(x / T))


## Odcinek [x0, x1] dotyka okna łatki zawału.
func pwin_range(x0: float, x1: float) -> bool:
	for c in range(floori(x0 / T), floori(x1 / T) + 1):
		if patch_cols.has(c):
			return true
	return false


## [pas, x0, x1], w których losuje się runo i kępki: całe pasy, a w trybie 2 łatki zawału tylko ich części w oknie.
func _parts() -> Array:
	var out: Array = []
	for g: Dictionary in ground:
		if not only:
			out.append([g, float(g["x0"]), float(g["x1"])])
			continue
		var from := out.size()
		for c in range(floori(float(g["x0"]) / T), ceili(float(g["x1"]) / T)):
			if not patch_cols.has(c):
				continue
			var a := maxf(float(c) * T, float(g["x0"]))
			var b := minf(float(c + 1) * T, float(g["x1"]))
			if out.size() > from and absf(float(out[-1][2]) - a) < 0.001:
				out[-1][2] = b
			elif b > a:
				out.append([g, a, b])
	return out


# ---------------------------------------------------------------- sosny

## Siatki sosen ze skanów (PINE_MODELS): powierzchnie modelu przekształcone do elementu, ze stycznymi. Model czyta się raz na mapę.
func _run_pines() -> void:
	for p: Dictionary in pines:
		if stopped():
			return
		var r := RandomNumberGenerator.new()
		r.seed = int(p["seed"])
		r.randi()                                            # wybór modelu: zrobił go już wątek główny (`Front3D._plan`)
		var nm := String(p["name"])
		var m := Front3D.pine_xf(foot_of(nm), float(p["y"]), r) * (models[nm][0] as Transform3D)
		var out: Array = []
		for s: Array in surfaces[nm]:
			var a: Array = (s[0] as Array).duplicate()
			a[Mesh.ARRAY_VERTEX] = m * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			a[Mesh.ARRAY_NORMAL] = Transform3D(m.basis, Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			var st := SurfaceTool.new()
			st.create_from_arrays(a)
			st.generate_tangents()
			out.append(st.commit_to_arrays())
		p["arrays"] = out


## Środek nasady modelu (średnia wierzchołków w najniższych 2% wysokości; skan nie stoi pniem w środku ramki — korona jest
## niesymetryczna) i w `w` dół korony: wysokość, poniżej której leży PINE_CROWN_Q wierzchołków kart z alfą. Jednostki po przekształceniu modelu.
func foot_of(nm: String) -> Vector4:
	if foot.has(nm):
		return foot[nm]
	var local: Transform3D = models[nm][0]
	var lo := INF
	var hi := -INF
	var all: Array = []
	var leaf_y := PackedFloat32Array()
	for s: Array in surfaces[nm]:
		var pts := local * (s[0][Mesh.ARRAY_VERTEX] as PackedVector3Array)
		all.append(pts)
		for w in pts:
			lo = minf(lo, w.y)
			hi = maxf(hi, w.y)
		if bool(s[1]):
			for w in pts:
				leaf_y.append(w.y)
	var sum := Vector3.ZERO
	var n := 0
	var cut := lo + 0.02 * (hi - lo)
	for pts: PackedVector3Array in all:
		for w in pts:
			if w.y <= cut:
				sum += w
				n += 1
	leaf_y.sort()
	var crown: float = leaf_y[int(Front3D.PINE_CROWN_Q * leaf_y.size())] if not leaf_y.is_empty() else lerpf(lo, hi, 0.3)
	var out := Vector4(sum.x / maxf(n, 1), lo, sum.z / maxf(n, 1), crown)
	foot[nm] = out
	return out


# ---------------------------------------------------------------- płyta

## Dane wygaszania miejscowego (`Front3D._ground_marks`): wierzch i przód płyty w kolumnach, ciągi wolnych kafli.
func _run_scan() -> void:
	var pad := Front3D.GMASK_PAD
	var w := (rows[0] as String).length() if not rows.is_empty() else 0
	for g: Dictionary in ground:
		w = maxi(w, int(g["c0"]) + (g["ys"] as PackedFloat32Array).size())
	w += pad * 2
	gtop = PackedFloat32Array()                          # nowe tablice: poprzednie trzyma stan drugiej wersji świata (`Front3D.world_state`)
	gtop.resize(w)
	gtop.fill(-INF)
	gz0 = PackedFloat32Array()
	gz0.resize(w)
	gopen = []
	gopen.resize(w)
	for i in w:
		gopen[i] = PackedFloat32Array()
	for g: Dictionary in ground:
		var ys: PackedFloat32Array = g["ys"]
		for j in ys.size():
			var i := clampi(int(g["c0"]) + j + pad, 0, w - 1)
			if ys[j] > gtop[i]:
				gtop[i] = ys[j]
				gz0[i] = float(g["z0"])
	if rows.is_empty():
		return
	var nrows := rows.size()
	for c in (rows[0] as String).length():
		var runs := PackedFloat32Array()
		var r := 0
		while r < nrows:
			if Level3D.is_solid_ch(Level3D._ch(rows, c, r)):
				r += 1
				continue
			var r0 := r
			while r < nrows and not Level3D.is_solid_ch(Level3D._ch(rows, c, r)):
				r += 1
			runs.append(-float(r0) * T)
			runs.append(-float(r) * T)
		gopen[c + pad] = runs


## Płyta w kawałkach po GROUND_CHUNK kolumn (wygaszanie miejscowe, `Front3D.set_camera_y`).
func _run_plates() -> void:
	plates = []
	for g: Dictionary in ground:
		var ys: PackedFloat32Array = g["ys"]
		var c0 := int(g["c0"])
		var i := 0
		while i < ys.size():
			if stopped():
				return
			var j := mini(i + Front3D.GROUND_CHUNK, ys.size())
			# kawałek w oknie łatki: jego kolumny albo sąsiednie (ściana boku idzie do wierzchu sąsiada) zmienia zawał
			var hit := false
			for c in range(c0 + i - 1, c0 + j + 1):
				hit = hit or patch_cols.has(c)
			if only and not hit:
				i = j
				continue
			var sub := g.duplicate()
			sub["c0"] = c0 + i
			sub["ys"] = ys.slice(i, j)
			if i > 0:
				sub["yl"] = ys[i - 1]                        # sąsiad w pasie: ściana tylko do niższego (dołek), jak w jednej płycie
			if j < ys.size():
				sub["yr"] = ys[j]
			var ytop := -INF
			var pit := 0
			for y in (sub["ys"] as PackedFloat32Array):
				ytop = maxf(ytop, y)
				if y < float(g["base"]) - 0.01:
					pit = 1                                  # dno dołka przed szybem (`Front3D._span` zszedł pod wiersz pasa)
			plates.append({"c0": c0 + i, "c1": c0 + j - 1, "arrays": plate_arrays([sub]), "hit": hit, "top": ytop, "pit": pit})
			i = j


## Podłogi tuneli i sal przed płytą przekroju: płaskie, jedna siatka na materiał.
func _run_floors() -> void:
	for k: String in floors:
		floors[k] = plate_arrays(floors[k])


## Siatka płyty z pasów (`Front3D._span`): wierzch od z0 do GROUND_Z[-1] z nierównością, osobno w każdej kolumnie (dwa odcinki na kolumnę),
## pionowe ściany na granicy kolumn o różnym gruncie (dołek przed szybem), przód i boki pasa w dół o "drop". Tablice bez indeksów.
func plate_arrays(spans: Array) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	for g: Dictionary in spans:
		var ys: PackedFloat32Array = g["ys"]
		var c0 := int(g["c0"])
		var drop := Vector3(0.0, -float(g["drop"]), 0.0)
		var zs := PackedFloat32Array([float(g["z0"])])        # pas lasu: od przodu bryły; przed budynkiem i w tunelu: od SHELL_Z
		for z: float in Front3D.GROUND_Z:
			if z > float(g["z0"]) + 0.3:
				zs.append(z)
		var nz := zs.size()
		var zb: float = g["zb"]
		var last: Array = []                                 # przekrój prawego brzegu poprzedniej kolumny
		for ci in ys.size():
			var y: float = ys[ci]
			var xa := float(c0 + ci) * T
			var xs: Array[float] = [xa, xa + T * 0.5, xa + T]
			var cut: Array = []                              # przekroje kolumny w `xs`
			for i in 3:
				cut.append(last if i == 0 and not last.is_empty() and float(last[2]) == xa else _section(xs[i], zs, zb))
			last = cut[2]
			for j in nz - 1:                                 # wierzch: zgodnie z ruchem wskazówek zegara patrząc z góry (przód ściany w Godocie)
				for i in 2:
					var p: Array = cut[i]
					var q: Array = cut[i + 1]
					var ph: PackedFloat64Array = p[0]
					var qh: PackedFloat64Array = q[0]
					var pn: PackedVector3Array = p[1]
					var qn: PackedVector3Array = q[1]
					var a := Vector3(xs[i], y + ph[j], zs[j])
					var b := Vector3(xs[i + 1], y + qh[j], zs[j])
					var c := Vector3(xs[i], y + ph[j + 1], zs[j + 1])
					var d := Vector3(xs[i + 1], y + qh[j + 1], zs[j + 1])
					v.append(a); v.append(b); v.append(c)
					v.append(b); v.append(d); v.append(c)
					n.append(pn[j]); n.append(qn[j]); n.append(pn[j + 1])
					n.append(qn[j]); n.append(qn[j + 1]); n.append(pn[j + 1])
			for i in 2:                                      # przód kolumny (ku kamerze)
				var a := Vector3(xs[i], y + (cut[i][0] as PackedFloat64Array)[nz - 1], zs[nz - 1])
				var b := Vector3(xs[i + 1], y + (cut[i + 1][0] as PackedFloat64Array)[nz - 1], zs[nz - 1])
				_tri(v, n, a, b, a + drop, Vector3.BACK)
				_tri(v, n, b, b + drop, a + drop, Vector3.BACK)
			# boki kolumny: na końcu pasa w dół o "drop", przy niższej sąsiedniej kolumnie (dołek) pionowa ściana do jej wierzchu
			for side in 2:
				# kolumna poza pasem: sąsiedni kawałek płyty ("yl", "yr") albo koniec pasa (-INF)
				var yn := float(g.get("yl", -INF)) if side == 0 else float(g.get("yr", -INF))
				if side == 0 and ci > 0:
					yn = ys[ci - 1]
				elif side == 1 and ci + 1 < ys.size():
					yn = ys[ci + 1]
				var edge := yn == -INF
				if not edge and yn >= y - 0.001:
					continue
				var x := xs[side * 2]
				var h: PackedFloat64Array = cut[side * 2][0]
				for j in nz - 1:
					var a := Vector3(x, y + h[j], zs[j])
					var b := Vector3(x, y + h[j + 1], zs[j + 1])
					var a2 := a + drop if edge else Vector3(x, yn + h[j], zs[j])
					var b2 := b + drop if edge else Vector3(x, yn + h[j + 1], zs[j + 1])
					if side == 0:
						_tri(v, n, a, b, a2, Vector3.LEFT)
						_tri(v, n, b, b2, a2, Vector3.LEFT)
					else:
						_tri(v, n, a, a2, b, Vector3.RIGHT)
						_tri(v, n, b, a2, b2, Vector3.RIGHT)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	return arr


static func _tri(v: PackedVector3Array, n: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, nrm: Vector3) -> void:
	v.append(a); v.append(b); v.append(c)
	n.append(nrm); n.append(nrm); n.append(nrm)


## Przekrój płyty w `x`: [wysokość nad gruntem kolumny, normalna] w rzędach `zs` i samo `x`. Pierwszy rząd leży 4 cm za przodem bryły,
## GROUND_LIFT nad jej wierzchem — płyta 2 cm niżej odsłaniała 2 cm nieoświetlonego przodu bryły (ciemna linia między planami, uwaga z gry
## 2026-11-09). Normalna z samej nierówności (bez skoku między kolumnami): kolumny o tym samym gruncie łączą się w cieniowaniu bez szwu.
func _section(x: float, zs: PackedFloat32Array, zb: float) -> Array:
	var nz := zs.size()
	var h := PackedFloat64Array()
	h.resize(nz)
	h[0] = Front3D.GROUND_LIFT
	for j in range(1, nz):
		h[j] = bump(x, zs[j], zb)
	var nrm := PackedVector3Array()
	nrm.resize(nz)
	nrm[0] = Vector3.UP
	var e := 0.25
	for j in range(1, nz):
		var jm := maxi(j - 1, 1)
		var jp := mini(j + 1, nz - 1)
		var dydx := (bump(x + e, zs[j], zb) - bump(x - e, zs[j], zb)) / (2.0 * e)
		var dydz := (h[jp] - h[jm]) / maxf(zs[jp] - zs[jm], 0.01)
		nrm[j] = Vector3(-dydx, 1.0, -dydz).normalized()
	return [h, nrm, x]


# ---------------------------------------------------------------- runo i kępki

## Runo na podłożu (karty trawy i paproci jak na bryle, wyższe dalej od bryły — rzut i tak leży poniżej linii podłogi). Bez niego w miejscach
## pod elementami (`feet`): element pierwszego planu rysuje się nad warstwą świata, więc trawa przed nasadą pnia wyszłaby za nim.
## Łatka zawału: w trybie 1 wszystko, co stoi w oknie, trafia do osobnych list po tych samych losowaniach; w trybie 2 losuje się tylko
## w oknie, z własnym ziarnem.
func _run_cover() -> void:
	rng.seed = 0x6D0F if not only else 0x6D0F ^ 0x2E2
	cover_tops = PackedVector2Array()
	var scans := models.has(String(Front3D.GRASS_MODELS[0]))
	card_xf = {"grass_a": [], "grass_b": [], "fern_a": []}
	card_win = {"grass_a": [], "grass_b": [], "fern_a": []}     # tryb 1: karta w oknie (równolegle do `card_xf`)
	var mxf := {}                                        # model ze skanu → [Transform3D] (runo z modeli; karty tylko bez modeli)
	var mxf_win := {}                                    # tryb 1: runo z modeli w oknie (wersja „przed”)
	var z1: float = Front3D.GROUND_Z[Front3D.GROUND_Z.size() - 4]
	for sp: Array in _parts():
		var g: Dictionary = sp[0]
		var x0: float = sp[1]
		var x1: float = sp[2]
		var zf: float = float(g["z0"]) + 0.04            # przód bryły albo płyty podłogi przekroju
		var z0 := zf + 0.15
		for i in int((x1 - x0) * (Front3D.GROUND_GRASS_M if scans else Front3D.GROUND_GRASS)):
			if i % 64 == 0 and stopped():
				return
			var x := rng.randf_range(x0, x1)
			var z := z0 + (z1 - z0) * pow(rng.randf(), 1.3)
			if in_foot(x, z) or span_y(g, x) < float(g["base"]) - 0.3 or wet_nobog_k(x, z) > 0.55 or is_bare(x, z):
				continue                                     # bez runa na dnie dołka przed szybem i na bagnie
			var bog := bog_k(x, z) > 0.55                    # bagno przy korycie: po losowaniach (`wet_nobog_k`)
			var hmax := 0.3 + 0.12 * (z - zf)
			var fern := z > zf + 1.7 and rng.randf() < 0.22
			var h := minf(rng.randf_range(0.55, 0.95) if fern else rng.randf_range(0.2, 0.42) + 0.03 * (z - zf), hmax)
			var wd := h * (1.5 if fern else rng.randf_range(0.9, 1.3))
			var b := Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)).scaled(Vector3(wd, h, wd))
			var y := ground_y(x, z)
			if scans:
				var names: Array = Front3D.FERN_MODELS if fern else (Front3D.GRASS_MODELS.slice(3) if rng.randf() < 0.7 else Front3D.GRASS_MODELS)   # trawę dają kępki
				var nm := String(names[rng.randi() % names.size()])
				var t := plant_xf(nm, Vector3(x, y, z), h * (0.75 if fern else 1.0), h * 2.4, rng.randf() * TAU)
				if bog:
					continue
				_put(mxf_win if split and pwin(x) else mxf, nm, t)
				cover_tops.append(Vector2(y + h, z))
				continue
			var kind := "fern_a" if fern else ("grass_a" if rng.randf() < 0.6 else "grass_b")
			if bog:
				continue
			var base := y - h * (0.42 if fern else 0.04)
			(card_xf[kind] as Array).append(Transform3D(b, Vector3(x, base, z)))
			(card_win[kind] as Array).append(split and pwin(x))
			cover_tops.append(Vector2(base + h, z))
	if scans:
		_clump_cover(mxf, mxf_win)
	# dane egzemplarzy kart losuje dopiero wątek główny (`Forest3D.undergrowth_cards`): dostaje `rng` z tego miejsca, a tu ciąg idzie dalej
	card_rng = RandomNumberGenerator.new()
	card_rng.seed = rng.seed
	card_rng.state = rng.state
	for k: String in card_xf:
		if cards.has(k):
			for i in (card_xf[k] as Array).size():
				rng.randf()
	cover = [_cover_chunks(mxf), _cover_chunks(mxf_win)]


## Kępy roślin lasu (`clumps`) jako runo z modeli w warstwie świata: naturalna wysokość (CLUMP_PLANTS), przycięta zasadą rzutu
## (z kamery 5,3 m nad podłogą wierzch pod linią stóp: 0,3 + 0,2 m na metr od przodu bryły); paproć obok pnia — z boku, nie przed nim
## (pień w pierwszym planie rysuje się nad warstwą świata).
## Łatka zawału: w trybie 1 roślina w oknie trafia do `mxf_win`, w trybie 2 zostają tylko rośliny w oknie.
func _clump_cover(mxf: Dictionary, mxf_win: Dictionary) -> void:
	for cl: Array in clumps:
		var kind := String(cl[2])
		for grp: Array in Front3D.CLUMP_PLANTS[kind]:
			var names: Array = grp[0]
			var hr: Vector2 = grp[2]
			for n in int(grp[1]):
				var x := float(cl[0])
				var z := float(cl[1])
				if kind == "base":
					x += rng.randf_range(0.8, 1.5) * (-1.0 if rng.randf() < 0.5 else 1.0)
					z += rng.randf_range(-0.2, 0.4)
				else:
					x += rng.randf_range(-0.9, 0.9)
					z += rng.randf_range(-0.45, 0.45)
				var yg := ground_y(x, z)
				if yg == -INF or wet_nobog_k(x, z) > 0.3 or is_bare(x, z):
					continue
				var h := minf(rng.randf_range(hr.x, hr.y), 0.3 + 0.2 * (z - front_z(x)))
				var nm := String(names[rng.randi() % names.size()])
				if not models.has(nm):
					continue
				var rot := rng.randf() * TAU
				if bog_k(x, z) > 0.3 or (only and not pwin(x)):   # bagno przy korycie: po losowaniach (`wet_nobog_k`)
					continue
				_put(mxf_win if split and pwin(x) else mxf, nm, plant_xf(nm, Vector3(x, yg, z), h, h * 2.2, rot))
				cover_tops.append(Vector2(yg + h, z))


static func _put(dst: Dictionary, nm: String, t: Transform3D) -> void:
	if not dst.has(nm):
		dst[nm] = []
	(dst[nm] as Array).append(t)


## Runo z modeli w kawałkach mapy (COVER_CHUNK, odrzucanie poza kadrem): [model, kawałek, bufor `MultiMesh`].
static func _cover_chunks(mxf: Dictionary) -> Array:
	var out: Array = []
	for nm: String in mxf:
		var chunks := {}
		for t: Transform3D in mxf[nm]:
			var c := floori(t.origin.x / Front3D.COVER_CHUNK)
			if not chunks.has(c):
				chunks[c] = []
			(chunks[c] as Array).append(t)
		for c: int in chunks:
			out.append([nm, c, Forest3D.multimesh_buffer(chunks[c])])
	return out


## Przekształcenie egzemplarza rośliny `nm` (jednostki modelu → świat): środek podstawy w `at`, wysokość `h`, szerokość najwyżej `wmax`.
func plant_xf(nm: String, at: Vector3, h: float, wmax: float, ry: float) -> Transform3D:
	var local: Transform3D = models[nm][0]
	var ab: AABB = models[nm][1]
	var s := minf(h / maxf(ab.size.y, 0.001), wmax / maxf(maxf(ab.size.x, ab.size.z), 0.001))
	var b := Basis(Vector3.UP, ry).scaled(Vector3(s, s, s))
	var c := ab.get_center()
	return Transform3D(b, at + Vector3(0.0, -0.03, 0.0) - b * Vector3(c.x, ab.position.y, c.z)) * local


## Kępki trawy na podłożu: kawałki COVER_CHUNK, płaty łanu z szumu (łyse miejsca zostają), wysokość pod zasadą rzutu (`hmax`), rzadziej przy
## płaszczyźnie gry (TUFT_NEAR); bez trawy pod pniami, na bagnie i na dnie dołka przed szybem. Na 1.1 to 77 tys. miejsc, więc o pnie,
## wodę i pagórki pyta się tylko w kolumnach, w które coś sięga (`near`).
func _run_tufts() -> void:
	tuft_tops = PackedVector2Array()
	tufts = [[], []]
	if not grass_on or not models.has(String(Front3D.GRASS_MODELS[0])):
		return
	var z1: float = Front3D.GROUND_Z[Front3D.GROUND_Z.size() - 4]
	var bufs: Array = [{}, {}]                           # [wspólne, w oknie]: kawałek → Buf
	var amp_k := Front3D.GROUND_BUMP.x
	var amp_max := Front3D.GROUND_BUMP.y
	for sp: Array in _parts():
		var g: Dictionary = sp[0]
		var x0: float = sp[1]
		var x1: float = sp[2]
		var zf: float = float(g["z0"]) + 0.04
		var zb: float = g["zb"]
		var ys: PackedFloat32Array = g["ys"]
		var c0 := int(g["c0"])
		var low := float(g["base"]) - 0.3
		var free := PackedByteArray()                       # kolumna bez pni, wody, bagien i pagórków, a podłoże w niej to na pewno ten pas
		free.resize(ys.size())
		for ci in ys.size():
			var over := _spans_at(c0 + ci)
			free[ci] = int(near(c0 + ci) == 0 and over[0][0] == float(g["x0"]) - 0.01 and over[0][1] == float(g["x1"]) + 0.01
				and over[0][2] == float(g["z0"]) - 0.05 and over[0][4] == zb and not bare.is_valid())
		for i in int((x1 - x0) * maxf(z1 - zf, 0.0) * Front3D.TUFTS_M2):
			if i % 256 == 0 and stopped():
				return
			var x := rng.randf_range(x0, x1)
			var z := rng.randf_range(zf + 0.1, z1)
			var want := rng.randf()
			var ci := clampi(floori(x / T) - c0, 0, ys.size() - 1)
			if ys[ci] < low:
				continue
			var n := _patches.get_noise_2d(x, z) * 0.5 + 0.5
			if want > smoothstep(0.05, 0.45, n) * lerpf(0.75, 1.0, clampf((z - zf) / Front3D.TUFT_NEAR, 0.0, 1.0)):
				continue
			var hmax := 0.3 + 0.12 * (z - zf)
			var bog := false
			var h: float
			var y: float
			if free[ci]:
				h = minf(rng.randf_range(Front3D.TUFT_H.x, Front3D.TUFT_H.y) * (0.7 + 0.6 * n), hmax)
				var amp := clampf((z - zb) * amp_k, 0.0, amp_max)
				y = ys[ci] + (amp * _noise.get_noise_2d(x, z) if amp > 0.0 else 0.0) - 0.01
			else:
				if in_foot(x, z, 0.6) or is_bare(x, z):
					continue
				# `wet_nobog_k`, `bog_k` i nierówność w `ground_y` z tych samych składników, liczonych raz
				var mk := mud_k(x, z)
				var sd := stream_dist(x, z)
				if maxf(mk, 1.0 - smoothstep(0.6, 1.5, sd)) > 0.3:
					continue
				var bk := bog_k(x, z)
				bog = bk > 0.3                               # bagno przy korycie: po losowaniach (`wet_nobog_k`)
				h = minf(rng.randf_range(Front3D.TUFT_H.x, Front3D.TUFT_H.y) * (0.7 + 0.6 * n), hmax)
				y = ground_y(x, z, mk, bk, sd) - 0.01
			var wd := maxf(h, Front3D.TUFT_W * rng.randf_range(0.8, 1.2))
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(wd, h, wd))
			var c1 := rng.randf()
			var c2 := clampf(rng.randf() * 1.4 - 0.6, 0.0, 1.0) * 0.8
			if bog:
				continue
			var dst: Dictionary = bufs[1 if split and pwin(x) else 0]
			var at := floori(x / Front3D.COVER_CHUNK)
			var buf: Buf = dst.get(at)
			if buf == null:
				buf = Buf.new()
				dst[at] = buf
			# wiersze macierzy i dane egzemplarza: układ bufora `MultiMesh` (`Forest3D.multimesh_buffer`)
			buf.v.append(Vector4(b.x.x, b.y.x, b.z.x, x))
			buf.v.append(Vector4(b.x.y, b.y.y, b.z.y, y))
			buf.v.append(Vector4(b.x.z, b.y.z, b.z.z, z))
			buf.v.append(Vector4(c1, c2, 0.0, 1.0))
			tuft_tops.append(Vector2(y + h, z))
	for w in 2:
		for at: int in bufs[w]:
			(tufts[w] as Array).append([at, (bufs[w][at] as Buf).v.to_byte_array().to_float32_array()])


## Rosnący bufor `MultiMesh`.
class Buf:
	var v := PackedVector4Array()


# ---------------------------------------------------------------- rekwizyty i brzegi bagien

## Kamienie, pniaki i kłody przed pniami.
func _run_props() -> void:
	props = []
	var k := 0
	for sp: Array in _parts():
		var g: Dictionary = sp[0]
		var x := float(sp[1]) + rng.randf_range(3.0, 9.0)
		while x < float(sp[2]) - 2.0:
			var z := rng.randf_range(maxf(Front3D.PROP_Z.x, float(g["z0"]) + 1.2), Front3D.PROP_Z.y)
			var pname: String = Front3D.GROUND_PROPS[k % Front3D.GROUND_PROPS.size()]
			k += 1
			if models.has(pname) and not in_foot(x, z, FEET_K) and level_at(x) and wet_k(x, z) < 0.05 and not is_bare(x, z):
				var local: Transform3D = models[pname][0]
				var ab: AABB = models[pname][1]
				var big := maxf(maxf(ab.size.x, ab.size.z), 0.001)
				var sz: Vector2 = Front3D.PROP_SIZE.get(pname, Vector2(0.6, 1.2))
				var size := rng.randf_range(sz.x, sz.y)
				var dz := z - Level3D.DEPTH_FRONT
				if stream_dist(x, z) < size * 0.6 + 1.0 or maxf(hill_h(x - size * 0.6, dz), hill_h(x + size * 0.6, dz)) > 0.03:
					# płot, kłoda: cały na suchym, nie końcem w nurcie; nie na zboczu pagórka
					x += rng.randf_range(Front3D.PROP_STEP.x, Front3D.PROP_STEP.y)
					continue
				var s := size / big
				var ry := rng.randf_range(-0.45, 0.45) if pname in Front3D.PROP_ALONG else rng.randf() * TAU
				if pname in Front3D.PROP_ACROSS:
					ry += PI * 0.5                               # model sągu ma polana wzdłuż z — czołem do kamery stał jak słupek
				var b := Basis(Vector3.UP, ry).scaled(Vector3(s, s * (0.7 if pname.begins_with("rock") else 1.0), s))
				var y := ground_y(x, z) - (0.08 if pname in ["tree_log", "trunk_big"] else 0.05) - (b * ab.position).y
				# łatka zawału: rekwizyt, którego podłoże albo sprawdzenie równości (`level_at`) sięga okna, należy do wersji
				var inwin := pwin_range(x - maxf(size * 0.6, FOOT.x * 0.6), x + maxf(size * 0.6, FOOT.x * 0.6))
				if not only or inwin:
					var xf := Transform3D(b, Vector3(x, y, z)) * local
					if pname in Front3D.PROP_FLAT:
						xf = Level3D.lay_flat(ab, Vector3(x, ground_y(x, z), z), s, ry, 0.12 * sin(x * 3.7), 0.05) * local
					props.append({"model": pname, "name": "FrontGround_%s_%d" % [pname, roundi(x)], "xf": xf, "win": split and inwin})
			x += rng.randf_range(Front3D.PROP_STEP.x, Front3D.PROP_STEP.y)


## Brzeg bagna: pokrzywy i trawa przy bokach i z przodu plamy (`mud`) — brzeg kałuży zarasta jak w niecce w płaszczyźnie gry;
## trzcina (model „reeds”) odrzucona przy akceptacji assetów 2026-11-09, zostaje tylko bez modeli ze skanów.
func _run_banks() -> void:
	var grass: Array = Front3D.GRASS_MODELS
	var scans := models.has(String(grass[0]))
	var out := {}
	var win := {}
	for m: Vector3 in mud:
		for spot: Vector2 in [Vector2(m.x - 0.7, 2.0), Vector2(m.y + 0.7, 2.4), Vector2(m.x - 0.4, 3.6), Vector2(m.y + 0.3, 3.9), Vector2((m.x + m.y) * 0.5 + rng.randf_range(-1.0, 1.0), 4.3)]:
			var yg := ground_y(spot.x, spot.y)
			if yg == -INF:
				continue
			var zf := front_z(spot.x)
			for j in 3:
				var p := Vector3(spot.x + rng.randf_range(-0.5, 0.5), yg, spot.y + rng.randf_range(-0.3, 0.3))
				var hmax := 0.3 + 0.12 * (p.z - zf)
				var nm := String(grass[3 + rng.randi() % 3] if j == 0 else grass[rng.randi() % grass.size()])
				if scans:
					var pxf := plant_xf(nm, Vector3(p.x, ground_y(p.x, p.z), p.z), minf(rng.randf_range(0.5, 0.8), hmax), 1.2, rng.randf() * TAU)
					if bog_k(p.x, p.z) < 0.3 and (not only or pwin(p.x)):     # bok błota od strony koryta leży w bagnie (`Wetland3D.bogs`)
						_put(win if split and pwin(p.x) else out, nm, pxf)
	# brzeg bagna przy korycie: kępy wzdłuż dalszego brzegu, od przodu bryły do końca bagna (`Wetland3D.bog_far`)
	for b: Dictionary in bogs:
		var bz := Level3D.DEPTH_FRONT + 0.5
		while bz < Level3D.DEPTH_FRONT + Wetland3D.BOG_FRONT:
			var bx := Wetland3D.bog_far(b, bz) + float(b["s"]) * rng.randf_range(0.2, 0.7)
			var zf := front_z(bx)
			for j in 3:
				var p := Vector3(bx + rng.randf_range(-0.4, 0.4), 0.0, bz + rng.randf_range(-0.3, 0.3))
				var yg := ground_y(p.x, p.z)
				var nm := String(grass[3 + rng.randi() % 3] if j == 0 else grass[rng.randi() % grass.size()])
				var hh := minf(rng.randf_range(0.5, 0.8), 0.3 + 0.12 * (p.z - zf))
				var rot := rng.randf() * TAU
				if scans and yg > -INF and Wetland3D.bog_k_of(bogs, p.x, p.z) < 0.25 and (not only or pwin(p.x)):
					_put(win if split and pwin(p.x) else out, nm, plant_xf(nm, Vector3(p.x, yg, p.z), hh, 1.2, rot))
			bz += rng.randf_range(0.6, 1.0)
	bank = [[], []]
	reeds = []
	if scans:
		bank = [_cover_chunks(out), _cover_chunks(win)]
		return
	if only or not models.has("reeds"):
		return                                           # trzcina bez modeli ze skanów: tylko w trybie 0 i 1 (stoi przy bagnach, nie w oknie)
	var ab: AABB = models["reeds"][1]
	var big := maxf(maxf(ab.size.x, ab.size.z), 0.001)
	for m: Vector3 in mud:
		for spot: Vector2 in [Vector2(m.x - 0.7, 2.0), Vector2(m.y + 0.7, 2.4), Vector2(m.x - 0.4, 3.6), Vector2(m.y + 0.3, 3.9)]:
			var yg := ground_y(spot.x, spot.y)
			if yg == -INF:
				continue
			var sz: Vector2 = Front3D.PROP_SIZE["reeds"]
			var sc := rng.randf_range(sz.x, sz.y) / big
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc, sc))
			reeds.append(["FrontGround_reeds_%d" % roundi(spot.x * 10.0 + spot.y),
				Transform3D(b, Vector3(spot.x, yg - 0.04 - (b * ab.position).y, spot.y)) * (models["reeds"][0] as Transform3D)])


# ---------------------------------------------------------------- koryto, bagna, pagórki

## Koryto strumienia przed bryłą (`Liquid3D.front_stream_x` / `front_stream_hw`): ta sama wstęga co w lesie (`Liquid3D.build_streams`,
## STREAM_SHADER — woda torfowa i mokry brzeg STREAM_BANK_M, narastający od przodu bryły), od przodu bryły do przodu płyty, nurt ku kamerze.
## Leży STREAM_LIFT nad płytą (płaską pod korytem, `bump`); przy bryle łączy się z taflą niecki brodu. Warstwa świata jak płyta.
func _run_stream() -> void:
	ribbons = []
	if not stream_on:
		return                                                          # dev `--nofrontstream`: prostokątna niecka jak do 1.7.627 (A/B)
	var z_end: float = Front3D.GROUND_Z[Front3D.GROUND_Z.size() - 1]
	var across := 11
	for si in streams.size():
		var st: Dictionary = streams[si]
		var verts := PackedVector3Array()
		var nrms := PackedVector3Array()
		var uvs := PackedVector2Array()
		var cols := PackedColorArray()
		var idx := PackedInt32Array()
		# przy niecce z bokami pierwszy rząd 4 cm w głąb nad taflą brodu: wstęga jest w obrazie graczy (inny viewport niż tafla), więc
		# styk krawędzią w krawędź zostawiał na z = DEPTH_FRONT przerywaną jasną szczelinę (przód przekroju wody pod spodem)
		var lap := 0.04 if Liquid3D.pool_sides_on() else 0.0
		var z := Level3D.DEPTH_FRONT - lap
		var rowc := 0
		while true:
			var zg := maxf(z, Level3D.DEPTH_FRONT)
			var cx := Liquid3D.front_stream_x(st, zg)
			var hw := Liquid3D.front_stream_hw(st, zg) + Liquid3D.STREAM_BANK_M
			var e := z - Level3D.DEPTH_FRONT
			var y0 := ground_y(cx, zg)
			if y0 == -INF:
				break
			for k in across:
				var u := float(k) / float(across - 1)
				var x := cx + (u * 2.0 - 1.0) * hw
				var yg := ground_y(x, zg)
				verts.append(Vector3(x, (yg if yg > -INF else y0) + Front3D.STREAM_LIFT, z))
				nrms.append(Vector3.UP)
				uvs.append(Vector2(u, e))
				cols.append(Color(1.0, Liquid3D.STREAM_BANK_M / (2.0 * hw), 0.0))
			rowc += 1
			if z >= z_end - 0.01:
				break
			z = Level3D.DEPTH_FRONT if z < Level3D.DEPTH_FRONT else minf(z + 0.25 + e * 0.05, z_end)
		if rowc < 2:
			continue
		for j in rowc - 1:
			for k in across - 1:
				var a := j * across + k                                   # a, b: dalej od kamery; c, d: bliżej
				var b := a + 1
				var c := a + across
				var d := c + 1
				idx.append_array(PackedInt32Array([a, b, c, b, d, c]))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = nrms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		ribbons.append([si, arr])


## Najwyższy wierzch płyty w oczku jej siatki wokół (x, z), gdzie podłoże ma wysokość `best`: węzły co pół kafla w x i w rzędach `zs`
## (pierwszy rząd przy przodzie bryły z GROUND_LIFT). `memo`: wysokości węzłów policzone w tej samej budowie (sąsiednie punkty plamy mają
## wspólne oczka).
func _plate_top(x: float, z: float, best: float, zs: PackedFloat64Array, memo: Dictionary) -> float:
	var h := T * 0.5
	var xa := floorf(x / h) * h
	var j := 0
	while j + 1 < zs.size() and zs[j + 1] <= z:
		j += 1
	for zz: float in [zs[j], zs[mini(j + 1, zs.size() - 1)]]:
		for xx: float in [xa, xa + h]:
			var at := Vector2(xx, zz)
			if not memo.has(at):
				memo[at] = ground_y(xx, zz)
			var y: float = memo[at]
			if y > -INF:
				best = maxf(best, y + (Front3D.GROUND_LIFT if zz == Level3D.DEPTH_FRONT else 0.0))
	return best


## Plama bagna przy korycie na płycie (`Front3D._build_bogs`), BOG_LIFT nad najwyższym węzłem oczka płyty.
func _run_bogs() -> void:
	bog_meshes = []
	var zs := PackedFloat64Array([Level3D.DEPTH_FRONT])
	for gz: float in Front3D.GROUND_Z:
		if gz > Level3D.DEPTH_FRONT + 0.3:
			zs.append(gz)
	for bi in bogs.size():
		if stopped():
			return
		var memo := {}
		var arr := Wetland3D.bog_arrays(bogs[bi], bog_blobs[bi], Level3D.DEPTH_FRONT, Level3D.DEPTH_FRONT + Wetland3D.BOG_FRONT + 0.4,
			func(x: float, z: float) -> float:
				var y := ground_y(x, z)
				return _plate_top(x, z, y, zs, memo) + Front3D.BOG_LIFT if y > -INF else -INF)
		if not arr.is_empty():
			bog_meshes.append([bi, arr])


## Zbocza pagórków przed schodkami (`Forest3D.hills`): na płycie podłoża; ich wierzch to `ground_y` (runo i kępy stają na zboczu).
func _run_hills() -> void:
	hill_meshes = []
	var gy := func(x: float, d: float) -> float: return ground_y(x, Level3D.DEPTH_FRONT - 0.04 + d)
	for i in hills.size():
		_hill_x = {}
		var m := Forest3D.hill_begin(hills[i], true)
		var ok := true
		for j in (m["ds"] as PackedFloat32Array).size():
			if stopped():
				return
			ok = ok and Forest3D.hill_row(m, j, gy, hill_h)
		_hill_x = null
		if ok:
			hill_meshes.append([i, Forest3D.hill_end(m)])
