extends RefCounted
## Dachy, wiaty, belki i stopy ścian poziomu (wydzielone z `level3d.gd`): z tablicy wierszy mapy liczą układ konstrukcji (`roof_runs`, `shed_posts`)
## i budują z niej bryły z drewna i blachy. Belki z krawędziami i ułamane końce (`timber_mesh`, `timber_broken`) biorą stąd także drezyna i niszczone elementy.

const Level3D := preload("res://scripts/level3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")

const ROOF_SHEET := 0.05                   ## m: grubość arkusza blachy (góra arkusza = góra kafla, po której się chodzi)
const ROOF_EAVE := 0.35                    ## m: okap ku kamerze przed przednią krawędzią bryły; z boków (wolne końce szopy) — tyle samo
const ROOF_PURLIN_Z := [-2.05, -0.65, 0.8] ## m: płatwie pod blachą wzdłuż dachu
const ROOF_PURLIN_STEP := 1.45             ## m: kolejne płatwie przed ROOF_PURLIN_Z, gdy przekrój (F2b) wysuwa dach ku kamerze
const ROOF_TRUSS := 2                      ## co tyle kafli wiązar (pas dolny w poprzek dachu + słupki pod płatwiami)
const ROOF_SPAN := 5                       ## szopa: najwyżej tyle kafli między podporami
const ROOF_POST := 0.26                    ## m: przekrój drewnianego słupa szopy
const ROOF_KNEE := 1.0                     ## m: zastrzał szopy — od słupa tyle w dół i tyle w bok do oczepu; przy końcu dachu krótszy (`knees`)
const ROOF_POST_FRONT := 0.82              ## m: przednie słupy szopy pod płatwią przy okapie (za krawędzią bryły)

## Dachy z blachy (`is_roof_cell`): poziome ciągi kafli dachu [{"r", "c0", "c1" (włącznie), "steel" — oparty o ściany `C` (wiązary stalowe; inaczej
## drewniana szopa), "posts" — kolumny podpór szopy: słupy mapy pod dachem i dodane co najwyżej ROOF_SPAN kafli, gdzie pod dachem do gruntu jest pusto}].
static func roof_runs(rows: Array) -> Array:
	var out: Array = []
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	for r in nrows:
		var c := 0
		while c < cols:
			if not Level3D.is_roof_cell(rows, c, r) or Shell3D.bld_cells.has(Vector2i(c, r)):
				c += 1
				continue
			var c1 := c
			while c1 + 1 < cols and Level3D.is_roof_cell(rows, c1 + 1, r) and not Shell3D.bld_cells.has(Vector2i(c1 + 1, r)):
				c1 += 1
			var steel := Level3D._ch(rows, c - 1, r) == "C" or Level3D._ch(rows, c1 + 1, r) == "C"
			var posts: Array = []
			if not steel:
				var last := c - ROOF_SPAN                       # pierwsza podpora najpóźniej przy lewym końcu
				for k in range(c, c1 + 1):
					var mapped := Level3D._ch(rows, k, r + 1) == "w"
					var due := k - last >= ROOF_SPAN or k == c1
					if mapped or (due and roof_ground(rows, k, r) > 0):
						posts.append(k)
						last = k
			out.append({"r": r, "c0": c, "c1": c1, "steel": steel, "posts": posts})
			c = c1 + 1
	return out

## Dach i podłoga strażnicy: ciągi skrzyń `M` tuż nad nogami wieży (`frame_role` "tower") — [{"r", "c0", "c1" (włącznie), "roof": nad nimi niebo
## (dach z blachy), inaczej podłoga piętra (deski)}]. W 3D były to rdzawe pudła kafla (dach 14 × 1,3 m); teraz rysuje je `_build_roofs`.
static func tower_slabs(rows: Array) -> Array:
	var out: Array = []
	var seen := {}
	for run in Level3D.post_runs(rows):
		if Level3D.frame_role(rows, run) != "tower":
			continue
		var r: int = int(run["r0"]) - 1
		var c: int = run["c"]
		var a := c                                              # ciąg w tym wierszu: skrzynie i właz (kładka) między nimi
		while Level3D._ch(rows, a - 1, r) == "M" or Level3D.is_platform_ch(Level3D._ch(rows, a - 1, r)):
			a -= 1
		var z := c
		while Level3D._ch(rows, z + 1, r) == "M" or Level3D.is_platform_ch(Level3D._ch(rows, z + 1, r)):
			z += 1
		var k := a
		while k <= z:                                           # osobne ciągi samych `M` (właz zostaje kładką)
			if Level3D._ch(rows, k, r) != "M":
				k += 1
				continue
			var k1 := k
			while k1 + 1 <= z and Level3D._ch(rows, k1 + 1, r) == "M":
				k1 += 1
			var key := Vector2i(k, r)
			if not seen.has(key):
				seen[key] = true
				var sky := true
				for q in range(k, k1 + 1):
					if Level3D._ch(rows, q, r - 1) != ".":
						sky = false
				out.append({"r": r, "c0": k, "c1": k1, "roof": sky})
			k = k1 + 1
	return out

## Zasięg dachu w x (m): od kafla `c0` do końca `c1`, z okapem ROOF_EAVE z boku, gdzie obok nie ma bryły ani kładki.
static func roof_x(rows: Array, run: Dictionary) -> Vector2:
	var r: int = run["r"]
	var lo := Level3D._ch(rows, int(run["c0"]) - 1, r)
	var hi := Level3D._ch(rows, int(run["c1"]) + 1, r)
	return Vector2(float(int(run["c0"])) * Level3D.T - (0.0 if Level3D.is_solid_ch(lo) or Level3D.is_platform_ch(lo) else ROOF_EAVE),
			float(int(run["c1"]) + 1) * Level3D.T + (0.0 if Level3D.is_solid_ch(hi) or Level3D.is_platform_ch(hi) else ROOF_EAVE))

## Słupy szopy `run` (pas dolny wiązara o grubości `bar`): {"all": belki, "posts": [[słup, wierzch gruntu, kafel]], "knees": [[zastrzał, słup]],
## "feet": [[podwalina, słup, wierzch gruntu]]}. Zastrzały idą w stronę dachu do osi oczepu (przy końcu dachu krótsze), pod słupem na suchym
## gruncie leży podwalina, a w cieczy słup sięga pod dno niecki (do 1.7.937 kończył się 6 cm pod taflą).
static func shed_posts(rows: Array, run: Dictionary, bar: float) -> Dictionary:
	var out := {"all": [], "posts": [], "knees": [], "feet": []}
	var xr := roof_x(rows, run)
	var y_bot := -float(int(run["r"]) + 1) * Level3D.T
	for k in run["posts"]:
		var g := roof_ground(rows, int(k), int(run["r"]))
		if g < 0:
			continue
		var px := (float(k) + 0.5) * Level3D.T
		var gy := -float(g) * Level3D.T
		var gch := Level3D._ch(rows, int(k), g)
		for pz: float in [Level3D.POST_Z, ROOF_POST_FRONT]:
			var post := _span_box(Vector3(px - ROOF_POST * 0.5, post_foot_y(gch, gy), pz - ROOF_POST * 0.5), Vector3(px + ROOF_POST * 0.5, y_bot, pz + ROOF_POST * 0.5))
			out["all"].append(post)
			out["posts"].append([post, gy, gch])
			for kn: Transform3D in knees(px, y_bot + bar * 0.7, pz, xr.x + 0.1, xr.y - 0.1, ROOF_KNEE, ROOF_POST * 0.55):
				out["all"].append(kn)
				out["knees"].append([kn, post])
			for pad: Transform3D in post_pad(gch, px, gy, pz, FOOT["roof"]):
				out["all"].append(pad)
				out["feet"].append([pad, post, gy])
	return out

## Wiersz gruntu pod dachem w kolumnie `c` (pierwszy lity kafel pod `r`), gdy po drodze nie ma bryły ani kładki; −1, gdy kolumna nie nadaje się na słup.
static func roof_ground(rows: Array, c: int, r: int) -> int:
	for k in range(r + 1, rows.size()):
		var n := Level3D._ch(rows, c, k)
		if Level3D.is_solid_ch(n):
			return k if k > r + 1 else -1
		if Level3D.is_platform_ch(n) or n == "b":
			return -1
	return -1

## Pudło od rogu a do rogu b (przekształcenie pudła 1×1×1).
static func _span_box(a: Vector3, b2: Vector3) -> Transform3D:
	return Transform3D(Basis().scaled((b2 - a).abs()), (a + b2) * 0.5)

## Belka od punktu a do b (przekrój `w` × `w`), jako przekształcenie pudła 1×1×1.
static func _strut(a: Vector3, b2: Vector3, w: float) -> Transform3D:
	var d := b2 - a
	var up := d.normalized()
	var side := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.BACK
	var zx := side.cross(up).normalized()
	var xx := up.cross(zx).normalized()
	return Transform3D(Basis(xx * w, up * d.length(), zx * w), (a + b2) * 0.5)

## m: podkładka pod nogą pomostu (drewno, `-`), blacha pod nogą kraty (`=`), podwalina słupa wiaty (`roof`)
const FOOT := {"-": Vector3(0.48, 0.10, 0.26), "=": Vector3(0.30, 0.03, 0.22), "roof": Vector3(0.50, 0.12, 0.44)}
const FOOT_SINK := 0.03                    ## m: tyle podkładka siedzi w gruncie
## m: noga w cieczy sięga tyle pod wierzch kafla — pod najgłębsze dno niecki (`_run_profile`: błoto do 0,60 × 1,25 m, woda i olej do 1,20 × 1,25 m);
## niżej chowa ją bryła gruntu. Do 1.7.937 kończyła się 6 cm pod taflą i wisiała w wodzie.
const LIQUID_POST_SINK := {"m": 0.8, "O": 1.6, "~": 1.6}
const KNEE_MIN := 0.45                     ## m: krótszego zastrzału nie stawiamy

## Dół nogi albo słupa na kaflu `ch` o wierzchu `gy`: w cieczy pod dnem niecki, w bryle 0,1 m w głąb.
static func post_foot_y(ch: String, gy: float) -> float:
	if LIQUID_POST_SINK.has(ch):
		return gy - float(LIQUID_POST_SINK[ch])
	return gy - (0.1 if Level3D.is_solid_ch(ch) else 0.0)

## Podkładka (rozmiar `s`) pod nogą w (x, z) na suchym kaflu `ch` o wierzchu `gy`; w cieczy i w powietrzu nic.
static func post_pad(ch: String, x: float, gy: float, z: float, s: Vector3) -> Array:
	if not Level3D.is_solid_ch(ch) or LIQUID_POST_SINK.has(ch):
		return []
	return [_span_box(Vector3(x - s.x * 0.5, gy - FOOT_SINK, z - s.z * 0.5), Vector3(x + s.x * 0.5, gy - FOOT_SINK + s.y, z + s.z * 0.5))]

## Zastrzały pod 45° od nogi w x do osi oczepu na wysokości `y_cap`, w obie strony, każdy najwyżej `knee`, ale nie za [lo, hi]; krótszy niż
## KNEE_MIN odpada. Górny koniec leży na osi oczepu, więc jego rogi (± w / √2) siedzą w belce.
static func knees(x: float, y_cap: float, z: float, lo: float, hi: float, knee: float, w: float) -> Array:
	var out: Array = []
	for dir: float in [-1.0, 1.0]:
		var k := minf(knee, hi - x if dir > 0.0 else x - lo)
		if k >= KNEE_MIN:
			out.append(_strut(Vector3(x, y_cap - k, z), Vector3(x + dir * k, y_cap, z), w))
	return out

## Belki z drewna (nogi pomostów, szkielety wiat, strażnica, pomosty z natury). Tekstura `post` to lite drewno ze słojami wzdłuż osi V, więc
## siatka prowadzi V wzdłuż najdłuższego boku każdej belki. Do 1.7.907 belki były pudłami z rzutem tekstury z osi świata: słoje szły zawsze
## w tę samą stronę, a na słupie tekstura desek `plank` układała się w poziome rzędy i wyglądała jak cegły (przegląd świata 2026-12-19).
const TIMBER_PER_M := 0.9                  ## powtórzeń tekstury drewna na metr belki
const TIMBER_EDGE := 0.012                 ## m: zaokrąglenie krawędzi belki (najwyżej 1/5 jej grubości)
## Skręt słojów [m w bok na metr belki], w stronę losową dla belki. Bez niego na słupie ten sam sęk wracał co powtórzenie tekstury (1,1 m) w równym
## rzędzie; w prawdziwej tarcicy słoje też nie biegną równo z krawędzią.
const TIMBER_RUN := 0.09
const TIMBER_DECK := Color(1.14, 1.14, 1.20)      ## belki obok desek `plank`: ten sam jasny odcień co deski pokładu
const TIMBER_POST := Color(0.45, 0.40, 0.36)      ## belki przy słupach z modelu `post`: ciemne jak model (tekstura jest jaśniejsza)

## Siatka belek z pudeł 1 × 1 × 1 (`_span_box`, `_strut`): UV w metrach, słoje wzdłuż belki, każda belka z innego kawałka tekstury i w trochę
## innym odcieniu (kolor wierzchołków), krawędzie wzdłuż belki zaokrąglone normalnymi. Null, gdy nie ma ani jednej belki.
static func timber_mesh(xforms: Array, edge := TIMBER_EDGE) -> ArrayMesh:
	if xforms.is_empty():
		return null
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := 0
	for x: Transform3D in xforms:
		base = _timber_beam(st, base, x, edge)
	return st.commit() if base > 0 else null

## Jedna belka; zwraca liczbę wierzchołków siatki po jej dodaniu.
## `cut` — kawałek dłuższej deski: [ziarno deski, ile metrów deski jest nad kawałkiem]; rysunek słojów i odcień przechodzą wtedy przez cięcia.
static func _timber_beam(st: SurfaceTool, base: int, x: Transform3D, edge: float, cut := []) -> int:
	var ax := [x.basis.x, x.basis.y, x.basis.z]
	var sz := [(ax[0] as Vector3).length(), (ax[1] as Vector3).length(), (ax[2] as Vector3).length()]
	if minf(sz[0], minf(sz[1], sz[2])) < 0.001:
		return base
	var l := 0                                              # oś słojów: najdłuższy bok
	for i in 3:
		if float(sz[i]) > float(sz[l]) + 0.0005:
			l = i
	var a := (l + 1) % 3
	var b := (l + 2) % 3
	var ul: Vector3 = (ax[l] as Vector3) / float(sz[l])
	var ua: Vector3 = (ax[a] as Vector3) / float(sz[a])
	var ub: Vector3 = (ax[b] as Vector3) / float(sz[b])
	var hl := float(sz[l]) * 0.5
	var ha := float(sz[a]) * 0.5
	var hb := float(sz[b]) * 0.5
	var e := minf(edge, minf(ha, hb) * 0.4)
	# obwód przekroju: osiem punktów (każdy bok bez zaokrągleń krawędzi), z normalną swojego boku
	var ring := [[ha, -hb + e, ua], [ha, hb - e, ua], [ha - e, hb, ub], [-ha + e, hb, ub], [-ha, hb - e, -ua], [-ha, -hb + e, -ua], [-ha + e, -hb, -ub], [ha - e, -hb, -ub]]
	var h := absi(hash([Vector3i((x.origin * 64.0).round()), Vector3i(roundi(hl * 64.0), roundi(ha * 64.0), roundi(hb * 64.0))]) if cut.is_empty() else hash(cut[0]))
	var off := Vector2(float(h % 251) / 251.0, float((h / 251) % 241) / 241.0) / TIMBER_PER_M
	var shade := 0.84 + 0.24 * float((h / 7919) % 101) / 100.0
	var run := TIMBER_RUN * (1.0 if (h / 13) % 2 == 0 else -1.0)
	var slip := float(sz[l]) * run                           # przesunięcie rysunku słojów w bok na całej długości
	if not cut.is_empty():
		off += Vector2(run, 1.0) * float(cut[1])
	var col := Color(shade, shade, shade)
	var face := Color(shade * 0.72, shade * 0.70, shade * 0.68)   # czoło belki: ciemniejsze (drewno w przekroju chłonie wodę i brud)
	var u := 0.0
	for k in 8:
		var p0: Array = ring[k]
		var p1: Array = ring[(k + 1) % 8]
		var q0: Vector3 = x.origin + ua * float(p0[0]) + ub * float(p0[1])
		var q1: Vector3 = x.origin + ua * float(p1[0]) + ub * float(p1[1])
		var du := q0.distance_to(q1)
		var uv0 := off + Vector2(u, 0.0)
		var uv1 := off + Vector2(u + du, float(sz[l]))
		base = _timber_quad(st, base, [q0 + ul * hl, q1 + ul * hl, q1 - ul * hl, q0 - ul * hl], [p0[2], p1[2], p1[2], p0[2]],
			[uv0, Vector2(uv1.x, uv0.y), uv1 + Vector2(slip, 0.0), Vector2(uv0.x + slip, uv1.y)], (q1 - q0) / maxf(du, 1e-5), -ul, col)
		u += du
	for s: float in [1.0, -1.0]:                             # czoła: ośmiokąt jako trzy czworokąty
		var pt := func(i: int) -> Vector3: return x.origin + ua * float(ring[i][0]) + ub * float(ring[i][1]) + ul * (hl * s)
		var tx := func(i: int) -> Vector2: return off + Vector2(float(ring[i][0]), float(ring[i][1]))
		for f in [[0, 1, 2, 7], [7, 2, 3, 6], [6, 3, 4, 5]]:
			base = _timber_quad(st, base, [pt.call(f[0]), pt.call(f[1]), pt.call(f[2]), pt.call(f[3])], [ul * s, ul * s, ul * s, ul * s],
				[tx.call(f[0]), tx.call(f[1]), tx.call(f[2]), tx.call(f[3])], ua, ub, face)
	return base

## Czworokąt belki: punkty po kolei dookoła, kierunki rosnącego U (`du`) i V (`dv`) tekstury na powierzchni.
static func _timber_quad(st: SurfaceTool, base: int, p: Array, n: Array, uv: Array, du: Vector3, dv: Vector3, col: Color) -> int:
	for k in 4:
		var nk: Vector3 = n[k]
		var tg := (du - nk * du.dot(nk)).normalized()
		st.set_normal(nk)
		st.set_tangent(Plane(tg, 1.0 if nk.cross(tg).dot(dv) < 0.0 else -1.0))
		st.set_uv(uv[k])
		st.set_color(col)
		st.add_vertex(p[k])
	var out: Vector3 = (n[0] as Vector3) + (n[1] as Vector3)
	var flip := ((p[1] as Vector3) - (p[0] as Vector3)).cross((p[2] as Vector3) - (p[0] as Vector3)).dot(out) > 0.0      # przód: zgodnie z ruchem wskazówek zegara
	for k: int in ([0, 2, 1, 0, 3, 2] if flip else [0, 1, 2, 0, 2, 3]):
		st.add_index(base + k)
	return base + 4

## Jedna belka o wymiarach `size` wokół środka (rekwizyty: stemple, ramy okien i wykopów).
static func timber_box(size: Vector3) -> ArrayMesh:
	return timber_mesh([Transform3D(Basis.from_scale(size), Vector3.ZERO)])

## Deska albo jej kawałek o wymiarach `size` wokół środka: ten sam `seed` — ta sama deska (odcień, kawałek tekstury), `along` — ile metrów deski
## jest nad kawałkiem. Skrzydło bramy jest pocięte na pasy przegrody, a słoje mają biec przez całą deskę.
static func timber_piece(size: Vector3, seed: int, along := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st.commit() if _timber_beam(st, 0, Transform3D(Basis.from_scale(size), Vector3.ZERO), TIMBER_EDGE, [seed, along]) > 0 else null

const SPLINTER := 1.5                      ## długość drzazg ułamanego końca względem grubości belki
const SPLINTER_CELL := 0.045               ## m: szerokość drzazgi u nasady

## Belka ułamana na końcu + osi najdłuższej (`both`: na obu), o wymiarach `size` razem z drzazgami, wokół środka. Złamane drewno nie ma równego
## czoła: włókna pękają w różnych miejscach, więc koniec to klin z długich drzazg, dłuższych po jednej stronie belki.
static func timber_broken(size: Vector3, seed: int, both := false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var l := size.max_axis_index()
	var a := (l + 1) % 3
	var b := (l + 2) % 3
	var jag := minf(SPLINTER * maxf(minf(size[a], size[b]), 0.06), size[l] * 0.3)
	var body := size
	body[l] = size[l] - jag * (2.0 if both else 1.0)
	var mid := Vector3.ZERO
	mid[l] = 0.0 if both else -jag * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var base := _timber_beam(st, 0, Transform3D(Basis.from_scale(body), mid), TIMBER_EDGE, [seed, 0.0])
	var na := clampi(roundi(size[a] / SPLINTER_CELL), 1, 6)
	var nb := clampi(roundi(size[b] / SPLINTER_CELL), 1, 6)
	var ua := Vector3.ZERO
	var ub := Vector3.ZERO
	ua[a] = 1.0
	ub[b] = 1.0
	for s: float in ([1.0, -1.0] if both else [1.0]):
		var ul := Vector3.ZERO
		ul[l] = s
		var foot := mid + ul * (body[l] * 0.5 - 0.004)
		var lean := Vector2.from_angle(rng.randf() * TAU)              # od tej strony włókna trzymały najdłużej
		for i in na:
			for j in nb:
				var c := Vector2((float(i) + 0.5) / na - 0.5, (float(j) + 0.5) / nb - 0.5)
				var w := Vector2(size[a] / na, size[b] / nb) * 0.5
				var d := jag * clampf(0.35 + 0.75 * c.dot(lean) + rng.randf_range(-0.28, 0.38), 0.06, 1.0)
				var at := foot + ua * (c.x * size[a] * 0.97) + ub * (c.y * size[b] * 0.97)
				var tip := at + ul * d + ua * rng.randf_range(-0.35, 0.35) * w.x + ub * rng.randf_range(-0.35, 0.35) * w.y
				var k := rng.randf_range(0.12, 0.45)
				var lo: Array = []
				var hi: Array = []
				for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
					lo.append(at + ua * w.x * q.x * 0.97 + ub * w.y * q.y * 0.97)
					hi.append(tip + ua * w.x * q.x * k + ub * w.y * q.y * k)
				var tone := rng.randf_range(1.0, 1.25)                       # świeże drewno jaśniejsze od lica belki
				var col := Color(tone, tone * 0.95, tone * 0.86)
				var off := Vector2(rng.randf(), rng.randf())
				for e in 4:
					var p0: Vector3 = lo[e]
					var p1: Vector3 = lo[(e + 1) % 4]
					var n := (p1 - p0).cross((hi[e] as Vector3) - p0).normalized()
					if n.dot((p0 + p1) * 0.5 - at) < 0.0:
						n = -n
					base = _timber_quad(st, base, [p0, p1, hi[(e + 1) % 4], hi[e]], [n, n, n, n],
						[off, off + Vector2(p0.distance_to(p1), 0.0), off + Vector2(p0.distance_to(p1), d), off + Vector2(0.0, d)], (p1 - p0).normalized(), ul, col)
				base = _timber_quad(st, base, hi, [ul, ul, ul, ul], [off, off, off, off], ua, ub, col)
	return st.commit()

## Materiał belek z `timber_mesh`: drewno `post` na UV siatki, w odcieniu `tint`. Brud `grime` (jak w `make_pbr`) zostaje w rzucie świata.
static func timber_material(tint := TIMBER_DECK, grime := "organic") -> StandardMaterial3D:
	var m := Level3D.make_pbr("post", TIMBER_PER_M, Color(0.20, 0.14, 0.09), 1.0, 1.0, 1.0, false, grime).duplicate() as StandardMaterial3D
	m.uv1_triplanar = false
	m.uv1_world_triplanar = false
	m.uv1_scale = Vector3(TIMBER_PER_M, TIMBER_PER_M, 1.0)
	m.vertex_color_use_as_albedo = true
	m.albedo_color = tint
	return m

## Belki z pudeł `xforms` pod `parent` jedną siatką (jedno wywołanie rysowania).
static func build_timber(parent: Node3D, name: String, xforms: Array, tint := TIMBER_DECK) -> MeshInstance3D:
	var mesh := timber_mesh(xforms)
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = timber_material(tint)
	parent.add_child(mi)
	return mi

## Dach z blachy zamiast pudła kafla grubości 1,3 m: arkusz z okapem i blendą na górze kafla, pod nim płatwie, co ROOF_TRUSS kafli wiązar
## (pas dolny na dolnej krawędzi kafla — Skoczek dalej wisi „pod sufitem", słupki pod płatwiami). W budynkach ze ścianami `C` konstrukcja
## stalowa, a tylna ściana sięga pod blachę (bez niej przez wiązary prześwitywał las); w szopie drewniana, z podporami z tyłu (POST_Z) i z przodu
## (ROOF_POST_FRONT) i zastrzałami pod wiązarem. Tylko widok — kolizja to nadal pełny kafel.
## Płatwie dachu nad kolumną `c` w wierszu dachu `r`: [y spodu płatwi (m), głębokości z płatwi]; puste, gdy (c, r) nie leży w dachu.
## Pod dachem z blachy nie ma stropu, więc pierwszy plan w przekroju (`front3d.gd`) wisi pod płatwią zamiast kończyć się w powietrzu.
static func roof_purlins(rows: Array, c: int, r: int) -> Array:
	for run in roof_runs(rows):
		if int(run["r"]) != r or c < int(run["c0"]) or c > int(run["c1"]):
			continue
		var zs: Array = ROOF_PURLIN_Z.duplicate()
		var zf := Shell3D.front_z(int(run["c0"]), r)
		var pz: float = ROOF_PURLIN_Z[-1] + ROOF_PURLIN_STEP
		while pz < zf:
			zs.append(pz)
			pz += ROOF_PURLIN_STEP
		return [-float(r) * Level3D.T - ROOF_SHEET - (0.16 if bool(run["steel"]) else 0.18), zs]
	return []

static var loose_decks := {}               ## Vector2i(pierwsza kolumna, wiersz) → true: kładki z desek, które stawia `leech_planks.gd` (B1); stąd ich deski i konsole wypadają
static var tower_skip := Rect2i()          ## Kafle strażnicy z `WATCHTOWER` (TOWER_PLAN.md): rysuje ją `watchtower3d.gd`, więc dach, podłoga, nogi i nogi podestów stąd ją pomijają

static func _build_roofs(parent: Node3D, rows: Array, sheet_mat: Material, steel_mat: Material, wood_mat: Material, wall_mat: Material) -> void:
	var sheets: Array = []
	var boards: Array = []
	var walls: Array = []
	var frame := {true: [], false: []}
	var runs: Array = roof_runs(rows)
	for s in tower_slabs(rows):
		if tower_skip.has_point(Vector2i(int(s["c0"]), int(s["r"]))):
			continue                                 # dach i podłoga strażnicy: ta sama konstrukcja, drewniana, podłoga z desek
		runs.append({"r": s["r"], "c0": s["c0"], "c1": s["c1"], "steel": false, "posts": [], "boards": not bool(s["roof"])})
	for run in runs:
		var r: int = run["r"]
		var c0: int = run["c0"]
		var c1: int = run["c1"]
		var steel: bool = run["steel"]
		var y_top := -float(r) * Level3D.T
		var y_bot := -float(r + 1) * Level3D.T
		var xr := roof_x(rows, run)
		var x0 := xr.x
		var x1 := xr.y
		var z0 := -Level3D.DEPTH_BACK
		var zf := Shell3D.front_z(c0, r)                                # przekrój (F2b): blacha i pas dolny wiązarów do przodu strefy
		var z1 := zf + ROOF_EAVE
		var is_boards := bool(run.get("boards", false))
		var top_list: Array = boards if is_boards else sheets
		top_list.append(_span_box(Vector3(x0, y_top - ROOF_SHEET * (2.4 if is_boards else 1.0), z0), Vector3(x1, y_top, z1)))
		top_list.append(_span_box(Vector3(x0, y_top - 0.24, z1 - 0.04), Vector3(x1, y_top - ROOF_SHEET, z1)))     # blenda okapu od strony kamery
		var bar := 0.16 if steel else 0.18
		var under := y_top - ROOF_SHEET
		var fr: Array = frame[steel]
		var purlins: Array = ROOF_PURLIN_Z.duplicate()
		var pz_add: float = ROOF_PURLIN_Z[-1] + ROOF_PURLIN_STEP
		while pz_add < zf:
			purlins.append(pz_add)
			pz_add += ROOF_PURLIN_STEP
		for pz in purlins:
			fr.append(_span_box(Vector3(x0 + 0.05, under - bar, float(pz) - bar * 0.5), Vector3(x1 - 0.05, under, float(pz) + bar * 0.5)))
		var trusses: Array = []
		for k in range(c0, c1 + 1, ROOF_TRUSS):
			trusses.append(float(k) * Level3D.T + 0.15)
		trusses.append(float(c1 + 1) * Level3D.T - 0.15)
		for tx in trusses:
			fr.append(_span_box(Vector3(tx - bar * 0.5, y_bot, z0 + 0.05), Vector3(tx + bar * 0.5, y_bot + bar * 1.4, zf)))   # pas dolny
			for pz in purlins:
				fr.append(_span_box(Vector3(tx - bar * 0.4, y_bot + bar, float(pz) - bar * 0.4), Vector3(tx + bar * 0.4, under - bar, float(pz) + bar * 0.4)))
		if steel:
			for k in range(c0, c1 + 1):                         # tylna ściana budynku pod samą blachę
				if Level3D._ch(rows, k, r + 1) == "b":
					walls.append(_span_box(Vector3(float(k) * Level3D.T, y_bot, -Level3D.DEPTH_BACK), Vector3(float(k + 1) * Level3D.T, under, -Level3D.DEPTH_BACK + 0.3)))
		if not (run["posts"] as Array).is_empty():
			# oczep: belka wzdłuż wiaty na słupach (przednich i tylnych) — opierają się na niej słupy, zastrzały i pasy dolne wiązarów;
			# bez niej słup kończył się w powietrzu pod dachem, bo wiązary stoją co 2 kafle, a słupy co ≤ ROOF_SPAN
			for pz in [Level3D.POST_Z, ROOF_POST_FRONT]:
				fr.append(_span_box(Vector3(x0 + 0.05, y_bot, float(pz) - ROOF_POST * 0.5), Vector3(x1 - 0.05, y_bot + bar * 1.4, float(pz) + ROOF_POST * 0.5)))
		fr.append_array(shed_posts(rows, run, bar)["all"])
	var box := BoxMesh.new()
	Level3D._multimesh(parent, box, walls, wall_mat, false)
	Level3D._multimesh(parent, box, sheets, sheet_mat)
	Level3D._multimesh(parent, box, boards, wood_mat)
	Level3D._multimesh(parent, box, frame[true], steel_mat)
	build_timber(parent, "ShelterTimber", frame[false])

## Stopy ścian: ściana `C` (co najmniej dwa kafle w pionie), która kończy się nad otwartym parterem (wejście do chaty radiowej), wisiała
## w powietrzu. Od jej dołu do gruntu stoi filar z betonu w głębi (od tyłu bryły do WALL_FOOT_Z, za drogą postaci) — wejście zostaje otwarte.
## Ściany budynków 3D (`bld_cells`, `building3d.gd`) mają własny otwór z ościeżnicą i filara nie dostają.
## [{"c", "r" — pierwszy wiersz pod ścianą, "g" — wiersz gruntu}].
const WALL_FOOT_Z := -0.9
const WALL_FOOT_W := 0.6
static func wall_feet(rows: Array) -> Array:
	var out: Array = []
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	for c in cols:
		for r in range(1, nrows - 1):
			if Level3D._ch(rows, c, r) != "C" or Level3D._ch(rows, c, r - 1) != "C" or Level3D.is_solid_ch(Level3D._ch(rows, c, r + 1)) or Level3D.is_roof_cell(rows, c, r):
				continue
			if Shell3D.bld_cells.has(Vector2i(c, r)):
				continue                                            # ściana budynku 3D (`building3d.gd`): otwór z ościeżnicą, bez filara w wejściu (1.3 posterunek, 2026-11-23)
			if Level3D._ch(rows, c - 1, r) == "C" and Level3D._ch(rows, c + 1, r) == "C":
				continue                                            # strop (poziomy pas betonu), nie ściana
			var g := r + 1
			var open_air := true                                    # pod ścianą zewnętrzne powietrze; nad przejściem we wnętrzu (tło `b`, okno, przegroda) beton to nadproże
			while g < nrows and not Level3D.is_solid_ch(Level3D._ch(rows, c, g)) and g - r <= 8:
				var n := Level3D._ch(rows, c, g)
				if not (n == "." or Level3D._is_marker(n)) or Level3D.is_wall_fill(n):
					open_air = false
				g += 1
			if open_air and g < nrows and Level3D.is_solid_ch(Level3D._ch(rows, c, g)) and g - r <= 8:
				out.append({"c": c, "r": r + 1, "g": g})
	return out

static func _build_wall_feet(parent: Node3D, rows: Array, mat: Material) -> void:
	var xf: Array = []
	for f in wall_feet(rows):
		var x := (float(f["c"]) + 0.5) * Level3D.T
		var top := -float(f["r"]) * Level3D.T
		var bot := -float(f["g"]) * Level3D.T
		var d := WALL_FOOT_Z + Level3D.DEPTH_BACK
		xf.append(Transform3D(Basis().scaled(Vector3(WALL_FOOT_W, top - bot, d)), Vector3(x, (top + bot) * 0.5, -Level3D.DEPTH_BACK + d * 0.5)))
	Level3D._multimesh(parent, BoxMesh.new(), xf, mat)
