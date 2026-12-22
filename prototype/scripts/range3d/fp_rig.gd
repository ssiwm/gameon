extends Node3D
## Ręce FPP z zasobu (strzelnica, RANGE_FPS_PLAN.md): `art/char3d/fp/fp_arms_<strój>.glb` z `tools/fp_arms.py` (rękawice, rękawy M65
## z karczkiem, zegarek; szkielet postaci) i `tools/fp_grip.py` (klip `grip_<broń>` — dłonie i palce ułożone na modelu broni do kontaktu,
## oraz węzeł `gunref_<broń>` na kości prawej dłoni). Model broni gry (gun_model.gd — części i nacięcia gracza) jest dzieckiem tego
## węzła, więc broń i dłonie poruszają się jako jedna bryła: chwyt jest taki, jak ułożony w Blenderze, co do milimetra.
## Broń bez ułożonego chwytu (`has_grip`) jest w kadrze sama (range_view.ARMS_FALLBACK; zapas — ręce z modelu postaci, fp_arms.gd).

const PATH := "res://art/char3d/fp/fp_arms_scav.glb"
const CYCLE_BACK := 0.025               ## s — suwadło w tył po strzale
const CYCLE_FWD := 0.035                ## s — i z powrotem
const TRIGGER_PULL := 12.0              ## ° — ściągnięcie języka spustu
const TRIGGER_PIVOT := Vector3(0.0588, 0.104, 0.0)   ## nasada języka spustu M-83 w układzie broni (gun_proc: trig x0+74…x0+132, z −38); inne
                                                      ## bronie biorą ją z gun_<klucz>.json („trigger”)
const Char3D := preload("res://scripts/char3d.gd")
const GunModel := preload("res://scripts/gun_model.gd")
const Props := preload("res://scripts/char_props.gd")
const PartsPose := preload("res://scripts/weapon_parts_pose.gd")
const EYE_OFF := Vector3(0.09, 0.085, 0.0)   ## m — oczy względem nasady kości głowy (szkielet MPFB: do przodu i w górę)
const ADS_SWITCH := 0.3                 ## część wejścia w przyrządy, w której lewa dłoń zmienia chwyt (krótko: pozy pośrednie odrywają dłoń od łoża)
const META := "res://art/char3d/fp/fp_arms_scav.json"   ## momenty przeładowań z fp_grip.py: {broń: {klip: {secs, mag_out, mag_in}}}
const LOCK_IN := 0.08                   ## s — zamek P-64 dochodzi do zatrzasku po ostatnim naboju
const LOCK_OUT := 0.12                  ## s — i wraca po zrzucie
const MAG_SLIDE := Vector3(-0.125, -1.0, 0.0)          ## kierunek wysuwania magazynka (układ broni, na 1 m w dół)
const P64_SLIDE := Vector3(-0.287, -1.0, 0.0)          ## … w P-64 wzdłuż pochylonego chwytu
const HINGE := Vector3(0.260, 0.094, 0.0)              ## zawias łamanej lufy GNIEW-4: dolna krawędź przedniej ścianki bębna
const DRUM_AT := Vector3(0.272, 0.141, 0.0)            ## czoło bębna przy otwartej lufie, w osi lufy
const DRUM_HIDE := 0.030                ## m — o tyle czoło chowa się w bębnie modelu przy zamkniętej lufie
const DRUM_R := 0.0405                  ## m — promień czoła bębna,
const DRUM_RING := 0.0265               ## … okręgu, na którym leżą komory,
const DRUM_BORE := 0.0130               ## … i komory
const DRUM_SHUT := 0.12                 ## s — zamknięcie po przerwanym ładowaniu
## Przewód LR-7: łuk spirali (środek; kąty przerw między zwojami od przodu broni) zmierzony na siatce, fabryczny i ogniwa z rusznikarni.
const CABLES := {
	"": [Vector2(0.3572, 0.1206), [-45.1, -60.0, -74.7, -89.5, -104.3, -119.2, -135.3]],
	"lr7_cell": [Vector2(0.3546, 0.1302), [-46.5, -61.5, -78.1, -94.5, -110.7, -126.8, -142.4]],
}
const CABLE_R := 0.124                  ## m — promień łuku spirali
## Luźne okruchy siatek modeli, które po ruchu części wiszą w powietrzu: pod komorą LR-7, przy boku SRUT-8, nad zamkiem lufy GNIEW-4.
const CHIPS := {
	"lr7": AABB(Vector3(0.2525, 0.0555, -0.0145), Vector3(0.009, 0.009, 0.029)),
	"srut8": AABB(Vector3(0.030, 0.070, 0.0225), Vector3(0.045, 0.070, 0.020)),
	"gniew4": AABB(Vector3(0.240, 0.177, -0.020), Vector3(0.022, 0.030, 0.040)),
}
const CATCH_X := 0.1125                 ## m — za tą płaszczyzną leży zatrzask magazynka, zrośnięty w modelu z ogniwem LR-7,
const CATCH_X_DRUM := 0.1255            ## … z bębnem SOKÓŁ-6
const C6_DRAW := 0.255                  ## m — cofnięcie zaczepów naciągniętych gum CIĘGNO-6
const C6_HOOP := Vector3(0.775, 0.149, 0.0)            ## prowadnica bełtu na przodzie łoża
const C6_REST := 0.80                   ## m — przedni koniec gum (oś ich kurczenia się po strzale)
## Miejsca, w których gumy wchodzą w zaczepy, na prawym boku broni: fabryczne i części, które je zastępują (kolejność jak PartsPose.BAND_MOUNTS).
const C6_KNOTS := {
	"": [Vector3(0.540, 0.139, 0.0325), Vector3(0.540, 0.1125, 0.0325)],
	"c6_bands": [Vector3(0.542, 0.1545, 0.0335), Vector3(0.542, 0.138, 0.0335), Vector3(0.542, 0.1125, 0.0335)],
}
const COIL_X := [0.375, 0.495, 0.615]   ## m — świecące pierścienie na szynie WIDMO-1
const RACK := 0.30                      ## s — ruch czółenka SRUT-8 po pierwszym naboju włożonym do pustej broni

var ok := false
var key := ""                          ## broń z bieżącym chwytem ("" — brak)
var _scene: Node3D
var _anim: AnimationPlayer
var _ref: Node3D
var _skel: Skeleton3D
var _meta := {}
var _clip := ""                         ## bieżący klip ("grip_…" / "reload_…")
var _mag: Node3D                        ## magazynek modelu broni (węzeł „…__mag”) — w trakcie przeładowania jedzie z lewą dłonią
var _mag_rest := Transform3D.IDENTITY
var _mag_off := Transform3D.IDENTITY    ## magazynek względem lewej dłoni (z chwili chwytu)
var _mag_held := false
var _bolt: Node3D                       ## suwadło z rączką (węzeł „…__bolt”, gun_proc.py) — cofa się przy strzale i przy odciąganiu
var _bolt_rest := Transform3D.IDENTITY
var _trig: Node3D                       ## język spustu („…__trigger”)
var _trig_rest := Transform3D.IDENTITY
var _trig_pivot := TRIGGER_PIVOT
var _pump: Node3D                       ## czółenko pompki („…__pump”, SRUT-8)
var _pump_rest := Transform3D.IDENTITY
var _bands: Node3D                      ## cięciwa kuszy („…__bands”, CIĘGNO-6)
var _bands_rest := Transform3D.IDENTITY
var _tube: Node3D                       ## łamana lufa granatnika („…__tube”, GNIEW-4)
var _tube_rest := Transform3D.IDENTITY
var _foregrip: Node3D                   ## chwyt przedni GNIEW-4 („…__foregrip”) — łamie się razem z lufą, na tym samym zawiasie
var _foregrip_rest := Transform3D.IDENTITY
var _coils: Node3D                      ## cewki szyny („…__coils”, WIDMO-1)
var _coils_rest := Transform3D.IDENTITY
var _part_mags: Array[Node3D] = []      ## magazynki / zbiorniki w trybie bez rąk (wypadanie przy EMPTY, wyjmowanie przy TACTICAL)
var _part_mags_rest: Array[Transform3D] = []
var _slide_dir := MAG_SLIDE             ## kierunek wysuwania magazynka bieżącej broni
var _gniew_breech: Node3D               ## czoło bębna z komorami, odsłaniane przez łamaną lufę
var _gniew_cases: Array[Node3D] = []    ## granaty w komorach, po kolei
var _gniew_round: Node3D                ## granat wsuwany do pierwszej pustej komory
var _c6_bolt: Node3D                    ## bełt CIĘGNO-6 z grotem
var _c6_hook: Node3D                    ## zaczepy gum z poprzeczką
var _c6_rubber: MeshInstance3D          ## gumy modelu (zwisające)
var _c6_links: Array[Node3D] = []       ## gumy naciągnięte, po dwie (prawa, lewa) na zaczep
var _c6_ends: Array = []                ## [przedni zaczep, węzeł] każdej z nich (układ broni)
var _c6_pull := 0.0                     ## 0..1 naciąg
var _cable: Array[Node3D] = []          ## odcinki przewodu LR-7 od przodu broni; ostatni z wtykiem
var _cable_joints: PackedVector3Array = []             ## początki odcinków i koniec ostatniego (układ broni)
var _coil_rings: Array[MeshInstance3D] = []
var _coil_glow: Array[float] = [0.0, 0.0, 0.0]
var _cell_mats: Array = []              ## [materiał ze świecącym okienkiem, energia] założonego ogniwa
var _rack_t := -1.0                     ## 0..1 ruchu czółenka SRUT-8 po pierwszym naboju
var _racked := false
var _port_x := 0.194                    ## m — przód suwadła widoczny w otwartym oknie
var _gniew_tube_lug: Node3D
var _p64_port: Node3D                   ## okno wyrzutowe zamka P-64 (widoczne przy cofniętym zamku)
var _open := 0.0                        ## 0..1 otwarcie GNIEW-4
var _srut_bolt: Node3D
var _m83_port: Node3D
var _m83_bolt_face: Node3D
var _hkm9_hose: Node3D
var _tank_side := 0.0                   ## m — bok założonego zbiornika HKM-9 (króciec węża)
var charge := 0.0                       ## 0..1 ładowanie szyny WIDMO-1, ustawia range_view co klatkę
var rounds := -1                        ## naboje w broni, ustawia range_view co klatkę (-1 — nieznane): zatrzask zamka P-64, komory GNIEW-4
var _lock := 0.0                        ## 0..1 zamek P-64 na zatrzasku
var _round: Node3D                      ## nabój śrutowy wsuwany od spodu do rury magazynka (SRUT-8, ładowanie po jednym)
var _parts_key := ""
var _mag_dropped := false
var mag_dropped_seq := 0
var mag_drop_local := Transform3D.IDENTITY
var _travel := 0.08                     ## m — skok suwadła / zamka bieżącej broni
var _cycle_t := 1.0                     ## s od ostatniego strzału (cykl suwadła)
var _trig_t := 0.0                      ## 0..1 ściągnięcie spustu
var _rl_bolt := 0.0                     ## 0..1 suwadło odciągnięte ręką (klip przeładowania)
var _anchor := Transform3D.IDENTITY     ## broń w układzie rąk w pozie chwytu — kotwica kadru (przeładowanie rusza bronią względem niej)
var _anchor_ok := false
var _ads_rot := {}                      ## kość lewej ręki → obrót z klipu `grip_ads_<broń>` (podparcie łoża przy celowaniu)

func setup() -> bool:
	if not ResourceLoader.exists(PATH):
		return false
	_scene = (load(PATH) as PackedScene).instantiate() as Node3D
	add_child(_scene)
	_anim = _scene.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_skel = _scene.find_child("Skeleton3D", true, false) as Skeleton3D
	if FileAccess.file_exists(META):
		_meta = JSON.parse_string(FileAccess.get_file_as_string(META))
	for mi in _scene.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 1.0                                  # siatka skinowana tuż przed kamerą: bez odrzucania po AABB spoczynku
	ok = _anim != null
	visible = false
	return ok

func has_grip(k: String) -> bool:
	return ok and _anim.has_animation("grip_" + k) and _scene.find_child("gunref_" + k, true, false) != null

## Poza chwytu broni `k` i przypięcie modelu broni `gun` do jej punktu odniesienia. false — brak chwytu (broń zostaje, gdzie była).
func set_weapon(k: String, gun: Node3D) -> bool:
	if not has_grip(k):
		key = ""
		visible = false
		return false
	key = k
	_clip = ""
	_anchor_ok = false
	_mag_held = false
	_pose("grip_" + k, 0.0)
	_ads_rot = _clip_rotations("grip_ads_" + k, "Left")
	_ref = _scene.find_child("gunref_" + k, true, false) as Node3D
	if gun.get_parent() != null:
		gun.get_parent().remove_child(gun)
	_ref.add_child(gun)
	gun.transform = Transform3D.IDENTITY
	_mag = _part(gun, "mag")
	if _mag != null:
		_mag_rest = _mag.transform
	_bind(k, gun)
	visible = true
	return true

## Same ruchome części broni, bez rąk (range_view.ARMS_RIG wyłączone albo broń bez chwytu): zamek / suwadło przy strzale i spust —
## `tick_parts` i `shot` działają tak samo, broń zostaje tam, gdzie jest.
func bind_parts(k: String, gun: Node3D) -> void:
	key = ""
	_mag = null
	_rl_bolt = 0.0
	_bind(k, gun)

## Ruchomy podzespół broni: fabryczny („…__<kind>”) albo część, która go zastępuje (meta `replaces` z GunModel.build); brak — null.
func _part(gun: Node3D, kind: String) -> Node3D:
	for n in gun.find_children("*__" + kind, "Node3D", true, false):
		return n
	for n in gun.get_children():
		if n is Node3D and (n.get_meta("replaces", []) as Array).has(kind):
			return n
	return null

func _bind(k: String, gun: Node3D) -> void:
	_parts_key = k
	_mag_dropped = false
	_lock = 0.0
	_open = 0.0
	rounds = -1
	_bolt = _part(gun, "bolt")
	_trig = _part(gun, "trigger")
	_pump = _part(gun, "pump")
	_bands = _part(gun, "bands")
	_tube = _part(gun, "tube") if k == "gniew4" else null
	_foregrip = _part(gun, "foregrip") if k == "gniew4" else null
	_coils = _part(gun, "coils")
	if k == "widmo1":
		var rail := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.017
		rm.bottom_radius = 0.017
		rm.height = 0.45
		var rmat := StandardMaterial3D.new()
		rmat.albedo_color = Color(0.28, 0.30, 0.33)
		rmat.metallic = 0.90
		rmat.roughness = 0.32
		rm.material = rmat
		rail.mesh = rm
		rail.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		rail.position = Vector3(0.515, 0.154, 0.0)
		gun.add_child(rail)
	_gniew_breech = null
	_gniew_cases.clear()
	_gniew_round = null
	_gniew_tube_lug = null
	_srut_bolt = null
	_m83_port = null
	_m83_bolt_face = null
	_hkm9_hose = null
	_round = null
	_slide_dir = P64_SLIDE if k == "p64" else MAG_SLIDE
	_c6_bolt = null
	_c6_hook = null
	_c6_rubber = null
	_c6_links.clear()
	_c6_ends.clear()
	_c6_pull = 0.0
	_cable.clear()
	_cable_joints.clear()
	_coil_rings.clear()
	_coil_glow = [0.0, 0.0, 0.0]
	charge = 0.0
	_cell_mats.clear()
	_rack_t = -1.0
	_racked = false
	_port_x = 0.194
	_p64_port = null
	if CHIPS.has(k):
		for mi in _meshes(_tube) if k == "gniew4" and _tube != null else [_body(gun, k)]:
			if mi != null:
				mi.mesh = _cut(mi.mesh, 1, func(c: Vector3) -> int: return -1 if CHIPS[k].has_point(c) else 0)[0]
	if k == "srut8":
		_round = _build_round()
		gun.add_child(_round)
	elif k == "ciegno6":
		_build_crossbow(gun)
	elif k == "widmo1":
		_build_coil_rings(gun)
	if k == "m83" or k == "sokol6":
		# Otwarte okno wyrzutowe (M-83, SOKÓŁ-6) z obramowaniem i jasne suwadło na prawej (+z) ścianie komory.
		var port_at := Vector3(0.168, 0.149, 0.0254) if k == "m83" else Vector3(0.186, 0.1625, 0.0258)
		var port_k := Vector3.ONE if k == "m83" else Vector3(0.86, 0.68, 1.0)
		_port_x = port_at.x + 0.026 * port_k.x
		var port_grp := Node3D.new()
		port_grp.position = port_at
		port_grp.scale = port_k
		var pfr := MeshInstance3D.new()
		var pfm := BoxMesh.new()
		pfm.size = Vector3(0.122, 0.038, 0.004)
		var pfmat := StandardMaterial3D.new()
		pfmat.albedo_color = Color(0.28, 0.30, 0.33)
		pfmat.metallic = 0.88
		pfmat.roughness = 0.32
		pfm.material = pfmat
		pfr.mesh = pfm
		port_grp.add_child(pfr)
		var mp := MeshInstance3D.new()
		var mpm := BoxMesh.new()
		mpm.size = Vector3(0.114, 0.032, 0.005)
		var mpmat := StandardMaterial3D.new()
		mpmat.albedo_color = Color(0.012, 0.012, 0.016)
		mpmat.roughness = 0.98
		mpmat.metallic_specular = 0.03
		mpm.material = mpmat
		mp.mesh = mpm
		mp.position = Vector3(0.0, 0.0, 0.0012)
		port_grp.add_child(mp)
		# Wnętrze komory zamkowej: prowadnice suwadła i brzeg komory nabojowej.
		var rail_m := StandardMaterial3D.new()
		rail_m.albedo_color = Color(0.50, 0.52, 0.56)
		rail_m.metallic = 0.92
		rail_m.roughness = 0.24
		var guide_top := MeshInstance3D.new()
		var gtm := BoxMesh.new()
		gtm.size = Vector3(0.108, 0.0045, 0.004)
		gtm.material = rail_m
		guide_top.mesh = gtm
		guide_top.position = Vector3(0.0, 0.0105, 0.0032)
		port_grp.add_child(guide_top)
		var guide_bot := MeshInstance3D.new()
		var gbm := BoxMesh.new()
		gbm.size = Vector3(0.108, 0.004, 0.004)
		gbm.material = pfmat
		guide_bot.mesh = gbm
		guide_bot.position = Vector3(0.0, -0.011, 0.0030)
		port_grp.add_child(guide_bot)
		var ch_ring := MeshInstance3D.new()
		var crm := CylinderMesh.new()
		crm.top_radius = 0.0085
		crm.bottom_radius = 0.0085
		crm.height = 0.016
		crm.material = rail_m
		ch_ring.mesh = crm
		ch_ring.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		ch_ring.position = Vector3(0.044, -0.001, 0.0020)
		port_grp.add_child(ch_ring)
		port_grp.visible = false
		gun.add_child(port_grp)
		_m83_port = port_grp
		var mb := Node3D.new()
		var mb_b := MeshInstance3D.new()
		var mbm := BoxMesh.new()
		mbm.size = Vector3(0.048, 0.024, 0.008)
		var mbmat := StandardMaterial3D.new()
		mbmat.albedo_color = Color(0.88, 0.90, 0.92)
		mbmat.metallic = 0.95
		mbmat.roughness = 0.16
		mbm.material = mbmat
		mb_b.mesh = mbm
		mb.add_child(mb_b)
		var mb_ext := MeshInstance3D.new()
		var mem := BoxMesh.new()
		mem.size = Vector3(0.022, 0.007, 0.011)
		mem.material = pfmat
		mb_ext.mesh = mem
		mb_ext.position = Vector3(0.010, 0.003, 0.002)
		mb.add_child(mb_ext)
		mb.position = Vector3(_port_x, port_at.y, port_at.z + 0.0026)
		mb.scale = port_k
		mb.visible = false
		gun.add_child(mb)
		_m83_bolt_face = mb
	if k == "hkm9":
		# Rura gazowa z obejmami i mosiężny zawór, od którego wychodzi wąż do zbiornika.
		var cr_m := StandardMaterial3D.new()
		cr_m.albedo_color = Color(0.26, 0.28, 0.30)
		cr_m.metallic = 0.88
		cr_m.roughness = 0.34
		var br_m := StandardMaterial3D.new()
		br_m.albedo_color = Color(0.84, 0.68, 0.26)
		br_m.metallic = 0.92
		br_m.roughness = 0.26
		var rail_pipe := MeshInstance3D.new()
		var rpm := CylinderMesh.new()
		rpm.top_radius = 0.014
		rpm.bottom_radius = 0.014
		rpm.height = 0.50
		rpm.material = cr_m
		rail_pipe.mesh = rpm
		rail_pipe.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		rail_pipe.position = Vector3(0.465, 0.094, 0.0)
		gun.add_child(rail_pipe)
		for cx in [0.24, 0.40, 0.56]:
			var collar := MeshInstance3D.new()
			var clm := CylinderMesh.new()
			clm.top_radius = 0.024
			clm.bottom_radius = 0.024
			clm.height = 0.020
			clm.material = cr_m
			collar.mesh = clm
			collar.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			collar.position = Vector3(cx, 0.088, 0.0)
			gun.add_child(collar)
		var valve := MeshInstance3D.new()
		var vm := CylinderMesh.new()
		vm.top_radius = 0.017
		vm.bottom_radius = 0.014
		vm.height = 0.052
		vm.material = br_m
		valve.mesh = vm
		valve.position = Vector3(0.240, 0.072, 0.036)
		valve.rotation_degrees = Vector3(72.0, 0.0, 0.0)
		gun.add_child(valve)
		# Wąż Ø28 mm w stalowym oplocie: 5 odcinków z pierścieniami, na końcach mosiężne złączki.
		var hose_grp := Node3D.new()
		var braid_m := StandardMaterial3D.new()
		braid_m.albedo_color = Color(0.46, 0.49, 0.52)
		braid_m.metallic = 0.88
		braid_m.roughness = 0.30
		var ring_m := StandardMaterial3D.new()
		ring_m.albedo_color = Color(0.14, 0.15, 0.17)
		ring_m.metallic = 0.72
		ring_m.roughness = 0.44
		for hi in 5:
			var hseg := Node3D.new()
			hseg.name = "H%d" % hi
			var tube_m := MeshInstance3D.new()
			var hsm := CylinderMesh.new()
			hsm.top_radius = 0.014
			hsm.bottom_radius = 0.014
			hsm.height = 1.0
			hsm.material = braid_m
			tube_m.mesh = hsm
			hseg.add_child(tube_m)
			for ry in [-0.28, 0.0, 0.28]:
				var rng := MeshInstance3D.new()
				var rgm := CylinderMesh.new()
				rgm.top_radius = 0.016
				rgm.bottom_radius = 0.016
				rgm.height = 0.14
				rgm.material = br_m if (hi == 0 and ry < 0.0) or (hi == 4 and ry > 0.0) else ring_m
				rng.mesh = rgm
				rng.position = Vector3(0.0, ry, 0.0)
				hseg.add_child(rng)
			hose_grp.add_child(hseg)
		hose_grp.visible = false
		gun.add_child(hose_grp)
		_hkm9_hose = hose_grp
	if k == "srut8":
		# Ciemne okno wyrzutowe i cofający się zamek na prawej ściance komory SRUT-8 (zmierzona: z = 0,017–0,020).
		var frame := MeshInstance3D.new()
		var frm := BoxMesh.new()
		frm.size = Vector3(0.108, 0.038, 0.008)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.10, 0.11, 0.12)
		fmat.metallic = 0.78
		fmat.roughness = 0.42
		frm.material = fmat
		frame.mesh = frm
		frame.position = Vector3(0.152, 0.128, 0.0162)              # wpuszczone w ściankę: na zewnątrz wystaje niecały milimetr
		gun.add_child(frame)
		var sp := MeshInstance3D.new()
		var spm := BoxMesh.new()
		spm.size = Vector3(0.096, 0.030, 0.005)
		var spmat := StandardMaterial3D.new()
		spmat.albedo_color = Color(0.008, 0.008, 0.010)
		spmat.roughness = 0.99
		spmat.metallic_specular = 0.01
		spm.material = spmat
		sp.mesh = spm
		sp.position = Vector3(0.152, 0.128, 0.0179)
		gun.add_child(sp)
		var sbmat := StandardMaterial3D.new()
		sbmat.albedo_color = Color(0.76, 0.79, 0.83)
		sbmat.metallic = 0.94
		sbmat.roughness = 0.20
		# Podajnik i krawędź komory widoczne w otwartym oknie.
		var s_in := MeshInstance3D.new()
		var sim := BoxMesh.new()
		sim.size = Vector3(0.088, 0.004, 0.004)
		sim.material = sbmat
		s_in.mesh = sim
		s_in.position = Vector3(0.152, 0.117, 0.0187)
		gun.add_child(s_in)
		var s_ch := MeshInstance3D.new()
		var scm := CylinderMesh.new()
		scm.top_radius = 0.0085
		scm.bottom_radius = 0.0085
		scm.height = 0.014
		scm.material = sbmat
		s_ch.mesh = scm
		s_ch.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		s_ch.position = Vector3(0.192, 0.128, 0.0122)
		gun.add_child(s_ch)
		var sb := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(0.052, 0.025, 0.006)
		sbm.material = sbmat
		sb.mesh = sbm
		sb.position = Vector3(0.156, 0.128, 0.0182)
		gun.add_child(sb)
		_srut_bolt = sb
	if k == "gniew4":
		# Zawias łamanej lufy: ucho korpusu, sworzeń i ucho lufy, które obraca się razem z nią.
		var hinge_m := StandardMaterial3D.new()
		hinge_m.albedo_color = Color(0.24, 0.26, 0.28)
		hinge_m.metallic = 0.88
		hinge_m.roughness = 0.34
		var pin_m := StandardMaterial3D.new()
		pin_m.albedo_color = Color(0.78, 0.80, 0.82)
		pin_m.metallic = 0.95
		pin_m.roughness = 0.18
		var knuckle := MeshInstance3D.new()
		var km := BoxMesh.new()
		km.size = Vector3(0.050, 0.016, 0.068)
		km.material = hinge_m
		knuckle.mesh = km
		knuckle.position = HINGE + Vector3(-0.014, -0.004, 0.0)
		gun.add_child(knuckle)
		var tube_lug := MeshInstance3D.new()
		var tlm := BoxMesh.new()
		tlm.size = Vector3(0.048, 0.018, 0.052)
		tlm.material = hinge_m
		tube_lug.mesh = tlm
		tube_lug.position = HINGE + Vector3(0.024, 0.008, 0.0)
		gun.add_child(tube_lug)
		_gniew_tube_lug = tube_lug
		var pin := MeshInstance3D.new()
		var pim := CylinderMesh.new()
		pim.top_radius = 0.0078
		pim.bottom_radius = 0.0078
		pim.height = 0.078
		pim.material = pin_m
		pin.mesh = pim
		pin.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		pin.position = HINGE
		gun.add_child(pin)
		_build_drum(gun)
		# Szkło celownika GNIEW-4: ciemne, z powłoką antyrefleksyjną i małym punktem kolimatora.
		var lens_m := StandardMaterial3D.new()
		lens_m.albedo_color = Color(0.02, 0.06, 0.055, 0.88)
		lens_m.metallic = 0.22
		lens_m.roughness = 0.03
		lens_m.metallic_specular = 1.0
		lens_m.emission_enabled = true
		lens_m.emission = Color(0.04, 0.14, 0.12)
		lens_m.emission_energy_multiplier = 0.12
		lens_m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		for lx in [0.094, 0.232]:
			var lens := MeshInstance3D.new()
			var lm := CylinderMesh.new()
			lm.top_radius = 0.0165
			lm.bottom_radius = 0.0165
			lm.height = 0.003
			lm.material = lens_m
			lens.mesh = lm
			lens.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			lens.position = Vector3(lx, 0.249, 0.0)
			gun.add_child(lens)
		var rdot := MeshInstance3D.new()
		var rdm := SphereMesh.new()
		rdm.radius = 0.0018
		rdm.height = 0.0036
		var rdm_m := StandardMaterial3D.new()
		rdm_m.albedo_color = Color(1.0, 0.16, 0.08)
		rdm_m.emission_enabled = true
		rdm_m.emission = Color(1.0, 0.18, 0.06)
		rdm_m.emission_energy_multiplier = 3.4
		rdm.material = rdm_m
		rdot.mesh = rdm
		rdot.position = Vector3(0.098, 0.249, 0.0)
		gun.add_child(rdot)
	_part_mags.clear()
	_part_mags_rest.clear()
	for n in gun.find_children("*__*", "Node3D", true, false):
		var c := String(n.name).get_slice("__", 1)
		if c in ["mag", "tank"]:
			_part_mags.append(n as Node3D)
			_part_mags_rest.append((n as Node3D).transform)
	for n in gun.get_children():
		var swaps: Array = n.get_meta("replaces", [])
		if n is Node3D and (swaps.has("mag") or swaps.has("tank")):
			_part_mags.append(n as Node3D)
			_part_mags_rest.append((n as Node3D).transform)
	if _hkm9_hose != null and not _part_mags.is_empty():
		_tank_side = GunModel.bounds(_part_mags[0]).end.z
	if k == "p64":
		_build_p64(gun)
	elif k == "lr7":
		_cut_cable(gun)
	elif k == "sokol6":
		_cut_sokol(gun)
	if (k == "lr7" or k == "widmo1") and not _part_mags.is_empty():
		for mi in _meshes(_part_mags[0]):
			for si in mi.mesh.get_surface_count():
				var em := mi.get_active_material(si) as StandardMaterial3D
				if em != null and em.emission_enabled:
					_cell_mats.append([em, em.emission_energy_multiplier])
	if _bolt != null:
		_bolt_rest = _bolt.transform
	if _trig != null:
		_trig_rest = _trig.transform
	if _pump != null:
		_pump_rest = _pump.transform
	if _bands != null:
		_bands_rest = _bands.transform
	if _tube != null:
		_tube_rest = _tube.transform
	if _foregrip != null:
		_foregrip_rest = _foregrip.transform
	if _coils != null:
		_coils_rest = _coils.transform
	var info := Char3D.gun_info(k)
	_trig_pivot = info.get("trigger", TRIGGER_PIVOT)
	_travel = float(_meta.get(k, {}).get("reload_empty", {}).get("bolt_travel", info.get("slide", 0.08)))

## Poza w danej chwili: chwyt albo przeładowanie (`empty` — z pustego, z odciągnięciem suwadła) w postępie `u` 0..1 (WeaponController.reload_progress).
## Magazynek przechodzi do lewej dłoni od `mag_out` do `mag_in` klipu. `ads` 0..1 — celowanie: lewa ręka przechodzi z chwytu z boku
## łoża (od biodra, jak w CS) do podparcia od spodu (palce na wierzchu osłony zasłaniałyby muszkę); prawa i broń bez zmian.
func animate(reloading: bool, empty: bool, u: float, ads := 0.0) -> void:
	if key == "":
		return
	var clip := ("reload_empty_" if empty else "reload_") + key
	if not reloading or not _anim.has_animation(clip):
		_release_mag()
		_pose("grip_" + key, 0.0)
		var w := smoothstep(0.0, ADS_SWITCH, ads)
		if w > 0.0:
			for bi in _ads_rot:
				_skel.set_bone_pose_rotation(bi, _skel.get_bone_pose_rotation(bi).slerp(_ads_rot[bi], w))
		_anchor = gun_in_rig()
		_anchor_ok = true
		return
	_pose(clip, u * _anim.get_animation(clip).length)
	var m: Dictionary = _meta.get(key, {}).get(clip.trim_suffix("_" + key), {})
	_rl_bolt = 0.0
	if m.has("bolt"):                                            # suwadło za rączką: chwyt → odciągnięcie (tor dłoni), puszczenie → powrót
		var b: Array = m["bolt"]
		if u >= float(b[0]) and u < float(b[2]):
			_rl_bolt = smoothstep(float(b[0]), float(b[1]), u)
	if _mag == null or m.is_empty():
		return
	var held := u >= float(m["mag_out"]) and u < float(m["mag_in"])
	if held and not _mag_held:
		_mag_off = hand_global("Left").affine_inverse() * _mag.global_transform
		_mag_held = true
	elif not held:
		_release_mag()
	if _mag_held:
		_mag.global_transform = hand_global("Left") * _mag_off

## Strzał: suwadło rusza w tył i wraca (ok. 60 ms), spust ściągnięty.
func shot() -> void:
	_cycle_t = 0.0
	_trig_t = 1.0

## Nabój 12/70 wzdłuż lufy (+x): czerwona łuska z mosiężnym denkiem.
func _build_round() -> Node3D:
	var root := Node3D.new()
	var hull := StandardMaterial3D.new()
	hull.albedo_color = Color(0.50, 0.05, 0.04)
	hull.roughness = 0.42
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.80, 0.62, 0.28)
	brass.metallic = 0.92
	brass.roughness = 0.28
	for spec in [[0.0102, 0.050, 0.008, hull], [0.0106, 0.016, -0.025, brass], [0.0112, 0.0025, -0.034, brass]]:
		var c := CylinderMesh.new()
		c.top_radius = spec[0]
		c.bottom_radius = spec[0]
		c.height = spec[1]
		c.radial_segments = 20
		c.rings = 0
		c.material = spec[3]
		var mi := MeshInstance3D.new()
		mi.mesh = c
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.basis = Basis(Vector3.BACK, PI * 0.5)
		mi.position.x = spec[2]
		root.add_child(mi)
	root.visible = false
	return root

## Kopia magazynka do upuszczenia (range_view.gd), do postawienia w `mag_drop_local` × środek z meta `at` (układ broni).
func loose_mag(gun: Node3D) -> Node3D:
	return GunModel.loose_mag(gun, _part_mags)

## Model bieżącej broni ma ruchomy zamek (przeładowanie z pustego kończy się jego powrotem)?
func has_bolt() -> bool:
	return _bolt != null and is_instance_valid(_bolt)

## Co klatkę: cykl suwadła, spust, pompka SRUT-8, magazynki/zbiorniki (w tym wypadanie przy EMPTY i dobijanie przy CLEAR), cięciwa i łamana lufa.
func tick_parts(delta: float, held: bool, reload_u := -1.0, reload_empty := false, clearing := false, pump_u := -1.0) -> void:
	_cycle_t += delta
	_trig_t = move_toward(_trig_t, 1.0 if held else 0.0, delta * 14.0)
	if reload_u < 0.0:
		_mag_dropped = false
	var travel := _travel
	var c := 0.0
	if _cycle_t < CYCLE_BACK:
		c = _cycle_t / CYCLE_BACK
	elif _cycle_t < CYCLE_BACK + CYCLE_FWD:
		c = 1.0 - (_cycle_t - CYCLE_BACK) / CYCLE_FWD
	var bolt_rl := _rl_bolt
	if key == "" and reload_u >= 0.0:
		if clearing:
			bolt_rl = maxf(bolt_rl, sin(PI * clampf((reload_u - 0.44) / 0.36, 0.0, 1.0)))
		elif reload_empty and _parts_key != "p64":
			bolt_rl = maxf(bolt_rl, pow(sin(PI * clampf((reload_u - 0.78) / 0.16, 0.0, 1.0)), 2.0))   # kwadrat: miękki początek i koniec
	if _parts_key == "p64" and key == "":
		# Pusty P-64: zamek zostaje z tyłu od ostatniego strzału do zrzutu z zatrzasku pod koniec przeładowania.
		var locked := reload_u < 0.80 if reload_u >= 0.0 and reload_empty else rounds == 0
		if locked and not clearing:
			_lock = maxf(move_toward(_lock, 1.0, delta / LOCK_IN), c)
		else:
			_lock = move_toward(_lock, 0.0, delta / LOCK_OUT)
		bolt_rl = maxf(bolt_rl, smoothstep(0.0, 1.0, _lock))
	if _bolt != null and is_instance_valid(_bolt):
		var b_sl := maxf(c, bolt_rl)
		_bolt.transform = _bolt_rest.translated_local(Vector3(-travel * b_sl, 0.0, 0.0))
		if _p64_port != null and is_instance_valid(_p64_port):
			_p64_port.visible = b_sl > 0.2
		if _m83_port != null and is_instance_valid(_m83_port):
			_m83_port.visible = b_sl > 0.12
		if _m83_bolt_face != null and is_instance_valid(_m83_bolt_face):
			_m83_bolt_face.visible = b_sl > 0.12
			_m83_bolt_face.position.x = _port_x - 0.056 * b_sl
	if _trig != null and is_instance_valid(_trig):               # język spustu obraca się wokół nasady (pod komorą) w tył
		var piv := _trig_pivot
		_trig.transform = _trig_rest * Transform3D(Basis(Vector3.BACK, deg_to_rad(-TRIGGER_PULL) * _trig_t), piv - Basis(Vector3.BACK, deg_to_rad(-TRIGGER_PULL) * _trig_t) * piv)
	if _pump != null and is_instance_valid(_pump):
		# Czółenko SRUT-8 cofa się o 17,5 cm, do komory, i odsłania rurę magazynka; zamek cofa się z nim i odsłania okno.
		var pull := sin(PI * clampf(pump_u, 0.0, 1.0)) if pump_u >= 0.0 else 0.0
		if clearing and reload_u >= 0.0:                         # zacięcie usuwa ruch pompki, w tym samym czasie co zamek innych broni
			pull = maxf(pull, sin(PI * clampf((reload_u - 0.44) / 0.36, 0.0, 1.0)))
		# Pusta broń: pierwszy nabój od razu wchodzi do komory (przerwane ładowanie zostawia broń gotową do strzału), reszta idzie do rury.
		if reload_u < 0.0:
			_racked = false
		elif reload_empty and not clearing and not _racked and rounds == 0 and reload_u >= 0.62:
			_racked = true
			_rack_t = 0.0
		if _rack_t >= 0.0:
			_rack_t += delta / RACK
			pull = maxf(pull, sin(PI * clampf(_rack_t, 0.0, 1.0)))
			if _rack_t >= 1.0:
				_rack_t = -1.0
		_pump.transform = _pump_rest.translated_local(Vector3(-0.175 * pull, 0.0, 0.0))
		if _srut_bolt != null and is_instance_valid(_srut_bolt):
			_srut_bolt.position.x = 0.156 - 0.044 * pull
			_srut_bolt.scale.x = lerpf(1.78, 0.56, pull)
	if _c6_bolt != null and is_instance_valid(_c6_bolt):
		_pose_crossbow(delta, reload_u)
	if _parts_key == "gniew4" and _tube != null and is_instance_valid(_tube):
		# Ładowanie po jednym granacie to osobne przebiegi 0..1: między nimi broń zostaje otwarta, zamyka się przy ostatniej komorze albo po
		# przerwaniu ładowania.
		if reload_u < 0.0:
			_open = move_toward(_open, 0.0, delta / DRUM_SHUT)
		elif reload_u < 0.76:
			_open = maxf(_open, smoothstep(0.10, 0.24, reload_u))
		elif rounds < 0 or rounds + 1 >= _gniew_cases.size():
			_open = minf(_open, 1.0 - smoothstep(0.76, 0.92, reload_u))
		var rot := Basis(Vector3.BACK, deg_to_rad(-42.0) * _open)
		var hinge_xf := Transform3D(rot, HINGE - rot * HINGE)
		_tube.transform = _tube_rest * hinge_xf
		if _foregrip != null and is_instance_valid(_foregrip):
			_foregrip.transform = _foregrip_rest * hinge_xf
		if _gniew_tube_lug != null and is_instance_valid(_gniew_tube_lug):
			_gniew_tube_lug.transform = hinge_xf * Transform3D(Basis.IDENTITY, HINGE + Vector3(0.024, 0.008, 0.0))
		if _gniew_breech != null and is_instance_valid(_gniew_breech):
			_gniew_breech.visible = _open > 0.0
			_gniew_breech.position = DRUM_AT - Vector3(DRUM_HIDE * (1.0 - smoothstep(0.05, 0.45, _open)), 0.0, 0.0)
			var full := rounds if rounds >= 0 else 3
			# Pusta komora stoi u góry, nad otwartą lufą; po włożeniu granatu bęben przeskakuje o jedną.
			_gniew_breech.basis = Basis(Vector3.RIGHT, TAU / 6.0 * (full + smoothstep(0.66, 0.76, reload_u)))
			for i in _gniew_cases.size():
				_gniew_cases[i].visible = i < full
			_gniew_round.visible = reload_u >= 0.20 and full < _gniew_cases.size()
			if _gniew_round.visible:                                 # z przodu, zapalnikiem od strzelca, dnem do pierwszej pustej komory
				var far := 1.0 - smoothstep(0.20, 0.62, reload_u)
				_gniew_round.position = _gniew_cases[full].position + Vector3(0.17 * far, 0.05 * far * far, 0.05 * far * far) * _gniew_breech.basis
	if _coils != null and is_instance_valid(_coils):
		var kick := sin(PI * clampf(_cycle_t / 0.22, 0.0, 1.0)) if _cycle_t < 0.22 else 0.0
		_coils.transform = _coils_rest.translated_local(Vector3(-0.048 * kick, 0.0, 0.0))
	if not _coil_rings.is_empty():
		_pose_coil_rings(delta, reload_u)
	if not _cable.is_empty():
		_pose_cable(reload_u if not clearing else -1.0)
	if not _cell_mats.is_empty():
		# Założone ogniwo: okienko gaśnie, gdy nie ma styku, i mruga przy załączeniu zasilania.
		var lit := 1.0
		if reload_u >= 0.0 and not clearing:
			lit = 1.0 - smoothstep(0.08, 0.12, reload_u) + smoothstep(0.76, 0.79, reload_u) * (1.0 + 2.4 * absf(sin(PI * clampf((reload_u - 0.76) / 0.05, 0.0, 3.0))))
		for e in _cell_mats:
			(e[0] as StandardMaterial3D).emission_energy_multiplier = float(e[1]) * lit
	if key == "" and not _part_mags.is_empty():
		for i in _part_mags.size():
			var m := _part_mags[i]
			if not is_instance_valid(m):
				continue
			m.transform = _part_mags_rest[i]
			m.visible = true
		if reload_u >= 0.0:
			var drop_d := 0.068 if _parts_key == "hkm9" else 0.12
			var show_at := 0.38 if _parts_key == "p64" else 0.48     # długi magazynek P-64 wchodzi w chwyt na całej swojej wysokości
			if clearing:
				var tap := sin(PI * clampf((reload_u - 0.14) / 0.20, 0.0, 1.0))
				for i in _part_mags.size():
					if is_instance_valid(_part_mags[i]):
						_part_mags[i].transform = _part_mags_rest[i].translated_local(Vector3(0.0, 0.014 * tap, 0.0))
			elif reload_empty:
				if reload_u >= 0.10 and reload_u < 0.24:
					var d := smoothstep(0.10, 0.24, reload_u)
					for i in _part_mags.size():
						if is_instance_valid(_part_mags[i]):
							_part_mags[i].transform = _part_mags_rest[i].translated_local(_slide_dir * drop_d * d)
				elif reload_u >= 0.24 and reload_u < show_at:
					if not _mag_dropped:
						_mag_dropped = true
						mag_dropped_seq += 1
						mag_drop_local = Transform3D(Basis.IDENTITY, _slide_dir * drop_d)
					for i in _part_mags.size():
						if is_instance_valid(_part_mags[i]):
							_part_mags[i].visible = false
				elif reload_u >= show_at and reload_u < 0.80:
					var u_in := _seat_in(show_at, 0.70, reload_u)
					for i in _part_mags.size():
						if is_instance_valid(_part_mags[i]):
							_part_mags[i].transform = _part_mags_rest[i].translated_local(_slide_dir * drop_d * 1.25 * u_in)
			else:
				var out_d := smoothstep(0.12, 0.30, reload_u) * _seat_in(0.54, 0.72, reload_u)
				for i in _part_mags.size():
					if is_instance_valid(_part_mags[i]):
						_part_mags[i].transform = _part_mags_rest[i].translated_local(_slide_dir * drop_d * out_d)
	if _round != null and is_instance_valid(_round):
		_round.visible = reload_u >= 0.04 and reload_u < 0.66 and not clearing and _rack_t < 0.0
		if _round.visible:                                       # spod broni do okna ładowania, potem w przód do rury
			var a := smoothstep(0.04, 0.32, reload_u)
			var b := smoothstep(0.30, 0.62, reload_u)
			_round.position = Vector3(0.095, 0.005, 0.0).lerp(Vector3(0.130, 0.068, 0.0), a).lerp(Vector3(0.235, 0.0995, 0.0), b)
			_round.basis = Basis(Vector3.BACK, deg_to_rad(lerpf(34.0, 16.0, a) * (1.0 - b)))
	if _hkm9_hose != null and is_instance_valid(_hkm9_hose):
		_hkm9_hose.visible = false
		# Wąż do zbiornika tylko przy wymianie taktycznej (jak w TPP): z pustego zbiornik odpada, przy zacięciu zostaje na miejscu.
		if reload_u > 0.12 and reload_u < 0.72 and not reload_empty and not clearing and not _part_mags.is_empty() and is_instance_valid(_part_mags[0]):
			var bow := smoothstep(0.12, 0.24, reload_u) * (1.0 - smoothstep(0.60, 0.72, reload_u))     # łuk rośnie, gdy zbiornik odchodzi od gniazda
			var p0 := Vector3(0.240, 0.074, 0.050)
			var p3 := _part_mags[0].transform * Vector3(0.255, 0.090, _tank_side)
			var c1 := p0.lerp(p3, 0.30) + Vector3(-0.075, -0.025, 0.068) * bow
			var c2 := p0.lerp(p3, 0.70) + Vector3(-0.055, -0.055, 0.065) * bow
			var prev := p0
			for hi in 5:
				var t := float(hi + 1) / 5.0
				var mt := 1.0 - t
				var pt := mt * mt * mt * p0 + 3.0 * mt * mt * t * c1 + 3.0 * mt * t * t * c2 + t * t * t * p3
				var seg := _hkm9_hose.get_node_or_null("H%d" % hi) as Node3D
				if seg != null:
					var sp_h := pt - prev
					var ln_h := maxf(sp_h.length(), 0.01)
					var cy := sp_h / ln_h
					var cx := cy.cross(Vector3.UP)
					cx = cx.normalized() if cx.length() > 0.02 else Vector3.RIGHT
					seg.transform = Transform3D(Basis(cx, cy * ln_h, cx.cross(cy).normalized()), (prev + pt) * 0.5)
				prev = pt
			_hkm9_hose.visible = true

## Wsuwanie magazynka (1 — obok broni, 0 — na miejscu). Ogniwo LR-7 i WIDMO-1 staje tuż przed gniazdem i wskakuje w nie osobnym ruchem.
func _seat_in(from: float, to: float, u: float) -> float:
	if _parts_key != "lr7" and _parts_key != "widmo1":
		return 1.0 - smoothstep(from, to, u)
	return lerpf(1.0, 0.10, smoothstep(from, to - 0.05, u)) * (1.0 - pow(clampf((u - 0.715) / 0.045, 0.0, 1.0), 2.0))

## Naciąg CIĘGNO-6: gumy stoją na zaczepie, dopóki broń jest naładowana, po strzale szarpią do przodu i drgają. Przy ładowaniu najpierw
## naciąg (0,16–0,56), potem bełt wjeżdża po szynie od tyłu, pod prowadnicę, i kładzie się w rowku (0,56–0,80).
func _pose_crossbow(delta: float, reload_u: float) -> void:
	var loaded := rounds != 0
	var slack := 0.0                                             # po strzale: 0..1 skurcz gum za położenie spoczynkowe
	if reload_u >= 0.0:
		_c6_pull = maxf(_c6_pull, smoothstep(0.16, 0.56, reload_u))
	elif _cycle_t < 0.30:
		_c6_pull = clampf(1.0 - _cycle_t / 0.035, 0.0, 1.0)
		slack = sin(TAU * _cycle_t / 0.11) * exp(-_cycle_t * 14.0) if _c6_pull <= 0.0 else 0.0
	else:
		_c6_pull = move_toward(_c6_pull, 1.0 if loaded else 0.0, delta / 0.28)
	var drawn := _c6_pull > 0.0
	var sc := 1.0 - 0.16 * slack
	_c6_rubber.visible = not drawn
	_c6_rubber.transform = Transform3D(Basis.from_scale(Vector3(sc, 1.0, 1.0)), Vector3(C6_REST * (1.0 - sc), 0.0, 0.0))
	var back := -C6_DRAW * _c6_pull if drawn else (C6_REST - 0.54) * (1.0 - sc)
	_c6_hook.position.x = back
	for i in _c6_links.size():
		_c6_links[i].visible = drawn
		if drawn:
			_c6_links[i].transform = Props.span(_c6_ends[i][0], (_c6_ends[i][1] as Vector3) + Vector3(back, 0.0, 0.0))
	var far := 0.0
	var lift := 0.0
	if reload_u >= 0.0:
		_c6_bolt.visible = loaded or reload_u >= 0.56
		if not loaded:
			far = 1.0 - smoothstep(0.54, 0.76, reload_u)
			lift = 1.0 - smoothstep(0.70, 0.80, reload_u)
	else:
		_c6_bolt.visible = loaded and _cycle_t > 0.30
	var tilt := Basis(Vector3.BACK, deg_to_rad(-2.4) * lift)
	_c6_bolt.transform = Transform3D(tilt, C6_HOOP - tilt * C6_HOOP - tilt.x * 0.80 * far)

## Przewód LR-7: przed wyjęciem ogniwa odłącza się od niego i zwisa z przedniego gniazda, po dopięciu nowego wraca i wchodzi w jego gniazdo.
func _pose_cable(reload_u: float) -> void:
	var loose := smoothstep(0.03, 0.17, reload_u) * (1.0 - smoothstep(0.60, 0.77, reload_u)) if reload_u >= 0.0 else 0.0
	if loose <= 0.0:
		for seg in _cable:
			seg.transform = Transform3D.IDENTITY
		return
	var down := (_cable[0].get_parent() as Node3D).global_basis.inverse() * Vector3.DOWN
	var swing := 0.35 * exp(-maxf(reload_u - 0.17, 0.0) * 9.0) * cos(maxf(reload_u - 0.17, 0.0) * 34.0)
	var at := _cable_joints[0]
	for i in _cable.size():
		var rest := _cable_joints[i + 1] - _cable_joints[i]
		var ang := atan2(rest.y, rest.x)
		if ang > 0.0:
			ang -= TAU                                           # łuk idzie od przodu w dół i w tył: kąt maleje bez skoku
		var hang := atan2(down.y, down.x) + swing * float(i + 1) / float(_cable.size())
		var rot := Basis(Vector3.RIGHT, atan2(-down.z, -down.y) * loose) * Basis(Vector3.BACK, (hang - ang) * loose)
		_cable[i].transform = Transform3D(rot, at - rot * _cable_joints[i])
		at += rot * rest

## Pierścienie szyny WIDMO-1: przy ładowaniu zapalają się kolejno od komory do wylotu, przy strzale rozbłyskują razem, a po dopięciu baterii
## przebiega po nich impuls załączenia. Bez baterii są ciemne.
func _pose_coil_rings(delta: float, reload_u: float) -> void:
	for i in _coil_rings.size():
		var to := 0.0
		if charge > 0.0:
			to = 0.35 + 0.95 * smoothstep(0.25 * i, 0.25 * i + 0.35, charge)
		elif reload_u >= 0.0:
			to = 1.4 * sin(PI * clampf((reload_u - 0.76 - 0.035 * i) / 0.13, 0.0, 1.0))
		if _cycle_t < 0.16:
			to = 2.2
		_coil_glow[i] = maxf(to, move_toward(_coil_glow[i], to, delta * 7.0))
		var ring := _coil_rings[i]
		ring.visible = _coil_glow[i] > 0.02
		if ring.visible:
			((ring.mesh as TorusMesh).material as StandardMaterial3D).emission_energy_multiplier = 1.7 * _coil_glow[i]
			((ring.mesh as TorusMesh).material as StandardMaterial3D).albedo_color.a = clampf(_coil_glow[i] * 2.0, 0.0, 1.0)

# ---------------------------------------------------------------- szczegóły mechaniki

## Siatki węzła razem z nim samym.
static func _meshes(n: Node) -> Array:
	var out := n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		out.append(n)
	return out.filter(func(m: MeshInstance3D) -> bool: return m.mesh != null)

static func _solid(mesh: PrimitiveMesh, mat: Material, at := Transform3D.IDENTITY) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mesh.material = mat
	mi.mesh = mesh
	mi.transform = at
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func _metal(col: Color, metallic := 0.9, rough := 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	return m

## Obrót walca (oś y) wzdłuż lufy (x).
static func _along(at: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.BACK, -PI * 0.5), at)

static var _cuts := {}                   ## siatka modelu → jej części z `_cut` (rozcięcie raz na sesję)

## Rozdziela siatkę modelu broni na `count` siatek: `part_of` (środek trójkąta w układzie siatki) zwraca numer części, −1 odrzuca trójkąt.
## Część 0 (reszta broni) zachowuje tablice wierzchołków modelu, więc duża siatka nie jest przepisywana.
static func _cut(src: Mesh, count: int, part_of: Callable) -> Array:
	if _cuts.has(src):
		return _cuts[src]
	var out: Array = []
	for p in count:
		out.append(ArrayMesh.new())
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var lists: Array[PackedInt32Array] = []
		lists.resize(count)
		var run := -1                                            # trójkąty tej samej części leżą zwykle obok siebie: kopiowane całymi odcinkami
		var from := 0
		for t in range(0, idx.size(), 3):
			var p: int = part_of.call((pos[idx[t]] + pos[idx[t + 1]] + pos[idx[t + 2]]) / 3.0)
			if p != run:
				if run >= 0:
					lists[run].append_array(idx.slice(from, t))
				run = p
				from = t
		if run >= 0:
			lists[run].append_array(idx.slice(from))
		for p in range(1, count):
			_add_part(out[p], arr, lists[p], src.surface_get_material(s))
		if not lists[0].is_empty():
			arr[Mesh.ARRAY_INDEX] = lists[0]
			(out[0] as ArrayMesh).add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			(out[0] as ArrayMesh).surface_set_material((out[0] as ArrayMesh).get_surface_count() - 1, src.surface_get_material(s))
	_cuts[src] = out
	return out

## Dokłada do `to` powierzchnię z trójkątów `idx` tablic `arr`, tylko z używanymi wierzchołkami.
static func _add_part(to: ArrayMesh, arr: Array, idx: PackedInt32Array, mat: Material) -> void:
	if idx.is_empty():
		return
	var count: int = arr[Mesh.ARRAY_VERTEX].size()
	var remap := PackedInt32Array()
	remap.resize(count)
	remap.fill(-1)
	var used := PackedInt32Array()
	for i in idx.size():
		var v := idx[i]
		if remap[v] < 0:
			remap[v] = used.size()
			used.append(v)
		idx[i] = remap[v]
	var part := []
	part.resize(Mesh.ARRAY_MAX)
	for a in Mesh.ARRAY_MAX:
		if a != Mesh.ARRAY_INDEX and arr[a] != null and arr[a].size() > 0:
			part[a] = _pick(arr[a], used, arr[a].size() / count)
	part[Mesh.ARRAY_INDEX] = idx
	to.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part)
	to.surface_set_material(to.get_surface_count() - 1, mat)

## Wiersze `used` tablicy wierzchołków `from` (`stride` wartości na wierzchołek).
static func _pick(from: Variant, used: PackedInt32Array, stride: int) -> Variant:
	var to = from.duplicate()
	to.resize(used.size() * stride)
	for i in used.size():
		for c in stride:
			to[i * stride + c] = from[used[i] * stride + c]
	return to

## Węzeł na część wyciętą z `mi`: to samo miejsce i ten sam materiał (razem ze zużyciem broni z range_view.gd).
static func _piece(mi: MeshInstance3D, mesh: Mesh) -> MeshInstance3D:
	var out := MeshInstance3D.new()
	out.mesh = mesh
	out.transform = mi.transform
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for si in mesh.get_surface_count():
		out.set_surface_override_material(si, mi.get_surface_override_material(si))
	return out

## Główna siatka broni (`gun_<klucz>`), bez podzespołów.
static func _body(gun: Node3D, k: String) -> MeshInstance3D:
	for mi in _meshes(gun):
		if String(mi.name) == "gun_" + k:
			return mi
	return null

## Rączka suwadła SOKÓŁ-6: w modelu zrośnięta z komorą, tu osobny węzeł, który chodzi jak suwadło M-83. Zatrzask zostaje na broni, a wycinek
## czoła bębna, w modelu należący do korpusu, przechodzi do bębna.
func _cut_sokol(gun: Node3D) -> void:
	var body := _body(gun, "sokol6")
	if body == null:
		return
	var cut := _cut(body.mesh, 3, func(c: Vector3) -> int:
		if c.x < 0.211 or c.x > 0.238:
			return 0
		return 2 if c.y < 0.0 else 1 if c.y > 0.1535 and c.y < 0.1785 and c.z > 0.0272 else 0)
	body.mesh = cut[0]
	var handle := _piece(body, cut[1])
	handle.add_child(_solid(Props._cyl(0.0042, 0.016), _metal(Color(0.46, 0.47, 0.49), 0.9, 0.36), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.2245, 0.1655, 0.0330))))
	gun.add_child(handle)
	_bolt = handle
	if _part_mags.is_empty():
		return
	var drum := _part_mags[0]
	for mi in _meshes(drum):
		var parts := _cut(mi.mesh, 2, func(c: Vector3) -> int: return 1 if c.x < CATCH_X_DRUM else 0)
		mi.mesh = parts[0]
		gun.add_child(_piece(mi, parts[1]))
	if String(drum.get_meta("part", "")) == "":
		var patch := _piece(body, cut[2])
		patch.transform = drum.transform.affine_inverse() * body.transform
		drum.add_child(patch)

## Magazynek P-64 w chwycie (model ma tylko jego stopkę) oraz lufa i wnęka komory, które odsłania cofnięty zamek.
func _build_p64(gun: Node3D) -> void:
	if not _part_mags.is_empty():
		var mag := Props.p64_mag()
		mag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mag.transform = _part_mags_rest[0].affine_inverse() * PartsPose.p64_seat(Transform3D.IDENTITY)
		_part_mags[0].add_child(mag)
	var steel := _metal(Color(0.62, 0.65, 0.68), 0.88, 0.28)
	var dark := _metal(Color(0.02, 0.02, 0.025), 0.0, 0.95)
	var barrel := _solid(Props._cyl(0.0062, 0.100, -1.0, 24), steel, _along(Vector3(0.0955, 0.1665, 0.0)))
	var crown := TorusMesh.new()
	crown.inner_radius = 0.0042
	crown.outer_radius = 0.0064
	barrel.add_child(_solid(crown, steel, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0497, 0.0))))
	barrel.add_child(_solid(Props._cyl(0.0044, 0.0008, -1.0, 20), dark, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0502, 0.0))))
	gun.add_child(barrel)
	if _bolt != null:                                            # okno wyrzutowe zamka: ciemna wnęka po prawej i u góry, widać ją przy otwartym zamku
		_p64_port = Node3D.new()
		_p64_port.add_child(_solid(Props._box(Vector3(0.034, 0.0095, 0.0040)), dark, Transform3D(Basis.IDENTITY, Vector3(0.078, 0.1655, 0.0088))))
		_p64_port.add_child(_solid(Props._box(Vector3(0.034, 0.0095, 0.0040)), dark, Transform3D(Basis.IDENTITY, Vector3(0.078, 0.1735, 0.0066))))
		_bolt.add_child(_p64_port)
		# Tył zamka: w modelu wydrążony na kurek i szkielet, z postrzępionym brzegiem; pełna ścianka wypełnia go od środka.
		var back := _metal(Color(0.12, 0.122, 0.128), 0.7, 0.5)
		var lean := Basis(Vector3.BACK, deg_to_rad(-14.0))
		_bolt.add_child(_solid(Props._box(Vector3(0.008, 0.0150, 0.0202)), back, Transform3D(lean, Vector3(-0.0116, 0.1642, 0.0))))
		_bolt.add_child(_solid(Props._box(Vector3(0.006, 0.0085, 0.0160)), back, Transform3D(lean, Vector3(-0.0099, 0.1745, 0.0))))

## Odcina od ogniwa LR-7 przewód spiralny: zostaje przy broni w odcinkach, które `_pose_cable` zgina w łańcuch, a na końcu dostaje wtyk.
## Zatrzask magazynka zostaje na broni.
func _cut_cable(gun: Node3D) -> void:
	if _part_mags.is_empty() or _meshes(_part_mags[0]).is_empty():
		return
	var spec: Array = CABLES[String(_part_mags[0].get_meta("part", ""))]
	var mid: Vector2 = spec[0]
	var gaps: Array = spec[1]
	var cell := _meshes(_part_mags[0])[0] as MeshInstance3D
	var cut := _cut(cell.mesh, gaps.size() + 3, func(c: Vector3) -> int:
		if c.x < CATCH_X:
			return gaps.size() + 2
		if c.x > 0.2465 and c.y > 0.081:
			return -1
		if not (c.x > 0.262 and c.y > -0.03 or c.x > 0.236 and c.y > 0.012 or c.x > 0.2125 and c.y > 0.046):
			return 0
		var ang := rad_to_deg(atan2(c.y - mid.y, c.x - mid.x))
		if ang > 90.0:
			ang -= 360.0
		var i := 1
		while i <= gaps.size() and ang < float(gaps[i - 1]):
			i += 1
		return i)
	cell.mesh = cut[0]
	var steel := _metal(Color(0.36, 0.37, 0.39), 0.85, 0.42)
	var dark := _metal(Color(0.02, 0.02, 0.025), 0.0, 0.95)
	cell.add_child(_solid(Props._cyl(0.0036, 0.002, -1.0, 16), dark, _along(Vector3(0.2125, 0.0870, 0.0))))
	gun.add_child(_piece(cell, cut[1]))                          # przedni wtyk: nieruchomy
	gun.add_child(_piece(cell, cut[-1]))                         # zatrzask
	for i in gaps.size():
		var seg := _piece(cell, cut[i + 2])
		gun.add_child(seg)
		_cable.append(seg)
		var a := deg_to_rad(float(gaps[i]))
		_cable_joints.append(Vector3(mid.x + cos(a) * CABLE_R, mid.y + sin(a) * CABLE_R, 0.0))
	_cable_joints.append(Vector3(0.2125, 0.0870, 0.0))
	_cable[-1].add_child(_solid(Props._cyl(0.0052, 0.010, -1.0, 16), steel, _along(Vector3(0.2185, 0.0870, 0.0))))
	_cable[-1].add_child(_solid(Props._cyl(0.0030, 0.010, -1.0, 12), steel, _along(Vector3(0.2100, 0.0870, 0.0))))

## CIĘGNO-6: bełt i gumy są w modelu częścią łoża. Bełt przechodzi do osobnego węzła (z grotem), a pod nim zostaje stalowy rowek w drewnie; zaczepy gum
## jeżdżą razem z poprzeczką, zwisające gumy modelu zastępują po naciągnięciu proste odcinki.
func _build_crossbow(gun: Node3D) -> void:
	var body := _body(gun, "ciegno6")
	if body == null or _bands == null or _meshes(_bands).is_empty():
		return
	var cut := _cut(body.mesh, 2, func(c: Vector3) -> int:
		var az := absf(c.z)
		if c.x > 0.200 and c.x < 0.872:
			return 1 if c.y > 0.1468 and c.y < 0.1562 and az < 0.0078 else 0
		if c.x > 0.108:
			return 1 if c.y > 0.1467 and az < 0.0150 else 0
		return 1 if c.x > 0.070 and c.y > 0.1467 and az < 0.0095 else 0)
	body.mesh = cut[0]
	var steel := _metal(Color(0.60, 0.62, 0.64), 0.92, 0.30)
	var rail := _metal(Color(0.30, 0.30, 0.31), 0.45, 0.42)
	var wood := _metal(Color(0.27, 0.125, 0.055), 0.0, 0.5)
	gun.add_child(_solid(Props._box(Vector3(0.795, 0.0030, 0.0128)), rail, Transform3D(Basis.IDENTITY, Vector3(0.4675, 0.1460, 0.0))))
	gun.add_child(_solid(Props._box(Vector3(0.106, 0.0040, 0.0305)), wood, Transform3D(Basis.IDENTITY, Vector3(0.154, 0.1446, 0.0))))
	_c6_bolt = Node3D.new()
	_c6_bolt.add_child(_piece(body, cut[1]))
	_c6_bolt.add_child(_solid(Props._cyl(0.0056, 0.794, -1.0, 16), steel, _along(Vector3(0.473, 0.1494, 0.0))))    # dolna połowa pręta, w modelu wtopiona w łoże
	var tip := _part(gun, "tip")
	if tip != null:
		tip.get_parent().remove_child(tip)
		_c6_bolt.add_child(tip)
	gun.add_child(_c6_bolt)
	var bands := _meshes(_bands)[0] as MeshInstance3D
	var strips := _cut(bands.mesh, 3, func(c: Vector3) -> int:
		if absf(c.z) < 0.0205:
			return 0
		return 1 if c.x < 0.545 else 2)
	bands.mesh = strips[0]                                       # spód łoża i linka kołowrotka zostają na miejscu
	_c6_rubber = _piece(bands, strips[2])
	gun.add_child(_c6_rubber)
	_c6_hook = Node3D.new()
	_c6_hook.add_child(_piece(bands, strips[1]))
	_c6_hook.add_child(_solid(Props._cyl(0.0021, 0.048, -1.0, 12), steel, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0.470, 0.1515, 0.0))))
	for side in [1.0, -1.0]:
		var arm := _solid(Props._cyl(0.0021, 1.0, -1.0, 12), steel)
		arm.transform = Props.span(Vector3(0.470, 0.1520, 0.0235 * side), Vector3(0.464, 0.1290, 0.0300 * side))
		_c6_hook.add_child(arm)
	gun.add_child(_c6_hook)
	var latex := _metal(Color(0.68, 0.45, 0.23), 0.0, 0.36)
	var fit := String(_bands.get_meta("part", ""))
	for i in (C6_KNOTS[fit] as Array).size():
		for side in [1.0, -1.0]:
			var flip := Vector3(1.0, 1.0, side)
			var link := _solid(Props._cyl(0.0054, 1.0, -1.0, 16), latex)
			link.visible = false
			gun.add_child(link)
			_c6_links.append(link)
			_c6_ends.append([(PartsPose.BAND_MOUNTS[fit][i] as Vector3) * flip, (C6_KNOTS[fit][i] as Vector3) * flip])

## Trzy świecące pierścienie na uzwojeniach WIDMO-1.
func _build_coil_rings(gun: Node3D) -> void:
	for x in COIL_X:
		var m := _metal(Color(0.22, 0.88, 1.0), 0.0, 0.3)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.emission_enabled = true
		m.emission = Color(0.18, 0.84, 1.0)
		var t := TorusMesh.new()
		t.inner_radius = 0.0425
		t.outer_radius = 0.0465
		var ring := _solid(t, m, _along(Vector3(x, 0.152, 0.0)))
		ring.visible = false
		gun.add_child(ring)
		_coil_rings.append(ring)

## Czoło bębna GNIEW-4 z sześcioma komorami w osi lufy, granaty w komorach i ten, który właśnie wchodzi; lufa dostaje tylny pierścień.
func _build_drum(gun: Node3D) -> void:
	var paint := _metal(Color(0.30, 0.32, 0.20), 0.35, 0.55)
	var face_m := _metal(Color(0.62, 0.64, 0.66), 0.85, 0.34)
	var rim_m := _metal(Color(0.82, 0.84, 0.86), 0.92, 0.22)
	var wall := _metal(Color(0.42, 0.44, 0.46), 0.75, 0.42)
	wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := _metal(Color(0.02, 0.02, 0.025), 0.0, 0.95)
	_gniew_breech = Node3D.new()
	_gniew_breech.visible = false
	var shell := Props._cyl(DRUM_R, 0.016, -1.0, 40)
	shell.cap_top = false
	_gniew_breech.add_child(_solid(shell, paint, _along(Vector3(-0.008, 0.0, 0.0))))
	var face := MeshInstance3D.new()
	face.mesh = _drum_face(6, 40)
	face.material_override = face_m
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_gniew_breech.add_child(face)
	_gniew_breech.add_child(_solid(Props._cyl(0.0085, 0.006, 0.0070, 20), rim_m, _along(Vector3(0.001, 0.0, 0.0))))      # oś bębna
	for i in 6:
		var a := TAU * float(i) / 6.0 + PI * 0.5
		var at := Vector3(0.0, sin(a) * DRUM_RING, cos(a) * DRUM_RING)
		var bore := Props._cyl(DRUM_BORE, 0.0135, -1.0, 28)
		bore.cap_top = false
		bore.cap_bottom = false
		_gniew_breech.add_child(_solid(bore, wall, _along(at + Vector3(-0.00675, 0.0, 0.0))))
		_gniew_breech.add_child(_solid(Props._cyl(DRUM_BORE, 0.0005, -1.0, 28), dark, _along(at + Vector3(-0.0132, 0.0, 0.0))))
		var lip := TorusMesh.new()
		lip.inner_radius = DRUM_BORE - 0.0006
		lip.outer_radius = DRUM_BORE + 0.0014
		_gniew_breech.add_child(_solid(lip, rim_m, _along(at)))
		var nade := _build_grenade()
		nade.position = at
		_gniew_breech.add_child(nade)
		_gniew_cases.append(nade)
	_gniew_round = _build_grenade()
	_gniew_breech.add_child(_gniew_round)
	gun.add_child(_gniew_breech)
	if _tube != null:
		var ring := Props._cyl(0.0335, 0.004, -1.0, 40)
		_tube.add_child(_solid(ring, face_m, _along(Vector3(0.2570, 0.141, 0.0))))
		_tube.add_child(_solid(Props._cyl(0.0170, 0.0006, -1.0, 28), dark, _along(Vector3(0.2548, 0.141, 0.0))))
		var lip := TorusMesh.new()
		lip.inner_radius = 0.0166
		lip.outer_radius = 0.0190
		_tube.add_child(_solid(lip, rim_m, _along(Vector3(0.2550, 0.141, 0.0))))

## Granat 40 mm zapalnikiem do przodu (+x), początek układu w czole komory: oliwkowy korpus, mosiężny pierścień prowadzący i czepiec.
func _build_grenade() -> Node3D:
	var root := Node3D.new()
	var olive := _metal(Color(0.32, 0.42, 0.20), 0.1, 0.46)
	var brass := _metal(Color(0.90, 0.72, 0.28), 0.92, 0.26)
	root.add_child(_solid(Props._cyl(DRUM_BORE - 0.0010, 0.040, -1.0, 28), olive, _along(Vector3(-0.0245, 0.0, 0.0))))
	root.add_child(_solid(Props._cyl(DRUM_BORE - 0.0004, 0.004, -1.0, 28), brass, _along(Vector3(-0.0075, 0.0, 0.0))))
	root.add_child(_solid(Props._cyl(DRUM_BORE - 0.0006, 0.009, -1.0, 28), brass, _along(Vector3(-0.0490, 0.0, 0.0))))
	var nose := SphereMesh.new()
	nose.radius = DRUM_BORE - 0.0010
	nose.height = 0.024
	nose.radial_segments = 28
	nose.rings = 12
	root.add_child(_solid(nose, brass, _along(Vector3(-0.0055, 0.0, 0.0))))
	return root

## Tarcza (normalna +x) z `n` otworami na komory: każdy wycinek koła to pas trójkątów od brzegu otworu do brzegu wycinka.
static func _drum_face(n: int, steps: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.RIGHT)
	for i in n:
		var a := TAU * float(i) / n + PI * 0.5
		var c := Vector2(cos(a), sin(a)) * DRUM_RING                 # (z, y)
		var pts: Array = []
		for k in steps + 1:
			var d := Vector2.from_angle(a + TAU * float(k) / steps)
			var reach := -c.dot(d) + sqrt(maxf(0.0, pow(c.dot(d), 2.0) - c.length_squared() + DRUM_R * DRUM_R))
			for side in [1.0, -1.0]:
				var nrm := Vector2.from_angle(a + side * (PI / n + PI * 0.5))
				if nrm.dot(d) > 1e-4:
					reach = minf(reach, -nrm.dot(c) / nrm.dot(d))
			pts.append([c + d * DRUM_BORE, c + d * maxf(reach, DRUM_BORE)])
		for k in steps:
			for p: Vector2 in [pts[k][0], pts[k][1], pts[k + 1][1], pts[k][0], pts[k + 1][1], pts[k + 1][0]]:
				st.add_vertex(Vector3(0.0, p.y, p.x))
	return st.commit()

## Zdarzenia dźwiękowe klipu przeładowania (`[[u, klucz], …]` z fp_grip.py), puste — brak.
func events(empty: bool) -> Array:
	return _meta.get(key, {}).get("reload_empty" if empty else "reload", {}).get("events", [])

## Czy przeładowanie tej broni ma klip z własnymi dźwiękami mechaniki (wtedy ogólny dźwięk „reload” milczy).
func has_reload_clip(k: String) -> bool:
	return ok and _anim.has_animation("reload_" + k)

func _release_mag() -> void:
	if _mag != null and _mag_held:
		_mag.transform = _mag_rest
	_mag_held = false

## Obroty kości strony `side` z pierwszej klatki klipu (kość → kwaternion); pusty słownik — brak klipu.
func _clip_rotations(clip: String, side: String) -> Dictionary:
	var out := {}
	if not _anim.has_animation(clip):
		return out
	var a := _anim.get_animation(clip)
	for i in a.get_track_count():
		if a.track_get_type(i) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(a.track_get_path(i).get_subname(0))
		var bi := _skel.find_bone(bone)
		if bone.contains(side) and bi >= 0:
			out[bi] = a.rotation_track_interpolate(i, 0.0)
	return out

func _pose(clip: String, t: float) -> void:
	if clip != _clip:
		_clip = clip
		_anim.play(clip)
		_anim.pause()
	_anim.seek(t, true)

## Kość dłoni w świecie (po bieżącej pozie).
func hand_global(side: String) -> Transform3D:
	return _skel.global_transform * _skel.get_bone_global_pose(_skel.find_bone("mixamorig_%sHand" % side))

## Kotwica kadru: broń w układzie rąk z pozy chwytu. Kadr ustawia ręce tak, żeby TA broń stała w zadanym miejscu, więc ruch broni
## w klipie przeładowania (przechył, podbicie, szarpnięcie suwadła) jest widoczny, a nie znoszony.
func anchor() -> Transform3D:
	return _anchor if _anchor_ok else gun_in_rig()

## Oko w układzie broni w pozie chwytu: kość głowy szkieletu + EYE_OFF (do przodu i w górę, układ rigu — postać patrzy w +x). Pistolet
## przy przyrządach staje tak daleko od kamery, jak w ułożonej postawie od oczu (inaczej całe ciało idzie za bronią i ramiona wchodzą w kadr).
func eye_in_gun() -> Vector3:
	var hi := _skel.find_bone("mixamorig_Head")
	if hi < 0:
		return Vector3(-0.4, 0.05, 0.0)
	var head_rig := gun_in_rig().affine_inverse() * (_skel_in_rig() * (_skel.get_bone_global_pose(hi).origin + EYE_OFF))
	return head_rig

func _skel_in_rig() -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = _skel
	while n != null and n != self:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf

## Broń w układzie tego węzła (z bieżącej pozy szkieletu) — do ustawienia całych rąk tak, by broń stała w zadanym miejscu kadru.
func gun_in_rig() -> Transform3D:
	var xf := Transform3D.IDENTITY
	var n: Node = _ref
	while n != null and n != self:
		if n is Node3D:
			xf = (n as Node3D).transform * xf
		n = n.get_parent()
	return xf
