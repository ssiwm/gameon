extends Node
## Strefy wydobycia w widoku 3D (część `view3d.gd`; symulacja: dig_zone.gd): siatki skały przebudowywane po kawałku, urobek na dnie, stemple, pył w snopie
## latarki, kapanie ze stropu, znak i wejście strefy, znajdźki i szczeliny w skale.

const VIEW := preload("res://scripts/view3d.gd")
const View3DRubble := preload("res://scripts/view3d_rubble.gd")
const Level3D := preload("res://scripts/level3d.gd")
const RockMat3D := preload("res://scripts/rockmat3d.gd")
const Shell3D := preload("res://scripts/shell3d.gd")
const Timber3D := preload("res://scripts/timber3d.gd")
const Wetland3D := preload("res://scripts/wetland3d.gd")
const Building3D := preload("res://scripts/building3d.gd")
const DigZone := preload("res://scripts/dig_zone.gd")
const DigGround := preload("res://scripts/dig_ground.gd")
const DigEntrance3D := preload("res://scripts/dig_entrance3d.gd")
const Rockskin3D := preload("res://scripts/rockskin3d.gd")
const Front3D := preload("res://scripts/front3d.gd")
const PipeWarm := preload("res://scripts/pipe_warm.gd")

var _view: VIEW               ## właściciel: wspólny stan widoku i pozostałe części

# ---------------------------------------------------------------- strefy wydobycia (dig_zone.gd, DESTRUCTION_PLAN.md D5)

var _dig3d := {}                          ## id strefy → {"zone", "mis": [MeshInstance3D na fragment], "ver": PackedInt32Array}
var _dig_mat: Material                     ## ściany i przód stref (dig_ground.gd; bez tekstur — StandardMaterial3D jak grunt mapy)
var _dig_spoil_mat: Material
const DIG_MESH_PER_FRAME := 2             ## siatek fragmentów strefy na klatkę (1,8–3 ms każda od P1: plastry, szum, wagi); wybuch i reset kończą się w następnych klatkach
const DIG_SIGN_PICK := "res://art/char3d/gun_kilof.glb"   ## znak strefy: kilof wbity w skałę przy wejściu (model broni, długość 0,72 m)
const DIG_SIGN_PICK_K := 1.25            ## skala kilofa w znaku: 0,9 m jak prawdziwy (model broni jest mniejszy, bo siedzi w dłoni postaci)

## Skała stref wydobycia: siatka z konturu strefy (przód + ściany wykopu do tyłu bryły), przebudowywana tylko dla fragmentów, których wersja
## się zmieniła (najwyżej DIG_MESH_PER_FRAME na klatkę); za strefą tylna ściana wykopu. Materiał jak grunt mapy (`#`, triplanarny w metrach
## świata — bez szwów z sąsiednimi kaflami), z kolorem wierzchołków: odcień materiału komórki, ściany wykopu ciemnieją w głąb.
func _sync_dig_zones() -> void:
	if _view._geo_key == "":
		return
	var budget := DIG_MESH_PER_FRAME
	for z in get_tree().get_nodes_in_group("dig_zones"):
		var id: int = z.get_instance_id()
		var st: Dictionary = _dig3d.get(id, {})
		if st.is_empty() or (st["mis"] as Array).is_empty() or not is_instance_valid((st["mis"] as Array)[0]):
			if _dig_mat == null:
				_dig_mat = DigGround.material(false)
				_dig_spoil_mat = DigGround.material(true)
				if _dig_mat == null:
					var sm := (Level3D.make_pbr("terrain", 0.30, Color(0.20, 0.17, 0.14), 0.97, 1.0, 1.0, false, "organic")).duplicate() as StandardMaterial3D
					sm.vertex_color_use_as_albedo = true
					_dig_mat = sm
					_dig_spoil_mat = sm
			var rc: Rect2 = z.rect_px()
			var buried := Wetland3D._roofed(_view._rows, int(rc.get_center().x / 16.0), int(rc.position.y / 16.0), {})
			var mis: Array = []
			for ci in int(z.chunk_count()):
				var mi := MeshInstance3D.new()
				mi.name = "DigChunk%d" % ci          # czytelna nazwa każdego fragmentu (bez niej Godot nadaje drugiemu i dalszym @MeshInstance3D@…)
				mi.material_override = _dig_mat
				if buried:
					mi.set_instance_shader_parameter("dry", 1.0)
				mi.layers = VIEW.LAYER_WORLD
				_view._geo.add_child(mi)
				mis.append(mi)
			if not Rockskin3D.behind_zone(Rect2i(rc.position / 16.0, rc.size / 16.0)):   # przy skale z modeli biegnie ona też za strefą
				var back := MeshInstance3D.new()
				back.name = "DigBack"
				var bm := BoxMesh.new()
				bm.size = Vector3(rc.size.x * VIEW.PX, rc.size.y * VIEW.PX, 0.3)
				back.mesh = bm
				# tło wykopu: skała jak ściana tła podziemi (`Shell3D.back_rock`), nie mur — za ogniskiem w kieszeni strefy 1.1 i za czołem
				# strefy przy tunelu była cegła (zrzuty 2026-11-22)
				back.material_override = RockMat3D.rock_back_material()
				back.layers = VIEW.LAYER_WORLD
				back.position = Level3D.px_to_m(rc.get_center()) + Vector3(0.0, 0.0, -Level3D.DEPTH_BACK + 0.15)
				_view._geo.add_child(back)
			# strefa przy przekroju (koniec sali podziemi 1.3) sięga przodu przekroju — w jednym planie z podłogą i stropem. Do 1.7.616 cała
			# bryła stała w warstwie świata aż do SHELL_Z: nieodkopana skała 4,5 m przed graczem zasłaniała tunel czarnym prostokątem (latarka
			# świeci zza jej czoła), a ściany przekroju obok wygaszały się przy postaci (uwaga z gry 2026-11-19). Teraz w świecie jak każda
			# strefa (do DEPTH_FRONT), a przedłużenie do przekroju to ta sama siatka w warstwie ścian przekroju (`Front3D.wall_material`:
			# tekstura skały przekroju, wygaszanie na sylwetkach) z osobną bryłą cienia
			var c0 := int(rc.position.x / 16.0)
			var r0 := int(rc.position.y / 16.0)
			var zs := Shell3D.zone_front_z(c0, r0, int(rc.end.x / 16.0) - 1, int(rc.end.y / 16.0) - 1)
			var zf := Level3D.DEPTH_FRONT
			var shell: Array = []
			if zs > zf:
				var occ := Shell3D.zone_shell_occ(c0, r0, int(rc.end.x / 16.0) - 1, int(rc.end.y / 16.0) - 1)
				for ci in mis.size():
					var smi := MeshInstance3D.new()
					smi.name = "DigShell%d" % ci
					smi.material_override = Front3D.wall_material("#")
					smi.layers = Front3D.LAYER_WALL
					smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					smi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					smi.set_instance_shader_parameter("occ", occ)
					_view._geo.add_child(smi)
					var ssh := MeshInstance3D.new()
					ssh.name = "DigShellShadow%d" % ci
					ssh.layers = VIEW.LAYER_WORLD
					ssh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
					ssh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
					_view._geo.add_child(ssh)
					shell.append([smi, ssh])
			_build_dig_sign(z, zf)
			PipeWarm.shader(DIG_DUST_SHADER).get_rid()                     # mgła kompiluje się, gdy powstaje jej shader: pod planszą, nie przy pierwszym ciosie
			var ver := PackedInt32Array()
			ver.resize(mis.size())
			ver.fill(-1)
			st = {"zone": z, "mis": mis, "ver": ver, "zf": zf, "shell": shell, "zs": zs}
			_dig3d[id] = st
		var vers: PackedInt32Array = st["ver"]
		if st.has("spoil") and vers != z.chunk_ver:
			_settle_spoil(st, z)
		if st.get("spoil_dirty", false):
			_draw_spoil(st)
		var rebuilt := false
		for ci in vers.size():
			if budget > 0 and vers[ci] != int(z.chunk_ver[ci]):
				budget -= 1
				rebuilt = true
				vers[ci] = int(z.chunk_ver[ci])
				((st["mis"] as Array)[ci] as MeshInstance3D).mesh = z.chunk_mesh(ci, Level3D.PX, float(st.get("zf", Level3D.DEPTH_FRONT)), -Level3D.DEPTH_BACK)
				var sh: Array = st.get("shell", [])
				if ci < sh.size():
					var sm: ArrayMesh = z.chunk_mesh(ci, Level3D.PX, float(st["zs"]), float(st["zf"]))
					((sh[ci] as Array)[0] as MeshInstance3D).mesh = sm
					((sh[ci] as Array)[1] as MeshInstance3D).mesh = sm
		st["ver"] = vers
		if rebuilt:
			_view.marks3d._prune_dug_marks(z)                              # ślady na wykopanej skale znikają razem z nią (IMPACT_MARKS_PLAN.md E0)
		_sync_dig_glints(st, z)
		_sync_dig_props(st, z)
	for id in _dig3d.keys():
		var z = (_dig3d[id] as Dictionary)["zone"]
		if not is_instance_valid(z) or (z as Node).is_queued_for_deletion():
			_dig3d.erase(id)

## Stemple w wykopie (kopanie P2d, dig_zone.gd `props`): słup od spągu do stropu za płaszczyzną gry (postać przechodzi przed nim) i kapa
## w głąb tunelu nad głową, jak odrzwia w sztolni — tylko obraz, u każdego peera; zmiana listy (`props_ver`) przebudowuje modele strefy.
const DIG_PROP_Z := -0.9                  ## m: oś słupa w głąb (za postacią, w zasięgu snopu latarki)
const DIG_PROP_CAP := Vector2(-1.8, 0.5)  ## m: kapa od—do w głąb
const DIG_PROP_CAP_H := 0.16              ## m: grubość kapy

func _sync_dig_props(st: Dictionary, z: Node2D) -> void:
	var ver := int(z.props_ver)
	if int(st.get("props_ver", 0)) == ver:
		return
	st["props_ver"] = ver
	for n in st.get("props", []):
		if is_instance_valid(n):
			(n as Node).queue_free()
	var nodes: Array = []
	var wood := _view._timber_mat(Color(0.62, 0.5, 0.36))
	var wedge_wood := _view._prop_mat("plank", 0.9, Color(0.62, 0.5, 0.36))
	for pr: Vector3 in z.props:
		var top := Level3D.px_to_m(Vector2(pr.x, pr.y))
		var bot := Level3D.px_to_m(Vector2(pr.x, pr.z))
		var h := maxf(top.y - bot.y - DIG_PROP_CAP_H, 0.3)
		var root := Node3D.new()
		root.name = "DigProp"
		root.position = Vector3(bot.x, bot.y, 0.0)
		var post := MeshInstance3D.new()
		post.mesh = Timber3D.timber_box(Vector3(View3DRubble.SUPPORT_W, h, View3DRubble.SUPPORT_W))
		post.material_override = wood
		post.position = Vector3(0.0, h * 0.5, DIG_PROP_Z)
		post.rotation = Vector3(0.0, 0.3, 0.02)
		post.layers = VIEW.LAYER_WORLD
		root.add_child(post)
		var cap := MeshInstance3D.new()
		cap.mesh = Timber3D.timber_box(Vector3(0.3, DIG_PROP_CAP_H, DIG_PROP_CAP.y - DIG_PROP_CAP.x))
		cap.material_override = wood
		cap.position = Vector3(0.0, h + DIG_PROP_CAP_H * 0.5, (DIG_PROP_CAP.x + DIG_PROP_CAP.y) * 0.5)
		cap.layers = VIEW.LAYER_WORLD
		root.add_child(cap)
		var wedge := MeshInstance3D.new()                            # klin między słupem a kapą — po nim widać, że stempel jest wbity
		var wm := PrismMesh.new()
		wm.size = Vector3(0.24, 0.1, 0.16)
		wedge.mesh = wm
		wedge.material_override = wedge_wood
		wedge.position = Vector3(0.0, h - 0.05, DIG_PROP_Z + 0.16)
		wedge.rotation = Vector3(PI, 0.0, 0.0)
		wedge.layers = VIEW.LAYER_WORLD
		root.add_child(wedge)
		_view._geo.add_child(root)
		nodes.append(root)
	st["props"] = nodes

## Urobek (kopanie P1): bryłki wykopanego materiału na dnie wykopu — tylko obraz, u każdego peera z widokiem 3D (bez kolizji i sieci;
## dołączający widzi wykop bez starego urobku). Woła je dig_zone.gd `_hit_rpc`. Zmiana strefy (cios, osypisko, wybuch, wipe) przesuwa
## bryłki na nowe dno albo zabiera zasypane (`_settle_spoil`); najstarsze znikają ponad DIG_SPOIL_MAX.
const DIG_SPOIL_MAX := 160                ## bryłek na strefę
const DIG_SPOIL_SIZE := Vector2(0.28, 0.6)   ## skala bryły z `fracture_rock` (kamień zawału, ok. 0,4 m) — grudy i okruchy 12–25 cm
const DIG_SPOIL_DARK := 0.25             ## urobek ciemniejszy od przodu skały (luźny, w cieniu dna)
const DIG_SPOIL_FALL := 200.0             ## px: najdalej w dół od miejsca ciosu do dna

func dig_spoil(z: Node2D, at: Vector2, out: Vector2, mat: int, n: int) -> void:
	var st: Dictionary = _dig3d.get(z.get_instance_id(), {})
	if st.is_empty():
		return
	var sp: Array = st.get("spoil", [])
	var zf: float = st.get("zf", Level3D.DEPTH_FRONT)
	for k in n:
		var f: Variant = _spoil_floor(z, at + out * randf_range(2.5, 6.0) + Vector2(randf_range(-3.0, 3.0), 0.0))
		if f == null:
			continue
		sp.append({"p": f, "z": zf - 0.1 - pow(randf(), 1.6) * 1.6, "b": Basis.from_euler(Vector3(randf() * TAU, randf() * TAU, randf() * TAU)),
			"s": randf_range(DIG_SPOIL_SIZE.x, DIG_SPOIL_SIZE.y), "v": randi() % 3, "c": DigZone.Mats.tint(mat),
			"w": Color(1.0 if mat == DigZone.Mats.code("gravel") else 0.0, 1.0 if mat >= DigZone.Mats.code("rock") else 0.0, 0.0, 0.0)})
	while sp.size() > DIG_SPOIL_MAX:
		sp.pop_front()
	st["spoil"] = sp
	st["spoil_dirty"] = true

## Dno pod punktem `p` (px świata): pierwszy piksel nad skałą strefy; null — punkt w skale albo spadłby poza strefę.
func _spoil_floor(z: Node2D, p: Vector2) -> Variant:
	if z.solid_at_px(p):
		return null
	var rc: Rect2 = z.rect_px().grow(4.0)
	var q := p
	for _i in int(DIG_SPOIL_FALL):
		if z.solid_at_px(q + Vector2(0.0, 1.0)):
			return q
		q.y += 1.0
		if not rc.has_point(q):
			return null
	return null

## Po zmianie strefy: bryłka w skale (zasypana, wipe) znika, bez podparcia spada na nowe dno.
func _settle_spoil(st: Dictionary, z: Node2D) -> void:
	var sp: Array = st["spoil"]
	var keep: Array = []
	for piece in sp:
		var f: Variant = _spoil_floor(z, (piece["p"] as Vector2) - Vector2(0.0, 1.0))
		if f != null:
			piece["p"] = f
			keep.append(piece)
	st["spoil"] = keep
	st["spoil_dirty"] = true

func _draw_spoil(st: Dictionary) -> void:
	st["spoil_dirty"] = false
	var rocks := _view.rubble3d._fracture_meshes("rubble")
	if rocks.is_empty():
		return
	var mmis: Array = st.get("spoil_mm", [])
	if mmis.is_empty():
		for k in 3:
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "DigSpoil%d" % k
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.use_custom_data = true
			mm.mesh = rocks[k % rocks.size()]
			mmi.multimesh = mm
			mmi.material_override = _dig_spoil_mat             # te same skany co ściany wykopu (materiał z danych instancji, odcień z koloru)
			mmi.layers = VIEW.LAYER_WORLD
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_view._geo.add_child(mmi)
			mmis.append(mmi)
		st["spoil_mm"] = mmis
	var by_v: Array = [[], [], []]
	for piece in st["spoil"]:
		(by_v[int(piece["v"])] as Array).append(piece)
	for k in 3:
		var mm := (mmis[k] as MultiMeshInstance3D).multimesh
		var list: Array = by_v[k]
		mm.instance_count = list.size()
		for i in list.size():
			var piece: Dictionary = list[i]
			var sc: float = piece["s"]
			var pos := Level3D.px_to_m(piece["p"] as Vector2)
			pos.z = piece["z"]
			pos.y += sc * 0.35                                   # bryła leży na dnie, nie w nim
			mm.set_instance_transform(i, Transform3D((piece["b"] as Basis).scaled(Vector3.ONE * sc), pos))
			mm.set_instance_color(i, (piece["c"] as Color).darkened(DIG_SPOIL_DARK))
			mm.set_instance_custom_data(i, piece["w"])

## Pył w powietrzu wykopu (kopanie P2a): bryła mgły wolumetrycznej (`FogVolume`, jak dym — działa przy jakości MEDIUM i HIGH, na LOW
## zostają cząsteczki z `_hit_rpc`) w miejscu ciosu, przez całą głębokość wykopu — tam, gdzie przed nią jest skała, mgły nie widać, więc
## bryła nie wychodzi przed przód strefy. Kolejne ciosy w pobliżu zagęszczają tę samą bryłę (seria = gęstniejąca chmura), a pył opada:
## gęstość maleje wykładniczo (po 20 s zostaje kilka procent), bryła lekko osiada. Najjaśniej w snopie latarki — mgła łapie jej światło.
## Tylko obraz u każdego peera z widokiem 3D (bez sieci, bez wpływu na widoczność AI).
## Kamera świata ma przesunięty frustum, a mgła wolumetryczna Godota liczy się jak dla symetrycznego (bryła symetryczna `fog_sym` tylko
## w pogodzie MGŁA, +1,6 ms): mała bryła pokazywała się metr niżej, a światło latarki liczyło się w złym miejscu (zrzuty 2026-11-14,
## shots_digp2). Dlatego bryła stoi przesunięta o błąd mapowania (`_fog_skew`) — widać ją w miejscu ciosu — i nie rozprasza światła
## (albedo czarne), tylko świeci emisją ze stożków latarek graczy liczonych w shaderze (`DIG_DUST_SHADER`) — widać snop w pyle.
const DIG_DUST_MAX := 4                   ## brył naraz (wszystkie strefy); nowa ponad limit zastępuje najrzadszą
const DIG_DUST_JOIN := 1.6                ## m: cios bliżej środka bryły zagęszcza ją zamiast tworzyć nową
const DIG_DUST_HIT := 0.14                ## gęstość z jednego ciosu kilofem (broń biała × 0,5; materiał × udział pyłu z dig_materials.gd)
const DIG_DUST_CAP := 0.6               ## jak pogoda MGŁA (0,35) i ponad: przy większej pył tylko pochłania latarkę zamiast świecić w snopie
const DIG_DUST_LIGHT := 0.45             ## rozjaśnienie koloru pyłu z dig_materials.gd (tam ciemny pod cząsteczki) — jasny pył rozprasza światło
const DIG_DUST_TAU := 7.0                 ## s: stała zaniku (e^(−20/7) ≈ 6% po 20 s)
const DIG_DUST_SINK := 0.025              ## m/s: osiadanie środka bryły
const DIG_DUST_SIZE := Vector2(3.0, 2.6)  ## m: bryła przy pierwszym ciosie (rośnie do ×1,4 z gęstością)
const DIG_DUST_RISE := 0.5               ## m: środek bryły nad miejscem ciosu
const DIG_DUST_GLOW := 1.2                ## jasność pyłu w snopie latarki (emisja × kolor; mgła sama nie bierze światła — patrz niżej)
const DIG_DUST_CONE := Vector2(0.80, 0.96)   ## cos kąta od osi snopu: od tej wartości pył zaczyna świecić, od tej — w pełni
const DIG_DUST_RANGE := 7.0               ## m: zasięg snopu w pyle
const DIG_DUST_TORCH := Color(1.0, 0.8, 0.55)   ## barwa żarówki latarki (4,5 V, ciepła) — pył w snopie jest ciepły, nie szary
var _dig_dust: Array = []                 ## {"fv": FogVolume, "d": gęstość, "p": Vector3 środek, "z": głębokość}

func dig_dust(z: Node2D, at: Vector2, mat: int, k: float) -> void:
	var st: Dictionary = _dig3d.get(z.get_instance_id(), {})
	if st.is_empty() or _view._geo == null:
		return
	var key := DigZone.Mats.key_of(mat)
	var dc: Color = DigZone.Mats.MATS[key]["dust"]
	var add := DIG_DUST_HIT * k * clampf(dc.a / 0.16, 0.6, 1.4)
	var zf: float = st.get("zf", Level3D.DEPTH_FRONT)
	var pos := Level3D.px_to_m(at) + Vector3(0.0, DIG_DUST_RISE, 0.0)   # pył wznosi się z czoła na wysokość głowy, tam, gdzie świeci latarka
	pos.z = (zf - Level3D.DEPTH_BACK) * 0.5
	var best := -1
	var best_d := DIG_DUST_JOIN
	for i in _dig_dust.size():
		var d := ((_dig_dust[i]["p"] as Vector3) - pos).length()
		if d < best_d:
			best_d = d
			best = i
	if best < 0:
		if _dig_dust.size() >= DIG_DUST_MAX:
			var thin := 0
			for i in _dig_dust.size():
				if float(_dig_dust[i]["d"]) < float(_dig_dust[thin]["d"]):
					thin = i
			if is_instance_valid(_dig_dust[thin]["fv"]):
				(_dig_dust[thin]["fv"] as Node).queue_free()
			_dig_dust.remove_at(thin)
		var fv := FogVolume.new()
		fv.name = "DigDust"
		fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
		var fm := ShaderMaterial.new()
		fm.shader = PipeWarm.shader(DIG_DUST_SHADER)
		fm.set_shader_parameter("glow", DIG_DUST_GLOW)
		fm.set_shader_parameter("cone", DIG_DUST_CONE)
		fm.set_shader_parameter("range", DIG_DUST_RANGE)
		fv.material = fm
		_view._geo.add_child(fv)
		_dig_dust.append({"fv": fv, "d": 0.0, "p": pos, "z": zf + Level3D.DEPTH_BACK, "c": Color(dc.r, dc.g, dc.b).lightened(DIG_DUST_LIGHT)})
		best = _dig_dust.size() - 1
	var e: Dictionary = _dig_dust[best]
	var d0 := float(e["d"])
	e["p"] = ((e["p"] as Vector3) * d0 + pos * add) / maxf(d0 + add, 0.001)   # środek idzie w stronę nowych ciosów
	e["d"] = minf(d0 + add, DIG_DUST_CAP)
	e["c"] = (e["c"] as Color).lerp(Color(dc.r, dc.g, dc.b).lightened(DIG_DUST_LIGHT), add / maxf(d0 + add, 0.001))

## Shader pyłu: gęstość z kształtu bryły (SDF, miękka krawędź), światło tylko z emisji — stożki snopów latarek graczy (do 4) liczone
## w punkcie, który ten woksel naprawdę pokazuje (pozycja mgły − skew · głębokość, patrz `_fog_skew`). Albedo czarne: oświetlenie mgły
## przez Godota liczyłoby się w złym miejscu.
const DIG_DUST_SHADER := """
shader_type fog;
uniform vec3 col = vec3(0.6);
uniform float dens = 0.0;
uniform float glow = 1.0;
uniform float skew = 0.0;
uniform float cam_z = 0.0;
uniform vec2 cone = vec2(0.8, 0.96);
uniform float range = 7.0;
uniform int tn = 0;
uniform vec4 tpos[4];
uniform vec4 tdir[4];

void fog() {
	vec3 p = WORLD_POSITION;
	p.y -= skew * (cam_z - p.z);
	float edge = clamp(-SDF / 0.45, 0.0, 1.0);
	DENSITY = dens * edge * edge;
	float lit = 0.0;
	for (int i = 0; i < tn; i++) {
		vec3 to = p - tpos[i].xyz;
		float d = length(to);
		float c = smoothstep(cone.x, cone.y, dot(to / max(d, 0.001), tdir[i].xyz));
		float near_k = 1.0 - smoothstep(0.15, 0.6, d);            // tuż przy szkle latarki pył świeci w każdą stronę
		float fall = clamp(1.0 - d / range, 0.0, 1.0);
		lit += tpos[i].w * max(c, near_k * 0.5) * fall * fall;
	}
	ALBEDO = vec3(0.0);
	EMISSION = col * glow * min(lit, 1.5);
}
"""

## Latarki graczy na tę klatkę: [pozycje (xyz, w = siła × bateria), kierunki], najwyżej 4.
func _dust_torches() -> Array:
	var pos: Array = []
	var dir: Array = []
	for pl in get_tree().get_nodes_in_group("players"):
		if pos.size() >= 4 or not (pl is Node2D) or not bool(pl.get("flashlight")) or bool(pl.get("dead")):
			continue
		var o := Level3D.px_to_m(pl.view_pos() + Vector2(0.0, -14.0))          # jak snop w obrazie
		var aim: Vector2 = pl.view_aim()
		pos.append(Vector4(o.x, o.y, 0.0, float(pl.get("beam_mult"))))   # słabnąca bateria — słabszy snop
		var ax := Vector3(aim.x, -aim.y, 0.0).normalized()
		dir.append(Vector4(ax.x, ax.y, ax.z, 0.0))
	while pos.size() < 4:
		pos.append(Vector4.ZERO)
		dir.append(Vector4.ZERO)
	return [pos, dir]

func _tick_dig_dust(delta: float) -> void:
	if _dig_dust.is_empty():
		return
	var fall := exp(-delta / DIG_DUST_TAU)
	var tor := _dust_torches()
	var tn := 0
	for v in tor[0]:
		if (v as Vector4).w > 0.0:
			tn += 1
	for i in range(_dig_dust.size() - 1, -1, -1):
		var e: Dictionary = _dig_dust[i]
		# bryła mgły bywa zwolniona razem z mapą (zmiana mapy, wipe) — sprawdzić przed rzutowaniem, bo `as` na zwolnionym obiekcie to błąd co klatkę
		if not is_instance_valid(e["fv"]):
			_dig_dust.remove_at(i)
			continue
		var fv := e["fv"] as FogVolume
		var d := float(e["d"]) * fall
		if d < 0.02:
			fv.queue_free()
			_dig_dust.remove_at(i)
			continue
		e["d"] = d
		e["p"] = (e["p"] as Vector3) + Vector3(0.0, -DIG_DUST_SINK * delta, 0.0)
		var g := 1.0 + 0.4 * d / DIG_DUST_CAP
		var p: Vector3 = e["p"]
		fv.position = p + Vector3(0.0, _view._fog_skew * (_view._fog_cam_z - p.z), 0.0)
		fv.size = Vector3(DIG_DUST_SIZE.x * g, DIG_DUST_SIZE.y * g, float(e["z"]))
		var fm := fv.material as ShaderMaterial
		var c: Color = e["c"]
		fm.set_shader_parameter("col", Vector3(c.r * DIG_DUST_TORCH.r, c.g * DIG_DUST_TORCH.g, c.b * DIG_DUST_TORCH.b))
		fm.set_shader_parameter("dens", d)
		fm.set_shader_parameter("skew", _view._fog_skew)
		fm.set_shader_parameter("cam_z", _view._fog_cam_z)
		fm.set_shader_parameter("tn", tn)
		fm.set_shader_parameter("tpos", tor[0])
		fm.set_shader_parameter("tdir", tor[1])

## Kapanie ze stropu wykopu w skale (kopanie P2c): kilka stałych miejsc przy lokalnym graczu kapie każde w swoim rytmie — jak w sztolni,
## gdzie to samo miejsce kapie co parę sekund. Kropla nabrzmiewa pod stropem, spada z przyspieszeniem i pluska o dno (`drip_1`–`3`,
## szyna tła). Sam obraz i dźwięk, u każdego peera osobno (bez sieci); miejsca wybiera dig_zone.gd `drip_spot` (strop w skale lub żyle).
## Kropla bez emisji: w ciemności jej nie widać, w snopie latarki błyszczy.
const DIG_DRIP_SPOTS := 3                 ## miejsc kapania naraz
const DIG_DRIP_NEAR := 120.0              ## px: szukamy miejsc w tym promieniu od gracza (ok. 10 m)
const DIG_DRIP_FAR := 200.0               ## px: dalsze miejsce gaśnie
const DIG_DRIP_GAP := 16.0                ## px: najmniejszy odstęp miejsc
const DIG_DRIP_PERIOD := Vector2(1.6, 4.5)   ## s: rytm miejsca (każda kropla ±20%)
const DIG_DRIP_GROW := 0.6                ## s: kropla nabrzmiewa pod stropem
const DIG_DRIP_LIFE := Vector2(25.0, 50.0)   ## s: po tym czasie miejsce wysycha, losujemy nowe
const DIG_DRIP_R := 0.016                 ## m: promień kropli (nieco większa od prawdziwej — w kadrze 1–2 px błysku w snopie)
const DIG_DRIP_G := 9.8                   ## m/s²
const DIG_DRIP_Z := Vector2(-0.45, 0.35)   ## m: głębokość miejsca kapania — blisko płaszczyzny gry, gdzie świeci snop latarki
const DIG_DRIP_DB := -8.0

var _drips: Array = []                    ## {"zone", "top": Vector2, "bot": Vector2 (px), "pos": Vector3 strop (m), "floor": float m, "per", "t", "life", "y", "v", "mi"}
var _drip_rng := RandomNumberGenerator.new()
var _drip_mesh: SphereMesh
var _drip_mat: StandardMaterial3D
var _drip_seek := 0.0
var drip_splashes := 0                    ## licznik kropli, które doleciały do dna (test `--digtest` w oknie)

func _tick_dig_drips(delta: float) -> void:
	var lp: Node2D = null
	for p in get_tree().get_nodes_in_group("players"):
		if is_instance_valid(p) and p.get("is_bot") == false and (p as Node).is_multiplayer_authority() and not bool(p.get("dead")):
			lp = p
			break
	var at := lp.global_position if lp != null else Vector2.INF
	for i in range(_drips.size() - 1, -1, -1):
		var e: Dictionary = _drips[i]
		var z = e["zone"]
		var top: Vector2 = e["top"]
		e["life"] = float(e["life"]) - delta
		# kropla zwolniona razem z siatką mapy przy żywej strefie: bez tego `_drip_step` rzutował zwolniony obiekt (log gry 2026-11-22, 52×)
		var gone: bool = lp == null or not is_instance_valid(e["mi"]) or not is_instance_valid(z) or (z as Node).is_queued_for_deletion() or top.distance_to(at) > DIG_DRIP_FAR 				or not z.solid_at_px(top - Vector2(0.0, 3.0)) or z.solid_at_px(top + Vector2(0.0, 3.0))
		if gone or (float(e["life"]) <= 0.0 and float(e["y"]) < 0.0):
			if is_instance_valid(e["mi"]):
				(e["mi"] as Node).queue_free()
			_drips.remove_at(i)
			continue
		_drip_step(e, delta)
	if lp == null or _view._geo == null or _drips.size() >= DIG_DRIP_SPOTS:
		return
	_drip_seek -= delta
	if _drip_seek > 0.0:
		return
	_drip_seek = 0.5
	for z in get_tree().get_nodes_in_group("dig_zones"):
		if not (z.rect_px() as Rect2).grow(DIG_DRIP_NEAR).has_point(at):
			continue
		var sp: Array = z.drip_spot(_drip_rng, at, DIG_DRIP_NEAR)
		if sp.is_empty():
			continue
		var ok := true
		for e in _drips:
			ok = ok and ((e["top"] as Vector2).distance_to(sp[0]) > DIG_DRIP_GAP)
		if ok:
			_add_drip(z, sp[0], sp[1])
			return

func _add_drip(z: Node2D, top: Vector2, bot: Vector2) -> void:
	if _drip_mesh == null:
		_drip_mesh = SphereMesh.new()
		_drip_mesh.radius = DIG_DRIP_R
		_drip_mesh.height = DIG_DRIP_R * 2.0
		_drip_mesh.radial_segments = 8
		_drip_mesh.rings = 4
		_drip_mat = StandardMaterial3D.new()
		_drip_mat.albedo_color = Color(0.32, 0.36, 0.38)
		_drip_mat.roughness = 0.04
		_drip_mat.metallic_specular = 1.0
	var mi := MeshInstance3D.new()
	mi.name = "DigDrip"
	mi.mesh = _drip_mesh
	mi.material_override = _drip_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.layers = VIEW.LAYER_WORLD
	mi.visible = false
	_view._geo.add_child(mi)
	var pos := Level3D.px_to_m(top)
	pos.z = _drip_rng.randf_range(DIG_DRIP_Z.x, DIG_DRIP_Z.y)
	var per := _drip_rng.randf_range(DIG_DRIP_PERIOD.x, DIG_DRIP_PERIOD.y)
	_drips.append({"zone": z, "top": top, "bot": bot, "pos": pos, "floor": Level3D.px_to_m(bot).y, "per": per,
		"t": _drip_rng.randf_range(0.2, 1.0) * per, "life": _drip_rng.randf_range(DIG_DRIP_LIFE.x, DIG_DRIP_LIFE.y), "y": -1.0, "v": 0.0, "mi": mi})

## Jedna klatka miejsca kapania: czekanie → nabrzmiewanie (kropla rośnie pod stropem) → spadek → plusk i dźwięk.
func _drip_step(e: Dictionary, delta: float) -> void:
	var mi := e["mi"] as MeshInstance3D
	var pos: Vector3 = e["pos"]
	if float(e["y"]) >= 0.0:                                   # spada: y — ile metrów już przeleciała
		e["v"] = float(e["v"]) + DIG_DRIP_G * delta
		e["y"] = float(e["y"]) + float(e["v"]) * delta
		var yy := pos.y - DIG_DRIP_R - float(e["y"])
		if yy <= float(e["floor"]) + DIG_DRIP_R:
			mi.visible = false
			e["y"] = -1.0
			e["t"] = float(e["per"]) * _drip_rng.randf_range(0.8, 1.2)
			drip_splashes += 1
			Audio.play_variant_at("drip", 3, e["bot"], Audio.BUS_AMB, DIG_DRIP_DB, 1.0, 0.08)
			return
		mi.position = Vector3(pos.x, yy, pos.z)
		mi.scale = Vector3(0.8, 1.0 + minf(float(e["v"]) * 0.25, 0.9), 0.8)   # w locie wydłużona
		return
	if float(e["life"]) <= 0.0:
		mi.visible = false                                     # miejsce wysycha: ostatnia kropla już spadła
		return
	e["t"] = float(e["t"]) - delta
	var t := float(e["t"])
	if t > DIG_DRIP_GROW:
		mi.visible = false
		return
	var g := clampf(1.0 - t / DIG_DRIP_GROW, 0.05, 1.0)
	mi.visible = true
	mi.scale = Vector3(g, g * 1.15, g)
	mi.position = Vector3(pos.x, pos.y - DIG_DRIP_R * g, pos.z)
	if t <= 0.0:
		e["y"] = 0.0
		e["v"] = 0.0

## Znak strefy wydobycia przy jej wejściu (dig_zone.gd `entrance`, po pytaniu z 2026-11-06 „czy sygnalizujemy możliwość kopania”):
## od 1.7.666 kilof jako duch narzędzia z drzwi (door_hint3d.gd „dig”: po podejściu rąbie czoło), do 1.7.665 kilof wbity obuchem w czoło na wysokości piersi przy przedniej krawędzi (łapie snop latarki; niżej i głębiej zasłania go gracz i cień;
## położenie z modelu — dig_entrance3d.gd `pick_xf`, DIG_ENTRANCE_PLAN.md E3), osypisko urobku z bryłami w materiale strefy (E2) i odrzwia
## na końcu obudowy — w świetle latarki widać, że ktoś tu kopał. Wejście od góry (bez czoła): kilof wbity w grunt i dwa odłamki.
## Bez własnego światła: strefy celowo leżą w ciemności, metal kilofa łapie snop jak każda bryła. Zawał (G5) ma znak przy każdym czole
## (dig_zone.gd `entrances`): do zasypanego chodnika podchodzi się z obu stron.
func _build_dig_sign(z: Node2D, zf: float) -> void:
	var ents: Array = z.entrances()
	for i in ents.size():
		_build_dig_sign_at(z, zf, ents[i], "DigSign" if i == 0 else "DigSign%d" % (i + 1))

func _build_dig_sign_at(z: Node2D, zf: float, e: Dictionary, root_name: String) -> void:
	var dir := int(e["dir"])
	var root := Node3D.new()
	root.name = root_name
	_view._geo.add_child(root)
	var at := Level3D.px_to_m(Vector2(float(e["wall_x"]), float(e["floor_y"])))
	var out := float(-dir) if dir != 0 else 1.0                 # od skały w stronę wejścia
	var bulge := func(y_up: float, zz: float) -> float:        # garb czoła strefy (DIG_ENTRANCE_PLAN.md E1) w tym miejscu: rekwizyt przy czole, nie w nim
		if dir == 0:
			return 0.0
		return float(z.face_bulge(Vector2(float(e["wall_x"]), float(e["floor_y"]) - y_up / VIEW.PX), zz, VIEW.PX, zf, -Level3D.DEPTH_BACK))
	var pick_ps := load(DIG_SIGN_PICK) as PackedScene if ResourceLoader.exists(DIG_SIGN_PICK) else null
	if pick_ps != null:
		var pick := pick_ps.instantiate() as Node3D
		var pp: Dictionary = DigEntrance3D.pick_parts(pick)
		if dir != 0 and not pp.is_empty():
			pick.transform = DigEntrance3D.pick_xf(z, VIEW.PX, bulge, pp, DIG_SIGN_PICK_K, e)   # obuch wbity w czoło, trzonek w dół i od ściany (E3)
		elif dir != 0:
			pick.transform = Transform3D(Basis(Vector3.UP, PI if dir < 0 else 0.0) * Basis(Vector3.BACK, 0.45).scaled(Vector3.ONE * DIG_SIGN_PICK_K),
				at + Vector3(-float(dir) * (0.55 + float(bulge.call(1.0, 0.75))), 1.0, 0.75))   # model bez siatki głowicy: oparty przy czole
		else:
			pick.transform = Transform3D(Basis(Vector3.BACK, -1.15).scaled(Vector3.ONE * DIG_SIGN_PICK_K), at + Vector3(0.0, 0.42, -0.35))   # skała pod stopami: wbity w grunt
		if pp.is_empty():
			root.add_child(pick)                                  # model bez siatki głowicy: bez osi zamachu — zostaje statyczny
		else:
			# od 1.7.666 kilof znaku to duch narzędzia jak przy drzwiach (door_hint3d.gd, DESTRUCTION_CONTENT_PLAN.md W0): rąbie czoło
			# po podejściu, 3 pętle; gaśnie, gdy w strefie ktoś kopał, i wraca po resecie strefy
			var hint := Building3D.DoorHint3D.new()
			hint.name = "DigHint"
			hint.mat = "dig"
			hint.side = out
			hint.tool = pick
			hint.rest = pick.transform
			hint.tip = pick.transform * (pp["tip"] as Vector3)
			hint.hand = pick.transform * (pp["end"] as Vector3)
			# strefa po identyfikatorze, nie w przechwyceniu: przy zmianie mapy strefa znika przed znakiem, a wywołanie lambdy z przechwyconym
			# zwolnionym obiektem sypało „Lambda capture at index 0 was freed” (2 razy przy każdym wejściu do kryjówki po misji)
			var zid := z.get_instance_id()
			hint.done = func() -> bool:
				var zone := instance_from_id(zid)
				return zone != null and int(zone.get("digs")) > 0
			hint.add_child(pick)
			root.add_child(hint)
			_view.rubble3d._warm_destruction("hint")                              # wspólny shader ducha pod planszą (1.1 nie ma drzwi)
	_build_dig_entrance(root, z, zf, bulge, e)
	var parts: Array = [] if dir != 0 else [["rock_b", 0.25, 1.1, 0.25, 1.3], ["rock_c", 0.18, 0.8, -0.2, 2.4]]   # przy czole: osypisko i bryły w materiale strefy (E2, E3)
	for q in parts:
		var ps := _view._item_scene(String(q[0]))
		if ps == null:
			continue
		var n := ps.instantiate() as Node3D
		var k := VIEW.PX * float(q[1])
		n.transform = Transform3D(Basis(Vector3.UP, float(q[4])).scaled(Vector3(k, k, k)), at + Vector3(out * (float(q[2]) + float(bulge.call(0.0, float(q[3])))), 0.0, float(q[3])))
		root.add_child(n)
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).layers = VIEW.LAYER_WORLD

## Osypisko i odrzwia przy wejściu strefy (DIG_ENTRANCE_PLAN.md E2, dig_entrance3d.gd): stożek urobku u stopy czoła w materiale strefy
## (siatka jak ściany wykopu, bryłki jak urobek z kopania) i — gdzie korytarz ma obudowę (1.2) — rama stojaka ze stropnicą na jej końcu.
## Tylko obraz, bez kolizji; dzieci znaku strefy (`DigSign`).
func _build_dig_entrance(root: Node3D, z: Node2D, zf: float, bulge: Callable, e: Dictionary) -> void:
	var t: Dictionary = DigEntrance3D.talus(z, VIEW.PX, zf, -Level3D.DEPTH_BACK, bulge, e)
	if not t.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "DigTalus"
		mi.mesh = t["mesh"]
		mi.material_override = _dig_mat
		root.add_child(mi)
		var rocks := _view.rubble3d._fracture_meshes("rubble")
		if not rocks.is_empty():
			var by_v: Array = [[], [], []]
			for piece in t["rocks"]:
				(by_v[int(piece["v"])] as Array).append(piece)
			for k in 3:
				var list: Array = by_v[k]
				if list.is_empty():
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.use_custom_data = true
				mm.mesh = rocks[k % rocks.size()]
				mm.instance_count = list.size()
				for i in list.size():
					mm.set_instance_transform(i, list[i]["t"])
					mm.set_instance_color(i, list[i]["c"])
					mm.set_instance_custom_data(i, list[i]["w"])
				var mmi := MultiMeshInstance3D.new()
				mmi.name = "DigTalusRocks%d" % k
				mmi.multimesh = mm
				mmi.material_override = _dig_spoil_mat
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mmi.layers = VIEW.LAYER_WORLD
				root.add_child(mmi)
	var beams := DigEntrance3D.frame(z, VIEW.PX, -Level3D.DEPTH_BACK, bulge, func(c: int, r: int) -> bool: return Shell3D.back_wall_at(_view._rows, c, r), e)
	if beams.is_empty():
		return
	var wood := _view._timber_mat(Color(0.62, 0.5, 0.36))          # to samo drewno co stemple wykopu (`_sync_dig_props`)
	var wedge_wood := _view._prop_mat("plank", 0.9, Color(0.62, 0.5, 0.36))
	for bi in beams.size():
		var b: Dictionary = beams[bi]
		var bm := MeshInstance3D.new()
		bm.name = "DigFrame%d" % bi
		if b.get("wedge", false):
			var pm := PrismMesh.new()
			pm.size = b["size"]
			bm.mesh = pm
			bm.material_override = wedge_wood
		else:
			bm.mesh = Timber3D.timber_box(b["size"])
			bm.material_override = wood
		bm.position = b["pos"]
		bm.rotation = b["rot"]
		root.add_child(bm)

## Znajdźka odkopana do połowy (kopanie P2b; do 1.7.561 gwiazdka z trzech świecących kwadratów): model przedmiotu tego rodzaju
## (pickup.gd `_hd_name`: złom, skrzynka amunicji, zaopatrzenie, bateria; część — zestaw do czyszczenia) wystaje ze ściany wykopu
## w stronę powietrza, przechylony z ziarna znajdźki. Bez własnego światła i emisji: w ciemności go nie widać, w snopie latarki metal
## i farba łapią światło jak każda bryła — ta sama podpowiedź co dawny błysk, tylko widać, co tam leży. Model wczytuje się w tle
## (`_item_ready`), znika, gdy znajdźka wypadnie (przedmiot ma już swój model) albo wróci w ziemię (wipe, osypisko).
const DIG_FIND_MODEL := {"scrap": "scrap_pile", "small": "scrap_pile", "ammo": "ammo", "supply": "supply", "battery": "battery", "part": "cleankit",
	"main": "cache", "geode": "rock_c", "tape": "tape"}     ## main — główna znajdźka (skrzynka), geode — bryła z żyły (DIG_LOOT_PLAN.md K1), tape — kaseta (K4)
const DIG_FIND_M := 0.36                  ## m: najdłuższy bok modelu znajdźki w ścianie
const DIG_FIND_OUT := 0.95                ## środek modelu między znajdźką (0) a ścianą wykopu (1): na ścianie — połowa wystaje do wykopu
const DIG_FIND_Z := 0.15                  ## m: głębokość modelu (płaszczyzna gry, wnętrze wykopu widać na całą głębokość)
const DIG_TRACE_IN := 0.3               ## px: ślad (K2) — środek modelu tyle od pustego narożnika w głąb skały (kontur leży przy nim), wystaje róg
const DIG_TRACE_SCALE := 1.0             ## ślad: model w pełnej skali (przy 0,8 ginął w ścianie, zrzut 2026-11-17)
const DIG_CHIP_COLOR := Color(0.78, 0.7, 0.56)   ## świeżo odłupana skała (ślad, szczelina)
## Okruchy wokół śladu: [rozmiar m, pozycja m, obrót] (x — w stronę powietrza, y — wzdłuż czoła, z — w głąb sceny).
const DIG_TRACE_CHIPS := [[Vector3(0.08, 0.09, 0.1), Vector3(0.03, 0.24, 0.05), Vector3(0.4, 0.3, 0.2)],
	[Vector3(0.07, 0.08, 0.08), Vector3(0.03, -0.23, 0.12), Vector3(-0.3, 0.2, 0.5)],
	[Vector3(0.06, 0.07, 0.07), Vector3(0.04, 0.12, 0.34), Vector3(0.2, -0.4, 0.1)],
	[Vector3(0.07, 0.06, 0.09), Vector3(0.03, -0.1, -0.2), Vector3(0.1, 0.5, -0.3)],
	[Vector3(0.05, 0.06, 0.06), Vector3(0.05, 0.2, -0.16), Vector3(-0.5, 0.1, 0.3)]]

func _sync_dig_glints(st: Dictionary, z: Node2D) -> void:
	var finds: Array = z.finds
	if not st.has("glint"):
		var gl: Array = []
		for _k in finds.size():
			gl.append([null, ""])
		st["glint"] = gl
	var gl: Array = st["glint"]
	for k in mini(gl.size(), finds.size()):
		var f: Dictionary = finds[k]
		var e: Array = gl[k]
		var show := false
		var face := Vector2.INF
		var trace := false
		if int(f["state"]) == DigZone.Find.NEAR:
			face = z.find_face(f)
			show = face != Vector2.INF
		elif int(f["state"]) == DigZone.Find.BURIED:              # K2: ślad — róg znajdźki wystaje ze ściany wykopu do 2 kafli od niej
			face = z.find_trace(f)
			show = face != Vector2.INF
			trace = show
		var nm := String(DIG_FIND_MODEL.get(String(f["kind"]), "scrap_pile"))
		if show and (e[0] == null or String(e[1]) != nm) and _view._item_ready(nm):
			if e[0] != null and is_instance_valid(e[0]):
				(e[0] as Node).queue_free()
			e[0] = _dig_find_model(nm, k)
			e[1] = nm
		var m = e[0]
		if m == null or not is_instance_valid(m):
			continue
		(m as Node3D).visible = show
		if show:
			var at: Vector2 = (f["pos"] as Vector2).lerp(face, DIG_FIND_OUT)
			if trace:                                                # środek tuż za ścianą: widać tylko wystający róg
				at = face + ((f["pos"] as Vector2) - face).normalized() * DIG_TRACE_IN
			(m as Node3D).position = Level3D.px_to_m(at) + Vector3(0.0, 0.0, DIG_FIND_Z)
			(m as Node3D).scale = Vector3.ONE * (DIG_TRACE_SCALE if trace else 1.0)
		# ślad: wokół rogu jasne, świeżo odłupane okruchy (jak przy szczelinie) — w snopie latarki widać, że w ścianie coś siedzi
		if e.size() < 3:
			e.append(null)
		if trace and (e[2] == null or not is_instance_valid(e[2])):
			e[2] = _make_dig_chips(DIG_TRACE_CHIPS, k)
		if e[2] != null and is_instance_valid(e[2]):
			var ch := e[2] as Node3D
			ch.visible = trace
			if trace:
				var out := (face - (f["pos"] as Vector2)).normalized()
				ch.position = Level3D.px_to_m(face) + Vector3(0.0, 0.0, DIG_FIND_Z)
				ch.rotation = Vector3(0.0, 0.0, atan2(-out.y, out.x))
	_sync_dig_crack(st, z)

## Jasne okruchy świeżo odłupanej skały na ścianie wykopu (ślad znajdźki, szczelina): `parts` — [rozmiar, pozycja, obrót] w układzie
## x — w stronę powietrza, y — wzdłuż czoła, z — w głąb sceny; `k` przechyla zestaw z ziarna. Bez emisji, bez cienia.
func _make_dig_chips(parts: Array, k: int) -> Node3D:
	var root := Node3D.new()
	root.name = "DigChips"
	var pale := StandardMaterial3D.new()
	pale.albedo_color = DIG_CHIP_COLOR
	pale.roughness = 0.8
	var rng := RandomNumberGenerator.new()
	rng.seed = 5113 + k * 17
	for pt in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = (pt[0] as Vector3) * rng.randf_range(0.8, 1.2)
		mi.mesh = bm
		mi.position = pt[1]
		mi.rotation = (pt[2] as Vector3) + Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
		mi.material_override = pale
		mi.layers = VIEW.LAYER_WORLD
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_view._geo.add_child(root)
	return root

## K2: szczelina na czole wykopu (dig_zone.gd `crack_px`) — ciemna szpara z jasnymi, świeżo odłupanymi okruchami po bokach, wbita w ścianę
## w stronę powietrza. Bez emisji: w ciemności jej nie widać, w snopie latarki jasne okruchy łapią światło (kopanie bez latarki jest wolniejsze).
func _sync_dig_crack(st: Dictionary, z: Node2D) -> void:
	var cp: Vector2 = z.crack_px()
	var node = st.get("crack")
	if cp == Vector2.INF:
		if node != null and is_instance_valid(node):
			(node as Node3D).visible = false
		return
	if node == null or not is_instance_valid(node):
		node = _make_dig_crack()
		st["crack"] = node
	var out: Vector2 = z.crack_out()
	var n3 := node as Node3D
	n3.visible = true
	n3.position = Level3D.px_to_m(cp + out * 2.5) + Vector3(0.0, 0.0, DIG_FIND_Z)
	n3.rotation = Vector3(0.0, 0.0, atan2(-out.y, out.x) if out != Vector2.ZERO else 0.0)

func _make_dig_crack() -> Node3D:
	var root := Node3D.new()
	root.name = "DigCrack"
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.04, 0.035)
	dark.roughness = 1.0
	var pale := StandardMaterial3D.new()
	pale.albedo_color = DIG_CHIP_COLOR
	pale.roughness = 0.8
	# lokalnie: x — w stronę powietrza, y — wzdłuż czoła, z — w głąb sceny
	var parts := [[Vector3(0.12, 0.42, 0.7), Vector3(0.0, 0.0, 0.1), Vector3(0.0, 0.0, 0.25), dark],
		[Vector3(0.12, 0.2, 0.5), Vector3(0.0, 0.2, 0.05), Vector3(0.0, 0.0, -0.6), dark],
		[Vector3(0.09, 0.09, 0.12), Vector3(0.07, 0.17, 0.32), Vector3(0.4, 0.3, 0.2), pale],
		[Vector3(0.08, 0.1, 0.09), Vector3(0.07, -0.19, 0.2), Vector3(-0.3, 0.2, 0.5), pale],
		[Vector3(0.07, 0.07, 0.08), Vector3(0.07, 0.05, 0.4), Vector3(0.2, -0.4, 0.1), pale]]
	for pt in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = pt[0]
		mi.mesh = bm
		mi.position = pt[1]
		mi.rotation = pt[2]
		mi.material_override = pt[3]
		mi.layers = VIEW.LAYER_WORLD
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	_view._geo.add_child(root)
	return root

## Model znajdźki `nm` przeskalowany do DIG_FIND_M (najdłuższy bok) i przechylony z ziarna `k`; środek bryły w początku węzła.
func _dig_find_model(nm: String, k: int) -> Node3D:
	var root := Node3D.new()
	root.name = "DigFind"
	var m := _view._item_model(nm)
	if m == null:
		var mi := MeshInstance3D.new()                          # bez pliku modelu: blaszana puszka zastępcza
		var bm := BoxMesh.new()
		bm.size = Vector3(1.0, 0.6, 0.5)
		mi.mesh = bm
		mi.material_override = _view.hub3d._hp_mat(Color(0.32, 0.3, 0.26), 0.55, 0.6)
		mi.layers = VIEW.LAYER_WORLD
		m = mi
	root.add_child(m)
	var box := AABB()
	var first := true
	for n in m.find_children("*", "MeshInstance3D", true, false) + ([m] if m is MeshInstance3D else []):
		var mi2 := n as MeshInstance3D
		if mi2.mesh == null:
			continue
		var xf := _view._local_xf(mi2, m)                       # m ma jeszcze transformację jednostkową (skala niżej)
		var b := xf * mi2.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var sc := DIG_FIND_M / maxf(longest, 0.001)
	m.scale = Vector3.ONE * sc
	m.position = -box.get_center() * sc
	var rng := RandomNumberGenerator.new()
	rng.seed = 8711 + k * 31
	root.rotation = Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-PI, PI), rng.randf_range(-0.6, 0.6))
	if nm == "tape":                                              # K4b: kaseta płaska — etykietą do kamery (bokiem była kreską, zrzut 2026-11-18)
		root.rotation = Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.5, 0.5))
	_view._geo.add_child(root)
	return root
