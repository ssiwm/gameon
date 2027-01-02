extends SceneTree
## Test pierwszego planu przed płaszczyzną gry (`scripts/front3d.gd`, `FOREGROUND_PLAN.md`) na wszystkich mapach z scripts/maps:
## (1) dane `FRONT` / `FRONT_SKIP`: znany zestaw, kolumny i wiersze w mapie, c0 < c1, r0 < r1,
## (2) rozmieszczenie: z w Z_RANGE, element w zakresie wpisu z zapasem, duże elementy co najmniej BIG_SPACING.x od siebie także
##     między wpisami, których pasy mieszczą się razem w kadrze (najwyżej jeden duży element w kadrze NORMAL; piętra z przekrojem
##     rozdzielone płytą liczą się osobno — `Front3D.apart`), mały element
##     co najmniej SMALL_MIN od dużego, `FRONT_SKIP` pusty, na LOW bez małych, ten sam układ przy każdym wywołaniu,
## (3) bryły: tylko warstwa `LAYER_FRONT`, las `LAYER_TREE` z zamgleniem `haze` (rozłączne z warstwami świata, lasu, dna lasu i wnęk), bez cienia, bez kolizji,
##     części rur z `pipe_parts.glb` (odcinek, zawór, trójnik, cienka rura) i tekstury zestawu, każda powierzchnia z materiałem
##     pierwszego planu (półprzezroczysty, z wygaszaniem), pas przycięcia w parametrze instancji; OFF chowa całość,
## (4) przekrój budynku (F2b): kafle strefy tylko w stropie i podłodze z fundamentem (nigdy ściany w pasie gry ani strefy wydobycia),
##     element na płycie (nie w cieczy), kołnierz przed przodem przekroju, ≥ 1 m od belki pod stropem; plama okluzji i płytka;
##     nad torowiskiem drezyny element stoi na podsypce (płyta na wysokości dna koryta), pod dachem z blachy wisi pod płatwią,
##     wyciek oleju w hali 1.2 (`Wetland3D.oil_spills`): plama w zasięgu płyty, przewrócona beczka na płycie przed niecką i niżej niż linia
##     podłogi w rzucie, stojące za płaszczyzną gry poza niecką, element nie stoi w plamie,
## (5) las (zestaw „forest”, F3): pnie sosny (martwe pnie i brzozy usunięte w 1.7.545), krzewy, paprocie i trawa; pas otwarty w pionie (przycięcie tylko
##     w poziomie, z zapasem OPEN_PAD), pień od podłoża (nasada pod nim, `ywin` na podłożu) nad górny brzeg kadru NORMAL, kępa na podłożu
##     bliżej kamery (CLUMP_Z) z wierzchem w rzucie pod linią podłogi, kontra księżyca tylko na materiałach lasu (rury i ściany przekroju
##     bez niej), karty z alfą i dwustronne, `set_moon` zmienia tylko las; podłoże przed płaszczyzną gry: płyta w warstwie świata z materiałem
##     bryły gruntu, nie wyżej niż grunt kolumny przy bryle, w rzucie zawsze pod linią podłogi (trzy kamery, gracz wyżej i niżej), płasko
##     pod elementami, runo w rzucie najwyżej przy stopach, na mapach nie wyżej niż wierzch gruntu żadnej kolumny pasa i bez wejścia
##     w przekrój obok,
## (6) wygaszanie: `Front3D.fade` (ta sama funkcja co w shaderze) daje MIN_A na sylwetce, pełne krycie od FADE_M, rośnie z odległością,
##     waga 0 nie wygasza wcale,
## (7) indeks pni (COLLAPSE_LOAD_PLAN.md E3, `_check_feet_index`): `_in_foot` i płaskość pod pniami w `_bump` jak pętla po wszystkich pniach,
##     składniki płaskości podane z zewnątrz (kępki) dają tę samą nierówność, indeks idzie za nową tablicą `_feet`,
## (8) błędy z przeglądu otoczenia 2026-12-21 (`_check_surroundings`): korona drzewa lasu nie wchodzi w budynek 3D (i żadne drzewo nie
##     ginie), opona leży na boku, karty lasu pierwszego planu słuchają wiatru, kałuże mają kręgi kropel, rekwizyty dostają mokrą
##     nakładkę i ją oddają (cudza zostaje, modele z kartami liści bez niej), kurz jest cieniowany.
## godot --headless --path prototype -s tools/test_front.gd       → ma wypisać PASS
const Level3D := preload("res://scripts/level3d.gd")
const Atmos3D := preload("res://scripts/atmos3d.gd")
const Decal3D := preload("res://scripts/decal3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Liquid3D := preload("res://scripts/liquid3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")
const Niches3D := preload("res://scripts/niches3d.gd")
const Front3D := preload("res://scripts/front3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const DigGround := preload("res://scripts/dig_ground.gd")
const LAYER_WORLD := 1                    ## view3d.gd LAYER_WORLD
const LAYER_ACTORS := 2                   ## view3d.gd LAYER_ACTORS
const FRAME_H_NORMAL := Front3D.FRAME_H_NORMAL
var _frames := 0
## nazwy rekwizytów podłoża płyty (`Front3D.GROUND_PROPS`: FrontGround_<model>_<x>)
var GROUND_PROP_RE := RegEx.create_from_string("^FrontGround_(rock|rock_b|rock_c|fence|logs|tyre|bones|trunk_big|ph_branches_a|ph_branches_b|ph_fern_a|ph_fern_c)_-?[0-9]+$")
var _fail := 0

class MaskLevel extends Node2D:
	var front := [{}]

## Zamiast widoku 3D dla `Vfx`: zapisuje opisy wybuchów cząsteczek.
class BurstLog extends Node:
	var got: Array = []
	func spawn_burst(_pos: Vector2, cfg: Dictionary) -> void:
		got.append(cfg)

func _check(ok: bool, msg: String) -> void:
	if not ok:
		print("FAIL  " + msg)
		_fail += 1

## Pierwsza deklaracja `render_mode ...;` w kodzie shadera (pusty tekst, gdy jej brak).
func _render_mode(code: String) -> String:
	var i := code.find("render_mode")
	return "" if i < 0 else code.substr(i, code.find(";", i) - i)

func _process(_dt: float) -> bool:
	_frames += 1
	if _frames < 2:
		return false
	var dir := DirAccess.open("res://scripts/maps")
	var names: Array = []
	for f in dir.get_files():
		if f.ends_with(".gd"):
			names.append(f)
	names.sort()
	var total := 0
	for f in names:
		var consts := (load("res://scripts/maps/" + f) as GDScript).get_script_constant_map()
		var front: Array = consts.get("FRONT", [])
		if front.is_empty():
			continue
		total += front.size()
		_check_map(f.get_basename(), consts.get("MAP", []), front, consts.get("FRONT_SKIP", []))
		_check_shell(f.get_basename(), consts.get("MAP", []), front, consts.get("FRONT_SKIP", []), consts.get("DIG_ZONES", []))
		_check_sky_edges(f.get_basename(), consts.get("MAP", []))
		_check_reeds(f.get_basename(), consts.get("MAP", []))
		_check_dig_entrances(f.get_basename(), consts.get("MAP", []), front, consts.get("FRONT_SKIP", []), consts.get("DIG_ZONES", []))
	_check(total > 0, "żadna mapa nie ma pierwszego planu (pilot na z1_m2)")
	_check_skip()
	_check_layers()
	_check_trench()
	_check_roof()
	_check_mine()
	_check_strata()
	_check_back_rock()
	_check_terrain_cut()
	_check_erode()
	_check_graffiti_pl()
	_check_mirrored_decals()
	_check_grime()
	_check_stream()
	_check_front_stream()
	_check_bog()
	_check_feet_index()
	_check_pool_sides()
	_check_hills()
	_check_oil()
	_check_forest()
	_check_fade()
	_check_wall_tracking()
	_check_surroundings()
	print("PASS" if _fail == 0 else "FAIL (%d)" % _fail)
	quit(0 if _fail == 0 else 1)
	return true


## Błędy z przeglądu otoczenia 2026-12-21 (nagłówek, punkt 8).
func _check_surroundings() -> void:
	# korony drzew a budynki: obrys budynku z mapy, promień korony z modelu; bez odsuwania drzewa wchodziłyby do środka
	var hits := 0
	for id: String in ["z1_m2", "z1_m3"]:
		var c: Dictionary = (load("res://scripts/maps/%s.gd" % id) as Script).get_script_constant_map()
		var rows: Array = Level3D.sky_edges(c["MAP"])
		Liquid3D.set_streams(c.get("STREAMS", []))
		Wetland3D.set_bogs([])
		var count := {}
		for with_bld: bool in [false, true]:
			Shell3D.set_shells(c["FRONT"], rows)
			var blds: Array = Shell3D.buildings
			if not with_bld:
				Shell3D.buildings = []
			var root := Node3D.new()
			Forest3D.forest_probe = true
			Forest3D.build_forest(root, rows)
			Forest3D.forest_probe = false
			root.free()
			var bad: Array = []
			for i in Forest3D.forest_origins.size():
				var o := Forest3D.forest_origins[i]
				var rad := Forest3D.forest_crowns[i]
				for b: Dictionary in blds:
					if rad <= 0.0 or o.y > -float(b["r0"]) * Level3D.T + 0.5:
						continue
					var nx := clampf(o.x, float(b["c0"]) * Level3D.T, float(int(b["c1"]) + 1) * Level3D.T)
					if Vector2(o.x - nx, o.z + Level3D.DEPTH_BACK + Building3D.EAVE).length() < rad:
						bad.append("(%.1f, %.1f) promień %.1f" % [o.x, o.z, rad])
			count[with_bld] = Forest3D.forest_origins.size()
			if with_bld:
				_check(bad.is_empty(), "%s: korony %d drzew w budynku: %s" % [id, bad.size(), ", ".join(bad.slice(0, 4))])
			else:
				hits += bad.size()
		_check(int(count[true]) == int(count[false]) and int(count[true]) > 100, "%s: odsuwanie od budynków zmieniło liczbę drzew (%d → %d)" % [id, count[false], count[true]])
		if id == "z1_m2":
			var fr := Node3D.new()
			get_root().add_child(fr)
			Front3D.build(fr, c["FRONT"], c.get("FRONT_SKIP", []), false, rows)
			var tyres := 0
			for n in fr.get_children():
				if n is MeshInstance3D and String(n.name).begins_with("FrontGround_tyre_"):
					tyres += 1
					var ab := (n as MeshInstance3D).transform * (n as MeshInstance3D).mesh.get_aabb()
					var gy := Front3D.ground_y(ab.get_center().x, ab.get_center().z)
					_check(ab.size.y < 0.5 * minf(ab.size.x, ab.size.z), "1.2: opona %s stoi na sztorc (%s)" % [n.name, ab.size])
					_check(ab.position.y < gy and ab.end.y > gy + 0.1, "1.2: opona %s pod ziemią albo w powietrzu" % n.name)
			_check(tyres > 0, "1.2: brak opon na podłożu (test nic nie sprawdził)")
			fr.free()
	_check(hits > 0, "bez odsuwania żadna korona nie wchodzi w budynek (test nic nie sprawdził)")
	Front3D.prepare_ground([], [], [])
	Shell3D.set_shells([], [])
	Liquid3D.set_streams([])
	# wiatr: każdy kołysany materiał pierwszego planu idzie za `Forest3D.set_wind`
	var was: Vector2 = Forest3D._wind
	Forest3D.set_wind(1.7, 0.4)
	var swayed := 0
	for key: String in Front3D._mats:
		var m: ShaderMaterial = Front3D._mats[key]
		var sw = m.get_shader_parameter("sway")
		if sw != null and float(sw) > 0.0:
			swayed += 1
			_check(is_equal_approx(float(m.get_shader_parameter("amp")), 1.7) and is_equal_approx(float(m.get_shader_parameter("lean")), 0.4), "karta „%s” nie słucha wiatru" % key)
	_check(swayed > 0, "brak kołysanych kart pierwszego planu (test nic nie sprawdził)")
	Forest3D.set_wind(was.x, was.y)
	# deszcz: kręgi w kałużach i mokra nakładka rekwizytów
	var code: String = Level3D.wet_pass().shader.code
	_check(code.count("rain_ripple(") == 2 and not code.contains("//RIPPLE") and not code.contains("FRONT_C") and not code.contains("TOL_C"), "mokry przebieg bez kręgów kropel albo ze znacznikiem")
	var props := Node3D.new()
	get_root().add_child(props)
	var mi := {}
	for nm: String in ["rock", "fence", "ph_fern_a", "barrel_n"]:
		mi[nm] = MeshInstance3D.new()
		(mi[nm] as MeshInstance3D).mesh = Level3D.model_mesh(nm)[0]
		props.add_child(mi[nm])
		Level3D.wet_prop(mi[nm], (mi[nm] as MeshInstance3D).mesh)
		_check((mi[nm] as MeshInstance3D).material_overlay == null, "%s: mokra nakładka w suchą pogodę" % nm)
	var soot := StandardMaterial3D.new()
	(mi["barrel_n"] as MeshInstance3D).material_overlay = soot
	Level3D.set_wet_props(self, true)
	for nm: String in ["rock", "fence"]:
		_check((mi[nm] as MeshInstance3D).material_overlay == Level3D.wet_prop_pass(), "%s: nie moknie na deszczu" % nm)
	_check((mi["ph_fern_a"] as MeshInstance3D).material_overlay == null, "paproć (karty z alfą) z mokrą nakładką")
	_check((mi["barrel_n"] as MeshInstance3D).material_overlay == soot, "mokra nakładka zdjęła osmalenie")
	Level3D.set_wet_props(self, false)
	_check((mi["rock"] as MeshInstance3D).material_overlay == null and (mi["barrel_n"] as MeshInstance3D).material_overlay == soot, "po deszczu nakładki nie wróciły do stanu sprzed")
	# kurz: cieniowany w obu odmianach (nie świeci w ciemności)
	var log := BurstLog.new()
	props.add_child(log)
	var Vfx: GDScript = load("res://scripts/vfx.gd")                # `load`, nie `preload`: skrypt używa autoloadów
	var view: Node = Vfx.view3d
	Vfx.view3d = log
	Vfx.dust(props, Vector2.ZERO)
	Vfx.dust(props, Vector2.ZERO, 1.0, true)
	Vfx.view3d = view
	_check(log.got.size() == 2 and log.got.all(func(c: Dictionary) -> bool: return bool(c["shaded"])), "kurz świeci w ciemności (niecieniowany)")
	props.free()


## Indeks pni (`Front3D._feet_index`): na 1.1 z korytem i bagnem, 60 losowych pni i 3000 punktów — `_in_foot` (k 0,6 / 1 / 1,25 jak
## kępki, runo i rekwizyty) jak pętla po wszystkich pniach; udział pni w `_bump` (iloraz z nierównością bez pni) jak minimum po wszystkich;
## `_bump` z `mk`, `bk`, `sd` policzonymi przez wołającego — ta sama liczba co bez nich.
func _check_feet_index() -> void:
	var c1: Dictionary = (load("res://scripts/maps/z1_m1.gd") as Script).get_script_constant_map()
	var rows: Array = Level3D.sky_edges(c1["MAP"])
	Liquid3D.set_streams(c1["STREAMS"])
	Shell3D.set_shells(c1["FRONT"], rows)
	Wetland3D.set_bogs(rows)
	Front3D.prepare_ground([], rows, [])
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var feet: Array = []
	for i in 60:
		feet.append(Vector2(rng.randf_range(0.0, 120.0), rng.randf_range(1.5, 14.0)))
	var fx: float = Front3D.FOOT.x
	var fz: float = Front3D.FOOT.y
	var zb: float = Front3D.GROUND_Z[0]
	var bad_foot: Array = []
	var bad_flat: Array = []
	var bad_k: Array = []
	for i in 3000:
		var x := rng.randf_range(-6.0, 126.0)
		var z := rng.randf_range(1.6, 14.0)
		var k: float = [0.6, 1.0, 1.25][i % 3]
		var inside := false
		var flat := 1.0
		for f: Vector2 in feet:
			var d := Vector2((x - f.x) / fx, (z - f.y) / fz).length()
			inside = inside or d < k
			flat = minf(flat, smoothstep(0.75, 1.0, d))
		Front3D._feet = feet
		if Front3D._in_foot(x, z, k) != inside:
			bad_foot.append("(%.2f, %.2f) k %.2f" % [x, z, k])
		var with_feet := Front3D._bump(x, z, zb, 0.0, 0.0, INF)
		var full := Front3D._bump(x, z, zb)
		var parts := Front3D._bump(x, z, zb, Front3D._mud_k(x, z), Front3D._bog_k(x, z), Liquid3D.front_stream_dist(x, z))
		if full != parts:
			bad_k.append("(%.2f, %.2f) %.6f / %.6f" % [x, z, full, parts])
		Front3D._feet = []
		var no_feet := Front3D._bump(x, z, zb, 0.0, 0.0, INF)
		if absf(no_feet) > 1e-6 and absf(with_feet / no_feet - flat) > 1e-9:
			bad_flat.append("(%.2f, %.2f) %.6f / %.6f" % [x, z, with_feet / no_feet, flat])
	_check(bad_foot.is_empty(), "indeks pni: _in_foot inaczej niż pętla po pniach w %d punktach: %s" % [bad_foot.size(), ", ".join(bad_foot.slice(0, 4))])
	_check(bad_flat.is_empty(), "indeks pni: płaskość pod pniami w _bump inaczej niż pętla w %d punktach: %s" % [bad_flat.size(), ", ".join(bad_flat.slice(0, 4))])
	_check(bad_k.is_empty(), "_bump ze składnikami podanymi z zewnątrz inaczej niż bez nich w %d punktach: %s" % [bad_k.size(), ", ".join(bad_k.slice(0, 4))])
	Front3D._feet = []
	Front3D.prepare_ground([], rows, [])
	Shell3D.set_shells([], rows)
	Liquid3D.set_streams([])
	Wetland3D.set_bogs([])


## Dwie postacie mijają kolejne słupy. Sprawdzamy maskę materiału po normalnej aktualizacji kamery, także przy starcie w OFF.
func _check_wall_tracking() -> void:
	var holder := MaskLevel.new()
	root.add_child(holder)
	var camera := Camera2D.new()
	holder.add_child(camera)
	camera.make_current()
	var players := Node2D.new()
	holder.add_child(players)
	players.add_child(Node2D.new())
	players.add_child(Node2D.new())
	var view = load("res://scripts/view3d.gd").new()
	holder.add_child(view)
	view._level = holder
	view._players = players
	view._cam_a = Camera3D.new()
	holder.add_child(view._cam_a)
	var wall := Front3D.wall_material("C")
	var settings := root.get_node("Settings")
	var old_mode: int = settings.front_idx
	for mode in [2, 0, 2, 1]:
		settings.front_idx = mode
		for i in players.get_child_count():
			var actor := players.get_child(i) as Node2D
			actor.position.x += 128.0 + 48.0 * i
		view._front_tick(Front3D.FADE_T)
		var count := int(wall.get_shader_parameter("npts"))
		_check(count >= 2, "tryb %d: maska ściany pomija graczy" % mode)
		if count >= 2:
			var pts: PackedVector4Array = wall.get_shader_parameter("pts")
			for i in players.get_child_count():
				var x: float = players.get_child(i).position.x * view.PX
				_check(is_equal_approx(pts[i].x, x), "tryb %d: maska ściany została za graczem %d" % [mode, i + 1])
	settings.front_idx = old_mode
	holder.free()

func _check_map(map_id: String, rows: Array, front: Array, skip: Array) -> void:
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	for e: Dictionary in front:
		var tag := "%s %s" % [map_id, e]
		_check(Front3D.SETS.has(String(e.get("set", ""))), tag + ": nieznany zestaw")
		_check(int(e["c0"]) >= 0 and int(e["c1"]) < cols and int(e["c0"]) < int(e["c1"]), tag + ": kolumny poza mapą albo c0 ≥ c1")
		_check(int(e["r0"]) >= 0 and int(e["r1"]) < nrows and int(e["r0"]) < int(e["r1"]), tag + ": wiersze poza mapą albo r0 ≥ r1")
	for s in skip:
		_check(s is Array and (s as Array).size() == 2 and int(s[0]) <= int(s[1]), "%s FRONT_SKIP %s: oczekiwane [c0, c1]" % [map_id, s])
	var bl := Front3D.blocked_x(front, rows)                 # przekrój (F2b): bez kałuż na płycie i belek pod stropem
	var items := Front3D.layout(front, skip, false, bl)
	_check_map_ground(map_id, rows, front, items)
	_check(not items.is_empty(), map_id + ": wpisy FRONT bez żadnego elementu")
	_check(str(items) == str(Front3D.layout(front, skip, false, bl)), map_id + ": układ różni się między wywołaniami (ziarno)")
	for it: Dictionary in items:
		var clip: Vector4 = it["clip"]
		var x: float = it["x"]
		var z: float = it["z"]
		_check(z >= Front3D.Z_RANGE.x and z <= Front3D.Z_RANGE.y, "%s %s x %.1f: z %.2f poza Z_RANGE" % [map_id, it["kind"], x, z])
		_check(x >= clip.x + Front3D.MARGIN - 0.01 and x <= clip.y - Front3D.MARGIN + 0.01, "%s %s x %.1f: poza zakresem wpisu" % [map_id, it["kind"], x])
		_check(bool(it["big"]) == (String(it["kind"]) in Front3D.BIG_KINDS), "%s %s: zła klasa dużego elementu" % [map_id, it["kind"]])
	for i in items.size():
		for j in range(i + 1, items.size()):
			var a: Dictionary = items[i]
			var b: Dictionary = items[j]
			var ca: Vector4 = a["clip"]
			var cb: Vector4 = b["clip"]
			if Front3D.apart(ca, bool(a["shell"]), cb, bool(b["shell"])):        # pasy dalej niż kadr albo piętra rozdzielone płytą przekroju
				continue
			if Front3D.over_ground(ca, bool((Front3D.SETS[a["set"]] as Dictionary).get("open", false)), cb, bool((Front3D.SETS[b["set"]] as Dictionary).get("open", false))):
				continue                                                          # las nad tunelem: pod ziemią gaśnie
			var dx := absf(float(a["x"]) - float(b["x"]))
			if bool(a["big"]) and bool(b["big"]):
				_check(dx >= Front3D.BIG_SPACING.x - 0.01, "%s: dwa duże elementy %.1f m od siebie (x %.1f i %.1f), dwa w jednym kadrze" % [map_id, dx, a["x"], b["x"]])
			elif bool(a["big"]) != bool(b["big"]):
				_check(dx >= Front3D.SMALL_MIN - 0.01, "%s: mały element %.1f m od dużego (x %.1f i %.1f)" % [map_id, dx, a["x"], b["x"]])
	for it: Dictionary in Front3D.layout(front, skip, true, bl):
		_check(bool(it["big"]), "%s: na LOW został mały element %s x %.1f" % [map_id, it["kind"], it["x"]])


## Przekrój budynku (F2b, `Shell3D.set_shells`): kafle strefy to lite kafle stropu (r0) i podłogi z fundamentem (od r1 w dół), nigdy
## ściany w pasie gry (wysunięte zasłaniałyby wrogów w rzucie) ani strefy wydobycia; element pierwszego planu stoi na płycie z betonu
## lub gruntu (nie w cieczy), z kołnierzem przed przodem przekroju, co najmniej 1 m od belek pod stropem (belka w warstwie świata)
## i nie przed stanowiskiem w pasie wpisu (`Front3D.STATION_CH` ± `STATION_PAD`; wygaszanie obejmuje tylko postacie).
func _check_shell(map_id: String, rows: Array, front: Array, skip: Array, digs: Array) -> void:
	Shell3D.set_shells(front, rows, digs)
	var shelled := front.filter(func(e: Dictionary) -> bool: return bool(e.get("shell", false)))
	_check(shelled.is_empty() or not Shell3D.shell_cells.is_empty(), map_id + ": wpis z przekrojem bez kafli przekroju")
	# skała przekroju (UNDERGROUND_PLAN.md D2, od 1.7.621): płyty i kafle gruntu `#` w materiale skały, beton fundamentu budynku nie
	for k: Vector2i in Shell3D.shell_cells:
		if String(rows[k.y]).substr(k.x, 1) == "#":
			_check(Shell3D.shell_rock(k.x, k.y) == (String(Shell3D.shell_cells[k]) == ""), "%s %s: materiał płyty przekroju (skała tunelu / beton budynku)" % [map_id, k])
	_check(String(Front3D.WALL_TEX["#"][0]) == "dig_rock", "ściany przekroju `#` nie w skale `dig_rock`")
	if map_id == "z1_m1":
		# podziemia 1.1 z przekrojem (U1): sztolnia, komora pod niecką, sala pod wieżą, dolna galeria; nic w strefie zawału rampy (D3)
		for k: Vector2i in [Vector2i(60, 34), Vector2i(60, 30), Vector2i(105, 26), Vector2i(160, 29), Vector2i(225, 34), Vector2i(225, 28), Vector2i(230, 37), Vector2i(230, 43)]:
			_check(Shell3D.shell_cells.has(k), "1.1 %s: podziemia bez przekroju (UNDERGROUND_PLAN.md U1)" % k)
		var consts: Dictionary = (load("res://scripts/maps/z1_m1.gd") as GDScript).get_script_constant_map()
		for q: Array in consts["COLLAPSE"]:
			for k: Vector2i in Shell3D.shell_cells:
				_check(not (k.x >= int(q[0]) and k.x <= int(q[2]) and k.y >= int(q[1]) and k.y <= int(q[3])), "1.1 %s: przekrój w strefie zawału rampy" % k)
	for k: Vector2i in Shell3D.shell_cells:
		var ch := String(rows[k.y]).substr(k.x, 1)
		_check(ch in Shell3D.SHELL_CH, "%s %s: kafel przekroju '%s' nie jest litym kaflem" % [map_id, k, ch])
		for e: Dictionary in shelled:
			if k.x >= int(e["c0"]) and k.x <= int(e["c1"]):
				_check(k.y <= int(e["r0"]) or k.y >= int(e["r1"]), "%s %s: kafel przekroju w pasie gry (ściana wysunięta ku kamerze)" % [map_id, k])
		for z in digs:
			_check(not (k.x >= int(z[0]) and k.x <= int(z[2]) and k.y >= int(z[1]) and k.y <= int(z[3])), "%s %s: przekrój w strefie wydobycia" % [map_id, k])
	var ribs: Array = Level3D.interior_ribs(rows).map(func(rb: Dictionary) -> float: return (float(int(rb["c"])) + 0.5) * Level3D.T)
	for it: Dictionary in Front3D.layout(front, skip, false, Front3D.blocked_x(front, rows)):
		if not bool(it["shell"]):
			continue
		var x: float = it["x"]
		var c := int(floor(x / Level3D.T))
		var r1 := roundi(-(it["clip"] as Vector4).z / Level3D.T)
		var below := String(rows[r1]).substr(c, 1)
		_check(Shell3D.in_shell(c, r1) and not below in "O~m", "%s %s x %.1f: nie stoi na płycie przekroju ('%s')" % [map_id, it["kind"], x, below])
		_check(map_id != "z1_m2" or c < 216 or c > 246, "1.2 pompownia: %s w kol. %d zasłania arenę Rzeźnika" % [it["kind"], c])
		_check(float(it["z"]) + 0.45 < Shell3D.SHELL_Z, "%s %s x %.1f: kołnierz wystaje przed przekrój" % [map_id, it["kind"], x])
		if bool(it["big"]):
			for rx: float in ribs:
				_check(absf(rx - x) >= 1.0, "%s %s x %.1f: %.2f m od belki pod stropem (x %.1f)" % [map_id, it["kind"], x, absf(rx - x), rx])
		# stanowisko w pasie wpisu (kryjówka): element nie stoi przed nim, wygaszanie obejmuje tylko postacie
		for r in range(roundi(-(it["clip"] as Vector4).w / Level3D.T) + 1, r1):
			for cc in String(rows[r]).length():
				if String(rows[r]).substr(cc, 1) in Front3D.STATION_CH:
					var sx0 := float(cc) * Level3D.T - Front3D.STATION_PAD
					var sx1 := float(cc + 1) * Level3D.T + Front3D.STATION_PAD
					var clip: Vector4 = it["clip"]
					if sx1 > clip.x and sx0 < clip.y:
						_check(x < sx0 or x > sx1, "%s %s x %.1f: przed stanowiskiem '%s' (%d, %d)" % [map_id, it["kind"], x, String(rows[r]).substr(cc, 1), cc, r])
	_check_walls(map_id, rows, digs)
	_check_shallow(map_id, rows, digs)
	Shell3D.set_shells([], rows)


## Płytki przekrój podziemi (`Shell3D.shallow_band`, przegląd 2026-11-21; od 1.7.652 pierwszy plan pod ziemią wyłączony): w tunelach
## i kopalniach przed płaszczyzną gry nic — strop, ściany, nadproża, płyta podłogi i fundament bez skrzynki do SHELL_Z (`shell_skip`, kafle
## zostają w `shell_cells` / `shell_walls` dla materiału skały), przód strefy wydobycia na DEPTH_FRONT.
func _check_shallow(map_id: String, rows: Array, digs: Array) -> void:
	for k: Vector2i in Shell3D.shell_skip:
		_check(Shell3D.shell_cells.has(k) or Shell3D.shell_walls.has(k), "%s %s: pominięty kafel spoza przekroju" % [map_id, k])
	for e: Dictionary in Shell3D.shell_bands:
		if not Shell3D.shallow_band(e):
			continue
		for c in range(int(e["c0"]), int(e["c1"]) + 1):
			var top := Vector2i(c, int(e["r0"]))
			_check(not Shell3D.shell_cells.has(top) or Shell3D.shell_skip.has(top), "%s %s: strop podziemi wysunięty do przekroju" % [map_id, top])
			if String(rows[top.y])[c] == "=":
				_check(not Shell3D._in_shell_band(c, top.y), "%s %s: krata stropu podziemi wysunięta do przekroju" % [map_id, top])
			var fl := Vector2i(c, int(e["r1"]))                 # od 1.7.652 bez płyty podłogi i fundamentu (pierwszy plan pod ziemią wyłączony)
			if String(rows[fl.y])[c] == "=":
				_check(not Shell3D._in_shell_band(c, fl.y), "%s %s: krata podłogi podziemi wysunięta do przekroju" % [map_id, fl])
			for r in range(fl.y, fl.y + Shell3D.SHELL_DOWN + 1):
				var k := Vector2i(c, r)
				_check(not Shell3D.shell_cells.has(k) or Shell3D.shell_skip.has(k), "%s %s: płyta podłogi albo fundament podziemi wysunięte do przekroju" % [map_id, k])
			var below := Vector2i(c, int(e["r1"]) + 1)          # fundament nad pasem gry niższego wpisu (szyb serwisowy 1.1): bez skrzynki
			for e2: Dictionary in Shell3D.shell_bands:
				if e2 != e and c >= int(e2["c0"]) and c <= int(e2["c1"]) and int(e2["r0"]) > int(e["r1"]) and int(e2["r0"]) - int(e["r1"]) <= Shell3D.SHELL_DOWN:
					_check(not Shell3D.shell_cells.has(below) or Shell3D.shell_skip.has(below), "%s %s: fundament między kondygnacjami do przekroju" % [map_id, below])
			for r in range(int(e["r0"]) + 1, int(e["r1"])):
				var k := Vector2i(c, r)
				_check(not Shell3D.shell_walls.has(k) or Shell3D.shell_skip.has(k), "%s %s: ściana podziemi wysunięta do przekroju" % [map_id, k])
		for z in digs:
			if int(z[2]) >= int(e["c0"]) - 1 and int(z[0]) <= int(e["c1"]) + 1 and int(z[3]) > int(e["r0"]) and int(z[1]) < int(e["r1"]):
				_check(is_equal_approx(Shell3D.zone_front_z(int(z[0]), int(z[1]), int(z[2]), int(z[3])), Level3D.DEPTH_FRONT), "%s: strefa wydobycia %s przy podziemiach wysunięta" % [map_id, z])
	for k: Vector2i in Shell3D.shell_cells:
		if Shell3D.shell_skip.has(k):
			continue
		for z in digs:
			var near := k.x >= int(z[0]) - Shell3D.SHELL_DIG_CUT and k.x <= int(z[2]) + Shell3D.SHELL_DIG_CUT and k.y >= int(z[1]) - 1 and k.y <= int(z[3]) + 1
			var under := false                                   # fundament (pod wierszem podłogi) wpisu podziemi, nie podłoga wpisu niżej
			var floor := false
			for e: Dictionary in Shell3D.shell_bands:
				var inc := k.x >= int(e["c0"]) and k.x <= int(e["c1"])
				under = under or (Shell3D.shallow_band(e) and inc and k.y > int(e["r1"]))
				floor = floor or (inc and k.y == int(e["r1"]))
			under = under and not floor
			_check(not (near and under), "%s %s: fundament przekroju nachodzi w rzucie na strefę wydobycia %s" % [map_id, k, z])


## Wpis z przekrojem, pod którego podłogą w każdej kolumnie zaczyna się (od wiersza tej podłogi do SHELL_DOWN) pas innego wpisu — piwniczka
## 1.3 nad tunelem, skład saperów 1.3 ze stropem tunelu w wierszu swojej podłogi: bez podłogi przed przekrojem (`Front3D._build_floors`).
func _stacked(e: Dictionary, front: Array) -> bool:
	for c in range(int(e["c0"]), int(e["c1"]) + 1):
		var hit := false
		for o: Dictionary in front:
			hit = hit or (o != e and bool(o.get("shell", false)) and c >= int(o["c0"]) and c <= int(o["c1"]) and int(o["r0"]) >= int(e["r1"]) and int(o["r0"]) <= int(e["r1"]) + Shell3D.SHELL_DOWN)
		if not hit:
			return false
	return true


## Ściany przekroju (`Shell3D.shell_walls`): lite ściany w pasie wpisu i nadproża między przekrojami o różnym stropie, wysunięte do
## przodu przekroju na osobnej warstwie `Front3D.LAYER_WALL` (z wygaszaniem, bez światła obrysu postaci). Tylko kafle ścian (`WALL_CH`),
## nigdy kafle płyt (`shell_cells`) ani strefa wydobycia; `occ` tnie część za płytą stropu i podłogi.
func _check_walls(map_id: String, rows: Array, digs: Array) -> void:
	for k: Vector2i in Shell3D.shell_walls:
		var ch := String(rows[k.y]).substr(k.x, 1)
		var entry := false                                   # kolumna wejścia budynku: cała wysokość pasa, także przed otworem
		for e: Dictionary in Shell3D.shell_bands:
			entry = entry or (k.y > int(e["r0"]) and k.y < int(e["r1"]) and Shell3D.shell_entry(e, k.x, rows))
		_check(entry or ch in Shell3D.WALL_CH, "%s %s: ściana przekroju na kaflu '%s'" % [map_id, k, ch])
		_check(not Shell3D.shell_cells.has(k), "%s %s: ściana przekroju na kaflu płyty" % [map_id, k])
		for z in digs:
			_check(not (k.x >= int(z[0]) and k.x <= int(z[2]) and k.y >= int(z[1]) and k.y <= int(z[3])), "%s %s: ściana przekroju w strefie wydobycia" % [map_id, k])
		# tylko kolumna lita na całą wysokość pasa: przy oknie, drzwiach albo przejściu ściana zostaje w płaszczyźnie gry
		for e: Dictionary in Shell3D.shell_bands:
			if k.x >= int(e["c0"]) and k.x <= int(e["c1"]) and k.y > int(e["r0"]) and k.y < int(e["r1"]) and not entry:
				for r in range(int(e["r0"]) + 1, int(e["r1"])):
					var cr := String(rows[r]).substr(k.x, 1)
					var dug := false
					for z in digs:
						dug = dug or (k.x >= int(z[0]) and k.x <= int(z[2]) and r >= int(z[1]) and r <= int(z[3]))
					_check(cr in Shell3D.WALL_CH or dug, "%s %s: ściana przekroju w kolumnie z otworem ('%s' w wierszu %d)" % [map_id, k, cr, r])
		var w: Array = Shell3D.shell_walls[k]
		_check(String(w[0]) in Front3D.WALL_TEX, "%s %s: ściana bez tekstury ('%s')" % [map_id, k, w[0]])
		var occ: Vector4 = w[1]
		_check(occ.x > occ.y, "%s %s: pusty pas okluzji ściany" % [map_id, k])
	for z in digs:
		var zf := Shell3D.zone_front_z(int(z[0]), int(z[1]), int(z[2]), int(z[3]))
		_check(is_equal_approx(zf, Level3D.DEPTH_FRONT) or is_equal_approx(zf, Shell3D.SHELL_Z), "%s: przód strefy wydobycia %.2f" % [map_id, zf])
	if map_id == "z1_m3":                          # kryjówka to budynki 3D (bez ścian przekroju z kafli)
		_check(not Shell3D.shell_walls.is_empty(), map_id + ": brak ścian przekroju")
		var root := Node3D.new()
		get_root().add_child(root)
		var n := Front3D.build_walls(root)
		var nw := 0
		for k: Vector2i in Shell3D.shell_walls:
			nw += int(not Shell3D.shell_entry_cells.has(k) and not Shell3D.shell_skip.has(k))
		_check(n == 0 if nw == 0 else n > 0, "%s: build_walls zbudował %d skrzynek przy %d ścianach do wysunięcia" % [map_id, n, nw])
		for c in root.find_children("*", "MultiMeshInstance3D", true, false):
			var mmi := c as MultiMeshInstance3D
			if String(mmi.name).begins_with("ShellWallsShadow"):     # bryła cienia ściany: tylko mapy cieni, w warstwie świata (latarka w wykopie 1.3)
				_check(mmi.layers == 1 and mmi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "%s: cień ściany %s ze złą warstwą albo widoczny" % [map_id, mmi.name])
				continue
			_check(mmi.layers == Front3D.LAYER_WALL and mmi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: ściana %s ze złą warstwą albo z cieniem" % [map_id, mmi.name])
		var nb := 0
		for k: Vector2i in Shell3D.shell_walls:
			nb += int(not Shell3D.shell_entry_cells.has(k))
		_check(n <= nb, "%s: ściana wejścia budynku w warstwie pierwszego planu (ma być w świecie z fasadą)" % map_id)
		root.free()
	if map_id == "z1_m2":
		# hala stacji 1.2 to budynek 3D (szkielet z cegłą): bramy na parterze i okna piętra po obu stronach, bez fasad wejść z kafli
		_check(Shell3D.shell_facades.is_empty(), "1.2: fasada z kafli przy budynku 3D (%s)" % [Shell3D.shell_facades])
		_check_building(rows, "1.2 hala stacji", 66, 100, 18, 26, ["-1:gate", "1:gate", "-1:window", "1:window"])
		_check_rail_occluders(rows, "1.2 hala stacji", 66, 21)
		_check_cut_cols(rows, "1.2")
		# pompownia: bramy parteru po obu stronach i jedna wysoka hala (od 1.7.1150 bez piętra): zadaszenie nad zachodnim wejściem (wiersz 21,
		# kol. 217–219) to płyta 0,25 m z żebrami zamiast pudeł kafli 1,31 m, nad torem szarży nic nie wisi
		_check_building(rows, "1.2 pompownia", 216, 246, 16, 26, ["-1:gate", "1:gate"])
		_check(Shell3D.bld_cells.has(Vector2i(218, 21)) and not Shell3D.bld_cells.has(Vector2i(230, 21)), "1.2 pompownia: kafle zadaszenia z pudłem albo płyta nad torem szarży")
		for bb: Dictionary in Shell3D.buildings:
			if int(bb["c0"]) == 216:
				var bp := Building3D.parts(bb, rows)
				var fl := 0
				for xf: Transform3D in bp["slab"]:
					var a2 := _box_aabb(xf)
					if is_equal_approx(a2.end.y, -21.0 * Level3D.T) and absf(a2.size.y - Building3D.SLAB) < 0.001:
						fl += 1
						_check(absf(a2.end.x - 220.0 * Level3D.T) < 0.001, "1.2 pompownia: płyta zadaszenia do x %.2f m" % a2.end.x)
				_check(fl == 1, "1.2 pompownia: %d płyt zadaszenia" % fl)
				_check_plinths(bb, bp, "1.2 pompownia", [[221, 222], [240, 242]])
			else:
				_check((bb["plinths"] as Array).is_empty(), "1.2: budynek od kol. %d z cokołami, których nie ma w mapie (%s)" % [int(bb["c0"]), bb["plinths"]])
	if map_id == "z1_m3":
		_check(not Shell3D.shell_walls.has(Vector2i(37, 29)), "1.3: ściana wejścia zasłania kratkę piwniczki")
		_check(Shell3D.shell_facades.is_empty(), "1.3: fasada z kafli przy budynku 3D (%s)" % [Shell3D.shell_facades])
		# posterunek: drzwi po obu stronach; Skład: bramy na parterze i okna piętra po obu stronach
		_check_building(rows, "1.3 posterunek", 18, 36, 21, 26, ["-1:door", "1:door"])
		_check_building(rows, "1.3 Skład", 112, 142, 18, 26, ["-1:gate", "1:gate", "-1:window", "1:window"])
		_check_rail_occluders(rows, "1.3 Skład", 112, 22)
		# hala Żyły: blacha `M` na stalowym szkielecie, brama z korzeni w zachodniej ścianie, wschodnia ściana na skraju mapy
		_check_building(rows, "1.3 hala Żyły", 164, 190, 11, 26, ["-1:gate"])
		_check_shed(rows, "1.3 hala Żyły", 164, 190, 11, 26)
		# piwniczka pod posterunkiem (wpis z "wall"): ściana tylna, podłoga i ściana zachodnia z betonu jak posterunek, nie cegła i ziemia z trawą
		var cel := 0
		for c in range(32, 37):
			for r in range(27, 30):
				if Shell3D.back_wall_at(rows, c, r):
					cel += 1
					_check(String(Shell3D.bld_walls.get(Vector2i(c, r), "")) == "bunker", "1.3 piwniczka (%d, %d): ściana tylna nie w materiale posterunku" % [c, r])
			_check(Level3D._ch(rows, c, 30) == "C", "1.3 piwniczka kol. %d: podłoga nie z betonu „C”" % c)
		_check(cel >= 10, "1.3 piwniczka: %d kafli ściany tylnej" % cel)
		for r in range(27, 30):
			_check(Level3D._ch(rows, 31, r) == "C", "1.3 piwniczka rząd %d: ściana zachodnia nie z betonu „C”" % r)
		_check(Niches3D._building_wall({"c0": 33, "c1": 34, "r0": 27, "r1": 28}) != null, "1.3 piwniczka: wnęka bez materiału posterunku")
		for k: Vector2i in Shell3D.bld_walls:
			_check(k.x >= 32 and k.x <= 37 and k.y > 26 and k.y < 30, "1.3: ściana w materiale budynku poza piwniczką (%s)" % k)
	if map_id == "z1_hub":
		_check_vault(rows)
		_check_hub_furniture(rows)
	if map_id == "z1_b1":
		# hala Pijawki: jeden bunkier w skale (sprawdzenie budynków 2026-11-18 — do 1.7.612 bez wpisu, pudła skały i otwarty przód),
		# bez słupów w płaszczyźnie przekroju (arena bossa), słupy także w basenie, strop z żebrami na całej długości
		_check(Shell3D.buildings.size() == 1, "B1: %d budynków 3D zamiast 1" % Shell3D.buildings.size())
		_check(Shell3D.shell_walls.is_empty() and Shell3D.shell_facades.is_empty(), "B1: ściany albo fasady przekroju z kafli przy budynku 3D")
		for b: Dictionary in Shell3D.buildings:
			_check_vault_one(rows, b, "B1 hala")
			_check(not bool(b.get("cut_cols", true)), "B1: słupy w płaszczyźnie przekroju zasłaniają arenę")
			_check((load("res://scripts/maps/z1_b1.gd") as Script).get_script_constant_map().get("MOONLIGHT", true) == false, "B1: księżyc świeci przez strop zakopanej hali")
			var p := Building3D.parts(b, rows)
			var niches: Array = (load("res://scripts/maps/z1_b1.gd") as Script).get_script_constant_map().get("NICHES", [])
			var wet := 0
			for xf: Transform3D in p["col"]:
				var k := roundi(xf.origin.x / Level3D.T)              # słup na granicy kolumn k − 1 i k
				wet += int(Level3D._ch(rows, k, int(b["r1"])) == "~")
				for n: Dictionary in niches:                          # słup nie zasłania okna dyspozytorni ani wnęki
					_check(k - 1 > int(n["c1"]) or k < int(n["c0"]), "B1: słup x %.2f przed wnęką %s" % [xf.origin.x, n])
			_check(wet >= 5, "B1: %d słupów w basenie" % wet)
			# podłoga brzegów z betonu jak płyta przekroju (ze skałą `#` był pas „żwir | beton | żwir”, uwaga z gry 2026-11-18)
			for c in range(int(b["c0"]), int(b["c1"]) + 1):
				var fl := Level3D._ch(rows, c, int(b["r1"]))
				_check(fl == "C" or fl == "~", "B1 kol. %d: podłoga hali '%s' zamiast betonu „C”" % [c, fl])
			_check((p["beam"] as Array).size() > 100, "B1: %d żeber i podciągów stropu" % (p["beam"] as Array).size())
	if map_id == "z1_m3":
		# 1.3: nadproże nad niskim tunelem obok sali (skała między stropem tunelu a stropem sali) to płyta świata, nie ściana pierwszego planu
		_check(Shell3D.shell_cells.has(Vector2i(91, 32)) and not Shell3D.shell_walls.has(Vector2i(91, 32)), "1.3: nadproże nad tunelem 91–108 nie jest płytą przekroju")
		# 1.3: strefa kopania przy zachodniej sali podziemi w płaszczyźnie gry — sala bez stropu i ścian przekroju (płytki przekrój podziemi)
		_check(is_equal_approx(Shell3D.zone_front_z(1, 31, 5, 39), Level3D.DEPTH_FRONT), "1.3: strefa wydobycia przy sali podziemi wysunięta do przekroju")
		var zo := Shell3D.zone_shell_occ(2, 36, 5, 39)                # przedłużenie strefy do przekroju (warstwa ścian) zasłaniane płytami pasa
		_check(zo.x > zo.y and is_equal_approx(zo.z, Shell3D.SHELL_Z), "1.3: przedłużenie strefy wydobycia bez okluzji stropu i podłogi")
		var muds := Wetland3D.mud_spills(rows)
		_check(muds.size() >= 2, "1.3: %d plam błota (start i hala)" % muds.size())
		for sp: Dictionary in muds:
			_check(int(sp["mode"]) == 1 and (sp["blobs"] as Array).size() == Wetland3D.OIL_BLOBS, "błoto: tryb albo liczba metakul (tablica w shaderze)")
			var zr: Vector2 = sp["zr"]
			_check(zr.y <= Shell3D.SHELL_Z and zr.x >= -Level3D.DEPTH_BACK, "błoto: plama poza płytą (z %.2f–%.2f)" % [zr.x, zr.y])
		# bagno startu (14–16, wiersz 26) pod gołym niebem: plama wychodzi na podłoże lasu, a podłoże pod nią jest płaskie i bez runa
		var start: Array = muds.filter(func(sp: Dictionary) -> bool: return absf(float(sp["x0"]) - 14.0 * Level3D.T) < 0.5)
		_check(start.size() == 1 and bool(start[0].get("open", false)) and (start[0]["zr"] as Vector2).y > Level3D.DEPTH_FRONT + 2.0, "1.3: bagno startu nie wychodzi na podłoże lasu")


## FRONT_SKIP: zakres bez pierwszego planu nie dostaje żadnego elementu (z zapasem MARGIN).
## Trzcina rośnie tylko pod gołym niebem (1.7.931): pod dachem i w sztolni nie ma kęp, a więc i kryjówki (`level.gd _build_reed_cells`, ta sama reguła).
func _check_reeds(map_id: String, rows: Array) -> void:
	var root := Node3D.new()
	Wetland3D.build_liquid_props(root, rows)
	var roof := {}
	for p in Wetland3D.reed_spots:
		var c := floori(p.x / Level3D.T)
		# wiersz brzegu: kępa stoi na jego wierzchu albo do pół kafla niżej, na dnie niecki
		_check(not Wetland3D._roofed(rows, c, floori(-p.y / Level3D.T + 0.1), roof), "%s: trzcina pod dachem (kolumna %d, y %.2f)" % [map_id, c, p.y])
	# Kto stoi w trzcinie (view3d.gd `in_reeds`, kępy w przedziałach po metrze) — jak przegląd wszystkich kęp mapy.
	var view: GDScript = load("res://scripts/view3d.gd")
	var spots := Wetland3D.reed_spots
	var cells: Dictionary = view.reed_cells(spots)
	var rng := RandomNumberGenerator.new()
	rng.seed = map_id.hash()
	var wrong := 0
	var hits := 0
	for i in 4000 if not spots.is_empty() else 0:
		var sp := spots[rng.randi() % spots.size()]
		var feet := Vector3(sp.x + rng.randf_range(-1.4, 1.4), sp.y + rng.randf_range(-1.0, 1.2), 0.0)
		var fz := 0.0 if i % 2 == 0 else 0.3
		var plain := false
		for q in spots:
			plain = plain or absf(q.x - feet.x) < view.REED_NEAR_X and absf(q.z - fz) < view.REED_NEAR_Z and feet.y > q.y - 0.5 and feet.y < q.y + 0.8
		hits += int(plain)
		wrong += int(view.in_reeds(cells, feet, fz) != plain)
	_check(wrong == 0 and (spots.is_empty() or hits > 0), "%s: postać w trzcinie inaczej niż z przeglądu wszystkich kęp (%d z 4000, w trzcinie %d)" % [map_id, wrong, hits])
	root.free()

## Krawędzie mapy w widoku 3D (`Level3D.sky_edges`): nad gruntem sąsiedniej kolumny dwie skrajne kolumny to powietrze (bez słupa ziemi
## do nieba), od gruntu w dół bez zmian; poza krawędziami wiersze identyczne.
func _check_sky_edges(map_id: String, rows: Array) -> void:
	var out := Level3D.sky_edges(rows)
	var cols: int = (rows[0] as String).length()
	_check(out.size() == rows.size(), "%s: sky_edges zmienia liczbę wierszy" % map_id)
	for side in [[0, 1, 2], [cols - 1, cols - 2, cols - 3]]:
		var top := 0
		while top < rows.size() and not Level3D.is_solid_ch(Level3D._ch(rows, side[2], top)):
			top += 1
		for r in rows.size():
			for c in [side[0], side[1]]:
				var want := "." if r < top and Level3D._ch(rows, c, r) == "#" else Level3D._ch(rows, c, r)
				_check(Level3D._ch(out, c, r) == want, "%s: krawędź kol. %d wiersz %d w widoku 3D: %s" % [map_id, c, r, Level3D._ch(out, c, r)])
	for r in rows.size():
		_check((out[r] as String).substr(2, cols - 4) == (rows[r] as String).substr(2, cols - 4), "%s: sky_edges zmienia wiersz %d poza krawędzią" % [map_id, r])

func _check_skip() -> void:
	var front := [{"set": "station", "c0": 0, "c1": 199, "r0": 0, "r1": 8}]
	var skip := [[60, 120]]
	var all := Front3D.layout(front, [])
	var left := Front3D.layout(front, skip)
	_check(left.size() < all.size(), "FRONT_SKIP nic nie zabrał")
	for it: Dictionary in left:
		var x: float = it["x"]
		_check(x < 60.0 * Level3D.T - Front3D.MARGIN or x > 121.0 * Level3D.T + Front3D.MARGIN, "FRONT_SKIP: element %s x %.1f w zakresie pominiętym" % [it["kind"], x])


func _check_layers() -> void:
	var lf := Front3D.LAYER_FRONT
	for other in [LAYER_WORLD, LAYER_ACTORS, Level3D.LAYER_FOREST, Level3D.LAYER_FAR, Niches3D.LAYER_NICHE]:
		_check(lf & int(other) == 0, "LAYER_FRONT nachodzi na warstwę %d" % other)
	for other in [LAYER_WORLD, LAYER_ACTORS, Level3D.LAYER_FOREST, Level3D.LAYER_FAR, Niches3D.LAYER_NICHE, lf]:
		_check(Front3D.LAYER_WALL & int(other) == 0, "LAYER_WALL nachodzi na warstwę %d" % other)
	for other in [LAYER_WORLD, LAYER_ACTORS, Level3D.LAYER_FOREST, Level3D.LAYER_FAR, Niches3D.LAYER_NICHE, lf, Front3D.LAYER_WALL]:
		_check(Front3D.LAYER_TREE & int(other) == 0, "LAYER_TREE nachodzi na warstwę %d" % other)
	# balustrada antresoli (stopnie pionu kryjówki, Skład 1.3, hala 1.2) w obrazie graczy z testem głębi: gracz na pomoście jest za poręczą
	_check(Shell3D.RAIL_LAYER == Front3D.LAYER_WALL, "balustrada antresoli nie na LAYER_WALL — w obrazie świata wypada za graczem")
	var root := Node3D.new()
	get_root().add_child(root)
	var front := [{"set": "station", "c0": 0, "c1": 120, "r0": 2, "r1": 10, "shell": true}, {"set": "tunnel", "c0": 0, "c1": 120, "r0": 30, "r1": 37}]
	var n := Front3D.build(root, front, [], false)
	var fr := root.get_node_or_null("Front")
	_check(fr != null and n > 0, "build nie zbudował węzła Front")
	if fr == null:
		return
	var kinds := {}
	var shell_parts := {}
	for c in fr.get_children():
		_check(c is MeshInstance3D, "Front: dziecko %s nie jest MeshInstance3D" % c.name)
		if not (c is MeshInstance3D):
			continue
		var mi := c as MeshInstance3D
		kinds[String(mi.name).get_slice("_", 0)] = true
		_check(mi.layers == lf, "%s: warstwy %d zamiast LAYER_FRONT" % [mi.name, mi.layers])
		_check(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: rzuca cień" % mi.name)
		for ch in mi.get_children():
			# dzieci: światło żarówki lampy (tylko na pierwszy plan), a przy przekroju (F2b) plama okluzji na płycie (warstwa świata,
			# leży pod graczami) i płytka pod stropem (LAYER_FRONT); nic z kolizją ani cieniem
			if ch is OmniLight3D:
				_check((ch as OmniLight3D).light_cull_mask == lf and not (ch as OmniLight3D).shadow_enabled, "%s: światło %s nie tylko na LAYER_FRONT albo z cieniem" % [mi.name, ch.name])
			elif ch is MeshInstance3D and (ch.name == "Contact" or ch.name == "Plate"):
				var cm := ch as MeshInstance3D
				_check(cm.layers == (LAYER_WORLD if ch.name == "Contact" else lf) and cm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: %s ze złą warstwą albo z cieniem" % [mi.name, ch.name])
				shell_parts[ch.name] = true
			else:
				_check(false, "%s: nieoczekiwane dziecko %s (kolizja?)" % [mi.name, ch.name])
		_check(mi.mesh != null and mi.mesh.get_surface_count() > 0, "%s: pusta siatka" % mi.name)
		if mi.mesh != null:
			for si in mi.mesh.get_surface_count():
				var mat := mi.get_surface_override_material(si) as ShaderMaterial
				_check(mat != null and "blend_mix" in mat.shader.code and "ALPHA = a" in mat.shader.code, "%s: powierzchnia %d bez materiału pierwszego planu (wygaszanie)" % [mi.name, si])
		var clip: Variant = mi.get_instance_shader_parameter("clip")
		_check(clip is Vector4 and (clip as Vector4).y > (clip as Vector4).x and (clip as Vector4).w > (clip as Vector4).z, "%s: brak pasa przycięcia" % mi.name)
	for k in ["pipe", "pipes2", "cables", "chain", "lamp"]:
		_check(kinds.has(k), "rodzaj %s nie powstał na długim zakresie" % k)
	_check(shell_parts.has("Contact") and shell_parts.has("Plate"), "wpis z przekrojem: duży element bez plamy okluzji albo płytki pod stropem")
	Front3D.apply_settings(2, false)
	_check(not (fr as Node3D).visible, "OFF nie chowa pierwszego planu")
	Front3D.apply_settings(0, false)
	_check((fr as Node3D).visible, "ON nie pokazuje pierwszego planu")
	_check(Front3D.build(root, [], [], false) == 0, "pusty FRONT coś zbudował")
	root.queue_free()


## Parametr materiału albo `def`, gdy nieustawiony (domyślna wartość z shadera); bool jako 0/1.
func _par(m: ShaderMaterial, name: String, def: float) -> float:
	var v: Variant = m.get_shader_parameter(name)
	if v == null:
		return def
	return (1.0 if v else 0.0) if v is bool else float(v)


## Las (F3): rodzaje, otwarty pas, wysokość pnia względem kadru, kontra księżyca tylko na lesie, karty z alfą.
func _check_forest() -> void:
	var st: Dictionary = Front3D.SETS.get("forest", {})
	_check(bool(st.get("open", false)), "zestaw forest bez otwartego pasa")
	var root := Node3D.new()
	get_root().add_child(root)
	var e := {"set": "forest", "c0": 0, "c1": 400, "r0": 0, "r1": 26}
	var y_floor := -26.0 * Level3D.T
	var n := Front3D.build(root, [e, {"set": "tunnel", "c0": 0, "c1": 400, "r0": 40, "r1": 47}], [], false)
	var fr := root.get_node_or_null("Front")
	_check(fr != null and n > 0, "las: build nic nie zbudował")
	if fr == null:
		return
	var kinds := {}
	var clip0 := Front3D.clip_of(e)
	for c in fr.get_children():
		var mi := c as MeshInstance3D
		var kind := String(mi.name).get_slice("_", 0)
		if not kind in ["pine", "shrub", "ferns", "grass"]:
			for si in mi.mesh.get_surface_count():                # rury w tunelu: bez kontry księżyca
				var pm := mi.get_surface_override_material(si) as ShaderMaterial
				_check(_par(pm, "rim_k", 0.0) == 0.0 and _par(pm, "trans_k", 0.0) == 0.0, "%s: kontra księżyca pod ziemią" % mi.name)
			continue
		kinds[kind] = true
		# las na własnej warstwie: bez kontry postaci (jasny pas na pniu), z zamgleniem nocy w shaderze
		_check(mi.layers == Front3D.LAYER_TREE and mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: warstwa albo cień" % mi.name)
		for si in mi.mesh.get_surface_count():
			var hm := mi.get_surface_override_material(si) as ShaderMaterial
			_check(is_equal_approx(_par(hm, "haze", 0.0), Front3D.FOREST_HAZE), "%s: las bez zamglenia (haze)" % mi.name)
		var clip: Vector4 = mi.get_instance_shader_parameter("clip")
		_check(clip.z < -1e5 and clip.w > 1e5, "%s: las przycięty w pionie" % mi.name)
		_check(is_equal_approx(clip.x, clip0.x - Front3D.OPEN_PAD) and is_equal_approx(clip.y, clip0.y + Front3D.OPEN_PAD), "%s: przycięcie w poziomie bez zapasu OPEN_PAD" % mi.name)
		var bb := mi.mesh.get_aabb()
		var yg := Front3D.ground_y(mi.position.x, mi.position.z)
		var yw: Variant = mi.get_instance_shader_parameter("ywin")
		_check(yw is Vector2 and absf((yw as Vector2).x - yg) < 0.001 and absf(yg - y_floor) < 0.001, "%s: nasada nie kończy się na podłożu (ywin %s, podłoże %.3f)" % [mi.name, yw, yg - y_floor])
		for dx in [-1.0, 0.0, 1.0]:                          # płasko pod elementem (nierówność podłoża nie wchodzi nad nasadę)
			_check(absf(Front3D.ground_y(mi.position.x + dx, mi.position.z) - yg) < 0.001, "%s: podłoże pod elementem nierówne" % mi.name)
		if kind == "pine":
			# nasada (szyja, korzenie) schodzi pod podłoże, koniec nad górnym brzegiem kadru NORMAL (ok. 8 m nad podłogą przy z = 3,5–5 m)
			_check(bb.position.y < yg - 0.2 and bb.position.y > yg - 1.0 and bb.end.y > y_floor + FRAME_H_NORMAL * 0.75, "%s: pień nie stoi na podłożu albo nie sięga nad kadr (%.1f..%.1f wzgl. podłoża)" % [mi.name, bb.position.y - yg, bb.end.y - yg])
		elif kind == "shrub":
			# krzew ze skanu stoi na podłożu (dawniej gałąź `bough` wisiała nad kadrem bez pnia — uwaga z gry 2026-11-09)
			_check(bb.position.y < yg and bb.end.y > yg + 0.7 and bb.end.y < yg + Front3D.SHRUB_H.y * 1.1, "%s: krzew nie stoi na podłożu (%.1f..%.1f wzgl. podłoża)" % [mi.name, bb.position.y - yg, bb.end.y - yg])
		else:
			var z := mi.position.z
			_check(z >= Front3D.CLUMP_Z.x and z <= Front3D.CLUMP_Z.y, "%s: kępa w z %.2f poza CLUMP_Z" % [mi.name, z])
			_check(bb.end.y > yg + 0.4 and bb.end.y < yg + Front3D.CLUMP_H.y, "%s: kępa %.2f m nad podłożem" % [mi.name, bb.end.y - yg])
			_check(_proj(bb.end.y, z, y_floor + 5.3, 20.2) < y_floor, "%s: wierzch kępy w rzucie nad linią podłogi" % mi.name)
		var rims := 0
		var bases := 0
		var cards := 0
		for si in mi.mesh.get_surface_count():
			var m := mi.get_surface_override_material(si) as ShaderMaterial
			var card := _par(m, "cutout", 0.0) > 0.0
			var mk := ""
			for k2: String in Front3D.materials():
				if Front3D.materials()[k2] == m:
					mk = k2
			if card:
				cards += 1
				_check(_par(m, "trans_k", 0.0) > 0.0 and "cull_disabled" in m.shader.code, "%s: karta bez prześwitu albo jednostronna" % mi.name)
			elif mk.ends_with(":base"):
				bases += 1
				_check(_par(m, "rim_k", 0.0) == 0.0, "%s: nasada pnia z kontrą księżyca" % mi.name)
			else:
				rims += 1
				_check(_par(m, "rim_k", 0.0) > 0.0, "%s: kora bez kontry księżyca" % mi.name)
		if kind == "pine" and Level3D.model_mesh(String(Front3D.PINE_MODELS[0])).is_empty():
			_check(rims == 1 and bases == 1, "%s: pień bez osobnej kory nasady (kora %d, nasada %d)" % [mi.name, rims, bases])
		elif kind == "pine":
			# sosna ze skanu (1.7.545): kora pnia i konarów z kontrą, igliwie na kartach z wycinaniem i prześwitem
			_check(rims >= 1 and cards >= 1, "%s: sosna ze skanu bez kory albo igliwia (kora %d, karty %d)" % [mi.name, rims, cards])
	_check(kinds.has("pine"), "las: pień sosny nie powstał na długim zakresie")
	# martwe pnie usunięte w 1.7.545 (gołe, jasne „badyle” między koronami): zestaw lasu nie może ich już stawiać
	_check(Front3D.SETS["forest"]["big"] == ["pine"], "las: duże elementy inne niż sosna (%s)" % str(Front3D.SETS["forest"]["big"]))
	# kępy paproci i pokrzyw w warstwie świata (runo z modeli, oświetlone sceną), nie w pierwszym planie; paproć przy każdym pniu
	var ck := {}
	for cl: Array in Front3D._clumps:
		ck[cl[2]] = int(ck.get(cl[2], 0)) + 1
	for k in ["shrub", "ferns", "grass", "base"]:
		_check(ck.has(k), "las: kępa %s nie powstała w warstwie świata (%s)" % [k, ck])
	for k in ["shrub", "ferns", "grass"]:
		_check(not kinds.has(k), "las: kępa %s w warstwie pierwszego planu (oświetlają ją tylko kontry postaci)" % k)
	Front3D.set_moon(0.25)
	for c in fr.get_children():
		var mi := c as MeshInstance3D
		var m := mi.get_surface_override_material(0) as ShaderMaterial
		var forest := String(mi.name).get_slice("_", 0) in ["pine", "shrub", "ferns", "grass"]
		_check(is_equal_approx(_par(m, "moon", 1.0), 0.25 if forest else 1.0), "%s: set_moon nie działa tylko na las" % mi.name)
	Front3D.set_moon(1.0)
	_check_ground(root, y_floor)
	Front3D.build(root, [], [], false)
	root.queue_free()


## y punktu (y, z) w rzucie na płaszczyznę gry z kamery na wysokości `cy`, `d` m przed nią.
func _proj(y: float, z: float, cy: float, d: float) -> float:
	return cy + (y - cy) * d / (d - z)


## Podłoże lasu z `_check_forest` (płaski grunt w wierszu 26): płyta w warstwie świata z materiałem bryły `#`, przy bryle na wierzchu
## gruntu, w rzucie pod linią podłogi z każdej kamery (WIDE / NORMAL / CLOSE; kamera nisko, jak gracz przy podłodze, i wysoko), runo
## w rzucie najwyżej przy stopach; tunel (wpis bez „open”) bez podłoża.
func _check_ground(root: Node3D, y_floor: float) -> void:
	var plates: Array = root.get_children().filter(func(c: Node) -> bool: return String(c.name).begins_with("FrontGround_plate_"))
	_check(plates.size() > 10, "las: brak płyty podłoża w kawałkach (FrontGround_plate_*: %d)" % plates.size())
	if plates.is_empty():
		return
	var g := plates[0] as MeshInstance3D
	var bb := AABB()
	var verts := PackedVector3Array()
	for p: MeshInstance3D in plates:
		_check(p.layers == LAYER_WORLD and p.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "podłoże: warstwa albo cień")
		_check(p.material_override == RockMat3D.terrain_cut_material(), "podłoże: inny materiał niż bryła gruntu")
		bb = p.mesh.get_aabb() if bb.size == Vector3.ZERO else bb.merge(p.mesh.get_aabb())
		verts.append_array(p.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	_check(bb.end.z >= float(Front3D.GROUND_Z[Front3D.GROUND_Z.size() - 1]) - 0.01 and bb.position.z < Level3D.DEPTH_FRONT, "podłoże: nie sięga od bryły do %.0f m (%.2f..%.2f)" % [Front3D.GROUND_Z[Front3D.GROUND_Z.size() - 1], bb.position.z, bb.end.z])
	var bad := 0
	for v in verts:
		if v.z <= Level3D.DEPTH_FRONT and v.y > y_floor - 0.01:
			continue                                        # pierwszy rząd pod wierzchem bryły
		if v.z <= 1.6 and v.y > y_floor + 0.001:
			bad += 1
		for d: float in [16.85, 20.2, 25.3]:
			for cy: float in [y_floor + 2.0, y_floor + 5.3, y_floor + 9.0]:
				if _proj(v.y, v.z, cy, d) > y_floor + 0.001:
					bad += 1
	_check(bad == 0, "podłoże: %d punktów nad gruntem przy bryle albo w rzucie nad linią podłogi" % bad)
	var cards := 0
	var tufts := 0
	for c in root.get_children():
		var mm := c as MultiMeshInstance3D
		if mm != null and String(mm.name).begins_with("FrontGround_tufts_"):
			tufts += mm.multimesh.instance_count
			_check(mm.material_override is ShaderMaterial and (mm.material_override as ShaderMaterial).shader.code == Front3D.GRASS_SHADER, "trawa: kępki bez shadera wiatru")
		elif mm != null and String(mm.name).begins_with("FrontGround_") and not String(mm.name).begins_with("FrontGround_bank_"):   # brzeg bagna osobno
			cards += mm.multimesh.instance_count
	_check(cards > 100 and cards == Front3D.cover_tops.size(), "podłoże: %d kart runa (zapis wierzchołków: %d)" % [cards, Front3D.cover_tops.size()])
	for t: Vector2 in Front3D.cover_tops:
		if _proj(t.x, t.y, y_floor + 5.3, 20.2) > y_floor + 0.35:
			bad += 1
	_check(bad == 0, "podłoże: %d kart runa w rzucie wyżej niż stopy" % bad)
	# ruchoma trawa: kępki w kawałkach mapy, czubki w rzucie pod stopami (jak runo), wiatr z pogody
	_check(tufts > 1000 and tufts == Front3D.tuft_tops.size(), "trawa: %d kępek (zapis czubków: %d)" % [tufts, Front3D.tuft_tops.size()])
	for t: Vector2 in Front3D.tuft_tops:
		if _proj(t.x, t.y, y_floor + 5.3, 20.2) > y_floor + 0.35:
			bad += 1
	_check(bad == 0, "trawa: %d kępek w rzucie wyżej niż stopy" % bad)
	var wind0 := Forest3D._wind
	Forest3D.set_wind(1.7, 0.4)
	_check(is_equal_approx(float(Front3D._grass_mat.get_shader_parameter("amp")), 1.7), "trawa: set_wind nie dochodzi do kępek")
	Forest3D.set_wind(wind0.x, wind0.y)
	# kamera pod powierzchnią (`SURF_FADE`; gracz na podłożu: kamera ok. 5,3 m nad nim) bez wierszy mapy: gaśnie cały pas — płyta i runo
	# (węzły i maska kolumn), pnie przez maskę `gmask`; obie wersje okna zawału (1.1, 1.2) — `_check_collapse_patch`
	var fm := Front3D._moon_mats[0] as ShaderMaterial
	_check(fm.get_shader_parameter("gmask") == Front3D.gmask_tex(), "las: pnie bez maski kolumn podłoża")
	Front3D.set_camera_y(y_floor + 1.0, NAN, 20.2, 1.0)
	var shown := 0
	var gm_n := 0
	var gm_shown := 0
	for c in root.get_children():
		if String(c.name).begins_with("FrontGround") and (c as Node3D).visible and not c.has_meta("gmask"):
			shown += 1
		# runo i kępki z maską w shaderze: kawałek z samymi zgaszonymi kolumnami znika też jako węzeł (bez wierzchołków zwiniętych kępek)
		if String(c.name).begins_with("FrontGround") and c.has_meta("gmask") and c is MultiMeshInstance3D:
			gm_n += 1
			gm_shown += 1 if (c as Node3D).visible else 0
	var mask0 := Front3D._gmask_img.get_pixel(200 + Front3D.GMASK_PAD, 0).r
	_check(shown == 0 and mask0 == 0.0, "kamera pod powierzchnią: %d węzłów podłoża widocznych, maska kolumn %.2f" % [shown, mask0])
	_check(gm_n > 0 and gm_shown == 0, "kamera pod powierzchnią: %d z %d kawałków runa i kępek z maską zostaje węzłem" % [gm_shown, gm_n])
	Front3D.set_camera_y(y_floor + 5.3, NAN, 20.2, 1.0)
	var mask1 := Front3D._gmask_img.get_pixel(200 + Front3D.GMASK_PAD, 0).r
	_check(g.visible and g.transparency == 0.0 and mask1 == 1.0, "kamera nad powierzchnią: las albo podłoże wygaszone")
	var gm_hidden := 0
	for c in root.get_children():
		if String(c.name).begins_with("FrontGround") and c.has_meta("gmask") and c is MultiMeshInstance3D and not (c as Node3D).visible:
			gm_hidden += 1
	_check(gm_hidden == 0, "kamera nad powierzchnią: %d kawałków runa i kępek ukrytych" % gm_hidden)
	_check_local_fade()
	_check_collapse_patch()
	var r2 := Node3D.new()
	get_root().add_child(r2)
	Front3D.build(r2, [{"set": "tunnel", "c0": 0, "c1": 120, "r0": 2, "r1": 10, "shell": true}], [], false)
	_check(r2.get_node_or_null("FrontGround") == null, "tunel: podłoże bez wpisu otwartego")
	r2.queue_free()


## Wygaszanie miejscowe (uwaga z gry 2026-11-09: grunt po prawej znikał po zejściu do piwniczki): grunt w wierszu 26, piwniczka pod nim
## (kolumny 40–44, wiersze 27–29, strop lity), gracz na jej dnie. Kawałki płyty nad piwniczką gasną, płyta nad litym gruntem z prawej
## i z lewej zostaje; nad powierzchnią wszystko widać; gracz głęboko (kamera pod wierzchem) — gaśnie płyta w kadrze.
## Budynek 3D (`building3d.gd`, pilot: posterunek 1.3): kafle dachu i ścian szczytowych bez pudła, płyty przekroju i ściany wejścia;
## drzwi po obu stronach; płyta 0,25 m na górze kafla dachu, ściany 0,4 m, słupy poza pasem gry, przekrój na SHELL_Z dla każdej
## skrzynki dochodzącej do płaszczyzny przekroju, nic przed SHELL_Z.
## Balustrada antresoli (obraz graczy nad obrazem świata) chowa się za słupami przekroju budynku `c0` (uwaga z gry 2026-11-18: poręcz przed
## słupami hali stacji 1.2): od 1.7.638 słupy przekroju rysuje ta sama kamera graczy (warstwa balustrady = LAYER_WALL), więc zasłania ją
## test głębi, a zestaw brył (`Building3D.rail_occluders`) ich nie zawiera — inaczej za słupem zgaszonym na sylwetce zostawałaby dziura
## w poręczy. Zestaw mieści się w RAIL_OCC_MAX przy balustradzie, a odcinek od poręczy (wiersz `deck_r`) do kamery na wprost słupa i obok
## niego nie przecina żadnej bryły z zestawu.
func _check_rail_occluders(rows: Array, name: String, c0: int, deck_r: int) -> void:
	var b: Dictionary = {}
	for x: Dictionary in Shell3D.buildings:
		if int(x["c0"]) == c0:
			b = x
	if b.is_empty():
		return
	var occ := Building3D.rail_occluders(rows)
	var y := -float(deck_r) * Level3D.T + Shell3D.RAIL_H * 0.5
	var z := 0.6
	var cols: Array = []
	_check(Shell3D.RAIL_LAYER == Front3D.LAYER_WALL, "%s: balustrada poza warstwą słupów przekroju — bez testu głębi z nimi" % name)
	for xf: Transform3D in Building3D.parts(b, rows)["cutcol"]:
		var a := _box_aabb(xf)
		if a.end.z >= Shell3D.SHELL_Z - 0.01 and a.size.y > Level3D.T:
			cols.append(a)
	_check(not cols.is_empty(), "%s: brak słupów w płaszczyźnie przekroju" % name)
	var near := 0
	var xs := AABB(Vector3(float(c0) * Level3D.T, y - 1.0, -3.0), Vector3(float(int(b["c1"]) - c0 + 1) * Level3D.T, 2.0, 4.0)).grow(Shell3D.RAIL_OCC_REACH)
	for o: AABB in occ:
		near += int(xs.intersects(o))
	_check(near <= Shell3D.RAIL_OCC_MAX, "%s: %d brył przy balustradzie > RAIL_OCC_MAX %d" % [name, near, Shell3D.RAIL_OCC_MAX])
	for a: AABB in cols:
		var cx := a.get_center().x
		var p := Vector3(cx, y, z)
		var cam := Vector3(cx, y + 1.0, 20.0)
		_check(not _rail_blocked(p, cam, occ), "%s: poręcz za słupem przekroju x %.2f odrzucana przez bryły balustrady (słup gaśnie na sylwetce)" % [name, cx])
		var p2 := Vector3(cx + 1.0, y, z)
		_check(not _rail_blocked(p2, Vector3(cx + 1.0, y + 1.0, 20.0), occ), "%s: poręcz obok słupa x %.2f zasłonięta" % [name, cx + 1.0])

## Słupy przekroju budynków 3D (przegląd budynków 2026-11-17, punkt 5: nocą czarny pas zasłaniał wroga): poza budową brył budynku w warstwie
## świata, bez nakładki przekroju z `parts`; `Front3D.build_cut_cols` stawia je w warstwie ścian przekroju (LAYER_WALL, bez cienia) z materiałem
## wygaszanym przez `Front3D.update` (`_wall_mats`), z licem przekroju w SHELL_Z, a cień rzuca kopia „tylko cień” w warstwie świata.
## Krycie słupa na sylwetce = MIN_A, poza miękkim brzegiem 1.
func _check_cut_cols(rows: Array, tag: String) -> void:
	var want := 0
	for b: Dictionary in Shell3D.buildings:
		var p := Building3D.parts(b, rows)
		var cc: Array = p["cutcol"]
		_check(bool(b.get("cut_cols", true)) == not cc.is_empty(), "%s: słupy przekroju niezgodne z cut_cols budynku %d" % [tag, int(b["c0"])])
		want += cc.size()
		var faces := Front3D.cut_col_faces(cc)
		for i in cc.size():
			var a := _box_aabb(faces[i])
			var ca := _box_aabb(cc[i])
			_check(is_equal_approx(a.position.z, Shell3D.SHELL_Z) and absf(a.size.z - Building3D.CUT) < 0.001 and a.position.is_equal_approx(Vector3(ca.position.x, ca.position.y, a.position.z))
				and is_equal_approx(a.size.x, ca.size.x) and is_equal_approx(a.size.y, ca.size.y), "%s: lico przekroju słupa poza obrysem albo SHELL_Z (%s)" % [tag, a])
		for xf: Transform3D in cc:
			for cu: Transform3D in p["cut"]:
				_check((cu.origin - Vector3(xf.origin.x, xf.origin.y, cu.origin.z)).length() > 0.001, "%s: nakładka przekroju słupa x %.2f w warstwie świata" % [tag, xf.origin.x])
		var node := Node3D.new()
		get_root().add_child(node)
		Building3D.build_one(node, b, rows)
		for c in node.get_children():
			var gi := c as GeometryInstance3D
			if gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
				_check((gi as MeshInstance3D).mesh.get_aabb().end.z < Shell3D.SHELL_Z - Building3D.COL + 0.01 or String(gi.name) != "col",
					"%s: słup przekroju w warstwie świata (%s)" % [tag, gi.name])
		node.free()
	_check(want > 0, tag + ": brak słupów przekroju")
	var root := Node3D.new()
	get_root().add_child(root)
	_check(Front3D.build_cut_cols(root, rows) == want, "%s: build_cut_cols zbudował inną liczbę słupów niż %d" % [tag, want])
	var seen := {}
	for c in root.get_children():
		var gi := c as GeometryInstance3D
		var nm := String(gi.name).get_slice("_", 0)
		seen[nm] = true
		if nm == "CutColsShadow":
			_check(gi.layers == 1 and gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "%s: cień słupa ze złą warstwą albo widoczny" % tag)
			continue
		_check(gi.layers == Front3D.LAYER_WALL and gi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s: %s poza warstwą ścian przekroju albo z cieniem" % [tag, gi.name])
		_check(Front3D._wall_mats.values().has(gi.material_override), "%s: %s bez materiału wygaszanego na sylwetkach" % [tag, gi.name])
		if nm == "CutColsFace":
			_check((gi as MultiMeshInstance3D).multimesh.instance_count > 0, "%s: puste lico przekroju słupów" % tag)
	for nm in ["CutCols", "CutColsFace", "CutColsShadow"]:
		_check(seen.has(nm), "%s: brak %s" % [tag, nm])
	_check(is_equal_approx(Front3D.fade(0.0), Front3D.MIN_A) and is_equal_approx(Front3D.fade(Front3D.FADE_M), 1.0), tag + ": krycie słupa na sylwetce")
	root.free()

func _rail_blocked(p: Vector3, cam: Vector3, occ: Array) -> bool:
	var d := cam - p
	for o: AABB in occ:
		var t0 := -INF
		var t9 := INF
		for k in 3:
			var dk: float = d[k] if absf(d[k]) > 1e-6 else (1e-6 if d[k] >= 0.0 else -1e-6)
			var ta: float = (o.position[k] - p[k]) / dk
			var tb: float = (o.end[k] - p[k]) / dk
			t0 = maxf(t0, minf(ta, tb))
			t9 = minf(t9, maxf(ta, tb))
		if t9 >= t0 and t0 > 0.0 and t0 < 1.0:
			return true
	return false

func _check_building(rows: Array, name: String, c0: int, c1: int, r0: int, r1: int, want: Array) -> void:
	var b: Dictionary = {}
	for x: Dictionary in Shell3D.buildings:
		if int(x["c0"]) == c0 and int(x["r0"]) == r0:
			b = x
	_check(not b.is_empty(), "%s: brak budynku 3D (są: %s)" % [name, Shell3D.buildings])
	if b.is_empty():
		return
	var doors := {}
	for o: Dictionary in b["open"]:
		doors["%d:%s" % [int(o["side"]), String(o["kind"])]] = true
	for w: String in want:
		_check(doors.has(w), "%s: brak otworu %s (są: %s)" % [name, w, doors.keys()])
	var cm := (c0 + c1) / 2
	var ks: Array = [Vector2i(c0, r0), Vector2i(cm, r0)]
	for r in range(r0 + 1, r1):                              # mur ścian szczytowych (bez otworów i okien)
		for c in [c0, c1]:
			if Level3D._ch(rows, c, r) in Shell3D.BLD_CH:
				ks.append(Vector2i(c, r))
	_check(ks.size() > 3, "%s: ściany szczytowe bez muru w mapie" % name)
	for k: Vector2i in ks:
		_check(Shell3D.bld_cells.has(k), "%s %s: kafel budynku 3D z pudłem kafla" % [name, k])
		_check(not Shell3D.shell_cells.has(k) and not Shell3D.shell_walls.has(k) and not Shell3D.shell_entry_cells.has(k), "%s %s: kafel budynku 3D w przekroju z kafli" % [name, k])
	for run in Timber3D.roof_runs(rows):
		_check(not (int(run["r"]) == r0 and int(run["c0"]) <= c1 and int(run["c1"]) >= c0), "%s: dach z blachy na budynku 3D" % name)
	_check(Shell3D.shell_cells.has(Vector2i(cm, r1)), "%s: podłoga budynku bez płyty przekroju" % name)
	var p := Building3D.parts(b, rows)
	var T := Level3D.T
	var zc := Shell3D.SHELL_Z
	var yr := -float(r0) * T
	var slab := false
	var cuts: Array = p["cut"]
	for key: String in p:
		for xf: Transform3D in p[key]:
			var sz := xf.basis.get_scale()
			var zmax := xf.origin.z + sz.z * 0.5
			_check(zmax <= zc + Building3D.CUT + 0.001, "%s: element budynku '%s' przed przekrojem (z %.2f)" % [name, key, zmax])
			if key == "cut" or key == "cutcol":                 # słup przekroju: lico przekroju w warstwie ścian przekroju (`_check_cut_cols`)
				continue
			slab = slab or (is_equal_approx(xf.origin.y + sz.y * 0.5, yr) and absf(sz.y - Building3D.SLAB) < 0.001 and sz.x > 20.0)
			if zmax >= zc - 0.001:                           # dochodzi do płaszczyzny przekroju: nakładka o tym samym obrysie
				var hit := false
				for c: Transform3D in cuts:
					hit = hit or (c.origin - Vector3(xf.origin.x, xf.origin.y, c.origin.z)).length() < 0.001
				_check(hit, "%s: '%s' w %s bez materiału przekroju" % [name, key, xf.origin])
			# słupy (wysokie, wąskie skrzynki muru) nie stoją w pasie gry
			if key == "col" and sz.y > 4.0 and sz.x <= Building3D.COL + 0.001 and sz.z <= Building3D.COL + 0.001:
				_check(xf.origin.z - sz.z * 0.5 >= Level3D.DEPTH_FRONT or xf.origin.z + sz.z * 0.5 <= -1.0, "%s: słup w pasie gry (z %.2f)" % [name, xf.origin.z])
	_check(slab, "%s: brak płyty stropodachu 0,25 m na górze kafla dachu" % name)
	var walls := 0
	for xf: Transform3D in p["wall"]:
		var sz := xf.basis.get_scale()
		walls += int(absf(sz.x - Building3D.WALL) < 0.001 and sz.y > 1.0)
	_check(walls >= 4, "%s: za mało odcinków ścian szczytowych 0,4 m (%d)" % [name, walls])
	# ściana tylna dochodzi do ściany szczytowej także za bramą, drzwiami i oknem (do 1.7.1150 w rogu budynku była szpara 0,9 m)
	for o: Dictionary in b["open"]:
		var side := float(int(o["side"]))
		var xi := (float(c0) * T if side < 0.0 else float(c1 + 1) * T) - side * Building3D.WALL
		for r in range(int(o["rt"]), int(o["rb"]) + 1):
			for d: float in [0.02, T - Building3D.WALL - 0.02]:
				var at := Vector3(xi - side * d, -(float(r) + 0.5) * T, -Level3D.DEPTH_BACK + 0.1)
				_check((p["back"] as Array).any(func(xf: Transform3D) -> bool: return _box_aabb(xf).has_point(at)), "%s: szpara w ścianie tylnej za otworem „%s” (wiersz %d)" % [name, o["kind"], r])
	_check(not (p["cut"] as Array).is_empty(), "%s: brak przekroju budynku" % name)
	# skrzydła drzwi i bram: w obrysie budynku (z od lica ściany tylnej do przekroju), bez przenikania pilastrów, cokołu, ościeżnic, muru i okien;
	# pilastry i słupy nie wchodzą w okna (przegląd budynków 2026-11-17: skrzydło w pilastrze, brama hali 0,5 m za ścianą tylną)
	var leaves: Array = p["leaf"]
	_check(not leaves.is_empty() or want.is_empty(), "%s: brak skrzydeł drzwi" % name)
	for xf: Transform3D in leaves:
		var a := _box_aabb(xf)
		_check(a.position.z >= -Level3D.DEPTH_BACK - 0.001 and a.end.z <= zc - Building3D.COL + 0.001, "%s: skrzydło poza obrysem budynku (z %.2f–%.2f)" % [name, a.position.z, a.end.z])
	for pr: Array in [["leaf", "col"], ["leaf", "plinth"], ["leaf", "steel"], ["leaf", "wall"], ["leaf", "glass"], ["col", "glass"], ["col", "steel"], ["leaf", "cutcol"], ["cutcol", "glass"], ["cutcol", "steel"]]:
		for xa: Transform3D in p[pr[0]]:
			for xb: Transform3D in p[pr[1]]:
				var i := _box_aabb(xa).intersection(_box_aabb(xb))
				_check(i.size.x <= 0.003 or i.size.y <= 0.003 or i.size.z <= 0.003, "%s: '%s' przenika '%s' (%s)" % [name, pr[0], pr[1], i])
	# słupy przy ścianie tylnej zasłaniają tło: za nimi bez dekali (napis ucięty słupem, przegląd budynków 2026-11-17), wnęka w murze
	# budynku z materiałem jego ściany, nie z cegły (betonowy posterunek 1.3)
	# (dekal tylko wtedy, gdy słup wchodzi w jego środek — przy znaczeniu całych kafli znikały prawie wszystkie napisy w halach)
	Shell3D.bld_col_spans.clear()
	Building3D.mark_col_spans(b, rows)
	var tall := 0
	var free := 0
	var rm := (r0 + r1) / 2
	for xf: Transform3D in p["col"]:
		var sz := xf.basis.get_scale()
		if sz.y < 1.5 * T or xf.origin.x <= float(c0 + 1) * T or xf.origin.x >= float(c1) * T or xf.origin.z > 0.0:      # cokół maszyny ma kafel i nic nad sobą nie zasłania
			continue
		tall += 1
		var k := Vector2i(roundi(xf.origin.x / T) - 1, rm)     # dekal na dwa kafle, którego środek wypada na słupie
		_check(Decal3D._decal_hidden(k, 2, 1, "b"), "%s: dekal tła za słupem w %s" % [name, k])
	for c in range(c0 + 1, c1):
		free += int(not Decal3D._decal_hidden(Vector2i(c, rm), 1, 1, "b"))
	_check(tall == 0 or Shell3D.bld_col_spans.size() == tall, "%s: słupy przy ścianie tylnej poza bld_col_spans (%d z %d)" % [name, Shell3D.bld_col_spans.size(), tall])
	_check(free * 2 >= c1 - c0 - 1, "%s: za słupami zablokowana większość tła dla dekali (wolnych %d z %d kafli)" % [name, free, c1 - c0 - 1])
	var wm: Variant = Niches3D._building_wall({"c0": cm, "c1": cm + 1, "r0": r0 + 1, "r1": r1 - 1})
	_check(wm != null, "%s: wnęka w budynku bez materiału ściany budynku" % name)
	_check_door_fit(rows, name, b)

## Drzwi do wyważenia w budynku 3D (uwaga z gry 2026-11-23, posterunek 1.3): otwór w murze to dokładnie światło ościeżnicy — mur zaczyna się
## nad nim na spodzie nadproża (bez pasa otworu nad ościeżnicą), w otworze nie ma stalowej ościeżnicy otworu ani muru, skrzydło sięga
## nadproża; w kolumnie wejścia nie stoi filar „stopy ściany” (`Timber3D.wall_feet`, betonowy blok za drzwiami).
func _check_door_fit(rows: Array, name: String, b: Dictionary) -> void:
	for f: Dictionary in Timber3D.wall_feet(rows):
		_check(not Shell3D.bld_cells.has(Vector2i(int(f["c"]), int(f["r"]) - 1)), "%s: filar stopy ściany w ścianie budynku 3D (kol. %d)" % [name, int(f["c"])])
	var saved := Building3D.door_cols
	Building3D.door_cols = {}
	for o: Dictionary in b["open"]:
		if String(o["kind"]) in ["door", "gate"]:
			Building3D.door_cols[int(b["c0"]) if int(o["side"]) < 0 else int(b["c1"])] = "metal"
	var p := Building3D.parts(b, rows)
	var n := 0
	for col: int in Building3D.door_cols:
		for o: Dictionary in b["open"]:
			if (int(b["c0"]) if int(o["side"]) < 0 else int(b["c1"])) != col:
				continue
			var at := Building3D.door_at(col, int(o["rb"]))
			if at.is_empty():
				continue
			n += 1
			var hw := float(at["hw"])
			var y0 := float(at["y0"])
			var top := y0 + Building3D._door_h(y0, float(at["y1"]), String(at["kind"]))
			var xa := minf(float(at["xo"]), float(at["xi"]))
			var xb := maxf(float(at["xo"]), float(at["xi"]))
			var hole := AABB(Vector3(xa + 0.01, y0 + 0.01, -hw + 0.01), Vector3(xb - xa - 0.02, top - y0 - 0.02, 2.0 * hw - 0.02))
			var cover := 0.0                                   # mur od spodu nadproża w poprzek otworu (odcinki w z między oknami pięter)
			for xf: Transform3D in p["wall"]:
				var a := _box_aabb(xf)
				_check(not a.intersects(hole), "%s kol. %d: mur w świetle ościeżnicy (%s)" % [name, col, a])
				if absf(a.position.y - top) < 0.002 and a.position.x <= xa + 0.002 and a.end.x >= xb - 0.002:
					cover += maxf(0.0, minf(a.end.z, hw) - maxf(a.position.z, -hw))
			_check(cover >= 2.0 * hw - 0.01, "%s kol. %d: nad ościeżnicą pas otworu (mur nie zaczyna się na spodzie nadproża %.2f m)" % [name, col, top - y0])
			var jamb := AABB(Vector3(xa - 0.1, y0 + 0.01, -hw - Building3D.JAMB - 0.05), Vector3(xb - xa + 0.2, float(at["y1"]) - y0 + Building3D.JAMB + 0.1, 2.0 * (hw + Building3D.JAMB + 0.05)))
			for xf: Transform3D in p["steel"]:
				var a := _box_aabb(xf)
				_check(not a.intersects(jamb) or a.position.y >= y0 + top - y0 + Building3D.DOOR_HH - 0.01, "%s kol. %d: stalowa ościeżnica otworu przy drzwiach do wyważenia (%s)" % [name, col, a])
			var leaf := Building3D.door_leaf("metal", at)
			var lt := -INF
			for mi: MeshInstance3D in (leaf.get_node("Closed") as Node3D).find_children("*", "MeshInstance3D", true, false):
				lt = maxf(lt, mi.position.y + (mi.mesh as BoxMesh).size.y * 0.5)
			leaf.free()
			_check(absf(lt - top) < 0.002, "%s kol. %d: skrzydło nie sięga nadproża (%.2f zamiast %.2f m)" % [name, col, lt - y0, top - y0])
	_check(n > 0 or Building3D.door_cols.is_empty(), "%s: drzwi bez `door_at`" % name)
	Building3D.door_cols = saved

## Hala z blachy (`building3d.gd` "shed", hala Żyły 1.3; przegląd budynków 2026-11-17: w 3D otwarta na las, dach z bloków z czopami,
## słupy jako nogi wieży z krzyżami): ściana tylna na całej wysokości mimo wnętrza bez tła `b`, kafle `M` dachu i ścian bez bloków
## (`crate_blocks`), słupy `w` w hali bez roli wieży, bez attyki nad dachem.
func _check_shed(rows: Array, name: String, c0: int, c1: int, r0: int, r1: int) -> void:
	var b: Dictionary = {}
	for x: Dictionary in Shell3D.buildings:
		if int(x["c0"]) == c0 and int(x["r0"]) == r0:
			b = x
	if b.is_empty():
		return                                                   # brak budynku zgłasza `_check_building`
	_check(String(b["kind"]) == "shed" and bool(b.get("closed", false)), "%s: nie hala z blachy zamknięta ścianą tylną (%s)" % [name, b])
	var T := Level3D.T
	var p := Building3D.parts(b, rows)
	var area := 0.0
	for xf: Transform3D in p["back"]:
		var sz := xf.basis.get_scale()
		area += sz.x * sz.y
	var want := (float(c1 + 1 - c0) * T - 2.0 * Building3D.WALL) * (-float(r0) * T - Building3D.SLAB + float(r1) * T)
	_check(area >= want * 0.99, "%s: ściana tylna nie na całej wysokości (%.1f z %.1f m²)" % [name, area, want])
	for xf: Transform3D in p["slab"]:
		_check(_box_aabb(xf).end.y <= -float(r0) * T + 0.001, "%s: attyka nad dachem z blachy" % name)
	for g: Dictionary in Level3D.crate_blocks(rows):
		for c in range(int(g["c0"]), int(g["c1"]) + 1):
			for r in range(int(g["r0"]), int(g["r1"]) + 1):
				_check(not Shell3D.bld_cells.has(Vector2i(c, r)), "%s: blok betonowy na kaflu budynku (%d, %d)" % [name, c, r])
	var posts := 0
	for run: Dictionary in Level3D.post_runs(rows):
		if int(run["c"]) > c0 and int(run["c"]) < c1 and int(run["r0"]) > r0 and int(run["r1"]) <= r1:
			posts += 1
			_check(Level3D.frame_role(rows, run) == "", "%s: słup w kolumnie %d jako %s" % [name, int(run["c"]), Level3D.frame_role(rows, run)])
	_check(posts >= 2, "%s: %d słupów w hali" % [name, posts])

## Pudło 1×1×1 przekształcone przez `xf` (osiowe) jako AABB.
## Cokoły maszyn w hali (`Shell3D._plan_building` "plinths", `Building3D._pedestal`): bez pudła kafla (sięga 1,1 m przed oś gry i z kamery był
## czarną dziurą), wierzch i boki dokładnie na kaflach, po których chodzi symulacja, przód przed postaciami, ale za światłem latarki (jej źródło
## stoi 0,5 m przed wylotem lufy, `view3d.gd` `_sync_lights`), pas ostrzegawczy na przodzie i na obu bokach.
func _check_plinths(b: Dictionary, p: Dictionary, name: String, want: Array) -> void:
	const TORCH_Z := 0.5
	var T := Level3D.T
	_check(str(b["plinths"]) == str(want), "%s: cokoły %s zamiast %s" % [name, b["plinths"], want])
	var y1 := -float(int(b["r1"]) - 1) * T
	for w: Array in want:
		for c in range(int(w[0]), int(w[1]) + 1):
			_check(Shell3D.bld_cells.has(Vector2i(c, int(b["r1"]) - 1)), "%s: cokół kol. %d z pudłem kafla" % [name, c])
		var xa := float(int(w[0])) * T
		var xb := float(int(w[1]) + 1) * T
		var body := 0
		for xf: Transform3D in p["col"]:
			var a := _box_aabb(xf)
			if absf(a.position.x - xa) < 0.001 and absf(a.end.x - xb) < 0.001 and absf(a.end.y - y1) < 0.001:
				body += 1
				_check(a.end.z > 0.3 and a.end.z < TORCH_Z, "%s: przód cokołu %s na z %.2f — poza światłem latarki" % [name, w, a.end.z])
				_check(a.position.z < -2.0 and a.position.y < y1 - T, "%s: cokół %s nie dochodzi do ściany albo posadzki" % [name, w])
		_check(body == 1, "%s: %d brył cokołu %s" % [name, body, w])
		var tape := {"przód": 0, "lewy": 0, "prawy": 0}
		for key: String in ["dyel", "dblk"]:
			for xf: Transform3D in p[key]:
				var a := _box_aabb(xf)
				if a.end.y > y1 or a.position.y < y1 - 0.5 * T:
					continue
				tape["przód"] += int(a.position.x > xa - 0.001 and a.end.x < xb + 0.001 and a.position.z > 0.3)
				tape["lewy"] += int(absf(a.end.x - xa) < 0.001)
				tape["prawy"] += int(absf(a.position.x - xb) < 0.001)
		_check(int(tape["przód"]) >= 8 and int(tape["lewy"]) >= 4 and int(tape["prawy"]) >= 4, "%s: cokół %s bez pasa ostrzegawczego (%s)" % [name, w, tape])
	for s: Vector4 in Shell3D.bld_col_spans:                     # napisy na ścianie nad cokołem zostają
		for w: Array in want:
			_check(absf(s.x - float(int(w[0])) * T) > 0.001, "%s: cokół %s zasłania napisy na ścianie" % [name, w])

func _box_aabb(xf: Transform3D) -> AABB:
	var s := xf.basis.get_scale()
	return AABB(xf.origin - s * 0.5, s)

## Kryjówka: trzy kondygnacje bunkra w skale (`"vault"`, `buried`) jedna nad drugą. Bez ścian przekroju i fasad z kafli; płyta stropu tylko nad
## murem wiersza dachu (otwory szybów `=` wolne), nic poza ścianami szczytowymi (okap, cokół, pilastry weszłyby w skałę), słupy poza otworami
## w stropie i podłodze, wszystko za płaszczyzną przekroju i z jej materiałem, żeber `interior_ribs` w budynku nie ma.
## Meble kryjówki stawiane ręcznie (HUB_LAYOUT_PLAN.md E5, HUB_PROPS): rodzaje z hub_prop.gd FURNITURE, w kwaterach dwie prycze piętrowe
## (cztery miejsca), piecyk i stół, nic w pionie poza włazem i kanałem kablowym; właz na parterze w kolumnach pionu, kanał od włazu do
## radiostacji (R); meble nie wchodzą na znaczniki stanowisk; wnęki w danych.
func _check_hub_furniture(rows: Array) -> void:
	var consts: Dictionary = (load("res://scripts/maps/z1_hub.gd") as Script).get_script_constant_map()
	var src := FileAccess.get_file_as_string("res://scripts/hub_prop.gd")    # hub_prop.gd używa autoloadu Audio — stałą czytamy z tekstu
	var rx := RegEx.create_from_string(r"const FURNITURE := (\[[^\]]*\])")
	var mt := rx.search(src)
	var furniture: Array = str_to_var(mt.get_string(1)) if mt != null else []
	_check(furniture.has("bunk") and furniture.has("stove"), "kryjówka: hub_prop.gd FURNITURE bez pryczy i piecyka (%s)" % [furniture])
	var shaft := [21, 26]
	var bunks := 0
	var quarters := {}
	var hatch := -1
	var cables: Array = []
	var radio := String(rows[9 - 1]).find("R")
	for hp: Array in consts.get("HUB_PROPS", []):
		var kind := String(hp[0])
		var c := int(hp[1])
		var fr := int(hp[2])
		if furniture.has(kind):
			_check(c < shaft[0] or c > shaft[1], "kryjówka: mebel %s w pionie (kolumna %d)" % [kind, c])
			var mark := String(rows[fr - 1]).substr(c, 1)
			_check(mark == "b" or (mark == "v" and kind == "table"), "kryjówka: mebel %s na znaczniku '%s' (%d, %d)" % [kind, mark, c, fr - 1])     # stół stoi pod wiszącą tablicą wyników
			_check(not Level3D.is_solid_ch(mark), "kryjówka: mebel %s w ścianie (%d, %d)" % [kind, c, fr - 1])
			if fr == 14 and c <= 9:
				quarters[kind] = int(quarters.get(kind, 0)) + 1
				bunks += int(kind == "bunk")
		elif kind == "hatch":
			hatch = c
			_check(fr == 9 and c >= shaft[0] and c <= shaft[1], "kryjówka: właz poza stropem pionu (%d, %d)" % [c, fr])
		elif kind == "cables":
			cables = [c, int((hp[3] as Array)[0]), fr]
	_check(bunks * 2 >= 4, "kwatery: %d prycz piętrowych — mniej miejsc niż graczy" % bunks)
	_check(quarters.has("stove") and quarters.has("table"), "kwatery bez piecyka albo stołu (%s)" % [quarters])
	_check(hatch >= 0, "kryjówka: brak włazu w stropie pionu")
	_check(cables.size() == 3 and int(cables[0]) == hatch and absi(int(cables[1]) - radio) <= 1 and int(cables[2]) == 9,
		"kryjówka: kanał kablowy nie biegnie od włazu (%d) do radiostacji (%d): %s" % [hatch, radio, cables])
	_check(not (consts.get("NICHES", []) as Array).is_empty(), "kryjówka: brak wnęk")

func _check_vault(rows: Array) -> void:
	_check(Shell3D.buildings.size() == 2, "kryjówka: %d budynków 3D zamiast 2 (parter i piwnica)" % Shell3D.buildings.size())
	_check(Shell3D.shell_walls.is_empty() and Shell3D.shell_facades.is_empty(), "kryjówka: ściany albo fasady przekroju z kafli przy budynkach 3D")
	_check(Level3D.interior_ribs(rows).is_empty(), "kryjówka: żebra z kafli w budynku 3D (%s)" % [Level3D.interior_ribs(rows)])
	for b: Dictionary in Shell3D.buildings:
		_check_vault_one(rows, b, "kryjówka %d–%d r%d" % [int(b["c0"]), int(b["c1"]), int(b["r0"])])
		# żebra stropu płytkie i kończą się przed przekrojem (1.7.932): pełne (1,06 m) stały przed ścianą rzędem czarnych końców jak zęby piły
		var rib: Array = b.get("ribs", [])
		var ribs := 0
		for xf: Transform3D in Building3D.parts(b, rows)["beam"]:
			var sz := xf.basis.get_scale()
			if rib.size() == 3 and is_equal_approx(sz.x, float(rib[0])):
				ribs += 1
				_check(sz.y < 0.5 and xf.origin.z + sz.z * 0.5 < Shell3D.SHELL_Z - 0.4, "kryjówka: żebro x %.2f — wysokość %.2f m, koniec z %.2f" % [xf.origin.x, sz.y, xf.origin.z + sz.z * 0.5])
		_check(ribs > 20, "kryjówka: %d żeber stropu" % ribs)
		# mur z rzędów pudeł bez fazy krawędzi: faza na styku rzędów dawała ciemny rowek co kafel
		var root := Node3D.new()
		Building3D.build_one(root, b, rows)
		var back := root.get_node_or_null("back") as MeshInstance3D
		var boxes := (Building3D.parts(b, rows)["back"] as Array).size()
		_check(back != null and (back.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() == 36 * boxes, "kryjówka: ceglana ściana tylna ze ściętymi krawędziami rzędów")
		root.free()
	var hub: Dictionary = (load("res://scripts/maps/z1_hub.gd") as Script).get_script_constant_map()
	for it: Dictionary in Front3D.layout([(hub["FRONT"] as Array)[0]], hub["FRONT_SKIP"], false, Front3D.blocked_x(hub["FRONT"], rows)):
		var c := floori(float(it["x"]) / Level3D.T)
		_check(c != 7 and (c < 45 or c > 51), "kryjówka: %s w kolumnie %d zasłania tabliczkę szafek albo napis strefy wyjścia" % [it.get("type", "element"), c])

## Jeden bunkier w skale (`"vault"`): bez otworów, wszystko między ścianami szczytowymi i za przekrojem, strop bez płyty nad otworami,
## słupy tylko w osiach `bays` i nie nad otworem podłogi (kafel podłogi musi być lity — także woda `~` w basenie B1).
func _check_vault_one(rows: Array, b: Dictionary, tag: String) -> void:
	var T := Level3D.T
	var zc := Shell3D.SHELL_Z
	_check(String(b["kind"]) == "vault" and (b["open"] as Array).is_empty(), "%s: typ %s, otwory %s" % [tag, b["kind"], b["open"]])
	var x0 := float(int(b["c0"])) * T
	var x1 := float(int(b["c1"]) + 1) * T
	var p := Building3D.parts(b, rows)
	var slabs := 0
	for key: String in p:
		for xf: Transform3D in p[key]:
			var sz := xf.basis.get_scale()
			var xa := xf.origin.x - sz.x * 0.5
			var xb := xf.origin.x + sz.x * 0.5
			_check(xa >= x0 - 0.001 and xb <= x1 + 0.001, "%s: '%s' poza ścianami (x %.2f–%.2f)" % [tag, key, xa, xb])
			_check(xf.origin.z + sz.z * 0.5 <= zc + Building3D.CUT + 0.001, "%s: '%s' przed przekrojem" % [tag, key])
			if key in ["slab", "beam", "col", "cutcol"]:
				for c in range(int(floorf((xa + 0.001) / T)), int(ceilf((xb - 0.001) / T))):
					var top := not Level3D._ch(rows, c, int(b["r0"])) in Shell3D.WALL_CH and xf.origin.y > -float(int(b["r0"]) + 1) * T
					_check(not top, "%s: '%s' nad otworem stropu w kolumnie %d" % [tag, key, c])
					if key in ["col", "cutcol"] and sz.y > 4.0:
						_check(Level3D._ch(rows, c, int(b["r1"])) in Shell3D.WALL_CH + "~", "%s: słup nad otworem podłogi w kolumnie %d" % [tag, c])
			slabs += int(key == "slab")
	var shafts := false
	for c in range(int(b["c0"]), int(b["c1"]) + 1):
		shafts = shafts or not Level3D._ch(rows, c, int(b["r0"])) in Shell3D.WALL_CH
	_check(slabs >= (2 if shafts else 1), "%s: płyta stropu (%d kawałków, szyby: %s)" % [tag, slabs, shafts])
	_check(not (p["cut"] as Array).is_empty() and not (p["col"] as Array).is_empty(), "%s: brak przekroju albo słupów" % tag)
	# słupy tylko na granicach pomieszczeń z klucza "bays" (HUB_LAYOUT_PLAN.md), nie co Building3D.BAY
	var bays: Array = b.get("bays", [])
	_check(not bays.is_empty(), "%s: brak klucza bays" % tag)
	for xf: Transform3D in p["col"]:
		var on_bay := false
		for bc in bays:
			on_bay = on_bay or absf(xf.origin.x - float(int(bc)) * T) < 0.01
		_check(on_bay, "%s: słup x %.2f poza granicą pomieszczenia %s" % [tag, xf.origin.x, bays])

func _check_local_fade() -> void:
	var T := Level3D.T
	var rows: Array = []
	for r in 40:
		var line := ""
		for c in 120:
			var open := r < 26 or (r >= 27 and r <= 29 and c >= 40 and c <= 44)
			line += "." if open else "#"
		rows.append(line)
	var root := Node3D.new()
	get_root().add_child(root)
	Front3D.build(root, [{"set": "forest", "c0": 2, "c1": 110, "r0": 0, "r1": 26}], [], false, rows)
	var vis_at := func(c: int) -> float:
		return Front3D._gvis[c + Front3D.GMASK_PAD]
	var cx := 42.5 * T
	Front3D.set_camera_y(-26.0 * T + 5.3, cx, 20.2, 1.0)        # gracz na powierzchni
	_check(vis_at.call(42) == 1.0 and vis_at.call(60) == 1.0, "miejscowe: nad powierzchnią płyta zgaszona")
	Front3D.set_camera_y(-30.0 * T + 5.3, cx, 20.2, 1.0)        # gracz na dnie piwniczki (kamera ok. 0,06 m nad wierzchem)
	_check(vis_at.call(42) == 0.0 and vis_at.call(60) == 1.0, "miejscowe: kamera na wysokości gruntu — płyta nad piwniczką widoczna albo nad litym gruntem zgaszona")
	Front3D.set_camera_y(-26.0 * T - 1.0, cx, 20.2, 1.0)        # kamera metr pod wierzchem: płytę widać od spodu — gaśnie cała
	_check(vis_at.call(42) == 0.0 and vis_at.call(60) == 0.0 and vis_at.call(20) == 0.0, "miejscowe: kamera pod wierzchem — płyta widoczna od spodu")
	Front3D.set_camera_y(-28.0 * T + 5.3, cx, 20.2, 1.0)        # gracz dwa kafle pod powierzchnią
	var hid := 0
	for c in range(30, 60):
		if vis_at.call(c) < 0.5:
			hid += 1
	_check(vis_at.call(42) == 0.0 and vis_at.call(40) == 0.0 and vis_at.call(44) == 0.0, "miejscowe: płyta nad piwniczką nie gaśnie (%.2f %.2f %.2f)" % [vis_at.call(40), vis_at.call(42), vis_at.call(44)])
	_check(vis_at.call(52) == 1.0 and vis_at.call(58) == 1.0 and vis_at.call(30) == 1.0, "miejscowe: płyta nad litym gruntem gaśnie (%.2f %.2f %.2f)" % [vis_at.call(30), vis_at.call(52), vis_at.call(58)])
	_check(hid <= 10, "miejscowe: zgaszonych %d kolumn przy piwniczce o szerokości 5" % hid)
	var plate := root.get_node("FrontGround_plate_%d" % 56) as MeshInstance3D
	var over := root.get_node("FrontGround_plate_%d" % 42) as MeshInstance3D
	_check(plate.visible and plate.transparency == 0.0 and not over.visible, "miejscowe: węzły płyty nie idą za maską kolumn")
	Front3D.build(root, [], [], false)
	root.queue_free()


## Łatka zawału (COLLAPSE_LOAD_PLAN.md E2): dołek w kolumnach 60–66 (wiersze 26–29) zasypany w wierszach „po zawale”. Tryb 1 buduje całość
## z wierszy sprzed zawału, a płyty, runo i kępki kolumn okna kładzie do węzła wersji „przed”; tryb 2 — tylko okno z wierszy po zawale.
## Wspólna część nie ma niczego w oknie, obie wersje mają te same kawałki płyty, a podłoże obu wersji gaśnie pod powierzchnią.
## Runo na bryle (`Forest3D.build_undergrowth`): to samo dla kafli w oknie (`Forest3D.patch_hit`).
func _check_collapse_patch() -> void:
	var T := Level3D.T
	var mk := func(pit: bool) -> Array:
		var out: Array = []
		for r in 40:
			var line := ""
			for c in 120:
				var open := r < 26 or (pit and r <= 29 and c >= 60 and c <= 66)
				line += "." if open else "#"
			out.append(line)
		return out
	var before: Array = mk.call(true)
	var after: Array = mk.call(false)
	var front := [{"set": "forest", "c0": 2, "c1": 110, "r0": 0, "r1": 26}]
	var ref := Node3D.new()                              # zwykła budowa z wierszy sprzed zawału: wspólne + „przed” mają dać to samo
	get_root().add_child(ref)
	Front3D.build(ref, front, [], false, before)
	var ground_of := func(nodes: Array) -> Array:       # [nazwy węzłów podłoża, początki egzemplarzy runa i kępek] — posortowane
		var names: Array = []
		var pts: Array = []
		for c in nodes:
			if not String(c.name).begins_with("FrontGround_"):
				continue
			if not String(c.name) in names:
				names.append(String(c.name))
			if c is MultiMeshInstance3D:
				for x: Transform3D in Forest3D.multimesh_xforms((c as MultiMeshInstance3D).multimesh):
					pts.append(x.origin)
		names.sort()
		pts.sort()
		return [names, pts]
	var want: Array = ground_of.call(ref.get_children())
	ref.queue_free()
	var shared := Node3D.new()
	var vb := Node3D.new()
	var va := Node3D.new()
	get_root().add_child(shared)
	shared.add_child(vb)
	shared.add_child(va)
	Front3D.patch_mode = 1
	Front3D.patch_parent = vb
	Front3D.patch_rows = after
	Front3D.build(shared, front, [], false, before)
	var st_b := Front3D.world_state()
	Front3D.patch_mode = 2
	Front3D.patch_parent = va
	Front3D.build(va, front, [], false, after)
	var st_a := Front3D.world_state()
	Front3D.patch_mode = 0
	Front3D.patch_parent = null
	Front3D.patch_rows = []
	var cols: Array = Front3D.patch_cols.keys()
	cols.sort()
	_check(cols == range(60, 67), "łatka zawału: okno podłoża %s zamiast kolumn 60–66" % str(cols))
	var plates := func(n: Node) -> Array:
		var out: Array = []
		for c in n.get_children():
			if String(c.name).begins_with("FrontGround_plate_"):
				out.append(c.get_meta("gc"))
		out.sort()
		return out
	var in_win := func(gc: Vector2i) -> bool: return gc.y >= 59 and gc.x <= 67
	_check((plates.call(shared) as Array).filter(in_win).is_empty() and not (plates.call(shared) as Array).is_empty(), "łatka zawału: płyta okna we wspólnej części")
	_check(plates.call(vb) == plates.call(va) and (plates.call(vb) as Array).size() == 5 and (plates.call(vb) as Array).all(in_win),
		"łatka zawału: kawałki płyty wersji przed %s i po %s (5 kawałków kolumn 58–67)" % [str(plates.call(vb)), str(plates.call(va))])
	var top := func(n: Node, c0: int) -> float:
		var p := n.get_node_or_null("FrontGround_plate_%d" % c0) as MeshInstance3D
		return p.mesh.get_aabb().end.y if p != null else NAN
	_check(top.call(vb, 62) < -27.0 * T and absf(top.call(va, 62) + 26.0 * T) < 0.35, "łatka zawału: płyta kolumn 62–63 przed %.2f m, po %.2f m (grunt %.2f m)" % [top.call(vb, 62), top.call(va, 62), -26.0 * T])
	var inst := func(n: Node) -> Vector2i:          # [w oknie, poza oknem] egzemplarzy runa i kępek
		var out := Vector2i.ZERO
		for c in n.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null or not String(c.name).begins_with("FrontGround_"):
				continue
			for x: Transform3D in Forest3D.multimesh_xforms(mmi.multimesh):
				var cc := floori(x.origin.x / T)
				if cc >= 60 and cc <= 66:
					out.x += 1
				elif cc < 58 or cc > 68:
					out.y += 1
		return out
	var i_s: Vector2i = inst.call(shared)
	var i_b: Vector2i = inst.call(vb)
	var i_a: Vector2i = inst.call(va)
	_check(i_s.x == 0 and i_s.y > 1000 and i_b.y == 0 and i_a.x > 50 and i_a.y == 0,
		"łatka zawału: runo i kępki w oknie / poza nim — wspólne %s, przed %s, po %s" % [str(i_s), str(i_b), str(i_a)])
	var got: Array = ground_of.call(shared.get_children() + vb.get_children())
	var same_names: bool = got[0] == want[0]
	var same_pts: bool = got[1] == want[1]
	_check(same_names and same_pts, "łatka zawału: wspólne + „przed” inne niż zwykła budowa (węzły %d / %d, egzemplarze %d / %d)" % [got[0].size(), want[0].size(), got[1].size(), want[1].size()])
	var gb: Array = st_b["gchunks"]
	var ga: Array = st_a["gchunks"]
	_check(gb.size() == ga.size() and gb.size() > 20, "łatka zawału: kawałki płyty do wygaszania przed %d, po %d" % [gb.size(), ga.size()])
	Front3D.use_world_state(st_a)
	Front3D.set_camera_y(-26.0 * T + 1.0, NAN, 20.2, 1.0)        # kamera pod powierzchnią: gaśnie podłoże obu wersji
	var shown := 0
	for n in shared.get_children() + vb.get_children() + va.get_children():
		if String(n.name).begins_with("FrontGround") and (n as Node3D).visible and not n.has_meta("gmask"):
			shown += 1
	_check(shown == 0, "łatka zawału: pod powierzchnią %d węzłów podłoża widocznych" % shown)
	Front3D.set_camera_y(-26.0 * T + 5.3, NAN, 20.2, 1.0)
	# runo na bryle: kafle okna osobno (tryb 1), łatka tylko w oknie (tryb 2)
	var ub := Node3D.new()
	var ua := Node3D.new()
	shared.add_child(ub)
	shared.add_child(ua)
	Forest3D.patch_cols = Forest3D.patch_window(before, after)
	Forest3D.patch_mode = 1
	Forest3D.patch_parent = ub
	Forest3D.build_undergrowth(shared, before)
	Forest3D.patch_mode = 2
	Forest3D.patch_parent = ua
	Forest3D.build_undergrowth(ua, after)
	Forest3D.patch_mode = 0
	Forest3D.patch_parent = null
	Forest3D.patch_cols = {}
	var ug := func(n: Node) -> Vector3i:          # [w oknie na dnie dołka, w oknie na wierzchu, poza oknem]
		var out := Vector3i.ZERO
		for c in n.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null or not String(c.name).begins_with("Undergrowth_"):
				continue
			for x: Transform3D in Forest3D.multimesh_xforms(mmi.multimesh):
				var cc := floori(x.origin.x / T)
				if cc >= 60 and cc <= 66:
					if x.origin.y < -27.0 * T:
						out.x += 1
					else:
						out.y += 1
				else:
					out.z += 1
		return out
	var u_s: Vector3i = ug.call(shared)
	var u_b: Vector3i = ug.call(ub)
	var u_a: Vector3i = ug.call(ua)
	_check(u_s.x == 0 and u_s.y == 0 and u_s.z > 300 and u_b.x > 20 and u_b.y == 0 and u_b.z == 0 and u_a.x == 0 and u_a.y > 20 and u_a.z == 0,
		"łatka zawału: runo na bryle [dno dołka, wierzch, poza oknem] — wspólne %s, przed %s, po %s" % [str(u_s), str(u_b), str(u_a)])
	Front3D.build(shared, [], [], false)
	shared.queue_free()


## Podłoże na mapie: przy bryle (z = DEPTH_FRONT) w całej kolumnie nie wyżej niż wierzch jej gruntu w pasie wpisu otwartego (pierwszy lity
## kafel pod stropem pasa) i równo z gruntem od r1 w dół (najwyżej 8 wierszy) — dołek przed szybem ma pionowe ściany równo z bokami bryły,
## bez opadania nad sąsiednią kolumną; nie wchodzi w przekrój obok.
func _check_map_ground(map_id: String, rows: Array, front: Array, items: Array) -> void:
	Front3D.prepare_ground(front, rows, items)
	var T := Level3D.T
	var cols: int = (rows[0] as String).length()
	for e: Dictionary in front:
		if not bool((Front3D.SETS[e["set"]] as Dictionary).get("open", false)):
			continue
		for c in range(int(e["c0"]), int(e["c1"]) + 1):
			var cc := clampi(c, 0, cols - 1)
			var top := int(e["r0"]) + 1
			while top < rows.size() and not Level3D.is_solid_ch(Level3D._ch(rows, cc, top)) \
					and not (top >= int(e["r1"]) and Front3D.ground_stop(Level3D._ch(rows, cc, top))):   # właz z desek w wierszu gruntu = podłoga
				top += 1
			top = mini(top, int(e["r1"]) + 8)
			var r := int(e["r1"])
			while r < mini(int(e["r1"]) + 8, rows.size() - 1) and not Front3D.ground_stop(Level3D._ch(rows, cc, r)):
				r += 1                                       # szyb głębszy niż r1 + 8: dołek kończy się na tej głębokości (kamera jest już pod powierzchnią, `SURF_FADE`)
			for fx in [0.02, 0.5, 0.98]:
				var y := Front3D.ground_y((float(c) + fx) * T, Level3D.DEPTH_FRONT)
				if y > -INF:
					_check(y <= -float(top) * T + 0.001, "%s kolumna %d: podłoże %.2f m nad gruntem kolumny" % [map_id, c, y + float(top) * T])
					y -= Forest3D.hill_h((float(c) + fx) * T, 0.0, true)          # płyta pod pagórkiem przed schodkami (`_check_hills`)
					_check(absf(y + float(r) * T) < 0.001, "%s kolumna %d: podłoże %.2f m od gruntu kolumny od r1" % [map_id, c, y + float(r) * T])
					if Level3D._ch(rows, cc, int(e["r1"])) == "-":   # właz z desek: płyta na powierzchni, nie w sztolni pod nim (1.1, 2026-11-10)
						_check(absf(y + float(int(e["r1"])) * T) < 0.001, "%s kolumna %d: podłoże zjeżdża pod właz z desek (%.2f m)" % [map_id, c, y])
		for o: Dictionary in front:
			if bool(o.get("shell", false)) and absi(int(o["r1"]) - int(e["r1"])) <= 4:
				for x in [float(o["c0"]) * T + 0.3, float(int(o["c1"]) + 1) * T - 0.3]:
					_check(Front3D.ground_y(x, 3.0) == -INF, "%s: podłoże lasu wchodzi w przekrój %s (x %.1f)" % [map_id, o["set"], x])
					# budynek na powierzchni: przed płytą podłogi przekroju grunt biegnie dalej (od SHELL_Z), na wysokości podłogi
					# (przy brzegu może opadać jak podłoże przy szybie obok — na środku budynku leży na wysokości podłogi)
					if absi(int(o["r1"]) - int(e["r1"])) <= 1:
						var yb := Front3D.ground_y(x, Shell3D.SHELL_Z)
						var ym := Front3D.ground_y((float(o["c0"]) + float(o["c1"]) + 1.0) * 0.5 * T, Shell3D.SHELL_Z + 0.5)
						_check(yb > -INF and yb <= -float(o["r1"]) * T + 0.01 and absf(ym + float(o["r1"]) * T) < 0.01,
								"%s: brak gruntu przed przekrojem %s (x %.1f, y %.2f, środek %.2f)" % [map_id, o["set"], x, yb, ym])
	# pnie i kępy: tylko na równym podłożu (nie na zboczu dołka przed szybem i rampą) i poza pominięciami wpisu (jaskinia, wieża, budynek)
	Shell3D.set_shells(front, rows)
	var root := Node3D.new()
	get_root().add_child(root)
	Front3D.build(root, front, [], false, rows)
	var fr := root.get_node_or_null("Front")
	var n := 0
	if fr != null:
		for c in fr.get_children():
			var mi := c as MeshInstance3D
			var yw: Variant = mi.get_instance_shader_parameter("ywin") if mi != null else null
			if not (yw is Vector2) or (yw as Vector2).y < 1e5 or (yw as Vector2).x < -1e5:
				continue                                         # nie stoi na podłożu lasu (gałąź, rury)
			n += 1
			var x := mi.position.x
			_check(Front3D.level_at(x), "%s %s: stoi na nierównym podłożu (x %.1f)" % [map_id, mi.name, x])
			for e: Dictionary in front:
				for sk: Array in (e.get("skip", []) as Array):
					_check(x < float(sk[0]) * T or x > float(int(sk[1]) + 1) * T, "%s %s: pień w pominięciu %s (x %.1f)" % [map_id, mi.name, sk, x])
	if front.any(func(e: Dictionary) -> bool: return bool((Front3D.SETS[e["set"]] as Dictionary).get("open", false))):
		_check(n > 0, "%s: las bez elementów na podłożu" % map_id)
	# podłoga tuneli i sal pod ziemią przed płytą przekroju: od SHELL_Z, płaska, nie wyżej niż najwyższa podłoga przekroju
	# od 1.7.652 tylko pasy z budynkiem (`station`): w tunelach i kopalniach (`shallow_band`) przed płaszczyzną gry nic, także tej podłogi
	var tun: Array = front.filter(func(e: Dictionary) -> bool: return bool(e.get("shell", false)) and String(e["set"]) != "bunker" and not Shell3D.shallow_band(e) and not Front3D._on_surface.has(e) and not _stacked(e, front))
	var floors: Array = root.get_children().filter(func(c: Node) -> bool: return String(c.name).begins_with("FrontFloor"))
	if tun.is_empty():
		_check(floors.is_empty(), "%s: podłoga przed przekrojem w podziemiach bez pierwszego planu" % map_id)
	else:
		var ytop := -INF
		for e: Dictionary in tun:
			ytop = maxf(ytop, -float(e["r1"]) * T)
		_check(not floors.is_empty(), "%s: brak podłogi tunelu przed przekrojem" % map_id)
		for c: Node in floors:
			var bb := ((c as MeshInstance3D).mesh as ArrayMesh).get_aabb()
			_check(bb.position.z >= Shell3D.SHELL_Z - 0.05 and bb.end.z >= float(Front3D.GROUND_Z[Front3D.GROUND_Z.size() - 1]) - 0.01 and bb.end.y <= ytop + 0.01,
					"%s: podłoga tunelu z %.2f..%.2f, wierzch %.2f (podłoga %.2f)" % [map_id, bb.position.z, bb.end.z, bb.end.y, ytop])
			# skała albo beton, nie grunt z trawą (UNDERGROUND_PLAN.md D2, od 1.7.622)
			var fm := (c as MeshInstance3D).material_override
			var tex := (fm as StandardMaterial3D).albedo_texture if fm is StandardMaterial3D else null
			_check(fm == RockMat3D.rock_material() or (tex != null and not tex.resource_path.contains("terrain")), "%s: podłoga tunelu przed przekrojem z gruntu" % map_id)
	root.queue_free()
	Front3D.prepare_ground([], rows, [])


## Torowisko drezyny w strefie przekroju (`Shell3D.in_trench`): płyta leży na wysokości dna koryta (pełna płyta zasłoniłaby szyny i koła),
## więc element nad torowiskiem stoi na podsypce — dolna granica `ywin` o `TRENCH_D` niżej niż obok torowiska. Wpis `station` (tunele od 1.7.652 bez pierwszego planu).
func _check_trench() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var T := Level3D.T
	Shell3D.rail_trench = {"row": 10, "c0": 0, "c1": 60}
	Front3D.build(root, [{"set": "station", "c0": 0, "c1": 120, "r0": 2, "r1": 10, "shell": true}], [], false)
	Shell3D.rail_trench = {}
	var fr := root.get_node_or_null("Front")
	var seen := [0, 0]
	if fr != null:
		for c in fr.get_children():
			var mi := c as MeshInstance3D
			var yw: Variant = mi.get_instance_shader_parameter("ywin")
			if not (yw is Vector2):
				continue
			var inside := int(floorf(mi.position.x / T)) <= 60
			var want := -10.0 * T - (Level3D.TRENCH_D if inside else 0.0)
			_check(absf((yw as Vector2).x - want) < 0.001, "%s x %.1f: podstawa %.3f m zamiast %.3f (%s torowiska)" % [mi.name, mi.position.x, (yw as Vector2).x, want, "nad dnem" if inside else "obok"])
			seen[0 if inside else 1] += 1
	_check(seen[0] > 0 and seen[1] > 0, "torowisko: brak elementów nad torowiskiem albo obok (%d / %d)" % seen)
	root.queue_free()

## Grafiti po polsku (przegląd spójności 2026-11-19, punkt 5): napisy mają warianty `_pl` brane przy języku `pl`, „PATROL 7” i „'87” nie;
## dekale kryjówki zbudowane po polsku mają polskie napisy, a zmiana języka (`relocalize_decals`) podmienia je na angielskie i z powrotem.
func _check_graffiti_pl() -> void:
	var texts := ["g_dont_listen", "g_they_hear", "g_silence", "g_no_exit", "g_help", "g_run"]
	for nm: String in texts:
		_check(Decal3D.decal_path(nm, "pl") == Decal3D.DECAL_DIR + nm + "_pl.png" and Decal3D.decal_path(nm, "en") == Decal3D.DECAL_DIR + nm + ".png", "%s: brak polskiego wariantu napisu" % nm)
	for nm: String in ["g_patrol7", "g_47", "g_eye"]:
		_check(Decal3D.decal_path(nm, "pl") == Decal3D.DECAL_DIR + nm + ".png", "%s: wariant polski bez napisu do tłumaczenia" % nm)
	var loc0 := TranslationServer.get_locale()
	TranslationServer.set_locale("pl")
	var root := Node3D.new()
	get_root().add_child(root)
	var rows: Array = (load("res://scripts/maps/z1_m2.gd") as Script).get_script_constant_map()["MAP"]
	Decal3D.build_decals(root, rows)
	var n := 0
	for c in root.get_children():
		var nm := String(c.name).trim_prefix("Decals_")
		if nm in texts:
			n += 1
			var mat := (c as MultiMeshInstance3D).material_override as StandardMaterial3D
			_check(mat.albedo_texture.resource_path.ends_with("_pl.png"), "%s: po polsku angielski napis" % nm)
			TranslationServer.set_locale("en")
			Decal3D.relocalize_decals()
			_check(not mat.albedo_texture.resource_path.ends_with("_pl.png"), "%s: po zmianie na angielski dalej polski napis" % nm)
			TranslationServer.set_locale("pl")
			Decal3D.relocalize_decals()
			_check(mat.albedo_texture.resource_path.ends_with("_pl.png"), "%s: po powrocie do polskiego angielski napis" % nm)
	_check(n >= 2, "1.2: %d napisów grafiti do sprawdzenia" % n)
	TranslationServer.set_locale(loc0)
	root.queue_free()

## Ślady odbite lustrzanie (ujemna skala x w `MultiMesh`): kwadrat `Decal3D.decal_quad` ma dla obu znaków skali dokładnie jedną ściankę
## zwróconą do kamery, z normalną +Z. Zwykły QuadMesh po odbiciu nie ma żadnej — tak do 1.7.900 znikała ok. 1/3 śladów.
func _check_mirrored_decals() -> void:
	var plain := QuadMesh.new()
	plain.size = Vector2.ONE
	var old := plain.get_mesh_arrays()
	var arr := Decal3D.decal_quad().surface_get_arrays(0)
	_check(is_equal_approx(_front_area(old, 1.0), 1.0) and is_zero_approx(_front_area(old, -1.0)), "QuadMesh: odbity ma mieć tył do kamery (założenie testu)")
	for sx: float in [1.0, -1.0]:
		_check(is_equal_approx(_front_area(arr, sx), 1.0), "ślad przy skali x %.0f: do kamery zwrócone %.2f m² zamiast 1" % [sx, _front_area(arr, sx)])
	for n: Vector3 in arr[Mesh.ARRAY_NORMAL]:
		_check(n.distance_to(Vector3.BACK) < 0.001, "ślad: normalna %s zamiast +Z" % n)

## Pole (m²) ścianek zwróconych do kamery (+Z) po przeskalowaniu x przez `sx`: przód w Godocie ma wierzchołki zgodnie z ruchem wskazówek zegara.
func _front_area(arr: Array, sx: float) -> float:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var s := Vector3(sx, 1.0, 1.0)
	var out := 0.0
	for t in range(0, idx.size(), 3):
		out += maxf(-(v[idx[t + 1]] * s - v[idx[t]] * s).cross(v[idx[t + 2]] * s - v[idx[t]] * s).z * 0.5, 0.0)
	return out

## Strumień 1.1 (przegląd spójności, pkt 6): przy bryle woda ma szerokość niecki, mokry brzeg ma stałą szerokość w metrach (bez wachlarza
## błota 3,9 m z każdej strony), wstęga zostaje na warstwie lasu, a kontra księżyca (`MoonRim`) nie daje odbić (przepalona plama w nurcie).
func _check_stream() -> void:
	var c1: Dictionary = (load("res://scripts/maps/z1_m1.gd") as Script).get_script_constant_map()
	var rows: Array = Level3D.sky_edges(c1["MAP"])
	Liquid3D.set_streams(c1["STREAMS"])
	var st: Dictionary = Liquid3D.streams[0]
	var hw_b := Liquid3D.pool_hw(st, -Level3D.DEPTH_BACK)
	_check(is_equal_approx(Liquid3D.stream_hw(st, Level3D.DEPTH_BACK), hw_b), "strumień 1.1: przy bryle szerokość %.2f zamiast niecki %.2f" % [Liquid3D.stream_hw(st, Level3D.DEPTH_BACK), hw_b])
	var root := Node3D.new()
	get_root().add_child(root)
	Liquid3D.build_streams(root, rows)
	var mi := root.get_node_or_null("Stream_0") as MeshInstance3D
	_check(mi != null, "strumień 1.1: brak wstęgi")
	if mi != null:
		_check(mi.layers & Level3D.LAYER_FOREST != 0, "strumień 1.1: wstęga poza warstwą lasu (bez kontry księżyca jak dno lasu)")
		var arr := (mi.mesh as ArrayMesh).surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var worst := 0.0
		for row in range(0, vs.size() / 9):
			var w := absf(vs[row * 9 + 8].x - vs[row * 9].x)          # 9 wierzchołków w poprzek (`across`)
			worst = maxf(worst, absf(cs[row * 9].g * w - Liquid3D.STREAM_BANK_M) - w / 255.0)   # kolor wierzchołka w 8 bitach
		_check(worst < 0.005, "strumień 1.1: mokry brzeg różni się od %.1f m o %.2f m" % [Liquid3D.STREAM_BANK_M, worst])
		var w0 := absf(vs[8].x - vs[0].x)
		_check(w0 <= 2.0 * (hw_b + Liquid3D.STREAM_BANK_M) + 0.01, "strumień 1.1: przy bryle wstęga %.1f m (wachlarz brzegu)" % w0)
		# wstęga nad dnem lasu już ~0,2 m za bryłą (do 1.7.631 schodziła pod nie na 0,8 m: pas żwiru w poprzek koryta tuż za bryłą)
		var ft := Forest3D.forest_terrain(rows)
		var under := 0.0
		for v in vs:
			if -v.z >= Level3D.DEPTH_BACK + 0.2:
				under = minf(under, v.y - Forest3D.forest_ground_y(ft, v.x, -v.z))
		_check(under >= 0.0, "strumień 1.1: wstęga %.3f m pod dnem lasu dalej niż 0,2 m za bryłą" % under)
		# pierwszy rząd równo z tyłem bryły na poziomie tafli brodu (bez nakładki na taflę i bez szczeliny), brzeg pełny już przy bryle
		var y_s := -23.0 * Level3D.T - Liquid3D.LIQUID_SINK
		var first := 0.0
		for k in 9:
			first = maxf(first, maxf(absf(vs[k].z + Level3D.DEPTH_BACK), absf(vs[k].y - y_s)))
		_check(first < 0.002, "strumień 1.1: pierwszy rząd wstęgi %.3f m od tyłu bryły / tafli brodu" % first)
		var sm := mi.material_override as ShaderMaterial
		_check(sm != null and float(sm.get_shader_parameter("bank_face")) == 1.0, "strumień 1.1: brzeg wstęgi gaśnie przy bryle (bank_face)")
		# kontra księżyca na wstędze narasta od tyłu bryły (własne `light()`): tafla brodu jej nie dostaje — bez skoku jasności nocą
		var code := (sm.shader as Shader).code if sm != null else ""
		_check(code.contains("void light()") and code.contains("v_rimk"), "strumień 1.1: wstęga z pełną kontrą księżyca od tyłu bryły (brak `light()`)")
		_check(not Liquid3D.stream_material(-0.55, 1.0).shader.code.contains("void light()"), "strumień 1.1: płycizna przed bryłą z własnym `light()`")
		# zmarszczki z szumu gradientowego na obróconych siatkach (bez pasów i „kafli” siatki wzdłuż osi)
		_check(code.contains("wgrad(") and not code.contains("vn(q) - 0.5"), "strumień 1.1: zmarszczki z wartości szumu na siatce wzdłuż osi")
		# dno lasu: przedni rząd pod wstęgą poniżej tafli brodu (krawędź nie wystaje między taflą a wstęgą)
		Forest3D.build_forest_floor(root, rows)
		var ff := root.get_node_or_null("ForestFloor") as MeshInstance3D
		var high := -INF
		var nunder := 0
		if ff != null:
			for v in (ff.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				if absf(v.z + Level3D.DEPTH_BACK) < 0.001 and absf(v.x - Liquid3D.stream_x(st, Level3D.DEPTH_BACK)) < hw_b:
					high = maxf(high, v.y - y_s)
					nunder += 1
		_check(ff != null and nunder >= 3 and high < -0.01, "strumień 1.1: przedni rząd dna lasu pod korytem %.3f m nad taflą brodu (%d węzłów)" % [high, nunder])
	var env_root := Node3D.new()
	get_root().add_child(env_root)
	Atmos3D.build_environment(env_root)
	var rim := env_root.find_child("MoonRim", true, false) as DirectionalLight3D
	_check(rim != null and rim.light_specular == 0.0, "MoonRim z odbiciem: przepalona plama w nurcie strumienia")
	Liquid3D.set_streams([])
	root.queue_free()
	env_root.queue_free()

## Koryto przed bryłą (przegląd spójności, pkt 6, od 1.7.628): strumień 1.1 płynie z niecki brodu dalej ku kamerze przez płytę podłoża —
## przy bryle szerokość i środek niecki, dalej węższy nurt; wstęga od przodu bryły do przodu płyty, nad płaską płytą; bez runa, kamieni,
## kłód i pni w wodzie i na wewnętrznym brzegu.
func _check_front_stream() -> void:
	var c1: Dictionary = (load("res://scripts/maps/z1_m1.gd") as Script).get_script_constant_map()
	var rows: Array = Level3D.sky_edges(c1["MAP"])
	var front: Array = c1["FRONT"]
	var T := Level3D.T
	Liquid3D.set_streams(c1["STREAMS"])
	Shell3D.set_shells(front, rows)
	var st: Dictionary = Liquid3D.streams[0]
	var zf := Level3D.DEPTH_FRONT
	var z_end: float = Front3D.GROUND_Z[Front3D.GROUND_Z.size() - 1]
	var hw_f := Liquid3D.pool_hw(st, zf)
	_check(is_equal_approx(Liquid3D.front_stream_hw(st, zf), hw_f) and is_equal_approx(Liquid3D.front_stream_x(st, zf), float(st["x"])),
			"koryto 1.1 przed bryłą: przy bryle %.2f m w x %.2f zamiast niecki %.2f w %.2f" % [Liquid3D.front_stream_hw(st, zf), Liquid3D.front_stream_x(st, zf), hw_f, float(st["x"])])
	var hw_far := Liquid3D.front_stream_hw(st, z_end)
	_check(hw_far >= Liquid3D.FRONT_STREAM_HW * 0.9 and hw_far <= Liquid3D.FRONT_STREAM_HW * 1.1, "koryto 1.1 przed bryłą: przy kamerze pół szerokości %.2f m" % hw_far)
	var keep := Liquid3D.STREAM_BANK_M + 0.5
	for it: Dictionary in Front3D.layout(front, c1.get("FRONT_SKIP", []), false, Front3D.blocked_x(front, rows)):
		var d := Liquid3D.front_stream_dist(float(it["x"]), float(it["z"]))
		_check(d > keep, "koryto 1.1: %s x %.1f stoi %.2f m od wody" % [it["kind"], it["x"], d])
	var root := Node3D.new()
	get_root().add_child(root)
	Front3D.build(root, front, [], false, rows)
	var mi := root.get_node_or_null("FrontGround_stream_0") as MeshInstance3D
	_check(mi != null, "koryto 1.1: brak wstęgi przed bryłą")
	if mi != null:
		_check(mi.layers & 1 != 0, "koryto 1.1: wstęga przed bryłą poza warstwą świata")
		var arr := (mi.mesh as ArrayMesh).surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var across := 11
		# przy niecce z bokami pierwszy rząd 4 cm w głąb nad taflą (inny viewport niż tafla — bez szczeliny na styku), drugi na przodzie bryły
		var lap := 0.04 if Liquid3D.pool_sides_on() else 0.0
		_check(absf(vs[0].z - (zf - lap)) < 0.001 and absf(vs[vs.size() - 1].z - z_end) < 0.001, "koryto 1.1: wstęga od z %.2f do %.2f zamiast od przodu bryły do przodu płyty" % [vs[0].z, vs[vs.size() - 1].z])
		if lap > 0.0:
			_check(absf(vs[across].z - zf) < 0.001, "koryto 1.1: drugi rząd wstęgi w z %.2f zamiast na przodzie bryły" % vs[across].z)
		var w0 := vs[across - 1].x - vs[0].x
		_check(absf(w0 - 2.0 * (hw_f + Liquid3D.STREAM_BANK_M)) < 0.01, "koryto 1.1: przy bryle wstęga %.2f m (niecka z brzegami %.2f)" % [w0, 2.0 * (hw_f + Liquid3D.STREAM_BANK_M)])
		var worst := 0.0
		var flat := 0.0
		for i in vs.size():
			var v := vs[i]
			if v.z < zf - 0.001:
				continue                                                  # zakładka nad taflą: przed nią nie ma płyty
			var yg := Front3D.ground_y(v.x, v.z)
			worst = minf(worst, v.y - yg - 0.01)
			var u := float(i % across) / float(across - 1)
			if minf(u, 1.0 - u) > cs[i].g:                                # woda: płyta pod nią płaska (bez nierówności `_bump`)
				flat = maxf(flat, absf(yg - Front3D._span_at(v.x)))
		_check(worst >= 0.0, "koryto 1.1: wstęga %.3f m pod płytą podłoża" % worst)
		_check(flat < 0.001, "koryto 1.1: płyta pod wodą nierówna o %.3f m" % flat)
	var wet := 0
	var cover := 0
	for c in root.get_children():
		if not String(c.name).begins_with("FrontGround_") or c == mi:
			continue
		if c is MultiMeshInstance3D:
			var mm := (c as MultiMeshInstance3D).multimesh
			for i in mm.instance_count:
				var o := ((c as Node3D).transform * mm.get_instance_transform(i)).origin
				cover += 1
				if Liquid3D.front_stream_dist(o.x, o.z) < 0.6:
					wet += 1
		elif c is MeshInstance3D and not String(c.name).begins_with("FrontGround_plate"):
			var o := (c as MeshInstance3D).global_transform * ((c as MeshInstance3D).get_aabb().get_center())
			if Liquid3D.front_stream_dist(o.x, o.z) < 0.6:
				wet += 1
	_check(cover > 0, "koryto 1.1: brak runa na płycie (test nic nie sprawdził)")
	_check(wet == 0, "koryto 1.1: %d roślin, kamieni albo kłód w wodzie lub na wewnętrznym brzegu" % wet)
	root.queue_free()
	Front3D.prepare_ground([], rows, [])
	Shell3D.set_shells([], rows)
	Liquid3D.set_streams([])

## Bagno przy korycie (uwaga z gry 2026-11-21): rekwizyty z ACCENTS na żadnej mapie nie stoją nad cieczą (1.1: skrzynka i kanister
## leżały na tafli brodu); błoto 1.1 (kol. 27–37) jest jednym bagnem ze strumieniem — w lesie, na bryle i przed bryłą pole bagna
## zaczyna się na linii wody koryta (nie nad wodą) i sięga dalszego brzegu błota przy bryle; siatki plamy w lesie (warstwa lasu),
## na bryle i na płycie, bez osobnej plamy MudStain; drzewa, runo i kamienie poza bagnem; 1.3 bez bagna (brak strumienia).
func _check_bog() -> void:
	var dir := DirAccess.open("res://scripts/maps")
	for f in dir.get_files():
		if not f.ends_with(".gd"):
			continue
		var cm := (load("res://scripts/maps/" + f) as GDScript).get_script_constant_map()
		var mrows: Array = cm.get("MAP", [])
		for a: Array in cm.get("ACCENTS", []):
			var p: Vector2 = a[0]
			var ac := floori(p.x / 16.0)
			var ar := floori(p.y / 16.0)
			# tylko woda: pniak w bagnie 1.1 i beczka z wyciekiem w plamie oleju 1.3 są zamierzone
			for rr in [ar, ar + 1]:
				_check(Level3D._ch(mrows, ac, rr) != "~", "%s: rekwizyt %d w (%d, %d) na tafli wody" % [f, int(a[1]), ac, rr])
	var c1: Dictionary = (load("res://scripts/maps/z1_m1.gd") as Script).get_script_constant_map()
	var rows: Array = Level3D.sky_edges(c1["MAP"])
	var front: Array = c1["FRONT"]
	var T := Level3D.T
	Liquid3D.set_streams(c1["STREAMS"])
	Shell3D.set_shells(front, rows)
	Wetland3D.set_bogs(rows)
	_check(Wetland3D.bogs.size() == 1, "1.1: %d bagien przy korycie zamiast 1" % Wetland3D.bogs.size())
	if Wetland3D.bogs.size() != 1:
		Liquid3D.set_streams([])
		return
	var b: Dictionary = Wetland3D.bogs[0]
	_check(float(b["s"]) > 0.0 and absf(float(b["x0"]) - 27.0 * T) < 0.01 and absf(float(b["xf"]) - 38.0 * T) < 0.01, "1.1: bagno nie z błota 27–37 na prawo od brodu")
	var gaps: Array = []
	var z := -Level3D.DEPTH_BACK - Wetland3D.BOG_BACK * 0.6
	while z < Level3D.DEPTH_FRONT + Wetland3D.BOG_FRONT * 0.6:
		var ch := Wetland3D.bog_chan(b, z)
		if Wetland3D.bog_k(ch - 0.06, z) > 0.0:
			gaps.append("z %.2f nad wodą" % z)
		if Wetland3D.bog_k(ch + 1.2, z) < 0.5:
			gaps.append("z %.2f bez styku z korytem (%.2f)" % [z, Wetland3D.bog_k(ch + 1.2, z)])
		z += 0.25
	_check(gaps.is_empty(), "1.1: bagno nie łączy się z korytem: %s" % ", ".join(gaps.slice(0, 6)))
	for zz: float in [-Level3D.DEPTH_BACK + 0.3, -1.0, 0.8]:
		_check(Wetland3D.bog_k(38.0 * T - 0.3, zz) > 0.5, "1.1: bagno w z %.1f nie sięga dalszego brzegu błota" % zz)
	_check(Wetland3D.bog_k(38.0 * T, -Level3D.DEPTH_BACK - Wetland3D.BOG_BACK - 0.5) == 0.0 and Wetland3D.bog_k(38.0 * T, Level3D.DEPTH_FRONT + Wetland3D.BOG_FRONT + 0.5) == 0.0, "1.1: bagno bez końca w głąb albo ku kamerze")
	var muds := Wetland3D.mud_spills(rows)
	_check(muds.any(func(sp: Dictionary) -> bool: return int(sp.get("bog", -1)) == 0), "1.1: plama błota 27–37 nie oznaczona jako bagno")
	var root := Node3D.new()
	get_root().add_child(root)
	Wetland3D.build_oil_stains(root, muds)
	Wetland3D.build_bogs(root, rows)
	_check(root.get_children().all(func(n: Node) -> bool: return not String(n.name).begins_with("MudStain_")), "1.1: osobna plama MudStain nad bagnem")
	var bm := root.get_node_or_null("Bog_0") as MeshInstance3D
	var bf := root.get_node_or_null("BogForest_0") as MeshInstance3D
	_check(bm != null and bm.layers == 1, "1.1: brak plamy bagna na bryle (warstwa świata)")
	_check(bf != null and bf.layers & Level3D.LAYER_FOREST != 0, "1.1: brak plamy bagna w lesie (warstwa lasu)")
	if bf != null:
		var vs: PackedVector3Array = (bf.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var ft := Forest3D.forest_terrain(rows)
		var low := 0.0
		for v in vs:
			if v.z < -Level3D.DEPTH_BACK - 0.6:
				low = minf(low, v.y - Forest3D.forest_ground_y(ft, v.x, -v.z) - 0.02)
		_check(low >= 0.0, "1.1: plama bagna %.3f m pod dnem lasu" % low)
	Forest3D.forest_probe = true                                  # MultiMesh w headless nie trzyma transformacji — podstawy drzew z sondy
	Forest3D.build_forest(root, rows)
	Forest3D.forest_probe = false
	var trees := 0
	for o in Forest3D.forest_origins:
		if Wetland3D.bog_k(o.x, o.z) >= 0.25:
			trees += 1
	_check(trees == 0, "1.1: %d drzew w bagnie" % trees)
	_check(Forest3D.forest_origins.size() > 100, "1.1: sonda lasu pusta (test drzew nic nie sprawdził)")
	root.queue_free()
	# rekwizyty płyty (kamienie, kłody, płot) tam, gdzie bez bagna: runo w bagnie odpada po losowaniach (`Front3D._wet_nobog_k`)
	var props := {}
	for nob in [true, false]:
		var saved: Array = Wetland3D.bogs
		if nob:
			Wetland3D.bogs = []
		var pr := Node3D.new()
		get_root().add_child(pr)
		Front3D.build(pr, front, c1.get("FRONT_SKIP", []), false, rows)
		var got: Array = []
		for n in pr.get_children():
			var nm := String(n.name)
			if n is MeshInstance3D and nm.begins_with("FrontGround_") and GROUND_PROP_RE.search(nm) != null:
				got.append("%s@%.2f,%.2f" % [nm, (n as Node3D).position.x, (n as Node3D).position.z])
		got.sort()
		props[nob] = got
		Wetland3D.bogs = saved
		pr.free()
	_check(props[true] == props[false] and (props[false] as Array).any(func(s: String) -> bool: return s.begins_with("FrontGround_fence_")),
		"1.1: bagno przestawia rekwizyty płyty (bez: %d, z: %d) albo brak płotu" % [(props[true] as Array).size(), (props[false] as Array).size()])
	var fr := Node3D.new()
	get_root().add_child(fr)
	Front3D.build(fr, front, [], false, rows)
	_check(fr.get_node_or_null("FrontGround_bog_0") != null, "1.1: brak plamy bagna na płycie pierwszego planu")
	var dry := 0                                                  # runo, kamienie i kłody płyty omijają `Front3D._wet_k` (MultiMesh w headless bez transformacji)
	for zz in range(12, 46, 3):
		for xx in range(int(26.0 * T), int(40.0 * T)):
			if Wetland3D.bog_k(float(xx), float(zz) * 0.1) > 0.5 and Front3D._wet_k(float(xx), float(zz) * 0.1) < 0.99:
				dry += 1
	_check(dry == 0, "1.1: %d punktów bagna na płycie, w których może rosnąć runo" % dry)
	var bump := 0.0
	for zz: float in [1.6, 2.2, 2.8]:
		var xx := Wetland3D.bog_chan(b, zz) + 1.2
		if Wetland3D.bog_k(xx, zz) > 0.99:
			bump = maxf(bump, absf(Front3D.ground_y(xx, zz) - Front3D._span_at(xx)))
	_check(bump < 0.001, "1.1: płyta pod bagnem nierówna o %.3f m" % bump)
	fr.queue_free()
	Front3D.prepare_ground([], rows, [])
	Shell3D.set_shells([], rows)
	Liquid3D.set_streams([])
	Wetland3D.set_bogs([])
	var c3: Dictionary = (load("res://scripts/maps/z1_m3.gd") as Script).get_script_constant_map()
	Liquid3D.set_streams(c3.get("STREAMS", []))
	Wetland3D.set_bogs(Level3D.sky_edges(c3["MAP"]))
	_check(Wetland3D.bogs.is_empty(), "1.3: bagno bez strumienia")
	Liquid3D.set_streams([])
	Wetland3D.set_bogs([])

## Pagórki ze schodków (przegląd spójności, pkt 2): piramidki stopni 1.1 i 1.2 wykryte (1.3 bez), zbocze za bryłą przy niej sięga
## wierzchu stopnia, przed bryłą nie wyżej niż stopy na stopniu (+0,12 m na metr od bryły), gładkie w x (bez pionowych ścianek między kolumnami),
## opada do zera; siatki zbocza na płycie i w lesie, pnie i rekwizyty podłoża nie na zboczu.
func _check_hills() -> void:
	var T := Level3D.T
	var want := {"z1_m1": [Vector2i(85, 96), Vector2i(125, 135)], "z1_m2": [Vector2i(20, 27)], "z1_m3": []}
	for m: String in want:
		var cm: Dictionary = (load("res://scripts/maps/%s.gd" % m) as Script).get_script_constant_map()
		Forest3D.set_hills(Level3D.sky_edges(cm["MAP"]))
		var got: Array = []
		for hl: Dictionary in Forest3D.hills:
			got.append(Vector2i(int(hl["c0"]), int(hl["c1"])))
		_check(got == want[m], "pagórki %s: schodki %s zamiast %s" % [m, str(got), str(want[m])])
		for hl: Dictionary in Forest3D.hills:
			var h: PackedFloat32Array = hl["h"]
			var k0 := int(hl["c0"]) - Forest3D.HILL_PAD
			var hmax := 0.0
			var fmax := 0.0
			var over := 0.0
			var steep := 0.0
			var tail := 0.0
			for c in range(int(hl["c0"]), int(hl["c1"]) + 1):
				var hc := h[c - k0]
				hmax = maxf(hmax, hc)
				var xm := (float(c) + 0.5) * T
				_check(absf(Forest3D.hill_h(xm, 0.0, false) - hc) < 0.02, "pagórki %s kol. %d: zbocze za bryłą %.2f m zamiast wierzchu stopnia %.2f" % [m, c, Forest3D.hill_h(xm, 0.0, false), hc])
			for i in (h.size() * 20):
				var x := (float(k0) + float(i) / 20.0) * T
				var c := int(floor(x / T))
				var hc := h[c - k0] if c >= k0 and c - k0 < h.size() else 0.0
				for d: float in [0.0, 0.5, 1.0, 2.0, 4.0]:
					var f := Forest3D.hill_h(x, d, true)
					over = maxf(over, f - (hc + 0.12 * d))
					steep = maxf(steep, absf(Forest3D.hill_h(x + 0.05, d, true) - f) / 0.05)
					if d == 0.0:
						fmax = maxf(fmax, f)
				tail = maxf(tail, maxf(Forest3D.hill_h(x, 2.0 + hmax * 1.2, true), Forest3D.hill_h(x, 2.0 + hmax * 1.2, false)))
			_check(over < 0.01, "pagórki %s %d–%d: zbocze przed bryłą %.2f m ponad stopy na stopniu" % [m, hl["c0"], hl["c1"], over])
			_check(steep < 10.0, "pagórki %s %d–%d: przed bryłą ścianka w x (nachylenie %.1f)" % [m, hl["c0"], hl["c1"], steep])
			_check(fmax > 0.5 * hmax, "pagórki %s %d–%d: przed bryłą zbocze %.2f m przy schodkach %.2f m" % [m, hl["c0"], hl["c1"], fmax, hmax])
			_check(tail < 0.01, "pagórki %s %d–%d: zbocze nie opada (%.2f m daleko od bryły)" % [m, hl["c0"], hl["c1"], tail])
	var c1: Dictionary = (load("res://scripts/maps/z1_m1.gd") as Script).get_script_constant_map()
	var rows: Array = Level3D.sky_edges(c1["MAP"])
	var front: Array = c1["FRONT"]
	Shell3D.set_shells(front, rows)
	Forest3D.set_hills(rows)
	for it: Dictionary in Front3D.layout(front, c1.get("FRONT_SKIP", []), false, Front3D.blocked_x(front, rows)):
		var hh := Forest3D.hill_h(float(it["x"]), float(it["z"]) - Level3D.DEPTH_FRONT, true)
		_check(hh < 0.01, "pagórki 1.1: %s x %.1f stoi na zboczu (%.2f m)" % [it["kind"], it["x"], hh])
	var root := Node3D.new()
	get_root().add_child(root)
	Front3D.build(root, front, [], false, rows)
	var n_hill := 0
	var props := 0
	for c in root.get_children():
		var nm := String(c.name)
		if nm.begins_with("FrontGround_hill_"):
			n_hill += 1
			_check((c as MeshInstance3D).layers & 1 != 0, "pagórki 1.1: %s poza warstwą świata" % nm)
		elif c is MeshInstance3D and nm.begins_with("FrontGround_") and not nm.begins_with("FrontGround_plate") and not nm.begins_with("FrontGround_stream"):
			var mi := c as MeshInstance3D
			var o := mi.global_transform * mi.get_aabb().get_center()
			props += 1
			_check(Forest3D.hill_h(o.x, o.z - Level3D.DEPTH_FRONT, true) < 0.03, "pagórki 1.1: rekwizyt %s na zboczu (x %.1f)" % [nm, o.x])
	_check(n_hill == 2, "pagórki 1.1: %d siatek zbocza na płycie zamiast 2" % n_hill)
	var forest := Node3D.new()
	root.add_child(forest)
	Forest3D.build_forest_floor(forest, rows)
	var n_far := 0
	for c in forest.get_children():
		if String(c.name).begins_with("ForestHill_"):
			n_far += 1
	_check(n_far == 2, "pagórki 1.1: %d siatek zbocza w lesie zamiast 2" % n_far)
	root.queue_free()
	Front3D.prepare_ground([], rows, [])
	Shell3D.set_shells([], rows)
	Forest3D.set_hills([])

## Warstwa brudu (przegląd spójności, pkt 4): maski bez wielkich plam „kamuflażu” (średnie i największe krycie), wzór przesunięty
## inaczej na każdej mapie gry, przesunięcie trafia do przebiegów brudu z pamięci `make_pbr` (także tych sprzed zmiany mapy) i do shaderów
## stref wydobycia i pierwszego planu (globalny uniform `grime_ofs`).
## Nadgryzione krawędzie czoła skały podziemi (`RockMat3D._erode_bits`, `_erode_fade`, `_rock_tile_mesh`, przegląd podziemi 2026-12-11):
## tylko od strony powietrza pod stropem, nie przy szybie otwartym do nieba; krawędź gaśnie przy bryle bez tej krawędzi (narożnik
## wewnętrzny), a nie przy powietrzu (narożnik zewnętrzny); siatka kafla zamknięta, ściany zwrócone na zewnątrz, plaster 0,4 m za czołem.
func _check_erode() -> void:
	var keep := [Shell3D.rock_rects, Shell3D.shell_cells, Shell3D.shell_walls, Shell3D.bld_cells, Shell3D.rail_trench]
	Shell3D.rock_rects = []
	Shell3D.shell_cells = {}
	Shell3D.shell_walls = {}
	Shell3D.bld_cells = {}
	Shell3D.rail_trench = {}
	var rows := ["............", "###########.", "###########.", "###########.", "############", "############",
			"####...#####", "####...#####", "############", "############", "############"]
	Shell3D.set_strata(rows)
	var roof := {}
	var bits := func(c: int, r: int) -> int: return RockMat3D._erode_bits(rows, c, r, roof)
	_check(Shell3D.rock_at(5, 8) and Shell3D.rock_at(5, 5) and Shell3D.rock_at(3, 6), "nadgryzienie: skała przekroju wokół tunelu niezaliczona do skały (warunek testu)")
	_check(int(bits.call(5, 8)) == 1 and int(bits.call(5, 5)) == 2 and int(bits.call(3, 6)) == 8 and int(bits.call(7, 7)) == 4,
			"nadgryzienie: krawędzie tunelu %d / %d / %d / %d zamiast 1 / 2 / 8 / 4" % [bits.call(5, 8), bits.call(5, 5), bits.call(3, 6), bits.call(7, 7)])
	_check(int(bits.call(10, 2)) == 0 and int(bits.call(5, 1)) == 0, "nadgryzienie: krawędź przy szybie do nieba albo na powierzchni")
	_check(int(bits.call(5, 9)) == 0 and int(bits.call(4, 6)) == 0, "nadgryzienie: kafel bez odsłoniętej krawędzi albo powietrze z bitami")
	var f_in := RockMat3D._erode_fade(rows, 4, 8, 1, bits)        # podłoga przy lewej ścianie tunelu: narożnik wewnętrzny
	var f_mid := RockMat3D._erode_fade(rows, 5, 8, 1, bits)
	_check(f_in & 1 and not (f_in & 2) and f_mid == 0, "nadgryzienie: wygaszenie podłogi przy ścianie %d, w środku %d" % [f_in, f_mid])
	var f_wall := RockMat3D._erode_fade(rows, 3, 6, 8, bits)       # lewa ściana tunelu: strop nad nią bez prawej krawędzi, dół ciągnie się dalej
	_check(f_wall & 64 and not (f_wall & 128), "nadgryzienie: wygaszenie ściany tunelu %d zamiast 64" % f_wall)
	Shell3D.rock_rects = [[0, 0, 11, 10]]
	_check(int(bits.call(5, 8)) == 0, "nadgryzienie: płyta nawisu (`rock_rects`) z nadgryzioną krawędzią")
	Shell3D.rock_rects = keep[0]
	Shell3D.shell_cells = keep[1]
	Shell3D.shell_walls = keep[2]
	Shell3D.bld_cells = keep[3]
	Shell3D.rail_trench = keep[4]
	var mesh := RockMat3D._rock_tile_mesh()
	var a := mesh.surface_get_arrays(0)
	var vv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var ii: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var hd := (Level3D.DEPTH_FRONT + Level3D.DEPTH_BACK) * 0.5
	var ab := mesh.get_aabb()
	_check(ab.size.is_equal_approx(Vector3(Level3D.T, Level3D.T, hd * 2.0)) and ab.get_center().is_zero_approx(), "kafel nadgryziony: wymiar %s zamiast pudła kafla" % ab.size)
	var outward := true
	for t in range(0, ii.size(), 3):
		var p0 := vv[ii[t]]
		var p1 := vv[ii[t + 1]]
		var p2 := vv[ii[t + 2]]
		if (p1 - p0).cross(p2 - p0).dot(nn[ii[t]]) >= 0.0:          # Godot: przód zgodnie z ruchem wskazówek zegara
			outward = false
	var slice := 0
	for p in vv:
		if is_equal_approx(p.z, hd - 0.4):
			slice += 1
	_check(outward and slice > 0 and vv.size() < 200, "kafel nadgryziony: ściany do środka, bez plastra za czołem albo %d wierzchołków" % vv.size())

func _check_grime() -> void:
	for kind: String in ["stone", "rust", "organic"]:
		var img := Image.load_from_file(ProjectSettings.globalize_path(Level3D.PBR_DIR + "grime_%s.png" % kind))
		if img == null:
			_check(false, "brak grime_%s.png" % kind)
			continue
		img.resize(128, 128, Image.INTERPOLATE_BILINEAR)
		var sum := 0.0
		var top := 0.0
		for y in 128:
			for x in 128:
				var a := img.get_pixel(x, y).a
				sum += a
				top = maxf(top, a)
		var mean := sum / (128.0 * 128.0)
		_check(mean <= 0.22 and top <= 0.72, "grime_%s: krycie średnie %.2f / największe %.2f (plamy jak kamuflaż)" % [kind, mean, top])
	var ids := ["z1_m1", "z1_m2", "z1_m3", "z1_b1", "z1_hub"]
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var d := (Level3D.grime_offset(ids[i]) - Level3D.grime_offset(ids[j])).abs()
			var w := Vector3(minf(d.x, 1.0 - d.x), minf(d.y, 1.0 - d.y), minf(d.z, 1.0 - d.z))
			_check(maxf(w.x, maxf(w.y, w.z)) >= 0.15, "%s i %s: prawie ten sam wzór brudu %s" % [ids[i], ids[j], w])
	_check(Level3D.grime_offset("z1_m2") == Level3D.grime_offset("z1_m2") and Level3D.grime_offset("") == Vector3.ZERO, "przesunięcie brudu niestałe dla mapy")
	var before := Level3D.make_pbr("concrete", 0.33, Color(0.30, 0.31, 0.33), 0.9, 1.0, 1.0, false, "stone")
	var metal := Level3D.make_pbr("metal", 0.40, Color(0.28, 0.30, 0.34), 0.6, 1.0, 0.7, false, "rust")
	Level3D.set_grime_offset("z1_m3")
	var after := Level3D.make_pbr("terrain", 0.30, Color(0.20, 0.17, 0.14), 0.97, 1.0, 1.0, false, "organic")
	for m: StandardMaterial3D in [before, after]:
		var f := m.albedo_texture.resource_path.get_file()
		_check(m.detail_enabled and m.has_meta("grime") and m.detail_uv_layer == BaseMaterial3D.DETAIL_UV_2 and m.uv2_triplanar and m.uv2_world_triplanar
				and m.uv2_offset == Level3D.grime_offset("z1_m3") and is_equal_approx(m.uv2_scale.x, Level3D.GRIME_SCALE), "brud %s bez przesunięcia mapy albo nie w rzucie świata" % f)
		# brud w tym samym przebiegu co kolor (do 1.7.838 `next_pass` z pełnym oświetleniem: drugie rysowanie ściany, ok. 1,3 ms GPU / ekran 4K)
		_check(not (m.next_pass is StandardMaterial3D), "brud %s znów osobnym przebiegiem" % f)
	# metal: rdza osobnym przebiegiem (detail nie zmienia metaliczności — plama wychodziła ciemnym odbiciem blachy zamiast matowej rdzy)
	var mg := metal.next_pass as StandardMaterial3D
	_check(not metal.detail_enabled and mg != null and mg.has_meta("grime") and mg.uv1_offset == Level3D.grime_offset("z1_m3"), "metal: rdza nie osobnym przebiegiem albo bez przesunięcia mapy")
	var mk := after.detail_mask as Texture2D
	_check(before.detail_mask == null and mk != null and absf(mk.get_image().get_pixel(0, 0).r - float(Level3D.GRIME_ALPHA["organic"])) < 0.01, "brud: krycie warstwy organicznej / kamiennej inne niż GRIME_ALPHA")
	# kopia trzymana między mapami (`keep_grime`: pamięć `step3d.gd`, drzwi) dostaje przesunięcie następnej mapy
	var kept := before.duplicate() as StandardMaterial3D
	Level3D.keep_grime(kept)
	Level3D.set_grime_offset("z1_m2")
	_check(kept.uv2_offset == Level3D.grime_offset("z1_m2") and before.uv2_offset == kept.uv2_offset, "brud: kopia materiału z pamięci między mapami z przesunięciem poprzedniej mapy")
	_check(&"grime_ofs" in RenderingServer.global_shader_parameter_get_list(), "brak globalnego uniformu grime_ofs w project.godot")   # wartości headless nie odczyta (atrapa renderera)
	_check(Level3D.GRIME_GLSL_VERTEX.contains("grime_scale + grime_ofs") and Level3D.GRIME_GLSL_DECL.contains("p.zy * vec2(-1.0, 1.0)"), "brud shaderów własnych: inny rzut niż warstwa „detail” Godota")
	var dig_code := DigGround.SHADER
	_check(dig_code.contains("//GRIME_DECL") and dig_code.contains("//GRIME_VERTEX") and dig_code.contains("(1.0 - COLOR.a)"), "strefa wydobycia: brud bez przesunięcia mapy albo bez spadku krycia w wykopie")
	var dm := DigGround.material(false) as ShaderMaterial
	var ds := DigGround.material(true) as ShaderMaterial
	_check(dm != null and float(dm.get_shader_parameter("grime_a")) > 0.0 and dm.get_shader_parameter("grime_tex") == after.detail_albedo and dm.next_pass == after.next_pass
			and ds != null and float(ds.get_shader_parameter("grime_a")) == 0.0, "strefa wydobycia: brud inny niż na gruncie mapy (albo brud na urobku)")
	_check(Front3D.SHADER.contains("wpos * 0.07 + grime_ofs") and is_equal_approx(Level3D.GRIME_SCALE, 0.07), "pierwszy plan: brud bez przesunięcia mapy albo inna skala")
	Level3D.set_grime_offset("")

## Warstwy gruntu (`Shell3D.strata_rock`): wierzch kolumny to grunt `#`, nie wieża strażnicy 1.1 (kol. 218) ani płyta nawisu nad jaskinią
## (kol. 170); grunt przy wierzchu zostaje gruntem, głębiej (STRATA_DEPTH kafli) i obok końca pomieszczenia za kratką 1.2 — skała.
func _check_strata() -> void:
	var c1: Dictionary = (load("res://scripts/maps/z1_m1.gd") as Script).get_script_constant_map()
	var rows: Array = c1["MAP"]
	Shell3D.rock_rects = (load("res://scripts/cave3d.gd") as Script).rock_rects(c1["CAVES"])
	Shell3D.set_strata(rows)
	_check(Shell3D.strata_top[218] == 23 and Shell3D.strata_top[170] == 23 and Shell3D.strata_top[80] == 23, "1.1: wierzch kolumny przy wieży / pod nawisem / w lesie %d / %d / %d zamiast 23" % [Shell3D.strata_top[218], Shell3D.strata_top[170], Shell3D.strata_top[80]])
	_check(not Shell3D.rock_at(80, 23) and not Shell3D.rock_at(80, 25) and Shell3D.rock_at(80, 26), "1.1: grunt przy wierzchu albo skała głębiej (kol. 80)")
	Shell3D.rock_rects = []
	var rows2: Array = (load("res://scripts/maps/z1_m2.gd") as Script).get_script_constant_map()["MAP"]
	Shell3D.set_strata(rows2)
	_check(String(rows2[37]).substr(222, 1) == "#" and Shell3D.rock_at(222, 37), "1.2: grunt obok końca pomieszczenia za kratką nie w skale")
	Shell3D.strata_top = PackedInt32Array()

## Ściana tła pod ziemią (przegląd spójności, pkt 2 — cegła w kieszeniach): w pasach przekroju `mine` i `tunnel` całe tło ze skały, szyb spod
## posterunku 1.3 skałą tylko poniżej betonu, tło na powierzchni i w budynkach (hale, kryjówka, B1) dalej murem; wnęka kratki w skale ma skalne
## ściany (`Niches3D._building_wall`), a oprawę samej kratki z betonu (od 1.7.938, sprawdza `test_niches.gd` (7a)).
func _check_back_rock() -> void:
	var want_rock := {"z1_m1": [], "z1_m2": [], "z1_m3": []}
	for m: String in ["z1_m1", "z1_m2", "z1_m3", "z1_hub", "z1_b1"]:
		var cm: Dictionary = (load("res://scripts/maps/%s.gd" % m) as Script).get_script_constant_map()
		var rows: Array = cm["MAP"]
		var front: Array = cm.get("FRONT", [])
		Shell3D.set_shells(front, rows)
		Shell3D.set_strata(rows)
		var rock := 0
		var brick_in_band := 0
		var built_rock := 0
		for r in rows.size():
			for c in (rows[0] as String).length():
				if not Shell3D.back_wall_at(rows, c, r):
					continue
				var br := Shell3D.back_rock(c, r)
				if br:
					rock += 1
				for e: Dictionary in front:
					if not bool(e.get("shell", false)) or c < int(e["c0"]) or c > int(e["c1"]) or r < int(e["r0"]) or r > int(e["r1"]):
						continue
					if String(e["set"]) in ["tunnel", "mine"] and not br and not Shell3D.bld_back.has(Vector2i(c, r)) and not Shell3D.bld_walls.has(Vector2i(c, r)):
						var inside_station := false
						for e2: Dictionary in front:
							if bool(e2.get("shell", false)) and String(e2["set"]) in ["station", "bunker"] and c >= int(e2["c0"]) and c <= int(e2["c1"]) and r >= int(e2["r0"]) and r <= int(e2["r1"]):
								inside_station = true
						if not inside_station:
							brick_in_band += 1
					if String(e["set"]) in ["station", "bunker"] and br:
						built_rock += 1
		_check(brick_in_band == 0, "%s: %d kafli tła z cegły w pasach tunnel/mine" % [m, brick_in_band])
		_check(built_rock == 0, "%s: %d kafli tła ze skały w pasach budynków" % [m, built_rock])
		if m in ["z1_hub", "z1_b1"]:
			_check(rock == 0, "%s: %d kafli tła ze skały w budynku pod ziemią" % [m, rock])
		elif m in want_rock:
			_check(rock > 50, "%s: tylko %d kafli tła ze skały pod ziemią" % [m, rock])
		if m == "z1_m3":
			_check(Shell3D.back_rock(40, 33) and Shell3D.back_rock(40, 35), "1.3: szyb spod posterunku 3 kafle pod betonem z cegłą zamiast skały")
			_check(not Shell3D.back_rock(40, 27) and not Shell3D.back_rock(40, 29) and not Shell3D.back_rock(30, 23), "1.3: szyb w betonie albo wnętrze posterunku ze skałą")
			_check(Shell3D.back_rock(40, 31), "1.3: szyb między gruntem z ceglanym murem")
			_check(not Shell3D.back_rock(97, 30) and not Shell3D.back_rock(154, 30), "1.3: szyb z betonu ze skałą zamiast muru")
			var mat := Niches3D._building_wall({"kind": "vent", "c0": 36, "c1": 36, "r0": 36, "r1": 36})
			_check(mat == RockMat3D.rock_back_material(), "1.3: wnęka kratki w skalnym tunelu bez skalnych ścian (ton ściany tła)")
	Shell3D.set_shells([], [])
	Shell3D.strata_top = PackedInt32Array()
	Shell3D.solid_top = PackedInt32Array()

## Grunt `#` z przekrojem ziemi (przegląd spójności, pkt 2 — raster kamyków na stopniach): wierzch ściółką `terrain` w tej samej skali
## co płyta pierwszego planu (bez szwu), boki ziemią `dig_dirt`, brud i mokry przebieg gruntu mapy; bryła gruntu w `build_level` go używa.
## Boki niecki brodu 1.1 (przegląd spójności, pkt 3, od 1.7.632): pełna szerokość ciągu tylko w pasie gry (przekrój 2D i brodzenie bez zmian),
## ku tyłowi i przodowi bryły niecka zwęża się do szerokości koryta z lasu i koryta przed bryłą, a dno za linią wody wychodzi do poziomu gruntu;
## krawędź brodu w poprzek faluje (bez prostej linii), zwykłe niecki bez boków.
func _check_pool_sides() -> void:
	var c1: Dictionary = (load("res://scripts/maps/z1_m1.gd") as Script).get_script_constant_map()
	var rows: Array = Level3D.sky_edges(c1["MAP"])
	Liquid3D.set_streams(c1["STREAMS"])
	var st: Dictionary = Liquid3D.streams[0]
	var cx := float(st["x"])
	var hw := float(st["hw"])
	var zb := -Level3D.DEPTH_BACK
	var zf := Level3D.DEPTH_FRONT
	var worst := 1.0
	for z in [-0.06, 0.0, 0.06]:
		var x := cx - hw
		while x <= cx + hw:
			worst = minf(worst, Liquid3D.pool_side_k(st, x, z))
			x += 0.1
	_check(worst > 0.999, "niecka 1.1: w pasie gry dno płytsze (mnożnik %.3f) — zmieniony przekrój brodu" % worst)
	var hb := Liquid3D.pool_hw(st, zb)
	var hf := Liquid3D.pool_hw(st, zf)
	_check(hb < hw - 1.5 and hb > Liquid3D.STREAM_HW_FAR + 1.0, "niecka 1.1: przy tyle bryły pół szerokości %.2f m (brodu %.2f)" % [hb, hw])
	_check(hf < hw - 1.5 and hf > Liquid3D.FRONT_STREAM_HW + 1.0, "niecka 1.1: przy przodzie bryły pół szerokości %.2f m (brodu %.2f)" % [hf, hw])
	for z in [zb, -1.8, zf - 0.05]:
		for sd in [-1.0, 1.0]:
			var k := Liquid3D.pool_side_k(st, cx + sd * (hw - 0.5), z)
			_check(k < 0.001, "niecka 1.1: w z %.2f przy %s brzegu ciągu woda (mnożnik %.2f) — prosty bok" % [z, "lewym" if sd < 0.0 else "prawym", k])
	# krawędź brodu w poprzek: z, w którym mnożnik spada do 0,5, różni się wzdłuż x (bez prostej linii)
	var zc := PackedFloat32Array()
	for dx in [4.9, 5.3, 5.7, 6.1]:
		var z := -0.3
		while z > zb and Liquid3D.pool_side_k(st, cx + dx, z) > 0.5:
			z -= 0.01
		zc.append(z)
	var span := 0.0
	for z in zc:
		span = maxf(span, absf(z - (zc[0] + zc[zc.size() - 1]) * 0.5))
	_check(span > 0.05, "niecka 1.1: krawędź brodu w poprzek prosta (z przejścia %s)" % str(zc))
	# boki falują aż do lic bryły (bez prostego odcinka przy korycie): pół szerokości przy licach nie jest stała
	for zr in [[-2.1, -1.6], [0.95, 1.05]]:
		var lo := INF
		var hi := -INF
		var z: float = zr[0]
		while z <= zr[1]:
			var h := Liquid3D.pool_hw(st, z, 1.0)
			lo = minf(lo, h)
			hi = maxf(hi, h)
			z += 0.02
		_check(hi - lo > (0.1 if zr[0] < 0.0 else 0.02), "niecka 1.1: prosty bok w z %.2f..%.2f (pół szerokości %.2f..%.2f)" % [zr[0], zr[1], lo, hi])
	var root := Node3D.new()
	get_root().add_child(root)
	Liquid3D.build_liquids(root, rows)
	var bed := root.get_node_or_null("LiquidBed_~_18_23") as MeshInstance3D
	var top := root.get_node_or_null("LiquidTop_~_18_23") as MeshInstance3D
	_check(bed != null and top != null, "niecka 1.1: brak dna albo tafli brodu")
	if bed != null and top != null:
		var y_top := -23.0 * Level3D.T
		var vs: PackedVector3Array = (bed.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var n_dry := 0
		var wet_dry := 0.0
		for v in vs:
			if v.z < -1.8 and absf(v.x - cx) > hw - 0.6 and absf(v.x - cx) < hw - 0.02:      # bez pionowych boków ciągu
				n_dry += 1
				wet_dry = maxf(wet_dry, absf(v.y - y_top))
		_check(n_dry > 20 and wet_dry < 0.001, "niecka 1.1: dno przy brzegu ciągu w głębi bryły %.3f m pod gruntem (%d wierzchołków)" % [wet_dry, n_dry])
		# tył niecki ze strumieniem: ściana od dna do 1 cm pod taflą (bez szczeliny do tła spod dna lasu)
		var sink := Liquid3D.LIQUID_SINK
		var wall := 0
		for v in vs:
			if absf(v.z - zb) < 0.001 and absf(v.x - cx) < 1.0 and absf(v.y - (y_top - sink - 0.01)) < 0.001:
				wall += 1
		_check(wall >= 5, "niecka 1.1: brak tylnej ściany dna (%d wierzchołków pod taflą)" % wall)
		var pm := top.mesh as PlaneMesh
		_check(absf((top.position.z - pm.size.y * 0.5) - (zb - 0.03)) < 0.001, "niecka 1.1: tafla nie sięga 3 cm pod wstęgę lasu (tył %.3f)" % (top.position.z - pm.size.y * 0.5))
		var m := top.material_override as ShaderMaterial
		var pa: Vector4 = m.get_shader_parameter("pool_a")
		var pb: Vector2 = m.get_shader_parameter("pool_b")
		_check(pb.y == 1.0 and is_equal_approx(pa.x, cx) and is_equal_approx(pa.z, hb) and is_equal_approx(pa.w, hf), "niecka 1.1: tafla bez boków (pool_a %s, pool_b %s)" % [pa, pb])
		# dno: grunt kafli z mokrym brzegiem wzdłuż linii wody (drugi przebieg z tymi samymi bokami co tafla)
		var bank := (bed.material_override as Material).next_pass as ShaderMaterial if bed.material_override != null else null
		var bpb: Vector2 = bank.get_shader_parameter("pool_b") if bank != null else Vector2.ZERO
		var bed_m := bed.material_override as ShaderMaterial
		_check(bank != null and bpb.y == 1.0 and bank.next_pass != null and bed_m != null and float(bed_m.get_shader_parameter("grime_a")) > 0.0, "niecka 1.1: dno bez mokrego brzegu albo bez brudu gruntu")
		# trzcina na suchym dnie przy linii wody, w głębi i przed pasem gry, nie w pasie gry
		Wetland3D.build_liquid_props(root, rows)
		var shore := 0
		for sp in Wetland3D.reed_spots:
			# na suchym dnie (stare kępy płycizny przy brzegu ciągu stoją w wodzie z założenia)
			if absf(sp.x - cx) < hw and sp.z > -Level3D.DEPTH_BACK and sp.z < Level3D.DEPTH_FRONT and Liquid3D.pool_side_k(st, sp.x, sp.z) <= 0.25:
				shore += 1
				_check(absf(sp.z) >= 0.55, "niecka 1.1: trzcina na brzegu w pasie gry (x %.2f, z %.2f)" % [sp.x, sp.z])
		_check(shore >= 4, "niecka 1.1: %d kęp trzciny na brzegu brodu" % shore)
	var other := 0
	for c in root.get_children():
		if String(c.name).begins_with("LiquidTop_") and c != top:
			var pb2: Vector2 = ((c as MeshInstance3D).material_override as ShaderMaterial).get_shader_parameter("pool_b")
			other += 1
			_check(pb2.y == 0.0, "%s: zwykła niecka z bokami brodu" % c.name)
	_check(other > 0, "niecka 1.1: brak zwykłych niecek do porównania")
	root.queue_free()
	Liquid3D.set_streams([])

func _check_terrain_cut() -> void:
	var base := Level3D.make_pbr("terrain", 0.30, Color(0.20, 0.17, 0.14), 0.97, 1.0, 1.0, false, "organic")
	var m := RockMat3D.terrain_cut_material() as ShaderMaterial
	_check(m != null, "grunt: brak materiału z przekrojem ziemi")
	if m == null:
		return
	var a0 := m.get_shader_parameter("a0") as Texture2D
	var a1 := m.get_shader_parameter("a1") as Texture2D
	_check(a0 != null and a0.resource_path == base.albedo_texture.resource_path, "grunt: wierzch nie ściółką mapy (%s)" % (a0.resource_path if a0 else "brak"))
	_check(a1 != null and a1.resource_path.ends_with("dig_dirt_albedo.png"), "grunt: boki nie ziemią dig_dirt")
	var per: Vector2 = m.get_shader_parameter("per_m")
	_check(is_equal_approx(per.x, base.uv1_scale.x), "grunt: skala wierzchu %.2f zamiast %.2f płyty pierwszego planu" % [per.x, base.uv1_scale.x])
	_check(m.next_pass == base.next_pass and m.next_pass != null, "grunt: bez mokrego przebiegu mapy")
	_check(float(m.get_shader_parameter("grime_a")) > 0.0 and m.get_shader_parameter("grime_tex") == base.detail_albedo and is_equal_approx(float(m.get_shader_parameter("grime_scale")), base.uv2_scale.x), "grunt: bez brudu mapy")
	var code := (m.shader as Shader).code
	_check(code.contains("bw.y * step(0.0, n.y)"), "grunt: podział wierzch / boki zmieniony")
	# rozproszenie Burleya jak StandardMaterial3D dna lasu (shader własny w Godot 4.7 domyślnie liczy Lambertem — nocą wierzch ciemniejszy od dna)
	_check(code.contains("diffuse_burley"), "grunt: przekrój bez diffuse_burley — wierzch bryły nocą ciemniejszy od dna lasu")
	# runo na bryle: normalna w świecie ustawiana we fragment() (w vertex() obracała się z egzemplarzem, a tył karty dostawał ją odwróconą w dół)
	var ug := Forest3D.UNDERGROWTH_SHADER
	var ug_frag := ug.substr(ug.find("void fragment()"))
	_check(ug_frag.contains("NORMAL = normalize((VIEW_MATRIX * vec4(") and not ug.substr(0, ug.find("void fragment()")).contains("NORMAL ="), "runo: normalna kart w vertex() — tył karty nocą czarny")
	# trzcina przy cieczach i korycie: normalna ku kamerze pochylona ku górze, Burley i prześwit (pozioma normalna wstęgi — czarna sylwetka nocą)
	var rd := Wetland3D.REED_SHADER
	_check(rd.contains("diffuse_burley") and rd.contains("up_k") and rd.contains("BACKLIGHT") and rd.substr(rd.find("void fragment()")).contains("NORMAL = "), "trzcina: bez normalnej ku górze, Burleya albo prześwitu — nocą czarna")
	# skała, strefy kopania i ciecze z plamami: Burley jak StandardMaterial3D świata obok (Lambertem pod kątem do światła o 12–20% ciemniejsze)
	var lv := {}
	for mod: Script in [Level3D, RockMat3D, Liquid3D, Wetland3D]:
		lv.merge(mod.get_script_constant_map())
	for nm: String in ["ROCK_SHADER", "WET_SHADER", "LIQUID_TOP", "LIQUID_FRONT", "LIQUID_DRIP", "POOL_BANK_SHADER", "STREAM_SHADER", "SPLAT_SHADER", "OIL_STAIN_SHADER"]:
		_check(_render_mode(str(lv.get(nm, ""))).contains("diffuse_burley"), "Burley: %s liczy rozproszenie Lambertem — ciemniejszy od świata obok" % nm)
	var dg: Dictionary = (load("res://scripts/dig_ground.gd") as Script).get_script_constant_map()
	_check(_render_mode(str(dg["SHADER"])).contains("diffuse_burley"), "Burley: dig_ground SHADER liczy rozproszenie Lambertem — szew na brzegu strefy")
	var v3 := FileAccess.get_file_as_string("res://scripts/view3d.gd")
	for nm: String in ["OIL_BARREL_OVERLAY", "BLOOD_SHADER"]:
		_check(_render_mode(v3.substr(v3.find("const %s :=" % nm))).contains("diffuse_burley"), "Burley: view3d %s liczy rozproszenie Lambertem" % nm)
	# aura gracza bez połysku: odblask w tafli brodu wypadał przy granicy zasięgu światła i kończył się twardą krawędzią
	_check(v3.contains("const AURA_SPECULAR := 0.0") and v3.contains("l3.light_specular = AURA_SPECULAR"), "aura: połysk na świecie — twarda krawędź odblasku w wodzie")
	# oświetlenie wrogów i ognia: latarka i światła omni bez ostrych przepaleń, próg bloomu > 1, miękki bark w shaderze wroga
	var v3c: Dictionary = (load("res://scripts/view3d.gd") as Script).get_script_constant_map()
	_check(float(v3c.get("TORCH_ENERGY", 99.0)) <= 32.0 and float(v3c.get("TORCH_SPECULAR", 1.0)) <= 0.25 and float(v3c.get("OMNI_SPECULAR", 1.0)) <= 0.35, "latarka / omni: zbyt wysoka energia lub połysk — przepalenie wrogów na osi snopa")
	var e3_sh := String((load("res://scripts/enemy3d.gd") as Script).get_script_constant_map().get("SHADER", ""))
	_check(e3_sh.contains("SPECULAR =") and e3_sh.contains("void light()") and e3_sh.contains("_soft_add"), "enemy3d: brak ograniczenia połysku lub miękkiego barku świateł w shaderze wroga")
	var tmp_env_n := Node3D.new()
	var env_chk := Atmos3D.build_environment(tmp_env_n)
	_check(env_chk.glow_hdr_threshold > 1.0, "bloom świata: glow_hdr_threshold ≤ 1,0 daje białą poświatę na oświetlonej skórze")
	tmp_env_n.free()
	var vfx_sc := load("res://scripts/vfx.gd")
	var dummy_burn := Node2D.new()
	get_root().add_child(dummy_burn)
	vfx_sc.call("burning", dummy_burn, 2.0)
	vfx_sc.call("burning", dummy_burn, 3.0)
	var burn_lights := 0
	for ch in dummy_burn.get_children():
		if ch.name.begins_with("_BurnLight"):
			burn_lights += 1
	_check(burn_lights == 1, "Vfx.burning: ponowne podpalenie dubluje światło na wrogu (%d)" % burn_lights)
	dummy_burn.queue_free()
	var rows: Array = (load("res://scripts/maps/z1_m2.gd") as Script).get_script_constant_map()["MAP"]
	var root := Node3D.new()
	get_root().add_child(root)
	Level3D.build_level(root, rows)
	var used := false
	for c in root.get_children():
		if c is MultiMeshInstance3D and (c as MultiMeshInstance3D).material_override == m:
			used = true
	_check(used, "grunt: bryła gruntu 1.2 bez materiału z przekrojem ziemi")
	root.queue_free()

## Kopalnia 1.1 (UNDERGROUND_PLAN.md U4): wpisy z przekrojem w zestawie `mine` (wschodni koniec pod betonem bunkra — `tunnel`) — z nich
## skała tła pasa. Od 1.7.652 pierwszy plan pod ziemią wyłączony (uwaga z gry 2026-11-22: stojak ze stropnicą bez stropu przekroju niczego
## nie podtrzymywał): wpisy `tunnel` / `mine` bez budynku 3D nie dają żadnego elementu na żadnej mapie, a pozostałe wpisy mają ten sam układ
## co z elementami podziemi (liczonymi i odfiltrowanymi w `Front3D.layout`).
func _check_mine() -> void:
	var consts: Dictionary = (load("res://scripts/maps/z1_m1.gd") as Script).get_script_constant_map()
	var rows: Array = consts["MAP"]
	var front: Array = (consts["FRONT"] as Array).filter(func(e: Dictionary) -> bool: return bool(e.get("shell", false)))
	var mine := front.filter(func(e: Dictionary) -> bool: return String(e["set"]) == "mine")
	_check(mine.size() >= 10 and front.size() - mine.size() == 1, "1.1: %d z %d wpisów z przekrojem w zestawie mine" % [mine.size(), front.size()])
	Shell3D.set_shells(mine, rows)
	var root := Node3D.new()
	get_root().add_child(root)
	Front3D.build(root, mine, [], false, rows)
	var fr := root.get_node_or_null("Front")
	_check(fr == null or fr.get_child_count() == 0, "1.1: elementy pierwszego planu w kopalni (%d)" % (0 if fr == null else fr.get_child_count()))
	Shell3D.set_shells([], rows)
	root.queue_free()
	for f in ["z1_m1.gd", "z1_m2.gd", "z1_m3.gd"]:
		var c: Dictionary = (load("res://scripts/maps/" + f) as Script).get_script_constant_map()
		var fe: Array = c.get("FRONT", [])
		var bl := Front3D.blocked_x(fe, c["MAP"])
		for it: Dictionary in Front3D.layout(fe, c.get("FRONT_SKIP", []), false, bl):
			_check(not bool(it["ug"]), "%s: element pierwszego planu pod ziemią %s x=%.1f" % [f, it["kind"], float(it["x"])])

## Hala stacji 1.2 jako budynek 3D (`building3d.gd`, od 1.7.529; wcześniej dach z blachy na płatwiach): nad pasem nie ma dachu z blachy
## (`Timber3D.roof_purlins` puste), a element pierwszego planu dochodzi do spodu płyty stropu (`Building3D.SLAB` pod górą kafla dachu), nie do
## spodu żeber — między żebrami nad elementem prześwitywała ściana (piwnica kryjówki, uwaga z gry 2026-11-10).
func _check_roof() -> void:
	var consts: Dictionary = (load("res://scripts/maps/z1_m2.gd") as Script).get_script_constant_map()
	var rows: Array = consts["MAP"]
	var front: Array = (consts["FRONT"] as Array).filter(func(e: Dictionary) -> bool: return String(e["set"]) == "station")
	_check(not front.is_empty(), "z1_m2: brak wpisu hali stacji")
	if front.is_empty():
		return
	var e: Dictionary = front[0]
	Shell3D.set_shells(front, rows)
	var root := Node3D.new()
	get_root().add_child(root)
	Front3D.build(root, front, [], false, rows)
	var fr := root.get_node_or_null("Front")
	var n := 0
	if fr != null:
		for c in fr.get_children():
			var mi := c as MeshInstance3D
			var yw: Variant = mi.get_instance_shader_parameter("ywin")
			if not (yw is Vector2):
				continue
			n += 1
			var cx := int(floorf(mi.position.x / Level3D.T))
			for o: Dictionary in front:                         # budynek elementu (hala stacji albo pompownia)
				if cx >= int(o["c0"]) and cx <= int(o["c1"]):
					e = o
			_check(Timber3D.roof_purlins(rows, cx, int(e["r0"])).is_empty(), "%s: dach z blachy nad budynkiem 3D" % mi.name)
			var yc := -float(int(e["r0"])) * Level3D.T - float((load("res://scripts/building3d.gd") as Script).get_script_constant_map()["SLAB"])
			_check(absf((yw as Vector2).y - yc) < 0.001, "%s: góra %.3f m zamiast spodu stropu %.3f" % [mi.name, (yw as Vector2).y, yc])
	_check(n > 0, "hala stacji: brak elementów pierwszego planu z przekrojem")
	# zasłanianie płytą (shader `occ`): każdy element z przekrojem i jego płytka znają spód stropu / dachu i przód płyty
	if fr != null:
		for c in fr.get_children():
			var mi := c as MeshInstance3D
			var oc: Variant = mi.get_instance_shader_parameter("occ")
			var yw: Variant = mi.get_instance_shader_parameter("ywin")
			_check(oc is Vector4 and yw is Vector2 and absf((oc as Vector4).x - (yw as Vector2).y - 0.02) < 0.001 and (oc as Vector4).z >= Shell3D.SHELL_Z - 0.001, "%s: brak zasłaniania stropem / dachem (occ %s, ywin %s)" % [mi.name, oc, yw])
			var pl := mi.get_node_or_null("Plate") as MeshInstance3D
			if pl != null:
				_check(pl.get_instance_shader_parameter("occ") == oc, "%s: płytka bez zasłaniania (occ)" % mi.name)
	# otwór w stropie (kratka szybu nad tunelem, kolumny 273–276): element nie stoi pod nim
	var tun: Array = (consts["FRONT"] as Array).filter(func(t: Dictionary) -> bool: return String(t["set"]) == "tunnel")
	for it: Dictionary in Front3D.layout(tun, [], false, Front3D.blocked_x(tun, rows)):
		var cx := int(floorf(float(it["x"]) / Level3D.T))
		_check(String(rows[int(tun[0]["r0"])]).substr(cx, 1) in Shell3D.SHELL_CH, "tunel: %s x %.1f pod otworem w stropie" % [it["kind"], float(it["x"])])
	Shell3D.set_shells([], rows)
	root.queue_free()

## Wyciek oleju (`Wetland3D.oil_spills`) w hali stacji 1.2: dane plamy i beczek oraz rura poza plamą.
func _check_oil() -> void:
	var consts: Dictionary = (load("res://scripts/maps/z1_m2.gd") as Script).get_script_constant_map()
	var rows: Array = consts["MAP"]
	var front: Array = (consts["FRONT"] as Array).filter(func(e: Dictionary) -> bool: return String(e["set"]) == "station")
	Shell3D.set_shells(front, rows)
	var spills := Wetland3D.oil_spills(rows)
	_check(spills.size() == 1, "hala 1.2: %d wycieków oleju zamiast 1" % spills.size())
	for sp: Dictionary in spills:
		var pit: Vector3 = sp["pit"]
		var zr: Vector2 = sp["zr"]
		_check((sp["blobs"] as Array).size() == Wetland3D.OIL_BLOBS, "wyciek: liczba metakul różna od OIL_BLOBS (tablica w shaderze)")
		_check(zr.y <= Shell3D.SHELL_Z and zr.x >= -Level3D.DEPTH_BACK, "wyciek: plama poza płytą (z %.2f–%.2f)" % [zr.x, zr.y])
		var lying := 0
		for b: Dictionary in sp["barrels"]:
			var p: Vector3 = b["pos"]
			var c := (b["basis"] as Basis) * Vector3.UP * Wetland3D.OIL_BARREL_H * 0.5 + p     # środek beczki
			var outside := c.x + Wetland3D.OIL_BARREL_R < pit.x or c.x - Wetland3D.OIL_BARREL_R > pit.y
			if bool(b["lying"]):
				lying += 1
				_check(c.z > Level3D.DEPTH_FRONT + Wetland3D.OIL_BARREL_R and c.z + Wetland3D.OIL_BARREL_R < Shell3D.SHELL_Z, "wyciek: przewrócona beczka poza płytą przekroju (z %.2f)" % c.z)
				_check(outside, "wyciek: przewrócona beczka nad niecką")
				# rzut wierzchu beczki na płaszczyznę gry przy kamerze NORMAL (oko EYE_UP nad środkiem kadru, kadr nad podłogą): pod linią podłogi
				var dist := 20.2
				var eye_up := FRAME_H_NORMAL * 0.5 + 2.2
				var top := 2.0 * Wetland3D.OIL_BARREL_R
				_check(eye_up + (top - eye_up) * dist / (dist - (c.z + Wetland3D.OIL_BARREL_R)) < 0.05, "wyciek: przewrócona beczka wchodzi w pas gry")
			else:
				_check(c.z + Wetland3D.OIL_BARREL_R < 0.0 and c.z - Wetland3D.OIL_BARREL_R > -Level3D.DEPTH_BACK + 0.3, "wyciek: stojąca beczka nie za płaszczyzną gry (z %.2f)" % c.z)
				_check(outside, "wyciek: stojąca beczka nad niecką")
		_check(lying == 1, "wyciek: %d przewróconych beczek zamiast 1" % lying)
		for it: Dictionary in Front3D.layout(front, [], false, Front3D.blocked_x(front, rows)):
			var x := float(it["x"])
			_check(x < (sp["xr"] as Vector2).x or x > (sp["xr"] as Vector2).y, "hala: %s x %.1f stoi w plamie oleju" % [it["kind"], x])
	Shell3D.set_shells([], rows)

func _check_fade() -> void:
	_check(is_equal_approx(Front3D.fade(0.0), Front3D.MIN_A), "fade na sylwetce ≠ MIN_A")
	_check(is_equal_approx(Front3D.fade(Front3D.FADE_M), 1.0), "fade na brzegu FADE_M ≠ 1")
	_check(is_equal_approx(Front3D.fade(0.0, 0.0), 1.0), "waga 0 wygasza")
	_check(Front3D.MIN_A >= 0.2 and Front3D.MIN_A <= 0.45, "MIN_A poza 0,2–0,45 (rura ma być widoczna jako przyciemniona, postać za nią czytelna)")
	var prev := -1.0
	for i in 40:
		var a := Front3D.fade(float(i) * 0.02)
		_check(a >= prev - 0.0001, "fade maleje z odległością (d %.2f)" % (float(i) * 0.02))
		prev = a
	var p := Front3D.parts()
	for k in ["seg", "thin", "valve", "tee"]:
		_check(p.has(k), "brak części %s w %s" % [k, Front3D.PARTS_GLB])
	for key: String in ["g1", "g2", "lamp"]:
		var m := Front3D.materials()[key] as ShaderMaterial
		_check(m.get_shader_parameter("albedo_tex") != null and m.get_shader_parameter("normal_tex") != null, "materiał %s bez tekstur" % key)


## Wejścia stref wydobycia (DIG_ENTRANCE_PLAN.md E4): żaden element pierwszego planu w pasie wejścia nie stoi w kolumnie powietrza przy
## czole ± `Front3D.DIG_PAD` (przed czołem, kilofem i kopiącym). Wejście jak w grze: strefa z `DIG_ZONES` na mapie, w której jej kafle
## są powietrzem (level.gd `_carve_dig_zones`), a skała strefy — kafle stałe danych mapy.
func _check_dig_entrances(map_id: String, rows: Array, front: Array, skip: Array, digs: Array) -> void:
	if digs.is_empty() or rows.is_empty():
		return
	var DZ: GDScript = load("res://scripts/dig_zone.gd")
	var ents: Array = []
	for d in digs:
		var dz: Node2D = DZ.new()
		root.add_child(dz)
		var inside := func(c: int, r: int) -> bool: return c >= int(d[0]) and c <= int(d[2]) and r >= int(d[1]) and r <= int(d[3])
		var ch := func(c: int, r: int) -> String:
			if r < 0 or r >= rows.size() or c < 0 or c >= (rows[r] as String).length():
				return "#"
			return (rows[r] as String).substr(c, 1)
		var solid := func(c: int, r: int) -> bool: return not inside.call(c, r) and Level3D.is_solid_ch(String(ch.call(c, r)))
		var zone_solid := func(c: int, r: int) -> bool: return Level3D.is_solid_ch(String(ch.call(c, r)))
		dz.setup(d, solid, zone_solid)
		var e: Dictionary = dz.entrance()
		_check(not e.is_empty(), "%s strefa %s: bez wejścia" % [map_id, d])
		ents.append(e)
		dz.free()
	var blocks: Array = Front3D.dig_blocks(ents)
	var bl := Front3D.blocked_x(front, rows)
	var items := Front3D.layout(front, skip, false, bl, blocks)
	var before := 0
	for it: Dictionary in Front3D.layout(front, skip, false, bl):
		before += _in_dig(it, blocks)
	var bad := 0
	for it: Dictionary in items:
		bad += _in_dig(it, blocks)
	print("[FRONT] %s: wejść stref %d, elementów przed wejściem bez reguły %d, z regułą %d" % [map_id, ents.size(), before, bad])
	_check(bad == 0, "%s: element pierwszego planu przed wejściem strefy wydobycia" % map_id)

func _in_dig(it: Dictionary, blocks: Array) -> int:
	var clip: Vector4 = it["clip"]
	var x: float = it["x"]
	for b: Vector3i in blocks:
		var ry := -(float(b.z) + 0.5) * Level3D.T                # środek wiersza wejścia (m, y w górę)
		if x >= float(b.x) * Level3D.T - Front3D.MARGIN and x <= float(b.y + 1) * Level3D.T + Front3D.MARGIN and ry <= clip.w and ry >= clip.z:
			return 1
	return 0
