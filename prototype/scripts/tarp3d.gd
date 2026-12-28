extends RefCounted
## Plandeka na meblach uśpionego stanowiska kryjówki (konserwacja, pracownia, tokarka; `view3d.gd` `_sync_dormant`) z kodu: wierzch za obrysem
## mebli (`top`), zaokrąglone krawędzie i narożniki, pionowe fałdy rosnące ku dołowi, poszarpany dół wsunięty pod posadzkę i podniesiony przy
## wiązaniach, kolor brezentu w wierzchołkach (kurz na wierzchu, ciemniejsze doliny fałd i brud przy ziemi). Raport Materialy-AAA §8, wyjątek
## R0 w `GDD.md` §23.3 (punkt 8, „plandeki”). Do 1.7.937 plandeka była podzielonym prostopadłościanem przesuniętym szumem (płaski przód,
## prosty dół, ostre krawędzie, jeden kolor).
##
## Tylko widok, bez kolizji. Brezent nie rzuca cienia (61 tys. trójkątów w cieniach 13 lamp): rzuca go rzadka bryła pod nim (`proxy`), a pod
## podniesionym dołem posadzkę przyciemnia płat `under` (lampy wiszą przed plandekami, z = +1 m). Siatki zależą tylko od obrysu mebli i miejsca
## stanowiska, więc wszyscy gracze widzą tę samą plandekę, a kolejne wejścia do kryjówki biorą ją z pamięci.

const PipeWarm := preload("res://scripts/pipe_warm.gd")

const H := 1.08                             ## m — wierzch plandeki nad niskimi meblami (stół, ława)
const CLEAR := 0.09                         ## m brezentu nad najwyższym punktem mebla (więcej niż zagięcia WRINKLE)
const WRINKLE := 0.06                       ## m — zagięcia brezentu na wierzchu (szum w górę i w dół)
const SAG := 1.2                            ## spadek brezentu od wyższego mebla (m w pionie na m w poziomie)
const ROUND := 0.2                          ## m — zaokrąglenie brezentu na krawędzi mebla (spadek rośnie od zera)
const EDGE := 0.08                          ## m zapasu brezentu za skrajnym meblem
const R := 0.08                             ## m: promień zaokrąglenia krawędzi i narożnika
const DX := 0.03                            ## m: kolumny przodu i wierzchu wzdłuż x
const DZ := 0.08                            ## m: rzędy wierzchu i kolumny boków wzdłuż z
const DY := 0.05                            ## m: rzędy spadku (gęściej przy dole, t^1,25)
const ARC := 4                              ## rzędy łuku krawędzi
const CORNER := 6                           ## kolumny narożnika
const FOLD := 0.045                         ## m: fałdy przy dole
const FOLD_TOP := 0.006                     ## m: fałdy pod krawędzią
const FOLD_OUT := 0.6                       ## grzbiety fałd na zewnątrz × tyle (przód nie wychodzi przed dawny)
const FOLD_F := Vector2(2.8, 0.45)          ## 1/m: częstość fałd wzdłuż obwodu i w pionie (wydłużone w pionie)
const FLARE := 0.02                         ## m: brezent rozchodzi się u dołu
const HEM := Vector2(0.045, 0.05)           ## m: dół pod linią kafla (pod rzeźbą posadzki 3,5 cm, nad jej wycięciem 5 cm) i poszarpane podniesienie
const TIE_LIFT := 0.08                      ## m: dół podciągnięty przy wiązaniu
const TIE_GAP := 0.25                       ## m: przerwa między meblami, przy której brzegach brezent jest przywiązany
const TIE_MERGE := 0.6                      ## m: bliższe wiązania łączą się w jedno
const TIE_C := 0.3                          ## krzywizna zwisu między wiązaniami (część połowy rozpiętości)
const BACK := 0.3                           ## m: tylny fartuch w dół od krawędzi wierzchu (niewidoczny, zamyka bryłę)
const BACK_GAP := 0.04                      ## m: tył brezentu za najgłębszym meblem
const PROXY_IN := 0.055                     ## m: bryła cienia wsunięta pod brezent (głębiej niż doliny fałd)
const UNDER := Vector2(0.85, 0.03)          ## przyciemnienie posadzki pod plandeką (krycie, m zaniku za obrysem)
const TINTS := [Color(0.2, 0.21, 0.16), Color(0.215, 0.2, 0.15), Color(0.205, 0.205, 0.175)]   ## sRGB; pierwszy — kolor do 1.7.937
const DUST := Color(0.31, 0.30, 0.26)
const OPEN_BACK := 32                       ## flaga roli (`roles`): wierzchołek otwartego brzegu tyłu
const UNDER_SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
uniform vec2 half_size;
uniform float alpha_k = 0.85;
uniform float fade = 0.03;
varying vec2 v_xz;
void vertex() { v_xz = VERTEX.xz; }
void fragment() {
	vec2 q = abs(v_xz) - half_size;
	float sd = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
	ALBEDO = vec3(0.0);
	ALPHA = alpha_k * (1.0 - smoothstep(0.0, fade, sd));
}
"""

static var _cache := {}
static var _mat: StandardMaterial3D
static var _under_sh: Shader

## Wierzch plandeki w punkcie x (m względem węzła stanowiska): co najmniej H, nad wyższym meblem jego wierzch z zapasem,
## obok niego brezent opada (SAG, zaokrąglony na krawędzi). `spans` — [x0, x1, wysokość, …] mebli w m (`view3d_hub.gd` `_tarp_spans`).
static func top(spans: Array, x: float) -> float:
	var h := H
	for s in spans:
		var d := maxf(maxf(float(s[0]) - x, x - float(s[1])), 0.0)
		h = maxf(h, float(s[2]) + CLEAR - SAG * d * d / (d + ROUND))
	return h

## Zakres plandeki [x0, x1, z0, z1] (m względem węzła): od skrajnego mebla do skrajnego z zapasem EDGE, w głąb jak do 1.7.937, a tył
## co najmniej BACK_GAP za najgłębszym meblem (`spans[i][3]`; do 1.7.937 tył ławy konserwacji wystawał 2 cm za brezent).
static func box(spans: Array, props: Array) -> Array:
	var x0 := -14.0 * 1.8 / 22.0
	var x1 := -x0
	var z0 := -1.5
	var z1 := -0.6
	if not props.is_empty():
		x0 = INF
		x1 = -INF
		for i in props.size():
			x0 = minf(x0, float(spans[i][0]) - EDGE)
			x1 = maxf(x1, float(spans[i][1]) + EDGE)
			z0 = minf(z0, float(props[i][2]) - 0.5)
			z1 = maxf(z1, float(props[i][2]) + 0.35)
			if (spans[i] as Array).size() > 3:
				z0 = minf(z0, float(spans[i][3]) - BACK_GAP)
	return [x0, x1, z0, z1]

## Ziarno wzoru z miejsca stanowiska (px): stałe między uruchomieniami (do 1.7.937 z identyfikatora węzła — co uruchomienie inna plandeka).
static func seed_of(foot_px: Vector2) -> int:
	return int(foot_px.x / 16.0) * 7 + int(foot_px.y / 16.0)

## Materiał brezentu: kolor z wierzchołków (sRGB jak dawny `albedo_color`), matowy, bez połysku plastiku.
static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.albedo_color = Color.WHITE
		_mat.roughness = 0.95
		_mat.metallic = 0.0
		_mat.metallic_specular = 0.2
	return _mat

## Plandeka gotowa do wstawienia (korzeń „Tarp”: Cloth bez cienia, ShadowProxy tylko w cieniach, Under na posadzce); y = 0 to podłoga,
## x jak w `spans`. Siatki z pamięci, gdy obrys i ziarno się powtarzają.
static func node(spans: Array, bx: Array, seed: int, layer := 1) -> Node3D:
	var key := "%s|%s|%d" % [str(spans), str(bx), seed]
	if not _cache.has(key):
		_cache[key] = [mesh(spans, bx, seed), proxy(spans, bx)]
	var mm: Array = _cache[key]
	var root := Node3D.new()
	root.name = "Tarp"
	var cloth := MeshInstance3D.new()
	cloth.name = "Cloth"
	cloth.mesh = mm[0]
	cloth.material_override = material()
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cloth.layers = layer
	root.add_child(cloth)
	var px := MeshInstance3D.new()
	px.name = "ShadowProxy"
	px.mesh = mm[1]
	px.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	px.layers = layer
	root.add_child(px)
	var un := MeshInstance3D.new()
	un.name = "Under"
	var pl := PlaneMesh.new()
	var hs := Vector2((float(bx[1]) - float(bx[0])) * 0.5, (float(bx[3]) - float(bx[2])) * 0.5)
	pl.size = (hs + Vector2(0.07, 0.07)) * 2.0
	un.mesh = pl
	un.position = Vector3((float(bx[0]) + float(bx[1])) * 0.5, 0.004, (float(bx[2]) + float(bx[3])) * 0.5)
	if _under_sh == null:
		_under_sh = PipeWarm.shader(UNDER_SHADER)
	var sm := ShaderMaterial.new()
	sm.shader = _under_sh
	sm.set_shader_parameter("half_size", hs)
	sm.set_shader_parameter("alpha_k", UNDER.x)
	sm.set_shader_parameter("fade", UNDER.y)
	un.material_override = sm
	un.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	un.layers = layer
	root.add_child(un)
	return root

## Bryła cienia: kształt plandeki sprzed 1.7.938 (wierzch za `top`) z rzadkim podziałem, wsunięta o PROXY_IN pod brezent.
static func proxy(spans: Array, bx: Array) -> ArrayMesh:
	var x0 := float(bx[0])
	var x1 := float(bx[1])
	var z0 := float(bx[2])
	var z1 := float(bx[3])
	var wx := x1 - x0 - 2.0 * PROXY_IN
	var dz := z1 - z0 - 2.0 * PROXY_IN
	var hy := 0.0
	for i in 33:
		hy = maxf(hy, top(spans, lerpf(x0, x1, float(i) / 32.0)))
	var bm := BoxMesh.new()
	bm.size = Vector3(wx, hy, dz)
	bm.subdivide_width = maxi(6, int(wx / 0.25))
	bm.subdivide_height = 1
	bm.subdivide_depth = 1
	var arr := bm.get_mesh_arrays()
	var vv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cx := (x0 + x1) * 0.5
	for i in vv.size():
		var v := vv[i]
		var up := (v.y + hy * 0.5) / hy
		vv[i] = Vector3(cx + v.x, up * (top(spans, cx + v.x) - PROXY_IN - WRINKLE), (z0 + z1) * 0.5 + v.z)
	arr[Mesh.ARRAY_VERTEX] = vv
	arr[Mesh.ARRAY_NORMAL] = null
	arr[Mesh.ARRAY_TANGENT] = null
	arr[Mesh.ARRAY_TEX_UV] = null
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am

## Siatka brezentu: wierzch (siatka x × z), pas obwodu (bok lewy od tyłu do przodu, narożnik, przód, narożnik, bok prawy) spięty z wierzchem
## wspólnymi wierzchołkami i tylny fartuch. Indeksowana, normalne gładkie przez szwy.
static func mesh(spans: Array, bx: Array, seed: int) -> ArrayMesh:
	var g := _Gen.new(spans, seed)
	return g.build(float(bx[0]), float(bx[1]), float(bx[2]), float(bx[3]))

## Dół przodu do testów: {"ties": [u wiązań], "front": [[x, u, y dołu bez strzępów] kolumn przodu], "u_front": u początku przodu}.
static func hem_info(spans: Array, bx: Array, seed: int) -> Dictionary:
	var g := _Gen.new(spans, seed)
	g.layout(float(bx[0]), float(bx[1]), float(bx[2]), float(bx[3]))
	var fr := []
	for x: float in g.xs:
		var u := g.u_front + x - g.xs[0]
		fr.append([x, u, g.hem(u)])
	return {"ties": g.ties.duplicate(), "front": fr, "u_front": g.u_front, "u_end": g.u_end}

## Rola każdego wierzchołka `mesh` (ta sama kolejność) do testów: 0 wierzch, 1 przód, 2 bok, 3 narożnik, 4 tył; +16 — dolny rząd pasa,
## +32 — otwarty brzeg tyłu (dół fartucha i walców tylnych narożników, tył boku pod nimi); 255 — wierzchołek bez odpowiednika w budowie. `generate_normals` układa wierzchołki od nowa (rozwija i scala indeksy), więc role idą
## za położeniem: pierwsza rola w tym miejscu, z flagami +16 / +32 któregokolwiek wierzchołka w tym miejscu.
static func roles(spans: Array, bx: Array, seed: int) -> PackedByteArray:
	var g := _Gen.new(spans, seed)
	var m := g.build(float(bx[0]), float(bx[1]), float(bx[2]), float(bx[3]))
	var at := {}
	for k in g.verts.size():
		var r := g.role[k]
		at[g.verts[k]] = (int(at[g.verts[k]]) | (r & (16 | OPEN_BACK))) if at.has(g.verts[k]) else r
	var out := PackedByteArray()
	for p: Vector3 in m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		out.append(int(at.get(p, 255)))
	return out


class _Gen:
	var spans: Array
	var nz := FastNoiseLite.new()           # fałdy
	var nh := FastNoiseLite.new()           # poszarpany dół
	var nw := FastNoiseLite.new()           # zagięcia wierzchu
	var nb := FastNoiseLite.new()           # plamy koloru
	var base: Color
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var role := PackedByteArray()
	var cur := 0                            # rola kolumny w budowie
	var ties: Array[float] = []             # u wiązań wzdłuż obwodu, rosnąco
	var xs: Array[float] = []               # kolumny wierzchu i przodu
	var zs: Array[float] = []               # rzędy wierzchu (0 z przodu)
	var u_side := 0.0                       # długość boku (u od tyłu do narożnika)
	var u_front := 0.0                      # u pierwszej kolumny przodu
	var u_end := 0.0                        # u tyłu prawego boku (koniec obwodu)

	func _init(sp: Array, seed: int) -> void:
		spans = sp
		nz.seed = seed
		nz.frequency = 1.0
		nz.fractal_octaves = 2
		nh.seed = seed + 1
		nh.frequency = 5.0
		nh.fractal_octaves = 1
		nw.seed = seed + 2
		nw.frequency = 1.6
		nb.seed = seed + 3
		nb.frequency = 1.3
		base = TINTS[posmod(seed, TINTS.size())]

	func tint(u: float, y: float, f: float, a: float, top_k: float, above_hem: float) -> Color:
		var c := base * (1.0 + 0.12 * nb.get_noise_2d(u, y))
		c = c.lerp(DUST, clampf(0.35 * top_k + 0.15 * maxf(0.0, f), 0.0, 0.5))
		c *= 1.0 - 0.28 * maxf(0.0, -f) * a / FOLD                       # doliny fałd ciemniej (zamiast własnego cienia)
		c *= lerpf(0.78, 1.0, smoothstep(0.0, 0.18, above_hem))          # brud przy ziemi
		if above_hem > 0.03 and above_hem < 0.07:                           # obszyty dół
			c *= 0.88
		c.a = 1.0
		return c

	func h_at(x: float) -> float:                                          # jak `top` (bez wywołania statycznej funkcji zewnętrznej klasy)
		var h := H
		for s in spans:
			var d := maxf(maxf(float(s[0]) - x, x - float(s[1])), 0.0)
			h = maxf(h, float(s[2]) + CLEAR - SAG * d * d / (d + ROUND))
		return h

	func _add(p: Vector3, c: Color, bottom := false) -> int:
		verts.append(p)
		cols.append(c)
		role.append(cur + (16 if bottom else 0))
		return verts.size() - 1

	## Czworokąt a (dół-lewo), b (dół-prawo), c (góra-prawo), d (góra-lewo), patrząc od zewnątrz: zgodnie z ruchem wskazówek zegara.
	func _quad(a: int, b: int, c: int, d: int) -> void:
		idx.append_array([a, d, c, a, c, b])

	## Wysokość dołu w punkcie u obwodu: zwis między wiązaniami (przy wiązaniu TIE_LIFT, w środku pod posadzką) albo poszarpany brzeg z szumu.
	func hem(u: float) -> float:
		var s := 1.0
		for i in ties.size() - 1:
			var ua := ties[i]
			var ub := ties[i + 1]
			if u >= ua and u <= ub:
				var h := (ub - ua) * 0.5
				var c := maxf(0.12, TIE_C * h)
				s = 1.0 - (cosh((u - (ua + ub) * 0.5) / c) - 1.0) / maxf(cosh(h / c) - 1.0, 1e-6)
				break
		var n := nh.get_noise_1d(u)
		return maxf(lerpf(TIE_LIFT, -HEM.x, clampf(s, 0.0, 1.0)), -HEM.x + (HEM.x + HEM.y) * smoothstep(0.2, 0.75, n))

	## Kolumna pasa od dołu do wierzchu (ostatni = wspólny wierzchołek siatki wierzchu `top_i`).
	func column(q: Vector3, n: Vector3, h: float, u: float, top_i: int, rows: int) -> Array:
		var out := []
		var y_e := h - R
		var y_h := hem(u)
		for j in rows + 1:
			var t := pow(float(j) / float(rows), 1.25)
			var y := lerpf(y_h, y_e, t)
			var down := 1.0 - t
			var f := nz.get_noise_2d(u * FOLD_F.x, y * FOLD_F.y)
			f = signf(f) * pow(minf(absf(f) * 1.6, 1.0), 0.7)
			var a := lerpf(FOLD_TOP, FOLD, smoothstep(0.0, 1.0, down))
			var d := a * f
			if d > 0.0:
				d *= FOLD_OUT
			d += FLARE * smoothstep(0.7, 1.0, down)
			var p := q + n * d + Vector3(0.0, y, 0.0)
			if j == 0:
				p.y += float(hash(Vector2i(int(u * 1000.0), 7)) % 100) * 0.0001 - 0.005   # strzępy: ±5 mm
			out.append(_add(p, tint(u, y, f, a, 0.0, y - y_h), j == 0))
		for k in range(1, ARC):
			var th := float(k) / float(ARC) * PI * 0.5
			var p := q - n * R * (1.0 - cos(th)) + Vector3(0.0, y_e + R * sin(th), 0.0)
			out.append(_add(p, tint(u, p.y, 0.0, FOLD_TOP, sin(th), 1.0)))
		out.append(top_i)
		return out

	## Tylny narożnik wokół pionowej osi `c` (x, y = h − R, z środka łuku): kolumny od fartucha `back_c` (wierzchołki od wierzchu w dół) do
	## kolumny boku `side_c` (od dołu, `rows` + 1 wierzchołków pionu, łuk, wierzch) dla boku `sx` (−1 lewy, +1 prawy) — w kolejności obwodu,
	## przody na zewnątrz. Łuk krawędzi: ćwiartka kuli (biegun = wierzchołek wierzchu); pod nim ćwiartka walca do dołu fartucha (BACK), szyta
	## z pionem boku po wysokości. Tył pod fartuchem zostaje otwarty jak przy fartuchu.
	func _back_corner(c: Vector3, sx: float, back_c: Array, side_c: Array, rows: int) -> void:
		cur = 4
		var cols_a: Array = []                                           # kolumny łuku od dołu do bieguna, od fartucha do boku
		var cols_v: Array = []                                           # kolumny walca od dołu (h − R − BACK) do h − R
		for m in CORNER + 1:
			var al := PI * 0.5 * float(m) / CORNER
			var d := Vector3(sx * sin(al), 0.0, -cos(al))
			var ca := []
			var cv := []
			if m == 0:
				for k in ARC + 1:
					ca.append(back_c[ARC - k])
				for j in 4:
					cv.append(back_c[ARC + 3 - j])
			elif m == CORNER:
				for k in ARC + 1:
					ca.append(side_c[rows + k])
				var lo := c.y - BACK - 1e-5
				for j in rows + 1:
					if verts[side_c[j]].y >= lo:
						cv.append(side_c[j])
				for j in rows + 1:                                       # tył boku od dołu do dołu walca: otwarty jak pod fartuchem
					if verts[side_c[j]].y <= verts[cv[0]].y:
						role[side_c[j]] |= OPEN_BACK
			else:
				for k in ARC:
					var th := float(k) / float(ARC) * PI * 0.5
					var p := c + d * R * cos(th) + Vector3(0.0, R * sin(th), 0.0)
					ca.append(_add(p, tint(0.0, p.y, 0.0, FOLD_TOP, sin(th), 1.0)))
				ca.append(back_c[0])
				for j in 4:
					var p := c + d * R + Vector3(0.0, -BACK * float(3 - j) / 3.0, 0.0)
					cv.append(_add(p, base) if j < 3 else ca[0])
				role[cv[0]] |= OPEN_BACK
			cols_a.append(ca)
			cols_v.append(cv)
		if sx > 0.0:                                                     # prawy: w kolejności obwodu od boku do fartucha
			cols_a.reverse()
			cols_v.reverse()
		for m in CORNER:
			var a: Array = cols_a[m]
			var b: Array = cols_a[m + 1]
			for k in ARC:
				if a[k + 1] == b[k + 1]:
					idx.append_array([a[k], b[k + 1], b[k]])
					continue
				_quad(a[k], b[k], b[k + 1], a[k + 1])
			_zip(cols_v[m], cols_v[m + 1])

	## Pas między kolumnami a (wcześniej na obwodzie) i b od dołu do góry, o różnej liczbie wierzchołków: trójkąty po wysokości (jak `_quad`,
	## przody na zewnątrz). Górne wierzchołki kolumn są różne (tylny narożnik: punkty th = 0 sąsiednich południków), ostatni trójkąt zamyka
	## krawędź a[-1]–b[-1]; przy wspólnym wierzchołku u góry wyszedłby z niego trójkąt zdegenerowany.
	func _zip(a: Array, b: Array) -> void:
		var i := 0
		var j := 0
		while i < a.size() - 1 or j < b.size() - 1:
			if j < b.size() - 1 and (i == a.size() - 1 or verts[b[j + 1]].y <= verts[a[i + 1]].y):
				idx.append_array([a[i], b[j + 1], b[j]])
				j += 1
			else:
				idx.append_array([a[i], a[i + 1], b[j]])
				i += 1

	## Wiązania: tył obu boków i środki przednich narożników zawsze, do tego brzegi mebli przy przerwach ≥ TIE_GAP wzdłuż przodu — bliższe
	## siebie niż TIE_MERGE łączą się w jedno, a za blisko stałego wiązania odpadają.
	func _ties(x0: float, x1: float, u_front: float, u_end: float, xs0: float) -> void:
		var fixed: Array[float] = [0.0, u_front - PI * 0.25 * R, u_front + (x1 - R) - xs0 + PI * 0.25 * R, u_end]
		var free: Array[float] = []
		var sp := spans.duplicate()
		sp.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]))
		for i in sp.size() - 1:
			if float(sp[i + 1][0]) - float(sp[i][1]) >= TIE_GAP:
				for xe: float in [float(sp[i][1]), float(sp[i + 1][0])]:
					if xe > x0 + R and xe < x1 - R:
						free.append(u_front + xe - xs0)
		free.sort()
		var groups: Array = []
		for u in free:
			if not groups.is_empty() and u - float((groups[groups.size() - 1] as Array)[-1]) < TIE_MERGE:
				(groups[groups.size() - 1] as Array).append(u)
			else:
				groups.append([u])
		ties.clear()
		ties.append_array(fixed)
		for gr: Array in groups:
			var m := 0.0
			for u: float in gr:
				m += u / float(gr.size())
			if fixed.all(func(f: float) -> bool: return absf(f - m) >= TIE_MERGE):
				ties.append(m)
		ties.sort()

	## Kolumny, rzędy, długości obwodu i wiązania dla zakresu plandeki.
	func layout(x0: float, x1: float, z0: float, z1: float) -> void:
		var nx := maxi(2, ceili((x1 - x0 - 2.0 * R) / DX))
		var nzr := maxi(2, ceili((z1 - z0 - 2.0 * R) / DZ))
		xs.clear()
		zs.clear()
		for i in nx + 1:
			xs.append(lerpf(x0 + R, x1 - R, float(i) / nx))
		for k in nzr + 1:
			zs.append(lerpf(z1 - R, z0 + R, float(k) / nzr))       # k = 0 z przodu
		u_side = zs[0] - zs[nzr]
		u_front = u_side + PI * 0.5 * R
		u_end = u_front + (xs[nx] - xs[0]) + PI * 0.5 * R + u_side
		_ties(x0, x1, u_front, u_end, xs[0])

	func build(x0: float, x1: float, z0: float, z1: float) -> ArrayMesh:
		layout(x0, x1, z0, z1)
		var nx := xs.size() - 1
		var nzr := zs.size() - 1
		var hmax := 0.0
		for x in xs:
			hmax = maxf(hmax, h_at(x))
		var rows := ceili(hmax / DY)
		# wierzch
		cur = 0
		var top_v := []
		for i in nx + 1:
			var colv := []
			var h := h_at(xs[i])
			for k in nzr + 1:
				var w := nw.get_noise_2d(xs[i], zs[k])
				if i == 0 or i == nx or k == 0 or k == nzr:
					w *= 0.5
				colv.append(_add(Vector3(xs[i], h + WRINKLE * w, zs[k]), tint(xs[i], zs[k], -w * 0.5, FOLD * 0.4, 1.0, 1.0)))
			top_v.append(colv)
		for i in nx:
			for k in nzr:
				_quad(top_v[i][k], top_v[i + 1][k], top_v[i + 1][k + 1], top_v[i][k + 1])
		# pas obwodu
		var strip := []
		var u := 0.0
		var hl := h_at(xs[0])
		var hr := h_at(xs[nx])
		cur = 2
		for k in range(nzr, -1, -1):
			u = zs[k] - zs[nzr]
			strip.append(column(Vector3(x0, 0.0, zs[k]), Vector3.LEFT, hl, u, top_v[0][k], rows))
		var u0 := u
		var cc := Vector2(x0 + R, z1 - R)
		cur = 3
		for m in range(CORNER - 1, 0, -1):
			var ph := PI * 0.5 + PI * 0.5 * float(m) / CORNER
			var n := Vector3(cos(ph), 0.0, sin(ph))
			u = u0 + PI * 0.5 * R * float(CORNER - m) / CORNER
			strip.append(column(Vector3(cc.x, 0.0, cc.y) + n * R, n, hl, u, top_v[0][0], rows))
		u0 += PI * 0.5 * R
		cur = 1
		for i in nx + 1:
			u = u0 + xs[i] - xs[0]
			strip.append(column(Vector3(xs[i], 0.0, z1), Vector3.BACK, h_at(xs[i]), u, top_v[i][0], rows))
		u0 = u
		cc = Vector2(x1 - R, z1 - R)
		cur = 3
		for m in range(1, CORNER):
			var ph := PI * 0.5 - PI * 0.5 * float(m) / CORNER
			var n := Vector3(cos(ph), 0.0, sin(ph))
			u = u0 + PI * 0.5 * R * float(m) / CORNER
			strip.append(column(Vector3(cc.x, 0.0, cc.y) + n * R, n, hr, u, top_v[nx][0], rows))
		u0 += PI * 0.5 * R
		cur = 2
		for k in nzr + 1:
			u = u0 + zs[0] - zs[k]
			strip.append(column(Vector3(x1, 0.0, zs[k]), Vector3.RIGHT, hr, u, top_v[nx][k], rows))
		for s in strip.size() - 1:
			var a: Array = strip[s]
			var b: Array = strip[s + 1]
			for j in a.size() - 1:
				if a[j + 1] == b[j + 1]:                                       # narożnik: kolumny ze wspólnym wierzchołkiem wierzchu
					idx.append_array([a[j], b[j + 1], b[j]])
					continue
				_quad(a[j], b[j], b[j + 1], a[j + 1])
		# tylny fartuch: od krawędzi wierzchu w dół o BACK (za meblami, z kamery niewidoczny)
		var back := []
		cur = 4
		for i in nx + 1:
			var h := h_at(xs[i])
			var c := [top_v[i][nzr]]
			for k in range(ARC - 1, 0, -1):
				var th := float(k) / float(ARC) * PI * 0.5
				c.append(_add(Vector3(xs[i], h - R + R * sin(th), z0 + R - R * cos(th)), base))
			for j in 4:
				c.append(_add(Vector3(xs[i], h - R - BACK * float(j) / 3.0, z0), base))
				if j == 3:
					role[c[c.size() - 1]] |= OPEN_BACK
			back.append(c)
		for i in nx:
			for j in (back[i] as Array).size() - 1:
				_quad(back[i][j], back[i + 1][j], back[i + 1][j + 1], back[i][j + 1])
		# tylne narożniki: ćwiartka kuli krawędzi i walca fartucha między bokiem a fartuchem (do 1.7.937 dziura R × R w rogu wierzchu)
		_back_corner(Vector3(x0 + R, hl - R, z0 + R), -1.0, back[0], strip[0], rows)
		_back_corner(Vector3(x1 - R, hr - R, z0 + R), 1.0, back[nx], strip[strip.size() - 1], rows)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var st := SurfaceTool.new()
		st.create_from(am, 0)
		st.generate_normals()
		return st.commit()
