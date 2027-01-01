extends SceneTree
## Znajduje na modelach broni miejsce na rząd nacięć za elity i bossów i zapisuje je do pliku gry (gun_notches.gd `BAKED`): dla broni fabrycznej
## i dla każdej części, przy której tamten rząd nie leży na modelu (kolba AKMS, rękojeść maczety). Rząd leży na gładkim boku jednej bryły
## (kolba, podpora policzka, rękojeść, zamek pistoletu), blisko tyłu broni i równolegle do górnej krawędzi; na wąskiej bryle rysy są krótsze,
## na krótkiej gęstsze, a nity i śruby rząd omija. W widoku rozłożonym (strip_view.gd) cały rząd ma leżeć na jednej części, więc zaczyna się za
## stopką kolby. Uruchamiaj po przebudowie modelu broni albo części i po dodaniu części zmieniającej tył broni; `--weapontest`
## pada, gdy rysy nie leżą na modelu.
##   godot --headless --path prototype -s tools/bake_gun_notches.gd [-- --only=m83,p64]

const CELL := 0.001                      ## m — oczko siatki, na której szuka miejsca
const REACH := 0.28                      ## m od tyłu broni: dalej rząd nie sięga
const MARGIN := 0.012                    ## m od tyłu broni do pierwszej rysy, co najmniej
const SIZES := [1.0, 0.85, 0.7, 0.6, 0.5, 0.42, 0.35, 0.3, 0.25]       ## długość rys, od pełnej
const SPACES := [1.0, 0.85, 0.7, 0.55, 0.45]         ## odstęp między nimi
const SKIP := 0.016                      ## m — najszersza przeszkoda, którą rząd omija (nit, śruba)
const LEVEL := 0.06                      ## … o ile najwyżej na metr zmienia się przy tym grubość: za nitem ma być ta sama powierzchnia, nie sąsiednia
const NOT_ON := ["blade", "head", "mag"]             ## bryły, których się nie nacina: ostrze, grot, magazynek
const STEEP := 2.0                       ## największe pochylenie boku w pionie (dz/dy), na którym rysę jeszcze widać z boku
const TURN := 0.5                        ## … i wzdłuż broni (dz/dx)
const DENT := 0.00025                    ## m — największe wklęsłe załamanie powierzchni na jednym oczku: rowek, brzeg nitu
const RIDGE := 0.0007                    ## … i wypukłe: przez łagodną krawędź nóż przechodzi
const SLACK := 0.3                       ## o tyle gorsze miejsca od najlepszego też sprawdza dokładnie
const HOVER := 0.0008                    ## m — o tyle najwyżej rysa odstaje od powierzchni
const ZOOM := 100.0                      ## siatki do promieni są tyle razy większe: w trójkąty o bokach kilku milimetrów silnik nie trafia

func _initialize() -> void:
	await process_frame
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.trim_prefix("--only=").split(",")
	var marks: GDScript = load("res://scripts/gun_notches.gd")
	var rows := {}
	if not only.is_empty() and FileAccess.file_exists(marks.BAKED):
		rows = JSON.parse_string(FileAccess.get_file_as_string(marks.BAKED))
	var first: Array = []                                           # [podpis, siatki] broni fabrycznych i — po nich — zestawów z częścią
	var later: Array = []
	for e: Array in variants():
		if not only.is_empty() and not only.has(String(e[0])):
			continue
		var sig := String(marks.sig(e[0], e[1]))
		rows.erase(sig)
		var gun := build(e[0], e[1])
		(first if (e[1] as Array).is_empty() else later).append([sig, solids(gun), e[0], e[1]])
		gun.free()
	_search(first, rows)
	_search(later.filter(func(j: Array) -> bool: return not lies(j[1], rows.get(j[2], []), "on")), rows)
	var lines := PackedStringArray()
	var missing := PackedStringArray()
	for sig: String in rows:
		lines.append("\t%s: %s" % [JSON.stringify(sig), JSON.stringify(rows[sig])])
		for side in 2:
			var row: Dictionary = rows[sig][side]
			if row.is_empty():
				missing.append("%s, bok %d" % [sig, side])
			else:
				print("%s, bok %d: %s (w widoku rozłożonym „%s”), długość %.2f, odstęp %.2f, %.0f mm od tyłu" % [
					sig, side, row["on"], row["part"], row["size"], row["space"], row["from"] * 1000.0])
	var file := FileAccess.open(marks.BAKED, FileAccess.WRITE) if missing.is_empty() and not rows.is_empty() else null
	if file == null or not file.store_string("{\n" + ",\n".join(lines) + "\n}\n"):
		printerr("%s bez zmian; nie ma miejsca na nacięcia: %s" % [marks.BAKED, missing])
		quit(1)
		return
	print("OK %s: %d rzędów" % [marks.BAKED, rows.size()])
	quit()

## Szuka miejsca na obu bokach każdego modelu z `jobs`, każdy model w swoim wątku. Prawy bok bierze rząd lewego, jeśli tam też leży.
func _search(jobs: Array, rows: Dictionary) -> void:
	var views: Array = []
	for j: Array in jobs:
		rows[j[0]] = [{}, {}]
		views.append(laid_out(j[2], j[3]))
	var job := func(i: int) -> void:
		var list: Array = jobs[i][1]
		var left := find_row(list, views[i], 0)
		var right := left.duplicate(true)
		rows[jobs[i][0]][0] = left
		rows[jobs[i][0]][1] = right if not left.is_empty() and _press(list, views[i], 1, right) else find_row(list, views[i], 1)
	if not jobs.is_empty():
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(job, jobs.size()))

## Broń fabryczna i broń z każdą częścią, która ma model: [[broń, części]].
static func variants() -> Array:
	var weapons: GDScript = load("res://scripts/weapons.gd")
	var parts: GDScript = load("res://scripts/parts.gd")
	var model: GDScript = load("res://scripts/gun_model.gd")
	var out: Array = []
	for w: int in weapons.COUNT:
		var key := String(weapons.def(w).key)
		if not ResourceLoader.exists("%sgun_%s.glb" % [model.DIR, key]):
			continue
		out.append([key, []])
		for part: Dictionary in parts.of(key):
			if model.has_model(String(part["id"])):
				out.append([key, [String(part["id"])]])
	return out

static func build(key: String, ids: Array) -> Node3D:
	return load("res://scripts/gun_model.gd").build(key, ids, load("res://scripts/char3d.gd").gun_info(key)["muzzle"])

## Siatki części widoku rozłożonego broni `key` z częściami `ids`, złożone jak w broni (`solids`); [] — broń nie ma tego widoku.
static func laid_out(key: String, ids: Array) -> Array:
	var strip: GDScript = load("res://scripts/strip_view.gd")
	if not strip.has(key):
		return []
	var view: Node3D = strip.new()
	view.setup(key, ids, Vector3.ZERO)
	var out := solids(view._asm)
	view.free()
	return out

## Widoczne siatki modelu: trójkąty w układzie broni (× ZOOM), obrys i nazwa węzła.
static func solids(root: Node3D) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var xf := mi.transform
		var up := mi.get_parent()
		var shown := mi.visible
		while up != root:
			xf = (up as Node3D).transform * xf
			shown = shown and (up as Node3D).visible
			up = up.get_parent()
		if shown:
			var tri := TriangleMesh.new()
			tri.create_from_faces((Transform3D.IDENTITY.scaled(Vector3.ONE * ZOOM) * xf) * mi.mesh.get_faces())
			out.append({"tri": tri, "box": xf * mi.get_aabb(), "name": String(mi.name)})
	return out

## Pierwsza powierzchnia z boku `side` (0 — od +z, 1 — od −z) w punkcie (x, y): jak daleko wystaje od płaszczyzny broni i numer siatki;
## numer −1 — pusto.
static func side_hit(list: Array, x: float, y: float, side: int) -> Vector2:
	var best := Vector2(0.0, -1.0)
	for i in list.size():
		var box: AABB = list[i]["box"]
		if x < box.position.x or x > box.end.x or y < box.position.y or y > box.end.y:
			continue
		var r: Dictionary = (list[i]["tri"] as TriangleMesh).intersect_segment(Vector3(x, y, 0.5 - side) * ZOOM, Vector3(x, y, 0.0) * ZOOM)
		if r.is_empty():
			continue
		var out := absf((r["position"] as Vector3).z) / ZOOM
		if best.y < 0.0 or out > best.x:
			best = Vector2(out, i)
	return best

static func bounds(list: Array) -> AABB:
	var box: AABB = list[0]["box"]
	for s: Dictionary in list:
		box = box.merge(s["box"])
	return box

## Bok `side` tyłu broni na siatce CELL (kolumnami od dołu, `ny` oczek w kolumnie): [jak daleko wystaje, oczka nienadające się na rysę, oczka
## w górę do krawędzi bryły].
static func relief(list: Array, side: int, from: Vector3, nx: int, ny: int) -> Array:
	var deep := PackedFloat32Array()
	var solid := PackedInt32Array()
	deep.resize(nx * ny)
	solid.resize(nx * ny)
	for ix in nx:
		for iy in ny:
			var h := side_hit(list, from.x + (ix + 0.5) * CELL, from.y + (iy + 0.5) * CELL, side)
			deep[ix * ny + iy] = h.x
			solid[ix * ny + iy] = int(h.y)
	var rough := PackedByteArray()
	rough.resize(nx * ny)
	var edge := PackedInt32Array()
	edge.resize(nx * ny)
	for ix in nx:
		for iy in range(ny - 2, -1, -1):
			var at := ix * ny + iy
			if solid[at] >= 0 and solid[at + 1] == solid[at]:
				edge[at] = edge[at + 1] + 1
		for iy in ny:
			var at := ix * ny + iy
			var on := solid[at]
			rough[at] = 1
			if ix == 0 or iy == 0 or ix + 1 >= nx or iy + 1 >= ny or on < 0 or NOT_ON.has(String(list[on]["name"]).get_slice("__", 1)):
				continue
			if solid[at + 1] != on or solid[at - 1] != on or solid[at + ny] != on or solid[at - ny] != on:
				continue
			var across := deep[at + 1] - 2.0 * deep[at] + deep[at - 1]
			var along := deep[at + ny] - 2.0 * deep[at] + deep[at - ny]
			rough[at] = int(absf(deep[at + 1] - deep[at - 1]) > 2.0 * STEEP * CELL or absf(deep[at + ny] - deep[at - ny]) > 2.0 * TURN * CELL
				or maxf(across, along) > DENT or minf(across, along) < -RIDGE)
	return [deep, rough, edge]

## Najlepsze miejsce na rząd nacięć na boku `side` modelu z siatek `list` ({} — nie ma); `view` — siatki tej broni w widoku rozłożonym.
static func find_row(list: Array, view: Array, side: int) -> Dictionary:
	var from := bounds(list).position
	var ny := int(bounds(list).size.y / CELL) + 1
	var maps := relief(list, side, from, int(REACH / CELL), ny)
	var floor_cost := -1.0
	while true:
		var found := _places(maps, ny, floor_cost)
		if found.is_empty():
			return {}
		for c: Array in found:
			var tops := PackedVector2Array()
			for at: int in c[3]:
				tops.append(Vector2(from.x + (at / ny + 0.5) * CELL, from.y + (at % ny + 0.5) * CELL))
			var out := {"on": "", "size": c[1], "space": c[2], "from": snappedf(tops[0].x - from.x, 0.001), "part": "", "at": _spread(c[1], tops), "z": []}
			if _press(list, view, side, out):
				return out
		floor_cost = found[-1][0]
	return {}

## Miejsca na rząd o karze większej niż `above`, od najlepszego do o SLACK gorszego: [kara, długość, odstęp, oczka górnych końców rys]. Im mniejsza
## kara, tym lepsze miejsce: długie rysy, blisko tyłu, tuż pod górną krawędzią i równolegle do niej, na boku zwróconym do widza.
static func _places(maps: Array, ny: int, above: float) -> Array:
	var marks: GDScript = load("res://scripts/gun_notches.gd")
	var many := int(marks.MAX)
	var deep: PackedFloat32Array = maps[0]
	var rough: PackedByteArray = maps[1]
	var edge: PackedInt32Array = maps[2]
	var nx := deep.size() / ny
	var row := ny + 1                                                # `bad` — nienadające się oczka od rogu siatki do tego miejsca
	var bad := PackedInt32Array()
	bad.resize((nx + 1) * row)
	for ix in nx:
		for iy in ny:
			bad[(ix + 1) * row + iy + 1] = rough[ix * ny + iy] + bad[ix * row + iy + 1] + bad[(ix + 1) * row + iy] - bad[ix * row + iy]
	var found: Array = []
	var best := INF
	for size: float in SIZES:
		if 4.0 * (1.0 - size) > best + SLACK:
			break
		var tall := int(ceilf(marks.H * marks.DEEP * size / CELL))
		var half := int(ceilf(marks.wide(size) * 0.5 / CELL))
		var fits := PackedByteArray()
		fits.resize(nx * ny)
		for ix in range(half, nx - half):
			var x0 := (ix - half) * row
			var x1 := (ix + half + 1) * row
			for iy in range(tall, ny):
				fits[ix * ny + iy] = int(bad[x1 + iy + 1] - bad[x0 + iy + 1] - bad[x1 + iy - tall] + bad[x0 + iy - tall] == 0)
		for space: float in SPACES:
			var step: float = marks.GAP * space / CELL
			var least := 4.0 * (1.0 - size) + 3.0 * (1.0 - space)
			for lean in range(-8, 9):
				for ix in range(int(MARGIN / CELL), nx - half - int(step * (many - 1)), 2):
					if least + 6.0 * ix * CELL > best + SLACK:
						break
					for iy in range(ny - 1, tall, -1):
						if fits[ix * ny + iy] == 0:
							continue
						var spots := PackedInt32Array([ix * ny + iy])
						var skip := 0
						for i in range(1, many):
							var jx := ix + roundi(i * step) + skip
							var jy := iy + roundi((jx - ix) * lean * 0.05)
							var past := mini(nx - half, jx + int(SKIP / CELL))
							while jx < past and jy > tall and jy < ny and fits[jx * ny + jy] == 0:
								skip += 1
								jx += 1
								jy = iy + roundi((jx - ix) * lean * 0.05)
							if jx >= past or jy <= tall or jy >= ny:
								break
							var last := spots[-1]
							if absf(deep[jx * ny + jy] - deep[last]) > LEVEL * (jx - last / ny) * CELL + 0.0005:
								break
							spots.append(jx * ny + jy)
						if spots.size() < many:
							continue
						var near := 1000
						var far := 0
						var sum := 0
						var turn := 0.0
						for at in spots:
							near = mini(near, edge[at])
							far = maxi(far, edge[at])
							sum += edge[at]
							turn += absf(deep[at] - deep[at - tall])
						var cost := least + 6.0 * ix * CELL + 12.0 * sum * CELL / many + 30.0 * (far - near) * CELL + 20.0 * turn / many + 40.0 * skip * CELL
						if cost > above and cost < best + SLACK:
							best = minf(best, cost)
							found.append([cost, size, space, spots])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return found.filter(func(c: Array) -> bool: return c[0] <= best + SLACK)

## Położenie rys o długości `size` z górami w `tops`. Ręka nie tnie równo: każda trochę inaczej pochylona i trochę wyżej albo niżej.
static func _spread(size: float, tops: PackedVector2Array) -> Array:
	var marks: GDScript = load("res://scripts/gun_notches.gd")
	var out: Array = []
	for i in tops.size():
		var tall: float = marks.H * marks.DEEP * size * (0.94 + 0.06 * sin(i * 3.1))
		var skew: float = tall * 0.0275 * sin(i * 1.9 + 1.0)
		var top := tops[i].y - 0.0012 * size * (0.5 + 0.5 * sin(i * 2.3 + 0.4))
		out.append([tops[i].x + skew, top, tops[i].x - skew, top - tall].map(func(v: float) -> int: return roundi(v / marks.UNIT)))
	return out

## Przykłada rysy rzędu `row` do boku `side`: wpisuje bryłę broni, część widoku rozłożonego i głębokość powierzchni wzdłuż brzegów rys;
## false — nie leżą na jednej bryle albo powierzchnia pod nimi wystaje.
static func _press(list: Array, view: Array, side: int, row: Dictionary) -> bool:
	var marks: GDScript = load("res://scripts/gun_notches.gd")
	var on := -1
	var rows: Array = []
	for i in int(marks.MAX):
		var z: Array = []
		rows.append(z)
		for k in int(marks.STEPS) + 1:
			for u in [-1.0, 1.0]:
				var p: Vector2 = marks.spot(row, i, k / float(marks.STEPS), u)
				var hit := side_hit(list, p.x, p.y, side)
				if hit.y < 0.0 or on >= 0 and int(hit.y) != on:
					return false
				on = int(hit.y)
				z.append(roundi(hit.x / marks.UNIT))
	row["z"] = rows
	row["on"] = list[on]["name"]
	row["part"] = ""
	if not view.is_empty():
		var p: Vector2 = marks.spot(row, 0, 0.5, 0.0)
		var hit := side_hit(view, p.x, p.y, side)
		row["part"] = view[int(hit.y)]["name"] if hit.y >= 0.0 else ""
		if not _sits(gaps(view, side, row, row["part"])):
			return false
	return _sits(gaps(list, side, row, row["on"]))

## Czy rzędy `rows` obu boków leżą na modelu z siatek `list`, na bryle z pola `by` („on” — broń, „part” — widok rozłożony): nic ich nie
## zasłania i nie odstają.
static func lies(list: Array, rows: Array, by: String) -> bool:
	return rows.size() == 2 and range(2).all(func(side: int) -> bool:
		return not (rows[side] as Dictionary).is_empty() and _sits(gaps(list, side, rows[side], rows[side][by])))

static func _sits(g: Vector2) -> bool:
	return g.x < load("res://scripts/gun_notches.gd").LIFT and g.y < HOVER

## O ile metrów najwyżej powierzchnia boku `side` bryły `on` wystaje ponad rysy rzędu `row` (x) i o ile najwyżej rysy od niej odstają (y),
## także między punktami z pliku; INF — pod rysą jest inna bryła albo nic.
static func gaps(list: Array, side: int, row: Dictionary, on: String) -> Vector2:
	var marks: GDScript = load("res://scripts/gun_notches.gd")
	var out := Vector2.ZERO
	for i in int(marks.MAX):
		for k in 2 * int(marks.STEPS) + 1:
			for u: float in [-0.9, 0.0, 0.9]:
				var p: Vector3 = marks.point(row, i, k / (2.0 * marks.STEPS), u)
				var hit := side_hit(list, p.x, p.y, side)
				if hit.y < 0.0 or String(list[int(hit.y)]["name"]) != on:
					return Vector2.INF
				out = Vector2(maxf(out.x, hit.x - p.z), maxf(out.y, p.z - hit.x))
	return out
