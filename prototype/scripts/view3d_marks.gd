extends Node
## Ślady trafień w widoku 3D (część `view3d.gd`): dekale po kulach i wybuchach, sadza po ogniu (IMPACT_MARKS_PLAN.md) oraz łuski i niewybuchy jako
## modele za ciałami fizycznymi z vfx.gd.

const VIEW := preload("res://scripts/view3d.gd")
const View3DRubble := preload("res://scripts/view3d_rubble.gd")
const Layers := preload("res://scripts/layers.gd")
const Level3D := preload("res://scripts/level3d.gd")
const Decal3D := preload("res://scripts/decal3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const ImpactMarks := preload("res://scripts/impact_marks.gd")
const Vfx := preload("res://scripts/vfx.gd")
const SmoothPos := preload("res://scripts/smooth_pos.gd")
const Front3D := preload("res://scripts/front3d.gd")

var _view: VIEW               ## właściciel: wspólny stan widoku i pozostałe części

# ---------------------------------------------------------------- ślady po kulach i osmalenia (od 1.7.312)

const MAX_HOLES := 160                      ## dawny limit (od E1 limit wg jakości: `ImpactMarks.limit`)
const MAX_SCORCH := 24
const HOLE_M := 0.09                        ## średnica śladu po kuli [m]
const MARK_Z := 0.3                         ## głębokość płaszczyzny lotu kul w scenie (jak smugi)
var _holes: Array = []
var _scorches: Array = []
var max_holes := -1                         ## limit śladów po kulach na siłę (pomiar w `--fxtest`); -1 — wg jakości (`ImpactMarks.limit`)
var _hole_pts := PackedVector2Array()       ## punkty śladów z `_holes` (px) — scalanie bliskich (`ImpactMarks.merge_index`)
var _hole_kinds := PackedStringArray()      ## rodzaje śladów z `_holes`
var _pellets := {}                          ## kafel:rodzaj → [czas, liczba, dekale] — śruciny jednego strzału w jednym kaflu (gniazdo śrutu)
var _marks_root: Node3D                     ## rodzic śladów (IMPACT_MARKS_PLAN.md E0): w `_world`, czyszczony przy zmianie mapy i wipe'ie (`clear_marks`)
var _marks_dug := {}                        ## id strefy wydobycia → ślady na jej skale (znikają z wykopanymi komórkami, `_prune_dug_marks`)
static var _hole_tex: Texture2D
static var _scorch_tex: Texture2D

## Tekstura śladu po kuli: ciemny otwór, poszarpany jaśniejszy pierścień odprysku, miękki brzeg.
static func _make_mark_tex(scorch: bool) -> Texture2D:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 87 if scorch else 7
	var bumps: Array = []
	for i in 16:
		bumps.append(rng.randf_range(0.82, 1.18))
	for y in n:
		for x in n:
			var v := Vector2((x + 0.5) / n - 0.5, (y + 0.5) / n - 0.5) * 2.0
			var r := v.length()
			var a := fposmod(v.angle() / TAU, 1.0) * 16.0
			var j := lerpf(bumps[int(a) % 16], bumps[(int(a) + 1) % 16], a - floorf(a))
			var rr := r / j
			var c: Color
			if scorch:
				var k := clampf(1.0 - rr, 0.0, 1.0)
				c = Color(0.02, 0.018, 0.015, clampf(pow(k, 0.45) * 1.15, 0.0, 0.95) * (0.8 + 0.2 * rng.randf()))     # sadza: gęsta w środku, postrzępiony brzeg
			elif rr < 0.28:
				c = Color(0.02, 0.02, 0.02, 1.0)
			elif rr < 0.62:
				c = Color(0.55, 0.52, 0.48, (1.0 - (rr - 0.28) / 0.34) * 0.55)
			else:
				c = Color(0.1, 0.09, 0.08, clampf((1.0 - rr) / 0.38, 0.0, 1.0) * 0.25)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

const HOLE_SIZE := {"dirt": 1.5, "snow": 1.6, "metal": 0.7, "wood": 0.9}   ## mnożnik średnicy śladu po kuli wg powierzchni
static var _hole_texs := {}                 ## rodzaj śladu → tekstura (`_hole_tex_for`)

## Tekstura śladu po kuli dla powierzchni kafla (surfaces.gd); beton i nieznane — dawny krater (`_make_mark_tex`).
static func _hole_tex_for(surface: String) -> Texture2D:
	var kind := surface if surface in ["dirt", "wood", "metal", "snow"] else "concrete"
	if kind == "snow":
		kind = "dirt"
	if _hole_texs.has(kind):
		return _hole_texs[kind]
	var tex: Texture2D
	if kind == "concrete":
		if _hole_tex == null:
			_hole_tex = _make_mark_tex(false)
		tex = _hole_tex
	else:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(kind)
		var lobes := 24 if kind == "wood" else 16          # drewno: bardziej poszarpany brzeg
		var bumps: Array = []
		for i in lobes:
			bumps.append(rng.randf_range(0.7, 1.3) if kind == "wood" else rng.randf_range(0.85, 1.15))
		for y in n:
			for x in n:
				var v := Vector2((x + 0.5) / n - 0.5, (y + 0.5) / n - 0.5) * 2.0
				var a := fposmod(v.angle() / TAU, 1.0) * float(lobes)
				var j := lerpf(bumps[int(a) % lobes], bumps[(int(a) + 1) % lobes], a - floorf(a))
				var rr := v.length() / j
				var c := Color(0, 0, 0, 0)
				match kind:
					"dirt":                                   # wbita kula: miękka, ciemna, wilgotna plama bez jasnego pierścienia
						if rr < 1.0:
							c = Color(0.06, 0.045, 0.03, clampf(pow(1.0 - rr, 0.6) * 0.9, 0.0, 0.9) * (0.85 + 0.15 * rng.randf()))
					"wood":                                   # dziura z jasnym przełomem drewna
						if rr < 0.3:
							c = Color(0.03, 0.02, 0.015, 1.0)
						elif rr < 0.66:
							c = Color(0.66, 0.5, 0.32, (1.0 - (rr - 0.3) / 0.36) * 0.8)
						elif rr < 1.0:
							c = Color(0.12, 0.08, 0.05, (1.0 - rr) / 0.34 * 0.3)
					"metal":                                  # wgniecina: ciemny środek, goły metal, rdzawa obwódka
						if rr < 0.22:
							c = Color(0.05, 0.05, 0.055, 1.0)
						elif rr < 0.5:
							c = Color(0.78, 0.77, 0.74, 0.85 - (rr - 0.22) / 0.28 * 0.35)
						elif rr < 1.0:
							c = Color(0.32, 0.16, 0.07, (1.0 - rr) / 0.5 * 0.4)
				img.set_pixel(x, y, c)
		tex = ImageTexture.create_from_image(img)
	_hole_texs[kind] = tex
	return tex

## Decal 3D w punkcie `pos` (px) na powierzchni o normalnej `normal` (2D): rzut wzdłuż −normalnej, tylko na geometrię świata.
## `texs` — tekstury z generatora (`ImpactMarks.textures`: normalna i ORM dają głębię, którą łapie latarka; E1). `along` — kierunek lotu
## (2D): oś X dekala wzdłuż jego rzutu na powierzchnię, a `stretch` wydłuża ślad w tę stronę (owal, rysa); bez niego obrót z punktu.
func _mark(pos: Vector2, normal: Vector2, size_m: float, tex: Texture2D, depth: float, texs := {}, along := Vector2.ZERO, stretch := 1.0) -> Decal:
	var dcl := Decal.new()
	dcl.texture_albedo = texs.get("albedo", tex)
	if texs.has("normal"):
		dcl.texture_normal = texs["normal"]
	if texs.has("orm"):
		dcl.texture_orm = texs["orm"]
	dcl.size = Vector3(size_m * stretch, depth, size_m)
	dcl.cull_mask = VIEW.LAYER_WORLD
	dcl.upper_fade = Decal3D.DECAL_FADE
	dcl.lower_fade = Decal3D.DECAL_FADE
	dcl.normal_fade = 0.35 if not texs.is_empty() else 0.0     # nie zawija się na sąsiednią ścianę w narożniku
	var up := Vector3(normal.x, -normal.y, 0.0).normalized()
	var side := up.cross(Vector3(0, 0, 1)).normalized()
	var t2 := Vector2(-normal.y, normal.x)                       # styczna w płaszczyźnie gry (2D)
	if along.length() > 0.01 and absf(along.dot(t2)) > 0.01:
		if Vector2(side.x, -side.y).dot(along) < 0.0:
			side = -side                                         # oś X dekala w stronę lotu: wlot rysy z tyłu
		dcl.basis = Basis(side, up, side.cross(up)).orthonormalized()
	else:
		dcl.basis = Basis(side, up, side.cross(up)).orthonormalized().rotated(up, ImpactMarks.spin(pos) if not texs.is_empty() else randf() * TAU)
	dcl.position = Level3D.px_to_m(pos) + Vector3(0.0, 0.0, MARK_Z)
	if _marks_root == null or not is_instance_valid(_marks_root):
		_marks_root = Node3D.new()
		_marks_root.name = "ImpactMarks"
		_view._world.add_child(_marks_root)
	_marks_root.add_child(dcl)
	_track_dug_mark(dcl, pos, normal)
	return dcl

## Odprysk na czole bryły (IMPACT_MARKS_PLAN.md E1, `ImpactMarks.FRONT_*`): dekal rzutowany od kamery (−Z) na przód kafla trafienia, przy
## krawędzi, w którą weszła kula — dziecko śladu `parent` (znika i gaśnie razem z nim). Tylko kafle z czołem (`FRONT_TILES`) i strefy
## wydobycia; w strefie przekroju czoło to ściana przekroju (`Front3D.LAYER_WALL`, przód na `SHELL_Z`).
func _front_mark(parent: Decal, pos: Vector2, normal: Vector2, size_m: float, texs: Dictionary) -> void:
	if texs.is_empty():
		return
	var under := pos - normal.normalized() * 2.0
	var c := floori(under.x / 16.0)
	var r := floori(under.y / 16.0)
	var tile := String(_view._level.call("tile_char_at", pos, normal)) if _view._level != null and _view._level.has_method("tile_char_at") else ""
	if not (tile in ImpactMarks.FRONT_TILES) and not parent.has_meta("under"):
		return
	var zf := Shell3D.front_z(c, r)
	var f := Decal.new()
	f.texture_albedo = texs["albedo"]
	f.texture_normal = texs.get("normal")
	f.texture_orm = texs.get("orm")
	f.size = Vector3(size_m, 0.3, size_m)
	f.cull_mask = VIEW.LAYER_WORLD | (Front3D.LAYER_WALL if zf > Level3D.DEPTH_FRONT + 0.01 else 0)
	f.upper_fade = Decal3D.DECAL_FADE
	f.lower_fade = Decal3D.DECAL_FADE
	f.normal_fade = 0.35
	var side := Vector3(1, 0, 0)
	var up := Vector3(0, 0, 1)
	f.basis = Basis(side, up, side.cross(up)).rotated(up, ImpactMarks.spin(pos + Vector2(3, 1)))
	var at := pos - normal.normalized() * (size_m * ImpactMarks.FRONT_IN / VIEW.PX)
	_marks_root.add_child(f)
	f.global_position = Level3D.px_to_m(at) + Vector3(0.0, 0.0, zf)
	parent.set_meta("front", f)
	parent.tree_exiting.connect(f.queue_free)

## Rodzaj śladu w punkcie: strefa wydobycia — materiał komórki (skała, ziemia, żwir), kafel mapy — wygląd (`ImpactMarks.kind_for`).
func _mark_kind(pos: Vector2, normal: Vector2, surface: String) -> String:
	var under := pos - normal.normalized() * 2.0
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if z.has_method("rect_px") and (z.call("rect_px") as Rect2).has_point(under) and bool(z.call("solid_at_px", under)):
			var m := String(z.call("material_at_px", under))
			return "rock" if m in ["rock", "vein", "ore"] else "dirt"
	var tile := String(_view._level.call("tile_char_at", pos, normal)) if _view._level != null and _view._level.has_method("tile_char_at") else ""
	var ug := bool(_view._level.call("is_underground", pos)) if _view._level != null and _view._level.has_method("is_underground") else false
	return ImpactMarks.kind_for(tile, surface, ug)

func _hole_limit() -> int:
	return max_holes if max_holes > 0 else ImpactMarks.limit(Settings.quality_idx)

## Najstarszy ślad gaśnie przez 1 s i znika (zamiast znikać od razu, także w kadrze).
func _retire_mark(d) -> void:
	if not is_instance_valid(d):
		return
	var tw := (d as Node).create_tween()
	tw.tween_property(d, "modulate:a", 0.0, 1.0)
	var fr = (d as Node).get_meta("front") if (d as Node).has_meta("front") else null
	if fr != null and is_instance_valid(fr):
		tw.parallel().tween_property(fr, "modulate:a", 0.0, 1.0)
	tw.tween_callback((d as Node).queue_free)

## Ślad na skale strefy wydobycia (D5) zapamiętany przy strefie: komórka pod nim może zostać wykopana, a dekal wisiałby w powietrzu albo
## kładł się na nowej ścianie wykopu. Punkt pod śladem: 2 px w głąb powierzchni (jak `level.surface_at_hit`).
func _track_dug_mark(dcl: Decal, pos: Vector2, normal: Vector2) -> void:
	var under := pos - normal.normalized() * 2.0
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if (z as Node2D) != null and z.has_method("rect_px") and (z.call("rect_px") as Rect2).grow(4.0).has_point(under):
			dcl.set_meta("under", under)
			var id: int = z.get_instance_id()
			if not _marks_dug.has(id):
				_marks_dug[id] = []
			(_marks_dug[id] as Array).append(dcl)
			return

## Po przebudowie siatki strefy: ślady, pod którymi nie ma już skały, znikają.
func _prune_dug_marks(z: Node) -> void:
	var lst: Array = _marks_dug.get(z.get_instance_id(), [])
	if lst.is_empty():
		return
	var keep: Array = []
	for d in lst:
		if not is_instance_valid(d):
			continue
		if bool(z.call("solid_at_px", (d as Node).get_meta("under"))):
			keep.append(d)
		else:
			var i := _holes.find(d)
			if i >= 0:
				_holes.remove_at(i)
				_hole_pts.remove_at(i)
				_hole_kinds.remove_at(i)
			_scorches.erase(d)
			(d as Node).queue_free()
	_marks_dug[z.get_instance_id()] = keep

## Wszystkie ślady po kulach i osmalenia znikają (zmiana mapy, wipe, nowa misja; IMPACT_MARKS_PLAN.md E0). Punkt kontrolny bossa ich nie rusza.
func clear_marks() -> void:
	if _marks_root != null and is_instance_valid(_marks_root):
		for ch in _marks_root.get_children():
			ch.queue_free()
	_holes.clear()
	_hole_pts.clear()
	_hole_kinds.clear()
	_pellets.clear()
	_scorches.clear()
	_marks_dug.clear()
	if _view._damp != null and is_instance_valid(_view._damp):
		_view._damp.clear()
	for m in _view._dropped_mags:
		if is_instance_valid(m["node"]):
			(m["node"] as Node).queue_free()
	_view._dropped_mags.clear()

## Liczba śladów w scenie (testy): [po kulach, osmalenia].
func marks_count() -> Vector2i:
	return Vector2i(_holes.size(), _scorches.size())

## Wołane z `Vfx.impact`: ślad po kuli w murze, gruncie, blasze (ciecze bez śladu — Vfx tego pilnuje).
## Od D4 ślad zależy od powierzchni (`_hole_tex_for`): beton — krater z jasnym pyłem, ziemia — większa, miękka ciemna plama,
## drewno — ciemna dziura z jasnym, poszarpanym przełomem, blacha — mała wgniecina z gołym metalem i rdzawą obwódką.
## Od E1 (IMPACT_MARKS_PLAN.md): rodzaj z wyglądu kafla (`_mark_kind`), tekstury z generatora z normalną i ORM w 3 wariantach (wariant
## i obrót z punktu), średnica z kalibru (`size`), owal i rysa wg kąta padania (`dir`), śrut — gniazdo zamiast wielu dziurek, seria w jeden
## punkt powiększa stary ślad zamiast dokładać nowe, limit wg jakości, najstarszy gaśnie.
func mark_hit(pos: Vector2, normal: Vector2, surface: String, dir := Vector2.ZERO, size := 1.0) -> void:
	var kind := _mark_kind(pos, normal, surface)
	var inc: Array = ImpactMarks.incidence(dir, normal, kind)
	var graze := bool(inc[1])
	var pellet := size < 0.6
	var texs: Dictionary = ImpactMarks.textures(ImpactMarks.hole_name(kind, graze, false, ImpactMarks.variant(pos, 6)))
	if texs.is_empty():                                             # brak tekstur generatora — dawny ślad
		_push_hole(_mark(pos, normal, HOLE_M * float(HOLE_SIZE.get(surface, 1.0)) * randf_range(0.8, 1.2), _hole_tex_for(surface), 0.12), pos, kind)
		return
	var d_m := ImpactMarks.hole_size(kind, size) * (0.9 + 0.2 * float(ImpactMarks.variant(pos, 5, 1)) / 4.0)
	if pellet and _pellet_mark(pos, normal, kind):
		return
	if not graze and not pellet:
		var mi := ImpactMarks.merge_index(_hole_pts, _hole_kinds, pos, kind, d_m / VIEW.PX)
		if mi >= 0 and is_instance_valid(_holes[mi]):
			var old := _holes[mi] as Decal
			var base := float(old.get_meta("base", old.size.z))
			var k := minf(ImpactMarks.MERGE_GROW, base * ImpactMarks.MERGE_MAX / maxf(old.size.z, 0.001))
			if k > 1.0:
				old.size = Vector3(old.size.x * k, old.size.y, old.size.z * k)
			return
	var stretch := float(inc[0]) * (1.6 if graze else 1.0)
	var d := _mark(pos, normal, d_m, null, 0.12, texs, dir if (graze or stretch > 1.05) else Vector2.ZERO, minf(stretch, ImpactMarks.STRETCH_MAX))
	d.set_meta("base", d_m)
	_front_mark(d, pos, normal, d_m * ImpactMarks.FRONT_SCALE,
		texs if not graze else ImpactMarks.textures(ImpactMarks.hole_name(kind, false, false, ImpactMarks.variant(pos, 6))))
	_push_hole(d, pos, kind)
	if pellet:
		_pellet_note(pos, kind, d)

func _push_hole(d: Decal, pos: Vector2, kind: String) -> void:
	_holes.append(d)
	_hole_pts.append(pos)
	_hole_kinds.append(kind)
	var lim := _hole_limit()
	while _holes.size() > lim:
		_retire_mark(_holes.pop_front())
		_hole_pts.remove_at(0)
		_hole_kinds.remove_at(0)

func _pellet_key(pos: Vector2, kind: String) -> String:
	return "%d,%d:%s" % [floori(pos.x / 16.0), floori(pos.y / 16.0), kind]

## Śrucina w kafel, w który ten sam strzał trafił już CLUSTER_AT − 1 razy (w 0,12 s): zamiast kolejnej dziurki jedno gniazdo śrutu na
## środku skupienia (pojedyncze dziurki znikają). Gniazdo już jest — śrucina nic nie dokłada. True — ślad załatwiony.
func _pellet_mark(pos: Vector2, normal: Vector2, kind: String) -> bool:
	var now := _view._life
	for k in _pellets.keys():
		if now - float(_pellets[k][0]) > 0.12:
			_pellets.erase(k)
	var key := _pellet_key(pos, kind)
	if not _pellets.has(key):
		return false
	var e: Array = _pellets[key]
	e[1] = int(e[1]) + 1
	if e[3] != null:
		return true
	if int(e[1]) < ImpactMarks.CLUSTER_AT:
		return false
	var mid := pos
	for it in e[2]:
		mid += it[1] as Vector2
	mid /= float((e[2] as Array).size() + 1)
	for it in e[2]:
		var d = it[0]
		var i := _holes.find(d)
		if i >= 0:
			_holes.remove_at(i)
			_hole_pts.remove_at(i)
			_hole_kinds.remove_at(i)
		if is_instance_valid(d):
			(d as Node).queue_free()
	var texs: Dictionary = ImpactMarks.textures(ImpactMarks.hole_name(kind, false, true, ImpactMarks.variant(mid, 4)))
	var c := _mark(mid, normal, ImpactMarks.CLUSTER_M, null, 0.12, texs)
	_front_mark(c, mid, normal, ImpactMarks.CLUSTER_M * ImpactMarks.FRONT_SCALE, texs)
	_push_hole(c, mid, "cluster:" + kind)
	e[3] = c
	e[2] = []
	return true

func _pellet_note(pos: Vector2, kind: String, d: Decal) -> void:
	var key := _pellet_key(pos, kind)
	if not _pellets.has(key):
		_pellets[key] = [_view._life, 1, [[d, pos]], null]
	else:
		(_pellets[key][2] as Array).append([d, pos])

const SCORCH_DEPTH := 0.3                  ## m: głębokość rzutu osmalenia (od E2; było 0,5 i czerniło stopy wrogów na osmaleniu)
const SCORCH_GLOW := 2.4                   ## energia emisji żaru tuż po wybuchu
const SCORCH_GLOW_S := 3.5                 ## s: żar gaśnie
const SOOT_ALPHA := 0.55                   ## krycie sadzy po plamie ognia (E3)

## Wołane z `Vfx.explosion` (IMPACT_MARKS_PLAN.md E2): osmalenie na każdej powierzchni w zasięgu fali (`ImpactMarks.blast_marks`: grunt,
## ściana, strop — jedno na płaszczyznę), tekstura wg rodzaju (ziemia — krater z wałem, beton i skała — sadza z odpryskiem i dziobakami,
## blacha — wgniecenia, drewno — zwęglenie), żar w środku gasnący przez kilka sekund, dwa obłoczki dymu znad osmalenia; przy `frag`
## dziobaki odłamków na ścianach i stropie dalej od wybuchu. Ciecze bez śladu. Bez tekstur generatora — dawna plama sadzy na gruncie.
func mark_blast(pos: Vector2, radius_px: float, frag := true) -> void:
	if _view._level == null or not (_view._level is Node2D):
		return
	var space := (_view._level as Node2D).get_world_2d().direct_space_state
	var q := clampi(Settings.quality_idx, 0, 2)
	var pts: Array = ImpactMarks.blast_marks(space, pos, radius_px, int(ImpactMarks.BLAST_RAYS[q]), VIEW.PX)
	var first := true
	for g in pts:
		var p: Vector2 = g["pos"]
		var n: Vector2 = g["normal"]
		if n.is_zero_approx():                 # trafienie bez normalnej nie wyznacza płaszczyzny osmalenia
			continue
		var srf := String(_view._level.call("surface_at_hit", p, n)) if _view._level.has_method("surface_at_hit") else "concrete"
		if srf in ["water", "mud", "oil"]:
			continue
		var kind := _mark_kind(p, n, srf)
		var texs: Dictionary = ImpactMarks.textures(ImpactMarks.scorch_name(kind, ImpactMarks.variant(p, 4, 3)))
		if texs.is_empty():
			if n.dot(Vector2.UP) > 0.7:
				mark_scorch(p, radius_px * (1.0 - p.distance_to(pos) / radius_px * 0.6))
			continue
		var d := _mark(p, n, float(g["size_m"]), null, SCORCH_DEPTH, texs)
		d.upper_fade = 0.4
		_front_mark(d, p, n, float(g["size_m"]) * 0.8, texs)          # sadza na czole bryły przy krawędzi (bok ściany kamera widzi krawędzią)
		if texs.has("emission"):
			d.texture_emission = texs["emission"]
			d.emission_energy = SCORCH_GLOW
			var tw := d.create_tween()
			tw.tween_property(d, "emission_energy", 0.0, SCORCH_GLOW_S).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		_push_scorch(d)
		if first:
			first = false
			var lvl := _view._level
			get_tree().create_timer(0.45).timeout.connect(func() -> void:
				if is_instance_valid(lvl):
					Vfx.puff(lvl, p, n, Color(0.14, 0.13, 0.12, 0.45), 1.3)
					Vfx.puff(lvl, p + Vector2(n.y, -n.x) * 6.0, n, Color(0.12, 0.11, 0.1, 0.35), 1.0))
	if not frag:
		return
	for pk in ImpactMarks.pock_marks(space, pos, radius_px):
		var pp: Vector2 = pk["pos"]
		var pn: Vector2 = pk["normal"]
		var srf2 := String(_view._level.call("surface_at_hit", pp, pn)) if _view._level.has_method("surface_at_hit") else "concrete"
		if srf2 in ["water", "mud", "oil"]:
			continue
		var tx: Dictionary = ImpactMarks.textures("pock_%d" % int(pk["v"]))
		if tx.is_empty():
			continue
		var pd := _mark(pp, pn, ImpactMarks.POCK_M, null, 0.12, tx)
		_front_mark(pd, pp, pn, ImpactMarks.POCK_M * ImpactMarks.FRONT_SCALE, tx)
		_push_hole(pd, pp, "pock")

## Sadza po plamie ognia (fire_patch.gd, IMPACT_MARKS_PLAN.md E3): przygaszone osmalenie bez żaru i dziobaków na podłodze pod ogniem;
## kolejne plamy w tym samym miejscu (strumień HKM-9) nie dokładają dekali.
func mark_soot(pos: Vector2, width_px: float) -> void:
	if _view._level == null or not (_view._level is Node2D):
		return
	var q := PhysicsRayQueryParameters2D.create(pos + Vector2(0, -4), pos + Vector2(0, 24), Layers.FLOOR)
	var hit := (_view._level as Node2D).get_world_2d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	var p: Vector2 = hit["position"]
	var n: Vector2 = hit["normal"]
	var size_m := clampf(width_px * VIEW.PX, 0.6, 1.6)
	for s in _scorches:
		if is_instance_valid(s) and bool((s as Node).get_meta("soot", false)) and ((s as Node).get_meta("px", Vector2.INF) as Vector2).distance_to(p) < size_m / VIEW.PX * 0.45:
			return
	var srf := String(_view._level.call("surface_at_hit", p, n)) if _view._level.has_method("surface_at_hit") else "concrete"
	if srf in ["water", "mud", "oil"]:
		return
	var texs: Dictionary = ImpactMarks.textures(ImpactMarks.scorch_name(_mark_kind(p, n, srf), ImpactMarks.variant(p, 4, 5)))
	if texs.is_empty():
		return
	var only := {"albedo": texs["albedo"], "normal": texs.get("normal"), "orm": texs.get("orm")}
	var d := _mark(p, n, size_m, null, SCORCH_DEPTH, only)
	d.upper_fade = 0.4
	d.modulate = Color(1, 1, 1, SOOT_ALPHA)
	d.set_meta("soot", true)
	d.set_meta("px", p)
	_push_scorch(d)

func _push_scorch(d: Decal) -> void:
	_scorches.append(d)
	var lim := ImpactMarks.scorch_limit(Settings.quality_idx)
	while _scorches.size() > lim:
		_retire_mark(_scorches.pop_front())

## Wołane z `Vfx.explosion` do E2 (dziś zapas bez tekstur generatora i test): osmalenie gruntu pod wybuchem, średnica wg zasięgu fali (`radius_px`).
func mark_scorch(pos: Vector2, radius_px: float) -> void:
	if _scorch_tex == null:
		_scorch_tex = _make_mark_tex(true)
	var d := _mark(pos, Vector2.UP, clampf(radius_px * VIEW.PX * 0.5, 0.6, 2.5), _scorch_tex, 0.5)        # WRATH-4 (48 px): ok. 2 m
	_scorches.append(d)
	while _scorches.size() > MAX_SCORCH:
		var old = _scorches.pop_front()
		if is_instance_valid(old):
			(old as Node).queue_free()

## Wołane z `Vfx.casing`: łuska jako mosiężny (śrutowa: czerwony) walec 3D podążający za ciałem fizycznym 2D; rysunek 2D jest chowany.
## Wymiary naturalne względem broni (ta ma od 1.7.213 naturalną skalę): łuska karabinowa ok. 42 × 13 mm, śrutowa kal. 12 ok. 72 × 21 mm.
## Ciało fizyczne jest większe od bryłki, więc ta leży niżej o różnicę — inaczej łuska wisiałaby nad ziemią.
func mirror_casing(body: RigidBody2D, big: bool) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0105 if big else 0.0065
	cm.bottom_radius = cm.top_radius
	cm.height = 0.072 if big else 0.042
	mi.set_meta("drop", (1.0 if big else 0.5) * VIEW.PX - cm.top_radius)
	cm.radial_segments = 8
	cm.rings = 0
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.12, 0.1) if big else Color(0.8, 0.6, 0.25)
	m.metallic = 0.2 if big else 0.85
	m.roughness = 0.6 if big else 0.32
	mi.material_override = m
	mi.layers = VIEW.LAYER_ACTORS
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view._world.add_child(mi)
	body.modulate = Color(1, 1, 1, 0)
	if _view._casings.has(body.get_instance_id()) and is_instance_valid(_view._casings[body.get_instance_id()][1]):
		(_view._casings[body.get_instance_id()][1] as Node).queue_free()       # ogólna bryłka z `mirror_debris`
	_view._casings[body.get_instance_id()] = [body, mi, randf_range(-0.5, 0.5)]

## Niewypał 40 mm (Vfx.dud): oliwkowy granat — walec 4 × 10 cm z mosiężnym denkiem, prowadzony przez ciało 2D jak łuska.
func mirror_dud(body: RigidBody2D) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.02
	cm.height = 0.1
	cm.radial_segments = 10
	cm.rings = 0
	mi.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.27, 0.3, 0.17)
	m.metallic = 0.3
	m.roughness = 0.55
	mi.material_override = m
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.0205
	bm.bottom_radius = 0.0205
	bm.height = 0.03
	bm.radial_segments = 10
	bm.rings = 0
	base.mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.72, 0.55, 0.25)
	bmat.metallic = 0.85
	bmat.roughness = 0.35
	base.material_override = bmat
	base.position = Vector3(0.0, -0.035, 0.0)
	mi.add_child(base)
	for g in [mi, base]:
		(g as GeometryInstance3D).layers = VIEW.LAYER_ACTORS
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("drop", 1.0 * VIEW.PX - cm.top_radius)
	_view._world.add_child(mi)
	body.modulate = Color(1, 1, 1, 0)
	if _view._casings.has(body.get_instance_id()) and is_instance_valid(_view._casings[body.get_instance_id()][1]):
		(_view._casings[body.get_instance_id()][1] as Node).queue_free()       # ogólna bryłka z `mirror_debris`
	_view._casings[body.get_instance_id()] = [body, mi, randf_range(-0.2, 0.2)]

func _sync_casings() -> void:
	for id in _view._casings.keys():
		var cs: Array = _view._casings[id]
		if not is_instance_valid(cs[0]) or (cs[0] as Node).is_queued_for_deletion():
			if is_instance_valid(cs[1]):
				(cs[1] as Node).queue_free()
			_view._casings.erase(id)
			continue
		var b := cs[0] as RigidBody2D
		var mi := cs[1] as Node3D
		var lies := b.sleeping                                     # leżące (dziesiątki łusek) już się nie ruszają
		var at := b.global_position if lies else SmoothPos.of(b)
		var turn := b.global_rotation if lies else SmoothPos.angle(b)
		mi.position = Level3D.px_to_m(at) + Vector3(0.0, -float(mi.get_meta("drop", 0.0)) - _sink_step(mi, b), 0.35 + float(cs[2]) * 0.3)
		mi.rotation = Vector3(float(cs[2]), 0.0, -turn + (float(cs[3]) if cs.size() > 3 else PI * 0.5))       # łuska: walec wzdłuż osi łuski 2D; szczątek: płasko
		if cs.size() > 5 and float(mi.get_meta("sink", 0.0)) > 0.0:
			if not mi.visible:                                 # bryła utonęła w basenie Pijawki: znika, a nie wraca jako gruz na tafli
				mi.queue_free()
				b.queue_free()
				_view._casings.erase(id)
			continue
		var age := Time.get_ticks_msec() - int(cs[5]) if cs.size() > 5 else 0
		if cs.size() > 5 and (age > 600 and (b.sleeping or b.linear_velocity.length() < View3DRubble.CHUNK_REST_V and absf(b.angular_velocity) < 0.5)
				or age > View3DRubble.CHUNK_SETTLE_S * 1000.0):
			_view.rubble3d._settle_chunk(cs)                                  # bryła pre-fraktury leży: do gruzu
			_view._casings.erase(id)

## Łuski, odłamki i szczątki, które spadły do basenu Pijawki, toną: obraz schodzi pod taflę i znika, ciało 2D zostaje na dnie [m].
const SINK_V := 0.5                      ## m/s
const SINK_M := 0.45
func _sink_step(mi: Node3D, b: RigidBody2D) -> float:
	if _view._leechfx.is_empty():
		return 0.0
	var s := float(mi.get_meta("sink", 0.0))
	if s <= 0.0 and (b.linear_velocity.length() > 40.0 or _view._leech_water_at(b.global_position + Vector2(0.0, 3.0)) == null):
		return 0.0
	s = minf(s + get_process_delta_time() * SINK_V, SINK_M)
	mi.set_meta("sink", s)
	mi.visible = s < SINK_M
	return s
