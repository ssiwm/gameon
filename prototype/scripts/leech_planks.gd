extends Node3D
## Niskie kładki nad basenem Pijawki (B1): ciało przechodzi przez deski, więc deski pękają, rozchylają się wokół niego i opierają o nie, a gdy się
## schowa, opadają na miejsce z odbiciem (raport Pijawka-AAA L19, decyzja autora 2a). Do 1.7.1015 deski przechodziły przez ciało. Tylko obraz:
## kolizja i chodzenie po kładce bez zmian.
## Deska, legar i konsola to belki z `Level3D` na szkielecie: kość na każdą połówkę deski, odcinek legara i konsolę. W spoczynku pęknięcia nie
## widać (słoje biegną przez cięcie, a drzazgi siedzą w sąsiedniej połówce). Kładka bez ruchu nic nie kosztuje: kości stoją.

const Level3D := preload("res://scripts/level3d.gd")
const Deck3D := preload("res://scripts/deck3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const GROUP := "leech_planks"

const CUT_Z := Vector2(-0.10, 0.06)           ## m: miejsce pęknięcia deski w głąb (losowe)
const JOIST_SEG := 0.66                       ## m: odcinek legara
const SPIKES := 3                             ## drzazgi na jednym złamanym końcu
const FIT := 0.96                             ## promień ciała liczony do dziury: fałdy skóry stykają się z drewnem
const GAP := 0.03                             ## m: luz między ciałem a deską
const REACH := 5.0                            ## m nad taflą: wyżej wiszą kraty, tam ciało nie sięga
const OPEN_W := 30.0                          ## rad/s i tłumienie sprężyny: deski puszczają od razu…
const OPEN_D := 0.55
const SHUT_W := 11.0                          ## …a wracają jak opadające drewno, z odbiciem
const SHUT_D := 0.42
const BOUNCE := 0.28
const SHUT_WAIT := 0.22                       ## s: deski opadają jedna po drugiej, nie wszystkie naraz
const AFTER := 14.0                           ## 1/s: jak szybko oparte deski nadążają za kołyszącym się ciałem…
const PUSH := 48.0                            ## …a jak szybko, gdy samo je odpycha
const SIDE_KEEP := 0.4                        ## m: o tyle bliżej musi być druga strona otworu, żeby deska zmieniła bok
const STEP := 1.0 / 60.0
const CRACK_MIN := 3                          ## tyle desek naraz to trzask…
const CRACK_EVERY := 0.6                      ## …najwyżej co tyle s

enum { FRONT, REAR, JOIST, ARM }

signal cracked(at: Vector3, width: float)     ## ciało przebiło kładkę
signal landed(at: Vector3)                    ## deski spadły na legary

class Part:
	var bone := 0
	var kind := 0
	var p := Vector3.ZERO                     ## punkt obrotu w spoczynku
	var x := 0.0
	var size := 0.0                           ## m: długość połówki deski albo legara
	var z := 0.0                              ## oś w głąb (legar), miejsce pęknięcia (deska)
	var r := Vector3.ZERO                     ## stałe losowe odchyłki −1…1
	var o := 0.0                              ## 0 leży, 1 odchylona
	var v := 0.0
	var on := false
	var wait := 0.0
	var fresh := true                         ## pierwszy cel przyjmij bez wygładzania
	var side := 1.0                           ## bok otworu, o który opiera się złożona połówka
	var fold := false                         ## przednia połówka złożona na bok jak tylna, bo ciało wychodzi przed kładkę
	var q := Quaternion.IDENTITY
	var to := Vector3.ZERO

class Deck:
	var x0 := 0.0
	var x1 := 0.0
	var step := 0.1
	var sk: Skeleton3D
	var planks: Array[Part] = []              ## na przemian: przednia i tylna połówka
	var rest: Array[Part] = []                ## legary i konsole
	var live: Array[Part] = []
	var hush := 0.0

var _decks: Array[Deck] = []
var _y := 0.0                                 ## środek grubości pokładu
var _top := 0.0

## Ciągi desek `-` nad wodą basenu `pool` (kolumny od–do): Vector3i(c0, c1 wyłącznie, wiersz).
static func runs(rows: Array, pool: Array) -> Array:
	var out: Array = []
	if pool.size() < 2:
		return out
	for r in rows.size():
		var line: String = rows[r]
		var c := 0
		while c < line.length():
			if line[c] != "-":
				c += 1
				continue
			var c0 := c
			while c < line.length() and line[c] == "-":
				c += 1
			if c > int(pool[0]) and c0 <= int(pool[1]):
				out.append(Vector3i(c0, c, r))
	return out

## Kładki `list` (z `runs`) pod `parent`; `Timber3D.loose_decks` musi je już znać, żeby `build_level` nie postawił ich drugi raz.
static func build(parent: Node3D, rows: Array, list: Array) -> Node3D:
	if list.is_empty():
		return null
	var me := new()
	me.name = "LeechPlanks"
	me.add_to_group(GROUP)
	parent.add_child(me)
	var arms: Array = Deck3D.deck_bracket_parts(rows, true)["list"]
	for q: Vector3i in list:
		me._build_deck(q, arms)
	return me

func _build_deck(q: Vector3i, arms: Array) -> void:
	var d := Deck.new()
	d.x0 = float(q.x) * Level3D.T
	d.x1 = float(q.y) * Level3D.T
	d.sk = Skeleton3D.new()
	d.sk.name = "Deck%d" % q.x
	add_child(d.sk)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(q.x, q.z + 1000))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_weights(PackedFloat32Array([1.0, 0.0, 0.0, 0.0]))
	var base := 0
	var pd := Deck3D.plank_deck_parts(q.z, q.x, q.y)
	d.step = (d.x1 - d.x0) / float((pd["planks"] as Array).size())
	for xf: Transform3D in pd["planks"]:
		var half := xf.basis.get_scale() * 0.5
		var a := xf.origin - half
		var b := xf.origin + half
		var cut := rng.randf_range(CUT_Z.x, CUT_Z.y)
		var seed := rng.randi()
		_y = (a.y + b.y) * 0.5
		_top = b.y
		for front: bool in [true, false]:
			var pa := Vector3(a.x, a.y, cut) if front else a
			var pb := b if front else Vector3(b.x, b.y, cut)
			var pt := _part(d, FRONT if front else REAR, Vector3(xf.origin.x, a.y, b.z) if front else Vector3(xf.origin.x, a.y, (a.z + cut) * 0.5), rng)
			pt.size = pb.z - pa.z
			pt.z = cut
			d.planks.append(pt)
			st.set_bones(PackedInt32Array([pt.bone, 0, 0, 0]))
			base = Timber3D._timber_beam(st, base, Timber3D._span_box(pa, pb), Timber3D.TIMBER_EDGE, [seed, 0.0 if front else b.z - cut])
			base = _spikes(st, base, a, b, cut, -1.0 if front else 1.0, rng)
	for xf: Transform3D in pd["joists"]:
		var half := xf.basis.get_scale() * 0.5
		var n := maxi(1, int(round(half.x * 2.0 / JOIST_SEG)))
		var len := half.x * 2.0 / float(n)
		var seed := rng.randi()
		for i in n:
			var c := Vector3(xf.origin.x + half.x - len * (float(i) + 0.5), xf.origin.y, xf.origin.z)
			var pt := _part(d, JOIST, c, rng)
			pt.size = len
			pt.z = c.z
			pt.r.z = 1.0 if i % 2 == 0 else -1.0
			d.rest.append(pt)
			st.set_bones(PackedInt32Array([pt.bone, 0, 0, 0]))
			base = Timber3D._timber_beam(st, base, Transform3D(Basis.from_scale(Vector3(len, half.y * 2.0, half.z * 2.0)), c), Timber3D.TIMBER_EDGE, [seed, len * float(i)])
	for e: Array in arms:
		var info: Dictionary = e[2]
		var x: float = info["x"]
		if int(info["r"]) != q.z or x < d.x0 or x > d.x1:
			continue
		var beam: Transform3D = e[0]
		var pt := _part(d, ARM, Vector3(x, beam.origin.y, Deck3D.BRACKET_FACE_Z), rng)
		pt.size = beam.origin.z + beam.basis.z.length() * 0.5 - pt.p.z
		d.rest.append(pt)
		st.set_bones(PackedInt32Array([pt.bone, 0, 0, 0]))
		for xf: Transform3D in [e[0], e[1], e[3]]:
			base = Timber3D._timber_beam(st, base, xf, Timber3D.TIMBER_EDGE)
	var mi := MeshInstance3D.new()
	mi.name = "Mesh%d" % q.x
	mi.mesh = st.commit()
	mi.material_override = Timber3D.timber_material(Timber3D.TIMBER_DECK)
	mi.custom_aabb = mi.mesh.get_aabb().grow(1.2)
	add_child(mi)
	mi.skin = d.sk.create_skin_from_rest_transforms()
	mi.skeleton = mi.get_path_to(d.sk)
	_decks.append(d)

func _part(d: Deck, kind: int, at: Vector3, rng: RandomNumberGenerator) -> Part:
	var pt := Part.new()
	pt.kind = kind
	pt.p = at
	pt.x = at.x
	pt.r = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
	pt.bone = d.sk.add_bone("b%d" % d.sk.get_bone_count())
	var rest := Transform3D(Basis.IDENTITY, at)
	d.sk.set_bone_rest(pt.bone, rest)
	d.sk.set_bone_pose(pt.bone, rest)
	return pt

## Drzazgi na złamanym końcu połówki: ostrosłupy schowane w drugiej połówce, dopóki deska leży. `dir` — w którą stronę wystają.
static func _spikes(st: SurfaceTool, base: int, a: Vector3, b: Vector3, cut: float, dir: float, rng: RandomNumberGenerator) -> int:
	var w := (b.x - a.x) / float(SPIKES)
	for i in SPIKES:
		var hx := w * rng.randf_range(0.28, 0.46)
		var hy := (b.y - a.y) * rng.randf_range(0.16, 0.36)
		var cx := a.x + w * (float(i) + 0.5)
		var cy := lerpf(a.y, b.y, rng.randf_range(0.38, 0.62))
		var tip := Vector3(cx + rng.randf_range(-0.3, 0.3) * w, cy, cut + dir * rng.randf_range(0.04, 0.15))
		var ring := [Vector3(cx - hx, cy - hy, cut), Vector3(cx + hx, cy - hy, cut), Vector3(cx + hx, cy + hy, cut), Vector3(cx - hx, cy + hy, cut)]
		var shade := rng.randf_range(0.86, 1.0)
		for k in 4:
			var p0: Vector3 = ring[k]
			var p1: Vector3 = ring[(k + 1) % 4]
			var n := (p1 - p0).cross(tip - p0).normalized()
			if n.dot((p0 + p1) * 0.5 - Vector3(cx, cy, cut)) < 0.0:
				n = -n
			var u := (p1 - p0).normalized()
			base = Timber3D._timber_quad(st, base, [p0, p1, tip, tip], [n, n, n, n],
				[Vector2(0.0, 0.0), Vector2(p0.distance_to(p1), 0.0), Vector2(0.01, 0.12), Vector2(0.0, 0.12)], u, Vector3(0.0, 0.0, dir), Color(shade, shade * 0.97, shade * 0.9))
	return base

## Klatka: `axis` — oś ciała w świecie od ogona do paszczy, `radii` — promień przy każdym punkcie; pusta, gdy ciało jest pod wodą.
func sync(axis: PackedVector3Array, radii: PackedFloat32Array, delta: float) -> void:
	var holes := _holes(axis, radii)
	for d in _decks:
		if holes.is_empty() and d.live.is_empty():
			continue
		_open(d, holes, delta)
		if not d.live.is_empty():
			_move(d, delta)

## Dziury w pokładzie: Vector3(x, z, promień) z przekrojów ciała na wysokości desek; bliskie sobie przekroje to jedna dziura.
func _holes(axis: PackedVector3Array, radii: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in axis.size() * 2 - 1:
		var k := i >> 1
		var p := axis[k]
		var r := radii[k]
		if i & 1:
			p = (p + axis[k + 1]) * 0.5
			r = (r + radii[k + 1]) * 0.5
		r *= FIT
		var dy := p.y - _y
		if absf(dy) >= r:
			continue
		var w := sqrt(r * r - dy * dy)
		var near := -1
		for j in out.size():
			if absf(out[j].x - p.x) < 0.45 and absf(out[j].y - p.z) < 0.35:
				near = j
				break
		if near < 0:
			out.append(Vector3(p.x, p.z, w))
		elif w > out[near].z:
			out[near] = Vector3(p.x, p.z, w)
	return out

## Dziury, które na siebie zachodzą (ciało wygięte i łeb schylony z powrotem do pokładu), to jeden otwór: deska wypchnięta z jednej nie może
## trafić w drugą. Każdy otwór: lista dziur.
func _gaps(d: Deck, holes: PackedVector3Array) -> Array:
	var out: Array = []
	var list := Array(holes)
	list.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x - a.z < b.x - b.z)
	var end := -INF
	for h: Vector3 in list:
		if h.x + h.z < d.x0 or h.x - h.z > d.x1:
			continue
		if h.x - h.z > end + 2.0 * GAP + d.step:
			out.append([])
		(out[-1] as Array).append(h)
		end = maxf(end, h.x + h.z)
	return out

func _open(d: Deck, holes: PackedVector3Array, delta: float) -> void:
	for pt in d.live:
		pt.on = false
	var fresh := 0
	for gap: Array in _gaps(d, holes):
		var x0 := INF
		var x1 := -INF
		for h: Vector3 in gap:
			x0 = minf(x0, h.x - h.z)
			x1 = maxf(x1, h.x + h.z)
		var all := Vector3(0.5 * (x0 + x1), (gap[0] as Vector3).y, 0.5 * (x1 - x0))
		var over := false                                            # ciało wychodzi przed kładkę: przed nim nie ma już miejsca na deski
		var f0 := INF                                                # otwór w przedniej części pokładu (za linią pęknięć jest szerszy)
		var f1 := -INF
		for h: Vector3 in gap:
			over = over or h.y + h.z > d.planks[0].p.z - GAP
			var s := sqrt(maxf(h.z * h.z - minf(h.y - CUT_Z.x, 0.0) * minf(h.y - CUT_Z.x, 0.0), 0.0))
			f0 = minf(f0, h.x - s)
			f1 = maxf(f1, h.x + s)
		var fore := Vector3(0.5 * (f0 + f1), all.y, 0.5 * (f1 - f0))
		for k in range(maxi(int((x0 - d.x0) / d.step), 0), mini(int((x1 - d.x0) / d.step), d.planks.size() / 2 - 1) + 1):
			var f := d.planks[k * 2]
			var e := d.planks[k * 2 + 1]
			var free := -INF
			var by := Vector3.ZERO
			var rear := false
			for h: Vector3 in gap:
				var dx := f.x - h.x
				if absf(dx) >= h.z:
					continue
				var s := sqrt(h.z * h.z - dx * dx)
				rear = rear or (h.y + s > e.p.z - e.size * 0.5 and h.y - s < e.z)
				if h.y + s > free:
					free = h.y + s
					by = h
			if rear:
				if _touch(d, e):
					fresh += 1
				_aim_side(d, e, all, delta)
			if free > f.z:
				if _touch(d, f):
					f.fold = false
				var folds := over and not f.fold                       # raz złożona zostaje na boku, aż ciało się schowa
				f.fold = f.fold or over
				if f.fold:
					_aim_side(d, f, fore, delta, folds)
				else:
					_aim_front(f, by, f.x - by.x, free, delta)
		for pt in d.rest:
			if pt.kind == JOIST:
				var j0 := INF
				var j1 := -INF
				for h: Vector3 in gap:
					var s2 := h.z * h.z - (pt.z - h.y) * (pt.z - h.y)
					if s2 > 0.0:
						j0 = minf(j0, h.x - sqrt(s2))
						j1 = maxf(j1, h.x + sqrt(s2))
				if j1 > j0 and pt.x + pt.size * 0.5 > j0 and pt.x - pt.size * 0.5 < j1:
					_touch(d, pt)
					_aim_joist(pt, 0.5 * (j0 + j1), 0.5 * (j1 - j0), delta)
			else:
				_aim_arm(d, pt, gap, delta)
		if fresh >= CRACK_MIN and d.hush <= 0.0:
			d.hush = CRACK_EVERY
			cracked.emit(Vector3(all.x, _y, all.y), all.z)
	d.hush = maxf(d.hush - delta, 0.0)

## Część zasłonięta ciałem: od tej klatki odchylona. Zwraca, czy właśnie puściła.
func _touch(d: Deck, pt: Part) -> bool:
	pt.on = true
	if pt.wait < 0.0:
		pt.wait = 0.0
	if d.live.has(pt):
		return false
	pt.fresh = true
	pt.wait = 0.0
	d.live.append(pt)
	return true

func _goal(pt: Part, q: Quaternion, to: Vector3, delta: float, rate := AFTER) -> void:
	var k := 1.0 if pt.fresh else 1.0 - exp(-delta * rate)
	pt.fresh = false
	pt.q = pt.q.slerp(q, k) if k < 1.0 else q
	pt.to = pt.to.lerp(to, k)

## Przednia połówka: przedni koniec zjeżdża z legara, złamany staje na sztorc przed ciałem i odchyla się od środka dziury.
func _aim_front(pt: Part, h: Vector3, dx: float, free: float, delta: float) -> void:
	var room := clampf((pt.p.z - free - GAP) / pt.size, 0.12, 1.0)
	var a := acos(room) + 0.10 * absf(pt.r.x) + 0.03
	var lean := -dx / maxf(h.z, 0.1) * 0.40 * sin(a) + pt.r.y * 0.10
	var q := Quaternion(Vector3.BACK, lean) * Quaternion(Vector3.UP, pt.r.z * 0.08) * Quaternion(Vector3.RIGHT, a)
	_goal(pt, q, pt.p + Vector3(0.0, -pt.size * 0.42 * sin(a), 0.02 * absf(pt.r.z)), delta)

## Tylna połówka, a gdy ciało wychodzi przed kładkę, także przednia: ciało zajmuje jej miejsce, więc deski z obu stron dziury składają się jak
## kartki i opierają o nie na leżących obok. `folds` — właśnie zaczyna się składać.
func _aim_side(d: Deck, pt: Part, h: Vector3, delta: float, folds := false) -> void:
	var dx := pt.x - h.x
	if pt.fresh or folds:
		pt.side = signf(dx) if absf(dx) > 0.06 else (1.0 if pt.r.x > 0.0 else -1.0)
	elif -pt.side * dx > SIDE_KEEP * 0.5:
		pt.side = -pt.side
	var side := pt.side
	var row := maxf(absf(dx) / d.step, 0.0)                       # 0 przy środku dziury: ta deska stoi najbliżej ciała
	var a := deg_to_rad(83.0 - 3.5 * row + 4.0 * pt.r.y)
	var w := d.step * 0.5
	var at := Vector3(h.x + side * (h.z + GAP + 0.05 + w * cos(a) + 0.062 * row), _top + w * sin(a) + 0.01, pt.p.z + 0.03 * pt.r.z)
	var q := Quaternion(Vector3.UP, 0.10 * pt.r.z) * Quaternion(Vector3.RIGHT, 0.07 * pt.r.x) * Quaternion(Vector3.BACK, -side * a)
	_goal(pt, q, at, delta, PUSH if folds or side * (at.x - pt.to.x) > 0.0 else AFTER)

## Odcinek legara: zewnętrzny koniec trzyma się kładki, wewnętrzny zwisa przy boku ciała.
func _aim_joist(pt: Part, mid: float, half: float, delta: float) -> void:
	var side := 1.0 if pt.x >= mid else -1.0
	var out := maxf(side * (pt.x - mid) + pt.size * 0.5, half + GAP + 0.04)
	var a := acos(clampf((out - half - GAP) / pt.size, 0.03, 1.0)) + 0.05 * absf(pt.r.x)
	var end := Vector3(mid + side * out, pt.p.y, pt.p.z + 0.06 * pt.r.z)
	_goal(pt, Quaternion(Vector3.BACK, side * a), end + Vector3(-side * cos(a), -sin(a), 0.0) * pt.size * 0.5, delta, PUSH)

## Konsola pod kładką: ciało odgina ją w bok na słupku przy ścianie jak furtkę.
func _aim_arm(d: Deck, pt: Part, gap: Array, delta: float) -> void:
	var lo := 0.0                                                  # kąt w lewo i w prawo, za którym nic już nie zawadza
	var hi := 0.0
	for h: Vector3 in gap:
		var to := Vector2(h.x - pt.p.x, h.y - pt.p.z)
		var dist := to.length()
		if dist - h.z > pt.size or dist < 0.01:
			continue
		var mid := atan2(to.x, to.y)
		var need := asin(clampf((h.z + 0.10) / dist, 0.0, 1.0))
		if absf(mid) < need:
			lo = minf(lo, mid - need)
			hi = maxf(hi, mid + need)
	if lo == 0.0 and hi == 0.0:
		return
	_touch(d, pt)
	_goal(pt, Quaternion(Vector3.UP, lo if -lo <= hi else hi), pt.p, delta, PUSH)

func _move(d: Deck, delta: float) -> void:
	var n := clampi(int(ceil(delta / STEP)), 1, 4)
	var dt := minf(delta, STEP * 4.0) / float(n)
	var hits := 0
	var at := Vector3.ZERO
	for i in range(d.live.size() - 1, -1, -1):
		var pt := d.live[i]
		if pt.on:
			pt.wait = SHUT_WAIT * (0.5 + 0.5 * pt.r.x)
		elif pt.wait > 0.0:
			pt.wait -= delta
		var held := pt.on or pt.wait > 0.0
		var w := OPEN_W if held else SHUT_W
		var damp := 2.0 * w * (OPEN_D if held else SHUT_D)
		for _k in n:
			pt.v += ((1.0 if held else 0.0) - pt.o) * w * w * dt - pt.v * damp * dt
			pt.o += pt.v * dt
			if pt.o < 0.0:
				if pt.v < -1.5:
					hits += 1
					at += pt.p
				pt.o = 0.0
				pt.v *= -BOUNCE
		if not held and pt.o < 0.004 and absf(pt.v) < 0.25:
			pt.o = 0.0
			pt.v = 0.0
			d.live.remove_at(i)
			d.sk.set_bone_pose(pt.bone, Transform3D(Basis.IDENTITY, pt.p))
			continue
		var o := minf(pt.o, 1.2)
		var pos := pt.p.lerp(pt.to, o)
		if pt.kind == REAR or pt.fold:
			pos.y += 0.10 * sin(PI * clampf(o, 0.0, 1.0))         # najpierw w górę, potem w bok: nie przez sąsiednie deski
		d.sk.set_bone_pose(pt.bone, Transform3D(Basis(Quaternion.IDENTITY.slerp(pt.q, o)), pos))
	if hits >= CRACK_MIN and d.hush <= 0.0:
		d.hush = CRACK_EVERY
		landed.emit(at / float(hits))
