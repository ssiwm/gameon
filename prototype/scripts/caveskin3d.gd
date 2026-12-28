extends RefCounted
## Wnętrze jaskini w wychodni (`cave3d.gd`, 1.1) ze skały z modeli — te same moduły `tools/rockskin/`, co na ścianach tła tuneli (`rockskin3d.gd`),
## więc bez nowych tekstur. Do 1.7.944 były to gładkie płachty z szumem: tylna ściana czytała się jak rozmyta plama, a wnęka `b` w płycie jak
## wycięta prostokątna rama (przegląd otoczenia 2026-12-21). Dev `--norockskin`: płaskie wnętrze z `cave3d.gd`, jak dawniej.
## Tylko widok: kolizja, wzrok wrogów i nawigacja idą z siatki mapy. Nic nie wychodzi przed tło gry poza wnęką płyty (lico jak ściany tła tuneli).
##
## Cztery powierzchnie („pasy”) z modułów, każda z własną mapą rzeźby (`_map`):
##  * Wall — pas wzdłuż łamanej w rzucie x–z: lewy bok → tylna ściana → prawy bok, narożniki o promieniu BEND; x modułu biegnie wzdłuż pasa,
##    więc skała na bokach nie jest rozciągnięta,
##  * Roof — strop w głąb za pasami `Rockring3D` na spodzie płyty,
##  * Floor — dno: ławice i usypisko pod ścianą, z przodu nierówno wchodzi pod grunt gry; na nim luźne głazy (`_rubble`),
##  * Niche — ściana wnęki `b` w płycie: cofa się w głąb, brzegi chowa za przycięte kafle, a dołem przechodzi w wargę nad wylotem jaskini.
## Mapa niesie WIELKI RELIEF: filary, wykroty i ławice 0,5–1,8 m z płaskich ścian (`_block`: górna obwiednia ściętych brył), na którym leży odłupana
## rzeźba modułów. Ułożenie modułów: `_mods` (kolumny po kolei, bo tylko wtedy brzegi pasują; drugi komplet ma zamienione górne rzędy).
## Mapy i pudła modułów liczą się bez węzłów (`plan`) — w zadaniu w tle razem z resztą jaskini (`Cave3D.start`).

const Level3D := preload("res://scripts/level3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")
const T := Level3D.T
const MOD := Rockskin3D.MOD

const Q := 0.25                            ## m: teksel mapy rzeźby
const PAD := 2                             ## tekseli mapy poza polem pasa
const BEND := 2.0                          ## m: promień narożników między bokami a tylną ścianą (średniej powierzchni; skała wychodzi do środka łuku na ok. 0,7 m)
const SIDE_OUT := 0.8                      ## m: boki pasa tyle za krawędzią otworu (w skale) — przy wylocie chowa je ościeże z modeli (`Crag3D`)
const MOUTH := 3.0                         ## m: boki zaczynają się tyle za płaszczyzną wylotu, w głębi ościeży (sięgają ok. 6 m w głąb): płycej ich przedni brzeg wychodził między blokami zbocza jak pionowy szew
const WALL_IN := 0.6                       ## m: średnia tylna ściana tyle przed dawną płaską (`Cave3D.DEPTH`); wykroty sięgają za nią
const WALL_MAX := 1.95                     ## m: filary wychodzą najwyżej tyle przed średnią ścianę (1.1: z ok. −6,3)
const WALL_UP := 1.3                       ## m: ściana sięga tyle nad strop (styk to przenikanie dwóch skał)
const FOOT := 0.6                          ## m: stopa ściany tyle pod dnem jaskini
const ROOF_UP := 0.35                      ## m: średni strop tyle nad spodem płyty
const ROOF_MAX := 1.15                     ## m: najgłębiej zwisające ławice stropu od średniego
const ROOF_SIDE := 1.0                     ## m: strop sięga tyle za boki
const FRONT_Z := -Level3D.DEPTH_BACK + 0.05   ## m: przedni brzeg stropu — nad cofniętym pasem spodu płyty (`Rockring3D`)
const ROOF_HIDE := 1.1                     ## m: tyle nad spodem płyty leży przedni brzeg stropu (głębiej niż najgłębszy wyłom pasa, `Rockring3D.CUT`)
const FLOOR_Z := -1.5                      ## m: przód pasa dna, już pod gruntem gry
const FLOOR_LINE := Vector2(-2.2, -3.1)    ## m: linia, na której dno wynurza się z gruntu: w środku wylotu i przy ościeżach
const FLOOR_SIDE := 1.2                    ## m: dno sięga tyle za boki
const FLOOR_G := Vector2(0.3, 0.5)        ## siła rzeźby modułów na dnie: z przodu i pod ścianą
const RUBBLE := 1.8                        ## głazów na metr szerokości jaskini
const RUBBLE_TINT := Color(0.42, 0.48, 0.55)   ## skan jest piaskowy: przyciemniony do tonu ściany
const NICHE_Z := -3.4                      ## m: średnia ściana wnęki
const NICHE_EDGE := Rockskin3D.Z_WALL      ## m: przy kaflach — przed tyłem ich bryły, jak ściana tła tunelu
const NICHE_BUMP := 1.05                   ## m: o tyle miejscami bliżej wychodzi skała przy kaflach — styk z bokiem i stropem wnęki nie jest linią prostą
const NICHE_MAX := -0.95                   ## m: najbliższy punkt ściany wnęki; postacie zajmują |z| < 0,45
const NICHE_TUCK := Vector2(1.2, 0.55)     ## m: ściana wnęki zachodzi tyle za kafel boku i stropu (wyżej wyłomy pasa zamyka `Cave3D._fill`)
const NICHE_LOW := 0.75                    ## m: dolny brzeg wargi wnęki tyle pod spodem płyty (schowany za wargą, nad nim strop jaskini)
const NICHE_DIVE := 2.3                    ## nachylenie, z jakim warga wnęki zawraca w głąb do stropu jaskini
const NICHE_OUT := 0.35                    ## m: na otwartym boku (koniec płyty) skała zachodzi najwyżej tyle na czoło zbocza, nierówną linią (dalej sterczałaby za jego zarys)
const NICHE_OVER := 0.3                    ## m: i tyle przed nie wychodzi
const REL := Vector2(-0.6, 0.95)           ## m: zakres rzeźby modułów (`test_niches.gd` sprawdza) — do pudeł widoczności
const SEAM_G := 0.15                       ## siła rzeźby na linii, na której rzędy albo kolumny do siebie nie pasują: moduły zachodzą na siebie 8 cm, więc przy 0,35 z ukosa była szpara
const SEAM_W := 0.6                        ## m: od tylu od takiej linii rzeźba jest pełna
const SEAM_D := 0.35                       ## m: tyle głębiej leży skała na takiej linii — styk wygląda jak spękanie
const CREVICES := [[1.6, 1.1, 0.45], [0.7, 0.4, 0.4]]   ## ściemnienie wykrotów i szczelin: [m promienia, m głębokości przy pełnym, siła]
const ALB_IN := 0.55                       ## albedo w najciemniejszym miejscu wnętrza względem skały na zewnątrz (AO działa tylko na światło otoczenia)
const LODS := {"Wall0": 0.09, "Wall": 0.06, "Roof": 0.035, "Floor": 0.035, "Niche": 0.07}   ## `lod_bias` jak `Rockskin3D.LOD`: rząd przy dnie, wyżej, strop, dno, wnęka
const BOULDERS := ["step_rock_a", "step_rock_b", "step_rock_c"]   ## skany głazów z pomostów z natury (`Step3D.ROCK_SCANS`) — w 1.1 i tak wczytane

static var _shader: Shader

static func on() -> bool:
	return Rockskin3D.on()

## Wnęki w płytach: spójne prostokąty kafli `b` w prostokątach CAVES [c0, r0, c1, r1] mapy `rows`.
static func niches(rows: Array, caves: Array) -> Array[Rect2i]:
	var out: Array[Rect2i] = []
	for e: Dictionary in caves:
		for r in range(int(e["r0"]), int(e["r1"]) + 1):
			var c := int(e["c0"])
			while c <= int(e["c1"]):
				if Level3D._ch(rows, c, r) != "b" or out.any(func(q: Rect2i) -> bool: return q.has_point(Vector2i(c, r))):
					c += 1
					continue
				var c1 := c
				while c1 + 1 <= int(e["c1"]) and Level3D._ch(rows, c1 + 1, r) == "b":
					c1 += 1
				var r1 := r
				while r1 + 1 <= int(e["r1"]) and Level3D._ch(rows, c, r1 + 1) == "b":
					r1 += 1
				out.append(Rect2i(c, r, c1 - c + 1, r1 - r + 1))
				c = c1 + 1
	return out

## Kafle wnęk: `Level3D.build_level` nie stawia tu płyt ściany tła (`cave_cells`). Bez skały z modeli pusto.
static func cells(rows: Array, caves: Array) -> Dictionary:
	var out := {}
	if on():
		for q in niches(rows, caves):
			for c in range(q.position.x, q.end.x):
				for r in range(q.position.y, q.end.y):
					out[Vector2i(c, r)] = true
	return out

# ---------------------------------------------------------------- pasy i mapy rzeźby (bez węzłów, także w wątku tła)

## Pasy jaskini o granicach `b` (`Cave3D._bounds`): {tag, p0, u, bend, clip, dir, img, o (m, lewy dolny róg mapy), mods}. `holes` — wnęki (`niches`)
## tej płyty, `occ` — zasłonięcie nieba w punkcie (`Cave3D._occlusion`).
static func plan(b: Dictionary, holes: Array[Rect2i], occ: Callable, foot: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var x0: float = b["x0"]
	var x1: float = b["x1"]
	var yb: float = b["yb"]
	var zs: float = float(b["zf"]) - MOUTH
	var zw: float = float(b["zd"]) + WALL_IN
	var l1 := zs - zw - BEND
	var l2 := x1 - x0 + 2.0 * (SIDE_OUT - BEND)
	var total := 2.0 * l1 + PI * BEND + l2
	var wall := {"tag": "Wall", "p0": Vector3(x0 - SIDE_OUT, foot - FOOT, zs), "u": Vector3.UP, "bend": Vector3(l1, BEND, l2),
			"clip": Vector4(0.0, total, -0.3, yb - foot + FOOT + WALL_UP), "dir": 0.0}
	var roof := {"tag": "Roof", "p0": Vector3(x0 - ROOF_SIDE, yb + ROOF_UP, FRONT_Z - Rockskin3D.ROWS[2].y), "u": Vector3.BACK, "bend": Vector3.ZERO,
			"clip": Vector4(0.0, x1 - x0 + 2.0 * ROOF_SIDE, Rockskin3D.ROWS[1].x - 0.2, Rockskin3D.ROWS[2].y), "dir": 1.0}
	out.append(wall)
	out.append(roof)
	var fl := {"tag": "Floor", "p0": Vector3(x0 - FLOOR_SIDE, foot, FLOOR_Z), "u": Vector3.FORWARD, "bend": Vector3.ZERO,
			"clip": Vector4(0.0, x1 - x0 + 2.0 * FLOOR_SIDE, Rockskin3D.ROWS[0].x, Rockskin3D.ROWS[1].y), "dir": 0.0}
	out.append(fl)
	_wall_map(wall)
	_roof_map(roof, b, holes)
	_floor_map(fl, b)
	for i in holes.size():
		var h := holes[i]
		var nx0 := float(h.position.x) * T
		var nx1 := float(h.end.x) * T
		var y_top := -float(h.position.y) * T
		var y_low := -float(h.end.y) * T
		var tl := NICHE_TUCK.x if nx0 > x0 + 0.01 else NICHE_OUT
		var tr := NICHE_TUCK.x if nx1 < x1 - 0.01 else NICHE_OUT
		var v0 := Rockskin3D.ROWS[1].x
		var sf := {"tag": "Niche%d" % i, "p0": Vector3(nx0 - tl, y_low - NICHE_LOW - 0.35 - v0, NICHE_Z), "u": Vector3.UP, "bend": Vector3.ZERO,
				"clip": Vector4(0.0, nx1 + tr - nx0 + tl, v0, v0 + NICHE_LOW + 0.35 + y_top - y_low + NICHE_TUCK.y), "dir": -1.0,
				"hole": Rect2(nx0, y_low, nx1 - nx0, y_top - y_low), "open": Vector2i(int(tl == NICHE_OUT), int(tr == NICHE_OUT)), "lip": h.end.y == int(roundi(-yb / T))}
		_niche_map(sf)
		out.append(sf)
	for sf in out:
		_shade(sf, occ)
		_mods(sf)
	return out

## Układ pasa w miejscu `s` (m wzdłuż): [punkt bez wysokości, kierunek wzdłuż, krzywizna 1/m]. Jak `frame` w shaderze.
static func frame(sf: Dictionary, s: float) -> Array:
	var p0: Vector3 = sf["p0"]
	var bd: Vector3 = sf["bend"]
	if bd.y == 0.0:
		return [p0 + Vector3(s, 0.0, 0.0), Vector3.RIGHT, 0.0]
	var arc := 0.5 * PI * bd.y
	if s < bd.x:
		return [p0 + Vector3(0.0, 0.0, -s), Vector3.FORWARD, 0.0]
	if s < bd.x + arc:
		var a := (s - bd.x) / bd.y
		return [p0 + Vector3(bd.y - bd.y * cos(a), 0.0, -bd.x - bd.y * sin(a)), Vector3(sin(a), 0.0, -cos(a)), 1.0 / bd.y]
	if s < bd.x + arc + bd.z:
		return [p0 + Vector3(bd.y + s - bd.x - arc, 0.0, -bd.x - bd.y), Vector3.RIGHT, 0.0]
	if s < bd.x + 2.0 * arc + bd.z:
		var a := (s - bd.x - arc - bd.z) / bd.y
		return [p0 + Vector3(bd.y + bd.z + bd.y * sin(a), 0.0, -bd.x - bd.y * cos(a)), Vector3(cos(a), 0.0, sin(a)), 1.0 / bd.y]
	return [p0 + Vector3(2.0 * bd.y + bd.z, 0.0, -bd.x + s - bd.x - 2.0 * arc - bd.z), Vector3.BACK, 0.0]

## Punkt świata: `s`, `v` — m wzdłuż i w poprzek pasa, `rel` — rzeźba modułu (m od średniej). Jak shader wierzchołków.
static func at(sf: Dictionary, s: float, v: float, rel: float) -> Vector3:
	var clip: Vector4 = sf["clip"]
	s = clampf(s, clip.x, clip.y)
	v = clampf(v, clip.z, clip.w)
	var dir: float = sf["dir"]
	if dir > 0.0:
		v = minf(v, sample(sf, s, v).a)
	elif dir < 0.0:
		v = maxf(v, sample(sf, s, v).a)
	var m := sample(sf, s, v)
	var f := frame(sf, s)
	var u: Vector3 = sf["u"]
	return (f[0] as Vector3) + u * v + (f[1] as Vector3).cross(u) * (m.r + m.g * rel)

## Mapa rzeźby w punkcie pasa, dwuliniowo jak karta graficzna.
static func sample(sf: Dictionary, s: float, v: float) -> Color:
	var img: Image = sf["img"]
	var o: Vector2 = sf["o"]
	var p := Vector2((s - o.x) / Q - 0.5, (v - o.y) / Q - 0.5)
	var i := clampi(floori(p.x), 0, img.get_width() - 2)
	var j := clampi(floori(p.y), 0, img.get_height() - 2)
	var f := Vector2(clampf(p.x - float(i), 0.0, 1.0), clampf(p.y - float(j), 0.0, 1.0))
	return img.get_pixel(i, j).lerp(img.get_pixel(i + 1, j), f.x).lerp(img.get_pixel(i, j + 1).lerp(img.get_pixel(i + 1, j + 1), f.x), f.y)

## Pusta mapa pasa: „o”, „n” (teksele), „d” — przesunięcie wzdłuż normalnej (m) i „g” — siła rzeźby w każdym tekselu, „lim” — granica `v` kolumny.
static func _grid(sf: Dictionary, d0: float) -> void:
	var clip: Vector4 = sf["clip"]
	var n := Vector2i(ceili((clip.y - clip.x) / Q), ceili((clip.w - clip.z) / Q)) + Vector2i(2 * PAD, 2 * PAD)
	sf["o"] = Vector2(clip.x, clip.z) - Vector2(PAD, PAD) * Q
	sf["n"] = n
	var d := PackedFloat32Array()
	d.resize(n.x * n.y)
	d.fill(d0)
	var g := d.duplicate()
	g.fill(1.0)
	var lim := PackedFloat32Array()
	lim.resize(n.x)
	sf["d"] = d
	sf["g"] = g
	sf["lim"] = lim

static func _noise(salt: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 2
	n.seed = salt
	return n

## Ścięta bryła dopisana do mapy: wierzch na `h` (m) nachylony, `k` boków ze spadkami, środek `c` i półosie `half` (m), obrót `rot`. Mapa to górna
## obwiednia brył, więc rzeźba jest ciągła, z płaskich ścian i ostrych krawędzi — gładkie garby z szumu czytały się jak plastelina.
static func _block(sf: Dictionary, rng: RandomNumberGenerator, c: Vector2, half: Vector2, h: float, rot: float, k := 5) -> void:
	var tilt := Vector2(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2))
	var dirs := PackedVector2Array()
	var rs := PackedFloat32Array()
	var ks := PackedFloat32Array()
	var a0 := rng.randf() * TAU
	for j in k:
		var a := a0 + TAU * float(j) / float(k) + rng.randf_range(-0.3, 0.3)
		var q := Vector2(cos(a), sin(a))
		dirs.append(q.rotated(rot))
		rs.append(Vector2(q.x * half.x, q.y * half.y).length() * rng.randf_range(0.75, 1.1))
		ks.append(rng.randf_range(0.9, 1.9))
	var o: Vector2 = sf["o"]
	var n: Vector2i = sf["n"]
	var d: PackedFloat32Array = sf["d"]
	var reach := half.length() + (h + 1.6) / 0.9
	for j in range(maxi(floori((c.y - reach - o.y) / Q), 0), mini(ceili((c.y + reach - o.y) / Q), n.y - 1) + 1):
		for i in range(maxi(floori((c.x - reach - o.x) / Q), 0), mini(ceili((c.x + reach - o.x) / Q), n.x - 1) + 1):
			var w := o + Vector2(float(i) + 0.5, float(j) + 0.5) * Q - c
			var cut := 0.0
			for m in k:
				cut = maxf(cut, ks[m] * (dirs[m].dot(w) - rs[m]))
			var p := h + tilt.dot(w) - cut
			if p > d[j * n.x + i]:
				d[j * n.x + i] = p
	sf["d"] = d

## Tylna ściana z bokami: wykroty (podłoże mapy), ławice, filary od dna do stropu albo tylko z dołu / z góry, piarg u stóp i przewieszki pod stropem.
static func _wall_map(sf: Dictionary) -> void:
	_grid(sf, 0.0)
	var o: Vector2 = sf["o"]
	var n: Vector2i = sf["n"]
	var clip: Vector4 = sf["clip"]
	var d: PackedFloat32Array = sf["d"]
	var low := _noise(11, 0.09)
	for j in n.y:
		for i in n.x:
			d[j * n.x + i] = -0.95 + 0.55 * low.get_noise_2d(o.x + float(i) * Q, o.y + float(j) * Q)
	sf["d"] = d
	var rng := RandomNumberGenerator.new()
	rng.seed = 8714
	var top := clip.w - WALL_UP                                    # wysokość stropu nad stopą ściany
	var s := 1.0
	while s < clip.y:                                              # ławice: rzędy w upadzie warstw
		var v := rng.randf_range(0.2, 1.6)
		while v < clip.w:
			if rng.randf() < 0.82:
				_block(sf, rng, Vector2(s + rng.randf_range(-1.2, 1.2), v), Vector2(rng.randf_range(1.1, 2.3), rng.randf_range(0.6, 1.3)), rng.randf_range(-0.7, 0.45), 0.24 + rng.randf_range(-0.2, 0.2))
			v += rng.randf_range(1.9, 2.9)
		s += rng.randf_range(2.8, 4.0)
	s = 7.5
	while s < clip.y - 5.0:                                        # filary
		var kind := rng.randf()
		var c := Vector2(s, top * 0.5)
		var half := Vector2(rng.randf_range(0.55, 1.15), top * 0.62)
		if kind < 0.27:                                            # przypora: tylko od dna
			c.y = top * rng.randf_range(0.08, 0.2)
			half.y = top * rng.randf_range(0.28, 0.4)
			half.x *= 1.5
		elif kind < 0.5:                                           # nawis pod stropem
			c.y = top * rng.randf_range(0.85, 0.95)
			half.y = top * rng.randf_range(0.2, 0.34)
			half.x *= 1.6
		_block(sf, rng, c, half, rng.randf_range(1.15, WALL_MAX), rng.randf_range(-0.16, 0.16), 6)
		_block(sf, rng, c + Vector2(rng.randf_range(-1.6, 1.6), rng.randf_range(-1.5, 1.5)), Vector2(half.x * 1.5, half.y * 0.6), rng.randf_range(0.35, 0.8), rng.randf_range(-0.3, 0.3))
		s += rng.randf_range(4.6, 9.4)
	s = 0.5
	while s < clip.y:                                              # u stóp i pod stropem ściana wychodzi do przodu nierówno: styki nie są prostą linią
		_block(sf, rng, Vector2(s, rng.randf_range(-0.3, 0.35)), Vector2(rng.randf_range(0.7, 1.7), rng.randf_range(0.3, 0.75)), rng.randf_range(0.1, 1.15), rng.randf_range(-0.3, 0.3))
		_block(sf, rng, Vector2(s + 1.1, top + rng.randf_range(-0.7, 0.5)), Vector2(rng.randf_range(1.0, 2.2), rng.randf_range(0.5, 1.1)), rng.randf_range(0.0, 1.3), rng.randf_range(-0.3, 0.3))
		s += rng.randf_range(1.6, 3.3)
	d = sf["d"]
	var bd: Vector3 = sf["bend"]
	var arc := 0.5 * PI * bd.y
	var fine := _noise(5, 0.5)
	for i in n.x:
		var sc := o.x + (float(i) + 0.5) * Q
		var e := minf(sc, clip.y - sc)                               # m od wylotu wzdłuż boku
		var cap := minf(WALL_MAX, -0.35 + 0.8 * maxf(e, 0.0))        # przy wylocie bok zaczyna się w skale, za ościeżem
		var turn := absf(e - bd.x - 0.5 * arc)                       # w narożniku przesunięcie z rzeźbą modułu mniejsze niż promień: dalej pas składał się na pół w pionową, prostą krawędź
		cap = minf(cap, 0.35 * bd.y + 0.9 * maxf(turn - 0.5 * arc, 0.0))
		for j in n.y:
			var k := j * n.x + i
			d[k] = minf(d[k] + 0.13 * fine.get_noise_2d(sc, float(j) * Q), cap)
	sf["d"] = d
	var r1 := Rockskin3D.ROWS[1]
	for c in range(4, ceili(clip.y / MOD) + 1, 4):                 # styk kompletów: górne rzędy zamieniają się miejscami (`_mods`)
		_seam(sf, Vector2(float(c) * MOD, r1.x), Vector2(float(c) * MOD, clip.w))
	for c in range(4, ceili(clip.y / MOD) + 1, 8):
		for v: float in [r1.x, r1.x + Rockskin3D.ROWS[2].y - Rockskin3D.ROWS[2].x]:
			_seam(sf, Vector2(float(c) * MOD, v), Vector2(minf(float(c + 4) * MOD, clip.y), v))

## Spękanie wzdłuż odcinka a–b (pionowego albo poziomego), na którym brzegi modułów do siebie nie pasują: rzeźba słabsza, skała głębiej.
static func _seam(sf: Dictionary, a: Vector2, b: Vector2) -> void:
	var o: Vector2 = sf["o"]
	var n: Vector2i = sf["n"]
	var d: PackedFloat32Array = sf["d"]
	var g: PackedFloat32Array = sf["g"]
	var lo := ((a - Vector2(SEAM_W, SEAM_W) - o) / Q).floor()
	var hi := ((b + Vector2(SEAM_W, SEAM_W) - o) / Q).ceil()
	for j in range(maxi(int(lo.y), 0), mini(int(hi.y), n.y - 1) + 1):
		for i in range(maxi(int(lo.x), 0), mini(int(hi.x), n.x - 1) + 1):
			var p := o + Vector2(float(i) + 0.5, float(j) + 0.5) * Q
			var k := 1.0 - smoothstep(0.0, SEAM_W, p.distance_to(p.clamp(a, b)))
			g[j * n.x + i] = minf(g[j * n.x + i], lerpf(1.0, SEAM_G, k))
			d[j * n.x + i] -= SEAM_D * k * k
	sf["d"] = d
	sf["g"] = g

## Strop: ławice zwisające do ROOF_MAX, przedni brzeg nad pasem spodu płyty. Pod wnęką z otwartym dołem (`holes`) strop zaczyna się dopiero za jej wargą.
static func _roof_map(sf: Dictionary, b: Dictionary, holes: Array[Rect2i]) -> void:
	_grid(sf, 0.0)
	var o: Vector2 = sf["o"]
	var n: Vector2i = sf["n"]
	var clip: Vector4 = sf["clip"]
	var p0: Vector3 = sf["p0"]
	var d: PackedFloat32Array = sf["d"]
	var low := _noise(29, 0.11)
	for j in n.y:
		for i in n.x:
			d[j * n.x + i] = -0.25 + 0.5 * low.get_noise_2d(o.x + float(i) * Q, o.y + float(j) * Q)
	sf["d"] = d
	var rng := RandomNumberGenerator.new()
	rng.seed = 4402
	var s := 1.0
	while s < clip.y:
		var v := clip.z + rng.randf_range(1.5, 3.0)
		while v < clip.w - 0.8:
			_block(sf, rng, Vector2(s + rng.randf_range(-1.0, 1.0), v), Vector2(rng.randf_range(0.9, 2.2), rng.randf_range(0.6, 1.4)), rng.randf_range(-0.3, ROOF_MAX), rng.randf_range(-0.6, 0.6))
			v += rng.randf_range(1.6, 2.6)
		s += rng.randf_range(2.4, 3.8)
	d = sf["d"]
	var lim: PackedFloat32Array = sf["lim"]
	for i in n.x:
		var sc := o.x + (float(i) + 0.5) * Q
		var x := p0.x + sc
		var under := 0.0                                             # 1 — pod wnęką z wargą
		for h in holes:
			if h.end.y == roundi(-float(b["yb"]) / T):
				under = maxf(under, smoothstep(float(h.position.x) * T - 0.95, float(h.position.x) * T - 0.2, x) * (1.0 - smoothstep(float(h.end.x) * T + 0.2, float(h.end.x) * T + 0.95, x)))
		lim[i] = lerpf(FRONT_Z, NICHE_Z - 0.5, under) - p0.z
		for j in n.y:
			var e := maxf(lim[i] - (o.y + (float(j) + 0.5) * Q), 0.0)     # m za przednim brzegiem
			d[j * n.x + i] = minf(minf(d[j * n.x + i], ROOF_MAX), lerpf(ROOF_UP - ROOF_HIDE, ROOF_UP - 0.1, under) + 1.0 * e)
	sf["d"] = d
	sf["lim"] = lim
	_seam(sf, Vector2(4.0 * MOD, clip.z), Vector2(4.0 * MOD, clip.w))

## Dno: niskie ławice, ku ścianie usypisko, a z przodu brzeg, który nierówno wchodzi pod grunt gry — prosta krawędź płaskiego dna była jak od linijki.
static func _floor_map(sf: Dictionary, b: Dictionary) -> void:
	_grid(sf, 0.16)
	var o: Vector2 = sf["o"]
	var n: Vector2i = sf["n"]
	var clip: Vector4 = sf["clip"]
	var p0: Vector3 = sf["p0"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 6120
	var zw := float(b["zd"]) + WALL_IN
	var s := 0.5
	while s < clip.y:
		var v := rng.randf_range(0.8, 1.6)
		while v < clip.w:
			var back := smoothstep(3.2, 0.2, p0.z - v - zw)               # 1 — pod ścianą
			_block(sf, rng, Vector2(s + rng.randf_range(-0.7, 0.7), v), Vector2(rng.randf_range(0.4, 1.3), rng.randf_range(0.3, 0.8)),
					rng.randf_range(0.1, 0.35) + back * rng.randf_range(0.0, 0.75), rng.randf_range(-0.7, 0.7))
			v += rng.randf_range(0.9, 1.7)
		s += rng.randf_range(1.3, 2.3)
	var d: PackedFloat32Array = sf["d"]
	var g: PackedFloat32Array = sf["g"]
	var wob := _noise(83, 0.3)
	for i in n.x:
		var x := p0.x + o.x + (float(i) + 0.5) * Q
		var side := smoothstep(3.2, 0.6, minf(x - float(b["x0"]), float(b["x1"]) - x))
		var line := lerpf(FLOOR_LINE.x, FLOOR_LINE.y, side) + 0.4 * wob.get_noise_2d(x, 0.0)
		for j in n.y:
			var k := j * n.x + i
			var e := line - (p0.z - (o.y + (float(j) + 0.5) * Q))          # m za linią wynurzenia
			d[k] = minf(d[k], -0.42 + 0.7 * e)
			g[k] = lerpf(FLOOR_G.x, FLOOR_G.y, smoothstep(2.0, 5.5, e))
	sf["d"] = d
	sf["g"] = g

## Ściana wnęki: niecka z brył, brzegi za kaflami na NICHE_EDGE, dołem warga, która zawraca w głąb do stropu jaskini.
static func _niche_map(sf: Dictionary) -> void:
	_grid(sf, -1.05)
	var o: Vector2 = sf["o"]
	var n: Vector2i = sf["n"]
	var clip: Vector4 = sf["clip"]
	var p0: Vector3 = sf["p0"]
	var hole: Rect2 = sf["hole"]
	var opened: Vector2i = sf["open"]
	var lip: bool = sf["lip"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 9103
	var v0 := hole.position.y - p0.y                                # spód płyty we współrzędnej v
	var s := 0.8
	while s < clip.y:
		var v := v0 + rng.randf_range(0.9, 1.8)
		while v < clip.w:
			_block(sf, rng, Vector2(s + rng.randf_range(-0.8, 0.8), v), Vector2(rng.randf_range(0.7, 1.7), rng.randf_range(0.5, 1.1)), rng.randf_range(-0.85, 0.35), 0.24 + rng.randf_range(-0.25, 0.25))
			v += rng.randf_range(1.3, 2.1)
		s += rng.randf_range(2.0, 3.0)
	if lip:                                                         # warga: ławice wzdłuż spodu, nierówno wysunięte
		s = 0.4
		while s < clip.y:
			_block(sf, rng, Vector2(s, v0 + rng.randf_range(0.0, 0.45)), Vector2(rng.randf_range(0.8, 1.9), rng.randf_range(0.25, 0.6)), rng.randf_range(0.1, 0.8), rng.randf_range(-0.2, 0.3))
			s += rng.randf_range(1.5, 2.8)
	var d: PackedFloat32Array = sf["d"]
	var g: PackedFloat32Array = sf["g"]
	var lim: PackedFloat32Array = sf["lim"]
	var edge := NICHE_EDGE - NICHE_Z
	var wob := _noise(71, 0.35)
	var fine := _noise(6, 0.6)
	for i in n.x:
		var x := p0.x + o.x + (float(i) + 0.5) * Q
		lim[i] = v0 - NICHE_LOW + 0.3 * wob.get_noise_2d(x, 3.0) if lip else clip.z
		if lip:                                                      # za kaflem boku skała kończy się nad spodem płyty
			for q: Vector2 in [Vector2(hole.position.x - x, float(1 - opened.x)), Vector2(x - hole.end.x, float(1 - opened.y))]:
				if q.y > 0.0 and q.x > 0.0:
					lim[i] = lerpf(lim[i], v0 + 0.95, smoothstep(0.7, 1.0, q.x))
		for j in n.y:
			var k := j * n.x + i
			var y := p0.y + o.y + (float(j) + 0.5) * Q
			var p := d[k] + 0.12 * fine.get_noise_2d(x, y)
			var steep := 1.05 + 0.7 * wob.get_noise_2d(x * 1.7, y * 1.7)
			var ex := hole.end.y - y                                    # m od najbliższego kafla (ujemne — za nim); w narożnikach zaokrąglone
			var away := 1e3                                             # m od otwartego boku
			for q: Vector2 in [Vector2(x - hole.position.x, float(opened.x)), Vector2(hole.end.x - x, float(opened.y))]:
				if q.y == 0.0:
					ex = _smin(ex, q.x)
				else:
					away = minf(away, q.x)
			if not lip:
				ex = _smin(ex, y - hole.position.y)
			var near := edge + NICHE_BUMP * smoothstep(-0.1, 0.4, wob.get_noise_2d(x * 1.3, y * 1.3 + 60.0)) * smoothstep(-0.6, 0.0, ex)
			p = maxf(p, near - steep * maxf(ex, 0.0))                   # przy kaflach skała wychodzi do ich tyłu
			if away < 1e2:                                              # przy końcu płyty obrzeże, a za nim cofnięcie pod czoło zbocza
				var at := away + clampf(0.18 + 0.4 * wob.get_noise_2d(y * 1.5, 40.0), 0.04, NICHE_OUT - 0.02)   # m do linii, za którą skała chowa się pod czoło
				p = maxf(p, edge + NICHE_OVER - 1.1 * steep * at) if at > 0.0 else edge + NICHE_OVER + 2.5 * at
			if lip:
				var yl := y - hole.position.y - 0.18 - 0.4 * wob.get_noise_2d(x, 90.0)      # m nad załamaniem wargi
				if yl < 0.0:
					p += NICHE_DIVE * yl
			g[k] = lerpf(Rockskin3D.RELIEF_WALL, 1.0, smoothstep(0.0, 1.0, minf(ex, absf(away))))
			d[k] = minf(p, NICHE_MAX - NICHE_Z - REL.y * g[k])
	sf["d"] = d
	sf["g"] = g
	sf["lim"] = lim

## Mniejsza z dwóch odległości, zaokrąglona tam, gdzie są podobne (narożnik wnęki).
static func _smin(a: float, b: float) -> float:
	var h := maxf(2.2 - absf(a - b), 0.0) / 2.2
	return minf(a, b) - h * h * 0.6

## Zasłonięcie wnętrza i obraz mapy: R — przesunięcie (m), G — siła rzeźby, B — światło nieba (1 — otwarte), A — granica `v`. Wykroty (głębiej niż
## średnia wokół, CREVICES) są ciemniejsze od filarów, więc wielki relief czyta się też bez światła z boku.
static func _shade(sf: Dictionary, occ: Callable) -> void:
	var o: Vector2 = sf["o"]
	var n: Vector2i = sf["n"]
	var d: PackedFloat32Array = sf["d"]
	var g: PackedFloat32Array = sf["g"]
	var lim: PackedFloat32Array = sf["lim"]
	var soft: Array[PackedFloat32Array] = []
	for cr: Array in CREVICES:
		var im := Image.create_from_data(n.x, n.y, false, Image.FORMAT_RF, d.to_byte_array())
		im.resize(maxi(roundi(float(n.x) * Q / float(cr[0])), 2), maxi(roundi(float(n.y) * Q / float(cr[0])), 2), Image.INTERPOLATE_TRILINEAR)
		im.resize(n.x, n.y, Image.INTERPOLATE_CUBIC)
		soft.append(im.get_data().to_float32_array())
	var u: Vector3 = sf["u"]
	var img := Image.create_empty(n.x, n.y, false, Image.FORMAT_RGBAF)
	var niche := String(sf["tag"]).begins_with("Niche")
	for i in n.x:
		var s := o.x + (float(i) + 0.5) * Q
		var f := frame(sf, s)
		var nrm := (f[1] as Vector3).cross(u)
		for j in n.y:
			var k := j * n.x + i
			var p: Vector3 = (f[0] as Vector3) + u * (o.y + (float(j) + 0.5) * Q) + nrm * d[k]
			var sky: float = lerpf(1.0, 0.6, clampf((NICHE_EDGE - p.z) / 2.2, 0.0, 1.0)) if niche else occ.call(p)
			for ci in CREVICES.size():
				sky *= 1.0 - float(CREVICES[ci][2]) * smoothstep(0.04, float(CREVICES[ci][1]), soft[ci][k] - d[k])
			img.set_pixel(i, j, Color(d[k], g[k], sky, lim[i]))
	img.convert(Image.FORMAT_RGBAH)
	sf["img"] = img
	for key: String in ["d", "g", "lim", "n"]:
		sf.erase(key)

## Moduły pasa: {key, at (przesunięcie s, v), box (świat), lod, id}. Kolumny a–d idą po kolei (tylko wtedy brzegi sąsiadów pasują), więc ten sam
## moduł wraca dopiero 32 m dalej — szerzej niż kadr na płaszczyźnie gry; na tylnej ścianie, gdzie kadr ma ok. 38 m, drugi komplet ma
## zamienione górne rzędy, a pod wszystkim leży inna rzeźba. Strop, dno i wnęka zaczynają od innych kolumn niż ściana za nimi.
static func _mods(sf: Dictionary) -> void:
	var clip: Vector4 = sf["clip"]
	var tag: String = sf["tag"]
	var wall := tag == "Wall"
	var ph: int = {"Roof": 2, "Floor": 3}.get(tag, 0)
	var out: Array[Dictionary] = []
	for i in range(floori(clip.x / MOD), ceili(clip.y / MOD)):
		for r in range(0 if wall or tag == "Floor" else 1, 3):
			var file := r
			var dv := 0.0
			if wall and r > 0 and posmod(i / 4, 2) == 1:
				file = 3 - r
				dv = Rockskin3D.ROWS[1].x - Rockskin3D.ROWS[2].x if r == 1 else Rockskin3D.ROWS[2].y - Rockskin3D.ROWS[1].y
			var span := Rockskin3D.ROWS[file] + Vector2(dv, dv)
			if span.x > clip.w - 0.1 or span.y < clip.z + 0.1:
				continue
			out.append({"key": String(Rockskin3D.COLS[posmod(i + ph, 4)]) + str(file), "at": Vector2(float(i) * MOD, dv), "id": "%d_%d" % [i, r],
					"lod": float(LODS["Wall0" if wall and r == 0 else ("Niche" if tag.begins_with("Niche") else tag)]),
					"box": _box(sf, Rect2(float(i) * MOD - 0.25, span.x - 0.25, MOD + 0.5, span.y - span.x + 0.5))})
	sf["mods"] = out

## Pudło pola `q` (m wzdłuż i w poprzek pasa) po odkształceniu: bez niego silnik odrzucałby moduły według siatki z pliku.
static func _box(sf: Dictionary, q: Rect2) -> AABB:
	var out := AABB(at(sf, q.position.x, q.position.y, 0.0), Vector3.ZERO)
	var nx := ceili(q.size.x / 0.5)
	var ny := ceili(q.size.y / 0.5)
	for j in ny + 1:
		for i in nx + 1:
			var p := q.position + Vector2(q.size.x * float(i) / float(nx), q.size.y * float(j) / float(ny))
			out = out.expand(at(sf, p.x, p.y, REL.x)).expand(at(sf, p.x, p.y, REL.y))
	return out.grow(0.12)

# ---------------------------------------------------------------- węzły

## Moduły pasów `sfs` (`plan`) pod `parent`; `nm` — przedrostek nazw węzłów.
static func build(parent: Node3D, sfs: Array[Dictionary], nm: String) -> void:
	for sf in sfs:
		var tex := ImageTexture.create_from_image(sf["img"])
		var mats := {}
		for m: Dictionary in sf["mods"]:
			var key: String = m["key"]
			var mesh := Rockskin3D.module_mesh(key)
			if mesh == null:
				continue
			if not mats.has(key):
				mats[key] = _material(sf, key, tex)
			var mi := MeshInstance3D.new()
			mi.name = "%s%s_%s" % [nm, sf["tag"], m["id"]]
			mi.mesh = mesh
			mi.material_override = mats[key]
			mi.set_instance_shader_parameter("ofs", m["at"])
			mi.custom_aabb = m["box"]                                # położenie liczy shader: węzeł stoi w zerze świata
			mi.lod_bias = float(m["lod"])
			parent.add_child(mi)
		if sf["tag"] == "Floor":
			_rubble(parent, sf, nm)

## Luźne głazy na dnie (`MultiMesh` na model): gęsto w usypisku pod ścianą, z rzadka bliżej wylotu, do 1/3 zanurzone w dnie.
static func _rubble(parent: Node3D, sf: Dictionary, nm: String) -> void:
	var clip: Vector4 = sf["clip"]
	var p0: Vector3 = sf["p0"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 3307
	var xfs: Array[Array] = [[], [], []]
	for i in int((clip.y - clip.x) * RUBBLE):
		var s := rng.randf_range(clip.x + FLOOR_SIDE, clip.y - FLOOR_SIDE)
		var far := 1.0 - rng.randf() * rng.randf() * rng.randf()              # 1 — pod ścianą
		var v := lerpf(p0.z - FLOOR_LINE.y + 0.4, clip.w - 1.3, far)
		var size := rng.randf_range(0.18, 0.55) * (1.8 if rng.randf() < 0.14 else 1.0) * lerpf(0.6, 1.0, far)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6)))
		b = b.scaled_local(Vector3(size, size * rng.randf_range(0.7, 1.0), size * rng.randf_range(0.75, 1.1)))
		xfs[rng.randi() % 3].append([Transform3D(b, at(sf, s, v, 0.0) + Vector3(0.0, size * 0.15, 0.0)), sample(sf, s, v).b * rng.randf_range(0.8, 1.15)])
	for k in BOULDERS.size():
		var mm := Level3D.model_mesh(BOULDERS[k])
		if mm.is_empty() or xfs[k].is_empty():
			continue
		var mesh: Mesh = mm[0]
		var bb: AABB = (mm[1] as Transform3D) * mesh.get_aabb()
		var fit := Transform3D(Basis.from_scale(Vector3.ONE / maxf(bb.get_longest_axis_size(), 0.01)), Vector3.ZERO).translated_local(-bb.get_center()) * (mm[1] as Transform3D)   # środek w zerze, najdłuższy bok 1 m
		var m := MultiMesh.new()
		m.transform_format = MultiMesh.TRANSFORM_3D
		m.use_colors = true
		m.mesh = mesh
		m.instance_count = xfs[k].size()
		for i in xfs[k].size():
			m.set_instance_transform(i, (xfs[k][i][0] as Transform3D) * fit)
			var sky: float = lerpf(ALB_IN, 1.0, clampf(xfs[k][i][1], 0.0, 1.0))
			m.set_instance_color(i, Color(RUBBLE_TINT.r * sky, RUBBLE_TINT.g * sky, RUBBLE_TINT.b * sky))
		var mi := MultiMeshInstance3D.new()
		mi.name = "%sRubble%d" % [nm, k]
		mi.multimesh = m
		mi.lod_bias = 0.3
		parent.add_child(mi)

static func _material(sf: Dictionary, key: String, tex: Texture2D) -> ShaderMaterial:
	if _shader == null:
		_shader = PipeWarm.shader(SHADER)
	var img: Image = sf["img"]
	var o: Vector2 = sf["o"]
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("alb_tex", load(Rockskin3D.DIR + "rs_%s_albedo.jpg" % key))
	m.set_shader_parameter("osn_tex", load(Rockskin3D.DIR + "rs_%s_osn.png" % key))
	m.set_shader_parameter("orm_tex", load(Rockskin3D.DIR + "rs_%s_orm.jpg" % key))
	m.set_shader_parameter("map_tex", tex)
	m.set_shader_parameter("map_rect", Vector4(o.x, o.y, 1.0 / (float(img.get_width()) * Q), 1.0 / (float(img.get_height()) * Q)))
	m.set_shader_parameter("p0", sf["p0"])
	m.set_shader_parameter("ax_u", sf["u"])
	m.set_shader_parameter("bend", sf["bend"])
	m.set_shader_parameter("clip", sf["clip"])
	m.set_shader_parameter("lim_dir", sf["dir"])
	m.set_shader_parameter("z_ref", Rockskin3D.Z_REF)
	m.set_shader_parameter("tone", Rockskin3D.TONE)
	m.set_shader_parameter("tone_var", Rockskin3D.TONE_VAR)
	m.set_shader_parameter("alb_in", ALB_IN)
	return m

const SHADER := """
shader_type spatial;
render_mode cull_back, diffuse_burley;
// Tekstury wypalone do UV modułu, jak w `Rockskin3D.SHADER`.
uniform sampler2D alb_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D osn_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // normalna w układzie modułu
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, repeat_disable;   // R — AO, G — szorstkość, B — wilgoć
uniform sampler2D map_tex : filter_linear, repeat_disable;                      // `Caveskin3D._shade`
uniform vec4 map_rect;            // lewy dolny róg mapy (m pasa), 1 / szerokość, 1 / wysokość
uniform vec3 p0;                  // początek pasa w świecie
uniform vec3 ax_u;                // kierunek poprzeczny pasa (y modułu)
uniform vec3 bend;                // długość boku, promień narożnika, długość tylnej ściany (m); promień 0 — pas prosty wzdłuż x
uniform vec4 clip;                // pole pasa: s od, do, v od, do
uniform float lim_dir;            // granica v z mapy (A): 1 — górna, −1 — dolna, 0 — bez
uniform float z_ref = -0.05;
uniform vec3 tone = vec3(1.0);
uniform float tone_var = 0.0;
uniform float alb_in = 0.55;      // `Caveskin3D.ALB_IN`
uniform float ao_light = 0.25;
instance uniform vec2 ofs;        // przesunięcie modułu w pasie (m)
varying vec3 v_tone;
varying vec3 v_def;               // xy — nachylenie wielkiego reliefu, z — siła rzeźby
varying vec3 v_dir;               // xy — kierunek pasa (x, z świata), z — skrócenie wzdłuż łuku
varying float v_sky;

vec4 map(vec2 p) { return textureLod(map_tex, (p - map_rect.xy) * map_rect.zw, 0.0); }

// punkt pasa (`Caveskin3D.frame`); `dir` — kierunek w x–z, `cur` — krzywizna
vec3 frame(float s, out vec2 dir, out float cur) {
	dir = vec2(1.0, 0.0);
	cur = 0.0;
	if (bend.y == 0.0) { return p0 + vec3(s, 0.0, 0.0); }
	float arc = 1.5707963 * bend.y;
	if (s < bend.x) { dir = vec2(0.0, -1.0); return p0 + vec3(0.0, 0.0, -s); }
	s -= bend.x;
	if (s < arc) {
		float a = s / bend.y;
		dir = vec2(sin(a), -cos(a));
		cur = 1.0 / bend.y;
		return p0 + vec3(bend.y - bend.y * cos(a), 0.0, -bend.x - bend.y * sin(a));
	}
	s -= arc;
	if (s < bend.z) { return p0 + vec3(bend.y + s, 0.0, -bend.x - bend.y); }
	s -= bend.z;
	if (s < arc) {
		float a = s / bend.y;
		dir = vec2(cos(a), sin(a));
		cur = 1.0 / bend.y;
		return p0 + vec3(bend.y + bend.z + bend.y * sin(a), 0.0, -bend.x - bend.y * cos(a));
	}
	dir = vec2(0.0, 1.0);
	return p0 + vec3(2.0 * bend.y + bend.z, 0.0, -bend.x + s - arc);
}

// normalna z układu modułu: kofaktor jakobianu (przesunięcie F(s, v) + siła · z i skrócenie k wzdłuż łuku), potem układ pasa → świat
vec3 to_world(vec3 n) {
	n = vec3(v_def.z * n.x - v_def.x * n.z, v_dir.z * (v_def.z * n.y - v_def.y * n.z), v_dir.z * n.z);
	vec3 t = normalize(vec3(v_dir.x, 0.0, v_dir.y));
	return normalize(t * n.x + ax_u * n.y + cross(t, ax_u) * n.z);
}

void vertex() {
	float rel = VERTEX.z - z_ref;
	vec2 p = clamp(VERTEX.xy + ofs, clip.xz, clip.yw);
	float lim = map(p).a;
	if (lim_dir > 0.0) { p.y = min(p.y, lim); }
	if (lim_dir < 0.0) { p.y = max(p.y, lim); }
	const float D = 0.13;
	vec4 m = map(p);
	vec4 mx = map(p + vec2(D, 0.0)) - map(p - vec2(D, 0.0));
	vec4 my = map(p + vec2(0.0, D)) - map(p - vec2(0.0, D));
	v_def = vec3(vec2(mx.r + mx.g * rel, my.r + my.g * rel) / (2.0 * D), m.g);
	v_sky = m.b;
	float d = m.r + m.g * rel;
	vec2 dir;
	float cur;
	vec3 q = frame(p.x, dir, cur);
	v_dir = vec3(dir, max(1.0 - cur * d, 0.15));
	vec3 t = vec3(dir.x, 0.0, dir.y);
	float w = 0.6 * sin(0.19 * p.x + 1.9 * sin(0.07 * p.x)) + 0.4 * sin(0.47 * p.x + 0.61 * p.y + 1.3);
	v_tone = tone * (1.0 + tone_var * w * vec3(1.25, 1.0, 0.7));
	VERTEX = q + ax_u * p.y + cross(t, ax_u) * d;
	NORMAL = to_world(NORMAL);
}

void fragment() {
	vec3 o = texture(orm_tex, UV).rgb;
	ALBEDO = texture(alb_tex, UV).rgb * v_tone * mix(alb_in, 1.0, v_sky);
	NORMAL = normalize((VIEW_MATRIX * vec4(to_world(texture(osn_tex, UV).rgb * 2.0 - 1.0), 0.0)).xyz);
	ROUGHNESS = o.g;
	AO = o.r * v_sky;
	AO_LIGHT_AFFECT = ao_light;
}
"""
