extends SceneTree
## Test konstrukcji widoku 3D (`Level3D.post_runs`) na wszystkich mapach z scripts/maps:
## (1) ciągłość: w kolumnie nie ma dwóch słupów przedzielonych jednym kaflem kładki albo znacznika (dziura pod pomostem, słup skrócony przez wroga),
## (2) podstawa: dolny koniec słupa stoi na bryle, kładce albo krawędzi mapy — nie wisi nad powietrzem, tłem ani znacznikiem,
## (3) styk: słup przy kładce dotyka tylnej krawędzi jej pokładu (wchodzi w nią najwyżej POST_BITE) i nie wychodzi przed nią, więc nie zasłania
##     postaci; pozostałe słupy stoją w głębi na POST_Z,
## (4) pnie: ciąg z gołym niebem nad sobą i bez kładki jest drzewem (martwe drzewo z modeli lasu zamiast słupa z okuciami); słup przy kładce — nigdy,
## (5) dachy z blachy: skrzynie stojące na dachu nie dzielą go na łaty (za skrzynią dach biegnie dalej), a szopa bez ścian ma podpory najwyżej
##     co ROOF_SPAN kafli, od końca do końca,
## (6) stopy ścian: ściana `C` nad otwartym parterem dostaje filar do gruntu,
## (7) wieże (`frame_role`): maszt to zawsze para sąsiednich kolumn od góry mapy, noga strażnicy nie jest jednocześnie pniem drzewa, a dach i podłoga wieży (`tower_slabs`) to same skrzynie `M` (dach z niebem nad sobą),
## (8) pomosty bez słupa, ściany i bryły obok (`deck_supports`): każda noga ma oparcie — grunt lub pomost niżej, albo strop nad pomostem,
## (9) żebra długich hal (`interior_ribs`): stoją w kolumnach samego tła `b` (z sąsiadami) między stropem a podłogą `C`,
## (10) skrzynie `M` poza wieżą (`crate_blocks`) to pełne prostokąty `M` i żadna nie leży w dachu ani podłodze wieży; stos betonowych bloków
##      (`_build_crates`) ma płaski wierzch równo z górą kafla (nic nad nią nie wystaje — czopy bloków wyglądały jak klocki), wypełnia
##      obrys kafli w poziomie i kończy się przed słupami rur (z = −0,92 m),
## (11) ściana tła za kładką i znacznikiem (`_wall_behind`) pod gołym niebem tylko nad szybem (tło `b` tuż pod kaflem albo właz z desek
##      równo z gruntem — `is_ground_hatch`, w 1.1 trzy) — nie przez okno `|`
##      budynku (mur wisiał w powietrzu pod rusztowaniem przy oknie, przegląd budynków 2026-11-17).
## godot --headless --path prototype -s tools/test_structures.gd      → ma wypisać PASS
var Level3D: GDScript
var _frames := 0
var _fail := 0

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("FAIL  " + msg)
		_fail += 1

func _process(_dt: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	Level3D = load("res://scripts/level3d.gd")
	var radius: float = Level3D.post_radius()
	print("promień słupa %.3f m, pół głębokości pokładu: deski %.3f m, krata %.3f m" % [radius, Level3D.deck_half("-"), Level3D.deck_half("=")])
	var dir := DirAccess.open("res://scripts/maps")
	var names: Array = []
	for f in dir.get_files():
		if f.ends_with(".gd"):
			names.append(f)
	names.sort()
	for f in names:
		var rows: Array = (load("res://scripts/maps/" + f) as GDScript).get_script_constant_map().get("MAP", [])
		_check_map(f.get_basename(), rows, radius)
	print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true

func _check_map(id: String, rows: Array, radius: float) -> void:
	var runs: Array = Level3D.post_runs(rows)
	var by_col := {}
	var touching := 0
	var trees := 0
	var thin := 0
	var roles := {"mast": [], "tower": []}
	for run in runs:
		var c: int = run["c"]
		var r0: int = run["r0"]
		var r1: int = run["r1"]
		var z: float = run["z"]
		var where := "%s kol. %d rzędy %d–%d" % [id, c, r0, r1 - 1]
		if not by_col.has(c):
			by_col[c] = []
		(by_col[c] as Array).append(run)
		var below: String = Level3D._ch(rows, c, r1)
		_check(Level3D.is_solid_ch(below) or Level3D.is_platform_ch(below), "%s: słup wisi nad „%s”" % [where, below])
		var deck: String = run["deck"]
		var sky: bool = Level3D._ch(rows, c, r0 - 1) == "."
		_check(bool(run["tree"]) == (deck == "" and sky), "%s: pień rozpoznany źle (tree = %s, kładka „%s”, niebo nad = %s)" % [where, str(run["tree"]), deck, str(sky)])
		if bool(run["tree"]):
			trees += 1
		var role: String = Level3D.frame_role(rows, run)
		if role != "":
			(roles[role] as Array).append(c)
			_check(not bool(run["tree"]), "%s: %s i pień jednocześnie" % [where, role])
		if deck == "":
			_check(is_equal_approx(z, Level3D.POST_Z), "%s: słup bez kładki poza POST_Z (z = %.2f)" % [where, z])
			continue
		touching += 1
		if is_equal_approx(float(run["k"]), Level3D.POST_THIN):
			thin += 1
		var front := z + radius * float(run["k"])
		var back_edge: float = -Level3D.deck_half(deck)
		_check(front >= back_edge - 0.005, "%s: szczelina %.2f m między słupem a pokładem „%s”" % [where, back_edge - front, deck])
		_check(front <= back_edge + Level3D.POST_BITE + 0.005, "%s: słup wchodzi %.2f m w pokład „%s” (zasłania drogę postaci)" % [where, front - back_edge, deck])
	for c in by_col:
		var list: Array = by_col[c]
		for i in range(1, list.size()):
			var gap_r: int = list[i - 1]["r1"]
			if int(list[i]["r0"]) == gap_r + 1 and not Level3D.is_solid_ch(Level3D._ch(rows, c, gap_r)):      # przez bryłę (podłoga wieży) słup idzie ukryty
				_check(false, "%s kol. %d: słup przerwany w rzędzie %d („%s”)" % [id, c, gap_r, Level3D._ch(rows, c, gap_r)])
	for mc in roles["mast"]:
		_check((roles["mast"] as Array).has(int(mc) - 1) or (roles["mast"] as Array).has(int(mc) + 1), "%s kol. %d: maszt bez drugiej kolumny" % [id, mc])
	print("ok    %s: %d słupów, %d przy kładkach (%d cieńszych), %d pni drzew, maszt %s, nogi wieży %s" % [id, runs.size(), touching, thin, trees, str(roles["mast"]), str(roles["tower"])])
	var slabs: Array = load("res://scripts/timber3d.gd").tower_slabs(rows)
	for s in slabs:
		for k in range(int(s["c0"]), int(s["c1"]) + 1):
			_check(Level3D._ch(rows, k, int(s["r"])) == "M", "%s kol. %d rząd %d: płyta wieży poza skrzynią M" % [id, k, int(s["r"])])
			if bool(s["roof"]):
				_check(Level3D._ch(rows, k, int(s["r"]) - 1) == ".", "%s kol. %d: dach wieży bez nieba nad sobą" % [id, k])
	_check(roles["tower"].is_empty() == slabs.is_empty(), "%s: nogi wieży bez dachu i podłogi (albo odwrotnie)" % id)
	_check_roofs(id, rows)
	_check_decks(id, rows)
	_check_crates(id, rows)
	_check_ribs(id, rows)
	_check_wall_behind(id, rows)

func _check_roofs(id: String, rows: Array) -> void:
	var roofs: Array = load("res://scripts/timber3d.gd").roof_runs(rows)
	var sheds := 0
	for run in roofs:
		var r: int = run["r"]
		var c0: int = run["c0"]
		var c1: int = run["c1"]
		var where := "%s dach rząd %d kol. %d–%d" % [id, r, c0, c1]
		for side in [c0 - 1, c1 + 1]:                           # dach nie urywa się na skrzyni: za nią nie ma dalszego dachu w tym rzędzie
			if Level3D._ch(rows, side, r) == "C" and Level3D._ch(rows, side, r - 1) == "M":
				_check(false, "%s: dach przerwany pod skrzynią w kol. %d" % [where, side])
		if bool(run["steel"]):
			continue
		sheds += 1
		var posts: Array = run["posts"]
		_check(not posts.is_empty(), "%s: szopa bez podpór" % where)
		if posts.is_empty():
			continue
		_check(int(posts[0]) - c0 < load("res://scripts/timber3d.gd").ROOF_SPAN and c1 - int(posts[-1]) < load("res://scripts/timber3d.gd").ROOF_SPAN, "%s: koniec szopy dalej niż %d kafli od podpory" % [where, load("res://scripts/timber3d.gd").ROOF_SPAN])
		for i in range(1, posts.size()):
			_check(int(posts[i]) - int(posts[i - 1]) <= load("res://scripts/timber3d.gd").ROOF_SPAN, "%s: %d kafli między podporami %d i %d" % [where, int(posts[i]) - int(posts[i - 1]), posts[i - 1], posts[i]])
	var feet: Array = load("res://scripts/timber3d.gd").wall_feet(rows)
	for f in feet:
		_check(Level3D.is_solid_ch(Level3D._ch(rows, int(f["c"]), int(f["g"]))), "%s kol. %d: filar ściany nie stoi na gruncie" % [id, int(f["c"])])
	print("ok    %s: %d dachów z blachy (%d szop), %d filarów pod ścianami" % [id, roofs.size(), sheds, feet.size()])

func _check_decks(id: String, rows: Array) -> void:
	var list: Array = load("res://scripts/deck3d.gd").deck_supports(rows)
	var stilts := 0
	var hangs := 0
	for d in list:
		for leg in d["legs"]:
			var kind: String = leg["kind"]
			_check(kind != "", "%s pomost rząd %d kol. %d–%d: noga w kol. %d bez oparcia" % [id, int(d["r"]), int(d["c0"]), int(d["c1"]), int(leg["c"])])
			if kind == "stilt":
				stilts += 1
				var to: String = Level3D._ch(rows, int(leg["c"]), int(leg["to"]))
				_check(Level3D.is_solid_ch(to) or Level3D.is_platform_ch(to), "%s kol. %d: noga pomostu nie stoi na gruncie ani pomoście" % [id, int(leg["c"])])
			elif kind == "hang":
				hangs += 1
	print("ok    %s: %d pomostów bez podpór dostało %d nóg i %d wieszaków" % [id, list.size(), stilts, hangs])

func _check_crates(id: String, rows: Array) -> void:
	var tower := {}
	for s in load("res://scripts/timber3d.gd").tower_slabs(rows):
		for k in range(int(s["c0"]), int(s["c1"]) + 1):
			tower[Vector2i(k, int(s["r"]))] = true
	var blocks: Array = Level3D.crate_blocks(rows)
	for g in blocks:
		for k in range(int(g["c0"]), int(g["c1"]) + 1):
			for q in range(int(g["r0"]), int(g["r1"]) + 1):
				_check(Level3D._ch(rows, k, q) == "M", "%s kol. %d rząd %d: skrzynia poza kaflem M" % [id, k, q])
				_check(not tower.has(Vector2i(k, q)), "%s kol. %d rząd %d: skrzynia w dachu / podłodze wieży" % [id, k, q])
	print("ok    %s: %d bloków skrzyń" % [id, blocks.size()])
	var lay: Dictionary = Level3D.crate_layout(rows)
	_check(not lay.is_empty(), "%s: brak modeli bloków (mblock_*)" % id)
	var stacks := {}                                         # numer skrzyni → obwiednia jej bloków w świecie
	var flat := {}                                           # numer skrzyni → najmniejsza część wierzchu bloku na wysokości kafla
	var T: float = Level3D.T
	for part: String in ["stone", "trafo"]:
		for e: Array in lay.get(part, []):
			var box: AABB = (e[0] as Mesh).get_aabb()
			for xf: Transform3D in e[1]:
				var bb := xf * box
				var cell := Vector2i(int(floor(bb.get_center().x / T)), int(floor(-bb.get_center().y / T)))
				for k in blocks.size():
					var g: Dictionary = blocks[k]
					if cell.x < int(g["c0"]) or cell.x > int(g["c1"]) or cell.y < int(g["r0"]) or cell.y > int(g["r1"]):
						continue
					stacks[k] = (stacks[k] as AABB).merge(bb) if stacks.has(k) else bb
					if part == "stone" and bb.end.y > -float(g["r0"]) * T - 0.1:
						flat[k] = minf(float(flat.get(k, 1.0)), _flat_top(e[0], xf, -float(g["r0"]) * T))
	_check(stacks.size() == blocks.size(), "%s: bloki stoją w %d skrzyniach z %d" % [id, stacks.size(), blocks.size()])
	for k: int in stacks:
		var g: Dictionary = blocks[k]
		var bb: AABB = stacks[k]
		var where := "%s skrzynia kol. %d rząd %d" % [id, int(g["c0"]), int(g["r0"])]
		_check(absf(bb.end.y + float(g["r0"]) * T) < 0.02, "%s: wierzch %.3f m od góry kafla" % [where, bb.end.y + float(g["r0"]) * T])
		_check(absf(bb.position.y + float(int(g["r1"]) + 1) * T) < 0.02, "%s: spód %.3f m od dołu kafla" % [where, bb.position.y + float(int(g["r1"]) + 1) * T])
		_check(absf(bb.position.x - float(g["c0"]) * T) < 0.05 and absf(bb.end.x - float(int(g["c1"]) + 1) * T) < 0.05, "%s: bloki poza obrysem kafli (%.3f…%.3f m)" % [where, bb.position.x, bb.end.x])
		if int(g["c0"]) == int(g["c1"]):
			_check(bb.position.z > -0.92, "%s: tył stosu na z = %.2f m, wchodzi w słupy rur" % [where, bb.position.z])
		if flat.has(k):
			_check(float(flat[k]) > 0.6, "%s: tylko %.0f%% wierzchu bloku na wysokości kafla (reszta niżej, jak przy czopach)" % [where, 100.0 * float(flat[k])])

## Część powierzchni zwróconej w górę, która leży na wysokości `y` (reszta to gniazda uchwytów i odpryski).
func _flat_top(mesh: Mesh, xf: Transform3D, y: float) -> float:
	var level := 0.0
	var all := 0.0
	var f := mesh.get_faces()
	for i in range(0, f.size(), 3):
		var a := xf * f[i]
		var b := xf * f[i + 1]
		var c := xf * f[i + 2]
		var n := (c - a).cross(b - a)
		if n.y > 0.8 * n.length() and maxf(a.y, maxf(b.y, c.y)) > y - 0.5:
			all += n.length()
			if minf(a.y, minf(b.y, c.y)) > y - 0.01:
				level += n.length()
	return level / all if all > 0.0 else 0.0

func _check_ribs(id: String, rows: Array) -> void:
	var ribs: Array = Level3D.interior_ribs(rows)
	for rb in ribs:
		var c: int = rb["c"]
		_check(Level3D._ch(rows, c, int(rb["top"]) - 1) == "C" and Level3D._ch(rows, c, int(rb["bot"])) == "C", "%s kol. %d: żebro bez stropu albo podłogi" % [id, c])
		for q in range(int(rb["top"]), int(rb["bot"])):
			for cc in [c - 1, c, c + 1]:
				_check(Level3D._ch(rows, cc, q) == "b", "%s kol. %d rząd %d: żebro przy znaczniku „%s”" % [id, cc, q, Level3D._ch(rows, cc, q)])
	print("ok    %s: %d żeber hal" % [id, ribs.size()])

func _check_wall_behind(id: String, rows: Array) -> void:
	var hatches := 0
	for r in rows.size():
		for c in (rows[r] as String).length():
			if Level3D.is_ground_hatch(rows, c, r) and not Level3D.is_ground_hatch(rows, c - 1, r):
				hatches += 1
				_check(Level3D._wall_behind(rows, c, r), "%s kol. %d rząd %d: właz bez ściany szybu za deskami" % [id, c, r])
			if not Level3D._wall_behind(rows, c, r) or Level3D._ch(rows, c, r + 1) == "b" or Level3D.is_ground_hatch(rows, c, r):
				continue                                    # właz równo z gruntem: ściana szybu kończy się na wierzchu gruntu
			var sky := true
			for k in range(r - 1, -1, -1):
				var n: String = Level3D._ch(rows, c, k)
				if n == "b" or Level3D.is_solid_ch(n):
					sky = false
					break
			_check(not sky, "%s kol. %d rząd %d: ściana tła pod gołym niebem za „%s”" % [id, c, r, Level3D._ch(rows, c, r)])
	if id == "z1_m1":
		_check(hatches == 3, "z1_m1: %d włazów równo z gruntem (oczekiwane 3: kol. 40, 111, 193)" % hatches)
