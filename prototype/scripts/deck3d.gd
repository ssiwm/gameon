extends RefCounted
## Pokłady kładek i ich podparcie (wydzielone z `level3d.gd`): deski i legary (`plank_deck_parts`), nogi, zastrzały i wsporniki na ścianie
## (`deck_supports`, `deck_brackets`) — każdy pokład ma na czym stać, także nad cieczą i w szybie.

const Level3D := preload("res://scripts/level3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")

## Pokład z desek `-`: deski w poprzek drogi na dwóch legarach. Do 1.7.943 był to model z poszarpanymi krawędziami i nierównym spodem: jego
## przednie lico leży przed latarką (z = 0,65 m, światło ok. 0,55 m), więc w ciemności świeciły tylko sterczące drzazgi i pomost wyglądał
## jak wiszący pas gruzu (przegląd otoczenia 2026-12-21, B1 kol. 48). Prosta krawędź czyta się w latarce jako belka, a cofnięty przedni legar
## łapie światło. Wierzch, grubość (DECK_H) i przednia krawędź (chwyt dłoni, `char3d.gd` MANTLE_EDGE_Z) jak w modelu.
const PLANK_HALF := 0.648                  ## m: pół głębokości pokładu
const PLANK_W := 0.178                     ## m: szerokość deski ze szczeliną (na ciąg wypada całkowita liczba desek)
const PLANK_T := 0.05                      ## m: grubość deski
const PLANK_GAP := Vector2(0.008, 0.018)   ## m: szczelina między deskami
const PLANK_OFF := 0.02                    ## m: deska najwyżej o tyle krótsza z każdego końca
const PLANK_DROP := 0.005                  ## m: deska leży najwyżej tyle niżej od wierzchu pokładu
const JOIST_W := 0.08                      ## m: szerokość legara
const JOIST_Z := [-0.44, 0.26]             ## m: osie legarów w głąb; przedni za światłem latarki, nie przed nim

## Deski i legary ciągu `-` od kolumny `c0` do `c1` (wyłącznie) w wierszu `r`: {"planks", "joists"} jako przekształcenia pudeł 1×1×1.
static func plank_deck_parts(r: int, c0: int, c1: int) -> Dictionary:
	var x0 := float(c0) * Level3D.T
	var w := float(c1 - c0) * Level3D.T
	var top := -float(r) * Level3D.T + 0.01
	var under := top - float(Level3D.DECK_H["-"]) * Level3D.T
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(c0, r))
	var planks: Array = []
	var n := maxi(1, int(round(w / PLANK_W)))
	var step := w / float(n)
	for i in n:
		var gap := rng.randf_range(PLANK_GAP.x, PLANK_GAP.y)
		var yt := top - rng.randf() * PLANK_DROP
		var za := -PLANK_HALF + rng.randf() * PLANK_OFF
		var zb := PLANK_HALF - rng.randf() * PLANK_OFF
		var xa := x0 + step * float(i)
		planks.append(Timber3D._span_box(Vector3(xa + gap * 0.5, yt - PLANK_T, za), Vector3(xa + step - gap * 0.5, yt, zb)))
	var joists: Array = []
	for z: float in JOIST_Z:
		joists.append(Timber3D._span_box(Vector3(x0 + 0.02, under, z - JOIST_W * 0.5), Vector3(x0 + w - 0.02, top - PLANK_T, z + JOIST_W * 0.5)))
	return {"planks": planks, "joists": joists}

const DECK_LEG_EVERY := 4                  ## kafli: najwyżej tyle między nogami pomostu
const DECK_LEG_REACH := 9                  ## kafli: najdalej tyle w dół do gruntu / pomostu (noga) albo w górę do stropu (wieszak)
const DECK_LEG_W := {"-": 0.16, "=": 0.12} ## m: przekrój nogi (drewno pod deskami, stal pod kratą)
const DECK_ROD_W := 0.04                   ## m: pręt wieszaka
const DECK_KNEE := 0.9                     ## m: najdłuższy zastrzał nogi pomostu (45°)
const DECK_KNEE_K := 0.3                   ## zastrzał = tyle wysokości spodu pokładu nad oparciem, w granicach 0,5–DECK_KNEE (2,5 m → 0,75 m)
const DECK_KNEE_FROM := 1.2                ## m: niższa noga zastrzałów nie ma
const DECK_ARM := 3                        ## kafli: krótszy pomost trzyma się samym końcem w bryle, dłuższy dostaje też podpory
const BRACKET_WALL_Z := -Level3D.DEPTH_BACK - 0.05 ## m: konsola pomostu wchodzi tak głęboko w ścianę tła (lico ok. −2,1 m, z tynkiem i skałą różnie)
const BRACKET_FACE_Z := -2.08              ## m: przód słupka i blachy konsoli na licu ściany
const BRACKET_DROP := 0.95                 ## m: zastrzał konsoli schodzi tyle pod belkę
const BRACKET_W := {"-": 0.14, "=": 0.08}  ## m: przekrój belki konsoli (drewno pod deskami, stal pod kratą)
const BRACKET_STRUT := {"-": 0.10, "=": 0.06}
const BRACKET_ROCK_Z := -2.75              ## m: to samo przy skale z modeli (`skin_cells`), której lico faluje między −2,3 a −3,3 m: belka, słupek
const BRACKET_ROCK_DROP := 1.35            ## i blacha sięgają do SKIN_RIB_BACK, a dłuższy zastrzał schodzi niżej

## Czy kafel (c, r) obok pomostu trzyma jego koniec: bryła, słup albo wypełnienie ściany. Nie ściana szczytowa budynku 3D: mur ma 0,4 m przy
## zewnętrznej krawędzi kafla, więc pomost kończy się 0,9 m przed nim (hala Żyły). Strop budynku trzyma jak bryła.
static func _deck_end_held(rows: Array, c: int, r: int) -> bool:
	var ch := Level3D._ch(rows, c, r)
	return ch == "w" or ((Level3D.is_solid_ch(ch) or Level3D.is_wall_fill(ch)) and not _gable_cell(c, r))

static func _gable_cell(c: int, r: int) -> bool:
	if not Shell3D.bld_cells.has(Vector2i(c, r)):
		return false
	for b: Dictionary in Shell3D.buildings:
		if (c == int(b["c0"]) or c == int(b["c1"])) and r > int(b["r0"]) and r < int(b["r1"]):
			return true
	return false

## Pomost jednym końcem w bryle, drugim w powietrzu, bez ściany tła i słupów (1.3: podesty przy skrzyniach i skarpie): −1 — trzyma lewy koniec,
## 1 — prawy, 0 — nie ten przypadek. Do 1.7.943 sześć takich pomostów po 3–7 kafli wisiało za sam koniec.
static func deck_arm(rows: Array, r: int, c0: int, c1: int) -> int:
	if c1 - c0 + 1 < DECK_ARM:
		return 0
	var l := Level3D.is_solid_ch(Level3D._ch(rows, c0 - 1, r)) and _deck_end_held(rows, c0 - 1, r)
	var rt := Level3D.is_solid_ch(Level3D._ch(rows, c1 + 1, r)) and _deck_end_held(rows, c1 + 1, r)
	if l == rt:
		return 0
	var far := c1 + 1 if l else c0 - 1
	if Level3D._ch(rows, far, r) == "b" or _deck_end_held(rows, far, r):
		return 0
	for k in range(c0 - 1, c1 + 2):
		for q in [r - 1, r + 1]:
			var n := Level3D._ch(rows, k, q)
			if n == "w" or (n == "b" and k >= c0 and k <= c1):
				return 0
	return -1 if l else 1

## Luki pomostu na słupach mapy (`w`) poza ścianą tła: [[c0, c1, kolumna podpory, wieszak?]]. Koniec wysunięty o 3 kafle i więcej za ostatni
## słup dostaje nogę (1.1 kol. 113), przęsło dłuższe niż DECK_LEG_EVERY + 1 — pręt od dachu w środku (1.3 kol. 173–181, arena pod spodem
## zostaje wolna). Do 1.7.943 te deski leżały na samych słupach. Przy ścianie lukę zamyka konsola (`deck_brackets`).
static func deck_gaps(rows: Array, r: int, c0: int, c1: int) -> Array:
	var posts: Array = []
	for k in range(c0, c1 + 1):
		if Level3D._ch(rows, k, r - 1) == "w" or Level3D._ch(rows, k, r + 1) == "w":
			posts.append(k)
	if posts.is_empty():
		return []
	var out: Array = []
	if int(posts[0]) - c0 >= DECK_ARM and not _deck_end_held(rows, c0 - 1, r) and not _bracket_wall(rows, c0, r):
		out.append([c0, int(posts[0]), c0, false])
	if c1 - int(posts[-1]) >= DECK_ARM and not _deck_end_held(rows, c1 + 1, r) and not _bracket_wall(rows, c1, r):
		out.append([int(posts[-1]), c1, c1, false])
	for i in range(1, posts.size()):
		var a: int = posts[i - 1]
		var b: int = posts[i]
		if b - a > DECK_LEG_EVERY + 1 and not _bracket_wall(rows, (a + b) >> 1, r):
			out.append([a, b, (a + b) >> 1, true])
	return out

## Pomost bez żadnej podpory: oba końce w powietrzu, bez ściany (`b`, bryła) obok, nad ani pod nim i bez słupa `w` przy nim.
static func deck_is_free(rows: Array, ch: String, r: int, c0: int, c1: int) -> bool:
	for e: int in [c0 - 1, c1 + 1]:
		if Level3D._ch(rows, e, r) == "b" or _deck_end_held(rows, e, r):
			return false                                    # obok ściana, tło, słup albo okno / przegroda w ścianie — pomost się o nie opiera
	for k in range(c0 - 1, c1 + 2):
		if Level3D._ch(rows, k, r - 1) == "w" or Level3D._ch(rows, k, r + 1) == "w":
			return false
		if k >= c0 and k <= c1 and (Level3D._ch(rows, k, r - 1) == "b" or Level3D._ch(rows, k, r + 1) == "b"):
			return false
	return true

## Podpory pomostów, które wisiały w powietrzu (schodki z pomostów, podesty w kopalni i w lesie): [{"r", "c0", "c1" (włącznie), "ch", "legs":
## [{"c", "x" (m), "kind": "stilt" — noga do gruntu / pomostu niżej w wierszu "to", "hang" — pręt do stropu w wierszu "to", "" — brak oparcia}]}].
## Nogi na końcach (0,3 m od krawędzi) i co najwyżej DECK_LEG_EVERY kafli; najpierw szukamy oparcia w dół, dopiero potem stropu nad pomostem.
static func deck_supports(rows: Array) -> Array:
	var out: Array = []
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	for r in nrows:
		var c := 0
		while c < cols:
			var ch := Level3D._ch(rows, c, r)
			if not Level3D.is_platform_ch(ch):
				c += 1
				continue
			var c1 := c
			while c1 + 1 < cols and Level3D._ch(rows, c1 + 1, r) == ch:
				c1 += 1
			var arm := deck_arm(rows, r, c, c1)
			if (arm != 0 or deck_is_free(rows, ch, r, c, c1)) and not Level3D.step_cells.has(Vector2i(c, r)):
				var cols_at: Array = [c]
				var span := c1 - c
				var nseg := int(ceil(float(span) / float(DECK_LEG_EVERY)))
				for i in range(1, nseg):
					cols_at.append(c + int(round(float(span) * float(i) / float(nseg))))
				if c1 != c:
					cols_at.append(c1)
				if arm != 0:                                            # koniec w bryle nogi nie potrzebuje
					cols_at.remove_at(0 if arm < 0 else cols_at.size() - 1)
				var legs: Array = []
				for k in cols_at:
					var x := (float(k) + 0.5) * Level3D.T
					if k == c and c1 != c:
						x = float(c) * Level3D.T + 0.3
					elif k == c1 and c1 != c:
						x = float(c1 + 1) * Level3D.T - 0.3
					var leg := {"c": k, "x": x, "kind": "", "to": -1}
					var g := r + 1
					while g < nrows and g - r <= DECK_LEG_REACH and not Level3D.is_solid_ch(Level3D._ch(rows, k, g)) and not Level3D.is_platform_ch(Level3D._ch(rows, k, g)):
						g += 1
					if g < nrows and g - r <= DECK_LEG_REACH:
						leg["kind"] = "stilt"
						leg["to"] = g
					else:
						var q := r - 1
						while q >= 0 and r - q <= DECK_LEG_REACH and not Level3D.is_solid_ch(Level3D._ch(rows, k, q)):
							q -= 1
						if q >= 0 and r - q <= DECK_LEG_REACH:
							leg["kind"] = "hang"
							leg["to"] = q
					legs.append(leg)
				out.append({"r": r, "c0": c, "c1": c1, "ch": ch, "legs": legs})
			elif not Level3D.step_cells.has(Vector2i(c, r)):
				for g: Array in deck_gaps(rows, r, c, c1):
					var k: int = g[2]
					var up: bool = g[3]
					var to := r - 1 if up else r + 1
					while to >= 0 and to < nrows and absi(to - r) <= DECK_LEG_REACH and not Level3D.is_solid_ch(Level3D._ch(rows, k, to)) and (up or not Level3D.is_platform_ch(Level3D._ch(rows, k, to))):
						to += -1 if up else 1
					if to < 0 or to >= nrows or absi(to - r) > DECK_LEG_REACH:
						continue
					var x := (float(k) + 0.5) * Level3D.T
					if not up:
						x = float(c) * Level3D.T + 0.3 if k == c else float(c1 + 1) * Level3D.T - 0.3
					elif Shell3D.bld_cells.has(Vector2i(k, to)):
						x = float(k) * Level3D.T                                    # dach budynku 3D: pręt pod płatwią, a te leżą na granicach kafli
					out.append({"r": r, "c0": g[0], "c1": g[1], "ch": ch, "legs": [{"c": k, "x": x, "kind": "hang" if up else "stilt", "to": to}]})
			c = c1 + 1
	return out

## Nogi i wieszaki pomostów z `deck_supports` (wcześniej pomosty wisiały w powietrzu). Noga stoi tuż za tylną krawędzią pokładu (jak słup przy kładce),
## pod pokładem wspornik w poprzek do przedniej krawędzi. Drewno pod deskami `-`, stal pod kratą `=`. Tylko widok — kolizja kładki bez zmian.
static func _build_deck_supports(parent: Node3D, rows: Array, steel: Material) -> void:
	var parts := deck_support_parts(rows)
	var wall := deck_bracket_parts(rows)
	Timber3D.build_timber(parent, "DeckTimber", (parts["-"] as Array) + (wall["-"] as Array))
	Level3D._multimesh(parent, BoxMesh.new(), (parts["="] as Array) + (wall["="] as Array), steel)

## Konsole pomostów przy ścianie tła (szyby, sztolnie, hale): [{"r", "c", "x" (m), "ch"}]. Do 1.7.943 wszystkie te pomosty wisiały 1,5 m przed
## ścianą, bo `deck_is_free` uznawał ścianę za podporę. Podporą końca jest bryła albo słup; koniec bez niej dostaje konsolę 0,3 m od krawędzi,
## a dalej co najwyżej DECK_LEG_EVERY kafli. Za konsolą musi stać ściana w wierszu pomostu i niżej (nie wnęka ani okno), inaczej przesuwa się
## ku środkowi pomostu. Bez krat, które w budynku 3D sięgają samej ściany (`build_level`).
static func deck_brackets(rows: Array) -> Array:
	var out: Array = []
	var cols: int = (rows[0] as String).length() if not rows.is_empty() else 0
	for r in rows.size():
		var c := 0
		while c < cols:
			var ch := Level3D._ch(rows, c, r)
			if not Level3D.DECK_H.has(ch):
				c += 1
				continue
			var c0 := c
			while c < cols and Level3D._ch(rows, c, r) == ch:
				c += 1
			var c1 := c - 1
			var k0 := Vector2i(c0, r)
			if Level3D.step_cells.has(k0) or Timber3D.tower_skip.has_point(k0) or (ch == "=" and (Shell3D.bld_back.has(k0) or Shell3D._in_shell_band(c0, r))):
				continue
			var held: Array = []                                # kolumny podpór: końce w bryle i słupy
			if _deck_end_held(rows, c0 - 1, r):
				held.append(c0)
			for k in range(c0, c1 + 1):
				if Level3D._ch(rows, k, r - 1) == "w" or Level3D._ch(rows, k, r + 1) == "w":
					held.append(k)
			if _deck_end_held(rows, c1 + 1, r):
				held.append(c1)
			var want: Array = []
			if held.is_empty() or int(held[0]) != c0:
				want.append(c0)
			if (held.is_empty() or int(held[-1]) != c1) and c1 != c0:
				want.append(c1)
			var at := held + want
			at.sort()
			for i in range(1, at.size()):
				var span := int(at[i]) - int(at[i - 1])
				var nseg := int(ceil(float(span) / float(DECK_LEG_EVERY)))
				for q in range(1, nseg):
					want.append(int(at[i - 1]) + int(round(float(span) * float(q) / float(nseg))))
			var used := {}
			for k: int in want:
				var dir := signi(c0 + c1 - 2 * k)
				var kk := k
				while dir != 0 and not _bracket_wall(rows, kk, r) and signi(c0 + c1 - 2 * kk) == dir:
					kk += dir                                       # wnęka bywa szersza niż kafel (1.2 kol. 211–213)
				if used.has(kk) or not _bracket_wall(rows, kk, r):
					continue
				used[kk] = true
				var x := (float(kk) + 0.5) * Level3D.T
				if kk == c0 and c1 != c0:
					x = float(c0) * Level3D.T + 0.3
				elif kk == c1 and c1 != c0:
					x = float(c1 + 1) * Level3D.T - 0.3
				out.append({"r": r, "c": kk, "x": x, "ch": ch})
	return out

static func _bracket_wall(rows: Array, c: int, r: int) -> bool:
	return Shell3D.back_wall_at(rows, c, r) and Shell3D.back_wall_at(rows, c, r + 1)

## Belki konsol z `deck_brackets`: {"-": [Transform3D pudła], "=": […], "list": [[belka, zastrzał, wpis]] (testy)}. Belka leży pod pokładem
## od jego przodu do ściany, zastrzał idzie od ściany pod jego tylną krawędź, na licu ściany słupek (drewno) albo blacha (stal).
## `loose` — zamiast wszystkich tylko konsole kładek z `loose_decks`; wpis listy ma wtedy na końcu słupek.
static func deck_bracket_parts(rows: Array, loose := false) -> Dictionary:
	var parts := {"-": [], "=": [], "list": []}
	for b: Dictionary in deck_brackets(rows):
		var ch: String = b["ch"]
		if _loose_at(rows, int(b["c"]), int(b["r"])) != loose:
			continue
		var x: float = b["x"]
		var w: float = BRACKET_W[ch]
		var dh := Level3D.deck_half(ch)
		var under: float = -float(int(b["r"])) * Level3D.T - float(Level3D.DECK_H[ch]) * Level3D.T + 0.01
		var rock := Level3D.skin_cells.has(Vector2i(int(b["c"]), int(b["r"]))) or Level3D.skin_cells.has(Vector2i(int(b["c"]), int(b["r"]) + 1))
		var zw := Level3D.SKIN_RIB_BACK if rock else BRACKET_WALL_Z
		var zf := BRACKET_ROCK_Z if rock else BRACKET_FACE_Z
		var beam := Timber3D._span_box(Vector3(x - w * 0.5, under - w, zw), Vector3(x + w * 0.5, under + 0.005, dh - 0.12))
		var y1 := under - w * 0.5
		var y0 := y1 - (BRACKET_ROCK_DROP if rock else BRACKET_DROP)
		var strut := Timber3D._strut(Vector3(x, y0, zf - 0.06), Vector3(x, y1, minf(-dh + 0.1, -0.52)), BRACKET_STRUT[ch])
		var list: Array = parts[ch]
		list.append(beam)
		list.append(strut)
		if ch == "-":
			list.append(Timber3D._span_box(Vector3(x - w * 0.5, y0 - 0.18, zw), Vector3(x + w * 0.5, under - w, zf)))
		else:
			for y: float in [y1, y0]:
				list.append(Timber3D._span_box(Vector3(x - 0.11, y - 0.13, zw), Vector3(x + 0.11, y + 0.13, zf - 0.02)))
		(parts["list"] as Array).append([beam, strut, b, list[-1]] if loose else [beam, strut, b])
	return parts

## Czy pomost w kaflu (c, r) należy do kładek z `loose_decks`.
static func _loose_at(rows: Array, c: int, r: int) -> bool:
	if Timber3D.loose_decks.is_empty() or Level3D._ch(rows, c, r) != "-":
		return false
	while Level3D._ch(rows, c - 1, r) == "-":
		c -= 1
	return Timber3D.loose_decks.has(Vector2i(c, r))

## Belki podpór pomostów: {"-": [Transform3D pudła 1×1×1], "=": […], "caps", "knees", "feet", "legs": te same belki z podziałem (testy)}.
## Od 1.7.938 pod tylną krawędzią pokładu na nogach leży oczep, a zastrzały (0,3 wysokości nogi, 0,5–0,9 m; środkowe nogi w obie strony)
## kończą się w nim — wcześniej kończyły się 7 cm pod deskami, 0,6 m od nogi, i niczego nie podpierały. Noga na suchym gruncie stoi na
## podkładce, a w cieczy sięga pod dno niecki.
static func deck_support_parts(rows: Array) -> Dictionary:
	var parts := {"-": [], "=": [], "caps": [], "knees": [], "feet": [], "legs": []}
	for d in deck_supports(rows):
		if Timber3D.tower_skip.has_point(Vector2i(int(d["c0"]), int(d["r"]))):
			continue
		var ch: String = d["ch"]
		var r: int = d["r"]
		var dh := Level3D.deck_half(ch)
		var w: float = DECK_LEG_W[ch]
		var z := -(dh + w * 0.5) + Level3D.POST_BITE
		var under: float = -float(r) * Level3D.T - float(Level3D.DECK_H[ch]) * Level3D.T + 0.01
		var x_lo := float(int(d["c0"])) * Level3D.T
		var x_hi := float(int(d["c1"]) + 1) * Level3D.T
		var list: Array = parts[ch]
		var stilts := (d["legs"] as Array).filter(func(l: Dictionary) -> bool: return l["kind"] == "stilt")
		var cap := Transform3D()
		if not stilts.is_empty():                                # oczep: górą 1 cm w pokładzie, w głąb na zakład z jego tylną krawędzią
			cap = Timber3D._span_box(Vector3(x_lo + 0.05, under - w, z - w * 0.5), Vector3(x_hi - 0.05, under, z + w * 0.5))
			list.append(cap)
			parts["caps"].append([cap, d])
		for leg in d["legs"]:
			var x: float = leg["x"]
			var kind: String = leg["kind"]
			if kind == "":
				continue
			list.append(Timber3D._span_box(Vector3(x - w * 0.5, under - w, z - w * 0.5), Vector3(x + w * 0.5, under, dh - 0.05)))        # wspornik pod pokładem
			if kind == "stilt":
				var to: int = leg["to"]
				var gy := -float(to) * Level3D.T
				var tch := Level3D._ch(rows, int(leg["c"]), to)
				var post := Timber3D._span_box(Vector3(x - w * 0.5, Timber3D.post_foot_y(tch, gy), z - w * 0.5), Vector3(x + w * 0.5, under, z + w * 0.5))
				list.append(post)
				parts["legs"].append([post, gy, tch])
				if under - gy > DECK_KNEE_FROM:
					for k: Transform3D in Timber3D.knees(x, under - w * 0.5, z, x_lo + 0.1, x_hi - 0.1, clampf((under - gy) * DECK_KNEE_K, 0.5, DECK_KNEE), w * 0.7):
						list.append(k)
						parts["knees"].append([k, post, cap])
				for p: Transform3D in Timber3D.post_pad(tch, x, gy, z, Timber3D.FOOT[ch]):
					list.append(p)
					parts["feet"].append([p, post, gy])
			else:
				var top := -float(int(leg["to"]) + 1) * Level3D.T
				list.append(Timber3D._span_box(Vector3(x - DECK_ROD_W * 0.5, under - w, z - DECK_ROD_W * 0.5), Vector3(x + DECK_ROD_W * 0.5, top, z + DECK_ROD_W * 0.5)))
	return parts
