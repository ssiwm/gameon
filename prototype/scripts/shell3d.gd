extends RefCounted
## Przekrój przed płaszczyzną gry i bryły budynków (wydzielone z `level3d.gd`): które kafle ma skała, beton albo mur (`rock_at`, `strata_rock`), dokąd
## sięga przedłużenie kafli do kamery (`shell_cells`, `front_z`), wejścia, barierki i kafle budynków (`set_shells`). Stan statyczny ustawia widok
## przy zmianie mapy, zanim zbuduje poziom.

const Level3D := preload("res://scripts/level3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

## Wnęki w tylnej ścianie (`niches3d.gd`, NICHES z danych mapy): kafle otworów (bez płyt ściany tła, pilastrów i dekali) i prostokąty x–z,
## w których las nie stawia drzew. Ustawia widok przed budową (`set_niches`, krok „level”); pusta lista = mapa bez wnęk.
static var niche_cells := {}
static var decal_skip := {}                ## kafle ściany tła bez dekali (view3d_hub.gd `_decal_skip`: tabliczki i NO_DECALS kryjówki); ustawiane przed `build_decals`
static var niche_holes: Array = []
## Płyty skały nawisów (`cave3d.gd`, CAVES z danych mapy): [c0, r0, c1, r1] — kafle `#` w tych prostokątach w materiale skały wychodni.
static var rock_rects: Array = []
static var cave_cells := {}                ## wnęki `b` w tych płytach, które mają ścianę ze skały z modeli (`Caveskin3D.cells`): bez płyt ściany tła

## Skała przekroju podziemi (UNDERGROUND_PLAN.md D2, od 1.7.621): kafel gruntu `#` przedłużony przekrojem tunelu (`shell_cells` bez betonu
## fundamentu, ściana przekroju `#`) ma skałę nawisu i jaskini (`rock_material`) zamiast proceduralnego gruntu z rastrem kamyków — płyta, kafel
## pod nią i ściana w jednym materiale (w spike'u U0 bok kafla przy mijance 1.1 był gruntem między skałą płyty a murem tła).
## Dev `--shellterrain`: przekrój gruntem jak do 1.7.620 (porównanie A/B).
static func shell_rock(c: int, r: int) -> bool:
	if "--shellterrain" in OS.get_cmdline_user_args():
		return false
	var k := Vector2i(c, r)
	if shell_cells.has(k):
		return String(shell_cells[k]) == ""
	return shell_walls.has(k) and String((shell_walls[k] as Array)[0]) == "#"

## Warstwy gruntu (przegląd spójności 2026-11-19, punkt 2 — „łatanina kafli”): lity kafel `#` głębiej niż STRATA_DEPTH kafli pod wierzchem
## swojej kolumny (`strata_top`) jest skałą jak przekrój podziemi i nawisy (`rock_material`), płycej — gruntem
## z kamykami i trawą. Pod ziemią lite kafle poza przekrojem (np. obok końca pomieszczenia za kratką 1.2, nad stropem dolnej galerii 1.1,
## górne kieszenie 1.3) były gruntem obok płyt ze skały; na powierzchni schodki i półki zostają gruntem. Dev `--nostrata` — jak wcześniej.
const STRATA_DEPTH := 3
static var strata_top := PackedInt32Array()
static var solid_top := PackedInt32Array()     ## pierwszy lity kafel od góry z co najmniej STRATA_DEPTH litymi pod nim, z budynkami (`back_rock`)
static var ground_top := PackedInt32Array()    ## jak `solid_top`, ale cienka warstwa nad chodnikiem (1.2, kol. 44) też jest wierzchem, gdy ciągnie się od gruntu (`_flank`)
static var _strata_rows: Array = []

## Wierzch kolumny: pierwszy kafel gruntu `#` od góry — bez budynków, wież i pomostów (`C`, `M`; grunt przy wieży strażnicy 1.1 byłby skałą),
## bez płyt nawisu (`rock_rects`) i bez cienkich półek wiszących w powietrzu (mniej niż STRATA_DEPTH litych kafli, pod nimi powietrze).
static func set_strata(rows: Array) -> void:
	var cols: int = (rows[0] as String).length() if not rows.is_empty() else 0
	_strata_rows = rows
	strata_top.resize(cols)
	solid_top.resize(cols)
	for c in cols:
		solid_top[c] = rows.size()
		var q := 0
		while q < rows.size():
			if not Level3D.is_solid_ch(Level3D._ch(rows, c, q)):
				q += 1
				continue
			var n := 0
			while q + n < rows.size() and Level3D.is_solid_ch(Level3D._ch(rows, c, q + n)):
				n += 1
			if n >= STRATA_DEPTH or q + n >= rows.size():
				solid_top[c] = q
				break
			q += n
	ground_top = solid_top.duplicate()
	for c in cols:
		var q := 0
		while q < solid_top[c] and not Level3D.is_solid_ch(Level3D._ch(rows, c, q)):
			q += 1
		if q >= solid_top[c]:
			continue
		for dir: int in [-1, 1]:
			var cc := c + dir
			while cc >= 0 and cc < cols and solid_top[cc] != q and (Level3D.is_solid_ch(Level3D._ch(rows, cc, q)) or Level3D._ch(rows, cc, q) == "b" or Level3D.is_platform_ch(Level3D._ch(rows, cc, q))):      # przez wylot szybu też
				cc += dir
			if cc >= 0 and cc < cols and solid_top[cc] == q:
				ground_top[c] = q
	for c in cols:
		strata_top[c] = rows.size()
		var r := 0
		while r < rows.size():
			if Level3D._ch(rows, c, r) != "#" or in_rock_rect(c, r):
				r += 1
				continue
			var run := 0
			while r + run < rows.size() and Level3D.is_solid_ch(Level3D._ch(rows, c, r + run)):
				run += 1
			if run >= STRATA_DEPTH or r + run >= rows.size():
				strata_top[c] = r
				break
			r += run

static func strata_rock(c: int, r: int) -> bool:
	if c < 0 or c >= strata_top.size() or "--nostrata" in OS.get_cmdline_user_args():
		return false
	return r - strata_top[c] >= STRATA_DEPTH

## Ściana tła pod ziemią (przegląd spójności 2026-11-19, pkt 2 — „cegła tła w kieszeniach pod ziemią”): płyta tła głębiej niż STRATA_DEPTH
## kafli pod wierzchem kolumny ma skałę (`rock_material`) zamiast muru z cegły — kopalnia 1.1, tunele i hala pod ziemią 1.2, podziemia 1.3
## miały ceglany prostokąt w kształcie pustki, ze schodkowym brzegiem o skałę nad nim. Także całe pasy przekroju `tunnel` i `mine` (pod
## budynkiem wierzch kolumny leży głębiej — sam warunek głębokości zostawiał ceglane łaty). Cegła zostaje w pasach budynków (`station`,
## `bunker`: hale, kryjówka), w szybach z betonu i na powierzchni. Skałą jest też każda kieszeń w gruncie: najbliższe lite kafle w wierszu po obu
## stronach leżą pod ziemią i co najmniej po jednej stronie jest to grunt `#` (`_flank`) — szyby, rampa 1.1, galeria i sztolnia 1.2. Do 1.7.930
## grunt liczył się dopiero STRATA_DEPTH kafli pod wierzchem, więc u góry szybów i w całej galerii 1.2 stał w ziemi ceglany mur.
## Dev `--nobackrock` — cegła jak do 1.7.629.
static func back_rock(c: int, r: int) -> bool:
	if "--nobackrock" in OS.get_cmdline_user_args():
		return false
	var deep := strata_rock(c, r)
	if not deep:
		var fl := _flank(c, r, -1)
		var fr := _flank(c, r, 1)
		deep = fl > 0 and fr > 0 and maxi(fl, fr) == 2
	for e: Dictionary in shell_bands:
		if c < int(e["c0"]) or c > int(e["c1"]) or r < int(e["r0"]) or r > int(e["r1"]):
			continue
		var st := String(e.get("set", ""))
		if st in ["station", "bunker"]:
			return false
		if st in ["tunnel", "mine"]:
			deep = true
	return deep

## Najbliższy lity kafel w wierszu `r` w stronę `dir` (do 40 kolumn): 2 — grunt `#` na wysokości wierzchu swojej kolumny (`ground_top`) albo pod nim,
## 1 — beton i inne bryły, 0 — nic albo grunt nad ziemią. Wnętrze pasa `tunnel` albo `mine` po drodze liczy się jak grunt: dół szybu wejściowego
## 1.1 (kol. 40–43, wiersze 31–33) miał po prawej samą galerię i zostawał ceglanym prostokątem pod skałą.
static func _flank(c: int, r: int, dir: int) -> int:
	for k in range(1, 41):
		var cc := c + dir * k
		if cc < 0 or cc >= ground_top.size():
			return 0
		var ch := Level3D._ch(_strata_rows, cc, r)
		if Level3D.is_solid_ch(ch):
			return 0 if r < ground_top[cc] else (2 if ch == "#" else 1)
		if shell_bands.any(func(e: Dictionary) -> bool:
				return String(e.get("set", "")) in ["tunnel", "mine"] and cc >= int(e["c0"]) and cc <= int(e["c1"]) and r > int(e["r0"]) and r < int(e["r1"])):
			return 2
	return 0

## Kafel `#` w skale (`mats["R"]`): płyta nawisu, przekrój podziemi albo głębiej pod wierzchem kolumny. Także łata gruntu między skałą
## z modeli (`Rockskin3D.patches`; z `--norockskin` pusto).
static func rock_at(c: int, r: int) -> bool:
	return in_rock_rect(c, r) or shell_rock(c, r) or strata_rock(c, r) or Level3D.skin_rock.has(Vector2i(c, r))

## Klucz materiału kafla w `build_level`: grunt i dno cieczy w skale to skała (`mats["R"]`), reszta — znak mapy.
static func _tile_key(ch: String, c: int, r: int) -> String:
	return "R" if ch in ["#", "O", "~", "m"] and rock_at(c, r) else ch

static func in_rock_rect(c: int, r: int) -> bool:
	for q in rock_rects:
		if c >= int(q[0]) and c <= int(q[2]) and r >= int(q[1]) and r <= int(q[3]):
			return true
	return false

static func set_niches(cells: Dictionary, holes: Array) -> void:
	niche_cells = cells
	niche_holes = holes

## Przekrój budynku wysunięty do pierwszego planu (`FOREGROUND_PLAN.md` F2b): w strefie wpisu `FRONT` z `"shell": true` strop i podłoga
## sięgają do SHELL_Z zamiast DEPTH_FRONT, więc rury pierwszego planu (`front3d.gd`, z 3,5–5 m) stoją na płycie podłogi i dochodzą do stropu.
## Kafle strefy: wiersz stropu r0 i podłoga r1 z fundamentem w dół (ciągły lity grunt pod każdą kolumną, najwyżej SHELL_DOWN wierszy — poza
## dolną krawędź kadru, ale nie w głąb sąsiedniego wnętrza). Ściany w pasie gry zostają w warstwie świata na DEPTH_FRONT: wysunięte ku kamerze
## rozrastają się w rzucie (×1,38) i zasłaniałyby wrogów i znaczniki z warstwy świata obok siebie (spike: pierścień Stalkera przy ścianie
## hali) — ich przedłużenie do SHELL_Z rysuje pierwszy plan z wygaszaniem (`shell_walls`).
## Poziomy wierzch płyty przed płaszczyzną gry rzutuje się zawsze poniżej linii podłogi, a spód stropu powyżej linii stropu — przekrój
## nie wchodzi w pas gry przy żadnej kamerze.
const SHELL_Z := 5.6
const SHELL_DOWN := 8
const SHELL_CH := "#CMmO~"                 ## znaki litych kafli, które przekrój przedłuża (bez niszczalnych: okien, desek, kratek, skrzyń)
static var shell_cells := {}               ## Vector2i → klucz materiału przedłużenia ("" = jak kafel; "C" = beton fundamentu budynku)
## Ściany przekroju (F3, uwaga z gry 2026-11-08: „ściany i sufity są na innym planie niż podłoże”): lite kolumny `WALL_CH` na całą wysokość
## pasa wpisu z przekrojem (końce sal, ściana do kopania; kolumna z oknem lub drzwiami zostaje w płaszczyźnie gry). Nadproża między wpisem
## o niższym stropie a sąsiednim o wyższym (skała nad stropem niskiego tunelu) idą do `shell_cells`. Ściany sięgają do SHELL_Z w warstwie pierwszego planu
## z wygaszaniem (`Front3D.build_walls`): ściana wysunięta ku kamerze rozrasta się w rzucie i bez wygaszania zasłaniałaby wrogów
## i znaczniki obok siebie (wynik spike'a F2b). Vector2i → [klucz materiału ("C" / "#"), occ: Vector4 jak u elementów pierwszego planu].
static var shell_walls := {}
## Płytki przekrój podziemi (przegląd pierwszego planu pod ziemią 2026-11-21, spike trzech wariantów): w tunelach i kopalniach (wpisy
## `tunnel` / `mine` bez budynku 3D) przed płaszczyzną gry zostaje tylko płyta podłogi z fundamentem. Strop, ściany przekroju (koniec
## sali, ściana do kopania), nadproża i przedłużenie strefy wydobycia do SHELL_Z w rzucie (×1,38) nachodziły na sąsiednie otwory: czoło
## kopania 1.1 zasłaniało snop latarki i salę obok, przód strefy 1.3 — wykop, a ściany w osobnej warstwie (`Front3D.wall_material`) miały
## inne światło niż skała świata. Fundament nie schodzi też obok strefy wydobycia (`SHELL_DIG_CUT` kolumn) — nachodził w rzucie na wykop.
## Od 1.7.652 także bez płyty podłogi i fundamentu.
## Kafle w `shell_cells` / `shell_walls` zostają (materiał skały `shell_rock`, ściana tła); `shell_skip` to te, których skrzynka do SHELL_Z
## nie powstaje.
static var shell_skip := {}
const SHELL_DIG_CUT := 3
## Pierwszy plan pod ziemią wyłączony (uwaga z gry 2026-11-22): w pasach `shallow_band` przed płaszczyzną gry nie ma płyty podłogi
## ani elementów `Front3D` (rury, lampy, kable) — stojak ze stropnicą bez stropu przekroju niczego nie podtrzymywał, a rura sięgała
## w pustkę. Flagi porównania (`--ugslab`, `--ugfront`, `--deepshell`) i obudowę drewnianą kopalni usunięto w 1.7.839 (przegląd podziemi
## 2026-12-11) — decyzja z gry jest ostateczna, a gałęzie A/B żyły tylko w kodzie.
## Tak samo budynek z kluczem `"near": true` nad tunelem (skład saperów 1.3): tunel pod nim nie ma podłogi przed płaszczyzną gry, więc ściany,
## słupy i strop wysunięte do SHELL_Z wisiały 4,5 m przed jego podłogą. Bryła kończy się na DEPTH_FRONT (`Building3D.parts`).
static func shallow_band(e: Dictionary) -> bool:
	return bool(e.get("near", false)) or not e.has("build") and not e.has("wall") and String(e.get("set", "")) in ["tunnel", "mine"]
static var shell_bands: Array = []         ## wpisy FRONT z przekrojem z ostatniego `set_shells` (strefy wydobycia obok sięgają SHELL_Z)
## Ściany wejścia budynku (`shell_entry`): kafle z `shell_walls` budowane w warstwie świata razem z płytami przekroju (`_build_facades`) —
## to samo światło i ten sam beton co podłoga i strop, więc budynek jest jedną bryłą, a nie czarną płytą z przodu (uwaga z gry 2026-11-09).
static var shell_entry_cells := {}
## Elementy fasady na bokach wysuniętej ściany wejścia: {c, out (−1 lewy koniec budynku, +1 prawy), kind ("door"/"gate"/"window"), rt, rb (wiersze)}.
static var shell_facades: Array = []
const WALL_CH := "#C"
## Ściany i dach budynku 3D (`_plan_building`): także blacha `M` (hala Żyły 1.3 — dach i zachodnia ściana z blachy).
const BLD_CH := "#CM"
## Budynki 3D (pilot wariantu C na posterunku 1.3, `building3d.gd`): wpisy FRONT z przekrojem i kluczem "build" (typ budynku, np. "bunker").
## Bryłę budynku buduje generator w prawdziwych wymiarach (strop 0,25 m z żebrami, ściany 0,4 m, słupy, attyka, przekrój na SHELL_Z);
## kafle dachu i ścian szczytowych (`bld_cells`) nie dostają pudła kafla, płyty przekroju ani ściany wejścia, a tło wnętrza (`bld_back`) —
## muru z cegły. Kolizja, zniszczenia i pierwszy plan zostają na kaflach. [{c0, c1, r0, r1, kind, open: [{side, rt, rb, kind}]}]
static var buildings: Array = []
static var bld_cells := {}
static var bld_back := {}
## Słupy budynków 3D przy ścianie tylnej: [x0, x1 (m), r0, r1 (wiersze, r1 wyłącznie)] (wypełnia `Building3D.build`). Dekal tła, w którego
## środkową część wchodzi słup, nie jest rysowany — grafiti za słupem było ucięte (PATROL 7, przegląd budynków 2026-11-17).
static var bld_col_spans: Array[Vector4] = []
## Ściana tła w materiale budynku 3D poza jego obrysem: wpis FRONT z przekrojem i kluczem "wall" (typ budynku) — piwniczka pod posterunkiem 1.3
## miała mur z cegły pod betonowym budynkiem (przegląd budynków 2026-11-17). Kafel → typ; ścianę buduje `Building3D.build`, nie `build_level`.
static var bld_walls := {}
const DECAL_COL_MARGIN := 0.2              ## część szerokości dekalu z każdej strony, w którą słup może wejść (brzegi grafik są zwykle puste)
const ENTRY_KEEP := "+%:q"                 ## niszczalne przegrody: kolumna z nimi nie dostaje pełnej ściany wejścia

static func set_shells(front: Array, rows: Array, digs: Array = []) -> void:
	shell_cells = {}
	shell_walls = {}
	shell_skip = {}
	shell_bands = []
	shell_entry_cells = {}
	shell_facades = []
	buildings = []
	bld_cells = {}
	bld_back = {}
	bld_col_spans = []
	bld_walls = {}
	Level3D.floor_cuts = []
	Level3D.plaster_cut = 0.0
	Level3D.plaster_back = {}
	Level3D.plaster_rects = []
	if "--noshell" in OS.get_cmdline_user_args():
		return                                                  # dev: bez przekroju (porównanie A/B)
	var bands: Array = front.filter(func(e: Dictionary) -> bool: return bool(e.get("shell", false)))
	shell_bands = bands
	if not "--nobuild3d" in OS.get_cmdline_user_args():          # dev: budynki z kafli jak dotąd (porównanie A/B)
		for e: Dictionary in bands:
			if e.has("build"):
				_plan_building(e, rows)
			elif e.has("wall"):
				for c in range(int(e["c0"]), int(e["c1"]) + 1):
					for r in range(int(e["r0"]) + 1, int(e["r1"])):
						if back_wall_at(rows, c, r):
							bld_walls[Vector2i(c, r)] = String(e["wall"])
	# fundament schodzi w dół najwyżej do pasa gry innego wpisu (piętra kryjówki: pod podłogą środkowego piętra są ściany dolnego)
	var in_band := func(c: int, r: int) -> bool:
		for b: Dictionary in bands:
			if c >= int(b["c0"]) and c <= int(b["c1"]) and r > int(b["r0"]) - (1 if b.get("near", false) else 0) and r < int(b["r1"]):
				return true                                     # budynek bez przekroju (`near`): fundament hali nad nim nie obejmuje jego stropu
		return false
	var in_dig := func(c: int, r: int) -> bool:
		for z in digs:
			if c >= int(z[0]) and c <= int(z[2]) and r >= int(z[1]) and r <= int(z[3]):
				return true
		return false
	for e: Dictionary in bands:
		var concrete := String(e.get("set", "")) in ["station", "bunker"]   # budynek: fundament z betonu; tunel: przekrój skały
		var r0 := int(e["r0"])
		var r1 := int(e["r1"])
		for c in range(int(e["c0"]), int(e["c1"]) + 1):
			# strop pasa kończy się na strefie wydobycia (zasypany szyb nad salą 1 na 1.3, DIG_G5_PLAN.md): kafle strefy przebudowuje kopanie
			if Level3D._ch(rows, c, r0) in SHELL_CH and not bld_cells.has(Vector2i(c, r0)) and not in_dig.call(c, r0):
				shell_cells[Vector2i(c, r0)] = "C" if concrete else ""
				if shallow_band(e):
					shell_skip[Vector2i(c, r0)] = true
			var r := r1
			# fundament kończy się na strefie wydobycia (sala 1.1 nad zachodnią strefą dolnej galerii): kafle strefy przebudowuje kopanie
			var run: Array[Vector2i] = []
			while r <= r1 + SHELL_DOWN and r < rows.size() and Level3D._ch(rows, c, r) in SHELL_CH and not in_band.call(c, r) and not in_dig.call(c, r):
				shell_cells[Vector2i(c, r)] = "C" if concrete else ""
				run.append(Vector2i(c, r))
				r += 1
			if shallow_band(e):
				# płytki przekrój (2026-11-22, zrzuty z 1.7.648): fundament między kondygnacjami (pod nim pas gry innego wpisu — skała między
				# salą a dolną galerią 1.1) robił przy szybie serwisowym grube ciemne bloki do SHELL_Z; obok strefy wydobycia płyta podłogi
				# wystawała przed jej czoło (strefa kończy się na DEPTH_FRONT) — tam bez płyty i fundamentu
				# Od 1.7.652 (uwaga z gry 2026-11-22: „pierwszy plan w podziemiach powinien być nieaktywny”) bez płyty podłogi i fundamentu
				# w ogóle — brzeg płyty przy strefie wydobycia i szybie świecił w snopie latarki jak klin.
				for k: Vector2i in run:
					shell_skip[k] = true
	var wall_key := func(e: Dictionary, c: int, r: int) -> String:
		return "C" if String(e.get("set", "")) in ["station", "bunker"] else Level3D._ch(rows, c, r)
	for e: Dictionary in bands:
		# occ: z kamery nad stropem albo pod podłogą wpisu płyta przekroju zasłania ścianę (warstwa pierwszego planu rysuje się nad światem)
		var occ := Vector4(-float(int(e["r0"]) + 1) * Level3D.T + 0.02, -float(e["r1"]) * Level3D.T - 0.02, SHELL_Z, SHELL_Z)
		for c in range(int(e["c0"]), int(e["c1"]) + 1):
			if bld_cells.has(Vector2i(c, int(e["r0"]))) and (c == int(e["c0"]) or c == int(e["c1"])):
				continue                                            # ściana szczytowa budynku 3D (`building3d.gd`)
			# tylko ściana na całą wysokość pasa (koniec sali, ściana do kopania): kolumna z oknem, drzwiami albo przejściem zostaje
			# w płaszczyźnie gry razem z otworem — wysunięty kawałek nad drzwiami albo pod oknem wisiał jak skrzynia, a okno stało
			# w głębi za nim (uwaga z gry 2026-11-08)
			var full := true
			for r in range(int(e["r0"]) + 1, int(e["r1"])):
				if not (Level3D._ch(rows, c, r) in WALL_CH or in_dig.call(c, r)):
					full = false
			if not full and shell_entry(e, c, rows):
				# ściana wejścia i wyjścia budynku: przed pasem gry cała wysokość, także przed drzwiami i oknem — budynek to zamknięta bryła
				# jak podłoga i strop przekroju (uwaga z gry 2026-11-09); otwór zostaje w pasie gry. Ściana stoi w warstwie świata
				# (`shell_entry_cells`, `_build_facades`), a na jej bokach drzwi, brama albo okno w miejscu otworu (uwaga z gry 2026-11-09:
				# „budynki z drzwiami, a nie zlepek brył”)
				for r in range(int(e["r0"]) + 1, int(e["r1"])):
					if not shell_cells.has(Vector2i(c, r)):
						shell_walls[Vector2i(c, r)] = ["C", occ]
						shell_entry_cells[Vector2i(c, r)] = true
				_entry_facades(e, c, rows)
				continue
			if not full:
				continue
			for r in range(int(e["r0"]) + 1, int(e["r1"])):
				if Level3D._ch(rows, c, r) in WALL_CH and not shell_cells.has(Vector2i(c, r)) and not in_dig.call(c, r):
					shell_walls[Vector2i(c, r)] = [wall_key.call(e, c, r), occ]
					if shallow_band(e):
						shell_skip[Vector2i(c, r)] = true
	# nadproża: wpis o niższym stropie (a) obok wpisu o wyższym (b), pasy na wspólnej wysokości — skała nad stropem a do wiersza stropu b.
	# W warstwie świata, jak płyta stropu (`shell_cells`): w warstwie pierwszego planu (rysowanej nad światem) `occ` nie zna kolumn —
	# z kamery w sali pod wysokością stropu tunelu wycinał dół nadproża i w stropie podziemi była dziura (uwaga z gry 2026-11-08).
	# Nadproże nie wchodzi w pas gry: leży nad stropem niskiego tunelu, a w rzucie oddala się od środka kadru (w skałę, nie w salę).
	for a: Dictionary in bands:
		for b: Dictionary in bands:
			if a == b or int(b["r0"]) >= int(a["r0"]):
				continue
			if int(b["c0"]) != int(a["c1"]) + 1 and int(a["c0"]) != int(b["c1"]) + 1:
				continue
			if int(a["r0"]) >= int(b["r1"]) or int(b["r0"]) >= int(a["r1"]):
				continue
			var concrete := String(a.get("set", "")) in ["station", "bunker"]
			for c in range(int(a["c0"]), int(a["c1"]) + 1):
				for r in range(int(b["r0"]), int(a["r0"])):
					var k := Vector2i(c, r)
					if Level3D._ch(rows, c, r) in SHELL_CH and not shell_cells.has(k) and not shell_walls.has(k) and not in_band.call(c, r) and not in_dig.call(c, r):
						shell_cells[k] = "C" if concrete else ""
						if shallow_band(a):
							shell_skip[k] = true

## Budynek 3D z wpisu FRONT (`buildings`, `bld_cells`, `bld_back`): wiersz r0 to dach, kolumny c0 i c1 — ściany szczytowe; otwory w nich
## (ciągi wierszy bez muru: drzwi, brama, okno `|`) przechodzą przez ścianę 3D w pasie gry.
static func _plan_building(e: Dictionary, rows: Array) -> void:
	var c0 := int(e["c0"])
	var c1 := int(e["c1"])
	var r0 := int(e["r0"])
	var r1 := int(e["r1"])
	var open: Array = []
	for c in range(c0, c1 + 1):
		if Level3D._ch(rows, c, r0) in BLD_CH:
			bld_cells[Vector2i(c, r0)] = true
		for r in range(r0 + 1, r1):
			bld_back[Vector2i(c, r)] = true
	for side in [-1, 1]:
		var c := c0 if side < 0 else c1
		var r := r0 + 1
		while r < r1:
			var ch := Level3D._ch(rows, c, r)
			if ch in BLD_CH:
				bld_cells[Vector2i(c, r)] = true
				r += 1
				continue
			var win := ch == "|"
			var rt := r
			while r < r1 and not (Level3D._ch(rows, c, r) in BLD_CH) and (Level3D._ch(rows, c, r) == "|") == win:
				r += 1
			var kind := "window" if win else ("door" if r - rt <= 2 else "gate")
			if not win and r < r1:
				kind = "hole"                                       # otwór w połowie wysokości (pomost): przejście bez skrzydeł
			open.append({"side": side, "rt": rt, "rb": r - 1, "kind": kind})
	var bld := {"c0": c0, "c1": c1, "r0": r0, "r1": r1, "kind": String(e["build"]), "open": open}
	if e.has("bays"):
		bld["bays"] = (e["bays"] as Array).duplicate()          # słupy tylko na osiach pomieszczeń (kolumny mapy), zamiast co BAY
	if e.has("ribs"):
		bld["ribs"] = (e["ribs"] as Array).duplicate()          # wymiary żeber stropu (kryjówka)
	if e.has("cut_cols"):
		bld["cut_cols"] = bool(e["cut_cols"])                    # false: bez słupa w płaszczyźnie przekroju (kryjówka, HUB_LAYOUT_PLAN.md E4)
	if e.has("near"):
		bld["near"] = bool(e["near"])                            # true: bryła do DEPTH_FRONT, nie do przekroju (`shallow_band`)
	if e.has("closed"):
		bld["closed"] = bool(e["closed"])                        # true: ściana tylna na całej wysokości, choć wnętrze w mapie bez tła `b` (hala Żyły)
	if e.has("floors"):                                          # stropy pośrednie (pompownia 1.2): kafle stropu bez pudła — płytę z żebrami daje `building3d.gd`
		bld["floors"] = (e["floors"] as Array).duplicate()
		for fr: int in e["floors"]:
			for c in range(c0 + 1, c1):
				if Level3D._ch(rows, c, fr) in BLD_CH:
					bld_cells[Vector2i(c, fr)] = true
	# cokoły pod maszyny: lite kafle na podłodze w środku budynku, z wolnym miejscem nad sobą (pompownia 1.2) — też bez pudła kafla
	var plinths: Array = []                                     # [pierwsza i ostatnia kolumna]
	for c in range(c0 + 1, c1):
		if Level3D._ch(rows, c, r1 - 1) in BLD_CH and not Level3D._ch(rows, c, r1 - 2) in BLD_CH:
			bld_cells[Vector2i(c, r1 - 1)] = true
			if not plinths.is_empty() and int(plinths[-1][1]) == c - 1:
				plinths[-1][1] = c
			else:
				plinths.append([c, c])
	bld["plinths"] = plinths
	buildings.append(bld)

## Otwory kolumny wejścia → `shell_facades`: ciąg wierszy bez muru nad podłogą pasa to drzwi (do 2 kafli) albo brama (wyżej),
## ciąg okien `|` to okno; otwór w połowie wysokości bez okna (np. pomost) zostaje gładką ścianą.
static func _entry_facades(e: Dictionary, c: int, rows: Array) -> void:
	var out := -1 if c == int(e["c0"]) else 1
	var r1 := int(e["r1"])
	var r := int(e["r0"]) + 1
	while r < r1:
		var ch := Level3D._ch(rows, c, r)
		if ch in WALL_CH:
			r += 1
			continue
		var win := ch == "|"
		var rt := r
		while r < r1 and not (Level3D._ch(rows, c, r) in WALL_CH) and (Level3D._ch(rows, c, r) == "|") == win:
			r += 1
		var rb := r - 1
		if win:
			shell_facades.append({"c": c, "out": out, "kind": "window", "rt": rt, "rb": rb})
		elif rb == r1 - 1:
			shell_facades.append({"c": c, "out": out, "kind": "door" if rb - rt < 2 else "gate", "rt": rt, "rb": rb})

## Kolumna wejścia (`shell_walls` na całą wysokość pasa, uwaga z gry 2026-11-09): skrajna kolumna budynku (`station`, `bunker`) bez
## sąsiedniego wpisu z przekrojem na tej wysokości (przejście między salami zostaje otwarte), z kawałkiem ściany (`WALL_CH`) albo okna
## nad otworem i bez niszczalnej przegrody (`ENTRY_KEEP`: kratka, deski i barykada muszą być widoczne). Pasy z ostatniego `set_shells`.
static func shell_entry(e: Dictionary, c: int, rows: Array) -> bool:
	if not String(e.get("set", "")) in ["station", "bunker"] or (c != int(e["c0"]) and c != int(e["c1"])):
		return false
	for o: Dictionary in shell_bands:
		if o != e and (int(o["c0"]) == c + 1 or int(o["c1"]) == c - 1) and int(o["r0"]) < int(e["r1"]) and int(e["r0"]) < int(o["r1"]):
			return false
	var wall := false
	for r in range(int(e["r0"]) + 1, int(e["r1"])):
		var ch := Level3D._ch(rows, c, r)
		if ch in ENTRY_KEEP:
			return false
		wall = wall or ch in WALL_CH or ch == "|"
	return wall

## Przód strefy wydobycia (`dig_zone.chunk_mesh`): SHELL_Z, gdy strefa styka się z pasem wpisu z przekrojem (ściana do kopania stoi
## w jednym planie z podłogą i stropem przekroju), inaczej DEPTH_FRONT. W tunelach i kopalniach (`shallow_band`) DEPTH_FRONT — bez stropu
## i ścian przekroju przedłużenie strefy zasłaniało tylko wykop i snop latarki. Prostokąt w kaflach.
static func zone_front_z(c0: int, r0: int, c1: int, r1: int) -> float:
	for e: Dictionary in shell_bands:
		if c1 >= int(e["c0"]) - 1 and c0 <= int(e["c1"]) + 1 and r1 > int(e["r0"]) and r0 < int(e["r1"]):
			return Level3D.DEPTH_FRONT if shallow_band(e) else SHELL_Z
	return Level3D.DEPTH_FRONT

## `occ` ścian przekroju (`shell_walls`) dla strefy wydobycia przy pasie wpisu z przekrojem (jak `zone_front_z`): y spodu stropu i wierzchu
## podłogi pasa, przód SHELL_Z — przedłużenie strefy do przekroju w warstwie pierwszego planu nie prześwituje przez płyty z kamery nad
## stropem albo pod podłogą. Bez pasa: brak okluzji.
static func zone_shell_occ(c0: int, r0: int, c1: int, r1: int) -> Vector4:
	for e: Dictionary in shell_bands:
		if c1 >= int(e["c0"]) - 1 and c0 <= int(e["c1"]) + 1 and r1 > int(e["r0"]) and r0 < int(e["r1"]):
			return Vector4(-float(int(e["r0"]) + 1) * Level3D.T + 0.02, -float(e["r1"]) * Level3D.T - 0.02, SHELL_Z, SHELL_Z)
	return Vector4(1e6, -1e6, 0.0, 0.0)

## Torowisko drezyny z ostatniego `build_level` ({"row", "c0", "c1"}; puste bez drezyny).
static var rail_trench := {}

## Kafel podłogi w pasie torowiska: z przodu ma obniżone koryto (`TRENCH_D`). W strefie przekroju płyta biegnie na wysokości dna koryta
## aż do `SHELL_Z` — pełna płyta przed korytem zasłoniłaby szyny i koła drezyny (z każdej kamery, gdy zaczyna się bliżej niż ok. 4,5 m).
static func in_trench(c: int, r: int) -> bool:
	return not rail_trench.is_empty() and r == int(rail_trench["row"]) and c >= int(rail_trench["c0"]) and c <= int(rail_trench["c1"])

## Balustrada antresoli z kraty w budynku 3D (Skład 1.3, hala stacji 1.2) na przedniej krawędzi pokładu [x0, x1] (góra pokładu `y`,
## pół głębokości `dh`): słupki co ok. 1,3 m, poręcz na 1 m i przeciąg w połowie, krawężnik. Antresola leży w kadrze na wysokości oka
## i pomost widziany na krawędź czytał się jak rura wzdłuż ściany (przegląd budynków 2026-11-17); balustrada mówi „galeria”.
const RAIL_H := 1.0
const RAIL_T := 0.045
## Warstwa balustrady: `Front3D.LAYER_WALL` (512) — rysuje ją kamera graczy z testem głębi, więc gracz na pomoście (z ≈ 0) jest za poręczą.
## W obrazie świata postacie leżą nad całą geometrią i barierka na przedniej krawędzi pokładu wypadała za graczem (uwaga z gry 2026-11-18,
## stopnie w pionie kryjówki). Oświetlają ją lampy i latarka, kontra postaci nie (`view3d.gd`, maski świateł); wrogów rysuje obraz świata,
## więc poręcz przykrywa też ich — tak jak powinna, bo stoją w tej samej płaszczyźnie co gracz.
const RAIL_LAYER := 512
## Bryły świata przed balustradą (słupy przekroju, ściany szczytowe budynków 3D, płyty przekroju): balustradę rysuje kamera graczy nad obrazem
## świata, więc bez tego poręcz wypadała przed słupem stojącym 5 m bliżej kamery (uwaga z gry 2026-11-18, hala stacji 1.2). Shader balustrady
## odrzuca piksel, gdy odcinek od niego do kamery przecina któryś prostopadłościan (`set_rail_occluders`, najwyżej RAIL_OCC_MAX).
const RAIL_OCC_MAX := 64
const RAIL_OCC_REACH := 25.0              ## m: bryły dalej od balustrady (x, y) pomijane
const RAIL_SHADER := """
shader_type spatial;

uniform sampler2D alb : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_tex = true;
uniform vec3 base_col : source_color = vec3(0.28, 0.30, 0.34);
uniform float per_m = 0.4;
uniform float metal_k = 0.7;
uniform vec4 occ_lo[64];
uniform vec4 occ_hi[64];
uniform int occ_n = 0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

// odcinek wpos → kamera (t w (0, 1)) przecina prostopadłościan [lo, hi]
bool blocked(vec3 o, vec3 d, vec3 lo, vec3 hi) {
	vec3 sd = vec3(d.x >= 0.0 ? 1.0 : -1.0, d.y >= 0.0 ? 1.0 : -1.0, d.z >= 0.0 ? 1.0 : -1.0);
	vec3 inv = 1.0 / (sd * max(abs(d), vec3(1e-6)));
	vec3 t1 = (lo - o) * inv;
	vec3 t2 = (hi - o) * inv;
	vec3 tn = min(t1, t2);
	vec3 tf = max(t1, t2);
	float t0 = max(max(tn.x, tn.y), tn.z);
	float t9 = min(min(tf.x, tf.y), tf.z);
	return t9 >= t0 && t0 > 0.0 && t0 < 1.0;
}

void fragment() {
	vec3 d = CAMERA_POSITION_WORLD - wpos;
	for (int i = 0; i < occ_n; i++) {
		if (blocked(wpos, d, occ_lo[i].xyz, occ_hi[i].xyz)) {
			discard;
		}
	}
	vec3 n = normalize(wnrm);
	vec3 bw = pow(abs(n), vec3(4.0));
	bw /= (bw.x + bw.y + bw.z);
	vec3 c = base_col;
	vec2 ar = vec2(1.0, 0.6);
	float mt = 0.0;
	if (use_tex) {
		vec2 ux = wpos.zy * per_m;
		vec2 uy = wpos.xz * per_m;
		vec2 uz = wpos.xy * per_m;
		c = texture(alb, ux).rgb * bw.x + texture(alb, uy).rgb * bw.y + texture(alb, uz).rgb * bw.z;
		vec3 o = texture(orm, ux).rgb * bw.x + texture(orm, uy).rgb * bw.y + texture(orm, uz).rgb * bw.z;
		ar = o.rg;
		mt = o.b * metal_k;
	}
	ALBEDO = c;
	AO = ar.x;
	ROUGHNESS = ar.y;
	METALLIC = mt;
}
"""
static var _rail_shader: Shader

## Materiał balustrady antresoli: metal jak `make_pbr("metal", 0.40, …, 0.7)` (rzut trójpłaszczyznowy w metrach świata) i odrzucanie pikseli
## zasłoniętych bryłami świata (`RAIL_SHADER`).
static func rail_material() -> ShaderMaterial:
	if _rail_shader == null:
		_rail_shader = PipeWarm.shader(RAIL_SHADER)
	var m := ShaderMaterial.new()
	m.shader = _rail_shader
	var ap := Level3D.PBR_DIR + "metal_albedo.png"
	var tex := ResourceLoader.exists(ap) and not "--noworldpbr" in OS.get_cmdline_user_args()
	m.set_shader_parameter("use_tex", tex)
	if tex:
		m.set_shader_parameter("alb", load(ap))
		if ResourceLoader.exists(Level3D.PBR_DIR + "metal_orm.png"):
			m.set_shader_parameter("orm", load(Level3D.PBR_DIR + "metal_orm.png"))
	return m

## Prostopadłościany (AABB), które zasłaniają balustradę `MezzanineRails` pod `parent` — wołane po budowie brył budynków (`Building3D.build`).
## Bez balustrady nic nie robi. Zwraca liczbę przekazanych brył (test).
static func set_rail_occluders(parent: Node3D, boxes: Array) -> int:
	var mi := parent.get_node_or_null("MezzanineRails") as MultiMeshInstance3D
	if mi == null or not (mi.material_override is ShaderMaterial):
		return 0
	var lo := PackedVector4Array()
	var hi := PackedVector4Array()
	var near := mi.get_aabb().grow(RAIL_OCC_REACH)          # kamera stoi przy graczu: dalsze bryły nie wejdą między poręcz a kamerę
	for b: AABB in boxes:
		if b.position.x > near.end.x or b.end.x < near.position.x or b.position.y > near.end.y or b.end.y < near.position.y:
			continue
		if lo.size() >= RAIL_OCC_MAX:
			push_warning("Level3D: więcej niż %d brył przed balustradą — reszta pominięta" % RAIL_OCC_MAX)
			break
		lo.append(Vector4(b.position.x, b.position.y, b.position.z, 0.0))
		hi.append(Vector4(b.end.x, b.end.y, b.end.z, 0.0))
	var n := lo.size()
	lo.resize(RAIL_OCC_MAX)
	hi.resize(RAIL_OCC_MAX)
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("occ_lo", lo)
	m.set_shader_parameter("occ_hi", hi)
	m.set_shader_parameter("occ_n", n)
	return n
static func _mezzanine_rail(out: Array, x0: float, x1: float, y: float, dh: float) -> void:
	var z := dh - 0.05
	var n := maxi(1, roundi((x1 - x0) / Level3D.T))
	for i in n + 1:
		var x := clampf(x0 + (x1 - x0) * float(i) / float(n), x0 + RAIL_T, x1 - RAIL_T)
		out.append(Timber3D._span_box(Vector3(x - RAIL_T * 0.5, y, z - RAIL_T * 0.5), Vector3(x + RAIL_T * 0.5, y + RAIL_H, z + RAIL_T * 0.5)))
	for yy in [RAIL_H, RAIL_H * 0.5]:
		out.append(Timber3D._span_box(Vector3(x0, y + yy - RAIL_T, z - RAIL_T * 0.5), Vector3(x1, y + yy, z + RAIL_T * 0.5)))
	out.append(Timber3D._span_box(Vector3(x0, y, z - 0.01), Vector3(x1, y + 0.1, z + 0.01)))      # krawężnik

## Czy krata leży w wysuniętej płycie stropu lub podłogi (w płytkim przekroju podziemi nie ma żadnej).
static func _in_shell_band(c: int, r: int) -> bool:
	for e: Dictionary in shell_bands:
		if c < int(e["c0"]) or c > int(e["c1"]):
			continue
		var on_floor := r == int(e["r1"])
		if not on_floor and r != int(e["r0"]):
			continue
		if not shallow_band(e):
			return true
	return false

## Kafle pominięte (`shell_skip`, podziemia bez pierwszego planu) nie są przekrojem: woda w niecce podłogi i belka pod stropem kończą się
## na DEPTH_FRONT jak bryła kafla (od 1.7.652 nie ma płyty podłogi, na której ciecz leżała do SHELL_Z).
static func in_shell(c: int, r: int) -> bool:
	var k := Vector2i(c, r)
	return shell_cells.has(k) and not shell_skip.has(k)

## Przód bryły kafla (z): SHELL_Z w strefie przekroju, inaczej DEPTH_FRONT.
static func front_z(c: int, r: int) -> float:
	return SHELL_Z if in_shell(c, r) else Level3D.DEPTH_FRONT

## Czy kafel (c, r) dostaje płytę ściany tła (`build_level`): tło `b` albo wnętrze przed nim, poza otworami wnęk (`niches3d.gd`).
static func back_wall_at(rows: Array, c: int, r: int) -> bool:
	var ch := Level3D._ch(rows, c, r)
	return (ch == "b" or Level3D._wall_behind(rows, c, r)) and not niche_cells.has(Vector2i(c, r))
