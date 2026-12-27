extends RefCounted
## Dekale na ścianach (wydzielone z `level3d.gd`): napisy, zacieki i ślady strzałów — wybór miejsc bez zasłonięcia przez słupy i skałę
## (`place_decals`, `wall_shots`) i materiały, także w drugim języku (`relocalize_decals`).

const Level3D := preload("res://scripts/level3d.gd")
const Forest3D := preload("res://scripts/forest3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const ImpactMarks := preload("res://scripts/impact_marks.gd")

const DECAL_DIR := "res://art/world3d/decals/"
## `upper_fade` / `lower_fade` węzłów `Decal`, które mają nie zanikać w głąb. Nigdy 0: silnik liczy `pow(1 - |y|, zanikanie)`, a na samym brzegu
## pudła wychodzi z tego `pow(0, 0)` — jeden piksel o nieskończonej jasności, z którego poświata robiła wielką białą kulę wiszącą w ciemności.
const DECAL_FADE := 0.01
## Dekale (sprite'y z `tools/world_decals_gen.py`): [szerokość, wysokość w kaflach, powierzchnie (b tło, C beton, M metal), waga, odbicie dozwolone].
## Duży wariant (×1) wymaga wolnego prostokąta kafli tej samej powierzchni; gdy go nie ma, próbujemy połowy rozmiaru.
## `d_bullets` nie ma obrazka: w jego polu stoją pojedyncze trafienia (`wall_shots`).
const DECAL_SAME_GAP := 32                 ## kafle: grafiti tego samego rodzaju nie powtarza się bliżej (dwa „THEY HEAR” w jednym kadrze)
const DECALS := {
	"g_dont_listen": [4, 2, "bC", 1.0, false], "g_they_hear": [4, 2, "bC", 1.0, false], "g_silence": [4, 2, "bC", 0.8, false],
	"g_no_exit": [4, 2, "bC", 0.9, false], "g_patrol7": [4, 2, "bC", 0.9, false], "g_help": [4, 2, "b", 0.8, false],
	"g_run": [4, 2, "bCM", 0.8, false], "g_47": [4, 2, "bCM", 0.5, false], "g_eye": [4, 2, "bC", 0.9, true],
	"g_tally": [4, 2, "bCM", 0.7, true], "g_arrow": [4, 2, "bCM", 0.7, true], "g_xcircle": [4, 2, "bCM", 0.7, true],
	"g_hand": [3, 3, "bC", 0.6, true],
	"d_soot": [4, 4, "bC", 1.1, true], "d_water": [3, 3, "bCM", 1.4, true], "d_crack_a": [3, 3, "bC", 1.2, true],
	"d_crack_b": [3, 3, "bC", 1.2, true], "d_bullets": [3, 3, "bCM", 1.2, true], "d_plaster": [3, 3, "bC", 1.0, true],
	"d_rustbleed": [3, 3, "bM", 1.2, true], "d_damp": [4, 4, "bC", 1.1, true],
}

## Napisy grafiti mają polskie warianty (`<nazwa>_pl.png` z `world_decals_gen.py`, przegląd spójności 2026-11-19, punkt 5: przy polskim
## interfejsie „ZBROJOWNIA” na tablicy kryjówki obok „NO WAY OUT” na ścianie). Materiały napisów zostają w `_decal_mats`, żeby zmiana
## języka w czasie gry podmieniła teksturę bez przebudowy świata (`relocalize_decals`, z `View3D._notification`).
static var _decal_mats := {}

## Tekstura dekala: przy języku `pl` polski wariant, gdy jest; `locale` puste = bieżący język.
static func decal_path(name: String, locale := "") -> String:
	var loc := locale if locale != "" else TranslationServer.get_locale()
	if loc.begins_with("pl") and ResourceLoader.exists(DECAL_DIR + name + "_pl.png"):
		return DECAL_DIR + name + "_pl.png"
	return DECAL_DIR + name + ".png"

static func relocalize_decals() -> void:
	for name: String in _decal_mats:
		var m := _decal_mats[name] as StandardMaterial3D
		var path := decal_path(name.get_slice("@", 0))
		if m != null and m.albedo_texture.resource_path != path:
			m.albedo_texture = load(path) as Texture2D

const WAY_FAR := 60                        ## kafle: wyjście dalej od startu niż tyle — mapa prowadzi w jedną stronę, bliżej — w pętli

## Kierunek przejścia w punkcie `k` (kolumna, wiersz): 1 w prawo, −1 w lewo, 0 — mapa bez startu albo wyjścia. Wyjście daleko od startu:
## zawsze ku niemu. Wyjście przy starcie (1.1–1.3, trasa w pętli): na powierzchni w głąb mapy, a od wiersza podziemi `under_row` z powrotem ku wyjściu.
static func way_dir(rows: Array, k: Vector2, under_row: int) -> float:
	var s := _marker_col(rows, "S")
	var e := _marker_col(rows, "E")
	if s < 0 or e < 0:
		return 0.0
	if absi(e - s) >= WAY_FAR or (under_row >= 0 and k.y >= float(under_row)):
		return 1.0 if float(e) > k.x else -1.0
	return 1.0 if s < (rows[0] as String).length() / 2 else -1.0

static func _marker_col(rows: Array, ch: String) -> int:
	for r: String in rows:
		var c := r.find(ch)
		if c >= 0:
			return c
	return -1

## Ślady na ścianach mapy: {"inst": {nazwa → [Transform3D kwadratu 1 × 1 m]}, "skin": [[nazwa, Transform3D]] — napisy na skale z modeli,
## "shots": [[rodzaj śladu (`ImpactMarks`), kafel, szer., wys. pola (kafle), środek (m)]] — miejsca trafień}. Rozmieszczenie deterministyczne
## (ziarno z mapy). Kolejność losowań jest stała: dodatkowe losowanie przetasowałoby wszystkie ślady na mapie.
static func place_decals(rows: Array, under_row := -1) -> Dictionary:
	var out := {"inst": {}, "skin": [], "shots": []}
	var nrows := rows.size()
	var cols: int = (rows[0] as String).length() if nrows > 0 else 0
	var surf := {}                                              # (c, r) → powierzchnia: "b" (ściana tła), "C" / "M" (odsłonięty kafel)
	for r in nrows:
		for c in cols:
			var ch := Level3D._ch(rows, c, r)
			if ch == "b":
				surf[Vector2i(c, r)] = "b"
			elif (ch == "C" and not Level3D.is_roof_cell(rows, c, r)) or ch == "M":       # na blasze dachu (cienki arkusz na wiązarach) dekal by wisiał
				if not (Level3D.is_solid_ch(Level3D._ch(rows, c - 1, r)) and Level3D.is_solid_ch(Level3D._ch(rows, c + 1, r)) and Level3D.is_solid_ch(Level3D._ch(rows, c, r - 1)) and Level3D.is_solid_ch(Level3D._ch(rows, c, r + 1))):
					surf[Vector2i(c, r)] = ch
	if surf.is_empty():
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(rows))
	var names: Array = DECALS.keys()
	var used := {}
	var inst: Dictionary = out["inst"]
	var placed := {}                                            # nazwa grafiti → kafle, w których już jest
	var budget := 160
	var anchors: Array = surf.keys()
	for k in anchors:
		if budget <= 0:
			break
		if rng.randf() > 0.07 or used.has(k):
			continue
		var kind: String = surf[k]
		var cand: Array = []
		var tot := 0.0
		for nm in names:
			if (DECALS[nm][2] as String).contains(kind) and not _decal_repeats(placed, nm, k):
				cand.append(nm)
				tot += float(DECALS[nm][3])
		if cand.is_empty():
			continue
		var pick := rng.randf() * tot
		var name: String = cand[0]
		for nm in cand:
			pick -= float(DECALS[nm][3])
			if pick <= 0.0:
				name = nm
				break
		if name == "d_plaster" and kind == "b" and _under_terrain(rows, k):
			# odprysk tynku zakłada otynkowany mur: w sztolni pod gruntem jego jasny brzeg świecił w ciemności jak obrys chmury (uwaga z gry
			# 2026-11-10, komora pod obozem 1.1). Pęknięcie ma ten sam rozmiar i odbicie — losowanie dalej bez zmian, reszta dekali na miejscu.
			name = "d_crack_a"
		var d: Array = DECALS[name]
		for sc in [1.0, 0.5]:
			var wt := maxi(1, int(round(float(d[0]) * sc)))
			var ht := maxi(1, int(round(float(d[1]) * sc)))
			if not _decal_fits(k, wt, ht, kind, surf, used):
				continue
			for dy in ht:
				for dx in wt:
					used[Vector2i(k.x + dx, k.y + dy)] = true
			var z := (Level3D.DEPTH_FRONT + 0.012) if kind != "b" else (-Level3D.DEPTH_BACK + 0.3 + 0.012)
			var ctr := Level3D.cell_pos(float(k.x), float(k.y)) + Vector3(float(wt - 1) * Level3D.T * 0.5, -float(ht - 1) * Level3D.T * 0.5, 0.0)
			ctr.z = z
			var sx := Level3D.T * float(wt) * (-1.0 if (bool(d[4]) and rng.randf() < 0.5) else 1.0)
			var rot := rng.randf_range(-0.05, 0.05) if bool(d[4]) else 0.0
			if name == "g_arrow":                               # strzałka wskazuje drogę; do 1.7.907 kierunek był z losowania (B1: trzy z trzech pod prąd)
				var way := way_dir(rows, Vector2(float(k.x) + float(wt - 1) * 0.5, float(k.y) + float(ht - 1) * 0.5), under_row)
				sx = absf(sx) * way if way != 0.0 else sx
			var bas := Basis(Vector3.BACK, rot) * Basis.from_scale(Vector3(sx, Level3D.T * float(ht), 1.0))
			if _decal_hidden(k, wt, ht, kind):
				pass                                            # ukryty: miejsce, losowanie i licznik powtórzeń jak dla widocznego
			elif kind == "b" and not name.begins_with("g_") and name != "d_bullets" and _decal_on_plaster(k, wt, ht):
				pass                                            # tynk z modeli (`plaster3d.gd`) ma własne pęknięcia, zacieki i odpryski
			elif kind == "b" and _decal_on_skin(k, wt, ht):
				if name.begins_with("g_"):                      # pęknięcia, zacieki i odpryski tynku skała z modeli ma własne
					(out["skin"] as Array).append([name, Transform3D(bas, ctr)])
			elif name == "d_bullets":
				var rock := kind == "b" and (Shell3D.in_rock_rect(k.x, k.y) or Shell3D.back_rock(k.x, k.y))
				(out["shots"] as Array).append(["rock" if rock else "concrete", k, wt, ht, ctr])
			else:
				var key := name + PAINT_DARK if name in PAINT_LIGHT and kind == "b" and _decal_on_plaster(k, wt, ht) else name
				if not inst.has(key):
					inst[key] = []
				inst[key].append(Transform3D(bas, ctr))
			if name.begins_with("g_"):
				if not placed.has(name):
					placed[name] = []
				(placed[name] as Array).append(k)
			budget -= 1
			break
	return out

## Ślady zniszczeń na ścianach: grafiti, pęknięcia, ślady po kulach, sadza, zacieki, odpryski. Rozmieszczenie z `place_decals` jest takie samo
## u każdego peera; tylko widok. `under_row` — pierwszy wiersz podziemi mapy (kierunek strzałek). `--nodecals` wyłącza.
static func build_decals(parent: Node3D, rows: Array, under_row := -1) -> void:
	_decal_mats = {}
	Level3D.skin_decals = []
	if "--nodecals" in OS.get_cmdline_user_args():
		return
	var spots := place_decals(rows, under_row)
	Level3D.skin_decals = spots["skin"]
	_build_shots(parent, spots["shots"])
	var inst: Dictionary = spots["inst"]
	for name in inst:
		var base := String(name).get_slice("@", 0)               # „g_silence@dark” — ten sam obraz ciemną farbą (`PAINT_DARK`)
		var path := DECAL_DIR + base + ".png"
		if not ResourceLoader.exists(path):
			continue
		var m := StandardMaterial3D.new()
		m.albedo_texture = load(decal_path(base)) as Texture2D
		if base != String(name):
			m.albedo_color = PAINT_DARK_COLOR
		if ResourceLoader.exists(DECAL_DIR + base + "_pl.png"):
			_decal_mats[String(name)] = m
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.95
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.render_priority = 1
		var arr: Array = inst[name]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = decal_quad()
		Forest3D.fill_multimesh(mm, arr)
		var mi := MultiMeshInstance3D.new()
		mi.name = "Decals_" + String(name)
		mi.multimesh = mm
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

const SHOT_M := 0.17                       ## m: bok kwadratu jednego trafienia; krater z odpryskiem zajmuje ok. 2/3 (ślad strzału gracza na czole bryły: 0,18)
const SHOT_GAP := 0.06                     ## m: bliżej siebie środki trafień nie leżą

## Trafienia w polu `wt` × `ht` kafli: [[położenie od środka pola (m), bok kwadratu (m), obrót (rad), rysa rykoszetu?], …]. Układ z ziarna kafla:
## seria uniesiona odrzutem, skupienie z dwoma chybionymi, seria prowadzona w poziomie albo dwie krótkie serie. Do 1.7.907 był to jeden obrazek
## z kółkami w białej obwódce, wszędzie ten sam (przegląd świata 2026-12-19).
static func wall_shots(k: Vector2i, wt: int, ht: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([k, wt, ht])
	var lim := Vector2(float(wt), float(ht)) * Level3D.T * 0.5 - Vector2(0.2, 0.2)
	var side := -1.0 if rng.randf() < 0.5 else 1.0
	var pts: Array = []                                         # [położenie, kąt serii]
	match absi(hash([k, "układ"])) % 4:
		0:
			var n := rng.randi_range(6, 10)
			var step := Vector2(side * rng.randf_range(0.16, 0.30), rng.randf_range(0.07, 0.15))
			step *= minf(1.0, minf(lim.x * 1.7 / (absf(step.x) * float(n)), lim.y * 1.7 / (step.y * float(n))))
			for i in n:
				pts.append([step * (float(i) - float(n - 1) * 0.5) + Vector2(rng.randfn(0.0, 0.05), rng.randfn(0.0, 0.05)), step.angle()])
		1:
			var at := Vector2(rng.randf_range(-0.3, 0.3) * lim.x, rng.randf_range(-0.3, 0.3) * lim.y)
			var s := rng.randf_range(0.17, 0.28)
			for i in rng.randi_range(5, 8):
				pts.append([at + Vector2(rng.randfn(0.0, s), rng.randfn(0.0, s)), rng.randf() * TAU])
			for i in 2:
				pts.append([Vector2(rng.randf_range(-lim.x, lim.x), rng.randf_range(-lim.y, lim.y)), rng.randf() * TAU])
		2:
			var n := rng.randi_range(8, 12)
			var ph := rng.randf() * TAU
			var up := rng.randf_range(0.0, 0.14) * side
			for i in n:
				var x := lerpf(-lim.x, lim.x, (float(i) + rng.randf_range(-0.28, 0.28)) / float(n - 1))
				pts.append([Vector2(x, x * up + 0.1 * sin(x * 2.3 + ph) + rng.randfn(0.0, 0.04)), atan2(up, side)])
		_:
			for b in 2:
				var a := Vector2(side * cos(rng.randf_range(0.1, 1.0)), rng.randf_range(0.2, 0.8)).normalized() * rng.randf_range(0.12, 0.2)
				var at := Vector2((float(b) - 0.5) * lim.x * rng.randf_range(0.7, 1.2), rng.randf_range(-0.6, 0.4) * lim.y)
				for i in rng.randi_range(3, 4):
					pts.append([at + a * float(i) + Vector2(rng.randfn(0.0, 0.025), rng.randfn(0.0, 0.025)), a.angle()])
	var out: Array = []
	for p: Array in pts:
		var at: Vector2 = p[0]
		if absf(at.x) > lim.x or absf(at.y) > lim.y or out.any(func(o: Array) -> bool: return (o[0] as Vector2).distance_to(at) < SHOT_GAP):
			continue
		var graze := rng.randf() < 0.14
		out.append([at, SHOT_M * rng.randf_range(0.75, 1.3) * (1.5 if graze else 1.0), float(p[1]) + rng.randf_range(-0.3, 0.3) if graze else rng.randf() * TAU, graze])
	return out

## Ślady po kulach na ścianach (`place_decals` „shots”) z tych samych trafień, które zostawiają strzały w grze (`ImpactMarks`: krater z odpryskiem
## i pyłem, z mapą normalnych i ORM), więc latarka z boku pokazuje ich głębokość. Jeden `MultiMesh` na teksturę trafienia.
static func _build_shots(parent: Node3D, shots: Array) -> void:
	var by := {}
	for s: Array in shots:
		var k: Vector2i = s[1]
		for p: Array in wall_shots(k, int(s[2]), int(s[3])):
			var at: Vector2 = p[0]
			var nm := ImpactMarks.hole_name(String(s[0]), bool(p[3]), false, ImpactMarks.variant(Vector2(k) * 16.0 + at * 16.0, 6))
			if not by.has(nm):
				by[nm] = []
			(by[nm] as Array).append(Transform3D(Basis(Vector3.BACK, float(p[2])) * Basis.from_scale(Vector3(float(p[1]), float(p[1]), 1.0)), (s[4] as Vector3) + Vector3(at.x, at.y, 0.0)))
	for nm: String in by:
		var tex := ImpactMarks.textures(nm)
		if tex.is_empty():
			continue
		var m := StandardMaterial3D.new()
		m.albedo_texture = tex["albedo"]
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if tex.has("normal"):
			m.normal_enabled = true
			m.normal_texture = tex["normal"]
		if tex.has("orm"):
			m.ao_enabled = true
			m.ao_texture = tex["orm"]
			m.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
			m.roughness = 1.0
			m.roughness_texture = tex["orm"]
			m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		m.render_priority = 1
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		var mi := Level3D._multimesh(parent, q, by[nm], m, false)
		mi.name = "Decals_shot_" + nm

## Kwadrat dekala 1 × 1 m z dwiema ściankami: ta sama normalna +Z, odwrotna kolejność wierzchołków. Ślad odbity lustrzanie ma ujemną skalę x,
## a silnik nie prostuje kolejności wierzchołków pojedynczej instancji `MultiMesh` — na zwykłym `QuadMesh` odbite ślady (ok. 1/3) znikały jako
## tył ściany. Tu zawsze rysuje się dokładnie jedna ścianka. `CULL_DISABLED` to nie to samo: odwraca normalną tyłu i ślad wychodzi ciemny.
static func decal_quad() -> ArrayMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var arr := q.get_mesh_arrays()
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	arr[Mesh.ARRAY_INDEX] = idx + Forest3D._rewind(idx.duplicate())
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Czy nad kaflem `k` w jego kolumnie jest grunt `#` (sztolnia, tunel, piwnica pod ziemią).
static func _under_terrain(rows: Array, k: Vector2i) -> bool:
	for r in range(k.y - 1, -1, -1):
		if Level3D._ch(rows, k.x, r) == "#":
			return true
	return false

## Czy grafiti `nm` stoi już w pobliżu kafla `k` (DECAL_SAME_GAP w poziomie, 16 kafli w pionie). Plamy, pęknięcia i zacieki mogą się powtarzać.
static func _decal_repeats(placed: Dictionary, nm: String, k: Vector2i) -> bool:
	if not placed.has(nm):
		return false
	for p in placed[nm]:
		if absi((p as Vector2i).x - k.x) < DECAL_SAME_GAP and absi((p as Vector2i).y - k.y) < 16:
			return true
	return false

static func _decal_fits(k: Vector2i, wt: int, ht: int, kind: String, surf: Dictionary, used: Dictionary) -> bool:
	for dy in ht:
		for dx in wt:
			var p := Vector2i(k.x + dx, k.y + dy)
			if used.has(p) or not surf.has(p) or String(surf[p]) != kind:
				return false
			if kind == "b" and (Shell3D.niche_cells.has(p) or Shell3D.decal_skip.has(p)):   # decal_skip: tabliczki i meble kryjówki
				return false                                    # w otworze wnęki nie ma ściany, na której wisiałby dekal
	return true

## Czy dekal (b) zachodzi na ścianę z tynkiem z modeli (`plaster_rects`).
static func _decal_on_plaster(k: Vector2i, wt: int, ht: int) -> bool:
	var r := Rect2i(k.x, k.y, wt, ht)
	for q in Level3D.plaster_rects:
		if q.intersects(r):
			return true
	return false

const PAINT_LIGHT := ["g_silence", "g_arrow", "g_47", "g_tally", "g_help", "g_they_hear"]   ## jasna farba: na tynku malowana ciemną
const PAINT_DARK := "@dark"                ## przyrostek klucza dekala w `place_decals` (ten sam obraz, ciemna farba)
const PAINT_DARK_COLOR := Color(0.12, 0.115, 0.11)   ## mnożnik koloru: żółta i biała farba na jasnym tynku traciła 40% kontrastu

## Czy dekal (b) zachodzi na skałę z modeli (`set_skin`): płaski kwadrat wisiałby przed jej wgłębieniami.
static func _decal_on_skin(k: Vector2i, wt: int, ht: int) -> bool:
	if not Level3D.skin_cells.is_empty():
		for dy in ht:
			for dx in wt:
				if Level3D.skin_cells.has(Vector2i(k.x + dx, k.y + dy)):
					return true
	return false

## Czy dekal, który już zajął miejsce (`_decal_fits`), ma zostać bez obrazu: część na kaflu budynku 3D bez pudła (strop, ściana szczytowa —
## wisiałby w powietrzu, pompownia 1.2) albo na tle, gdy słup budynku (`bld_col_spans`) wchodzi w jego środek (napis ucięty słupem, przegląd
## budynków 2026-11-17).
## Osobno od `_decal_fits`, żeby losowanie szło jak dawniej: odrzucenie zmieniałoby zużycie RNG i przetasowało dekale w całej mapie.
static func _decal_hidden(k: Vector2i, wt: int, ht: int, kind: String) -> bool:
	if kind == "b" and Shell3D.in_rock_rect(k.x, k.y):
		return true                                             # wnęka w płycie nawisu (`cave3d.gd`): skała, bez grafiti
	if kind == "b":
		var m := Shell3D.DECAL_COL_MARGIN * float(wt) * Level3D.T
		var dx0 := float(k.x) * Level3D.T + m
		var dx1 := float(k.x + wt) * Level3D.T - m
		for s: Vector4 in Shell3D.bld_col_spans:
			if s.x < dx1 and s.y > dx0 and float(k.y) < s.w and float(k.y + ht) > s.z:
				return true
		return false
	for dy in ht:
		for dx in wt:
			var t := Vector2i(k.x + dx, k.y + dy)
			if Shell3D.bld_cells.has(t) or Level3D.skin_boxes.has(t):           # skin_boxes: krawędź przekroju jest tu odłupana (`rockring3d.gd`)
				return true
	return false
