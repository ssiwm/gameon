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
const EYE_OFF := Vector3(0.09, 0.085, 0.0)   ## m — oczy względem nasady kości głowy (szkielet MPFB: do przodu i w górę)
const ADS_SWITCH := 0.3                 ## część wejścia w przyrządy, w której lewa dłoń zmienia chwyt (krótko: pozy pośrednie odrywają dłoń od łoża)
const META := "res://art/char3d/fp/fp_arms_scav.json"   ## momenty przeładowań z fp_grip.py: {broń: {klip: {secs, mag_out, mag_in}}}
const LOCK_IN := 0.08                   ## s — zamek P-64 dochodzi do zatrzasku po ostatnim naboju
const LOCK_OUT := 0.12                  ## s — i wraca po zrzucie
const DRUM_IN := Transform3D(Basis.IDENTITY, Vector3(0.117, 0.117, 0.0))      ## bęben ładowania GNIEW-4 schowany w bębnie modelu
const DRUM_OUT := Vector3(0.200, 0.148, 0.068)                                ## i wychylony w prawo, tarczą do strzelca (o DRUM_YAW)
const DRUM_YAW := 38.0
const DRUM_SHUT := 0.12                 ## s — zamknięcie po przerwanym ładowaniu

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
var _gniew_breech: Node3D
var _gniew_cases: Array[Node3D] = []    ## łuski w komorach bębna, po kolei
var _gniew_round: Node3D                ## granat wsuwany do pierwszej pustej komory
var _gniew_tube_lug: Node3D
var _open := 0.0                        ## 0..1 otwarcie GNIEW-4
var _srut_bolt: Node3D
var _m83_port: Node3D
var _m83_bolt_face: Node3D
var _hkm9_hose: Node3D
var _tank_side := 0.0                   ## m — bok założonego zbiornika HKM-9 (króciec węża)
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
	if k == "srut8":
		_round = _build_round()
		gun.add_child(_round)
	if k == "m83":
		# Otwarte okno wyrzutowe M-83 z obramowaniem i jasne suwadło na prawej (+z) ścianie komory.
		var port_grp := Node3D.new()
		port_grp.position = Vector3(0.168, 0.149, 0.0254)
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
		mb.position = Vector3(0.194, 0.149, 0.0280)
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
		frm.size = Vector3(0.108, 0.038, 0.004)
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.10, 0.11, 0.12)
		fmat.metallic = 0.78
		fmat.roughness = 0.42
		frm.material = fmat
		frame.mesh = frm
		frame.position = Vector3(0.152, 0.128, 0.0220)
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
		sp.position = Vector3(0.152, 0.128, 0.0231)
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
		s_in.position = Vector3(0.152, 0.117, 0.0241)
		gun.add_child(s_in)
		var s_ch := MeshInstance3D.new()
		var scm := CylinderMesh.new()
		scm.top_radius = 0.010
		scm.bottom_radius = 0.010
		scm.height = 0.014
		scm.material = sbmat
		s_ch.mesh = scm
		s_ch.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		s_ch.position = Vector3(0.192, 0.128, 0.0225)
		gun.add_child(s_ch)
		var sb := MeshInstance3D.new()
		var sbm := BoxMesh.new()
		sbm.size = Vector3(0.052, 0.025, 0.006)
		sbm.material = sbmat
		sb.mesh = sbm
		sb.position = Vector3(0.156, 0.128, 0.0249)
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
		km.size = Vector3(0.054, 0.040, 0.068)
		km.material = hinge_m
		knuckle.mesh = km
		knuckle.position = Vector3(0.246, 0.100, 0.0)
		gun.add_child(knuckle)
		var tube_lug := MeshInstance3D.new()
		var tlm := BoxMesh.new()
		tlm.size = Vector3(0.056, 0.036, 0.052)
		tlm.material = hinge_m
		tube_lug.mesh = tlm
		tube_lug.position = Vector3(0.278, 0.108, 0.0)
		gun.add_child(tube_lug)
		_gniew_tube_lug = tube_lug
		var pin := MeshInstance3D.new()
		var pim := CylinderMesh.new()
		pim.top_radius = 0.0115
		pim.bottom_radius = 0.0115
		pim.height = 0.078
		pim.material = pin_m
		pin.mesh = pim
		pin.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		pin.position = Vector3(0.260, 0.106, 0.0)
		gun.add_child(pin)
		# Bęben ładowania na 6 komór: przy otwarciu wychyla się z bębna modelu w bok, tarczą do strzelca (DRUM_IN → DRUM_OUT, `tick_parts`).
		var br := Node3D.new()
		br.visible = false
		var drum_body := MeshInstance3D.new()
		var dbm := CylinderMesh.new()
		dbm.top_radius = 0.056
		dbm.bottom_radius = 0.056
		dbm.height = 0.098
		var fmat := StandardMaterial3D.new()
		fmat.albedo_color = Color(0.32, 0.34, 0.38)
		fmat.metallic = 0.80
		fmat.roughness = 0.38
		dbm.material = fmat
		drum_body.mesh = dbm
		drum_body.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		drum_body.position = Vector3(0.048, 0.0, 0.0)
		br.add_child(drum_body)
		# Tarcza bębna jaśniejsza od korpusu, żeby komory i łuski się na niej odcinały.
		var face_plate := MeshInstance3D.new()
		var fpm := CylinderMesh.new()
		fpm.top_radius = 0.055
		fpm.bottom_radius = 0.055
		fpm.height = 0.008
		var fpmat := StandardMaterial3D.new()
		fpmat.albedo_color = Color(0.52, 0.54, 0.58)
		fpmat.metallic = 0.86
		fpmat.roughness = 0.30
		fpm.material = fpmat
		face_plate.mesh = fpm
		face_plate.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		face_plate.position = Vector3(-0.002, 0.0, 0.0)
		br.add_child(face_plate)
		var crane := MeshInstance3D.new()
		var crm := BoxMesh.new()
		crm.size = Vector3(0.068, 0.022, 0.062)
		crm.material = hinge_m
		crane.mesh = crm
		crane.position = Vector3(0.036, -0.048, -0.024)
		br.add_child(crane)
		var bore_m := StandardMaterial3D.new()
		bore_m.albedo_color = Color(0.015, 0.015, 0.020)
		bore_m.roughness = 0.99
		var brass_m := StandardMaterial3D.new()
		brass_m.albedo_color = Color(0.95, 0.78, 0.28)
		brass_m.metallic = 0.92
		brass_m.roughness = 0.22
		var primer_m := StandardMaterial3D.new()
		primer_m.albedo_color = Color(0.84, 0.86, 0.88)
		primer_m.metallic = 0.94
		primer_m.roughness = 0.16
		var rim_m := StandardMaterial3D.new()
		rim_m.albedo_color = Color(0.64, 0.66, 0.70)
		rim_m.metallic = 0.88
		rim_m.roughness = 0.28
		var olive_m := StandardMaterial3D.new()
		olive_m.albedo_color = Color(0.32, 0.44, 0.20)
		olive_m.roughness = 0.44
		for ki in 6:
			var ang := float(ki) * TAU / 6.0 + 0.45
			var cy := sin(ang) * 0.032
			var cz := cos(ang) * 0.032
			var rim := MeshInstance3D.new()
			var rmm := CylinderMesh.new()
			rmm.top_radius = 0.0172
			rmm.bottom_radius = 0.0172
			rmm.height = 0.008
			rmm.material = rim_m
			rim.mesh = rmm
			rim.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			rim.position = Vector3(-0.004, cy, cz)
			br.add_child(rim)
			var bore := MeshInstance3D.new()
			var bom := CylinderMesh.new()
			bom.top_radius = 0.0144
			bom.bottom_radius = 0.0144
			bom.height = 0.012
			bom.material = bore_m
			bore.mesh = bom
			bore.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			bore.position = Vector3(-0.005, cy, cz)
			br.add_child(bore)
			var cs := MeshInstance3D.new()                       # łuska w komorze: widoczna, gdy komora jest pełna
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0152
			cm.bottom_radius = 0.0152
			cm.height = 0.014
			cm.material = brass_m
			cs.mesh = cm
			cs.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			cs.position = Vector3(-0.008, cy, cz)
			br.add_child(cs)
			var pr := MeshInstance3D.new()
			var prm := CylinderMesh.new()
			prm.top_radius = 0.0048
			prm.bottom_radius = 0.0048
			prm.height = 0.004
			prm.material = primer_m
			pr.mesh = prm
			pr.position = Vector3(0.0, 0.007, 0.0)               # tył łuski (walec leży na boku: jego +y to −x bębna)
			cs.add_child(pr)
			_gniew_cases.append(cs)
		# Granat 40 mm wsuwany od tyłu do pierwszej pustej komory (położenie w `tick_parts`).
		var gr := Node3D.new()
		var body_g := MeshInstance3D.new()
		var bgm := CylinderMesh.new()
		bgm.top_radius = 0.0148
		bgm.bottom_radius = 0.0154
		bgm.height = 0.036
		bgm.material = brass_m
		body_g.mesh = bgm
		body_g.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		gr.add_child(body_g)
		var wh := MeshInstance3D.new()
		var whm := CapsuleMesh.new()
		whm.radius = 0.0144
		whm.height = 0.034
		whm.material = olive_m
		wh.mesh = whm
		wh.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		wh.position = Vector3(0.026, 0.0, 0.0)
		gr.add_child(wh)
		br.add_child(gr)
		_gniew_round = gr
		gun.add_child(br)
		_gniew_breech = br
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
		if _m83_port != null and is_instance_valid(_m83_port):
			_m83_port.visible = b_sl > 0.12
		if _m83_bolt_face != null and is_instance_valid(_m83_bolt_face):
			_m83_bolt_face.visible = b_sl > 0.12
			_m83_bolt_face.position.x = 0.194 - 0.056 * b_sl
	if _trig != null and is_instance_valid(_trig):               # język spustu obraca się wokół nasady (pod komorą) w tył
		var piv := _trig_pivot
		_trig.transform = _trig_rest * Transform3D(Basis(Vector3.BACK, deg_to_rad(-TRIGGER_PULL) * _trig_t), piv - Basis(Vector3.BACK, deg_to_rad(-TRIGGER_PULL) * _trig_t) * piv)
	if _pump != null and is_instance_valid(_pump):
		# Czółenko SRUT-8 cofa się o 17,5 cm, do komory, i odsłania rurę magazynka; zamek cofa się z nim i odsłania okno.
		var pull := sin(PI * clampf(pump_u, 0.0, 1.0)) if pump_u >= 0.0 else 0.0
		if clearing and reload_u >= 0.0:                         # zacięcie usuwa ruch pompki, w tym samym czasie co zamek innych broni
			pull = maxf(pull, sin(PI * clampf((reload_u - 0.44) / 0.36, 0.0, 1.0)))
		_pump.transform = _pump_rest.translated_local(Vector3(-0.175 * pull, 0.0, 0.0))
		if _srut_bolt != null and is_instance_valid(_srut_bolt):
			_srut_bolt.position.x = 0.156 - 0.044 * pull
			_srut_bolt.scale.x = lerpf(1.78, 0.56, pull)
	if _bands != null and is_instance_valid(_bands):
		var bd := 0.0
		if reload_u >= 0.0:
			bd = smoothstep(0.16, 0.58, reload_u) * (1.0 - smoothstep(0.72, 0.92, reload_u))
		elif _cycle_t < 0.12:
			bd = -0.35 * sin(PI * _cycle_t / 0.12)
		var sc_x := 1.0 + 0.65 * maxf(bd, 0.0) - 0.14 * maxf(-bd, 0.0)
		_bands.transform = _bands_rest
		_bands.scale = _bands_rest.basis.get_scale() * Vector3(sc_x, 1.0, 1.0)
		_bands.position.x = _bands_rest.origin.x + 0.808 * (1.0 - sc_x)
	if _parts_key == "gniew4" and _tube != null and is_instance_valid(_tube):
		# Ładowanie po jednym granacie to osobne przebiegi 0..1: między nimi broń zostaje otwarta, zamyka się przy ostatniej komorze albo po
		# przerwaniu ładowania.
		if reload_u < 0.0:
			_open = move_toward(_open, 0.0, delta / DRUM_SHUT)
		elif reload_u < 0.76:
			_open = maxf(_open, smoothstep(0.10, 0.24, reload_u))
		elif rounds < 0 or rounds + 1 >= _gniew_cases.size():
			_open = minf(_open, 1.0 - smoothstep(0.76, 0.92, reload_u))
		var piv := Vector3(0.260, 0.106, 0.0)
		var rot := Basis(Vector3.BACK, deg_to_rad(-42.0) * _open)
		var hinge_xf := Transform3D(rot, piv - rot * piv)
		_tube.transform = _tube_rest * hinge_xf
		if _foregrip != null and is_instance_valid(_foregrip):
			_foregrip.transform = _foregrip_rest * hinge_xf
		if _gniew_tube_lug != null and is_instance_valid(_gniew_tube_lug):
			_gniew_tube_lug.transform = hinge_xf * Transform3D(Basis.IDENTITY, Vector3(0.278, 0.108, 0.0))
		if _gniew_breech != null and is_instance_valid(_gniew_breech):
			_gniew_breech.visible = _open > 0.0
			var out := DRUM_IN.interpolate_with(Transform3D(Basis(Vector3.UP, deg_to_rad(DRUM_YAW)), DRUM_OUT), _open)
			_gniew_breech.transform = out.scaled_local(Vector3.ONE * lerpf(0.7, 1.0, smoothstep(0.0, 0.3, _open)))   # na starcie mieści się w bębnie modelu
			var full := rounds if rounds >= 0 else 3
			for i in _gniew_cases.size():
				_gniew_cases[i].visible = i < full
			_gniew_round.visible = reload_u >= 0.20 and full < _gniew_cases.size()
			if _gniew_round.visible:
				_gniew_round.position = _gniew_cases[full].position + Vector3(lerpf(-0.10, 0.011, smoothstep(0.20, 0.66, reload_u)), 0.0, 0.0)
	if _coils != null and is_instance_valid(_coils):
		var kick := sin(PI * clampf(_cycle_t / 0.22, 0.0, 1.0)) if _cycle_t < 0.22 else 0.0
		_coils.transform = _coils_rest.translated_local(Vector3(-0.048 * kick, 0.0, 0.0))
	if key == "" and not _part_mags.is_empty():
		for i in _part_mags.size():
			var m := _part_mags[i]
			if not is_instance_valid(m):
				continue
			m.transform = _part_mags_rest[i]
			m.visible = true
		if reload_u >= 0.0:
			var drop_d := 0.068 if _parts_key == "hkm9" else 0.12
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
							_part_mags[i].transform = _part_mags_rest[i].translated_local(Vector3(-0.015 * d, -drop_d * d, 0.0))
				elif reload_u >= 0.24 and reload_u < 0.48:
					if not _mag_dropped:
						_mag_dropped = true
						mag_dropped_seq += 1
						mag_drop_local = Transform3D(Basis.IDENTITY, Vector3(-0.015, -drop_d, 0.0))
					for i in _part_mags.size():
						if is_instance_valid(_part_mags[i]):
							_part_mags[i].visible = false
				elif reload_u >= 0.48 and reload_u < 0.72:
					var u_in := 1.0 - smoothstep(0.48, 0.70, reload_u)
					for i in _part_mags.size():
						if is_instance_valid(_part_mags[i]):
							_part_mags[i].transform = _part_mags_rest[i].translated_local(Vector3(-0.015 * u_in, -drop_d * 1.25 * u_in, 0.0))
			else:
				var out_d := smoothstep(0.12, 0.30, reload_u) * (1.0 - smoothstep(0.54, 0.72, reload_u))
				for i in _part_mags.size():
					if is_instance_valid(_part_mags[i]):
						_part_mags[i].transform = _part_mags_rest[i].translated_local(Vector3(-0.015 * out_d, -drop_d * out_d, 0.0))
	if _round != null and is_instance_valid(_round):
		_round.visible = reload_u >= 0.04 and reload_u < 0.66 and not clearing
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
